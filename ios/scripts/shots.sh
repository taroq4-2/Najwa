#!/bin/bash
# Screenshots of the demo app on the iPhone and iPad simulators.
cd "$(dirname "$0")/.." || exit 1
QUICK="${QUICK:-1}"
mkdir -p shots
APP=build/Build/Products/Debug-iphonesimulator/Najwa.app
device() { xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
names=sys.argv[1].split('|')
for n in names:
    for k in sorted(d,reverse=True):
        if 'iOS' in k:
            for x in d[k]:
                if x['name'].startswith(n): print(x['udid']); sys.exit()
" "$1"; }
prepare() {
  xcrun simctl boot "$1"; xcrun simctl bootstatus "$1" -b
  xcrun simctl status_bar "$1" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
  xcrun simctl install "$1" "$APP"
  xcrun simctl privacy "$1" grant location org.najwa.app || true
}
P=$(device "iPhone 18 Pro|iPhone 17 Pro|iPhone 17")
prepare "$P"
shot() { # name, appearance, language, args...
  local name=$1 look=$2 lang=$3; shift 3
  xcrun simctl ui "$P" appearance "$look"
  xcrun simctl terminate "$P" org.najwa.app 2>/dev/null
  xcrun simctl launch "$P" org.najwa.app -AppleLanguages "($lang)" -AppleLocale "$lang" -NajwaDemo "$@" >/dev/null
  sleep 5; xcrun simctl io "$P" screenshot "shots/$name.png" >/dev/null 2>&1
}
shot home-ar-dark dark ar
shot home-ar-light light ar
shot home-en light en
shot home-ar-latin dark ar -NajwaDigits LATIN
if [ "$QUICK" = 0 ]; then
shot log dark ar -NajwaRoute log
shot tasbeeh dark ar -NajwaRoute tasbeeh
shot qibla light ar -NajwaRoute qibla
shot hasanat dark ar -NajwaRoute hasanat
shot month light ar -NajwaRoute month
shot mushaf-hub light ar -NajwaTab mushaf
shot page-2 light ar -NajwaPage 2
shot page-12 light ar -NajwaPage 12 -NajwaReading PAPER
shot page-604 dark ar -NajwaPage 604
shot page-tajweed light ar -NajwaPage 50 -NajwaTajweed -NajwaReading PAPER
shot page-flow dark ar -NajwaPage 293 -NajwaFlow
shot adhkar-ar light ar -NajwaAdhkar evening
shot adhkar-dark dark ar -NajwaAdhkar after
shot adhkar-en light en -NajwaAdhkar morning
shot settings-ar light ar -NajwaTab settings
shot settings-en dark en -NajwaTab settings
fi
for s in timer alerts silence widgets links companion reminders reading calculation about; do shot set-$s light ar -NajwaScreen $s; done
shot set-timer-dark dark ar -NajwaScreen timer -NajwaLook BAR
shot setup light ar -NajwaSetup
shot widgets-dark dark ar -NajwaWidgets
shot widgets-light light ar -NajwaWidgets
shot island-phases dark ar -NajwaIsland
shot home-ur dark ur
shot home-tr light tr
# A real timer in the Dynamic Island, over another app.
xcrun simctl ui "$P" appearance dark
for look in RING MINIMAL; do
  xcrun simctl terminate "$P" org.najwa.app 2>/dev/null
  xcrun simctl launch "$P" org.najwa.app -AppleLanguages "(ar)" -AppleLocale ar -NajwaDemo -NajwaTimer -NajwaLook $look >/dev/null
  sleep 9
  xcrun simctl launch "$P" com.apple.mobilesafari >/dev/null; sleep 5
  xcrun simctl io "$P" screenshot shots/island-$look.png >/dev/null 2>&1
done
cat "$(xcrun simctl get_app_container "$P" org.najwa.app data)/Documents/timer.txt"
cp "$HOME"/Library/Logs/DiagnosticReports/Najwa* shots/ 2>/dev/null
xcrun simctl shutdown "$P"
D=$(device "iPad Pro 11|iPad Air 11|iPad")
prepare "$D"
P=$D
shot ipad-home light ar
shot ipad-mushaf light ar -NajwaPage 293
shot ipad-adhkar dark ar -NajwaAdhkar evening
xcrun simctl shutdown "$D"
ls shots
exit 0
