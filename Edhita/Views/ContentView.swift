import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

// MARK: - Model Sesi Profil

fileprivate struct LoggedInProfile: Codable, Equatable {
    let id: Int
    let name: String
    let displayName: String?
    let avatarURL: String?

    var effectiveDisplayName: String {
        if let d = displayName, !d.isEmpty { return d }
        return name
    }

    var initials: String {
        let trimmed = effectiveDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }
}

private enum SessionFlow {
    case splash
    case login
    case home
}

// MARK: - Pengelola Notifikasi & Background iOS

private final class AppNotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AppNotificationManager()

    var onSelectRoute: ((ToolFeatureRoute?) -> Void)?
    private var pendingRoute: ToolFeatureRoute?
    private var isAuthorized = false

    override private init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestPermissionIfNeeded(completion: ((Bool) -> Void)? = nil) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional:
                self.isAuthorized = true
                DispatchQueue.main.async { completion?(true) }
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    self.isAuthorized = granted
                    DispatchQueue.main.async { completion?(granted) }
                }
            default:
                self.isAuthorized = false
                DispatchQueue.main.async { completion?(false) }
            }
        }
    }

    func setRouteHandler(_ handler: @escaping (ToolFeatureRoute?) -> Void) {
        onSelectRoute = handler
        if let route = pendingRoute {
            pendingRoute = nil
            DispatchQueue.main.async { handler(route) }
        }
    }

    func postProcessNotification(
        title: String,
        body: String,
        route: ToolFeatureRoute?,
        identifier: String? = nil,
        isFinal: Bool = false
    ) {
        let deliver: () -> Void = {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = isFinal ? .default : nil
            if let route = route {
                content.userInfo = ["route": route.rawValue]
            }

            let id = identifier ?? "tools_engine_\(UUID().uuidString)"
            let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
        }

        if isAuthorized {
            deliver()
        } else {
            requestPermissionIfNeeded { granted in
                if granted { deliver() }
            }
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if #available(iOS 14.0, *) {
            completionHandler([.banner, .sound, .list])
        } else {
            completionHandler([.alert, .sound])
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let rawRoute = response.notification.request.content.userInfo["route"] as? String
        let matched = rawRoute.flatMap { ToolFeatureRoute(rawValue: $0) }
        if let handler = onSelectRoute {
            DispatchQueue.main.async { handler(matched) }
        } else {
            pendingRoute = matched
        }
        completionHandler()
    }
}

private final class BackgroundTaskGuard {
    private var taskId: UIBackgroundTaskIdentifier = .invalid

    func begin(name: String, onExpiration: (() -> Void)? = nil) {
        end()
        taskId = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            onExpiration?()
            self?.end()
        }
    }

    func end() {
        if taskId != .invalid {
            UIApplication.shared.endBackgroundTask(taskId)
            taskId = .invalid
        }
    }
}

// MARK: - Struktur Penyimpanan Internal: TOOLS-ENGINE/<Folder>/<File>

private enum AppStorageLayout {
    static let appFolderName = "TOOLS-ENGINE"

    static func appRootURL() throws -> URL {
        guard let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw NSError(
                domain: "AppStorageLayout",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Folder Documents tidak tersedia."]
            )
        }
        let root = docsURL.appendingPathComponent(appFolderName, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    static func folderURL(_ subFolder: String) throws -> URL {
        let sanitized = subFolder
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
        let folder = try appRootURL().appendingPathComponent(sanitized.isEmpty ? "General" : sanitized, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func fileURL(folder: String, fileName: String) throws -> URL {
        try folderURL(folder).appendingPathComponent(fileName, isDirectory: false)
    }

    static func spoofFolderURL(isRbxml: Bool) throws -> URL {
        try folderURL(isRbxml ? "SPOOF_ANIMASI" : "SPOOF_AUDIO")
    }
}

// MARK: - Tema & Rute

private enum EngineTheme {
    static let darkCanvas = Color(red: 0.04, green: 0.06, blue: 0.10)
    static let cardSurface = Color(red: 0.09, green: 0.12, blue: 0.19)
    static let fieldSurface = Color(red: 0.05, green: 0.08, blue: 0.13)
    static let elevatedSurface = Color(red: 0.13, green: 0.17, blue: 0.26)
    static let borderLine = Color(red: 0.18, green: 0.24, blue: 0.36)
    static let textPrimary = Color.white
    static let textSecondary = Color(red: 0.64, green: 0.72, blue: 0.84)
    static let cyanAcc = Color(red: 0.06, green: 0.78, blue: 0.96)
    static let purpleAcc = Color(red: 0.54, green: 0.36, blue: 0.98)
    static let emeraldAcc = Color(red: 0.12, green: 0.80, blue: 0.52)
    static let dangerAcc = Color(red: 0.95, green: 0.32, blue: 0.38)
    static let warningAcc = Color(red: 0.98, green: 0.62, blue: 0.18)
}

private enum ToolFeatureRoute: String, CaseIterable, Identifiable {
    case searchUser = "Search User"
    case placeCreator = "Pembuat Place"
    case assetUploader = "Pengunggah File Aset"
    case spoofDownloader = "Downloader Spoof"
    case assetPermissions = "Asset Permissions"
    case voiceManager = "Voice Chat Universe"
    case avatarR6 = "Pengaturan Avatar R6"
    case credentialsLog = "Kredensial & Log"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .searchUser: return "Cek ID, username, friends, followers, following, inventory & profil"
        case .placeCreator: return "Buat place baru untuk akun pribadi atau komunitas"
        case .assetUploader: return "Unggah animasi, model, audio, atau decal via Open Cloud"
        case .spoofDownloader: return "Simpan ke Di iPhone Saya/TOOLS-ENGINE/SPOOF_AUDIO atau SPOOF_ANIMASI"
        case .assetPermissions: return "Grant akses Use batch dengan retry & fallback satuan"
        case .voiceManager: return "Cek, aktifkan, atau nonaktifkan Voice Chat Universe"
        case .avatarR6: return "Cek atau ubah mode avatar MorphToR6 / PlayerChoice"
        case .credentialsLog: return "Kelola .ROBLOSECURITY, API Key, penyimpanan & pantau log"
        }
    }

    var iconName: String {
        switch self {
        case .searchUser: return "magnifyingglass.circle.fill"
        case .placeCreator: return "plus.rectangle.on.folder.fill"
        case .assetUploader: return "arrow.up.doc.fill"
        case .spoofDownloader: return "arrow.down.circle.fill"
        case .assetPermissions: return "checkmark.shield.fill"
        case .voiceManager: return "waveform.circle.fill"
        case .avatarR6: return "figure.stand"
        case .credentialsLog: return "key.fill"
        }
    }

    var accentColor: Color {
        switch self {
        case .searchUser: return EngineTheme.cyanAcc
        case .placeCreator: return EngineTheme.purpleAcc
        case .assetUploader: return Color(red: 0.24, green: 0.62, blue: 0.98)
        case .spoofDownloader: return EngineTheme.emeraldAcc
        case .assetPermissions: return Color(red: 0.66, green: 0.42, blue: 0.98)
        case .voiceManager: return Color(red: 0.14, green: 0.82, blue: 0.86)
        case .avatarR6: return EngineTheme.warningAcc
        case .credentialsLog: return Color(red: 0.96, green: 0.42, blue: 0.54)
        }
    }
}

// MARK: - Helper Fetch Avatar Roblox

private func fetchRobloxAvatarURL(userId: Int) async -> String? {
    guard let url = URL(string: "https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=\(userId)&size=150x150&format=Png&isCircular=false") else {
        return nil
    }
    do {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let list = json["data"] as? [[String: Any]],
           let first = list.first,
           let imageUrl = first["imageUrl"] as? String {
            return imageUrl
        }
    } catch {
        return nil
    }
    return nil
}

// MARK: - Root Container (Splash -> Login -> Home)

struct RootContainerView: View {
    private let engine = RobloxEngine()

    @State private var flow: SessionFlow = .splash
    @State fileprivate var currentProfile: LoggedInProfile? = nil
    @State private var cookie: String = KeychainStore.load(key: "roblox_cookie")
    @State private var apiKey: String = KeychainStore.load(key: "roblox_apikey")
    @State private var loginNotice: String = ""

