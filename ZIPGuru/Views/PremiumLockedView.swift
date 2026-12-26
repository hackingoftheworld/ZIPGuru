import SwiftUI
import AppKit

/// Locked Premium screen shown in the free build.
/// Marketing description only — the Premium feature itself is not
/// part of this build and unlocks with a Premium purchase.
struct PremiumLockedView: View {

    @State private var showUnlockInfo = false
    @State private var copied = false

    private var serial: String { DeviceSerial.current ?? "Not available" }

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
            + "instead of restarting, so your internet data is never wasted."),
        ("infinity.circle.fill",
         "Unlimited ZIP extraction",
         "The Free version extracts up to 5 ZIP files at a time. Premium "
            + "removes the limit — queue as many ZIP files as you like."),
        ("lock.shield.fill",
         "Licence locked to your Mac",
         "Your Premium licence is locked to your Mac's serial number — "
            + "safe and personal. One licence works on one Mac only and "
            + "cannot be transferred to another computer.")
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

                // Device serial for buying Premium
                VStack(alignment: .leading, spacing: 8) {
                    Text("Buying Premium? Your Mac's serial number")
                        .font(.headline)
                    Text("Premium is locked to one Mac. After payment, send "
                        + "this serial number to the seller and you will "
                        + "receive the Premium app with a licence key made "
                        + "only for this Mac. The licence cannot be "
                        + "transferred to another computer.")
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        Text(serial)
                            .font(.system(.body, design: .monospaced))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color.gray.opacity(0.10))
                            )
                        Button(copied ? "Copied ✓" : "Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(
                                serial, forType: .string
                            )
                            copied = true
                        }
                        .controlSize(.large)
                    }
                }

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
                message: Text("Please contact us to buy Premium. Send your "
                    + "Mac's serial number shown on this screen — you will "
                    + "receive the Premium app with a licence key locked "
                    + "to this Mac only."),
                dismissButton: .default(Text("OK"))
            )
        }
    }
}
