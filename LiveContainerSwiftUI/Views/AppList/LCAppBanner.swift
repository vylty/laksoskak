//
//  LCAppBanner.swift
//  LiveContainerSwiftUI
//
//  Created by s s on 2024/8/21.
//

import Foundation
import SwiftUI
import UniformTypeIdentifiers
import UIKit

protocol LCAppBannerDelegate {
    func removeApp(app: LCAppModel)
    func installMdm(data: Data)
    func openNavigationView(view: AnyView)
    func promptForGeneratedIconStyle() async -> GeneratedIconStyle?
}

struct LCAppBanner : View {
    @State var appInfo: LCAppInfo
    var delegate: LCAppBannerDelegate
    
    @ObservedObject var model : LCAppModel
    
    @Binding var appDataFolders: [String]
    @Binding var tweakFolders: [String]
    
    @StateObject private var appRemovalAlert = YesNoHelper()
    @StateObject private var appFolderRemovalAlert = YesNoHelper()
    
    @State private var saveIconExporterShow = false
    @State private var saveIconFile : ImageDocument?
    
    @State private var errorShow = false
    @State private var errorInfo = ""
    
    @AppStorage("dynamicColors", store: LCUtils.appGroupUserDefault) var dynamicColors = true
    // LC-COMBINED: color theme
    @AppStorage(LCTheme.key, store: LCUtils.appGroupUserDefault) var theme = LCTheme.original
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) var darkModeIcon = false

    // LC-COMBINED: customization
    @ObservedObject private var style = LCStyle.shared
    @State private var pickingIcon = false
    @ObservedObject private var editMode = LCEditMode.shared
    @ObservedObject private var funnies = LCFunnies.shared

    @State private var mainColor : Color
    @State private var icon: UIImage
    
    @Environment(\.colorScheme) var colorScheme
    @EnvironmentObject private var sharedModel : SharedModel
    
    init(appModel: LCAppModel, delegate: LCAppBannerDelegate, appDataFolders: Binding<[String]>, tweakFolders: Binding<[String]>) {
        _appInfo = State(initialValue: appModel.appInfo)
        _appDataFolders = appDataFolders
        _tweakFolders = tweakFolders
        self.delegate = delegate
        
        _model = ObservedObject(wrappedValue: appModel)
        _mainColor = State(initialValue: Color.clear)
        _icon = State(initialValue: LCStyle.shared.customIcon(for: appModel.appInfo.relativeBundlePath)
            ?? appModel.appInfo.iconIsDarkIcon(LCUtils.appGroupUserDefault.bool(forKey: "darkModeIcon")))
        _mainColor = State(initialValue: extractMainHueColor())

    }
    @State private var mainHueColor: CGFloat? = nil
    
    var body: some View {
        Group {
            if style.data.layout == .grid {
                gridTile
            } else {
                row
            }
        }
        .fileExporter(
            isPresented: $saveIconExporterShow,
            document: saveIconFile,
            contentType: .image,
            defaultFilename: "\(appInfo.displayName()!) Icon.png",
            onCompletion: { result in
            
        })
        // While editing there is no menu: a long press drags.
        .betterContextMenu(menuProvider: makeContextMenu, enabled: { !LCEditMode.shared.apps })
        // Outside the menu's hosting controller, or it can't see the scroll view.
        .modifier(LCScrollPop())
        .modifier(LCEditableApp(editing: editMode.apps, id: LCAppSortManager.shared.getUniqueIdentifier(for: model) ?? "",
                                name: model.displayName, icon: style.iconLook().image(icon, corner: style.data.iconShape.radiusFactor),
                                canRemove: !model.uiIsShared, angle: style.data.layout == .grid ? 1.8 : 0.6,
                                remove: { Task { await uninstall() } }))
        .alert("lc.appBanner.confirmUninstallTitle".loc, isPresented: $appRemovalAlert.show) {
            Button(role: .destructive) {
                appRemovalAlert.close(result: true)
            } label: {
                Text("lc.appBanner.uninstall".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                appRemovalAlert.close(result: false)
            }
        } message: {
            Text("lc.appBanner.confirmUninstallMsg %@".localizeWithFormat(appInfo.displayName()!))
        }
        .alert("lc.appBanner.deleteDataTitle".loc, isPresented: $appFolderRemovalAlert.show) {
            Button(role: .destructive) {
                appFolderRemovalAlert.close(result: true)
            } label: {
                Text("lc.common.delete".loc)
            }
            Button("lc.common.no".loc, role: .cancel) {
                appFolderRemovalAlert.close(result: false)
            }
        } message: {
            Text("lc.appBanner.deleteDataMsg %@".localizeWithFormat(appInfo.displayName()!))
        }
        
        .alert("lc.common.error".loc, isPresented: $errorShow){
            Button("lc.common.ok".loc, action: {
            })
            Button("lc.common.copy".loc, action: {
                copyError()
            })
        } message: {
            Text(errorInfo)
        }
        .onChange(of: darkModeIcon) { newVal in
            reloadIcon(dark: newVal)
        }
        .onChange(of: style.iconVersion) { _ in
            reloadIcon(dark: darkModeIcon)
        }
        .sheet(isPresented: $pickingIcon) {
            LCImagePicker { style.setCustomIcon($0, for: appInfo.relativeBundlePath) }
        }
    }
    
    // MARK: LC-COMBINED: card layouts

    private var baseColor: Color {
        // Cards follow the tint, as the icons no longer show their own color.
        if dynamicColors { return style.data.iconStyle == .tinted ? Color(lcHex: style.data.iconTint) : mainColor.lcVivid }
        if let themed = theme.color { return themed }
        // The original monochrome only works on the soft style.
        return style.data.card == .soft ? Color("FontColor") : .blue
    }

    private var onSolid: Bool { style.data.card == .gradient }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: style.data.cardRadius, style: .continuous)
    }

    private func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: style.data.font.design)
    }

    private func appIcon(_ side: CGFloat) -> some View {
        Image(uiImage: style.iconLook().image(icon, corner: style.data.iconShape.radiusFactor))
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: side, height: side)
            .modifier(style.iconLook())
            .clipShape(RoundedRectangle(cornerRadius: side * style.data.iconShape.radiusFactor, style: .continuous))
            // The icon casts its own color. Applied before the anchor, which is a UIKit view.
            .shadow(color: baseColor.opacity(0.4), radius: 7, y: 3)
            .background(LCIconAnchor(radius: side * style.data.iconShape.radiusFactor,
                                     appID: appInfo.relativeBundlePath ?? ""))
            // Gone from the card while it floats around.
            .opacity(funnies.floating ? 0 : 1)
    }

    @ViewBuilder private var badges: some View {
        if model.uiIsShared { badge("arrowshape.turn.up.left.fill", "BadgeColor") }
        if model.uiIsJITNeeded { badge("bolt.fill", "JITBadgeColor") }
#if is32BitSupported
        if model.uiIs32bit {
            Text("32")
                .font(.system(size: 8))
                .foregroundColor(.white)
                .frame(width: 16, height:16)
                .background(Capsule().fill(Color("32BitBadgeColor")))
        }
#endif
        if model.uiIsLocked && !model.uiIsHidden { badge("lock.fill", "BadgeColor") }
    }

    private func badge(_ symbol: String, _ color: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 8))
            .foregroundColor(.white)
            .frame(width: 16, height:16)
            .background(Capsule().fill(Color(color)))
    }

    private var row: some View {
        let compact = style.data.layout == .compact
        let side: CGFloat = compact ? CGFloat(style.data.iconSize) * 0.72 : CGFloat(style.data.iconSize)
        // A picked theme colors the small text too; otherwise it stays neutral.
        let textColor: Color = onSolid ? .white.opacity(0.85)
            : (!dynamicColors && theme.color != nil) ? baseColor
            : .secondary
        return HStack(spacing: 10) {
            HStack(spacing: 12) {
                appIcon(side)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(model.displayName).font(font(17, .semibold)).foregroundColor(onSolid ? .white : .primary)
                        badges
                    }
                    if !compact {
                        if style.data.showBundleInfo {
                            Text("\(model.version) - \(model.bundleIdentifier)").font(font(12))
                        }
                        if !model.uiRemark.isEmpty {
                            Text(model.uiRemark).font(font(12))
                        }
                        if style.data.showContainer {
                            HStack(spacing: 4) {
                                Image(systemName: "folder").accessibilityHidden(true)
                                Text(model.uiSelectedContainer?.name ?? "lc.appBanner.noDataFolder".loc)
                            }
                            .font(font(11))
                        }
                    }
                }
                .foregroundColor(textColor)
                .lineLimit(1)
            }
            .allowsHitTesting(false)
            Spacer(minLength: 0)
            runButton
        }
        .padding(.horizontal, 14)
        .frame(height: max(compact ? 62 : 88, side + (compact ? 18 : 28)))
        .background {
            LCCardBackground(base: baseColor, dynamic: dynamicColors, shape: cardShape)
                .onTapGesture(count: 2) {
                    openSettings()
                }
        }
    }

    private var runButton: some View {
        let fill: Color = onSolid ? .white : baseColor
        let label: Color = onSolid ? baseColor.lcDeep() : baseColor.lcContrast(colorScheme)
        let shape = RoundedRectangle(cornerRadius: style.data.buttonShape.radius, style: .continuous)
        let title = style.data.runText.isEmpty ? "lc.appBanner.run".loc : style.data.runText
        return Button(action: launch) {
            ZStack {
                if !model.isSigningInProgress {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill").font(.system(size: 10))
                        Text(title)
                            .font(font(15, .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.1)
                    }
                    .foregroundColor(label)
                } else {
                    ProgressView().progressViewStyle(.circular)
                }
            }
            .padding(.horizontal, 10)
            .frame(idealWidth: 78)
            .frame(height: 34)
            .fixedSize()
            .background(GeometryReader { g in
                if !model.isSigningInProgress {
                    shape.fill(fill)
                } else {
                    let w = g.size.width
                    let h = g.size.height
                    shape.fill(fill).opacity(0.2)
                    Circle()
                        .fill(fill)
                        .frame(width: w * 2, height: w * 2)
                        .offset(x: (model.signProgress - 2) * w, y: h/2-w)
                        .animation(.easeOut(duration: 0.25), value: model.signProgress)
                }
            })
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(LCPressStyle())
        .disabled(model.isAppRunning)
        .accessibilityLabel("\(title) \(model.displayName)")
    }

    /// Home screen style: tap to run, long press for the menu.
    private var gridTile: some View {
        Button(action: launch) {
            VStack(spacing: 6) {
                appIcon(min(CGFloat(style.data.iconSize), style.data.gridColumns == 5 ? 48 : 68))
                    .overlay {
                        if model.isSigningInProgress { ProgressView().progressViewStyle(.circular) }
                    }
                Text(model.displayName)
                    .font(font(11, .medium))
                    .foregroundColor(onSolid ? .white : .primary)
                    .lineLimit(1)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .background {
                LCCardBackground(base: baseColor, dynamic: dynamicColors, shape: cardShape,
                                 light: UnitPoint(x: 0.5, y: 0.3), reach: 90)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(LCPressStyle())
        .disabled(model.isAppRunning)
    }

    private func launch() {
        if #available(iOS 16.0, *) {
            if let currentDataFolder = model.uiSelectedContainer?.folderName,
               MultitaskManager.isUsing(container: currentDataFolder) {
                var found = false
                if #available(iOS 16.1, *) {
                    found = MultitaskWindowManager.openExistingAppWindow(dataUUID: currentDataFolder)
                }
                if !found {
                    found = MultitaskDockManager.shared.bringMultitaskViewToFront(uuid: currentDataFolder)
                }
                if found {
                    return
                }
            }
        }
        Task{ await runApp() }
    }

    private func reloadIcon(dark: Bool) {
        icon = style.customIcon(for: appInfo.relativeBundlePath) ?? appInfo.iconIsDarkIcon(dark)
        mainColor = extractMainHueColor()
    }

    func makeContextMenu() -> UIMenu {
        var menuChildren: [UIMenuElement] = []

        // 1. Containers Picker (Equivalent to a Menu with single selection)
        if model.uiContainers.count > 1 {
            let containerActions = model.uiContainers.map { container in
                UIAction(title: container.name,
                         state: container == model.uiSelectedContainer ? .on : .off) { _ in
                    model.uiSelectedContainer = container
                }
            }
            let containerMenu = UIMenu(title: "Containers", options: .displayInline, children: containerActions)
            menuChildren.append(containerMenu)
        }

        // 2. Main Section
        var sectionChildren: [UIMenuElement] = []

        // Open Data Folder
        if !model.uiIsShared, model.uiSelectedContainer != nil {
            let openFolder = UIAction(title: "lc.appBanner.openDataFolder".loc,
                                      image: UIImage(systemName: "folder")) { _ in
                openDataFolder()
            }
            sectionChildren.append(openFolder)
        }

        // Multitask Toggle
        if #available(iOS 16.0, *) {
            let runTitle = model.shouldLaunchInMultitaskMode ? "lc.appBanner.run".loc : "lc.appBanner.multitask".loc
            let runImage = model.shouldLaunchInMultitaskMode ? "play.fill" : "macwindow.badge.plus"
            
            let multitaskAction = UIAction(title: runTitle, image: UIImage(systemName: runImage)) { _ in
                Task { await runApp(multitask: !model.shouldLaunchInMultitaskMode) }
            }
            sectionChildren.append(multitaskAction)
        }

        // Submenu: Add to Home Screen
        let subMenuActions = [
            UIAction(title: "lc.appBanner.copyLaunchUrl".loc, image: UIImage(systemName: "link")) { _ in
                copyLaunchUrl()
            },
            UIAction(title: "lc.appBanner.saveAppIcon".loc, image: UIImage(systemName: "square.and.arrow.down")) { _ in
                Task { await saveIcon() }
            },
            UIAction(title: "lc.appBanner.createAppClip".loc, image: UIImage(systemName: "appclip")) { _ in
                Task { await openSafariViewToCreateAppClip() }
            }
        ]
        let addToHomeMenu = UIMenu(title: "lc.appBanner.addToHomeScreen".loc,
                                   image: UIImage(systemName: "plus.app"),
                                   children: subMenuActions)
        sectionChildren.append(addToHomeMenu)

        // LC-COMBINED: custom icon
        sectionChildren.append(UIAction(title: "Change icon", image: UIImage(systemName: "photo")) { _ in
            pickingIcon = true
        })
        if style.customIcon(for: appInfo.relativeBundlePath) != nil {
            sectionChildren.append(UIAction(title: "Reset icon", image: UIImage(systemName: "arrow.counterclockwise")) { _ in
                style.setCustomIcon(nil, for: appInfo.relativeBundlePath)
            })
        }

        sectionChildren.append(UIAction(title: "Edit apps", image: UIImage(systemName: "square.grid.2x2")) { _ in
            LCEditMode.shared.apps = true
        })

        // Settings
        let settingsAction = UIAction(title: "lc.tabView.settings".loc, image: UIImage(systemName: "gear")) { _ in
            openSettings()
        }
        sectionChildren.append(settingsAction)

        // Destructive Uninstall
        if !model.uiIsShared {
            let uninstallAction = UIAction(title: "lc.appBanner.uninstall".loc,
                                           image: UIImage(systemName: "trash"),
                                           attributes: .destructive) { _ in
                Task { await uninstall() }
            }
            sectionChildren.append(uninstallAction)
        }

        // Wrap the section in an inline menu to mimic SwiftUI Section behavior
        let mainSection = UIMenu(title: appInfo.relativeBundlePath, options: .displayInline, children: sectionChildren)
        menuChildren.append(mainSection)

        return UIMenu(title: "", children: menuChildren)
    }
    
    func runApp(multitask: Bool? = nil) async {
        if appInfo.isLocked && !sharedModel.isHiddenAppUnlocked {
            do {
                if !(try await LCUtils.authenticateUser()) {
                    return
                }
            } catch {
                errorInfo = error.localizedDescription
                errorShow = true
                return
            }
        }

        do {
            try await model.runApp(multitask: multitask)
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }

    
    func openSettings() {
        delegate.openNavigationView(view: AnyView(LCAppSettingsView(model: model, appDataFolders: $appDataFolders, tweakFolders: $tweakFolders)))
    }
    
    
    func openDataFolder() {
        let url = URL(string:"shareddocuments://\(LCPath.dataPath.path)/\(model.uiSelectedContainer!.folderName)")
        UIApplication.shared.open(url!)
    }
    

    
    func uninstall() async {
        do {
            if let result = await appRemovalAlert.open(), !result {
                return
            }
            
            var doRemoveAppFolder = false
            let containers = appInfo.containers
            if !containers.isEmpty {
                if let result = await appFolderRemovalAlert.open() {
                    doRemoveAppFolder = result
                }
                
            }
            
            let fm = FileManager()
            try fm.removeItem(atPath: self.appInfo.bundlePath()!)
            self.delegate.removeApp(app: self.model)
            if doRemoveAppFolder {
                for container in containers {
                    let dataUUID = container.folderName
                    let dataFolderPath = LCPath.dataPath.appendingPathComponent(dataUUID)
                    try fm.removeItem(at: dataFolderPath)
                    LCUtils.removeAppKeychain(dataUUID: dataUUID)
                    
                    DispatchQueue.main.async {
                        self.appDataFolders.removeAll(where: { f in
                            return f == dataUUID
                        })
                    }
                }
            }
            
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }

    
    func copyLaunchUrl() {
        if let fn = model.uiSelectedContainer?.folderName {
            UIPasteboard.general.string = "livecontainer://livecontainer-launch?bundle-name=\(appInfo.relativeBundlePath!)&container-folder-name=\(fn)"
        } else {
            UIPasteboard.general.string = "livecontainer://livecontainer-launch?bundle-name=\(appInfo.relativeBundlePath!)"
        }
        
    }
    
    func openSafariViewToCreateAppClip() async {
        guard let style = await delegate.promptForGeneratedIconStyle() else {
            return
        }
        
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: appInfo.generateWebClipConfig(withContainerId: model.uiSelectedContainer?.folderName, iconStyle: style)!, format: .xml, options: 0)
            delegate.installMdm(data: data)
        } catch  {
            errorShow = true
            errorInfo = error.localizedDescription
        }

    }
    
    func saveIcon() async {
        guard let style = await delegate.promptForGeneratedIconStyle() else {
            return
        }
        
        let img = appInfo.generateLiveContainerWrappedIcon(with: style)!
        self.saveIconFile = ImageDocument(uiImage: img)
        self.saveIconExporterShow = true
    }
    
    func extractMainHueColor() -> Color {
        let custom = LCStyle.shared.customIcon(for: appInfo.relativeBundlePath)
        if custom != nil {
        } else if !darkModeIcon, let cachedColor = appInfo.cachedColor {
            return Color(uiColor: cachedColor)
        } else if darkModeIcon, let cachedColor = appInfo.cachedColorDark {
            return Color(uiColor: cachedColor)
        }
        
        guard let cgImage = (custom ?? appInfo.iconIsDarkIcon(darkModeIcon)).cgImage else { return Color.clear }

        let width = 1
        let height = 1
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var pixelData = [UInt8](repeating: 0, count: 4)
        
        guard let context = CGContext(data: &pixelData, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 4, space: colorSpace, bitmapInfo: bitmapInfo) else {
            return Color.clear
        }
        
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        
        let red = CGFloat(pixelData[0]) / 255.0
        let green = CGFloat(pixelData[1]) / 255.0
        let blue = CGFloat(pixelData[2]) / 255.0
        
        let averageColor = UIColor(red: red, green: green, blue: blue, alpha: 1.0)
        
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        averageColor.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        
        if brightness < 0.1 && saturation < 0.1 {
            return Color.red
        }
        
        if brightness < 0.3 {
            brightness = 0.3
        }
        
        let ans = Color(hue: hue, saturation: saturation, brightness: brightness)
        if custom != nil {
            return ans
        }
        if darkModeIcon {
            appInfo.cachedColorDark = UIColor(ans)
        } else {
            appInfo.cachedColor = UIColor(ans)
        }
        
        
        return ans
    }
    
    func copyError() {
        UIPasteboard.general.string = errorInfo
    }

}


