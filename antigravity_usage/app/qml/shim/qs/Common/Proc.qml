pragma Singleton
import QtQuick
import App

// No DMS, Proc.runCommand roda um processo e chama de volta com (stdout,
// exitCode). Aqui a execucao vai para o Backend, que atende o exportador em
// processo -- ver COMANDO_EXPORTADOR em backend.py. A assinatura e o contrato
// do callback sao os mesmos, entao o widget nao percebe a troca.
QtObject {
    id: proc

    property var _pendentes: ({})

    function runCommand(id, command, callback, debounceMs, timeoutMs) {
        const chave = id ? id : ("anon-" + Math.random());
        proc._pendentes[chave] = callback;
        Backend.runCommand(chave, command);
    }

    property Connections _conexao: Connections {
        target: Backend
        function onComandoConcluido(id, stdout, exitCode) {
            const cb = proc._pendentes[id];
            if (!cb)
                return;
            delete proc._pendentes[id];
            cb(stdout, exitCode);
        }
    }
}
