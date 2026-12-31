// The sheets over a challenge's page (docs/ios/port/13-screens-social-you.md
// §7.4 to §7.7, artboard D14; `src/screens/challenge/JoinSheet.jsx`,
// `InviteSheet.jsx`, `Challenge.jsx#EditSheet` and its confirm): joining it with
// a tracker of yours or a new one, inviting people, changing it, and the two
// questions before you leave it or it goes for everyone. What each says and
// does is `JoinChallengeState`'s, `InvitePeopleState`'s, `EditChallengeState`'s
// and `ChallengePage`'s.

import SwiftUI
import TrackerKit

// MARK: - Join

struct JoinChallengeSheet: View {
    let model: ChallengePageModel
    let challenge: ChallengeRef
    @Environment(\.storeClock) private var clock
    @Environment(TrackerStore.self) private var store

    var body: some View {
        let join = model.joinModel(challenge), v = challenge.challenge, inSpace = challenge.spaceURI != nil
        let words = DateWords(locale: clock.locale, cal: clock.cal), viewer = store.unitsViewer
        let state = model.joining, busy = state?.busy == true, cards = model.joinCards(challenge), blocker = state?.blocker(cards) ?? ""
        SheetScaffold(
            title: JoinChallengeState.title(v), description: "\(Groups.ruleLine(v, words: words, cal: clock.cal, viewer: viewer)).",
            showClose: false, closeDisabled: busy
        ) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ChoiceGroup(legend: JoinChallengeState.legend, selection: choice) {
                    ForEach(join.options) { option in
                        let health = cards[option.value]
                        ChoiceCard(
                            value: option.value, title: option.title,
                            description: health?.disabledReason ?? option.description + (health?.descriptionSuffix ?? ""),
                            emoji: TrackerGlyph.emoji(for: option.tracker), color: TrackerLabels.colorIdOf(option.tracker),
                            disabled: health?.disabledReason != nil
                        ) {
                            if let box = health?.checkbox {
                                Toggle(isOn: Binding { state?.consents.contains(option.value) == true } set: { model.copiesHealth(option.value, $0) }) {
                                    CheckboxLabel(box.label, description: box.description)
                                }
                                .toggleStyle(.conceptCheckbox(top: true))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    ChoiceCard(
                        value: JoinModel.copyValue, title: join.copyTitle, description: join.copyRefusal ?? join.copyDescription,
                        disabled: join.copyRefusal != nil
                    ) {
                        if let checkin = join.checkin, join.copyRefusal == nil, state?.offersCheckin(join, inSpace: inSpace) == true {
                            Toggle(isOn: Binding { state?.ask ?? true } set: { model.addsToCheckin($0) }) {
                                CheckboxLabel(Groups.checkinWords(checkin))
                            }
                            .toggleStyle(.conceptCheckbox)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                PrivacyNote(kind: inSpace ? .space(notEncrypted: SpaceCopy.notEncrypted) : .public, size: .md, tone: .ink) {
                    Text(verbatim: Groups.joinSentence(challenge, words: words, cal: clock.cal, viewer: viewer))
                }
                .padding(.horizontal, 6)
                if !blocker.isEmpty { FormNote(blocker) }
            }
        } footer: {
            Button("Cancel") { model.sheet = nil }
                .buttonStyle(.concept(.secondary))
                .keyboardShortcut(.cancelAction)
            Button(JoinChallengeState.button) { Task { await model.join() } }
                .buttonStyle(.concept(.primary, full: true, busy: busy, busyLabel: JoinChallengeState.busyLabel, waits: !blocker.isEmpty))
                .accessibilityHint(Text(verbatim: blocker))
                .disabled(state?.isRefused(join) == true)
        }
        .onChange(of: blocker) { if !blocker.isEmpty { AccessibilityNotification.Announcement(blocker).post() } }
    }

    private var choice: Binding<String> {
        Binding { model.joining?.choice ?? JoinModel.copyValue } set: { model.choose($0) }
    }
}

// MARK: - Invite

struct InviteToChallengeSheet: View {
    let model: ChallengePageModel
    let challenge: ChallengeRef
    /// The post, which opens once this has gone.
    let write: (SharePayload) -> Void
    @ChallengePost private var post
    @FocusState private var isSearching: Bool
    @Environment(SyncStatus.self) private var sync
    @Environment(\.hardwareKeyboard) private var hasKeyboard

    var body: some View {
        if let state = model.inviting {
            let nobody = model.picker.state.chosen.isEmpty
            SheetScaffold(title: state.title(challenge.challenge), description: state.line, closeDisabled: state.busy) {
                VStack(alignment: .leading, spacing: Space.s4) {
                    PeoplePicker(label: state.pickerLabel, model: model.picker, focus: $isSearching)
                    PrivacyNote(kind: state.inSpace ? .space(notEncrypted: SpaceCopy.notEncrypted) : .public) { Text(verbatim: state.privacy) }
                        .padding(.horizontal, 6)
                }
            } footer: {
                Button("Cancel") { model.sheet = nil }
                    .buttonStyle(.concept(.secondary))
                    .keyboardShortcut(.cancelAction)
                Button(state.button) { Task { await send() } }
                    .buttonStyle(.concept(.primary, full: true, busy: state.busy, busyLabel: state.busyLabel, waits: !sync.online || nobody))
                    .accessibilityHint(Text(verbatim: sync.online && nobody ? state.pickHint : ""))
            }
            .onAppear { if hasKeyboard { isSearching = true } }
        }
    }

    private func send() async {
        switch await model.invite() {
        case .stay: break
        case .search: isSearching = true
        case .post(let mentions): if let payload = post.payload(challenge, mentions: mentions) { write(payload) }
        }
    }
}

// MARK: - Edit

struct EditChallengeSheet: View {
    let model: ChallengePageModel
    let facts: ChallengePage.Facts
    let now: Date
    @FocusState private var focus: EditField?
    /// The day in the way, for VoiceOver: a day has no keyboard.
    @AccessibilityFocusState private var heard: EditField?
    @Environment(\.storeClock) private var clock
    @Environment(\.hardwareKeyboard) private var hasKeyboard

    var body: some View {
        if let state = model.editing {
            let can = model.editModel(facts, now: now)
            SheetScaffold(title: EditChallengeState.title(facts.value), description: EditChallengeState.line, closeDisabled: state.busy) {
                VStack(alignment: .leading, spacing: Space.s4) {
                    ConceptField(label: "Name", text: text(.name), error: state.error(.name), maxLength: 200)
                        .focused($focus, equals: .name)
                    ConceptTextArea(label: "About it", note: "optional", text: text(.about), minLines: 3, maxLength: 3000)
                    day("Starts", .start, can.start, error: state.error(.start), other: state.draft.end)
                        .accessibilityFocused($heard, equals: .start)
                    day("Ends", .end, can.end, error: state.error(.end), other: state.draft.start)
                        .accessibilityFocused($heard, equals: .end)
                    if let target = can.target {
                        ConceptField(
                            label: "Target", text: text(.target),
                            hint: words(EditChallengeState.targetHint(target, hasCopy: model.copy(facts.challenge) != nil)),
                            error: state.error(.target), unit: words(target.unit), kind: .number, readOnly: !target.editable
                        )
                        .focused($focus, equals: .target)
                    }
                }
            } footer: {
                Button("Cancel") { model.sheet = nil }
                    .buttonStyle(.concept(.secondary))
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    guard let field = model.saveEdit(facts, now: now) else { return }
                    focus = field
                    heard = field
                }
                .buttonStyle(.concept(.primary, full: true, busy: state.busy, busyLabel: EditChallengeState.busyLabel))
            }
            .onAppear { if hasKeyboard { focus = .name } }
        }
    }

    private func text(_ input: EditChallengeState.Input) -> Binding<String> {
        Binding {
            guard let draft = model.editing?.draft else { return "" }
            return switch input {
            case .name: draft.name ?? ""
            case .about: draft.about ?? ""
            case .start: draft.start ?? ""
            case .end: draft.end ?? ""
            case .target: draft.target ?? ""
            }
        } set: { model.edit(input, $0) }
    }

    private func words(_ text: String) -> String? { text.isEmpty ? nil : text }

    /// A day to pick, or one that can't change any more, with its reason.
    @ViewBuilder private func day(
        _ label: String, _ input: EditChallengeState.Input, _ field: EditFieldState, error: String?, other: String?
    ) -> some View {
        let key = text(input), reason = words(field.reason)
        if field.editable {
            OptionalDateField(
                label: label, day: key, start: day(field.min) ?? day(other) ?? now, hint: reason, error: error,
                range: day(field.min).map { $0 ... Date.distantFuture })
        } else {
            ConceptField(label: label, text: .constant(day(key.wrappedValue).map(spelled) ?? "None"), hint: reason, error: error, readOnly: true)
        }
    }

    private func day(_ key: String?) -> Date? {
        Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal)).parseDayKey(key ?? "")
    }

    /// As the day's own button writes one: "1 Nov 2026".
    private func spelled(_ day: Date) -> String {
        day.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: clock.locale, calendar: clock.cal.gregorian,
                                       timeZone: clock.cal.timeZone))
    }
}

