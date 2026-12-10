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

    func observe() async {
        let (changes, channel) = await service.observeCalls()
        for await _ in changes {
            guard !Task.isCancelled else { break }
            await load()
        }
        await channel.unsubscribe()
    }

    func title(for call: NEXOCallRecord, currentUserID: UUID?) -> String {
        guard let currentUserID else { return "Звонок NEXO" }
        if call.callerID == currentUserID {
            return call.status == "ringing" ? "Исходящий звонок" : "Исходящий"
        }
        return call.status == "missed" ? "Пропущенный звонок" : "Входящий"
    }
}

struct NEXOCallHomeView: View {
    @StateObject private var viewModel = NEXOCallHomeViewModel()
    @State private var currentUserID: UUID?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.nexoObsidian.ignoresSafeArea()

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
                            LazyVStack(spacing: 9) {
                                ForEach(viewModel.calls) { call in
                                    HStack(spacing: 13) {
                                        Image(systemName: call.callType == "video" ? "video.fill" : "phone.fill")
                                            .font(.system(size: 17, weight: .medium))
                                            .foregroundStyle(call.status == "missed" ? .red.opacity(0.9) : Color.nexoPurple)
                                            .frame(width: 46, height: 46)
                                            .background(.white.opacity(0.07), in: Circle())
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(viewModel.title(for: call, currentUserID: currentUserID))
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundStyle(.white)
                                            Text(call.callType == "video" ? "Видеозвонок" : "Аудиозвонок")
                                                .font(.system(size: 12))
                                                .foregroundStyle(.white.opacity(0.5))
                                        }
                                        Spacer()
                                        Text(call.createdAt, style: .time)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.white.opacity(0.42))
                                    }
                                    .padding(13)
                                    .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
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
            .task { await viewModel.observe() }
        }
    }
}
