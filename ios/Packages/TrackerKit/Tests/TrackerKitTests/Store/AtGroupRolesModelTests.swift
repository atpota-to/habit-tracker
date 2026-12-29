// 13-screens-social-you.md §6.10: a group's roles and the editor of one. What
// every sheet does with its press is `AtGroupSheetModelsTests`'.

import Foundation
import Testing
@testable import TrackerKit

private typealias Deed = AtGroupDeed
private let crew = Deed.crew, alex = Deed.alex, blair = Deed.blair
private let put = "com.atproto.space.putRecord", delete = "com.atproto.space.deleteRecord", describe = "org.atgrp.internal.getGroup"

@MainActor struct AtGroupRolesModelTests {
    private func open() async throws -> (AtGroupSheetRig, AtGroupRolesModel) {
        let sheet = try await AtGroupSheetRig.open(), model = AtGroupRolesModel(sheet.cx, group: crew)
        model.start()
        await sheet.settle()
        sheet.clear()
        return (sheet, model)
    }

    private func open(_ model: AtGroupRolesModel) -> Set<AtGroupCapability.ID> { Set(model.capabilities.filter(\.isOpen).map(\.id)) }
    private func on(_ model: AtGroupRolesModel) -> Set<AtGroupCapability.ID> { Set(model.capabilities.filter(\.isOn).map(\.id)) }

    /// Alex holds `lead`, which is let do this much.
    private func lead(_ sheet: AtGroupSheetRig, _ permissions: [String], gives: [String]) {
        sheet.set { entry in
            entry.roster?.roles.insert(AtGroupRole(id: "lead", permissions: permissions, canAssign: gives), at: 1)
            for at in entry.roster?.members.indices ?? 0 ..< 0 where entry.roster?.members[at].did == alex { entry.roster?.members[at].roles = ["member", "lead"] }
        }
    }

    // MARK: The list

    @Test func theList() async throws {
        let (sheet, model) = try await open()
        #expect(model.page == .list && model.words.title == "Roles" && model.words.go == "New role" && model.canMake && model.note == nil)
        #expect(model.rows.map(\.title) == ["Admin", "Captain", "Member"] && model.rows.map(\.value) == ["1 person", "Nobody", "2 people"])
        #expect(!model.rows.contains { !$0.isEditable })

        // Roles that give only some of the others change only those.
        lead(sheet, [AtGrp.PermissionSet.admin], gives: ["captain"])
        #expect(model.rows.filter(\.isEditable).map(\.id) == ["captain"] && model.note == "You can change only the roles yours let you give.")
        model.open("member")
        #expect(model.page == .list)
        model.open("captain")
        #expect(model.page == .editor(role: "captain"))
    }

    /// Someone who gives roles without changing what they allow: only a list.
    @Test func onlyToLookAt() async throws {
        let (sheet, model) = try await open()
        lead(sheet, [AtGrp.PermissionSet.members], gives: ["captain"])
        #expect(!model.isOver && !model.canMake && model.rows.allSatisfy { !$0.isEditable } && model.note != nil)
        model.open(nil)
        #expect(model.page == .list)
        #expect(await model.save() == .stay)
        #expect(sheet.backend.takeCalls().isEmpty)
    }

    // MARK: Making one

    @Test func aNewRole() async throws {
        let (sheet, model) = try await open()
        model.open(nil)
        #expect(model.words.title == "New role" && model.words.go == "Make the role" && model.nameHint == nil && !model.hasRemove && model.others == nil)
        #expect(await model.save() == .fix("name"))
        #expect(model.nameError != nil && sheet.backend.takeCalls().isEmpty)
        // One there already.
        model.name = "Captain"
        #expect(await model.save() == .fix("name"))
        model.name = "Pace setter"
        model.about = "Leads the long runs"
        model.isDefault = true
        #expect(model.nameError == nil && model.nameHint == "Its id: pace-setter")

        model.set(.members, on: true)
        #expect(model.gives.map(\.id) == ["*", "admin", "captain", "member"] && model.gives.allSatisfy { !$0.isOn })
        model.setGives("captain", on: true)
        #expect(await model.save() == .stay)
        #expect(sheet.said == ["success Pace setter is a role now."] && model.page == .list && model.rows.contains { $0.title == "Pace setter" })
        let made = sheet.backend.record(Deed.members, crew, AtGrp.role, "pace-setter")
        #expect(made?["displayName"] == "Pace setter" && made?["description"] == "Leads the long runs" && made?["default"] == true)
        #expect(made?["permissions"] == [.string(AtGrp.PermissionSet.members)] && made?["canAssign"] == ["captain"])

        // The next one starts empty.
        model.open(nil)
        #expect(model.name.isEmpty && model.about.isEmpty && !model.isDefault && on(model).isEmpty && model.nameError == nil)
        model.stop()
    }

