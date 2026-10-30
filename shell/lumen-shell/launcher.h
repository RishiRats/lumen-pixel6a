// The app session: lifted from the tile-UI spike, where every one of these
// environment variables was measured on the device (DECISIONS 030).
#pragma once

#include <QDir>
#include <QFile>
#include <QProcess>
#include <QObject>
#include <sys/prctl.h>
#include <csignal>

// Where apps keep their configuration and their GSettings. It is the shell's
// own directory rather than root's home so the phone's apps never pick up a
// developer's desktop settings, and it is persistent rather than in /tmp
// because the wallpaper, the dark-mode preference and everything else an app
// stores has to survive a restart. Appearance reads the GSettings keyfile
// under here to find the wallpaper the owner chose (shellservices.h).
inline QString lumenAppConfig() { return QStringLiteral("/var/lib/lumen/app-config"); }
inline QString lumenKeyfile()
{
    return lumenAppConfig() + QStringLiteral("/glib-2.0/settings/keyfile");
}

// The app session: one private D-Bus session bus shared by every app the shell
// starts, like a real phone session, plus the environment apps run with.
class Launcher : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    ~Launcher() override
    {
        m_bus.terminate();
        m_bus.waitForFinished(1000);
    }

    // Called once the compositor socket exists.
    Q_INVOKABLE void startSession(const QString &socket)
    {
        m_env = QProcessEnvironment::systemEnvironment();
        m_env.insert("WAYLAND_DISPLAY", socket);
        m_env.insert("GDK_BACKEND", "wayland");
        m_env.insert("QT_QPA_PLATFORM", "wayland");
        m_env.remove("DISPLAY"); // no silent fallback to XWayland on the host
        m_env.insert("GTK_A11Y", "none"); // no a11y bus on the private session
        // Dark by default, apps and portals alike. libadwaita apps follow
        // color-scheme from the keyfile below, but the portal's file chooser
        // (plain GTK3, started off the session bus) does not read it and came
        // up blazing white inside a dark shell.
        m_env.insert("GTK_THEME", "Adwaita:dark");

        // Apps need a desktop identity. gnome-control-center exits with
        // "only supported under GNOME and Unity" if XDG_CURRENT_DESKTOP does
        // not name one, which is why Settings did nothing on the phone.
        m_env.insert("XDG_CURRENT_DESKTOP", "GNOME");
        m_env.insert("XDG_SESSION_TYPE", "wayland");

        // No GPU for clients yet: mali_kbase owns the device and Mesa has no
        // driver for it, so a client's dri2 probe fails ("egl: failed to
        // create dri2 screen") and anything that insists on GL aborts --
        // WebKit (Epiphany) dumped core on it. Force llvmpipe instead.
        m_env.insert("LIBGL_ALWAYS_SOFTWARE", "1");
        m_env.insert("GALLIUM_DRIVER", "llvmpipe");
        m_env.insert("WEBKIT_DISABLE_COMPOSITING_MODE", "1");
        m_env.insert("MOZ_ENABLE_WAYLAND", "1"); // Firefox still defaults to X11

        // ...and clients must render into shm, not GL. The compositor runs on
        // LLVMpipe, which has no EGL_WL_bind_wayland_display and no dmabuf
        // import, so a client that renders through GL commits a buffer we
        // cannot read: it connects, never presents a frame, and the shell has
        // nothing to show. GTK4 picks Vulkan/GL by default -- pin it to cairo.
        m_env.insert("GSK_RENDERER", "cairo");
        m_env.insert("MOZ_ACCELERATED", "0");
        m_env.insert("WEBKIT_DISABLE_DMABUF_RENDERER", "1");
        // WebKit sandboxes its web processes with bubblewrap. That used to be
        // impossible here -- the kernel had no user namespaces, bwrap died with
        // "Creating new namespace failed: Invalid argument", and the shell
        // passed WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS so there would be a
        // browser at all (DECISIONS 063). The kernel now has USER_NS and
        // IPC_NS (DECISIONS 064, 066), so the sandbox works and the override is
        // gone. Do not put it back to fix a browser problem: it runs web
        // content with the privileges of a shell session that is root.

        // Our KMS pitch shim is for the compositor's own scanout; a client has
        // no business loading it.
        m_env.remove("LD_PRELOAD");

        // Phone settings for GTK apps, kept out of the host desktop's dconf:
        // button-layout ':' removes close/minimize/maximize from headerbars.
        //
        // Seeded once, never rewritten. The spike truncated this file at every
        // start, which meant a wallpaper chosen in Settings lasted exactly
        // until the next restart of the shell -- and the owner, reasonably,
        // read that as the wallpaper not changing at all.
        const QString config = lumenAppConfig();
        QDir().mkpath(config + "/glib-2.0/settings");
        if (!QFile::exists(lumenKeyfile())) {
            QFile keyfile(lumenKeyfile());
            if (keyfile.open(QIODevice::WriteOnly | QIODevice::Truncate))
                keyfile.write("[org/gnome/desktop/wm/preferences]\n"
                              "button-layout=':'\n"
                              "[org/gnome/desktop/interface]\n"
                              "color-scheme='prefer-dark'\n"   // WP default: dark theme
                              "accent-color='blue'\n");        // closest libadwaita accent to cobalt
        }
        m_env.insert("XDG_CONFIG_HOME", config);
        m_env.insert("GSETTINGS_BACKEND", "keyfile");

        // GNOME apps are D-Bus single-instance, so on the host bus they'd open
        // in the desktop's copy. One bus for the whole session (not one per
        // app) keeps services like the portal warm between launches.
        m_env.remove("DBUS_SESSION_BUS_ADDRESS");
        m_bus.setProcessEnvironment(m_env); // services it activates inherit this
        m_bus.setProgram("dbus-daemon");
        m_bus.setArguments({ "--session", "--nofork", "--print-address=1" });
        m_bus.setChildProcessModifier([] { prctl(PR_SET_PDEATHSIG, SIGTERM); }); // die with the shell
        m_bus.start();
        if (!m_bus.waitForReadyRead(3000)) {
            qWarning("lumen: private session bus failed to start");
            return;
        }
        m_env.insert("DBUS_SESSION_BUS_ADDRESS", QString::fromUtf8(m_bus.readLine()).trimmed());
        emit sessionBusReady(m_env.value("DBUS_SESSION_BUS_ADDRESS"));

        // Warm up the settings portal now so the first app launch doesn't pay
        // for its cold start (~2 s measured on the laptop).
        launch({ "gdbus", "call", "--session", "--dest", "org.freedesktop.portal.Desktop",
                 "--object-path", "/org/freedesktop/portal/desktop",
                 "--method", "org.freedesktop.portal.Settings.ReadAll", "[]" }, true);
    }

    Q_INVOKABLE void launch(const QStringList &command, bool quiet = false)
    {
        if (command.isEmpty())
            return;
        QProcess p;
        p.setProcessEnvironment(m_env);
        if (quiet)
            p.setStandardOutputFile(QProcess::nullDevice());
        p.setProgram(command.first());
        p.setArguments(command.mid(1));
        p.startDetached();
    }

signals:
    void sessionBusReady(const QString &address);

private:
    QProcess m_bus;
    QProcessEnvironment m_env;
};
