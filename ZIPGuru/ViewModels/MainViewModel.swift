import Foundation
import Combine

/// Background extraction ko rokne ke liye thread-safe flag.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func cancel() {
        lock.lock()
        value = true
        lock.unlock()
    }
}

@MainActor
final class MainViewModel: ObservableObject {

    @Published var zipFiles: [ZipFile] = []

    /// Default output: Downloads/ZIPGuru-Output — kuch chunna hi nahi padta.
    @Published var outputFolder: URL = MainViewModel.defaultOutputFolder()

    @Published var mergeFiles = true
    @Published var renameDuplicates = true
    @Published var deleteZipAfterExtract = false

    @Published var isExtracting = false
    @Published var statusMessage = ""

    private var extractionTask: Task<Void, Never>?
    private var cancelFlag = CancelFlag()

    static func defaultOutputFolder() -> URL {
        let downloads = FileManager.default.urls(
            for: .downloadsDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.homeDirectoryForCurrentUser
        return downloads.appendingPathComponent("ZIPGuru-Output")
    }

    var completedCount: Int { zipFiles.filter { $0.status == .completed }.count }
    var failedCount: Int { zipFiles.filter { $0.status == .failed }.count }

    var overallProgress: Double {
        guard !zipFiles.isEmpty else { return 0 }
        return zipFiles.reduce(0) { $0 + $1.progress } / Double(zipFiles.count)
    }

    // MARK: - List

    func addFiles(_ urls: [URL]) {
        let expanded = FilePicker.expand(urls)
        let existing = Set(zipFiles.map { $0.url.standardizedFileURL.path })
        let newFiles = expanded
            .filter { !existing.contains($0.standardizedFileURL.path) }
            .map { ZipFile(url: $0) }

        zipFiles.append(contentsOf: newFiles)

        if newFiles.isEmpty {
            statusMessage = expanded.isEmpty
                ? "Koi ZIP file nahi mili. Sirf .zip files chalengi."
                : "Ye ZIP pehle se list me hai."
        } else {
            statusMessage = "\(zipFiles.count) ZIP taiyaar hai. Ab Extract dabao."
        }
    }

    func removeFile(id: UUID) {
        guard !isExtracting else { return }
        zipFiles.removeAll { $0.id == id }
    }

    func clearList() {
        guard !isExtracting else { return }
        zipFiles.removeAll()
        statusMessage = ""
    }

    // MARK: - Extraction

    func startExtraction() {
        guard !isExtracting, !zipFiles.isEmpty else { return }

        do {
            try FileManager.default.createDirectory(
                at: outputFolder,
                withIntermediateDirectories: true
            )
        } catch {
            statusMessage = "Output folder ban nahi paya: \(error.localizedDescription)"
            return
        }

        isExtracting = true
        cancelFlag = CancelFlag()
        statusMessage = "Extract shuru ho gaya…"

        // Dobara extract karne par purani progress saaf karo
        for index in zipFiles.indices {
            zipFiles[index].status = .waiting
            zipFiles[index].progress = 0
            zipFiles[index].currentFile = ""
            zipFiles[index].errorMessage = nil
        }

        extractionTask = Task { [weak self] in
            await self?.runExtraction()
        }
    }

    func cancelExtraction() {
        cancelFlag.cancel()
        statusMessage = "Rok rahe hain… chal rahi file khatam hote hi ruk jayega."
    }

    private func runExtraction() async {
        let output = outputFolder
        let merge = mergeFiles
        let rename = renameDuplicates
        let deleteAfter = deleteZipAfterExtract
        let flag = cancelFlag

        for file in zipFiles {
            if flag.isCancelled {
                update(id: file.id) { $0.status = .cancelled }
                continue
            }

            update(id: file.id) { $0.status = .extracting }

            // Merge ON: sab ek hi folder me.
            // Merge OFF: har ZIP ka apna folder (ZIP ke naam wala).
            let destination = merge
                ? output
                : output.appendingPathComponent(
                    file.url.deletingPathExtension().lastPathComponent
                  )

            let fileID = file.id
            let onProgress: @Sendable (Double, String) -> Void = { [weak self] progress, current in
                Task { @MainActor in
                    self?.updateProgress(id: fileID, progress: progress, current: current)
                }
            }

            do {
                try await Task.detached(priority: .userInitiated) {
                    try ZipExtractor.extract(
                        zipURL: file.url,
                        destinationURL: destination,
                        renameDuplicates: rename,
                        shouldCancel: { flag.isCancelled },
                        progress: onProgress
                    )
                }.value

                update(id: file.id) {
                    $0.status = .completed
                    $0.progress = 1
                    $0.currentFile = ""
                }

                if deleteAfter {
                    // Seedha delete nahi, Trash me bhejo — galti ho to wapas mil jaye
                    try? FileManager.default.trashItem(at: file.url, resultingItemURL: nil)
                }
            } catch is CancellationError {
                update(id: file.id) {
                    $0.status = .cancelled
                    $0.currentFile = ""
                }
            } catch {
                update(id: file.id) {
                    $0.status = .failed
                    $0.currentFile = ""
                    $0.errorMessage = error.localizedDescription
                }
            }
        }

        isExtracting = false

        if flag.isCancelled {
            statusMessage = "Rok diya. \(completedCount) ZIP ho gaya tha."
        } else if failedCount > 0 {
            statusMessage = "\(completedCount) ZIP ho gaya, \(failedCount) fail. Neeche laal wale me wajah likhi hai."
        } else {
            statusMessage = "Sab ho gaya! \(completedCount) ZIP extract ho gaya. Output folder khol kar dekh lo."
        }
    }

    // MARK: - Helpers

    private func update(id: UUID, _ change: (inout ZipFile) -> Void) {
        guard let index = zipFiles.firstIndex(where: { $0.id == id }) else { return }
        change(&zipFiles[index])
    }

    private func updateProgress(id: UUID, progress: Double, current: String) {
        update(id: id) { file in
            // Har chhoti file par screen refresh na ho, sirf % badle tab
            if abs(progress - file.progress) >= 0.01 || progress >= 1 {
                file.progress = progress
            }
            file.currentFile = current
        }
    }
}
