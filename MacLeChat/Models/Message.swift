// Models/Message.swift

import Foundation
import SwiftData
import OllamaKit

@Model
final class Message {
    var id: UUID = UUID()
    var prompt: String = ""
    var fullPrompt: String?
    var response: String?
    var createdAt: Date = Date()
    
    var imagesBase64: [String]?
    var attachmentNames: [String]?
    var isHidden: Bool = false
    var usedWebSearch: Bool = false
    
    // ✅ NOUVEAU : Pour la génération d'images
    var isImageGeneration: Bool = false
    var generatedImageBase64: String?
    
    // Image générée, enregistrée hors de la base si elle est volumineuse
    @Attribute(.externalStorage) var generatedImageData: Data?
    
    // MARK: - Lecture de l'image
    // Nouveau format en priorité, sinon ancienne image en base64
    var generatedImage: Data? {
        generatedImageData ?? generatedImageBase64.flatMap { Data(base64Encoded: $0) }
    }
    
    var chat: Chat?
    
    init(prompt: String) {
        self.prompt = prompt
        self.createdAt = Date()
    }
    
    func toOKChatRequestData(messages: [Message]) -> OKChatRequestData {
        var requestMessages = [OKChatRequestData.Message]()
        for message in messages {
            // On ignore les messages d'image dans l'historique texte
            if message.isImageGeneration { continue }
            
            let contentToSend = message.fullPrompt ?? message.prompt
            let userMessage = OKChatRequestData.Message(role: .user, content: contentToSend, images: message.imagesBase64)
            let assistantMessage = OKChatRequestData.Message(role: .assistant, content: message.response ?? "")
            requestMessages.append(userMessage)
            requestMessages.append(assistantMessage)
        }
        return OKChatRequestData(model: chat?.model ?? "", messages: requestMessages)
    }
}