/// The edit mode around one app: shake, minus badge and dragging.
private struct LCEditableApp: ViewModifier {
    let editing: Bool
    let id: String
    let name: String
    let icon: UIImage
    let canRemove: Bool
    let angle: Double
    let remove: () -> Void

    func body(content: Content) -> some View {
        dragging(content)
            .overlay(alignment: .topLeading) {
                if editing && canRemove {
                    LCRemoveBadge(label: "Uninstall \(name)", action: remove).offset(x: -10, y: -10)
                }
            }
            .modifier(LCJiggle(active: editing, angle: angle))
    }

    @ViewBuilder private func dragging(_ content: Content) -> some View {
        if !editing {
            content
        } else if #available(iOS 16.0, *) {
            // The icon follows the finger.
            content.allowsHitTesting(false).contentShape(Rectangle())
                .onDrag(lift) {
                    Image(uiImage: icon).resizable().frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .onDrop(of: [UTType.text], delegate: drop)
        } else {
            content.allowsHitTesting(false).contentShape(Rectangle())
                .onDrag(lift)
                .onDrop(of: [UTType.text], delegate: drop)
        }
    }

    private func lift() -> NSItemProvider {
        LCEditMode.shared.dragged = id
        return NSItemProvider(object: id as NSString)
    }

    private var drop: LCReorderDrop {
        LCReorderDrop(target: id) { target in
            if let dragged = LCEditMode.shared.dragged { LCAppSortManager.shared.move(dragged, to: target) }
        }
    }
}

/// Cards and tiles ease in as they scroll onto the screen.
private struct LCScrollPop: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            let still = reduceMotion
            content.scrollTransition { view, phase in
                view.opacity(phase.isIdentity || still ? 1 : 0.6)
                    .scaleEffect(phase.isIdentity || still ? 1 : 0.95)
            }
        } else {
            content
        }
    }
}

struct LCAppSkeletonBanner: View {
    var body: some View {
        HStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.3))
                .frame(width: 60, height: 60)
            
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 100, height: 16)
                
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 150, height: 12)
                
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 120, height: 8)
            }
            
            Spacer()
            
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.gray.opacity(0.3))
                .frame(width: 70, height: 32)
        }
        .padding()
        .frame(height: 88)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.gray.opacity(0.1)))
    }
    
}
