"""Ponte entre o QML e o `antigravity_usage.core`, exposta como singleton `Backend`."""
import json
import os
from pathlib import Path
import subprocess
import sys

from PySide6.QtCore import (
    Property,
    QObject,
    QRunnable,
    QStandardPaths,
    QThreadPool,
    QUrl,
    Signal,
    Slot,
)
from PySide6.QtQml import QmlNamedElement, QmlSingleton

from antigravity_usage import core

QML_IMPORT_NAME = "App"
QML_IMPORT_MAJOR_VERSION = 1

WIDGET_QML = (
    Path(__file__).resolve().parents[2]
    / "dankmaterialshell"
    / "AntigravityUsage"
    / "AntigravityUsageWidget.qml"
)

COMANDO_EXPORTADOR = "antigravity-usage-json"

CREATE_NO_WINDOW = 0x08000000 if sys.platform == "win32" else 0


class _Coleta(QRunnable):
    """Executa `core.coletar()` em thread de trabalho para nao travar a UI."""

    def __init__(self, backend, ident, force=False):
        super().__init__()
        self._backend = backend
        self._ident = ident
        self._force = force

    def run(self):
        try:
            saida, codigo = (
                json.dumps(core.coletar(force=self._force), ensure_ascii=False),
                0,
            )
        except Exception as e:  # noqa: BLE001
            saida, codigo = f"{type(e).__name__}: {e}", 1
        try:
            self._backend.comandoConcluido.emit(self._ident, saida, codigo)
        except RuntimeError:
            # O app pode encerrar antes de uma coleta em segundo plano terminar.
            pass


@QmlNamedElement("Backend")
@QmlSingleton
class Backend(QObject):
    comandoConcluido = Signal(str, str, int)
    pluginDataChanged = Signal()
    toastPedido = Signal(str)
    temaSistemaChanged = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._pool = QThreadPool.globalInstance()
        self._config_path = self._descobrir_config_path()
        self._plugin_data = self._carregar_config()
        self._escuro = True

    @staticmethod
    def _descobrir_config_path():
        base = QStandardPaths.writableLocation(
            QStandardPaths.StandardLocation.AppConfigLocation
        )
        return os.path.join(base or os.path.expanduser("~"), "settings.json")

    def _carregar_config(self):
        try:
            with open(self._config_path, "r", encoding="utf-8") as f:
                dados = json.load(f)
            return dados if isinstance(dados, dict) else {}
        except (OSError, json.JSONDecodeError):
            return {}

    @Property(str, constant=True)
    def widgetUrl(self):
        return QUrl.fromLocalFile(str(WIDGET_QML)).toString()

    @Property("QVariant", notify=pluginDataChanged)
    def pluginData(self):
        return dict(self._plugin_data)

    @Property(bool, notify=temaSistemaChanged)
    def escuro(self):
        return self._escuro

    def definir_escuro(self, escuro):
        if escuro != self._escuro:
            self._escuro = escuro
            self.temaSistemaChanged.emit()

    @Slot(str, str, "QVariant")
    def savePluginData(self, plugin_id, chave, valor):
        self._plugin_data[chave] = valor
        os.makedirs(os.path.dirname(self._config_path), exist_ok=True)
        tmp = self._config_path + ".tmp"
        try:
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(self._plugin_data, f, indent=2)
            os.replace(tmp, self._config_path)
        except OSError:
            pass
        self.pluginDataChanged.emit()

    @Slot(str, "QVariantList")
    def runCommand(self, ident, comando):
        argv = [str(a) for a in (comando or [])]
        if argv and os.path.basename(argv[0]).startswith(COMANDO_EXPORTADOR):
            force = "--force" in argv[1:]
            self._pool.start(_Coleta(self, ident, force=force))
            return
        try:
            r = subprocess.run(
                argv,
                capture_output=True,
                text=True,
                timeout=30,
                creationflags=CREATE_NO_WINDOW,
            )
            self.comandoConcluido.emit(ident, r.stdout, r.returncode)
        except (OSError, subprocess.SubprocessError) as e:
            self.comandoConcluido.emit(ident, str(e), 1)

    @Slot("QVariantList")
    def execDetached(self, comando):
        argv = [str(a) for a in (comando or [])]
        if not argv:
            return
        try:
            subprocess.Popen(
                argv,
                start_new_session=(sys.platform != "win32"),
                creationflags=CREATE_NO_WINDOW,
            )
        except OSError as e:
            self.toastPedido.emit(str(e))

    @Slot(result=str)
    def home(self):
        return os.path.expanduser("~")
