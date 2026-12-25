// SCRATCH: never committed.
#if DEBUG
import SwiftUI
import UIKit

private struct BareSheet: View {
    let height: CGFloat
    @State private var text = ""
    var body: some View {
        Color.clear.sheet(isPresented: .constant(true)) {
            VStack {
                Text(verbatim: "Title").background { ProbeMark(name: "head") }
                TextField("Field", text: $text)
                Spacer(minLength: 0).background { ProbeMark(name: "middle") }
                Text(verbatim: "Foot").background { ProbeMark(name: "foot") }
            }
            .padding()
            .modifier(BareLook(height: height))
        }
    }
}

private struct BareSizing: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(root.sizeThatFits(ProposedViewSize(width: Size.dialogMax, height: nil)))
    }
}

private struct BareLook: ViewModifier {
    let height: CGFloat
    func body(content: Content) -> some View {
        let v = MotionProbe.variant
        if v == 21 { content.presentationDetents([.height(height)]).presentationBackground(Palette.surface) }
        else if v == 22 { content.presentationDetents([.height(height)]).presentationCornerRadius(Radius.sheet) }
        else if v == 23 { content.presentationDetents([.height(height)]).presentationDragIndicator(.visible) }
        else if v == 24 { content.frame(maxHeight: .infinity, alignment: .top).presentationDetents([.height(height)]).presentationBackground(Palette.surface).presentationCornerRadius(Radius.sheet).presentationDragIndicator(.visible).interactiveDismissDisabled(false) }
        else if v == 25 { content.presentationDetents([.height(height)]).presentationSizing(BareSizing()) }
        else if v == 26 { content.presentationDetents([.height(height)]).interactiveDismissDisabled(false) }
        else if v == 27 { content.presentationDetents([.height(height)]).marksSheet() }
        else if v == 29 { SheetScaffold(title: "Title") { VStack { NoteInput(text: .constant(""), label: "Note", minLines: 1); content; Color.red.frame(height: height - 250) } } footer: { Text(verbatim: "Foot") } }
        else if v == 28 { SheetScaffold(title: "Title") { VStack { content; Color.red.frame(height: height - 250) } } footer: { Text(verbatim: "Foot") } }
        else { content.presentationDetents([.height(height)]) }
    }
}

struct ProbeMark: UIViewRepresentable {
    let name: String
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        MotionProbe.shared.marks[name] = view
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {}
}

@MainActor final class MotionProbe: NSObject {
    static let shared = MotionProbe()
    static let args = ProcessInfo.processInfo.arguments
    static let isOn = args.contains("-probe")
    static func number(_ flag: String) -> Int {
        args.firstIndex(of: flag).flatMap { args.indices.contains($0 + 1) ? Int(args[$0 + 1]) : nil } ?? 0
    }
    static let variant = number("-variant")
    var marks: [String: UIView] = [:]
    private var link: CADisplayLink?
    private var began = CACurrentMediaTime()
    private var last = ""
    private var keys: UIView?

    static func say(_ words: String) {
        guard isOn else { return }
        shared.note(words)
    }
    func note(_ words: String) { print(String(format: "%5.0f   ~ %@", (CACurrentMediaTime() - began) * 1000, words)); fflush(stdout) }

    static func start() {
        guard isOn else { return }
        Task { await shared.run() }
    }

    private func input(_ view: UIView) -> UIView? {
        if view is UITextField || view is UITextView { return view.isUserInteractionEnabled ? view : nil }
        for sub in view.subviews { if let found = input(sub) { return found } }
        return nil
    }

