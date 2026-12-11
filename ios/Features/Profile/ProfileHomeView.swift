import Combine
import Foundation
@preconcurrency import Supabase
import SwiftUI

@MainActor
final class ProfileViewModel: ObservableObject {
    @Published private(set) var profile: NEXOProfile?
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false
    @Published var errorMessage: String?

    private let supabase = NEXOSupabase.client

    func loadProfile() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let user = try await supabase.auth.session.user
            let loaded: NEXOProfile = try await supabase
                .from("profiles")
                .select()
                .eq("id", value: user.id)
                .single()
                .execute()
                .value
            profile = loaded
        } catch {
            errorMessage = "Не удалось загрузить профиль. Проверь подключение и попробуй ещё раз."
        }
    }

    func saveProfile(username: String, displayName: String, bio: String) async -> Bool {
        guard !isSaving else { return false }

        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "@", with: "")
            .lowercased()
        let cleanUsername = rawUsername.isEmpty ? nil : rawUsername

        guard !cleanName.isEmpty, cleanName.count <= 40 else {
            errorMessage = "Имя должно содержать от 1 до 40 символов."
            return false
        }
        guard cleanBio.count <= 160 else {
            errorMessage = "Описание не должно превышать 160 символов."
            return false
        }
        if let cleanUsername,
           cleanUsername.range(of: "^[a-z0-9_]{3,24}$", options: .regularExpression) == nil {
            errorMessage = "Username: 3–24 символа, только латинские буквы, цифры и _."
            return false
        }

        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            let user = try await supabase.auth.session.user
            try await supabase
                .from("profiles")
                .update(
                    NEXOProfileUpdate(
                        username: cleanUsername,
                        displayName: cleanName,
                        bio: cleanBio
                    )
                )
                .eq("id", value: user.id)
                .execute()

            profile = NEXOProfile(
                id: user.id,
                username: cleanUsername,
                displayName: cleanName,
                bio: cleanBio
            )
            return true
        } catch {
            errorMessage = "Не удалось сохранить профиль. Возможно, этот username уже занят."
            return false
        }
    }
}

struct NEXOProfile: Codable, Sendable, Identifiable {
    let id: UUID
    let username: String?
    let displayName: String
    let bio: String

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case bio
    }
}

struct NEXOProfileUpdate: Encodable, Sendable {
    let username: String?
    let displayName: String
    let bio: String

    enum CodingKeys: String, CodingKey {
        case username
        case displayName = "display_name"
        case bio
    }
}

struct ProfileHomeView: View {
    @ObservedObject var authViewModel: AuthViewModel
    @StateObject private var profileViewModel = ProfileViewModel()
    @State private var isEditorPresented = false
    @State private var isSettingsPresented = false

    private var displayName: String {
        profileViewModel.profile?.displayName ?? "Твой профиль"
    }

    var body: some View {
        ZStack {
            NEXOAtmosphereBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    header

                    profileHero

                    accountCard

                    if profileViewModel.isLoading {
                        ProgressView().tint(.white).padding(.vertical, 8)
                    }

                    if let message = profileViewModel.errorMessage {
                        Label(message, systemImage: "exclamationmark.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(.red.opacity(0.9))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 30)
            }
        }
        .task {
            await profileViewModel.loadProfile()
        }
        .sheet(isPresented: $isEditorPresented) {
            ProfileEditSheet(viewModel: profileViewModel)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(30)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $isSettingsPresented) {
            NEXOSettingsHomeView(
                email: authViewModel.email,
                onEditProfile: {
                    isSettingsPresented = false
                    isEditorPresented = true
                },
                onSignOut: {
                    Task { await authViewModel.signOut() }
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(30)
            .preferredColorScheme(.dark)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("NEXO")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(4)
                    .foregroundStyle(.white.opacity(0.42))
                Text("Профиль")
                    .font(.system(size: 31, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }

            Spacer()

            Button {
                isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .nexoGlassCircle(size: 46)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Настройки")
        }
    }

    private var profileHero: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 25, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.nexoPurple.opacity(0.48),
                                Color(red: 0.22, green: 0.22, blue: 0.34).opacity(0.72),
                                Color.white.opacity(0.035)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(alignment: .topLeading) {
                        Circle()
                            .fill(.white.opacity(0.13))
                            .frame(width: 150, height: 150)
                            .blur(radius: 42)
                            .offset(x: -28, y: -76)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 25, style: .continuous)
                            .strokeBorder(.white.opacity(0.16), lineWidth: 0.8)
                    }
                    .frame(height: 116)
                    .clipped()

                Image(systemName: "sparkle")
                    .font(.system(size: 17, weight: .light))
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(17)
            }

            VStack(spacing: 11) {
                ZStack {
                    Circle()
                        .fill(Color.nexoPurple.opacity(0.28))
                        .frame(width: 112, height: 112)
                        .blur(radius: 17)

                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 104, height: 104)
                        .overlay {
                            Circle().strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.82), Color.nexoPurple.opacity(0.48), .white.opacity(0.18)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.4
                            )
                        }

                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 72, weight: .ultraLight))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.white, Color.nexoSilver.opacity(0.56)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                .offset(y: -48)
                .padding(.bottom, -43)