    init() {
        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = UIColor(red: 0.04, green: 0.06, blue: 0.10, alpha: 1.0)
        navAppearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        navAppearance.shadowColor = UIColor(red: 0.18, green: 0.24, blue: 0.36, alpha: 0.6)

        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
        UINavigationBar.appearance().tintColor = UIColor(red: 0.06, green: 0.78, blue: 0.96, alpha: 1.0)

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = UIColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 1.0)
        tabAppearance.shadowColor = UIColor(red: 0.18, green: 0.24, blue: 0.36, alpha: 0.6)

        UITabBar.appearance().standardAppearance = tabAppearance
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = tabAppearance
        }
        UITextView.appearance().backgroundColor = .clear
    }

    var body: some View {
        ZStack {
            EngineTheme.darkCanvas.ignoresSafeArea()

            switch flow {
            case .splash:
                SplashScreenView()
                    .transition(.opacity)
            case .login:
                LoginView(
                    initialCookie: cookie,
                    initialApiKey: apiKey,
                    noticeMessage: loginNotice,
                    engine: engine
                ) { newCookie, newApiKey, profile in
                    cookie = newCookie
                    apiKey = newApiKey
                    KeychainStore.save(key: "roblox_cookie", value: newCookie)
                    KeychainStore.save(key: "roblox_apikey", value: newApiKey)
                    saveProfileCache(profile)
                    currentProfile = profile
                    loginNotice = ""
                    withAnimation(.easeInOut(duration: 0.35)) {
                        flow = .home
                    }
                }
                .transition(.opacity)
            case .home:
                MainEngineTabView(
                    cookie: $cookie,
                    apiKey: $apiKey,
                    currentProfile: $currentProfile,
                    onForceLogout: { reason in
                        performLogout(reason: reason)
                    }
                )
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            AppNotificationManager.shared.requestPermissionIfNeeded()
        }
        .task {
            await bootstrapSessionAfterSplash()
        }
    }

    private func bootstrapSessionAfterSplash() async {
        try? await Task.sleep(nanoseconds: 1_600_000_000)

        let savedCookie = KeychainStore.load(key: "roblox_cookie").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !savedCookie.isEmpty else {
            withAnimation(.easeInOut(duration: 0.35)) {
                flow = .login
            }
            return
        }

        do {
            let user = try await engine.checkAuthenticatedUser(cookie: savedCookie)
            let avatar = await fetchRobloxAvatarURL(userId: user.id)
            let profile = LoggedInProfile(
                id: user.id,
                name: user.name,
                displayName: user.name,
                avatarURL: avatar
            )
            cookie = savedCookie
            currentProfile = profile
            saveProfileCache(profile)
            withAnimation(.easeInOut(duration: 0.35)) {
                flow = .home
            }
        } catch {
            performLogout(reason: "Sesi login tidak valid lagi. Silakan login kembali.")
        }
    }

    private func performLogout(reason: String) {
        cookie = ""
        currentProfile = nil
        KeychainStore.save(key: "roblox_cookie", value: "")
        UserDefaults.standard.removeObject(forKey: "tools_engine_profile_cache")
        loginNotice = reason
        withAnimation(.easeInOut(duration: 0.3)) {
            flow = .login
        }
    }

    private func saveProfileCache(_ profile: LoggedInProfile) {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: "tools_engine_profile_cache")
        }
    }
}

// MARK: - Splash Screen

struct SplashScreenView: View {
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(EngineTheme.cyanAcc.opacity(0.20))
                    .frame(width: 118, height: 118)
                    .scaleEffect(pulse ? 1.08 : 0.95)

                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(.white)
                    .padding(24)
                    .background(
                        LinearGradient(
                            colors: [EngineTheme.cyanAcc, EngineTheme.purpleAcc],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .shadow(color: EngineTheme.cyanAcc.opacity(0.35), radius: 14, x: 0, y: 6)
            }

            Text("TOOLS ENGINE")
                .font(.title.bold())
                .tracking(1.8)
                .foregroundColor(.white)

            Text("Roblox Developer Suite • iOS")
                .font(.subheadline.weight(.medium))
                .foregroundColor(EngineTheme.cyanAcc)

            Text("by ikyy")
                .font(.caption.italic())
                .foregroundColor(EngineTheme.textSecondary)
                .padding(.top, 2)

            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: EngineTheme.cyanAcc))
                .padding(.top, 12)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

// MARK: - Halaman Login

private struct LoginView: View {
    @State private var cookieInput: String
    @State private var apiKeyInput: String
    @State private var isLoading = false
    @State private var errorMessage: String

    let engine: RobloxEngine
    let onSuccess: (String, String, LoggedInProfile) -> Void

    init(
        initialCookie: String,
        initialApiKey: String,
        noticeMessage: String,
        engine: RobloxEngine,
        onSuccess: @escaping (String, String, LoggedInProfile) -> Void
    ) {
        _cookieInput = State(initialValue: initialCookie)
        _apiKeyInput = State(initialValue: initialApiKey)
        _errorMessage = State(initialValue: noticeMessage)
        self.engine = engine
        self.onSuccess = onSuccess
    }

