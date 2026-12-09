import Foundation

/// All vault file access. An actor so scans and writes are serialized and run
/// off the main thread. Writes touch exactly one line and fail closed.
actor VaultIO {
    private static let maxFiles = 20_000

    // MARK: Scan

    func scan(rootPath: String) throws -> [VaultTask] {
        let root = try VaultPaths.rootURL(rootPath)
        let fm = FileManager.default
        // skipsHiddenFiles also skips `.obsidian/` and `.trash/`.
        guard let en = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { throw VaultError.badVault }

        var out: [VaultTask] = []
        var seen = 0
        for case let url as URL in en {
            guard url.pathExtension.lowercased() == "md" else { continue }
            seen += 1
            if seen > Self.maxFiles { break }
            let v = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard v?.isRegularFile == true, (v?.fileSize ?? 0) <= VaultPaths.maxFileBytes else { continue }
            // Symlink escape check.
            let real = url.resolvingSymlinksInPath().standardizedFileURL
            guard real.path.hasPrefix(root.path + "/") else { continue }
            let rel = String(real.path.dropFirst(root.path.count + 1))
            guard let data = try? Data(contentsOf: real), let text = String(data: data, encoding: .utf8)
            else { continue }
            out.append(contentsOf: Self.tasks(in: text, path: rel))
        }
        return out.sorted(by: Self.order)
    }

    /// Open tasks in a note, skipping fenced code blocks.
    static func tasks(in text: String, path: String) -> [VaultTask] {
        var result: [VaultTask] = []
        var inFence = false
        let lines = text.components(separatedBy: "\n")
        for (i, raw) in lines.enumerated() {
            let line = raw.hasSuffix("\r") ? String(raw.dropLast()) : raw
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") || t.hasPrefix("~~~") { inFence.toggle(); continue }
            if inFence { continue }
            if let parsed = TaskLine.parse(line), parsed.isOpen, !parsed.title.isEmpty {
                result.append(VaultTask(path: path, lineIndex: i, line: parsed))
            }
        }
        return result
    }

    private static func order(_ a: VaultTask, _ b: VaultTask) -> Bool {
        switch (a.line.due, b.line.due) {
        case let (x?, y?) where x != y: return x < y
        case (_?, nil): return true
        case (nil, _?): return false
        default: break
        }
        if a.line.priority != b.line.priority { return a.line.priority < b.line.priority }
        if a.path != b.path { return a.path < b.path }
        return a.lineIndex < b.lineIndex
    }

    // MARK: Daily-note log

    enum LogOutcome: Sendable, Equatable {
        case logged(String)
        case missing(String)
    }

    /// Appends one line under the Pomodoro heading of the daily note for `date`.
    /// Same guarantees as task edits: validated path, conflict check, atomic write.
    func appendDailyLog(rootPath: String, entry: String, date: Date, createIfMissing: Bool) throws -> LogOutcome {
        let root = try VaultPaths.rootURL(rootPath)
        let config = DailyNoteConfig.load(root: root)
        guard let rel = config.relativePath(for: date) else { throw VaultError.dailyNoteFormat(config.format) }
        let file = try VaultPaths.resolve(root: root, relative: rel)
        let fm = FileManager.default

        for attempt in 0..<2 {
            var original: Data?
            var text = ""
            if fm.fileExists(atPath: file.path) {
                guard let d = try? Data(contentsOf: file), d.count <= VaultPaths.maxFileBytes,
                      let t = String(data: d, encoding: .utf8) else { throw VaultError.unreadable(rel) }
                original = d
                text = t
            } else if !createIfMissing {
                return .missing(rel)
            }

            let newData = Data(DailyLog.insert(into: text, entry: entry).utf8)

            // Conflict guard (nil == "file still absent").
            let now: Data? = fm.fileExists(atPath: file.path) ? try? Data(contentsOf: file) : nil
            guard now == original else {
                if attempt == 0 { continue }
                throw VaultError.changedOnDisk(rel)
            }
            do {
                if original == nil {
                    try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                }
                try newData.write(to: file, options: .atomic)
            } catch { throw VaultError.unreadable(rel) }
            return .logged(rel)
        }
        throw VaultError.changedOnDisk(rel)
    }

    // MARK: Write-back

    /// Counts one finished focus interval on the task. Returns the (possibly
    /// block-id-upgraded) ref.
    func recordPomodoro(rootPath: String, ref: TaskRef) throws -> (ref: TaskRef, line: TaskLine) {
        try edit(rootPath: rootPath, ref: ref) { line in
            guard let p = TaskLine.parse(line), p.isOpen else { throw VaultError.notOpen(ref.title) }
            let (withId, _) = TaskLine.ensuringBlockId(line)
            return TaskLine.bumpingPomodoro(withId)
        }
    }

    /// Sets or clears the pomodoro estimate. Allowed on recurring tasks.
    func setEstimate(rootPath: String, ref: TaskRef, estimate: Int?) throws -> (ref: TaskRef, line: TaskLine) {
        let clamped = estimate.map { min(max($0, 1), 99) }
        return try edit(rootPath: rootPath, ref: ref) { line in
            guard let p = TaskLine.parse(line), p.isOpen else { throw VaultError.notOpen(ref.title) }
            let (withId, _) = TaskLine.ensuringBlockId(line)
            return TaskLine.settingEstimate(withId, clamped)
        }
    }

    func markDone(rootPath: String, ref: TaskRef, on date: Date = Date()) throws {
        _ = try edit(rootPath: rootPath, ref: ref) { line in
            do { return try TaskLine.markingDone(line, on: date) }
            catch TaskLine.EditError.recurring { throw VaultError.recurring(ref.title) }
            catch { throw VaultError.notOpen(ref.title) }
        }
    }

    /// Read → locate → transform one line → re-read and compare → atomic write.
    /// If the file changed underneath us (Obsidian saving), retry once, then abort.
    private func edit(rootPath: String, ref: TaskRef,
                      transform: (String) throws -> String) throws -> (ref: TaskRef, line: TaskLine) {
        let root = try VaultPaths.rootURL(rootPath)
        let file = try VaultPaths.resolve(root: root, relative: ref.path)

        for attempt in 0..<2 {
            guard let data = try? Data(contentsOf: file),
                  data.count <= VaultPaths.maxFileBytes,
                  let text = String(data: data, encoding: .utf8)
            else { throw VaultError.unreadable(ref.path) }

            let eol = text.contains("\r\n") ? "\r\n" : "\n"
            var lines = text.components(separatedBy: eol)
            let idx = try Self.locate(lines, ref: ref)
            let newLine = try transform(lines[idx])
            lines[idx] = newLine
            let newData = Data(lines.joined(separator: eol).utf8)

            // Conflict guard: bail if the file moved since we read it.
            guard let again = try? Data(contentsOf: file), again == data else {
                if attempt == 0 { continue }
                throw VaultError.changedOnDisk(ref.path)
            }
            do { try newData.write(to: file, options: .atomic) }
            catch { throw VaultError.unreadable(ref.path) }

            guard let parsed = TaskLine.parse(newLine) else { throw VaultError.unreadable(ref.path) }
            var updated = ref
            updated.blockId = parsed.blockId ?? ref.blockId
            updated.title = parsed.title
            return (updated, parsed)
        }
        throw VaultError.changedOnDisk(ref.path)
    }

    /// Block id first; otherwise a *unique* open task with the same title.
    static func locate(_ lines: [String], ref: TaskRef) throws -> Int {
        let cleaned = lines.map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        if let id = ref.blockId {
            let hits = cleaned.indices.filter { TaskLine.parse(cleaned[$0])?.blockId == id }
            if hits.count == 1 { return hits[0] }
            if hits.count > 1 { throw VaultError.ambiguous(ref.title) }
        }
        let hits = cleaned.indices.filter {
            guard let p = TaskLine.parse(cleaned[$0]) else { return false }
            return p.isOpen && p.title == ref.title
        }
        switch hits.count {
        case 1: return hits[0]
        case 0: throw VaultError.taskNotFound(ref.title)
        default: throw VaultError.ambiguous(ref.title)
        }
    }
}
