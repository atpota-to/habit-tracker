// Where you stand in a challenge, said aloud
// (docs/ios/port/13-screens-social-you.md §18).

public extension ChallengeStandingSnapshot {
    /// "3rd of 6 in Autumn kilometres. 47.6 km, 4.4 km to 2nd."; with no board
    /// "47.6 of 100 km in Autumn kilometres."; before it starts "Autumn
    /// kilometres starts Sunday 1 November."
    var spoken: String {
        let name = challenge.name
        if let startsLine { return "\(name) \(startsLine.prefix(1).lowercased())\(startsLine.dropFirst())." }
        guard let rank, let of else {
            return figure.isEmpty ? "There’s nothing to read in \(name) yet." : "\(figure) in \(name)."
        }
        let reading = [figure, gapLine ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        return "\(ChallengeReadings.ordinal(rank)) of \(of) in \(name)." + (reading.isEmpty ? "" : " \(reading).")
    }
}
