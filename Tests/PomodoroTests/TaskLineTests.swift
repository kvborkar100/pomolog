import Testing
import Foundation
@testable import Pomodoro

@Suite("Obsidian task lines")
struct TaskLineTests {
    @Test func parsesTasksPluginMetadata() throws {
        let t = try #require(TaskLine.parse("- [ ] Write doc 📅 2026-12-12 ⏫ 🍅 1/4 ^abc"))
        #expect(t.title == "Write doc")
        #expect(t.due == "2026-12-12")
        #expect(t.priority == .high)
        #expect(t.pomodoros == 1 && t.estimate == 4)
        #expect(t.blockId == "abc")
    }

    @Test func parsesPlainTask() throws {
        let t = try #require(TaskLine.parse("  * [ ] just a thing"))
        #expect(t.title == "just a thing" && t.isOpen && t.due == nil)
    }

    @Test func ignoresNonTasks() {
        #expect(TaskLine.parse("- plain bullet") == nil)
    }

    @Test func bumpInsertsAndIncrements() {
        #expect(TaskLine.bumpingPomodoro("- [ ] a ^x") == "- [ ] a 🍅 1 ^x")
        #expect(TaskLine.bumpingPomodoro("- [ ] a 🍅 2/5") == "- [ ] a 🍅 3/5")
    }

    @Test func markDoneStampsAndKeepsBlockIdLast() throws {
        let out = try TaskLine.markingDone("- [ ] a ^x", on: Date(timeIntervalSince1970: 0))
        #expect(out.hasPrefix("- [x] a ✅ 19") && out.hasSuffix(" ^x"))
    }

    @Test func markDoneRefusesRecurring() {
        #expect(throws: TaskLine.EditError.recurring) {
            try TaskLine.markingDone("- [ ] r 🔁 every week", on: Date())
        }
    }

    @Test func pathsCannotEscapeVault() {
        let root = URL(fileURLWithPath: "/tmp/vault")
        #expect(throws: (any Error).self) { try VaultPaths.resolve(root: root, relative: "../x.md") }
        #expect(throws: (any Error).self) { try VaultPaths.resolve(root: root, relative: "/etc/x.md") }
        #expect(throws: (any Error).self) { try VaultPaths.resolve(root: root, relative: "a.txt") }
    }
}

@Suite("Estimate progress")
struct EstimateProgressTests {
    @Test func needsPositiveEstimate() {
        #expect(EstimateProgress(done: 1, estimate: nil) == nil)
        #expect(EstimateProgress(done: 1, estimate: 0) == nil)
    }

    @Test func segmentsFillInOrderAndFollowLiveTimer() throws {
        let p = try #require(EstimateProgress(done: 2, estimate: 4, current: 0.5))
        #expect((0..<4).map { p.fill(forSegment: $0) } == [1, 1, 0.5, 0])
        #expect(p.fraction == 0.625)
    }

    @Test func overageCapsAndLabels() throws {
        let p = try #require(EstimateProgress(done: 6, estimate: 4, current: 0.9))
        #expect(p.isComplete && p.overage == 2 && p.fraction == 1)
        #expect(p.label == "🍅 6/4 +2")
    }

    @Test func switchesToContinuousArcPastTwelve() throws {
        #expect(try #require(EstimateProgress(done: 0, estimate: 12)).usesSegments)
        #expect(try #require(EstimateProgress(done: 0, estimate: 13)).usesSegments == false)
    }

    @Test func settingEstimateEditsOnlyTheToken() {
        #expect(TaskLine.settingEstimate("- [ ] a ^x", 4) == "- [ ] a 🍅 0/4 ^x")
        #expect(TaskLine.settingEstimate("- [ ] a 🍅 2/5", nil) == "- [ ] a 🍅 2")
        #expect(TaskLine.settingEstimate("- [ ] a 🍅 0/5 📅 2026-12-12", nil) == "- [ ] a 📅 2026-12-12")
    }
}

