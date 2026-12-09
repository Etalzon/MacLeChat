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
    
    /// ✅ NOUVEAU : Descriptions personnalisées (persistées dans UserDefaults)
    var customModelDescriptions: [String: String] = [:]
    private let modelDescriptionsKey = "customModelDescriptions"
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        loadCustomDescriptions()  /// ✅ Charge les descriptions sauvegardées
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
                await MainActor.run {
                    self.models = modelNames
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
    
    /// ✅ NOUVEAU : Charger les descriptions depuis UserDefaults
    func loadCustomDescriptions() {
        if let data = UserDefaults.standard.data(forKey: modelDescriptionsKey),
           let dict = try? JSONDecoder().decode([String: String].self, from: data) {
            self.customModelDescriptions = dict
        }
    }
    
    /// ✅ NOUVEAU : Sauvegarder une description personnalisée
    func setDescription(_ description: String, for modelName: String) {
        if description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            customModelDescriptions.removeValue(forKey: modelName)
        } else {
            customModelDescriptions[modelName] = description
        }
        if let data = try? JSONEncoder().encode(customModelDescriptions) {
            UserDefaults.standard.set(data, forKey: modelDescriptionsKey)
        }
    }
    
    /// ✅ NOUVEAU : Récupérer la description (custom > auto > fallback)
    func description(for modelName: String) -> String {
        // 1. Description personnalisée par l'utilisateur
        if let custom = customModelDescriptions[modelName], !custom.isEmpty {
            return custom
        }
        // 2. Description automatique par pattern
        let lower = modelName.lowercased()
        if lower.contains("coder") || lower.contains("code") {
            return "Développement et génération de code."
        }
        if lower.contains("deepseek-r1") {
            return "Raisonnement complexe, résolution de problèmes."
        }
        if lower.contains("qwen3.5") || lower.contains("qwen") {
            return "Modèle Qwen polyvalent."
        }
        if lower.contains("mimo") {
            return "Multimodal : vision et texte."
        }
        if lower.contains("llava") || lower.contains("vision") || lower.contains("vl") {
            return "Vision : analyse et description d'images."
        }
        if lower.contains("gemma") {
            return "Assistant polyvalent, compréhension et analyse de documents."
        }
        if lower.contains("llama") {
            return "Assistant généraliste polyvalent."
        }
        if lower.contains("mistral") || lower.contains("mixtral") {
            return "Raisonnement rapide et efficace."
        }
        if lower.contains("phi") {
            return "Raisonnement mathématique et scientifique."
        }
        if lower.contains("heretic") || lower.contains("uncensored") || lower.contains("trial") {
            return "Modèle expérimental non censuré."
        }
        return "Modèle personnalisé."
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
            for chat in chats where chat.folderName == oldName {
                chat.folderName = trimmedName
            }
        } else {
            if let activeChat = activeChat {
                activeChat.folderName = trimmedName
            } else {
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
    
    /// ✅ OPTIMISÉ : Continuer avec Résumé sans consommer trop de tokens
    func continueWithSummary(chat: Chat, ollamaKit: OllamaKit) async {
        self.isSummarizing = true
        defer { self.isSummarizing = false }
        
        var requestMessages = [OKChatRequestData.Message]()
        
        for msg in chat.messages.sorted(by: { $0.createdAt < $1.createdAt }) {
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
        
        let request = OKChatRequestData(model: chat.model, messages: requestMessages)
        
        var summary = ""
        do {
            for try await chunk in ollamaKit.chat(data: request) {
                if let content = chunk.message?.content {
                    summary += content
                }
            }
        } catch {
            self.error = .load("Impossible de générer le résumé : \(error.localizedDescription)")
            return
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
        
        let contextMsg = Message(prompt: "Resume de notre travail precedent :\n\n\(summary)\n\nNous reprenons a partir de la. Dis-moi 'Suivant' pour que je te donne la prochaine instruction.")
        contextMsg.response = "Pret. J'ai bien pris connaissance du resume et je suis pret pour la suite du plan."
        contextMsg.isHidden = true
        newChat.messages.append(contextMsg)
        
        modelContext.insert(newChat)
        try? modelContext.save()
        self.activeChat = newChat
        self.selectedChats = [newChat]
        self.shouldFocusPrompt = true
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
        
        for msg in chat.messages.sorted(by: { $0.createdAt < $1.createdAt }) {
            let newMsg = Message(prompt: msg.prompt)
            newMsg.response = msg.response
            newMsg.fullPrompt = msg.fullPrompt
            newMsg.usedWebSearch = msg.usedWebSearch
            newMsg.isHidden = true
            newChat.messages.append(newMsg)
        }
        
        modelContext.insert(newChat)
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
        
        modelContext.insert(newChat)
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
}
