/// Views/Settings/Subviews/ExperimentalView.swift

import Defaults
import SwiftUI

struct ExperimentalView: View {
    @Default(.codeHighlightingEnabled) private var codeHighlightingEnabled
    
    // ✅ NOUVEAU : Réglages d'apparence déplacés ici
    @Default(.accentColorHex) private var accentColorHex
    @Default(.appearanceMode) private var appearanceMode
    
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
            
            // ✅ Existant : Code en couleur
            Section {
                Box {
                    HStack(alignment: .center) {
                        Text("Code en couleur")
                            .fontWeight(.semibold)
                        
                        Spacer()
                        
                        Toggle("", isOn: $codeHighlightingEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            } footer: {
                SectionFooter("Cela pourrait affecter la génération et le défilement des performances.")
            }
        }
    }
}