@Suite("History grouping by task")
struct TaskGroupingTests {
    private func session(_ name: String, _ ref: TaskRef?, ago: Double, done: Bool = true,
                         kind: SessionKind = .focus) -> Session {
        let end = Date().addingTimeInterval(-ago)
        return Session(taskName: name, kind: kind, plannedSeconds: 1500, actualSeconds: 1500,
                       startedAt: end.addingTimeInterval(-1500), completedAt: end,
                       wasCompleted: done, taskRef: ref)
    }

    @Test func mergesSessionsLoggedBeforeAndAfterBlockIdAndRenames() throws {
        let noId = TaskRef(path: "a.md", blockId: nil, title: "Doc")
        let id = TaskRef(path: "a.md", blockId: "pomo-1", title: "Doc")
        let renamed = TaskRef(path: "a.md", blockId: "pomo-1", title: "Doc v2")
        let groups = TaskGrouping.group([
            session("Doc", noId, ago: 300), session("Doc", id, ago: 200), session("Doc v2", renamed, ago: 100)
        ])
        let g = try #require(groups.first)
        #expect(groups.count == 1 && g.sessions.count == 3 && g.title == "Doc v2")
    }

    @Test func sameTitleInDifferentNotesStaysSeparate() {
        let a = TaskRef(path: "a.md", blockId: "pomo-1", title: "Doc")
        let b = TaskRef(path: "b.md", blockId: "pomo-2", title: "Doc")
        #expect(TaskGrouping.group([session("Doc", a, ago: 2), session("Doc", b, ago: 1)]).count == 2)
    }

    @Test func freeTextGroupsByNormalizedNameAndSkipsBreaks() {
        let groups = TaskGrouping.group([
            session("Email", nil, ago: 3), session("  email ", nil, ago: 2),
            session("", nil, ago: 1), session("x", nil, ago: 0, kind: .shortBreak)
        ])
        #expect(groups.count == 2)
        #expect(groups.contains { $0.title == "Untitled" })
    }
}

@Suite("Daily note log")
struct DailyLogTests {
    private let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()

    @Test func rendersMomentFormats() {
        let d = Date(timeIntervalSince1970: 1_796_817_600)  // 2026-12-09 12:00 UTC
        #expect(MomentFormat.render("YYYY-MM-DD", date: d, calendar: utc) == "2026-12-09")
        #expect(MomentFormat.render("dddd, MMMM D, YYYY", date: d, calendar: utc) == "Wednesday, December 9, 2026")
        #expect(MomentFormat.render("YYYY-Www", date: d, calendar: utc) == nil)
    }

    @Test func insertsIntoRealSectionIgnoringFences() {
        let doc = "# T\n```\n## Pomodoro\n```\n## Pomodoro\n- one\n\n## Evening\n"
        #expect(DailyLog.insert(into: doc, entry: "- N") == "# T\n```\n## Pomodoro\n```\n## Pomodoro\n- one\n- N\n\n## Evening\n")
        #expect(DailyLog.insert(into: "# T\n", entry: "- N") == "# T\n\n## Pomodoro\n- N\n")
    }

    @Test func sanitizesUntrustedTitle() {
        let e = LogEntry(start: Date(), end: Date(), seconds: 60, title: "a [[b]] | #c\nd", path: "p/a.md")
        #expect(DailyLog.line(for: e).hasSuffix("[[p/a|a b c d]]"))
    }

    @Test func notesBehindSymlinkedFolderAreRefusedEvenWhenMissing() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let vault = base.appendingPathComponent("vault"), outside = base.appendingPathComponent("outside")
        try fm.createDirectory(at: vault, withIntermediateDirectories: true)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: vault.appendingPathComponent("escape"), withDestinationURL: outside)
        defer { try? fm.removeItem(at: base) }
        let root = vault.resolvingSymlinksInPath().standardizedFileURL
        #expect(throws: (any Error).self) { try VaultPaths.resolve(root: root, relative: "escape/new.md") }
    }
}
