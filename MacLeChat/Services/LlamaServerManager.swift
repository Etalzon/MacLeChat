/// Services/LlamaServerManager.swift

import AppKit
import Foundation

// MARK: - Lancement et arrêt de llama-server
@MainActor
final class LlamaServerManager {
    static let shared = LlamaServerManager()

    private let executable = "/opt/homebrew/bin/llama-server"
    private let folder = "/Volumes/Samsung 1T/OllaModel/HuggingFace"
    private var model: String { folder + "/Synchopate-Qwen4-35B-A3B-Abliterated-MaxQ-16GB-NoEngram.gguf" }
    private var engram: String { folder + "/Qwen4-35B-A3B-engram-SignedQ2_0.gguf" }
    private var process: Process?

    // MARK: - Arrêt à la fermeture de l'app
    private init() {
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    // MARK: - Fichiers présents (SSD branché)
    var isInstalled: Bool {
        [executable, model, engram].allSatisfy { FileManager.default.fileExists(atPath: $0) }
    }

    // MARK: - Démarrage à la demande
    func ensureRunning() async throws {
        let service = LlamaServerService()
        if await service.isAvailable() { return }
        if process?.isRunning != true { try start() }
        // Attente du chargement du modèle (10 minutes maximum)
        for _ in 0..<600 {
            try await Task.sleep(for: .seconds(1))
            if await service.isAvailable() { return }
            if process?.isRunning != true { break }
        }
        throw LlamaServerError.startFailed
    }

    // MARK: - Lancement du processus
    private func start() throws {
        guard isInstalled else { throw LlamaServerError.missingFiles }
        let logURL = URL(filePath: "/tmp/llama-server.log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let log = try FileHandle(forWritingTo: logURL)

        let server = Process()
        server.executableURL = URL(filePath: executable)
        server.arguments = ["-m", model, "--ple", engram, "-lzm", "on", "-ngl", "99",
                            "-c", "4096", "-fa", "on", "--jinja", "--port", "8080"]
        server.standardOutput = log
        server.standardError = log
        try server.run()
        process = server
    }

    // MARK: - Arrêt
    func stop() {
        process?.terminate()
        process = nil
    }
}

// MARK: - Erreurs
enum LlamaServerError: LocalizedError {
    case missingFiles, startFailed

    var errorDescription: String? {
        switch self {
        case .missingFiles: "llama-server ou les fichiers Qwen4 sont introuvables (SSD branché ?)."
        case .startFailed: "llama-server n'a pas démarré. Voir /tmp/llama-server.log."
        }
    }
}
