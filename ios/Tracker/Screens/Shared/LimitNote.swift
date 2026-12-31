// Where a free limit is met (D-43; docs/ios/port/00-conventions.md §7, C-304;
// `src/screens/shared/LimitNote.jsx`): its sentence, and Support the app under
// it where the app can be supported from this device. The words are
// `LimitsWords`'. The button opens its sheet from where it stands, a sheet of
// its own or a page, and names no price: the App Store's are in that sheet.

import SwiftUI
import TrackerKit

/// Whether Support the app has anything to open: the App Store sells it here, or
/// has sold it to them. Settings' row goes by the same.
@MainActor @propertyWrapper struct SupportOffered: DynamicProperty {
    @Environment(SupportModel.self) private var support: SupportModel?
    @Environment(SyncStatus.self) private var sync: SyncStatus?
    @Environment(\.services) private var services

    var wrappedValue: Bool {
        guard let support else { return false }
        return SupportSheetModel.rowShown(
            support.inputs(online: sync?.online ?? false, signedIn: true, backendConfigured: services?.config.backendURL != nil))
    }
}

/// Support the app, where a limit is met; nothing where it can't be.
struct SupportButton: View {
    var size: ButtonSize = .sm
    var full = false
    @SupportOffered private var isOffered
    @State private var isOpen = false

    var body: some View {
        if isOffered {
            Button(LimitsWords.support) { isOpen = true }
                .buttonStyle(.concept(.secondary, size: size, full: full))
                .sheet(isPresented: $isOpen) { SupportSheet() }
        }
    }
}

struct LimitNote<Action: View>: View {
    private let words: String
    private let size: ButtonSize
    private let action: Action
    @SupportOffered private var isOffered

    /// - Parameter action: What else there is to do: a way to the trackers, say.
    init(_ words: String, size: ButtonSize = .sm, @ViewBuilder action: () -> Action = { EmptyView() }) {
        self.words = words
        self.size = size
        self.action = action()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
                .fixedSize(horizontal: false, vertical: true)
            if isOffered || Action.self != EmptyView.self {
                FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
                    SupportButton(size: size)
                    action
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
