// SCRATCH, never committed: walks the gallery and writes pictures of it.
#if DEBUG
import SwiftUI
import TrackerKit

@MainActor @Observable final class GalleryWalk {
    static let launch: GalleryWalk? = UserDefaults.standard.string(forKey: "gallerywalk").map { GalleryWalk($0) }
    var section: GallerySection = .tokens
    var turn = 0
    @ObservationIgnored var groups: [String: CGRect] = [:]
    @ObservationIgnored let plan: [(String, String, [GallerySection], Bool)]
    var wide = false
    static let wideWidth: CGFloat = 1000
    @ObservationIgnored var out: URL
    @ObservationIgnored var writes: [Task<Void, Never>] = []

    /// `light:L:tokens,actions;dark:AX5:all;light:L:sheets`
    init(_ words: String) {
        plan = words.split(separator: ";").map { part in
            let p = part.split(separator: ":").map(String.init)
            return (p[0], p[1], p[2] == "all" ? GallerySection.allCases : p[2].split(separator: ",").compactMap { GallerySection(rawValue: String($0)) }, p.count > 3)
        }
        out = URL.documentsDirectory.appending(path: "walk")
    }

    @ObservationIgnored private var started = false
    func run() async {
        if started { return }; started = true
        try? FileManager.default.removeItem(at: out)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try? await Task.sleep(for: .seconds(1))
        UIView.setAnimationsEnabled(false)
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              let window = scene.windows.first else { return }
        for (theme, size, sections, wide) in plan {
            self.wide = wide
            window.overrideUserInterfaceStyle = theme == "dark" ? .dark : .light
            window.traitOverrides.preferredContentSizeCategory = switch size {
            case "AX5": .accessibilityExtraExtraExtraLarge
            case "AX1": .accessibilityMedium
            case "XXXL": .extraExtraExtraLarge
            default: .large
            }
            for section in sections {
                UserDefaults.standard.removeObject(forKey: "gallery-sheet")
                groups = [:]
                self.section = section; turn += 1
                await page("\(section.rawValue)-\(theme)-\(size)\(wide ? "-wide" : "")", window: window, whole: false)
                if section == .overlays, !wide {
                    for sheet in ["log", "join", "leave"] {
                        UserDefaults.standard.set(sheet, forKey: "gallery-sheet")
                        turn += 1
                        try? await Task.sleep(for: .seconds(2))
                        save(window, name: "sheet-\(sheet)-\(theme)-\(size)", from: 0, to: window.bounds.height)
                        UserDefaults.standard.removeObject(forKey: "gallery-sheet")
                        turn += 1
                        try? await Task.sleep(for: .seconds(1.2))
                    }
                }
            }
        }
        for w in writes { await w.value }
        try? Data("done".utf8).write(to: out.appending(path: "done"))
    }

    private func scroller(in view: UIView) -> UIScrollView? {
        var best: UIScrollView?
        func walk(_ v: UIView) {
            if let s = v as? UIScrollView, s.bounds.height > view.bounds.height * 0.7, s.contentSize.height > (best?.contentSize.height ?? 0) { best = s }
            v.subviews.forEach(walk)
        }
        walk(view); return best
    }

    private func page(_ name: String, window: UIWindow, whole: Bool) async {
        try? await Task.sleep(for: .milliseconds(900))
        guard let s = scroller(in: window) else { return }
        if wide {
            let k = window.bounds.width / Self.wideWidth, seen = window.bounds.height / k
            var y: CGFloat = 0, parts: [[String: Any]] = [], n = 0
            while n < 40 {
                s.setContentOffset(CGPoint(x: 0, y: y), animated: false)
                try? await Task.sleep(for: .milliseconds(n == 0 ? 400 : 200))
                save(window, name: "\(name)-\(String(format: "%02d", n))", from: 0, to: window.bounds.height)
                parts.append(["n": n, "y": y, "h": seen]); n += 1
                if y + seen >= s.contentSize.height - 1 { break }
                y = min(y + seen - 60, s.contentSize.height - seen)
            }
            let info: [String: Any] = ["parts": parts, "height": s.contentSize.height, "width": Self.wideWidth, "seen": seen]
            if let d = try? JSONSerialization.data(withJSONObject: info) { try? d.write(to: out.appending(path: "\(name).json")) }
            return
        }
        let top = window.safeAreaInsets.top, bottom = window.safeAreaInsets.bottom, height = window.bounds.height
        var y: CGFloat = 0, parts: [[String: Any]] = [], n = 0
        while n < 90 {
            // `y` is the content line drawn at the top safe area's edge.
            s.setContentOffset(CGPoint(x: 0, y: y - s.adjustedContentInset.top), animated: false)
            try? await Task.sleep(for: .milliseconds(n == 0 ? 350 : 160))
            let shown = s.contentOffset.y + s.adjustedContentInset.top
            for (title, rect) in groups where rect.minY > -height && rect.minY < height * 2 {
                found[title] = rect.minY - top + shown
            }
            let from = n == 0 ? top : top + 26
            let to = height - bottom - 12
            save(window, name: "\(name)-\(String(format: "%02d", n))", from: from, to: to)
            parts.append(["n": n, "y": shown + from - top, "h": to - from])
            n += 1
            if shown + (height - top - bottom) >= s.contentSize.height - 1 || shown < y - 2 { break }
            y = shown + (to - from) - 20
        }
        let info: [String: Any] = ["parts": parts, "groups": found, "height": s.contentSize.height, "width": window.bounds.width]
        found = [:]
        if let d = try? JSONSerialization.data(withJSONObject: info) { try? d.write(to: out.appending(path: "\(name).json")) }
    }
    @ObservationIgnored private var found: [String: CGFloat] = [:]

    private func save(_ window: UIWindow, name: String, from: CGFloat, to: CGFloat) {
        let format = UIGraphicsImageRendererFormat(); format.scale = window.screen.scale; format.opaque = true; format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: CGSize(width: window.bounds.width, height: to - from), format: format).image { _ in
            window.drawHierarchy(in: window.bounds.offsetBy(dx: 0, dy: -from), afterScreenUpdates: true)
        }
        let url = out.appending(path: "\(name).png")
        writes.append(Task.detached(priority: .userInitiated) { try? image.pngData()?.write(to: url) })
    }
}

struct GalleryWalkView: View {
    let walk: GalleryWalk
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View { Group { content }.task { await walk.run() } }

    @ViewBuilder private var content: some View {
        if walk.wide {
            GeometryReader { g in
                let k = g.size.width / GalleryWalk.wideWidth
                pageView(.desktop).environment(\.horizontalSizeClass, .regular)
                    .frame(width: GalleryWalk.wideWidth, height: g.size.height / k)
                    .scaleEffect(k, anchor: .topLeading)
                    .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            }
            .ignoresSafeArea()
        } else {
            pageView(sizeClass == .regular ? .desktop : .phone)
        }
    }

    private func pageView(_ layout: LayoutMode) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s10) { walk.section.page }
                .padding(.horizontal, layout == .desktop ? Space.s8 : Space.gutter)
                .padding(.vertical, Space.s6)
                .frame(maxWidth: Space.contentMax, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(layout == .desktop ? Palette.canvas : Palette.page)
        .foregroundStyle(Palette.ink)
        .environment(\.layoutMode, layout)
        .id(walk.turn)
        .tint(Palette.ink)
    }
}
#endif
