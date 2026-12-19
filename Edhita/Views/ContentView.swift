import SwiftUI
import UniformTypeIdentifiers
import AVFoundation

struct RootContainerView: View {
    @State private var showSplash = true

    var body: some View {
        ZStack {
            KyyTheme.background.ignoresSafeArea()
            if showSplash {
                KyySplashView()
                    .transition(.opacity)
            } else {
                KyyMainView()
                    .transition(.opacity)
            }
        }
        .task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            withAnimation(.easeInOut(duration: 0.35)) {
                showSplash = false
            }
        }
    }
}

private struct KyySplashView: View {
    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(KyyTheme.ink)
                    .frame(width: 88, height: 88)
                Image(systemName: "wave.3.right")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundColor(.white)
            }
            Text("KYY SOSIAL")
                .font(.title.bold())
                .tracking(2)
                .foregroundColor(KyyTheme.ink)
            Text("Berbagi File • Obrolan • Call Tanpa Internet")
                .font(.caption.weight(.medium))
                .foregroundColor(KyyTheme.muted)
            ProgressView()
                .tint(KyyTheme.ink)
                .padding(.top, 10)
        }
    }
}

private struct KyyMainView: View {
    @StateObject private var p2p = KyyP2PManager()

    @State private var selectedTab: KyyTab = .home
    @State private var deviceName: String = UserDefaults.standard.string(forKey: "kyy_device_name") ?? "iPhone KYY"
    @State private var profileImageData: Data? = KyyStorage.loadProfileImage()
    @State private var profileSavedNotice = ""
    @State private var networkError: String?

    @State private var activePeerId = ""

    @State private var messages: [ChatMessage] = KyyStorage.loadJSON([ChatMessage].self, file: "messages.json", fallback: [])
    @State private var callHistory: [CallRecord] = KyyStorage.loadJSON([CallRecord].self, file: "calls.json", fallback: [])
    @State private var transfers: [TransferTask] = []

    @State private var draftMessage = ""
    @State private var replyingTo: ChatMessage? = nil
    @State private var incomingCallPeer: LocalPeer? = nil
    @State private var activeCallPeer: LocalPeer? = nil

    @State private var showFileImporter = false
    @State private var showProfilePicker = false
    @State private var showMediaPicker = false

    @State private var audioRecorder: AVAudioRecorder?
    @State private var audioPlayer: AVAudioPlayer?
    @State private var isRecording = false
    @State private var currentVoiceURL: URL?

    private var peers: [LocalPeer] {
        p2p.discoveredPeers
    }

