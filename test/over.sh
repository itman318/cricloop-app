#!/bin/bash
# Installs an older build, sets it up, then puts the newer one over it, as a person does on the phone.
sleep 60 # a new emulator is busy with itself: its launcher or Google Play services can stop, and take the app with them
python3 test/find.py tap "Wait" 1 || true
mkdir -p phone; python3 test/site.py & S=$!
bad=0; ok() { if [ "$1" = 0 ]; then echo "PASS $2" >> phone/result.txt; else echo "FAIL $2" >> phone/result.txt; bad=1; fi; tail -1 phone/result.txt; }
size() { adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1; }
at() { local s; s=$(size); adb shell input tap $(( ${s%x*} * $1 / 100 )) $(( ${s#*x} * $2 / 100 )); }
version() { adb shell dumpsys package com.cricloop.app | grep -oE "versionName=[0-9.]+"; }
adb install old/*.apk; ok $? "the old build installs, $(version)"
adb shell pm grant com.cricloop.app android.permission.POST_NOTIFICATIONS
adb logcat -c; adb shell am start -W -n com.cricloop.app/.MainActivity; sleep 8
at 50 61; sleep 3; adb shell input text "http://10.0.2.2:8088"; sleep 1; adb shell input keyevent 66; sleep 8
grep -q "^/json/home" site.log; ok $? "the old build is set up"
at 45 22; sleep 6; python3 test/find.py tap "Follow"; sleep 4
adb install -r out/*.apk; ok $? "the new build installs over it, $(version)"
rm -f site.log; adb shell am start -W -n com.cricloop.app/.MainActivity; sleep 8; adb exec-out screencap -p > phone/1-home.png
grep -q "^/json/home" site.log; ok $? "it remembers the address"
grep -q "^/json/following?match=" site.log; ok $? "and what is followed"
adb shell am start -W -a android.intent.action.MAIN -n com.cricloop.app/.MainActivity >/dev/null; at 90 95; sleep 3; python3 test/find.py tap "Following"; sleep 4; adb exec-out screencap -p > phone/2-following.png
adb logcat -d > /tmp/log.txt; ! grep -A3 "FATAL EXCEPTION" /tmp/log.txt | grep -q com.cricloop; ok $? "no crash"
! grep -E "E/flutter|E flutter" /tmp/log.txt; ok $? "no errors from the app"
cp site.log phone/; kill $S; exit $bad
