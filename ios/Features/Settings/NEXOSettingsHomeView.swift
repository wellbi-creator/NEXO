import SwiftUI
@preconcurrency import Supabase

private enum NEXOSettingsDestination: String, Hashable {
    case authorizations
    case privacy
    case privacyDocument
    case processingDocument
    case about
}

struct NEXOSettingsHomeView: View {
    let email: String?
    let onEditProfile: () -> Void
    let onSignOut: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var path: [NEXOSettingsDestination] = []
    @State private var isSignOutConfirmationPresented = false
    @AppStorage("nexo.notifications.sound.enabled") private var soundEnabled = true
    @AppStorage("nexo.notifications.preview.enabled") private var previewEnabled = true
    @AppStorage("nexo.notifications.vibration.enabled") private var vibrationEnabled = true

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                NEXOAtmosphereBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("NEXO").font(.system(size: 10, weight: .semibold)).tracking(3.5).foregroundStyle(.white.opacity(0.42))
                            Text("Настройки").font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(.white)
                        }
                        .padding(.top, 14)
                        NavigationLink(value: NEXOSettingsDestination.authorizations) {
                            accountCard
                        }
                        .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 10) {
                            sectionLabel("УВЕДОМЛЕНИЯ")
                            notificationToggle(title: "Звук", subtitle: "Звук при новых сообщениях", isOn: $soundEnabled, symbol: "speaker.wave.2.fill")
                            notificationToggle(title: "Предпросмотр сообщений", subtitle: "Текст сообщений в уведомлениях", isOn: $previewEnabled, symbol: "text.bubble.fill")
                            notificationToggle(title: "Вибрация", subtitle: "Вибрация при уведомлениях", isOn: $vibrationEnabled, symbol: "iphone.radiowaves.left.and.right")
                            Text("Параметры действуют на этом устройстве. Фоновые уведомления появятся позже.")
                                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.38)).lineSpacing(3).padding(.horizontal, 3)
                        }
                        NEXOGlassAppearanceSettings()
                        VStack(alignment: .leading, spacing: 10) {
                            sectionLabel("КОНФИДЕНЦИАЛЬНОСТЬ")
                            NavigationLink(value: NEXOSettingsDestination.privacy) {
                                settingsRowContent(title: "Настройки приватности", subtitle: "Кто видит профиль и активность", symbol: "lock.shield", tint: Color.nexoPurple)
                            }
                            .buttonStyle(.plain)
                            NavigationLink(value: NEXOSettingsDestination.privacyDocument) {
                                settingsRowContent(title: "Политика конфиденциальности", subtitle: "Как используются и хранятся данные", symbol: "doc.text", tint: Color.white.opacity(0.82))
                            }
                            .buttonStyle(.plain)
                            NavigationLink(value: NEXOSettingsDestination.processingDocument) {
                                settingsRowContent(title: "Обработка данных", subtitle: "Согласие и права пользователя", symbol: "doc.text.magnifyingglass", tint: Color.white.opacity(0.82))
                            }
                            .buttonStyle(.plain)
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            sectionLabel("ПРИЛОЖЕНИЕ")
                            NavigationLink(value: NEXOSettingsDestination.about) {
                                settingsRowContent(title: "О NEXO", subtitle: "Информация о приложении", symbol: "circle.hexagongrid", tint: Color.white.opacity(0.82))
                            }
                            .buttonStyle(.plain)
                        }
                        Button { isSignOutConfirmationPresented = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "rectangle.portrait.and.arrow.right").font(.system(size: 15, weight: .semibold))
                                Text("Выйти из аккаунта").font(.system(size: 14, weight: .semibold))
                                Spacer()
                            }
                            .foregroundStyle(Color.red.opacity(0.9))
                            .padding(17)
                            .nexoGlassSurface(cornerRadius: 19)
                        }
                        .buttonStyle(.plain)
                        Text("NEXO · Твоё пространство. Твои связи.")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.28))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 2)
                            .padding(.bottom, 24)
                    }
                    .padding(.horizontal, 20)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }.font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.82))
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationDestination(for: NEXOSettingsDestination.self) { destination in
                switch destination {
                case .authorizations: NEXOAuthorizationsView()
                case .privacy: NEXOPrivacySettingsView()
                case .privacyDocument: NEXOLegalDocumentsView(document: .privacy)
                case .processingDocument: NEXOLegalDocumentsView(document: .processing)
                case .about: NEXOAboutView()
                }
            }
            .confirmationDialog("Выйти из NEXO?", isPresented: $isSignOutConfirmationPresented, titleVisibility: .visible) {
                Button("Выйти", role: .destructive) {
                    dismiss()
                    onSignOut()
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Чтобы вернуться, потребуется снова войти в аккаунт.")
            }
        }
        .tint(Color.nexoPurple)
    }

    private var accountCard: some View {
        HStack(spacing: 13) {
            Image(systemName: "key.horizontal.fill")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(Color.nexoPurple)
                .frame(width: 54, height: 54)
                .background(.white.opacity(0.06), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text("Авторизации").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                Text("Способ входа, устройство и время").font(.system(size: 12)).foregroundStyle(.white.opacity(0.48)).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.35))
        }
        .padding(17)
        .nexoGlassSurface(cornerRadius: 22)
    }

    private func notificationToggle(title: String, subtitle: String, isOn: Binding<Bool>, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(Color.nexoPurple)
                .frame(width: 40, height: 40).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.43))
            }
            Spacer(minLength: 4)
            Toggle(title, isOn: isOn).labelsHidden().tint(Color.nexoPurple)
        }
        .padding(14).nexoGlassSurface(cornerRadius: 19)
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title).font(.system(size: 10, weight: .bold)).tracking(2).foregroundStyle(.white.opacity(0.38)).padding(.horizontal, 3)
    }

    private func settingsRow(title: String, subtitle: String, symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            settingsRowContent(title: title, subtitle: subtitle, symbol: symbol, tint: tint)
        }
        .buttonStyle(.plain)
    }

    private func settingsRowContent(title: String, subtitle: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 13) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(tint)
                .frame(width: 42, height: 42).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).multilineTextAlignment(.leading)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.43)).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.3))
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .nexoGlassSurface(cornerRadius: 19)
        .contentShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
    }
}

