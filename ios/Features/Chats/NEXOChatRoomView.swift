import Combine
import Foundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
@preconcurrency import Supabase

@MainActor
final class NEXOChatRoomViewModel: ObservableObject {
    @Published private(set) var messages: [NEXOMessage] = []
    @Published private(set) var currentUserID: UUID?
    @Published private(set) var isSending = false
    @Published private(set) var isUploadingAttachment = false
    @Published private(set) var peerIsTyping = false
    @Published private(set) var peerReadAt: Date?
    @Published private(set) var groupMemberNames: [UUID: String] = [:]
    @Published private(set) var groupAvatarURL: String?
    @Published var errorMessage: String?

    let conversationID: UUID
    let isGroup: Bool
    private let service = NEXOMessagingService()
    private let supabase = NEXOSupabase.client
    private var typingDebounceTask: Task<Void, Never>?

    var lastOutgoingMessageID: UUID? {
        messages.last(where: { $0.senderID == currentUserID })?.id
    }

    init(conversationID: UUID, isGroup: Bool) {
        self.conversationID = conversationID
        self.isGroup = isGroup
    }

    func load() async {
        do {
            currentUserID = try await service.currentUserID()
            messages = try await service.loadMessages(conversationID: conversationID)
            if isGroup {
                let members = try await service.loadGroupMembers(conversationID: conversationID)
                groupMemberNames = Dictionary(uniqueKeysWithValues: members.map { ($0.id, $0.displayName) })
                groupAvatarURL = try await service.loadGroupAvatarURL(conversationID: conversationID)
            }
            try await service.markConversationRead(conversationID)
            peerReadAt = try await service.loadPeerReadAt(conversationID: conversationID)
            peerIsTyping = try await service.loadPeerTyping(conversationID: conversationID)
        } catch {
            errorMessage = "Не удалось загрузить сообщения. Проверь подключение."
        }
    }

    func senderName(for userID: UUID) -> String {
        groupMemberNames[userID] ?? "Участник"
    }

