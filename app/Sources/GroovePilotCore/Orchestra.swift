import Foundation

/// One instrument: what it can play (sounding pitch) and which sounds in Live fit. "~" marks a stand-in.
struct Instrument: Equatable {
    let id: String, de: String, en: String, family: String, low: Int, high: Int, from: Int, to: Int, sounds: [String], aliases: [String]
    var label: String { L(de, en) }
    var isDrums: Bool { family == "drums" }
}

enum Orchestra {
    /// id | German | English | family | lowest highest | comfortable from to | sounds | more names
    private static let table = """
    piccolo|Piccoloflöte|Piccolo|wood|74 108|79 100|~Flute Basic|piccolo
    flute|Flöte|Flute|wood|60 96|67 91|Flute Basic,Flute Hard|querflöte,flöten,flutes
    altoflute|Altflöte|Alto Flute|wood|55 86|58 79|~Flute Basic|
    recorder|Blockflöte|Recorder|wood|72 98|74 93|~Flute Basic|
    panflute|Panflöte|Pan Flute|wood|67 96|67 91|Pan Flute Basic|
    oboe|Oboe|Oboe|wood|58 91|62 84|~Reed Synth|oboen,oboes
    englishhorn|Englischhorn|English Horn|wood|52 81|55 76|~Reed Synth|
    clarinet|Klarinette|Clarinet|wood|50 94|55 84|~Reed Synth|klarinetten,clarinets
    bassclarinet|Bassklarinette|Bass Clarinet|wood|34 77|38 62|~Reed Synth|
    bassoon|Fagott|Bassoon|wood|34 75|38 62|~Reed Synth|fagotte,bassoons
    contrabassoon|Kontrafagott|Contrabassoon|wood|22 53|24 43|~Reed Synth|
    sopranosax|Sopransaxofon|Soprano Sax|sax|56 87|58 82|~Sax Lead|sopransaxophon,sopransax,soprano saxophone
    altosax|Altsaxofon|Alto Sax|sax|49 80|52 77|~Sax Lead|altsaxophon,altsax,alto saxophone,saxofon,saxophon,saxophone,sax
    tenorsax|Tenorsaxofon|Tenor Sax|sax|44 75|46 70|~Sax Lead|tenorsaxophon,tenorsax,tenor saxophone
    barisax|Baritonsaxofon|Baritone Sax|sax|36 68|38 60|~Sax Lead|baritonsaxophon,baritonsax,baritone saxophone
    horn|Waldhorn|French Horn|brass|34 77|41 70|Horns Mellow|horn,hörner,waldhörner,horns,french horns
    trumpet|Trompete|Trumpet|brass|55 82|60 79|Mono Trumpet|trompeten,trumpets
    cornet|Kornett|Cornet|brass|52 82|58 77|~Mono Trumpet|
    flugelhorn|Flügelhorn|Flugelhorn|brass|52 82|55 74|~Horns Mellow|
    trombone|Posaune|Trombone|brass|40 72|43 67|~Ensemble Brass|posaunen,trombones
    basstrombone|Bassposaune|Bass Trombone|brass|34 67|36 58|~Ensemble Brass|
    euphonium|Euphonium|Euphonium|brass|40 70|43 65|~Horns Mellow|tenorhorn
    tuba|Tuba|Tuba|brass|28 58|31 53|~Ensemble Brass|
    timpani|Pauken|Timpani|perc|38 57|40 55|~Marimba Long|pauke,kesselpauken
    glockenspiel|Glockenspiel|Glockenspiel|perc|79 108|79 103|Glockenspiel Basic|
    xylophone|Xylofon|Xylophone|perc|65 108|72 100|Xylophone Basic|xylophon
    marimba|Marimba|Marimba|perc|45 96|52 84|Marimba Wood,Marimba Maple|marimbafon,marimbaphon
    vibraphone|Vibrafon|Vibraphone|perc|53 89|55 86|Vibraphone|vibraphon,vibes
    bells|Röhrenglocken|Tubular Bells|perc|60 77|60 77|Tubular Bells|glocken,chimes
    crotales|Crotales|Crotales|perc|84 108|84 108|~Glockenspiel Basic|zimbeln
    celesta|Celesta|Celesta|keys|60 108|67 100|Celesta Sustained,Clav Celesta|
    harp|Harfe|Harp|plucked|24 103|43 88|Harp Soft,Nice Harp|harfen
    piano|Klavier|Piano|keys|21 108|40 88|Grand Piano|flügel,grand piano
    epiano|E-Piano|E-Piano|keys|28 100|45 84|E-Piano Basic,Wurli Mellow|e piano,electric piano,rhodes,wurlitzer,wurli
    harpsichord|Cembalo|Harpsichord|keys|29 89|43 84|Harpsichord|
    organ|Orgel|Organ|keys|36 96|43 84|Organ Church Slow,Organ Soft|kirchenorgel,pipe organ,church organ
    accordion|Akkordeon|Accordion|keys|53 93|55 84|~Accordion Unisono Pad|ziehharmonika
    violin1|Violine 1|Violin 1|strings|55 100|64 91|Violin Strings|violine i,violin i,geige 1,geige i,erste violine,erste geige,1 violine,1 geige,first violin
    violin2|Violine 2|Violin 2|strings|55 96|57 79|Violin Strings|violine ii,violin ii,geige 2,geige ii,zweite violine,zweite geige,2 violine,2 geige,second violin
    violin|Violine|Violin|strings|55 100|62 88|Violin Strings|geige,geigen,violinen,violins,fiddle
    viola|Bratsche|Viola|strings|48 84|50 74|~Ensemble Strings|bratschen,violas
    cello|Cello|Cello|strings|36 76|38 64|Cello Strings,Cello Press|celli,violoncello,cellos
    doublebass|Kontrabass|Double Bass|strings|28 60|28 48|~Cello Strings|kontrabässe,contrabass,double basses
    strings|Streicher|Strings|strings|36 96|48 84|Ensemble Strings|streichersatz,string ensemble
    pizzicato|Pizzicato|Pizzicato|strings|36 96|48 84|Pizzicato,Pizz Strings|pizz
    soprano|Sopran|Soprano|voice|60 84|60 81|~Pad Choir|
    alto|Alt|Alto|voice|53 77|55 74|~Pad Choir|
    tenor|Tenor|Tenor|voice|48 72|48 67|~Pad Choir|
    bassvoice|Bassstimme|Bass Voice|voice|38 64|40 60|~Pad Choir|
    guitar|Akustikgitarre|Acoustic Guitar|plucked|40 88|40 76|Guitar Acoustic,Steel Basic Guitar|gitarre,westerngitarre,guitar,acoustic guitar
    nylon|Konzertgitarre|Nylon Guitar|plucked|40 88|40 76|Nylon Basic Guitar|nylongitarre,spanische gitarre,classical guitar
    eguitar|E-Gitarre|Electric Guitar|plucked|40 88|40 76|~Steel Direct Guitar|e gitarre
    leadguitar|Leadgitarre|Lead Guitar|plucked|40 88|57 84|~Steel Direct Guitar|sologitarre,solo guitar
    banjo|Banjo|Banjo|plucked|50 86|50 79|Banjo|
    sitar|Sitar|Sitar|plucked|48 84|50 79|Sitar|
    koto|Koto|Koto|plucked|43 93|55 84|Koto|
    kalimba|Kalimba|Kalimba|perc|60 88|60 84|Kalimba Big|
    upright|Zupfbass|Upright Bass|bass|28 67|28 50|Upright Bass,Upright Basic Bass|akustikbass
    ebass|E-Bass|Electric Bass|bass|28 67|28 50|Funk Plush Bass|e bass,bassgitarre,bass guitar
    slapbass|Slap-Bass|Slap Bass|bass|28 67|28 50|Slap Bass|slap bass
    subbass|Sub-Bass|Sub Bass|bass|24 60|28 48|Sub Sine Bass|sub bass,subbass
    bass808|808-Bass|808 Bass|bass|24 60|26 46|Sub 808 Bass|808 bass
    acidbass|Acid-Bass|Acid Bass|bass|24 72|33 57|Acid Bass|acid bass,303
    reese|Reese-Bass|Reese Bass|bass|24 60|28 48|Reese Classic|reese bass,reese
    pad|Fläche|Pad|synth|36 96|48 79|Warm Analog Pad|flächen,synth pad,pads
    lead|Synth-Lead|Synth Lead|synth|48 96|60 84|Atom Lead|synth lead,synthesizer,synth
    pluck|Pluck|Pluck|synth|48 96|55 84|Atmo Pluck|plucks
    brass|Bläsersatz|Brass Section|brass|40 82|48 77|Ensemble Brass|
    drums|Schlagzeug|Drums|drums|36 51|36 51|909 Core Kit|
    percussion|Orchesterschlagwerk|Orchestral Percussion|drums|36 51|36 51|~Dry Session Kit|schlagwerk,becken,große trommel,kleine trommel,cymbals,snare drum
    """
    static let all: [Instrument] = table.split(separator: "\n").map { row in
        let c = row.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        let r = c[4].split(separator: " ").map { Int($0)! }, k = c[5].split(separator: " ").map { Int($0)! }
        let own = [c[1], c[2]].map { $0.lowercased().replacingOccurrences(of: "-", with: " ") }
        return Instrument(id: c[0], de: c[1], en: c[2], family: c[3], low: r[0], high: r[1], from: k[0], to: k[1], sounds: c[6].split(separator: ",").map(String.init), aliases: own + c[7].split(separator: ",").map(String.init))
    }
    static func get(_ id: String) -> Instrument { all.first { $0.id == id }! }

