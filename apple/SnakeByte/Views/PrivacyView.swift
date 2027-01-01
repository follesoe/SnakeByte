#if os(tvOS)
import CoreImage.CIFilterBuiltins
#endif
import SwiftUI

/// What the game knows about the player, which is nothing, and where there is more about that, and help. Apple wants this to be
/// easy to find in the app. It is as large as there is room for.
struct PrivacyView: View {
    /// With the privacy policy, and a way to ask
    static let web = URL(string: "https://follesoe.github.io/SnakeByte/snake-summit/")!

    let isWide: Bool

    var body: some View {
        ViewThatFits { ForEach(HelpView.sizes(isWide: isWide), id: \.self) { PrivacyPage(isWide: isWide, size: $0) } }
    }
}

struct PrivacyPage: View {
    let isWide: Bool
    /// Of the words. All the rest goes by that.
    let size: CGFloat
    @Environment(\.unit) private var unit
    @Environment(\.isOnBoard) private var isOnBoard

    private var wide: CGFloat { (isWide ? 34 : 26) * size }

    var body: some View {
        VStack(spacing: 1.2 * size * unit) {
            Sign("Privacy", size: 1.8 * size)
            VStack(alignment: .leading, spacing: size * unit) {
                Saying("This game collects nothing about you.", size: 1.08 * size, wide: wide, colour: Ink.fresh)
                Saying("There are no ads, and nobody follows what you do.", size: size, wide: wide)
                Saying("Your climbs and scores stay on your devices, and in your own iCloud.", size: size, wide: wide)
                Saying("Your scores only go to Game Center if you are signed in there.", size: size, wide: wide)
                Saying("Apple takes care of purchases.", size: size, wide: wide)
                Rule()
                Saying("The privacy policy, and help with the game, are on the web.", size: size, wide: wide)
            }
            .frame(width: wide * unit, alignment: .leading)
            #if os(tvOS)
            // there is no browser here, but there is a phone in most pockets
            WebCode(size: size)
            #endif
            PageButtons(choices: Play.privacyChoices, isTight: size < 12)
        }
        // the board has a wall of its own, and room beside it
        .padding(.horizontal, isOnBoard ? 0 : 30 * unit)
        .padding(.vertical, isOnBoard ? 0 : 24 * unit)
        .plate()
    }
}

/// Below a page, beside each other
struct PageButtons: View {
    let choices: [Play.Choice]
    let isTight: Bool
    @Environment(Play.self) private var play
    @Environment(\.unit) private var unit

    var body: some View {
        HStack(spacing: 10 * unit) {
            ForEach(Array(choices.enumerated()), id: \.element.id) { i, choice in button(choice, isChosen: i == play.choice) }
        }
    }

    @ViewBuilder private func button(_ choice: Play.Choice, isChosen: Bool) -> some View {
        let sign = Sign(choice.title, size: 15)
            .padding(.horizontal, 14 * unit)
            .frame(minHeight: (isTight ? 32 : 38) * unit)
            .background { Choosable(isChosen: isChosen, isAlone: true) }
            .contentShape(.rect)
        #if os(tvOS)
        sign
        #else
        Button { play.take(choice.kind) } label: { sign }
            .buttonStyle(.plain)
            .focusable(false)
            .hoverEffect(.automatic)
        #endif
    }
}

#if os(tvOS)
/// The address of the page on the web, for the camera of a phone, and to read
private struct WebCode: View {
    let size: CGFloat
    @Environment(\.unit) private var unit

    private static let code: CGImage? = {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(PrivacyView.web.absoluteString.utf8)
        return filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }()

    var body: some View {
        VStack(spacing: 0.8 * size * unit) {
            if let code = Self.code {
                Image(code, scale: 1, label: Text(verbatim: PrivacyView.web.absoluteString))
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 11 * size * unit, height: 11 * size * unit)
                    .padding(size * unit)
                    .background(.white)
            }
            // not in the letters of the game, which are all capitals: an address is not the same in capitals
            Text(verbatim: PrivacyView.web.absoluteString.replacing("https://", with: ""))
                .font(.system(size: size * unit, weight: .semibold, design: .rounded))
                .foregroundStyle(Ink.plain)
        }
    }
}
#endif
