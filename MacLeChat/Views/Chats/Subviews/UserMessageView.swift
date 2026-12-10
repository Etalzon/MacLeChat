/// Views/Chats/Subviews/UserMessageView.swift

import SwiftUI

struct UserMessageView: View {
    let content: String
    let imagesBase64: [String]?
    let attachmentNames: [String]?
    let searchText: String
    let usedWebSearch: Bool
    let copyAction: (String) -> Void
    
    var body: some View {
        HStack {
            Spacer()
            VStack(alignment: .trailing, spacing: 8) {
                
                // 1. Images
                if let imagesBase64 = imagesBase64 {
                    ForEach(imagesBase64, id: \.self) { base64 in
                        if let data = Data(base64Encoded: base64),
                           let nsImage = NSImage(data: data) {
                            Image(nsImage: nsImage)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: 300, maxHeight: 300)
                                .cornerRadius(12)
                        }
                    }
                }
                
                // 2. Fichiers joints
                if let attachmentNames = attachmentNames {
                    let uniqueNames = Array(Set(attachmentNames)).sorted()
                    ForEach(uniqueNames, id: \.self) { name in
                        let isPDF = name.lowercased().hasSuffix(".pdf")
                        HStack {
                            Image(systemName: isPDF ? "doc.richtext.fill" : "doc.text.fill")
                                .font(.title2)
                                .foregroundColor(isPDF ? .red : .blue)
                            VStack(alignment: .leading) {
                                Text(name).font(.headline).foregroundColor(.primary).lineLimit(1)
                                Text(isPDF ? "PDF" : "Fichier texte").font(.caption).foregroundColor(.secondary)
                            }
                        }
                        .padding(12)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(12)
                    }
                }
                
                // Badge indiquant si une recherche Web a été utilisée.
                if usedWebSearch {
                    HStack(spacing: 4) {
                        Image(systemName: "globe")
                        Text("Recherche Web")
                    }
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(8)
                }
                
                // 4. Le texte de la question
                Text(highlightedText(content, query: searchText))
                    .padding(12)
                    .background(Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(16)
                
                // ✅ NOUVEAU : Icône copier sous la question
               HStack(spacing: 8) {
                   Button(action: { copyAction(content) }) {
                       Image(systemName: "doc.on.doc")
                           .font(.caption)
                   }
                   .buttonStyle(.plain)
                   .help("Copier le message")
               }
               .foregroundStyle(.secondary)
               .padding(.top, 2)
           }
            .contextMenu {
                Button("Copier") { copyAction(content) }
            }
        }
    }
    
    // Fonction de surbrillance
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