    private func run() async {
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillHideNotification, UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidShowNotification, UIResponder.keyboardDidHideNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { note in
                let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue ?? .zero
                let d = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0
                MainActor.assumeIsolated { MotionProbe.say("\(name.rawValue.replacing("UIKeyboard", with: "")) top=\(Int(frame.minY)) d=\(d)") }
            }
        }
        if Self.args.contains("-side") {
            try? await Task.sleep(for: .seconds(1))
            UIWindow.inFront?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { print("SIDE \($0)") }
        }
        let bare = Self.number("-bare")
        if bare > 0 {
            try? await Task.sleep(for: .seconds(2))
            let host = UIHostingController(rootView: BareSheet(height: CGFloat(bare)))
            host.view.backgroundColor = .clear; host.modalPresentationStyle = .overFullScreen
            UIWindow.inFront?.rootViewController?.present(host, animated: false)
        }
        var field: UIView?
        for _ in 0..<400 {
            try? await Task.sleep(for: .milliseconds(50))
            if let head = marks["head"], head.window != nil, let window = head.window, let top = sheet(of: head) {
                field = input(top)
                if field != nil { _ = window; break }
            }
        }
        guard let field, let head = marks["head"], let window = head.window else { print("NO FIELD"); exit(1) }
        let line = UIView(); line.translatesAutoresizingMaskIntoConstraints = false; line.isUserInteractionEnabled = false
        let holder = window.rootViewController!.view!; holder.addSubview(line)
        holder.keyboardLayoutGuide.usesBottomSafeArea = false
        NSLayoutConstraint.activate([line.topAnchor.constraint(equalTo: holder.keyboardLayoutGuide.topAnchor), line.heightAnchor.constraint(equalToConstant: 1), line.leadingAnchor.constraint(equalTo: holder.leadingAnchor), line.widthAnchor.constraint(equalToConstant: 1)])
        keys = line
        try? await Task.sleep(for: .milliseconds(1500))
        if Self.args.contains("-chain") { chain(from: field) }
        self.fieldView = field
        if Self.args.contains("-clips") {
            var up: UIView? = field
            while let one = up { if let scroll = one as? UIScrollView {
                watches = [scroll.layer.observe(\.bounds, options: [.old, .new]) { v, c in let o = c.oldValue!, n = c.newValue!, a = CATransaction.animationDuration(), g = CATransaction.disableActions(); MainActor.assumeIsolated { if o.size != n.size { MotionProbe.say("SCROLL layer bounds \(o) -> \(n) dur \(a) off \(g) uiview \(UIView.inheritedAnimationDuration)") } } }]
                break }; up = one.superview }
        }
        print("variant \(Self.variant) window \(Int(window.bounds.width))x\(Int(window.bounds.height)) typing already: \(field.isFirstResponder)")
        began = CACurrentMediaTime()
        link = CADisplayLink(target: self, selector: #selector(tick)); link?.add(to: .main, forMode: .common)
        if field.isFirstResponder { note("RESIGN first"); field.resignFirstResponder(); await wait(1200); last = "" }
        note("FOCUS"); field.becomeFirstResponder(); await wait(1300)
        if Self.args.contains("-big") { (field as? UITextField)?.insertText("5"); await wait(400) }
        note("RESIGN"); current()?.resignFirstResponder(); await wait(1300)
        if Self.args.contains("-return") {
            note("FOCUS 2"); current()?.becomeFirstResponder(); await wait(1000)
            note("RETURN"); if let f = current() as? UITextField { f.insertText("\n") }; await wait(1500)
        }
        link?.invalidate()
        print("END"); fflush(stdout)
        exit(0)
    }
    private var fieldView: UIView?
    private var watches: [NSKeyValueObservation] = []
    /// SwiftUI can swap the text field for another.
    private func current() -> UIView? {
        if let fieldView, fieldView.window != nil { return fieldView }
        fieldView = marks["head"].flatMap(sheet(of:)).flatMap(input)
        return fieldView
    }
    private func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }

    /// The view of the controller the sheet presents.
    private func sheet(of view: UIView) -> UIView? {
        var next: UIResponder? = view, found: UIView?
        while let one = next { if let c = one as? UIViewController, c.presentingViewController != nil, found == nil { found = c.viewIfLoaded }; next = one.next }
        return found
    }
    private func chain(from view: UIView) {
        var at: UIView? = view
        while let one = at { print("  \(type(of: one)) \(one.frame) safe=\(one.safeAreaInsets)".prefix(200)); at = one.superview }
    }
    private func frame(_ view: UIView) -> CGRect? {
        guard let window = view.window else { return nil }
        let layer = view.layer.presentation() ?? view.layer
        return layer.convert(layer.bounds, to: window.layer.presentation() ?? window.layer)
    }
    @objc private func tick(_ link: CADisplayLink) {
        guard let head = marks["head"], let host = sheet(of: head), let sheetFrame = frame(host) else { return }
        var top = sheetFrame.minY
        // The card itself, which the system moves and scales.
        var card = host; while let up = card.superview, !(up is UIWindow), up.bounds.height < (host.window?.bounds.height ?? 0) { card = up }
        if let f = frame(card) { top = f.minY }
        func rel(_ name: String) -> String {
            guard let v = marks[name], v.window != nil, let f = frame(v) else { return "  --      " }
            return String(format: "%4.0f..%-4.0f", f.minY - top, f.maxY - top)
        }
        var fieldWords = " none", drawn = "", clips = ""
        if let field = current(), let f = frame(field) {
            fieldWords = String(format: "%4.0f..%-4.0f", f.minY - top, f.maxY - top)
            var shown = f, up = field.superview, alpha: Float = 1
            while let one = up { if one.clipsToBounds || one is UIScrollView, let c = frame(one) { shown = shown.intersection(c); if Self.args.contains("-clips") { clips += String(format: " [%@ %.0f..%.0f model %.0f..%.0f anim %@", String(describing: type(of: one)).prefix(24) as CVarArg, c.minY - top, c.maxY - top, one.convert(one.bounds, to: nil).minY - top, one.convert(one.bounds, to: nil).maxY - top, (one.layer.animationKeys() ?? []).map { k in let a = one.layer.animation(forKey: k) as? CABasicAnimation; return "\(k):\(a?.fromValue ?? "")>\(a?.toValue ?? "")\(a?.isAdditive == true ? "+" : "")" }.joined(separator: ",").replacing("NSSize: ", with: "").replacing("NSPoint: ", with: "")) + ((one as? UIScrollView).map { String(format: " off %.0f inset %.0f adj %.0f", $0.contentOffset.y, $0.contentInset.bottom, $0.adjustedContentInset.bottom) } ?? "") + "]" } }; alpha *= (one.layer.presentation() ?? one.layer).opacity; up = one.superview }
            drawn = shown.isNull ? "GONE" : String(format: "%3.0f%%", 100 * shown.height / max(1, f.height)); if alpha < 1 { drawn += String(format: " a%.2f", alpha) }
        }
        let key = keys.flatMap(frame)?.minY ?? 0
        let footBottom = marks["foot"].flatMap(frame)?.maxY ?? 0
        let words = String(format: "card %4.0f h%4.0f host %4.0f h%4.0f/%4.0f safe %3.0f | head %@ | mid %@ | field %@ %@ | foot %@ | keys %4.0f foot-keys %4.0f", top, frame(card)?.height ?? 0, sheetFrame.minY - top, sheetFrame.height, host.bounds.height, host.safeAreaInsets.bottom, rel("head"), rel("middle"), fieldWords, drawn, rel("foot"), key, key - footBottom)
        if words != last { print(String(format: "%5.0f %@", (CACurrentMediaTime() - began) * 1000, words)); if !clips.isEmpty { print("        " + clips) }; last = words }
    }
}
#endif
