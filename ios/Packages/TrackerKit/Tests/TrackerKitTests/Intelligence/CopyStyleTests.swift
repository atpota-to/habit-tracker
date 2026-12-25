// docs/ios/port/22-foundation-models.md §11.0 rule 4: a model's words tidied
// to the app's copy (spec §7), or turned down.

import Testing
@testable import TrackerKit

@Suite struct CopyStyleTests {
    @Test(arguments: [
        ("Nice work!", "Nice work."),
        ("Three runs!!! Keep going!", "Three runs. Keep going."),
        ("Did you run?!", "Did you run?"),
        ("Did you run!?", "Did you run?"),
        ("Sleep — the long kind", "Sleep, the long kind"),
        ("Sleep–the long kind", "Sleep, the long kind"),
        ("Aim for 7–9 hours", "Aim for 7 to 9 hours"),
        ("How's your mood?", "How’s your mood?"),
        ("  How far\ndid you run?  ", "How far did you run?"),
        ("Low-fat, 5 km", "Low-fat, 5 km"),
        ("", ""),
    ])
    func cleaned(_ text: String, _ clean: String) {
        #expect(CopyStyle.clean(text) == clean)
        #expect(CopyStyle.clean(clean) == clean, "cleaning twice changes nothing")
    }

    @Test func titleCase() {
        #expect(CopyStyle.violations("Did You Run Today?") == [.titleCase])
        #expect(CopyStyle.violations("How Was Your Sleep today?") == [.titleCase])
        for fine in ["Did you run today?", "Did you play Elden Ring today?", "How was Monday?", "Run", "Reading Dune"] {
            #expect(CopyStyle.violations(fine).isEmpty, "\(fine)")
        }
    }

    @Test func aFigureSaysOfWhat() {
        for bare in ["Did you reach 20?", "You are at 12.5, nearly there", "Between 7 and 9?", "7-9?"] {
            #expect(CopyStyle.violations(bare) == [.bareFigure], "\(bare)")
        }
        for fine in ["Did you drink 8 glasses?", "Did you run 5k?", "Up 20% this week", "In bed by 22:30?", "7 to 9 hours?", "1,250 kg moved"] {
            #expect(CopyStyle.violations(fine).isEmpty, "\(fine)")
        }
    }

    @Test(arguments: [
        ("How far did you run?", "How far did you run?"),
        ("how far did you run?", "How far did you run?"),
        ("\"How far did you run?\"", "How far did you run?"),
        ("“How’s your mood today?”", "How’s your mood today?"),
        ("How did you sleep?!", "How did you sleep?"),
        ("Coffee — how many cups?", "Coffee, how many cups?"),
    ])
    func aQuestionKept(_ text: String, _ question: String) {
        #expect(CopyStyle.question(text) == question)
    }

    @Test(arguments: [
        "", "?", "  ", "How far you ran.", "Log your run", "Did You Run Today?", "Did you reach 20?",
        "You ran. How far?", "Did you run? How far?", "123?",
    ])
    func aQuestionTurnedDown(_ text: String) {
        #expect(CopyStyle.question(text) == nil)
    }

    @Test func aQuestionsLength() {
        let most = "Did \(String(repeating: "a", count: 115))?"
        #expect(most.count == 120 && CopyStyle.question(most) == most)
        #expect(CopyStyle.question("Did a\(most.dropFirst(4))") == nil)
        // Counted as a person counts them.
        #expect(CopyStyle.question("Did \(String(repeating: "👨‍👩‍👧", count: 114))a?") != nil)
    }

    @Test(arguments: [
        ("Drink Water", "i want to drink more water", "Drink water"),
        ("Guitar Practice", "guitar", "Guitar practice"),
        ("Walk New York", "walks in New York", "Walk New York"),
        ("Read NYT", "read the nyt", "Read NYT"),
        ("run", "", "Run"),
        ("Water!", "water", "Water"),
        ("Water:\nvisibility: public", "water", "Water: visibility: public"),
        ("  ", "water", ""),
    ])
    func aName(_ text: String, _ typed: String, _ name: String) {
        #expect(CopyStyle.name(text, typed: typed) == name)
    }
}
