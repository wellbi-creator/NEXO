import Combine
import Foundation
import SwiftUI
@preconcurrency import Supabase

@MainActor
final class NEXOChatRoomViewModel: ObservableObject {
    @Published private(set) var messages: [NEXOMessage] = []
    @Published private(set) var currentUserID: UUID?
    @Published private(set) var isSending = false
    @Published var errorMessage: String?

    let conversationID: UUID
    private let service = NEXOMessagingService()
    private let supabase = NEXOSupabase.client

    init(conversationID: UUID) {
        self.conversationID = conversationID
    }

    func load() async {
        do {
            currentUserID = try await service.currentUserID()
            messages = try await service.loadMessages(conversationID: conversationID)
            try await service.markConversationRead(conversationID)
        } catch {
            errorMessage = "Не удалось загрузить сообщения. Проверь подключение."
        }
    }

    func send(_ text: String) async {
        guard !isSending else { return }
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            try await service.sendMessage(text, conversationID: conversationID)
            messages = try await service.loadMessages(conversationID: conversationID)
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
            } catch {
                errorMessage = "Не удалось обновить сообщения."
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
                        Text("Личный чат")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.45))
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
    }

    @ViewBuilder
    private func messageBubble(_ message: NEXOMessage) -> some View {
        let isMine = message.senderID == viewModel.currentUserID
        HStack {
            if isMine { Spacer(minLength: 48) }
            VStack(alignment: .trailing, spacing: 5) {
                Text(message.content)
                    .font(.system(size: 15))
                    .foregroundStyle(isMine ? .black : .white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(message.createdAt, style: .time)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isMine ? .black.opacity(0.48) : .white.opacity(0.42))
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
