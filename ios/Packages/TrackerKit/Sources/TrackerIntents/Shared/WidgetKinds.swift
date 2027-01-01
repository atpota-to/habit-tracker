// The widgets' and the controls' kinds (docs/ios/port/00-conventions.md §2):
// what WidgetKit keeps a placed one by, so none of them ever changes.

#if canImport(AppIntents)
public enum WidgetKinds {
    public static let today = "app.ethogram.widget.today"
    public static let nextCheckin = "app.ethogram.widget.nextCheckin"
    public static let challenge = "app.ethogram.widget.challenge"
    public static let tracker = "app.ethogram.widget.tracker"
    public static let quickLog = "app.ethogram.widget.log"

    public static let timerControl = "app.ethogram.control.timer"
    public static let markDoneControl = "app.ethogram.control.markDone"
    public static let startCheckinControl = "app.ethogram.control.startCheckin"
}
#endif
