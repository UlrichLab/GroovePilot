import AVFoundation
import GroovePilotCore
import SwiftUI

let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "GroovePilot"

struct Line: Identifiable {
    enum Kind { case user, reply, error }
    let id = UUID()
    let kind: Kind
    let text: String
}

@MainActor final class Model: ObservableObject {
    @Published var lines: [Line] = []
    @Published var draft = ""
    @Published var heard = ""
    @Published var listening = false
    @Published var busy = ""
    @Published var connected = false
    @Published var pending: JSON?
    @AppStorage("language") var language = Language.system { didSet { Language.current = language; onLanguage() } }
    var onLanguage: () -> Void = {}
    @AppStorage("speak") var speak = false
    @AppStorage("localAI") var localAI = false { didSet { if localAI { checkLocal() } } }
    @AppStorage("hotkey") var hotkey = 0 { didSet { registerHotKey() } }

    private let assistant = Assistant()
    private let work = DispatchQueue(label: "groovepilot.work")
    private let listener = Listener()
    private let voice = AVSpeechSynthesizer()
    private var hints: [String] = []
    private var pressed = Date.distantPast
    private var wanted = false
    private var key: HotKey?

    func start() {
        key = HotKey(down: { [weak self] in MainActor.assumeIsolated { self?.keyDown() } }, up: { [weak self] in MainActor.assumeIsolated { self?.keyUp() } })
        registerHotKey()
        refresh()
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
    }

    private func registerHotKey() {
        if key?.register(hotkey) == false {
            lines.append(Line(kind: .error, text: L("Das Tastenkürzel \(HotKey.choices[hotkey].name) ist schon belegt. Wähle oben rechts ein anderes.", "The shortcut \(HotKey.choices[hotkey].name) is already taken. Choose another one at the top right.")))
        }
    }

    private func checkLocal() {
        work.async {
            let r = Result { try LocalAI.usable() }
            DispatchQueue.main.async {
                switch r {
                case .success(let m):
                    self.lines.append(Line(kind: .reply, text: L("Freie Sätze gehen jetzt an \(m.name) auf diesem Mac.", "Free sentences now go to \(m.name) on this Mac.")
                        + (m.tight ? L(" Das Modell ist groß für den Arbeitsspeicher: Neben Live kann es langsam werden.", " The model is large for this memory: beside Live it may get slow.") : "")))
                case .failure(let e): self.lines.append(Line(kind: .error, text: e.localizedDescription))
                }
            }
        }
    }

    private func refresh() {
        guard busy.isEmpty else { return }
        let a = assistant
        work.async {
            let s = try? a.state()
            DispatchQueue.main.async {
                self.connected = s != nil
                let t = s?["tracks"] as? [JSON] ?? []
                self.hints = Array(Set(t.compactMap { $0["name"] as? String } + t.flatMap { $0["devices"] as? [String] ?? [] }))
            }
        }
    }

    // Hold to talk; a short tap keeps listening until the next tap.
    private func keyDown() {
        if listening { finish() } else { pressed = Date(); listen() }
    }
    private func keyUp() {
        if wanted, Date().timeIntervalSince(pressed) > 0.4 { finish() }
    }
    func toggle() { listening ? finish() : { pressed = Date(); listen() }() }

    private func listen() {
        guard busy.isEmpty, !wanted else { return }
        wanted = true
        voice.stopSpeaking(at: .immediate)
        Task {
            do {
                try await Listener.authorize()
                guard wanted else { return }
                try listener.start(language: language, hints: hints + ["Mute", "Solo", "Compressor", "EQ Eight", "Reverb", "Delay", "Send", "dB"]) { [weak self] t in
                    MainActor.assumeIsolated { self?.heard = t }
                }
                heard = ""
                listening = true
            } catch {
                wanted = false
                lines.append(Line(kind: .error, text: error.localizedDescription))
            }
        }
    }

    private func finish() {
        wanted = false
        guard listening else { return }
        listening = false
        listener.stop { [weak self] t in
            MainActor.assumeIsolated {
                self?.heard = ""
                self?.submit(t)
            }
        }
    }

