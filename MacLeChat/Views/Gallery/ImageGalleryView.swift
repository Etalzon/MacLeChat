/// Views/Gallery/ImageGalleryView.swift

import SwiftUI
import SwiftData
import AppKit

struct ImageGalleryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    // Toutes les générations d'images
    @Query(
        filter: #Predicate<Message> { $0.isImageGeneration == true },
        sort: \Message.createdAt,
        order: .reverse
    )
    private var allImageMessages: [Message]
    
    // Seulement celles qui contiennent une image
    private var imageMessages: [Message] {
        allImageMessages.filter { $0.generatedImageData != nil || $0.generatedImageBase64 != nil }
    }
    
    @State private var selectedMessage: Message?
    
    private let columns = [
        GridItem(.adaptive(minimum: 220), spacing: 12)
    ]
    
    var body: some View {
        NavigationStack {
            Group {
                if imageMessages.isEmpty {
                    ContentUnavailableView(
                        "Aucune image générée",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text("Les images générées avec Mirage apparaîtront ici.")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(imageMessages) { message in
                                GalleryCell(message: message)
                                    .onTapGesture {
                                        selectedMessage = message
                                    }
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Galerie d'images")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Text("\(imageMessages.count) image\(imageMessages.count > 1 ? "s" : "")")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
            }
        }
        .frame(minWidth: 800, minHeight: 600)
        .sheet(item: $selectedMessage) { message in
            ImagePreviewSheet(message: message)
        }
    }
}

struct GalleryCell: View {
    let message: Message
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Image au nouveau ou à l'ancien format
            if let data = message.generatedImage,
               let nsImage = NSImage(data: data) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 200)
                    .clipped()
                    .cornerRadius(8)
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 200)
                    .cornerRadius(8)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
            }
            
            Text(message.prompt)
                .font(.caption)
                .lineLimit(2)
                .foregroundStyle(.primary)
            
            HStack {
                Text(message.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(8)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
    }
}

struct ImagePreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let message: Message
    
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Aperçu")
                    .font(.headline)
                Spacer()
                Button("Fermer") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            
            // Image au nouveau ou à l'ancien format
            if let data = message.generatedImage,
               let nsImage = NSImage(data: data) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 600, maxHeight: 600)
                    .cornerRadius(8)
                
                Text(message.prompt)
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                
                HStack(spacing: 12) {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.writeObjects([nsImage])
                    } label: {
                        Label("Copier l'image", systemImage: "doc.on.doc")
                    }
                    
                    Button {
                        saveImage(nsImage)
                    } label: {
                        Label("Enregistrer…", systemImage: "square.and.arrow.down")
                    }
                }
            }
        }
        .padding(20)
        .frame(minWidth: 500, minHeight: 500)
    }
    
    private func saveImage(_ image: NSImage) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "image-generee.png"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}
