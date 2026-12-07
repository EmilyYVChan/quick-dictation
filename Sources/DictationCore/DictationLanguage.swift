import Foundation

/// Dictation languages offered in the menu, in menu order. UK English is the default.
public enum DictationLanguage: String, CaseIterable, Sendable {
    case uk = "en_GB"
    case us = "en_US"
    case australia = "en_AU"

    public static let defaultsKey = "language"

    public var displayName: String {
        switch self {
        case .uk: "UK English"
        case .us: "US English"
        case .australia: "Australian English"
        }
    }

    public var locale: Locale { Locale(identifier: rawValue) }

    public static func load(from defaults: UserDefaults) -> DictationLanguage {
        defaults.string(forKey: defaultsKey).flatMap(DictationLanguage.init(rawValue:)) ?? .uk
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(rawValue, forKey: Self.defaultsKey)
    }
}
