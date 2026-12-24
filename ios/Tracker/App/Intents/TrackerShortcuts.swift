// The phrases Siri knows without being told, and what Shortcuts and Spotlight
// offer first (docs/ios/port/21-appintents-siri.md §8). An app has ten; this
// has nine, and logging a workout goes without (C-67, I-90).

import AppIntents
import TrackerIntents

nonisolated struct TrackerShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .grayBrown }

    /// Clock's own.
    static var negativePhrases: NegativeAppShortcutPhrases {
        NegativeAppShortcutPhrases(phrases: ["Start a timer", "Stop the timer"])
    }

    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartCheckinIntent(),
            phrases: [
                "Check in with \(.applicationName)",
                "Start my check-in in \(.applicationName)",
                "Start my \(\.$checkin) check-in in \(.applicationName)",
            ],
            shortTitle: "Check In",
            systemImageName: "sun.horizon"
        )
        AppShortcut(
            intent: LogValueIntent(),
            phrases: [
                "Log \(\.$tracker) in \(.applicationName)",
                "Add to \(\.$tracker) in \(.applicationName)",
                "Log a value in \(.applicationName)",
            ],
            shortTitle: "Log a Value",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: MarkHabitDoneIntent(),
            phrases: [
                "Mark \(\.$habit) done in \(.applicationName)",
                "Check off \(\.$habit) in \(.applicationName)",
                "I did \(\.$habit) in \(.applicationName)",
            ],
            shortTitle: "Mark Done",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: RateMoodIntent(),
            phrases: [
                "Rate my mood in \(.applicationName)",
                "Log my mood in \(.applicationName)",
                "Log a \(\.$level) mood in \(.applicationName)",
            ],
            shortTitle: "Rate Mood",
            systemImageName: "face.smiling"
        )
        AppShortcut(
            intent: StartTimerIntent(),
            phrases: [
                "Start \(\.$tracker) in \(.applicationName)",
                "Start my \(\.$tracker) timer in \(.applicationName)",
                "Start a timer in \(.applicationName)",
            ],
            shortTitle: "Start Timer",
            systemImageName: "play.circle"
        )
        AppShortcut(
            intent: StopTimerIntent(),
            phrases: [
                "Stop the timer in \(.applicationName)",
                "Stop timing in \(.applicationName)",
                "Stop my \(.applicationName) timer",
            ],
            shortTitle: "Stop Timer",
            systemImageName: "stop.circle"
        )
        AppShortcut(
            intent: AddNoteIntent(),
            phrases: [
                "Add a note to \(\.$tracker) in \(.applicationName)",
                "Write in my \(\.$tracker) in \(.applicationName)",
                "Add a note in \(.applicationName)",
            ],
            shortTitle: "Add a Note",
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent: GetTodayProgressIntent(),
            phrases: [
                "How am I doing today in \(.applicationName)",
                "What's left today in \(.applicationName)",
                "Show today in \(.applicationName)",
            ],
            shortTitle: "Today",
            systemImageName: "checklist"
        )
        AppShortcut(
            intent: GetStreakIntent(),
            phrases: [
                "What's my \(\.$tracker) streak in \(.applicationName)",
                "How long is my \(\.$tracker) streak in \(.applicationName)",
            ],
            shortTitle: "Streak",
            systemImageName: "flame"
        )
    }
}
