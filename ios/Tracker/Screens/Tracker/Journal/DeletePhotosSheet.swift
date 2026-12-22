// The question before an entry with photos goes (docs/ios/port/
// 12-screens-trackers.md §8.2; `src/screens/tracker/journal/
// DeletePhotosSheet.jsx`). The PDS lets go of the photos with the record, so
// such a delete has no Undo. History and the journal ask it.
//
//     @State private var question: PhotoQuestion?
//     …
//     .sheet(item: $question) { DeletePhotosSheet(question: $0) }
//     …
//     await PhotoQuestion.ask(title: item.title, photos: count) { question = $0 }

import SwiftUI
import TrackerKit

/// The entry it is about, and who waits for the answer. Put away any other way
/// than by its button, the answer is no.
@MainActor final class PhotoQuestion: Identifiable {
    let title: String
    let photos: Int
    private var answer: CheckedContinuation<Bool, Never>?

    private init(title: String, photos: Int, answer: CheckedContinuation<Bool, Never>) {
        self.title = title
        self.photos = photos
        self.answer = answer
    }

    /// Puts the question up and waits for its answer.
    static func ask(title: String, photos: Int, show: @MainActor (PhotoQuestion) -> Void) async -> Bool {
        await withCheckedContinuation { show(PhotoQuestion(title: title, photos: photos, answer: $0)) }
    }

    func settle(_ yes: Bool) {
        answer?.resume(returning: yes)
        answer = nil
    }

    isolated deinit { answer?.resume(returning: false) }
}

struct DeletePhotosSheet: View {
    let question: PhotoQuestion
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let words = Journal.deleteEntryWords(title: question.title, photoCount: question.photos)
        ConfirmSheet(
            title: words.title, message: words.text, keep: ConfirmAnswer("Cancel") { settle(false) },
            confirm: ConfirmAnswer("Delete the entry") { settle(true) }, busyLabel: "Deleting"
        )
        .onDisappear { question.settle(false) }
    }

    private func settle(_ yes: Bool) {
        question.settle(yes)
        dismiss()
    }
}
