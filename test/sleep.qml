import QtQuick 2.15
import GesturePack 1.0

// Loads the double-tap area (so a QML error shows up), then presses the
// power key once the plugin's device is ready.
Item {
    width: 200; height: 200
    Loader { id: area; anchors.fill: parent; source: "GesturePackSleepArea.qml" }
    Connections {
        target: GesturePack
        function onReadyChanged() {
            console.log("SLEEPTEST area=" + area.status + " doubleTapSleep=" + GesturePack.doubleTapSleep)
            console.log("SLEEPTEST sleep=" + GesturePack.sleep())
        }
    }
}
