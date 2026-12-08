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

    // Tela visivel no popout: "principal", "plano", "custo" ou "config".
    property string tela: "principal"

    // Instante do ultimo fetch bem-sucedido e relogio que avanca sozinho para
    // envelhecer o "Atualizado ha N min" sem depender de novo fetch.
    property double atualizadoTs: 0
    property double tick: Date.now()

    readonly property var conta: root.stats.account || ({})
    readonly property var limites: root.stats.limits || []
    readonly property var serieDiaria: root.stats.daily || []

    readonly property bool dadoStale: !!root.stats.live_stale
    readonly property int idadeDado: root.stats.live_age_seconds || 0

    // Todas as barras conhecidas pela CLI `agy usage --json`.
    readonly property var barras: root.limites

    readonly property bool temTerceirosAtivo: {
        for (let i = 0; i < root.barras.length; i++) {
            const b = root.barras[i];
            if (b.group === "third_party" && (b.is_active || (b.utilization || 0) > 0))
                return true;
        }
        return false;
    }

    // Barras exibidas no cartao principal: Gemini sempre; Claude/GPT quando
    // houver uso ativo ou quando o usuario escolher "Todos" em configuracoes.
    readonly property var barrasVisiveis: {
        const saida = [];
        for (let i = 0; i < root.barras.length; i++) {
            const b = root.barras[i];
            if (b.group !== "third_party" || root.mostrarTodosGrupos || root.temTerceirosAtivo)
                saida.push(b);
        }
        return saida;
    }

    readonly property bool mostrarPrefixoGrupo: root.mostrarTodosGrupos || root.temTerceirosAtivo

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
    readonly property color corPrincipal: root.corPara(root.pctPrincipal)

    // ------------------------------------------------------ configuracoes

    readonly property string tema: (root.pluginData && root.pluginData.tema) || "antigravity"
    readonly property bool temaNaruto: root.tema === "naruto"
    readonly property bool temaAntigravity: root.tema === "antigravity"
    readonly property string idioma: (root.pluginData && root.pluginData.idioma) || "pt"
    readonly property string modoPilula: (root.pluginData && root.pluginData.modoPilula) || "ambas"
    readonly property bool mostrarTodosGrupos: !!(root.pluginData && root.pluginData.mostrarTodosGrupos)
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
        header: root.temaNaruto ? "Chakra" : "Antigravity",
        falha: root.temaNaruto ? "The seal broke — couldn't sense any chakra." : "Could not read usage data.",
        semDados: root.temaNaruto ? "No chakra being spent right now." : "No usage data right now.",
        renova: "Resets in ",
        semUsoAtivo: "No active usage",
        restante: " remaining",
        usadoSufixo: " used",
        sessao: root.temaNaruto ? "Chakra pool" : "Session",
        semanal: "Weekly",
        emReserva: " in reserve",
        duraAte: "lasts until reset",
        estimativa: "Est. ",
        cotasSessao: " session quotas left",
        janelasAte: " windows until reset",
        hoje: "Today",
        custo30d: "Cost 30 d",
        tokensRecentes: "Recent tokens",
        tokens30d: "Tokens 30 d",
        modeloPrincipal: "Main model",
        semModelo: "no usage yet",
        aviso: "Estimated from local Antigravity logs at API rates; the plan you pay is fixed.",
        agoraMesmo: "Updated just now",
        haMin: n => "Updated " + n + " min ago",
        haHoras: n => "Updated " + n + "h ago",
        semResposta: a => "CLI unreachable · data from " + a,
        idadeAgora: "just now",
        idadeMin: n => n + " min ago",
        idadeHoras: n => n + "h ago",
        usoDoPlano: "Plan usage",
        custo: "Cost",
        token: "Token",
        semSerie: "No history yet — the chart fills in as the widget runs.",
        semCusto: "No usage recorded in this period.",
        usado: " used",
        totalEst: "Est. total (last 30 days)",
        menosDeUm: "less than 1m",
        configuracoes: "Settings",
        atualizar: "Refresh",
        voltar: "Back",
        login: "Open Antigravity login",
        loginDesc: "Opens a terminal running 'agy' to authenticate with your Google account.",
        loginToast: "Opening a terminal for Antigravity…",
        loginPrompt: "Press Enter to close...",
        tema: "Theme",
        temaPadrao: "Default",
        temaKonoha: "Konoha",
        temaAntigravity: "Antigravity",
        idiomaLabel: "Language",
        pilulaLabel: "Bar pill shows",
        pilulaAmbas: "Both",
        pilula5h: "Session",
        pilula7d: "Weekly",
        pilulaMaior: "Highest",
        gruposLabel: "Groups on panel",
        gruposAtivos: "Active",
        gruposTodos: "All",
        modoLabel: "Percentages show",
        modoUsado: "Used",
        modoRestante: "Remaining",
        duracaoCap: d => root.temaNaruto ? ("chakra runs out in " + d) : ("runs out in " + d),
        duracaoRitmo: d => "lasts " + d + " at this pace"
    }) : ({
        header: root.temaNaruto ? "Chakra" : "Antigravity",
        falha: root.temaNaruto ? "O selo caiu — não foi possível sentir o chakra." : "Não foi possível ler os dados de uso.",
        semDados: root.temaNaruto ? "Nenhum chakra sendo gasto no momento." : "Sem dados de uso no momento.",
        renova: "Renova em ",
        semUsoAtivo: "Sem uso ativo",
        restante: " restante",
        usadoSufixo: " usado",
        sessao: root.temaNaruto ? "Chakra" : "Sessão",
        semanal: "Semanal",
        emReserva: " em reserva",
        duraAte: "dura até a renovação",
        estimativa: "Estimativa ",
        cotasSessao: " cotas de sessão restantes",
        janelasAte: " janelas até a renovação",
        hoje: "Hoje",
        custo30d: "Custo 30 d",
        tokensRecentes: "Tokens recentes",
        tokens30d: "Tokens 30 d",
        modeloPrincipal: "Modelo principal",
        semModelo: "sem uso ainda",
        aviso: "Estimado dos logs locais do Antigravity a preço de API; o plano que você paga é fixo.",
        agoraMesmo: "Atualizado agora mesmo",
        haMin: n => "Atualizado há " + n + " min",
        haHoras: n => "Atualizado há " + n + "h",
        semResposta: a => "CLI sem resposta · dado de " + a,
        idadeAgora: "agora mesmo",
        idadeMin: n => n + " min atrás",
        idadeHoras: n => n + "h atrás",
        usoDoPlano: "Uso do plano",
        custo: "Custo",
        token: "Token",
        semSerie: "Sem histórico ainda — o gráfico se preenche conforme o widget roda.",
        semCusto: "Nenhum uso registrado no período.",
        usado: " usado",
        totalEst: "Total est. (últimos 30 dias)",
        menosDeUm: "menos de 1m",
        configuracoes: "Configurações",
        atualizar: "Atualizar",
        voltar: "Voltar",
        login: "Abrir login do Antigravity",
        loginDesc: "Abre um terminal rodando 'agy' para autenticar com sua conta Google.",
        loginToast: "Abrindo terminal para o Antigravity…",
        loginPrompt: "Pressione Enter para fechar...",
        tema: "Tema",
        temaPadrao: "Padrão",
        temaKonoha: "Konoha",
        temaAntigravity: "Antigravity",
        idiomaLabel: "Idioma",
        pilulaLabel: "Pílula da barra mostra",
        pilulaAmbas: "Ambas",
        pilula5h: "Sessão",
        pilula7d: "Semanal",
        pilulaMaior: "Maior",
        gruposLabel: "Grupos no painel",
        gruposAtivos: "Ativos",
        gruposTodos: "Todos",
        modoLabel: "Percentuais mostram",
        modoUsado: "Usado",
        modoRestante: "Restante",
        duracaoCap: d => root.temaNaruto ? ("o chakra acaba em " + d) : ("acaba em " + d),
        duracaoRitmo: d => "dura " + d + " nesse ritmo"
    })

    readonly property var meses: root.idioma === "en"
        ? ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        : ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"]

    // ---------------------------------------------------------- formatacao

    readonly property color corAcento: {
        if (root.temaNaruto)
            return "#ff7800";
        if (root.temaAntigravity)
            return "#3387ff";
        return Theme.primary;
    }

    readonly property color corTextoAcento: (root.temaNaruto || root.temaAntigravity) ? "#ffffff" : Theme.primaryText

    function corPara(pct) {
        if (pct >= 90)
            return Theme.error;
        if (pct >= 65)
            return "#f2cc8f";
        return root.corAcento;
    }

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
            return Math.round(n / 1e6) + "M";
        if (n >= 1e3)
            return Math.round(n / 1e3) + "K";
        return String(n);
    }

    function formatarPct(v) {
        if (v === undefined || v === null)
            return "";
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

    function rotuloLimite(l, forcarGrupo) {
        if (!l)
            return "";
        const base = l.window === "5h" ? root.t.sessao : (l.window === "weekly" ? root.t.semanal : (l.kind || ""));
        if (forcarGrupo || root.mostrarPrefixoGrupo || l.group === "third_party")
            return (l.group_label || l.group_name || "") + " · " + base;
        return base;
    }

    function rotuloChipLimite(l) {
        if (!l)
            return "";
        const janela = l.window === "5h" ? "5h" : (l.window === "weekly" ? "7d" : (l.window || ""));
        return (l.group_label || l.group_name || "") + " " + janela;
    }

    function pctExibido(l) {
        return root.mostrarRestante ? l.remaining_pct : l.utilization;
    }

    function sufixoModo() {
        return root.mostrarRestante ? root.t.restante : root.t.usadoSufixo;
    }

    readonly property var horizonteDuracaoMin: ({
        "5h": 15 * 60,
        "weekly": 21 * 24 * 60
    })

    function duracaoExibivel(l) {
        if (l.duration_minutes === undefined || l.duration_minutes === null)
            return false;
        const teto = root.horizonteDuracaoMin[l.window];
        return teto === undefined || l.duration_minutes <= teto;
    }

    function subtituloLimite(l) {
        const partes = [];
        if (l.reserve_pct !== undefined && l.reserve_pct !== null)
            partes.push(root.formatarPct(l.reserve_pct) + "%" + root.t.emReserva);
        if (l.limited_by === "cap")
            partes.push(root.t.duracaoCap(root.formatarDuracao(l.duration_minutes)));
        else if (l.limited_by === "reset" && root.duracaoExibivel(l))
            partes.push(root.t.duracaoRitmo(root.formatarDuracao(l.duration_minutes)));
        else if (l.resets_in)
            partes.push(root.t.duraAte);
        else if (!l.is_active)
            partes.push(root.t.semUsoAtivo);
        return partes.join("  ·  ");
    }

    function detalheSemanal(l) {
        const partes = [];
        if (l.session_quotas_left !== undefined && l.session_quotas_left !== null)
            partes.push(root.t.estimativa + root.formatarPct(l.session_quotas_left) + root.t.cotasSessao);
        if (l.windows_until_reset !== undefined && l.windows_until_reset !== null)
            partes.push(l.windows_until_reset + root.t.janelasAte);
        return partes.join("  ·  ");
    }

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
                return Math.round(root.pctExibido(s)) + "%/" + Math.round(root.pctExibido(w)) + "%";
            return maior;
        }
    }

    // -------------------------------------------------------- componentes

    // Logos vetoriais em caixa 0..100: Antigravity, Konoha e medidor padrao.
    readonly property string logoAntigravity: "M5.68 92.03C4.44 91.54 4.00 90.98 4.00 89.85C4.00 88.36 4.81 87.01 7.38 84.29C12.77 78.59 16.40 71.76 20.22 60.22C21.42 56.58 22.26 53.72 26.22 39.69C28.56 31.43 30.67 25.41 32.74 21.09C36.39 13.47 40.72 9.21 46.23 7.83C47.54 7.50 48.19 7.43 50.09 7.43C55.05 7.43 58.34 8.86 61.94 12.60C63.85 14.58 65.42 16.91 67.07 20.20C69.46 24.93 71.50 30.71 74.28 40.57C75.17 43.73 76.51 48.48 77.26 51.11C80.93 64.13 84.23 72.29 88.27 78.44C89.75 80.71 90.87 82.10 93.10 84.49C95.27 86.79 96.00 88.07 96.00 89.54C96.00 90.30 95.92 90.55 95.58 90.96C94.37 92.40 91.73 92.57 89.19 91.38C86.09 89.91 80.97 85.40 77.54 81.11C75.53 78.58 72.90 74.55 69.96 69.48C64.23 59.60 61.61 56.53 57.12 54.46C54.87 53.42 53.64 53.20 50.16 53.20C46.91 53.20 46.27 53.29 44.13 54.08C41.28 55.12 38.86 56.97 36.51 59.90C34.84 61.98 33.77 63.64 30.67 68.92C27.63 74.10 24.94 78.29 23.22 80.50C18.84 86.13 12.91 91.08 9.43 92.00C8.39 92.28 6.35 92.29 5.68 92.03Z"

    readonly property string logoKonoha: "M40.8 35.0L41.1 35.1L41.4 35.1L41.7 35.1L42.0 35.2L42.3 35.2L42.6 35.3L42.9 35.4L43.2 35.6L43.5 35.7L43.8 35.9L44.1 36.0L44.3 36.2L44.6 36.5L44.8 36.7L45.0 37.0L45.2 37.2L45.4 37.5L45.6 37.8L45.8 38.1L45.9 38.5L46.0 38.8L46.1 39.2L46.2 39.5L46.2 39.9L46.3 40.3L46.3 40.6L46.2 41.0L46.2 41.4L46.1 41.8L46.0 42.2L45.9 42.6L45.7 42.9L45.5 43.3L45.3 43.7L45.1 44.0L44.8 44.3L44.5 44.7L44.2 45.0L43.9 45.3L43.5 45.5L43.2 45.8L42.8 46.0L42.3 46.2L41.9 46.4L41.5 46.5L41.0 46.6L40.5 46.7L40.0 46.8L39.5 46.8L39.0 46.8L38.5 46.8L38.0 46.7L37.5 46.6L37.0 46.4L36.5 46.3L36.0 46.1L35.5 45.8L35.0 45.5L34.5 45.2L34.1 44.8L33.6 44.5L33.2 44.0L32.8 43.6L32.5 43.1L32.1 42.6L31.8 42.0L31.5 41.5L31.3 40.9L31.1 40.2L30.9 39.6L30.8 38.9L30.7 38.3L30.7 37.6L30.7 36.9L30.7 36.2L30.8 35.4L31.0 34.7L31.2 34.0L31.4 33.3L31.7 32.6L32.0 31.9L32.4 31.2L32.9 30.5L33.4 29.9L33.9 29.2L34.5 28.6L35.2 28.1L35.9 27.5L36.6 27.0L37.4 26.6L38.2 26.2L39.0 25.8L39.9 25.5L40.9 25.2L41.8 25.0L42.8 24.9L43.8 24.8L44.8 24.8L45.9 24.8L46.9 24.9L48.0 25.1L49.1 25.0L50.3 25.0L51.5 25.0L52.7 25.2L54.0 25.4L55.3 25.8L56.6 26.2L57.9 26.7L59.2 27.4L60.6 28.2L61.9 29.0L63.1 30.0L64.4 31.2L65.6 32.4L66.7 33.8L67.8 35.3L68.8 36.9L69.7 38.6L70.6 40.4L71.3 42.3L71.9 44.3L72.3 46.4L72.7 48.6L72.9 50.9L72.9 53.2L72.8 55.6L72.4 58.1L72.0 60.5L71.3 63.0L70.4 65.5L69.4 68.0L68.1 70.5L66.7 72.9L65.0 75.3L63.2 77.6L61.1 79.8L58.9 81.9L56.5 83.9L53.9 85.8L51.1 87.5L48.1 89.0L45.0 90.4L41.7 91.5L38.3 92.5L34.7 93.2L31.1 93.7L27.3 93.9L23.5 93.9L19.7 93.5L19.7 93.5L23.5 93.9L27.3 94.0L31.1 93.9L34.8 93.6L38.4 93.0L41.9 92.2L45.3 91.3L48.6 90.2L51.7 88.8L54.8 87.3L57.7 85.7L60.4 83.9L63.0 81.9L65.5 79.8L67.8 77.6L69.9 75.3L71.8 72.9L73.6 70.4L75.2 67.8L76.6 65.2L77.8 62.5L78.9 59.7L79.7 57.0L80.4 54.2L80.9 51.4L81.2 48.6L81.3 45.8L81.2 43.0L81.0 40.3L80.6 37.6L80.0 35.0L79.3 32.4L78.4 29.9L77.4 27.5L76.2 25.2L74.9 23.0L73.4 20.9L71.9 18.9L70.2 17.0L68.4 15.3L66.5 13.7L64.5 12.2L62.5 10.8L60.4 9.7L58.2 8.6L56.0 7.7L53.7 7.0L51.4 6.4L49.1 6.0L46.8 6.1L44.6 6.3L42.4 6.7L40.2 7.3L38.2 7.9L36.2 8.7L34.3 9.6L32.5 10.6L30.8 11.6L29.2 12.8L27.7 14.1L26.3 15.4L25.1 16.8L23.9 18.3L22.9 19.7L21.9 21.3L21.1 22.8L20.5 24.4L19.9 26.0L19.4 27.6L19.1 29.2L18.8 30.8L18.7 32.4L18.7 33.9L18.8 35.5L19.0 37.0L19.2 38.4L19.6 39.8L20.0 41.1L20.5 42.4L21.1 43.7L21.8 44.9L22.5 46.0L23.3 47.0L24.1 48.0L25.0 48.9L25.9 49.7L26.8 50.4L27.8 51.1L28.8 51.7L29.8 52.2L30.9 52.6L31.9 53.0L32.9 53.3L34.0 53.5L35.0 53.6L36.0 53.7L37.0 53.7L38.0 53.7L39.0 53.5L39.9 53.4L40.8 53.1L41.6 52.8L42.5 52.5L43.3 52.1L44.0 51.7L44.7 51.2L45.4 50.7L46.0 50.2L46.5 49.6L47.0 49.0L47.5 48.4L47.9 47.8L48.3 47.2L48.6 46.5L48.9 45.9L49.1 45.2L49.3 44.6L49.4 43.9L49.5 43.3L49.5 42.7L49.5 42.0L49.5 41.4L49.4 40.8L49.3 40.3L49.1 39.7L49.0 39.2L48.7 38.7L48.5 38.2L48.2 37.7L47.9 37.3L47.6 36.9L47.3 36.5L47.0 36.2L46.6 35.9L46.2 35.6L45.8 35.4L45.5 35.2L45.1 35.0L44.7 34.8L44.3 34.7L43.9 34.6L43.5 34.6L43.1 34.5L42.7 34.5L42.4 34.5L42.0 34.6L41.7 34.6L41.4 34.7L41.1 34.8L40.8 35.0Z"

    readonly property string logoMedidor: "M18.2 81.8L15.9 79.4L13.9 76.8L12.0 74.1L10.3 71.2L8.9 68.2L7.6 65.2L6.6 62.0L5.9 58.8L5.3 55.5L5.1 52.2L5.0 48.9L5.2 45.6L5.7 42.3L6.3 39.1L7.3 35.9L8.4 32.8L9.8 29.8L11.4 26.9L13.2 24.1L15.2 21.5L17.4 19.0L19.8 16.7L22.3 14.5L25.0 12.6L27.8 10.8L30.8 9.3L33.8 8.0L36.9 6.9L40.1 6.1L43.4 5.5L46.7 5.1L50.0 5.0L53.3 5.1L56.6 5.5L59.9 6.1L63.1 6.9L66.2 8.0L69.2 9.3L72.2 10.8L75.0 12.6L77.7 14.5L80.2 16.7L82.6 19.0L84.8 21.5L86.8 24.1L88.6 26.9L90.2 29.8L91.6 32.8L92.7 35.9L93.7 39.1L94.3 42.3L94.8 45.6L95.0 48.9L94.9 52.2L94.7 55.5L94.1 58.8L93.4 62.0L92.4 65.2L91.1 68.2L89.7 71.2L88.0 74.1L86.1 76.8L84.1 79.4L81.8 81.8L74.8 74.8L76.6 72.9L78.2 70.9L79.7 68.8L81.0 66.5L82.1 64.2L83.0 61.8L83.8 59.4L84.4 56.8L84.8 54.3L85.1 51.7L85.1 49.1L84.9 46.6L84.6 44.0L84.0 41.5L83.3 39.0L82.4 36.6L81.4 34.2L80.1 32.0L78.7 29.8L77.1 27.7L75.4 25.8L73.6 24.0L71.6 22.3L69.5 20.8L67.3 19.5L65.0 18.3L62.6 17.3L60.2 16.4L57.7 15.8L55.2 15.3L52.6 15.0L50.0 14.9L47.4 15.0L44.8 15.3L42.3 15.8L39.8 16.4L37.4 17.3L35.0 18.3L32.7 19.5L30.5 20.8L28.4 22.3L26.4 24.0L24.6 25.8L22.9 27.7L21.3 29.8L19.9 32.0L18.6 34.2L17.6 36.6L16.7 39.0L16.0 41.5L15.4 44.0L15.1 46.6L14.9 49.1L14.9 51.7L15.2 54.3L15.6 56.8L16.2 59.4L17.0 61.8L17.9 64.2L19.0 66.5L20.3 68.8L21.8 70.9L23.4 72.9L25.2 74.8Z M66.1 24.6L56.2 56.5L41.5 47.2Z"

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
                fillRule: ShapePath.WindingFill
                PathSvg {
                    path: logoRoot.caminho
                }
            }
        }
    }

    component IconeWidget: LogoVetor {
        caminho: {
            if (root.temaNaruto)
                return root.logoKonoha;
            if (root.temaAntigravity)
                return root.logoAntigravity;
            return root.logoMedidor;
        }
    }

    component Tela: Column {
        readonly property real larguraUtil: width - leftPadding - rightPadding
        leftPadding: Theme.spacingS
        rightPadding: Theme.spacingS
        spacing: Theme.spacingM
    }

    component Cartao: Rectangle {
        default property alias conteudo: interno.data
        property real espacamento: Theme.spacingS
        readonly property real larguraUtil: width - Theme.spacingM * 2

        implicitHeight: interno.implicitHeight + Theme.spacingM * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerLow
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.18)

        Column {
            id: interno
            x: Theme.spacingM
            y: Theme.spacingM
            width: parent.width - Theme.spacingM * 2
            spacing: parent.espacamento
        }
    }

    component Chips: Column {
        id: chipsRoot
        property string rotulo: ""
        property var opcoes: []      // [{ rotulo, valor }]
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

                    height: 32
                    width: chipTexto.implicitWidth + Theme.spacingM * 2
                    radius: height / 2
                    color: chipRoot.ativo ? root.corAcento : (chipArea.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                    border.width: chipRoot.ativo ? 0 : 1
                    border.color: Theme.withAlpha(Theme.outline, 0.4)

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

    component BarraLimite: Column {
        id: barraRoot
        property var limite: null
        property bool forcarGrupo: false

        readonly property var lim: barraRoot.limite || ({
            id: "",
            kind: "",
            window: "",
            group: "",
            group_label: "",
            is_active: false,
            utilization: 0,
            remaining_pct: 100,
            resets_in: "",
            reserve_pct: null,
            projected_pct: null,
            limited_by: null,
            session_quotas_left: null,
            windows_until_reset: null,
            series: []
        })

        readonly property real fracaoCheia: Math.max(0, Math.min(root.pctExibido(barraRoot.lim) / 100, 1))

        readonly property real fracaoMarcador: {
            const p = barraRoot.lim.projected_pct;
            if (p === undefined || p === null || p <= 0)
                return -1;
            const v = root.mostrarRestante ? p : (barraRoot.lim.utilization + p);
            return Math.max(0, Math.min(v / 100, 1));
        }

        spacing: 6

        Item {
            width: parent.width
            height: 20

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5

                StyledText {
                    text: root.rotuloLimite(barraRoot.lim, barraRoot.forcarGrupo)
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }

                StyledText {
                    text: root.formatarPct(root.pctExibido(barraRoot.lim)) + "%"
                    color: root.corPara(barraRoot.lim.utilization)
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Font.Bold
                    anchors.verticalCenter: parent.verticalCenter
                }

                StyledText {
                    text: root.sufixoModo()
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            StyledText {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: !!barraRoot.lim.resets_in
                text: root.t.renova + (barraRoot.lim.resets_in || "")
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        Rectangle {
            id: trilho
            width: parent.width
            height: 9
            radius: height / 2
            color: Theme.surfaceContainerHigh

            Rectangle {
                width: trilho.width * barraRoot.fracaoCheia
                height: trilho.height
                radius: trilho.radius
                color: root.corPara(barraRoot.lim.utilization)

                Behavior on width {
                    NumberAnimation {
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: 200
                    }
                }
            }

            Rectangle {
                id: marcador
                visible: barraRoot.fracaoMarcador >= 0
                x: Math.min(trilho.width - width, Math.max(0, trilho.width * barraRoot.fracaoMarcador - width / 2))
                width: 5
                height: trilho.height
                color: Theme.surfaceContainerHigh

                Behavior on x {
                    NumberAnimation {
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 2
                    height: marcador.height
                    radius: 1
                    color: Theme.success
                }
            }
        }

        StyledText {
            width: parent.width
            visible: text.length > 0
            text: root.subtituloLimite(barraRoot.lim)
            color: barraRoot.lim.limited_by === "cap" ? Theme.error : Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WordWrap
        }

        StyledText {
            width: parent.width
            visible: text.length > 0
            text: root.detalheSemanal(barraRoot.lim)
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            opacity: 0.75
            wrapMode: Text.WordWrap
        }
    }

    component GraficoBarras: Item {
        id: graficoRoot
        property var valores: []
        property color cor: Theme.primary
        property int selecionado: -1
        property bool interativo: true
        signal selecao(int indice)

        readonly property real maximo: {
            let m = 0;
            for (let i = 0; i < graficoRoot.valores.length; i++)
                m = Math.max(m, graficoRoot.valores[i] || 0);
            return m;
        }

        height: 68

        Row {
            id: linhaBarras
            anchors.fill: parent
            spacing: 2

            Repeater {
                model: graficoRoot.valores.length

                delegate: Item {
                    id: barraItem
                    required property int index
                    readonly property real valor: graficoRoot.valores[barraItem.index] || 0
                    readonly property bool ativo: graficoRoot.selecionado === barraItem.index

                    width: Math.max(1, (graficoRoot.width - linhaBarras.spacing * Math.max(graficoRoot.valores.length - 1, 0)) / Math.max(graficoRoot.valores.length, 1))
                    height: graficoRoot.height

                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: barraItem.ativo ? Theme.withAlpha(graficoRoot.cor, 0.16) : "transparent"
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: barraItem.width
                        height: graficoRoot.maximo > 0 && barraItem.valor > 0 ? Math.max(2, barraItem.height * (barraItem.valor / graficoRoot.maximo)) : 0
                        radius: width > 3 ? 2 : 1
                        color: graficoRoot.cor
                        opacity: graficoRoot.selecionado < 0 || barraItem.ativo ? 1 : 0.45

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

    component Estatistica: Column {
        id: estRoot
        property string rotulo: ""
        property string valor: ""
        spacing: 2

        StyledText {
            text: estRoot.rotulo
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
        }

        StyledText {
            text: estRoot.valor
            color: Theme.surfaceText
            font.pixelSize: Theme.fontSizeLarge + 1
            font.weight: Font.Bold
        }
    }

    component LinhaNav: Rectangle {
        id: navRoot
        property string rotulo: ""
        property string icone: ""
        signal acionado

        height: 44
        radius: Theme.cornerRadius
        color: navArea.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.18)

        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: Theme.spacingM
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingS

            DankIcon {
                name: navRoot.icone
                size: 18
                color: root.corAcento
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                text: navRoot.rotulo
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.Medium
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        DankIcon {
            anchors.right: parent.right
            anchors.rightMargin: Theme.spacingM
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron_right"
            size: 18
            color: Theme.surfaceVariantText
        }

        MouseArea {
            id: navArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: navRoot.acionado()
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
    popoutHeight: 620

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS

            IconeWidget {
                width: root.iconSize
                height: root.iconSize
                corIcone: root.loading ? Theme.surfaceText : root.corPrincipal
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

            IconeWidget {
                width: root.iconSize
                height: root.iconSize
                corIcone: root.loading ? Theme.surfaceText : root.corPrincipal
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
                const s = root.serieDiaria;
                if (s.length === 0)
                    return null;
                const i = popout.diaSelecionado >= 0 && popout.diaSelecionado < s.length ? popout.diaSelecionado : s.length - 1;
                return s[i];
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
                    ops.push({ rotulo: root.t.sessao, valor: "session" });
                    ops.push({ rotulo: root.t.semanal, valor: "weekly_all" });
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

            headerText: {
                switch (root.tela) {
                case "config":
                    return root.t.configuracoes;
                case "plano":
                    return root.t.usoDoPlano;
                case "custo":
                    return root.t.custo;
                default:
                    return root.t.header;
                }
            }
            showCloseButton: true

            headerActions: Component {
                Row {
                    spacing: Theme.spacingXS

                    DankActionButton {
                        iconName: root.tela === "principal" ? "settings" : "arrow_back"
                        buttonSize: 26
                        iconSize: 15
                        tooltipText: root.tela === "principal" ? root.t.configuracoes : root.t.voltar
                        onClicked: root.tela = root.tela === "principal" ? "config" : "principal"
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

            // ------------------------------------------------ tela principal

            Tela {
                id: telaPrincipal
                width: parent.width
                visible: root.tela === "principal"

                Item {
                    width: telaPrincipal.larguraUtil
                    height: visible ? contaLinha.implicitHeight : 0
                    visible: !!root.conta.email || !!root.stats.plan_label

                    Row {
                        id: contaLinha
                        width: parent.width
                        spacing: Theme.spacingS

                        IconeWidget {
                            width: 34
                            height: 34
                            corIcone: root.corAcento
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            width: parent.width - 34 - chipPlano.width - Theme.spacingS * 2
                            spacing: 1
                            anchors.verticalCenter: parent.verticalCenter

                            StyledText {
                                width: parent.width
                                elide: Text.ElideMiddle
                                text: root.conta.email || root.conta.display_name || "Antigravity"
                                color: Theme.surfaceText
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }

                            StyledText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: root.textoFrescor()
                                color: root.dadoStale ? Theme.warning : Theme.surfaceVariantText
                                font.pixelSize: Theme.fontSizeSmall
                                opacity: root.dadoStale ? 1 : 0.8
                            }
                        }

                        Rectangle {
                            id: chipPlano
                            visible: !!root.stats.plan_label
                            width: visible ? planoTexto.implicitWidth + Theme.spacingM : 0
                            height: 24
                            radius: height / 2
                            color: Theme.withAlpha(root.corAcento, 0.16)
                            anchors.verticalCenter: parent.verticalCenter

                            StyledText {
                                id: planoTexto
                                anchors.centerIn: parent
                                text: root.stats.plan_label || ""
                                color: root.corAcento
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }

                StyledText {
                    width: telaPrincipal.larguraUtil
                    visible: root.failed
                    text: root.t.falha
                    color: Theme.error
                    font.pixelSize: Theme.fontSizeMedium
                    wrapMode: Text.WordWrap
                }

                StyledText {
                    width: telaPrincipal.larguraUtil
                    visible: !root.failed && root.barrasVisiveis.length === 0
                    text: root.stats.live_error || root.t.semDados
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                }

                Cartao {
                    width: telaPrincipal.larguraUtil
                    visible: !root.failed && root.barrasVisiveis.length > 0
                    espacamento: Theme.spacingM

                    Repeater {
                        model: root.barrasVisiveis

                        delegate: BarraLimite {
                            required property var modelData
                            width: parent.width
                            limite: modelData
                        }
                    }
                }

                Cartao {
                    id: cartaoNumeros
                    width: telaPrincipal.larguraUtil
                    visible: root.serieDiaria.length > 0

                    Grid {
                        width: parent.width
                        columns: 2
                        rowSpacing: Theme.spacingM
                        columnSpacing: Theme.spacingS

                        Estatistica {
                            width: (parent.width - Theme.spacingS) / 2
                            rotulo: root.t.hoje
                            valor: root.formatarUsd(root.stats.today_cost_usd)
                        }

                        Estatistica {
                            width: (parent.width - Theme.spacingS) / 2
                            rotulo: root.t.custo30d
                            valor: root.formatarUsd(root.stats.cost_30d_usd)
                        }

                        Estatistica {
                            width: (parent.width - Theme.spacingS) / 2
                            rotulo: root.t.tokensRecentes
                            valor: root.formatarTokens(root.stats.recent_tokens)
                        }

                        Estatistica {
                            width: (parent.width - Theme.spacingS) / 2
                            rotulo: root.t.tokens30d
                            valor: root.formatarTokens(root.stats.tokens_30d)
                        }
                    }
                }

                Cartao {
                    width: telaPrincipal.larguraUtil
                    visible: root.serieDiaria.length > 0
                    espacamento: 4

                    Item {
                        width: parent.width
                        height: 16

                        StyledText {
                            anchors.left: parent.left
                            text: root.t.custo30d
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        StyledText {
                            anchors.right: parent.right
                            text: {
                                let m = 0;
                                for (let i = 0; i < root.serieDiaria.length; i++)
                                    m = Math.max(m, root.serieDiaria[i].cost_usd || 0);
                                return root.formatarUsdCurto(m);
                            }
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                        }
                    }

                    GraficoBarras {
                        width: parent.width
                        interativo: false
                        cor: root.corAcento
                        valores: {
                            const v = [];
                            for (let i = 0; i < root.serieDiaria.length; i++)
                                v.push(root.serieDiaria[i].cost_usd || 0);
                            return v;
                        }
                    }

                    Item {
                        width: parent.width
                        height: 18

                        StyledText {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.t.modeloPrincipal
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        StyledText {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.stats.main_model || root.t.semModelo
                            color: Theme.surfaceText
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                    }
                }

                LinhaNav {
                    width: telaPrincipal.larguraUtil
                    icone: "donut_small"
                    rotulo: root.t.usoDoPlano
                    onAcionado: {
                        popout.pontoSelecionado = -1;
                        root.tela = "plano";
                    }
                }

                LinhaNav {
                    width: telaPrincipal.larguraUtil
                    icone: "payments"
                    rotulo: root.t.custo
                    onAcionado: {
                        popout.diaSelecionado = -1;
                        root.tela = "custo";
                    }
                }

                StyledText {
                    width: telaPrincipal.larguraUtil
                    text: root.t.aviso
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    opacity: 0.65
                    wrapMode: Text.WordWrap
                }
            }

            // ------------------------------------------- tela: uso do plano

            Tela {
                id: telaPlano
                width: parent.width
                visible: root.tela === "plano"

                Chips {
                    width: telaPlano.larguraUtil
                    valorAtual: popout.janelaPlano
                    opcoes: popout.opcoesPlano
                    onEscolhido: valor => {
                        popout.janelaPlano = valor;
                        popout.pontoSelecionado = -1;
                    }
                }

                Cartao {
                    width: telaPlano.larguraUtil
                    visible: !!popout.limitePlano

                    BarraLimite {
                        width: parent.width
                        limite: popout.limitePlano
                        forcarGrupo: true
                    }
                }

                Cartao {
                    width: telaPlano.larguraUtil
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
                        height: 100
                        visible: popout.seriePlano.length >= 2
                        cor: root.corAcento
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

            // ------------------------------------------------ tela: custo

            Tela {
                id: telaCusto
                width: parent.width
                visible: root.tela === "custo"

                Chips {
                    width: telaCusto.larguraUtil
                    valorAtual: popout.modoCusto
                    opcoes: [
                        {
                            rotulo: root.t.token,
                            valor: "token"
                        },
                        {
                            rotulo: root.t.custo,
                            valor: "custo"
                        }
                    ]
                    onEscolhido: valor => popout.modoCusto = valor
                }

                StyledText {
                    width: telaCusto.larguraUtil
                    visible: root.serieDiaria.length === 0
                    text: root.t.semCusto
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                }

                Cartao {
                    width: telaCusto.larguraUtil
                    visible: root.serieDiaria.length > 0
                    espacamento: 4

                    StyledText {
                        width: parent.width
                        horizontalAlignment: Text.AlignRight
                        text: {
                            let m = 0;
                            for (let i = 0; i < root.serieDiaria.length; i++)
                                m = Math.max(m, (popout.modoCusto === "token" ? root.serieDiaria[i].tokens : root.serieDiaria[i].cost_usd) || 0);
                            return popout.modoCusto === "token" ? root.formatarTokens(m) : root.formatarUsdCurto(m);
                        }
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                    }

                    GraficoBarras {
                        width: parent.width
                        height: 100
                        cor: root.corAcento
                        selecionado: popout.diaSelecionado >= 0 ? popout.diaSelecionado : root.serieDiaria.length - 1
                        valores: {
                            const v = [];
                            for (let i = 0; i < root.serieDiaria.length; i++)
                                v.push((popout.modoCusto === "token" ? root.serieDiaria[i].tokens : root.serieDiaria[i].cost_usd) || 0);
                            return v;
                        }
                        onSelecao: indice => popout.diaSelecionado = indice
                    }
                }

                Cartao {
                    width: telaCusto.larguraUtil
                    visible: !!popout.diaAtual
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

                    Repeater {
                        model: {
                            const d = popout.diaAtual;
                            if (!d || !d.by_model)
                                return [];
                            const lista = [];
                            for (const nome in d.by_model) {
                                const m = d.by_model[nome];
                                lista.push({
                                    nome: nome,
                                    custo: m.cost_usd,
                                    tokens: m.tokens
                                });
                            }
                            lista.sort((a, b) => b.custo - a.custo);
                            return lista;
                        }

                        delegate: Item {
                            id: linhaModelo
                            required property var modelData
                            width: parent.width
                            height: 34

                            Rectangle {
                                id: tracoModelo
                                width: 3
                                height: 26
                                radius: 1.5
                                color: root.corAcento
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Column {
                                anchors.left: tracoModelo.right
                                anchors.leftMargin: Theme.spacingS
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1

                                StyledText {
                                    text: linhaModelo.modelData.nome
                                    color: Theme.surfaceText
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: Font.Medium
                                }

                                StyledText {
                                    text: root.formatarUsd(linhaModelo.modelData.custo) + "  ·  " + root.formatarTokens(linhaModelo.modelData.tokens)
                                    color: Theme.surfaceVariantText
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }
                        }
                    }
                }

                Item {
                    width: telaCusto.larguraUtil
                    height: 18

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
                spacing: Theme.spacingL

                Rectangle {
                    width: telaConfig.larguraUtil
                    height: 46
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
                        {
                            rotulo: root.t.temaAntigravity,
                            valor: "antigravity"
                        },
                        {
                            rotulo: root.t.temaPadrao,
                            valor: "default"
                        },
                        {
                            rotulo: root.t.temaKonoha,
                            valor: "naruto"
                        }
                    ]
                    onEscolhido: valor => root.salvar("tema", valor)
                }

                Chips {
                    width: telaConfig.larguraUtil
                    rotulo: root.t.modoLabel
                    valorAtual: root.mostrarRestante ? "restante" : "usado"
                    opcoes: [
                        {
                            rotulo: root.t.modoUsado,
                            valor: "usado"
                        },
                        {
                            rotulo: root.t.modoRestante,
                            valor: "restante"
                        }
                    ]
                    onEscolhido: valor => root.salvar("mostrarRestante", valor === "restante")
                }

                Chips {
                    width: telaConfig.larguraUtil
                    rotulo: root.t.pilulaLabel
                    valorAtual: root.modoPilula
                    opcoes: [
                        {
                            rotulo: root.t.pilulaAmbas,
                            valor: "ambas"
                        },
                        {
                            rotulo: root.t.pilula5h,
                            valor: "5h"
                        },
                        {
                            rotulo: root.t.pilula7d,
                            valor: "7d"
                        },
                        {
                            rotulo: root.t.pilulaMaior,
                            valor: "maior"
                        }
                    ]
                    onEscolhido: valor => root.salvar("modoPilula", valor)
                }

                Chips {
                    width: telaConfig.larguraUtil
                    rotulo: root.t.gruposLabel
                    valorAtual: root.mostrarTodosGrupos ? "todos" : "ativos"
                    opcoes: [
                        {
                            rotulo: root.t.gruposAtivos,
                            valor: "ativos"
                        },
                        {
                            rotulo: root.t.gruposTodos,
                            valor: "todos"
                        }
                    ]
                    onEscolhido: valor => root.salvar("mostrarTodosGrupos", valor === "todos")
                }

                Chips {
                    width: telaConfig.larguraUtil
                    rotulo: root.t.idiomaLabel
                    valorAtual: root.idioma
                    opcoes: [
                        {
                            rotulo: "Português",
                            valor: "pt"
                        },
                        {
                            rotulo: "English",
                            valor: "en"
                        }
                    ]
                    onEscolhido: valor => root.salvar("idioma", valor)
                }
            }
        }
    }
}
