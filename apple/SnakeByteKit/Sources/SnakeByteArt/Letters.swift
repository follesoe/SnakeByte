import Foundation
import SnakeByteKit
import simd

/// The game's own letters, drawn as lines on a grid that is 4 wide and 6 high, with a block at each point that they go through.
public enum Letters {
    public static let height: Float = 6
    /// Between two letters
    public static let gap: Float = 1.9

    /// Two digits are a point, and a comma lifts the pen.
    private static let lines: [Character: String] = [
        "A": "060110304146,0343", "B": "00063645443303,3342413000", "C": "4130100105163645", "D": "00063645413000", "E": "40000646,0333",
        "F": "400006,0333", "G": "4130100105163645434323", "H": "0006,4046,0343", "I": "0006", "J": "4045361605", "K": "0006,400346",
        "L": "000646", "M": "0600234046", "N": "06004640", "O": "100105163645413010", "P": "06003041423303", "Q": "100105163645413010,2446",
        "R": "06003041423303,2346", "S": "413010010213334445361605", "T": "0040,2026", "U": "000516364540", "V": "002640", "W": "0006234640",
        "X": "0046,4006", "Y": "002340,2326", "Z": "00400646", "Æ": "06022040,2026,0323,2333,2646", "Ø": "100105163645413010,0640",
        "0": "100105163645413010", "1": "112026", "2": "01103041420646", "3": "01103041423313,334445361605",
        "4": "36300444", "5": "400003334445361605", "6": "4130100105163645443303", "7": "00402326", "8": "103041423313020110,1304051636454433",
        "9": "0516364541301001021343", "-": "0333", ".": "2526", ",": "2516", ":": "2122,2526", "+": "2125,0343", "!": "2024,2626", "?": "01103041422324,2626",
        "&": "4612112031320405162644", "'": "0001", "/": "4006", "©": "100105163645413010,3222132434", "<": "311335", ">": "113315", "×": "0145,4105",
        "$": "413010010213334445361605,2026", "€": "4130100105163645,0222,0424", "£": "41302011150646,0333", "¥": "002340,2326,0343,0545",
        "¡": "2020,2226", "¿": "2020,22230405163645",
    ]

    /// What stands above a letter, or below it, with a free row in between: blocks to the right of its middle, and rows from its top.
    /// They take no room of their own, as in any other type.
    private static let accents: [Unicode.Scalar: [SIMD2<Float>]] = [
        "\u{300}": [SIMD2(-1, -3), SIMD2(0, -2)], "\u{301}": [SIMD2(1, -3), SIMD2(0, -2)], "\u{302}": [SIMD2(-1, -2), SIMD2(0, -3), SIMD2(1, -2)],
        "\u{303}": [SIMD2(-2, -2), SIMD2(-1, -3), SIMD2(0, -3), SIMD2(1, -2), SIMD2(2, -3)], "\u{304}": [SIMD2(-1, -2), SIMD2(0, -2), SIMD2(1, -2)],
        "\u{306}": [SIMD2(-1, -3), SIMD2(0, -2), SIMD2(1, -3)], "\u{307}": [SIMD2(0, -2)], "\u{308}": [SIMD2(-1, -2), SIMD2(1, -2)],
        "\u{30a}": [SIMD2(0, -3), SIMD2(-1, -2), SIMD2(1, -2), SIMD2(0, -1)], "\u{30b}": [SIMD2(0, -3), SIMD2(-1, -2), SIMD2(2, -3), SIMD2(1, -2)],
        "\u{30c}": [SIMD2(-1, -3), SIMD2(0, -2), SIMD2(1, -3)], "\u{326}": [SIMD2(0, 8), SIMD2(0, 9)], "\u{327}": [SIMD2(0, 7), SIMD2(-1, 8)],
        "\u{328}": [SIMD2(1, 7), SIMD2(2, 8)],
    ]

    private static let strokes: [Character: [[SIMD2<Float>]]] = lines.mapValues { text in
        text.split(separator: ",").map { stroke in
            let digits = stroke.compactMap(\.wholeNumberValue).map(Float.init)
            return stride(from: 0, to: digits.count - 1, by: 2).map { SIMD2(digits[$0], digits[$0 + 1]) }
        }
    }

