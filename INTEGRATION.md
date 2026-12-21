# LiveContainer + SideInstaller (no SideStore)

One IPA: **LiveContainer 3.8.0 is the host app, SideInstaller 2.5.0 is built in**, reachable with one
button, and **no SideStore app** is included.

> **Status: compiled and packaged on a GitHub Actions `xcode-27` runner (Xcode 27.1); NOT tested on a
> device.** Run 50702559819 built SideInstaller and LiveContainer, assembled the IPA (about 17 MB)
> and `scripts/verify-combined-ipa.sh` passed, including the no-SideStore checks. That is a build and
> static-structure result only. Whether the dylibified SideInstaller actually launches inside
> LiveContainer, and whether pairing and installs work, is unverified until someone installs it on an
> iPhone. Items marked "expected" below still come from reading the source.
>
> Build pins that were needed: `xcode-27` runner (SideInstaller uses iOS 27 APIs), and
> `OPENSSL_REF=3.3.3001` (LiveContainer's ZSign does not compile against OpenSSL 4.x, and later 3.x tags are
> signed by a different team than the one LiveContainer's project expects). litehook is not pinned.

Attribution: LiveContainer (AGPL-3.0, see `LICENSE`). **SideInstaller by FrizzleM**,
https://github.com/FrizzleM/SideInstaller, included unmodified except for the marked changes in
`SideInstaller/` (license: `SideInstaller/LICENSE.md`). The dylibify tool is
https://github.com/LiveContainer/dylibify. Changed lines carry a `LC-COMBINED` comment.

## 1. How the existing SideStore + LiveContainer integration works

You did not need to find it: it is inside the LiveContainer 3.8.0 zip. It is not a merged Xcode
project. LiveContainer's own CI builds plain LiveContainer, then `.github/build_github.sh` downloads
SideStore.ipa and post-processes the archive:

- `SideStore.app` becomes `LiveContainer.app/Frameworks/SideStoreApp.framework`; its executable is
  turned from an executable into a dylib with **dylibify** and given an empty ad-hoc signature (`ldid`).
- An `LCAppInfo.plist` is dropped into that framework so LiveContainer treats it as a guest app
  (`dontSign`, multitask off, own data container).
- SideStore's widget extension moves into `LiveContainer.app/PlugIns` and is renamed under
  LiveContainer's bundle id. SideStore's URL schemes, app group and intent keys are patched into
  LiveContainer's `Info.plist` with PlistBuddy.
- At runtime `LiveContainer/LCBootstrap.m` sees `selected == "builtinSideStore"`, sets `isSideStore`,
  points the process at `Frameworks/SideStoreApp.framework`, gives it `Documents/SideStore` as its home,
  loads `TweakLoader.dylib` and calls its `main`. The "switch" is a relaunch of the LiveContainer
  process (`+[LCSharedUtils launchToGuestApp]`), driven by a toolbar button
  (`LCAppListView.swift` -> `LCUtils.openSideStore`).
- The Xcode project is not modified by the SideStore step; the pbxproj is untouched.

Reusable for SideInstaller: all of it except SideStore-specific parts (app group, XPC refresh server,
intents). SideInstaller needs none of those. SideInstaller was already written to run inside LiveContainer
(`Engine.runsInLiveContainer`, `LiveContainerCertificate.swift`), so it needed small, targeted changes only.

## 2. Design

SideInstaller is built by its own pipeline (Rust FFI + xcodegen + xcodebuild, `SideInstaller/scripts/build-ipa.sh`),
then folded into the LiveContainer archive by the same method LiveContainer uses for SideStore, but
under SideInstaller's own names so the SideStore paths stay absent:

| Piece | Where it ends up |
|---|---|
| SideInstaller app | `LiveContainer.app/Frameworks/SideInstallerApp.framework` (executable dylibified) |
| Guest descriptor | `.../SideInstallerApp.framework/LCAppInfo.plist` (`scripts/sideinstaller/LCAppInfo.plist`) |
| Live Activity extension | `LiveContainer.app/PlugIns/SideInstallerLiveActivity.appex`, id `<LiveContainer id>.SideInstallerLiveActivity` |
| Data | `Documents/SideInstaller` inside LiveContainer's container |
| The one button | LiveContainer: toolbar button -> SideInstaller. SideInstaller: toolbar button (top right, next to the gear) -> LiveContainer |

Duplicate dependencies: none are duplicated. SideInstaller's Rust library is static and linked into its
executable (not embedded as a framework); LiveContainer's OpenSSL is not shared with it. Nothing from
SideStore is needed, so `SideStore.framework` (LiveContainer's SideStore support framework, which the
Xcode project embeds) is removed from the package, as LiveContainer's own plain IPA does, and
`SideStoreApp.framework` is never added. With no `SideStoreApp.framework`, LiveContainer's existing
`sideStoreExist` check is false and its SideStore button and handlers stay inactive.

### Source changes (diff: `docs/changes-to-existing-files.diff`)

LiveContainer:
- `LiveContainer/LCBootstrap.m`: `isSideInstaller` / `sideInstallerExist`, a shared `isBuiltInApp()` that
  replaces the SideStore-only checks (JIT requirement, hooks, TweakLoader, bundle path, relaunch selection),
  and `Documents/SideInstaller` as home. If the framework is missing (a sideloader stripped it) the selection
  is cleared and LiveContainer starts normally.
- `TweakLoader/UIKit+GuestHooks.m` (+ `Notification.m`, `DocumentPicker.m`, both `utils.h`): built-in apps
  share SideStore's hooks. `sideinstaller://` links reach SideInstaller untouched while it runs;
  `sidestore://` is only claimed when a built-in SideStore exists (before, it would offer to open an app that
  is not there); `builtinSideInstaller` is understood by `livecontainer-launch` links.
- `LiveContainerSwiftUI`: `BuiltInSideInstallerAppInfo.swift` (new), `LCUtils.openSideInstaller`, the toolbar
  button (shown only when the framework exists), `sideinstaller://` handling in `handleURL`, and
  `LCUtils.m` also removes the framework when LiveContainer exports a copy of itself.
- `Resources/Info.plist`: URL scheme `sideinstaller` (second entry, because LiveContainer reads index 0 as its own
  scheme), `LSApplicationQueriesSchemes` + `sideinstaller`, `localdevvpn`, and `NSSupportsLiveActivities`.
  LiveContainer's plist already had the pairing Bonjour services, local network text and the audio/location
  background modes SideInstaller needs.

SideInstaller:
- `LiveContainerHost.swift` (new): finds LiveContainer's own bundle and implements "return to LiveContainer"
  (the same relaunch LiveContainer does for `livecontainer-launch?bundle-name=ui`, without a confirmation dialog).
- `PairingLiveActivity.swift`, `InstallActivity.swift`: inside LiveContainer the Live Activity extension and
  the background-task identifiers are looked up in LiveContainer's bundle, because that is what iOS checks. A
  missing extension is handled the way SideInstaller already handles it: pairing uses a notification, install
  progress uses no Live Activity. No feature code was removed.
- `ContentView.swift`: the return button, added to the toolbar every SideInstaller screen already shares.

### URL callbacks

iOS opens a URL scheme only in the app that registers it, so LiveContainer now registers `sideinstaller`.
- LocalDevVPN return, `sideinstaller://pairingFile`, `certificate`, `install`: iOS opens LiveContainer. If it
  is showing its own UI, `handleURL` relaunches into SideInstaller and replays the URL to it. If SideInstaller is
  already running, the hook passes it through to SideInstaller's `onOpenURL`.
- `livecontainer://` links keep working from inside SideInstaller.

### Signing, entitlements, provisioning

The IPA is unsigned, as LiveContainer's and SideInstaller's own builds are. Sign it with your sideloader and keep
all app extensions ("Keep App Extensions (Use Main Profile)" or the equivalent). SideInstaller needs no entitlements
of its own (its project has no entitlements file); it runs on LiveContainer's. The guest is not re-signed by
LiveContainer (`dontSign`); it is covered by the sideloader's signature on LiveContainer.app.

## 3. Build

```
scripts/build-combined-ipa.sh          # macOS; INSTALL_DEPS=1 installs xcodegen, ldid, rustup
```
or run the "Build LiveContainer + SideInstaller IPA" workflow (`.github/workflows/build-combined.yml`). It checks
tools, clones LiveContainer's two submodules if needed, builds dylibify from a pinned commit, builds SideInstaller,
archives LiveContainer (same `xcodebuild archive` line as upstream CI), integrates, zips and runs
`scripts/verify-combined-ipa.sh`, which fails the build if any SideStore app, framework, widget or intent file is in
the IPA, or if the guest, extension, URL scheme or plist keys are missing.

SideInstaller's own script requires the iOS 27.1 SDK (`MIN_IOS_SDK`). LiveContainer's CI uses Xcode 26.2; building
both with one newer Xcode is untested.

The upstream CI files that download SideStore (`build_github.sh`, `build.yml`, `update_source.yml`, `sidelc/`,
`apps_ss_lc.json`, `update_json.py`) were moved to `docs/upstream-reference/` so nothing here can pull SideStore in.

## 4. What was and was not verified

Run here: `bash -n` and `shellcheck` on both scripts (clean); the verifier against a synthetic IPA built from the real
modified plists (passes) and the same IPA with `SideStoreApp.framework`/`SideStore.framework` added (fails, as it should);
`plistlib` parse of the edited `Info.plist` and the guest `LCAppInfo.plist`; tree-sitter syntax parse of every changed
Swift and Objective-C file. The Swift files and `LCUtils.m` parse with zero errors. `LCBootstrap.m` and
`UIKit+GuestHooks.m` show 7 and 3 parser errors, identical in count to the untouched originals (the parser
does not understand `NS_ENUM`/`#if` inside expressions), so my edits added none. A parse is not a compile.

**Not done: any compile, any link, any real IPA, any run on an iPhone.** The synthetic IPA is a script test only.

## 5. What should work, and what cannot (expected, unconfirmed)

Should work: LiveContainer as before; one tap to SideInstaller and one tap back; SideInstaller's install, pairing,
certificate, My apps, Tools and JIT pages that do not depend on SideStore; sideinstaller:// callbacks; LocalDevVPN round
trip; Live Activity for pairing code and install progress when the extension is kept; importing a certificate through
LiveContainer's Settings (SideInstaller reads LiveContainer's own copy).

