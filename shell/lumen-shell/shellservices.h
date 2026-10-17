// Shell-side system services: the freedesktop notification server that feeds
// the notification bar and panel, and the battery/clock status the bar shows.
//
// The notification server lives in the shell because the shell is the only
// thing that can draw over an app (CLAUDE.md: live tiles get their content
// from system data and freedesktop notifications, never from app developers).
#pragma once

#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QDBusContext>
#include <QStandardPaths>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include "launcher.h"
#include <QObject>
#include <QProcess>
#include <QStringList>
#include <QGuiApplication>
#include <QInputMethod>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QPointer>
#include <QSet>
#include <QQuickWindow>
#include <QTimer>
#include <QVariantMap>

#include <cstdlib>
#include <cstring>
#include <QWaylandCompositor>
#include <QWaylandCompositorExtension>
#include <QWaylandInputMethodControl>
#include <QWaylandSeat>
#include <QWaylandQuickItem>
#include <QWaylandSurface>
#include <QWaylandView>
#include <QtWaylandCompositor/private/qwaylandsurface_p.h>

// org.freedesktop.Notifications. Apps on the shell's private session bus call
// this; without it GTK apps log "The name org.freedesktop.Notifications was not
// provided by any .service files" and drop the notification on the floor.
class NotificationServer : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;

    // The spec's Notify(). Returns the id the app can use to replace or close.
    uint notify(const QString &appName, uint replacesId, const QString &appIcon,
                const QString &summary, const QString &body, const QStringList &actions,
                const QVariantMap &hints, int expireTimeout)
    {
        const uint id = replacesId ? replacesId : ++m_lastId;
        // "transient" notifications (progress bars and the like) are not for a
        // notification list; the spec says not to persist them.
        const bool transient = hints.value(QStringLiteral("transient")).toBool();
        emit received(id, appName, appIcon, summary, body,
                      hints.value(QStringLiteral("urgency"), 1).toInt(), transient,
                      expireTimeout, actions);
        return id;
    }

    // The shell's own notifications (it owns the name, so it may as well talk
    // to itself rather than spawn notify-send).
    Q_INVOKABLE uint post(const QString &appName, const QString &summary, const QString &body)
    {
        return notify(appName, 0, QString(), summary, body, {}, {}, 5000);
    }

    Q_INVOKABLE void close(uint id, int reason = 3)
    {
        emit closed(id, reason);
        emit NotificationClosed(id, reason);
    }

    Q_INVOKABLE void invokeAction(uint id, const QString &actionKey)
    {
        emit ActionInvoked(id, actionKey);
    }

signals:
    // to the shell's QML
    // `actions` is the spec's flat list: key, label, key, label...
    void received(uint id, const QString &appName, const QString &icon, const QString &summary,
                  const QString &body, int urgency, bool transient, int expireTimeout,
                  const QStringList &actions);
    void closed(uint id, int reason);
    // on the bus, as the spec requires
    void NotificationClosed(uint id, uint reason);
    void ActionInvoked(uint id, const QString &actionKey);

private:
    uint m_lastId = 0;
};

class NotificationAdaptor : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Notifications")
public:
    explicit NotificationAdaptor(NotificationServer *server)
        : QDBusAbstractAdaptor(server), m_server(server)
    {
        connect(server, &NotificationServer::NotificationClosed,
                this, &NotificationAdaptor::NotificationClosed);
        connect(server, &NotificationServer::ActionInvoked,
                this, &NotificationAdaptor::ActionInvoked);
    }

public slots:
    uint Notify(const QString &app_name, uint replaces_id, const QString &app_icon,
                const QString &summary, const QString &body, const QStringList &actions,
                const QVariantMap &hints, int expire_timeout)
    {
        return m_server->notify(app_name, replaces_id, app_icon, summary, body, actions, hints,
                                expire_timeout);
    }

    void CloseNotification(uint id) { m_server->close(id, 3); }

    QStringList GetCapabilities()
    {
        // Only what the shell really does. Claiming more makes apps send
        // markup we would render as literal text.
        return { QStringLiteral("body"), QStringLiteral("actions"), QStringLiteral("icon-static"),
                 QStringLiteral("persistence") };
    }

    QString GetServerInformation(QString &vendor, QString &version, QString &spec_version)
    {
        vendor = QStringLiteral("Lumen");
        version = QStringLiteral("0.1");
        spec_version = QStringLiteral("1.2");
        return QStringLiteral("lumen-shell");
    }

signals:
    void NotificationClosed(uint id, uint reason);
    void ActionInvoked(uint id, const QString &action_key);

private:
    NotificationServer *m_server;
};

