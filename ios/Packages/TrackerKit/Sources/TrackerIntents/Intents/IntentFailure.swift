// Why an intent did nothing, in words that can be spoken with the phone
// locked: none names an account (docs/ios/port/21-appintents-siri.md §7).

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public enum IntentFailure {
    public static let signedOut = AppIntentError(description: "Open the app and sign in first.")
    /// Every id asked for is a record of another account signed in here.
    public static let otherAccount = AppIntentError(description: "That’s in another account on this device. Switch to it in the app first.")
    /// The account's data is being deleted: nothing here is read or logged.
    public static let deleting = AppIntentError(description: "\(AccountDeletionWords.meanwhile)")
    public static let noMoodTracker = AppIntentError(description: "There’s no mood tracker yet.")
    public static let noClock = AppIntentError(description: "No timer is running.")
    public static let noInvite = AppIntentError(description: "There’s no link to share yet.")
    /// Asked for where only the app's own process can.
    public static let openApp = AppIntentError(description: "Open the app to log this.")
    public static let seeInApp = AppIntentError(description: "Open the app to see this.")
    /// Nothing of the account has been read on this device yet.
    public static let notLoaded = AppIntentError(description: "Your trackers haven’t loaded yet. Try again in a moment.")
    /// The tracker, area or challenge has been deleted.
    public static let gone = AppIntentError(description: "That isn’t in your account any more.")

    public static func connected(_ name: String) -> AppIntentError {
        AppIntentError(description: "\(name) fills itself from another app, so it can’t be logged by hand.")
    }

    /// Its Apple Health figures stay off everything that can be read without
    /// opening the app.
    public static func figuresInApp(_ name: String) -> AppIntentError {
        AppIntentError(description: "\(name) shows its figures only in the app.")
    }

    public static func refused(_ why: IntentLogRefusal) -> AppIntentError { refused(why.message) }

    /// In the store's own words.
    public static func refused(_ words: String) -> AppIntentError { AppIntentError(description: "\(words)") }
}
#endif
