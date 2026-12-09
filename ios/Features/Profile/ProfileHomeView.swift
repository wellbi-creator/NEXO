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

private struct NEXOProfile: Codable, Sendable, Identifiable {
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

private struct NEXOProfileUpdate: Encodable, Sendable {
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

    var body: some View {
        ZStack {
            Color.nexoObsidian.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 22) {
                    HStack {
                        Text("NEXO")
                            .font(.system(size: 13, weight: .semibold))
                            .tracking(4)
                            .foregroundStyle(.white.opacity(0.55))
                        Spacer()
                        Button {
                            isEditorPresented = true
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay(Circle().stroke(.white.opacity(0.14), lineWidth: 1))
                        }
                        .accessibilityLabel("Редактировать профиль")
                    }

                    VStack(spacing: 13) {
                        ZStack {
                            Circle()
                                .fill(.white.opacity(0.07))
                                .frame(width: 112, height: 112)
                            Circle()
                                .stroke(.white.opacity(0.22), lineWidth: 1)
                                .frame(width: 112, height: 112)
                            Image(systemName: "person.crop.circle.fill")
                                .font(.system(size: 72, weight: .ultraLight))
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [.white, Color.nexoSilver.opacity(0.55)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        }

                        Text(profileViewModel.profile?.displayName ?? "Твой профиль")
                            .font(.system(size: 25, weight: .semibold))
                            .foregroundStyle(.white)

                        if let username = profileViewModel.profile?.username, !username.isEmpty {
                            Text("@\(username)")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white.opacity(0.58))
                        } else {
                            Text("Добавь свой username")
                                .font(.system(size: 14))
                                .foregroundStyle(.white.opacity(0.42))
                        }

                        Text(profileViewModel.profile?.bio.isEmpty == false
                             ? profileViewModel.profile?.bio ?? ""
                             : "Здесь будет твоё описание")
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.65))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .stroke(.white.opacity(0.12), lineWidth: 1)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        Text("АККАУНТ")
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(2)
                            .foregroundStyle(.white.opacity(0.42))

                        Label(authViewModel.email ?? "Google аккаунт", systemImage: "envelope")
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.78))

                        Button {
                            Task { await authViewModel.signOut() }
                        } label: {
                            Label("Выйти из аккаунта", systemImage: "rectangle.portrait.and.arrow.right")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.red.opacity(0.9))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 5)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                    if profileViewModel.isLoading {
                        ProgressView()
                            .tint(.white)
                    }

                    if let message = profileViewModel.errorMessage {
                        Text(message)
                            .font(.system(size: 13))
                            .foregroundStyle(.red.opacity(0.9))
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(22)
            }
        }
        .task {
            await profileViewModel.loadProfile()
        }
        .sheet(isPresented: $isEditorPresented) {
            ProfileEditSheet(viewModel: profileViewModel)
                .preferredColorScheme(.dark)
        }
    }
}

private struct ProfileEditSheet: View {
    @ObservedObject var viewModel: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var displayName = ""
    @State private var bio = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Основное") {
                    TextField("Имя", text: $displayName)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .onChange(of: displayName) { _, value in
                            if value.count > 40 { displayName = String(value.prefix(40)) }
                        }

                    TextField("@username", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: username) { _, value in
                            if value.count > 25 { username = String(value.prefix(25)) }
                        }

                    Text("3–24 символа: a–z, 0–9 и нижнее подчёркивание.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("О себе") {
                    TextField("Расскажи немного о себе", text: $bio, axis: .vertical)
                        .lineLimit(3...5)
                        .onChange(of: bio) { _, value in
                            if value.count > 160 { bio = String(value.prefix(160)) }
                        }
                    Text("\(bio.count)/160")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

                if let message = viewModel.errorMessage {
                    Section {
                        Text(message)
                            .foregroundStyle(.red)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.nexoObsidian)
            .navigationTitle("Редактировать профиль")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(viewModel.isSaving ? "Сохраняем…" : "Сохранить") {
                        Task {
                            if await viewModel.saveProfile(
                                username: username,
                                displayName: displayName,
                                bio: bio
                            ) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(viewModel.isSaving)
                }
            }
            .onAppear {
                username = viewModel.profile?.username ?? ""
                displayName = viewModel.profile?.displayName ?? ""
                bio = viewModel.profile?.bio ?? ""
            }
        }
    }
}
