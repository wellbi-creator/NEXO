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

struct NEXOIncomingContactRequest: Sendable, Identifiable {
    let request: NEXOContactRequest
    let profile: NEXOProfile
    var id: UUID { request.id }
}

struct NEXOConversationRecord: Decodable, Sendable, Identifiable {
    let id: UUID
    let type: String
    let kind: String
    let groupName: String?
    let groupAvatarPath: String?
    let createdAt: Date
    let updatedAt: Date
    enum CodingKeys: String, CodingKey {
        case id, type, kind
        case groupName = "group_name"
        case groupAvatarPath = "group_avatar_path"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct NEXOConversationMemberRecord: Decodable, Sendable {
    let conversationID: UUID
    let userID: UUID
    let lastReadAt: Date?
    let memberRole: String
    let joinedAt: Date
    enum CodingKeys: String, CodingKey {
        case conversationID = "conversation_id"
        case userID = "user_id"
        case lastReadAt = "last_read_at"
        case memberRole = "member_role"
        case joinedAt = "joined_at"
    }
}

struct NEXOMessage: Decodable, Sendable, Identifiable {
    let id: UUID
    let conversationID: UUID
    let senderID: UUID
    let content: String
    let createdAt: Date
    let attachmentPath: String?
    let attachmentMimeType: String?
    let attachmentFileName: String?
    let attachmentSizeBytes: Int64?
    enum CodingKeys: String, CodingKey {
        case id, content
        case conversationID = "conversation_id"
        case senderID = "sender_id"
        case createdAt = "created_at"
        case attachmentPath = "attachment_path"
        case attachmentMimeType = "attachment_mime_type"
        case attachmentFileName = "attachment_file_name"
        case attachmentSizeBytes = "attachment_size_bytes"
    }
}

struct NEXOConversationSummary: Identifiable, Sendable {
    let id: UUID
    let title: String
    let username: String?
    let lastMessage: String?
    let updatedAt: Date
    let isPersonalStorage: Bool
    let isGroup: Bool
    let memberCount: Int
    let avatarURL: String?
}

struct NEXOGroupMember: Decodable, Identifiable, Sendable {
    let userID: UUID
    let displayName: String
    let username: String?
    let role: String
    let joinedAt: Date
    var id: UUID { userID }
    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case displayName = "display_name"
        case username
        case role = "member_role"
        case joinedAt = "joined_at"
    }
}

struct NEXOTypingRecord: Decodable, Sendable, Identifiable {
    let conversationID: UUID
    let userID: UUID
    let isTyping: Bool
    let updatedAt: Date
    var id: UUID { userID }
    enum CodingKeys: String, CodingKey {
        case conversationID = "conversation_id"
        case userID = "user_id"
        case isTyping = "is_typing"
        case updatedAt = "updated_at"
    }
}

private struct NEXOMessageInsert: Encodable, Sendable {
    let conversationID: UUID
    let senderID: UUID
    let content: String
    let attachmentPath: String?
    let attachmentMimeType: String?
    let attachmentFileName: String?
    let attachmentSizeBytes: Int64?
    enum CodingKeys: String, CodingKey {
        case conversationID = "conversation_id"
        case senderID = "sender_id"
        case content
        case attachmentPath = "attachment_path"
        case attachmentMimeType = "attachment_mime_type"
        case attachmentFileName = "attachment_file_name"
        case attachmentSizeBytes = "attachment_size_bytes"
    }
}

private struct NEXOTypingUpsert: Encodable, Sendable {
    let conversationID: UUID
    let userID: UUID
    let isTyping: Bool
    let updatedAt: Date
    enum CodingKeys: String, CodingKey {
        case conversationID = "conversation_id"
        case userID = "user_id"
        case isTyping = "is_typing"
        case updatedAt = "updated_at"
    }
}

private struct NEXORespondContactRequestParameters: Encodable, Sendable {
    let requestID: String
    let accept: Bool
    enum CodingKeys: String, CodingKey {
        case requestID = "p_request_id"
        case accept = "p_accept"
    }
}

private struct NEXOReadMarkerUpdate: Encodable, Sendable {
    let lastReadAt: Date
    enum CodingKeys: String, CodingKey { case lastReadAt = "last_read_at" }
}

private struct NEXOCreateGroupParameters: Encodable, Sendable {
    let name: String
    let memberIDs: [UUID]
    enum CodingKeys: String, CodingKey {
        case name = "p_name"
        case memberIDs = "p_member_ids"
    }
}

private struct NEXOGroupInfoParameters: Encodable, Sendable {
    let conversationID: UUID
    let name: String
    let avatarPath: String?
    enum CodingKeys: String, CodingKey {
        case conversationID = "p_conversation_id"
        case name = "p_name"
        case avatarPath = "p_avatar_path"
    }
}

private struct NEXOGroupMembersParameters: Encodable, Sendable {
    let conversationID: UUID
    let memberIDs: [UUID]
    enum CodingKeys: String, CodingKey {
        case conversationID = "p_conversation_id"
        case memberIDs = "p_member_ids"
    }
}

private struct NEXOGroupMemberActionParameters: Encodable, Sendable {
    let conversationID: UUID
    let memberID: UUID
    enum CodingKeys: String, CodingKey {
        case conversationID = "p_conversation_id"
        case memberID = "p_member_id"
    }
}

private struct NEXOGroupRoleParameters: Encodable, Sendable {
    let conversationID: UUID
    let memberID: UUID
    let role: String
    enum CodingKeys: String, CodingKey {
        case conversationID = "p_conversation_id"
        case memberID = "p_member_id"
        case role = "p_role"
    }
}

@MainActor
final class NEXOMessagingService {
    private let supabase = NEXOSupabase.client

