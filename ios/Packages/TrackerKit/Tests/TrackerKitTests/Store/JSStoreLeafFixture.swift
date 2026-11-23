import Foundation
import Testing
import TrackerKit

/// Reads the `js-store-leaf-*.json` fixtures: sequences of steps and what
/// the web's own toastStore.js, syncStore.js, celebrationStore.js,
/// shareStore.js and spaceStore.js did at each, written by
/// `ios/Tools/trackerkit-data/store-leaf.mjs` (Fixtures/README.md). Not a
/// suite; `SmallStoresTests`, `SharingStoreTests` and `SpaceStoreTests` run
/// every step, with `Mismatches`.
enum JSStoreLeafFixture {
    /// The folder a larger run of the same exporter was written to, when
    /// the environment names one (`store-leaf.mjs#build`). The committed
    /// files are about a hundred drawn sequences a store; this is how
    /// thousands are compared without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_STORE_LEAF_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        guard let override else { return try JSCoreFixture.load(name) }
        let url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    /// A JSON text as a value, so two texts are compared by what they say
    /// and not by the order of their keys. Nil for no text and for a text
    /// that is not JSON.
    static func json(_ text: String?) -> JSONValue? {
        text.flatMap { try? TrackerJSON.decode(Data($0.utf8)) }
    }

    // MARK: js-store-leaf-toasts

    struct Toasts: Decodable {
        var actionTTL: Int
        var sequences: [Sequence]

        struct Sequence: Decodable {
            var name: String
            var steps: [Step]
        }

        /// `do` is `push` (`message`, and what was given of `type`, `ttl`,
        /// `action` and `dismissible`; `id` is the answer and `toast` the
        /// toast as the list holds it), `hold` (`id`, `held`), `dismiss`
        /// (`id`) or `advance` (`ms`). `up` is the ids in the list after
        /// the step.
        struct Step: Decodable {
            var `do`: String
            var message: String?
            var type: String?
            /// Whether a `ttl` was given at all: null is given, and is no
            /// timer.
            var ttlGiven: Bool
            var ttl: Int?
            var action: String?
            var dismissible: Bool?
            var id: Int?
            var held: Bool?
            var ms: Int?
            var toast: Shown?
            var up: [Int]

            struct Shown: Decodable {
                var kind: String
                var dismissible: Bool
            }

            private enum CodingKeys: String, CodingKey {
                case `do`, message, type, ttl, action, dismissible, id, held, ms, toast, up
            }

            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                `do` = try container.decode(String.self, forKey: .do)
                message = try container.decodeIfPresent(String.self, forKey: .message)
                type = try container.decodeIfPresent(String.self, forKey: .type)
                ttlGiven = container.contains(.ttl)
                ttl = try container.decodeIfPresent(Int.self, forKey: .ttl)
                action = try container.decodeIfPresent(String.self, forKey: .action)
                dismissible = try container.decodeIfPresent(Bool.self, forKey: .dismissible)
                id = try container.decodeIfPresent(Int.self, forKey: .id)
                held = try container.decodeIfPresent(Bool.self, forKey: .held)
                ms = try container.decodeIfPresent(Int.self, forKey: .ms)
                toast = try container.decodeIfPresent(Shown.self, forKey: .toast)
                up = try container.decode([Int].self, forKey: .up)
            }
        }
    }

    // MARK: js-store-leaf-sync

    struct Sync: Decodable {
        var waitMs: Int
        var sequences: [Sequence]

        struct Sequence: Decodable {
            var name: String
            var steps: [Step]
        }

        /// `do` is `set` (what the patch had of `online`, `pending` and
        /// `syncing`) or `advance` (`ms`). `state` is the store after it.
        struct Step: Decodable {
            var `do`: String
            var online: Bool?
            var pending: Int?
            var syncing: Bool?
            var ms: Int?
            var state: State
        }

        struct State: Decodable, Equatable, CustomStringConvertible {
            var online: Bool
            var pending: Int
            var syncing: Bool
            var waited: Bool

            var description: String {
                "{ online: \(online), pending: \(pending), syncing: \(syncing), waited: \(waited) }"
            }
        }
    }

    // MARK: js-store-leaf-celebration

    struct Celebration: Decodable {
        /// The payloads a step and a state name by their place here.
        var payloads: [[String: String]]
        var sequences: [Sequence]

        struct Sequence: Decodable {
            var name: String
            var steps: [Step]
        }

        /// `do` is `celebrate` (`payload`; `id` is the answer), `retract`
        /// (`id`, which may be null), `clear`, `hold`, or `release` (`hold`:
        /// which of the sequence's holds, counted from 0). `state` is the
        /// store after it.
        struct Step: Decodable {
            var `do`: String
            var payload: Int?
            var id: Int?
            var hold: Int?
            var state: State
        }

        struct State: Decodable {
            var pending: Pending?
            var held: Bool
            var retracted: Int?

            struct Pending: Decodable {
                var id: Int
                var payload: Int
            }
        }
    }

    // MARK: js-store-leaf-share

    struct Share: Decodable {
        /// The accounts and trackers a step names by their place here.
        var dids: [String]
        var uris: [String]
        var sequences: [Sequence]

        /// `stored` is localStorage before the steps and `left` after them,
        /// key to text.
        struct Sequence: Decodable {
            var name: String
            var stored: [String: String]
            var steps: [Step]
            var left: [String: String]
        }

        /// `do` is `bump` (`every` as the 16 hex digits of its bits, or not
        /// given; the answer is `count` and `fire`), `has` and `fired` (the
        /// answer is `is`), `mark` or `latch`.
        struct Step: Decodable {
            var `do`: String
            var did: Int
            var uri: Int
            var every: String?
            var event: String?
            var count: Int?
            var fire: Bool?
            var `is`: Bool?
        }
    }

    // MARK: js-store-leaf-spaces

    struct Spaces: Decodable {
        var idle: State
        var rows: [Row]
        var rebinds: [Rebind]

        /// One account's cached text (`stored`, missing for none) as
        /// `initSpaces` painted it, `allSpaceUris` then, the text
        /// `writeCache` wrote from it, and whether the reset that followed
        /// was asked to forget the cache.
        struct Row: Decodable {
            var did: String
            var stored: String?
            var painted: State
            var uris: [String]
            var rewritten: String
            var forget: Bool
        }

        /// Two accounts bound one after the other with no reset between.
        struct Rebind: Decodable {
            var first: Account
            var second: Account
            var painted: State
            var uris: [String]
            var rewritten: String

            struct Account: Decodable {
                var did: String
                var stored: String?
            }
        }

        struct State: Decodable {
            var status: String
            var supported: Bool
            var reason: String?
            var personal: String?
            var groups: [Group]
            var membersBySpace: [String: [Member]]
            var labelsBySpace: [String: String?]
            var busy: Bool
            var error: String?
            var errorStatus: Int?
        }

        struct Group: Decodable {
            var uri: String
            var authority: String
            var skey: String
            var mine: Bool

            var value: SpaceStore.Group {
                SpaceStore.Group(uri: uri, authority: authority, skey: skey, mine: mine)
            }
        }

        struct Member: Decodable {
            var did: String
            var read: Bool
            var write: Bool

            var value: SpaceStore.Member {
                SpaceStore.Member(did: did, read: read, write: write)
            }
        }
    }
}
