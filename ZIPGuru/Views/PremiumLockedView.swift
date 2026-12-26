import SwiftUI
import AppKit

/// Locked Premium screen shown in the free build.
/// Marketing description only — the Premium feature itself is not
/// part of this build and unlocks with a Premium purchase.
struct PremiumLockedView: View {

    @AppStorage("premiumBuyerName") private var buyerName = ""
    @AppStorage("premiumBuyerGmail") private var buyerGmail = ""
    @AppStorage("premiumBuyerPhone") private var buyerPhone = ""
    @State private var highlightForm = false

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
        ScrollViewReader { proxy in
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

                // One-tap unlock entry: jumps straight to the
                // buyer details form below. In the free app there
                // is no key field — the Premium app and licence
                // key are sent after payment.
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.45)) {
                            proxy.scrollTo("getPremium", anchor: .top)
                            highlightForm = true
                        }
                        DispatchQueue.main.asyncAfter(
                            deadline: .now() + 2.5
                        ) {
                            withAnimation(.easeOut(duration: 0.4)) {
                                highlightForm = false
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "lock.open.fill")
                            Text("Unlock Premium")
                                .bold()
                        }
                        .font(.title3)
                        .foregroundColor(.white)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.orange)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                    .keyboardShortcut(.defaultAction)

                    Text("Press \"Unlock Premium\" and fill your "
                        + "details below. After payment you will "
                        + "receive the Premium app with a licence key "
                        + "made only for your Gmail and this Mac — "
                        + "paste that key in the Premium app to "
                        + "unlock the Drive Downloader.")
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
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

                // Buyer information form for buying Premium
                VStack(alignment: .leading, spacing: 10) {
                    Text("Get ZIPGuru Premium")
                        .font(.headline)
                    Text("Fill your information below. After payment, "
                        + "press \"Copy My Details\" or \"Send Details "
                        + "by Email\" — you will receive the Premium "
                        + "app with a licence key made only for your "
                        + "Gmail and this Mac. The licence is locked to "
                        + "this Mac and cannot be transferred to "
                        + "another computer.")
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    BuyerInfoFormView(
                        name: $buyerName,
                        gmail: $buyerGmail,
                        phone: $buyerPhone,
                        serial: serial
                    )
                }
                .id("getPremium")
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(
                            highlightForm ? Color.orange : Color.clear,
                            lineWidth: 3
                        )
                )

                Text("ZIP extraction stays free forever. Premium "
                    + "unlocks the Google Drive Downloader and "
                    + "unlimited extraction in the Premium app.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Spacer()
            }
            .padding(20)
        }
        }
    }
}
