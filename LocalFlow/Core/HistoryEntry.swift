import Foundation

struct HistoryEntry: Codable, Identifiable, Equatable {
    let id: UUID
    var date: Date
    var text: String
    var rawText: String
    var engine: String
    var durationSeconds: Double
    var audioFileName: String?
    /// Added later; entries written by older builds decode without it.
    var details: TranscriptionDetails?
    /// Set when the dictation failed: the recording is kept so it can be retried; `text` is empty.
    var error: String?
    /// File name when the entry came from a dropped/opened file rather than the microphone.
    var source: String?
    /// Set when the dictation was cancelled with Esc: only the recording is kept, to transcribe on request.
    var cancelled: Bool?

    var failed: Bool { error != nil }
}

extension HistoryEntry {
    static let cancelledMessage = "Cancelled, not transcribed."

    /// A dictation cancelled with Esc: not transcribed, but the recording stays in History (for 5 minutes) with a
    /// Transcribe button, so a stray Esc doesn't lose what was said.
    static func cancelled(id: UUID, date: Date = Date(), engine: String, duration: Double, audioFileName: String) -> HistoryEntry {
        HistoryEntry(id: id, date: date, text: "", rawText: "", engine: engine, durationSeconds: duration,
                     audioFileName: audioFileName, error: cancelledMessage, cancelled: true)
    }

    enum Fate: Equatable { case keep, dropAudio, remove }

    /// What the retention sweep does with this entry: everything goes after `retention`; after `audioRetention` the
    /// recording goes and the text stays, except a cancelled dictation, which is only its recording.
    func fate(now: Date, retention: TimeInterval, audioRetention: TimeInterval) -> Fate {
        if date < now.addingTimeInterval(-retention) { return .remove }
        guard date < now.addingTimeInterval(-audioRetention) else { return .keep }
        if cancelled == true { return .remove }
        return audioFileName == nil ? .keep : .dropAudio
    }
}

// Retry / Transcribe from History
extension HistoryEntry {
    static let nothingHeardMessage = "Didn't catch anything."

    struct RetryText: Equatable {
        var text: String
        var rawText: String
        var engine: String
        var details: TranscriptionDetails?
    }

    enum RetryEnd: Equatable {
        case transcribed(RetryText)
        case nothingHeard
        case failed(String)
        /// Esc while it ran.
        case cancelled
    }

    /// Runs one retry and says how it ended. Once the task is cancelled the answer is `.cancelled` whatever the
    /// engine did: finished anyway, or stopped with an error of its own.
    static func retryEnd(_ transcribe: () async throws -> RetryText) async -> RetryEnd {
        do {
            let result = try await transcribe()
            if Task.isCancelled { return .cancelled }
            return TextCleanup.isHallucination(result.text) ? .nothingHeard : .transcribed(result)
        } catch {
            if Task.isCancelled || error is CancellationError { return .cancelled }
            return .failed(error.localizedDescription)
        }
    }

    /// What a finished retry does to this row (nil: leave it as it is) and what it puts on the clipboard (nil:
    /// nothing). A cancelled retry changes neither, so the row keeps its recording and its Transcribe button.
    func afterRetry(_ end: RetryEnd, now: Date = Date(), friendly: (String) -> String = { $0 }) -> (entry: HistoryEntry?, clipboard: String?) {
        var updated = self
        switch end {
        case .cancelled:
            return (nil, nil)
        case .nothingHeard:
            updated.cancelled = nil
            updated.error = Self.nothingHeardMessage
            return (updated, nil)
        case .failed(let message):
            updated.cancelled = nil
            updated.error = friendly(message)
            return (updated, nil)
        case .transcribed(let result):
            updated.cancelled = nil
            updated.text = result.text
            updated.rawText = result.rawText
            updated.engine = result.engine
            updated.details = result.details
            updated.error = nil
            updated.date = now  // a retried dictation is the newest thing that happened
            return (updated, result.text)
        }
    }
}

/// Numbers the transcriptions as they start. One that ends late (cancelled with Esc, the model still winding down)
/// must not switch Esc off for the one that replaced it.
struct RunCounter {
    private var latest = 0
    mutating func begin() -> Int { latest += 1; return latest }
    func isLatest(_ run: Int) -> Bool { run == latest }
}

/// What Esc does with the audio recorded so far.
enum EscPolicy {
    /// Shorter than this is an accidental tap.
    static let minDuration: Double = 0.35

    /// True when a recording stopped by Esc is worth keeping in History: the same bar a normal dictation has to
    /// clear before it is transcribed. A shortcut chord (`keepRecording` false) never keeps anything.
    static func keepsRecording(keepRecording: Bool, listening: Bool, microphoneAllowed: Bool, duration: Double,
                               samples: [Float], sampleRate: Int = 16_000) -> Bool {
        keepRecording && listening && microphoneAllowed && isDictation(samples, duration: duration, sampleRate: sampleRate)
    }

    /// False for an accidental tap or a short press with no sound in it.
    static func isDictation(_ samples: [Float], duration: Double, sampleRate: Int = 16_000) -> Bool {
        duration > minDuration && !SpeechGate.isSilentTap(samples, sampleRate: sampleRate)
    }
}
