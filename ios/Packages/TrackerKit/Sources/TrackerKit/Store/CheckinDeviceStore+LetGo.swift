// Letting last night's check-in go, from Home (docs/ios/port/
// 11-screens-home-checkin.md §3.4; `src/hooks/useHomeModel.js#letGo`; D1b): on
// this device alone, as Later is (D-2), so nothing is written to the account.

import Foundation

public extension CheckinDeviceStore {
    /// Answers put off for Later leave its list; an occurrence left unfinished
    /// is remembered, so it stops asking before noon. → its Undo.
    func letGo(_ card: CatchUpCardModel) -> () -> Void {
        guard card.reason == .later else {
            setLetGo(card.key, on: true)
            return { [weak self] in self?.setLetGo(card.key, on: false) }
        }
        let id = card.checkinId, date = card.date
        let before = later(for: id, date: date)
        if before.contains(where: { uri in !card.uris.contains { JSText.utf8Equal($0, uri) } }) {
            for uri in card.uris { setLater(id, date: date, trackerUri: uri, on: false) }
        } else {
            clearLater(id, date: date)
        }
        return { [weak self] in
            for uri in before { self?.setLater(id, date: date, trackerUri: uri, on: true) }
        }
    }
}
