#!/bin/bash
# Renew the 7-day free signature and reinstall LocSim over Wi-Fi. Run by launchd every two hours;
# does nothing until the installed profile is REFRESH_AFTER_DAYS old. --force: renew now.
# Needs LOCSIM_DEVICE (UDID). Reinstalling over the app keeps its data.
set -euo pipefail
export PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DEVICE="${LOCSIM_DEVICE:?set LOCSIM_DEVICE to the UDID of the iPhone}"
BUNDLE_ID="${LOCSIM_BUNDLE_ID:-com.rockykln.locsim.freesign}"
AFTER_DAYS="${REFRESH_AFTER_DAYS:-4}"
STATE="$HOME/Library/Application Support/locsim-refresh"
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
APP="build/Build/Products/Release-iphoneos/LocSim.app"
mkdir -p "$STATE"
log() { echo "$(date '+%F %T') $*"; }
notify() { osascript -e "display notification \"$1\" with title \"LocSim 续签\"" >/dev/null 2>&1 || true; }
field() { security cms -D -i "$1" 2>/dev/null | plutil -extract "$2" raw - 2>/dev/null; }
epoch() { date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$1" +%s; }

now=$(date +%s)
expires=0
[[ ! -f "$STATE/expires" ]] || expires=$(cat "$STATE/expires")
if [[ "${1:-}" != --force ]] && (( now < expires - (7 - AFTER_DAYS) * 86400 )); then exit 0; fi

# launchd never runs a job twice at once; this covers a manual run at the same time.
exec 9>"$STATE/lock"
/usr/bin/lockf -s -t 0 9 || { log "another run is active"; exit 0; }

warn_if_late() { if (( expires > 0 && now > expires - 86400 )); then notify "签名即将或已经过期：$1"; fi; }

if ! xcrun devicectl device info apps --device "$DEVICE" --timeout 30 >/dev/null 2>&1; then
  log "iPhone not reachable (other Wi-Fi, or off); trying again later"
  warn_if_late "请让 iPhone 与 Mac 连同一 Wi-Fi"
  exit 0
fi

# Xcode keeps using a cached profile until it expires, so set this app's own one aside.
ASIDE="$(mktemp -d "$STATE/aside.XXXXXX")"
done_ok=0
finish() {
  if (( ! done_ok )); then
    for f in "$ASIDE"/*.mobileprovision; do [[ ! -f "$f" ]] || mv -n "$f" "$PROFILES/"; done
    log "FAILED"
    notify "续签失败，见 ~/Library/Logs/locsim-refresh.log"
  fi
  rm -rf "$ASIDE"
}
trap finish EXIT
for f in "$PROFILES"/*.mobileprovision; do
  [[ -f "$f" ]] || continue
  id="$(field "$f" 'Entitlements.application-identifier' || true)"
  [[ "${id#*.}" != "$BUNDLE_ID" ]] || mv "$f" "$ASIDE/"
done

log "building"
tools/build-wgloopback.sh
xcodegen generate --quiet
if ! xcodebuild -project LocSim.xcodeproj -scheme LocSim -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build -allowProvisioningUpdates \
  build >"$STATE/build.log" 2>&1; then
  grep -E 'error:' "$STATE/build.log" | sort -u | cut -c1-400 | head -10 || true
  exit 1
fi
codesign --verify --strict "$APP"
new=$(epoch "$(field "$APP/embedded.mobileprovision" ExpirationDate)")
if (( new < now + 6 * 86400 )); then log "profile was not renewed"; exit 1; fi

log "installing"
xcrun devicectl device install app --device "$DEVICE" --timeout 300 "$APP"
echo "$new" >"$STATE/expires"
done_ok=1
log "OK, valid until $(date -r "$new" '+%F %T')"
