#!/usr/bin/python3
"""Gera os prints reais da interface do widget a partir do QML em PySide6 offscreen.

Renderiza o proprio `AntigravityUsageWidget.qml` com dados de demonstracao
realistas (sem dados pessoais) para o README.

Uso:
    QT_QPA_PLATFORM=offscreen python3 docs/gerar_prints.py
"""
from datetime import datetime, timedelta, timezone
import os
from pathlib import Path
import sys
import tempfile

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from PySide6.QtCore import QEventLoop, Qt, QTimer, QUrl  # noqa: E402
from PySide6.QtGui import QColor, QImage, QPainter  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402
from PySide6.QtQuick import QQuickWindow  # noqa: F401, E402
from PySide6.QtWidgets import QApplication  # noqa: E402

from antigravity_usage.app import backend as _backend  # noqa: E402
from antigravity_usage.app.host import QML_DIR  # noqa: E402

SAIDA = ROOT / "docs" / "assets"


def _dados_demo():
    base_dia = datetime(2026, 12, 8, tzinfo=timezone.utc)
    custos = [
        4.2, 1.8, 0.9, 6.5, 14.3, 8.7, 2.1, 24.8, 9.4, 3.2,
        18.6, 11.2, 7.9, 5.4, 4.8, 12.1, 16.9, 6.3, 1.4, 8.9,
        13.5, 22.4, 9.8, 15.2, 19.7, 7.6, 14.9, 18.4,
    ]
    diario = []
    for idx, custo in enumerate(custos):
        dia = (base_dia - timedelta(days=len(custos) - 1 - idx)).strftime("%Y-%m-%d")
        tokens_total = int(custo * 1_650_000)
        neon_custo = round(custo * 0.72, 2)
        carbon_custo = round(custo * 0.21, 2)
        sonnet_custo = round(max(0.0, custo - neon_custo - carbon_custo), 2)
        by_model = {
            "gemini-4-neon-high": {
                "cost_usd": neon_custo,
                "tokens": int(tokens_total * 0.68),
            },
            "gemini-4-carbon": {
                "cost_usd": carbon_custo,
                "tokens": int(tokens_total * 0.25),
            },
        }
        if sonnet_custo > 0.2:
            by_model["claude-sonnet-5-5"] = {
                "cost_usd": sonnet_custo,
                "tokens": int(tokens_total * 0.07),
            }
        diario.append(
            {
                "date": dia,
                "cost_usd": round(custo, 2),
                "tokens": tokens_total,
                "by_model": by_model,
            }
        )

    t0 = 1796756400
    deltas_5h = [
        0.0, 2.1, 4.5, 1.8, 0.0, 3.2, 6.4, 8.1, 5.3, 2.9,
        1.1, 0.0, 4.8, 7.2, 6.5, 3.4, 1.9, 2.6, 4.1, 5.0,
    ]
    serie_5h = []
    acum = 0.0
    for i, d in enumerate(deltas_5h):
        acum = min(100.0, acum + d)
        serie_5h.append({"t": t0 + i * 300, "used_pct": d, "total_pct": round(acum, 1)})

    deltas_7d = [
        0.5, 1.2, 2.0, 0.8, 0.0, 0.4, 1.8, 3.1, 2.4, 1.5,
        0.9, 2.7, 3.8, 2.1, 1.4, 0.6, 2.3, 3.4, 1.9, 1.1,
    ]
    serie_7d = []
    acum7 = 0.0
    for i, d in enumerate(deltas_7d):
        acum7 = min(100.0, acum7 + d)
        serie_7d.append({"t": t0 - (20 - i) * 3600, "used_pct": d, "total_pct": round(acum7, 1)})

    custo_30d = round(sum(d["cost_usd"] for d in diario), 2)
    tokens_30d = sum(d["tokens"] for d in diario)

    modelos_30d = [
        {
            "model": "gemini-4-neon-high",
            "cost_usd": round(custo_30d * 0.72, 2),
            "tokens": int(tokens_30d * 0.68),
            "share_pct": 72.0,
        },
        {
            "model": "gemini-4-carbon",
            "cost_usd": round(custo_30d * 0.21, 2),
            "tokens": int(tokens_30d * 0.25),
            "share_pct": 21.0,
        },
        {
            "model": "claude-sonnet-5-5",
            "cost_usd": round(custo_30d * 0.07, 2),
            "tokens": int(tokens_30d * 0.07),
            "share_pct": 7.0,
        },
    ]

    return {
        "generated_at": "2026-12-08T18:00:00",
        "account": {"email": "dev@example.com"},
        "plan_label": "AI Pro",
        "today_cost_usd": diario[-1]["cost_usd"],
        "cost_30d_usd": custo_30d,
        "recent_tokens": 14_800_000,
        "tokens_30d": tokens_30d,
        "main_model": "gemini-4-neon-high",
        "models_30d": modelos_30d,
        "live_error": None,
        "live_stale": False,
        "live_age_seconds": 0,
        "limits": [
            {
                "id": "gemini-5h",
                "kind": "session",
                "window": "5h",
                "group": "gemini",
                "group_label": "Gemini",
                "is_active": True,
                "utilization": 58.0,
                "remaining_pct": 42.0,
                "resets_in": "1h 24m",
                "pace_pct_h": 16.4,
                "reserve_pct": 19.0,
                "projected_pct": 23.0,
                "duration_minutes": 154,
                "limited_by": "reset",
                "session_quotas_left": None,
                "windows_until_reset": None,
                "series": serie_5h,
            },
            {
                "id": "gemini-weekly",
                "kind": "weekly_all",
                "window": "weekly",
                "group": "gemini",
                "group_label": "Gemini",
                "is_active": True,
                "utilization": 34.0,
                "remaining_pct": 66.0,
                "resets_in": "5d 18h",
                "pace_pct_h": 0.42,
                "reserve_pct": 12.0,
                "projected_pct": 54.0,
                "duration_minutes": 9720,
                "limited_by": "reset",
                "session_quotas_left": 11.4,
                "windows_until_reset": 27,
                "series": serie_7d,
            },
            {
                "id": "3p-5h",
                "kind": "third_party_session",
                "window": "5h",
                "group": "third_party",
                "group_label": "Claude / GPT",
                "is_active": False,
                "utilization": 0.0,
                "remaining_pct": 100.0,
                "resets_in": None,
                "reserve_pct": None,
                "projected_pct": None,
                "duration_minutes": None,
                "limited_by": None,
                "session_quotas_left": None,
                "windows_until_reset": None,
                "series": [],
            },
            {
                "id": "3p-weekly",
                "kind": "third_party_weekly",
                "window": "weekly",
                "group": "third_party",
                "group_label": "Claude / GPT",
                "is_active": False,
                "utilization": 0.0,
                "remaining_pct": 100.0,
                "resets_in": None,
                "reserve_pct": None,
                "projected_pct": None,
                "duration_minutes": None,
                "limited_by": None,
                "session_quotas_left": None,
                "windows_until_reset": None,
                "series": [],
            },
        ],
        "daily": diario,
    }


