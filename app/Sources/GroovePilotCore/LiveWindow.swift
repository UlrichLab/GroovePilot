import AppKit
import ApplicationServices

/// What Live only offers in its window and not to control surfaces: grouping, track width, fitting the arrangement, sections of the mixer.
/// It uses macOS accessibility and recognizes things by their shortcuts and positions, whatever Live's language.
struct LiveWindow {
    let pid: pid_t, app: AXUIElement, titles: [String]

    /// `titles`: names of the visible tracks from top to bottom, as the Live side knows them.
    init(_ titles: [String]) throws {
        // a simulated set in the tests has no window, and the real Live must stay untouched
        guard ProcessInfo.processInfo.environment["GROOVEPILOT_INFO"] == nil else { throw BridgeError("simulated set") }
        guard AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) else {
            throw BridgeError(L("Dafür muss GroovePilot Lives Fenster bedienen dürfen: Systemeinstellungen, Datenschutz & Sicherheit, Bedienungshilfen, dort GroovePilot einschalten. Danach sag es noch einmal.",
                                "For this GroovePilot must be allowed to operate Live's window: System Settings, Privacy & Security, Accessibility, switch GroovePilot on there. Then say it again."))
        }
        // the Live that is connected, not any other version that may be open
        let lives = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier?.hasPrefix("com.ableton.live") == true }
        for _ in 0..<10 {  // after a change of view the list needs a moment
            for l in lives {
                let a = AXUIElementCreateApplication(l.processIdentifier)
                if LiveWindow.headers(a, titles) != nil { (pid, app, self.titles) = (l.processIdentifier, a, titles); return }
            }
            usleep(150_000)
        }
        throw BridgeError(L("Ich finde die Spuren in Lives Fenster nicht. Ist das Set zu sehen und kein Dialog offen?", "I cannot find the tracks in Live's window. Is the set visible and no dialog open?"))
    }

    // MARK: what it can do

    /// Groups the tracks with the menu command Cmd+G and names the group.
    static func group(_ wish: JSON) throws {
        let rows = wish["rows"] as? [Int] ?? [], ids = wish["ids"] as? [String] ?? []
        let w = try LiveWindow(wish["titles"] as? [String] ?? [])
        try w.select(rows)
        let before = try Bridge.send(["cmd": "state"])
        guard before["fingerprint"] as? String == wish["fingerprint"] as? String else { throw BridgeError(L("Die Spuren haben sich inzwischen geändert.", "The tracks have changed in the meantime.")) }
        // whether the item is greyed out is only brought up to date when the menu opens, so the result is checked instead
        try w.press("G", 0)

        var after: JSON = [:], made: JSON?
        func tracks(_ s: JSON) -> [JSON] { s["tracks"] as? [JSON] ?? [] }
        let names = tracks(before).filter { ids.contains($0["id"] as? String ?? "") }.compactMap { $0["name"] as? String }
        _ = wait {  // the new group is the one that holds exactly these tracks
            after = (try? Bridge.send(["cmd": "state"])) ?? [:]
            guard tracks(after).count == tracks(before).count + 1 else { return false }
            made = tracks(after).first { g in g["kind"] as? String == "group" && tracks(after).filter { $0["group"] as? String == g["id"] as? String }.compactMap { $0["name"] as? String } == names }
            return made != nil
        }
        guard let made, let id = made["id"] as? String else { throw BridgeError(L("Live hat die Gruppe nicht angelegt.", "Live did not create the group.")) }
        guard let name = wish["name"] as? String, !name.isEmpty else { return }
        let r = try Bridge.send(["cmd": "run", "actions": [["op": "rename", "tracks": [id], "name": name] as JSON], "fingerprint": after["fingerprint"] ?? ""])
        guard r["ok"] as? Bool == true else { throw BridgeError(L("Die Gruppe ist da, aber ohne Namen.", "The group is there, but without a name.")) }
    }

    /// One step of the `view` action that the Live side passed on. Returns a sentence only if there is something to add.
    static func change(_ wish: JSON) throws -> String? {
        let w = try LiveWindow(wish["titles"] as? [String] ?? [])
        let on = wish["on"] as? Bool ?? true
        switch wish["what"] as? String ?? "" {
        case "width": return try w.width(wish["rows"] as? [Int] ?? [], wish["value"] as? String ?? "narrow")
        case "fit_tracks": return try w.fitTracks(on)
        case "fit_song": try w.toggle("[W]", on); return nil
        case "fullscreen": try w.press("F", 4); return nil
        case "size":
            let v = wish["value"] as? String ?? ""
            try v == "normal" ? w.press("0", 2) : w.press(v == "larger" ? "+" : "-", 0); return nil
        case "inputs": try w.section("I", on); return nil
        case "sends": try w.section("S", on); return nil
        case "returns": try w.section("R", on); return nil
        case "mixer": try w.section("M", on); return nil
        case "overview": try w.section("O", on); return nil
        case "side":  // help and packs beside the set: the shortcut of the first, and the two entries after it
            guard let (menu, i) = w.item("7", 2) else { return nil }
            for e in elements(menu, "AXChildren").dropFirst(i).prefix(3) where !text(e, "AXMenuItemMarkChar").isEmpty { AXUIElementPerformAction(e, "AXPress" as CFString) }
            return nil
        default: throw BridgeError(L("Diese Ansicht kenne ich nicht.", "I do not know this view."))
        }
    }

    /// All tracks under each other without scrolling.
    private func fitTracks(_ on: Bool) throws -> String? {
        try toggle("[H]", false)
        if on { try toggle("[H]", true) }
        usleep(400_000)
        guard on, let list = list() else { return nil }
        func fits() -> Bool {
            let f = LiveWindow.elements(list, "AXRows").map(LiveWindow.frame)
            return f.reduce(0) { $0 + $1.height + 2 } <= LiveWindow.frame(list).height + 30
        }
        if fits() { return nil }
        // high return tracks leave no room for the others, and unfolded tracks cannot get lower than two lines
        _ = try Bridge.send(["cmd": "run", "actions": [["op": "view", "name": "collapse"] as JSON]])
        usleep(500_000)
        return fits() ? nil : L("Ganz passen die \(titles.count) Spuren trotzdem nicht auf den Bildschirm. Blende dafür noch die Detailansicht unten aus oder klapp Gruppen ein.",
                                "Even so the \(titles.count) tracks do not all fit on the screen. Hide the detail view at the bottom or fold groups.")
    }

    /// Live changes the width of all selected tracks at once when the edge of one title is dragged.
    private func width(_ rows: [Int], _ value: String) throws -> String? {
        try select(rows)
        guard let list = list(), let last = LiveWindow.elements(list, "AXRows")[safe: titles.count] else { throw BridgeError(L("Live zeigt die Spurtitel nicht.", "Live does not show the track titles.")) }
        let all = LiveWindow.elements(list, "AXRows"), left = LiveWindow.frame(list).minX, right = LiveWindow.frame(last).minX
        func pull(to want: CGFloat) throws {
            let seen = rows.map { LiveWindow.frame(all[$0]) }.filter { $0.minX >= left && $0.maxX + 1 < right }
            guard !seen.isEmpty else { throw BridgeError(L("Von diesen Spuren ist gerade keine ganz zu sehen.", "None of these tracks is fully visible right now.")) }
            // GroovePilot's own window or another one may lie over the titles
            guard let f = seen.first(where: { onTop(CGPoint(x: $0.maxX + 1, y: $0.midY)) }) else { throw BridgeError(L("Ein anderes Fenster verdeckt Lives Spurtitel. Schieb es bitte zur Seite.", "Another window covers Live's track titles. Please move it aside.")) }
            guard abs(f.width - want) > 1 else { return }
            drag(from: CGPoint(x: f.maxX + 1, y: f.midY), by: want - f.width)
        }
        AXUIElementSetAttributeValue(app, "AXFrontmost" as CFString, kCFBooleanTrue)  // Live only takes a drag while it is in front
        usleep(500_000)
        let least: CGFloat = 23  // Live's own minimum
        var want: CGFloat
        switch value {
        case "narrow": want = 48
        case "wide": want = 170
        case "normal": want = 99
        case "fit": want = max(least, min(170, ((right - left) / CGFloat(titles.count)).rounded(.down) - 3))
        default: want = max(least, min(400, CGFloat(Double(value) ?? 99)))
        }
        if want < 74 { want = want < 48 ? least : 48 }  // below 74 Live only knows these two
        // dragging adds the same amount to every track, so all go to the minimum first and end up equal
        for _ in 0..<4 where rows.contains(where: { LiveWindow.frame(all[$0]).width > least + 2 }) {
            try pull(to: -400)
        }
        try pull(to: want)
        guard rows.allSatisfy({ abs(LiveWindow.frame(all[$0]).width - want) < 4 }) else { return L("Live hat die Breite nicht überall übernommen.", "Live did not take the width everywhere.") }
        if value == "fit", CGFloat(titles.count) * (want + 3) > right - left { return L("Schmaler geht es in Live nicht, ein paar Spuren liegen noch außerhalb.", "Live cannot make them narrower, a few tracks are still outside.") }
        return nil
    }

    // MARK: how

    private func list() -> AXUIElement? { LiveWindow.headers(app, titles) }

    private func select(_ rows: [Int]) throws {
        guard let list = list(), !rows.isEmpty, rows.allSatisfy(titles.indices.contains) else { throw BridgeError(L("Live hat die Spuren nicht genannt.", "Live did not name the tracks.")) }
        let all = LiveWindow.elements(list, "AXRows")
        // menu commands reach the tracks only while their titles have the focus, not the clip slots or the browser
        AXUIElementSetAttributeValue(list, "AXFocused" as CFString, kCFBooleanTrue)
        // Live would switch off a track that is selected already, so another one (the main track) goes first
        AXUIElementSetAttributeValue(list, "AXSelectedRows" as CFString, [all[all.count - 1]] as CFArray)
        _ = LiveWindow.wait { LiveWindow.elements(list, "AXSelectedRows").count == 1 }
        AXUIElementSetAttributeValue(list, "AXSelectedRows" as CFString, rows.map { all[$0] } as CFArray)
        let want = rows.map { LiveWindow.text(all[$0], "AXTitle") }.sorted()
        guard LiveWindow.wait({ LiveWindow.elements(list, "AXSelectedRows").map { LiveWindow.text($0, "AXTitle") }.sorted() == want }) else { throw BridgeError(L("Live hat die Spuren nicht markiert.", "Live did not select the tracks.")) }
    }

    /// The menu item with this shortcut; modifiers as macOS counts them: 0 Cmd, 1 Shift Cmd, 2 Option Cmd, 4 Ctrl Cmd.
    private func item(_ key: String, _ modifiers: Int) -> (AXUIElement, Int)? {
        func search(_ e: AXUIElement) -> (AXUIElement, Int)? {
            for (i, c) in LiveWindow.elements(e, "AXChildren").enumerated() {
                if LiveWindow.text(c, "AXMenuItemCmdChar").uppercased() == key, LiveWindow.value(c, "AXMenuItemCmdModifiers") as? Int == modifiers { return (e, i) }
                if let hit = search(c) { return hit }
            }
            return nil
        }
        return LiveWindow.value(app, "AXMenuBar").flatMap { search($0 as! AXUIElement) }
    }

    private func press(_ key: String, _ modifiers: Int) throws {
        guard let (menu, i) = item(key, modifiers) else { throw BridgeError(L("Live bietet das in seinen Menüs nicht an.", "Live does not offer this in its menus.")) }
        guard AXUIElementPerformAction(LiveWindow.elements(menu, "AXChildren")[i], "AXPress" as CFString) == .success else { throw BridgeError(L("Live hat den Menübefehl nicht angenommen.", "Live did not take the menu command.")) }
    }

    /// Items with a check mark: pressed only if it is not that way already.
    private func section(_ key: String, _ on: Bool) throws {
        guard let (menu, i) = item(key, 2) else { throw BridgeError(L("Live bietet das in seinen Menüs nicht an.", "Live does not offer this in its menus.")) }
        if LiveWindow.text(LiveWindow.elements(menu, "AXChildren")[i], "AXMenuItemMarkChar").isEmpty == on { try press(key, 2) }
    }

    /// The buttons H and W at the lower right of the arrangement; Live names the key in their help text.
    private func toggle(_ key: String, _ on: Bool) throws {
        func search(_ e: AXUIElement, _ depth: Int) -> AXUIElement? {
            let role = LiveWindow.text(e, "AXRole")
            if role == "AXCheckBox", LiveWindow.text(e, "AXHelp").contains(key) { return e }
            return depth == 0 || role == "AXOutline" ? nil : LiveWindow.elements(e, "AXChildren").lazy.compactMap { search($0, depth - 1) }.first
        }
        guard let b = LiveWindow.elements(app, "AXWindows").lazy.compactMap({ search($0, 6) }).first else { throw BridgeError(L("Ich finde die Knöpfe H und W im Arrangement nicht.", "I cannot find the buttons H and W in the arrangement.")) }
        if ((LiveWindow.value(b, "AXValue") as? Int ?? 0) != 0) != on { AXUIElementPerformAction(b, "AXPress" as CFString) }
    }

    private func onTop(_ p: CGPoint) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let top = windows.first { w in
            guard w[kCGWindowAlpha as String] as? Double ?? 1 > 0, let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b) else { return false }
            return r.contains(p)
        }
        return top?[kCGWindowOwnerPID as String] as? pid_t == pid
    }

    /// Takes a third of a second; then the pointer is back where it was.
    private func drag(from a: CGPoint, by dx: CGFloat) {
        let old = CGEvent(source: nil)?.location
        func post(_ type: CGEventType, _ x: CGFloat) {
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: x, y: a.y), mouseButton: .left)?.post(tap: .cghidEventTap)
            usleep(25_000)
        }
        post(.mouseMoved, a.x); post(.leftMouseDown, a.x)
        for i in 1...8 { post(.leftMouseDragged, a.x + dx * CGFloat(i) / 8) }
        post(.leftMouseUp, a.x + dx)
        if let old { CGWarpMouseCursorPosition(old) }
        usleep(300_000)
    }

    private static func value(_ e: AXUIElement, _ key: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(e, key as CFString, &v) == .success ? v : nil
    }
    private static func elements(_ e: AXUIElement, _ key: String) -> [AXUIElement] { value(e, key) as? [AXUIElement] ?? [] }
    private static func text(_ e: AXUIElement, _ key: String) -> String { value(e, key) as? String ?? "" }
    private static func frame(_ e: AXUIElement) -> CGRect {
        var r = CGRect.zero
        if let v = value(e, "AXFrame") { AXValueGetValue(v as! AXValue, .cgRect, &r) }
        return r
    }
    private static func wait(_ test: () -> Bool) -> Bool {
        for _ in 0..<20 { if test() { return true }; usleep(150_000) }
        return false
    }

    /// Live adds the state to the name of a track: "Track 1, Armed".
    static func matches(_ title: String, _ name: String) -> Bool { title == name || title.hasPrefix(name + ", ") }

    /// The list whose rows are named like the visible tracks, one by one.
    private static func headers(_ app: AXUIElement, _ titles: [String]) -> AXUIElement? {
        func search(_ e: AXUIElement, _ depth: Int) -> AXUIElement? {
            if text(e, "AXRole") == "AXOutline" {
                let rows = elements(e, "AXRows")
                return !titles.isEmpty && rows.count > titles.count && zip(rows, titles).allSatisfy { matches(text($0, "AXTitle"), $1) } ? e : nil
            }
            return depth == 0 ? nil : elements(e, "AXChildren").lazy.compactMap { search($0, depth - 1) }.first
        }
        return elements(app, "AXWindows").lazy.compactMap { search($0, 7) }.first
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