    /// Who plays which voice. mel melody · mel8 an octave higher · sop alt ten bas the four-part setting · bas8 an octave lower · arp broken chords · hit root and fifth on the strong beats
    struct Ensemble { let de: String, en: String, aliases: [String], seats: [(String, String)]; var label: String { L(de, en) } }
    static let ensembles: [Ensemble] = [
        Ensemble(de: "Orchester", en: "Orchestra", aliases: ["symphonieorchester", "sinfonieorchester", "orchester", "symphony orchestra", "full orchestra", "orchestra", "orchestersatz", "orchesterstück"], seats: [
            ("flute", "mel8"), ("oboe", "mel"), ("clarinet", "alt"), ("bassoon", "bas"), ("horn", "ten"), ("trumpet", "sop"), ("trombone", "ten"), ("tuba", "bas8"), ("timpani", "hit"), ("harp", "arp"),
            ("violin1", "mel"), ("violin2", "alt"), ("viola", "ten"), ("cello", "bas"), ("doublebass", "bas8")]),
        Ensemble(de: "Kammerorchester", en: "Chamber orchestra", aliases: ["kammerorchester", "kleines orchester", "chamber orchestra", "small orchestra"], seats: [
            ("flute", "mel8"), ("oboe", "alt"), ("horn", "ten"), ("violin1", "mel"), ("violin2", "alt"), ("viola", "ten"), ("cello", "bas"), ("doublebass", "bas8")]),
        Ensemble(de: "Streichorchester", en: "String orchestra", aliases: ["streichorchester", "string orchestra", "string section", "streichergruppe"], seats: [("violin1", "mel"), ("violin2", "alt"), ("viola", "ten"), ("cello", "bas"), ("doublebass", "bas8")]),
        Ensemble(de: "Streichquartett", en: "String quartet", aliases: ["streichquartett", "streicherquartett", "streichquartettsatz", "quartettsatz", "quartett", "string quartet", "quartet"], seats: [("violin1", "mel"), ("violin2", "alt"), ("viola", "ten"), ("cello", "bas")]),
        Ensemble(de: "Streichtrio", en: "String trio", aliases: ["streichtrio", "string trio"], seats: [("violin", "mel"), ("viola", "ten"), ("cello", "bas")]),
        Ensemble(de: "Klaviertrio", en: "Piano trio", aliases: ["klaviertrio", "piano trio"], seats: [("violin", "mel"), ("cello", "bas"), ("piano", "arp")]),
        Ensemble(de: "Holzbläser", en: "Woodwinds", aliases: ["holzbläserquintett", "bläserquintett", "holzbläser", "woodwind quintet", "wind quintet", "woodwinds"], seats: [("flute", "mel"), ("oboe", "alt"), ("clarinet", "ten"), ("horn", "ten"), ("bassoon", "bas")]),
        Ensemble(de: "Blechbläser", en: "Brass", aliases: ["blechbläserquintett", "blechbläser", "bläser", "brass quintet", "brass section", "brass"], seats: [("trumpet", "sop"), ("horn", "alt"), ("trombone", "ten"), ("basstrombone", "bas"), ("tuba", "bas8")]),
        Ensemble(de: "Chor", en: "Choir", aliases: ["gemischter chor", "chor", "choir"], seats: [("soprano", "sop"), ("alto", "alt"), ("tenor", "ten"), ("bassvoice", "bas")]),
    ]
    /// Every seat of a symphony orchestra, for "tracks for all orchestral instruments".
    static let everyone = ["piccolo", "flute", "oboe", "englishhorn", "clarinet", "bassclarinet", "bassoon", "contrabassoon", "horn", "trumpet", "trombone", "basstrombone", "tuba", "timpani", "percussion", "glockenspiel", "xylophone", "marimba", "vibraphone", "bells", "crotales", "celesta", "piano", "harp", "violin1", "violin2", "viola", "cello", "doublebass"]
}
