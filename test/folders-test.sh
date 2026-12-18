#!/bin/sh
# Folders in the app drawer, logic and pictures, without touching the shell.
# On the phone as root, from the repo copy: sh test/folders-test.sh
# Runs test/folders-test.qml as the user with a throwaway config folder, so
# the real folders.json is never read or written. Pictures go to /tmp/gpf-shots.
set -eu
cd "$(dirname "$0")/.."
T=$(mktemp -d /tmp/gpf-test.XXXXXX)
SHOTS=/tmp/gpf-shots
mkdir -p "$T/config" "$SHOTS"
cp files/Launcher/GesturePack*.qml test/folders-test.qml "$T/"
chown -R phablet:phablet "$T" "$SHOTS"
runuser -u phablet -- env -i HOME=/home/phablet XDG_CONFIG_HOME="$T/config" \
    QML2_IMPORT_PATH=/run/gesture-pack-lib XDG_RUNTIME_DIR=/run/user/32011 MIR_SOCKET=/run/user/32011/mir_socket QT_QPA_PLATFORM=ubuntumirclient \
    timeout 60 qmlscene "$T/folders-test.qml" 2>&1 |
    grep -E "PASS|FAIL|ALL|rror|arning" || true
rm -rf "$T"