                Text(displayName)
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.nexoPurple)
                        .frame(width: 6, height: 6)
                    Text(profileViewModel.profile?.username.map { "@\($0)" } ?? "Добавь свой username")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                }

                Text(profileViewModel.profile?.bio.isEmpty == false
                     ? profileViewModel.profile?.bio ?? ""
                     : "Расскажи немного о себе")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.66))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .frame(maxWidth: 270)
                    .padding(.top, 2)

                Button {
                    isEditorPresented = true
                } label: {
                    Label("Изменить профиль", systemImage: "pencil")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 40)
                        .background(.white.opacity(0.09), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.17), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .padding(.top, 7)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 18)
            .padding(.bottom, 22)
        }
        .nexoGlassSurface(cornerRadius: 27)
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("АККАУНТ")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(2.2)
                    .foregroundStyle(.white.opacity(0.42))
                Spacer()
                Image(systemName: "lock.shield")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.42))
            }

            HStack(spacing: 12) {
                Image(systemName: "envelope.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.82))
                    .frame(width: 38, height: 38)
                    .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Электронная почта")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.42))
                    Text(authViewModel.email ?? "Google аккаунт")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.86))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.nexoPurple.opacity(0.95))
            }

            Rectangle()
                .fill(.white.opacity(0.08))
                .frame(height: 1)

            Button {
                Task { await authViewModel.signOut() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 14, weight: .medium))
                    Text("Выйти из аккаунта")
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.32))
                }
                .foregroundStyle(Color.red.opacity(0.88))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(19)
        .nexoGlassSurface(cornerRadius: 23)
    }
}

private struct ProfileEditSheet: View {
    @ObservedObject var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var displayName = ""
    @State private var bio = ""

    var body: some View {
        ZStack {
            NEXOAtmosphereBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 19) {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("НАСТРОЙКИ ПРОФИЛЯ")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(2.2)
                                .foregroundStyle(.white.opacity(0.42))
                            Text("Твои данные")
                                .font(.system(size: 27, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        Spacer()
                        Button("Готово") { dismiss() }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                    .padding(.top, 18)

                    VStack(alignment: .leading, spacing: 14) {
                        editField(title: "Имя", hint: "Как тебя называть") {
                            TextField("Имя", text: $displayName)
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled()
                                .onChange(of: displayName) { _, value in
                                    if value.count > 40 { displayName = String(value.prefix(40)) }
                                }
                        }

                        editField(title: "USERNAME", hint: "Уникальное имя в NEXO") {
                            HStack(spacing: 4) {
                                Text("@").foregroundStyle(.white.opacity(0.42))
                                TextField("username", text: $username)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .onChange(of: username) { _, value in
                                        if value.count > 25 { username = String(value.prefix(25)) }
                                    }
                            }
                        }
                        Text("3–24 символа: латинские буквы, цифры и нижнее подчёркивание.")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.4))
                            .padding(.horizontal, 3)
                    }
                    .padding(17)
                    .nexoGlassSurface(cornerRadius: 22)

                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            Text("О СЕБЕ")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(2)
                                .foregroundStyle(.white.opacity(0.48))
                            Spacer()
                            Text("\(bio.count)/160")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.38))
                        }

                        TextField("Расскажи немного о себе", text: $bio, axis: .vertical)
                            .font(.system(size: 14))
                            .foregroundStyle(.white)
                            .lineLimit(4...6)
                            .onChange(of: bio) { _, value in
                                if value.count > 160 { bio = String(value.prefix(160)) }
                            }
                    }
                    .padding(17)
                    .nexoGlassSurface(cornerRadius: 22)

                    if let message = viewModel.errorMessage {
                        Text(message)
                            .font(.system(size: 12))
                            .foregroundStyle(.red.opacity(0.9))
                            .padding(.horizontal, 4)
                    }

                    Button {
                        Task {
                            if await viewModel.saveProfile(
                                username: username,
                                displayName: displayName,
                                bio: bio
                            ) {
                                dismiss()
                            }
                        }
                    } label: {
                        HStack(spacing: 9) {
                            if viewModel.isSaving {
                                ProgressView().tint(.black)
                            } else {
                                Image(systemName: "checkmark")
                            }
                            Text(viewModel.isSaving ? "Сохраняем…" : "Сохранить изменения")
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(
                            LinearGradient(
                                colors: [Color.nexoPlatinum, Color.nexoSilver],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: Capsule()
                        )
                    }
                    .disabled(viewModel.isSaving)
                    .padding(.top, 3)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            username = viewModel.profile?.username ?? ""
            displayName = viewModel.profile?.displayName ?? ""
            bio = viewModel.profile?.bio ?? ""
        }
    }

    private func editField<Field: View>(
        title: String,
        hint: String,
        @ViewBuilder content: () -> Field
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .tracking(1.7)
                .foregroundStyle(.white.opacity(0.48))
            content()
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .tint(Color.nexoPurple)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(.white.opacity(0.09), lineWidth: 0.8)
                }
            if !hint.isEmpty {
                Text(hint)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.32))
            }
        }
    }
}
