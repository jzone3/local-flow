import AppKit
import Combine
import Foundation

/// The hold-to-talk state machine: hotkey down → record and show the bar; up → transcribe, paste, save to history.
/// Double-tap the hotkey to keep listening hands-free; the next tap stops.
@MainActor
final class DictationController: ObservableObject {
    static let shared = DictationController()

    enum State: Equatable {
        case idle
        case listening
        case transcribing
        case done
        case failed(String)

        var isActive: Bool { self == .listening || self == .transcribing }
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var lastWarning: String?
    @Published private(set) var transcribingText = "Transcribing…"
    @Published private(set) var permissionProblem: String?
    @Published private(set) var hasMicrophone = AudioRecorder.hasPermission
    @Published private(set) var hasAccessibility = HotkeyMonitor.hasAccessibility
    @Published private(set) var handsFree = false

    let recorder = AudioRecorder()
    private let settings = AppSettings.shared
    private lazy var hotkey = HotkeyMonitor(hotkey: settings.hotkey)
    private let bar = DictationBarPanel()
    private var transcription: Task<Void, Never>?
    /// The dictation being transcribed, as it would be kept if Esc cancels it now.
    private var pendingEntry: HistoryEntry?
    private var hideWork: DispatchWorkItem?
    private var showWork: DispatchWorkItem?
    private var cancellables: Set<AnyCancellable> = []
    private var accessibilityPoll: Timer?
    private var startedAt: Date?
    private var profile: CleanupProfile = .standard
    private var taps = TapTracker()
    private var ignoreNextRelease = false
    static let copiedMessage = "Copied to the clipboard."
    private static let microphoneOff = "Microphone access is off. Turn it on in System Settings → Privacy & Security → Microphone."

    var statusLine: String {
        switch state {
        case .idle: return "Hold or double-tap \(settings.hotkey.displayName) to dictate"
        case .listening: return "Listening…"
        case .transcribing: return transcribingText
        case .done: return "Pasted"
        case .failed(let message): return message
        }
    }

    func start() {
        // Off the event tap's callback: starting the mic can stall in CoreAudio, and a tap that does not return
        // promptly is disabled by the system, which took the hotkey and the menu bar item with it.
        hotkey.onPress = { [weak self] time in DispatchQueue.main.async { self?.hotkeyPressed(at: time) } }
        hotkey.onRelease = { [weak self] time in DispatchQueue.main.async { self?.hotkeyReleased(at: time) } }
        hotkey.onCancel = { [weak self] in DispatchQueue.main.async { self?.cancel() } }
        hotkey.onChord = { [weak self] in DispatchQueue.main.async { self?.hotkeyChorded() } }
        hotkey.start()
        recorder.onLost = { [weak self] in
            guard let self, state == .listening else { return }
            _ = recorder.stop()
            show(failure: "The microphone stopped responding. Try again.")
        }
        settings.$hotkey.dropFirst().sink { [weak self] key in self?.hotkey.update(hotkey: key) }.store(in: &cancellables)
        bar.attach(recorder: recorder, controller: self)
        LocalWhisper.shared.onModelLoading = { [weak self] loading in
            guard let self, state == .transcribing else { return }
            transcribingText = loading ? "Loading model…" : TranscriptionService.transcribingLabel()
        }
        refreshPermissions()
    }

    var hotkeyPaused: Bool {
        get { hotkey.isPaused }
        set { hotkey.isPaused = newValue }
    }

    func refreshPermissions() {
        hasMicrophone = AudioRecorder.hasPermission
        hasAccessibility = HotkeyMonitor.hasAccessibility
        if !HotkeyMonitor.hasAccessibility {
            permissionProblem = "Local Flow needs Accessibility access to see the hotkey and paste into other apps."
        } else if !AudioRecorder.hasPermission {
            permissionProblem = "Local Flow needs microphone access."
        } else {
            permissionProblem = nil
        }
        if hasAccessibility, !hotkey.usesEventTap { hotkey.start() }  // upgrade to the event tap once trusted
        watchForAccessibility()
    }

    /// Accessibility is granted in System Settings and macOS doesn't tell the app, so until the event tap is up,
    /// look once a second; otherwise Esc and Fn+key stay unseen until a Local Flow window happens to re-check.
    private func watchForAccessibility() {
        if hotkey.usesEventTap {
            accessibilityPoll?.invalidate()
            accessibilityPoll = nil
        } else if accessibilityPoll == nil {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                if HotkeyMonitor.hasAccessibility { self?.refreshPermissions() }
            }
            timer.tolerance = 0.2
            RunLoop.main.add(timer, forMode: .common)
            accessibilityPoll = timer
        }
    }

