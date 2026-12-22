// The gallery's "Friends and You" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/23-Social.jsx`: examples of the primitives in
// `DesignSystem/Social/`. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GallerySocial: View {
    var body: some View {
        GalleryFeed()
        standings
        rail
        days
        levels
    }

    private var standings: some View {
        GalleryGroup("Standings", note: "Your row is on the tracker’s tint. Mira’s leads to her profile.", on: .surface) {
            VStack(alignment: .leading, spacing: Space.s3) {
                Standings(rows: Self.rows, color: .brick, unit: "km", label: "Standings, total km").padding(.horizontal, -10)
                GalleryNote("Totals in km, from each person’s tracker for this challenge.")
            }
        }
    }

    private var rail: some View {
        GalleryGroup("Standings, compact", note: "The top three in the rail beside Home on iPad.", on: .canvas) {
            ConceptCard {
                VStack(alignment: .leading, spacing: Space.s3) {
                    HStack(spacing: Space.s3) {
                        RowIcon(icon: .trophy, color: .brick)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: "Autumn kilometres").type(.section).heading(3)
                            Text(verbatim: "Public challenge · 13 days left").type(.caption).foregroundStyle(Palette.dim)
                        }
                    }
                    Standings(rows: Array(Self.rows.prefix(3)), color: .brick, unit: "km", compact: true, label: "Top three")
                        .padding(.horizontal, -10)
                    Text(verbatim: "4.4 km to 2nd. Tonight’s run counts.").type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                }
            }
            .trackerLabel(.brick)
            .frame(maxWidth: 340)
        }
    }

    private var days: some View {
        GalleryGroup("Standings, in another colour", on: .surface) {
            Standings(
                rows: [
                    .init(id: "sl", rank: 1, name: "Sam Lee", value: "18", fraction: 1),
                    .init(id: "me", rank: 2, name: "Alex Rivera", value: "17", fraction: 0.94, isYou: true),
                    .init(id: "mo", rank: 3, name: "Mira Okafor", value: "12", fraction: 0.67),
                ], color: .mustard, unit: "days", label: "Standings, days read"
            )
            .padding(.horizontal, -10)
        }
    }

    private var levels: some View {
        GalleryGroup("LevelCard", note: "The bar is the only ink on it. One with a chevron opens the achievements.") {
            GalleryGrid(minimum: 300) {
                LevelCard(level: 9, title: "Committed", xpToNext: 340, nextLevel: 10, progress: 0.62, note: "23 days checked in")
                LevelCard(
                    level: 14, title: "Dedicated", xpToNext: 1240, nextLevel: 15, progress: 0.18, note: "12 badges",
                    target: .perform {})
                LevelCard(level: 1, title: "Sprout", xpToNext: 100, nextLevel: 2, progress: 0, note: "Log anything to start")
                LevelCard(level: 4, xpToNext: 260, progress: 0.4, target: .perform {})
            }
        }
    }

    private static let rows: [Standings.Row] = [
        .init(id: "jb", rank: 1, name: "Jonas Berg", value: "58.3", fraction: 1),
        .init(id: "mo", rank: 2, name: "Mira Okafor", value: "52.0", fraction: 0.892, target: .perform {}),
        .init(id: "me", rank: 3, name: "Alex Rivera", value: "47.6", fraction: 0.816, isYou: true),
        .init(id: "ar", rank: 4, name: "Ana Ruiz", value: "31.0", fraction: 0.532),
        .init(id: "sl", rank: 5, name: "Sam Lee", value: "22.4", fraction: 0.384),
        .init(id: "tk", rank: 6, name: "Tomas Kral", value: "9.8", fraction: 0.168),
    ]
}

/// The feed on a phone's page, on iPad's canvas, and signed out.
private struct GalleryFeed: View {
    @State private var isLiked = true
    @State private var isJonasLiked = false
    @State private var isOpen = true
    @State private var reply = ""
    @State private var thread = [FeedReply(id: "r1", name: "Sam Lee", text: "Dry at last. Same loop tomorrow?")]

