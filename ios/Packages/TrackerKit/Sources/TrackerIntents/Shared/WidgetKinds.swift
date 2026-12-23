// The widgets' and the controls' kinds (docs/ios/port/00-conventions.md §2):
// what WidgetKit keeps a placed one by, so none of them ever changes.

#if canImport(AppIntents)
public enum WidgetKinds {
    public static let today = "to.atpota.tracker.widget.today"
    public static let nextCheckin = "to.atpota.tracker.widget.nextCheckin"
    public static let challenge = "to.atpota.tracker.widget.challenge"

    public static let timerControl = "to.atpota.tracker.control.timer"
    public static let markDoneControl = "to.atpota.tracker.control.markDone"
    public static let startCheckinControl = "to.atpota.tracker.control.startCheckin"
}
#endif
