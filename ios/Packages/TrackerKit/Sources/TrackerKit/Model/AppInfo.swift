// src/constants/app.js (docs/ios/port/01-model.md §3.16, §4.17): every
// string that names the app (D-14). A new name is an edit here, in app.js and
// in Config/Base.xcconfig.

import Foundation

public enum AppInfo: Sendable {
    /// `APP_NAME`.
    public static let name = "Ethogram"
    /// `APP_SHORT_NAME`.
    public static let shortName = name
    /// `APP_TAGLINE`.
    public static let tagline = "Track anything in your life, alone or with friends."
    /// `APP_DESCRIPTION`.
    public static let description = "\(tagline) Your data lives in your own account."
}
