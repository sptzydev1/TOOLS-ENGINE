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

struct KyyWireMessage: Codable {
    var version = 1
    let id: String
    let sender: String
    let type: String
    let text: String
    var fileName: String?
    var fileSize: Int64
    let replyPreview: String?
    let timestampMillis: Int64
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
    private let port = NWEndpoint.Port(rawValue: 45454)!
    private let maxHeaderSize = 1_048_576
    private let maxFileSize: Int64 = 104_857_600
    private let queue = DispatchQueue(label: "kyy.sosial.p2p")
    private var peerEndpoints: [String: NWEndpoint] = [:]
    private var ownServiceName = ""
    var onMessageReceived: ((KyyWireMessage, URL?) -> Void)?
    var onError: ((String) -> Void)?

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
        ownServiceName = "iOS-\(deviceName)"
        let localServiceName = ownServiceName
        do {
            let l = try NWListener(using: .tcp, on: port)
            l.service = NWListener.Service(name: localServiceName, type: serviceType)
            l.stateUpdateHandler = { [weak self] state in
                if case .failed(let error) = state {
                    Task { @MainActor in
                        self?.onError?("Layanan lokal gagal dimulai: \(error.localizedDescription)")
                    }
                }
            }
            l.newConnectionHandler = { [weak self] conn in
                self?.receive(conn, queue: serviceQueue)
            }
            l.start(queue: serviceQueue)
            listener = l
        } catch let error {
            listener = nil
            onError?("Tidak dapat membuka koneksi lokal: \(error.localizedDescription)")
        }

