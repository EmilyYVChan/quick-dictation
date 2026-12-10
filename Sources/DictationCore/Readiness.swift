/// Whether recording may start, and if not, the status that says why.
public enum Readiness {
    public enum ModelState: Sendable { case installed, downloading, missing }

    public static func blocker(model: ModelState, microphoneAuthorized: Bool, speechAuthorized: Bool) -> String? {
        switch model {
        case .downloading: return "Downloading speech model…"
        case .missing: return "Speech model not installed"
        case .installed: break
        }
        if !microphoneAuthorized { return "Missing: Microphone" }
        if !speechAuthorized { return "Missing: Speech Recognition" }
        return nil
    }
}
