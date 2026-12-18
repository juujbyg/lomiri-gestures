// Folders in the app drawer, without the shell: GesturePackDrawerFolders.qml
// with made-up apps. Run on the phone as the user, with a throwaway config
// folder (the plugin saves folders.json there) - see folders-test.sh.
// Prints PASS/FAIL lines and saves pictures of the open folder and the picker
// to $SHOTS.
import QtQuick 2.15
import QtQuick.Window 2.15
import Lomiri.Components 1.3
import GesturePack 1.0

Window {
    id: win
    width: 540
    height: 1080
    visible: true
    color: "#2c001e"

    property int failures: 0
    readonly property string shots: "/tmp/gpf-shots"

    function check(name, ok, detail) {
        if (!ok) {
            failures++;
        }
        console.info((ok ? "PASS " : "FAIL ") + name + (ok ? "" : "  " + (detail || "")));
    }

    function rowIds() {
        var out = [];
        var m = loader.item.model;
        for (var i = 0; i < m.count; ++i) {
            out.push(m.get(i).appId);
        }
        return out.join(",");
    }

    ListModel {
        id: appsModel
        ListElement { appId: "app.one_one"; name: "Alpha"; icon: "/usr/share/icons/suru/apps/scalable/calculator-app-symbolic.svg" }
        ListElement { appId: "app.two_two"; name: "Bravo"; icon: "/usr/share/icons/suru/apps/scalable/clock-app-symbolic.svg" }
        ListElement { appId: "app.three_three"; name: "Charlie"; icon: "/usr/share/icons/suru/apps/scalable/gallery-app-symbolic.svg" }
        ListElement { appId: "app.four_four"; name: "Delta"; icon: "/usr/share/icons/suru/apps/scalable/weather-app-symbolic.svg" }
        ListElement { appId: "app.five_five"; name: "Echo"; icon: "/usr/share/icons/suru/apps/scalable/music-app-symbolic.svg" }
        ListElement { appId: "app.six_six"; name: "Foxtrot"; icon: "/usr/share/icons/suru/apps/scalable/camera-app-symbolic.svg" }
    }

    // Stands in for AppDrawerProxyModel: same order as appsModel
    QtObject {
        id: order
        property string filterString: ""
        property int sortBy: 0
        property int count: appsModel.count
        function appId(i) { return appsModel.get(i).appId; }
    }

    Item {
        id: fakeDrawer
        property bool fullyOpen: true
        property string launched: ""
        signal applicationSelected(string appId)
        onApplicationSelected: launched = appId
    }

    Rectangle {
        id: stage
        anchors.fill: parent
        color: "#2c001e"

        Loader {
            id: loader
            anchors.fill: parent
            source: Qt.resolvedUrl("GesturePackDrawerFolders.qml")
            onLoaded: {
                item.drawer = fakeDrawer;
                item.apps = appsModel;
                item.order = order;
            }
        }
    }

    property int step: 0
    Timer {
        id: ticker
        interval: 300
        running: loader.status === Loader.Ready
        repeat: true
        onTriggered: win.next()
    }

    function next() {
        var f = loader.item;
        switch (step++) {
        case 0:
            check("starts with no folders", f.list.length === 0 && !f.inUse, JSON.stringify(f.list));
            check("grid lists every app", f.model.count === 6, rowIds());
            f.moveTo("app.two_two", "Games");
            f.moveTo("app.five_five", "  Games ");
            f.moveTo("app.three_three", "Tools");
            break;
        case 1:
            check("folders first, sorted, then the other apps", rowIds() ===
                  "gesturepack-folder:Games,gesturepack-folder:Tools,app.one_one,app.four_four,app.six_six", rowIds());
            check("in use", f.inUse);
            check("folder tile has its apps' icons", f.model.get(0).gesturePackFolder === true
                  && f.model.get(0).gesturePackIcons.split("\n").length === 2, f.model.get(0).gesturePackIcons);
            check("saved", JSON.stringify(JSON.parse(GesturePack.folders)) ===
                  '[{"name":"Games","apps":["app.two_two","app.five_five"]},{"name":"Tools","apps":["app.three_three"]}]',
                  GesturePack.folders);
            f.openFolder("Games");
            break;
        case 2:
            check("folder view open", f.busy);
            stage.grabToImage(function(r) { r.saveToFile(shots + "/folder-open.png"); });
            break;
        case 3:
            f.pickFolder("app.one_one");
            break;
        case 4:
            // grabToImage waits for the next frame, so nothing else changes in a picture's step
            stage.grabToImage(function(r) { r.saveToFile(shots + "/picker.png"); });
            break;
        case 5:
            f.pickFolder("app.two_two");
            break;
        case 6:
            stage.grabToImage(function(r) { r.saveToFile(shots + "/picker-in-folder.png"); });
            break;
        case 7:
            f.closeAll();
            check("closed", !f.busy);
            // Searching: the list isn't rebuilt (the drawer shows the stock list then)
            order.filterString = "x";
            f.moveTo("app.four_four", "Games");
            break;
        case 8:
            check("no rebuild while searching", rowIds().indexOf("app.four_four") >= 0, rowIds());
            order.filterString = "";
            break;
        case 9:
            check("rebuilt after the search", rowIds() ===
                  "gesturepack-folder:Games,gesturepack-folder:Tools,app.one_one,app.six_six", rowIds());
            check("rename into an existing name merges", f.rename("Tools", "Games") === "Games");
            break;
        case 10:
            check("merged", rowIds() === "gesturepack-folder:Games,app.one_one,app.six_six", rowIds());
            check("merged folder has 4 apps", f.contents["Games"].length === 4, JSON.stringify(f.contents));
            check("rename", f.rename("Games", "Play") === "Play");
            break;
        case 11:
            check("renamed", rowIds() === "gesturepack-folder:Play,app.one_one,app.six_six", rowIds());
            f.takeOut("app.two_two");
            // An app that's uninstalled leaves its folder's tile, and comes back if reinstalled
            appsModel.remove(4);   // Echo, app.five_five
            break;
        case 12:
            check("take out", rowIds() === "gesturepack-folder:Play,app.one_one,app.two_two,app.six_six", rowIds());
            check("uninstalled app hidden", f.contents["Play"].indexOf("app.five_five") < 0, JSON.stringify(f.contents));
            check("but kept in the file", GesturePack.folders.indexOf("app.five_five") >= 0, GesturePack.folders);
            f.openFolder("Play");
            fakeDrawer.fullyOpen = false;
            break;
        case 13:
            check("closing the drawer closes the folder", !f.busy);
            fakeDrawer.fullyOpen = true;
            GesturePack.drawerFolders = false;
            break;
        case 14:
            check("switch off: not in use", !f.inUse && !f.foldersOn);
            GesturePack.drawerFolders = true;
            f.removeFolder("Play");
            break;
        case 15:
            check("remove folder: apps back", rowIds() === "app.one_one,app.two_two,app.three_three,app.four_four,app.six_six", rowIds());
            check("remove folder: not in use", !f.inUse);
            // A broken file means no folders, not a broken drawer
            GesturePack.folders = '{"oops": [1, 2';
            break;
        case 16:
            check("broken file ignored", f.list.length === 0 && f.model.count === 5, JSON.stringify(f.list));
            GesturePack.folders = '[{"name": 5, "apps": []}, {"name": "A", "apps": ["x", 3, "x"]}, {"name": "A", "apps": ["y"]}]';
            break;
        case 17:
            check("odd entries dropped", JSON.stringify(f.list) === '[{"name":"A","apps":["x"]}]', JSON.stringify(f.list));
            console.info(failures === 0 ? "ALL PASSED" : failures + " FAILED");
            Qt.quit();
            break;
        }
    }
}
