// Scratch, never committed.
import ObjectiveC
import UIKit

enum ZBarProbe {
    static let began = Date()
    static func say(_ words: String) {
        let line = "\(ProcessInfo.processInfo.processIdentifier) \(String(format: "%.3f", Date().timeIntervalSince(began))) \(words)\n"
        let path = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/bar/probe.log"
        if let f = FileHandle(forWritingAtPath: path) { f.seekToEndOfFile(); f.write(Data(line.utf8)); try? f.close() }
        else { try? line.write(toFile: path, atomically: true, encoding: .utf8) }
    }
    static func start() {
        _ = began
        say("LAUNCH \(CommandLine.arguments.dropFirst().joined(separator: " ")) ZFIX=\(ProcessInfo.processInfo.environment["ZFIX"] ?? "0")")
        swap(#selector(UITabBarController.setTabBarHidden(_:animated:)), #selector(UITabBarController.z_setTabBarHidden(_:animated:)))
        swap(#selector(setter: UITabBarController.isTabBarHidden), #selector(UITabBarController.z_setHidden(_:)))
        swap(#selector(setter: UITabBarController.mode), #selector(UITabBarController.z_setMode(_:)))
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.9) {
            for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
                for w in scene.windows { walk(w, w, 0) }
            }
        }
        for at in stride(from: 0.2, through: 3.0, by: 0.2) {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) {
                for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
                    for w in scene.windows { for t in tabs(w.rootViewController) {
                        say("  state hidden=\(t.isTabBarHidden) bar=\(t.tabBar.isHidden) alpha=\(t.tabBar.alpha) mode=\(t.mode.rawValue) safe=\(t.selectedViewController?.view.safeAreaInsets.top ?? -1) size=\(t.view.bounds.size) \(ObjectIdentifier(t).hashValue & 0xffffff)")
                    } }
                }
            }
        }
    }
    static func walk(_ v: UIView, _ w: UIWindow, _ depth: Int) {
        let name = String(describing: type(of: v)), at = v.convert(v.bounds, to: w)
        if name.contains("Tab") || name.contains("NavigationBar") && !name.contains("Content") {
            say("  view d\(depth) \(name.prefix(70)) \(at) hidden=\(v.isHidden) alpha=\(v.alpha) layer=\(v.layer.opacity) anim=\(v.layer.animationKeys() ?? []) safe=\(v.safeAreaInsets.top)")
        }
        for s in v.subviews { walk(s, w, depth + 1) }
    }
    static func tabs(_ c: UIViewController?) -> [UITabBarController] {
        guard let c else { return [] }
        return ((c as? UITabBarController).map { [$0] } ?? []) + c.children.flatMap { tabs($0) } + (c.presentedViewController.map { tabs($0) } ?? [])
    }
    static func swap(_ a: Selector, _ b: Selector) {
        guard let x = class_getInstanceMethod(UITabBarController.self, a), let y = class_getInstanceMethod(UITabBarController.self, b) else { say("no \(a)"); return }
        method_exchangeImplementations(x, y)
    }
    static func trace() -> String {
        Thread.callStackSymbols.dropFirst(2).prefix(14).map { $0.split(separator: " ", omittingEmptySubsequences: true).dropFirst(3).prefix(1).joined().prefix(90) }.joined(separator: " < ")
    }
}

extension UITabBarController {
    @objc func z_setTabBarHidden(_ hidden: Bool, animated: Bool) {
        ZBarProbe.say("setTabBarHidden(\(hidden), \(animated)) was \(isTabBarHidden) \(ObjectIdentifier(self).hashValue & 0xffffff) :: \(ZBarProbe.trace())")
        z_setTabBarHidden(hidden, animated: animated)
    }
    @objc func z_setHidden(_ hidden: Bool) {
        ZBarProbe.say("isTabBarHidden = \(hidden) was \(isTabBarHidden) \(ObjectIdentifier(self).hashValue & 0xffffff)")
        z_setHidden(hidden)
    }
    @objc func z_setMode(_ mode: UITabBarController.Mode) {
        ZBarProbe.say("mode = \(mode.rawValue) \(ObjectIdentifier(self).hashValue & 0xffffff)")
        z_setMode(mode)
    }
}