    func cancel() {
        wanted = false
        listening = false
        heard = ""
        listener.cancel()
    }

    func submit(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, busy.isEmpty else { return }
        lines.append(Line(kind: .user, text: text))
        if pending != nil {
            let word = text.lowercased().replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .punctuationCharacters)
            if ["ja", "yes", "ja bitte", "ja mach", "ja mach das", "ja gerne", "yes please", "yeah", "yep", "sure", "do it", "go ahead", "delete", "mach das", "mach", "okay", "ok", "gerne", "bestätigen", "löschen"].contains(word) { return decide(true) }
            pending = nil
            if ["nein", "no", "no thanks", "nope", "cancel", "don't", "abbrechen", "nicht", "nein danke", "lass", "lass das"].contains(word) { return show(Answer(text: L("Okay, ich habe nichts geändert.", "Okay, I changed nothing."), ok: true)) }
        }
        busy = L("Moment …", "One moment …")
        let a = assistant
        work.async {
            let r = a.ask(text) { s in DispatchQueue.main.async { self.busy = s } }
            DispatchQueue.main.async { self.show(r) }
        }
    }

    func decide(_ yes: Bool) {
        guard let p = pending else { return }
        pending = nil
        guard yes else { return show(Answer(text: L("Okay, ich habe nichts geändert.", "Okay, I changed nothing."), ok: true)) }
        busy = L("Moment …", "One moment …")
        let a = assistant
        work.async {
            let r = a.confirm(p)
            DispatchQueue.main.async { self.show(r) }
        }
    }

    private func show(_ r: Answer) {
        busy = ""
        pending = r.pending
        lines.append(Line(kind: r.ok ? .reply : .error, text: r.text))
        if speak {
            let u = AVSpeechUtterance(string: r.text)
            u.voice = AVSpeechSynthesisVoice(language: language)
            voice.speak(u)
        }
    }
}

