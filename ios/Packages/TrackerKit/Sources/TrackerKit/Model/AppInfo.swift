// src/constants/app.js (01 §3.16, §4.17): the app's name and the sentences
// that say what it is.
//
// The name is the placeholder until decision D-14 picks one (00 I-2). Every
// string that names the app reads `AppInfo.name`, built as the web builds
// it, so a shared post or a link card reads the same from both apps. Naming
// the app is four edits: `app.js`, the backend's `client_name`, this file
// and `TRACKER_DISPLAY_NAME`. `AppInfoTests` fails until this file follows
// `app.js` (`js-model-app.json`).
//
// This is not the label under the icon. `CFBundleDisplayName` is
// `$(TRACKER_DISPLAY_NAME)`, "Tracker" until D-14, because a placeholder in
// brackets there would be all a tester sees.

public enum AppInfo: Sendable {
    /// `APP_NAME`.
    public static let name = "[App name]"

    /// `APP_SHORT_NAME`: the web's home-screen label, the same as the name
    /// while that fits. Nothing in this app reads it. It is here so that
    /// this file and `app.js` stay one for one.
    public static let shortName = name

    /// `APP_TAGLINE`: the line under a share that has no subtitle of its
    /// own.
    public static let tagline = "Check in once or twice a day. Track anything."

    /// `APP_DESCRIPTION`: the web's manifest and page description. Nothing
    /// in this app reads it.
    public static let description = "\(tagline) Your data lives in your own account."
}
