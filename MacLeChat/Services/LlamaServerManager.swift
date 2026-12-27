/// Services/LlamaServerManager.swift

import AppKit
import Foundation
import Observation

// MARK: - Lancement et arrêt de llama-server
@MainActor
// Permet à la vue de se mettre à jour
@Observable
final class LlamaServerManager {
    static let shared = LlamaServerManager()

    private let executable = "/opt/homebrew/bin/llama-server"
    private let folder = "/Volumes/Samsung 1T/OllaModel/HuggingFace"
    private var model: String { folder + "/Synchopate-Qwen4-35B-A3B-Abliterated-MaxQ-16GB-NoEngram.gguf" }
    private var engram: String { folder + "/Qwen4-35B-A3B-engram-SignedQ2_0.gguf" }
    private var process: Process?
    // Serveur lancé par MacLeChat
    var isRunning: Bool { process != nil }
    // Vrai pendant le démarrage du serveur
    private(set) var isLoading = false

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
        // Actif jusqu'à la fin du chargement, même en cas d'erreur
        isLoading = true
        defer { isLoading = false }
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
        // Signale l'arrêt du serveur, même après un plantage
        server.terminationHandler = { @Sendable finished in
            let pid = finished.processIdentifier
            Task { @MainActor in LlamaServerManager.shared.didTerminate(pid) }
        }
        try server.run()
        process = server
    }
    
    // MARK: - Fin du processus
    private func didTerminate(_ pid: Int32) {
        if process?.processIdentifier == pid { process = nil }
    }
    
    // MARK: - Arrêt
    func stop() {
        process?.terminate()
        process = nil

        // Arrête aussi un serveur Qwen4 resté d'une session précédente
        let cleanup = Process()
        cleanup.executableURL = URL(filePath: "/usr/bin/pkill")
        cleanup.arguments = ["-f", "Synchopate-Qwen4-35B-A3B"]
        try? cleanup.run()
        cleanup.waitUntilExit()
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
