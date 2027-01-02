import Foundation

struct MCPError: Error {
    let message: String
}

// MARK: - Client MCP (outils de Xcode)
@MainActor
final class MCPClient {
    private let process = Process()
    private let input = Pipe()
    private let lines: AsyncStream<String>
    private var lastID = 0

    // Lance mcpbridge avec les variables fournies par Xcode
    init(command: String, arguments: [String], environment: [String: String]) throws {
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: command)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        process.standardInput = input
        process.standardOutput = output

        let reader = output.fileHandleForReading
        lines = AsyncStream { continuation in
            Thread.detachNewThread {
                var buffer = Data()
                while true {
                    let data = reader.availableData
                    if data.isEmpty { break }
                    buffer.append(data)
                    // Découpe la réception ligne par ligne
                    while let end = buffer.firstIndex(of: 0x0A) {
                        continuation.yield(String(decoding: buffer[..<end], as: UTF8.self))
                        buffer = Data(buffer[buffer.index(after: end)...])
                    }
                }
                continuation.finish()
            }
        }
        try process.run()
    }

    // MARK: - Connexion et liste des outils
    func listTools() async throws -> [[String: Any]] {
        _ = try await request("initialize", [
            "protocolVersion": "2025-06-18",
            "capabilities": [String: Any](),
            "clientInfo": ["name": "MacLeChatAgent", "version": "0.1"]
        ])
        try write(["method": "notifications/initialized"])
        let result = try await request("tools/list")
        return result["tools"] as? [[String: Any]] ?? []
    }

    // Envoie une demande et attend sa réponse
    func request(_ method: String, _ params: [String: Any] = [:]) async throws -> [String: Any] {
        lastID += 1
        let id = lastID
        try write(["id": id, "method": method, "params": params])

        for await line in lines {
            guard let message = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  message["method"] == nil,
                  message["id"] as? Int == id else { continue }
            if let error = message["error"] as? [String: Any] {
                throw MCPError(message: error["message"] as? String ?? "Erreur MCP")
            }
            return message["result"] as? [String: Any] ?? [:]
        }
        throw MCPError(message: "Connexion à Xcode fermée")
    }

    private func write(_ message: [String: Any]) throws {
        var full = message
        full["jsonrpc"] = "2.0"
        var data = try JSONSerialization.data(withJSONObject: full)
        data.append(0x0A)
        try input.fileHandleForWriting.write(contentsOf: data)
    }
}
