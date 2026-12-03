import Foundation

enum AppDataReset {
    static func eraseSettings(in defaults: UserDefaults, domain: String?) {
        if let domain {
            defaults.removePersistentDomain(forName: domain)
            return
        }
        let global = defaults.persistentDomain(forName: UserDefaults.globalDomain) ?? [:]
        for key in defaults.dictionaryRepresentation().keys where global[key] == nil {
            defaults.removeObject(forKey: key)
        }
    }

    static func eraseFolder(_ folder: URL, fileManager: FileManager = .default) throws {
        try eraseFolders([folder], fileManager: fileManager)
    }

    static func eraseFolders(_ folders: [URL], fileManager: FileManager = .default) throws {
        var moved: [(original: URL, aside: URL)] = []
        for folder in folders where fileManager.fileExists(atPath: folder.path) {
            let aside = folder.deletingLastPathComponent()
                .appendingPathComponent(".\(folder.lastPathComponent)-erasing-\(UUID().uuidString)", isDirectory: true)
            do {
                try fileManager.moveItem(at: folder, to: aside)
                moved.append((folder, aside))
            } catch {
                for entry in moved.reversed() { try? fileManager.moveItem(at: entry.aside, to: entry.original) }
                throw error
            }
        }
        for entry in moved { try? fileManager.removeItem(at: entry.aside) }
    }
}
