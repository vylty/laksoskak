//
//  LCPet.swift
//  LC-COMBINED: Pip, a little pet that walks and hops over LiveContainer. Drag to pick up and
//  throw, tap to pet. A custom picture can replace the drawing.
//

import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

final class LCPet: ObservableObject {
    static let shared = LCPet()
    static let key = "LCPetEnabled"
    private static let file = LCPath.docPath.appendingPathComponent("LCAppearance/pet.png")

    @Published private(set) var image = UIImage(contentsOfFile: LCPet.file.path)
    @Published private(set) var pack = LCPetPack()
    private weak var view: LCPetView?

    /// Shows or removes the pet to match the toggle.
    func refresh() {
        guard LCUtils.appGroupUserDefault.bool(forKey: Self.key) else {
            view?.removeFromSuperview()
            return
        }
        guard view == nil,
              let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .flatMap({ $0.windows }).first(where: { $0.isKeyWindow }) else { return }
        let pet = LCPetView(image: image, pack: pack)
        pet.center = CGPoint(x: window.bounds.midX, y: window.safeAreaInsets.top + 80)
        window.addSubview(pet)
        view = pet
    }

    /// Uses a downloaded pet zip. Returns what went wrong, or nil.
    func importPack(_ zip: URL) -> String? {
        if let problem = LCPetPack.install(zip) { return problem }
        setImage(nil, keepPack: true)
        return nil
    }

    /// Saves a picture to use as the pet; nil brings Pip back.
    func setImage(_ picked: UIImage?, keepPack: Bool = false) {
        if !keepPack { try? FileManager.default.removeItem(at: LCPetPack.folder) }
        pack = LCPetPack()
        var small: UIImage?
        if let picked, picked.size.width > 0, picked.size.height > 0 {
            let scale = min(1, 216 / max(picked.size.width, picked.size.height))
            let size = CGSize(width: picked.size.width * scale, height: picked.size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                picked.draw(in: CGRect(origin: .zero, size: size))
            }
        }
        if let data = small?.pngData() {
            try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try? data.write(to: Self.file, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: Self.file)
        }
        image = small
        view?.removeFromSuperview()
        view = nil
        refresh()
    }
}

private enum LCPetMood {
    case happy, love, worried, scared, hurt

    var bubble: String {
        switch self {
        case .happy: return ""
        case .love: return "💕"
        case .worried: return "💧"
        case .scared: return "❗️"
        case .hurt: return "💢"
        }
    }
}

final class LCPetView: UIView {
    private static let side: CGFloat = 72
    private let art: LCPetArt
    private let bubble = UILabel(frame: CGRect(x: 44, y: -14, width: 30, height: 28))
    private var link: CADisplayLink?
    private var velocity = CGVector.zero
    private var airborne = true
    private var held = false
    private var mood = LCPetMood.happy
    private var moodLeft: CFTimeInterval = 0
    private var actionLeft: CFTimeInterval = 1
    private var clock: CFTimeInterval = 0
    private var grab = CGPoint.zero
    // Positive is flattened, negative is stretched.
    private var squash: CGFloat = 0
    private var facing: CGFloat = 1
    private var ignored: CFTimeInterval = 0
    private var glance = CGPoint.zero
    private var glanceLeft: CFTimeInterval = 0
    private var blinkIn: CFTimeInterval = 3
    private var danceLeft: CFTimeInterval = 0
    private var row = LCPetPack.Row.idle
    private var rowTime: CFTimeInterval = 0
    private lazy var watcher = LCTouchWatcher { [weak self] in self?.noticed($0) }

