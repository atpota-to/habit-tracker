// What the device says of itself (docs/ios/port/05-utils-trackers.md §2.35).

import Testing
import UIKit

@testable import Tracker

@MainActor struct DeviceTraitsTests {
    @Test func theyAreTheSystems() {
        #expect(DeviceTraits.reduceMotion == UIAccessibility.isReduceMotionEnabled)
        #expect(DeviceTraits.isPhone == (UIDevice.current.userInterfaceIdiom == .phone))
        #expect(DeviceTraits.hasCamera == UIImagePickerController.isSourceTypeAvailable(.camera))
    }
}
