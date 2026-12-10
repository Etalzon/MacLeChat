/// Views/Settings/Subviews/GeneralView.swift

import Defaults
import SwiftUI

struct GeneralView: View {
    @Default(.defaultHost) private var defaultHost
    @Default(.defaultPersonaID) private var defaultPersonaID
    
    // ✅ NOUVEAU : Réglages d'apparence
    @Default(.accentColorHex) private var accentColorHex
    @Default(.appearanceMode) private var appearanceMode
    
    @State private var isUpdateOllamaHostPresented = false
    @State private var isPersonaPromptPresented = false
    
    var body: some View {
        Form {
            // ✅ NOUVEAU : Section Apparence
            Section {
                Box {
                    Text("Apparence")
                        .font(.headline.weight(.semibold))
                    
                    Picker("Mode", selection: $appearanceMode) {
                        Text("Automatique (macOS)").tag("auto")
                        Text("Clair").tag("light")
                        Text("Sombre").tag("dark")
                    }
                    .pickerStyle(.segmented)
                    
                    HStack {
                        Text("Couleur d'accentuation")
                        Spacer()
                        ColorPicker("", selection: Binding(
                            get: { Color(hex: accentColorHex) },
                            set: { newColor in
                                if let hex = newColor.toHex() {
                                    accentColorHex = hex
                                }
                            }
                        ))
                        .labelsHidden()
                    }
                    .padding(.top, 8)
                }
            } footer: {
                SectionFooter("Personnalise l'apparence de l'application et la couleur des bulles.")
                    .padding(.bottom)
            }
            
            Section {
                Box {
                    Text("Hôte Ollama par défaut")
                        .font(.headline.weight(.semibold))
                    
                    HStack {
                        Text(defaultHost)
                            .help(defaultHost)
                            .lineLimit(1)
                            .foregroundColor(.secondary)
                        
                        Spacer()
                        
                        Button("Modifier", action: { isUpdateOllamaHostPresented = true })
                    }
                }
            } footer: {
                SectionFooter("Cet hôte est utilisé pour les nouvelles conversations.")
                    .padding(.bottom)
            }
            
            Section {
                Box {
                    Text("Persona par défaut")
                        .font(.headline.weight(.semibold))
                    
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
            } footer: {
                Text(ChatPersona(rawValue: defaultPersonaID)?.summary ?? "")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Le prompt personnalisé est partagé par toutes les discussions utilisant ce rôle.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                Box {
                    DefaultFontSizeField()
                }
            }

            Section {
            } footer: {
                SectionFooter("Active ou désactive DuckDuckGo pour les nouvelles conversations. Le réglage peut être changé dans les préférences de chaque conversation. Jusqu'à 300 caractères de la question sont transmis ; les images ne sont pas envoyées.")
            }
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
    }
}
