import Foundation
import Testing
import TrackerKit

/// 12 §8.2, §13: `PhotoViewerState`, a journal entry's photos up close
/// (`journal/PhotoViewer.jsx` with `Journal.jsx`'s `viewer`): the spec's
/// words, then the web's own viewer replayed step by step
/// (`js-page-state-photo.json`).
@Suite struct PhotoViewerStateTests {
    private typealias X = JSPageStateFixture
    private typealias F = JSAnalyticsFixture

    private static let cal = JSCoreFixture.london
    private static let journal = Journal(cal: cal, locale: Locale(identifier: "en_GB"))
    /// Sunday 18 October 2026, 20:20 in London.
    private static let now = cal.make(2026, 9, 18, 20, 20)

    private static func photo(_ alt: String?, _ n: Int = 0) -> EntryImage {
        var raw: JSONObject = ["image": ["$type": "blob", "ref": ["$link": .string("cid\(n)")], "mimeType": "image/jpeg", "size": 1000]]
        if let alt { raw["alt"] = .string(alt) }
        return EntryImage(raw: raw)
    }

    private static let three = [photo("A dog", 0), photo("", 1), photo("Cake", 2)]

    // MARK: - 12 §8.2

    @Test func theTitleSaysWhichPhoto() {
        var state = PhotoViewerState()
        #expect(state.title(count: 1) == "Photo")
        state.open(rkey: "e1", index: 1)
        #expect(state.title(count: 3) == "Photo 2 of 3")
        #expect(state.index == 1 && state.viewer == PhotoViewerState.Viewer(rkey: "e1", index: 1))
    }

    @Test func aStepSaysWhichPhotoIsShown() {
        var state = PhotoViewerState()
        state.open(rkey: "e1", index: 0)
        #expect(state.said == "" && state.atFirst && !state.atLast(count: 3))
        state.next(Self.three)
        #expect(state.index == 1 && state.said == "Photo 2 of 3: no description")
        state.next(Self.three)
        #expect(state.index == 2 && state.said == "Photo 3 of 3: Cake" && state.atLast(count: 3))
        // Next is inert at the end, and the line stays.
        state.next(Self.three)
        #expect(state.index == 2 && state.said == "Photo 3 of 3: Cake")
        state.previous(Self.three)
        #expect(state.index == 1)
        state.step(-1, Self.three)
        #expect(state.index == 0 && state.said == "Photo 1 of 3: A dog")
        state.step(-1, Self.three)
        #expect(state.index == 0 && state.said == "Photo 1 of 3: A dog")
        // Closing takes the line with it.
        state.close()
        #expect(state.viewer == nil && state.said == "" && state.index == 0)
    }

    @Test func onePhotoHasNoSteps() {
        var state = PhotoViewerState()
        state.open(rkey: "e1", index: 0)
        #expect(!PhotoViewerState.showsSteps(count: 1) && PhotoViewerState.showsSteps(count: 2))
        state.step(1, [Self.photo("Only")])
        state.next([Self.photo("Only")])
        #expect(state.index == 0 && state.said == "")
        // Nothing steps while the viewer is closed.
        var closed = PhotoViewerState()
        closed.step(1, Self.three)
        closed.next(Self.three)
        #expect(closed.viewer == nil && closed.said == "")
    }

    @Test func pastTheEndShowsTheLast() {
        var state = PhotoViewerState()
        state.open(rkey: "e1", index: 3)
        let two = Array(Self.three.prefix(2))
        #expect(state.shown(two) == two[1] && state.title(count: 2) == "Photo 4 of 2" && state.atLast(count: 2))
        // The arrow keys land on the last photo either way; Next is inert.
        var keys = state
        keys.step(1, two)
        #expect(keys.index == 1 && keys.said == "Photo 2 of 2: no description")
        state.next(two)
        #expect(state.index == 3)
        state.previous(two)
        #expect(state.index == 1)
        #expect(state.shown([]) == nil)
    }

    @Test func swipingAnnouncesNothing() {
        var state = PhotoViewerState()
        state.open(rkey: "e1", index: 0)
        state.show(2)
        #expect(state.index == 2 && state.said == "")
    }

    @Test func thePhotosWords() {
        #expect(PhotoViewerState.pictureLabel(Self.photo(" A dog ")) == "A dog")
        #expect(PhotoViewerState.pictureLabel(Self.photo(nil)) == "A photo with no description")
        #expect(PhotoViewerState.waitingLabel(Self.photo("  ")) == "A photo")
        #expect(PhotoViewerState.waitingLabel(Self.photo("Cake")) == "Cake")
        #expect(PhotoViewerState.caption(Self.photo("")) == "No description")
        #expect(PhotoViewerState.caption(Self.photo("Cake")) == "Cake")
        #expect(PhotoViewerState.loadingWords == "Loading the photo\u{2026}")
        #expect(PhotoViewerState.failedWords == "This photo can\u{2019}t be shown right now.")
    }

