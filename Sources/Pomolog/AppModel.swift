import Foundation
import Observation
import UserNotifications
import AppKit

/// App-lifetime owner of settings, history and the timer engine. Lives at the
/// `App` level (not in a window) so the timer keeps running when the window is
/// closed and the app sits in the menu bar.
@MainActor
@Observable
final class AppModel {
    let settings: Settings
    let store: SessionStore
    let engine: TimerEngine
    let taskStore: TaskStore
    let historyState = HistoryState()
    @ObservationIgnored private var router: NotificationRouter?
    /// Selected tab in the main window (kept here: no @State macro in CLT).
    var tab: Tab = .timer

    init() {
        let settings = Settings()
        let store = SessionStore()
        let engine = TimerEngine(settings: settings)
        self.settings = settings
        self.store = store
        self.engine = engine
        let taskStore = TaskStore(settings: settings)
        self.taskStore = taskStore

        engine.onFinish = { [store, settings, taskStore, weak engine] interval in
            store.add(Session(
                taskName: interval.taskName.isEmpty ? "Untitled" : interval.taskName,
                kind: interval.kind,
                plannedSeconds: interval.plannedSeconds,
                actualSeconds: interval.actualSeconds,
                startedAt: interval.startedAt,
                completedAt: interval.completedAt,
                wasCompleted: interval.wasCompleted,
                taskRef: interval.taskRef
            ))
            guard interval.wasCompleted else { return }
            if settings.playSound { Chime.play() }
            guard interval.kind == .focus else {
                if settings.notifyOnFinish { Notifier.notify(finished: interval.kind) }
                return
            }

            Task { @MainActor in
                // 1. Count it on the linked vault task (so the notification shows the new total).
                var current = interval.taskRef
                var written: TaskLine?
                if let ref = interval.taskRef {
                    let result = await taskStore.recordPomodoro(ref)
                    current = result?.ref ?? ref
                    written = result?.line
                    // Adopt the block id so later writes resolve unambiguously.
                    if let engine, engine.linkedTask?.path == ref.path, engine.linkedTask?.title == ref.title {
                        engine.linkedTask = current
                    }
                }
                // 2. Notify.
                if settings.notifyOnFinish {
                    if let current {
                        Notifier.notify(finished: .focus, task: current,
                                        pomodoros: written?.pomodoros,
                                        recurring: written?.isRecurring ?? false)
                    } else {
                        Notifier.notify(finished: .focus)
                    }
                }
                // 3. Daily-note log (opt-in).
                await taskStore.logFocus(LogEntry(
                    start: interval.startedAt, end: interval.completedAt,
                    seconds: interval.actualSeconds,
                    title: current?.title ?? interval.taskName, path: current?.path))
            }
        }
        let router = NotificationRouter { [weak self] action in
            Task { @MainActor in self?.handle(action) }
        }
        router.install()
        self.router = router
        Notifier.requestAuthorizationIfNeeded()

        Task { await taskStore.refresh() }
        // Pick up edits made in Obsidian whenever the app regains focus.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in Task { @MainActor in await taskStore.refresh() } }
    }

    // MARK: Notification actions

    private func handle(_ action: NotificationAction) {
        switch action {
        case .markDone(let ref):
            Task { @MainActor in
                guard await taskStore.markDone(ref) else { return }
                if engine.linkedTask?.path == ref.path, engine.linkedTask?.title == ref.title {
                    engine.linkedTask = nil
                    engine.taskName = ""
                }
            }
        case .switchTask:
            showMainWindow()
            tab = .timer
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                taskStore.showPicker = true
            }
        case .open:
            showMainWindow()
        }
    }

    private func showMainWindow() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if let w = NSApp.windows.first(where: { $0.canBecomeMain }) {
            w.makeKeyAndOrderFront(nil)
        } else {
            // Window scene fully released: relaunch-open shows it again.
            NSWorkspace.shared.open(Bundle.main.bundleURL)
        }
    }

    // MARK: Vault task linking

    func link(_ task: VaultTask) {
        engine.linkedTask = task.ref
        engine.taskName = task.line.title
        taskStore.showPicker = false
        taskStore.query = ""
    }

    func unlinkTask() { engine.linkedTask = nil }

    func setLinkedEstimate(_ estimate: Int?) {
        guard let ref = engine.linkedTask else { return }
        Task { @MainActor in
            guard let result = await taskStore.setEstimate(ref, estimate) else { return }
            if engine.linkedTask?.path == ref.path, engine.linkedTask?.title == ref.title {
                engine.linkedTask = result.ref
            }
        }
    }

    /// Ticks the linked task done in the vault, then clears the timer's task.
    func markLinkedTaskDone() {
        guard let ref = engine.linkedTask else { return }
        Task { @MainActor in
            if await taskStore.markDone(ref) {
                engine.linkedTask = nil
                engine.taskName = ""
            }
        }
    }

    /// Text shown next to the menu bar icon.
    var menuBarTitle: String {
        guard settings.showTimeInMenuBar else { return "" }
        return TimeFormat.clock(engine.displaySeconds)
    }

    var menuBarSymbol: String {
        switch engine.kind {
        case .focus: "timer"
        case .shortBreak, .longBreak: "cup.and.saucer.fill"
        }
    }
}
