import Foundation

/// Status of one file in a Google Drive folder download.
enum DriveItemStatus: Equatable {
    case waiting
    case downloading
    /// Internet cut mid-download: partial data is kept and the file
    /// resumes automatically from the exact byte where it stopped.
    case waitingForInternet
    case done
    case skipped
    case failed
}

/// One file found inside a scanned Google Drive folder.
struct DriveDownloadItem: Identifiable, Equatable {
    let id = UUID()
    /// Google Drive file ID.
    let fileID: String
    /// Final file name on this Mac (sanitized, duplicates renamed).
    var name: String
    /// Folder path relative to the main Drive folder, e.g. "CLIP" or
    /// "Day 1/Camera A". Empty string means the main folder itself.
    var relativeDirectory: String
    /// Remote size in bytes, if it could be determined.
    var sizeBytes: Int64?
    /// Bytes already on disk (downloaded or resumed) for this file.
    var downloadedBytes: Int64 = 0
    var status: DriveItemStatus = .waiting
    var errorMessage: String?

    /// Path shown under the file name, e.g. "CLIP/DSK20261222_0724.MP4".
    var relativePath: String {
        relativeDirectory.isEmpty ? name : relativeDirectory + "/" + name
    }

    var progress: Double {
        if status == .done || status == .skipped { return 1 }
        guard let size = sizeBytes, size > 0 else { return 0 }
        return min(1, Double(downloadedBytes) / Double(size))
    }
}

/// Result of scanning a Google Drive folder and all its subfolders.
struct DriveScanResult {
    /// Name of the main (top) folder, sanitized for macOS.
    var folderName: String
    var items: [DriveDownloadItem]
    /// Every subfolder found, as paths relative to the main folder.
    /// Includes empty folders so the same structure can be recreated.
    var folderPaths: [String]

    var totalBytes: Int64 {
        items.reduce(0) { $0 + ($1.sizeBytes ?? 0) }
    }

    var unknownSizeCount: Int {
        items.filter { $0.sizeBytes == nil }.count
    }
}

/// Helpers shared by the Drive downloader.
enum DriveDownloadSupport {

    /// Make a Drive file/folder name safe to create on macOS.
    static func sanitizedName(_ raw: String) -> String {
        var name = raw
        for character in ["/", ":", "\\"] {
            name = name.replacingOccurrences(of: character, with: "-")
        }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") {
            name.removeFirst()
        }
        if name.isEmpty || name == "." || name == ".." {
            return "Untitled"
        }
        return name
    }

    /// "photo.jpg" + 2 -> "photo (2).jpg"; "README" + 2 -> "README (2)".
    static func duplicateName(_ name: String, number: Int) -> String {
        let url = URL(fileURLWithPath: name)
        let ext = url.pathExtension
        if ext.isEmpty {
            return "\(name) (\(number))"
        }
        let base = url.deletingPathExtension().lastPathComponent
        return "\(base) (\(number)).\(ext)"
    }

    static func formattedBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        return formatter.string(fromByteCount: bytes)
    }

    static func formattedSpeed(bytesPerSecond: Double) -> String {
        if bytesPerSecond <= 0 { return "—" }
        return formattedBytes(Int64(bytesPerSecond)) + "/s"
    }

    /// Decimal megabytes per second for the speed meter, e.g. "12.4".
    /// Decimal (not binary) so it matches the Mbps figure exactly: Mbps = MB/s × 8.
    static func formattedMBPerSecond(bytesPerSecond: Double) -> String {
        let mbPerSecond = max(0, bytesPerSecond) / 1_000_000
        if mbPerSecond >= 100 {
            return String(format: "%.0f", mbPerSecond)
        }
        return String(format: "%.1f", mbPerSecond)
    }

    /// Megabits per second, the number internet plans are sold in, e.g. "99".
    static func formattedMbps(bytesPerSecond: Double) -> String {
        let mbps = max(0, bytesPerSecond) * 8 / 1_000_000
        if mbps >= 100 {
            return String(format: "%.0f", mbps)
        }
        return String(format: "%.1f", mbps)
    }

    static func formattedETA(seconds: Double) -> String {
        if seconds <= 0 || !seconds.isFinite { return "—" }
        let total = Int(seconds.rounded())
        if total < 60 { return "\(total) sec" }
        if total < 3600 { return "\(total / 60) min \(total % 60) sec" }
        return "\(total / 3600) hr \((total % 3600) / 60) min"
    }
}
