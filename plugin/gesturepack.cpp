// GesturePack: lets the Lomiri shell press navigation keys in the focused app,
// and keeps the Gesture Pack's settings, reloading them when the file changes.
//
// The shell runs as the seat user, who may use /dev/uinput (udev "uaccess");
// confined apps may not. The virtual device only has the few keys it needs,
// so udev doesn't tag it ID_INPUT_KEYBOARD and Lomiri doesn't count it as a
// hardware keyboard (which would hide the on-screen keyboard).
//
// QML (with QML2_IMPORT_PATH set to the folder holding GesturePack/):
//   import GesturePack 1.0
//   GesturePack.back()            Alt+Left, the Back shortcut (StandardKey.Back)
//   GesturePack.apps()            Super+W, Lomiri's app spread
//   GesturePack.mode              "off", "button" (floating back button) or "bar" (Back, Home, Apps)
//   GesturePack.side              "left", "center" or "right"; position 0 (bottom) to 1 (top)
//   GesturePack.barScreenshot     the bar has a Screenshot button
//   GesturePack.gestures          three-finger gestures
//   GesturePack.swipeScreenshot   three fingers down takes a screenshot
//   GesturePack.lockButtons       camera and flashlight on the lock screen
//   GesturePack.doubleTapSleep    double tap the lock screen or the status bar to sleep
//   GesturePack.sleep()           presses the power key: the screen goes off and locks,
//                                 exactly as with the real button (repowerd handles it)
//   DoubleTapWatcher { active; onDoubleTapped }   sees double taps in its rectangle
//                                 without taking any input from the items below
//
//   GesturePack.drawerFolders     folders in the app drawer on or off
//   GesturePack.folders           the drawer's folders, as JSON text:
//                                 [{"name": "Games", "apps": ["<appId>", ...]}, ...]
//
// Settings live in ~/.config/lomiri-gesture-pack/settings.conf ([General]),
// the folders in folders.json next to it.

#include <QDir>
#include <QFileSystemWatcher>
#include <QLineF>
#include <QPointer>
#include <QSaveFile>
#include <QQmlEngine>
#include <QQmlExtensionPlugin>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <QTouchEvent>
#include <QtQuick/QQuickItem>
#include <QtQuick/QQuickWindow>
#include <QtQml>

#include <fcntl.h>
#include <linux/uinput.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static const int KEYS[] = {KEY_LEFTALT, KEY_LEFT, KEY_LEFTMETA, KEY_W, KEY_ESC, KEY_POWER};
static const int SETTLE_MS = 1000;  // the compositor needs a moment to pick up a new device
static const int HOLD_MS = 30;      // time between pressing and releasing

class GesturePack : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY settingsChanged)
    Q_PROPERTY(QString side READ side WRITE setSide NOTIFY settingsChanged)
    Q_PROPERTY(qreal position READ position WRITE setPosition NOTIFY settingsChanged)
    Q_PROPERTY(bool barScreenshot READ barScreenshot WRITE setBarScreenshot NOTIFY settingsChanged)
    Q_PROPERTY(bool gestures READ gestures WRITE setGestures NOTIFY settingsChanged)
    Q_PROPERTY(bool swipeScreenshot READ swipeScreenshot WRITE setSwipeScreenshot NOTIFY settingsChanged)
    Q_PROPERTY(bool lockButtons READ lockButtons WRITE setLockButtons NOTIFY settingsChanged)
    Q_PROPERTY(bool doubleTapSleep READ doubleTapSleep WRITE setDoubleTapSleep NOTIFY settingsChanged)
    Q_PROPERTY(bool drawerFolders READ drawerFolders WRITE setDrawerFolders NOTIFY settingsChanged)
    Q_PROPERTY(QString folders READ folders WRITE setFolders NOTIFY foldersChanged)

