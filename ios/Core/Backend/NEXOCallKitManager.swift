import AVFoundation
import Foundation
@preconcurrency import CallKit

/// Bridges NEXO's authenticated call lifecycle to the native iOS call UI.
/// PushKit/APNs delivery is intentionally separate: this manager can report
/// calls only after the app has received an authenticated call event.
@MainActor
final class NEXOCallKitManager: NSObject {
    static let shared = NEXOCallKitManager()

    var onAnswerCall: ((UUID) -> Void)?
    var onEndCall: ((UUID) -> Void)?

    private let provider: CXProvider
    private let controller = CXCallController()
    private var reportedCalls = Set<UUID>()

    private override init() {
        let configuration = CXProviderConfiguration(localizedName: "NEXO")
        configuration.supportsVideo = false
        configuration.maximumCallGroups = 1
        configuration.maximumCallsPerCallGroup = 1
        configuration.supportedHandleTypes = [.generic]
        provider = CXProvider(configuration: configuration)
        super.init()
        provider.setDelegate(self, queue: nil)
    }

    func startOutgoingCall(callID: UUID, contactName: String) async throws {
        let handle = CXHandle(type: .generic, value: contactName)
        let action = CXStartCallAction(call: callID, handle: handle)
        try await request(CXTransaction(action: action))
        provider.reportOutgoingCall(with: callID, startedConnectingAt: Date())
        reportedCalls.insert(callID)
    }

    func reportIncomingCall(callID: UUID, contactName: String) {
        guard reportedCalls.insert(callID).inserted else { return }
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .generic, value: contactName)
        update.localizedCallerName = contactName
        update.hasVideo = false
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false
        update.supportsDTMF = false

        provider.reportNewIncomingCall(with: callID, update: update) { [weak self] error in
            guard let error else { return }
            Task { @MainActor in
                self?.reportedCalls.remove(callID)
            }
        }
    }

    func reportConnected(callID: UUID) {
        provider.reportOutgoingCall(with: callID, connectedAt: Date())
    }

    func reportEnded(callID: UUID, failed: Bool = false, missed: Bool = false) {
        guard reportedCalls.remove(callID) != nil else { return }
        let reason: CXCallEndedReason = failed ? .failed : (missed ? .unanswered : .remoteEnded)
        provider.reportCall(with: callID, endedAt: Date(), reason: reason)
    }

    private func request(_ transaction: CXTransaction) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            controller.request(transaction) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
}

extension NEXOCallKitManager: CXProviderDelegate {
    nonisolated func providerDidReset(_ provider: CXProvider) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let ids = self.reportedCalls
            self.reportedCalls.removeAll()
            for id in ids {
                self.onEndCall?(id)
            }
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        action.fulfill()
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        let callID = action.callUUID
        action.fulfill()
        Task { @MainActor [weak self] in
            self?.onAnswerCall?(callID)
        }
    }

    nonisolated func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        let callID = action.callUUID
        action.fulfill()
        Task { @MainActor [weak self] in
            self?.onEndCall?(callID)
        }
    }

    nonisolated func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {}

    nonisolated func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {}
}
