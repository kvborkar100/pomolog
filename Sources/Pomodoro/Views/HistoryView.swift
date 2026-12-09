import SwiftUI

struct HistoryView: View {
    @Environment(SessionStore.self) private var store
    @Bindable var state: HistoryState
    let taskStore: TaskStore

    private var focusSessions: [Session] { store.focusSessions }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("History")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 16)

            stats
                .padding(.horizontal, 24)
                .padding(.bottom, 14)

            Picker("Group", selection: $state.mode) {
                ForEach(HistoryState.Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 24)
            .padding(.bottom, 14)

            if focusSessions.isEmpty {
                emptyState
            } else if state.mode == .task {
                taskList
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 22, pinnedViews: [.sectionHeaders]) {
                        ForEach(grouped, id: \.0) { day, items in
                            Section {
                                ForEach(items) { item in
                                    SessionRow(session: item)
                                        .contextMenu {
                                            Button("Delete", role: .destructive) { store.delete(item) }
                                        }
                                }
                            } header: {
                                Text(day)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 4)
                                    .background(.ultraThinMaterial.opacity(0.0))
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                }
            }
        }
    }

    private var taskList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(TaskGrouping.group(focusSessions)) { group in
                    VStack(spacing: 6) {
                        Button { withAnimation(.easeInOut(duration: 0.2)) { state.toggle(group.id) } } label: {
                            TaskGroupRow(group: group, live: group.ref.flatMap { taskStore.live($0) },
                                         expanded: state.expanded.contains(group.id))
                        }
                        .buttonStyle(.plain)

                        if state.expanded.contains(group.id) {
                            ForEach(group.sessions) { item in
                                SessionRow(session: item, showDate: true, showTask: false)
                                    .contextMenu {
                                        Button("Delete", role: .destructive) { store.delete(item) }
                                    }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
    }

    private var stats: some View {
        HStack(spacing: 12) {
            StatCard(value: "\(todayCount)", label: "Today", system: "flame.fill",
                     tint: Theme.accent(for: .focus))
            StatCard(value: "\(focusSessions.count)", label: "Total", system: "checkmark.seal.fill",
                     tint: Theme.accent(for: .longBreak))
            StatCard(value: TimeFormat.duration(totalFocusSeconds), label: "Focused", system: "clock.fill",
                     tint: Theme.accent(for: .shortBreak))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "leaf.fill")
                .font(.system(size: 34))
                .foregroundStyle(Theme.textSecondary)
            Text("No focus sessions yet")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
            Text("Start your first pomodoro to see it here.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary.opacity(0.7))
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Derived

    private var todayCount: Int {
        focusSessions.filter { Calendar.current.isDateInToday($0.completedAt) && $0.wasCompleted }.count
    }

    private var totalFocusSeconds: Int {
        focusSessions.reduce(0) { $0 + $1.actualSeconds }
    }

    private var grouped: [(String, [Session])] {
        let cal = Calendar.current
        let groups = Dictionary(grouping: focusSessions) { cal.startOfDay(for: $0.completedAt) }
        let fmt = DateFormatter()
        fmt.dateFormat = "EEEE, MMM d"
        return groups.keys.sorted(by: >).map { key in
            let label = cal.isDateInToday(key) ? "Today"
                : cal.isDateInYesterday(key) ? "Yesterday"
                : fmt.string(from: key)
            return (label, groups[key] ?? [])
        }
    }
}

private struct StatCard: View {
    let value: String
    let label: String
    let system: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: system).foregroundStyle(tint).font(.system(size: 15))
            Text(value).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.textPrimary)
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.cardStroke))
    }
}

private struct TaskGroupRow: View {
    let group: TaskGroup
    /// Current vault copy if the task is still open (for 🍅 progress).
    let live: VaultTask?
    let expanded: Bool

    private var subtitle: String {
        var parts: [String] = []
        if let ref = group.ref {
            parts.append(((ref.path as NSString).lastPathComponent as NSString).deletingPathExtension)
        }
        parts.append("\(group.completedCount) \(group.completedCount == 1 ? "session" : "sessions")")
        parts.append(relative(group.lastWorkedAt))
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: group.isLinked ? "link" : "checkmark.circle")
                .font(.system(size: 13))
                .foregroundStyle(group.isLinked ? Theme.accent(for: .focus) : Theme.textSecondary)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 3) {
                Text(group.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(TimeFormat.duration(group.totalSeconds))
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                if let est = live?.line.estimate {
                    Text("🍅 \(live?.line.pomodoros ?? 0)/\(est)")
                        .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                }
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.textSecondary)
                .rotationEffect(.degrees(expanded ? 90 : 0))
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardStroke))
        .contentShape(Rectangle())
    }

    private func relative(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "today" }
        if cal.isDateInYesterday(date) { return "yesterday" }
        let f = DateFormatter(); f.dateFormat = "MMM d"
        return f.string(from: date)
    }
}

private struct SessionRow: View {
    let session: Session
    var showDate = false
    var showTask = true

    private var time: String {
        let f = DateFormatter()
        if showDate { f.dateFormat = "MMM d, h:mm a" } else { f.timeStyle = .short; f.dateStyle = .none }
        return f.string(from: session.completedAt)
    }

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Theme.accent(for: session.kind))
                .frame(width: 9, height: 9)
                .opacity(session.wasCompleted ? 1 : 0.4)

            VStack(alignment: .leading, spacing: 3) {
                if showTask {
                    Text(session.taskName)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                }
                Text(session.wasCompleted ? time : "\(time) · stopped early")
                    .font(showTask ? .system(size: 11) : .system(size: 12))
                    .foregroundStyle(showTask ? Theme.textSecondary : Theme.textPrimary.opacity(0.8))
            }
            Spacer()
            Text(TimeFormat.duration(session.actualSeconds))
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.vertical, showTask ? 10 : 8)
        .padding(.horizontal, 14)
        .padding(.leading, showTask ? 0 : 14)
        .background(Theme.card.opacity(showTask ? 1 : 0.6), in: RoundedRectangle(cornerRadius: 12))
    }
}
