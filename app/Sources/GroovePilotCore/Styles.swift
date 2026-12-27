import Foundation

struct Progression { let id: String, de: String, en: String, minor: Bool, bars: [[String]], aliases: [String]; var label: String { L(de, en) } }

struct Style {
    let id: String, de: String, en: String, aliases: [String], bpm: ClosedRange<Int>, meter: String, swing: String, mode: String, progressions: [String]
    let drums: String, bass: String, comp: String, seats: [String], kit: String, density: String
    var label: String { L(de, en) }
}

struct Beat { let steps: Int, lines: [(String, [String])], fill: Bool }

/// Typical patterns of each style, written down once. Rules of thumb for a start, not a claim that a style is only this.
enum Styles {
    /// id | German | English | minor? | one bar per word, "_" joins two chords in a bar | names people use
    private static let progressionTable = """
    axis|Pop-Achse|Pop axis|0|I V vi IV|vier akkorde,four chords,pop akkordfolge
    axisvi|Pop-Achse ab vi|Pop axis from vi|0|vi IV I V|
    axisIV|Pop ab IV|Pop from IV|0|IV I V vi|
    doowop|50er-Folge|50s progression|0|I vi IV V|doo wop folge,50er akkorde,50s progression
    pachelbel|Pachelbel-Kanon|Pachelbel canon|0|I V vi iii IV I IV V|pachelbel,kanon,canon
    three|Drei Akkorde|Three chords|0|I IV V I|drei akkorde,kadenz,cadence
    folk|Folk|Folk|0|I IV I V|
    country|Country|Country|0|I I IV I I I V I|
    blues12|12-Takt-Blues|12-bar blues|0|I7 I7 I7 I7 IV7 IV7 I7 I7 V7 IV7 I7 V7|12 takt blues,12 bar blues,12 taktiger blues,bluesschema,blues schema
    minorblues|Moll-Blues|Minor blues|1|i7 i7 i7 i7 iv7 iv7 i7 i7 VI7 V7 i7 V7|moll blues schema,minor blues progression
    jazzblues|Jazz-Blues|Jazz blues|0|I7 IV7 I7 I7 IV7 IV7 I7 VI7 ii7 V7 I7_VI7 ii7_V7|jazzblues,jazz blues
    eightbar|8-Takt-Blues|8-bar blues|0|I7 V7 IV7 IV7 I7 V7 I7 V7|8 takt blues,8 bar blues
    251|ii–V–I|ii–V–I|0|ii7 V7 Imaj7 Imaj7|2 5 1,zwei fünf eins,two five one
    1625|Turnaround|Turnaround|0|Imaj7 vi7 ii7 V7|turnaround,1 6 2 5
    251m|Moll ii–V–i|Minor ii–V–i|1|iiø V7b9 i7 i7|moll 2 5 1,minor 2 5 1
    rhythm|Rhythm Changes|Rhythm changes|0|Imaj7_vi7 ii7_V7 iii7_vi7 ii7_V7 I7 IV7 ii7_V7 Imaj7|rhythm changes
    circle|Quintfall|Circle of fifths|0|Imaj7 IVmaj7 viiø iii7 vi7 ii7 V7 Imaj7|quintfall,quintfallsequenz,circle of fifths,quintenzirkel
    circlem|Quintfall in Moll|Circle of fifths in minor|1|i7 iv7 VII7 IIImaj7 VImaj7 iiø V7 i7|
    autumn|Quintfall ab iv|Fifths from iv|1|iv7 VII7 IIImaj7 VImaj7 iiø V7 i7 i7|
    coltrane|Coltrane Changes|Coltrane changes|0|Imaj7_bIII7 bVImaj7_VII7 IIImaj7_V7 Imaj7|coltrane,giant steps changes,coltrane changes
    backdoor|Backdoor|Backdoor|0|Imaj7 iv7 bVII7 Imaj7|backdoor
    tritonesub|Tritonus-Substitution|Tritone substitution|0|ii7 bII7 Imaj7 VI7|tritonus substitution,tritone sub,tritone substitution
    bird|Bird Changes|Bird changes|0|Imaj7 viiø_III7 vi7_II7 v7_I7 IV7 iv7_bVII7 iii7_VI7 ii7_V7|bird changes,bird blues
    bossa|Bossa|Bossa|0|Imaj7 II7 ii7 V7|
    neosoul|Neo Soul|Neo soul|0|IVmaj9 iii7 vi9 V7sus4|
    twoofus|IV–III–vi|IV–III–vi|0|IVmaj7 III7 vi7 v7_I7|
    royalroad|Royal Road|Royal road|0|IVmaj7 V7 iii7 vi7|royal road,j pop folge
    gospel|Gospel|Gospel|0|I7 I7 IV7 iv6 I V7/V IV_V7 I|
    soul|Soul|Soul|0|I iii7 IV V7sus4|
    lament|Lamento|Lament|1|i VII VI V|lamento,andalusische kadenz,andalusian cadence,andalusisch
    phryg|Phrygisches Pendel|Phrygian vamp|1|i bII i bII|
    epic|Episch|Epic|1|i VI III VII|epische akkorde,epic chords
    epic2|Episch ab VI|Epic from VI|1|VI VII i i|
    cinematic|Filmisch|Cinematic|1|i VI iv V|
    heroic|Heldenhaft|Heroic|0|I bVI bVII I|heldenhaft,mario kadenz,mario cadence
    trance|Trance|Trance|1|i VI VII v|
    trance2|Uplifting|Uplifting|1|VI VII i III|uplifting
    house|House|House|1|i7 iv7 i7 v7|
    deephouse|Deep House|Deep house|1|i9 iv9 VImaj9 v7|
    minorpop|Moll-Pop|Minor pop|1|i III VII VI|
    minor4|Moll-Kadenz|Minor cadence|1|i iv V7 i|moll kadenz,minor cadence
    dark|Dunkel|Dark|1|i i VI v|
    trap|Trap|Trap|1|i i VI V|
    drill|Drill|Drill|1|i VI iv v|
    vampm|Moll-Pendel|Minor vamp|1|i7 i7 IV7 IV7|dorisches pendel,dorian vamp
    drone|Ein Akkord|One chord|1|i i i i|ein akkord,one chord,drone
    drone1|Ein Akkord Dur|One major chord|0|I I I I|
    funk|Funk|Funk|0|I9 I9 IV9 I9|
    mixo|Mixolydischer Rock|Mixolydian rock|0|I bVII IV I|mixolydischer rock,mixolydian rock
    rock|Rock|Rock|1|i VII VI VII|
    metal|Metal|Metal|1|i5 VI5 i5 bII5|
    punk|Punk|Punk|0|I5 IV5 V5 IV5|
    grunge|Grunge|Grunge|0|I5 IV5 bIII5 bVI5|
    reggae|Reggae|Reggae|0|I V vi IV|
    reggaem|Reggae in Moll|Minor reggae|1|i7 iv7 i7 iv7|
    ska|Ska|Ska|0|I IV V IV|
    salsa|Salsa|Salsa|1|i7 iv7 V7 i7|
    montuno|Montuno|Montuno|0|I7 IV7 V7 IV7|
    reggaeton|Reggaeton|Reggaeton|1|i VI III VII|
    waltz|Walzer|Waltz|0|I I V7 V7 V7 V7 I I|
    classic|Klassische Kadenz|Classical cadence|0|I IV V7 I vi ii V7 I|klassische kadenz,classical cadence
    classicm|Klassische Kadenz in Moll|Classical minor cadence|1|i iv V7 i VI iv V7 i|
    baroque|Barocke Sequenz|Baroque sequence|1|i iv VII III VI ii° V7 i|barocke sequenz
    folia|La Folia|La Folia|1|i V i VII III VII i_V i|folia,la folia
    passamezzo|Passamezzo|Passamezzo|1|i VII i V III VII i_V i|passamezzo
    romanesca|Romanesca|Romanesca|1|III VII i V III VII i_V i|romanesca
    lydian|Lydisches Schweben|Lydian float|0|Imaj7 II Imaj7 II|lydisches pendel,lydian vamp
    ambient|Ambient|Ambient|0|Iadd9 vi7 IVmaj7 IVmaj7|
    lofi|Lo-Fi|Lo-fi|0|ii9 V13 Imaj9 vi9|
    lofim|Lo-Fi Moll|Minor lo-fi|1|i9 iv9 VII9 IIImaj7|
    synthwave|Synthwave|Synthwave|1|VI VII i i|
    romantic|Romantisch|Romantic|0|I III7 vi iv I ii7 V7 I|
    sensitive|Sehnsucht|Longing|0|vi IV I V|
    line|Chromatische Linie|Line cliché|1|i imaj7 i7 IV7|line cliche
    ragtime|Ragtime|Ragtime|0|I VI7 II7 V7|ragtime folge
    flamenco|Flamenco|Flamenco|1|i VII VI V|
    celtic|Keltisch|Celtic|1|i VII i VII III VII i i|
    afro|Afro|Afro|1|i7 VII i7 v7|
    dropback|Dropback|Dropback|0|VI7 ii7 V7 Imaj7|dropback
    longcadence|Lange Kadenz|Long cadence|0|iii7 VI7 ii7 V7 Imaj7 Imaj7|lange kadenz,long cadence,3 6 2 5 1
    dogleg|II7–ii–V–I|II7–ii–V–I|0|II7 ii7 V7 Imaj7|dogleg
    twogoes|Doppelte ii–V|Double ii–V|0|ii7 V7 ii7 V7 Imaj7 Imaj7|doppelte 2 5 1,two goes cadence
    minorplagal|Plagal mit Moll-IV|Minor plagal cadence|0|Imaj7 IVmaj7 iv7 Imaj7|moll plagal,minor plagal cadence
    toiv|Zur IV und zurück|To the IV and back|0|Imaj7 I7 IVmaj7 iv7|to iv and back
    nightday|bVI–V–I|bVI–V–I|0|bVImaj7 V7 Imaj7 Imaj7|night and day cadence
    rainy|iii–biii°–ii–V–I|iii–biii°–ii–V–I|0|iii7 biii°7 ii7 V7 Imaj7 Imaj7|rainy cadence
    starlight|Abstieg ab #ivø|Starlight cadence|0|#ivø VII7 iii7 VI7 ii7 V7 Imaj7 Imaj7|starlight cadence
    foggy|Turnaround mit bIII7|Turnaround with bIII7|0|Imaj7 bIII7 ii7 V7|foggy turnaround
    pot|Turnaround mit VI7|Turnaround with VI7|0|Imaj7 VI7 ii7 V7|plain old turnaround,turnaround mit vi7
    overrun|ii–V–I–IV|ii–V–I–IV|0|ii7 V7 Imaj7 IVmaj7|overrun
    march|Marsch|March|0|I I V7 I IV I V7 I|
    gospelwalk|Gospel-Aufstieg|Gospel walk-up|0|I I^3 IV #iv°7 I^5 VI7 ii7 V9sus4|gospel durchgang,gospel walk up
    gospelturn|Gospel-Turnaround|Gospel turnaround|0|iii7 VI7#9 ii9 V13|gospel turnaround
    gospel736|Gospel 7–3–6|Gospel 7–3–6|0|Imaj9 viiø_III7#9 vi9 II9 ii9 V13 Imaj9 V9sus4|7 3 6,gospel 7 3 6
    gospelplagal|Gospel plagal|Gospel plagal|0|I I7^3 IV iv6 I^5 V9sus4 IV^3 I|
    shout|Shout|Shout|0|I7 I7 IV7 #iv°7 I7^5 VI7 II7 V7|shout musik,shout music
    spiritual|Spiritual|Spiritual|1|i i iv i i VI V7 i|spiritual
    hymn|Hymne|Hymn|0|I IV I V7 I IV I_V7 I|hymne,hymn
    soulclimb|Soul-Aufstieg|Soul climb|0|Imaj7 ii7 iii7 IVmaj7|
    soulline|Soul-Linie|Soul line|0|I Imaj7 I7 IV iv I^5 V9sus4 I|
    southern|Southern Soul|Southern soul|0|I I7 IV iv I VI7 II7 V7|southern soul
    philly|Philly Soul|Philly soul|0|Imaj7 IVmaj7 ii7 V9sus4|philly soul
    quietstorm|Quiet Storm|Quiet storm|0|iv9 bVII13 Imaj9 Imaj9|quiet storm
    slowjam|Slow Jam|Slow jam|0|ii9 V13 iii7 vi9|slow jam,new jack swing
    rnb90|90er-R&B|90s R&B|0|vi9 ii9 V13 Imaj9|90er rnb,90s rnb
    rnbdark|Dunkler R&B|Dark R&B|1|i9 v7 VImaj9 iv9|
    rnbfall|R&B-Fall|R&B fall|1|VImaj9 v7 i9 i9|
    rnbflat|bVI–bVII–i|bVI–bVII–i|1|VImaj7 VII9 i9 i9|
    neo1|Neo Soul mit Tritonus|Neo soul with tritone|0|ii9 bII9 Imaj9 VI7#9|
    neo2|Neo Soul mit Dominanten|Neo soul with dominants|0|IVmaj9 III7#9 vi9 I9|
    neo3|Neo Soul Quarten|Neo soul fourths|0|vi9 II9 ii9 V9sus4|
    neo4|Neo Soul Moll|Minor neo soul|1|i11 IV13 VImaj9 V7#9|
    funkm|Funk in Moll|Minor funk|1|i9 IV9 i9 IV9|moll funk,minor funk
    funksharp|Funk 7#9|Funk 7#9|0|I7#9 I7#9 IV9 I7#9|
    funkturn|Funk mit Turnaround|Funk with turnaround|1|i9 i9 VI9 V7#9|
    pfunk|P-Funk|P-funk|1|i7 VII IV i7|
    gfunk|G-Funk|G-funk|1|i9 i9 VImaj7 V7|g funk
    boomjazz|Boom-Bap-Jazz|Boom-bap jazz|1|iiø V7b9 i9 VImaj7|
    twochord|Zwei Akkorde|Two chords|1|i9 VImaj7 i9 VImaj7|zwei akkorde,two chords
    blues12q|12-Takt-Blues mit Quick Change|12-bar blues with quick change|0|I7 IV7 I7 I7 IV7 IV7 I7 I7 V7 IV7 I7 V7|quick change blues,quick change
    slowblues|Slow Blues|Slow blues|0|I9 IV9 I9 I9 IV9 #iv°7 I9_ii7 iii7_biii7 ii7 V9 I7_IV7 I7_V7|slow blues,langsamer blues
    blues16|16-Takt-Blues|16-bar blues|0|I7 I7 I7 I7 I7 I7 I7 I7 IV7 IV7 I7 I7 V7 IV7 I7 V7|16 takt blues,16 bar blues
    gospelblues|Gospel-Blues|Gospel blues|0|I7 I7 I7 I7 IV7 #iv°7 I7^5 VI7 ii7 V7 I7_VI7 ii7_V7|gospel blues
    jumpblues|Jump Blues|Jump blues|0|I6 I6 I6 I7 IV9 IV9 I6 VI9 ii7 V9 I6 V9|jump blues
    worksong|Call and Response|Call and response|1|i7 i7 i7 V7 i7 iv7 V7 i7|call and response
    turndown|Absteigender Turnaround|Descending turnaround|0|I7 I7^7 IV^3 iv^3 I^5 V7 I7 V7|blues turnaround
    ladybird|Lady-Bird-Turnaround|Lady Bird turnaround|0|Imaj7 bIII7 bVImaj7 bII7|lady bird turnaround
    chromaturn|Chromatischer Turnaround|Chromatic turnaround|0|iii7 bIII7 ii7 bII7|chromatischer turnaround,chromatic turnaround
    minorturn|Moll-Turnaround|Minor turnaround|1|i7 VI7 iiø V7b9|moll turnaround,minor turnaround
    bridge1|Montgomery-Ward-Bridge|Montgomery Ward bridge|0|I7 I7 IVmaj7 IVmaj7 II7 II7 V7 V7|montgomery ward,montgomery ward bridge
    bridge2|Dominantenkette|Chain of dominants|0|III7 III7 VI7 VI7 II7 II7 V7 V7|dominantenkette,sears roebuck bridge
    lydiandom|II7#11|II7#11|0|Imaj7 II7#11 ii7 V7|
    sharpfour|Abstieg ab #iv|Descent from #iv|0|#ivø iv6 iii7 VI7 ii7 V7 Imaj7 Imaj7|
    sowhat|Modal, Halbton höher|Modal, half step up|1|i7 i7 i7 i7 i7 i7 bii7 i7|
    bossam|Bossa in Moll|Minor bossa|1|i7 i7 iiø V7b9 i7 IV7 iiø_V7b9 i7|moll bossa,minor bossa
    dimpass|Verminderte Durchgänge|Passing diminished|0|Imaj7 #i°7 ii7 #ii°7 iii7 VI7 ii7 V7|verminderte durchgänge,passing diminished
    highlife|Highlife|Highlife|0|I IV V7 IV|highlife
    mbaqanga|Südafrikanisch|South African|0|I IV I^5 V7|mbaqanga,township jazz
    soukous|Soukous|Soukous|0|I IV V V|soukous
    dubvamp|Dub-Pendel|Dub vamp|1|i7 VII i7 VII|
    halfcad|Halbschluss|Half cadence|0|I ii^3 V V|halbschluss,half cadence
    plagal|Plagale Kadenz|Plagal cadence|0|I IV I I|plagale kadenz,plagal cadence,kirchenschluss,amen kadenz
    deceptive|Trugschluss|Deceptive cadence|0|I IV V7 vi ii^3 V7 I I|trugschluss,deceptive cadence
    deceptivem|Trugschluss in Moll|Minor deceptive cadence|1|i iv V7 VI iiø V7 i i|
    cad64|Quartsextakkord-Kadenz|Cadential six-four|0|I IV I^5_V7 I|quartsextakkord,cadential six four
    phrygcad|Phrygische Kadenz|Phrygian cadence|1|i v^3 iv^3 V|phrygische kadenz,phrygian cadence
    neapol|Neapolitaner|Neapolitan sixth|1|i iv bII^3 V7 i VI iiø_V7 i|neapolitaner,neapolitanischer sextakkord,neapolitan sixth
    german6|Übermäßiger Quintsextakkord|German sixth|1|i iv^3 Ger6 i^5_V7 i VI Ger6 V|übermäßiger quintsextakkord,übermäßiger sextakkord,german sixth,augmented sixth
    french6|Übermäßiger Terzquartakkord|French sixth|1|i VI Fr6 V|übermäßiger terzquartakkord,french sixth
    picardy|Picardische Terz|Picardy third|1|i iv V7 I|picardische terz,picardy third
    chromlament|Chromatischer Lamentobass|Chromatic lament bass|1|i V^3 v^3 IV^3 iv^3 V7 i V7|chromatischer lamentobass,chromatic lament
    pedal|Orgelpunkt|Pedal point|0|I IV@1 V7@1 I|orgelpunkt,pedal point
    dompedal|Orgelpunkt auf der Dominante|Dominant pedal|1|V i@5 V7 iv@5 V7 i@5 V7 V7|dominantorgelpunkt,dominant pedal
    fauxbourdon|Fauxbourdon|Fauxbourdon|0|I^3 vii°^3 vi^3 V^3 IV^3 iii^3 ii^3 V7|fauxbourdon
    monte|Monte|Monte|0|V7/IV IV V7/V V|monte
    fonte|Fonte|Fonte|0|V7/ii ii V7 I|fonte
    prinner|Prinner|Prinner|0|I V^3 IV I^3 vii°^3 I V7 I|prinner
    galant|Galante Romanesca|Galant romanesca|0|I V^3 vi I^3 IV I^3 ii^3 V|galante romanesca,galant romanesca
    seq56|5–6-Sequenz|5–6 sequence|0|I vi^3 ii vii°^3 iii I^3 IV V|quintsext sequenz,5 6 sequenz
    thirds|Terzfall|Falling thirds|0|I vi IV ii vii° V7 I I|terzfall,terzfallsequenz,falling thirds
    octaverule|Oktavregel|Rule of the octave|0|I V7^5 I^3 IV I^5 IV^3 V7^3 I|oktavregel,rule of the octave
    mediant|Chromatische Mediante|Chromatic mediants|0|I III I bVI|chromatische mediante,mediante,chromatic mediants
    mediantm|Mediantik in Moll|Minor mediants|1|i VI iv #iii|
    schubert|Romantische Wendung|Romantic turn|0|I bVI Ger6 V7 I iv I^5_V7 I|
    dimchain|Verminderte Kette|Diminished chain|1|i vii°7/iv iv #iv°7 i^5 V7 i V7|
    bergamasca|Bergamasca|Bergamasca|0|I IV V I|bergamasca
    chaconne|Chaconne|Chaconne|1|i V^3 v^3 IV^3 VI i^5 iiø_V7 i|chaconne,passacaglia
    relative|Weg in die Parallele|To the relative major|1|i iv VII7 III VI iiø V7 i|
    dorianvocal|Dorisch alt|Old Dorian|1|i IV i VII i IV v i|
    chorale|Choral|Chorale|0|I V^3 vi iii IV I^3 ii^3_V7 I|choral,chorale
    """
    static let progressions: [Progression] = progressionTable.split(separator: "\n").map { row in
        let c = row.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        return Progression(id: c[0], de: c[1], en: c[2], minor: c[3] == "1", bars: c[4].split(separator: " ").map { $0.split(separator: "_").map(String.init) }, aliases: c[5].split(separator: ",").map(String.init))
    }
    static func progression(_ id: String) -> Progression { progressions.first { $0.id == id }! }

