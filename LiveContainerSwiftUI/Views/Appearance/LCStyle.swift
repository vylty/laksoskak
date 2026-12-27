//
//  LCStyle.swift
//  LC-COMBINED: everything the user can customize, stored as one JSON blob.
//

import SwiftUI
import UIKit

enum LCWallpaperKind: String, Codable, CaseIterable, Identifiable {
    case none, gradient, aurora, photo, tendies
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
}

enum LCCardStyle: String, Codable, CaseIterable, Identifiable {
    case soft, gradient, glass, outline
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
}

enum LCAppLayout: String, Codable, CaseIterable, Identifiable {
    case list, compact, grid
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
}

enum LCIconShape: String, Codable, CaseIterable, Identifiable {
    case rounded, circle, square
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var radiusFactor: CGFloat {
        switch self {
        case .rounded: return 0.2667
        case .circle: return 0.5
        case .square: return 0.06
        }
    }
}

enum LCFontStyle: String, Codable, CaseIterable, Identifiable {
    case standard, rounded, serif, mono
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var design: Font.Design {
        switch self {
        case .standard: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        case .mono: return .monospaced
        }
    }
}

enum LCButtonShape: String, Codable, CaseIterable, Identifiable {
    case pill, rounded, square
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var radius: CGFloat {
        switch self {
        case .pill: return 16
        case .rounded: return 9
        case .square: return 2
        }
    }
}

enum LCTabIcons: String, Codable, CaseIterable, Identifiable {
    case standard, playful, shapes, gamer, space
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    /// SF Symbols for Sources, Apps, Tweaks, Settings. All exist on iOS 15.
    var symbols: [String] {
        switch self {
        case .standard: return ["books.vertical", "square.stack.3d.up.fill", "wrench.and.screwdriver", "gearshape.fill"]
        case .playful: return ["sparkles", "square.grid.2x2.fill", "wand.and.stars", "slider.horizontal.3"]
        case .shapes: return ["circle.fill", "square.fill", "triangle.fill", "hexagon.fill"]
        case .gamer: return ["cart.fill", "gamecontroller.fill", "bolt.fill", "cpu"]
        case .space: return ["globe", "moon.stars.fill", "flame.fill", "gear"]
        }
    }
}

enum LCColorMode: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
}

enum LCTab: String, CaseIterable, Identifiable {
    case sources, tweaks, settings, apps
    var id: String { rawValue }
    var title: String { "lc.tabView.\(rawValue)".loc }
    /// Position in LCTabIcons.symbols.
    var iconIndex: Int {
        switch self {
        case .sources: return 0
        case .apps: return 1
        case .tweaks: return 2
        case .settings: return 3
        }
    }
    var tag: LCTabIdentifier {
        switch self {
        case .sources: return .sources
        case .tweaks: return .tweaks
        case .settings: return .settings
        case .apps: return .apps
        }
    }
    /// Without Settings there is no way back, and app links open My Apps.
    var isRequired: Bool { self == .settings || self == .apps }
}

enum LCIconColor: String, Codable, CaseIterable, Identifiable {
    case original, dark, clear, tinted
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
}

struct LCStyleData: Codable, Equatable {
    var color1 = "8E5BFF"
    var color2 = "FF5CA8"
    var angle: Double = 45
    var wallpaper = LCWallpaperKind.none
    var animateWallpaper = true
    var blur: Double = 0
    var dim: Double = 0.25
    var zoom: Double = 1
    var iconStyle = LCIconColor.original
    var iconTint = "8E5BFF"
    var card = LCCardStyle.soft
    var cardRadius: Double = 22
    var cardOpacity: Double = 1
    var glow = false
    var layout = LCAppLayout.list
    var gridColumns = 4
    var iconShape = LCIconShape.rounded
    var iconSize: Double = 60
    var font = LCFontStyle.standard
    var buttonShape = LCButtonShape.pill
    var runText = ""
    var showBundleInfo = true
    var showContainer = true
    var tabIcons = LCTabIcons.standard
    /// Shown tabs, in order. Strings, so an unknown name can't break decoding.
    var tabs = LCTab.allCases.map(\.rawValue)
    var colorMode = LCColorMode.system

