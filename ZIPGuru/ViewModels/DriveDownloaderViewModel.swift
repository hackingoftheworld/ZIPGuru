import Foundation
import Combine
import AppKit

/// State and actions for the Drive Downloader tab. Paste a folder link,
/// scan, choose where to save, download — the full folder structure is
/// recreated on this Mac at high speed, with resume and skip support.
final class DriveDownloaderViewModel: ObservableObject {

    @Published var linkText = ""
    @Published var isScanning = false
    @Published var isDownloading = false
    @Published var statusMessage = ""
    @Published var folderName = ""
    @Published var items: [DriveDownloadItem] = []
    @Published var folderPaths: [String] = []
    @Published var destinationFolder: URL = DriveDownloaderViewModel.defaultDestination() {
        didSet { refreshSpaceInfo() }
    }
    /// Cached so the view does not stat hundreds of files on every redraw.
    @Published private(set) var neededBytes: Int64 = 0
    @Published private(set) var freeSpaceBytes: Int64?
    /// Total simultaneous connections across all files/segments:
    /// Normal 4, Fast 8, Ultra Fast 16.
    @Published var totalConnections = 8
    @Published var speedBytesPerSecond: Double = 0
    /// Highest speed seen in this run, shown on the speed meter.
    @Published private(set) var peakSpeedBytesPerSecond: Double = 0
    /// True while the internet is down and downloads are paused, waiting
    /// to auto-resume from the exact byte where they stopped.
    @Published private(set) var isWaitingForInternet = false
    /// Seconds until the next automatic retry while waiting (0 = now).
    @Published private(set) var retryCountdownSeconds = 0
    /// Internet saved this run: bytes not downloaded again because files
    /// were already complete (skipped) or resumed from a partial file
    /// instead of restarting from zero.
    @Published private(set) var internetSavedBytes: Int64 = 0
    @Published var hasFinishedRun = false

    private let scanner = DriveFolderScanner()
    private var engine: DriveDownloadEngine?
    private var speedTimer: Timer?
    private var lastSpeedSampleBytes: Int64 = 0
    private var lastSpeedSampleTime = Date()
    private var retryDeadline: Date?

    static func defaultDestination() -> URL {
        FileManager.default.urls(
            for: .downloadsDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.homeDirectoryForCurrentUser
    }

    init() {
        refreshSpaceInfo()
    }

    func refreshSpaceInfo() {
        neededBytes = computeNeededBytes()
        freeSpaceBytes = computeFreeSpaceBytes()
    }

    // MARK: - Summary values

    var totalBytes: Int64 {
        items.reduce(0) { $0 + ($1.sizeBytes ?? 0) }
    }

    var unknownSizeCount: Int {
        items.filter { $0.sizeBytes == nil }.count
    }

    var downloadedBytes: Int64 {
        items.reduce(0) { total, item in
            switch item.status {
            case .done, .skipped:
                return total + (item.sizeBytes ?? item.downloadedBytes)
            case .downloading, .waiting, .waitingForInternet, .failed:
                return total + min(item.downloadedBytes, item.sizeBytes ?? item.downloadedBytes)
            }
        }
    }

    var overallProgress: Double {
        guard totalBytes > 0 else { return items.isEmpty ? 0 : 1 }
        return min(1, Double(downloadedBytes) / Double(totalBytes))
    }

    var doneCount: Int { items.filter { $0.status == .done }.count }
    var skippedCount: Int { items.filter { $0.status == .skipped }.count }
    var failedItems: [DriveDownloadItem] { items.filter { $0.status == .failed } }
    var completedCount: Int { doneCount + skippedCount }
    /// Files downloading right now (shown on the speed meter).
    var activeFileCount: Int { items.filter { $0.status == .downloading }.count }
    /// Files paused by an internet cut, waiting to auto-resume.
    var waitingForInternetCount: Int {
        items.filter { $0.status == .waitingForInternet }.count
    }

    var etaSeconds: Double {
        guard speedBytesPerSecond > 0, totalBytes > downloadedBytes else { return 0 }
        return Double(totalBytes - downloadedBytes) / speedBytesPerSecond
    }

    /// Where the main folder will be created: <destination>/<MainFolderName>.
    var downloadRoot: URL {
        destinationFolder.appendingPathComponent(
            folderName.isEmpty ? "Drive Download" : folderName
        )
    }

    private func computeFreeSpaceBytes() -> Int64? {
        var path = destinationFolder.path
        while !FileManager.default.fileExists(atPath: path), path != "/" {
            path = (path as NSString).deletingLastPathComponent
        }
        let attributes = try? FileManager.default.attributesOfFileSystem(forPath: path)
        return (attributes?[.systemFreeSize] as? NSNumber)?.int64Value
    }

    /// Bytes still needed, giving credit for files already fully present
    /// and for partial ".part" files that will resume.
    private func computeNeededBytes() -> Int64 {
        var needed: Int64 = 0
        for item in items {
            guard let size = item.sizeBytes, size > 0 else { continue }
            let folderURL = item.relativeDirectory.isEmpty
                ? downloadRoot
                : downloadRoot.appendingPathComponent(item.relativeDirectory)
            let finalURL = folderURL.appendingPathComponent(item.name)
            if Self.fileSize(at: finalURL) == size {
                continue
            }
            let partSize = Self.fileSize(
                at: folderURL.appendingPathComponent(item.name + ".part")
            ) ?? 0
            needed += max(0, size - min(partSize, size))
        }
        return needed
    }

    var hasEnoughSpace: Bool {
        guard let free = freeSpaceBytes else { return true }
        return neededBytes <= free
    }

    var spaceWarning: String? {
        guard !items.isEmpty, let free = freeSpaceBytes, !hasEnoughSpace else {
            return nil
        }
        let shortBy = neededBytes - free
        return "Not enough free space in \(destinationFolder.lastPathComponent): "
            + "this download needs \(DriveDownloadSupport.formattedBytes(neededBytes)), "
            + "but only \(DriveDownloadSupport.formattedBytes(free)) is free "
            + "(short by \(DriveDownloadSupport.formattedBytes(shortBy))). "
            + "Choose another drive or free some space first."
    }

    // MARK: - Scan

    func scanFolder() {
        guard !isScanning, !isDownloading else { return }
        guard let folderID = DriveFolderScanner.folderID(from: linkText) else {
            statusMessage = DriveScanError.invalidLink.localizedDescription
            return
        }

        isScanning = true
        hasFinishedRun = false
        items = []
        folderPaths = []
        folderName = ""
        statusMessage = "Scanning folder…"

        scanner.scan(rootFolderID: folderID, progress: { [weak self] message in
            DispatchQueue.main.async {
                self?.statusMessage = message
            }
        }, completion: { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isScanning = false
                switch result {
                case .failure(let error):
                    self.statusMessage = error.localizedDescription
                case .success(let scanResult):
                    self.folderName = scanResult.folderName
                    self.items = scanResult.items
                    self.folderPaths = scanResult.folderPaths
                    self.refreshSpaceInfo()
                    var message = "Found \(scanResult.items.count) file(s) in "
                        + "\(scanResult.folderPaths.count) subfolder(s), "
                        + "total \(DriveDownloadSupport.formattedBytes(scanResult.totalBytes))."
                    if scanResult.unknownSizeCount > 0 {
                        message += " Size could not be checked for "
                            + "\(scanResult.unknownSizeCount) file(s); they will still download."
                    }
                    message += " Choose where to save, then press Download."
                    self.statusMessage = message
                }
            }
        })
    }

