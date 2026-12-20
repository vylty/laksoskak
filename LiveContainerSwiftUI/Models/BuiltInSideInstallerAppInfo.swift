//
//  BuiltInSideInstallerAppInfo.swift
//  LiveContainer
//
//  LC-COMBINED: describes the SideInstaller app that is shipped inside LiveContainer's own bundle
//  (Frameworks/SideInstallerApp.framework). Modelled on BuiltInSideStoreAppInfo.
//  SideInstaller by FrizzleM, see SideInstaller/LICENSE.md.
//

final class BuiltInSideInstallerAppInfo : LCAppInfo {
    static let shared = BuiltInSideInstallerAppInfo()

    private override init() {
        super.init(bundlePath: Bundle.main.bundleURL.appendingPathComponent("Frameworks/SideInstallerApp.framework").path)
    }

    override func iconIsDarkIcon(_ isDarkIcon: Bool) -> UIImage! {
        if isDarkIcon {
            if let cachedIconDark {
                return cachedIconDark
            }
        } else {
            if let cachedIcon {
                return cachedIcon
            }
        }
        guard let iconCacheUrl = ensureAndGetIconCacheFolder() else {
            return nil
        }

        let cachedIconURL = iconCacheUrl.appendingPathComponent(isDarkIcon ? "LCAppIconDark.png" : "LCAppIconLight.png")

        var ans: UIImage? = nil
        if FileManager.default.fileExists(atPath: cachedIconURL.path) {
            ans = UIImage(contentsOfFile: cachedIconURL.path)
        }
        if let ans {
            return ans
        }

        ans = UIImage.generateIcon(forBundleURL: URL(fileURLWithPath: bundlePath()), style: isDarkIcon ? .Dark : .Light, hasBorder: true)
        if let ans {
            saveCGImage(ans.cgImage, cachedIconURL)
        }

        if isDarkIcon {
            cachedIconDark = ans
        } else {
            cachedIcon = ans
        }
        // nil when the icon cannot be generated: callers fall back to a symbol
        return ans
    }

    // The built-in app has no launch history to persist.
    override var lastLaunched: Date! {
        get { return nil }
        set { }
    }

    private func ensureAndGetIconCacheFolder() -> URL? {
        let directory = LCPath.docPath
            .appendingPathComponent("SideInstaller/Library/Caches", isDirectory: true)
            .appendingPathComponent("BuiltInSideInstallerIconCache", isDirectory: true)
        if !FileManager.default.fileExists(atPath: directory.path) {
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            } catch {
                return nil
            }
        }
        return directory
    }
}
