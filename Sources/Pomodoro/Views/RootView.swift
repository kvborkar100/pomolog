import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case timer, history, settings
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .timer: "timer"
        case .history: "chart.bar.fill"
        case .settings: "slider.horizontal.3"
        }
    }
    var label: String { rawValue.capitalized }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let engine = model.engine
        let tab = model.tab
        ZStack {
            Theme.background(for: engine.kind)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.6), value: engine.kind)

            VStack(spacing: 0) {
                Group {
                    switch tab {
                    case .timer: TimerView(engine: engine, settings: model.settings, model: model, taskStore: model.taskStore)
                    case .history: HistoryView(state: model.historyState, taskStore: model.taskStore).environment(model.store)
                    case .settings: SettingsView(settings: model.settings, engine: engine, taskStore: model.taskStore)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)

                TabBar(tab: Binding(get: { model.tab }, set: { model.tab = $0 }), kind: engine.kind)
            }
        }
        .frame(minWidth: 400, minHeight: 640)
        .preferredColorScheme(.dark)
    }
}

private struct TabBar: View {
    @Binding var tab: Tab
    let kind: SessionKind

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases) { item in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { tab = item }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.icon)
                            .font(.system(size: 16, weight: .semibold))
                        Text(item.label)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(tab == item ? Theme.accent(for: kind) : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.cardStroke).frame(height: 1)
        }
    }
}