    func currentUserID() async throws -> UUID {
        try await supabase.auth.session.user.id
    }

    func searchUsers(prefix: String) async throws -> [NEXOUserSearchResult] {
        let query = prefix.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard query.count >= 3 else { return [] }
        return try await supabase.rpc("search_users", params: ["p_query": query]).execute().value
    }

    func sendContactRequest(username: String) async throws {
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "@", with: "").lowercased()
        let _: UUID = try await supabase
            .rpc("request_contact_by_username", params: ["p_username": cleanUsername])
            .execute().value
    }

    func respondToContactRequest(id: UUID, accept: Bool) async throws {
        let _: UUID = try await supabase.rpc(
            "respond_contact_request",
            params: NEXORespondContactRequestParameters(requestID: id.uuidString, accept: accept)
        ).execute().value
    }

    func createDirectConversation(with userID: UUID) async throws -> UUID {
        try await supabase.rpc(
            "create_direct_conversation",
            params: ["p_other_user_id": userID.uuidString]
        ).execute().value
    }

    func createGroup(name: String, memberIDs: [UUID]) async throws -> UUID {
        try await supabase.rpc(
            "create_group",
            params: NEXOCreateGroupParameters(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                memberIDs: Array(Set(memberIDs))
            )
        ).execute().value
    }

    func uploadGroupAvatar(data: Data, mimeType: String, conversationID: UUID) async throws -> String {
        guard !data.isEmpty, data.count <= 5 * 1024 * 1024 else {
            throw NEXOAttachmentError.fileTooLarge
        }
        let user = try await supabase.auth.session.user
        let ext: String
        switch mimeType.lowercased() {
        case "image/jpeg": ext = "jpg"
        case "image/png": ext = "png"
        case "image/webp": ext = "webp"
        case "image/heic": ext = "heic"
        default: throw NEXOAttachmentError.unsupportedImage
        }
        let path = "\(conversationID.uuidString.lowercased())/\(user.id.uuidString.lowercased())/group-avatar-\(UUID().uuidString.lowercased()).\(ext)"
        try await supabase.storage.from("conversation-media").upload(
            path: path,
            file: data,
            options: FileOptions(contentType: mimeType)
        )
        return path
    }

    func updateGroupInfo(conversationID: UUID, name: String, avatarPath: String?) async throws {
        try await supabase.rpc(
            "update_group_info",
            params: NEXOGroupInfoParameters(
                conversationID: conversationID,
                name: name,
                avatarPath: avatarPath
            )
        ).execute()
    }

    func loadGroupAvatarURL(conversationID: UUID) async throws -> String? {
        let conversation: NEXOConversationRecord = try await supabase
            .from("conversations").select()
            .eq("id", value: conversationID)
            .single().execute().value
        guard let path = conversation.groupAvatarPath else { return nil }
        let signedURL = try await supabase.storage
            .from("conversation-media")
            .createSignedURL(path: path, expiresIn: 3600)
        return signedURL.absoluteString
    }

    func addGroupMembers(conversationID: UUID, memberIDs: [UUID]) async throws {
        let _: Int = try await supabase.rpc(
            "add_group_members",
            params: NEXOGroupMembersParameters(
                conversationID: conversationID,
                memberIDs: Array(Set(memberIDs))
            )
        ).execute().value
    }

