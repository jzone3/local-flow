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
