// A log made by the press itself, from the sheet behind the tab bar's plus
// (web D-76; docs/ios/port/11-screens-home-checkin.md §2.20;
// `src/screens/add/logNow.js`): a count goes up by its step, a yes or no is
// done. The sheet has closed by then, so a toast says what was logged and
// where the day stands, with Undo. What is said and what Undo writes are
// `AddSheet`'s.

import Foundation

public extension TrackerStore {
    /// Logs the tile's tracker now, for today. The store says why itself when
    /// it can't.
    ///
    /// - Returns: whether the day holds it.
    @discardableResult
    func logNow(_ tile: AddTile) -> Bool {
        guard tile.press.logsAtOnce, let tracker = currentTracker(tile.uri) else { return false }
        let date = clock.cal.dayKey(clock.now()), before = figure(of: tile.uri, on: date)
        // Ticked meanwhile (another device's, just loaded): a press never takes it back.
        let isDone = tile.press == .done && (before ?? 0) >= 1
        var total: Int?
        if tile.press == .step {
            let result = stepCounter(tracker, delta: AddSheet.step(of: tile), date: date)
            guard result.ok else { return false }
            total = result.value
        } else if !isDone {
            guard tapToggle(tracker, entries: readEntries(for: tile.uri), date: date)?.ok == true else { return false }
        }
        // One at a time: a glass after a glass would stack one Undo on another.
        if let loggedToast { toasts.dismiss(loggedToast) }
        let undo = isDone ? nil : ToastAction(label: AddSheet.Words.undo) { [weak self] in self?.takeBack(tile, date, before) }
        loggedToast = toasts.push(AddSheet.loggedWords(tile, tracker, total: total, locale: clock.locale), .success, ttl: .milliseconds(2500),
                                  action: undo)
        return true
    }

    /// Undo: the day as it was, less whatever has been logged since.
    private func takeBack(_ tile: AddTile, _ date: String, _ before: Int?) {
        guard let tracker = currentTracker(tile.uri) else { return }
        switch AddSheet.undo(tile, before: before, now: figure(of: tile.uri, on: date)) {
        case .step(let step): stepCounter(tracker, delta: step, date: date)
        case .set(let value): editDay(tracker, date: date, value: value)
        // Only what this app wrote: a record of another app's on that day stays (D-59).
        case .clear: clearDay(tracker, date: date, own: true)
        case nil: break
        }
    }

    /// The day's figure as stored, with Apple Health's where it fills the
    /// tracker in; nil with none.
    private func figure(of uri: String, on date: String) -> Int? {
        guard let held = readEntries(for: uri).first(where: { $0.value["date"]?.stringValue == date }),
              let value = held.value["value"], value != .null else { return nil }
        // Held as something that isn't a whole number, it counts from 0 (C-52).
        return held.entry.value ?? 0
    }
}
