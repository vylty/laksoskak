//
//  LCLaunchCurtain.swift
//  LC-COMBINED: the moment between Run and the relaunch. The app's icon flies from
//  its card to the middle of the screen and lights it in the app's color.
//

import SwiftUI
import UIKit

@MainActor
enum LCLaunchCurtain {
    private static var window: UIWindow?

    /// Returns once the animation has been seen. The caller then relaunches, which ends the process.
    static func cover(_ app: LCAppModel) async {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })
        else { return }

        let info: LCAppInfo = app.appInfo
        let id = info.relativeBundlePath ?? ""
        let darkIcon = LCUtils.appGroupUserDefault.bool(forKey: "darkModeIcon")
        let icon: UIImage? = LCStyle.shared.customIcon(for: id) ?? info.iconIsDarkIcon(darkIcon)

        // The same color as the app's card.
        let dynamic = LCUtils.appGroupUserDefault.object(forKey: "dynamicColors") as? Bool ?? true
        let cached: UIColor? = darkIcon ? info.cachedColorDark : info.cachedColor
        let iconColor: Color? = dynamic ? cached.map { Color(uiColor: $0).lcVivid } : nil
        let tint: Color = iconColor ?? LCTheme.current.color ?? .blue

        let from: CGRect? = id.isEmpty ? nil : LCFunnies.shared.anchors.allObjects
            .first { $0.appID == id && $0.window != nil }
            .map { $0.convert($0.bounds, to: nil) }

        let host = UIHostingController(rootView: LCCurtainView(icon: icon, name: info.displayName() ?? "",
                                                               tint: tint, from: from))
        host.view.backgroundColor = .clear
        let curtain = UIWindow(windowScene: scene)
        curtain.windowLevel = .alert + 1
        curtain.overrideUserInterfaceStyle = scene.windows.first?.overrideUserInterfaceStyle ?? .unspecified
        curtain.rootViewController = host
        curtain.isHidden = false
        window = curtain
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        try? await Task.sleep(nanoseconds: UIAccessibility.isReduceMotionEnabled ? 250_000_000 : 550_000_000)

        // The relaunch ends the process. If it doesn't, don't leave the screen covered.
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            lift()
        }
    }

    private static func lift() {
        guard let curtain = window else { return }
        UIView.animate(withDuration: 0.25, animations: { curtain.alpha = 0 }) { _ in
            curtain.isHidden = true
            LCLaunchCurtain.window = nil
        }
    }
}

private struct LCCurtainView: View {
    let icon: UIImage?
    let name: String
    let tint: Color
    /// The icon on its card, in screen coordinates. Nil when launched from somewhere else.
    let from: CGRect?

    @State private var open = false

    private let side: CGFloat = 132

    var body: some View {
        let still = UIAccessibility.isReduceMotionEnabled
        let data = LCStyle.shared.data
        return GeometryReader { screen in
            let size = screen.size
            let middle = CGPoint(x: size.width / 2, y: size.height * 0.42)
            let start = from ?? CGRect(x: middle.x - side / 4, y: middle.y - side / 4, width: side / 2, height: side / 2)
            let moved = open || still
            ZStack {
                Color(uiColor: .systemBackground)
                    .opacity(open ? 1 : 0)
                Circle()
                    .fill(RadialGradient(colors: [tint.opacity(0.55), tint.opacity(0)],
                                         center: .center, startRadius: 0, endRadius: size.height * 0.45))
                    .frame(width: size.height * 0.9, height: size.height * 0.9)
                    .scaleEffect(moved ? 1 : 0.15)
                    .position(middle)
                    .opacity(open ? 1 : 0)
                mark
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: side * data.iconShape.radiusFactor, style: .continuous))
                    .shadow(color: tint.opacity(0.6), radius: 30, y: 12)
                    .scaleEffect(moved ? 1 : start.width / side)
                    .position(moved ? middle : CGPoint(x: start.midX, y: start.midY))
                    .opacity(still && !open ? 0 : 1)
                Text(name)
                    .font(.system(size: 22, weight: .semibold, design: data.font.design))
                    .lineLimit(1)
                    .padding(.horizontal, 24)
                    .position(x: middle.x, y: middle.y + side / 2 + 34)
                    .opacity(open ? 1 : 0)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(still ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.72)) {
                open = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }

    @ViewBuilder private var mark: some View {
        if let icon {
            let look = LCStyle.shared.iconLook()
            Image(uiImage: look.image(icon, corner: LCStyle.shared.data.iconShape.radiusFactor))
                .resizable()
                .aspectRatio(contentMode: .fill)
                .modifier(look)
        } else {
            Image(systemName: "square.and.arrow.down.on.square")
                .font(.system(size: 64))
                .foregroundColor(tint)
        }
    }
}