// Battery and charger state for the status bar, straight from sysfs: there is
// no upower on the image and the phone's charger needs watching anyway (Lumen
// never negotiates USB-PD, so the input limit has to be raised by hand).
class SysStatus : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int battery MEMBER m_battery NOTIFY changed)
    Q_PROPERTY(bool charging MEMBER m_charging NOTIFY changed)
    Q_PROPERTY(bool wifi MEMBER m_wifi NOTIFY changed)          // associated
    Q_PROPERTY(int wifiSignal MEMBER m_wifiSignal NOTIFY changed) // 0..100
    Q_PROPERTY(QString networkName MEMBER m_networkName NOTIFY changed)
    Q_PROPERTY(bool bluetooth MEMBER m_bluetooth NOTIFY changed)  // adapter on
    Q_PROPERTY(bool radios MEMBER m_radios NOTIFY changed)        // Android container up
public:
    explicit SysStatus(QObject *parent = nullptr) : QObject(parent)
    {
        connect(&m_poll, &QTimer::timeout, this, &SysStatus::refresh);
        m_poll.start(8000);
        refresh();
    }

private slots:
    void refresh()
    {
        const int battery = read(QStringLiteral("/sys/class/power_supply/battery/capacity")).toInt();
        const QString status = read(QStringLiteral("/sys/class/power_supply/battery/status"));
        const bool charging = status.startsWith(QStringLiteral("Charging"))
                || status.startsWith(QStringLiteral("Full"));

        // Straight from sysfs again: NetworkManager and BlueZ are on D-Bus, but
        // the shell only needs "is it up and how strong", and polling two files
        // costs nothing next to a D-Bus round trip every few seconds.
        const bool wifi = read(QStringLiteral("/sys/class/net/wlan0/carrier")) == QLatin1String("1");
        const int signal = wifi ? wifiStrength() : 0;
        const QString network = wifi ? wifiSsid() : QString();
        const bool bluetooth = bluetoothEnabled();
        const bool radios = containerRunning();

        // Keep the charger input limit raised. Lumen never negotiates USB-PD,
        // so it sits at the 100 mA USB default and the phone discharges while
        // plugged in. lumen-charge.service sets it at boot, but it was back at
        // 100000 after a boot with the cable already in, so re-apply it here.
        if (read(QStringLiteral("/sys/class/power_supply/main-charger/current_max")).toInt()
            < 1500000) {
            QFile limit(QStringLiteral("/sys/class/power_supply/main-charger/current_max"));
            if (limit.open(QIODevice::WriteOnly | QIODevice::Text))
                limit.write("1500000");
        }

        if (battery == m_battery && charging == m_charging && wifi == m_wifi
            && signal == m_wifiSignal && bluetooth == m_bluetooth && radios == m_radios
            && network == m_networkName)
            return;
        m_networkName = network;
        m_radios = radios;
        m_battery = battery;
        m_charging = charging;
        m_wifi = wifi;
        m_wifiSignal = signal;
        m_bluetooth = bluetooth;
        emit changed();
    }

    // Signal strength comes from NetworkManager, not sysfs: this device's
    // Wi-Fi driver publishes nothing in /proc/net/wireless (the file has only
    // its headers), because the radio is driven through the Android HAL.
    static QString activeAccessPointPath()
    {
        QDBusInterface manager(QStringLiteral("org.freedesktop.NetworkManager"),
                               QStringLiteral("/org/freedesktop/NetworkManager"),
                               QStringLiteral("org.freedesktop.NetworkManager"),
                               QDBusConnection::systemBus());
        if (!manager.isValid())
            return {};
        const QDBusReply<QDBusObjectPath> device =
                manager.call(QStringLiteral("GetDeviceByIpIface"), QStringLiteral("wlan0"));
        if (!device.isValid())
            return {};
        QDBusInterface wireless(QStringLiteral("org.freedesktop.NetworkManager"),
                                device.value().path(),
                                QStringLiteral("org.freedesktop.NetworkManager.Device.Wireless"),
                                QDBusConnection::systemBus());
        const QString path = wireless.property("ActiveAccessPoint").value<QDBusObjectPath>().path();
        return (path.isEmpty() || path == QLatin1String("/")) ? QString() : path;
    }

    static int wifiStrength()
    {
        QDBusInterface manager(QStringLiteral("org.freedesktop.NetworkManager"),
                               QStringLiteral("/org/freedesktop/NetworkManager"),
                               QStringLiteral("org.freedesktop.NetworkManager"),
                               QDBusConnection::systemBus());
        if (!manager.isValid())
            return 0;
        const QDBusReply<QDBusObjectPath> device =
                manager.call(QStringLiteral("GetDeviceByIpIface"), QStringLiteral("wlan0"));
        if (!device.isValid())
            return 0;
        QDBusInterface wireless(QStringLiteral("org.freedesktop.NetworkManager"),
                                device.value().path(),
                                QStringLiteral("org.freedesktop.NetworkManager.Device.Wireless"),
                                QDBusConnection::systemBus());
        const QString accessPoint =
                wireless.property("ActiveAccessPoint").value<QDBusObjectPath>().path();
        if (accessPoint.isEmpty() || accessPoint == QLatin1String("/"))
            return 0;
        QDBusInterface ap(QStringLiteral("org.freedesktop.NetworkManager"), accessPoint,
                          QStringLiteral("org.freedesktop.NetworkManager.AccessPoint"),
                          QDBusConnection::systemBus());
        return qBound(0, ap.property("Strength").toInt(), 100);
    }

    // Is the Android container up?
    //
    // Not the cgroup: it outlives a stop, and so do seven core services --
    // lxc-stop -k cannot reap them without a pid namespace, which this port
    // cannot have (DECISIONS 022). The container's own init does exit, so that
    // is the honest marker.
    static bool containerRunning()
    {
        const QDir proc(QStringLiteral("/proc"));
        const QStringList pids = proc.entryList(QStringList() << QStringLiteral("[0-9]*"),
                                                QDir::Dirs | QDir::NoDotAndDotDot);
        for (const QString &pid : pids) {
            if (read(QStringLiteral("/proc/") + pid + QStringLiteral("/comm"))
                != QLatin1String("init"))
                continue;
            QFile cmdline(QStringLiteral("/proc/") + pid + QStringLiteral("/cmdline"));
            if (!cmdline.open(QIODevice::ReadOnly))
                continue;
            if (cmdline.readAll().startsWith("/system/bin/init"))
                return true;
        }
        return false;
    }

    // The SSID, for the status bar's network module. NetworkManager keeps it
    // on the access point as a byte array, not a string.
    static QString wifiSsid()
    {
        const QString accessPoint = activeAccessPointPath();
        if (accessPoint.isEmpty())
            return {};
        QDBusInterface ap(QStringLiteral("org.freedesktop.NetworkManager"), accessPoint,
                          QStringLiteral("org.freedesktop.NetworkManager.AccessPoint"),
                          QDBusConnection::systemBus());
        return QString::fromUtf8(ap.property("Ssid").toByteArray());
    }

    // There is no Bluetooth adapter on this image yet: /sys/class/bluetooth is
    // empty, because the radio needs the Android HAL bridged to BlueZ
    // (bluebinder). Ask BlueZ, so the indicator appears by itself once that
    // works instead of showing an icon for a radio that is not there.
    static bool bluetoothEnabled()
    {
        QDBusInterface adapter(QStringLiteral("org.bluez"), QStringLiteral("/org/bluez/hci0"),
                               QStringLiteral("org.bluez.Adapter1"), QDBusConnection::systemBus());
        if (!adapter.isValid())
            return false;
        return adapter.property("Powered").toBool();
    }

