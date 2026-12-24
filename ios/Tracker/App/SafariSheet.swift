// A page of the web app, in Safari's own sheet over whatever is showing
// (docs/ios/port/11-screens-home-checkin.md §10.3; C-194): the privacy policy,
// the terms and contact, whose words are the web's.

import SafariServices
import SwiftUI
import TrackerKit

struct SafariSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

private struct LegalSheet: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL
    let config: AppConfig
    let isInFront: Bool

    func body(content: Content) -> some View {
        content
            // By item, so the page stays drawn while the sheet goes down.
            .sheet(item: Binding(get: { isInFront ? address.map(Page.init) : nil }, set: { if $0 == nil { router.legalPage = nil } })) {
                SafariSheet(url: $0.url).ignoresSafeArea().marksSheet()
            }
            .onChange(of: router.legalPage, initial: true) {
                // Safari's sheet takes web addresses only, and a build may have none.
                guard isInFront, let page = router.legalPage, address == nil else { return }
                router.legalPage = nil
                if let url = page.url(config) { openURL(url) }
            }
    }

    private struct Page: Identifiable {
        let url: URL
        var id: URL { url }
    }

    private var address: URL? {
        guard let url = router.legalPage?.url(config), ["https", "http"].contains(url.scheme?.lowercased()) else { return nil }
        return url
    }
}

extension View {
    /// Shows `AppRouter.legalPage` over this view while it is the one in front.
    func legalSheet(_ config: AppConfig, isInFront: Bool) -> some View {
        modifier(LegalSheet(config: config, isInFront: isInFront))
    }
}
