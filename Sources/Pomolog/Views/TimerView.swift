import SwiftUI

struct TimerView: View {
    @Bindable var engine: TimerEngine
    let settings: Settings
    let model: AppModel
    @Bindable var taskStore: TaskStore
    @FocusState private var taskFieldFocused: Bool

    var body: some View {
        VStack(spacing: 28) {
            header
            ring
            taskSection
            controls
            Spacer(minLength: 0)
        }
        .padding(.top, 36)
        .padding(.horizontal, 28)
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text(engine.kind.title.uppercased())
                .font(.system(size: 13, weight: .bold))
                .tracking(3)
                .foregroundStyle(Theme.accent(for: engine.kind))
            SessionDots(filled: engine.focusCountInCycle, total: settings.sessionsBeforeLongBreak, kind: engine.kind)
        }
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(Theme.cardStroke, lineWidth: 14)

            Circle()
                .trim(from: 0, to: engine.progress)
                .stroke(
                    Theme.ringGradient(for: engine.kind),
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.1), value: engine.progress)
                .shadow(color: Theme.accent(for: engine.kind).opacity(0.5), radius: 12)

            VStack(spacing: 4) {
                Text(TimeFormat.clock(engine.displaySeconds))
                    .font(.system(size: 64, weight: .thin, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
                Text(stateLabel)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(width: 240, height: 240)
        .overlay {
            if let est = estimateProgress {
                EstimateRing(progress: est, kind: engine.kind)
                    .frame(width: 264, height: 264)
                    .allowsHitTesting(false)
            }
        }
        .padding(.vertical, 4)
    }

    /// Task-vs-estimate progress for the linked vault task (nil without an estimate).
    private var estimateProgress: EstimateProgress? {
        guard let ref = engine.linkedTask, let t = taskStore.live(ref) else { return nil }
        let inFlight = engine.kind == .focus && engine.phase != .idle
        return EstimateProgress(done: t.line.pomodoros, estimate: t.line.estimate,
                                current: inFlight ? engine.progress : 0)
    }

    private var stateLabel: String {
        let base = switch engine.phase {
        case .running: "in progress"
        case .paused: "paused"
        case .idle: "ready"
        }
        if let est = estimateProgress { return base + " · " + est.label }
        return base
    }

    private var taskSection: some View {
        VStack(spacing: 8) {
            taskField
            if engine.kind == .focus, let ref = engine.linkedTask {
                linkedRow(ref)
            }
            if let err = taskStore.lastError, settings.vaultPath.isEmpty == false {
                Text(err)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.accent(for: .focus))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
            }
        }
    }

    private var taskField: some View {
        HStack(spacing: 10) {
            Image(systemName: engine.linkedTask == nil ? "checkmark.circle" : "link")
                .foregroundStyle(engine.linkedTask == nil ? Theme.textSecondary : Theme.accent(for: .focus))
            TextField("What are you working on?", text: $engine.taskName)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .focused($taskFieldFocused)
                .onSubmit { taskFieldFocused = false }
                // Typing over a linked title detaches it: it's a different task now.
                .onChange(of: engine.taskName) {
                    if let ref = engine.linkedTask, engine.taskName != ref.title { model.unlinkTask() }
                }
            if taskStore.isConfigured {
                Button {
                    taskStore.showPicker.toggle()
                    if taskStore.showPicker { Task { await taskStore.refresh() } }
                } label: {
                    Image(systemName: "list.bullet.rectangle")
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Pick a task from Obsidian")
                .popover(isPresented: $taskStore.showPicker, arrowEdge: .bottom) {
                    TaskPicker(model: model, taskStore: taskStore)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.cardStroke))
        .opacity(engine.kind == .focus ? 1 : 0.4)
        .disabled(engine.kind != .focus)
    }

    private func linkedRow(_ ref: TaskRef) -> some View {
        let live = taskStore.live(ref)
        let est = live?.line.estimate
        let done = live?.line.pomodoros ?? 0
        return HStack(spacing: 10) {
            Text(((ref.path as NSString).lastPathComponent as NSString).deletingPathExtension)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            if live != nil {
                estimateControl(est: est, done: done)
            }
            Spacer()
            Button("Mark done") { model.markLinkedTaskDone() }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent(for: .shortBreak))
                .help(live?.line.isRecurring == true
                      ? "Recurring: tick it in Obsidian so the next one is created"
                      : "Tick the task in your vault")
                .disabled(live?.line.isRecurring == true)
        }
        .padding(.horizontal, 6)
    }

    /// −/+ control that edits the `🍅 done/estimate` on the task line.
    @ViewBuilder
    private func estimateControl(est: Int?, done: Int) -> some View {
        if let est {
            HStack(spacing: 6) {
                Button { model.setLinkedEstimate(est > 1 ? est - 1 : nil) } label: { Image(systemName: "minus.circle") }
                    .help(est > 1 ? "Lower estimate" : "Remove estimate")
                Text("🍅 \(done)/\(est)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                Button { model.setLinkedEstimate(min(est + 1, 99)) } label: { Image(systemName: "plus.circle") }
                    .help("Raise estimate")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.textSecondary)
            .disabled(taskStore.isWriting)
        } else {
            Button("+ estimate") { model.setLinkedEstimate(max(1, done + 1)) }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .help("Set how many pomodoros this task should take (writes 🍅 to the note)")
                .disabled(taskStore.isWriting)
        }
    }

    private var controls: some View {
        HStack(spacing: 18) {
            CircleButton(system: "stop.fill", size: 48, tint: Theme.textSecondary) {
                engine.stop()
            }
            .disabled(engine.phase == .idle)
            .opacity(engine.phase == .idle ? 0.35 : 1)

            CircleButton(
                system: engine.isRunning ? "pause.fill" : "play.fill",
                size: 76,
                tint: Theme.accent(for: engine.kind),
                prominent: true
            ) {
                engine.primaryAction()
            }

            CircleButton(system: "forward.fill", size: 48, tint: Theme.textSecondary) {
                engine.skip()
            }
        }
    }
}

private struct SessionDots: View {
    let filled: Int
    let total: Int
    let kind: SessionKind

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<total, id: \.self) { i in
                Circle()
                    .fill(i < (filled % total == 0 && filled > 0 ? total : filled % total)
                          ? Theme.accent(for: kind) : Theme.cardStroke)
                    .frame(width: 7, height: 7)
            }
        }
    }
}

