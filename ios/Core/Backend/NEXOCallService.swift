import Foundation
@preconcurrency import Supabase

struct NEXOCallRecord: Decodable, Identifiable, Sendable {
    let id: UUID
    let conversationID: UUID
    let callerID: UUID
    let calleeID: UUID
    let callType: String
    let status: String
    let createdAt: Date
    let answeredAt: Date?
    let endedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, status
        case conversationID = "conversation_id"
        case callerID = "caller_id"
        case calleeID = "callee_id"
        case callType = "call_type"
        case createdAt = "created_at"
        case answeredAt = "answered_at"
        case endedAt = "ended_at"
    }
}

private struct NEXOStartCallParameters: Encodable, Sendable {
    let conversationID: String
    let callType: String

    enum CodingKeys: String, CodingKey {
        case conversationID = "p_conversation_id"
        case callType = "p_call_type"
    }
}

private struct NEXORespondToCallParameters: Encodable, Sendable {
    let callID: String
    let accept: Bool

    enum CodingKeys: String, CodingKey {
        case callID = "p_call_id"
        case accept = "p_accept"
    }
}

private struct NEXOEndCallParameters: Encodable, Sendable {
    let callID: String

    enum CodingKeys: String, CodingKey {
        case callID = "p_call_id"
    }
}

@MainActor
final class NEXOCallService {
    private let supabase = NEXOSupabase.client

    func startCall(conversationID: UUID, type: String) async throws -> UUID {
        try await supabase.rpc(
            "start_call",
            params: NEXOStartCallParameters(
                conversationID: conversationID.uuidString,
                callType: type
            )
        ).execute().value
    }

    func respondToCall(id: UUID, accept: Bool) async throws {
        let _: UUID = try await supabase.rpc(
            "respond_to_call",
            params: NEXORespondToCallParameters(
                callID: id.uuidString,
                accept: accept
            )
        ).execute().value
    }

    func endCall(id: UUID) async throws {
        let _: UUID = try await supabase.rpc(
            "end_call",
            params: NEXOEndCallParameters(callID: id.uuidString)
        ).execute().value
    }

    func loadCall(id: UUID) async throws -> NEXOCallRecord {
        try await supabase
            .from("call_sessions")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    func loadHistory() async throws -> [NEXOCallRecord] {
        let user = try await supabase.auth.session.user
        return try await supabase
            .from("call_sessions")
            .select()
            .or("caller_id.eq.\\(user.id.uuidString),callee_id.eq.\\(user.id.uuidString)")
            .order("created_at", ascending: false)
            .limit(100)
            .execute()
            .value
    }
}