Cannot work in this build (SideStore is absent by design): "Get it from SideStore" pairing, "Use SideStore's
certificate" from a built-in SideStore, SideStore refresh intents. SideInstaller's own pairing and PC-made pairing
file import remain.
Cannot work inside LiveContainer in general: SideInstaller in LiveContainer's Multitask mode (the build launches it
single-window); the continued-processing background task unless LiveContainer's Info.plist lists
`<its bundle id>.install.*` (it cannot, the sideloader renames the id), so installs fall back to a Live Activity;
anything that needs SideInstaller's own bundle id, entitlements or app group instead of LiveContainer's; apps
that SideInstaller installs next to LiveContainer are separate apps, as usual.

## 6. Risks to check first on a real build

1. dylibify on SideInstaller's Swift + Rust executable (chained fixups, `-lc++`, aws-lc). It is the single most likely
   point of failure; the verifier checks `MH_DYLIB`, arm64 and `LC_MAIN`, not that it launches.
2. LiveContainer 3.8.0 with a new Xcode, and the two submodule commits (the zip has no git history; pin
   `LITEHOOK_REF` / `OPENSSL_REF` from the SHAs the script prints).
3. Whether the Swift runtime accepts SideInstaller's `Activity` types across LiveContainer's process.
4. Sideloader behavior with the extra extension and URL scheme.

## 7. License

LiveContainer is AGPL-3.0. SideInstaller's license allows personal use and source distribution with credit and marked
changes, but forbids commercial use and redistributing, repackaging or re-signing builds, and it is not
compatible with the AGPL for a combined binary. Treat the IPA as a personal build; do not upload it or publish it
on a source. Share the source project only.
