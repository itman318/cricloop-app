#!/bin/bash
# Walks the released app through the real website and keeps a picture of every screen.
sleep 45; python3 test/find.py tap "Wait" 1 || true
mkdir -p phone
ok() { if [ "$1" = 0 ]; then echo "PASS $2" >> phone/result.txt; else echo "FAIL $2" >> phone/result.txt; fi; tail -1 phone/result.txt; }
shot() { adb exec-out screencap -p > "phone/$1.png"; }
size() { adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1; }
at() { local s; s=$(size); adb shell input tap $(( ${s%x*} * $1 / 100 )) $(( ${s#*x} * $2 / 100 )); }
up() { adb shell input swipe 500 1800 500 ${1:-700} 400; sleep 2; }
see() { for i in 1 2 3; do adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml | grep -q "$1" && return 0; sleep 2; done; return 1; }
back() { adb shell input keyevent 4; sleep 2; }
P=com.cricloop.app
adb install out/*.apk; adb logcat -c; adb shell am start -W -n $P/.MainActivity; adb exec-out screencap -p > phone/00-loading.png; sleep 8
see "Big Bash"; ok $? "the matches open at once, no question about an address"; shot 01-home; up 300; shot 02-home-below; up 300; shot 02b-home-end
adb shell am force-stop $P; adb shell am start -W -n $P/.MainActivity >/dev/null; sleep 7
at 45 22; sleep 5; shot 03-match; up 900; shot 04-match-below; adb shell input swipe 500 900 500 1900 300; sleep 1
for t in Scorecard Overs Squads Info; do python3 test/find.py tap "$t" 1 && { sleep 3; shot "05-$t"; }; done
back; shot 05z-home-again
[ -f test/short ] && { adb logcat -d > /tmp/log.txt; ! grep -A3 "FATAL EXCEPTION" /tmp/log.txt | grep -q com.cricloop; ok $? "no crash"; ! grep -E "E/flutter|E flutter" /tmp/log.txt; ok $? "no errors from the app"; exit 0; }
at 30 95; sleep 3; shot 06-matches; python3 test/find.py tap "Results"; sleep 3; shot 07-results; see "won by"; ok $? "results are there"
at 40 35; sleep 5; shot 08-result; python3 test/find.py tap "Scorecard"; sleep 3; shot 09-scorecard; up; shot 09b-scorecard-below; python3 test/find.py tap "Overs"; sleep 3; shot 10-overs; back
at 50 95; sleep 3; shot 11-score; at 70 95; sleep 3; shot 12-series
python3 test/find.py tap "Big Bash League"; sleep 3; shot 13-one-series; python3 test/find.py tap "Table"; sleep 3; shot 14-table; see "NRR"; ok $? "the table is there"
python3 test/find.py tap "Stats"; sleep 3; shot 15-stats; back
at 90 95; sleep 3; shot 16-more; python3 test/find.py tap "Following"; sleep 3; shot 17-following; back
at 10 95; sleep 2; adb shell input swipe 500 700 500 1900 200; at 80 6; sleep 3; adb shell input text "perth"; sleep 4; shot 18-search
at 40 23; sleep 4; shot 19-team; python3 test/find.py tap "Players"; sleep 3; shot 20-team-players; at 40 30; sleep 4; shot 21-player
adb shell am force-stop $P; adb shell cmd uimode night yes; sleep 2; adb shell am start -W -n $P/.MainActivity >/dev/null; sleep 7; shot 22-dark; at 45 22; sleep 4; shot 23-match-dark
adb logcat -d > /tmp/log.txt; ! grep -A3 "FATAL EXCEPTION" /tmp/log.txt | grep -q com.cricloop; ok $? "no crash"; ! grep -E "E/flutter|E flutter" /tmp/log.txt; ok $? "no errors from the app"
exit 0
