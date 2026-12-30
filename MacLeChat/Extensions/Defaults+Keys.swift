/// Extensions/Defaults+Keys.swift

import Defaults
import Foundation
import AppKit.NSFont

extension Defaults.Keys {
    static let defaultHost = Key<String>("defaultHost", default: "http://localhost:11434")
    static let defaultModel = Key<String>("defaultModel", default: "gemma4:12b-mlx")
    static let defaultChatName = Key<String>("defaultChatName", default: "New Chat")
    static let defaultPersonaID = Key<String>("defaultPersonaID", default: "")
    static let defaultSystemPrompt = Key<String>("defaultSystemPrompt", default: "Tu es MacLeChat, un assistant utile.")
    static let fontSize = Key<Double>("fontSize", default: 14.0)
    static let codeHighlightingEnabled = Key<Bool>("codeHighlightingEnabled", default: true)
    
    // ✅ NOUVEAU : Paramètres de génération par défaut
    // Assez basse pour le code, sans favoriser les boucles
    static let defaultTemperature = Key<Double>("defaultTemperature", default: 0.6)
    static let defaultTopP = Key<Double>("defaultTopP", default: 0.9)
    static let defaultTopK = Key<Int>("defaultTopK", default: 40)
    static let defaultNumCtx = Key<Int>("defaultNumCtx", default: 16384)
    // Valeur modérée : une forte pénalité abîme le code
    static let defaultRepeatPenalty = Key<Double>("defaultRepeatPenalty", default: 1.1)
    
    // ✅ NOUVEAU : Thème personnalisé
    static let accentColorHex = Key<String>("accentColorHex", default: "#8A2BE2") // Violet par défaut
    static let appearanceMode = Key<String>("appearanceMode", default: "auto") // "auto", "light", "dark"
    
    static let tagDefinitions = Key<[TagDefinition]>("tagDefinitions", default: [])
    static let promptDefinitions = Key<[PromptDefinition]>("promptDefinitions", default: PromptDefinition.defaults)
    static let hiddenDiffusionModels = Key<[String]>("hiddenDiffusionModels", default: [])
    // Dossier des modèles d'images (SSD externe, peut être un lien symbolique)
    static let diffusionModelsPath = Key<String>(
        "diffusionModelsPath",
        default: "/Volumes/Samsung 1T/OllaModel/Model_Generation_image_Mirage"
    )
}

// MARK: - Dossier des modèles d'images
@MainActor
enum DiffusionModelsLocation {
    // Chemin saisi dans les préférences (~ accepté)
    static var configuredPath: String {
        (Defaults[.diffusionModelsPath].trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
    }

    // Chemin réel : suit les liens symboliques (dossier ou volume)
    static var directoryPath: String {
        let path = configuredPath
        guard !path.isEmpty else { return "" }
        return URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }

    // Vrai si le dossier existe (SSD branché)
    static var isAvailable: Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: directoryPath, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
