import AVFoundation
import Foundation
@preconcurrency import WebRTC

/// Coordinates SDP negotiation and trickle ICE for one authenticated NEXO call.
/// ICE server URLs are injected at runtime; credentials must never be embedded
/// in the application bundle.
@MainActor
final class NEXOWebRTCCallSession: NSObject {
    private let call: NEXOCallRecord
    private let currentUserID: UUID
    private let remoteUserID: UUID
    private let iceServerURLs: [String]
    private let engine = NEXOWebRTCEngine()
    private let signaling = NEXOCallSignalingService()

    private var peerConnection: RTCPeerConnection?
    private var localAudioTrack: RTCAudioTrack?
    private var signalTask: Task<Void, Never>?
    private var pendingRemoteCandidates: [RTCIceCandidate] = []
    private var hasRemoteDescription = false

    var onICEStateChanged: (@MainActor (RTCIceConnectionState) -> Void)?

    init(call: NEXOCallRecord, currentUserID: UUID, iceServerURLs: [String]) throws {
        guard currentUserID == call.callerID || currentUserID == call.calleeID else {
            throw NEXOWebRTCCallError.notParticipant
        }
        let remoteID = currentUserID == call.callerID ? call.calleeID : call.callerID
        guard !iceServerURLs.isEmpty else {
            throw NEXOWebRTCError.missingICEServers
        }

        self.call = call
        self.currentUserID = currentUserID
        self.remoteUserID = remoteID
        self.iceServerURLs = iceServerURLs
        super.init()
    }

    /// Starts the signaling listener before creating an offer, so an early
    /// answer or candidate cannot be lost during subscription setup.
    func start() async throws {
        guard peerConnection == nil else { return }
        try await requestMicrophonePermission()
        try engine.configureAudioSession()
        peerConnection = try engine.makePeerConnection(
            iceServerURLs: iceServerURLs,
            delegate: self
        )
        guard let peerConnection else {
            throw NEXOWebRTCError.peerConnectionCreationFailed
        }
        let audioTrack = engine.makeAudioTrack()
        peerConnection.add(audioTrack, streamIds: ["nexo-audio"])
        localAudioTrack = audioTrack

        signalTask = Task { [weak self] in
            guard let self else { return }
            await self.signaling.observeIncoming(callID: self.call.id) { [weak self] signal in
                await self?.receive(signal)
            }
        }

        if currentUserID == call.callerID {
            try await createAndSendOffer()
        }
    }

    func setMicrophoneEnabled(_ enabled: Bool) {
        localAudioTrack?.isEnabled = enabled
    }

    func close() {
        localAudioTrack?.isEnabled = false
        localAudioTrack = nil
        signalTask?.cancel()
        signalTask = nil
        peerConnection?.close()
        peerConnection = nil
        pendingRemoteCandidates.removeAll()
        hasRemoteDescription = false
    }

    private func requestMicrophonePermission() async throws {
        let granted = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard granted else {
            throw NEXOWebRTCCallError.microphonePermissionDenied
        }
    }

    private func createAndSendOffer() async throws {
        guard let peerConnection else { throw NEXOWebRTCCallError.sessionNotStarted }
        let constraints = RTCMediaConstraints(
            mandatoryConstraints: [
                kRTCMediaConstraintsOfferToReceiveAudio: kRTCMediaConstraintsValueTrue,
                kRTCMediaConstraintsOfferToReceiveVideo: kRTCMediaConstraintsValueFalse
            ],
            optionalConstraints: nil
        )
        let offer: RTCSessionDescription = try await withCheckedThrowingContinuation { continuation in
            peerConnection.offer(for: constraints) { description, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let description {
                    continuation.resume(returning: description)
                } else {
                    continuation.resume(throwing: NEXOWebRTCCallError.missingSessionDescription)
                }
            }
        }
        try await setLocalDescription(offer)
        try await signaling.send(
            callID: call.id,
            recipientID: remoteUserID,
            type: "offer",
            payload: NEXOCallSignalPayload(sdp: offer.sdp, sdpType: "offer")
        )
    }

