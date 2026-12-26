import Foundation
import Combine

/// Thread-safe flag used to cancel background extraction.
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

    /// Default output: Downloads/ZIPGuru-Output — no setup required.
    @Published var outputFolder: URL = MainViewModel.defaultOutputFolder()

    @Published var mergeFiles = true
    @Published var renameDuplicates = true
    @Published var deleteZipAfterExtract = false

    @Published var isExtracting = false
    @Published var statusMessage = ""

    /// Free-version limit alert (never shown in the Premium build).
    @Published var showLimitAlert = false
    @Published var limitAlertMessage = ""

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

        // Free limit: only a limited number of ZIP files can be queued
        // at one time. Unlimited only when Premium is activated with a
        // licence locked to this Mac. Completed files no longer count,
        // so finishing or clearing a batch frees slots.
        var acceptedFiles = newFiles
        var notAddedCount = 0
        if !AppVersion.premiumUnlocked {
            let activeCount = zipFiles.filter { $0.status != .completed }.count
            let freeSlots = max(0, AppVersion.freeExtractionLimit - activeCount)
            if newFiles.count > freeSlots {
                acceptedFiles = Array(newFiles.prefix(freeSlots))
                notAddedCount = newFiles.count - freeSlots
            }
        }

        zipFiles.append(contentsOf: acceptedFiles)

        if notAddedCount > 0 {
            let message = "Free version: you can extract up to "
                + "\(AppVersion.freeExtractionLimit) ZIP files at a time. "
                + "\(notAddedCount) file(s) were not added. "
                + "Finish or clear the current list to add more, "
                + "or upgrade to Premium for unlimited extraction."
            statusMessage = message
            limitAlertMessage = message
            showLimitAlert = true
        } else if acceptedFiles.isEmpty {
            statusMessage = expanded.isEmpty
                ? "No ZIP files found. Only .zip files are supported."
                : "This ZIP is already in the list."
        } else {
            statusMessage = "\(zipFiles.count) ZIP file(s) ready. Press Extract to begin."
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
            statusMessage = "Could not create the output folder: \(error.localizedDescription)"
            return
        }

        isExtracting = true
        cancelFlag = CancelFlag()
        statusMessage = "Extraction started…"

        // Reset previous progress before a new run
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
        statusMessage = "Stopping… extraction will halt after the current file."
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

            // Merge ON: everything goes into one folder.
            // Merge OFF: each ZIP gets its own folder, named after the ZIP file.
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
                    // Move to Trash instead of deleting, so it can be restored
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
            statusMessage = "Stopped. \(completedCount) ZIP file(s) completed."
        } else if failedCount > 0 {
            statusMessage = "\(completedCount) completed, \(failedCount) failed. The reason is shown in red below."
        } else {
            statusMessage = "All done! \(completedCount) ZIP file(s) extracted. Open the output folder to view them."
        }
    }

    // MARK: - Helpers

    private func update(id: UUID, _ change: (inout ZipFile) -> Void) {
        guard let index = zipFiles.firstIndex(where: { $0.id == id }) else { return }
        change(&zipFiles[index])
    }

    private func updateProgress(id: UUID, progress: Double, current: String) {
        update(id: id) { file in
            // Refresh the UI only when the percentage changes
            if abs(progress - file.progress) >= 0.01 || progress >= 1 {
                file.progress = progress
            }
            file.currentFile = current
        }
    }
}
