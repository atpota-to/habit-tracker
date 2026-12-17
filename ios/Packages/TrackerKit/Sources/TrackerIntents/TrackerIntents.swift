// TrackerIntents: App Intents, entities, snippets and Live Activity attributes
// (docs/ios/port/00-conventions.md §0 A1, §4.2). Every file's whole content,
// imports included, sits inside `#if canImport(AppIntents)`, so on Linux this
// target compiles to an empty module.
//
// This file is the package skeleton's stub (docs/ios/README.md S0.2): SwiftPM
// rejects a target with no sources. The real files (TrackerIntentsPackage.swift
// and the rest of §4.2) land with the intents work on a Mac.

#if canImport(AppIntents)
import AppIntents
#endif
