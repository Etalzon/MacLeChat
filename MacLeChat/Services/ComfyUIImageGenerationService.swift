import Foundation

actor ComfyUIImageGenerationService {
    private let baseURL: URL
    private let pollInterval: Duration = .seconds(2)
    private let generationTimeout: Duration = .seconds(2700)

    init(baseURL: URL = URL(string: "http://127.0.0.1:8188")!) {
        self.baseURL = baseURL
    }

    func generate(
        prompt: String,
        onProgress: @escaping @Sendable (String) async -> Void
    ) async throws -> Data {
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else { throw ComfyUIImageGenerationError.emptyPrompt }

        let clientID = UUID().uuidString
        let socket = URLSession.shared.webSocketTask(with: webSocketURL(clientID: clientID))
        socket.resume()
        let promptID = try await submit(workflow(for: trimmedPrompt), clientID: clientID)
        let reporter = ComfyProgressReporter()
        await reporter.setHandler(onProgress)
        let progressTask = Task {
            await receiveProgress(from: socket, promptID: promptID, reporter: reporter)
        }
        defer {
            progressTask.cancel()
            socket.cancel(with: .goingAway, reason: nil)
        }

        let deadline = ContinuousClock.now.advanced(by: generationTimeout)

        while ContinuousClock.now < deadline {
            try Task.checkCancellation()

            if let image = try await completedImage(for: promptID) {
                return try await download(image)
            }

            await reporter.refreshElapsed()
            try await Task.sleep(for: pollInterval)
        }

        throw ComfyUIImageGenerationError.timedOut
    }

    private func webSocketURL(clientID: String) -> URL {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        components.scheme = components.scheme == "https" ? "wss" : "ws"
        components.path = "/ws"
        components.queryItems = [URLQueryItem(name: "clientId", value: clientID)]
        return components.url!
    }

    private func receiveProgress(
        from socket: URLSessionWebSocketTask,
        promptID: String,
        reporter: ComfyProgressReporter
    ) async {
        while !Task.isCancelled {
            do {
                let message = try await socket.receive()
                let data: Data
                switch message {
                case .data(let receivedData):
                    data = receivedData
                case .string(let text):
                    data = Data(text.utf8)
                @unknown default:
                    continue
                }

                guard
                    let event = try? JSONDecoder().decode(ComfyProgressEvent.self, from: data),
                    event.data.promptID == promptID
                else {
                    continue
                }
                await reporter.update(event)
            } catch {
                return
            }
        }
    }

    private func submit(_ workflow: [String: ComfyNode], clientID: String) async throws -> String {
        let endpoint = baseURL.appending(path: "prompt")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(PromptRequest(prompt: workflow, clientID: clientID))

        let response: PromptResponse = try await send(request)
        guard let promptID = response.promptID else {
            throw ComfyUIImageGenerationError.promptRejected(response.error ?? "ComfyUI n’a pas fourni d’identifiant de tâche.")
        }
        return promptID
    }

    private func completedImage(for promptID: String) async throws -> ComfyImage? {
        let endpoint = baseURL.appending(path: "history").appending(path: promptID)
        let response: [String: HistoryEntry] = try await send(URLRequest(url: endpoint))
        guard let entry = response[promptID] else { return nil }

        if entry.status?.status == "error" {
            throw ComfyUIImageGenerationError.generationFailed("ComfyUI a signalé une erreur pendant la génération.")
        }
        guard entry.status?.completed == true else { return nil }
        guard let image = entry.outputs.values
            .flatMap(\.images)
            .first else {
            throw ComfyUIImageGenerationError.missingImage
        }
        return image
    }

    private func download(_ image: ComfyImage) async throws -> Data {
        var components = URLComponents(url: baseURL.appending(path: "view"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "filename", value: image.filename),
            URLQueryItem(name: "subfolder", value: image.subfolder),
            URLQueryItem(name: "type", value: image.type)
        ]
        guard let url = components?.url else { throw ComfyUIImageGenerationError.invalidImageURL }

        let (data, response) = try await URLSession.shared.data(from: url)
        try validate(response)
        guard data.starts(with: [0x89, 0x50, 0x4E, 0x47]) else {
            throw ComfyUIImageGenerationError.invalidImageData
        }
        return data
    }

    private func send<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response)
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw ComfyUIImageGenerationError.invalidResponse(error.localizedDescription)
        }
    }

    private func validate(_ response: URLResponse) throws {
        guard let response = response as? HTTPURLResponse else {
            throw ComfyUIImageGenerationError.invalidResponse("Réponse HTTP invalide.")
        }
        guard (200..<300).contains(response.statusCode) else {
            throw ComfyUIImageGenerationError.httpStatus(response.statusCode)
        }
    }

    private func workflow(for prompt: String) -> [String: ComfyNode] {
        [
            "9": ComfyNode(classType: "SaveImage", inputs: [
                "filename_prefix": .string("MacLeChat"),
                "images": .link("65")
            ]),
            "62": ComfyNode(classType: "CLIPLoader", inputs: [
                "clip_name": .string("qwen_3_4b.safetensors"),
                "type": .string("lumina2"),
                "device": .string("default")
            ]),
            "63": ComfyNode(classType: "VAELoader", inputs: [
                "vae_name": .string("ae.safetensors")
            ]),
            "65": ComfyNode(classType: "VAEDecode", inputs: [
                "samples": .link("70"),
                "vae": .link("63")
            ]),
            "66": ComfyNode(classType: "UNETLoader", inputs: [
                "unet_name": .string("z_image_turbo_bf16.safetensors"),
                "weight_dtype": .string("default")
            ]),
            "67": ComfyNode(classType: "CLIPTextEncode", inputs: [
                "text": .string(prompt),
                "clip": .link("62")
            ]),
            "68": ComfyNode(classType: "EmptySD3LatentImage", inputs: [
                "width": .integer(1024),
                "height": .integer(1024),
                "batch_size": .integer(1)
            ]),
            "69": ComfyNode(classType: "ModelSamplingAuraFlow", inputs: [
                "shift": .decimal(3),
                "sampling": .string("flow"),
                "model": .link("66")
            ]),
            "70": ComfyNode(classType: "KSampler", inputs: [
                "seed": .integer(Int.random(in: 0...Int.max)),
                "steps": .integer(8),
                "cfg": .decimal(1),
                "sampler_name": .string("res_multistep"),
                "scheduler": .string("simple"),
                "denoise": .decimal(1),
                "model": .link("69"),
                "positive": .link("67"),
                "negative": .link("71"),
                "latent_image": .link("68")
            ]),
            "71": ComfyNode(classType: "CLIPTextEncode", inputs: [
                "text": .string("low quality, bad anatomy, extra digits, missing digits, extra limbs, missing limbs"),
                "clip": .link("62")
            ])
        ]
    }
}

