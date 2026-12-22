// Support the app (docs/ios/port/13-screens-social-you.md §12.7;
// 24-supporters-storekit.md §8; 00-conventions.md C-91, C-93): what the
// support you give is and where it is managed. `SupportSheetModel` picks the
// words.

import SwiftUI
import TrackerKit

struct SupportSheet: View {
    @Environment(SupportModel.self) private var support
    @Environment(SyncStatus.self) private var sync
    @Environment(\.services) private var services
    @Environment(\.storeClock) private var clock
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let inputs = support.inputs(online: sync.online, signedIn: true, backendConfigured: services?.config.backendURL != nil)
        let now = clock.now()
        let content = SupportSheetModel.resolve(inputs) { YouSettings.longDay($0, now: now, cal: clock.cal, locale: locale) }
        SheetScaffold(title: SupportWords.title, description: content.description) {
            VStack(alignment: .leading, spacing: Space.s2) {
                ForEach([content.reading].compactMap { $0 } + content.notes, id: \.self) { SheetNote($0) }
            }
        } footer: {
            Button(SupportSheetModel.isSupporter(inputs) ? SupportWords.done : SupportWords.notNow) { dismiss() }
                .buttonStyle(.concept(.secondary, full: true))
        }
        .onAppear { support.readStatusTwice() }
    }
}
