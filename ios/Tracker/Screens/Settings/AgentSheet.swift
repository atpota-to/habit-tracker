// Agent access (docs/ios/port/13-screens-social-you.md §12.11;
// `src/screens/settings/AgentSheet.jsx`): Copy puts the instructions on the
// pasteboard, Download keeps the same as SKILL.md. They are made on this
// device, and nothing is sent.

import SwiftUI
import TrackerKit
import UIKit

struct AgentSheet: View {
    let again: LoadRetry
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var model: AgentSheetViewModel
    @State private var file: ExportFile?
    @AccessibilityFocusState private var isAtDownload: Bool

    init(model: AgentSheetViewModel, again: LoadRetry) {
        _model = State(initialValue: model)
        self.again = again
    }

    var body: some View {
        let line = model.line, isReady = model.isReady
        SheetScaffold(title: "Agent access", description: YouSettings.agentAccessWords) {
            if !isReady {
                NotLoadedNote(what: "the instructions", again: again)
            } else if !line.isEmpty {
                SheetNote(line)
            }
        } footer: {
            Button("Copy") { Task { await copy() } }
                .buttonStyle(.concept(.secondary, busy: model.making == .copy, busyLabel: "Copying"))
                .disabled(!isReady || model.making == .file)
            Button("Download SKILL.md") { SaveLog.say("action agent"); Task { file = await model.skillFile(); SaveLog.say("made \(file?.name ?? "nil")") } }
                .buttonStyle(.concept(.primary, full: true, busy: model.making == .file, busyLabel: "Making the file"))
                .disabled(!isReady || model.making == .copy)
                .accessibilityFocused($isAtDownload)
        }
        .onAppear { model.opened() }
        .saysNotLoaded(again) { isAtDownload = true }
        .savesFile($file) {
            toasts.push("Saved SKILL.md to this device.")
            dismiss()
        } onFailure: {
            toasts.push("Couldn’t make the file. Try again.", .error)
        }
    }

    private func copy() async {
        guard let words = await model.instructions() else { return }
        UIPasteboard.general.string = words
        toasts.push("Copied the instructions.")
        dismiss()
    }
}
