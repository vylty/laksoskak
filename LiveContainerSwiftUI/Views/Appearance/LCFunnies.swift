//
//  LCFunnies.swift
//  LC-COMBINED: zero gravity. Shake the phone and the app icons come loose: they
//  fall the way the phone tilts, bounce off each other and can be thrown.
//

import SwiftUI
import UIKit
import CoreMotion

/// Marks where an app icon is on screen, so zero gravity can lift it from there.
struct LCIconAnchor: UIViewRepresentable {
    var radius: CGFloat
    /// Which app's icon this is, so the launch animation can start from it.
    var appID = ""

    func makeUIView(context: Context) -> LCIconAnchorView {
        let view = LCIconAnchorView()
        view.isUserInteractionEnabled = false
        LCFunnies.shared.anchors.add(view)
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: LCIconAnchorView, context: Context) {
        view.radius = radius
        view.appID = appID
    }
}

final class LCIconAnchorView: UIView {
    var radius: CGFloat = 0
    var appID = ""
}

final class LCFunnies: NSObject, ObservableObject {
    static let shared = LCFunnies()
    static let key = "LCZeroGravity"

    @Published private(set) var floating = false
    let anchors = NSHashTable<LCIconAnchorView>.weakObjects()
    private let motion = CMMotionManager()
    private weak var scene: LCFunniesView?
    private var lastShake = Date.distantPast

    private var shakeEnabled: Bool { LCUtils.appGroupUserDefault.bool(forKey: Self.key) }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(leftApp),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    @objc private func leftApp() { settle(animated: false) }

    /// The motion sensor only runs while there is something to do with it.
    func updateListening() {
        guard floating || shakeEnabled else {
            motion.stopDeviceMotionUpdates()
            return
        }
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            if let data { self?.handle(data) }
        }
    }

    private func handle(_ data: CMDeviceMotion) {
        guard UIApplication.shared.applicationState == .active else { return }
        let a = data.userAcceleration
        // Well above what walking or tilting reaches.
        if shakeEnabled, (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot() > 2.2,
           Date().timeIntervalSince(lastShake) > 1.5 {
            lastShake = Date()
            if floating { settle() } else { float() }
        }
        guard let scene else { return }
        let g = data.gravity
        switch scene.window?.windowScene?.interfaceOrientation {
        case .portraitUpsideDown: scene.pull(CGVector(dx: -g.x, dy: g.y))
        case .landscapeRight: scene.pull(CGVector(dx: -g.y, dy: -g.x))
        case .landscapeLeft: scene.pull(CGVector(dx: g.y, dy: g.x))
        default: scene.pull(CGVector(dx: g.x, dy: -g.y))
        }
    }

    func float() {
        guard !floating,
              let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .flatMap({ $0.windows }).first(where: { $0.isKeyWindow }) else { return }

        var icons: [(UIView, CGRect)] = []
        for anchor in anchors.allObjects where anchor.window === window {
            let frame = anchor.convert(anchor.bounds, to: window)
            guard frame.width > 10, window.bounds.contains(CGPoint(x: frame.midX, y: frame.midY)),
                  let picture = window.resizableSnapshotView(from: frame, afterScreenUpdates: false,
                                                             withCapInsets: .zero) else { continue }
            picture.layer.cornerRadius = anchor.radius
            picture.clipsToBounds = true
            icons.append((picture, frame))
        }
        // No app list on screen: bring every app's icon in instead.
        if icons.isEmpty {
            let dark = LCUtils.appGroupUserDefault.bool(forKey: "darkModeIcon")
            let area = window.bounds.insetBy(dx: 50, dy: 140)
            for app in DataManager.shared.model.apps {
                let picture = UIImageView(image: LCStyle.shared.customIcon(for: app.appInfo.relativeBundlePath)
                                          ?? app.appInfo.iconIsDarkIcon(dark))
                picture.layer.cornerRadius = 14
                picture.clipsToBounds = true
                let origin = CGPoint(x: .random(in: area.minX...area.maxX) - 30,
                                     y: .random(in: area.minY...area.maxY) - 30)
                icons.append((picture, CGRect(origin: origin, size: CGSize(width: 60, height: 60))))
            }
        }
        guard !icons.isEmpty else { return }

        let scene = LCFunniesView(window: window, icons: icons) { [weak self] in self?.settle() }
        window.addSubview(scene)
        self.scene = scene
        floating = true
        updateListening()
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }

    func settle(animated: Bool = true) {
        guard floating, let scene else { return }
        self.scene = nil
        scene.goHome(animated: animated) { [weak self] in
            scene.removeFromSuperview()
            self?.floating = false
            self?.updateListening()
        }
    }
}

