import Foundation
import JavaScriptCore

/// PlugShelf's chains and what it knows about frequencies. PlugShelf keeps both in the code of its page, so that code is taken from the running app
/// and used without a window: the same search, the same choice of the user's plug-ins, the same racks. Nothing is stored or changed in PlugShelf.
final class Shelf {
    struct Chain { var key: String, name: String, aim: String, use: String, plugins: String, missing: Int, instrument: Bool, returns: Bool, purpose: String = "", source: String = "" }
    static let shared = Shelf()

    private var js: JSContext?, version = "", taken = "", fault: String?
    private let lock = NSRecursiveLock()

    static func fetch(_ path: String, post: String? = nil, timeout: TimeInterval = 6) -> Data? {
        var r = URLRequest(url: URL(string: Ears.base + path)!, timeoutInterval: timeout)
        if let post {
            r.httpMethod = "POST"; r.setValue("1", forHTTPHeaderField: "X-PlugShelf"); r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = Data(post.utf8)
        }
        var out: Data?
        let done = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: r) { d, a, _ in if (a as? HTTPURLResponse)?.statusCode ?? 0 < 400 { out = d }; done.signal() }.resume()
        done.wait()
        return out
    }

    private static let closed = { BridgeError(L("Dafür brauche ich PlugShelf. Bitte öffne es und sag es noch einmal.", "For this I need PlugShelf. Please open it and say it again.")) }

    /// A page without anything to see: every element answers with another empty one.
    private static let page = """
    var window = this, self = this, globalThis = this;
    var __none = (() => { const f = function () {}; const p = new Proxy(f, {
      get: (t, k) => k === Symbol.toPrimitive ? () => '' : k === Symbol.iterator ? () => [][Symbol.iterator]() : k === 'length' ? 0 : k === 'then' ? undefined : k === 'hidden' ? true : p,
      set: () => true, has: () => true, deleteProperty: () => true, apply: () => p, construct: () => p }); return p; })();
    var document = new Proxy({}, { get: (t, k) => k === 'readyState' ? 'loading' : k === 'querySelectorAll' ? () => [] : k === 'hidden' ? true : k === 'addEventListener' ? () => {} : __none, set: () => true });
    var addEventListener = () => {}, removeEventListener = () => {}, setTimeout = () => 0, clearTimeout = () => {}, setInterval = () => 0, clearInterval = () => {}, requestAnimationFrame = () => 0, cancelAnimationFrame = () => {};
    var localStorage = { getItem: () => null, setItem: () => {}, removeItem: () => {} }, location = { hash: '', search: '', href: '', hostname: '' }, navigator = { userAgent: '', platform: '' }, innerWidth = 1000, innerHeight = 800, devicePixelRatio = 1;
    var getComputedStyle = () => __none, matchMedia = () => ({ matches: false, addEventListener() {} }), CSS = { escape: x => x }, performance = { now: () => Date.now() }, console = { log() {}, warn() {}, error() {} };
    var ResizeObserver = class { observe() {} disconnect() {} }, MutationObserver = ResizeObserver, IntersectionObserver = ResizeObserver, Worker = class { postMessage() {} }, Audio = class {}, Image = class {}, Event = class {}, CustomEvent = class {}, HTMLElement = class {}, Path2D = class {};
    var fetch = async (p, o = {}) => { const t = __http(p, o.method === 'POST' ? String(o.body || '{}') : null); if (t === null || t === undefined) throw new Error('PlugShelf is not responding'); return { ok: true, json: async () => JSON.parse(t), text: async () => t }; };
    """

    /// What GroovePilot asks of that code.
    private static let ours = """
    S.view = 'groovepilot';
    var __gp = {
      take(st, stock) {
        S.lib = st.library; S.user = st.user; S.info = st.info; S.pics = { thumbs: {}, failed: {} }; S.stock = stock || [];
        for (const k of ['favs', 'hidden', 'collections', 'racks']) if (!Array.isArray(S.user[k])) S.user[k] = [];
        for (const k of ['usage', 'lastUsed', 'notes', 'overrides', 'settings']) if (!S.user[k] || typeof S.user[k] !== 'object') S.user[k] = {};
        rebuild(); syncMyChains();
      },
      row(r) {
        const all = [r.t.rubric, ...(r.t.also || [])].filter(x => x !== 'all').map(rubricName);
        return { purpose: chainUse(r.t), source: r.src, key: r.key, name: r.t.name, aim: chainAim(r.t), use: [...new Set([useName(chainUse(r.t)), ...all])].join(', '), plugins: r.ch.slots.map(slotPlugin).join(' > '),
          missing: r.state.filter(x => x === 'none').length, instrument: r.ch.slots.some(s => s.role === 'inst'), returns: r.t.rubric === 'returns' };
      },
      norm: x => String(x).toLowerCase().normalize('NFKD').replace(/[^a-z0-9]/g, ''),
      find(q, max) {
        const n = this.norm(q), rows = chainIndex(), same = rows.filter(r => r.key === q || this.norm(r.t.name) === n), l = [...same, ...findChains(q, max).filter(x => x.why.some(w => !/^\\d+$/.test(w))).map(x => x.r).filter(r => !same.includes(r))];
        return JSON.stringify(l.slice(0, max).map(r => this.row(r)));
      },
      catalog() { return JSON.stringify(chainIndex().map(r => this.row(r))); },
      exact(q) { const n = this.norm(q); return chainIndex().some(r => r.key === q || this.norm(r.t.name) === n); },
      // what is known about the instruments named in a text, and where a sound gets its character
      inst: [['mvox', /(?<!fe)male|männlich|(?<!back|backing )vocal|voice|vox|gesang|stimme|rap/i], ['fvox', /female|weiblich|sängerin/i], ['bvox', /backing|chor\\b|choir|adlib|harmon/i], ['808', /808(?!.*(?:ride|hats?|snare|clap|crash|tom|rim))|\\bsub\\b/i], ['kick', /kick|bass ?drum/i], ['snare', /snare/i], ['clap', /clap/i],
        ['toms', /\\btoms?\\b/i], ['hats', /hi-?hat|\\bhats?\\b/i], ['cym', /cymbal|becken|crash|ride|\\bride\\b|overhead/i], ['perc', /perc|perkuss|shaker|conga|bongo/i], ['synb', /synth ?bass|bass ?synth|acid|reese/i], ['bassg', /bass(?! ?drum)/i],
        ['agtr', /a[ck]oustic g|akustik ?-?g|westerngit/i], ['egtr', /guitar|gitarre|\\bgit\\b|\\bgtr/i], ['piano', /piano|klavier|rhodes|\\bkeys\\b/i], ['organ', /organ|orgel/i], ['lead', /\\blead\\b(?! ?(vo|ge))|pluck|\\barp|synth/i], ['pads', /\\bpads?\\b|fläche|chord|akkord|stab/i],
        ['space', /ambien|atmo/i], ['vln', /violin|geige|strings|streicher/i], ['vla', /viola|cello/i], ['dbass', /kontrabass|double bass/i], ['wood', /flute|flöte|klarinette|clarinet|oboe|sax/i], ['brass', /brass|bläser|trumpet|trompete|horn|posaune/i], ['timp', /timpani|pauke/i], ['harp', /\\bharp|harfe/i]],
      insts(t) { return this.inst.filter(([, re]) => re.test(t)).map(x => x[0]); },
      sound(t) {
        const kind = { low: 'body', bad: 'trouble', cut: 'cuts through', air: 'air' };
        return 'Ranges in Hz, from published mixing guides: ' + AN_ZONES.map(z => `${z.name} ${z.lo}-${z.hi} (too much: ${z.much}; too little: ${z.little}; ${z.tip})`).join('\\n') + '\\n'
          + this.insts(t).slice(0, 4).map(id => { const i = anInst(id); return `${i.name}: ` + i.keys.map(k => `${k[0]}-${k[1]} ${kind[k[2]] || k[2]}: ${k[3]}`).join('; '); }).join('\\n');
      },
      // the findings of PlugShelf's Song Analysis for a measurement; what: 'mix' or an instrument
      judge(d, what, structured) {
        const known = what === 'mix' || anInst(what);
        if (!known) return '';
        const st = settings().songStyle; SONG.genre = AN_GENRES.some(g => g[0] === st) ? st : 'all'; SONG.ref = null; SONG.what = what;
        SONG.d = { ...d, run: Date.now(), what, who: 'own', label: '', kind: 'live', done: true };
        const l = SONG.found = songFindings(SONG.d), used = new Set();
        if (structured) return JSON.stringify(l.slice(0,6).map(f => ({
          kind:f.kind, title:f.title, zone:f.zone?.id || '', up:!!f.up, hz:f.hz || 0, db:f.v || 0,
          reference:f.hz ? songTarget(what)(f.hz) : 0,
          related:chainIndex().filter(r=>f.words && f.words.test([r.t.name,r.t.desc,...r.t.slots.map(s=>s.label)].join(' '))).map(r=>r.key),
          keys:songChains(f,what,used).map(r=>r.key)
        })));
        if (!l.length) return 'PlugShelf finds nothing that stands out.';
        return l.slice(0, 6).map(f => { const c = songChains(f, what, used).map(r => r.t.name), p = songPlugins(f).slice(0, 3).map(x => x.name);
          return `- ${f.title}. ${f.why} What helps: ${f.move}${f.tip ? ' ' + f.tip : ''}${f.parts?.length ? ' Usual causes: ' + f.parts.map(i => i.name).join(', ') + '.' : ''}${p.length ? ' Plug-ins the user has: ' + p.join(', ') + '.' : ''}${c.length ? ' Fitting chains: ' + c.join(', ') + '.' : ''}`; }).join('\\n');
      },
      done: null,
      async build(key) {
        const r = chainIndex().find(x => x.key === key);
        if (!r) return { ok: false, gone: true };
        const ch = JSON.parse(JSON.stringify(r.ch));
        await fixedPresets({ ...r, ch });
        await planFor(ch);
        const order = rackOrder(ch, r.t.name, false);      // only written; GroovePilot loads it on the track that was meant
        if (!order) return { ok: false, none: true };
        const a = await api.post('/api/rack/build', order);
        return a.ok ? { ok: true, plugins: ch.slots.map(slotPlugin).join(' > ') } : { ok: false, msg: a.msg };
      },
      start(key) { this.done = null; this.build(key).then(x => { this.done = JSON.stringify(x); }, e => { this.done = JSON.stringify({ ok: false, msg: String(e && e.message || e) }); }); },
    };
    """

    private func ready() throws -> JSContext {
        guard let raw = Shelf.fetch("/api/state", timeout: 15), let st = try? JSONSerialization.jsonObject(with: raw) as? JSON, let v = (st["info"] as? JSON)?["version"] as? String else { js = nil; throw Shelf.closed() }
        if js == nil || v != version {
            js = nil; taken = ""
            guard let index = Shelf.fetch("/").flatMap({ String(data: $0, encoding: .utf8) }), let c = JSContext() else { throw Shelf.closed() }
            fault = nil
            c.exceptionHandler = { [weak self] _, e in if self?.fault == nil { self?.fault = e?.toString() } }
            let http: @convention(block) (String, JSValue) -> String? = { path, body in
                // reading is fine; of everything else only what builds a rack is let through, so PlugShelf's own settings stay as they are
                if body.isNull || body.isUndefined { return Shelf.fetch(path, timeout: 30).flatMap { String(data: $0, encoding: .utf8) } }
                guard ["/api/rack/plan", "/api/rack/build"].contains(path) else { return "{\"ok\":true}" }
                return Shelf.fetch(path, post: body.toString(), timeout: 300).flatMap { String(data: $0, encoding: .utf8) }
            }
            c.setObject(http, forKeyedSubscript: "__http" as NSString)
            c.evaluateScript(Shelf.page)
            let files = index.components(separatedBy: "<script src=\"").dropFirst().compactMap { $0.components(separatedBy: "\"").first }
            for f in files {
                guard let s = Shelf.fetch("/" + f).flatMap({ String(data: $0, encoding: .utf8) }) else { throw Shelf.closed() }
                c.evaluateScript(s, withSourceURL: URL(string: f))
                if let fault { throw wrong("\(f): \(fault)") }
            }
            c.evaluateScript(Shelf.ours)
            if let fault { throw wrong(fault) }
            js = c; version = v
        }
        let c = js!, lib = st["library"] as? JSON ?? [:]
        let sum = ["\(lib["scannedAt"] ?? "")", "\((lib["plugins"] as? [Any])?.count ?? 0)", String(data: (try? JSONSerialization.data(withJSONObject: st["user"] ?? [:], options: [.sortedKeys])) ?? Data(), encoding: .utf8) ?? ""].joined()
        if sum == taken { return c }      // library, favourites and settings are as they were
        let stock = Shelf.fetch("/api/stock").flatMap { try? JSONSerialization.jsonObject(with: $0) as? JSON }?["devices"] ?? []
        _ = try call(c, "take", [st, stock])
        taken = sum
        return c
    }
    private func wrong(_ s: String) -> BridgeError {
        js = nil
        return BridgeError(L("Diese Version von PlugShelf verstehe ich nicht ganz (\(s.prefix(120))).", "I don't fully understand this version of PlugShelf (\(s.prefix(120)))."))
    }
    private func call(_ c: JSContext, _ f: String, _ args: [Any]) throws -> JSValue {
        fault = nil
        let r = c.objectForKeyedSubscript("__gp").invokeMethod(f, withArguments: args)
        if let fault { throw wrong(fault) }
        return r!
    }

    /// The best chains for a description or a name, best first.
    func find(_ q: String, max: Int = 8) throws -> [Chain] {
        lock.lock(); defer { lock.unlock() }
        let t = try call(try ready(), "find", [q, max]).toString() ?? "[]"
        return decodeRows(t)
    }

    func catalog() throws -> [Chain] {
        lock.lock(); defer { lock.unlock() }
        return decodeRows(try call(try ready(), "catalog", []).toString() ?? "[]")
    }

    func findings(_ result: JSON, name: String?) throws -> [JSON] {
        lock.lock(); defer { lock.unlock() }
        let c = try ready()
        var what = "mix"
        if let name {
            guard let inst = try call(c,"insts",[name]).toArray()?.first as? String else { return [] }
            what = inst
        }
        let s = try call(c,"judge",[result,what,true]).toString() ?? "[]"
        return try JSONSerialization.jsonObject(with: Data(s.utf8)) as? [JSON] ?? []
    }

    private func decodeRows(_ t: String) -> [Chain] {
        return ((try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? [JSON] ?? []).map {
            Chain(key: $0["key"] as? String ?? "", name: $0["name"] as? String ?? "", aim: $0["aim"] as? String ?? "", use: $0["use"] as? String ?? "", plugins: $0["plugins"] as? String ?? "",
                  missing: $0["missing"] as? Int ?? 0, instrument: $0["instrument"] as? Bool ?? false, returns: $0["returns"] as? Bool ?? false, purpose: $0["purpose"] as? String ?? "", source: $0["source"] as? String ?? "")
        }
    }

    /// Where instruments named in `text` have their body and their trouble. Nothing when PlugShelf is closed.
    func sound(_ text: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return try? call(try ready(), "sound", [text]).toString()
    }
    /// The instrument PlugShelf knows by this track name.
    func instrument(_ name: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return (try? call(try ready(), "insts", [name]))?.toArray()?.first as? String
    }
    /// What PlugShelf's Song Analysis would say about a measurement. `name`: of the track, nothing for the whole mix.
    func judge(_ result: JSON, name: String?) -> String? {
        lock.lock(); defer { lock.unlock() }
        guard let c = try? ready() else { return nil }
        var what = "mix"
        if let name { guard let i = (try? call(c, "insts", [name]))?.toArray()?.first as? String else { return nil }; what = i }
        return (try? call(c, "judge", [result, what]))?.toString()
    }

    /// Lets PlugShelf write the chain as an Ableton rack. Returns its place below the User Library, and what is in it.
    func build(_ key: String) throws -> JSON {
        lock.lock(); defer { lock.unlock() }
        let c = try ready()
        _ = try call(c, "start", [key])
        guard let t = c.evaluateScript("__gp.done")?.toString(), let a = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? JSON else { throw Shelf.closed() }
        guard a["ok"] as? Bool == true else {
            if a["none"] != nil { throw BridgeError(L("Von dieser Chain lässt sich hier kein Plug-in öffnen.", "None of this chain's plug-ins can be opened here.")) }
            if a["gone"] != nil { throw BridgeError(L("Diese Chain gibt es in PlugShelf nicht mehr.", "This chain is no longer in PlugShelf.")) }
            throw BridgeError(L("PlugShelf meldet: ", "PlugShelf says: ") + (a["msg"] as? String ?? "?"))
        }
        for _ in 0..<600 {
            guard let d = Shelf.fetch("/api/rack/build"), let p = try? JSONSerialization.jsonObject(with: d) as? JSON else { throw Shelf.closed() }
            if p["running"] as? Bool == true { Thread.sleep(forTimeInterval: 0.3); continue }
            guard let r = p["result"] as? JSON, r["ok"] as? Bool == true, let path = r["path"] as? String, let cut = path.range(of: "/Presets/") else {
                throw BridgeError(L("PlugShelf meldet: ", "PlugShelf says: ") + ((p["result"] as? JSON)?["msg"] as? String ?? "?"))
            }
            return ["path": "Presets/" + path[cut.upperBound...], "instrument": r["instrument"] as? Bool ?? false, "core": r["core"] as? String ?? "", "skipped": r["skipped"] as? [String] ?? [],
                    "macros": r["macros"] as? [String] ?? [], "plugins": a["plugins"] as? String ?? ""]
        }
        throw BridgeError(L("PlugShelf ist mit dem Rack nicht fertig geworden.", "PlugShelf did not finish the rack."))
    }
}
