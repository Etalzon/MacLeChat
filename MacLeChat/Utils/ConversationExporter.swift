/// Utils/ConversationExporter.swift

import AppKit
import CoreText
import Foundation

enum ConversationExporter {
    // ✅ Format Texte Brut (.txt)
    static func text(for chat: Chat) -> String {
        let messages = chat.messages
            .filter { !$0.isHidden }
            .sorted { $0.createdAt < $1.createdAt }

        var sections = [
            chat.name,
            "Modèle : \(chat.model)",
            "Date d’exportation : \(Date.now.formatted(date: .long, time: .shortened))"
        ]

        for message in messages {
            var section = "Utilisateur :\n\(message.fullPrompt ?? message.prompt)"
            if let attachmentNames = message.attachmentNames, !attachmentNames.isEmpty {
                section += "\n\nPièces jointes : \(attachmentNames.joined(separator: ", "))"
            }
            if message.usedWebSearch {
                section += "\nRecherche Web : DuckDuckGo"
            }
            if let response = message.response, !response.isEmpty {
                section += "\n\nAssistant :\n\(response)"
            }
            sections.append(section)
        }

        return sections.joined(separator: "\n\n---\n\n")
    }

    // ✅ NOUVEAU : Format Markdown (.md)
    static func markdown(for chat: Chat) -> String {
        let messages = chat.messages
            .filter { !$0.isHidden }
            .sorted { $0.createdAt < $1.createdAt }

        var result = "# \(chat.name)\n\n"
        result += "**Modèle** : \(chat.model)\n"
        result += "**Date d’exportation** : \(Date.now.formatted(date: .long, time: .shortened))\n\n---\n\n"

        for message in messages {
            result += "## 👤 Utilisateur\n\(message.fullPrompt ?? message.prompt)\n\n"
            
            if let attachmentNames = message.attachmentNames, !attachmentNames.isEmpty {
                result += "*(Pièces jointes : \(attachmentNames.joined(separator: ", ")))*\n\n"
            }
            if message.usedWebSearch {
                result += "*(Recherche Web : DuckDuckGo)*\n\n"
            }
            if let response = message.response, !response.isEmpty {
                result += "## 🤖 Assistant\n\(response)\n\n---\n\n"
            }
        }

        return result
    }

    // ✅ Format PDF (.pdf)
    static func writePDF(_ text: String, to url: URL) throws {
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 48
        let contentRect = pageRect.insetBy(dx: margin, dy: margin)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.black
        ]
        let attributedText = NSAttributedString(string: text, attributes: attributes)
        let framesetter = CTFramesetterCreateWithAttributedString(attributedText)
        var mediaBox = pageRect
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else {
            throw ExportError.cannotCreatePDF
        }

        var location = 0
        while location < attributedText.length {
            context.beginPDFPage(nil)
            let path = CGPath(rect: contentRect, transform: nil)
            let frame = CTFramesetterCreateFrame(
                framesetter,
                CFRange(location: location, length: 0),
                path,
                nil
            )
            CTFrameDraw(frame, context)
            let visibleRange = CTFrameGetVisibleStringRange(frame)
            guard visibleRange.length > 0 else {
                context.endPDFPage()
                throw ExportError.cannotPaginatePDF
            }
            location += visibleRange.length
            context.endPDFPage()
        }

        context.closePDF()
    }

    enum ExportError: LocalizedError {
        case cannotCreatePDF
        case cannotPaginatePDF

        var errorDescription: String? {
            switch self {
            case .cannotCreatePDF:
                "Impossible de créer le fichier PDF."
            case .cannotPaginatePDF:
                "Impossible de mettre en page la conversation pour le PDF."
            }
        }
    }
}
