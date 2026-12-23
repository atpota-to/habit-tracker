// Which yes or no the Mark Done control ticks (docs/ios/port/21-appintents-siri.md
// §10.2).

#if canImport(AppIntents)
import AppIntents

public struct SelectHabitControlIntent: ControlConfigurationIntent {
    public static let title: LocalizedStringResource = "Choose Habit"
    public static let isDiscoverable = false

    @Parameter(title: "Habit")
    public var habit: HabitEntity?

    public init() {}
}
#endif