    /// Keeps values usable, since share codes come from other people.
    mutating func sanitize() {
        angle = min(max(angle, 0), 360)
        blur = min(max(blur, 0), 30)
        dim = min(max(dim, 0), 0.8)
        zoom = min(max(zoom, 1), 2)
        cardRadius = min(max(cardRadius, 0), 32)
        cardOpacity = min(max(cardOpacity, 0.3), 1)
        gridColumns = min(max(gridColumns, 3), 5)
        iconSize = min(max(iconSize, 44), 72)
        runText = String(runText.prefix(10))
        var seen = Set<String>()
        tabs = tabs.filter { LCTab(rawValue: $0) != nil && seen.insert($0).inserted }
        tabs += LCTab.allCases.filter { $0.isRequired && !seen.contains($0.rawValue) }.map(\.rawValue)
    }

    /// Missing fields take their defaults, so older saves and codes keep working.
    static func decode(_ data: Data) -> LCStyleData? {
        guard let stored = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let base = try? JSONEncoder().encode(LCStyleData()),
              var merged = try? JSONSerialization.jsonObject(with: base) as? [String: Any]
        else { return nil }
        merged.merge(stored) { _, new in new }
        guard let json = try? JSONSerialization.data(withJSONObject: merged),
              var result = try? JSONDecoder().decode(LCStyleData.self, from: json)
        else { return nil }
        result.sanitize()
        return result
    }
}

struct LCTendiesItem: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var zoom = 1.0
}

final class LCStyle: ObservableObject {
    static let shared = LCStyle()
    private static let key = "LCStyleData"
    /// SideInstaller reads this one for the custom theme.
    static let customColorKey = "LCThemeCustomColor"
    private static let codePrefix = "LCSTYLE1:"

    @Published var data: LCStyleData { didSet { save() } }
    @Published private(set) var wallpaperImage: UIImage?
    /// Bumped when the .tendies in use changes, so the wallpaper reloads.
    @Published private(set) var tendiesVersion = 0
    static let tendiesFolder = LCPath.docPath.appendingPathComponent("LCAppearance/tendies")
    var hasTendies: Bool { FileManager.default.fileExists(atPath: Self.tendiesFolder.path) }

    /// Every imported wallpaper, in grid order. The one in use is copied to `tendiesFolder`.
    @Published var tendies: [LCTendiesItem] = [] { didSet { saveTendiesList() } }
    @Published private(set) var activeTendies = LCUtils.appGroupUserDefault.string(forKey: "LCTendiesActive") {
        didSet { LCUtils.appGroupUserDefault.set(activeTendies, forKey: "LCTendiesActive") }
    }
    private static let libraryFolder = LCPath.docPath.appendingPathComponent("LCAppearance/tendiesLibrary")
    private static var libraryList: URL { libraryFolder.appendingPathComponent("list.json") }

    func tendiesFolder(of item: LCTendiesItem) -> URL { Self.libraryFolder.appendingPathComponent(item.id) }

    private func saveTendiesList() {
        try? JSONEncoder().encode(tendies).write(to: Self.libraryList, options: .atomic)
    }

    private func loadTendiesList() {
        let fm = FileManager.default
        if let saved = try? Data(contentsOf: Self.libraryList),
           let list = try? JSONDecoder().decode([LCTendiesItem].self, from: saved) {
            tendies = list
        } else if hasTendies, !fm.fileExists(atPath: Self.libraryList.path) {
            // The wallpaper imported before there was a library becomes its first entry.
            let item = LCTendiesItem(name: "My wallpaper")
            try? fm.createDirectory(at: Self.libraryFolder, withIntermediateDirectories: true)
            guard (try? fm.copyItem(at: Self.tendiesFolder, to: tendiesFolder(of: item))) != nil else { return }
            tendies = [item]
            activeTendies = item.id
        }
    }

