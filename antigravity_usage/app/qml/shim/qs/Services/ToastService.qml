pragma Singleton
import QtQuick
import App

// O DMS tem uma fila de toasts propria; fora dele a mensagem vira notificacao
// do sistema, emitida pelo host (ver host.py).
QtObject {
    function showInfo(mensagem) {
        Backend.toastPedido(mensagem);
    }

    function showError(mensagem) {
        Backend.toastPedido(mensagem);
    }
}
