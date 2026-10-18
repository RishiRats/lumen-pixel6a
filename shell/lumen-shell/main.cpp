// Lumen Shell: the phone shell of Lumen OS, and the Wayland compositor it runs
// on. See docs/lumen-shell-handoff for the design it implements.
#include "appmodel.h"
#include "launcher.h"
#include "controls.h"
#include "shellservices.h"

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QProcess>
#include <QDBusConnection>

#include <csignal>

int main(int argc, char *argv[])
{
    // eglfs defaults to the threaded render loop. On this device's software
    // rasteriser that costs a whole vblank per frame: the shell measured a
    // locked 30fps on a 60Hz panel (15 with a panel open) while burning six
    // cores, with 0ms actually spent rendering. The basic loop gives a steady
    // 60fps and an idle cost of nothing. See docs/debug-log.md.
    if (!qEnvironmentVariableIsSet("QSG_RENDER_LOOP"))
        qputenv("QSG_RENDER_LOOP", "basic");

    // LLVMpipe has no EGL_WL_bind_wayland_display and cannot import dmabuf, so
    // clients share buffers through shm (DECISIONS 030).
    if (qEnvironmentVariableIsEmpty("QT_WAYLAND_HARDWARE_INTEGRATION"))
        qputenv("QT_WAYLAND_HARDWARE_INTEGRATION", "shm-emulation-server");

    // Flatpak installs its apps' desktop files and icons under its own export
    // directories, and a system service inherits none of the session's
    // XDG_DATA_DIRS -- so apps installed from the store (Whatsie was the first)
    // were nowhere in the app list, however well they were installed. Add the
    // export paths before anything asks QStandardPaths.
    {
        QStringList dataDirs = qEnvironmentVariable("XDG_DATA_DIRS",
                                                    QStringLiteral("/usr/local/share:/usr/share"))
                                   .split(QLatin1Char(':'), Qt::SkipEmptyParts);
        for (const QString &exports : { QStringLiteral("/var/lib/flatpak/exports/share"),
                                        QDir::homePath()
                                            + QStringLiteral("/.local/share/flatpak/exports/share") }) {
            if (QDir(exports).exists() && !dataDirs.contains(exports))
                dataDirs << exports;
        }
        qputenv("XDG_DATA_DIRS", dataDirs.join(QLatin1Char(':')).toUtf8());
    }

    QGuiApplication app(argc, argv);
    app.setOrganizationName(QStringLiteral("Lumen"));
    app.setApplicationName(QStringLiteral("lumen-shell"));

    // App icons come from Numix Circle (the owner's choice); the shell's own
    // glyphs stay the built-in stroke set. Qt builds its icon search paths
    // from XDG_DATA_DIRS, and a system service has none, so they are set here
    // or every lookup returns null (DECISIONS 036).
    QStringList iconPaths = QIcon::themeSearchPaths();
    const QString dataDirs = qEnvironmentVariable("XDG_DATA_DIRS",
                                                  QStringLiteral("/usr/local/share:/usr/share"));
    for (const QString &dir : dataDirs.split(QLatin1Char(':'), Qt::SkipEmptyParts))
        iconPaths << dir + QStringLiteral("/icons");
    iconPaths << QDir::homePath() + QStringLiteral("/.local/share/icons");
    iconPaths.removeDuplicates();
    QIcon::setThemeSearchPaths(iconPaths);
    QIcon::setThemeName(qEnvironmentVariable("LUMEN_ICON_THEME",
                                             QStringLiteral("Numix-Circle")));
    QIcon::setFallbackThemeName(QStringLiteral("hicolor"));

    SysStatus sysStatus;
    PowerManager powerManager;
    ScreenGrabber grabber;
    SurfaceRoleFix roleFix;
    InputMethodBridge imBridge;
    PointerFromTouch pointerFromTouch;
    Appearance appearance;
    AppModel appModel;
    Launcher launcher;
    Controls controls;
    Authenticator auth;
    NotificationServer notifier;
    new NotificationAdaptor(&notifier);   // owned by the server

    QQmlApplicationEngine engine;
    QQmlContext *ctx = engine.rootContext();
    ctx->setContextProperty(QStringLiteral("sysStatus"), &sysStatus);
    ctx->setContextProperty(QStringLiteral("powerManager"), &powerManager);
    ctx->setContextProperty(QStringLiteral("grabber"), &grabber);
    ctx->setContextProperty(QStringLiteral("roleFix"), &roleFix);
    ctx->setContextProperty(QStringLiteral("imBridge"), &imBridge);
    ctx->setContextProperty(QStringLiteral("pointerFromTouch"), &pointerFromTouch);
    ctx->setContextProperty(QStringLiteral("appearance"), &appearance);
    ctx->setContextProperty(QStringLiteral("appModel"), &appModel);
    ctx->setContextProperty(QStringLiteral("launcher"), &launcher);
    ctx->setContextProperty(QStringLiteral("controls"), &controls);
    ctx->setContextProperty(QStringLiteral("auth"), &auth);
    ctx->setContextProperty(QStringLiteral("notifications"), &notifier);
    engine.addImageProvider(QStringLiteral("icon"), new IconProvider);
    // The device is 1080x2400; the design is drawn at 400 logical px wide, so
    // the shell renders at 2.7 while clients keep an integer output scale.
    // Debug only: LUMEN_FPS_HIDE=wall,status,home drops layers so their
    // cost can be measured one at a time.
    // Reduced motion: the environment wins, otherwise ask the desktop
    // setting, otherwise animate. Read once at startup -- it is an
    // accessibility preference, not something that changes minute to minute.
    bool reducedMotion = qEnvironmentVariableIntValue("LUMEN_REDUCED_MOTION") != 0;
    if (!reducedMotion) {
        QProcess gs;
        gs.start(QStringLiteral("gsettings"),
                 { QStringLiteral("get"), QStringLiteral("org.gnome.desktop.interface"),
                   QStringLiteral("enable-animations") });
        if (gs.waitForFinished(800)) {
            const QString out = QString::fromUtf8(gs.readAllStandardOutput()).trimmed();
            if (out == QStringLiteral("false"))
                reducedMotion = true;
        }
    }
    ctx->setContextProperty(QStringLiteral("reducedMotion"), reducedMotion);

    ctx->setContextProperty(QStringLiteral("fpsTest"),
                            qEnvironmentVariableIsSet("LUMEN_FPS_TEST"));
    ctx->setContextProperty(QStringLiteral("outputScale"),
                            qEnvironmentVariable("LUMEN_OUTPUT_SCALE", QStringLiteral("2")).toInt());

    // Apps talk to org.freedesktop.Notifications on the shell's own session
    // bus, so the name can only be claimed once that bus exists.
    QObject::connect(&launcher, &Launcher::sessionBusReady, &app,
                     [&notifier, &launcher](const QString &address) {
        auto bus = QDBusConnection::connectToBus(address, QStringLiteral("lumen-session"));
        if (!bus.isConnected()) {
            qWarning("lumen: cannot reach the app session bus for notifications");
            return;
        }
        if (!bus.registerObject(QStringLiteral("/org/freedesktop/Notifications"), &notifier)
            || !bus.registerService(QStringLiteral("org.freedesktop.Notifications"))) {
            qWarning("lumen: could not own org.freedesktop.Notifications: %s",
                     qPrintable(bus.lastError().message()));
        }

        // GNOME Settings' Bluetooth panel asks org.gnome.SettingsDaemon.Rfkill
        // whether Bluetooth is soft-blocked, and with nothing answering it shows
        // "No Bluetooth Found - plug in a dongle" even though BlueZ has the
        // adapter powered and discoverable. We are not a GNOME session, so
        // nothing else starts gsd-rfkill; start it on our own bus. Harmless if
        // the binary is absent (DECISIONS 053).
        if (QFile::exists(QStringLiteral("/usr/libexec/gsd-rfkill")))
            launcher.launch({QStringLiteral("/usr/libexec/gsd-rfkill")}, true);

        // Answer incoming calls without the user opening the dialler first.
        // gnome-calls is the telephony UI (its ofono provider plugin talks to
        // our stack, DECISIONS 058); --daemon starts it with no window, and it
        // presents itself when a call arrives. It must go through the launcher,
        // not QProcess: started with a bare environment it aborts with "the
        // server doesn't advertise the android_wlegl global!", because without
        // LIBGL_ALWAYS_SOFTWARE/GALLIUM_DRIVER/GSK_RENDERER=cairo GTK takes the
        // hybris EGL path instead of shm (DECISIONS 030, 059).
        if (QFile::exists(QStringLiteral("/usr/bin/gnome-calls")))
            launcher.launch({QStringLiteral("gnome-calls"), QStringLiteral("--daemon")}, true);
    });

    engine.loadFromModule("LumenShell", "Main");
    return engine.rootObjects().isEmpty() ? 1 : app.exec();
}
