// app/keyboard.js, its rules (11 §2.12; design spec §8; D-17, WCAG 2.1.4):
// which key presses the app's shortcuts may take. The stack of handlers
// itself is the app's `ShortcutLayer`.
//
// Key names are the web's: a lower-case letter ("n", "l"), a digit ("1"),
// "/", "Space", and the DOM names of the others ("Escape", "ArrowLeft").
//
// - Single-character keys (letters, digits, "/", Space) fire only while the
//   Keyboard shortcuts setting is on (per device, on by default). Escape
//   and the arrows are not character keys and stay on.
// - Nothing fires while focus is in a text field, with Control, Command or
//   Option held, or while an input method is composing.
// - Space never takes a press from a focused button or other control that
//   Space activates; character keys never reach into a menu, a list of
//   options or a group of radios, which own their typing and their digits.
// - While a sheet or dialog is open the page's shortcuts are off: it owns
//   Escape and its own keys.

public enum KeyboardRules {
    /// The binding name of the space bar.
    public static let space = "Space"
    /// The binding name of Escape.
    public static let escape = "Escape"
    /// The binding name of the left arrow.
    public static let arrowLeft = "ArrowLeft"

    /// keyName: the binding name of a pressed key, from the key as the web
    /// names it (`KeyboardEvent.key`): a single character in lower case, a
    /// space as "Space", any other name as it is. `""` for no key.
    public static func keyName(_ key: String?) -> String {
        guard let key, !key.isEmpty else { return "" }
        if JSText.utf8Equal(key, " ") || JSText.utf8Equal(key, "Spacebar") { return space }
        if JSText.utf16Count(key) == 1 { return JSText.lowercased(key) }
        return key
    }

    /// Whether a binding name is a single-character key: "Space", or one
    /// UTF-16 unit.
    public static func isCharacterKey(_ name: String) -> Bool {
        JSText.utf8Equal(name, space) || JSText.utf16Count(name) == 1
    }

    /// Where a key press landed.
    public struct PressContext: Sendable, Hashable {
        /// Something has taken the press already.
        public var handled: Bool
        /// An input method is composing (marked text).
        public var composing: Bool
        /// Control, Command or Option is held.
        public var modifier: Bool
        /// Focus is somewhere a typed character belongs: a text field, a
        /// text view, a picker that is typed into.
        public var inTextField: Bool
        /// A sheet or dialog is open.
        public var modalOpen: Bool
        /// Focus is inside a menu, a list of options or a group of radios
        /// (a picker, a segmented control).
        public var inTypeaheadOwner: Bool
        /// Focus is on a button, a link or another control that Space
        /// activates.
        public var onSpaceTarget: Bool

        public init(handled: Bool = false, composing: Bool = false, modifier: Bool = false, inTextField: Bool = false,
                    modalOpen: Bool = false, inTypeaheadOwner: Bool = false, onSpaceTarget: Bool = false) {
            self.handled = handled
            self.composing = composing
            self.modifier = modifier
            self.inTextField = inTextField
            self.modalOpen = modalOpen
            self.inTypeaheadOwner = inTypeaheadOwner
            self.onSpaceTarget = onSpaceTarget
        }
    }

    /// The gate of keyboard.js#onKeyDown: whether the shortcut layers get a
    /// press of the key with this binding name. `shortcutsOn` is the
    /// device's Keyboard shortcuts setting.
    public static func reachesShortcuts(_ name: String, press: PressContext, shortcutsOn: Bool) -> Bool {
        if press.handled || press.composing || press.modifier { return false }
        if name.isEmpty { return false }
        if press.inTextField { return false }
        if press.modalOpen { return false }
        if isCharacterKey(name) {
            if !shortcutsOn { return false }
            if press.inTypeaheadOwner { return false }
            if JSText.utf8Equal(name, space), press.onSpaceTarget { return false }
        }
        return true
    }

    /// The walk of keyboard.js#onKeyDown down the layers: the newest layer
    /// that binds the key is asked first, and one that answers false passes
    /// the key down to the layer below.
    ///
    /// `layers` is oldest first. `run` is asked for a layer and answers nil
    /// when the layer does not bind the key, false when its handler passed
    /// the key on, and true when it took it. Returns whether any layer took
    /// the key.
    public static func deliver<Layer>(to layers: [Layer], run: (Layer) -> Bool?) -> Bool {
        for layer in layers.reversed() where run(layer) == true {
            return true
        }
        return false
    }
}
