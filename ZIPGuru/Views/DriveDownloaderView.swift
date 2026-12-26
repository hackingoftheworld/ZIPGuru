import SwiftUI
import AppKit

/// Drive Downloader tab: paste a Google Drive folder link and the whole
/// folder — with every subfolder in the same structure — downloads directly
/// as original files. No 2 GB ZIP parts.
struct DriveDownloaderView: View {

    @StateObject private var vm = DriveDownloaderViewModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {

            Text("Download a full Google Drive folder — all subfolders, same structure, "
                + "original files, high speed. No 2 GB ZIP parts.")
                .font(.callout)
                .foregroundColor(.secondary)

            // Step 1: link + scan
            VStack(alignment: .leading, spacing: 6) {
                Text("1. Paste the main folder link")
                    .font(.headline)
                HStack(spacing: 8) {
                    TextField(
                        "https://drive.google.com/drive/folders/…",
                        text: $vm.linkText
                    )
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .disabled(vm.isScanning || vm.isDownloading)

                    Button(vm.isScanning ? "Scanning…" : "Scan Folder") {
                        vm.scanFolder()
                    }
                    .controlSize(.large)
                    .disabled(
                        vm.linkText.trimmingCharacters(in: .whitespaces).isEmpty
                            || vm.isScanning
                            || vm.isDownloading
                    )
                }
                Text("The folder must be shared as \"Anyone with the link\" in Google Drive.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Scan summary
            if !vm.items.isEmpty {
                HStack(spacing: 16) {
                    summaryItem(
                        icon: "folder.fill",
                        text: vm.folderName
                    )
                    summaryItem(
                        icon: "doc.on.doc.fill",
                        text: "\(vm.items.count) files"
                    )
                    summaryItem(
                        icon: "folder.badge.plus",
                        text: "\(vm.folderPaths.count) subfolders"
                    )
                    summaryItem(
                        icon: "internaldrive.fill",
                        text: DriveDownloadSupport.formattedBytes(vm.totalBytes)
                    )
                    Spacer()
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.blue.opacity(0.07))
                )
            }

            // Step 2: destination + speed. The destination row is big and
            // clear: any drive can be chosen, free space is shown for that
            // exact folder, and changing it after scanning re-checks space.
            VStack(alignment: .leading, spacing: 8) {
                Text("2. Save downloads to:")
                    .font(.headline)
                HStack(spacing: 10) {
                    Image(systemName: "externaldrive.fill")
                        .font(.system(size: 22))
                        .foregroundColor(.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(vm.destinationFolder.path)
                            .font(.callout)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let free = vm.freeSpaceBytes {
                            Text("\(DriveDownloadSupport.formattedBytes(free)) free on this drive")
                                .font(.caption)
                                .foregroundColor(vm.hasEnoughSpace ? .secondary : .red)
                        }
                    }
                    Spacer()
                    Button("Choose Folder…") {
                        if let folder = FolderPicker.selectFolder() {
                            // didSet refreshes free space + needed bytes,
                            // even when changed after scanning.
                            vm.destinationFolder = folder
                        }
                    }
                    .controlSize(.large)
                    .disabled(vm.isDownloading)
                }
                Text("Any drive works — Expansion, Seagate Hub, Downloads. "
                    + "Files will be created in: \(vm.downloadRoot.path)"
                    + (vm.folderName.isEmpty ? "" : "/…")
                    + " with all subfolders inside, same as Google Drive.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)

                if let warning = vm.spaceWarning {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.red)
                        Text(warning)
                            .font(.callout)
                            .foregroundColor(.red)
                    }
                }

                HStack(spacing: 8) {
                    Text("Download speed:")
                        .font(.callout)
                    Picker("", selection: $vm.totalConnections) {
                        Text("Normal").tag(4)
                        Text("Fast").tag(8)
                        Text("Ultra Fast").tag(16)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .frame(width: 320)
                    .disabled(vm.isDownloading)
                    Spacer()
                }
                Text("Large files download in parallel segments, FDM style. "
                    + "Ultra Fast uses up to 16 connections — best on fast "
                    + "internet. If Google Drive throttles, ZIPGuru slows "
                    + "down automatically and speeds back up.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.blue.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.blue.opacity(0.25), lineWidth: 1)
            )

            // Live speed meter while downloading (also while waiting for
            // the internet, showing 0 and the auto-resume state).
            if vm.isDownloading {
                SpeedMeterView(vm: vm)
            }

            // File list
            if vm.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "icloud.and.arrow.down.fill")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary)
                    Text("Paste a folder link above and press Scan Folder")
                        .font(.headline)
                    Text("ZIPGuru will list every file in the main folder and all "
                        + "subfolders, with total size, before downloading anything.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 160, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(vm.items) { item in
                            DriveItemRowView(item: item)
                        }
                    }
                    .padding(10)
                }
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Color.gray.opacity(0.35), lineWidth: 1.5)
                )
                .frame(minHeight: vm.isDownloading ? 110 : 160, maxHeight: .infinity)
            }

            // Overall progress
            if !vm.items.isEmpty {
                ProgressView(value: vm.overallProgress)
                HStack(spacing: 14) {
                    Text("\(vm.completedCount) of \(vm.items.count) files complete")
                    if vm.skippedCount > 0 {
                        Text("\(vm.skippedCount) skipped (already downloaded)")
                    }
                    if !vm.failedItems.isEmpty {
                        Text("\(vm.failedItems.count) failed")
                            .foregroundColor(.red)
                    }
                    Spacer()
                    if vm.internetSavedBytes > 0 {
                        Text("Internet saved: "
                            + DriveDownloadSupport.formattedBytes(vm.internetSavedBytes))
                            .foregroundColor(.green)
                    }
                    Text("\(DriveDownloadSupport.formattedBytes(vm.downloadedBytes)) of "
                        + "\(DriveDownloadSupport.formattedBytes(vm.totalBytes))")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }

            if !vm.statusMessage.isEmpty {
                Text(vm.statusMessage)
                    .font(.callout)
                    .foregroundColor(.secondary)
            }

            // Step 3: actions
            HStack(spacing: 10) {
                Button(vm.isDownloading ? "Downloading…" : "3. Download") {
                    vm.startDownload()
                }
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(vm.items.isEmpty || vm.isDownloading || vm.isScanning)

                if vm.isDownloading {
                    Button("Stop") { vm.stopDownload() }
                        .controlSize(.large)
                        .keyboardShortcut(.cancelAction)
                }

                if vm.hasFinishedRun, !vm.failedItems.isEmpty, !vm.isDownloading {
                    Button("Retry Failed (\(vm.failedItems.count))") {
                        vm.retryFailed()
                    }
                    .controlSize(.large)
                }

                Spacer()

                if !vm.folderName.isEmpty {
                    Button("Open Folder") { vm.openDownloadFolder() }
                        .disabled(vm.isDownloading)
                }
            }
        }
        .padding(20)
    }

    private func summaryItem(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .foregroundColor(.blue)
            Text(text)
                .font(.callout)
                .lineLimit(1)
        }
    }
}

