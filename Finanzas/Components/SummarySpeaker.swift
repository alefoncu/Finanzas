import AVFoundation

/// Reads a short summary with the system voice. Nothing leaves the Mac; a second tap stops it.
@MainActor
final class SummarySpeaker {
    private let synthesizer = AVSpeechSynthesizer()

    func toggle(_ text: String) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        let code = AppPreferences.locale.language.languageCode?.identifier
        utterance.voice = AVSpeechSynthesisVoice(language: code == "es" ? "es-ES" : "en-US")
        synthesizer.speak(utterance)
    }
}
