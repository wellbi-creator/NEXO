import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct NEXOGroupAvatarView: View {
    let url: String?
    let size: CGFloat

    var body: some View {
        Group {
            if let url, let imageURL = URL(string: url) {
                AsyncImage(url: imageURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            Circle().stroke(.white.opacity(0.16), lineWidth: 1)
        }
    }

    private var fallback: some View {
        Circle()
            .fill(Color.nexoPurple.opacity(0.16))
            .overlay {
                Image(systemName: "person.3.fill")
                    .font(.system(size: size * 0.34, weight: .medium))
                    .foregroundStyle(Color.nexoPurple)
            }
    }
}

struct NEXOGroupCreationView: View {
    let onCreated: (UUID, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var contacts: [NEXOProfile] = []
    @State private var selectedIDs: Set<UUID> = []
    @State private var photoItem: PhotosPickerItem?
    @State private var avatarData: Data?
    @State private var avatarMimeType = "image/jpeg"
    @State private var isLoading = false
    @State private var isCreating = false
    @State private var errorMessage: String?

    private let service = NEXOMessagingService()

    var body: some View {
        NavigationStack {
            ZStack {
                NEXOAtmosphereBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(spacing: 12) {
                            PhotosPicker(selection: $photoItem, matching: .images) {
                                ZStack(alignment: .bottomTrailing) {
                                    Circle()
                                        .fill(.white.opacity(0.08))
                                        .frame(width: 92, height: 92)
                                        .overlay {
                                            Image(systemName: "person.3.fill")
                                                .font(.system(size: 31, weight: .light))
                                                .foregroundStyle(Color.nexoPurple)
                                        }
                                    Image(systemName: "plus")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(.black)
                                        .frame(width: 27, height: 27)
                                        .background(Color.nexoPlatinum, in: Circle())
                                        .overlay(Circle().stroke(Color.nexoObsidian, lineWidth: 3))
                                }
                            }
                            Text("Аватар группы · необязательно")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.48))
                        }
                        .frame(maxWidth: .infinity)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Название группы")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.7))
                            TextField("Например, Друзья", text: $name)
                                .textInputAutocapitalization(.words)
                                .foregroundStyle(.white)
                                .padding(15)
                                .nexoGlassSurface(cornerRadius: 16)
                        }

                        HStack {
                            Text("Участники")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(selectedIDs.count) выбрано")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.nexoPurple)
                        }

                        if isLoading {
                            ProgressView().tint(.white).frame(maxWidth: .infinity)
                        } else if contacts.isEmpty {
                            Text("Пока нет контактов. Сначала добавь людей во вкладке «Контакты».")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.5))
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .nexoGlassSurface(cornerRadius: 17)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(contacts) { contact in
                                    Button {
                                        toggle(contact.id)
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "person.crop.circle.fill")
                                                .font(.system(size: 34))
                                                .foregroundStyle(.white.opacity(0.7))
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(contact.displayName)
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                Text("@\(contact.username ?? "user")")
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(.white.opacity(0.45))
                                            }
                                            Spacer()
                                            Image(systemName: selectedIDs.contains(contact.id) ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 22))
                                                .foregroundStyle(selectedIDs.contains(contact.id) ? Color.nexoPurple : .white.opacity(0.28))
                                        }
                                        .padding(13)
                                        .nexoGlassSurface(cornerRadius: 17)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.system(size: 12))
                                .foregroundStyle(.red)
                        }

                        Button {
                            Task { await createGroup() }
                        } label: {
                            HStack {
                                if isCreating { ProgressView().tint(.black) }
                                Text("Создать группу")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Color.nexoPlatinum, in: Capsule())
                        }
                        .disabled(isCreating || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedIDs.isEmpty)
                        .opacity(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedIDs.isEmpty ? 0.45 : 1)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Новая группа")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Отмена") { dismiss() }.foregroundStyle(.white.opacity(0.75))
                }
            }
            .task { await loadContacts() }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    avatarData = try? await item.loadTransferable(type: Data.self)
                    avatarMimeType = item.supportedContentTypes.first?.preferredMIMEType ?? "image/jpeg"
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func toggle(_ id: UUID) {
        if selectedIDs.contains(id) { selectedIDs.remove(id) }
        else { selectedIDs.insert(id) }
    }

    private func loadContacts() async {
        isLoading = true
        defer { isLoading = false }
        do { contacts = try await service.loadContacts() }
        catch { errorMessage = "Не удалось загрузить контакты." }
    }

    private func createGroup() async {
        guard !isCreating else { return }
        isCreating = true
        errorMessage = nil
        defer { isCreating = false }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let id = try await service.createGroup(name: cleanName, memberIDs: Array(selectedIDs))
            if let avatarData {
                let path = try await service.uploadGroupAvatar(
                    data: avatarData,
                    mimeType: avatarMimeType,
                    conversationID: id
                )
                try await service.updateGroupInfo(conversationID: id, name: cleanName, avatarPath: path)
            }
            onCreated(id, cleanName)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct NEXOGroupManagementView: View {
    let conversationID: UUID
    let initialName: String
    let onNameUpdated: (String) -> Void
    let onLeave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var members: [NEXOGroupMember] = []
    @State private var currentUserID: UUID?
    @State private var isAdmin = false
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var showAddMembers = false
    @State private var showLeaveConfirmation = false
    @State private var photoItem: PhotosPickerItem?
    @State private var avatarData: Data?
    @State private var avatarURL: String?
    @State private var avatarMimeType = "image/jpeg"
    @State private var errorMessage: String?

    private let service = NEXOMessagingService()

    init(
        conversationID: UUID,
        initialName: String,
        onNameUpdated: @escaping (String) -> Void,
        onLeave: @escaping () -> Void
    ) {
        self.conversationID = conversationID
        self.initialName = initialName
        self.onNameUpdated = onNameUpdated
        self.onLeave = onLeave
        _name = State(initialValue: initialName)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                NEXOAtmosphereBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(spacing: 10) {
                            let currentAvatarURL = avatarURL
                            PhotosPicker(selection: $photoItem, matching: .images) {
                                ZStack(alignment: .bottomTrailing) {
                                    NEXOGroupAvatarView(url: currentAvatarURL, size: 86)
                                    Image(systemName: "camera.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.black)
                                        .frame(width: 25, height: 25)
                                        .background(Color.nexoPlatinum, in: Circle())
                                }
                            }
                            Text("Изменить аватар")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.48))
                        }
                        .frame(maxWidth: .infinity)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Название")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.65))
                            TextField("Название группы", text: $name)
                                .foregroundStyle(.white)
                                .padding(14)
                                .nexoGlassSurface(cornerRadius: 16)
                                .disabled(!isAdmin)
                        }

                        if isAdmin {
                            Button {
                                Task { await saveInfo() }
                            } label: {
                                HStack {
                                    if isSaving { ProgressView().tint(.black) }
                                    Text("Сохранить изменения")
                                }
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(Color.nexoPlatinum, in: Capsule())
                            }
                            .disabled(isSaving)
                        }

                        HStack {
                            Text("Участники")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(members.count) / 50")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.45))
                        }

                        if isLoading {
                            ProgressView().tint(.white).frame(maxWidth: .infinity)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(members) { member in
                                    HStack(spacing: 11) {
                                        Image(systemName: "person.fill")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .frame(width: 40, height: 40)
                                            .background(
                                                LinearGradient(colors: [Color.nexoPurple.opacity(0.72), Color.nexoPurple.opacity(0.28)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                                in: Circle()
                                            )
                                            .overlay { Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.8) }
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(member.displayName)
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundStyle(.white)
                                            Text(member.role == "admin" ? "Администратор" : "@\(member.username ?? "user")")
                                                .font(.system(size: 11))
                                                .foregroundStyle(member.role == "admin" ? Color.nexoPurple : .white.opacity(0.43))
                                        }
                                        Spacer()
                                        if isAdmin && member.id != currentUserID {
                                            Menu {
                                                Button(member.role == "admin" ? "Снять администратора" : "Назначить администратором") {
                                                    Task { await changeRole(member) }
                                                }
                                                Button("Удалить из группы", role: .destructive) {
                                                    Task { await remove(member) }
                                                }
                                            } label: {
                                                Image(systemName: "ellipsis")
                                                    .foregroundStyle(.white.opacity(0.7))
                                                    .padding(9)
                                            }
                                        } else if member.id == currentUserID {
                                            Text("Вы")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(.white.opacity(0.4))
                                        }
                                    }
                                    .padding(12)
                                    .nexoGlassSurface(cornerRadius: 17)
                                }
                            }
                        }

                        if isAdmin && members.count < 50 {
                            Button {
                                showAddMembers = true
                            } label: {
                                Label("Добавить участников", systemImage: "person.badge.plus")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color.nexoPurple)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 48)
                                    .background(.ultraThinMaterial, in: Capsule())
                                    .overlay(Capsule().strokeBorder(Color.nexoPurple.opacity(0.28), lineWidth: 0.8))
                            }
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.system(size: 12))
                                .foregroundStyle(.red)
                        }

                        Button(role: .destructive) {
                            showLeaveConfirmation = true
                        } label: {
                            Label("Покинуть группу", systemImage: "rectangle.portrait.and.arrow.right")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.red.opacity(0.9))
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(.red.opacity(0.09), in: Capsule())
                        }
                        .padding(.top, 6)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("О группе")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }.foregroundStyle(.white)
                }
            }
            .task { await load() }
            .sheet(isPresented: $showAddMembers) {
                NEXOGroupAddMembersSheet(
                    conversationID: conversationID,
                    existingIDs: Set(members.map(\.id)),
                    onAdded: { Task { await load() } }
                )
                .presentationDetents([.medium, .large])
                .preferredColorScheme(.dark)
            }
            .confirmationDialog("Покинуть группу?", isPresented: $showLeaveConfirmation, titleVisibility: .visible) {
                Button("Покинуть", role: .destructive) {
                    Task {
                        do {
                            try await service.leaveGroup(conversationID: conversationID)
                            onLeave()
                            dismiss()
                        } catch { errorMessage = error.localizedDescription }
                    }
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Если ты последний администратор, права автоматически перейдут другому участнику.")
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    avatarData = try? await item.loadTransferable(type: Data.self)
                    avatarMimeType = item.supportedContentTypes.first?.preferredMIMEType ?? "image/jpeg"
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            currentUserID = try await service.currentUserID()
            members = try await service.loadGroupMembers(conversationID: conversationID)
            avatarURL = try await service.loadGroupAvatarURL(conversationID: conversationID)
            isAdmin = members.first(where: { $0.id == currentUserID })?.role == "admin"
        } catch { errorMessage = "Не удалось загрузить участников группы." }
    }

    private func saveInfo() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            var path: String?
            if let avatarData {
                path = try await service.uploadGroupAvatar(
                    data: avatarData,
                    mimeType: avatarMimeType,
                    conversationID: conversationID
                )
            }
            try await service.updateGroupInfo(conversationID: conversationID, name: clean, avatarPath: path)
            name = clean
            avatarData = nil
            avatarURL = try await service.loadGroupAvatarURL(conversationID: conversationID)
            onNameUpdated(clean)
        } catch { errorMessage = error.localizedDescription }
    }

    private func changeRole(_ member: NEXOGroupMember) async {
        do {
            try await service.setGroupMemberRole(
                conversationID: conversationID,
                memberID: member.id,
                role: member.role == "admin" ? "member" : "admin"
            )
            await load()
        } catch { errorMessage = error.localizedDescription }
    }

    private func remove(_ member: NEXOGroupMember) async {
        do {
            try await service.removeGroupMember(conversationID: conversationID, memberID: member.id)
            await load()
        } catch { errorMessage = error.localizedDescription }
    }
}

