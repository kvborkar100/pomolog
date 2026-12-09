import Foundation
import Observation

/// User-tunable durations and behavior, backed by `UserDefaults`.
@Observable
@MainActor
final class Settings {
    var focusMinutes: Int { didSet { store(focusMinutes, "focusMinutes") } }
    var shortBreakMinutes: Int { didSet { store(shortBreakMinutes, "shortBreakMinutes") } }
    var longBreakMinutes: Int { didSet { store(longBreakMinutes, "longBreakMinutes") } }
    /// Number of focus intervals before a long break.
    var sessionsBeforeLongBreak: Int { didSet { store(sessionsBeforeLongBreak, "sessionsBeforeLongBreak") } }
    var autoStartNext: Bool { didSet { store(autoStartNext, "autoStartNext") } }
    var playSound: Bool { didSet { store(playSound, "playSound") } }
    var notifyOnFinish: Bool { didSet { store(notifyOnFinish, "notifyOnFinish") } }
    var showTimeInMenuBar: Bool { didSet { store(showTimeInMenuBar, "showTimeInMenuBar") } }
    /// Obsidian vault root (empty = integration off).
    var vaultPath: String { didSet { store(vaultPath, "vaultPath") } }
    /// Write 🍅 counts back to the vault after each completed focus interval.
    var writeBackEnabled: Bool { didSet { store(writeBackEnabled, "writeBackEnabled") } }
    /// Append a line per completed focus session to today's daily note.
    var logToDailyNote: Bool { didSet { store(logToDailyNote, "logToDailyNote") } }
    /// Create today's daily note if absent (bypasses the user's daily-note template).
    var createDailyNote: Bool { didSet { store(createDailyNote, "createDailyNote") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        focusMinutes = defaults.object(forKey: "focusMinutes") as? Int ?? 25
        shortBreakMinutes = defaults.object(forKey: "shortBreakMinutes") as? Int ?? 5
        longBreakMinutes = defaults.object(forKey: "longBreakMinutes") as? Int ?? 15
        sessionsBeforeLongBreak = defaults.object(forKey: "sessionsBeforeLongBreak") as? Int ?? 4
        autoStartNext = defaults.object(forKey: "autoStartNext") as? Bool ?? false
        playSound = defaults.object(forKey: "playSound") as? Bool ?? true
        notifyOnFinish = defaults.object(forKey: "notifyOnFinish") as? Bool ?? true
        showTimeInMenuBar = defaults.object(forKey: "showTimeInMenuBar") as? Bool ?? true
        vaultPath = defaults.string(forKey: "vaultPath") ?? ""
        writeBackEnabled = defaults.object(forKey: "writeBackEnabled") as? Bool ?? true
        logToDailyNote = defaults.object(forKey: "logToDailyNote") as? Bool ?? false
        createDailyNote = defaults.object(forKey: "createDailyNote") as? Bool ?? false
    }

    private let defaults: UserDefaults

    private func store(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
    }

    func seconds(for kind: SessionKind) -> Int {
        switch kind {
        case .focus: max(1, focusMinutes) * 60
        case .shortBreak: max(1, shortBreakMinutes) * 60
        case .longBreak: max(1, longBreakMinutes) * 60
        }
    }
}
