import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {

    @StateObject private var vm = MainViewModel()
    @State private var isDropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {

            // Header
            HStack(spacing: 12) {
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 38))
                    .foregroundColor(.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("ZIPGuru")
                        .font(.largeTitle)
                        .bold()
                    Text("Extract ZIP files with ease — "
                        + "Intel + Apple Silicon, macOS 11 or newer")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(AppVersion.displayText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            TabView {
                extractView
                    .tabItem {
                        Image(systemName: "archivebox.fill")
                        Text("Extract ZIP")
                    }

                PremiumLockedView()
                    .tabItem {
                        Image(systemName: "lock.fill")
                        Text("Drive Downloader (Premium)")
                    }

                UpdatesView(whatsNew: [
                    "New Premium section: Google Drive Downloader preview — "
                        + "download whole Drive folders with all subfolders, "
                        + "ultra-fast segmented downloading, live speed meter "
                        + "and auto-resume when the internet cuts",
                    "New Updates screen: see your version, what's new, and "
                        + "check for updates in one click",
                    "Free extraction: up to 5 ZIP files at a time — "
                        + "Premium removes the limit for unlimited extraction"
                ])
                    .tabItem {
                        Image(systemName: "arrow.triangle.2.circlepath")
                        Text("Updates")
                    }
            }
        }
        .frame(minWidth: 760, idealWidth: 820, minHeight: 680, idealHeight: 780)
        .onOpenURL { url in
            // Finder: right-click a ZIP file → Open With → ZIPGuru
            vm.addFiles([url])
        }
    }

    private var extractView: some View {
        VStack(alignment: .leading, spacing: 14) {

            // Step 1
            HStack {
                Button("1. Select ZIP Files") {
                    vm.addFiles(FilePicker.selectZipFiles())
                }
                .controlSize(.large)
                .disabled(vm.isExtracting)

                if !vm.zipFiles.isEmpty {
                    Button("Clear List") { vm.clearList() }
                        .disabled(vm.isExtracting)
                }

                Spacer()

                if !vm.zipFiles.isEmpty {
                    Text("\(vm.zipFiles.count) ZIP • \(vm.completedCount) completed")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Text(AppVersion.isPremiumBuild
                ? "Premium: unlimited extraction"
                : "Free: up to \(AppVersion.freeExtractionLimit) ZIP files at a time"
                    + " • Premium: unlimited")
                .font(.caption)
                .foregroundColor(.secondary)

            // Drop area / list
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(
                        isDropTargeted ? Color.blue : Color.gray.opacity(0.35),
                        style: StrokeStyle(lineWidth: isDropTargeted ? 3 : 1.5, dash: [7, 5])
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(isDropTargeted ? Color.blue.opacity(0.07) : Color.clear)
                    )

                if vm.zipFiles.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "tray.and.arrow.down.fill")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary)
                        Text("Drag and drop ZIP files here")
                            .font(.headline)
                        Text("Drop many ZIP files at once, or drop a whole folder.\nYou can also use the \"1. Select ZIP Files\" button above.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(vm.zipFiles) { file in
                                QueueRowView(
                                    file: file,
                                    onRemove: vm.isExtracting ? nil : { vm.removeFile(id: file.id) }
                                )
                            }
                        }
                        .padding(10)
                    }
                }
            }
            .frame(minHeight: 200, maxHeight: .infinity)
            .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers)
                return true
            }
            .alert(isPresented: $vm.showLimitAlert) {
                Alert(
                    title: Text("Free version limit"),
                    message: Text(vm.limitAlertMessage),
                    dismissButton: .default(Text("OK"))
                )
            }

            // Step 2
            VStack(alignment: .leading, spacing: 6) {
                Text("2. Output Folder — extracted files will be saved here")
                    .font(.headline)
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill")
                        .foregroundColor(.blue)
                    Text(vm.outputFolder.path)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Change…") {
                        if let folder = FolderPicker.selectFolder() {
                            vm.outputFolder = folder
                        }
                    }
                    .disabled(vm.isExtracting)
                    Button("Open Folder") {
                        try? FileManager.default.createDirectory(
                            at: vm.outputFolder,
                            withIntermediateDirectories: true
                        )
                        NSWorkspace.shared.open(vm.outputFolder)
                    }
                }
            }

            SettingsView(
                mergeFiles: $vm.mergeFiles,
                renameDuplicates: $vm.renameDuplicates,
                deleteZipAfterExtract: $vm.deleteZipAfterExtract
            )
            .disabled(vm.isExtracting)

            // Overall progress + status
            if !vm.zipFiles.isEmpty {
                ProgressView(value: vm.overallProgress)
            }
            if !vm.statusMessage.isEmpty {
                Text(vm.statusMessage)
                    .font(.callout)
                    .foregroundColor(.secondary)
            }

            // Step 3
            HStack {
                Button(vm.isExtracting ? "Extracting…" : "3. Extract") {
                    vm.startExtraction()
                }
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(vm.zipFiles.isEmpty || vm.isExtracting)

                if vm.isExtracting {
                    Button("Stop") { vm.cancelExtraction() }
                        .controlSize(.large)
                        .keyboardShortcut(.cancelAction)
                }

                Spacer()

                Text("Pressing Enter also starts extraction")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(20)
    }

    private func handleDrop(_ providers: [NSItemProvider]) {
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url = url else { return }
                DispatchQueue.main.async {
                    vm.addFiles([url])
                }
            }
        }
    }
}
