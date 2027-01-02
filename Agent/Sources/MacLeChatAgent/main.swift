import Foundation

// MARK: - Envoi vers Xcode
// Un message JSON-RPC par ligne sur la sortie standard
func send(_ message: [String: Any]) {
    var full = message
    full["jsonrpc"] = "2.0"
    guard var data = try? JSONSerialization.data(withJSONObject: full, options: [.withoutEscapingSlashes]) else { return }
    data.append(0x0A)
    FileHandle.standardOutput.write(data)
}

// Texte affiché dans l'assistant de Xcode
func sendText(_ text: String, sessionId: String) {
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

// MARK: - Traitement des demandes
func handle(_ message: [String: Any]) {
    // Les notifications sans identifiant n'attendent pas de réponse
    guard let method = message["method"] as? String, let id = message["id"] else { return }
    let params = message["params"] as? [String: Any] ?? [:]

    switch method {
    case "initialize":
        send(["id": id, "result": [
            "protocolVersion": 1,
            "agentCapabilities": ["loadSession": false],
            "authMethods": [String]()
        ]])

    case "session/new":
        send(["id": id, "result": ["sessionId": UUID().uuidString]])

    case "session/prompt":
        let sessionId = params["sessionId"] as? String ?? ""
        let blocks = params["prompt"] as? [[String: Any]] ?? []
        let question = blocks.compactMap { $0["text"] as? String }.joined(separator: "\n")
        sendText("MacLeChat est connecté. Tu as écrit : \(question)", sessionId: sessionId)
        send(["id": id, "result": ["stopReason": "end_turn"]])

    default:
        send(["id": id, "error": ["code": -32601, "message": "Méthode inconnue : \(method)"]])
    }
}

// MARK: - Boucle de lecture
while let line = readLine() {
    guard let message = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
    handle(message)
}
