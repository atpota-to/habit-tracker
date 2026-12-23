// What every intent and query here asks (docs/ios/port/21-appintents-siri.md
// §3.5): the app's service over its store, or `InboxIntentService` in a process
// that has none. Each process that can run an intent registers one before any
// runs, with `AppDependencyManager.shared.add(dependency:)`.

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public final class TrackerBackend: Sendable {
    public let service: any TrackerIntentService

    public init(service: any TrackerIntentService) { self.service = service }
}
#endif