    /// The letter itself, and what stands above or below it. nil when there is no such letter here.
    private static func parts(_ letter: Character) -> (base: Character, accents: [SIMD2<Float>])? {
        if strokes[letter] != nil { return (letter, []) }
        let scalars = String(letter).decomposedStringWithCanonicalMapping.unicodeScalars
        guard scalars.count > 1, let first = scalars.first, let width = strokes[Character(first)].map(width) else { return nil }
        let marks = scalars.dropFirst().map { accents[$0] }
        guard !marks.contains(where: { $0 == nil }) else { return nil }
        return (Character(first), marks.flatMap { $0! }.map { SIMD2($0.x + (width / 2).rounded(), $0.y) })
    }

    /// What stands above or below this letter
    static func accents(_ letter: Character) -> [SIMD2<Float>] { parts(letter)?.accents ?? [] }

    /// Signs that look like others, in this type
    private static let alike: [Character: String] = ["’": "'", "‘": "'", "…": "...", "–": "-", "—": "-", "Œ": "OE"]

    /// All as capitals, and without accents that are not here.
    public static func capitals(_ text: String) -> [Character] {
        text.uppercased().flatMap { letter -> [Character] in
            if letter.isWhitespace { return [" "] }
            if parts(letter) != nil { return [letter] }
            if let alike = alike[letter] { return Array(alike) }
            return String(letter).folding(options: .diacriticInsensitive, locale: nil).filter { strokes[$0] != nil }.map { $0 }
        }
    }

    /// Whether every letter can be drawn, if need be without its accent. Names and prices come from all over the world.
    public static func know(_ text: String) -> Bool { text.allSatisfy { !capitals(String($0)).isEmpty } }

    public static func width(_ letter: Character) -> Float {
        // digits are all as wide as each other, so that a score does not shake
        if letter.isWholeNumber { return 4 }
        return parts(letter).flatMap { strokes[$0.base] }.map(width) ?? 2.6
    }

    private static func width(_ strokes: [[SIMD2<Float>]]) -> Float { strokes.joined().map(\.x).max() ?? 0 }

    public static func width(_ text: String) -> Float {
        let letters = capitals(text)
        return letters.map(width).reduce(0, +) + gap * Float(max(0, letters.count - 1))
    }

    /// The pen's way, from the left at the top. x goes to the right and y down.
    static func strokes(_ text: String) -> [[SIMD2<Float>]] {
        var x: Float = 0, all: [[SIMD2<Float>]] = []
        for letter in capitals(text) {
            all += (parts(letter).flatMap { strokes[$0.base] } ?? []).map { $0.map { SIMD2($0.x + x, $0.y) } }
            x += width(letter) + gap
        }
        return all
    }

    /// How many columns a text has, without its blocks
    public static func columns(_ text: String) -> Int { max(0, advance(text) - 1) }

    /// The same with the free column behind the last letter. That of two texts after each other is the sum of both.
    public static func advance(_ text: String) -> Int { capitals(text).reduce(0) { $0 + Int(width($1)) + 2 } }

    /// The blocks of a text: columns and rows. There are 7 rows, and one free column between two letters. Accents are above the
    /// first row, or below the last one.
    public static func blocks(_ text: String) -> (blocks: Set<SIMD2<Int>>, columns: Int) {
        var x = 0, all = Set<SIMD2<Int>>()
        for letter in capitals(text) {
            guard let parts = parts(letter) else {
                x += Int(width(letter)) + 2
                continue
            }
            for at in parts.accents { all.insert(SIMD2(x + Int(at.x), Int(at.y))) }
            for stroke in strokes[parts.base] ?? [] {
                for (a, b) in zip(stroke, stroke.dropFirst()) {
                    let steps = max(1, Int(simd_reduce_max(simd_abs(b - a))))
                    for i in 0...steps {
                        let at = a + (b - a) * Float(i) / Float(steps)
                        all.insert(SIMD2(x + Int(at.x.rounded()), Int(at.y.rounded())))
                    }
                }
            }
            x += Int(width(letter)) + 2
        }
        return (all, max(0, x - 1))
    }
}