    /// Makes `item` the wallpaper. Returns what went wrong, or nil.
    @discardableResult
    func use(_ item: LCTendiesItem) -> String? {
        let fm = FileManager.default
        let copy = Self.folder.appendingPathComponent("tendies-new")
        do {
            try? fm.removeItem(at: copy)
            try fm.copyItem(at: tendiesFolder(of: item), to: copy)
            try? fm.removeItem(at: Self.tendiesFolder)
            try fm.moveItem(at: copy, to: Self.tendiesFolder)
        } catch {
            return error.localizedDescription
        }
        // Each wallpaper keeps its own zoom.
        if let old = tendies.firstIndex(where: { $0.id == activeTendies }) { tendies[old].zoom = data.zoom }
        activeTendies = item.id
        UserDefaults.standard.removeObject(forKey: LCTendies.View.guardKey)
        LCTendies.View.crashedFolder = nil
        tendiesVersion += 1
        var d = data
        d.zoom = tendies.first { $0.id == item.id }?.zoom ?? 1
        d.wallpaper = .tendies
        data = d
        return nil
    }

    func delete(_ item: LCTendiesItem) {
        try? FileManager.default.removeItem(at: tendiesFolder(of: item))
        tendies.removeAll { $0.id == item.id }
        guard activeTendies == item.id else { return }
        activeTendies = nil
        try? FileManager.default.removeItem(at: Self.tendiesFolder)
        tendiesVersion += 1
        if data.wallpaper == .tendies { data.wallpaper = .none }
    }

