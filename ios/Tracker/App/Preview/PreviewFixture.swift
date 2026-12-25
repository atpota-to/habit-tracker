// The launch arguments every screen is checked with (docs/ios/README.md A4.3):
//
//     -fixture <variant>  -route <web path>  -now <iso>
//     -social [hold|error|empty]  -spaces [off]  -pds <mode>  -offline  -booting
//     -first-load <hold|fail>  -cold  -units <system>  -unread
//     -health <system|samples|linked|empty|limited|refused|restricted>  -glance
//
// each but the last two what the flag of its name is to the web's harness
// (`scripts/preview/shoot.mjs`; TrackerKit's `PreviewArguments` reads them).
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
            fatalError("\(error)")
        }
    }()

    static func world(_ arguments: PreviewArguments, timeZone: TimeZone = .current) throws -> PreviewWorld {
        try PreviewWorld(arguments, timeZone: timeZone) { name in
            guard let url = Bundle.main.url(forResource: name, withExtension: nil) else { throw CocoaError(.fileNoSuchFile) }
            return try Data(contentsOf: url)
        }
    }
}
#endif
