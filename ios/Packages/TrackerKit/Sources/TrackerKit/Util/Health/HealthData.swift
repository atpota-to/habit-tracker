// Which trackers are about someone's health, so nobody's health starts Public
// without them saying so (D-35; `src/utils/healthData.js`). The store, New
// tracker, first run, New area, Track this too and Duplicate all ask it.
// Change one, change both: HealthDataTests.swift and
// scripts/check-health-data.mjs hold the same cases.
//
// A new tracker starts as the account's "New trackers start as", Public until
// it is changed. A health one has no start at all: it can't be made until who
// can see it is picked. Health is:
//
// - anything linked to Apple Health
// - one logged by hand whose name says weight, sleep, mood, therapy, heart
//   rate, blood pressure, cycle, symptoms, medication, vitamins, alcohol or
//   smoking, or whose unit is bpm or mmHg (therapy, vitamins and smoking
//   since D-60, whose ideas name them)
// - a workout's heart rate columns (`isHeartKey`), whatever the workout's own
//   answer
//
// Water, steps and workouts logged by hand are ordinary trackers.
//
// A name is matched by English words, so this misses some ("Fibro", a name in
// another language), which start as any tracker does, and asks about a few
// that aren't health ("Cycle to work"). Asking costs one press and a miss can
// publish something, so a word that could go either way is in the list. A
// form's own columns aren't read: a strength log's Weight is the bar's.
//
// Where a tracker's figures go is another question (`HealthPolicy`): one
// linked to Apple Health keeps them on this device until its owner says
// otherwise, whoever can see the tracker.

import Foundation

public enum HealthData {
    // MARK: - The words

    /// `HEALTH_WORDS`: one word of a name that makes it a health one.
    public static let words: [String] = """
        weight weigh weighing bodyweight bmi
        sleep sleeps sleeping slept asleep nap naps insomnia
        mood moods anxiety anxious depression depressed
        therapy therapist counselling counseling
        heartrate heartbeat pulse hrv ecg palpitations
        systolic diastolic hypertension
        cycle period periods menstrual menstruation menopause ovulation fertility pregnancy pregnant pms
        symptom symptoms migraine migraines headache headaches pain pains nausea cramps seizure seizures fatigue fever asthma allergy allergies
        medication medications medicine medicines meds pill pills prescription prescriptions insulin glucose inhaler antidepressant \
        antidepressants antibiotic antibiotics dose doses dosage
        vitamin vitamins supplement supplements
        alcohol alcoholic drinks sober sobriety
        smoking smoke cigarette cigarettes vape vaping nicotine tobacco
        """.split(whereSeparator: \.isWhitespace).map(String.init)

    /// `HEALTH_PHRASES`: words that only say it together, in order.
    public static let phrases = [
        "body fat", "body mass", "heart rate", "blood pressure", "blood sugar", "blood oxygen", "state of mind", "mental health",
        "birth control", "no drinking", "quit drinking", "stop drinking", "dry january",
    ]

    /// `HEALTH_UNITS`: units nothing but a body is measured in here (a
    /// metronome's bpm is asked about too).
    public static let units = ["bpm", "mmhg"]

    private static let wordSet = Set(words), unitSet = Set(units)

    /// "Heart-rate, résumé 2" → `["heart", "rate", "resume"]`: runs of a to z,
    /// with case and accents gone, so nothing else in a name matters.
    private static func tokens(_ s: String?) -> [String] {
        var bare = String.UnicodeScalarView()
        for u in (s ?? "").decomposedStringWithCompatibilityMapping.unicodeScalars where !(0x300 ... 0x36F).contains(u.value) {
            bare.append(u)
        }
        return String(bare).lowercased().unicodeScalars.split { !("a" ... "z").contains($0) }.map { String(Substring($0)) }
    }

    // MARK: - Is it a health one?

    /// `namesHealth(name)`: does this name say health?
    public static func namesHealth(_ name: String?) -> Bool {
        let list = tokens(name)
        if list.contains(where: wordSet.contains) { return true }
        let said = " \(list.joined(separator: " ")) "
        return phrases.contains { said.contains(" \($0) ") }
    }

    private static func unitSaysHealth(_ unit: String?) -> Bool { unitSet.contains(tokens(unit).joined()) }

    /// `isHealthRecord(value)`: is this tracker's record (yours, someone
    /// else's or a preset) a health one?
    public static func isHealth(_ record: JSONObject) -> Bool {
        let link = record["health"]
        return link?.objectValue != nil || link?.arrayValue != nil || namesHealth(record["name"]?.stringValue)
            || unitSaysHealth(record["unit"]?.stringValue)
    }

    /// `isHealthDraft(draft)`: is the tracker this draft makes a health one?
    /// Read as it is typed. From Apple Health, always.
    public static func isHealth(_ draft: TrackerDraft) -> Bool {
        draft.health != nil || namesHealth(draft.name) || unitSaysHealth(draft.config.unit)
    }

