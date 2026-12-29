// 13-screens-social-you.md §6.10: a group's rules in their order, and the
// editor of one. What every sheet does with its press is
// `AtGroupSheetModelsTests`'.

import Foundation
import Testing
@testable import TrackerKit

private typealias Deed = AtGroupDeed
private let crew = Deed.crew
private let put = "com.atproto.space.putRecord", delete = "com.atproto.space.deleteRecord"

@MainActor struct AtGroupRulesModelTests {
    private func open() async throws -> (AtGroupSheetRig, AtGroupRulesModel) {
        let sheet = try await AtGroupSheetRig.open(), model = AtGroupRulesModel(sheet.cx, group: crew)
        model.start()
        return (sheet, model)
    }

    private func titles(_ model: AtGroupRulesModel) -> [String] { model.rules.map(\.title) }

    @Test func theirOrder() async throws {
        let (sheet, model) = try await open()
        #expect(model.page == .list && model.words.title == "Rules" && model.words.go == "Add a rule" && model.phase == .ready)
        #expect(titles(model) == ["Be kind", "Be on time", "Bring water"])
        #expect(model.rules.map(model.canMoveUp) == [false, true, true] && model.rules.map(model.canMoveDown) == [true, true, false])
        #expect(model.rules.map(model.place) == ["1 of 3", "2 of 3", "3 of 3"])
        #expect(await model.moveUp(model.rules[0]) == nil)
        #expect(await model.moveDown(model.rules[2]) == nil)
        #expect(sheet.backend.takeCalls().isEmpty)

        // The list shows it, and VoiceOver is told.
        #expect(await model.moveUp(model.rules[2]) == "Bring water moved to 2 of 3.")
        #expect(titles(model) == ["Be kind", "Bring water", "Be on time"])
        await model.moveDown(model.rules[0])
        #expect(titles(model) == ["Bring water", "Be kind", "Be on time"])
        // One that isn't there any more.
        let gone = AtGroupRule(rkey: "3kgone", title: "Gone")
        #expect(!model.canMoveUp(gone) && !model.canMoveDown(gone))
        #expect(await model.moveDown(gone) == nil && model.place(of: gone).isEmpty)
        #expect(sheet.said.isEmpty && sheet.refusals.isEmpty)
        model.stop()
    }

    /// Only the button pressed is busy; the others do nothing meanwhile.
    @Test func oneAtATime() async throws {
        let (sheet, model) = try await open(), first = model.rules[0], last = model.rules[2]
        let gate = sheet.backend.hold(put)
        async let moved = model.moveUp(last)
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.busy == .up(last.rkey) && model.isSaving)
        let asked = sheet.backend.calls.count
        await model.remove(first)
        await model.moveDown(first)
        #expect(sheet.backend.calls.count == asked && model.busy == .up(last.rkey))
        gate.open()
        #expect(await moved == "Bring water moved to 2 of 3.")
        #expect(model.busy == nil && titles(model) == ["Be kind", "Bring water", "Be on time"])

