import Combine
import SwiftUI

private struct NEXOChatDestination: Identifiable {
    let id: UUID
    let title: String
    let isGroup: Bool
}

@MainActor
final class NEXOChatsHomeViewModel: ObservableObject {
    @Published private(set) var conversations: [NEXOConversationSummary] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let service = NEXOMessagingService()

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            conversations = try await service.loadConversations()
        } catch {
            errorMessage = "Не удалось загрузить чаты. Проверь подключение."
        }
    }
}

struct MainTabView: View {
    @ObservedObject var authViewModel: AuthViewModel
    @State private var selectedChat: NEXOChatDestination?

    var body: some View {
        TabView {
            ChatsHomeView(onOpenConversation: openChat, onOpenGroup: openGroup)
                .tabItem {
                    Label("Чаты", systemImage: "bubble.left.and.bubble.right.fill")
                }

            ContactsHomeView(onOpenConversation: openChat)
                .tabItem {
                    Label("Контакты", systemImage: "person.2")
                }

            NEXOPlaceholderTab(
                title: "Звонки",
                subtitle: "История и будущие аудио- и видеозвонки NEXO.",
                symbol: "phone"
            )
            .tabItem {
                Label("Звонки", systemImage: "phone")
            }

            NEXOPlaceholderTab(
                title: "Активность",
                subtitle: "Статусы и события будут доступны с учётом настроек приватности.",
                symbol: "waveform.path"
            )
            .tabItem {
                Label("Активность", systemImage: "waveform.path")
            }

            ProfileHomeView(authViewModel: authViewModel)
                .tabItem {
                    Label("Профиль", systemImage: "person.crop.circle")
                }
        }
        .tint(.nexoPurple)
        .toolbarBackground(.ultraThinMaterial, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .sheet(item: $selectedChat) { chat in
            NEXOChatRoomView(conversationID: chat.id, title: chat.title, isGroup: chat.isGroup)
                .presentationDragIndicator(.visible)
                .preferredColorScheme(.dark)
        }
    }

    private func openChat(id: UUID, title: String) {
        selectedChat = NEXOChatDestination(id: id, title: title, isGroup: false)
    }

    private func openGroup(id: UUID, title: String) {
        selectedChat = NEXOChatDestination(id: id, title: title, isGroup: true)
    }
}

private struct NEXOPlaceholderTab: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        ZStack {
            Color.nexoObsidian.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(.white.opacity(0.82))
                    .frame(width: 92, height: 92)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28))
                    .overlay {
                        RoundedRectangle(cornerRadius: 28)
                            .stroke(.white.opacity(0.13), lineWidth: 1)
                    }

                Text(title)
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(.white)

                Text(subtitle)
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 280)
            }
            .padding(28)
        }
    }
}

struct ChatsHomeView: View {
    let onOpenConversation: (UUID, String) -> Void
    let onOpenGroup: (UUID, String) -> Void

