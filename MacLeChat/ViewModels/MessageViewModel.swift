/// ViewModels/MessageViewModel.swift

import Defaults
import Foundation
import OllamaKit
import SwiftData
import AppKit

@MainActor
@Observable
final class MessageViewModel {
    private var modelContext: ModelContext
    private var generationTask: Task<Void, Never>?
    private var currentGenerationID: UUID = UUID()
    
    var messages: [Message] = []
    var tempResponse: String = ""
    var loading: MessageViewModelLoading? = nil
    var error: MessageViewModelError? = nil
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    func load(of chat: Chat?) {
        guard let chat = chat else { return }
        let chatId = chat.id
        let predicate = #Predicate<Message> { $0.chat?.id == chatId }
        let sortDescriptor = SortDescriptor(\Message.createdAt)
        let fetchDescriptor = FetchDescriptor<Message>(predicate: predicate, sortBy: [sortDescriptor])
        
        self.loading = .load
        do {
            defer { self.loading = nil }
            self.messages = try self.modelContext.fetch(fetchDescriptor)
        } catch {
            self.error = .load(error.localizedDescription)
        }
    }
    
    func generate(_ ollamaKit: OllamaKit, activeChat: Chat, prompt: String, aiPrompt: String? = nil, imagesBase64: [String]? = nil, attachmentNames: [String]? = nil, usedWebSearch: Bool = false) {
        generationTask?.cancel()
        generationTask = nil
        
        let myGenerationID = UUID()
        currentGenerationID = myGenerationID
        
        self.loading = .generate
        self.tempResponse = ""
        self.error = nil
        
        let newMessage = Message(prompt: prompt)
        newMessage.chat = activeChat
        newMessage.imagesBase64 = imagesBase64
        newMessage.attachmentNames = attachmentNames
        newMessage.fullPrompt = aiPrompt
        newMessage.usedWebSearch = usedWebSearch
        
        modelContext.insert(newMessage)
        self.messages.append(newMessage)
        
        // ✅ NOUVEAU : Renommage instantané du chat avec le début du prompt
        if activeChat.name == "New Chat" || activeChat.name.isEmpty || activeChat.name == "Nouvelle conversation" {
            let shortTitle = prompt.prefix(40).trimmingCharacters(in: .whitespacesAndNewlines)
            activeChat.name = String(shortTitle) + (prompt.count > 40 ? "…" : "")
            activeChat.modifiedAt = .now
            try? modelContext.save()
        }
        
        generationTask = Task {
            defer { self.loading = nil }
            
            do {
                var requestMessages = [OKChatRequestData.Message]()
                
                if let systemPrompt = activeChat.systemPrompt, !systemPrompt.isEmpty {
                    requestMessages.append(OKChatRequestData.Message(role: .system, content: systemPrompt))
                }
                
                for msg in self.messages {
                    if let response = msg.response, response.contains("_CANCELLED_") { continue }
                    let contentToSend = msg.fullPrompt ?? msg.prompt
                    requestMessages.append(OKChatRequestData.Message(role: .user, content: contentToSend, images: msg.imagesBase64))
                    if let response = msg.response {
                        requestMessages.append(OKChatRequestData.Message(role: .assistant, content: response))
                    }
                }
                
                let request = OKChatRequestData(model: activeChat.model, messages: requestMessages)
                
                for try await chunk in ollamaKit.chat(data: request) {
                    if Task.isCancelled || currentGenerationID != myGenerationID { return }
                    
                    tempResponse = tempResponse + (chunk.message?.content ?? "")
                    
                    if chunk.done {
                        newMessage.response = tempResponse
                        activeChat.modifiedAt = .now
                        tempResponse = ""
                        if self.messages.count == 1 { generateTitle(ollamaKit, activeChat: activeChat) }
                    }
                }
                
                if currentGenerationID == myGenerationID && !tempResponse.isEmpty {
                    if tempResponse.matches(of: /<\/?think>/).count == 1 { tempResponse += "\n</think>\n" }
                    if tempResponse.matches(of: /```/).count % 2 == 1 { tempResponse += "\n```\n" } else { tempResponse += "\n\n---\n" }
                    tempResponse += "\n_CANCELLED_"
                    newMessage.response = tempResponse
                    activeChat.modifiedAt = .now
                    tempResponse = ""
                }
            } catch {
                if currentGenerationID == myGenerationID {
                    self.error = .generate(error.localizedDescription)
                }
            }
        }
    }
    
    func regenerate(_ ollamaKit: OllamaKit, activeChat: Chat) {
        guard let lastMessage = messages.last else { return }
        lastMessage.response = nil
        
        generationTask?.cancel()
        generationTask = nil
        
        let myGenerationID = UUID()
        currentGenerationID = myGenerationID
        
        self.loading = .generate
        self.error = nil
        self.tempResponse = ""
        
        generationTask = Task {
            defer { self.loading = nil }
            
            do {
                let data = lastMessage.toOKChatRequestData(messages: self.messages)
                
                for try await chunk in ollamaKit.chat(data: data) {
                    if Task.isCancelled || currentGenerationID != myGenerationID { return }
                    
                    tempResponse = tempResponse + (chunk.message?.content ?? "")
                    
                    if chunk.done {
                        lastMessage.response = tempResponse
                        activeChat.modifiedAt = .now
                        tempResponse = ""
                    }
                }
                
                if currentGenerationID == myGenerationID && !tempResponse.isEmpty {
                    if tempResponse.matches(of: /<\/?think>/).count == 1 { tempResponse += "\n</think>\n" }
                    if tempResponse.matches(of: /```/).count % 2 == 1 { tempResponse += "\n```\n" } else { tempResponse += "\n\n---\n" }
                    tempResponse += "\n_CANCELLED_"
                    lastMessage.response = tempResponse
                    activeChat.modifiedAt = .now
                    tempResponse = ""
                }
            } catch {
                if currentGenerationID == myGenerationID {
                    self.error = .generate(error.localizedDescription)
                }
            }
        }
    }
    
    private func generateTitle(_ ollamaKit: OllamaKit, activeChat: Chat) {
        var requestMessages = [OKChatRequestData.Message]()
        for message in messages {
            let userMessage = OKChatRequestData.Message(role: .user, content: message.prompt)
            let assistantMessage = OKChatRequestData.Message(role: .assistant, content: message.response ?? "")
            requestMessages.append(userMessage)
            requestMessages.append(assistantMessage)
        }
        let userMessage = OKChatRequestData.Message(role: .user, content: "Just reply with a short title about this conversation. One line maximum. No markdown.")
        requestMessages.append(userMessage)
        
        generationTask = Task {
            defer { self.loading = nil }
            activeChat.name = "Nouvelle conversation"
            var title: String = ""
            do {
                var isReasoningContent = false
                for try await chunk in ollamaKit.chat(data: OKChatRequestData(model: activeChat.model, messages: requestMessages)) {
                    if Task.isCancelled { break }
                    guard let content = chunk.message?.content else { continue }
                    if content.contains("<think>") { isReasoningContent = true; continue }
                    if content.contains("</think>") { isReasoningContent = false; continue }
                    if !isReasoningContent {
                        title += content
                        if title.isEmpty == false { activeChat.name = title.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)) }
                    }
                    if chunk.done { activeChat.modifiedAt = .now }
                }
            } catch {
                self.error = .generateTitle(error.localizedDescription)
            }
        }
    }
    
