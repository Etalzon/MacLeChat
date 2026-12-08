// Views/Sidebar/SidebarContextMenu.swift

import SwiftUI

struct SidebarContextMenu: View {
    private let chatViewModel: ChatViewModel
    private let chat: Chat?
    
    init(chatViewModel: ChatViewModel, chat: Chat? = nil) {
        self.chatViewModel = chatViewModel
        self.chat = chat
    }
    
    var body: some View {
        @Bindable var chatViewModelBindable = chatViewModel
        
        Button("Renommer") {
            chatViewModelBindable.isRenameChatPresented = true
        }
        .disabled(chatViewModel.selectedChats.count > 1)
        
        Button("Supprimer") {
            chatViewModelBindable.isDeleteConfirmationPresented = true
        }
        .keyboardShortcut(.delete, modifiers: [.shift, .command])

        if let chat {
            Menu("Déplacer vers un dossier") {
                Button("Sans dossier") {
                    chatViewModel.moveChat(chat: chat, to: nil)
                }
                if !chatViewModel.folders.isEmpty {
                    Divider()
                    ForEach(chatViewModel.folders, id: \.self) { folderName in
                        Button(folderName) {
                            chatViewModel.moveChat(chat: chat, to: folderName)
                        }
                    }
                }
            }

        }
    }
}
