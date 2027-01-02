import Foundation

// Identifiant d'une demande de Xcode (nombre ou texte)
enum RequestID: Sendable {
    case number(Int)
    case text(String)

    var value: Any {
        switch self {
        case .number(let number): number
        case .text(let text): text
        }
    }
}

// MARK: - Agent ACP
@MainActor
final class Agent {
    private let model = "qwen3.5:9b"
    private let systemPrompt = "Tu es un assistant expert en Swift et SwiftUI, utilisé dans Xcode. Réponds en français, de façon concise. Utilise les outils pour lire le projet avant de répondre sur son code, sans inventer de contenu. Les chemins sont ceux du navigateur Xcode, par exemple MacLeChat/MacLeChat/Models/Chat.swift. Tu ne peux rien modifier ni compiler."

    // Seuls outils autorisés : lecture seule
    private let allowedTools: Set<String> = [
        "XcodeLS", "XcodeRead", "XcodeGrep", "XcodeGlob",
        "XcodeListNavigatorIssues", "XcodeRefreshCodeIssuesInFile", "GetBuildLog"
    ]

    // Historique de chaque conversation
    private var histories: [String: [[String: Any]]] = [:]
    private var currentTask: Task<Void, Never>?
    // Accès aux outils de Xcode
    private var xcode: MCPClient?
    // Outils décrits au modèle, et connexion en cours
    private var toolDefinitions: [[String: Any]] = []
    private var toolsTask: Task<Void, Never>?
    // Suivi de la connexion aux outils
    private var traceLines: [String] = []

    // MARK: - Journal
    private func trace(_ text: String) {
        traceLines.append(text)
        try? traceLines.joined(separator: "\n").write(toFile: "/tmp/maclechat-tools.log", atomically: true, encoding: .utf8)
    }

    // MARK: - Lecture des demandes
    func run() async {
        // Lecture à part, pour recevoir « Stop » pendant une réponse
        let lines = AsyncStream<String> { continuation in
            Thread.detachNewThread {
                while let line = readLine() { continuation.yield(line) }
                continuation.finish()
            }
        }
        for await line in lines {
            handle(line)
        }
        await currentTask?.value
    }

