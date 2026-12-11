import SwiftUI
import Combine
@preconcurrency import Supabase
@preconcurrency import WebRTC

private struct NEXOCallMemberLookup: Decodable, Sendable {
    let userID: UUID
    enum CodingKeys: String, CodingKey { case userID = "user_id" }
}

@MainActor
final class NEXOCallCoordinator: ObservableObject {
    @Published private(set) var call: NEXOCallRecord?
    @Published private(set) var isIncoming = false
    @Published var isCallPresented = false
    @Published private(set) var isMicrophoneEnabled = true
    @Published private(set) var statusText = "Подключаемся…"
    @Published var errorMessage: String?

    private let conversationID: UUID
    private let conversationTitle: String
    private let service = NEXOCallService()
    private let supabase = NEXOSupabase.client
    private let callKit = NEXOCallKitManager.shared
    private var currentUserID: UUID?
    private var mediaSession: NEXOWebRTCCallSession?
    private var observerTask: Task<Void, Never>?

    init(conversationID: UUID, conversationTitle: String) {
        self.conversationID = conversationID
        self.conversationTitle = conversationTitle
        callKit.onAnswerCall = { [weak self] callID in
            guard self?.call?.id == callID else { return }
            Task { await self?.acceptIncomingCall() }
        }
        callKit.onEndCall = { [weak self] callID in
            guard self?.call?.id == callID else { return }
            Task { await self?.endCall() }
        }
    }

    func observeCalls() async {
        let channel = await supabase.channel("nexo-call-session-\(conversationID.uuidString)")
        let changes = await channel.postgresChange(
            AnyAction.self,
            schema: "public",
            table: "call_sessions"
        )
        await channel.subscribe()
        await refreshLatestCall()
        for await _ in changes {
            guard !Task.isCancelled else { break }
            await refreshLatestCall()
        }
        await channel.unsubscribe()
    }

    func startOutgoingCall() async {
        guard call == nil else { return }
        errorMessage = nil
        do {
            let userID = try await supabase.auth.session.user.id
            currentUserID = userID
            let callID = try await service.startCall(conversationID: conversationID, type: "audio")
            let record = try await service.loadCall(id: callID)
            call = record
            isIncoming = false
            isCallPresented = true
            statusText = "Вызов отправлен…"
            try await callKit.startOutgoingCall(callID: callID, contactName: conversationTitle)
            try await startMedia(for: record, userID: userID)
        } catch {
            if let call {
                try? await service.endCall(id: call.id)
                callKit.reportEnded(callID: call.id, failed: true)
            }
            errorMessage = error.localizedDescription
            closeMedia()
        }
    }

