"""Emite as estatisticas de uso do Antigravity (AGY) em JSON para consumo por UIs.

Duas fontes independentes, 100% oficiais e locais:

  * `agy usage --json` (limites vivos de 5 horas e semanal por grupo de modelos:
    Gemini Models e Claude/GPT models). Usa exclusivamente o comando oficial da
    CLI sem ler nem tocar em credenciais OAuth.

  * Os `transcript.jsonl` locais em `~/.gemini/antigravity*/brain/*/
    .system_generated/logs/transcript.jsonl` (custo equivalente a preco de API
    e tokens por dia e por modelo). Varridos com cache por arquivo
    (mtime + tamanho), mantendo cada rodada em poucos milissegundos.

Sem dependencias fora da biblioteca padrao do Python 3.10+.
"""
from collections import defaultdict
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile
import time

# Preco estimado por 1M de tokens (USD) para calculo de custo equivalente de API.
# Cache read ~0.1x input; cache write ~1.25x input.
PRICING = [
    ("gemini-4-neon", 2.50, 15.00),
    ("orchestrator-neon", 2.50, 15.00),
    ("gemini-4-carbon", 1.25, 10.00),
    ("orchestrator-carbon", 1.25, 10.00),
    ("gemini-4-hydrogen", 0.30, 2.50),
    ("gemini-4-argon", 0.30, 2.50),
    ("orchestrator-argon", 0.30, 2.50),
    ("gemini-3-pro", 1.25, 10.00),
    ("gemini-2.5-pro", 1.25, 10.00),
    ("gemini-3-flash-lite", 0.10, 0.40),
    ("gemini-2.5-flash-lite", 0.10, 0.40),
    ("flash-lite", 0.10, 0.40),
    ("gemini-3-flash", 0.30, 2.50),
    ("gemini-2.5-flash", 0.30, 2.50),
    ("opus-5", 5.00, 25.00),
    ("opus-4", 5.00, 25.00),
    ("sonnet-5", 3.00, 15.00),
    ("sonnet-4", 3.00, 15.00),
    ("haiku-4", 1.00, 5.00),
    ("haiku", 0.80, 4.00),
    ("gpt-5", 2.50, 10.00),
    ("gpt-4", 2.50, 10.00),
]
PRECO_PADRAO = (1.25, 10.00)

# Duracao (h) e parametros de estimativa de ritmo por janela de limite.
WINDOW_DURATION_HOURS = {"5h": 5, "weekly": 24 * 7}
WINDOW_LOOKBACK_MINUTES = {"5h": 45, "weekly": 24 * 60}
WINDOW_MIN_SPAN_MINUTES = {"5h": 8, "weekly": 120}
WINDOW_BUCKET_MINUTES = {"5h": 5, "weekly": 60}

DIAS_JANELA_CUSTO = 30
HORAS_TOKENS_RECENTES = 5  # mesmo horizonte da janela de sessao (5h)

# Cache do comando `agy usage --json`.
CACHE_TTL_S = 55
IDLE_REPOLL_S = 300
AGY_TIMEOUT_S = 25

# Backoff persistido em disco, por classe de falha.
BACKOFF_REDE_S = 45
BACKOFF_429_S = 180
BACKOFF_AUTH_S = 300

# No Windows, evita piscar janela de console ao chamar `agy usage --json`.
_CREATE_NO_WINDOW = 0x08000000 if sys.platform == "win32" else 0

_PRECO_POR_MODELO = {}


# ---------------------------------------------------------------- diretorios


def get_gemini_dir():
    """Diretorio ~/.gemini do usuario (respeitando USERPROFILE no Windows)."""
    if platform.system() == "Windows":
        return Path(os.environ.get("USERPROFILE") or "~").expanduser() / ".gemini"
    return Path.home() / ".gemini"


def get_state_dir():
    """Pasta isolada para cache/historico/config deste widget."""
    return get_gemini_dir() / "antigravity-usage"


def _config_path():
    return get_state_dir() / "config.json"


@dataclass
class UserConfig:
    """Preferencias opcionais salvas em ~/.gemini/antigravity-usage/config.json."""

    plan_label: str = "AGY"
    agy_path: str | None = None


