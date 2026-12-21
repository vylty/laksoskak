#!/usr/bin/env bash
# Builds ONE unsigned IPA: LiveContainer as the host app with SideInstaller built in,
# and no SideStore app.
#
#   scripts/build-combined-ipa.sh
#
# Runs on macOS (a Mac, or a GitHub Actions macOS runner). Steps:
#   1. check / install dependencies
#   2. build SideInstaller (its own scripts/build-ipa.sh: Rust FFI + xcodegen + xcodebuild)
#   3. build LiveContainer (xcodebuild archive, same command as LiveContainer's own CI)
#   4. integrate: SideInstaller.app -> LiveContainer.app/Frameworks/SideInstallerApp.framework
#      (executable turned into a dylib with dylibify, exactly how LiveContainer embeds its
#      built-in SideStore), its Live Activity extension -> LiveContainer.app/PlugIns
#   5. package Payload/ into the IPA
#   6. verify the IPA (scripts/verify-combined-ipa.sh) - fails the build if SideStore is in it
#
# The IPA is NOT signed. Sign it with your sideloader (SideStore, AltStore, Sideloadly, ...).
# Keep every extension: choose "Keep App Extensions (Use Main Profile)" or the equivalent, or the
# SideInstaller Live Activity is lost (SideInstaller then falls back to a notification).
#
# Config (env):
#   OUT                 output folder                              (default: ./build)
#   MIN_IOS_SDK         oldest iOS SDK SideInstaller's script accepts (default: 27.1)
#   DYLIBIFY_REF        dylibify commit to build                    (default: pinned below)
#   LITEHOOK_REF / OPENSSL_REF   commits or tags for LiveContainer's submodules when the tree is not a
#                       git checkout (the zip has no .git). Empty = the repo's default branch;
#                       the resolved commits are printed so you can pin them.
#   INSTALL_DEPS        1 = brew install / rustup missing tools    (default: 0, only check)
#   XCODEBUILD_EXTRA    extra arguments for LiveContainer's xcodebuild archive
set -euo pipefail
on_exit() { local rc=$?; [ "$rc" = 0 ] || echo "error: build-combined-ipa.sh stopped (exit $rc) at: $BASH_COMMAND" >&2; }
trap on_exit EXIT

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${OUT:-$ROOT/build}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
MIN_IOS_SDK="${MIN_IOS_SDK:-27.1}"
# HEAD of github.com/LiveContainer/dylibify when this script was written (2026-06-12).
DYLIBIFY_REF="${DYLIBIFY_REF:-5daf713df9fb07724510490c88aa8e00061be14a}"
LITEHOOK_REF="${LITEHOOK_REF:-}"
# Two constraints, both seen in CI: OpenSSL 4.x makes ASN1_STRING opaque, which LiveContainer's ZSign does not
# build against; and LiveContainer's Xcode project only accepts an OpenSSL.xcframework signed by team 67RAULRX93,
# which 3.6.x is not (signed by C88F57F4TJ). 3.3.3001 (April 2025) satisfies both.
OPENSSL_REF="${OPENSSL_REF:-3.3.3001}"
INSTALL_DEPS="${INSTALL_DEPS:-0}"
XCODEBUILD_EXTRA="${XCODEBUILD_EXTRA:-}"
FINAL_IPA="$OUT/LiveContainer+SideInstaller.ipa"

die() { echo "error: $*" >&2; exit 1; }
step() { echo; echo "==> $*"; }
plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$2" 2>/dev/null; }

# --- 1. Dependencies ----------------------------------------------------------
step "1/6 Checking dependencies"
[ "$(uname -s)" = Darwin ] || die "this script needs macOS (xcodebuild, PlistBuddy, the iOS SDK)"
command -v xcodebuild >/dev/null || die "Xcode is not installed or not selected (xcode-select)"
command -v git >/dev/null || die "git is missing"
command -v zip >/dev/null || die "zip is missing"
command -v python3 >/dev/null || die "python3 is missing"

brew_need() { # tool formula
  command -v "$1" >/dev/null && return 0
  [ "$INSTALL_DEPS" = 1 ] || die "$1 is missing (brew install $2), or re-run with INSTALL_DEPS=1"
  command -v brew >/dev/null || die "Homebrew is missing, cannot install $2"
  brew install "$2"
}
brew_need xcodegen xcodegen
brew_need ldid ldid

if ! command -v cargo >/dev/null && [ -f "$HOME/.cargo/env" ]; then
  set +u; source "$HOME/.cargo/env" || true; set -u
