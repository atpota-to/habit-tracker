// src/constants/app.js (docs/ios/port/01-model.md §3.16, §4.17): every
// string that names the app. The name is Ethogram (D-14), the same here and
// in app.js.

import Foundation

public enum AppInfo: Sendable {
    /// `APP_NAME`.
    public static let name = "Ethogram"
    /// `APP_SHORT_NAME`.
    public static let shortName = name
    /// `APP_TAGLINE`.
    public static let tagline = "Check in once or twice a day. Track anything."
    /// `APP_DESCRIPTION`.
    public static let description = "\(tagline) Your data lives in your own account."
}
