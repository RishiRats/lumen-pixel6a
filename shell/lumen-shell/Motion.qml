pragma Singleton
import QtQuick

// How the shell moves, in one place, from the brand book:
//
//   "Panels follow your finger up from the corner they came from, then settle
//    in ~220ms with a small overshoot (cubic-bezier(.2,.9,.3,1.15)) ... The
//    rail peek appears in 120ms ... Unlocking fades the lock screen out while
//    home rises 16px into place (240ms) ... With reduced motion, use a plain
//    120ms fade. No looping animation."
//
// Every duration and curve in the shell comes from here so reduced motion is
// one switch rather than a hunt through the QML.
QtObject {
    id: motion

    // Set by the shell at startup: LUMEN_REDUCED_MOTION, or the desktop's
    // enable-animations when something answers for it.
    readonly property bool reduced: reducedMotion

    // Panels: launcher-less now, but control panel, notifications and recents.
    readonly property int panel: reduced ? 120 : 220
    readonly property var panelEasing: reduced
        ? [0.25, 0.1, 0.25, 1, 1, 1]                 // a plain ease, no overshoot
        : [0.2, 0.9, 0.3, 1.15, 1, 1]                // the handoff's settle

    // The rail's peek, and anything else that is a change of mind rather than
    // a surface arriving.
    readonly property int peek: reduced ? 120 : 160

    // Unlocking: the lock fades while home rises into place.
    readonly property int unlock: reduced ? 120 : 240
    readonly property real unlockRise: reduced ? 0 : 16

    // Banners and the OSD: both fade, and the OSD holds for about a second
    // and a half.
    readonly property int notice: reduced ? 120 : 180
    readonly property int osdHold: 1600

    // Small state changes: a press, a highlight, a switch sliding over.
    readonly property int quick: reduced ? 0 : 120
}
