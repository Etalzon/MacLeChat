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
    var loadedModelName: String?

    private var engine: Engine?

    private var modelDirectory: String {
        DiffusionModelsLocation.directoryPath
    }

    private init() {}

    private func loadEngine() async throws -> Engine {

        let selectedModel = "z_image_turbo_bf16.safetensors"

        if let existing = engine, loadedModelName == selectedModel {
            return existing
        }

        let fm = FileManager.default

        let diffusionURL = URL(
            fileURLWithPath: "\(modelDirectory)/z_image_turbo_bf16.safetensors"
        )

        let vaeURL = URL(
            fileURLWithPath: "\(modelDirectory)/ae.safetensors"
        )

        let encoderURL = URL(
            fileURLWithPath: "\(modelDirectory)/qwen_3_4b.safetensors"
        )

        for url in [diffusionURL, vaeURL, encoderURL] {

            var isDirectory: ObjCBool = false

            guard fm.fileExists(
                atPath: url.path,
                isDirectory: &isDirectory
            ), !isDirectory.boolValue else {
                throw NSError(
                    domain: "Mirage",
                    code: 404,
                    userInfo: [
                        NSLocalizedDescriptionKey:
                            "Fichier introuvable : \(url.path)"
                    ]
                )
            }

            do {
                let handle = try FileHandle(forReadingFrom: url)
                _ = try handle.read(upToCount: 1)
                try handle.close()
            } catch {
                throw NSError(
                    domain: "Mirage",
                    code: 403,
                    userInfo: [
                        NSLocalizedDescriptionKey:
                            "Accès en lecture refusé : \(url.path)"
                    ]
                )
            }
        }

        let models = ModelFiles(
            diffusionModel: diffusionURL,
            vae: vaeURL,
            textEncoder: encoderURL
        )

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

            if let reason,
               !reason.isEmpty,
               reason != nsError.localizedDescription {
                return "\(nsError.localizedDescription) — \(reason)"
            }
        }

        return "\(String(describing: error)) — \(error.localizedDescription)"
    }

    func generate(
        prompt: String,
        negativePrompt: String = "",
        width: Int = 512,
        height: Int = 512,
        steps: Int = 4,
        onProgress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws -> CGImage {

        isGenerating = true
        progress = 0.0
        lastError = nil

        defer {
            isGenerating = false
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

            throw NSError(
                domain: "Mirage",
                code: 500,
                userInfo: [
                    NSLocalizedDescriptionKey: detail
                ]
            )
        }
    }

    func unload() {
        engine = nil
        loadedModelName = nil
    }
}
