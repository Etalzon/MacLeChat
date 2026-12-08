//
//  OllamaKit.swift
//
//
//  Created by Kevin Hermawan on 10/11/23.
//

import Foundation

/// Provides a streamlined way to access the Ollama API, encapsulating the complexities of network communication and data processing.
public struct OllamaKit: Sendable {
    var router: OKRouter.Type
    var decoder: JSONDecoder = .default
    var baseURL: URL

    /// Initializes a new instance of `OllamaKit` with the default base URL for the Ollama API.
    ///
    /// ```swift
    /// let ollamaKit = OllamaKit()
    /// ```
    public init() {
        let router = OKRouter.self
        self.router = router
        self.baseURL = URL(string: "http://localhost:11434")!
    }
    
    /// Initializes a new instance of `OllamaKit` with a custom base URL for the Ollama API.
    ///
    /// ```swift
    /// let customBaseURL = URL(string: "https://api.customollama.com")!
    /// let ollamaKit = OllamaKit(baseURL: customBaseURL)
    /// ```
    ///
    /// - Parameter baseURL: The base URL to use for API requests.
    public init(baseURL: URL) {
        let router = OKRouter.self
        self.router = router
        self.baseURL = baseURL
    }
    
    public func listModels() async throws -> [OllamaModel] {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/models"))
        request.httpMethod = "GET"
        let (data, _) = try await URLSession.shared.data(for: request)
        struct Response: Decodable {
            let models: [OllamaModel]
        }
        let response = try decoder.decode(Response.self, from: data)
        return response.models
    }
}

public struct OllamaModel: Decodable, Sendable {
    let name: String
    // Add other fields as needed (e.g., description)
}
