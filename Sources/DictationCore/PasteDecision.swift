/// Whether to paste the transcript or only leave it on the clipboard.
/// Pastes into whichever app is frontmost when the text arrives (user decision,
/// 2026-12-10), except Quick Dictation itself (its menu may be open).
public enum PasteDecision: Equatable, Sendable {
    case paste
    case copyOnly(status: String?)

    /// `ownMenuOpen`: a status-item menu doesn't make the app frontmost, so check it directly;
    /// a ⌘V posted while the menu is tracking would be swallowed.
    public static func decide(ownMenuOpen: Bool, frontmostPID: Int32?, ownPID: Int32, accessibilityTrusted: Bool) -> PasteDecision {
        guard accessibilityTrusted else { return .copyOnly(status: "Missing: Accessibility") }
        guard !ownMenuOpen, let frontmostPID, frontmostPID != ownPID else {
            return .copyOnly(status: "App changed — text copied")
        }
        return .paste
    }
}
