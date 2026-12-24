// A journal entry's photos up close (docs/ios/port/12-screens-trackers.md
// §8.2, §13; `src/screens/tracker/journal/PhotoViewer.jsx`): which photo is
// shown, and the words a step says.

import Foundation

public struct PhotoViewerState: Sendable, Hashable {
    /// Each photo's description, trimmed, `""` with none.
    public let descriptions: [String]
    public private(set) var index: Int
    /// The live line, set only by a step (opening is announced by the sheet).
    public private(set) var said = ""

    /// Opens on `index`, held to the photos there are.
    public init(photos: [EntryImage], index: Int = 0) {
        descriptions = photos.map { JSText.trim(Analytics.truthyString($0.raw["alt"]) ?? "") }
        self.index = max(0, min(index, photos.count - 1))
    }

    public var count: Int { descriptions.count }
    public var isFirst: Bool { index <= 0 }
    public var isLast: Bool { index >= count - 1 }
    /// "Photo 2 of 3".
    public var title: String { Journal.photoLabel(index, count) }

    public var hasDescription: Bool { !description.isEmpty }
    /// The line under the photo.
    public var caption: String { description.isEmpty ? "No description" : description }
    /// The photo's accessibility label once it is drawn.
    public var label: String { description.isEmpty ? "A photo with no description" : description }
    /// The same while it loads, or when it can't be shown.
    public var waitingLabel: String { description.isEmpty ? "A photo" : description }

    public static let loadingWords = "Loading the photo…"
    public static let failedWords = "This photo can’t be shown right now."

    private var description: String { descriptions.indices.contains(index) ? descriptions[index] : "" }

    /// `step(dir)`: Previous (-1) or Next (+1); nothing at an end. A step
    /// says which photo is now shown.
    public mutating func step(_ dir: Int) {
        show(Journal.stepPhoto(index, count, dir))
    }

    /// The photo swiped to, said as a step is.
    public mutating func show(_ to: Int) {
        guard to != index, descriptions.indices.contains(to) else { return }
        index = to
        said = "\(Journal.photoLabel(to, count)): \(description.isEmpty ? "no description" : description)"
    }
}
