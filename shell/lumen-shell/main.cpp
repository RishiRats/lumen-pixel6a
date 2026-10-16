// Lumen Shell: the phone shell of Lumen OS, and the Wayland compositor it runs
// on. See docs/lumen-shell-handoff for the design it implements.
#include "appmodel.h"
#include "launcher.h"
#include "shellservices.h"

#include <QFile>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>

#include <csignal>

// Reads /tmp/lumen-theme for the live theme switch (see Main.qml).
class ThemeWatch : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;

    Q_INVOKABLE QString read() const
    {
        QFile f(QStringLiteral("/tmp/lumen-theme"));
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
            return {};
        return QString::fromUtf8(f.readLine()).trimmed();
    }
};

int main(int argc, char *argv[])
{
    // LLVMpipe has no EGL_WL_bind_wayland_display and cannot import dmabuf, so
    // clients share buffers through shm (DECISIONS 030).
    if (qEnvironmentVariableIsEmpty("QT_WAYLAND_HARDWARE_INTEGRATION"))
        qputenv("QT_WAYLAND_HARDWARE_INTEGRATION", "shm-emulation-server");

    QGuiApplication app(argc, argv);
    app.setOrganizationName(QStringLiteral("Lumen"));
    app.setApplicationName(QStringLiteral("lumen-shell"));

    SysStatus sysStatus;
    PowerManager powerManager;
    ScreenGrabber grabber;
    SurfaceRoleFix roleFix;
    InputMethodBridge imBridge;
    PointerFromTouch pointerFromTouch;
    ThemeWatch themeWatch;
    AppModel appModel;
    Launcher launcher;

    QQmlApplicationEngine engine;
    QQmlContext *ctx = engine.rootContext();
    ctx->setContextProperty(QStringLiteral("sysStatus"), &sysStatus);
    ctx->setContextProperty(QStringLiteral("powerManager"), &powerManager);
    ctx->setContextProperty(QStringLiteral("grabber"), &grabber);
    ctx->setContextProperty(QStringLiteral("roleFix"), &roleFix);
    ctx->setContextProperty(QStringLiteral("imBridge"), &imBridge);
    ctx->setContextProperty(QStringLiteral("pointerFromTouch"), &pointerFromTouch);
    ctx->setContextProperty(QStringLiteral("themeWatch"), &themeWatch);
    ctx->setContextProperty(QStringLiteral("appModel"), &appModel);
    ctx->setContextProperty(QStringLiteral("launcher"), &launcher);
    engine.addImageProvider(QStringLiteral("icon"), new IconProvider);
    ctx->setContextProperty(QStringLiteral("startTheme"),
                            qEnvironmentVariable("LUMEN_THEME"));
    // The device is 1080x2400; the design is drawn at 400 logical px wide, so
    // the shell renders at 2.7 while clients keep an integer output scale.
    ctx->setContextProperty(QStringLiteral("outputScale"),
                            qEnvironmentVariable("LUMEN_OUTPUT_SCALE", QStringLiteral("2")).toInt());

    engine.loadFromModule("LumenShell", "Main");
    return engine.rootObjects().isEmpty() ? 1 : app.exec();
}

#include "main.moc"
