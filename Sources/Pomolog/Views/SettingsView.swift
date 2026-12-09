import SwiftUI
import ServiceManagement
import AppKit

struct SettingsView: View {
    @Bindable var settings: Settings
    let engine: TimerEngine
    let taskStore: TaskStore

    private var launchAtLogin: Binding<Bool> {
        Binding(
            get: { SMAppService.mainApp.status == .enabled },
            set: { on in
                try? (on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister())
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Settings")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)

                group("Durations") {
                    stepperRow("Focus", value: $settings.focusMinutes, range: 1...90, unit: "min",
                               tint: Theme.accent(for: .focus))
                    stepperRow("Short break", value: $settings.shortBreakMinutes, range: 1...30, unit: "min",
                               tint: Theme.accent(for: .shortBreak))
                    stepperRow("Long break", value: $settings.longBreakMinutes, range: 1...60, unit: "min",
                               tint: Theme.accent(for: .longBreak))
                    stepperRow("Sessions / long break", value: $settings.sessionsBeforeLongBreak,
                               range: 2...8, unit: "", tint: Theme.accent(for: .longBreak))
                }

                group("Behavior") {
                    toggleRow("Auto-start next interval", isOn: $settings.autoStartNext)
                    toggleRow("Play sound on finish", isOn: $settings.playSound)
                    toggleRow("Notify on finish", isOn: $settings.notifyOnFinish)
                    toggleRow("Show time in menu bar", isOn: $settings.showTimeInMenuBar)
                    toggleRow("Launch at login", isOn: launchAtLogin)
                }

                group("Obsidian vault") {
                    HStack {
                        Text(settings.vaultPath.isEmpty ? "Not connected" : settings.vaultPath)
                            .font(.system(size: 12))
                            .foregroundStyle(settings.vaultPath.isEmpty ? Theme.textSecondary : Theme.textPrimary)
                            .lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Choose…") { chooseVault() }
                        if !settings.vaultPath.isEmpty {
                            Button("Disconnect") { settings.vaultPath = ""; Task { await taskStore.refresh() } }
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .overlay(alignment: .bottom) { Divider().background(Theme.cardStroke) }
                    toggleRow("Count 🍅 on tasks after each focus", isOn: $settings.writeBackEnabled)
                    toggleRow("Log sessions to daily note", isOn: $settings.logToDailyNote)
                    if settings.logToDailyNote {
                        toggleRow("Create the note if missing", isOn: $settings.createDailyNote)
                        Text("Adds a line under “## Pomodoro” in today's daily note, using your Daily Notes / Periodic Notes folder and date format. Created notes are empty — your template won't apply.")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.horizontal, 14).padding(.bottom, 8)
                    }
                    if settings.vaultPath.isEmpty == false {
                        HStack {
                            Text(taskStore.lastError ?? "\(taskStore.tasks.count) open tasks")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Button("Rescan") { Task { await taskStore.refresh() } }
                        }
                        .padding(.horizontal, 14).padding(.vertical, 8)
                    }
                }
            }
            .padding(24)
        }
        .onChange(of: settings.focusMinutes) { engine.refreshFromSettings() }
        .onChange(of: settings.shortBreakMinutes) { engine.refreshFromSettings() }
        .onChange(of: settings.longBreakMinutes) { engine.refreshFromSettings() }
    }

    private func chooseVault() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use as vault"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.vaultPath = url.path
        Task { await taskStore.refresh() }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(1.5)
                .foregroundStyle(Theme.textSecondary)
                .padding(.bottom, 10)
            VStack(spacing: 0) { content() }
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.cardStroke))
        }
    }

    private func stepperRow(_ label: String, value: Binding<Int>, range: ClosedRange<Int>,
                            unit: String, tint: Color) -> some View {
        HStack {
            Text(label).font(.system(size: 14)).foregroundStyle(Theme.textPrimary)
            Spacer()
            Text(unit.isEmpty ? "\(value.wrappedValue)" : "\(value.wrappedValue) \(unit)")
                .font(.system(size: 14, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .frame(minWidth: 56, alignment: .trailing)
            Stepper("", value: value, in: range).labelsHidden()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Divider().background(Theme.cardStroke) }
    }

    private func toggleRow(_ label: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(label).font(.system(size: 14)).foregroundStyle(Theme.textPrimary)
            Spacer()
            Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch).tint(Theme.accent(for: .focus))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
