import Testing
@testable import DictationCore

// User decision (2026-12-10): paste into whichever app is frontmost when the text
// arrives, even if it differs from the app at the stop press.

private let ownAppFrontmost = PasteDecision.copyOnly(status: "App changed — text copied")

@Test func pastesWhenSameAppFrontmost() {
    #expect(PasteDecision.decide(ownMenuOpen: false, frontmostPID: 10, ownPID: 1, accessibilityTrusted: true) == .paste)
}

@Test func pastesIntoAppSwitchedToBeforeTextArrives() {
    // Stop pressed in app 10, user clicked app 20 before delivery: paste into 20.
    #expect(PasteDecision.decide(ownMenuOpen: false, frontmostPID: 20, ownPID: 1, accessibilityTrusted: true) == .paste)
}

@Test func copiesWhenOwnAppFrontmost() {
    #expect(PasteDecision.decide(ownMenuOpen: false, frontmostPID: 1, ownPID: 1, accessibilityTrusted: true) == ownAppFrontmost)
}

@Test func copiesWhenNoFrontmostApp() {
    #expect(PasteDecision.decide(ownMenuOpen: false, frontmostPID: nil, ownPID: 1, accessibilityTrusted: true) == ownAppFrontmost)
}

@Test func copiesWhenNotTrusted() {
    #expect(PasteDecision.decide(ownMenuOpen: false, frontmostPID: 10, ownPID: 1, accessibilityTrusted: false)
            == .copyOnly(status: "Missing: Accessibility"))
}

@Test func copiesWhenOwnMenuOpenEvenIfAnotherAppIsFrontmost() {
    // A status-item menu doesn't make the app frontmost, so the PID check alone misses it.
    #expect(PasteDecision.decide(ownMenuOpen: true, frontmostPID: 10, ownPID: 1, accessibilityTrusted: true) == ownAppFrontmost)
}