/// The layer over the app where the loose icons live.
final class LCFunniesView: UIView {
    private lazy var animator = UIDynamicAnimator(referenceView: self)
    private let gravity = UIGravityBehavior()
    private let walls = UICollisionBehavior()
    private let bounce = UIDynamicItemBehavior()
    private var icons: [(view: UIView, home: CGRect)] = []
    private var holds: [UIView: UIAttachmentBehavior] = [:]
    private let onStop: () -> Void

    init(window: UIWindow, icons: [(UIView, CGRect)], onStop: @escaping () -> Void) {
        self.onStop = onStop
        super.init(frame: window.bounds)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        accessibilityViewIsModal = true

        var insets = window.safeAreaInsets
        insets.bottom += 50
        let inside = window.bounds.inset(by: insets)
        walls.setTranslatesReferenceBoundsIntoBoundary(with: insets)
        bounce.elasticity = 0.6
        bounce.friction = 0.2
        bounce.resistance = 0.15
        gravity.gravityDirection = .zero

        for (view, home) in icons {
            view.frame = home
            // An icon that starts outside the walls would be stuck there.
            view.center = CGPoint(x: min(max(home.midX, inside.minX + home.width / 2), inside.maxX - home.width / 2),
                                  y: min(max(home.midY, inside.minY + home.height / 2), inside.maxY - home.height / 2))
            view.isUserInteractionEnabled = true
            view.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(dragged)))
            addSubview(view)
            self.icons.append((view, home))
            gravity.addItem(view)
            walls.addItem(view)
            bounce.addItem(view)
        }
        animator.addBehavior(gravity)
        animator.addBehavior(walls)
        animator.addBehavior(bounce)
        for (view, _) in self.icons {
            bounce.addLinearVelocity(CGPoint(x: .random(in: -200...200), y: .random(in: -300...0)), for: view)
            bounce.addAngularVelocity(.random(in: -3...3), for: view)
        }

        var look = UIButton.Configuration.filled()
        look.title = "Stop"
        look.cornerStyle = .capsule
        let stop = UIButton(configuration: look, primaryAction: UIAction { _ in onStop() })
        stop.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stop)
        NSLayoutConstraint.activate([
            stop.topAnchor.constraint(equalTo: topAnchor, constant: window.safeAreaInsets.top + 8),
            stop.centerXAnchor.constraint(equalTo: centerXAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func accessibilityPerformEscape() -> Bool {
        onStop()
        return true
    }

    func pull(_ direction: CGVector) { gravity.gravityDirection = direction }

    @objc private func dragged(_ pan: UIPanGestureRecognizer) {
        guard let icon = pan.view else { return }
        let point = pan.location(in: self)
        switch pan.state {
        case .began:
            let touch = pan.location(in: icon)
            let hold = UIAttachmentBehavior(item: icon, offsetFromCenter: UIOffset(horizontal: touch.x - icon.bounds.midX,
                                                                                   vertical: touch.y - icon.bounds.midY),
                                            attachedToAnchor: point)
            bringSubviewToFront(icon)
            animator.addBehavior(hold)
            holds[icon] = hold
        case .changed:
            holds[icon]?.anchorPoint = point
        default:
            if let hold = holds.removeValue(forKey: icon) { animator.removeBehavior(hold) }
            // Leaves the finger at the finger's speed.
            let finger = pan.velocity(in: self), now = bounce.linearVelocity(for: icon)
            bounce.addLinearVelocity(CGPoint(x: finger.x - now.x, y: finger.y - now.y), for: icon)
        }
    }

    /// Puts every icon back where it came from.
    func goHome(animated: Bool, then done: @escaping () -> Void) {
        animator.removeAllBehaviors()
        isUserInteractionEnabled = false
        let move = {
            for (view, home) in self.icons {
                view.transform = .identity
                view.center = CGPoint(x: home.midX, y: home.midY)
            }
        }
        guard animated else {
            move()
            done()
            return
        }
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0,
                       animations: move) { _ in done() }
    }
}
