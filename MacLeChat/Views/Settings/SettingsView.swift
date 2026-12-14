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
                
                ExperimentalView()
                    .tabItem {
                        Label("Apparence", systemImage: "paintpalette")
                    }
                
                // ✅ NOUVEAU : Onglet Prompts
                PromptsSettingsView()
                    .tabItem {
                        Label("Prompts", systemImage: "text.bubble")
                    }
            }
        }
        .padding()
        .frame(width: 512)
    }
}
