pragma Singleton
import QtQuick
import App

// Do singleton Quickshell o widget usa so execDetached, para abrir o terminal
// do login. O argv ja chega pronto e por sistema (ver comandoLogin() no
// widget); aqui e so o disparo.
QtObject {
    function execDetached(command) {
        Backend.execDetached(command);
    }
}
