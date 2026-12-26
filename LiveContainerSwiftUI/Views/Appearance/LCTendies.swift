//
//  LCTendies.swift
//  LC-COMBINED: draws a .tendies wallpaper's Core Animation bundles.
//  SideInstaller compiles this same file through a symlink, so it only uses UIKit.
//

import UIKit
import ObjectiveC

enum LCTendies {
    /// The .ca bundles of the first wallpaper under `folder`, back to front.
    static func bundles(in folder: URL) -> [URL] {
        let all = (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?
            .allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "ca" && !$0.path.contains("__MACOSX")
                && FileManager.default.fileExists(atPath: $0.appendingPathComponent("main.caml").path) }
            .sorted { $0.path < $1.path }
        guard let first = all.first else { return [] }
        let wallpaper = first.deletingLastPathComponent().path
        func rank(_ url: URL) -> Int {
            let name = url.lastPathComponent.lowercased()
            return name.contains("background") ? 0 : name.contains("floating") ? 1 : 2
        }
        return all.filter { $0.deletingLastPathComponent().path == wallpaper }
            .sorted { rank($0) < rank($1) }
    }

    /// CAPackage is private, hence the runtime lookup.
    private static func load(_ bundle: URL) -> (root: CALayer, flipped: Bool)? {
        typealias Make = @convention(c) (AnyClass, Selector, NSURL, NSString, NSDictionary?, UnsafeMutableRawPointer?) -> AnyObject?
        let selector = NSSelectorFromString("packageWithContentsOfURL:type:options:error:")
        guard let type = NSClassFromString("CAPackage"),
              let method = class_getClassMethod(type, selector) else { return nil }
        let make = unsafeBitCast(method_getImplementation(method), to: Make.self)
        guard let package = make(type, selector, bundle as NSURL, "com.apple.coreanimation-bundle", nil, nil) as? NSObject,
              let root = package.value(forKey: "rootLayer") as? CALayer else { return nil }
        return (root, package.value(forKey: "geometryFlipped") as? Bool ?? false)
    }

    /// Inside the app the phone is unlocked, so show the home screen state.
    private static func showHomeState(_ root: CALayer, dark: Bool) {
        let states = root.value(forKey: "states") as? [NSObject] ?? []
        let look = dark ? "Dark" : "Light"
        for name in ["Unlock \(look)", "Unlock", "Home PortraitUp \(look)"] {
            guard let state = states.first(where: { $0.value(forKey: "name") as? String == name }) else { continue }
            for element in state.value(forKey: "elements") as? [NSObject] ?? [] {
                // Only "set value" elements have all three of these.
                guard element.responds(to: NSSelectorFromString("value")),
                      element.responds(to: NSSelectorFromString("target")),
                      element.responds(to: NSSelectorFromString("keyPath")),
                      let target = element.value(forKey: "target") as? CALayer,
                      let keyPath = element.value(forKey: "keyPath") as? String else { continue }
                target.setValue(element.value(forKey: "value"), forKeyPath: keyPath)
            }
            return
        }
    }

    final class View: UIView {
        static let guardKey = "LCTendiesLoading"
        /// Left over from an earlier run that died while loading. Read once, so the tabs'
        /// views don't mistake each other's loading for a crash, and forgotten, so the
        /// wallpaper is tried again on the next launch.
        static var crashedFolder: String? = {
            let folder = UserDefaults.standard.string(forKey: guardKey)
            UserDefaults.standard.removeObject(forKey: guardKey)
            return folder
        }()
        private var covered = CGSize.zero
        /// The user's own zoom, on top of the automatic fit.
        var zoom: CGFloat = 1 { didSet { setNeedsLayout() } }
        private let folder: URL
        private var holders: [CALayer] = []
        /// The wallpaper's animations, to put back without loading it again.
        private var motion: [(CALayer, String, CAAnimation)] = []
        private var loadedDark = false
        /// Measuring draws the whole wallpaper, so each one is measured once.
        private static var sizes: [String: CGSize] = [:]

        init(folder: URL) {
            self.folder = folder
            super.init(frame: .zero)
            clipsToBounds = true
            isUserInteractionEnabled = false
            // iOS drops animations in the background, so load again on the way back.
            NotificationCenter.default.addObserver(self, selector: #selector(resume),
                                                   name: UIApplication.willEnterForegroundNotification, object: nil)
            // Leaving the app is not a crash, even if it gets closed right after.
            NotificationCenter.default.addObserver(self, selector: #selector(clearGuard),
                                                   name: UIApplication.willResignActiveNotification, object: nil)
        }

        // Animations are also dropped whenever the view leaves the screen, as on a tab switch.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { resume() }
        }

