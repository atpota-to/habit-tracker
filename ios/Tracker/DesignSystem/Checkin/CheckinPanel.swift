// A panel of the iPad check-in's right column (docs/ios/port/
// 10-design-system.md §9.11; the web's `CheckinPanel.jsx`; DD2): "Mood, this
// week", "Your note yesterday". The screen names the column, "About Mood"
// (`A11yText.aboutLabel`).
//
//     CheckinPanel(title: "Mood, this week", note: "Average 3.3. Yesterday: Good.") { MiniLine(values: …, tone: .dark) }

import SwiftUI
import TrackerKit

struct CheckinPanel<Chart: View>: View {
    private let title: String
    private let headingLevel: Int
    private let text: String?
    private let note: String?
    private let chart: Chart

    init(
        title: String, headingLevel: Int = 2, text: String? = nil, note: String? = nil,
        @ViewBuilder chart: () -> Chart = { EmptyView() }
    ) {
        self.title = title
        self.headingLevel = headingLevel
        self.text = text
        self.note = note
        self.chart = chart()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title).type(.caption, weight: .bold).foregroundStyle(Palette.checkinDim).heading(headingLevel)
            if let text { Text(verbatim: text).type(.body, weight: .medium).padding(.top, Space.s2) }
            if Chart.self != EmptyView.self { chart.padding(.top, 14) }
            if let note {
                Text(verbatim: note).type(.caption, weight: .semibold).foregroundStyle(Palette.checkinDim).padding(.top, Space.s3)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Palette.checkinInk)
        .background(Palette.checkinRaised, in: .rounded(Radius.card))
        .surfaceTone(.checkin)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
    }
}

#Preview("CheckinPanel") {
    CheckinPanel(title: "Your note yesterday", text: "Long day, good dinner with Sam.")
        .frame(width: Size.focusColW)
        .padding()
        .background(Palette.checkinPage)
}

#Preview("CheckinPanel, dark, large text") {
    CheckinPanel(title: "Mood, this week", note: "Average 3.3. Yesterday: Good.")
        .padding()
        .background(Palette.checkinPage)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility2)
}
