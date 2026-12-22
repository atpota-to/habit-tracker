// "**12** followers", which opens the list it counts
// (docs/ios/port/13-screens-social-you.md §5.3, §13.2; `.count` in
// `You.module.css` and `Profile.module.css`): You's head and someone's.

import SwiftUI
import TrackerKit

struct CountLink: View {
    private let words: CountWords
    private let route: AppRoute

    /// - Parameter words: Without a figure while nobody knows it: "Followers".
    init(_ words: CountWords, opens route: AppRoute) {
        self.words = words
        self.route = route
    }

    var body: some View {
        ActionLink(target: .navigate(route)) {
            Text("\(figure)\(Text(verbatim: words.noun))")
                .type(.secondary, weight: .regular)
                .foregroundStyle(Palette.dim)
                .padding(.horizontal, Space.s1)
                .frame(minHeight: Size.target)
        }
        .buttonStyle(CountLinkStyle())
        .accessibilityLabel(Text(verbatim: name))
        .opens(route)
        // The words keep their place: only what lights up round them is wider.
        .padding(.horizontal, -Space.s1)
    }

    private var figure: Text {
        guard !words.figure.isEmpty else { return Text(verbatim: "") }
        return Text(verbatim: "\(words.figure) ").font(TypeRole.secondary.font(weight: .heavy)).foregroundStyle(Palette.ink)
    }

    private var name: String { words.figure.isEmpty ? words.noun : "\(words.figure) \(words.noun)" }
}

private struct CountLinkStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.segment)
        configuration.label
            .underline(isHovered)
            .contentShape(shape)
            .pressState(configuration.isPressed, in: shape, hover: .own)
            .onHover { isHovered = $0 }
    }
}

#Preview("CountLink") {
    NavigationStack {
        HStack(spacing: 14) {
            CountLink(CountWords(figure: "12", noun: "followers"), opens: .leaderboard)
            CountLink(CountWords(figure: "", noun: "Following"), opens: .leaderboard)
        }
        .padding()
    }
}
