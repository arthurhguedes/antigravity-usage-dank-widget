"""Sobe o app standalone: engine QML, bandeja do sistema e janela."""
from pathlib import Path
import sys

from PySide6.QtCore import QObject, Qt, QUrl, Slot
from PySide6.QtGui import (
    QAction,
    QColor,
    QFont,
    QFontMetrics,
    QIcon,
    QPainter,
    QPixmap,
)
from PySide6.QtQml import QQmlApplicationEngine, QQmlProperty
from PySide6.QtWidgets import QApplication, QMenu, QSystemTrayIcon

from antigravity_usage.app import backend as _backend

QML_DIR = Path(__file__).resolve().parent / "qml"
_ALTURA_ICONE = 64
_QUADRADO = sys.platform == "win32"


def _icone_bandeja(texto, cor, quadrado=False):
    fonte = QFont()
    fonte.setBold(True)
    fonte.setPixelSize(44)

    if not quadrado:
        largura = max(_ALTURA_ICONE, QFontMetrics(fonte).horizontalAdvance(texto) + 12)
    else:
        largura = _ALTURA_ICONE
        while fonte.pixelSize() > 8 and QFontMetrics(fonte).horizontalAdvance(texto) > largura - 4:
            fonte.setPixelSize(fonte.pixelSize() - 1)

    pix = QPixmap(largura, _ALTURA_ICONE)
    pix.fill(Qt.GlobalColor.transparent)
    p = QPainter(pix)
    p.setRenderHint(QPainter.RenderHint.Antialiasing)
    p.setRenderHint(QPainter.RenderHint.TextAntialiasing)
    p.setFont(fonte)
    p.setPen(QColor(cor))
    p.drawText(pix.rect(), Qt.AlignmentFlag.AlignCenter, texto)
    p.end()

    icone = QIcon(pix)
    icone.setIsMask(False)
    return icone


class App(QObject):
    """Dono do engine QML, da janela e da bandeja."""

    def __init__(self):
        super().__init__()
        self.qt = QApplication(sys.argv)
        self.qt.setApplicationName("antigravity-usage-widget")
        self.qt.setApplicationDisplayName("Antigravity Usage")
        self.qt.setQuitOnLastWindowClosed(False)

        self.engine = QQmlApplicationEngine()
        self.engine.addImportPath(str(QML_DIR / "shim"))

        self.backend = self.engine.singletonInstance("App", "Backend")
        self.backend.definir_escuro(self._sistema_escuro())
        self.qt.styleHints().colorSchemeChanged.connect(
            lambda _: self.backend.definir_escuro(self._sistema_escuro())
        )

        self.engine.load(QUrl.fromLocalFile(str(QML_DIR / "Main.qml")))
        if not self.engine.rootObjects():
            raise SystemExit("Nao foi possivel carregar a interface QML.")

        self.janela = self.engine.rootObjects()[0]
        self._montar_bandeja()
        self.backend.toastPedido.connect(self._notificar)

        widget = self.janela.property("widget")
        if widget is not None:
            slot = self.metaObject().indexOfSlot("atualizarBandeja()")
            for prop in ("textoPill", "corPrincipal", "failed", "loading"):
                QQmlProperty(widget, prop).connectNotifySignal(self, slot)
        self._atualizar_bandeja()

    def _sistema_escuro(self):
        return self.qt.styleHints().colorScheme() != Qt.ColorScheme.Light

    def _montar_bandeja(self):
        self.bandeja = QSystemTrayIcon(self.qt)
        self.bandeja.setIcon(_icone_bandeja("…", "#888888", _QUADRADO))
        self.bandeja.setToolTip("Antigravity Usage")

        menu = QMenu()
        abrir = QAction("Abrir", menu)
        abrir.triggered.connect(self._mostrar_janela)
        sair = QAction("Sair", menu)
        sair.triggered.connect(self.qt.quit)
        menu.addAction(abrir)
        menu.addSeparator()
        menu.addAction(sair)
        self.bandeja.setContextMenu(menu)
        self.bandeja.activated.connect(self._bandeja_clicada)
        self.bandeja.show()

    def _bandeja_clicada(self, motivo):
        if motivo in (
            QSystemTrayIcon.ActivationReason.Trigger,
            QSystemTrayIcon.ActivationReason.DoubleClick,
        ):
            if self.janela.isVisible():
                self.janela.hide()
            else:
                self._mostrar_janela()

    def _mostrar_janela(self):
        self.janela.show()
        self.janela.raise_()
        self.janela.requestActivate()

    def _texto_bandeja(self, texto):
        if sys.platform != "win32":
            return texto
        return (texto.split("/")[0] if "/" in texto else texto).replace("%", "")

    @Slot()
    def atualizarBandeja(self):
        self._atualizar_bandeja()

    def _atualizar_bandeja(self, *_):
        widget = self.janela.property("widget") if self.janela else None
        if widget is None:
            return

        if widget.property("loading"):
            return
        if widget.property("failed"):
            self.bandeja.setIcon(_icone_bandeja("?", "#e07a5f", _QUADRADO))
            self.bandeja.setToolTip("Antigravity Usage — falha ao ler o uso")
            return

        texto = widget.property("textoPill") or "?"
        cor = widget.property("corPrincipal") or QColor("#3387ff")
        self.bandeja.setIcon(_icone_bandeja(self._texto_bandeja(texto), cor, _QUADRADO))
        self.bandeja.setToolTip("Antigravity Usage — " + texto)

    def _notificar(self, mensagem):
        self.bandeja.showMessage(
            "Antigravity Usage",
            mensagem,
            QSystemTrayIcon.MessageIcon.Information,
            4000,
        )

    def run(self):
        self._mostrar_janela()
        return self.qt.exec()


def main():
    return App().run()
