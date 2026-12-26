import AVFoundation
import GroovePilotCore
import Speech

/// Microphone to text. Recognition is on-device only; audio is never stored or sent.
final class Listener {
    enum Failure: LocalizedError {
        case mic, speech, unavailable
        var errorDescription: String? {
            switch self {
            case .mic: return L("Ich darf das Mikrofon nicht benutzen. Erlaube es unter Systemeinstellungen > Datenschutz & Sicherheit > Mikrofon.", "I may not use the microphone. Allow it in System Settings > Privacy & Security > Microphone.")
            case .speech: return L("Spracherkennung ist nicht erlaubt. Erlaube sie unter Systemeinstellungen > Datenschutz & Sicherheit > Spracherkennung.", "Speech recognition is not allowed. Allow it in System Settings > Privacy & Security > Speech Recognition.")
            case .unavailable: return L("Die lokale Spracherkennung ist nicht verfügbar, oder es ist kein Mikrofon angeschlossen.", "On-device speech recognition for this language is not available, or no microphone is connected.")
            }
        }
    }

    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var text = "", before = "", segment = ""
    private var finish: ((String) -> Void)?

    static func authorize() async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw Failure.mic }
        let s = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard s == .authorized else { throw Failure.speech }
    }

    func start(language: String, hints: [String], partial: @escaping (String) -> Void) throws {
        cancel()
        guard let rec = SFSpeechRecognizer(locale: Locale(identifier: language)), rec.supportsOnDeviceRecognition else { throw Failure.unavailable }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition = true
        req.shouldReportPartialResults = true
        req.contextualStrings = Array(hints.prefix(100))
        let eng = AVAudioEngine(), fmt = eng.inputNode.outputFormat(forBus: 0)
        guard fmt.sampleRate > 0, fmt.channelCount > 0 else { throw Failure.unavailable }
        eng.inputNode.installTap(onBus: 0, bufferSize: 1024, format: fmt) { b, _ in req.append(b) }
        eng.prepare()
        try eng.start()
        (text, before, segment) = ("", "", "")
        engine = eng
        request = req
        task = rec.recognitionTask(with: req) { [weak self] r, e in
            DispatchQueue.main.async {
                guard let self, self.request === req else { return }
                if let r {
                    let new = r.bestTranscription.formattedString
                    // After a pause the recognizer may start over; keep what was said before.
                    if new.count < self.segment.count / 2, new.prefix(3) != self.segment.prefix(3) { self.before += self.segment + " " }
                    if !new.isEmpty { self.segment = new }
                    self.text = self.before + self.segment
                    partial(self.text)
                }
                if e != nil || r?.isFinal == true { self.complete() }
            }
        }
    }

    func stop(_ done: @escaping (String) -> Void) {
        guard let req = request else { return done("") }
        finish = done
        closeMic()
        req.endAudio()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            if let self, self.request === req { self.complete() }
        }
    }

    func cancel() { finish = nil; closeMic(); complete() }

    private func closeMic() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    private func complete() {
        guard finish != nil || engine == nil || request == nil else { return }  // keep listening until released
        closeMic()
        task?.cancel()
        task = nil
        request = nil
        let f = finish
        finish = nil
        f?(text)
    }
}
