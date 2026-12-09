import SwiftUI

struct MainTabView: View {
    @ObservedObject var authViewModel: AuthViewModel

    var body: some View {
        TabView {
            ChatsHomeView()
                .tabItem {
                    Label("Чаты", systemImage: "bubble.left.and.bubble.right.fill")
                }

            NEXOPlaceholderTab(
                title: "Контакты",
                subtitle: "Здесь появятся твои контакты и запросы на добавление.",
                symbol: "person.2"
            )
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
    @State private var isNewChatPresented = false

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

                        Button {
                            isNewChatPresented = true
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
                        .accessibilityLabel("Новый чат")
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 14)

                    HStack(spacing: 11) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.white.opacity(0.48))
                        Text("Поиск по чатам")
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.42))
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 50)
                    .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .stroke(.white.opacity(0.08), lineWidth: 1)
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 24)

                    Spacer(minLength: 30)

                    VStack(spacing: 18) {
                        ZStack {
                            Circle()
                                .fill(.white.opacity(0.035))
                                .frame(width: 142, height: 142)
                            Circle()
                                .stroke(
                                    LinearGradient(
                                        colors: [.white.opacity(0.24), .white.opacity(0.035)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1
                                )
                                .frame(width: 142, height: 142)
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

                            Text("Начни разговор — твои личные и групповые чаты появятся здесь.")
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
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $isNewChatPresented) {
                NewChatIntroSheet()
                    .presentationDetents([.medium])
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

                Text("Следующим этапом подключим поиск пользователей и создание личных и групповых диалогов.")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                Button("Понятно") {
                    dismiss()
                }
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
