import SwiftUI
import AppKit

/// Software update screen: current version, what's new, and a
/// "Check for Updates" button backed by GitHub Releases.
struct UpdatesView: View {

    let whatsNew: [String]

    @State private var isChecking = false
    @State private var statusTitle = ""
    @State private var statusMessage = ""
    @State private var statusIcon = "info.circle.fill"
    @State private var statusColor = Color.secondary
    @State private var availableReleaseURL: URL?
    @State private var availableVersion = ""

    private let checker = UpdateChecker()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {

                // Current version card
                HStack(spacing: 14) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size: 44))
                        .foregroundColor(.blue)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ZIPGuru \(AppVersion.version)")
                            .font(.title2)
                            .bold()
                        Text("Released \(AppVersion.releaseDate)")
                            .font(.callout)
                            .foregroundColor(.secondary)
                        Text("Universal Binary • Intel + Apple Silicon • macOS 11 or newer")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.blue.opacity(0.07))
                )

                // What's new
                VStack(alignment: .leading, spacing: 8) {
                    Text("What's New in \(AppVersion.version)")
                        .font(.headline)
                    ForEach(whatsNew, id: \.self) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text(item)
                                .font(.callout)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                Divider()

                // Check for updates
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        Button(isChecking ? "Checking…" : "Check for Updates") {
                            checkForUpdates()
                        }
                        .controlSize(.large)
                        .disabled(isChecking)

                        if isChecking {
                            ProgressView()
                                .controlSize(.small)
                        }

                        if let url = availableReleaseURL {
                            Button("Download Version \(availableVersion)") {
                                NSWorkspace.shared.open(url)
                            }
                            .controlSize(.large)
                        }
                        Spacer()
                    }

                    if !statusTitle.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: statusIcon)
                                .foregroundColor(statusColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(statusTitle)
                                    .font(.callout)
                                    .bold()
                                if !statusMessage.isEmpty {
                                    Text(statusMessage)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }

                    Text("ZIPGuru checks the official GitHub Releases page. "
                        + "Updates are free — download the new version and "
                        + "replace the app in your Applications folder.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()
            }
            .padding(20)
        }
    }

    private func checkForUpdates() {
        isChecking = true
        statusTitle = ""
        statusMessage = ""
        availableReleaseURL = nil
        availableVersion = ""

        checker.check { result in
            isChecking = false
            switch result {
            case .upToDate(let latest):
                statusIcon = "checkmark.seal.fill"
                statusColor = .green
                statusTitle = "You are up to date"
                statusMessage = "ZIPGuru \(AppVersion.version) is the latest version"
                    + (latest == AppVersion.version ? "." : " (latest release: \(latest)).")
            case .updateAvailable(let version, let url, _):
                statusIcon = "arrow.down.circle.fill"
                statusColor = .blue
                statusTitle = "Version \(version) is available"
                statusMessage = "You have version \(AppVersion.version). "
                    + "Download the new version from the official release page."
                availableVersion = version
                availableReleaseURL = url
            case .noReleaseYet:
                statusIcon = "info.circle.fill"
                statusColor = .secondary
                statusTitle = "You are up to date"
                statusMessage = "No newer release is published yet. "
                    + "You are running ZIPGuru \(AppVersion.version)."
            case .failed(let message):
                statusIcon = "exclamationmark.triangle.fill"
                statusColor = .orange
                statusTitle = "Update check failed"
                statusMessage = message
            }
        }
    }
}
