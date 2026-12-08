import QtQuick
import QtQuick.Window
import qs.Common
import qs.Widgets

// Cabecalho do painel: titulo, acoes e botao de fechar, com o mesmo layout do
// PopoutComponent do DankMaterialShell. A diferenca esta em closePopout: no
// DMS ele e injetado pelo container do popout; aqui, por padrao, esconde a
// janela -- o app continua vivo na bandeja.
Column {
    id: root

    property string headerText: ""
    property string detailsText: ""
    property bool showCloseButton: false
    property var closePopout: function () {
        if (Window.window)
            Window.window.hide();
    }
    property var parentPopout: null
    property alias headerActions: headerActionsLoader.sourceComponent

    readonly property int headerHeight: popoutHeader.visible ? popoutHeader.height : 0
    readonly property int detailsHeight: popoutDetails.visible ? popoutDetails.implicitHeight : 0

    spacing: 0

    Item {
        id: popoutHeader
        width: parent.width
        height: 40
        visible: root.headerText.length > 0

        StyledText {
            anchors.left: parent.left
            anchors.leftMargin: Theme.spacingS
            anchors.verticalCenter: parent.verticalCenter
            text: root.headerText
            font.pixelSize: Theme.fontSizeLarge + 4
            font.weight: Font.Bold
            color: Theme.surfaceText
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingXS

            Loader {
                id: headerActionsLoader
                anchors.verticalCenter: parent.verticalCenter
            }

            Rectangle {
                width: 32
                height: 32
                radius: 16
                visible: root.showCloseButton
                color: fecharArea.containsMouse ? Theme.errorHover : Theme.withAlpha(Theme.errorHover, 0)

                DankIcon {
                    anchors.centerIn: parent
                    name: "close"
                    size: Theme.iconSize - 4
                    color: fecharArea.containsMouse ? Theme.error : Theme.surfaceText
                }

                MouseArea {
                    id: fecharArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: {
                        if (root.closePopout)
                            root.closePopout();
                    }
                }
            }
        }
    }

    StyledText {
        id: popoutDetails
        width: parent.width
        leftPadding: Theme.spacingS
        bottomPadding: Theme.spacingS
        text: root.detailsText
        font.pixelSize: Theme.fontSizeMedium
        color: Theme.surfaceVariantText
        visible: root.detailsText.length > 0
        wrapMode: Text.WordWrap
    }
}
