/// Views/Settings/Subviews/PromptHelperModelsView.swift

import SwiftUI

// MARK: - Stockage du choix
enum PromptHelperStore {
    static let key = "promptHelperModelsJSON"
    // Sélection de départ
    static let defaultJSON = "[\"gemma3:4b\",\"qwen2.5-7b-instruct:latest\"]"
}

// MARK: - Modèles proposés à l'assistant de prompt
struct PromptHelperModelsView: View {
    // Modèles installés sur l'hôte Ollama
    let models: [String]

    @AppStorage(PromptHelperStore.key) private var json = PromptHelperStore.defaultJSON

    // Les modèles d'image ont leur propre assistant
    private var textModels: [String] {
        models.filter { !$0.lowercased().contains("z-image") }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Modèles d'aide au prompt (texte)")
                .font(.headline.weight(.semibold))

            if textModels.isEmpty {
                Text("Aucun modèle disponible.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(textModels, id: \.self) { model in
                            Toggle(model, isOn: binding(for: model))
                                .toggleStyle(.checkbox)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 140)
            }

            Text("Préférez de petits modèles sans réflexion.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Case à cocher d'un modèle
    private func binding(for model: String) -> Binding<Bool> {
        Binding(
            get: { TextModelVisibilityStore.decode(json).contains(model) },
            set: { isOn in
                var selected = TextModelVisibilityStore.decode(json)
                if isOn {
                    selected.insert(model)
                } else {
                    selected.remove(model)
                }
                json = TextModelVisibilityStore.encode(selected)
            }
        )
    }
}

// MARK: - Prévisualisation
#Preview {
    PromptHelperModelsView(models: ["gemma3:4b", "qwen3.5:9b"])
        .padding()
        .frame(width: 400)
}
