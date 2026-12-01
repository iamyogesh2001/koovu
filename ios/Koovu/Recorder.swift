import AVFoundation
import Foundation

@MainActor
final class Recorder {
    private var recorder: AVAudioRecorder?
    private var fileURL: URL?
    private(set) var isRecording = false
    private var startedAt: Date?

    var elapsed: TimeInterval {
        guard let startedAt else { return 0 }
        return Date().timeIntervalSince(startedAt)
    }

    func start() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("koovu-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false,
        ]
        let audio = try AVAudioRecorder(url: url, settings: settings)
        audio.prepareToRecord()
        guard audio.record() else { throw RecorderError.failed }
        recorder = audio
        fileURL = url
        startedAt = Date()
        isRecording = true
    }

    func stop() -> Data? {
        recorder?.stop()
        isRecording = false
        startedAt = nil
        defer {
            recorder = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        guard let fileURL else { return nil }
        let data = try? Data(contentsOf: fileURL)
        try? FileManager.default.removeItem(at: fileURL)
        self.fileURL = nil
        return data
    }

    enum RecorderError: LocalizedError {
        case failed
        var errorDescription: String? { "Couldn't start the microphone." }
    }
}
