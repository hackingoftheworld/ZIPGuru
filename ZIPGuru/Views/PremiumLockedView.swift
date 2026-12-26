import SwiftUI

/// Locked Premium screen shown in the free build.
/// Marketing description only — the Premium feature itself is not
/// part of this build and unlocks with a Premium purchase.
struct PremiumLockedView: View {

    @State private var showUnlockInfo = false

    private let benefits: [(icon: String, title: String, detail: String)] = [
        ("link.circle.fill",
         "Paste one folder link",
         "Paste the main Google Drive folder link and every file in the "
            + "folder and all subfolders downloads automatically, in the "
            + "same folder structure — no 2 GB ZIP parts, nothing to extract."),
        ("bolt.fill",
         "Ultra-fast segmented downloading",
         "Large files download in parallel segments, FDM style, with "
            + "Normal, Fast and Ultra Fast speed modes that use your full "
            + "internet speed."),
        ("gauge",
         "Live speed meter",
         "See your current speed in MB/s and Mbps, peak speed, progress "
            + "percentage and time remaining while you download."),
        ("arrow.triangle.2.circlepath",
         "Auto-resume when internet cuts",
         "If the connection drops, downloading pauses with every byte kept "
            + "and resumes automatically from the exact point where it "
            + "stopped — even after restarting the app."),
        ("folder.fill",
         "Save to any drive",
         "Choose any folder or external drive to save into, with a free-space "
            + "check before the download starts."),
        ("leaf.fill",
         "Internet saved",
         "Files already downloaded are skipped and partial files resume "
            + "instead of restarting, so your internet data is never wasted.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {

                // Header
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color.orange.opacity(0.15))
                            .frame(width: 64, height: 64)
                        Image(systemName: "lock.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.orange)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text("Google Drive Downloader")
                                .font(.title2)
                                .bold()
                            Text("PREMIUM")
                                .font(.caption2)
                                .bold()
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    Capsule().fill(Color.orange)
                                )
                        }
                        Text("Download whole Google Drive folders directly — "
                            + "a ZIPGuru Premium feature.")
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                }

                // Benefits
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(benefits, id: \.title) { benefit in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: benefit.icon)
                                .font(.system(size: 20))
                                .foregroundColor(.blue)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(benefit.title)
                                    .font(.headline)
                                Text(benefit.detail)
                                    .font(.callout)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.gray.opacity(0.06))
                )

                // Unlock
                VStack(alignment: .leading, spacing: 8) {
                    Button("Unlock Premium") {
                        showUnlockInfo = true
                    }
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)

                    Text("ZIP extraction stays free forever. Premium unlocks the "
                        + "Google Drive Downloader.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()
            }
            .padding(20)
        }
        .alert(isPresented: $showUnlockInfo) {
            Alert(
                title: Text("ZIPGuru Premium"),
                message: Text("Premium is coming soon. The Google Drive "
                    + "Downloader will unlock with a Premium purchase — "
                    + "please contact us to buy Premium and get the full version."),
                dismissButton: .default(Text("OK"))
            )
        }
    }
}
