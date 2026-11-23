// app/keyboard.js, its rules (11 §2.12; design spec §8; D-17, WCAG 2.1.4):
// which key presses the app's shortcuts may take. The stack of handlers
// itself is the app's `ShortcutLayer`.
//
// Key names are the web's: a lower-case letter ("n", "l"), a digit ("1"),
// "/", "Space", and the DOM names of the others ("Escape", "ArrowLeft").
// iOS names a key otherwise (Escape is the character U+001B, an arrow
// U+F700 to U+F703): `keyName(native:)` is the way in from a key press the
// system hands over, `keyName(_:)` the exact port it ends in.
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
    ///
    /// Not for a key as iOS hands it over. There Escape, Return, Tab,
    /// Delete and the arrows arrive as one control or private-use
    /// character each, which this reads as a character key: such a key
    /// would switch off with the Keyboard shortcuts setting and match no
    /// binding. A native key goes through `keyName(native:)`.
    public static func keyName(_ key: String?) -> String {
        guard let key, !key.isEmpty else { return "" }
        if JSText.utf8Equal(key, " ") || JSText.utf8Equal(key, "Spacebar") { return space }
        if JSText.utf16Count(key) == 1 { return JSText.lowercased(key) }
        return key
    }

    // MARK: A key as iOS names it

    /// The binding name of a key as iOS hands it over: the character of a
    /// SwiftUI `KeyPress` (`key.character`, a `KeyEquivalent`'s, or
    /// `characters`), or a `UIKey`'s `charactersIgnoringModifiers`, which
    /// spells the keys with no character as the `UIKeyCommand.input…`
    /// constants. `""` for no key.
    ///
    /// - Escape (U+001B) is "Escape"; the arrows (U+F700 to U+F703, or
    ///   `UIKeyInputUpArrow` and its three fellows) are "ArrowUp",
    ///   "ArrowDown", "ArrowLeft" and "ArrowRight".
    /// - Return and Enter are "Enter", Tab "Tab", Delete "Backspace" and
    ///   Forward Delete "Delete"; Home, End, Page Up, Page Down and Clear
    ///   take their DOM names.
    /// - Any other control character, and any other code the system keeps
    ///   for a function key (U+F700 to U+F8FF), is "Unidentified", the
    ///   DOM's name for a key it cannot name. `UIKeyInputDelete` is
    ///   "Backspace", as Delete's character is; any other `UIKeyInput…`
    ///   constant is named by what follows the prefix (`UIKeyInputEscape`
    ///   is "Escape", `UIKeyInputPageUp` "PageUp").
    /// - Everything else is `keyName(_:)` of it: a letter in lower case, a
    ///   space as "Space".
    ///
    /// So no key without a character of its own is ever a character key:
    /// Escape and the arrows stay on with the setting off, as on the web.
    public static func keyName(native key: String?) -> String {
        guard let key, !key.isEmpty else { return "" }
        var scalars = key.unicodeScalars.makeIterator()
        if let first = scalars.next() {
            let second = scalars.next()
            if second == nil, let name = nativeName(first) { return name }
            if first == "\r", second == "\n", scalars.next() == nil { return enter }
        }
        if key.utf8.starts(with: uiKitPrefix.utf8) {
            let rest = String(decoding: key.utf8.dropFirst(uiKitPrefix.utf8.count), as: UTF8.self)
            if let known = uiKitNames.first(where: { JSText.utf8Equal($0.input, rest) }) { return known.name }
            return rest.isEmpty || isCharacterKey(rest) ? unidentified : rest
        }
        return keyName(key)
    }

    /// `keyName(native:)` of one character (`KeyPress.key.character`).
    public static func keyName(character: Character) -> String {
        keyName(native: String(character))
    }

    private static let enter = "Enter"
    private static let backspace = "Backspace"
    private static let unidentified = "Unidentified"
    private static let uiKitPrefix = "UIKeyInput"
    /// The `UIKeyInput…` constants whose DOM name is not what follows the
    /// prefix.
    private static let uiKitNames: [(input: String, name: String)] = [
        ("UpArrow", "ArrowUp"), ("DownArrow", "ArrowDown"), ("LeftArrow", arrowLeft), ("RightArrow", "ArrowRight"),
        ("Delete", backspace),
    ]

    /// The DOM name of a key that iOS writes as one character with no
    /// glyph: SwiftUI's `KeyEquivalent` constants, which are AppKit's
    /// function-key codes, and the ASCII controls a keyboard sends. nil for
    /// a character that is a key's own.
    private static func nativeName(_ scalar: Unicode.Scalar) -> String? {
        switch scalar.value {
        case 0x1B: escape
        case 0xF700: "ArrowUp"
        case 0xF701: "ArrowDown"
        case 0xF702: arrowLeft
        case 0xF703: "ArrowRight"
        case 0x0D, 0x0A, 0x03: enter           // Return, a line feed, Enter on the number pad
        case 0x09, 0x19: "Tab"                 // Tab, and Shift-Tab's back tab
        case 0x08, 0x7F: backspace             // Delete, as either system spells it
        case 0xF728: "Delete"                  // Forward Delete
        case 0xF729: "Home"
        case 0xF72B: "End"
        case 0xF72C: "PageUp"
        case 0xF72D: "PageDown"
        case 0xF739: "Clear"
        case 0x00...0x1F, 0x80...0x9F, 0xF700...0xF8FF: unidentified
        default: nil
        }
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
