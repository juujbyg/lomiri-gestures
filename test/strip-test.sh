#!/bin/sh
# Status bar double-tap test (root, phone unlocked, screen on). Waits up to 5
# minutes for the user to unlock, then: a single tap on the bar's left part
# must leave the screen on; a double tap there must turn it off; a double tap
# on the right part (indicator icons) must not. Wakes the screen at the end.
greeter() { runuser -u phablet -- env DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/32011/bus \
    gdbus call --session --dest com.lomiri.LomiriGreeter --object-path /com/lomiri/LomiriGreeter \
    --method org.freedesktop.DBus.Properties.Get com.lomiri.LomiriGreeter IsActive 2>/dev/null; }
bl() { cat /sys/class/backlight/*/brightness; }
i=0; while greeter | grep -q true || [ "$(bl)" = 0 ]; do i=$((i+1)); [ $i -gt 150 ] && { echo "TIMEOUT waiting for unlock"; exit 1; }; sleep 2; done
echo "unlocked"; sleep 2
python3 -I /root/touch.py tap 150 30 >/dev/null; sleep 1.2
echo "single tap left bar: bl=$(bl) (expect on)"
python3 -I /root/touch.py dtap 900 30 >/dev/null; sleep 1.2
echo "double tap right bar (icons): bl=$(bl) (expect on)"
# close the indicator panel the right-side taps may have opened
python3 -I /root/touch.py swipe 540 2000 540 200 250 >/dev/null; sleep 1
python3 -I /root/touch.py dtap 150 30 >/dev/null; sleep 1.2
r=$(bl); echo "double tap left bar: bl=$r (expect 0)"
[ "$r" = 0 ] && echo "PASS" || echo "FAIL"
[ "$r" = 0 ] && { python3 -I /root/powerkey.py; sleep 1; }
echo "DONE"
