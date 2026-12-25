import AppKit

enum FolderPicker {

    static func selectFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Select output folder — extracted files will be saved here"
        panel.prompt = "Select Folder"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        return panel.runModal() == .OK ? panel.url : nil
    }
}