signals:
    void changed();

private:
    static QString read(const QString &path)
    {
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
            return {};
        return QString::fromUtf8(f.readLine()).trimmed();
    }

    QTimer m_poll;
    int m_battery = -1;
    bool m_charging = false;
    bool m_wifi = false;
    int m_wifiSignal = 0;
    bool m_bluetooth = false;
    bool m_radios = false;
    QString m_networkName;
};

// Tells the shell when a client wants a keyboard.
//
// Qt's compositor implements zwp_text_input_v3 but does not wire it into its
// own input method: QWaylandInputMethodControl (what QWaylandQuickItem and Qt
// Virtual Keyboard follow) is driven by text-input v2 only, and its `enabled`
// stays false forever while a GTK app -- which speaks v3 and nothing else --
// asks for input. Measured on device: focus arrives, enabled stays 0.
//
// QWaylandTextInputV3 does emit surfaceEnabled/surfaceDisabled, but none of
// its symbols are exported from libQt6WaylandCompositor, so the object is
// found among the compositor's children by class name and connected through
// the meta-object. Qt creates it lazily, on the client's first
// get_text_input, hence the retry.
//
// The shell draws its own keyboard (Keyboard.qml) and types by synthesising
// key events on the seat, so nothing depends on Qt's input-method path.
class InputMethodBridge : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool wantsInput READ wantsInput NOTIFY wantsInputChanged)
public:
    using QObject::QObject;

    bool wantsInput() const { return m_wantsInput; }

    Q_INVOKABLE void attach(QObject *compositorObject)
    {
        m_compositor = qobject_cast<QWaylandCompositor *>(compositorObject);
        if (!m_compositor) {
            qWarning("lumen: input-method bridge got no compositor");
            return;
        }
        if (m_compositor->defaultSeat()) {
            connect(m_compositor->defaultSeat(), &QWaylandSeat::keyboardFocusChanged, this,
                    [this](QWaylandSurface *focus, QWaylandSurface *) {
                        m_focus = focus;
                        m_dismissed = false;   // a new window gets a fresh chance
                        update();
                    });
            m_focus = m_compositor->defaultSeat()->keyboardFocus();
        }
        connect(&m_find, &QTimer::timeout, this, &InputMethodBridge::findTextInput);
        m_find.start(1000);
        findTextInput();
    }

signals:
    void wantsInputChanged();

