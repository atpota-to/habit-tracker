import Foundation
import Testing
import TrackerKit

/// check-shell's `keyboard` groups and 11 §2.12's rules, then every row of
/// `js-shell-words.json`'s `keys`, `presses` and `layers`.
///
/// check-shell also tests `isTextTarget` over DOM elements (an input's
/// type, a role). There is no DOM here: the app says whether focus is in a
/// text field, as `PressContext.inTextField`.
@Suite struct KeyboardRulesTests {
    private typealias Press = KeyboardRules.PressContext

    private static func reaches(_ key: String, _ press: Press = Press(), on: Bool = true) -> Bool {
        KeyboardRules.reachesShortcuts(KeyboardRules.keyName(key), press: press, shortcutsOn: on)
    }

    // MARK: check-shell

    @Test func keyNames() {
        // Letters are lower case.
        #expect(KeyboardRules.keyName("N") == "n")
        #expect(KeyboardRules.keyName(" ") == "Space")
        #expect(KeyboardRules.keyName("Spacebar") == "Space")
        #expect(KeyboardRules.keyName("/") == "/")
        #expect(KeyboardRules.keyName("Escape") == "Escape")
        #expect(KeyboardRules.keyName("3") == "3")
        // No key.
        #expect(KeyboardRules.keyName(nil) == "")
        #expect(KeyboardRules.keyName("") == "")
        #expect(KeyboardRules.space == "Space")
        #expect(KeyboardRules.escape == "Escape")
        #expect(KeyboardRules.arrowLeft == "ArrowLeft")
    }

    @Test func characterKeys() {
        for name in ["n", "l", "1", "9", "/", "Space", "\u{E9}"] {
            #expect(KeyboardRules.isCharacterKey(name), "\(name)")
        }
        // Escape and the arrows are not character keys; nor is a name of two units.
        for name in ["Escape", "ArrowLeft", "Enter", "\u{1F600}", "i\u{307}", ""] {
            #expect(!KeyboardRules.isCharacterKey(name), "\(name)")
        }
    }

    @Test func gate() {
        // On the page, a key reaches the layers.
        #expect(Self.reaches("n"))
        #expect(Self.reaches("N"))
        #expect(Self.reaches(" "))
        // Never in a text field.
        #expect(!Self.reaches("n", Press(inTextField: true)))
        // Never inside a menu (its typeahead).
        #expect(!Self.reaches("n", Press(inTypeaheadOwner: true)))
        // Space leaves a focused button alone; a letter does not mind one.
        #expect(!Self.reaches(" ", Press(onSpaceTarget: true)))
        #expect(Self.reaches("n", Press(onSpaceTarget: true)))
        // Character keys are off with the setting.
        #expect(!Self.reaches(" ", on: false))
        #expect(!Self.reaches("n", on: false))
        // Escape is not a character key and still works, in a menu and on a button too.
        #expect(Self.reaches("Escape", on: false))
        #expect(Self.reaches("Escape", Press(inTypeaheadOwner: true, onSpaceTarget: true), on: false))
        #expect(Self.reaches("ArrowLeft", on: false))
        // Nothing while a sheet is open.
        #expect(!Self.reaches("n", Press(modalOpen: true)))
        #expect(!Self.reaches("Escape", Press(modalOpen: true)))
        // Never with Control, Command or Option held, while composing, or once taken.
        #expect(!Self.reaches("n", Press(modifier: true)))
        #expect(!Self.reaches("Escape", Press(modifier: true)))
        #expect(!Self.reaches("n", Press(composing: true)))
        #expect(!Self.reaches("n", Press(handled: true)))
        // No key reaches nothing.
        #expect(!KeyboardRules.reachesShortcuts("", press: Press(), shortcutsOn: true))
    }

