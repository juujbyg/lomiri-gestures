/*
 * Gesture Pack: double tap here to turn the screen off (and lock), as with
 * the power button. Used on the lock screen's cover page and on the empty
 * left part of the status bar.
 *
 * DoubleTapWatcher (from the plugin) only watches the window's touches and
 * accepts none, so everything below works as stock: the lock screen still
 * swipes away and the top panel still pulls down. (A TapHandler here, even
 * with a passive grab, stopped the cover page's DragHandle.)
 */
import QtQuick 2.15
import GesturePack 1.0

DoubleTapWatcher {
    id: root

    // Set false by the place that loads this, while the area must not react.
    property bool allowed: true

    active: allowed && GesturePack.doubleTapSleep && GesturePack.ready
    onDoubleTapped: GesturePack.sleep()
}
