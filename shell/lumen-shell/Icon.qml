import QtQuick
import QtQuick.Shapes

// One icon from the built-in set (Icons.qml, generated from the handoff).
// 24-unit grid, 2px round strokes, drawn in `color`. No other icons, no emoji
// -- design-system/README.md.
Item {
    id: icon

    property string name: ""
    property color color: Tokens.c.ink
    property real thickness: 2

    implicitWidth: 20
    implicitHeight: 20

    // Every path in the set is stroked the same way, so they can be joined
    // into one subpath list instead of one ShapePath each.
    readonly property string pathData: Icons.get(name).join(" ")

    Shape {
        anchors.fill: parent
        visible: icon.pathData !== ""
        preferredRendererType: Shape.GeometryRenderer

        ShapePath {
            strokeColor: icon.color
            strokeWidth: icon.thickness * (icon.width / Icons.grid)
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            fillColor: "transparent"

            PathSvg { path: icon.pathData }
        }
        transform: Scale {
            xScale: icon.width / Icons.grid
            yScale: icon.height / Icons.grid
        }
    }
}
