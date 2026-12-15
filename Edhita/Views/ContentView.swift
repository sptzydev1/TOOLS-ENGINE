import SwiftUI
import UniformTypeIdentifiers

private enum EngineTheme {
    static let darkCanvas = Color(red: 0.04, green: 0.05, blue: 0.08)
    static let cardWhite = Color.white
    static let softSurface = Color(red: 0.95, green: 0.97, blue: 0.99)
    static let inkDark = Color(red: 0.06, green: 0.09, blue: 0.16)
    static let inkMuted = Color(red: 0.39, green: 0.45, blue: 0.55)
    static let borderLine = Color(red: 0.87, green: 0.90, blue: 0.94)
    static let cyanAcc = Color(red: 0.02, green: 0.56, blue: 0.78)
    static let purpleAcc = Color(red: 0.42, green: 0.24, blue: 0.85)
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
        case .spoofDownloader: return "Unduh audio (.mp3) & RBXM (.rbxm) ke folder Documents/SPOOF"
        case .assetPermissions: return "Grant akses Use batch dengan retry & fallback satuan"
        case .voiceManager: return "Cek, aktifkan, atau nonaktifkan Voice Chat Universe"
        case .avatarR6: return "Cek atau ubah mode avatar MorphToR6 / PlayerChoice"
        case .credentialsLog: return "Kelola .ROBLOSECURITY, API Key & pantau log eksekusi"
        }
    }

    var iconName: String {
        switch self {
        case .searchUser: return "person.crop.circle.badge.magnifyingglass"
        case .placeCreator: return "plus.rectangle.on.folder"
        case .assetUploader: return "square.and.arrow.up"
        case .spoofDownloader: return "arrow.down.circle.fill"
        case .assetPermissions: return "checkmark.shield.fill"
        case .voiceManager: return "waveform.circle.fill"
        case .avatarR6: return "figure.stand"
        case .credentialsLog: return "key.horizontal.fill"
        }
    }
}

struct RootContainerView: View {
    @State private var showSplash = true

    var body: some View {
        ZStack {
            EngineTheme.darkCanvas.ignoresSafeArea()

            if showSplash {
                SplashScreenView()
                    .transition(.opacity)
            } else {
                MainEngineTabView()
                    .transition(.opacity)
            }
        }
        .task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            withAnimation(.easeInOut(duration: 0.35)) {
                showSplash = false
            }
        }
    }
}

struct SplashScreenView: View {
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(EngineTheme.cyanAcc.opacity(0.22))
                    .frame(width: 112, height: 112)
                    .scaleEffect(pulse ? 1.08 : 0.95)

                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(24)
                    .background(
                        LinearGradient(
                            colors: [EngineTheme.cyanAcc, EngineTheme.purpleAcc],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 26))
            }

            Text("TOOLS ENGINE")
                .font(.title.bold())
                .tracking(1.5)
                .foregroundStyle(.white)

            Text("Roblox Developer Suite • iOS")
                .font(.subheadline)
                .foregroundStyle(.cyan)

            Text("by ikyy")
                .font(.caption.italic())
                .foregroundStyle(.white.opacity(0.75))
                .padding(.top, 4)

            ProgressView()
                .tint(.cyan)
                .padding(.top, 12)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

struct MainEngineTabView: View {
    private let engine = RobloxEngine()

    @State private var cookie: String = KeychainStore.load(key: "roblox_cookie")
    @State private var apiKey: String = KeychainStore.load(key: "roblox_apikey")
    @State private var cookieStatus: String = "Belum dicek"
    @State private var apiKeyStatus: String = "Belum dicek"

    @State private var isBusy = false
    @State private var logs: [String] = []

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
        TabView {
            homeNavigationStack
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }

