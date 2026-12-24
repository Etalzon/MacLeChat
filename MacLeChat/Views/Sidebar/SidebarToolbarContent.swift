/// Views/Sidebar/SidebarToolbarContent.swift

import SwiftUI

struct SidebarToolbarContent: ToolbarContent {
    private let addAction: () -> Void
    private let addFolderAction: () -> Void
    
    init(addAction: @escaping () -> Void, addFolderAction: @escaping () -> Void) {
        self.addAction = addAction
        self.addFolderAction = addFolderAction
    }
    
    var body: some ToolbarContent {
        ToolbarItemGroup {
            Spacer()

            Button(action: addFolderAction) {
                Label("Nouveau dossier", systemImage: "folder.badge.plus")
                    .labelStyle(.iconOnly)
            }
            .help("Nouveau dossier")
            .accessibilityLabel("Nouveau dossier")
            
            Button(action: addAction) {
                Label("Nouvelle conversation", systemImage: "square.and.pencil")
                    .labelStyle(.iconOnly)
            }
            .keyboardShortcut("n")
            .help("Nouvelle conversation")
            .accessibilityLabel("Nouvelle conversation")
        }
    }
}
