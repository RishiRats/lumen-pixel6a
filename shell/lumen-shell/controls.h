#pragma once

// What the control panel is wired to.
//
// Each control says whether it has a backend on this device as well as what
// its state is: the owner's rule is that a control with nothing behind it is
// shown disabled, never faked. On the 6a today that means Bluetooth (the
// kernel has no CONFIG_BT_HCIVHCI, so there is no adapter), power profiles
// (power-profiles-daemon is not installed), night light (no gamma path while
// the DQE is force-disabled) and rotation (no iio-sensor-proxy) are dark, and
// volume waits for the audio HAL (DECISIONS 031).
//
// State is read by polling small command-line tools rather than by holding
// D-Bus proxies: the panel is open for seconds at a time, the tools are the
// same ones the owner would run by hand, and nothing here is hot.

#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QFile>
#include <QDir>
#include <QDBusInterface>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QStandardPaths>

class Controls : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool wifi MEMBER m_wifi NOTIFY changed)
    Q_PROPERTY(QString wifiName MEMBER m_wifiName NOTIFY changed)
    Q_PROPERTY(bool wifiAvailable MEMBER m_wifiAvailable NOTIFY changed)

    Q_PROPERTY(bool bluetooth MEMBER m_bluetooth NOTIFY changed)
    Q_PROPERTY(bool bluetoothAvailable MEMBER m_bluetoothAvailable NOTIFY changed)

    Q_PROPERTY(bool airplane MEMBER m_airplane NOTIFY changed)
    Q_PROPERTY(bool airplaneAvailable MEMBER m_airplaneAvailable NOTIFY changed)

    Q_PROPERTY(QString powerProfile MEMBER m_powerProfile NOTIFY changed)
    Q_PROPERTY(bool powerProfileAvailable MEMBER m_powerProfileAvailable NOTIFY changed)

    Q_PROPERTY(bool nightLight MEMBER m_nightLight NOTIFY changed)
    Q_PROPERTY(bool nightLightAvailable MEMBER m_nightLightAvailable NOTIFY changed)

    Q_PROPERTY(bool rotateLocked MEMBER m_rotateLocked NOTIFY changed)
    Q_PROPERTY(bool rotateAvailable MEMBER m_rotateAvailable NOTIFY changed)

    Q_PROPERTY(int volume MEMBER m_volume NOTIFY changed)
    Q_PROPERTY(bool volumeAvailable MEMBER m_volumeAvailable NOTIFY changed)

public:
    explicit Controls(QObject *parent = nullptr) : QObject(parent)
    {
        m_poll.setInterval(5000);
        connect(&m_poll, &QTimer::timeout, this, &Controls::refresh);
        probe();
        refresh();
    }

    // The panel only polls while it is on screen.
    Q_INVOKABLE void setActive(bool active)
    {
        if (active) {
            refresh();
            m_poll.start();
        } else {
            m_poll.stop();
        }
    }

    Q_INVOKABLE void setWifi(bool on)
    {
        if (!m_wifiAvailable)
            return;
        run("nmcli", {"radio", "wifi", on ? "on" : "off"});
        m_wifi = on;                     // show the new state at once
        emit changed();
        recheck();
    }

    Q_INVOKABLE void setBluetooth(bool on)
    {
        if (!m_bluetoothAvailable)
            return;
        run("rfkill", {on ? "unblock" : "block", "bluetooth"});
        recheck();
    }

    Q_INVOKABLE void setAirplane(bool on)
    {
        if (!m_airplaneAvailable)
            return;
        // rfkill is the switch the brief names, and it covers every radio the
        // phone has, including ones NetworkManager does not manage.
        run("rfkill", {on ? "block" : "unblock", "all"});
        m_airplane = on;
        emit changed();
        recheck();
    }

    Q_INVOKABLE void openSettings()         // the panel's own settings button
    {
        QProcess::startDetached(QStringLiteral("gnome-control-center"), {});
    }

    Q_INVOKABLE void powerOff()
    {
        QDBusInterface login(QStringLiteral("org.freedesktop.login1"),
                             QStringLiteral("/org/freedesktop/login1"),
                             QStringLiteral("org.freedesktop.login1.Manager"),
                             QDBusConnection::systemBus());
        login.call(QStringLiteral("PowerOff"), true);
    }

