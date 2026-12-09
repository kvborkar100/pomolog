import Foundation

/// Kind of a single pomodoro interval.
enum SessionKind: String, Codable, CaseIterable, Sendable {
    case focus
    case shortBreak
    case longBreak

    var title: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short Break"
        case .longBreak: "Long Break"
        }
    }

    var isBreak: Bool { self != .focus }
}

/// A completed (or abandoned) timer interval, persisted for history.
struct Session: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var taskName: String
    var kind: SessionKind
    var plannedSeconds: Int
    var actualSeconds: Int
    var startedAt: Date
    var completedAt: Date
    /// True when the interval ran to zero, false when stopped early.
    var wasCompleted: Bool
    /// Link to the Obsidian task this interval worked on (nil for free-text tasks).
    /// Optional so history written before the vault integration still decodes.
    var taskRef: TaskRef?

    init(
        id: UUID = UUID(),
        taskName: String,
        kind: SessionKind,
        plannedSeconds: Int,
        actualSeconds: Int,
        startedAt: Date,
        completedAt: Date,
        wasCompleted: Bool,
        taskRef: TaskRef? = nil
    ) {
        self.id = id
        self.taskName = taskName
        self.kind = kind
        self.plannedSeconds = plannedSeconds
        self.actualSeconds = actualSeconds
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.wasCompleted = wasCompleted
        self.taskRef = taskRef
    }
}