public:
    explicit GesturePack(QObject *parent = nullptr) : QObject(parent)
    {
        m_dir = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/lomiri-gesture-pack";
        QDir().mkpath(m_dir);
        m_path = m_dir + "/settings.conf";
        m_foldersPath = m_dir + "/folders.json";
        load();
        m_folders = readFolders();
        // QSettings replaces the file when it saves, so watch the folder too.
        m_watcher.addPath(m_dir);
        if (QFile::exists(m_path)) m_watcher.addPath(m_path);
        connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &GesturePack::reload);
        connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, &GesturePack::reload);
        openDevice();
    }

    ~GesturePack() override
    {
        if (m_fd >= 0) {
            ioctl(m_fd, UI_DEV_DESTROY);
            close(m_fd);
        }
    }

    bool ready() const { return m_ready; }
    QString mode() const { return m_s.mode; }
    QString side() const { return m_s.side; }
    qreal position() const { return m_s.position; }
    bool barScreenshot() const { return m_s.barScreenshot; }
    bool gestures() const { return m_s.gestures; }
    bool swipeScreenshot() const { return m_s.swipeScreenshot; }
    bool lockButtons() const { return m_s.lockButtons; }
    bool doubleTapSleep() const { return m_s.doubleTapSleep; }
    bool drawerFolders() const { return m_s.drawerFolders; }
    QString folders() const { return m_folders; }

    void setMode(const QString &v) { Settings s = m_s; s.mode = cleanMode(v); apply(s); }
    void setSide(const QString &v) { Settings s = m_s; s.side = cleanSide(v); apply(s); }
    void setPosition(qreal v) { Settings s = m_s; s.position = qBound<qreal>(0.0, v, 1.0); apply(s); }
    void setBarScreenshot(bool v) { Settings s = m_s; s.barScreenshot = v; apply(s); }
    void setGestures(bool v) { Settings s = m_s; s.gestures = v; apply(s); }
    void setSwipeScreenshot(bool v) { Settings s = m_s; s.swipeScreenshot = v; apply(s); }
    void setLockButtons(bool v) { Settings s = m_s; s.lockButtons = v; apply(s); }
    void setDoubleTapSleep(bool v) { Settings s = m_s; s.doubleTapSleep = v; apply(s); }
    void setDrawerFolders(bool v) { Settings s = m_s; s.drawerFolders = v; apply(s); }
    void setFolders(const QString &v)
    {
        if (v == m_folders) return;
        QSaveFile f(m_foldersPath);
        if (!f.open(QIODevice::WriteOnly) || f.write(v.toUtf8()) < 0 || !f.commit()) {
            qWarning("GesturePack: cannot save %s", qPrintable(m_foldersPath));
            return;
        }
        m_folders = v;
        Q_EMIT foldersChanged();
    }

    Q_INVOKABLE bool back() { return combo({KEY_LEFTALT, KEY_LEFT}); }
    Q_INVOKABLE bool apps() { return combo({KEY_LEFTMETA, KEY_W}); }
    Q_INVOKABLE bool escape() { return combo({KEY_ESC}); }
    Q_INVOKABLE bool sleep() { return combo({KEY_POWER}); }

Q_SIGNALS:
    void readyChanged();
    void settingsChanged();
    void foldersChanged();

