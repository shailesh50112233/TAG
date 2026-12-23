#!/usr/bin/env bash
# Runs on GitHub: installs Tag on an emulator, switches Auto mode on, leaves
# the app and plays recordings into its listening engine (the emulator has no
# usable microphone; everything after the microphone is the real thing).
set -uo pipefail
apk="$1"; out="${2:-check}"; pkg=com.tag.assistant; mkdir -p "$out"
shot() { adb exec-out screencap -p > "$out/$1.png"; }
log() { adb logcat -d -s TagEngine:* TagVoice:* AndroidRuntime:E flutter:*; }

adb root >/dev/null; sleep 4; adb wait-for-device
adb install -r -g "$apk" || exit 1
adb shell setprop log.tag.TagEngine DEBUG; adb shell setprop log.tag.TagVoice DEBUG
adb shell pm grant com.google.android.youtube android.permission.POST_NOTIFICATIONS # no first-run question over it
adb logcat -c; adb logcat -G 8M
adb shell settings put global hide_error_dialogs 1 # the slow emulator's own launcher
adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null
echo "== first start"
adb shell am start -W -n $pkg/com.tag.tag.MainActivity | grep -E "Status|TotalTime"
sleep 12; shot 1-first-start

echo "== switch Auto mode on"
adb shell am force-stop $pkg
owner=$(adb shell stat -c %u /data/data/$pkg | tr -d '\r')
cat > prefs.xml <<X
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map><boolean name="flutter.handsFree" value="true" /></map>
X
adb shell mkdir -p /data/data/$pkg/shared_prefs
adb push prefs.xml /data/data/$pkg/shared_prefs/FlutterSharedPreferences.xml >/dev/null
adb shell "chown -R $owner:$owner /data/data/$pkg/shared_prefs; restorecon -R /data/data/$pkg/shared_prefs"
adb shell am start -W -n $pkg/com.tag.tag.MainActivity | grep -E "Status|TotalTime"
for i in $(seq 1 60); do log | grep -q "TagVoice: listening" && break; sleep 2; done
log | grep -q "TagVoice: listening" || { echo "FAILED: never started listening"; log | tail -80; shot failed; exit 1; }
sleep 3; shot 2-auto-mode
adb shell settings put secure enabled_accessibility_services $pkg/com.tag.tag.TagAccessibilityService
adb shell settings put secure accessibility_enabled 1; sleep 5
adb shell dumpsys accessibility | grep -iE "bound services|enabled services|crashed|binding services" | cut -c1-250
adb shell settings get secure enabled_accessibility_services
echo "== leave Tag; talk to it from another app"
adb shell am start -a android.settings.SETTINGS >/dev/null; sleep 4
fails=0; files=/data/data/$pkg/files
inFront() { # wanted package
  local now; now=$(adb shell dumpsys activity activities | grep -m1 topResumedActivity)
  case "$now" in *"$1"*) echo "ok    on screen: $1";; *) echo "WRONG on screen: $now (wanted $1)"; fails=$((fails + 1));; esac
}
say() { # clip, expected command ('' = none)
  local before after got
  before=$(log | grep -c "command:"); ffmpeg -v error -y -i "test/audio/$1.wav" -af "adelay=300,apad=pad_dur=1" -ar 16000 -ac 1 -f s16le clip.pcm
  adb push clip.pcm /data/local/tmp/clip.pcm >/dev/null
  adb shell "cp /data/local/tmp/clip.pcm $files/t && chown $owner:$owner $files/t && restorecon $files/t && mv $files/t $files/test-mic.pcm"
  sleep $(( $(stat -c %s clip.pcm) / 32000 + 4 ))
  got=$(log | grep "command:" | tail -n +$((before + 1)) | sed 's/.*command: //' | tr -d '\r' | paste -sd'|')
  if [ "$got" = "$2" ]; then echo "ok    $1 -> ${got:-nothing}"; else echo "WRONG $1 -> '${got}' (wanted '$2')"; fails=$((fails + 1)); fi
}
say hey-swipe-up-next-reel "swipe up"; shot 3-after-swipe
say awaz-badhao "volume up"; shot 4-volume
say hey-go-home "go home"; sleep 1; shot 5-home; inFront launcher
say ordinary-talk ""
say open-instagram "open instagram"
say hey-youtube-laga-do "open youtube"; sleep 3; shot 6-youtube
inFront com.google.android.youtube
adb shell input keyevent HOME
say search-arijit-singh "play arijit singh on youtube"; sleep 4; shot 7-song; inFront com.google.android.youtube
echo "== while a video plays (checks the last two seconds over and over)"
sleep 12 # the song command may still be looking for a video to tap
adb shell input keyevent HOME; adb shell am start -a android.settings.SETTINGS >/dev/null
adb shell "touch $files/test-media; chown $owner:$owner $files/test-media; restorecon $files/test-media"; sleep 2
say hey-swipe-up-next-reel "swipe up"
say hey-youtube-laga-do "open youtube"; sleep 2; inFront com.google.android.youtube
say open-instagram ""
say ordinary-talk ""
adb shell rm "$files/test-media"
echo "== microphone: opened $(log | grep -c 'microphone open') time(s) in the whole session"
adb shell dumpsys meminfo $pkg | grep -m1 "TOTAL PSS"
adb shell "top -b -n 2 -d 3 -o PID,%CPU,RES,ARGS" | grep com.tag | tail -1
echo "== crashes:"; adb logcat -d | grep -A25 "FATAL EXCEPTION\|Fatal signal" | grep -A25 -i "tag" | head -60
log > "$out/log.txt"
if adb logcat -d | grep -A3 "FATAL EXCEPTION" | grep -q "$pkg"; then echo "FAILED: crashed"; exit 1; fi
echo "$fails wrong"; log | tail -150
echo "== screenshots"
for f in "$out"/*.png; do echo "IMG $(basename "$f") $(convert "$f" -resize 270x -quality 45 jpg:- | base64 -w0)"; done
[ "$fails" -le 2 ]
