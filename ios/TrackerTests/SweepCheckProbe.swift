// Scratch: not to be committed.

import SwiftUI
import Synchronization
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct SweepCheckProbe {
    private static let out = URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/sweep-check/shots")
    private static let london = TimeZone(identifier: "Europe/London")!

    private final class Abroad: StoreClock {
        private let place: Mutex<(JSCalendar, Locale)>
        let instant: Date
        init(_ clock: some StoreClock) {
            place = Mutex((clock.cal, clock.locale))
            instant = clock.now()
        }
        func now() -> Date { instant }
        var cal: JSCalendar { place.withLock { $0.0 } }
        var locale: Locale { place.withLock { $0.1 } }
        func go(to zone: String, locale: String) {
            place.withLock { $0 = (JSCalendar(timeZone: TimeZone(identifier: zone)!), Locale(identifier: locale)) }
        }
    }

    // MARK: How often a view that reads the clock is drawn

    @Observable final class Tick { var n = 0 }
    final class Count { var n = 0 }

    private struct Reader: View {
        let count: Count
        @Environment(\.storeClock) private var clock
        var body: some View {
            count.n += 1
            return Text(verbatim: "\(clock.now())")
        }
    }
    private struct ByStore: View {
        let container: AppContainer, tick: Tick, count: Count
        var body: some View { let _ = tick.n; Reader(count: count).appEnvironment(container) }
    }
    private struct ByClock: View {
        let container: AppContainer, tick: Tick, count: Count
        var body: some View { let _ = tick.n; Reader(count: count).environment(\.storeClock, container.clock) }
    }

    private func show(_ view: some View, size: CGSize? = nil) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        if let size { window.frame = CGRect(origin: .zero, size: size) }
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        return window
    }

    @Test func howOftenTheClockRedraws() async throws {
        let container = AppContainer.preview()
        let tick = Tick(), a = Count(), b = Count()
        let one = try show(ByStore(container: container, tick: tick, count: a)), two = try show(ByClock(container: container, tick: tick, count: b))
        defer { one.isHidden = true; two.isHidden = true }
        try await Task.sleep(for: .milliseconds(500))
        let before = (a.n, b.n)
        for _ in 0..<10 { tick.n += 1; try await Task.sleep(for: .milliseconds(60)) }
        print("PROBE redraws by store \(a.n - before.0), by clock \(b.n - before.1)")
        #expect(a.n - before.0 == b.n - before.1)
    }

    /// The device's own clock, as the app has it.
    @Test func howOftenTheDevicesClockRedraws() async throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default"]))
        let world = try PreviewFixture.world(arguments, timeZone: Self.london)
        let container = AppContainer.preview(world, clock: SystemStoreClock())
        let tick = Tick(), a = Count(), b = Count()
        let one = try show(ByStore(container: container, tick: tick, count: a)), two = try show(ByClock(container: container, tick: tick, count: b))
        defer { one.isHidden = true; two.isHidden = true }
        try await Task.sleep(for: .milliseconds(500))
        let before = (a.n, b.n)
        for _ in 0..<10 { tick.n += 1; try await Task.sleep(for: .milliseconds(60)) }
        print("PROBE system redraws by store \(a.n - before.0), by clock \(b.n - before.1)")
        #expect(a.n - before.0 == b.n - before.1)
    }

    /// Resetting the zone isn't a change of it that is told again.
    @Test func aResetTellsNobody() async throws {
        let told = Mutex(0)
        let watch = NotificationCenter.default.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: nil) { _ in told.withLock { $0 += 1 } }
        defer { NotificationCenter.default.removeObserver(watch) }
        NSTimeZone.resetSystemTimeZone()
        _ = TimeZone.current
        NSTimeZone.resetSystemTimeZone()
        try await Task.sleep(for: .milliseconds(300))
        let n = told.withLock { $0 }
        print("PROBE reset told \(n)")
        #expect(n == 0)
    }

    // MARK: Every page, gone abroad and opened there

    private func app(_ words: [String], abroad: Bool) throws -> (AppContainer, Abroad) {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words + ["-now", "2026-10-18T14:00"]))
        let world = try PreviewFixture.world(arguments, timeZone: Self.london), clock = Abroad(world.clock)
        if abroad { clock.go(to: "Europe/Berlin", locale: "de_DE") }
        return (AppContainer.preview(world, clock: clock), clock)
    }

    private func picture(_ window: UIWindow) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
    }

    private func bytes(_ image: UIImage) -> [UInt8] {
        guard let cg = image.cgImage else { return [] }
        var out = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        CGContext(data: &out, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        return out
    }

    nonisolated static let pages: [(String, [String])] = [
        ("home", ["-fixture", "default", "-route", "/"]),
        ("home-none", ["-fixture", "no-checkins", "-route", "/"]),
        ("trackers", ["-fixture", "default", "-route", "/trackers"]),
        ("board", ["-fixture", "default", "-route", "/trackers/board"]),
        ("run", ["-fixture", "default", "-route", "detail:Run"]),
        ("reading", ["-fixture", "default", "-route", "detail:Reading"]),
        ("strength", ["-fixture", "default", "-route", "detail:Strength"]),
        ("garden", ["-fixture", "journal", "-route", "detail:Garden log"]),
        ("running", ["-fixture", "workouts", "-route", "detail:Running"]),
        ("settings-goal", ["-fixture", "default", "-route", "settings:Run/goal"]),
        ("settings-input", ["-fixture", "default", "-route", "settings:Run/input"]),
        ("checkins", ["-fixture", "default", "-route", "/check-ins"]),
        ("checkin", ["-fixture", "default", "-route", "/check-in/evening"]),
        ("friends", ["-fixture", "default", "-social", "-route", "/friends"]),
        ("groups", ["-fixture", "default", "-social", "-route", "/friends/groups"]),
        ("challenge", ["-fixture", "default", "-social", "-route", "challenge:Easy rides"]),
        ("mira", ["-fixture", "default", "-social", "-route", "person:Mira"]),
        ("notifications", ["-fixture", "default", "-social", "-route", "/notifications"]),
        ("you", ["-fixture", "default", "-route", "/profile"]),
        ("settings", ["-fixture", "default", "-route", "/settings"]),
        ("achievements", ["-fixture", "default", "-route", "/achievements"]),
        ("leaderboard", ["-fixture", "default", "-social", "-route", "/leaderboard"]),
        ("invites", ["-fixture", "default", "-social", "-referrals", "3", "-route", "/settings/invites"]),
        ("new-challenge", ["-fixture", "default", "-route", "/friends/groups/new"]),
    ]

    @Test(arguments: Self.pages.indices) func aPageGoneAbroad(_ at: Int) async throws {
        let (name, words) = Self.pages[at]
        let (left, clock) = try app(words, abroad: false), (fresh, _) = try app(words, abroad: true)
        await left.start()
        await fresh.start()
        let size = CGSize(width: 402, height: 1900)
        let one = try show(AppRootView(container: left), size: size), two = try show(AppRootView(container: fresh), size: size)
        defer { one.isHidden = true; two.isHidden = true }
        for _ in 0..<500 where left.store.loadedAt == nil || fresh.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(1500))
        let home = picture(one)
        clock.go(to: "Europe/Berlin", locale: "de_DE")
        NotificationCenter.default.post(name: .NSSystemTimeZoneDidChange, object: nil)
        // Until they are alike, or no longer will be.
        var a = bytes(picture(one)), b = bytes(picture(two))
        for _ in 0..<12 where a != b {
            try await Task.sleep(for: .milliseconds(250))
            a = bytes(picture(one))
            b = bytes(picture(two))
        }
        let differing = zip(a, b).enumerated().lazy.filter { abs(Int($0.element.0) - Int($0.element.1)) > 24 }.map { $0.offset / 4 }
        let rows = Set(differing.map { $0 / 402 }).sorted()
        let changed = bytes(home) != b
        print("PROBE page \(name): \(rows.isEmpty ? "same" : "DIFFERS rows \(rows.first!)…\(rows.last!) (\(rows.count))"); abroad differs from home: \(changed)")
        try FileManager.default.createDirectory(at: Self.out, withIntermediateDirectories: true)
        try picture(one).pngData()?.write(to: Self.out.appending(path: "\(name)-went.png"))
        try picture(two).pngData()?.write(to: Self.out.appending(path: "\(name)-fresh.png"))
        #expect(rows.isEmpty, "\(name)")
    }
}