def _esperar(app, ms=450):
    loop = QEventLoop()
    QTimer.singleShot(ms, loop.quit)
    loop.exec()
    app.processEvents()


def _capturar(janela, caminho, altura=None):
    if altura is not None:
        janela.resize(400, altura)
    janela.requestUpdate()
    _esperar(QApplication.instance(), 450)
    img = janela.grabWindow()
    img.save(str(caminho))
    print(f"Gerado: {caminho.relative_to(ROOT)} ({img.width()}x{img.height()})")
    return img


def main():
    SAIDA.mkdir(parents=True, exist_ok=True)
    app = QApplication(sys.argv)

    with tempfile.TemporaryDirectory() as tmp:
        engine = QQmlApplicationEngine()
        engine.addImportPath(str(QML_DIR / "shim"))
        backend = engine.singletonInstance("App", "Backend")
        backend._config_path = os.path.join(tmp, "settings.json")
        backend.definir_escuro(True)
        backend.savePluginData("antigravityUsage", "tema", "antigravity")
        backend.savePluginData("antigravityUsage", "idioma", "pt")

        engine.load(QUrl.fromLocalFile(str(QML_DIR / "Main.qml")))
        if not engine.rootObjects():
            raise SystemExit("Falha ao carregar Main.qml")

        janela = engine.rootObjects()[0]
        janela.show()
        _esperar(app, 300)

        widget = janela.property("widget")
        widget.setProperty("stats", _dados_demo())
        widget.setProperty("loading", False)
        widget.setProperty("failed", False)
        widget.setProperty("atualizadoTs", datetime.now().timestamp() * 1000)
        widget.setProperty("tick", datetime.now().timestamp() * 1000)

        # 1. Tela principal (tema Antigravity)
        widget.setProperty("tela", "visao")
        _esperar(app, 550)
        h_principal = int(janela.property("alturaConteudo")) + 54
        _capturar(janela, SAIDA / "painel.png", altura=h_principal)

        # 2. Aba Ritmo
        widget.setProperty("tela", "ritmo")
        _esperar(app, 550)
        h_plano = int(janela.property("alturaConteudo")) + 54
        _capturar(janela, SAIDA / "tela-plano.png", altura=h_plano)

        # 3. Aba Consumo
        widget.setProperty("tela", "consumo")
        _esperar(app, 550)
        h_custo = int(janela.property("alturaConteudo")) + 54
        _capturar(janela, SAIDA / "tela-custo.png", altura=h_custo)

        # 4. Tela de configuracoes
        widget.setProperty("tela", "config")
        _esperar(app, 550)
        h_config = int(janela.property("alturaConteudo")) + 54
        _capturar(janela, SAIDA / "tela-config.png", altura=h_config)

        # 5. Comparativo dos 3 temas (topo + aneis lado a lado)
        widget.setProperty("tela", "visao")
        capturas_temas = []
        for tema in ("antigravity", "default", "nebula"):
            backend.savePluginData("antigravityUsage", "tema", tema)
            _esperar(app, 550)
            janela.resize(400, 445)
            _esperar(app, 350)
            capturas_temas.append(janela.grabWindow())

        gap = 16
        pad = 16
        cw = capturas_temas[0].width()
        ch = capturas_temas[0].height()
        comp = QImage(cw * 3 + gap * 2 + pad * 2, ch + pad * 2, QImage.Format.Format_ARGB32)
        comp.fill(QColor("#0d0e11"))
        p = QPainter(comp)
        for i, im in enumerate(capturas_temas):
            p.drawImage(pad + i * (cw + gap), pad, im)
        p.end()
        comp_path = SAIDA / "temas.png"
        comp.save(str(comp_path))
        print(f"Gerado: {comp_path.relative_to(ROOT)} ({comp.width()}x{comp.height()})")


if __name__ == "__main__":
    main()
