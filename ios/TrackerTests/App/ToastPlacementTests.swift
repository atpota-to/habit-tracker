// Where toasts sit and the room they ask for (docs/ios/port/
// 10-design-system.md §9.7 "Placement"; `Toast.module.css`, `Toaster.jsx`).

import SwiftUI
import Testing

@testable import Tracker

struct ToastPlacementTests {
    typealias Page = ToastPlacement.Page
    typealias Item = ToastPlacement.Item

    /// An iPhone 17's window, its tab bar under the page.
    private let phone = Page(size: CGSize(width: 402, height: 874), safeTop: 62, safeBottom: 34, bottomInset: 83)
    /// An iPad Air's, on its side.
    private let pad = Page(size: CGSize(width: 1180, height: 820), safeTop: 24, safeBottom: 20, layout: .desktop, bottomInset: 20)

    private func with(_ page: Page, _ change: (inout Page) -> Void) -> Page {
        var page = page
        change(&page)
        return page
    }

    @Test func aPhonesFoot() {
        let above = ToastPlacement(phone)
        #expect(above.edge == .bottom && above.inset == 95 && above.width == 370 && above.side == 16 && above.alignment == .center)
        // The clock over the tab bar, the page's own foot, the keyboard: whichever is highest.
        #expect(ToastPlacement(with(phone) { $0.bottomInset = 139 }).inset == 151)
        #expect(ToastPlacement(with(phone) { $0.footTop = 760 }).inset == 126)
        #expect(ToastPlacement(with(phone) { $0.bottomInset = 0 }).inset == 46)
        #expect(ToastPlacement(with(phone) { $0.safeBottom = 336 }).inset == 348)
        // Never wider than a dialog.
        #expect(ToastPlacement(with(phone) { $0.size.width = 700 }).width == 520)
    }

    @Test func overASheetAndOnACheckin() {
        let sheet = ToastPlacement(with(phone) { $0.isSheetOpen = true })
        #expect(sheet.edge == .top && sheet.inset == 70 && !sheet.staysFirst)
        // Under the bar's way out: safe area, 10, its 44, then 8.
        let checkin = ToastPlacement(with(phone) { $0.checkinBar = 116 })
        #expect(checkin.edge == .top && checkin.inset == 124 && checkin.staysFirst)
        // A sheet over the check-in decides.
        let both = ToastPlacement(with(phone) { ($0.checkinBar, $0.isSheetOpen) = (116, true) })
        #expect(both.edge == .top && both.inset == 70 && !both.staysFirst)
    }

    /// An iPad's small window has its own buttons in the corner, over everything.
    @Test func underAWindowsButtons() {
        let small = with(phone) { ($0.size, $0.safeTop, $0.safeBottom) = (CGSize(width: 375, height: 750), 10, 10) }
        let buttons = with(small) { ($0.isSheetOpen, $0.controls) = (true, CGSize(width: 78, height: 34)) }
        #expect(ToastPlacement(buttons).edge == .top && ToastPlacement(buttons).inset == 52)
        // Beside them where there is room, and nothing of theirs at the foot.
        #expect(ToastPlacement(with(buttons) { $0.size.width = 700 }).inset == 18)
        #expect(ToastPlacement(with(buttons) { $0.isSheetOpen = false }) == ToastPlacement(small))
        let large = with(buttons) { ($0.layout, $0.isLargeText, $0.size.width) = (.desktop, true, 460) }
        #expect(ToastPlacement(large).inset == 56)
        #expect(ToastPlacement(with(large) { $0.size.width = 700 }).inset == 22)
    }

    @Test func anIPadsCorner() {
        let bare = ToastPlacement(pad)
        #expect(bare.edge == .bottom && bare.inset == 24 && bare.side == 24 && bare.width == 420 && bare.alignment == .trailing)
        // The band right of the main column, less 24 and 16, never under 280.
        #expect(ToastPlacement(with(pad) { $0.columnMaxX = 800 }).width == 340)
        #expect(ToastPlacement(with(pad) { $0.columnMaxX = 700 }).width == 420)
        #expect(ToastPlacement(with(pad) { $0.columnMaxX = 1100 }).width == 280)
        // Beside a dialog of 520.
        #expect(ToastPlacement(with(pad) { $0.isSheetOpen = true }).width == 290)
        #expect(ToastPlacement(with(pad) { ($0.size.width, $0.isSheetOpen) = (1376, true) }).width == 388)
        // Beside the check-in's column of 640, at the top.
        let checkin = ToastPlacement(with(pad) { ($0.checkinBar, $0.columnMaxX) = (68, 900) })
        #expect(checkin.edge == .top && checkin.inset == 36 && checkin.width == 280 && !checkin.staysFirst)
        #expect(ToastPlacement(with(pad) { ($0.size.width, $0.checkinBar) = (1376, 68) }).width == 328)
        // Over the keyboard, and never wider than a narrow window.
        #expect(ToastPlacement(with(pad) { ($0.keyboard, $0.safeBottom) = (400, 400) }).inset == 424)
        #expect(ToastPlacement(with(pad) { $0.size.width = 300 }).width == 252)
    }

