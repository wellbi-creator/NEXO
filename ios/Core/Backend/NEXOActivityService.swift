import Foundation
@preconcurrency import Supabase

struct NEXOActivityRecord: Decodable, Identifiable, Sendable {
    let id: UUID
    let recipientID: UUID
    let actorID: UUID?
    let eventType: String
    let conversationID: UUID?
    let createdAt: Date
    let readAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case recipientID = "recipient_id"
        case actorID = "actor_id"
        case eventType = "event_type"
        case conversationID = "conversation_id"
        case createdAt = "created_at"
        case readAt = "read_at"
    }
}

struct NEXOActivityItem: Identifiable, Sendable {
    let id: UUID
    let title: String
    let detail: String
    let symbol: String
    let createdAt: Date
    let isRead: Bool
}

private struct NEXOActivityReadUpdate: Encodable, Sendable {
    let readAt: Date
    enum CodingKeys: String, CodingKey { case readAt = "read_at" }
}

@MainActor
final class NEXOActivityService {
    private let supabase = NEXOSupabase.client

    func loadActivity() async throws -> [NEXOActivityItem] {
        let user = try await supabase.auth.session.user
        let records: [NEXOActivityRecord] = try await supabase
            .from("user_activity")
            .select()
            .eq("recipient_id", value: user.id)
            .order("created_at", ascending: false)
            .limit(100)
            .execute()
            .value

        guard !records.isEmpty else { return [] }

        let actorIDs = Array(Set(records.compactMap { $0.actorID }.map { $0.uuidString }))
        let conversationIDs = Array(Set(records.compactMap { $0.conversationID }.map { $0.uuidString }))

        let profiles: [NEXOProfile] = actorIDs.isEmpty ? [] : try await supabase
            .from("profiles").select().in("id", values: actorIDs).execute().value

        let conversations: [NEXOConversationRecord] = conversationIDs.isEmpty ? [] : try await supabase
            .from("conversations").select().in("id", values: conversationIDs).execute().value

        return records.map { record in
            let actor = profiles.first { $0.id == record.actorID }
            let name = actor?.displayName ?? (actor?.username).map { "@\($0)" } ?? "Пользователь NEXO"
            let conversation = conversations.first { $0.id == record.conversationID }

            switch record.eventType {
            case "contact_added":
                return NEXOActivityItem(
                    id: record.id,
                    title: "Новый контакт",
                    detail: "\(name) теперь ваш контакт",
                    symbol: "person.crop.circle.badge.checkmark",
                    createdAt: record.createdAt,
                    isRead: record.readAt != nil
                )
            case "contact_request_accepted":
                return NEXOActivityItem(
                    id: record.id,
                    title: "Запрос принят",
                    detail: "\(name) принял(а) ваш запрос на добавление",
                    symbol: "person.2.fill",
                    createdAt: record.createdAt,
                    isRead: record.readAt != nil
                )
            case "group_added":
                return NEXOActivityItem(
                    id: record.id,
                    title: "Добавление в группу",
                    detail: "\(name) добавил(а) вас в «\(conversation?.groupName ?? "группу")»",
                    symbol: "person.3.fill",
                    createdAt: record.createdAt,
                    isRead: record.readAt != nil
                )
            default:
                return NEXOActivityItem(
                    id: record.id,
                    title: "Событие NEXO",
                    detail: "Новое событие в вашем аккаунте",
                    symbol: "waveform.path",
                    createdAt: record.createdAt,
                    isRead: record.readAt != nil
                )
            }
        }
    }

    func markAllRead() async throws {
        let user = try await supabase.auth.session.user
        let records: [NEXOActivityRecord] = try await supabase
            .from("user_activity").select()
            .eq("recipient_id", value: user.id)
            .execute().value
        let unreadIDs = records.filter { $0.readAt == nil }.map { $0.id.uuidString }
        guard !unreadIDs.isEmpty else { return }
        try await supabase
            .from("user_activity")
            .update(NEXOActivityReadUpdate(readAt: Date()))
            .in("id", values: unreadIDs)
            .eq("recipient_id", value: user.id)
            .execute()
    }
}
