// The launch arguments every screen is checked with (docs/ios/README.md A4.3):
//
//     -fixture <variant>  -route <web path>  -now <iso>
//     -social [hold|error|empty]  -spaces [off]  -pds <mode>  -offline [<s>]  -booting
//     -first-load <hold|fail>  -cold  -units <system>  -unread
//     -health <system|samples|linked|empty|limited|refused|restricted>  -glance
//     -health <history|history-limited|history-many|history-unread>
//     -fixtures <folder>
//
// each but the last three what the flag of its name is to the web's harness
// (`scripts/preview/shoot.mjs`; TrackerKit's `PreviewArguments` reads them).
// A file in `-fixtures`' folder, on the Mac a simulator runs on, is read in
// place of the app's own of that name: `ios/Tools/large-account.mjs`' account.
// The app starts at the moment asked for, on the route asked for, over an
// account and a network kept in memory: nothing leaves the device.

#if DEBUG
import Foundation
import TrackerKit

enum PreviewFixture {
    /// What this launch asks for; nil is an ordinary one.
    static let launch: PreviewWorld? = {
        do {
            guard let arguments = try PreviewArguments(launch: ProcessInfo.processInfo.arguments) else { return nil }
            return try world(arguments)
        } catch {
            // Said at once, in the words of the flag that was wrong, rather
            // than a picture of something else.
            refuse("\(error)")
        }
    }()

    /// Ends a launch that asks for what isn't there: words on stderr, not a
    /// crash. XCTest takes a crash of any app of this name for its own app's,
    /// so one here fails a test on another simulator.
    static func refuse(_ words: String) -> Never {
        FileHandle.standardError.write(Data("\(words)\n".utf8))
        exit(1)
    }

    private static let folder: URL? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-fixtures"), arguments.indices.contains(flag + 1) else { return nil }
        return URL(filePath: arguments[flag + 1], directoryHint: .isDirectory)
    }()

    static func world(_ arguments: PreviewArguments, timeZone: TimeZone = .current) throws -> PreviewWorld {
        try PreviewWorld(arguments, timeZone: timeZone) { name in
            if let folder, let data = try? Data(contentsOf: folder.appending(path: name)) { return data }
            guard let url = Bundle.main.url(forResource: name, withExtension: nil) else { throw CocoaError(.fileNoSuchFile) }
            return try Data(contentsOf: url)
        }
    }
}
#endif
