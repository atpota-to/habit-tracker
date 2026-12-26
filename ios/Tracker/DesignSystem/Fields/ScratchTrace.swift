// SCRATCH: never committed.
#if DEBUG
import UIKit

@MainActor final class Trace: NSObject {
    static let on = ProcessInfo.processInfo.arguments.contains("-trace")
    static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }
    static let shared = Trace()
    static let began = CACurrentMediaTime()
    private var link: CADisplayLink?, last = "", line: UIView?
    private weak var field: UIView?
    static func say(_ words: String) { if on { print(String(format: "%7.0f %@", (CACurrentMediaTime() - began) * 1000, words)); fflush(stdout) } }
    static func anims(_ layer: CALayer) -> String { (layer.animationKeys() ?? []).map { k in let a = layer.animation(forKey: k) as? CABasicAnimation; return "\(k) \(a?.fromValue ?? "-")>\(a?.toValue ?? "-")\(a?.isAdditive == true ? "+" : "") d\(a?.duration ?? 0)" }.joined(separator: "; ").replacingOccurrences(of: "NSSize: ", with: "").replacingOccurrences(of: "NSPoint: ", with: "") }
    static func tree(_ layer: CALayer, _ depth: Int = 0, most: Int = 6) {
        say(String(repeating: "  ", count: depth + 2) + "\(type(of: layer))/\(layer.delegate.map { String(describing: type(of: $0)) } ?? "") \(layer.frame) \(layer.masksToBounds ? "clips" : "") \(anims(layer))")
        if let mask = layer.mask { say(String(repeating: "  ", count: depth + 2) + "MASK:"); tree(mask, depth + 1, most: most) }
        if most > 0 { for one in layer.sublayers ?? [] { tree(one, depth + 1, most: most - 1) } }
    }
    static func up(from view: UIView) {
        var at: CALayer? = view.layer
        while let one = at { say("  up \(one.delegate.map { String(describing: type(of: $0)) } ?? "") \(one.frame) \(one.masksToBounds ? "clips" : "") \(anims(one))"); if let mask = one.mask { say("  MASK:"); tree(mask) }; at = one.superlayer }
    }
    static func start() {
        guard on, shared.link == nil else { return }
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillHideNotification, UIResponder.keyboardDidShowNotification, UIResponder.keyboardDidHideNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                let top = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue.minY ?? 0
                MainActor.assumeIsolated { say("~ \(name.rawValue) top \(Int(top)) inherited \(UIView.inheritedAnimationDuration)") }
            }
        }
        shared.link = CADisplayLink(target: shared, selector: #selector(tick)); shared.link?.add(to: .main, forMode: .common)
    }
    private func frame(_ v: UIView) -> CGRect? {
        guard let w = v.window else { return nil }
        let l = v.layer.presentation() ?? v.layer
        return l.convert(l.bounds, to: w.layer.presentation() ?? w.layer)
    }
    @objc private func tick(_ l: CADisplayLink) {
        if let now = FirstResponder.now as? UIView, now is UITextInput { field = now }
        guard let f = field, let r = frame(f), let w = f.window else { return }
        if line == nil || line?.window !== w {
            let v = UIView(); v.isUserInteractionEnabled = false; v.translatesAutoresizingMaskIntoConstraints = false
            let h = w.rootViewController!.view!; h.addSubview(v); h.keyboardLayoutGuide.usesBottomSafeArea = false
            NSLayoutConstraint.activate([v.topAnchor.constraint(equalTo: h.keyboardLayoutGuide.topAnchor), v.heightAnchor.constraint(equalToConstant: 1), v.leadingAnchor.constraint(equalTo: h.leadingAnchor), v.widthAnchor.constraint(equalToConstant: 1)]); line = v
        }
        var shown = r, up = f.superview, alpha: Float = 1, scroll: UIScrollView?, card: UIView?
        while let one = up {
            if one.clipsToBounds, let c = frame(one) { shown = shown.intersection(c) }
            if scroll == nil, let s = one as? UIScrollView { scroll = s }
            if String(describing: type(of: one)).contains("DropShadow") { card = one }
            alpha *= (one.layer.presentation() ?? one.layer).opacity; up = one.superview
        }
        let top = card.flatMap(frame)?.minY ?? 0, key = line.flatMap(frame)?.minY ?? 0
        let clip = scroll.flatMap(frame) ?? .zero
        let words = String(format: "card %4.0f | clip %4.0f..%-4.0f off %.0f model h %.0f | field %4.0f..%-4.0f %@ | keys %4.0f clip-keys %.0f %@", top, clip.minY - top, clip.maxY - top, scroll?.layer.presentation()?.bounds.minY ?? 0, scroll?.bounds.height ?? 0, r.minY - top, r.maxY - top, shown.isNull || shown.height <= 0 ? "GONE" : String(format: "%.0f%%", 100 * shown.height / max(1, r.height)), key, key - clip.maxY, f.isFirstResponder ? "" : "(not typing)")
        if words != last { Self.say(words); last = words }
    }
}
#endif
