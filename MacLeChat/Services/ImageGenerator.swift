/// Services/ImageGenerator.swift

import Foundation
import AppKit
import Mirage

@MainActor
@Observable
final class ImageGenerator {
    static let shared = ImageGenerator()
    
    var isGenerating: Bool = false
    var progress: Double = 0.0
    var lastError: String?
    
    private let modelDirectory = "/Volumes/Samsung 1T/OllaModel"
    private var engine: Engine?
    private var loadedModelName: String?
    
    private init() {}
    
    private func loadEngine() async throws -> Engine {
        // ✅ On récupère le modèle sélectionné dans les préférences
        let selectedModel = UserDefaults.standard.string(forKey: "selectedDiffusionModel") ?? "z-image-turbo-Q3_K_M.gguf"
        
        // Si l'engine est déjà chargé avec le bon modèle, on le réutilise
        if let existing = engine, loadedModelName == selectedModel {
            return existing
        }
        
        let diffusionURL = URL(fileURLWithPath: "\(modelDirectory)/\(selectedModel)")
        let vaeURL = URL(fileURLWithPath: "\(modelDirectory)/ae.safetensors")
        let encoderURL = URL(fileURLWithPath: "\(modelDirectory)/Qwen3-4B-Instruct-2507-Q4_K_M.gguf")
        
        let fm = FileManager.default
        for url in [diffusionURL, vaeURL, encoderURL] {
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
                throw NSError(domain: "Mirage", code: 404,
                              userInfo: [NSLocalizedDescriptionKey: "Fichier inaccessible ou introuvable : \(url.path)"])
            }

            do {
                let handle = try FileHandle(forReadingFrom: url)
                _ = try handle.read(upToCount: 1)
                try handle.close()
            } catch {
                throw NSError(domain: "Mirage", code: 403,
                              userInfo: [NSLocalizedDescriptionKey: "Accès en lecture refusé pour : \(url.path)"])
            }
        }

        let models = ModelFiles(diffusionModel: diffusionURL, vae: vaeURL, textEncoder: encoderURL)
        let newEngine = try Engine(models: models)

        self.engine = newEngine
        self.loadedModelName = selectedModel
        return newEngine
    }

    private func detailedMirageError(_ error: Error) -> String {
        if let mirageError = error as? MirageError {
            return String(describing: mirageError)
        }
        if let nsError = error as NSError? {
            let reason = nsError.localizedFailureReason
            if let reason, !reason.isEmpty, reason != nsError.localizedDescription {
                return "\(nsError.localizedDescription) — \(reason)"
            }
        }
        return "\(String(describing: error)) — \(error.localizedDescription)"
    }
    
    // ✅ NOUVEAU : Ajout de negativePrompt dans la signature
    func generate(prompt: String, negativePrompt: String = "", width: Int = 512, height: Int = 512, steps: Int = 4, onProgress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> CGImage {
        isGenerating = true
        progress = 0.0
        lastError = nil
        defer { isGenerating = false }
        
        do {
            let engine = try await loadEngine()
            
            Mirage.setProgressCallback { step, total, _ in
                let value = Double(step) / Double(total)
                Task { @MainActor in
                    self.progress = value
                    onProgress(value)
                }
            }
            
            // ✅ Transmission du negativePrompt à Mirage
            let image = try await engine.generate(.init(
                prompt: prompt,
                negativePrompt: negativePrompt,
                width: width,
                height: height,
                steps: steps,
                cfgScale: 1.0
            ))
            
            Mirage.setProgressCallback(nil)
            return image
        } catch {
            let detail = detailedMirageError(error)
            lastError = detail
            Mirage.setProgressCallback(nil)
            throw NSError(domain: "Mirage", code: 500,
                          userInfo: [NSLocalizedDescriptionKey: detail])
        }
    }
    
    func unload() {
        engine = nil
        loadedModelName = nil
    }
}