private slots:
    void findTextInput()
    {
        if (m_textInput)
            return;
        ++m_tries;
        // A Qt compositor extension has no QObject parent -- it is held in its
        // container's extension list (QWaylandCompositorExtension's constructor
        // only records extension_container), so findChildren() can never see
        // it. The per-seat text input lives on the seat, and Qt creates it only
        // when a client first calls get_text_input, hence the retry.
        QObjectList candidates;
        if (m_compositor->defaultSeat()) {
            for (QWaylandCompositorExtension *ext : m_compositor->defaultSeat()->extensions())
                candidates << ext;
        }
        for (QWaylandCompositorExtension *ext : m_compositor->extensions())
            candidates << ext;

        for (QObject *child : candidates) {
            const char *name = child->metaObject()->className();
            if (qstrcmp(name, "QWaylandTextInputV3") != 0)
                continue;
            m_textInput = child;
            connect(child, SIGNAL(surfaceEnabled(QWaylandSurface *)),
                    this, SLOT(onSurfaceEnabled(QWaylandSurface *)));
            connect(child, SIGNAL(surfaceDisabled(QWaylandSurface *)),
                    this, SLOT(onSurfaceDisabled(QWaylandSurface *)));
            connect(child, &QObject::destroyed, this, [this] { m_textInput = nullptr; });
            qWarning("lumen: text-input v3 hooked, keyboard will follow text fields");
            m_find.stop();
            return;
        }
    }

    // text-input state is per surface. Settings enables input for its search
    // entry while it is starting, so without this the keyboard came up over
    // every app and stayed there.
    void onSurfaceEnabled(QWaylandSurface *surface)
    {
        if (!surface)
            return;
        if (!m_enabled.contains(surface)) {
            // a client that dies never sends disable, so forget it when it goes
            connect(surface, &QObject::destroyed, this, [this, surface] {
                m_enabled.remove(surface);
                update();
            });
        }
        m_enabled.insert(surface);
        m_dismissed = false;
        update();
    }

    void onSurfaceDisabled(QWaylandSurface *surface)
    {
        m_enabled.remove(surface);
        update();
    }

public:
    // The keyboard's own dismiss key: stays down until the client asks again
    // or the focused window changes.
    Q_INVOKABLE void dismiss()
    {
        m_dismissed = true;
        update();
    }

private:
    void update()
    {
        setWantsInput(!m_dismissed && m_focus && m_enabled.contains(m_focus.data()));
    }

    void setWantsInput(bool wants)
    {
        if (wants == m_wantsInput)
            return;
        m_wantsInput = wants;
        emit wantsInputChanged();
    }

    QWaylandCompositor *m_compositor = nullptr;
    QObject *m_textInput = nullptr;
    QSet<QWaylandSurface *> m_enabled;   // surfaces that asked for input
    QPointer<QWaylandSurface> m_focus;
    bool m_dismissed = false;
    QTimer m_find;
    int m_tries = 0;
    bool m_wantsInput = false;
};

// The power key and the panel's backlight.
//
// Nothing else on the image handles the power key: there is no logind seat
// session for the shell and phosh's own handler never saw it either (the key
// did not reach phoc, which is why the screen could not be woken under phosh).
// The shell is the compositor, so it takes the key itself, through an
// application-wide event filter rather than QML focus -- whatever is focused,
// the power key must work.
class PowerManager : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool screenOn READ screenOn NOTIFY screenOnChanged)
    Q_PROPERTY(int brightness MEMBER m_brightness NOTIFY brightnessChanged)
    // The panel's backlight runs 64..4095; the UI shows percentages.
    Q_PROPERTY(int brightnessMin READ brightnessMin CONSTANT)
    Q_PROPERTY(int brightnessMax READ brightnessMax CONSTANT)
    Q_PROPERTY(int idleSeconds MEMBER m_idleSeconds NOTIFY screenOnChanged)
