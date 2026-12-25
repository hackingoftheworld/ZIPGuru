import AppKit
import UniformTypeIdentifiers

enum FilePicker {

    /// Lets the user select ZIP files or an entire folder.
    /// If a folder is selected, every ZIP inside it is added to the list.
    static func selectZipFiles() -> [URL] {
        let panel = NSOpenPanel()
        panel.title = "Select ZIP files or a folder"
        panel.prompt = "Add"
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [.zip]

        guard panel.runModal() == .OK else { return [] }
        return expand(panel.urls)
    }

    /// Expands folders into a flat list of the ZIP files inside them.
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
