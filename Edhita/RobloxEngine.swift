import Foundation
import Security

// MARK: - Models

struct RobloxAuthUser: Decodable {
    let id: Int
    let name: String
    let displayName: String
}

struct RobloxUserSearch: Decodable {
    let id: Int
    let name: String
    let displayName: String
}

struct RobloxSearchResponse: Decodable {
    let data: [RobloxUserSearch]
}

struct RobloxCountResponse: Decodable {
    let count: Int
}

struct UniverseConfigResponse: Decodable {
    let universeAvatarType: String?
}

struct VoiceStatusResponse: Decodable {
    let isUniverseEnabledForVoice: Bool?
    let isVoiceEnabled: Bool?
    let optIn: Bool?
}

struct CreateUniverseResponse: Decodable {
    let PlaceId: Int?
    let UniverseId: Int?
}

struct AssetUploadResponse: Decodable {
    let path: String?
    let assetId: Int?
}

struct AssetOperationResponse: Decodable {
    let done: Bool?
    let response: AssetOperationPayload?
}

struct AssetOperationPayload: Decodable {
    let assetId: Int?
}

struct AssetDetailsResponse: Decodable {
    let Name: String?
    let AssetTypeId: Int?
    let Creator: AssetCreator?
}

struct AssetCreator: Decodable {
    let Id: Int?
    let Name: String?
}

struct SpoofTarget: Identifiable {
    let id: String
    let name: String?
    let category: String
    let playbackSpeed: Double?
}

struct UploadReportItem: Codable {
    let assetName: String
    let assetId: String
}

enum EngineError: LocalizedError {
    case invalidInput(String)
    case httpError(Int, String)
    case fileError(String)

    var errorDescription: String? {
        switch self {
        case .invalidInput(let m): return m
        case .httpError(let c, let d): return "HTTP \(c): \(d)"
        case .fileError(let m): return m
        }
    }
}

// MARK: - Keychain Helper

enum KeychainStore {
    private static let service = "com.ikyy.toolsengine"

    static func save(key: String, value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    static func load(key: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let str = String(data: data, encoding: .utf8) else {
            return ""
        }
        return str
    }
}

// MARK: - Main Engine

actor RobloxEngine {
    private let session: URLSession
    private var csrfToken: String = ""
    private let spoofBaseURL = "https://ygfstudio.my.id"
    private let userAgents = [
        "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Mobile Safari/537.36",
        "Mozilla/5.0 (Linux; Android 11; SM-A515F) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36",
        "Mozilla/5.0 (Linux; Android 12; Pixel 6) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/121.0.0.0 Mobile Safari/537.36",
        "Mozilla/5.0 (Linux; Android 13; SM-S911B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Mobile Safari/537.36"
    ]

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        self.session = URLSession(configuration: cfg)
    }

