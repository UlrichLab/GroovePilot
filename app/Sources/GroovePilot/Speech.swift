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
    private var requests = [SFSpeechAudioBufferRecognitionRequest]()
    private var tasks = [SFSpeechRecognitionTask]()
    private var texts = [Transcript]()
    private var ended = Set<Int>()
    private var final = Set<Int>()
    private var finish: (([String], Bool) -> Void)?
    static func authorize() async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw Failure.mic }
        let s = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard s == .authorized else { throw Failure.speech }
    }

    func start(language: String, dual: Bool, hints: [String], partial: @escaping (String) -> Void) throws {
        cancel()
        let languages = dual ? [language, language.hasPrefix("de") ? "en-US" : "de-DE"] : [language]
        let recognizers = try languages.map { code -> SFSpeechRecognizer in
            guard let rec = SFSpeechRecognizer(locale: Locale(identifier:code)), rec.supportsOnDeviceRecognition,
                  rec.isAvailable else { throw Failure.unavailable }
            return rec
        }
        let vocabulary = ["GroovePilot","Ableton Live","Computer","MIDI","Audio Track","Spur","Clip","Kick","Snare","Hi-Hat","Bass","Vocals","Mute","Solo","Compressor","EQ Eight","Reverb","Delay","Send","Utility","Sidechain","Warp","Loop","PlugShelf","Velocity","Humanize","dB"]
        let inputs = recognizers.map { _ -> SFSpeechAudioBufferRecognitionRequest in
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.requiresOnDeviceRecognition = true
            req.shouldReportPartialResults = true
            req.contextualStrings = Array((vocabulary + hints).prefix(100))
            return req
        }
        let eng = AVAudioEngine(), fmt = eng.inputNode.outputFormat(forBus: 0)
        guard fmt.sampleRate > 0, fmt.channelCount > 0 else { throw Failure.unavailable }
        eng.inputNode.installTap(onBus: 0, bufferSize: 1024, format: fmt) { b, _ in
            for input in inputs { input.append(b) }
        }
        eng.prepare()
        do { try eng.start() } catch { eng.inputNode.removeTap(onBus:0); throw error }
        engine = eng
        requests = inputs
        texts = Array(repeating:Transcript(),count:inputs.count)
        for (i,rec) in recognizers.enumerated() {
            let req = inputs[i]
            tasks.append(rec.recognitionTask(with:req) { [weak self] result, error in
                DispatchQueue.main.async {
                    guard let self, self.requests.indices.contains(i), self.requests[i] === req else { return }
                    if let t = result?.bestTranscription.formattedString, !t.isEmpty {
                        self.texts[i].hear(t)
                        partial(self.texts.map(\.text).filter { !$0.isEmpty }.joined(separator:" / "))
                    }
                    if result?.isFinal == true { self.final.insert(i) }
                    if error != nil || result?.isFinal == true {
                        self.ended.insert(i)
                        if self.finish != nil && self.ended.count == inputs.count { self.complete() }
                    }
                }
            })
        }
    }

    func stop(_ done: @escaping ([String], Bool) -> Void) {
        guard let req = requests.first else { return done([],false) }
        finish = done
        closeMic()
        for input in requests { input.endAudio() }
        if ended.count == requests.count { complete(); return }
        DispatchQueue.main.asyncAfter(deadline:.now()+1.5) { [weak self] in
            if let self, self.requests.first === req { self.complete() }
        }
    }

    func cancel() { finish = nil; complete() }
    private func closeMic() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
    private func complete() {
        closeMic()
        let f = finish, values = texts.map(\.text)
        let reliable = final.count == requests.count && !values.contains("")
        finish = nil
        requests.removeAll()
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        ended.removeAll()
        final.removeAll()
        texts.removeAll()
        f?(values, reliable)
    }
}
