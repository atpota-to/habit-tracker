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

    /// Opens a page over the sheet that links to it. By UIKit: a `.sheet` in or
    /// round another's content leaves that one at the wrong height.
    static func open(_ page: LegalPage, _ config: AppConfig, openURL: OpenURLAction) {
        guard let url = page.url(config) else { return }
        guard page.webAddress(config) != nil else { return openURL(url) }
        var front = UIWindow.inFront?.rootViewController
        while let next = front?.presentedViewController, !next.isBeingDismissed { front = next }
        let safari = SFSafariViewController(url: url)
        // A card, as the pages the root shows are.
        safari.modalPresentationStyle = .pageSheet
        front?.present(safari, animated: true)
    }
}

private extension LegalPage {
    /// Its address, when Safari's sheet can show it: web addresses only.
    func webAddress(_ config: AppConfig) -> URL? {
        url(config).flatMap { ["https", "http"].contains($0.scheme?.lowercased()) ? $0 : nil }
    }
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
                // Safari's sheet can't show it, and a build may have none.
                guard isInFront, let page = router.legalPage, address == nil else { return }
                router.legalPage = nil
                if let url = page.url(config) { openURL(url) }
            }
    }

    private struct Page: Identifiable {
        let url: URL
        var id: URL { url }
    }

    private var address: URL? { router.legalPage?.webAddress(config) }
}

extension View {
    /// Shows `AppRouter.legalPage` over this view while it is the one in front.
    func legalSheet(_ config: AppConfig, isInFront: Bool) -> some View {
        modifier(LegalSheet(config: config, isInFront: isInFront))
    }
}