    /// `time` is when the key event happened, not when this runs: opening the mic blocks the main thread (over a
    /// second for Bluetooth headphones), and timing taps from here made every tap on a slow mic look like a hold.
    private func hotkeyPressed(at time: TimeInterval) {
        if handsFree {
            ignoreNextRelease = true
            endRecording()
            return
        }
        taps.pressed(at: time)
        beginRecording()
    }

    private func hotkeyReleased(at time: TimeInterval) {
        if ignoreNextRelease { ignoreNextRelease = false; return }
        if taps.released(at: time), state == .listening {
            handsFree = true
            hotkey.escapeArmed = true
            return
        }
        endRecording()
    }

    /// Fn+E, Fn+Delete and the like: the user wanted the shortcut, so drop the recording without a trace.
    private func hotkeyChorded() {
        taps.reset()
        ignoreNextRelease = false
        cancel(keepRecording: false)
    }

    private func beginRecording() {
        guard !state.isActive else { return }
        transcription?.cancel()
        hideWork?.cancel()
        guard AudioRecorder.hasPermission else {
            if AudioRecorder.isDenied {
                show(failure: Self.microphoneOff)
            } else {
                Task {
                    if await AudioRecorder.requestPermission() { self.refreshPermissions() }
                    else { self.show(failure: Self.microphoneOff) }  // "Don't Allow" on the prompt
                }
            }
            return
        }
        do {
            try recorder.start()
            startedAt = Date()
            profile = Self.targetProfile()
            state = .listening
            // A lone-modifier hotkey can turn out to be the start of a shortcut (Fn+E); wait a beat before showing
            // the bar so those don't flash it. Recording has already started, so no speech is lost.
            let delay: TimeInterval = settings.hotkey.isModifierOnly ? 0.2 : 0
            showWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self, state == .listening else { return }
                if settings.playSounds { NSSound(named: "Tink")?.play() }
                bar.show()
            }
            showWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        } catch {
            show(failure: error.localizedDescription)
        }
    }

    private func endRecording() {
        handsFree = false
        hotkey.escapeArmed = false
        guard state == .listening else { return }
        let (samples, duration) = recorder.stop()
        // An accidental tap, or a short press with no sound in it, returns nothing. Longer quiet audio still goes to
        // the model (a low input level is not silence); if it hears nothing, `isHallucination` reports "Didn't catch anything."
        guard EscPolicy.isDictation(samples, duration: duration, sampleRate: Int(AudioRecorder.sampleRate)) else {
            state = .idle
            bar.hide()
            return
        }
        if !AudioRecorder.hasPermission {
            show(failure: Self.microphoneOff)  // revoked while running: the engine delivers silence
            return
        }
        transcribingText = TranscriptionService.transcribingLabel()
        if settings.engineMode == .local, !LocalWhisper.shared.isReady(WhisperModel.active) {
            transcribingText = "Loading model…"  // the local engine confirms via onModelLoading once the context is up
        }
        state = .transcribing
        hotkey.escapeArmed = true  // Esc still cancels while the cloud round trip runs
        let entryID = UUID()
        let audioURL = HistoryStore.shared.newAudioURL(id: entryID)
        let wav = AudioRecorder.wavData(from: samples)
        try? wav.write(to: audioURL, options: [.atomic, .completeFileProtection])
        pendingEntry = Self.cancelledEntry(entryID, audioURL: audioURL, duration: duration)

        transcription = Task { [weak self] in
            guard let self else { return }
            defer {
                hotkey.escapeArmed = false
                if pendingEntry?.id == entryID { pendingEntry = nil }
            }
            do {
                let outcome = try await TranscriptionService().transcribe(samples: samples, profile: profile)
                guard !Task.isCancelled else { return }
                lastWarning = outcome.warning.map(Self.friendly)
                if TextCleanup.isHallucination(outcome.text) {
                    keepFailed(entryID, audioURL: audioURL, duration: duration, engine: outcome.engine, error: "Didn't catch anything.", details: outcome.details)
                    show(failure: "Didn't catch anything.")
                    return
                }
                HistoryStore.shared.add(HistoryEntry(id: entryID, date: Date(), text: outcome.text, rawText: outcome.rawText,
                                                     engine: outcome.engine, durationSeconds: duration, audioFileName: audioURL.lastPathComponent,
                                                     details: outcome.details))
                TextInserter.insert(outcome.text)
                if settings.playSounds { NSSound(named: "Pop")?.play() }
                if outcome.warning == nil {
                    state = .idle
                    bar.hide()
                } else {
                    state = .done
                    scheduleHide(after: 3)
                }
            } catch {
                guard !Task.isCancelled else { return }
                keepFailed(entryID, audioURL: audioURL, duration: duration, engine: settings.engineLine, error: Self.friendly(error.localizedDescription), details: nil)
                show(failure: error.localizedDescription)
            }
        }
    }

    /// A failed dictation stays in History with its recording (for 5 minutes), so it can be retried.
    private func keepFailed(_ id: UUID, audioURL: URL, duration: Double, engine: String, error: String, details: TranscriptionDetails?) {
        HistoryStore.shared.add(HistoryEntry(id: id, date: Date(), text: "", rawText: "", engine: engine, durationSeconds: duration,
                                             audioFileName: audioURL.lastPathComponent, details: details, error: error))
    }

    private static func cancelledEntry(_ id: UUID, audioURL: URL, duration: Double) -> HistoryEntry {
        .cancelled(id: id, engine: AppSettings.shared.engineLine, duration: duration, audioFileName: audioURL.lastPathComponent)
    }

    /// Transcribes a history entry's recording again (the menu's "Retry Last Dictation" and the Retry button in
    /// History). The text goes to the clipboard, not to the app in front: the cursor has long moved on.
    func retry(_ entry: HistoryEntry) {
        guard !state.isActive, let url = HistoryStore.shared.audioURL(for: entry),
              let data = try? Data(contentsOf: url), let samples = AudioRecorder.samples(fromWAV: data) else {
            show(failure: "The recording is gone.")
            return
        }
        transcribingText = TranscriptionService.transcribingLabel()
        state = .transcribing
        bar.show()
        transcription = Task { [weak self] in
            guard let self else { return }
            var updated = entry
            updated.cancelled = nil
            do {
                let outcome = try await TranscriptionService().transcribe(samples: samples, profile: .standard)
                guard !Task.isCancelled else { return }
                if TextCleanup.isHallucination(outcome.text) {
                    updated.error = "Didn't catch anything."
                    HistoryStore.shared.update(updated)
                    show(failure: "Didn't catch anything.")
                    return
                }
                updated.text = outcome.text
                updated.rawText = outcome.rawText
                updated.engine = outcome.engine
                updated.details = outcome.details
                updated.error = nil
                updated.date = Date()  // a retried dictation is the newest thing that happened
                HistoryStore.shared.update(updated)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(outcome.text, forType: .string)
                lastWarning = Self.copiedMessage
                state = .done
                scheduleHide(after: 2.5)
            } catch {
                guard !Task.isCancelled else { return }
                updated.error = Self.friendly(error.localizedDescription)
                HistoryStore.shared.update(updated)
                show(failure: error.localizedDescription)
            }
        }
    }

    var lastEntry: HistoryEntry? { HistoryStore.shared.entries.max { $0.date < $1.date } }

    // MARK: Files

    private var fileQueue: [URL] = []
    private var fileTask: Task<Void, Never>?
    /// A file is being read or transcribed (the menu offers Cancel while it is).
    @Published private(set) var fileRunning = false

    /// Audio or video files from Finder (Services, Open With), a drop on one of our windows, or the menu's
    /// "Transcribe File…". Each becomes a History entry; the text goes to the clipboard. Runs one at a time, after
    /// any dictation in progress.
    func transcribeFiles(_ urls: [URL]) {
        let accepted = urls.filter(FileAudio.isSupported)
        if accepted.isEmpty, let first = urls.first {
            show(failure: "\(first.lastPathComponent) isn't an audio or video file.")
            return
        }
        fileQueue.append(contentsOf: accepted)
        drainFileQueue()
    }

    private func drainFileQueue() {
        guard !fileRunning, !state.isActive, !fileQueue.isEmpty else { return }
        let url = fileQueue.removeFirst()
        fileRunning = true
        fileTask = Task { [weak self] in
            await self?.transcribeFile(url)
            self?.fileRunning = false
            self?.fileTask = nil
            self?.drainFileQueue()
        }
    }

    /// Stops the file in progress and forgets the ones waiting. Nothing of it is kept: no transcript, no History
    /// row, nothing on the clipboard. The local model stops within a few seconds (at its next checkpoint), so
    /// the bar says what's happening in the meantime.
    func cancelFiles() {
        fileQueue.removeAll()
        if fileRunning { transcribingText = "Cancelling…" }
        fileTask?.cancel()
    }

    private func transcribeFile(_ url: URL) async {
        transcribingText = "Reading \(url.lastPathComponent)…"
        state = .transcribing
        bar.show()
        let samples: [Float]
        do {
            samples = try await FileAudio.samples(from: url)
        } catch {
            show(failure: error.localizedDescription)
            return
        }
        guard !Task.isCancelled else { state = .idle; bar.hide(); return }
        let duration = Double(samples.count) / AudioRecorder.sampleRate
        guard duration > 0.35 else {
            show(failure: "\(url.lastPathComponent) has no sound in it.")
            return
        }
        let entryID = UUID()
        let audioURL = HistoryStore.shared.newAudioURL(id: entryID)
        try? AudioRecorder.wavData(from: samples).write(to: audioURL, options: [.atomic, .completeFileProtection])
        let name = url.lastPathComponent
        transcribingText = "Transcribing \(name)…"
        do {
            let outcome = try await TranscriptionService().transcribeLong(samples: samples, profile: .standard) { [weak self] done, total in
                guard !Task.isCancelled else { return }  // keep "Cancelling…" on the bar
                self?.transcribingText = "Transcribing \(name) · part \(done + 1) of \(total)"
            }
            if TextCleanup.isHallucination(outcome.text) {
                keepFailed(entryID, audioURL: audioURL, duration: duration, engine: outcome.engine, error: "Didn't catch anything in \(url.lastPathComponent).", details: outcome.details)
                show(failure: "Didn't catch anything in \(url.lastPathComponent).")
                return
            }
            HistoryStore.shared.add(HistoryEntry(id: entryID, date: Date(), text: outcome.text, rawText: outcome.rawText,
                                                 engine: outcome.engine, durationSeconds: duration, audioFileName: audioURL.lastPathComponent,
                                                 details: outcome.details, source: url.lastPathComponent))
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(outcome.text, forType: .string)
            lastWarning = Self.copiedMessage
            state = .done
            scheduleHide(after: 2.5)
        } catch {
            if Task.isCancelled || error is CancellationError {  // Cancel File Transcription: leave nothing behind
                HistoryStore.shared.discardRecording(at: audioURL)
                state = .idle
                bar.hide()
                return
            }
            keepFailed(entryID, audioURL: audioURL, duration: duration, engine: settings.engineLine, error: Self.friendly(error.localizedDescription), details: nil)
            show(failure: error.localizedDescription)
        }
    }

    func retryLast() {
        if let entry = lastEntry { retry(entry) }
    }

    /// Newest text that came out of a dictation or file, for when the paste got lost.
    var lastTranscription: String? {
        HistoryStore.shared.entries.filter { !$0.text.isEmpty }.max { $0.date < $1.date }?.text
    }

    func copyLastTranscription() {
        guard let text = lastTranscription else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// The app the text will land in is the one in front: Local Flow is an accessory app and never takes that spot.
    private static func targetProfile() -> CleanupProfile {
        let focused = HotkeyMonitor.hasAccessibility ? TextInserter.focusedElement() : nil
        return CleanupProfile.for(bundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
                                  focusedRole: focused?.role, focusedDescription: focused?.description)
    }

    /// Esc: nothing is transcribed or pasted, but the recording is kept in History. `keepRecording: false` drops
    /// it without a trace.
    func cancel(keepRecording: Bool = true) {
        handsFree = false
        hotkey.escapeArmed = false
        transcription?.cancel()
        if let entry = pendingEntry {  // Esc while transcribing
            pendingEntry = nil
            if keepRecording { HistoryStore.shared.add(entry) }
            else if let url = HistoryStore.shared.audioURL(for: entry) { HistoryStore.shared.discardRecording(at: url) }
        }
        if recorder.isRecording {
            let (samples, duration) = recorder.stop()
            if EscPolicy.keepsRecording(keepRecording: keepRecording, listening: state == .listening,
                                        microphoneAllowed: AudioRecorder.hasPermission, duration: duration,
                                        samples: samples, sampleRate: Int(AudioRecorder.sampleRate)) {
                let id = UUID()
                let url = HistoryStore.shared.newAudioURL(id: id)
                if (try? AudioRecorder.wavData(from: samples).write(to: url, options: [.atomic, .completeFileProtection])) != nil {
                    HistoryStore.shared.add(Self.cancelledEntry(id, audioURL: url, duration: duration))
                }
            }
        }
        state = .idle
        bar.hide()
    }

    /// Server errors arrive as raw JSON bodies; the bar shows one plain line instead.
    static func friendly(_ message: String) -> String {
        var text = message
        for pattern in ["\\{.*\\}", "<.*>"] {   // drop a JSON object or HTML block but keep the sentence around it
            text = text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression])
        }
        text = text.replacingOccurrences(of: "\\s*:\\s*\\)", with: ")", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\.\\s*\\)", with: ")", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\(\\s*\\)", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression)
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " :-\n\t"))
        if text.count < 8 { text = "Transcription failed. Check your key in Settings." }
        if text.count > 120 { text = String(text.prefix(117)) + "…" }
        return text
    }

    private func show(failure: String) {
        state = .failed(Self.friendly(failure))
        bar.show()
        scheduleHide(after: 4)
    }

    private func scheduleHide(after seconds: TimeInterval) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !state.isActive else { return }
            bar.hide()
            state = .idle
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}
