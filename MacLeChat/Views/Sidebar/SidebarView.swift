// Views/Sidebar/SidebarView.swift

import Defaults
import SwiftUI
import ViewCondition

struct SidebarView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    @Environment(MessageViewModel.self) private var messageViewModel
    @Environment(\.colorScheme) private var colorScheme
    
    @State private var isSearchVisible: Bool = false
    @FocusState private var isSearchFocused: Bool
    
    private func matchesSearch(_ chat: Chat) -> Bool {
        guard !chatViewModel.searchText.isEmpty else { return true }
        let query = chatViewModel.searchText.lowercased()
        if chat.name.lowercased().contains(query) { return true }
        if let folder = chat.folderName, folder.lowercased().contains(query) { return true }
        for message in chat.messages {
            if message.prompt.lowercased().contains(query) { return true }
            if let response = message.response, response.lowercased().contains(query) { return true }
        }
        return false
    }
    
    private var todayChats: [Chat] {
        let calendar = Calendar.current
        return chatViewModel.chats.filter { $0.folderName == nil && calendar.isDateInToday($0.modifiedAt) && matchesSearch($0) }.sorted { $0.modifiedAt > $1.modifiedAt }
    }
    
    private var yesterdayChats: [Chat] {
        let calendar = Calendar.current
        return chatViewModel.chats.filter { $0.folderName == nil && calendar.isDateInYesterday($0.modifiedAt) && matchesSearch($0) }.sorted { $0.modifiedAt > $1.modifiedAt }
    }
    
    private var previousDaysChats: [Chat] {
        let calendar = Calendar.current
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: Date()) ?? Date()
        return chatViewModel.chats.filter { $0.folderName == nil && $0.modifiedAt < calendar.startOfDay(for: twoDaysAgo) && matchesSearch($0) }.sorted { $0.modifiedAt > $1.modifiedAt }
    }
    
    private func folderChats(in folderName: String) -> [Chat] {
        chatViewModel.chats.filter { $0.folderName == folderName && matchesSearch($0) }.sorted { $0.modifiedAt > $1.modifiedAt }
    }
    
    private var isEmptySearchResult: Bool {
        guard !chatViewModel.searchText.isEmpty else { return false }
        return !chatViewModel.chats.contains(where: { matchesSearch($0) })
    }
    
    private var deleteConfirmationTitle: String {
        chatViewModel.selectedChats.count > 1 ? "Supprimer les conversations" : "Supprimer la conversation"
    }
    
    private var deleteConfirmationMessage: String {
        chatViewModel.selectedChats.count > 1
            ? "Voulez-vous vraiment supprimer ces conversations ?"
            : "Voulez-vous vraiment supprimer cette conversation ?"
    }
    
    var body: some View {
        @Bindable var chatViewModelBindable = chatViewModel
        
        VStack(spacing: 0) {
            searchBarView
            chatListView
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Color.secondary.opacity(0.18))
                    .frame(height: 1)

                SettingsLink {
                    Label("Réglages", systemImage: "gearshape")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Réglages (⌘+Comma)")
                .keyboardShortcut(",", modifiers: .command)
                .padding(.leading, 32)
            }
            .background(Color(NSColor.controlBackgroundColor).opacity(0.35))
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isSearchVisible.toggle()
                        if isSearchVisible {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { isSearchFocused = true }
                        } else {
                            chatViewModel.searchText = ""
                        }
                    }
                }) {
                    Image(systemName: isSearchVisible ? "magnifyingglass.circle.fill" : "magnifyingglass")
                }
                .help("Rechercher (⌘+F)")
                .keyboardShortcut("f", modifiers: .command)
            }
            
            SidebarToolbarContent {
                chatViewModel.create(model: Defaults[.defaultModel])
            } addFolderAction: {
                chatViewModel.addFolder()
            }
        }
        .alert(chatViewModel.folderNameBeingRenamed == nil ? "Nouveau dossier" : "Renommer le dossier", isPresented: $chatViewModelBindable.isFolderNamePresented) {
            TextField("Nom du dossier", text: $chatViewModelBindable.folderNameTemp)
            Button("Annuler", role: .cancel, action: {})
            Button(chatViewModel.folderNameBeingRenamed == nil ? "Créer" : "Renommer", action: chatViewModel.saveFolder)
        }
        .alert("Renommer la conversation", isPresented: $chatViewModelBindable.isRenameChatPresented) {
            TextField("Nom de la conversation", text: $chatViewModelBindable.chatNameTemp)
            Button("Annuler", role: .cancel, action: {})
            Button("Renommer", action: chatViewModel.rename)
        }
        .confirmationDialog(deleteConfirmationTitle, isPresented: $chatViewModelBindable.isDeleteConfirmationPresented) {
            Button("Annuler", role: .cancel, action: {})
            Button("Supprimer", role: .destructive, action: chatViewModel.remove)
        } message: {
            Text(deleteConfirmationMessage)
        }
        .confirmationDialog("Supprimer le dossier ?", isPresented: $chatViewModelBindable.isDeleteFolderConfirmationPresented) {
            Button("Annuler", role: .cancel) { chatViewModel.folderNamePendingDeletion = nil }
            Button("Supprimer le dossier", role: .destructive, action: chatViewModel.deletePendingFolder)
        } message: {
            Text("Les conversations de ce dossier seront conservées et replacées dans la liste chronologique.")
        }
        .onAppear(perform: chatViewModel.load)
        .onChange(of: chatViewModel.selectedChats) { oldSelectedChats, selectedChats in
            if selectedChats.count > 1 {
                chatViewModel.activeChat = nil
                messageViewModel.messages = []
            } else {
                guard let oldActiveChat = oldSelectedChats.first else { return }
                chatViewModel.removeTemporaryChat(chatToRemove: oldActiveChat)
                let selectedChatsArray = Array(selectedChats)
                guard let activeChat = selectedChatsArray.first else { return }
                chatViewModel.activeChat = activeChat
                messageViewModel.load(of: activeChat)
            }
        }
    }
    
    @ViewBuilder
    private var searchBarView: some View {
        if isSearchVisible {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Rechercher...", text: Binding(
                    get: { chatViewModel.searchText },
                    set: { chatViewModel.searchText = $0 }
                ))
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
                
                if !chatViewModel.searchText.isEmpty {
                    Button(action: { chatViewModel.searchText = "" }) {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }.buttonStyle(.plain)
                }
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isSearchVisible = false
                        chatViewModel.searchText = ""
                    }
                }) {
                    Image(systemName: "xmark").foregroundColor(.secondary)
                }.buttonStyle(.plain)
            }
            .padding(8)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
    
    @ViewBuilder
    private var chatListView: some View {
        List(selection: Binding(
            get: { chatViewModel.selectedChats },
            set: { chatViewModel.selectedChats = $0 }
        )) {
            listContent
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }
    
    @ViewBuilder
    private var listContent: some View {
        if isEmptySearchResult {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                    Text("Aucun résultat pour « \(chatViewModel.searchText) »").font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            }
        } else {
            ForEach(chatViewModel.folders, id: \.self) { folderName in
                let chats = folderChats(in: folderName)
                if chatViewModel.searchText.isEmpty || !chats.isEmpty {
                    Section {
                        ForEach(chats) { chat in chatRow(chat) }
                        if chats.isEmpty && chatViewModel.searchText.isEmpty {
                            Text("Dossier vide").font(.caption).foregroundStyle(.secondary).padding(.leading, 8)
                        }
                    } header: {
                        HStack {
                            Image(systemName: "folder.fill").foregroundStyle(.blue)
                            Text(folderName)
                            Spacer()
                        }
                        .contextMenu {
                            Button("Renommer le dossier") { chatViewModel.editFolder(folderName) }
                            Button("Supprimer le dossier", role: .destructive) {
                                chatViewModel.folderNamePendingDeletion = folderName
                                chatViewModel.isDeleteFolderConfirmationPresented = true
                            }
                        }
                    }
                }
            }
            
            if !todayChats.isEmpty {
                Section("Aujourd'hui") { ForEach(todayChats) { chat in chatRow(chat) } }
            }
            if !yesterdayChats.isEmpty {
                Section("Hier") { ForEach(yesterdayChats) { chat in chatRow(chat) } }
            }
            if !previousDaysChats.isEmpty {
                Section("Jours précédents") { ForEach(previousDaysChats) { chat in chatRow(chat) } }
            }
        }
    }
    
    private func chatRow(_ chat: Chat) -> some View {
        SidebarListItemView(
            chatViewModel: chatViewModel,
            chat: chat,
            name: chat.name,
            message: chat.firstMessage?.response,
            searchText: chatViewModel.searchText
        )
        .tag(chat)
        .contextMenu {
            Menu("Déplacer vers...") {
                Button("Non classé") { chatViewModel.moveChat(chat: chat, to: nil) }
                Divider()
                ForEach(chatViewModel.folders, id: \.self) { folder in
                    Button(folder) { chatViewModel.moveChat(chat: chat, to: folder) }
                }
            }
            Divider()
            Button("Renommer") {
                chatViewModel.selectedChats = [chat]
                chatViewModel.chatNameTemp = chat.name
                chatViewModel.isRenameChatPresented = true
            }
            Button("Supprimer", role: .destructive) {
                chatViewModel.selectedChats = [chat]
                chatViewModel.isDeleteConfirmationPresented = true
            }
        }
    }
}
