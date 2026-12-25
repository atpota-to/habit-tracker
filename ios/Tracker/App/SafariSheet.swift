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
    @Environment(\.openURL) private var openURL
    let config: AppConfig?
    @Binding var page: LegalPage?
    let isInFront: Bool

    func body(content: Content) -> some View {
        content
            // By item, so the page stays drawn while the sheet goes down.
            .sheet(item: Binding(get: { isInFront ? address.map(Page.init) : nil }, set: { if $0 == nil { page = nil } })) {
                SafariSheet(url: $0.url).ignoresSafeArea().marksSheet()
            }
            .onChange(of: page, initial: true) {
                // Safari's sheet takes web addresses only, and a build may have none.
                guard isInFront, let asked = page, address == nil else { return }
                page = nil
                if let url = config.flatMap(asked.url) { openURL(url) }
            }
    }

    private struct Page: Identifiable {
        let url: URL
        var id: URL { url }
    }

    private var address: URL? {
        guard let config, let url = page?.url(config), ["https", "http"].contains(url.scheme?.lowercased()) else { return nil }
        return url
    }
}

private struct RoutedLegalSheet: ViewModifier {
    @Environment(AppRouter.self) private var router
    let config: AppConfig
    let isInFront: Bool

    func body(content: Content) -> some View {
        @Bindable var router = router
        content.modifier(LegalSheet(config: config, page: $router.legalPage, isInFront: isInFront))
    }
}

extension View {
    /// Shows `AppRouter.legalPage` over this view while it is the one in front.
    func legalSheet(_ config: AppConfig, isInFront: Bool) -> some View {
        modifier(RoutedLegalSheet(config: config, isInFront: isInFront))
    }

    /// Shows `page` over a sheet that links to it, which the page under it
    /// can't do.
    func legalSheet(_ config: AppConfig?, page: Binding<LegalPage?>) -> some View {
        modifier(LegalSheet(config: config, page: page, isInFront: true))
    }
}
