import Testing
@testable import DictationCore

@Test func laterUpdateReplacesSameSegment() {
    var a = TranscriptAssembler()
    a.update(segmentStart: 0, text: "Can you")
    a.update(segmentStart: 0.004, text: "Can you send me the photos")
    #expect(a.text == "Can you send me the photos")
}

@Test func segmentsJoinInTimeOrder() {
    var a = TranscriptAssembler()
    a.update(segmentStart: 5.2, text: "The one with the cake.")
    a.update(segmentStart: 0, text: "Send me the photos.")
    #expect(a.text == "Send me the photos. The one with the cake.")
}

@Test func whitespaceOnlyIsEmpty() {
    var a = TranscriptAssembler()
    a.update(segmentStart: 0, text: "  \n ")
    #expect(a.text.isEmpty)
}

@Test func noUpdatesIsEmpty() { #expect(TranscriptAssembler().text.isEmpty) }
