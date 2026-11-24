import Foundation
import Testing
@testable import TrackerKit

/// `Drafts` against what the web's own trackerDraft.js answered for the
/// drafts, spec texts and presets of the `js-drafts-*.json` fixtures
/// (drafts.mjs). Each JS draft is read with `JSDraftsFixture.draft`, each
/// answer compared as written JSON, by code unit.
extension TrackerDraftTests {
    typealias F = JSDraftsFixture

    /// buildFields, blockerFor, withDefaultGoal, the read-backs and the
    /// glyph, over the bench's drafts and drawn ones.
    @Test func draftsAnswerAsTheJSDoes() throws {
        let fixture: JSDraftsBuild = try F.load("js-drafts-build")
        let now = try #require(JSDate.parse(fixture.now, cal: F.london))
        #expect(now == Self.t0)
        var m = Mismatches()
        for row in fixture.rows {
            let d = F.draft(row.draft)
            let name = row.name
            m.checkText(F.written(.object(Drafts.buildFields(d, now: now, cal: F.london, newId: F.newId))), F.written(row.fields), "\(name) buildFields")
            m.checkText(Drafts.blocker(for: d), row.blocker, "\(name) blockerFor")
            let withGoal = Drafts.withDefaultGoal(d)
            if row.defaultGoal == "same" {
                m.check(withGoal == d, true, "\(name) withDefaultGoal keeps the draft")
            } else {
                m.checkText(F.written(withGoal.goal.map { .object($0.raw) } ?? .null), F.written(row.defaultGoal), "\(name) withDefaultGoal")
            }
            m.checkText(Drafts.summaryLine(d, substrateLabel: row.label, locale: F.enUS), row.summary, "\(name) summaryLine")
            m.checkText(Drafts.previewReading(d, locale: F.enUS), row.reading, "\(name) previewReading")
            let readBack = F.pairs(Drafts.specReadBack(d, cal: F.london, locale: F.enUS))
            m.checkText(F.written(.array(readBack.map { .array($0.map(JSONValue.string)) })),
                        F.written(.array(row.readBack.map { .array($0.map(JSONValue.string)) })), "\(name) specReadBack")
            m.checkText(Drafts.namePlaceholder(d.substrate, d.inputMethod), row.placeholder, "\(name) namePlaceholder")

            let scale = row.paceArgs[0].intValue ?? 0
            let unit = row.paceArgs[1].stringValue ?? ""
            let substrate = row.paceArgs[2].stringValue.flatMap(Substrate.init(rawValue:))
            let pace = Drafts.previewPace(d.goal, scale: scale, unit: unit, substrate: substrate, locale: F.enUS)
            m.check(pace?.pace, row.pace?.pace, "\(name) previewPace's figure")
            m.checkText(pace?.label, row.pace?.label, "\(name) previewPace's words")
            m.checkText(Drafts.draftGoalPeriod(d.goal), row.period, "\(name) draftGoalPeriod")
            m.checkText(TrackerGlyph.name(for: TrackerGlyph.draftAsTracker(d)).rawValue, row.glyph, "\(name) the glyph")
        }
        #expect(fixture.rows.count >= 190)
        m.report("trackerDraft.js over drafts")
    }

    /// parseSpec, then draftFromSpec, buildFields and specReadBack.
    @Test func pastedSpecsAnswerAsTheJSDoes() throws {
        let fixture: JSDraftsSpec = try F.load("js-drafts-spec")
        let now = try #require(JSDate.parse(fixture.now, cal: F.london))
        var m = Mismatches()
        var drafts = 0
        for (i, row) in fixture.rows.enumerated() {
            let what = "spec \(i) \(row.text.prefix(40).debugDescription)"
            let got = Drafts.draftFromSpec(Spec.parse(row.text, cal: F.london), newId: F.newId)
            guard let want = row.draft, !want.isNull else {
                m.check(got == nil, true, "\(what): no draft")
                continue
            }
            drafts += 1
            guard let got else {
                m.check(false, true, "\(what): a draft")
                continue
            }
            m.checkText(F.written(F.json(got)), F.written(F.json(F.draft(want))), "\(what) draftFromSpec")
            m.checkText(F.written(.object(Drafts.buildFields(got, now: now, cal: F.london, newId: F.newId))), F.written(row.fields),
                        "\(what) buildFields")
            let readBack = F.pairs(Drafts.specReadBack(got, cal: F.london, locale: F.enUS))
            m.checkText(F.written(.array(readBack.map { .array($0.map(JSONValue.string)) })),
                        F.written(.array((row.readBack ?? []).map { .array($0.map(JSONValue.string)) })), "\(what) specReadBack")
        }
        #expect(drafts >= 120)
        m.report("trackerDraft.js over spec texts")
    }

