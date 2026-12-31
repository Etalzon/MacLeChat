/// Views/Chats/Subviews/ModelParametersView.swift

import SwiftData
import SwiftUI

// MARK: - Paramètres de génération (Texte)
struct ModelParametersView: View {
    @Bindable var chat: Chat
    @AppStorage("isTextParamsExpanded") private var isExpanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if isExpanded {
                VStack(alignment: .leading, spacing: 16) {
                    
                    // Laisse le modèle choisir ses réglages
                    Toggle("Réglages du modèle", isOn: $chat.usesModelDefaults)
                        .toggleStyle(.switch)
                    
                    // Température
                    sliderRow(
                        title: "Température",
                        value: Binding(get: { chat.temperature ?? 0.7 }, set: { chat.temperature = $0 }),
                        range: 0.0...2.0,
                        help: "C'est la créativité. (Basse = logique et prévisible / Haute = imaginatif et surprenant)."
                    )

                    // Top P
                    sliderRow(
                        title: "Top P",
                        value: Binding(get: { chat.topP ?? 0.9 }, set: { chat.topP = $0 }),
                        range: 0.0...1.0,
                        help: "C'est la diversité du vocabulaire. (Bas = reste dans les sentiers battus / Haut = explore des mots plus rares)."
                    )

                    // Top K
                    sliderRow(
                        title: "Top K",
                        value: Binding(get: { Double(chat.topK ?? 40) }, set: { chat.topK = Int($0) }),
                        range: 1...100,
                        step: 1,
                        format: "%.0f",
                        help: "C'est le nombre de choix de mots à chaque étape. (Bas = très ciblé / Haut = plus de possibilités)."
                    )

                    contextRow

                    // Pénalité de répétition
                    sliderRow(
                        title: "Pénalité de répétition",
                        value: Binding(get: { chat.repeatPenalty ?? 1.1 }, set: { chat.repeatPenalty = $0 }),
                        range: 0.5...2.0,
                        help: "C'est l'anti-bégaiement. (Plus c'est haut, plus l'IA évite de répéter les mêmes phrases en boucle)."
                    )
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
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
                Text("Paramètres de génération (Texte)")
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

    // MARK: - Taille du contexte
    private var contextRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Taille du contexte (jetons)")
                Spacer()
                Text("\(chat.numCtx ?? 4096)").foregroundStyle(.secondary)
            }
            Picker("", selection: Binding(get: { chat.numCtx ?? 4096 }, set: { chat.numCtx = $0 })) {
                ForEach([2048, 4096, 8192, 16384, 32768], id: \.self) { size in
                    Text(String(size)).tag(size)
                }
            }
            .pickerStyle(.segmented)
            Text("C'est la mémoire de l'IA. (Plus c'est haut, plus elle se souvient du début de la conversation).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Ligne avec curseur
    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double = 0.1,
        format: String = "%.1f",
        help: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: format, value.wrappedValue)).foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: step)
            // Grisé quand le modèle décide
            .disabled(chat.usesModelDefaults)
            Text(help)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Prévisualisation
#Preview {
    // Base temporaire en mémoire
    let container = try! ModelContainer(
        for: Chat.self, Message.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let chat = Chat(model: "exemple")
    container.mainContext.insert(chat)

    return ModelParametersView(chat: chat)
        .padding()
        .frame(width: 320)
}
