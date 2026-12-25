import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {

    @StateObject private var vm = MainViewModel()
    @State private var isDropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {

            // Header
            HStack(spacing: 12) {
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 38))
                    .foregroundColor(.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("ZIPGuru")
                        .font(.largeTitle)
                        .bold()
                    Text("ZIP files aaram se extract karo — Intel + Apple Silicon, macOS 11 se latest tak")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }

            // Step 1
            HStack {
                Button("1. ZIP Files Chuno") {
                    vm.addFiles(FilePicker.selectZipFiles())
                }
                .controlSize(.large)
                .disabled(vm.isExtracting)

                if !vm.zipFiles.isEmpty {
                    Button("List Saaf Karo") { vm.clearList() }
                        .disabled(vm.isExtracting)
                }

                Spacer()

                if !vm.zipFiles.isEmpty {
                    Text("\(vm.zipFiles.count) ZIP • \(vm.completedCount) ho gaya")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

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
                        Text("ZIP files yahan drag karke chhodo")
                            .font(.headline)
                        Text("Ek saath bahut saari ZIP, ya pura folder bhi drag kar sakte ho.\nYa upar wala \"1. ZIP Files Chuno\" button dabao.")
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

            // Step 2
            VStack(alignment: .leading, spacing: 6) {
                Text("2. Output Folder — extract ki hui files yahan jayengi")
                    .font(.headline)
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill")
                        .foregroundColor(.blue)
                    Text(vm.outputFolder.path)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Badlo…") {
                        if let folder = FolderPicker.selectFolder() {
                            vm.outputFolder = folder
                        }
                    }
                    .disabled(vm.isExtracting)
                    Button("Folder Kholo") {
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
                Button(vm.isExtracting ? "Extract ho raha hai…" : "3. Extract Karo") {
                    vm.startExtraction()
                }
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(vm.zipFiles.isEmpty || vm.isExtracting)

                if vm.isExtracting {
                    Button("Roko") { vm.cancelExtraction() }
                        .controlSize(.large)
                        .keyboardShortcut(.cancelAction)
                }

                Spacer()

                Text("Enter dabane se bhi extract shuru ho jayega")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(20)
        .frame(minWidth: 720, idealWidth: 780, minHeight: 640, idealHeight: 740)
        .onOpenURL { url in
            // Finder me ZIP par right-click → Open With → ZIPGuru
            vm.addFiles([url])
        }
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