signals:
    void changed();

private:
    void probe()
    {
        m_wifiAvailable      = !QStandardPaths::findExecutable(QStringLiteral("nmcli")).isEmpty();
        m_airplaneAvailable  = !QStandardPaths::findExecutable(QStringLiteral("rfkill")).isEmpty();

        // No adapter means no Bluetooth, however willing bluetoothd is.
        m_bluetoothAvailable = !QDir(QStringLiteral("/sys/class/bluetooth"))
                                    .entryList(QDir::NoDotAndDotDot | QDir::AllEntries).isEmpty();

        m_powerProfileAvailable =
            !QStandardPaths::findExecutable(QStringLiteral("powerprofilesctl")).isEmpty();

        // iio-sensor-proxy is what would report orientation. The binary is
        // installed, but the sensor bridge behind it does not work yet
        // (DECISIONS 031), so ask the bus whether anything is actually
        // serving rather than trusting the file on disk.
        m_rotateAvailable = QDBusConnection::systemBus().interface()
            && QDBusConnection::systemBus().interface()
                   ->isServiceRegistered(QStringLiteral("net.hadess.SensorProxy")).value();

        m_nightLightAvailable = false;   // no gamma path on this display stack yet

        m_volumeAvailable = false;       // set by refresh() once a server answers
    }

    void recheck()   // state settles a moment after a toggle
    {
        QTimer::singleShot(700, this, &Controls::refresh);
        QTimer::singleShot(2500, this, &Controls::refresh);
    }

    void refresh()
    {
        if (m_wifiAvailable) {
            const QString wifi = capture("nmcli", {"-t", "-f", "WIFI", "general"}).trimmed();
            if (!wifi.isEmpty())
                m_wifi = wifi.startsWith(QStringLiteral("enabled"));

            // The SSID of the active connection, if there is one.
            const QString act = capture("nmcli", {"-t", "-f", "ACTIVE,SSID", "device", "wifi"});
            m_wifiName.clear();
            for (const QString &line : act.split(QLatin1Char('\n'))) {
                if (line.startsWith(QStringLiteral("yes:"))) {
                    m_wifiName = line.section(QLatin1Char(':'), 1);
                    break;
                }
            }
        }

        if (m_airplaneAvailable) {
            // Airplane mode is "every radio soft-blocked".
            const QString list = capture("rfkill", {"-n", "-o", "SOFT"});
            const QStringList rows = list.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
            bool any = false, allBlocked = !rows.isEmpty();
            for (const QString &row : rows) {
                any = true;
                if (row.trimmed() != QStringLiteral("blocked"))
                    allBlocked = false;
            }
            m_airplane = any && allBlocked;
        }

        if (m_bluetoothAvailable) {
            const QString soft = capture("rfkill",
                                         {"-n", "-o", "SOFT", "list", "bluetooth"}).trimmed();
            m_bluetooth = !soft.isEmpty() && soft != QStringLiteral("blocked");
        }

        if (m_powerProfileAvailable) {
            const QString p = capture("powerprofilesctl", {"get"}).trimmed();
            if (!p.isEmpty())
                m_powerProfile = p;
        }

        emit changed();
    }

    static void run(const QString &program, const QStringList &args)
    {
        QProcess::startDetached(program, args);
    }

    static QString capture(const QString &program, const QStringList &args)
    {
        QProcess p;
        p.start(program, args);
        if (!p.waitForFinished(1500)) {
            p.kill();
            p.waitForFinished(300);   // reap it, or QProcess warns on destruction
        }
        return QString::fromUtf8(p.readAllStandardOutput());
    }

    QTimer m_poll;

    bool    m_wifi = false;
    QString m_wifiName;
    bool    m_wifiAvailable = false;
    bool    m_bluetooth = false;
    bool    m_bluetoothAvailable = false;
    bool    m_airplane = false;
    bool    m_airplaneAvailable = false;
    QString m_powerProfile = QStringLiteral("balanced");
    bool    m_powerProfileAvailable = false;
    bool    m_nightLight = false;
    bool    m_nightLightAvailable = false;
    bool    m_rotateLocked = true;
    bool    m_rotateAvailable = false;
    int     m_volume = 0;
    bool    m_volumeAvailable = false;
};
