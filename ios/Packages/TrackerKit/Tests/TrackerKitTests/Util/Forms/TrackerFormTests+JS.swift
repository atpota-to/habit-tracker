import Foundation
import Testing
@testable import TrackerKit

/// `TrackerForm` against what the web's own trackerForm.js answered for the
/// drafts, stored trackers and smaller cases of the `js-tracker-form-*.json`
/// fixtures (tracker-form.mjs). A JS draft is read with
/// `JSDraftsFixture.draft`, a record with `RepoRecord(persisted:)`, and each
/// answer compared as written JSON, by code unit.
extension TrackerFormTests {
    typealias F = JSDraftsFixture

    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`tracker-form.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_TRACKER_FORM_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load(_ name: String) throws -> JSONObject {
        let url: URL
        if let override {
            url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        } else {
            url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        }
        return try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue, "\(name).json is no object")
    }

    static func rows(_ value: JSONValue?) -> [JSONObject] {
        (value?.arrayValue ?? []).compactMap(\.objectValue)
    }

    static func record(_ json: JSONValue?, collection: String = TrackerCollection.number.nsid) throws -> TrackerRef {
        try RepoRecord(persisted: try #require(json?.objectValue, "no record"), defaultCollection: collection, did: "did:plc:test")
    }

    /// A list of strings as JSON, for comparing as text.
    static func strings(_ list: [String]) -> JSONValue {
        .array(list.map(JSONValue.string))
    }

    // MARK: Swift answers as the JS writes them

    /// A shape with every key (shapeOut in the exporter); an id that is `""`
    /// (a row the JS gave a TID) is `*new*`.
    static func json(_ s: DraftShape) -> JSONValue {
        func renewed(_ raw: JSONObject) -> JSONValue {
            var raw = raw
            if raw["id"] == "" { raw["id"] = .string(F.new) }
            return .object(raw)
        }
        return [
            "substrate": s.substrate.map { .string($0.rawValue) } ?? .null, "inputMethod": s.inputMethod.map { .string($0.rawValue) } ?? .null,
            "name": .string(s.name), "unit": .string(s.unit), "scale": .int(s.scale), "rating": s.rating.map(JSONValue.object) ?? .null,
            "fields": .array(s.fields.map(\.json)), "rollups": .array(s.rollups.map(\.json)), "presets": .array(s.presets.map { renewed($0.raw) }),
            "categories": strings(s.categories), "vocabulary": strings(s.vocabulary), "milestones": .array(s.milestones.map { renewed($0.raw) }),
            "connection": s.connection.map(\.json) ?? .null, "step": s.step.json,
        ]
    }

    static func json(_ m: PreviewModel) -> JSONValue {
        var card: JSONObject = ["kind": .string(m.card.kind.rawValue)]
        card["value"] = m.card.value.map(JSONValue.string)
        card["unit"] = m.card.unit.map(JSONValue.string)
        card["picks"] = m.card.picks.map(strings)
        card["words"] = m.card.words.map(strings)
        card["rows"] = m.card.rows.map(strings)
        card["source"] = m.card.source.map(JSONValue.string)
        var tile: JSONObject = ["value": .string(m.tile.value), "unit": .string(m.tile.unit), "chart": .string(m.tile.chart.rawValue)]
        tile["note"] = m.tile.note.map(JSONValue.string)
        tile["max"] = m.tile.max.map(\.json)
        tile["steps"] = m.tile.steps.map(JSONValue.int)
        tile["done"] = m.tile.done.map(JSONValue.int)
        return [
            "name": .string(m.name), "color": .string(m.color), "question": .string(m.question), "card": .object(card),
            "row": ["subtitle": .string(m.row.subtitle), "action": .string(m.row.action)], "tile": .object(tile),
        ]
    }

    static func json(_ t: AutoPreviewTile?) -> JSONValue {
        guard let t else { return .null }
        return [
            "value": .string(t.value), "unit": .string(t.unit), "note": .string(t.note), "values": .array(t.values.map { $0.map(\.json) ?? .null }),
            "subtitle": .string(t.subtitle), "summary": .string(t.summary),
        ]
    }

    /// A draft's shape as a JS row writes it (`{ substrate, inputMethod,
    /// scale, unit, fields }`; a key left out is the default).
    static func shape(_ json: JSONValue?) -> DraftShape {
        let o = json?.objectValue ?? [:]
        return DraftShape(substrate: o["substrate"]?.stringValue.flatMap(Substrate.init(rawValue:)),
                          inputMethod: o["inputMethod"]?.stringValue.flatMap(InputMethod.init(rawValue:)),
                          unit: o["unit"]?.stringValue ?? "", scale: o["scale"]?.intValue ?? 0,
                          fields: (o["fields"]?.arrayValue ?? []).map { FieldDef(json: $0) ?? FieldDef() })
    }

    // MARK: js-tracker-form-drafts

    /// The draft readers over check-tracker-form's drafts and drawn ones.
    @Test func draftsAnswerAsTheJSDoes() throws {
        let fixture = try Self.load("js-tracker-form-drafts")
        var m = Mismatches()
        let rows = Self.rows(fixture["rows"])
        for row in rows {
            let name = row["name"]?.stringValue ?? "?"
            let d = F.draft(row["draft"])
            m.checkText(TrackerForm.kindOf(d)?.rawValue, row["kind"]?.stringValue, "\(name) kindOf")
            m.checkText(TrackerForm.inputWords(d), row["inputWords"]?.stringValue, "\(name) inputWords")
            m.checkText(TrackerForm.createBlocker(d), row["createBlocker"]?.stringValue, "\(name) createBlocker")
            let stored = ColumnKeys((row["storedKeys"]?.arrayValue ?? []).compactMap(\.stringValue))
            m.checkText(TrackerForm.settingsBlocker(d, storedKeys: stored), row["settingsBlocker"]?.stringValue, "\(name) settingsBlocker")
            let opts = row["opts"]?.objectValue ?? [:]
            let visibility = opts["visibility"]?.stringValue.flatMap(TrackerVisibility.init(rawValue:))
            for (i, step) in FormStep.allCases.enumerated() {
                m.checkText(TrackerForm.stepBlocker(step, d), row["stepBlocker"]?.arrayValue?[i].stringValue, "\(name) stepBlocker(\(step))")
                m.checkText(TrackerForm.reachableStep(step, d).rawValue, row["reachable"]?.arrayValue?[i].stringValue, "\(name) reachableStep(\(step))")
                m.checkText(TrackerForm.stepValue(step, d, visibility: visibility, space: opts["space"]?.stringValue, locale: F.enUS),
                            row["stepValue"]?.arrayValue?[i].stringValue, "\(name) stepValue(\(step))")
            }
            let shape = TrackerForm.shapeOf(d)
            if row["shape"]?.objectValue?["substrate"] == .null {
                m.check(shape, DraftShape(), "\(name) shapeOf with no substrate")
            } else {
                m.checkText(F.written(Self.json(shape)), F.written(row["shape"]), "\(name) shapeOf")
            }
            m.checkText(TrackerForm.questionFor(shape), row["question"]?.stringValue, "\(name) questionFor")
            let subtitle = row["subtitle"]?.stringValue ?? ""
            m.checkText(F.written(Self.json(TrackerForm.previewModel(d, subtitle: subtitle, locale: F.enUS))), F.written(row["preview"]),
                        "\(name) previewModel")
            m.checkText(TrackerForm.projectStepsWords(d), row["projectWords"]?.stringValue, "\(name) projectStepsWords")

            // What the edits make of it.
            let pick = row["pick"]?.objectValue ?? [:]
            let kind = try #require(pick["kind"]?.stringValue.flatMap(KindID.init(rawValue:)))
            let picked = TrackerForm.pickKind(d, kind, newId: F.newId)
            if pick["out"] == "same" {
                m.check(picked == d, true, "\(name) pickKind(\(kind)) keeps the draft")
            } else {
                m.checkText(F.written(F.json(picked)), F.written(F.json(F.draft(pick["out"]))), "\(name) pickKind(\(kind))")
            }
            let style = row["noteStyle"]?.objectValue ?? [:]
            let method = try #require(style["method"]?.stringValue.flatMap(InputMethod.init(rawValue:)))
            let styled = TrackerForm.setNoteStyle(d, method)
            if style["out"] == "same" {
                m.check(styled == d, true, "\(name) setNoteStyle(\(method)) keeps the draft")
            } else {
                m.checkText(F.written(F.json(styled)), F.written(F.json(F.draft(style["out"]))), "\(name) setNoteStyle(\(method))")
            }
            let precision = row["precision"]?.objectValue ?? [:]
            let scale = precision["scale"]?.intValue ?? 0
            let precise = TrackerForm.setPrecision(d, scale)
            if precision["out"] == "same" {
                m.check(precise == d, true, "\(name) setPrecision(\(scale)) keeps the draft")
            } else {
                var want = d
                want.goal = precision["out"]?.objectValue?["goal"].flatMap(Goal.init(json:))
                want.config.scale = precision["out"]?.objectValue?["scale"]?.intValue
                m.checkText(F.written(F.json(precise)), F.written(F.json(want)), "\(name) setPrecision(\(scale))")
            }
            for p in Polarity.allCases {
                let out = row["polarity"]?.objectValue?[p.rawValue]?.objectValue ?? [:]
                var want = d
                want.goal = out["goal"].flatMap(Goal.init(json:))
                want.config.polarity = out["polarity"]?.stringValue.flatMap(Polarity.init(rawValue:))
                m.checkText(F.written(F.json(TrackerForm.setPolarity(d, p))), F.written(F.json(want)), "\(name) setPolarity(\(p))")
            }
        }
        #expect(rows.count >= (Self.override == nil ? 140 : 1))
        m.report("trackerForm.js over drafts")
    }

    // MARK: js-tracker-form-settings

    /// draftFromTracker, locksFor, settingsPatch, draftChanged,
    /// previewTracker, removedParts and keepRowIds over stored trackers.
    @Test func settingsAnswerAsTheJSDoes() throws {
        let fixture = try Self.load("js-tracker-form-settings")
        var m = Mismatches()
        let rows = Self.rows(fixture["rows"])
        for row in rows {
            let name = row["name"]?.stringValue ?? "?"
            let t = try Self.record(row["tracker"])
            // draftFromTracker's minted ids, counted as the fixture writes them.
            var minted = 0
            let read = TrackerForm.draftFromTracker(t, cal: F.london) {
                minted += 1
                return "tid-\(minted)"
            }
            m.checkText(F.written(F.json(read)), F.written(F.json(F.draft(row["initial"]))), "\(name) draftFromTracker")
            let initial = F.draft(row["initial"])
            let count = row["count"]?.intValue ?? 0
            let locks = TrackerForm.locks(for: t, count: count)
            let wantLocks = row["locks"]?.objectValue ?? [:]
            m.check(locks, Locks(count: wantLocks["count"]?.intValue ?? -1, inputMethod: wantLocks["inputMethod"] == true,
                                 scale: wantLocks["scale"] == true, ratingRange: wantLocks["ratingRange"] == true, game: wantLocks["game"] == true,
                                 fieldKeys: ColumnKeys((wantLocks["fieldKeys"]?.arrayValue ?? []).compactMap(\.stringValue))), "\(name) locksFor(\(count))")

            let edited = F.draft(row["edited"])
            let patch = TrackerForm.settingsPatch(initial, edited, t, locks, cal: F.london, newId: F.newId)
            let want = row["patch"]?.objectValue ?? [:]
            m.checkText(F.written(.object(patch.values)), F.written(want["set"]), "\(name) settingsPatch's sets")
            m.check(patch.removed.sorted(), (want["removed"]?.arrayValue ?? []).compactMap(\.stringValue).sorted(), "\(name) settingsPatch's removals")
            m.check(TrackerForm.draftChanged(initial, edited, cal: F.london, newId: F.newId), row["changed"] == true, "\(name) draftChanged")
            let preview = TrackerForm.previewTracker(t, edited, fields: patch, newId: F.newId)
            m.checkText(F.written(.object(preview.value)), F.written(row["preview"]), "\(name) previewTracker")
            m.check(preview.uri, t.uri, "\(name) previewTracker keeps the record")
            let removed = TrackerForm.removedParts(t, edited)
            let wantRemoved = row["removed"]?.objectValue ?? [:]
            m.checkText(F.written(.object(["columns": Self.strings(removed.columns), "totals": Self.strings(removed.totals)])),
                        F.written(.object(wantRemoved)), "\(name) removedParts")
            if let keep = row["keep"]?.objectValue {
                let kept = TrackerForm.keepRowIds(initial, F.draft(keep["next"]))
                m.checkText(F.written(F.json(kept)), F.written(F.json(F.draft(keep["out"]))), "\(name) keepRowIds")
            }
        }
        for (i, row) in Self.rows(fixture["keepDrafts"]).enumerated() {
            let kept = TrackerForm.keepRowIds(F.draft(row["prev"]), F.draft(row["next"]))
            m.checkText(F.written(F.json(kept)), F.written(F.json(F.draft(row["out"]))), "keepDrafts \(i)")
        }
        #expect(rows.count >= (Self.override == nil ? 90 : 1))
        m.report("trackerForm.js over stored trackers")
    }

    // MARK: js-tracker-form-parts

    /// The constants and the smaller exports.
    @Test func thePartsAnswerAsTheJSDoes() throws {
        let p = try Self.load("js-tracker-form-parts")
        var m = Mismatches()
        let constants = p["constants"]?.objectValue ?? [:]
        func kindJSON(_ k: KindDef) -> JSONValue {
            var o: JSONObject = ["id": .string(k.id.rawValue), "title": .string(k.title), "sub": .string(k.sub), "icon": .string(k.icon)]
            o["presetId"] = k.presetId.map(JSONValue.string)
            return .object(o)
        }
        m.checkText(F.written(.array(TrackerForm.kinds.map(kindJSON))), F.written(constants["KINDS"]), "KINDS")
        m.checkText(F.written(kindJSON(TrackerForm.autoKind)), F.written(constants["AUTO_KIND"]), "AUTO_KIND")
        m.checkText(F.written(.array(TrackerForm.noteStyles.map { ["value": .string($0.rawValue), "label": .string($0.label)] })),
                    F.written(constants["NOTE_STYLES"]), "NOTE_STYLES")
        m.checkText(F.written(.array(TrackerForm.numberInputs.map { ["value": .string($0.value.rawValue), "label": .string($0.label)] })),
                    F.written(constants["NUMBER_INPUTS"]), "NUMBER_INPUTS")
        m.checkText(F.written(.array(TrackerForm.steps.map {
            ["id": .string($0.id.rawValue), "path": .string($0.path), "title": .string($0.title), "hint": .string($0.hint)]
        })), F.written(constants["STEPS"]), "STEPS")
        m.checkText(TrackerForm.onePage, constants["ONE_PAGE"]?.stringValue, "ONE_PAGE")
        m.checkText(F.written(.object(TrackerForm.visibility.mapValues { ["title": .string($0.title), "description": .string($0.description)] })),
                    F.written(constants["VISIBILITY"]), "VISIBILITY")
        for row in Self.rows(constants["kindById"]) {
            let id = row["id"]?.stringValue ?? ""
            m.checkText(TrackerForm.kind(byId: id)?.id.rawValue, row["out"]?.stringValue, "kindById(\(id))")
        }

        for row in Self.rows(p["precision"]) {
            let current = row["current"]?.doubleValue ?? 0
            let got = TrackerForm.precisionOptions(current: jsInt(saturating: current))
            m.checkText(F.written(.array(got.map { ["value": .int($0.value), "label": .string($0.label)] })), F.written(row["out"]),
                        "precisionOptions(\(current))")
        }
        for row in Self.rows(p["rescale"]) {
            let goal = row["goal"].flatMap(Goal.init(json:))
            let got = TrackerForm.rescaleGoal(goal, from: row["from"]?.intValue ?? 0, to: row["to"]?.intValue ?? 0)
            m.checkText(F.written(got.map(\.json) ?? .null), F.written(row["out"]), "rescaleGoal(\(F.written(row["goal"])))")
        }
        for row in Self.rows(p["goalLines"]) {
            let got = TrackerForm.goalLine(for: row["goal"].flatMap(Goal.init(json:)), shape: Self.shape(row["shape"]), locale: F.enUS)
            m.checkText(got, row["out"]?.stringValue, "goalLineFor(\(F.written(row["goal"])), \(F.written(row["shape"])))")
        }
        for row in Self.rows(p["defaults"]) {
            let type = try #require(row["type"]?.stringValue.flatMap(GoalType.init(rawValue:)))
            let got = TrackerForm.defaultGoal(type, shape: Self.shape(row["shape"]))
            m.checkText(F.written(got.map(\.json) ?? .null), F.written(row["out"]), "defaultGoal(\(type), \(F.written(row["shape"])))")
        }
        for row in Self.rows(p["copyNames"]) {
            let name = row["name"]?.stringValue ?? ""
            m.checkText(TrackerForm.copyName(name), row["out"]?.stringValue, "copyName(\(name.debugDescription))")
        }
        let folders = Self.folders
        for row in Self.rows(p["folders"]) {
            let opts = row["opts"]?.objectValue ?? [:]
            let tracker = opts["tracker"]?.objectValue.map { o in
                RepoRecord(uri: o["uri"]?.stringValue ?? "", rkey: "t", collection: TrackerCollection.number.nsid, space: o["space"]?.stringValue,
                           value: [:])
            }
            let got = TrackerForm.folderChoices(folders, tracker: tracker, inSpace: opts["inSpace"] == true).map(\.rkey)
            m.check(got, (row["out"]?.arrayValue ?? []).compactMap(\.stringValue), "folderChoices(\(row["what"]?.stringValue ?? ""))")
        }
        let paths = p["paths"]?.objectValue ?? [:]
        for row in Self.rows(paths["forPath"]) {
            let rest = row["rest"]?.stringValue ?? ""
            m.checkText(TrackerForm.step(forPath: rest), row["out"]?.stringValue, "stepForPath(\(rest.debugDescription))")
        }
        for row in Self.rows(paths["forStep"]) {
            let id = row["id"]?.stringValue ?? ""
            m.checkText(TrackerForm.path(for: id), row["out"]?.stringValue, "pathForStep(\(id.debugDescription))")
        }

        // The ideas, over the catalogue.
        for row in Self.rows(p["ideas"]) {
            let q = row["q"]?.stringValue ?? ""
            let limit = row["limit"]?.intValue ?? 6
            m.check(TrackerForm.searchIdeas(q, OnboardingPresets.presets, limit: limit).map(\.id), (row["out"]?.arrayValue ?? []).compactMap(\.stringValue),
                    "searchIdeas(\(q.debugDescription), \(limit))")
        }
        for row in Self.rows(p["fromIdeas"]) {
            let id = row["id"]?.stringValue ?? "?"
            let preset = row["preset"]?.objectValue.flatMap(OnboardingPreset.init(raw:))
            let draft = TrackerForm.draftFromIdea(preset, now: JSCataloguesFixture.pinned, newId: F.newId)
            let want = row["draft"].flatMap { $0.isNull ? nil : $0 }
            m.checkText(draft.map { F.written(F.json($0)) } ?? "null", want.map { F.written(F.json(F.draft($0))) } ?? "null", "draftFromIdea(\(id))")
            m.checkText(TrackerForm.ideaWords(preset), row["words"]?.stringValue, "ideaWords(\(id))")
        }

        // The check-ins.
        let checkins = p["checkins"]?.objectValue ?? [:]
        for row in Self.rows(checkins["with"]) {
            let list = (row["list"]?.arrayValue ?? []).compactMap { $0.objectValue.map(CheckinDef.init(raw:)) }
            let uri = row["uri"]?.stringValue ?? ""
            m.check(TrackerForm.checkinsWith(list, uri), (row["out"]?.arrayValue ?? []).compactMap(\.stringValue), "checkinsWith(\(uri))")
        }
        for row in Self.rows(checkins["toggles"]) {
            let before = (row["before"]?.arrayValue ?? []).compactMap(\.stringValue)
            let after = (row["after"]?.arrayValue ?? []).compactMap(\.stringValue)
            m.checkText(F.written(Self.strings(TrackerForm.membershipToggles(before: before, after: after))), F.written(row["out"]),
                        "membershipToggles(\(before), \(after))")
        }
        for row in Self.rows(checkins["titles"]) {
            m.checkText(TrackerForm.checkinTitle(CheckinDef(raw: row["c"]?.objectValue ?? [:])), row["out"]?.stringValue,
                        "checkinTitle(\(F.written(row["c"])))")
        }
        for row in Self.rows(checkins["whens"]) {
            let c = CheckinDef(raw: row["c"]?.objectValue ?? [:])
            let device = row["device"].flatMap(CheckinDevice.init(json:)) ?? CheckinDevice()
            m.checkText(TrackerForm.checkinWhen(c, device: device), row["out"]?.stringValue, "checkinWhen(\(F.written(row["c"])), \(F.written(row["device"])))")
        }

        // Steps, columns and totals.
        for (i, row) in Self.rows(p["merges"]).enumerated() {
            let stored = (row["stored"]?.arrayValue ?? []).compactMap { $0.objectValue.map(Milestone.init(raw:)) }
            let steps = DraftConfig(json: ["milestones": row["rows"] ?? []]).milestones ?? []
            let got = TrackerForm.mergeMilestones(stored: stored, rows: steps, newId: F.newId)
            m.checkText(F.written(.array(got.map(\.json))), F.written(row["out"]), "merges \(i) mergeMilestones")
        }
        for (i, row) in Self.rows(p["columns"]).enumerated() {
            let d = F.draft(row["draft"])
            let columns = DraftConfig(json: ["fields": row["rows"] ?? []]).fields ?? []
            let totals = DraftConfig(json: ["rollups": row["totals"] ?? []]).rollups ?? []
            m.checkText(F.written(F.json(TrackerForm.setColumns(d, columns))), F.written(F.json(F.draft(row["columns"]))), "columns \(i) setColumns")
            m.checkText(F.written(F.json(TrackerForm.setTotals(d, totals))), F.written(F.json(F.draft(row["totalsOut"]))), "columns \(i) setTotals")
        }

        // One that logs itself.
        for (i, row) in Self.rows(p["auto"]).enumerated() {
            let facts = row["facts"]?.objectValue.map { f in
                PreviewFacts(records: f["records"]?.intValue ?? 0, capped: f["capped"] == true, days: f["days"]?.intValue ?? 0,
                             total: f["total"]?.doubleValue ?? 0, past: f["past"]?.intValue ?? 0, today: f["today"]?.doubleValue,
                             last7: (f["last7"]?.arrayValue ?? []).map(\.doubleValue))
            }
            let connection = row["connection"].flatMap { ConnectionConfig(json: $0) }.map(ConnectionDraft.init)
            let got = TrackerForm.autoPreviewTile(facts, connection: connection, unit: row["unit"]?.stringValue ?? "", importPast: row["importPast"] == true,
                                                  locale: F.enUS)
            m.checkText(F.written(Self.json(got)), F.written(row["out"]), "auto \(i) autoPreviewTile")
        }

        for (i, row) in Self.rows(p["same"]).enumerated() {
            m.check(TrackerForm.sameValue(row["a"], row["b"]), row["out"] == true, "same \(i) sameValue(\(F.written(row["a"])), \(F.written(row["b"])))")
        }
        m.report("trackerForm.js's smaller exports")
    }

    /// The exporter's FOLDERS: a folder, a group's descriptor folder, another
    /// folder, and one with no URI.
    static var folders: [FolderRef] {
        let collection = TrackerCollection.folder.nsid
        let space = "at://did:plc:test/space/\(trackerNS).personal/self"
        return [
            RepoRecord(uri: "at://did:plc:test/\(collection)/a", rkey: "a", collection: collection, value: ["name": "Body"]),
            RepoRecord(uri: "\(space)/did:plc:test/\(collection)/d", rkey: "d", collection: collection, space: space, value: ["name": "Crew"]),
            RepoRecord(uri: "at://did:plc:test/\(collection)/b", rkey: "b", collection: collection, value: ["name": "Mind"]),
            RepoRecord(uri: "", rkey: "c", collection: collection, value: ["name": "No uri"]),
        ]
    }
}
