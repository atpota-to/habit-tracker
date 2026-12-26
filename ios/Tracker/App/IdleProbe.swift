// SCRATCH, never landed: what UIKit's animations are doing, for never-idle.
#if DEBUG
import ObjectiveC
import SwiftUI
import UIKit

nonisolated final class IdleProbe: @unchecked Sendable {
    static let shared = IdleProbe()

    struct One {
        var id: Int32; var key: String; var path: String; var kind: String; var duration: Double; var repeats: Float; var begin: Double
        var layer: String; weak var held: CALayer?; var owner: String; var window: String; var stack: [NSNumber]
        var added: Double; var started: Double?; var anim: String; var state: String; var starts = 0; var stops = 0; var last = 0.0; var again = ""; var first: [NSNumber] = []
    }
    private let lock = NSLock()
    private var next: Int32 = 0
    private var all: [Int32: One] = [:]
    private var untagged = 0
    private var out: UnsafeMutablePointer<FILE>?
    private var shm: UnsafeMutablePointer<Int32>?
    private var passes = 0
    private var ticks = 0
    private var links = NSHashTable<CADisplayLink>.weakObjects()
    private var linkFrom: [ObjectIdentifier: String] = [:]
    private var told: Set<Int32> = []
    private var lastLayers = ""
    private var lastStarts: Int32 = -1
    private var still = 0
    private var again = 0
    private var copies = 0
    private var showed = 0

    static func launch() {
        guard let path = ProcessInfo.processInfo.environment["IDLE_PROBE"] else { return }
        shared.start(path)
    }

    private func say(_ s: String) {
        guard let out else { return }
        fputs(String(format: "%.3f ", now()) + s + "\n", out); fflush(out)
    }
    private func now() -> Double { Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 100000) }

    private func start(_ path: String) {
        out = fopen(path + ".log", "w")
        let fd = open(path + ".shm", O_RDWR | O_CREAT, 0o644)
        ftruncate(fd, 64)
        shm = mmap(nil, 64, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0)?.bindMemory(to: Int32.self, capacity: 16)
        for i in 0..<16 { shm?[i] = 0 }
        shm?[7] = getpid()
        swizzle(); watchPlaceholder()
        if UserDefaults.standard.string(forKey: "minimize") == "swz", let c = NSClassFromString("_UIKeyboardStateManager") {
            let sel = NSSelectorFromString("automaticMinimizationEnabled")
            let block: @convention(block) (AnyObject) -> Bool = { _ in false }
            if let m = class_getInstanceMethod(c, sel) { class_replaceMethod(c, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m)); say("MINIMIZE answered no") }
        }
        let load = UserDefaults.standard.double(forKey: "load")
        if load > 0 {
            let t = Timer(timeInterval: 0.012, repeats: true) { _ in Thread.sleep(forTimeInterval: Double.random(in: 0...load) / 1000) }
            RunLoop.main.add(t, forMode: .common)
        }
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 0) { [self] _, _ in passes += 1; shm?[3] = Int32(passes) }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        Thread.detachNewThread { [self] in
            while true { Thread.sleep(forTimeInterval: 1); DispatchQueue.main.async { MainActor.assumeIsolated { self.tick() } } }
        }
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardDidShowNotification, UIResponder.keyboardWillHideNotification, UIResponder.keyboardDidHideNotification, UIResponder.keyboardWillChangeFrameNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [self] n in
                let e = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect).map { "\($0)" } ?? "?"
                let d = n.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? -1
                say("NOTE \(n.name.rawValue) end \(e) for \(d)")
            }
        }
        say("probe on, pid \(getpid())")
    }

    private func swizzle() {
        guard let state: AnyClass = NSClassFromString("UIViewAnimationState") else { say("no UIViewAnimationState"); return }
        typealias Start = @convention(c) (AnyObject, Selector, CAAnimation) -> Void
        typealias Stop = @convention(c) (AnyObject, Selector, CAAnimation, Bool) -> Void
        typealias Add = @convention(c) (CALayer, Selector, CAAnimation, NSString?) -> Void
        typealias AddLink = @convention(c) (CADisplayLink, Selector, RunLoop, NSString) -> Void
        do {
            let sel = NSSelectorFromString("animationDidStart:"), m = class_getInstanceMethod(state, sel)!
            let old = unsafeBitCast(method_getImplementation(m), to: Start.self)
            let block: @convention(block) (AnyObject, CAAnimation) -> Void = { [self] me, a in old(me, sel, a); started(a, me) }
            class_replaceMethod(state, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m))
        }
        do {
            let sel = NSSelectorFromString("animationDidStop:finished:"), m = class_getInstanceMethod(state, sel)!
            let old = unsafeBitCast(method_getImplementation(m), to: Stop.self)
            let block: @convention(block) (AnyObject, CAAnimation, Bool) -> Void = { [self] me, a, f in old(me, sel, a, f); stopped(a, f, me) }
            class_replaceMethod(state, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m))
        }
        do {
            let sel = NSSelectorFromString("addAnimation:forKey:"), m = class_getInstanceMethod(CALayer.self, sel)!
            let old = unsafeBitCast(method_getImplementation(m), to: Add.self)
            let block: @convention(block) (CALayer, CAAnimation, NSString?) -> Void = { [self] l, a, k in
                if let d = a.delegate as AnyObject?, d.isKind(of: state) { tag(a, k as String? ?? "-", l, d) }
                old(l, sel, a, k)
            }
            class_replaceMethod(CALayer.self, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m))
        }
        do {
            let sel = NSSelectorFromString("addToRunLoop:forMode:"), m = class_getInstanceMethod(CADisplayLink.self, sel)!
            let old = unsafeBitCast(method_getImplementation(m), to: AddLink.self)
            let block: @convention(block) (CADisplayLink, RunLoop, NSString) -> Void = { [self] l, r, mode in
                old(l, sel, r, mode)
                let from = Self.symbols(Thread.callStackReturnAddresses, 3, 7)
                lock.withLock { links.add(l); linkFrom[ObjectIdentifier(l)] = from }
            }
            class_replaceMethod(CADisplayLink.self, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m))
        }
    }

    private func owner(_ l: CALayer) -> (String, String) {
        var at: CALayer? = l, names: [String] = [], window = "NO WINDOW", top = ""
        while let x = at {
            if let v = x.delegate as? UIView {
                if names.count < 5 { names.append("\(type(of: v))") }
                if v is UIWindow { window = "\(type(of: v))" }
            } else if names.count < 5 { names.append("(\(type(of: x)))") }
            top = "\(x.delegate.map { "\(type(of: $0))" } ?? "\(type(of: x))")"
            at = x.superlayer
        }
        return (names.joined(separator: " < "), window == "NO WINDOW" ? "NO WINDOW, top \(top)" : window)
    }

    private func tag(_ a: CAAnimation, _ key: String, _ l: CALayer, _ d: AnyObject) {
        lock.lock(); defer { lock.unlock() }
        next += 1
        a.setValue(NSNumber(value: next), forKey: "idleProbe")
        let (o, w) = owner(l)
        if o.hasPrefix("_UIRemoteKeyboardPlaceholder") { say("PLACEHOLDER add \(next) \(key) \(Unmanaged.passUnretained(l).toOpaque()) \(l.frame) \(w)") }
        all[next] = One(id: next, key: key, path: (a as? CAPropertyAnimation)?.keyPath ?? "", kind: "\(type(of: a))", duration: a.duration, repeats: a.repeatCount, begin: a.beginTime, layer: "\(type(of: l)) \(l.frame)", held: l, owner: o, window: w, stack: Thread.callStackReturnAddresses, added: now(), started: nil, anim: "\(a)".prefix(60) + "", state: "\(Unmanaged.passUnretained(d).toOpaque())")
    }

    private func started(_ a: CAAnimation, _ me: AnyObject) {
        lock.lock(); defer { lock.unlock() }
        shm?[0] += 1; shm?[1] += 1
        guard let id = (a.value(forKey: "idleProbe") as? NSNumber)?.int32Value, var one = all[id] else { say("START of no record \(a.value(forKey: "idleProbe") ?? "-") \((a as? CAPropertyAnimation)?.keyPath ?? "") dur \(a.duration)"); return }
        one.starts += 1; one.last = now(); one.started = one.started ?? now()
        if one.starts == 1 { one.first = Thread.callStackReturnAddresses }
        one.again += " start(\(Unmanaged.passUnretained(a).toOpaque()) begin \(a.beginTime))"
        all[id] = one
        if one.starts > 1 { again += 1; if again < 12 || one.owner.contains("eyboard") || one.window != "UIWindow" { say("START AGAIN \(id) \(one.key) \(one.owner)\(one.again)\n        \(Self.symbols(Thread.callStackReturnAddresses, 2, 14))\n    first\n        \(Self.symbols(one.first, 2, 14))\n    added\n        \(Self.symbols(one.stack, 2, 40))") } }
    }

    private func stopped(_ a: CAAnimation, _ f: Bool, _ me: AnyObject) {
        lock.lock(); defer { lock.unlock() }
        if shm?[0] == 0 { shm?[4] += 1 } else { shm?[0] -= 1 }
        shm?[2] += 1
        guard let id = (a.value(forKey: "idleProbe") as? NSNumber)?.int32Value, var one = all[id] else { say("STOP of no record finished \(f) \((a as? CAPropertyAnimation)?.keyPath ?? "")"); return }
        one.stops += 1; one.last = now(); one.again += " stop(\(Unmanaged.passUnretained(a).toOpaque()) \(f))"
        if one.stops > one.starts { say("STOP WITHOUT START \(id) \(one.key) \(one.owner) finished \(f)") }
        if one.starts > 1, again < 12 || one.owner.contains("eyboard") || one.window != "UIWindow" { say("STOP of \(id), \(one.starts) starts \(one.stops) stops") }
        all[id] = one.starts <= one.stops ? nil : one
    }

    /// What is done to the keyboard's stand-in, whose animation it is.
    private func watchPlaceholder() {
        typealias F0 = @convention(c) (AnyObject, Selector) -> Void
        typealias F1 = @convention(c) (AnyObject, Selector, NSString?) -> Void
        func isIt(_ l: CALayer) -> Bool { l.delegate.map { "\(type(of: $0))".hasPrefix("_UIRemoteKeyboardPlaceholder") } ?? false }
        for name in ["removeAllAnimations", "removeFromSuperlayer"] {
            let sel = NSSelectorFromString(name), m = class_getInstanceMethod(CALayer.self, sel)!
            let old = unsafeBitCast(method_getImplementation(m), to: F0.self)
            let block: @convention(block) (CALayer) -> Void = { [self] l in if isIt(l) { say("PLACEHOLDER \(name) \(Unmanaged.passUnretained(l).toOpaque()) keys \(l.animationKeys() ?? [])\((l.animationKeys() ?? []).isEmpty || showed > 2 ? "" : "\n        " + Self.symbols(Thread.callStackReturnAddresses, 2, 45))"); if l.animationKeys() != nil { showed += 1 } }; old(l, sel) }
            class_replaceMethod(CALayer.self, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m))
        }
        do {
            let sel = NSSelectorFromString("removeAnimationForKey:"), m = class_getInstanceMethod(CALayer.self, sel)!
            let old = unsafeBitCast(method_getImplementation(m), to: F1.self)
            let block: @convention(block) (CALayer, NSString?) -> Void = { [self] l, k in if isIt(l) { say("PLACEHOLDER removeAnimation \(k ?? "-") \(Unmanaged.passUnretained(l).toOpaque())") }; old(l, sel, k) }
            class_replaceMethod(CALayer.self, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m))
        }
        do {
            let sel = NSSelectorFromString("didMoveToWindow"), m = class_getInstanceMethod(UIView.self, sel)!
            let old = unsafeBitCast(method_getImplementation(m), to: F0.self)
            let block: @convention(block) (UIView) -> Void = { [self] v in
                if isIt(v.layer) { MainActor.assumeIsolated { say("PLACEHOLDER didMoveToWindow \(Unmanaged.passUnretained(v.layer).toOpaque()) \(v.window.map { "\(type(of: $0))" } ?? "none") in \(v.superview.map { "\(type(of: $0))" } ?? "none") keys \(v.layer.animationKeys() ?? [])") } }
                old(v, sel)
            }
            class_replaceMethod(UIView.self, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m))
        }
    }

    private static func symbols(_ stack: [NSNumber], _ from: Int, _ count: Int) -> String {
        stack.dropFirst(from).prefix(count).map { a in
            var info = Dl_info()
            guard dladdr(UnsafeRawPointer(bitPattern: a.uintValue), &info) != 0 else { return "?" }
            let image = info.dli_fname.map { String(cString: $0).split(separator: "/").last.map(String.init) ?? "" } ?? ""
            let name = info.dli_sname.map { String(cString: $0) } ?? "?"
            return image + ":" + name.prefix(150) + "+\(a.uintValue - UInt(bitPattern: info.dli_saddr))"
        }.joined(separator: "\n        ")
    }

    @MainActor private func windows() -> [UIWindow] {
        let sel = NSSelectorFromString("allWindowsIncludingInternalWindows:onlyVisibleWindows:")
        guard let m = class_getClassMethod(UIWindow.self, sel) else { return UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows) }
        typealias F = @convention(c) (AnyClass, Selector, Bool, Bool) -> NSArray
        return unsafeBitCast(method_getImplementation(m), to: F.self)(UIWindow.self, sel, true, false) as? [UIWindow] ?? []
    }

    @MainActor private func tick() {
        ticks += 1
        var use = rusage(); getrusage(RUSAGE_SELF, &use)
        let cpu = Double(use.ru_utime.tv_sec + use.ru_stime.tv_sec) + Double(use.ru_utime.tv_usec + use.ru_stime.tv_usec) / 1e6
        var busy = "?"
        if let c = NSClassFromString("XCTAnimationsIdleNotifier"), let m = class_getClassMethod(c, NSSelectorFromString("isAnimationInProgress")) {
            typealias F = @convention(c) (AnyClass, Selector) -> Bool
            busy = unsafeBitCast(method_getImplementation(m), to: F.self)(c, NSSelectorFromString("isAnimationInProgress")) ? "BUSY" : "idle"
            shm?[5] = busy == "BUSY" ? 1 : 0
        }
        var lines: [String] = []
        let ws = windows()
        if let s = shm?[1], s == lastStarts { still += 1 } else { still = 0; lastStarts = shm?[1] ?? 0 }
        for w in ws where still >= 2 {
            func walk(_ l: CALayer) {
                for k in l.animationKeys() ?? [] {
                    guard !k.hasPrefix("match-"), let a = l.animation(forKey: k) else { continue }
                    let (o, _) = owner(l)
                    lines.append("    LAYER \(type(of: w)) | \(k) \(type(of: a)) dur \(a.duration) rep \(a.repeatCount) delegate \(a.delegate.map { "\(type(of: $0))" } ?? "none") id \(a.value(forKey: "idleProbe") ?? "-") | \(o)")
                }
                l.sublayers?.forEach(walk)
            }
            walk(w.layer)
        }
        lock.lock(); defer { lock.unlock() }
        let running = links.allObjects.filter { !$0.isPaused }
        let old = all.values.filter { $0.starts > $0.stops && now() - $0.last > 2 }.sorted { $0.id < $1.id }
        say("TICK count \(shm?[0] ?? -1) xct \(busy) starts \(shm?[1] ?? 0) stops \(shm?[2] ?? 0) strays \(shm?[4] ?? 0) passes \(passes) cpu \(String(format: "%.3f", cpu)) layers \(lines.count) links \(running.count)/\(links.allObjects.count) windows \(ws.count) outstanding \(old.count) never-started \(all.values.filter { $0.started == nil && now() - $0.added > 2 }.count)")
        let text = lines.joined(separator: "\n")
        if text != lastLayers { lastLayers = text; if !text.isEmpty { say("LAYERS\n" + text) } }
        for l in running where ticks % 5 == 0 { say("LINK \(linkFrom[ObjectIdentifier(l)] ?? "?")") }
        for one in old where told.insert(one.id).inserted {
            let l = one.held
            let (o, w) = l.map(owner) ?? ("layer is gone", "-")
            say("""
            STUCK \(one.id) key \(one.key) path \(one.path) \(one.kind) dur \(one.duration) rep \(one.repeats) begin \(one.begin) added \(one.added) started \(one.started ?? 0) state \(one.state) starts \(one.starts) stops \(one.stops)\(one.again)
                then: \(one.layer) | \(one.owner) | \(one.window)
                now: \(l == nil ? "GONE" : "alive") keys \(l?.animationKeys() ?? []) | \(o) | \(w)
                    \(Self.symbols(one.stack, 2, 45))
            """)
        }
    }
}

