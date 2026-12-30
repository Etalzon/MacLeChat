/// Views/Chats/Subviews/ChatStatusView.swift

import SwiftData
import SwiftUI

// MARK: - Ligne d'état sous la saisie
struct ChatStatusView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    @Environment(MessageViewModel.self) private var messageViewModel

    // Actions des boutons « Réessayer »
    let onReloadModels: () -> Void
    let onRegenerate: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            // Démarrage de llama-server, au-dessus de la saisie
            if LlamaServerManager.shared.isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Chargement du modèle…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else if chatViewModel.loading != nil {
                ProgressView().controlSize(.small)
            } else if case .fetchModels(let message) = chatViewModel.error {
                HStack {
                    Text(message).foregroundStyle(.red)
                    Button("Réessayer", action: onReloadModels)
                        .buttonStyle(.plain)
                        .foregroundStyle(.blue)
                        .help("Réessayer de charger les modèles")
                }
                .font(.callout)
            } else if case .generate(let message) = messageViewModel.error {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(message).foregroundStyle(.red).font(.callout)
                    Button("Réessayer", action: onRegenerate)
                        .buttonStyle(.plain)
                        .foregroundStyle(.blue)
                        .help("Relancer la génération")
                }
            } else if case .generateTitle(let message) = messageViewModel.error {
                Text(message).foregroundStyle(.red).font(.callout)
            } else if !messageViewModel.messages.isEmpty {
                Text("\u{2318}+R pour régénérer la réponse")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            } else {
                Text("L'IA peut faire des erreurs. Veuillez vérifier les réponses.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
        }
        .padding(.top, 4)
    }
}

// MARK: - Prévisualisation
#Preview {
    // Base temporaire en mémoire
    let container = try! ModelContainer(
        for: Chat.self, Message.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )

    ChatStatusView(onReloadModels: {}, onRegenerate: {})
        .environment(ChatViewModel(modelContext: container.mainContext))
        .environment(MessageViewModel(modelContext: container.mainContext))
        .padding()
}
