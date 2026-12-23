// Today's figure, with a button for each yes or no still to do
// (docs/ios/port/21-appintents-siri.md §7.7). In the system's own colours: this
// package has none of the app's.

#if canImport(AppIntents)
import AppIntents
import SwiftUI
import TrackerKit

struct TodaySnippetView: View {
    let progress: DayProgressSnapshot

    private static let limit = 4

    private var habits: [TrackerSnapshot] { progress.remaining.filter(HabitEntity.accepts) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(progress.done) of \(progress.total)")
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .accessibilityLabel("\(progress.done) of \(progress.total) done")
            ForEach(habits.prefix(Self.limit)) { habit in
                Button(intent: MarkHabitDoneIntent(habit: HabitEntity(snapshot: habit))) {
                    Label(habit.name, systemImage: "circle")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Marks it done")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}
#endif
