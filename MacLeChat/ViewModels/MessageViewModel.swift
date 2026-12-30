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
    // Ancienne réponse gardée pendant une régénération
    private var regenerationBackup: (message: Message, response: String)?
    
    var messages: [Message] = []
    var tempResponse: String = ""
    var loading: MessageViewModelLoading? = nil
    var error: MessageViewModelError? = nil
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    private func cleanResponse(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "_CANCELLED_", with: "")
        
        if let closeRange = result.range(of: "</think>", options: .backwards) {
            let after = String(result[closeRange.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            
            if !after.isEmpty {
                return after
            }
            
            result = result.replacingOccurrences(of: "<think>", with: "")
            result = result.replacingOccurrences(of: "</think>", with: "")
            let fallback = result.trimmingCharacters(in: .whitespacesAndNewlines)
            return fallback.isEmpty
                ? "⚠️ Réponse vide : le modèle a terminé dans sa phase de réflexion. Relancez ou reformulez la demande."
                : fallback
        }
        
        if result.contains("<think>") {
            result = result.replacingOccurrences(of: "<think>", with: "")
            let fallback = result.trimmingCharacters(in: .whitespacesAndNewlines)
            return fallback.isEmpty
                ? "⚠️ Réponse vide : réflexion interrompue. Relancez ou augmentez le contexte."
                : fallback
        }
        
        let cleaned = result.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty
            ? "⚠️ Réponse vide. Relancez la génération."
            : cleaned
    }
    
    // MARK: - Réglages du modèle
    // Convertit les réglages de la conversation au format Ollama
    private func completionOptions(for chat: Chat) -> OKCompletionOptions {
        OKCompletionOptions(
            numCtx: chat.numCtx,
            repeatPenalty: chat.repeatPenalty,
            temperature: chat.temperature,
            topK: chat.topK,
            topP: chat.topP
        )
    }
    
    // MARK: - Choix du serveur (Ollama ou llama-server)
    nonisolated private func responseStream(_ ollamaKit: OllamaKit, request: OKChatRequestData) -> AsyncThrowingStream<(content: String, done: Bool), Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if request.model == LlamaServerService.modelName {
                        for try await text in LlamaServerService().chat(messages: request.messages) {
                            continuation.yield((content: text, done: false))
                        }
                    } else {
                        for try await chunk in ollamaKit.chat(data: request) {
                            continuation.yield((content: chunk.message?.content ?? "", done: chunk.done))
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            // Annulation transmise au serveur
            continuation.onTermination = { _ in task.cancel() }
        }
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
                    let contentToSend = msg.fullPrompt ?? msg.prompt
                    requestMessages.append(OKChatRequestData.Message(role: .user, content: contentToSend, images: msg.imagesBase64))
                    if let response = msg.response {
                        let cleaned = cleanResponse(response)
                        if !cleaned.isEmpty {
                            requestMessages.append(OKChatRequestData.Message(role: .assistant, content: cleaned))
                        }
                    }
                }
                
                // Requête avec les réglages de la conversation
                var request = OKChatRequestData(model: activeChat.model, messages: requestMessages)
                request.options = completionOptions(for: activeChat)
                
                // Flux Ollama ou llama-server selon le modèle
                for try await chunk in responseStream(ollamaKit, request: request) {
                    if Task.isCancelled || currentGenerationID != myGenerationID {
                        if !tempResponse.isEmpty {
                            newMessage.response = cleanResponse(tempResponse)
                            activeChat.modifiedAt = .now
                            try? modelContext.save()
                        }
                        return
                    }
                    
                    // Texte reçu
                    tempResponse = tempResponse + chunk.content
                    
                    if chunk.done {
                        newMessage.response = cleanResponse(tempResponse)
                        activeChat.modifiedAt = .now
                        tempResponse = ""
                        try? modelContext.save()
                        if self.messages.count == 1 { generateTitle(ollamaKit, activeChat: activeChat) }
                    }
                }
                
                if currentGenerationID == myGenerationID && !tempResponse.isEmpty {
                    if tempResponse.matches(of: /<\/?think>/).count == 1 { tempResponse += "\n</think>\n" }
                    if tempResponse.matches(of: /```/).count % 2 == 1 { tempResponse += "\n```\n" }
                    newMessage.response = cleanResponse(tempResponse)
                    activeChat.modifiedAt = .now
                    try? modelContext.save()
                    tempResponse = ""
                    // Titre pour llama-server, qui n'envoie pas de signal de fin
                    if self.messages.count == 1 { generateTitle(ollamaKit, activeChat: activeChat) }
                }
            } catch {
                if currentGenerationID == myGenerationID {
                    self.error = .generate(error.localizedDescription)
                    newMessage.response = "Erreur : \(error.localizedDescription)"
                    activeChat.modifiedAt = .now
                    try? modelContext.save()
                }
            }
        }
    }
    
    // MARK: -
    func regenerate(_ ollamaKit: OllamaKit, activeChat: Chat) {
        guard let lastMessage = messages.last else { return }
        // Sauvegarde de la réponse avant de l'effacer
        if let response = lastMessage.response {
            regenerationBackup = (lastMessage, response)
        }
        lastMessage.response = nil
        
        generationTask?.cancel()
        generationTask = nil
        
        let myGenerationID = UUID()
        currentGenerationID = myGenerationID
        
        self.loading = .generate
        self.error = nil
        self.tempResponse = ""
        
        generationTask = Task {
            // Seule la génération en cours peut retirer l'indicateur
            defer { if currentGenerationID == myGenerationID { self.loading = nil } }
            
            do {
                var requestMessages = [OKChatRequestData.Message]()
                
                if let systemPrompt = activeChat.systemPrompt, !systemPrompt.isEmpty {
                    requestMessages.append(OKChatRequestData.Message(role: .system, content: systemPrompt))
                }
                
                for msg in self.messages {
                    let contentToSend = msg.fullPrompt ?? msg.prompt
                    requestMessages.append(OKChatRequestData.Message(role: .user, content: contentToSend, images: msg.imagesBase64))
                    if let response = msg.response {
                        let cleaned = cleanResponse(response)
                        if !cleaned.isEmpty {
                            requestMessages.append(OKChatRequestData.Message(role: .assistant, content: cleaned))
                        }
                    }
                }
                
                let request = OKChatRequestData(model: activeChat.model, messages: requestMessages)
                
                // Flux Ollama ou llama-server selon le modèle
                for try await chunk in responseStream(ollamaKit, request: request) {
                    if Task.isCancelled || currentGenerationID != myGenerationID {
                        if !tempResponse.isEmpty {
                            lastMessage.response = cleanResponse(tempResponse)
                            activeChat.modifiedAt = .now
                            try? modelContext.save()
                        }
                        return
                    }
                    
                    // Texte reçu
                    tempResponse = tempResponse + chunk.content
                    
                    if chunk.done {
                        lastMessage.response = cleanResponse(tempResponse)
                        activeChat.modifiedAt = .now
                        tempResponse = ""
                        try? modelContext.save()
                    }
                }
                
                if currentGenerationID == myGenerationID && !tempResponse.isEmpty {
                    if tempResponse.matches(of: /<\/?think>/).count == 1 { tempResponse += "\n</think>\n" }
                    if tempResponse.matches(of: /```/).count % 2 == 1 { tempResponse += "\n```\n" }
                    lastMessage.response = cleanResponse(tempResponse)
                    activeChat.modifiedAt = .now
                    try? modelContext.save()
                    tempResponse = ""
                }
            } catch {
                if currentGenerationID == myGenerationID {
                    self.error = .generate(error.localizedDescription)
                    lastMessage.response = "Erreur : \(error.localizedDescription)"
                    activeChat.modifiedAt = .now
                    try? modelContext.save()
                }
            }
        }
    }
    
    // MARK: - Titre automatique
    // Le titre court reste en place tant que le modèle n'a rien renvoyé
    private func generateTitle(_ ollamaKit: OllamaKit, activeChat: Chat) {
        var requestMessages = [OKChatRequestData.Message]()
        for message in messages {
            let userMessage = OKChatRequestData.Message(role: .user, content: message.prompt)
            let cleanedResponse = cleanResponse(message.response ?? "")
            let assistantMessage = OKChatRequestData.Message(role: .assistant, content: cleanedResponse)
            requestMessages.append(userMessage)
            requestMessages.append(assistantMessage)
        }
        let userMessage = OKChatRequestData.Message(role: .user, content: "Just reply with a short title about this conversation. One line maximum. No markdown.")
        requestMessages.append(userMessage)
        
        // Mêmes réglages pour éviter un rechargement du modèle
        var titleRequest = OKChatRequestData(model: activeChat.model, messages: requestMessages)
        titleRequest.options = completionOptions(for: activeChat)
        let request = titleRequest
        
        // Identifiant de la génération qui a demandé le titre
        let myGenerationID = currentGenerationID
        
        generationTask = Task {
            defer { if currentGenerationID == myGenerationID { self.loading = nil } }
            var title: String = ""
            do {
                var isReasoningContent = false
                // Flux Ollama ou llama-server selon le modèle
                for try await chunk in responseStream(ollamaKit, request: request) {
                    if Task.isCancelled { break }
                    let content = chunk.content
                    if content.contains("<think>") { isReasoningContent = true; continue }
                    if content.contains("</think>") { isReasoningContent = false; continue }
                    if !isReasoningContent {
                        title += content
                        // Un titre vide ne remplace jamais le titre court
                        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                        if !cleanedTitle.isEmpty { activeChat.name = cleanedTitle }
                    }
                }
                activeChat.modifiedAt = .now
                try? modelContext.save()
            } catch {
                self.error = .generateTitle(error.localizedDescription)
            }
        }
    }
    
    // MARK: -
    func cancelGeneration() {
        generationTask?.cancel()
        generationTask = nil
        
        currentGenerationID = UUID()
        
        if let lastMessage = self.messages.last {
            if lastMessage.response == nil && !tempResponse.isEmpty {
                lastMessage.response = cleanResponse(tempResponse)
                try? modelContext.save()
            } else if lastMessage.response == nil, let backup = regenerationBackup, backup.message === lastMessage {
                // Stop avant le premier mot : on restaure l'ancienne réponse
                lastMessage.response = backup.response
                try? modelContext.save()
            } else if lastMessage.response == nil {
                modelContext.delete(lastMessage)
                self.messages.removeLast()
                try? modelContext.save()
            }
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
        
        let width = UserDefaults.standard.integer(forKey: "imageResolution") > 0 ? UserDefaults.standard.integer(forKey: "imageResolution") : 512
        let steps = UserDefaults.standard.integer(forKey: "imageSteps") > 0 ? UserDefaults.standard.integer(forKey: "imageSteps") : 4
        let negativePrompt = UserDefaults.standard.string(forKey: "negativePrompt") ?? ""
        let assistantModel = UserDefaults.standard.string(forKey: "imagePromptAssistantModel") ?? ""
        let host = activeChat.host ?? Defaults[.defaultHost]
        
        generationTask = Task {
            defer { self.loading = nil }
            
            do {
                var promptForMirage = prompt
                var promptNote: String? = nil
                if !assistantModel.isEmpty, let ollamaKit {
                    self.tempResponse = "Amélioration du prompt…"
                    let enhanced = try? await self.enhanceImagePrompt(prompt, model: assistantModel, ollamaKit: ollamaKit)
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
                    negativePrompt: negativePrompt,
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
        
        let withoutThinking = result.replacing(/<think>[\s\S]*?<\/think>/, with: "")
        let cleaned = withoutThinking.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”")))
        return String(cleaned.prefix(1000))
    }
    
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