    func draftDidChange(_ value: String) {
        typingDebounceTask?.cancel()
        let hasText = !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasText else {
            Task { await stopTyping() }
            return
        }

        typingDebounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            await self?.setTyping(true)
        }
    }

    func stopTyping() async {
        typingDebounceTask?.cancel()
        typingDebounceTask = nil
        await setTyping(false)
    }

    private func setTyping(_ value: Bool) async {
        do {
            try await service.setTyping(value, conversationID: conversationID)
        } catch {
            // Typing is best-effort and must never block sending messages.
        }
    }

    func sendAttachment(data: Data, fileName: String, mimeType: String) async {
        guard !isUploadingAttachment else { return }
        isUploadingAttachment = true
        errorMessage = nil
        defer { isUploadingAttachment = false }
        do {
            try await service.sendAttachment(
                data: data,
                fileName: fileName,
                mimeType: mimeType,
                conversationID: conversationID
            )
            messages = try await service.loadMessages(conversationID: conversationID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func sendVoiceMessage(data: Data, duration: TimeInterval) async {
        guard !isUploadingAttachment else { return }
        isUploadingAttachment = true
        errorMessage = nil
        defer { isUploadingAttachment = false }
        let seconds = max(1, Int(duration.rounded()))
        let label = String(format: "%d:%02d", seconds / 60, seconds % 60)
        do {
            try await service.sendAttachment(
                data: data,
                fileName: "NEXO-voice-\(UUID().uuidString).m4a",
                mimeType: "audio/mp4",
                conversationID: conversationID,
                messageContent: "Голосовое сообщение · \(label)"
            )
            messages = try await service.loadMessages(conversationID: conversationID)
        } catch {
            errorMessage = "Не удалось отправить голосовое сообщение. Попробуй ещё раз."
        }
    }

    func send(_ text: String) async {
        guard !isSending else { return }
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        await stopTyping()
        do {
            try await service.sendMessage(text, conversationID: conversationID)
            messages = try await service.loadMessages(conversationID: conversationID)
            peerReadAt = try await service.loadPeerReadAt(conversationID: conversationID)
        } catch {
            errorMessage = "Сообщение не отправлено. Попробуй ещё раз."
        }
    }

    func observeMessages() async {
        let channel = await supabase.channel("nexo-messages-\(conversationID.uuidString)")
        let changes = await channel.postgresChange(
            InsertAction.self,
            schema: "public",
            table: "messages"
        )
        await channel.subscribe()
        for await _ in changes {
            guard !Task.isCancelled else { break }
            do {
                messages = try await service.loadMessages(conversationID: conversationID)
                try await service.markConversationRead(conversationID)
                peerReadAt = try await service.loadPeerReadAt(conversationID: conversationID)
            } catch {
                errorMessage = "Не удалось обновить сообщения."
            }
        }
        await channel.unsubscribe()
    }

    func observeReadMarkers() async {
        let channel = await supabase.channel("nexo-read-\(conversationID.uuidString)")
        let changes = await channel.postgresChange(
            UpdateAction.self,
            schema: "public",
            table: "conversation_members"
        )
        await channel.subscribe()
        for await _ in changes {
            guard !Task.isCancelled else { break }
            do {
                peerReadAt = try await service.loadPeerReadAt(conversationID: conversationID)
            } catch {
                errorMessage = "Не удалось обновить статус прочтения."
            }
        }
        await channel.unsubscribe()
    }

    func observeTyping() async {
        let channel = await supabase.channel("nexo-typing-\(conversationID.uuidString)")
        let changes = await channel.postgresChange(
            AnyAction.self,
            schema: "public",
            table: "conversation_typing"
        )
        await channel.subscribe()
        for await _ in changes {
            guard !Task.isCancelled else { break }
            do {
                peerIsTyping = try await service.loadPeerTyping(conversationID: conversationID)
            } catch {
                peerIsTyping = false
            }
        }
        await channel.unsubscribe()
    }
}

struct NEXOChatRoomView: View {
    let title: String
    let isGroup: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var displayedTitle: String
    @State private var isGroupInfoPresented = false
    @StateObject private var viewModel: NEXOChatRoomViewModel
    @StateObject private var callCoordinator: NEXOCallCoordinator
    @StateObject private var voiceRecorder = NEXOVoiceRecorder()
    @State private var draft = ""
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var isFileImporterPresented = false

    init(conversationID: UUID, title: String, isGroup: Bool = false) {
        self.title = title
        self.isGroup = isGroup
        _displayedTitle = State(initialValue: title)
        _viewModel = StateObject(wrappedValue: NEXOChatRoomViewModel(conversationID: conversationID, isGroup: isGroup))
        _callCoordinator = StateObject(wrappedValue: NEXOCallCoordinator(conversationID: conversationID, conversationTitle: title))
    }

    var body: some View {
        ZStack {
            NEXOAtmosphereBackground()

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.white.opacity(0.08), in: Circle())
                    }

                    if isGroup {
                        NEXOGroupAvatarView(url: viewModel.groupAvatarURL, size: 42)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(displayedTitle)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(viewModel.peerIsTyping ? "печатает…" : (isGroup ? "Групповой чат" : "Личный чат"))
                            .font(.system(size: 11, weight: viewModel.peerIsTyping ? .medium : .regular))
                            .foregroundStyle(viewModel.peerIsTyping ? Color.nexoPurple : .white.opacity(0.45))
                    }
                    Spacer()
                    if !isGroup {
                        Button {
                            Task { await callCoordinator.startOutgoingCall() }
                        } label: {
                            Image(systemName: "phone.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.nexoPurple.opacity(0.82), in: Circle())
                        }
                        .disabled(callCoordinator.call != nil)
                        .accessibilityLabel("Позвонить")
                    }
                    if isGroup {
                        Button {
                            isGroupInfoPresented = true
                        } label: {
                            Image(systemName: "person.3")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(.white.opacity(0.08), in: Circle())
                        }
                        .accessibilityLabel("Информация о группе")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .nexoGlassSurface(cornerRadius: 25)
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 10)

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(viewModel.messages) { message in
                                messageBubble(message)
                                    .id(message.id)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                    }
                    .defaultScrollAnchor(.bottom)
                    .onChange(of: viewModel.messages.count) { _, _ in
                        if let last = viewModel.messages.last {
                            withAnimation(.easeOut(duration: 0.2)) {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                    .refreshable { await viewModel.load() }
                }

                if let error = viewModel.errorMessage {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(.red.opacity(0.9))
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                }

                VStack(spacing: 0) {
                    if voiceRecorder.isRecording {
                        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                            HStack(spacing: 8) {
                                Circle().fill(.red).frame(width: 7, height: 7)
                                Text("Запись голосового · \(Self.voiceTime(voiceRecorder.elapsed))")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.82))
                                Spacer()
                                Text("Нажми ■ для отправки")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.45))
                            }
                            .padding(.horizontal, 18)
                            .padding(.top, 8)
                            .padding(.bottom, 4)
                        }
                    }
                    HStack(alignment: .bottom, spacing: 8) {
                    Menu {
                        PhotosPicker(
                            selection: $photoPickerItem,
                            matching: .any(of: [.images, .videos])
                        ) {
                            Label("Фото или видео", systemImage: "photo.on.rectangle")
                        }
                        Button {
                            isFileImporterPresented = true
                        } label: {
                            Label("Документ или файл", systemImage: "doc")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 46)
                            .background(.white.opacity(0.08), in: Circle())
                    }
                    .disabled(viewModel.isUploadingAttachment)

                    TextField("Сообщение…", text: $draft, axis: .vertical)
                        .lineLimit(1...5)
                        .textInputAutocapitalization(.sentences)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 12)
                        .background(.clear)
                        .onChange(of: draft) { _, value in
                            viewModel.draftDidChange(value)
                        }

                    if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            toggleVoiceRecording()
                        } label: {
                            Image(systemName: voiceRecorder.isRecording ? "stop.fill" : "mic.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 46, height: 46)
                                .background(
                                    voiceRecorder.isRecording ? Color.red.opacity(0.9) : Color.nexoPurple,
                                    in: Circle()
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isUploadingAttachment)
                        .accessibilityLabel(voiceRecorder.isRecording ? "Остановить и отправить запись" : "Записать голосовое сообщение")
                    } else {
                        Button {
                            let outgoing = draft
                            draft = ""
                            Task { await viewModel.send(outgoing) }
                        } label: {
                            if viewModel.isSending {
                                ProgressView().tint(.black)
                            } else {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 17, weight: .bold))
                            }
                        }
                        .foregroundStyle(.black)
                        .frame(width: 46, height: 46)
                        .background(Color.nexoPlatinum, in: Circle())
                        .disabled(viewModel.isSending)
                    }
                    }
                    .padding(8)
                    .nexoGlassSurface(cornerRadius: 30)

                    if viewModel.isUploadingAttachment {
                        HStack(spacing: 8) {
                        ProgressView().tint(Color.nexoPurple)
                        Text("Отправляем файл…")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.6))
                        Spacer()
                    }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 8)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(.clear)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $callCoordinator.isCallPresented) {
            NEXOActiveCallView(coordinator: callCoordinator, contactName: title)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled(callCoordinator.call != nil)
        }
        .sheet(isPresented: $isGroupInfoPresented) {
            NEXOGroupManagementView(
                conversationID: viewModel.conversationID,
                initialName: displayedTitle,
                onNameUpdated: { displayedTitle = $0 },
                onLeave: { dismiss() }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .preferredColorScheme(.dark)
        }
        .task {
            await viewModel.load()
            await viewModel.observeMessages()
        }
        .task { await viewModel.observeTyping() }
        .task { await callCoordinator.observeCalls() }
        .task { await viewModel.observeReadMarkers() }
        .onChange(of: photoPickerItem) { _, item in
            guard let item else { return }
            Task { await importPhotoOrVideo(item) }
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: [.image, .movie, .pdf, .plainText, .data],
            allowsMultipleSelection: false
        ) { result in
            Task { await importDocument(result) }
        }
        .onDisappear {
            Task {
                await viewModel.stopTyping()
                voiceRecorder.cancel()
            }
        }
    }

    private func toggleVoiceRecording() {
        Task {
            if voiceRecorder.isRecording {
                do {
                    let recording = try voiceRecorder.stop()
                    await viewModel.sendVoiceMessage(
                        data: recording.data,
                        duration: recording.duration
                    )
                } catch {
                    viewModel.errorMessage = error.localizedDescription
                }
            } else {
                do {
                    try await voiceRecorder.start()
                } catch {
                    viewModel.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private static func voiceTime(_ value: TimeInterval) -> String {
        let seconds = max(0, Int(value))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func importPhotoOrVideo(_ item: PhotosPickerItem) async {
        defer { photoPickerItem = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { return }
            let type = item.supportedContentTypes.first ?? .image
            let mime = type.preferredMIMEType ?? "application/octet-stream"
            let ext = type.preferredFilenameExtension ?? "dat"
            await viewModel.sendAttachment(
                data: data,
                fileName: "NEXO-\(UUID().uuidString.prefix(8)).\(ext)",
                mimeType: mime
            )
        } catch {
            viewModel.errorMessage = "Не удалось прочитать выбранный файл."
        }
    }

    private func importDocument(_ result: Result<[URL], Error>) async {
        do {
            guard let url = try result.get().first else { return }
            let didAccess = url.startAccessingSecurityScopedResource()
            defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
                ?? "application/octet-stream"
            await viewModel.sendAttachment(
                data: data,
                fileName: url.lastPathComponent,
                mimeType: mime
            )
        } catch {
            viewModel.errorMessage = "Не удалось открыть выбранный файл."
        }
    }

    @ViewBuilder
    private func messageBubble(_ message: NEXOMessage) -> some View {
        let isMine = message.senderID == viewModel.currentUserID
        let isRead = isMine
            && message.id == viewModel.lastOutgoingMessageID
            && (viewModel.peerReadAt.map { $0 >= message.createdAt } ?? false)

        HStack {
            if isMine { Spacer(minLength: 48) }
            VStack(alignment: .trailing, spacing: 5) {
                if isGroup && !isMine {
                    Text(viewModel.senderName(for: message.senderID))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.nexoPurple)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let path = message.attachmentPath {
                    if (message.attachmentMimeType ?? "").hasPrefix("audio/") {
                        NEXOVoiceMessagePlayer(
                            path: path,
                            title: message.content,
                            isMine: isMine
                        )
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(
                                message.attachmentFileName ?? message.content,
                                systemImage: (message.attachmentMimeType ?? "").hasPrefix("image/")
                                    ? "photo"
                                    : ((message.attachmentMimeType ?? "").hasPrefix("video/")
                                        ? "video"
                                        : "doc.text")
                            )
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(isMine ? .black : .white)
                            AttachmentDownloadButton(
                                path: path,
                                fileName: message.attachmentFileName ?? message.content,
                                isMine: isMine
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    Text(message.content)
                        .font(.system(size: 15))
                        .foregroundStyle(isMine ? .black : .white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 5) {
                    Text(message.createdAt, style: .time)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(isMine ? .black.opacity(0.48) : .white.opacity(0.42))
                    if isRead {
                        Text("Прочитано")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.nexoPurple)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
                if isMine {
                    shape.fill(
                        LinearGradient(
                            colors: [Color.nexoPlatinum, Color.nexoSilver],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                } else {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(
                        LinearGradient(
                            colors: [.white.opacity(0.075), Color.nexoPurple.opacity(0.045), .clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(isMine ? 0.62 : 0.22),
                                .white.opacity(0.045),
                                Color.nexoPurple.opacity(isMine ? 0.12 : 0.16)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
            }
            .shadow(color: .black.opacity(0.16), radius: 12, x: 0, y: 5)
            .frame(maxWidth: 290, alignment: isMine ? .trailing : .leading)
            if !isMine { Spacer(minLength: 48) }
        }
    }
}


private struct AttachmentDownloadButton: View {
    let path: String
    let fileName: String
    let isMine: Bool
    @State private var shareURL: URL?
    @State private var isLoading = false
    private let service = NEXOMessagingService()

    var body: some View {
        Group {
            if let shareURL {
                ShareLink(item: shareURL) {
                    Label("Открыть или поделиться", systemImage: "square.and.arrow.up")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isMine ? .black.opacity(0.7) : Color.nexoPurple)
                }
            } else {
                Button {
                    Task { await download() }
                } label: {
                    HStack(spacing: 5) {
                        if isLoading {
                            ProgressView().scaleEffect(0.7)
                        } else {
                            Image(systemName: "arrow.down.circle")
                        }
                        Text("Скачать файл")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isMine ? .black.opacity(0.7) : Color.nexoPurple)
                }
                .disabled(isLoading)
            }
        }
    }

    private func download() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let data = try await service.downloadAttachment(path: path)
            let safeName = URL(fileURLWithPath: fileName).lastPathComponent
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(UUID().uuidString)-\(safeName)")
            try data.write(to: url, options: .atomic)
            shareURL = url
        } catch {
            shareURL = nil
        }
    }
}