    func cancelGeneration() {
        generationTask?.cancel()
        generationTask = nil
        
        currentGenerationID = UUID()
        
        if let lastMessage = self.messages.last, lastMessage.response == nil {
            modelContext.delete(lastMessage)
            self.messages.removeLast()
            try? modelContext.save()
        }
        
        self.tempResponse = ""
        self.loading = nil
    }
    
    // MARK: - Mirage Image Generation
    func generateImage(prompt: String, activeChat: Chat) {
        generationTask?.cancel()
        generationTask = nil
        
        let myGenerationID = UUID()
        currentGenerationID = myGenerationID
        
        self.loading = .generate
        self.tempResponse = ""
        self.error = nil
        
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedPrompt.isEmpty {
            let title = String(trimmedPrompt.prefix(40))
            activeChat.name = title.count < trimmedPrompt.count ? title + "…" : title
            activeChat.modifiedAt = .now
            try? modelContext.save()
        }
        
        let newMessage = Message(prompt: prompt)
        newMessage.chat = activeChat
        newMessage.isImageGeneration = true
        modelContext.insert(newMessage)
        self.messages.append(newMessage)
        
        // ✅ Lecture des paramètres d'image (y compris le prompt négatif)
        let width = UserDefaults.standard.integer(forKey: "imageResolution") > 0 ? UserDefaults.standard.integer(forKey: "imageResolution") : 512
        let steps = UserDefaults.standard.integer(forKey: "imageSteps") > 0 ? UserDefaults.standard.integer(forKey: "imageSteps") : 4
        let negativePrompt = UserDefaults.standard.string(forKey: "negativePrompt") ?? ""
        
        generationTask = Task {
            defer { self.loading = nil }
            
            do {
                let cgImage = try await ImageGenerator.shared.generate(
                    prompt: prompt,
                    negativePrompt: negativePrompt, // ✅ Transmission ici
                    width: width,
                    height: width,
                    steps: steps
                ) { progress in
                    Task { @MainActor in
                        self.tempResponse = "Génération : \(Int(progress * 100)) %"
                    }
                }
                
                let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
                guard let tiff = nsImage.tiffRepresentation,
                      let bitmap = NSBitmapImageRep(data: tiff),
                      let png = bitmap.representation(using: .png, properties: [:]) else {
                    throw NSError(domain: "ImageGeneration", code: -1,
                                  userInfo: [NSLocalizedDescriptionKey: "Impossible de convertir l'image."])
                }
                
                await MainActor.run {
                    newMessage.generatedImageBase64 = png.base64EncodedString()
                    newMessage.response = "Image générée : \(prompt)"
                    activeChat.modifiedAt = .now
                    self.tempResponse = ""
                    try? self.modelContext.save()
                }
            } catch {
                await MainActor.run {
                    let meaningfulDetail = error.localizedDescription
                    self.error = .generate("Erreur Mirage : \(meaningfulDetail)")
                    newMessage.response = "Erreur : \(meaningfulDetail)"
                    self.tempResponse = ""
                    try? self.modelContext.save()
                }
            }
        }
    }
    
    func regenerateImage(activeChat: Chat) {
        guard let lastMessage = messages.last, lastMessage.isImageGeneration else { return }
        let prompt = lastMessage.prompt
        modelContext.delete(lastMessage)
        self.messages.removeLast()
        generateImage(prompt: prompt, activeChat: activeChat)
    }
}

enum MessageViewModelLoading {
    case load
    case generate
}

enum MessageViewModelError: Error {
    case load(String)
    case generate(String)
    case generateTitle(String)
}
