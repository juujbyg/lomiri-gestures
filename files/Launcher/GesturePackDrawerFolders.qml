/*
 * Lomiri Gestures & Shortcuts: folders in the app drawer.
 * Copyright (C) 2026 juujbyg. GPL-3.0, like Lomiri.
 *
 * Loaded by the patched Launcher/Drawer.qml (see make-drawer.py). It gives the
 * drawer a list with the folders first and then the apps outside them, and it
 * draws the open folder and the "Move to folder" picker over the drawer.
 * The folders are saved by the GesturePack plugin in
 * ~/.config/lomiri-gesture-pack/layer.json:
 *     [{"name": "Games", "apps": ["<appId>", ...]}, ...]
 * An app is in one folder at most. A folder with no installed apps isn't shown,
 * and an empty folder is dropped.
 */

import QtQuick 2.15
import Lomiri.Components 1.3
import GesturePack 1.0

FocusScope {
    id: layer

    // Set by Drawer.qml once loaded
    property Item drawer: null
    property var apps: null     // AppDrawerModel: every app, for names and icons
    property var order: null    // the drawer's AppDrawerProxyModel: the order, and whether it's searching

    readonly property bool foldersOn: GesturePack.drawerFolders
    readonly property bool inUse: foldersOn && list.length > 0
    readonly property alias model: gridModel

    property var list: []           // the saved folders, cleaned
    property var contents: ({})     // folder name -> installed appIds, in drawer order
    property var info: ({})         // appId -> {name, icon}

    readonly property bool busy: folderView.visible || picker.visible

    readonly property string folderPrefix: "gesturepack-folder:"
    readonly property int maxNameLength: 40

    ListModel { id: gridModel }

    // One object per installed app, to read its name and icon
    Instantiator {
        id: appRows
        model: layer.apps
        delegate: QtObject {
            readonly property string appId: model.appId
            readonly property string name: model.name
            readonly property string icon: "" + model.icon
        }
        onObjectAdded: layer.rebuildLater()
        onObjectRemoved: layer.rebuildLater()
    }

    Connections {
        target: layer.order
        function onCountChanged() { layer.rebuildLater(); }
        function onFilterStringChanged() { layer.rebuildLater(); }
        function onSortByChanged() { layer.rebuildLater(); }
    }

    Connections {
        target: layer.apps
        function onDataChanged() { layer.rebuildLater(); }
    }

    Connections {
        target: GesturePack
        function onFoldersChanged() { layer.load(); }
    }

    Connections {
        target: layer.drawer
        function onFullyOpenChanged() {
            if (!layer.drawer.fullyOpen) {
                layer.closeAll();
            }
        }
    }

    Component.onCompleted: load()

    Keys.onEscapePressed: closeAll()

    // ---- The saved list -------------------------------------------------

    function cleanName(name) {
        return String(name).replace(/\s+/g, " ").trim().substring(0, maxNameLength);
    }

    // Anything odd in the file is dropped rather than trusted.
    function clean(raw) {
        var out = [];
        var names = {};
        var seen = {};
        if (!Array.isArray(raw)) {
            return out;
        }
        for (var i = 0; i < raw.length; ++i) {
            var f = raw[i];
            if (!f || typeof f.name !== "string" || !Array.isArray(f.apps)) {
                continue;
            }
            var name = cleanName(f.name);
            if (name === "" || names[name]) {
                continue;
            }
            var ids = [];
            for (var j = 0; j < f.apps.length; ++j) {
                var id = f.apps[j];
                if (typeof id === "string" && id !== "" && !seen[id]) {
                    seen[id] = true;
                    ids.push(id);
                }
            }
            if (ids.length > 0) {
                names[name] = true;
                out.push({ name: name, apps: ids });
            }
        }
        return out;
    }

    function load() {
        var parsed = [];
        try {
            parsed = JSON.parse(GesturePack.folders);
        } catch (e) {
            parsed = [];
        }
        list = clean(parsed);
        rebuildLater();
    }

    function save(newList) {
        list = clean(newList);
        GesturePack.folders = JSON.stringify(list);
        rebuildLater();
    }

    function copyList() {
        return list.map(function(f) { return { name: f.name, apps: f.apps.slice() }; });
    }

    function folderOf(appId) {
        for (var i = 0; i < list.length; ++i) {
            if (list[i].apps.indexOf(appId) >= 0) {
                return list[i].name;
            }
        }
        return "";
    }

    function folderNames() {
        return list.map(function(f) { return f.name; })
                   .sort(function(a, b) { return a.localeCompare(b); });
    }

    function appName(appId) {
        return info[appId] ? info[appId].name : appId;
    }

    // ---- Changes --------------------------------------------------------

    function moveTo(appId, name) {
        name = cleanName(name);
        if (name === "") {
            return;
        }
        var l = copyList();
        l.forEach(function(f) { f.apps = f.apps.filter(function(a) { return a !== appId; }); });
        var target = l.filter(function(f) { return f.name === name; })[0];
        if (!target) {
            target = { name: name, apps: [] };
            l.push(target);
        }
        target.apps.push(appId);
        save(l);
    }

    function takeOut(appId) {
        var l = copyList();
        l.forEach(function(f) { f.apps = f.apps.filter(function(a) { return a !== appId; }); });
        save(l);
    }

    // Renaming to an existing folder's name puts the two together.
    function rename(oldName, newName) {
        newName = cleanName(newName);
        if (newName === "" || newName === oldName) {
            return oldName;
        }
        var l = copyList();
        var from = l.filter(function(f) { return f.name === oldName; })[0];
        if (!from) {
            return oldName;
        }
        var into = l.filter(function(f) { return f.name === newName; })[0];
        if (into) {
            into.apps = into.apps.concat(from.apps);
            l = l.filter(function(f) { return f !== from; });
        } else {
            from.name = newName;
        }
        save(l);
        return newName;
    }

    // The apps go back to the drawer; nothing is uninstalled.
    function removeFolder(name) {
        save(copyList().filter(function(f) { return f.name !== name; }));
    }

    // ---- The drawer's list ----------------------------------------------

    function rebuildLater() {
        Qt.callLater(rebuild);
    }

    function rebuild() {
        if (!apps || !order || order.filterString !== "") {
            return;    // while searching the drawer shows the stock list
        }
        var newInfo = {};
        for (var i = 0; i < appRows.count; ++i) {
            var o = appRows.objectAt(i);
            if (o) {
                newInfo[o.appId] = { name: o.name, icon: o.icon };
            }
        }
        var folderFor = {};
        list.forEach(function(f) { f.apps.forEach(function(a) { folderFor[a] = f.name; }); });

        var newContents = {};
        var loose = [];
        for (i = 0; i < order.count; ++i) {
            var id = order.appId(i);
            if (!newInfo[id]) {
                continue;
            }
            var f = folderFor[id];
            if (f !== undefined) {
                (newContents[f] = newContents[f] || []).push(id);
            } else {
                loose.push(id);
            }
        }

        var rows = [];
        folderNames().forEach(function(name) {
            var ids = newContents[name];
            if (!ids) {
                return;
            }
            rows.push({
                appId: folderPrefix + name,
                name: name,
                icon: "",
                gesturePackFolder: true,
                gesturePackIcons: ids.slice(0, 4).map(function(a) { return newInfo[a].icon; }).join("\n")
            });
        });
        loose.forEach(function(id) {
            rows.push({
                appId: id,
                name: newInfo[id].name,
                icon: newInfo[id].icon,
                gesturePackFolder: false,
                gesturePackIcons: ""
            });
        });

        info = newInfo;
        contents = newContents;
        sync(gridModel, rows);

        if (folderView.visible) {
            folderView.refresh();
        }
    }

    // Changes the list in place, so the grid keeps its scroll position.
    function sync(target, rows) {
        for (var i = 0; i < rows.length; ++i) {
            var r = rows[i];
            if (i < target.count && target.get(i).appId === r.appId) {
                var cur = target.get(i);
                if (cur.name !== r.name || cur.icon !== r.icon || cur.gesturePackIcons !== r.gesturePackIcons) {
                    target.set(i, r);
                }
                continue;
            }
            var found = -1;
            for (var k = i + 1; k < target.count; ++k) {
                if (target.get(k).appId === r.appId) {
                    found = k;
                    break;
                }
            }
            if (found >= 0) {
                target.move(found, i, 1);
                target.set(i, r);
            } else {
                target.insert(i, r);
            }
        }
        if (target.count > rows.length) {
            target.remove(rows.length, target.count - rows.length);
        }
    }

    // ---- What Drawer.qml calls ------------------------------------------

    function openFolder(name) {
        picker.close();
        folderView.open(name);
        layer.forceActiveFocus();
    }

    function pickFolder(appId) {
        folderView.close();
        picker.open(appId);
        layer.forceActiveFocus();
    }

    function closeAll() {
        folderView.close();
        picker.close();
    }

    // ---- Layers ---------------------------------------------------------

    // Dims the drawer; tapping it closes what's open
    MouseArea {
        anchors.fill: parent
        enabled: layer.busy
        visible: enabled
        acceptedButtons: Qt.AllButtons
        onPressed: layer.closeAll()
        onWheel: wheel.accepted = true

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.45)
        }
    }

    GesturePackFolderView {
        id: folderView
        folders: layer
        anchors.centerIn: parent
        width: Math.min(parent.width - units.gu(2), units.gu(46))
        maxHeight: parent.height - units.gu(4)
    }

    GesturePackFolderPicker {
        id: picker
        folders: layer
        anchors.horizontalCenter: parent.horizontalCenter
        y: units.gu(6)
        width: Math.min(parent.width - units.gu(4), units.gu(36))
        maxHeight: parent.height - units.gu(8)
    }
}
