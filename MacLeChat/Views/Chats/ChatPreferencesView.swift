/// Views/Chats/ChatPreferencesView.swift

import SwiftUI
import OllamaKit
import Defaults
import AppKit

struct ChatPreferencesView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    @Binding var ollamaKit: OllamaKit
    
    @State private var hostDraft = ""
    @State private var hostError: String?
    
    @State private var editingModelDescription: String? = nil
    @State private var descriptionDraft: String = ""
    
    @AppStorage("selectedDiffusionModel") private var selectedDiffusionModel = "z-image-turbo-Q3_K_M.gguf"
    @AppStorage("diffusionModelsPath") private var diffusionModelDirectory = "/Volumes/Samsung 1T/OllaModel/Model_Generation_image_Mirage"
    @AppStorage("imagePromptAssistantModel") private var imagePromptAssistantModel = ""
    @AppStorage("textPromptAssistantModel") private var textPromptAssistantModel = ""
    
    @AppStorage("imageResolution") private var imageResolution: Int = 512
    @AppStorage("imageSteps") private var imageSteps: Int = 4
    @AppStorage("negativePrompt") private var negativePrompt: String = "low quality, blurry, bad anatomy, watermark, text"
    
    @AppStorage("isMirageExpanded") private var isMirageExpanded: Bool = true
    @AppStorage("isTextParamsExpanded") private var isTextParamsExpanded: Bool = true
    
    @State private var imageGenerator = ImageGenerator.shared
    
    private let excludedModels: Set<String> = [
        "mimo-v2.6:latest",
        "deepseek-r1:14b"
    ]
    
    private var selectableModels: [String] {
        chatViewModel.models.filter { !excludedModels.contains($0) }
    }
    
    var body: some View {
        if let activeChat = chatViewModel.activeChat {
            @Bindable var chat = activeChat
            
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    
                    // MARK: - 1. GÉNÉRATION D'IMAGES (MIRAGE) — VOLET ROULANT
                    VStack(alignment: .leading, spacing: 16) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                isMirageExpanded.toggle()
                            }
                        } label: {
                            HStack {
                                Text("Génération d'images (Mirage)")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                
                                Spacer()
                                
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .rotationEffect(.degrees(isMirageExpanded ? 90 : 0))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        
                        if isMirageExpanded {
                            VStack(alignment: .leading, spacing: 16) {
                                // Modèle de diffusion
                                VStack(alignment: .leading, spacing: 4) {
                                    Picker("Modèle de diffusion", selection: $selectedDiffusionModel) {
                                        if chatViewModel.diffusionModels.isEmpty {
                                            Text("Aucun modèle trouvé").tag("")
                                        } else {
                                            ForEach(chatViewModel.diffusionModels, id: \.self) { model in
                                                Text("🎨 \(model)").tag(model)
                                            }
                                        }
                                    }
                                    .labelsHidden()
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                                }
                                
                                // Dossier des modèles
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Dossier des modèles")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    
                                    HStack(spacing: 8) {
                                        TextField("/Volumes/Samsung 1T/OllaModel", text: $diffusionModelDirectory)
                                            .textFieldStyle(.roundedBorder)
                                        
                                        Button("Choisir…") {
                                            chooseDiffusionFolder()
                                        }
                                        .buttonStyle(.plain)
                                        .foregroundStyle(Color.accentColor)
                                    }
                                }
                                
                                // Libérer le modèle
                                HStack(spacing: 12) {
                                    let isLoaded = imageGenerator.loadedModelName != nil
                                    
                                    Button("Libérer le modèle") {
                                        imageGenerator.unload()
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(isLoaded ? Color.accentColor : .secondary)
                                    .disabled(!isLoaded)
                                    
                                    Text(isLoaded ? "Modèle chargé" : "Modèle libéré")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                
                                // Assistant de prompt (Ollama)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Assistant de prompt (Ollama)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    
                                    Picker("Assistant de prompt (Ollama)", selection: $imagePromptAssistantModel) {
                                        Text("Aucun").tag("")
                                        ForEach(selectableModels, id: \.self) { model in
                                            Text("✨ \(model)").tag(model)
                                        }
                                    }
                                    .labelsHidden()
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                                    
                                    Text("Le modèle choisi améliore votre demande avant l'envoi à Mirage. Le générateur d'images reste le fichier .gguf ci-dessus.")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                
                                // Résolution
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Résolution")
                                        Spacer()
                                        Text("\(imageResolution) x \(imageResolution)")
                                            .foregroundStyle(.secondary)
                                    }
                                    Picker("", selection: $imageResolution) {
                                        Text("512 x 512").tag(512)
                                        Text("768 x 768").tag(768)
                                        Text("1024 x 1024").tag(1024)
                                    }
                                    .pickerStyle(.segmented)
                                }
                                
                                // Étapes
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Étapes")
                                        Spacer()
                                        Text("\(imageSteps)")
                                            .foregroundStyle(.secondary)
                                    }
                                    Slider(value: Binding(
                                        get: { Double(imageSteps) },
                                        set: { imageSteps = Int($0) }
                                    ), in: 1...20, step: 1)
                                    
                                    Text("Plus d'étapes = image plus propre, mais génération plus lente.")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                
                                // Prompt Négatif
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Prompt négatif (à éviter)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    
                                    TextEditor(text: $negativePrompt)
                                        .font(.body)
                                        .frame(height: 60)
                                        .padding(4)
                                        .background(Color(NSColor.textBackgroundColor))
                                        .cornerRadius(6)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6)
                                                .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                                        )
                                    
                                    Text("Ex: low quality, blurry, bad anatomy, watermark, text")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .onAppear {
                        chatViewModel.fetchDiffusionModels()
                    }
                    
                    Divider()
                    
                    // MARK: - 2. GESTION DU MODÈLE TEXTE
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Gestion du modèle texte")
                            .font(.headline)
                        
                        Button(action: {
                            Task { await chatViewModel.continueWithSummary(chat: chat, ollamaKit: ollamaKit) }
                        }) {
                            HStack {
                                if chatViewModel.isSummarizing {
                                    ProgressView().controlSize(.small)
                                    Text("Création du résumé...")
                                } else {
                                    Image(systemName: "doc.text.below.ecg")
                                    Text("Continuer avec Résumé")
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(chatViewModel.isSummarizing || !(chat.host ?? Defaults[.defaultHost]).isValidURL())
                        
                        Text("L'IA résume la conversation, puis ouvre un nouveau chat avec ce résumé en mémoire. Le compteur de tokens repart à zéro.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 4)
                        
                        HStack(spacing: 8) {
                            ModelPickerView(selection: $chat.model, currentModel: chat.model)
                            modelBadgeView(for: chat.model)
                        }
                        
                        modelDescriptionView(for: chat.model)
                        
                        // Assistant de prompt (texte)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Assistant de prompt (texte)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            
                            Picker("Assistant de prompt (texte)", selection: $textPromptAssistantModel) {
                                Text("Aucun").tag("")
                                ForEach(selectableModels, id: \.self) { model in
                                    Text("✨ \(model)").tag(model)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            
                            Text("Choisissez un petit modèle sans réflexion (ex. gemma3:4b). Le bouton ✨ de la zone de saisie réécrit votre message ; vous le relisez avant l'envoi.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        
                        hostRowView(for: chat)
                        
                        if let hostError {
                            Text(hostError).font(.caption).foregroundStyle(.red)
                        }
                        
                        refreshHostButton(for: chat)
                        
                        // Arrête llama-server pour libérer la RAM
                        Button {
                            LlamaServerManager.shared.stop()
                        } label: {
                            Label("Libérer la mémoire", systemImage: "memorychip")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(!LlamaServerManager.shared.isRunning)
                        .help("Arrête llama-server (Qwen4)")
                    }
                    
                    Divider()
                    
                    // MARK: - 3. PERSONA & PROMPT SYSTÈME
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Rôle de l'IA").font(.headline)
                        
                        PersonaPickerView(chat: chat)
                        
                        if let persona = ChatPersona(rawValue: chat.personaID ?? "") {
                            Text(persona.summary).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Prompt système").font(.headline)
                        
                        TextEditor(text: Binding(
                            get: { chat.systemPrompt ?? Defaults[.defaultSystemPrompt] },
                            set: { chat.systemPrompt = $0 }
                        ))
                        .font(.body)
                        .frame(minHeight: 80, maxHeight: 150)
                        .padding(4)
                        .background(Color(NSColor.textBackgroundColor))
                        .cornerRadius(8)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.3), lineWidth: 1))
                    }
                    
                    Divider()
                    
                    // MARK: - 4. CONFIDENTIALITÉ
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Confidentialité").font(.headline)
                        
                        Toggle(isOn: Binding(
                            get: { chat.isWebSearchEnabled },
                            set: { chat.isWebSearchEnabled = $0 }
                        )) {
                            Text("Recherche Web (DuckDuckGo)").font(.subheadline)
                        }
                        .toggleStyle(.switch)
                        
                        Text("Si désactivé, aucune question n'est envoyée à DuckDuckGo. Le modèle Ollama peut toutefois être distant selon l'hôte configuré.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    
                    Divider()
                    
                    // MARK: - 5. PARAMÈTRES DE GÉNÉRATION TEXTE — VOLET ROULANT
                    VStack(alignment: .leading, spacing: 16) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                isTextParamsExpanded.toggle()
                            }
                        } label: {
                            HStack {
                                Text("Paramètres de génération (Texte)")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                
                                Spacer()
                                
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .rotationEffect(.degrees(isTextParamsExpanded ? 90 : 0))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        
                        if isTextParamsExpanded {
                            VStack(alignment: .leading, spacing: 16) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Température")
                                        Spacer()
                                        Text(String(format: "%.1f", chat.temperature ?? 0.7)).foregroundStyle(.secondary)
                                    }
                                    Slider(value: Binding(
                                        get: { chat.temperature ?? 0.7 },
                                        set: { chat.temperature = $0 }
                                    ), in: 0.0...2.0, step: 0.1)
                                    Text("C'est la créativité. (Basse = logique et prévisible / Haute = imaginatif et surprenant).")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Top P")
                                        Spacer()
                                        Text(String(format: "%.1f", chat.topP ?? 0.9)).foregroundStyle(.secondary)
                                    }
                                    Slider(value: Binding(
                                        get: { chat.topP ?? 0.9 },
                                        set: { chat.topP = $0 }
                                    ), in: 0.0...1.0, step: 0.1)
                                    Text("C'est la diversité du vocabulaire. (Bas = reste dans les sentiers battus / Haut = explore des mots plus rares).")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Top K")
                                        Spacer()
                                        Text("\(chat.topK ?? 40)").foregroundStyle(.secondary)
                                    }
                                    Slider(value: Binding(
                                        get: { Double(chat.topK ?? 40) },
                                        set: { chat.topK = Int($0) }
                                    ), in: 1...100, step: 1)
                                    Text("C'est le nombre de choix de mots à chaque étape. (Bas = très ciblé / Haut = plus de possibilités).")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Taille du contexte (jetons)")
                                        Spacer()
                                        Text("\(chat.numCtx ?? 4096)").foregroundStyle(.secondary)
                                    }
                                    Picker("", selection: Binding(
                                        get: { chat.numCtx ?? 4096 },
                                        set: { chat.numCtx = $0 }
                                    )) {
                                        Text("2048").tag(2048)
                                        Text("4096").tag(4096)
                                        Text("8192").tag(8192)
                                        Text("16384").tag(16384)
                                        Text("32768").tag(32768)
                                    }
                                    .pickerStyle(.segmented)
                                    Text("C'est la mémoire de l'IA. (Plus c'est haut, plus elle se souvient du début de la conversation).")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Pénalité de répétition")
                                        Spacer()
                                        Text(String(format: "%.1f", chat.repeatPenalty ?? 1.1)).foregroundStyle(.secondary)
                                    }
                                    Slider(value: Binding(
                                        get: { chat.repeatPenalty ?? 1.1 },
                                        set: { chat.repeatPenalty = $0 }
                                    ), in: 0.5...2.0, step: 0.1)
                                    Text("C'est l'anti-bégaiement. (Plus c'est haut, plus l'IA évite de répéter les mêmes phrases en boucle).")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    
                    Divider()
                    
                    // MARK: - 6. COMPTEUR DE TOKENS
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Utilisation du contexte").font(.headline)
                        
                        let tokens = estimatedTokens(for: chat)
                        let limit = chat.numCtx ?? 4096
                        let percentage = min(Double(tokens) / Double(limit), 1.0)
                        
                        HStack {
                            Text("\(tokens) / \(limit) tokens estimés").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(percentage * 100))%")
                                .font(.caption.bold())
                                .foregroundStyle(percentage > 0.9 ? .red : (percentage > 0.75 ? .orange : .blue))
                        }
                        
                        ProgressView(value: percentage)
                            .tint(percentage > 0.9 ? .red : (percentage > 0.75 ? .orange : .blue))
                        
                        Text("Estimation basée sur les mots, la ponctuation et les images (500 jetons par image).")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 20)
                }
                .padding()
            }
            .alert("Description du modèle", isPresented: Binding(
                get: { editingModelDescription != nil },
                set: { if !$0 { editingModelDescription = nil } }
            )) {
                TextField("Description", text: $descriptionDraft, axis: .vertical).lineLimit(3...6)
                Button("Annuler", role: .cancel) { editingModelDescription = nil; descriptionDraft = "" }
                Button("Enregistrer") {
                    if let model = editingModelDescription { chatViewModel.setDescription(descriptionDraft, for: model) }
                    editingModelDescription = nil; descriptionDraft = ""
                }
            } message: {
                if let model = editingModelDescription {
                    Text("Modèle : \(model)\n\nSaisissez une description personnalisée. Laissez vide pour utiliser la description automatique.")
                }
            }
            .onAppear {
                hostDraft = chat.host ?? ""
                chat.synchronizeVerboseMode()
            }
            .onChange(of: chat.id) { _, _ in
                hostDraft = chat.host ?? ""
                hostError = nil
                chat.synchronizeVerboseMode()
            }
            .onChange(of: chat.systemPrompt) { _, _ in
                chat.synchronizeVerboseMode()
            }
        } else {
            Text("Aucune conversation sélectionnée").foregroundStyle(.secondary)
        }
    }
    
    // MARK: - Helpers
    private func chooseDiffusionFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: diffusionModelDirectory)
        
        guard panel.runModal() == .OK, let url = panel.url else { return }
        diffusionModelDirectory = url.path
        ImageGenerator.shared.unload()
        chatViewModel.fetchDiffusionModels()
    }
    
    private func applyHostAndRefresh(for chat: Chat) {
        var sanitizedHost = hostDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        while sanitizedHost.hasSuffix("/") { sanitizedHost.removeLast() }
        if !sanitizedHost.hasPrefix("http://") && !sanitizedHost.hasPrefix("https://") {
            sanitizedHost = "http://" + sanitizedHost
        }
        guard let baseURL = URL(string: sanitizedHost), baseURL.host != nil else {
            hostError = "L'URL de l'hôte est invalide."
            return
        }
        let updatedOllamaKit = OllamaKit(baseURL: baseURL)
        chat.host = baseURL.absoluteString
        ollamaKit = updatedOllamaKit
        hostDraft = baseURL.absoluteString
        hostError = nil
        chatViewModel.fetchModels(updatedOllamaKit)
    }
    
    private func capabilityIcon(for modelName: String) -> String {
        isVisionModel(modelName) ? "💡🧾" : "🧾"
    }
    
    private func capabilityBadge(for modelName: String) -> String {
        isVisionModel(modelName) ? "Vision + Texte" : "Texte uniquement"
    }
    
    private func isVisionModel(_ name: String) -> Bool {
        let lower = name.lowercased()
        let visionPatterns = ["llava", "vision", "vl", "qwen3.5", "mimo", "minicpm-v", "pixtral", "gemma3", "moondream"]
        return visionPatterns.contains { lower.contains($0) }
    }
    
    private func estimatedTokens(for chat: Chat) -> Int {
        var totalTokens = 0
        if let systemPrompt = chat.systemPrompt { totalTokens += estimateTokens(for: systemPrompt) }
        for message in chat.messages {
            let textToSend = message.fullPrompt ?? message.prompt
            totalTokens += estimateTokens(for: textToSend)
            if let response = message.response { totalTokens += estimateTokens(for: response) }
            if let images = message.imagesBase64 { totalTokens += images.count * 500 }
        }
        return totalTokens
    }
    
    private func estimateTokens(for text: String) -> Int {
        if text.isEmpty { return 0 }
        let charCount = text.count
        let wordCount = text.split { $0.isWhitespace || $0.isNewline }.count
        let punctuationCount = text.filter { $0.isPunctuation || $0.isSymbol }.count
        let charEstimate = Double(charCount) / 3.5
        let wordEstimate = Double(wordCount) * 1.3
        let punctuationEstimate = Double(punctuationCount) * 0.5
        return max(1, Int((charEstimate + wordEstimate + punctuationEstimate) / 1.8))
    }
    
    private func modelBadgeTitle(for modelName: String) -> String {
        return capabilityBadge(for: modelName)
    }
    
    private func modelBadgeForeground(for modelName: String) -> Color {
        return isVisionModel(modelName) ? .purple : .secondary
    }
    
    private func modelBadgeBackground(for modelName: String) -> Color {
        return isVisionModel(modelName)
        ? Color.purple.opacity(0.15)
        : Color.gray.opacity(0.15)
    }
    
    @ViewBuilder
    private func modelBadgeView(for modelName: String) -> some View {
        Text(modelBadgeTitle(for: modelName))
            .font(.caption)
            .fontWeight(.medium)
            .foregroundStyle(modelBadgeForeground(for: modelName))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(modelBadgeBackground(for: modelName), in: Capsule())
    }
    
    @ViewBuilder
    private func modelDescriptionView(for modelName: String) -> some View {
        HStack(spacing: 6) {
            Text(chatViewModel.description(for: modelName))
                .font(.caption)
                .foregroundStyle(.secondary)
                .italic()
                .lineLimit(2)
            
            Button(action: {
                descriptionDraft = chatViewModel.description(for: modelName)
                editingModelDescription = modelName
            }) {
                Image(systemName: "pencil.circle").font(.caption).foregroundStyle(.blue)
            }
            .buttonStyle(.plain)
            
            Spacer()
        }
        .padding(.top, 2).padding(.leading, 4)
    }
    
    @ViewBuilder
    private func hostRowView(for chat: Chat) -> some View {
        HStack {
            Text("Hôte").font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            TextField("http://127.0.0.1:11434", text: $hostDraft)
                .textFieldStyle(.roundedBorder)
                .frame(width: 180)
                .onSubmit { applyHostAndRefresh(for: chat) }
        }
    }
    
    @ViewBuilder
    private func refreshHostButton(for chat: Chat) -> some View {
        Button(action: { applyHostAndRefresh(for: chat) }) {
            HStack {
                Image(systemName: "arrow.clockwise")
                Text("Rafraîchir")
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }
}

struct ModelPickerView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    
    @Binding var selection: String
    var currentModel: String
    
    private let excludedModels: Set<String> = [
        "mimo-v2.6:latest",
        "deepseek-r1:14b"
    ]
    
    private var availableModels: [String] {
        chatViewModel.models.filter { !excludedModels.contains($0) }
    }
    
    var body: some View {
        Picker("Modèle sélectionné", selection: $selection) {
            if availableModels.isEmpty {
                let fallbackLabel = capabilityIcon(for: currentModel) + " " + currentModel
                Text(fallbackLabel).tag(currentModel)
            } else {
                if excludedModels.contains(selection) && !selection.isEmpty {
                    let currentLabel = capabilityIcon(for: selection) + " " + selection + " (actuel)"
                    Text(currentLabel).tag(selection)
                }
                
                ForEach(availableModels, id: \.self) { model in
                    let label = capabilityIcon(for: model) + " " + model
                    Text(label).tag(model)
                }
            }
        }
        .labelsHidden()
    }
    
    private func capabilityIcon(for modelName: String) -> String {
        isVisionModel(modelName) ? "💡🧾" : "🧾"
    }
    
    private func isVisionModel(_ name: String) -> Bool {
        let lower = name.lowercased()
        let visionPatterns = ["llava", "vision", "vl", "qwen3.5", "mimo", "minicpm-v", "pixtral", "gemma3", "moondream"]
        return visionPatterns.contains { lower.contains($0) }
    }
}

struct PersonaPickerView: View {
    @Bindable var chat: Chat
    
    var body: some View {
        Picker("Rôle", selection: Binding(
            get: { chat.personaID ?? "" },
            set: { newValue in
                chat.personaID = newValue
                if let persona = ChatPersona(rawValue: newValue) {
                    chat.systemPrompt = persona.systemPrompt
                }
            }
        )) {
            Text("Personnalisé").tag("")
            ForEach(ChatPersona.allCases, id: \.rawValue) { persona in
                Text(persona.title).tag(persona.rawValue)
            }
        }
        .labelsHidden()
    }
}
