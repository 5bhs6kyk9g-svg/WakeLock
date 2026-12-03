#!/usr/bin/env bash
# WakeLock release-candidate / v1.2 integration check (run on the Mac, from the repo root).
#   ./scripts/rc_check.sh            -> unit tests + simulator build
#   ./scripts/rc_check.sh device     -> also builds and installs on the first connected iPhone
set -uo pipefail
cd "$(dirname "$0")/.."
LOG=build/rc_check.log; mkdir -p build; : > "$LOG"
pass() { printf "  \033[32m✔\033[0m %s\n" "$1"; }
fail() { printf "  \033[31m✘\033[0m %s (see %s)\n" "$1" "$LOG"; FAILED=1; }
FAILED=0

echo "WakeLock RC check — branch $(git rev-parse --abbrev-ref HEAD) @ $(git rev-parse --short HEAD)"
xcodebuild -version | head -1

echo "1. Unit tests (swift test)"
if swift test >>"$LOG" 2>&1; then pass "$(grep -Eo 'Executed [0-9]+ tests?, with [0-9]+ failures?' "$LOG" | tail -1)"; else fail "swift test"; fi

echo "2. Simulator build"
if xcodebuild -project WakeLock.xcodeproj -scheme WakeLock -destination 'generic/platform=iOS Simulator' \
     -derivedDataPath build/dd build >>"$LOG" 2>&1; then pass "builds"; else fail "simulator build"
  grep -E "error:" "$LOG" | sort -u | head -20; fi
echo "   warnings: $(grep -c 'warning:' "$LOG" || true)"
echo "   targets: $(xcodebuild -list -project WakeLock.xcodeproj 2>/dev/null | awk '/Targets:/{f=1;next} /^$/{f=0} f{printf "%s ", $1}')"

echo "2b. Desk Lock Mac companion (macOS build)"
if [[ -d DeskMac/WakeLockDesk.xcodeproj ]]; then
  if xcodebuild -project DeskMac/WakeLockDesk.xcodeproj -scheme WakeLockDesk -destination 'generic/platform=macOS' \
       -derivedDataPath build/dd-mac CODE_SIGNING_ALLOWED=NO build >>"$LOG" 2>&1; then pass "DeskMac builds"; else fail "DeskMac build"
    grep -E "error:" "$LOG" | sort -u | head -20; fi
fi

if [[ "${1:-}" == "device" ]]; then
  echo "3. Device build + install"
  UDID=$(xcrun devicectl list devices 2>/dev/null | awk '/iPhone/ && /available|connected/ {for(i=1;i<=NF;i++) if ($i ~ /^[0-9A-F-]{25,}$/) {print $i; exit}}')
  if [[ -z "$UDID" ]]; then fail "no connected iPhone found (unlock it, trust this Mac)"; else
    if xcodebuild -project WakeLock.xcodeproj -scheme WakeLock -destination "id=$UDID" -allowProvisioningUpdates \
         -derivedDataPath build/dd build >>"$LOG" 2>&1 \
       && xcrun devicectl device install app --device "$UDID" build/dd/Build/Products/Debug-iphoneos/WakeLock.app >>"$LOG" 2>&1; then
      pass "installed on $UDID"; else fail "device build/install"; fi
  fi
fi
[[ $FAILED == 0 ]] && echo "All checks passed." || { echo "Some checks failed. Paste the errors above to Claude."; exit 1; }
