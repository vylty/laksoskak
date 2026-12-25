//
//  LCCardBackground.swift
//  LC-COMBINED: the four app card styles.
//

import SwiftUI

struct LCCardBackground: View {
    /// The app icon's color, or the theme's.
    var base: Color
    var dynamic: Bool
    var shape: RoundedRectangle
    @ObservedObject private var style = LCStyle.shared

    var body: some View {
        card
            .opacity(style.data.cardOpacity)
            .shadow(color: style.data.glow ? base.opacity(0.7) : .clear, radius: 8)
    }

    @ViewBuilder private var card: some View {
        switch style.data.card {
        case .soft:
            shape.fill(base.opacity(dynamic ? 0.5 : 0.25))
        case .gradient:
            shape.fill(LinearGradient(colors: [base.lcDeep(), dynamic ? base.lcDeep(hueShift: 0.12) : style.color2.lcDeep()],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
        case .glass:
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(base.opacity(0.15)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
        case .outline:
            shape.fill(Color(UIColor.systemBackground).opacity(0.65))
                .overlay(shape.strokeBorder(style.gradient, lineWidth: 2))
        }
    }
}
