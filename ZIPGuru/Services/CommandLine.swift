import Foundation

/// Terminal (command-line) mode for ZIPGuru.
///
/// The same app binary works two ways:
///   * No arguments (double-click, `open -a ZIPGuru`, Finder Open With)
///     → normal GUI window.
///   * A command argument (`zipguru extract file.zip`, `--help`, …)
///     → runs in Terminal, prints results, and exits. No window opens.
///
/// `ZIPGuruApp.init()` calls `runIfNeeded()` before the SwiftUI scene
/// is created; when a command is handled it exits the process with
/// the command's exit code, so the GUI never appears.
enum CommandLineInterface {

    /// Returns an exit code when a CLI command was handled,
    /// or nil when the app should start its normal GUI.
    static func runIfNeeded() -> Int32? {
        // Drop the program name and the legacy "-psn_…" argument macOS
        // passes when an app is launched from Finder.
        let arguments = Array(CommandLine.arguments.dropFirst())
            .filter { !$0.hasPrefix("-psn_") }

        guard let first = arguments.first else { return nil }

        switch first {
        case "--help", "-h", "help":
            printHelp()
            return 0
        case "--version", "-v", "version":
            printVersion()
            return 0
        case "extract":
            return runExtract(arguments: Array(arguments.dropFirst()))
        case "update", "check-update":
            return runUpdateCheck()
        default:
            // A file path (Finder "Open With", `open -a ZIPGuru file.zip`)
            // starts the GUI, which receives the file via onOpenURL.
            if FileManager.default.fileExists(atPath: first) {
                return nil
            }
            FileHandle.standardError.write(Data(
                "Unknown command: \(first)\n\n".utf8))
            printHelp()
            return 1
        }
    }

    // MARK: - Version and help

    private static func buildDescription() -> String {
        if AppVersion.isPremiumBuild {
            return AppVersion.premiumUnlocked
                ? "Premium build, licence active"
                : "Premium build, licence not activated yet"
        }
        return "Free build"
    }

    private static func printVersion() {
        print("ZIPGuru \(AppVersion.version) (\(AppVersion.releaseDate)) — \(buildDescription())")
    }

    private static func printHelp() {
        print("""
        ZIPGuru \(AppVersion.version) (\(AppVersion.releaseDate)) — \(buildDescription())

        Usage:
          zipguru                          Open the ZIPGuru app window
          zipguru extract <file.zip> [more.zip ...] [--output <folder>] [--merge]
          zipguru update                   Check for a newer ZIPGuru version
          zipguru --version                Show version
          zipguru --help                   Show this help

        Extract options:
          --output <folder>, -o <folder>   Where extracted files go
                                           (default: ~/Downloads/ZIPGuru-Output)
          --merge                          Extract every ZIP into the output
                                           folder itself. Without --merge,
                                           each ZIP gets its own folder
                                           named after the ZIP file.

        Examples:
          zipguru extract wedding.zip
          zipguru extract part1.zip part2.zip --output ~/Desktop/Wedding
          zipguru extract *.zip --merge

        Free version: up to \(AppVersion.freeExtractionLimit) ZIP files at a time.
        Premium removes the limit for unlimited extraction.
        \(AppVersion.isPremiumBuild
            ? "The Google Drive Downloader is available in the app window."
            : "The Google Drive Downloader is a Premium feature in the app window.")
        """)
    }

    // MARK: - Extract

    private static func runExtract(arguments: [String]) -> Int32 {
        var zipPaths: [String] = []
        var outputPath: String?
        var merge = false

        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            switch argument {
            case "--merge":
                merge = true
            case "--output", "-o":
                index += 1
                guard index < arguments.count else {
                    FileHandle.standardError.write(Data(
                        "Error: --output needs a folder path.\n".utf8))
                    return 1
                }
                outputPath = arguments[index]
            case "--help", "-h":
                printHelp()
                return 0
            default:
                if argument.hasPrefix("-") {
                    FileHandle.standardError.write(Data(
                        "Unknown option: \(argument)\n".utf8))
                    return 1
                }
                zipPaths.append(argument)
            }
            index += 1
        }

        guard !zipPaths.isEmpty else {
            FileHandle.standardError.write(Data(
                "Error: give at least one ZIP file. Example: zipguru extract file.zip\n".utf8))
            return 1
        }