/// Live speed meter: big current speed in MB/s and Mbps, an arc gauge
/// that scales to the peak speed seen, plus downloaded/total, ETA,
/// active files, peak speed, and internet saved. While the internet is
/// down it shows 0 and the auto-resume waiting state.
private struct SpeedMeterView: View {
    @ObservedObject var vm: DriveDownloaderViewModel

    private var currentMBPerSecond: Double {
        vm.speedBytesPerSecond / 1_000_000
    }

    private var peakMBPerSecond: Double {
        vm.peakSpeedBytesPerSecond / 1_000_000
    }

    /// Gauge full-scale in MB/s: a round number above the peak so far,
    /// growing as faster speeds are seen.
    private var scaleMBPerSecond: Double {
        let needed = max(currentMBPerSecond, peakMBPerSecond * 1.2, 1)
        let steps: [Double] = [1, 2, 5, 10, 15, 20, 30, 50, 75, 100,
                               150, 200, 300, 500, 750, 1000]
        return steps.first(where: { $0 >= needed }) ?? 1000
    }

    private var gaugeFraction: Double {
        min(1, max(0, currentMBPerSecond / scaleMBPerSecond))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 20) {
                gauge
                speedNumbers
                Spacer()
                stats
            }
            if vm.isWaitingForInternet {
                waitingBanner
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(vm.isWaitingForInternet
                    ? Color.orange.opacity(0.10)
                    : Color.blue.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(
                    vm.isWaitingForInternet
                        ? Color.orange.opacity(0.45)
                        : Color.blue.opacity(0.25),
                    lineWidth: 1
                )
        )
    }

