/// Views/Settings/Subviews/SettingsView.swift

import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralView()
                .tabItem {
                    Label("Général", systemImage: "gearshape")
                }
            
            ExperimentalView()
                .tabItem {
                    Label("Apparence", systemImage: "paintpalette")
                }
            
            PromptsSettingsView()
                .tabItem {
                    Label("Prompts", systemImage: "text.bubble")
                }
        }
        .padding()
        .frame(
            minWidth: 512,
            idealWidth: 600,
            maxWidth: .infinity,
            minHeight: 480,
            idealHeight: 600,
            maxHeight: .infinity
        )
    }
}
