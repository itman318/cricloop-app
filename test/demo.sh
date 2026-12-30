#!/bin/bash
# Opens the demo APK on an emulator, with no address and no website, and walks through it. The real app is there too.
sleep 60 # a new emulator is busy with itself
python3 test/find.py tap "Wait" 1 || true
mkdir -p phone
bad=0; ok() { if [ "$1" = 0 ]; then echo "PASS $2" >> phone/result.txt; else echo "FAIL $2" >> phone/result.txt; bad=1; fi; tail -1 phone/result.txt; }
shot() { adb exec-out screencap -p > "phone/$1.png"; }
size() { adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1; }
at() { local s; s=$(size); adb shell input tap $(( ${s%x*} * $1 / 100 )) $(( ${s#*x} * $2 / 100 )); }
up() { adb shell input swipe 500 1800 500 ${1:-700} 400; sleep 2; }
see() { for i in 1 2 3; do adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml | grep -q "$1" && return 0; sleep 2; done; return 1; }
P=com.cricloop.app.demo
adb install real/*.apk; ok $? "the real app installs"
adb install out/*.apk; ok $? "the demo installs beside it"
adb shell svc wifi disable; adb shell svc data disable; sleep 3
adb logcat -c; adb shell am start -W -n $P/com.cricloop.app.MainActivity; sleep 9
see "Sample data"; ok $? "opens on the home screen, without an address and without the internet"; shot 01-home
up 300; up 300; shot 02-home-below
adb shell am force-stop $P; adb shell am start -W -n $P/com.cricloop.app.MainActivity; sleep 7
at 40 22; sleep 4; see "Commentary"; ok $? "a live match opens"; shot 03-live
up 900; shot 04-commentary; adb shell input swipe 500 900 500 1900 300; sleep 1
python3 test/find.py tap "Scorecard"; sleep 3; shot 05-scorecard
python3 test/find.py tap "Overs"; sleep 3; shot 06-overs
adb shell input keyevent 4; sleep 2
at 30 95; sleep 3; shot 07-matches; python3 test/find.py tap "Results"; sleep 3; shot 08-results; see "won by"; ok $? "results are there"
at 50 95; sleep 3; shot 09-score; python3 test/find.py tap "Score a match"; sleep 3; see "needs your website"; ok $? "scoring says that it needs the website"; shot 10-needs-website
adb shell input keyevent 4; sleep 2
at 70 95; sleep 3; shot 11-series; python3 test/find.py tap "Indian Premier League"; sleep 3; python3 test/find.py tap "Table"; sleep 3; see "NRR"; ok $? "a series has its table"; shot 12-table
python3 test/find.py tap "Stats"; sleep 3; shot 13-stats; adb shell input keyevent 4; sleep 2
python3 test/find.py tap "Sunday Street League"; sleep 3; python3 test/find.py tap "Knockout"; sleep 3; shot 14-knockout; adb shell input keyevent 4; sleep 2
at 90 95; sleep 3; shot 15-more; python3 test/find.py tap "Following"; sleep 4; see "Pakistan"; ok $? "following has a team"; shot 16-following
adb shell input keyevent 4; sleep 2; at 10 95; sleep 2; adb shell input swipe 500 700 500 1900 200; at 80 6; sleep 3; adb shell input text "mum"; sleep 4; see "Mumbai"; ok $? "search finds a team"; shot 17-search
python3 test/find.py tap "Mumbai"; sleep 4; python3 test/find.py tap "Players"; sleep 3; shot 18-team; at 40 30; sleep 4; shot 19-player; see "Batting"; ok $? "a player opens"
adb shell am force-stop $P; adb shell cmd uimode night yes; sleep 2; adb shell am start -W -n $P/com.cricloop.app.MainActivity; sleep 7; shot 20-home-dark; at 40 22; sleep 4; shot 21-live-dark
adb shell pm list packages | grep cricloop | tee -a phone/result.txt
adb logcat -d > phone/log.txt; ! grep -A3 "FATAL EXCEPTION" phone/log.txt | grep -q com.cricloop; ok $? "no crash"
! grep -E "E/flutter|E flutter" phone/log.txt; ok $? "no errors from the app"
rm phone/log.txt; exit $bad