public:
    explicit PowerManager(QObject *parent = nullptr) : QObject(parent)
    {
        if (qGuiApp)
            qGuiApp->installEventFilter(this);
        m_longPress.setSingleShot(true);
        connect(&m_longPress, &QTimer::timeout, this, &PowerManager::powerKeyHeld);

        // Nothing else on this image turns the screen off: there is no logind
        // session, no idle daemon, and the kernel has never suspended once
        // (suspend_stats success=0). Left alone the panel stays lit at full
        // brightness for ever -- measured at 5 hours on, and a full battery
        // flat by morning. The shell is the only thing that can do it.
        // Assert the backlight at startup. The shell assumes the screen is
        // on, so if it restarts while the panel happens to be blanked (a
        // crash, or a developer restarting it over SSH) the phone stays dark
        // and the power key only toggles state that was already wrong.
        write(QStringLiteral("/sys/class/backlight/panel0-backlight/bl_power"),
              QStringLiteral("0"));
        write(QStringLiteral("/sys/class/backlight/panel0-backlight/brightness"),
              QString::number(m_brightness));

        m_idle.setSingleShot(true);
        connect(&m_idle, &QTimer::timeout, this, [this] {
            if (m_screenOn)
                emit idleTimeout();
        });
        m_idle.start(m_idleSeconds * 1000);
    }

    bool screenOn() const { return m_screenOn; }

    Q_INVOKABLE void setScreenOn(bool on)
    {
        if (on == m_screenOn)
            return;
        m_screenOn = on;
        // bl_power is the framebuffer blank state (0 = unblank, 4 =
        // FB_BLANK_POWERDOWN); brightness alone leaves the panel lit at 0.
        write(QStringLiteral("/sys/class/backlight/panel0-backlight/bl_power"),
              on ? QStringLiteral("0") : QStringLiteral("4"));
        write(QStringLiteral("/sys/class/backlight/panel0-backlight/brightness"),
              on ? QString::number(m_brightness) : QStringLiteral("0"));
        // Self-refresh is disabled while we render, because it blanks the panel
        // mid-session (DECISIONS 027). With the screen off there is nothing to
        // blank, so let the DPU sleep instead of burning power all night.
        write(QStringLiteral("/sys/devices/platform/1c300000.drmdecon/hibernation"),
              on ? QStringLiteral("0") : QStringLiteral("1"));
        if (on)
            noteActivity();
        emit screenOnChanged();
    }

    // Something is playing, or the user asked: do not blank.
    Q_INVOKABLE void keepAwake(bool on)
    {
        m_inhibited = on;
        if (on)
            m_idle.stop();
        else
            m_idle.start(m_idleSeconds * 1000);
    }

    Q_INVOKABLE void noteActivity()
    {
        if (!m_inhibited && m_screenOn)
            m_idle.start(m_idleSeconds * 1000);
    }

    // 0..4095, what the panel's backlight takes.
    int brightnessMin() const { return 64; }
    int brightnessMax() const { return 4095; }

    Q_INVOKABLE void setBrightness(int value)
    {
        m_brightness = qBound(64, value, 4095);
        if (m_screenOn)
            write(QStringLiteral("/sys/class/backlight/panel0-backlight/brightness"),
                  QString::number(m_brightness));
        emit brightnessChanged();
    }

signals:
    void screenOnChanged();
    void wakeRequested();   // double tap while the screen is off
    void powerKeyPressed();
    void powerKeyHeld();
    void volumeKeyPressed(int delta);   // +1 up, -1 down
    void idleTimeout();
    void brightnessChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override
    {
        // Blanking is the backlight and the DPU, not the touch controller: the
        // panel keeps digitising and Qt keeps delivering while the screen is
        // "off", so without this every pocket touch lands on whatever is under
        // the lock screen. Swallow them, and read the one gesture that means
        // wake: two taps in the same place in quick succession. There is no
        // firmware double-tap-to-wake to enable -- doing it here costs nothing
        // because the touchscreen was never asleep.
        if (!m_screenOn && isPointerEvent(event)) {
            if (event->type() == QEvent::MouseButtonPress || event->type() == QEvent::TouchBegin) {
                // One finger tap only: Qt also synthesises a mouse press from
                // each touch, and counting both would make every single tap a
                // double one.
                if (event->type() == QEvent::MouseButtonPress
                    && static_cast<QMouseEvent *>(event)->source() != Qt::MouseEventNotSynthesized) {
                    return true;
                }
                const QPointF at = firstPoint(event);
                const qint64 now = QDateTime::currentMSecsSinceEpoch();
                if (now - m_lastTapMs <= 400
                    && (at - m_lastTapAt).manhattanLength() <= 60) {
                    m_lastTapMs = 0;
                    emit wakeRequested();
                } else {
                    m_lastTapMs = now;
                    m_lastTapAt = at;
                }
            }
            return true;
        }

        switch (event->type()) {
        case QEvent::KeyPress:
        case QEvent::MouseButtonPress:
        case QEvent::MouseMove:
        case QEvent::TouchBegin:
        case QEvent::TouchUpdate:
        case QEvent::Wheel:
            noteActivity();
            break;
        default:
            break;
        }

        if (event->type() == QEvent::KeyPress || event->type() == QEvent::KeyRelease) {
            auto *key = static_cast<QKeyEvent *>(event);
            if (isPowerKey(key->key())) {
                if (key->isAutoRepeat())
                    return true;   // held down: the timer decides, not repeats
                if (event->type() == QEvent::KeyPress) {
                    m_longPress.start(700);
                } else {
                    const bool wasLong = !m_longPress.isActive();
                    m_longPress.stop();
                    if (!wasLong)
                        emit powerKeyPressed();   // short press: screen on/off
                }
                return true;   // never pass the power key to an app
            }

            // Volume keys are the shell's too: a phone's volume is a system
            // control, not something the focused app gets to see.
            if (key->key() == Qt::Key_VolumeUp || key->key() == Qt::Key_VolumeDown) {
                if (event->type() == QEvent::KeyPress)
                    emit volumeKeyPressed(key->key() == Qt::Key_VolumeUp ? 1 : -1);
                return true;
            }
        }
        return QObject::eventFilter(watched, event);
    }

