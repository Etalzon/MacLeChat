// Views/Settings/Subviews/SettingsView.swift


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
                        Label("Expérimental", systemImage: "testtube.2")
                    }
            }
        }
        .padding()
        .frame(width: 512)
    }
}
