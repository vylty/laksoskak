//
//  LCWelcomeView.swift
//  LC-COMBINED: one-time welcome screen of the LiveContainer + SideInstaller build.
//

import SwiftUI

enum LCWelcome {
    /// Set once the welcome screen has been dismissed, so it never shows again.
    static let shownKey = "LCCombinedWelcomeShown"
    static let telegramURL = URL(string: "https://t.me/VyltyLabs")!

    static var shouldShow: Bool {
        !UserDefaults.standard.bool(forKey: shownKey)
    }

    static func markShown() {
        UserDefaults.standard.set(true, forKey: shownKey)
    }
}

struct LCWelcomeView: View {
    @Environment(\.openURL) private var openURL
    let onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "hand.wave.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.tint)
                    .padding(.top, 32)

                Text("Welcome!")
                    .font(.largeTitle.bold())

                Text("This is my app, made by Vyltex. It combines LiveContainer and SideInstaller in one app.")
                    .multilineTextAlignment(.center)

                Text("I built it because I found SideStore very buggy. SideInstaller is updated often and has a lot more features, so I wanted it inside LiveContainer instead. Tap the SideInstaller button in the top bar to switch to it, and use the button there to come back.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)

                Text("Thanks for using my app! This message only shows once, and I won't bother you again.")
                    .multilineTextAlignment(.center)

                Button {
                    openURL(LCWelcome.telegramURL)
                } label: {
                    Label("Join my Telegram: Vylty Labs", systemImage: "paperplane.fill")
                }
                .buttonStyle(.bordered)

                Text("Built on LiveContainer by khanhduytran0 and hugeBlack (AGPL-3.0) and SideInstaller by FrizzleM. Both keep their own licenses and credit.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)

                Button(action: onDone) {
                    Text("Continue")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 6)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .interactiveDismissDisabled()
    }
}