private enum NEXOPrivacyVisibility: String, CaseIterable, Identifiable {
    case everyone
    case contacts
    case nobody

    var id: String { rawValue }

    var title: String {
        switch self {
        case .everyone: return "Все"
        case .contacts: return "Контакты"
        case .nobody: return "Никто"
        }
    }
}

private struct NEXOPrivacySettingsRecord: Decodable, Sendable {
    let id: UUID
    let profileVisibility: String
    let onlineStatusVisibility: String
    let lastSeenVisibility: String
    let activityVisibility: String
    let showProfileVisitors: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case profileVisibility = "profile_visibility"
        case onlineStatusVisibility = "online_status_visibility"
        case lastSeenVisibility = "last_seen_visibility"
        case activityVisibility = "activity_visibility"
        case showProfileVisitors = "show_profile_visitors"
    }
}

private struct NEXOPrivacySettingsInsert: Encodable, Sendable {
    let id: UUID
    let profileVisibility: String
    let onlineStatusVisibility: String
    let lastSeenVisibility: String
    let activityVisibility: String
    let showProfileVisitors: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case profileVisibility = "profile_visibility"
        case onlineStatusVisibility = "online_status_visibility"
        case lastSeenVisibility = "last_seen_visibility"
        case activityVisibility = "activity_visibility"
        case showProfileVisitors = "show_profile_visitors"
    }
}

private struct NEXOPrivacySettingsUpdate: Encodable, Sendable {
    let profileVisibility: String
    let onlineStatusVisibility: String
    let lastSeenVisibility: String
    let activityVisibility: String
    let showProfileVisitors: Bool
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case profileVisibility = "profile_visibility"
        case onlineStatusVisibility = "online_status_visibility"
        case lastSeenVisibility = "last_seen_visibility"
        case activityVisibility = "activity_visibility"
        case showProfileVisitors = "show_profile_visitors"
        case updatedAt = "updated_at"
    }
}

