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
  adb shell screenrecord --time-limit 14 --size 540x1200 /sdcard/$round.mp4 & R=$!; sleep 1; touch wicket; wait $R; rm -f wicket; adb pull /sdcard/$round.mp4 phone/$round.mp4; adb exec-out screencap -p > phone/$round-after.png
  which ffmpeg || { sudo apt-get update -qq; sudo apt-get install -y -qq ffmpeg > /dev/null; }; ffmpeg -loglevel error -i phone/$round.mp4 -vf fps=5 phone/$round-%03d.jpg
done
kill $S; cp site.log phone/; exit 0
