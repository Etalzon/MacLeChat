// Extensions/Defaults+Keys.swift

import Defaults
import Foundation
import AppKit.NSFont

extension Defaults.Keys {
    static let defaultChatName = Key<String>("defaultChatName", default: "Nouvelle conversation")
    static let defaultModel = Key<String>("defaultModel", default: "")
    static let defaultHost = Key<String>("defaultHost", default: "http://localhost:11434")
    static let fontSize = Key<Double>("fontSize", default: NSFont.systemFontSize)
    static let defaultSystemPrompt = Key<String>("defaultSystemPrompt", default: "Vous êtes MacLeChat, un assistant utile.")
    static let defaultPersonaID = Key<String>("defaultPersonaID", default: ChatPersona.generalist.rawValue)
    static let defaultTemperature = Key<Double>("defaultTemperature", default: 0.7)
    static let defaultTopP = Key<Double>("defaultTopP", default: 0.9)
    static let defaultTopK = Key<Int>("defaultTopK", default: 40)
    
    static let codeHighlightingEnabled = Key<Bool>("codeHighlightingEnabled", default: true)
    static let webSearchEnabled = Key<Bool>("webSearchEnabled", default: true)
}
