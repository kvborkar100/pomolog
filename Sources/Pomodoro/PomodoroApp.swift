import SwiftUI
import AppKit

/// Keeps the app alive in the menu bar when the window closes, and hides the
/// Dock icon while no window is open.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let nc = NotificationCenter.default
        nc.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.async { AppDelegate.updatePolicy() }
        }
        nc.addObserver(forName: NSWindow.didBecomeMainNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { _ = NSApp.setActivationPolicy(.regular) }
        }
    }

    private static func updatePolicy() {
        // willClose fires before the window is hidden; the async hop lets isVisible settle.
        let hasWindow = NSApp.windows.contains { $0.canBecomeMain && $0.isVisible }
        NSApp.setActivationPolicy(hasWindow ? .regular : .accessory)
    }
}

@main
struct PomodoroApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private let model = AppModel()

    var body: some Scene {
        Window("Pomodoro", id: "main") {
            RootView()
                .environment(model)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 400, height: 640)

        MenuBarExtra {
            MenuBarContent()
                .environment(model)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: model.menuBarSymbol)
                if !model.menuBarTitle.isEmpty {
                    Text(model.menuBarTitle).monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let engine = model.engine
        Text("\(engine.kind.title) · \(TimeFormat.clock(engine.displaySeconds))")
        Divider()
        Button(engine.isRunning ? "Pause" : (engine.phase == .paused ? "Resume" : "Start")) {
            engine.primaryAction()
        }
        .keyboardShortcut(" ", modifiers: [])
        Button("Stop") { engine.stop() }
            .disabled(engine.phase == .idle)
        Button("Skip") { engine.skip() }
        if let ref = engine.linkedTask {
            Divider()
            Text(ref.title)
            Button("Mark task done") { model.markLinkedTaskDone() }
        }
        Divider()
        Button("Open Pomodoro") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Divider()
        Button("Quit Pomodoro") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
