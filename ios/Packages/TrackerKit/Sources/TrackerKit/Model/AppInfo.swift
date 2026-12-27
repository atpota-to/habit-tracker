// src/constants/app.js (docs/ios/port/01-model.md §3.16, §4.17): every
// string that names the app. The name is undecided (D-14), so the web and
// the app both say "[App name]"; naming it is an edit here and in app.js.

import Foundation

public enum AppInfo: Sendable {
    /// `APP_NAME`.
    public static let name = "[App name]"
    /// `APP_SHORT_NAME`.
    public static let shortName = name
    /// `APP_TAGLINE`.
    public static let tagline = "Check in once or twice a day. Track anything."
    /// `APP_DESCRIPTION`.
    public static let description = "\(tagline) Your data lives in your own account."
}
