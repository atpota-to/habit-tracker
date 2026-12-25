// A check-in's replies, and the field for one more (docs/ios/port/
// 10-design-system.md §9.10; the web's `FeedCard.jsx#FeedReplies`; DD5): at the
// foot of its card on iPad, in a sheet or on its own page on iPhone.

import SwiftUI
import TrackerKit

struct FeedReply: Identifiable {
    var id: String
    var name: String
    var initials: String?
    var text: String
    /// After the name: a supporter's heart.
    var badge: AnyView?
    /// What the badge says, read after the name.
    var badgeName: String?
    var more: MoreMenu?

    init(id: String, name: String, initials: String? = nil, text: String, badge: AnyView? = nil, badgeName: String? = nil, more: MoreMenu? = nil) {
        self.id = id
        self.name = name
        self.initials = initials
        self.text = text
        self.badge = badge
        self.badgeName = badgeName
        self.more = more
    }
}

struct FeedRepliesView: View {
    private let replies: [FeedReply]
    @Binding private var text: String
    private let fieldLabel: String
    private let sendLabel: String
    private let note: String?
    private let groupLabel: String
    private let readOnly: Bool
    private let focus: FocusState<Bool>.Binding?
    private let onSend: (String) -> Void

    /// - Parameters:
    ///   - text: What is being written. Clear it once a reply is sent.
    ///   - replyTo: Whose check-in it is: "Reply to Mira".
    ///   - fieldLabel: The field's name and prompt, where "Reply to" isn't it:
    ///     "Add a note".
    ///   - note: Under the field; `nil` for none.
    ///   - groupLabel: What VoiceOver calls the thread; empty where the section
    ///     it is in has said so ("Notes").
    ///   - focus: Puts the keyboard in the field from outside: a card's Replies,
    ///     where the thread under it is always open.
    ///   - onSend: Called with words, never with nothing but spaces.
    init(
        replies: [FeedReply], text: Binding<String>, replyTo: String? = nil, fieldLabel: String? = nil,
        sendLabel: String = DesignStrings.reply, note: String? = DesignStrings.repliesArePublic, groupLabel: String = DesignStrings.replies,
        focus: FocusState<Bool>.Binding? = nil, onSend: @escaping (String) -> Void
    ) {
        self.replies = replies
        _text = text
        self.fieldLabel = fieldLabel ?? A11yText.replyLabel(to: replyTo)
        self.sendLabel = sendLabel
        self.note = note
        self.groupLabel = groupLabel
        self.focus = focus
        self.onSend = onSend
        readOnly = false
    }

    /// The replies alone, for someone who can only read. With none it draws
    /// nothing.
    init(readOnly replies: [FeedReply], groupLabel: String = DesignStrings.replies) {
        self.replies = replies
        self.groupLabel = groupLabel
        _text = .constant("")
        fieldLabel = ""
        sendLabel = ""
        note = nil
        focus = nil
        onSend = { _ in }
        readOnly = true
    }

    var body: some View {
        if !readOnly || !replies.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(replies) { FeedReplyRow(reply: $0) }
                if !readOnly {
                    FeedReplyField(
                        text: $text, label: fieldLabel, sendLabel: sendLabel, note: note, count: replies.count, focus: focus, onSend: onSend)
                }
            }
            .foregroundStyle(Palette.ink)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: groupLabel))
        }
    }
}

