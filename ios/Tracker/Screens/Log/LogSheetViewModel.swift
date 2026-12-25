// The log sheet's work (docs/ios/port/11-screens-home-checkin.md §8;
// `src/screens/log/LogSheet.jsx`, `src/hooks/useImageDrafts.js`): it keeps
// TrackerKit's `LogSheetState`, which holds what is typed and decides what a
// save writes, up with the store, the network and the clock; holds the pictures
// picked; and makes the writes, their photos first.

import Foundation
import Observation
import TrackerKit
import UIKit

@MainActor @Observable final class LogSheetViewModel {
    /// What it does outside the app's own stores.
    struct Work {
        /// Uploads new photos as the account whose entry they go on.
        var upload: (_ drafts: [EntryImageDraft], _ did: String) async throws -> [EntryImage]
        /// Where a photo the entry has can be read.
        var address: (_ image: EntryImage, _ did: String) async -> URL? = { _, _ in nil }

        static func live(_ services: AppServices) -> Work {
            Work {
                try await services.images(of: $1).uploadEntryImages($0)
            } address: {
                await services.images.resolveImageUrl(did: $1, image: $0)
            }
        }
    }

    /// A photo picked: read and made small enough to send, which takes a
    /// moment, and one its row shows once that is done.
    private struct Picture {
        let reading: Task<PreparedJPEG, any Error>
        var thumbnail: UIImage?
    }

    /// What takes focus when a new photo's row goes.
    enum PhotoFocus: Hashable {
        case remove(String), add
        /// The button of one the entry already had.
        case kept(Int)
    }

    var state: LogSheetState
    private var pictures: [String: Picture] = [:]
    /// The figure being typed into a big number, once it is one; `nil` when
    /// none is. The number's own is `state.amount` until it is kept.
    var typed: Double?
    @ObservationIgnored private var picked = 0
    @ObservationIgnored private var isGone = false
    /// The save whose photos are on their way.
    @ObservationIgnored private(set) var saving: Task<Void, Never>?

    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let sync: SyncStatus
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let health: HealthDeviceStore?
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private let work: Work
    @ObservationIgnored private let close: () -> Void

    init(
        _ opening: LogSheetState.Opening, store: TrackerStore, sync: SyncStatus, toasts: ToastCenter,
        health: HealthDeviceStore? = nil, clock: any StoreClock, work: Work, close: @escaping () -> Void
    ) {
        self.store = store
        self.sync = sync
        self.toasts = toasts
        self.health = health
        self.clock = clock
        self.work = work
        self.close = close
        state = LogSheetState(opening, Self.reading(store, sync, health, clock))
    }

    // MARK: - Keeping up

    private static func reading(
        _ store: TrackerStore, _ sync: SyncStatus, _ health: HealthDeviceStore?, _ clock: any StoreClock
    ) -> LogSheetState.Reading {
        LogSheetState.Reading(
            context: ProjectContext(trackers: store.trackers, entriesByTracker: store.typedEntriesByTracker, partsState: store.partsState),
            load: store.loadFacts, checkinsKnown: store.checkinsKnown, online: sync.online,
            writable: store.privatePartSpace != nil, health: health?.state.trackers ?? [:], word: store.healthDeviceWord,
            now: clock.now(), cal: clock.cal, locale: clock.locale, viewer: store.unitsViewer)
    }

    private var reading: LogSheetState.Reading { Self.reading(store, sync, health, clock) }

    /// The minute moved on, or the app is in front again.
    func refresh() { state.update(reading, typing: typed != nil) }

