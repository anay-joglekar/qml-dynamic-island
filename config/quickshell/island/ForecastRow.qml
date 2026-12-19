import QtQuick
import "root:/theme"
import "root:/bar"

// Left side, below the weather stat — a few days' forecast. Same visual
// language as the date carousel on the right (compact fixed-width columns,
// same small type scale), showing forecast icon + hi temp per day instead
// of a date.
Row {
    id: root
    spacing: 8

    // Material Symbol path for a forecast day's condition — always the
    // daytime variant (a forecast day has no single "now" to be night for).
    function condMatPath(c) {
        c = String(c || "").toLowerCase();
        if (/thunder|storm/.test(c))       return Icons.weatherThunderstorm;
        if (/hail|sleet/.test(c))          return Icons.weatherHail;
        if (/snow|blizzard|ice/.test(c))   return Icons.weatherSnow;
        if (/rain|drizzle|shower/.test(c)) return Icons.weatherRain;
        if (/fog|mist|haze|smoke/.test(c)) return Icons.weatherFoggy;
        if (/overcast/.test(c))            return Icons.weatherCloud;
        if (/partly|cloud/.test(c))        return Icons.weatherPartlyCloudyDay;
        return Icons.weatherClearDay;
    }
    function dayLabel(dateStr, idx) {
        if (idx === 0) return "TDY";
        if (idx === 1) return "TMR";
        var d = new Date(dateStr);
        return isNaN(d.getTime()) ? "" : d.toLocaleDateString(Qt.locale(), "ddd").charAt(0).toUpperCase();
    }

    Repeater {
        model: SysState.weatherDays
        delegate: Column {
            required property var modelData
            required property int index
            width: 22
            spacing: 1

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.dayLabel(modelData.date, index)
                color: Theme.fg2
                font.family: Theme.fontFamily
                font.pixelSize: 9
                font.weight: Font.Medium
            }
            MaterialIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                path: root.condMatPath(modelData.cond)
                size: 11
                color: Theme.fg1
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: modelData.hi + "°"
                color: Theme.fg0
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.Medium
            }
        }
    }
}
