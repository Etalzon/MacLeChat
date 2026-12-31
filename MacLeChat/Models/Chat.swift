/// Models/Chat.swift

import Defaults
import Foundation
import SwiftData

@Model
final class Chat: Identifiable {
    @Attribute(.unique) var id: UUID = UUID()
    
    var name: String
    var model: String
    var host: String?
    var systemPrompt: String?
    var personaID: String?
    var temperature: Double?
    var topP: Double?
    var topK: Int?
    var folderName: String?
    var numCtx: Int?
    var repeatPenalty: Double?
    // Vrai : le modèle garde ses propres réglages
    var usesModelDefaults: Bool = false
    
    var isWebSearchEnabled: Bool = true
    var isVerboseModeEnabled: Bool = false
    
    // ✅ NOUVEAU : Tags colorés (liste des noms de tags associés au chat)
    var tags: [String] = []
    
    var createdAt: Date = Date.now
    var modifiedAt: Date = Date.now
    
    @Relationship(deleteRule: .cascade)
    var messages: [Message] = []
    
    init(model: String) {
        self.name = Defaults[.defaultChatName]
        self.model = model
        self.host = Defaults[.defaultHost]
        self.systemPrompt = nil
        self.personaID = Defaults[.defaultPersonaID]
        
        self.temperature = Defaults[.defaultTemperature]
        self.topP = Defaults[.defaultTopP]
        self.topK = Defaults[.defaultTopK]
        self.numCtx = Defaults[.defaultNumCtx]
        self.repeatPenalty = Defaults[.defaultRepeatPenalty]
        
        // Réglages du rôle par défaut
        applyPersonaSettings()
    }

    // MARK: - Application du rôle
    // Rôle connu : son prompt et ses réglages. Sinon : ceux du modèle
    func applyPersonaSettings() {
        guard let persona = ChatPersona(rawValue: personaID ?? "") else {
            usesModelDefaults = true
            return
        }
        systemPrompt = persona.systemPrompt
        
        let sampling = persona.sampling
        temperature = sampling.temperature
        topP = sampling.topP
        topK = sampling.topK
        repeatPenalty = sampling.repeatPenalty
        usesModelDefaults = false
    }
    
    func synchronizeVerboseMode() {
        isVerboseModeEnabled = systemPrompt?
            .components(separatedBy: .newlines)
            .contains(where: { $0.trimmingCharacters(in: .whitespaces) == Self.verboseModeDirective }) ?? false
    }

    func setVerboseModeEnabled(_ enabled: Bool) {
        let currentPrompt = systemPrompt ?? ""
        let promptWithoutDirective = currentPrompt
            .components(separatedBy: .newlines)
            .filter { $0.trimmingCharacters(in: .whitespaces) != Self.verboseModeDirective }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if enabled {
            let basePrompt = promptWithoutDirective.isEmpty
                ? Defaults[.defaultSystemPrompt]
                : promptWithoutDirective
            systemPrompt = "\(basePrompt)\n\(Self.verboseModeDirective)"
        } else {
            systemPrompt = promptWithoutDirective.isEmpty ? nil : promptWithoutDirective
        }
        isVerboseModeEnabled = enabled
    }

    private static let verboseModeDirective = "Développe toujours tes réponses en plusieurs paragraphes, ne t'arrête pas avant d'avoir tout expliqué."
    
    @Transient var firstMessage: Message? {
        return messages.sorted { $0.createdAt < $1.createdAt }.first
    }
}