private struct CircleButton: View {
    let system: String
    let size: CGFloat
    let tint: Color
    var prominent: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(prominent ? AnyShapeStyle(tint) : AnyShapeStyle(Theme.card))
                    .overlay(Circle().stroke(Theme.cardStroke))
                Image(systemName: system)
                    .font(.system(size: size * 0.34, weight: .bold))
                    .foregroundStyle(prominent ? .black.opacity(0.85) : tint)
            }
            .frame(width: size, height: size)
            .shadow(color: prominent ? tint.opacity(0.5) : .clear, radius: 14)
        }
        .buttonStyle(.plain)
    }
}

private struct TaskPicker: View {
    let model: AppModel
    @Bindable var taskStore: TaskStore

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search tasks", text: $taskStore.query).textFieldStyle(.plain)
                if taskStore.isScanning { ProgressView().controlSize(.small) }
                Button { Task { await taskStore.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.plain)
            }
            .padding(10)
            Divider()
            let items = taskStore.filtered
            if items.isEmpty {
                Text(taskStore.isScanning ? "Scanning vault…" : "No open tasks found")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(items.prefix(200)) { task in
                            Button { model.link(task) } label: { row(task) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .frame(width: 340, height: 360)
    }

    private func row(_ t: VaultTask) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t.line.title).font(.system(size: 13)).lineLimit(2)
            HStack(spacing: 8) {
                Text(t.fileName).lineLimit(1)
                if let due = t.line.due { Text("📅 \(due)") }
                if t.line.pomodoros > 0 || t.line.estimate != nil {
                    Text("🍅 \(t.line.pomodoros)" + (t.line.estimate.map { "/\($0)" } ?? ""))
                }
                if t.line.isRecurring { Text("🔁") }
            }
            .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Thin outer ring: one segment per estimated pomodoro (continuous arc past 12).
private struct EstimateRing: View {
    let progress: EstimateProgress
    let kind: SessionKind

    private var tint: Color {
        progress.isComplete ? Theme.accent(for: .shortBreak) : Theme.accent(for: kind)
    }

    var body: some View {
        ZStack {
            if progress.usesSegments {
                ForEach(0..<progress.segmentCount, id: \.self) { i in
                    SegmentArc(index: i, count: progress.segmentCount)
                        .stroke(Theme.cardStroke, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    SegmentArc(index: i, count: progress.segmentCount)
                        .trim(from: 0, to: progress.fill(forSegment: i))
                        .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                }
            } else {
                Circle().stroke(Theme.cardStroke, lineWidth: 4)
                Circle()
                    .trim(from: 0, to: progress.fraction)
                    .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: progress.done)
    }
}

/// One arc of an n-way split circle, starting at 12 o'clock, with a small gap.
private struct SegmentArc: Shape {
    let index: Int
    let count: Int

    func path(in rect: CGRect) -> Path {
        let slice = 360.0 / Double(count)
        let gap = count > 1 ? min(8.0, slice * 0.3) : 0
        let start = -90 + slice * Double(index) + gap / 2
        let end = -90 + slice * Double(index + 1) - gap / 2
        var p = Path()
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2,
                 startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
        return p
    }
}
