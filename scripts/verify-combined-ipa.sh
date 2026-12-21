#!/usr/bin/env bash
# Verifies a LiveContainer + SideInstaller IPA and fails if a SideStore app or SideStore frameworks
# are inside. Works on macOS and Linux (Mach-O checks run when otool/lipo exist).
#
#   scripts/verify-combined-ipa.sh path/to/LiveContainer+SideInstaller.ipa
set -euo pipefail

IPA="${1:-}"
[ -f "$IPA" ] || { echo "usage: $0 <ipa>" >&2; exit 2; }
command -v unzip >/dev/null || { echo "error: unzip is missing" >&2; exit 2; }
command -v python3 >/dev/null || { echo "error: python3 is missing" >&2; exit 2; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
unzip -q "$IPA" -d "$WORK"
unzip -Z1 "$IPA" > "$WORK/listing.txt"

fail=0
ok()   { echo "  ok    $*"; }
bad()  { echo "  FAIL  $*" >&2; fail=1; }
warn() { echo "  warn  $*"; }
check() { # description command...
  local what="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$what"; else bad "$what"; fi
}

echo "Verifying $IPA"

# --- structure ----------------------------------------------------------------
apps="$(cut -d/ -f1-2 "$WORK/listing.txt" | grep -E '^Payload/[^/]+\.app$' | sort -u)"
[ "$(printf '%s\n' "$apps" | grep -c .)" = 1 ] && ok "exactly one app in Payload: $apps" || bad "Payload must hold exactly one .app, found: $apps"
[ "$apps" = "Payload/LiveContainer.app" ] && ok "the host app is LiveContainer.app" || bad "host app is not LiveContainer.app"
APP="$WORK/Payload/LiveContainer.app"
GUEST="$APP/Frameworks/SideInstallerApp.framework"
INFO="$APP/Info.plist"

check "SideInstaller guest framework present"            test -d "$GUEST"
check "SideInstaller guest has Info.plist"               test -f "$GUEST/Info.plist"
check "SideInstaller guest has LCAppInfo.plist"          test -f "$GUEST/LCAppInfo.plist"
check "LiveContainer LiveContainerSwiftUI framework present" test -d "$APP/Frameworks/LiveContainerSwiftUI.framework"
check "LiveContainer TweakLoader present (built-in guests load it)" test -f "$APP/Frameworks/TweakLoader.dylib"

# --- no SideStore -------------------------------------------------------------
# Paths only: LiveContainer's own code legitimately mentions SideStore in strings.
if grep -iE '(^|/)(SideStore\.app|SideStoreApp\.framework|SideStore\.framework|SideStore)(/|$)' "$WORK/listing.txt" >"$WORK/ss.txt"; then
  bad "SideStore files in the IPA:"; sed 's/^/        /' "$WORK/ss.txt" >&2
else
  ok "no SideStore.app / SideStore.framework / SideStoreApp.framework / SideStore executable"
fi
# Metadata.appintents and ViewApp.intentdefinition are LiveContainer's / SideInstaller's own App Intents, so they are not flagged.
if grep -iE 'AltWidgetExtension|LiveWidgetExtension|SideStore[A-Za-z]*\.appex|SideStore[A-Za-z]*\.intentdefinition' "$WORK/listing.txt" >"$WORK/ss2.txt"; then
  bad "SideStore widget / intent files in the IPA:"; sed 's/^/        /' "$WORK/ss2.txt" >&2
else
  ok "no SideStore widget extension or intent definitions"
fi

# --- plists -------------------------------------------------------------------
python3 -I - "$APP" "$GUEST" <<'PY' || fail=1
import plistlib, sys, os, glob
app, guest = sys.argv[1], sys.argv[2]
bad = False
def ok(m): print("  ok    " + m)
def no(m):
    global bad; bad = True; print("  FAIL  " + m, file=sys.stderr)
def load(p):
    with open(p, "rb") as f: return plistlib.load(f)
try:
    info = load(os.path.join(app, "Info.plist"))
except Exception as e:
    no(f"LiveContainer Info.plist unreadable: {e}"); sys.exit(1)
host_id = info.get("CFBundleIdentifier", "")
schemes = [s for t in info.get("CFBundleURLTypes", []) for s in t.get("CFBundleURLSchemes", [])]
first = (info.get("CFBundleURLTypes") or [{}])[0].get("CFBundleURLSchemes", [None])[0]
(ok if first == "livecontainer" else no)(f"first URL scheme is livecontainer (LiveContainer reads index 0): {first!r}")
(ok if "sideinstaller" in schemes else no)("sideinstaller:// registered in the host Info.plist")
(ok if "sidestore" not in schemes else no)("sidestore:// is not registered as a URL scheme of this app")
q = info.get("LSApplicationQueriesSchemes", [])
(ok if "sideinstaller" in q and "localdevvpn" in q else no)("canOpenURL allows sideinstaller and localdevvpn")
(ok if info.get("NSSupportsLiveActivities") is True else no)("NSSupportsLiveActivities is true in the host")
bonjour = info.get("NSBonjourServices", [])
need = ["_remotepairing-pairable-host._tcp", "_stikpairprobe._tcp", "_remotepairing._tcp"]
miss = [n for n in need if n not in bonjour]
(ok if not miss else no)(f"pairing Bonjour services in the host Info.plist (missing: {miss})")
modes = info.get("UIBackgroundModes", [])
(ok if "audio" in modes and "location" in modes else no)("background modes audio + location (pairing keep-alive)")
(ok if info.get("NSLocalNetworkUsageDescription") else no)("NSLocalNetworkUsageDescription present")
(ok if "ALTAppGroups" not in info else no)("no ALTAppGroups key (that key is SideStore's)")
(ok if "INIntentsSupported" not in info else no)("no SideStore intent keys in the host Info.plist")

# guest
try:
    g = load(os.path.join(guest, "Info.plist"))
    lc = load(os.path.join(guest, "LCAppInfo.plist"))
except Exception as e:
    no(f"guest plists unreadable: {e}"); sys.exit(1)
exe = g.get("CFBundleExecutable", "")
(ok if exe and os.path.isfile(os.path.join(guest, exe)) else no)(f"guest executable {exe!r} exists")
(ok if "sideinstaller" in [s for t in g.get("CFBundleURLTypes", []) for s in t.get("CFBundleURLSchemes", [])] else no)("guest Info.plist declares sideinstaller scheme")
(ok if "sidestore" not in g.get("CFBundleIdentifier", "").lower() else no)("guest bundle id is not SideStore's")
(ok if lc.get("dontSign") is True and lc.get("MultitaskSpecified") == 1 else no)("LCAppInfo.plist: dontSign, multitask off")
(ok if lc.get("LCDataUUID") and lc.get("LCContainers") else no)("LCAppInfo.plist has a data container")

# extension
exts = glob.glob(os.path.join(app, "PlugIns", "*.appex"))
names = sorted(os.path.basename(e) for e in exts)
la = os.path.join(app, "PlugIns", "SideInstallerLiveActivity.appex")
if os.path.isdir(la):
    ei = load(os.path.join(la, "Info.plist")).get("CFBundleIdentifier", "")
    (ok if ei.startswith(host_id + ".") else no)(f"Live Activity extension id {ei!r} is under {host_id!r}")
else:
    no("PlugIns/SideInstallerLiveActivity.appex missing (SideInstaller would fall back to notifications)")
for e in exts:
    ei = load(os.path.join(e, "Info.plist")).get("CFBundleIdentifier", "")
    if not ei.startswith(host_id + "."): no(f"{os.path.basename(e)} id {ei!r} is outside {host_id!r}")
print("  info  extensions: " + ", ".join(names))
sys.exit(1 if bad else 0)
PY

# --- Mach-O (only where the tools exist) -----------------------------------------
if command -v lipo >/dev/null && command -v otool >/dev/null; then
  exe="$(python3 -I -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$GUEST/Info.plist")"
  archs="$(lipo -archs "$GUEST/$exe" 2>/dev/null || true)"
  case " $archs " in *" arm64 "*) ok "guest executable is arm64" ;; *) bad "guest executable is not arm64 (got: $archs)" ;; esac
  header="$(otool -hv "$GUEST/$exe" 2>/dev/null || true)"
  case "$header" in *DYLIB*) ok "guest executable was converted to a dylib (MH_DYLIB)" ;; *) bad "guest executable is not a dylib - dylibify did not run" ;; esac
  lcx="$(python3 -I -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$INFO")"
  archs="$(lipo -archs "$APP/$lcx" 2>/dev/null || true)"
  case " $archs " in *" arm64 "*) ok "LiveContainer executable is arm64" ;; *) bad "LiveContainer executable is not arm64 (got: $archs)" ;; esac
  loadcmds="$(otool -l "$GUEST/$exe" 2>/dev/null || true)"
  case "$loadcmds" in *LC_MAIN*) ok "guest still has LC_MAIN (LiveContainer finds main through it)" ;; *) bad "guest lost LC_MAIN" ;; esac
else
  warn "otool/lipo not found: Mach-O checks (arm64, dylib, LC_MAIN) skipped"
fi

if [ "$fail" = 0 ]; then echo "PASS"; else echo "FAILED" >&2; exit 1; fi
