import AVFoundation

/// Voice processing delivers the same signal on every channel (9 on this Mac), and
/// Apple's speech engine returns nothing for multichannel audio. Keep channel 0 only.
public enum MonoExtractor {
    /// False when there's no usable input device (e.g. lid closed, no external mic):
    /// installing a tap with such a format raises an Objective-C exception.
    public static func isUsableInput(_ format: AVAudioFormat) -> Bool {
        format.sampleRate > 0 && format.channelCount > 0
    }

    public static func channel0(of buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer {
        let src = buffer.format
        let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: src.sampleRate, channels: 1, interleaved: false)!
        let out = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: max(buffer.frameLength, 1))!
        out.frameLength = buffer.frameLength
        let stride = src.isInterleaved ? Int(src.channelCount) : 1
        let input = buffer.floatChannelData![0]
        let output = out.floatChannelData![0]
        for i in 0..<Int(buffer.frameLength) { output[i] = input[i * stride] }
        return out
    }

    public static func concatenate(_ buffers: [AVAudioPCMBuffer]) -> AVAudioPCMBuffer? {
        guard let first = buffers.first else { return nil }
        let total = buffers.reduce(0) { $0 + Int($1.frameLength) }
        let out = AVAudioPCMBuffer(pcmFormat: first.format, frameCapacity: AVAudioFrameCount(max(total, 1)))!
        var offset = 0
        for b in buffers {
            let n = Int(b.frameLength)
            for c in 0..<Int(first.format.channelCount) {
                out.floatChannelData![c].advanced(by: offset).update(from: b.floatChannelData![c], count: n)
            }
            offset += n
        }
        out.frameLength = AVAudioFrameCount(total)
        return out
    }
}
