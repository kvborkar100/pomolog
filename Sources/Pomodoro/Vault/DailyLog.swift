import Foundation

/// One finished focus interval to record in the daily note.
struct LogEntry: Sendable, Equatable {
    var start: Date
    var end: Date
    var seconds: Int
    var title: String
    /// Vault-relative path of the linked task's note (nil for free-text sessions).
    var path: String?
}

/// Pure formatting and insertion logic for the daily-note session log.
enum DailyLog {
    static let heading = "## Pomodoro"

    /// `- 🍅 14:05–14:30 · 25m · [[proj/a|Design doc]]`
    static func line(for e: LogEntry, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "HH:mm"
        let mins = max(1, Int((Double(e.seconds) / 60).rounded()))
        let title = sanitize(e.title).isEmpty ? "Untitled" : sanitize(e.title)
        var what = title
        if let path = e.path {
            let target = path.lowercased().hasSuffix(".md") ? String(path.dropLast(3)) : path
            what = "[[\(target)|\(title)]]"
        }
        return "- 🍅 \(f.string(from: e.start))–\(f.string(from: e.end)) · \(mins)m · \(what)"
    }

    /// Task text is untrusted (free-text field, vault content): keep it on one line and
    /// strip characters that would break out of a wikilink or create stray links.
    static func sanitize(_ s: String) -> String {
        var out = s.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
        for ch in ["[", "]", "|", "#", "^"] { out = out.replacingOccurrences(of: ch, with: " ") }
        return out.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Adds `entry` under the Pomodoro heading (creating the section at the end if absent).
    /// Ignores headings inside code fences; preserves line endings and everything else.
    static func insert(into text: String, entry: String) -> String {
        let eol = text.contains("\r\n") ? "\r\n" : "\n"
        var lines = text.components(separatedBy: eol)

        var inFence = false
        var headingIndex: Int?
        for (i, l) in lines.enumerated() {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") || t.hasPrefix("~~~") { inFence.toggle(); continue }
            if !inFence && t == heading { headingIndex = i; break }
        }

        if let h = headingIndex {
            var end = lines.count
            inFence = false
            for i in (h + 1)..<lines.count {
                let t = lines[i].trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("```") || t.hasPrefix("~~~") { inFence.toggle(); continue }
                if !inFence, let lvl = headingLevel(t), lvl <= 2 { end = i; break }
            }
            var at = h + 1
            for i in stride(from: end - 1, to: h, by: -1)
            where !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                at = i + 1
                break
            }
            lines.insert(entry, at: at)
            return lines.joined(separator: eol)
        }

        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        if !lines.isEmpty { lines.append("") }
        lines.append(contentsOf: [heading, entry, ""])
        return lines.joined(separator: eol)
    }

    private static func headingLevel(_ trimmed: String) -> Int? {
        let hashes = trimmed.prefix { $0 == "#" }.count
        guard hashes > 0, hashes <= 6, trimmed.dropFirst(hashes).first == " " else { return nil }
        return hashes
    }
}

/// Where today's daily note lives, per the user's Obsidian settings.
struct DailyNoteConfig: Equatable, Sendable {
    var folder: String
    var format: String

    static let fallback = DailyNoteConfig(folder: "", format: "YYYY-MM-DD")

    /// Reads Periodic Notes (if its daily note is enabled), else core Daily Notes, else defaults.
    static func load(root: URL) -> DailyNoteConfig {
        func json(_ rel: String) -> [String: Any]? {
            let url = root.appendingPathComponent(rel)
            guard let d = try? Data(contentsOf: url), d.count < 200_000 else { return nil }
            return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        }
        if let pn = json(".obsidian/plugins/periodic-notes/data.json"),
           let daily = pn["daily"] as? [String: Any], daily["enabled"] as? Bool == true {
            return parse(daily)
        }
        if let core = json(".obsidian/daily-notes.json") { return parse(core) }
        return fallback
    }

    static func parse(_ d: [String: Any]) -> DailyNoteConfig {
        let folder = (d["folder"] as? String ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let format = (d["format"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fallback.format
        return DailyNoteConfig(folder: folder, format: format)
    }

    /// Vault-relative `.md` path for `date`, or nil if the date format uses unsupported tokens.
    func relativePath(for date: Date, calendar: Calendar = .current) -> String? {
        guard let name = MomentFormat.render(format, date: date, calendar: calendar) else { return nil }
        let base = name.hasSuffix(".md") ? name : name + ".md"
        return folder.isEmpty ? base : folder + "/" + base
    }
}

/// The subset of moment.js date tokens that daily-note filenames use in practice.
enum MomentFormat {
    private static let months = ["January", "February", "March", "April", "May", "June", "July",
                                 "August", "September", "October", "November", "December"]
    private static let days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// Returns nil when the format contains a token we don't support (never guess a filename).
    static func render(_ format: String, date: Date, calendar: Calendar = .current) -> String? {
        let c = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        guard let y = c.year, let m = c.month, let d = c.day, let wd = c.weekday else { return nil }
        func p2(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

        var out = ""
        var i = format.startIndex
        while i < format.endIndex {
            let ch = format[i]
            if ch == "[" {
                guard let close = format[i...].firstIndex(of: "]") else { return nil }
                out += format[format.index(after: i)..<close]
                i = format.index(after: close)
            } else if ch.isLetter {
                var j = i
                while j < format.endIndex, format[j] == ch { j = format.index(after: j) }
                let run = String(format[i..<j])
                switch run {
                case "YYYY": out += String(y)
                case "YY": out += p2(y % 100)
                case "MMMM": out += months[m - 1]
                case "MMM": out += String(months[m - 1].prefix(3))
                case "MM": out += p2(m)
                case "M": out += String(m)
                case "DD": out += p2(d)
                case "D": out += String(d)
                case "dddd": out += days[wd - 1]
                case "ddd": out += String(days[wd - 1].prefix(3))
                case "d": out += String(wd - 1)
                default: return nil
                }
                i = j
            } else {
                out.append(ch)
                i = format.index(after: i)
            }
        }
        return out
    }
}
