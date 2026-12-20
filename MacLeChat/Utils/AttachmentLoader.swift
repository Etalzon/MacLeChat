/// Utils/AttachmentLoader.swift

import Foundation
import PDFKit
import AppKit

struct LoadedAttachment {
    let data: Data
    let kind: Kind
    enum Kind {
        case image
        case text
        case pdf(text: String)
    }
}

enum AttachmentLoader {
    private static let minimumDuration: TimeInterval = 0.3
    
    // Parameter requiresSecurityScope : false pour les fichiers d'un dossier déjà ouvert
    static func load(url: URL, requiresSecurityScope: Bool = true, progress: @escaping @Sendable (Double) -> Void) async throws -> [LoadedAttachment] {
        let name = url.lastPathComponent
        // Accès security-scoped demandé seulement pour l'élément choisi par l'utilisateur
        let gotAccess = requiresSecurityScope && url.startAccessingSecurityScopedResource()
        defer { if gotAccess { url.stopAccessingSecurityScopedResource() } }
        guard gotAccess || !requiresSecurityScope else { throw AttachmentError.accessDenied(name) }
        
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            return try await loadDirectoryContents(url: url, progress: progress)
        }
        
        let startTime = Date()
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let totalSize = (attrs[.size] as? Int64) ?? 0
        let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
        
        progress(0.0)
        
        // MARK: - PDF (avec OCR automatique si page scannée)
        if let type, type.conforms(to: .pdf) {
            guard let doc = PDFDocument(url: url) else {
                throw AttachmentError.pdfExtractionFailed(name)
            }
            var fullText = ""
            let pageCount = max(doc.pageCount, 1)
            
            for i in 0..<doc.pageCount {
                try Task.checkCancellation()
                
                if let page = doc.page(at: i) {
                    var pageText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    
                    // ✅ NOUVEAU : Si le texte est trop court (< 20 caractères), on tente l'OCR
                    if pageText.count < 20 {
                        print("🔍 [OCR] Page \(i + 1) semble scannée, lancement de l'OCR...")
                        
                        // Rendre la page en image haute résolution pour un meilleur OCR
                        let scale: CGFloat = 2.0
                        let pageRect = page.bounds(for: .mediaBox)
                        let targetSize = NSSize(width: pageRect.width * scale, height: pageRect.height * scale)
                        let image = page.thumbnail(of: targetSize, for: .mediaBox)
                        
                        if let tiff = image.tiffRepresentation,
                           let bitmap = NSBitmapImageRep(data: tiff),
                           let cgImage = bitmap.cgImage {
                            do {
                                let ocrText = try await OCRService.recognizeText(in: cgImage)
                                pageText = ocrText
                                print("✅ [OCR] Page \(i + 1) : \(ocrText.count) caractères extraits.")
                            } catch {
                                print("❌ [OCR] Erreur page \(i + 1) : \(error.localizedDescription)")
                            }
                        }
                    }
                    
                    if !pageText.isEmpty {
                        fullText += pageText + "\n\n"
                    }
                }
                
                let ratio = Double(i + 1) / Double(pageCount)
                try await sleepToReach(ratio: ratio, startTime: startTime)
                progress(ratio)
            }
            progress(1.0)
            
            if fullText.isEmpty {
                throw AttachmentError.pdfExtractionFailed(name)
            }
            
            return [LoadedAttachment(data: Data(), kind: .pdf(text: fullText))]
        }
        
        // MARK: - Lecture par blocs (image ou texte)
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            throw AttachmentError.unreadable(name)
        }
        defer { try? handle.close() }
        
        var data = Data()
        data.reserveCapacity(Int(totalSize))
        let blockSize = 64 * 1024
        var read: Int64 = 0
        
        while true {
            try Task.checkCancellation()
            let chunk = try handle.read(upToCount: blockSize) ?? Data()
            if chunk.isEmpty { break }
            data.append(chunk)
            read += Int64(chunk.count)
            
            if totalSize > 0 {
                let ratio = min(Double(read) / Double(totalSize), 1.0)
                try await sleepToReach(ratio: ratio, startTime: startTime)
                progress(ratio)
            }
        }
        progress(1.0)
        
        let isImage = type?.conforms(to: .image) ?? false
        return [LoadedAttachment(data: data, kind: isImage ? .image : .text)]
    }
    
    // MARK: - Chargement récursif d'un dossier
    static func loadDirectoryContents(url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [LoadedAttachment] {
        let fileManager = FileManager.default
        var attachments: [LoadedAttachment] = []
        
        guard let enumerator = fileManager.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else {
            throw AttachmentError.unreadable(url.lastPathComponent)
        }
        
        let allFiles = enumerator.allObjects.compactMap { $0 as? URL }
        let totalFiles = Double(max(allFiles.count, 1))
        
        for (index, fileURL) in allFiles.enumerated() {
            try Task.checkCancellation()
            
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: fileURL.path, isDirectory: &isDir), !isDir.boolValue else { continue }
            
            // Fichier enfant : déjà accessible via le dossier parent
            if AttachmentValidator.validateAccessibleURL(fileURL) == nil {
                if let loaded = try? await load(url: fileURL, requiresSecurityScope: false, progress: { _ in }) {
                    attachments.append(contentsOf: loaded)
                }
            }
            
            let ratio = Double(index + 1) / totalFiles
            progress(ratio)
        }
        
        return attachments
    }
    
    private static func sleepToReach(ratio: Double, startTime: Date) async throws {
        let elapsed = Date().timeIntervalSince(startTime)
        let expected = minimumDuration * ratio
        if expected > elapsed {
            let nanos = UInt64((expected - elapsed) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanos)
        }
    }
}
