/// Views/Sidebar/SidebarView.swift

import Defaults
import SwiftUI
import ViewCondition
import AppKit
import UniformTypeIdentifiers

struct SidebarView: View {
    @Environment(ChatViewModel.self) private var chatViewModel
    @Environment(MessageViewModel.self) private var messageViewModel
    @Environment(\.colorScheme) private var colorScheme
    
    @State private var isSearchVisible: Bool = false
    @FocusState private var isSearchFocused: Bool
    
    @State private var isNewTagPresented: Bool = false
    @State private var newTagName: String = ""
    @State private var newTagColorHex: String = TagDefinition.defaultColors.first ?? "#FF3B30"
    @State private var isGalleryPresented: Bool = false
    @State private var exportError: String?
    // Volet des conversations, conservé entre deux lancements
    @AppStorage("isConversationsExpanded") private var isConversationsExpanded = true
    
    enum ExportFormat: String {
        case markdown = "md"
        case txt = "txt"
        case pdf = "pdf"
    }
    
    private func matchesSearch(_ chat: Chat) -> Bool {
        if let activeTag = chatViewModel.activeTagFilter {
            guard chat.tags.contains(activeTag) else { return false }
        }
        guard !chatViewModel.searchText.isEmpty else { return true }
        let query = chatViewModel.searchText.lowercased()
        if chat.name.lowercased().contains(query) { return true }
        if let folder = chat.folderName, folder.lowercased().contains(query) { return true }
        if chat.tags.contains(where: { $0.lowercased().contains(query) }) { return true }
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
        // Tout ce qui précède hier, avant-hier compris
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        return chatViewModel.chats.filter { $0.folderName == nil && $0.modifiedAt < calendar.startOfDay(for: yesterday) && matchesSearch($0) }.sorted { $0.modifiedAt > $1.modifiedAt }
    }
    
    private func folderChats(in folderName: String) -> [Chat] {
        chatViewModel.chats.filter { $0.folderName == folderName && matchesSearch($0) }.sorted { $0.modifiedAt > $1.modifiedAt }
    }
    
