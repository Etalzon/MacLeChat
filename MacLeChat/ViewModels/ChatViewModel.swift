// ViewModels/ChatViewModel.swift

import Defaults
import Foundation
import SwiftData
import OllamaKit

@MainActor
@Observable
final class ChatViewModel {
    private var modelContext: ModelContext
    
    var chats: [Chat] = []
    var activeChat: Chat?
    var selectedChats: Set<Chat> = []
    var models: [String] = []
    
    var searchText: String = ""
    var shouldFocusPrompt: Bool = false
    
    var isRenameChatPresented: Bool = false
    var chatNameTemp: String = ""
    
    var isDeleteConfirmationPresented: Bool = false
    
    var isFolderNamePresented: Bool = false
    var folderNameTemp: String = ""
    var folderNameBeingRenamed: String?
    var folderNamePendingDeletion: String?
    var isDeleteFolderConfirmationPresented: Bool = false
    
    var loading: ChatViewModelLoading? = nil
    var error: ChatViewModelError? = nil
    
    var isSummarizing: Bool = false
    var summaryError: String?
    
    // ✅ NOUVEAU : Capacités réelles des modèles (vision, completion, tools...)
    var modelCapabilities: [String: Set<String>] = [:]
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    var folders: [String] {
        let allFolders = chats.compactMap { $0.folderName }
        return Array(Set(allFolders)).sorted()
    }
    
