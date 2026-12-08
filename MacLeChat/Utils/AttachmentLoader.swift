// Utils/AttachmentLoader.swift

import Foundation
import PDFKit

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
    
    static func load(url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [LoadedAttachment] {
        let name = url.lastPathComponent
        let gotAccess = url.startAccessingSecurityScopedResource()
        defer { if gotAccess { url.stopAccessingSecurityScopedResource() } }
        guard gotAccess else { throw AttachmentError.accessDenied(name) }
        
        // Load directory contents recursively.
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            return try await loadDirectoryContents(url: url, progress: progress)
        }

        return try await loadFile(url: url, progress: progress)
    }

    private static func loadFile(url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [LoadedAttachment] {
        let name = url.lastPathComponent

        // Chargement d'un fichier unique
        let startTime = Date()
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let totalSize = (attrs[.size] as? Int64) ?? 0
        let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
        
        progress(0.0)
        
        // PDF
        if let type, type.conforms(to: .pdf) {
            guard let doc = PDFDocument(url: url) else {
                throw AttachmentError.pdfExtractionFailed(name)
            }
            var fullText = ""
            let pageCount = max(doc.pageCount, 1)
            for i in 0..<doc.pageCount {
                try Task.checkCancellation()
                if let page = doc.page(at: i), let txt = page.string {
                    fullText += txt + "\n\n"
                }
                let ratio = Double(i + 1) / Double(pageCount)
                try await sleepToReach(ratio: ratio, startTime: startTime)
                progress(ratio)
            }
            progress(1.0)
            return [LoadedAttachment(data: Data(), kind: .pdf(text: fullText))]
        }
        
        // Lecture par blocs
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
    
    static func loadDirectoryContents(url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [LoadedAttachment] {
        let fileManager = FileManager.default
        var attachments: [LoadedAttachment] = []
        
        // Récupérer tout le contenu récursivement
        guard let enumerator = fileManager.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else {
            throw AttachmentError.unreadable(url.lastPathComponent)
        }
        
        let allFiles = enumerator.allObjects.compactMap { $0 as? URL }
        let totalFiles = Double(max(allFiles.count, 1))
        
        for (index, fileURL) in allFiles.enumerated() {
            try Task.checkCancellation()
            
            // On ignore les dossiers (on ne traite que les fichiers)
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: fileURL.path, isDirectory: &isDir), !isDir.boolValue else { continue }
            
            // Les types non pris en charge sont ignorés ; les autres erreurs sont remontées.
            if let validationError = AttachmentValidator.validateAccessibleURL(fileURL) {
                if case .unsupportedType = validationError {
                    continue
                }
                throw validationError
            } else {
                // Report progress for the directory as a whole.
                let loaded = try await loadFile(url: fileURL, progress: { _ in })
                attachments.append(contentsOf: loaded)
            }
            
            // Mise à jour de la progression globale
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
