import QtQuick
import qs.Common

// Os mesmos padroes do StyledText do DMS -- o widget conta com eles: define
// wrapMode/elide so onde quer fugir do padrao, e nunca define cor nem
// alinhamento vertical nos textos comuns. A fonte Inter, que o DMS embute,
// vira a sans-serif do sistema.
Text {
    property bool isMonospace: false

    color: Theme.surfaceText
    font.pixelSize: Theme.fontSizeMedium
    font.family: isMonospace ? monoMetrica.font.family : sansMetrica.font.family
    textFormat: Text.PlainText
    wrapMode: Text.WordWrap
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering

    // FontMetrics resolve o nome real da familia generica do sistema; passar
    // "sans-serif" direto em font.family nao e portavel entre plataformas.
    property FontMetrics sansMetrica: FontMetrics {
        font.family: Qt.application.font.family
    }
    property FontMetrics monoMetrica: FontMetrics {
        font.family: "monospace"
    }
}