private:
    static bool isPointerEvent(QEvent *event)
    {
        switch (event->type()) {
        case QEvent::MouseButtonPress:
        case QEvent::MouseButtonRelease:
        case QEvent::MouseButtonDblClick:
        case QEvent::MouseMove:
        case QEvent::TouchBegin:
        case QEvent::TouchUpdate:
        case QEvent::TouchEnd:
        case QEvent::TouchCancel:
        case QEvent::Wheel:
            return true;
        default:
            return false;
        }
    }

    static QPointF firstPoint(QEvent *event)
    {
        auto *pointer = static_cast<QPointerEvent *>(event);
        return pointer->pointCount() > 0 ? pointer->points().first().scenePosition()
                                         : QPointF();
    }

    static bool isPowerKey(int key)
    {
        return key == Qt::Key_PowerOff || key == Qt::Key_PowerDown || key == Qt::Key_Standby
                || key == Qt::Key_Sleep;
    }

    static void write(const QString &path, const QString &value)
    {
        QFile f(path);
        if (f.open(QIODevice::WriteOnly | QIODevice::Text))
            f.write(value.toUtf8());
    }

    QTimer m_longPress;
    QTimer m_idle;
    int m_idleSeconds = 90;
    int m_brightness = 4095;
    bool m_inhibited = false;
    bool m_screenOn = true;
    qint64 m_lastTapMs = 0;
    QPointF m_lastTapAt;
};

// Unlocking checks the account password through PAM, so the lock screen has no
// secret of its own to store and the PIN is whatever the user's password is
// (docs/SECURITY.md). Without PAM at build time the shell refuses to lock
// rather than pretend to: a lock that cannot authenticate is worse than none.
class Authenticator : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
public:
    using QObject::QObject;

#ifdef LUMEN_HAVE_PAM
    bool available() const { return true; }
    Q_INVOKABLE bool check(const QString &user, const QString &secret);
#else
    bool available() const { return false; }
    Q_INVOKABLE bool check(const QString &, const QString &) { return false; }
#endif
};

#ifdef LUMEN_HAVE_PAM
#include <security/pam_appl.h>

namespace {
int lumenPamConv(int count, const struct pam_message **messages, struct pam_response **responses,
                 void *secret)
{
    auto *replies = static_cast<struct pam_response *>(calloc(count, sizeof(struct pam_response)));
    if (!replies)
        return PAM_BUF_ERR;
    for (int i = 0; i < count; ++i) {
        // Only answer the password prompts; anything else gets an empty reply.
        if (messages[i]->msg_style == PAM_PROMPT_ECHO_OFF
            || messages[i]->msg_style == PAM_PROMPT_ECHO_ON)
            replies[i].resp = strdup(static_cast<const char *>(secret));
    }
    *responses = replies;
    return PAM_SUCCESS;
}
}

inline bool Authenticator::check(const QString &user, const QString &secret)
{
    const QByteArray pass = secret.toUtf8();
    struct pam_conv conv = { lumenPamConv, const_cast<char *>(pass.constData()) };
    pam_handle_t *pamh = nullptr;
    if (pam_start("login", user.toUtf8().constData(), &conv, &pamh) != PAM_SUCCESS)
        return false;
    const int result = pam_authenticate(pamh, 0);
    pam_end(pamh, result);
    return result == PAM_SUCCESS;
}
#endif

// Lets a wl_surface take a new role after its xdg_surface is destroyed.
//
// Qt's compositor sets QWaylandSurfacePrivate::role when an xdg_surface gains
// a role and never clears it -- QWaylandXdgPopupPrivate::xdg_popup_destroy is
// a stub that only prints "Not implemented". GTK reuses one wl_surface for
// successive popovers, menus and its touch text handles, so the next
// get_xdg_surface on that surface is refused:
//
//   wl_display.error(xdg_wm_base@16, 0, "wl_surface@28, already has role xdg_popup")
//
// and the client is killed with "Error 71 (Protocol error)". Reproduced
// deterministically with a GTK popover popped up and down (DECISIONS 034).
// wlroots and mutter both tie the role to the role object's lifetime, which is
// what this restores. It needs one private member, so the shell pins Qt's
// version (qt6-wayland-private-dev must match libqt6waylandcompositor6).
class SurfaceRoleFix : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;

    // Called from QML for every xdg_surface that gains a role.
    Q_INVOKABLE void watch(QObject *xdgSurfaceObject)
    {
        if (!xdgSurfaceObject)
            return;
        // Read the surface now: at destroyed() time the xdg_surface is already
        // half gone and its properties are not safe to touch.
        auto *surface = xdgSurfaceObject->property("surface").value<QWaylandSurface *>();
        if (!surface)
            return;
        QPointer<QWaylandSurface> guard(surface);
        connect(xdgSurfaceObject, &QObject::destroyed, this, [guard] {
            if (guard)
                QWaylandSurfacePrivate::get(guard)->role = nullptr;
        });
    }
};

