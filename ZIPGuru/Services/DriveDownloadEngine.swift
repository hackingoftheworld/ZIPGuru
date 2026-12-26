import Foundation
import Network

/// Downloads scanned Drive files directly as original files — no ZIP parts.
///
/// High speed, FDM style:
/// - A total connection budget (Normal 4 / Fast 8 / Ultra Fast 16) is
///   shared across all files.
/// - Large files (over 50 MB — most wedding clips) are split into up to
///   8 segments downloaded in parallel with HTTP Range requests, each
///   segment writing at its own offset into a preallocated "<name>.part"
///   file. Segment progress is persisted in a "<name>.part.json" sidecar,
///   so an internet cut or app restart resumes every segment from the
///   exact byte it stopped at — never from zero.
/// - Small files download as a single stream, several files at once.
/// - Files already present with the exact size are skipped.
///
/// Auto-resume: if the internet cuts mid-download, affected units are NOT
/// failed. They pause with their data kept, the engine waits (NWPathMonitor
/// plus a retry-with-backoff timer as fallback), and the moment
/// connectivity returns each unit resumes from its exact byte offset.
/// Google Drive throttling (HTTP 403/429) backs off and halves the
/// connection limit instead of failing; the limit then recovers gradually.
/// Only permanent problems (HTTP 404, an HTML reply instead of the file,
/// repeated size mismatch, repeated 403) land in the failed list.
final class DriveDownloadEngine: NSObject, URLSessionDataDelegate {

    /// Called (on a background queue) whenever one file changes.
    var onItemUpdate: ((UUID, DriveItemStatus, Int64, String?) -> Void)?
    /// Called (on a background queue) when every file is finished or stopped.
    var onFinish: ((Bool) -> Void)?
    /// Called (on a background queue) when the engine starts or stops
    /// waiting to auto-resume. The second value is the seconds until the
    /// next automatic retry (0 when resuming now).
    var onWaitingForInternet: ((Bool, Int) -> Void)?

    /// Bytes actually written during this run (for speed calculation).
    var bytesWrittenThisRun: Int64 {
        var result: Int64 = 0
        stateQueue.sync { result = bytesWritten }
        return result
    }

    /// Internet saved this run: bytes that did not need downloading again
    /// because a file was already complete (skipped) or resumed from
    /// partial data instead of restarting from zero. Counted once per
    /// file, so auto-resume after an internet cut does not inflate it.
    var internetSavedThisRun: Int64 {
        var result: Int64 = 0
        stateQueue.sync { result = internetSaved }
        return result
    }

    // MARK: - Configuration

    private let items: [DriveDownloadItem]
    private let destinationRoot: URL
    /// Maximum simultaneous connections across all files and segments.
    private let maxConnections: Int
    private let maxRetries = 2
    /// Files larger than this are segmented (most wedding clips).
    private static let segmentThresholdBytes: Int64 = 50_000_000
    private static let minimumSegmentBytes: Int64 = 16_000_000
    private static let maximumSegmentsPerFile = 8

    /// NSURLError codes that mean "the connection went away", not
    /// "this file can never download". These pause and auto-resume.
    private static let transientErrorCodes: Set<Int> = [
        NSURLErrorNotConnectedToInternet,   // -1009
        NSURLErrorNetworkConnectionLost,    // -1005
        NSURLErrorTimedOut,                 // -1001
        NSURLErrorCannotConnectToHost,      // -1004
        NSURLErrorCannotFindHost,           // -1003
        NSURLErrorDNSLookupFailed,          // -1006
        NSURLErrorInternationalRoamingOff,  // -1018
        NSURLErrorDataNotAllowed,           // -1020
        NSURLErrorCannotLoadFromNetwork     // -2000
    ]

    /// HTTP statuses worth waiting and retrying (server busy / rate limit).
    private static let transientHTTPStatuses: Set<Int> = [408, 429, 500, 502, 503, 504]

    // MARK: - State (stateQueue only, unless noted)

    private var session: URLSession?
    private let stateQueue = DispatchQueue(label: "zipguru.drive.engine")
    private var pendingIndices: [Int] = []
    private var runtimes: [UUID: FileRuntime] = [:]
    private var runtimeOrder: [UUID] = []
    /// Units paused by an internet cut / throttling, waiting to resume.
    private var pausedUnits: [WorkUnit] = []
    private var activeTaskCount = 0
    /// Current connection limit; halved on throttling, recovers gradually.
    private var currentLimit: Int
    private var stopped = false
    private var finished = false
    private var attempts: [UUID: Int] = [:]
    private var contexts: [Int: DownloadContext] = [:] // taskIdentifier -> context
    private var bytesWritten: Int64 = 0
    private var internetSaved: Int64 = 0
    private var savedCountedIDs: Set<UUID> = []
    /// Files where the server ignored Range requests: single-stream only.
    private var segmentationDisabledIDs: Set<UUID> = []

    // Auto-resume state.
    private var pathMonitor: NWPathMonitor?
    private var pathSatisfied = true
    private var isWaiting = false
    private var networkFailureStreak = 0
    private var retryWorkItem: DispatchWorkItem?

    // MARK: - Types

    /// One downloadable unit: a whole small file, or one segment of a
    /// large file. segmentIndex is nil for single-stream downloads.
    private struct WorkUnit {
        let itemID: UUID
        let segmentIndex: Int?
    }

