// Reading the files picked for an import: `src/services/routeFiles.js`
// (`sniffFormat`, `readWorkoutFiles`) with the worker's `previewFile`
// (docs/ios/port/09-utils-workouts-routes.md §2.3, §2.4, §3.5).
//
// What replaces the web's worker (C-177): `read` is `@concurrent`, so it
// runs off the main actor whoever calls it; there is no ping, no transfer,
// no fallback on the page and no size cap, so `FileProblem.tooBig` is never
// produced. The app reads each file's bytes first (under its security
// scope) and hands them over; TrackerKit never sees a URL.
//
// Privacy: the parsed file and its points are locals of
// `WorkoutFile.previewFile`; only `WorkoutFileResult`s come back (a
// summary, a key and the stored route per workout). Nothing is logged.

import Foundation

/// A picked file read whole. nil bytes: it couldn't be read.
public struct WorkoutFileBytes: Sendable {
    public let name: String
    private let kept: Data?
    private let isPacked: Bool

    /// Packed where that is smaller: the sheet holds every file it was given
    /// until it closes, and an archive picked whole is gigabytes of GPX.
    public init(name: String, bytes: Data?) {
        self.name = name
        #if canImport(Darwin)
        if let bytes, let packed = try? (bytes as NSData).compressed(using: .lz4), packed.length < bytes.count {
            kept = packed as Data
            isPacked = true
            return
        }
        #endif
        kept = bytes
        isPacked = false
    }

    /// Unpacked anew each time.
    public var bytes: Data? {
        #if canImport(Darwin)
        if isPacked { return kept.flatMap { try? ($0 as NSData).decompressed(using: .lz4) as Data } }
        #endif
        return kept
    }
}

/// One file's answer: its workouts' previews, or why it couldn't be read.
public struct WorkoutFileResult: Sendable, Hashable {
    public enum Outcome: Sendable, Hashable {
        case workouts([WorkoutPreview])
        case problem(FileProblem)
    }

    public var name: String
    public var outcome: Outcome

    public init(name: String, outcome: Outcome) {
        self.name = name
        self.outcome = outcome
    }
}

public enum WorkoutFileReader {
    /// How many of a file's first bytes `sniffFormat` reads.
    public static let headBytes = 64

    /// What a file's first bytes say it is: `.FIT` at bytes 8 to 11 of at
    /// least 12 is FIT; else, after a UTF-8 BOM and ASCII space, tab, LF and
    /// CR, `<?xml` or `<gpx` (any case) is GPX; else its name's extension
    /// (`fit` or `gpx`, any case); else nil.
    public static func sniffFormat(_ head: some Collection<UInt8>, name: String) -> WorkoutFileFormat? {
        let h = Array(head)
        if h.count >= 12 && h[8] == 0x2E && h[9] == 0x46 && h[10] == 0x49 && h[11] == 0x54 { return .fit }
        if !h.isEmpty {
            var i = 0
            if h.count >= 3 && h[0] == 0xEF && h[1] == 0xBB && h[2] == 0xBF { i = 3 }
            while i < h.count && (h[i] == 0x20 || h[i] == 0x09 || h[i] == 0x0A || h[i] == 0x0D) { i += 1 }
            // The next five bytes as Latin-1, lowercased (only A to Z can become what is compared).
            let start = h[i..<min(i + 5, h.count)].map { $0 >= 0x41 && $0 <= 0x5A ? $0 + 0x20 : $0 }
            if start.elementsEqual("<?xml".utf8) || start.starts(with: "<gpx".utf8) { return .gpx }
        }
        // `/\.([a-z0-9]+)$/` on the lowercased name.
        let lower = Array(name.lowercased().utf8)
        guard let dot = lower.lastIndex(of: UInt8(ascii: ".")), dot + 1 < lower.count else { return nil }
        let ext = lower[(dot + 1)...]
        guard ext.allSatisfy({ ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) }) else { return nil }
        if ext.elementsEqual("fit".utf8) { return .fit }
        if ext.elementsEqual("gpx".utf8) { return .gpx }
        return nil
    }

    /// `readWorkoutFiles`: each file in the order given, off the main
    /// actor: nil bytes `damaged`, none `empty`, a format nothing names
    /// `unknown`, else the previews (FIT as bytes, GPX as UTF-8 text, a
    /// leading BOM dropped). `onFile` hears each answer as it comes. A
    /// cancelled task stops before the next file: the files read so far
    /// come back.
    @concurrent public static func read(_ files: [WorkoutFileBytes], sport: SportID?, routes: RouteVisibility?,
                                        cal: JSCalendar,
                                        onFile: (@MainActor @Sendable (Int, WorkoutFileResult) -> Void)? = nil)
        async -> [WorkoutFileResult] {
        var out: [WorkoutFileResult] = []
        out.reserveCapacity(files.count)
        for (i, file) in files.enumerated() {
            if Task.isCancelled { break }
            let result = WorkoutFileResult(name: file.name,
                                           outcome: outcome(file.bytes, name: file.name, sport: sport, routes: routes,
                                                            cal: cal))
            out.append(result)
            if let onFile { await onFile(i, result) }
        }
        return out
    }

    /// One file's answer (`sniffFile`, `readBody`, the worker's `previewFile`).
    static func outcome(_ bytes: Data?, name: String, sport: SportID?, routes: RouteVisibility?,
                        cal: JSCalendar) -> WorkoutFileResult.Outcome {
        guard let bytes else { return .problem(.damaged) }
        if bytes.isEmpty { return .problem(.empty) }
        guard let format = sniffFormat(bytes.prefix(headBytes), name: name) else { return .problem(.unknown) }
        let input: WorkoutFileInput = switch format {
        case .fit: .bytes(bytes)
        case .gpx: .text(WorkoutFile.gpxText(bytes))
        }
        switch WorkoutFile.previewFile(input, sport: sport, routes: routes, cal: cal) {
        case .success(let previews): return .workouts(previews)
        case .failure(let problem): return .problem(problem)
        }
    }
}
