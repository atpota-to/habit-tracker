// What has to be in place before launch ends (docs/ios/port/00-conventions.md
// C-41): the app's parts, whose reminder centre takes the tap that opened the
// app. Apple Health's observers start here too (20 §5.4).

import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        AppContainer.shared.health?.observers.start()
        return true
    }
}