        let b = NWBrowser(for: .bonjour(type: serviceType, domain: nil), using: .tcp)
        b.stateUpdateHandler = { [weak self] state in
            if case .failed(let error) = state {
                Task { @MainActor in
                    self?.onError?("Pencarian perangkat gagal: \(error.localizedDescription)")
                }
            }
        }
        b.browseResultsChangedHandler = { [weak self] results, _ in
            let peers: [(LocalPeer, NWEndpoint)] = results.compactMap { res in
                guard case let .service(name, _, _, _) = res.endpoint else { return nil }
                guard name != localServiceName else { return nil }
                let displayName = name
                    .replacingOccurrences(of: "iOS-", with: "")
                    .replacingOccurrences(of: "Android-", with: "")
                let peer = LocalPeer(
                    id: "srv_\(name)",
                    name: displayName,
                    brand: Self.detectBrand(from: name),
                    ipAddress: "LAN Bonjour",
                    isOnline: true
                )
                return (peer, res.endpoint)
            }
            Task { @MainActor [weak self] in
                self?.discoveredPeers = peers.map(\.0)
                self?.peerEndpoints = Dictionary(uniqueKeysWithValues: peers.map { ($0.0.id, $0.1) })
            }
        }
        b.start(queue: serviceQueue)
        browser = b
    }

    func send(
        _ message: KyyWireMessage,
        fileURL: URL? = nil,
        fileName: String? = nil,
        to peerID: String,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        guard let endpoint = peerEndpoints[peerID] else {
            completion(.failure(KyyTransportError.peerUnavailable))
            return
        }

        queue.async {
            do {
                var packet = message
                var fileData: Data?
                if let fileURL {
                    let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
                    let fileSize = (attributes[.size] as? NSNumber)?.int64Value ?? 0
                    guard fileSize <= self.maxFileSize else {
                        throw KyyTransportError.fileTooLarge
                    }
                    let data = try Data(contentsOf: fileURL)
                    guard Int64(data.count) <= self.maxFileSize else {
                        throw KyyTransportError.fileTooLarge
                    }
                    packet.fileName = fileName ?? fileURL.lastPathComponent
                    packet.fileSize = Int64(data.count)
                    fileData = data
                }
                let header = try JSONEncoder().encode(packet)
                guard header.count <= self.maxHeaderSize else {
                    throw KyyTransportError.invalidHeader
                }
                var payload = Data()
                var headerSize = UInt32(header.count).bigEndian
                withUnsafeBytes(of: &headerSize) { payload.append(contentsOf: $0) }
                payload.append(header)
                if let fileData { payload.append(fileData) }

                let connection = NWConnection(to: endpoint, using: .tcp)
                var didComplete = false
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready where !didComplete:
                        didComplete = true
                        connection.send(content: payload, completion: .contentProcessed { error in
                            if let error {
                                connection.cancel()
                                completion(.failure(error))
                            } else {
                                connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { data, _, _, receiveError in
                                    connection.cancel()
                                    if receiveError == nil, data?.first == 1 {
                                        completion(.success(()))
                                    } else {
                                        completion(.failure(receiveError ?? KyyTransportError.unconfirmed))
                                    }
                                }
                            }
                        })
                    case .failed(let error) where !didComplete:
                        didComplete = true
                        connection.cancel()
                        completion(.failure(error))
                    default:
                        break
                    }
                }
                connection.start(queue: self.queue)
            } catch {
                completion(.failure(error))
            }
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        browser?.cancel()
        browser = nil
        peerEndpoints.removeAll()
        discoveredPeers = []
    }

    private func receive(_ connection: NWConnection, queue: DispatchQueue) {
        let state = KyyIncomingBuffer()
        connection.start(queue: queue)

        func readNext() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
                if let data { state.data.append(data) }
                if let self {
                    switch self.processIncoming(state) {
                    case .accepted:
                        connection.send(content: Data([1]), completion: .contentProcessed { _ in
                            connection.cancel()
                        })
                        return
                    case .rejected:
                        connection.cancel()
                        return
                    case .incomplete:
                        break
                    }
                }
                if error != nil || isComplete {
                    connection.cancel()
                    return
                }
                readNext()
            }
        }
        readNext()
    }

    private func processIncoming(_ state: KyyIncomingBuffer) -> KyyReceiveResult {
        guard state.data.count >= 4 else { return .incomplete }
        let headerSize = state.data.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        guard headerSize > 0, Int(headerSize) <= maxHeaderSize else {
            onError?("Header pesan lokal tidak valid.")
            return .rejected
        }
        let headerEnd = 4 + Int(headerSize)
        guard state.data.count >= headerEnd else { return .incomplete }

        do {
            let packet = try JSONDecoder().decode(KyyWireMessage.self, from: state.data[4..<headerEnd])
            let hasFile = packet.fileName != nil
            guard packet.version == 1,
                  packet.fileSize >= 0,
                  packet.fileSize <= maxFileSize,
                  (packet.type == "file") == hasFile,
                  packet.type != "text" || packet.fileSize == 0,
                  packet.type == "text" || packet.type == "file"
            else {
                onError?("Versi protokol atau ukuran file tidak valid.")
                return .rejected
            }
            let expectedSize = headerEnd + (hasFile ? Int(packet.fileSize) : 0)
            guard state.data.count >= expectedSize else { return .incomplete }

            var fileURL: URL?
            if hasFile {
                let safeName = URL(fileURLWithPath: packet.fileName ?? "file").lastPathComponent
                let target = KyyStorage.subfolder("RECEIVED_FILES")
                    .appendingPathComponent("\(UUID().uuidString.prefix(8))-\(safeName)")
                let bytes = state.data[headerEnd..<expectedSize]
                try Data(bytes).write(to: target, options: .atomic)
                fileURL = target
            }
            Task { @MainActor [weak self] in
                self?.onMessageReceived?(packet, fileURL)
            }
            return .accepted
        } catch {
            onError?("Pesan lokal gagal diproses: \(error.localizedDescription)")
            return .rejected
        }
    }
}

private final class KyyIncomingBuffer {
    var data = Data()
}

private enum KyyReceiveResult {
    case incomplete
    case accepted
    case rejected
}

private enum KyyTransportError: LocalizedError {
    case peerUnavailable
    case fileTooLarge
    case invalidHeader
    case unconfirmed

    var errorDescription: String? {
        switch self {
        case .peerUnavailable: return "Perangkat ini tidak lagi terhubung di jaringan lokal."
        case .fileTooLarge: return "Ukuran file maksimum adalah 100 MB."
        case .invalidHeader: return "Header pesan terlalu besar."
        case .unconfirmed: return "Perangkat penerima tidak mengonfirmasi pesan."
        }
    }
}
