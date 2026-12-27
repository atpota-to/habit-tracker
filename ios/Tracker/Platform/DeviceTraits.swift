// What this device is and has been asked to do, for code that has no view's
// environment to read (docs/ios/port/05-utils-trackers.md §2.35;
// `src/utils/device.js`, `geom.js`). A view reads `\.accessibilityReduceMotion`
// and `\.layoutMode` instead: they follow its window.

import TrackerKit
import UIKit

enum DeviceTraits {
    /// `prefersReducedMotion()`: a tap that is felt and a celebration stay still.
    static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    /// An iPhone, whatever the window's width.
    static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// What a sentence calls it.
    static var word: DeviceWord { isPhone ? .iPhone : .iPad }

    /// It can take a photo: false without a camera, and where Screen Time or
    /// an organisation keeps it from apps.
    static var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
}
