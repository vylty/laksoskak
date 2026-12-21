# LiveContainer + SideInstaller v1.0.0

> [!WARNING]
> **Source release only. There is no IPA here.** SideInstaller's license forbids redistributing built IPAs without its author's written permission. Build your own from this source (see below) for personal use, and do not share the built IPA.

**One app: LiveContainer as the host, SideInstaller built in, and no SideStore.** Combined by **Vyltex** · [Vylty Labs on Telegram](https://t.me/VyltyLabs)

I built this because I found SideStore very buggy. SideInstaller is updated often and has a lot more features, so I put it inside LiveContainer instead. Those are my own reasons and experience.

## New Features

### SideInstaller inside LiveContainer
- SideInstaller is built in as a guest app (`SideInstallerApp.framework`), using the same mechanism LiveContainer uses for its built-in SideStore.
- A **SideInstaller button in LiveContainer's top bar** opens it, and a **button inside SideInstaller** brings you back to LiveContainer.
- The `sideinstaller://` URL scheme is registered in LiveContainer, so callbacks reach SideInstaller.
- SideInstaller's **Live Activity extension** is placed in LiveContainer's `PlugIns`, and the Info.plist keys for pairing (Bonjour services, local network, background audio and location) are present.
- If the SideInstaller framework is missing, LiveContainer clears the selection and falls back to its own UI instead of failing to launch.

### Welcome screen and Vylty Labs
- A **one-time welcome screen** explains what this build is. It shows once and never again.
- **Settings** has a Vylty Labs Telegram link and a link to SideInstaller by FrizzleM, next to LiveContainer's existing credits.

### Build and verification
- Reproducible build on a GitHub Actions macOS runner (`xcode-27`) or a Mac: `scripts/build-combined-ipa.sh`. No Mac needed.
- `scripts/verify-combined-ipa.sh` checks the finished IPA and **fails if any SideStore app, `SideStore.framework` or `SideStoreApp.framework` is present**.
- The workflow does not upload the IPA from a public repository.

## Improvements
- OpenSSL is pinned to `3.3.3001`, because LiveContainer's ZSign does not compile against OpenSSL 4.x and later 3.x tags are signed by a different team than LiveContainer's project expects.
- Changes to upstream files are marked `LC-COMBINED` and listed in `docs/changes-to-existing-files.diff`.

## Status and known limitations
- Compiled and packaged on GitHub Actions, and the structure checks pass. It runs on a real iPhone, but I have not tested every feature, so expect rough edges.
- **Not possible in this build:** "Get it from SideStore" pairing and the SideStore certificate shortcut (SideStore is absent by design), SideInstaller in LiveContainer's Multitask mode (it launches single-window), and SideInstaller's continued-processing background task (installs use a Live Activity instead).
- To run other apps inside LiveContainer in JIT-less mode you need a signing certificate. SideInstaller can export one from its Certificates page, and LiveContainer can import the `.p12` in Settings.
- Details are in `INTEGRATION.md`.

## Build it yourself
1. Create a new **private** repository and push this source to it (do not fork it into a public fork).
2. Open its **Actions** tab, pick **Build LiveContainer + SideInstaller IPA** and press **Run workflow**. It takes roughly 10 minutes.
3. Download the `LiveContainer+SideInstaller.ipa` artifact, unzip it once, and install it with your own Apple ID (Sideloadly works from Windows). Keep the app extensions when signing.

## Credits
- **LiveContainer** by khanhduytran0, hugeBlack and contributors, AGPL-3.0: https://github.com/LiveContainer/LiveContainer
- **SideInstaller by FrizzleM**, under its own license: https://github.com/FrizzleM/SideInstaller
- **dylibify** and **litehook**, under their own licenses.

My part is the integration, the build scripts and the welcome screen. The apps themselves belong to their authors.

## Licenses
LiveContainer is AGPL-3.0 (`LICENSE`). SideInstaller keeps its own license (`SideInstaller/LICENSE.md`), which allows sharing source but not redistributing built IPAs.

## Assets
Source code (zip) and Source code (tar.gz), added by GitHub. No IPA.
