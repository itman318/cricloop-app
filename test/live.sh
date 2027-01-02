#!/bin/bash
# Build 40 with the real website 1.7.2: does everything open, and do votes and comments show?
sleep 45; adb shell settings put global hide_error_dialogs 1; python3 test/find.py tap "Wait" 1 || true
mkdir -p phone; P=com.cricloop.app
ok() { if [ "$1" = 0 ]; then echo "PASS $2" >> phone/result.txt; else echo "FAIL $2" >> phone/result.txt; fi; tail -1 phone/result.txt; }
shot() { adb exec-out screencap -p > "phone/$1.png"; }
up() { adb shell input swipe 500 1800 500 ${1:-700} 400; sleep 2; }
back() { adb shell input keyevent 4; sleep 2; }
adb install out/*.apk; adb logcat -c; adb shell am start -W -n $P/.MainActivity; sleep 9; shot 01-home
python3 test/find.py see "Next match"; ok $? "the next match stands on the home screen"
adb shell input tap 486 700; sleep 6; shot 02-next; python3 test/find.py see "Who will win"; ok $? "the vote shows before the match"; back
adb shell input tap 324 2280; sleep 4; python3 test/find.py tap "Results"; sleep 4; adb shell input tap 432 840; sleep 6; shot 03-result; up 900; shot 04-result
python3 test/find.py see "Fan comments"; ok $? "the comments show on a match"; python3 test/find.py tap "Fan comments"; sleep 6; shot 05-comments; back
python3 test/find.py tap "Head to head"; sleep 5; shot 06-versus; back
adb shell input tap 756 2280; sleep 5; shot 07-series; adb shell input tap 972 2280; sleep 3; shot 08-more
adb logcat -d > /tmp/log.txt; ! grep -A3 "FATAL EXCEPTION" /tmp/log.txt | grep -q com.cricloop; ok $? "no crash"; ! grep -E "E/flutter|E flutter" /tmp/log.txt; ok $? "no errors from the app"
exit 0
