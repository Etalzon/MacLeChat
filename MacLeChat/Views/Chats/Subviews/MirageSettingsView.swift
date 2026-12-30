/// Views/Chats/Subviews/MirageSettingsView.swift

import AppKit
import SwiftData
import SwiftUI

// MARK: - Réglages de génération d'images (Mirage)
struct MirageSettingsView: View {
    @Environment(ChatViewModel.self) private var chatViewModel

    // Modèles texte proposés comme assistant de prompt
    let textModels: [String]

    @AppStorage("selectedDiffusionModel") private var selectedDiffusionModel = "z-image-turbo-Q3_K_M.gguf"
    @AppStorage("diffusionModelDirectory") private var diffusionModelDirectory = "/Volumes/Samsung 1T/OllaModel"
    @AppStorage("imagePromptAssistantModel") private var imagePromptAssistantModel = ""
    @AppStorage("imageResolution") private var imageResolution = 512
    @AppStorage("imageSteps") private var imageSteps = 4
    @AppStorage("negativePrompt") private var negativePrompt = "low quality, blurry, bad anatomy, watermark, text"
    @AppStorage("isMirageExpanded") private var isExpanded = true

    @State private var imageGenerator = ImageGenerator.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if isExpanded {
                VStack(alignment: .leading, spacing: 16) {
                    modelSection
                    unloadRow
                    assistantSection
                    qualitySection
                    negativePromptSection
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .onAppear {
            chatViewModel.fetchDiffusionModels()
        }
    }

    // MARK: - En-tête du volet
    private var header: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.22)) {
                isExpanded.toggle()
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
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Modèle et dossier
    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Modèle de diffusion", selection: $selectedDiffusionModel) {
                if chatViewModel.diffusionModels.isEmpty {
                    Text("Aucun fichier .gguf trouvé").tag("")
                } else {
                    ForEach(chatViewModel.diffusionModels, id: \.self) { model in
                        Text("🎨 \(model)").tag(model)
                    }
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .trailing)

            VStack(alignment: .leading, spacing: 4) {
                Text("Dossier des modèles")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TextField("/Volumes/Samsung 1T/OllaModel", text: $diffusionModelDirectory)
                        .textFieldStyle(.roundedBorder)
                    Button("Choisir…", action: chooseDiffusionFolder)
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    // MARK: - Libérer le modèle
    private var unloadRow: some View {
        let isLoaded = imageGenerator.loadedModelName != nil

        return HStack(spacing: 12) {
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
    }

    // MARK: - Assistant de prompt (Ollama)
    private var assistantSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Assistant de prompt (Ollama)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Picker("Assistant de prompt (Ollama)", selection: $imagePromptAssistantModel) {
                Text("Aucun").tag("")
                ForEach(textModels, id: \.self) { model in
                    Text("✨ \(model)").tag(model)
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .trailing)
            Text("Le modèle choisi améliore votre demande avant l'envoi à Mirage. Le générateur d'images reste le fichier .gguf ci-dessus.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Résolution et étapes
    private var qualitySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Résolution")
                    Spacer()
                    Text("\(imageResolution) x \(imageResolution)")
                        .foregroundStyle(.secondary)
                }
                Picker("", selection: $imageResolution) {
                    ForEach([512, 768, 1024], id: \.self) { size in
                        Text("\(String(size)) x \(String(size))").tag(size)
                    }
                }
                .pickerStyle(.segmented)
            }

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
        }
    }

    // MARK: - Prompt négatif
    private var negativePromptSection: some View {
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

    // MARK: - Choix du dossier
    private func chooseDiffusionFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: diffusionModelDirectory)

        guard panel.runModal() == .OK, let url = panel.url else { return }
        diffusionModelDirectory = url.path
        imageGenerator.unload()
        chatViewModel.fetchDiffusionModels()
    }
}

// MARK: - Prévisualisation
#Preview {
    // Base temporaire en mémoire
    let container = try! ModelContainer(
        for: Chat.self, Message.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )

    return MirageSettingsView(textModels: ["exemple"])
        .environment(ChatViewModel(modelContext: container.mainContext))
        .padding()
        .frame(width: 320)
}