    // MARK: What it can do

    /// What may be given is the host's to say. Until it has, nothing can be
    /// ticked; where it doesn't say, it is what this account's own roles hold.
    @Test func whatMayBeGiven() async throws {
        let sheet = try await AtGroupSheetRig.open()
        sheet.set { $0.detail = .unread }
        let model = AtGroupRolesModel(sheet.cx, group: crew), gate = sheet.backend.hold(describe)
        model.start()
        model.open("captain")
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.isAsking && open(model).isEmpty)
        model.set(.members, on: true)
        #expect(on(model).isEmpty)
        gate.open()
        await sheet.rig.settle { !model.isAsking }
        #expect(open(model) == [.admin, .members])
        model.set(.members, on: true)
        model.set(.basic, on: true)
        #expect(on(model) == [.members])
        model.stop()

        // It doesn't answer.
        sheet.set { $0.detail = .unread }
        sheet.backend.refuse(describe, 502)
        let other = AtGroupRolesModel(sheet.cx, group: crew)
        other.start()
        await sheet.rig.settle { !other.isAsking }
        other.open("captain")
        #expect(open(other) == [.admin, .basic, .members, .moderate, .admit, .invite])
        #expect(sheet.refusals.isEmpty && sheet.said.isEmpty)
        other.stop()

