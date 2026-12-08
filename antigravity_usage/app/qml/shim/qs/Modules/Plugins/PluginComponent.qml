import QtQuick
import App

// Base que o widget herda. No DMS ela desenha a pilula na barra e abre o
// popout num layer-shell do Wayland; nada disso existe fora do Quickshell,
// entao aqui ela e so o contrato de dados -- quem monta a janela e a bandeja
// e o Main.qml, lendo popoutContent e horizontalBarPill deste objeto.
Item {
    id: root

    property string pluginId: ""
    property var pluginService: Backend
    property var pluginData: ({})
    property var variants: []

    property Component horizontalBarPill: null
    property Component verticalBarPill: null
    property Component popoutContent: null
    property real popoutWidth: 400
    property real popoutHeight: 0

    property string visibilityCommand: ""
    property int visibilityInterval: 0
    property bool conditionVisible: true

    // No DMS o tamanho do icone sai da espessura da barra. Sem barra, o valor
    // e o que o proprio DMS produz numa barra de 48px, para a pilula sair com
    // a mesma proporcao nos dois hosts.
    readonly property int iconSize: 20
    readonly property int iconSizeLarge: 24

    readonly property bool isVertical: false

    // O widget nao tem tamanho proprio: o Main.qml instancia os Components que
    // ele expoe. Sem isto o Item ocuparia espaco na janela.
    width: 0
    height: 0
    visible: false

    Component.onCompleted: loadPluginData()

    function loadPluginData() {
        root.pluginData = Backend.pluginData;
    }

    function checkVisibility() {
        root.conditionVisible = true;
    }

    function setVisibilityOverride(visivel) {}

    function clearVisibilityOverride() {}

    property Connections _conf: Connections {
        target: Backend
        function onPluginDataChanged() {
            root.loadPluginData();
        }
    }
}
