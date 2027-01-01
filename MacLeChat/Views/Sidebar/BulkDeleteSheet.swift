/// Views/Sidebar/BulkDeleteSheet.swift

import SwiftData
import SwiftUI

// MARK: - Suppression groupée des conversations non classées
struct BulkDeleteSheet: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    @Environment(MessageViewModel.self) private var messageViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var selection: Set<UUID> = []
    @State private var isConfirming = false

    // Ni dossier ni tag
    private var looseChats: [Chat] {
        chatViewModel.chats.filter { ($0.folderName ?? "").isEmpty && $0.tags.isEmpty }
    }

    private var isAllSelected: Bool {
        !looseChats.isEmpty && selection.count == looseChats.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Supprimer des conversations")
                .font(.headline)
            Text("Seules les conversations sans dossier ni tag sont listées.")
                .font(.caption)
                .foregroundStyle(.secondary)

            // Tout cocher ou décocher
            Toggle("Tout sélectionner", isOn: Binding(
                get: { isAllSelected },
                set: { selection = $0 ? Set(looseChats.map(\.id)) : [] }
            ))
            .disabled(looseChats.isEmpty)

            List(looseChats) { chat in
                Toggle(isOn: binding(for: chat)) {
                    HStack {
                        Text(chat.name).lineLimit(1)
                        Spacer()
                        Text(chat.modifiedAt, style: .date)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(minHeight: 260)

            HStack {
                Spacer()
                Button("Annuler") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Supprimer (\(selection.count))", role: .destructive) {
                    isConfirming = true
                }
                .disabled(selection.isEmpty)
            }
        }
        .toggleStyle(.checkbox)
        .padding(20)
        .frame(width: 420)
        .confirmationDialog("Supprimer \(selection.count) conversation(s) ?", isPresented: $isConfirming) {
            Button("Supprimer", role: .destructive, action: deleteSelection)
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Leurs messages et leurs images seront définitivement supprimés.")
        }
    }

    // MARK: - Sélection
    private func binding(for chat: Chat) -> Binding<Bool> {
        Binding(
            get: { selection.contains(chat.id) },
            set: { isOn in
                if isOn {
                    selection.insert(chat.id)
                } else {
                    selection.remove(chat.id)
                }
            }
        )
    }

    // MARK: - Suppression
    private func deleteSelection() {
        // Arrête la réponse en cours si sa conversation est supprimée
        if let active = chatViewModel.activeChat, selection.contains(active.id) {
            messageViewModel.cancelGeneration()
        }
        chatViewModel.remove(ids: selection)
        dismiss()
    }
}

// MARK: - Prévisualisation
#Preview {
    // Base temporaire en mémoire
    let container = try! ModelContainer(
        for: Chat.self, Message.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )

    return BulkDeleteSheet()
        .environment(ChatViewModel(modelContext: container.mainContext))
        .environment(MessageViewModel(modelContext: container.mainContext))
}
