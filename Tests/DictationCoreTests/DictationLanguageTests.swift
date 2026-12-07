import Foundation
import Testing
@testable import DictationCore

private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "test-\(UUID())")! }

@Test func defaultIsUK() { #expect(DictationLanguage.load(from: freshDefaults()) == .uk) }

@Test func roundTrips() {
    let d = freshDefaults()
    DictationLanguage.us.save(to: d)
    #expect(DictationLanguage.load(from: d) == .us)
}

@Test func unknownValueFallsBackToUK() {
    let d = freshDefaults()
    d.set("fr_FR", forKey: DictationLanguage.defaultsKey)
    #expect(DictationLanguage.load(from: d) == .uk)
}

@Test func menuOrder() {
    #expect(DictationLanguage.allCases.map(\.rawValue) == ["en_GB", "en_US", "en_AU"])
    #expect(DictationLanguage.allCases.map(\.displayName) == ["UK English", "US English", "Australian English"])
}
