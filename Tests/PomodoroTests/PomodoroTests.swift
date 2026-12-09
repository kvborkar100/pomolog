import Testing
import Foundation
@testable import Pomodoro

@Suite("Time formatting")
struct TimeFormatTests {
    @Test func clockPadsAndConverts() {
        #expect(TimeFormat.clock(0) == "00:00")
        #expect(TimeFormat.clock(5) == "00:05")
        #expect(TimeFormat.clock(1500) == "25:00")
        #expect(TimeFormat.clock(3725) == "62:05")
    }

    @Test func clockClampsNegatives() {
        #expect(TimeFormat.clock(-10) == "00:00")
    }

    @Test func durationIsHumanReadable() {
        #expect(TimeFormat.duration(45) == "45s")
        #expect(TimeFormat.duration(300) == "5m")
        #expect(TimeFormat.duration(5100) == "1h 25m")
    }
}

@Suite("Settings", .serialized)
@MainActor
struct SettingsTests {
    private func freshDefaults() -> UserDefaults {
        let d = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        return d
    }

    @Test func defaultsAreClassicPomodoro() {
        let s = Settings(defaults: freshDefaults())
        #expect(s.focusMinutes == 25)
        #expect(s.shortBreakMinutes == 5)
        #expect(s.longBreakMinutes == 15)
        #expect(s.sessionsBeforeLongBreak == 4)
    }

    @Test func secondsConversion() {
        let s = Settings(defaults: freshDefaults())
        #expect(s.seconds(for: .focus) == 1500)
        #expect(s.seconds(for: .shortBreak) == 300)
        #expect(s.seconds(for: .longBreak) == 900)
    }

    @Test func valuesPersistAcrossInstances() {
        let d = freshDefaults()
        let a = Settings(defaults: d)
        a.focusMinutes = 50
        let b = Settings(defaults: d)
        #expect(b.focusMinutes == 50)
    }
}

@Suite("Timer engine phase logic")
@MainActor
struct TimerEngineTests {
    private func engine() -> TimerEngine {
        let s = Settings(defaults: UserDefaults(suiteName: "t-\(UUID().uuidString)")!)
        return TimerEngine(settings: s)
    }

    @Test func startsInIdleFocus() {
        let e = engine()
        #expect(e.kind == .focus)
        #expect(e.phase == .idle)
        #expect(e.displaySeconds == 1500)
    }

    @Test func skipAdvancesFocusToBreak() {
        let e = engine()
        e.skip()
        #expect(e.kind == .shortBreak)
        #expect(e.displaySeconds == 300)
    }

    @Test func skipFromBreakReturnsToFocus() {
        let e = engine()
        e.skip()          // focus -> short break
        e.skip()          // short break -> focus
        #expect(e.kind == .focus)
    }

    @Test func progressIsZeroWhenIdle() {
        let e = engine()
        #expect(e.progress == 0)
    }
}
