// 03-services.md §5.4's requests, and the rest of §2.6's request shape: every
// query string here is what `@supabase/supabase-js@2.108.2` sent through a
// fake `fetch` (node 22).

import Foundation
import Testing
@testable import TrackerKit

struct PostgRESTQueryTests {
    private static let notBackfill = "backfill.is.null,backfill.eq.false"

    // MARK: §5.4's table

    @Test func globalFeedWithACursorAndBlocks() {
        let q = PostgRESTQuery("trackerapp_entry_records").select().eq("visibility", "public").or(Self.notBackfill)
            .order("indexed_at", ascending: false).limit(40)
            .not("did", "in", "(did:plc:a,did:plc:b)").lt("indexed_at", "2026-10-18T19:20:00.123456+00:00")
        #expect(q.method == .GET)
        #expect(q.queryString == "select=*&visibility=eq.public&or=%28backfill.is.null%2Cbackfill.eq.false%29&order=indexed_at.desc&limit=40&did=not.in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%29&indexed_at=lt.2026-10-18T19%3A20%3A00.123456%2B00%3A00")
    }

    @Test func followingFeed() {
        let q = PostgRESTQuery("trackerapp_entry_records").select().eq("visibility", "public").or(Self.notBackfill)
            .in("did", ["did:plc:a", "did:plc:b", "did:plc:a", "x,y"]).order("indexed_at", ascending: false).limit(40)
        #expect(q.queryString == "select=*&visibility=eq.public&or=%28backfill.is.null%2Cbackfill.eq.false%29&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%2C%22x%2Cy%22%29&order=indexed_at.desc&limit=40")
    }

    @Test func blocksBothWays() {
        let q = PostgRESTQuery("trackerapp_block_records").select("did, subject_did")
            .or("did.eq.did:plc:viewer,subject_did.eq.did:plc:viewer")
        #expect(q.queryString == "select=did%2Csubject_did&or=%28did.eq.did%3Aplc%3Aviewer%2Csubject_did.eq.did%3Aplc%3Aviewer%29")
    }

    /// As supabase-js sends `.range(2000, 2999)`.
    @Test func aPageOfALongList() {
        #expect(PostgRESTQuery("t").select("did").order("did").range(from: 2000, limit: 1000).queryString == "select=did&order=did.asc&offset=2000&limit=1000")
    }

    @Test func aRelationshipIsACountAlone() {
        let q = PostgRESTQuery("trackerapp_follow_records").select("*", count: .exact, head: true)
            .eq("did", "did:plc:viewer").eq("subject_did", "did:plc:o")
        #expect(q.method == .HEAD)
        #expect(q.count == .exact)
        #expect(q.queryString == "select=*&did=eq.did%3Aplc%3Aviewer&subject_did=eq.did%3Aplc%3Ao")
    }

    @Test func discovery() {
        let q = PostgRESTQuery("trackerapp_tracker_discovery")
            .select("uri, did, handle, kind, name, description, icon, unit, save_count, created_at, record")
            .eq("kind", "time").ilike("name", "%read%")
            .order("save_count", ascending: false).order("created_at", ascending: false).limit(60)
        #expect(q.queryString == "select=uri%2Cdid%2Chandle%2Ckind%2Cname%2Cdescription%2Cicon%2Cunit%2Csave_count%2Ccreated_at%2Crecord&kind=eq.time&name=ilike.%25read%25&order=save_count.desc%2Ccreated_at.desc&limit=60")
    }

    @Test func aLevelIsOneRowOrNone() {
        let q = PostgRESTQuery("trackerapp_levels").select("did, handle, xp, equipped_badge")
            .eq("did", "did:plc:viewer").maybeSingle()
        #expect(q.single)
        #expect(q.method == .GET)
        #expect(q.queryString == "select=did%2Chandle%2Cxp%2Cequipped_badge&did=eq.did%3Aplc%3Aviewer")
    }