/// The same steps on nothing of ours.
enum BarePage {
    static var asked: String? { UserDefaults.standard.string(forKey: "bare") }
}

struct BareHost: View {
    let kind: String
    @State private var name = "Alex Rivera"
    @State private var up = true

    var body: some View {
        switch kind {
        case "uikit": BareUIKit(sheet: true).ignoresSafeArea()
        case "uikit-page": BareUIKit(sheet: false).ignoresSafeArea()
        case "swiftui-page": NavigationStack { form }
        case "heavy": HeavyHost()
        default:
            Color(.systemBackground).sheet(isPresented: $up) { NavigationStack { form } }
        }
    }

    private var form: some View {
        Form { TextField("Name", text: $name).accessibilityLabel("Name") }
            .onChange(of: name) { let busy = UserDefaults.standard.double(forKey: "busy"); if busy > 0 { Thread.sleep(forTimeInterval: busy / 1000) } }
            .navigationTitle("Edit profile").navigationBarTitleDisplayMode(.inline)
    }
}

/// Built as ours is (tabs, a window over them, a scroll with two fields), of stock parts only.
struct HeavyHost: View {
    @State private var tab = 3
    @State private var name = "Alex Rivera"
    @State private var bio = "Runs, reads."
    @State private var up = true
    var body: some View {
        TabView(selection: $tab) {
            ForEach(0..<4) { n in
                Tab("Place \(n)", systemImage: "\(n + 1).circle", value: n) {
                    NavigationStack { List(0..<80, id: \.self) { i in HStack { Image(systemName: "star"); Text("Row \(i)"); Spacer(); Text("\(i * 7) km") } }.navigationTitle("Place \(n)") }
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .onAppear { Over.show() }
        .sheet(isPresented: $up) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Image(systemName: "person.crop.circle").font(.system(size: 80)).frame(maxWidth: .infinity)
                        Text("Name"); TextField("Name", text: $name).textFieldStyle(.roundedBorder).accessibilityLabel("Name")
                        Text("Bio"); TextField("Bio", text: $bio, axis: .vertical).lineLimit(3...8).textFieldStyle(.roundedBorder)
                        ForEach(0..<6) { n in Button("Choice \(n)") {}.buttonStyle(.bordered) }
                    }.padding(24)
                }
                .navigationTitle("Edit profile").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") {} }
                    ToolbarItem(placement: .confirmationAction) { Button("Save") {}.disabled(name == "Alex Rivera") }
                }
                .interactiveDismissDisabled(name != "Alex Rivera")
            }
        }
    }
    @MainActor enum Over {
        static var window: UIWindow?
        static func show() {
            guard window == nil, let s = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
            let w = UIWindow(windowScene: s); w.windowLevel = .normal + 1; w.isUserInteractionEnabled = false; w.backgroundColor = .clear
            w.rootViewController = UIHostingController(rootView: Color.clear); w.rootViewController?.view.backgroundColor = .clear; w.isHidden = false; window = w
        }
    }
}

