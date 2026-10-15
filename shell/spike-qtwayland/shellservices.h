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
#include <QTimer>
#include <QVariantMap>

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
