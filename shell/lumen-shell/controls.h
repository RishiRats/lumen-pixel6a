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
#include <QList>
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

    // Cellular. ofono only exists once the radios are started (the modem lives
    // behind the Android container), so like volume these are probed in
    // refresh() rather than once in probe(). DECISIONS 060.
    Q_PROPERTY(bool cellAvailable MEMBER m_cellAvailable NOTIFY changed)
    Q_PROPERTY(QString cellStatus MEMBER m_cellStatus NOTIFY changed)
    Q_PROPERTY(QString cellOperator MEMBER m_cellOperator NOTIFY changed)
    Q_PROPERTY(QString cellTech MEMBER m_cellTech NOTIFY changed)
    Q_PROPERTY(int cellStrength MEMBER m_cellStrength NOTIFY changed)
    Q_PROPERTY(bool mobileData MEMBER m_mobileData NOTIFY changed)
    Q_PROPERTY(bool mobileDataAvailable MEMBER m_mobileDataAvailable NOTIFY changed)
    Q_PROPERTY(bool modemRestarting MEMBER m_modemRestarting NOTIFY changed)

    // Wi-Fi hotspot, via NetworkManager's shared-AP mode. It shares whatever
    // the default route is, so it is only useful for internet once mobile data
    // works (DECISIONS 059 -- activating a context still returns
    // NotImplemented). The toggle is honest about that in the panel.
    Q_PROPERTY(bool hotspot MEMBER m_hotspot NOTIFY changed)
    Q_PROPERTY(bool hotspotAvailable MEMBER m_hotspotAvailable NOTIFY changed)
    Q_PROPERTY(QString hotspotName MEMBER m_hotspotName NOTIFY changed)

    Q_PROPERTY(int volume MEMBER m_volume NOTIFY changed)
    Q_PROPERTY(bool volumeAvailable MEMBER m_volumeAvailable NOTIFY changed)