// MARK: - Leave and delete

struct LeaveChallengeSheet: View {
    @Bindable var model: ChallengePageModel
    let facts: ChallengePage.Facts

    var body: some View {
        let question = model.leaveQuestion(facts), leaving = model.leaving(facts.challenge)
        ConfirmSheet(
            title: question.ask.title, message: question.ask.message, keep: ConfirmAnswer(question.ask.keep) { model.sheet = nil },
            confirm: ConfirmAnswer(question.ask.go) { await model.leave(facts) }, busyLabel: question.ask.busy, busy: model.isConfirming,
            body: {
                if question.offersCopy {
                    Toggle(isOn: $model.dropsCopy) { CheckboxLabel(leaving.label, description: leaving.note.isEmpty ? nil : leaving.note) }
                        .toggleStyle(.conceptCheckbox)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            })
    }
}

struct DeleteChallengeSheet: View {
    let model: ChallengePageModel
    let value: ChallengeValue
    @Environment(AppRouter.self) private var router

    var body: some View {
        let ask = ChallengePage.delete(value).ask
        ConfirmSheet(
            title: ask.title, message: ask.message, keep: ConfirmAnswer(ask.keep) { model.sheet = nil },
            confirm: ConfirmAnswer(ask.go) {
                model.delete()
                router.goBack(fallback: Paths.groupsPath)
            }, busyLabel: ask.busy)
    }
}
