import Foundation
import ZIPFoundation

enum ZipExtractorError: LocalizedError {
    case cannotOpen
    case emptyArchive

    var errorDescription: String? {
        switch self {
        case .cannotOpen:
            return "Could not open this ZIP file. It may be corrupted or password-protected."
        case .emptyArchive:
            return "No files were found inside this ZIP archive."
        }
    }
}

/// Core extraction engine. Always runs on a background thread,
/// so the app stays responsive with large archives and progress keeps updating.
enum ZipExtractor {

    static func extract(
        zipURL: URL,
        destinationURL: URL,
        renameDuplicates: Bool,
        shouldCancel: () -> Bool,
        progress: (Double, String) -> Void
    ) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        guard let archive = Archive(url: zipURL, accessMode: .read) else {
            throw ZipExtractorError.cannotOpen
        }

        // Skip macOS metadata files (__MACOSX, .DS_Store, ._*).
        let entries = archive.filter { entry in
            let path = entry.path
            if path.hasPrefix("__MACOSX/") { return false }
            let last = (path as NSString).lastPathComponent
            if last == ".DS_Store" || last.hasPrefix("._") { return false }
            return true
        }

        guard !entries.isEmpty else { throw ZipExtractorError.emptyArchive }

        let destinationPath = destinationURL.standardizedFileURL.path
        let total = entries.count

        for (index, entry) in entries.enumerated() {
            if shouldCancel() { throw CancellationError() }

            defer {
                progress(Double(index + 1) / Double(total), entry.path)
            }

            // Safety: a "../" path inside the ZIP must never write
            // outside the output folder, so such entries are skipped.
            let outputURL = destinationURL
                .appendingPathComponent(entry.path)
                .standardizedFileURL
            guard outputURL.path == destinationPath
                    || outputURL.path.hasPrefix(destinationPath + "/") else {
                continue
            }

            switch entry.type {
            case .directory:
                try fileManager.createDirectory(at: outputURL, withIntermediateDirectories: true)
                continue
            case .symlink:
                // Symlinks are not created, for safety.
                continue
            case .file:
                break
            }

            try fileManager.createDirectory(
                at: outputURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            var finalURL = outputURL
            if fileManager.fileExists(atPath: outputURL.path) {
                if renameDuplicates {
                    finalURL = uniqueURL(for: outputURL, fileManager: fileManager)
                } else {
                    try fileManager.removeItem(at: outputURL)
                }
            }

            _ = try archive.extract(entry, to: finalURL)
        }

        progress(1.0, "")
    }

    /// If "photo.jpg" exists, returns "photo (1).jpg", then "photo (2).jpg", and so on.
    private static func uniqueURL(for url: URL, fileManager: FileManager) -> URL {
        let folder = url.deletingLastPathComponent()
        let ext = url.pathExtension
        let base = ext.isEmpty
            ? url.lastPathComponent
            : String(url.lastPathComponent.dropLast(ext.count + 1))

        var number = 1
        while true {
            let candidateName = ext.isEmpty
                ? "\(base) (\(number))"
                : "\(base) (\(number)).\(ext)"
            let candidate = folder.appendingPathComponent(candidateName)
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
            number += 1
        }
    }
}