    /// 11 §2.12, the native half: iOS hands Escape over as U+001B and an
    /// arrow as U+F700 to U+F703 (a `KeyEquivalent`'s character), or as a
    /// `UIKeyInput…` string. Read as the web's `KeyboardEvent.key` they
    /// would be character keys, off with the setting and bound to
    /// nothing; `keyName(native:)` gives them the names the layers bind.
    @Test func nativeKeys() {
        let named: [(String, String)] = [
            ("\u{1B}", "Escape"), ("\u{F700}", "ArrowUp"), ("\u{F701}", "ArrowDown"), ("\u{F702}", "ArrowLeft"), ("\u{F703}", "ArrowRight"),
            ("\r", "Enter"), ("\n", "Enter"), ("\r\n", "Enter"), ("\u{3}", "Enter"), ("\t", "Tab"), ("\u{19}", "Tab"),
            ("\u{8}", "Backspace"), ("\u{7F}", "Backspace"), ("\u{F728}", "Delete"),
            ("\u{F729}", "Home"), ("\u{F72B}", "End"), ("\u{F72C}", "PageUp"), ("\u{F72D}", "PageDown"), ("\u{F739}", "Clear"),
            // A function key and a control with no name here.
            ("\u{F704}", "Unidentified"), ("\u{F8FF}", "Unidentified"), ("\u{0}", "Unidentified"), ("\u{1F}", "Unidentified"), ("\u{85}", "Unidentified"),
            // UIKit's spelling of the keys with no character.
            ("UIKeyInputEscape", "Escape"), ("UIKeyInputUpArrow", "ArrowUp"), ("UIKeyInputDownArrow", "ArrowDown"), ("UIKeyInputLeftArrow", "ArrowLeft"),
            ("UIKeyInputRightArrow", "ArrowRight"), ("UIKeyInputPageUp", "PageUp"), ("UIKeyInputPageDown", "PageDown"), ("UIKeyInputHome", "Home"),
            ("UIKeyInputEnd", "End"), ("UIKeyInputF1", "F1"), ("UIKeyInputDelete", "Backspace"), ("UIKeyInput", "Unidentified"), ("UIKeyInputx", "Unidentified"),
            // The prefix is told as it is written: in another case it is a name like any other.
            ("uikeyinputescape", "uikeyinputescape"), ("UIKEYINPUTESCAPE", "UIKEYINPUTESCAPE"),
            // A key with a character of its own is what keyName makes of it.
            ("n", "n"), ("N", "n"), ("1", "1"), ("/", "/"), (" ", "Space"), ("\u{E9}", "\u{E9}"), ("\u{C9}", "\u{E9}"), ("\u{A0}", "\u{A0}"),
            ("\u{1F600}", "\u{1F600}"), ("e\u{301}", "e\u{301}"), ("\u{F6FF}", "\u{F6FF}"), ("\u{E000}", "\u{E000}"), ("\u{20}\u{1B}", "\u{20}\u{1B}"),
            // More than one character is no key of these: it is left as it is.
            ("\u{1B}x", "\u{1B}x"), ("\u{F702}\u{F702}", "\u{F702}\u{F702}"), ("\r\nx", "\r\nx"), ("\n\r", "\n\r"), ("\t\t", "\t\t"),
            // The web's own names pass through.
            ("Escape", "Escape"), ("ArrowLeft", "ArrowLeft"), ("Spacebar", "Space"), ("Enter", "Enter"),
        ]
        for (key, want) in named {
            #expect(KeyboardRules.keyName(native: key).utf8.elementsEqual(want.utf8), "\(JSShellFixture.show(key)) → \(want)")
        }
        #expect(KeyboardRules.keyName(native: nil) == "")
        #expect(KeyboardRules.keyName(native: "") == "")
        #expect(KeyboardRules.keyName(character: "\u{1B}") == KeyboardRules.escape)
        #expect(KeyboardRules.keyName(character: "\u{F702}") == KeyboardRules.arrowLeft)
        #expect(KeyboardRules.keyName(character: " ") == KeyboardRules.space)
        #expect(KeyboardRules.keyName(character: "L") == "l")
        #expect(KeyboardRules.keyName(character: "\r\n") == "Enter")

        // Escape and the left arrow stay on with the setting off, and are the names the check-in binds.
        for key in ["\u{1B}", "\u{F702}", "UIKeyInputEscape", "UIKeyInputLeftArrow"] {
            let name = KeyboardRules.keyName(native: key)
            #expect(!KeyboardRules.isCharacterKey(name), "\(JSShellFixture.show(key))")
            #expect(KeyboardRules.reachesShortcuts(name, press: Press(), shortcutsOn: false), "\(JSShellFixture.show(key))")
            #expect(KeyboardRules.reachesShortcuts(name, press: Press(inTypeaheadOwner: true, onSpaceTarget: true), shortcutsOn: false), "\(JSShellFixture.show(key))")
            #expect(name == KeyboardRules.escape || name == KeyboardRules.arrowLeft)
        }
        // The exact port is not the way in for them: it reads one character as a character key.
        #expect(KeyboardRules.isCharacterKey(KeyboardRules.keyName("\u{1B}")))
        #expect(!KeyboardRules.reachesShortcuts(KeyboardRules.keyName("\u{F702}"), press: Press(), shortcutsOn: false))
        // A letter is still a character key, off with the setting.
        #expect(!KeyboardRules.reachesShortcuts(KeyboardRules.keyName(native: "n"), press: Press(), shortcutsOn: false))
        #expect(!KeyboardRules.reachesShortcuts(KeyboardRules.keyName(native: " "), press: Press(), shortcutsOn: false))
    }

    /// Every character of the Basic Multilingual Plane as a native key: a
    /// control or a function-key code is never a character key, and any
    /// other character is named as `keyName(_:)` names it.
    @Test func noNativeControlIsACharacterKey() {
        var controls = 0
        for value in UInt32(0)...0xFFFF {
            guard let scalar = Unicode.Scalar(value) else { continue }
            let key = String(Character(scalar))
            let name = KeyboardRules.keyName(native: key)
            let keyless = value < 0x20 || (0x7F...0x9F).contains(value) || (0xF700...0xF8FF).contains(value)
            if keyless {
                controls += 1
                #expect(!KeyboardRules.isCharacterKey(name) && !name.isEmpty, "U+\(String(value, radix: 16, uppercase: true)) is \(name)")
            } else if !name.utf8.elementsEqual(KeyboardRules.keyName(key).utf8) {
                Issue.record("U+\(String(value, radix: 16, uppercase: true)) is \(name), and \(KeyboardRules.keyName(key)) as the web names it")
            }
        }
        #expect(controls == 32 + 33 + 512)
    }