def _ler_json(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except (OSError, json.JSONDecodeError):
        return {}


def _gravar_json_atomico(path, dados):
    """Escrita atomica para suportar leituras concorrentes (DMS + app)."""
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_path = tempfile.mkstemp(
            dir=path.parent, prefix="." + path.stem + "-", suffix=".tmp"
        )
    except OSError:
        return
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(dados, f)
        os.replace(tmp_path, path)
    except (OSError, TypeError, ValueError):
        try:
            os.unlink(tmp_path)
        except OSError:
            pass


def load_config():
    dados = _ler_json(_config_path())
    if isinstance(dados, dict) and dados:
        return UserConfig(
            plan_label=str(dados.get("plan_label") or "AGY"),
            agy_path=dados.get("agy_path") or None,
        )
    return UserConfig()


# ------------------------------------------------------------------- precos


def preco_para(nome_modelo):
    preco = _PRECO_POR_MODELO.get(nome_modelo)
    if preco is None:
        n = (nome_modelo or "").lower()
        preco = next(
            ((ent, sai) for chave, ent, sai in PRICING if chave in n),
            PRECO_PADRAO,
        )
        _PRECO_POR_MODELO[nome_modelo] = preco
    return preco


def custo_de(modelo, inp, out, cache_read, cache_creation=0):
    """Custo equivalente em USD se aquele uso fosse pago via API avulsa."""
    preco_in, preco_out = preco_para(modelo)
    return (
        inp * preco_in
        + out * preco_out
        + cache_creation * (preco_in * 1.25)
        + cache_read * (preco_in * 0.1)
    ) / 1_000_000


# -------------------------------------------------------------------- conta


def ler_conta():
    """Email da conta Google ativa, de ~/.gemini/google_accounts.json."""
    dados = _ler_json(get_gemini_dir() / "google_accounts.json")
    if not isinstance(dados, dict):
        return {}
    ativo = dados.get("active")
    if not ativo:
        return {}
    return {"email": str(ativo)}


# ----------------------------------------------------------- localizacao agy


def localizar_agy(config_path=None):
    """Encontra o binario `agy` mesmo sob PATH minimo (ex.: systemd/DMS)."""
    if config_path and os.path.isfile(config_path) and os.access(config_path, os.X_OK):
        return config_path

    encontrado = shutil.which("agy")
    if encontrado:
        return encontrado

    home = Path.home()
    candidatos = [
        home / ".local" / "bin" / "agy",
        home / "bin" / "agy",
        home / ".gemini" / "antigravity-cli" / "bin" / "agy",
        Path("/usr/local/bin/agy"),
        Path("/usr/bin/agy"),
    ]
    if platform.system() == "Windows":
        local_app = os.environ.get("LOCALAPPDATA") or ""
        candidatos = [
            home / ".local" / "bin" / "agy.exe",
            Path(local_app) / "Programs" / "antigravity" / "agy.exe" if local_app else Path("agy.exe"),
        ]

    for c in candidatos:
        try:
            if c.is_file() and os.access(c, os.X_OK):
                return str(c)
        except OSError:
            continue
    return None


# ----------------------------------------------------------- historico/ritmo


def _history_path():
    return get_state_dir() / "usage-window-history.json"


def _load_history():
    dados = _ler_json(_history_path())
    return dados if isinstance(dados, dict) else {}


def _save_history(history):
    _gravar_json_atomico(_history_path(), history)


def _series_path():
    return get_state_dir() / "usage-limit-series.json"


def _load_series():
    dados = _ler_json(_series_path())
    return dados if isinstance(dados, dict) else {}


def _save_series(series):
    _gravar_json_atomico(_series_path(), series)


def _api_cache_path():
    return get_state_dir() / "usage-api-cache.json"


def _load_api_cache():
    dados = _ler_json(_api_cache_path())
    return dados if isinstance(dados, dict) else {}


def _save_api_cache(cache):
    _gravar_json_atomico(_api_cache_path(), cache)


def _parse_reset(iso_str):
    """Interpreta timestamp ISO UTC; trata 1970-01-01 (bucket inativo) como None."""
    if not iso_str:
        return None
    try:
        dt = datetime.fromisoformat(str(iso_str).replace("Z", "+00:00"))
        dt = dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
        if dt.year < 2000:
            return None
        return dt
    except (ValueError, TypeError):
        return None


def _resets_in_minutes(resets_at, agora_dt=None):
    if not resets_at:
        return None
    ref = agora_dt or datetime.now(timezone.utc)
    return max(int((resets_at - ref).total_seconds() / 60), 0)


def formatar_resets_in(minutos):
    if minutos is None:
        return None
    if minutos < 60:
        return f"{minutos}m"
    horas, resto = divmod(minutos, 60)
    if horas < 24:
        return f"{horas}h {resto}m" if resto else f"{horas}h"
    dias, horas_resto = divmod(horas, 24)
    return f"{dias}d {horas_resto}h" if horas_resto else f"{dias}d"


def _tempo_ate_teto_h(utilization, ritmo_pct_h):
    if utilization >= 100:
        return 0.0
    if ritmo_pct_h and ritmo_pct_h > 0:
        return (100.0 - utilization) / ritmo_pct_h
    return None


def _ritmo_do_limite(utilization, window, restante_min, samples, now_ts):
    duracao_h = WINDOW_DURATION_HOURS.get(window)
    if not duracao_h or restante_min is None:
        return None

    min_span = WINDOW_MIN_SPAN_MINUTES.get(window)
    if min_span is not None and len(samples) >= 2:
        primeira_ts, primeira_util = samples[0]
        span_min = (now_ts - primeira_ts) / 60
        if span_min >= min_span:
            span_h = span_min / 60
            if span_h > 0:
                return max(utilization - primeira_util, 0.0) / span_h

    decorrido_h = max(duracao_h - restante_min / 60, 1 / 60)
    return utilization / decorrido_h


def atualizar_series(series, nome, window, utilization, resets_at, now_ts, registrar=True):
    """Acumula a utilizacao por balde de tempo e devolve o consumo POR balde."""
    minutos = WINDOW_BUCKET_MINUTES.get(window)
    if minutos is None or resets_at is None:
        return []

    resets_str = resets_at.replace(second=0, microsecond=0).isoformat()
    entry = series.get(nome)
    if not isinstance(entry, dict) or entry.get("resets_at") != resets_str:
        entry = {"resets_at": resets_str, "buckets": {}}

    largura = minutos * 60
    baldes = entry.get("buckets") or {}

    if registrar:
        balde_atual = int(now_ts // largura)
        limite_baldes = int(WINDOW_DURATION_HOURS.get(window, 5) * 3600 / largura) + 2
        anterior = baldes.get(str(balde_atual))
        baldes[str(balde_atual)] = (
            max(utilization, anterior) if anterior is not None else utilization
        )
        for chave in sorted(baldes, key=int)[:-limite_baldes]:
            del baldes[chave]
        entry["buckets"] = baldes
        series[nome] = entry

    pontos = []
    ultimo = None
    for chave in sorted(baldes, key=int):
        valor = baldes[chave]
        consumo = 0.0 if ultimo is None else max(0.0, valor - ultimo)
        ultimo = valor
        pontos.append(
            {
                "t": int(chave) * largura,
                "used_pct": round(consumo, 2),
                "total_pct": round(valor, 1),
            }
        )
    return pontos


# ----------------------------------------------------------- leitura live agy


def _classificar_erro_agy(stderr_texto, stdout_texto, returncode):
    combinado = ((stderr_texto or "") + "\n" + (stdout_texto or "")).lower()
    if any(k in combinado for k in ("sign in", "login", "unauthenticated", "authenticate", "401", "403")):
        return BACKOFF_AUTH_S, "Sign in to Antigravity first (run 'agy' in terminal)"
    if "api key" in combinado:
        return BACKOFF_AUTH_S, "Quota check requires a Google account login (not raw API key)"
    if "429" in combinado or "rate limit" in combinado or "resource_exhausted" in combinado:
        return BACKOFF_429_S, "Rate limited — showing last known data"
    if returncode != 0:
        return BACKOFF_REDE_S, f"agy usage failed (exit {returncode})"
    return BACKOFF_REDE_S, "Could not parse agy usage output"


def buscar_uso_live(ultimo_uso_local_ts=0.0, agora=None, force=False, config=None):
    """Chama `agy usage --json` com cache em disco e backoff.

    Devolve `(dados, erro, meta)` onde `dados` e o payload JSON retornado por
    `agy usage --json`. Em caso de falha, serve o ultimo dado bom como stale.
    """
    agora = time.time() if agora is None else agora
    cache = _load_api_cache()
    dados_cache = cache.get("data") if isinstance(cache.get("data"), dict) else None
    ts_cache = cache.get("ts") or 0
    idade = (agora - ts_cache) if dados_cache else None

    def do_cache(erro, stale):
        if not dados_cache:
            return None, erro, {"stale": False, "age": None, "from_cache": False}
        return dados_cache, erro, {"stale": stale, "age": max(0.0, idade), "from_cache": True}

    agy_bin = localizar_agy(config.agy_path if config else None)
    if not agy_bin:
        return do_cache("Antigravity CLI ('agy') not found in PATH", True)

    if not force and dados_cache and idade < CACHE_TTL_S:
        return do_cache(None, False)

    espera_ate = cache.get("backoff_until") or 0
    if not force and agora < espera_ate:
        return do_cache(cache.get("last_error") or "Waiting before retrying agy usage", True)

    if (
        not force
        and dados_cache
        and idade < IDLE_REPOLL_S
        and ultimo_uso_local_ts
        and ultimo_uso_local_ts <= ts_cache
    ):
        return do_cache(None, False)

    def guardar_backoff(segundos, erro):
        cache["backoff_until"] = agora + segundos
        cache["last_error"] = erro
        _save_api_cache(cache)

    try:
        proc = subprocess.run(
            [agy_bin, "usage", "--json"],
            capture_output=True,
            text=True,
            timeout=AGY_TIMEOUT_S,
            creationflags=_CREATE_NO_WINDOW,
        )
        if proc.returncode != 0:
            espera, erro = _classificar_erro_agy(proc.stderr, proc.stdout, proc.returncode)
            guardar_backoff(espera, erro)
            return do_cache(erro, True)

        dados = json.loads(proc.stdout)
        if not isinstance(dados, dict) or dados.get("status") not in (None, "SUCCESS"):
            erro = dados.get("error") if isinstance(dados, dict) else "Invalid agy usage response"
            guardar_backoff(BACKOFF_REDE_S, str(erro))
            return do_cache(str(erro), True)

        _save_api_cache({"ts": agora, "data": dados, "backoff_until": 0, "last_error": None})
        return dados, None, {"stale": False, "age": 0.0, "from_cache": False}
    except subprocess.TimeoutExpired:
        erro = "agy usage timed out — showing last known data"
        guardar_backoff(BACKOFF_REDE_S, erro)
        return do_cache(erro, True)
    except (OSError, json.JSONDecodeError) as e:
        erro = f"Failed to read agy usage ({type(e).__name__})"
        guardar_backoff(BACKOFF_REDE_S, erro)
        return do_cache(erro, True)


def _normalizar_bucket_kind(bucket_id, group_name, window):
    bid = (bucket_id or "").lower()
    gname = (group_name or "").lower()
    is_3p = bid.startswith("3p") or "claude" in gname or "gpt" in gname
    if window == "5h":
        return ("third_party_session" if is_3p else "session"), ("third_party" if is_3p else "gemini")
    if window == "weekly":
        return ("third_party_weekly" if is_3p else "weekly_all"), ("third_party" if is_3p else "gemini")
    return (bid or f"{gname}_{window}"), ("third_party" if is_3p else "gemini")


def _rotulo_grupo(group_key, group_name):
    if group_key == "gemini":
        return "Gemini"
    if group_key == "third_party":
        return "Claude / GPT"
    return group_name or group_key


def montar_limites(dados, history, series, now_ts, registrar=True):
    """Converte `command.data.groups` do `agy usage --json` na lista de limites."""
    cmd_data = ((dados or {}).get("command") or {}).get("data") or {}
    grupos = cmd_data.get("groups") or []
    agora_dt = datetime.fromtimestamp(now_ts, tz=timezone.utc)

    limites = []
    for grupo in grupos:
        if not isinstance(grupo, dict):
            continue
        group_name = grupo.get("name") or ""
        group_desc = grupo.get("description") or ""
        for bucket in grupo.get("buckets") or []:
            if not isinstance(bucket, dict):
                continue
            bucket_id = bucket.get("id") or ""
            window = bucket.get("window") or ""
            rem_frac = bucket.get("remaining_fraction")
            if rem_frac is None:
                continue

            rem_frac = max(0.0, min(1.0, float(rem_frac)))
            remaining_pct = rem_frac * 100.0
            util = max(0.0, 100.0 - remaining_pct)

            kind, group_key = _normalizar_bucket_kind(bucket_id, group_name, window)
            group_label = _rotulo_grupo(group_key, group_name)
            resets_at = _parse_reset(bucket.get("reset_time"))
            restante_min = _resets_in_minutes(resets_at, agora_dt)

            nome_hist = "limit_" + (bucket_id or kind)
            samples = []
            if resets_at is not None:
                lookback = WINDOW_LOOKBACK_MINUTES.get(window, 60)
                entry = history.get(nome_hist)
                resets_str = resets_at.replace(second=0, microsecond=0).isoformat()
                if entry is None or entry.get("resets_at") != resets_str:
                    entry = {"resets_at": resets_str, "samples": []}
                if registrar:
                    entry["samples"].append([now_ts, util])
                    entry["samples"] = [
                        s for s in entry["samples"] if now_ts - s[0] <= lookback * 60 + 90
                    ][-500:]
                    history[nome_hist] = entry
                samples = entry["samples"]

            ritmo = (
                _ritmo_do_limite(util, window, restante_min, samples, now_ts)
                if resets_at is not None
                else None
            )
            projetado = None
            reserva = None
            if ritmo is not None and restante_min is not None:
                projetado = min(ritmo * (restante_min / 60), remaining_pct)
                reserva = max(0.0, remaining_pct - projetado)

            duracao_min = None
            limitado_por = None
            if ritmo is not None and restante_min is not None:
                ate_teto_h = _tempo_ate_teto_h(util, ritmo)
                if ate_teto_h is not None:
                    duracao_min = round(ate_teto_h * 60)
                    limitado_por = "cap" if ate_teto_h < restante_min / 60 else "reset"

            is_active = bool(resets_at is not None or util > 0.05)

            entrada = {
                "id": bucket_id or kind,
                "kind": kind,
                "window": window,
                "group": group_key,
                "group_name": group_name,
                "group_label": group_label,
                "group_description": group_desc,
                "is_active": is_active,
                "utilization": round(util, 1),
                "remaining_pct": round(remaining_pct, 1),
                "resets_at": resets_at.isoformat().replace("+00:00", "Z") if resets_at else None,
                "resets_in_minutes": restante_min,
                "resets_in": formatar_resets_in(restante_min),
                "pace_pct_h": round(ritmo, 3) if ritmo is not None else None,
                "projected_pct": round(projetado, 1) if projetado is not None else None,
                "reserve_pct": round(reserva, 1) if reserva is not None else None,
                "duration_minutes": duracao_min,
                "limited_by": limitado_por,
                "series": atualizar_series(
                    series, nome_hist, window, util, resets_at, now_ts, registrar
                ),
            }

            if window == "weekly" and restante_min is not None:
                horas_restantes = restante_min / 60
                entrada["windows_until_reset"] = int(
                    horas_restantes // WINDOW_DURATION_HOURS["5h"]
                )
                decorrido_h = max(WINDOW_DURATION_HOURS["weekly"] - horas_restantes, 1 / 60)
                pct_por_janela = (util / decorrido_h) * WINDOW_DURATION_HOURS["5h"]
                entrada["session_quotas_left"] = (
                    round(remaining_pct / pct_por_janela, 1) if pct_por_janela > 0 else None
                )
            else:
                entrada["windows_until_reset"] = None
                entrada["session_quotas_left"] = None

            limites.append(entrada)

    ordem = {
        "session": 0,
        "weekly_all": 1,
        "third_party_session": 2,
        "third_party_weekly": 3,
    }
    limites.sort(key=lambda x: (ordem.get(x["kind"], 9), x.get("id") or ""))
    return limites


# --------------------------------------------------- scanner dos transcripts


def _scan_cache_path():
    return get_state_dir() / "usage-scan-cache.json"


def _carregar_scan_cache():
    dados = _ler_json(_scan_cache_path())
    if dados.get("version") != 1 or not isinstance(dados.get("files"), dict):
        return {}
    return dados["files"]


def _salvar_scan_cache(files):
    _gravar_json_atomico(_scan_cache_path(), {"version": 1, "files": files})


def _diretorios_brain():
    """Diretorios onde o Antigravity grava transcripts de conversas."""
    base = get_gemini_dir()
    return [
        base / "antigravity-cli" / "brain",
        base / "antigravity-acp" / "brain",
        base / "antigravity" / "brain",
    ]


def _parsear_transcript(path):
    """Le um transcript.jsonl do Antigravity.

    Devolve {"days": {dia: {modelo: [in, out, cache_read, cache_creation, msgs]}},
    "hourly": {hora_epoch: tokens}}.
    """
    dias = defaultdict(lambda: defaultdict(lambda: [0, 0, 0, 0, 0]))
    horas = defaultdict(int)
    corte_horario = time.time() - 48 * 3600
    try:
        fallback = datetime.fromtimestamp(path.stat().st_mtime)
    except OSError:
        fallback = datetime.now()

    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as fh:
            for linha in fh:
                if '"input_tokens"' not in linha and '"output_tokens"' not in linha:
                    continue
                try:
                    d = json.loads(linha)
                except json.JSONDecodeError:
                    continue
                if not isinstance(d, dict):
                    continue

                inp = d.get("input_tokens", 0) or 0
                out = (d.get("output_tokens", 0) or 0) + (d.get("thinking_tokens", 0) or 0)
                cr = d.get("cache_read_tokens", 0) or 0
                cc = d.get("cache_creation_tokens", 0) or 0
                if inp + out + cr + cc == 0:
                    continue

                ts_raw = d.get("created_at") or d.get("timestamp")
                quando = fallback
                if ts_raw:
                    try:
                        quando = datetime.fromisoformat(
                            str(ts_raw).replace("Z", "+00:00")
                        ).astimezone()
                    except (ValueError, TypeError):
                        quando = fallback

                modelo = d.get("model") or "unknown"
                alvo = dias[quando.strftime("%Y-%m-%d")][modelo]
                alvo[0] += inp
                alvo[1] += out
                alvo[2] += cr
                alvo[3] += cc
                alvo[4] += 1

                ts = quando.timestamp()
                if ts >= corte_horario:
                    horas[int(ts // 3600)] += inp + out + cr + cc
    except OSError:
        return {"days": {}, "hourly": {}}

    return {
        "days": {
            dia: {m: list(v) for m, v in modelos.items()} for dia, modelos in dias.items()
        },
        "hourly": {str(h): t for h, t in horas.items()},
    }


def escanear_uso():
    """Varre os transcripts locais do Antigravity com cache por arquivo."""
    arquivos = []
    vistos = set()
    encontrou_dir = False

    for brain_dir in _diretorios_brain():
        if not brain_dir.exists():
            continue
        encontrou_dir = True
        try:
            for conv in brain_dir.iterdir():
                if not conv.is_dir():
                    continue
                cand = conv / ".system_generated" / "logs" / "transcript.jsonl"
                if cand.is_file():
                    chave = str(cand.resolve())
                    if chave not in vistos:
                        vistos.add(chave)
                        arquivos.append(cand)
        except OSError:
            continue

    if not encontrou_dir:
        return None, "No Antigravity brain directory found"

    cache = _carregar_scan_cache()
    novo_cache = {}
    hora_corte_recente = int((time.time() - HORAS_TOKENS_RECENTES * 3600) // 3600)
    tokens_recentes = 0
    cache_mudou = False

    por_dia = defaultdict(lambda: defaultdict(lambda: [0, 0, 0, 0, 0]))
    sessoes_por_dia = defaultdict(set)
    sessoes_totais = 0
    ultimo_uso_ts = 0.0

    for f in arquivos:
        chave = str(f)
        try:
            st = f.stat()
        except OSError:
            continue

        ultimo_uso_ts = max(ultimo_uso_ts, st.st_mtime)

        anterior = cache.get(chave)
        if anterior and anterior.get("mtime") == st.st_mtime and anterior.get("size") == st.st_size:
            parsed = {
                "days": anterior.get("days") or {},
                "hourly": anterior.get("hourly") or {},
            }
        else:
            parsed = _parsear_transcript(f)
            cache_mudou = True

        dias = parsed["days"]

        horarios = {}
        for hora, tokens in parsed["hourly"].items():
            if int(hora) >= hora_corte_recente:
                tokens_recentes += tokens
                horarios[hora] = tokens

        novo_cache[chave] = {
            "mtime": st.st_mtime,
            "size": st.st_size,
            "days": dias,
            "hourly": horarios,
        }

        if not dias:
            continue
        sessoes_totais += 1

        for dia, modelos in dias.items():
            sessoes_por_dia[dia].add(chave)
            for modelo, v in modelos.items():
                alvo = por_dia[dia][modelo]
                for i in range(5):
                    alvo[i] += v[i]

    if cache_mudou or len(novo_cache) != len(cache):
        _salvar_scan_cache(novo_cache)

    diario = []
    for dia in sorted(por_dia):
        modelos = por_dia[dia]
        entrada_modelos = {}
        totais = [0, 0, 0, 0, 0]
        custo_dia = 0.0
        for modelo, v in modelos.items():
            for i in range(5):
                totais[i] += v[i]
            if v[0] + v[1] + v[2] + v[3] == 0:
                continue
            custo = custo_de(modelo, v[0], v[1], v[2], v[3])
            custo_dia += custo
            entrada_modelos[modelo] = {
                "cost_usd": round(custo, 4),
                "tokens": v[0] + v[1] + v[2] + v[3],
                "input_tokens": v[0],
                "output_tokens": v[1],
                "cache_read_tokens": v[2],
                "cache_creation_tokens": v[3],
                "messages": v[4],
            }
        diario.append(
            {
                "date": dia,
                "cost_usd": round(custo_dia, 4),
                "tokens": totais[0] + totais[1] + totais[2] + totais[3],
                "input_tokens": totais[0],
                "output_tokens": totais[1],
                "cache_read_tokens": totais[2],
                "cache_creation_tokens": totais[3],
                "messages": totais[4],
                "sessions": len(sessoes_por_dia[dia]),
                "by_model": entrada_modelos,
            }
        )

    agregado_modelos = defaultdict(lambda: [0, 0, 0, 0, 0])
    for dia in por_dia.values():
        for modelo, v in dia.items():
            alvo = agregado_modelos[modelo]
            for i in range(5):
                alvo[i] += v[i]

    return {
        "daily": diario,
        "models": dict(agregado_modelos),
        "total_sessions": sessoes_totais,
        "recent_tokens": tokens_recentes,
        "ultimo_uso_ts": ultimo_uso_ts,
    }, None


# ---------------------------------------------------------------------- saida


def coletar(force=False):
    """Monta o dicionario completo que a UI (DMS plugin ou app) consome."""
    config = load_config()
    agora = datetime.now()
    hoje = agora.strftime("%Y-%m-%d")
    now_ts = time.time()

    scan, scan_erro = escanear_uso()
    scan = scan or {
        "daily": [],
        "models": {},
        "total_sessions": 0,
        "recent_tokens": 0,
        "ultimo_uso_ts": 0.0,
    }
    diario = scan["daily"]

    dados_live, live_erro, live_meta = buscar_uso_live(
        scan.get("ultimo_uso_ts") or 0.0, now_ts, force=force, config=config
    )
    history = _load_history()
    series = _load_series()

    stale = bool(live_meta.get("stale"))
    registrar = not stale

    limites = []
    if dados_live:
        limites = montar_limites(dados_live, history, series, now_ts, registrar)

    if registrar:
        _save_history(history)
        _save_series(series)

    corte_30d = (agora - timedelta(days=DIAS_JANELA_CUSTO)).strftime("%Y-%m-%d")
    dias_30 = [d for d in diario if d["date"] >= corte_30d]
    custo_30d = sum(d["cost_usd"] for d in dias_30)
    tokens_30d = sum(d["tokens"] for d in dias_30)

    dia_hoje = next((d for d in diario if d["date"] == hoje), None)

    modelos = []
    custo_total = 0.0
    for nome, v in scan["models"].items():
        custo = custo_de(nome, v[0], v[1], v[2], v[3])
        custo_total += custo
        if v[0] + v[1] + v[2] + v[3] > 0:
            modelos.append(
                {
                    "model": nome,
                    "display_name": nome,
                    "input_tokens": v[0],
                    "output_tokens": v[1],
                    "cache_read_tokens": v[2],
                    "cache_creation_tokens": v[3],
                    "cost_usd": round(custo, 4),
                }
            )
    modelos.sort(key=lambda x: x["cost_usd"], reverse=True)

    custo_modelo_30d = defaultdict(float)
    tokens_modelo_30d = defaultdict(int)
    for d in dias_30:
        for modelo, m in d["by_model"].items():
            custo_modelo_30d[modelo] += m["cost_usd"]
            tokens_modelo_30d[modelo] += m["tokens"]
    modelo_principal = (
        max(custo_modelo_30d, key=custo_modelo_30d.get) if custo_modelo_30d else None
    )

    modelos_30d = []
    for nome_m, tok_m in tokens_modelo_30d.items():
        if tok_m <= 0:
            continue
        custo_m = custo_modelo_30d[nome_m]
        modelos_30d.append(
            {
                "model": nome_m,
                "cost_usd": round(custo_m, 4),
                "tokens": tok_m,
                "share_pct": round((custo_m / custo_30d * 100.0), 1)
                if custo_30d > 0
                else round((tok_m / tokens_30d * 100.0), 1) if tokens_30d > 0 else 0.0,
            }
        )
    modelos_30d.sort(key=lambda x: (x["cost_usd"], x["tokens"]), reverse=True)

    return {
        "generated_at": agora.isoformat(timespec="seconds"),
        "account": ler_conta(),
        "plan_label": config.plan_label,
        "limits": limites,
        "daily": dias_30,
        "models_30d": modelos_30d,
        "cost_30d_usd": round(custo_30d, 2),
        "tokens_30d": tokens_30d,
        "today_cost_usd": round(dia_hoje["cost_usd"], 2) if dia_hoje else 0.0,
        "recent_tokens": scan["recent_tokens"],
        "main_model": modelo_principal,
        "live_error": live_erro,
        "live_stale": stale,
        "live_age_seconds": (
            round(live_meta["age"]) if live_meta.get("age") is not None else None
        ),
        "snapshot_error": scan_erro,
        "today_messages": dia_hoje["messages"] if dia_hoje else 0,
        "today_output_tokens": dia_hoje["output_tokens"] if dia_hoje else 0,
        "today_sessions": dia_hoje["sessions"] if dia_hoje else 0,
        "total_messages": sum(d["messages"] for d in diario),
        "total_output_tokens": sum(v[1] for v in scan["models"].values()),
        "total_input_tokens": sum(v[0] for v in scan["models"].values()),
        "total_cache_read_tokens": sum(v[2] for v in scan["models"].values()),
        "total_cache_creation_tokens": sum(v[3] for v in scan["models"].values()),
        "total_sessions": scan["total_sessions"],
        "days_active": len(diario),
        "api_equivalent_cost_usd": round(custo_total, 2),
        "models_breakdown": modelos,
    }


def main(argv=None):
    """Entrada do CLI: imprime o JSON na saida padrao."""
    args = sys.argv[1:] if argv is None else argv
    force = "--force" in args
    print(json.dumps(coletar(force=force), ensure_ascii=False))