    /// draftFromPreset and presetFields over the catalogue, the first-run
    /// ideas' presets and drawn presets.
    @Test func presetsAnswerAsTheJSDoes() throws {
        let fixture: JSDraftsPresets = try F.load("js-drafts-presets")
        let now = try #require(JSDate.parse(fixture.now, cal: F.london))
        #expect(now == JSCataloguesFixture.pinned)
        var m = Mismatches()
        func check(_ preset: OnboardingPreset?, _ row: JSDraftsPresets.Row, _ what: String) {
            let draft = Drafts.draftFromPreset(preset, now: now, newId: F.newId)
            m.checkText(draft.map { F.written(F.json($0)) } ?? "null", row.draft.map { $0.isNull ? "null" : F.written(F.json(F.draft($0))) } ?? "null",
                        "\(what) draftFromPreset")
            let fields = Drafts.presetFields(preset, now: now, cal: F.london, newId: F.newId)
            m.checkText(fields.map { F.written(.object($0)) } ?? "null", row.fields.map { $0.isNull ? "null" : F.written($0) } ?? "null",
                        "\(what) presetFields")
        }
        #expect(fixture.catalogue.map(\.id) == OnboardingPresets.order)
        for row in fixture.catalogue {
            let id = try #require(row.id)
            check(OnboardingPresets.preset(id), row, id)
        }
        for row in fixture.ideas + fixture.drawn {
            let raw = try #require(row.preset?.objectValue, "a row with no preset")
            check(OnboardingPreset(raw: raw), row, row.idea ?? F.written(.object(raw)))
        }
        #expect(fixture.drawn.count >= 100 && fixture.ideas.count >= 10)
        m.report("trackerDraft.js over onboarding presets")
    }

