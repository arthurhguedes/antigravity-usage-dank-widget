import QtQuick
import qs.Common

// Botao redondo de icone. Do DankActionButton do DMS o widget usa iconName,
// buttonSize, iconColor/iconSize e o sinal clicked; o resto (tooltip, estados
// de foco) nao aparece aqui.
Item {
    id: root

    property string iconName: ""
    property int buttonSize: 32
    property int iconSize: Math.round(buttonSize * 0.6)
    property color iconColor: Theme.surfaceText
    property color backgroundColor: "transparent"
    property bool circular: true
    property var tooltipText: null

    signal clicked
    signal entered
    signal exited

    implicitWidth: buttonSize
    implicitHeight: buttonSize

    Rectangle {
        id: fundo
        anchors.fill: parent
        radius: root.circular ? width / 2 : Theme.cornerRadius
        color: area.pressed ? Theme.withAlpha(root.iconColor, 0.18) : (area.containsMouse ? Theme.withAlpha(root.iconColor, 0.10) : root.backgroundColor)

        Behavior on color {
            ColorAnimation {
                duration: Theme.shortDuration
            }
        }
    }

    DankIcon {
        anchors.centerIn: parent
        name: root.iconName
        size: root.iconSize
        color: root.iconColor
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
        onEntered: root.entered()
        onExited: root.exited()
    }
}