public:
    explicit Controls(QObject *parent = nullptr) : QObject(parent)
    {
        m_poll.setInterval(5000);
        // The status bar reads the cellular properties whether the panel is
        // open or not, so they keep their own cadence.
        m_cellPoll.setInterval(8000);
        connect(&m_cellPoll, &QTimer::timeout, this, &Controls::refreshCellular);
        m_cellPoll.start();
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

    // One Wi-Fi radio cannot be a client and an access point at once, so
    // NetworkManager drops the current network when the hotspot comes up and
    // the Wi-Fi tile goes with it. nmcli names the profile it creates
    // "Hotspot"; bringing that down restores the previous connection.
    Q_INVOKABLE void setHotspot(bool on)
    {
        if (!m_hotspotAvailable)
            return;
        if (on)
            run(QStringLiteral("nmcli"),
                {QStringLiteral("device"), QStringLiteral("wifi"), QStringLiteral("hotspot"),
                 QStringLiteral("ssid"), m_hotspotName,
                 QStringLiteral("password"), QStringLiteral("lumen-hotspot")});
        else
            run(QStringLiteral("nmcli"),
                {QStringLiteral("connection"), QStringLiteral("down"),
                 QStringLiteral("Hotspot")});
        m_hotspot = on;
        emit changed();
        recheck();
    }

    // ofono's ConnectionManager.Powered is the mobile-data switch; a context
    // activates underneath it. Activating a context still returns
    // NotImplemented on this device (DECISIONS 059), so this turns the radio's
    // data side on and off and the tile reports what ofono reports -- it does
    // not pretend to have carried data.
    Q_INVOKABLE void setMobileData(bool on)
    {
        if (!m_mobileDataAvailable)
            return;
        run(QStringLiteral("gdbus"),
            {QStringLiteral("call"), QStringLiteral("--system"),
             QStringLiteral("-d"), QStringLiteral("org.ofono"),
             QStringLiteral("-o"), QStringLiteral("/ril_0"),
             QStringLiteral("-m"), QStringLiteral("org.ofono.ConnectionManager.SetProperty"),
             QStringLiteral("Powered"),
             on ? QStringLiteral("<true>") : QStringLiteral("<false>")});
        m_mobileData = on;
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

    // Put the radio side back after ofono has crashed and come up without
    // the SIM -- the failure the owner hits as "no modem" with the SIM in.
    // The script takes the better part of a minute, never touches the CP, and
    // is the same recovery that was run by hand (scripts/lumen-modem-restart.sh,
    // DECISIONS 061). m_modemRestarting is what the tile reads to say so.
    Q_INVOKABLE void restartModem()
    {
        if (m_modemRestarting)
            return;
        m_modemRestarting = true;
        emit changed();
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p](int, QProcess::ExitStatus) {
            m_modemRestarting = false;
            p->deleteLater();
            refreshCellular();
            emit changed();
        });
        connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError) {
            m_modemRestarting = false;
            p->deleteLater();
            emit changed();
        });
        p->start(QStringLiteral("/usr/local/sbin/lumen-modem-restart"), {});
    }

    // Restart the shell alone, leaving the rest of the system -- the Android
    // container, the modem, pulseaudio -- running. Faster than a reboot and it
    // is how a wedged compositor gets fixed without SSH. Asking systemd
    // directly rather than running systemctl: the request is a queued job the
    // moment the call returns, so it completes even though the restart kills
    // the process that asked for it.
    Q_INVOKABLE void restartShell()
    {
        QDBusInterface systemd(QStringLiteral("org.freedesktop.systemd1"),
                               QStringLiteral("/org/freedesktop/systemd1"),
                               QStringLiteral("org.freedesktop.systemd1.Manager"),
                               QDBusConnection::systemBus());
        systemd.call(QStringLiteral("RestartUnit"),
                     QStringLiteral("lumen-shell.service"), QStringLiteral("replace"));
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

        // A hotspot needs NetworkManager and a Wi-Fi device that can do AP mode.
        // The 6a's bcmdhd can; if nmcli is missing the tile stays dark.
        m_hotspotAvailable = m_wifiAvailable;

        m_volumeAvailable = false;       // set by refresh() once a server answers
    }

    // Operator, registration and signal: one gdbus call, so it runs on its own
    // short timer as well as inside refresh(). The status bar shows this all
    // the time, and a signal bar that is half a minute behind is worse than
    // none; the rest of the panel's state can wait for the panel to open.
    // gdbus prints a GVariant, so pick the fields out of it rather than pulling
    // in a D-Bus proxy for four strings.
    void probeCellular()
    {
        capture(QStringLiteral("gdbus"),
                {QStringLiteral("call"), QStringLiteral("--system"),
                 QStringLiteral("-d"), QStringLiteral("org.ofono"),
                 QStringLiteral("-o"), QStringLiteral("/ril_0"),
                 QStringLiteral("-m"), QStringLiteral("org.ofono.NetworkRegistration.GetProperties")},
                [this](const QString &out) {
            if (!out.startsWith(QLatin1Char('('))) {
                // One unanswered call is not "no modem": gdbus returns nothing
                // while ofono is busy -- setting up a call, re-reading the SIM
                // -- and blanking the status bar every time it happens is what
                // made the cellular slot flicker out. Keep the last reading
                // and give it three tries before admitting the modem is gone.
                if (++m_cellMisses < 3)
                    return;
                m_cellStatus.clear();
                m_cellOperator.clear();
                m_cellTech.clear();
                m_cellStrength = 0;
                m_cellSamples.clear();
                // There is a difference between "no modem" and "a modem with
                // no network", and the owner should be able to see it: with
                // ofono crashed and restarted the SIM reads only as far as its
                // ICCID, NetworkRegistration never appears, and a bar that
                // just goes blank looks like the shell lost the phone. Ask
                // whether the modem object is there at all, and if it is, keep
                // the glyph and say No service.
                probeModemPresent();
                return;
            }
            m_cellMisses = 0;
            m_cellAvailable = true;
            m_cellStatus = variantString(out, QStringLiteral("Status"));
            m_cellOperator = variantString(out, QStringLiteral("Name"));
            m_cellTech = variantString(out, QStringLiteral("Technology"));
            // ofono's percentage jumps about on a phone lying still: 25, 25,
            // 9, 1 in four samples while registered and usable. Whatever the
            // binder plugin's dBm-to-percent mapping is doing, a bar that
            // flickers between 1% and 57% reads as broken, so show the mean of
            // the last few readings -- the hysteresis every phone applies.
            m_cellSamples.append(variantByte(out, QStringLiteral("Strength")));
            while (m_cellSamples.size() > 3)
                m_cellSamples.removeFirst();
            int total = 0;
            for (int sample : m_cellSamples)
                total += sample;
            m_cellStrength = total / m_cellSamples.size();
        });
    }

    // Is there a modem at all, whatever the network says?
    void probeModemPresent()
    {
        capture(QStringLiteral("gdbus"),
                {QStringLiteral("call"), QStringLiteral("--system"),
                 QStringLiteral("-d"), QStringLiteral("org.ofono"),
                 QStringLiteral("-o"), QStringLiteral("/ril_0"),
                 QStringLiteral("-m"), QStringLiteral("org.ofono.Modem.GetProperties")},
                [this](const QString &out) {
            m_cellAvailable = out.startsWith(QLatin1Char('('));
        });
    }

    void refreshCellular() { probeCellular(); }   // capture() signals for us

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

            // The SSID of the active connection, if there is one. The signal
            // is SysStatus's job -- the status bar reads it from there.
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

        if (m_hotspotAvailable) {
            // An active connection of type wifi in AP mode is the hotspot. The
            // name is nmcli's own ("Hotspot") unless someone made their own
            // profile, so match on the mode rather than the name.
            capture(QStringLiteral("nmcli"),
                    {QStringLiteral("-t"), QStringLiteral("-f"),
                     QStringLiteral("NAME,TYPE,DEVICE"),
                     QStringLiteral("connection"), QStringLiteral("show"),
                     QStringLiteral("--active")},
                    [this](const QString &out) {
                m_hotspot = false;
                const auto rows = out.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
                for (const QString &row : rows) {
                    if (row.contains(QStringLiteral(":802-11-wireless:"))
                        && row.startsWith(QStringLiteral("Hotspot:")))
                        m_hotspot = true;
                }
            });
        }

        probeCellular();

        capture(QStringLiteral("gdbus"),
                {QStringLiteral("call"), QStringLiteral("--system"),
                 QStringLiteral("-d"), QStringLiteral("org.ofono"),
                 QStringLiteral("-o"), QStringLiteral("/ril_0"),
                 QStringLiteral("-m"), QStringLiteral("org.ofono.ConnectionManager.GetProperties")},
                [this](const QString &out) {
            m_mobileDataAvailable = out.startsWith(QLatin1Char('('));
            if (m_mobileDataAvailable)
                m_mobileData = out.contains(QStringLiteral("'Powered': <true>"));
        });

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

    // gdbus prints e.g.  ({'Status': <'registered'>, 'Strength': <byte 0x09>},)
    static QString variantString(const QString &out, const QString &key)
    {
        const QString needle = QStringLiteral("'%1': <'").arg(key);
        const int at = out.indexOf(needle);
        if (at < 0)
            return QString();
        const int from = at + needle.size();
        const int end = out.indexOf(QLatin1Char('\''), from);
        return end < 0 ? QString() : out.mid(from, end - from);
    }

    static int variantByte(const QString &out, const QString &key)
    {
        const QString needle = QStringLiteral("'%1': <byte ").arg(key);
        const int at = out.indexOf(needle);
        if (at < 0)
            return 0;
        const int from = at + needle.size();
        const int end = out.indexOf(QLatin1Char('>'), from);
        if (end < 0)
            return 0;
        bool ok = false;
        const int v = out.mid(from, end - from).trimmed().toInt(&ok, 0);
        return ok ? v : 0;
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
    QTimer m_cellPoll;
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
    bool    m_hotspot = false;
    bool    m_hotspotAvailable = false;
    QString m_hotspotName = QStringLiteral("Lumen");
    bool    m_cellAvailable = false;
    QString m_cellStatus;
    QString m_cellOperator;
    QString m_cellTech;
    int     m_cellStrength = 0;
    QList<int> m_cellSamples;
    int     m_cellMisses = 0;
    bool    m_modemRestarting = false;
    bool    m_mobileData = false;
    bool    m_mobileDataAvailable = false;
    int     m_volume = 0;
    bool    m_volumeAvailable = false;
};
