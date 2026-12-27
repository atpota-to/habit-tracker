// The photos on an entry (docs/ios/port/11-screens-home-checkin.md §8.2, §8.3;
// `src/screens/log/JournalBody.jsx#JournalPhotos`, `LogBodies.jsx#Photos`): the
// ones it has, each kept or not, the new ones with words for anyone who can't
// see them, and Add photos, from the library or the camera. They are made
// smaller here (`ImagePrep`) and need a connection to go; the words don't.

import PhotosUI
import SwiftUI
import TrackerKit

/// A journal's photos, with the line that says how many still fit.
struct JournalPhotos: View {
    @Bindable var model: LogSheetViewModel
    @AccessibilityFocusState private var focus: LogSheetViewModel.PhotoFocus?

    var body: some View {
        let state = model.state, photos = state.photos, kept = photos.kept
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel("Photos", note: state.inSpace ? nil : "optional")
            if !kept.isEmpty || !photos.drafts.isEmpty {
                VStack(alignment: .leading, spacing: Space.s3) {
                    ForEach(kept) { photo in
                        KeptPhoto(model: model, photo: photo).accessibilityFocused($focus, equals: .kept(photo.index))
                    }
                    NewPhotos(model: model, noun: "new photo", focus: $focus)
                }
            }
            if !state.inSpace {
                AddPhotos(model: model).accessibilityFocused($focus, equals: .add)
            }
            LogHint(state.photosLine)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Photos")
    }
}

/// A form's: new ones only, on a new row.
struct FormPhotos: View {
    let model: LogSheetViewModel
    @AccessibilityFocusState private var focus: LogSheetViewModel.PhotoFocus?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            if !model.state.photos.drafts.isEmpty {
                VStack(alignment: .leading, spacing: Space.s3) {
                    NewPhotos(model: model, noun: "photo", focus: $focus)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Photos to add")
            }
            FlowLayout(spacing: Space.s2) {
                AddPhotos(model: model).accessibilityFocused($focus, equals: .add)
                LogHint(model.state.photosLine)
            }
        }
    }
}

// MARK: - The rows

/// A photo the entry already has: its picture, its words, and one button that
/// turns between Remove and Keep. Keep waits while four are going on already.
private struct KeptPhoto: View {
    @Bindable var model: LogSheetViewModel
    let photo: EntryPhotos.Kept
    @State private var address: URL?

    var body: some View {
        let waits = photo.removed && model.state.photos.isFull
        HStack(spacing: Space.s3) {
            PhotoThumb {
                RemoteImage(address.map { URLRequest(url: $0) }, side: 64) { phase in
                    if case .success(let picture) = phase { picture.resizable().scaledToFill().accessibilityIgnoresInvertColors() }
                }
            }
            .opacity(photo.removed ? 0.4 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: photo.name).type(.caption, weight: .bold).foregroundStyle(Palette.dim)
                Text(verbatim: photo.alt).type(.secondary, weight: .semibold).strikethrough(photo.removed)
                    .foregroundStyle(photo.removed ? Palette.dim : Palette.ink)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button(photo.removed ? "Keep" : "Remove") {
                // `keep` waits by itself while there is no room.
                if photo.removed { model.state.photos.keep(photo.index) } else { model.state.photos.removeKept(photo.index) }
            }
            .buttonStyle(.concept(.secondary, size: .sm, waits: waits))
            .accessibilityLabel(Text(verbatim: photo.action))
            .accessibilityHint(Text(verbatim: waits ? model.state.photosLine : ""))
        }
        .task(id: photo.image.image?.cid) { address = await model.address(of: photo) }
    }
}

/// The new ones, each with a field for its words.
private struct NewPhotos: View {
    @Bindable var model: LogSheetViewModel
    /// "new photo" on a journal, which has old ones too.
    let noun: String
    let focus: AccessibilityFocusState<LogSheetViewModel.PhotoFocus?>.Binding

    var body: some View {
        ForEach(Array(model.state.photos.drafts.enumerated()), id: \.element.id) { at, draft in
            // The field's label is over its box, so the picture and the button
            // stand on the box's foot.
            HStack(alignment: .bottom, spacing: Space.s3) {
                PhotoThumb {
                    if let picture = model.thumbnail(draft.id) {
                        Image(uiImage: picture).resizable().scaledToFill().accessibilityIgnoresInvertColors()
                    }
                }
                ConceptField(
                    label: "Describe \(noun) \(at + 1)",
                    // As it is when it is asked: letters typed fast come two or
                    // three between drawings.
                    text: Binding { model.state.photos.drafts.first { $0.id == draft.id }?.alt ?? "" }
                        set: { model.state.photos.describe(draft.id, $0) },
                    prompt: "What it shows", maxLength: Journal.limits.alt)
                IconButton(label: "Remove \(noun) \(at + 1)", icon: .close, iconSize: 18) {
                    focus.wrappedValue = model.removePhoto(draft.id)
                }
                .accessibilityFocused(focus, equals: .remove(draft.id))
            }
        }
    }
}

/// A picture's square, with a page in it until the picture comes.
private struct PhotoThumb<Picture: View>: View {
    @ViewBuilder let picture: Picture

    var body: some View {
        ZStack {
            ConceptIconView(.noteDoc, size: 20).foregroundStyle(Palette.iconDim)
            Color.clear.overlay { picture }
        }
        .frame(width: 64, height: 64)
        .background(Palette.sunken)
        .clipShape(.rounded(Radius.segment))
        .accessibilityHidden(true)
    }
}

// MARK: - Adding

/// Add photos: the library, and the camera on a device that has one. Off while
/// four are on, or with no connection.
private struct AddPhotos: View {
    let model: LogSheetViewModel
    @State private var isPicking = false
    @State private var isTaking = false
    @State private var picks: [PhotosPickerItem] = []

    var body: some View {
        Group {
            if DeviceTraits.hasCamera {
                Menu {
                    Button("Choose photos", systemImage: "photo.on.rectangle") { isPicking = true }
                    Button("Take a photo", systemImage: "camera") { isTaking = true }
                } label: {
                    Text(verbatim: model.state.photos.addLabel)
                }
                .menuStyle(.button)
            } else {
                Button(model.state.photos.addLabel) { isPicking = true }
            }
        }
        .buttonStyle(ConceptButtonFace(style: .concept(.secondary, size: .sm, icon: .plus)))
        .disabled(!model.canAddPhotos)
        .photosPicker(
            isPresented: $isPicking, selection: $picks, maxSelectionCount: max(1, model.photoRoom), selectionBehavior: .ordered,
            matching: .images, preferredItemEncoding: .compatible)
        .onChange(of: picks) {
            guard !picks.isEmpty else { return }
            model.add(picks.map { item in { try await ImagePrep.prepare(item) } })
            picks = []
        }
        .fullScreenCover(isPresented: $isTaking) {
            CameraPicker { taken in
                isTaking = false
                if let taken { model.add([{ try await ImagePrep.prepare(taken) }]) }
            }
            .ignoresSafeArea()
        }
    }
}
