import Foundation

enum AppSupportPaths {
    static let currentAppName = "Marginalia"
    static let legacyAppName = "DocManager"

    static func appDirectory(create: Bool = true) throws -> URL {
        let baseDirectory = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        let currentDirectory = baseDirectory.appendingPathComponent(currentAppName, isDirectory: true)
        let legacyDirectory = baseDirectory.appendingPathComponent(legacyAppName, isDirectory: true)
        let fileManager = FileManager.default

        if fileManager.fileExists(atPath: currentDirectory.path) {
            if create {
                try? fileManager.createDirectory(at: currentDirectory, withIntermediateDirectories: true)
            }
            return currentDirectory
        }

        if fileManager.fileExists(atPath: legacyDirectory.path) {
            return legacyDirectory
        }

        if create {
            try? fileManager.createDirectory(at: currentDirectory, withIntermediateDirectories: true)
        }
        return currentDirectory
    }

    static func fileURL(
        currentName: String,
        legacyName: String? = nil
    ) throws -> URL {
        let directory = try appDirectory()
        let currentURL = directory.appendingPathComponent(currentName)
        let fileManager = FileManager.default

        if fileManager.fileExists(atPath: currentURL.path) {
            return currentURL
        }

        if let legacyName {
            let legacyURL = directory.appendingPathComponent(legacyName)
            if fileManager.fileExists(atPath: legacyURL.path) {
                return legacyURL
            }
        }

        return currentURL
    }
}
