import Foundation
import Observation

/// Drives the countdown using a `ContinuousClock`-based async loop so the
/// displayed time never drifts, even after pauses. Pure timing only — it knows
/// nothing about SwiftData; completed intervals are handed off via `onFinish`.
@MainActor
@Observable
final class TimerEngine {
    enum Phase: Equatable { case idle, running, paused }

    private(set) var kind: SessionKind = .focus
    private(set) var phase: Phase = .idle
    private(set) var totalSeconds: Double = 25 * 60
    private(set) var remaining: Double = 25 * 60
    /// Completed focus intervals in the current cycle (drives long-break cadence).
    private(set) var focusCountInCycle: Int = 0

    var taskName: String = ""
    /// Vault task this focus interval is attributed to, if one was picked.
    var linkedTask: TaskRef?

    /// Called when an interval reaches zero. Provides a record describing it.
    var onFinish: ((FinishedInterval) -> Void)?

    struct FinishedInterval: Sendable {
        let kind: SessionKind
        let taskName: String
        let plannedSeconds: Int
        let actualSeconds: Int
        let startedAt: Date
        let completedAt: Date
        let wasCompleted: Bool
        let taskRef: TaskRef?
    }

    private let settings: Settings
    private var ticker: Task<Void, Never>?
    private var deadline: ContinuousClock.Instant?
    private var startedAt: Date?

    init(settings: Settings) {
        self.settings = settings
        configure(for: .focus, reset: true)
    }

    // MARK: Derived

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return min(1, max(0, 1 - remaining / totalSeconds))
    }

    var displaySeconds: Int { Int(ceil(remaining)) }

    var isRunning: Bool { phase == .running }

    // MARK: Controls

    func primaryAction() {
        switch phase {
        case .running: pause()
        case .idle, .paused: start()
        }
    }

    func start() {
        guard phase != .running, remaining > 0 else { return }
        if startedAt == nil { startedAt = Date() }
        deadline = ContinuousClock.now.advanced(by: .seconds(remaining))
        phase = .running
        runTicker()
    }

    func pause() {
        guard phase == .running else { return }
        sync()
        phase = .paused
        ticker?.cancel()
        ticker = nil
    }

    /// Stops the current interval. Logs an incomplete focus interval if any
    /// meaningful time elapsed, then returns to the start of the same kind.
    func stop() {
        let elapsed = totalSeconds - remaining
        if kind == .focus, elapsed >= 1, let started = startedAt {
            emit(wasCompleted: false, actualSeconds: Int(elapsed), startedAt: started)
        }
        ticker?.cancel(); ticker = nil
        configure(for: kind, reset: true)
    }

    /// Skips to the next phase without logging the current one.
    func skip() {
        ticker?.cancel(); ticker = nil
        advance(loggingCurrent: false)
    }

    // MARK: Internals

    private func runTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            let clock = ContinuousClock()
            while !Task.isCancelled {
                try? await clock.sleep(for: .milliseconds(100))
                guard let self else { return }
                let done = self.tick()
                if done { break }
            }
        }
    }

    /// Returns true when the interval has completed.
    private func tick() -> Bool {
        sync()
        if remaining <= 0 {
            complete()
            return true
        }
        return false
    }

    private func sync() {
        guard let deadline else { return }
        remaining = max(0, Double(ContinuousClock.now.duration(to: deadline).seconds))
    }

    private func complete() {
        if let started = startedAt {
            emit(wasCompleted: true, actualSeconds: Int(totalSeconds), startedAt: started)
        }
        if kind == .focus { focusCountInCycle += 1 }
        advance(loggingCurrent: false)
        if settings.autoStartNext { start() }
    }

    private func advance(loggingCurrent: Bool) {
        let next: SessionKind
        switch kind {
        case .focus:
            next = (focusCountInCycle % max(1, settings.sessionsBeforeLongBreak) == 0 && focusCountInCycle > 0)
                ? .longBreak : .shortBreak
        case .shortBreak, .longBreak:
            if kind == .longBreak { focusCountInCycle = 0 }
            next = .focus
        }
        configure(for: next, reset: true)
    }

    private func configure(for kind: SessionKind, reset: Bool) {
        self.kind = kind
        totalSeconds = Double(settings.seconds(for: kind))
        if reset {
            remaining = totalSeconds
            phase = .idle
            deadline = nil
            startedAt = nil
        }
    }

    private func emit(wasCompleted: Bool, actualSeconds: Int, startedAt: Date) {
        let interval = FinishedInterval(
            kind: kind,
            taskName: taskName.trimmingCharacters(in: .whitespacesAndNewlines),
            plannedSeconds: Int(totalSeconds),
            actualSeconds: actualSeconds,
            startedAt: startedAt,
            completedAt: Date(),
            wasCompleted: wasCompleted,
            taskRef: linkedTask
        )
        onFinish?(interval)
    }

    /// Re-reads durations from settings for the current idle kind (used when the
    /// user edits durations while not running).
    func refreshFromSettings() {
        guard phase == .idle else { return }
        configure(for: kind, reset: true)
    }
}

private extension Duration {
    var seconds: Double {
        let (s, attos) = components
        return Double(s) + Double(attos) / 1e18
    }
}
