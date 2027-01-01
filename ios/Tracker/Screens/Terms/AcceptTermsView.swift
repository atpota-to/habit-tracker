// Terms and privacy (D-40; docs/ios/port/11-screens-home-checkin.md §2.19;
// `src/screens/terms/AcceptTerms.jsx`): the step every account passes once for
// each version of the terms. No page of the app's: the gate draws it before
// first run and before the app, and the two pages it links open over it.
//
// Agreeing is kept by the server, and the gate lets the app through once it
// answers; a failure says so and stays here. Sign out is the way out. Every
// word is TrackerKit's (`Terms`).

import SwiftUI
import TrackerKit

struct AcceptTermsView: View {
    @Environment(AuthSession.self) private var auth
    @Environment(\.services) private var services
    /// The newsletter's tick, off until the person turns it on.
    @State private var wantsNews = false
    @State private var isSaving = false
    @State private var refusal: Terms.Refusal?
    /// Counts the refusals: each is said aloud, the same one again too.
    @State private var turn = 0

    var body: some View {
        let words = Terms.words(accepted: auth.termsAccepted, contact: auth.contact)
        NavigationStack {
            AuthFrame(title: words.title, lede: handle, takesFocus: true) {
                VStack(alignment: .leading, spacing: Space.s3) {
                    LinkedSentence(parts: words.read, config: services?.config)
                    PrivacyNote(kind: .public, size: .md) { Text(verbatim: words.publicRecords) }.authInset()
                    if let email = words.email { Line(email) }
                }
                if let news = words.news {
                    Toggle(isOn: $wantsNews) { CheckboxLabel(news) }
                        .toggleStyle(.conceptCheckbox)
                        .disabled(isSaving)
                        .authInset()
                }
                if let refusal { AuthAlert(refusal.words, turn: turn) }
                VStack(alignment: .leading, spacing: Space.s3) {
                    AuthNote(words.agree)
                    Button(words.submit) { agree(news: words.news != nil && wantsNews) }
                        .buttonStyle(.concept(.primary, full: true, busy: isSaving, busyLabel: words.saving))
                        .accessibilityHint(Text(verbatim: words.agree))
                }
                SignOutSection(handleInHead: true).authInset().padding(.top, -Space.s4)
            }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .accessibilityIdentifier("accept-terms")
    }

    private var handle: String? { auth.session?.handle.flatMap { $0.isEmpty ? nil : "@\($0)" } }

    private func agree(news: Bool) {
        guard !isSaving else { return }
        isSaving = true
        refusal = nil
        Task {
            // Kept: the gate takes this page away.
            refusal = await auth.acceptTerms(news: news)
            isSaving = false
            if refusal != nil { turn += 1 }
        }
    }

    private struct Line: View {
        private let words: String

        init(_ words: String) { self.words = words }

        var body: some View {
            Text(verbatim: words).type(.body).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .authInset()
        }
    }
}

/// A sentence with the pages it names linked in it; a page this build has no
/// address for stays words.
private struct LinkedSentence: View {
    let parts: [Terms.Part]
    let config: AppConfig?
    @Environment(AppRouter.self) private var router

    var body: some View {
        Text(words).type(.body).foregroundStyle(Palette.ink).tint(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { url in
                guard let page = LegalPage.allCases.first(where: { address($0) == url }) else { return .systemAction }
                router.openLegal(page)
                return .handled
            })
            .authInset()
    }

    private func address(_ page: LegalPage) -> URL? { config.flatMap { page.url($0) } }

    private var words: AttributedString {
        parts.reduce(into: AttributedString()) { sentence, part in
            var piece = AttributedString(part.text)
            if case .page(let page) = part, let address = address(page) {
                piece.link = address
                piece.underlineStyle = .single
            }
            sentence += piece
        }
    }
}
