import AppKit
import GroovePilotCore

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--ask"), i + 1 < args.count {  // terminal mode, used for testing
    let a = Assistant()
    for q in args[(i + 1)...] where q != "--yes" {
        let t = Date(), r = a.ask(q)
        var note = ""
        if r.pending != nil, args.contains("--yes") { note = "\nJA -> " + a.confirm(r.pending!).text }
        print("\(r.ok ? "OK " : "FEHLER") [\(String(format: "%.1f", -t.timeIntervalSinceNow)) s] \(q)\n    " + (r.text + note).replacingOccurrences(of: "\n", with: "\n    "))
    }
    exit(0)
}
if let i = args.firstIndex(of: "--search"), i + 1 < args.count {
    for h in Knowledge.shared.search([args[i + 1]]) { print("- \(h.title)") }
    exit(0)
}
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
}
