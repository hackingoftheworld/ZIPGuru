import AppKit
import UniformTypeIdentifiers

enum FilePicker {

    /// ZIP files ya pura folder chun sakte ho.
    /// Folder chuna to uske andar ki saari ZIP files list me aa jayengi.
    static func selectZipFiles() -> [URL] {
        let panel = NSOpenPanel()
        panel.title = "ZIP files ya folder chuno"
        panel.prompt = "Add Karo"
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [.zip]

        guard panel.runModal() == .OK else { return [] }
        return expand(panel.urls)
    }

    /// Folder ke andar ki ZIP files nikaal kar flat list banao.
    static func expand(_ urls: [URL]) -> [URL] {
        var result: [URL] = []
        let fileManager = FileManager.default

        for url in urls {
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
                continue
            }

            if isDirectory.boolValue {
                let children = (try? fileManager.contentsOfDirectory(
                    at: url,
                    includingPropertiesForKeys: nil
                )) ?? []
                result.append(contentsOf: children.filter {
                    $0.pathExtension.lowercased() == "zip"
                })
            } else if url.pathExtension.lowercased() == "zip" {
                result.append(url)
            }
        }
        return result
    }
}
