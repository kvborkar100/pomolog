import Foundation

/// Progress of a task against its pomodoro estimate (`🍅 done/estimate`).
/// Pure value logic so the ring's fill rules can be tested without UI.
struct EstimateProgress: Equatable, Sendable {
    /// Above this many pomodoros the ring becomes one continuous arc.
    static let maxSegments = 12

    let done: Int
    let estimate: Int
    /// 0...1 progress of the focus interval currently in flight (0 when none).
    let current: Double

    init?(done: Int, estimate: Int?, current: Double = 0) {
        guard let estimate, estimate > 0 else { return nil }
        self.done = max(0, done)
        self.estimate = estimate
        self.current = min(1, max(0, current))
    }

    var isComplete: Bool { done >= estimate }
    var overage: Int { max(0, done - estimate) }
    var usesSegments: Bool { estimate <= Self.maxSegments }
    var segmentCount: Int { estimate }

    /// Fill 0...1 of segment `i`: finished ones full, the next one follows the live timer.
    func fill(forSegment i: Int) -> Double {
        if i < done { return 1 }
        if i == done { return current }
        return 0
    }

    /// Overall fraction for the continuous-arc mode.
    var fraction: Double {
        let live = isComplete ? 0 : current
        return min(1, (Double(done) + live) / Double(estimate))
    }

    var label: String { "🍅 \(done)/\(estimate)" + (overage > 0 ? " +\(overage)" : "") }
}
