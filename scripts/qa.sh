#!/usr/bin/env bash
# Runs the user journeys (maestro/*.yaml) on an iPhone simulator, with crash reports, logs, memory and
# launch-time numbers. Needs the Debug simulator builds from scripts/screens.sh.  →  qa/
set -uo pipefail
mkdir -p qa
APPS=build-sim/Build/Products/Debug-iphonesimulator
curl -Ls "https://get.maestro.mobile.dev" | bash >/dev/null 2>&1
export PATH="$PATH:$HOME/.maestro/bin"
maestro --version || { echo "maestro install failed"; exit 1; }

RUNTIME=$(xcrun simctl list runtimes -j | python3 -c "import json,sys; r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='iOS' and x['isAvailable']]; print(sorted(r,key=lambda x:[int(n) for n in x['version'].split('.')])[-1]['identifier'])")
TYPE=$(xcrun simctl list devicetypes -j | python3 -c "import json,sys,re; t=[d for d in json.load(sys.stdin)['devicetypes'] if re.search(r'^iPhone 1[0-9] Pro$', d['name'])]; print(t[-1]['identifier'])")
ID=$(xcrun simctl create qa-phone "$TYPE" "$RUNTIME")
xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID" -b >/dev/null
xcrun simctl install "$ID" $APPS/Sehhati.app; xcrun simctl install "$ID" $APPS/SehhatiDoctor.app
START=$(date +%s)

# Cold launch time: from launch until the process has settled (5 runs each, median).
launch_time() {
  local bid=$1 times=()
  for i in 1 2 3 4 5; do
    xcrun simctl terminate "$ID" "$bid" >/dev/null 2>&1; sleep 1
    local t0; t0=$(python3 -c 'import time;print(time.time())')
    xcrun simctl launch "$ID" "$bid" >/dev/null
    # first frame: wait until the app's window shows content in a screenshot that stops changing
    local prev="" n=0
    while :; do
      xcrun simctl io "$ID" screenshot /tmp/lt.png >/dev/null 2>&1
      local h; h=$(md5 -q /tmp/lt.png); n=$((n+1))
      [[ "$h" == "$prev" || $n -gt 40 ]] && break; prev=$h
    done
    times+=("$(python3 -c "import time;print(round(time.time()-$t0,2))")")
  done
  printf '%s\n' "${times[@]}" | sort -n | sed -n 3p
}
echo "launch_patient_s=$(launch_time iq.sehhati.app)" >> qa/perf.txt
echo "launch_doctor_s=$(launch_time iq.sehhati.doctor)" >> qa/perf.txt

# Memory and CPU while the journeys run (the simulator app is a normal Mac process).
( while sleep 2; do ps -axo rss=,pcpu=,comm= | grep -E "/(Sehhati|SehhatiDoctor)$" | awk -v t=$(date +%s) '{print t, $1, $2, $3}'; done ) > qa/usage.txt &
SAMPLER=$!

RC=0
for f in maestro/patient.yaml maestro/doctor.yaml; do
  name=$(basename "$f" .yaml)
  maestro --device "$ID" test "$f" --format junit --output "qa/$name.xml" --test-output-dir "qa/$name" > "qa/$name.log" 2>&1 || RC=1
  echo "$name: $(grep -c '<failure' qa/$name.xml 2>/dev/null || echo ?) failures"; tail -5 "qa/$name.log"
done
kill $SAMPLER 2>/dev/null
python3 - <<'PY' >> qa/perf.txt
import collections
m=collections.defaultdict(list); c=collections.defaultdict(list)
for l in open('qa/usage.txt'):
    p=l.split()
    if len(p)>=4: m[p[3].rsplit('/',1)[-1]].append(int(p[1])/1024); c[p[3].rsplit('/',1)[-1]].append(float(p[2]))
for k in m: print(f"{k}_memory_mb_peak={max(m[k]):.0f} {k}_memory_mb_avg={sum(m[k])/len(m[k]):.0f} {k}_cpu_avg={sum(c[k])/len(c[k]):.1f}")
PY

# Crashes and errors from the apps during the run
find ~/Library/Logs/DiagnosticReports -newermt "@$START" \( -name "Sehhati*" -o -name "SehhatiDoctor*" \) -exec cp {} qa/ \; 2>/dev/null
echo "crash_reports=$(ls qa/*.ips qa/*.crash 2>/dev/null | wc -l | tr -d ' ')" >> qa/perf.txt
xcrun simctl spawn "$ID" log show --style compact --start "$(date -r $START '+%Y-%m-%d %H:%M:%S')" \
  --predicate '(process == "Sehhati" OR process == "SehhatiDoctor") AND (messageType == error OR messageType == fault)' > qa/app-errors.log 2>/dev/null
echo "app_error_lines=$(wc -l < qa/app-errors.log | tr -d ' ')" >> qa/perf.txt
cat qa/perf.txt
xcrun simctl shutdown "$ID"; xcrun simctl delete "$ID"
exit $RC
