import Foundation

/// Which voice recordings the History cleanup deletes, and what that leaves of the entries.
enum RecordingSweep {
    /// Recordings to delete: ones no entry points at, and ones older than `cutoff`. A recording still being
    /// transcribed (`inFlight`) has no entry yet and can be older than the cutoff when a long file finishes; it
    /// stays, or its row would arrive with a Retry button and no recording behind it.
    static func expired(_ files: [(name: String, modified: Date?)], known: Set<String>, inFlight: Set<String>,
                        cutoff: Date) -> [String] {
        files.filter { !inFlight.contains($0.name) && (!known.contains($0.name) || ($0.modified ?? .distantPast) < cutoff) }
            .map(\.name)
    }

    /// Entries after recordings were deleted: one whose recording is gone loses its Retry (the text stays), and a
    /// cancelled dictation, which is only its recording, goes with it.
    static func withoutMissingRecordings(_ entries: [HistoryEntry], existing: Set<String>) -> [HistoryEntry] {
        entries.compactMap { entry in
            guard let name = entry.audioFileName, !existing.contains(name) else { return entry }
            if entry.cancelled == true { return nil }
            var kept = entry
            kept.audioFileName = nil
            return kept
        }
    }
}
