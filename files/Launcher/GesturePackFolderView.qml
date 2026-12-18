/*
 * Lomiri Gestures & Shortcuts: an open folder in the app drawer.
 * Copyright (C) 2026 juujbyg. GPL-3.0, like Lomiri.
 *
 * Tap an app to open it. Press and hold one to take it out of the folder.
 * Tap the name (or the pencil) to rename the folder.
 */

import QtQuick 2.15
import Lomiri.Components 1.3

Rectangle {
    id: view
    objectName: "gesturePackFolderView"

    property Item folders: null
    property real maxHeight: units.gu(60)
    property string name: ""
    property string heldApp: ""     // the app whose "Take out" bar shows

    readonly property real cellWidth: units.gu(10)
    readonly property int columns: Math.max(3, Math.floor((width - units.gu(2)) / cellWidth))
    readonly property real cellHeight: units.gu(11)

    visible: false
    color: theme.palette.normal.background
    radius: units.dp(6)
    height: Math.min(maxHeight, content.height + units.gu(2))

    function open(folderName) {
        name = folderName;
        heldApp = "";
        nameField.visible = false;
        refresh();
        visible = true;
    }

    function close() {
        visible = false;
        heldApp = "";
        nameField.visible = false;
    }

    function refresh() {
        var ids = (folders && folders.contents[name]) || [];
        if (ids.length === 0) {
            close();
            return;
        }
        appsModel.clear();
        ids.forEach(function(id) {
            var i = folders.info[id] || { name: id, icon: "" };
            appsModel.append({ appId: id, name: i.name, icon: i.icon });
        });
        if (heldApp !== "" && ids.indexOf(heldApp) < 0) {
            heldApp = "";
        }
    }

    function finishRename() {
        if (nameField.visible) {
            name = folders.rename(name, nameField.text);
            nameField.visible = false;
        }
    }

    ListModel { id: appsModel }

    // Taps inside the box stay in it
    MouseArea {
        anchors.fill: parent
        onPressed: {
            view.finishRename();
            view.heldApp = "";
        }
    }

    Column {
        id: content
        x: units.gu(1)
        y: units.gu(1)
        width: parent.width - units.gu(2)
        spacing: units.gu(1)

        // The name, or a field to rename it
        Item {
            width: parent.width
            height: units.gu(5)

            AbstractButton {
                id: title
                objectName: "gesturePackFolderTitle"
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                height: parent.height
                visible: !nameField.visible
                onClicked: {
                    nameField.text = view.name;
                    nameField.visible = true;
                    nameField.forceActiveFocus();
                    nameField.selectAll();
                }

                Label {
                    anchors { left: parent.left; right: pencil.left; leftMargin: units.gu(1); rightMargin: units.gu(1)
                              verticalCenter: parent.verticalCenter }
                    text: view.name
                    textSize: Label.Large
                    elide: Text.ElideRight
                }

                Icon {
                    id: pencil
                    anchors { right: parent.right; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
                    width: units.gu(2.5)
                    height: width
                    name: "edit"
                    color: theme.palette.normal.backgroundText
                }
            }

            TextField {
                id: nameField
                objectName: "gesturePackFolderName"
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                visible: false
                maximumLength: view.folders ? view.folders.maxNameLength : 40
                inputMethodHints: Qt.ImhNoPredictiveText
                onAccepted: view.finishRename()
                Keys.onEscapePressed: visible = false
            }
        }

        GridView {
            id: grid
            objectName: "gesturePackFolderGrid"
            width: parent.width
            height: Math.min(Math.ceil(count / view.columns) * view.cellHeight,
                             view.maxHeight - units.gu(2) - units.gu(5) - bottomBar.height - 2 * content.spacing)
            cellWidth: Math.floor(width / view.columns)
            cellHeight: view.cellHeight
            interactive: contentHeight > height
            clip: interactive
            model: appsModel

            delegate: AbstractButton {
                id: appButton
                objectName: "gesturePackFolderItem_" + model.appId
                width: grid.cellWidth
                height: view.cellHeight

                onClicked: {
                    var id = model.appId;
                    view.folders.closeAll();
                    view.folders.drawer.applicationSelected(id);
                }
                onPressAndHold: {
                    Haptics.play();
                    view.heldApp = model.appId;
                }

                Column {
                    width: units.gu(9)
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: units.gu(1)

                    LomiriShape {
                        width: units.gu(6)
                        height: 7.5 / 8 * width
                        anchors.horizontalCenter: parent.horizontalCenter
                        radius: "medium"
                        borderSource: 'undefined'
                        source: Image {
                            asynchronous: true
                            sourceSize.width: units.gu(6)
                            source: model.icon
                        }
                        sourceFillMode: LomiriShape.PreserveAspectCrop
                        opacity: view.heldApp === "" || view.heldApp === model.appId ? 1 : 0.4
                    }

                    Label {
                        width: parent.width
                        text: model.name
                        horizontalAlignment: Text.AlignHCenter
                        fontSize: "small"
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }
            }
        }

        // "Take out" for a held app, otherwise "Remove folder"
        Item {
            id: bottomBar
            width: parent.width
            height: units.gu(5)

            Button {
                objectName: "gesturePackTakeOut"
                anchors.fill: parent
                visible: view.heldApp !== ""
                color: theme.palette.normal.positive
                text: i18n.tr("Take “%1” out of the folder").arg(view.folders ? view.folders.appName(view.heldApp) : "")
                onClicked: {
                    var id = view.heldApp;
                    view.heldApp = "";
                    view.folders.takeOut(id);
                }
            }

            Button {
                objectName: "gesturePackRemoveFolder"
                anchors.fill: parent
                visible: view.heldApp === ""
                text: i18n.tr("Remove folder (the apps stay)")
                onClicked: {
                    var n = view.name;
                    view.close();
                    view.folders.removeFolder(n);
                }
            }
        }
    }
}