@MainActor
private final class NEXOPrivacySettingsViewModel: ObservableObject {
    @Published var profileVisibility: NEXOPrivacyVisibility = .contacts
    @Published var onlineStatusVisibility: NEXOPrivacyVisibility = .contacts
    @Published var lastSeenVisibility: NEXOPrivacyVisibility = .contacts
    @Published var activityVisibility: NEXOPrivacyVisibility = .nobody
    @Published var showProfileVisitors = false
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false
    @Published var errorMessage: String?
    @Published private(set) var savedMessage: String?

    private let supabase = NEXOSupabase.client

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let user = try await supabase.auth.session.user
            let rows: [NEXOPrivacySettingsRecord] = try await supabase
                .from("user_privacy_settings")
                .select()
                .eq("id", value: user.id)
                .execute()
                .value

            if let record = rows.first {
                profileVisibility = NEXOPrivacyVisibility(rawValue: record.profileVisibility) ?? .contacts
                onlineStatusVisibility = NEXOPrivacyVisibility(rawValue: record.onlineStatusVisibility) ?? .contacts
                lastSeenVisibility = NEXOPrivacyVisibility(rawValue: record.lastSeenVisibility) ?? .contacts
                activityVisibility = NEXOPrivacyVisibility(rawValue: record.activityVisibility) ?? .nobody
                showProfileVisitors = record.showProfileVisitors
            } else {
                try await supabase
                    .from("user_privacy_settings")
                    .insert(
                        NEXOPrivacySettingsInsert(
                            id: user.id,
                            profileVisibility: profileVisibility.rawValue,
                            onlineStatusVisibility: onlineStatusVisibility.rawValue,
                            lastSeenVisibility: lastSeenVisibility.rawValue,
                            activityVisibility: activityVisibility.rawValue,
                            showProfileVisitors: showProfileVisitors
                        )
                    )
                    .execute()
            }
        } catch {
            errorMessage = "Не удалось загрузить настройки приватности. Проверь подключение и попробуй ещё раз."
        }
    }

    func save() async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        errorMessage = nil
        savedMessage = nil
        defer { isSaving = false }

        do {
            let user = try await supabase.auth.session.user
            try await supabase
                .from("user_privacy_settings")
                .update(
                    NEXOPrivacySettingsUpdate(
                        profileVisibility: profileVisibility.rawValue,
                        onlineStatusVisibility: onlineStatusVisibility.rawValue,
                        lastSeenVisibility: lastSeenVisibility.rawValue,
                        activityVisibility: activityVisibility.rawValue,
                        showProfileVisitors: showProfileVisitors,
                        updatedAt: Date()
                    )
                )
                .eq("id", value: user.id)
                .execute()
            savedMessage = "Настройки сохранены"
            return true
        } catch {
            errorMessage = "Не удалось сохранить настройки. Попробуй ещё раз."
            return false
        }
    }
}

private struct NEXOPrivacySettingsView: View {
    @StateObject private var viewModel = NEXOPrivacySettingsViewModel()

