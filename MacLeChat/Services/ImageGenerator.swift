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
    
    // Lu à chaque utilisation : le chemin peut changer dans les préférences
    private var modelDirectory: String { DiffusionModelsLocation.directoryPath }
    private var engine: Engine?
    private var loadedModelName: String?
    
    // Tâche qui libère le moteur après un temps d'inactivité (pour pouvoir éjecter le SSD)
    private var unloadTask: Task<Void, Never>?
    
    // Vrai tant que le moteur Mirage garde les fichiers du SSD ouverts
    var isModelLoaded: Bool { engine != nil }
    
    private init() {}
    
    private func loadEngine() async throws -> Engine {
        let selectedModel = UserDefaults.standard.string(forKey: "selectedDiffusionModel") ?? "z-image-turbo-Q3_K_M.gguf"
        
        if let existing = engine, loadedModelName == selectedModel {
            return existing
        }
        let fm = FileManager.default
        
        // Le SSD doit être branché : aucun modèle n'est stocké sur le Mac
        guard DiffusionModelsLocation.isAvailable else {
            throw NSError(domain: "Mirage", code: 404,
                          userInfo: [NSLocalizedDescriptionKey: "Dossier des modèles introuvable : \(modelDirectory). Vérifiez que le SSD est branché."])
        }
        
        // ✅ Détection du type de modèle
        let isSakuraOrQwen = selectedModel.localizedCaseInsensitiveContains("sakura")
        || selectedModel.localizedCaseInsensitiveContains("qwen")
        
        let diffusionURL = URL(fileURLWithPath: "\(modelDirectory)/\(selectedModel)")
        
        let vaeURL: URL
        let encoderURL: URL
        
        if isSakuraOrQwen {
            // Fichiers Qwen-Image 2.1 / Sakura
            vaeURL = URL(fileURLWithPath: "\(modelDirectory)/qwen_image_2.1_vae_bf16.safetensors")
            
            let encoderCandidates = [
                "Sakura-TextEncoder-Qwen3VL-8B-Uncensored-8bit-8.11GiB.gguf",
                "Sakura-TextEncoder-Qwen3VL-8B-Uncensored-4bit-4.68GiB.gguf"
            ]
            
            if let found = encoderCandidates
                .map({ URL(fileURLWithPath: "\(modelDirectory)/\($0)") })
                .first(where: { fm.fileExists(atPath: $0.path) }) {
                encoderURL = found
            } else {
                // Recherche générique d'un encodeur Qwen3VL/Sakura
                let contents = (try? fm.contentsOfDirectory(
                    at: URL(fileURLWithPath: modelDirectory),
                    includingPropertiesForKeys: nil
                )) ?? []
                
                if let generic = contents.first(where: {
                    let name = $0.lastPathComponent.lowercased()
                    return (name.contains("textencoder") || name.contains("qwen3vl")) && name.hasSuffix(".gguf")
                }) {
                    encoderURL = generic
                } else {
                    encoderURL = URL(fileURLWithPath: "\(modelDirectory)/\(encoderCandidates[0])")
                }
            }
        } else {
            // Fichiers Z-Image-Turbo d'origine
            vaeURL = URL(fileURLWithPath: "\(modelDirectory)/ae.safetensors")
            encoderURL = URL(fileURLWithPath: "\(modelDirectory)/Qwen3-4B-Instruct-2507-Q4_K_M.gguf")
        }
        
        // Vérification existence + accès lecture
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
    
    func generate(prompt: String, negativePrompt: String = "", width: Int = 512, height: Int = 512, steps: Int = 4, onProgress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> CGImage {
        isGenerating = true
        progress = 0.0
        lastError = nil
        // Une génération démarre : on annule la libération programmée
        unloadTask?.cancel()
        defer {
            isGenerating = false
            scheduleUnload()
        }
        
        do {
            let engine = try await loadEngine()
            
            Mirage.setProgressCallback { step, total, _ in
                let value = Double(step) / Double(total)
                Task { @MainActor in
                    self.progress = value
                    onProgress(value)
                }
            }
            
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
    
    // Programme la libération du moteur 60 s après la dernière génération
    private func scheduleUnload() {
        unloadTask?.cancel()
        unloadTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled else { return }
            self?.unload()
        }
    }
    
    func unload() {
        engine = nil
        loadedModelName = nil
    }
}
