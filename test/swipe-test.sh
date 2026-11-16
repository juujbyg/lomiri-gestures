#!/bin/sh
# Lock screen swipe test (root, phone on the lock screen or unlocked).
# Locks and wakes the screen, swipes the cover page away with a virtual
# touchscreen, and checks that the passcode keyboard comes up. Ends locked
# with the screen on, back on the cover page.
#   swipe-test.sh [n]   runs n swipes (default 1)
set -u
bl() { cat /sys/class/backlight/*/brightness; }
n=${1:-1}; pass=0
for i in $(seq "$n"); do
    [ "$(bl)" != 0 ] && { python3 -I /root/powerkey.py; sleep 1.5; }
    python3 -I /root/powerkey.py; sleep 2.5          # wake: the cover page is up
    since=$(date '+%Y-%m-%d %H:%M:%S')
    python3 -I /root/touch.py swipe 950 1100 80 1100 250 >/dev/null
    sleep 3
    # maliit reports a keyboard taller than 200 px once the passcode field is up
    if journalctl --since "$since" --no-pager -o cat 2>/dev/null \
        | grep -E "keyboard is reporting" | grep -qE "1080 ([2-9][0-9]{2}|1[0-9]{3}) >"; then
        echo "swipe $i: keyboard up (cover page swiped away)"; pass=$((pass+1))
    else
        echo "swipe $i: no keyboard (cover page stayed)"
    fi
done
python3 -I /root/powerkey.py; sleep 1.5; python3 -I /root/powerkey.py; sleep 1
[ "$pass" = "$n" ] && echo "PASS ($pass/$n)" || echo "FAIL ($pass/$n)"
