// How tall what is in a phone's sheet stands while the keyboard comes and goes
// (docs/ios/port/10-design-system.md §9.7).

import SwiftUI
import UIKit

/// The system lays a sheet out twice for a keyboard, in one moment: first inside
/// its own animation, with the keyboard's room taken or given back and the sheet
/// as tall as it was; then for good, with no animation. What the first pass
/// moves goes on moving, so where the two differ the title drops, and the
/// buttons cross it. This gives the first pass what the second will come to.
struct SheetRoom {
    /// What all of it comes to, 0 before it has been measured.
    var natural: CGFloat
    /// What the sheet has for it, over the keyboard.
    var room: CGFloat
    /// What is kept off the sheet's foot: a keyboard, or the home indicator.
    var inset: CGFloat
    /// The tallest a sheet can be.
    var tallest: CGFloat
    /// What a sheet over a keyboard is given beyond what is in it: the home
    /// indicator's room, which the keyboard covers.
    var spare: CGFloat
    /// Whether the keyboard was up when the sheet last stood still, and nil
    /// while it moves.
    var rested: Bool?
    /// Whether it stands at its full height, whatever is in it. The two passes
    /// agree then.
    var fills = false

    var height: CGFloat {
        let isTyping = Self.isKeyboard(inset)
        guard natural > 0, !fills, rested != isTyping else { return room }
        guard isTyping else { return min(natural, room) }
        return min(natural + spare, room < natural ? max(room, tallest - inset) : room)
    }

    /// Only a keyboard takes this much of a sheet's foot. Its notifications come
    /// after the room has gone.
    static func isKeyboard(_ inset: CGFloat) -> Bool { inset > 100 }
}

extension View {
    /// On all that is in a sheet: `SheetRoom`'s height, from the sheet's top.
    func standsStill(natural: CGFloat, rested: Bool?) -> some View { modifier(StandsStill(natural: natural, rested: rested)) }
}

extension EnvironmentValues {
    /// Whether the sheet is as tall as the screen allows, whatever is in it.
    @Entry var sheetFillsScreen = false
}

private struct StandsStill: ViewModifier {
    let natural: CGFloat
    let rested: Bool?
    /// Whether it had been pulled to its full height when it last stood still
    /// with no keyboard: it goes back to it.
    @State private var isPulled = false
    @Environment(\.layoutMode) private var layout
    @Environment(\.sheetFillsScreen) private var fillsScreen

    func body(content: Content) -> some View {
        // By the device, which never changes: a view that moved from one branch
        // to the other would lose what was typed in it.
        if DeviceTraits.isPhone {
            GeometryReader { proxy in
                content
                    .frame(height: height(proxy), alignment: .top)
                    .onChange(of: isTaller(proxy), initial: true) { if let isTaller = $1 { isPulled = isTaller } }
            }
            // A wide window's dialog asks for its own, which a reader has not.
            .frame(idealHeight: natural > 0 ? natural : nil)
        } else {
            content
        }
    }

    /// Nil while it moves or the keyboard is up.
    private func isTaller(_ proxy: GeometryProxy) -> Bool? {
        guard rested == false, !SheetRoom.isKeyboard(proxy.safeAreaInsets.bottom) else { return nil }
        return proxy.size.height > natural + 1
    }

    private func height(_ proxy: GeometryProxy) -> CGFloat {
        guard let window = UIWindow.inFront else { return proxy.size.height }
        return SheetRoom(
            natural: natural, room: proxy.size.height, inset: proxy.safeAreaInsets.bottom,
            tallest: window.bounds.height - window.safeAreaInsets.top, spare: window.safeAreaInsets.bottom,
            rested: rested, fills: fillsScreen || isPulled || layout == .desktop
        ).height
    }
}
