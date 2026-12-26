/// What the user decided about one number. Kept with the number in the archive.
public enum SyncMode: String, Codable, Sendable, CaseIterable {
    /// The user agreed once; new messages are fetched without asking again.
    case automatic
    /// Every backup needs a yes. This is how a new number starts.
    case ask
    /// Nothing is read from this number, whoever asks.
    case never
}
