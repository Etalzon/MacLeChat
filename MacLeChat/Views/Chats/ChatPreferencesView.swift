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
    
    
    @AppStorage("textPromptAssistantModel") private var textPromptAssistantModel = ""
        
    @AppStorage("hiddenTextModelsJSON") private var hiddenTextModelsJSON: String = "[\"mimo-v2.6:latest\",\"deepseek-r1:14b\"]"
    
    private var hiddenTextModels: Set<String> {
        TextModelVisibilityStore.decode(hiddenTextModelsJSON)
    }
    
    private var selectableModels: [String] {
        chatViewModel.models.filter { !hiddenTextModels.contains($0) }
    }
    
    // Choix fait dans les réglages de l'app
    @AppStorage(PromptHelperStore.key) private var promptHelperJSON = PromptHelperStore.defaultJSON
    
    // Modèles proposés pour l'assistant de prompt (texte)
    private var promptHelperModels: [String] {
        let names = TextModelVisibilityStore.decode(promptHelperJSON)
        return selectableModels.filter { names.contains($0) }
    }
    
    var body: some View {
        if let activeChat = chatViewModel.activeChat {
            @Bindable var chat = activeChat
            
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    
                    // MARK: - 1. GÉNÉRATION D'IMAGES (MIRAGE) — VOLET ROULANT
                    // Assistant d'image : les modèles « z-image » d'Ollama
                    MirageSettingsView(textModels: chatViewModel.imagePromptModels)
                    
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
                                // Uniquement les modèles d'aide au prompt
                                ForEach(promptHelperModels, id: \.self) { model in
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
                    ModelParametersView(chat: chat)
                    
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
        
        // Arrêt de llama-server pour libérer la mémoire
        Button(role: .destructive) {
            LlamaServerManager.shared.stop()
        } label: {
            HStack {
                Image(systemName: "stop.circle")
                Text("Arrêter le serveur")
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .disabled(LlamaServerManager.shared.isLoading)
        .help("Arrête llama-server (Qwen4). Ollama reste actif.")
    }
}

struct ModelPickerView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    
    @Binding var selection: String
    var currentModel: String
    
    @AppStorage("hiddenTextModelsJSON") private var hiddenTextModelsJSON: String = "[\"mimo-v2.6:latest\",\"deepseek-r1:14b\"]"
    
    private var hiddenModels: Set<String> {
        TextModelVisibilityStore.decode(hiddenTextModelsJSON)
    }
    
    private var availableModels: [String] {
        chatViewModel.models.filter { !hiddenModels.contains($0) }
    }
    
    var body: some View {
        Picker("Modèle sélectionné", selection: $selection) {
            if availableModels.isEmpty {
                let fallbackLabel = capabilityIcon(for: currentModel) + " " + currentModel
                Text(fallbackLabel).tag(currentModel)
            } else {
                if hiddenModels.contains(selection) && !selection.isEmpty {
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
