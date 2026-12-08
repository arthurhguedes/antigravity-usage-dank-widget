"""Teste smoke do app standalone e do QML em modo offscreen (zero avisos)."""
import json
import os
import tempfile
import unittest

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

try:
    from PySide6.QtCore import QObject, QUrl, qInstallMessageHandler
    from PySide6.QtQml import QQmlApplicationEngine
    from PySide6.QtWidgets import QApplication

    HAS_PYSIDE6 = True
except ImportError:
    HAS_PYSIDE6 = False


@unittest.skipUnless(HAS_PYSIDE6, "PySide6 nao instalado")
class TestQmlApp(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.qt_app = QApplication.instance() or QApplication([])

    def test_qml_carrega_sem_avisos_e_navega_telas(self):
        from antigravity_usage.app import backend as backend_mod
        from antigravity_usage.app.host import QML_DIR

        self.assertTrue(backend_mod.WIDGET_QML.exists())

        mensagens = []
        erros_qml = []
        anterior = qInstallMessageHandler(lambda modo, ctx, txt: mensagens.append(str(txt)))
        try:
            engine = QQmlApplicationEngine()
            engine.warnings.connect(lambda erros: erros_qml.extend(e.toString() for e in erros))
            engine.addImportPath(str(QML_DIR / "shim"))
            with tempfile.TemporaryDirectory() as tmp:
                b = engine.singletonInstance("App", "Backend")
                b._config_path = os.path.join(tmp, "settings.json")

                engine.load(QUrl.fromLocalFile(str(QML_DIR / "Main.qml")))
                for _ in range(40):
                    self.qt_app.processEvents()

                self.assertTrue(engine.rootObjects(), "Main.qml nao carregou")
                janela = engine.rootObjects()[0]
                janela.show()
                for _ in range(40):
                    self.qt_app.processEvents()

                widget = janela.property("widget")
                self.assertIsNotNone(widget, "AntigravityUsageWidget.qml nao instanciado")

                # Injeta dados realistas e percorre todas as telas e temas.
                widget.setProperty(
                    "stats",
                    {
                        "account": {"email": "teste@example.com"},
                        "plan_label": "AGY",
                        "today_cost_usd": 12.34,
                        "cost_30d_usd": 245.67,
                        "recent_tokens": 1200000,
                        "tokens_30d": 48000000,
                        "main_model": "gemini-4-neon-high",
                        "models_30d": [
                            {
                                "model": "gemini-4-neon-high",
                                "cost_usd": 180.0,
                                "tokens": 36000000,
                                "share_pct": 73.3,
                            },
                            {
                                "model": "gemini-4-carbon",
                                "cost_usd": 65.67,
                                "tokens": 12000000,
                                "share_pct": 26.7,
                            },
                        ],
                        "limits": [
                            {
                                "id": "gemini-5h",
                                "kind": "session",
                                "window": "5h",
                                "group": "gemini",
                                "group_label": "Gemini",
                                "is_active": True,
                                "utilization": 73.0,
                                "remaining_pct": 27.0,
                                "resets_in": "36m",
                                "reserve_pct": 15.0,
                                "projected_pct": 12.0,
                                "duration_minutes": 81,
                                "limited_by": "reset",
                                "session_quotas_left": None,
                                "windows_until_reset": None,
                                "series": [
                                    {"t": 1796760000, "used_pct": 10.0, "total_pct": 63.0},
                                    {"t": 1796760300, "used_pct": 10.0, "total_pct": 73.0},
                                ],
                            },
                            {
                                "id": "gemini-weekly",
                                "kind": "weekly_all",
                                "window": "weekly",
                                "group": "gemini",
                                "group_label": "Gemini",
                                "is_active": True,
                                "utilization": 32.0,
                                "remaining_pct": 68.0,
                                "resets_in": "6d 1h",
                                "reserve_pct": 0.0,
                                "projected_pct": 68.0,
                                "duration_minutes": 2880,
                                "limited_by": "cap",
                                "session_quotas_left": 9.7,
                                "windows_until_reset": 29,
                                "series": [],
                            },
                        ],
                        "daily": [
                            {
                                "date": "2026-12-08",
                                "cost_usd": 12.34,
                                "tokens": 1200000,
                                "by_model": {
                                    "gemini-4-neon-high": {
                                        "cost_usd": 12.34,
                                        "tokens": 1200000,
                                    }
                                },
                            }
                        ],
                    },
                )
                widget.setProperty("loading", False)
                widget.setProperty("failed", False)

                for tela in ("visao", "ritmo", "consumo", "config", "visao"):
                    widget.setProperty("tela", tela)
                    for _ in range(15):
                        self.qt_app.processEvents()

                for tema in ("antigravity", "default", "nebula"):
                    b.savePluginData("antigravityUsage", "tema", tema)
                    for _ in range(10):
                        self.qt_app.processEvents()

                self.assertEqual(widget.property("textoPill"), "73% · 32%")

                conteudo = [
                    f
                    for f in janela.findChildren(QObject)
                    if f.metaObject().className().startswith("PopoutComponent")
                ]
                self.assertTrue(conteudo, "popoutContent nao produziu nenhum item")
                self.assertTrue(conteudo[0].property("headerText"))
                self.assertGreater(conteudo[0].property("implicitHeight"), 0)

                ruins = [m for m in mensagens if ".qml" in m]
                self.assertEqual(ruins, [], "avisos do QML: " + " | ".join(ruins))
                self.assertEqual(erros_qml, [], "erros do motor QML: " + " | ".join(erros_qml))
        finally:
            qInstallMessageHandler(anterior)


if __name__ == "__main__":
    unittest.main()
