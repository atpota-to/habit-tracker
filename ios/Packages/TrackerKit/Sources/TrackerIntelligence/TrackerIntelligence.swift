// TrackerIntelligence: the Foundation Models features (`@Generable` types,
// tools, sessions; docs/ios/port/00-conventions.md §0 A1, §4.2). Every file's
// whole content, imports included, sits inside `#if canImport(FoundationModels)`,
// so on Linux this target compiles to an empty module.
//
// This file is the package skeleton's stub (docs/ios/README.md S0.2): SwiftPM
// rejects a target with no sources. The real files of §4.2 land with the
// Foundation Models work on a Mac.

#if canImport(FoundationModels)
import FoundationModels
#endif
