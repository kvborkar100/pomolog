import Foundation
import Observation

/// All focus sessions that belong to one task.
struct TaskGroup: Identifiable, Equatable, Sendable {
    let id: String
    /// Most recent title seen for the task.
    let title: String
    /// Most recent vault ref (nil for free-text groups).
    let ref: TaskRef?
    /// Newest first.
    let sessions: [Session]

    var isLinked: Bool { ref != nil }
    var completedCount: Int { sessions.filter(\.wasCompleted).count }
    var totalSeconds: Int { sessions.reduce(0) { $0 + $1.actualSeconds } }
    var lastWorkedAt: Date { sessions.first?.completedAt ?? .distantPast }
}

/// Pure grouping of session history by task. Linked sessions are keyed by block
/// id; sessions logged before a block id existed (same path + title) are merged
/// into that group. Free-text sessions group by case-insensitive name.
enum TaskGrouping {
    static func group(_ sessions: [Session]) -> [TaskGroup] {
        let focus = sessions.filter { $0.kind == .focus }.sorted { $0.completedAt > $1.completedAt }

        // path+title -> block id, newest wins (focus is newest-first, so keep first seen).
        var idFor: [String: String] = [:]
        for s in focus {
            if let r = s.taskRef, let id = r.blockId, idFor[titleKey(r)] == nil { idFor[titleKey(r)] = id }
        }

        var order: [String] = []
        var buckets: [String: [Session]] = [:]
        for s in focus {
            let key = self.key(for: s, idFor: idFor)
            if buckets[key] == nil { order.append(key) }
            buckets[key, default: []].append(s)
        }

        return order.compactMap { key -> TaskGroup? in
            guard let items = buckets[key], let newest = items.first else { return nil }
            let ref = items.compactMap(\.taskRef).first
            return TaskGroup(id: key, title: ref?.title ?? displayName(newest.taskName), ref: ref, sessions: items)
        }
        .sorted { $0.lastWorkedAt > $1.lastWorkedAt }
    }

    private static func key(for s: Session, idFor: [String: String]) -> String {
        if let r = s.taskRef {
            if let id = r.blockId ?? idFor[titleKey(r)] { return "b:\(r.path)#\(id)" }
            return "t:" + titleKey(r)
        }
        return "f:" + displayName(s.taskName).lowercased()
    }

    private static func titleKey(_ r: TaskRef) -> String { "\(r.path)|\(r.title)" }

    private static func displayName(_ name: String) -> String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Untitled" : t
    }
}

/// UI state for the history tab (kept in the model, not view @State).
@MainActor
@Observable
final class HistoryState {
    enum Mode: String, CaseIterable, Identifiable {
        case day = "By day", task = "By task"
        var id: String { rawValue }
    }
    var mode: Mode = .day
    var expanded: Set<String> = []

    func toggle(_ id: String) {
        if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
    }
}
