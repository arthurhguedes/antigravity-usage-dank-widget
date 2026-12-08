pragma Singleton
import QtQuick
import App

// Reproduz do Theme do DankMaterialShell apenas o que o widget consome: 14
// cores, 4 espacamentos, 3 tamanhos de fonte e withAlpha(). O DMS deriva a
// paleta do papel de parede via matugen; fora dele nao existe essa fonte,
// entao aqui a paleta e fixa e segue so o claro/escuro do sistema.
QtObject {
    id: theme

    readonly property bool isLightMode: !Backend.escuro

    readonly property color surface: isLightMode ? "#fdfbff" : "#131316"
    readonly property color surfaceContainerLow: isLightMode ? "#f4f2f7" : "#1b1b1f"
    readonly property color surfaceContainerHigh: isLightMode ? "#e8e6ec" : "#292a2f"
    readonly property color surfaceContainerHighest: isLightMode ? "#e2e0e6" : "#34353a"
    readonly property color surfaceText: isLightMode ? "#1b1b1f" : "#e4e2e6"
    readonly property color surfaceVariantText: isLightMode ? "#5c5e66" : "#8f9099"
    readonly property color outline: isLightMode ? "#76777f" : "#46474d"
    readonly property color primary: isLightMode ? "#0b57d0" : "#a8c7fa"
    readonly property color primaryText: isLightMode ? "#ffffff" : "#06305d"
    readonly property color error: isLightMode ? "#b3261e" : "#f2b8b5"
    readonly property color warning: isLightMode ? "#e07a00" : "#ff9800"
    readonly property color success: isLightMode ? "#2e7d32" : "#4caf50"
    readonly property color errorHover: withAlpha(error, 0.12)

    readonly property real iconSize: 24
    readonly property real cornerRadius: 12
    readonly property real spacingXS: 4
    readonly property real spacingS: 8
    readonly property real spacingM: 12
    readonly property real spacingL: 16
    readonly property real fontSizeSmall: 12
    readonly property real fontSizeMedium: 14
    readonly property real fontSizeLarge: 16

    readonly property int shortDuration: 150
    readonly property int standardEasing: Easing.OutCubic

    function withAlpha(c, a) {
        if (!c || c.r === undefined)
            return Qt.rgba(0, 0, 0, 0);
        return Qt.rgba(c.r, c.g, c.b, a);
    }
}