    /// id | steps in a bar | sound:pattern, "/" separates bars. x normal, X accent, o soft. Only sounds every Core Kit has.
    private static let beatTable = """
    house|16|kick:X...X...X...X...;clap:....x.......x...;open:..x...x...x...x.;closed:o.oxo.oxo.oxo.ox
    deep|16|kick:X...X...X...X...;clap:....x.......x...;open:..x...x...x...x.;closed:oo.ooo.ooo.ooo.o;rim:...x..x....x..../...x..x...x..x..
    techhouse|16|kick:X...X...X...X...;clap:....x.......x...;open:..x...x...x...x.;closed:oooooooooooooooo;tomlow:.......x..x...../.......x..x..x..
    techno|16|kick:X...X...X...X...;open:..x...x...x...x.;closed:oooooooooooooooo;rim:...x.....x..x.../...x.....x....x.;clap:............x...
    hard|16|kick:X...X...X...X...;open:..X...X...X...X.;clap:....X.......X...;ride:x...x...x...x...
    trance|16|kick:X...X...X...X...;open:..x...x...x...x.;clap:....x.......x...;closed:xoxoxoxoxoxoxoxo
    disco|16|kick:X...X...X...X...;snare:....X.......X...;open:..x...x...x...x.;closed:xo..xo..xo..xo..
    garage|16|kick:X.........x...../X..x......x.....;snare:....X.......X...;closed:..x...xo..x..ox.;open:..............x.;rim:.......x.o......
    breaks|16|kick:X.x.......x...../X.x.......xx....;snare:....X..o.o..X...;closed:x.x.x.x.x.x.x.x.
    electro|16|kick:X.....x...x...../X..x..x...x.....;clap:....X.......X...;closed:xoxoxoxoxoxoxoxo;open:......x.......x.
    dnb|16|kick:X.........x...../X.x.......x.....;snare:....X.......X...;closed:x.x.x.x.x.x.x.x.;ride:..x...x...x...x.
    jungle|16|kick:X.x.......xx..../X.x.......x.....;snare:....X..o.o..X..o/....X..o.o....x.;ride:x.x.x.x.x.x.x.x.
    dubstep|16|kick:X.....x........./X.........x.....;snare:........X.......;closed:x..x..x.x..x..x.
    trap|16|kick:X.....x...x...../X..x......x.....;clap:........X.......;closed:x.x.x.x.x.xxx.x./x.x.xxx.x.x.xxxx;open:..............x.
    drill|16|kick:X.......x..x..../X..x......x.....;clap:........X......./............X...;closed:x..x..x.x..x..x.
    phonk|16|kick:X..x..x...x...../X..x..x...x..x..;clap:....X.......X...;closed:x.x.x.x.x.x.x.x.;rim:x..x..x.x..x..x.
    boombap|16|kick:X......x..x...../X.x....x..x.....;snare:....X.......X...;closed:x.x.x.x.x.x.x.x.;open:..............x.
    lofi|16|kick:X......o..x...../X......o.xo.....;snare:....x.......x..o;closed:o.o.o.o.o.o.o.o.
    pop|16|kick:X.......x.x.....;snare:....X.......X...;closed:x.o.x.o.x.o.x.o.
    rock|16|kick:X.......X.x...../X......xX.......;snare:....X.......X...;closed:X.x.X.x.X.x.X.x.
    hardrock|16|kick:X.....x.X.x.....;snare:....X.......X...;open:X...X...X...X...
    metal|16|kick:XxXxXxXxXxXxXxXx;snare:....X.......X...;ride:X...X...X...X...
    blast|16|kick:X.X.X.X.X.X.X.X.;snare:.X.X.X.X.X.X.X.X;ride:X.X.X.X.X.X.X.X.
    punk|16|kick:X.....X.X.....X.;snare:....X.......X...;open:X.x.X.x.X.x.X.x.
    funk|16|kick:X..x..x...x...../X..x..x...x..x..;snare:....X..o.o..X..o;closed:x.xxx.x.x.xxx.x.;open:..............x.
    motown|16|kick:X..x..x.x..x..x.;snare:X...X...X...X...;closed:x.x.x.x.x.x.x.x.
    soul|16|kick:X......x..x.....;rim:....X.......X...;closed:x.o.x.o.x.o.x.o.
    onedrop|16|kick:........X.......;rim:........X.......;closed:x.xox.xox.xox.xo;open:..............o.
    ska|16|kick:X.......X.......;snare:....X.......X...;open:..x...x...x...x.
    dembow|16|kick:X...X...X...X...;snare:...X..X....X..X.;closed:x.x.x.x.x.x.x.x.
    dancehall|16|kick:X..x..x...x...../X..x..x.........;snare:......X.......X.;closed:x.x.x.x.x.x.x.x.
    bossa|16|kick:x..xx..xx..xx..x;rim:x..x..x...x..x..;closed:o.o.o.o.o.o.o.o.
    samba|16|kick:x..xX..xx..xX..x;snare:o.xoo.xoo.xo.xox;closed:x.xxx.xxx.xxx.xx
    salsa|16|rim:x..x..x...x.x...;ride:X.x.X.xxX.x.X.xx;tommid:..x.....x.....x.;tomhigh:......x.......xx
    chacha|16|kick:X...x...X...x...;ride:X...X...X...X...;tomhigh:............x.x.;rim:....x...........
    afrobeat|16|kick:X.....x.x...x...;snare:....o..x....o..x;rim:x..x..x...x.x...;closed:x.xxx.xxx.xxx.xx
    afrohouse|16|kick:X...X...X...X...;rim:x..x..x...x.x...;tomlow:......x..x....x.;closed:.ox..ox..ox..ox.
    amapiano|16|kick:x...x...x...x...;rim:...x..x...x..x..;closed:ooxoooxoooxoooxo;clap:............x...
    train|16|kick:X.......X.......;snare:ooXoooXoooXoooXo;closed:....x.......x...
    country|16|kick:X.......X.......;snare:....X.......X...;closed:x.x.x.x.x.x.x.x.
    march|16|kick:X.......X.......;snare:X..xx.x.X..xx.xx;crash:X.............../................/................/................
    epic|16|kick:X.......X.......;tomlow:X..x..x...x.x.../X..x..x.x.x.xxxx;crash:X.............../................/................/................
    halftime|16|kick:X.........x.....;snare:........X.......;closed:x...x...x...x...
    swing|12|ride:x..X.xx..X.x;closed:...x.....x..;kick:o..o..o..o..
    shuffle|12|kick:X....xX.....;snare:...X.....X..;closed:x.xx.xx.xx.x
    twelve|12|kick:X.....x.x...;snare:...X.....X..;closed:xooxooxooxoo
    waltz|3|kick:X..;closed:.xx
    jazzwaltz|9|ride:x..X.xx..;closed:...x.....;kick:o........
    five|10|ride:x.xxx.x.xx;snare:......o...;closed:..x...x.x.;kick:X.....x...
    seven|7|kick:X...X..;snare:..X...X;closed:xxxxxxx
    six|6|kick:X.....;snare:...X..;closed:xooxoo
    house2|16|kick:X...X...X...X..x/X...X...X...X.x.;clap:....x.......x..o;open:..x...x...x...x.;closed:.o.o.o.o.o.o.o.o;ride:........x.x...../................
    techno2|16|kick:X...X...X...X...;rim:..x..x....x..x../..x..x.x..x....x;closed:..o...o...o...o.;open:..X...X...X...X.;tomlow:.x....x..x....x.
    techno3|16|kick:X...X...X...X...;ride:..x...x...x...x.;closed:ooxoooxoooxoooxo;snare:.......o..o...../.......o..o..o.o
    trap2|16|kick:X..x....x.x...../X.......x..x..x.;clap:........X.......;closed:x.xxx.x.x.x.xxxx/x.x.x.xxxxx.x.x.;open:......x.........
    trap3|16|kick:X.......x.x..x../X..x..x.........;clap:........X......./........X.....o.;closed:x..x..x..x..x.x./xxx.x..x..x.xxx.;rim:...........x....
    drill2|16|kick:X..x......x.x.../X......x..x.....;clap:........X......./............X..o;closed:x..x..x..x..x.x./x.xx..x.x..x..xx
    boombap2|16|kick:X.x....x..x...../X.......x.x..x..;snare:....X..o....X..o;closed:x.xxx.x.x.x.x.xo
    boombap3|16|kick:X..x....x....x../X..x...xx.......;snare:....X.......X.o.;closed:x.x.x.x.x.x.x.x.;open:......x.........
    dnb2|16|kick:X..x......x...../X..x......x..x..;snare:....X..o.o..X..o;closed:x.xxx.xxx.xxx.xx
    dnb3|16|kick:X.........xx..../X.....x...x.....;snare:....X.......X.../....X..o....X.oo;ride:x...x...x...x...;closed:..x...x...x...x.
    rock2|16|kick:X..x..x...x...../X..x..x.x.x.....;snare:....X.......X...;closed:X.x.X.x.X.x.X.x.
    rock3|16|kick:X.x.....X.x...x.;snare:....X..o.o..X...;ride:X.x.X.x.X.x.X.x.
    pop2|16|kick:X.....x...x...../X.....x...x..x..;snare:....X.......X...;closed:xoxoxoxoxoxoxoxo
    funk2|16|kick:X.x.......x..x../X.x...x...x.....;snare:....X..o.o.oX..o;closed:x.x.x.xxx.x.x.x.;open:.......x........
    funk3|16|kick:X..x..x..x....x./X.........x..x..;snare:.o..X.o..o..X.o.;closed:xxxxxxxxxxxxxxxx
    disco2|16|kick:X...X...X...X...;clap:....X.......X...;closed:xxoxxxoxxxoxxxox;open:..x...x...x...x.
    garage2|16|kick:X......x..x...../X.....x...x..x..;snare:....X.......X..o;closed:.x.x.xx..x.x.xx.;rim:...o......o.....
    swing2|12|ride:x..X.xx.xX.x/x.xX..x..X.x;closed:...x.....x..;kick:o..o..o..o..;snare:.....o....../........o..o
    metal2|16|kick:X.xxX.xxX.xxX.xx;snare:....X.......X...;crash:X.......X.......;ride:....X.......X...
    dembow2|16|kick:X...X...X...X...;snare:...X..X....X..X.;rim:..x...x...x...x.;closed:xoxoxoxoxoxoxoxo;tomhigh:..............xx
    dubstep2|16|kick:X..x......x...../X.....x....x....;snare:........X......./........X.....o.;closed:x.x..x.xx.x..x.x
    salsa2|16|rim:x..x..x...x.x...;ride:X.xxX.x.X.xxX.x.;tommid:..x.....x.x.....;tomhigh:......xx......xx
    shuffle2|12|kick:X.....X.x..x;snare:...X.o...X.o;ride:x.xx.xx.xx.x
    steppers|16|kick:X...X...X...X...;rim:........X.......;closed:x.xox.xox.xox.xo;open:......o.......o.
    afrobeat2|16|kick:X..x..x...x...x.;snare:.o..x..o.o..x..o;rim:x.x..x.x..x.x..x;closed:xoxoxoxoxoxoxoxo
    epic2|16|kick:X.....X...X...../X.....X...X.X.X.;tomlow:X.xxX.xxX.xxX.xx;tommid:......X.......X.;crash:X.............../................/................/................
    jersey|16|kick:X...X...X..X..X.;clap:....X.......X...;closed:..x...x...x...x.;tomhigh:........x..x..x.
    baile|16|kick:X..X..X...X.X.../X..X..X...X...X.;snare:...x..x....x..x.;tomhigh:....x.x.....x.x.;closed:x.x.x.x.x.x.x.x.
    footwork|16|kick:X..X..X..X..X.X./X..X..X..X.XX.X.;clap:............X...;closed:..x...x...x...x.;tomlow:..x..x..x..x..x.
    gqom|16|kick:X.....X.....X.../X.....X...X.....;clap:...x.....x....x.;tomlow:..x..x.x..x..x.x;closed:....o.......o...
    breakcore|16|kick:X.x..xX...xX..x./XxX.x..xxX..x.xx;snare:..X.X..xx.X.Xxxx/.X..XX.xX.xxXXxX;ride:x.x.x.x.x.x.x.x.;closed:xxxxxxxxxxxxxxxx
    gabber|16|kick:X...X...X...X...;open:..X...X...X...X.;closed:x.x.x.x.x.x.x.x.;snare:............x.xx
    ebm|16|kick:X...X...X...X...;snare:....X.......X...;closed:x.xxx.xxx.xxx.xx;tomlow:..............x.
    grime|16|kick:X..x..x....x..../X.....x...x..x..;snare:........X......./......x.X.....x.;closed:x..x..x.x..x..x.;rim:...x......x.....
    minimal|16|kick:X...X...X...X...;rim:..o....x..o..x../......x..o...x.o;closed:..x..ox...x.o.x.;clap:....o...........
    hardgroove|16|kick:X...X...X...X...;tomlow:..x..x.x..x..x.x;tomhigh:x..x...x.x..x...;ride:..x...x...x...x.;closed:xxxxxxxxxxxxxxxx
    speedgarage|16|kick:X...X...X...X...;snare:....X.......X..o;closed:..xx..xx..xx..xx;rim:...x..x..x.....x;open:..x...x...x...x.
    futuregarage|16|kick:X.........o...../X......o..x.....;snare:....X.......X...;rim:.o....x..o.x....;closed:..x..ox...x.o.x.
    halfdnb|16|kick:X.....x....x..../X..x......x.....;snare:........X.......;closed:x.xxx.x.x.xxx.xx;ride:x...x...x...x...
    riddim|16|kick:X.....x...x.....;snare:........X.......;closed:x...x...x...x...;rim:..x..x....x..x..
    bossa2|16|kick:x..xx..xx..xx..x;rim:..x..x...x..x.../x..x..x...x..x..;closed:oxoxoxoxoxoxoxox
    """
    static let beats: [String: Beat] = Dictionary(uniqueKeysWithValues: beatTable.split(separator: "\n").map { row in
        let c = row.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        let quiet = ["house", "deep", "techno", "trance", "lofi", "bossa", "swing", "waltz", "jazzwaltz", "onedrop", "steppers", "jersey", "baile", "footwork", "gqom", "gabber", "ebm", "minimal", "hardgroove", "speedgarage", "futuregarage", "grime", "house2", "techno2", "techno3", "swing2", "bossa2", "salsa2", "amapiano", "afrohouse", "techhouse", "salsa", "samba", "march"]
        return (c[0], Beat(steps: Int(c[1])!, lines: c[2].split(separator: ";").map { let p = $0.split(separator: ":"); return (String(p[0]), p[1].split(separator: "/").map(String.init)) }, fill: !quiet.contains(c[0])))
    })
    /// Where the Core Kits have these sounds, and what they are called on other racks.
    static let kitNotes: [(String, Int, String)] = [("kick", 36, #"kick|bass ?drum|\bbd\b"#), ("rim", 37, #"rim|stick|clave|block|cowbell"#), ("snare", 38, #"snare|\bsd\b|\bsn\b"#), ("clap", 39, #"clap|snap"#), ("tomlow", 41, #"tom.*(low|lo\b|floor)|(low|floor).*tom|conga.*low|tom"#),
        ("closed", 42, #"closed|\bch\b|\bhh\b|hat.*c|hi-?hat|hat|shaker"#), ("tommid", 45, #"tom.*mid|mid.*tom|conga|tom"#), ("open", 46, #"open|\boh\b"#), ("tomhigh", 48, #"tom.*hi|hi.*tom|bongo|tom"#), ("crash", 49, #"crash|cymbal"#), ("ride", 51, #"ride"#)]

    /// Sixteen steps (twelve when the style thinks in triplets). R/r root, 3 5 6 7 8 chord steps, a approach, n next root, - hold.
    static let basses: [String: String] = [
        "root": "R---------------", "offbeat": "..R-..R-..R-..R-", "octave": "R-8-R-8-R-8-R-8-", "eighth": "R-r-r-r-R-r-r-r-", "roll": "..rr..rr..rr..rr", "psy": ".rrr.rrr.rrr.rrr", "acid": "R.rr8.r.Rr.78.r.",
        "deep": "R--r....r-..5-r-", "tech": "R..r..r...8.r...", "ukg": "R-....r.8-....5-", "two": "R-------5-------", "walk": "R--3--5--a--", "tumbao": "......5-....n---", "bossa": "R-----5-5-----n-", "funk": "R..r..8.r..5r.7.", "reggae": "R--.r-.3.5-.r...",
        "808": "R------...r-----", "trap": "R-------..r--r--", "dnb": "R---------r---5-", "wobble": "R-------r---r---", "motown": "R--r5-8-R--r5-3-", "boogie": "R-r3-35-56-5", "twelve": "R-----r-r5--", "dembow": "R--r--r-R--r--r-", "log": "...R..r-..R-r-..",
        "afro": "R--.r--.r.5-r-..", "ballad": "R-----r-5-------", "boom": "R-----..r-.r....", "gallop": "R.rrR.rrR.rrR.rr", "soul": "R--...r-5-..7-..", "samba": "R--r5--5R--r5--5", "house": "R..r..r.....r-r.", "pump": "R.rrr.rrr.rrr.rr", "drive": "R--R--R-r-r-r-r-", "push": "R-r-r-r---r-r-n-", "funk2": "R.r...7.8..r.57.", "funk3": "R-.r..5.7.8...a.", "8082": "R-----..r-----a-", "dnb2": "R--r......r-5-8-", "octave2": "R.r8R.r8R.r8R.r8", "two2": "R---5---R---a---", "boogie2": "R-r3-r5-r6-5", "reggae2": "..r-R-..5-r-3-..",
        "tumbao2": "......3-....n---", "acid2": "RrR.8.rr7.R.r8r.", "chug": "R.r.R.rrR.r.r.rr", "log2": "..R-..r..R..r-5-", "baroque": "R-3-5-8-5-3-5-a-", "baroque2": "R-8-7-5-3-5-3-a-", "waltz": "R--", "neuro": "R.rr-.R..rr-R.5-", "riddim": "R-.R-.R-R-.R-.r-", "hoover": "R---r-R---r-8-r-", "donk": "..R...R...R...R.", "drill": "R------.r--8----"]
    /// x chord, X accent, b low root, - hold; or arp:kind:grid
    static let comps: [String: String] = [
        "hold": "x---------------", "offbeat": "..x-..x-..x-..x-", "piano": "x..x..x...x..x..", "stab": "..x..x....x..x..", "deep": "x--.....x-.x....", "quarter": "x--.x--.x--.x--.", "eighth": "X.x.x.x.X.x.x.x.", "skank": "..x...x...x...x.", "funk": "..x..x.x..x..xx.",
        "charleston": "x----x------", "bossa": "x--x--x---x--x--", "montuno": "x.xx.xx.x.xx.xx.", "half": "x-------x-------", "stride": "b---x---b---x---", "waltz": "bxx", "gate": "x.xx.xx.x.xx.xx.", "strum": "x---x-x---x-x-x-", "chug": "X.xxX.xxX.xxX.xx", "lofi": "x-----x---x-----",
        "power": "X-------x---x---", "twelve": "x..x..x..x..", "comp": "x----x--x---", "stab2": "x......x..x.....", "funk2": "x.x....x..x.x...", "gate2": "x..x..x..x..x.x.", "strum2": "x--x-xx-x--x-xx-", "chug2": "X.x.xxX.x.xxX.x.", "montuno2": "x-.x-.x-.x-.x-x-", "bossa2": "..x--x--x-..x-x-", "up": "arp:up:1/16", "updown": "arp:updown:1/8", "alberti": "arp:alberti:1/8", "broken": "arp:up:1/8", "pluck": "arp:updown:1/16"]

    /// id | German | English | names | bpm | meter | swing (16ths in percent, T = triplet eighths) | mode | progressions | drums | bass | chords | chords,bass,lead,pad | kit | melody density
    private static let styleTable = """
    pop|Pop|Pop||95-128|4/4|0|major|axis,axisvi,axisIV,doowop|pop|eighth|quarter|piano,ebass,lead,pad|707 Core Kit|m
    ballad|Ballade|Ballad|ballade,balladen,power ballad|60-85|4/4|0|major|axis,pachelbel,romantic|pop|ballad|updown|piano,ebass,violin,strings|707 Core Kit|l
    kpop|K-Pop|K-pop|k pop|100-135|4/4|0|major|royalroad,axisvi,twoofus|electro|funk|stab|epiano,subbass,lead,pad|707 Core Kit|h
    jpop|J-Pop|J-pop|j pop,anime|120-170|4/4|0|major|royalroad,pachelbel|rock|eighth|eighth|piano,ebass,lead,strings|707 Core Kit|h
    schlager|Schlager|Schlager|deutscher schlager|118-135|4/4|0|major|doowop,axis,three|disco|octave|offbeat|piano,ebass,lead,strings|707 Core Kit|m
    synthpop|Synthpop|Synth-pop|synth pop,80er,80s,new wave|105-130|4/4|0|minor|minorpop,epic|electro|eighth|gate|pad,subbass,lead,pad|606 Core Kit|m
    synthwave|Synthwave|Synthwave|retrowave,outrun|80-118|4/4|0|minor|synthwave,epic|pop|eighth|pluck|pluck,subbass,lead,pad|707 Core Kit|m
    house|House|House|house music|118-128|4/4|10|minor|house,deephouse|house|offbeat|piano|piano,subbass,lead,pad|909 Core Kit|s
    deephouse|Deep House|Deep house|deephouse|118-125|4/4|20|minor|deephouse,house|deep|deep|deep|epiano,subbass,lead,pad|909 Core Kit|s
    techhouse|Tech House|Tech house|techhouse|122-130|4/4|15|minor|drone,house|techhouse|tech|stab|pluck,subbass,pluck,pad|909 Core Kit|s
    prog|Progressive House|Progressive house|progressive|120-128|4/4|0|minor|epic,trance2|house|roll|gate|pluck,reese,lead,pad|909 Core Kit|m
    melodictechno|Melodic Techno|Melodic techno|melodischer techno|120-126|4/4|0|minor|dark,epic|techno|roll|pluck|pluck,reese,pluck,pad|909 Core Kit|m
    futurehouse|Future House|Future house|future bounce|124-130|4/4|0|minor|epic2,minorpop|house|tech|stab|pluck,reese,lead,pad|909 Core Kit|s
    frenchhouse|French House|French house|filter house|115-128|4/4|10|major|twoofus,neosoul|disco|funk|funk|epiano,ebass,lead,strings|909 Core Kit|s
    edm|EDM|EDM|big room,festival|125-130|4/4|0|minor|epic,trance2|house|offbeat|gate|pluck,reese,lead,pad|909 Core Kit|m
    techno|Techno|Techno||125-145|4/4|0|phrygian|drone,phryg|techno|roll|stab|pluck,subbass,pluck,pad|909 Core Kit|s
    acid|Acid|Acid|acid techno,acid house|122-138|4/4|0|minor|drone|techno|acid|hold|pad,acidbass,acidbass,pad|909 Core Kit|h
    hardtechno|Hard Techno|Hard techno|hardtechno|140-160|4/4|0|phrygian|drone,phryg|hard|roll|hold|pad,reese,pluck,pad|909 Core Kit|s
    trance|Trance|Trance|uplifting trance|130-142|4/4|0|minor|trance,trance2,epic|trance|roll|gate|pluck,subbass,lead,strings|909 Core Kit|m
    psytrance|Psytrance|Psytrance|psy trance|138-148|4/4|0|phrygiandominant|drone,phryg|trance|psy|hold|pad,acidbass,pluck,pad|909 Core Kit|h
    hardstyle|Hardstyle|Hardstyle||145-160|4/4|0|minor|epic,trance2|hard|offbeat|gate|pluck,reese,lead,strings|909 Core Kit|m
    chicago|Chicago House|Chicago house|chicago house,jackin house|120-128|4/4|15|minor|house,twochord|house2|house|piano|piano,subbass,organ,strings|909 Core Kit|s
    soulfulhouse|Soulful House|Soulful house|vocal house,gospel house|120-126|4/4|20|major|neosoul,gospelturn,slowjam,neo2|deep|deep|deep|epiano,ebass,soprano,strings|909 Core Kit|m
    tropical|Tropical House|Tropical house|melodic house,tropical|100-115|4/4|0|major|axisvi,axisIV|house|deep|offbeat|marimba,subbass,panflute,pad|909 Core Kit|s
    basshouse|Bass House|Bass house|basshouse|124-130|4/4|0|phrygian|phryg,drone|speedgarage|tech|stab|pluck,reese,lead,pad|909 Core Kit|s
    slaphouse|Slap House|Slap house|brazilian bass,car music|118-126|4/4|0|minor|epic,minorpop|house|donk|gate|pluck,reese,pluck,pad|909 Core Kit|m
    lofihouse|Lo-Fi House|Lo-fi house|lo fi house,outsider house|115-125|4/4|30|minor|deephouse,twochord|deep|deep|lofi|epiano,subbass,vibraphone,pad|707 Core Kit|m
    microhouse|Microhouse|Microhouse|micro house,romanian minimal|122-128|4/4|20|dorian|drone,vampm|minimal|tech|stab|pluck,subbass,kalimba,pad|606 Core Kit|s
    electrohouse|Electro House|Electro house|complextro|126-130|4/4|0|minor|epic2,trance2|house|roll|gate|lead,reese,lead,pad|909 Core Kit|s
    detroit|Detroit Techno|Detroit techno|detroit|125-135|4/4|0|dorian|vampm,rnbfall|techno3|tech|stab|pad,subbass,strings,pad|909 Core Kit|s
    dubtechno|Dub Techno|Dub techno|dubtechno|115-128|4/4|10|dorian|dubvamp,twochord|minimal|deep|stab2|pad,subbass,pluck,pad|909 Core Kit|l
    minimaltechno|Minimal Techno|Minimal techno|minimal,minimaltechno|122-130|4/4|0|phrygian|drone|minimal|tech|stab|pluck,subbass,pluck,pad|606 Core Kit|s
    peaktime|Peak-Time-Techno|Peak time techno|peak time techno,peaktime techno|130-140|4/4|0|phrygian|phryg,dark|techno|pump|stab|pluck,reese,lead,pad|909 Core Kit|s
    industrial|Industrial Techno|Industrial techno|industrial|135-150|4/4|0|locrian|drone|hard|pump|hold|pad,reese,pluck,pad|909 Core Kit|s
    schranz|Schranz|Schranz||145-165|4/4|0|phrygian|drone|hardgroove|psy|hold|pad,subbass,pluck,pad|909 Core Kit|s
    hardgroove|Hardgroove|Hardgroove|hard groove,tribal techno,tribal|132-145|4/4|0|dorian|drone,vampm|hardgroove|tech|stab|pluck,subbass,pluck,pad|909 Core Kit|s
    ebm|EBM|EBM|electronic body music,darkwave,dark electro|110-135|4/4|0|minor|dark,phryg|ebm|pump|gate|pad,reese,lead,pad|707 Core Kit|s
    electroclash|Electroclash|Electroclash||118-130|4/4|0|minor|drone,minorpop|ebm|octave|stab|pluck,subbass,lead,pad|606 Core Kit|s
    eurodance|Eurodance|Eurodance|euro dance,90s dance,90er dance|130-145|4/4|0|minor|epic,trance,minorpop|trance|offbeat|piano|piano,subbass,lead,strings|909 Core Kit|m
    italo|Italo Disco|Italo disco|italo|110-125|4/4|0|minor|epic,circlem,minorpop|disco2|octave|gate|pad,subbass,lead,strings|707 Core Kit|m
    nudisco|Nu Disco|Nu disco|nu disco|112-124|4/4|10|dorian|vampm,rnbflat,slowjam|disco2|funk2|funk|epiano,ebass,lead,strings|909 Core Kit|s
    vocaltrance|Vocal Trance|Vocal trance|euphoric trance|132-140|4/4|0|major|axisvi,royalroad,sensitive|trance|roll|updown|piano,subbass,lead,strings|909 Core Kit|m
    progtrance|Progressive Trance|Progressive trance|prog trance|128-136|4/4|0|minor|trance,dark|trance|pump|pluck|pluck,subbass,pluck,pad|909 Core Kit|m
    goa|Goa|Goa|goa trance|138-148|4/4|0|phrygiandominant|phryg,drone|trance|psy|pluck|pluck,acidbass,acidbass,strings|909 Core Kit|x
    darkpsy|Darkpsy|Darkpsy|dark psy,hi tech psy,hitech|148-190|4/4|0|locrian|drone|trance|psy|hold|pad,acidbass,pluck,pad|909 Core Kit|x
    gabber|Gabber|Gabber|hardcore,hardcore techno|160-190|4/4|0|phrygian|phryg,drone|gabber|hoover|hold|lead,reese,lead,strings|909 Core Kit|s
    happyhardcore|Happy Hardcore|Happy hardcore|uk hardcore|160-180|4/4|0|major|axis,axisvi,royalroad|gabber|donk|piano|piano,subbass,lead,strings|909 Core Kit|h
    frenchcore|Frenchcore|Frenchcore|french core|180-210|4/4|0|minor|epic,trance2|gabber|donk|hold|strings,reese,lead,strings|909 Core Kit|m
    breakcore|Breakcore|Breakcore||160-220|4/4|0|minor|dark,deceptivem|breakcore|dnb2|hold|pad,reese,bells,strings|909 Core Kit|x
    bigbeat|Big Beat|Big beat|big beat|110-135|4/4|0|mixolydian|funksharp,mixo|breaks|funk2|stab|organ,ebass,lead,brass|909 Core Kit|s
    liquid|Liquid Drum & Bass|Liquid drum & bass|liquid,liquid dnb,liquid drum and bass|170-176|4/4|0|major|slowjam,neo2,rnb90,royalroad|dnb2|dnb2|lofi|epiano,subbass,soprano,strings|909 Core Kit|m
    neurofunk|Neurofunk|Neurofunk|neuro,techstep|172-178|4/4|0|phrygian|phryg,drone|dnb3|neuro|hold|pad,reese,pluck,pad|909 Core Kit|s
    jumpup|Jump-Up|Jump-up|jump up,jump up dnb|172-178|4/4|0|minor|drone,dark|dnb|neuro|stab|pluck,reese,pluck,pad|909 Core Kit|s
    halftimednb|Halftime D&B|Halftime D&B|halftime,halftime dnb,half time|165-175|4/4|0|minor|dark,dubvamp|halfdnb|808|hold|pad,reese,bells,pad|808 Core Kit|l
    brostep|Brostep|Brostep|heavy dubstep|140-150|4/4|0|phrygian|phryg,dark|dubstep2|riddim|gate|lead,reese,lead,strings|808 Core Kit|s
    riddim|Riddim|Riddim|riddim dubstep|140-150|4/4|0|phrygian|drone|riddim|riddim|hold|pad,reese,pluck,pad|808 Core Kit|s
    melodicdubstep|Melodic Dubstep|Melodic dubstep|colour bass,color bass|140-150|4/4|0|major|axisvi,royalroad,sensitive|dubstep|808|gate|piano,reese,lead,strings|808 Core Kit|m
    grime|Grime|Grime||138-142|4/4|0|phrygian|phryg,drone|grime|wobble|stab|strings,reese,pluck,pad|808 Core Kit|s
    bassline|Bassline House|Bassline house|bassline house,4x4 garage|135-142|4/4|20|minor|house,twochord|speedgarage|tech|stab|epiano,reese,pluck,pad|909 Core Kit|s
    speedgarage|Speed Garage|Speed garage||130-138|4/4|25|minor|house,deephouse|speedgarage|ukg|stab|organ,reese,pluck,pad|909 Core Kit|s
    futuregarage|Future Garage|Future garage|post dubstep|128-138|4/4|30|minor|rnbdark,twochord,line|futuregarage|deep|half|epiano,subbass,soprano,pad|606 Core Kit|l
    footwork|Footwork|Footwork|juke,chicago footwork|155-165|4/4|0|dorian|twochord,vampm|footwork|8082|stab|epiano,bass808,epiano,pad|808 Core Kit|s
    jersey|Jersey Club|Jersey club|baltimore club,jersey|130-145|4/4|0|minor|rnbdark,rnbflat|jersey|8082|gate|pluck,bass808,lead,pad|808 Core Kit|s
    baile|Baile Funk|Baile funk|funk carioca,brazilian funk,funk brasileiro|125-150|4/4|0|phrygian|drone,phryg|baile|8082|hold|pad,bass808,pluck,brass|808 Core Kit|s
    gqom|Gqom|Gqom|kuduro|122-130|4/4|0|phrygian|drone|gqom|log2|hold|pad,subbass,marimba,strings|909 Core Kit|s
    moombahton|Moombahton|Moombahton||105-115|4/4|0|minor|reggaeton,phryg|dembow2|drive|gate|pluck,reese,lead,pad|808 Core Kit|s
    trapedm|EDM-Trap|EDM trap|edm trap,hybrid trap,festival trap|138-150|4/4|0|phrygian|phryg,trap|trap2|8082|gate|brass,bass808,lead,strings|808 Core Kit|s
    hyperpop|Hyperpop|Hyperpop|pc music|130-170|4/4|0|major|royalroad,axisIV|trap3|8082|gate|pluck,bass808,lead,pad|808 Core Kit|h
    glitchhop|Glitch Hop|Glitch hop|neurohop|85-115|4/4|30|dorian|vampm,funkm|boombap3|funk2|funk|epiano,reese,lead,brass|808 Core Kit|s
    darkambient|Dark Ambient|Dark ambient|drone ambient|40-80|4/4|0|phrygian|phryg,drone|none|root|hold|pad,subbass,cello,strings|808 Core Kit|l
    psychill|Psychill|Psychill|psybient,psydub|80-110|4/4|0|phrygiandominant|drone,phryg|steppers|deep|pluck|pluck,subbass,panflute,pad|808 Core Kit|m
    vaporwave|Vaporwave|Vaporwave|vapor wave|60-90|4/4|20|major|quietstorm,rnb90,slowjam|halftime|soul|half|epiano,ebass,altosax,pad|707 Core Kit|l
    chillwave|Chillwave|Chillwave|chill wave|85-110|4/4|0|major|ambient,soulclimb|pop2|soul|gate|pad,subbass,lead,pad|707 Core Kit|m
    disco|Disco|Disco||110-128|4/4|0|minor|circlem,house,epic|disco|octave|funk|epiano,ebass,strings,strings|707 Core Kit|m
    garage|UK Garage|UK garage|2 step,2step,garage,ukg|128-135|4/4|45|minor|deephouse,house|garage|ukg|stab|epiano,subbass,pluck,pad|909 Core Kit|s
    breakbeat|Breakbeat|Breakbeat|breaks|120-140|4/4|10|minor|vampm,rock|breaks|funk|stab|epiano,ebass,lead,pad|909 Core Kit|s
    electro|Electro|Electro|electro funk|115-135|4/4|0|minor|drone,phryg|electro|acid|stab|pluck,subbass,lead,pad|808 Core Kit|s
    dnb|Drum & Bass|Drum & bass|drum and bass,drum und bass,drum bass,drum & bass,dnb,d n b|170-178|4/4|0|minor|deephouse,epic|dnb|dnb|hold|epiano,reese,lead,pad|909 Core Kit|m
    jungle|Jungle|Jungle|jungle music|160-172|4/4|0|minor|deephouse,vampm|jungle|dnb|hold|pad,subbass,epiano,pad|909 Core Kit|s
    dubstep|Dubstep|Dubstep||138-145|4/4|0|minor|dark,phryg|dubstep|wobble|hold|pad,reese,lead,pad|808 Core Kit|m
    futurebass|Future Bass|Future bass|kawaii bass|130-160|4/4|0|major|royalroad,twoofus|trap|808|gate|pluck,bass808,lead,pad|808 Core Kit|h
    idm|IDM|IDM|glitch,braindance|90-150|4/4|0|dorian|vampm,ambient|breaks|acid|pluck|pluck,subbass,bells,pad|606 Core Kit|h
    ambient|Ambient|Ambient|drone musik,meditation,chillout,entspannungsmusik|50-90|4/4|0|lydian|ambient,lydian|none|root|hold|pad,subbass,piano,strings|808 Core Kit|l
    triphop|Trip-Hop|Trip-hop|trip hop,downtempo|75-98|4/4|25|minor|line,vampm,dark|boombap|soul|half|epiano,ebass,trumpet,strings|909 Core Kit|l
    lofi|Lo-Fi|Lo-fi|lo fi,lofi,lofi hip hop,chillhop|70-92|4/4|50|major|lofi,1625,251|lofi|soul|lofi|epiano,upright,vibraphone,pad|808 Core Kit|m
    boombap|Boom Bap|Boom bap|boom bap,oldschool hip hop,old school hip hop,golden era,hip hop,hiphop,rap|84-98|4/4|40|minor|line,vampm,autumn|boombap|boom|half|piano,ebass,epiano,strings|909 Core Kit|m
    trap|Trap|Trap|southern hip hop,atlanta|130-160|4/4|0|harmonicminor|trap,dark|trap|trap|half|bells,bass808,flute,pad|808 Core Kit|m
    drill|Drill|Drill|uk drill,ny drill|138-146|4/4|0|harmonicminor|drill,trap|drill|drill|half|piano,bass808,bells,strings|808 Core Kit|m
    phonk|Phonk|Phonk|drift phonk|120-160|4/4|0|phrygian|phryg,drone|phonk|808|hold|pad,bass808,bells,pad|808 Core Kit|s
    rnb|R&B|R&B|r n b,rnb,r and b,r & b,contemporary rnb,trap soul|60-100|4/4|30|minor|deephouse,vampm|halftime|soul|lofi|epiano,bass808,lead,pad|808 Core Kit|m
    neosoul|Neo Soul|Neo soul|neosoul|65-98|4/4|45|major|neosoul,lofi,twoofus|lofi|soul|lofi|epiano,ebass,epiano,pad|808 Core Kit|h
    soul|Soul|Soul|60s soul|70-115|4/4|0|major|soul,doowop|soul|soul|quarter|organ,ebass,tenorsax,strings|707 Core Kit|m
    motown|Motown|Motown|northern soul|100-130|4/4|0|major|doowop,soul|motown|motown|offbeat|piano,ebass,violin,strings|707 Core Kit|m
    gospel|Gospel|Gospel||65-120|4/4|T|major|gospel,soul|twelve|twelve|twelve|organ,ebass,soprano,organ|707 Core Kit|m
    funk|Funk|Funk|p funk,funky|95-118|4/4|10|mixolydian|funk,vampm|funk|funk|funk|epiano,slapbass,altosax,brass|707 Core Kit|s
    blues|Blues|Blues|chicago blues|60-125|4/4|T|majorblues|blues12,eightbar|shuffle|boogie|comp|piano,ebass,guitar,organ|707 Core Kit|m
    rocknroll|Rock ’n’ Roll|Rock ’n’ roll|rock n roll,rock and roll,rock 'n' roll,rockabilly,boogie woogie,boogie|140-190|4/4|T|major|blues12,doowop|shuffle|boogie|twelve|piano,upright,tenorsax,guitar|707 Core Kit|h
    jazz|Jazz|Jazz|swing,mainstream jazz,cool jazz|100-200|4/4|T|major|251,1625,rhythm,circle|swing|walk|charleston|piano,upright,altosax,vibraphone|707 Core Kit|h
    bebop|Bebop|Bebop|hard bop|180-280|4/4|T|major|rhythm,jazzblues,bird,coltrane|swing|walk|comp|piano,upright,altosax,trumpet|707 Core Kit|x
    jazzballad|Jazz-Ballade|Jazz ballad|jazz ballade,jazzballade|50-75|4/4|T|major|circle,1625,backdoor|none|two|half|piano,upright,tenorsax,strings|707 Core Kit|l
    modaljazz|Modaler Jazz|Modal jazz|modal jazz|110-180|4/4|T|dorian|vampm|swing|walk|charleston|piano,upright,trumpet,tenorsax|707 Core Kit|m
    gypsyjazz|Gypsy Jazz|Gypsy jazz|jazz manouche,sinti jazz,manouche|140-240|4/4|T|harmonicminor|minor4,251m|none|two|twelve|guitar,upright,violin,guitar|707 Core Kit|h
    jazzwaltz|Jazz-Walzer|Jazz waltz|jazz walzer,jazzwalzer|110-180|3/4|T|major|1625,circle|jazzwaltz|waltz|hold|piano,upright,flute,vibraphone|707 Core Kit|m
    fusion|Fusion|Fusion|jazz rock,jazzrock|95-140|4/4|0|dorian|vampm,neosoul|funk|funk|stab|epiano,slapbass,lead,brass|707 Core Kit|x
    ragtime|Ragtime|Ragtime|stride|80-110|4/4|0|major|ragtime,circle|none|two|stride|piano,tuba,piano,clarinet|707 Core Kit|s
    dixieland|Dixieland|Dixieland|new orleans jazz|130-220|4/4|T|major|ragtime,blues12|shuffle|two|twelve|banjo,tuba,trumpet,clarinet|707 Core Kit|h
    bossa|Bossa Nova|Bossa nova|bossa|110-145|4/4|0|major|bossa,251,1625|bossa|bossa|bossa|nylon,upright,flute,strings|606 Core Kit|m
    samba|Samba|Samba||90-120|4/4|0|major|bossa,1625|samba|samba|montuno|nylon,ebass,flute,brass|606 Core Kit|s
    salsa|Salsa|Salsa|son cubano,son|85-110|4/4|0|minor|salsa,montuno|salsa|tumbao|montuno|piano,upright,trumpet,brass|606 Core Kit|s
    chacha|Cha-Cha-Cha|Cha-cha-cha|cha cha cha,cha cha|110-128|4/4|0|minor|salsa,montuno|chacha|tumbao|offbeat|piano,upright,flute,strings|606 Core Kit|m
    tango|Tango|Tango|tango argentino|110-132|4/4|0|harmonicminor|classicm,minor4|none|eighth|quarter|accordion,upright,violin,strings|707 Core Kit|m
    reggaeton|Reggaeton|Reggaeton|dembow,latin pop|88-100|4/4|0|minor|reggaeton,epic|dembow|dembow|half|pluck,bass808,lead,pad|808 Core Kit|s
    dancehall|Dancehall|Dancehall||90-110|4/4|0|minor|reggaem,epic|dancehall|dembow|skank|pluck,bass808,lead,pad|808 Core Kit|s
    reggae|Reggae|Reggae|roots reggae,one drop|68-90|4/4|T|major|reggae,ska|onedrop|reggae|skank|organ,ebass,trumpet,brass|707 Core Kit|m
    dub|Dub|Dub||65-85|4/4|0|minor|reggaem|onedrop|reggae|skank|organ,subbass,panflute,pad|707 Core Kit|l
    ska|Ska|Ska|ska punk|120-170|4/4|0|major|ska,doowop|ska|two|skank|guitar,ebass,trumpet,brass|707 Core Kit|m
    afrobeat|Afrobeat|Afrobeat|afro beat|95-125|4/4|0|dorian|vampm,afro|afrobeat|afro|funk|epiano,ebass,tenorsax,brass|707 Core Kit|s
    afrobeats|Afrobeats|Afrobeats|afro pop,afropop,naija|95-115|4/4|10|major|axisvi,axisIV|afrobeat|dembow|skank|guitar,subbass,marimba,pad|808 Core Kit|s
    afrohouse|Afro House|Afro house|organic house|118-124|4/4|10|minor|afro,drone|afrohouse|afro|stab|kalimba,subbass,marimba,pad|909 Core Kit|s
    amapiano|Amapiano|Amapiano|log drum|108-116|4/4|20|minor|deephouse,afro|amapiano|log|deep|epiano,subbass,flute,pad|909 Core Kit|m
    rock|Rock|Rock|classic rock,indie,indie rock,alternative|100-145|4/4|0|major|mixo,axis,three|rock|eighth|power|eguitar,ebass,leadguitar,organ|707 Core Kit|m
    hardrock|Hard Rock|Hard rock|hardrock,stoner rock|90-135|4/4|0|minor|rock,vampm|hardrock|eighth|power|eguitar,ebass,leadguitar,organ|707 Core Kit|m
    metal|Metal|Metal|heavy metal,thrash metal,metalcore|110-190|4/4|0|phrygian|metal,rock|metal|gallop|chug|eguitar,ebass,leadguitar,strings|707 Core Kit|h
    deathmetal|Death Metal|Death metal|black metal,extreme metal|160-240|4/4|0|phrygian|metal|blast|psy|chug|eguitar,ebass,leadguitar,strings|707 Core Kit|x
    punk|Punk|Punk|punkrock,punk rock,pop punk|150-200|4/4|0|major|punk,axis|punk|eighth|eighth|eguitar,ebass,leadguitar,organ|707 Core Kit|m
    grunge|Grunge|Grunge||90-130|4/4|0|major|grunge|rock|eighth|power|eguitar,ebass,leadguitar,cello|707 Core Kit|m
    postrock|Post-Rock|Post-rock|post rock,shoegaze|80-130|4/4|0|major|ambient,sensitive|halftime|eighth|updown|eguitar,ebass,glockenspiel,strings|707 Core Kit|l
    country|Country|Country|nashville|90-140|4/4|0|major|country,folk|country|two|stride|guitar,ebass,violin,organ|707 Core Kit|m
    bluegrass|Bluegrass|Bluegrass||120-170|4/4|0|major|country,three|train|two|up|banjo,upright,violin,guitar|707 Core Kit|x
    folk|Folk|Folk|singer songwriter,akustisch,acoustic|80-125|4/4|0|major|folk,axis|none|two|strum|guitar,upright,flute,cello|707 Core Kit|m
    celtic|Keltisch|Celtic|irisch,irish,keltische musik|95-130|4/4|0|dorian|celtic|none|two|strum|guitar,cello,violin,flute|707 Core Kit|h
    flamenco|Flamenco|Flamenco|spanische musik,rumba flamenca|90-140|4/4|0|phrygian|flamenco|none|two|strum|nylon,upright,nylon,strings|606 Core Kit|h
    klezmer|Klezmer|Klezmer||100-160|4/4|0|phrygiandominant|drone|country|two|stride|accordion,upright,clarinet,violin|707 Core Kit|h
    balkan|Balkan|Balkan|balkan brass|110-160|7/8|0|phrygiandominant|drone|seven|root|hold|accordion,tuba,trumpet,brass|707 Core Kit|h
    arabic|Orientalisch|Middle Eastern|arabische musik,orientalische musik,middle eastern|80-125|4/4|0|doubleharmonic|drone|dembow|root|hold|strings,upright,oboe,strings|606 Core Kit|h
    indian|Indisch|Indian|indische musik,raga|70-120|4/4|0|purvi|drone|none|root|hold|pad,cello,sitar,strings|606 Core Kit|h
    eastasian|Ostasiatisch|East Asian|asiatisch,japanische musik,chinesische musik,asian|60-100|4/4|0|hirajoshi|drone|none|root|broken|koto,cello,panflute,strings|606 Core Kit|l
    waltz|Walzer|Waltz|wiener walzer,viennese waltz|90-190|3/4|0|major|waltz,classic|waltz|waltz|waltz|piano,doublebass,violin,strings|707 Core Kit|m
    march|Marsch|March|marschmusik|100-125|4/4|0|major|march,classic|march|two|offbeat|brass,tuba,trumpet,horn|707 Core Kit|m
    polka|Polka|Polka|volksmusik|110-130|4/4|0|major|march,three|country|two|stride|accordion,tuba,clarinet,brass|707 Core Kit|h
    baroque|Barock|Baroque|barockmusik,bach|60-120|4/4|0|harmonicminor|baroque,circlem,classicm,folia|none|baroque|up|harpsichord,cello,violin,strings|707 Core Kit|h
    classical|Klassik|Classical|wiener klassik,klassische musik,klassisch,mozart|60-140|4/4|0|major|classic,circle,pachelbel|none|two|alberti|piano,cello,violin,strings|707 Core Kit|m
    romantic|Romantik|Romantic|romantische musik,chopin|50-110|4/4|0|major|romantic,classic|none|ballad|updown|piano,cello,violin,strings|707 Core Kit|m
    renaissance|Renaissance|Renaissance|mittelalter,medieval,mittelalterlich|70-120|4/4|0|dorian|celtic|none|root|broken|harp,cello,recorder,strings|707 Core Kit|m
    impressionism|Impressionismus|Impressionism|impressionistisch,debussy|45-90|4/4|0|lydian|lydian,ambient|none|root|updown|piano,cello,flute,harp|707 Core Kit|l
    minimalism|Minimal Music|Minimalism|minimalismus,minimalistisch|90-150|4/4|0|major|sensitive,axisIV|none|root|broken|marimba,cello,vibraphone,strings|707 Core Kit|s
    cinematic|Filmmusik|Cinematic|filmisch,film,soundtrack,film score,score|60-110|4/4|0|minor|cinematic,epic,minorpop|epic|ballad|hold|strings,doublebass,horn,pad|707 Core Kit|l
    epic|Epische Filmmusik|Epic trailer|episch,trailer,trailermusik,epic,epische musik|80-140|4/4|0|minor|epic,epic2,rock|epic|eighth|eighth|strings,doublebass,horn,soprano|707 Core Kit|l
    horror|Horror|Horror|gruselmusik,horrormusik|50-90|4/4|0|wholehalf|drone|none|root|hold|strings,doublebass,celesta,pad|707 Core Kit|l
    videogame|Videospiel|Video game|chiptune,8 bit,8bit,game music,videospielmusik|110-160|4/4|0|major|heroic,royalroad|electro|octave|up|pluck,subbass,lead,pad|606 Core Kit|h
    fivefour|5/4-Jazz|5/4 jazz|5 4 jazz,5/4 takt|130-180|5/4|T|minor|house|five|root|hold|piano,upright,altosax,vibraphone|707 Core Kit|m
    sixeight|6/8-Ballade|6/8 ballad|6 8 ballade,6/8 takt,sechsachtel|50-90|6/8|0|major|doowop,axis|six|root|hold|piano,ebass,violin,strings|707 Core Kit|m
    """
    static let all: [Style] = styleTable.split(separator: "\n").map { row in
        let c = row.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        let bpm = c[4].split(separator: "-").map { Int($0)! }
        let own = [c[1], c[2]].map { $0.lowercased().replacingOccurrences(of: "[-–]", with: " ", options: .regularExpression) }
        func list(_ s: String) -> [String] { s.split(separator: ",").map(String.init) }
        return Style(id: c[0], de: c[1], en: c[2], aliases: Array(Set(own + list(c[3]))), bpm: bpm[0]...bpm[1], meter: c[5], swing: c[6], mode: c[7], progressions: list(c[8]) + (more[c[0]] ?? []).filter { !list(c[8]).contains($0) }, drums: c[9], bass: c[10], comp: c[11], seats: list(c[12]), kit: c[13], density: c[14])
    }
    /// Further progressions players of the style use; versions and sections draw on them.
    static let more: [String: [String]] = ["gospel": ["minorplagal", "toiv", "gospelwalk", "gospelturn", "gospel736", "gospelplagal", "shout", "gospelblues", "hymn", "dimpass"], "soul": ["soulclimb", "soulline", "southern", "philly"], "motown": ["soulclimb", "philly", "axis"], "rnb": ["rnbdark", "rnbfall", "rnbflat", "gfunk", "boomjazz"], "neosoul": ["neo1", "neo2", "neo3", "gospelturn", "quietstorm", "ladybird"], "funk": ["funksharp", "funkm", "pfunk", "funkturn"], "blues": ["blues12q", "slowblues", "blues16", "gospelblues", "turndown"], "rocknroll": ["blues12q", "jumpblues"], "jazz": ["pot", "longcadence", "dogleg", "toiv", "rainy", "nightday", "starlight", "overrun", "foggy", "ladybird", "chromaturn", "dimpass", "lydiandom", "backdoor", "sharpfour", "bridge2", "minorturn"], "bebop": ["longcadence", "twogoes", "dropback", "ladybird", "chromaturn", "bridge1", "bridge2", "tritonesub"], "jazzballad": ["sharpfour", "dimpass", "lydiandom"], "modaljazz": ["sowhat"], "bossa": ["lydiandom", "dimpass", "sharpfour", "bossam"], "boombap": ["boomjazz", "twochord", "gfunk", "251m", "worksong"], "lofi": ["neo1", "rnb90", "slowjam", "dimpass"], "trap": ["twochord", "rnbflat"], "triphop": ["twochord", "chromlament", "rnbdark"], "deephouse": ["rnbdark", "twochord", "rnbfall"], "house": ["twochord", "rnbfall", "gfunk"], "frenchhouse": ["slowjam", "rnb90", "philly"], "garage": ["rnbdark", "rnbfall"], "disco": ["rnbflat", "twochord"], "fusion": ["funkm", "neo4"], "amapiano": ["rnbdark", "twochord"], "afrobeats": ["highlife", "soukous", "mbaqanga"], "afrobeat": ["dubvamp", "funkm"], "dub": ["dubvamp"], "reggae": ["three", "highlife"], "ragtime": ["bridge2", "dimpass"], "dixieland": ["blues12q", "bridge2"], "gypsyjazz": ["minorturn", "bossam"], "classical": ["deceptive", "cad64", "halfcad", "prinner", "fonte", "monte", "galant", "octaverule", "chorale", "pedal", "neapol", "deceptivem"], "romantic": ["schubert", "mediant", "thirds", "octaverule", "pedal", "neapol", "german6", "dimchain", "mediantm"], "baroque": ["chaconne", "neapol", "phrygcad", "chromlament", "romanesca", "passamezzo", "relative", "german6", "picardy"], "renaissance": ["dorianvocal", "passamezzo"], "waltz": ["deceptive", "cad64", "fonte"], "march": ["cad64", "chorale", "fonte"], "cinematic": ["mediantm", "chromlament", "neapol", "phrygcad", "relative"], "epic": ["mediantm", "neapol", "dompedal"], "impressionism": ["mediant"], "ballad": ["soulline", "galant", "mediant"], "pop": ["three", "sensitive", "soulclimb", "pachelbel"], "country": ["axis", "soulline"], "folk": ["axisIV", "pachelbel"], "minimalism": ["axis", "mediant"], "tango": ["chromlament", "neapol", "deceptivem"], "polka": ["fonte", "cad64"], "schlager": ["fonte", "axisvi", "thirds"]]
    static func get(_ id: String) -> Style { all.first { $0.id == id }! }
}
