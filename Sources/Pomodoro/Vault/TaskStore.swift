import Foundation
import Observation

/// Main-actor face of the vault integration: the open-task list, picker state
/// and write-back entry points. File work is delegated to `VaultIO`.
@Observable
@MainActor
final class TaskStore {
    private(set) var tasks: [VaultTask] = []
    private(set) var isScanning = false
    /// Last user-visible problem (scan or write). Cleared on next success.
    var lastError: String?
    var showPicker = false
    var query = ""
    /// True while a user-initiated write (estimate edit) is in flight; UI disables its controls.
    private(set) var isWriting = false

    private let settings: Settings
    private let io = VaultIO()
    private var watcher: VaultWatcher?
    /// Set when a change arrives mid-scan so we rescan once more instead of dropping it.
    private var rescanRequested = false

    init(settings: Settings) { self.settings = settings }

    var isConfigured: Bool { !settings.vaultPath.trimmingCharacters(in: .whitespaces).isEmpty }

    var filtered: [VaultTask] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return tasks }
        return tasks.filter { $0.line.title.lowercased().contains(q) || $0.path.lowercased().contains(q) }
    }

    /// Keeps the FSEvents watcher pointed at the current vault (or off).
    private func syncWatcher() {
        guard isConfigured, let root = try? VaultPaths.rootURL(settings.vaultPath) else {
            watcher?.stop(); watcher = nil
            return
        }
        if watcher?.rootPath == root.path { return }
        watcher?.stop()
        let w = VaultWatcher(rootPath: root.path) { [weak self] in
            Task { @MainActor in await self?.refresh() }
        }
        w.start()
        watcher = w
    }

    func refresh() async {
        syncWatcher()
        guard isConfigured else { tasks = []; return }
        if isScanning { rescanRequested = true; return }
        isScanning = true
        defer { isScanning = false }
        repeat {
            rescanRequested = false
            do {
                tasks = try await io.scan(rootPath: settings.vaultPath)
                lastError = nil
            } catch {
                tasks = []
                lastError = error.localizedDescription
            }
        } while rescanRequested
    }

    /// Current vault copy of a task, if still open.
    func live(_ ref: TaskRef) -> VaultTask? {
        tasks.first { $0.path == ref.path
            && (($0.line.blockId != nil && $0.line.blockId == ref.blockId) || $0.line.title == ref.title) }
    }

    func setEstimate(_ ref: TaskRef, _ estimate: Int?) async -> (ref: TaskRef, line: TaskLine)? {
        guard isConfigured, !isWriting else { return nil }
        isWriting = true
        defer { isWriting = false }
        do {
            let result = try await io.setEstimate(rootPath: settings.vaultPath, ref: ref, estimate: estimate)
            lastError = nil
            await refresh()
            return result
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    /// Bumps the 🍅 counter. Returns the updated ref (now carrying a block id) and
    /// the line as written, so callers never depend on the possibly-stale scan cache.
    func recordPomodoro(_ ref: TaskRef) async -> (ref: TaskRef, line: TaskLine)? {
        guard settings.writeBackEnabled, isConfigured else { return nil }
        do {
            let updated = try await io.recordPomodoro(rootPath: settings.vaultPath, ref: ref)
            lastError = nil
            await refresh()
            return updated
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    /// Records a finished focus interval in the daily note (no-op unless enabled).
    func logFocus(_ entry: LogEntry) async {
        guard settings.logToDailyNote, isConfigured else { return }
        do {
            let outcome = try await io.appendDailyLog(
                rootPath: settings.vaultPath, entry: DailyLog.line(for: entry),
                date: entry.end, createIfMissing: settings.createDailyNote)
            switch outcome {
            case .logged: break
            case .missing(let rel):
                lastError = "Daily note \(rel) doesn't exist; session not logged. Open it in Obsidian first."
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    func markDone(_ ref: TaskRef) async -> Bool {
        guard isConfigured else { return false }
        do {
            try await io.markDone(rootPath: settings.vaultPath, ref: ref)
            lastError = nil
            await refresh()
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }
}
