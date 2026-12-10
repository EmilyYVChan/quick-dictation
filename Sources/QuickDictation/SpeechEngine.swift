import DictationCore
import Foundation
import Speech

/// Apple's on-device speech engine (DictationTranscriber), run over a mono audio file.
@MainActor
final class SpeechEngine {
    private func makeTranscriber(_ language: DictationLanguage) -> DictationTranscriber {
        DictationTranscriber(locale: language.locale, preset: .shortDictation)
    }

    func isModelInstalled(for language: DictationLanguage) async -> Bool {
        // A thrown error means "can't tell": treat as not installed (try? would flatten it to nil = installed).
        do {
            return try await AssetInventory.assetInstallationRequest(supporting: [makeTranscriber(language)]) == nil
        } catch {
            return false
        }
    }

    func installModel(for language: DictationLanguage) async throws {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [makeTranscriber(language)]) {
            try await request.downloadAndInstall()
        }
    }

    /// Transcribe a mono audio file. Results are never marked final for short clips,
    /// so the latest text per segment is kept (TranscriptAssembler).
    func transcribe(fileAt url: URL, language: DictationLanguage) async throws -> String {
        let transcriber = makeTranscriber(language)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let collector = Task { () throws -> String in
            var assembler = TranscriptAssembler()
            for try await result in transcriber.results {
                assembler.update(segmentStart: result.range.start.seconds, text: String(result.text.characters))
            }
            return assembler.text
        }
        let file = try AVAudioFile(forReading: url)
        try await analyzer.start(inputAudioFile: file, finishAfterFile: true)
        return try await collector.value
    }
}
