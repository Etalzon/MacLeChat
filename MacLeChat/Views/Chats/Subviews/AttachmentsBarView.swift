/// Views/Chats/Subviews/AttachmentsBarView.swift

import AppKit
import SwiftUI

// MARK: - Barre des pièces jointes
struct AttachmentsBarView: View {
    @Binding var attachedTexts: [String]
    @Binding var selectedFileURLs: [URL]
    @Binding var fileProgress: [URL: Double]

    var body: some View {
        if !selectedFileURLs.isEmpty || !attachedTexts.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 15) {
                    // Textes collés
                    ForEach(attachedTexts.indices, id: \.self) { index in
                        ZStack(alignment: .topTrailing) {
                            tile(icon: "doc.plaintext", title: "Texte \(index + 1)")
                            removeButton(help: "Retirer ce texte") {
                                attachedTexts.remove(at: index)
                            }
                        }
                    }

                    // Fichiers joints
                    ForEach(selectedFileURLs, id: \.self) { url in
                        ZStack(alignment: .topTrailing) {
                            tile(icon: icon(for: url), title: url.lastPathComponent)
                            progressBar(for: url)
                            removeButton(help: "Retirer ce fichier") {
                                selectedFileURLs.removeAll { $0 == url }
                                fileProgress[url] = nil
                            }
                        }
                    }
                }
                .padding(.top, 10)
                .padding(.horizontal, 5)
            }
        }
    }

    // MARK: - Éléments

    // Vignette d'une pièce jointe
    private func tile(icon: String, title: String) -> some View {
        VStack {
            Image(systemName: icon)
                .font(.title)
                .foregroundStyle(.blue)
                .padding(.bottom, 2)
            Text(title)
                .font(.caption)
                .lineLimit(1)
                .frame(width: 80)
        }
        .padding(8)
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)
    }

    // Progression de lecture d'un fichier
    @ViewBuilder
    private func progressBar(for url: URL) -> some View {
        if let progress = fileProgress[url], progress < 1.0 {
            VStack(spacing: 2) {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                Text("\(Int(progress * 100)) %")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 80)
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    // Croix de suppression
    private func removeButton(help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
                .background(Circle().fill(Color(NSColor.windowBackgroundColor)))
        }
        .buttonStyle(.plain)
        .help(help)
        .offset(x: 5, y: -5)
    }

    // Icône selon le type de fichier
    private func icon(for url: URL) -> String {
        ["png", "jpg", "jpeg"].contains(url.pathExtension.lowercased()) ? "photo" : "doc.text.fill"
    }
}

// MARK: - Prévisualisation
#Preview {
    @Previewable @State var texts = ["Exemple"]
    @Previewable @State var urls = [URL(filePath: "/tmp/photo.png")]
    @Previewable @State var progress: [URL: Double] = [:]

    AttachmentsBarView(attachedTexts: $texts, selectedFileURLs: $urls, fileProgress: $progress)
        .padding()
}
