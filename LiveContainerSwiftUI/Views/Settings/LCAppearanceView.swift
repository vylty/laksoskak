//
//  LCAppearanceView.swift
//  LC-COMBINED: looks, colors, wallpaper, cards and icons, one tab each.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

private struct LCLook: Identifiable {
    let id: String
    let color1: String
    let color2: String
    let wallpaper: LCWallpaperKind
    let card: LCCardStyle
    var font = LCFontStyle.standard

    static let all = [
        LCLook(id: "Sunset", color1: "FF7A45", color2: "D9408F", wallpaper: .gradient, card: .glass, font: .rounded),
        LCLook(id: "Ocean", color1: "1FA2FF", color2: "12D8C3", wallpaper: .aurora, card: .glass),
        LCLook(id: "Neon", color1: "B517FF", color2: "00E5FF", wallpaper: .aurora, card: .outline, font: .mono),
        LCLook(id: "Matcha", color1: "5C9E5A", color2: "C2B45A", wallpaper: .gradient, card: .soft, font: .serif),
        LCLook(id: "Candy", color1: "FF5CA8", color2: "8E7BFF", wallpaper: .aurora, card: .gradient, font: .rounded),
        LCLook(id: "Midnight", color1: "4F5BFF", color2: "1B1F5E", wallpaper: .aurora, card: .glass),
        LCLook(id: "Lava", color1: "FF3B30", color2: "FF9F0A", wallpaper: .gradient, card: .gradient, font: .rounded),
        LCLook(id: "Ice", color1: "7FD8FF", color2: "B9C6FF", wallpaper: .aurora, card: .soft),
        LCLook(id: "Gold", color1: "D4A017", color2: "6B4E00", wallpaper: .gradient, card: .outline, font: .serif),
    ]
}

/// Less air between the preview, the tabs and their settings.
private struct LCTightSections: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.listSectionSpacing(.compact)
        } else {
            content
        }
    }
}

private enum LCAppearanceTab: String, CaseIterable {
    case looks = "Looks", colors = "Colors", wallpaper = "Wallpaper", cards = "Cards", icons = "Icons", funnies = "Funnies"
}

