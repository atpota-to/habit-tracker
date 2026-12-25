// SCRATCH (f72-b), never committed: does what a file on the Mac asks, in the app, and writes the answer beside it.
#if DEBUG
import TrackerKit
import UIKit

@MainActor enum ZZDriver {
    static func run(in container: AppContainer) async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-drive"), args.indices.contains(i + 1) else { return }
        let folder = URL(filePath: args[i + 1]), cmd = folder.appending(path: "cmd"), ack = folder.appending(path: "ack")
        accessibilityOn()
        var last = ""
        try? "ready".write(to: folder.appending(path: "up"), atomically: true, encoding: .utf8)
        while true {
            try? await Task.sleep(for: .milliseconds(60))
            guard let text = try? String(contentsOf: cmd, encoding: .utf8), text != last, !text.isEmpty else { continue }
            last = text
            let parts = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init), id = parts[0], verb = parts.count > 1 ? parts[1] : "", rest = parts.dropFirst(2).joined(separator: "\n")
            let answer = await act(verb, rest, container)
            try? (id + "\n" + answer).write(to: ack, atomically: true, encoding: .utf8)
        }
    }

    static func accessibilityOn() {
        guard let lib = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW) ?? dlopen((ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? "") + "/usr/lib/libAccessibility.dylib", RTLD_NOW) else { return }
        for name in ["_AXSSetAutomationEnabled", "_AXSApplicationAccessibilitySetEnabled"] {
            guard let s = dlsym(lib, name) else { continue }
            typealias F = @convention(c) (Int32) -> Void
            unsafeBitCast(s, to: F.self)(1)
        }
    }

    static func windows() -> [UIWindow] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).filter { !$0.isHidden && $0.alpha > 0 }.sorted { $0.windowLevel < $1.windowLevel }
    }

    static func act(_ verb: String, _ rest: String, _ c: AppContainer) async -> String {
        switch verb {
        case "open": c.router.open(address: rest); return "ok"
        case "back": c.router.goBack(); return "ok"
        case "upright", "side":
            for s in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) { s.requestGeometryUpdate(.iOS(interfaceOrientations: verb == "side" ? .landscapeRight : .portrait)) { _ in } }
            return "ok"
        case "scroll":
            guard let v = pages().last else { return "none" }
            let f = v.convert(v.bounds, to: nil), top = -v.adjustedContentInset.top, end = max(top, v.contentSize.height + v.adjustedContentInset.bottom - v.bounds.height)
            let y: CGFloat = rest == "end" ? end : (Double(rest).map { min(end, max(top, top + $0)) } ?? v.contentOffset.y)
            v.setContentOffset(CGPoint(x: v.contentOffset.x, y: y), animated: false)
            return "\(Int(v.contentOffset.y - top)) of \(Int(end - top)) view \(Int(f.minX)),\(Int(f.minY)),\(Int(f.width)),\(Int(f.height)) insets \(Int(v.adjustedContentInset.top)),\(Int(v.adjustedContentInset.bottom)) content \(Int(v.contentSize.height))"
        case "pages": return pages().map { v in let f = v.convert(v.bounds, to: nil); return "\(type(of: v)) \(Int(f.minX)),\(Int(f.minY)),\(Int(f.width)),\(Int(f.height)) content \(Int(v.contentSize.width))x\(Int(v.contentSize.height))" }.joined(separator: "\n")
        case "tree": return tree().map(\.line).joined(separator: "\n")
        case "press", "pressn", "adjust+", "adjust-", "action":
            var want = rest, nth = 0, act = ""
            if verb == "pressn" { let p = rest.split(separator: "\n", maxSplits: 1).map(String.init); nth = Int(p[0]) ?? 0; want = p[1] }
            if verb == "action" { let p = rest.split(separator: "\n", maxSplits: 1).map(String.init); act = p[0]; want = p[1] }
            let all = tree()
            var hit = all.filter { $0.label == want && $0.pressable }
            if hit.isEmpty { hit = all.filter { $0.label == want } }
            if hit.isEmpty { hit = all.filter { $0.label.hasPrefix(want) && $0.pressable } }
            if hit.isEmpty { hit = all.filter { $0.label.contains(want) } }
            guard hit.indices.contains(nth) else { return "NONE \(want)" }
            let o = hit[nth].object
            if verb == "adjust+" { o.accessibilityIncrement(); return "ok" }
            if verb == "adjust-" { o.accessibilityDecrement(); return "ok" }
            if verb == "action" {
                guard let a = o.accessibilityCustomActions?.first(where: { $0.name == act }) else { return "NO ACTION: \(o.accessibilityCustomActions?.map(\.name) ?? [])" }
                if let h = a.actionHandler { return "did \(h(a))" }
                _ = (a.target as? NSObject)?.perform(a.selector, with: a); return "sent"
            }
            let did = o.accessibilityActivate()
            return "\(did ? "pressed" : "NOT TAKEN") [\(nth + 1)/\(hit.count)] \(hit[nth].line)"
        case "type":
            guard let r = await typing() else { return "NO FIELD" }
            for ch in rest { r.insertText(String(ch)); await Task.yield() }
            return "typed"
        case "clear":
            guard let r = await typing() else { return "NO FIELD" }
            while r.hasText { r.deleteBackward(); await Task.yield() }
            return "ok"
        case "focus":
            // the nth field on screen, by its label or place
            let fields = windows().flatMap(all).filter { ($0 is UITextField || $0 is UITextView) && !$0.isHidden && $0.window != nil }
            if let n = Int(rest), fields.indices.contains(n) { return "\(fields[n].becomeFirstResponder())" }
            guard let f = fields.first(where: { ($0.accessibilityLabel ?? "").hasPrefix(rest) || (($0 as? UITextField)?.placeholder ?? "").hasPrefix(rest) }) else { return "FIELDS \(fields.map { "\(type(of: $0)) \($0.accessibilityLabel ?? "-") \($0.convert($0.bounds, to: nil).integral)" })" }
            return "\(f.becomeFirstResponder())"
        case "unfocus": for w in windows() { w.endEditing(true) }; return "ok"
        case "bars":
            var out: [String] = []
            func walk(_ v: UIViewController, _ d: Int) {
                out.append(String(repeating: " ", count: d) + "\(type(of: v)) style \(v.preferredStatusBarStyle.rawValue) child \(v.childForStatusBarStyle.map { "\(type(of: $0))" } ?? "-") traits \(v.traitCollection.userInterfaceStyle.rawValue)" + ((v as? UINavigationController).map { " bar \($0.navigationBar.barStyle.rawValue) \($0.navigationBar.overrideUserInterfaceStyle.rawValue) \($0.navigationBar.traitCollection.userInterfaceStyle.rawValue)" } ?? ""))
                for c in v.children { walk(c, d + 1) }
                if let p = v.presentedViewController, p.presentingViewController == v { out.append(String(repeating: " ", count: d) + "presents"); walk(p, d + 1) }
            }
            for w in windows() { out.append("\(type(of: w)) manager \(w.windowScene?.statusBarManager?.statusBarStyle.rawValue ?? -1)"); if let r = w.rootViewController { walk(r, 1) } }
            return out.joined(separator: "\n")
        case "query": c.router.trackersView.query = rest; return "ok"
        case "theme":
            for w in windows() { w.overrideUserInterfaceStyle = rest == "dark" ? .dark : rest == "light" ? .light : .unspecified }; return "ok"
        case "dismiss":
            var top = windows().first { $0.isKeyWindow }?.rootViewController; while let p = top?.presentedViewController { top = p }
            top?.presentingViewController?.dismiss(animated: false); return "ok"
        default: return "?"
        }
    }

    static func all(_ v: UIView) -> [UIView] { [v] + v.subviews.flatMap(all) }
    static func typing() async -> (UIView & UIKeyInput)? {
        for _ in 0..<40 {
            for v in windows().flatMap(all) where v.isFirstResponder { if let r = v as? (UIView & UIKeyInput) { return r } }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return nil
    }

    static func first(in v: UIView) -> UIView? { v.isFirstResponder ? v : v.subviews.lazy.compactMap(first).first }

    /// The scroll views on screen, the front one's page last.
    static func pages() -> [UIScrollView] {
        var root = windows().first { $0.isKeyWindow }?.rootViewController ?? windows().first?.rootViewController
        while let p = root?.presentedViewController { root = p }
        guard let v = root?.view else { return [] }
        return all(v).compactMap { $0 as? UIScrollView }.filter { s in
            guard s.window != nil, !s.isHidden, !(s is UITextView), s.bounds.height > 80, s.bounds.width > 160 else { return false }
            var p: UIView? = s; while let q = p { if q.isHidden || q.alpha == 0 { return false }; p = q.superview }
            return s.convert(s.bounds, to: nil).intersects(s.window!.bounds.insetBy(dx: 20, dy: 20))
        }.sorted { $0.contentSize.height < $1.contentSize.height }
    }

    struct Node { let object: NSObject; let label: String; let line: String; let pressable: Bool }

    static func tree() -> [Node] {
        var out: [Node] = [], seen = Set<ObjectIdentifier>()
        func visit(_ o: NSObject, _ depth: Int, _ box: CGRect) {
            guard depth < 90, seen.insert(ObjectIdentifier(o)).inserted, !o.accessibilityElementsHidden else { return }
            if let v = o as? UIView, v.isHidden || v.alpha == 0 { return }
            if o.isAccessibilityElement {
                let f = o.accessibilityFrame, t = o.accessibilityTraits, n4 = { (x: CGFloat) in x.isFinite ? Int(x.rounded()) : -1 }
                var traits: [String] = []
                for (n, x) in [("button", UIAccessibilityTraits.button), ("link", .link), ("header", .header), ("selected", .selected), ("disabled", .notEnabled), ("adjustable", .adjustable), ("image", .image), ("static", .staticText), ("search", .searchField), ("toggle", .toggleButton), ("updates", .updatesFrequently)] where t.contains(x) { traits.append(n) }
                let label = o.accessibilityLabel ?? "", value = o.accessibilityValue ?? "", hint = o.accessibilityHint ?? ""
                let acts = o.accessibilityCustomActions?.map(\.name) ?? []
                let press = t.contains(.button) || t.contains(.link) || t.contains(.toggleButton) || t.contains(.adjustable) || o is UIControl
                var line = "\(n4(f.minX)),\(n4(f.minY)),\(n4(f.width)),\(n4(f.height))\t\(traits.joined(separator: "+"))\t\(label)"
                if !value.isEmpty { line += "\t=\(value)" }
                if !hint.isEmpty { line += "\t?\(hint)" }
                if !acts.isEmpty { line += "\t!\(acts.joined(separator: "|"))" }
                out.append(Node(object: o, label: label, line: line.replacingOccurrences(of: "\n", with: "⏎"), pressable: press))
                return
            }
            if let kids = o.accessibilityElements { for k in kids { if let k = k as? NSObject { visit(k, depth + 1, box) } }; return }
            let n = o.accessibilityElementCount()
            if n != NSNotFound, n > 0 { for i in 0 ..< n { if let k = o.accessibilityElement(at: i) as? NSObject { visit(k, depth + 1, box) } }; return }
            if let v = o as? UIView {
                if let modal = v.subviews.last(where: { $0.accessibilityViewIsModal && !$0.isHidden }) { visit(modal, depth + 1, box); return }
                for s in v.subviews { visit(s, depth + 1, box) }
            }
        }
        for w in windows() {
            var root = w.rootViewController; while let p = root?.presentedViewController { root = p }
            if let v = root?.view { visit(v, 0, w.bounds); if root?.presentingViewController != nil { continue } }
            visit(w, 0, w.bounds)
        }
        return out
    }
}
#endif
