// A key of a hardware keyboard, pressed as the keyboard itself would
// (docs/ios/port/10-design-system.md §11).
//
// `XCUIElement.typeKey` drops Page Up, Page Down, Home, End and the two Delete
// keys on an iOS 27.2 simulator: no press reaches the app, whatever has the
// focus, nor do Return and Esc while a field is written in. XCTest's own event
// does, so this sends that. It isn't in its headers,
// so a key says whether it went.

import XCTest

nonisolated enum HardwareKey: UInt32 {
    // The keys' usages on the HID keyboard page.
    case four = 0x21
    case enter = 0x28
    case escape = 0x29
    case delete = 0x2A
    case home = 0x4A
    case pageUp = 0x4B
    case forwardDelete = 0x4C
    case end = 0x4D
    case pageDown = 0x4E
    case rightArrow = 0x4F
    case leftArrow = 0x50
    case downArrow = 0x51
    case upArrow = 0x52

    @MainActor func press() -> Bool {
        typealias Make = @convention(c) (AnyObject, Selector, UInt32, UInt32, Double) -> AnyObject
        typealias Send = @convention(c) (AnyObject, Selector, AnyObject, UnsafeMutableRawPointer?) -> Bool
        let keyboardPage: UInt32 = 7
        guard let event = NSClassFromString("XCDeviceEvent"),
            let make = class_getClassMethod(event, NSSelectorFromString("deviceEventWithPage:usage:duration:")),
            let send = class_getInstanceMethod(XCUIDevice.self, NSSelectorFromString("performDeviceEvent:error:"))
        else { return false }
        let press = unsafeBitCast(method_getImplementation(make), to: Make.self)(
            event, method_getName(make), keyboardPage, rawValue, 0.05)
        return unsafeBitCast(method_getImplementation(send), to: Send.self)(
            XCUIDevice.shared, method_getName(send), press, nil)
    }
}
