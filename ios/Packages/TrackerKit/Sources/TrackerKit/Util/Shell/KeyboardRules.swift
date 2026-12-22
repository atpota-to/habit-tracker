// The hardware keyboard's rules
// (docs/ios/port/11-screens-home-checkin.md §2.12; `src/app/keyboard.js`,
// spec §8, D-17, WCAG 2.1.4). `ShortcutLayer` (the app) reads the key press
// and runs the handlers; what may fire, and which screen's key wins, is here.

import Foundation

public enum KeyboardRules {
    // MARK: Keys

    /// `keyName`: a binding's name for a key: a lower-case letter, a digit,
    /// `/`, `Space`, or the web's names for the others (`Escape`,
    /// `ArrowLeft`). `""` for no key. SwiftUI gives those others as one
    /// character each, which would read as letters to switch off, so they are
    /// named here.
    public static func keyName(_ key: String?) -> String {
        switch key ?? "" {
        case " ", "Spacebar": "Space"
        case "\u{1B}": "Escape"
        case "\r", "\n", "\u{3}": "Enter"
        case "\t", "\u{19}": "Tab"
        case "\u{8}", "\u{7F}": "Backspace"
        case "\u{F700}": "ArrowUp"
        case "\u{F701}": "ArrowDown"
        case "\u{F702}": "ArrowLeft"
        case "\u{F703}": "ArrowRight"
        case "\u{F728}": "Delete"
        case "\u{F729}": "Home"
        case "\u{F72B}": "End"
        case "\u{F72C}": "PageUp"
        case "\u{F72D}": "PageDown"
        case "\u{F739}": "Clear"
        case let name: name.utf16.count == 1 ? functionKey(name) ?? GoalText.jsLowerCase(name) : name
        }
    }

    /// `F1` to `F35`; `Unidentified`, as the web has it, for any other key
    /// AppKit's private range stands for (Print Screen, Pause).
    private static func functionKey(_ name: String) -> String? {
        guard let value = name.unicodeScalars.first?.value, (0xF700...0xF8FF).contains(value) else { return nil }
        return (0xF704...0xF726).contains(value) ? "F\(value - 0xF703)" : "Unidentified"
    }

    /// Letters, digits, `/` and Space: the keys the Keyboard shortcuts setting
    /// turns off. Escape and the arrows stay on.
    public static func isCharacterKey(_ name: String) -> Bool { name == "Space" || name.utf16.count == 1 }

    // MARK: Whether a press may fire

    /// Where the keyboard's focus is.
    public enum Focus: String, Sendable, Hashable, CaseIterable {
        /// On nothing that takes keys.
        case page
        /// Where typed characters belong: a text field, a text view, a field
        /// that spins or picks its value in place. It keeps every key.
        case text
        /// In a menu, a list of choices or a picker: it owns its typeahead and
        /// its digits.
        case choice
        /// On a button, a link, a toggle or a slider: Space presses it.
        case control
    }

    /// The binding a press fires, or nil when nothing may: with ⌘, ⌃ or ⌥
    /// held, while text is being composed, in a text field, while a sheet is
    /// up (it owns its keys), and for a character key while the setting is
    /// off or the focus keeps it.
    public static func binding(key: String?, modified: Bool = false, composing: Bool = false, focus: Focus = .page,
                               sheetOpen: Bool = false, shortcutsOn: Bool) -> String? {
        let name = keyName(key)
        if name.isEmpty || modified || composing || focus == .text || sheetOpen { return nil }
        if isCharacterKey(name) {
            if !shortcutsOn || focus == .choice { return nil }
            if name == "Space", focus == .control { return nil }
        }
        return name
    }

    // MARK: Layers

    /// Each screen's bindings, by key name. The newest layer wins a key, and a
    /// handler that doesn't take it passes it down.
    public struct Layers<Handler> {
        private var layers: [(id: Int, bindings: [String: Handler])] = []
        private var count = 0

        public init() {}

        /// `registerShortcuts`: a layer on top of the others; its id.
        public mutating func add(_ bindings: [String: Handler]) -> Int {
            count += 1
            layers.append((count, bindings))
            return count
        }

        /// The same layer with other handlers, where it is in the order.
        public mutating func update(_ id: Int, _ bindings: [String: Handler]) {
            guard let i = layers.firstIndex(where: { $0.id == id }) else { return }
            layers[i].bindings = bindings
        }

        /// Drops a layer; one already gone drops nothing.
        public mutating func remove(_ id: Int) {
            layers.removeAll { $0.id == id }
        }

        /// What `name` runs, newest first.
        public func handlers(for name: String) -> [Handler] {
            layers.reversed().compactMap { $0.bindings[name] }
        }

        /// Runs `name`'s handlers newest first until one takes the key (`run`
        /// gives true); whether one did.
        public func press(_ name: String, run: (Handler) -> Bool) -> Bool {
            handlers(for: name).contains(where: run)
        }
    }
}

extension KeyboardRules.Layers: Sendable where Handler: Sendable {}
