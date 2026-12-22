// A record a page can't show: `src/screens/shared/MissingRecord.jsx` and the
// words its pages give it (docs/ios/port/12-screens-trackers.md §1.5, §3.3,
// §7.1, §9.2, §10.2).

import Testing
@testable import TrackerKit

@Suite struct MissingRecordTests {
    @Test func whoseItIs() {
        let run = DashboardTests.run.uri
        #expect(MissingRecord.isMine(run, did: "did:plc:me"))
        #expect(MissingRecord.isMine("at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/a",
                                     did: "did:plc:me"), "a space's record is its author's")
        #expect(!MissingRecord.isMine(run, did: "did:plc:mira") && !MissingRecord.isMine(run, did: "")
            && !MissingRecord.isMine(run, did: nil) && !MissingRecord.isMine(nil, did: "did:plc:me")
            && !MissingRecord.isMine("run", did: "run"))
    }

    @Test func aLinkThatNamesNobody() {
        for page in [MissingRecord.Page.tracker, .settings, .area] {
            let none = MissingRecord.unresolved(.missing, page)
            #expect(none.title == "No account has that handle" && none.announced && none.why == .gone)
        }
        #expect(MissingRecord.unresolved(.failed, .tracker)
            == MissingRecord(.failed, "This tracker didn’t load", "The server didn’t answer. Check the connection and try again."))
        #expect(MissingRecord.unresolved(.offline, .settings).line == "They open once you’re back online.")
        #expect(MissingRecord.unresolved(.offline, .area).title == "This area needs a connection")
        #expect(MissingRecord.unresolved(.failed, .area).title == "This area didn’t load"
            && MissingRecord.unresolved(.failed, .settings).title == "These settings didn’t load")
    }

    @Test func yours() {
        for page in [MissingRecord.Page.tracker, .settings, .area] { #expect(MissingRecord.yours(.wait, page) == nil) }
        let gone = MissingRecord.yours(.gone, .tracker)
        #expect(gone?.title == "This tracker is gone" && gone?.line == "It may have been deleted, here or on another device."
            && gone?.announced == false)
        #expect(MissingRecord.yours(.gone, .settings) == MissingRecord.settingsNotHere(yours: true))
        #expect(MissingRecord.yours(.gone, .area)?.title == "This area is gone")
        #expect(MissingRecord.yours(.offline, .settings)?.line
            == "Its settings need a connection to load. They open once you’re back online.")
        #expect(MissingRecord.yours(.offline, .area)?.line
            == "It needs a connection to load. It will open once you are back online.")
        #expect(MissingRecord.yours(.failed, .settings)?.why == .failed)
        // A refusal says more than any reason a load can give; an area has none.
        for state in MissingState.allCases {
            #expect(MissingRecord.yours(state, .tracker, refused: true)?.title == "This tracker wasn’t saved")
        }
        #expect(MissingRecord.yours(.gone, .area, refused: true)?.title == "This area is gone")
        #expect(MissingRecord.settingsNotHere(yours: false).line == "Only your own trackers have settings, and this one isn’t yours.")
    }

    @Test func someoneElses() {
        #expect(MissingRecord.someoneElses(.blocksUnread(online: false)) == MissingRecord.unresolved(.offline, .tracker))
        #expect(MissingRecord.someoneElses(.blocksUnread(online: true)) == MissingRecord.unresolved(.failed, .tracker))
        #expect(MissingRecord.someoneElses(.failed).line == "Its owner’s server didn’t answer. Try again in a moment.")
        #expect(MissingRecord.someoneElses(.missing).line == "It may have been deleted, or the link is wrong.")
        #expect(MissingRecord.someoneElses(.otherKind).line == "It isn’t a kind of tracker this app can show.")
        #expect(MissingRecord.someoneElses(.space(.other, why: "Only its group sees it.")).title == "This tracker can’t be shown")
        #expect(MissingRecord.someoneElses(.space(.offline, why: "w")).why == .offline)
        #expect(MissingRecord.someoneElses(.space(.failed, why: "w")) == MissingRecord(.failed, "This tracker didn’t load", "w"))
        // It always follows the loading page, so it is always announced.
        for reason in [MissingRecord.Remote.missing, .otherKind, .failed, .offline, .space(.other, why: "")] {
            #expect(MissingRecord.someoneElses(reason).announced)
        }
    }
}