    func acceptIncomingCall() async {
        guard let call else { return }
        errorMessage = nil
        do {
            try await service.respondToCall(id: call.id, accept: true)
            let refreshed = try await service.loadCall(id: call.id)
            self.call = refreshed
            isIncoming = false
            statusText = "Вызов принят · соединяемся…"
            let userID = try await supabase.auth.session.user.id
            currentUserID = userID
            try await startMedia(for: refreshed, userID: userID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func rejectIncomingCall() async {
        guard let call else { return }
        do {
            try await service.respondToCall(id: call.id, accept: false)
        } catch {
            errorMessage = error.localizedDescription
        }
        callKit.reportEnded(callID: call.id)
        clearCall()
    }

    func endCall() async {
        if let call {
            try? await service.endCall(id: call.id)
            callKit.reportEnded(callID: call.id)
        }
        clearCall()
    }

    func toggleMicrophone() {
        isMicrophoneEnabled.toggle()
        mediaSession?.setMicrophoneEnabled(isMicrophoneEnabled)
    }

    func dismissCallUI() {
        if call == nil { isCallPresented = false }
    }

    private func refreshLatestCall() async {
        do {
            let userID = try await supabase.auth.session.user.id
            currentUserID = userID
            let latest: [NEXOCallRecord] = try await supabase
                .from("call_sessions")
                .select()
                .eq("conversation_id", value: conversationID.uuidString)
                .order("created_at", ascending: false)
                .limit(1)
                .execute()
                .value
            guard let latestCall = latest.first else { return }

            if ["ended", "rejected", "cancelled", "missed", "failed"].contains(latestCall.status) {
                if call?.id == latestCall.id {
                    statusText = statusLabel(for: latestCall.status)
                    callKit.reportEnded(callID: latestCall.id, failed: latestCall.status == "failed", missed: latestCall.status == "missed")
                    clearCall()
                }
                return
            }

            guard latestCall.status == "ringing" || latestCall.status == "accepted" else { return }
            if call?.id != latestCall.id {
                call = latestCall
            } else {
                call = latestCall
            }

            if latestCall.status == "ringing", latestCall.calleeID == userID {
                isIncoming = true
                isCallPresented = true
                statusText = "Входящий аудиозвонок"
                callKit.reportIncomingCall(callID: latestCall.id, contactName: conversationTitle)
            } else if latestCall.status == "accepted" {
                isIncoming = false
                isCallPresented = true
                if mediaSession == nil {
                    try await startMedia(for: latestCall, userID: userID)
                }
                if statusText == "Вызов отправлен…" || statusText == "Входящий аудиозвонок" {
                    statusText = "Вызов принят · соединяемся…"
                }
            }
        } catch {
            // Call history refresh is best-effort while the chat remains usable.
        }
    }

    private func startMedia(for record: NEXOCallRecord, userID: UUID) async throws {
        guard mediaSession == nil else { return }
        let session = try NEXOWebRTCCallSession(
            call: record,
            currentUserID: userID,
            // STUN is sufficient for initial connectivity checks; production calls
            // still require authenticated TURN credentials for difficult networks.
            iceServerURLs: ["stun:stun.l.google.com:19302"]
        )
        session.onICEStateChanged = { [weak self] state in
            guard let self else { return }
            switch state {
            case .connected, .completed:
                self.statusText = "Соединение установлено"
                self.callKit.reportConnected(callID: record.id)
            case .checking:
                self.statusText = "Устанавливаем соединение…"
            case .disconnected:
                self.statusText = "Связь нестабильна"
            case .failed:
                self.statusText = "Не удалось соединиться · попробуй ещё раз"
            case .closed:
                self.statusText = "Звонок завершён"
            default:
                break
            }
        }
        mediaSession = session
        try await session.start()
        mediaSession?.setMicrophoneEnabled(isMicrophoneEnabled)
    }

    private func closeMedia() {
        mediaSession?.close()
        mediaSession = nil
    }

    private func clearCall() {
        closeMedia()
        call = nil
        isIncoming = false
        isCallPresented = false
        isMicrophoneEnabled = true
    }

    private func statusLabel(for status: String) -> String {
        switch status {
        case "rejected": return "Звонок отклонён"
        case "cancelled": return "Вызов отменён"
        case "missed": return "Пропущенный звонок"
        case "failed": return "Звонок не состоялся"
        default: return "Звонок завершён"
        }
    }
}

struct NEXOActiveCallView: View {
    @ObservedObject var coordinator: NEXOCallCoordinator
    let contactName: String

    var body: some View {
        ZStack {
            NEXOAtmosphereBackground()

            VStack(spacing: 0) {
                HStack {
                    Text("NEXO · AUDIO")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(3)
                        .foregroundStyle(.white.opacity(0.48))
                    Spacer()
                    Image(systemName: "waveform")
                        .foregroundStyle(Color.nexoPurple)
                }
                .padding(.horizontal, 26)
                .padding(.top, 32)

                Spacer()
                ZStack {
                    Circle()
                        .fill(Color.nexoPurple.opacity(0.18))
                        .frame(width: 196, height: 196)
                        .blur(radius: 24)
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.28), Color.nexoPurple.opacity(0.42), .white.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                        .frame(width: 174, height: 174)
                    Circle()
                        .fill(.ultraThinMaterial)
                        .overlay {
                            Circle().fill(
                                LinearGradient(
                                    colors: [Color.nexoPurple.opacity(0.24), .white.opacity(0.035), .clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                        .overlay {
                            Circle().strokeBorder(.white.opacity(0.24), lineWidth: 0.9)
                        }
                        .frame(width: 132, height: 132)
                        .shadow(color: Color.nexoPurple.opacity(0.2), radius: 22, x: 0, y: 8)
                    Image(systemName: "person.fill")
                        .font(.system(size: 56, weight: .ultraLight))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .padding(.bottom, 28)

                Text(contactName)
                    .font(.system(size: 27, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(coordinator.statusText)
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.62))
                    .padding(.top, 9)

                if let error = coordinator.errorMessage {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(.red.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                        .padding(.top, 14)
                }

                Spacer()
                if coordinator.isIncoming {
                    HStack(spacing: 54) {
                        callButton("Отклонить", symbol: "phone.down.fill", color: .red) {
                            Task { await coordinator.rejectIncomingCall() }
                        }
                        callButton("Принять", symbol: "phone.fill", color: .green) {
                            Task { await coordinator.acceptIncomingCall() }
                        }
                    }
                    .padding(.bottom, 54)
                } else {
                    HStack(spacing: 52) {
                        callButton(
                            coordinator.isMicrophoneEnabled ? "Выключить" : "Включить",
                            symbol: coordinator.isMicrophoneEnabled ? "mic.fill" : "mic.slash.fill",
                            color: .white.opacity(0.16)
                        ) {
                            coordinator.toggleMicrophone()
                        }
                        callButton("Завершить", symbol: "phone.down.fill", color: .red) {
                            Task { await coordinator.endCall() }
                        }
                    }
                    .padding(.bottom, 54)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func callButton(
        _ title: String,
        symbol: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 11) {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 66, height: 66)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay {
                        Circle().fill(color.opacity(0.76))
                    }
                    .overlay {
                        Circle().strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.3), .white.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                    }
                    .shadow(color: color.opacity(0.2), radius: 14, x: 0, y: 6)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .buttonStyle(.plain)
    }
}