// Screenshots on demand, so the phone's screen can be inspected from a laptop
// over SSH instead of described by hand. Writing /tmp/lumen-shot-request makes
// the shell save /tmp/lumen-shot.png (the compositor's own frame, so it
// includes every client surface).
//
// This is a development aid on privileged code: it grabs whatever is on
// screen, including the lock screen and any app, so it must not ship enabled
// (docs/SECURITY.md -- screen capture belongs behind a portal with consent).
// It only runs when LUMEN_SPIKE_SHOT_WATCH is set.
class ScreenGrabber : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;

    Q_INVOKABLE void attach(QObject *windowObject)
    {
        m_window = qobject_cast<QQuickWindow *>(windowObject);
        if (!m_window || qEnvironmentVariableIsEmpty("LUMEN_SPIKE_SHOT_WATCH"))
            return;
        connect(&m_poll, &QTimer::timeout, this, &ScreenGrabber::maybeGrab);
        m_poll.start(700);
        qWarning("lumen: screenshot watch on (touch /tmp/lumen-shot-request)");
    }

    // The control panel's camera button. Saves where the owner will find it:
    // the phone user's Pictures, not root's, since the shell runs as a system
    // service. Returns the path, or an empty string if it could not be saved.
    Q_INVOKABLE QString grab()
    {
        if (!m_window)
            return {};
        const QImage frame = m_window->grabWindow();
        if (frame.isNull()) {
            qWarning("lumen: grabWindow() returned nothing");
            return {};
        }

        QString dir = QStringLiteral("/home/droidian/Pictures/Screenshots");
        if (!QDir(QStringLiteral("/home/droidian")).exists())
            dir = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
        QDir().mkpath(dir);

        const QString path = dir + QStringLiteral("/lumen-")
            + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-hhmmss"))
            + QStringLiteral(".png");
        if (!frame.save(path)) {
            qWarning("lumen: could not save %s", qPrintable(path));
            return {};
        }
        qWarning("lumen: saved %s (%dx%d)", qPrintable(path), frame.width(), frame.height());
        return path;
    }

private slots:
    void maybeGrab()
    {
        const QString request = QStringLiteral("/tmp/lumen-shot-request");
        if (!QFile::exists(request))
            return;
        QFile::remove(request);
        const QImage frame = m_window->grabWindow();
        if (frame.isNull()) {
            qWarning("lumen: grabWindow() returned nothing");
            return;
        }
        const QString path = QStringLiteral("/tmp/lumen-shot.png");
        if (frame.save(path))
            qWarning("lumen: saved %s (%dx%d)", qPrintable(path), frame.width(), frame.height());
        else
            qWarning("lumen: could not save %s", qPrintable(path));
    }

private:
    QQuickWindow *m_window = nullptr;
    QTimer m_poll;
};

// Makes clients that ignore wl_touch usable with a finger.
//
// Firefox gets a complete, correctly placed touch sequence from us -- verified
// on device: down/motion/up each followed by frame, at the logical coordinates
// of the thing being tapped -- and does nothing with it, while a pointer click
// at the same spot works. Rather than leave the browser unusable, the shell
// translates touch for quirked clients the way a touchpad does: a tap becomes
// a pointer click, a drag becomes scroll-wheel events.
//
// The mouse senders on QWaylandSeat are public but not Q_INVOKABLE, and
// QWaylandQuickItem::view() is not a QML property, hence this bridge.
class PointerFromTouch : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;

    Q_INVOKABLE void tap(QObject *itemObject, const QPointF &position)
    {
        QWaylandQuickItem *item = itemFor(itemObject);
        QWaylandSeat *seat = seatFor(item);
        if (!seat)
            return;
        seat->sendMouseMoveEvent(item->view(), position);
        seat->sendMousePressEvent(Qt::LeftButton);
        seat->sendMouseReleaseEvent(Qt::LeftButton);
    }

    Q_INVOKABLE void scroll(QObject *itemObject, const QPointF &position, int pixels)
    {
        QWaylandQuickItem *item = itemFor(itemObject);
        QWaylandSeat *seat = seatFor(item);
        if (!seat || pixels == 0)
            return;
        seat->sendMouseMoveEvent(item->view(), position);
        // A wheel notch is 120 eighths-of-a-degree; a finger drag is in
        // pixels, and dragging the content up must scroll down.
        seat->sendMouseWheelEvent(Qt::Vertical, pixels * 4);
    }

