// Support the app (docs/ios/port/24-supporters-storekit.md §8; 00 C-89, C-91,
// C-93; `src/screens/settings/SettingsRows.jsx`, `useSupportInfo.js`): the two
// plans the App Store sells, or what the support you give is and where it is
// managed. `SupportSheetModel` picks the state and its words.

import StoreKit
import SwiftUI
import TrackerKit

struct SupportSheet: View {
    @Environment(TrackerStore.self) private var store
    @Environment(SupportModel.self) private var support
    @Environment(AppStoreSupport.self) private var appStore
    @Environment(SyncStatus.self) private var sync
    @Environment(\.services) private var services
    @Environment(\.storeClock) private var clock
    @Environment(\.locale) private var locale
    @Environment(\.purchase) private var purchase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        let inputs = support.inputs(online: sync.online, signedIn: true, backendConfigured: services?.config.backendURL != nil,
                                    reading: store.support)
        let now = clock.now()
        let content = SupportSheetModel.resolve(inputs, now: now) { YouSettings.longDay($0, now: now, cal: clock.cal, locale: locale) }
        SheetScaffold(title: SupportWords.title, description: content.description) {
            VStack(alignment: .leading, spacing: Space.s2) {
                if let without = content.without { SheetNote(without) }
                if let reading = content.reading { SheetNote(reading) }
                if !content.actions.isEmpty { actions(content).padding(.horizontal, 6) }
                ForEach(content.notes, id: \.self) { SheetNote($0) }
                if content.showsLinks { links(content) }
            }
        } footer: {
            Button(SupportSheetModel.isSupporter(inputs) ? SupportWords.done : SupportWords.notNow) { dismiss() }
                .buttonStyle(.concept(.secondary, full: true))
        }
        // As it opens, and when the network is back under it.
        .task(id: sync.online) {
            support.readStatusTwice()
            async let token: Void = support.loadToken()
            await appStore.refresh()
            await token
            await support.askWhose()
        }
        .onChange(of: content) { say(what: $1, wasnt: $0) }
    }

    /// The plans, their places while the prices load, or Manage.
    private func actions(_ content: SupportSheetContent) -> some View {
        ButtonRow(spacing: Space.s2) {
            ForEach(content.actions, id: \.self) { action in
                switch action {
                case .subscribe(let offer, let isFirst):
                    let isBusy = content.busyPlan == offer.plan
                    Button(SupportWords.priceLabel(offer)) {
                        Task { await appStore.purchase(offer.plan) { try await purchase($0, options: $1) } }
                    }
                    .buttonStyle(.concept(isFirst ? .primary : .secondary, size: .sm, busy: isBusy, busyLabel: SupportWords.purchasing))
                    .disabled(content.actionsDisabled && !isBusy)
                    .accessibilityLabel(Text(verbatim: SupportWords.priceAccessibility(offer)))
                    // Voice Control finds it by the price it shows.
                    .accessibilityInputLabels([Text(verbatim: SupportWords.priceLabel(offer))])
                case .loadingPrices: PlanPlaces()
                case .manage:
                    Button(SupportWords.manage) { Task { await appStore.manage() } }
                        .buttonStyle(.concept(.secondary, size: .sm))
                        .disabled(content.actionsDisabled)
                case .claim:
                    Button(SupportWords.claim) { Task { await appStore.restore() } }
                        .buttonStyle(.concept(.secondary, size: .sm, busy: content.restoring, busyLabel: SupportWords.restoring))
                        .disabled(content.actionsDisabled && !content.restoring)
                }
            }
        }
    }

    /// Terms of use, Privacy policy, Restore purchases: their words start where
    /// the notes do.
    private func links(_ content: SupportSheetContent) -> some View {
        FlowLayout(spacing: 0, lineSpacing: 0) {
            ForEach([(LegalPage.terms, SupportWords.terms), (.privacy, SupportWords.privacy)], id: \.0) { page, words in
                if let config = services?.config, page.url(config) != nil {
                    Button(words) { SafariSheet.open(page, config, openURL: openURL) }
                        .buttonStyle(.concept(.text, size: .sm))
                        .accessibilityAddTraits(.isLink)
                        .accessibilityRemoveTraits(.isButton)
                }
            }
            Button(SupportWords.restore) { Task { await appStore.restore() } }
                .buttonStyle(.concept(.text, size: .sm, busy: content.restoring, busyLabel: SupportWords.restoring))
                .disabled(content.restoreDisabled && !content.restoring)
        }
        .foregroundStyle(Palette.dim)
        .padding(.leading, 6 - Space.s2)
    }

    /// VoiceOver hears what became of a purchase or a restore, wherever in the
    /// sheet it is. After a toast's words, which say the rest.
    private func say(what new: SupportSheetContent, wasnt old: SupportSheetContent) {
        guard let words = new.description != old.description ? new.description : new.reading != old.reading ? new.reading : nil else { return }
        var announcement = AttributedString(words)
        announcement.accessibilitySpeechAnnouncementPriority = .low
        AccessibilityNotification.Announcement(announcement).post()
    }
}

/// Where the plans' buttons will be.
private struct PlanPlaces: View {
    @ScaledMetric(relativeTo: .subheadline) private var width = 128

    var body: some View {
        LoadingRegion(label: SupportWords.loadingPrices) {
            ButtonRow(spacing: Space.s2) {
                ForEach(SupportPlan.allCases, id: \.self) { _ in
                    // No wider than the sheet, at the largest sizes.
                    SkeletonBlock(height: Size.buttonHSmall, radius: Radius.chip).frame(idealWidth: width, maxWidth: width)
                }
            }
        }
        .accessibilityAddTraits(.updatesFrequently)
    }
}

#if DEBUG
#Preview("Support the app") {
    let container = AppContainer.preview()
    container.support.sample = SupportInputs(.offer, now: container.clock.now())
    return Palette.page
        .sheet(isPresented: .constant(true)) { SupportSheet() }
        .appEnvironment(container)
}
#endif