    // MARK: - A workout's heart rate

    /// `isHeartKey(key)`: one of a workout's heart rate columns
    /// (`Workout.fields`' fixed keys).
    public static func isHeartKey(_ key: String?) -> Bool { key == "hr" || key == "hrMax" }

    /// A heart rate column with no visibility of its own, which reads as
    /// public.
    private static func saysNothing(_ column: JSONValue) -> Bool {
        guard let f = column.objectValue, isHeartKey(f["key"]?.stringValue) else { return false }
        return f["visibility"] != "unlisted" && f["visibility"] != "private"
    }

    /// `hasOpenHeart(value)`: does this workout's record have a heart rate
    /// column that would be as visible as the workout?
    public static func hasOpenHeart(_ record: JSONObject) -> Bool {
        record["entryMode"] == .string(FormEntryMode.workout.rawValue) && record["fields"]?.arrayValue?.contains(where: saysNothing) == true
    }

    /// `askHeart(rows)`: an editor's column rows with each heart rate one
    /// waiting for its answer. One that holds a visibility already has it.
    public static func askHeart(_ rows: [FieldDraftRow]) -> [FieldDraftRow] {
        rows.map { row in
            guard isHeartKey(row.key), (row.visibility ?? "").isEmpty else { return row }
            var out = row
            out.undecided = true
            return out
        }
    }

    /// `withHeartVisibility(value, visibility)`: a workout's record with those
    /// columns answered: public leaves them as they are (absent is public),
    /// anything else, no answer too, keeps them Off your profile.
    public static func withHeartVisibility(_ record: JSONObject, _ visibility: TrackerVisibility?) -> JSONObject {
        guard visibility != .public, hasOpenHeart(record), let columns = record["fields"]?.arrayValue else { return record }
        var out = record
        out["fields"] = .array(columns.map { column in
            guard saysNothing(column), var f = column.objectValue else { return column }
            f["visibility"] = .string(TrackerVisibility.unlisted.rawValue)
            return .object(f)
        })
        return out
    }

    // MARK: - The account's default

    /// `startsAs(preferences, { known })`: what a new tracker that isn't a
    /// health one starts as: the account's `defaultVisibility`, Public when it
    /// was never set. `known` false says the preferences record hasn't been
    /// read, so what the account chose isn't known: then Off your profile, and
    /// so for a value this app doesn't know, since a tracker can be made
    /// Public later and a published one can't be taken back. And so where the
    /// record says the choice is kept in the private space (`inPrivateSpace`,
    /// D-50), which this app doesn't read.
    public static func startsAs(_ preferences: JSONObject?, known: Bool = true) -> TrackerVisibility {
        switch preferences?["defaultVisibility"] {
        case .string("public")?: .public
        case nil, .null?: preferences?["inPrivateSpace"] != .bool(true) && (known || preferences != nil) ? .public : .unlisted
        default: .unlisted
        }
    }

    // MARK: - Asking

    /// What has to be picked before a tracker is made in the public repo.
    public struct Asks: Sendable, Hashable {
        /// Who can see the tracker.
        public var tracker: Bool
        /// Who can see its heart rate, asked only while the tracker would be
        /// Public: a column is never more visible than its tracker.
        public var heart: Bool

        public init(tracker: Bool = false, heart: Bool = false) {
            self.tracker = tracker
            self.heart = heart
        }

        public var isAsking: Bool { tracker || heart }
    }

    /// `healthAsks(value, starts)`: what has to be picked for one made from
    /// this record (a copy, a template's preset) that would start as `starts`.
    /// `linked`: Apple Health fills the original in on this device, which its
    /// record needn't say.
    public static func asks(_ record: JSONObject, starts: TrackerVisibility = .public, linked: Bool = false) -> Asks {
        let tracker = linked || isHealth(record)
        return Asks(tracker: tracker, heart: hasOpenHeart(record) && (tracker || starts == .public))
    }

    /// `PICK_WHO`: what stops New tracker while a health one has no answer.
    public static let pickWho = "Pick who can see it to continue"

    /// `pickEachWords(names)`: the same over a list of trackers (first run,
    /// New area), each by its name: "Pick who can see Sleep to go on." Past two
    /// it doesn't name them. `""` for none.
    public static func pickEachWords(_ names: [String]) -> String {
        let list = names.filter { !$0.isEmpty }
        guard !list.isEmpty else { return "" }
        return "Pick who can see \(list.count > 2 ? "each one" : list.joined(separator: " and ")) to go on."
    }

    /// `pickHeartWords(label)`: the same for a workout's heart rate columns:
    /// "Pick who can see average heart rate to continue".
    public static func pickHeartWords(_ label: String) -> String {
        let trimmed = JSText.trim(label), name = trimmed.isEmpty ? "heart rate" : trimmed
        return "Pick who can see \(name.prefix(1).lowercased())\(name.dropFirst()) to continue"
    }
}