    func setGroupMemberRole(conversationID: UUID, memberID: UUID, role: String) async throws {
        try await supabase.rpc(
            "set_group_member_role",
            params: NEXOGroupRoleParameters(
                conversationID: conversationID,
                memberID: memberID,
                role: role
            )
        ).execute()
    }

    func removeGroupMember(conversationID: UUID, memberID: UUID) async throws {
        try await supabase.rpc(
            "remove_group_member",
            params: NEXOGroupMemberActionParameters(
                conversationID: conversationID,
                memberID: memberID
            )
        ).execute()
    }

    func leaveGroup(conversationID: UUID) async throws {
        try await supabase.rpc(
            "leave_group",
            params: ["p_conversation_id": conversationID.uuidString]
        ).execute()
    }

    func loadGroupMembers(conversationID: UUID) async throws -> [NEXOGroupMember] {
        try await supabase.rpc(
            "get_group_members",
            params: ["p_conversation_id": conversationID.uuidString]
        ).execute().value
    }

    func loadPendingRequests() async throws -> [NEXOIncomingContactRequest] {
        let user = try await supabase.auth.session.user
        let requests: [NEXOContactRequest] = try await supabase
            .from("contact_requests").select()
            .eq("recipient_id", value: user.id)
            .eq("status", value: "pending")
            .order("created_at", ascending: false).execute().value
        guard !requests.isEmpty else { return [] }
        let profiles: [NEXOProfile] = try await supabase
            .from("profiles").select()
            .in("id", values: requests.map { $0.senderID.uuidString })
            .execute().value
        return requests.compactMap { request in
            guard let profile = profiles.first(where: { $0.id == request.senderID }) else { return nil }
            return NEXOIncomingContactRequest(request: request, profile: profile)
        }
    }

    func loadContacts() async throws -> [NEXOProfile] {
        let user = try await supabase.auth.session.user
        let requests: [NEXOContactRequest] = try await supabase
            .from("contact_requests").select()
            .eq("status", value: "accepted").execute().value
        let ids = requests.compactMap { request -> String? in
            if request.senderID == user.id { return request.recipientID.uuidString }
            if request.recipientID == user.id { return request.senderID.uuidString }
            return nil
        }
        guard !ids.isEmpty else { return [] }
        return try await supabase.from("profiles").select()
            .in("id", values: Array(Set(ids))).order("display_name").execute().value
    }

    func loadConversations() async throws -> [NEXOConversationSummary] {
        let _: UUID = try await supabase.rpc("ensure_personal_storage_conversation").execute().value
        let user = try await supabase.auth.session.user
        let own: [NEXOConversationMemberRecord] = try await supabase
            .from("conversation_members").select()
            .eq("user_id", value: user.id).execute().value
        let ids = Array(Set(own.map { $0.conversationID.uuidString }))
        guard !ids.isEmpty else { return [] }

        let conversations: [NEXOConversationRecord] = try await supabase
            .from("conversations").select().in("id", values: ids)
            .order("updated_at", ascending: false).execute().value
        let members: [NEXOConversationMemberRecord] = try await supabase
            .from("conversation_members").select().in("conversation_id", values: ids)
            .execute().value
        let peerIDs = Array(Set(members.filter { $0.userID != user.id }.map { $0.userID.uuidString }))
        let profiles: [NEXOProfile] = peerIDs.isEmpty ? [] : try await supabase
            .from("profiles").select().in("id", values: peerIDs).execute().value
        let recent: [NEXOMessage] = try await supabase
            .from("messages").select().in("conversation_id", values: ids)
            .order("created_at", ascending: false).limit(100).execute().value

        var summaries: [NEXOConversationSummary] = []
        for conversation in conversations {
            let isPersonalStorage = conversation.kind == "personal_storage"
            let isGroup = conversation.type == "group" && !isPersonalStorage
            let peerID = members.first {
                $0.conversationID == conversation.id && $0.userID != user.id
            }?.userID
            let profile = profiles.first { $0.id == peerID }
            let message = recent.first { $0.conversationID == conversation.id }
            var avatarURL: String?
            if isGroup, let path = conversation.groupAvatarPath {
                let signedURL = try? await supabase.storage
                    .from("conversation-media")
                    .createSignedURL(path: path, expiresIn: 3600)
                avatarURL = signedURL?.absoluteString
            }
            summaries.append(
                NEXOConversationSummary(
                    id: conversation.id,
                    title: isPersonalStorage ? "Хранилище NEXO" : (isGroup ? (conversation.groupName ?? "Группа") : (profile?.displayName ?? "NEXO")),
                    username: isPersonalStorage || isGroup ? nil : profile?.username,
                    lastMessage: message?.content,
                    updatedAt: message?.createdAt ?? conversation.updatedAt,
                    isPersonalStorage: isPersonalStorage,
                    isGroup: isGroup,
                    memberCount: members.filter { $0.conversationID == conversation.id }.count,
                    avatarURL: avatarURL
                )
            )
        }
        return summaries.sorted {
            $0.isPersonalStorage && !$1.isPersonalStorage
        }
    }

