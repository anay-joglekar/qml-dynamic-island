import QtQuick
import "root:/theme"
import "alarms.js" as Alarms

// Page 1 of the timer panel: the alarms (Super+Shift+A), round a 24-hour dial (island/AlarmDial.qml). One alarm at a time
// sits in the middle of the ring; the others are the dots on it. The panel hugs the ring and its four corners hold the
// rest: the alarm mark and (on an alarm) the plus above, the shown alarm's bin and switch below. In the form the lower
// two are Cancel and save, while one rings Snooze and Stop. The keys are AlarmState.key().
Item {
    id: root

    readonly property color accent: "#d9483f"
    readonly property color picked: Qt.rgba(0.85, 0.28, 0.25, 0.4)
    // the corners' centres sit on the centre of the panel's own corner arcs; the ring is midway between the rows
    readonly property real leftX: Theme.notchFlare + 30
    readonly property real rightX: width - leftX
    readonly property real headY: 36                           // clear of the page dots
    readonly property real footY: AlarmState.panelH - 30
    readonly property real cy: (headY + footY) / 2              // the ring's centre
    readonly property bool listing: AlarmState.view === "list"
    readonly property bool editing: AlarmState.view === "edit"
    readonly property bool ringing: AlarmState.view === "ring"
    readonly property var one: listing && AlarmState.sel >= 0 && AlarmState.sel < AlarmState.alarms.length ? AlarmState.alarms[AlarmState.sel] : null
    readonly property bool armed: one !== null && AlarmState.delId === one.id
    readonly property int oneMin: !one ? -1 : one.on && one.snooze > 0 ? Alarms.minuteOf(one.snooze) : one.h * 60 + one.m
    property var last: null                                     // the alarm last shown: it is still read while it fades out
    onOneChanged: if (one) last = one
    Component.onCompleted: if (one) last = one
    readonly property bool onPlus: AlarmState.sel < 0 || AlarmState.sel >= AlarmState.alarms.length     // holds while the form takes over
    property real shownAmt: one ? 1 : 0
    Behavior on shownAmt { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    AlarmDial {
        id: ring
        x: (parent.width - width) / 2; y: root.cy - height / 2
        now: Alarms.minuteOf(AlarmState.now)
        knob: root.editing ? AlarmState.timeMin : root.oneMin
        sweep: root.editing || (root.one !== null && root.one.on)
        ringing: root.ringing
        turnable: root.editing
        marks: AlarmState.alarms.map((a, i) => ({ min: a.h * 60 + a.m, on: a.on, sel: root.listing && AlarmState.sel === i }))
               .filter((x, i) => !(root.editing && AlarmState.alarms[i].id === AlarmState.editId))
        onPicked: (i) => { if (root.listing) { AlarmState.sel = i; AlarmState.spot = 0; } }
        onTurned: (m) => AlarmState.setTime(m)
        onWheeled: (d) => { if (root.editing) AlarmState.turn(d * 5); else if (root.listing) AlarmState.step(d); }
    }

    MaterialIcon { x: root.leftX - width / 2; y: root.headY - height / 2; path: Icons.alarm; size: 18; color: root.ringing ? root.accent : "#ffffff" }

    // ── one alarm ─────────────────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        opacity: root.listing ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        Item {
            id: face
            x: (parent.width - width) / 2; y: root.cy - height / 2
            width: 124; height: 100
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (root.one) AlarmState.edit(AlarmState.sel); else AlarmState.addSoon(); } }
            Item {
                opacity: root.shownAmt
                visible: opacity > 0.01
                scale: 0.92 + 0.08 * root.shownAmt
                anchors.fill: parent
                readonly property var shown: root.last ? Alarms.clock(root.last.h, root.last.m) : { time: "", ap: "" }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 8; width: Math.min(implicitWidth, 104); elide: Text.ElideRight
                    text: root.last ? root.last.label : ""
                    color: Qt.rgba(1, 1, 1, 0.6)
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 24
                    spacing: 3
                    opacity: root.last && root.last.on ? 1 : 0.4
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Text {
                        id: bigTime
                        text: parent.parent.shown.time
                        color: "#ffffff"
                        font.family: Theme.fontFamily; font.pixelSize: 36; font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        anchors.baseline: bigTime.baseline
                        text: parent.parent.shown.ap
                        color: "#ffffff"
                        font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 69
                    text: !root.last ? "" : root.armed ? "Remove?" : !root.last.on ? "Off"
                        : root.last.snooze > 0 ? "Snoozed to " + Alarms.clockText(root.last.snooze)
                        : Alarms.until(Alarms.dueAt(root.last) - AlarmState.now)
                    color: root.last && (root.armed || root.last.on && root.last.snooze > 0) ? root.accent : Qt.rgba(1, 1, 1, root.last && root.last.on ? 0.9 : 0.5)
                    font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 85; width: Math.min(implicitWidth, 96); elide: Text.ElideRight
                    text: root.last ? Alarms.daysText(root.last.days) : ""
                    color: Qt.rgba(1, 1, 1, 0.4)
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium
                }
            }
        }
        // The plus in the middle, on its own or having flown in from the corner (`t`: 0 in the corner, 1 in the middle)
        AlarmAdd {
            id: bigPlus
            property real t: 1
            visible: root.onPlus
            x: root.rightX + (root.width / 2 - root.rightX) * t - width / 2
            y: root.headY + (root.cy - root.headY) * t - height / 2
            scale: 0.58 + 0.42 * t
            picked: AlarmState.opening
            eased: !AlarmState.flying                          // it leaves the corner already white
            Rectangle {                                        // the corner button's disc, left behind on the way
                z: -1
                anchors.centerIn: parent
                width: 34 / bigPlus.scale; height: width; radius: width / 2
                color: Qt.rgba(0.85, 0.28, 0.25, 0.4)
                opacity: 1 - bigPlus.t
            }
            NumberAnimation { id: flight; target: bigPlus; property: "t"; from: 0; to: 1; duration: AlarmState.flightMs; easing.type: Easing.InOutCubic }
            Connections {
                target: AlarmState
                function onFlyingChanged() { if (AlarmState.flying) { bigPlus.t = 0; flight.restart(); } else { flight.stop(); bigPlus.t = 1; } }
            }
        }
        AlarmDisc {
            visible: !root.onPlus                            // otherwise the middle of the ring is the plus
            x: root.rightX - width / 2; y: root.headY - height / 2
            lit: AlarmState.spot === 3
            onTapped: AlarmState.addFly()
            AlarmAdd { anchors.centerIn: parent; px: 15; picked: true }
        }
        // the shown alarm's switch, and its bin across from it
        Item {
            opacity: root.shownAmt
            visible: opacity > 0.01
            enabled: root.one !== null
            x: root.rightX - width + height / 2; y: root.footY - height / 2      // its round end shares the corner's centre
            width: 36; height: 18
            Rectangle {                                       // picked with the keys
                anchors.fill: parent; anchors.margins: -4; radius: height / 2
                color: "transparent"
                border.width: 1.5; border.color: "#ffffff"
                opacity: AlarmState.spot === 1 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 110 } }
            }
            Rectangle {
                anchors.fill: parent; radius: 9
                color: root.last && root.last.on ? root.accent : Qt.rgba(1, 1, 1, 0.18)
                Behavior on color { ColorAnimation { duration: 150 } }
                Rectangle {
                    width: 14; height: 14; radius: 7; y: 2
                    x: root.last && root.last.on ? 20 : 2
                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    color: "#ffffff"
                }
            }
            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: AlarmState.setOn(AlarmState.sel) }
        }
        AlarmDisc {
            opacity: root.shownAmt
            visible: opacity > 0.01 && !root.armed
            enabled: root.one !== null
            x: root.leftX - width / 2; y: root.footY - height / 2
            path: Icons.trash
            lit: AlarmState.spot === 2
            onTapped: AlarmState.arm(AlarmState.sel)
        }
        ConfirmButtons {
            visible: root.armed
            x: root.leftX - width / 2; y: root.footY - height / 2
            onAccepted: AlarmState.commit()
            onRejected: AlarmState.disarm()
        }
    }

    // ── the form ──────────────────────────────────────────────────────────────────────────
    Item {
        id: form
        anchors.fill: parent
        property real s: root.editing ? 1 : 0.9
        Behavior on s { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        transform: Scale { origin.x: root.width / 2; origin.y: root.cy; xScale: form.s; yScale: form.s }
        opacity: root.editing ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        // the label, over the time
        Item {
            id: labelBox
            x: (parent.width - width) / 2; y: root.cy - 48
            width: 100; height: 18
            clip: true
            TextMetrics { id: before; font: typed.font; text: AlarmState.flabel.slice(0, AlarmState.flabelCur) }
            readonly property real textX: Math.max(0, (width - typed.implicitWidth) / 2) - Math.max(0, before.advanceWidth - width + 4)
            Rectangle { visible: AlarmState.flabelSel; x: typed.x; width: typed.width; height: 15; anchors.verticalCenter: parent.verticalCenter; radius: 3; color: root.picked }
            Text {
                id: typed
                x: labelBox.textX; anchors.verticalCenter: parent.verticalCenter
                text: AlarmState.flabel !== "" ? AlarmState.flabel : "Label"
                color: AlarmState.flabel !== "" ? "#ffffff" : AlarmState.field === 4 ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(1, 1, 1, 0.3)
                font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold
            }
            Rectangle {
                visible: AlarmState.field === 4
                x: AlarmState.flabel !== "" ? labelBox.textX + before.advanceWidth : labelBox.textX - 3
                width: 1.5; height: 13; radius: 1; color: root.accent
                anchors.verticalCenter: parent.verticalCenter
                SequentialAnimation on opacity { id: blink; running: root.editing && AlarmState.field === 4; loops: Animation.Infinite
                    PropertyAction { value: 1 } PauseAnimation { duration: 530 } PropertyAction { value: 0 } PauseAnimation { duration: 470 } }
                Connections { target: AlarmState; function onFlabelChanged() { if (blink.running) blink.restart(); } function onFlabelCurChanged() { if (blink.running) blink.restart(); } }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: AlarmState.setField(4) }
        }
        Row {
            id: timeRow
            x: (parent.width - width) / 2; y: root.cy - 27
            spacing: 1
            AlarmTimeBox { id: hourBox; part: 0; text: AlarmState.fh }
            Text {
                anchors.baseline: hourBox.baseline
                text: ":"
                color: "#ffffff"
                font.family: Theme.fontFamily; font.pixelSize: 34; font.weight: Font.DemiBold
            }
            AlarmTimeBox { part: 1; text: Alarms.pad(AlarmState.fm) }
            Item { width: 3; height: 1 }
            AlarmTimeBox { anchors.baseline: hourBox.baseline; part: 2; px: 13; text: AlarmState.fpm ? "PM" : "AM" }
        }
        // the days: picked ones white with a red dot under them
        Row {
            x: (parent.width - width) / 2; y: root.cy + 22
            Repeater {
                model: ["M", "T", "W", "T", "F", "S", "S"]
                Item {
                    id: day
                    required property string modelData
                    required property int index
                    readonly property bool set: (AlarmState.fdays & (1 << index)) !== 0
                    readonly property bool under: AlarmState.field === 3 && AlarmState.fday === index
                    width: 18; height: 25
                    Rectangle {
                        width: 18; height: 18; radius: 9
                        color: day.under ? root.picked : Qt.rgba(1, 1, 1, dayMa.containsMouse ? 0.12 : 0)
                    }
                    // centred on the letter's own ink: a text box has uneven room above and below, and beside some letters
                    TextMetrics { id: ink; font: letter.font; text: letter.text }
                    Text {
                        id: letter
                        x: 9 - ink.tightBoundingRect.x - ink.tightBoundingRect.width / 2
                        y: 9 - baselineOffset - ink.tightBoundingRect.y - ink.tightBoundingRect.height / 2
                        text: day.modelData
                        color: day.set || day.under ? "#ffffff" : Qt.rgba(1, 1, 1, 0.32)
                        font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Bold
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 20; width: 4; height: 4; radius: 2
                        color: root.accent
                        scale: day.set ? 1 : 0
                        visible: scale > 0.01
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                    }
                    MouseArea { id: dayMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { AlarmState.setField(3); AlarmState.toggleDay(day.index); } }
                }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.cy + 50
            text: Alarms.until(AlarmState.formNext - AlarmState.now)
            color: Qt.rgba(1, 1, 1, 0.45)
            font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium
        }
        AlarmDisc {
            x: root.leftX - width / 2; y: root.footY - height / 2
            path: "m256-200-56-56 224-224-224-224 56-56 224 224 224-224 56 56-224 224 224 224-56 56-224-224-224 224Z"
            lit: AlarmState.field === 5
            onTapped: AlarmState.cancel()
        }
        AlarmDisc {
            x: root.rightX - width / 2; y: root.footY - height / 2
            path: "M382-240 154-468l57-57 171 171 367-367 57 57-424 424Z"; glyph: 18
            lit: AlarmState.field === 6
            onTapped: AlarmState.save()
        }
    }

    // ── ringing ───────────────────────────────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        opacity: root.ringing ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        // rings spreading from the middle
        Repeater {
            model: 2
            Rectangle {
                id: pulse
                required property int index
                property real t: 0
                width: 120 + 52 * t; height: width; radius: width / 2
                x: (root.width - width) / 2; y: root.cy - height / 2
                color: "transparent"
                border.width: 1.5; border.color: root.accent
                opacity: 0.55 * (1 - t)
                SequentialAnimation on t {
                    running: root.ringing
                    PauseAnimation { duration: pulse.index * 700 }
                    NumberAnimation { from: 0; to: 1; duration: 1400; loops: Animation.Infinite; easing.type: Easing.OutCubic }
                }
            }
        }
        Column {
            x: (parent.width - width) / 2; y: root.cy - height / 2
            spacing: 0
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Alarms.clock(new Date(AlarmState.now).getHours(), new Date(AlarmState.now).getMinutes()).time
                color: "#ffffff"
                font.family: Theme.fontFamily; font.pixelSize: 40; font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, 110); elide: Text.ElideRight
                text: AlarmState.ringLabel
                color: root.accent
                font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
            }
        }
        TimerPill { x: Theme.notchFlare + 12; y: root.footY + 4 - height / 2; width: 62; height: 28; radius: 14; label: "Snooze"; selected: AlarmState.ringSel === 1; onClicked: AlarmState.snooze() }
        TimerPill { x: parent.width - Theme.notchFlare - 12 - width; y: root.footY + 4 - height / 2; width: 62; height: 28; radius: 14; label: "Stop"; selected: AlarmState.ringSel === 2; onClicked: AlarmState.stop() }
    }
}