        // It is asked again the next time.
        sheet.backend.accept(describe)
        let again = AtGroupRolesModel(sheet.cx, group: crew)
        again.start()
        await sheet.rig.settle { if case .says = sheet.crew?.detail { true } else { false } }
        again.open("captain")
        #expect(open(again) == [.admin, .members])
        again.stop()
    }

    @Test func whichRolesItGives() async throws {
        let (sheet, model) = try await open()
        model.open("captain")
        #expect(model.gives.map(\.id) == ["*", "admin", "member"], "never itself")
        model.setGives("member", on: true)
        model.setGives("*", on: true)
        #expect(model.gives.map(\.id) == ["*"] && model.gives.allSatisfy(\.isOn))
        model.setGives("*", on: false)
        #expect(model.gives.count == 3)

        // Someone who may give only one can't let it give more.
        model.back()
        sheet.set { $0.roster?.roles.append(AtGroupRole(id: "coach")) }
        lead(sheet, [AtGrp.PermissionSet.admin], gives: ["captain", "coach"])
        model.open("captain")
        #expect(model.gives.map(\.id) == ["coach"])
        model.setGives("*", on: true)
        model.setGives("admin", on: true)
        #expect(model.gives.map(\.isOn) == [false])
    }

    /// What the app doesn't name stays as it is.
    @Test func whatItDoesNotName() async throws {
        let (sheet, model) = try await open()
        sheet.backend.edit { state in
            state.put(["$type": .string(AtGrp.role), "displayName": "Captain", "permissions": ["repo:org.example.thing"], "canAssign": []],
                      Deed.members, crew, AtGrp.role, "captain")
        }
        _ = await sheet.rig.store.loadRoster(crew)
        model.open("captain")
        #expect(model.others == "It has one more permission this app doesn’t name. It stays as it is." && model.name == "Captain")
        model.set(.admin, on: true)
        #expect(await model.save() == .stay)
        #expect(sheet.said == ["success Captain is saved."])
        let saved = sheet.backend.record(Deed.members, crew, AtGrp.role, "captain")?["permissions"]?.arrayValue?.compactMap(\.stringValue) ?? []
        #expect(Set(saved) == ["repo:org.example.thing", AtGrp.PermissionSet.admin])
    }

    // MARK: Changed elsewhere

    /// Another admin changed the role since it was read here: what was changed
    /// in the editor is written, and the rest is as they left it.
    @Test func overAnothersChange() async throws {
        let backend = Deed.world()
        func write(_ name: String?, _ about: String, _ permissions: [JSONValue], _ gives: [JSONValue]) {
            var record: JSONObject = ["$type": .string(AtGrp.role), "description": .string(about), "permissions": .array(permissions), "canAssign": .array(gives)]
            record["displayName"] = name.map(JSONValue.string)
            backend.edit { $0.put(record, Deed.members, crew, AtGrp.role, "captain") }
        }
        write("Captain", "", [.string(AtGrp.PermissionSet.members), "repo:org.example.old"], ["captain", "member"])
        let sheet = try await AtGroupSheetRig.open(backend), model = AtGroupRolesModel(sheet.cx, group: crew)
        model.start()
        await sheet.settle()
        model.open("captain")
        model.about = "Leads the Saturday run."
        model.set(.admin, on: true)
        model.setGives("member", on: false)
        // Elsewhere: no name of its own any more, it can't manage members, and may give admin.
        write(nil, "Runs it", ["repo:org.example.new"], ["member", "admin"])
        #expect(await model.save() == .stay)
        #expect(backend.record(Deed.members, crew, AtGrp.role, "captain") == [
            "$type": .string(AtGrp.role), "description": "Leads the Saturday run.", "permissions": [.string(AtGrp.PermissionSet.admin), "repo:org.example.new"],
            "canAssign": ["admin"],
        ])
        #expect(sheet.crew?.roster?.role("captain")?.name == "Captain" && sheet.crew?.roster?.role("captain")?.canAssign == ["admin"] && model.page == .list)
        model.stop()
    }

    @Test func goneOrMadeMeanwhile() async throws {
        let (sheet, model) = try await open()
        model.open("captain")
        model.name = "Skipper"
        sheet.backend.edit { $0.delete(Deed.members, crew, AtGrp.role, "captain") }
        #expect(await model.save() == .stay)
        #expect(sheet.refusals == ["error That role is gone."] && sheet.said.isEmpty && model.page == .list && !model.rows.contains { $0.id == "captain" })
        #expect(sheet.backend.record(Deed.members, crew, AtGrp.role, "captain") == nil)

        // A new one, by the name of one made since.
        sheet.clear()
        model.open(nil)
        model.name = "Coach"
        let theirs: JSONObject = ["$type": .string(AtGrp.role), "displayName": "Coach", "permissions": [.string(AtGrp.PermissionSet.members)], "canAssign": []]
        sheet.backend.edit { $0.put(theirs, Deed.members, crew, AtGrp.role, "coach") }
        #expect(await model.save() == .stay)
        #expect(sheet.refusals == ["error There’s a role with that name already."] && model.page == .editor(role: nil) && model.name == "Coach")
        #expect(sheet.backend.record(Deed.members, crew, AtGrp.role, "coach") == theirs)
    }

    // MARK: Taking one away

    @Test func takingOneAway() async throws {
        let (sheet, model) = try await open()
        model.open("admin")
        #expect(model.hasRemove && model.removeProblem == "One person has this role. Take it off them first.")
        await model.remove()
        #expect(sheet.backend.takeCalls().isEmpty && model.page == .editor(role: "admin"))
        model.open("member")
        #expect(!model.hasRemove)
        await model.remove()
        #expect(sheet.backend.takeCalls().isEmpty)

        model.open("captain")
        #expect(model.removeProblem == nil)
        let gate = sheet.backend.hold(delete)
        async let gone: Void = model.remove()
        await sheet.rig.settle { gate.isWaiting }
        #expect(model.isRemoving && model.isSaving)
        #expect(await model.save() == .stay)
        gate.open()
        await gone
        #expect(!model.isRemoving && model.page == .list && model.rows.map(\.id) == ["admin", "member"])

        // Refused, it stays in the editor.
        model.open(nil)
        model.name = "Coach"
        _ = await model.save()
        model.open("coach")
        sheet.backend.refuse(delete, 502)
        await model.remove()
        #expect(model.page == .editor(role: "coach") && !model.isRemoving && !model.isSaving)
    }

    /// The editor goes with its role, wherever that was taken away.
    @Test func theRoleGoes() async throws {
        let (sheet, model) = try await open()
        model.open("captain")
        sheet.set { $0.roster?.roles.removeAll { $0.id == "captain" } }
        #expect(model.page == .list && !model.isOver)
        #expect(await model.save() == .stay)
        #expect(sheet.backend.takeCalls().isEmpty)
    }

    /// Back while one is being saved: the answer doesn't close the next.
    @Test func backWhileItSaves() async throws {
        let (sheet, model) = try await open()
        model.open("captain")
        model.name = "Skipper"
        let gate = sheet.backend.hold(put)
        async let saved = model.save()
        await sheet.rig.settle { gate.isWaiting }
        model.back()
        model.open("member")
        gate.open()
        _ = await saved
        #expect(sheet.said == ["success Skipper is saved."] && model.page == .editor(role: "member") && model.name == "Member")
    }
}
