// Product flags (01 §3.15, §4.1): a surface that is shelved without taking
// its code out. Keep them few. A flag that outlives its "for now" becomes a
// setting or goes.

public enum FeatureFlags {
    /// constants/features.js `SHOW_PROFILE_BANNER`: a profile's banner image
    /// is hidden for now, where it is shown and where it is edited. The
    /// banner's blob stays on the profile record, and an edit keeps it.
    public static let showProfileBanner = false

    /// Whether figures read from Apple Health may be copied into the
    /// account (25 §10.2). The web has no such flag: this is the fallback
    /// for App Review. Set to false, nothing offers copying and the gate
    /// holds every publish (`HealthFlags.shipping` reads it); figures kept
    /// on the device and saving to Apple Health go on working.
    public static let healthCopying = true
}
