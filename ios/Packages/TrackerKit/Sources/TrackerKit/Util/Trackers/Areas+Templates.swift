// An area made from a template, and the areas first run makes
// (docs/ios/port/08-utils-privacy-areas.md §2.4.9, §2.4.10, vectors §5.4.12;
// `src/utils/areas.js`): the checklist, matching trackers you already have,
// the trackers to make for it, the made area's order, and the areas the kept
// ideas come from.

import Foundation

/// A template's checklist row.
public struct AreaTemplateRow: Sendable, Hashable, Identifiable {
    public var id: String { presetId }
    public let presetId: String
    /// The preset's name.
    public let name: String
    public let substrate: Substrate
    /// The tracker you already have, which joins the area in its place.
    public let existing: TrackerRef?
    /// The checklist's one editable field.
    public var checked: Bool
    /// "You have Water: it joins the area.", with an existing one.
    public let description: String?
    /// What has to be picked for one to be made that is about health, or a
    /// workout with heart rate that would start Public (D-35), and the answers.
    public let asks: HealthData.Asks
    public var visibility: TrackerVisibility?
    public var heart: TrackerVisibility?

    public init(presetId: String, name: String, substrate: Substrate, existing: TrackerRef? = nil,
                checked: Bool = true, description: String? = nil, asks: HealthData.Asks = .init(),
                visibility: TrackerVisibility? = nil, heart: TrackerVisibility? = nil) {
        self.presetId = presetId
        self.name = name
        self.substrate = substrate
        self.existing = existing
        self.checked = checked
        self.description = description
        self.asks = asks
        self.visibility = visibility
        self.heart = heart
    }
}

/// One answer a template's checklist needs before the area can be made (D-35).
public struct TemplatePick: Sendable, Hashable, Identifiable {
    /// The row's field the answer goes in.
    public enum Key: String, Sendable, Hashable { case visibility, heart }

    public var id: String { "\(presetId):\(key.rawValue)" }
    public let presetId: String
    public let key: Key
    /// What it is about: "Sleep", "Running’s heart rate".
    public let name: String
    public let value: TrackerVisibility?

    public init(presetId: String, key: Key, name: String, value: TrackerVisibility?) {
        self.presetId = presetId
        self.key = key
        self.name = name
        self.value = value
    }
}

/// A tracker to make for a checklist, as the store seeds it.
public struct TemplateSeedItem: Sendable, Hashable {
    /// The preset's id.
    public let id: String
    public let substrate: Substrate
    /// `Drafts.presetFields`' record fields. Who sees it is what was picked,
    /// else left out, so the account's default answers.
    public let fields: JSONObject

    public init(id: String, substrate: Substrate, fields: JSONObject) {
        self.id = id
        self.substrate = substrate
        self.fields = fields
    }
}

/// An area first run makes: the template it comes from, and the kept ideas'
/// presets and ids, each in the template's order.
public struct FirstRunArea: Sendable, Hashable {
    public let templateId: String
    public let name: String
    public let presetIds: [String]
    public let ideaIds: [String]

    public init(templateId: String, name: String, presetIds: [String], ideaIds: [String]) {
        self.templateId = templateId
        self.name = name
        self.presetIds = presetIds
        self.ideaIds = ideaIds
    }
}

public extension Areas {
    // MARK: Templates (2.4.9)

    /// `existingForPreset({ name, substrate }, trackers)`: the tracker you
    /// already have for a preset: live, the same substrate, the same name (case
    /// and spacing aside), and not in a space, since a template never puts a
    /// private tracker in by name. The first in the store's order.
    static func existingForPreset(name: String?, substrate: Substrate?, trackers: [TrackerRef]) -> TrackerRef? {
        let wanted = nameKey(name ?? "")
        guard !wanted.isEmpty, let substrate else { return nil }
        return trackers.first {
            isLive($0) && !inSpace($0) && $0.substrate == substrate && nameKey(storedName($0)) == wanted
        }
    }

    /// `existingForPreset(preset, trackers)`.
    static func existingForPreset(_ preset: OnboardingPreset?, trackers: [TrackerRef]) -> TrackerRef? {
        existingForPreset(name: preset?.name, substrate: preset?.substrate, trackers: trackers)
    }

