import Foundation

/// Tells a double-tap of the hotkey from a hold, from the times of the key events themselves.
struct TapTracker {
    static let maxHold: TimeInterval = 0.3
    static let doubleTapWindow: TimeInterval = 0.5

    private var pressedAt: TimeInterval?
    private var lastTapAt: TimeInterval?

    mutating func pressed(at time: TimeInterval) {
        pressedAt = time
    }

    /// True when this release completes a double-tap: a short press that ends soon after another short press.
    mutating func released(at time: TimeInterval) -> Bool {
        let wasTap = pressedAt.map { time - $0 < Self.maxHold } ?? false
        pressedAt = nil
        if wasTap, let last = lastTapAt, time - last < Self.doubleTapWindow {
            lastTapAt = nil
            return true
        }
        lastTapAt = wasTap ? time : nil
        return false
    }

    mutating func reset() {
        pressedAt = nil
        lastTapAt = nil
    }
}