    func loadMessages(conversationID: UUID) async throws -> [NEXOMessage] {
        try await supabase.from("messages").select()
            .eq("conversation_id", value: conversationID)
            .order("created_at", ascending: true).limit(200).execute().value
    }

    func loadPeerReadAt(conversationID: UUID) async throws -> Date? {
        let userID = try await currentUserID()
        let members: [NEXOConversationMemberRecord] = try await supabase
            .from("conversation_members").select()
            .eq("conversation_id", value: conversationID)
            .execute().value
        let otherMembers = members.filter { $0.userID != userID }
        guard !otherMembers.isEmpty,
              otherMembers.allSatisfy({ $0.lastReadAt != nil }) else { return nil }
        return otherMembers.compactMap(\.lastReadAt).min()
    }

    func loadPeerTyping(conversationID: UUID) async throws -> Bool {
        let userID = try await currentUserID()
        let cutoff = Date().addingTimeInterval(-8)
        let records: [NEXOTypingRecord] = try await supabase
            .from("conversation_typing").select()
            .eq("conversation_id", value: conversationID)
            .eq("is_typing", value: true)
            .gt("updated_at", value: cutoff)
            .execute().value
        return records.contains { $0.userID != userID }
    }

    func setTyping(_ isTyping: Bool, conversationID: UUID) async throws {
        let userID = try await currentUserID()
        try await supabase.from("conversation_typing").upsert(
            NEXOTypingUpsert(
                conversationID: conversationID,
                userID: userID,
                isTyping: isTyping,
                updatedAt: Date()
            ),
            onConflict: "conversation_id,user_id"
        ).execute()
    }

    func sendMessage(_ content: String, conversationID: UUID) async throws {
        let clean = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 4000 else { return }
        let user = try await supabase.auth.session.user
        try await supabase.from("messages").insert(
            NEXOMessageInsert(
                conversationID: conversationID,
                senderID: user.id,
                content: clean,
                attachmentPath: nil,
                attachmentMimeType: nil,
                attachmentFileName: nil,
                attachmentSizeBytes: nil
            )
        ).execute()
    }

    func sendAttachment(
        data: Data,
        fileName: String,
        mimeType: String,
        conversationID: UUID,
        messageContent: String? = nil
    ) async throws {
        guard !data.isEmpty, data.count <= 25 * 1024 * 1024 else {
            throw NEXOAttachmentError.fileTooLarge
        }
        let user = try await supabase.auth.session.user
        let safeName = URL(fileURLWithPath: fileName).lastPathComponent
            .replacingOccurrences(of: "/", with: "_")
        let ext = URL(fileURLWithPath: safeName).pathExtension
        let objectName = ext.isEmpty ? UUID().uuidString : "\(UUID().uuidString).\(ext)"
        let path = "\(conversationID.uuidString.lowercased())/\(user.id.uuidString.lowercased())/\(objectName)"

        try await supabase.storage
            .from("conversation-media")
            .upload(
                path: path,
                file: data,
                options: FileOptions(contentType: mimeType)
            )

        try await supabase.from("messages").insert(
            NEXOMessageInsert(
                conversationID: conversationID,
                senderID: user.id,
                content: messageContent ?? safeName,
                attachmentPath: path,
                attachmentMimeType: mimeType,
                attachmentFileName: safeName,
                attachmentSizeBytes: Int64(data.count)
            )
        ).execute()
    }

    func downloadAttachment(path: String) async throws -> Data {
        try await supabase.storage.from("conversation-media").download(path: path)
    }

    func markConversationRead(_ conversationID: UUID) async throws {
        let user = try await supabase.auth.session.user
        try await supabase.from("conversation_members")
            .update(NEXOReadMarkerUpdate(lastReadAt: Date()))
            .eq("conversation_id", value: conversationID)
            .eq("user_id", value: user.id).execute()
    }
}


enum NEXOAttachmentError: LocalizedError {
    case fileTooLarge
    case unsupportedImage

    var errorDescription: String? {
        switch self {
        case .fileTooLarge:
            return "Файл пустой или превышает допустимый размер."
        case .unsupportedImage:
            return "Для аватара выбери JPEG, PNG, WebP или HEIC."
        }
    }
}
