// Draws the app's toasts (docs/ios/port/11-screens-home-checkin.md §2.10;
// `src/app/Toaster.jsx`): the newest at the foot, over whatever is in front.

import SwiftUI
import TrackerKit

extension View {
    /// Shows `ToastCenter`'s toasts over this view while it is the one in front.
    func toastHost(isInFront: Bool) -> some View { modifier(ToastHost(isInFront: isInFront)) }
}

struct ToastHost: ViewModifier {
    let isInFront: Bool
    @Environment(ToastCenter.self) private var center
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if isInFront, !center.toasts.isEmpty {
                VStack(spacing: Space.s2) {
                    ForEach(center.toasts) { toast in
                        ToastLine(toast: toast) { center.dismiss(toast.id) }
                            .opacity(toast.leaving ? 0 : 1)
                            .allowsHitTesting(!toast.leaving)
                            .accessibilityHidden(toast.leaving)
                    }
                }
                .padding(.horizontal, Space.gutter)
                .padding(.bottom, Size.tabbarH + Space.s2)
                .animation(reduceMotion ? nil : Motion.fade, value: center.toasts.map(\.leaving))
            }
        }
    }
}

private struct ToastLine: View {
    let toast: ToastCenter.Toast
    let close: () -> Void

    var body: some View {
        HStack(spacing: Space.s3) {
            Text(verbatim: toast.message).type(.secondary, weight: .bold).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action = toast.action {
                Button {
                    close()
                    action.perform()
                } label: {
                    Text(verbatim: action.label).type(.secondary, weight: .heavy).frame(minHeight: Size.target)
                }
                .buttonStyle(.plain)
            }
            if toast.dismissible {
                Button(action: close) { ConceptIconView(.close, size: 16).frame(width: Size.target, height: Size.target) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "Dismiss"))
            }
        }
        .foregroundStyle(Palette.onInk)
        .padding(.leading, Space.s4)
        .padding(.trailing, toast.dismissible ? 0 : Space.s4)
        .frame(maxWidth: Size.dialogMax, minHeight: Size.target)
        .background(Palette.ink, in: .rounded(Radius.card))
        .accessibilityElement(children: .contain)
    }
}
