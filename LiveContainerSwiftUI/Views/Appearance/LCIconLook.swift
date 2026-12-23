//
//  LCIconLook.swift
//  LC-COMBINED: recolors and textures app icons, like the Home Screen's Customize menu.
//  SideInstaller compiles this same file through a symlink.
//

import SwiftUI
import UIKit

/// Apply before clipping the icon to its shape.
struct LCIconLook: ViewModifier {
    /// "original", "dark", "clear" or "tinted"
    var look: String
    /// RRGGBB, used by "tinted"
    var tint: String
    /// "none", "gloss", "grain", "stripes", "dots" or "gradient"
    var texture: String
    /// Both colors of the "gradient" texture.
    var colors: [Color]

    func body(content: Content) -> some View {
        recolored(content).overlay(textureLayer.allowsHitTesting(false))
    }

    @ViewBuilder private func recolored(_ content: Content) -> some View {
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

    @ViewBuilder private var textureLayer: some View {
        switch texture {
        case "gloss":
            LinearGradient(stops: [.init(color: .white.opacity(0.55), location: 0),
                                   .init(color: .white.opacity(0.12), location: 0.45),
                                   .init(color: .clear, location: 0.5)],
                           startPoint: .top, endPoint: .bottom)
        case "grain":
            Image(uiImage: Self.noise).resizable(resizingMode: .tile)
        case "stripes":
            Canvas { context, size in
                var path = Path()
                for x in stride(from: -size.height, to: size.width, by: 7) {
                    path.move(to: CGPoint(x: x, y: size.height))
                    path.addLine(to: CGPoint(x: x + size.height, y: 0))
                }
                context.stroke(path, with: .color(.white.opacity(0.28)), lineWidth: 2)
            }
        case "dots":
            Canvas { context, size in
                for y in stride(from: 3, to: size.height, by: 6) {
                    for x in stride(from: 3, to: size.width, by: 6) {
                        context.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)),
                                     with: .color(.white.opacity(0.45)))
                    }
                }
            }
        case "gradient":
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(0.8)
                .blendMode(.overlay)
        default:
            EmptyView()
        }
    }

    static func color(_ hex: String) -> Color {
        let v = UInt32(hex, radix: 16) ?? 0x8E5BFF
        return Color(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255,
                     blue: Double(v & 255) / 255)
    }

    private static let noise: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: CGSize(width: 48, height: 48), format: format).image { context in
            for y in 0..<96 {
                for x in 0..<96 {
                    UIColor(white: .random(in: 0...1), alpha: 0.22).setFill()
                    context.fill(CGRect(x: CGFloat(x) / 2, y: CGFloat(y) / 2, width: 0.5, height: 0.5))
                }
            }
        }
    }()
}