private struct NEXOGroupAddMembersSheet: View {
    let conversationID: UUID
    let existingIDs: Set<UUID>
    let onAdded: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var contacts: [NEXOProfile] = []
    @State private var selectedIDs: Set<UUID> = []
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var errorMessage: String?
    private let service = NEXOMessagingService()

    var body: some View {
        NavigationStack {
            ZStack {
                NEXOAtmosphereBackground()
                VStack {
                    if isLoading {
                        ProgressView().tint(.white)
                    } else {
                        List(contacts.filter { !existingIDs.contains($0.id) }) { contact in
                            Button {
                                if selectedIDs.contains(contact.id) { selectedIDs.remove(contact.id) }
                                else { selectedIDs.insert(contact.id) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(contact.displayName).foregroundStyle(.white)
                                        Text("@\(contact.username ?? "user")").font(.caption).foregroundStyle(.white.opacity(0.45))
                                    }
                                    Spacer()
                                    Image(systemName: selectedIDs.contains(contact.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(Color.nexoPurple)
                                }
                            }
                            .listRowBackground(Color.white.opacity(0.045))
                        }
                        .scrollContentBackground(.hidden)
                    }
                    if let errorMessage {
                        Text(errorMessage).font(.caption).foregroundStyle(.red)
                    }
                    Button {
                        Task {
                            isSaving = true
                            do {
                                try await service.addGroupMembers(conversationID: conversationID, memberIDs: Array(selectedIDs))
                                onAdded()
                                dismiss()
                            } catch { errorMessage = error.localizedDescription }
                            isSaving = false
                        }
                    } label: {
                        HStack {
                            if isSaving { ProgressView().tint(.black) }
                            Text("Добавить (\(selectedIDs.count))")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color.nexoPlatinum, in: Capsule())
                    }
                    .disabled(selectedIDs.isEmpty || isSaving)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)
                }
            }
            .navigationTitle("Добавить участников")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть") { dismiss() }.foregroundStyle(.white)
                }
            }
            .task {
                do { contacts = try await service.loadContacts() }
                catch { errorMessage = "Не удалось загрузить контакты." }
                isLoading = false
            }
        }
        .preferredColorScheme(.dark)
    }
}
