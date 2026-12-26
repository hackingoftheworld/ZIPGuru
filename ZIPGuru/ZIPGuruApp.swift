import SwiftUI
import Foundation

@main
struct ZIPGuruApp: App {

    init() {
        // Terminal mode: `zipguru extract file.zip`, `--help`,
        // `--version`, `update` run as a command-line tool and exit
        // before any window is created. With no command arguments
        // (double-click, Finder Open With) the GUI starts normally.
        if let exitCode = CommandLineInterface.runIfNeeded() {
            exit(exitCode)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
