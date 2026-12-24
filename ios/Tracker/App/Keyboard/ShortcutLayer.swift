// The hardware keyboard's single-key shortcuts (docs/ios/port/
// 11-screens-home-checkin.md §2.12; `src/app/keyboard.js`; spec §8, D-17). A
// screen adds its keys, the newest screen wins one, and a handler that answers
// `.ignored` passes it down:
//
//     .shortcuts([
//         Shortcut("ArrowLeft", "Back") { back() },
//         Shortcut("n", "Add a note") { note() },
//     ])
//
// They are the app's menu commands, so the system lists them while ⌘ is held
// and in the iPad's menu bar, by their titles. What may fire, and when, is
// TrackerKit's `KeyboardRules`. Esc is each way out's own
// (`.keyboardShortcut(.cancelAction)`).

import SwiftUI
import TrackerKit
import UIKit

/// One key and what it does, by the web's names for keys: a lower-case letter,
/// a digit, `/`, `Space`, `ArrowLeft`.
struct Shortcut {
    var key: String
    /// What the system calls it: "Start check-in".
    var title: String
    var run: () -> KeyPress.Result

    init(_ key: String, _ title: String, run: @escaping () -> KeyPress.Result) {
        self.key = key
        self.title = title
        self.run = run
    }

    init(_ key: String, _ title: String, perform: @escaping () -> Void) {
        self.init(key, title) {
            perform()
            return .handled
        }
    }
}

/// One screen's keys, for as long as it is on screen. Its handlers are always
/// its last drawing's.
@MainActor final class ShortcutSource {
    var shortcuts: [Shortcut] = []
    /// In a flow's cover: what is under one gets no keys.
    var isInFlow = false
    fileprivate var id: Int?
    fileprivate var isShown = false
}

/// The keys on hand now, and the page's search field. The router's.
@MainActor @Observable final class ShortcutCenter {
    /// What the menu says of a layer.
    private struct Listing: Equatable {
        var id: Int
        var isInFlow: Bool
        var names: [Name]
    }

    struct Name: Hashable {
        var key: String
        var title: String
    }

    @ObservationIgnored private var layers = KeyboardRules.Layers<ShortcutSource>()
    /// Oldest layer first.
    private var listings: [Listing] = []
    @ObservationIgnored private var searches: [(id: ObjectIdentifier, isInFlow: Bool, focus: () -> Void)] = []

    /// A flow is over the places.
    @ObservationIgnored var isFlowUp: () -> Bool = { false }
    /// This device's Keyboard shortcuts setting.
    @ObservationIgnored var isOn: () -> Bool = { true }
    /// Where the keyboard is, and whether a sheet or a menu is up.
    @ObservationIgnored var focus: () -> KeyboardRules.Focus = { KeyboardFocus.now }
    @ObservationIgnored var isSheetOpen: (_ inFlow: Bool) -> Bool = { KeyboardFocus.isSheetOpen(inFlow: $0) }

    // MARK: Layers

    /// `registerShortcuts`: the newest layer; one that is there stays where it is.
    func add(_ source: ShortcutSource) {
        guard source.id == nil else { return refresh(source) }
        let id = layers.add(Self.bindings(source))
        source.id = id
        listings.append(Self.listing(source, id))
    }

    /// The layer names other keys, or others by the same ones.
    func refresh(_ source: ShortcutSource) {
        guard let id = source.id, let index = listings.firstIndex(where: { $0.id == id }) else { return }
        layers.update(id, Self.bindings(source))
        let now = Self.listing(source, id)
        if listings[index] != now { listings[index] = now }
    }

    func remove(_ source: ShortcutSource) {
        guard let id = source.id else { return }
        source.id = nil
        layers.remove(id)
        listings.removeAll { $0.id == id }
    }

    private static func bindings(_ source: ShortcutSource) -> [String: ShortcutSource] {
        Dictionary(source.shortcuts.map { ($0.key, source) }, uniquingKeysWith: { first, _ in first })
    }

    private static func listing(_ source: ShortcutSource, _ id: Int) -> Listing {
        Listing(id: id, isInFlow: source.isInFlow, names: source.shortcuts.map { Name(key: $0.key, title: $0.title) })
    }

    // MARK: Pressing

    /// The keys that would do something here, by their newest titles, the front
    /// screen's first.
    var commands: [Name] {
        let isOn = isOn(), isFlowUp = isFlowUp()
        var seen: Set<String> = []
        return listings.reversed().filter { $0.isInFlow == isFlowUp }.flatMap(\.names).filter {
            (isOn || !KeyboardRules.isCharacterKey($0.key)) && seen.insert($0.key).inserted
        }
    }