    /// Adds a .tendies to the library and uses it. Returns what went wrong, or nil.
    func importTendies(_ file: URL) -> String? {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("tendies-" + UUID().uuidString)
        defer { try? fm.removeItem(at: staging) }
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            guard extractUntrusted(file.path, staging.path, 500_000_000) == 0 else {
                return "That file could not be unpacked."
            }
            guard !LCTendies.bundles(in: staging).isEmpty else {
                return "This one has no animation layers (a video, or a pointer to a built-in Apple wallpaper), so it can't play here."
            }
            let item = LCTendiesItem(name: file.deletingPathExtension().lastPathComponent)
            try fm.createDirectory(at: Self.libraryFolder, withIntermediateDirectories: true)
            try fm.moveItem(at: staging, to: tendiesFolder(of: item))
            tendies.append(item)
            return use(item)
        } catch {
            return error.localizedDescription
        }
    }

    /// Bumped when a custom app icon changes, so cards reload.
    @Published private(set) var iconVersion = 0

    private static let folder = LCPath.docPath.appendingPathComponent("LCAppearance")
    private static var wallpaperURL: URL { folder.appendingPathComponent("wallpaper.jpg") }

    private init() {
        let saved = LCUtils.appGroupUserDefault.data(forKey: Self.key)
        data = saved.flatMap(LCStyleData.decode) ?? LCStyleData()
        wallpaperImage = UIImage(contentsOfFile: Self.wallpaperURL.path)
        loadTendiesList()
    }

    private func save() {
        LCUtils.appGroupUserDefault.set(try? JSONEncoder().encode(data), forKey: Self.key)
        LCUtils.appGroupUserDefault.set(data.color1, forKey: Self.customColorKey)
    }

    func iconLook(_ color: LCIconColor? = nil) -> LCIconLook {
        LCIconLook(look: (color ?? data.iconStyle).rawValue, tint: data.iconTint)
    }

    var color1: Color { Color(lcHex: data.color1) }
    var color2: Color { Color(lcHex: data.color2) }

    var gradient: LinearGradient {
        let r = data.angle * .pi / 180
        let x = cos(r) / 2, y = sin(r) / 2
        return LinearGradient(colors: [color1, color2],
                              startPoint: UnitPoint(x: 0.5 - x, y: 0.5 - y),
                              endPoint: UnitPoint(x: 0.5 + x, y: 0.5 + y))
    }

    // MARK: Share codes

    var shareCode: String {
        Self.codePrefix + ((try? JSONEncoder().encode(data))?.base64EncodedString() ?? "")
    }

    func apply(code: String) -> Bool {
        let text = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix(Self.codePrefix), text.count < 4000,
              let raw = Data(base64Encoded: String(text.dropFirst(Self.codePrefix.count))),
              let decoded = LCStyleData.decode(raw)
        else { return false }
        data = decoded
        return true
    }

    // MARK: Images

    func setWallpaper(_ image: UIImage?) {
        let fm = FileManager.default
        if let image {
            let longest = max(image.size.width, image.size.height)
            let k = min(1, 2000 / max(longest, 1))
            let size = CGSize(width: image.size.width * k, height: image.size.height * k)
            let small = Self.render(size) { image.draw(in: CGRect(origin: .zero, size: size)) }
            try? fm.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try? small.jpegData(compressionQuality: 0.85)?.write(to: Self.wallpaperURL, options: .atomic)
            wallpaperImage = small
            data.wallpaper = .photo
        } else {
            try? fm.removeItem(at: Self.wallpaperURL)
            wallpaperImage = nil
            if data.wallpaper == .photo { data.wallpaper = .none }
        }
    }

    private static func iconURL(_ app: String) -> URL {
        folder.appendingPathComponent("icon-" + app.replacingOccurrences(of: "/", with: "_") + ".png")
    }

    func customIcon(for app: String) -> UIImage? {
        UIImage(contentsOfFile: Self.iconURL(app).path)
    }

    func setCustomIcon(_ image: UIImage?, for app: String) {
        let fm = FileManager.default
        if let image {
            // Center crop to a square.
            let side: CGFloat = 256
            let k = side / max(min(image.size.width, image.size.height), 1)
            let size = CGSize(width: image.size.width * k, height: image.size.height * k)
            let square = Self.render(CGSize(width: side, height: side)) {
                image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2,
                                      width: size.width, height: size.height))
            }
            try? fm.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try? square.pngData()?.write(to: Self.iconURL(app), options: .atomic)
        } else {
            try? fm.removeItem(at: Self.iconURL(app))
        }
        iconVersion += 1
    }

    private static func render(_ size: CGSize, draw: () -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in draw() }
    }

    func applyColorMode() {
        let style: UIUserInterfaceStyle
        switch data.colorMode {
        case .system: style = .unspecified
        case .light: style = .light
        case .dark: style = .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}

extension Color {
    init(lcHex: String) {
        let v = UInt32(lcHex, radix: 16) ?? 0x8E5BFF
        self.init(UIColor(red: CGFloat((v >> 16) & 255) / 255,
                          green: CGFloat((v >> 8) & 255) / 255,
                          blue: CGFloat(v & 255) / 255, alpha: 1))
    }

    var lcHex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ x: CGFloat) -> Int { Int((min(max(x, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", byte(r), byte(g), byte(b))
    }

    /// An icon's average color is often muddy: keep the hue, make it bright enough to work as light.
    var lcVivid: Color {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        // Grays stay gray.
        guard s > 0.15 else { return self }
        return Color(UIColor(hue: h, saturation: max(s, 0.55), brightness: max(b, 0.75), alpha: 1))
    }

    /// Black or white, whichever reads better on this color.
    func lcContrast(_ scheme: ColorScheme) -> Color {
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.299 * r + 0.587 * g + 0.114 * b > 0.6 ? .black : .white
    }

    /// Shifts the hue and caps brightness so white text stays readable on it.
    func lcDeep(hueShift: CGFloat = 0) -> Color {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(UIColor(hue: (h + hueShift).truncatingRemainder(dividingBy: 1),
                             saturation: s, brightness: min(b, 0.72), alpha: 1))
    }
}
