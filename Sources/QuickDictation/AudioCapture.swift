import AVFoundation
import DictationCore

enum AudioCaptureError: Error { case microphoneNotAuthorized, noInputDevice }

/// Collects mono buffers from the audio thread. Guarded by a lock.
private final class BufferCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var buffers: [AVAudioPCMBuffer] = []

    /// Appends the buffer; returns true only for the first buffer of the recording.
    func append(_ buffer: AVAudioPCMBuffer) -> Bool {
        lock.lock(); defer { lock.unlock() }
        buffers.append(buffer)
        return buffers.count == 1
    }

    func drain() -> [AVAudioPCMBuffer] {
        lock.lock(); defer { lock.unlock() }
        defer { buffers = [] }
        return buffers
    }
}

/// Voice-isolated microphone capture. The mic is open only between start() and stop().
@MainActor
final class AudioCapture {
    /// Called on the main actor once per recording, when the first audio buffer arrives.
    var onFirstBuffer: (() -> Void)?

    private var engine: AVAudioEngine?
    private var collector = BufferCollector()

    func start() throws {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        guard status == .authorized else { throw AudioCaptureError.microphoneNotAuthorized }

        let engine = AVAudioEngine()
        let input = engine.inputNode
        try input.setVoiceProcessingEnabled(true)
        let format = input.outputFormat(forBus: 0)
        guard MonoExtractor.isUsableInput(format) else { throw AudioCaptureError.noInputDevice }
        collector = BufferCollector()
        let notify: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in self?.onFirstBuffer?() }
        }
        input.installTap(onBus: 0, bufferSize: 4096, format: format,
                         block: Self.makeTapBlock(collector: collector, onFirst: notify))
        try engine.start()
        self.engine = engine
    }

    /// Stops the mic and writes the mono recording to a temporary .caf file.
    /// Returns nil if no audio arrived. The caller deletes the file.
    func stop() throws -> URL? {
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        guard let joined = MonoExtractor.concatenate(collector.drain()), joined.frameLength > 0 else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("qd-\(UUID().uuidString).caf")
        let file = try AVAudioFile(forWriting: url, settings: joined.format.settings)
        try file.write(from: joined)
        return url
    }

    /// nonisolated: the tap runs on the audio thread. A closure formed in main-actor code
    /// would trip Swift 6's isolation check there (see Task 7 crash).
    nonisolated private static func makeTapBlock(collector: BufferCollector,
                                                 onFirst: @escaping @Sendable () -> Void) -> AVAudioNodeTapBlock {
        { buffer, _ in
            if collector.append(MonoExtractor.channel0(of: buffer)) { onFirst() }
        }
    }
}
