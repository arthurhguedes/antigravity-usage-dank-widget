"""Testes unitarios do backend `antigravity_usage.core`."""
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import subprocess
import tempfile
import time
import unittest
from unittest import mock

from antigravity_usage import core


def _payload_agy(
    gemini_5h_rem=0.27,
    gemini_7d_rem=0.68,
    tp_5h_rem=1.0,
    tp_7d_rem=1.0,
    now_dt=None,
    tp_ativo=False,
):
    ref = now_dt or datetime(2026, 12, 8, 21, 0, 0, tzinfo=timezone.utc)
    reset_5h = (ref + timedelta(minutes=36)).strftime("%Y-%m-%dT%H:%M:%SZ")
    reset_7d = (ref + timedelta(days=6, hours=1)).strftime("%Y-%m-%dT%H:%M:%SZ")
    tp_reset_5h = (ref + timedelta(hours=4)).strftime("%Y-%m-%dT%H:%M:%SZ") if tp_ativo else "1970-01-01T00:00:00Z"
    tp_reset_7d = (ref + timedelta(days=5)).strftime("%Y-%m-%dT%H:%M:%SZ") if tp_ativo else "1970-01-01T00:00:00Z"
    return {
        "status": "SUCCESS",
        "command": {
            "name": "usage",
            "data": {
                "groups": [
                    {
                        "name": "Gemini Models",
                        "description": "Models within this group: Gemini 4 Neon, Gemini 4 Carbon",
                        "buckets": [
                            {
                                "id": "gemini-weekly",
                                "name": "Weekly Limit Remaining",
                                "window": "weekly",
                                "remaining_fraction": gemini_7d_rem,
                                "reset_time": reset_7d,
                            },
                            {
                                "id": "gemini-5h",
                                "name": "Five Hour Limit Remaining",
                                "window": "5h",
                                "remaining_fraction": gemini_5h_rem,
                                "reset_time": reset_5h,
                            },
                        ],
                    },
                    {
                        "name": "Claude and GPT models",
                        "description": "Models within this group: Claude Opus 5.5, Claude Sonnet 5.5",
                        "buckets": [
                            {
                                "id": "3p-weekly",
                                "name": "Weekly Limit Remaining",
                                "window": "weekly",
                                "remaining_fraction": tp_7d_rem,
                                "reset_time": tp_reset_7d,
                            },
                            {
                                "id": "3p-5h",
                                "name": "Five Hour Limit Remaining",
                                "window": "5h",
                                "remaining_fraction": tp_5h_rem,
                                "reset_time": tp_reset_5h,
                            },
                        ],
                    },
                ]
            },
        },
    }


class TestLimitesECusto(unittest.TestCase):
    def test_montar_limites_ordena_e_calcula_ritmo(self):
        ref = datetime(2026, 12, 8, 21, 0, 0, tzinfo=timezone.utc)
        now_ts = ref.timestamp()
        payload = _payload_agy(now_dt=ref)
        history = {}
        series = {}

        limites = core.montar_limites(payload, history, series, now_ts, registrar=True)
        self.assertEqual(
            [l["kind"] for l in limites],
            ["session", "weekly_all", "third_party_session", "third_party_weekly"],
        )

        sessao = limites[0]
        self.assertAlmostEqual(sessao["utilization"], 73.0, places=1)
        self.assertAlmostEqual(sessao["remaining_pct"], 27.0, places=1)
        self.assertEqual(sessao["resets_in"], "36m")
        self.assertTrue(sessao["is_active"])
        self.assertIsNotNone(sessao["reserve_pct"])
        self.assertEqual(sessao["limited_by"], "reset")

        semanal = limites[1]
        self.assertAlmostEqual(semanal["utilization"], 32.0, places=1)
        self.assertEqual(semanal["resets_in"], "6d 1h")
        self.assertEqual(semanal["windows_until_reset"], 29)
        self.assertIsNotNone(semanal["session_quotas_left"])

        tp_5h = limites[2]
        self.assertEqual(tp_5h["utilization"], 0.0)
        self.assertIsNone(tp_5h["resets_in"])
        self.assertFalse(tp_5h["is_active"])

    def test_dado_stale_nao_grava_historico_nem_series(self):
        ref = datetime(2026, 12, 8, 21, 0, 0, tzinfo=timezone.utc)
        payload = _payload_agy(now_dt=ref)
        history = {}
        series = {}
        core.montar_limites(payload, history, series, ref.timestamp(), registrar=False)
        self.assertEqual(history, {})
        self.assertEqual(series, {})

    def test_custo_de_calcula_cache_read_a_decimo_do_input(self):
        # gemini-4-neon: $2.50 in, $15.00 out; cache read = $0.25/M
        custo = core.custo_de("gemini-4-neon-high", 1_000_000, 1_000_000, 1_000_000, 0)
        self.assertAlmostEqual(custo, 2.50 + 15.00 + 0.25, places=4)


