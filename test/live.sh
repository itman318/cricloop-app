#!/bin/bash
# Walks build 38 through the real website during a live match.
sleep 45; python3 test/find.py tap "Wait" 1 || true
mkdir -p phone
ok() { if [ "$1" = 0 ]; then echo "PASS $2" >> phone/result.txt; else echo "FAIL $2" >> phone/result.txt; fi; tail -1 phone/result.txt; }
shot() { adb exec-out screencap -p > "phone/$1.png"; }
at() { adb shell input tap $(( 1080 * $1 / 100 )) $(( 2400 * $2 / 100 )); }
up() { adb shell input swipe 500 1800 500 ${1:-700} 400; sleep 2; }
see() { for i in 1 2 3; do adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml | grep -q "$1" && return 0; sleep 2; done; return 1; }
back() { adb shell input keyevent 4; sleep 2; }
P=com.cricloop.app
adb install out/*.apk; adb logcat -c; adb shell am start -W -n $P/.MainActivity; sleep 9
see "Big Bash"; ok $? "the matches open at once"; shot 01-home; up 900; shot 02-teams; see "Which teams are yours"; ok $? "asks for the teams"
python3 test/find.py tap "Adelaide Strikers"; sleep 3; shot 02b-chosen; adb shell input keyevent 4 ; sleep 1
adb shell am force-stop $P; adb shell am start -W -n $P/.MainActivity >/dev/null; sleep 8
at 45 28; sleep 6; shot 03-match
# red or gold at the left edge of the score, where the field is dark green otherwise
for i in $(seq 1 2000); do [ $SECONDS -gt ${end:=$((SECONDS+420))} ] && break
  adb exec-out screencap > m.raw; [ $((i % 150)) = 0 ] && adb exec-out screencap -p > phone/see-$i.png
  if python3 -c "d=open('m.raw','rb').read();import struct,sys;w,h=struct.unpack('<II',d[:8]);o=len(d)-w*h*4+(700*w+30)*4;sys.exit(0 if d[o]>150 else 1)"; then adb exec-out screencap -p > phone/moment-$i.png; n=$((${n:-0}+1)); [ $n -ge 4 ] && break; fi
done
adb exec-out screencap -p > phone/after.png
ls phone | grep -q moment; ok $? "a big moment lights up in the real match"
python3 test/find.py tap "Share"; sleep 4; shot 04-picture; back
python3 test/find.py tap "Scorecard"; sleep 3; up 500; shot 05-card; up 500; shot 05b-card
python3 test/find.py tap "Overs"; sleep 3; shot 06-overs; back
at 30 95; sleep 4; shot 07-matches; python3 test/find.py tap "Results"; sleep 4; shot 08-results; at 40 35; sleep 6; shot 09-result; up 1200; shot 09b-result
python3 test/find.py tap "Share"; sleep 4; shot 10-picture; back; back; at 90 95; sleep 2; shot 11-more
adb logcat -d > /tmp/log.txt; ! grep -A3 "FATAL EXCEPTION" /tmp/log.txt | grep -q com.cricloop; ok $? "no crash"; ! grep -E "E/flutter|E flutter" /tmp/log.txt; ok $? "no errors from the app"
exit 0
