/// ViewModels/ChatViewModel.swift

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

    // Modèles de diffusion (images)
    var diffusionModels: [String] = []

    private static let imageModelKeywords = ["z-image"]

    // Modèles « z-image » pour l'assistant d'image
    var imagePromptModels: [String] = []
    
    // Petits modèles texte pour l'assistant de prompt
    var smallModels: [String] = []

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    var folders: [String] {
        let allFolders = chats.compactMap { $0.folderName }
        return Array(Set(allFolders)).sorted()
    }

    func load() {
        do {
            let descriptor = FetchDescriptor<Chat>(
                sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)]
            )
            self.chats = try modelContext.fetch(descriptor)
        } catch {
            self.error = .load(error.localizedDescription)
        }
    }

    func cleanupEmptyChats() {
        let emptyChats = chats.filter { $0.messages.isEmpty }

        for chat in emptyChats {
            modelContext.delete(chat)
            self.chats.removeAll { $0.id == chat.id }
        }

        if !emptyChats.isEmpty {
            try? modelContext.save()
        }
    }

    func fetchModels(_ ollamaKit: OllamaKit) {
        self.loading = .fetchModels

        Task {
            do {
                let models = try await ollamaKit.models()
                let allNames = models.models.map { $0.name }

                let modelNames = allNames.filter { name in
                    !ChatViewModel.imageModelKeywords.contains {
                        name.lowercased().contains($0)
                    }
                }

                let promptModelNames = allNames.filter { name in
                    ChatViewModel.imageModelKeywords.contains {
                        name.lowercased().contains($0)
                    }
                }

                // 6 Go maximum, sans les modèles d'embedding ni les modèles distants
                let smallModelNames = models.models
                    .filter { modelNames.contains($0.name) }
                    .filter { $0.size > 100_000_000 && $0.size <= 6_000_000_000 }
                    .map { $0.name }
                    .filter { !$0.lowercased().contains("embed") }
                
                // Modèle servi par llama-server, s'il est lancé
                let llamaModels = await llamaServerModels()
                
                await MainActor.run {
                    // Modèles Ollama + llama-server
                    self.models = modelNames + llamaModels
                    self.imagePromptModels = promptModelNames
                    self.smallModels = smallModelNames

                    if case .fetchModels = self.error {
                        self.error = nil
                    }

                    self.loading = nil
                }
            } catch {
                // llama-server reste utilisable si Ollama est fermé
                let llamaModels = await llamaServerModels()

                await MainActor.run {
                    self.models = llamaModels
                    self.error = llamaModels.isEmpty
                        ? .fetchModels(NetworkErrorMessage.describe(error, service: "Ollama"))
                        : nil
                    self.loading = nil
                }
            }
        }
    }

    // MARK: - Modèle llama-server
    private func llamaServerModels() async -> [String] {
        // Visible dès que les fichiers sont présents
        LlamaServerManager.shared.isInstalled ? [LlamaServerService.modelName] : []
    }
    
    // MARK: - Modèles de diffusion

    func fetchDiffusionModels() {
        let modelDir = DiffusionModelsLocation.directoryPath
        let hidden = Defaults[.hiddenDiffusionModels]

        guard !modelDir.isEmpty else {
            diffusionModels = []
            return
        }

        let files = (try? FileManager.default.contentsOfDirectory(
            atPath: modelDir
        )) ?? []

        let found = files.filter { name in
            let lower = name.lowercased()

            let isGGUF = lower.hasSuffix(".gguf")
                && !lower.contains("qwen3-4b-instruct")

            let isZImageSafetensors =
                lower == "z_image_turbo_bf16.safetensors"

            return (isGGUF || isZImageSafetensors)
                && !hidden.contains(name)
        }

        diffusionModels = found.sorted()
    }

    var allDiffusionModels: [String] {
        let modelDir = DiffusionModelsLocation.directoryPath

        guard !modelDir.isEmpty,
              let files = try? FileManager.default.contentsOfDirectory(
                atPath: modelDir
              ) else {
            return []
        }

        return files.filter { name in
            let lower = name.lowercased()

            return (
                lower.hasSuffix(".gguf")
                && !lower.contains("qwen3-4b-instruct")
            ) || lower == "z_image_turbo_bf16.safetensors"
        }.sorted()
    }

    func toggleDiffusionModel(_ name: String) {
        var hidden = Defaults[.hiddenDiffusionModels]

        if hidden.contains(name) {
            hidden.removeAll { $0 == name }
        } else {
            hidden.append(name)
        }

        Defaults[.hiddenDiffusionModels] = hidden
        fetchDiffusionModels()
    }

    func isDiffusionModelHidden(_ name: String) -> Bool {
        Defaults[.hiddenDiffusionModels].contains(name)
    }

    func create(model: String) {
        let newChat = Chat(model: model)

        // ✅ Désactivé par défaut pour une nouvelle conversation (même réglage que Réglages → Général)
        newChat.isWebSearchEnabled = UserDefaults.standard.object(forKey: "defaultWebSearchEnabled") as? Bool ?? false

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

    // Suppression groupée par identifiants
    func remove(ids: Set<UUID>) {
        let doomed = chats.filter { ids.contains($0.id) }
        if let activeChat, ids.contains(activeChat.id) {
            self.activeChat = nil
        }
        chats.removeAll { ids.contains($0.id) }
        selectedChats = selectedChats.filter { !ids.contains($0.id) }
        doomed.forEach { modelContext.delete($0) }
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
        let trimmedName = folderNameTemp.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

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
                newChat.isWebSearchEnabled = UserDefaults.standard.object(forKey: "defaultWebSearchEnabled") as? Bool ?? false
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

    func summaryMessages(for chat: Chat) -> [OKChatRequestData.Message] {
        var requestMessages = [OKChatRequestData.Message]()

        // Les résumés précédents, masqués, font partie de la mémoire
        for msg in chat.messages.sorted(by: { $0.createdAt < $1.createdAt }) {

            let contentToSend = msg.fullPrompt ?? msg.prompt

            requestMessages.append(
                OKChatRequestData.Message(role: .user, content: contentToSend)
            )

            if let response = msg.response {
                requestMessages.append(
                    OKChatRequestData.Message(role: .assistant, content: response)
                )
            }
        }

        let promptResume = """
        Rédige en français une fiche de reprise de cette conversation, sans inventer.
        Inclus : le projet et ses objectifs, les consignes que j'ai données, les décisions prises,
        la liste des fichiers avec leur chemin, la dernière version complète du code de chaque
        fichier, les erreurs non résolues, la dernière étape faite et la prochaine.
        """

        requestMessages.append(
            OKChatRequestData.Message(role: .user, content: promptResume)
        )

        return requestMessages
    }

    func continueWithSummary(chat: Chat, ollamaKit: OllamaKit) async {
        self.isSummarizing = true
        defer { self.isSummarizing = false }

        let requestMessages = summaryMessages(for: chat)
        var request = OKChatRequestData(
            model: chat.model,
            messages: requestMessages
        )
        // Même contexte que la conversation, pour ne pas la tronquer
        let options = OKCompletionOptions(numCtx: chat.numCtx, temperature: 0.2)
        request.options = options

        var summary = ""

        do {
            // Résumé via llama-server ou Ollama selon le modèle
            if chat.model == LlamaServerService.modelName {
                for try await text in LlamaServerService().chat(messages: requestMessages, options: options) {
                    summary += text
                }
            } else {
                for try await chunk in ollamaKit.chat(data: request) {
                    if let content = chunk.message?.content {
                        summary += content
                    }
                }
            }
        } catch {
            self.error = .load(
                "Impossible de générer le résumé : \(error.localizedDescription)"
            )
            return
        }
        
        // Retire la réflexion du modèle avant d'enregistrer le résumé
        summary = summary.replacing(/<think>[\s\S]*?<\/think>/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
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
        // Conserve le choix des réglages
        newChat.usesModelDefaults = chat.usesModelDefaults
        newChat.folderName = chat.folderName
        newChat.isWebSearchEnabled = chat.isWebSearchEnabled

        let contextMsg = Message(
            prompt: """
            Resume de notre travail precedent :

            \(summary)

            Nous reprenons a partir de la. Dis-moi 'Suivant' pour que je te donne la prochaine instruction.
            """
        )

        contextMsg.response = "Pret. J'ai bien pris connaissance du resume et je suis pret pour la suite du plan."
        contextMsg.isHidden = true

        newChat.messages.append(contextMsg)
        modelContext.insert(newChat)
        self.chats.insert(newChat, at: 0)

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
        // Conserve le choix des réglages
        newChat.usesModelDefaults = chat.usesModelDefaults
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
        // Conserve le choix des réglages
        newChat.usesModelDefaults = chat.usesModelDefaults
        newChat.folderName = chat.folderName
        newChat.isWebSearchEnabled = chat.isWebSearchEnabled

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

    func description(for modelName: String) -> String {
        let key = "modelDescription." + modelName

        if let custom = UserDefaults.standard.string(forKey: key),
           !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return custom
        }

        let lower = modelName.lowercased()

        let visionPatterns = [
            "llava", "vision", "vl", "qwen3.5",
            "mimo", "minicpm-v", "pixtral", "gemma3", "moondream"
        ]

        if visionPatterns.contains(where: { lower.contains($0) }) {
            return "Modèle capable d'analyser des images et du texte."
        }

        return "Modèle généraliste optimisé pour les conversations textuelles."
    }

    func setDescription(_ description: String, for modelName: String) {
        let key = "modelDescription." + modelName
        let trimmed = description.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        if trimmed.isEmpty {
            UserDefaults.standard.removeObject(forKey: key)
        } else {
            UserDefaults.standard.set(trimmed, forKey: key)
        }
    }

    // MARK: - Gestion des Tags

    var activeTagFilter: String? = nil

    var tagDefinitions: [TagDefinition] {
        get { Defaults[.tagDefinitions] }
        set { Defaults[.tagDefinitions] = newValue }
    }

    func createTag(name: String, colorHex: String) {
        let trimmed = name.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmed.isEmpty else { return }

        guard !tagDefinitions.contains(
            where: { $0.name.lowercased() == trimmed.lowercased() }
        ) else {
            return
        }

        var defs = tagDefinitions
        defs.append(TagDefinition(name: trimmed, colorHex: colorHex))
        tagDefinitions = defs
    }

    func deleteTag(name: String) {
        tagDefinitions.removeAll { $0.name == name }

        for chat in chats where chat.tags.contains(name) {
            chat.tags.removeAll { $0 == name }
        }

        if activeTagFilter == name {
            activeTagFilter = nil
        }

        try? modelContext.save()
    }

    func addTag(name: String, to chat: Chat) {
        guard !chat.tags.contains(name) else { return }

        chat.tags.append(name)
        chat.modifiedAt = .now
        try? modelContext.save()
    }

    func removeTag(name: String, from chat: Chat) {
        chat.tags.removeAll { $0 == name }
        chat.modifiedAt = .now
        try? modelContext.save()
    }

    func tagDefinition(for name: String) -> TagDefinition? {
        tagDefinitions.first { $0.name == name }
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
