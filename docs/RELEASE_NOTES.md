# LiveContainer + SideInstaller

**One app. LiveContainer as the host, SideInstaller built in, no SideStore.**
Combined by **Vyltex** · [Vylty Labs on Telegram](https://t.me/VyltyLabs)

## Why

I found SideStore very buggy. SideInstaller is updated often and has a lot more features, so I built it into LiveContainer instead. These are my own reasons and experience.

## What you get

- **LiveContainer** stays the main app and keeps its features.
- **SideInstaller** opens from a button in the top bar, with a button inside it to return to LiveContainer.
- **No SideStore** app or frameworks in the build. The verify script fails if any are found.
- A one-time welcome screen, and a link to Vylty Labs in Settings.
- URL callbacks (`sideinstaller://`) and SideInstaller's Live Activity extension are wired into the host app.

## Status

Compiled and packaged on a GitHub Actions `xcode-27` runner, and the structure checks pass. Not yet tested by me on a physical iPhone, so expect rough edges. Some things cannot work inside LiveContainer, such as pairing through SideStore and SideInstaller in Multitask mode. Details are in `INTEGRATION.md`.

## Build it yourself

No Mac needed. Push this source to a **private** repository, run the **Build LiveContainer + SideInstaller IPA** workflow in its Actions tab, download the artifact, and install it with your own Apple ID. Full steps are in the README.

## Why there is no IPA here

SideInstaller's license allows sharing its source but forbids redistributing built IPAs without the author's written permission. So this release is source only.

## Credits

- **LiveContainer** by khanhduytran0, hugeBlack and contributors, AGPL-3.0: https://github.com/LiveContainer/LiveContainer
- **SideInstaller by FrizzleM**, under its own license: https://github.com/FrizzleM/SideInstaller
- dylibify and litehook, under their own licenses.

My part is the integration, the build scripts and the welcome screen. The apps themselves belong to their authors.
