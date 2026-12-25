// An entry's photos up close (docs/ios/port/12-screens-trackers.md §8.2;
// `src/screens/tracker/journal/PhotoViewer.jsx`): one at a time with its words
// under it. Swipe, Previous and Next, or ← and → step between them; a pinch or
// two taps look closer. A step says which photo is now shown.

import SwiftUI
import TrackerKit

struct PhotoViewerSheet: View {
    let did: String
    let photos: [EntryImage]
    /// "Thursday 15 October, 20:43".
    let when: String
    @State private var state: PhotoViewerState
    @State private var width: CGFloat = 0
    /// What stands in for each photo that isn't drawn.
    @State private var waits: [Int: String] = [:]
    @FocusState private var hasKeys: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.verticalSizeClass) private var windowHeight

    init(did: String, photos: [EntryImage], index: Int, when: String) {
        self.did = did
        self.photos = photos
        self.when = when
        _state = State(initialValue: PhotoViewerState(photos: photos, index: index))
    }

    var body: some View {
        let single = state.count < 2
        SheetScaffold(title: state.title, description: when.isEmpty ? nil : when, escapeCloses: !single) {
            arrangement {
                pages
                Text(verbatim: state.caption).type(.body, weight: .medium)
                    .foregroundStyle(state.hasDescription ? Palette.ink2 : Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: isLow ? 220 : nil, alignment: .leading)
            }
            // The caption is the photo's own name, so the two are heard once, as one.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: waits[state.index] == nil ? state.label : state.waitingLabel))
            .accessibilityValue(Text(verbatim: waits[state.index] ?? ""))
            .accessibilityAddTraits(.isImage)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(1)
                case .decrement: step(-1)
                @unknown default: break
                }
            }
        } footer: {
            if single {
                Button("Close") { dismiss() }
                    .buttonStyle(.concept(.secondary, full: true))
                    .keyboardShortcut(.cancelAction)
            } else {
                Button("Previous") { step(-1) }
                    .buttonStyle(.concept(.secondary, icon: .chevronLeft, waits: state.isFirst))
                Button("Next") { step(1) }
                    .buttonStyle(.concept(.secondary, full: true, iconEnd: .chevronRight, waits: state.isLast))
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($hasKeys)
        .onAppear { hasKeys = true }
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            guard press.modifiers.isDisjoint(with: [.command, .option, .control]) else { return .ignored }
            step(press.key == .leftArrow ? -1 : 1)
            return .handled
        }
        .announces(state.said)
    }

    /// The words go beside the photo where the phone is on its side, but for the
    /// largest text, which that would break up.
    private var arrangement: AnyLayout {
        isLow && !textSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .top, spacing: Space.s4))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s3))
    }

    private var isLow: Bool { windowHeight == .compact }

    /// The sheet's title and its line, over the photo.
    private static var titleRoom: CGFloat { 112 }

    private var pages: some View {
        TabView(selection: Binding { state.index } set: { state.show($0) }) {
            ForEach(Array(photos.enumerated()), id: \.offset) { index, photo in
                PhotoPage(did: did, photo: photo, isShown: index == state.index) { waits[index] = $0 }
                    .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // One height for all, so a step never moves the buttons. On a phone's
        // side it is what the sheet's title and its buttons leave.
        .containerRelativeFrame(.vertical) { [isLow, width] visible, _ in
            isLow ? max(160, visible - Self.titleRoom) : min(520, max(220, width * 1.25))
        }
        .background(Palette.sunken)
        .clipShape(.rounded(Radius.card))
    }

    private func step(_ dir: Int) {
        withAnimation(Motion.quick.unless(reduceMotion)) { state.step(dir) }
    }
}

private struct PhotoPage: View {
    let did: String
    let photo: EntryImage
    let isShown: Bool
    /// Says what stands in for the photo, or that it is drawn (nil).
    let waits: (String?) -> Void

    var body: some View {
        StoredPhoto(did: did, image: photo) { phase in
            switch phase {
            case .shown(let picture):
                ZoomedPicture(picture: picture, isShown: isShown).onAppear { waits(nil) }
            case .loading: waiting(PhotoViewerState.loadingWords)
            case .failed: waiting(PhotoViewerState.failedWords)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func waiting(_ words: String) -> some View {
        VStack(spacing: Space.s2) {
            ConceptIconView(.noteDoc, size: 28)
            Text(verbatim: words).type(.secondary).multilineTextAlignment(.center)
        }
        .foregroundStyle(Palette.dim)
        .padding(Space.s6)
        .onAppear { waits(words) }
    }
}

/// The photo as large as its page allows, and closer with a pinch or two taps.
private struct ZoomedPicture: View {
    let picture: Image
    let isShown: Bool
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var size: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let closest: CGFloat = 4

    var body: some View {
        let shown = min(Self.closest, max(1, scale * pinch))
        picture.resizable().scaledToFit()
            .accessibilityIgnoresInvertColors()
            .scaleEffect(shown)
            .offset(held(CGSize(width: offset.width + drag.width, height: offset.height + drag.height), at: shown))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .gesture(MagnifyGesture().updating($pinch) { value, pinch, _ in pinch = value.magnification }
                .onEnded { value in
                    scale = min(Self.closest, max(1, scale * value.magnification))
                    offset = held(offset, at: scale)
                })
            .onTapGesture(count: 2) {
                withAnimation(Motion.quick.reduced(reduceMotion)) {
                    scale = scale > 1 ? 1 : 2
                    offset = .zero
                }
            }
            // Only once it is closer: a drag across a whole photo turns the page.
            .highPriorityGesture(DragGesture().updating($drag) { value, drag, _ in drag = value.translation }
                .onEnded { value in
                    offset = held(CGSize(width: offset.width + value.translation.width, height: offset.height + value.translation.height),
                                  at: scale)
                }, isEnabled: scale > 1)
            .onChange(of: isShown) {
                scale = 1
                offset = .zero
            }
    }

    /// Kept over its page.
    private func held(_ offset: CGSize, at scale: CGFloat) -> CGSize {
        let x = size.width * (scale - 1) / 2, y = size.height * (scale - 1) / 2
        return CGSize(width: min(x, max(-x, offset.width)), height: min(y, max(-y, offset.height)))
    }
}
