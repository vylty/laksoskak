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
        private let folder: URL
        private var holders: [CALayer] = []

        init(folder: URL) {
            self.folder = folder
            super.init(frame: .zero)
            clipsToBounds = true
            isUserInteractionEnabled = false
            // iOS drops animations in the background, so load again on the way back.
            NotificationCenter.default.addObserver(self, selector: #selector(reload),
                                                   name: UIApplication.willEnterForegroundNotification, object: nil)
            reload()
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        @objc private func reload() {
            holders.forEach { $0.removeFromSuperlayer() }
            holders = []
            // A wallpaper that crashed the app last time is skipped, so the app still opens.
            let defaults = UserDefaults.standard
            guard defaults.string(forKey: Self.guardKey) != folder.path else { return }
            defaults.set(folder.path, forKey: Self.guardKey)
            for bundle in LCTendies.bundles(in: folder) {
                guard let (root, flipped) = LCTendies.load(bundle) else { continue }
                LCTendies.showHomeState(root, dark: traitCollection.userInterfaceStyle == .dark)
                let holder = CALayer()
                holder.isGeometryFlipped = flipped
                holder.bounds = root.bounds
                root.position = CGPoint(x: root.bounds.width * root.anchorPoint.x,
                                        y: root.bounds.height * root.anchorPoint.y)
                holder.addSublayer(root)
                layer.addSublayer(holder)
                holders.append(holder)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { defaults.removeObject(forKey: Self.guardKey) }
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for holder in holders where holder.bounds.width > 0 && holder.bounds.height > 0 {
                // Fill the screen, cropping the long side.
                let scale = max(bounds.width / holder.bounds.width, bounds.height / holder.bounds.height)
                holder.position = CGPoint(x: bounds.midX, y: bounds.midY)
                holder.transform = CATransform3DMakeScale(scale, scale, 1)
            }
            CATransaction.commit()
        }
    }
}
