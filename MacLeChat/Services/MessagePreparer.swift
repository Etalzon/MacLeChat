/// Services/MessagePreparer.swift

import Foundation

// MARK: - Préparation d'un message avant envoi
@MainActor
enum MessagePreparer {

    // Contenu extrait des fichiers joints
    struct Attachments {
        var imagesBase64: [String] = []
        var texts: [String] = []
        var names: [String] = []
        var errors: [AttachmentError] = []
    }

    // Prompt complet destiné au modèle
    struct PromptResult {
        var aiPrompt: String?
        var pastedNames: [String] = []
        var usedWebSearch = false
        var webSearchError: String?
    }

    // MARK: - Lecture des fichiers
    static func loadAttachments(
        _ urls: [URL],
        onProgress: @escaping @MainActor (URL, Double?) -> Void
    ) async -> Attachments {
        var result = Attachments()

        for url in urls {
            do {
                onProgress(url, 0.0)
                let items = try await AttachmentLoader.load(url: url) { value in
                    Task { @MainActor in onProgress(url, value) }
                }

                for item in items {
                    switch item.kind {
                    case .image:
                        result.imagesBase64.append(item.data.base64EncodedString())
                    case .text:
                        if let text = String(data: item.data, encoding: .utf8) {
                            result.names.append(url.lastPathComponent)
                            result.texts.append("Contenu du fichier \(url.lastPathComponent) :\n\n\(text)")
                        }
                    case .pdf(let text):
                        result.names.append(url.lastPathComponent)
                        result.texts.append("Contenu du PDF \(url.lastPathComponent) :\n\n\(text)")
                    }
                }
            } catch {
                result.errors.append((error as? AttachmentError) ?? .unreadable(url.lastPathComponent))
                onProgress(url, nil)
            }
        }
        return result
    }

    // MARK: - Assemblage du prompt
    static func buildPrompt(
        question: String,
        pastedTexts: [String],
        fileTexts: [String],
        webSearchEnabled: Bool
    ) async -> PromptResult {
        var result = PromptResult()
        var blocks: [String] = []

        // Textes collés
        for (index, text) in pastedTexts.enumerated() {
            blocks.append("Texte collé \(index + 1) :\n\n\(text)")
            result.pastedNames.append("Texte collé \(index + 1) (\(text.count) car.)")
        }

        // Fichiers texte et PDF
        blocks += fileTexts

        var context = blocks.joined(separator: "\n\n---\n\n")

        // Recherche web
        if webSearchEnabled && !question.isEmpty {
            do {
                let results = try await DuckDuckGoSearchService.search(query: String(question.prefix(300)))
                if !results.isEmpty {
                    context += "\n\nRésultats de recherche Web :\n"
                    for item in results {
                        context += "- \(item.title) (\(item.url.absoluteString)) : \(item.snippet)\n"
                    }
                    context += "\n\n---\nIMPORTANT : À la fin de ta réponse, liste impérativement les sources que tu as utilisées. Formate chaque source sous forme de lien Markdown cliquable, par exemple : [Titre de la source](URL).\n"
                    result.usedWebSearch = true
                }
            } catch {
                result.webSearchError = error.localizedDescription
            }
        }

        if !context.isEmpty {
            result.aiPrompt = context + "\n\n---\nMa question : \(question)"
        }
        return result
    }
}
