import Foundation
import CoreServices

/// Watches a vault folder tree with FSEvents and reports when markdown notes
/// change. Events are coalesced by the stream's latency; `.obsidian/` and
/// `.trash/` churn (Obsidian writes workspace state constantly) is ignored.
final class VaultWatcher: @unchecked Sendable {
    let rootPath: String
    private let onChange: @Sendable () -> Void
    private let queue = DispatchQueue(label: "pomodoro.vault-watcher", qos: .utility)
    private var stream: FSEventStreamRef?

    /// `rootPath` must already be resolved (see `VaultPaths.rootURL`) — FSEvents reports real paths.
    init(rootPath: String, onChange: @escaping @Sendable () -> Void) {
        self.rootPath = rootPath
        self.onChange = onChange
    }

    func start() {
        guard stream == nil else { return }
        var ctx = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, eventPaths, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<VaultWatcher>.fromOpaque(info).takeUnretainedValue()
            let paths = unsafeBitCast(eventPaths, to: CFArray.self) as? [String] ?? []
            watcher.handle(paths)
        }
        let flags = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes)
        guard let s = FSEventStreamCreate(
            nil, callback, &ctx, [rootPath] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.75, flags
        ) else { return }
        FSEventStreamSetDispatchQueue(s, queue)
        guard FSEventStreamStart(s) else {
            FSEventStreamInvalidate(s); FSEventStreamRelease(s)
            return
        }
        stream = s
    }

    func stop() {
        guard let s = stream else { return }
        FSEventStreamStop(s)
        FSEventStreamInvalidate(s)
        FSEventStreamRelease(s)
        stream = nil
    }

    deinit { stop() }

    private func handle(_ paths: [String]) {
        if paths.contains(where: Self.isRelevant) { onChange() }
    }

    static func isRelevant(_ path: String) -> Bool {
        path.lowercased().hasSuffix(".md")
            && !path.contains("/.obsidian/")
            && !path.contains("/.trash/")
    }
}
