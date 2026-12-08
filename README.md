<h1 align="center">antigravity-usage-dank-widget</h1>

<p align="center">
  Quanto da sua cota do <b>Google Antigravity (<code>agy</code>)</b> ainda resta — na barra do Linux
  (DankMaterialShell) ou como app na bandeja/menu bar no Linux, macOS e Windows.
</p>

<p align="center">
  <img src="https://github.com/arthurhguedes/antigravity-usage-dank-widget/actions/workflows/tests.yml/badge.svg" alt="tests">
  <img src="https://img.shields.io/badge/license-MIT-green.svg" alt="license">
  <img src="https://img.shields.io/badge/python-3.10+-blue.svg" alt="python">
  <img src="https://img.shields.io/badge/shell-DankMaterialShell-3387ff.svg" alt="DankMaterialShell">
  <img src="https://img.shields.io/badge/plataformas-Linux%20%C2%B7%20macOS%20%C2%B7%20Windows-blue.svg" alt="plataformas">
</p>

<p align="center">
  <img src="docs/assets/painel.png" width="380" alt="Painel principal do widget mostrando cotas de sessão (5h) e semanal, reserva, ritmo, custo e tokens dos últimos 30 dias.">
</p>

Mostra em tempo real **quanto foi usado ou quanto resta de cada janela de limite** do Antigravity —
a **sessão de 5 horas** e o **limite semanal** para **Gemini Models** e **Claude / GPT models** —
junto do tempo até a renovação, reserva estimada, projeção no ritmo atual e o custo equivalente em
USD a preço de API, por dia e por modelo.

Funciona em **duas formas com a mesma interface** (um único `AntigravityUsageWidget.qml` e o mesmo
backend Python):

| Modo | Onde roda | Onde aparece |
|---|---|---|
| **Plugin DMS** | Linux, dentro do [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell) | Pílula embutida **direto na barra** do desktop. |
| **App standalone** | Linux, macOS e Windows | **Bandeja / menu bar** com janela flutuante ao clicar. |

---

## Sumário

