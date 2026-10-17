cmake_minimum_required(VERSION 3.21)
project(lumen-shell LANGUAGES CXX)

find_package(Qt6 6.5 REQUIRED COMPONENTS Gui Qml Quick WaylandCompositor DBus)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(lumen-shell main.cpp appmodel.cpp appmodel.h shellservices.h launcher.h
                             controls.h)

# Tokens and Icons are generated singletons (tools/gen-*.py).
set_source_files_properties(Tokens.qml Icons.qml Motion.qml
                            PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(lumen-shell
    URI LumenShell
    VERSION 1.0
    QML_FILES
        Main.qml
        Tokens.qml
        Icons.qml
        Icon.qml
        StatusBar.qml
        GestureStrip.qml
        Wallpaper.qml
        Favorites.qml
        AppRail.qml
        Home.qml
        AppLayer.qml
        Recents.qml
        ControlPanel.qml
        ControlTile.qml
        ControlSlider.qml
        NotificationPanel.qml
        NotificationCard.qml
        Banner.qml
        Osd.qml
        LockScreen.qml
        PowerMenu.qml
        Motion.qml
        Keyboard.qml
        Key.qml
)

# Clearing a wl_surface's role needs one private Qt member (SurfaceRoleFix in
# shellservices.h); Debian ships the private headers without a CMake package,
# so the include directories are derived from the public ones.
foreach(mod WaylandCompositor Core Gui)
    get_target_property(_inc Qt6::${mod} INTERFACE_INCLUDE_DIRECTORIES)
    list(GET _inc 0 _dir)
    if(EXISTS "${_dir}/${Qt6_VERSION}/Qt${mod}/private")
        target_include_directories(lumen-shell PRIVATE
            "${_dir}/${Qt6_VERSION}" "${_dir}/${Qt6_VERSION}/Qt${mod}")
    else()
        message(FATAL_ERROR
            "Qt private headers for ${mod} are missing. Install "
            "qt6-wayland-private-dev and qt6-base-private-dev at ${Qt6_VERSION}.")
    endif()
endforeach()

target_link_libraries(lumen-shell PRIVATE
    Qt6::Gui Qt6::Qml Qt6::Quick Qt6::WaylandCompositor Qt6::DBus)

# The lock screen authenticates through PAM. Without it the shell still runs,
# but it says so on the lock screen rather than letting anyone in.
find_library(PAM_LIBRARY pam)
find_path(PAM_INCLUDE_DIR security/pam_appl.h)
if(PAM_LIBRARY AND PAM_INCLUDE_DIR)
    target_compile_definitions(lumen-shell PRIVATE LUMEN_HAVE_PAM)
    target_include_directories(lumen-shell PRIVATE ${PAM_INCLUDE_DIR})
    target_link_libraries(lumen-shell PRIVATE ${PAM_LIBRARY})
else()
    message(WARNING "PAM not found: the shell will not be able to unlock")
endif()
