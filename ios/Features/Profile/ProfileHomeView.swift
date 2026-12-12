import Combine
import Foundation
@preconcurrency import Supabase
import PhotosUI
import UIKit
import SwiftUI

@MainActor
final class ProfileViewModel: ObservableObject {
    @Published private(set) var profile: NEXOProfile?
    @Published private(set) var avatarURL: URL?
    @Published private(set) var bannerURL: URL?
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
            avatarURL = try await Self.signedMediaURL(for: loaded.avatarStoragePath, client: supabase)
            bannerURL = try await Self.signedMediaURL(for: loaded.bannerStoragePath, client: supabase)
        } catch {
            errorMessage = "Не удалось загрузить профиль. Проверь подключение и попробуй ещё раз."
        }
    }

    func uploadProfileImage(_ data: Data, isBanner: Bool) async -> Bool {
        guard !isSaving, let image = UIImage(data: data), let cgImage = image.cgImage else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            let user = try await supabase.auth.session.user
            let maxDimension: CGFloat = isBanner ? 1800 : 1200
            let scale = min(1, maxDimension / max(image.size.width, image.size.height))
            let targetSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let renderer = UIGraphicsImageRenderer(size: targetSize)
            let jpeg = renderer.jpegData(withCompressionQuality: 0.84) { _ in
                UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
                    .draw(in: CGRect(origin: .zero, size: targetSize))
            }
            let kind = isBanner ? "banner" : "avatar"
            let path = "\(user.id.uuidString)/\(kind)-\(UUID().uuidString).jpg"
            try await supabase.storage
                .from("profile-media")
                .upload(path: path, file: jpeg, options: FileOptions(contentType: "image/jpeg", upsert: false))

            let update = isBanner
                ? NEXOProfileMediaUpdate(avatarStoragePath: profile?.avatarStoragePath, bannerStoragePath: path)
                : NEXOProfileMediaUpdate(avatarStoragePath: path, bannerStoragePath: profile?.bannerStoragePath)
            try await supabase.from("profiles").update(update).eq("id", value: user.id).execute()

            let signedURL = try await supabase.storage
                .from("profile-media")
                .createSignedURL(path: path, expiresIn: 3600)
            if isBanner { bannerURL = signedURL }
            else { avatarURL = signedURL }
            if let current = profile {
                profile = NEXOProfile(
                    id: current.id,
                    username: current.username,
                    displayName: current.displayName,
                    bio: current.bio,
                    avatarStoragePath: isBanner ? current.avatarStoragePath : path,
                    bannerStoragePath: isBanner ? path : current.bannerStoragePath
                )
            }
            return true
        } catch {
            errorMessage = "Не удалось загрузить изображение. Попробуй ещё раз."
            return false
        }
    }

    private static func signedMediaURL(for path: String?, client: SupabaseClient) async throws -> URL? {
        guard let path else { return nil }
        return try await client.storage
            .from("profile-media")
            .createSignedURL(path: path, expiresIn: 3600)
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
                bio: cleanBio,
                avatarStoragePath: profile?.avatarStoragePath,
                bannerStoragePath: profile?.bannerStoragePath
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
    let avatarStoragePath: String?
    let bannerStoragePath: String?

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case bio
        case avatarStoragePath = "avatar_storage_path"
        case bannerStoragePath = "banner_storage_path"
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

private struct NEXOProfileMediaUpdate: Encodable, Sendable {
    let avatarStoragePath: String?
    let bannerStoragePath: String?

    enum CodingKeys: String, CodingKey {
        case avatarStoragePath = "avatar_storage_path"
        case bannerStoragePath = "banner_storage_path"
    }
}

struct ProfileHomeView: View {
    @ObservedObject var authViewModel: AuthViewModel
    @StateObject private var profileViewModel = ProfileViewModel()
    @State private var isEditorPresented = false
    @State private var isSettingsPresented = false
    @State private var avatarPickerItem: PhotosPickerItem?
    @State private var bannerPickerItem: PhotosPickerItem?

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

                    settingsCard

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
        .onChange(of: avatarPickerItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                _ = await profileViewModel.uploadProfileImage(data, isBanner: false)
            }
        }
        .onChange(of: bannerPickerItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                _ = await profileViewModel.uploadProfileImage(data, isBanner: true)
            }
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
                isEditorPresented = true
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .nexoGlassCircle(size: 46)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Изменить профиль")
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
                    .overlay {
                        if let url = profileViewModel.bannerURL {
                            AsyncImage(url: url) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Color.clear
                            }
                            .frame(height: 116)
                            .clipped()
                        }
                    }

                PhotosPicker(selection: $bannerPickerItem, matching: .images) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(11)
                        .background(.black.opacity(0.34), in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 0.8))
                        .padding(12)
                }
                .accessibilityLabel("Изменить обложку")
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

                    if let url = profileViewModel.avatarURL {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Image(systemName: "person.crop.circle.fill")
                                .font(.system(size: 72, weight: .ultraLight))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        .frame(width: 100, height: 100)
                        .clipShape(Circle())
                    } else {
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
                }
                .overlay(alignment: .bottomTrailing) {
                    PhotosPicker(selection: $avatarPickerItem, matching: .images) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 31, height: 31)
                            .background(Color.nexoPurple, in: Circle())
                            .overlay(Circle().strokeBorder(.white.opacity(0.75), lineWidth: 1))
                    }
                    .offset(x: -3, y: -3)
                    .accessibilityLabel("Изменить аватар")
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

                if profileViewModel.isSaving {
                    ProgressView().tint(.white).padding(.top, 5)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 18)
            .padding(.bottom, 22)
        }
        .nexoGlassSurface(cornerRadius: 27)
    }

    private var settingsCard: some View {
        Button {
            isSettingsPresented = true
        } label: {
            HStack(spacing: 13) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Color.nexoPurple)
                    .frame(width: 42, height: 42)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Настройки")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Конфиденциальность, уведомления и аккаунт")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.43))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.3))
            }
            .padding(15)
            .nexoGlassSurface(cornerRadius: 19)
        }
        .buttonStyle(.plain)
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
