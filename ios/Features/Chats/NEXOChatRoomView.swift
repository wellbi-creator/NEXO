import Combine
import Foundation
import SwiftUI
@preconcurrency import Supabase

@MainActor
final class NEXOChatRoomViewModel: ObservableObject {
    @Published private(set) var messages: [NEXOMessage] = []
    @Published private(set) var currentUserID: UUID?
    @Published private(set) var isSending = false
    @Published private(set) var peerIsTyping = false
    @Published private(set) var peerReadAt: Date?
    @Published var errorMessage: String?

    let conversationID: UUID
    private let service = NEXOMessagingService()
    private let supabase = NEXOSupabase.client
    private var typingDebounceTask: Task<Void, Never>?

    var lastOutgoingMessageID: UUID? {
        messages.last(where: { $0.senderID == currentUserID })?.id
    }

    init(conversationID: UUID) {
        self.conversationID = conversationID
    }

    func load() async {
        do {
            currentUserID = try await service.currentUserID()
            messages = try await service.loadMessages(conversationID: conversationID)
            try await service.markConversationRead(conversationID)
            peerReadAt = try await service.loadPeerReadAt(conversationID: conversationID)
            peerIsTyping = try await service.loadPeerTyping(conversationID: conversationID)
        } catch {
            errorMessage = "Не удалось загрузить сообщения. Проверь подключение."
        }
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

    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: NEXOChatRoomViewModel
    @State private var draft = ""

    init(conversationID: UUID, title: String) {
        self.title = title
        _viewModel = StateObject(wrappedValue: NEXOChatRoomViewModel(conversationID: conversationID))
    }

    var body: some View {
        ZStack {
            Color.nexoObsidian.ignoresSafeArea()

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

                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(viewModel.peerIsTyping ? "печатает…" : "Личный чат")
                            .font(.system(size: 11, weight: viewModel.peerIsTyping ? .medium : .regular))
                            .foregroundStyle(viewModel.peerIsTyping ? Color.nexoPurple : .white.opacity(0.45))
                    }
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)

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

                HStack(alignment: .bottom, spacing: 10) {
                    TextField("Сообщение…", text: $draft, axis: .vertical)
                        .lineLimit(1...5)
                        .textInputAutocapitalization(.sentences)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 12)
                        .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 22))
                        .onChange(of: draft) { _, value in
                            viewModel.draftDidChange(value)
                        }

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
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isSending)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await viewModel.load()
            await viewModel.observeMessages()
        }
        .task { await viewModel.observeTyping() }
        .task { await viewModel.observeReadMarkers() }
        .onDisappear {
            Task { await viewModel.stopTyping() }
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
                Text(message.content)
                    .font(.system(size: 15))
                    .foregroundStyle(isMine ? .black : .white)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
            .background(
                isMine ? Color.nexoPlatinum : Color.white.opacity(0.09),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .frame(maxWidth: 290, alignment: isMine ? .trailing : .leading)
            if !isMine { Spacer(minLength: 48) }
        }
    }
}
