// Who an Atmosphere Group is for (docs/ios/port/13-screens-social-you.md
// §6.10; `GroupAdminSheets.jsx#VisibilitySheet`, `#ListingSheet`,
// `#TrackingSheet`): who sees it, who finds it and who takes part in tracking.

import SwiftUI
import TrackerKit

/// Who can see it.
struct GroupVisibilitySheet: View {
    @State private var model: AtGroupVisibilityModel

    init(_ social: SocialContext, group: String) {
        _model = State(initialValue: AtGroupVisibilityModel(social, group: group))
    }

    var body: some View {
        GroupSettingSheet(model: model, canGo: model.canSave) { await model.save() } content: {
            ChoiceGroup(legend: model.words.title, hideLegend: true, selection: Binding { model.chosen } set: { if let choice = $0 { model.pick(choice) } }) {
                ForEach(AtGroupAdmin.Visibility.allCases, id: \.self) { ChoiceCard(value: $0, title: $0.title, description: $0.subtitle) }
            }
        }
    }
}

/// Who can find it.
struct GroupListingSheet: View {
    @State private var model: AtGroupListingModel

    init(_ social: SocialContext, group: String) {
        _model = State(initialValue: AtGroupListingModel(social, group: group))
    }

    var body: some View {
        GroupSettingSheet(model: model, reading: AtGroupAdmin.listingLoading, failed: AtGroupAdmin.listingFailed, canGo: model.canSave) {
            await model.save()
        } content: {
            ChoiceGroup(legend: model.words.title, hideLegend: true, selection: Binding { model.chosen } set: { if let choice = $0 { model.pick(choice) } }) {
                ForEach(AtGroupAdmin.Listing.allCases, id: \.self) { ChoiceCard(value: $0, title: $0.title, description: $0.subtitle) }
            }
            if let note = model.note { AtGroupSmall(note).saysOnAppear(note) }
        }
    }
}

/// Who takes part in tracking.
struct GroupTrackingSheet: View {
    @State private var model: AtGroupTrackingModel

    init(_ social: SocialContext, group: String) {
        _model = State(initialValue: AtGroupTrackingModel(social, group: group))
    }

    var body: some View {
        GroupSettingSheet(model: model, reading: AtGroupAdmin.trackingLoading, canGo: model.canSave) { await model.save() } content: {
            RoleBoxes(hideLegend: true, model.boxes) { model.set($0, on: $1) }
        }
    }
}