    /// `templateDraft(template, { trackers, starts })`: a template's checklist
    /// in its order. Its first `starter` rows are checked (D-60: a few to begin
    /// with), and so is a tracker you already have, which joins the area
    /// instead of a second one being made, its row saying so. A preset the
    /// catalogue doesn't hold is left out. `starts`: the account's default,
    /// which says what has to be picked for a new one.
    static func templateDraft(_ template: AreaTemplate?, trackers: [TrackerRef] = [], starts: TrackerVisibility = .public) -> [AreaTemplateRow] {
        let ids = template?.presetIds ?? []
        let starter = Set(ids.prefix(template?.starter ?? ids.count).map(CodeUnits.init))
        return dedupe(ids).compactMap { presetId in
            guard let preset = OnboardingPresets.preset(presetId) else { return nil }
            let existing = existingForPreset(preset, trackers: trackers)
            let have = existing.map { t in
                let own = JSText.trim(storedName(t))
                return own.isEmpty ? preset.name : own
            }
            return AreaTemplateRow(presetId: presetId, name: preset.name, substrate: preset.substrate, existing: existing,
                                   checked: starter.contains(CodeUnits(presetId)) || existing != nil,
                                   description: have.map { "You have \($0): it joins the area." },
                                   asks: existing == nil ? HealthData.asks(preset.raw, starts: starts) : .init())
        }
    }

    /// `templateDraft(id, { trackers, starts })`.
    static func templateDraft(id: String?, trackers: [TrackerRef] = [], starts: TrackerVisibility = .public) -> [AreaTemplateRow] {
        templateDraft(AreaTemplates.template(id), trackers: trackers, starts: starts)
    }

    /// `templatePicks(draft)`: what has to be said about the ticked rows before
    /// the area can be made (D-35), one per answer, in the checklist's order. A
    /// workout's heart rate only while the workout is Public.
    static func templatePicks(_ draft: [AreaTemplateRow]) -> [TemplatePick] {
        draft.filter(\.checked).flatMap { row in
            var picks: [TemplatePick] = []
            if row.asks.tracker { picks.append(TemplatePick(presetId: row.presetId, key: .visibility, name: row.name, value: row.visibility)) }
            if row.asks.heart, !row.asks.tracker || row.visibility == .public {
                picks.append(TemplatePick(presetId: row.presetId, key: .heart, name: "\(row.name)’s heart rate", value: row.heart))
            }
            return picks
        }
    }

    /// `templateSeedItems(draft, { now, system })`: the trackers to make for a
    /// checklist: its checked rows without an existing tracker, in order, with
    /// the fields first run and New tracker write (`Drafts.presetFields`), and
    /// who can see each as picked. A workout's heart rate columns are Off your
    /// profile unless Public was picked.
    static func templateSeedItems(_ draft: [AreaTemplateRow], now: Date, system: UnitSystem,
                                  cal: JSCalendar) -> [TemplateSeedItem] {
        var made = Set<CodeUnits>()
        return draft.compactMap { row in
            guard row.checked, row.existing == nil, !made.contains(CodeUnits(row.presetId)),
                  let preset = OnboardingPresets.preset(row.presetId),
                  var fields = Drafts.presetFields(preset, now: now, system: system, cal: cal) else { return nil }
            made.insert(CodeUnits(row.presetId))
            if let picked = row.visibility { fields["visibility"] = .string(picked.rawValue) }
            return TemplateSeedItem(id: row.presetId, substrate: preset.substrate, fields: HealthData.withHeartVisibility(fields, row.heart))
        }
    }

    /// `templateFolderMembers(draft, created)`: the made area's members in the
    /// template's order: each checked row's existing tracker, else the one made
    /// for it (`created`: its URI by preset id). A row with neither is left out.
    static func templateFolderMembers(_ draft: [AreaTemplateRow], created: [String: String] = [:]) -> [String] {
        dedupe(draft.compactMap { row in
            guard row.checked else { return nil }
            if let own = row.existing?.uri, !own.isEmpty { return own }
            return created[row.presetId]
        })
    }

    // MARK: First run (2.4.10)

