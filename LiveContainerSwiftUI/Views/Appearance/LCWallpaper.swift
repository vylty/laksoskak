//
//  LCWallpaper.swift
//  LC-COMBINED: the background behind every tab, and the photo picker.
//

import PhotosUI
import SwiftUI

struct LCWallpaperView: View {
    @ObservedObject private var style = LCStyle.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    private var moving: Bool { style.data.animateWallpaper && !reduceMotion }

    var body: some View {
        ZStack {
            switch style.data.wallpaper {
            case .none:
                // Grouped gray, so the cards stand out from the screen.
                Color(UIColor.systemGroupedBackground)
            case .gradient:
                Color(UIColor.systemBackground)
                style.gradient
                    .opacity(0.55)
                    .hueRotation(.degrees(moving && drift ? 35 : 0))
            case .aurora:
                Color(UIColor.systemBackground)
                GeometryReader { g in
                    ZStack {
                        blob(style.color1, g.size, from: (-0.3, -0.3), to: (0.25, -0.1))
                        blob(style.color2, g.size, from: (0.35, 0.05), to: (-0.25, 0.25))
                        blob(style.color1, g.size, from: (0.1, 0.4), to: (0.35, 0.3))
                    }
                    .frame(width: g.size.width, height: g.size.height)
                }
            case .photo:
                if let image = style.wallpaperImage {
                    GeometryReader { g in
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: g.size.width, height: g.size.height)
                            .blur(radius: style.data.blur, opaque: true)
                            .clipped()
                    }
                    Color(UIColor.systemBackground).opacity(style.data.dim)
                }
            case .tendies:
                if style.hasTendies {
                    Color.black
                    LCTendiesWallpaper(zoom: style.data.zoom).id(style.tendiesVersion)
                    Color(UIColor.systemBackground).opacity(style.data.dim)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            guard moving else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drift = true }
        }
    }

    private func blob(_ color: Color, _ size: CGSize, from: (CGFloat, CGFloat), to: (CGFloat, CGFloat)) -> some View {
        let p = moving && drift ? to : from
        let side = max(size.width, size.height) * 0.8
        return Circle()
            .fill(RadialGradient(colors: [color.opacity(0.6), color.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: side / 2))
            .frame(width: side, height: side)
            .offset(x: p.0 * size.width, y: p.1 * size.height)
    }
}

struct LCTendiesWallpaper: UIViewRepresentable {
    var folder = LCStyle.tendiesFolder
    var zoom: Double
    func makeUIView(context: Context) -> LCTendies.View { LCTendies.View(folder: folder) }
    func updateUIView(_ view: LCTendies.View, context: Context) { view.zoom = zoom }
}

private struct LCWallpaperModifier: ViewModifier {
    @ObservedObject private var style = LCStyle.shared

    // Only the availability check branches, so changing settings never rebuilds the screen.
    func body(content: Content) -> some View {
        let plain = style.data.wallpaper == .none
        if #available(iOS 26.0, *) {
            content
                .scrollContentBackground(plain ? .automatic : .hidden)
                .background(LCWallpaperView())
                // No blur over the top of a wallpaper.
                .scrollEdgeEffectHidden(!plain, for: .top)
                .toolbarBackground(plain ? .automatic : .hidden, for: .navigationBar)
                .overlay(alignment: .top) { if !plain { topFade } }
        } else if #available(iOS 16.0, *) {
            content
                .scrollContentBackground(plain ? .automatic : .hidden)
                .background(LCWallpaperView())
                .toolbarBackground(plain ? .automatic : .hidden, for: .navigationBar)
                .overlay(alignment: .top) { if !plain { topFade } }
        } else {
            content.background(LCWallpaperView())
        }
    }

    /// A soft shade behind the title, so scrolled text doesn't run into it. Not a blur.
    private var topFade: some View {
        GeometryReader { area in
            let top = area.safeAreaInsets.top
            LinearGradient(stops: [.init(color: Color(UIColor.systemBackground), location: 0),
                                   .init(color: Color(UIColor.systemBackground).opacity(0.85), location: 0.65),
                                   .init(color: Color(UIColor.systemBackground).opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: top + 8)
                .offset(y: -top)
        }
        .allowsHitTesting(false)
    }
}

extension View {
    func lcWallpaper() -> some View { modifier(LCWallpaperModifier()) }
}

struct LCImagePicker: UIViewControllerRepresentable {
    var onPick: (UIImage) -> Void
    @Environment(\.presentationMode) private var presentationMode

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: LCImagePicker
        init(_ parent: LCImagePicker) { self.parent = parent }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.presentationMode.wrappedValue.dismiss()
            guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else { return }
            let onPick = parent.onPick
            _ = provider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage else { return }
                DispatchQueue.main.async { onPick(image) }
            }
        }
    }
}
