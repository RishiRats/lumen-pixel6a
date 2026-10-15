// Shell-side system services: the freedesktop notification server that feeds
// the notification bar and panel, and the battery/clock status the bar shows.
//
// The notification server lives in the shell because the shell is the only
// thing that can draw over an app (CLAUDE.md: live tiles get their content
// from system data and freedesktop notifications, never from app developers).
#pragma once

#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusContext>
#include <QFile>
#include <QObject>
#include <QStringList>
#include <QGuiApplication>
#include <QInputMethod>
#include <QKeyEvent>
#include <QTimer>
#include <QVariantMap>

#include <cstdlib>
#include <cstring>
#include <QWaylandCompositor>
#include <QWaylandCompositorExtension>
#include <QWaylandInputMethodControl>
#include <QWaylandSeat>
#include <QWaylandSurface>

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
        Q_UNUSED(actions)
        const uint id = replacesId ? replacesId : ++m_lastId;
        // "transient" notifications (progress bars and the like) are not for a
        // notification list; the spec says not to persist them.
        const bool transient = hints.value(QStringLiteral("transient")).toBool();
        emit received(id, appName, appIcon, summary, body,
                      hints.value(QStringLiteral("urgency"), 1).toInt(), transient,
                      expireTimeout);
        return id;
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
    void received(uint id, const QString &appName, const QString &icon, const QString &summary,
                  const QString &body, int urgency, bool transient, int expireTimeout);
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
public:
    explicit SysStatus(QObject *parent = nullptr) : QObject(parent)
    {
        connect(&m_poll, &QTimer::timeout, this, &SysStatus::refresh);
        m_poll.start(20000);
        refresh();
    }

private slots:
    void refresh()
    {
        const int battery = read(QStringLiteral("/sys/class/power_supply/battery/capacity")).toInt();
        const QString status = read(QStringLiteral("/sys/class/power_supply/battery/status"));
        const bool charging = status.startsWith(QStringLiteral("Charging"))
                || status.startsWith(QStringLiteral("Full"));
        if (battery == m_battery && charging == m_charging)
            return;
        m_battery = battery;
        m_charging = charging;
        emit changed();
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
                        if (!focus)   // the app went away without sending disable
                            setWantsInput(false);
                    });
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
            connect(child, SIGNAL(surfaceEnabled(QWaylandSurface *)), this, SLOT(enable()));
            connect(child, SIGNAL(surfaceDisabled(QWaylandSurface *)), this, SLOT(disable()));
            connect(child, &QObject::destroyed, this, [this] { m_textInput = nullptr; });
            qWarning("lumen: text-input v3 hooked, keyboard will follow text fields");
            m_find.stop();
            return;
        }
    }

    void enable() { setWantsInput(true); }
    void disable() { setWantsInput(false); }

private:
    void setWantsInput(bool wants)
    {
        if (wants == m_wantsInput)
            return;
        m_wantsInput = wants;
        emit wantsInputChanged();
    }

    QWaylandCompositor *m_compositor = nullptr;
    QObject *m_textInput = nullptr;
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
public:
    explicit PowerManager(QObject *parent = nullptr) : QObject(parent)
    {
        if (qGuiApp)
            qGuiApp->installEventFilter(this);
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
              on ? QStringLiteral("4095") : QStringLiteral("0"));
        emit screenOnChanged();
    }

signals:
    void screenOnChanged();
    void powerKeyPressed();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override
    {
        if (event->type() == QEvent::KeyPress) {
            switch (static_cast<QKeyEvent *>(event)->key()) {
            case Qt::Key_PowerOff:
            case Qt::Key_PowerDown:
            case Qt::Key_Standby:
            case Qt::Key_Sleep:
                emit powerKeyPressed();
                return true;   // never pass the power key to an app
            default:
                break;
            }
        }
        return QObject::eventFilter(watched, event);
    }

private:
    static void write(const QString &path, const QString &value)
    {
        QFile f(path);
        if (f.open(QIODevice::WriteOnly | QIODevice::Text))
            f.write(value.toUtf8());
    }

    bool m_screenOn = true;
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
