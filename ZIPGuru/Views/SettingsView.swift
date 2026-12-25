import SwiftUI

struct SettingsView: View {
    @Binding var mergeFiles: Bool
    @Binding var renameDuplicates: Bool
    @Binding var deleteZipAfterExtract: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $mergeFiles) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Merge — sab ZIP ki files ek hi folder me nikalo")
                    Text("Band karoge to har ZIP ka alag folder banega, ZIP ke naam wala.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Toggle(isOn: $renameDuplicates) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Duplicate naam ho to naya naam do")
                    Text("Jaise photo.jpg pehle se hai to photo (1).jpg banegi. Band karoge to purani file par nayi likh jayegi.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Toggle(isOn: $deleteZipAfterExtract) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Extract ke baad ZIP file Trash me bhej do")
                    Text("Sirf safal extract ke baad. Trash se wapas bhi la sakte ho.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
