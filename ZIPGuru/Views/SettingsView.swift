import SwiftUI

struct SettingsView: View {
    @Binding var mergeFiles: Bool
    @Binding var renameDuplicates: Bool
    @Binding var deleteZipAfterExtract: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $mergeFiles) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Merge — extract all ZIP files into one folder")
                    Text("Turn this off to give each ZIP its own folder, named after the ZIP file.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Toggle(isOn: $renameDuplicates) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Rename duplicate files")
                    Text("For example, if photo.jpg already exists, the new file becomes photo (1).jpg. Turn this off to overwrite existing files.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Toggle(isOn: $deleteZipAfterExtract) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Move ZIP to Trash after extraction")
                    Text("Only after a successful extraction. You can restore it from the Trash.")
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
