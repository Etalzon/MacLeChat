/// Views/Settings/Subviews/SettingsView.swift

import SwiftUI

struct SettingsView: View {
    var body: some View {
        VStack {
            TabView {
                GeneralView()
                    .tabItem {
                        Label("Général", systemImage: "gearshape")
                    }
                
                // ✅ MODIFIÉ : L'onglet est renommé en "Apparence"
                ExperimentalView()
                    .tabItem {
                        Label("Apparence", systemImage: "paintpalette")
                    }
            }
        }
        .padding()
        .frame(width: 512)
    }
}