    @Test func upcomingChallenges() {
        let q = PostgRESTQuery("trackerapp_challenge_records")
            .select("uri, did, handle, name, start_date, end_date, visibility, record")
            .eq("visibility", "public").gt("start_date", "2026-10-18T19:20:00.000Z").order("start_date").limit(24)
        #expect(q.queryString == "select=uri%2Cdid%2Chandle%2Cname%2Cstart_date%2Cend_date%2Cvisibility%2Crecord&visibility=eq.public&start_date=gt.2026-10-18T19%3A20%3A00.000Z&order=start_date.asc&limit=24")
    }

    // MARK: The builder's rules

    @Test func selectDropsWhitespaceOutsideQuotes() {
        let q = PostgRESTQuery("t").select("a, b , \"c d\"\n, e:f ( g )")
        #expect(q.queryString == "select=a%2Cb%2C%22c+d%22%2Ce%3Af%28g%29")
    }

    @Test func orderAndLimitKeepTheirFirstPlace() {
        let q = PostgRESTQuery("t").select().order("a", ascending: false).eq("x", "1").order("b").limit(5).limit(6)
        #expect(q.queryString == "select=*&order=a.desc%2Cb.asc&x=eq.1&limit=6")
    }

    @Test func aSecondSelectReplacesTheFirst() {
        let q = PostgRESTQuery("t").select("a", count: .exact, head: true).eq("x", "1").select("b")
        #expect(q.queryString == "select=b&x=eq.1")
        #expect(q.method == .GET)
        #expect(q.count == nil)
    }

    @Test func aFilterRepeats() {
        let q = PostgRESTQuery("t").select().gte("d", "1").lte("d", "9")
        #expect(q.queryString == "select=*&d=gte.1&d=lte.9")
    }

    @Test func inDropsRepeatsAndQuotesWhatPostgRESTReserves() {
        let q = PostgRESTQuery("t").select().in("d", ["a", "b", "a", "x,y", "(z)", "q\"r", "a b", ""])
        #expect(q.queryString == "select=*&d=in.%28a%2Cb%2C%22x%2Cy%22%2C%22%28z%29%22%2Cq%22r%2Ca+b%2C%29")
        #expect(PostgRESTQuery("t").select().in("d", []).queryString == "select=*&d=in.%28%29")
    }

    @Test func notAndOrTakeTheirTextAsItIs() {
        #expect(PostgRESTQuery("t").select().not("d", "in", "(\"a\",\"b\")").queryString
            == "select=*&d=not.in.%28%22a%22%2C%22b%22%29")
        #expect(PostgRESTQuery("t").select().or("a.eq.1,b.in.(x,y)").queryString
            == "select=*&or=%28a.eq.1%2Cb.in.%28x%2Cy%29%29")
    }

    @Test func columnsAndValuesAreFormEncoded() {
        let q = PostgRESTQuery("t").select().gt("b", "x y").eq("é", "~*('!)")
        #expect(q.queryString == "select=*&b=gt.x+y&%C3%A9=eq.%7E*%28%27%21%29")
    }

    /// C-49: only a value PostgREST would misread is quoted.
    @Test(arguments: [
        ("did:plc:a", "did:plc:a"), ("", ""), ("a b", "a b"), ("a\\b", "a\\b"),
        ("x,y", "\"x,y\""), ("(z)", "\"(z)\""), ("q\"r", "\"q\\\"r\""), ("a\\,b", "\"a\\\\,b\""),
    ])
    func quotedValues(_ value: String, _ expected: String) {
        #expect(PostgRESTQuery.quoted(value) == expected)
    }

    @Test func aQueryIsAValue() {
        let base = PostgRESTQuery("t").select()
        #expect(base.eq("a", "1") == base.eq("a", "1"))
        #expect(base.eq("a", "1") != base)
        #expect(base.queryString == "select=*")
        #expect(PostgRESTQuery("t").queryString.isEmpty)
    }
}
