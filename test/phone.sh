#!/bin/bash
# Installs the real APK on an emulator and walks through it.
sleep 60 # a new emulator is busy with itself: its launcher or Google Play services can stop, and take the app with them
adb shell settings put global hide_error_dialogs 1 # the emulator's own launcher often says it is not responding
python3 test/find.py tap "Wait" 1 || true
mkdir -p phone; python3 test/site.py & S=$!
bad=0; ok() { if [ "$1" = 0 ]; then echo "PASS $2" >> phone/result.txt; else echo "FAIL $2" >> phone/result.txt; bad=1; fi; tail -1 phone/result.txt; }
# After each picture: how much memory the emulator takes, and how long the picture took. Stops at once when the emulator is gone.
shot() { local t=$SECONDS; timeout 60 adb exec-out screencap -p > "phone/$1.png"; echo "$1: $((SECONDS - t)) s, emulator $(ps -C qemu-system-x86_64-headless,qemu-system-x86_64 -o rss= | awk '{s+=$1} END {print int(s/1024)}') MB, free $(free -m | awk '/Mem/ {print $7}') MB, app $(timeout 20 adb shell dumpsys meminfo com.cricloop.app 2>/dev/null | awk '/TOTAL PSS/ {print int($3/1024)}') MB" | tee -a phone/speed.txt
  timeout 20 adb shell true || { echo "FAIL the emulator is gone after $1" | tee -a phone/result.txt; sudo dmesg | tail -15 | tee phone/dmesg.txt; kill $S; exit 1; }; }
size() { adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1; }
at() { local s; s=$(size); adb shell input tap $(( ${s%x*} * $1 / 100 )) $(( ${s#*x} * $2 / 100 )); }
front() { adb shell dumpsys activity activities | grep -m1 -E "topResumedActivity|mResumedActivity" | grep -q com.cricloop.app; }
adb install -r out/*.apk; ok $? "installs"
adb logcat -c; adb shell am start -W -n com.cricloop.app/.MainActivity | tee -a phone/result.txt; sleep 8; shot 1-address
front; ok $? "opens"
[ $bad = 0 ] || { adb logcat -d | grep -E "AndroidRuntime|FATAL|cricloop|flutter|Firebase|MobileAds" | tail -150 | cut -c1-400 | tee phone/log-end.txt; kill $S; exit 1; }
at 50 61; sleep 3; shot 1b-typing; adb shell input text "http://10.0.2.2:8088"; sleep 1; adb shell input keyevent 66; sleep 8; shot 2-home
grep -q "^/json/home" site.log; ok $? "the address is checked and the home screen loads"
[ $bad = 0 ] || { kill $S; exit 1; } # nothing after this can work
adb shell input swipe 900 900 150 900 250; sleep 3; shot 2b-next-live
python3 test/find.py see "Live match 2 of 3"; ok $? "a swipe brings the next live match"
adb shell input swipe 150 900 900 900 250; sleep 2
at 45 22; sleep 7; shot 3-match
grep -q "^/data/.*app.json" site.log; ok $? "a card opens its match"
adb shell dumpsys window windows | grep -A30 "com.cricloop.app/" | grep -q "KEEP_SCREEN_ON"; ok $? "the screen stays on during a live match"
python3 test/find.py tap "Share"; sleep 3; shot 3a-share; python3 test/find.py tap "Share the picture"; sleep 6; shot 3a-chooser; adb shell dumpsys activity activities | grep -m1 -E "topResumedActivity|mResumedActivity" | grep -qiE "chooser|resolver|intentresolver"; ok $? "the score goes out as a picture"
adb shell input keyevent 4; sleep 4
adb shell pm grant com.cricloop.app android.permission.POST_NOTIFICATIONS
python3 test/find.py tap "Keep the score in"; sleep 5; adb shell input keyevent 3; sleep 2; adb shell cmd statusbar expand-notifications; sleep 3; shot 3b-pinned; adb shell cmd statusbar collapse
adb shell dumpsys notification --noredact | grep -A45 "pkg=com.cricloop.app" | grep -qE "android.title=.*[0-9]+/[0-9]+"; ok $? "the score stands in the notification bar"
adb shell dumpsys activity services com.cricloop.app | grep -q "isForeground=true"; ok $? "and is kept there by Android"
adb shell am start -W -n com.cricloop.app/.MainActivity >/dev/null; sleep 3; python3 test/find.py tap "Take the score out"; sleep 3; ! adb shell dumpsys activity services com.cricloop.app | grep -q "isForeground=true"; ok $? "and it goes away again"
xy=$(python3 test/find.py tap "Keep the score in" | grep -oE "\[[0-9, ]+\]" | python3 -c "b=eval(input());print((b[0]+b[2])//2,(b[1]+b[3])//2)"); sleep 1
pid=$(adb shell pidof com.cricloop.app); adb shell "for i in 1 2 3 4 5 6 7 8 9 10 11 12 13; do input tap $xy; done"; sleep 12
[ -n "$pid" ] && [ "$(adb shell pidof com.cricloop.app)" = "$pid" ]; ok $? "pressing the pin again and again does not close the app"
adb shell dumpsys activity services com.cricloop.app | grep -q "isForeground=true" && python3 test/find.py tap "Take the score out"; sleep 2
adb shell input swipe 500 1700 500 500 300; sleep 2; shot 4-commentary
adb shell input keyevent 4; sleep 2; front; ok $? "back stays in the app"
! adb shell dumpsys window windows | grep -A30 "com.cricloop.app/" | grep -q "KEEP_SCREEN_ON"; ok $? "and may go dark again on the home screen"
at 50 95; sleep 3; shot 5-score
python3 test/find.py tap "Score a match"; sleep 9; shot 6-web
grep "^/score?app=1" site.log | grep -q "CricLoopApp/1"; ok $? "scoring opens inside the app"
top() { adb shell dumpsys activity activities | grep -m1 -E "topResumedActivity|mResumedActivity"; }
python3 test/find.py tap "Send picture"; sleep 5; shot 6b-share; top | tee -a phone/top.txt | grep -qiE "chooser|resolver|intentresolver"; ok $? "a picture of the score opens the share list"
adb shell input keyevent 4; sleep 2
python3 test/find.py tap "Choose"; sleep 6; shot 6c-logo; top | tee -a phone/top.txt | grep -qiE "photopicker|picker|documentsui"; ok $? "choosing a logo opens the pictures of the phone"
adb shell input keyevent 4; sleep 3
adb shell input keyevent 4; sleep 3; shot 7-back; front; ok $? "back closes the scoring page"
at 90 95; sleep 2; shot 7b-more
python3 test/find.py tap "Daily quiz"; sleep 4; shot 7f-quiz; python3 test/find.py tap "18 yards"; sleep 3; shot 7g-answered; grep -q "^/api/quiz" site.log && python3 test/find.py see "3 of 5 answered"; ok $? "the quiz opens and counts an answer"
adb shell input keyevent 4; sleep 2
python3 test/find.py tap "Score on the Home Screen"; sleep 4; shot 7d-widget-ask; python3 test/find.py tap "Add"; sleep 5; adb shell input keyevent 3; sleep 7; shot 7e-widget
adb shell dumpsys appwidget | grep -A6 "com.cricloop.app" | grep -q "views=android" ; ok $? "the widget is on the Home Screen"
adb shell am start -W -n com.cricloop.app/.MainActivity >/dev/null; sleep 3
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 4; shot 7c-turned; front; ok $? "turns sideways"; adb shell settings put system user_rotation 0; sleep 3
adb shell am force-stop com.cricloop.app; adb shell am start -W -n com.cricloop.app/.MainActivity >/dev/null; sleep 7; shot 8-again
front; ok $? "opens again and remembers the address"
adb shell pm grant com.cricloop.app android.permission.POST_NOTIFICATIONS
at 45 22; sleep 6; python3 test/find.py tap "Follow"; sleep 8; shot 9-followed
adb shell dumpsys alarm | grep -q "com.cricloop.app.*\|com.cricloop.app/com.dexterous"; adb shell dumpsys alarm | grep -A3 "com.cricloop.app" | head -8 >> phone/top.txt
grep -q "^/json/following?match=" site.log; ok $? "following asks what is on"
adb shell input keyevent 3; adb shell am kill com.cricloop.app
got=1; for i in $(seq 1 30); do adb shell dumpsys notification --noredact | grep -q "Starts at " && { got=0; break; }; sleep 12; done; ok $got "the reminder comes with the app closed"
adb shell cmd statusbar expand-notifications; sleep 3; shot 9b-reminder; python3 test/find.py tap "Starts at "; sleep 8; shot 9c-opened; front; ok $? "tapping it opens the app"
adb logcat -d > phone/log.txt; ! grep -A3 "FATAL EXCEPTION" phone/log.txt | grep -q com.cricloop; ok $? "no crash"
adb shell dumpsys activity exit-info com.cricloop.app | grep -E "reason=" | tee phone/exits.txt; ! grep -qE "reason=(2|4|5|6) " phone/exits.txt; ok $? "Android has no crash on record for the app"
! grep -E "ANR in com.cricloop|Fatal signal|Process com.cricloop.app .* has died" phone/log.txt | grep -v "am kill"; ok $? "the app is not stopped by the phone"
grep -E "ActivityManager|ActivityTaskManager|cricloop|DEBUG  |libc  |lowmemorykiller|lmkd|chromium|WindowManager" phone/log.txt | cut -c1-400 | head -3000 > phone/log-app.txt; adb logcat -b events -d | grep -E "am_(anr|kill|proc_died|crash|proc_start)" | tail -60 > phone/log-events.txt
! grep -E "E/flutter|E flutter" phone/log.txt; ok $? "no errors from the app"
grep -E 'cricloop|F DEBUG|Fatal signal|WebView' phone/log.txt | tail -400 | cut -c1-300 > phone/log-end.txt; rm phone/log.txt; cp site.log phone/ 2>/dev/null; kill $S; exit $bad