struct ContentView: View {
    @ObservedObject var m: Model
    @FocusState private var typing: Bool
    private let accent = Color(red: 1, green: 0.55, blue: 0.2)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(m.connected ? .green : .red).frame(width: 8, height: 8)
                Text(m.connected ? L("Ableton verbunden", "Ableton connected") : L("Ableton nicht verbunden", "Ableton not connected")).font(.callout)
                Spacer()
                Picker(L("Sprache", "Language"), selection: Binding(get: { m.language }, set: { m.language = $0 })) { Text("DE").tag("de-DE"); Text("EN").tag("en-US") }
                    .pickerStyle(.segmented).labelsHidden().fixedSize().disabled(m.listening || !m.busy.isEmpty)
                    .help(L("Sprache für Spracheingabe, Antworten und Fenster", "Language for speech, answers and window"))
                Menu {
                    Picker(L("Tastenkürzel", "Shortcut"), selection: Binding(get: { m.hotkey }, set: { m.hotkey = $0 })) {
                        ForEach(HotKey.choices.indices, id: \.self) { Text(HotKey.choices[$0].name).tag($0) }
                    }
                    Picker(L("KI für freie Sätze", "AI for free sentences"), selection: Binding(get: { m.localAI }, set: { m.localAI = $0 })) {
                        Text(L("Online (versteht am meisten)", "Online (understands the most)")).tag(false)
                        Text(L("Lokal auf diesem Mac (Ollama)", "Local on this Mac (Ollama)")).tag(true)
                    }
                    Toggle(L("Antworten vorlesen", "Read answers aloud"), isOn: m.$speak)
                } label: { Image(systemName: "gearshape") }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel(L("Einstellungen", "Settings"))
            }.padding(12)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if !m.connected { setup }
                        if m.lines.isEmpty { examples }
                        ForEach(m.lines) { bubble($0) }
                        if m.pending != nil {
                            HStack {
                                Button(L("Ja", "Yes")) { m.decide(true) }
                                Button(L("Nein", "No")) { m.decide(false) }
                            }
                        }
                        if !m.busy.isEmpty { HStack { ProgressView().controlSize(.small); Text(m.busy).foregroundStyle(.secondary) } }
                        Color.clear.frame(height: 1).id("end")
                    }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: m.lines.count) { proxy.scrollTo("end") }
                .onChange(of: m.busy) { proxy.scrollTo("end") }
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                if m.listening { Text(m.heard.isEmpty ? L("Ich höre …", "Listening …") : m.heard).foregroundStyle(accent).lineLimit(3) }
                HStack(spacing: 8) {
                    Button { m.toggle() } label: {
                        Image(systemName: m.listening ? "stop.fill" : "mic.fill").frame(width: 34, height: 34)
                            .background(m.listening ? Color.red : accent, in: Circle()).foregroundStyle(.white)
                    }.buttonStyle(.plain).accessibilityLabel(m.listening ? L("Aufnahme beenden", "Stop listening") : L("Sprechen", "Speak"))
                    TextField(L("Bass 2 dB leiser …", "Bass 2 dB quieter …"), text: $m.draft).textFieldStyle(.roundedBorder).focused($typing)
                        .onSubmit { let t = m.draft; if m.busy.isEmpty { m.draft = ""; m.submit(t) } }
                        .onExitCommand { m.cancel() }
                }
                Text(L("\(HotKey.choices[m.hotkey].name) halten und sprechen, auch wenn Ableton vorne ist", "Hold \(HotKey.choices[m.hotkey].name) and speak, even while Ableton is in front")).font(.caption).foregroundStyle(.secondary)
            }.padding(12)
        }.frame(minWidth: 340, minHeight: 420)
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("So verbindest du Ableton", "How to connect Ableton")).bold()
            Text(L("1. Ableton neu starten, falls es seit der Installation offen war.\n2. Einstellungen > Link, Tempo & MIDI öffnen.\n3. In einer freien Zeile „GroovePilot“ als Bedienoberfläche wählen, Eingang und Ausgang auf „Keine“.",
                   "1. Restart Ableton if it was open since the installation.\n2. Open Settings > Link, Tempo & MIDI.\n3. In a free row choose “GroovePilot” as control surface, input and output “None”."))
        }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("Zum Beispiel", "For example")).foregroundStyle(.secondary)
            ForEach(Language.english ? ["Mute the drums", "Turn the bass down 2 dB", "Put a compressor on the vocals, ratio 4 to 1", "Create four audio tracks for backings, purple", "Copy the clip to bar 33", "Set a marker called Chorus at bar 33", "How does sidechain work on the Compressor?", "The vocals sound dull, what do you recommend?"]
                : ["Mach die Drums stumm", "Bass 2 dB leiser", "Setz einen Compressor auf die Vocals, Ratio 4 zu 1", "Leg vier Audiospuren für Backings an, lila", "Kopier den Clip auf Takt 33", "Setz einen Marker Refrain bei Takt 33", "Wie funktioniert Sidechain beim Compressor?", "Die Vocals klingen dumpf, was empfiehlst du?"], id: \.self) { Text(L("„\($0)“", "“\($0)”")) }
        }
    }

    private func bubble(_ l: Line) -> some View {
        Text(l.text).textSelection(.enabled).padding(.horizontal, 10).padding(.vertical, 7)
            .background(l.kind == .user ? accent.opacity(0.25) : l.kind == .error ? Color.red.opacity(0.18) : Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            .frame(maxWidth: .infinity, alignment: l.kind == .user ? .trailing : .leading)
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    var window: NSWindow!

    private func buildMenu() {
        let menu = NSMenu(), appItem = NSMenuItem(), editItem = NSMenuItem(), appMenu = NSMenu(), edit = NSMenu(title: L("Bearbeiten", "Edit"))
        appMenu.addItem(withTitle: L("\(appName) beenden", "Quit \(appName)"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        edit.addItem(withTitle: L("Ausschneiden", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Kopieren", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Einsetzen", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("Alles auswählen", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        appItem.submenu = appMenu
        editItem.submenu = edit
        menu.addItem(appItem)
        menu.addItem(editItem)
        NSApp.mainMenu = menu
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenu()
        model.onLanguage = { [weak self] in self?.buildMenu() }

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 560), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = appName
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView(m: model))
        window.center()
        window.setFrameAutosaveName("main")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        model.start()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}
