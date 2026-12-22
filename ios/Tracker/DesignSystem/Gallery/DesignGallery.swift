// The app's design gallery, in DEBUG builds only (docs/ios/port/
// 10-design-system.md §11; the web's `ui-gallery.html`): every token and every
// primitive, a page for each of the web's sections, with sample data and no
// store. Open it with a launch argument, straight at a section or at one of
// its groups:
//
//     -gallery tokens          -gallery "checkin/The inputs on a page"
//
// To add a primitive's examples, edit its section's own file; nothing here
// changes. A page is made of `GalleryParts`' groups.

#if DEBUG
import SwiftUI
import TrackerKit

/// The gallery's pages, in the web's order. The raw value is the launch
/// argument's word; each page is a view of its own file.
enum GallerySection: String, CaseIterable, Identifiable {
    case tokens, actions, choosing, fields, lists, overlays, data, tiles, checkin, social, shell

    var id: Self { self }

    /// The web's titles (`sections/*.jsx`).
    var title: String {
        switch self {
        case .tokens: "Tokens"
        case .actions: "Actions"
        case .choosing: "Choosing"
        case .fields: "Fields"
        case .lists: "Lists and headers"
        case .overlays: "Overlays"
        case .data: "Data display"
        case .tiles: "Tiles, ledger and rows"
        case .checkin: "Check-in"
        case .social: "Friends and You"
        case .shell: "Shell"
        }
    }

    @ViewBuilder var page: some View {
        switch self {
        case .tokens: GalleryTokens()
        case .actions: GalleryActions()
        case .choosing: GalleryChoosing()
        case .fields: GalleryFields()
        case .lists: GalleryLists()
        case .overlays: GalleryOverlays()
        case .data: GalleryData()
        case .tiles: GalleryTiles()
        case .checkin: GalleryCheckin()
        case .social: GallerySocial()
        case .shell: GalleryShell()
        }
    }
}

/// Where the gallery opens: a section, and the group on it to scroll to.
struct GalleryPlace: Hashable {
    var section: GallerySection
    var group: String?

    init(section: GallerySection, group: String? = nil) {
        self.section = section
        self.group = group
    }

    /// Reads `tokens` or `tokens/Type`; an unknown section is the first.
    init(_ words: String) {
        let parts = words.split(separator: "/", maxSplits: 1).map(String.init)
        section = parts.first.flatMap { GallerySection(rawValue: $0.lowercased()) } ?? .tokens
        group = parts.count > 1 ? parts[1] : nil
    }

    /// The `-gallery` launch argument; `nil` when the app opens as itself.
    static var launch: GalleryPlace? {
        UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)["gallery"]
            .map { GalleryPlace("\($0)") }
    }
}

struct DesignGallery: View {
    @State private var section: GallerySection?
    @State private var layout: LayoutMode?
    @State private var scheme: ColorScheme?
    private let start: GalleryPlace

    init(_ start: GalleryPlace = GalleryPlace(section: .tokens)) {
        self.start = start
        // An optional `@State` already has a value, `nil`, so setting
        // `section` here would be lost.
        _section = State(initialValue: start.section)
    }

    var body: some View {
        scratchBody.task { try? await Task.sleep(for: .seconds(8)); ScratchDump.write() }
    }

    private var scratchBody: some View {
        NavigationSplitView {
            List(GallerySection.allCases, selection: $section) { section in
                Text(verbatim: section.title).type(.row).foregroundStyle(Palette.ink)
            }
            // The chosen row is filled with the tint, and its words would be
            // white: on `ink`, unreadable in the dark theme.
            .tint(Palette.fillOn)
            .navigationTitle(Text(verbatim: "Design gallery"))
        } detail: {
            NavigationStack {
                if let section {
                    GalleryPage(section: section, group: section == start.section ? start.group : nil, layout: layout)
                        .id(section)
                        .toolbar { options }
                }
            }
        }
        .tint(Palette.ink)
        .preferredColorScheme(scheme)
    }

    @ToolbarContentBuilder private var options: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Picker(selection: $layout) {
                    Text(verbatim: "By width").tag(LayoutMode?.none)
                    Text(verbatim: "Phone").tag(LayoutMode?.some(.phone))
                    Text(verbatim: "Desktop").tag(LayoutMode?.some(.desktop))
                } label: {
                    Text(verbatim: "Layout")
                }
                Picker(selection: $scheme) {
                    Text(verbatim: "System").tag(ColorScheme?.none)
                    Text(verbatim: "Light").tag(ColorScheme?.some(.light))
                    Text(verbatim: "Dark").tag(ColorScheme?.some(.dark))
                } label: {
                    Text(verbatim: "Theme")
                }
            } label: {
                Label { Text(verbatim: "Gallery options") } icon: { Image(systemName: "slider.horizontal.3") }
            }
        }
    }
}

/// One section's page: the scroll, the page's own colour and the layout its
/// primitives are drawn for.
private struct GalleryPage: View {
    let section: GallerySection
    let group: String?
    let layout: LayoutMode?
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let layout = layout ?? (sizeClass == .regular ? .desktop : .phone)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s10) { section.page }
                    .padding(.horizontal, layout == .desktop ? Space.s8 : Space.gutter)
                    .padding(.vertical, Space.s6)
                    .frame(maxWidth: Space.contentMax, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("gallery")
            .background(layout == .desktop ? Palette.canvas : Palette.page)
            .foregroundStyle(Palette.ink)
            .environment(\.layoutMode, layout)
            .navigationTitle(Text(verbatim: section.title))
            .navigationBarTitleDisplayMode(.inline)
            .task {
                guard let group else { return }
                proxy.scrollTo(GalleryGroupID(group), anchor: .top)
            }
        }
    }
}

#Preview("Tokens") { DesignGallery() }
#Preview("Tokens, dark") { DesignGallery().preferredColorScheme(.dark) }
#endif
