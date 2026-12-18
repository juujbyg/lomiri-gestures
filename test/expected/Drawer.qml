/*
 * Copyright (C) 2016 Canonical Ltd.
 * Copyright (C) 2020-2021 UBports Foundation
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; version 3.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import QtQuick 2.15
import Lomiri.Components 1.3
import Lomiri.Launcher 0.1
import Utils 0.1
import "../Components"
import Qt.labs.settings 1.0
import GSettings  1.0
import AccountsService 0.1
import QtGraphicalEffects 1.0

FocusScope {
    id: root

    property int panelWidth: 0
    readonly property bool moving: (appList && appList.moving) ? true : false
    readonly property Item searchTextField: searchField
    readonly property real delegateWidth: units.gu(10)
    property url background
    visible: x > -width
    property var fullyOpen: x === 0
    property var fullyClosed: x === -width
    signal applicationSelected(string appId)

    // Request that the Drawer is opened fully, if it was partially closed then
    // brought back
    signal openRequested()

    // Request that the Drawer (and maybe its parent) is hidden, normally if
    // the Drawer has been dragged away.
    signal hideRequested()

    property bool allowSlidingAnimation: false
    property bool draggingHorizontally: false
    property int dragDistance: 0

    property var hadFocus: false
    property var oldSelectionStart: null
    property var oldSelectionEnd: null

    anchors {
        onRightMarginChanged: refocusInputAfterUserLetsGo()
    }

    Behavior on anchors.rightMargin {
        enabled: allowSlidingAnimation && !draggingHorizontally
        NumberAnimation {
            duration: 300
            easing.type: Easing.OutCubic
        }
    }

    onDraggingHorizontallyChanged: {
        // See refocusInputAfterUserLetsGo()
        if (draggingHorizontally) {
            hadFocus = searchField.focus;
            oldSelectionStart = searchField.selectionStart;
            oldSelectionEnd = searchField.selectionEnd;
            searchField.focus = false;
        } else {
            if (x < -units.gu(10)) {
                hideRequested();
            } else {
                openRequested();
            }
            refocusInputAfterUserLetsGo();
        }
    }

    Keys.onEscapePressed: {
        root.hideRequested()
    }

    // The app menu belongs to the open drawer: close it as soon as the drawer moves
    onFullyOpenChanged: {
        if (!fullyOpen) {
            appMenu.close();
        }
    }

    onDragDistanceChanged: {
        anchors.rightMargin = Math.max(-drawer.width, anchors.rightMargin + dragDistance);
    }

    function resetOldFocus() {
        hadFocus = false;
        oldSelectionStart = null;
        oldSelectionEnd = null;
    }

    function refocusInputAfterUserLetsGo() {
        if (!draggingHorizontally) {
            if (fullyOpen && hadFocus) {
                searchField.focus = hadFocus;
                searchField.select(oldSelectionStart, oldSelectionEnd);
            } else if (fullyOpen || fullyClosed) {
                resetOldFocus();
            }

            if (fullyClosed) {
                searchField.text = "";
                appList.currentIndex = 0;
                searchField.focus = false;
                appList.focus = false;
            }
        }
    }

    function focusInput() {
        searchField.selectAll();
        searchField.focus = true;
    }

    function unFocusInput() {
        searchField.focus = false;
    }

    // Whether the app has a pinned icon in the launcher
    function isPinned(appId) {
        for (var i = 0; i < LauncherModel.rowCount(); ++i) {
            var item = LauncherModel.get(i);
            if (item.appId === appId) {
                return item.pinned;
            }
        }
        return false;
    }

    // OpenStore page of a click app ("pkg_app" -> pkg), or "" for other apps
    function storeUrl(appId) {
        if (!appId.includes(".")) {
            return "";
        }
        var end = appId.lastIndexOf("_");
        var pkg = end > 0 ? appId.substring(0, end) : appId;
        return "https://open-store.io/app/" + pkg + "/";
    }

    function openAppMenu(caller, appId) {
        Haptics.play();
        appMenu.appId = appId;
        appMenu.pinned = isPinned(appId);

        // Below the icon, or above it if there is no room, inside the drawer
        var below = caller.mapToItem(appMenu, caller.width / 2, caller.height);
        var above = caller.mapToItem(appMenu, caller.width / 2, 0);
        var box = appMenuBox;
        box.x = Math.max(0, Math.min(below.x - box.width / 2, appMenu.width - box.width));
        box.y = below.y + box.height <= appMenu.height ? below.y
                                                       : Math.max(0, above.y - box.height);
        appMenu.visible = true;
        appMenu.forceActiveFocus();
    }

    Keys.onPressed: {
        if (event.text.trim() !== "") {
            focusInput();
            searchField.text = event.text;
        }
        switch (event.key) {
            case Qt.Key_Right:
            case Qt.Key_Left:
            case Qt.Key_Down:
                appList.focus = true;
                break;
            case Qt.Key_Up:
                focusInput();
                break;
        }
        // Catch all presses here in case the navigation lets something through
        // We never want to end up in the launcher with focus
        event.accepted = true;
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onWheel: wheel.accepted = true
    }

    Rectangle {
        anchors.fill: parent
        color: theme.palette.normal.background.hslLightness >= 0.5 ? "#CAFEFEFE" : "#BF000000"

        MouseArea {
            id: drawerHandle
            objectName: "drawerHandle"
            anchors {
                right: parent.right
                top: parent.top
                bottom: parent.bottom
            }
            width: units.gu(2)
            property int oldX: 0

            onPressed: {
                handle.active = true;
                oldX = mouseX;
            }
            onMouseXChanged: {
                var diff = oldX - mouseX;
                root.draggingHorizontally |= diff > units.gu(2);
                if (!root.draggingHorizontally) {
                    return;
                }
                root.dragDistance += diff;
                oldX = mouseX
            }
            onReleased: reset()
            onCanceled: reset()

            function reset() {
                root.draggingHorizontally = false;
                handle.active = false;
                root.dragDistance = 0;
            }

            Handle {
                id: handle
                anchors.fill: parent
                active: parent.pressed
            }
        }

        AppDrawerModel {
            id: appDrawerModel
        }

        AppDrawerProxyModel {
            id: sortProxyModel
            source: appDrawerModel
            filterString: searchField.displayText
            sortBy: AppDrawerProxyModel.SortByAToZ
        }

        Connections {
            target: i18n
            function onLanguageChanged() { appDrawerModel.refresh() }
        }

        Item {
            id: contentContainer
            anchors {
                left: parent.left
                right: drawerHandle.left
                top: parent.top
                bottom: parent.bottom
                leftMargin: root.panelWidth
            }

            Item {
                id: searchFieldContainer
                height: units.gu(4)
                anchors { left: parent.left; top: parent.top; right: parent.right; margins: units.gu(1) }

                TextField {
                    id: searchField
                    objectName: "searchField"
                    inputMethodHints: Qt.ImhNoPredictiveText; //workaround to get the clear button enabled without the need of a space char event or change in focus
                    anchors {
                        left: parent.left
                        top: parent.top
                        right: parent.right
                        bottom: parent.bottom
                    }
                    placeholderText: i18n.tr("Search…")
                    z: 100

                    KeyNavigation.down: appList

                    onAccepted: {
                        if (searchField.displayText != "" && appList) {
                            // In case there is no currentItem (it might have been filtered away) lets reset it to the first item
                            if (!appList.currentItem) {
                                appList.currentIndex = 0;
                            }
                            root.applicationSelected(appList.getFirstAppId());
                        }
                    }
                }
            }

            DrawerGridView {
                id: appList
                objectName: "drawerAppList"
                anchors {
                    left: parent.left
                    right: parent.right
                    top: searchFieldContainer.bottom
                    bottom: parent.bottom
                }
                height: rows * delegateHeight
                clip: true

                // Gesture Pack: folders first (the stock list while searching)
                model: gesturePackFolders.item && gesturePackFolders.item.inUse && searchField.displayText === ""
                       ? gesturePackFolders.item.model : sortProxyModel
                delegateWidth: root.delegateWidth
                delegateHeight: units.gu(11)
                delegate: drawerDelegateComponent
                onDraggingVerticallyChanged: {
                    if (draggingVertically) {
                        unFocusInput();
                    }
                }

                refreshing: appDrawerModel.refreshing
                onRefresh: {
                    appDrawerModel.refresh();
                }
            }
        }

        // Long-press menu of an app: pin or unpin it in the launcher, or see it in the OpenStore
        FocusScope {
            id: appMenu
            objectName: "drawerAppMenu"
            anchors.fill: contentContainer
            visible: false
            z: 2

            property string appId
            property bool pinned: false

            function close() {
                if (visible) {
                    visible = false;
                    // Give keyboard focus back, or drop it if the drawer is closing
                    if (root.fullyOpen) {
                        appList.focus = true;
                    } else {
                        focus = false;
                    }
                }
            }

            Keys.onEscapePressed: close()

            // Tapping anywhere else closes the menu
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: appMenu.close()
                onWheel: wheel.accepted = true
            }

            Rectangle {
                id: appMenuBox
                objectName: "drawerAppMenuBox"
                width: Math.min(units.gu(30), appMenu.width)
                height: appMenuColumn.height
                color: theme.palette.normal.background
                radius: units.dp(4)

                Column {
                    id: appMenuColumn
                    width: parent.width

                    ListItem {
                        id: pinItem
                        objectName: "drawerAppMenuPin"
                        readonly property string text: appMenu.pinned ? i18n.tr("Unpin shortcut") : i18n.tr("Pin shortcut")
                        height: units.gu(6)
                        divider.visible: storeItem.visible || gesturePackFolderItem.visible
                        Label {
                            anchors { fill: parent; leftMargin: units.gu(2); rightMargin: units.gu(2) }
                            verticalAlignment: Label.AlignVCenter
                            text: pinItem.text
                            elide: Text.ElideRight
                        }
                        onClicked: {
                            if (appMenu.pinned) {
                                LauncherModel.requestRemove(appMenu.appId);
                            } else {
                                LauncherModel.pin(appMenu.appId);
                            }
                            appMenu.close();
                        }
                    }

                    ListItem {
                        id: gesturePackFolderItem
                        objectName: "drawerAppMenuFolder"
                        readonly property string text: i18n.tr("Move to folder…")
                        visible: gesturePackFolders.item !== null && gesturePackFolders.item.foldersOn
                        height: visible ? units.gu(6) : 0
                        divider.visible: storeItem.visible
                        Label {
                            anchors { fill: parent; leftMargin: units.gu(2); rightMargin: units.gu(2) }
                            verticalAlignment: Label.AlignVCenter
                            text: gesturePackFolderItem.text
                            elide: Text.ElideRight
                        }
                        onClicked: {
                            var appId = appMenu.appId;
                            appMenu.close();
                            gesturePackFolders.item.pickFolder(appId);
                        }
                    }

                    ListItem {
                        id: storeItem
                        objectName: "drawerAppMenuStore"
                        readonly property string text: i18n.tr("View in OpenStore")
                        height: units.gu(6)
                        visible: root.storeUrl(appMenu.appId) !== ""
                        divider.visible: false
                        Label {
                            anchors { fill: parent; leftMargin: units.gu(2); rightMargin: units.gu(2) }
                            verticalAlignment: Label.AlignVCenter
                            text: storeItem.text
                            elide: Text.ElideRight
                        }
                        onClicked: {
                            Qt.openUrlExternally(root.storeUrl(appMenu.appId));
                            appMenu.close();
                        }
                    }
                }
            }
        }

        // Gesture Pack: folders. If this fails to load, the drawer is stock.
        Loader {
            id: gesturePackFolders
            objectName: "gesturePackFolders"
            anchors.fill: contentContainer
            z: 3
            source: "GesturePackDrawerFolders.qml"
            onLoaded: {
                item.drawer = root;
                item.apps = appDrawerModel;
                item.order = sortProxyModel;
            }
        }

        Component {
            id: drawerDelegateComponent
            AbstractButton {
                id: drawerDelegate
                width: GridView.view.cellWidth
                height: units.gu(11)
                objectName: "drawerItem_" + model.appId

                readonly property bool focused: index === GridView.view.currentIndex && GridView.view.activeFocus

                onClicked: {
                    if (model.gesturePackFolder === true) {
                        gesturePackFolders.item.openFolder(model.name);
                    } else {
                        root.applicationSelected(model.appId);
                    }
                }
                onPressAndHold: {
                    if (model.gesturePackFolder === true) {
                        gesturePackFolders.item.openFolder(model.name);
                    } else {
                        root.openAppMenu(drawerDelegate, model.appId);
                    }
                }
                z: loader.active ? 1 : 0

                Column {
                    width: units.gu(9)
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: childrenRect.height
                    spacing: units.gu(1)

                    LomiriShape {
                        id: appIcon
                        width: units.gu(6)
                        height: 7.5 / 8 * width
                        anchors.horizontalCenter: parent.horizontalCenter
                        radius: "medium"
                        borderSource: 'undefined'
                        source: Image {
                            id: sourceImage
                            asynchronous: true
                            sourceSize.width: appIcon.width
                            source: model.icon
                        }
                        sourceFillMode: LomiriShape.PreserveAspectCrop

                        // Gesture Pack: a folder shows up to four of its apps
                        Rectangle {
                            id: gesturePackFolderTile
                            anchors.fill: parent
                            visible: model.gesturePackFolder === true
                            radius: units.gu(1.2)
                            color: Qt.rgba(1, 1, 1, 0.22)
                            border.color: Qt.rgba(1, 1, 1, 0.35)
                            border.width: units.dp(1)
                            readonly property var icons: model.gesturePackFolder === true && model.gesturePackIcons ? model.gesturePackIcons.split("\n") : []
                            Grid {
                                anchors.centerIn: parent
                                columns: 2
                                spacing: units.gu(0.5)
                                Repeater {
                                    model: gesturePackFolderTile.icons
                                    Image {
                                        width: units.gu(2.2)
                                        height: width
                                        sourceSize.width: width
                                        asynchronous: true
                                        source: modelData
                                    }
                                }
                            }
                        }

                        StyledItem {
                            styleName: "FocusShape"
                            anchors.fill: parent
                            StyleHints {
                                visible: drawerDelegate.focused
                                radius: units.gu(2.55)
                            }
                        }
                    }

                    Label {
                        id: label
                        text: model.name
                        width: parent.width
                        anchors.horizontalCenter: parent.horizontalCenter
                        horizontalAlignment: Text.AlignHCenter
                        fontSize: "small"
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight

                        Loader {
                            id: loader
                            x: {
                                var aux = 0;
                                if (item) {
                                    aux = label.width / 2 - item.width / 2;
                                    var containerXMap = mapToItem(contentContainer, aux, 0).x
                                    if (containerXMap < 0) {
                                        aux = aux - containerXMap;
                                        containerXMap = 0;
                                    }
                                    if (containerXMap + item.width > contentContainer.width) {
                                        aux = aux - (containerXMap + item.width - contentContainer.width);
                                    }
                                }
                                return aux;
                            }
                            y: -units.gu(0.5)
                            active: label.truncated && (drawerDelegate.hovered || drawerDelegate.focused)
                            sourceComponent: Rectangle {
                                color: theme.palette.normal.background.hslLightness >= 0.5 ? LomiriColors.porcelain : LomiriColors.jet
                                width: fullLabel.contentWidth + units.gu(1)
                                height: fullLabel.height + units.gu(1)
                                radius: units.dp(4)
                                Label {
                                    id: fullLabel
                                    width: Math.min(root.delegateWidth * 2, implicitWidth)
                                    wrapMode: Text.Wrap
                                    horizontalAlignment: Text.AlignHCenter
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                    anchors.centerIn: parent
                                    text: model.name
                                    fontSize: "small"
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