private:
    static QWaylandQuickItem *itemFor(QObject *object)
    {
        return qobject_cast<QWaylandQuickItem *>(object);
    }

    static QWaylandSeat *seatFor(QWaylandQuickItem *item)
    {
        if (!item || !item->view() || !item->compositor())
            return nullptr;
        return item->compositor()->defaultSeat();
    }
};

// Look: which of the three themes is in use, and the wallpaper picture.
//
// The theme lives in a file rather than GSettings because the shell has no
// schema of its own yet (Main.qml's note about org.lumenos.shell), and a file
// is also what the nested laptop session can poke while UI work is going on:
// writing a theme id into /tmp/lumen-theme still switches the shell live.
// LUMEN_THEME is only the default for a phone that has never been asked: the
// shell's unit file sets it, so a stored choice has to win over it or the
// picker would forget itself at every restart.
//
// The wallpaper is GNOME's own key, so Settings' Appearance panel is the
// wallpaper picker and we need no UI for it. Apps run with
// GSETTINGS_BACKEND=keyfile (launcher.h), so what Settings writes is a plain
// ini file and not root's dconf -- reading it with `gsettings` would only ever
// have returned the stock Adwaita picture, which is exactly what the first cut
// did. Nothing tells us when it changes without a GLib main loop, so the file
// is polled: a QFileSystemWatcher cannot be used here, because the shell
// builds this object before the app session has created the file, and a watch
// on a path that does not exist yet never attaches. Two stats every couple of
// seconds cost nothing.
class Appearance : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString theme READ theme NOTIFY themeChanged)
    Q_PROPERTY(QString wallpaper MEMBER m_wallpaper NOTIFY wallpaperChanged)
    Q_PROPERTY(QString wallpaperDark MEMBER m_wallpaperDark NOTIFY wallpaperChanged)
public:
    explicit Appearance(QObject *parent = nullptr) : QObject(parent)
    {
        m_theme = readFile(statePath());
        if (!isTheme(m_theme))
            m_theme = qEnvironmentVariable("LUMEN_THEME");
        if (!isTheme(m_theme))
            m_theme = QStringLiteral("dark");

        readWallpaper();

        m_poll.setInterval(2000);
        connect(&m_poll, &QTimer::timeout, this, [this] {
            readWallpaper();
            const QString live = readFile(QStringLiteral("/tmp/lumen-theme"));
            if (isTheme(live))
                setTheme(live);
        });
        m_poll.start();
    }

    QString theme() const { return m_theme; }

    Q_INVOKABLE void setTheme(const QString &id)
    {
        if (!isTheme(id) || id == m_theme)
            return;
        m_theme = id;
        QDir().mkpath(QFileInfo(statePath()).path());
        writeFile(statePath(), id);
        // Keep the live hook in step, or the next thing it fires would put the
        // old theme back.
        writeFile(QStringLiteral("/tmp/lumen-theme"), id);
        emit themeChanged();
    }

signals:
    void themeChanged();
    void wallpaperChanged();

private:
    static bool isTheme(const QString &id)
    {
        return id == QStringLiteral("dark") || id == QStringLiteral("rose")
                || id == QStringLiteral("light");
    }

    static QString statePath() { return QStringLiteral("/var/lib/lumen/theme"); }

    static QString readFile(const QString &path)
    {
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
            return {};
        return QString::fromUtf8(f.readLine()).trimmed();
    }

    static void writeFile(const QString &path, const QString &value)
    {
        QFile f(path);
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text))
            f.write(value.toUtf8() + '\n');
    }

    // One key out of the apps' GSettings keyfile. Values are GVariant text,
    // so a string arrives quoted: picture-uri='file:///path'. Empty, or the
    // literal '' GNOME uses for "no picture", both mean the dusk landscape.
    static QString background(const QString &key)
    {
        QFile f(lumenKeyfile());
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
            return {};
        bool inGroup = false;
        while (!f.atEnd()) {
            const QString line = QString::fromUtf8(f.readLine()).trimmed();
            if (line.startsWith(QLatin1Char('['))) {
                inGroup = line == QStringLiteral("[org/gnome/desktop/background]");
                continue;
            }
            if (!inGroup || !line.startsWith(key + QLatin1Char('=')))
                continue;
            QString value = line.section(QLatin1Char('='), 1).trimmed();
            if (value.size() >= 2 && value.startsWith(QLatin1Char('\''))
                && value.endsWith(QLatin1Char('\'')))
                value = value.mid(1, value.size() - 2);
            return value;
        }
        return {};
    }

    void readWallpaper()
    {
        const QString light = background(QStringLiteral("picture-uri"));
        const QString dark = background(QStringLiteral("picture-uri-dark"));
        if (light == m_wallpaper && dark == m_wallpaperDark)
            return;
        m_wallpaper = light;
        m_wallpaperDark = dark;
        emit wallpaperChanged();
    }

    QTimer m_poll;
    QString m_theme;
    QString m_wallpaper;
    QString m_wallpaperDark;
};
