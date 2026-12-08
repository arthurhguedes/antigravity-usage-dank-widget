import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.Common
import qs.Widgets
import qs.Services
import qs.Modules.Plugins

PluginComponent {
    id: root

    readonly property string home: Paths.strip(Paths.home)
    readonly property string scriptPath: home + "/.local/bin/antigravity-usage-json"

    property var stats: ({})
    property bool loading: true
    property bool failed: false

    // Aba ativa: "visao" | "ritmo" | "consumo" | "config"
    property string tela: "visao"
    // Grupo exibido nos aneis principais: "gemini" | "third_party"
    property string grupoAtivo: "gemini"

    property double atualizadoTs: 0
    property double tick: Date.now()

    readonly property var conta: root.stats.account || ({})
    readonly property var limites: root.stats.limits || []
    readonly property var serieDiaria: root.stats.daily || []
    readonly property var modelos30d: root.stats.models_30d || []

    readonly property bool dadoStale: !!root.stats.live_stale
    readonly property int idadeDado: root.stats.live_age_seconds || 0

    readonly property var barras: root.limites

    // Sempre monta exatamente 30 slots diarios terminando no ultimo dia com
    // dado (ou hoje), evitando que 1 unico dia vire um bloco solido gigante.
    readonly property var linhaTempo30d: {
        const mapa = {};
        let ultimoIso = "";
        for (let i = 0; i < root.serieDiaria.length; i++) {
            const d = root.serieDiaria[i];
            if (d && d.date) {
                mapa[d.date] = d;
                if (d.date > ultimoIso)
                    ultimoIso = d.date;
            }
        }
        let fim = new Date();
        if (ultimoIso) {
            const p = ultimoIso.split("-");
            if (p.length === 3)
                fim = new Date(parseInt(p[0], 10), parseInt(p[1], 10) - 1, parseInt(p[2], 10), 12, 0, 0);
        }
        const saida = [];
        for (let offset = 29; offset >= 0; offset--) {
            const dt = new Date(fim.getTime() - offset * 86400000);
            const iso = Qt.formatDate(dt, "yyyy-MM-dd");
            const real = mapa[iso];
            if (real) {
                saida.push(real);
            } else {
                saida.push({
                    date: iso,
                    cost_usd: 0,
                    tokens: 0,
                    by_model: {}
                });
            }
        }
        return saida;
    }

    readonly property bool temTerceirosAtivo: {
        for (let i = 0; i < root.barras.length; i++) {
            const b = root.barras[i];
            if (b.group === "third_party" && (b.is_active || (b.utilization || 0) > 0))
                return true;
        }
        return false;
    }

    readonly property var limiteSessaoGrupo: {
        const k = root.grupoAtivo === "third_party" ? "third_party_session" : "session";
        return root.limitePorKind(k);
    }

    readonly property var limiteSemanalGrupo: {
        const k = root.grupoAtivo === "third_party" ? "third_party_weekly" : "weekly_all";
        return root.limitePorKind(k);
    }

    function limitePorKind(kind) {
        for (let i = 0; i < root.barras.length; i++)
            if (root.barras[i].kind === kind)
                return root.barras[i];
        return null;
    }

    readonly property real pctPrincipal: {
        let maior = 0;
        for (let i = 0; i < root.barras.length; i++)
            maior = Math.max(maior, root.barras[i].utilization || 0);
        return maior;
    }
    readonly property color corPrincipal: root.corPara(root.pctPrincipal, root.corAcento)

    // ------------------------------------------------------ configuracoes

    readonly property string tema: (root.pluginData && root.pluginData.tema) || "antigravity"
    readonly property bool temaNebula: root.tema === "nebula"
    readonly property bool temaAntigravity: root.tema === "antigravity"
    readonly property string idioma: (root.pluginData && root.pluginData.idioma) || "pt"
    readonly property string modoPilula: (root.pluginData && root.pluginData.modoPilula) || "ambas"
    readonly property bool mostrarRestante: !!(root.pluginData && root.pluginData.mostrarRestante)

    function salvar(chave, valor) {
        if (!root.pluginService)
            return;
        root.pluginService.savePluginData(root.pluginId, chave, valor);
    }

    function comandoLogin() {
        if (Qt.platform.os === "windows")
            return ["cmd", "/c", "start", "", "cmd", "/k", "agy"];

        if (Qt.platform.os === "osx" || Qt.platform.os === "darwin")
            return ["osascript", "-e", 'tell application "Terminal" to do script "agy"', "-e", 'tell application "Terminal" to activate'];

        const inner = "export PATH=\"$HOME/.local/bin:$HOME/bin:$PATH\"; agy; echo; read -p \"" + root.t.loginPrompt + "\" _";
        const script = [
            "inner='" + inner + "'",
            "for t in ghostty alacritty xterm; do command -v \"$t\" >/dev/null 2>&1 && exec \"$t\" -e sh -c \"$inner\"; done",
            "for t in kitty foot; do command -v \"$t\" >/dev/null 2>&1 && exec \"$t\" sh -c \"$inner\"; done",
            "command -v wezterm >/dev/null 2>&1 && exec wezterm start -- sh -c \"$inner\"",
            "command -v notify-send >/dev/null 2>&1 && notify-send 'Antigravity' 'Nenhum terminal encontrado. Rode: agy'"
        ].join(" ; ");
        return ["sh", "-c", script];
    }

    function fazerLogin() {
        Quickshell.execDetached(root.comandoLogin());
        ToastService.showInfo(root.t.loginToast);
    }

    // ------------------------------------------------------------- textos

    readonly property var t: root.idioma === "en" ? ({
        header: "Antigravity",
        abaVisao: "Overview",
        abaRitmo: "Pace",
        abaConsumo: "Usage",
        falha: "Could not read Antigravity usage data.",
        semDados: "No active quota data right now.",
        sessaoCurto: "Session 5h",
        semanalCurto: "Weekly 7d",
        sessao: "Session",
        semanal: "Weekly",
        usadoCurto: "used",
        restanteCurto: "left",
        renovaCurto: "↻ ",
        inativo: "Idle",
        reservaCurto: " reserve",
        duraAte: "ok until reset",
        acabaEm: d => "hits cap in " + d,
        duraRitmo: d => d + " at pace",
        janelasInfo: (q, w) => "Est. " + q + " quotas · " + w + " windows left",
        ritmoLabel: "Pace",
        reservaLabel: "Reserve",
        janelasLabel: "5h windows",
        cotasLabel: "Est. quotas",
        hoje: "Today",
        custo30d: "30d Cost",
        tokens5h: "Tokens 5h",
        tokens30d: "30d",
        modelosTitulo: "Model mix · 30d",
        atividade30d: "30-day activity",
        semModelos: "No local model activity yet.",
        tokensCentro: "tokens",
        diaSemUso: "No usage recorded on this day.",
        aviso: "API-equivalent estimates from local Antigravity logs; subscription billing is fixed.",
        agoraMesmo: "Synced just now",
        haMin: n => "Synced " + n + " min ago",
        haHoras: n => "Synced " + n + "h ago",
        semResposta: a => "CLI unreachable · cached " + a,
        idadeAgora: "just now",
        idadeMin: n => n + " min ago",
        idadeHoras: n => n + "h ago",
        custo: "Cost",
        token: "Tokens",
        semSerie: "Collecting pace samples — histogram fills as the widget runs.",
        semCusto: "No usage recorded in the last 30 days.",
        usado: " used",
        totalEst: "30-day API est.",
        menosDeUm: "<1m",
        configuracoes: "Settings",
        atualizar: "Refresh",
        voltar: "Back",
        login: "Sign in with agy",
        loginDesc: "Opens a terminal running 'agy' to sign in with your Google account.",
        loginToast: "Opening terminal for Antigravity…",
        loginPrompt: "Press Enter to close...",
        tema: "Theme",
        temaAntigravity: "Antigravity",
        temaPadrao: "System",
        temaNebula: "Nebula",
        idiomaLabel: "Language",
        pilulaLabel: "Bar pill",
        pilulaAmbas: "Both",
        pilula5h: "5h",
        pilula7d: "7d",
        pilulaMaior: "Peak",
        modoLabel: "Ring readout",
        modoUsado: "Used",
        modoRestante: "Remaining",
        eixoInicio: "-30d",
        eixoMeio: "-15d",
        eixoFim: "Today"
    }) : ({
        header: "Antigravity",
        abaVisao: "Visão geral",
        abaRitmo: "Ritmo",
        abaConsumo: "Consumo",
        falha: "Não foi possível ler os dados de uso do Antigravity.",
        semDados: "Sem dados de cota disponíveis no momento.",
        sessaoCurto: "Sessão 5h",
        semanalCurto: "Semanal 7d",
        sessao: "Sessão",
        semanal: "Semanal",
        usadoCurto: "usado",
        restanteCurto: "livre",
        renovaCurto: "↻ ",
        inativo: "Sem uso",
        reservaCurto: " reserva",
        duraAte: "folga até renovar",
        acabaEm: d => "esgota em " + d,
        duraRitmo: d => "dura " + d,
        janelasInfo: (q, w) => "Est. " + q + " cotas · " + w + " janelas até renovar",
        ritmoLabel: "Ritmo",
        reservaLabel: "Reserva",
        janelasLabel: "Janelas 5h",
        cotasLabel: "Cotas est.",
        hoje: "Hoje",
        custo30d: "30 dias",
        tokens5h: "Tokens 5h",
        tokens30d: "30d",
        modelosTitulo: "Distribuição por modelo · 30d",
        atividade30d: "Atividade nos últimos 30 dias",
        semModelos: "Sem uso local registrado ainda.",
        tokensCentro: "tokens",
        diaSemUso: "Sem consumo registrado neste dia.",
        aviso: "Estimativa local pelos transcripts do Antigravity a preço de API; seu plano é fixo.",
        agoraMesmo: "Sincronizado agora",
        haMin: n => "Sincronizado há " + n + " min",
        haHoras: n => "Sincronizado há " + n + "h",
        semResposta: a => "CLI sem resposta · cache de " + a,
        idadeAgora: "agora mesmo",
        idadeMin: n => n + " min atrás",
        idadeHoras: n => n + "h atrás",
        custo: "Custo",
        token: "Tokens",
        semSerie: "Coletando amostras — o histograma preenche conforme o widget roda.",
        semCusto: "Nenhum uso registrado nos últimos 30 dias.",
        usado: " usado",
        totalEst: "Total est. (30 dias)",
        menosDeUm: "<1m",
        configuracoes: "Configurações",
        atualizar: "Atualizar",
        voltar: "Voltar",
        login: "Autenticar com agy",
        loginDesc: "Abre um terminal rodando 'agy' para entrar com sua conta Google.",
        loginToast: "Abrindo terminal para o Antigravity…",
        loginPrompt: "Pressione Enter para fechar...",
        tema: "Tema",
        temaAntigravity: "Antigravity",
        temaPadrao: "Padrão",
        temaNebula: "Nebula",
        idiomaLabel: "Idioma",
        pilulaLabel: "Pílula da barra",
        pilulaAmbas: "Ambas",
        pilula5h: "5h",
        pilula7d: "7d",
        pilulaMaior: "Pico",
        modoLabel: "Leitura dos anéis",
        modoUsado: "Usado",
        modoRestante: "Livre",
        eixoInicio: "-30d",
        eixoMeio: "-15d",
        eixoFim: "Hoje"
    })

    readonly property var meses: root.idioma === "en"
        ? ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        : ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"]

    // ------------------------------------------------------------ paleta

    readonly property color corAcento: {
        if (root.temaNebula)
            return "#a855f7";
        if (root.temaAntigravity)
            return "#3b82f6";
        return Theme.primary;
    }

    readonly property color corSecundaria: {
        if (root.temaNebula)
            return "#ec4899";
        if (root.temaAntigravity)
            return "#06b6d4";
        return Theme.success;
    }

    readonly property color corTextoAcento: (root.temaNebula || root.temaAntigravity) ? "#ffffff" : Theme.primaryText

    readonly property var paletaDonut: [
        root.corAcento,
        root.corSecundaria,
        root.temaNebula ? "#38bdf8" : "#8b5cf6",
        "#10b981",
        "#f59e0b"
    ]

    function corPara(pct, baseCor) {
        if (pct >= 90)
            return Theme.error;
        if (pct >= 70)
            return "#f59e0b";
        return baseCor !== undefined ? baseCor : root.corAcento;
    }

    // ---------------------------------------------------------- formatacao

    function agruparMilhares(s) {
        return s.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
    }

    function formatarUsd(v) {
        if (v === undefined || v === null)
            return "$0.00";
        const partes = v.toFixed(2).split(".");
        return "$" + root.agruparMilhares(partes[0]) + "." + partes[1];
    }

    function formatarUsdCurto(v) {
        if (v === undefined || v === null)
            return "$0";
        if (v >= 10)
            return "$" + root.agruparMilhares(Math.round(v).toString());
        return "$" + v.toFixed(2);
    }

    function formatarTokens(n) {
        if (!n)
            return "0";
        if (n >= 1e9)
            return (n / 1e9).toFixed(1) + "B";
        if (n >= 1e6)
            return (n >= 1e7 ? Math.round(n / 1e6) : (n / 1e6).toFixed(1).replace(/\.0$/, "")) + "M";
        if (n >= 1e3)
            return Math.round(n / 1e3) + "K";
        return String(n);
    }

    function formatarPct(v) {
        if (v === undefined || v === null)
            return "0";
        const arredondado = Math.round(v);
        if (Math.abs(v - arredondado) < 0.05)
            return String(arredondado);
        const s = v.toFixed(1);
        return root.idioma === "en" ? s : s.replace(".", ",");
    }

    function formatarDiaCurto(iso) {
        const p = String(iso).split("-");
        if (p.length < 3)
            return String(iso);
        const mes = root.meses[parseInt(p[1], 10) - 1];
        const dia = parseInt(p[2], 10);
        return root.idioma === "en" ? (mes + " " + dia) : (dia + " de " + mes);
    }

    function formatarInstante(epochSeg) {
        const d = new Date(epochSeg * 1000);
        const hora = Qt.formatDateTime(d, root.idioma === "en" ? "h:mm AP" : "HH:mm");
        return root.formatarDiaCurto(Qt.formatDate(d, "yyyy-MM-dd")) + ", " + hora;
    }

    function formatarIdade(seg) {
        if (seg < 60)
            return root.t.idadeAgora;
        const min = Math.floor(seg / 60);
        if (min < 60)
            return root.t.idadeMin(min);
        return root.t.idadeHoras(Math.floor(min / 60));
    }

    function textoFrescor() {
        if (root.dadoStale)
            return root.t.semResposta(root.formatarIdade(root.idadeDado));
        return root.formatarAtualizado();
    }

    function formatarAtualizado() {
        if (root.atualizadoTs <= 0)
            return "";
        const seg = Math.max(0, Math.floor((root.tick - root.atualizadoTs) / 1000));
        if (seg < 60)
            return root.t.agoraMesmo;
        const min = Math.floor(seg / 60);
        if (min < 60)
            return root.t.haMin(min);
        return root.t.haHoras(Math.floor(min / 60));
    }

    function formatarDuracao(minutos) {
        if (minutos === undefined || minutos === null)
            return "";
        const totalMin = Math.round(minutos);
        if (totalMin <= 0)
            return root.t.menosDeUm;
        if (totalMin < 60)
            return totalMin + "m";
        const horas = Math.floor(totalMin / 60);
        const m = totalMin % 60;
        if (horas < 24)
            return m === 0 ? horas + "h" : horas + "h " + m + "m";
        const dias = Math.floor(horas / 24);
        const horasResto = horas % 24;
        return horasResto === 0 ? dias + "d" : dias + "d " + horasResto + "h";
    }

    function pctExibido(l) {
        if (!l)
            return 0;
        return root.mostrarRestante ? (l.remaining_pct || 0) : (l.utilization || 0);
    }

    readonly property var horizonteDuracaoMin: ({
        "5h": 15 * 60,
        "weekly": 21 * 24 * 60
    })

    function duracaoExibivel(l) {
        if (!l || l.duration_minutes === undefined || l.duration_minutes === null)
            return false;
        const teto = root.horizonteDuracaoMin[l.window];
        return teto === undefined || l.duration_minutes <= teto;
    }

    function statusAnel(l) {
        if (!l || !l.is_active)
            return root.t.inativo;
        if (l.limited_by === "cap")
            return root.t.acabaEm(root.formatarDuracao(l.duration_minutes));
        if (l.reserve_pct !== undefined && l.reserve_pct !== null && l.reserve_pct > 0)
            return root.formatarPct(l.reserve_pct) + "%" + root.t.reservaCurto;
        if (l.limited_by === "reset" && root.duracaoExibivel(l))
            return root.t.duraRitmo(root.formatarDuracao(l.duration_minutes));
        return root.t.duraAte;
    }

    function rotuloChipLimite(l) {
        if (!l)
            return "";
        const janela = l.window === "5h" ? "5h" : (l.window === "weekly" ? "7d" : (l.window || ""));
        return (l.group_label || l.group_name || "") + " · " + janela;
    }

    function segmentosDeModelos(lista) {
        if (!lista || lista.length === 0)
            return [];
        const ordenado = lista.slice().sort((a, b) => (b.cost_usd || 0) - (a.cost_usd || 0));
        let total = 0;
        for (let i = 0; i < ordenado.length; i++)
            total += (ordenado[i].cost_usd || 0) > 0 ? ordenado[i].cost_usd : (ordenado[i].tokens || 0);
        if (total <= 0)
            return [];

        const topo = [];
        let restoVal = 0;
        let restoTok = 0;
        let restoCusto = 0;
        for (let i = 0; i < ordenado.length; i++) {
            const m = ordenado[i];
            const val = (m.cost_usd || 0) > 0 ? m.cost_usd : (m.tokens || 0);
            if (i < 4) {
                topo.push({
                    nome: m.model || m.nome || "unknown",
                    cost_usd: m.cost_usd || 0,
                    tokens: m.tokens || 0,
                    frac: val / total,
                    pct: Math.round((val / total) * 100)
                });
            } else {
                restoVal += val;
                restoTok += m.tokens || 0;
                restoCusto += m.cost_usd || 0;
            }
        }
        if (restoVal > 0) {
            topo.push({
                nome: root.idioma === "en" ? "other" : "outros",
                cost_usd: restoCusto,
                tokens: restoTok,
                frac: restoVal / total,
                pct: Math.round((restoVal / total) * 100)
            });
        }
        let cursor = -90;
        const gap = topo.length > 1 ? 4 : 0;
        for (let i = 0; i < topo.length; i++) {
            const sweep = Math.max(2, topo[i].frac * 360 - gap);
            topo[i].start = cursor;
            topo[i].sweep = sweep;
            topo[i].cor = root.paletaDonut[i % root.paletaDonut.length];
            cursor += topo[i].frac * 360;
        }
        return topo;
    }

    readonly property var segmentos30d: root.segmentosDeModelos(root.modelos30d)

    readonly property string textoPill: {
        const s = root.limitePorKind("session");
        const w = root.limitePorKind("weekly_all");
        const maiorPct = root.mostrarRestante ? (100 - root.pctPrincipal) : root.pctPrincipal;
        const maior = Math.round(maiorPct) + "%";
        switch (root.modoPilula) {
        case "5h":
            return s ? Math.round(root.pctExibido(s)) + "%" : maior;
        case "7d":
            return w ? Math.round(root.pctExibido(w)) + "%" : maior;
        case "maior":
            return maior;
        default:
            if (s && w)
                return Math.round(root.pctExibido(s)) + "% · " + Math.round(root.pctExibido(w)) + "%";
            return maior;
        }
    }

    // --------------------------------------------------- logos vetoriais

    readonly property string logoAntigravity: "M5.68 92.03C4.44 91.54 4.00 90.98 4.00 89.85C4.00 88.36 4.81 87.01 7.38 84.29C12.77 78.59 16.40 71.76 20.22 60.22C21.42 56.58 22.26 53.72 26.22 39.69C28.56 31.43 30.67 25.41 32.74 21.09C36.39 13.47 40.72 9.21 46.23 7.83C47.54 7.50 48.19 7.43 50.09 7.43C55.05 7.43 58.34 8.86 61.94 12.60C63.85 14.58 65.42 16.91 67.07 20.20C69.46 24.93 71.50 30.71 74.28 40.57C75.17 43.73 76.51 48.48 77.26 51.11C80.93 64.13 84.23 72.29 88.27 78.44C89.75 80.71 90.87 82.10 93.10 84.49C95.27 86.79 96.00 88.07 96.00 89.54C96.00 90.30 95.92 90.55 95.58 90.96C94.37 92.40 91.73 92.57 89.19 91.38C86.09 89.91 80.97 85.40 77.54 81.11C75.53 78.58 72.90 74.55 69.96 69.48C64.23 59.60 61.61 56.53 57.12 54.46C54.87 53.42 53.64 53.20 50.16 53.20C46.91 53.20 46.27 53.29 44.13 54.08C41.28 55.12 38.86 56.97 36.51 59.90C34.84 61.98 33.77 63.64 30.67 68.92C27.63 74.10 24.94 78.29 23.22 80.50C18.84 86.13 12.91 91.08 9.43 92.00C8.39 92.28 6.35 92.29 5.68 92.03Z"

    // Estrela orbital de 4 pontas (tema Nebula)
    readonly property string logoNebula: "M50 4C53 29 71 47 96 50C71 53 53 71 50 96C47 71 29 53 4 50C29 47 47 29 50 4Z"

    // Anel orbital com nucleo (tema Padrao)
    readonly property string logoOrbita: "M50 8C73.2 8 92 26.8 92 50C92 73.2 73.2 92 50 92C26.8 92 8 73.2 8 50C8 26.8 26.8 8 50 8ZM50 20C33.4 20 20 33.4 20 50C20 66.6 33.4 80 50 80C66.6 80 80 66.6 80 50C80 33.4 66.6 20 50 20ZM50 36C57.7 36 64 42.3 64 50C64 57.7 57.7 64 50 64C42.3 64 36 57.7 36 50C36 42.3 42.3 36 50 36Z"

    // -------------------------------------------------------- componentes

    component LogoVetor: Item {
        id: logoRoot
        property string caminho: ""
        property color corIcone: Theme.primary
        readonly property real lado: Math.min(width, height)

        Shape {
            width: 100
            height: 100
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            transform: [
                Scale {
                    xScale: logoRoot.lado / 100
                    yScale: logoRoot.lado / 100
                },
                Translate {
                    x: (logoRoot.width - logoRoot.lado) / 2
                    y: (logoRoot.height - logoRoot.lado) / 2
                }
            ]

            ShapePath {
                fillColor: logoRoot.corIcone
                strokeWidth: 0
                strokeColor: "transparent"
                fillRule: ShapePath.OddEvenFill
                PathSvg {
                    path: logoRoot.caminho
                }
            }
        }
    }

    component IconeWidget: LogoVetor {
        caminho: {
            if (root.temaNebula)
                return root.logoNebula;
            if (root.temaAntigravity)
                return root.logoAntigravity;
            return root.logoOrbita;
        }
    }

    // Mini anel de progresso para a pilula da barra do desktop.
    component MiniAnel: Item {
        id: miniRoot
        property real fracao: 0
        property color cor: Theme.primary
        width: 18
        height: 18

        Shape {
            anchors.fill: parent
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.withAlpha(miniRoot.cor, 0.25)
                strokeWidth: 2.2
                PathAngleArc {
                    centerX: miniRoot.width / 2
                    centerY: miniRoot.height / 2
                    radiusX: miniRoot.width / 2 - 2
                    radiusY: miniRoot.height / 2 - 2
                    startAngle: 0
                    sweepAngle: 360
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: miniRoot.cor
                strokeWidth: 2.2
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: miniRoot.width / 2
                    centerY: miniRoot.height / 2
                    radiusX: miniRoot.width / 2 - 2
                    radiusY: miniRoot.height / 2 - 2
                    startAngle: -90
                    sweepAngle: Math.max(0, Math.min(miniRoot.fracao, 1)) * 360
                }
            }
        }

        IconeWidget {
            anchors.centerIn: parent
            width: 9
            height: 9
            corIcone: miniRoot.cor
        }
    }

    // Grafico circular principal de uma janela de cota (5h ou semanal),
    // com arco animado, marcador orbital de ritmo e resumo abaixo.
    component AnelCota: Column {
        id: anelRoot
        property var limite: null
        property string titulo: ""
        property color corBase: root.corAcento
        property real diametro: 112
        property real espessura: 9
        property bool compacto: false

        readonly property var lim: anelRoot.limite || ({
            kind: "",
            window: "",
            is_active: false,
            utilization: 0,
            remaining_pct: 100,
            resets_in: "",
            reserve_pct: null,
            projected_pct: null,
            duration_minutes: null,
            limited_by: null
        })

        readonly property real pctValor: root.pctExibido(anelRoot.lim)
        readonly property real fracao: Math.max(0, Math.min(anelRoot.pctValor / 100, 1))
        readonly property color corAtiva: anelRoot.lim.is_active ? root.corPara(anelRoot.lim.utilization, anelRoot.corBase) : Theme.surfaceVariantText

        readonly property real fracaoMarcador: {
            const p = anelRoot.lim.projected_pct;
            if (p === undefined || p === null || p <= 0 || !anelRoot.lim.is_active)
                return -1;
            const v = root.mostrarRestante ? p : (anelRoot.lim.utilization + p);
            return Math.max(0, Math.min(v / 100, 0.995));
        }

        readonly property real raioArco: (anelRoot.diametro - anelRoot.espessura) / 2 - 3
        readonly property real anguloMarcadorRad: (-90 + anelRoot.fracaoMarcador * 360) * Math.PI / 180

        spacing: 6

        Item {
            width: anelRoot.diametro
            height: anelRoot.diametro
            anchors.horizontalCenter: parent.horizontalCenter

            Shape {
                anchors.fill: parent
                antialiasing: true

                // Halo orbital externo sutil
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Theme.withAlpha(anelRoot.corAtiva, 0.14)
                    strokeWidth: 1
                    PathAngleArc {
                        centerX: anelRoot.diametro / 2
                        centerY: anelRoot.diametro / 2
                        radiusX: anelRoot.diametro / 2 - 1
                        radiusY: anelRoot.diametro / 2 - 1
                        startAngle: 0
                        sweepAngle: 360
                    }
                }

                // Trilho circular de fundo
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Theme.surfaceContainerHigh
                    strokeWidth: anelRoot.espessura
                    PathAngleArc {
                        centerX: anelRoot.diametro / 2
                        centerY: anelRoot.diametro / 2
                        radiusX: anelRoot.raioArco
                        radiusY: anelRoot.raioArco
                        startAngle: 0
                        sweepAngle: 360
                    }
                }

                // Arco preenchido animado
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: anelRoot.corAtiva
                    strokeWidth: anelRoot.espessura
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        id: arcoPreenchido
                        centerX: anelRoot.diametro / 2
                        centerY: anelRoot.diametro / 2
                        radiusX: anelRoot.raioArco
                        radiusY: anelRoot.raioArco
                        startAngle: -90
                        sweepAngle: anelRoot.fracao > 0 ? Math.max(4, anelRoot.fracao * 360) : 0

                        Behavior on sweepAngle {
                            NumberAnimation {
                                duration: 420
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }

            // Ponto orbital do marcador de ritmo na circunferencia
            Rectangle {
                visible: anelRoot.fracaoMarcador >= 0
                width: 9
                height: 9
                radius: 4.5
                x: anelRoot.diametro / 2 + Math.cos(anelRoot.anguloMarcadorRad) * anelRoot.raioArco - width / 2
                y: anelRoot.diametro / 2 + Math.sin(anelRoot.anguloMarcadorRad) * anelRoot.raioArco - height / 2
                color: anelRoot.lim.limited_by === "cap" ? Theme.error : Theme.success
                border.width: 2
                border.color: Theme.surfaceContainerLow
            }

            // Leitura central
            Column {
                anchors.centerIn: parent
                spacing: 0

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.formatarPct(anelRoot.pctValor) + "%"
                    color: anelRoot.lim.is_active ? Theme.surfaceText : Theme.surfaceVariantText
                    font.pixelSize: anelRoot.diametro >= 110 ? 22 : 18
                    font.weight: Font.Bold
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.mostrarRestante ? root.t.restanteCurto : root.t.usadoCurto
                    color: Theme.surfaceVariantText
                    font.pixelSize: 10
                    opacity: 0.85
                }
            }
        }

        Column {
            visible: !anelRoot.compacto
            width: parent.width
            spacing: 3

            StyledText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: anelRoot.titulo
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.DemiBold
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                height: 20
                width: resetTxt.implicitWidth + 14
                radius: height / 2
                color: Theme.surfaceContainerHigh

                StyledText {
                    id: resetTxt
                    anchors.centerIn: parent
                    text: anelRoot.lim.resets_in ? (root.t.renovaCurto + anelRoot.lim.resets_in) : root.t.inativo
                    color: Theme.surfaceVariantText
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
            }

            StyledText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: root.statusAnel(anelRoot.lim)
                color: anelRoot.lim.limited_by === "cap" ? Theme.error : Theme.surfaceVariantText
                font.pixelSize: 11
            }
        }
    }

    // Grafico de rosca multi-segmento para distribuicao por modelo.
    component DonutModelos: Item {
        id: donutRoot
        property var segmentos: []
        property string centroValor: "0"
        property string centroSub: root.t.tokensCentro
        property real diametro: 88
        property real espessura: 9

        readonly property real raio: (donutRoot.diametro - donutRoot.espessura) / 2 - 2
        width: diametro
        height: diametro

        Shape {
            anchors.fill: parent
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.surfaceContainerHigh
                strokeWidth: donutRoot.espessura
                PathAngleArc {
                    centerX: donutRoot.diametro / 2
                    centerY: donutRoot.diametro / 2
                    radiusX: donutRoot.raio
                    radiusY: donutRoot.raio
                    startAngle: 0
                    sweepAngle: 360
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: donutRoot.segmentos.length > 0 ? donutRoot.segmentos[0].cor : "transparent"
                strokeWidth: donutRoot.espessura
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: donutRoot.diametro / 2
                    centerY: donutRoot.diametro / 2
                    radiusX: donutRoot.raio
                    radiusY: donutRoot.raio
                    startAngle: donutRoot.segmentos.length > 0 ? donutRoot.segmentos[0].start : 0
                    sweepAngle: donutRoot.segmentos.length > 0 ? donutRoot.segmentos[0].sweep : 0
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: donutRoot.segmentos.length > 1 ? donutRoot.segmentos[1].cor : "transparent"
                strokeWidth: donutRoot.espessura
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: donutRoot.diametro / 2
                    centerY: donutRoot.diametro / 2
                    radiusX: donutRoot.raio
                    radiusY: donutRoot.raio
                    startAngle: donutRoot.segmentos.length > 1 ? donutRoot.segmentos[1].start : 0
                    sweepAngle: donutRoot.segmentos.length > 1 ? donutRoot.segmentos[1].sweep : 0
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: donutRoot.segmentos.length > 2 ? donutRoot.segmentos[2].cor : "transparent"
                strokeWidth: donutRoot.espessura
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: donutRoot.diametro / 2
                    centerY: donutRoot.diametro / 2
                    radiusX: donutRoot.raio
                    radiusY: donutRoot.raio
                    startAngle: donutRoot.segmentos.length > 2 ? donutRoot.segmentos[2].start : 0
                    sweepAngle: donutRoot.segmentos.length > 2 ? donutRoot.segmentos[2].sweep : 0
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: donutRoot.segmentos.length > 3 ? donutRoot.segmentos[3].cor : "transparent"
                strokeWidth: donutRoot.espessura
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: donutRoot.diametro / 2
                    centerY: donutRoot.diametro / 2
                    radiusX: donutRoot.raio
                    radiusY: donutRoot.raio
                    startAngle: donutRoot.segmentos.length > 3 ? donutRoot.segmentos[3].start : 0
                    sweepAngle: donutRoot.segmentos.length > 3 ? donutRoot.segmentos[3].sweep : 0
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: donutRoot.segmentos.length > 4 ? donutRoot.segmentos[4].cor : "transparent"
                strokeWidth: donutRoot.espessura
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: donutRoot.diametro / 2
                    centerY: donutRoot.diametro / 2
                    radiusX: donutRoot.raio
                    radiusY: donutRoot.raio
                    startAngle: donutRoot.segmentos.length > 4 ? donutRoot.segmentos[4].start : 0
                    sweepAngle: donutRoot.segmentos.length > 4 ? donutRoot.segmentos[4].sweep : 0
                }
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 0

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: donutRoot.centroValor
                color: Theme.surfaceText
                font.pixelSize: 14
                font.weight: Font.Bold
            }

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: donutRoot.centroSub
                color: Theme.surfaceVariantText
                font.pixelSize: 10
            }
        }
    }

    component Tela: Column {
        readonly property real larguraUtil: width - leftPadding - rightPadding
        leftPadding: Theme.spacingS
        rightPadding: Theme.spacingS
        spacing: Theme.spacingS
    }

    component Cartao: Rectangle {
        default property alias conteudo: interno.data
        property real espacamento: Theme.spacingS
        readonly property real larguraUtil: width - Theme.spacingM * 2

        implicitHeight: interno.implicitHeight + Theme.spacingM * 2
        radius: Theme.cornerRadius + 2
        color: Theme.surfaceContainerLow
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.16)

        Column {
            id: interno
            x: Theme.spacingM
            y: Theme.spacingM
            width: parent.width - Theme.spacingM * 2
            spacing: parent.espacamento
        }
    }

    // Controle segmentado em pilula (para abas superiores e troca de grupo).
    component Segmentado: Rectangle {
        id: segRoot
        property var opcoes: []      // [{ rotulo, valor, ponto }]
        property var valorAtual: null
        property real altura: 32
        signal escolhido(var valor)

        height: altura
        radius: height / 2
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.16)

        Row {
            anchors.fill: parent
            anchors.margins: 3
            spacing: 2

            Repeater {
                model: segRoot.opcoes

                delegate: Rectangle {
                    id: segItem
                    required property var modelData
                    readonly property bool ativo: segRoot.valorAtual === modelData.valor

                    width: (segRoot.width - 6 - 2 * Math.max(segRoot.opcoes.length - 1, 0)) / Math.max(segRoot.opcoes.length, 1)
                    height: parent.height
                    radius: height / 2
                    color: segItem.ativo ? root.corAcento : (segArea.containsMouse ? Theme.surfaceContainerHighest : "transparent")

                    Behavior on color {
                        ColorAnimation {
                            duration: 140
                        }
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 5

                        Rectangle {
                            visible: !!segItem.modelData.ponto
                            width: 6
                            height: 6
                            radius: 3
                            color: segItem.ativo ? root.corTextoAcento : root.corSecundaria
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        StyledText {
                            text: segItem.modelData.rotulo
                            color: segItem.ativo ? root.corTextoAcento : Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: segItem.ativo ? Font.DemiBold : Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: segArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!segItem.ativo)
                                segRoot.escolhido(segItem.modelData.valor);
                        }
                    }
                }
            }
        }
    }

    component Chips: Column {
        id: chipsRoot
        property string rotulo: ""
        property var opcoes: []
        property var valorAtual: null
        signal escolhido(var valor)

        spacing: Theme.spacingXS

        StyledText {
            visible: chipsRoot.rotulo.length > 0
            text: chipsRoot.rotulo
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.Medium
        }

        Flow {
            width: chipsRoot.width
            spacing: Theme.spacingXS

            Repeater {
                model: chipsRoot.opcoes

                delegate: Rectangle {
                    id: chipRoot
                    required property var modelData
                    readonly property bool ativo: chipsRoot.valorAtual === modelData.valor

                    height: 30
                    width: chipTexto.implicitWidth + Theme.spacingM * 2
                    radius: height / 2
                    color: chipRoot.ativo ? root.corAcento : (chipArea.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                    border.width: chipRoot.ativo ? 0 : 1
                    border.color: Theme.withAlpha(Theme.outline, 0.35)

                    Behavior on color {
                        ColorAnimation {
                            duration: 120
                        }
                    }

                    StyledText {
                        id: chipTexto
                        anchors.centerIn: parent
                        text: chipRoot.modelData.rotulo
                        color: chipRoot.ativo ? root.corTextoAcento : Theme.surfaceText
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: chipArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!chipRoot.ativo)
                                chipsRoot.escolhido(chipRoot.modelData.valor);
                        }
                    }
                }
            }
        }
    }

    // Grafico de barras esguias com linha de base (30 dias preenchidos ou histograma).
    component GraficoBarras: Item {
        id: graficoRoot
        property var valores: []
        property color cor: root.corAcento
        property int selecionado: -1
        property bool interativo: true
        signal selecao(int indice)

        readonly property real maximo: {
            let m = 0;
            for (let i = 0; i < graficoRoot.valores.length; i++)
                m = Math.max(m, graficoRoot.valores[i] || 0);
            return m;
        }

        height: 54

        Row {
            id: linhaBarras
            anchors.fill: parent
            spacing: 3

            Repeater {
                model: graficoRoot.valores.length

                delegate: Item {
                    id: barraItem
                    required property int index
                    readonly property real valor: graficoRoot.valores[barraItem.index] || 0
                    readonly property bool ativo: graficoRoot.selecionado === barraItem.index

                    width: Math.max(2, (graficoRoot.width - linhaBarras.spacing * Math.max(graficoRoot.valores.length - 1, 0)) / Math.max(graficoRoot.valores.length, 1))
                    height: graficoRoot.height

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: barraItem.ativo ? Theme.withAlpha(graficoRoot.cor, 0.16) : "transparent"
                    }

                    // Ponto/traco sutil de base para dias sem uso (evita lacunas vazias)
                    Rectangle {
                        visible: barraItem.valor <= 0
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(barraItem.width, 6)
                        height: 3
                        radius: 1.5
                        color: Theme.surfaceContainerHighest
                        opacity: 0.65
                    }

                    // Barra arredondada estilo capsula
                    Rectangle {
                        visible: barraItem.valor > 0
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(barraItem.width, 10)
                        height: graficoRoot.maximo > 0 ? Math.max(5, barraItem.height * (barraItem.valor / graficoRoot.maximo)) : 0
                        radius: Math.min(width / 2, 4)
                        color: graficoRoot.cor
                        opacity: graficoRoot.selecionado < 0 || barraItem.ativo ? 1 : 0.42

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 120
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: graficoRoot.interativo
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: graficoRoot.selecao(barraItem.index)
                        onClicked: graficoRoot.selecao(barraItem.index)
                    }
                }
            }
        }
    }

    // Tile compacto de metrica
    component TileKpi: Rectangle {
        id: tileRoot
        property string rotulo: ""
        property string valor: ""
        property string detalhe: ""
        property color corDetalhe: Theme.surfaceVariantText

        height: 74
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerLow
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.16)

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 2

            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: tileRoot.rotulo
                color: Theme.surfaceVariantText
                font.pixelSize: 11
            }

            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: tileRoot.valor
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Font.Bold
            }

            StyledText {
                visible: tileRoot.detalhe.length > 0
                width: parent.width
                elide: Text.ElideRight
                text: tileRoot.detalhe
                color: tileRoot.corDetalhe
                font.pixelSize: 10
            }
        }
    }

    // --------------------------------------------------------------- dados

    function atualizar(forcar) {
        const argv = forcar ? [root.scriptPath, "--force"] : [root.scriptPath];
        Proc.runCommand("antigravityUsage.refresh", argv, (stdout, exitCode) => {
            if (exitCode === 0) {
                try {
                    root.stats = JSON.parse(stdout);
                    root.failed = false;
                    root.atualizadoTs = Date.now();
                    root.tick = root.atualizadoTs;
                } catch (e) {
                    root.failed = true;
                }
            } else {
                root.failed = true;
            }
            root.loading = false;
        });
    }

    Component.onCompleted: {
        loadPluginData();
        if (visibilityCommand)
            Qt.callLater(checkVisibility);
        root.atualizar(false);
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.atualizar(false)
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.tick = Date.now()
    }

    popoutWidth: 400
    popoutHeight: 650

    horizontalBarPill: Component {
        Row {
            spacing: 6

            MiniAnel {
                fracao: root.loading || root.failed ? 0 : (root.mostrarRestante ? (100 - root.pctPrincipal) / 100 : root.pctPrincipal / 100)
                cor: root.loading ? Theme.surfaceText : root.corPrincipal
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                text: root.loading ? "…" : (root.failed ? "?" : root.textoPill)
                color: root.loading ? Theme.surfaceText : root.corPrincipal
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Bold
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Theme.spacingXS

            MiniAnel {
                fracao: root.loading || root.failed ? 0 : (root.mostrarRestante ? (100 - root.pctPrincipal) / 100 : root.pctPrincipal / 100)
                cor: root.loading ? Theme.surfaceText : root.corPrincipal
                anchors.horizontalCenter: parent.horizontalCenter
            }

            StyledText {
                text: root.loading ? "…" : (root.failed ? "?" : root.textoPill)
                color: root.loading ? Theme.surfaceText : root.corPrincipal
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Bold
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    popoutContent: Component {
        PopoutComponent {
            id: popout

            property int diaSelecionado: -1
            property string modoCusto: "custo"
            property string janelaPlano: "session"
            property int pontoSelecionado: -1

            readonly property var diaAtual: {
                const s = root.linhaTempo30d;
                if (s.length === 0)
                    return null;
                const i = popout.diaSelecionado >= 0 && popout.diaSelecionado < s.length ? popout.diaSelecionado : s.length - 1;
                return s[i];
            }

            readonly property var segmentosDiaAtual: {
                const d = popout.diaAtual;
                if (!d || !d.by_model)
                    return [];
                const lista = [];
                for (const nome in d.by_model) {
                    const m = d.by_model[nome];
                    lista.push({
                        model: nome,
                        cost_usd: m.cost_usd || 0,
                        tokens: m.tokens || 0
                    });
                }
                return root.segmentosDeModelos(lista);
            }

            readonly property var opcoesPlano: {
                const ops = [];
                for (let i = 0; i < root.barras.length; i++) {
                    const b = root.barras[i];
                    ops.push({
                        rotulo: root.rotuloChipLimite(b),
                        valor: b.kind
                    });
                }
                if (ops.length === 0) {
                    ops.push({ rotulo: "Gemini · 5h", valor: "session" });
                    ops.push({ rotulo: "Gemini · 7d", valor: "weekly_all" });
                }
                return ops;
            }

            readonly property var limitePlano: root.limitePorKind(popout.janelaPlano) || (root.barras.length > 0 ? root.barras[0] : null)
            readonly property var seriePlano: (popout.limitePlano && popout.limitePlano.series) || []

            readonly property var pontoAtual: {
                const s = popout.seriePlano;
                if (s.length === 0)
                    return null;
                const i = popout.pontoSelecionado >= 0 && popout.pontoSelecionado < s.length ? popout.pontoSelecionado : s.length - 1;
                return s[i];
            }

            headerText: root.tela === "config" ? root.t.configuracoes : root.t.header
            showCloseButton: true

            headerActions: Component {
                Row {
                    spacing: Theme.spacingXS

                    DankActionButton {
                        iconName: root.tela === "config" ? "arrow_back" : "settings"
                        buttonSize: 26
                        iconSize: 15
                        tooltipText: root.tela === "config" ? root.t.voltar : root.t.configuracoes
                        onClicked: root.tela = root.tela === "config" ? "visao" : "config"
                    }

                    DankActionButton {
                        iconName: "refresh"
                        buttonSize: 26
                        iconSize: 15
                        tooltipText: root.t.atualizar
                        onClicked: root.atualizar(true)
                    }
                }
            }

            // Faixa superior fixa (fora de config): conta compacta + abas segmentadas
            Tela {
                id: topoComum
                width: parent.width
                visible: root.tela !== "config"

                Item {
                    width: topoComum.larguraUtil
                    height: 36

                    Row {
                        anchors.fill: parent
                        spacing: Theme.spacingS

                        Rectangle {
                            width: 32
                            height: 32
                            radius: 10
                            color: Theme.withAlpha(root.corAcento, 0.14)
                            border.width: 1
                            border.color: Theme.withAlpha(root.corAcento, 0.28)
                            anchors.verticalCenter: parent.verticalCenter

                            IconeWidget {
                                anchors.centerIn: parent
                                width: 18
                                height: 18
                                corIcone: root.corAcento
                            }
                        }

                        Column {
                            width: parent.width - 32 - chipPlano.width - Theme.spacingS * 2
                            spacing: 1
                            anchors.verticalCenter: parent.verticalCenter

                            StyledText {
                                width: parent.width
                                elide: Text.ElideMiddle
                                text: root.conta.email || "Antigravity"
                                color: Theme.surfaceText
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }

                            StyledText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: root.textoFrescor()
                                color: root.dadoStale ? Theme.warning : Theme.surfaceVariantText
                                font.pixelSize: 11
                                opacity: root.dadoStale ? 1 : 0.8
                            }
                        }

                        Rectangle {
                            id: chipPlano
                            visible: !!root.stats.plan_label
                            width: visible ? planoTexto.implicitWidth + 16 : 0
                            height: 22
                            radius: height / 2
                            color: Theme.withAlpha(root.corAcento, 0.16)
                            border.width: 1
                            border.color: Theme.withAlpha(root.corAcento, 0.3)
                            anchors.verticalCenter: parent.verticalCenter

                            StyledText {
                                id: planoTexto
                                anchors.centerIn: parent
                                text: root.stats.plan_label || ""
                                color: root.corAcento
                                font.pixelSize: 11
                                font.weight: Font.Bold
                            }
                        }
                    }
                }

                Segmentado {
                    width: topoComum.larguraUtil
                    valorAtual: root.tela
                    opcoes: [
                        { rotulo: root.t.abaVisao, valor: "visao" },
                        { rotulo: root.t.abaRitmo, valor: "ritmo" },
                        { rotulo: root.t.abaConsumo, valor: "consumo" }
                    ]
                    onEscolhido: valor => {
                        if (valor === "ritmo")
                            popout.pontoSelecionado = -1;
                        if (valor === "consumo")
                            popout.diaSelecionado = -1;
                        root.tela = valor;
                    }
                }
            }

            // -------------------------------------------- aba 1: visao geral

            Tela {
                id: telaVisao
                width: parent.width
                visible: root.tela === "visao"

                StyledText {
                    width: telaVisao.larguraUtil
                    visible: root.failed
                    text: root.t.falha
                    color: Theme.error
                    font.pixelSize: Theme.fontSizeMedium
                    wrapMode: Text.WordWrap
                }

                StyledText {
                    width: telaVisao.larguraUtil
                    visible: !root.failed && root.barras.length === 0
                    text: root.stats.live_error || root.t.semDados
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                }

                // Cartao principal: seletor de grupo + dois graficos circulares lado a lado
                Cartao {
                    width: telaVisao.larguraUtil
                    visible: !root.failed && root.barras.length > 0
                    espacamento: Theme.spacingM

                    Segmentado {
                        width: parent.width
                        altura: 28
                        valorAtual: root.grupoAtivo
                        opcoes: [
                            { rotulo: "Gemini", valor: "gemini", ponto: false },
                            { rotulo: "Claude / GPT", valor: "third_party", ponto: root.temTerceirosAtivo }
                        ]
                        onEscolhido: valor => root.grupoAtivo = valor
                    }

                    Row {
                        width: parent.width
                        spacing: Theme.spacingS

                        AnelCota {
                            width: (parent.width - Theme.spacingS) / 2
                            limite: root.limiteSessaoGrupo
                            titulo: root.t.sessaoCurto
                            corBase: root.corAcento
                            diametro: 110
                            espessura: 9
                        }

                        AnelCota {
                            width: (parent.width - Theme.spacingS) / 2
                            limite: root.limiteSemanalGrupo
                            titulo: root.t.semanalCurto
                            corBase: root.corSecundaria
                            diametro: 110
                            espessura: 9
                        }
                    }

                    StyledText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        visible: !!root.limiteSemanalGrupo && root.limiteSemanalGrupo.windows_until_reset !== null && root.limiteSemanalGrupo.windows_until_reset !== undefined && root.limiteSemanalGrupo.session_quotas_left !== null && root.limiteSemanalGrupo.session_quotas_left !== undefined
                        text: root.limiteSemanalGrupo ? root.t.janelasInfo(root.formatarPct(root.limiteSemanalGrupo.session_quotas_left), root.limiteSemanalGrupo.windows_until_reset) : ""
                        color: Theme.surfaceVariantText
                        font.pixelSize: 11
                        opacity: 0.85
                    }
                }

                // Faixa Bento de 3 KPIs compactos
                Row {
                    width: telaVisao.larguraUtil
                    spacing: Theme.spacingXS
                    visible: root.serieDiaria.length > 0

                    TileKpi {
                        width: (parent.width - Theme.spacingXS * 2) / 3
                        rotulo: root.t.hoje
                        valor: root.formatarUsd(root.stats.today_cost_usd)
                    }

                    TileKpi {
                        width: (parent.width - Theme.spacingXS * 2) / 3
                        rotulo: root.t.custo30d
                        valor: root.formatarUsd(root.stats.cost_30d_usd)
                    }

                    TileKpi {
                        width: (parent.width - Theme.spacingXS * 2) / 3
                        rotulo: root.t.tokens5h
                        valor: root.formatarTokens(root.stats.recent_tokens)
                        detalhe: root.t.tokens30d + ": " + root.formatarTokens(root.stats.tokens_30d)
                    }
                }

                // Cartao de distribuicao por modelo (Donut circular) + linha do tempo 30d
                Cartao {
                    width: telaVisao.larguraUtil
                    visible: root.serieDiaria.length > 0
                    espacamento: Theme.spacingS

                    StyledText {
                        width: parent.width
                        text: root.t.modelosTitulo
                        color: Theme.surfaceVariantText
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }

                    Row {
                        width: parent.width
                        spacing: Theme.spacingM

                        DonutModelos {
                            diametro: 86
                            espessura: 9
                            segmentos: root.segmentos30d
                            centroValor: root.formatarTokens(root.stats.tokens_30d)
                            centroSub: root.t.tokensCentro
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            width: parent.width - 86 - Theme.spacingM
                            spacing: 6
                            anchors.verticalCenter: parent.verticalCenter

                            StyledText {
                                visible: root.segmentos30d.length === 0
                                width: parent.width
                                text: root.t.semModelos
                                color: Theme.surfaceVariantText
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            Repeater {
                                model: root.segmentos30d

                                delegate: Item {
                                    id: legItem
                                    required property var modelData
                                    width: parent.width
                                    height: 18

                                    Rectangle {
                                        id: bolinha
                                        width: 8
                                        height: 8
                                        radius: 4
                                        color: legItem.modelData.cor
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    StyledText {
                                        anchors.left: bolinha.right
                                        anchors.leftMargin: 6
                                        anchors.right: pctLeg.left
                                        anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        text: legItem.modelData.nome
                                        color: Theme.surfaceText
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                    }

                                    StyledText {
                                        id: pctLeg
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: legItem.modelData.pct + "%"
                                        color: Theme.surfaceVariantText
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.withAlpha(Theme.outline, 0.14)
                    }

                    Item {
                        width: parent.width
                        height: 15

                        StyledText {
                            anchors.left: parent.left
                            text: root.t.atividade30d
                            color: Theme.surfaceVariantText
                            font.pixelSize: 11
                        }

                        StyledText {
                            anchors.right: parent.right
                            text: {
                                let m = 0;
                                for (let i = 0; i < root.linhaTempo30d.length; i++)
                                    m = Math.max(m, root.linhaTempo30d[i].cost_usd || 0);
                                return root.formatarUsdCurto(m);
                            }
                            color: Theme.surfaceVariantText
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                    }

                    GraficoBarras {
                        width: parent.width
                        height: 44
                        interativo: false
                        cor: root.corAcento
                        valores: {
                            const v = [];
                            for (let i = 0; i < root.linhaTempo30d.length; i++)
                                v.push(root.linhaTempo30d[i].cost_usd || 0);
                            return v;
                        }
                    }

                    Item {
                        width: parent.width
                        height: 13

                        StyledText {
                            anchors.left: parent.left
                            text: root.t.eixoInicio
                            color: Theme.surfaceVariantText
                            font.pixelSize: 10
                            opacity: 0.7
                        }

                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.t.eixoMeio
                            color: Theme.surfaceVariantText
                            font.pixelSize: 10
                            opacity: 0.7
                        }

                        StyledText {
                            anchors.right: parent.right
                            text: root.t.eixoFim
                            color: Theme.surfaceVariantText
                            font.pixelSize: 10
                            opacity: 0.7
                        }
                    }
                }

                StyledText {
                    width: telaVisao.larguraUtil
                    text: root.t.aviso
                    color: Theme.surfaceVariantText
                    font.pixelSize: 11
                    opacity: 0.65
                    wrapMode: Text.WordWrap
                }
            }

            // ---------------------------------------------- aba 2: ritmo

            Tela {
                id: telaRitmo
                width: parent.width
                visible: root.tela === "ritmo"

                Chips {
                    width: telaRitmo.larguraUtil
                    valorAtual: popout.janelaPlano
                    opcoes: popout.opcoesPlano
                    onEscolhido: valor => {
                        popout.janelaPlano = valor;
                        popout.pontoSelecionado = -1;
                    }
                }

                Cartao {
                    width: telaRitmo.larguraUtil
                    visible: !!popout.limitePlano

                    Row {
                        width: parent.width
                        spacing: Theme.spacingM

                        AnelCota {
                            width: 118
                            limite: popout.limitePlano
                            corBase: (popout.limitePlano && popout.limitePlano.window === "weekly") ? root.corSecundaria : root.corAcento
                            diametro: 114
                            espessura: 10
                            compacto: true
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            width: parent.width - 118 - Theme.spacingM
                            spacing: 6
                            anchors.verticalCenter: parent.verticalCenter

                            StyledText {
                                width: parent.width
                                text: popout.limitePlano ? root.rotuloChipLimite(popout.limitePlano) : ""
                                color: Theme.surfaceText
                                font.pixelSize: Theme.fontSizeMedium
                                font.weight: Font.Bold
                            }

                            StyledText {
                                width: parent.width
                                text: popout.limitePlano && popout.limitePlano.resets_in ? (root.t.renovaCurto + popout.limitePlano.resets_in) : root.t.inativo
                                color: Theme.surfaceVariantText
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            StyledText {
                                width: parent.width
                                text: root.statusAnel(popout.limitePlano)
                                color: popout.limitePlano && popout.limitePlano.limited_by === "cap" ? Theme.error : root.corSecundaria
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }

                            Grid {
                                width: parent.width
                                columns: 2
                                rowSpacing: 4
                                columnSpacing: 8

                                Column {
                                    StyledText {
                                        text: root.t.ritmoLabel
                                        color: Theme.surfaceVariantText
                                        font.pixelSize: 10
                                    }
                                    StyledText {
                                        text: popout.limitePlano && popout.limitePlano.pace_pct_h !== null && popout.limitePlano.pace_pct_h !== undefined
                                            ? (root.formatarPct(popout.limitePlano.pace_pct_h) + "%/h") : "—"
                                        color: Theme.surfaceText
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                }

                                Column {
                                    StyledText {
                                        text: root.t.reservaLabel
                                        color: Theme.surfaceVariantText
                                        font.pixelSize: 10
                                    }
                                    StyledText {
                                        text: popout.limitePlano && popout.limitePlano.reserve_pct !== null && popout.limitePlano.reserve_pct !== undefined
                                            ? (root.formatarPct(popout.limitePlano.reserve_pct) + "%") : "—"
                                        color: Theme.surfaceText
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                        }
                    }
                }

                Cartao {
                    width: telaRitmo.larguraUtil
                    espacamento: Theme.spacingS

                    StyledText {
                        width: parent.width
                        visible: popout.seriePlano.length < 2
                        text: root.t.semSerie
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                    }

                    GraficoBarras {
                        width: parent.width
                        height: 96
                        visible: popout.seriePlano.length >= 2
                        cor: (popout.limitePlano && popout.limitePlano.window === "weekly") ? root.corSecundaria : root.corAcento
                        selecionado: popout.pontoSelecionado >= 0 ? popout.pontoSelecionado : popout.seriePlano.length - 1
                        valores: {
                            const v = [];
                            for (let i = 0; i < popout.seriePlano.length; i++)
                                v.push(popout.seriePlano[i].used_pct || 0);
                            return v;
                        }
                        onSelecao: indice => popout.pontoSelecionado = indice
                    }

                    Item {
                        width: parent.width
                        height: visible ? 18 : 0
                        visible: popout.seriePlano.length >= 2 && !!popout.pontoAtual

                        StyledText {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: popout.pontoAtual ? root.formatarInstante(popout.pontoAtual.t) : ""
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        StyledText {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: popout.pontoAtual ? (root.formatarPct(popout.pontoAtual.used_pct) + "%" + root.t.usado) : ""
                            color: Theme.surfaceText
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Bold
                        }
                    }
                }
            }

            // -------------------------------------------- aba 3: consumo

            Tela {
                id: telaConsumo
                width: parent.width
                visible: root.tela === "consumo"

                Segmentado {
                    width: telaConsumo.larguraUtil
                    altura: 30
                    valorAtual: popout.modoCusto
                    opcoes: [
                        { rotulo: root.t.custo, valor: "custo" },
                        { rotulo: root.t.token, valor: "token" }
                    ]
                    onEscolhido: valor => popout.modoCusto = valor
                }

                StyledText {
                    width: telaConsumo.larguraUtil
                    visible: root.serieDiaria.length === 0
                    text: root.t.semCusto
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                }

                Cartao {
                    width: telaConsumo.larguraUtil
                    visible: root.serieDiaria.length > 0
                    espacamento: 4

                    Item {
                        width: parent.width
                        height: 16

                        StyledText {
                            anchors.left: parent.left
                            text: root.t.atividade30d
                            color: Theme.surfaceVariantText
                            font.pixelSize: 11
                        }

                        StyledText {
                            anchors.right: parent.right
                            text: {
                                let m = 0;
                                for (let i = 0; i < root.linhaTempo30d.length; i++)
                                    m = Math.max(m, (popout.modoCusto === "token" ? root.linhaTempo30d[i].tokens : root.linhaTempo30d[i].cost_usd) || 0);
                                return popout.modoCusto === "token" ? root.formatarTokens(m) : root.formatarUsdCurto(m);
                            }
                            color: Theme.surfaceVariantText
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }
                    }

                    GraficoBarras {
                        width: parent.width
                        height: 92
                        cor: popout.modoCusto === "token" ? root.corSecundaria : root.corAcento
                        selecionado: popout.diaSelecionado >= 0 ? popout.diaSelecionado : root.linhaTempo30d.length - 1
                        valores: {
                            const v = [];
                            for (let i = 0; i < root.linhaTempo30d.length; i++)
                                v.push((popout.modoCusto === "token" ? root.linhaTempo30d[i].tokens : root.linhaTempo30d[i].cost_usd) || 0);
                            return v;
                        }
                        onSelecao: indice => popout.diaSelecionado = indice
                    }
                }

                Cartao {
                    width: telaConsumo.larguraUtil
                    visible: root.serieDiaria.length > 0 && !!popout.diaAtual
                    espacamento: Theme.spacingS

                    Item {
                        width: parent.width
                        height: 20

                        StyledText {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: popout.diaAtual ? root.formatarDiaCurto(popout.diaAtual.date) : ""
                            color: Theme.surfaceText
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.DemiBold
                        }

                        StyledText {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: popout.diaAtual ? (root.formatarUsd(popout.diaAtual.cost_usd) + "  ·  " + root.formatarTokens(popout.diaAtual.tokens)) : ""
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    StyledText {
                        visible: popout.segmentosDiaAtual.length === 0
                        width: parent.width
                        text: root.t.diaSemUso
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    Row {
                        visible: popout.segmentosDiaAtual.length > 0
                        width: parent.width
                        spacing: Theme.spacingM

                        DonutModelos {
                            diametro: 78
                            espessura: 8
                            segmentos: popout.segmentosDiaAtual
                            centroValor: popout.diaAtual ? root.formatarUsdCurto(popout.diaAtual.cost_usd) : "$0"
                            centroSub: popout.diaAtual ? root.formatarTokens(popout.diaAtual.tokens) : "0"
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            width: parent.width - 78 - Theme.spacingM
                            spacing: 6
                            anchors.verticalCenter: parent.verticalCenter

                            Repeater {
                                model: popout.segmentosDiaAtual

                                delegate: Column {
                                    id: linhaModelo
                                    required property var modelData
                                    width: parent.width
                                    spacing: 1

                                    Row {
                                        width: parent.width
                                        spacing: 6

                                        Rectangle {
                                            width: 8
                                            height: 8
                                            radius: 4
                                            color: linhaModelo.modelData.cor
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        StyledText {
                                            width: parent.width - 14
                                            elide: Text.ElideRight
                                            text: linhaModelo.modelData.nome
                                            color: Theme.surfaceText
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                        }
                                    }

                                    StyledText {
                                        x: 14
                                        text: root.formatarUsd(linhaModelo.modelData.cost_usd) + " · " + root.formatarTokens(linhaModelo.modelData.tokens) + " (" + linhaModelo.modelData.pct + "%)"
                                        color: Theme.surfaceVariantText
                                        font.pixelSize: 10
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    width: telaConsumo.larguraUtil
                    height: 18
                    visible: root.serieDiaria.length > 0

                    StyledText {
                        anchors.left: parent.left
                        text: root.t.totalEst
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    StyledText {
                        anchors.right: parent.right
                        text: root.formatarUsd(root.stats.cost_30d_usd)
                        color: Theme.surfaceText
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Bold
                    }
                }
            }

            // ---------------------------------------------- tela: config

            Tela {
                id: telaConfig
                width: parent.width
                visible: root.tela === "config"
                spacing: Theme.spacingM

                Rectangle {
                    width: telaConfig.larguraUtil
                    height: 44
                    radius: Theme.cornerRadius
                    color: loginArea.containsMouse ? Theme.withAlpha(root.corAcento, 0.18) : Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.withAlpha(root.corAcento, 0.35)

                    Behavior on color {
                        ColorAnimation {
                            duration: 120
                        }
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: Theme.spacingS

                        DankIcon {
                            name: "login"
                            size: 18
                            color: root.corAcento
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        StyledText {
                            text: root.t.login
                            color: Theme.surfaceText
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: loginArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.fazerLogin()
                    }
                }

                StyledText {
                    width: telaConfig.larguraUtil
                    text: root.t.loginDesc
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                }

                Chips {
                    width: telaConfig.larguraUtil
                    rotulo: root.t.tema
                    valorAtual: root.tema
                    opcoes: [
                        { rotulo: root.t.temaAntigravity, valor: "antigravity" },
                        { rotulo: root.t.temaPadrao, valor: "default" },
                        { rotulo: root.t.temaNebula, valor: "nebula" }
                    ]
                    onEscolhido: valor => root.salvar("tema", valor)
                }

                Chips {
                    width: telaConfig.larguraUtil
                    rotulo: root.t.modoLabel
                    valorAtual: root.mostrarRestante ? "restante" : "usado"
                    opcoes: [
                        { rotulo: root.t.modoUsado, valor: "usado" },
                        { rotulo: root.t.modoRestante, valor: "restante" }
                    ]
                    onEscolhido: valor => root.salvar("mostrarRestante", valor === "restante")
                }

                Chips {
                    width: telaConfig.larguraUtil
                    rotulo: root.t.pilulaLabel
                    valorAtual: root.modoPilula
                    opcoes: [
                        { rotulo: root.t.pilulaAmbas, valor: "ambas" },
                        { rotulo: root.t.pilula5h, valor: "5h" },
                        { rotulo: root.t.pilula7d, valor: "7d" },
                        { rotulo: root.t.pilulaMaior, valor: "maior" }
                    ]
                    onEscolhido: valor => root.salvar("modoPilula", valor)
                }

                Chips {
                    width: telaConfig.larguraUtil
                    rotulo: root.t.idiomaLabel
                    valorAtual: root.idioma
                    opcoes: [
                        { rotulo: "Português", valor: "pt" },
                        { rotulo: "English", valor: "en" }
                    ]
                    onEscolhido: valor => root.salvar("idioma", valor)
                }
            }
        }
    }
}
