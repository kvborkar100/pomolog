import Foundation
import Observation

/// Persists session history as JSON in Application Support. Lightweight
/// replacement for a database — the dataset is tiny and append-mostly.
@Observable
@MainActor
final class SessionStore {
    private(set) var sessions: [Session] = []

    private let url: URL

    init(url: URL? = nil) {
        if let url {
            self.url = url
        } else {
            // POMODORO_DATA_DIR lets a trial copy keep its history away from the real one.
            let base: URL
            if let dir = ProcessInfo.processInfo.environment["POMODORO_DATA_DIR"], !dir.isEmpty {
                base = URL(fileURLWithPath: dir, isDirectory: true)
            } else {
                base = FileManager.default
                    .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("Pomodoro", isDirectory: true)
            }
            try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            self.url = base.appendingPathComponent("sessions.json")
        }
        load()
    }

    /// Newest first.
    var focusSessions: [Session] {
        sessions.filter { $0.kind == .focus }.sorted { $0.completedAt > $1.completedAt }
    }

    func add(_ session: Session) {
        sessions.append(session)
        save()
    }

    func delete(_ session: Session) {
        sessions.removeAll { $0.id == session.id }
        save()
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        sessions = (try? decoder.decode([Session].self, from: data)) ?? []
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(sessions) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
