// 13-screens-social-you.md §6.10: a group's rules in their order, that order as
// it is changed, and the editor of one. What every sheet does with its press is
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

    private func ordered(_ model: AtGroupRulesModel) -> [String] { model.ordered.map(\.title) }

    @Test func theList() async throws {
        let (sheet, model) = try await open()
        #expect(model.page == .list && model.words.title == "Rules" && model.words.go == "Add a rule" && model.phase == .ready)
        #expect(titles(model) == ["Be kind", "Be on time", "Bring water"] && model.hasOrder)
        #expect(model.rules.map(model.place) == ["1 of 3", "2 of 3", "3 of 3"])
        // Nothing moves, saves or goes from here.
        #expect(model.move("3krule0", by: 1) == nil && !model.canSaveOrder && !model.hasRemove)
        await model.saveOrder()
        await model.remove()
        #expect(ordered(model) == titles(model) && sheet.backend.takeCalls().isEmpty && sheet.said.isEmpty)
        model.stop()
    }

    /// A move is this device's alone until Save, which sends them all at once.
    @Test func theirOrder() async throws {
        let (sheet, model) = try await open()
        model.openOrder()
        #expect(model.page == .order && model.words == AtGroupAdmin.ruleOrder && !model.canSaveOrder)
        #expect(model.move("3krule0", by: -1) == nil && model.move("3krule2", by: 1) == nil, "an end")
        #expect(model.move("3krule2", by: -1) == "Bring water moved to 2 of 3.")
        #expect(model.move("3krule2", by: -1) == "Bring water moved to 1 of 3.")
        #expect(model.move("3krule0", by: 1) == "Be kind moved to 3 of 3.")
        #expect(ordered(model) == ["Bring water", "Be on time", "Be kind"] && model.ordered.map(model.place) == ["1 of 3", "2 of 3", "3 of 3"])
        #expect(titles(model) == ["Be kind", "Be on time", "Bring water"] && model.canSaveOrder)
        // One that isn't there any more.
        #expect(model.move("3kgone", by: 1) == nil && model.place(of: AtGroupRule(rkey: "3kgone", title: "Gone")).isEmpty)
        // Dragged, and back where they were: there is nothing to save.
        #expect(model.drop("3krule0", before: "3krule2") == "Be kind moved to 1 of 3.")
        #expect(model.drop("3krule0", before: "3krule2") == nil)
        #expect(model.drop("3krule2", before: nil) == "Bring water moved to 3 of 3." && !model.canSaveOrder)
        await model.saveOrder()
        #expect(model.page == .order && sheet.backend.takeCalls().isEmpty)

        _ = model.move("3krule0", by: 1)
        await model.saveOrder()
        #expect(model.page == .list && titles(model) == ["Be on time", "Be kind", "Bring water"])
        #expect(written(sheet, "3krule0")[2] == 1 && written(sheet, "3krule1")[2] == 0)
        #expect(sheet.said.isEmpty && sheet.refusals.isEmpty)

        // Back drops it.
        model.openOrder()
        _ = model.move("3krule0", by: 1)
        model.back()
        model.openOrder()
        #expect(ordered(model) == titles(model))
        model.stop()
    }

    /// While it is saved nothing else moves. Refused, it stays as it was left,
    /// though half of it was written.
    @Test func anOrderRefused() async throws {
        let (sheet, model) = try await open()
        model.openOrder()
        _ = model.move("3krule0", by: 1)
        _ = model.move("3krule0", by: 1)
        let gate = sheet.backend.hold(put)
        async let saved: Void = model.saveOrder()
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.isSaving && !model.isRemoving)
        #expect(model.move("3krule0", by: -1) == nil && model.drop("3krule0", before: "3krule1") == nil)
        sheet.backend.refuse(put, 502, once: true)
        gate.open()
        await saved
        #expect(sheet.refusals == ["error Couldn’t save the order."] && !model.isSaving)
        #expect(model.page == .order && ordered(model) == ["Be on time", "Bring water", "Be kind"] && model.canSaveOrder)
        #expect(written(sheet, "3krule1")[2] == 0 && titles(model) == ["Be kind", "Be on time", "Bring water"], "read again")
        await model.saveOrder()
        #expect(model.page == .list && titles(model) == ["Be on time", "Bring water", "Be kind"])
    }

    /// Stopped after its first write, it leaves two rules with one number, whose
    /// keys may put them as they were asked for. That isn't saved: Save stays on,
    /// and writes the rest.
    @Test func anOrderHalfSaved() async throws {
        let (sheet, model) = try await open()
        model.openOrder()
        _ = model.move("3krule0", by: 1)
        await model.saveOrder()
        model.openOrder()
        _ = model.move("3krule0", by: -1)
        let gate = sheet.backend.hold(put)
        async let saved: Void = model.saveOrder()
        await sheet.rig.settle { gate.isWaiting }
        sheet.backend.refuse(put, 502, once: true)
        gate.open()
        await saved
        #expect(sheet.refusals == ["error Couldn’t save the order."] && model.page == .order)
        #expect(titles(model) == ordered(model) && written(sheet, "3krule0")[2] == 0 && written(sheet, "3krule1")[2] == 0, "both the first")
        #expect(model.canSaveOrder)
        await model.saveOrder()
        #expect(model.page == .list && titles(model) == ["Be kind", "Be on time", "Bring water"] && written(sheet, "3krule1")[2] == 1)
        model.openOrder()
        #expect(!model.canSaveOrder, "the next one starts anew")

        // Refused, then dropped.
        _ = model.move("3krule0", by: 1)
        sheet.backend.refuse(put, 502, once: true)
        await model.saveOrder()
        #expect(model.page == .order && model.canSaveOrder)
        model.back()
        model.openOrder()
        #expect(!model.canSaveOrder)
    }

    /// The last two become one while their order is changed: back at the list.
    @Test func noOrderLeft() async throws {
        let (sheet, model) = try await open()
        model.openOrder()
        _ = model.move("3krule0", by: 1)
        sheet.set { $0.roster?.rules.removeLast(2) }
        #expect(model.page == .list && !model.hasOrder)
        await model.saveOrder()
        #expect(sheet.backend.takeCalls().isEmpty)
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
        #expect(model.page == .editor(rule: rule.rkey) && model.title == "Have some fun" && !model.isSaving)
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

    /// Another admin wrote, moved, added or took away rules since they were read
    /// here. The order is the one left here, each rule with the words it has now.
    @Test func orderedOverAnothersChange() async throws {
        let (sheet, model) = try await open()
        model.openOrder()
        _ = model.move("3krule1", by: -1)
        elsewhere(sheet, "3krule1", "Be on time", 1, "By seven.")
        await model.saveOrder()
        #expect(written(sheet, "3krule1") == ["Be on time", "By seven.", 0] && titles(model) == ["Be on time", "Be kind", "Bring water"])

        // Elsewhere: a new first one, and water before it.
        model.openOrder()
        _ = model.move("3krule0", by: 1)
        for (rkey, title, order) in [("3krule2", "Bring water", 0), ("3knew", "Warm up", 1), ("3krule1", "Be on time", 2), ("3krule0", "Be kind", 3)] { elsewhere(sheet, rkey, title, order) }
        await model.saveOrder()
        #expect(titles(model) == ["Be on time", "Bring water", "Be kind", "Warm up"], "a new one comes after the others")

        // One of them went, before Save and with the page up.
        model.openOrder()
        _ = model.move("3krule0", by: -1)
        sheet.backend.edit { $0.delete(Deed.members, crew, AtGrp.rule, "3krule2") }
        await model.saveOrder()
        #expect(titles(model) == ["Be on time", "Be kind", "Warm up"] && sheet.backend.record(Deed.members, crew, AtGrp.rule, "3krule2") == nil)
        model.openOrder()
        _ = model.move("3knew", by: -1)
        sheet.set { $0.roster?.rules.removeAll { $0.rkey == "3krule0" } }
        #expect(ordered(model) == ["Be on time", "Warm up"] && !model.canSaveOrder)
        sheet.set { $0.roster?.rules.insert(AtGroupRule(rkey: "3krule4", title: "Lights"), at: 0) }
        #expect(ordered(model) == ["Be on time", "Warm up", "Lights"] && model.canSaveOrder)
        model.back()

        // They put them so already: nothing is written.
        await sheet.cx.groups.loadRoster(crew)
        model.openOrder()
        _ = model.move("3knew", by: -1)
        elsewhere(sheet, "3knew", "Warm up", 1)
        elsewhere(sheet, "3krule0", "Be kind", 4)
        _ = sheet.backend.takeCalls()
        await model.saveOrder()
        #expect(model.page == .list && titles(model) == ["Be on time", "Warm up", "Be kind"])
        #expect(!sheet.backend.takeCalls().contains { $0.hasSuffix("putRecord") } && sheet.refusals.isEmpty)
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

    /// From its editor, and back at the list. One press at a time, whichever.
    @Test func removed() async throws {
        let (sheet, model) = try await open()
        model.open(nil)
        #expect(!model.hasRemove)
        model.open(model.rules[0])
        #expect(model.hasRemove)
        sheet.backend.refuse(delete, 502, once: true)
        await model.remove()
        #expect(sheet.refusals == ["error Couldn’t remove the rule."] && model.page == .editor(rule: "3krule0") && titles(model).count == 3)
        let gate = sheet.backend.hold(delete)
        async let gone: Void = model.remove()
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.isSaving && model.isRemoving)
        let asked = sheet.backend.calls.count
        #expect(await model.save() == .stay)
        #expect(sheet.backend.calls.count == asked)
        gate.open()
        await gone
        #expect(!model.isRemoving && model.page == .list && titles(model) == ["Be on time", "Bring water"])
        #expect(sheet.said == ["success Be kind is gone."])

        model.open(model.rules[0])
        model.title = "Be early"
        let save = sheet.backend.hold(put)
        async let saved = model.save()
        await sheet.rig.settle { save.isWaiting }
        #expect(model.isSaving && !model.isRemoving)
        await model.remove()
        save.open()
        _ = await saved
        #expect(titles(model) == ["Be early", "Bring water"])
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
        #expect(model.isSaving)
        model.back()
        model.open(nil)
        gate.open()
        _ = await saved
        #expect(model.page == .editor(rule: nil) && titles(model).first == "Be very kind")
        model.back()

        // Nor does an order's, saved or refused, whichever page is up by then.
        for isRefused in [false, true] {
            model.openOrder()
            _ = model.move("3krule0", by: 1)
            let gate = sheet.backend.hold(put)
            async let saved: Void = model.saveOrder()
            await sheet.rig.settle { gate.isWaiting }
            model.back()
            if isRefused { model.openOrder() } else { model.open(nil) }
            if isRefused { sheet.backend.refuse(put, 502, once: true) }
            gate.open()
            await saved
            #expect(model.page == (isRefused ? .order : .editor(rule: nil)) && !model.canSaveOrder)
            #expect(titles(model) == ["Be on time", "Be very kind", "Bring water"])
            #expect(sheet.refusals == (isRefused ? ["error Couldn’t save the order."] : []))
            model.back()
        }
    }

    /// The last one taken away leaves a list that says so.
    @Test func none() async throws {
        let (sheet, model) = try await open()
        for rule in model.rules {
            model.open(rule)
            await model.remove()
        }
        #expect(model.rules.isEmpty && model.page == .list && !model.hasOrder && model.phase == .ready && !model.isOver && sheet.said.count == 3)
    }
}
