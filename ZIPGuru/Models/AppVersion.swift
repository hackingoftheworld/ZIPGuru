import Foundation

/// Single source of truth for the app version shown in the UI.
enum AppVersion {
    static let version = "0.1.2"
    static let releaseDate = "26 December 2026"
    static let displayText = "Version \(version) • \(releaseDate)"
}
