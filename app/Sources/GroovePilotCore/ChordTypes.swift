import Foundation

extension Theory {
    /// symbol | semitones above the root | other spellings. After the chord list of Tonal (MIT licence, see docs/THIRD-PARTY.md).
    private static let kindTable = """
    |0 4 7|M ^ maj
    m|0 3 7|min -
    5|0 7|
    dim|0 3 6|° o
    aug|0 4 8|+ +5 ^#5
    sus2|0 2 7|
    sus4|0 5 7|sus
    6|0 4 7 9|add6 add13 M6
    m6|0 3 7 9|-6
    7|0 4 7 10|dom
    maj7|0 4 7 11|Δ Δ7 ma7 M7 Maj7 ^7
    m7|0 3 7 10|min7 mi7 -7
    mmaj7|0 3 7 11|mMaj7 m/ma7 m/maj7 mM7 m/M7 -Δ7 mΔ -^7 -maj7
    dim7|0 3 6 9|°7 o7
    m7b5|0 3 6 10|ø ø7 -7b5 h7 h
    7sus4|0 5 7 10|7sus
    aug7|0 4 8 10|7#5 +7 7+ 7aug
    augmaj7|0 4 8 11|M7b6 ^7b6 maj7#5 maj7+5 +maj7 ^7#5
    add9|0 4 7 14|Madd9 2 add2
    madd9|0 3 7 14|madd2 -add9 -add2
    9|0 4 7 10 14|
    maj9|0 4 7 11 14|Δ9 ma9 M9 Maj9 ^9
    m9|0 3 7 10 14|-9
    m11|0 3 7 10 14 17|-11
    7b9|0 4 7 10 13|
    7#9|0 4 7 10 15|
    7#11|0 4 7 10 18|7#4
    maj7#11|0 4 7 11 18|maj#4 Δ#4 Δ#11 M7#11 ^7#11 maj#11
    6/9|0 4 7 9 14|6add9 69 M69
    13|0 4 7 10 14 21|
    7b5|0 4 6 10|
    9sus4|0 5 7 10 14|9sus
    maj11|0 4 7 11 14 17|Maj11 M11 Δ11 ma11 ^11
    maj13|0 4 7 11 14 21|Δ13 ma13 M13 Maj13 ^13
    maj7#9|0 4 7 11 15|M7#9 Δ#9 ^7#9
    mmaj9|0 3 7 11 14|mM9 mMaj9 -^9
    m13|0 3 7 10 14 21|-13
    mmaj11|0 3 7 11 14 17|mMaj11 mM11 -^11
    mmaj13|0 3 7 11 14 21|mMaj13 mM13 -^13
    mb6|0 3 7 8|-b6
    m7b6|0 3 7 8 10|-7b6
    m9b6|0 3 7 8 10 14|-9b6
    alt7|0 4 10 13|
    11|0 7 10 14 17|
    7b9sus4|0 5 7 10 13|b9sus phryg 7b9sus 7susb9
    m#5|0 3 8|-#5 m+
    maj9#11|0 4 7 11 14 18|Δ9#11 ^9#11
    sus24|0 2 5 7|sus4add9
    maj9#5|0 4 8 11 14|Maj9#5
    7alt|0 4 8 10 15|7#5#9 7#9#5
    9#5|0 4 8 10 14|9+
    9#5#11|0 4 8 10 14 18|
    7#5b9|0 4 8 10 13|7b9#5
    7#5b9#11|0 4 8 10 13 18|
    augadd#9|0 4 8 15|+add#9
    augadd9|0 4 8 14|M#5add9 +add9
    6#11|0 4 7 9 18|M6#11
    maj7add13|0 4 7 9 11 14|M7add13
    6/9#11|0 4 7 9 14 18|69#11
    m6/9|0 3 7 9 14|m69 -69
    7b6|0 4 7 8 10|
    maj7#9#11|0 4 7 11 15 18|
    maj13#11|0 4 7 11 14 18 21|M13#11 M13+4 M13#4 ^13#11
    maj7b9|0 4 7 11 13|M7b9
    7#11b13|0 4 7 10 18 20|
    7add6|0 4 7 10 21|67 7add13
    7#9#11|0 4 7 10 15 18|
    13#9#11|0 4 7 10 15 18 21|
    7#9#11b13|0 4 7 10 15 18 20|
    13#9|0 4 7 10 15 21|
    7#9b13|0 4 7 10 15 20|
    9#11|0 4 7 10 14 18|9+4 9#4
    13#11|0 4 7 10 14 18 21|13+4 13#4
    9#11b13|0 4 7 10 14 18 20|
    7b9#11|0 4 7 10 13 18|
    13b9#11|0 4 7 10 13 18 21|
    7b9b13#11|0 4 7 10 13 18 20|7b9#11b13
    13b9|0 4 7 10 13 21|
    7b9b13|0 4 7 10 13 20|
    7b9#9|0 4 7 10 13 15|
    add4|0 4 5 7|Madd4
    7susadd3|0 4 5 7 10|7sus4add3
    addb9|0 4 7 13|Maddb9
    Mb5|0 4 6|
    13b5|0 4 6 9 10 14|
    maj7b5|0 4 6 11|M7b5 ^7b5
    maj9b5|0 4 6 11 14|M9b5
    9b5|0 4 6 10 14|
    7no5|0 4 10|
    7b13|0 4 10 20|
    9no5|0 4 10 14|
    13no5|0 4 10 14 21|
    9b13|0 4 10 14 20|
    madd4|0 3 5 7|-add4
    mmaj7b6|0 3 7 8 11|mMaj7b6
    mmaj9b6|0 3 7 8 11 14|mMaj9b6
    m7add11|0 3 7 10 17|m7add4
    dim7maj7|0 3 6 9 11|o7M7
    dimmaj7|0 3 6 11|oM7 o^7
    mmaj7#5|0 3 8 11|mb6M7
    m7#5|0 3 8 10|
    m9#5|0 3 8 10 14|
    m11#5|0 3 8 10 14 17|m11A
    mb6b9|0 3 8 13|
    m9b5|0 3 6 10 14|h9 ø9
    maj7#5sus4|0 5 8 11|M7#5sus4
    maj9#5sus4|0 5 8 11 14|M9#5sus4
    7#5sus4|0 5 8 10|
    maj7sus4|0 5 7 11|M7sus4
    maj9sus4|0 5 7 11 14|M9sus4
    13sus4|0 5 7 10 14 21|13sus
    7sus4b9b13|0 5 7 10 13 20|7b9b13sus4 7susb9b13
    quartal|0 5 10 15|4
    11b9|0 7 10 13 17|
    """
    private static let kindRows: [(String, [Int], [String])] = kindTable.split(separator: "\n").map { row in
        let c = row.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        return (c[0].trimmingCharacters(in: .whitespaces), c[1].split(separator: " ").map { Int($0)! }, c[2].split(separator: " ").map(String.init))
    }
    static let kinds: [(String, [Int])] = kindRows.map { ($0.0, $0.1) }
    private static let spellings: [String: String] = Dictionary(kindRows.flatMap { r in r.2.map { ($0, r.0) } }, uniquingKeysWith: { a, _ in a })
    /// "Maj7", "Δ", "-7" and the like to the symbol used here.
    static func kind(_ text: String) -> String? {
        let t = text.replacingOccurrences(of: "♯", with: "#").replacingOccurrences(of: "♭", with: "b").replacingOccurrences(of: "[()]", with: "", options: .regularExpression)
        for x in [t, t.replacingOccurrences(of: "min", with: "m"), t.replacingOccurrences(of: "M7", with: "maj7")] { if tones(x) != nil { return x }; if let k = spellings[x] { return k } }
        return ["+": "aug", "sus": "sus4", "m7b57": "m7b5", "ø7": "m7b5"][t]
    }
}
