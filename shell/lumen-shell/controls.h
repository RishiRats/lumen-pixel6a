#pragma once

// What the control panel is wired to.
//
// Each control says whether it has a backend on this device as well as what
// its state is: the owner's rule is that a control with nothing behind it is
// shown disabled, never faked. On the 6a today that means power profiles
// (power-profiles-daemon is not installed), night light (no gamma path while
// the DQE is force-disabled) and rotation (sensorfw speaks HIDL, the device is
// AIDL -- DECISIONS 052) are dark. Bluetooth works once the radios are started
// (DECISIONS 053).
// Volume waited for the audio HAL and is now live (DECISIONS 049).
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
        // A slow trickle while the panel is closed, so opening it shows real
        // state immediately instead of catching up afterwards.
        m_idlePoll.setInterval(30000);
        connect(&m_idlePoll, &QTimer::timeout, this, &Controls::refresh);
        m_idlePoll.start();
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
            m_idlePoll.stop();
        } else {
            m_poll.stop();
            m_idlePoll.start();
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

    // One place for the OSD and the control panel to call. refresh() decides
    // whether a server is answering; @DEFAULT_SINK@ is whatever
    // lumen-pulseaudio.service made default (DECISIONS 049).
    Q_INVOKABLE void setVolume(int percent)
    {
        if (!m_volumeAvailable)
            return;
        m_volume = qBound(0, percent, 100);
        emit changed();
        run("pactl", {"set-sink-volume", "@DEFAULT_SINK@", QString::number(m_volume) + "%"});
    }

    Q_INVOKABLE void openSettings()         // the panel's own settings button
    {
        QProcess::startDetached(QStringLiteral("gnome-control-center"), {});
    }

    Q_INVOKABLE void restart()
    {
        QDBusInterface login(QStringLiteral("org.freedesktop.login1"),
                             QStringLiteral("/org/freedesktop/login1"),
                             QStringLiteral("org.freedesktop.login1.Manager"),
                             QDBusConnection::systemBus());
        login.call(QStringLiteral("Reboot"), true);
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

        // Bluetooth availability is re-checked in refresh(), not here: the adapter
        // only exists once the container and bluebinder are up, which happens
        // after the shell has started (DECISIONS 053).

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
            capture("nmcli", {"-t", "-f", "WIFI", "general"}, [this](const QString &out) {
                const QString wifi = out.trimmed();
                if (!wifi.isEmpty())
                    m_wifi = wifi.startsWith(QStringLiteral("enabled"));
            });

            // The SSID of the active connection, if there is one.
            capture("nmcli", {"-t", "-f", "ACTIVE,SSID", "device", "wifi"},
                    [this](const QString &out) {
                m_wifiName.clear();
                for (const QString &line : out.split(QLatin1Char('\n'))) {
                    if (line.startsWith(QStringLiteral("yes:"))) {
                        m_wifiName = line.section(QLatin1Char(':'), 1);
                        break;
                    }
                }
            });
        }

        if (m_airplaneAvailable) {
            // Airplane mode is "every radio soft-blocked".
            capture("rfkill", {"-n", "-o", "SOFT"}, [this](const QString &out) {
                const QStringList rows = out.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
                bool any = false, allBlocked = !rows.isEmpty();
                for (const QString &row : rows) {
                    any = true;
                    if (row.trimmed() != QStringLiteral("blocked"))
                        allBlocked = false;
                }
                m_airplane = any && allBlocked;
            });
        }

        if (m_bluetoothAvailable) {
            capture("rfkill", {"-n", "-o", "SOFT", "list", "bluetooth"},
                    [this](const QString &out) {
                const QString soft = out.trimmed();
                m_bluetooth = !soft.isEmpty() && soft != QStringLiteral("blocked");
            });
        }

        if (m_powerProfileAvailable) {
            capture("powerprofilesctl", {"get"}, [this](const QString &out) {
                if (!out.trimmed().isEmpty())
                    m_powerProfile = out.trimmed();
            });
        }

        // No adapter means no Bluetooth, however willing bluetoothd is. Checked
        // here rather than in probe() because hci0 appears only when the radios
        // are started, which is long after the shell came up (DECISIONS 053).
        m_bluetoothAvailable = !QDir(QStringLiteral("/sys/class/bluetooth"))
                                    .entryList(QDir::NoDotAndDotDot | QDir::AllEntries).isEmpty();

        // Volume. Deliberately NOT gated on a probe() flag like the others:
        // PulseAudio can appear or die long after the shell started, and whether
        // a server answers at all is exactly what decides availability. It now
        // does answer -- see DECISIONS 049 for the two HAL-client patches that
        // got the speaker working.
        //
        // pactl in PulseAudio 14.2 has no `get-sink-volume`, so read the default
        // sink's name from `info` and then its level out of `list sinks`; taking
        // the first Volume: line would be wrong, as the null SCO sink is listed
        // alongside the real ones.
        capture("pactl", {"info"}, [this](const QString &out) {
            QString sink;
            const auto lines = out.split(QLatin1Char('\n'));
            for (const QString &line : lines) {
                if (line.startsWith(QStringLiteral("Default Sink:")))
                    sink = line.section(QLatin1Char(':'), 1).trimmed();
            }

            m_volumeAvailable = !sink.isEmpty();
            if (!m_volumeAvailable)
                return;

            capture("pactl", {"list", "sinks"}, [this, sink](const QString &sinks) {
                bool inSink = false;
                const auto rows = sinks.split(QLatin1Char('\n'));
                for (const QString &row : rows) {
                    const QString t = row.trimmed();
                    if (t.startsWith(QStringLiteral("Name:"))) {
                        inSink = t.section(QLatin1Char(':'), 1).trimmed() == sink;
                    } else if (inSink && t.startsWith(QStringLiteral("Volume:"))) {
                        const int pc = t.indexOf(QLatin1Char('%'));
                        if (pc > 0) {
                            int start = pc;
                            while (start > 0 && t.at(start - 1).isDigit())
                                --start;
                            if (start < pc)
                                m_volume = t.mid(start, pc - start).toInt();
                        }
                        return;
                    }
                }
            });
        });

        emit changed();
    }

    static void run(const QString &program, const QStringList &args)
    {
        QProcess::startDetached(program, args);
    }

    // Reading state must never block: these run on the GUI thread, and four
    // waits of up to 1.5s each made the panel take seconds to appear. The
    // answers arrive later and update the properties then.
    template <typename Handler>
    void capture(const QString &program, const QStringList &args, Handler handler)
    {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this,
                [this, p, handler](int, QProcess::ExitStatus) {
            handler(QString::fromUtf8(p->readAllStandardOutput()));
            p->deleteLater();
            emit changed();
        });
        connect(p, &QProcess::errorOccurred, this, [p](QProcess::ProcessError) {
            p->deleteLater();
        });
        p->start(program, args);
    }

    QTimer m_poll;
    QTimer m_idlePoll;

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
