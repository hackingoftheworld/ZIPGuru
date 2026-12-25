import Foundation

struct ZipFile: Identifiable {
    let id = UUID()
    let url: URL
    let zipSize: Int64

    var status: ZipStatus = .waiting
    var progress: Double = 0
    var currentFile: String = ""
    var errorMessage: String?

    init(url: URL) {
        self.url = url
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        self.zipSize = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    var name: String { url.lastPathComponent }

    var progressPercent: Int { Int((progress * 100).rounded()) }

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: zipSize, countStyle: .file)
    }
}
