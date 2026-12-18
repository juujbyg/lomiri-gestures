"""Folders in Lomiri's app drawer.

    python make-drawer.py <stock Launcher/Drawer.qml> <out Drawer.qml>

Press and hold an app in the drawer for its menu, and pick "Move to folder...".
Folders show first in the drawer; searching still finds the apps inside them.
The folders themselves (tiles, the open folder, the folder picker) are in
Launcher/GesturePackDrawerFolders.qml, loaded through a Loader: if that or the
GesturePack plugin fails to load, the drawer is stock apart from the menu.

Lomiri 0.5.0 has no long-press menu in the drawer yet (it opens the OpenStore
page), so this adds the one proposed upstream (Lomiri MR !381: Pin/Unpin
shortcut, View in OpenStore). Once Lomiri has that menu, only the folder parts
are added.
"""
import sys

PIN_A = """    // The app menu belongs to the open drawer: close it as soon as the drawer moves
    onFullyOpenChanged: {
        if (!fullyOpen) {
            appMenu.close();
        }
    }

"""

PIN_B = """    // Whether the app has a pinned icon in the launcher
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

"""

PIN_C = """        // Long-press menu of an app: pin or unpin it in the launcher, or see it in the OpenStore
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
                        divider.visible: storeItem.visible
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

"""


# The pin menu (Lomiri MR !381), for drawers that don't have it yet.
PIN_STEPS = [
    ("    onDragDistanceChanged: {\n", PIN_A, "before"),
    ("    function unFocusInput() {\n        searchField.focus = false;\n    }\n\n", PIN_B, "after"),
    ("        Component {\n            id: drawerDelegateComponent\n", PIN_C, "before"),
    ("""                onPressAndHold: {
                  if (model.appId.includes(".")) { // Open OpenStore page if app is a click
                    var splitAppId = model.appId.split("_");
                    Qt.openUrlExternally("https://open-store.io/app/" + model.appId.replace("_" + splitAppId[splitAppId.length-1],"") + "/");
                  }
                }
""", "                onPressAndHold: root.openAppMenu(drawerDelegate, model.appId)\n", "replace"),
]

FOLDER_STEPS = [
    # The grid shows folders first, then the apps outside them; while searching, the stock list.
    ("                model: sortProxyModel\n",
     """                // Gesture Pack: folders first (the stock list while searching)
                model: gesturePackFolders.item && gesturePackFolders.item.inUse && searchField.displayText === ""
                       ? gesturePackFolders.item.model : sortProxyModel
""", "replace"),
    # The folder layer, above the app menu.
    ("        Component {\n            id: drawerDelegateComponent\n",
     """        // Gesture Pack: folders. If this fails to load, the drawer is stock.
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

""", "before"),
    # A tap or press and hold on a folder opens it.
    ("                onClicked: root.applicationSelected(model.appId)\n"
     "                onPressAndHold: root.openAppMenu(drawerDelegate, model.appId)\n",
     """                onClicked: {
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
""", "replace"),
    # A folder tile shows up to four of its apps.
    ("                        sourceFillMode: LomiriShape.PreserveAspectCrop\n",
     """
                        // Gesture Pack: a folder shows up to four of its apps
                        Rectangle {
                            id: gesturePackFolderTile
                            anchors.fill: parent
                            visible: model.gesturePackFolder === true
                            radius: units.gu(1.2)
                            color: Qt.rgba(1, 1, 1, 0.22)
                            border.color: Qt.rgba(1, 1, 1, 0.35)
                            border.width: units.dp(1)
                            readonly property var icons: model.gesturePackFolder === true && model.gesturePackIcons ? model.gesturePackIcons.split("\\n") : []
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
""", "after"),
    # "Move to folder..." in the app's menu.
    ("                        divider.visible: storeItem.visible\n",
     "                        divider.visible: storeItem.visible || gesturePackFolderItem.visible\n", "replace"),
    ("                    ListItem {\n                        id: storeItem\n",
     """                    ListItem {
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

""", "before"),
]


def apply(text, steps):
    for anchor, new, how in steps:
        if text.count(anchor) != 1:
            sys.exit("Drawer.qml doesn't look like the one this was made for")
        if how == "before":
            text = text.replace(anchor, new + anchor)
        elif how == "after":
            text = text.replace(anchor, anchor + new)
        else:
            text = text.replace(anchor, new)
    return text


def main(stock, out):
    text = open(stock, "rb").read().decode()
    if "gesturePackFolders" in text:
        sys.exit("already patched")
    if "drawerAppMenu" not in text:
        text = apply(text, PIN_STEPS)
    text = apply(text, FOLDER_STEPS)
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print(f"wrote {out}")


if __name__ == "__main__":
    main(*sys.argv[1:3])
