import AppKit

enum FolderPicker {

    static func selectFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Output folder chuno — extract ki hui files yahan jayengi"
        panel.prompt = "Yahi Folder"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        return panel.runModal() == .OK ? panel.url : nil
    }
}
