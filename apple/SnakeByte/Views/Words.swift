import Foundation
import SwiftUI

/// What a sign says: words of the game, which are translated in Localizable.xcstrings, or something that is the same in every
/// language, such as a number or a name.
enum Words: Equatable, Sendable {
    case said(LocalizedStringResource)
    case asItIs(String)

    /// In the language of the app, or in another one
    func text(in language: Locale? = nil) -> String {
        switch self {
        case .asItIs(let text): return text
        case .said(var words):
            if let language { words.locale = language }
            return String(localized: words)
        }
    }
}

extension EnvironmentValues {
    /// Only for tests: signs in another language than that of the app
    @Entry var language: Locale?
}

extension LocalizedStringResource {
    /// Short words that are not translated like others of the same letters
    static let left = LocalizedStringResource("apples.left", defaultValue: "Left", comment: "Above or before the number of apples that are left, as short as possible")
    static let open = LocalizedStringResource("gate.open", defaultValue: "Open", comment: "Below 'Go up': the gate at the top of the maze is open")
}
