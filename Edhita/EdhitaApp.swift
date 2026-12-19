import SwiftUI
import UserNotifications

final class KyyNotificationManager: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = KyyNotificationManager()

    var onOpenTab: ((KyyTab) -> Void)?
    var onReplyMessage: ((String, String) -> Void)?
    var onCallAction: ((String, Bool) -> Void)?
    var onCancelTransfer: ((String) -> Void)?

    private var pendingTab: KyyTab?

    static let catMessage = "KYY_MESSAGE_CAT"
    static let catCall = "KYY_CALL_CAT"
    static let catTransfer = "KYY_TRANSFER_CAT"

    static let actReply = "KYY_REPLY_ACTION"
    static let actAcceptCall = "KYY_ACCEPT_CALL"
    static let actRejectCall = "KYY_REJECT_CALL"
    static let actCancelTransfer = "KYY_CANCEL_TRANSFER"

    override private init() {
        super.init()
    }

    func configure() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let replyAction = UNTextInputNotificationAction(
            identifier: Self.actReply,
            title: "Balas",
            options: [],
            textInputButtonTitle: "Kirim",
            textInputPlaceholder: "Tulis balasan..."
        )
        let messageCat = UNNotificationCategory(
            identifier: Self.catMessage,
            actions: [replyAction],
            intentIdentifiers: []
        )

        let acceptCall = UNNotificationAction(
            identifier: Self.actAcceptCall,
            title: "Terima",
            options: [.foreground]
        )
        let rejectCall = UNNotificationAction(
            identifier: Self.actRejectCall,
            title: "Tolak",
            options: [.destructive]
        )
        let callCat = UNNotificationCategory(
            identifier: Self.catCall,
            actions: [acceptCall, rejectCall],
            intentIdentifiers: []
        )

        let cancelAction = UNNotificationAction(
            identifier: Self.actCancelTransfer,
            title: "Batal Kirim",
            options: [.destructive]
        )
        let transferCat = UNNotificationCategory(
            identifier: Self.catTransfer,
            actions: [cancelAction],
            intentIdentifiers: []
        )

        center.setNotificationCategories([messageCat, callCat, transferCat])
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func flushPendingTab() {
        if let tab = pendingTab {
            pendingTab = nil
            onOpenTab?(tab)
        }
    }

    func postMessageNotif(peerId: String, sender: String, text: String) {
        let content = UNMutableNotificationContent()
        content.title = sender
        content.body = text
        content.sound = .default
        content.categoryIdentifier = Self.catMessage
        content.userInfo = ["tab": KyyTab.chat.rawValue, "peerId": peerId]
        let req = UNNotificationRequest(identifier: "msg_\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func postIncomingCallNotif(peerId: String, callerName: String) {
        let content = UNMutableNotificationContent()
        content.title = "Panggilan Masuk"
        content.body = "\(callerName) memanggil kamu..."
        content.sound = .default
        content.categoryIdentifier = Self.catCall
        content.userInfo = ["tab": KyyTab.chat.rawValue, "peerId": peerId]
        let req = UNNotificationRequest(identifier: "call_\(peerId)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func postTransferProgressNotif(taskId: String, fileName: String, percent: Int, done: Bool = false) {
        let content = UNMutableNotificationContent()
        content.title = done ? "Pengiriman Selesai" : "Mengirim \(fileName)"
        content.body = done ? "\(fileName) tersimpan di KYY-SOSIAL/RECEIVED_FILES" : "Progres: \(percent)%"
        content.sound = done ? .default : nil
        content.categoryIdentifier = done ? "" : Self.catTransfer
        content.userInfo = ["tab": KyyTab.share.rawValue, "taskId": taskId]
        let req = UNNotificationRequest(identifier: "transfer_\(taskId)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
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
        let info = response.notification.request.content.userInfo
        let peerId = (info["peerId"] as? String) ?? ""
        let taskId = (info["taskId"] as? String) ?? ""
        let actionId = response.actionIdentifier
        let replyText = (response as? UNTextInputNotificationResponse)?.userText

        DispatchQueue.main.async {
            switch actionId {
            case Self.actReply:
                if let text = replyText {
                    self.onReplyMessage?(peerId, text)
                }
            case Self.actAcceptCall:
                self.onCallAction?(peerId, true)
                self.routeToTab(.chat)
            case Self.actRejectCall:
                self.onCallAction?(peerId, false)
            case Self.actCancelTransfer:
                self.onCancelTransfer?(taskId)
            default:
                if let rawTab = info["tab"] as? String, let tab = KyyTab(rawValue: rawTab) {
                    self.routeToTab(tab)
                }
            }
            completionHandler()
        }
    }

    private func routeToTab(_ tab: KyyTab) {
        if let handler = onOpenTab {
            handler(tab)
        } else {
            pendingTab = tab
        }
    }
}

@main
struct EdhitaApp: App {
    init() {
        KyyStorage.prepareAll()
        KyyNotificationManager.shared.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .preferredColorScheme(.light)
        }
    }
}
