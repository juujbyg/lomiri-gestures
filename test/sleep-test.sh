#!/bin/sh
# Plugin test on the phone (root, screen on): GesturePack.sleep() must turn
# the screen off like the power button. Wakes the screen again afterwards
# (with /root/powerkey.py when present), so the phone ends on the lock screen.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
U=phablet; UID_=$(id -u $U)
T=$(mktemp -d /tmp/gesture-pack-test.XXXXXX)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/imports/GesturePack"
cp "$HERE/../GesturePack/libGesturePack.so" "$HERE/../GesturePack/qmldir" "$T/imports/GesturePack/"
cp "$HERE/sleep.qml" "$HERE/../files/Components/GesturePackSleepArea.qml" "$T/"
chmod -R a+rX,go-w "$T"
bl() { cat /sys/class/backlight/*/brightness; }
echo "backlight before: $(bl)"
runuser -u $U -- env XDG_RUNTIME_DIR=/run/user/$UID_ QML2_IMPORT_PATH="$T/imports" QT_QPA_PLATFORM=offscreen \
    timeout 6 qmlscene "$T/sleep.qml" > "$T/out" 2>&1
sleep 1
after=$(bl)
EV=$(grep -l "gesture-pack-keys" /sys/class/input/event*/device/name 2>/dev/null | head -1)
grep -E "SLEEPTEST|rror|arning" "$T/out"
echo "backlight after: $after"
[ "$after" = 0 ] && echo "PASS: screen went off" || echo "FAIL: screen still on"
[ -f /root/powerkey.py ] && { sleep 1; python3 -I /root/powerkey.py; sleep 1; echo "woken: $(bl)"; }
