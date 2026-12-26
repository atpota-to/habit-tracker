// A question with two answers (docs/ios/port/13-screens-social-you.md §1.4;
// 00-conventions.md C-39): what every confirm in the app is, rather than the
// system's dialog, whose words are short and which holds no controls. What
// keeps things as they are is on the left; the answer that does it is the
// wide one:
//
//     .sheet(isPresented: $isLeaving) {
//         ConfirmSheet(
//             title: "Leave Autumn kilometres?", message: "Your name comes off the board. Your runs stay yours.",
//             keep: ConfirmAnswer("Cancel") { isLeaving = false },
//             confirm: ConfirmAnswer("Leave") { await leave() }, busyLabel: "Leaving")
//     }

import SwiftUI
import TrackerKit

/// One of its buttons.
struct ConfirmAnswer {
    var label: String
    /// It can't be pressed.
    var isDisabled: Bool
    /// It is drawn as if it couldn't be, and is still pressed and read: what is
    /// round it says why.
    var waits: Bool
    var action: @MainActor () async -> Void

    init(_ label: String, isDisabled: Bool = false, waits: Bool = false, action: @escaping @MainActor () async -> Void) {
        self.label = label
        self.isDisabled = isDisabled
        self.waits = waits
        self.action = action
    }
}

struct ConfirmSheet<Details: View>: View {
    private let title: String
    private let message: String?
    private let keep: ConfirmAnswer
    private let confirm: ConfirmAnswer
    private let busyLabel: String?
    private let busy: Bool
    private let closeLabel: String
    private let onClose: (@MainActor () -> Void)?
    private let details: Details
    /// The confirming answer is being carried out.
    @State private var isRunning = false
    /// Since when it has been up. In another sheet's place its wide answer is
    /// where the button that asked was, and the end of a double press there
    /// answers nothing (`AskedAgain.reading`).
    @State private var cameUp: ContinuousClock.Instant?

    /// - Parameters:
    ///   - confirm: While its action runs the button is busy and nothing closes
    ///     the sheet. The action closes it when it is done.
    ///   - busyLabel: What VoiceOver says of it then: "Leaving".
    ///   - busy: The same, for work the action only starts.
    ///   - closeLabel: The ×'s name, where it isn't what `keep` does: "Keep
    ///     editing" beside a Discard.
    ///   - onClose: What the × does; without it, `keep`'s action.
    ///   - body: What else it asks: a checkbox.
    init(
        title: String, message: String? = nil, keep: ConfirmAnswer, confirm: ConfirmAnswer, busyLabel: String? = nil, busy: Bool = false,
        closeLabel: String = DesignStrings.close, onClose: (@MainActor () -> Void)? = nil,
        @ViewBuilder body: () -> Details = { EmptyView() }
    ) {
        self.title = title
        self.message = message
        self.keep = keep
        self.confirm = confirm
        self.busyLabel = busyLabel
        self.busy = busy
        self.closeLabel = closeLabel
        self.onClose = onClose
        details = body()
    }

    var body: some View {
        let isBusy = busy || isRunning
        SheetScaffold(title: title, description: message, closeLabel: closeLabel, closeDisabled: isBusy, onClose: close) {
            details
        } footer: {
            Button(keep.label) {
                guard wasRead else { return }
                Task { await keep.action() }
            }
                .buttonStyle(.concept(.secondary, waits: keep.waits))
                .disabled(isBusy || keep.isDisabled)
            Button(confirm.label) {
                // As it is now, not as it was when the button was drawn: a second
                // press can come first.
                guard !busy, !isRunning, wasRead else { return }
                isRunning = true
                Task {
                    await confirm.action()
                    isRunning = false
                }
            }
            .buttonStyle(.concept(.primary, full: true, busy: isBusy, busyLabel: busyLabel, waits: confirm.waits))
            .disabled(confirm.isDisabled)
        }
        .onAppear { cameUp = .now }
    }

    private var wasRead: Bool { cameUp.map { AskedAgain.wasRead(since: $0, at: .now) } ?? false }

    private func close() {
        if let onClose { onClose() } else { Task { await keep.action() } }
    }
}

#Preview("Leaving") {
    @Previewable @State var isOpen = true
    Button("Leave the challenge") { isOpen = true }
        .buttonStyle(.concept(.secondary))
        .sheet(isPresented: $isOpen) {
            ConfirmSheet(
                title: "Leave Autumn kilometres?", message: "Your name comes off the board. Your runs stay yours.",
                keep: ConfirmAnswer("Cancel") { isOpen = false },
                confirm: ConfirmAnswer("Leave") {
                    try? await Task.sleep(for: .seconds(1))
                    isOpen = false
                }, busyLabel: "Leaving")
        }
}
