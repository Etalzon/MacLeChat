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
    static let defaultTemperature = Key<Double>("defaultTemperature", default: 0.3)
    static let defaultTopP = Key<Double>("defaultTopP", default: 0.9)
    static let defaultTopK = Key<Int>("defaultTopK", default: 40)
    static let defaultNumCtx = Key<Int>("defaultNumCtx", default: 16384)
    static let defaultRepeatPenalty = Key<Double>("defaultRepeatPenalty", default: 1.5)
    
    // ✅ NOUVEAU : Thème personnalisé
    static let accentColorHex = Key<String>("accentColorHex", default: "#8A2BE2") // Violet par défaut
    static let appearanceMode = Key<String>("appearanceMode", default: "auto") // "auto", "light", "dark"
    
    static let tagDefinitions = Key<[TagDefinition]>("tagDefinitions", default: [])
    static let promptDefinitions = Key<[PromptDefinition]>("promptDefinitions", default: PromptDefinition.defaults)
    static let hiddenDiffusionModels = Key<[String]>("hiddenDiffusionModels", default: [])
}
