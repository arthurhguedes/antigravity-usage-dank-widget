#!/usr/bin/env bash
# Instala o widget do Antigravity (AGY) no DankMaterialShell, o exportador JSON
# e -- se o PySide6 estiver disponivel -- o app standalone.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/.local/bin"
PLUGIN_DIR="$HOME/.config/DankMaterialShell/plugins/AntigravityUsage"

echo "==> Verificando dependencias"

if ! command -v python3 >/dev/null 2>&1; then
    echo "python3 nao encontrado. Instale Python 3.10+ e rode este script de novo." >&2
    exit 1
fi

PY_OK=$(python3 -c 'import sys; print(1 if sys.version_info >= (3, 10) else 0)')
if [ "$PY_OK" != "1" ]; then
    echo "Este projeto precisa de Python 3.10+; encontrado: $(python3 --version)." >&2
    exit 1
fi

if ! command -v agy >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/agy" ]; then
    echo "Aviso: binario 'agy' nao encontrado no PATH. Instale/autentique a CLI do Antigravity antes de usar o widget." >&2
fi

if ! command -v quickshell >/dev/null 2>&1 && [ ! -d "$HOME/.config/DankMaterialShell" ]; then
    cat >&2 <<'EOF'
Aviso: nao encontrei o Quickshell nem uma instalacao do DankMaterialShell
(~/.config/DankMaterialShell). O widget so funciona dentro do DMS.
Continuando mesmo assim (o script Python funciona sozinho, sem o widget).
EOF
fi

echo "==> Linkando script antigravity-usage-json em $BIN_DIR"
mkdir -p "$BIN_DIR"
ln -sf "$REPO_DIR/bin/antigravity-usage-json" "$BIN_DIR/antigravity-usage-json"

echo "==> Linkando app standalone antigravity-usage-app em $BIN_DIR"
ln -sf "$REPO_DIR/bin/antigravity-usage-app" "$BIN_DIR/antigravity-usage-app"
if ! python3 -c "import PySide6" >/dev/null 2>&1; then
    cat <<'EOF'
    O app standalone (janela + bandeja) precisa do PySide6, que nao esta
    instalado. Ele e OPCIONAL -- o widget do DankMaterialShell nao usa. Para
    habilitar depois:  python3 -m pip install --user PySide6
EOF
fi

echo "==> Linkando plugin do DankMaterialShell em $PLUGIN_DIR"
mkdir -p "$(dirname "$PLUGIN_DIR")"
if [ -e "$PLUGIN_DIR" ] && [ ! -L "$PLUGIN_DIR" ]; then
    BACKUP="$PLUGIN_DIR.bak-$(date +%Y%m%d%H%M%S)"
    echo "    Ja existe uma pasta (nao um link) em $PLUGIN_DIR; movendo para $BACKUP"
    mv "$PLUGIN_DIR" "$BACKUP"
fi
ln -sfn "$REPO_DIR/dankmaterialshell/AntigravityUsage" "$PLUGIN_DIR"

DMS_CONFIG_DIR="$HOME/.config/DankMaterialShell"
SETTINGS_JSON="$DMS_CONFIG_DIR/settings.json"
PLUGIN_SETTINGS_JSON="$DMS_CONFIG_DIR/plugin_settings.json"

if [ -f "$SETTINGS_JSON" ]; then
    echo "==> Habilitando o plugin e adicionando o widget na barra (idempotente)"
    python3 - "$SETTINGS_JSON" "$PLUGIN_SETTINGS_JSON" <<'PYEOF'
import json
import sys

settings_path, plugin_settings_path = sys.argv[1], sys.argv[2]

with open(settings_path, encoding="utf-8") as f:
    settings = json.load(f)

changed = False
for bar in settings.get("barConfigs", []):
    already_present = any(
        w == "antigravityUsage" or (isinstance(w, dict) and w.get("id") == "antigravityUsage")
        for key in ("leftWidgets", "centerWidgets", "rightWidgets")
        for w in bar.get(key, [])
    )
    if not already_present:
        placed = False
        for key in ("rightWidgets", "centerWidgets", "leftWidgets"):
            widgets = bar.get(key, [])
            for idx, w in enumerate(widgets):
                if w == "claudeUsage" or (isinstance(w, dict) and w.get("id") == "claudeUsage"):
                    widgets.insert(idx + 1, "antigravityUsage")
                    placed = True
                    break
            if placed:
                break
        if not placed:
            right = bar.setdefault("rightWidgets", [])
            right.insert(0, "antigravityUsage")
        changed = True
        print(f"    Adicionado 'antigravityUsage' na barra '{bar.get('id', '?')}'")

if changed:
    with open(settings_path, "w", encoding="utf-8") as f:
        json.dump(settings, f, indent=2)
        f.write("\n")

try:
    with open(plugin_settings_path, encoding="utf-8") as f:
        plugin_settings = json.load(f)
except FileNotFoundError:
    plugin_settings = {}

if "antigravityUsage" not in plugin_settings:
    plugin_settings["antigravityUsage"] = {
        "enabled": True,
        "tema": "antigravity",
        "idioma": "pt",
    }
    print("    Plugin 'antigravityUsage' habilitado em plugin_settings.json")
    with open(plugin_settings_path, "w", encoding="utf-8") as f:
        json.dump(plugin_settings, f, indent=2)
        f.write("\n")
elif not plugin_settings["antigravityUsage"].get("enabled", False):
    plugin_settings["antigravityUsage"]["enabled"] = True
    print("    Plugin 'antigravityUsage' re-habilitado em plugin_settings.json")
    with open(plugin_settings_path, "w", encoding="utf-8") as f:
        json.dump(plugin_settings, f, indent=2)
        f.write("\n")
PYEOF

    if systemctl --user is-active --quiet dms.service 2>/dev/null; then
        echo "==> Reiniciando dms.service para carregar o plugin"
        systemctl --user restart --no-block dms.service
    fi
else
    cat <<'EOF'

Nao encontrei ~/.config/DankMaterialShell/settings.json ainda. Depois de abrir
o DMS pela primeira vez, rode este install.sh de novo para habilitar o plugin
e adiciona-lo na barra automaticamente.
EOF
fi

cat <<'EOF'

Pronto. O plugin "Uso do Antigravity" foi habilitado e adicionado na barra.
Para ajustar tema, idioma, pílula ou grupos exibidos, clique na engrenagem
no painel do widget.
EOF
