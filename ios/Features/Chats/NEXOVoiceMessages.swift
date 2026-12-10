import AVFoundation
import Combine
import Foundation
import SwiftUI

struct NEXOVoiceRecording: Sendable {
    let data: Data
    let duration: TimeInterval
}

@MainActor
final class NEXOVoiceRecorder: ObservableObject {
    @Published private(set) var isRecording = false

    private var recorder: AVAudioRecorder?
    private var outputURL: URL?

    var elapsed: TimeInterval {
        recorder?.currentTime ?? 0
    }

    func start() async throws {
        let permission = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard permission else {
            throw NEXOVoiceRecorderError.permissionDenied
        }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("NEXO-voice-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 24_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64_000,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        let newRecorder = try AVAudioRecorder(url: url, settings: settings)
        newRecorder.prepareToRecord()
        guard newRecorder.record(forDuration: 180) else {
            try? session.setActive(false)
            throw NEXOVoiceRecorderError.recordingFailed
        }
        recorder = newRecorder
        outputURL = url
        isRecording = true
    }

    func stop() throws -> NEXOVoiceRecording {
        guard let recorder, let outputURL else {
            throw NEXOVoiceRecorderError.recordingFailed
        }
        let duration = recorder.currentTime
        recorder.stop()
        self.recorder = nil
        self.outputURL = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false)

        defer { try? FileManager.default.removeItem(at: outputURL) }
        guard duration > 0.4 else {
            throw NEXOVoiceRecorderError.tooShort
        }
        guard duration <= 180 else {
            throw NEXOVoiceRecorderError.tooLong
        }
        let data = try Data(contentsOf: outputURL)
        guard !data.isEmpty, data.count <= 25 * 1024 * 1024 else {
            throw NEXOVoiceRecorderError.fileTooLarge
        }
        return NEXOVoiceRecording(data: data, duration: duration)
    }

    func cancel() {
        recorder?.stop()
        recorder = nil
        isRecording = false
        if let outputURL {
            try? FileManager.default.removeItem(at: outputURL)
        }
        outputURL = nil
        try? AVAudioSession.sharedInstance().setActive(false)
    }
}

enum NEXOVoiceRecorderError: LocalizedError {
    case permissionDenied
    case recordingFailed
    case tooShort
    case tooLong
    case fileTooLarge

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Разреши NEXO доступ к микрофону в настройках iPhone."
        case .recordingFailed:
            return "Не удалось начать запись. Попробуй ещё раз."
        case .tooShort:
            return "Запись слишком короткая."
        case .tooLong:
            return "Голосовое сообщение не может быть длиннее 3 минут."
        case .fileTooLarge:
            return "Размер голосового сообщения превышает 25 МБ."
        }
    }
}

struct NEXOVoiceMessagePlayer: View {
    let path: String
    let title: String
    let isMine: Bool

    @State private var player: AVAudioPlayer?
    @State private var isLoading = false
    @State private var errorMessage: String?
    private let service = NEXOMessagingService()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            HStack(spacing: 11) {
                Button {
                    Task { await togglePlayback() }
                } label: {
                    Group {
                        if isLoading {
                            ProgressView().tint(isMine ? .black : Color.nexoPurple)
                        } else {
                            Image(systemName: player?.isPlaying == true ? "pause.fill" : "play.fill")
                                .font(.system(size: 17, weight: .semibold))
                        }
                    }
                    .foregroundStyle(isMine ? .black : Color.nexoPurple)
                    .frame(width: 38, height: 38)
                    .background(isMine ? .black.opacity(0.08) : Color.nexoPurple.opacity(0.16), in: Circle())
                }
                .disabled(isLoading)
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isMine ? .black : .white)
                        .lineLimit(1)

                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(isMine ? .black.opacity(0.13) : .white.opacity(0.16))
                            Capsule()
                                .fill(isMine ? .black.opacity(0.72) : Color.nexoPurple)
                                .frame(width: geometry.size.width * progress)
                        }
                    }
                    .frame(height: 3)

                    HStack {
                        Text(timeLabel)
                        Spacer()
                        if let errorMessage {
                            Text(errorMessage)
                                .lineLimit(1)
                        }
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isMine ? .black.opacity(0.52) : .white.opacity(0.48))
                }
            }
            .frame(width: 205)
        }
    }

    private var progress: CGFloat {
        guard let player, player.duration > 0 else { return 0 }
        return CGFloat(min(1, max(0, player.currentTime / player.duration)))
    }

    private var timeLabel: String {
        guard let player else { return "Нажми для прослушивания" }
        return "\(Self.time(player.currentTime)) / \(Self.time(player.duration))"
    }

    private static func time(_ value: TimeInterval) -> String {
        let seconds = max(0, Int(value))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    @MainActor
    private func togglePlayback() async {
        if let player {
            if player.isPlaying {
                player.pause()
            } else {
                if player.currentTime >= player.duration {
                    player.currentTime = 0
                }
                player.play()
            }
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
            let data = try await service.downloadAttachment(path: path)
            let newPlayer = try AVAudioPlayer(data: data)
            newPlayer.prepareToPlay()
            player = newPlayer
            newPlayer.play()
        } catch {
            errorMessage = "Не удалось загрузить"
        }
    }
}
