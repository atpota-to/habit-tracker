// A workout's row in the log sheet (docs/ios/port/11-screens-home-checkin.md
// §8.4; `src/screens/log/LogBodies.jsx#WorkoutBody`): Distance and Moving time
// first, then the other columns it has on, two to a line. A moving time is
// typed as a clock or as minutes, and says why it can't be read once it is
// left or a save is tried.

import SwiftUI
import TrackerKit

struct WorkoutLogBody: View {
    let model: LogSheetViewModel
    let focus: FocusState<LogField?>.Binding
    @Environment(TrackerStore.self) private var store
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        LogRow(model: model) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ForEach(lines, id: \.first) { line in
                    HStack(alignment: .top, spacing: Space.s3) {
                        ForEach(line, id: \.self) { at in
                            cell(model.state.columns[at]).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if line.count == 1, !isWide(model.state.columns[line[0]]) { Color.clear.frame(height: 0) }
                    }
                }
                if let heartRateNote { FormNote(heartRateNote) }
            }
        }
    }

    /// The columns by place, two to a line; words, choices and a yes or no, and
    /// everything at the largest text, take the whole of one.
    private var lines: [[Int]] {
        var out: [[Int]] = [], isOpen = false
        for (at, column) in model.state.columns.enumerated() {
            if isWide(column) {
                out.append([at])
                isOpen = false
            } else if isOpen {
                out[out.count - 1].append(at)
                isOpen = false
            } else {
                out.append([at])
                isOpen = true
            }
        }
        return out
    }

    private func isWide(_ column: FieldDef) -> Bool {
        textSize.isAccessibilitySize || !(column.raw["type"] == nil || [.number, .duration].contains(column.type))
    }

    /// An edit starts from what is stored, without the heart rate this device
    /// draws on it from Apple Health.
    private var heartRateNote: String? {
        let keys = [WorkoutKey.hr, .hrMax].map(\.rawValue)
        guard let entry = model.state.entry, let tracker = model.state.uri, model.state.columns.contains(where: { keys.contains(DatasetSchema.keyText($0)) }),
              store.showsHealthHeartRate(on: entry, of: tracker) else { return nil }
        return HealthWords.heartRateNotFilled(store.healthDeviceWord)
    }

    @ViewBuilder private func cell(_ column: FieldDef) -> some View {
        if Workout.isMovingField(model.state.tracker, column.raw) {
            MovingField(model: model, key: DatasetSchema.keyText(column), focus: focus, column: column)
        } else {
            LogColumn(model: model, column: column)
        }
    }
}

private struct MovingField: View {
    @Bindable var model: LogSheetViewModel
    let key: String
    let focus: FocusState<LogField?>.Binding
    let column: FieldDef

    var body: some View {
        if let lock = model.state.locks[key] {
            ConceptField(label: "Moving time", text: .constant(model.state.heldText(column)), hint: lock, readOnly: true)
        } else {
            ConceptField(
                label: "Moving time", text: Binding { model.text(key) } set: { model.state.draft[key] = .text($0) },
                prompt: "h:mm:ss", error: model.state.movingError.isEmpty ? nil : model.state.movingError
            )
            .keyboardType(.numbersAndPunctuation)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .focused(focus, equals: .movingTime)
            .onChange(of: focus.wrappedValue) { was, _ in
                if was == .movingTime { model.state.movingLeft = true }
            }
        }
    }
}