    @Test func layers() {
        var log: [String] = []
        // The shell binds N and "/" (which it passes on); a screen binds N.
        let shell: [String: () -> Bool] = ["n": { log.append("shell n"); return true }, "/": { false }]
        let screen: [String: () -> Bool] = ["n": { log.append("screen n"); return true }]
        func press(_ name: String, _ layers: [[String: () -> Bool]]) -> Bool {
            KeyboardRules.deliver(to: layers) { $0[name]?() }
        }
        // The newest layer wins.
        #expect(press("n", [shell, screen]))
        #expect(log == ["screen n"])
        // A handler that answers false passes the key on (nothing below takes it).
        #expect(!press("/", [shell, screen]))
        // After the screen leaves, the shell has N.
        #expect(press("n", [shell]))
        #expect(log == ["screen n", "shell n"])
        #expect(!press("x", [shell, screen]))
        #expect(!press("n", []))
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var keys: [Key]
        var presses: [Pressed]
        var layers: [Stack]

        struct Key: Decodable { var key: String?; var name: String; var reaches: Bool; var reachesOff: Bool }
        struct Pressed: Decodable { var key: String; var set: [String]; var fired: Bool }
        struct Stack: Decodable { var stack: [String]; var asked: [Int]; var taken: Bool }
    }

    private static func fixture() throws -> Fixture {
        try JSShellFixture.load("js-shell-words")
    }

    @Test func keyNamesMatchJS() throws {
        var rows = Mismatches()
        for row in try Self.fixture().keys {
            let name = KeyboardRules.keyName(row.key)
            rows.checkText(name, row.name, "keyName(\(JSShellFixture.show(row.key)))")
            rows.check(KeyboardRules.reachesShortcuts(name, press: Press(), shortcutsOn: true), row.reaches, "a plain press of \(JSShellFixture.show(row.key))")
            rows.check(KeyboardRules.reachesShortcuts(name, press: Press(), shortcutsOn: false), row.reachesOff, "a press of \(JSShellFixture.show(row.key)) with the setting off")
            // With the setting off a key that has a name reaches the layers only when it is not a character key.
            if !name.isEmpty {
                rows.check(KeyboardRules.isCharacterKey(name), !row.reachesOff, "isCharacterKey(\(JSShellFixture.show(name)))")
            }
            // A key the web names is named the same when it comes in as a native key.
            rows.checkText(KeyboardRules.keyName(native: row.key), row.name, "keyName(native: \(JSShellFixture.show(row.key)))")
        }
        rows.report("KeyboardRules.keyName")
    }

    @Test func gateMatchesJS() throws {
        var rows = Mismatches()
        var fired = 0
        let known: Set<String> = ["handled", "composing", "ctrl", "meta", "alt", "text", "modal", "on", "typeahead", "spaceTarget"]
        for row in try Self.fixture().presses {
            let set = Set(row.set)
            #expect(set.isSubset(of: known), "the fixture names something this suite does not know: \(set.subtracting(known))")
            let press = Press(handled: set.contains("handled"), composing: set.contains("composing"),
                              modifier: set.contains("ctrl") || set.contains("meta") || set.contains("alt"),
                              inTextField: set.contains("text"), modalOpen: set.contains("modal"),
                              inTypeaheadOwner: set.contains("typeahead"), onSpaceTarget: set.contains("spaceTarget"))
            if row.fired { fired += 1 }
            rows.check(KeyboardRules.reachesShortcuts(KeyboardRules.keyName(row.key), press: press, shortcutsOn: set.contains("on")), row.fired,
                       "a press of \(JSShellFixture.show(row.key)) with \(row.set.joined(separator: ", "))")
        }
        rows.report("KeyboardRules.reachesShortcuts")
        #expect(fired >= 20, "the presses that reach the layers")
        #expect(rows.checked >= 400)
    }

    @Test func layersMatchJS() throws {
        var rows = Mismatches()
        for row in try Self.fixture().layers {
            var asked: [Int] = []
            let taken = KeyboardRules.deliver(to: Array(row.stack.enumerated())) { layer -> Bool? in
                switch layer.element {
                case "unbound": return nil
                case "passes":
                    asked.append(layer.offset)
                    return false
                default:
                    asked.append(layer.offset)
                    return true
                }
            }
            rows.check(taken, row.taken, "\(row.stack): taken")
            rows.check(asked, row.asked, "\(row.stack): the layers asked")
        }
        rows.report("KeyboardRules.deliver")
        #expect(rows.checked >= 100)
    }
}
