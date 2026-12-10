import AVFoundation
import Testing
@testable import DictationCore

private func monoBuffer(_ samples: [Float], rate: Double = 48_000) -> AVAudioPCMBuffer {
    let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!
    let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(samples.count))!
    b.frameLength = AVAudioFrameCount(samples.count)
    for (i, s) in samples.enumerated() { b.floatChannelData![0][i] = s }
    return b
}

/// Formats with more than 2 channels need an explicit layout (the real mic format has one).
private func discreteFormat(channels: UInt32, interleaved: Bool) -> AVAudioFormat {
    let layout = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | channels)!
    return AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, interleaved: interleaved, channelLayout: layout)
}

@Test func takesChannelZeroOfNine() {
    let fmt = discreteFormat(channels: 9, interleaved: false)
    let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 4)!; b.frameLength = 4
    for c in 0..<9 { for i in 0..<4 { b.floatChannelData![c][i] = Float(c * 10 + i) } }
    let m = MonoExtractor.channel0(of: b)
    #expect(m.format.channelCount == 1)
    #expect(m.format.sampleRate == 48_000)
    #expect((0..<4).map { m.floatChannelData![0][$0] } == [0, 1, 2, 3])
}

@Test func takesChannelZeroOfInterleaved() {
    let fmt = discreteFormat(channels: 3, interleaved: true)
    let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 2)!; b.frameLength = 2
    let raw = b.floatChannelData![0]
    for (i, v) in [Float(1), 9, 9, 2, 9, 9].enumerated() { raw[i] = v }
    let m = MonoExtractor.channel0(of: b)
    #expect(m.format.channelCount == 1)
    #expect((0..<2).map { m.floatChannelData![0][$0] } == [1, 2])
}

@Test func concatenatesInOrder() {
    let joined = MonoExtractor.concatenate([monoBuffer([1, 2]), monoBuffer([3])])
    #expect(joined?.frameLength == 3)
    #expect((0..<3).map { joined!.floatChannelData![0][$0] } == [1, 2, 3])
}

@Test func concatenateEmptyIsNil() { #expect(MonoExtractor.concatenate([]) == nil) }

@Test func rejectsZeroSampleRateInput() {
    // No usable input device (e.g. lid closed, no external mic) reports a 0 Hz format;
    // installTap with it raises an Objective-C exception and crashes the app.
    let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 0, channels: 1, interleaved: false)
    #expect(fmt.map(MonoExtractor.isUsableInput) ?? false == false)
}

@Test func acceptsNineChannelVoiceProcessedInput() {
    #expect(MonoExtractor.isUsableInput(discreteFormat(channels: 9, interleaved: false)))
}