    @Test func theEntryAndItsDay() {
        let entry = JSSmallFixture.record(.entry, rkey: "e1", value: [
            "date": "2026-10-18", "createdAt": "2026-10-18T19:43:00.000Z", "value": 1, "note": "Tea",
            "images": .array(Self.three.map { .object($0.raw) }),
        ])
        let older = JSSmallFixture.record(.entry, rkey: "e0", value: ["date": "2026-10-17", "createdAt": "2026-10-17T07:05:00.000Z", "value": 1])
        let page = Self.journal.journalDays([older, entry], now: Self.now)
        var state = PhotoViewerState()
        #expect(state.item(in: page) == nil && state.description(in: page) == "")
        state.open(rkey: "e1", index: 2)
        #expect(state.item(in: page)?.photos.count == 3)
        #expect(state.description(in: page) == "Today, 20:43")
        state.open(rkey: "e0", index: 0)
        #expect(state.description(in: page) == "Yesterday, 08:05")
        // Its entry gone: the sheet is down, and its line with it.
        state.open(rkey: "gone", index: 0)
        #expect(state.item(in: page) == nil)
        state.sync(open: false)
        #expect(state.said == "" && state.viewer != nil)
    }

    // MARK: - The web's own

    @Test func viewsAsTheWeb() throws {
        let fixture = try X.load("js-page-state-photo")
        var rows = Mismatches()
        for (n, seq) in try F.rows(fixture["sequences"]).enumerated() {
            var photos = try F.list(seq["alts"]).enumerated().map { Self.photo($1.stringValue, $0) }
            var states = try F.list(seq["states"]).map { try F.string($0) }
            var state = PhotoViewerState()
            var found = true
            let after = try F.rows(seq["after"])
            for (i, step) in try F.rows(seq["steps"]).enumerated() {
                let open = state.viewer != nil && found
                switch try F.string(step["do"]) {
                case "open": state.open(rkey: "e1", index: try F.int(step["index"]))
                case "close": state.close()
                case "prev", "next":
                    guard open else { break }
                    if !PhotoViewerState.showsSteps(count: photos.count) {
                        state.close()  // the foot's one button is Close
                    } else if step["do"] == "prev" {
                        state.previous(photos)
                    } else {
                        state.next(photos)
                    }
                case "key":
                    guard open else { break }
                    switch try F.string(step["key"]) {
                    case "ArrowLeft": state.step(-1, photos)
                    case "ArrowRight": state.step(1, photos)
                    default: break
                    }
                case "gone": found = false
                case "back": found = true
                case "fewer":
                    let count = try F.int(step["count"])
                    photos = Array(photos.prefix(count))
                    states = Array(states.prefix(count))
                default: Issue.record("a step \(step)")
                }
                let nowOpen = state.viewer != nil && found
                state.sync(open: nowOpen)
                let shown = nowOpen ? photos : []
                let want = after[i]
                let at = "sequence \(n) step \(i) \(step)"
                rows.check(nowOpen, try F.bool(want["open"]), at)
                rows.check(state.viewer?.index, want["index"]?.intValue, at)
                rows.check(state.title(count: shown.count), try F.string(want["title"]), at)
                let foot: JSONValue = PhotoViewerState.showsSteps(count: shown.count)
                    ? ["first": .bool(state.atFirst), "last": .bool(state.atLast(count: shown.count))] : "Close"
                rows.check(foot, want["foot"] ?? .null, at)
                var picture: JSONValue = .null
                var caption: JSONValue = .null
                if let img = state.shown(shown) {
                    let place = max(0, min(state.index, shown.count - 1))
                    switch states[place] {
                    case "loaded": picture = ["loaded": true, "label": .string(PhotoViewerState.pictureLabel(img))]
                    case let s:
                        picture = ["loaded": false, "label": .string(PhotoViewerState.waitingLabel(img)),
                                   "words": .string(s == "failed" ? PhotoViewerState.failedWords : PhotoViewerState.loadingWords)]
                    }
                    caption = .string(PhotoViewerState.caption(img))
                }
                rows.check(picture, want["picture"] ?? .null, at)
                rows.check(caption, want["caption"] ?? .null, at)
                rows.checkText(state.said, try F.string(want["said"]), at)
            }
        }
        rows.report("PhotoViewer")
        X.note("PhotoViewer", rows)
    }
}