/// The bare sheet over our own page.
struct OverOurs<Page: View>: View {
    let page: Page
    @State private var name = "Alex Rivera"
    @State private var up = true
    var body: some View {
        page.sheet(isPresented: $up) {
            NavigationStack { Form { TextField("Name", text: $name).accessibilityLabel("Name") }.navigationTitle("Edit profile").navigationBarTitleDisplayMode(.inline) }
        }
    }
}

private struct BareUIKit: UIViewControllerRepresentable {
    let sheet: Bool
    func makeUIViewController(context: Context) -> UIViewController { sheet ? Presenter() : UINavigationController(rootViewController: Words()) }
    func updateUIViewController(_ c: UIViewController, context: Context) {}

    final class Presenter: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            view.backgroundColor = .systemBackground
            guard presentedViewController == nil else { return }
            let c = UINavigationController(rootViewController: Words())
            c.modalPresentationStyle = .formSheet
            present(c, animated: true)
        }
    }

    final class Words: UIViewController {
        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .systemBackground
            title = "Edit profile"
            let f = UITextField(frame: CGRect(x: 24, y: 120, width: 300, height: 44))
            f.text = "Alex Rivera"
            f.accessibilityLabel = "Name"
            f.borderStyle = .roundedRect
            view.addSubview(f)
            let busy = UserDefaults.standard.double(forKey: "busy")
            if busy > 0 { f.addAction(UIAction { _ in Thread.sleep(forTimeInterval: busy / 1000) }, for: .editingChanged) }
        }
    }
}
#endif
