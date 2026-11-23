import Testing
import TrackerKit

/// `ConnectionPreview` and `SampleFields`, which unit 2e declared ahead of
/// the service that answers with them (00 §3.7), once 05's `SyntheticEntry`
/// and `SamplePath` existed. 03 gives no case for the values alone: §5.7's
/// are of `previewConnection` and `fetchSampleFields`.
///
/// K3.2 adds 03 §5.7's cases with the service itself.
@Suite struct ConnectionServiceTests {
    /// 03 §2.8.3: with no collection chosen a preview is
    /// `{ records: 0, entries: [], capped: false }`; `records` is a count,
    /// and the entries are 05's derived days.
    @Test func aPreviewIsACountItsDaysAndWhetherTheReadWasCut() {
        let none = ConnectionPreview(records: 0, entries: [], capped: false)
        #expect(none.records == 0 && none.entries.isEmpty && !none.capped)

        let days = [SyntheticEntry(date: "2026-10-12", value: 3), SyntheticEntry(date: "2026-10-13", value: 1)]
        var read = ConnectionPreview(records: 4, entries: days, capped: false)
        #expect(read.entries.map(\.rkey) == ["conn-2026-10-12", "conn-2026-10-13"])
        #expect(read != none)
        #expect(read == ConnectionPreview(records: 4, entries: days, capped: false))
        read.capped = true
        #expect(read != ConnectionPreview(records: 4, entries: days, capped: false))
        #expect(Set([none, read, none]).count == 2)
        // What 05 makes of it reads it from here.
        let summary = Connections.summarizePreview(read, ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count"]),
                                                   now: JSCoreFixture.london.make(2026, 9, 18, 20, 20), cal: JSCoreFixture.london)
        #expect(summary?.records == 4)
        #expect(summary?.capped == true)
        #expect(summary?.days == 2)
    }

    /// 03 §2.8.3: with no collection, and when the read failed, the JS
    /// answers `{ sample: null, fields: [] }`, with no `count`.
    @Test func noSampleIsNoFieldsAndNoCount() {
        let nothing = SampleFields()
        #expect(nothing.sample == nil && nothing.fields.isEmpty && nothing.count == nil)
        #expect(nothing == SampleFields(sample: nil, fields: [], count: nil))

        // A page that was read holds its first record, key order kept, its fields by path, and how many records it had.
        let record = OrderedJSON.object([.init("text", .string("Dry at last")), .init("langs", .array([.string("en")]))])
        let fields = [SamplePath(path: "langs", preview: "[1]", array: true), SamplePath(path: "text", preview: "Dry at last")]
        let page = SampleFields(sample: record, fields: fields, count: 2)
        #expect(page.sample == record)
        #expect(page.fields.map(\.path) == ["langs", "text"])
        #expect(page.count == 2)
        #expect(page != nothing)
        // An empty page is not a failed read: it has a count.
        #expect(SampleFields(count: 0) != nothing)
        // The sample's key order is part of it (05 OQ8: the condition builder lists the paths in that order).
        let turned = OrderedJSON.object([.init("langs", .array([.string("en")])), .init("text", .string("Dry at last"))])
        #expect(SampleFields(sample: turned, fields: fields, count: 2) != page)
        #expect(Set([page, nothing, page]).count == 2)
    }
}
