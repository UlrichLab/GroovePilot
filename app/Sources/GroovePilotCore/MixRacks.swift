import Foundation

/// A measured rack always belongs to a concrete Live track. Never fall back to the selection.
enum MixRacks {
    static func command(_ text:String) -> String? {
        let q = text.lowercased().trimmingCharacters(in:.whitespacesAndNewlines).trimmingCharacters(in:CharacterSet(charactersIn:".!?"))
        if ["mixracks","mix racks","zeige mixracks","show mix racks"].contains(q) { return "" }
        for prefix in ["lade mixrack","lade mixracks","lade alle mixracks","load mix rack","load mix racks","load all mix racks"] {
            if q == prefix { return prefix.hasSuffix("s") ? "*" : "" }
            if q.hasPrefix(prefix+" ") {
                var dest = String(q.dropFirst(prefix.count+1))
                for word in ["auf ","für ","on ","for "] where dest.hasPrefix(word) { dest=String(dest.dropFirst(word.count));break }
                return dest
            }
        }
        return nil
    }
    static func slots(_ offer:JSON) throws -> [JSON] {
        let allowed = ["EQ Eight":"eq","Utility":"width","Compressor":"comp","Limiter":"limiter"]
        guard let list=offer["slots"] as? [JSON], (1...6).contains(list.count) else { throw BridgeError(L("Kein Messrack vorhanden.","No measured rack available.")) }
        return try list.map { item in
            guard let name=item["live"] as? String,let role=allowed[name],
                  let set=item["set"] as? JSON,!set.isEmpty else { throw BridgeError(L("Unbekanntes Messgerät.","Unknown device in the measured rack.")) }
            let ranges:[String:ClosedRange<Double>] = ["Gain":(-24)...0,"Mud":(-3)...2,"Presence":(-3)...2,"MudFreq":30...16000,"PresFreq":30...16000,"BassMono":50...150,"Width":0...100,"Thresh":(-40)...0,"Ratio":1...4,"Attack":1...80,"Release":10...500,"Ceiling":(-3)...0]
            for (k,v) in set {
                guard let r=ranges[k],let a=v as? [Any],let n=a.first as? Double,r.contains(n) else {throw BridgeError(L("Ungültiger Messwert für ","Invalid value for ")+k)}
            }
            let raw = item["raw"] as? JSON ?? [:]
            for (k,v) in raw {
                guard name=="EQ Eight",["Bands.2/ParameterA/Q","Bands.3/ParameterA/Q"].contains(k),let q=v as? Double,(0.3...12).contains(q) else { throw BridgeError(L("Ungültige Filtergüte.","Invalid filter Q.")) }
            }
            return ["family":"live:"+name.lowercased(),"role":role,"label":name,"set":set,"raw":raw,"macros":item["macros"] as? [String] ?? []]
        }
    }
    static func candidates(_ st:JSON,_ plans:JSON,_ target:String) throws -> [JSON] {
        guard plans["busy"] as? Bool == false, let fp=st["fingerprint"] as? String,
              fp==plans["fingerprint"] as? String, let offers=plans["offers"] as? [JSON] else { throw BridgeError(L("Bitte in PlugShelf → Live Set neu messen oder den Abschnitt auswählen.","Please measure again in PlugShelf → Live Set or choose the section.")) }
        let tracks=Drums.tracks(st)
        var used=Set<String>()
        let selected=offers.filter { row in
            guard let id=row["id"] as? String,let name=row["name"] as? String else{return false}
            if target=="*" {return row["auto"] as? Bool == true && id != "M"}
            return target.isEmpty || target==name.lowercased() || target=="#"+id
        }
        if !target.isEmpty && target != "*" && selected.count>1 {throw BridgeError(L("Mehrdeutig. Bitte „Lade Mixrack #ID“ mit der Nummer aus „Mixracks“ verwenden.","Not clear which one. Say “Load mix rack #ID” with the number from “Mix racks”."))}
        return try selected.map { row in
            guard let id=row["id"] as? String,used.insert(id).inserted,
                  let t=tracks.first(where:{ Drums.id($0)==id }),Drums.name(t)==row["name"] as? String,
                  (t["group"] as? String)==(row["group"] as? String),
                  (t["devices"] as? [String] ?? [])==(row["devices"] as? [String] ?? []),
                  t["mute"] as? Bool != true else {throw BridgeError(L("Spur oder Geräte geändert. Bitte neu messen.","Track or devices have changed. Please measure again."))}
            if !target.isEmpty && (t["devices"] as? [String] ?? []).contains(where:{$0.hasPrefix("GP Mix ")}) {throw BridgeError(L("Auf "+Drums.name(t)+" ist schon ein GP Mix Rack. Erst vergleichen.",Drums.name(t)+" already has a GP Mix rack. Compare first."))}
            _ = try slots(row)
            return row
        }
    }
    static func propose(_ st:JSON,_ target:String) throws -> Answer {
        let plans=try Ears.call("/api/mix/status",post:["plans":true])
        let rows=try candidates(st,plans,target)
        guard !rows.isEmpty else { return Answer(text:L("Für diese Auswahl gibt es kein passendes Rack. Mit „Mixracks“ Vorschläge anzeigen. Main und überlappende Gruppen einzeln wählen.","There is no fitting rack for this choice. “Mix racks” shows the suggestions. Choose Main and overlapping groups one by one."),ok:true) }
        let lines=rows.map { r in
            let names=(r["slots"] as? [JSON] ?? []).compactMap{$0["live"] as? String}.joined(separator:" → ")
            return "#"+Drums.id(r)+" "+Drums.name(r)+" · "+names
        }.joined(separator:"\n")
        let title=(plans["section"] as? String ?? "")+"\n"+lines
        if target.isEmpty {return Answer(text:title+L("\n„Lade Mixrack #ID“ oder „Lade Mixracks“ für die Einzelspuren.","\n“Load mix rack #ID”, or “Load mix racks” for the single tracks."),ok:true)}
        guard let revision=plans["revision"] as? String else {throw BridgeError(L("Bitte neu messen.","Please measure again."))}
        return Answer(text:title+L("\nAls Effekte auf den ganzen Spuren laden? Keine Abschnittsautomation.","\nLoad as effects on the whole tracks? No automation per section."),ok:true,pending:["mixTarget":target,"revision":revision,"snapshot":try Drums.snapshot(st)])
    }
    static func build(_ row:JSON) throws -> JSON {
        let label="GP Mix "+Drums.id(row)+" "+String(UUID().uuidString.prefix(8))
        let list=try slots(row)
        let started=try Ears.call("/api/rack/build",post:["name":label,"annotation":Drums.name(row),"slots":list,"load":false,"autoGain":false])
        guard started["ok"] as? Bool==true else {throw BridgeError(L("PlugShelf baut gerade ein anderes Rack.","PlugShelf is building another rack right now."))}
        for _ in 0..<120 {
            Thread.sleep(forTimeInterval:0.25)
            let progress=try Ears.call("/api/rack/build")
            if progress["running"] as? Bool==true {continue}
            guard let r=progress["result"] as? JSON, r["ok"] as? Bool==true,r["name"] as? String==label,
                  r["devices"] as? Int==list.count,let path=r["path"] as? String,
                  path.hasSuffix("/"+label+".adg"),let pos=path.range(of:"/Presets/") else {throw BridgeError(L("Rack unvollständig oder verwechselt. Nichts geladen.","The rack is incomplete or mixed up. Nothing loaded."))}
            return ["op":"load_rack","name":label,"path":"Presets/"+path[pos.upperBound...],"tracks":[Drums.id(row)],"instrument":false]
        }
        throw BridgeError(L("PlugShelf braucht länger. Bitte erneut prüfen.","PlugShelf needs longer. Please check again."))
    }
}
