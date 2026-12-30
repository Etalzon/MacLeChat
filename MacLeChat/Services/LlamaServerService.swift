/// Services/LlamaServerService.swift

import Foundation
import OllamaKit

// MARK: - Service llama-server (API compatible OpenAI)
struct LlamaServerService: Sendable {
    static let modelName = "llama-server: Qwen4-35B"
    private let baseURL = URL(string: "http://localhost:8080")!

    // MARK: - Disponibilité
    func isAvailable() async -> Bool {
        var request = URLRequest(url: baseURL.appending(path: "health"))
        request.timeoutInterval = 2
        let response = try? await URLSession.shared.data(for: request).1
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    // MARK: - Réponse en continu
    // Les réglages sont facultatifs
    func chat(messages: [OKChatRequestData.Message], options: OKCompletionOptions? = nil) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    // Lance le serveur s'il est arrêté
                    try await LlamaServerManager.shared.ensureRunning()
                    // Requête avec les réglages de la conversation
                    let (bytes, response) = try await URLSession.shared.bytes(for: makeRequest(messages, options: options))
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                        throw URLError(.badServerResponse)
                    }
                    var isThinking = false
                    // Lecture des lignes « data: {...} »
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data: ") else { continue }
                        let payload = line.dropFirst(6)
                        if payload == "[DONE]" { break }
                        let chunk = try JSONDecoder().decode(Chunk.self, from: Data(payload.utf8))
                        guard let delta = chunk.choices.first?.delta else { continue }
                        // Réflexion du modèle entourée de balises <think>
                        if let thought = delta.reasoning_content, !thought.isEmpty {
                            if !isThinking { continuation.yield("<think>"); isThinking = true }
                            continuation.yield(thought)
                        }
                        if let text = delta.content, !text.isEmpty {
                            if isThinking { continuation.yield("</think>"); isThinking = false }
                            continuation.yield(text)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            // Arrêt de la requête si la génération est annulée
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Requête
    private func makeRequest(_ messages: [OKChatRequestData.Message], options: OKCompletionOptions?) throws -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "v1/chat/completions"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 600
        let body = Body(
            messages: messages.map { Body.Item(role: $0.role.rawValue, content: $0.content) },
            stream: true,
            // Réglages ignorés s'ils sont vides
            temperature: options?.temperature,
            top_p: options?.topP
        )

        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    // MARK: - Modèles JSON
    private struct Body: Encodable {
        struct Item: Encodable { let role: String; let content: String }
        let messages: [Item]
        let stream: Bool
        // Noms attendus par llama-server
        let temperature: Double?
        let top_p: Double?
    }

    private struct Chunk: Decodable {
        struct Choice: Decodable { let delta: Delta }
        struct Delta: Decodable { let content: String?; let reasoning_content: String? }
        let choices: [Choice]
    }
}