    private var gauge: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: 0.75)
                .stroke(
                    Color.gray.opacity(0.25),
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(135))
            Circle()
                .trim(from: 0, to: 0.75 * gaugeFraction)
                .stroke(
                    LinearGradient(
                        gradient: Gradient(colors: [
                            .green, .yellow, .orange, .red
                        ]),
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(135))
                .animation(.easeOut(duration: 0.35))
            VStack(spacing: 0) {
                Text(DriveDownloadSupport.formattedMBPerSecond(
                    bytesPerSecond: vm.speedBytesPerSecond
                ))
                .font(.system(size: 30, weight: .bold, design: .rounded))
                Text("MB/s")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: 128, height: 128)
    }

    private var speedNumbers: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Internet speed")
                .font(.caption)
                .foregroundColor(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(DriveDownloadSupport.formattedMbps(
                    bytesPerSecond: vm.speedBytesPerSecond
                ))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                Text("Mbps")
                    .font(.headline)
                    .foregroundColor(.secondary)
            }
            Text("Peak: \(DriveDownloadSupport.formattedMBPerSecond(bytesPerSecond: vm.peakSpeedBytesPerSecond)) MB/s")
                .font(.callout)
                .foregroundColor(.secondary)
            Text("\(vm.activeFileCount) file(s) downloading now")
                .font(.callout)
                .foregroundColor(.secondary)
            if vm.waitingForInternetCount > 0 {
                Text("\(vm.waitingForInternetCount) file(s) paused — will resume")
                    .font(.callout)
                    .foregroundColor(.orange)
            }
        }
    }

    private var stats: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text("\(Int(vm.overallProgress * 100))% complete")
                .font(.headline)
            Text("\(DriveDownloadSupport.formattedBytes(vm.downloadedBytes)) of "
                + "\(DriveDownloadSupport.formattedBytes(vm.totalBytes))")
                .font(.callout)
                .foregroundColor(.secondary)
            Text(vm.isWaitingForInternet
                ? "ETA — waiting"
                : "ETA \(DriveDownloadSupport.formattedETA(seconds: vm.etaSeconds))")
                .font(.callout)
                .foregroundColor(.secondary)
            if vm.internetSavedBytes > 0 {
                Text("Internet saved: "
                    + DriveDownloadSupport.formattedBytes(vm.internetSavedBytes))
                    .font(.callout)
                    .foregroundColor(.green)
            }
        }
    }

    private var waitingBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash")
                .foregroundColor(.orange)
            Text("Waiting for internet… progress is saved. Downloading "
                + "will resume automatically from where it stopped"
                + (vm.retryCountdownSeconds > 0
                    ? " (retrying in \(vm.retryCountdownSeconds) sec)."
                    : "."))
                .font(.callout)
                .foregroundColor(.orange)
            Spacer()
        }
    }
}

/// One file row in the download list.
private struct DriveItemRowView: View {
    let item: DriveDownloadItem

    var body: some View {
        HStack(spacing: 10) {
            statusIcon
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(item.relativeDirectory.isEmpty
                    ? "Main folder"
                    : item.relativeDirectory)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if item.status == .failed, let error = item.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }

            Spacer()

            if item.status == .downloading || item.status == .waitingForInternet {
                ProgressView(value: item.progress)
                    .frame(width: 110)
                Text("\(Int(item.progress * 100))%")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(width: 42, alignment: .trailing)
            }

            Text(sizeText)
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 86, alignment: .trailing)

            Text(statusText)
                .font(.caption)
                .foregroundColor(statusColor)
                .frame(width: 128, alignment: .trailing)
        }
        .padding(.vertical, 3)
    }

    private var sizeText: String {
        guard let size = item.sizeBytes else { return "Size unknown" }
        return DriveDownloadSupport.formattedBytes(size)
    }

    private var statusText: String {
        switch item.status {
        case .waiting: return "Waiting"
        case .waitingForInternet: return "Paused — no internet"
        case .downloading: return "Downloading"
        case .done: return "Done"
        case .skipped: return "Skipped"
        case .failed: return "Failed"
        }
    }

    private var statusColor: Color {
        switch item.status {
        case .done, .skipped: return .green
        case .failed: return .red
        case .downloading: return .blue
        case .waitingForInternet: return .orange
        case .waiting: return .secondary
        }
    }

    private var statusIcon: some View {
        Group {
            switch item.status {
            case .waiting:
                Image(systemName: "clock")
                    .foregroundColor(.secondary)
            case .downloading:
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundColor(.blue)
            case .waitingForInternet:
                Image(systemName: "wifi.slash")
                    .foregroundColor(.orange)
            case .done:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
            case .skipped:
                Image(systemName: "checkmark.circle")
                    .foregroundColor(.green)
            case .failed:
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundColor(.red)
            }
        }
    }
}