struct LCAppearanceView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var tab = LCAppearanceTab.looks
    @AppStorage("dynamicColors", store: LCUtils.appGroupUserDefault) var dynamicColors = true
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) var darkModeIcon = false
    @AppStorage(LCTheme.key, store: LCUtils.appGroupUserDefault) var theme = LCTheme.original
    @ObservedObject private var style = LCStyle.shared

    @State private var pickingWallpaper = false
    @State private var message: String?
    @State private var editingTabs = false
    @AppStorage(LCFunnies.key, store: LCUtils.appGroupUserDefault) private var zeroGravity = false

    @AppStorage(LCPet.key, store: LCUtils.appGroupUserDefault) private var petEnabled = false
    @ObservedObject private var pet = LCPet.shared
    @State private var pickingPet = false
    @State private var importingPet = false

    private let columns = [GridItem(.adaptive(minimum: 68), spacing: 8)]

    var body: some View {
        Form {
            Section {
                preview
            } header: {
                Text("Preview")
            }
            Section {
                tabChips
                    .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            switch tab {
            case .looks:
                looks
                share
            case .colors:
                colors
            case .wallpaper:
                wallpaper
            case .cards:
                cards
                text
                layout
            case .icons:
                icons
                appShape
                tabBar
            case .funnies:
                funnies
            }
        }
        .modifier(LCTightSections())
        .lcWallpaper()
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editingTabs) {
            LCTabEditor()
        }
        .sheet(isPresented: $pickingWallpaper) {
            LCImagePicker { style.setWallpaper($0) }
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("lc.common.ok".loc) {}
        }
        .onChange(of: style.data.colorMode) { _ in style.applyColorMode() }
    }

    // MARK: Sections

    private var looks: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(LCLook.all) { look in
                        Button { apply(look) } label: {
                            Text(look.id).font(.subheadline.bold()).foregroundColor(.white)
                                .frame(width: 84, height: 56)
                                .background(LinearGradient(colors: [Color(lcHex: look.color1), Color(lcHex: look.color2)],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button { surprise() } label: { Label("Surprise me", systemImage: "wand.and.stars") }
        } header: {
            Text("One tap looks")
        }
    }

    private var colors: some View {
        Section {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(LCTheme.allCases) { swatch($0) }
            }
            .padding(.vertical, 8)
            ColorPicker("Color 1", selection: color(\.color1), supportsOpacity: false)
            ColorPicker("Color 2", selection: color(\.color2), supportsOpacity: false)
            slider("Gradient angle", $style.data.angle, 0...360)
            picker("Light or dark", $style.data.colorMode, \.name)
        } header: {
            Text("Colors")
        } footer: {
            Text("Color 1 and 2 are used by gradients and wallpapers. Picking Color 1 also switches the theme to Custom.")
        }
    }

    private var wallpaper: some View {
        Section {
            picker("Style", $style.data.wallpaper, \.name)
            Button { pickingWallpaper = true } label: { Label("Choose photo", systemImage: "photo") }
            if style.wallpaperImage != nil {
                Button(role: .destructive) { style.setWallpaper(nil) } label: { Label("Remove photo", systemImage: "trash") }
            }
            NavigationLink { LCTendiesLibrary() } label: { Label("Tendies", systemImage: "square.grid.2x2") }
            if style.data.wallpaper == .tendies {
                slider("Zoom", $style.data.zoom, 1...2)
                slider("Dim", $style.data.dim, 0...0.8)
            }
            if style.data.wallpaper == .photo {
                slider("Blur", $style.data.blur, 0...30)
                slider("Dim", $style.data.dim, 0...0.8)
            }
            if style.data.wallpaper == .gradient || style.data.wallpaper == .aurora {
                Toggle("Animate", isOn: $style.data.animateWallpaper)
            }
        } header: {
            Text("Wallpaper")
        }
    }

    private var cards: some View {
        Section {
            picker("Card style", $style.data.card, \.name)
            slider("Corner roundness", $style.data.cardRadius, 0...32)
            slider("Card opacity", $style.data.cardOpacity, 0.3...1)
            Toggle("Glow", isOn: $style.data.glow)
            Toggle("lc.settings.dynamicColors".loc, isOn: $dynamicColors)
        } header: {
            Text("Card look")
        } footer: {
            Text("Turn off dynamic colors to paint the cards with your theme instead of each icon's color.")
        }
    }

    private var text: some View {
        Section {
            picker("Font", $style.data.font, \.name)
            picker("Button shape", $style.data.buttonShape, \.name)
            HStack {
                Text("Button text")
                TextField("lc.appBanner.run".loc, text: Binding(
                    get: { style.data.runText },
                    set: { style.data.runText = String($0.prefix(10)) }))
                    .multilineTextAlignment(.trailing)
            }
        } header: {
            Text("Text and button")
        }
    }

    private var layout: some View {
        Section {
            picker("Layout", $style.data.layout, \.name)
            if style.data.layout == .grid {
                Stepper("Columns: \(style.data.gridColumns)", value: $style.data.gridColumns, in: 3...5)
            } else {
                Toggle("Show version and bundle ID", isOn: $style.data.showBundleInfo)
                Toggle("Show data folder name", isOn: $style.data.showContainer)
            }
        } header: {
            Text("Layout")
        }
    }

    private var icons: some View {
        Section {
            HStack(spacing: 0) {
                ForEach(LCIconColor.allCases) { iconTile($0) }
            }
            .padding(.vertical, 6)
            if style.data.iconStyle == .tinted {
                tintSlider("Color", tintPart(hue: true),
                           (0...10).map { Color(hue: Double($0) / 10.5, saturation: 0.95, brightness: 0.95) })
                tintSlider("Strength", tintPart(hue: false),
                           [.white, Color(hue: tintPart(hue: true).wrappedValue, saturation: 0.95, brightness: 0.95)])
                ColorPicker("Icon tint", selection: color(\.iconTint), supportsOpacity: false)
            }
        } header: {
            Text("Icon color")
        } footer: {
            Text("To give one app your own icon, long press it in My Apps and choose Change icon.")
        }
    }

    /// Six tabs don't fit a segmented control, so they scroll sideways.
    private var tabChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LCAppearanceTab.allCases, id: \.self) { item in
                    Button { tab = item } label: {
                        Text(item.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .foregroundColor(tab == item ? Color(UIColor.systemBackground) : .primary)
                            .background(Capsule().fill(Color.primary.opacity(tab == item ? 1 : 0.1)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder private var funnies: some View {
        Section {
            Toggle("Pet", isOn: $petEnabled)
                .onChange(of: petEnabled) { _ in pet.refresh() }
            Button { pickingPet = true } label: { Label("Use my own picture", systemImage: "photo") }
                .sheet(isPresented: $pickingPet) {
                    LCImagePicker { pet.setImage($0) }
                }
            Button { importingPet = true } label: { Label("Import pet (zip)", systemImage: "square.and.arrow.down") }
                .betterFileImporter(isPresented: $importingPet, types: [.zip], multiple: false, callback: { urls in
                    if let url = urls.first { message = pet.importPack(url) }
                }, onDismiss: {
                    importingPet = false
                })
            if pet.image != nil || pet.pack != nil {
                Button("Bring Pip back") { pet.setImage(nil) }
            }
        } header: {
            Text("Pet")
        } footer: {
            Text("Pip walks and hops around LiveContainer. Drag to pick up and throw, tap to pet. A PNG with a clear background looks best. Sprite sheet pets made for OpenPets or Codex can be imported as a zip.")
        }

        Section {
            Toggle("Zero gravity", isOn: $zeroGravity)
                .onChange(of: zeroGravity) { _ in LCFunnies.shared.updateListening() }
            Button { LCFunnies.shared.float() } label: { Label("Try it now", systemImage: "sparkles") }
        } header: {
            Text("Funnies")
        } footer: {
            Text("Shake your phone and the app icons come loose. Tilt to move them, drag to throw them. Shake again or tap Stop to put them back.")
        }
    }

    private var appShape: some View {
        Section {
            picker("Icon shape", $style.data.iconShape, \.name)
            slider("Icon size", $style.data.iconSize, 44...72)
            if #available(iOS 18.0, *) {
                Toggle("lc.settings.darkModeIcon".loc, isOn: $darkModeIcon)
            }
        } header: {
            Text("Shape and size")
        }
    }

    private var tabBar: some View {
        Section {
            Picker("Tab bar icons", selection: $style.data.tabIcons) {
                ForEach(LCTabIcons.allCases) { pack in
                    Label(pack.name, systemImage: pack.symbols[1]).tag(pack)
                }
            }
            Button { editingTabs = true } label: { Label("Edit tabs", systemImage: "arrow.up.arrow.down") }
        } header: {
            Text("Bottom bar")
        }
    }

    private var share: some View {
        Section {
            Button {
                UIPasteboard.general.string = style.shareCode
                message = "Style code copied"
            } label: { Label("Copy my style code", systemImage: "square.and.arrow.up") }
            Button {
                message = style.apply(code: UIPasteboard.general.string ?? "") ? "Style applied" : "No style code on the clipboard"
                if theme != .custom { theme = .custom }
            } label: { Label("Paste a style code", systemImage: "doc.on.clipboard") }
            Button(role: .destructive) {
                style.data = LCStyleData()
                theme = .original
                dynamicColors = true
            } label: { Label("Reset everything", systemImage: "arrow.counterclockwise") }
        } header: {
            Text("Share")
        } footer: {
            Text("Codes carry your settings, not your photo or custom icons. Reset keeps those files.")
        }
    }

    // MARK: Actions

    private func apply(_ look: LCLook) {
        var d = style.data
        d.color1 = look.color1
        d.color2 = look.color2
        d.wallpaper = look.wallpaper
        d.card = look.card
        d.font = look.font
        style.data = d
        theme = .custom
    }

    private func surprise() {
        let hue = Double.random(in: 0..<1)
        let second = (hue + Double.random(in: 0.08...0.4)).truncatingRemainder(dividingBy: 1)
        var d = style.data
        d.color1 = Color(hue: hue, saturation: 0.75, brightness: 0.95).lcHex
        d.color2 = Color(hue: second, saturation: 0.7, brightness: 0.9).lcHex
        d.angle = Double.random(in: 0...360)
        d.wallpaper = [.gradient, .aurora].randomElement()!
        d.card = LCCardStyle.allCases.randomElement()!
        d.cardRadius = Double.random(in: 6...30)
        d.iconShape = LCIconShape.allCases.randomElement()!
        d.font = LCFontStyle.allCases.randomElement()!
        d.buttonShape = LCButtonShape.allCases.randomElement()!
        d.tabIcons = LCTabIcons.allCases.randomElement()!
        style.data = d
        theme = .custom
    }

    // MARK: Controls

    private func color(_ path: WritableKeyPath<LCStyleData, String>) -> Binding<Color> {
        Binding(
            get: { Color(lcHex: style.data[keyPath: path]) },
            set: {
                let hex = $0.lcHex
                guard hex != style.data[keyPath: path] else { return }
                style.data[keyPath: path] = hex
                if path == \LCStyleData.color1 { theme = .custom }
            })
    }

    /// Hue or strength of the icon tint, 0...1.
    private func tintPart(hue wantsHue: Bool) -> Binding<Double> {
        func parts() -> (Double, Double) {
            var hue: CGFloat = 0, saturation: CGFloat = 0
            UIColor(Color(lcHex: style.data.iconTint))
                .getHue(&hue, saturation: &saturation, brightness: nil, alpha: nil)
            // Never fully gray, so the hex color still remembers its hue.
            return (Double(hue), min(max((Double(saturation) - 0.04) / 0.61, 0), 1))
        }
        return Binding(
            get: { wantsHue ? parts().0 : parts().1 },
            set: {
                var (hue, strength) = parts()
                if wantsHue { hue = min($0, 0.999) } else { strength = $0 }
                style.data.iconTint = Color(hue: hue, saturation: 0.04 + strength * 0.61, brightness: 0.93).lcHex
            })
    }

    private func tintSlider(_ title: String, _ value: Binding<Double>, _ colors: [Color]) -> some View {
        GeometryReader { area in
            let travel = max(area.size.width - 30, 1)
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                Circle()
                    .strokeBorder(Color.white, lineWidth: 4)
                    .shadow(radius: 2)
                    .frame(width: 30, height: 30)
                    .offset(x: travel * value.wrappedValue)
            }
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0).onChanged {
                value.wrappedValue = min(max(Double(($0.location.x - 15) / travel), 0), 1)
            })
        }
        .frame(height: 30)
        .padding(.vertical, 4)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue("\(Int(value.wrappedValue * 100)) percent")
        .accessibilityAdjustableAction {
            value.wrappedValue = min(max(value.wrappedValue + ($0 == .increment ? 0.05 : -0.05), 0), 1)
        }
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading) {
            Text(title)
            Slider(value: value, in: range)
        }
    }

    private func picker<T: CaseIterable & Identifiable & Hashable>(
        _ title: String, _ selection: Binding<T>, _ name: KeyPath<T, String>
    ) -> some View where T.AllCases: RandomAccessCollection {
        Picker(title, selection: selection) {
            ForEach(T.allCases) { Text($0[keyPath: name]).tag($0) }
        }
    }

    /// One choice in the icon color row, drawn the way icons will look.
    private func iconTile(_ choice: LCIconColor) -> some View {
        Button {
            style.data.iconStyle = choice
        } label: {
            VStack(spacing: 6) {
                Image(uiImage: style.iconLook(choice).image(LCIconLook.sample, corner: style.data.iconShape.radiusFactor))
                    .resizable()
                    .frame(width: 54, height: 54)
                    .modifier(style.iconLook(choice))
                    .clipShape(RoundedRectangle(cornerRadius: 54 * style.data.iconShape.radiusFactor, style: .continuous))
                Text(choice.name)
                    .font(.caption)
                    .foregroundColor(style.data.iconStyle == choice ? .primary : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.primary.opacity(style.data.iconStyle == choice ? 0.15 : 0)))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(style.data.iconStyle == choice ? .isSelected : [])
    }

    /// A sample app card, following the main card settings.
    private var preview: some View {
        let d = style.data
        let base: Color = dynamicColors ? .purple : (theme.color ?? .blue)
        let solid = d.card == .gradient
        let shape = RoundedRectangle(cornerRadius: d.cardRadius, style: .continuous)
        return HStack(spacing: 12) {
            Image(uiImage: style.iconLook().image(LCIconLook.sample, corner: d.iconShape.radiusFactor))
                .resizable()
                .frame(width: d.iconSize, height: d.iconSize)
                .modifier(style.iconLook())
                .clipShape(RoundedRectangle(cornerRadius: d.iconSize * d.iconShape.radiusFactor, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Sample App").font(.system(size: 17, weight: .semibold, design: d.font.design))
                if d.showBundleInfo {
                    Text("1.0 - com.example.app").font(.system(size: 12, design: d.font.design)).opacity(0.7)
                }
            }
            .foregroundColor(solid ? .white : .primary)
            .lineLimit(1)
            Spacer()
            HStack(spacing: 5) {
                Image(systemName: "play.fill").font(.system(size: 10))
                Text(d.runText.isEmpty ? "lc.appBanner.run".loc : d.runText)
                    .font(.system(size: 15, weight: .bold, design: d.font.design))
            }
            .foregroundColor(solid ? base.lcDeep() : base.lcContrast(colorScheme))
            .padding(.horizontal, 18)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: d.buttonShape.radius, style: .continuous)
                .fill(solid ? Color.white : base))
        }
        .padding()
        .background(LCCardBackground(base: base, dynamic: dynamicColors, shape: shape))
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    private func swatch(_ item: LCTheme) -> some View {
        Button {
            theme = item
        } label: {
            VStack(spacing: 6) {
                Circle()
                    .fill(item.color ?? Color.blue)
                    .frame(width: 44, height: 44)
                    .overlay {
                        if theme == item {
                            Image(systemName: "checkmark")
                                .font(.headline)
                                .foregroundColor(Color(UIColor.systemBackground))
                        }
                    }
                Text(item.name)
                    .font(.caption2)
                    .foregroundColor(theme == item ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
        }
        // Without this, a tap on the Form row would press every button in it.
        .buttonStyle(.plain)
    }
}

private struct LCTabEditor: View {
    @ObservedObject private var style = LCStyle.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let shown = style.data.tabs.compactMap(LCTab.init(rawValue:))
        let hidden = LCTab.allCases.filter { !shown.contains($0) }
        NavigationView {
            List {
                Section {
                    ForEach(shown) { tab in
                        row(tab).deleteDisabled(tab.isRequired)
                    }
                    .onMove { style.data.tabs.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { style.data.tabs.remove(atOffsets: $0) }
                } header: {
                    Text("Shown")
                } footer: {
                    Text("Drag to reorder. Settings and Apps can't be removed.")
                }
                if !hidden.isEmpty {
                    Section {
                        ForEach(hidden) { tab in
                            Button { style.data.tabs.append(tab.rawValue) } label: { row(tab) }
                        }
                    } header: {
                        Text("Hidden (tap to add)")
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Tabs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("lc.common.ok".loc) { dismiss() }
                }
            }
        }
    }

    private func row(_ tab: LCTab) -> some View {
        Label(tab.title, systemImage: style.data.tabIcons.symbols[tab.iconIndex])
    }
}
