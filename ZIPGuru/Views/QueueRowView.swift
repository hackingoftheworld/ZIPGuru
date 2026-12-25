import SwiftUI

struct QueueRowView: View {
    let file: ZipFile
    var onRemove: (() -> Void)?

    private var statusColor: Color {
        switch file.status {
        case .waiting: return .gray
        case .extracting: return .orange
        case .completed: return .green
        case .failed: return .red
        case .cancelled: return .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "archivebox.fill")
                    .font(.title2)
                    .foregroundColor(.blue)

                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name)
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 8, height: 8)
                        Text(file.status.label)
                            .font(.caption)
                            .foregroundColor(statusColor)
                        Text("• \(file.sizeText)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                Text("\(file.progressPercent)%")
                    .font(.headline)

                if let onRemove = onRemove {
                    Button(action: onRemove) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(.plain)
                }
            }

            ProgressView(value: file.progress)

            if let error = file.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
            } else if !file.currentFile.isEmpty, file.status == .extracting {
                Text(file.currentFile)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(10)
        .background(Color.gray.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
