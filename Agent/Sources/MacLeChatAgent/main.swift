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

// Morceau de réponse envoyé par Ollama
struct Chunk: Decodable {
    struct Message: Decodable { let content: String? }
    let message: Message?
}

// MARK: - Agent ACP
@MainActor
final class Agent {
    private let model = "qwen3.5:9b"
    private let systemPrompt = "Tu es un assistant expert en Swift et SwiftUI, utilisé dans Xcode. Réponds en français, de façon concise. Tu n'as pas encore d'outils : ne prétends pas lire, modifier ou compiler des fichiers."

    // Historique de chaque conversation
    private var histories: [String: [[String: String]]] = [:]
    private var currentTask: Task<Void, Never>?
    // Accès aux outils de Xcode
    private var xcode: MCPClient?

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
            reply(id, [
                "protocolVersion": 1,
                "agentCapabilities": ["loadSession": false],
                "authMethods": [String]()
            ])

        case "session/new":
            reply(id, ["sessionId": UUID().uuidString])
            connectTools(params)

        case "session/prompt":
            let sessionId = params["sessionId"] as? String ?? ""
            let blocks = params["prompt"] as? [[String: Any]] ?? []
            let text = blocks.compactMap { $0["text"] as? String }.joined(separator: "\n")
            // Retire les consignes d'outils de Xcode, pas encore utilisables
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
              let command = server["command"] as? String else { return }
        let arguments = server["args"] as? [String] ?? []
        var environment: [String: String] = [:]
        for item in server["env"] as? [[String: String]] ?? [] {
            if let name = item["name"], let value = item["value"] { environment[name] = value }
        }

        Task {
            let report: String
            do {
                let client = try MCPClient(command: command, arguments: arguments, environment: environment)
                let tools = try await client.listTools()
                xcode = client
                // Nom de chaque outil et de ses paramètres
                report = tools.map { tool in
                    let schema = tool["inputSchema"] as? [String: Any]
                    let properties = schema?["properties"] as? [String: Any] ?? [:]
                    return "\(tool["name"] as? String ?? "?") : \(properties.keys.sorted().joined(separator: ", "))"
                }.joined(separator: "\n")
            } catch {
                report = "Erreur : \(error)"
            }
            try? report.write(toFile: "/tmp/maclechat-tools.log", atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Réponse du modèle
    private func answer(_ id: RequestID, sessionId: String, question: String) async {
        var messages = histories[sessionId] ?? [["role": "system", "content": systemPrompt]]
        messages.append(["role": "user", "content": question])
        var answerText = ""

        do {
            var request = URLRequest(url: URL(string: "http://localhost:11434/api/chat")!)
            request.httpMethod = "POST"
            request.timeoutInterval = 600
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": model,
                "messages": messages,
                "stream": true,
                "think": false,
                "options": ["num_ctx": 16384, "temperature": 0.4, "repeat_penalty": 1.1]
            ] as [String: Any])

            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw URLError(.badServerResponse)
            }
            // Affichage au fil de l'eau
            for try await line in bytes.lines {
                if Task.isCancelled { break }
                let chunk = try JSONDecoder().decode(Chunk.self, from: Data(line.utf8))
                if let content = chunk.message?.content, !content.isEmpty {
                    answerText += content
                    sendText(content, sessionId: sessionId)
                }
            }
        } catch {
            if !Task.isCancelled {
                sendText("Erreur : Ollama ne répond pas (\(error.localizedDescription)).", sessionId: sessionId)
            }
        }

        if !answerText.isEmpty {
            messages.append(["role": "assistant", "content": answerText])
            histories[sessionId] = messages
        }
        reply(id, ["stopReason": Task.isCancelled ? "cancelled" : "end_turn"])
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
