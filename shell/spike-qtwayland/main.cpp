// Throwaway spike: Qt Wayland Compositor as a tile-UI shell (DECISIONS 008).
#include <QGuiApplication>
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
    QQmlApplicationEngine engine;
    Launcher launcher;
    engine.rootContext()->setContextProperty("launcher", &launcher);
    // Dev aid: LUMEN_SPIKE_SHOT=/path.png saves a screenshot 3s after an app opens.
    engine.rootContext()->setContextProperty("shotPath", qEnvironmentVariable("LUMEN_SPIKE_SHOT"));
    engine.loadFromModule("LumenSpike", "Main");
    return engine.rootObjects().isEmpty() ? 1 : app.exec();
}

#include "main.moc"
