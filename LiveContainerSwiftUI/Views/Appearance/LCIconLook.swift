//
//  LCIconLook.swift
//  LC-COMBINED: recolors app icons, like the Home Screen's Customize menu.
//  SideInstaller compiles this same file through a symlink.
//

import SwiftUI
import UIKit

/// Pass the picture through image(_:) for "tinted", apply the modifier for "dark" and "clear",
/// then clip to the icon shape.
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
        default:
            content
        }
    }

    /// The iOS 27 tinted look: a deep background in the tint with a bright symbol.
    /// Returns the source unchanged for every other look.
    func image(_ source: UIImage) -> UIImage {
        guard look == "tinted" else { return source }
        if let hit = Self.cache.object(forKey: source), hit.tint == tint { return hit.image }
        let result = Self.tinted(source, tint: tint) ?? source
        Self.cache.setObject(Entry(tint: tint, image: result), forKey: source)
        return result
    }

    /// A picture to preview the looks with.
    static let sample: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 216, height: 216), format: format).image { context in
            let colors = [UIColor.systemBlue.cgColor, UIColor.systemTeal.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: nil, colors: colors, locations: nil) {
                context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 216), options: [])
            }
            let symbol = UIImage(systemName: "cloud.sun.fill",
                                 withConfiguration: UIImage.SymbolConfiguration(pointSize: 96))?
                .withTintColor(.white, renderingMode: .alwaysOriginal)
            if let symbol {
                symbol.draw(at: CGPoint(x: (216 - symbol.size.width) / 2, y: (216 - symbol.size.height) / 2))
            }
        }
    }()

    private final class Entry {
        let tint: String
        let image: UIImage
        init(tint: String, image: UIImage) { self.tint = tint; self.image = image }
    }

    // NSCache is thread-safe.
    nonisolated(unsafe) private static let cache = NSCache<UIImage, Entry>()

    /// Icons are flat pictures, so the symbol is found by how far each pixel is
    /// from the background, which is read from strips near the left and right edges.
    private static func tinted(_ source: UIImage, tint: String) -> UIImage? {
        let n = 216
        var pixels = [UInt8](repeating: 0, count: n * n * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: n, height: n, bitsPerComponent: 8,
                                          bytesPerRow: n * 4, space: space, bitmapInfo: info) else { return false }
            context.translateBy(x: 0, y: CGFloat(n))
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            source.draw(in: CGRect(x: 0, y: 0, width: n, height: n))
            UIGraphicsPopContext()
            return true
        }
        guard drawn else { return nil }

        func rgb(_ x: Int, _ y: Int) -> SIMD3<Double> {
            let i = (y * n + x) * 4
            let alpha = max(Double(pixels[i + 3]), 1)
            return SIMD3(Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2])) / alpha
        }
        let edges = [8, 20, n - 21, n - 9]
        func median(_ rows: Range<Int>) -> SIMD3<Double> {
            var result = SIMD3<Double>()
            for channel in 0..<3 {
                let values = rows.flatMap { y in edges.map { rgb($0, y)[channel] } }.sorted()
                result[channel] = values[values.count / 2]
            }
            return result
        }
        let top = median(24..<72)
        let bottom = median((n - 72)..<(n - 24))
        func background(_ y: Int) -> SIMD3<Double> {
            top + (bottom - top) * min(max(Double(y - 48) / Double(n - 96), 0), 1)
        }
        // Artwork with no plain background is shaded by brightness instead.
        var spread = 0.0
        // How far the symbol stands out, so fainter background patterns stay faint.
        var farthest = 0.3
        for y in 0..<n {
            for x in 0..<n {
                let difference = rgb(x, y) - background(y)
                farthest = max(farthest, ((difference * difference).sum() / 3).squareRoot())
            }
        }
        for y in 24..<(n - 24) {
            for x in edges {
                let difference = rgb(x, y) - background(y)
                spread += abs(difference.x) + abs(difference.y) + abs(difference.z)
            }
        }
        let photo = spread / Double((n - 48) * edges.count * 3) > 0.18

        var hue: CGFloat = 0, saturation: CGFloat = 0
        UIColor(color(tint)).getHue(&hue, saturation: &saturation, brightness: nil, alpha: nil)
        func shade(_ s: CGFloat, _ b: CGFloat) -> SIMD3<Double> {
            var r: CGFloat = 0, g: CGFloat = 0, blue: CGFloat = 0
            UIColor(hue: hue, saturation: s, brightness: b, alpha: 1).getRed(&r, green: &g, blue: &blue, alpha: nil)
            return SIMD3(Double(r), Double(g), Double(blue))
        }
        // Near zero saturation the whole icon goes gray.
        let strength = min(max((saturation - 0.04) / 0.56, 0), 1)
        let back = shade(strength, 0.09 + 0.14 * strength)
        let light = shade(saturation * 0.75, 1)
        let deep = shade(saturation, 0.62)

        for y in 0..<n {
            let bg = background(y)
            let glyph = light + (deep - light) * (Double(y) / Double(n - 1))
            for x in 0..<n {
                let p = rgb(x, y)
                let value: Double
                if photo {
                    value = p.x * 0.299 + p.y * 0.587 + p.z * 0.114
                } else {
                    let difference = p - bg
                    let distance = ((difference * difference).sum() / 3).squareRoot()
                    value = pow(min(max((distance - 0.04) / (farthest * 0.9 - 0.04), 0), 1), 1.2)
                }
                let i = (y * n + x) * 4
                let out = (back + (glyph - back) * min(value, 1)) * Double(pixels[i + 3])
                for channel in 0..<3 { pixels[i + channel] = UInt8(min(max(out[channel], 0), 255)) }
            }
        }
        return pixels.withUnsafeMutableBytes { buffer -> UIImage? in
            CGContext(data: buffer.baseAddress, width: n, height: n, bitsPerComponent: 8,
                      bytesPerRow: n * 4, space: space, bitmapInfo: info)?
                .makeImage().map { UIImage(cgImage: $0) }
        }
    }

    static func color(_ hex: String) -> Color {
        let v = UInt32(hex, radix: 16) ?? 0x8E5BFF
        return Color(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255,
                     blue: Double(v & 255) / 255)
    }
}
