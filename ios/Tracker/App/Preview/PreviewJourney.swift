// What the app costs, measured in the app (docs/ios/README.md F7.4):
//
//     -journey <file>
//
// goes through the account `-fixture` names, or the large one of
// `ios/Tools/large-account.mjs` with `-fixtures`, and writes to that file, a
// line a step, how long the main thread was held. It drives the app's own
// router and store and scrolls its own pages, with no test runner reading the
// screen meanwhile.
//
// Every figure is the processor's time, never the clock's: a Mac busy with
// other work makes the clock's any length. "longest" is the longest turn of the
// main run loop: how long a touch could have waited.

#if DEBUG
import TrackerKit
import UIKit

@MainActor final class PreviewJourney {
    private let container: AppContainer
    private let meter = TurnMeter()
    private let file: FileHandle

    static func run(in container: AppContainer, arguments: [String] = ProcessInfo.processInfo.arguments) async {
        guard let flag = arguments.firstIndex(of: "-journey"), arguments.indices.contains(flag + 1) else { return }
        let path = arguments[flag + 1]
        FileManager.default.createFile(atPath: path, contents: nil)
        guard let file = FileHandle(forWritingAtPath: path) else { return }
        await PreviewJourney(container, file).go()
    }

    private init(_ container: AppContainer, _ file: FileHandle) {
        self.container = container
        self.file = file
    }

    private var store: TrackerStore { container.store }
    private var router: AppRouter { container.router }

    private func go() async {
        say("\(store.trackers.count) trackers at start")
        await quiet()
        said("launch, until it is quiet")
        say("\(store.trackers.count) trackers, \(store.entriesByTracker.values.reduce(0) { $0 + $1.count }) entries, \(store.checkinRecords.count) check-ins")

        let numbers = store.trackers.filter { $0.substrate == .number && $0.tracker.inputMethod == .counter && $0.value["archivedAt"] == nil }
        let busiest = store.trackers.filter { $0.value["archivedAt"] == nil }
            .max { (store.entriesByTracker[$0.uri]?.count ?? 0) < (store.entriesByTracker[$1.uri]?.count ?? 0) }
        let form = store.trackers.filter { $0.substrate == .dataset }.max { (store.entriesByTracker[$0.uri]?.count ?? 0) < (store.entriesByTracker[$1.uri]?.count ?? 0) }

        await step("Trackers") { router.open(address: "/trackers") }
        await scroll("Trackers, scrolled")
        for text in ["r", "ru", "run", "ru", ""] { await step("Trackers, search \"\(text)\"") { router.trackersView.query = text } }
        if let one = numbers.first {
            for _ in 0 ..< 3 { await step("Trackers, one entry logged") { _ = store.stepCounter(one) } }
        }
        await step("Trackers, by area") { router.trackersView.grouping = .folder }
        await step("Trackers, by check-in") { router.trackersView.grouping = .checkin }
        await step("The board") { router.open(address: "/trackers/board") }
        await scroll("The board, scrolled")
        if let one = numbers.first { await step("The board, one entry logged") { _ = store.stepCounter(one) } }
        for (name, tracker) in [("The busiest tracker", busiest), ("The busiest form", form)] {
            guard let tracker else { continue }
            say("\(name): \(tracker.tracker.name ?? ""), \(tracker.substrate.map { "\($0)" } ?? ""), \(store.entriesByTracker[tracker.uri]?.count ?? 0) entries")
            await step("\(name)'s page") { router.openTracker(tracker.uri) }
            await scroll("\(name)'s page, scrolled")
            if let path = router.path(of: router.selectedTab).last?.path {
                await step("\(name)'s history") { router.open(address: path + "/history") }
                await scroll("\(name)'s history, scrolled")
                await step("\(name)'s settings") { router.open(address: path + "/edit") }
            }
        }
        await step("Home") { router.open(address: "/") }
        await scroll("Home, scrolled")
        if let one = numbers.first { await step("Home, one entry logged") { _ = store.stepCounter(one) } }
        await step("You") { router.open(address: "/profile") }
        await step("Friends") { router.open(address: "/friends") }
        await step("Trackers again") { router.open(address: "/trackers") }
        await step("A whole load") { await store.refresh() }
        await step("The snapshot, written now") { store.persistNow() }
        say("done")
        try? file.close()
    }