        await model.remove(first)
        #expect(sheet.said == ["success Be kind is gone."] && titles(model) == ["Bring water", "Be on time"])
    }

    @Test func aRulesWords() async throws {
        let (sheet, model) = try await open()
        model.open(nil)
        #expect(model.page == .editor(rule: nil) && model.words == AtGroupAdmin.ruleEditor(isNew: true) && model.title.isEmpty)
        #expect(await model.save() == .fix("title"))
        #expect(model.titleError != nil && sheet.backend.takeCalls().isEmpty)
        model.title = "Have fun"
        model.text = "Or else"
        #expect(model.titleError == nil)
        #expect(await model.save() == .stay)
        #expect(model.page == .list && titles(model).last == "Have fun" && sheet.said.isEmpty)

        let rule = try #require(model.rules.last)
        model.open(rule)
        #expect(model.words == AtGroupAdmin.ruleEditor(isNew: false) && model.title == "Have fun" && model.text == "Or else")
        model.title = "Have some fun"
        // Refused, it stays with what was typed.
        sheet.backend.refuse(put, 502, once: true)
        #expect(await model.save() == .stay)
        #expect(model.page == .editor(rule: rule.rkey) && model.title == "Have some fun" && model.busy == nil)
        #expect(await model.save() == .stay)
        #expect(model.page == .list && titles(model) == ["Be kind", "Be on time", "Bring water", "Have some fun"])

        // Back keeps nothing.
        model.open(rule)
        model.title = "No"
        model.back()
        model.open(model.rules.last)
        #expect(model.title == "Have some fun")
    }

    private func elsewhere(_ sheet: AtGroupSheetRig, _ rkey: String, _ title: String, _ order: Int, _ text: String = "") {
        sheet.backend.edit { $0.put(["$type": .string(AtGrp.rule), "title": .string(title), "text": .string(text), "order": .int(order)], Deed.members, crew, AtGrp.rule, rkey) }
    }
    private func written(_ sheet: AtGroupSheetRig, _ rkey: String) -> [JSONValue?] {
        let rule = sheet.backend.record(Deed.members, crew, AtGrp.rule, rkey)
        return [rule?["title"], rule?["text"], rule?["order"]]
    }

    /// Another admin wrote, moved or took away rules since they were read
    /// here. A move writes each rule with the words it has now, past the ones
    /// it was moved past.
    @Test func movedOverAnothersChange() async throws {
        let (sheet, model) = try await open()
        elsewhere(sheet, "3krule1", "Be on time", 1, "By seven.")
        await model.moveUp(model.rules[1])
        #expect(written(sheet, "3krule1") == ["Be on time", "By seven.", 0] && titles(model) == ["Be on time", "Be kind", "Bring water"])

        // Elsewhere: a new first one, and water before it.
        for (rkey, title, order) in [("3knew", "Warm up", 0), ("3krule2", "Bring water", 1), ("3krule1", "Be on time", 2), ("3krule0", "Be kind", 3)] { elsewhere(sheet, rkey, title, order) }
        await model.moveUp(model.rules[1])
        #expect(titles(model) == ["Warm up", "Bring water", "Be kind", "Be on time"])

        // The one it was to go past went.
        sheet.backend.edit { $0.delete(Deed.members, crew, AtGrp.rule, "3krule2") }
        _ = sheet.backend.takeCalls()
        #expect(await model.moveUp(model.rules[2]) == nil)
        #expect(titles(model) == ["Warm up", "Be kind", "Be on time"] && !sheet.backend.takeCalls().contains { $0.hasSuffix("putRecord") })

        // Itself.
        sheet.backend.edit { $0.delete(Deed.members, crew, AtGrp.rule, "3krule0") }
        await model.moveDown(model.rules[1])
        #expect(titles(model) == ["Warm up", "Be on time"] && sheet.refusals == ["error Couldn’t move the rule.", "error That rule is gone."])
        #expect(sheet.backend.record(Deed.members, crew, AtGrp.rule, "3krule0") == nil)
    }

    /// So does the editor: only the field changed in it is written, where the
    /// rule is now.
    @Test func editedOverAnothersChange() async throws {
        let (sheet, model) = try await open()
        model.open(model.rules[1])
        model.title = "Be early"
        elsewhere(sheet, "3krule1", "Be on time", 5, "By seven.")
        #expect(await model.save() == .stay)
        #expect(written(sheet, "3krule1") == ["Be early", "By seven.", 5] && titles(model).last == "Be early")

        // A new one goes after them all, whatever their numbers.
        model.open(nil)
        model.title = "Have fun"
        #expect(await model.save() == .stay)
        #expect(titles(model) == ["Be kind", "Bring water", "Be early", "Have fun"])

        model.open(model.rules[0])
        model.text = "Always"
        sheet.backend.edit { $0.delete(Deed.members, crew, AtGrp.rule, "3krule0") }
        #expect(await model.save() == .stay)
        #expect(sheet.refusals == ["error That rule is gone."] && model.page == .list && sheet.backend.record(Deed.members, crew, AtGrp.rule, "3krule0") == nil)
    }

    /// Its rule was taken away on another device: back at the list.
    @Test func theRuleGoes() async throws {
        let (sheet, model) = try await open()
        model.open(model.rules[1])
        sheet.set { $0.roster?.rules.remove(at: 1) }
        #expect(model.page == .list)
        #expect(await model.save() == .stay)
        #expect(sheet.backend.takeCalls().isEmpty)
    }

    /// Back while one is being saved: the answer doesn't close the next.
    @Test func backWhileItSaves() async throws {
        let (sheet, model) = try await open()
        model.open(model.rules[0])
        model.title = "Be very kind"
        let gate = sheet.backend.hold(put)
        async let saved = model.save()
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.busy == .save)
        model.back()
        model.open(nil)
        gate.open()
        _ = await saved
        #expect(model.page == .editor(rule: nil) && titles(model).first == "Be very kind")
    }

    /// The last one taken away leaves a list that says so.
    @Test func none() async throws {
        let (sheet, model) = try await open()
        for rule in model.rules { await model.remove(rule) }
        #expect(model.rules.isEmpty && model.phase == .ready && !model.isOver && sheet.said.count == 3)
    }
}
