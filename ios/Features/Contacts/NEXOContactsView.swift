import Combine
import Foundation
import SwiftUI

@MainActor
final class NEXOContactsViewModel: ObservableObject {
    @Published private(set) var contacts: [NEXOProfile] = []
    @Published private(set) var incomingRequests: [NEXOIncomingContactRequest] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isSending = false
    @Published var username = ""
    @Published var statusMessage: String?
    @Published var errorMessage: String?

    private let service = NEXOMessagingService()

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let loadedContacts = service.loadContacts()
            async let loadedRequests = service.loadPendingRequests()
            contacts = try await loadedContacts
            incomingRequests = try await loadedRequests
        } catch {
            errorMessage = "Не удалось загрузить контакты. Проверь подключение."
        }
    }

    func sendRequest() async {
        guard !isSending else { return }
        isSending = true
        errorMessage = nil
        statusMessage = nil
        defer { isSending = false }
        do {
            try await service.sendContactRequest(username: username)
            username = ""
            statusMessage = "Запрос отправлен."
            await load()
        } catch {
            errorMessage = "Не удалось отправить запрос. Проверь username и попробуй ещё раз."
        }
    }

    func respond(to request: NEXOContactRequest, accept: Bool) async {
        do {
            try await service.respondToContactRequest(id: request.id, accept: accept)
            statusMessage = accept ? "Контакт добавлен." : "Запрос отклонён."
            await load()
        } catch {
            errorMessage = "Не удалось обработать запрос. Обнови список и попробуй ещё раз."
        }
    }

    func createChat(with profile: NEXOProfile) async -> UUID? {
        do {
            return try await service.createDirectConversation(with: profile.id)
        } catch {
            errorMessage = "Не удалось открыть чат. Сначала добавь пользователя в контакты."
            return nil
        }
    }
}

struct ContactsHomeView: View {
    let onOpenConversation: (UUID, String) -> Void

    @StateObject private var viewModel = NEXOContactsViewModel()
    @State private var contactSearchText = ""