        override func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            if window != nil { resume() }
        }

        /// Loading is slow enough to freeze a tab switch, so it only happens the first
        /// time, or when light and dark mode have changed since.
        @objc private func resume() {
            guard !holders.isEmpty, loadedDark == (traitCollection.userInterfaceStyle == .dark) else {
                reload()
                return
            }
            for (layer, key, animation) in motion { layer.add(animation, forKey: key) }
        }

        private func keepAnimations(_ layer: CALayer) {
            for key in layer.animationKeys() ?? [] {
                if let animation = layer.animation(forKey: key) { motion.append((layer, key, animation)) }
            }
            layer.sublayers?.forEach(keepAnimations)
        }

        @objc private func clearGuard() {
            UserDefaults.standard.removeObject(forKey: Self.guardKey)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        @objc private func reload() {
            holders.forEach { $0.removeFromSuperlayer() }
            holders = []
            motion = []
            covered = .zero
            loadedDark = traitCollection.userInterfaceStyle == .dark
            // A wallpaper that crashed the app last time is skipped, so the app still opens.
            let defaults = UserDefaults.standard
            guard Self.crashedFolder != folder.path else { return }
            defaults.set(folder.path, forKey: Self.guardKey)
            for bundle in LCTendies.bundles(in: folder) {
                guard let (root, flipped) = LCTendies.load(bundle) else { continue }
                LCTendies.showHomeState(root, dark: loadedDark)
                let holder = CALayer()
                holder.isGeometryFlipped = flipped
                holder.bounds = root.bounds
                root.position = CGPoint(x: root.bounds.width * root.anchorPoint.x,
                                        y: root.bounds.height * root.anchorPoint.y)
                holder.addSublayer(root)
                layer.addSublayer(holder)
                holders.append(holder)
            }
            holders.forEach(Self.showFirstFrames)
            holders.forEach(keepAnimations)
            // A newly picked wallpaper is a new folder at the same path, so the key has its file number.
            let number = (try? FileManager.default.attributesOfItem(atPath: folder.path))?[.systemFileNumber]
            let sizeKey = "\(folder.path) \(number ?? 0) \(loadedDark)"
            covered = Self.sizes[sizeKey] ?? Self.artSize(holders)
            Self.sizes[sizeKey] = covered
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { defaults.removeObject(forKey: Self.guardKey) }
            setNeedsLayout()
        }

        /// Video-like wallpapers have no picture until their animation runs.
        private static func showFirstFrames(_ layer: CALayer) {
            for key in layer.animationKeys() ?? [] where layer.contents == nil {
                guard let frames = layer.animation(forKey: key) as? CAKeyframeAnimation,
                      frames.keyPath == "contents" else { continue }
                layer.contents = frames.values?.first
            }
            layer.sublayers?.forEach(showFirstFrames)
        }

        /// Draws the wallpaper small and measures what isn't black, symmetrically around the center.
        private static func artSize(_ holders: [CALayer]) -> CGSize {
            guard let canvas = holders.first?.bounds.size, canvas.width > 0, canvas.height > 0 else { return .zero }
            let width = 100, height = max(1, Int(100 * canvas.height / canvas.width))
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            var minX = width, maxX = -1, minY = height, maxY = -1
            pixels.withUnsafeMutableBytes { buffer in
                guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                              bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                context.scaleBy(x: CGFloat(width) / canvas.width, y: CGFloat(height) / canvas.height)
                for holder in holders {
                    context.saveGState()
                    context.translateBy(x: -holder.bounds.minX, y: -holder.bounds.minY)
                    holder.render(in: context)
                    context.restoreGState()
                }
                for y in 0..<height {
                    for x in 0..<width {
                        let i = (y * width + x) * 4
                        guard max(buffer[i], buffer[i + 1], buffer[i + 2]) > 12 else { continue }
                        minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                    }
                }
            }
            let halfWidth = min(CGFloat(width) / 2 - CGFloat(minX), CGFloat(maxX + 1) - CGFloat(width) / 2)
            let halfHeight = min(CGFloat(height) / 2 - CGFloat(minY), CGFloat(maxY + 1) - CGFloat(height) / 2)
            return CGSize(width: max(halfWidth, 0) * 2 / CGFloat(width) * canvas.width,
                          height: max(halfHeight, 0) * 2 / CGFloat(height) * canvas.height)
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for holder in holders where holder.bounds.width > 0 && holder.bounds.height > 0 {
                // Some wallpapers leave a black border around their art. Fill the screen with the art then,
                // but not with a small object meant to sit on an empty background.
                let canvas = holder.bounds.size
                let art = covered.width >= canvas.width * 0.7 && covered.height >= canvas.height * 0.7
                    ? covered : canvas
                let scale = max(bounds.width / art.width, bounds.height / art.height) * zoom
                holder.position = CGPoint(x: bounds.midX, y: bounds.midY)
                holder.transform = CATransform3DMakeScale(scale, scale, 1)
            }
            CATransaction.commit()
        }
    }
}
