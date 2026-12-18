/*
 * Lomiri Gestures & Shortcuts: "Move to folder" for one app in the drawer.
 * Copyright (C) 2026 juujbyg. GPL-3.0, like Lomiri.
 *
 * Lists the folders (the app's own one ticked), "Not in a folder" when it's in
 * one, and a field for a new folder.
 */

import QtQuick 2.15
import Lomiri.Components 1.3

Rectangle {
    id: picker
    objectName: "gesturePackFolderPicker"

    property Item folders: null
    property real maxHeight: units.gu(60)
    property string appId: ""
    property string current: ""
    property var names: []

    visible: false
    color: theme.palette.normal.background
    radius: units.dp(6)
    height: Math.min(maxHeight, column.height)

    function open(id) {
        appId = id;
        current = folders.folderOf(id);
        names = folders.folderNames();
        newName.text = "";
        flick.contentY = 0;
        visible = true;
    }

    function close() {
        visible = false;
        newName.focus = false;
    }

    function choose(name) {
        var id = appId;
        close();
        folders.moveTo(id, name);
    }

    // Taps inside the box stay in it
    MouseArea {
        anchors.fill: parent
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: column.height
        interactive: contentHeight > height
        clip: interactive

        Column {
            id: column
            width: parent.width

            Label {
                x: units.gu(2)
                width: parent.width - units.gu(4)
                height: units.gu(6)
                verticalAlignment: Label.AlignVCenter
                text: i18n.tr("Move “%1” to").arg(picker.folders ? picker.folders.appName(picker.appId) : "")
                textSize: Label.Large
                elide: Text.ElideRight
            }

            Repeater {
                model: picker.names

                ListItem {
                    objectName: "gesturePackPick_" + modelData
                    height: units.gu(6)
                    onClicked: picker.choose(modelData)

                    Label {
                        anchors { left: parent.left; right: tick.left; leftMargin: units.gu(2); rightMargin: units.gu(1)
                                  verticalCenter: parent.verticalCenter }
                        text: modelData
                        elide: Text.ElideRight
                    }
                    Icon {
                        id: tick
                        anchors { right: parent.right; rightMargin: units.gu(2); verticalCenter: parent.verticalCenter }
                        width: units.gu(2.5)
                        height: width
                        name: "tick"
                        visible: modelData === picker.current
                        color: theme.palette.normal.positive
                    }
                }
            }

            ListItem {
                objectName: "gesturePackPickNone"
                height: visible ? units.gu(6) : 0
                visible: picker.current !== ""
                onClicked: {
                    var id = picker.appId;
                    picker.close();
                    picker.folders.takeOut(id);
                }

                Label {
                    anchors { fill: parent; leftMargin: units.gu(2); rightMargin: units.gu(2) }
                    verticalAlignment: Label.AlignVCenter
                    text: i18n.tr("Not in a folder")
                    elide: Text.ElideRight
                }
            }

            // A new folder
            Item {
                width: parent.width
                height: units.gu(7)

                TextField {
                    id: newName
                    objectName: "gesturePackNewFolder"
                    anchors { left: parent.left; right: addButton.left; leftMargin: units.gu(2); rightMargin: units.gu(1)
                              verticalCenter: parent.verticalCenter }
                    placeholderText: i18n.tr("New folder")
                    maximumLength: picker.folders ? picker.folders.maxNameLength : 40
                    inputMethodHints: Qt.ImhNoPredictiveText
                    onAccepted: if (addButton.enabled) picker.choose(text)
                }

                Button {
                    id: addButton
                    objectName: "gesturePackAddFolder"
                    anchors { right: parent.right; rightMargin: units.gu(2); verticalCenter: parent.verticalCenter }
                    width: units.gu(8)
                    text: i18n.tr("Add")
                    color: theme.palette.normal.positive
                    enabled: newName.text.trim() !== ""
                    onClicked: picker.choose(newName.text)
                }
            }
        }
    }
}