    private func receive(_ signal: NEXOCallSignal) async {
        guard signal.callID == call.id,
              signal.senderID == remoteUserID,
              signal.recipientID == currentUserID,
              let peerConnection else { return }

        do {
            switch signal.signalType {
            case "offer":
                guard let sdp = signal.payload.sdp else { return }
                let description = RTCSessionDescription(type: .offer, sdp: sdp)
                try await setRemoteDescription(description)
                let constraints = RTCMediaConstraints(
                    mandatoryConstraints: [
                        kRTCMediaConstraintsOfferToReceiveAudio: kRTCMediaConstraintsValueTrue,
                        kRTCMediaConstraintsOfferToReceiveVideo: kRTCMediaConstraintsValueFalse
                    ],
                    optionalConstraints: nil
                )
                let answer: RTCSessionDescription = try await withCheckedThrowingContinuation { continuation in
                    peerConnection.answer(for: constraints) { description, error in
                        if let error {
                            continuation.resume(throwing: error)
                        } else if let description {
                            continuation.resume(returning: description)
                        } else {
                            continuation.resume(throwing: NEXOWebRTCCallError.missingSessionDescription)
                        }
                    }
                }
                try await setLocalDescription(answer)
                try await signaling.send(
                    callID: call.id,
                    recipientID: remoteUserID,
                    type: "answer",
                    payload: NEXOCallSignalPayload(sdp: answer.sdp, sdpType: "answer")
                )

            case "answer":
                guard currentUserID == call.callerID,
                      let sdp = signal.payload.sdp else { return }
                try await setRemoteDescription(
                    RTCSessionDescription(type: .answer, sdp: sdp)
                )

            case "ice_candidate":
                guard let candidateText = signal.payload.candidate else { return }
                let candidate = RTCIceCandidate(
                    sdp: candidateText,
                    sdpMLineIndex: signal.payload.sdpMLineIndex ?? 0,
                    sdpMid: signal.payload.sdpMid
                )
                if hasRemoteDescription {
                    try await addRemoteCandidate(candidate)
                } else {
                    pendingRemoteCandidates.append(candidate)
                }

            default:
                break
            }
        } catch {
            // The owning call UI can surface a localized failure in the next
            // call-session UI layer. Never silently treat a failed negotiation
            // as a connected call.
        }
    }

    private func setLocalDescription(_ description: RTCSessionDescription) async throws {
        guard let peerConnection else { throw NEXOWebRTCCallError.sessionNotStarted }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            peerConnection.setLocalDescription(description) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private func setRemoteDescription(_ description: RTCSessionDescription) async throws {
        guard let peerConnection else { throw NEXOWebRTCCallError.sessionNotStarted }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            peerConnection.setRemoteDescription(description) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
        hasRemoteDescription = true
        let queued = pendingRemoteCandidates
        pendingRemoteCandidates.removeAll()
        for candidate in queued {
            try await addRemoteCandidate(candidate)
        }
    }

    private func addRemoteCandidate(_ candidate: RTCIceCandidate) async throws {
        guard let peerConnection else { throw NEXOWebRTCCallError.sessionNotStarted }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            peerConnection.add(candidate) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
}

extension NEXOWebRTCCallSession: RTCPeerConnectionDelegate {
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}

    nonisolated func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {
        Task { @MainActor [weak self] in
            self?.onICEStateChanged?(newState)
        }
    }

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            try? await signaling.send(
                callID: call.id,
                recipientID: remoteUserID,
                type: "ice_candidate",
                payload: NEXOCallSignalPayload(
                    candidate: candidate.sdp,
                    sdpMid: candidate.sdpMid,
                    sdpMLineIndex: candidate.sdpMLineIndex
                )
            )
        }
    }

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}

    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}
}

enum NEXOWebRTCCallError: LocalizedError {
    case notParticipant
    case sessionNotStarted
    case missingSessionDescription
    case microphonePermissionDenied

    var errorDescription: String? {
        switch self {
        case .notParticipant:
            return "Ты не являешься участником этого звонка."
        case .sessionNotStarted:
            return "WebRTC-сессия ещё не запущена."
        case .missingSessionDescription:
            return "WebRTC не создал описание соединения."
        case .microphonePermissionDenied:
            return "Разреши NEXO доступ к микрофону в настройках iPhone."
        }
    }
}
