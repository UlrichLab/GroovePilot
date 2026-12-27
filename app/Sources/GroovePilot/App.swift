import AVFoundation
import ApplicationServices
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
    @Published var choices = [String]()
    private var recognitionState: JSON = [:]
    @AppStorage("dualSpeech") var dualSpeech = false
    @Published var listening = false
    @Published var busy = ""
    @Published var connected = false
    @Published var visual = AXIsProcessTrusted()
    @Published var pending: JSON?
    @AppStorage("language") var language = Language.system { didSet { Language.current = language; onLanguage() } }
    var onLanguage: () -> Void = {}
    @AppStorage("speak") var speak = false
    @AppStorage("provider") var provider = Provider.current { didSet { if provider == "Ollama" { checkLocal() } } }
    let providers = Provider.choices
    @AppStorage("checkUpdates") var checkUpdates = true
    @Published var update: Release?
    @Published var updateNews = ""
    private var later = ""
    private var lastCheck = Date.distantPast

    /// Asks GitHub for a newer version. By itself only once in six hours and silently, by the menu at once and with an answer.
    func lookForUpdate(asked: Bool) {
        guard asked || checkUpdates && update == nil && Date().timeIntervalSince(lastCheck) > 6 * 3600 else { return }
        lastCheck = Date()
        DispatchQueue.global(qos: .utility).async {
            let r = Result { try Updater.check() }, news = (try? r.get()).flatMap { $0 }.map { News.text(Updater.preview($0)) } ?? ""
            DispatchQueue.main.async {
                switch r {
                case .success(let found?): if asked || found.version != self.later { self.updateNews = news; self.update = found }
                case .success(nil): if asked { self.lines.append(Line(kind: .reply, text: L("Du hast die neueste Version, \(Updater.version).", "You have the newest version, \(Updater.version)."))) }
                case .failure(let e): if asked { self.lines.append(Line(kind: .error, text: e.localizedDescription)) }
                }
            }
        }
    }
    func postponeUpdate() { later = update?.version ?? ""; update = nil }
    func installUpdate() {
        guard let r = update, busy.isEmpty, !listening else { return }
        update = nil
        busy = L("Update wird vorbereitet …", "Preparing the update …")
        work.async {
            let done = Result { try Updater.install(r) { s in DispatchQueue.main.async { self.busy = s } } }
            DispatchQueue.main.async {
                self.busy = ""
                do {
                    UserDefaults.standard.set(try done.get(), forKey: "updateReachedLive")
                    try Updater.reopen()
                    NSApp.terminate(nil)
                } catch { self.lines.append(Line(kind: .error, text: error.localizedDescription)); self.update = r }
            }
        }
    }
    func showNews(all: Bool) {
        let list = all ? Updater.bundled : Updater.afterUpdate(), d = UserDefaults.standard
        guard !list.isEmpty else { return }
        var text = News.text(list)
        if !all, let live = d.object(forKey: "updateReachedLive") as? Bool {
            d.removeObject(forKey: "updateReachedLive")
            text = L("Update auf \(Updater.version) ist eingebaut.", "Update to \(Updater.version) is installed.") + "\n\n" + text
            if !live { text += "\n\n" + L("Läuft Live gerade, starte es einmal neu, damit es die neuen Dateien benutzt.", "If Live is running, restart it once so that it uses the new files.") }
            text += "\n\n" + L("macOS kann nach einem Update noch einmal nach Mikrofon, Spracherkennung und Fenstersteuerung fragen.", "After an update macOS may ask again for microphone, speech recognition and window control.")
        }
        lines.append(Line(kind: .reply, text: text))
    }

    func resetContext() {
        guard busy.isEmpty else { return }
        pending = nil
        choices = []
        lines.removeAll()
        let a = assistant
        work.async { a.resetContext() }
    }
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
        if provider != Provider.current { provider = Provider.current }  // a choice saved by an older version
        showNews(all: false)
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh(); self?.lookForUpdate(asked: false) } }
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
        visual = AXIsProcessTrusted()
        let a = assistant
        work.async {
            let s = try? a.state()
            DispatchQueue.main.async {
                self.connected = s != nil
                self.recognitionState = s ?? [:]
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
        choices = []
        wanted = true
        voice.stopSpeaking(at: .immediate)
        Task {
            do {
                try await Listener.authorize()
                guard wanted else { return }
                try listener.start(language: language, dual: dualSpeech, hints: hints) { [weak self] t in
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
        busy = L("Sprache erkennen …", "Transcribing …")
        listener.stop { [weak self] texts, reliable in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.busy = ""
                self.heard = ""
                let options = Dictation.choices(texts, state:self.recognitionState)
                if options.isEmpty {
                    self.lines.append(Line(kind:.error,text:L("Keine Sprache erkannt. Versuche es mit einer Sprache.", "No speech detected. Try one language.")))
                } else if options.count == 1 && reliable { self.submit(options[0]) }
                else { self.choices = options }
            }
        }
    }

    func cancel() {
        wanted = false
        listening = false
        heard = ""
        if busy == L("Sprache erkennen …", "Transcribing …") { busy = "" }
        choices = []
        listener.cancel()
    }

    func submit(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, busy.isEmpty else { return }
        choices = []
        lines.append(Line(kind: .user, text: text))
        if pending != nil {
            let word = text.lowercased().replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .punctuationCharacters)
            if ["ja", "yes", "ja bitte", "ja mach", "ja mach das", "ja gerne", "yes please", "yeah", "yep", "sure", "do it", "go ahead", "delete", "mach das", "mach", "okay", "ok", "gerne", "bestätigen", "löschen", "überschreiben", "ja überschreiben", "überschreib ihn", "überschreib es", "overwrite", "yes overwrite"].contains(word) { return decide(true) }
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
                    Toggle(L("Mikrofon DE + EN (Beta)", "Microphone DE + EN (beta)"), isOn:$m.dualSpeech)
                        .disabled(m.listening || !m.busy.isEmpty)
                    Button(L("Befehlsliste · 0 Tokens", "Command list · 0 Tokens")) {
                        if let url = Bundle.main.url(forResource: "Befehle", withExtension: "txt") { NSWorkspace.shared.open(url) }
                    }
                    Button(m.visual ? L("Fenstersteuerung erlaubt", "Window control allowed") :
                           L("Fenstersteuerung erlauben …", "Allow window control …")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    Button(L("Neuer Kontext", "New context")) { m.resetContext() }
                        .disabled(!m.busy.isEmpty || m.listening)
                    Divider()
                    Button(L("Nach Updates suchen", "Check for updates")) { m.lookForUpdate(asked: true) }
                    Toggle(L("Automatisch nach Updates suchen", "Check for updates automatically"), isOn: m.$checkUpdates)
                    Button(L("Was ist neu?", "What is new?")) { m.showNews(all: true) }
                    Divider()
                    Toggle(L("Antworten vorlesen", "Read answers aloud"), isOn: m.$speak)
                } label: { Image(systemName: "gearshape") }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel(L("Einstellungen", "Settings"))
            }.padding(12)
            if let u = m.update {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("GroovePilot \(u.version) ist da. Jetzt installieren?", "GroovePilot \(u.version) is out. Install it now?")).bold()
                    if !m.updateNews.isEmpty { ScrollView { Text(m.updateNews).font(.caption).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 130) }
                    Text(L("Die App startet danach neu. Dein Set bleibt, wie es ist.", "The app restarts afterwards. Your set stays as it is.")).font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button(L("Installieren", "Install")) { m.installUpdate() }.disabled(!m.busy.isEmpty || m.listening || m.pending != nil)
                        Button(L("Später", "Later")) { m.postponeUpdate() }
                    }
                }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 8)).padding(.horizontal, 12).padding(.bottom, 10)
            }
            Divider()
            HStack {
                Picker(L("Anbieter","Provider"), selection: $m.provider) {
                    ForEach(m.providers, id: \.id) { Text($0.name).tag($0.id) }
                }.labelsHidden().pickerStyle(.segmented).disabled(!m.busy.isEmpty || m.listening || m.pending != nil)
            }.padding(.horizontal, 12).padding(.top, 8)
            Text(m.provider == "Off" ? L("KI aus · Befehlsliste im Zahnrad", "AI off · Command list in Settings") :
                 m.provider == "Ollama" ? L("Lokal · kein Cloud-Fallback", "Local · no cloud fallback") :
                 L("Online inkl. Set-Kontext und Verlauf", "Online incl. set context and history"))
                .font(.caption).foregroundStyle(.secondary)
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
                if !m.choices.isEmpty {
                    Text(L("Welche Fassung ausführen?", "Which transcript should run?")).font(.caption)
                    ForEach(m.choices, id: \.self) { t in Button(t) { m.submit(t) } }
                    Button(L("Verwerfen", "Discard")) { m.choices = [] }
                }
                if m.listening { Text(m.heard.isEmpty ? L("Ich höre …", "Listening …") : m.heard).foregroundStyle(accent).lineLimit(3) }
                HStack(spacing: 8) {
                    Button { m.toggle() } label: {
                        Image(systemName: m.listening ? "stop.fill" : "mic.fill").frame(width: 34, height: 34)
                            .background(m.listening ? Color.red : accent, in: Circle()).foregroundStyle(.white)
                    }.buttonStyle(.plain).accessibilityLabel(m.listening ? L("Aufnahme beenden", "Stop listening") : L("Sprechen", "Speak"))
                    TextField(L("Clip 2 Halbtöne hoch …", "Bass 2 dB quieter …"), text: $m.draft).textFieldStyle(.roundedBorder).focused($typing)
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