    init(image: UIImage?, pack: LCPetPack?) {
        art = LCPetArt(image: image, pack: pack)
        super.init(frame: CGRect(x: 0, y: 0, width: Self.side, height: Self.side))
        art.frame = bounds
        addSubview(art)
        bubble.font = .systemFont(ofSize: 20)
        addSubview(bubble)
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(dragged)))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(petted)))
        isAccessibilityElement = true
        accessibilityLabel = pack?.name ?? "Your pet"
        accessibilityHint = "Double tap to pet"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // The display link keeps the view alive, so it stops when the view leaves.
        link?.invalidate()
        link = nil
        watcher.view?.removeGestureRecognizer(watcher)
        guard let window else { return }
        window.addGestureRecognizer(watcher)
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    override func accessibilityActivate() -> Bool {
        petted()
        return true
    }

    /// A touch anywhere: look at it, and wake up if dozing.
    private func noticed(_ point: CGPoint) {
        if ignored > 25, !airborne {
            velocity = CGVector(dx: 0, dy: -450)
            airborne = true
        }
        ignored = 0
        glance = point
        glanceLeft = 1.5
    }

    private func feel(_ new: LCPetMood, for seconds: CFTimeInterval) {
        mood = new
        moodLeft = seconds
    }

    @objc private func petted() {
        feel(.love, for: 2.5)
        ignored = 0
        squash = 0.3
        if !airborne { velocity = .zero }
        actionLeft = 2.5
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let heart = UILabel()
        heart.text = "❤️"
        heart.sizeToFit()
        heart.center = CGPoint(x: center.x + .random(in: -24...24), y: frame.minY)
        superview?.addSubview(heart)
        UIView.animate(withDuration: 0.9, animations: {
            heart.center.y -= 50
            heart.alpha = 0
        }, completion: { _ in heart.removeFromSuperview() })
    }

    @objc private func dragged(_ pan: UIPanGestureRecognizer) {
        let point = pan.location(in: superview)
        switch pan.state {
        case .began:
            held = true
            grab = CGPoint(x: center.x - point.x, y: center.y - point.y)
            feel(.worried, for: 1)
        case .changed:
            center = CGPoint(x: point.x + grab.x, y: point.y + grab.y)
            let finger = pan.velocity(in: superview)
            feel(hypot(finger.x, finger.y) > 700 ? .scared : .worried, for: 1)
        default:
            held = false
            airborne = true
            let finger = pan.velocity(in: superview)
            velocity = CGVector(dx: min(max(finger.x, -2500), 2500), dy: min(max(finger.y, -2500), 2500))
            feel(hypot(finger.x, finger.y) > 500 ? .scared : .worried, for: 1.5)
        }
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let window = superview else { return }
        // Sheets opened later would otherwise cover the pet.
        if window.subviews.last !== self, !(window.subviews.last is UILabel) {
            window.bringSubviewToFront(self)
        }
        let dt = min(link.targetTimestamp - link.timestamp, 1.0 / 30)
        clock += dt
        if !held { move(dt, in: window) }

        moodLeft -= dt
        if moodLeft <= 0, !held, !airborne {
            // Getting hurt or scared wears off through worry.
            if mood == .hurt || mood == .scared { feel(.worried, for: 1.5) } else { mood = .happy }
        }
        animate(dt)
    }

    private func animate(_ dt: CFTimeInterval) {
        ignored += dt
        glanceLeft -= dt
        danceLeft -= dt
        blinkIn -= dt
        if blinkIn < -0.15 { blinkIn = .random(in: 2...5) }
        let asleep = ignored > 25 && mood == .happy && !held && !airborne
        let still = UIAccessibility.isReduceMotionEnabled
        let walking = !airborne && !held && velocity.dx != 0
        if velocity.dx != 0 { facing = velocity.dx < 0 ? -1 : 1 }

        bubble.text = asleep ? "💤" : mood.bubble
        art.mood = mood
        art.eyesShut = asleep || blinkIn < 0
        // Feet step when walking and kick when off the ground.
        art.step = walking ? CGFloat(sin(clock * 12)) : (held || airborne) && !still ? CGFloat(sin(clock * 20)) : 0
        var eyes = CGPoint.zero
        if glanceLeft > 0, !asleep {
            let dx = glance.x - center.x, dy = glance.y - center.y, far = max(hypot(dx, dy), 1)
            eyes = CGPoint(x: dx / far * 4 * facing, y: dy / far * 3)
        }
        art.look = eyes

        if let pack = art.pack {
            // The pet brings its own animations, so no squashing or flipping.
            let next: LCPetPack.Row
            if mood == .hurt { next = .failed }
            else if airborne || held || mood == .scared { next = .jump }
            else if mood == .love || danceLeft > 0 { next = .wave }
            else if mood == .worried { next = .waiting }
            else if walking { next = facing < 0 ? .runLeft : .runRight }
            else { next = .idle }
            if next != row { row = next; rowTime = 0 }
            rowTime += asleep ? dt / 4 : dt
            if next == .idle, pack.canLook, glanceLeft > 0, !asleep {
                art.sprite = pack.look(dx: glance.x - center.x, dy: glance.y - center.y)
            } else {
                art.sprite = pack.frame(next, at: still ? 0 : rowTime)
            }
            art.setNeedsDisplay()
            return
        }

        // Stretches with speed in the air, springs back after landing, breathes at rest.
        let target = airborne && !held ? -min(abs(velocity.dy) / 5000, 0.22) : 0
        squash += (target - squash) * min(CGFloat(dt) * 10, 1)
        let breath = CGFloat(sin(clock * (asleep ? 1.5 : 3))) * (asleep ? 0.06 : 0.03)
        let flat = still ? 0 : squash + breath
        var lean: CGFloat = 0
        if held { lean = CGFloat(sin(clock * 9)) * 0.2 }
        else if danceLeft > 0 { lean = CGFloat(sin(clock * 14)) * 0.25 }
        else if walking { lean = art.step * 0.1 }
        let bob = walking ? abs(art.step) * 4 : 0
        // Scales from the feet, so squashing never lifts them off the floor.
        art.transform = CGAffineTransform(translationX: 0, y: Self.side / 2 * flat - bob)
            .rotated(by: still ? 0 : lean)
            .scaledBy(x: (1 + flat) * facing, y: 1 - flat)
        art.setNeedsDisplay()
    }

    private func move(_ dt: CFTimeInterval, in window: UIView) {
        let t = CGFloat(dt), half = Self.side / 2, safe = window.safeAreaInsets
        let left = safe.left + half, right = window.bounds.width - safe.right - half
        let top = safe.top + half
        // Stands just above the tab bar.
        let floor = window.bounds.height - safe.bottom - 49 - half
        var at = center

        if airborne {
            velocity.dy += 2200 * t
        } else {
            actionLeft -= dt
            if ignored > 25 { velocity.dx = 0 }
            else if actionLeft <= 0, mood == .happy || mood == .love { chooseAction() }
            if mood == .hurt || mood == .scared { velocity.dx = 0 }
        }
        at.x += velocity.dx * t
        at.y += velocity.dy * t

        if at.x < left || at.x > right {
            if abs(velocity.dx) > 900 { feel(.hurt, for: 2) }
            at.x = min(max(at.x, left), right)
            velocity.dx *= -0.5
        }
        if at.y < top {
            at.y = top
            velocity.dy = abs(velocity.dy) * 0.5
        }
        if at.y >= floor {
            at.y = floor
            if airborne {
                if velocity.dy > 1100 { feel(.hurt, for: 2) }
                squash = min(velocity.dy / 3000, 0.35)
                if velocity.dy > 350 {
                    velocity = CGVector(dx: velocity.dx * 0.7, dy: -velocity.dy * 0.35)
                } else {
                    velocity = .zero
                    airborne = false
                    actionLeft = 1
                }
            }
        } else {
            airborne = true
        }
        center = at
    }

    private func chooseAction() {
        actionLeft = .random(in: 0.6...2)
        velocity = .zero
        if UIAccessibility.isReduceMotionEnabled { return }
        switch Int.random(in: 0..<10) {
        case 0, 1:
            velocity = CGVector(dx: .random(in: -200...200), dy: .random(in: -900 ... -550))
            airborne = true
        case 2, 3, 4, 5:
            velocity.dx = .random(in: 50...110) * (Bool.random() ? 1 : -1)
        case 6:
            danceLeft = 1.2
            actionLeft = 1.2
        case 7:
            // Looks around.
            glance = CGPoint(x: .random(in: 0...(superview?.bounds.width ?? 1)), y: .random(in: 0...center.y))
            glanceLeft = actionLeft
        default:
            break
        }
    }
}

