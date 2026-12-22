// The tracker form (docs/ios/port/05-utils-trackers.md §2.3, §3.2;
// `src/utils/trackerForm.js`): New tracker's steps, which the routes read. The
// kinds, the draft's rules and the locks join them with the form models.

import Foundation

/// `STEPS`: New tracker's steps, in order. The one-page form (`ONE_PAGE`,
/// `all`) is no step.
public enum FormStep: String, Sendable, CaseIterable { case kind, details, goal, who }
