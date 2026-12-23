//
//  LCIconLook.swift
//  LC-COMBINED: recolors app icons, like the Home Screen's Customize menu.
//  SideInstaller compiles this same file through a symlink.
//

import SwiftUI

/// Apply before clipping the icon to its shape.
struct LCIconLook: ViewModifier {
    /// "original", "dark", "clear" or "tinted"
    var look: String
    /// RRGGBB, used by "tinted"
    var tint: String

    func body(content: Content) -> some View {
        switch look {
        case "dark":
            content.brightness(-0.2).contrast(1.2)
        case "clear":
            content.grayscale(1).opacity(0.65).background(.ultraThinMaterial)
        case "tinted":
            content.grayscale(1).brightness(0.12).colorMultiply(Self.color(tint))
        default:
            content
        }
    }

    static func color(_ hex: String) -> Color {
        let v = UInt32(hex, radix: 16) ?? 0x8E5BFF
        return Color(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255,
                     blue: Double(v & 255) / 255)
    }
}
