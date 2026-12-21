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
    func generateImage(prompt: String, activeChat: Chat, ollamaKit: OllamaKit? = nil) {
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
        // Assistant de prompt (Ollama) : "" = désactivé
        let assistantModel = UserDefaults.standard.string(forKey: "imagePromptAssistantModel") ?? ""
        let host = activeChat.host ?? Defaults[.defaultHost]
        
        generationTask = Task {
            defer { self.loading = nil }
            
            do {
                // Assistant de prompt : Ollama réécrit la demande en prompt d'image détaillé
                var promptForMirage = prompt
                var promptNote: String? = nil
                if !assistantModel.isEmpty, let ollamaKit {
                    self.tempResponse = "Amélioration du prompt…"
                    let enhanced = try? await self.enhanceImagePrompt(prompt, model: assistantModel, ollamaKit: ollamaKit)
                    // Libère la mémoire d'Ollama avant de lancer Mirage
                    await self.unloadOllamaModel(assistantModel, host: host)
                    guard !Task.isCancelled, currentGenerationID == myGenerationID else { return }
                    if let enhanced, !enhanced.isEmpty {
                        promptForMirage = enhanced
                    } else {
                        promptNote = "Assistant de prompt indisponible : votre texte d'origine a été utilisé."
                    }
                    self.tempResponse = ""
                }
                
                let cgImage = try await ImageGenerator.shared.generate(
                    prompt: promptForMirage,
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
                
                // Texte affiché sous l'image : demande d'origine, prompt amélioré et remarque éventuelle
                var responseText = "Image générée : \(prompt)"
                if promptForMirage != prompt { responseText += "\n\nPrompt utilisé : \(promptForMirage)" }
                if let promptNote { responseText += "\n\n\(promptNote)" }
                let finalResponseText = responseText
                
                await MainActor.run {
                    newMessage.generatedImageBase64 = png.base64EncodedString()
                    newMessage.response = finalResponseText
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
    // MARK: - Assistant de prompt d'image (Ollama)
    // Demande au modèle choisi de réécrire la demande en prompt d'image détaillé
    private func enhanceImagePrompt(_ userPrompt: String, model: String, ollamaKit: OllamaKit) async throws -> String {
        let instruction = "You write prompts for a text-to-image model. Rewrite the user's request as one single detailed English prompt: subject, setting, lighting, camera or art style, mood. Maximum 80 words. Reply with the prompt only, without quotes, titles or explanations."
        let request = OKChatRequestData(model: model, messages: [
            OKChatRequestData.Message(role: .system, content: instruction),
            OKChatRequestData.Message(role: .user, content: userPrompt)
        ])
        
        var result = ""
        for try await chunk in ollamaKit.chat(data: request) {
            if Task.isCancelled { break }
            result += chunk.message?.content ?? ""
        }
        
        // Retire le raisonnement éventuel (<think>…</think>) et les guillemets autour du prompt
        let withoutThinking = result.replacing(/<think>[\s\S]*?<\/think>/, with: "")
        let cleaned = withoutThinking.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”")))
        return String(cleaned.prefix(1000))
    }
    
    // Décharge un modèle de la mémoire d'Ollama (keep_alive = 0)
    private func unloadOllamaModel(_ model: String, host: String) async {
        guard let baseURL = URL(string: host) else { return }
        var request = URLRequest(url: baseURL.appendingPathComponent("api/generate"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 10
        let body: [String: Any] = ["model": model, "keep_alive": 0]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        _ = try? await URLSession.shared.data(for: request)
    }
    
    // Améliore le texte saisi avec le modèle assistant, puis le décharge d'Ollama (nil si échec)
    func improveTextPrompt(_ text: String, model: String, ollamaKit: OllamaKit, host: String) async -> String? {
        let instruction = "Tu améliores des messages destinés à un assistant IA. Réécris le message de l'utilisateur pour le rendre précis et structuré, sans changer son sens et dans la même langue. Ne réponds pas à la demande. Réponds uniquement avec le message amélioré, sans guillemets ni commentaire."
        let request = OKChatRequestData(model: model, messages: [
            OKChatRequestData.Message(role: .system, content: instruction),
            OKChatRequestData.Message(role: .user, content: text)
        ])
        
        var result = ""
        do {
            for try await chunk in ollamaKit.chat(data: request) {
                result += chunk.message?.content ?? ""
            }
        } catch {
            await unloadOllamaModel(model, host: host)
            return nil
        }
        await unloadOllamaModel(model, host: host)
        
        // Retire le raisonnement éventuel (<think>…</think>)
        let withoutThinking = result.replacing(/<think>[\s\S]*?<\/think>/, with: "")
        let cleaned = withoutThinking.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
    
    func regenerateImage(activeChat: Chat, ollamaKit: OllamaKit? = nil) {
        guard let lastMessage = messages.last, lastMessage.isImageGeneration else { return }
        let prompt = lastMessage.prompt
        modelContext.delete(lastMessage)
        self.messages.removeLast()
        generateImage(prompt: prompt, activeChat: activeChat, ollamaKit: ollamaKit)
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
