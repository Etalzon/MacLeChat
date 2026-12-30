/// App/StoreLocation.swift

import Foundation

// MARK: - Emplacement de la base SwiftData
enum StoreLocation {
    private static let fileName = "default.store"

    // Base, fichiers associés et images stockées à part
    private static let items = [
        "default.store",
        "default.store-shm",
        "default.store-wal",
        ".default_SUPPORT"
    ]

    // MARK: - Adresse à utiliser
    static func url() -> URL {
        let files = FileManager.default
        let support = URL.applicationSupportDirectory
        let appFolder = support.appending(path: "MacLeChat", directoryHint: .isDirectory)
        let folder = appFolder.appending(path: "Database", directoryHint: .isDirectory)
        let newStore = folder.appending(path: fileName)
        let oldStore = support.appending(path: fileName)

        // Copie déjà faite
        if files.fileExists(atPath: newStore.path(percentEncoded: false)) {
            return newStore
        }

        do {
            try files.createDirectory(at: appFolder, withIntermediateDirectories: true)

            // Première installation : rien à copier
            guard files.fileExists(atPath: oldStore.path(percentEncoded: false)) else {
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                return newStore
            }

            try copyStore(from: support, to: folder)
            return newStore
        } catch {
            // En cas d'échec, on garde l'ancienne base
            print("Copie de la base impossible : \(error.localizedDescription)")
            return oldStore
        }
    }

    // MARK: - Copie de l'ancienne base
    // Passe par un dossier temporaire pour éviter une copie incomplète
    private static func copyStore(from source: URL, to destination: URL) throws {
        let files = FileManager.default
        let temporary = source.appending(path: "MacLeChat/Migration", directoryHint: .isDirectory)

        try? files.removeItem(at: temporary)
        try files.createDirectory(at: temporary, withIntermediateDirectories: true)

        for name in items {
            let item = source.appending(path: name)
            if files.fileExists(atPath: item.path(percentEncoded: false)) {
                try files.copyItem(at: item, to: temporary.appending(path: name))
            }
        }

        // Retire un dossier sans base avant de le remplacer
        try? files.removeItem(at: destination)
        try files.moveItem(at: temporary, to: destination)
    }
}
