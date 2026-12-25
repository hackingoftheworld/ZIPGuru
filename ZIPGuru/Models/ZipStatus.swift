import Foundation

enum ZipStatus {
    case waiting
    case extracting
    case completed
    case failed
    case cancelled

    var label: String {
        switch self {
        case .waiting: return "Waiting"
        case .extracting: return "Extracting…"
        case .completed: return "Completed"
        case .failed: return "Failed"
        case .cancelled: return "Cancelled"
        }
    }
}