/// Reports where each touch starts, then fails at once so it never takes the touch from the app.
private final class LCTouchWatcher: UIGestureRecognizer {
    private let onTouch: (CGPoint) -> Void

    init(onTouch: @escaping (CGPoint) -> Void) {
        self.onTouch = onTouch
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first { onTouch(touch.location(in: view)) }
        state = .failed
    }
}

/// Pip, drawn in a 72-point square, or the user's picture.
private final class LCPetArt: UIView {
    private let image: UIImage?
    let pack: LCPetPack?
    var sprite: CGImage?
    var mood = LCPetMood.happy
    var step: CGFloat = 0
    var eyesShut = false
    var look = CGPoint.zero

    init(image: UIImage?, pack: LCPetPack?) {
        self.image = image
        self.pack = pack
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ rect: CGRect) {
        if pack != nil {
            if let sprite {
                let width = bounds.height * 192 / 208
                UIImage(cgImage: sprite).draw(in: CGRect(x: (bounds.width - width) / 2, y: 0,
                                                         width: width, height: bounds.height))
            }
            return
        }
        if let image {
            let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            // Sits on the bottom edge, so it stands on the floor.
            image.draw(in: CGRect(x: (bounds.width - size.width) / 2, y: bounds.height - size.height,
                                  width: size.width, height: size.height))
            return
        }
        let body = UIColor(red: 0.45, green: 0.42, blue: 0.85, alpha: 1)
        let ink = UIColor(red: 0.12, green: 0.1, blue: 0.25, alpha: 1)

        body.setFill()
        oval(17, 61 - max(step, 0) * 4, 15, 10)
        oval(40, 61 - max(-step, 0) * 4, 15, 10)
        oval(8, 18, 56, 50)

        UIColor(red: 0.3, green: 0.75, blue: 0.45, alpha: 1).setFill()
        oval(36, 5, 17, 10)
        line([(36, 20), (37, 10)], UIColor(red: 0.2, green: 0.55, blue: 0.35, alpha: 1))

        switch mood {
        case .happy, .worried:
            if eyesShut {
                line([(24, 41), (31, 41)], ink)
                line([(43, 41), (50, 41)], ink)
            } else {
                ink.setFill()
                oval(24 + look.x, 36 + look.y, 7, 9)
                oval(43 + look.x, 36 + look.y, 7, 9)
            }
        case .love:
            ("♥" as NSString).draw(at: CGPoint(x: 21, y: 30), withAttributes: heart)
            ("♥" as NSString).draw(at: CGPoint(x: 41, y: 30), withAttributes: heart)
        case .scared:
            UIColor.white.setFill()
            oval(21, 33, 13, 14)
            oval(39, 33, 13, 14)
            ink.setFill()
            oval(26, 38, 4, 4)
            oval(44, 38, 4, 4)
        case .hurt:
            line([(23, 36), (31, 40), (23, 44)], ink)
            line([(50, 36), (42, 40), (50, 44)], ink)
        }

        switch mood {
        case .happy, .love:
            line([(30, 51), (36, 56), (43, 51)], ink)
        case .worried:
            line([(22, 34), (31, 30)], ink)
            line([(51, 34), (42, 30)], ink)
            line([(30, 54), (34, 52), (39, 54), (43, 52)], ink)
        case .scared:
            ink.setFill()
            oval(32, 50, 9, 11)
        case .hurt:
            line([(30, 56), (36, 51), (43, 56)], ink)
        }
    }

    private var heart: [NSAttributedString.Key: Any] {
        [.font: UIFont.systemFont(ofSize: 17), .foregroundColor: UIColor.systemPink]
    }

    private func oval(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
        UIBezierPath(ovalIn: CGRect(x: x, y: y, width: width, height: height)).fill()
    }

    private func line(_ points: [(CGFloat, CGFloat)], _ color: UIColor) {
        let path = UIBezierPath()
        for (index, point) in points.enumerated() {
            let at = CGPoint(x: point.0, y: point.1)
            if index == 0 { path.move(to: at) } else { path.addLine(to: at) }
        }
        path.lineWidth = 2.5
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        color.setStroke()
        path.stroke()
    }
}
