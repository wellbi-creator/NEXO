import SwiftUI

@MainActor
final class NEXOCallHomeViewModel: ObservableObject {
    @Published private(set) var calls: [NEXOCallRecord] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let service = NEXOCallService()

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            calls = try await service.loadHistory()
        } catch {
            errorMessage = "Не удалось загрузить историю звонков."
        }
    }

    func title(for call: NEXOCallRecord, currentUserID: UUID?) -> String {
        guard let currentUserID else { return "Звонок NEXO" }
        if call.callerID == currentUserID {
            return call.status == "ringing" ? "Исходящий звонок" : "Исходящий"
        }
        return call.status == "missed" ? "Пропущенный звонок" : "Входящий"
    }

    func statusTitle(for call: NEXOCallRecord) -> String {
        switch call.status {
        case "missed": return "Пропущен"
        case "rejected": return "Отклонён"
        case "cancelled": return "Отменён"
        case "failed": return "Не состоялся"
        case "ringing": return "Вызов"
        case "accepted": return "Соединение"
        case "ended": return "Завершён"
        default: return "Звонок"
        }
    }

    func duration(for call: NEXOCallRecord) -> String? {
        guard let answeredAt = call.answeredAt, let endedAt = call.endedAt else { return nil }
        let seconds = max(0, Int(endedAt.timeIntervalSince(answeredAt)))
        let minutes = seconds / 60
        let remainder = seconds % 60
        return minutes > 0 ? "\\(minutes):" + String(format: "%02d", remainder) : "\\(seconds) сек."
    }

    func isMissed(_ call: NEXOCallRecord) -> Bool {
        call.status == "missed" || call.status == "rejected" || call.status == "failed"
    }
}

struct NEXOCallHomeView: View {
    @StateObject private var viewModel = NEXOCallHomeViewModel()
    @State private var currentUserID: UUID?

    var body: some View {
        NavigationStack {
            ZStack {
                NEXOAtmosphereBackground()

                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("NEXO")
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(4)
                            .foregroundStyle(.white.opacity(0.46))
                        Text("Звонки")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 14)

                    if viewModel.isLoading && viewModel.calls.isEmpty {
                        Spacer()
                        ProgressView().tint(.white)
                        Spacer()
                    } else if viewModel.calls.isEmpty {
                        Spacer()
                        VStack(spacing: 17) {
                            Image(systemName: "phone.badge.waveform")
                                .font(.system(size: 43, weight: .ultraLight))
                                .foregroundStyle(.white.opacity(0.86))
                                .frame(width: 104, height: 104)
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay(Circle().stroke(.white.opacity(0.14), lineWidth: 1))
                            Text("Здесь будут твои звонки")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("История аудио- и видеозвонков будет собираться в этом разделе.")
                                .font(.system(size: 14))
                                .foregroundStyle(.white.opacity(0.52))
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 280)
                        }
                        .frame(maxWidth: .infinity)
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 11) {
                                HStack {
                                    Text("Недавние")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.9))
                                    Spacer()
                                    Text("\\(viewModel.calls.count)")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.48))
                                }
                                .padding(.horizontal, 3)
                                .padding(.bottom, 2)
                                ForEach(viewModel.calls) { call in
                                    HStack(spacing: 13) {
                                        ZStack(alignment: .bottomTrailing) {
                                            Image(systemName: call.callType == "video" ? "video.fill" : "phone.fill")
                                                .font(.system(size: 17, weight: .medium))
                                                .foregroundStyle(viewModel.isMissed(call) ? Color.red.opacity(0.92) : Color.nexoPurple)
                                                .frame(width: 48, height: 48)
                                                .background(.white.opacity(0.075), in: Circle())
                                            Image(systemName: call.callerID == currentUserID ? "arrow.up.right" : "arrow.down.left")
                                                .font(.system(size: 8, weight: .bold))
                                                .foregroundStyle(.white.opacity(0.9))
                                                .frame(width: 17, height: 17)
                                                .background(viewModel.isMissed(call) ? Color.red.opacity(0.9) : Color.nexoPurple, in: Circle())
                                                .overlay(Circle().stroke(Color.nexoObsidian, lineWidth: 2))
                                                .offset(x: 3, y: 3)
                                        }
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(viewModel.title(for: call, currentUserID: currentUserID))
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundStyle(.white)
                                            HStack(spacing: 6) {
                                                Text(call.callType == "video" ? "Видеозвонок" : "Аудиозвонок")
                                                Text("·")
                                                Text(viewModel.statusTitle(for: call))
                                                    .foregroundStyle(viewModel.isMissed(call) ? Color.red.opacity(0.88) : Color.white.opacity(0.48))
                                            }
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.48))
                                        }
                                        Spacer(minLength: 4)
                                        VStack(alignment: .trailing, spacing: 5) {
                                            Text(call.createdAt, style: .time)
                                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(.white.opacity(0.78))
                                            if let duration = viewModel.duration(for: call) {
                                                Text(duration)
                                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                                                    .monospacedDigit()
                                                    .foregroundStyle(.white.opacity(0.38))
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 13)
                                    .nexoGlassSurface(cornerRadius: 21)
                                }
                            }
                            .padding(.horizontal, 18)
                        }
                        .refreshable { await viewModel.load() }
                    }

                    if let error = viewModel.errorMessage {
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(.red.opacity(0.9))
                            .padding(.horizontal, 20)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task {
                currentUserID = try? await NEXOSupabase.client.auth.session.user.id
                await viewModel.load()
            }
        }
    }
}
