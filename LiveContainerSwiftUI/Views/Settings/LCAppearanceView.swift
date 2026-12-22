//
//  LCAppearanceView.swift
//  LC-COMBINED: theme, app card colors and icons in one place.
//

import SwiftUI

struct LCAppearanceView: View {
    @AppStorage("dynamicColors", store: LCUtils.appGroupUserDefault) var dynamicColors = true
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) var darkModeIcon = false
    @AppStorage(LCTheme.key, store: LCUtils.appGroupUserDefault) var theme = LCTheme.original

    private let columns = [GridItem(.adaptive(minimum: 68), spacing: 8)]

    var body: some View {
        Form {
            Section {
                preview
            } header: {
                Text("Preview")
            }

            Section {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(LCTheme.allCases) { item in
                        swatch(item)
                    }
                }
                .padding(.vertical, 8)
            } header: {
                Text("Theme")
            }

            Section {
                Toggle(isOn: $dynamicColors) {
                    Text("lc.settings.dynamicColors".loc)
                }
            } header: {
                Text("App cards")
            } footer: {
                Text("lc.settings.dynamicColors.desc".loc + "\nTurn this off to color the app cards with your theme.")
            }

            if #available(iOS 18.0, *) {
                Section {
                    Toggle(isOn: $darkModeIcon) {
                        Text("lc.settings.darkModeIcon".loc)
                    }
                } header: {
                    Text("Icons")
                }
            }
        }
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// A sample app card, colored the same way as the real ones.
    private var preview: some View {
        // With dynamic colors the real cards follow each app's icon; purple stands in for one.
        let color: Color = dynamicColors ? .purple : (theme.color ?? Color("FontColor"))
        let background: Color = dynamicColors ? Color.purple.opacity(0.5) : (theme.color?.opacity(0.25) ?? Color("AppBannerBG"))
        return HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(color)
                .frame(width: 56, height: 56)
                .overlay(Image(systemName: "app.fill").font(.title).foregroundColor(.white))
            VStack(alignment: .leading, spacing: 2) {
                Text("Sample App").font(.system(size: 16)).bold()
                Text("1.0 - com.example.app").font(.system(size: 12)).foregroundColor(.secondary)
            }
            Spacer()
            Text("lc.appBanner.run".loc).bold().foregroundColor(.white)
                .padding(.horizontal, 20)
                .frame(height: 32)
                .background(Capsule().fill(color))
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(background))
        .listRowInsets(EdgeInsets())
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
