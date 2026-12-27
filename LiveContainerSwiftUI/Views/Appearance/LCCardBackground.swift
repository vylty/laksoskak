//
//  LCCardBackground.swift
//  LC-COMBINED: the four app card styles, and how their buttons feel.
//

import SwiftUI

struct LCCardBackground: View {
    /// The app icon's color, or the theme's.
    var base: Color
    var dynamic: Bool
    var shape: RoundedRectangle
    /// Where the icon sits on the card: the soft and glass styles are lit from there.
    var light = UnitPoint(x: 0.12, y: 0.5)
    var reach: CGFloat = 230
    @ObservedObject private var style = LCStyle.shared
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        card
            .opacity(style.data.cardOpacity)
            .shadow(color: style.data.glow ? base.opacity(0.7) : .clear, radius: 8)
    }

    /// Cards let a wallpaper show through, and are solid otherwise.
    private var surface: Color {
        Color(UIColor.secondarySystemGroupedBackground).opacity(style.data.wallpaper == .none ? 1 : 0.72)
    }

    private func bloom(_ strength: Double) -> some View {
        // Weaker in light mode, where a dark color would swallow the text.
        let s = colorScheme == .dark ? strength : strength * 0.65
        return shape.fill(RadialGradient(colors: [base.opacity(s), base.opacity(s * 0.3), base.opacity(0)],
                                         center: light, startRadius: 0, endRadius: reach))
    }

    private func edge(_ from: Color, _ to: Color) -> some View {
        shape.strokeBorder(LinearGradient(colors: [from, to], startPoint: .topLeading, endPoint: .bottomTrailing),
                           lineWidth: 1)
    }

    @ViewBuilder private var card: some View {
        switch style.data.card {
        case .soft:
            shape.fill(surface)
                .overlay(bloom(dynamic ? 0.55 : 0.3))
                .overlay(edge(base.opacity(0.5), Color.primary.opacity(0.07)))
        case .gradient:
            shape.fill(LinearGradient(colors: [base.lcDeep(), dynamic ? base.lcDeep(hueShift: 0.12) : style.color2.lcDeep()],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(edge(Color.white.opacity(0.35), Color.white.opacity(0.05)))
        case .glass:
            shape.fill(.ultraThinMaterial)
                .overlay(bloom(dynamic ? 0.4 : 0.22))
                .overlay(edge(Color.white.opacity(0.4), Color.white.opacity(0.06)))
        case .outline:
            shape.fill(Color(UIColor.systemBackground).opacity(0.65))
                .overlay(shape.strokeBorder(style.gradient, lineWidth: 2))
        }
    }
}

/// Sinks a little while held, then springs back.
struct LCPressStyle: ButtonStyle {
    var depth: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        // Reduce Motion gets a dim instead of a movement.
        let still = UIAccessibility.isReduceMotionEnabled
        return configuration.label
            .scaleEffect(configuration.isPressed && !still ? depth : 1)
            .opacity(configuration.isPressed && still ? 0.6 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.55), value: configuration.isPressed)
    }
}
