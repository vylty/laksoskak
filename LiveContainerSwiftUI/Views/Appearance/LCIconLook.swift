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

    /// The iOS 27 tinted look: a deep background in the tint with a bright glass symbol.
    /// `corner` is the icon shape's radius as a part of its side, for the lit rim.
    /// Returns the source unchanged for every other look.
    func image(_ source: UIImage, corner: Double = 23.0 / 86) -> UIImage {
        guard look == "tinted" else { return source }
        let key = "\(tint) \(corner)"
        if let hit = Self.cache.object(forKey: source), hit.key == key { return hit.image }
        let result = Self.tinted(source, tint: tint, corner: corner) ?? source
        Self.cache.setObject(Entry(key: key, image: result), forKey: source)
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
        let key: String
        let image: UIImage
        init(key: String, image: UIImage) { self.key = key; self.image = image }
    }

    // NSCache is thread-safe.
    nonisolated(unsafe) private static let cache = NSCache<UIImage, Entry>()

    /// Icons are flat pictures, so the symbol is found by how far each pixel is
    /// from the background, which is read from strips near the left and right edges.
    /// The glass is painted on: bright edges, a soft shadow and a lit rim.
    private static func tinted(_ source: UIImage, tint: String, corner: Double) -> UIImage? {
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
        let left = [8, 20], right = [n - 21, n - 9]
        let edges = left + right
        func median(_ rows: Range<Int>, _ columns: [Int]) -> SIMD3<Double> {
            var result = SIMD3<Double>()
            for channel in 0..<3 {
                let values = rows.flatMap { y in columns.map { rgb($0, y)[channel] } }.sorted()
                result[channel] = values[values.count / 2]
            }
            return result
        }
        let upper = 24..<72, lower = (n - 72)..<(n - 24)
        let topLeft = median(upper, left), bottomLeft = median(lower, left)
        let topRight = median(upper, right), bottomRight = median(lower, right)
        // Blended between the four corners, so gradient backgrounds count as plain.
        func background(_ x: Int, _ y: Int) -> SIMD3<Double> {
            let down = min(max(Double(y - 48) / Double(n - 96), 0), 1)
            let across = min(max(Double(x - 14) / Double(n - 29), 0), 1)
            let near = topLeft + (bottomLeft - topLeft) * down
            let far = topRight + (bottomRight - topRight) * down
            return near + (far - near) * across
        }
        // Artwork with no plain background is shaded by brightness instead.
        var spread = 0.0
        for y in 24..<(n - 24) {
            for x in edges {
                let difference = rgb(x, y) - background(x, y)
                spread += abs(difference.x) + abs(difference.y) + abs(difference.z)
            }
        }
        let photo = spread / Double((n - 48) * edges.count * 3) > 0.18
        // How far the symbol stands out, so fainter background patterns stay faint.
        var distances = [Double](repeating: 0, count: n * n)
        for y in 0..<n {
            for x in 0..<n {
                let difference = rgb(x, y) - background(x, y)
                distances[y * n + x] = ((difference * difference).sum() / 3).squareRoot()
            }
        }
        let farthest = max(distances.max() ?? 0, 0.3)
        /// 0 for background, 1 for symbol.
        var cover = [Double](repeating: 0, count: n * n)
        for y in 0..<n {
            for x in 0..<n {
                if photo {
                    let p = rgb(x, y)
                    cover[y * n + x] = min(p.x * 0.299 + p.y * 0.587 + p.z * 0.114, 1)
                } else {
                    let value = (distances[y * n + x] - 0.04) / (farthest * 0.9 - 0.04)
                    cover[y * n + x] = pow(min(max(value, 0), 1), 1.2)
                }
            }
        }
        /// The symbol moved right and down.
        func moved(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Double {
            cover[min(max(y - dy, 0), n - 1) * n + min(max(x - dx, 0), n - 1)]
        }

        var hue: CGFloat = 0, saturation: CGFloat = 0
        UIColor(color(tint)).getHue(&hue, saturation: &saturation, brightness: nil, alpha: nil)
        func shade(_ s: CGFloat, _ b: CGFloat) -> SIMD3<Double> {
            var r: CGFloat = 0, g: CGFloat = 0, blue: CGFloat = 0
            UIColor(hue: hue, saturation: s, brightness: b, alpha: 1).getRed(&r, green: &g, blue: &blue, alpha: nil)
            return SIMD3(Double(r), Double(g), Double(blue))
        }
        // Near zero saturation the whole icon goes gray.
        let strength = min(max((saturation - 0.04) / 0.56, 0), 1)
        // The picked color stays soft in its swatch; the icons push it further.
        // The curve keeps middle strengths from looking washed out.
        let vivid = pow(strength, 0.4)
        let back = shade(vivid, 0.11 + 0.23 * strength)
        let light = shade(vivid * 0.92, 1)
        let deep = shade(vivid, 0.88)
        let shine = shade(vivid * 0.35, 1)
        let radius = min(max(corner, 0), 0.5) * Double(n)

        for y in 0..<n {
            let down = Double(y) / Double(n - 1)
            let glyph = light + (deep - light) * (down * down)
            for x in 0..<n {
                let value = cover[y * n + x]
                let shadow = max((moved(x, y, 0, 3) + moved(x, y, 0, 6) + moved(x, y, 2, 8) + moved(x, y, -2, 8)) / 4 - value, 0)
                let behind = back * ((1.2 - 0.35 * down) * (1 - 0.45 * shadow))
                var out = behind + (glyph - behind) * value
                // Light catches the top edges, and a little of the bottom ones.
                let upperEdge = max(value - moved(x, y, 2, 3), 0)
                let lowerEdge = max(value - moved(x, y, -1, -2), 0)
                out += (shine - out) * min(upperEdge * 0.85 + lowerEdge * 0.45, 1)
                // The rim, following the rounded icon shape.
                let qx = abs(Double(x) + 0.5 - Double(n) / 2) - (Double(n) / 2 - radius)
                let qy = abs(Double(y) + 0.5 - Double(n) / 2) - (Double(n) / 2 - radius)
                let outside = (pow(max(qx, 0), 2) + pow(max(qy, 0), 2)).squareRoot()
                let depth = radius - outside - min(max(qx, qy), 0)
                let rim = min(max(1 - depth / 3, 0), 1) * (0.2 + 0.45 * abs(Double(x + y + 1) / Double(n) - 1))
                out += (light - out) * rim

                let i = (y * n + x) * 4
                let alpha = Double(pixels[i + 3])
                for channel in 0..<3 { pixels[i + channel] = UInt8(min(max(out[channel], 0), 1) * alpha) }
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
