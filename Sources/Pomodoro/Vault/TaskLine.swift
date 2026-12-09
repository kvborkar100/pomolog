import Foundation

/// Priority markers used by the Obsidian Tasks plugin.
enum TaskPriority: Int, Comparable, Sendable {
    case highest = 0, high, medium, none, low, lowest

    static func < (a: TaskPriority, b: TaskPriority) -> Bool { a.rawValue < b.rawValue }

    static let markers: [(String, TaskPriority)] = [
        ("🔺", .highest), ("⏫", .high), ("🔼", .medium), ("🔽", .low), ("⏬", .lowest)
    ]
}

/// One parsed markdown task line (`- [ ] text …`). Understands the Obsidian
/// Tasks-plugin emoji format but degrades gracefully to plain `- [ ]` tasks.
/// Pure value logic — no I/O — so it is easy to unit-test.
struct TaskLine: Sendable, Equatable {
    var status: Character
    /// Text with all metadata tokens and the block id removed.
    var title: String
    var blockId: String?
    var due: String?
    var priority: TaskPriority
    var recurrence: String?
    var pomodoros: Int
    var estimate: Int?

    var isOpen: Bool { status == " " }
    var isRecurring: Bool { recurrence != nil }

    // MARK: Regexes (compiled once)

    private static func rx(_ p: String) -> NSRegularExpression {
        // Patterns are compile-time constants; failure is a programmer error.
        try! NSRegularExpression(pattern: p)
    }

    private static let taskRx = rx(#"^(\s*(?:[-*+]|\d+[.)])\s+\[)(.)(\]\s+)(.*)$"#)
    private static let blockRx = rx(#"^(.*?)\s+\^([A-Za-z0-9-]+)\s*$"#)
    private static let pomoRx = rx(#"🍅\s*(\d+)(?:\s*/\s*(\d+))?"#)
    private static let dueRx = rx(#"📅\s*(\d{4}-\d{2}-\d{2})"#)
    private static let recurRx = rx(#"🔁\s*([^📅⏳🛫➕✅❌🍅🔺⏫🔼🔽⏬🔁\^]*)"#)
    private static let dateTokenRx = rx(#"[⏳🛫➕✅❌]\s*\d{4}-\d{2}-\d{2}"#)

    // MARK: Parse

    static func parse(_ line: String) -> TaskLine? {
        guard let m = firstMatch(taskRx, in: line),
              let statusStr = group(m, 2, in: line), let status = statusStr.first,
              var body = group(m, 4, in: line) else { return nil }

        var blockId: String?
        if let bm = firstMatch(blockRx, in: body) {
            blockId = group(bm, 2, in: body)
            body = group(bm, 1, in: body) ?? body
        }

        var pomodoros = 0
        var estimate: Int?
        if let pm = firstMatch(pomoRx, in: body) {
            pomodoros = Int(group(pm, 1, in: body) ?? "") ?? 0
            estimate = group(pm, 2, in: body).flatMap { Int($0) }
        }
        let due = firstMatch(dueRx, in: body).flatMap { group($0, 1, in: body) }
        let recurrence = firstMatch(recurRx, in: body)
            .flatMap { group($0, 1, in: body) }
            .map { $0.trimmingCharacters(in: .whitespaces) }

        var priority = TaskPriority.none
        for (marker, p) in TaskPriority.markers where body.contains(marker) { priority = p; break }

        var title = body
        for r in [pomoRx, dueRx, recurRx, dateTokenRx] {
            title = r.stringByReplacingMatches(
                in: title, range: NSRange(title.startIndex..., in: title), withTemplate: "")
        }
        for (marker, _) in TaskPriority.markers { title = title.replacingOccurrences(of: marker, with: "") }
        title = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")

        return TaskLine(status: status, title: title, blockId: blockId, due: due,
                        priority: priority, recurrence: recurrence,
                        pomodoros: pomodoros, estimate: estimate)
    }

    // MARK: Edits (return the new line text)

    /// Adds a `^pomo-xxxxxx` block id if the line has none.
    static func ensuringBlockId(_ line: String, generate: () -> String = randomBlockId) -> (line: String, id: String) {
        let (head, id) = splitBlockId(line)
        if let id { return (line, id) }
        let new = generate()
        return (head + " ^" + new, new)
    }

    /// Increments the `🍅 n[/m]` counter, inserting `🍅 1` when absent.
    static func bumpingPomodoro(_ line: String) -> String {
        let (head, id) = splitBlockId(line)
        var out: String
        if let pm = firstMatch(pomoRx, in: head), let r = Range(pm.range, in: head) {
            let n = (Int(group(pm, 1, in: head) ?? "") ?? 0) + 1
            let est = group(pm, 2, in: head).map { "/\($0)" } ?? ""
            out = head.replacingCharacters(in: r, with: "🍅 \(n)\(est)")
        } else {
            out = head + " 🍅 1"
        }
        if let id { out += " ^" + id }
        return out
    }

    /// Sets (or clears, with nil) the estimate in `🍅 done/estimate`, keeping the done count.
    static func settingEstimate(_ line: String, _ estimate: Int?) -> String {
        let (head, id) = splitBlockId(line)
        var out: String
        if let pm = firstMatch(pomoRx, in: head), let r = Range(pm.range, in: head) {
            let done = Int(group(pm, 1, in: head) ?? "") ?? 0
            if let estimate {
                out = head.replacingCharacters(in: r, with: "🍅 \(done)/\(estimate)")
            } else if done > 0 {
                out = head.replacingCharacters(in: r, with: "🍅 \(done)")
            } else {
                out = head.replacingCharacters(in: r, with: "")
                    .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
                    .replacingOccurrences(of: #"\s+$"#, with: "", options: .regularExpression)
            }
        } else if let estimate {
            out = head + " 🍅 0/\(estimate)"
        } else {
            out = head
        }
        if let id { out += " ^" + id }
        return out
    }

    enum EditError: Error, Equatable { case notOpen, recurring, notATask }

    /// Ticks the checkbox and appends `✅ yyyy-MM-dd`. Refuses recurring tasks:
    /// only the Tasks plugin can spawn the next occurrence correctly.
    static func markingDone(_ line: String, on date: Date) throws -> String {
        guard let parsed = parse(line) else { throw EditError.notATask }
        guard parsed.isOpen else { throw EditError.notOpen }
        guard !parsed.isRecurring else { throw EditError.recurring }
        guard let m = firstMatch(taskRx, in: line),
              let r = Range(m.range(at: 2), in: line) else { throw EditError.notATask }
        let (head, id) = splitBlockId(line.replacingCharacters(in: r, with: "x"))
        var out = head + " ✅ " + dateString(date)
        if let id { out += " ^" + id }
        return out
    }

    static func dateString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func randomBlockId() -> String {
        let chars = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        return "pomo-" + String((0..<6).map { _ in chars.randomElement()! })
    }

    // MARK: Helpers

    private static func splitBlockId(_ line: String) -> (head: String, id: String?) {
        if let m = firstMatch(blockRx, in: line) {
            return (group(m, 1, in: line) ?? line, group(m, 2, in: line))
        }
        return (line.replacingOccurrences(of: #"\s+$"#, with: "", options: .regularExpression), nil)
    }

    private static func firstMatch(_ r: NSRegularExpression, in s: String) -> NSTextCheckingResult? {
        r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s))
    }

    private static func group(_ m: NSTextCheckingResult, _ i: Int, in s: String) -> String? {
        guard i < m.numberOfRanges, let r = Range(m.range(at: i), in: s) else { return nil }
        return String(s[r])
    }
}
