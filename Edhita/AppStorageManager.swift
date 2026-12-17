import Foundation

enum AppStorageManager {
    // Nama folder utama yang akan muncul di dalam Documents / File iPhone
    static let appFolderName = "TOOL ENGINE"

    static func appRootFolderURL() throws -> URL {
        let fm = FileManager.default
        guard let docsURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw NSError(
                domain: "AppStorageManager",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Direktori Documents tidak ditemukan"]
            )
        }
        let appFolder = docsURL.appendingPathComponent(appFolderName, isDirectory: true)
        if !fm.fileExists(atPath: appFolder.path) {
            try fm.createDirectory(at: appFolder, withIntermediateDirectories: true)
        }
        return appFolder
    }

    @discardableResult
    static func prepareFolders(subfolders: [String] = ["SPOOF_AUDIO"]) throws -> URL {
        let root = try appRootFolderURL()
        let fm = FileManager.default
        for sub in subfolders {
            let subURL = root.appendingPathComponent(sub, isDirectory: true)
            if !fm.fileExists(atPath: subURL.path) {
                try fm.createDirectory(at: subURL, withIntermediateDirectories: true)
            }
        }
        return root
    }

    @discardableResult
    static func saveResult(data: Data, fileName: String, subfolder: String = "SPOOF_AUDIO") throws -> URL {
        let root = try prepareFolders(subfolders: [subfolder])
        let targetDir = root.appendingPathComponent(subfolder, isDirectory: true)
        let fileURL = targetDir.appendingPathComponent(fileName)
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }
}