    var body: some View {
        ZStack {
            EngineTheme.darkCanvas.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 10) {
                        Image(systemName: "person.badge.key.fill")
                            .font(.system(size: 40, weight: .bold))
                            .foregroundColor(.white)
                            .padding(20)
                            .background(
                                LinearGradient(
                                    colors: [EngineTheme.cyanAcc, EngineTheme.purpleAcc],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .shadow(color: EngineTheme.cyanAcc.opacity(0.32), radius: 12, x: 0, y: 6)

                        Text("Login TOOLS ENGINE")
                            .font(.title2.bold())
                            .foregroundColor(EngineTheme.textPrimary)

                        Text("Masuk menggunakan cookie .ROBLOSECURITY untuk memuat profil avatar dan menyimpan sesi otomatis.")
                            .font(.caption)
                            .foregroundColor(EngineTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }
                    .padding(.top, 36)

                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Cookie .ROBLOSECURITY (Wajib)")
                                .font(.caption.bold())
                                .foregroundColor(EngineTheme.textSecondary)
                            ZStack(alignment: .leading) {
                                if cookieInput.isEmpty {
                                    Text("Tempel cookie .ROBLOSECURITY di sini")
                                        .font(.subheadline)
                                        .foregroundColor(EngineTheme.textSecondary.opacity(0.6))
                                }
                                SecureField("", text: $cookieInput)
                                    .font(.subheadline)
                                    .foregroundColor(EngineTheme.textPrimary)
                                    .autocapitalization(.none)
                                    .disableAutocorrection(true)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .background(EngineTheme.fieldSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(EngineTheme.borderLine, lineWidth: 1)
                            )
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Open Cloud API Key (Opsional)")
                                .font(.caption.bold())
                                .foregroundColor(EngineTheme.textSecondary)
                            ZStack(alignment: .leading) {
                                if apiKeyInput.isEmpty {
                                    Text("x-api-key (bisa diisi nanti di Profile)")
                                        .font(.subheadline)
                                        .foregroundColor(EngineTheme.textSecondary.opacity(0.6))
                                }
                                SecureField("", text: $apiKeyInput)
                                    .font(.subheadline)
                                    .foregroundColor(EngineTheme.textPrimary)
                                    .autocapitalization(.none)
                                    .disableAutocorrection(true)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .background(EngineTheme.fieldSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(EngineTheme.borderLine, lineWidth: 1)
                            )
                        }

                        if !errorMessage.isEmpty {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(EngineTheme.dangerAcc)
                                    .font(.caption)
                                Text(errorMessage)
                                    .font(.caption)
                                    .foregroundColor(EngineTheme.dangerAcc)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(EngineTheme.dangerAcc.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        Button {
                            Task { await performLogin() }
                        } label: {
                            HStack(spacing: 8) {
                                if isLoading {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                } else {
                                    Image(systemName: "arrow.right.circle.fill")
                                        .font(.subheadline.bold())
                                }
                                Text(isLoading ? "Memverifikasi Sesi..." : "Masuk & Simpan Sesi")
                                    .font(.subheadline.bold())
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(
                                LinearGradient(
                                    colors: [EngineTheme.cyanAcc, EngineTheme.purpleAcc],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .shadow(color: EngineTheme.cyanAcc.opacity(0.28), radius: 8, x: 0, y: 4)
                        }
                        .disabled(isLoading)
                    }
                    .padding(18)
                    .background(EngineTheme.cardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(EngineTheme.borderLine, lineWidth: 1)
                    )

                    Text("Sesi disimpan aman di iOS Keychain dan otomatis keluar jika cookie tidak valid.")
                        .font(.caption2)
                        .foregroundColor(EngineTheme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
        }
    }

    private func performLogin() async {
        let trimmedCookie = cookieInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedApiKey = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedCookie.isEmpty else {
            errorMessage = "Cookie .ROBLOSECURITY tidak boleh kosong."
            return
        }

        isLoading = true
        errorMessage = ""
        defer { isLoading = false }

        do {
            let user = try await engine.checkAuthenticatedUser(cookie: trimmedCookie)
            let avatarURL = await fetchRobloxAvatarURL(userId: user.id)
            let profile = LoggedInProfile(
                id: user.id,
                name: user.name,
                displayName: user.name,
                avatarURL: avatarURL
            )
            onSuccess(trimmedCookie, trimmedApiKey, profile)
        } catch {
            errorMessage = "Login gagal: \(error.localizedDescription)"
        }
    }
}

// MARK: - Komponen Avatar Bulat

fileprivate struct ProfileAvatarBadge: View {
    let profile: LoggedInProfile?
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            if let urlStr = profile?.avatarURL, let url = URL(string: urlStr) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        fallbackAvatar
                    }
                }
            } else {
                fallbackAvatar
            }
        }
        .frame(width: size, height: size)
        .background(EngineTheme.elevatedSurface)
        .clipShape(Circle())
        .overlay(
            Circle()
                .stroke(
                    LinearGradient(
                        colors: [EngineTheme.cyanAcc, EngineTheme.purpleAcc],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: size > 50 ? 2.5 : 1.5
                )
        )
    }

    private var fallbackAvatar: some View {
        Text(profile?.initials ?? "?")
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                LinearGradient(
                    colors: [EngineTheme.cyanAcc.opacity(0.6), EngineTheme.purpleAcc.opacity(0.6)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
    }
}

// MARK: - Halaman Profile

private struct ProfilePageView: View {
    @Binding var cookie: String
    @Binding var apiKey: String
    @Binding fileprivate var currentProfile: LoggedInProfile?
    @Environment(\.presentationMode) private var presentationMode

    let engine: RobloxEngine
    let onForceLogout: (String) -> Void

    @State private var draftCookie = ""
    @State private var draftApiKey = ""
    @State private var isChecking = false
    @State private var statusMessage = ""
    @State private var apiKeyValidText = "Belum dicek"

    var body: some View {
        ZStack {
            EngineTheme.darkCanvas.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 10) {
                        ProfileAvatarBadge(profile: currentProfile, size: 88)
                            .shadow(color: EngineTheme.cyanAcc.opacity(0.32), radius: 12, x: 0, y: 4)

                        Text(currentProfile?.effectiveDisplayName ?? "Pengguna")
                            .font(.title3.bold())
                            .foregroundColor(EngineTheme.textPrimary)

                        Text("@\(currentProfile?.name ?? "-") • ID: \(currentProfile.map { String($0.id) } ?? "-")")
                            .font(.caption.weight(.medium))
                            .foregroundColor(EngineTheme.cyanAcc)

                        HStack(spacing: 6) {
                            Circle()
                                .fill(EngineTheme.emeraldAcc)
                                .frame(width: 8, height: 8)
                            Text("Sesi Aktif & Tersimpan di Keychain")
                                .font(.caption2.bold())
                                .foregroundColor(EngineTheme.emeraldAcc)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(EngineTheme.emeraldAcc.opacity(0.14))
                        .clipShape(Capsule())
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(EngineTheme.cardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(EngineTheme.borderLine, lineWidth: 1)
                    )

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Setting Login & Sesi")
                            .font(.headline.bold())
                            .foregroundColor(EngineTheme.textPrimary)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Cookie .ROBLOSECURITY")
                                .font(.caption2.bold())
                                .foregroundColor(EngineTheme.textSecondary)
                            SecureField("Perbarui cookie", text: $draftCookie)
                                .font(.subheadline)
                                .foregroundColor(EngineTheme.textPrimary)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(EngineTheme.fieldSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(EngineTheme.borderLine))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Open Cloud API Key (\(apiKeyValidText))")
                                .font(.caption2.bold())
                                .foregroundColor(EngineTheme.textSecondary)
                            SecureField("Perbarui x-api-key", text: $draftApiKey)
                                .font(.subheadline)
                                .foregroundColor(EngineTheme.textPrimary)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(EngineTheme.fieldSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(EngineTheme.borderLine))
                        }

                        if !statusMessage.isEmpty {
                            Text(statusMessage)
                                .font(.caption)
                                .foregroundColor(EngineTheme.cyanAcc)
                        }

                        Button {
                            Task { await saveAndRevalidateLogin() }
                        } label: {
                            HStack(spacing: 8) {
                                if isChecking {
                                    ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .white))
                                } else {
                                    Image(systemName: "checkmark.circle.fill")
                                }
                                Text(isChecking ? "Memvalidasi..." : "Simpan & Validasi Ulang")
                                    .font(.subheadline.bold())
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(EngineTheme.cyanAcc)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .disabled(isChecking)
                    }
                    .padding(16)
                    .background(EngineTheme.cardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(EngineTheme.borderLine))

                    VStack(spacing: 10) {
                        Button {
                            presentationMode.wrappedValue.dismiss()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "house.fill")
                                Text("Kembali ke Home")
                                    .font(.subheadline.bold())
                            }
                            .foregroundColor(EngineTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(EngineTheme.elevatedSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(EngineTheme.borderLine))
                        }

                        Button {
                            onForceLogout("Anda telah logout dari akun.")
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                Text("Logout")
                                    .font(.subheadline.bold())
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(EngineTheme.dangerAcc)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            draftCookie = cookie
            draftApiKey = apiKey
        }
    }

    private func saveAndRevalidateLogin() async {
        let trimmedCookie = draftCookie.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedApiKey = draftApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCookie.isEmpty else {
            onForceLogout("Cookie kosong. Sesi ditutup otomatis.")
            return
        }

        isChecking = true
        defer { isChecking = false }

        do {
            let user = try await engine.checkAuthenticatedUser(cookie: trimmedCookie)
            let avatarURL = await fetchRobloxAvatarURL(userId: user.id)
            cookie = trimmedCookie
            apiKey = trimmedApiKey
            KeychainStore.save(key: "roblox_cookie", value: trimmedCookie)
            KeychainStore.save(key: "roblox_apikey", value: trimmedApiKey)
            currentProfile = LoggedInProfile(
                id: user.id,
                name: user.name,
                displayName: user.name,
                avatarURL: avatarURL
            )
            if !trimmedApiKey.isEmpty {
                let ok = await engine.validateApiKey(trimmedApiKey)
                apiKeyValidText = ok ? "Valid" : "Tidak Valid"
            } else {
                apiKeyValidText = "Kosong"
            }
            statusMessage = "Profil dan sesi berhasil diperbarui."
        } catch {
            onForceLogout("Sesi login tidak valid lagi. Anda dikeluarkan otomatis.")
        }
    }
}

// MARK: - Main Home Tab View

struct MainEngineTabView: View {
    private let engine = RobloxEngine()
    private let bgGuard = BackgroundTaskGuard()

    @Binding var cookie: String
    @Binding var apiKey: String
    @Binding fileprivate var currentProfile: LoggedInProfile?
    let onForceLogout: (String) -> Void

    @State private var cookieStatus: String = "Tervalidasi"
    @State private var apiKeyStatus: String = "Belum dicek"

    @State private var selectedTab = 0
    @State private var activeRoute: ToolFeatureRoute? = nil
    @State private var showProfilePage = false
    @State private var isBusy = false
    @State private var logs: [String] = []
    @State private var storagePathPreview: String = "Documents/TOOLS-ENGINE"

    @State private var searchQuery = ""
    @State private var searchOutput = ""

    @State private var ownerIsGroup = false
    @State private var groupIdInput = ""
    @State private var templateChoice = 0
    @State private var customPlaceId = ""
    @State private var placeCountText = "1"
    @State private var placeDelayText = "2"

    @State private var assetTypeIndex = 0
    @State private var assetDesc = ""
    @State private var creatorIsGroup = false
    @State private var creatorTarget = ""
    @State private var uploadDelayText = "3"
    @State private var selectedFileURLs: [URL] = []
    @State private var showFilePicker = false

    @State private var spoofIsRbxml = false
    @State private var spoofInputText = ""
    @State private var spoofSummary = ""

    @State private var permSubjectIndex = 0
    @State private var permSubjectId = ""
    @State private var permIdsText = ""
    @State private var permBatchText = "15"

    @State private var universeIdsText = ""

    var body: some View {
        TabView(selection: $selectedTab) {
            homeNavigationStack
                .tag(0)
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }

            aboutNavigationStack
                .tag(1)
                .tabItem {
                    Label("About", systemImage: "info.circle.fill")
                }
        }
        .accentColor(EngineTheme.cyanAcc)
        .onAppear {
            refreshStoragePreview()
            AppNotificationManager.shared.setRouteHandler { route in
                selectedTab = 0
                showProfilePage = false
                activeRoute = route
            }
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                selectedFileURLs = urls
                appendLog("Dipilih \(urls.count) file dari Files.")
            case .failure(let err):
                appendLog("[ERR] File picker: \(err.localizedDescription)")
            }
        }
    }

    private var homeNavigationStack: some View {
        NavigationView {
            ZStack {
                EngineTheme.darkCanvas.ignoresSafeArea()

                NavigationLink(
                    isActive: Binding(
                        get: { activeRoute != nil },
                        set: { if !$0 { activeRoute = nil } }
                    ),
                    destination: {
                        Group {
                            if let route = activeRoute {
                                featureDetailPage(for: route)
                            } else {
                                EmptyView()
                            }
                        }
                    },
                    label: { EmptyView() }
                )
                .hidden()

                NavigationLink(
                    isActive: $showProfilePage,
                    destination: {
                        ProfilePageView(
                            cookie: $cookie,
                            apiKey: $apiKey,
                            currentProfile: $currentProfile,
                            engine: engine,
                            onForceLogout: onForceLogout
                        )
                    },
                    label: { EmptyView() }
                )
                .hidden()

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        bannerCard

                        HStack {
                            Text("PILIH HALAMAN FITUR")
                                .font(.caption.bold())
                                .tracking(1.1)
                                .foregroundColor(EngineTheme.textSecondary)
                            Spacer()
                            Text("\(ToolFeatureRoute.allCases.count) Modul")
                                .font(.caption2.bold())
                                .foregroundColor(EngineTheme.cyanAcc)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(EngineTheme.cyanAcc.opacity(0.14))
                                .clipShape(Capsule())
                        }
                        .padding(.top, 4)

                        ForEach(ToolFeatureRoute.allCases) { route in
                            Button {
                                activeRoute = route
                            } label: {
                                featureTile(route)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("TOOLS ENGINE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showProfilePage = true
                    } label: {
                        ProfileAvatarBadge(profile: currentProfile, size: 32)
                    }
                    .accessibilityLabel("Buka halaman profil")
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var bannerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [EngineTheme.cyanAcc, EngineTheme.purpleAcc],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 36, height: 36)
                    Image(systemName: "bolt.shield.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Halo, \(currentProfile?.effectiveDisplayName ?? "Developer")")
                        .font(.headline.bold())
                        .foregroundColor(EngineTheme.textPrimary)
                    Text("Notifikasi • Background • \(storagePathPreview)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(EngineTheme.cyanAcc)
                        .lineLimit(1)
                }

                Spacer()

                if isBusy {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: EngineTheme.cyanAcc))
                } else {
                    Text("READY")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(EngineTheme.emeraldAcc)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(EngineTheme.emeraldAcc.opacity(0.15))
                        .clipShape(Capsule())
                }
            }

            Text("Ketuk foto profil bulat di kanan atas untuk melihat info lengkap akun, mengatur login, atau logout.")
                .font(.caption)
                .foregroundColor(EngineTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [EngineTheme.cardSurface, EngineTheme.elevatedSurface],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(EngineTheme.cyanAcc.opacity(0.32), lineWidth: 1)
        )
    }

    private func featureTile(_ route: ToolFeatureRoute) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(route.accentColor.opacity(0.16))
                    .frame(width: 44, height: 44)
                Image(systemName: route.iconName)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(route.accentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(route.rawValue)
                    .font(.subheadline.bold())
                    .foregroundColor(EngineTheme.textPrimary)
                Text(route.subtitle)
                    .font(.caption)
                    .foregroundColor(EngineTheme.textSecondary)
                    .lineLimit(2)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundColor(EngineTheme.textSecondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EngineTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(EngineTheme.borderLine, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func featureDetailPage(for route: ToolFeatureRoute) -> some View {
        ZStack {
            EngineTheme.darkCanvas.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    switch route {
                    case .searchUser:
                        searchUserPage
                    case .placeCreator:
                        placeCreatorPage
                    case .assetUploader:
                        assetUploaderPage
                    case .spoofDownloader:
                        spoofDownloaderPage
                    case .assetPermissions:
                        assetPermissionsPage
                    case .voiceManager:
                        voiceManagerPage
                    case .avatarR6:
                        avatarR6Page
                    case .credentialsLog:
                        credentialsLogPage
                    }
                }
                .padding()
            }
        }
        .navigationTitle(route.rawValue)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var searchUserPage: some View {
        darkPageCard(title: "Search User", subtitle: "Cari profil berdasarkan Username atau User ID") {
            styledTextField("Username atau User ID", text: $searchQuery)

            Button {
                Task { await runSearchUser() }
            } label: {
                primaryButtonLabel("Cari User", icon: "magnifyingglass", color: EngineTheme.cyanAcc)
            }
            .disabled(isBusy)

            if !searchOutput.isEmpty {
                Text(searchOutput)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(EngineTheme.textPrimary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EngineTheme.fieldSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(EngineTheme.borderLine, lineWidth: 1)
                    )
            }
        }
    }

    private var placeCreatorPage: some View {
        darkPageCard(title: "Pembuat Place", subtitle: "Buat place baru untuk akun pribadi atau komunitas") {
            styledSegmentedControl(
                options: ["Akun Pribadi", "Komunitas (ID)"],
                selectedIndex: Binding(
                    get: { ownerIsGroup ? 1 : 0 },
                    set: { ownerIsGroup = ($0 == 1) }
                ),
                accent: EngineTheme.purpleAcc
            )

            if ownerIsGroup {
                styledTextField("Komunitas ID", text: $groupIdInput, keyboard: .numberPad)
            }

            styledSegmentedControl(
                options: ["Baseplate", "Flat Terrain", "Obby", "Custom"],
                selectedIndex: $templateChoice,
                accent: EngineTheme.purpleAcc
            )

            if templateChoice == 3 {
                styledTextField("Custom Place ID", text: $customPlaceId, keyboard: .numberPad)
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Jumlah Place")
                        .font(.caption2.bold())
                        .foregroundColor(EngineTheme.textSecondary)
                    styledTextField("1", text: $placeCountText, keyboard: .numberPad)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Jeda (detik)")
                        .font(.caption2.bold())
                        .foregroundColor(EngineTheme.textSecondary)
                    styledTextField("2", text: $placeDelayText, keyboard: .numberPad)
                }
            }

            Button {
                Task { await runPlaceCreator() }
            } label: {
                primaryButtonLabel("Buat Place", icon: "plus.circle.fill", color: EngineTheme.purpleAcc)
            }
            .disabled(isBusy)
        }
    }

    private var assetUploaderPage: some View {
        darkPageCard(title: "Pengunggah File Aset", subtitle: "Unggah animasi, model, audio, atau decal via Open Cloud") {
            styledSegmentedControl(
                options: ["Anim", "Model", "Audio", "Decal"],
                selectedIndex: $assetTypeIndex,
                accent: EngineTheme.cyanAcc
            )

            styledSegmentedControl(
                options: ["User", "Group"],
                selectedIndex: Binding(
                    get: { creatorIsGroup ? 1 : 0 },
                    set: { creatorIsGroup = ($0 == 1) }
                ),
                accent: EngineTheme.cyanAcc
            )

            styledTextField(
                creatorIsGroup ? "Group ID Pemilik" : "User ID / Username Pemilik",
                text: $creatorTarget
            )

            if assetTypeIndex == 3 {
                styledTextField("Deskripsi Decal", text: $assetDesc)
            } else {
                styledTextField("Jeda upload antar file (detik)", text: $uploadDelayText, keyboard: .numberPad)
            }

            HStack {
                Button {
                    showFilePicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder.badge.plus")
                        Text("Pilih File dari Files")
                    }
                    .font(.caption.bold())
                    .foregroundColor(EngineTheme.cyanAcc)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(EngineTheme.cyanAcc.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(EngineTheme.cyanAcc.opacity(0.4), lineWidth: 1)
                    )
                }

                Spacer()
                Text("\(selectedFileURLs.count) file dipilih")
                    .font(.caption.bold())
                    .foregroundColor(EngineTheme.textSecondary)
            }

            Button {
                Task { await runUploadAssets() }
            } label: {
                primaryButtonLabel("Mulai Upload", icon: "arrow.up.circle.fill", color: EngineTheme.purpleAcc)
            }
            .disabled(isBusy)
        }
    }

    private var spoofDownloaderPage: some View {
        darkPageCard(
            title: "Downloader Spoof",
            subtitle: "Simpan ke Di iPhone Saya/TOOLS-ENGINE/\(spoofIsRbxml ? "SPOOF_ANIMASI" : "SPOOF_AUDIO")"
        ) {
            styledSegmentedControl(
                options: ["Audio (.mp3)", "RBXM (.rbxm)"],
                selectedIndex: Binding(
                    get: { spoofIsRbxml ? 1 : 0 },
                    set: { spoofIsRbxml = ($0 == 1) }
                ),
                accent: EngineTheme.emeraldAcc
            )

            styledTextEditor(
                placeholder: "Masukkan Asset ID (satu per baris atau pisah koma)...",
                text: $spoofInputText,
                height: 115
            )

            Button {
                Task { await runSpoofDownload() }
            } label: {
                primaryButtonLabel("Jalankan Downloader Spoof", icon: "arrow.down.circle.fill", color: EngineTheme.emeraldAcc)
            }
            .disabled(isBusy)

            if !spoofSummary.isEmpty {
                Text(spoofSummary)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(EngineTheme.emeraldAcc)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EngineTheme.fieldSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    private var assetPermissionsPage: some View {
        darkPageCard(title: "Asset Permissions", subtitle: "Berikan akses Use massal ke Universe, User, atau Group") {
            styledSegmentedControl(
                options: ["Universe", "User", "Group"],
                selectedIndex: $permSubjectIndex,
                accent: EngineTheme.purpleAcc
            )

            HStack(spacing: 8) {
                styledTextField("Target ID", text: $permSubjectId, keyboard: .numberPad)
                styledTextField("Batch", text: $permBatchText, keyboard: .numberPad)
                    .frame(width: 86)
            }

            styledTextEditor(
                placeholder: "Tempel daftar Asset ID di sini...",
                text: $permIdsText,
                height: 95
            )

            Button {
                Task { await runGrantPermissions() }
            } label: {
                primaryButtonLabel("Grant Permissions", icon: "checkmark.shield.fill", color: EngineTheme.purpleAcc)
            }
            .disabled(isBusy)
        }
    }

    private var voiceManagerPage: some View {
        darkPageCard(title: "Voice Chat Universe", subtitle: "Cek, aktifkan, atau nonaktifkan Voice Chat (pisah koma ID)") {
            styledTextField("Universe ID (contoh: 12345,67890)", text: $universeIdsText, keyboard: .numbersAndPunctuation)

            Button {
                Task { await runVoice(mode: 0) }
            } label: {
                primaryButtonLabel("Cek Status Voice", icon: "waveform", color: EngineTheme.cyanAcc)
            }
            .disabled(isBusy)

            HStack(spacing: 8) {
                Button {
                    Task { await runVoice(mode: 1) }
                } label: {
                    primaryButtonLabel("Aktifkan", icon: "mic.fill", color: EngineTheme.emeraldAcc)
                }

                Button {
                    Task { await runVoice(mode: 2) }
                } label: {
                    primaryButtonLabel("Nonaktifkan", icon: "mic.slash.fill", color: EngineTheme.dangerAcc)
                }
            }
            .disabled(isBusy)
        }
    }

    private var avatarR6Page: some View {
        darkPageCard(title: "Pengaturan Avatar R6", subtitle: "Cek atau atur MorphToR6 / PlayerChoice (pisah koma ID)") {
            styledTextField("Universe ID (contoh: 12345,67890)", text: $universeIdsText, keyboard: .numbersAndPunctuation)

            Button {
                Task { await runAvatarR6(mode: 0) }
            } label: {
                primaryButtonLabel("Cek Status Avatar", icon: "figure.stand", color: EngineTheme.cyanAcc)
            }
            .disabled(isBusy)

            HStack(spacing: 8) {
                Button {
                    Task { await runAvatarR6(mode: 1) }
                } label: {
                    primaryButtonLabel("R6 ON", icon: "checkmark.circle.fill", color: EngineTheme.emeraldAcc)
                }

                Button {
                    Task { await runAvatarR6(mode: 2) }
                } label: {
                    primaryButtonLabel("R6 OFF", icon: "arrow.triangle.2.circlepath", color: EngineTheme.warningAcc)
                }
            }
            .disabled(isBusy)
        }
    }

    private var credentialsLogPage: some View {
        VStack(spacing: 14) {
            darkPageCard(title: "Penyimpanan & Izin iOS", subtitle: "Struktur direktori internal & izin notifikasi") {
                Text("Root: \(storagePathPreview)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(EngineTheme.cyanAcc)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 8) {
                    Button {
                        AppNotificationManager.shared.requestPermissionIfNeeded { granted in
                            appendLog(granted ? "[OK] Izin notifikasi aktif." : "[ERR] Izin notifikasi ditolak di Settings.")
                        }
                    } label: {
                        Text("Izin Notifikasi")
                            .font(.caption.bold())
                            .foregroundColor(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(EngineTheme.cyanAcc)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    Button {
                        refreshStoragePreview()
                        _ = try? AppStorageLayout.folderURL("SPOOF_AUDIO")
                        appendLog("[OK] Direktori \(storagePathPreview)/SPOOF_AUDIO siap.")
                    } label: {
                        Text("Siapkan Folder")
                            .font(.caption.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(EngineTheme.purpleAcc)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }

            darkPageCard(title: "Kredensial (Keychain)", subtitle: "Simpan .ROBLOSECURITY dan Open Cloud API Key") {
                styledSecureField("Cookie .ROBLOSECURITY", text: $cookie)
                    .onChange(of: cookie) { v in
                        KeychainStore.save(key: "roblox_cookie", value: v)
                    }

                HStack {
                    Button {
                        Task { await checkCookie() }
                    } label: {
                        Text("Cek Cookie")
                            .font(.caption.bold())
                            .foregroundColor(.black)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(EngineTheme.cyanAcc)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    Text(cookieStatus)
                        .font(.caption)
                        .foregroundColor(EngineTheme.textSecondary)
                }

                Rectangle()
                    .fill(EngineTheme.borderLine)
                    .frame(height: 1)

                styledSecureField("API Key (x-api-key)", text: $apiKey)
                    .onChange(of: apiKey) { v in
                        KeychainStore.save(key: "roblox_apikey", value: v)
                    }

                HStack {
                    Button {
                        Task { await checkApiKey() }
                    } label: {
                        Text("Cek API Key")
                            .font(.caption.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(EngineTheme.purpleAcc)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    Text(apiKeyStatus)
                        .font(.caption)
                        .foregroundColor(EngineTheme.textSecondary)
                }
            }

            darkPageCard(title: "Log Proses", subtitle: "\(logs.count) entri tercatat") {
                HStack {
                    Spacer()
                    Button("Bersihkan Log") { logs.removeAll() }
                        .font(.caption.bold())
                        .foregroundColor(EngineTheme.dangerAcc)
                }
                if logs.isEmpty {
                    Text("Belum ada log eksekusi.")
                        .font(.caption)
                        .foregroundColor(EngineTheme.textSecondary)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(logs.reversed().enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(logColor(for: line))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(10)
                    .background(EngineTheme.fieldSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
    }

    private var aboutNavigationStack: some View {
        NavigationView {
            ZStack {
                EngineTheme.darkCanvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        darkPageCard(title: "Tentang Aplikasi", subtitle: "TOOLS ENGINE • iOS SwiftUI") {
                            Text("TOOLS ENGINE adalah aplikasi manajemen dan utilitas pengembang Roblox untuk iOS yang menyatukan alur pengelolaan place, aset, permission, pemeriksaan user, pengaturan universe, dan downloader spoof dalam satu antarmuka terstruktur.")
                                .font(.caption)
                                .foregroundColor(EngineTheme.textSecondary)
                        }

                        darkPageCard(title: "Daftar Fitur Utama", subtitle: "Seluruh modul yang tersedia di halaman Home") {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(ToolFeatureRoute.allCases) { item in
                                    HStack(alignment: .top, spacing: 10) {
                                        Image(systemName: item.iconName)
                                            .font(.caption)
                                            .foregroundColor(item.accentColor)
                                            .frame(width: 22, height: 22)
                                            .background(item.accentColor.opacity(0.16))
                                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.rawValue)
                                                .font(.caption.bold())
                                                .foregroundColor(EngineTheme.textPrimary)
                                            Text(item.subtitle)
                                                .font(.caption2)
                                                .foregroundColor(EngineTheme.textSecondary)
                                        }
                                    }
                                }
                            }
                        }

                        darkPageCard(title: "Copyright & Lisensi", subtitle: "Informasi hak cipta") {
                            Text("Copyright © 2026 by ikyy")
                                .font(.subheadline.bold())
                                .foregroundColor(EngineTheme.textPrimary)
                            Text("Dibangun untuk alur kerja mobile iOS (SwiftUI + GitHub Actions).")
                                .font(.caption)
                                .foregroundColor(EngineTheme.textSecondary)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }

    // MARK: - Komponen UI Kustom

    private func darkPageCard<Content: View>(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline.bold())
                    .foregroundColor(EngineTheme.textPrimary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(EngineTheme.textSecondary)
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EngineTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(EngineTheme.borderLine, lineWidth: 1)
        )
    }

    private func styledTextField(
        _ placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        ZStack(alignment: .leading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .font(.subheadline)
                    .foregroundColor(EngineTheme.textSecondary.opacity(0.65))
            }
            TextField("", text: text)
                .font(.subheadline)
                .foregroundColor(EngineTheme.textPrimary)
                .keyboardType(keyboard)
                .autocapitalization(.none)
                .disableAutocorrection(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(EngineTheme.fieldSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EngineTheme.borderLine, lineWidth: 1)
        )
    }

    private func styledSecureField(_ placeholder: String, text: Binding<String>) -> some View {
        ZStack(alignment: .leading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .font(.subheadline)
                    .foregroundColor(EngineTheme.textSecondary.opacity(0.65))
            }
            SecureField("", text: text)
                .font(.subheadline)
                .foregroundColor(EngineTheme.textPrimary)
                .autocapitalization(.none)
                .disableAutocorrection(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(EngineTheme.fieldSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EngineTheme.borderLine, lineWidth: 1)
        )
    }

    private func styledTextEditor(
        placeholder: String,
        text: Binding<String>,
        height: CGFloat
    ) -> some View {
        ZStack(alignment: .topLeading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .font(.caption)
                    .foregroundColor(EngineTheme.textSecondary.opacity(0.65))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
            }
            TextEditor(text: text)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(EngineTheme.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .hideScrollContentBackground()
        }
        .frame(height: height)
        .background(EngineTheme.fieldSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EngineTheme.borderLine, lineWidth: 1)
        )
    }

    private func styledSegmentedControl(
        options: [String],
        selectedIndex: Binding<Int>,
        accent: Color
    ) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { idx, label in
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        selectedIndex.wrappedValue = idx
                    }
                } label: {
                    Text(label)
                        .font(.caption.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundColor(selectedIndex.wrappedValue == idx ? .white : EngineTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selectedIndex.wrappedValue == idx ? accent : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(EngineTheme.fieldSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(EngineTheme.borderLine, lineWidth: 1)
        )
    }

    private func primaryButtonLabel(_ title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline.bold())
            Text(title)
                .font(.subheadline.bold())
        }
        .foregroundColor(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            LinearGradient(
                colors: [color, color.opacity(0.82)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .shadow(color: color.opacity(0.28), radius: 6, x: 0, y: 3)
    }

    private func logColor(for line: String) -> Color {
        if line.contains("[ERR]") || line.contains("Gagal") || line.contains("Error") {
            return EngineTheme.dangerAcc
        }
        if line.contains("[OK]") || line.contains("OK ->") || line.contains("Tersimpan") {
            return EngineTheme.emeraldAcc
        }
        return EngineTheme.textPrimary
    }

    // MARK: - Penyimpanan File Hasil & Logika Engine

    private func refreshStoragePreview() {
        if let root = try? AppStorageLayout.appRootURL() {
            storagePathPreview = "Documents/\(root.lastPathComponent)"
        }
    }

    private func persistResultIntoAppFolder(sourceURL: URL, folderName: String, preferredFileName: String? = nil) throws -> URL {
        let destName = preferredFileName ?? sourceURL.lastPathComponent
        let destURL = try AppStorageLayout.fileURL(folder: folderName, fileName: destName)
        let fm = FileManager.default
        if fm.fileExists(atPath: destURL.path) {
            try fm.removeItem(at: destURL)
        }
        if sourceURL.path != destURL.path {
            try fm.copyItem(at: sourceURL, to: destURL)
        }
        return destURL
    }

    private func appendLog(_ msg: String) {
        logs.append(msg)
    }

    private func parseIds(_ raw: String) -> [Int] {
        var seen = Set<Int>()
        var out: [Int] = []
        for part in raw.split(separator: ",") {
            let t = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if let num = Int(t), !seen.contains(num) {
                seen.insert(num)
                out.append(num)
            }
        }
        return out
    }

    private func checkCookie() async {
        isBusy = true
        defer { isBusy = false }
        do {
            let u = try await engine.checkAuthenticatedUser(cookie: cookie)
            let avatarURL = await fetchRobloxAvatarURL(userId: u.id)
            currentProfile = LoggedInProfile(id: u.id, name: u.name, displayName: u.name, avatarURL: avatarURL)
            cookieStatus = "✔ \(u.name) (\(u.id))"
            appendLog("[OK] Cookie valid: \(u.name)")
        } catch {
            cookieStatus = "✖ Gagal"
            appendLog("[ERR] Cookie tidak valid -> logout otomatis.")
            onForceLogout("Sesi login tidak valid lagi. Silakan login kembali.")
        }
    }

    private func checkApiKey() async {
        isBusy = true
        defer { isBusy = false }
        let ok = await engine.validateApiKey(apiKey)
        apiKeyStatus = ok ? "✔ Valid" : "✖ Tidak Valid"
        appendLog(ok ? "[OK] API Key valid." : "[ERR] API Key tidak valid.")
    }

    private func runSearchUser() async {
        isBusy = true
        defer { isBusy = false }
        do {
            let res = try await engine.searchUser(query: searchQuery, cookie: cookie)
            searchOutput = res
            appendLog("[OK] Search user '\(searchQuery)'.")
        } catch {
            searchOutput = "Error: \(error.localizedDescription)"
            appendLog("[ERR] Search: \(error.localizedDescription)")
        }
    }

    private func runPlaceCreator() async {
        let count = Int(placeCountText.trimmingCharacters(in: .whitespaces)) ?? 0
        let delay = Int(placeDelayText.trimmingCharacters(in: .whitespaces)) ?? 0
        guard count > 0 else {
            appendLog("[ERR] Jumlah place harus > 0.")
            return
        }

        let tplId: Int
        switch templateChoice {
        case 0: tplId = 95206881
        case 1: tplId = 95208316
        case 2: tplId = 374528174
        default:
            guard let c = Int(customPlaceId.trimmingCharacters(in: .whitespaces)) else {
                appendLog("[ERR] Custom Place ID tidak valid.")
                return
            }
            tplId = c
        }

        var gid: Int? = nil
        if ownerIsGroup {
            guard let parsed = Int(groupIdInput.trimmingCharacters(in: .whitespaces)) else {
                appendLog("[ERR] Group ID harus berupa angka.")
                return
            }
            gid = parsed
        }

        AppNotificationManager.shared.requestPermissionIfNeeded()
        bgGuard.begin(name: "PlaceCreatorLoop")
        isBusy = true
        defer {
            isBusy = false
            bgGuard.end()
        }

        var ok = 0
        for i in 1...count {
            do {
                let created = try await engine.createUniverse(cookie: cookie, templatePlaceId: tplId, groupId: gid)
                ok += 1
                let line = "[Place \(i)/\(count)] OK -> PlaceID: \(created.placeId), UniverseID: \(created.universeId)"
                appendLog(line)
                AppNotificationManager.shared.postProcessNotification(
                    title: "Pembuat Place (\(i)/\(count))",
                    body: "PlaceID \(created.placeId) berhasil dibuat.",
                    route: .placeCreator,
                    identifier: "place_loop_progress"
                )
            } catch {
                appendLog("[Place \(i)/\(count)] Gagal -> \(error.localizedDescription)")
                AppNotificationManager.shared.postProcessNotification(
                    title: "Pembuat Place (\(i)/\(count))",
                    body: "Gagal: \(error.localizedDescription)",
                    route: .placeCreator,
                    identifier: "place_loop_progress"
                )
            }
            if i < count && delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
            }
        }
        let summary = "Selesai buat place: \(ok)/\(count)."
        appendLog(summary)
        AppNotificationManager.shared.postProcessNotification(
            title: "Pembuat Place Selesai",
            body: summary,
            route: .placeCreator,
            identifier: "place_loop_done",
            isFinal: true
        )
    }

    private func runVoice(mode: Int) async {
        let ids = parseIds(universeIdsText)
        guard !ids.isEmpty else {
            appendLog("[ERR] Masukkan Universe ID angka.")
            return
        }
        AppNotificationManager.shared.requestPermissionIfNeeded()
        bgGuard.begin(name: "VoiceManagerLoop")
        isBusy = true
        defer {
            isBusy = false
            bgGuard.end()
        }

        for (idx, uid) in ids.enumerated() {
            do {
                if mode == 0 {
                    let active = try await engine.getVoiceEnabled(universeId: uid, cookie: cookie)
                    let statusText = active ? "AKTIF (ON)" : "NONAKTIF (OFF)"
                    appendLog("[Voice \(uid)] \(statusText)")
                    AppNotificationManager.shared.postProcessNotification(
                        title: "Voice Chat (\(idx + 1)/\(ids.count))",
                        body: "Universe \(uid): \(statusText)",
                        route: .voiceManager,
                        identifier: "voice_loop_progress"
                    )
                } else {
                    let enable = (mode == 1)
                    let active = try await engine.setVoiceEnabled(universeId: uid, enabled: enable, cookie: cookie)
                    let statusText = active ? "AKTIF (ON)" : "NONAKTIF (OFF)"
                    appendLog("[Voice \(uid)] -> \(statusText)")
                    AppNotificationManager.shared.postProcessNotification(
                        title: "Voice Chat (\(idx + 1)/\(ids.count))",
                        body: "Universe \(uid) -> \(statusText)",
                        route: .voiceManager,
                        identifier: "voice_loop_progress"
                    )
                }
            } catch {
                appendLog("[Voice \(uid)] Error: \(error.localizedDescription)")
            }
            if idx + 1 < ids.count {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        AppNotificationManager.shared.postProcessNotification(
            title: "Voice Chat Selesai",
            body: "Diproses \(ids.count) Universe ID.",
            route: .voiceManager,
            identifier: "voice_loop_done",
            isFinal: true
        )
    }

    private func runAvatarR6(mode: Int) async {
        let ids = parseIds(universeIdsText)
        guard !ids.isEmpty else {
            appendLog("[ERR] Masukkan Universe ID angka.")
            return
        }
        AppNotificationManager.shared.requestPermissionIfNeeded()
        bgGuard.begin(name: "AvatarR6Loop")
        isBusy = true
        defer {
            isBusy = false
            bgGuard.end()
        }

        for (idx, uid) in ids.enumerated() {
            do {
                if mode == 0 {
                    let av = try await engine.getAvatarType(universeId: uid, cookie: cookie)
                    appendLog("[Avatar \(uid)] \(av)")
                    AppNotificationManager.shared.postProcessNotification(
                        title: "Avatar R6 (\(idx + 1)/\(ids.count))",
                        body: "Universe \(uid): \(av)",
                        route: .avatarR6,
                        identifier: "avatar_loop_progress"
                    )
                } else {
                    let target = (mode == 1) ? "MorphToR6" : "PlayerChoice"
                    let av = try await engine.setAvatarType(universeId: uid, mode: target, cookie: cookie)
                    appendLog("[Avatar \(uid)] -> \(av)")
                    AppNotificationManager.shared.postProcessNotification(
                        title: "Avatar R6 (\(idx + 1)/\(ids.count))",
                        body: "Universe \(uid) -> \(av)",
                        route: .avatarR6,
                        identifier: "avatar_loop_progress"
                    )
                }
            } catch {
                appendLog("[Avatar \(uid)] Error: \(error.localizedDescription)")
            }
            if idx + 1 < ids.count {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        AppNotificationManager.shared.postProcessNotification(
            title: "Pengaturan Avatar Selesai",
            body: "Diproses \(ids.count) Universe ID.",
            route: .avatarR6,
            identifier: "avatar_loop_done",
            isFinal: true
        )
    }

    private func runUploadAssets() async {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            appendLog("[ERR] Isi API Key terlebih dahulu.")
            return
        }
        guard !selectedFileURLs.isEmpty else {
            appendLog("[ERR] Pilih file terlebih dahulu.")
            return
        }
        let ownerId = creatorTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ownerId.isEmpty else {
            appendLog("[ERR] Isi ID pemilik.")
            return
        }

        let cfg: (String, String, String)
        switch assetTypeIndex {
        case 0: cfg = ("Animation", "model/x-rbxm", "UPLOAD_ANIMASI")
        case 1: cfg = ("Model", "model/x-rbxm", "UPLOAD_MODEL")
        case 2: cfg = ("Audio", "audio/mpeg", "UPLOAD_AUDIO")
        default: cfg = ("Decal", "image/png", "UPLOAD_DECAL")
        }

        let delay = Int(uploadDelayText.trimmingCharacters(in: .whitespaces)) ?? 3
        AppNotificationManager.shared.requestPermissionIfNeeded()
        bgGuard.begin(name: "AssetUploadLoop")
        isBusy = true
        defer {
            isBusy = false
            bgGuard.end()
        }

        var reports: [UploadReportItem] = []
        for (i, url) in selectedFileURLs.enumerated() {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            let name = url.deletingPathExtension().lastPathComponent
            appendLog("[Upload \(i + 1)/\(selectedFileURLs.count)] \(url.lastPathComponent)")
            do {
                let id = try await engine.uploadAsset(
                    apiKey: apiKey,
                    fileURL: url,
                    assetType: cfg.0,
                    contentType: cfg.1,
                    displayName: name,
                    description: assetTypeIndex == 3 ? assetDesc : "",
                    creatorId: ownerId,
                    isGroup: creatorIsGroup
                )
                appendLog("  -> Asset ID: \(id)")
                reports.append(UploadReportItem(assetName: name, assetId: id))
                AppNotificationManager.shared.postProcessNotification(
                    title: "Upload Aset (\(i + 1)/\(selectedFileURLs.count))",
                    body: "\(name) -> ID \(id)",
                    route: .assetUploader,
                    identifier: "upload_loop_progress"
                )
            } catch {
                appendLog("  -> Gagal: \(error.localizedDescription)")
                reports.append(UploadReportItem(assetName: name, assetId: "FAILED"))
                AppNotificationManager.shared.postProcessNotification(
                    title: "Upload Aset (\(i + 1)/\(selectedFileURLs.count))",
                    body: "\(name) gagal: \(error.localizedDescription)",
                    route: .assetUploader,
                    identifier: "upload_loop_progress"
                )
            }
            if i + 1 < selectedFileURLs.count && delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
            }
        }

        if let rawReportURL = try? await engine.saveUploadReport(reports, folderName: cfg.2),
           let savedReport = try? persistResultIntoAppFolder(sourceURL: rawReportURL, folderName: cfg.2) {
            appendLog("Laporan tersimpan: \(storagePathPreview)/\(cfg.2)/\(savedReport.lastPathComponent)")
        }
        AppNotificationManager.shared.postProcessNotification(
            title: "Upload Aset Selesai",
            body: "\(reports.count) file diproses ke \(cfg.2).",
            route: .assetUploader,
            identifier: "upload_loop_done",
            isFinal: true
        )
    }

    private func runGrantPermissions() async {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            appendLog("[ERR] Isi API Key terlebih dahulu.")
            return
        }
        let subId = permSubjectId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !subId.isEmpty else {
            appendLog("[ERR] Masukkan Target ID.")
            return
        }
        let subjectType = (permSubjectIndex == 0) ? "Universe" : ((permSubjectIndex == 1) ? "User" : "Group")

        let rawNums = permIdsText.components(separatedBy: CharacterSet.decimalDigits.inverted)
        var seen = Set<Int>()
        var ids: [Int] = []
        for t in rawNums {
            if let n = Int(t), n > 0, !seen.contains(n) {
                seen.insert(n)
                ids.append(n)
            }
        }
        guard !ids.isEmpty else {
            appendLog("[ERR] Tidak ada Asset ID angka.")
            return
        }

        let batchSize = min(max(Int(permBatchText) ?? 15, 1), 100)
        let totalBatches = Int(ceil(Double(ids.count) / Double(batchSize)))
        AppNotificationManager.shared.requestPermissionIfNeeded()
        bgGuard.begin(name: "GrantPermissionsLoop")
        isBusy = true
        defer {
            isBusy = false
            bgGuard.end()
        }

        var okTotal = 0
        var failedAll: [Int] = []
        var bIdx = 0

        for start in stride(from: 0, to: ids.count, by: batchSize) {
            bIdx += 1
            let batch = Array(ids[start..<min(start + batchSize, ids.count)])
            appendLog("[Batch \(bIdx)/\(totalBatches)] \(batch.count) ID...")
            let res = await engine.grantPermissionsBatch(
                assetIds: batch,
                subjectType: subjectType,
                subjectId: subId,
                apiKey: apiKey,
                fallbackSingle: true
            )
            okTotal += res.okCount
            failedAll.append(contentsOf: res.failedIds)
            AppNotificationManager.shared.postProcessNotification(
                title: "Asset Permissions (\(bIdx)/\(totalBatches))",
                body: "Sukses \(okTotal)/\(ids.count) ID.",
                route: .assetPermissions,
                identifier: "perm_loop_progress"
            )
            if start + batchSize < ids.count {
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
        }

        if !failedAll.isEmpty,
           let rawFailURL = try? await engine.saveFailedPermissions(failedAll, subjectId: subId),
           let savedFail = try? persistResultIntoAppFolder(sourceURL: rawFailURL, folderName: "PERMISSIONS_FAILED") {
            appendLog("ID gagal disimpan: \(storagePathPreview)/PERMISSIONS_FAILED/\(savedFail.lastPathComponent)")
        }
        let summary = "Permission selesai: \(okTotal)/\(ids.count) sukses, \(failedAll.count) gagal."
        appendLog(summary)
        AppNotificationManager.shared.postProcessNotification(
            title: "Asset Permissions Selesai",
            body: summary,
            route: .assetPermissions,
            identifier: "perm_loop_done",
            isFinal: true
        )
    }

    private func runSpoofDownload() async {
        let targets = engine.parseSpoofTargets(rawText: spoofInputText, isRbxml: spoofIsRbxml)
        guard !targets.isEmpty else {
            appendLog("[ERR] Tidak ada target ID valid.")
            return
        }

        let subFolder = spoofIsRbxml ? "SPOOF_ANIMASI" : "SPOOF_AUDIO"
        _ = try? AppStorageLayout.folderURL(subFolder)

        AppNotificationManager.shared.requestPermissionIfNeeded()
        bgGuard.begin(name: "SpoofDownloadLoop")
        isBusy = true
        defer {
            isBusy = false
            bgGuard.end()
        }

        AppNotificationManager.shared.postProcessNotification(
            title: "Downloader Spoof",
            body: "Memulai proses \(targets.count) target ke \(subFolder)...",
            route: .spoofDownloader,
            identifier: "spoof_loop_progress",
            isFinal: false
        )

        let sid = await engine.initSpoofSession()
        appendLog("Session Spoof: \(sid) | Target: \(targets.count) -> \(storagePathPreview)/\(subFolder)")

        var ok = 0
        var fail = 0
        for (idx, item) in targets.enumerated() {
            appendLog("[\(idx + 1)/\(targets.count)] ID \(item.id)")
            AppNotificationManager.shared.postProcessNotification(
                title: "Downloader Spoof (\(idx + 1)/\(targets.count))",
                body: "Memproses ID \(item.id)...",
                route: .spoofDownloader,
                identifier: "spoof_loop_progress",
                isFinal: false
            )

            if let details = await engine.fetchAssetDetails(assetId: item.id),
               !spoofIsRbxml,
               let typeId = details.AssetTypeId,
               typeId != 3 {
                fail += 1
                appendLog("  -> Bukan Audio (AssetTypeId: \(typeId))")
                AppNotificationManager.shared.postProcessNotification(
                    title: "Downloader Spoof (\(idx + 1)/\(targets.count))",
                    body: "ID \(item.id) bukan Audio.",
                    route: .spoofDownloader,
                    identifier: "spoof_loop_progress",
                    isFinal: false
                )
                continue
            }

            do {
                let rawSaved = try await engine.downloadSpoofItem(target: item, isRbxml: spoofIsRbxml, sessionId: sid)
                let finalURL = try persistResultIntoAppFolder(sourceURL: rawSaved, folderName: subFolder)
                ok += 1
                appendLog("  -> Tersimpan: \(storagePathPreview)/\(subFolder)/\(finalURL.lastPathComponent)")
                AppNotificationManager.shared.postProcessNotification(
                    title: "Downloader Spoof (\(idx + 1)/\(targets.count))",
                    body: "Tersimpan \(finalURL.lastPathComponent)",
                    route: .spoofDownloader,
                    identifier: "spoof_loop_progress",
                    isFinal: false
                )
            } catch {
                fail += 1
                appendLog("  -> Gagal: \(error.localizedDescription)")
                AppNotificationManager.shared.postProcessNotification(
                    title: "Downloader Spoof (\(idx + 1)/\(targets.count))",
                    body: "ID \(item.id) gagal: \(error.localizedDescription)",
                    route: .spoofDownloader,
                    identifier: "spoof_loop_progress",
                    isFinal: false
                )
            }
        }

        spoofSummary = "Selesai: \(ok) berhasil, \(fail) gagal (\(storagePathPreview)/\(subFolder))"
        appendLog(spoofSummary)
        AppNotificationManager.shared.postProcessNotification(
            title: "Downloader Spoof Selesai",
            body: spoofSummary,
            route: .spoofDownloader,
            identifier: "spoof_loop_done",
            isFinal: true
        )
    }
}

private extension View {
    @ViewBuilder
    func hideScrollContentBackground() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }
}
