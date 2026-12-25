import Foundation
import Testing
@testable import TrackerKit

@Suite struct ZScratchJSONTests {
    @Test func againstNode() throws {
        guard let path = ProcessInfo.processInfo.environment["F74_DOCS"] else { return }
        let docs = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [[Any]]
        var same = 0, refused = 0, wrong = 0
        for doc in docs {
            let text = doc[0] as! String, want = doc[1] as? String
            let got = (try? OrderedJSON.parse(Data(text.utf8)))?.stringify()
            if got.map({ JSText.utf8Equal($0, want ?? "\u{0}") }) ?? (want == nil) { if want == nil { refused += 1 } else { same += 1 } } else {
                wrong += 1
                if wrong < 10 { Issue.record("\(text.prefix(300))\nwant \(want?.prefix(300) ?? "refused")\ngot  \(got?.prefix(300) ?? "refused")") }
            }
        }
        #expect(wrong == 0)
        try "same \(same), refused \(refused), wrong \(wrong)".write(toFile: path + ".said", atomically: true, encoding: .utf8)
    }
}