class TestCacheEScanner(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.gemini_dir = Path(self._tmp.name) / ".gemini"
        self.gemini_dir.mkdir(parents=True)
        self._patcher = mock.patch.object(core, "get_gemini_dir", return_value=self.gemini_dir)
        self._patcher.start()

    def tearDown(self):
        self._patcher.stop()
        self._tmp.cleanup()

    def test_ler_conta_google(self):
        (self.gemini_dir / "google_accounts.json").write_text(
            json.dumps({"active": "teste@example.com"}), encoding="utf-8"
        )
        self.assertEqual(core.ler_conta(), {"email": "teste@example.com"})

    def test_scanner_parseia_transcripts_e_usa_cache(self):
        logs_dir = (
            self.gemini_dir
            / "antigravity-cli"
            / "brain"
            / "conv-1"
            / ".system_generated"
            / "logs"
        )
        logs_dir.mkdir(parents=True)
        agora_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        linhas = [
            json.dumps({"type": "USER_INPUT", "content": "oi"}),
            json.dumps(
                {
                    "type": "PLANNER_RESPONSE",
                    "created_at": agora_iso,
                    "model": "gemini-4-neon-high",
                    "input_tokens": 10000,
                    "cache_read_tokens": 20000,
                    "output_tokens": 500,
                }
            ),
        ]
        transcript = logs_dir / "transcript.jsonl"
        transcript.write_text("\n".join(linhas) + "\n", encoding="utf-8")

        scan1, erro1 = core.escanear_uso()
        self.assertIsNone(erro1)
        self.assertEqual(scan1["total_sessions"], 1)
        self.assertEqual(scan1["recent_tokens"], 30500)
        self.assertEqual(len(scan1["daily"]), 1)
        self.assertIn("gemini-4-neon-high", scan1["daily"][0]["by_model"])

        # Segunda rodada com mtime/size identicos usa cache sem reabrir o arquivo.
        with mock.patch.object(core, "_parsear_transcript", side_effect=AssertionError("nao deveria reparsear")):
            scan2, erro2 = core.escanear_uso()
        self.assertIsNone(erro2)
        self.assertEqual(scan2["recent_tokens"], 30500)

    def test_cache_api_e_backoff_stale(self):
        payload = _payload_agy()
        ok_proc = subprocess.CompletedProcess(
            args=["agy", "usage", "--json"],
            returncode=0,
            stdout=json.dumps(payload),
            stderr="",
        )
        with mock.patch.object(core, "localizar_agy", return_value="/fake/agy"), mock.patch.object(
            subprocess, "run", return_value=ok_proc
        ) as run_mock:
            t0 = 1_800_000_000.0
            dados, erro, meta = core.buscar_uso_live(ultimo_uso_local_ts=t0, agora=t0)
            self.assertIsNone(erro)
            self.assertFalse(meta["stale"])
            self.assertEqual(run_mock.call_count, 1)

            # Dentro do TTL (30s depois): usa cache sem chamar subprocess.
            dados2, erro2, meta2 = core.buscar_uso_live(ultimo_uso_local_ts=t0 + 10, agora=t0 + 30)
            self.assertIsNone(erro2)
            self.assertTrue(meta2["from_cache"])
            self.assertEqual(run_mock.call_count, 1)

            # Apos TTL, com falha: entra em backoff e serve dado stale.
            fail_proc = subprocess.CompletedProcess(
                args=["agy", "usage", "--json"], returncode=1, stdout="", stderr="network error"
            )
            run_mock.return_value = fail_proc
            dados3, erro3, meta3 = core.buscar_uso_live(ultimo_uso_local_ts=t0 + 70, agora=t0 + 70)
            self.assertIsNotNone(dados3)
            self.assertIsNotNone(erro3)
            self.assertTrue(meta3["stale"])
            self.assertEqual(run_mock.call_count, 2)

            # Durante backoff (10s depois): nao chama subprocess de novo.
            dados4, erro4, meta4 = core.buscar_uso_live(ultimo_uso_local_ts=t0 + 80, agora=t0 + 80)
            self.assertTrue(meta4["stale"])
            self.assertEqual(run_mock.call_count, 2)

            # force=True fura cache/backoff.
            run_mock.return_value = ok_proc
            dados5, erro5, meta5 = core.buscar_uso_live(
                ultimo_uso_local_ts=t0 + 80, agora=t0 + 85, force=True
            )
            self.assertIsNone(erro5)
            self.assertFalse(meta5["stale"])
            self.assertEqual(run_mock.call_count, 3)


if __name__ == "__main__":
    unittest.main()