        let fileManager = FileManager.default
        let outputFolder: URL
        if let outputPath = outputPath {
            outputFolder = URL(fileURLWithPath:
                (outputPath as NSString).expandingTildeInPath)
        } else {
            let downloads = fileManager.urls(for: .downloadsDirectory,
                                             in: .userDomainMask).first
                ?? fileManager.homeDirectoryForCurrentUser
                    .appendingPathComponent("Downloads")
            outputFolder = downloads.appendingPathComponent("ZIPGuru-Output")
        }

        // Free limit: same rule as the GUI. Extra files are reported,
        // never silently dropped.
        var skippedByLimit = 0
        if !AppVersion.premiumUnlocked
            && zipPaths.count > AppVersion.freeExtractionLimit {
            skippedByLimit = zipPaths.count - AppVersion.freeExtractionLimit
            print("Free version: you can extract up to "
                + "\(AppVersion.freeExtractionLimit) ZIP files at a time. "
                + "\(skippedByLimit) file(s) will not be extracted. "
                + "Upgrade to Premium for unlimited extraction.")
            zipPaths = Array(zipPaths.prefix(AppVersion.freeExtractionLimit))
        }

        var succeeded = 0
        var failed = 0

        for path in zipPaths {
            let zipURL = URL(fileURLWithPath:
                (path as NSString).expandingTildeInPath)
            let name = zipURL.lastPathComponent

            guard fileManager.fileExists(atPath: zipURL.path) else {
                print("✗ \(name) — file not found: \(path)")
                failed += 1
                continue
            }

            let destination = merge
                ? outputFolder
                : outputFolder.appendingPathComponent(
                    zipURL.deletingPathExtension().lastPathComponent)

            print("Extracting \(name) → \(destination.path)")
            var lastShownPercent = -1
            do {
                try ZipExtractor.extract(
                    zipURL: zipURL,
                    destinationURL: destination,
                    renameDuplicates: true,
                    shouldCancel: { false },
                    progress: { fraction, _ in
                        let percent = Int(fraction * 100)
                        if percent >= lastShownPercent + 10 || percent == 100 {
                            lastShownPercent = percent
                            print("  \(name): \(percent)%")
                        }
                    }
                )
                print("✓ \(name) extracted to \(destination.path)")
                succeeded += 1
            } catch {
                print("✗ \(name) failed: \(error.localizedDescription)")
                failed += 1
            }
        }

        print("Done: \(succeeded) extracted, \(failed) failed"
            + (skippedByLimit > 0
                ? ", \(skippedByLimit) skipped (Free limit)" : "")
            + ".")
        return (failed == 0 && skippedByLimit == 0) ? 0 : 1
    }

    // MARK: - Update check

    private static func runUpdateCheck() -> Int32 {
        print("Checking for updates…")
        printVersion()

        // Synchronous fetch: UpdateChecker delivers its result on the
        // main queue, which would deadlock a CLI process that is
        // already running on the main thread, so the CLI does its own
        // request and reuses only the version comparison.
        let url = URL(string:
            "https://api.github.com/repos/hackingoftheworld/ZIPGuru/releases/latest")!
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json",
                         forHTTPHeaderField: "Accept")
        request.setValue("ZIPGuru/\(AppVersion.version)",
                         forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20

        var statusCode = 0
        var responseData: Data?
        var requestError: Error?
        let semaphore = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: request) { data, response, error in
            responseData = data
            requestError = error
            statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            semaphore.signal()
        }.resume()
        semaphore.wait()

        if requestError != nil {
            print("Could not check for updates. "
                + "Check your internet connection and try again.")
            return 1
        }
        if statusCode == 404 {
            print("No newer release is published yet. "
                + "You are on the latest version.")
            return 0
        }
        guard statusCode == 200, let data = responseData,
              let json = try? JSONSerialization.jsonObject(with: data),
              let dict = json as? [String: Any],
              let tag = dict["tag_name"] as? String else {
            print("Could not read update information. Please try again later.")
            return 1
        }

        let latestVersion = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        if UpdateChecker.isVersion(latestVersion, newerThan: AppVersion.version) {
            let page = (dict["html_url"] as? String)
                ?? "https://github.com/hackingoftheworld/ZIPGuru/releases"
            print("Version \(latestVersion) is available: \(page)")
            print("Update from Terminal:")
            print("  curl -fsSL https://raw.githubusercontent.com/"
                + "hackingoftheworld/ZIPGuru/main/install.sh | bash")
        } else {
            print("You are up to date (latest version: \(latestVersion)).")
        }
        return 0
    }
}