private:
    struct Settings {
        QString mode = "button";
        QString side = "right";
        qreal position = 0.0;
        bool barScreenshot = true;
        bool gestures = true;
        bool swipeScreenshot = true;
        bool lockButtons = true;
        bool doubleTapSleep = true;
        bool drawerFolders = true;
        bool operator==(const Settings &o) const
        {
            return mode == o.mode && side == o.side && qFuzzyCompare(position + 1, o.position + 1)
                && barScreenshot == o.barScreenshot && gestures == o.gestures
                && swipeScreenshot == o.swipeScreenshot && lockButtons == o.lockButtons
                && doubleTapSleep == o.doubleTapSleep && drawerFolders == o.drawerFolders;
        }
    };

    void openDevice()
    {
        m_fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
        if (m_fd < 0) {
            qWarning("GesturePack: cannot open /dev/uinput: %s", strerror(errno));
            return;
        }
        struct uinput_setup setup;
        memset(&setup, 0, sizeof setup);
        setup.id.bustype = BUS_VIRTUAL;
        setup.id.vendor = 0x1;
        setup.id.product = 0x4750;  // "GP"
        setup.id.version = 1;
        strncpy(setup.name, "gesture-pack-keys", UINPUT_MAX_NAME_SIZE - 1);
        bool ok = ioctl(m_fd, UI_SET_EVBIT, EV_KEY) == 0;
        for (int k : KEYS) ok = ok && ioctl(m_fd, UI_SET_KEYBIT, k) == 0;
        ok = ok && ioctl(m_fd, UI_DEV_SETUP, &setup) == 0 && ioctl(m_fd, UI_DEV_CREATE) == 0;
        if (!ok) {
            qWarning("GesturePack: cannot create the virtual key device: %s", strerror(errno));
            close(m_fd);
            m_fd = -1;
            return;
        }
        QTimer::singleShot(SETTLE_MS, this, [this]() { m_ready = true; Q_EMIT readyChanged(); });
    }

    bool emitKey(int code, int value)
    {
        struct input_event ev[2];
        memset(ev, 0, sizeof ev);
        ev[0].type = EV_KEY; ev[0].code = code; ev[0].value = value;
        ev[1].type = EV_SYN; ev[1].code = SYN_REPORT; ev[1].value = 0;
        return write(m_fd, ev, sizeof ev) == (ssize_t)sizeof ev;
    }

    bool combo(const QList<int> &keys)
    {
        if (!m_ready || m_busy) return false;
        bool ok = true;
        for (int k : keys) ok = emitKey(k, 1) && ok;
        m_busy = true;
        QTimer::singleShot(HOLD_MS, this, [this, keys]() {
            for (int i = keys.size() - 1; i >= 0; --i) emitKey(keys[i], 0);
            m_busy = false;
        });
        if (!ok) qWarning("GesturePack: writing a key failed: %s", strerror(errno));
        return ok;
    }

    static QString cleanMode(const QString &v)
    {
        return (v == "off" || v == "bar") ? v : QStringLiteral("button");
    }
    static QString cleanSide(const QString &v)
    {
        return (v == "left" || v == "center") ? v : QStringLiteral("right");
    }
    // Qt.labs.settings writes booleans as "true"/"false".
    static bool toBool(const QVariant &v, bool fallback)
    {
        if (!v.isValid()) return fallback;
        QString s = v.toString().trimmed().toLower();
        if (s == "true" || s == "1") return true;
        if (s == "false" || s == "0") return false;
        return fallback;
    }

    Settings read() const
    {
        QSettings q(m_path, QSettings::IniFormat);
        Settings s;
        s.mode = cleanMode(q.value("mode", s.mode).toString());
        s.side = cleanSide(q.value("side", s.side).toString());
        s.position = qBound<qreal>(0.0, q.value("position", 0.0).toReal(), 1.0);
        s.barScreenshot = toBool(q.value("barScreenshot"), s.barScreenshot);
        s.gestures = toBool(q.value("gestures"), s.gestures);
        s.swipeScreenshot = toBool(q.value("swipeScreenshot"), s.swipeScreenshot);
        s.lockButtons = toBool(q.value("lockButtons"), s.lockButtons);
        s.doubleTapSleep = toBool(q.value("doubleTapSleep"), s.doubleTapSleep);
        s.drawerFolders = toBool(q.value("drawerFolders"), s.drawerFolders);
        return s;
    }

    void load() { m_s = read(); }

    // Only the keys the shell itself changes (dragging, the hold menu) are written.
    void apply(const Settings &s)
    {
        if (s == m_s) return;
        {
            QSettings q(m_path, QSettings::IniFormat);
            if (s.mode != m_s.mode) q.setValue("mode", s.mode);
            if (s.side != m_s.side) q.setValue("side", s.side);
            if (!qFuzzyCompare(s.position + 1, m_s.position + 1)) q.setValue("position", s.position);
            if (s.barScreenshot != m_s.barScreenshot) q.setValue("barScreenshot", s.barScreenshot);
            if (s.gestures != m_s.gestures) q.setValue("gestures", s.gestures);
            if (s.swipeScreenshot != m_s.swipeScreenshot) q.setValue("swipeScreenshot", s.swipeScreenshot);
            if (s.lockButtons != m_s.lockButtons) q.setValue("lockButtons", s.lockButtons);
            if (s.doubleTapSleep != m_s.doubleTapSleep) q.setValue("doubleTapSleep", s.doubleTapSleep);
            if (s.drawerFolders != m_s.drawerFolders) q.setValue("drawerFolders", s.drawerFolders);
        }
        m_s = s;
        Q_EMIT settingsChanged();
    }

    void reload()
    {
        if (QFile::exists(m_path) && !m_watcher.files().contains(m_path)) m_watcher.addPath(m_path);
        Settings s = read();
        if (!(s == m_s)) { m_s = s; Q_EMIT settingsChanged(); }
        QString f = readFolders();
        if (f != m_folders) { m_folders = f; Q_EMIT foldersChanged(); }
    }

    // At most 256 KB; anything else (missing, unreadable, too big) is no folders.
    QString readFolders() const
    {
        QFile f(m_foldersPath);
        if (!f.open(QIODevice::ReadOnly) || f.size() > 256 * 1024) return QStringLiteral("[]");
        return QString::fromUtf8(f.readAll());
    }

    int m_fd = -1;
    bool m_ready = false;
    bool m_busy = false;
    Settings m_s;
    QString m_dir, m_path, m_foldersPath, m_folders;
    QFileSystemWatcher m_watcher;
};

