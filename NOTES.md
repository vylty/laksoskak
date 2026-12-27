# NOTES: LiveContainer + SideInstaller (Vylty Labs build)

Handoff notes for a new chat. Read this, `README.md` and `INTEGRATION.md` first.

## What this is
One iOS app: LiveContainer 3.8.0 is the host, SideInstaller 2.5.0 (by FrizzleM) is built in as a guest app, and there is no SideStore. Owner: Vyltex (Telegram: https://t.me/VyltyLabs, group name Vylty Labs). The owner only has an iPhone and a Windows PC, so everything is built on GitHub Actions.

## Where things are
- Private repo: `Vyltex/sideinstaller-livecontainer-` (keep it private, the built IPA artifacts live there).
- Workflow: `.github/workflows/build-combined.yml`, runs on `runs-on: xcode-27` (Xcode 27.1). A build takes about 5 to 8 minutes.
- Last good run: 50716609682 (verify passed, IPA about 17 MB). The artifact lasts 7 days, so rebuild if it expired.
- Build: `scripts/build-combined-ipa.sh` (deps, SideInstaller, LiveContainer archive, integrate, zip, verify). Check: `scripts/verify-combined-ipa.sh`, which fails if any SideStore app, `SideStore.framework` or `SideStoreApp.framework` is present.
- The workflow skips the IPA upload in a public repo on purpose (license, see below).

## How it works
- Based on LiveContainer's own built-in SideStore mechanism, reused for SideInstaller: dylibify the SideInstaller executable into `Frameworks/SideInstallerApp.framework` with a `LCAppInfo.plist`. `LCBootstrap.m` relaunches into it as a built-in app (`isSideInstaller`, `sideInstallerExist`, `isBuiltInApp()`, selection `builtinSideInstaller`, home `Documents/SideInstaller`).
- The Live Activity extension goes in LiveContainer's `PlugIns` as `<LC id>.SideInstallerLiveActivity`. The host Info.plist has the `sideinstaller` URL scheme (second entry, LC reads index 0 as `livecontainer`), `LSApplicationQueriesSchemes` for sideinstaller and localdevvpn, and `NSSupportsLiveActivities`.
- SideInstaller: `LiveContainerHost.swift` adds the return-to-LiveContainer button and host-bundle lookups. A toolbar button in LiveContainer (shown only if the framework exists) opens it.
- Added: one-time welcome screen (`LiveContainerSwiftUI/Views/LCWelcomeView.swift`, flag `LCCombinedWelcomeShown`, hooked into `LCTabView.swift`), and a Settings section with the Telegram and SideInstaller links (`LCSettingsView.swift`).
- All edits to upstream files are marked `LC-COMBINED`. Full diff: `docs/changes-to-existing-files.diff`. The Xcode project file is not edited (synchronized folders).

## Pins and gotchas (these cost several failed runs)
- `xcode-27` runner is required: SideInstaller uses iOS 27 APIs, and `macos-latest` (Xcode 26.6) fails to compile it.
- `OPENSSL_REF=3.3.3001`: LiveContainer's ZSign does not compile against OpenSSL 4.x, and the 3.6.x tags are signed by a different team than LiveContainer's project expects (67RAULRX93).
- dylibify is pinned at commit `5daf713df9fb07724510490c88aa8e00061be14a`. litehook is NOT pinned (clones the default branch).
- The source zip has no submodule git history, so the script clones the submodules and checks out refs.
- The verifier must not flag `Metadata.appintents` or `ViewApp.intentdefinition`, those are LiveContainer's and SideInstaller's own.

## Status (honest)
- Compiled and packaged on GitHub Actions, verifier passes, installs and runs on the owner's iPhone via Sideloadly. Not every feature has been tested.
- Cannot work in this build: "Get it from SideStore" pairing and the SideStore certificate shortcut, SideInstaller in Multitask mode, SideInstaller's continued-processing background task (a Live Activity is used instead).
- JIT-less mode needs a signing certificate. SideInstaller's Certificates page can export a `.p12`, and LiveContainer imports it in Settings. Not verified end to end.

## Added 2026-12-21 and 22
- Color themes: Settings > Color theme (`LiveContainerSwiftUI/Views/LCTheme.swift`, key `LCThemeColor` in the app group defaults). SideInstaller reads the same key in `SideInstaller/ios-app/Theme.swift`; keep the two palettes in step.
- Return gesture: double tap a top corner (clock or battery side) inside a guest app, portrait only, not in Multitask. Code is in `LiveContainer/LCBootstrap.m` (`LCReturnCorners`), installed just before the guest's main. It watches `sendEvent:` and `UIStatusBarManager handleTapAction:`, and relaunches with `LCSharedUtils`.
- History: invisible corner windows did not work in all apps, so they were replaced by touch detection. It was first in TweakLoader, then moved to LCBootstrap so "Don't Load TweakLoader" apps get it too.
- Owner confirmed it works in Telegram with "Don't Load TweakLoader" off. The LCBootstrap version is not yet tested on the phone.
- Note: the repo now redirects to `Vyltex/-PRIVATE-SideInstaller-Livecontainer`. A session attached under the old name must keep using the old name for `gh api`.

## Licenses (important)
- LiveContainer is AGPL-3.0 (`LICENSE`). SideInstaller has its own license (`SideInstaller/LICENSE.md`): source can be shared, but built IPAs must NOT be redistributed, repackaged or re-signed without the author's written permission, and "SideInstaller by FrizzleM" must be credited with a link. A combined binary also conflicts with the AGPL. So: the IPA is personal use only, and releases are source-only.
- The owner plans a public source-only release in a new public repo (`docs/RELEASE_NOTES.md` has the description), and may ask FrizzleM for permission to publish the IPA. Do not publish the IPA or make this repo public without that.

## Working with the owner
- Prefers short, concise answers in plain prose, not long bullet lists. Windows laptop, English UI.
- Do not delete his artifacts or files without asking.
- Always give real build output, never claim success from a parse. Paste failing logs.

## How I (the assistant) can reach the repo
- GitHub connector attached with push access. REST works, GraphQL is blocked, so `gh workflow run` fails. Start a build with: `gh api -X POST repos/Vyltex/sideinstaller-livecontainer-/actions/workflows/build-combined.yml/dispatches -f ref=main -f 'inputs[min_ios_sdk]=27.1'`.
- Logs: `gh api repos/Vyltex/sideinstaller-livecontainer-/actions/jobs/<job id>/logs`. Poll builds in chunks of 4 minutes or less.
- Blocked from this session: creating releases, changing repo visibility and settings.
- Commit trailers: `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.

## Customization (2026-12-22, branch `customization`)
- Settings > Appearance: looks, custom colors, wallpapers, card styles, list/compact/grid, icon shape and size, per-app icons, tab icon packs, share codes. Code in `LiveContainerSwiftUI/Views/Appearance/`; settings are one JSON blob, key `LCStyleData`.
- `docs/changes-to-existing-files.diff` does not include these edits yet.
- Not yet tested on the phone.

## Redesign (2026-12-27, branch `redesign`)
- Cards are lit from the icon in its color (`LCCardBackground`), Run buttons spring on press, Sources matches My Apps, My Apps has a real empty state.
- Tapping Run flies the icon to the middle of the screen before the relaunch (`LCLaunchCurtain`). The JIT confirmation path has no animation.
- Only parse-checked (tree-sitter). Not compiled, not tested on the phone.

## Ideas for next
- Test pairing, install and the return button more on the iPhone and fix what breaks.
- Pin litehook. Update the welcome text. Add the owner's own icon and app name (leave bundle IDs alone, they affect URL callbacks and the Live Activity).
