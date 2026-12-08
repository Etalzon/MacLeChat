// ViewModels/MessageViewModel.swift

import Defaults
import Foundation
import OllamaKit
import SwiftData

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

    func generateImage(prompt: String, activeChat: Chat) {
        let newMessage = Message(prompt: prompt)
        newMessage.chat = activeChat
        newMessage.isImageGeneration = true
        if messages.isEmpty, activeChat.name == Defaults[.defaultChatName] {
            let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            activeChat.name = String(trimmedPrompt.prefix(60))
            if trimmedPrompt.count > 60 {
                activeChat.name += "…"
            }
        }
        activeChat.modifiedAt = .now
        modelContext.insert(newMessage)
        messages.append(newMessage)
        requestImage(prompt: prompt, activeChat: activeChat, message: newMessage)
    }

    func regenerateImage(activeChat: Chat) {
        guard let message = messages.last, message.isImageGeneration else { return }
        message.generatedImageBase64 = nil
        message.response = nil
        requestImage(prompt: message.prompt, activeChat: activeChat, message: message)
    }

    private func requestImage(prompt: String, activeChat: Chat, message: Message) {
        generationTask?.cancel()

        let myGenerationID = UUID()
        currentGenerationID = myGenerationID
        loading = .generate
        tempResponse = "Création de l’image avec ComfyUI…"
        error = nil

        let onProgress: @Sendable (String) async -> Void = { [weak self] progress in
            await MainActor.run {
                guard let self, self.currentGenerationID == myGenerationID else { return }
                self.tempResponse = progress
            }
        }

        generationTask = Task {
            defer {
                if currentGenerationID == myGenerationID {
                    loading = nil
                    tempResponse = ""
                }
            }

            do {
                let imageData = try await ComfyUIImageGenerationService().generate(
                    prompt: prompt,
                    onProgress: onProgress
                )
                guard !Task.isCancelled, currentGenerationID == myGenerationID else { return }
                message.generatedImageBase64 = imageData.base64EncodedString()
                message.response = ""
                activeChat.modifiedAt = .now
            } catch is CancellationError {
                return
            } catch {
                guard currentGenerationID == myGenerationID else { return }
                self.error = .generate(error.localizedDescription)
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
