#!/bin/bash
# The try build with the stand-in site: does a wicket light up, and for how long?
sleep 50; adb shell settings put global hide_error_dialogs 1; python3 test/find.py tap "Wait" 1 || true
mkdir -p phone; python3 test/site.py & S=$!
P=com.cricloop.app; adb install -r out/*.apk
adb shell am start -W -n $P/.MainActivity; sleep 8
adb shell input tap 540 1464; sleep 3; adb shell input text "http://10.0.2.2:8088"; sleep 1; adb shell input keyevent 66; sleep 8
for round in off on; do
  [ $round = on ] && { for k in window_animation_scale transition_animation_scale animator_duration_scale; do adb shell settings put global $k 1; done; adb shell am force-stop $P; adb shell am start -W -n $P/.MainActivity; sleep 8; }
  adb shell input tap 486 528; sleep 7; adb exec-out screencap -p > phone/$round-open.png
  touch wicket; end=$((SECONDS + 16)); while [ $SECONDS -lt $end ]; do adb exec-out screencap > m.raw; python3 test/flash.py phone/$round-wicket.png && echo "$round lit $(date +%T.%N)" || echo "$round dark $(date +%T.%N)"; done | tee -a phone/times.txt; rm -f wicket; adb exec-out screencap -p > phone/$round-after.png
done
kill $S; cp site.log phone/; exit 0
