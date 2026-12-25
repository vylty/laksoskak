//
//  LCTheme.swift
//  LC-COMBINED: color themes shared by LiveContainer and SideInstaller.
//

import SwiftUI
import UIKit

enum LCTheme: String, CaseIterable, Identifiable {
    /// Key in the app group defaults. SideInstaller reads the same one.
    static let key = "LCThemeColor"

    case original
    case green
    case darkGreen
    case yellow
    case orange
    case red
    case pink
    case purple
    case indigo
    case blue
    case cyan
    case teal
    case black
    case custom

    var id: String { rawValue }

    var name: String {
        switch self {
        case .original: return "Original"
        case .green: return "Green"
        case .darkGreen: return "Dark Green"
        case .yellow: return "Yellow"
        case .orange: return "Orange"
        case .red: return "Red"
        case .pink: return "Pink"
        case .purple: return "Purple"
        case .indigo: return "Indigo"
        case .blue: return "Blue"
        case .cyan: return "Cyan"
        case .teal: return "Teal"
        case .black: return "Black"
        case .custom: return "Custom"
        }
    }

    /// Bright accent for dark mode, deeper fill for light mode.
    private var components: (accent: (Int, Int, Int), fill: (Int, Int, Int))? {
        switch self {
        case .original, .custom: return nil
        case .green: return ((74, 208, 110), (30, 130, 62))
        case .darkGreen: return ((62, 160, 108), (18, 92, 60))
        case .yellow: return ((250, 204, 21), (150, 112, 0))
        case .orange: return ((255, 149, 44), (184, 92, 0))
        case .red: return ((255, 90, 95), (192, 40, 48))
        case .pink: return ((255, 105, 180), (190, 45, 120))
        case .purple: return ((178, 128, 255), (112, 62, 200))
        case .indigo: return ((135, 140, 255), (70, 72, 196))
        case .blue: return ((96, 167, 253), (38, 105, 237))
        case .cyan: return ((40, 212, 232), (0, 122, 142))
        case .teal: return ((45, 212, 191), (13, 118, 108))
        case .black: return ((225, 225, 230), (72, 72, 78))
        }
    }

    /// Nil keeps the system accent.
    var color: Color? {
        if self == .custom { return LCStyle.shared.color1 }
        guard let components else { return nil }
        let isBlack = self == .black
        return Color(UIColor { traits in
            let dark = traits.userInterfaceStyle == .dark
            // Black would vanish on a dark background, so it is near white there.
            let c = dark ? components.accent : (isBlack ? (20, 20, 22) : components.fill)
            return UIColor(red: CGFloat(c.0) / 255, green: CGFloat(c.1) / 255, blue: CGFloat(c.2) / 255, alpha: 1)
        })
    }

    static var current: LCTheme {
        LCTheme(rawValue: LCUtils.appGroupUserDefault.string(forKey: key) ?? "") ?? .original
    }
}
