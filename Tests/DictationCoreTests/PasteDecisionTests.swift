import Testing
@testable import DictationCore

private let appChanged = PasteDecision.copyOnly(status: "App changed — text copied")

@Test func pastesWhenSameAppFrontmost() {
    #expect(PasteDecision.decide(targetPID: 10, frontmostPID: 10, ownPID: 1, accessibilityTrusted: true) == .paste)
}

@Test func copiesWhenAppChanged() {
    #expect(PasteDecision.decide(targetPID: 10, frontmostPID: 20, ownPID: 1, accessibilityTrusted: true) == appChanged)
}

@Test func copiesWhenOwnAppFrontmost() {
    #expect(PasteDecision.decide(targetPID: 1, frontmostPID: 1, ownPID: 1, accessibilityTrusted: true) == appChanged)
}

@Test func copiesWhenNoTarget() {
    #expect(PasteDecision.decide(targetPID: nil, frontmostPID: 10, ownPID: 1, accessibilityTrusted: true) == appChanged)
}

@Test func copiesWhenNotTrusted() {
    #expect(PasteDecision.decide(targetPID: 10, frontmostPID: 10, ownPID: 1, accessibilityTrusted: false)
            == .copyOnly(status: "Missing: Accessibility"))
}
