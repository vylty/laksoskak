import UIKit

// LC-COMBINED: added for the LiveContainer + SideInstaller build. Not part of upstream SideInstaller 2.5.0.
// Upstream: SideInstaller by FrizzleM (see ../LICENSE.md); this file only talks to the LiveContainer
// that hosts the app, through the same Objective-C runtime lookups upstream already uses
// (`+[NSUserDefaults lcMainBundle]`, `+[NSUserDefaults sideStoreExist]`).

/// The LiveContainer SideInstaller runs inside, when it does.
///
/// Inside LiveContainer `Bundle.main` is SideInstaller's own bundle, but iOS applies LiveContainer's
/// Info.plist and PlugIns folder to the process. Anything that must match what iOS sees (Live Activity
/// extension, background task identifiers) has to be looked up in LiveContainer's bundle.
enum LiveContainerHost {
    /// True when the process is LiveContainer running SideInstaller as its built-in guest.
    static var isActive: Bool { getenv("LC_HOME_PATH") != nil }

    /// LiveContainer's own bundle (`+[NSUserDefaults lcMainBundle]`); nil outside LiveContainer.
    static var bundle: Bundle? {
        guard isActive else { return nil }
        let selector = NSSelectorFromString("lcMainBundle")
        let defaults = UserDefaults.self as AnyObject
        guard defaults.responds(to: selector) else { return nil }
        return defaults.perform(selector)?.takeUnretainedValue() as? Bundle
    }

    /// True when the widget extension that draws SideInstaller's Live Activities is where iOS looks
    /// for it: in the app that owns the process. Inside LiveContainer that is LiveContainer's
    /// PlugIns folder, which the build script fills; a sideloader that removed extensions empties it.
    static var hasLiveActivityExtension: Bool {
        let owner = bundle ?? Bundle.main
        guard let plugIns = owner.builtInPlugInsURL else { return false }
        let name = "SideInstallerLiveActivity.appex"
        if FileManager.default.fileExists(atPath: plugIns.appendingPathComponent(name).path) { return true }
        // Outside LiveContainer keep the upstream rule: any extension counts.
        guard !isActive,
              let contents = try? FileManager.default.contentsOfDirectory(
                at: plugIns, includingPropertiesForKeys: nil) else { return false }
        return contents.contains { $0.pathExtension == "appex" }
    }

    /// Leaves SideInstaller and shows LiveContainer's own interface: the one button back.
    ///
    /// This is the same relaunch LiveContainer performs for its `livecontainer://livecontainer-launch?bundle-name=ui`
    /// link, called directly so no confirmation dialog stands between the tap and the switch. It does
    /// nothing outside LiveContainer.
    static func returnToLiveContainer() {
        guard isActive else { return }
        // The built-in app flags must not keep LiveContainer in guest mode on the next launch.
        let defaultsSelector = NSSelectorFromString("lcUserDefaults")
        let defaultsClass = UserDefaults.self as AnyObject
        if defaultsClass.responds(to: defaultsSelector),
           let lcDefaults = defaultsClass.perform(defaultsSelector)?.takeUnretainedValue() as? UserDefaults {
            lcDefaults.set(false, forKey: "LCOpenSideInstaller")
            lcDefaults.set(false, forKey: "LCOpenSideStore")
        }
        guard let url = URL(string: "livecontainer://livecontainer-launch?bundle-name=ui"),
              let utilsClass = NSClassFromString("LCSharedUtils")
        else { return }
        let utils = utilsClass as AnyObject
        let selector = NSSelectorFromString("launchToGuestAppWithURL:")
        guard utils.responds(to: selector) else { return }
        _ = utils.perform(selector, with: url)
    }
}
