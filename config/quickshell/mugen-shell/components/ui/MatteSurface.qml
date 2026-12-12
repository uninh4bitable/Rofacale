import QtQuick
import "../../lib" as Theme

Rectangle {
    property real cornerRadius: 16
    radius: Theme.Style.radius(cornerRadius)
    color: "#070608"
    border.width: 0
}