    /// Keeps the day, and what Today means, as the minutes go.
    func keepTime() async {
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            refresh()
        }
    }

    /// Where a tracker stands, under its name in the picker.
    func reading(of tracker: TrackerRef) -> String {
        BoardTiles.rowReading(
            tracker, store.readEntries(for: tracker.uri), now: clock.now(), device: health?.state.trackers[tracker.uri],
            viewer: store.unitsViewer, cal: clock.cal, locale: clock.locale)
    }

    /// Follows the store and the network until the sheet goes.
    func keepUp() async {
        for await reading in Observations({ [store, sync, health, clock] in Self.reading(store, sync, health, clock) }) {
            state.update(reading, typing: typed != nil)
        }
    }

    func shown() { isGone = false }

    /// It was closed or swiped away. A save whose photos are on their way goes
    /// on, and says how it went.
    func gone() { isGone = true }

    /// The tracker's own colour, for its picks and Log.
    var color: TrackerLabel { TrackerLabels.colorIdOf(state.tracker) }

    /// An archived tracker takes entries again once it is out.
    func unarchive() {
        guard let tracker = state.tracker else { return }
        store.toggleArchive(tracker)
        refresh()
    }

    // MARK: - The day

    var day: DayChoice {
        get { state.day }
        set { state.choose(newValue) }
    }

    /// The date under Pick a day.
    var pickedDate: Date {
        get { state.picked.flatMap { clock.cal.parseLocal(day: $0) } ?? clock.now() }
        set { state.choose(date: clock.cal.dayKey(newValue)) }
    }

    var today: Date { clock.now() }

    // MARK: - A session's times

    /// A time of day as a date picker holds one: on a day when no clock changes.
    var start: Date {
        get { timeOfDay(state.session.start) }
        set { state.setStart(minute(of: newValue)) }
    }

    var end: Date {
        get { timeOfDay(state.session.end) }
        set { state.setEnd(minute(of: newValue)) }
    }

    private func timeOfDay(_ minute: Int) -> Date { clock.cal.make(2001, 0, 1, minute / 60, minute % 60) }

    private func minute(of date: Date) -> Int {
        let parts = clock.cal.parts(of: date)
        return parts.hour * 60 + parts.minute
    }

    // MARK: - A form's columns

    /// What a column is typed in: the reader's unit for a measured one.
    func unit(of column: FieldDef) -> String? {
        let holder = state.tracker.map { FigureHolder($0) }
        let unit = Figures.figureUnit(holder, FigureOpts(field: .column(DatasetSchema.keyText(column))), viewer: store.unitsViewer)
        return unit.isEmpty ? nil : unit
    }

    func text(_ key: String) -> String {
        if case .text(let text)? = state.draft[key] { text } else { "" }
    }

    func isOn(_ key: String) -> Bool { state.draft[key] == .flag(true) }

    // MARK: - The foot

    /// The state with the figure being typed in its place. A press on Log
    /// doesn't take the focus from the field first, as it does on the web, so
    /// Log names and saves what is there.
    private var typedIn: LogSheetState {
        guard let typed else { return state }
        var state = state
        state.amount = typed
        return state
    }

    /// Log's words.
    var label: String { typedIn.label }

    var canSave: Bool { typedIn.canSave }

    // MARK: - Photos

    /// Where a photo the entry has can be read; nil while its host can't be found.
    func address(of photo: EntryPhotos.Kept) async -> URL? {
        guard let did = store.did else { return nil }
        return await work.address(photo.image, did)
    }

    /// Whether a photo can be picked now.
    var canAddPhotos: Bool { !state.photos.isFull && sync.online }

    /// How many more fit.
    var photoRoom: Int { max(0, Journal.limits.photos - state.photos.total) }

    /// A new photo's picture, once it has been read.
    func thumbnail(_ id: String) -> UIImage? { pictures[id]?.thumbnail }

    /// Takes the pictures that fit and starts reading them.
    func add(_ reads: [() async throws -> PreparedJPEG]) {
        guard !reads.isEmpty else { return }
        let ids = reads.indices.map { "photo-\(picked + $0)" }
        picked += reads.count
        let fits = state.photos.add(ids)
        if fits.tooMany { toasts.push(state.tooManyPhotos) }
        for (id, read) in zip(ids, reads) where fits.taken.contains(id) {
            pictures[id] = Picture(reading: Task { try await read() })
            Task { await show(id) }
        }
    }

    private func show(_ id: String) async {
        guard let reading = pictures[id]?.reading else { return }
        do {
            let small = await Self.small(try await reading.value)
            pictures[id]?.thumbnail = small
        } catch {
            // One removed meanwhile has nothing to say; a save waiting for it says why itself.
            guard pictures[id] != nil else { return }
            drop(id)
            if !state.busy { toasts.push(Self.words(error) ?? ImagePrep.Failure.unreadable.localizedDescription, .error) }
        }
    }

    /// Takes a new photo off. → what takes focus, its button having gone.
    func removePhoto(_ id: String) -> PhotoFocus? {
        let at = state.photos.drafts.firstIndex { $0.id == id } ?? 0
        drop(id)
        let drafts = state.photos.drafts
        if let next = drafts.indices.contains(at) ? drafts[at] : drafts.last { return .remove(next.id) }
        if canAddPhotos { return .add }
        return state.photos.kept.last.map { .kept($0.index) }
    }

    private func drop(_ id: String) {
        state.photos.remove(id)
        pictures.removeValue(forKey: id)?.reading.cancel()
    }

    /// A picture small enough to hold beside three more: its short side three
    /// times the row's 64 points.
    @concurrent private static func small(_ jpeg: PreparedJPEG) async -> UIImage? {
        guard let whole = UIImage(data: jpeg.data) else { return nil }
        let scale = min(1, 192 / max(1, min(whole.size.width, whole.size.height)))
        return await whole.byPreparingThumbnail(ofSize: CGSize(width: whole.size.width * scale, height: whole.size.height * scale))
    }

    // MARK: - Saving

    /// Log it. → the field that says why it can't be saved yet, to take focus.
    @discardableResult
    func save() -> LogSheetState.Focus? {
        let isTyping = typed != nil, day = state.date
        if let typed { state.amount = typed }
        typed = nil
        state.update(reading, typing: isTyping)
        // The day turned with nothing typed, and the figure on Log was the
        // last one's: the new day's is there to be seen before it is logged.
        guard state.date == day else { return nil }
        switch state.save() {
        case .refused: return nil
        case .focus(let field): return field
        case .write(let write):
            guard !state.photos.drafts.isEmpty, let did = store.did else {
                finish(perform(write, photos: []))
                return nil
            }
            saving = Task {
                do {
                    let photos = try await upload(as: did)
                    // Another account came in meanwhile, and closed the sheet.
                    guard store.did == did else { return }
                    finish(perform(write, photos: photos))
                } catch {
                    state.failed(Self.words(error))
                    if isGone, store.did == did { toasts.push(state.error, .error) }
                }
            }
            return nil
        }
    }

    private struct Refused: LocalizedError {
        let errorDescription: String?
    }

    private func upload(as did: String) async throws -> [EntryImage] {
        guard sync.online else { throw Refused(errorDescription: EntryPhotos.offlineWords) }
        var going: [EntryImageDraft] = []
        for draft in state.photos.drafts {
            guard let picture = pictures[draft.id] else { continue }
            going.append(EntryImageDraft(image: try await picture.reading.value, alt: draft.alt))
        }
        return try await work.upload(going, did)
    }

    /// What went wrong, where it has words of its own for a person.
    private static func words(_ error: any Error) -> String? {
        switch error {
        case let error as XRPCError: error.message
        case is ImagePrep.Failure, is Refused: error.localizedDescription
        default: nil
        }
    }

    /// The store call each write is. → whether the store took it; one it
    /// refuses it says why itself.
    private func perform(_ write: LogSheetState.Write, photos: [EntryImage]) -> Bool {
        guard let tracker = state.tracker else { return false }
        let new = photos.isEmpty ? nil : photos
        return switch write {
        case .number(let write):
            switch write.call {
            case .logNumber:
                store.logNumber(
                    tracker, value: write.value, op: write.op == .add ? .add : .set, date: write.optsDate, note: write.note ?? nil).ok
            case .editDay: store.editDay(tracker, date: write.date ?? "", value: write.value, note: write.note).ok
            }
        case .addEntry(let text, let title, let choice, let date):
            store.addListEntry(tracker, text: text, title: title, choice: choice, date: date, images: new).ok
        case .editEntry(let entry, let text, let title, let choice):
            store.editListEntry(
                tracker, entry: entry, text: .some(text), title: .some(title), choice: choice.map { .some($0) } ?? .none,
                images: state.photos.images(for: photos)).ok
        case .addRow(let fields, let date, let note):
            store.addRow(tracker, fields: fields, date: date, note: note, images: new).ok
        case .editRow(let entry, let fields, let note):
            store.editRow(tracker, entry: entry, fields: fields, note: .some(note)).ok
        case .addSession(let times, let category, let note):
            store.addTimeEntry(
                tracker, startedAt: times.startedAt, endedAt: times.endedAt, category: category, note: note,
                durationSeconds: Double(times.durationSeconds)).ok
        case .editSession(let entry, let times, let category, let note):
            store.editTimeEntry(
                tracker, entry: entry, startedAt: times?.startedAt, endedAt: times?.endedAt, category: .some(category),
                note: .some(note)).ok
        case .addMatch(let rounds, let opponent, let result, let date):
            store.logGameSession(tracker, rounds: rounds, opponent: opponent, result: result, date: date).ok
        }
    }

    private func finish(_ ok: Bool) {
        guard let words = state.saved(ok) else { return }
        pictures = [:]
        toasts.push(words, .success, ttl: .milliseconds(2500))
        // Another sheet may be up by now.
        if !isGone { close() }
    }
}
