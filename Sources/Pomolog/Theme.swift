import SwiftUI

/// Centralized look & feel. Each session kind gets its own accent + background
/// gradient so the whole window shifts mood as you move focus → break.
enum Theme {
    static func accent(for kind: SessionKind) -> Color {
        switch kind {
        case .focus: Color(red: 0.98, green: 0.42, blue: 0.41)        // warm coral
        case .shortBreak: Color(red: 0.30, green: 0.78, blue: 0.62)   // mint
        case .longBreak: Color(red: 0.36, green: 0.62, blue: 0.96)    // blue
        }
    }

    static func accentSecondary(for kind: SessionKind) -> Color {
        switch kind {
        case .focus: Color(red: 0.96, green: 0.62, blue: 0.32)
        case .shortBreak: Color(red: 0.36, green: 0.86, blue: 0.78)
        case .longBreak: Color(red: 0.52, green: 0.44, blue: 0.96)
        }
    }

    static func background(for kind: SessionKind) -> LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.07, green: 0.07, blue: 0.10),
                accent(for: kind).opacity(0.18),
                Color(red: 0.05, green: 0.05, blue: 0.08)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func ringGradient(for kind: SessionKind) -> AngularGradient {
        AngularGradient(
            colors: [accent(for: kind), accentSecondary(for: kind), accent(for: kind)],
            center: .center
        )
    }

    static let card = Color.white.opacity(0.06)
    static let cardStroke = Color.white.opacity(0.10)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.55)
}

/// Time formatting kept free of UI so it can be unit-tested.
enum TimeFormat {
    /// `1500` → `"25:00"`, `3725` → `"62:05"`.
    static func clock(_ totalSeconds: Int) -> String {
        let s = max(0, totalSeconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    /// Human total like `"1h 25m"` or `"45m"` or `"30s"`.
    static func duration(_ totalSeconds: Int) -> String {
        let s = max(0, totalSeconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m" }
        return "\(sec)s"
    }
}
