/*
 * Gesture Pack: double tap here to turn the screen off (and lock), as with
 * the power button. Used on the lock screen's cover page and on the empty
 * left part of the status bar.
 *
 * The TapHandler only takes a passive grab, so presses and drags still reach
 * what lies below: the lock screen still swipes away and the top panel still
 * pulls down. A drag past the threshold cancels the tap.
 */
import QtQuick 2.15
import GesturePack 1.0

Item {
    id: root

    // Set false by the place that loads this, while the area must not react.
    property bool allowed: true

    TapHandler {
        id: taps
        enabled: root.allowed && GesturePack.doubleTapSleep && GesturePack.ready
        acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Mouse
        gesturePolicy: TapHandler.DragThreshold
        onTapped: {
            if (tapCount === 2) GesturePack.sleep()
        }
    }
}