    // MARK: - Download

    func startDownload() {
        startDownload(onlyFailed: false)
    }

    func retryFailed() {
        startDownload(onlyFailed: true)
    }

    private func startDownload(onlyFailed: Bool) {
        guard !isDownloading, !isScanning, !items.isEmpty else { return }

        refreshSpaceInfo()
        if let warning = spaceWarning {
            statusMessage = warning
            return
        }

        // Recreate the full folder structure first, including empty folders.
        do {
            try FileManager.default.createDirectory(
                at: downloadRoot,
                withIntermediateDirectories: true
            )
            for path in folderPaths {
                try FileManager.default.createDirectory(
                    at: downloadRoot.appendingPathComponent(path),
                    withIntermediateDirectories: true
                )
            }
        } catch {
            statusMessage = "Could not create folders in \(destinationFolder.path): "
                + error.localizedDescription
            return
        }

        let runItems = onlyFailed ? failedItems : items
        guard !runItems.isEmpty else { return }

        // Reset the files in this run; completed files are re-checked by the
        // engine and skipped instantly if they are already on disk.
        let runIDs = Set(runItems.map { $0.id })
        for index in items.indices where runIDs.contains(items[index].id) {
            if items[index].status == .failed {
                items[index].status = .waiting
                items[index].errorMessage = nil
            }
        }

        let newEngine = DriveDownloadEngine(
            items: runItems,
            destinationRoot: downloadRoot,
            totalConnections: totalConnections
        )
        engine = newEngine
        isDownloading = true
        hasFinishedRun = false
        speedBytesPerSecond = 0
        peakSpeedBytesPerSecond = 0
        isWaitingForInternet = false
        retryCountdownSeconds = 0
        retryDeadline = nil
        internetSavedBytes = 0
        statusMessage = "Downloading \(runItems.count) file(s) at high speed "
            + "(up to \(totalConnections) connections; large files download "
            + "in parallel segments)…"

        newEngine.onItemUpdate = { [weak self] itemID, status, bytes, errorMessage in
            DispatchQueue.main.async {
                self?.updateItem(
                    id: itemID,
                    status: status,
                    bytes: bytes,
                    errorMessage: errorMessage
                )
            }
        }
        newEngine.onFinish = { [weak self] wasStopped in
            DispatchQueue.main.async {
                self?.downloadFinished(wasStopped: wasStopped)
            }
        }
        newEngine.onWaitingForInternet = { [weak self] waiting, retryInSeconds in
            DispatchQueue.main.async {
                self?.waitingForInternetChanged(
                    waiting: waiting,
                    retryInSeconds: retryInSeconds
                )
            }
        }

        startSpeedTimer()
        newEngine.start()
    }