    private var isEmptySearchResult: Bool {
        guard !chatViewModel.searchText.isEmpty || chatViewModel.activeTagFilter != nil else { return false }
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
            staticIconBar
            
            if let activeTag = chatViewModel.activeTagFilter {
                activeTagBanner(tagName: activeTag)
            }
            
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
            .background(Color(NSColor.controlBackgroundColor))
        }
        .sheet(isPresented: $isNewTagPresented) {
            NewTagSheet(
                isPresented: $isNewTagPresented,
                name: $newTagName,
                colorHex: $newTagColorHex
            ) {
                chatViewModel.createTag(name: newTagName, colorHex: newTagColorHex)
            }
        }
        .sheet(isPresented: $isGalleryPresented) {
            ImageGalleryView()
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
        .alert("Erreur d'export", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("OK", role: .cancel) { exportError = nil }
        } message: {
            if let exportError {
                Text(exportError)
            }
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
    private func activeTagBanner(tagName: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "tag.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Filtre : \(tagName)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    chatViewModel.activeTagFilter = nil
                }
            } label: {
                Label("Effacer", systemImage: "xmark.circle.fill")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.blue)
            .help("Retirer le filtre de tag et revenir à l'historique complet")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.accentColor.opacity(0.12))
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }
    
    @ViewBuilder
    private var staticIconBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 14) {
                // Recherche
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
                        .frame(width: 24, height: 24)
                }
                .help("Rechercher (⌘+F)")
                .keyboardShortcut("f", modifiers: .command)
                
                // Galerie
                Button(action: {
                    isGalleryPresented = true
                }) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .frame(width: 24, height: 24)
                }
                .help("Galerie d'images")
                
                // Tag
                Button(action: {
                    newTagName = ""
                    newTagColorHex = TagDefinition.defaultColors.randomElement() ?? "#FF3B30"
                    isNewTagPresented = true
                }) {
                    Image(systemName: "tag.fill")
                        .frame(width: 24, height: 24)
                }
                .help("Nouveau tag")
                
                // Nouveau dossier
                Button(action: {
                    chatViewModel.addFolder()
                }) {
                    Image(systemName: "folder.badge.plus")
                        .frame(width: 24, height: 24)
                }
                .help("Nouveau dossier")
                
                // Nouvelle conversation
                Button(action: {
                    chatViewModel.create(model: Defaults[.defaultModel])
                }) {
                    Image(systemName: "square.and.pencil")
                        .frame(width: 24, height: 24)
                }
                .keyboardShortcut("n")
                .help("Nouvelle conversation (⌘+N)")
                
                // ✅ Exporter : couleur primaire forcée + chevron masqué
                Menu {
                    Button("Markdown (.md)") { exportConversation(format: .markdown) }
                    Button("Texte brut (.txt)") { exportConversation(format: .txt) }
                    Button("PDF (.pdf)") { exportConversation(format: .pdf) }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .tint(.primary)
                .fixedSize()
                .help("Exporter la conversation")
                .disabled(chatViewModel.activeChat?.messages.contains(where: { !$0.isHidden }) != true)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }
    
    private func exportConversation(format: ExportFormat) {
        guard let chat = chatViewModel.activeChat else { return }
        
        let panel = NSSavePanel()
        switch format {
        case .markdown:
            panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        case .txt:
            panel.allowedContentTypes = [.plainText]
        case .pdf:
            panel.allowedContentTypes = [.pdf]
        }
        
        panel.nameFieldStringValue = "\(chat.name).\(format.rawValue)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        
        do {
            switch format {
            case .markdown:
                let content = ConversationExporter.markdown(for: chat)
                try content.write(to: url, atomically: true, encoding: .utf8)
            case .txt:
                let content = ConversationExporter.text(for: chat)
                try content.write(to: url, atomically: true, encoding: .utf8)
            case .pdf:
                let content = ConversationExporter.text(for: chat)
                try ConversationExporter.writePDF(content, to: url)
            }
        } catch {
            exportError = error.localizedDescription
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
                    }
                    .buttonStyle(.plain)
                    .help("Effacer la recherche")
                }
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isSearchVisible = false
                        chatViewModel.searchText = ""
                    }
                }) {
                    Image(systemName: "xmark").foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Fermer la recherche")
            }
            .padding(8)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)
            .padding(.horizontal, 8)
            .padding(.top, 4)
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
        if !chatViewModel.tagDefinitions.isEmpty {
            Section {
                TagFlowLayout(spacing: 6) {
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            chatViewModel.activeTagFilter = nil
                        }
                    }) {
                        Text("Tous")
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                chatViewModel.activeTagFilter == nil
                                    ? Color.accentColor
                                    : Color.gray.opacity(0.2)
                            )
                            .foregroundStyle(
                                chatViewModel.activeTagFilter == nil
                                    ? .white
                                    : .primary
                            )
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Afficher tout l'historique des conversations")
                    
                    ForEach(chatViewModel.tagDefinitions) { tag in
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if chatViewModel.activeTagFilter == tag.name {
                                    chatViewModel.activeTagFilter = nil
                                } else {
                                    chatViewModel.activeTagFilter = tag.name
                                }
                            }
                        }) {
                            Text(tag.name)
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    chatViewModel.activeTagFilter == tag.name
                                        ? Color(hex: tag.colorHex)
                                        : Color(hex: tag.colorHex).opacity(0.2)
                                )
                                .foregroundStyle(
                                    chatViewModel.activeTagFilter == tag.name
                                        ? .white
                                        : Color(hex: tag.colorHex)
                                )
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(chatViewModel.activeTagFilter == tag.name
                              ? "Retirer le filtre « \(tag.name) »"
                              : "Filtrer par « \(tag.name) »")
                        .contextMenu {
                            Button("Supprimer ce tag", role: .destructive) {
                                chatViewModel.deleteTag(name: tag.name)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                HStack {
                    Text("Tags")
                    Spacer()
                    if chatViewModel.activeTagFilter != nil {
                        Button("Tout afficher") {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                chatViewModel.activeTagFilter = nil
                            }
                        }
                        .font(.caption2)
                        .buttonStyle(.plain)
                        .foregroundStyle(.blue)
                        .help("Retirer le filtre et revenir à l'historique complet")
                    }
                }
            }
        }
        
        if isEmptySearchResult {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                    Text("Aucun résultat").font(.callout).foregroundStyle(.secondary)
                    if chatViewModel.activeTagFilter != nil {
                        Button("Afficher tout l'historique") {
                            chatViewModel.activeTagFilter = nil
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Retirer le filtre de tag")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            }
        } else {
            ForEach(chatViewModel.folders, id: \.self) { folderName in
                let chats = folderChats(in: folderName)
                if chatViewModel.searchText.isEmpty && chatViewModel.activeTagFilter == nil || !chats.isEmpty {
                    Section {
                        ForEach(chats) { chat in chatRow(chat) }
                        if chats.isEmpty && chatViewModel.searchText.isEmpty && chatViewModel.activeTagFilter == nil {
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
            
            // MARK: - Conversations hors dossiers (volet repliable)
            if unfiledCount > 0 {
                conversationsHeader
                
                if showsConversations {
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
        }
    }
    
    // Nombre de conversations hors dossiers
    private var unfiledCount: Int {
        todayChats.count + yesterdayChats.count + previousDaysChats.count
    }
    
    // Une recherche ou un filtre ouvre toujours le volet
    private var showsConversations: Bool {
        isConversationsExpanded || !chatViewModel.searchText.isEmpty || chatViewModel.activeTagFilter != nil
    }
    
    // Ligne cliquable qui ouvre ou ferme le volet
    private var conversationsHeader: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                isConversationsExpanded.toggle()
            }
        } label: {
            HStack {
                Image(systemName: "bubble.left.and.bubble.right")
                Text("Conversations (\(unfiledCount))")
                    .font(.headline)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .rotationEffect(.degrees(showsConversations ? 90 : 0))
            }
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Réduire ou afficher les conversations")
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
            if !chatViewModel.tagDefinitions.isEmpty {
                Menu("Tags") {
                    ForEach(chatViewModel.tagDefinitions) { tag in
                        Button {
                            if chat.tags.contains(tag.name) {
                                chatViewModel.removeTag(name: tag.name, from: chat)
                            } else {
                                chatViewModel.addTag(name: tag.name, to: chat)
                            }
                        } label: {
                            HStack {
                                Text(tag.name)
                                if chat.tags.contains(tag.name) {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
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

struct TagFlowLayout: Layout {
    var spacing: CGFloat = 6
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let result = arrange(subviews: subviews, maxWidth: maxWidth)
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(subviews: subviews, maxWidth: bounds.width)
        for (index, subview) in subviews.enumerated() {
            let point = result.positions[index]
            subview.place(
                at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                proposal: .unspecified
            )
        }
    }
    
    private func arrange(subviews: Subviews, maxWidth: CGFloat) -> (size: CGSize, positions: [CGPoint]) {
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0
        
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            maxRowWidth = max(maxRowWidth, x - spacing)
        }
        
        return (CGSize(width: maxRowWidth, height: y + rowHeight), positions)
    }
}

struct NewTagSheet: View {
    @Binding var isPresented: Bool
    @Binding var name: String
    @Binding var colorHex: String
    let onCreate: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Nouveau tag")
                .font(.headline)
            
            Text("Choisissez un nom et une couleur.")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            TextField("Nom du tag", text: $name)
                .textFieldStyle(.roundedBorder)
            
            HStack {
                Text("Couleur")
                Spacer()
                ColorPicker("", selection: Binding(
                    get: { Color(hex: colorHex) },
                    set: { newColor in
                        if let hex = newColor.toHex() {
                            colorHex = hex
                        }
                    }
                ))
                .labelsHidden()
            }
            
            HStack {
                Button("Annuler") {
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)
                
                Spacer()
                
                Button("Créer") {
                    onCreate()
                    isPresented = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 320)
    }
}
