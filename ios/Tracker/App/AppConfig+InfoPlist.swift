// The build's addresses, from the app's Info.plist (docs/ios/port/03-services.md
// §3.2; 00-conventions.md §1.4).

import Foundation
import TrackerKit

extension AppConfig {
    static let infoPlist = AppConfig { Bundle.main.object(forInfoDictionaryKey: $0.rawValue) as? String }
}
