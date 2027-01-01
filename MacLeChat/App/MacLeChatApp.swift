/// App/MacLeChatApp.swift

import Defaults
import SwiftUI
import SwiftData
import AppKit

// MARK: - Fermeture de l'app
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) {
        LlamaServerManager.shared.stop()
    }
}

@main
struct MacLeChatApp: App {
    // Arrête llama-server avec ⌘Q
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var chatViewModel: ChatViewModel
    @State private var messageViewModel: MessageViewModel
    @State private var codeHighlighter: CodeHighlighter
    
    // ✅ NOUVEAU : Écoute des réglages d'apparence
    @Default(.accentColorHex) private var accentColorHex
    @Default(.appearanceMode) private var appearanceMode

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([Chat.self, Message.self])
        // Base rangée dans le dossier de MacLeChat
        let modelConfiguration = ModelConfiguration(schema: schema, url: StoreLocation.url())
        
        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
    
    init() {
        let modelContext = sharedModelContainer.mainContext

        let chatViewModel = ChatViewModel(modelContext: modelContext)
        self._chatViewModel = State(initialValue: chatViewModel)
        
        let messageViewModel = MessageViewModel(modelContext: modelContext)
        self._messageViewModel = State(initialValue: messageViewModel)

        let codeHighlighter = CodeHighlighter(colorScheme: .light, fontSize: Defaults[.fontSize], enabled: Defaults[.codeHighlightingEnabled])
        _codeHighlighter = State(initialValue: codeHighlighter)

        UserDefaults.standard.set(true, forKey: "NSAutomaticSpellingCorrectionEnabled")
        UserDefaults.standard.set(true, forKey: "NSContinuousSpellCheckingEnabled")
        UserDefaults.standard.set(true, forKey: "NSGrammarCheckingEnabled")

        // ✅ MODIFIÉ : On charge les chats existants d'abord
        chatViewModel.load()
        
        // ✅ MODIFIÉ : On nettoie les "New Chat" fantômes
        chatViewModel.cleanupEmptyChats()
        
        // ✅ MODIFIÉ : Si on a des chats, on reprend le plus récent. Sinon on en crée un nouveau.
        if let mostRecentChat = chatViewModel.chats.first {
            chatViewModel.activeChat = mostRecentChat
            chatViewModel.selectedChats = [mostRecentChat]
            messageViewModel.load(of: mostRecentChat)
        } else {
            chatViewModel.create(model: Defaults[.defaultModel])
        }
    }
    
    var body: some Scene {
        WindowGroup {
            AppView()
                .environment(chatViewModel)
                .environment(messageViewModel)
                .environment(codeHighlighter)
                // ✅ NOUVEAU : Couleur personnalisée
                .tint(Color(hex: accentColorHex))
                // ✅ NOUVEAU : Mode clair / sombre / auto
                .preferredColorScheme(colorSchemeFor(appearanceMode))
        }
        .modelContainer(sharedModelContainer)
        .keyboardShortcut(KeyboardShortcut("n", modifiers: [.command, .shift]))
        .commands {
            CommandGroup(replacing: .textEditing) {
                if chatViewModel.selectedChats.count > 0 {
                    SidebarContextMenu(chatViewModel: chatViewModel)
                }
            }
            
            CommandGroup(after: .textEditing) {
                Divider()
                Button("Augmenter la taille du texte", action: increaseFontSize)
                    .keyboardShortcut("+", modifiers: [.command], localization: .custom)

                Button("Réduire la taille du texte", action: decreaseFontSize)
                    .keyboardShortcut("-", modifiers: [.command], localization: .custom)
            }
        }
        
        Settings {
            SettingsView()
                // Accès aux conversations pour la suppression groupée
                .environment(chatViewModel)
                .environment(messageViewModel)
                .modelContainer(sharedModelContainer)
        }
    }

    func increaseFontSize() {
        Defaults[.fontSize] += 1
    }

    func decreaseFontSize() {
        Defaults[.fontSize] = max(Defaults[.fontSize] - 1, 8)
    }
    
    // ✅ NOUVEAU : Conversion du mode texte en ColorScheme
    private func colorSchemeFor(_ mode: String) -> ColorScheme? {
        switch mode {
        case "light": return .light
        case "dark": return .dark
        default: return nil // "auto" suit macOS
        }
    }
}