    private struct SegmentState: Codable {
        var start: Int64
        var end: Int64 // exclusive
        var downloaded: Int64
        var complete: Bool
        var length: Int64 { end - start }
    }

    /// Persisted next to the ".part" file as "<name>.part.json" so segment
    /// progress survives internet cuts and app restarts.
    private struct SegmentSidecar: Codable {
        var fileID: String
        var totalSize: Int64
        var segmentSize: Int64
        var segments: [SegmentState]
    }

    /// Runtime state for one open file. Touched only on stateQueue.
    private final class FileRuntime {
        let item: DriveDownloadItem
        let finalURL: URL
        let partURL: URL
        let sidecarURL: URL
        var isSegmented = false
        var segmentSize: Int64 = 0
        var segments: [SegmentState] = []
        var queuedSegments: [Int] = []
        var singleStreamQueued = false
        var singleStreamDownloaded: Int64 = 0
        var activeUnits = 0
        var throttle403Count = 0
        /// Bumped when the file is reset/failed, so late completions from
        /// cancelled sibling segment tasks are ignored for status.
        var generation = 0
        var lastSidecarSave = Date.distantPast

        init(item: DriveDownloadItem, finalURL: URL, partURL: URL, sidecarURL: URL) {
            self.item = item
            self.finalURL = finalURL
            self.partURL = partURL
            self.sidecarURL = sidecarURL
        }

        var downloadedBytes: Int64 {
            if isSegmented {
                return segments.reduce(0) { $0 + min($1.downloaded, $1.length) }
            }
            return singleStreamDownloaded
        }

        var hasQueuedUnit: Bool {
            !queuedSegments.isEmpty || singleStreamQueued
        }
    }

    private enum FailureKind {
        case permanent
        case transient       // internet cut / server busy: pause + auto-resume
        case throttle403     // possible Drive throttling: back off, then decide
        case restartFresh    // stale .part (416): requeue without a retry
        case segmentFallback // server ignored Range: fall back to single stream
    }

    /// Per-task state. Touched on the serial delegate queue, except the
    /// immutable fields set at creation on stateQueue.
    private final class DownloadContext {
        let runtime: FileRuntime
        let segmentIndex: Int?
        let generation: Int
        /// Byte offset this task starts writing at in the .part file.
        var writeOffset: Int64
        /// Bytes already present for this unit before this task started.
        var unitDownloadedBefore: Int64
        /// Bytes this task has written.
        var taskBytes: Int64 = 0
        /// Expected bytes for this task (segment remainder), nil if unknown.
        var expectedTaskBytes: Int64?
        var fileHandle: FileHandle?
        var failureReason: String?
        var failureKind: FailureKind = .permanent
        var lastReportedUnitBytes: Int64 = 0
        var lastReportTime = Date.distantPast

        init(
            runtime: FileRuntime,
            segmentIndex: Int?,
            generation: Int,
            writeOffset: Int64,
            unitDownloadedBefore: Int64,
            expectedTaskBytes: Int64?
        ) {
            self.runtime = runtime
            self.segmentIndex = segmentIndex
            self.generation = generation
            self.writeOffset = writeOffset
            self.unitDownloadedBefore = unitDownloadedBefore
            self.expectedTaskBytes = expectedTaskBytes
        }

        var unitDownloaded: Int64 { unitDownloadedBefore + taskBytes }
    }

    init(items: [DriveDownloadItem], destinationRoot: URL, totalConnections: Int) {
        self.items = items
        self.destinationRoot = destinationRoot
        self.maxConnections = max(1, min(16, totalConnections))
        self.currentLimit = self.maxConnections
        super.init()
    }

    // MARK: - Control

    func start() {
        let config = URLSessionConfiguration.default
        // One shared session with connection reuse; the engine's own
        // budget (currentLimit) decides how many tasks run at once.
        config.httpMaximumConnectionsPerHost = maxConnections
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 7 * 24 * 60 * 60
        let delegateQueue = OperationQueue()
        delegateQueue.maxConcurrentOperationCount = 1
        delegateQueue.name = "zipguru.drive.delegate"
        session = URLSession(configuration: config, delegate: self, delegateQueue: delegateQueue)

        startPathMonitor()

        stateQueue.async {
            self.pendingIndices = Array(self.items.indices)
            self.pumpQueue()
        }
    }

    /// Stops downloading and cancels auto-resume. ".part" files and segment
    /// sidecars stay on disk, so pressing Download again resumes exactly
    /// where everything stopped.
    func stop() {
        stateQueue.async {
            self.stopped = true
            self.pendingIndices.removeAll()
            self.pausedUnits.removeAll()
            self.retryWorkItem?.cancel()
            self.retryWorkItem = nil
            self.pathMonitor?.cancel()
            self.pathMonitor = nil
            for runtime in Array(self.runtimes.values) {
                self.saveSidecar(runtime, force: true)
                runtime.queuedSegments.removeAll()
                runtime.singleStreamQueued = false
                self.onItemUpdate?(
                    runtime.item.id, .waiting, runtime.downloadedBytes, nil
                )
                if runtime.activeUnits == 0 {
                    self.closeRuntime(runtime)
                }
            }
            if self.isWaiting {
                self.isWaiting = false
                self.onWaitingForInternet?(false, 0)
            }
            self.checkFinished()
        }
        session?.getAllTasks { tasks in
            for task in tasks {
                task.cancel()
            }
        }
    }

