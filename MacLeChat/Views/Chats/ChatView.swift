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
    @Default(.promptDefinitions) private var promptDefinitions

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
    @State private var exportError: String?
    
    // Bouton ✨ Améliorer : assistant choisi, état d'attente et erreur éventuelle
    @AppStorage("textPromptAssistantModel") private var textPromptAssistantModel = ""
    @State private var isImprovingPrompt = false
    @State private var improveError: String?
    // Évite de transformer un texte amélioré (long) en pièce jointe "Texte collé"
    @State private var skipPasteCheck = false
    
    private static let unavailableBaseURL = URL(fileURLWithPath: "/")

    enum ExportFormat: String {
        case markdown = "md"
        case txt = "txt"
        case pdf = "pdf"
    }

    init() {
        let host = Defaults[.defaultHost]
        let baseURL = host.isValidURL()
            ? URL(string: host) ?? Self.unavailableBaseURL
            : Self.unavailableBaseURL
        self._ollamaKit = State(initialValue: OllamaKit(baseURL: baseURL))
    }
    
    var body: some View {
        ScrollViewReader { proxy in
            VStack {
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
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Markdown (.md)") { exportConversation(format: .markdown) }
                    Button("Texte brut (.txt)") { exportConversation(format: .txt) }
                    Button("PDF (.pdf)") { exportConversation(format: .pdf) }
                } label: {
                    Label("Exporter", systemImage: "square.and.arrow.up")
                }
                .disabled(chatViewModel.activeChat?.messages.contains(where: { !$0.isHidden }) != true)
            }
            
            ToolbarItem(placement: .primaryAction) {
                Button("Afficher les préférences", systemImage: "sidebar.trailing") {
                    isPreferencesPresented.toggle()
                }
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
        .alert("Erreur d'export", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("OK", role: .cancel) { exportError = nil }
        } message: {
            if let exportError {
                Text(exportError)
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
            imageBase64: message.generatedImageBase64,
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
    
    // ✅ NOUVEAU : Chips des prompts
    @ViewBuilder
    private var promptChipsRow: some View {
        if !promptDefinitions.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(promptDefinitions) { prompt in
                        Button(action: { applyPrompt(prompt) }) {
                            HStack(spacing: 4) {
                                Image(systemName: prompt.icon)
                                    .font(.system(size: 11))
                                Text(prompt.name)
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.accentColor.opacity(0.18))
                            .foregroundStyle(Color.accentColor)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 5)
            }
        }
    }
    
    @ViewBuilder
    private var composerView: some View {
        VStack {
            // ✅ NOUVEAU : Chips de prompts en haut
            promptChipsRow
            
            HStack(alignment: .bottom) {
                // Bouton Fichier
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

                // Bouton Micro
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

                // Le champ de texte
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
                    // Texte venant de l'assistant : pas de conversion en pièce jointe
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
                // Bouton ✨ Améliorer : réécrit le texte saisi avec l'assistant choisi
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

                // Bouton Envoyer / Stop
                Button(action: generateAction) {
                    Image(systemName: messageViewModel.loading == .generate ? "stop.fill" : "arrow.up")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(10)
                        .background(messageViewModel.loading == .generate ? Color.red : (prompt.isEmpty && selectedFileURLs.isEmpty && attachedTexts.isEmpty ? Color.gray : Color.accentColor))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(prompt.isEmpty && selectedFileURLs.isEmpty && attachedTexts.isEmpty && messageViewModel.loading != .generate)
            }
            
            // Footer (messages d'erreur)
            VStack(spacing: 4) {
                if chatViewModel.loading != nil {
                    ProgressView().controlSize(.small)
                } else if case .fetchModels(let message) = chatViewModel.error {
                    HStack {
                        Text(message).foregroundStyle(.red)
                        Button("Réessayer", action: onActiveChatChanged)
                            .buttonStyle(.plain)
                            .foregroundStyle(.blue)
                    }.font(.callout)
                } else if case .generate(let message) = messageViewModel.error {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(message).foregroundStyle(.red).font(.callout)
                        Button("Réessayer", action: regenerateAction)
                            .buttonStyle(.plain)
                            .foregroundStyle(.blue)
                    }
                } else if case .generateTitle(let message) = messageViewModel.error {
                    Text(message).foregroundStyle(.red).font(.callout)
                } else if messageViewModel.messages.isEmpty == false {
                    Text("\u{2318}+R pour régénérer la réponse").foregroundColor(.secondary).font(.caption)
                } else {
                    Text("L'IA peut faire des erreurs. Veuillez vérifier les réponses.").foregroundColor(.secondary).font(.caption)
                }
            }
            .padding(.top, 4)
            
            // Vignettes (fichiers et textes)
            if !selectedFileURLs.isEmpty || !attachedTexts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 15) {
                        ForEach(attachedTexts.indices, id: \.self) { index in
                            ZStack(alignment: .topTrailing) {
                                VStack {
                                    Image(systemName: "doc.plaintext").font(.title).foregroundColor(.blue).padding(.bottom, 2)
                                    Text("Texte \(index + 1)").font(.caption).lineLimit(1).frame(width: 80)
                                }
                                .padding(8).background(Color.gray.opacity(0.1)).cornerRadius(8)
                                
                                Button(action: { self.attachedTexts.remove(at: index) }) {
                                    Image(systemName: "xmark.circle.fill").foregroundColor(.red).background(Circle().fill(Color(NSColor.windowBackgroundColor)))
                                }.buttonStyle(.plain).offset(x: 5, y: -5)
                            }
                        }
                        
                        ForEach(selectedFileURLs, id: \.self) { url in
                            ZStack(alignment: .topTrailing) {
                                VStack {
                                    Image(systemName: url.pathExtension.lowercased() == "png" || url.pathExtension.lowercased() == "jpg" || url.pathExtension.lowercased() == "jpeg" ? "photo" : "doc.text.fill")
                                        .font(.title).foregroundColor(.blue).padding(.bottom, 2)
                                    Text(url.lastPathComponent).font(.caption).lineLimit(1).frame(width: 80)
                                }
                                .padding(8).background(Color.gray.opacity(0.1)).cornerRadius(8)
                                
                                if let progress = fileProgress[url], progress < 1.0 {
                                    VStack(spacing: 2) {
                                        ProgressView(value: progress).progressViewStyle(.linear)
                                        Text("\(Int(progress * 100)) %").font(.caption2).foregroundStyle(.secondary)
                                    }
                                    .frame(width: 80).padding(.horizontal, 8).padding(.bottom, 8)
                                    .frame(maxHeight: .infinity, alignment: .bottom)
                                }
                                
                                Button(action: {
                                    if let index = selectedFileURLs.firstIndex(of: url) { selectedFileURLs.remove(at: index) }
                                    fileProgress[url] = nil
                                }) {
                                    Image(systemName: "xmark.circle.fill").foregroundColor(.red).background(Circle().fill(Color(NSColor.windowBackgroundColor)))
                                }.buttonStyle(.plain).offset(x: 5, y: -5)
                            }
                        }
                    }
                    .padding(.top, 10).padding(.horizontal, 5)
                }
            }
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

    // ✅ NOUVEAU : Insère le prompt dans le champ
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

    private func exportConversation(format: ExportFormat) {
        guard let chat = chatViewModel.activeChat else { return }
        
        let panel = NSSavePanel()
        
        switch format {
        case .markdown:
            panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        case .txt:
            panel.allowedContentTypes = [.plainText]
        case .pdf:
            panel.allowedContentTypes = [.pdf]
        }
        
        panel.nameFieldStringValue = "\(chat.name).\(format.rawValue)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        
        do {
            switch format {
            case .markdown:
                let content = ConversationExporter.markdown(for: chat)
                try content.write(to: url, atomically: true, encoding: .utf8)
            case .txt:
                let content = ConversationExporter.text(for: chat)
                try content.write(to: url, atomically: true, encoding: .utf8)
            case .pdf:
                let content = ConversationExporter.text(for: chat)
                try ConversationExporter.writePDF(content, to: url)
            }
        } catch {
            exportError = error.localizedDescription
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
            var base64Images: [String] = []
            var textFilesContent: [String] = []
            var textFileNames: [String] = []
            
            for fileURL in fileURLs {
                do {
                    await MainActor.run { fileProgress[fileURL] = 0.0 }
                    let loadedItems = try await AttachmentLoader.load(url: fileURL) { progressValue in
                        Task { @MainActor in fileProgress[fileURL] = progressValue }
                    }
                    
                    for item in loadedItems {
                        switch item.kind {
                        case .image:
                            base64Images.append(item.data.base64EncodedString())
                        case .text:
                            if let text = String(data: item.data, encoding: .utf8) {
                                textFileNames.append(fileURL.lastPathComponent)
                                textFilesContent.append("Contenu du fichier \(fileURL.lastPathComponent) :\n\n\(text)")
                            }
                        case .pdf(let text):
                            textFileNames.append(fileURL.lastPathComponent)
                            textFilesContent.append("Contenu du PDF \(fileURL.lastPathComponent) :\n\n\(text)")
                        }
                    }
                } catch {
                    await MainActor.run {
                        let importError = (error as? AttachmentError)
                            ?? .unreadable(fileURL.lastPathComponent)
                        attachmentErrors.append(importError)
                        showAttachmentErrorAlert = true
                        fileProgress[fileURL] = nil
                    }
                }
            }
            
            await MainActor.run {
                fileProgress.removeAll()
                self.selectedFileURLs = []
                self.attachedTexts = []
            }
            
            var webSearchContext: String? = nil
            var didUseWebSearch = false
            
            if activeChat.isWebSearchEnabled && !currentPrompt.isEmpty {
                let searchQuery = String(currentPrompt.prefix(300))
                do {
                    let results = try await DuckDuckGoSearchService.search(query: searchQuery)
                    if !results.isEmpty {
                        var context = "\n\nRésultats de recherche Web :\n"
                        for res in results {
                            context += "- \(res.title) (\(res.url.absoluteString)) : \(res.snippet)\n"
                        }
                        webSearchContext = context
                        didUseWebSearch = true
                    }
                } catch {
                    await MainActor.run {
                        webSearchError = error.localizedDescription
                    }
                }
            }
            
            var finalPromptForAI: String? = nil
            
            if !textsToAttach.isEmpty {
                let combinedTexts = textsToAttach.enumerated().map { index, text in "Texte collé \(index + 1) :\n\n\(text)" }.joined(separator: "\n\n---\n\n")
                finalPromptForAI = combinedTexts
                for (index, text) in textsToAttach.enumerated() { textFileNames.append("Texte collé \(index + 1) (\(text.count) car.)") }
            }
            
            if !textFilesContent.isEmpty {
                let filesString = textFilesContent.joined(separator: "\n\n---\n\n")
                if let existingPrompt = finalPromptForAI { finalPromptForAI = existingPrompt + "\n\n---\n\n" + filesString } else { finalPromptForAI = filesString }
            }
            
            // ✅ Consigne stricte pour citer les sources
            if let webContext = webSearchContext {
                let citationInstruction = "\n\n---\nIMPORTANT : À la fin de ta réponse, liste impérativement les sources que tu as utilisées. Formate chaque source sous forme de lien Markdown cliquable, par exemple : [Titre de la source](URL).\n"
                
                if let existingPrompt = finalPromptForAI {
                    finalPromptForAI = existingPrompt + webContext + citationInstruction
                } else {
                    finalPromptForAI = webContext + citationInstruction
                }
            }
            
            if let existingPrompt = finalPromptForAI { finalPromptForAI = existingPrompt + "\n\n---\nMa question : \(currentPrompt)" }
            
            await MainActor.run {
                messageViewModel.generate(
                    ollamaKit, activeChat: activeChat, prompt: currentPrompt, aiPrompt: finalPromptForAI,
                    imagesBase64: base64Images.isEmpty ? nil : base64Images,
                    attachmentNames: textFileNames.isEmpty ? nil : textFileNames,
                    usedWebSearch: didUseWebSearch
                )
            }
        }
    }
    
    // Améliore le texte saisi avec l'assistant ; l'utilisateur relit avant d'envoyer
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
                    // Remplace le texte seulement s'il n'a pas été modifié entre-temps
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

    // Décide si un message part vers Mirage (image) ou vers le modèle texte (internal pour les tests)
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
        
        // 1. Verbes de dessin : toujours une image, sauf message très long
        if drawingVerbs.contains(firstWord) { return length <= 300 }
        
        // 2. Verbes de création : image seulement si un mot visuel est dans les 6 premiers mots
        if creationVerbs.contains(firstWord) {
            return words.prefix(6).contains(where: { visualWords.contains($0) })
        }
        
        // 3. Mot visuel seul : image seulement pour un message court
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
