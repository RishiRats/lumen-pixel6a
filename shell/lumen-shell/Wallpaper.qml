import QtQuick
import QtQuick.Shapes

// Lumen's dusk landscape, drawn from the wall-* tokens so it recolours with
// the theme, or the user's own picture when Settings has one. Either way the
// `shade` fade goes on top so clock and favourites stay readable.
//
// Geometry is the handoff's: a 400x760 frame, scaled to cover.
// The landscape is gradients, 16 circles and three filled Bezier paths. With a
// semi-transparent scrim or panel over it, every animation frame would redraw
// all of that in software. It only changes when the theme or picture changes,
// so it is cached as a texture and composited instead.
Item {
    id: wall

    layer.enabled: true
    layer.smooth: true

    property url source: ""          // org.gnome.desktop.background picture-uri
    readonly property real frameW: 400
    readonly property real frameH: 760
    readonly property real cover: Math.max(width / frameW, height / frameH)

    Rectangle { anchors.fill: parent; color: Tokens.c.base }

    Image {
        id: picture
        anchors.fill: parent
        source: wall.source
        fillMode: Image.PreserveAspectCrop
        visible: status === Image.Ready
        asynchronous: true
    }

    Item {   // the default landscape
        anchors.centerIn: parent
        width: wall.frameW
        height: wall.frameH
        scale: wall.cover
        // The landscape stays up until a picture has actually decoded, so a
        // format Qt cannot read -- GNOME ships .jxl and .svg wallpapers --
        // leaves the phone looking like Lumen rather than looking broken.
        visible: !picture.visible

        Rectangle {   // sky
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.1; color: Tokens.c.wallSky }
                GradientStop { position: 0.5; color: Tokens.c.wallGlow }
            }
        }

        Repeater {   // stars: every third one is bigger
            model: [[38,64],[92,128],[150,48],[214,96],[262,40],[330,118],[372,70],
                    [60,212],[120,250],[188,180],[248,226],[352,186],[24,290],
                    [210,280],[170,300],[96,310]]
            Rectangle {
                readonly property real r: index % 3 ? 0.9 : 1.4
                x: modelData[0] - r; y: modelData[1] - r
                width: r * 2; height: r * 2; radius: r
                color: Tokens.c.wallStar
            }
        }

        Rectangle {   // moon
            x: 318 - 18; y: 272 - 18
            width: 36; height: 36; radius: 18
            color: Tokens.c.wallMoon
        }

        Shape {   // three ridges
            anchors.fill: parent
            preferredRendererType: Shape.GeometryRenderer

            ShapePath {
                fillColor: Tokens.c.wallFar
                strokeColor: "transparent"
                PathSvg { path: "M0 380 C 40 362 82 318 128 332 S 206 292 256 314 S 338 360 400 338 L400 760 L0 760 Z" }
            }
            ShapePath {
                fillColor: Tokens.c.wallMid
                strokeColor: "transparent"
                PathSvg { path: "M0 446 C 52 420 104 408 156 432 S 246 478 300 446 S 370 410 400 424 L400 760 L0 760 Z" }
            }
            ShapePath {
                fillColor: Tokens.c.wallNear
                strokeColor: "transparent"
                PathSvg { path: "M0 520 C 64 494 128 500 190 526 S 302 560 400 506 L400 760 L0 760 Z" }
            }
        }
    }

    // shade: bottom edge up to mid-screen, plus a band under the status bar
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.52; color: "transparent" }
            GradientStop { position: 0.88; color: Tokens.c.shade }
            GradientStop { position: 1.0;  color: Tokens.c.shade }
        }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 56
        gradient: Gradient {
            GradientStop { position: 0.0; color: Tokens.c.shade }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
}
