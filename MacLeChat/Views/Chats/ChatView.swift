/// Views/Chats/Subviews/ChatView.swift

import Defaults
import OllamaKit
import SwiftUI
import ViewCondition
import UniformTypeIdentifiers
import Speech
import AppKit

struct ChatView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    @Environment(MessageViewModel.self) private var messageViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(CodeHighlighter.self) private var codeHighlighter

    @Default(.codeHighlightingEnabled) private var codeHighlightingEnabled
    @Default(.fontSize) private var fontSize

    @State private var ollamaKit: OllamaKit
    @State private var prompt: String = ""
    @State private var scrollProxy: ScrollViewProxy? = nil
    @State private var isPreferencesPresented: Bool = false
    @State private var isDropTargeted: Bool = false
    @State private var isAtBottom = true
    
    @FocusState private var isFocused: Bool
    
    @State private var selectedFileURLs: [URL] = []
    @State private var isFileImporterPresented: Bool = false
    @State private var speechRecognizer = SpeechRecognizer()
    @State private var attachedTexts: [String] = []
    @State private var showNoModelAlert: Bool = false
    @State private var attachmentErrors: [AttachmentError] = []
    @State private var fileProgress: [URL: Double] = [:]
    @State private var showAttachmentErrorAlert: Bool = false
    @State private var webSearchError: String? = nil
    
    // Bouton ✨ Améliorer : assistant choisi, état d'attente et erreur éventuelle
    @AppStorage("textPromptAssistantModel") private var textPromptAssistantModel = ""
    @State private var isImprovingPrompt = false
    @State private var improveError: String?
    // Évite de transformer un texte amélioré (long) en pièce jointe "Texte collé"
    @State private var skipPasteCheck = false
    
    private static let unavailableBaseURL = URL(fileURLWithPath: "/")

    init() {
        let host = Defaults[.defaultHost]
        let baseURL = host.isValidURL()
            ? URL(string: host) ?? Self.unavailableBaseURL
            : Self.unavailableBaseURL
        self._ollamaKit = State(initialValue: OllamaKit(baseURL: baseURL))
    }
    
    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                let visibleMessages = messageViewModel.messages.filter { !$0.isHidden }
                
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(visibleMessages) { message in
                            let isLast = (visibleMessages.last?.id == message.id)
                            
                            VStack {
                                userMessageRow(for: message)
                                assistantMessageRow(for: message, isLast: isLast)
                            }
                            .id(message.id)
                        }
                    
                        Color.clear
                            .frame(height: 1)
                            .id("BOTTOM_SENTINEL")
                            .onAppear { isAtBottom = true }
                            .onDisappear { isAtBottom = false }
                    }
                }
                .id(chatViewModel.activeChat?.id)
                .overlay(alignment: .bottomTrailing) {
                    if !isAtBottom {
                        Button(action: {
                            if let proxy = scrollProxy {
                                scrollToBottom(proxy: proxy, animated: true)
                                isAtBottom = true
                            }
                        }) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 32))
                                .foregroundStyle(.white, Color.accentColor)
                                .background(Circle().fill(Color(NSColor.windowBackgroundColor)))
                                .shadow(radius: 4)
                                .symbolEffect(.pulse, options: .repeating, isActive: messageViewModel.loading == .generate)
                        }
                        .buttonStyle(.plain)
                        .help("Aller en bas")
                        .padding(.trailing, 20)
                        .padding(.bottom, 10)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                
                composerView
            }
            .onAppear { self.scrollProxy = proxy }
            .onChange(of: chatViewModel.activeChat?.id, initial: true) { self.onActiveChatChanged() }
            .onChange(of: messageViewModel.tempResponse) {
                if let proxy = scrollProxy, isAtBottom {
                    scrollToBottom(proxy: proxy, animated: false)
                }
            }
            .onChange(of: messageViewModel.messages.count) {
                if let proxy = scrollProxy {
                    scrollToBottom(proxy: proxy, animated: false)
                }
            }
            .onChange(of: colorScheme, initial: true) { codeHighlighter.colorScheme = colorScheme }
            .onChange(of: fontSize, initial: true) { codeHighlighter.fontSize = fontSize }
            .onChange(of: codeHighlightingEnabled, initial: true) { codeHighlighter.enabled = codeHighlightingEnabled }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, error in
                    if let url = url {
                        DispatchQueue.main.async {
                            if !self.selectedFileURLs.contains(url) {
                                if let validationError = AttachmentValidator.validate(url) {
                                    self.attachmentErrors.append(validationError)
                                    self.showAttachmentErrorAlert = true
                                } else {
                                    self.selectedFileURLs.append(url)
                                }
                            }
                        }
                    }
                }
            }
            return true
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.accentColor, lineWidth: 4)
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .navigationTitle(chatViewModel.activeChat?.name ?? "MacLeChat")
        .navigationSubtitle(chatViewModel.activeChat?.model ?? "Aucun modèle sélectionné")
        .toolbar {
            // ✅ Icône Toggle Right Sidebar dans la barre de titre
            ToolbarItem(placement: .primaryAction) {
                Button(action: {
                    isPreferencesPresented.toggle()
                }) {
                    Image(systemName: "sidebar.trailing")
                }
                .help("Afficher/Masquer la barre latérale droite (préférences)")
            }
        }
        .inspector(isPresented: $isPreferencesPresented) {
            ChatPreferencesView(ollamaKit: $ollamaKit)
                .inspectorColumnWidth(min: 320, ideal: 320)
        }
        .alert("Aucun modèle sélectionné", isPresented: $showNoModelAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Veuillez sélectionner un modèle dans le panneau des préférences avant d'envoyer un message.")
        }
        .alert("Importation impossible", isPresented: $showAttachmentErrorAlert) {
            Button("OK", role: .cancel) {
                attachmentErrors.removeAll()
            }
        } message: {
            if let first = attachmentErrors.first {
                if attachmentErrors.count == 1 {
                    Text(first.localizedDescription)
                } else {
                    Text("\(attachmentErrors.count) fichiers n'ont pas pu être importés.\n\nDétail du premier : \(first.localizedDescription)")
                }
            }
        }
        .alert("Erreur de recherche", isPresented: Binding<Bool>(
            get: { webSearchError != nil },
            set: { if !$0 { webSearchError = nil } }
        )) {
            Button("OK", role: .cancel) { webSearchError = nil }
        } message: {
            if let errorMessage = webSearchError {
                Text(errorMessage)
            }
        }
        .alert("Assistant de prompt", isPresented: Binding(
            get: { improveError != nil },
            set: { if !$0 { improveError = nil } }
        )) {
            Button("OK", role: .cancel) { improveError = nil }
        } message: {
            if let improveError {
                Text(improveError)
            }
        }
    }
    
    // MARK: - Sous-vues
    @ViewBuilder
    private func userMessageRow(for message: Message) -> some View {
        UserMessageView(
            content: message.prompt,
            imagesBase64: message.imagesBase64,
            attachmentNames: message.attachmentNames,
            searchText: chatViewModel.searchText,
            usedWebSearch: message.usedWebSearch,
            copyAction: self.copyAction
        )
        .padding(.top)
        .padding(.horizontal)
        .listRowSeparator(.hidden)
    }
        
    @ViewBuilder
    private func assistantMessageRow(for message: Message, isLast: Bool) -> some View {
        let content = message.response ?? messageViewModel.tempResponse
        
        AssistantMessageView(
            content: content,
            // Image au nouveau ou à l'ancien format
            imageData: message.generatedImage,
            isImageGeneration: message.isImageGeneration,
            isGenerating: messageViewModel.loading == .generate,
            isLastMessage: isLast,
            searchText: chatViewModel.searchText,
            messageId: message.id,
            copyAction: self.copyAction,
            regenerateAction: self.regenerateAction
        )
        .padding(.top).padding(.horizontal).listRowSeparator(.hidden)
        .if(isLast) { view in view.padding(.bottom) }
    }
    
    @ViewBuilder
    private var composerView: some View {
        VStack {
            // Boutons de la bibliothèque de prompts
            PromptChipsView(onSelect: applyPrompt)
            
            HStack(alignment: .bottom) {
                Button(action: { isFileImporterPresented = true }) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(10)
                        .background(Color.gray.opacity(0.2))
                        .clipShape(Circle())
                }
                .disabled(messageViewModel.loading == .generate)
                .buttonStyle(.plain)
                .help("Joindre un fichier ou une image")
                .fileImporter(
                    isPresented: $isFileImporterPresented,
                    allowedContentTypes: [.image, .plainText, .text, .data, .folder],
                    allowsMultipleSelection: true
                ) { result in
                    switch result {
                    case .success(let urls):
                        for url in urls {
                            if !self.selectedFileURLs.contains(url) {
                                if let validationError = AttachmentValidator.validate(url) {
                                    self.attachmentErrors.append(validationError)
                                    self.showAttachmentErrorAlert = true
                                } else {
                                    self.selectedFileURLs.append(url)
                                }
                            }
                        }
                    case .failure(let error):
                        self.attachmentErrors.append(.unreadable(error.localizedDescription))
                        self.showAttachmentErrorAlert = true
                    }
                }

                Button(action: {
                    if speechRecognizer.isRecording { speechRecognizer.stopTranscribing() } else { speechRecognizer.startTranscribing() }
                }) {
                    Image(systemName: speechRecognizer.isRecording ? "mic.fill" : "mic")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(speechRecognizer.isRecording ? .white : .secondary)
                        .padding(10)
                        .background(speechRecognizer.isRecording ? Color.red.opacity(0.8) : Color.gray.opacity(0.2))
                        .clipShape(Circle())
                }
                .disabled(messageViewModel.loading == .generate)
                .buttonStyle(.plain)
                .help(speechRecognizer.isRecording ? "Arrêter la dictée" : "Dicter un message")

                SpellCheckedTextField(
                    text: $prompt,
                    fontSize: fontSize,
                    placeholder: "Écrivez votre message ici",
                    onSubmit: {
                        if !prompt.isEmpty || !selectedFileURLs.isEmpty || !attachedTexts.isEmpty {
                            generateAction()
                        }
                    }
                )
                .frame(minHeight: 36, maxHeight: 100)
                .background(Color(NSColor.controlBackgroundColor))
                .cornerRadius(20)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                )
                .disabled(messageViewModel.loading == .generate)
                .onChange(of: prompt) { oldValue, newValue in
                    if skipPasteCheck { skipPasteCheck = false; return }
                    if newValue.count > 500 && (newValue.count - oldValue.count) > 500 {
                        let addedText = String(newValue.dropFirst(oldValue.count))
                        if !addedText.isEmpty {
                            self.attachedTexts.append(addedText)
                            self.prompt = oldValue
                        }
                    } else if newValue.count > 500 && oldValue.isEmpty {
                        self.attachedTexts.append(newValue)
                        self.prompt = ""
                    }
                }
                .onChange(of: speechRecognizer.transcription) { _, newValue in
                    if speechRecognizer.isRecording { prompt = newValue }
                }
                if !textPromptAssistantModel.isEmpty {
                    Button(action: improvePromptAction) {
                        Group {
                            if isImprovingPrompt {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 18, weight: .semibold))
                            }
                        }
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .padding(10)
                        .background(Color.gray.opacity(0.2))
                        .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Améliorer le message avec l'assistant de prompt")
                    .disabled(isImprovingPrompt
                              || messageViewModel.loading == .generate
                              || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Button(action: generateAction) {
                    Image(systemName: messageViewModel.loading == .generate ? "stop.fill" : "arrow.up")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(10)
                        .background(messageViewModel.loading == .generate ? Color.red : (prompt.isEmpty && selectedFileURLs.isEmpty && attachedTexts.isEmpty ? Color.gray : Color.accentColor))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help(messageViewModel.loading == .generate ? "Arrêter la génération" : "Envoyer le message")
                .disabled(prompt.isEmpty && selectedFileURLs.isEmpty && attachedTexts.isEmpty && messageViewModel.loading != .generate)
            }
            
            // Chargement, erreurs et aide
            ChatStatusView(
                onReloadModels: onActiveChatChanged,
                onRegenerate: regenerateAction
            )
            
            // Textes et fichiers joints
            AttachmentsBarView(
                attachedTexts: $attachedTexts,
                selectedFileURLs: $selectedFileURLs,
                fileProgress: $fileProgress
            )
        }
        .padding(.top, 8).padding(.bottom, 12).padding(.horizontal)
        .visible(if: chatViewModel.activeChat.isNotNil, removeCompletely: true)
    }
    
    // MARK: - Actions
    private func onActiveChatChanged() {
        self.prompt = ""
        self.selectedFileURLs = []
        self.attachedTexts = []
        self.isAtBottom = true
        
        if let activeChat = chatViewModel.activeChat {
            guard let baseURL = validatedHostURL(for: activeChat) else {
                self.ollamaKit = OllamaKit(baseURL: Self.unavailableBaseURL)
                self.chatViewModel.error = .fetchModels("L’adresse de l’hôte Ollama est invalide. Vérifiez les préférences de la conversation.")
                return
            }
            self.ollamaKit = OllamaKit(baseURL: baseURL)
            self.chatViewModel.fetchModels(self.ollamaKit)
        }
        if let scrollProxy {
            scrollToBottom(proxy: scrollProxy, animated: false)
        }
    }
    
    private func copyAction(_ content: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
    }

    private func applyPrompt(_ prompt: PromptDefinition) {
        if self.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.prompt = prompt.content
        } else {
            self.prompt = prompt.content + self.prompt
        }
        DispatchQueue.main.async {
            isFocused = true
        }
    }
    
    private func generateAction() {
        guard let activeChat = chatViewModel.activeChat else { return }
        if messageViewModel.loading == .generate {
            messageViewModel.cancelGeneration()
            return
        }
        
        let currentPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !currentPrompt.isEmpty || !selectedFileURLs.isEmpty || !attachedTexts.isEmpty else {
            self.prompt = ""
            return
        }

        // Demande d'image
        let requestsImage = selectedFileURLs.isEmpty
            && attachedTexts.isEmpty
            && Self.isImageGenerationRequest(currentPrompt)
        if requestsImage {
            self.prompt = ""
            messageViewModel.generateImage(prompt: currentPrompt, activeChat: activeChat, ollamaKit: ollamaKit)
            return
        }

        guard validatedHostURL(for: activeChat) != nil else {
            chatViewModel.error = .fetchModels("L’adresse de l’hôte Ollama est invalide. Vérifiez les préférences de la conversation.")
            return
        }
        guard !activeChat.model.isEmpty else { showNoModelAlert = true; return }
        
        let fileURLs = selectedFileURLs
        let textsToAttach = attachedTexts
        
        self.prompt = ""
        
        Task {
            // Lecture des pièces jointes
            let attachments = await MessagePreparer.loadAttachments(fileURLs) { url, progress in
                fileProgress[url] = progress
            }
            if !attachments.errors.isEmpty {
                attachmentErrors.append(contentsOf: attachments.errors)
                showAttachmentErrorAlert = true
            }
            
            fileProgress.removeAll()
            selectedFileURLs = []
            attachedTexts = []
            
            // Assemblage du prompt, avec recherche web si activée
            let built = await MessagePreparer.buildPrompt(
                question: currentPrompt,
                pastedTexts: textsToAttach,
                fileTexts: attachments.texts,
                webSearchEnabled: activeChat.isWebSearchEnabled
            )
            if let error = built.webSearchError { webSearchError = error }
            
            let names = attachments.names + built.pastedNames
            messageViewModel.generate(
                ollamaKit, activeChat: activeChat, prompt: currentPrompt, aiPrompt: built.aiPrompt,
                imagesBase64: attachments.imagesBase64.isEmpty ? nil : attachments.imagesBase64,
                attachmentNames: names.isEmpty ? nil : names,
                usedWebSearch: built.usedWebSearch
            )
        }
    }
    
    private func improvePromptAction() {
        guard let activeChat = chatViewModel.activeChat else { return }
        let original = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !original.isEmpty, !textPromptAssistantModel.isEmpty,
              validatedHostURL(for: activeChat) != nil else { return }
        
        let host = activeChat.host ?? Defaults[.defaultHost]
        let model = textPromptAssistantModel
        let kit = ollamaKit
        isImprovingPrompt = true
        
        Task {
            let improved = await messageViewModel.improveTextPrompt(original, model: model, ollamaKit: kit, host: host)
            await MainActor.run {
                isImprovingPrompt = false
                if let improved {
                    if prompt.trimmingCharacters(in: .whitespacesAndNewlines) == original {
                        if improved != prompt { skipPasteCheck = true }
                        prompt = improved
                    }
                } else {
                    improveError = "L'assistant « \(model) » n'a pas répondu. Vérifiez qu'Ollama est lancé et que le modèle est installé."
                }
            }
        }
    }
    
    private func regenerateAction() {
        guard let activeChat = chatViewModel.activeChat else { return }
        
        if messageViewModel.messages.last?.isImageGeneration == true {
            messageViewModel.regenerateImage(activeChat: activeChat, ollamaKit: ollamaKit)
            return
        }
        
        guard
              validatedHostURL(for: activeChat) != nil,
              !activeChat.model.isEmpty else {
            if let activeChat = chatViewModel.activeChat, validatedHostURL(for: activeChat) == nil {
                chatViewModel.error = .fetchModels("L’adresse de l’hôte Ollama est invalide. Vérifiez les préférences de la conversation.")
            }
            return
        }
        if messageViewModel.loading == .generate { messageViewModel.cancelGeneration() } else { messageViewModel.regenerate(ollamaKit, activeChat: activeChat) }
        prompt = ""
    }

    static func isImageGenerationRequest(_ prompt: String) -> Bool {
        let normalizedPrompt = prompt
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let words = normalizedPrompt
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
        guard let firstWord = words.first else { return false }
        
        let drawingVerbs: Set<String> = ["dessine", "dessiner", "draw", "illustre", "illustrer"]
        let creationVerbs: Set<String> = ["cree", "creer", "genere", "generer", "generate"]
        let visualWords: Set<String> = [
            "image", "images", "dessin", "dessins", "illustration", "illustrations",
            "photo", "photos", "photographie", "photographies", "picture", "pictures",
            "portrait", "portraits"
        ]
        let length = normalizedPrompt.count
        
        if drawingVerbs.contains(firstWord) { return length <= 300 }
        if creationVerbs.contains(firstWord) {
            return words.prefix(6).contains(where: { visualWords.contains($0) })
        }
        return length <= 120 && words.contains(where: { visualWords.contains($0) })
    }

    private func validatedHostURL(for chat: Chat) -> URL? {
        let host = chat.host ?? Defaults[.defaultHost]
        guard host.isValidURL() else { return nil }
        return URL(string: host)
    }

    private func scrollToBottom(proxy: ScrollViewProxy, animated: Bool = true) {
        guard !messageViewModel.messages.isEmpty else { return }
        
        if animated {
            withAnimation {
                proxy.scrollTo("BOTTOM_SENTINEL", anchor: .bottom)
            }
        } else {
            proxy.scrollTo("BOTTOM_SENTINEL", anchor: .bottom)
        }
    }
}
