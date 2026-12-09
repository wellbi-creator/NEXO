import Foundation
@preconcurrency import Supabase

struct NEXOUserSearchResult: Decodable, Sendable, Identifiable {
    let userID: UUID
    let username: String
    let displayName: String

    var id: UUID { userID }

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case username
        case displayName = "display_name"
    }
}

struct NEXOContactRequest: Decodable, Sendable, Identifiable {
    let id: UUID
    let senderID: UUID
    let recipientID: UUID
    let status: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case senderID = "sender_id"
        case recipientID = "recipient_id"
        case status
        case createdAt = "created_at"
    }
}

struct NEXOConversationRecord: Decodable, Sendable, Identifiable {
    let id: UUID
    let type: String
    let createdAt: Date
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct NEXOConversationMemberRecord: Decodable, Sendable {
    let conversationID: UUID
    let userID: UUID
    let lastReadAt: Date?

    enum CodingKeys: String, CodingKey {
        case conversationID = "conversation_id"
        case userID = "user_id"
        case lastReadAt = "last_read_at"
    }
}

struct NEXOMessage: Decodable, Sendable, Identifiable {
    let id: UUID
    let conversationID: UUID
    let senderID: UUID
    let content: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case conversationID = "conversation_id"
        case senderID = "sender_id"
        case content
        case createdAt = "created_at"
    }
}

struct NEXOConversationSummary: Identifiable, Sendable {
    let id: UUID
    let title: String
    let username: String?
    let lastMessage: String?
    let updatedAt: Date
}

private struct NEXOMessageInsert: Encodable, Sendable {
    let conversationID: UUID
    let senderID: UUID
    let content: String

    enum CodingKeys: String, CodingKey {
        case conversationID = "conversation_id"
        case senderID = "sender_id"
        case content
    }
}

private struct NEXOReadMarkerUpdate: Encodable, Sendable {
    let lastReadAt: Date

    enum CodingKeys: String, CodingKey {
        case lastReadAt = "last_read_at"
    }
}

@MainActor
final class NEXOMessagingService {
    private let supabase = NEXOSupabase.client

    func searchUsers(prefix: String) async throws -> [NEXOUserSearchResult] {
        let query = prefix.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard query.count >= 3 else { return [] }
        return try await supabase
            .rpc("search_users", params: ["p_query": query])
            .execute()
            .value
    }

    func sendContactRequest(username: String) async throws {
        let cleanUsername = username
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "@", with: "")
            .lowercased()
        let _: UUID = try await supabase
            .rpc("request_contact_by_username", params: ["p_username": cleanUsername])
            .execute()
            .value
    }

    func respondToContactRequest(id: UUID, accept: Bool) async throws {
        let _: UUID = try await supabase
            .rpc(
                "respond_contact_request",
                params: ["p_request_id": id.uuidString, "p_accept": accept]
            )
            .execute()
            .value
    }

    func createDirectConversation(with userID: UUID) async throws -> UUID {
        try await supabase
            .rpc("create_direct_conversation", params: ["p_other_user_id": userID.uuidString])
            .execute()
            .value
    }

    func loadPendingRequests() async throws -> [(request: NEXOContactRequest, profile: NEXOProfile)] {
        let user = try await supabase.auth.session.user
        let requests: [NEXOContactRequest] = try await supabase
            .from("contact_requests")
            .select()
            .eq("recipient_id", value: user.id)
            .eq("status", value: "pending")
            .order("created_at", ascending: false)
            .execute()
            .value

        guard !requests.isEmpty else { return [] }
        let senderIDs = requests.map { $0.senderID.uuidString }
        let profiles: [NEXOProfile] = try await supabase
            .from("profiles")
            .select()
            .in("id", values: senderIDs)
            .execute()
            .value

        return requests.compactMap { request in
            guard let profile = profiles.first(where: { $0.id == request.senderID }) else {
                return nil
            }
            return (request, profile)
        }
    }

    func loadContacts() async throws -> [NEXOProfile] {
        let user = try await supabase.auth.session.user
        let requests: [NEXOContactRequest] = try await supabase
            .from("contact_requests")
            .select()
            .eq("status", value: "accepted")
            .execute()
            .value

        let contactIDs = requests.compactMap { request -> String? in
            if request.senderID == user.id { return request.recipientID.uuidString }
            if request.recipientID == user.id { return request.senderID.uuidString }
            return nil
        }

        guard !contactIDs.isEmpty else { return [] }
        return try await supabase
            .from("profiles")
            .select()
            .in("id", values: Array(Set(contactIDs)))
            .order("display_name")
            .execute()
            .value
    }

    func loadConversations() async throws -> [NEXOConversationSummary] {
        let user = try await supabase.auth.session.user
        let ownMemberships: [NEXOConversationMemberRecord] = try await supabase
            .from("conversation_members")
            .select()
            .eq("user_id", value: user.id)
            .execute()
            .value

        let conversationIDs = Array(Set(ownMemberships.map { $0.conversationID.uuidString }))
        guard !conversationIDs.isEmpty else { return [] }

        let conversations: [NEXOConversationRecord] = try await supabase
            .from("conversations")
            .select()
            .in("id", values: conversationIDs)
            .order("updated_at", ascending: false)
            .execute()
            .value

        let memberships: [NEXOConversationMemberRecord] = try await supabase
            .from("conversation_members")
            .select()
            .in("conversation_id", values: conversationIDs)
            .execute()
            .value

        let peerIDs = Array(Set(memberships
            .filter { $0.userID != user.id }
            .map { $0.userID.uuidString }))

        let profiles: [NEXOProfile] = peerIDs.isEmpty ? [] : try await supabase
            .from("profiles")
            .select()
            .in("id", values: peerIDs)
            .execute()
            .value

        let recentMessages: [NEXOMessage] = try await supabase
            .from("messages")
            .select()
            .in("conversation_id", values: conversationIDs)
            .order("created_at", ascending: false)
            .limit(100)
            .execute()
            .value

        return conversations.map { conversation in
            let peerID = memberships.first {
                $0.conversationID == conversation.id && $0.userID != user.id
            }?.userID
            let profile = profiles.first { $0.id == peerID }
            let lastMessage = recentMessages.first { $0.conversationID == conversation.id }
            return NEXOConversationSummary(
                id: conversation.id,
                title: profile?.displayName ?? "NEXO",
                username: profile?.username,
                lastMessage: lastMessage?.content,
                updatedAt: lastMessage?.createdAt ?? conversation.updatedAt
            )
        }
    }

    func loadMessages(conversationID: UUID) async throws -> [NEXOMessage] {
        try await supabase
            .from("messages")
            .select()
            .eq("conversation_id", value: conversationID)
            .order("created_at", ascending: true)
            .limit(200)
            .execute()
            .value
    }

    func sendMessage(_ content: String, conversationID: UUID) async throws {
        let cleanContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanContent.isEmpty, cleanContent.count <= 4000 else { return }
        let user = try await supabase.auth.session.user
        try await supabase
            .from("messages")
            .insert(
                NEXOMessageInsert(
                    conversationID: conversationID,
                    senderID: user.id,
                    content: cleanContent
                )
            )
            .execute()
    }

    func markConversationRead(_ conversationID: UUID) async throws {
        let user = try await supabase.auth.session.user
        try await supabase
            .from("conversation_members")
            .update(NEXOReadMarkerUpdate(lastReadAt: Date()))
            .eq("conversation_id", value: conversationID)
            .eq("user_id", value: user.id)
            .execute()
    }
}