- [Telas e recursos](#telas-e-recursos)
- [Pré-requisitos](#pré-requisitos)
- [Instalação](#instalação)
  - [Linux — plugin do DankMaterialShell](#linux--plugin-do-dankmaterialshell)
  - [Linux — app standalone](#linux--app-standalone)
  - [macOS](#macos)
  - [Windows](#windows)
  - [Abrir automaticamente no login](#abrir-automaticamente-no-login)
- [Configurações](#configurações)
- [Como funciona](#como-funciona)
- [Desinstalação](#desinstalação)
- [Solução de problemas](#solução-de-problemas)
- [Desenvolvimento e testes](#desenvolvimento-e-testes)
- [Licença](#licença)

---

## Telas e recursos

<table>
<tr>
<td width="50%" valign="top" align="center">
  <img src="docs/assets/tela-plano.png" width="340" alt="Tela Uso do plano com chips por grupo/janela e histograma de consumo.">
  <br><b>Uso do plano</b>
</td>
<td width="50%" valign="top" align="center">
  <img src="docs/assets/tela-custo.png" width="340" alt="Tela Custo com gráfico diário dos últimos 30 dias e detalhamento por modelo.">
  <br><b>Custo e tokens</b>
</td>
</tr>
<tr>
<td valign="top">
Seletor para todas as cotas reportadas pelo <code>agy usage</code> (<code>Gemini 5h</code>,
<code>Gemini 7d</code>, <code>Claude / GPT 5h</code>, <code>Claude / GPT 7d</code>) com barra de
ritmo e histograma de consumo por intervalo (5 min na sessão, 1 h na semanal).
</td>
<td valign="top">
Gráfico interativo dos últimos 30 dias alternando entre <b>custo</b> e <b>tokens</b>, com a quebra
por modelo do dia selecionado (incluindo <code>cache_read_tokens</code> a 0,1× o preço de input).
</td>
</tr>
</table>

### Temas e configurações

<p align="center">
  <img src="docs/assets/temas.png" width="760" alt="Comparativo dos três temas: Antigravity, Padrão (matugen) e Konoha.">
</p>

<p align="center">
  <img src="docs/assets/tela-config.png" width="340" alt="Tela de configurações do widget com login, tema, modo de exibição, pílula, grupos e idioma.">
</p>

As três logos (**Antigravity**, **Medidor** do tema padrão e **Konoha**) são vetores (`QtQuick.Shapes`
+ `PathSvg`) embutidos direto no `.qml` — escalam com nitidez em qualquer altura de barra ou DPI,
sem arquivos de imagem externos.

---

## Pré-requisitos

Antes de instalar, em qualquer sistema:

1. **Python 3.10+**
2. **Antigravity CLI (`agy`) instalada e autenticada** com sua conta Google — rode `agy` no terminal
   ao menos uma vez e confirme que `agy usage --json` retorna suas cotas.

> **Importante:** o comando `agy usage` funciona com login de conta Google/assinatura; ele não está
> disponível quando a CLI está autenticada apenas com chave crua da Gemini API.

O **plugin do DankMaterialShell** e o exportador JSON **não têm nenhuma dependência Python externa**
(usam apenas a biblioteca padrão). O **app standalone** requer apenas `PySide6`.

---

## Instalação

### Linux — plugin do DankMaterialShell

```bash
git clone https://github.com/arthurhguedes/antigravity-usage-dank-widget.git
cd antigravity-usage-dank-widget
./install.sh
```

O que o `./install.sh` faz automaticamente (de forma idempotente):

1. Confere se o Python 3.10+ e o `agy` estão disponíveis.
2. Cria os symlinks de `bin/antigravity-usage-json` e `bin/antigravity-usage-app` em `~/.local/bin/`.
3. Linka a pasta do plugin em `~/.config/DankMaterialShell/plugins/AntigravityUsage` (fazendo backup
   se já existir uma pasta real ali).
4. Habilita `antigravityUsage` em `~/.config/DankMaterialShell/plugin_settings.json` e adiciona o
   widget na barra em `settings.json`.
5. Reinicia o `dms.service` (se estiver ativo) para carregar o plugin imediatamente.

Ainda não usa o DankMaterialShell? Veja o [guia de instalação oficial](https://danklinux.com/docs/dankmaterialshell/installation).

### Linux — app standalone

Funciona em qualquer ambiente gráfico (GNOME, KDE, Hyprland, Sway, Niri, X11, etc.), com ou sem DMS:

```bash
git clone https://github.com/arthurhguedes/antigravity-usage-dank-widget.git
cd antigravity-usage-dank-widget
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-app.txt
python -m antigravity_usage.app
```

Se preferir rodar pelo comando global após `./install.sh`, instale o `PySide6` para o Python do
sistema (`python3 -m pip install --user PySide6`) e execute `antigravity-usage-app`.

### macOS

```bash
git clone https://github.com/arthurhguedes/antigravity-usage-dank-widget.git
cd antigravity-usage-dank-widget
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-app.txt
python -m antigravity_usage.app
```

Um ícone com os percentuais aparece na **menu bar**. Fechar a janela mantém o app rodando na barra;
clique no ícone para abrir/ocultar e use o botão direito para **Sair**.

### Windows

No PowerShell:

```powershell
git clone https://github.com/arthurhguedes/antigravity-usage-dank-widget.git
cd antigravity-usage-dank-widget
py -3 -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements-app.txt
.venv\Scripts\pythonw.exe -m antigravity_usage.app
```

Use `pythonw.exe` para rodar sem deixar uma janela de console aberta. O ícone aparece na área de
notificação (bandeja, ao lado do relógio).

### Abrir automaticamente no login

- **Linux (DMS)**: não precisa — o plugin sobe automaticamente junto com a barra.
- **Linux (app standalone)**: crie `~/.config/autostart/antigravity-usage-app.desktop`:
  ```ini
  [Desktop Entry]
  Type=Application
  Name=Antigravity Usage
  Exec=/caminho/para/antigravity-usage-dank-widget/.venv/bin/python -m antigravity_usage.app
  ```
- **macOS**: crie um `LaunchAgent` em `~/Library/LaunchAgents/com.antigravity-usage-widget.plist`
  apontando para `.venv/bin/python -m antigravity_usage.app` com `RunAtLoad = true`.
- **Windows**: `Win+R` → `shell:startup` → crie um atalho para
  `"\caminho\antigravity-usage-dank-widget\.venv\Scripts\pythonw.exe" -m antigravity_usage.app` com
  **Iniciar em** na pasta do repositório.

---

## Configurações

Clique no ícone de engrenagem no topo do painel para ajustar (todas as opções persistem entre reinícios):

| Opção | Descrição |
|---|---|
| **Abrir login do Antigravity** | Abre um terminal rodando `agy` para autenticar ou trocar de conta Google. |
| **Tema** | `Antigravity` (azul `#3387ff` + logo oficial), `Padrão` (segue a cor primária/matugen do DMS + logo de medidor) ou `Konoha` (`#ff7800` + selo da Vila da Folha). |
| **Percentuais mostram** | Exibe o percentual **Usado** (padrão) ou **Restante** em todo o widget (painel, pílula e bandeja). A cor de alerta segue sempre o percentual gasto. |
| **Pílula da barra mostra** | `Ambas` (sessão/semanal Gemini, ex.: `71%/34%`), só `Sessão`, só `Semanal`, ou a `Maior` entre todas as cotas. |
| **Grupos no painel** | `Ativos` (mostra Gemini sempre e exibe `Claude / GPT` automaticamente quando houver consumo) ou `Todos` (exibe os dois grupos fixos). |
| **Idioma** | `Português` ou `English`. |

### Personalizar o badge do plano

Como `agy usage --json` não expõe o nome comercial do plano, o badge no canto superior direito exibe
`AGY` por padrão. Para mostrar o seu plano (ex.: `AI Pro`, `AI Ultra` ou `Free`), crie
`~/.gemini/antigravity-usage/config.json`:

```json
{
  "plan_label": "AI Pro"
}
```

Você também pode definir `"agy_path": "/caminho/completo/para/agy"` nesse mesmo arquivo caso a CLI
esteja instalada em um local fora do `PATH` padrão.

---

## Como funciona

O backend ([`antigravity_usage/core.py`](antigravity_usage/core.py)) combina **duas fontes locais e
oficiais**, e o widget consulta o JSON a cada 60 segundos (ou sob demanda pelo botão de atualizar
com `--force`):

1. **Cotas vivas via `agy usage --json`**:
   - Usa exclusivamente o comando oficial da CLI — **nenhuma credencial ou token OAuth é lido ou
     extraído**.
   - Mantém cache em disco em `~/.gemini/antigravity-usage/usage-api-cache.json` (TTL de 55 s, skip
     ocioso de até 5 min quando nenhum transcript local mudou, e backoff em caso de erro).
   - Se a CLI falhar ou ficar sem rede, o widget continua exibindo a última leitura válida com aviso
     de dado antigo (*stale*) e sem poluir o histórico de ritmo nem o histograma.
2. **Logs locais de conversas (`transcript.jsonl`)**:
   - Varre `~/.gemini/antigravity-cli/brain/`, `~/.gemini/antigravity-acp/brain/` e
     `~/.gemini/antigravity/brain/`.
   - Usa cache por arquivo (`mtime` + tamanho) em `usage-scan-cache.json` para reprocessar apenas
     conversas modificadas.
   - Calcula o custo equivalente de API por modelo e tipo de token (`input`, `output`, `thinking`,
     `cache_read` a 0,1× e `cache_creation` a 1,25×).

### Marcador de ritmo e reserva

O traço verde na barra indica onde o consumo atual chega no momento da renovação, usando o ritmo
recente (últimos ~45 min na janela de 5 h e ~24 h na semanal, caindo para a média da janela enquanto
o histórico ainda está acumulando):

- **Reserva**: parte da cota que, mantendo o ritmo atual, não será atingida antes da renovação.
- **Cota acaba antes do reset**: destaque em vermelho (`acaba em Xm`).
- **Renovação chega antes**: mostra quanto a cota duraria nesse ritmo (`dura Xh Ym nesse ritmo`).

---

## Desinstalação

```bash
rm -f ~/.local/bin/antigravity-usage-json ~/.local/bin/antigravity-usage-app
rm -f ~/.config/DankMaterialShell/plugins/AntigravityUsage
rm -rf ~/.gemini/antigravity-usage
```

Se quiser remover também as configurações do app standalone:
- Linux: `~/.config/antigravity-usage-widget`
- macOS: `~/Library/Preferences/antigravity-usage-widget`
- Windows: `%APPDATA%\antigravity-usage-widget`

---

## Solução de problemas

- **"Antigravity CLI ('agy') not found in PATH"**: confirme com `which agy` ou defina `agy_path` em
  `~/.gemini/antigravity-usage/config.json`.
- **Sem cotas no painel**: rode `agy usage --json` manualmente no terminal para verificar se a conta
  Google está autenticada (e não usando API key).
- **Editei o `.qml` no DankMaterialShell e a mudança não apareceu**: limpe o cache do Quickshell
  (`rm -rf ~/.cache/quickshell/qmlcache`) e reinicie o serviço (`systemctl --user restart dms.service`).
- **`ModuleNotFoundError: PySide6` no app standalone**: instale com `pip install -r requirements-app.txt`
  (ou use apenas o plugin do DMS, que não precisa do PySide6).

---

## Desenvolvimento e testes

Rodar a suíte de testes unitários e o smoke test QML em modo *headless* (exige zero avisos do motor QML):

```bash
QT_QPA_PLATFORM=offscreen python3 -m unittest discover -s tests -v
# ou com pytest:
QT_QPA_PLATFORM=offscreen python3 -m pytest tests/ -v
```

Regerar os prints do README diretamente a partir do QML:

```bash
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_SCALE_FACTOR=2 python3 docs/gerar_prints.py
```

---

## Licença

MIT — veja [LICENSE](LICENSE).

"Google", "Gemini" e "Antigravity" são marcas da Google LLC; "Claude" é marca da Anthropic PBC;
"Naruto"/Konohagakure pertence à Shueisha e detentores. Este projeto é independente e não possui
afiliação com nenhuma dessas marcas.