fi
if ! command -v cargo >/dev/null; then
  [ "$INSTALL_DEPS" = 1 ] || die "Rust is missing (https://rustup.rs), or re-run with INSTALL_DEPS=1"
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
  set +u; source "$HOME/.cargo/env"; set -u
fi
if command -v rustup >/dev/null; then
  installed_targets="$(rustup target list --installed)"
  case "$installed_targets" in *aarch64-apple-ios*) ;; *) rustup target add aarch64-apple-ios ;; esac
fi
echo "    $(xcodebuild -version | tr '\n' ' ')"
echo "    $(cargo --version), $(xcodegen --version 2>/dev/null | head -1)"

# LiveContainer's submodules. A git checkout gets them from .gitmodules; the source zip has them
# empty, so they are cloned here.
fetch_submodule() { # dir url ref
  local dir="$ROOT/$1" url="$2" ref="$3"
  if [ -n "$(ls -A "$dir" 2>/dev/null)" ]; then return 0; fi
  # Only a real submodule entry (mode 160000) can be initialised; a repo made from the source zip has none.
  local entry=""
  [ ! -d "$ROOT/.git" ] || entry="$(git -C "$ROOT" ls-files -s -- "$1")"
  if [ "${entry:0:6}" = 160000 ]; then
    git -C "$ROOT" submodule update --init --recursive -- "$1"
    return 0
  fi
  echo "    cloning $url into $1"
  rm -rf "$dir"
  git clone --quiet "$url" "$dir"
  [ -z "$ref" ] || git -C "$dir" checkout --quiet "$ref"
  echo "    $1 is at $(git -C "$dir" rev-parse HEAD)"
}
fetch_submodule litehook https://github.com/LiveContainer/litehook "$LITEHOOK_REF"
fetch_submodule OpenSSL https://github.com/krzyzanowskim/OpenSSL "$OPENSSL_REF"
[ -n "$(ls -A "$ROOT/litehook" 2>/dev/null)" ] || die "litehook submodule is empty"
[ -n "$(ls -A "$ROOT/OpenSSL" 2>/dev/null)" ] || die "OpenSSL submodule is empty"

# dylibify: built from source, so the exact tool that makes the SideInstaller executable loadable
# is reviewable. It rewrites a Mach-O executable into a dylib (see its README).
mkdir -p "$OUT/tools"
DYLIBIFY="$OUT/tools/dylibify"
if [ ! -x "$DYLIBIFY" ] || [ ! -f "$OUT/tools/dylibify.ref" ] || [ "$(cat "$OUT/tools/dylibify.ref")" != "$DYLIBIFY_REF" ]; then
  echo "    building dylibify $DYLIBIFY_REF"
  rm -rf "$OUT/tools/dylibify-src"
  git clone --quiet https://github.com/LiveContainer/dylibify "$OUT/tools/dylibify-src"
  git -C "$OUT/tools/dylibify-src" checkout --quiet "$DYLIBIFY_REF"
  clang -isysroot "$(xcrun --sdk macosx --show-sdk-path)" "$OUT/tools/dylibify-src/main.m" \
    -framework Foundation -fobjc-arc -o "$DYLIBIFY"
  echo "$DYLIBIFY_REF" > "$OUT/tools/dylibify.ref"
fi

# --- 2. SideInstaller ---------------------------------------------------------
step "2/6 Building SideInstaller (unsigned, Release)"
SI_IPA="$OUT/SideInstaller.ipa"
SI_ROOT="$ROOT/SideInstaller"
[ ! -e "$SI_ROOT/SideInstaller.xcodeproj" ] || die "$SI_ROOT/SideInstaller.xcodeproj exists; delete it (it is generated)"
mkdir -p "$OUT"
( cd "$SI_ROOT" && OUTPUT="$SI_IPA" DERIVED_DATA="$OUT/si-derived" MIN_IOS_SDK="$MIN_IOS_SDK" \
    bash scripts/build-ipa.sh )
[ -f "$SI_IPA" ] || die "SideInstaller build produced no IPA"
rm -rf "$OUT/si-unpacked" && mkdir -p "$OUT/si-unpacked"
unzip -q "$SI_IPA" -d "$OUT/si-unpacked"
SI_APP="$OUT/si-unpacked/Payload/SideInstaller.app"
[ -d "$SI_APP" ] || die "no SideInstaller.app in $SI_IPA"
SI_EXEC="$(plist CFBundleExecutable "$SI_APP/Info.plist")"
[ -f "$SI_APP/$SI_EXEC" ] || die "SideInstaller executable $SI_EXEC is missing"
SI_APPEX="$SI_APP/PlugIns/SideInstallerLiveActivity.appex"
[ -d "$SI_APPEX" ] || die "SideInstaller Live Activity extension is missing from the SideInstaller build"

