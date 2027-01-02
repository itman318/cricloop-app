#!/bin/bash
# The released build with the real website 1.8.0: the six new parts.
sleep 45; adb shell settings put global hide_error_dialogs 1; python3 test/find.py tap "Wait" 1 || true
mkdir -p phone; P=com.cricloop.app
ok() { if [ "$1" = 0 ]; then echo "PASS $2" >> phone/result.txt; else echo "FAIL $2" >> phone/result.txt; fi; tail -1 phone/result.txt; }
shot() { adb exec-out screencap -p > "phone/$1.png"; }
up() { adb shell input swipe 500 1800 500 ${1:-700} 400; sleep 2; }
back() { adb shell input keyevent 4; sleep 2; }
adb install out/*.apk; adb logcat -c; adb shell am start -W -n $P/.MainActivity; sleep 9; shot 01-home
adb shell input tap 972 2280; sleep 3; shot 02-more
python3 test/find.py tap "Rankings"; sleep 5; shot 03-rankings; python3 test/find.py see "England"; ok $? "the rankings came by themselves"; back
python3 test/find.py tap "Daily quiz"; sleep 5; shot 04-quiz; python3 test/find.py see "Question 1 of 5"; ok $? "the quiz of today opens"; back
python3 test/find.py tap "Leaderboard"; sleep 5; shot 05-leaders; python3 test/find.py see "badges"; ok $? "the badges stand under the table"; back
python3 test/find.py tap "News"; sleep 5; shot 06-news; python3 test/find.py tap "Brisbane Heat beat"; sleep 6; shot 07-report; python3 test/find.py see "Where it turned"; ok $? "a report opens"; up 500; up 500; shot 08-report-end; back; back
adb shell input tap 324 2280; sleep 4; python3 test/find.py tap "Results"; sleep 4; adb shell input tap 432 840; sleep 6; python3 test/find.py tap "Overs"; sleep 4; shot 09-overs; up 700; up 1200; shot 10-chance; python3 test/find.py see "Chance of winning"; ok $? "the chance of winning over by over"
back; adb shell input tap 432 840; sleep 5; python3 test/find.py tap "Scorecard"; sleep 3; up 1100; shot 11-card; python3 test/find.py tap "Hugh Weibgen"; sleep 6; shot 12-player; python3 test/find.py see "Compare with"; ok $? "a player has a form and can be compared"
python3 test/find.py tap "Compare with"; sleep 5; shot 13-rivals; adb shell input tap 400 700; sleep 6; shot 14-duel; python3 test/find.py see "Batting average"; ok $? "two players side by side"; up 700; shot 15-duel-form
adb logcat -d > /tmp/log.txt; ! grep -A3 "FATAL EXCEPTION" /tmp/log.txt | grep -q com.cricloop; ok $? "no crash"; ! grep -E "E/flutter|E flutter" /tmp/log.txt; ok $? "no errors from the app"
exit 0
