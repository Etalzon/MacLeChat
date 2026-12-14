/// Views/Settings/Subviews/PromptsSettingsView.swift

import SwiftUI
import Defaults

struct PromptsSettingsView: View {
    @Default(.promptDefinitions) private var promptDefinitions
    @State private var editingPrompt: PromptDefinition? = nil
    @State private var isEditorPresented: Bool = false
    
    var body: some View {
        Form {
            Section {
                if promptDefinitions.isEmpty {
                    Text("Aucun prompt enregistré.")
                        .foregroundStyle(.secondary)
                        .font(.callout)
                } else {
                    ForEach(promptDefinitions) { prompt in
                        HStack(spacing: 10) {
                            Image(systemName: prompt.icon)
                                .foregroundStyle(.accent)
                                .frame(width: 20)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text(prompt.name).font(.subheadline.weight(.medium))
                                Text(prompt.content.replacingOccurrences(of: "\n", with: " "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            
                            Spacer()
                            
                            Button(role: .destructive) {
                                promptDefinitions.removeAll { $0.id == prompt.id }
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Supprimer")
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            editingPrompt = prompt
                            isEditorPresented = true
                        }
                    }
                }
            } header: {
                Text("Prompts enregistrés")
            } footer: {
                SectionFooter("Cliquez sur un prompt pour le modifier. Ils apparaissent comme des chips au-dessus de la barre de saisie.")
                    .padding(.bottom)
            }
            
            Section {
                HStack {
                    Button("Ajouter un prompt") {
                        editingPrompt = nil
                        isEditorPresented = true
                    }
                    
                    Spacer()
                    
                    Button("Restaurer les valeurs par défaut") {
                        promptDefinitions = PromptDefinition.defaults
                    }
                    .foregroundStyle(.secondary)
                    .disabled(promptDefinitions == PromptDefinition.defaults)
                }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $isEditorPresented) {
            PromptEditorSheet(prompt: editingPrompt) { saved in
                if let editing = editingPrompt {
                    if let idx = promptDefinitions.firstIndex(where: { $0.id == editing.id }) {
                        promptDefinitions[idx] = saved
                    }
                } else {
                    promptDefinitions.append(saved)
                }
            }
        }
    }
}

// ✅ Feuille d'édition d'un prompt
struct PromptEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    
    @State private var name: String
    @State private var content: String
    @State private var icon: String
    private let originalId: UUID
    private let isEdit: Bool
    let onSave: (PromptDefinition) -> Void
    
    init(prompt: PromptDefinition?, onSave: @escaping (PromptDefinition) -> Void) {
        if let prompt = prompt {
            self._name = State(initialValue: prompt.name)
            self._content = State(initialValue: prompt.content)
            self._icon = State(initialValue: prompt.icon)
            self.originalId = prompt.id
            self.isEdit = true
        } else {
            self._name = State(initialValue: "")
            self._content = State(initialValue: "")
            self._icon = State(initialValue: "text.bubble")
            self.originalId = UUID()
            self.isEdit = false
        }
        self.onSave = onSave
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(isEdit ? "Modifier le prompt" : "Nouveau prompt")
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Nom").font(.caption).foregroundStyle(.secondary)
                TextField("Ex: Résume", text: $name)
                    .textFieldStyle(.roundedBorder)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Contenu").font(.caption).foregroundStyle(.secondary)
                TextEditor(text: $content)
                    .font(.body)
                    .frame(height: 100)
                    .padding(4)
                    .background(Color(NSColor.textBackgroundColor))
                    .cornerRadius(6)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3), lineWidth: 1))
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Icône (SF Symbol)").font(.caption).foregroundStyle(.secondary)
                HStack {
                    TextField("text.bubble", text: $icon)
                        .textFieldStyle(.roundedBorder)
                    Image(systemName: icon)
                        .foregroundStyle(.accent)
                        .font(.title2)
                        .frame(width: 30)
                }
            }
            
            HStack {
                Button("Annuler") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Enregistrer") {
                    let saved = PromptDefinition(id: originalId, name: name, content: content, icon: icon)
                    onSave(saved)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || content.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
