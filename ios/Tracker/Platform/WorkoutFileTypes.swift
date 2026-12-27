// What the import sheet's picker offers (docs/ios/port/23-swiftui-xcode27.md
// §6.18): GPX and FIT files. The type never decides how a file is read:
// `WorkoutFileReader` goes by its first bytes, so one typed wrongly still reads.

import UniformTypeIdentifiers

nonisolated enum WorkoutFileTypes {
    /// Topografix's own identifier for GPX, declared in Info.plist's
    /// `UTImportedTypeDeclarations`.
    static let gpx = UTType(importedAs: "com.topografix.gpx")

    /// GPX, then whatever this device makes of each extension: another app may
    /// have declared GPX its own way, and nobody has published a type for FIT,
    /// which is then one the system makes up.
    static let allowed: [UTType] = {
        var types = [gpx]
        for fileExtension in ["gpx", "fit"] {
            if let type = UTType(filenameExtension: fileExtension), !types.contains(type) { types.append(type) }
        }
        return types
    }()
}