    // MARK: A step

    private func step(_ name: String, _ work: () async -> Void) async {
        meter.start()
        await work()
        await quiet()
        said(name)
    }

    private func scroll(_ name: String) async {
        guard let page = Self.page() else { return say("\(name): nothing scrolls") }
        meter.start()
        let top = page.contentOffset.y, end = max(top, page.contentSize.height - page.bounds.height)
        var y = top
        // A quick flick's distance a frame, down to the end and no more than 240 frames.
        for _ in 0 ..< 240 where y < end {
            y = min(end, y + 60)
            page.setContentOffset(CGPoint(x: 0, y: y), animated: false)
            try? await Task.sleep(for: .milliseconds(16))
        }
        await quiet()
        said("\(name), \(Int(y - top)) of \(Int(max(top, page.contentSize.height - page.bounds.height) - top)) pt")
        page.setContentOffset(CGPoint(x: 0, y: top), animated: false)
        await quiet()
    }

    /// The tallest page on screen.
    private static func page() -> UIScrollView? {
        func all(in view: UIView) -> [UIScrollView] {
            guard !view.isHidden, view.alpha > 0 else { return [] }
            return (view as? UIScrollView).map { [$0] } ?? [] + view.subviews.flatMap(all)
        }
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        return windows.flatMap(all).filter { $0.window != nil && $0.bounds.width > 200 && $0.convert($0.bounds, to: nil).intersects($0.window!.bounds) }
            .max { $0.contentSize.height < $1.contentSize.height }
    }

    /// Until the main thread has had nothing to do for a second.
    private func quiet() async {
        for _ in 0 ..< 400 {
            let before = meter.busy
            try? await Task.sleep(for: .milliseconds(500))
            if meter.busy - before < 0.012 { return }
        }
    }

    // MARK: The file

    private func said(_ name: String) {
        let long = meter.turns.filter { $0 >= 0.1 }.count
        func ms(_ s: Double) -> String { String(format: "%6.0f", s * 1000) }
        say("longest \(ms(meter.turns.max() ?? 0)) ms, main \(ms(meter.busy)) ms, whole app \(ms(TurnMeter.processTime() - meter.processAtStart)) ms, \(long) over 100 ms, \(Self.footprint()) MB  \(name)")
        meter.start()
    }

    private func say(_ line: String) { try? file.write(contentsOf: Data((line + "\n").utf8)) }

    private static func footprint() -> Int {
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : 0
    }
}

/// The main run loop's turns, by the processor time each took.
@MainActor private final class TurnMeter {
    private(set) var turns: [Double] = []
    private(set) var processAtStart = 0.0
    private var woke: Double

    /// Every turn's together.
    var busy: Double { turns.reduce(0, +) }

    init() {
        // The launch began with the process.
        woke = 0
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.afterWaiting.rawValue, true, CFIndex.max) { [weak self] _, activity in
            MainActor.assumeIsolated {
                guard let self else { return }
                if activity == .afterWaiting { self.woke = Self.threadTime() } else { self.turns.append(Self.threadTime() - self.woke) }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    func start() {
        turns = []
        processAtStart = Self.processTime()
    }

    static func threadTime() -> Double { time(CLOCK_THREAD_CPUTIME_ID) }
    static func processTime() -> Double { time(CLOCK_PROCESS_CPUTIME_ID) }

    private static func time(_ clock: clockid_t) -> Double {
        var t = timespec()
        clock_gettime(clock, &t)
        return Double(t.tv_sec) + Double(t.tv_nsec) / 1e9
    }
}
#endif
