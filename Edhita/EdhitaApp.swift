import SwiftUI
import Foundation

@main
struct EdhitaApp: App {
    init() {
        ensureAppFoldersExist()
    }

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .preferredColorScheme(.dark)
        }
    }

    private func ensureAppFoldersExist() {
        let fm = FileManager.default
        guard let docsURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }
        let appFolder = docsURL.appendingPathComponent("TOOLS-ENGINE", isDirectory: true)
        let spoofFolder = appFolder.appendingPathComponent("SPOOF_AUDIO", isDirectory: true)

        try? fm.createDirectory(at: appFolder, withIntermediateDirectories: true)
        try? fm.createDirectory(at: spoofFolder, withIntermediateDirectories: true)
    }
}
