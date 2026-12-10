import Foundation
@preconcurrency import Supabase

struct NEXOCallSignalPayload: Codable, Sendable {
    let sdp: String?
    let sdpType: String?
    let candidate: String?
    let sdpMid: String?
    let sdpMLineIndex: Int32?
    let usernameFragment: String?

    init(
        sdp: String? = nil,
        sdpType: String? = nil,
        candidate: String? = nil,
        sdpMid: String? = nil,
        sdpMLineIndex: Int32? = nil,
        usernameFragment: String? = nil
    ) {
        self.sdp = sdp
        self.sdpType = sdpType
        self.candidate = candidate
        self.sdpMid = sdpMid
        self.sdpMLineIndex = sdpMLineIndex
        self.usernameFragment = usernameFragment
    }

    enum CodingKeys: String, CodingKey {
        case sdp, candidate
        case sdpType = "sdp_type"
        case sdpMid = "sdp_mid"
        case sdpMLineIndex = "sdp_mline_index"
        case usernameFragment = "username_fragment"
    }
}

struct NEXOCallSignal: Decodable, Identifiable, Sendable {
    let id: UUID
    let callID: UUID
    let senderID: UUID
    let recipientID: UUID
    let signalType: String
    let payload: NEXOCallSignalPayload
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, payload
        case callID = "call_id"
        case senderID = "sender_id"
        case recipientID = "recipient_id"
        case signalType = "signal_type"
        case createdAt = "created_at"
    }
}

private struct NEXOInsertCallSignal: Encodable, Sendable {
    let callID: UUID
    let senderID: UUID
    let recipientID: UUID
    let signalType: String
    let payload: NEXOCallSignalPayload

    enum CodingKeys: String, CodingKey {
        case payload
        case callID = "call_id"
        case senderID = "sender_id"
        case recipientID = "recipient_id"
        case signalType = "signal_type"
    }
}

@MainActor
final class NEXOCallSignalingService {
    private let supabase = NEXOSupabase.client

    func send(
        callID: UUID,
        recipientID: UUID,
        type: String,
        payload: NEXOCallSignalPayload
    ) async throws {
        guard ["offer", "answer", "ice_candidate"].contains(type) else {
            throw NEXOCallSignalingError.unsupportedSignal
        }
        let user = try await supabase.auth.session.user
        try await supabase
            .from("call_signals")
            .insert(NEXOInsertCallSignal(
                callID: callID,
                senderID: user.id,
                recipientID: recipientID,
                signalType: type,
                payload: payload
            ))
            .execute()
    }

    func loadIncoming(callID: UUID) async throws -> [NEXOCallSignal] {
        let user = try await supabase.auth.session.user
        return try await supabase
            .from("call_signals")
            .select()
            .eq("call_id", value: callID.uuidString)
            .eq("recipient_id", value: user.id.uuidString)
            .order("created_at", ascending: true)
            .limit(200)
            .execute()
            .value
    }

    func observeIncoming(
        callID: UUID,
        onSignal: @escaping @MainActor (NEXOCallSignal) async -> Void
    ) async {
        let userID: UUID
        do {
            userID = try await supabase.auth.session.user.id
        } catch {
            return
        }

        let channel = await supabase.channel("nexo-call-signal-\(callID.uuidString)")
        let changes = await channel.postgresChange(
            InsertAction.self,
            schema: "public",
            table: "call_signals"
        )
        await channel.subscribe()

        // Load after subscribing to avoid missing a signal during setup.
        var delivered = Set<UUID>()
        do {
            for signal in try await loadIncoming(callID: callID) {
                guard !delivered.contains(signal.id), signal.recipientID == userID else { continue }
                delivered.insert(signal.id)
                await onSignal(signal)
            }
        } catch {
            // The realtime stream remains active; transient fetch errors are non-fatal.
        }

        for await change in changes {
            guard !Task.isCancelled else { break }
            do {
                for signal in try await loadIncoming(callID: callID) {
                    guard !delivered.contains(signal.id), signal.recipientID == userID else { continue }
                    delivered.insert(signal.id)
                    await onSignal(signal)
                }
            } catch {
                // A later insert will trigger another attempt to fetch pending signals.
            }
        }
        await channel.unsubscribe()
    }
}

enum NEXOCallSignalingError: LocalizedError {
    case unsupportedSignal

    var errorDescription: String? {
        "Неподдерживаемый тип сигнала звонка."
    }
}
