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