private struct PromptRequest: Encodable {
    let prompt: [String: ComfyNode]
    let clientID: String

    enum CodingKeys: String, CodingKey {
        case prompt
        case clientID = "client_id"
    }
}

private struct PromptResponse: Decodable {
    let promptID: String?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case promptID = "prompt_id"
        case error
    }
}

private struct ComfyNode: Encodable {
    let classType: String
    let inputs: [String: ComfyValue]

    enum CodingKeys: String, CodingKey {
        case classType = "class_type"
        case inputs
    }
}

private enum ComfyValue: Encodable {
    case string(String)
    case integer(Int)
    case decimal(Double)
    case link(String)

    func encode(to encoder: Encoder) throws {
        switch self {
        case .string(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .integer(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .decimal(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .link(let nodeID):
            var container = encoder.unkeyedContainer()
            try container.encode(nodeID)
            try container.encode(0)
        }
    }
}

private struct HistoryEntry: Decodable {
    let outputs: [String: ComfyOutput]
    let status: ComfyStatus?
}

private struct ComfyOutput: Decodable {
    let images: [ComfyImage]
}

private struct ComfyImage: Decodable {
    let filename: String
    let subfolder: String
    let type: String
}

private struct ComfyStatus: Decodable {
    let status: String
    let completed: Bool

    enum CodingKeys: String, CodingKey {
        case status = "status_str"
        case completed
    }
}

private struct ComfyProgressEvent: Decodable {
    let type: String
    let data: ComfyProgressEventData
}

private struct ComfyProgressEventData: Decodable {
    let promptID: String?
    let node: String?
    let value: Int?
    let max: Int?

    enum CodingKeys: String, CodingKey {
        case promptID = "prompt_id"
        case node
        case value
        case max
    }
}

private actor ComfyProgressReporter {
    private let startedAt = Date()
    private var nodeName = "Envoi de la tâche à ComfyUI"
    private var progressValue: Int?
    private var progressMaximum: Int?
    private var progressStartedAt: Date?
    private var onProgress: (@Sendable (String) async -> Void)?

    func setHandler(_ handler: @escaping @Sendable (String) async -> Void) {
        onProgress = handler
    }

    func update(_ event: ComfyProgressEvent) async {
        switch event.type {
        case "executing":
            if let node = event.data.node {
                nodeName = Self.nodeNames[node] ?? "Traitement du nœud \(node)"
                progressValue = nil
                progressMaximum = nil
                progressStartedAt = nil
            }
        case "progress":
            if progressStartedAt == nil {
                progressStartedAt = Date()
            }
            progressValue = event.data.value
            progressMaximum = event.data.max
        default:
            return
        }
        await emit()
    }

    func refreshElapsed() async {
        await emit()
    }

    private func emit() async {
        guard let onProgress else { return }
        let elapsed = Int(Date().timeIntervalSince(startedAt))
        var detail = "\(nodeName) · écoulé \(Self.formatTime(elapsed))"

        if let value = progressValue, let maximum = progressMaximum, maximum > 0 {
            let percentage = Int((Double(value) / Double(maximum) * 100).rounded())
            detail += " · étape \(value)/\(maximum) (\(percentage) %)"
            if value > 0, let progressStartedAt {
                let samplingElapsed = Date().timeIntervalSince(progressStartedAt)
                let remainingSteps = max(0, maximum - value)
                let remaining = Int((samplingElapsed / Double(value) * Double(remainingSteps)).rounded())
                detail += " · reste environ \(Self.formatTime(remaining))"
            }
        }

        await onProgress(detail)
    }

    private static func formatTime(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let remainingSeconds = seconds % 60
        return hours > 0
            ? String(format: "%d h %02d min", hours, minutes)
            : String(format: "%02d min %02d s", minutes, remainingSeconds)
    }

    private static let nodeNames: [String: String] = [
        "9": "Enregistrement de l’image",
        "62": "Chargement de l’encodeur de texte",
        "63": "Chargement du VAE",
        "65": "Décodage de l’image",
        "66": "Chargement du modèle de diffusion",
        "67": "Encodage du prompt",
        "68": "Préparation de l’image",
        "69": "Configuration du modèle",
        "70": "Génération de l’image",
        "71": "Encodage du prompt négatif"
    ]
}

enum ComfyUIImageGenerationError: LocalizedError {
    case emptyPrompt
    case promptRejected(String)
    case generationFailed(String)
    case timedOut
    case missingImage
    case invalidImageURL
    case invalidImageData
    case invalidResponse(String)
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .emptyPrompt:
            "La description de l’image est vide."
        case .promptRejected(let reason), .generationFailed(let reason):
            reason
        case .timedOut:
            "La génération d’image a dépassé le délai maximal de 45 minutes."
        case .missingImage:
            "ComfyUI a terminé sans renvoyer d’image."
        case .invalidImageURL:
            "L’adresse de l’image renvoyée par ComfyUI est invalide."
        case .invalidImageData:
            "Les données reçues ne sont pas une image PNG valide."
        case .invalidResponse(let reason):
            "Réponse ComfyUI invalide : \(reason)"
        case .httpStatus(let code):
            "ComfyUI a renvoyé une erreur HTTP (\(code))."
        }
    }
}
