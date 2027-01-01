/// Views/Settings/Subviews/GeneralView.swift

import Defaults
import SwiftUI
import Foundation

enum TextModelVisibilityStore {
    static let storageKey = "hiddenTextModelsJSON"
    static let defaultHiddenJSON = "[\"mimo-v2.6:latest\",\"deepseek-r1:14b\"]"
    
    static func decode(_ json: String) -> Set<String> {
        guard let data = json.data(using: .utf8),
              let arr = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return Set(arr)
    }
    
    static func encode(_ set: Set<String>) -> String {
        let arr = Array(set).sorted()
        guard let data = try? JSONEncoder().encode(arr),
              let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }
}

private struct OllamaTagsResponse: Codable {
    let models: [OllamaTagModel]
}

private struct OllamaTagModel: Codable {
    let name: String
}

struct GeneralView: View {
    @Default(.defaultHost) private var defaultHost
    @Default(.defaultPersonaID) private var defaultPersonaID
    
    // ✅ Désactivé par défaut pour les nouvelles conversations
    @AppStorage("defaultWebSearchEnabled") private var defaultWebSearchEnabled: Bool = false
    
    @AppStorage("hiddenTextModelsJSON") private var hiddenTextModelsJSON: String = "[\"mimo-v2.6:latest\",\"deepseek-r1:14b\"]"
    @State private var hiddenModels: Set<String> = []
    @State private var allModels: [String] = []
    @State private var isLoadingModels = false
    @State private var modelsError: String?
    
    @State private var isUpdateOllamaHostPresented = false
    @State private var isPersonaPromptPresented = false
    
    private var visibleCount: Int {
        allModels.filter { !hiddenModels.contains($0) }.count
    }
    
