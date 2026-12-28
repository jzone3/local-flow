import AppKit
import Combine
import Foundation

/// Transcripts and their recordings: kept only on this Mac, only while the app is running (wiped on quit and on
/// launch), and never longer than 12 hours.
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()

    @Published private(set) var entries: [HistoryEntry] = []
    let directory: URL
    private let indexURL: URL
    private var purgeTimer: Timer?
    /// File names of recordings whose transcription hasn't produced an entry yet.
    private var inFlight: Set<String> = []

    init(directory: URL = AppSettings.supportDirectory.appendingPathComponent("History", isDirectory: true)) {
        self.directory = directory
        indexURL = directory.appendingPathComponent("history.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        excludeFromBackups()
        wipe()
        purgeTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.purge() }
        for name in [NSApplication.didBecomeActiveNotification, NSWorkspace.didWakeNotification] {
            let center = name == NSWorkspace.didWakeNotification ? NSWorkspace.shared.notificationCenter : NotificationCenter.default
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.purge() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.wipe()
        }
    }

    /// Removes everything in the History folder, index included. Called on launch and on quit.
    func wipe() {
        entries = []
        inFlight = []
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        files.forEach { try? FileManager.default.removeItem(at: $0) }
    }

    /// Time Machine would otherwise keep copies of recordings long after the app deleted them.
    private func excludeFromBackups() {
        var dir = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
    }

    func audioURL(for entry: HistoryEntry) -> URL? {
        entry.audioFileName.map { directory.appendingPathComponent($0) }
    }

    /// Where a new recording goes. It counts as being transcribed, so the cleanup leaves it alone, until its entry
    /// is added or `discardRecording` drops it.
    func newAudioURL(id: UUID) -> URL {
        let url = directory.appendingPathComponent("\(id.uuidString).wav")
        inFlight.insert(url.lastPathComponent)
        return url
    }

    /// Deletes a recording that never became an entry (a cancelled file, a shortcut chord).
    func discardRecording(at url: URL) {
        inFlight.remove(url.lastPathComponent)
        try? FileManager.default.removeItem(at: url)
    }

    func add(_ entry: HistoryEntry) {
        if let url = audioURL(for: entry) {
            inFlight.remove(url.lastPathComponent)
            // The recording's 5 minutes start when its row appears, not when a long transcription began.
            try? FileManager.default.setAttributes([.modificationDate: entry.date], ofItemAtPath: url.path)
        }
        entries.insert(entry, at: 0)
        save()
    }

    /// Replaces an entry; the list stays newest-first, so a re-dated (retried) entry moves to the top.
    func update(_ entry: HistoryEntry) {
        guard entries.contains(where: { $0.id == entry.id }) else { return }
        // A retry holds the entry as it was when it started; its recording may have been deleted since.
        let existing = Set(audioFiles().map(\.url.lastPathComponent))
        guard let entry = RecordingSweep.withoutMissingRecordings([entry], existing: existing).first else { return }
        entries.removeAll { $0.id == entry.id }
        entries.insert(entry, at: entries.firstIndex { $0.date < entry.date } ?? entries.endIndex)
        save()
    }

    func remove(_ entry: HistoryEntry) {
        if let url = audioURL(for: entry) { try? FileManager.default.removeItem(at: url) }
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func clear() {
        entries = []
        save()
        deleteRecordings(olderThan: .distantFuture)
    }

    /// Drops everything older than the retention window, and the voice recording of anything older than
    /// `AppSettings.audioRetention` (the text stays; Retry goes away with the file).
    func purge(now: Date = Date(), retention: TimeInterval = AppSettings.historyRetention,
               audioRetention: TimeInterval = AppSettings.audioRetention) {
        let before = entries
        var kept: [HistoryEntry] = []
        for entry in entries {
            switch entry.fate(now: now, retention: retention, audioRetention: audioRetention) {
            case .keep: kept.append(entry)
            case .remove: break
            case .dropAudio:
                var textOnly = entry
                textOnly.audioFileName = nil
                kept.append(textOnly)
            }
        }
        entries = kept
        deleteRecordings(olderThan: now.addingTimeInterval(-audioRetention))
        if entries != before { save() }
    }

    /// Deletes the recordings no entry points at and the ones older than `cutoff`, except those still being
    /// transcribed, then takes Retry off any entry left without its recording.
    private func deleteRecordings(olderThan cutoff: Date) {
        let files = audioFiles()
        let known = Set(entries.compactMap(\.audioFileName))
        let expired = Set(RecordingSweep.expired(files.map { ($0.url.lastPathComponent, $0.modified) }, known: known,
                                                 inFlight: inFlight, cutoff: cutoff))
        for file in files where expired.contains(file.url.lastPathComponent) {
            try? FileManager.default.removeItem(at: file.url)
        }
        let existing = Set(files.map(\.url.lastPathComponent)).subtracting(expired)
        let left = RecordingSweep.withoutMissingRecordings(entries, existing: existing)
        if left != entries { entries = left }
    }

    private func audioFiles() -> [(url: URL, modified: Date?)] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return urls.filter { $0.pathExtension == "wav" }.map {
            ($0, try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: indexURL, options: [.atomic, .completeFileProtection])
    }
}
