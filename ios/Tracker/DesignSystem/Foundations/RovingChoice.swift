// A hardware keyboard's arrows in a group that chooses one (docs/ios/port/
// 10-design-system.md §9.1; the web's `Segmented.jsx#useRovingRadio`). For the
// groups drawn here (quick picks, a radio Segmented, Swatches); a system
// control has its own.

import SwiftUI

/// Where a key moves the choice.
nonisolated enum RovingChoice {
    static let keys: Set<KeyEquivalent> = [.leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end]

    /// The item a key leads to: arrows go round past the ends, Home and End go
    /// to them, and all of them pass over what is disabled. `nil` for another
    /// key, or when nothing else can be chosen.
    /// - Parameter current: The chosen item, `nil` when there is none: an arrow
    ///   then starts from the first that can be chosen.
    static func target(_ key: KeyEquivalent, from current: Int?, count: Int, isDisabled: (Int) -> Bool) -> Int? {
        guard count > 0, let first = (0..<count).first(where: { !isDisabled($0) }) else { return nil }
        let start = current.flatMap { (0..<count).contains($0) && !isDisabled($0) ? $0 : nil } ?? first
        func move(from: Int, by step: Int) -> Int? {
            (1...count).lazy
                .map { ((from + step * $0) % count + count) % count }
                .first { !isDisabled($0) }
        }
        let next: Int? = switch key {
        case .rightArrow, .downArrow: move(from: start, by: 1)
        case .leftArrow, .upArrow: move(from: start, by: -1)
        case .home: first
        case .end: move(from: count, by: -1)
        default: nil
        }
        return next == current ? nil : next
    }
}

extension View {
    /// Makes a group one stop for keyboard focus, whose arrows choose.
    func rovingChoice(
        count: Int, selected: Int?, isDisabled: @escaping (Int) -> Bool = { _ in false },
        choose: @escaping (Int) -> Void
    ) -> some View {
        focusable()
            .onKeyPress(keys: RovingChoice.keys) { press in
                // Arrow keys carry `.numericPad` of their own.
                guard press.modifiers.isDisjoint(with: [.command, .control, .option, .shift]) else { return .ignored }
                if let next = RovingChoice.target(press.key, from: selected, count: count, isDisabled: isDisabled) {
                    choose(next)
                }
                return .handled
            }
    }
}
