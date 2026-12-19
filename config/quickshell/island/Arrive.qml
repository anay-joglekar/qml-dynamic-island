import QtQuick

// A row's entrance when calendar data has just come in: it fades in and rises, each a beat after the one above, in step
// with the panel growing to hold it. Rows rebuilt for any other reason (the clock ticking, typing a search, switching
// tabs) appear as they are. The row binds its opacity and a small y offset to `t`.
Item {
    id: arrive
    property int order: 0
    property real t: 1
    visible: false

    SequentialAnimation {
        id: anim
        PauseAnimation { duration: 30 + Math.min(arrive.order, 7) * 45 }
        NumberAnimation { target: arrive; property: "t"; to: 1; duration: 260; easing.type: Easing.OutCubic }
    }
    Component.onCompleted: if (Date.now() - CalendarState.arrivedAt < 200) { t = 0; anim.restart(); }
}