    private func handle(_ line: String) {
        guard let message = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let method = message["method"] as? String else { return }

        // Bouton Stop de Xcode
        if method == "session/cancel" {
            currentTask?.cancel()
            return
        }

        let id: RequestID
        if let number = message["id"] as? Int {
            id = .number(number)
        } else if let text = message["id"] as? String {
            id = .text(text)
        } else {
            return
        }
        let params = message["params"] as? [String: Any] ?? [:]

        switch method {
        case "initialize":
            trace("1. Agent démarré par Xcode")
            reply(id, [
                "protocolVersion": 1,
                "agentCapabilities": ["loadSession": false],
                "authMethods": [String]()
            ])

        case "session/new":
            trace("2. Nouvelle conversation")
            reply(id, ["sessionId": UUID().uuidString])
            connectTools(params)

        case "session/prompt":
            let sessionId = params["sessionId"] as? String ?? ""
            let blocks = params["prompt"] as? [[String: Any]] ?? []
            let text = blocks.compactMap { $0["text"] as? String }.joined(separator: "\n")
            // Retire les consignes de Xcode, qui citent des outils non autorisés
            let question = text.replacing(/<system-reminder>[\s\S]*?<\/system-reminder>/, with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            currentTask = Task { await answer(id, sessionId: sessionId, question: question) }

        default:
            send(["id": id.value, "error": ["code": -32601, "message": "Méthode inconnue : \(method)"]])
        }
    }

    // MARK: - Outils de Xcode
    private func connectTools(_ params: [String: Any]) {
        let servers = params["mcpServers"] as? [[String: Any]] ?? []
        guard let server = servers.first(where: { $0["name"] as? String == "xcode-tools" }),
              let command = server["command"] as? String else {
            trace("Erreur : serveur xcode-tools absent")
            return
        }
        let arguments = server["args"] as? [String] ?? []
        var environment: [String: String] = [:]
        for item in server["env"] as? [[String: String]] ?? [] {
            if let name = item["name"], let value = item["value"] { environment[name] = value }
        }

        toolsTask = Task {
            do {
                let client = try MCPClient(command: command, arguments: arguments, environment: environment)
                trace("3. mcpbridge lancé, attente de Xcode")
                let tools = try await client.listTools()
                xcode = client
                // Format attendu par Ollama, outils autorisés seulement
                toolDefinitions = tools.compactMap { tool in
                    guard let name = tool["name"] as? String, allowedTools.contains(name) else { return nil }
                    return ["type": "function", "function": [
                        "name": name,
                        "description": tool["description"] as? String ?? "",
                        "parameters": tool["inputSchema"] as? [String: Any] ?? [:]
                    ] as [String: Any]]
                }
                trace("4. \(toolDefinitions.count) outils de lecture autorisés")
            } catch {
                trace("Erreur : \(error)")
            }
        }
    }

    // MARK: - Exécution d'un outil
    private func runTool(_ name: String, arguments: [String: Any]) async -> String {
        guard allowedTools.contains(name), let client = xcode else {
            return "Outil non autorisé ou indisponible."
        }
        guard let data = try? JSONSerialization.data(withJSONObject: arguments) else {
            return "Paramètres illisibles."
        }
        // Tâche à part : « Stop » ne doit pas couper la connexion à Xcode
        let call = Task { () -> String in
            do {
                let decoded = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
                let result = try await client.request("tools/call", ["name": name, "arguments": decoded])
                let blocks = result["content"] as? [[String: Any]] ?? []
                return blocks.compactMap { $0["text"] as? String }.joined(separator: "\n")
            } catch {
                return "Erreur de l'outil : \(error)"
            }
        }
        // Limite la taille pour ne pas saturer le contexte
        let text = await call.value
        return text.count > 12_000 ? String(text.prefix(12_000)) + "\n[résultat tronqué]" : text
    }

    // MARK: - Réponse du modèle
    private func answer(_ id: RequestID, sessionId: String, question: String) async {
        await toolsTask?.value
        var messages = histories[sessionId] ?? [["role": "system", "content": systemPrompt]]
        messages.append(["role": "user", "content": question])

        do {
            // Le modèle peut enchaîner plusieurs lectures
            for _ in 0..<8 {
                let (text, calls) = try await askModel(messages, sessionId: sessionId)
                var modelMessage: [String: Any] = ["role": "assistant", "content": text]
                if !calls.isEmpty { modelMessage["tool_calls"] = calls }
                messages.append(modelMessage)

                if calls.isEmpty || Task.isCancelled { break }

                for call in calls {
                    let function = call["function"] as? [String: Any] ?? [:]
                    let name = function["name"] as? String ?? ""
                    let arguments = function["arguments"] as? [String: Any] ?? [:]
                    let target = arguments["filePath"] as? String ?? arguments["path"] as? String ?? ""
                    sendText("\n\n› \(name) \(target)\n\n", sessionId: sessionId)
                    let result = await runTool(name, arguments: arguments)
                    messages.append(["role": "tool", "tool_name": name, "content": result])
                }
                if Task.isCancelled { break }
            }
            histories[sessionId] = messages
        } catch {
            if !Task.isCancelled {
                sendText("Erreur : Ollama ne répond pas (\(error.localizedDescription)).", sessionId: sessionId)
            }
        }
        reply(id, ["stopReason": Task.isCancelled ? "cancelled" : "end_turn"])
    }

    // Un aller-retour avec Ollama : texte affiché et outils demandés
    private func askModel(_ messages: [[String: Any]], sessionId: String) async throws -> (String, [[String: Any]]) {
        var request = URLRequest(url: URL(string: "http://localhost:11434/api/chat")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model,
            "messages": messages,
            "tools": toolDefinitions,
            "stream": true,
            "think": false,
            "options": ["num_ctx": 16384, "temperature": 0.4, "repeat_penalty": 1.1]
        ] as [String: Any])

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }

        var text = ""
        var calls: [[String: Any]] = []
        // Affichage au fil de l'eau
        for try await line in bytes.lines {
            if Task.isCancelled { break }
            guard let object = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let message = object["message"] as? [String: Any] else { continue }
            if let content = message["content"] as? String, !content.isEmpty {
                text += content
                sendText(content, sessionId: sessionId)
            }
            calls += message["tool_calls"] as? [[String: Any]] ?? []
        }
        return (text, calls)
    }

    // MARK: - Envoi vers Xcode
    private func reply(_ id: RequestID, _ result: [String: Any]) {
        send(["id": id.value, "result": result])
    }

    private func sendText(_ text: String, sessionId: String) {
        send([
            "method": "session/update",
            "params": [
                "sessionId": sessionId,
                "update": [
                    "sessionUpdate": "agent_message_chunk",
                    "content": ["type": "text", "text": text]
                ]
            ]
        ])
    }

    // Un message JSON-RPC par ligne
    private func send(_ message: [String: Any]) {
        var full = message
        full["jsonrpc"] = "2.0"
        guard var data = try? JSONSerialization.data(withJSONObject: full, options: [.withoutEscapingSlashes]) else { return }
        data.append(0x0A)
        FileHandle.standardOutput.write(data)
    }
}

// MARK: - Démarrage
await Agent().run()
