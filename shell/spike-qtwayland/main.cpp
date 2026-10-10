// Throwaway spike: Qt Wayland Compositor as a tile-UI shell (DECISIONS 008).
#include "appmodel.h"

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QIcon>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>

// Starts apps as clients of our compositor instead of the host desktop.
class Launcher : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;

    Q_INVOKABLE void launch(const QString &socket, const QStringList &command)
    {
        auto env = QProcessEnvironment::systemEnvironment();
        env.insert("WAYLAND_DISPLAY", socket);
        env.insert("GDK_BACKEND", "wayland");
        env.insert("QT_QPA_PLATFORM", "wayland");
        env.remove("DISPLAY"); // no silent fallback to XWayland on the host
        env.insert("GTK_A11Y", "none"); // the private bus below has no a11y bus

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
        env.insert("XDG_CONFIG_HOME", config);
        env.insert("GSETTINGS_BACKEND", "keyfile");

        // GNOME apps are D-Bus single-instance: without a private session bus
        // they'd just open a window in the already-running host copy.
        QProcess p;
        p.setProcessEnvironment(env);
        p.setProgram("dbus-run-session");
        p.setArguments(QStringList{"--"} + command);
        p.startDetached();
    }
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
    engine.loadFromModule("LumenSpike", "Main");
    return engine.rootObjects().isEmpty() ? 1 : app.exec();
}

#include "main.moc"