    /// The smaller exports.
    @Test func thePartsAnswerAsTheJSDoes() throws {
        let p: JSDraftsParts = try F.load("js-drafts-parts")
        var m = Mismatches()
        for row in p.clamps {
            let got = row.b.map { JSText.clampText(row.s, graphemes: row.g, bytes: $0) } ?? JSText.clampText(row.s, graphemes: row.g)
            m.checkText(got, row.out, "clampText(\(row.s.debugDescription), \(row.g), \(row.b.map(String.init) ?? "Infinity"))")
        }
        for row in p.graphemes { m.check(JSText.graphemes(row.s).count, row.count, "graphemesOf(\(row.s.debugDescription))") }
        for row in p.ratings {
            let rating = row.rating?.objectValue.map(RatingDraft.init(json:))
            m.checkText(Drafts.cleanRating(rating).map { F.written(.object($0)) } ?? "null", row.out.map { $0.isNull ? "null" : F.written($0) } ?? "null",
                        "cleanRating(\(F.written(row.rating)))")
        }
        for row in p.categories {
            let list = DraftConfig(json: ["categories": .array(row.list)]).categories
            m.checkText(F.written(.array(Drafts.cleanCategories(list).map(JSONValue.string))), F.written(.array(row.out.map(JSONValue.string))),
                        "cleanCategories(\(F.written(.array(row.list)).prefix(60)))")
        }
        for row in p.adds {
            let got = Drafts.addCategory(row.list, row.text)
            m.checkText(got.map { F.written(.array($0.map(JSONValue.string))) } ?? "null", row.out.map { F.written(.array($0.map(JSONValue.string))) } ?? "null",
                        "addCategory(\(row.list.count) items, \(row.text.debugDescription))")
        }
        for row in p.presetsOut {
            let rows = DraftConfig(json: ["presets": .array(row.rows)]).presets
            let got = Drafts.serializePresets(rows, scale: row.scale, newId: F.newId)
            m.checkText(got.map { F.written(.array($0)) } ?? "null", row.out.map { $0.isNull ? "null" : F.written($0) } ?? "null",
                        "serializePresets(\(F.written(.array(row.rows))), \(row.scale))")
        }
        for row in p.presetsIn {
            let got = Drafts.deserializePresets(row.presets.map { Preset(json: $0) ?? Preset() }, scale: row.scale, newId: F.newId)
            let want = DraftConfig(json: ["presets": .array(row.out)]).presets ?? []
            m.check(got, want, "deserializePresets(\(F.written(.array(row.presets))), \(row.scale))")
        }
        for row in p.milestones {
            let rows = DraftConfig(json: ["milestones": .array(row.rows)]).milestones ?? []
            m.checkText(F.written(.array(Drafts.serializeMilestones(rows, newId: F.newId))), F.written(.array(row.out)),
                        "serializeMilestones(\(F.written(.array(row.rows)).prefix(60)))")
        }

        // The kinds.
        m.check(Drafts.optionGroups.map(\.name), p.kinds.groups.map(\.name), "OPTION_GROUPS' names")
        for (got, want) in zip(Drafts.optionGroups, p.kinds.groups) {
            m.check(got.options.map { [$0.id, $0.name, $0.sub, $0.preset.id] }, want.options.map { [$0.id, $0.name, $0.sub, $0.preset] },
                    "OPTION_GROUPS \(want.name)")
        }
        let note = Drafts.notePreset
        m.check([note.id, note.label, note.blurb, note.substrate.rawValue, note.inputMethod?.rawValue ?? ""],
                [p.kinds.notePreset["id"], p.kinds.notePreset["label"], p.kinds.notePreset["blurb"], p.kinds.notePreset["substrate"],
                 p.kinds.notePreset["inputMethod"]].map { $0?.stringValue ?? "" }, "NOTE_PRESET")
        m.check(F.written(.object(note.defaults)), F.written(p.kinds.notePreset["defaults"]), "NOTE_PRESET's defaults")
        for row in p.kinds.presetFor {
            let got = Drafts.preset(for: row.substrate.flatMap(Substrate.init(rawValue:)), row.inputMethod.flatMap(InputMethod.init(rawValue:)))
            m.check(got?.id, row.out, "presetFor(\(row.substrate ?? "null"), \(row.inputMethod ?? "null"))")
        }
        for row in p.kinds.optionForPreset { m.check(Drafts.option(forPreset: row.id)?.id, row.out, "optionForPreset(\(row.id))") }

        // applyPreset, pickPreset, withConnection.
        let presets = Drafts.optionGroups.flatMap(\.options).map(\.preset)
        for (i, row) in p.applied.enumerated() {
            let d = F.draft(row.draft)
            let preset = try #require(presets.first { $0.id == row.preset }, "no preset \(row.preset)")
            m.checkText(F.written(F.json(Drafts.applyPreset(d, preset))), F.written(F.json(F.draft(row.applied))), "applied \(i) applyPreset")
            let picked = Drafts.pickPreset(d, preset)
            if row.picked == "same" {
                m.check(picked == d, true, "applied \(i) pickPreset keeps the draft")
            } else {
                m.checkText(F.written(F.json(picked)), F.written(F.json(F.draft(row.picked))), "applied \(i) pickPreset")
            }
        }
        for (i, row) in p.connected.enumerated() {
            m.checkText(F.written(F.json(Drafts.withConnection(F.draft(row.draft)))), F.written(F.json(F.draft(row.out))), "connected \(i) withConnection")
        }

        // The limits, and EMPTY_DRAFT.
        m.check([DraftLimits.maxRatingLabels, DraftLimits.ratingLabelMaxGraphemes, DraftLimits.ratingLabelMaxBytes,
                 DraftLimits.maxCategories, DraftLimits.categoryMaxChars, DraftLimits.categoryMaxBytes],
                [p.limits.MAX_RATING_LABELS, p.limits.RATING_LABEL_MAX_GRAPHEMES, p.limits.RATING_LABEL_MAX_BYTES,
                 p.limits.MAX_CATEGORIES, p.limits.CATEGORY_MAX_CHARS, p.limits.CATEGORY_MAX_BYTES], "the limits")
        m.check(p.limits.cleanChoicesIsCleanCategories, true, "cleanChoices is cleanCategories")
        m.check(p.limits.emptyPresetKeys, ["id", "label", "value", "op"], "emptyPreset's keys")
        m.check(DraftConfig(json: ["presets": [.object(p.limits.emptyPreset)]]).presets, [Drafts.emptyPreset(id: "e")], "emptyPreset")
        m.checkText(F.written(F.json(TrackerDraft.empty)), F.written(F.json(F.draft(p.limits.emptyDraft))), "EMPTY_DRAFT")
        m.report("trackerDraft.js's smaller exports")
    }
}
