import SwiftUI

@main
struct EdhitaApp: App {
    init() {
        try? AppStorageManager.prepareFolders(subfolders: ["SPOOF_AUDIO"])
    }

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .preferredColorScheme(.dark)
        }
    }
}
