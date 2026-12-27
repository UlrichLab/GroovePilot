import Foundation

enum DrumGuide {
    static let machine = [
        "909":"TR-909 · Analoge Trommeln, gesampelte Becken und Hats. Für den treibenden Klang zuerst Attack der Kick und Akzente einstellen. Bei harten Wiederholungen nicht sofort alle Höhen absenken. Dieselbe metallische Spitze kann im Break als wiedererkennbares Motiv funktionieren. Ride Tune verändern und erneut messen. Die Resonanz wandert mit Stimmung und Sample.",
        "808":"TR-808 · Der lange tonale Kick-Ausklang kann die Basslinie tragen oder sich mit ihr überlagern. Im Tuner den stabilen Ausklang prüfen, nicht den kurzen Anschlag. Zuerst Decay gegen den nächsten Bass-Einsatz hören, dann ggf. Platz durch Sidechain oder Pausen schaffen. Leichte Sättigung auf einer Kopie kann den Bass auf kleinen Lautsprechern hörbarer machen. Bei gleicher Lautheit vergleichen.",
        "606":"TR-606 · Die eher schlanke Kick lässt Platz für einen Synthbass. Für mehr Gewicht einen kurzen Tiefbass-Layer ergänzen und in Mono auf Auslöschung prüfen. Die prägnanten Hats geben Bewegung, können aber bei konstanten Anschlägen dominieren. Akzente variieren, offene Hats als Kontrast einsetzen. Beim Original sind viele Klangregler moderner Emulationen nicht vorhanden.",
        "727":"TR-727 · Latin-Percussion aus Samples. Congas, Bongos und Timbales können wie gestimmte Stimmen antworten. Tonhöhen nach Gehör gegen den Bass prüfen. Wiederholungen mit Pausen, Akzenten und zwei abwechselnden Artikulationen beleben. Eine schneidende Glocke kann den Puls tragen. Nur störende Spitzen absenken.",
        "Drums":"Drumkit · Bei unbekannter Herkunft nach Funktion arbeiten. Kick und Bass zuerst in Mono, danach Snare, Hats und Becken, zuletzt Percussion und Raum. Prüfe jede Spur gegen die Summe. Kein 909- oder 808-Profil erzwingen."
    ]
    static let tips: [DrumPart:String] = [
        .ride:"Ride · Isoliere die Ausklingphase. Vergleiche leise und harte Anschläge. Ein gleichbleibendes Pfeifen ist ein Kandidat für ein schmales Band. Teste zunächst −2 dB bei Q 8, gleiche die Lautheit an und schalte im Mix um. Nur bei einzelnen harten Schlägen lieber dynamisch bearbeiten. Das Klingen ist Teil des Instruments.",
        .hat:"Hats · Closed und Open im Wechsel prüfen. Choke nur aktivieren, wenn die geschlossene Hat die offene wirklich abschneiden soll. Offbeats über Anschlag und Länge statt zusätzliche Höhen betonen.",
        .kick:"Kick · Prüfe Attack und Ausklang getrennt. Bei 120 BPM dauert eine Sechzehntel 125 ms. Eine kurze Kick schafft Platz, eine lange übernimmt Bassfunktion. Layer am ersten relevanten Wellenzug ausrichten und die Summe in Mono prüfen.",
        .snare:"Snare · Körper und Rauschen getrennt abhören. Wenn der Attack verloren geht, Kompressor langsamer ansprechen lassen. Bei einer kurzen Snare kann ein kurzer Raum mehr Tiefe schaffen, ohne den Direktschall anzuheben.",
        .clap:"Clap · Ein kleiner Zeitversatz zur Snare verbreitert den Anschlag. Wird daraus ein ungewollter Doppelschlag, Abstand verkürzen. In Mono vergleichen.",
        .rim:"Rim · Der kurze tonale Klick eignet sich als Gegenakzent. Erst Tonhöhe und Lautstärke prüfen, dann ggf. einen kurzen Delay-Send einsetzen.",
        .crash:"Crash · Lauten Beginn und langen Ausklang getrennt prüfen. Den Ausklang vor dem nächsten Abschnitt ausdünnen oder als Übergang stehen lassen.",
        .tom:"Toms · Die tragenden Töne als Folge beurteilen. Bei Überlagerung mit der Kick zuerst Notenabstand oder Decay ändern.",
        .perc:"Percussion · Timbales, Glocken und Congas mit bewusst gesetzten Pausen verschachteln. Eine schmale Spitze ist häufig die Tonhöhe des Instruments."
    ]
    static let machineEnglish = [
        "909":"TR-909 · Analog drums, sampled cymbals and hats. For the driving sound set the kick's attack and the accents first. With hard repetitions do not cut all highs at once. The same metallic peak can work as a recognisable motif in the break. Change Ride Tune and measure again: the resonance moves with tuning and sample.",
        "808":"TR-808 · The long tonal decay of the kick can carry the bass line or clash with it. Check the steady decay in the tuner, not the short attack. First hear the decay against the next bass note, then make room with sidechain or rests if needed. Light saturation on a copy makes the bass audible on small speakers. Compare at the same loudness.",
        "606":"TR-606 · The rather slim kick leaves room for a synth bass. For more weight add a short low layer and check it in mono for cancellation. The distinct hats bring movement but can dominate at constant velocity. Vary accents, use open hats as contrast. The original lacks many tone controls of modern emulations.",
        "727":"TR-727 · Latin percussion from samples. Congas, bongos and timbales can answer each other like tuned voices. Check their pitches by ear against the bass. Enliven repetitions with rests, accents and two alternating articulations. A cutting bell can carry the pulse. Cut only peaks that disturb.",
        "Drums":"Drum kit · When the origin is unknown, work by function. Kick and bass first in mono, then snare, hats and cymbals, percussion and room last. Check each track against the sum. Do not force a 909 or 808 profile."
    ]
    static let tipsEnglish: [DrumPart:String] = [
        .ride:"Ride · Isolate the decay. Compare soft and hard hits. A steady whistle is a candidate for a narrow band. Try −2 dB at Q 8 first, match the loudness and switch it in the mix. If only single hard hits stick out, work dynamically. The ringing is part of the instrument.",
        .hat:"Hats · Check closed and open in alternation. Use choke only if the closed hat should really cut off the open one. Stress offbeats with velocity and length instead of extra highs.",
        .kick:"Kick · Check attack and decay separately. At 120 BPM a sixteenth lasts 125 ms. A short kick makes room, a long one takes over the bass. Align layers at the first relevant wave and check the sum in mono.",
        .snare:"Snare · Listen to body and noise separately. If the attack gets lost, slow down the compressor's attack. With a short snare a short room can add depth without raising the direct sound.",
        .clap:"Clap · A small offset to the snare widens the hit. If it becomes an unwanted flam, shorten the distance. Compare in mono.",
        .rim:"Rim · The short tonal click works well as a counter accent. Check pitch and level first, then try a short delay send.",
        .crash:"Crash · Check the loud start and the long decay separately. Thin out the decay before the next section or leave it as a transition.",
        .tom:"Toms · Judge the main tones as a sequence. If they clash with the kick, change the spacing or decay first.",
        .perc:"Percussion · Interlock timbales, bells and congas with deliberate rests. A narrow peak is often the pitch of the instrument."
    ]
    /// Words that may stand beside a drum. "Bell Filter" or "Triangle LFO" ask for something else.
    private static func aboutDrums(_ q:String) -> Bool {
        q.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).allSatisfy { w in
            !["bell","triangle"].contains(w) && DrumPart.detect(w) != nil ||
                ["open","closed","offene","offenes","geschlossene","low","mid","high","hi","hand","bass","drum","drums","shot","block","wood","cow","sound","mix"].contains(w)
        }
    }
    static func read(_ text:String) -> Answer? {
        let forms = ["wissen:","wissen ","tipps für ","help:","help ","tips for "]
        guard let q = forms.lazy.compactMap({ Quick.query(text,prefix:$0) }).first else { return nil }
        let (machine,tips) = Language.english ? (machineEnglish,tipsEnglish) : (self.machine,self.tips)
        let kit = ["909","808","727","606"].first { q.contains($0) }
        let part = DrumPart.detect(q)
        guard kit != nil || part != nil || ["drums","drumkit"].contains(q.lowercased()) else { return nil }
        if kit == nil && !aboutDrums(q) && q.lowercased() != "drumkit" { return nil }
        let lines = [machine[kit ?? "Drums"],part.flatMap { tips[$0] }]
        return Answer(text:lines.compactMap{$0}.joined(separator:"\n\n"),ok:true)
    }
}
