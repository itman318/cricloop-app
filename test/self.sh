#!/bin/bash
# Build 40 with a stand-in site whose score grows by a run every ten seconds. Nobody touches the screen while it is read.
sleep 50; adb shell settings put global hide_error_dialogs 1; python3 test/find.py tap "Wait" 1 || true
mkdir -p phone; python3 test/site.py & S=$!
P=com.cricloop.app; adb install -r out/*.apk; adb shell am start -W -n $P/.MainActivity; sleep 8
adb shell input tap 540 1464; sleep 3; adb shell input text "http://10.0.2.2:8088"; sleep 1; adb shell input keyevent 66; sleep 8
touch grow
watch() { local end=$((SECONDS + $2)); while [ $SECONDS -lt $end ]; do adb shell uiautomator dump /sdcard/u.xml > /dev/null 2>&1; got=$(adb shell cat /sdcard/u.xml | grep -oE '1[6-9][0-9]/2' | sort -u | tr '\n' ' '); echo "$1 | site $((160 + ($(date +%s) - $(stat -c %Y grow)) / 10))/2 | screen $got"; sleep 2; done | tee -a phone/self.txt; adb exec-out screencap -p > "phone/$1.png"; }
watch home 60
adb shell input tap 324 2280; sleep 4; watch matches 50
adb shell input tap 108 2280; sleep 3; adb shell input tap 486 528; sleep 5; watch match 60
adb shell input keyevent 3; sleep 40; adb shell am start -W -n $P/.MainActivity > /dev/null; sleep 2; watch back 12
adb shell cmd connectivity airplane-mode enable; sleep 25; watch offline 6; adb shell cmd connectivity airplane-mode disable; sleep 15; watch online 25
kill $S; exit 0
