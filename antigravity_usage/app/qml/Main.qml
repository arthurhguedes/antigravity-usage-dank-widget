import QtQuick
import QtQuick.Window
import App
import qs.Common

Window {
    id: janela

    readonly property var widget: carregador.item
    readonly property real alturaConteudo: conteudo.item ? conteudo.item.implicitHeight : (widget ? widget.popoutHeight : 620)

    width: widget ? widget.popoutWidth : 400
    height: Math.min(cabecalho.height + alturaConteudo, Screen.desktopAvailableHeight * 0.9)
    minimumWidth: 320
    minimumHeight: 240
    title: "Antigravity Usage"
    color: Theme.surface

    Loader {
        id: carregador
        source: Backend.widgetUrl
    }

    Rectangle {
        id: cabecalho
        width: parent.width
        height: 38
        color: Theme.surfaceContainerLow
        z: 1

        Loader {
            anchors.left: parent.left
            anchors.leftMargin: Theme.spacingM
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: janela.widget ? janela.widget.horizontalBarPill : null
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Theme.withAlpha(Theme.outline, 0.35)
        }
    }

    Flickable {
        id: rolagem
        anchors.top: cabecalho.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentWidth: width
        contentHeight: janela.alturaConteudo
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Loader {
            id: conteudo
            width: rolagem.width
            height: janela.alturaConteudo
            sourceComponent: janela.widget ? janela.widget.popoutContent : null
        }
    }

    Rectangle {
        id: indicador
        anchors.right: parent.right
        anchors.rightMargin: 2
        width: 4
        radius: 2
        color: Theme.withAlpha(Theme.surfaceVariantText, 0.5)
        visible: rolagem.contentHeight > rolagem.height
        y: cabecalho.height + (rolagem.contentY / rolagem.contentHeight) * rolagem.height
        height: Math.max(24, (rolagem.height / rolagem.contentHeight) * rolagem.height)
        opacity: rolagem.moving ? 0.9 : 0.35

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.shortDuration
            }
        }
    }
}
