import Foundation

enum DocumentStorageError: LocalizedError {
    case couldNotCreateDocumentsDirectory

    var errorDescription: String? {
        switch self {
        case .couldNotCreateDocumentsDirectory:
            "Could not create the local document storage directory."
        }
    }
}

enum DocumentStorageService {
    static var documentsDirectory: URL {
        get throws {
            let directory = try AppSupportPaths.appDirectory()
                .appendingPathComponent("Documents", isDirectory: true)

            do {
                try FileManager.default.createDirectory(
                    at: directory,
                    withIntermediateDirectories: true
                )
                return directory
            } catch {
                throw DocumentStorageError.couldNotCreateDocumentsDirectory
            }
        }
    }

    static func copyIntoStorage(sourceURL: URL, objectID: UUID) throws -> URL {
        let destinationDirectory = try documentsDirectory.appendingPathComponent(
            objectID.uuidString,
            isDirectory: true
        )

        try FileManager.default.createDirectory(
            at: destinationDirectory,
            withIntermediateDirectories: true
        )

        let destinationURL = destinationDirectory.appendingPathComponent(sourceURL.lastPathComponent)

        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }

        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
        return destinationURL
    }

    static func writeIntoStorage(data: Data, fileName: String, objectID: UUID) throws -> URL {
        let destinationDirectory = try documentsDirectory.appendingPathComponent(
            objectID.uuidString,
            isDirectory: true
        )

        try FileManager.default.createDirectory(
            at: destinationDirectory,
            withIntermediateDirectories: true
        )

        let destinationURL = destinationDirectory.appendingPathComponent(fileName)
        try data.write(to: destinationURL, options: .atomic)
        return destinationURL
    }
}
