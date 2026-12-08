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
    var generatedImageBase64: String?
    var attachmentNames: [String]?
    var isImageGeneration: Bool = false
    var isHidden: Bool = false // Conservé dans le contexte Ollama mais masqué dans l'interface.
    
    // Indique si ce message a déclenché une recherche DuckDuckGo.
    var usedWebSearch: Bool = false
    
    var chat: Chat?
    
    init(prompt: String) {
        self.prompt = prompt
        self.createdAt = Date()
    }
    
    func toOKChatRequestData(messages: [Message]) -> OKChatRequestData {
        var requestMessages = [OKChatRequestData.Message]()
        for message in messages {
            let contentToSend = message.fullPrompt ?? message.prompt
            let userMessage = OKChatRequestData.Message(role: .user, content: contentToSend, images: message.imagesBase64)
            let assistantMessage = OKChatRequestData.Message(role: .assistant, content: message.response ?? "")
            requestMessages.append(userMessage)
            requestMessages.append(assistantMessage)
        }
        return OKChatRequestData(model: chat?.model ?? "", messages: requestMessages)
    }
}