    // Fenêtre de suppression groupée
    @State private var isBulkDeletePresented = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // MARK: - Hôte Ollama
                VStack(spacing: 8) {
                    Box {
                        VStack(spacing: 6) {
                            Text("Hôte Ollama par défaut")
                                .font(.headline.weight(.semibold))
                                .multilineTextAlignment(.center)
                            
                            HStack {
                                Text(defaultHost)
                                    .help(defaultHost)
                                    .lineLimit(1)
                                    .foregroundColor(.secondary)
                                
                                Spacer()
                                
                                Button("Modifier", action: { isUpdateOllamaHostPresented = true })
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    
                    SectionFooter("Cet hôte est utilisé pour les nouvelles conversations.")
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                
                // MARK: - Persona par défaut
                VStack(spacing: 8) {
                    Box {
                        VStack(spacing: 8) {
                            Text("Persona par défaut")
                                .font(.headline.weight(.semibold))
                                .multilineTextAlignment(.center)
                            
                            HStack {
                                Picker("Persona", selection: $defaultPersonaID) {
                                    ForEach(ChatPersona.allCases) { persona in
                                        Text(persona.title).tag(persona.id)
                                    }
                                }
                                
                                Button("Modifier le prompt…") {
                                    isPersonaPromptPresented = true
                                }
                                .disabled(ChatPersona(rawValue: defaultPersonaID) == nil)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    
                    if let summary = ChatPersona(rawValue: defaultPersonaID)?.summary, !summary.isEmpty {
                        Text(summary)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                    Text("Le prompt personnalisé est partagé par toutes les discussions utilisant ce rôle.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                
                // MARK: - Taille de police
                Box {
                    DefaultFontSizeField()
                        .frame(maxWidth: .infinity)
                }
                
                // MARK: - Modèles texte
                VStack(spacing: 8) {
                    Text("Modèles texte")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                    
                    Box {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("Modèles visibles dans « Gestion du modèle texte »")
                                    .font(.headline.weight(.semibold))
                                Spacer()
                                Button {
                                    fetchModels()
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .buttonStyle(.plain)
                                .help("Rafraîchir la liste des modèles")
                                .disabled(isLoadingModels)
                            }
                            
                            if isLoadingModels {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text("Chargement des modèles…")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } else if let modelsError {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(modelsError)
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                    Button("Réessayer") { fetchModels() }
                                        .buttonStyle(.link)
                                        .font(.caption)
                                }
                            } else if allModels.isEmpty {
                                Text("Aucun modèle trouvé sur l'hôte Ollama.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                HStack {
                                    Text("\(visibleCount) visible(s) sur \(allModels.count)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button("Tout afficher") { updateHiddenModels([]) }
                                        .font(.caption)
                                        .buttonStyle(.link)
                                    Text("•").foregroundStyle(.secondary)
                                    Button("Tout masquer") { updateHiddenModels(Set(allModels)) }
                                        .font(.caption)
                                        .buttonStyle(.link)
                                }
                                
                                ScrollView {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ForEach(allModels, id: \.self) { model in
                                            Toggle(isOn: Binding(
                                                get: { !hiddenModels.contains(model) },
                                                set: { isVisible in
                                                    var updated = hiddenModels
                                                    if isVisible {
                                                        updated.remove(model)
                                                    } else {
                                                        updated.insert(model)
                                                    }
                                                    updateHiddenModels(updated)
                                                }
                                            )) {
                                                Text(model)
                                                    .lineLimit(1)
                                                    .truncationMode(.middle)
                                            }
                                            .toggleStyle(.checkbox)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .frame(height: 160)
                                .background(Color(NSColor.textBackgroundColor).opacity(0.35))
                                .cornerRadius(6)
                                
                                Text("Les modèles décochés n'apparaissent plus dans les menus de sélection du modèle texte.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                
                // MARK: - Conversations
                Box {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Conversations")
                            .font(.headline.weight(.semibold))
                        Text("Supprimer les conversations sans dossier ni tag.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Choisir les conversations…") {
                            isBulkDeletePresented = true
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .sheet(isPresented: $isBulkDeletePresented) {
                    BulkDeleteSheet()
                }
                
                // MARK: - Recherche Web (DuckDuckGo)
                VStack(spacing: 8) {
                    Box {
                        Toggle(isOn: $defaultWebSearchEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Recherche Web (DuckDuckGo)")
                                    .font(.headline.weight(.semibold))
                                Text("Désactivée par défaut pour les nouvelles conversations.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                        .frame(maxWidth: .infinity)
                    }
                    
                    SectionFooter("Active ou désactive DuckDuckGo pour les nouvelles conversations. Ce réglage est le même que le bouton de la barre latérale droite. Désactivé par défaut. Jusqu'à 300 caractères de la question sont transmis ; les images ne sont pas envoyées.")
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $isUpdateOllamaHostPresented) {
            UpdateOllamaHostSheet(host: defaultHost) { host in
                self.defaultHost = host
            }
        }
        .sheet(isPresented: $isPersonaPromptPresented) {
            if let persona = ChatPersona(rawValue: defaultPersonaID) {
                UpdateSystemPromptSheet(prompt: persona.systemPrompt) { prompt in
                    persona.saveSystemPrompt(prompt)
                }
            }
        }
        .onAppear {
            hiddenModels = TextModelVisibilityStore.decode(hiddenTextModelsJSON)
            fetchModels()
        }
        .onChange(of: defaultHost) { _, _ in
            fetchModels()
        }
        .onChange(of: hiddenTextModelsJSON) { _, newValue in
            let decoded = TextModelVisibilityStore.decode(newValue)
            if decoded != hiddenModels {
                hiddenModels = decoded
            }
        }
    }
    
    private func updateHiddenModels(_ newSet: Set<String>) {
        hiddenModels = newSet
        hiddenTextModelsJSON = TextModelVisibilityStore.encode(newSet)
    }
    
    private func fetchModels() {
        var host = defaultHost.trimmingCharacters(in: .whitespacesAndNewlines)
        while host.hasSuffix("/") { host.removeLast() }
        if !host.hasPrefix("http://") && !host.hasPrefix("https://") {
            host = "http://" + host
        }
        
        guard let baseURL = URL(string: host), baseURL.host != nil else {
            modelsError = "L'hôte Ollama par défaut est invalide."
            allModels = []
            isLoadingModels = false
            return
        }
        
        isLoadingModels = true
        modelsError = nil
        
        let tagsURL = baseURL.appendingPathComponent("api/tags")
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: tagsURL)
                let decoded = try JSONDecoder().decode(OllamaTagsResponse.self, from: data)
                let names = decoded.models.map(\.name).sorted()
                await MainActor.run {
                    self.allModels = names
                    self.isLoadingModels = false
                }
            } catch {
                await MainActor.run {
                    self.modelsError = "Impossible de charger les modèles : \(error.localizedDescription)"
                    self.allModels = []
                    self.isLoadingModels = false
                }
            }
        }
    }
}
