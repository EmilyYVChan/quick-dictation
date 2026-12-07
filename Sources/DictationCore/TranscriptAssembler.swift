import Foundation

/// Builds the final transcript from speech-engine results.
///
/// Apple's engine re-sends a segment's text as it refines it and, for short clips,
/// never marks results final. So keep the latest text per segment start time.
public struct TranscriptAssembler {
    private static let sameSegmentTolerance = 0.01
    private var segments: [(start: Double, text: String)] = []

    public init() {}

    public mutating func update(segmentStart: Double, text: String) {
        if let i = segments.firstIndex(where: { abs($0.start - segmentStart) < Self.sameSegmentTolerance }) {
            segments[i].text = text
        } else {
            segments.append((segmentStart, text))
        }
    }

    public var text: String {
        segments
            .sorted { $0.start < $1.start }
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
