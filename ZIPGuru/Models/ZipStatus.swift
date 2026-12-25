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
        case .extracting: return "Extract ho raha hai…"
        case .completed: return "Ho gaya"
        case .failed: return "Fail ho gaya"
        case .cancelled: return "Rok diya"
        }
    }
}