    @StateObject private var viewModel = NEXOChatsHomeViewModel()
    @State private var isNewChatPresented = false
    @State private var isNewGroupPresented = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.nexoObsidian.ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("NEXO")
                                .font(.system(size: 11, weight: .semibold))
                                .tracking(4)
                                .foregroundStyle(.white.opacity(0.46))
                            Text("Чаты")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }

                        Spacer()

                        Menu {
                            Button {
                                isNewChatPresented = true
                            } label: {
                                Label("Личный чат", systemImage: "person.crop.circle.badge.plus")
                            }
                            Button {
                                isNewGroupPresented = true
                            } label: {
                                Label("Новая группа", systemImage: "person.3.fill")
                            }
                        } label: {
                            Image(systemName: "square.and.pencil")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 46, height: 46)
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay {
                                    Circle().stroke(.white.opacity(0.15), lineWidth: 1)
                                }
                        }
                        .accessibilityLabel("Создать чат")
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 14)

                    if viewModel.isLoading && viewModel.conversations.isEmpty {
                        Spacer()
                        ProgressView().tint(.white)
                        Spacer()
                    } else if viewModel.conversations.isEmpty {
                        Spacer(minLength: 30)
                        VStack(spacing: 18) {
                            ZStack {
                                Circle().fill(.white.opacity(0.035)).frame(width: 142, height: 142)
                                Circle().stroke(
                                    LinearGradient(
                                        colors: [.white.opacity(0.24), .white.opacity(0.035)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1
                                ).frame(width: 142, height: 142)
                                Image(systemName: "bubble.left.and.bubble.right")
                                    .font(.system(size: 49, weight: .ultraLight))
                                    .foregroundStyle(
                                        LinearGradient(
                                            colors: [.white, Color.nexoSilver.opacity(0.55)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            }
                            VStack(spacing: 8) {
                                Text("Здесь пока тихо")
                                    .font(.system(size: 21, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("Добавь контакт и начни личный разговор. Чаты появятся здесь.")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.white.opacity(0.53))
                                    .multilineTextAlignment(.center)
                                    .lineSpacing(4)
                                    .frame(maxWidth: 285)
                            }
                            Button {
                                isNewChatPresented = true
                            } label: {
                                Label("Начать общение", systemImage: "plus")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 22)
                                    .frame(height: 50)
                                    .background(
                                        LinearGradient(
                                            colors: [Color.nexoPlatinum, Color.nexoSilver],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        in: Capsule()
                                    )
                            }
                            .padding(.top, 5)
                        }
                        Spacer(minLength: 50)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 9) {
                                ForEach(viewModel.conversations) { conversation in
                                    Button {
                                        if conversation.isGroup {
                                            onOpenGroup(conversation.id, conversation.title)
                                        } else {
                                            onOpenConversation(conversation.id, conversation.title)
                                        }
                                    } label: {
                                        HStack(spacing: 13) {
                                            if conversation.isGroup {
                                                NEXOGroupAvatarView(url: conversation.avatarURL, size: 52)
                                            } else {
                                                Image(systemName: conversation.isPersonalStorage ? "externaldrive.fill" : "person.crop.circle.fill")
                                                    .font(.system(size: conversation.isPersonalStorage ? 22 : 35, weight: .light))
                                                    .foregroundStyle(conversation.isPersonalStorage ? Color.nexoPurple : .white.opacity(0.82))
                                                    .frame(width: 52, height: 52)
                                                    .background(conversation.isPersonalStorage ? Color.nexoPurple.opacity(0.14) : .white.opacity(0.07), in: Circle())
                                                    .overlay {
                                                        Circle().stroke(
                                                            conversation.isPersonalStorage ? Color.nexoPurple.opacity(0.35) : .white.opacity(0.08),
                                                            lineWidth: 1
                                                        )
                                                    }
                                            }
                                            VStack(alignment: .leading, spacing: 5) {
                                                HStack {
                                                    Text(conversation.title)
                                                        .font(.system(size: 15, weight: .semibold))
                                                        .foregroundStyle(.white)
                                                    Spacer()
                                                    Text(conversation.updatedAt, style: .time)
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(.white.opacity(0.38))
                                                }
                                                Text(conversation.lastMessage ?? (conversation.isPersonalStorage ? "Личные заметки и файлы" : (conversation.isGroup ? "\(conversation.memberCount) участников" : "Начни разговор")))
                                                    .font(.system(size: 13))
                                                    .foregroundStyle(.white.opacity(0.5))
                                                    .lineLimit(1)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                            }
                                        }
                                        .padding(13)
                                        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 19))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.top, 24)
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
            .sheet(isPresented: $isNewChatPresented) {
                NewChatIntroSheet()
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
                    .preferredColorScheme(.dark)
            }
            .sheet(isPresented: $isNewGroupPresented) {
                NEXOGroupCreationView { id, title in
                    Task { await viewModel.load() }
                    onOpenGroup(id, title)
                }
                .presentationDragIndicator(.visible)
                .preferredColorScheme(.dark)
            }
        }
    }
}

private struct NewChatIntroSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.nexoObsidian.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(.white)
                    .padding(.top, 24)

                Text("Новый чат")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(.white)

                Text("Открой вкладку «Контакты», найди пользователя по username и отправь запрос. После подтверждения можно начать переписку.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                Button("Понятно") { dismiss() }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 30)
                    .frame(height: 46)
                    .background(Color.nexoPlatinum, in: Capsule())
                    .padding(.top, 8)
            }
        }
    }
}
