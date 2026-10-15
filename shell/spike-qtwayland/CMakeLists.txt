cmake_minimum_required(VERSION 3.21)
project(lumen-shell-spike LANGUAGES CXX)

find_package(Qt6 6.5 REQUIRED COMPONENTS Gui Qml Quick WaylandCompositor DBus)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(lumen-shell-spike main.cpp appmodel.cpp appmodel.h shellservices.h)
qt_add_qml_module(lumen-shell-spike
    URI LumenSpike
    VERSION 1.0
    QML_FILES Main.qml Tile.qml AppList.qml StatusBar.qml NotificationPanel.qml
)
target_link_libraries(lumen-shell-spike PRIVATE
    Qt6::Gui Qt6::Qml Qt6::Quick Qt6::WaylandCompositor Qt6::DBus)
