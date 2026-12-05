#!/usr/bin/env bash
# Runs inside the Android emulator job: installs both trial APKs, runs the user journeys (Maestro), checks
# crashes, memory and cold start, then screenshots the main screens on a small phone, a big-text phone and a
# tablet by changing the emulator's screen size and font size.  →  aqa/
set -uo pipefail
mkdir -p aqa
adb wait-for-device; adb shell input keyevent 82 || true
adb install -r apks/sehhati-patient.apk && adb install -r apks/sehhati-doctor.apk || exit 1
curl -Ls "https://get.maestro.mobile.dev" | bash >/dev/null 2>&1
export PATH="$PATH:$HOME/.maestro/bin"
adb logcat -c

# cold start (Android reports it itself), 5 runs, median
for pkg in com.sehhati.app com.sehhati.doctor; do
  for i in 1 2 3 4 5; do
    adb shell am force-stop $pkg; sleep 1
    adb shell am start -W -n $pkg/.MainActivity | grep TotalTime | awk '{print $2}'
  done | sort -n | sed -n 3p | xargs -I{} echo "${pkg}_cold_start_ms={}" >> aqa/perf.txt
done

RC=0
for f in maestro/android/patient.yaml maestro/android/doctor.yaml; do
  n=$(basename "$f" .yaml)
  maestro test "$f" --format junit --output "aqa/$n.xml" --test-output-dir "aqa/$n" > "aqa/$n.log" 2>&1 || RC=1
  echo "$n: $(grep -c '<failure' aqa/$n.xml 2>/dev/null || echo ?) failures"; tail -5 "aqa/$n.log"
done
mv a-*.png aqa/ 2>/dev/null || true

for pkg in com.sehhati.app com.sehhati.doctor; do
  adb shell am start -n $pkg/.MainActivity >/dev/null; sleep 6
  adb shell dumpsys meminfo $pkg | awk '/TOTAL PSS:/ {print "'$pkg'_memory_mb=" int($3/1024)}' >> aqa/perf.txt
done
adb logcat -b crash -d > aqa/crash.log
adb logcat -d -s ReactNativeJS:E AndroidRuntime:E > aqa/js-errors.log
echo "crash_lines=$(grep -c . aqa/crash.log)" >> aqa/perf.txt
echo "anr=$(adb shell ls /data/anr 2>/dev/null | grep -c . )" >> aqa/perf.txt

# screens on other sizes: small phone, big text, tablet portrait and landscape
shot() { # name size density fontscale
  adb shell wm size $2; adb shell wm density $3; adb shell settings put system font_scale $4
  for pkg in com.sehhati.app com.sehhati.doctor; do
    adb shell am force-stop $pkg; adb shell am start -n $pkg/.MainActivity >/dev/null; sleep 9
    adb exec-out screencap -p > "aqa/size-$1-$pkg.png"
  done
}
shot small-360dp 720x1280 320 1.0
shot big-text 1080x2400 420 2.0
shot tablet 1600x2560 320 1.0
shot tablet-landscape 2560x1600 320 1.0
adb shell wm size reset; adb shell wm density reset; adb shell settings put system font_scale 1.0
cat aqa/perf.txt
exit $RC