    var body: some View {
        ZStack {
            NEXOAtmosphereBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 17) {
                    Text("КТО МОЖЕТ ВИДЕТЬ ТЕБЯ")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(2.2)
                        .foregroundStyle(.white.opacity(0.4))
                        .padding(.top, 18)

                    VStack(spacing: 0) {
                        visibilityRow(
                            title: "Профиль",
                            subtitle: "Кто может открыть твою страницу",
                            symbol: "person.crop.circle",
                            selection: $viewModel.profileVisibility
                        )
                        privacyDivider
                        visibilityRow(
                            title: "Статус «в сети»",
                            subtitle: "Кому показывать присутствие",
                            symbol: "circle.fill",
                            selection: $viewModel.onlineStatusVisibility
                        )
                        privacyDivider
                        visibilityRow(
                            title: "Последнее посещение",
                            subtitle: "Кому показывать время активности",
                            symbol: "clock",
                            selection: $viewModel.lastSeenVisibility
                        )
                        privacyDivider
                        visibilityRow(
                            title: "Активность",
                            subtitle: "Кому доступна твоя активность",
                            symbol: "waveform.path",
                            selection: $viewModel.activityVisibility
                        )
                    }
                    .padding(.horizontal, 15)
                    .nexoGlassSurface(cornerRadius: 21)

                    Toggle(isOn: $viewModel.showProfileVisitors) {
                        HStack(spacing: 12) {
                            Image(systemName: "eye")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Color.nexoPurple)
                                .frame(width: 40, height: 40)
                                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("История посетителей")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("Разрешить отображение просмотров профиля")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.43))
                            }
                        }
                    }
                    .tint(Color.nexoPurple)
                    .padding(15)
                    .nexoGlassSurface(cornerRadius: 19)

                    Text("Настройки профиля уже действуют. Некоторые параметры статуса и активности пока не влияют на видимость.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                        .lineSpacing(4)
                        .padding(.horizontal, 3)

                    Text("БЕЗОПАСНОСТЬ")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(2.2)
                        .foregroundStyle(.white.opacity(0.4))
                        .padding(.top, 4)

                    privacyCard(
                        symbol: "person.2.fill",
                        title: "Доступ к перепискам",
                        detail: "Сообщения и вложения хранятся в инфраструктуре NEXO. Доступ к материалам чата ограничивается участниками соответствующего разговора."
                    )
                    privacyCard(
                        symbol: "key.fill",
                        title: "Сквозное шифрование",
                        detail: "Сквозное шифрование (E2EE) пока не реализовано. Не отправляй через NEXO пароли, финансовые данные и другую особо чувствительную информацию."
                    )

                    if viewModel.isLoading {
                        ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.vertical, 8)
                    }

                    if let message = viewModel.errorMessage {
                        Label(message, systemImage: "exclamationmark.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(.red.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let message = viewModel.savedMessage {
                        Label(message, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.nexoPurple)
                    }

                    Button {
                        Task { await viewModel.save() }
                    } label: {
                        HStack(spacing: 9) {
                            if viewModel.isSaving {
                                ProgressView().tint(.black)
                            } else {
                                Image(systemName: "checkmark")
                            }
                            Text(viewModel.isSaving ? "Сохраняем…" : "Сохранить настройки")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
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
                    .buttonStyle(.plain)
                    .disabled(viewModel.isLoading || viewModel.isSaving)
                    .opacity(viewModel.isLoading ? 0.6 : 1)
                    .padding(.top, 3)
                    .padding(.bottom, 28)
                }
                .padding(.horizontal, 20)
            }
        }
        .task { await viewModel.load() }
        .navigationTitle("Конфиденциальность")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private var privacyDivider: some View {
        Rectangle()
            .fill(.white.opacity(0.075))
            .frame(height: 1)
            .padding(.leading, 52)
    }

    private func visibilityRow(
        title: String,
        subtitle: String,
        symbol: String,
        selection: Binding<NEXOPrivacyVisibility>
    ) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.nexoPurple)
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.white.opacity(0.42))
            }
            Spacer(minLength: 3)
            Picker(title, selection: selection) {
                ForEach(NEXOPrivacyVisibility.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.menu)
            .tint(.white.opacity(0.86))
            .labelsHidden()
            .fixedSize()
        }
        .padding(.vertical, 12)
    }

    private func privacyCard(symbol: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.57))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(17)
        .nexoGlassSurface(cornerRadius: 20)
    }
}