# --- 3. LiveContainer ---------------------------------------------------------
step "3/6 Building LiveContainer (xcodebuild archive, Release, arm64)"
ARCHIVE="$OUT/LiveContainer"
rm -rf "$ARCHIVE.xcarchive"
set -o pipefail
# shellcheck disable=SC2086
( cd "$ROOT" && xcodebuild archive -archivePath "$ARCHIVE" -scheme LiveContainer \
    -project LiveContainer.xcodeproj -sdk iphoneos -arch arm64 -configuration Release \
    $XCODEBUILD_EXTRA )
LC_APP_BUILT="$ARCHIVE.xcarchive/Products/Applications/LiveContainer.app"
[ -d "$LC_APP_BUILT" ] || die "no LiveContainer.app in the archive"

# --- 4. Integrate -------------------------------------------------------------
step "4/6 Integrating SideInstaller into LiveContainer"
STAGE="$OUT/stage"
rm -rf "$STAGE" && mkdir -p "$STAGE/Payload"
ditto "$LC_APP_BUILT" "$STAGE/Payload/LiveContainer.app"
LC_APP="$STAGE/Payload/LiveContainer.app"
LC_ID="$(plist CFBundleIdentifier "$LC_APP/Info.plist")"
[ -n "$LC_ID" ] || die "LiveContainer has no CFBundleIdentifier"

# 4a. LiveContainer's own SideStore *support* framework (the Xcode project embeds it): not needed
#     without a SideStore, and LiveContainer's plain IPA leaves it out too.
rm -rf "$LC_APP/Frameworks/SideStore.framework"

# 4b. SideInstaller as a built-in guest. LiveContainer finds it at
#     Frameworks/SideInstallerApp.framework (LCBootstrap.m, isSideInstaller).
GUEST="$LC_APP/Frameworks/SideInstallerApp.framework"
ditto "$SI_APP" "$GUEST"
rm -rf "$GUEST/PlugIns" "$GUEST/_CodeSignature" "$GUEST/embedded.mobileprovision"
"$DYLIBIFY" "$GUEST/$SI_EXEC" "$GUEST/$SI_EXEC.dylib"
[ -s "$GUEST/$SI_EXEC.dylib" ] || die "dylibify produced no output"
rm "$GUEST/$SI_EXEC"
mv "$GUEST/$SI_EXEC.dylib" "$GUEST/$SI_EXEC"
ldid -S"" "$GUEST/$SI_EXEC"
cp "$ROOT/scripts/sideinstaller/LCAppInfo.plist" "$GUEST/LCAppInfo.plist"

# 4c. The Live Activity extension has to be in the app that owns the process: LiveContainer.
#     Its bundle ID must stay under LiveContainer's (a sideloader renames them together).
mkdir -p "$LC_APP/PlugIns"
APPEX="$LC_APP/PlugIns/SideInstallerLiveActivity.appex"
rm -rf "$APPEX"
ditto "$SI_APPEX" "$APPEX"
rm -rf "$APPEX/_CodeSignature"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $LC_ID.SideInstallerLiveActivity" "$APPEX/Info.plist"

# 4d. The host must carry what iOS reads from the process owner (see INTEGRATION.md).
[ "$(plist CFBundleURLTypes:1:CFBundleURLSchemes:0 "$LC_APP/Info.plist")" = sideinstaller ] \
  || die "LiveContainer's Info.plist does not register the sideinstaller:// scheme"
[ "$(plist NSSupportsLiveActivities "$LC_APP/Info.plist")" = true ] \
  || die "LiveContainer's Info.plist lacks NSSupportsLiveActivities"

find "$STAGE" -name _CodeSignature -type d -prune -exec rm -rf {} + 2>/dev/null || true
find "$STAGE" \( -name .DS_Store -o -name '._*' \) -delete

# --- 5. Package ---------------------------------------------------------------
step "5/6 Packaging"
rm -f "$FINAL_IPA"
( cd "$STAGE" && zip -qryX "$FINAL_IPA" Payload -x '*.DS_Store' -x '__MACOSX/*' )
echo "    $FINAL_IPA ($(du -h "$FINAL_IPA" | cut -f1 | tr -d ' '))"

# --- 6. Verify ----------------------------------------------------------------
step "6/6 Verifying the IPA"
bash "$ROOT/scripts/verify-combined-ipa.sh" "$FINAL_IPA"

echo
echo "Done: $FINAL_IPA"
echo "      sha256 $(shasum -a 256 "$FINAL_IPA" | cut -d' ' -f1)"
echo "      unsigned; built from LiveContainer + SideInstaller sources, nothing was run on a device."