            aboutNavigationStack
                .tabItem {
                    Label("About", systemImage: "info.circle.fill")
                }
        }
        .accentColor(.cyan)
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

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        bannerCard

                        Text("Pilih Halaman Fitur")
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                            .padding(.top, 2)

                        ForEach(ToolFeatureRoute.allCases) { route in
                            NavigationLink(
                                destination: featureDetailPage(for: route)
                            ) {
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
            .applyDarkNavBar()
        }
        .navigationViewStyle(.stack)
    }

    private var bannerCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("TOOLS ENGINE")
                    .font(.title3.bold())
                    .foregroundStyle(EngineTheme.inkDark)
                Spacer()
                if isBusy {
                    ProgressView()
                        .tint(EngineTheme.cyanAcc)
                }
            }
            Text("Pilih salah satu fitur di bawah untuk masuk ke halaman fitur. Gunakan tombol Back di pojok kiri atas untuk kembali ke Home.")
                .font(.caption)
                .foregroundStyle(EngineTheme.inkMuted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EngineTheme.cardWhite)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(EngineTheme.borderLine))
    }

    private func featureTile(_ route: ToolFeatureRoute) -> some View {
        HStack(spacing: 12) {
            Image(systemName: route.iconName)
                .font(.title3)
                .foregroundStyle(EngineTheme.cyanAcc)
                .frame(width: 42, height: 42)
                .background(EngineTheme.softSurface)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 3) {
                Text(route.rawValue)
                    .font(.subheadline.bold())
                    .foregroundStyle(EngineTheme.inkDark)
                Text(route.subtitle)
                    .font(.caption)
                    .foregroundStyle(EngineTheme.inkMuted)
                    .lineLimit(2)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(EngineTheme.inkMuted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EngineTheme.cardWhite)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(EngineTheme.borderLine))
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
        .applyDarkNavBar()
    }

    private var searchUserPage: some View {
        whitePageCard(title: "Search User", subtitle: "Cari profil berdasarkan Username atau User ID") {
            TextField("Username atau User ID", text: $searchQuery)
                .textFieldStyle(.roundedBorder)
                .foregroundStyle(EngineTheme.inkDark)

            Button {
                Task { await runSearchUser() }
            } label: {
                Text("Cari User")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(EngineTheme.cyanAcc)
            .disabled(isBusy)

            if !searchOutput.isEmpty {
                Text(searchOutput)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(EngineTheme.inkDark)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(EngineTheme.softSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var placeCreatorPage: some View {
        whitePageCard(title: "Pembuat Place", subtitle: "Buat place untuk akun pribadi atau komunitas") {
            Picker("Tipe Kepemilikan", selection: $ownerIsGroup) {
                Text("Akun Pribadi").tag(false)
                Text("Komunitas (ID)").tag(true)
            }
            .pickerStyle(.segmented)

            if ownerIsGroup {
                TextField("Komunitas ID", text: $groupIdInput)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(EngineTheme.inkDark)
            }

            Picker("Template Place", selection: $templateChoice) {
                Text("Baseplate").tag(0)
                Text("Flat Terrain").tag(1)
                Text("Obby").tag(2)
                Text("Custom ID").tag(3)
            }
            .pickerStyle(.segmented)

            if templateChoice == 3 {
                TextField("Custom Place ID", text: $customPlaceId)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(EngineTheme.inkDark)
            }

            HStack(spacing: 10) {
                TextField("Jumlah", text: $placeCountText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(EngineTheme.inkDark)
                TextField("Jeda (detik)", text: $placeDelayText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(EngineTheme.inkDark)
            }

            Button {
                Task { await runPlaceCreator() }
            } label: {
                Text("Buat Place")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(EngineTheme.purpleAcc)
            .disabled(isBusy)
        }
    }

    private var assetUploaderPage: some View {
        whitePageCard(title: "Pengunggah File Aset", subtitle: "Unggah animasi, model, audio, atau decal via Open Cloud") {
            Picker("Tipe Aset", selection: $assetTypeIndex) {
                Text("Anim").tag(0)
                Text("Model").tag(1)
                Text("Audio").tag(2)
                Text("Decal").tag(3)
            }
            .pickerStyle(.segmented)

            Picker("Pemilik", selection: $creatorIsGroup) {
                Text("User").tag(false)
                Text("Group").tag(true)
            }
            .pickerStyle(.segmented)

            TextField(creatorIsGroup ? "Group ID Pemilik" : "User ID / Username Pemilik", text: $creatorTarget)
                .textFieldStyle(.roundedBorder)
                .foregroundStyle(EngineTheme.inkDark)

            if assetTypeIndex == 3 {
                TextField("Deskripsi Decal", text: $assetDesc)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(EngineTheme.inkDark)
            } else {
                TextField("Jeda upload antar file (detik)", text: $uploadDelayText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(EngineTheme.inkDark)
            }

            HStack {
                Button("Pilih File dari Files") {
                    showFilePicker = true
                }
                .buttonStyle(.bordered)
                .tint(EngineTheme.cyanAcc)

                Spacer()
                Text("\(selectedFileURLs.count) file")
                    .font(.caption.bold())
                    .foregroundStyle(EngineTheme.inkMuted)
            }

            Button {
                Task { await runUploadAssets() }
            } label: {
                Text("Mulai Upload")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(EngineTheme.purpleAcc)
            .disabled(isBusy)
        }
    }

    private var spoofDownloaderPage: some View {
        whitePageCard(title: "Downloader Spoof", subtitle: "Simpan hasil ke folder Documents/SPOOF di iPhone") {
            Picker("Target", selection: $spoofIsRbxml) {
                Text("Audio (.mp3)").tag(false)
                Text("RBXM (.rbxm)").tag(true)
            }
            .pickerStyle(.segmented)

            TextEditor(text: $spoofInputText)
                .frame(height: 110)
                .foregroundStyle(EngineTheme.inkDark)
                .hideScrollContentBackground()
                .background(EngineTheme.softSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(EngineTheme.borderLine))

            Button {
                Task { await runSpoofDownload() }
            } label: {
                Text("Jalankan Downloader Spoof")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(EngineTheme.cyanAcc)
            .disabled(isBusy)

            if !spoofSummary.isEmpty {
                Text(spoofSummary)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(EngineTheme.inkDark)
            }
        }
    }

    private var assetPermissionsPage: some View {
        whitePageCard(title: "Asset Permissions", subtitle: "Berikan akses Use massal ke Universe, User, atau Group") {
            Picker("Tipe Target", selection: $permSubjectIndex) {
                Text("Universe").tag(0)
                Text("User").tag(1)
                Text("Group").tag(2)
            }
            .pickerStyle(.segmented)

            HStack(spacing: 8) {
                TextField("Target ID", text: $permSubjectId)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(EngineTheme.inkDark)
                TextField("Batch (15)", text: $permBatchText)
                    .keyboardType(.numberPad)
                    .frame(width: 95)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(EngineTheme.inkDark)
            }

            TextEditor(text: $permIdsText)
                .frame(height: 85)
                .foregroundStyle(EngineTheme.inkDark)
                .hideScrollContentBackground()
                .background(EngineTheme.softSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(EngineTheme.borderLine))

            Button {
                Task { await runGrantPermissions() }
            } label: {
                Text("Grant Permissions")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(EngineTheme.purpleAcc)
            .disabled(isBusy)
        }
    }

    private var voiceManagerPage: some View {
        whitePageCard(title: "Voice Chat Universe", subtitle: "Cek, aktifkan, atau nonaktifkan Voice Chat (pisah koma ID)") {
            TextField("Universe ID (contoh: 12345,67890)", text: $universeIdsText)
                .keyboardType(.numbersAndPunctuation)
                .textFieldStyle(.roundedBorder)
                .foregroundStyle(EngineTheme.inkDark)

            Button("Cek Status Voice") { Task { await runVoice(mode: 0) } }
                .buttonStyle(.bordered)
                .tint(EngineTheme.cyanAcc)
                .frame(maxWidth: .infinity)
                .disabled(isBusy)

            HStack(spacing: 8) {
                Button("Aktifkan Voice") { Task { await runVoice(mode: 1) } }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .frame(maxWidth: .infinity)

                Button("Nonaktifkan Voice") { Task { await runVoice(mode: 2) } }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .frame(maxWidth: .infinity)
            }
            .disabled(isBusy)
        }
    }

    private var avatarR6Page: some View {
        whitePageCard(title: "Pengaturan Avatar R6", subtitle: "Cek atau atur MorphToR6 / PlayerChoice (pisah koma ID)") {
            TextField("Universe ID (contoh: 12345,67890)", text: $universeIdsText)
                .keyboardType(.numbersAndPunctuation)
                .textFieldStyle(.roundedBorder)
                .foregroundStyle(EngineTheme.inkDark)

            Button("Cek Status Avatar") { Task { await runAvatarR6(mode: 0) } }
                .buttonStyle(.bordered)
                .tint(EngineTheme.cyanAcc)
                .frame(maxWidth: .infinity)
                .disabled(isBusy)

            HStack(spacing: 8) {
                Button("R6 ON (MorphToR6)") { Task { await runAvatarR6(mode: 1) } }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .frame(maxWidth: .infinity)

                Button("R6 OFF (PlayerChoice)") { Task { await runAvatarR6(mode: 2) } }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .frame(maxWidth: .infinity)
            }
            .disabled(isBusy)
        }
    }

    private var credentialsLogPage: some View {
        VStack(spacing: 14) {
            whitePageCard(title: "Kredensial (Keychain)", subtitle: "Simpan .ROBLOSECURITY dan Open Cloud API Key") {
                SecureField("Cookie .ROBLOSECURITY", text: $cookie)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(EngineTheme.inkDark)
                    .onChange(of: cookie) { v in
                        KeychainStore.save(key: "roblox_cookie", value: v)
                    }

                HStack {
                    Button("Cek Cookie") { Task { await checkCookie() } }
                        .buttonStyle(.borderedProminent)
                        .tint(EngineTheme.cyanAcc)
                    Text(cookieStatus)
                        .font(.caption)
                        .foregroundStyle(EngineTheme.inkMuted)
                }

                Divider()

                SecureField("API Key (x-api-key)", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
                    .foregroundStyle(EngineTheme.inkDark)
                    .onChange(of: apiKey) { v in
                        KeychainStore.save(key: "roblox_apikey", value: v)
                    }

                HStack {
                    Button("Cek API Key") { Task { await checkApiKey() } }
                        .buttonStyle(.borderedProminent)
                        .tint(EngineTheme.purpleAcc)
                    Text(apiKeyStatus)
                        .font(.caption)
                        .foregroundStyle(EngineTheme.inkMuted)
                }
            }

            whitePageCard(title: "Log Proses", subtitle: "\(logs.count) entri tercatat") {
                HStack {
                    Spacer()
                    Button("Bersihkan Log") { logs.removeAll() }
                        .font(.caption.bold())
                        .foregroundStyle(.red)
                }
                if logs.isEmpty {
                    Text("Belum ada log.")
                        .font(.caption)
                        .foregroundStyle(EngineTheme.inkMuted)
                } else {
                    ForEach(Array(logs.reversed().enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(EngineTheme.inkDark)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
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
                        whitePageCard(title: "Tentang Aplikasi", subtitle: "TOOLS ENGINE • iOS SwiftUI") {
                            Text("TOOLS ENGINE adalah aplikasi manajemen dan utilitas pengembang Roblox untuk iOS yang menyatukan alur pengelolaan place, aset, permission, pemeriksaan user, pengaturan universe, dan downloader spoof dalam satu antarmuka terstruktur.")
                                .font(.caption)
                                .foregroundStyle(EngineTheme.inkDark)
                        }

                        whitePageCard(title: "Daftar Fitur Utama", subtitle: "Seluruh fitur yang tersedia di halaman Home") {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(ToolFeatureRoute.allCases) { item in
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(EngineTheme.cyanAcc)
                                            .padding(.top, 2)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.rawValue)
                                                .font(.caption.bold())
                                                .foregroundStyle(EngineTheme.inkDark)
                                            Text(item.subtitle)
                                                .font(.caption2)
                                                .foregroundStyle(EngineTheme.inkMuted)
                                        }
                                    }
                                }
                            }
                        }

                        whitePageCard(title: "Copyright & Lisensi", subtitle: "Informasi hak cipta") {
                            Text("Copyright © 2026 by ikyy")
                                .font(.subheadline.bold())
                                .foregroundStyle(EngineTheme.inkDark)
                            Text("Dibangun untuk alur kerja mobile iOS (SwiftUI + GitHub Actions).")
                                .font(.caption)
                                .foregroundStyle(EngineTheme.inkMuted)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .applyDarkNavBar()
        }
        .navigationViewStyle(.stack)
    }

    private func whitePageCard<Content: View>(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline.bold())
                    .foregroundStyle(EngineTheme.inkDark)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(EngineTheme.inkMuted)
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EngineTheme.cardWhite)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(EngineTheme.borderLine))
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
            cookieStatus = "✔ \(u.name) (\(u.id))"
            appendLog("[OK] Cookie valid: \(u.name)")
        } catch {
            cookieStatus = "✖ Gagal"
            appendLog("[ERR] Cookie: \(error.localizedDescription)")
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

        isBusy = true
        defer { isBusy = false }

        var ok = 0
        for i in 1...count {
            do {
                let created = try await engine.createUniverse(cookie: cookie, templatePlaceId: tplId, groupId: gid)
                ok += 1
                appendLog("[Place \(i)/\(count)] OK -> PlaceID: \(created.placeId), UniverseID: \(created.universeId)")
            } catch {
                appendLog("[Place \(i)/\(count)] Gagal -> \(error.localizedDescription)")
            }
            if i < count && delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
            }
        }
        appendLog("Selesai buat place: \(ok)/\(count).")
    }

    private func runVoice(mode: Int) async {
        let ids = parseIds(universeIdsText)
        guard !ids.isEmpty else {
            appendLog("[ERR] Masukkan Universe ID angka.")
            return
        }
        isBusy = true
        defer { isBusy = false }

        for (idx, uid) in ids.enumerated() {
            do {
                if mode == 0 {
                    let active = try await engine.getVoiceEnabled(universeId: uid, cookie: cookie)
                    appendLog("[Voice \(uid)] \(active ? "AKTIF (ON)" : "NONAKTIF (OFF)")")
                } else {
                    let enable = (mode == 1)
                    let active = try await engine.setVoiceEnabled(universeId: uid, enabled: enable, cookie: cookie)
                    appendLog("[Voice \(uid)] -> \(active ? "AKTIF (ON)" : "NONAKTIF (OFF)")")
                }
            } catch {
                appendLog("[Voice \(uid)] Error: \(error.localizedDescription)")
            }
            if idx + 1 < ids.count {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func runAvatarR6(mode: Int) async {
        let ids = parseIds(universeIdsText)
        guard !ids.isEmpty else {
            appendLog("[ERR] Masukkan Universe ID angka.")
            return
        }
        isBusy = true
        defer { isBusy = false }

        for (idx, uid) in ids.enumerated() {
            do {
                if mode == 0 {
                    let av = try await engine.getAvatarType(universeId: uid, cookie: cookie)
                    appendLog("[Avatar \(uid)] \(av)")
                } else {
                    let target = (mode == 1) ? "MorphToR6" : "PlayerChoice"
                    let av = try await engine.setAvatarType(universeId: uid, mode: target, cookie: cookie)
                    appendLog("[Avatar \(uid)] -> \(av)")
                }
            } catch {
                appendLog("[Avatar \(uid)] Error: \(error.localizedDescription)")
            }
            if idx + 1 < ids.count {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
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
        case 0: cfg = ("Animation", "model/x-rbxm", "hasiluploadanimasi")
        case 1: cfg = ("Model", "model/x-rbxm", "hasiluploadmodel")
        case 2: cfg = ("Audio", "audio/mpeg", "hasiluploadaudio")
        default: cfg = ("Decal", "image/png", "hasiluploaddecal")
        }

        let delay = Int(uploadDelayText.trimmingCharacters(in: .whitespaces)) ?? 3
        isBusy = true
        defer { isBusy = false }

        var reports: [UploadReportItem] = []
        for (i, url) in selectedFileURLs.enumerated() {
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
            } catch {
                appendLog("  -> Gagal: \(error.localizedDescription)")
                reports.append(UploadReportItem(assetName: name, assetId: "FAILED"))
            }
            if i + 1 < selectedFileURLs.count && delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
            }
        }

        if let reportURL = try? await engine.saveUploadReport(reports, folderName: cfg.2) {
            appendLog("Laporan JSON: \(reportURL.lastPathComponent)")
        }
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
        isBusy = true
        defer { isBusy = false }

        var okTotal = 0
        var failedAll: [Int] = []
        var bIdx = 0

        for start in stride(from: 0, to: ids.count, by: batchSize) {
            bIdx += 1
            let batch = Array(ids[start..<min(start + batchSize, ids.count)])
            appendLog("[Batch \(bIdx)] \(batch.count) ID...")
            let res = await engine.grantPermissionsBatch(
                assetIds: batch,
                subjectType: subjectType,
                subjectId: subId,
                apiKey: apiKey,
                fallbackSingle: true
            )
            okTotal += res.okCount
            failedAll.append(contentsOf: res.failedIds)
            if start + batchSize < ids.count {
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
        }

        if !failedAll.isEmpty, let failURL = try? await engine.saveFailedPermissions(failedAll, subjectId: subId) {
            appendLog("ID gagal disimpan: \(failURL.lastPathComponent)")
        }
        appendLog("Permission selesai: \(okTotal)/\(ids.count) sukses, \(failedAll.count) gagal.")
    }

    private func runSpoofDownload() async {
        let targets = engine.parseSpoofTargets(rawText: spoofInputText, isRbxml: spoofIsRbxml)
        guard !targets.isEmpty else {
            appendLog("[ERR] Tidak ada target ID valid.")
            return
        }

        isBusy = true
        defer { isBusy = false }

        let sid = await engine.initSpoofSession()
        appendLog("Session Spoof: \(sid) | Target: \(targets.count)")

        var ok = 0
        var fail = 0
        for (idx, item) in targets.enumerated() {
            appendLog("[\(idx + 1)/\(targets.count)] ID \(item.id)")
            if let details = await engine.fetchAssetDetails(assetId: item.id),
               !spoofIsRbxml,
               let typeId = details.AssetTypeId,
               typeId != 3 {
                fail += 1
                appendLog("  -> Bukan Audio (AssetTypeId: \(typeId))")
                continue
            }

            do {
                let saved = try await engine.downloadSpoofItem(target: item, isRbxml: spoofIsRbxml, sessionId: sid)
                ok += 1
                appendLog("  -> Tersimpan: \(saved.lastPathComponent)")
            } catch {
                fail += 1
                appendLog("  -> Gagal: \(error.localizedDescription)")
            }
        }

        spoofSummary = "Selesai: \(ok) berhasil, \(fail) gagal (Documents/SPOOF)"
        appendLog(spoofSummary)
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

    @ViewBuilder
    func applyDarkNavBar() -> some View {
        if #available(iOS 16.0, *) {
            self.toolbarColorScheme(.dark, for: .navigationBar)
        } else {
            self
        }
    }
}
