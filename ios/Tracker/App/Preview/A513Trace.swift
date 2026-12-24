#if DEBUG
import GameController
import SwiftUI
import UIKit

// TEMPORARY: never committed.
@MainActor enum A513Trace {
    static var file: FileHandle?
    static var isOn = false
    static func start() {
        let arguments = ProcessInfo.processInfo.arguments
        guard !isOn, let at = arguments.firstIndex(of: "-a513-trace"), arguments.indices.contains(at + 1) else { return }
        isOn = true
        FileManager.default.createFile(atPath: arguments[at + 1], contents: nil)
        file = FileHandle(forWritingAtPath: arguments[at + 1])
        say("start")
        let center = NotificationCenter.default
        for name in [UITextField.textDidChangeNotification, UITextField.textDidBeginEditingNotification, UITextField.textDidEndEditingNotification] {
            center.addObserver(forName: name, object: nil, queue: nil) { note in
                nonisolated(unsafe) let field = note.object as? UITextField
                MainActor.assumeIsolated { say("\(name.rawValue) \(field?.text ?? "nil")") }
            }
        }
        for name in [UIResponder.keyboardWillHideNotification, UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillChangeFrameNotification, .GCKeyboardDidConnect, .GCKeyboardDidDisconnect] {
            center.addObserver(forName: name, object: nil, queue: nil) { _ in MainActor.assumeIsolated { say(name.rawValue) } }
        }
        let a = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.sendEvent(_:)))!
        let b = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.a513SendEvent(_:)))!
        method_exchangeImplementations(a, b)
    }
    static func say(_ words: String) {
        file?.write(Data("\(String(format: "%.4f", CACurrentMediaTime())) \(words)\n".utf8))
    }
}

extension UIApplication {
    @objc func a513SendEvent(_ event: UIEvent) {
        if let presses = event as? UIPressesEvent {
            for press in presses.allPresses {
                A513Trace.say("press \(press.phase.rawValue) \(press.key.map { $0.characters.debugDescription } ?? "?")")
            }
        }
        a513SendEvent(event)
    }
}
#endif
