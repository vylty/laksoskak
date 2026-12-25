//
//  LCPet.swift
//  LC-COMBINED: Pip, a little pet that walks and hops over LiveContainer. Drag to pick up and
//  throw, tap to pet. A custom picture can replace the drawing.
//

import SwiftUI
import UIKit

final class LCPet: ObservableObject {
    static let shared = LCPet()
    static let key = "LCPetEnabled"
    private static let file = LCPath.docPath.appendingPathComponent("LCAppearance/pet.png")

    @Published private(set) var image = UIImage(contentsOfFile: LCPet.file.path)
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
        let pet = LCPetView(image: image)
        pet.center = CGPoint(x: window.bounds.midX, y: window.safeAreaInsets.top + 80)
        window.addSubview(pet)
        view = pet
    }

    /// Saves a picture to use as the pet; nil brings Pip back.
    func setImage(_ picked: UIImage?) {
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

    init(image: UIImage?) {
        art = LCPetArt(image: image)
        super.init(frame: CGRect(x: 0, y: 0, width: Self.side, height: Self.side))
        art.frame = bounds
        addSubview(art)
        bubble.font = .systemFont(ofSize: 20)
        addSubview(bubble)
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(dragged)))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(petted)))
        isAccessibilityElement = true
        accessibilityLabel = "Your pet"
        accessibilityHint = "Double tap to pet"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // The display link keeps the view alive, so it stops when the view leaves.
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    override func accessibilityActivate() -> Bool {
        petted()
        return true
    }

    private func feel(_ new: LCPetMood, for seconds: CFTimeInterval) {
        mood = new
        moodLeft = seconds
    }

    @objc private func petted() {
        feel(.love, for: 2.5)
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
        bubble.text = mood.bubble
        art.mood = mood
        let walking = !airborne && !held && velocity.dx != 0
        art.step = walking ? CGFloat(sin(clock * 12)) : 0
        var look = CGAffineTransform(rotationAngle: held ? CGFloat(sin(clock * 9)) * 0.15 : art.step * 0.06)
        if velocity.dx < 0 { look = look.scaledBy(x: -1, y: 1) }
        art.transform = look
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
            if actionLeft <= 0, mood == .happy || mood == .love { chooseAction() }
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
        actionLeft = .random(in: 1...3)
        velocity = .zero
        if UIAccessibility.isReduceMotionEnabled { return }
        switch Int.random(in: 0..<6) {
        case 0:
            velocity = CGVector(dx: .random(in: -150...150), dy: -700)
            airborne = true
        case 1, 2, 3:
            velocity.dx = Bool.random() ? 55 : -55
        default:
            break
        }
    }
}

/// Pip, drawn in a 72-point square, or the user's picture.
private final class LCPetArt: UIView {
    private let image: UIImage?
    var mood = LCPetMood.happy
    var step: CGFloat = 0

    init(image: UIImage?) {
        self.image = image
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ rect: CGRect) {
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
            ink.setFill()
            oval(24, 36, 7, 9)
            oval(43, 36, 7, 9)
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