private struct NEXOAboutView: View {
    var body: some View {
        ZStack {
            NEXOAtmosphereBackground()
            VStack(spacing: 16) {
                Spacer()
                Image(systemName: "circle.hexagongrid.fill")
                    .font(.system(size: 52, weight: .ultraLight))
                    .foregroundStyle(LinearGradient(colors: [.white, Color.nexoSilver.opacity(0.52)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: Color.nexoPurple.opacity(0.2), radius: 22)
                Text("NEXO").font(.system(size: 27, weight: .semibold, design: .rounded)).tracking(6).foregroundStyle(.white)
                Text("Твоё пространство. Твои связи.").font(.system(size: 13)).foregroundStyle(.white.opacity(0.5))
                Text("iPhone · iOS 17 и новее").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.32))
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("О приложении").navigationBarTitleDisplayMode(.inline).toolbarBackground(.hidden, for: .navigationBar)
    }
}
 
private struct NEXOAuthEvent: Decodable, Identifiable, Sendable {
    let id: UUID
    let provider: String
    let deviceName: String
    let osVersion: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case provider
        case deviceName = "device_name"
        case osVersion = "os_version"
        case createdAt = "created_at"
    }
}

@MainActor
private final class NEXOAuthorizationsViewModel: ObservableObject {
    @Published private(set) var events: [NEXOAuthEvent] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let user = try await NEXOSupabase.client.auth.session.user
            events = try await NEXOSupabase.client
                .from("user_auth_events")
                .select()
                .eq("user_id", value: user.id)
                .order("created_at", ascending: false)
                .limit(30)
                .execute()
                .value
        } catch {
            errorMessage = "Не удалось загрузить историю входов."
        }
    }
}

private struct NEXOAuthorizationsView: View {
    @StateObject private var viewModel = NEXOAuthorizationsViewModel()

    var body: some View {
        ZStack {
            NEXOAtmosphereBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Последние входы")
                        .font(.system(size: 25, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.top, 18)
                    Text("Последние входы в аккаунт.")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.5))
                    if viewModel.isLoading && viewModel.events.isEmpty {
                        ProgressView().tint(.white).padding(.top, 20)
                    }
                    ForEach(viewModel.events) { event in
                        HStack(spacing: 13) {
                            Image(systemName: "iphone")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(Color.nexoPurple)
                                .frame(width: 46, height: 46)
                                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(event.provider)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(event.deviceName)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.62))
                                Text(event.osVersion)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.38))
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(event.createdAt, style: .date)
                                Text(event.createdAt, style: .time)
                            }
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.48))
                        }
                        .padding(14)
                        .nexoGlassSurface(cornerRadius: 18)
                    }
                    if viewModel.events.isEmpty && !viewModel.isLoading {
                        Text("Здесь появятся твои следующие входы.")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.48))
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .nexoGlassSurface(cornerRadius: 18)
                    }
                    if let error = viewModel.errorMessage {
                        Text(error).font(.system(size: 12)).foregroundStyle(.red.opacity(0.9))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
        }
        .task { await viewModel.load() }
        .navigationTitle("Авторизации")
        .navigationBarTitleDisplayMode(.inline)
    }
}


private struct NEXOGlassAppearanceSettings: View {
    @AppStorage("nexo.appearance.glassLevel") private var storedLevel = NEXOGlassLevel.medium.rawValue

    private var selectedLevel: NEXOGlassLevel {
        NEXOGlassLevel(rawValue: storedLevel) ?? .medium
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("ВНЕШНИЙ ВИД")
                .font(.system(size: 10, weight: .bold))
                .tracking(2)
                .foregroundStyle(.white.opacity(0.38))
                .padding(.horizontal, 3)

            VStack(spacing: 9) {
                ForEach(NEXOGlassLevel.allCases) { level in
                    Button {
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                            storedLevel = level.rawValue
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: level.symbol)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(level == selectedLevel ? Color.nexoPurple : .white.opacity(0.7))
                                .frame(width: 42, height: 42)
                                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(level.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(level.subtitle)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.46))
                            }
                            Spacer(minLength: 4)
                            if level == selectedLevel {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundStyle(Color.nexoPurple)
                            }
                        }
                        .padding(12)
                        .background {
                            if level == selectedLevel {
                                RoundedRectangle(cornerRadius: 17, style: .continuous)
                                    .fill(Color.nexoPurple.opacity(0.10))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                                            .strokeBorder(Color.nexoPurple.opacity(0.36), lineWidth: 0.9)
                                    }
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(9)
            .nexoGlassSurface(cornerRadius: 22)

            Text("Изменения применяются сразу ко всем стеклянным элементам интерфейса.")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.38))
                .padding(.horizontal, 3)
        }
    }
}