    var body: some View {
        GalleryGroup(
            "FeedCard", note: "What a friend logged, each answer on its tracker’s tint; a note names its tracker. Never a score.", on: .page
        ) {
            VStack(spacing: Space.s3) {
                mira(.phone, replies: FeedReplies(count: thread.count) {})
                jonas(.phone, likes: FeedLikes(count: isJonasLiked ? 1 : 0, pressed: isJonasLiked) { isJonasLiked.toggle() })
                sam(.phone)
            }
        }
        GalleryGroup("FeedCard, a route", note: "A public route after the notes, its start ring open to the card’s surface.", on: .page) {
            jonas(.phone, likes: FeedLikes(count: 2, pressed: false) {}) { GalleryCardRoute() }
        }
        GalleryGroup("FeedCard on iPad", note: "The thread opens inside the card.", on: .canvas) {
            VStack(spacing: 14) {
                mira(.desktop, replies: FeedReplies(count: thread.count, expanded: isOpen) { isOpen.toggle() }) {
                    if isOpen {
                        FeedRepliesView(replies: thread, text: $reply, replyTo: "Mira") { words in
                            thread.append(FeedReply(id: "r\(thread.count + 1)", name: "Alex Rivera", text: words))
                            reply = ""
                        }
                    }
                }
                sam(.desktop)
            }
        }
        GalleryGroup(
            "FeedCard, signed out", note: "Likes and replies are figures, and the replies can only be read. With none there is no rule.",
            on: .canvas
        ) {
            VStack(spacing: 14) {
                FeedCard(
                    name: "Mira Okafor", nameTarget: .perform {}, meta: "Evening check-in · 20:12", items: Self.miraItems,
                    notes: Self.miraNotes, likes: .figure(count: 4), replies: .figure(count: 1), layout: .desktop
                ) { EmptyView() } thread: {
                    FeedRepliesView(readOnly: [FeedReply(id: "r1", name: "Sam Lee", text: "Dry at last. Same loop tomorrow?")])
                }
                FeedCard(
                    name: "Jonas Berg", nameTarget: .perform {}, meta: "Morning check-in · 07:40", items: Self.jonasItems,
                    likes: .figure(count: 2), replies: .figure(count: 0), layout: .desktop
                ) { EmptyView() } thread: { FeedRepliesView(readOnly: []) }
            }
        }
        GalleryGroup("FeedCard, a supporter", note: "The badge stands after the name, outside its link, on a card and in a reply.", on: .page) {
            FeedCard(
                name: "Sam Lee", nameTarget: .perform {}, meta: "Evening check-in · 19:15", items: Self.samItems,
                replies: FeedReplies(count: 1, expanded: true) {}
            ) { supporter } thread: {
                FeedRepliesView(readOnly: [
                    FeedReply(id: "r1", name: "Mira Okafor", text: "How is the book?", badge: AnyView(supporter))
                ])
            }
        }
    }

    private var supporter: some View { Chip("Supporter", tone: .badge, icon: .heart) }

    private func mira(
        _ layout: LayoutMode, replies: FeedReplies, @ViewBuilder thread: () -> some View = { EmptyView() }
    ) -> some View {
        FeedCard(
            name: "Mira Okafor", nameTarget: .perform {}, meta: "Evening check-in · 20:12", items: Self.miraItems, notes: Self.miraNotes,
            likes: FeedLikes(count: isLiked ? 3 : 2, pressed: isLiked) { isLiked.toggle() }, replies: replies,
            more: MoreMenu(
                label: "More: mute or report",
                items: [MenuItem(title: "Mute Mira", icon: .offline) {}, MenuItem(title: "Report", icon: .flag) {}]),
            layout: layout, badge: { EmptyView() }, thread: thread)
    }

    private func jonas(
        _ layout: LayoutMode, likes: FeedLikes, @ViewBuilder media: () -> some View = { EmptyView() }
    ) -> some View {
        FeedCard(
            name: "Jonas Berg", nameTarget: .perform {}, meta: "Morning check-in · 07:40", items: Self.jonasItems, likes: likes,
            replies: FeedReplies(count: 0) {}, layout: layout, media: media)
    }

    private func sam(_ layout: LayoutMode) -> some View {
        FeedCard(name: "Sam Lee", meta: "Evening check-in · 19:15", items: Self.samItems, layout: layout)
    }

    private static let miraItems = [
        FeedCardItem(id: "run", text: "Run 8.4 km", color: .brick), FeedCardItem(id: "water", text: "Water 8 of 8", color: .slate),
        FeedCardItem(id: "meditate", text: "Meditate", color: .moss), FeedCardItem(id: "reading", text: "Reading 40m", color: .plum),
    ]
    private static let miraNotes = [FeedCardNote(id: "n1", tracker: "Run", color: .brick, text: "Canal loop, finally dry.")]
    private static let jonasItems = [
        FeedCardItem(id: "run", text: "Run 12.0 km", color: .brick), FeedCardItem(id: "sleep", text: "Sleep 6h 50m", color: .grey),
        FeedCardItem(id: "stretch", text: "Stretch", color: .moss),
    ]
    private static let samItems = [
        FeedCardItem(id: "reading", text: "Reading 1h 10m", color: .mustard),
        FeedCardItem(id: "water", text: "Water 6 of 8", color: .slate),
    ]
}

/// A friend's route, made up from a formula: no real place.
private struct GalleryCardRoute: View {
    private static let route: RouteProjection? = {
        let points = (0..<140).map { i -> GeoPoint in
            let a = 2 * Double.pi * (0.08 + Double(i) / 139 * 0.84)
            return GeoPoint(lat: 0.006 * sin(2 * a) + 0.002 * sin(5 * a), lon: 0.022 * cos(a))
        }
        return WorkoutRoute.projectRoute(polyline: WorkoutRoute.encodePolyline(points), width: 160, height: 100, pad: 7)
    }()

    var body: some View {
        if let route = Self.route {
            RouteLine(
                points: route.points.map { CGPoint(x: $0.x, y: $0.y) }, start: CGPoint(x: route.start.x, y: route.start.y),
                end: CGPoint(x: route.end.x, y: route.end.y), viewBox: CGSize(width: route.width, height: route.height),
                label: "Route of the run today, 12 km", color: .brick)
        }
    }
}

#Preview("Friends and You") {
    ScrollView { VStack(spacing: Space.s7) { GallerySocial() }.padding() }
}
#endif
