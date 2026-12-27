// KeyboardRules (docs/ios/port/11-screens-home-checkin.md §2.12;
// scripts/check-shell.mjs `keyboard · …`). The document listener and its
// counted installs are the web's; which element takes text is `Focus`, which
// the app reads from its own focus (a check box and a radio are controls).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct KeyboardRulesTests {
    @Test func keyNames() {
        let rows: [(String?, String)] = [
            ("N", "n"), (" ", "Space"), ("Spacebar", "Space"), ("/", "/"), ("Escape", "Escape"), ("3", "3"), (nil, ""), ("", ""),
            ("ArrowLeft", "ArrowLeft"),
            // SwiftUI's `KeyEquivalent` characters for the same keys.
            ("\u{1B}", "Escape"), ("\u{F702}", "ArrowLeft"), ("\u{F703}", "ArrowRight"), ("\u{F700}", "ArrowUp"),
            ("\u{F701}", "ArrowDown"), ("\r", "Enter"), ("\t", "Tab"), ("\u{7F}", "Backspace"), ("\u{8}", "Backspace"),
            ("\u{F728}", "Delete"), ("\u{F729}", "Home"), ("\u{F72B}", "End"), ("\u{F72C}", "PageUp"), ("\u{F72D}", "PageDown"),
            ("\u{F739}", "Clear"), ("\u{F704}", "F1"), ("\u{F70F}", "F12"), ("\u{F726}", "F35"), ("\u{F72E}", "Unidentified"),
        ]
        for (key, want) in rows { #expect(KeyboardRules.keyName(key) == want, "\(key ?? "nil")") }
    }

    @Test func characterKeys() {
        for name in ["n", "1", "/", "Space"] { #expect(KeyboardRules.isCharacterKey(name), "\(name)") }
        for name in ["Escape", "ArrowLeft", "Enter", ""] { #expect(!KeyboardRules.isCharacterKey(name), "\(name)") }
    }

    @Test func whatMayFire() {
        func binding(_ key: String, modified: Bool = false, composing: Bool = false, focus: KeyboardRules.Focus = .page,
                     sheet: Bool = false, on: Bool = true) -> String? {
            KeyboardRules.binding(key: key, modified: modified, composing: composing, focus: focus, sheetOpen: sheet, shortcutsOn: on)
        }
        #expect(binding("n") == "n")
        #expect(binding(" ") == "Space")
        #expect(binding("Escape") == "Escape")
        #expect(KeyboardRules.binding(key: nil, shortcutsOn: true) == nil)
        // In a text field: nothing, Escape included.
        #expect(binding("n", focus: .text) == nil && binding("Escape", focus: .text) == nil)
        // In a menu or a list of choices: its typeahead and its digits.
        #expect(binding("n", focus: .choice) == nil && binding("1", focus: .choice) == nil && binding(" ", focus: .choice) == nil)
        #expect(binding("Escape", focus: .choice) == "Escape")
        // Space leaves a focused button alone; a letter doesn't press it.
        #expect(binding(" ", focus: .control) == nil && binding("n", focus: .control) == "n")
        // The setting off: Escape and the arrows stay.
        #expect(binding(" ", on: false) == nil && binding("n", on: false) == nil && binding("/", on: false) == nil)
        #expect(binding("Escape", on: false) == "Escape" && binding("\u{F702}", on: false) == "ArrowLeft")
        #expect(binding("\u{F729}", on: false) == "Home" && binding("\u{F72D}", focus: .choice) == "PageDown")
        // A sheet owns its keys, Escape too; a modifier or composition fires nothing.
        #expect(binding("n", sheet: true) == nil && binding("Escape", sheet: true) == nil)
        #expect(binding("n", modified: true) == nil && binding("n", composing: true) == nil)
    }

    @Test func theNewestLayerWins() {
        var layers = KeyboardRules.Layers<String>()
        var log: [String] = []
        /// Runs a key; `/`'s handler takes nothing.
        func press(_ name: String) -> Bool {
            layers.press(name) { handler in
                if handler == "pass" { return false }
                log.append(handler)
                return true
            }
        }
        let shell = layers.add(["n": "shell n", "/": "pass"])
        let screen = layers.add(["n": "screen n"])
        #expect(press("n") && log == ["screen n"])
        #expect(!press("/"), "passed on, and nothing below takes it")
        #expect(!press("x"))
        layers.remove(screen)
        #expect(press("n") && log == ["screen n", "shell n"])
        layers.remove(screen)
        layers.update(shell, ["n": "later"])
        #expect(press("n") && log.last == "later")
        layers.update(screen, ["n": "gone"])
        #expect(layers.handlers(for: "n") == ["later"])
        layers.remove(shell)
        #expect(!press("n"))
    }

    @Test func aHandlerThatPassesReachesTheLayerBelow() {
        var layers = KeyboardRules.Layers<String>()
        _ = layers.add(["l": "below"])
        _ = layers.add(["l": "above"])
        #expect(layers.handlers(for: "l") == ["above", "below"])
        var ran: [String] = []
        #expect(layers.press("l") { handler in
            ran.append(handler)
            return handler == "below"
        })
        #expect(ran == ["above", "below"])
    }
}
