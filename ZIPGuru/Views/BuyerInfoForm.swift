import SwiftUI
import AppKit

/// Buyer registration details for ZIPGuru Premium.
///
/// The buyer fills name, Gmail and phone; this Mac's serial number is
/// filled automatically. "Copy My Details" / "Send Details by Email"
/// send everything to the seller in one ready message, so the licence
/// key can be made for exactly this person and this Mac.
enum BuyerInfo {

    static let sellerEmail = "maheshaloriya1997@gmail.com"

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Friendly, basic email check: one @, a dot in the domain,
    /// no spaces. Full RFC validation is not needed here.
    static func isValidEmail(_ text: String) -> Bool {
        let email = trimmed(text)
        guard !email.contains(" "), email.count >= 5 else { return false }
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty else { return false }
        let domain = parts[1]
        guard domain.contains("."),
              !domain.hasPrefix("."),
              !domain.hasSuffix("."),
              domain.split(separator: ".").allSatisfy({ !$0.isEmpty })
        else { return false }
        return true
    }

    /// Returns a friendly error message, or nil when the form is ready.
    static func validationError(name: String, gmail: String) -> String? {
        if trimmed(name).isEmpty {
            return "Please enter your full name."
        }
        if trimmed(gmail).isEmpty {
            return "Please enter your Gmail address."
        }
        if !isValidEmail(gmail) {
            return "That Gmail address does not look correct. "
                + "Please check it, for example name@gmail.com."
        }
        return nil
    }

    /// Ready-to-send message with all buyer information.
    static func detailsMessage(name: String, gmail: String,
                               phone: String, serial: String) -> String {
        let phoneText = trimmed(phone).isEmpty
            ? "Not provided" : trimmed(phone)
        return """
        Hello, I want to activate ZIPGuru Premium.

        Name: \(trimmed(name))
        Gmail: \(trimmed(gmail).lowercased())
        Phone / WhatsApp: \(phoneText)
        Mac Serial Number: \(serial)
        App: ZIPGuru Premium v\(AppVersion.version)

        Please send my licence key for this Mac. Thank you!
        """
    }

    static func mailtoURL(name: String, gmail: String,
                          phone: String, serial: String) -> URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = sellerEmail
        components.queryItems = [
            URLQueryItem(name: "subject",
                         value: "ZIPGuru Premium Activation"),
            URLQueryItem(
                name: "body",
                value: detailsMessage(name: name, gmail: gmail,
                                      phone: phone, serial: serial)
            )
        ]
        return components.url
    }
}

/// Registration form: name, Gmail, phone (optional), auto-filled
/// serial number and app version, with copy / email actions.
struct BuyerInfoFormView: View {

    @Binding var name: String
    @Binding var gmail: String
    @Binding var phone: String
    let serial: String

    @State private var formMessage = ""
    @State private var formMessageIsError = false
    @State private var copiedDetails = false
    @State private var copiedSerial = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your information")
                .font(.headline)
            Text("Fill your details once. They stay saved in the app, "
                + "and your licence key will be made for your Gmail "
                + "and this Mac only.")
                .font(.callout)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            formRow(label: "Full Name *") {
                TextField("Your full name", text: $name)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
            }

            formRow(label: "Gmail *") {
                VStack(alignment: .leading, spacing: 4) {
                    TextField("name@gmail.com", text: $gmail)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    if !BuyerInfo.trimmed(gmail).isEmpty
                        && !BuyerInfo.isValidEmail(gmail) {
                        Text("Please enter a correct Gmail address, "
                            + "for example name@gmail.com.")
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
            }

            formRow(label: "Phone / WhatsApp") {
                TextField("Optional", text: $phone)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
            }

            formRow(label: "Mac Serial Number") {
                HStack(spacing: 10) {
                    Text(serial)
                        .font(.system(.body, design: .monospaced))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.gray.opacity(0.10))
                        )
                    Button(copiedSerial ? "Copied ✓" : "Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(
                            serial, forType: .string
                        )
                        copiedSerial = true
                    }
                }
            }

            formRow(label: "App Version") {
                Text("ZIPGuru Premium v\(AppVersion.version) "
                    + "• \(AppVersion.releaseDate)")
                    .font(.callout)
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 10) {
                Button(copiedDetails ? "Copied ✓" : "Copy My Details") {
                    copyDetails()
                }
                .controlSize(.large)

                Button("Send Details by Email") {
                    sendDetailsByEmail()
                }
                .controlSize(.large)
            }

            if !formMessage.isEmpty {
                Text(formMessage)
                    .font(.callout)
                    .foregroundColor(formMessageIsError ? .red : .green)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.gray.opacity(0.06))
        )
    }

    private func formRow<Content: View>(
        label: String, @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.callout)
                .frame(width: 150, alignment: .leading)
                .padding(.top, 4)
            content()
        }
    }

    private func copyDetails() {
        if let error = BuyerInfo.validationError(name: name, gmail: gmail) {
            formMessage = error
            formMessageIsError = true
            copiedDetails = false
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(
            BuyerInfo.detailsMessage(name: name, gmail: gmail,
                                     phone: phone, serial: serial),
            forType: .string
        )
        copiedDetails = true
        formMessage = "Your details are copied. Send them to the seller "
            + "after payment to receive your licence key."
        formMessageIsError = false
    }

    private func sendDetailsByEmail() {
        if let error = BuyerInfo.validationError(name: name, gmail: gmail) {
            formMessage = error
            formMessageIsError = true
            return
        }
        guard let url = BuyerInfo.mailtoURL(name: name, gmail: gmail,
                                            phone: phone, serial: serial),
              NSWorkspace.shared.open(url) else {
            formMessage = "Could not open your email app. Please use "
                + "\"Copy My Details\" and send the message manually to "
                + BuyerInfo.sellerEmail + "."
            formMessageIsError = true
            return
        }
        formMessage = "Your email app is opening with your details "
            + "filled in. Please press Send there."
        formMessageIsError = false
    }
}
