// Chats/Subviews/ChatPreferencesView.swift

import Foundation
import SwiftUI
import OllamaKit
import Defaults

struct ChatPreferencesView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    @Binding var ollamaKit: OllamaKit
    
    @State private var hostDraft = ""
    @State private var hostError: String?
    
    // ✅ NOUVEAU : Édition de description
    @State private var editingModelDescription: String? = nil
    @State private var descriptionDraft: String = ""
    
    var body: some View {
        if let activeChat = chatViewModel.activeChat {
            @Bindable var chat = activeChat
            
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    
                    // MARK: - Continuer avec résumé
                    VStack(alignment: .leading, spacing: 8) {
                        Button(action: {
                            Task {
                                await chatViewModel.continueWithSummary(chat: chat, ollamaKit: ollamaKit)
                            }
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
                        .disabled(
                            chatViewModel.isSummarizing
                                || !(chat.host ?? Defaults[.defaultHost]).isValidURL()
                        )
                        
                        Text("L'IA résume la conversation, puis ouvre un nouveau chat avec ce résumé en mémoire. Le compteur de tokens repart à zéro.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    Divider()
                    
                    // SECTION 1 : MODÈLE ET HÔTE
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Modèle")
                            .font(.headline)
                        
                        HStack(spacing: 8) {
                            Picker("Modèle sélectionné", selection: $chat.model) {
                                if !chatViewModel.models.isEmpty {
                                    ForEach(chatViewModel.models, id: \.self) { model in
                                        Text("\(capabilityIcon(for: model)) \(model)")
                                            .tag(model)
                                    }
                                } else {
                                    Text("\(capabilityIcon(for: chat.model)) \(chat.model)")
                                        .tag(chat.model)
                                }
                            }
                            .labelsHidden()
                            
                            Text(capabilityBadge(for: chat.model))
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(isVisionModel(chat.model) ? .purple : .secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(
                                        isVisionModel(chat.model) ? Color.purple.opacity(0.15) : Color.gray.opacity(0.15)
                                    )
                                )
                        }
                        
                        // ✅ NOUVEAU : Description + bouton éditer
                        HStack(spacing: 6) {
                            Text(chatViewModel.description(for: chat.model))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .italic()
                                .lineLimit(2)
                            
                            Button(action: {
                                descriptionDraft = chatViewModel.description(for: chat.model)
                                editingModelDescription = chat.model
                            }) {
                                Image(systemName: "pencil.circle")
                                    .font(.caption)
                                    .foregroundStyle(.blue)
                            }
                            .buttonStyle(.plain)
                            .help("Modifier la description")
                            
                            Spacer()
                        }
                        .padding(.top, 2)
                        .padding(.leading, 4)
                        
                        HStack {
                            Text("Hôte")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            TextField("http://127.0.0.1:11434", text: $hostDraft)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 180)
                                .onSubmit { applyHostAndRefresh(for: chat) }
                        }

                        if let hostError {
                            Text(hostError)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                        
                        Button(action: { applyHostAndRefresh(for: chat) }) {
                            HStack {
                                Image(systemName: "arrow.clockwise")
                                Text("Rafraîchir")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.bottom, 8)
                    
                    Divider()
                    
                    // SECTION 2 : PERSONA (Rôles)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Rôle de l'IA")
                            .font(.headline)
                        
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
                        
                        if let persona = ChatPersona(rawValue: chat.personaID ?? "") {
                            Text(persona.summary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // SECTION 3 : SYSTEM PROMPT
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Prompt système")
                            .font(.headline)
                        
                        TextEditor(text: Binding(
                            get: { chat.systemPrompt ?? Defaults[.defaultSystemPrompt] },
                            set: { chat.systemPrompt = $0 }
                        ))
                        .font(.body)
                        .frame(minHeight: 80, maxHeight: 150)
                        .padding(4)
                        .background(Color(NSColor.textBackgroundColor))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                        )
                    }
                    
                    Divider()
                    
                    // MARK: - Confidentialité
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Confidentialité")
                            .font(.headline)
                        
                        Toggle(isOn: Binding(
                            get: { chat.isWebSearchEnabled },
                            set: { chat.isWebSearchEnabled = $0 }
                        )) {
                            Text("Recherche Web (DuckDuckGo)")
                                .font(.subheadline)
                        }
                        .toggleStyle(.switch)
                        
                        Text("Si désactivé, aucune question n'est envoyée à DuckDuckGo. Le modèle Ollama peut toutefois être distant selon l'hôte configuré.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    // SECTION 4 : MODE BAVARD
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Mode de réponse")
                            .font(.headline)
                        
                        Toggle(isOn: Binding(
                            get: { chat.isVerboseModeEnabled },
                            set: { chat.setVerboseModeEnabled($0) }
                        )) {
                            Text("Mode bavard")
                                .font(.subheadline)
                        }
                        .toggleStyle(.switch)
                        
                        Text("Force l'IA à développer ses réponses en plusieurs paragraphes et à ne pas s'arrêter au milieu d'une explication.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    // SECTION 5 : PARAMÈTRES DE GÉNÉRATION
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Paramètres de génération")
                            .font(.headline)
                        
                        // Température
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Température")
                                Spacer()
                                Text(String(format: "%.1f", chat.temperature ?? 0.7))
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: Binding(
                                get: { chat.temperature ?? 0.7 },
                                set: { chat.temperature = $0 }
                            ), in: 0.0...2.0, step: 0.1)
                            
                            Text("C'est la créativité. (Basse = logique et prévisible / Haute = imaginatif et surprenant).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        
                        // Top P
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Top P")
                                Spacer()
                                Text(String(format: "%.1f", chat.topP ?? 0.9))
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: Binding(
                                get: { chat.topP ?? 0.9 },
                                set: { chat.topP = $0 }
                            ), in: 0.0...1.0, step: 0.1)
                            
                            Text("C'est la diversité du vocabulaire. (Bas = reste dans les sentiers battus / Haut = explore des mots plus rares).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        
                        // Top K
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Top K")
                                Spacer()
                                Text("\(chat.topK ?? 40)")
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: Binding(
                                get: { Double(chat.topK ?? 40) },
                                set: { chat.topK = Int($0) }
                            ), in: 1...100, step: 1)
                            
                            Text("C'est le nombre de choix de mots à chaque étape. (Bas = très ciblé / Haut = plus de possibilités).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        
                        // Taille du contexte
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Taille du contexte (jetons)")
                                Spacer()
                                Text("\(chat.numCtx ?? 4096)")
                                    .foregroundStyle(.secondary)
                            }
                            Picker("", selection: Binding(
                                get: { chat.numCtx ?? 4096 },
                                set: { chat.numCtx = $0 }
                            )) {
                                Text("2048").tag(2048)
                                Text("4096").tag(4096)
                                Text("8192").tag(8192)
                                Text("16384").tag(16384)
                            }
                            .pickerStyle(.segmented)
                            
                            Text("C'est la mémoire de l'IA. (Plus c'est haut, plus elle se souvient du début de la conversation).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        
                        // Pénalité de répétition
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Pénalité de répétition")
                                Spacer()
                                Text(String(format: "%.1f", chat.repeatPenalty ?? 1.1))
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: Binding(
                                get: { chat.repeatPenalty ?? 1.1 },
                                set: { chat.repeatPenalty = $0 }
                            ), in: 0.5...2.0, step: 0.1)
                            
                            Text("C'est l'anti-bégaiement. (Plus c'est haut, plus l'IA évite de répéter les mêmes phrases en boucle).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    Divider()
                    
                    // SECTION 6 : COMPTEUR DE TOKENS
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Utilisation du contexte")
                            .font(.headline)
                        
                        let tokens = estimatedTokens(for: chat)
                        let limit = chat.numCtx ?? 4096
                        let percentage = min(Double(tokens) / Double(limit), 1.0)
                        
                        HStack {
                            Text("\(tokens) / \(limit) tokens estimés")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(percentage * 100))%")
                                .font(.caption.bold())
                                .foregroundStyle(percentage > 0.9 ? .red : (percentage > 0.75 ? .orange : .blue))
                        }
                        
                        ProgressView(value: percentage)
                            .tint(percentage > 0.9 ? .red : (percentage > 0.75 ? .orange : .blue))
                        
                        Text("Estimation basée sur les mots, la ponctuation et les images (500 jetons par image).")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 20)
                }
                .padding()
            }
            // ✅ NOUVEAU : Alerte pour éditer la description
            .alert("Description du modèle", isPresented: Binding(
                get: { editingModelDescription != nil },
                set: { if !$0 { editingModelDescription = nil } }
            )) {
                TextField("Description", text: $descriptionDraft, axis: .vertical)
                    .lineLimit(3...6)
                Button("Annuler", role: .cancel) {
                    editingModelDescription = nil
                    descriptionDraft = ""
                }
                Button("Enregistrer") {
                    if let model = editingModelDescription {
                        chatViewModel.setDescription(descriptionDraft, for: model)
                    }
                    editingModelDescription = nil
                    descriptionDraft = ""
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
            Text("Aucune conversation sélectionnée")
                .foregroundStyle(.secondary)
        }
    }

    private func applyHostAndRefresh(for chat: Chat) {
        var sanitizedHost = hostDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        
        while sanitizedHost.hasSuffix("/") {
            sanitizedHost.removeLast()
        }
        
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
    
    // ✅ Icône courte pour le menu déroulant
    private func capabilityIcon(for modelName: String) -> String {
        isVisionModel(modelName) ? "💡🧾" : "🧾"
    }
    
    // ✅ Badge texte pour le modèle sélectionné
    private func capabilityBadge(for modelName: String) -> String {
        isVisionModel(modelName) ? "Vision + Texte" : "Texte uniquement"
    }
    
    // ✅ Détection des modèles multimodaux
    private func isVisionModel(_ name: String) -> Bool {
        let lower = name.lowercased()
        let visionPatterns: [String] = [
            "llava", "vision", "vl", "qwen3.5", "mimo",
            "minicpm-v", "pixtral", "gemma3", "moondream"
        ]
        return visionPatterns.contains { lower.contains($0) }
    }
    
    private func estimatedTokens(for chat: Chat) -> Int {
        var totalTokens = 0
        
        if let systemPrompt = chat.systemPrompt {
            totalTokens += estimateTokens(for: systemPrompt)
        }
        
        for message in chat.messages {
            let textToSend = message.fullPrompt ?? message.prompt
            totalTokens += estimateTokens(for: textToSend)
            
            if let response = message.response {
                totalTokens += estimateTokens(for: response)
            }
            
            if let images = message.imagesBase64 {
                totalTokens += images.count * 500
            }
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
        
        let estimate = (charEstimate + wordEstimate + punctuationEstimate) / 1.8
        
        return max(1, Int(estimate))
    }
}