    private var filteredContacts: [NEXOProfile] {
        let query = contactSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return viewModel.contacts }
        return viewModel.contacts.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
                || ($0.username?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                NEXOAtmosphereBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("NEXO")
                                .font(.system(size: 11, weight: .semibold))
                                .tracking(4)
                                .foregroundStyle(.white.opacity(0.46))
                            Text("Контакты")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "person.badge.plus")
                                    .foregroundStyle(Color.nexoPurple)
                                Text("Добавить по username")
                                .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(.white)
                            }

                            HStack(spacing: 10) {
                                TextField("@username", text: $viewModel.username)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 15)
                                    .frame(height: 48)
                                    .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                                            .strokeBorder(.white.opacity(0.11), lineWidth: 0.8)
                                    }

                                Button {
                                    Task { await viewModel.sendRequest() }
                                } label: {
                                    if viewModel.isSending {
                                        ProgressView().tint(.black)
                                    } else {
                                        Image(systemName: "paperplane.fill")
                                            .font(.system(size: 16, weight: .semibold))
                                    }
                                }
                                .foregroundStyle(.black)
                                .frame(width: 48, height: 48)
                                .background(
                                    LinearGradient(colors: [Color.nexoPlatinum, Color.nexoSilver], startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                                )
                                .shadow(color: Color.nexoPurple.opacity(0.2), radius: 12, x: 0, y: 5)
                                .disabled(viewModel.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isSending)
                            }

                            Text("Можно отправить запрос, зная точный username. Поиск показывает только профили, разрешённые настройками приватности.")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                        .padding(18)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(.white.opacity(0.1), lineWidth: 1)
                        }

                        if let status = viewModel.statusMessage {
                            Text(status)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.green.opacity(0.9))
                        }

                        if !viewModel.incomingRequests.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                sectionTitle("Запросы")
                                ForEach(viewModel.incomingRequests) { item in
                                    HStack(spacing: 12) {
                                        avatar(for: item.profile)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.profile.displayName)
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundStyle(.white)
                                            Text("@\(item.profile.username ?? "user")")
                                                .font(.system(size: 12))
                                                .foregroundStyle(.white.opacity(0.48))
                                        }
                                        Spacer()
                                        Button {
                                            Task { await viewModel.respond(to: item.request, accept: false) }
                                        } label: {
                                            Image(systemName: "xmark")
                                                .foregroundStyle(.white.opacity(0.7))
                                                .frame(width: 34, height: 34)
                                                .background(.white.opacity(0.08), in: Circle())
                                        }
                                        Button {
                                            Task { await viewModel.respond(to: item.request, accept: true) }
                                        } label: {
                                            Image(systemName: "checkmark")
                                                .foregroundStyle(.black)
                                                .frame(width: 34, height: 34)
                                                .background(Color.nexoPlatinum, in: Circle())
                                        }
                                    }
                                    .padding(13)
                                    .nexoGlassSurface(cornerRadius: 19)
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .firstTextBaseline) {
                                sectionTitle("Мои контакты")
                                Spacer()
                                Text("\(viewModel.contacts.count)")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.48))
                            }

                            if !viewModel.contacts.isEmpty {
                                HStack(spacing: 10) {
                                    Image(systemName: "magnifyingglass")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.42))
                                    TextField("Найти контакт", text: $contactSearchText)
                                        .font(.system(size: 14))
                                        .foregroundStyle(.white)
                                        .tint(Color.nexoPurple)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                    if !contactSearchText.isEmpty {
                                        Button { contactSearchText = "" } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundStyle(.white.opacity(0.45))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Очистить поиск контактов")
                                    }
                                }
                                .padding(.horizontal, 14)
                                .frame(height: 44)
                                .nexoGlassSurface(cornerRadius: 16)
                            }

                            if viewModel.contacts.isEmpty {
                                Text("Пока нет контактов. Добавь пользователя по username.")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.white.opacity(0.48))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(18)
                                    .nexoGlassSurface(cornerRadius: 19)
                            } else {
                                if filteredContacts.isEmpty {
                                    Text("Контакты не найдены")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.white.opacity(0.48))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 22)
                                        .nexoGlassSurface(cornerRadius: 18)
                                }

                                ForEach(filteredContacts) { profile in
                                    HStack(spacing: 12) {
                                        avatar(for: profile)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(profile.displayName)
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundStyle(.white)
                                            Text("@\(profile.username ?? "user")")
                                                .font(.system(size: 12))
                                                .foregroundStyle(.white.opacity(0.48))
                                        }
                                        Spacer()
                                        Button {
                                            Task {
                                                if let id = await viewModel.createChat(with: profile) {
                                                    onOpenConversation(id, profile.displayName)
                                                }
                                            }
                                        } label: {
                                            Image(systemName: "bubble.left.fill")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .frame(width: 40, height: 40)
                                                .background(
                                                    LinearGradient(colors: [Color.nexoPurple.opacity(0.8), Color.nexoPurple.opacity(0.38)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                                    in: Circle()
                                                )
                                                .overlay { Circle().strokeBorder(.white.opacity(0.2), lineWidth: 0.8) }
                                                .shadow(color: Color.nexoPurple.opacity(0.18), radius: 9, x: 0, y: 4)
                                        }
                                        .accessibilityLabel("Написать")
                                    }
                                    .padding(13)
                                    .nexoGlassSurface(cornerRadius: 19)
                                }
                            }
                        }

                        if viewModel.isLoading {
                            ProgressView().tint(.white).frame(maxWidth: .infinity)
                        }
                        if let error = viewModel.errorMessage {
                            Text(error)
                                .font(.system(size: 13))
                                .foregroundStyle(.red.opacity(0.9))
                        }
                    }
                    .padding(22)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
        }
    }

    private func avatar(for profile: NEXOProfile) -> some View {
        let initials = profile.displayName
            .split(whereSeparator: { $0.isWhitespace })
            .prefix(2)
            .compactMap(\.first)
            .map(String.init)
            .joined()
            .uppercased()

        return ZStack {
            Circle()
                .fill(LinearGradient(
                    colors: [Color.nexoPurple.opacity(0.58), Color(red: 0.22, green: 0.23, blue: 0.34).opacity(0.78)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            Circle().strokeBorder(.white.opacity(0.24), lineWidth: 0.9)
            Text(initials.isEmpty ? "N" : initials)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: 44, height: 44)
        .shadow(color: Color.nexoPurple.opacity(0.16), radius: 8, x: 0, y: 3)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(2)
            .foregroundStyle(.white.opacity(0.42))
    }
}
