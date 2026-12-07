/// Whether to paste the transcript or only leave it on the clipboard.
/// Paste only into the app that was frontmost at the stop press (wrong-window anti-goal).
public enum PasteDecision: Equatable, Sendable {
    case paste
    case copyOnly(status: String?)

    public static func decide(targetPID: Int32?, frontmostPID: Int32?, ownPID: Int32, accessibilityTrusted: Bool) -> PasteDecision {
        guard accessibilityTrusted else { return .copyOnly(status: "Missing: Accessibility") }
        guard let targetPID, frontmostPID == targetPID, frontmostPID != ownPID else {
            return .copyOnly(status: "App changed — text copied")
        }
        return .paste
    }
}