    /// `presetIdOfIdea(idea)`: the catalogue preset a first-run idea stands
    /// for: a chip's, or a "More ideas" preset's; nil for a typed one.
    static func presetIdOfIdea(_ ideaID: String?) -> String? {
        guard let ideaID else { return nil }
        if let preset = ideaPresets[ideaID] { return preset }
        let prefix = "preset:"
        guard ideaID.utf8.starts(with: prefix.utf8) else { return nil }
        return OnboardingPresets.preset(String(decoding: ideaID.utf8.dropFirst(prefix.utf8.count), as: UTF8.self))?.id
    }

    /// `firstRunAreas(kept)`: the areas first run makes (D-27): one per persona
    /// template, in their order, that at least two of the kept ideas come from
    /// through its own presets (not a shared `gen-` one). A kept shared preset
    /// (Water, Sleep, Mood) joins every area made whose template lists it. A
    /// typed idea, a chip that stands for no preset, and a template with fewer
    /// than two of its own kept join none.
    static func firstRunAreas(_ keptIdeaIDs: [String]) -> [FirstRunArea] {
        var ideaByPreset: [String: String] = [:]
        for id in keptIdeaIDs {
            if let preset = presetIdOfIdea(id), ideaByPreset[preset] == nil { ideaByPreset[preset] = id }
        }
        return AreaTemplates.all.compactMap { template in
            guard template.persona != nil else { return nil }
            let kept = template.presetIds.filter { ideaByPreset[$0] != nil }
            guard kept.count(where: { !$0.hasPrefix("gen-") }) >= 2 else { return nil }
            return FirstRunArea(templateId: template.id, name: template.name, presetIds: kept,
                                ideaIds: kept.compactMap { ideaByPreset[$0] })
        }
    }

    /// `firstRunAreasLine(areas, { kept })`: first run's one line about the
    /// areas it makes: "They go in two areas: Training and Reading." When more
    /// ideas are kept than the areas take, it counts them: "Four of them go in
    /// one area: Training." "" for no area.
    static func firstRunAreasLine(_ areas: [FirstRunArea], kept: [String]? = nil) -> String {
        firstRunAreasLine(areas, keptCount: Set((kept ?? []).map(CodeUnits.init)).count)
    }

    /// `firstRunAreasLine(areas, { kept: n })`: by how many are kept.
    static func firstRunAreasLine(_ areas: [FirstRunArea], keptCount: Int) -> String {
        let list = areas.filter { hasText($0.name) }
        guard !list.isEmpty else { return "" }
        let inAreas = Set(list.flatMap(\.ideaIds).map(CodeUnits.init)).count
        let who = keptCount > inAreas && inAreas > 0 ? "\(GoalPace.cap(FirstRun.numberWord(inAreas))) of them" : "They"
        return "\(who) go in \(FirstRun.numberWord(list.count)) \(list.count == 1 ? AreaWords.noun : AreaWords.nouns): "
            + "\(FriendsFeed.listWords(list.map { JSText.trim($0.name) }))."
    }

    // MARK: Pieces

    /// `IDEA_PRESETS`: the presets first run's chips stand for, each of which
    /// is one (`FirstRunIdeas.ideas`), for a caller that has only the idea's id.
    private static let ideaPresets: [String: String] = [
        "idea:running": "fit-run",
        "idea:water": "gen-water",
        "idea:mood": "gen-mood",
        "idea:books": "reader-books",
        "idea:sleep": "gen-sleep",
        "idea:meditation": "gen-meditate",
        "idea:strength": "athlete-strength",
        "idea:steps": "gen-steps",
        "idea:weight": "health-weight",
        "idea:journal": "mind-journal",
        "idea:reading": "reader-timer",
        "idea:films": "film-count",
        "idea:guitar": "musician-timer",
        "idea:coffee": "coffee-cups",
        "idea:bluesky": "online-posts",
    ]

    /// A tracker's stored name, as JS `String(value.name || '')` reads it.
    private static func storedName(_ t: TrackerRef) -> String { Analytics.truthyString(t.value["name"]) ?? "" }

    /// `norm(name)`: its words whatever their case and spacing, as UTF-8.
    private static func nameKey(_ name: String) -> [UInt8] {
        Array(JSText.collapseWS(GoalText.jsLowerCase(JSText.trim(name))).utf8)
    }
}
