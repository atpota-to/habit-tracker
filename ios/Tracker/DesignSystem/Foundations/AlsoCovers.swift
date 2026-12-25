// Words that name a picture beside them (docs/ios/port/10-design-system.md):
// the picture is hidden from VoiceOver, as the web's is, and the words' own
// place takes it in, so a finger on the picture hears them.

import SwiftUI

extension View {
    /// - Parameter picture: Where the picture is, from where the words are.
    func alsoCovers(_ picture: @escaping @Sendable (_ words: CGRect) -> CGRect) -> some View {
        contentShape(.accessibility, WordsAndPicture(picture: picture))
    }
}

private nonisolated struct WordsAndPicture: Shape {
    let picture: @Sendable (CGRect) -> CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addRect(picture(rect))
        return path
    }
}
