pragma Singleton
import QtQuick
import App

// No Quickshell, Paths.home vem como URL ("file:///home/voce") e strip() a
// converte em caminho de sistema. Aqui o Backend ja devolve o caminho pronto,
// entao strip() e identidade -- mantida so para o widget nao precisar saber
// em qual host esta.
QtObject {
    readonly property string home: Backend.home()

    function strip(p) {
        return String(p).replace(/^file:\/\//, "");
    }
}
