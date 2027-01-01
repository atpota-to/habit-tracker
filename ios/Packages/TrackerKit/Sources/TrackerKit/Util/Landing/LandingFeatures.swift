// The landing's words under its board (docs/ios/port/
// 11-screens-home-checkin.md §10.1b; `src/utils/landingFeatures.js` and
// `src/screens/landing/DataLevels.jsx`): the headline's second line; "What
// else it does", three cards with a made-up sample each and four shorter
// items; and the three words for who can see a tracker.
//
// Each says only what this app does too. A source is named as the connection
// form names it, and a group's way in as `AtGroupJoinPolicy` does. Nothing
// here opens anything.

import Foundation

public enum LandingFeatures {
    /// The headline's second line: two sentences, which a narrow cell breaks
    /// between and never inside.
    public static let heroLines = ["You own the data.", "Other apps can use it too."]
    public static let title = "What else it does"

    /// A sample row: a tracker, or a person or a group.
    public struct Row: Sendable, Hashable, Identifiable {
        public enum Mark: Sendable, Hashable {
            case tracker(emoji: String, color: TrackerLabel)
            case face(initials: String?)
        }

        public let id: String
        public let mark: Mark
        public let name: String
        public let reading: String
        /// Where a tracker that logs itself counts from, in the connection
        /// form's words.
        public let from: String?
    }

    public struct Card: Sendable, Hashable, Identifiable {
        public let id: String
        public let title: String
        /// "Beta".
        public let tag: String?
        public let text: String
        /// What the sample is, for VoiceOver.
        public let sample: String
        public let rows: [Row]
    }

    /// The first is the wide one.
    public static let cards = [
        Card(id: "auto", title: "Trackers that log themselves", tag: nil,
             text: "Connect a tracker to another Atmosphere app and it counts what you do there, from Bluesky posts "
                 + "to any other app’s records in your account.",
             sample: "Three trackers that log themselves",
             rows: [
                tracker("posts", "💬", .plum, "Posts", "12 posts this week", from: "app.bsky.feed.post"),
                tracker("artists", "🎧", .slate, "New artists", "87 of 100 artists", from: "fm.teal.alpha.feed.play"),
                tracker("writing", "✍️", .mustard, "Writing", "3 essays this month", from: "site.standard.document"),
             ]),
        Card(id: "challenges", title: "Challenges", tag: nil,
             text: "Set a goal, invite friends, and everyone counts toward it with a tracker of their own.",
             sample: "Three challenges",
             rows: [
                tracker("books", "📚", .kraft, "Twelve books", "7 of 12 books · 2nd of 5"),
                tracker("stretch", "🤸", .moss, "Stretch every day", "9-day streak · 1st of 4"),
                tracker("rides", "🚴", .slate, "Easy rides", "3 rides this week · 4th of 9"),
             ]),
        Card(id: "groups", title: "Groups", tag: "Beta",
             text: "A group keeps its name, members and roles in every app that supports Atmosphere Groups.",
             sample: "A group and two of its members",
             rows: [
                Row(id: "group", mark: .face(initials: "SR"), name: "Saturday Long Run",
                    reading: "24 members · \(AtGroupJoinPolicy.open.short)", from: nil),
                Row(id: "rowan", mark: .face(initials: nil), name: "Rowan", reading: "Pace setter", from: nil),
                Row(id: "imani", mark: .face(initials: nil), name: "Imani", reading: "Member", from: nil),
             ]),
    ]

    private static func tracker(_ id: String, _ emoji: String, _ color: TrackerLabel, _ name: String, _ reading: String,
                                from collection: String? = nil) -> Row {
        Row(id: id, mark: .tracker(emoji: emoji, color: color), name: name, reading: reading, from: collection.map(sourceWords))
    }

    /// The app's name where the connection form knows it, else its NSID.
    static func sourceWords(_ collection: String) -> String {
        Connections.knownSources.first { $0.collection == collection }?.name ?? collection
    }
}

/// A word with a sentence or two after it, in the landing's lists.
public struct LandingWord<ID: Hashable & Sendable>: Sendable, Hashable, Identifiable {
    public let id: ID
    public let word: String
    public let text: String
    /// A quieter line after the sentence.
    public let more: String?
}

/// The four shorter items.
public enum LandingNote: String, Sendable, CaseIterable {
    case checkins, library, workouts, agent

    public static let words: [LandingWord<LandingNote>] = [
        .init(id: .checkins, word: "Check-ins",
              text: "A check-in asks about the trackers you pick, one card at a time. About two minutes.", more: nil),
        .init(id: .library, word: "Books and films",
              text: "Kept in Bookhive and Popfeed, so your shelf and your diary are there too.", more: nil),
        .init(id: .workouts, word: "Workouts and routes",
              text: "Bring in runs and rides from GPX or FIT files. A route is saved only if you turn routes on.", more: nil),
        .init(id: .agent, word: "Agent access",
              text: "An AI agent can read your trackers and log to them in your own account.", more: nil),
    ]
}

/// "How your data works", in the three words for who can see a tracker. A
/// visitor's host may not serve spaces and the landing can't know, so that one
/// says so.
public enum DataLevel: String, Sendable, CaseIterable {
    case everyone = "public", offProfile = "off", space

    public static let words: [LandingWord<DataLevel>] = [
        .init(id: .everyone, word: "Public",
              text: "On your profile and in friends’ feeds, like a Bluesky post. New trackers start here, except health ones, which ask you first.",
              more: nil),
        .init(id: .offProfile, word: "Off your profile",
              text: "Kept off feeds and your profile here. The record can still be looked up, like an unlisted link.", more: nil),
        .init(id: .space, word: "A private space",
              text: "Only the people in it can ask for it. Spaces are new, so you may not be able to make one yet.",
              more: SpaceCopy.notEncrypted),
    ]
}
