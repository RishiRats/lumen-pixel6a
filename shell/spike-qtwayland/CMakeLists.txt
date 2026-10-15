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
