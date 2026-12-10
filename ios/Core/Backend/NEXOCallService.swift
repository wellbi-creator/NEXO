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

@MainActor
final class NEXOCallService {
    private let supabase = NEXOSupabase.client

    func loadHistory() async throws -> [NEXOCallRecord] {
        let user = try await supabase.auth.session.user
        return try await supabase
            .from("call_sessions")
            .select()
            .or("caller_id.eq.\(user.id.uuidString),callee_id.eq.\(user.id.uuidString)")
            .order("created_at", ascending: false)
            .limit(100)
            .execute()
            .value
    }

    func observeCalls() async -> (AsyncStream<AnyAction>, RealtimeChannelV2) {
        let channel = await supabase.channel("nexo-call-history")
        let changes = await channel.postgresChange(
            AnyAction.self,
            schema: "public",
            table: "call_sessions"
        )
        await channel.subscribe()
        return (changes, channel)
    }
}
