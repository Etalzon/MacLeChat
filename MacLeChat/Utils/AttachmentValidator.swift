// Utils/AttachmentValidator.swift

import Foundation
import UniformTypeIdentifiers

enum AttachmentLimits {
    static let maxFileSizeBytes: Int64 = 50 * 1024 * 1024
}

enum AttachmentError: LocalizedError, Identifiable {
    case unreadable(String)
    case tooLarge(String, sizeBytes: Int64)
    case unsupportedType(String)
    case accessDenied(String)
    case pdfExtractionFailed(String)
    
    var id: String {
        switch self {
        case .unreadable(let n): return "unreadable_\(n)"
        case .tooLarge(let n, _): return "tooLarge_\(n)"
        case .unsupportedType(let n): return "unsupported_\(n)"
        case .accessDenied(let n): return "denied_\(n)"
        case .pdfExtractionFailed(let n): return "pdf_\(n)"
        }
    }
    
    var errorDescription: String? {
        switch self {
        case .unreadable(let n): return "« \(n) » est illisible."
        case .tooLarge(let n, let b):
            let mb = Double(b) / (1024 * 1024)
            return "« \(n) » est trop volumineux (\(String(format: "%.1f", mb)) Mo). Maximum : 50 Mo."
        case .unsupportedType(let n): return "« \(n) » n'est pas un type supporté."
        case .accessDenied(let n): return "Accès refusé à « \(n) »."
        case .pdfExtractionFailed(let n): return "Impossible d'extraire le texte de « \(n) »."
        }
    }
}

struct AttachmentValidator {
    static func validate(_ url: URL) -> AttachmentError? {
        let name = url.lastPathComponent
        let gotAccess = url.startAccessingSecurityScopedResource()
        defer { if gotAccess { url.stopAccessingSecurityScopedResource() } }
        
        guard gotAccess else { return .accessDenied(name) }

        return validateAccessibleURL(url)
    }

    static func validateAccessibleURL(_ url: URL) -> AttachmentError? {
        let name = url.lastPathComponent

        // Folder contents are validated when they are loaded.
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            return nil
        }
        
        guard FileManager.default.isReadableFile(atPath: url.path) else { return .unreadable(name) }
        
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            if let size = attrs[.size] as? Int64, size > AttachmentLimits.maxFileSizeBytes {
                return .tooLarge(name, sizeBytes: size)
            }
        } catch { return .unreadable(name) }
        
        guard let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType else {
            return .unsupportedType(name)
        }
        
        let isImage = type.conforms(to: .image)
        let isText = type.conforms(to: .text) || type.conforms(to: .plainText) || type.conforms(to: .sourceCode)
        let isPDF = type.conforms(to: .pdf)
        let isJSON = type.conforms(to: .json)
        
        guard isImage || isText || isPDF || isJSON else {
            return .unsupportedType(name)
        }
        
        return nil
    }
}
