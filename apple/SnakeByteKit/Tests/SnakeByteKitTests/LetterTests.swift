import SnakeByteArt
import Testing

struct LetterTests {
    @Test("The letters know what the pages say, and prices", arguments: [
        "Open all 30", "The way goes on", "Pay once, for all your devices.", "© 2026 Jonas Follesø",
        "49 kr", "49,00\u{a0}kr", "$3.99", "3,99\u{a0}€", "£3.99", "¥600", "1.234,50\u{202f}€",
    ]) func known(text: String) { #expect(Letters.know(text)) }

    @Test("They have accents of their own", arguments: [
        ("É", "E", -3), ("Ä", "A", -2), ("Å", "A", -3), ("Ñ", "N", -3), ("Ç", "C", 0), ("Ğ", "G", -3), ("Ž", "Z", -3), ("Î", "I", -3),
    ]) func accents(letter: String, base: String, top: Int) {
        let with = Letters.blocks(letter), without = Letters.blocks(base)
        #expect(Letters.know(letter) && with.columns == without.columns && with.blocks.isStrictSuperset(of: without.blocks))
        #expect(with.blocks.map(\.y).min() == top)
    }

    @Test("An apostrophe stands close to its letters") func apostrophe() {
        #expect(Letters.blocks("L'A").columns == Letters.blocks("LA").columns + 2)
    }

    @Test("Capitals of every language", arguments: [("Straße", "STRASSE"), ("cœur", "COEUR"), ("l’été", "L'ÉTÉ"), ("¡Año!", "¡AÑO!")])
    func capitals(text: String, large: String) { #expect(String(Letters.capitals(text)) == large) }

    @Test("What they do not know is left to the letters of the system", arguments: ["59.000₫", "₹ 399", "₩5,500", "٤٩"])
    func unknown(text: String) { #expect(!Letters.know(text)) }

    @Test("A text can be measured without its blocks", arguments: ["", "A", " ", "Snake Summit", "Straße", "L’été à Noël", "Du kannst etwas früher lenken.", "123 456"])
    func measured(text: String) { #expect(Letters.columns(text) == Letters.blocks(text).columns) }
}
