#if DEBUG
import SwiftUI
import UIKit

@MainActor enum ScratchDump {
    static func write() {
        guard UserDefaults.standard.bool(forKey: "scratchdump"), let place = GalleryPlace.launch else { return }
        var out: [String] = []
        func walk(_ o: NSObject, _ depth: Int, _ under: Bool) {
            guard depth < 60 else { return }
            let isE = o.isAccessibilityElement
            if isE || !(o is UIView) {
                out.append("\(String(repeating: " ", count: depth))\(isE ? "ELEMENT" : "group")\(under ? " (under an element)" : "") label='\(o.accessibilityLabel ?? "")' value='\(o.accessibilityValue ?? "")' hidden=\(o.accessibilityElementsHidden) auto=\(o.automationElements?.count ?? -1) \(Int(o.accessibilityFrame.width))x\(Int(o.accessibilityFrame.height)) \(type(of: o))")
            }
            var kids = (o.accessibilityElements as? [NSObject]) ?? []
            if kids.isEmpty {
                let n = o.accessibilityElementCount()
                if n != NSNotFound, n > 0 { kids = (0..<n).compactMap { o.accessibilityElement(at: $0) as? NSObject } }
            }
            if kids.isEmpty, let v = o as? UIView { kids = v.subviews }
            for k in kids { walk(k, depth + 1, under || isE) }
        }
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) { for w in scene.windows { walk(w, 0, false) } }
        let name = "\(place.section.rawValue)-\(place.group ?? "")".replacing(" ", with: "_").replacing(",", with: "")
        try? out.joined(separator: "\n").write(toFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/a42-data/dump-\(name).txt", atomically: true, encoding: .utf8)
    }
}
#endif