    /// A press of `key`: whether a screen took it.
    @discardableResult
    func press(_ key: String) -> Bool {
        let isFlowUp = isFlowUp()
        guard let name = KeyboardRules.binding(key: key, focus: focus(), sheetOpen: isSheetOpen(isFlowUp), shortcutsOn: isOn()) else { return false }
        return layers.press(name) { source in
            guard source.isInFlow == isFlowUp, let shortcut = source.shortcuts.first(where: { $0.key == name }) else { return false }
            return shortcut.run() == .handled
        }
    }

    // MARK: Search

    /// `focusSearch`: puts the keyboard in the page's search field, its words
    /// selected; false when the page has none.
    func focusSearch() -> Bool {
        let isFlowUp = isFlowUp()
        guard let search = searches.last(where: { $0.isInFlow == isFlowUp }) else { return false }
        search.focus()
        // Once the field has the keyboard.
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
        }
        return true
    }

    fileprivate func addSearch(_ id: ObjectIdentifier, isInFlow: Bool, focus: @escaping () -> Void) {
        searches.removeAll { $0.id == id }
        searches.append((id, isInFlow, focus))
    }

    fileprivate func removeSearch(_ id: ObjectIdentifier) { searches.removeAll { $0.id == id } }
}

/// `focusSearch()`, for a screen whose `/` does more: the Trackers list opens
/// its search row first.
struct SearchFocus {
    fileprivate let center: ShortcutCenter?

    /// Whether the page has a field to go to.
    @discardableResult
    func callAsFunction() -> Bool { center?.focusSearch() ?? false }
}

extension EnvironmentValues {
    @Entry var shortcutCenter: ShortcutCenter? = nil

    var searchFocus: SearchFocus { SearchFocus(center: shortcutCenter) }
}

extension View {
    /// This screen's keys, while it is on screen and `isEnabled`.
    func shortcuts(_ shortcuts: [Shortcut], isEnabled: Bool = true) -> some View {
        modifier(ShortcutLayer(shortcuts: shortcuts, isOn: isEnabled))
    }

    /// The page's search field, where `/` goes: with `.focused($isSearching)`
    /// on a field, `.searchFocused($isSearching)` on a `.searchable` page.
    func shortcutSearch(_ isFocused: FocusState<Bool>.Binding) -> some View { modifier(ShortcutSearch(isFocused: isFocused)) }
}

extension View {
    /// The left and right arrows among this screen's keys. The system keeps an
    /// arrow pressed alone for moving the focus, so no menu command is sent
    /// one: a view with the focus has to take it. One nobody sees holds the
    /// focus while nothing else does, and again on each new `page`.
    func arrowShortcuts(page: some Equatable) -> some View { modifier(ArrowShortcuts(page: page)) }
}

private struct ArrowShortcuts<Page: Equatable>: ViewModifier {
    let page: Page
    @Environment(\.shortcutCenter) private var center
    @Environment(\.keyboardHintsVisible) private var hasKeyboard
    @FocusState private var isHeld: Bool
    /// Something of the screen's own has the focus: a figure just written.
    @FocusState private var isWithin: Bool

    func body(content: Content) -> some View {
        content
            .focused($isWithin)
            .background {
                Color.clear.frame(width: 1, height: 1).focusable().focusEffectDisabled().focused($isHeld).accessibilityHidden(true)
            }
            // From whatever holds the focus that has no use for them itself.
            .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
                NSLog("ZZF page arrow, held \(isHeld) within \(isWithin)")
                guard press.modifiers.isDisjoint(with: [.command, .option, .control, .shift]) else { return .ignored }
                return center?.press(press.key == .leftArrow ? "ArrowLeft" : "ArrowRight") == true ? .handled : .ignored
            }
            .onAppear { isHeld = true }
            .onChange(of: isHeld) { NSLog("ZZF held \(isHeld)") }
            .onChange(of: isWithin) { NSLog("ZZF within \(isWithin)") }
            .onChange(of: page) { hold() }
            .onChange(of: hasKeyboard) { hold() }
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidEndEditingNotification)) { _ in hold() }
            .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidEndEditingNotification)) { _ in hold() }
    }

    /// Once the next field or control has had its turn to take the focus.
    private func hold() {
        Task {
            try? await Task.sleep(for: .milliseconds(100))
            NSLog("ZZF hold within \(isWithin) taken \(KeyboardFocus.isTaken) held \(isHeld)")
            if !isWithin, !KeyboardFocus.isTaken { isHeld = true }
        }
    }
}