// DoubleTapWatcher: emits doubleTapped() for two quick one-finger taps inside
// its own rectangle. It never takes part in input delivery: it accepts no
// touch or mouse events and only watches its window's events through an event
// filter that always lets them through. A TapHandler here (even with only a
// passive grab) stopped Lomiri's DragHandle, so the lock screen couldn't be
// swiped away.
class DoubleTapWatcher : public QQuickItem
{
    Q_OBJECT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)

public:
    explicit DoubleTapWatcher(QQuickItem *parent = nullptr) : QQuickItem(parent)
    {
        setAcceptedMouseButtons(Qt::NoButton);
        setAcceptTouchEvents(false);
        setFlag(ItemHasContents, false);
    }
    ~DoubleTapWatcher() override { watch(nullptr); }

    bool active() const { return m_active; }
    void setActive(bool v)
    {
        if (v == m_active) return;
        m_active = v;
        m_down = false;
        m_lastTap = -1;
        Q_EMIT activeChanged();
    }

    static const int SLOP_PX = 40;      // a touch that moves further is a drag
    static const int TAP_MS = 350;      // longest press that counts as a tap
    static const int GAP_MS = 400;      // longest wait between the two taps
    static const int NEAR_PX = 150;     // the second tap must land near the first

Q_SIGNALS:
    void activeChanged();
    void doubleTapped();

protected:
    void itemChange(ItemChange change, const ItemChangeData &data) override
    {
        if (change == ItemSceneChange) watch(data.window);
        QQuickItem::itemChange(change, data);
    }

    bool eventFilter(QObject *, QEvent *e) override
    {
        switch (e->type()) {
        case QEvent::TouchBegin:
        case QEvent::TouchUpdate:
        case QEvent::TouchEnd:
            touch(static_cast<QTouchEvent *>(e));
            break;
        case QEvent::TouchCancel:
            m_down = false;
            break;
        default:
            break;
        }
        return false;   // never consume anything
    }

private:
    void watch(QQuickWindow *w)
    {
        if (m_window) m_window->removeEventFilter(this);
        m_window = w;
        if (m_window) m_window->installEventFilter(this);
    }

    bool inside(const QPointF &scenePos) const
    {
        return m_active && isVisible() && isEnabled() && width() > 0 && height() > 0
            && contains(mapFromScene(scenePos));
    }

    void touch(QTouchEvent *e)
    {
        const auto &points = e->touchPoints();
        const qint64 t = qint64(e->timestamp());
        if (points.size() != 1) { m_down = false; m_lastTap = -1; return; }
        const QTouchEvent::TouchPoint &p = points.first();
        const QPointF pos = p.scenePos();
        if (p.state() == Qt::TouchPointPressed) {
            m_down = inside(pos);
            m_downPos = pos;
            m_downTime = t;
            return;
        }
        if (!m_down) return;
        if (QLineF(m_downPos, pos).length() > SLOP_PX) { m_down = false; m_lastTap = -1; return; }
        if (p.state() != Qt::TouchPointReleased) return;
        m_down = false;
        if (t - m_downTime > TAP_MS || !inside(pos)) { m_lastTap = -1; return; }
        if (m_lastTap >= 0 && m_downTime - m_lastTap <= GAP_MS
                && QLineF(m_lastPos, pos).length() <= NEAR_PX) {
            m_lastTap = -1;
            Q_EMIT doubleTapped();
            return;
        }
        m_lastTap = t;
        m_lastPos = pos;
    }

    QPointer<QQuickWindow> m_window;
    bool m_active = true;
    bool m_down = false;
    QPointF m_downPos, m_lastPos;
    qint64 m_downTime = 0, m_lastTap = -1;
};

class GesturePackPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID "org.qt-project.Qt.QQmlExtensionInterface/1.0")

public:
    void registerTypes(const char *uri) override
    {
        qmlRegisterSingletonType<GesturePack>(uri, 1, 0, "GesturePack",
            [](QQmlEngine *, QJSEngine *) -> QObject * { return new GesturePack; });
        qmlRegisterType<DoubleTapWatcher>(uri, 1, 0, "DoubleTapWatcher");
    }
};

#include "gesturepack.moc"