private struct FeedReplyRow: View {
    let reply: FeedReply

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // One element, so a finger on the face finds the reply too.
            HStack(alignment: .top, spacing: 10) {
                Avatar(name: reply.name, initials: reply.initials, size: .s32)
                words.padding(.top, 6).frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            // Read before its dots, which start higher.
            .accessibilitySortPriority(1)
            if let more = reply.more { more.padding(.top, -6).padding(.trailing, -6) }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var words: some View {
        if let badge = reply.badge {
            // A badge is a chip, which a line of text can't hold: it stands
            // beside the name, and the words go under both.
            VStack(alignment: .leading, spacing: 0) {
                FlowLayout(spacing: 6, lineSpacing: 0) {
                    Text(verbatim: reply.name).type(.secondary, weight: .heavy)
                        .accessibilityLabel(Text(verbatim: [reply.name, reply.badgeName].compactMap(\.self).joined(separator: " · ")))
                    badge
                }
                Text(verbatim: reply.text).type(.secondary, weight: .regular)
            }
        } else {
            Text("\(Text(verbatim: reply.name).font(TypeRole.secondary.font(weight: .heavy))) \(Text(verbatim: reply.text))")
                .type(.secondary, weight: .regular)
        }
    }
}

private struct FeedReplyField: View {
    @Binding var text: String
    let label: String
    let sendLabel: String
    let note: String?
    /// How many replies are over it: one more pushes it down.
    let count: Int
    let focus: FocusState<Bool>.Binding?
    let onSend: (String) -> Void
    @FocusState private var isFocused: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            field
            if let note {
                Text(verbatim: note).type(.micro, weight: .semibold).foregroundStyle(Palette.dim)
                    .padding(.leading, Space.s1)
                    // The field's own hint says it.
                    .accessibilityHidden(true)
            }
        }
        .keptOverKeyboard(while: isFocused, at: count)
    }

    private var field: some View {
        let shape: RoundedRectangle = .rounded(Radius.field)
        // At the largest text sizes the button goes under the field.
        let arrangement = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s2))
        return arrangement {
            let wraps = WrappedPrompt.isNeeded(for: label, at: textSize)
            TextField(text: $text, prompt: wraps ? Text(verbatim: "") : prompt) { Text(verbatim: label) }
                .type(.body)
                .focused($isFocused)
                .modifier(AlsoFocused(by: focus))
                .submitLabel(.send)
                .onSubmit {
                    send()
                    isFocused = true
                }
                .frame(minHeight: Size.target)
                .accessibilityLabel(Text(verbatim: label))
                .accessibilityHint(Text(verbatim: note ?? ""))
                .modifier(WrappedPrompt(words: wraps ? label : nil, role: .body, isShown: text.isEmpty))
                // Read before the button, which starts higher.
                .accessibilitySortPriority(1)
            Button(action: send) { Text(verbatim: sendLabel) }
                .buttonStyle(FeedSendStyle())
                .disabled(isEmpty)
        }
        .accessibilityElement(children: .contain)
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(minHeight: 48)
        .background(Palette.sunken, in: shape)
        .innerRing(isFocused ? Palette.ink : Palette.lineField, width: isFocused ? 2 : 1, in: shape)
        .contentShape(shape)
        .simultaneousGesture(TapGesture().onEnded { isFocused = true })
    }

    private var isEmpty: Bool { text.allSatisfy(\.isWhitespace) }

    private var prompt: Text {
        Text(verbatim: label).font(TypeRole.body.font()).foregroundStyle(Palette.placeholder)
    }

    private func send() {
        if !isEmpty { onSend(text) }
    }
}

private struct AlsoFocused: ViewModifier {
    let by: FocusState<Bool>.Binding?

    func body(content: Content) -> some View {
        if let by { content.focused(by) } else { content }
    }
}

/// 36 points of ink, in a target of 44.
private struct FeedSendStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.segment)
        configuration.label
            .type(.secondary, weight: .heavy)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(isEnabled ? Palette.ink : Palette.fillOn, in: shape)
            .pressState(configuration.isPressed, in: shape)
            .foregroundStyle(isEnabled ? Palette.onInk : Palette.dim)
            .frame(minWidth: Size.target, minHeight: Size.target)
            .contentShape(.rect)
    }
}

#Preview("FeedRepliesView") {
    @Previewable @State var text = ""
    @Previewable @State var replies = [FeedReply(id: "1", name: "Sam Lee", text: "Dry at last. Same loop tomorrow?")]
    FeedRepliesView(replies: replies, text: $text, replyTo: "Mira") {
        replies.append(FeedReply(id: String(replies.count + 1), name: "Alex Rivera", text: $0))
        text = ""
    }
    .padding()
    .background(Palette.surface)
}

#Preview("FeedRepliesView, dark, large text") {
    FeedRepliesView(
        replies: [
            FeedReply(
                id: "1", name: "Sam Lee", text: "Dry at last. Same loop tomorrow?",
                badge: AnyView(Chip("Supporter", tone: .badge, icon: .heart)))
        ], text: .constant("Yes"), replyTo: "Mira"
    ) { _ in }
        .padding()
        .background(Palette.surface)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility2)
}