private struct ShortcutLayer: ViewModifier {
    let shortcuts: [Shortcut]
    let isOn: Bool
    @State private var source = ShortcutSource()
    @Environment(\.shortcutCenter) private var center
    @Environment(\.isInFlow) private var isInFlow
    /// A place that isn't showing is disabled (`PadShell`).
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        source.shortcuts = shortcuts
        source.isInFlow = isInFlow
        return content
            .onAppear {
                source.isShown = true
                settle()
            }
            .onDisappear {
                source.isShown = false
                settle()
            }
            .onChange(of: isOn && isEnabled) { settle() }
            .onChange(of: shortcuts.map { [$0.key, $0.title] }) { center?.refresh(source) }
    }

    private func settle() {
        if source.isShown, isOn, isEnabled { center?.add(source) } else { center?.remove(source) }
    }
}

private struct ShortcutSearch: ViewModifier {
    let isFocused: FocusState<Bool>.Binding
    @State private var source = ShortcutSource()
    @Environment(\.shortcutCenter) private var center
    @Environment(\.isInFlow) private var isInFlow
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .onAppear {
                source.isShown = true
                settle()
            }
            .onDisappear {
                source.isShown = false
                settle()
            }
            .onChange(of: isEnabled) { settle() }
    }

    private func settle() {
        let id = ObjectIdentifier(source)
        if source.isShown, isEnabled {
            center?.addSearch(id, isInFlow: isInFlow) { isFocused.wrappedValue = true }
        } else {
            center?.removeSearch(id)
        }
    }
}

// MARK: - The menu

/// The keys as the scene's commands.
struct ShortcutCommands: Commands {
    let center: ShortcutCenter

    var body: some Commands {
        CommandMenu(Text(verbatim: "Shortcuts")) {
            ForEach(center.commands, id: \.key) { command in
                if let key = KeyEquivalent(shortcut: command.key) {
                    Button { center.press(command.key) } label: { Text(verbatim: command.title) }.keyboardShortcut(key, modifiers: [])
                }
            }
        }
    }
}

extension KeyEquivalent {
    /// The key the web calls `name`.
    init?(shortcut name: String) {
        switch name {
        case "Space": self = .space
        case "ArrowLeft": self = .leftArrow
        case "ArrowRight": self = .rightArrow
        case "ArrowUp": self = .upArrow
        case "ArrowDown": self = .downArrow
        case "Enter": self = .return
        case "Escape": self = .escape
        default:
            guard name.count == 1, let character = name.first else { return nil }
            self.init(character)
        }
    }
}

// MARK: - Where the keyboard is

/// What the system says of the keyboard's focus, at the moment of a press.
@MainActor enum KeyboardFocus {
    static var now: KeyboardRules.Focus {
        guard let window else { return .page }
        if let text = FirstResponder.now as? any UITextInput {
            // A text shown to be selected takes no keys.
            if (text as? UITextView)?.isEditable != false { return .text }
        }
        switch UIFocusSystem.focusSystem(for: window)?.focusedItem {
        case is UISegmentedControl, is UIPickerView, is UIDatePicker: return .choice
        case is UIControl: return .control
        case let item as NSObject where !item.accessibilityTraits.isDisjoint(with: [.button, .link, .adjustable]): return .control
        default: return .page
        }
    }

    /// Something has the focus, whatever it does with keys.
    static var isTaken: Bool {
        now != .page || window.flatMap { UIFocusSystem.focusSystem(for: $0)?.focusedItem } != nil
    }

    /// A sheet, an alert or a menu over the page or the flow: it owns its keys.
    static func isSheetOpen(inFlow: Bool) -> Bool { isSheetOpen(over: window?.rootViewController, inFlow: inFlow) }

    static func isSheetOpen(over root: UIViewController?, inFlow: Bool) -> Bool {
        var controller = root, isFlowNext = inFlow
        while let next = controller?.presentedViewController {
            if !next.isBeingDismissed {
                // The flow's own cover is no sheet; the camera's over it is.
                guard isFlowNext, next.isCover else { return true }
                isFlowNext = false
            }
            controller = next
        }
        return false
    }

    private static var window: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.keyWindow
    }
}

extension UIViewController {
    /// It covers the whole screen as a page does. SwiftUI puts a cover over the
    /// full screen, as the system may an alert, which covers nothing.
    var isCover: Bool {
        switch modalPresentationStyle {
        case .fullScreen, .overFullScreen: !(self is UIAlertController)
        default: false
        }
    }
}
