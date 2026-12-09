import Foundation

/// Stable pointer to a task in the vault. Deliberately *not* a line number:
/// lines drift when the note is edited in Obsidian. Resolved by block id
/// first, then by unique open-task title, at the moment of every write.
struct TaskRef: Codable, Hashable, Sendable {
    /// Path relative to the vault root, `/`-separated.
    var path: String
    var blockId: String?
    /// Title snapshot (metadata stripped); also the fallback match key.
    var title: String
}

/// A task discovered by a vault scan.
struct VaultTask: Identifiable, Hashable, Sendable {
    var path: String
    var lineIndex: Int
    var line: TaskLine

    var id: String { "\(path):\(lineIndex)" }
    var ref: TaskRef { TaskRef(path: path, blockId: line.blockId, title: line.title) }
    var fileName: String { ((path as NSString).lastPathComponent as NSString).deletingPathExtension }

    // TaskLine is Equatable only; hash on identity.
    func hash(into h: inout Hasher) { h.combine(id) }
    static func == (a: VaultTask, b: VaultTask) -> Bool { a.id == b.id && a.line == b.line }
}

enum VaultError: LocalizedError {
    case noVault
    case badVault
    case unsafePath(String)
    case unreadable(String)
    case taskNotFound(String)
    case ambiguous(String)
    case changedOnDisk(String)
    case recurring(String)
    case notOpen(String)
    case dailyNoteFormat(String)

    var errorDescription: String? {
        switch self {
        case .noVault: "No vault folder set."
        case .badVault: "Vault folder not found."
        case .unsafePath(let p): "Refused path outside vault: \(p)"
        case .unreadable(let p): "Couldn't read \(p)."
        case .taskNotFound(let t): "Task not found in note (edited or moved?): \(t)"
        case .ambiguous(let t): "Several identical tasks match, not touching any: \(t)"
        case .changedOnDisk(let p): "\(p) changed while saving; nothing written."
        case .recurring(let t): "Recurring task — tick it in Obsidian so the next one is created: \(t)"
        case .notOpen(let t): "Task already closed: \(t)"
        case .dailyNoteFormat(let f): "Unsupported daily note date format “\(f)”; session not logged."
        }
    }
}

/// Path validation at the trust boundary: refs come from our own JSON and
/// vault content, so never assume they stay inside the vault.
enum VaultPaths {
    static let maxFileBytes = 2_000_000

    static func rootURL(_ path: String) throws -> URL {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw VaultError.noVault }
        let url = URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath, isDirectory: true)
            .resolvingSymlinksInPath().standardizedFileURL
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue
        else { throw VaultError.badVault }
        return url
    }

    /// Resolves a vault-relative `.md` path; fails closed if it escapes the root.
    static func resolve(root: URL, relative: String) throws -> URL {
        let parts = relative.split(separator: "/", omittingEmptySubsequences: false)
        guard !relative.hasPrefix("/"), !relative.isEmpty,
              !parts.contains(".."), !parts.contains("."), !parts.contains(""),
              relative.lowercased().hasSuffix(".md")
        else { throw VaultError.unsafePath(relative) }
        let file = resolvingExistingAncestors(root.appendingPathComponent(relative))
        guard file.path.hasPrefix(root.path + "/") else { throw VaultError.unsafePath(relative) }
        return file
    }

    /// `resolvingSymlinksInPath` leaves a path untouched past the first missing component,
    /// so a not-yet-existing file under a symlinked folder would look like it is inside
    /// the vault. Resolve the deepest existing ancestor, then re-append the rest.
    static func resolvingExistingAncestors(_ url: URL) -> URL {
        let fm = FileManager.default
        var existing = url.standardizedFileURL
        var rest: [String] = []
        while !fm.fileExists(atPath: existing.path), existing.pathComponents.count > 1 {
            rest.insert(existing.lastPathComponent, at: 0)
            existing = existing.deletingLastPathComponent()
        }
        var out = existing.resolvingSymlinksInPath().standardizedFileURL
        for part in rest { out.appendPathComponent(part) }
        return out.standardizedFileURL
    }
}