    func stopDownload() {
        // Stop also cancels auto-resume; partial files stay for next time.
        engine?.stop()
        isWaitingForInternet = false
        retryCountdownSeconds = 0
        retryDeadline = nil
        statusMessage = "Stopping… partial files are kept, so Download will resume later."
    }

    /// Internet cut or returned, reported by the engine. While waiting,
    /// progress is saved on disk and downloading resumes by itself.
    private func waitingForInternetChanged(waiting: Bool, retryInSeconds: Int) {
        guard isDownloading else { return }
        isWaitingForInternet = waiting
        if waiting {
            retryDeadline = Date().addingTimeInterval(TimeInterval(retryInSeconds))
            retryCountdownSeconds = retryInSeconds
            statusMessage = "Connection interrupted — waiting for internet. "
                + "Progress is saved; downloading will resume automatically "
                + "from where it stopped."
        } else {
            retryDeadline = nil
            retryCountdownSeconds = 0
            statusMessage = "Connection is back — resuming from where it stopped…"
        }
    }

    func openDownloadFolder() {
        try? FileManager.default.createDirectory(
            at: downloadRoot,
            withIntermediateDirectories: true
        )
        NSWorkspace.shared.open(downloadRoot)
    }

    // MARK: - Internals

    private func updateItem(
        id: UUID,
        status: DriveItemStatus,
        bytes: Int64,
        errorMessage: String?
    ) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].status = status
        if status == .downloading || status == .done || status == .skipped {
            items[index].downloadedBytes = bytes
        } else if bytes > 0 {
            items[index].downloadedBytes = bytes
        }
        items[index].errorMessage = errorMessage
    }

    private func downloadFinished(wasStopped: Bool) {
        isDownloading = false
        isWaitingForInternet = false
        retryCountdownSeconds = 0
        retryDeadline = nil
        if let engine = engine {
            internetSavedBytes = engine.internetSavedThisRun
        }
        refreshSpaceInfo()
        stopSpeedTimer()
        engine = nil

        let savedNote = internetSavedBytes > 0
            ? " Internet saved: "
                + "\(DriveDownloadSupport.formattedBytes(internetSavedBytes)) "
                + "— already-downloaded files were skipped and partial files "
                + "resumed instead of restarting."
            : ""

        if wasStopped {
            statusMessage = "Stopped. \(completedCount) of \(items.count) file(s) complete. "
                + "Press Download again to resume — finished files are skipped."
                + savedNote
            return
        }

        hasFinishedRun = true
        let failedCount = failedItems.count
        if failedCount == 0 {
            statusMessage = "All done! \(completedCount) of \(items.count) file(s) complete"
                + (skippedCount > 0
                    ? " (\(skippedCount) already downloaded, skipped)."
                    : ".")
                + savedNote
                + " Open the folder to see your files."
        } else {
            statusMessage = "\(completedCount) of \(items.count) file(s) complete, "
                + "\(failedCount) failed. The reason is shown in red below — "
                + "press Retry Failed to try those files again."
                + savedNote
        }
    }

    private func startSpeedTimer() {
        lastSpeedSampleBytes = 0
        lastSpeedSampleTime = Date()
        speedTimer?.invalidate()
        // Sample twice a second: fast enough for a live meter, slow
        // enough to stay smooth and cheap.
        speedTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) {
            [weak self] _ in
            guard let self = self, let engine = self.engine else { return }
            let now = Date()
            let written = engine.bytesWrittenThisRun
            let elapsed = now.timeIntervalSince(self.lastSpeedSampleTime)
            if elapsed > 0 {
                let instant = Double(written - self.lastSpeedSampleBytes) / elapsed
                if instant <= 0 || self.isWaitingForInternet {
                    // No data flowing (or internet is down): let the
                    // meter fall to zero quickly instead of hanging.
                    self.speedBytesPerSecond *= 0.45
                    if self.speedBytesPerSecond < 1_024 {
                        self.speedBytesPerSecond = 0
                    }
                } else {
                    // Moving average so the needle does not jitter.
                    self.speedBytesPerSecond = self.speedBytesPerSecond == 0
                        ? instant
                        : (self.speedBytesPerSecond * 0.55) + (instant * 0.45)
                }
                if self.speedBytesPerSecond > self.peakSpeedBytesPerSecond {
                    self.peakSpeedBytesPerSecond = self.speedBytesPerSecond
                }
            }
            self.lastSpeedSampleBytes = written
            self.lastSpeedSampleTime = now
            self.internetSavedBytes = engine.internetSavedThisRun

            if self.isWaitingForInternet, let deadline = self.retryDeadline {
                self.retryCountdownSeconds = max(
                    0,
                    Int(deadline.timeIntervalSince(now).rounded(.up))
                )
            }
        }
    }

    private func stopSpeedTimer() {
        speedTimer?.invalidate()
        speedTimer = nil
        speedBytesPerSecond = 0
    }

    private static func fileSize(at url: URL) -> Int64? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value
    }
}
