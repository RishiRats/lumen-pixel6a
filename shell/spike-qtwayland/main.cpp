// Throwaway spike: Qt Wayland Compositor as a tile-UI shell (DECISIONS 008).
#include "appmodel.h"
#include "shellservices.h"

#include <QDBusConnection>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QIcon>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>

#include <csignal>
#include <sys/prctl.h>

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

        // Our KMS pitch shim is for the compositor's own scanout; a client has
        // no business loading it.
        m_env.remove("LD_PRELOAD");

        // Phone settings for GTK apps, kept out of the host desktop's dconf:
        // button-layout ':' removes close/minimize/maximize from headerbars.
        const QString config = QDir::tempPath() + "/lumen-spike-config";
        QDir().mkpath(config + "/glib-2.0/settings");
        QFile keyfile(config + "/glib-2.0/settings/keyfile");
        if (keyfile.open(QIODevice::WriteOnly | QIODevice::Truncate))
            keyfile.write("[org/gnome/desktop/wm/preferences]\n"
                          "button-layout=':'\n"
                          "[org/gnome/desktop/interface]\n"
                          "color-scheme='prefer-dark'\n"   // WP default: dark theme
                          "accent-color='blue'\n");        // closest libadwaita accent to cobalt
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

int main(int argc, char *argv[])
{
    // Share GPU buffers with clients via linux-dmabuf; Mesa no longer offers
    // the older wl_drm path, so GTK's GL/Vulkan renderers need this.
    if (qEnvironmentVariableIsEmpty("QT_WAYLAND_HARDWARE_INTEGRATION"))
        qputenv("QT_WAYLAND_HARDWARE_INTEGRATION", "linux-dmabuf-unstable-v1");

    QGuiApplication app(argc, argv);
    app.setOrganizationName("Lumen");
    app.setApplicationName("shell-spike");
    // Qt builds its icon search paths from XDG_DATA_DIRS, and the shell runs as
    // a system service with none set, so it had only ":/icons" and every app
    // icon came back null -- every tile and app-list entry was blank. Measured
    // on device: QIcon::themeSearchPaths() == (":/icons"), while loading the
    // same SVG by path worked. (Rendering them also needs qt6-svg-plugins;
    // without it Qt has no SVG image format at all.)
    QStringList iconPaths = QIcon::themeSearchPaths();
    const QString dataDirs = qEnvironmentVariable("XDG_DATA_DIRS",
                                                  QStringLiteral("/usr/local/share:/usr/share"));
    for (const QString &dir : dataDirs.split(QLatin1Char(':'), Qt::SkipEmptyParts))
        iconPaths << dir + QStringLiteral("/icons");
    iconPaths << QDir::homePath() + QStringLiteral("/.local/share/icons");
    iconPaths.removeDuplicates();
    QIcon::setThemeSearchPaths(iconPaths);

    if (QIcon::themeName().isEmpty())
        QIcon::setThemeName("Adwaita");
    QIcon::setFallbackThemeName("hicolor");

    QQmlApplicationEngine engine;
    Launcher launcher;
    AppModel appModel;
    engine.addImageProvider("icon", new IconProvider);
    engine.rootContext()->setContextProperty("appModel", &appModel);
    engine.rootContext()->setContextProperty("launcher", &launcher);
    // Dev aid: LUMEN_SPIKE_SHOT=/path.png saves a screenshot 3s after an app opens.
    engine.rootContext()->setContextProperty("shotPath", qEnvironmentVariable("LUMEN_SPIKE_SHOT"));
    // Dev aid: LUMEN_SPIKE_PAGE=1 opens on the app list.
    engine.rootContext()->setContextProperty("startPage", qEnvironmentVariableIntValue("LUMEN_SPIKE_PAGE"));
    // Dev aid: LUMEN_SPIKE_LAUNCH=id1,id2 launches those apps in turn, through the
    // same path as a tap, and logs tap-to-visible time.
    engine.rootContext()->setContextProperty("autoLaunch",
        qEnvironmentVariable("LUMEN_SPIKE_LAUNCH").split(',', Qt::SkipEmptyParts));
    // Dev aid: LUMEN_SPIKE_SOCKET=name runs a second shell beside a running one.
    engine.rootContext()->setContextProperty("socketOverride", qEnvironmentVariable("LUMEN_SPIKE_SOCKET"));
    // Output scale advertised to clients. 1 on the laptop (the window is
    // already phone-sized); 2 on the phone, where the panel is 1080x2400 of
    // real pixels and an unscaled output makes every app lay itself out as a
    // desktop.
    engine.rootContext()->setContextProperty(
        "outputScale", qEnvironmentVariable("LUMEN_SPIKE_OUTPUT_SCALE", "1").toInt());

    // The notification server has to live on the app session bus, which the
    // launcher only creates at startSession(): the shell's own environment
    // deliberately has no DBUS_SESSION_BUS_ADDRESS, so claim the name on that
    // bus by address as soon as it exists.
    NotificationServer notifier;
    new NotificationAdaptor(&notifier);
    SysStatus sysStatus;
    InputMethodBridge imBridge;
    PowerManager powerManager;
    SurfaceRoleFix roleFix;
    ScreenGrabber grabber;
    PointerFromTouch pointerFromTouch;
    Authenticator authenticator;
    engine.rootContext()->setContextProperty("notifier", &notifier);
    engine.rootContext()->setContextProperty("sysStatus", &sysStatus);
    engine.rootContext()->setContextProperty("imBridge", &imBridge);
    engine.rootContext()->setContextProperty("powerManager", &powerManager);
    engine.rootContext()->setContextProperty("roleFix", &roleFix);
    engine.rootContext()->setContextProperty("grabber", &grabber);
    engine.rootContext()->setContextProperty("pointerFromTouch", &pointerFromTouch);
    engine.rootContext()->setContextProperty("authenticator", &authenticator);
    QObject::connect(&launcher, &Launcher::sessionBusReady, &app, [&notifier](const QString &addr) {
        auto bus = QDBusConnection::connectToBus(addr, QStringLiteral("lumen-session"));
        if (!bus.isConnected()) {
            qWarning("lumen: cannot reach the app session bus for notifications");
            return;
        }
        if (!bus.registerObject(QStringLiteral("/org/freedesktop/Notifications"), &notifier)
            || !bus.registerService(QStringLiteral("org.freedesktop.Notifications"))) {
            qWarning("lumen: could not own org.freedesktop.Notifications: %s",
                     qPrintable(bus.lastError().message()));
        }
    });
    engine.loadFromModule("LumenSpike", "Main");
    return engine.rootObjects().isEmpty() ? 1 : app.exec();
}

#include "main.moc"