    /// What the system says of the keyboard, in the window's points.
    @Test func whatAKeyboardCovers() {
        let pad = CGRect(x: 0, y: 0, width: 820, height: 1180), phone = CGRect(x: 0, y: 0, width: 402, height: 874)
        #expect(ToastKeyboard.height(of: CGRect(x: 0, y: 832, width: 820, height: 348), in: pad) == 348)
        #expect(ToastKeyboard.height(of: CGRect(x: 0, y: 583, width: 402, height: 291), in: phone) == 291)
        // Away: under the window, or nowhere.
        #expect(ToastKeyboard.height(of: CGRect(x: 0, y: 1180, width: 820, height: 348), in: pad) == 0)
        #expect(ToastKeyboard.height(of: .zero, in: pad) == 0)
        // One that floats, a number pad in a popover.
        #expect(ToastKeyboard.height(of: CGRect(x: 300, y: 700, width: 320, height: 260), in: pad) == 0)
        #expect(ToastKeyboard.height(of: CGRect(x: 100, y: 920, width: 320, height: 260), in: pad) == 0)
        // The app beside another, or in a window that ends over the keys' top.
        #expect(ToastKeyboard.height(of: CGRect(x: -410, y: 832, width: 820, height: 348), in: CGRect(x: 0, y: 0, width: 410, height: 1180)) == 348)
        #expect(ToastKeyboard.height(of: CGRect(x: -40, y: 780, width: 820, height: 348), in: CGRect(x: 0, y: 0, width: 500, height: 700)) == 0)
    }

    /// At the accessibility sizes 280 points break a word: it is as wide as one
    /// gets, wherever it is, and one that stays then lies over the column.
    @Test func anIPadsLargeText() {
        let large = with(pad) { $0.isLargeText = true }
        #expect(ToastPlacement(with(large) { $0.columnMaxX = 1100 }).width == 420)
        // Over a dialog, not beside it: at the top, off its foot's buttons.
        let sheet = with(large) { ($0.isSheetOpen, $0.checkinBar) = (true, 68) }
        #expect(ToastPlacement(sheet).width == 420 && ToastPlacement(sheet).edge == .top && ToastPlacement(sheet).inset == 36)
        #expect(ToastPlacement(with(large) { $0.isSheetOpen = true }).edge == .top)
        #expect(ToastPlacement(with(large) { $0.checkinBar = 68 }).width == 420)
        #expect(ToastPlacement(with(large) { $0.size.width = 300 }).width == 252)
        let stays = Item(height: 60, stays: true)
        func room(_ page: Page) -> CGFloat { ToastPlacement(page).room(for: [stays], on: page, was: 0) }
        #expect(room(with(large) { $0.columnMaxX = 860 }) == 80)
        #expect(room(with(large) { $0.columnMaxX = 720 }) == 0)
        // The page under a sheet keeps the room it had.
        let under = with(large) { ($0.isSheetOpen, $0.columnMaxX) = (true, 860) }
        #expect(ToastPlacement(under).room(for: [stays], on: under, was: 80) == 80)
        // A phone's are as wide as its page already.
        #expect(ToastPlacement(with(phone) { $0.isLargeText = true }) == ToastPlacement(phone))
    }

    /// One that stays: the page's end moves up over the toast's top and 16
    /// more, past what it already keeps clear.
    @Test func roomForOneThatStays() {
        let stays = Item(height: 60, stays: true), brief = Item(height: 52, stays: false)
        func room(_ items: [Item], _ page: Page, was: CGFloat = 0) -> CGFloat { ToastPlacement(page).room(for: items, on: page, was: was) }
        #expect(room([], phone) == 0 && room([brief], phone, was: 88) == 0)
        // 12 up from the bar, 60 high, 16 clear.
        #expect(room([stays], phone) == 88)
        // Brief ones come and go under it; one over it asks for nothing.
        #expect(room([stays, brief], phone) == 148 && room([brief, stays], phone) == 88)
        // Over a page's own foot it is the same: the foot's content takes it.
        #expect(room([stays], with(phone) { $0.footTop = 760 }) == 88)
        // A sheet has it at the top: the page keeps its room.
        #expect(room([stays], with(phone) { $0.isSheetOpen = true }, was: 88) == 88)
        #expect(room([stays], with(phone) { $0.checkinBar = 116 }, was: 88) == 0)
        // On iPad from the window's foot, and only over the column.
        #expect(room([stays], pad) == 80)
        #expect(room([stays], with(pad) { $0.columnMaxX = 1100 }) == 80)
        #expect(room([stays], with(pad) { $0.columnMaxX = 860 }) == 0)
        #expect(room([stays], with(pad) { $0.columnMaxX = 861 }) == 80)
    }

    /// On a phone's check-in what is under the bar moves down instead.
    @Test func holdOnACheckin() {
        let page = with(phone) { $0.checkinBar = 116 }
        let stays = Item(height: 60, stays: true), brief = Item(height: 52, stays: false)
        func hold(_ items: [Item], _ page: Page, was: CGFloat = 0) -> CGFloat { ToastPlacement(page).hold(for: items, on: page, was: was) }
        #expect(hold([stays], page) == 76 && hold([stays, stays], page) == 144)
        #expect(hold([stays, brief], page) == 76 && hold([brief], page, was: 76) == 0)
        #expect(hold([stays], phone) == 0)
        #expect(hold([stays], with(pad) { $0.checkinBar = 68 }) == 0)
        #expect(hold([stays], with(page) { $0.isSheetOpen = true }, was: 76) == 76)
        // The ones that stay are drawn first there, and in turn elsewhere.
        let came = [brief, stays, brief]
        #expect(ToastPlacement(page).ordered(came, stays: \.stays) == [stays, brief, brief])
        #expect(ToastPlacement(phone).ordered(came, stays: \.stays) == came)
    }
}
