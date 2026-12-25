//  LC-COMBINED: SideInstaller runs as a guest app, so iOS never sees its own Shortcuts actions.

import AppIntents

struct RefreshAllAppsIntent: AppIntent {
    static var title: LocalizedStringResource { "Refresh All Apps" }
    static var description: IntentDescription { "Opens SideInstaller in LiveContainer and refreshes all your sideloaded apps." }

    func perform() async throws -> some IntentResult {
        // Tells SideInstaller this came from Shortcuts, so it doesn't ask. A web link can't set it.
        if let group = LCSharedUtils.appGroupID() {
            UserDefaults(suiteName: group)?.set(Date.now, forKey: "LCRefreshAllShortcutDate")
        }
        try await LaunchAppExtension().openURL(url: URL(string: "sideinstaller://refreshAll")!)
        return .result()
    }
}
