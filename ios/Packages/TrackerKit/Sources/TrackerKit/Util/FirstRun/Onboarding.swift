// When first run opens, and a set of personas' suggestions
// (docs/ios/port/05-utils-trackers.md §2.30, §3.3; `src/utils/onboarding.js`;
// vectors §5.13.4).

import Foundation

/// The parts of the store first run and the gate read.
public struct OnboardingFacts: Sendable, Hashable {
    /// The store's `status`, `loadedAt` and `settledAt`.
    public var load: LoadFacts
    /// `preferences.value.onboardedAt`, set on finish and on skip, and synced.
    public var onboardedAt: String?
    public var hasTrackers: Bool
    public var hasFolders: Bool

    public init(load: LoadFacts, onboardedAt: String?, hasTrackers: Bool, hasFolders: Bool) {
        self.load = load
        self.onboardedAt = onboardedAt
        self.hasTrackers = hasTrackers
        self.hasFolders = hasFolders
    }
}

/// A chosen persona and the presets it is the first to suggest.
public struct SuggestionGroup: Sendable, Hashable, Identifiable {
    public var persona: Persona
    public var presets: [OnboardingPreset]
    public var id: String { persona.id }

    public init(persona: Persona, presets: [OnboardingPreset]) {
        self.persona = persona
        self.presets = presets
    }
}

/// An area to make with what is seeded (`seedOnboarding`'s groups): its name
/// and its members' item ids. No icon, since nothing draws a folder's.
public struct FolderDef: Sendable, Hashable {
    public var name: String
    public var ids: [String]

    public init(name: String, ids: [String]) {
        self.name = name
        self.ids = ids
    }
}

public enum Onboarding {
    /// `needsOnboarding`: should first run open on its own? Only for an account
    /// a whole load this session has just confirmed is empty. A snapshot,
    /// a failed read or an offline device would make an existing account look
    /// new. (A replay from Settings is not this rule's.)
    public static func needsOnboarding(_ store: OnboardingFacts, online: Bool) -> Bool {
        guard store.load.status == .ready, store.load.loadedAt != nil, online else { return false }
        return looksFirstRun(store)
    }

    /// `looksFirstRun`: no trackers, no folders and never onboarded, whether
    /// or not a load has confirmed it.
    public static func looksFirstRun(_ store: OnboardingFacts) -> Bool {
        (store.onboardedAt ?? "").isEmpty && !store.hasTrackers && !store.hasFolders
    }

    // MARK: Suggestions

    /// `buildGroups(selectedIds, essentials)`: the chosen personas'
    /// suggestions, each preset under the first that suggests it (Essentials
    /// first where asked for, then the personas in the catalogue's order,
    /// never the order picked), so a shared one like Sleep appears once. A
    /// persona left with none is dropped.
    public static func buildGroups(_ selectedIds: Set<String>, essentials: Bool) -> [SuggestionGroup] {
        var seen = Set<String>()
        let chosen = (essentials ? [OnboardingPresets.essentials] : [])
            + OnboardingPresets.personas.filter { selectedIds.contains($0.id) }
        return chosen.compactMap { persona in
            let presets = persona.presetIds.compactMap { id -> OnboardingPreset? in
                guard !seen.contains(id), let preset = OnboardingPresets.preset(id) else { return nil }
                seen.insert(id)
                return preset
            }
            return presets.isEmpty ? nil : SuggestionGroup(persona: persona, presets: presets)
        }
    }

    /// `groupPresetIds(groups)`: every suggested preset, in the groups' order:
    /// what "keep all" keeps.
    public static func groupPresetIds(_ groups: [SuggestionGroup]) -> [String] {
        groups.flatMap { $0.presets.map(\.id) }
    }

    /// `defaultFolderIds(groups)`: the personas that start as an area, every
    /// one suggesting two or more trackers.
    public static func defaultFolderIds(_ groups: [SuggestionGroup]) -> Set<String> {
        Set(groups.filter { $0.presets.count >= 2 }.map(\.persona.id))
    }

    /// `folderDefsFor(groups, folders, enabled)`: an area per group kept as
    /// one (`folders`: persona ids) that still has two or more kept presets
    /// (`enabled`: preset ids).
    public static func folderDefsFor(_ groups: [SuggestionGroup], folders: Set<String>, enabled: Set<String>) -> [FolderDef] {
        groups.filter { folders.contains($0.persona.id) }
            .map { FolderDef(name: $0.persona.label, ids: $0.presets.map(\.id).filter(enabled.contains)) }
            .filter { $0.ids.count >= 2 }
    }

    /// `seedItemsFor(groups, enabled, { now })`: a tracker for every kept
    /// preset (`enabled`: preset ids), each once and in the groups' order, and
    /// those presets themselves.
    public static func seedItems(_ groups: [SuggestionGroup], enabled: Set<String>, now: Date, system: UnitSystem,
                                 cal: JSCalendar) -> (items: [SeedItem], picked: [OnboardingPreset]) {
        var seen = Set<String>(), items: [SeedItem] = [], picked: [OnboardingPreset] = []
        for preset in groups.flatMap(\.presets) where enabled.contains(preset.id) && seen.insert(preset.id).inserted {
            guard let fields = Drafts.presetFields(preset, now: now, system: system, cal: cal) else { continue }
            items.append(SeedItem(id: preset.id, substrate: preset.substrate, fields: fields))
            picked.append(preset)
        }
        return (items, picked)
    }
}
