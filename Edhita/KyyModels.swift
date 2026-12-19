import Foundation
import SwiftUI
import UIKit
import Network

enum KyyTheme {
    static let background = Color.white
    static let surface = Color(red: 0.96, green: 0.96, blue: 0.97)
    static let border = Color(red: 0.88, green: 0.88, blue: 0.90)
    static let ink = Color(red: 0.08, green: 0.08, blue: 0.10)
    static let muted = Color(red: 0.42, green: 0.44, blue: 0.48)
    static let success = Color(red: 0.08, green: 0.62, blue: 0.36)
    static let danger = Color(red: 0.86, green: 0.20, blue: 0.24)
}

enum KyyTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case share = "Share"
    case profile = "Profile"
    case chat = "Obrolan"
    case logout = "Logout"

    var id: String { rawValue }
}

enum DeviceBrand: String, Codable {
    case ios = "iOS"
    case android = "Android"

    var systemIcon: String {
        switch self {
        case .ios: return "apple.logo"
        case .android: return "smartphone"
        }
    }
}

struct LocalPeer: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var brand: DeviceBrand
    var ipAddress: String
    var isOnline: Bool
}

enum MessageKind: String, Codable {
    case text
    case voice
    case media
}

struct ChatMessage: Identifiable, Codable, Equatable {
    let id: UUID
    let peerId: String
    let senderName: String
    let isMe: Bool
    let kind: MessageKind
    let text: String
    let filePath: String?
    let durationSec: Double?
    let replyToId: UUID?
    let replyPreview: String?
    let timestamp: Date
}

enum CallStatus: String, Codable {
    case incoming = "Masuk"
    case outgoing = "Keluar"
    case missed = "Tak Terjawab"
    case rejected = "Ditolak"
    case accepted = "Terhubung"
}

struct CallRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let peerId: String
    let peerName: String
    let status: CallStatus
    let durationSec: Int
    let timestamp: Date
}

struct TransferTask: Identifiable, Equatable {
    let id: String
    let fileName: String
    let peerName: String
    let isUpload: Bool
    var progress: Double
    var isCancelled: Bool
    var isCompleted: Bool
}

enum AppStorageManager {
    static let appFolderName = "IKYY ENGINE"

    static func appRootFolderURL() throws -> URL {
        let fm = FileManager.default
        guard let docsURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw NSError(
                domain: "IKYYStorageManager",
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

enum KyyStorage {
    static let rootFolderName = "KYY-SOSIAL"

    static func docsURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static func rootURL() -> URL {
        let url = docsURL().appendingPathComponent(rootFolderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func subfolder(_ name: String) -> URL {
        let url = rootURL().appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func prepareAll() {
        _ = subfolder("RECEIVED_FILES")
        _ = subfolder("VOICE_NOTES")
        _ = subfolder("MEDIA")
        _ = subfolder("PROFILE")
    }

    @discardableResult
    static func saveProfileImage(_ data: Data) -> String? {
        let url = subfolder("PROFILE").appendingPathComponent("avatar.jpg")
        do {
            try data.write(to: url, options: .atomic)
            return url.path
        } catch {
            return nil
        }
    }

    static func loadProfileImage() -> Data? {
        let url = subfolder("PROFILE").appendingPathComponent("avatar.jpg")
        return try? Data(contentsOf: url)
    }

    static func saveJSON<T: Encodable>(_ value: T, file: String) {
        let url = rootURL().appendingPathComponent(file)
        if let data = try? JSONEncoder().encode(value) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func loadJSON<T: Decodable>(_ type: T.Type, file: String, fallback: T) -> T {
        let url = rootURL().appendingPathComponent(file)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(type, from: data) else {
            return fallback
        }
        return decoded
    }
}

@MainActor
final class KyyP2PManager: ObservableObject {
    @Published var discoveredPeers: [LocalPeer] = []

    private var listener: NWListener?
    private var browser: NWBrowser?
    private let serviceType = "_kyysosial._tcp"
    private let queue = DispatchQueue(label: "kyy.sosial.p2p")

    nonisolated private static func detectBrand(from name: String) -> DeviceBrand {
        let lower = name.lowercased()
        let isAndroid = lower.contains("android")
            || lower.contains("galaxy")
            || lower.contains("redmi")
            || lower.contains("oppo")
        return isAndroid ? .android : .ios
    }

    func start(deviceName: String) {
        stop()
        let serviceQueue = queue
        do {
            let l = try NWListener(using: .tcp)
            l.service = NWListener.Service(name: deviceName, type: serviceType)
            l.newConnectionHandler = { conn in
                conn.start(queue: serviceQueue)
            }
            l.start(queue: serviceQueue)
            listener = l
        } catch {
            listener = nil
        }

        let b = NWBrowser(for: .bonjour(type: serviceType, domain: nil), using: .tcp)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            let mapped: [LocalPeer] = results.compactMap { res in
                guard case let .service(name, _, _, _) = res.endpoint else { return nil }
                return LocalPeer(
                    id: "srv_\(name)",
                    name: name,
                    brand: Self.detectBrand(from: name),
                    ipAddress: "LAN Bonjour",
                    isOnline: true
                )
            }
            Task { @MainActor [weak self] in
                self?.discoveredPeers = mapped
            }
        }
        b.start(queue: serviceQueue)
        browser = b
    }

    func stop() {
        listener?.cancel()
        listener = nil
        browser?.cancel()
        browser = nil
    }
}