    private var activePeer: LocalPeer? {
        peers.first(where: { $0.id == activePeerId }) ?? peers.first
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar

            Divider().background(KyyTheme.border)

            if let networkError {
                HStack {
                    Text(networkError)
                        .font(.caption)
                        .foregroundColor(KyyTheme.danger)
                    Spacer()
                    Button("Tutup") { self.networkError = nil }
                        .font(.caption.bold())
                        .foregroundColor(KyyTheme.danger)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(KyyTheme.surface)
            }

            Group {
                switch selectedTab {
                case .home:
                    homeGuideView
                case .share:
                    shareLocalSendView
                case .profile:
                    profileView
                case .chat:
                    chatView
                case .logout:
                    logoutView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KyyTheme.background)

            Divider().background(KyyTheme.border)

            bottomNavBar
        }
        .onAppear {
            if UserDefaults.standard.string(forKey: "kyy_device_name") == nil {
                deviceName = UIDevice.current.name
            }
            p2p.onMessageReceived = { packet, fileURL in
                let peer = p2p.discoveredPeers.first(where: { $0.name == packet.sender })
                let message = ChatMessage(
                    id: UUID(uuidString: packet.id) ?? UUID(),
                    peerId: peer?.id ?? packet.sender,
                    senderName: packet.sender,
                    isMe: false,
                    kind: packet.fileName == nil ? .text : .media,
                    text: packet.text,
                    filePath: fileURL?.path,
                    durationSec: nil,
                    replyToId: nil,
                    replyPreview: packet.replyPreview,
                    timestamp: Date(timeIntervalSince1970: Double(packet.timestampMillis) / 1000)
                )
                messages.append(message)
                KyyStorage.saveJSON(messages, file: "messages.json")
                if activePeerId.isEmpty, let peer {
                    activePeerId = peer.id
                }
                KyyNotificationManager.shared.postMessageNotif(
                    peerId: message.peerId,
                    sender: packet.sender,
                    text: packet.fileName.map { "File diterima: \($0)" } ?? packet.text
                )
            }
            p2p.onError = { message in
                Task { @MainActor in networkError = message }
            }
            p2p.start(deviceName: deviceName)
            KyyNotificationManager.shared.onOpenTab = { tab in
                selectedTab = tab
            }
            KyyNotificationManager.shared.onReplyMessage = { peerId, text in
                sendMessage(peerId: peerId, kind: .text, text: text, filePath: nil, duration: nil)
            }
            KyyNotificationManager.shared.onCallAction = { peerId, accepted in
                handleCallResponse(peerId: peerId, accepted: accepted)
            }
            KyyNotificationManager.shared.flushPendingTab()
        }
        .onDisappear {
            p2p.stop()
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                for url in urls {
                    let scoped = url.startAccessingSecurityScopedResource()
                    let dest = KyyStorage.subfolder("MEDIA").appendingPathComponent(
                        "\(UUID().uuidString)-\(url.lastPathComponent)"
                    )
                    do {
                        if FileManager.default.fileExists(atPath: dest.path) {
                            try FileManager.default.removeItem(at: dest)
                        }
                        try FileManager.default.copyItem(at: url, to: dest)
                        if scoped { url.stopAccessingSecurityScopedResource() }
                    } catch {
                        if scoped { url.stopAccessingSecurityScopedResource() }
                        networkError = "File tidak dapat disiapkan: \(error.localizedDescription)"
                        continue
                    }
                    guard let peer = activePeer else {
                        networkError = "Tidak ada perangkat yang terhubung di jaringan lokal."
                        continue
                    }
                    startTransfer(fileURL: dest, fileName: url.lastPathComponent, peer: peer)
                }
            }
        }
        .fileImporter(
            isPresented: $showProfilePicker,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                let scoped = first.startAccessingSecurityScopedResource()
                defer { if scoped { first.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: first), KyyStorage.saveProfileImage(data) != nil {
                    profileImageData = data
                    profileSavedNotice = "Foto profil tersimpan ke KYY-SOSIAL/PROFILE."
                }
            }
        }
        .fileImporter(
            isPresented: $showMediaPicker,
            allowedContentTypes: [.image, .movie, .audio],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                let scoped = first.startAccessingSecurityScopedResource()
                defer { if scoped { first.stopAccessingSecurityScopedResource() } }
                let dest = KyyStorage.subfolder("MEDIA").appendingPathComponent(
                    "\(UUID().uuidString)-\(first.lastPathComponent)"
                )
                do {
                    if FileManager.default.fileExists(atPath: dest.path) {
                        try FileManager.default.removeItem(at: dest)
                    }
                    try FileManager.default.copyItem(at: first, to: dest)
                    sendMessage(peerId: activePeer?.id ?? "", kind: .media, text: first.lastPathComponent, filePath: dest.path, duration: nil)
                } catch {
                    networkError = "Media tidak dapat disiapkan: \(error.localizedDescription)"
                }
            }
        }
        .alert("Panggilan Masuk", isPresented: Binding(get: { incomingCallPeer != nil }, set: { if !$0 { incomingCallPeer = nil } })) {
            Button("Terima") {
                if let peer = incomingCallPeer {
                    handleCallResponse(peerId: peer.id, accepted: true)
                }
            }
            Button("Tolak", role: .destructive) {
                if let peer = incomingCallPeer {
                    handleCallResponse(peerId: peer.id, accepted: false)
                }
            }
        } message: {
            Text("\(incomingCallPeer?.name ?? "Perangkat") sedang memanggil...")
        }
    }

    // MARK: - Top Header Bar

    private var topHeaderBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("KYY SOSIAL")
                    .font(.headline.bold())
                    .foregroundColor(KyyTheme.ink)
                Text(selectedTab.rawValue)
                    .font(.caption)
                    .foregroundColor(KyyTheme.muted)
            }

            Spacer()

            Button {
                selectedTab = .profile
            } label: {
                HStack(spacing: 8) {
                    Text(deviceName)
                        .font(.caption.bold())
                        .foregroundColor(KyyTheme.ink)
                        .lineLimit(1)
                    Image(systemName: DeviceBrand.ios.systemIcon)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 32, height: 32)
                        .background(KyyTheme.ink)
                        .clipShape(Circle())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(KyyTheme.background)
    }

    // MARK: - Bottom Navigation Bar

    private var bottomNavBar: some View {
        HStack {
            navButton(.share, icon: "paperplane.fill")
            navButton(.profile, icon: "person.fill")
            navButton(.chat, icon: "bubble.left.and.bubble.right.fill")
            navButton(.logout, icon: "rectangle.portrait.and.arrow.right")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .background(KyyTheme.background)
    }

    private func navButton(_ tab: KyyTab, icon: String) -> some View {
        let active = (selectedTab == tab)
        return Button {
            selectedTab = tab
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                Text(tab.rawValue)
                    .font(.caption2.bold())
            }
            .foregroundColor(active ? KyyTheme.ink : KyyTheme.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(active ? KyyTheme.surface : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    // MARK: - Home

    private var homeGuideView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                card {
                    Text("Cara Penggunaan KYY SOSIAL")
                        .font(.headline.bold())
                        .foregroundColor(KyyTheme.ink)
                    Text("1. Hubungkan iPhone dan Android ke Wi-Fi atau Hotspot yang sama (tanpa internet).")
                    Text("2. Buka tab Share untuk memilih file dan mengirim ke perangkat sekitar seperti LocalSend.")
                    Text("3. Buka tab Obrolan untuk kirim pesan, balas (reply), voice note, media, dan panggilan.")
                    Text("4. Ketuk ikon Apple di kanan atas atau tab Profile untuk mengganti nama perangkat dan foto profil.")
                }
                .font(.caption)
                .foregroundColor(KyyTheme.muted)

                card {
                    Text("Lokasi Penyimpanan Lokal")
                        .font(.subheadline.bold())
                        .foregroundColor(KyyTheme.ink)
                    Text("Di iPhone Saya/KYY-SOSIAL/")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(KyyTheme.ink)
                }
            }
            .padding(16)
        }
    }

    // MARK: - Share

    private var shareLocalSendView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                card {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Perangkat Sekitar")
                                .font(.subheadline.bold())
                                .foregroundColor(KyyTheme.ink)
                            Text("Folder: Di iPhone Saya/KYY-SOSIAL/RECEIVED_FILES")
                                .font(.caption2)
                                .foregroundColor(KyyTheme.muted)
                        }
                        Spacer()
                        Button {
                            showFileImporter = true
                        } label: {
                            Label("Pilih File", systemImage: "plus")
                                .font(.caption.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(KyyTheme.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .disabled(activePeer == nil)
                    }

                    if peers.isEmpty {
                        Text("Belum ada perangkat di jaringan lokal. Pastikan iPhone dan Android memakai Wi-Fi atau hotspot yang sama.")
                            .font(.caption)
                            .foregroundColor(KyyTheme.muted)
                            .padding(.vertical, 8)
                    }

                    ForEach(peers) { peer in
                        Button {
                            activePeerId = peer.id
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: peer.brand.systemIcon)
                                    .font(.title3)
                                    .foregroundColor(.white)
                                    .frame(width: 40, height: 40)
                                    .background(activePeer?.id == peer.id ? KyyTheme.ink : KyyTheme.muted)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(peer.name)
                                        .font(.subheadline.bold())
                                        .foregroundColor(KyyTheme.ink)
                                    Text("\(peer.brand.rawValue) • \(peer.ipAddress)")
                                        .font(.caption2)
                                        .foregroundColor(KyyTheme.muted)
                                }
                                Spacer()
                                if activePeer?.id == peer.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(KyyTheme.ink)
                                }
                            }
                            .padding(10)
                            .background(KyyTheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                }

                if !transfers.isEmpty {
                    card {
                        Text("Proses Pengiriman")
                            .font(.subheadline.bold())
                            .foregroundColor(KyyTheme.ink)
                        ForEach(transfers) { task in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("\(task.fileName) → \(task.peerName)")
                                        .font(.caption.bold())
                                        .foregroundColor(KyyTheme.ink)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(task.isCompleted ? "Selesai" : "Mengirim...")
                                        .font(.caption2.bold())
                                        .foregroundColor(task.isCompleted ? KyyTheme.success : KyyTheme.muted)
                                }
                                ProgressView(value: task.progress)
                                    .tint(KyyTheme.ink)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    // MARK: - Profile

    private var profileView: some View {
        ScrollView {
            VStack(spacing: 14) {
                card {
                    VStack(spacing: 12) {
                        ZStack {
                            if let data = profileImageData, let img = UIImage(data: data) {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                Image(systemName: DeviceBrand.ios.systemIcon)
                                    .font(.system(size: 36))
                                    .foregroundColor(.white)
                            }
                        }
                        .frame(width: 92, height: 92)
                        .background(KyyTheme.ink)
                        .clipShape(Circle())

                        Button("Upload / Ganti Foto Profil") {
                            showProfilePicker = true
                        }
                        .font(.caption.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(KyyTheme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .frame(maxWidth: .infinity)
                }

                card {
                    Text("Nama Perangkat")
                        .font(.caption.bold())
                        .foregroundColor(KyyTheme.muted)
                    TextField("Masukkan nama perangkat", text: $deviceName)
                        .padding(12)
                        .background(KyyTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    Button("Simpan Pengaturan") {
                        let trimmed = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalName = trimmed.isEmpty ? UIDevice.current.name : trimmed
                        deviceName = finalName
                        UserDefaults.standard.set(finalName, forKey: "kyy_device_name")
                        p2p.start(deviceName: finalName)
                        profileSavedNotice = "Nama perangkat tersimpan."
                    }
                    .font(.subheadline.bold())
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(KyyTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    if !profileSavedNotice.isEmpty {
                        Text(profileSavedNotice)
                            .font(.caption)
                            .foregroundColor(KyyTheme.success)
                    }
                }
            }
            .padding(16)
        }
    }

    // MARK: - Obrolan

    private var chatView: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(activePeer?.name ?? "Perangkat belum terhubung")
                        .font(.subheadline.bold())
                        .foregroundColor(KyyTheme.ink)
                    Text(activeCallPeer != nil ? "Sedang dalam panggilan..." : (activePeer == nil ? "Menunggu perangkat di jaringan lokal" : "Terhubung di jaringan lokal"))
                        .font(.caption2)
                        .foregroundColor(activeCallPeer != nil ? KyyTheme.success : KyyTheme.muted)
                }
                Spacer()
                Button {
                    startOutgoingCall()
                } label: {
                    Image(systemName: "phone.fill")
                        .foregroundColor(.white)
                        .padding(10)
                        .background(KyyTheme.ink)
                        .clipShape(Circle())
                }
                .disabled(activePeer == nil)
                Button {
                    simulateIncomingCall()
                } label: {
                    Image(systemName: "phone.arrow.down.left")
                        .foregroundColor(KyyTheme.ink)
                        .padding(10)
                        .background(KyyTheme.surface)
                        .clipShape(Circle())
                }
                .disabled(activePeer == nil)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(KyyTheme.surface)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(messages) { msg in
                        messageBubble(msg)
                    }

                    if !callHistory.isEmpty {
                        Divider().padding(.vertical, 6)
                        HStack {
                            Text("Riwayat Panggilan")
                                .font(.caption.bold())
                                .foregroundColor(KyyTheme.ink)
                            Spacer()
                            Button("Hapus Semua") {
                                callHistory.removeAll()
                                KyyStorage.saveJSON(callHistory, file: "calls.json")
                            }
                            .font(.caption2.bold())
                            .foregroundColor(KyyTheme.danger)
                        }
                        ForEach(callHistory) { rec in
                            HStack {
                                Image(systemName: rec.status == .rejected ? "phone.down.fill" : "phone.fill")
                                    .foregroundColor(rec.status == .rejected ? KyyTheme.danger : KyyTheme.ink)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rec.peerName)
                                        .font(.caption.bold())
                                        .foregroundColor(KyyTheme.ink)
                                    Text("\(rec.status.rawValue) • \(rec.durationSec) dtk")
                                        .font(.caption2)
                                        .foregroundColor(KyyTheme.muted)
                                }
                                Spacer()
                                Button {
                                    callHistory.removeAll { $0.id == rec.id }
                                    KyyStorage.saveJSON(callHistory, file: "calls.json")
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                        .foregroundColor(KyyTheme.danger)
                                }
                            }
                            .padding(10)
                            .background(KyyTheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
                .padding(14)
            }

            if let reply = replyingTo {
                HStack {
                    Text("Membalas: \(reply.text)")
                        .font(.caption2)
                        .foregroundColor(KyyTheme.muted)
                        .lineLimit(1)
                    Spacer()
                    Button("Batal") { replyingTo = nil }
                        .font(.caption2.bold())
                        .foregroundColor(KyyTheme.danger)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(KyyTheme.surface)
            }

            HStack(spacing: 8) {
                Button {
                    showMediaPicker = true
                } label: {
                    Image(systemName: "paperclip")
                        .foregroundColor(KyyTheme.ink)
                        .padding(10)
                        .background(KyyTheme.surface)
                        .clipShape(Circle())
                }
                .disabled(activePeer == nil)

                TextField("Tulis pesan...", text: $draftMessage)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(KyyTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .disabled(activePeer == nil)

                if draftMessage.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button {
                        toggleVoiceRecording()
                    } label: {
                        Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                            .foregroundColor(.white)
                            .padding(10)
                            .background(isRecording ? KyyTheme.danger : KyyTheme.ink)
                            .clipShape(Circle())
                    }
                    .disabled(activePeer == nil)
                } else {
                    Button {
                        sendMessage(peerId: activePeer?.id ?? "", kind: .text, text: draftMessage, filePath: nil, duration: nil)
                        draftMessage = ""
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .foregroundColor(.white)
                            .padding(10)
                            .background(KyyTheme.ink)
                            .clipShape(Circle())
                    }
                    .disabled(activePeer == nil)
                }
            }
            .padding(12)
            .background(KyyTheme.background)
        }
    }

    private func messageBubble(_ msg: ChatMessage) -> some View {
        VStack(alignment: msg.isMe ? .trailing : .leading, spacing: 4) {
            if let rp = msg.replyPreview {
                Text("↩ \(rp)")
                    .font(.caption2)
                    .foregroundColor(KyyTheme.muted)
            }
            HStack {
                if msg.isMe { Spacer() }
                VStack(alignment: .leading, spacing: 6) {
                    if msg.kind == .voice, let path = msg.filePath {
                        Button {
                            playAudio(path: path)
                        } label: {
                            Label("Putar Voice Note", systemImage: "play.fill")
                                .font(.caption.bold())
                        }
                    } else if msg.kind == .media {
                        Label(msg.text, systemImage: "photo.fill")
                            .font(.caption.bold())
                    } else {
                        Text(msg.text)
                            .font(.subheadline)
                    }

                    HStack(spacing: 12) {
                        Button("Balas") {
                            replyingTo = msg
                        }
                        .font(.caption2.bold())
                        Button("Hapus") {
                            messages.removeAll { $0.id == msg.id }
                            KyyStorage.saveJSON(messages, file: "messages.json")
                        }
                        .font(.caption2.bold())
                        .foregroundColor(KyyTheme.danger)
                    }
                }
                .foregroundColor(msg.isMe ? .white : KyyTheme.ink)
                .padding(12)
                .background(msg.isMe ? KyyTheme.ink : KyyTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                if !msg.isMe { Spacer() }
            }
        }
    }

    // MARK: - Logout

    private var logoutView: some View {
        VStack(spacing: 14) {
            Image(systemName: "rectangle.portrait.and.arrow.right")
                .font(.system(size: 40))
                .foregroundColor(KyyTheme.ink)
            Text("Keluar Sesi KYY SOSIAL")
                .font(.headline.bold())
                .foregroundColor(KyyTheme.ink)
            Text("Semua file tersimpan aman di Di iPhone Saya/KYY-SOSIAL.")
                .font(.caption)
                .foregroundColor(KyyTheme.muted)
            Button("Kembali ke Home") {
                selectedTab = .home
            }
            .font(.subheadline.bold())
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(KyyTheme.ink)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    // MARK: - Helpers

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KyyTheme.background)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(KyyTheme.border, lineWidth: 1)
        )
    }

    private func sendMessage(peerId: String, kind: MessageKind, text: String, filePath: String?, duration: Double?) {
        guard let peer = peers.first(where: { $0.id == peerId }) ?? activePeer else {
            networkError = "Tidak ada perangkat yang terhubung di jaringan lokal."
            return
        }
        let id = UUID()
        let timestamp = Date()
        let fileURL = filePath.map { URL(fileURLWithPath: $0) }
        let packet = KyyWireMessage(
            id: id.uuidString,
            sender: deviceName,
            type: fileURL == nil ? "text" : "file",
            text: text,
            fileName: nil,
            fileSize: 0,
            replyPreview: replyingTo?.text,
            timestampMillis: Int64(timestamp.timeIntervalSince1970 * 1000)
        )

        let attachmentName = kind == .media ? text : nil
        p2p.send(packet, fileURL: fileURL, fileName: attachmentName, to: peer.id) { result in
            Task { @MainActor in
                switch result {
                case .success:
                    let message = ChatMessage(
                        id: id,
                        peerId: peer.id,
                        senderName: deviceName,
                        isMe: true,
                        kind: kind,
                        text: text,
                        filePath: filePath,
                        durationSec: duration,
                        replyToId: replyingTo?.id,
                        replyPreview: replyingTo?.text,
                        timestamp: timestamp
                    )
                    messages.append(message)
                    replyingTo = nil
                    KyyStorage.saveJSON(messages, file: "messages.json")
                    KyyNotificationManager.shared.postMessageNotif(peerId: peer.id, sender: deviceName, text: text)
                case .failure(let error):
                    networkError = error.localizedDescription
                }
            }
        }
    }

    private func startTransfer(fileURL: URL, fileName: String, peer: LocalPeer) {
        let taskId = UUID().uuidString
        transfers.append(TransferTask(id: taskId, fileName: fileName, peerName: peer.name, isUpload: true, progress: 0, isCancelled: false, isCompleted: false))
        let packet = KyyWireMessage(
            id: taskId,
            sender: deviceName,
            type: "file",
            text: fileName,
            fileName: nil,
            fileSize: 0,
            replyPreview: nil,
            timestampMillis: Int64(Date().timeIntervalSince1970 * 1000)
        )
        p2p.send(packet, fileURL: fileURL, fileName: fileName, to: peer.id) { result in
            Task { @MainActor in
                guard let index = transfers.firstIndex(where: { $0.id == taskId }) else { return }
                switch result {
                case .success:
                    transfers[index].progress = 1
                    transfers[index].isCompleted = true
                    KyyNotificationManager.shared.postTransferProgressNotif(
                        taskId: taskId,
                        fileName: fileName,
                        percent: 100,
                        done: true
                    )
                case .failure(let error):
                    networkError = error.localizedDescription
                    transfers.remove(at: index)
                }
            }
        }
    }

    private func startOutgoingCall() {
        guard let peer = activePeer else { return }
        activeCallPeer = peer
        let rec = CallRecord(id: UUID(), peerId: peer.id, peerName: peer.name, status: .outgoing, durationSec: 0, timestamp: Date())
        callHistory.insert(rec, at: 0)
        KyyStorage.saveJSON(callHistory, file: "calls.json")
    }

    private func simulateIncomingCall() {
        guard let peer = activePeer else { return }
        incomingCallPeer = peer
        KyyNotificationManager.shared.postIncomingCallNotif(peerId: peer.id, callerName: peer.name)
    }

    private func handleCallResponse(peerId: String, accepted: Bool) {
        guard let peer = peers.first(where: { $0.id == peerId }) ?? activePeer else { return }
        incomingCallPeer = nil
        activeCallPeer = accepted ? peer : nil
        let rec = CallRecord(id: UUID(), peerId: peer.id, peerName: peer.name, status: accepted ? .accepted : .rejected, durationSec: accepted ? 12 : 0, timestamp: Date())
        callHistory.insert(rec, at: 0)
        KyyStorage.saveJSON(callHistory, file: "calls.json")
    }

    private func toggleVoiceRecording() {
        if isRecording {
            audioRecorder?.stop()
            isRecording = false
            if let url = currentVoiceURL, let peer = activePeer {
                sendMessage(peerId: peer.id, kind: .voice, text: "Voice Note", filePath: url.path, duration: 5)
            }
        } else {
            let url = KyyStorage.subfolder("VOICE_NOTES").appendingPathComponent("vn_\(Int(Date().timeIntervalSince1970)).m4a")
            currentVoiceURL = url
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 12000,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            audioRecorder = try? AVAudioRecorder(url: url, settings: settings)
            audioRecorder?.record()
            isRecording = true
        }
    }

    private func playAudio(path: String) {
        let url = URL(fileURLWithPath: path)
        audioPlayer = try? AVAudioPlayer(contentsOf: url)
        audioPlayer?.play()
    }
}