    func load() {
        do {
            let descriptor = FetchDescriptor<Chat>(sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)])
            self.chats = try modelContext.fetch(descriptor)
        } catch {
            self.error = .load(error.localizedDescription)
        }
    }
    
    func fetchModels(_ ollamaKit: OllamaKit) {
        self.loading = .fetchModels
        Task {
            do {
                let models = try await ollamaKit.models()
                let modelNames = models.models.map { $0.name }
                
                // ✅ NOUVEAU : Récupérer les capacités de chaque modèle
                var capabilities: [String: Set<String>] = [:]
                for name in modelNames {
                    capabilities[name] = await fetchCapabilities(for: name)
                }
                
                await MainActor.run {
                    self.models = modelNames
                    self.modelCapabilities = capabilities
                    self.loading = nil
                }
            } catch {
                await MainActor.run {
                    self.error = .fetchModels(error.localizedDescription)
                    self.loading = nil
                }
            }
        }
    }
    
    // ✅ NOUVEAU : Interroge /api/show pour obtenir les capacités réelles
    private func fetchCapabilities(for modelName: String) async -> Set<String> {
        guard let url = URL(string: (Defaults[.defaultHost]) + "/api/show") else {
            return []
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: Any] = ["name": modelName]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let caps = json["capabilities"] as? [String] {
                return Set(caps)
            }
        } catch {
            print("Erreur fetchCapabilities pour \(modelName): \(error)")
        }
        return []
    }
    
    // ✅ NOUVEAU : Vérifie si un modèle supporte la vision
    func isVisionModel(_ name: String) -> Bool {
        if let caps = modelCapabilities[name] {
            return caps.contains("vision")
        }
        // Fallback sur les patterns si l'API n'a rien retourné
        let lower = name.lowercased()
        let patterns = ["llava", "vision", "vl", "qwen3.5", "mimo", "minicpm-v", "pixtral", "gemma3", "moondream"]
        return patterns.contains { lower.contains($0) }
    }
    
    func create(model: String) {
        let newChat = Chat(model: model)
        modelContext.insert(newChat)
        self.chats.insert(newChat, at: 0)
        self.activeChat = newChat
        self.selectedChats = [newChat]
        self.shouldFocusPrompt = true
    }
    
    func remove() {
        for chat in selectedChats {
            modelContext.delete(chat)
            if let index = chats.firstIndex(of: chat) {
                chats.remove(at: index)
            }
        }
        selectedChats.removeAll()
        activeChat = nil
        try? modelContext.save()
    }
    
    func rename() {
        if let activeChat = activeChat {
            activeChat.name = chatNameTemp
            activeChat.modifiedAt = .now
            try? modelContext.save()
        }
    }
    
    func moveChat(chat: Chat, to folder: String?) {
        chat.folderName = folder
        try? modelContext.save()
    }
    
    func addFolder() {
        folderNameTemp = ""
        folderNameBeingRenamed = nil
        isFolderNamePresented = true
    }
    
    func editFolder(_ name: String) {
        folderNameTemp = name
        folderNameBeingRenamed = name
        isFolderNamePresented = true
    }
    
    func saveFolder() {
        let trimmedName = folderNameTemp.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            isFolderNamePresented = false
            return
        }
        
        if let oldName = folderNameBeingRenamed {
            // Renaming a folder updates all chats assigned to it.
            for chat in chats where chat.folderName == oldName {
                chat.folderName = trimmedName
            }
        } else {
            // Creating a folder moves the active chat into it.
            if let activeChat = activeChat {
                activeChat.folderName = trimmedName
            } else {
                // Si aucun chat actif, on crée un nouveau chat dans ce dossier
                let newChat = Chat(model: Defaults[.defaultModel])
                newChat.folderName = trimmedName
                modelContext.insert(newChat)
                self.chats.insert(newChat, at: 0)
                self.activeChat = newChat
                self.selectedChats = [newChat]
            }
        }
        
        isFolderNamePresented = false
        folderNameTemp = ""
        try? modelContext.save()
    }
    
    func deletePendingFolder() {
        if let folder = folderNamePendingDeletion {
            for chat in chats where chat.folderName == folder {
                chat.folderName = nil
            }
        }
        folderNamePendingDeletion = nil
        try? modelContext.save()
    }
    
    func continueWithSummary(chat: Chat, ollamaKit: OllamaKit) async {
        self.isSummarizing = true
        self.summaryError = nil
        defer { self.isSummarizing = false }
        
        let request = OKChatRequestData(model: chat.model, messages: summaryMessages(for: chat))

        var summary = ""
        do {
            for try await chunk in ollamaKit.chat(data: request) {
                if let content = chunk.message?.content {
                    summary += content
                }
            }

            let trimmedSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedSummary.isEmpty else {
                throw ChatViewModelError.summary("Le modèle n’a renvoyé aucun résumé. Vérifiez Ollama puis réessayez.")
            }

            let newChat = Chat(model: chat.model)
            newChat.name = "\(chat.name) (Suite Résumé)"
            newChat.host = chat.host
            newChat.systemPrompt = chat.systemPrompt
            newChat.personaID = chat.personaID
            newChat.temperature = chat.temperature
            newChat.topP = chat.topP
            newChat.topK = chat.topK
            newChat.numCtx = chat.numCtx
            newChat.repeatPenalty = chat.repeatPenalty
            newChat.folderName = chat.folderName
            newChat.isWebSearchEnabled = chat.isWebSearchEnabled
            newChat.isVerboseModeEnabled = chat.isVerboseModeEnabled

            let contextMsg = Message(prompt: "Résumé de notre travail précédent :\n\n\(trimmedSummary)\n\nNous reprenons à partir de là. Dis-moi « Suivant » pour que je te donne la prochaine instruction.")
            contextMsg.response = "J’ai pris connaissance du résumé et je suis prêt pour la suite."
            contextMsg.isHidden = true
            newChat.messages.append(contextMsg)

            modelContext.insert(newChat)
            do {
                try modelContext.save()
            } catch {
                modelContext.delete(newChat)
                throw error
            }

            chats.insert(newChat, at: 0)
            activeChat = newChat
            selectedChats = [newChat]
            shouldFocusPrompt = true
        } catch {
            summaryError = "Impossible de continuer avec le résumé : \(error.localizedDescription)"
        }
    }

    func summaryMessages(for chat: Chat) -> [OKChatRequestData.Message] {
        var requestMessages = [OKChatRequestData.Message]()
        
        for msg in chat.messages
            .filter({ !$0.isHidden })
            .sorted(by: { $0.createdAt < $1.createdAt }) {
            let contentToSend = msg.fullPrompt ?? msg.prompt
            requestMessages.append(OKChatRequestData.Message(role: .user, content: contentToSend))
            if let response = msg.response {
                requestMessages.append(OKChatRequestData.Message(role: .assistant, content: response))
            }
        }
        
        let promptResume = """
        Resume cette conversation en 5 lignes maximum.
        Inclus : decisions prises, code final, derniere etape faite, prochaine etape.
        """
        requestMessages.append(OKChatRequestData.Message(role: .user, content: promptResume))
        return requestMessages
    }
    
    func duplicateChat(chat: Chat) {
        let newChat = Chat(model: chat.model)
        newChat.name = "\(chat.name) (Avec historique)"
        newChat.host = chat.host
        newChat.systemPrompt = chat.systemPrompt
        newChat.personaID = chat.personaID
        newChat.temperature = chat.temperature
        newChat.topP = chat.topP
        newChat.topK = chat.topK
        newChat.numCtx = chat.numCtx
        newChat.repeatPenalty = chat.repeatPenalty
        newChat.folderName = chat.folderName
        newChat.isWebSearchEnabled = chat.isWebSearchEnabled
        newChat.isVerboseModeEnabled = chat.isVerboseModeEnabled
        
        for msg in chat.messages.sorted(by: { $0.createdAt < $1.createdAt }) {
            let newMsg = Message(prompt: msg.prompt)
            newMsg.response = msg.response
            newMsg.fullPrompt = msg.fullPrompt
            newMsg.usedWebSearch = msg.usedWebSearch
            newMsg.generatedImageBase64 = msg.generatedImageBase64
            newMsg.isImageGeneration = msg.isImageGeneration
            newMsg.isHidden = true
            newChat.messages.append(newMsg)
        }
        
        modelContext.insert(newChat)
        self.chats.insert(newChat, at: 0)
        try? modelContext.save()
        self.activeChat = newChat
        self.selectedChats = [newChat]
    }
    
    func startFreshChat(chat: Chat) {
        let newChat = Chat(model: chat.model)
        newChat.name = "\(chat.name) (Sans historique)"
        newChat.host = chat.host
        newChat.systemPrompt = chat.systemPrompt
        newChat.personaID = chat.personaID
        newChat.temperature = chat.temperature
        newChat.topP = chat.topP
        newChat.topK = chat.topK
        newChat.numCtx = chat.numCtx
        newChat.repeatPenalty = chat.repeatPenalty
        newChat.folderName = chat.folderName
        newChat.isWebSearchEnabled = chat.isWebSearchEnabled
        newChat.isVerboseModeEnabled = chat.isVerboseModeEnabled
        
        modelContext.insert(newChat)
        self.chats.insert(newChat, at: 0)
        try? modelContext.save()
        self.activeChat = newChat
        self.selectedChats = [newChat]
    }
    
    func removeTemporaryChat(chatToRemove: Chat) {
        if chatToRemove.messages.isEmpty {
            modelContext.delete(chatToRemove)
            if let index = chats.firstIndex(of: chatToRemove) {
                chats.remove(at: index)
            }
        }
    }
}

enum ChatViewModelLoading {
    case load
    case fetchModels
}

enum ChatViewModelError: Error {
    case load(String)
    case fetchModels(String)
    case summary(String)
}