    nonisolated func documentsURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    nonisolated func ensureSubdir(_ relativePath: String) throws -> URL {
        let appRoot = documentsURL().appendingPathComponent("TOOLS-ENGINE", isDirectory: true)
        try FileManager.default.createDirectory(at: appRoot, withIntermediateDirectories: true)

        let trimmed = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let url = trimmed.isEmpty ? appRoot : appRoot.appendingPathComponent(trimmed, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func randomUA() -> String {
        userAgents.randomElement() ?? userAgents[0]
    }

    private func formatCookie(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let withSemi = trimmed.hasSuffix(";") ? trimmed : "\(trimmed);"
        return withSemi.hasPrefix(".ROBLOSECURITY=") ? withSemi : ".ROBLOSECURITY=\(withSemi)"
    }

    private func buildWebRequest(url: URL, method: String, cookie: String, bodyData: Data? = nil) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(formatCookie(cookie), forHTTPHeaderField: "Cookie")
        req.setValue(randomUA(), forHTTPHeaderField: "User-Agent")
        req.setValue("https://create.roblox.com", forHTTPHeaderField: "Origin")
        req.setValue("https://create.roblox.com/", forHTTPHeaderField: "Referer")
        req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        if !csrfToken.isEmpty {
            req.setValue(csrfToken, forHTTPHeaderField: "X-CSRF-TOKEN")
        }
        if let bodyData = bodyData {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = bodyData
        }
        return req
    }

    private func performWithCSRF(initialRequest: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var req = initialRequest
        var (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw EngineError.httpError(0, "Respons tidak valid")
        }
        if http.statusCode == 403 {
            if let newToken = http.value(forHTTPHeaderField: "x-csrf-token") ?? http.value(forHTTPHeaderField: "X-CSRF-TOKEN"),
               !newToken.isEmpty {
                csrfToken = newToken
                req.setValue(csrfToken, forHTTPHeaderField: "X-CSRF-TOKEN")
                (data, resp) = try await session.data(for: req)
                guard let retryHttp = resp as? HTTPURLResponse else {
                    throw EngineError.httpError(0, "Respons retry tidak valid")
                }
                return (data, retryHttp)
            }
        }
        return (data, http)
    }

    // MARK: - Auth & API Key

    func checkAuthenticatedUser(cookie: String) async throws -> RobloxAuthUser {
        let clean = cookie.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            throw EngineError.invalidInput("Cookie .ROBLOSECURITY kosong.")
        }
        let url = URL(string: "https://users.roblox.com/v1/users/authenticated")!
        let req = buildWebRequest(url: url, method: "GET", cookie: clean)
        let (data, http) = try await performWithCSRF(initialRequest: req)
        guard (200...299).contains(http.statusCode) else {
            throw EngineError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        return try JSONDecoder().decode(RobloxAuthUser.self, from: data)
    }

    func validateApiKey(_ apiKey: String) async -> Bool {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let url = URL(string: "https://apis.roblox.com/assets/v1/assets")!
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(trimmed, forHTTPHeaderField: "x-api-key")
        do {
            let (_, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return false }
            return http.statusCode != 401
        } catch {
            return false
        }
    }

    // MARK: - Search User & Inventory

    func searchUser(query: String, cookie: String) async throws -> String {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            throw EngineError.invalidInput("Masukkan Username atau User ID.")
        }

        let targetUser: RobloxUserSearch
        if let uid = Int(clean) {
            let url = URL(string: "https://users.roblox.com/v1/users/\(uid)")!
            let (data, resp) = try await session.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw EngineError.invalidInput("User ID \(uid) tidak ditemukan.")
            }
            targetUser = try JSONDecoder().decode(RobloxUserSearch.self, from: data)
        } else {
            let username = clean.hasPrefix("@") ? String(clean.dropFirst()) : clean
            let url = URL(string: "https://users.roblox.com/v1/usernames/users")!
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "usernames": [username],
                "excludeBannedUsers": false
            ])
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw EngineError.httpError(0, "Gagal mencari username")
            }
            let decoded = try JSONDecoder().decode(RobloxSearchResponse.self, from: data)
            guard let first = decoded.data.first else {
                throw EngineError.invalidInput("Username '\(username)' tidak ditemukan.")
            }
            targetUser = first
        }

        async let friends = fetchCount(urlString: "https://friends.roblox.com/v1/users/\(targetUser.id)/friends/count")
        async let followers = fetchCount(urlString: "https://friends.roblox.com/v1/users/\(targetUser.id)/followers/count")
        async let following = fetchCount(urlString: "https://friends.roblox.com/v1/users/\(targetUser.id)/followings/count")
        async let invCount = countInventory(userId: targetUser.id, cookie: cookie)

        let f1 = await friends
        let f2 = await followers
        let f3 = await following
        let inv = await invCount

        return """
        ID        : \(targetUser.id)
        Name      : \(targetUser.displayName)
        Username  : \(targetUser.name)
        Friends   : \(f1)
        Followers : \(f2)
        Following : \(f3)
        Inventory : \(inv)
        Link akun : https://www.roblox.com/users/\(targetUser.id)/profile
        """
    }

    private func fetchCount(urlString: String) async -> String {
        guard let url = URL(string: urlString) else { return "N/A" }
        do {
            let (data, resp) = try await session.data(from: url)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return "Private / N/A" }
            let decoded = try JSONDecoder().decode(RobloxCountResponse.self, from: data)
            return "\(decoded.count)"
        } catch {
            return "Private / N/A"
        }
    }

    private func countInventory(userId: Int, cookie: String) async -> String {
        let assetTypeIds = [2, 8, 11, 12, 17, 18, 19, 24, 32, 41, 42, 43, 44, 45, 46, 47]
        var total = 0
        var checkedAny = false
        var restricted = false
        let trimmedCookie = cookie.trimmingCharacters(in: .whitespacesAndNewlines)

        for typeId in assetTypeIds {
            var cursor: String? = nil
            while true {
                var comps = URLComponents(string: "https://inventory.roblox.com/v1/users/\(userId)/inventory/\(typeId)")!
                var items = [URLQueryItem(name: "limit", value: "100")]
                if let c = cursor {
                    items.append(URLQueryItem(name: "cursor", value: c))
                }
                comps.queryItems = items

                var req = URLRequest(url: comps.url!)
                req.setValue(randomUA(), forHTTPHeaderField: "User-Agent")
                if !trimmedCookie.isEmpty {
                    req.setValue(formatCookie(trimmedCookie), forHTTPHeaderField: "Cookie")
                }

                do {
                    let (data, resp) = try await session.data(for: req)
                    guard let http = resp as? HTTPURLResponse else { break }
                    if http.statusCode == 200 {
                        checkedAny = true
                        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                           let arr = json["data"] as? [[String: Any]] {
                            total += arr.count
                            cursor = json["nextPageCursor"] as? String
                            if cursor == nil || cursor?.isEmpty == true { break }
                        } else {
                            break
                        }
                    } else if http.statusCode == 401 || http.statusCode == 403 {
                        restricted = true
                        break
                    } else {
                        break
                    }
                } catch {
                    break
                }
            }
        }

        if total == 0 && restricted && !checkedAny {
            return "Private / Tersembunyi"
        }
        if restricted {
            return "\(total) (sebagian kategori private)"
        }
        return "\(total)"
    }

    // MARK: - Place Creator, R6 & Voice

    func createUniverse(cookie: String, templatePlaceId: Int, groupId: Int?) async throws -> (placeId: Int, universeId: String) {
        let url = URL(string: "https://apis.roblox.com/universes/v1/universes/create")!
        var body: [String: Any] = ["templatePlaceId": templatePlaceId]
        if let gid = groupId, gid > 0 {
            body["groupId"] = gid
        }
        let payload = try JSONSerialization.data(withJSONObject: body)
        let req = buildWebRequest(url: url, method: "POST", cookie: cookie, bodyData: payload)
        let (data, http) = try await performWithCSRF(initialRequest: req)
        guard (200...299).contains(http.statusCode) else {
            throw EngineError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        let decoded = try JSONDecoder().decode(CreateUniverseResponse.self, from: data)
        let pid = decoded.PlaceId ?? templatePlaceId
        let uidStr = decoded.UniverseId.map(String.init) ?? "N/A"
        return (pid, uidStr)
    }

    func getAvatarType(universeId: Int, cookie: String) async throws -> String {
        let url = URL(string: "https://develop.roblox.com/v1/universes/\(universeId)/configuration")!
        let req = buildWebRequest(url: url, method: "GET", cookie: cookie)
        let (data, http) = try await performWithCSRF(initialRequest: req)
        guard (200...299).contains(http.statusCode) else {
            throw EngineError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        let decoded = try JSONDecoder().decode(UniverseConfigResponse.self, from: data)
        return decoded.universeAvatarType ?? "Unknown"
    }

    func setAvatarType(universeId: Int, mode: String, cookie: String) async throws -> String {
        let url = URL(string: "https://develop.roblox.com/v2/universes/\(universeId)/configuration")!
        let body = try JSONSerialization.data(withJSONObject: ["universeAvatarType": mode])
        let req = buildWebRequest(url: url, method: "PATCH", cookie: cookie, bodyData: body)
        let (data, http) = try await performWithCSRF(initialRequest: req)
        guard (200...299).contains(http.statusCode) else {
            throw EngineError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        return try await getAvatarType(universeId: universeId, cookie: cookie)
    }

    func getVoiceEnabled(universeId: Int, cookie: String) async throws -> Bool {
        let url = URL(string: "https://voice.roblox.com/v1/settings/universe/\(universeId)")!
        let req = buildWebRequest(url: url, method: "GET", cookie: cookie)
        let (data, http) = try await performWithCSRF(initialRequest: req)
        guard (200...299).contains(http.statusCode) else {
            throw EngineError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        let decoded = try JSONDecoder().decode(VoiceStatusResponse.self, from: data)
        return decoded.isUniverseEnabledForVoice ?? decoded.isVoiceEnabled ?? decoded.optIn ?? false
    }

    func setVoiceEnabled(universeId: Int, enabled: Bool, cookie: String) async throws -> Bool {
        let url = URL(string: "https://voice.roblox.com/v1/settings/universe/\(universeId)")!
        let body = try JSONSerialization.data(withJSONObject: ["optIn": enabled])
        let req = buildWebRequest(url: url, method: "POST", cookie: cookie, bodyData: body)
        let (data, http) = try await performWithCSRF(initialRequest: req)
        guard (200...299).contains(http.statusCode) else {
            throw EngineError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        return try await getVoiceEnabled(universeId: universeId, cookie: cookie)
    }

    // MARK: - Asset Upload & Permissions

    func uploadAsset(
        apiKey: String,
        fileURL: URL,
        assetType: String,
        contentType: String,
        displayName: String,
        description: String,
        creatorId: String,
        isGroup: Bool
    ) async throws -> String {
        let accessScoped = fileURL.startAccessingSecurityScopedResource()
        defer {
            if accessScoped { fileURL.stopAccessingSecurityScopedResource() }
        }

        let fileData = try Data(contentsOf: fileURL)
        let boundary = "Boundary-\(UUID().uuidString)"
        let creatorKey = isGroup ? "groupId" : "userId"

        let metaDict: [String: Any] = [
            "assetType": assetType,
            "displayName": displayName,
            "description": description,
            "creationContext": ["creator": [creatorKey: creatorId]]
        ]
        let metaData = try JSONSerialization.data(withJSONObject: metaDict)

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"request\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/json\r\n\r\n".data(using: .utf8)!)
        body.append(metaData)
        body.append("\r\n".data(using: .utf8)!)

        let filename = fileURL.lastPathComponent
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"fileContent\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(contentType)\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        let url = URL(string: "https://apis.roblox.com/assets/v1/assets")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-api-key")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw EngineError.httpError((resp as? HTTPURLResponse)?.statusCode ?? 0, String(data: data, encoding: .utf8) ?? "")
        }

        let decoded = try JSONDecoder().decode(AssetUploadResponse.self, from: data)
        if let directId = decoded.assetId {
            return "\(directId)"
        }
        guard let opPath = decoded.path, !opPath.isEmpty else {
            return "FAILED"
        }

        for _ in 0..<15 {
            try await Task.sleep(nanoseconds: 3_000_000_000)
            if let opUrl = URL(string: "https://apis.roblox.com/assets/v1/\(opPath)") {
                var opReq = URLRequest(url: opUrl)
                opReq.setValue(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-api-key")
                if let (opData, opResp) = try? await session.data(for: opReq),
                   let opHttp = opResp as? HTTPURLResponse, opHttp.statusCode == 200,
                   let opJson = try? JSONDecoder().decode(AssetOperationResponse.self, from: opData),
                   opJson.done == true {
                    if let aid = opJson.response?.assetId {
                        return "\(aid)"
                    }
                    return "FAILED"
                }
            }
        }
        return "FAILED"
    }

    func saveUploadReport(_ items: [UploadReportItem], folderName: String) throws -> URL {
        let dir = try ensureSubdir("Uploads/\(folderName)")
        let fileURL = dir.appendingPathComponent("hasil_upload_\(Int(Date().timeIntervalSince1970)).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let encoded = try encoder.encode(items)
        try encoded.write(to: fileURL)
        return fileURL
    }

    private func sendPermissionsPatch(
        assetIds: [Int],
        subjectType: String,
        subjectId: String,
        apiKey: String,
        maxRetries: Int
    ) async -> Bool {
        let retryableCodes: Set<Int> = [429, 500, 502, 503, 504]
        let url = URL(string: "https://apis.roblox.com/asset-permissions-api/v1/assets/permissions")!
        let payload: [String: Any] = [
            "subjectType": subjectType,
            "subjectId": subjectId,
            "action": "Use",
            "requests": assetIds.map { ["assetId": $0] }
        ]
        guard let bodyData = try? JSONSerialization.data(withJSONObject: payload) else { return false }

        for attempt in 0...maxRetries {
            var req = URLRequest(url: url)
            req.httpMethod = "PATCH"
            req.setValue(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-api-key")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = bodyData

            do {
                let (_, resp) = try await session.data(for: req)
                guard let http = resp as? HTTPURLResponse else { continue }
                if (200...299).contains(http.statusCode) {
                    return true
                }
                if retryableCodes.contains(http.statusCode) && attempt < maxRetries {
                    let waitSec = min(20, 1 << (attempt + 1))
                    try await Task.sleep(nanoseconds: UInt64(waitSec) * 1_000_000_000)
                    continue
                }
                return false
            } catch {
                if attempt < maxRetries {
                    let waitSec = min(20, 1 << (attempt + 1))
                    try? await Task.sleep(nanoseconds: UInt64(waitSec) * 1_000_000_000)
                    continue
                }
                return false
            }
        }
        return false
    }

    func grantPermissionsBatch(
        assetIds: [Int],
        subjectType: String,
        subjectId: String,
        apiKey: String,
        fallbackSingle: Bool = true
    ) async -> (okCount: Int, failedIds: [Int]) {
        let batchOk = await sendPermissionsPatch(
            assetIds: assetIds,
            subjectType: subjectType,
            subjectId: subjectId,
            apiKey: apiKey,
            maxRetries: 4
        )
        if batchOk {
            return (assetIds.count, [])
        }
        if !fallbackSingle || assetIds.count <= 1 {
            return (0, assetIds)
        }

        var savedOk = 0
        var failed: [Int] = []
        for singleId in assetIds {
            let ok = await sendPermissionsPatch(
                assetIds: [singleId],
                subjectType: subjectType,
                subjectId: subjectId,
                apiKey: apiKey,
                maxRetries: 2
            )
            if ok {
                savedOk += 1
            } else {
                failed.append(singleId)
            }
            try? await Task.sleep(nanoseconds: 350_000_000)
        }
        return (savedOk, failed)
    }

    func saveFailedPermissions(_ ids: [Int], subjectId: String) throws -> URL {
        let dir = try ensureSubdir("SPOOF")
        let fileURL = dir.appendingPathComponent("failed_permissions_\(subjectId)_\(Int(Date().timeIntervalSince1970)).txt")
        let content = ids.map(String.init).joined(separator: "\n")
        try content.write(to: fileURL, atomically: true, encoding: .utf8)
        return fileURL
    }

    // MARK: - Spoof Downloader & Parser

    nonisolated func parseSpoofTargets(rawText: String, isRbxml: Bool) -> [SpoofTarget] {
        var results: [SpoofTarget] = []
        var seen = Set<String>()

        func addTarget(id: String, name: String?, category: String, speed: Double?) {
            let cleanId = id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanId.isEmpty, cleanId.count >= 8, cleanId.allSatisfy(\.isNumber) else { return }
            guard !seen.contains(cleanId) else { return }
            seen.insert(cleanId)
            let cleanName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
            results.append(SpoofTarget(
                id: cleanId,
                name: (cleanName?.isEmpty == true) ? nil : cleanName,
                category: category,
                playbackSpeed: speed
            ))
        }

        let patternCustomSong = #"NAMA:\s*(.*?)\s+SONG\s+ID:\s*(\d{8,})\s+(?:PLAYBACK(?:SPEED)?|playback):\s*([0-9.]+)"#
        if let regex = try? NSRegularExpression(pattern: patternCustomSong, options: [.caseInsensitive]) {
            let ns = rawText as NSString
            for m in regex.matches(in: rawText, range: NSRange(location: 0, length: ns.length)) {
                let name = ns.substring(with: m.range(at: 1))
                let id = ns.substring(with: m.range(at: 2))
                let spd = Double(ns.substring(with: m.range(at: 3)))
                addTarget(id: id, name: name, category: "Audio", speed: spd)
            }
        }

        if results.isEmpty && isRbxml {
            let patternModelText = #"NAMA:\s*(.*?)\s+MODEL\s+ID:\s*(\d{8,})"#
            if let regex = try? NSRegularExpression(pattern: patternModelText, options: [.caseInsensitive]) {
                let ns = rawText as NSString
                for m in regex.matches(in: rawText, range: NSRange(location: 0, length: ns.length)) {
                    let name = ns.substring(with: m.range(at: 1))
                    let id = ns.substring(with: m.range(at: 2))
                    addTarget(id: id, name: name, category: "Model", speed: nil)
                }
            }
        }

        if results.isEmpty {
            let patternLuaSong = #"\{\s*(?:\[\s*"SongName"\s*\]\s*=\s*|SongName\s*=\s*)?"([^"]+)"\s*,.*?(?:\[\s*"(?:SoundIds|SoundId)"\s*\]\s*=\s*|(?:SoundIds|SoundId)\s*=\s*)(?:\{\s*"([^"]+)"\s*\}|"([^"]+)")"#
            if let regex = try? NSRegularExpression(pattern: patternLuaSong, options: [.dotMatchesLineSeparators]) {
                let ns = rawText as NSString
                for m in regex.matches(in: rawText, range: NSRange(location: 0, length: ns.length)) {
                    let name = ns.substring(with: m.range(at: 1))
                    let rawSound = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : ns.substring(with: m.range(at: 3))
                    if let idMatch = rawSound.range(of: #"\d{8,}"#, options: .regularExpression) {
                        addTarget(id: String(rawSound[idMatch]), name: name, category: "Audio", speed: nil)
                    }
                }
            }
        }

        if results.isEmpty {
            let idRegex = try? NSRegularExpression(pattern: #"(?:rbxassetid://)?(\d{8,})"#)
            let speedRegex = try? NSRegularExpression(pattern: #"(?:PlaybackSpeed|playback_?speed|Playback|playback)\s*[:=]\s*([0-9.]+)"#, options: [.caseInsensitive])
            for line in rawText.components(separatedBy: .newlines) {
                let nsLine = line as NSString
                if let m = idRegex?.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) {
                    let id = nsLine.substring(with: m.range(at: 1))
                    var spd: Double? = nil
                    if let sm = speedRegex?.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) {
                        spd = Double(nsLine.substring(with: sm.range(at: 1)))
                    }
                    let cat = isRbxml ? "Model" : "Unknown"
                    addTarget(id: id, name: nil, category: cat, speed: spd)
                }
            }
        }

        return results
    }

    func fetchAssetDetails(assetId: String) async -> AssetDetailsResponse? {
        guard let url = URL(string: "https://economy.roblox.com/v2/assets/\(assetId)/details") else { return nil }
        do {
            let (data, resp) = try await session.data(from: url)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(AssetDetailsResponse.self, from: data)
        } catch {
            return nil
        }
    }

    func initSpoofSession() async -> String {
        let infoDir = try? ensureSubdir("SPOOF/info")
        var req = URLRequest(url: URL(string: "\(spoofBaseURL)/tools/spoof-audio")!)
        req.setValue(spoofBaseURL.replacingOccurrences(of: "https://", with: ""), forHTTPHeaderField: "Host")
        req.setValue(randomUA(), forHTTPHeaderField: "User-Agent")
        req.setValue("\(spoofBaseURL)/tools/spoof-audio", forHTTPHeaderField: "Referer")

        var sessionId = "YGF_0000"
        if let (data, resp) = try? await session.data(for: req),
           let http = resp as? HTTPURLResponse, http.statusCode == 200,
           let html = String(data: data, encoding: .utf8),
           let range = html.range(of: #"YGF_\d+"#, options: .regularExpression) {
            sessionId = String(html[range])
        } else if let (listData, _) = try? await session.data(from: URL(string: "\(spoofBaseURL)/list-files")!),
                  let json = try? JSONSerialization.jsonObject(with: listData) as? [String: Any],
                  let files = json["files"] as? [String],
                  let first = files.first {
            let parts = first.split(separator: "_")
            if parts.count >= 2 {
                sessionId = "\(parts[0])_\(parts[1])"
            }
        }

        if let dir = infoDir {
            try? sessionId.write(to: dir.appendingPathComponent("session.txt"), atomically: true, encoding: .utf8)
            if let (uData, uResp) = try? await session.data(from: URL(string: "\(spoofBaseURL)/api/user-info")!),
               let uHttp = uResp as? HTTPURLResponse, uHttp.statusCode == 200 {
                try? uData.write(to: dir.appendingPathComponent("user_info.txt"))
            }
        }
        return sessionId
    }

    func downloadSpoofItem(target: SpoofTarget, isRbxml: Bool, sessionId: String) async throws -> URL {
        let cmdUrl = URL(string: "\(spoofBaseURL)/send-command")!
        var cmdReq = URLRequest(url: cmdUrl)
        cmdReq.httpMethod = "POST"
        cmdReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        cmdReq.setValue(spoofBaseURL, forHTTPHeaderField: "Origin")
        cmdReq.setValue(randomUA(), forHTTPHeaderField: "User-Agent")
        cmdReq.httpBody = try JSONSerialization.data(withJSONObject: ["id": target.id, "session": sessionId])
        _ = try? await session.data(for: cmdReq)

        let expectedPrefix = "\(sessionId)_\(target.id)"
        var matchedFilename: String? = nil

        for _ in 0..<20 {
            try await Task.sleep(nanoseconds: 2_000_000_000)
            if let (listData, listResp) = try? await session.data(from: URL(string: "\(spoofBaseURL)/list-files")!),
               let listHttp = listResp as? HTTPURLResponse, listHttp.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: listData) as? [String: Any],
               let files = json["files"] as? [String] {
                for fname in files {
                    if fname.hasPrefix(expectedPrefix) || fname.contains(target.id) {
                        if !isRbxml && !fname.hasSuffix(".mp3") { continue }
                        if isRbxml && !fname.hasSuffix(".rbxm") { continue }
                        matchedFilename = fname
                        break
                    }
                }
            }
            if matchedFilename != nil { break }
        }

        guard let rawFilename = matchedFilename else {
            throw EngineError.fileError("Timeout / File tidak muncul di server.")
        }

        let encodedName = rawFilename.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? rawFilename
        while true {
            try await Task.sleep(nanoseconds: 2_000_000_000)
            let readyUrl = URL(string: "\(spoofBaseURL)/is-ready/\(encodedName)")!
            if let (rData, rResp) = try? await session.data(for: URLRequest(url: readyUrl)),
               let rHttp = rResp as? HTTPURLResponse, rHttp.statusCode == 200,
               let rJson = try? JSONSerialization.jsonObject(with: rData) as? [String: Any],
               (rJson["ready"] as? Bool) == true {
                break
            }
        }

        let ts = Int(Date().timeIntervalSince1970 * 1000)
        let dlUrl = URL(string: "\(spoofBaseURL)/files/\(encodedName)?t=\(ts)")!
        var dlReq = URLRequest(url: dlUrl)
        dlReq.setValue("max-age=0", forHTTPHeaderField: "Cache-Control")

        let (fileBytes, dlResp) = try await session.data(for: dlReq)
        guard let dlHttp = dlResp as? HTTPURLResponse, dlHttp.statusCode == 200 else {
            throw EngineError.httpError((dlResp as? HTTPURLResponse)?.statusCode ?? 0, "Gagal mengunduh file")
        }

        let subDirName = isRbxml ? "SPOOF_ANIMASI" : "SPOOF_AUDIO"
        let outDir = try ensureSubdir(subDirName)
        let ext = (rawFilename as NSString).pathExtension.isEmpty ? (isRbxml ? "rbxm" : "mp3") : (rawFilename as NSString).pathExtension

        let finalName: String
        if let custom = target.name {
            let safe = custom.unicodeScalars.filter { CharacterSet.alphanumerics.union(.whitespaces).union(CharacterSet(charactersIn: "_-.")).contains($0) }
            finalName = "\(String(safe).trimmingCharacters(in: .whitespaces)).\(ext)"
        } else if let dashRange = rawFilename.range(of: " - ") {
            finalName = String(rawFilename[dashRange.upperBound...]).replacingOccurrences(of: "%20", with: " ")
        } else {
            finalName = rawFilename.replacingOccurrences(of: "%20", with: " ")
        }

        let destURL = outDir.appendingPathComponent(finalName)
        try fileBytes.write(to: destURL)
        return destURL
    }
}
