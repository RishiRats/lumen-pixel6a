cmake_minimum_required(VERSION 3.21)
project(lumen-shell-spike LANGUAGES CXX)

find_package(Qt6 6.5 REQUIRED COMPONENTS Gui Qml Quick WaylandCompositor DBus)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(lumen-shell-spike main.cpp appmodel.cpp appmodel.h shellservices.h)
qt_add_qml_module(lumen-shell-spike
    URI LumenSpike
    VERSION 1.0
    QML_FILES Main.qml Tile.qml AppList.qml StatusBar.qml NotificationPanel.qml LockScreen.qml Keyboard.qml
)
# Clearing a wl_surface's role needs one private Qt member (SurfaceRoleFix in
# shellservices.h). Debian ships the private headers (qt6-wayland-private-dev,
# qt6-base-private-dev) without a CMake package for them, so the private
# include directories are derived from the public ones -- they are the same
# path plus the Qt version. Private API is version-locked: those packages must
# match libqt6waylandcompositor6 and libqt6core6t64 exactly.
foreach(mod WaylandCompositor Core Gui)
    get_target_property(_inc Qt6::${mod} INTERFACE_INCLUDE_DIRECTORIES)
    list(GET _inc 0 _dir)
    if(EXISTS "${_dir}/${Qt6_VERSION}/Qt${mod}/private")
        target_include_directories(lumen-shell-spike PRIVATE
            "${_dir}/${Qt6_VERSION}" "${_dir}/${Qt6_VERSION}/Qt${mod}")
    else()
        message(FATAL_ERROR
            "Qt private headers for ${mod} are missing (${_dir}/${Qt6_VERSION}). "
            "Install qt6-wayland-private-dev and qt6-base-private-dev at exactly ${Qt6_VERSION}.")
    endif()
endforeach()

# The lock screen authenticates through PAM. Where PAM is missing (a bare dev
# container) the shell builds without it and refuses to lock, rather than
# shipping a lock screen that cannot check anything.
find_library(PAM_LIBRARY pam)
find_path(PAM_INCLUDE_DIR security/pam_appl.h)
if(PAM_LIBRARY AND PAM_INCLUDE_DIR)
    target_compile_definitions(lumen-shell-spike PRIVATE LUMEN_HAVE_PAM)
    target_include_directories(lumen-shell-spike PRIVATE ${PAM_INCLUDE_DIR})
    target_link_libraries(lumen-shell-spike PRIVATE ${PAM_LIBRARY})
else()
    message(WARNING "PAM not found: the shell will not be able to lock")
endif()

target_link_libraries(lumen-shell-spike PRIVATE
    Qt6::Gui Qt6::Qml Qt6::Quick Qt6::WaylandCompositor Qt6::DBus)
