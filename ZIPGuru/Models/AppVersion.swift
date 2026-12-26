import Foundation

/// Single source of truth for the app version shown in the UI.
enum AppVersion {
    static let version = "0.1.2"
    static let releaseDate = "26 December 2026"
    static let displayText = "Version \(version) • \(releaseDate)"

    /// Single switch between the Free and Premium builds.
    /// false = Free build (public), true = Premium build (private).
    static let isPremiumBuild = false

    /// Free build: maximum ZIP files that can be queued at one time.
    /// Premium build: unlimited extraction once the licence is active.
    static let freeExtractionLimit = 5

    /// The free build never unlocks Premium: the Premium app is
    /// provided after purchase, with a licence locked to one Mac.
    static var premiumUnlocked: Bool { false }
}
