import AppKit

/// Tiny wrapper around a system sound used when an interval completes.
enum Chime {
    @MainActor
    static func play() {
        NSSound(named: "Glass")?.play()
    }
}
