#!/usr/bin/env bash
# Takes screenshots of both apps on several screen sizes (CI, macOS). Debug builds only (screenshot mode).
#   bash scripts/screens.sh   →  shots/<device>/<app>-<screen>.png
set -uo pipefail
PATIENT="guest home doctor appointments account guest_account login settings"
CLINIC="welcome today reception appointments patients file ledger more reports hours display booking settings"

xcodebuild -version
for scheme in Sehhati SehhatiDoctor; do
  xcodebuild -project Sehhati.xcodeproj -scheme $scheme -configuration Debug -sdk iphonesimulator \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath build-sim CODE_SIGNING_ALLOWED=NO build \
    2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
done
APPS=build-sim/Build/Products/Debug-iphonesimulator
test -d $APPS/Sehhati.app && test -d $APPS/SehhatiDoctor.app || exit 1

# Every installed iOS version, newest first: a small old iPhone (SE) may only run on an older one.
RUNTIMES=$(xcrun simctl list runtimes -j | python3 -c "import json,sys; r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='iOS' and x['isAvailable']]; print(' '.join(x['identifier'] for x in sorted(r,key=lambda x:[int(n) for n in x['version'].split('.')], reverse=True)))")
echo "runtimes $RUNTIMES"
devtype() { xcrun simctl list devicetypes -j | python3 -c "
import json,sys,re
pat=sys.argv[1]; t=[d for d in json.load(sys.stdin)['devicetypes'] if re.search(pat, d['name'])]
print(t[-1]['identifier'] if t else '')" "$1"; }

shoot() { # name devicetype-pattern content-size
  local name=$1 type; type=$(devtype "$2")
  [[ -z $type ]] && { echo "no device for $2"; return; }
  local id="" rt
  for rt in $RUNTIMES; do id=$(xcrun simctl create "$name" "$type" "$rt" 2>/dev/null) && break; done
  [[ -z $id ]] && { echo "no runtime for $2"; return; }
  echo "$name on $rt"
  xcrun simctl boot "$id"; xcrun simctl bootstatus "$id" -b >/dev/null
  xcrun simctl status_bar "$id" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
  xcrun simctl ui "$id" content_size "$3" || true
  xcrun simctl install "$id" $APPS/Sehhati.app; xcrun simctl install "$id" $APPS/SehhatiDoctor.app
  mkdir -p "shots/$name"
  for s in $PATIENT; do
    SIMCTL_CHILD_SEHHATI_SHOT=$s xcrun simctl launch --terminate-running-process "$id" iq.sehhati.app >/dev/null; sleep 6
    xcrun simctl io "$id" screenshot "shots/$name/patient-$s.png" >/dev/null 2>&1
  done
  for s in $CLINIC; do
    SIMCTL_CHILD_SEHHATI_SHOT=$s xcrun simctl launch --terminate-running-process "$id" iq.sehhati.doctor >/dev/null; sleep 6
    xcrun simctl io "$id" screenshot "shots/$name/doctor-$s.png" >/dev/null 2>&1
  done
  xcrun simctl shutdown "$id"; xcrun simctl delete "$id"
  echo "$name: $(ls shots/$name | wc -l) screenshots"
}

shoot "1-iPhone-SE"           "^iPhone SE"        large
shoot "2-iPhone-SE-bigtext"   "^iPhone SE"        accessibility-large
shoot "3-iPhone-Pro-Max"      "^iPhone 1[0-9] Pro Max$" large
shoot "4-iPad"                "^iPad Pro 13"      large
shoot "5-iPhone-small-bigtext" "^iPhone 1[0-9]e$"  accessibility-large
