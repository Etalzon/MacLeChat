/// Views/Chats/AssitantMessageView.Swift

import Defaults
import MarkdownUI
import SwiftUI
import AppKit

struct AssistantMessageView: View {
    let content: String
    let imageBase64: String?
    let isImageGeneration: Bool
    let isGenerating: Bool
    let isLastMessage: Bool
    let searchText: String
    let messageId: UUID // ✅ NOUVEAU : On a besoin de l'ID du message
    
    let copyAction: (String) -> Void
    let regenerateAction: () -> Void
    
    @Default(.fontSize) private var fontSize
    @Environment(CodeHighlighter.self) private var codeHighlighter
    
    // ✅ NOUVEAU : Gestionnaire de voix
    @State private var ttsManager = TextToSpeechManager.shared
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            
            if isImageGeneration, let imageBase64 = imageBase64,
               let data = Data(base64Encoded: imageBase64),
               let nsImage = NSImage(data: data) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 512, maxHeight: 512)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .contextMenu {
                        Button("Copier l'image") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.writeObjects([nsImage])
                        }
                    }
            } else if isGenerating && content.isEmpty {
                // Indicateur d'attente, avec texte au démarrage de llama-server
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    if isLastMessage && LlamaServerManager.shared.isLoading {
                        Text("Chargement du modèle…")
                            .foregroundStyle(.secondary)
                    }
                }
            } else if content.isEmpty {
                EmptyView()
            } else if !searchText.isEmpty,
                      content.range(of: searchText, options: .caseInsensitive) != nil {
                Text(highlightedText(content, query: searchText))
                    .font(.system(size: fontSize))
                    .textSelection(.enabled)
            } else {
                Markdown(content)
                    .markdownTheme(
                        Theme.macLeChat
                            .text {
                                FontProperties(size: CGFloat(fontSize))
                            }
                        // ✅ Marges internes des cellules de tableau (retourne une View)
                            .tableCell { configuration in
                                configuration.label
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                            }
                    )
                    .markdownCodeSyntaxHighlighter(codeHighlighter)
                    .textSelection(.enabled)
            }
            
            if !isGenerating {
                HStack(spacing: 12) { // J'ai ajouté un espacement entre les boutons
                    // Bouton Copier
                    Button(action: {
                        if isImageGeneration, let imageBase64 = imageBase64,
                           let data = Data(base64Encoded: imageBase64),
                           let nsImage = NSImage(data: data) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.writeObjects([nsImage])
                        } else {
                            copyAction(content)
                        }
                    }) {
                        Image(systemName: isImageGeneration ? "photo.on.rectangle" : "doc.on.doc")
                    }
                    .buttonStyle(.plain)
                    .help(isImageGeneration ? "Copier l'image" : "Copier le texte")
                    
                    // ✅ NOUVEAU : Bouton Écouter (seulement pour le texte)
                    if !isImageGeneration && !content.isEmpty {
                        Button(action: {
                            ttsManager.toggleSpeaking(text: content, id: messageId)
                        }) {
                            Image(systemName: ttsManager.isSpeaking && ttsManager.currentMessageId == messageId ? "stop.circle.fill" : "speaker.wave.2")
                                .foregroundStyle(ttsManager.isSpeaking && ttsManager.currentMessageId == messageId ? .red : .secondary)
                        }
                        .buttonStyle(.plain)
                        .help(ttsManager.isSpeaking && ttsManager.currentMessageId == messageId ? "Arrêter la lecture" : "Écouter la réponse")
                    }
                    
                    // Bouton Régénérer
                    if isLastMessage {
                        Button(action: regenerateAction) {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.plain)
                        .help("Régénérer")
                    }
                }
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            }
        }
    }
    
    private func highlightedText(_ text: String, query: String) -> AttributedString {
        var attributedString = AttributedString(text)
        guard !query.isEmpty else { return attributedString }
        
        let lowercasedText = text.lowercased()
        let lowercasedQuery = query.lowercased()
        var searchRange = lowercasedText.startIndex..<lowercasedText.endIndex
        
        while let range = lowercasedText.range(of: lowercasedQuery, range: searchRange) {
            if let attrRange = Range(range, in: attributedString) {
                attributedString[attrRange].backgroundColor = .yellow
                attributedString[attrRange].foregroundColor = .black
            }
            searchRange = range.upperBound..<lowercasedText.endIndex
        }
        return attributedString
    }
}
