import Combine
import SwiftUI

@MainActor
final class NEXOActivityViewModel: ObservableObject {
    @Published private(set) var items: [NEXOActivityItem] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isMarkingRead = false
    @Published var errorMessage: String?

    private let service = NEXOActivityService()

    var unreadCount: Int { items.filter { !$0.isRead }.count }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            items = try await service.loadActivity()
        } catch {
            errorMessage = "Не удалось загрузить активность. Проверь подключение."
        }
    }

    func markAllRead() async {
        guard unreadCount > 0, !isMarkingRead else { return }
        isMarkingRead = true
        defer { isMarkingRead = false }
        do {
            try await service.markAllRead()
            await load()
        } catch {
            errorMessage = "Не удалось отметить события прочитанными."
        }
    }
}

struct NEXOActivityHomeView: View {
    @StateObject private var viewModel = NEXOActivityViewModel()

    var body: some View {
        NavigationStack {
            ZStack {
                Color.nexoObsidian.ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("NEXO")
                                .font(.system(size: 11, weight: .semibold))
                                .tracking(4)
                                .foregroundStyle(.white.opacity(0.46))
                            Text("Активность")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }

                        Spacer()

                        if viewModel.unreadCount > 0 {
                            Button {
                                Task { await viewModel.markAllRead() }
                            } label: {
                                if viewModel.isMarkingRead {
                                    ProgressView().tint(.white)
                                } else {
                                    Text("Прочитать всё")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.nexoPurple)
                                }
                            }
                            .disabled(viewModel.isMarkingRead)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 14)
                    .padding(.bottom, 22)

                    if viewModel.isLoading && viewModel.items.isEmpty {
                        Spacer()
                        ProgressView().tint(.white)
                        Spacer()
                    } else if viewModel.items.isEmpty {
                        Spacer()
                        VStack(spacing: 17) {
                            Image(systemName: "waveform.path")
                                .font(.system(size: 42, weight: .light))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 92, height: 92)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 28)
                                        .stroke(.white.opacity(0.13), lineWidth: 1)
                                }
                            VStack(spacing: 8) {
                                Text("Пока всё спокойно")
                                    .font(.system(size: 21, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("Здесь появятся принятые запросы, новые контакты и приглашения в группы.")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.white.opacity(0.53))
                                    .multilineTextAlignment(.center)
                                    .lineSpacing(4)
                                    .frame(maxWidth: 285)
                            }
                        }
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 9) {
                                ForEach(viewModel.items) { item in
                                    HStack(spacing: 13) {
                                        Image(systemName: item.symbol)
                                            .font(.system(size: 19, weight: .medium))
                                            .foregroundStyle(item.isRead ? .white.opacity(0.7) : Color.nexoPurple)
                                            .frame(width: 48, height: 48)
                                            .background(item.isRead ? .white.opacity(0.07) : Color.nexoPurple.opacity(0.15), in: Circle())

                                        VStack(alignment: .leading, spacing: 5) {
                                            HStack(spacing: 8) {
                                                Text(item.title)
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                Spacer(minLength: 4)
                                                if !item.isRead {
                                                    Circle().fill(Color.nexoPurple).frame(width: 7, height: 7)
                                                }
                                            }
                                            Text(item.detail)
                                                .font(.system(size: 13))
                                                .foregroundStyle(.white.opacity(0.58))
                                                .fixedSize(horizontal: false, vertical: true)
                                            Text(item.createdAt, style: .relative)
                                                .font(.system(size: 10))
                                                .foregroundStyle(.white.opacity(0.35))
                                        }
                                    }
                                    .padding(13)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 19))
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.bottom, 18)
                        }
                        .refreshable { await viewModel.load() }
                    }

                    if let error = viewModel.errorMessage {
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(.red.opacity(0.9))
                            .padding(.horizontal, 20)
                            .padding(.bottom, 8)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task { await viewModel.load() }
        }
    }
}
