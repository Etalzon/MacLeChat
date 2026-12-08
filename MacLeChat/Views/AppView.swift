// Views/AppView.swift

import SwiftUI

struct AppView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 256, ideal: 256)
                .background(sidebarColor.ignoresSafeArea())
        } detail: {
            ChatView()
        }
    }

    private var sidebarColor: Color {
        colorScheme == .dark ? .macLeChatDarkSidebar : .macLeChatLightSidebar
    }
}
