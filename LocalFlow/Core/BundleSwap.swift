import Foundation

enum BundleSwap {
    /// Puts `staged` where `current` is and returns where the old bundle went, for the caller to delete.
    /// Throws with `current` still in place when either rename fails.
    static func swap(current: URL, staged: URL, fileManager: FileManager = .default) throws -> URL {
        let old = current.deletingLastPathComponent().appendingPathComponent(".\(current.lastPathComponent).old")
        try? fileManager.removeItem(at: old)
        try fileManager.moveItem(at: current, to: old)
        do {
            try fileManager.moveItem(at: staged, to: current)
        } catch {
            try? fileManager.moveItem(at: old, to: current)
            throw error
        }
        return old
    }
}
