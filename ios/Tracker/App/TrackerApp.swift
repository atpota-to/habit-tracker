// The app's entry point (docs/ios/port/00-conventions.md §4.3, C-41, C-44):
// one window over the parts `AppContainer` holds, the links it is handed, and
// its turns in the background.
//
// `.backgroundTask` is what registers those turns. Registering an identifier
// again with `BGTaskScheduler` raises at launch.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit

@main
struct TrackerApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    private let container = AppContainer.shared

    init() {
        #if DEBUG
        FontCheck.run()
        ScratchGauge.start()
        #endif
        // An intent may be what is launching the app, and runs once this has.
        let backend = TrackerBackend(service: container.intentService)
        let navigator = TrackerNavigator(container.router)
        AppDependencyManager.shared.add(dependency: backend)
        AppDependencyManager.shared.add(dependency: navigator)
        TrackerShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ScratchGauge.mode == "ours-stock" { StockPage().probed("stock") } else if ScratchGauge.mode == "gate" { Color.red.appEnvironment(container).probed("only the environment") } else if let place = GalleryPlace.launch { DesignGallery(place) } else { root }
            #else
            root
            #endif
        }
        .commands { ShortcutCommands(center: container.shortcuts) }
        .backgroundTask(.appRefresh(BackgroundTasks.refreshID)) { await BackgroundTasks.refresh(AppContainer.shared) }
        .backgroundTask(.appRefresh(BackgroundTasks.healthRefreshID)) { await BackgroundTasks.healthRefresh(AppContainer.shared) }
    }

    private var root: some View {
        // One session for every picture: they keep their cache between launches.
        AppRootView(container: container)
            .asyncImageURLSession(container.imageSession)
            .environment(\.imageSession, container.imageSession)
            .onOpenURL { container.open($0) }
            .continuesOnscreen(container.router)
            .probed("outermost")
    }
}

// SCRATCH, not to be committed.
#if DEBUG
enum ScratchGauge {
    static var mode: String? { UserDefaults.standard.string(forKey: "gauge") }
    nonisolated(unsafe) static var shm: UnsafeMutablePointer<Int32>?
    static func log(_ s: String) {
        guard let path = ProcessInfo.processInfo.environment["GAUGE"], let f = fopen(path + ".txt", "a") else { return }
        fputs("\(Date().timeIntervalSince1970) " + s + "\n", f); fclose(f)
    }
    static func said(_ i: Int) { shm?[i] += 1 }
    nonisolated static func start() {
        guard let path = ProcessInfo.processInfo.environment["GAUGE"] else { return }
        let fd = open(path, O_RDWR | O_CREAT, 0o644); ftruncate(fd, 64)
        guard let m = mmap(nil, 64, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0)?.bindMemory(to: Int32.self, capacity: 16) else { return }
        for i in 0..<16 { m[i] = 0 }
        m[7] = getpid(); shm = m
        Task { @MainActor in while true { try? await Task.sleep(for: .seconds(1)); m[8] = Int32(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).count) } }
        Thread.detachNewThread {
            while true {
                usleep(8000); m[1] &+= 1
                guard let c = NSClassFromString("XCTAnimationsIdleNotifier"), let g = class_getClassMethod(c, NSSelectorFromString("isAnimationInProgress")) else { continue }
                typealias F = @convention(c) (AnyClass, Selector) -> Bool
                let busy = unsafeBitCast(method_getImplementation(g), to: F.self)(c, NSSelectorFromString("isAnimationInProgress"))
                m[0] = busy ? 1 : 0; m[2] = 1
                if busy { m[3] &+= 1 }
            }
        }
    }
}

private struct ProbeAnchor: UIViewRepresentable {
    let name: String
    final class Coordinator {}
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIView { ScratchGauge.log("made \(name)"); return UIView() }
    func updateUIView(_ v: UIView, context: Context) {}
    static func dismantleUIView(_ v: UIView, coordinator: Coordinator) { ScratchGauge.log("dismantled one") }
}
extension View { func probed(_ name: String) -> some View { background { ProbeAnchor(name: name).frame(width: 0, height: 0) } } }
struct StockPage: View {
    let kind = "full2"
    @State private var tab = 3
    @State private var name = "Alex Rivera"
    @State private var bio = "Runs, reads."
    @State private var up = true

    var body: some View {
        switch kind {
        case "sheet": Color(.systemBackground).sheet(isPresented: $up) { small }
        case "sheet2": Color(.systemBackground).onAppear { Over.show() }.sheet(isPresented: $up) { small }
        case "full1": tabs.sheet(isPresented: $up) { form }
        default: tabs.onAppear { Over.show() }.sheet(isPresented: $up) { form }
        }
    }
    private var small: some View {
        NavigationStack { Form { TextField("Name", text: $name).accessibilityLabel("Name") }.navigationTitle("Edit profile").navigationBarTitleDisplayMode(.inline) }
    }
    private var tabs: some View {
        TabView(selection: $tab) {
            ForEach(0..<4) { n in
                Tab("Place \(n)", systemImage: "\(n + 1).circle", value: n) {
                    NavigationStack { List(0..<80, id: \.self) { i in HStack { Image(systemName: "star"); Text("Row \(i)"); Spacer(); Text("\(i * 7) km") } }.navigationTitle("Place \(n)") }
                }
            }
        }.tabViewStyle(.sidebarAdaptable)
    }
    private var form: some View {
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
    /// The stock one, but it can't be key.
    static func unkeyed() {
        guard window == nil, let s = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        let w = Unkeyed(windowScene: s); w.windowLevel = .normal + 1; w.isUserInteractionEnabled = false; w.backgroundColor = .clear
        w.rootViewController = UIHostingController(rootView: Color.clear); w.rootViewController?.view.backgroundColor = .clear; w.isHidden = false; window = w
    }
    /// The stock one, taking touches and letting them through.
    static func through() {
        guard window == nil, let s = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        let w = Through(windowScene: s); w.windowLevel = .normal + 1; w.backgroundColor = .clear
        w.rootViewController = UIHostingController(rootView: Color.clear); w.rootViewController?.view.backgroundColor = .clear; w.isHidden = false; window = w
    }
    final class Through: UIWindow {
        override var canBecomeKey: Bool { false }
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }
    final class Unkeyed: UIWindow { override var canBecomeKey: Bool { false } }
    static func show() {
        guard window == nil, let s = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        let w = UIWindow(windowScene: s); w.windowLevel = .normal + 1; w.isUserInteractionEnabled = false; w.backgroundColor = .clear
        w.rootViewController = UIHostingController(rootView: Color.clear); w.rootViewController?.view.backgroundColor = .clear; w.isHidden = false; window = w
    }
}
#endif