    // MARK: - Internet monitoring and auto-resume

    private func startPathMonitor() {
        let monitor = NWPathMonitor()
        pathMonitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self = self else { return }
            // Handler runs on stateQueue (see start(queue:) below).
            let satisfied = path.status == .satisfied
            let wasSatisfied = self.pathSatisfied
            self.pathSatisfied = satisfied
            if satisfied, !wasSatisfied, !self.stopped, !self.finished {
                // Internet is back: resume paused units right away, each
                // from the exact byte it stopped at.
                self.resumePausedUnits()
            }
        }
        monitor.start(queue: stateQueue)
    }

    /// A unit hit a temporary network/server problem: pause it (data kept),
    /// show the waiting state, and schedule an automatic retry.
    /// NWPathMonitor usually resumes sooner; the timer is the fallback.
    private func pauseUnit(_ unit: WorkUnit) {
        // Runs on stateQueue.
        if stopped {
            return
        }
        if !pausedUnits.contains(where: {
            $0.itemID == unit.itemID && $0.segmentIndex == unit.segmentIndex
        }) {
            pausedUnits.append(unit)
        }
        if let runtime = runtimes[unit.itemID] {
            saveSidecar(runtime, force: true)
            onItemUpdate?(
                unit.itemID, .waitingForInternet, runtime.downloadedBytes, nil
            )
        }
        // Several units failing in the same internet cut count as one cut:
        // keep the first retry timer instead of pushing it back.
        if !isWaiting {
            networkFailureStreak += 1
            scheduleAutoResume()
        }
    }

    /// Backoff: retry after 5s, then 10s, 20s, capped at 30s, for as long
    /// as the connection stays down. Reset whenever data flows again.
    private func scheduleAutoResume() {
        // Runs on stateQueue.
        guard !stopped, !finished, !pausedUnits.isEmpty else { return }
        let delay = min(30, 5 * (1 << min(max(networkFailureStreak - 1, 0), 3)))
        isWaiting = true
        onWaitingForInternet?(true, delay)

        retryWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.resumePausedUnits()
        }
        retryWorkItem = workItem
        stateQueue.asyncAfter(deadline: .now() + .seconds(delay), execute: workItem)
    }

    private func resumePausedUnits() {
        // Runs on stateQueue.
        guard !stopped, !finished, !pausedUnits.isEmpty else { return }
        retryWorkItem?.cancel()
        retryWorkItem = nil
        for unit in pausedUnits {
            guard let runtime = runtimes[unit.itemID] else { continue }
            if let segmentIndex = unit.segmentIndex {
                if !runtime.queuedSegments.contains(segmentIndex) {
                    runtime.queuedSegments.insert(segmentIndex, at: 0)
                }
            } else {
                runtime.singleStreamQueued = true
            }
            onItemUpdate?(unit.itemID, .waiting, runtime.downloadedBytes, nil)
        }
        pausedUnits.removeAll()
        if isWaiting {
            isWaiting = false
            onWaitingForInternet?(false, 0)
        }
        pumpQueue()
    }

    /// Google Drive is throttling: halve the connection limit (minimum 2).
    /// It recovers by +1 per completed file, up to the chosen maximum.
    private func reduceConcurrencyForThrottling() {
        // Runs on stateQueue.
        currentLimit = max(2, currentLimit / 2)
    }

    private func recoverConcurrency() {
        // Runs on stateQueue.
        if currentLimit < maxConnections {
            currentLimit += 1
        }
    }

    // MARK: - Scheduler

    private func pumpQueue() {
        // Runs on stateQueue.
        while !stopped, activeTaskCount < currentLimit {
            if let unit = nextQueuedUnit() {
                startUnit(unit)
                continue
            }
            // No queued unit in open files: open the next pending file.
            // prepareFile may finish it instantly (skip/done) or queue units.
            guard !pendingIndices.isEmpty else { break }
            let index = pendingIndices.removeFirst()
            prepareFile(items[index])
        }
        checkFinished()
    }

    private func nextQueuedUnit() -> WorkUnit? {
        // Runs on stateQueue. Round-robin across open files so segments
        // of several files share the connection budget.
        var best: FileRuntime?
        for itemID in runtimeOrder {
            guard let runtime = runtimes[itemID], runtime.hasQueuedUnit else {
                continue
            }
            if best == nil || runtime.activeUnits < (best?.activeUnits ?? 0) {
                best = runtime
            }
        }
        guard let runtime = best else { return nil }
        if let segmentIndex = runtime.queuedSegments.first {
            runtime.queuedSegments.removeFirst()
            return WorkUnit(itemID: runtime.item.id, segmentIndex: segmentIndex)
        }
        runtime.singleStreamQueued = false
        return WorkUnit(itemID: runtime.item.id, segmentIndex: nil)
    }

    private func checkFinished() {
        // Runs on stateQueue. Paused units count as unfinished: the run
        // only ends when they complete or the user stops.
        guard !finished else { return }
        if activeTaskCount == 0, pendingIndices.isEmpty,
           runtimes.isEmpty, pausedUnits.isEmpty {
            finished = true
            let wasStopped = stopped
            retryWorkItem?.cancel()
            retryWorkItem = nil
            pathMonitor?.cancel()
            pathMonitor = nil
            if isWaiting {
                isWaiting = false
                onWaitingForInternet?(false, 0)
            }
            session?.finishTasksAndInvalidate()
            onFinish?(wasStopped)
        }
    }

    private func closeRuntime(_ runtime: FileRuntime) {
        // Runs on stateQueue.
        runtimes.removeValue(forKey: runtime.item.id)
        runtimeOrder.removeAll { $0 == runtime.item.id }
        pausedUnits.removeAll { $0.itemID == runtime.item.id }
    }

    // MARK: - File preparation

    /// Opens one file: skip if complete, set up segments for large files,
    /// or queue a single-stream download. Runs on stateQueue.
    private func prepareFile(_ item: DriveDownloadItem) {
        let folderURL = item.relativeDirectory.isEmpty
            ? destinationRoot
            : destinationRoot.appendingPathComponent(item.relativeDirectory)
        let finalURL = folderURL.appendingPathComponent(item.name)
        let partURL = folderURL.appendingPathComponent(item.name + ".part")
        let sidecarURL = folderURL.appendingPathComponent(item.name + ".part.json")
        let fileManager = FileManager.default

        do {
            try fileManager.createDirectory(
                at: folderURL,
                withIntermediateDirectories: true
            )
        } catch {
            retryOrFail(
                item: item,
                reason: "Could not create the folder: \(error.localizedDescription)"
            )
            return
        }

        // Already downloaded earlier with the exact size? Skip it.
        if let size = item.sizeBytes, size > 0,
           Self.fileSize(at: finalURL) == size {
            countInternetSaved(itemID: item.id, bytes: size)
            try? fileManager.removeItem(at: sidecarURL)
            onItemUpdate?(item.id, .skipped, size, nil)
            return
        }

        let runtime = FileRuntime(
            item: item,
            finalURL: finalURL,
            partURL: partURL,
            sidecarURL: sidecarURL
        )

        let shouldSegment = (item.sizeBytes ?? 0) > Self.segmentThresholdBytes
            && !segmentationDisabledIDs.contains(item.id)

        if shouldSegment, let totalSize = item.sizeBytes {
            prepareSegmented(runtime, totalSize: totalSize)
        } else {
            prepareSingleStream(runtime)
        }

        // prepare* may have finished the file already (complete .part).
        if runtime.hasQueuedUnit {
            runtimes[item.id] = runtime
            runtimeOrder.append(item.id)
            onItemUpdate?(item.id, .waiting, runtime.downloadedBytes, nil)
        }
    }

    private func prepareSegmented(_ runtime: FileRuntime, totalSize: Int64) {
        // Runs on stateQueue.
        let item = runtime.item
        let fileManager = FileManager.default
        runtime.isSegmented = true

        // Segment size: at least 16 MB, at most 8 segments per file.
        let segmentSize = max(
            Self.minimumSegmentBytes,
            (totalSize + Int64(Self.maximumSegmentsPerFile) - 1)
                / Int64(Self.maximumSegmentsPerFile)
        )
        runtime.segmentSize = segmentSize

        let partSize = Self.fileSize(at: runtime.partURL)
        let sidecar = loadSidecar(runtime)

        if let sidecar = sidecar, partSize == totalSize,
           sidecar.fileID == item.fileID,
           sidecar.totalSize == totalSize,
           sidecar.segmentSize == segmentSize,
           sidecar.segments.count == Self.segmentCount(
               totalSize: totalSize, segmentSize: segmentSize
           ) {
            // Resume per segment from the persisted state. The .part file
            // was preallocated to full size; holes are tracked here.
            // Clamp defensively in case the sidecar was edited/corrupt.
            runtime.segments = sidecar.segments.map { segment in
                var segment = segment
                segment.downloaded = max(0, min(segment.downloaded, segment.length))
                segment.complete = segment.downloaded >= segment.length
                return segment
            }
        } else {
            // Fresh start, or convert an old single-stream partial file:
            // its bytes are a valid prefix of the file.
            var prefixBytes: Int64 = 0
            if sidecar == nil, let existing = partSize, existing > 0 {
                if existing == totalSize {
                    // Fully downloaded last time but never renamed.
                    countInternetSaved(itemID: item.id, bytes: totalSize)
                    finishPartFile(runtime, size: totalSize)
                    return
                }
                if existing < totalSize {
                    prefixBytes = existing
                }
            }
            runtime.segments = Self.makeSegments(
                totalSize: totalSize,
                segmentSize: segmentSize,
                prefixBytes: prefixBytes
            )
            if prefixBytes > 0 {
                countInternetSaved(itemID: item.id, bytes: prefixBytes)
            }
        }

        // Preallocate the .part file to full size (preserves existing
        // prefix/segment data), then persist segment state.
        if !fileManager.fileExists(atPath: runtime.partURL.path) {
            fileManager.createFile(atPath: runtime.partURL.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: runtime.partURL) {
            handle.truncateFile(atOffset: UInt64(totalSize))
            try? handle.close()
        }
        saveSidecar(runtime, force: true)

        let resumedBytes = runtime.downloadedBytes
        if resumedBytes > 0 {
            countInternetSaved(itemID: item.id, bytes: resumedBytes)
        }

        runtime.queuedSegments = runtime.segments.indices.filter {
            !runtime.segments[$0].complete
        }
        if runtime.queuedSegments.isEmpty {
            // Every segment was already complete: just finalize.
            finalizeSegmentedFile(runtime)
        }
    }

    private func prepareSingleStream(_ runtime: FileRuntime) {
        // Runs on stateQueue.
        let item = runtime.item
        let fileManager = FileManager.default
        runtime.isSegmented = false

        // A leftover sidecar means the .part file was preallocated with
        // holes; it cannot be trusted as a simple prefix. Start fresh.
        if fileManager.fileExists(atPath: runtime.sidecarURL.path) {
            try? fileManager.removeItem(at: runtime.sidecarURL)
            try? fileManager.removeItem(at: runtime.partURL)
        }

        if let partSize = Self.fileSize(at: runtime.partURL), partSize > 0 {
            if let size = item.sizeBytes, partSize == size {
                countInternetSaved(itemID: item.id, bytes: size)
                finishPartFile(runtime, size: size)
                return
            }
            if let size = item.sizeBytes, partSize > size {
                try? fileManager.removeItem(at: runtime.partURL)
            } else {
                runtime.singleStreamDownloaded = partSize
                countInternetSaved(itemID: item.id, bytes: partSize)
            }
        }
        runtime.singleStreamQueued = true
    }

    private static func segmentCount(totalSize: Int64, segmentSize: Int64) -> Int {
        Int((totalSize + segmentSize - 1) / segmentSize)
    }

    private static func makeSegments(
        totalSize: Int64,
        segmentSize: Int64,
        prefixBytes: Int64
    ) -> [SegmentState] {
        var segments: [SegmentState] = []
        var start: Int64 = 0
        while start < totalSize {
            let end = min(start + segmentSize, totalSize)
            let downloaded = max(0, min(prefixBytes, end) - start)
            segments.append(SegmentState(
                start: start,
                end: end,
                downloaded: downloaded,
                complete: downloaded >= end - start
            ))
            start = end
        }
        return segments
    }

    // MARK: - Sidecar persistence

    private func loadSidecar(_ runtime: FileRuntime) -> SegmentSidecar? {
        guard let data = try? Data(contentsOf: runtime.sidecarURL) else {
            return nil
        }
        return try? JSONDecoder().decode(SegmentSidecar.self, from: data)
    }

    private func saveSidecar(_ runtime: FileRuntime, force: Bool) {
        // Runs on stateQueue.
        guard runtime.isSegmented else { return }
        let now = Date()
        if !force, now.timeIntervalSince(runtime.lastSidecarSave) < 2 {
            return
        }
        runtime.lastSidecarSave = now
        let sidecar = SegmentSidecar(
            fileID: runtime.item.fileID,
            totalSize: runtime.item.sizeBytes ?? 0,
            segmentSize: runtime.segmentSize,
            segments: runtime.segments
        )
        if let data = try? JSONEncoder().encode(sidecar) {
            try? data.write(to: runtime.sidecarURL, options: .atomic)
        }
    }

    // MARK: - Starting one unit

    private func startUnit(_ unit: WorkUnit) {
        // Runs on stateQueue.
        guard let runtime = runtimes[unit.itemID],
              let url = DriveFolderScanner.downloadURL(fileID: runtime.item.fileID),
              let session = session else {
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 60

        let context: DownloadContext
        if let segmentIndex = unit.segmentIndex {
            let segment = runtime.segments[segmentIndex]
            let start = segment.start + segment.downloaded
            let end = segment.end - 1
            request.setValue(
                "bytes=\(start)-\(end)",
                forHTTPHeaderField: "Range"
            )
            context = DownloadContext(
                runtime: runtime,
                segmentIndex: segmentIndex,
                generation: runtime.generation,
                writeOffset: start,
                unitDownloadedBefore: segment.downloaded,
                expectedTaskBytes: segment.length - segment.downloaded
            )
        } else {
            let resumeOffset = runtime.singleStreamDownloaded
            if resumeOffset > 0 {
                request.setValue(
                    "bytes=\(resumeOffset)-",
                    forHTTPHeaderField: "Range"
                )
            }
            let expected: Int64? = runtime.item.sizeBytes.map {
                max(0, $0 - resumeOffset)
            }
            context = DownloadContext(
                runtime: runtime,
                segmentIndex: nil,
                generation: runtime.generation,
                writeOffset: resumeOffset,
                unitDownloadedBefore: resumeOffset,
                expectedTaskBytes: expected
            )
        }

        let task = session.dataTask(with: request)
        contexts[task.taskIdentifier] = context
        runtime.activeUnits += 1
        activeTaskCount += 1
        onItemUpdate?(
            runtime.item.id, .downloading, runtime.downloadedBytes, nil
        )
        task.resume()
    }

    // MARK: - Finishing files

    private func finalizeSegmentedFile(_ runtime: FileRuntime) {
        // Runs on stateQueue. All segments complete: verify, drop the
        // sidecar, and give the .part file its final name.
        let totalSize = runtime.item.sizeBytes ?? 0
        let partSize = Self.fileSize(at: runtime.partURL) ?? 0
        guard partSize == totalSize else {
            retryOrFail(
                runtime: runtime,
                reason: "The file did not download completely "
                    + "(\(DriveDownloadSupport.formattedBytes(partSize)) of "
                    + "\(DriveDownloadSupport.formattedBytes(totalSize)))."
            )
            return
        }
        try? FileManager.default.removeItem(at: runtime.sidecarURL)
        finishPartFile(runtime, size: totalSize)
    }

    private func finishPartFile(_ runtime: FileRuntime, size: Int64) {
        // Runs on stateQueue (or prepare, also stateQueue).
        let fileManager = FileManager.default
        do {
            if fileManager.fileExists(atPath: runtime.finalURL.path) {
                try fileManager.removeItem(at: runtime.finalURL)
            }
            try fileManager.moveItem(at: runtime.partURL, to: runtime.finalURL)
            onItemUpdate?(runtime.item.id, .done, size, nil)
            recoverConcurrency()
            closeRuntime(runtime)
        } catch {
            retryOrFail(
                runtime: runtime,
                reason: "Could not save the file: \(error.localizedDescription)"
            )
        }
    }

    /// Permanent failure path: retry the whole file a couple of times
    /// (segment/partial progress is kept), then mark it failed.
    private func retryOrFail(item: DriveDownloadItem, reason: String) {
        // Runs on stateQueue. Used before a runtime exists.
        let attempt = (attempts[item.id] ?? 0) + 1
        attempts[item.id] = attempt
        if !stopped, attempt <= maxRetries,
           let index = items.firstIndex(where: { $0.id == item.id }) {
            onItemUpdate?(item.id, .waiting, 0, nil)
            pendingIndices.append(index)
        } else if stopped {
            onItemUpdate?(item.id, .waiting, 0, nil)
        } else {
            onItemUpdate?(item.id, .failed, 0, reason)
        }
    }

    private func retryOrFail(runtime: FileRuntime, reason: String) {
        // Runs on stateQueue.
        saveSidecar(runtime, force: true)
        runtime.generation += 1
        runtime.queuedSegments.removeAll()
        runtime.singleStreamQueued = false
        cancelTasks(for: runtime)
        let item = runtime.item
        let downloaded = runtime.downloadedBytes
        closeRuntime(runtime)

        let attempt = (attempts[item.id] ?? 0) + 1
        attempts[item.id] = attempt
        if !stopped, attempt <= maxRetries,
           let index = items.firstIndex(where: { $0.id == item.id }) {
            onItemUpdate?(item.id, .waiting, downloaded, nil)
            pendingIndices.append(index)
        } else if stopped {
            onItemUpdate?(item.id, .waiting, downloaded, nil)
        } else {
            onItemUpdate?(item.id, .failed, downloaded, reason)
        }
    }

    private func cancelTasks(for runtime: FileRuntime) {
        // Runs on stateQueue.
        let taskIDs = contexts
            .filter { $0.value.runtime === runtime }
            .map { $0.key }
        guard !taskIDs.isEmpty else { return }
        session?.getAllTasks { tasks in
            for task in tasks where taskIDs.contains(task.taskIdentifier) {
                task.cancel()
            }
        }
    }

    private func countInternetSaved(itemID: UUID, bytes: Int64) {
        // Runs on stateQueue.
        guard bytes > 0, !savedCountedIDs.contains(itemID) else { return }
        savedCountedIDs.insert(itemID)
        internetSaved += bytes
    }

    private static func fileSize(at url: URL) -> Int64? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value
    }

    // MARK: - URLSessionDataDelegate

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let context = context(for: dataTask) else {
            completionHandler(.cancel)
            return
        }
        let runtime = context.runtime

        guard let http = response as? HTTPURLResponse else {
            context.failureReason = "Google Drive sent an unexpected reply."
            completionHandler(.cancel)
            return
        }

        // Throttling / server-busy first: these replies are often HTML,
        // but they are temporary — back off, do not fail the file.
        if http.statusCode == 403 {
            context.failureReason = "Google Drive is limiting downloads (error 403)."
            context.failureKind = .throttle403
            completionHandler(.cancel)
            return
        }
        if Self.transientHTTPStatuses.contains(http.statusCode) {
            context.failureReason = "Google Drive is busy (error \(http.statusCode))."
            context.failureKind = .transient
            completionHandler(.cancel)
            return
        }

        if http.statusCode == 416, context.unitDownloadedBefore > 0 {
            // Range not satisfiable: saved progress is stale. For a
            // segment, restart just that segment; for single stream,
            // restart the file. Handled in didCompleteWithError.
            context.failureReason = "Restarting from the beginning."
            context.failureKind = .restartFresh
            completionHandler(.cancel)
            return
        }

        guard http.statusCode == 200 || http.statusCode == 206 else {
            context.failureReason = "Google Drive replied with error \(http.statusCode). "
                + "Check that the folder is still shared as \"Anyone with the link\"."
            context.failureKind = .permanent
            completionHandler(.cancel)
            return
        }

        let contentType = (http.value(forHTTPHeaderField: "Content-Type") ?? "")
            .lowercased()
        if contentType.contains("text/html") {
            context.failureReason = "Google Drive did not give the file. "
                + "The folder sharing may have changed, or this is a Google Docs file, "
                + "which cannot be downloaded this way."
            context.failureKind = .permanent
            completionHandler(.cancel)
            return
        }

        if context.segmentIndex != nil {
            // Segmented download needs a partial-content reply starting
            // exactly at the requested offset.
            if http.statusCode == 200 {
                context.failureReason = "Server ignored the segment request."
                context.failureKind = .segmentFallback
                completionHandler(.cancel)
                return
            }
            if let contentRange = http.value(forHTTPHeaderField: "Content-Range"),
               let rangeStart = Self.parseContentRangeStart(contentRange),
               rangeStart != context.writeOffset {
                context.failureReason = "Google Drive sent the wrong part of the file."
                context.failureKind = .transient
                completionHandler(.cancel)
                return
            }
        } else if http.statusCode == 200, context.unitDownloadedBefore > 0 {
            // Asked to resume but the server sends the whole file:
            // throw away partial data and write from the start.
            context.writeOffset = 0
            context.unitDownloadedBefore = 0
            stateQueue.async {
                runtime.singleStreamDownloaded = 0
            }
        }

        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: runtime.partURL.path) {
            fileManager.createFile(atPath: runtime.partURL.path, contents: nil)
        }
        guard let handle = try? FileHandle(forWritingTo: runtime.partURL) else {
            context.failureReason = "Could not write to the destination folder. "
                + "Check free space and folder permission."
            context.failureKind = .permanent
            completionHandler(.cancel)
            return
        }
        if context.segmentIndex != nil {
            // Write this segment at its own offset in the preallocated file.
            handle.seek(toOffset: UInt64(context.writeOffset))
        } else if context.writeOffset > 0 {
            handle.seekToEndOfFile()
        } else {
            handle.truncateFile(atOffset: 0)
        }
        context.fileHandle = handle
        completionHandler(.allow)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive data: Data
    ) {
        guard let context = context(for: dataTask),
              let handle = context.fileHandle else {
            return
        }
        var chunk = data
        if let expected = context.expectedTaskBytes {
            let remaining = expected - context.taskBytes
            if remaining <= 0 {
                return
            }
            if Int64(chunk.count) > remaining {
                chunk = chunk.prefix(Int(remaining))
            }
        }
        handle.write(chunk)
        context.taskBytes += Int64(chunk.count)

        let written = Int64(chunk.count)
        let unitDownloaded = context.unitDownloaded
        let runtime = context.runtime
        let segmentIndex = context.segmentIndex
        stateQueue.async {
            self.bytesWritten += written
            if self.networkFailureStreak > 0 {
                self.networkFailureStreak = 0
            }
            // Keep runtime progress current for the meter and sidecar.
            if let segmentIndex = segmentIndex,
               runtime.segments.indices.contains(segmentIndex) {
                runtime.segments[segmentIndex].downloaded = unitDownloaded
            } else if segmentIndex == nil {
                runtime.singleStreamDownloaded = unitDownloaded
            }
        }

        // Report progress at most about 4 times per second per task.
        let now = Date()
        if context.taskBytes - context.lastReportedUnitBytes >= 262_144,
           now.timeIntervalSince(context.lastReportTime) >= 0.25 {
            context.lastReportedUnitBytes = context.taskBytes
            context.lastReportTime = now
            stateQueue.async {
                self.onItemUpdate?(
                    runtime.item.id, .downloading, runtime.downloadedBytes, nil
                )
                self.saveSidecar(runtime, force: false)
            }
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let context = context(for: task) else { return }
        try? context.fileHandle?.close()
        context.fileHandle = nil

        let runtime = context.runtime
        let unit = WorkUnit(
            itemID: runtime.item.id,
            segmentIndex: context.segmentIndex
        )
        let unitDownloaded = context.unitDownloaded
        let taskBytes = context.taskBytes
        let expectedTaskBytes = context.expectedTaskBytes
        let failureReason = context.failureReason
        let failureKind = context.failureKind
        let generation = context.generation
        let nsError = error as NSError?

        stateQueue.async {
            self.contexts.removeValue(forKey: task.taskIdentifier)
            self.activeTaskCount -= 1
            runtime.activeUnits -= 1

            // Record final progress for this unit before any decision,
            // so sidecar/resume always has the exact byte count.
            if let segmentIndex = unit.segmentIndex,
               runtime.segments.indices.contains(segmentIndex) {
                runtime.segments[segmentIndex].downloaded = unitDownloaded
                if unitDownloaded >= runtime.segments[segmentIndex].length {
                    runtime.segments[segmentIndex].complete = true
                }
            } else if unit.segmentIndex == nil {
                runtime.singleStreamDownloaded = unitDownloaded
            }
            self.saveSidecar(runtime, force: true)

            // Stale completion from a cancelled sibling task, or the
            // runtime was already closed (done/failed/stopped).
            let runtimeStillOpen = self.runtimes[runtime.item.id] === runtime
            if !runtimeStillOpen || generation != runtime.generation {
                self.pumpQueue()
                return
            }

            if self.stopped {
                self.onItemUpdate?(
                    runtime.item.id, .waiting, runtime.downloadedBytes, nil
                )
                if runtime.activeUnits == 0 {
                    self.closeRuntime(runtime)
                }
                self.pumpQueue()
                return
            }

            if let failureReason = failureReason {
                switch failureKind {
                case .transient:
                    self.reduceConcurrencyForThrottling()
                    self.pauseUnit(unit)
                case .throttle403:
                    self.reduceConcurrencyForThrottling()
                    runtime.throttle403Count += 1
                    if runtime.throttle403Count <= 2 {
                        // Likely Drive throttling: wait and auto-resume
                        // at lower concurrency instead of failing.
                        self.pauseUnit(unit)
                    } else {
                        self.retryOrFail(
                            runtime: runtime,
                            reason: "Google Drive replied with error 403. "
                                + "Check that the folder is still shared as "
                                + "\"Anyone with the link\"."
                        )
                    }
                case .restartFresh:
                    self.restartUnitFresh(runtime: runtime, unit: unit)
                case .segmentFallback:
                    self.fallBackToSingleStream(runtime: runtime)
                case .permanent:
                    self.retryOrFail(runtime: runtime, reason: failureReason)
                }
                self.pumpQueue()
                return
            }

            if let nsError = nsError {
                if nsError.code == NSURLErrorCancelled {
                    // Cancelled by Stop or a sibling failure; the runtime
                    // state above already decides what happens next.
                    self.onItemUpdate?(
                        runtime.item.id, .waiting, runtime.downloadedBytes, nil
                    )
                } else if Self.transientErrorCodes.contains(nsError.code) {
                    // Internet cut: pause, keep every byte, auto-resume
                    // from the exact offset when connectivity returns.
                    self.pauseUnit(unit)
                } else {
                    self.retryOrFail(
                        runtime: runtime,
                        reason: "Download failed: \(nsError.localizedDescription)"
                    )
                }
                self.pumpQueue()
                return
            }

            // Task finished without an error. Verify it actually brought
            // the expected bytes; a short read resumes like a cut.
            runtime.throttle403Count = 0
            if let expected = expectedTaskBytes, taskBytes < expected {
                self.pauseUnit(unit)
                self.pumpQueue()
                return
            }

            if runtime.isSegmented {
                if runtime.segments.allSatisfy({ $0.complete }) {
                    self.finalizeSegmentedFile(runtime)
                } else {
                    self.onItemUpdate?(
                        runtime.item.id, .downloading, runtime.downloadedBytes, nil
                    )
                }
            } else {
                let partSize = Self.fileSize(at: runtime.partURL) ?? 0
                if let expectedSize = runtime.item.sizeBytes, expectedSize > 0,
                   partSize != expectedSize {
                    if partSize > expectedSize {
                        try? FileManager.default.removeItem(at: runtime.partURL)
                        runtime.singleStreamDownloaded = 0
                    }
                    self.retryOrFail(
                        runtime: runtime,
                        reason: "The file did not download completely "
                            + "(\(DriveDownloadSupport.formattedBytes(partSize)) of "
                            + "\(DriveDownloadSupport.formattedBytes(expectedSize)))."
                    )
                } else {
                    self.finishPartFile(runtime, size: partSize)
                }
            }
            self.pumpQueue()
        }
    }

    /// 416 handling: reset just this unit's progress and queue it again
    /// without using a retry.
    private func restartUnitFresh(runtime: FileRuntime, unit: WorkUnit) {
        // Runs on stateQueue.
        if let segmentIndex = unit.segmentIndex,
           runtime.segments.indices.contains(segmentIndex) {
            runtime.segments[segmentIndex].downloaded = 0
            runtime.segments[segmentIndex].complete = false
            saveSidecar(runtime, force: true)
            if !runtime.queuedSegments.contains(segmentIndex) {
                runtime.queuedSegments.append(segmentIndex)
            }
        } else {
            try? FileManager.default.removeItem(at: runtime.partURL)
            runtime.singleStreamDownloaded = 0
            runtime.singleStreamQueued = true
        }
        onItemUpdate?(runtime.item.id, .waiting, runtime.downloadedBytes, nil)
    }

    /// The server ignored a segment Range request: abandon segmentation
    /// for this file and download it as one stream instead.
    private func fallBackToSingleStream(runtime: FileRuntime) {
        // Runs on stateQueue.
        segmentationDisabledIDs.insert(runtime.item.id)
        runtime.generation += 1
        runtime.queuedSegments.removeAll()
        cancelTasks(for: runtime)
        try? FileManager.default.removeItem(at: runtime.sidecarURL)
        try? FileManager.default.removeItem(at: runtime.partURL)
        runtime.isSegmented = false
        runtime.segments = []
        runtime.singleStreamDownloaded = 0
        runtime.singleStreamQueued = true
        onItemUpdate?(runtime.item.id, .waiting, 0, nil)
    }

    private func context(for task: URLSessionTask) -> DownloadContext? {
        var result: DownloadContext?
        stateQueue.sync {
            result = contexts[task.taskIdentifier]
        }
        return result
    }

    /// "bytes 12345-67890/99999" -> 12345
    private static func parseContentRangeStart(_ value: String) -> Int64? {
        // Format: bytes <start>-<end>/<total>
        let parts = value
            .replacingOccurrences(of: "bytes", with: "")
            .trimmingCharacters(in: .whitespaces)
            .split(separator: "-")
        guard let first = parts.first else { return nil }
        return Int64(first.trimmingCharacters(in: .whitespaces))
    }
}
