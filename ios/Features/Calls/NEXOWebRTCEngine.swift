import Foundation
import WebRTC

enum NEXOWebRTCError: LocalizedError {
    case missingICEServers
    case peerConnectionCreationFailed

    var errorDescription: String? {
        switch self {
        case .missingICEServers:
            return "Для звонка не настроены ICE-серверы."
        case .peerConnectionCreationFailed:
            return "Не удалось создать WebRTC-соединение."
        }
    }
}

/// Creates the native WebRTC peer connection. Signaling and TURN credentials
/// are supplied by the call coordinator; this type never embeds public
/// infrastructure credentials in the app.
@MainActor
final class NEXOWebRTCEngine {
    private let factory: RTCPeerConnectionFactory

    init() {
        factory = RTCPeerConnectionFactory(
            encoderFactory: RTCDefaultVideoEncoderFactory(),
            decoderFactory: RTCDefaultVideoDecoderFactory()
        )
    }

    func makePeerConnection(iceServerURLs: [String]) throws -> RTCPeerConnection {
        guard !iceServerURLs.isEmpty else {
            throw NEXOWebRTCError.missingICEServers
        }

        let configuration = RTCConfiguration()
        configuration.iceServers = [
            RTCIceServer(urlStrings: iceServerURLs)
        ]
        configuration.sdpSemantics = .unifiedPlan

        let constraints = RTCMediaConstraints(
            mandatoryConstraints: nil,
            optionalConstraints: nil
        )

        guard let connection = factory.peerConnection(
            with: configuration,
            constraints: constraints,
            delegate: nil
        ) else {
            throw NEXOWebRTCError.peerConnectionCreationFailed
        }

        return connection
    }
}
