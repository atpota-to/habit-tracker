// The avatars, chips and states of the gallery's "Lists and headers" page
// (docs/ios/port/10-design-system.md §11), after the web's
// `src/ui/gallery/sections/13-Lists.jsx`: Avatar, Chip, EmptyState, Skeleton
// and PrivacyNote. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryStates: View {
    var body: some View {
        avatars
        chips
        queue
        GalleryOtherChips()
        notes
        empty
        errors
        loading
    }

    private var avatars: some View {
        GalleryGroup("Avatars", note: "Initials, never coloured, or a picture; you in ink; a few in a stack.", on: .page) {
            VStack(alignment: .leading, spacing: Space.s4) {
                FlowLayout(spacing: Space.s3) {
                    Avatar(name: "Sam Lee", size: .s32, label: "Sam Lee")
                    Avatar(name: "Jonas Berg", size: .s36, label: "Jonas Berg")
                    Avatar(name: "Mira Okafor", size: .s40, label: "Mira Okafor")
                    Avatar(name: "Priya Nair", size: .s44, label: "Priya Nair")
                    Avatar(name: "Alex Rivera", size: .s60, label: "Alex Rivera")
                    Avatar(name: "Mira Okafor", size: .s76, label: "Mira Okafor")
                }
                FlowLayout(spacing: Space.s3) {
                    Avatar(name: "Alex Rivera", initials: DesignStrings.you, size: .s32, label: DesignStrings.you, tone: .ink)
                    Avatar(name: "Alex Rivera", imageURL: GalleryPicture.url, label: "Alex Rivera")
                    Avatar(name: "Ana Ruiz", imageURL: URL(filePath: "/no/such/picture.png"), label: "Ana Ruiz")
                    // Where the words that count them would be.
                    AvatarStack(names: ["Mira Okafor", "Jonas Berg", "Sam Lee"])
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: "3 people"))
                }
                GalleryNote("You, a picture, one that didn’t load, a stack")
            }
        }
    }

    private var chips: some View {
        GalleryGroup("Logged chips", note: "Only what was logged, on each tracker’s tint.", on: .surface) {
            FlowLayout(spacing: 6) {
                Chip("Run 8.4 km", color: .brick)
                Chip("Water 8 of 8", color: .slate)
                Chip("Meditate", color: .moss)
                Chip("Reading 40m", color: .plum)
                Chip("Sleep 6h 50m", color: .grey)
                Chip("Strength 2 of 3", color: .kraft)
                Chip("Garden log", color: .mustard)
            }
        }
    }

    private var queue: some View {
        GalleryGroup("Queue chips", note: "The order the check-in will ask, a dot each.", on: .checkin) {
            FlowLayout(spacing: 6) {
                ForEach(GalleryWeek.evening) { Chip($0.name, tone: .dark, color: $0.label) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: DesignStrings.heroQueue))
        }
    }

    private var notes: some View {
        GalleryGroup("Privacy notes", note: "The one privacy sentence on a screen. A space’s always ends with the same words.", on: .page) {
            VStack(alignment: .leading, spacing: Space.s4) {
                PrivacyNote(kind: .public) { Text(verbatim: "Public records on your PDS. Mood stays off your profile.") }
                PrivacyNote(kind: .offProfile, size: .md) { Text(verbatim: "Off your profile and your friends’ feeds, but still a public record.") }
                PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted), size: .md, tone: .ink) {
                    Text(verbatim: "Kept in your private space.")
                }
            }
        }
    }

    private var empty: some View {
        GalleryGroup("Empty states", note: "What is missing, what to do, one action.", on: .page) {
            VStack(spacing: Space.s4) {
                EmptyState(title: "No trackers yet", message: "Make one, or start from an idea.", icon: .notes, headingLevel: 3) {
                    Button("New tracker") {}.buttonStyle(.concept(.primary, size: .sm))
                }
                EmptyState(
                    title: "Nothing called guitarr", message: "Check the spelling, or search ideas instead.", tone: .plain,
                    headingLevel: 3)
            }
        }
    }

    private var errors: some View {
        GalleryGroup("Error and offline", note: "Ink with an icon, never red text.", on: .page) {
            VStack(spacing: Space.s4) {
                EmptyState(
                    title: "The board didn’t load", message: "Your trackers are safe on this device.", icon: .alert,
                    headingLevel: 3
                ) { Button("Try again") {}.buttonStyle(.concept(.secondary, size: .sm)) }
                EmptyState(
                    title: "You’re offline", message: "Friends’ check-ins load when you’re back online. Logging still works.",
                    icon: .offline, headingLevel: 3)
            }
        }
    }

    private var loading: some View {
        GalleryGroup("Loading", note: "The blocks hold still under Reduce Motion; VoiceOver hears one label.", on: .page) {
            LoadingRegion(label: "Loading trackers") {
                SkeletonRow()
                SkeletonRow()
                SkeletonRow(subtitle: false)
                VStack(alignment: .leading, spacing: Space.s3) {
                    SkeletonBlock(width: .share(0.4), height: 16)
                    SkeletonBlock(width: .share(0.55), height: 30, radius: 8)
                    SkeletonText()
                }
                .padding(Space.s4)
                .background(Palette.sunken, in: .rounded(Radius.card))
                .padding(.top, Space.s3)
            }
        }
    }
}

private struct GalleryOtherChips: View {
    @State private var picks = [5, 10]

    var body: some View {
        GalleryGroup("Other chips", note: "A level, a badge, a pill on a card, picks you can take away.", on: .page) {
            VStack(alignment: .leading, spacing: Space.s4) {
                FlowLayout(spacing: Space.s2) {
                    Chip("Level 14 · Dedicated", tone: .neutral, size: .sm)
                    Chip("Default", tone: .badge)
                }
                FlowLayout(lines: .spread) {
                    Text(verbatim: "Mood").type(.row)
                    Chip(DesignStrings.offYourProfile, tone: .onSolid, icon: .eyeOff)
                }
                .foregroundStyle(TrackerLabel.plum.palette.onSolid)
                .padding(Space.s4)
                .background(TrackerLabel.plum.palette.solid, in: .rounded(Radius.card))
                FlowLayout(spacing: Space.s2) {
                    ForEach(picks, id: \.self) { km in
                        RemovableChip("\(km) km") { picks.removeAll { $0 == km } }
                    }
                    Button("Add") { picks.append((picks.max() ?? 0) + 5) }
                        .buttonStyle(.concept(.outline, size: .sm, icon: .plus))
                }
                FlowLayout(spacing: Space.s2) {
                    RemovableChip("5 km", outline: true) {}
                    RemovableChip("10 km", outline: true, removeDisabled: true) {}
                }
            }
        }
    }
}

/// A picture to draw an avatar with, made here: the app's assets hold none.
private enum GalleryPicture {
    static let url: URL? = {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 160)).pngData { context in
            UIColor(TrackerLabel.slate.palette.solid).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 160))
            UIColor(TrackerLabel.mustard.palette.solid).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 20, y: 60, width: 60, height: 60))
        }
        let url = URL.temporaryDirectory.appending(path: "gallery-avatar.png")
        return (try? image.write(to: url)).map { url }
    }()
}
#endif
