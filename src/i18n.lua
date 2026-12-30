-- Internationalization (i18n) for Planet X3
-- Languages: English (en), Português (pt), 日本語 (ja), עברית (he)

local utf8 = require("utf8")

local M = {}

M.LANGS = {
    { code = "en", name = "English",    flag = "ui/flags/united_states.png" },
    { code = "pt", name = "Português",  flag = "ui/flags/brazil.png" },
    { code = "ja", name = "日本語",      flag = "ui/flags/japan.png" },
    { code = "he", name = "עברית",      flag = "ui/flags/israel.png" },
}

M.current = "en"

function M.set_lang(code)
    for _, l in ipairs(M.LANGS) do
        if l.code == code then
            M.current = code
            return
        end
    end
    M.current = "en"
end

function M.get_lang()
    return M.current
end

function M.is_rtl()
    return M.current == "he"
end

function M.get_lang_name(code)
    code = code or M.current
    for _, l in ipairs(M.LANGS) do
        if l.code == code then return l.name end
    end
    return "English"
end

function M.cycle_lang()
    for i, l in ipairs(M.LANGS) do
        if l.code == M.current then
            local nxt = M.LANGS[(i % #M.LANGS) + 1]
            M.current = nxt.code
            return M.current
        end
    end
    M.current = "en"
    return M.current
end

-- Check if a string contains any Hebrew codepoint (U+0590..U+05FF)
local function has_hebrew(s)
    if not s or #s == 0 then return false end
    for _, cp in utf8.codes(s) do
        if cp >= 0x0590 and cp <= 0x05FF then return true end
    end
    return false
end

local MIRROR = {
    ["("] = ")", [")"] = "(",
    ["["] = "]", ["]"] = "[",
    ["<"] = ">", [">"] = "<",
}

--- Convert logical UTF-8 text containing Hebrew into visual LTR order for LÖVE2D rendering.
-- Keeps ASCII/Latin/numeric tokens (e.g. "200HP", "F2", "1.5x", "PvP 2v2") readable LTR.
function M.visual(s)
    if not s or not has_hebrew(s) then return s or "" end

    -- Tokenize into codepoints
    local cps = {}
    for _, cp in utf8.codes(s) do
        cps[#cps + 1] = cp
    end

    local function is_ltr_char(cp)
        return (cp >= 0x30 and cp <= 0x39) -- 0-9
            or (cp >= 0x41 and cp <= 0x5A) -- A-Z
            or (cp >= 0x61 and cp <= 0x7A) -- a-z
    end

    local function is_ltr_inner(cp)
        return is_ltr_char(cp) or cp == 0x2E or cp == 0x2F or cp == 0x2B or cp == 0x2D or cp == 0x25 or cp == 0x3A
    end

    -- Build visual runs: each run is { rtl = bool, text = string }
    local runs = {}
    local i = 1
    local n = #cps
    while i <= n do
        if is_ltr_char(cps[i]) then
            local j = i
            while j <= n do
                if is_ltr_char(cps[j]) then
                    j = j + 1
                elseif is_ltr_inner(cps[j]) and j < n and is_ltr_char(cps[j + 1]) then
                    j = j + 1
                else
                    break
                end
            end
            local buf = {}
            for k = i, j - 1 do buf[#buf + 1] = utf8.char(cps[k]) end
            runs[#runs + 1] = { rtl = false, text = table.concat(buf) }
            i = j
        else
            local j = i
            while j <= n and not is_ltr_char(cps[j]) do
                j = j + 1
            end
            local buf = {}
            for k = j - 1, i, -1 do
                local ch = utf8.char(cps[k])
                buf[#buf + 1] = MIRROR[ch] or ch
            end
            runs[#runs + 1] = { rtl = true, text = table.concat(buf) }
            i = j
        end
    end

    local out = {}
    for k = #runs, 1, -1 do
        out[#out + 1] = runs[k].text
    end
    return table.concat(out)
end

local T = {}

T.en = {
    -- Common
    back_esc = "Back (ESC)",
    on = "ON",
    off = "OFF",
    ok = "OK",
    return_menu = "Return to Menu",
    save_return = "Save & Return",

    -- Main Menu
    sp = "Single Player",
    mp = "Multiplayer (2-4 Players)",
    htp = "How to Play",
    settings = "Game Settings",
    credits = "Credits",
    exit_game = "Exit Game",
    footer_keys = "F2: Palette   |   F3: Scanlines   |   F11: Fullscreen",

    -- Climates & Difficulty & Modes
    clim_1 = "Grassy",
    clim_2 = "Snowy",
    clim_3 = "Desert",
    diff_0 = "Easy",
    diff_1 = "Normal",
    diff_2 = "Hard",
    mode_1 = "PvP FFA",
    mode_2 = "PvP 2v2",
    mode_3 = "Co-op vs AI",
    col_blue = "Blue",
    col_red = "Red",
    col_green = "Green",
    col_gold = "Gold",
    fac_humans = "Humans",
    fac_protoids = "Protoids",

    -- Map Select
    ms_title = "Single Player — Mission Select",
    ms_avail = "SELECT MAP (%d AVAILABLE)",
    leg_hq = "Human HQ",
    leg_prot = "Protoids",
    leg_cryst = "Crystals",
    leg_gas = "Gas Vents",
    opt_clim = "Climate: %s",
    opt_diff = "Difficulty: %s",
    opt_mh = "Mirror Horizontal: %s",
    opt_mv = "Mirror Vertical: %s",
    opt_fog = "Fog of War: %s",
    opt_spd = "Game Speed: %.1fx",
    start_mission = "Start Mission",

    -- Settings
    sec_audio = "AUDIO",
    sec_display = "DISPLAY & GAMEPLAY",
    opt_sound = "Sound: %s",
    opt_music = "Music: %s (%d%%)",
    opt_sfx = "Sound FX: %s (%d%%)",
    opt_ctrl = "Control Mode: %s",
    opt_ctrl_short = "Controls: %s",
    ctrl_modern = "Modern RTS",
    ctrl_classic = "Classic DOS",
    opt_lang = "Language: %s",
    hint_classic = "Classic = original 320x200 interface & keyboard",
    hint_modern = "Modern = widescreen UI, mouse controls & Fog of War",
    opt_pal = "Color Palette: %s",
    opt_scan = "Scanlines: %s",
    opt_view = "Playfield: %s",
    view_dyn = "Dynamic Widescreen",
    view_cls = "Classic 320x200",
    opt_edge = "Edge Scroll: %s",
    opt_dspd = "Default Speed: %.1fx",
    set_tab_gen = "General",
    set_tab_crt = "CRT Shader",
    crt_master = "CRT Filter (F3): %s",
    crt_int = "Intensity: %d%%",
    crt_curv = "Curvature: %s",
    crt_curv_0 = "OFF", crt_curv_1 = "Subtle", crt_curv_2 = "Normal", crt_curv_3 = "Strong", crt_curv_4 = "Extreme",
    crt_scan = "Scanlines: %s",
    crt_mask = "RGB Mask: %s",
    crt_aberr = "Chromatic Aberration: %s",
    crt_bloom = "Phosphor Bloom: %s",
    crt_vig = "Vignette: %s",
    crt_flick = "60Hz Flicker: %s",
    crt_reset = "Reset CRT Defaults",

    -- Multiplayer Browser
    mp_title = "Multiplayer — 2 to 4 Players",
    callsign = "Callsign:",
    mp_hint = "Play on Local Network or online with a Room ID",
    local_games = "Local Games",
    refresh = "Refresh",
    searching_local = "Searching for local games...",
    no_local_1 = "No local games found.",
    no_local_2 = "Host a match on the right, or join a friend",
    no_local_3 = "using their Room ID or IP address.",
    join_or_host = "Join or Host",
    room_id_lbl = "Room ID or IP Address:",
    room_id_ph = "e.g. 482917",
    join_room = "Join Room",
    host_match = "Host a Match",
    host_b1 = "• PvP Free-For-All, PvP 2v2, or Co-op",
    host_b2 = "• Up to 4 players — Humans or Protoids",
    host_b3 = "• Share your Room ID with friends to play",
    host_new = "Host New Game",

    -- Multiplayer Lobby
    lobby_title = "Multiplayer Lobby  •  Room ID: %s",
    copy_id = "Copy ID",
    leave = "Leave",
    copied_id = "Copied Room ID %s",
    players_hdr = "PLAYERS (CLICK COLOR, TEAM OR SLOT)",
    open_slot = "Open Slot",
    protoid_ai = "Protoid AI",
    team_a = "Team A",
    team_b = "Team B",
    ffa = "FFA",
    host_tag = "HOST",
    open_tag = "Open",
    ai_tag = "AI",
    ready_tag = "READY",
    wait_tag = "Waiting",
    chat_ph = "Type chat message and press Enter...",
    prev_map = "< Prev Map",
    next_map = "Next Map >",
    opt_mode = "Mode: %s",
    start_match = "Start Match",
    toggle_ready = "Toggle Ready",

    -- MP Status Messages
    mp_unavail = "Multiplayer is unavailable in this build.",
    mp_host_fail = "Could not host game.",
    mp_room_online = "Room %s is online. Share this ID with friends.",
    mp_room_local = "Room %s created (local network only).",
    mp_connecting = "Connecting...",
    mp_connected = "Connected!",
    mp_joined = "Player %d joined.",
    mp_left = "%s left.",
    mp_disc = "Disconnected from host.",

    -- In-Game ESC Menu & Popups
    gm_title_mp = "Match Menu  •  Multiplayer",
    gm_title_sp = "Game Paused",
    resume_esc = "Resume (ESC)",
    sec_match = "MATCH & CONTROLS",
    sec_dispaud = "DISPLAY & AUDIO",
    save_game = "Save Game",
    save_locked = "Save Game (Locked)",
    load_game = "Load Game",
    load_locked = "Load Game (Locked)",
    game_saved = "Game Saved!",
    game_loaded = "Game Loaded!",
    no_save = "No Save Found!",
    press_cont = "Click or press any key to continue.",
    save_first = "Save a game first before loading.",
    host_suffix = " (Host)",
    return_game = "Return to Game",
    exit_main = "Exit to Main Menu",

    -- Field Manual (How to Play)
    man_title = "Planet X3 — Field Manual",
    tab_1 = "Controls",
    tab_2 = "Resources",
    tab_3 = "Buildings",
    tab_4 = "Units",
    tab_5 = "Protoids & MP",

    t1_hdr = "Controls & Commands",
    t1_b1 = "• Left Click / Drag: Select a unit, building, or drag a box to select a squad.",
    t1_b2 = "• Right Click: Move, attack enemies, harvest rocks, set Rally Points, or aim Missile Silos.",
    t1_b3 = "• Camera: Arrow keys, Middle-drag, screen edges, Mouse Wheel zoom, or click the Minimap.",
    t1_b4 = "• Hotkeys: Tab (Units) | PageDown (Buildings) | Shift+0..9 (Groups) | J (Alert) | F2 Palette | F3 Scanlines | F4 Speed | F11 Fullscreen.",
    t1_sub = "COMMAND ICONS",
    ic_build_n = "Build (B)",          ic_build_d = "Open the building menu.",
    ic_bull_n = "Bulldoze (Z)",        ic_bull_d = "Clear trees, rubble, or break large boulders.",
    ic_pick_n = "Pickup (P)",          ic_pick_d = "Pick up rocks & crystals (or Right-Click to auto-harvest).",
    ic_drop_n = "Drop Off (D)",        ic_drop_d = "Unload carried minerals next to a Smelter.",
    ic_aatt_n = "Auto Attack (*)",     ic_aatt_d = "Engage nearby enemies automatically.",
    ic_matt_n = "Manual Aim (M)",      ic_matt_d = "Target any tile, wall, or enemy directly.",
    ic_sdes_n = "Self Destruct (D)",   ic_sdes_d = "Detonate Light Tank core for heavy splash damage.",
    ic_lnch_n = "Launch Nuke (L)",     ic_lnch_d = "Launch an armed nuclear missile at target coordinates.",
    ic_abrt_n = "Abort (A)",           ic_abrt_d = "Cancel current order or queued production.",

    t2_hdr = "Resources & Power",
    t2_sub = "MINERALS (RIGHT-CLICK WITH A BUILDER TO AUTO-HARVEST)",
    m_red = "Red Crystal",     m_red_s = "+25 MIN (Fast)",
    m_blu = "Blue Crystal",    m_blu_s = "+25 MIN (Fast)",
    m_srk = "Small Rock",      m_srk_s = "+12 MIN",
    m_rks = "Rocks",           m_rks_s = "+12 MIN",
    m_bld = "Boulders",        m_bld_s = "Break 1x first",
    m_big = "Big Boulder",     m_big_s = "Break 2x first",
    t2_smel_hdr = "SMELTER & GAS VENTS",
    t2_smel_1 = "Smelter refines rocks dropped around its 8 edges.",
    t2_smel_2 = "Builders pause if full and resume automatically.",
    t2_smel_3 = "Max storage is 255 for MIN, GAS & ENERGY.",
    t2_gas_1 = "Gas Vent (Volcano): Build a Gas Refinery right on top.",
    t2_gas_2 = "Gas supply is 100% automated and infinite!",
    t2_pwr_hdr = "POWER STATION + SOLAR PANELS",
    t2_pwr_1 = "Attach Solar Panels aligned",
    t2_pwr_2 = "to any of the 4 sides of a",
    t2_pwr_3 = "Power Station (or daisy-chain",
    t2_pwr_4 = "them vertically/horizontally).",
    t2_pwr_5 = "Misaligned panels won't link!",

    t3_hdr = "Human Buildings (Select Builder -> Press B)",
    b_hq_n = "Headquarters (H)",   b_hq_d = "Starting colony base. Trains Infantry (I) and tracks total units & buildings.",
    b_sm_n = "Smelter (E)",        b_sm_d = "Refines rocks & crystals placed around it into Minerals. Build near deposits.",
    b_gs_n = "Gas Refinery (G)",   b_gs_d = "Must be built on a Gas Vent. Generates infinite Gas automatically.",
    b_pw_n = "Power Station (P)",  b_pw_d = "Collects Energy from aligned Solar Panels (5M each) attached to its sides.",
    b_fc_n = "Factory (F)",        b_fc_d = "Builds vehicles, Frigates (by water) or Fighter Jets (inland). Up to 5 queued.",
    b_rd_n = "Radar Station (R)",  b_rd_d = "4 scans (30E): Metallic (bases), Hydro (water), Thermal (gas), Oscillate (ore).",
    b_ms_n = "Missile Silo (M)",   b_ms_d = "Build nuke (16M 32G 32E), R-Click anywhere to aim, press L to launch!",
    b_sp_n = "Solar Panel (S)",    b_sp_d = "Cheap energy generator. Must align with a Power Station or linked panel.",

    t4_hdr = "Human Units (Built at Factory & HQ)",
    u_bd_n = "Builder (B)",        u_bd_d = "Builds structures (B), Walls (W), Bridges (V), Bulldozes (Z) & harvests minerals.",
    u_lt_n = "Light Tank (T)",     u_lt_d = "Fast raider. Auto-Attack (Space), Manual Aim (M), or Self-Destruct blast (D).",
    u_ht_n = "Heavy Tank (H)",     u_ht_d = "Heavy armor & 50-dmg cannon. Press S to deploy into automated Sentry Mode.",
    u_sn_n = "Sentry Mode (S)",    u_sn_s = "Stationary Turret", u_sn_d = "Deployed Heavy Tank automatically fires on enemies in range. Press A to unpack.",
    u_fr_n = "Frigate (F)",        u_fr_d = "Naval warship built at coastal Factories. Controls rivers & coastal bases.",
    u_jt_n = "Fighter Jet (F)",    u_jt_d = "Built at inland Factories. Flies over terrain; watch out for Sentry Pods.",
    u_sc_n = "Scout Car (S)",      u_sc_d = "Fast recon vehicle with wide Fog-of-War vision to locate enemy bases early.",
    u_in_n = "Infantry (I)",       u_in_d = "Cheap soldiers trained at HQ. Auto-fire on nearby enemies when idle.",

    t5_hdr = "Protoids & Multiplayer",
    t5_sub = "Play PvP Free-For-All, 2v2, or Co-op on your local network or online by sharing your 6-digit Room ID.",
    p_hq_n = "Pyramid HQ (H)",     p_hq_d = "Protoid core base. Passive +2M/+1E trickle and trains Protoid Workers (W).",
    p_fc_n = "Prot Factory (F)",   p_fc_d = "Trains Workers (W), Warriors (R) & Protoid Tanks (T). Up to 5 queued.",
    p_ex_n = "Bio-Extractor (E)",  p_ex_d = "Alien extractor generating +6 Minerals automatically every cycle.",
    p_ec_n = "Energy Core (P)",    p_ec_d = "Generates +5 Energy and +2 Gas passively every cycle.",
    p_sp_n = "Sentry Pod (S)",     p_sp_d = "Automated ground & air defense turret deployed anywhere by Workers.",
    p_wk_n = "Protoid Worker (W)", p_wk_d = "Builds Hive structures (B), deploys Sentry Pods (S), and fights in a swarm.",
    p_wr_n = "Protoid Warrior (R)",p_wr_d = "Fast ranged assault alien trooper for mid-game swarm pushes.",
    p_tk_n = "Protoid Tank (T)",   p_tk_d = "Heavy alien assault tank with 50-dmg cannon. Crushes walls & fortifications.",
}

T.pt = {
    back_esc = "Voltar (ESC)",
    on = "LIGADO",
    off = "DESLIG.",
    ok = "OK",
    return_menu = "Voltar ao Menu",
    save_return = "Salvar e Voltar",

    sp = "Um Jogador",
    mp = "Multiplayer (2-4 Jogadores)",
    htp = "Como Jogar",
    settings = "Configurações",
    credits = "Créditos",
    exit_game = "Sair do Jogo",
    footer_keys = "F2: Paleta   |   F3: Scanlines   |   F11: Tela Cheia",

    clim_1 = "Grama",
    clim_2 = "Neve",
    clim_3 = "Deserto",
    diff_0 = "Fácil",
    diff_1 = "Normal",
    diff_2 = "Difícil",
    mode_1 = "PvP Todos vs Todos",
    mode_2 = "PvP 2v2",
    mode_3 = "Co-op vs IA",
    col_blue = "Azul",
    col_red = "Vermelho",
    col_green = "Verde",
    col_gold = "Dourado",
    fac_humans = "Humanos",
    fac_protoids = "Protoids",

    ms_title = "Um Jogador — Seleção de Missão",
    ms_avail = "ESCOLHA O MAPA (%d DISPONÍVEIS)",
    leg_hq = "Base Humana",
    leg_prot = "Protoids",
    leg_cryst = "Cristais",
    leg_gas = "Gás",
    opt_clim = "Clima: %s",
    opt_diff = "Dificuldade: %s",
    opt_mh = "Espelhar Horizontal: %s",
    opt_mv = "Espelhar Vertical: %s",
    opt_fog = "Névoa de Guerra: %s",
    opt_spd = "Velocidade: %.1fx",
    start_mission = "Iniciar Missão",

    sec_audio = "ÁUDIO",
    sec_display = "VÍDEO E JOGABILIDADE",
    opt_sound = "Som: %s",
    opt_music = "Música: %s (%d%%)",
    opt_sfx = "Efeitos: %s (%d%%)",
    opt_ctrl = "Controles: %s",
    opt_ctrl_short = "Controles: %s",
    ctrl_modern = "RTS Moderno",
    ctrl_classic = "Clássico DOS",
    opt_lang = "Idioma: %s",
    hint_classic = "Clássico = interface original 320x200 e teclado",
    hint_modern = "Moderno = tela ampla, mouse e Névoa de Guerra",
    opt_pal = "Paleta de Cores: %s",
    opt_scan = "Scanlines: %s",
    opt_view = "Área de Jogo: %s",
    view_dyn = "Tela Ampla Dinâmica",
    view_cls = "Clássico 320x200",
    opt_edge = "Câmera na Borda: %s",
    opt_dspd = "Velocidade Padrão: %.1fx",
    set_tab_gen = "Geral",
    set_tab_crt = "Shader CRT",
    crt_master = "Filtro CRT (F3): %s",
    crt_int = "Intensidade: %d%%",
    crt_curv = "Curvatura: %s",
    crt_curv_0 = "DESLIG.", crt_curv_1 = "Suave", crt_curv_2 = "Normal", crt_curv_3 = "Forte", crt_curv_4 = "Extrema",
    crt_scan = "Scanlines: %s",
    crt_mask = "Máscara RGB: %s",
    crt_aberr = "Aberração Cromática: %s",
    crt_bloom = "Brilho Fósforo (Bloom): %s",
    crt_vig = "Vinheta: %s",
    crt_flick = "Cintilação 60Hz: %s",
    crt_reset = "Restaurar Padrão CRT",

    mp_title = "Multiplayer — 2 a 4 Jogadores",
    callsign = "Nome:",
    mp_hint = "Jogue na rede local ou online usando o ID da Sala",
    local_games = "Partidas Locais",
    refresh = "Atualizar",
    searching_local = "Procurando partidas locais...",
    no_local_1 = "Nenhuma partida local encontrada.",
    no_local_2 = "Crie uma sala à direita ou entre na partida de",
    no_local_3 = "um amigo usando o ID da Sala ou endereço IP.",
    join_or_host = "Entrar ou Criar",
    room_id_lbl = "ID da Sala ou Endereço IP:",
    room_id_ph = "ex: 482917",
    join_room = "Entrar na Sala",
    host_match = "Criar uma Partida",
    host_b1 = "• PvP Todos vs Todos, 2v2 ou Co-op",
    host_b2 = "• Até 4 jogadores — Humanos ou Protoids",
    host_b3 = "• Compartilhe o ID da Sala com seus amigos",
    host_new = "Criar Nova Sala",

    lobby_title = "Sala Multiplayer  •  ID da Sala: %s",
    copy_id = "Copiar ID",
    leave = "Sair",
    copied_id = "ID da Sala %s copiado",
    players_hdr = "JOGADORES (CLIQUE NA COR, TIME OU SLOT)",
    open_slot = "Espaço Livre",
    protoid_ai = "IA Protoid",
    team_a = "Time A",
    team_b = "Time B",
    ffa = "Livre",
    host_tag = "HOST",
    open_tag = "Livre",
    ai_tag = "IA",
    ready_tag = "PRONTO",
    wait_tag = "Aguard.",
    chat_ph = "Digite uma mensagem e aperte Enter...",
    prev_map = "< Anterior",
    next_map = "Próximo >",
    opt_mode = "Modo: %s",
    start_match = "Iniciar Partida",
    toggle_ready = "Marcar Pronto",

    mp_unavail = "Multiplayer indisponível nesta versão.",
    mp_host_fail = "Não foi possível criar a sala.",
    mp_room_online = "Sala %s online! Compartilhe este ID com amigos.",
    mp_room_local = "Sala %s criada (apenas rede local).",
    mp_connecting = "Conectando...",
    mp_connected = "Conectado!",
    mp_joined = "Jogador %d entrou.",
    mp_left = "%s saiu.",
    mp_disc = "Desconectado do host.",

    gm_title_mp = "Menu da Partida  •  Multiplayer",
    gm_title_sp = "Jogo Pausado",
    resume_esc = "Continuar (ESC)",
    sec_match = "PARTIDA E CONTROLES",
    sec_dispaud = "VÍDEO E ÁUDIO",
    save_game = "Salvar Jogo",
    save_locked = "Salvar (Bloqueado)",
    load_game = "Carregar Jogo",
    load_locked = "Carregar (Bloqueado)",
    game_saved = "Jogo Salvo!",
    game_loaded = "Jogo Carregado!",
    no_save = "Nenhum Save Encontrado!",
    press_cont = "Clique ou aperte qualquer tecla para continuar.",
    save_first = "Salve uma partida antes de carregar.",
    host_suffix = " (Host)",
    return_game = "Voltar ao Jogo",
    exit_main = "Sair para o Menu",

    man_title = "Planet X3 — Manual de Campo",
    tab_1 = "Controles",
    tab_2 = "Recursos",
    tab_3 = "Prédios",
    tab_4 = "Unidades",
    tab_5 = "Protoids e MP",

    t1_hdr = "Controles e Comandos",
    t1_b1 = "• Botão Esquerdo / Arrastar: Seleciona unidade, prédio ou um esquadrão inteiro.",
    t1_b2 = "• Botão Direito: Move, ataca inimigos, coleta pedras, define ponto de encontro ou mira mísseis.",
    t1_b3 = "• Câmera: Setas, arrastar com botão do meio, bordas da tela, Scroll (zoom) ou clique no Minimapa.",
    t1_b4 = "• Atalhos: Tab (Unidades) | PageDown (Prédios) | Shift+0..9 (Grupos) | J (Alerta) | F2 Paleta | F3 Scanlines | F4 Vel. | F11 Tela Cheia.",
    t1_sub = "ÍCONES DE COMANDO",
    ic_build_n = "Construir (B)",      ic_build_d = "Abre o menu de construções.",
    ic_bull_n = "Bulldoze (Z)",        ic_bull_d = "Limpa árvores, entulho ou quebra rochas grandes.",
    ic_pick_n = "Coletar (P)",         ic_pick_d = "Pega pedras e cristais (ou botão direito para coleta automática).",
    ic_drop_n = "Soltar (D)",          ic_drop_d = "Descarrega o minério ao lado de uma Fundição.",
    ic_aatt_n = "Ataque Auto (*)",     ic_aatt_d = "Ataca inimigos próximos automaticamente.",
    ic_matt_n = "Mira Manual (M)",     ic_matt_d = "Atira diretamente em qualquer tile, muro ou inimigo.",
    ic_sdes_n = "Autodestruir (D)",    ic_sdes_d = "Detona o Tanque Leve causando grande explosão em área.",
    ic_lnch_n = "Lançar Míssil (L)",   ic_lnch_d = "Dispara o míssil nuclear armado nas coordenadas alvo.",
    ic_abrt_n = "Cancelar (A)",        ic_abrt_d = "Cancela a ordem atual ou fila de produção.",

    t2_hdr = "Recursos e Energia",
    t2_sub = "MINÉRIOS (BOTÃO DIREITO COM O CONSTRUTOR PARA COLETA AUTOMÁTICA)",
    m_red = "Cristal Verm.",   m_red_s = "+25 MIN (Rápido)",
    m_blu = "Cristal Azul",    m_blu_s = "+25 MIN (Rápido)",
    m_srk = "Pedra Peq.",      m_srk_s = "+12 MIN",
    m_rks = "Pedras",          m_rks_s = "+12 MIN",
    m_bld = "Rochas",          m_bld_s = "Quebra 1x antes",
    m_big = "Rocha Grande",    m_big_s = "Quebra 2x antes",
    t2_smel_hdr = "FUNDIÇÃO E POÇOS DE GÁS",
    t2_smel_1 = "A Fundição refina pedras deixadas ao redor dos 8 lados.",
    t2_smel_2 = "Construtores esperam se encher e voltam automaticamente.",
    t2_smel_3 = "Armazenamento máximo é 255 para MIN, GÁS e ENERGIA.",
    t2_gas_1 = "Poço de Gás (Vulcão): Construa uma Refinaria bem em cima.",
    t2_gas_2 = "O suprimento de gás é 100% automático e infinito!",
    t2_pwr_hdr = "USINA + PAINÉIS SOLARES",
    t2_pwr_1 = "Alinhe os Painéis Solares",
    t2_pwr_2 = "em qualquer um dos 4 lados",
    t2_pwr_3 = "da Usina (ou encadeie em",
    t2_pwr_4 = "linha reta vertical/horizontal).",
    t2_pwr_5 = "Painéis desalinhados não ligam!",

    t3_hdr = "Construções Humanas (Selecione Construtor -> Tecla B)",
    b_hq_n = "Quartel-General (H)",b_hq_d = "Base inicial da colônia. Treina Infantaria (I) e controla o limite de unidades.",
    b_sm_n = "Fundição (E)",       b_sm_d = "Refina pedras e cristais colocados ao redor em Minérios. Construa perto das jazidas.",
    b_gs_n = "Refinaria de Gás (G)",b_gs_d = "Deve ser construída sobre um Poço de Gás. Gera Gás infinito automaticamente.",
    b_pw_n = "Usina de Energia (P)",b_pw_d = "Coleta Energia dos Painéis Solares alinhados (5M cada) ligados aos lados.",
    b_fc_n = "Fábrica (F)",        b_fc_d = "Produz veículos, Fragatas (perto da água) ou Caças (terra). Fila de até 5.",
    b_rd_n = "Estação Radar (R)",  b_rd_d = "4 varreduras (30E): Metálica (bases), Hidro (água), Térmica (gás), Minérios.",
    b_ms_n = "Silo de Mísseis (M)",b_ms_d = "Construa ogiva (16M 32G 32E), clique direito para mirar e aperte L!",
    b_sp_n = "Painel Solar (S)",   b_sp_d = "Gerador barato de energia. Precisa estar alinhado com uma Usina.",

    t4_hdr = "Unidades Humanas (Fábrica e Quartel-General)",
    u_bd_n = "Construtor (B)",     u_bd_d = "Constrói prédios (B), Muros (W), Pontes (V), limpa terreno (Z) e coleta minérios.",
    u_lt_n = "Tanque Leve (T)",    u_lt_d = "Rápido para ataques. Ataque Auto (Espaço), Mira Manual (M) ou Autodestruir (D).",
    u_ht_n = "Tanque Pesado (H)",  u_ht_d = "Blindagem pesada e canhão de 50 de dano. Aperte S para Modo Sentinela.",
    u_sn_n = "Modo Sentinela (S)", u_sn_s = "Torre Fixa", u_sn_d = "Tanque Pesado estacionado atira sozinho em inimigos no alcance. A para recolher.",
    u_fr_n = "Fragata (F)",        u_fr_d = "Navio de guerra feito em Fábricas costeiras. Controla rios e costas.",
    u_jt_n = "Caça a Jato (F)",    u_jt_d = "Feito em Fábricas no interior. Voa sobre qualquer terreno; cuidado com Torres!",
    u_sc_n = "Batedor (S)",        u_sc_d = "Veículo rápido com grande visão na Névoa de Guerra para achar inimigos cedo.",
    u_in_n = "Infantaria (I)",     u_in_d = "Soldados baratos treinados no QG. Atiram sozinhos quando parados.",

    t5_hdr = "Protoids e Multiplayer",
    t5_sub = "Jogue PvP Livre, 2v2 ou Co-op na rede local ou online compartilhando seu ID de 6 dígitos.",
    p_hq_n = "Pirâmide QG (H)",    p_hq_d = "Base central Protoid. Gera +2M/+1E passivamente e treina Operários (W).",
    p_fc_n = "Fábrica Protoid (F)",p_fc_d = "Treina Operários (W), Guerreiros (R) e Tanques Protoid (T). Fila de até 5.",
    p_ex_n = "Bio-Extrator (E)",   p_ex_d = "Extrator alienígena que gera +6 Minérios automaticamente a cada ciclo.",
    p_ec_n = "Núcleo de Energia (P)",p_ec_d = "Gera +5 Energia e +2 Gás passivamente a cada ciclo.",
    p_sp_n = "Torre Sentinela (S)",p_sp_d = "Torre automática antiterrestre e antiaérea colocada pelos Operários.",
    p_wk_n = "Operário Protoid (W)",p_wk_d = "Constrói estruturas (B), implanta Torres Sentinela (S) e luta em enxame.",
    p_wr_n = "Guerreiro Protoid (R)",p_wr_d = "Tropa alienígena rápida de médio alcance para ataques em grupo.",
    p_tk_n = "Tanque Protoid (T)", p_tk_d = "Tanque alienígena pesado com canhão de 50 de dano. Destrói muralhas.",
}

T.ja = {
    back_esc = "戻る (ESC)",
    on = "オン",
    off = "オフ",
    ok = "OK",
    return_menu = "メニューへ戻る",
    save_return = "保存して戻る",

    sp = "シングルプレイヤー",
    mp = "マルチプレイヤー (2-4人)",
    htp = "遊び方",
    settings = "設定",
    credits = "クレジット",
    exit_game = "ゲーム終了",
    footer_keys = "F2: パレット   |   F3: スキャンライン   |   F11: フルスクリーン",

    clim_1 = "草原",
    clim_2 = "雪原",
    clim_3 = "砂漠",
    diff_0 = "かんたん",
    diff_1 = "ふつう",
    diff_2 = "むずかしい",
    mode_1 = "PvP 個人戦",
    mode_2 = "PvP 2対2",
    mode_3 = "協力 vs AI",
    col_blue = "青",
    col_red = "赤",
    col_green = "緑",
    col_gold = "黄",
    fac_humans = "人類",
    fac_protoids = "プロトイド",

    ms_title = "シングルプレイヤー — マップ選択",
    ms_avail = "マップ選択 (%d マップ)",
    leg_hq = "人類本部",
    leg_prot = "プロトイド",
    leg_cryst = "クリスタル",
    leg_gas = "ガス噴出口",
    opt_clim = "地形: %s",
    opt_diff = "難易度: %s",
    opt_mh = "左右反転: %s",
    opt_mv = "上下反転: %s",
    opt_fog = "戦場の霧: %s",
    opt_spd = "ゲーム速度: %.1fx",
    start_mission = "ミッション開始",

    sec_audio = "オーディオ",
    sec_display = "表示と操作",
    opt_sound = "サウンド: %s",
    opt_music = "BGM: %s (%d%%)",
    opt_sfx = "効果音: %s (%d%%)",
    opt_ctrl = "操作モード: %s",
    opt_ctrl_short = "操作: %s",
    ctrl_modern = "モダン RTS",
    ctrl_classic = "クラシック DOS",
    opt_lang = "言語: %s",
    hint_classic = "クラシック = オリジナル 320x200 画面とキーボード操作",
    hint_modern = "モダン = ワイド画面、マウス操作、戦場の霧",
    opt_pal = "カラーパレット: %s",
    opt_scan = "スキャンライン: %s",
    opt_view = "画面領域: %s",
    view_dyn = "ワイド画面",
    view_cls = "クラシック 320x200",
    opt_edge = "画面端スクロール: %s",
    opt_dspd = "標準速度: %.1fx",
    set_tab_gen = "一般設定",
    set_tab_crt = "CRT シェーダー",
    crt_master = "CRT フィルター (F3): %s",
    crt_int = "全体の強さ: %d%%",
    crt_curv = "画面の湾曲: %s",
    crt_curv_0 = "オフ", crt_curv_1 = "弱", crt_curv_2 = "標準", crt_curv_3 = "強", crt_curv_4 = "最大",
    crt_scan = "走査線: %s",
    crt_mask = "RGB マスク: %s",
    crt_aberr = "色収差: %s",
    crt_bloom = "ブルーム発光: %s",
    crt_vig = "ビネット: %s",
    crt_flick = "60Hz ちらつき: %s",
    crt_reset = "CRT を初期値に戻す",

    mp_title = "マルチプレイヤー — 2〜4人対戦",
    callsign = "名前:",
    mp_hint = "ローカルネットワークやルームIDでオンライン対戦",
    local_games = "ローカルの部屋",
    refresh = "更新",
    searching_local = "ローカルの部屋を検索中...",
    no_local_1 = "ローカルの部屋が見つかりません。",
    no_local_2 = "右側から部屋を作成するか、友達の",
    no_local_3 = "ルームIDまたはIPアドレスを入力してください。",
    join_or_host = "参加 / 部屋作成",
    room_id_lbl = "ルームID または IPアドレス:",
    room_id_ph = "例: 482917",
    join_room = "部屋に参加",
    host_match = "部屋を作成する",
    host_b1 = "• PvP 個人戦、2対2、協力プレイ対応",
    host_b2 = "• 最大4人 — 人類またはプロトイドを選択",
    host_b3 = "• 6桁のルームIDを友達に共有して対戦",
    host_new = "新しい部屋を作成",

    lobby_title = "マルチプレイヤーロビー  •  ルームID: %s",
    copy_id = "IDをコピー",
    leave = "退出",
    copied_id = "ルームID %s をコピーしました",
    players_hdr = "プレイヤー (色・チーム・枠をクリック)",
    open_slot = "空き枠",
    protoid_ai = "プロトイド AI",
    team_a = "チームA",
    team_b = "チームB",
    ffa = "個人戦",
    host_tag = "ホスト",
    open_tag = "空き",
    ai_tag = "AI",
    ready_tag = "準備完了",
    wait_tag = "待機中",
    chat_ph = "チャットを入力してEnter...",
    prev_map = "< 前のマップ",
    next_map = "次のマップ >",
    opt_mode = "モード: %s",
    start_match = "対戦開始",
    toggle_ready = "準備完了切替",

    mp_unavail = "このビルドではマルチプレイヤーを利用できません。",
    mp_host_fail = "部屋を作成できませんでした。",
    mp_room_online = "部屋 %s がオンラインです。IDを友達に伝えてください。",
    mp_room_local = "部屋 %s を作成しました (ローカルのみ)。",
    mp_connecting = "接続中...",
    mp_connected = "接続しました！",
    mp_joined = "プレイヤー %d が参加しました。",
    mp_left = "%s が退出しました。",
    mp_disc = "ホストから切断されました。",

    gm_title_mp = "マッチメニュー  •  マルチプレイヤー",
    gm_title_sp = "一時停止",
    resume_esc = "再開 (ESC)",
    sec_match = "試合と操作",
    sec_dispaud = "表示とオーディオ",
    save_game = "セーブ",
    save_locked = "セーブ (不可)",
    load_game = "ロード",
    load_locked = "ロード (不可)",
    game_saved = "セーブしました！",
    game_loaded = "ロードしました！",
    no_save = "セーブデータがありません",
    press_cont = "クリックまたはキーを押して続行",
    save_first = "先にゲームをセーブしてください。",
    host_suffix = " (ホスト)",
    return_game = "ゲームに戻る",
    exit_main = "メインメニューへ",

    man_title = "Planet X3 — フィールドマニュアル",
    tab_1 = "操作方法",
    tab_2 = "資源と電力",
    tab_3 = "建物",
    tab_4 = "ユニット",
    tab_5 = "プロトイド & MP",

    t1_hdr = "操作方法とコマンド",
    t1_b1 = "• 左クリック / ドラッグ: ユニットや建物を選択、ドラッグで部隊をまとめて選択。",
    t1_b2 = "• 右クリック: 移動、敵への攻撃、鉱石の自動採取、集合地点やミサイル目標の設定。",
    t1_b3 = "• カメラ: 矢印キー、中ボタンドラッグ、画面端、ホイールで拡大縮小、ミニマップクリック。",
    t1_b4 = "• ショートカット: Tab (ユニット) | PageDown (建物) | Shift+0..9 (部隊登録) | J (警報) | F2 パレット | F3 走査線 | F4 速度 | F11 全画面",
    t1_sub = "コマンドアイコン",
    ic_build_n = "建設 (B)",         ic_build_d = "建設メニューを開きます。",
    ic_bull_n = "整地 (Z)",          ic_bull_d = "木や瓦礫を取り除き、大きな岩を砕きます。",
    ic_pick_n = "拾う (P)",          ic_pick_d = "岩やクリスタルを拾います (右クリックで自動採取)。",
    ic_drop_n = "降ろす (D)",        ic_drop_d = "運んでいる鉱石を精錬所の横に置きます。",
    ic_aatt_n = "自動攻撃 (*)",      ic_aatt_d = "近くの敵を自動的に攻撃します。",
    ic_matt_n = "手動照準 (M)",      ic_matt_d = "指定したタイルや壁、敵を直接攻撃します。",
    ic_sdes_n = "自爆 (D)",          ic_sdes_d = "軽戦車を自爆させ周囲に大ダメージを与えます。",
    ic_lnch_n = "ミサイル発射 (L)",  ic_lnch_d = "目標座標へ核ミサイルを発射します。",
    ic_abrt_n = "中止 (A)",          ic_abrt_d = "現在の命令や生産キューをキャンセルします。",

    t2_hdr = "資源と電力システム",
    t2_sub = "鉱石 (ビルダーで右クリックすると自動採取・自動破砕)",
    m_red = "赤クリスタル",    m_red_s = "+25 鉱石 (高速)",
    m_blu = "青クリスタル",    m_blu_s = "+25 鉱石 (高速)",
    m_srk = "小岩",            m_srk_s = "+12 鉱石",
    m_rks = "岩",              m_rks_s = "+12 鉱石",
    m_bld = "大岩",            m_bld_s = "1回砕いて採取",
    m_big = "巨岩",            m_big_s = "2回砕いて採取",
    t2_smel_hdr = "精錬所とガス噴出口",
    t2_smel_1 = "精錬所は周囲8マスに置かれた鉱石を精錬します。",
    t2_smel_2 = "満杯のときは待機し、空き次第自動で再開します。",
    t2_smel_3 = "鉱石・ガス・電力の最大備蓄量は各255です。",
    t2_gas_1 = "ガス噴出口: 真上にガス精製所を建設してください。",
    t2_gas_2 = "ガスは完全に自動で無限に生産されます！",
    t2_pwr_hdr = "発電所とソーラーパネル",
    t2_pwr_1 = "発電所の4方向にまっすぐ",
    t2_pwr_2 = "揃えてソーラーパネルを",
    t2_pwr_3 = "接続します (縦横に連結も",
    t2_pwr_4 = "可能です)。",
    t2_pwr_5 = "位置がずれると接続されません！",

    t3_hdr = "人類の建物 (ビルダー選択 -> Bキー)",
    b_hq_n = "本部 (H)",           b_hq_d = "初期拠点。歩兵(I)を生産し、ユニットと建物の数を管理します。",
    b_sm_n = "精錬所 (E)",         b_sm_d = "周囲に運ばれた岩やクリスタルを鉱石に変えます。鉱脈の近くに建設。",
    b_gs_n = "ガス精製所 (G)",     b_gs_d = "ガス噴出口の上に建設。自動で無限にガスを生産します。",
    b_pw_n = "発電所 (P)",         b_pw_d = "接続されたソーラーパネル(各5M)から電力を集めます。",
    b_fc_n = "工場 (F)",           b_fc_d = "車両・フリゲート(水辺)・戦闘機(内陸)を生産。5体まで予約可能。",
    b_rd_n = "レーダー基地 (R)",   b_rd_d = "4種スキャン(30E): 金属(基地)、水、熱(ガス)、鉱石を探知。",
    b_ms_n = "ミサイルサイロ (M)", b_ms_d = "弾頭を製造(16M 32G 32E)し、右クリックで照準、Lキーで発射！",
    b_sp_n = "ソーラーパネル (S)", b_sp_d = "安価な発電設備。発電所と一直線に並べて接続します。",

    t4_hdr = "人類のユニット (工場・本部で生産)",
    u_bd_n = "ビルダー (B)",       u_bd_d = "建設(B)、壁(W)、橋(V)、整地(Z)、鉱石の自動採取を行います。",
    u_lt_n = "軽戦車 (T)",         u_lt_d = "高速な襲撃車両。自動攻撃(Space)、手動照準(M)、自爆(D)が可能。",
    u_ht_n = "重戦車 (H)",         u_ht_d = "重装甲・威力50の主砲。Sキーで自動迎撃するセントリーモードに変形。",
    u_sn_n = "セントリー (S)",     u_sn_s = "固定砲台", u_sn_d = "射程内の敵を自動攻撃する重戦車。Aキーで通常形態に戻ります。",
    u_fr_n = "フリゲート (F)",     u_fr_d = "水辺の工場で生産できる軍艦。川や沿岸を制圧します。",
    u_jt_n = "戦闘機 (F)",         u_jt_d = "内陸の工場で生産。地形を無視して飛行します。対空砲台に注意。",
    u_sc_n = "偵察車 (S)",         u_sc_d = "高速で視界が広く、序盤の索敵に最適な偵察車両です。",
    u_in_n = "歩兵 (I)",           u_in_d = "本部で生産できる安価な兵士。待機中は近くの敵を自動攻撃します。",

    t5_hdr = "プロトイド陣営とマルチプレイヤー",
    t5_sub = "ローカルやオンライン(6桁のルームID共有)で個人戦・2対2・協力プレイが楽しめます。",
    p_hq_n = "ピラミッド本部 (H)", p_hq_d = "プロトイドの中枢。自動で+2M/+1Eを生産しワーカー(W)を訓練。",
    p_fc_n = "プロト工場 (F)",     p_fc_d = "ワーカー(W)・ウォリアー(R)・タンク(T)を生産。5体まで予約可能。",
    p_ex_n = "バイオ抽出器 (E)",   p_ex_d = "自動で毎サイクル+6鉱石を生産するエイリアン施設。",
    p_ec_n = "エネルギーコア (P)", p_ec_d = "自動で毎サイクル+5電力と+2ガスを生産します。",
    p_sp_n = "セントリーポッド (S)",p_sp_d = "ワーカーがどこにでも設置できる対地・対空の自動防衛砲台。",
    p_wk_n = "ワーカー (W)",       p_wk_d = "施設建設(B)やポッド設置(S)を行い、群れで戦闘もこなします。",
    p_wr_n = "ウォリアー (R)",     p_wr_d = "中盤の突撃に適した高速な遠距離攻撃エイリアン歩兵。",
    p_tk_n = "プロト戦車 (T)",     p_tk_d = "威力50の主砲を持つ重戦車。壁や防衛網を粉砕します。",
}

T.he = {
    back_esc = "חזור (ESC)",
    on = "פעיל",
    off = "כבוי",
    ok = "אישור",
    return_menu = "חזרה לתפריט",
    save_return = "שמור וחזור",

    sp = "שחקן יחיד",
    mp = "מרובה משתתפים (2-4)",
    htp = "איך לשחק",
    settings = "הגדרות משחק",
    credits = "קרדיטים",
    exit_game = "יציאה",
    footer_keys = "F2: פלטה   |   F3: קווי סריקה   |   F11: מסך מלא",

    clim_1 = "דשא",
    clim_2 = "שלג",
    clim_3 = "מדבר",
    diff_0 = "קל",
    diff_1 = "רגיל",
    diff_2 = "קשה",
    mode_1 = "PvP כולם נגד כולם",
    mode_2 = "PvP 2v2",
    mode_3 = "שיתוף פעולה",
    col_blue = "כחול",
    col_red = "אדום",
    col_green = "ירוק",
    col_gold = "זהב",
    fac_humans = "בני אדם",
    fac_protoids = "פרוטואידים",

    ms_title = "שחקן יחיד — בחירת משימה",
    ms_avail = "בחר מפה (%d זמינות)",
    leg_hq = "מפקדה",
    leg_prot = "פרוטואידים",
    leg_cryst = "גבישים",
    leg_gas = "גז",
    opt_clim = "אקלים: %s",
    opt_diff = "רמת קושי: %s",
    opt_mh = "היפוך אופקי: %s",
    opt_mv = "היפוך אנכי: %s",
    opt_fog = "ערפל קרב: %s",
    opt_spd = "מהירות משחק: %.1fx",
    start_mission = "התחל משימה",

    sec_audio = "שמע",
    sec_display = "תצוגה ומשחקיות",
    opt_sound = "צליל: %s",
    opt_music = "מוזיקה: %s (%d%%)",
    opt_sfx = "אפקטים: %s (%d%%)",
    opt_ctrl = "מצב שליטה: %s",
    opt_ctrl_short = "שליטה: %s",
    ctrl_modern = "RTS מודרני",
    ctrl_classic = "DOS קלאסי",
    opt_lang = "שפה: %s",
    hint_classic = "קלאסי = ממשק 320x200 מקורי ומקלדת",
    hint_modern = "מודרני = מסך רחב, עכבר וערפל קרב",
    opt_pal = "פלטת צבעים: %s",
    opt_scan = "קווי סריקה: %s",
    opt_view = "שדה קרב: %s",
    view_dyn = "מסך רחב דינמי",
    view_cls = "קלאסי 320x200",
    opt_edge = "גלילת קצוות: %s",
    opt_dspd = "מהירות ברירת מחדל: %.1fx",
    set_tab_gen = "כללי",
    set_tab_crt = "שיידר CRT",
    crt_master = "מסנן CRT (F3): %s",
    crt_int = "עוצמה: %d%%",
    crt_curv = "עקמומיות מסך: %s",
    crt_curv_0 = "כבוי", crt_curv_1 = "עדינה", crt_curv_2 = "רגילה", crt_curv_3 = "חזקה", crt_curv_4 = "קיצונית",
    crt_scan = "קווי סריקה: %s",
    crt_mask = "מסכת RGB: %s",
    crt_aberr = "עיוות צבע (RGB): %s",
    crt_bloom = "זוהר פוספור (Bloom): %s",
    crt_vig = "הצללת קצוות: %s",
    crt_flick = "הבהוב 60Hz: %s",
    crt_reset = "איפוס הגדרות CRT",

    mp_title = "מרובה משתתפים — 2 עד 4 שחקנים",
    callsign = "כינוי:",
    mp_hint = "שחק ברשת מקומית או אונליין עם קוד חדר",
    local_games = "משחקים מקומיים",
    refresh = "רענן",
    searching_local = "מחפש משחקים מקומיים...",
    no_local_1 = "לא נמצאו משחקים מקומיים.",
    no_local_2 = "פתח חדר מימין או הצטרף לחבר",
    no_local_3 = "באמצעות קוד חדר או כתובת IP.",
    join_or_host = "הצטרף או פתח חדר",
    room_id_lbl = "קוד חדר או כתובת IP:",
    room_id_ph = "לדוגמה 482917",
    join_room = "הצטרף לחדר",
    host_match = "פתח משחק חדש",
    host_b1 = "• PvP כולם נגד כולם, 2v2 או שיתוף פעולה",
    host_b2 = "• עד 4 שחקנים — בני אדם או פרוטואידים",
    host_b3 = "• שתף את קוד החדר עם חברים כדי לשחק",
    host_new = "פתח חדר חדש",

    lobby_title = "לובי מרובה משתתפים  •  קוד חדר: %s",
    copy_id = "העתק קוד",
    leave = "עזוב",
    copied_id = "קוד החדר %s הועתק",
    players_hdr = "שחקנים (לחץ על צבע, קבוצה או מקום)",
    open_slot = "מקום פנוי",
    protoid_ai = "בינה מלאכותית",
    team_a = "קבוצה א",
    team_b = "קבוצה ב",
    ffa = "חופשי",
    host_tag = "מארח",
    open_tag = "פנוי",
    ai_tag = "מחשב",
    ready_tag = "מוכן",
    wait_tag = "ממתין",
    chat_ph = "הקלד הודעה ולחץ Enter...",
    prev_map = "< מפה קודמת",
    next_map = "מפה הבאה >",
    opt_mode = "מצב: %s",
    start_match = "התחל משחק",
    toggle_ready = "סמן מוכן",

    mp_unavail = "מרובה משתתפים אינו זמין בגרסה זו.",
    mp_host_fail = "לא ניתן לפתוח חדר.",
    mp_room_online = "חדר %s פעיל אונליין. שתף את הקוד עם חברים.",
    mp_room_local = "חדר %s נפתח (רשת מקומית בלבד).",
    mp_connecting = "מתחבר...",
    mp_connected = "מחובר!",
    mp_joined = "שחקן %d הצטרף.",
    mp_left = "%s עזב.",
    mp_disc = "נותק מהמארח.",

    gm_title_mp = "תפריט משחק  •  מרובה משתתפים",
    gm_title_sp = "המשחק מושהה",
    resume_esc = "המשך (ESC)",
    sec_match = "משחק ושליטה",
    sec_dispaud = "תצוגה ושמע",
    save_game = "שמור משחק",
    save_locked = "שמירה (נעול)",
    load_game = "טען משחק",
    load_locked = "טעינה (נעול)",
    game_saved = "המשחק נשמר!",
    game_loaded = "המשחק נטען!",
    no_save = "לא נמצאה שמירה!",
    press_cont = "לחץ על העכבר או מקש כלשהו להמשך.",
    save_first = "שמור משחק לפני הטעינה.",
    host_suffix = " (מארח)",
    return_game = "חזור למשחק",
    exit_main = "יציאה לתפריט הראשי",

    man_title = "Planet X3 — מדריך שדה",
    tab_1 = "שליטה",
    tab_2 = "משאבים",
    tab_3 = "מבנים",
    tab_4 = "יחידות",
    tab_5 = "פרוטואידים ורשת",

    t1_hdr = "שליטה ופקודות",
    t1_b1 = "• לחיצה שמאלית / גרירה: בחירת יחידה, מבנה או קבוצת יחידות.",
    t1_b2 = "• לחיצה ימנית: תנועה, תקיפת אויבים, איסוף אבנים, נקודת כינוס או כיוון טילים.",
    t1_b3 = "• מצלמה: חיצים, גרירה בכפתור אמצעי, קצוות המסך, גלגלת זום או לחיצה על המפה.",
    t1_b4 = "• קיצורים: Tab יחידות | PageDown מבנים | Shift+0..9 קבוצות | J התרעה | F2 פלטה | F3 סריקה | F4 מהירות | F11 מסך מלא",
    t1_sub = "סמלי פקודות",
    ic_build_n = "בנייה (B)",         ic_build_d = "פתיחת תפריט הבנייה.",
    ic_bull_n = "דחפור (Z)",         ic_bull_d = "פינוי עצים, הריסות או שבירת סלעים גדולים.",
    ic_pick_n = "איסוף (P)",         ic_pick_d = "איסוף אבנים וגבישים (לחיצה ימנית לאיסוף אוטומטי).",
    ic_drop_n = "פריקה (D)",         ic_drop_d = "הנחת מינרלים ליד כבשן התכה.",
    ic_aatt_n = "תקיפה אוטומטית (*)",ic_aatt_d = "תקיפה אוטומטית של אויבים קרובים.",
    ic_matt_n = "כיוון ידני (M)",    ic_matt_d = "ירי ישיר על כל משבצת, חומה או אויב.",
    ic_sdes_n = "השמדה עצמית (D)",   ic_sdes_d = "פיצוץ טנק קל לנזק אזורי כבד.",
    ic_lnch_n = "שיגור טיל (L)",     ic_lnch_d = "שיגור טיל גרעיני אל נקודת המטרה.",
    ic_abrt_n = "ביטול (A)",         ic_abrt_d = "ביטול פקודה נוכחית או תור ייצור.",

    t2_hdr = "משאבים ואנרגיה",
    t2_sub = "מינרלים (לחיצה ימנית עם בנאי לאיסוף ושבירה אוטומטיים)",
    m_red = "גביש אדום",      m_red_s = "+25 MIN (מהיר)",
    m_blu = "גביש כחול",      m_blu_s = "+25 MIN (מהיר)",
    m_srk = "אבן קטנה",       m_srk_s = "+12 MIN",
    m_rks = "אבנים",          m_rks_s = "+12 MIN",
    m_bld = "סלעים",          m_bld_s = "שבירה 1x",
    m_big = "סלע גדול",       m_big_s = "שבירה 2x",
    t2_smel_hdr = "כבשן התכה ופתחי גז",
    t2_smel_1 = "הכבשן מזקק אבנים שמונחות סביב 8 צדדיו.",
    t2_smel_2 = "בנאים ממתינים כשהוא מלא וממשיכים אוטומטית.",
    t2_smel_3 = "קיבולת מקסימלית היא 255 למינרלים, גז ואנרגיה.",
    t2_gas_1 = "פתח גז: בנה בית זיקוק לגז ישירות מעליו.",
    t2_gas_2 = "אספקת הגז אוטומטית לחלוטין ואינסופית!",
    t2_pwr_hdr = "תחנת כוח + לוחות סולאריים",
    t2_pwr_1 = "חבר לוחות סולאריים בקו ישר",
    t2_pwr_2 = "לאחד מ-4 הצדדים של תחנת",
    t2_pwr_3 = "הכוח (או בשרשרת אופקית",
    t2_pwr_4 = "או אנכית).",
    t2_pwr_5 = "לוחות לא מיושרים לא יתחברו!",

    t3_hdr = "מבני בני אדם (בחר בנאי -> מקש B)",
    b_hq_n = "מפקדה (H)",          b_hq_d = "בסיס המושבה הראשי. מאמן חיילים (I) ומנהל את מגבלת היחידות.",
    b_sm_n = "כבשן התכה (E)",      b_sm_d = "מזקק אבנים וגבישים סביבו למינרלים. בנה ליד מרבצים.",
    b_gs_n = "בית זיקוק לגז (G)",  b_gs_d = "נבנה מעל פתח גז. מפיק גז אינסופי באופן אוטומטי.",
    b_pw_n = "תחנת כוח (P)",       b_pw_d = "אוספת אנרגיה מלוחות סולאריים מיושרים (5M כל אחד).",
    b_fc_n = "מפעל (F)",           b_fc_d = "מייצר רכבים, ספינות (ליד מים) או מטוסי קרב (ביבשה). עד 5 בתור.",
    b_rd_n = "תחנת מכ״ם (R)",      b_rd_d = "4 סריקות (30E): מתכת (בסיסים), מים, חום (גז) ומינרלים.",
    b_ms_n = "משגר טילים (M)",     b_ms_d = "בנה טיל (16M 32G 32E), לחץ ימני לכיוון ומקש L לשיגור!",
    b_sp_n = "לוח סולארי (S)",     b_sp_d = "מפיק אנרגיה זול. חייב להיות מיושר לתחנת כוח.",

    t4_hdr = "יחידות בני אדם (מפעל ומפקדה)",
    u_bd_n = "בנאי (B)",           u_bd_d = "בונה מבנים (B), חומות (W), גשרים (V), דחפור (Z) ואוסף מינרלים.",
    u_lt_n = "טנק קל (T)",         u_lt_d = "מהיר לתקיפות. תקיפה אוטומטית (Space), ידנית (M) או פיצוץ (D).",
    u_ht_n = "טנק כבד (H)",        u_ht_d = "שריון כבד ותותח 50 נזק. לחץ S לפריסת מצב מגדל שמירה.",
    u_sn_n = "מצב שמירה (S)",      u_sn_s = "צריח נייח", u_sn_d = "טנק כבד פרוס יורה אוטומטית על אויבים בטווח. מקש A לקיפול.",
    u_fr_n = "פריגטה (F)",         u_fr_d = "ספינת קרב ממפעל חופי. שולטת בנהרות ובסיסי חוף.",
    u_jt_n = "מטוס קרב (F)",       u_jt_d = "מיוצר במפעל יבשתי. טס מעל כל שטח; היזהר ממגדלי שמירה.",
    u_sc_n = "רכב סיור (S)",       u_sc_d = "רכב מהיר עם טווח ראייה רחב לאיתור בסיסי אויב מוקדם.",
    u_in_n = "חיל רגלים (I)",      u_in_d = "חיילים זולים מהמפקדה. יורים אוטומטית על אויבים קרובים.",

    t5_hdr = "פרוטואידים ומשחק רשת",
    t5_sub = "שחק PvP חופשי, 2v2 או שיתוף פעולה ברשת המקומית או אונליין עם קוד חדר בן 6 ספרות.",
    p_hq_n = "פירמידת פיקוד (H)",  p_hq_d = "בסיס הפרוטואידים. מפיק +2M/+1E אוטומטית ומאמן פועלים (W).",
    p_fc_n = "מפעל פרוטואידי (F)", p_fc_d = "מאמן פועלים (W), לוחמים (R) וטנקים (T). עד 5 בתור.",
    p_ex_n = "ביו-מחלץ (E)",       p_ex_d = "מבנה חייזרי שמפיק +6 מינרלים אוטומטית בכל מחזור.",
    p_ec_n = "ליבת אנרגיה (P)",    p_ec_d = "מפיק +5 אנרגיה ו-+2 גז אוטומטית בכל מחזור.",
    p_sp_n = "מגדל שמירה (S)",     p_sp_d = "צריח הגנה אוטומטי נגד קרקע ואוויר שנבנה על ידי פועלים.",
    p_wk_n = "פועל פרוטואידי (W)", p_wk_d = "בונה מבנים (B), מציב מגדלי שמירה (S) ונלחם בנחיל.",
    p_wr_n = "לוחם פרוטואידי (R)", p_wr_d = "חייל חייזרי מהיר לטווח בינוני להתקפות נחיל.",
    p_tk_n = "טנק פרוטואידי (T)",  p_tk_d = "טנק חייזרי כבד עם תותח 50 נזק. מוחץ חומות וביצורים.",
}

--- Translate key `k` with optional string.format arguments, returning visual-ready UTF-8 text.
function M.t(k, ...)
    local tbl = T[M.current] or T.en
    local s = tbl[k] or T.en[k] or k
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, s, ...)
        if ok then s = formatted end
    end
    return s
end

--- Translate and convert to visual order (for Hebrew RTL) ready for love.graphics.print.
function M.tv(k, ...)
    return M.visual(M.t(k, ...))
end

-- In-game HUD dictionary (keyed by trimmed uppercase English string)
local HUD = {
    pt = {
        ["UNIT"] = "UNID", ["BLDG"] = "PRED", ["CTR"] = "CENT", ["MENU"] = "MENU",
        ["HEALTH="] = "VIDA=", ["UNIT #="] = "UNID #=", ["WORKING"] = "TRABALH.",
        ["CARRYING:"] = "LEVANDO:", ["VEHICLES:"] = "VEICULOS:", ["BUILDNGS:"] = "PREDIOS:",
        ["CONNECTED"] = "CONECTADO", ["PANELS:"] = "PAINEIS:", ["POWERING"] = "LIGADO A",
        ["UNIT:"] = "UNID:", ["NOT"] = "NAO", ["CONNECTED!"] = "CONECTADO!",
        ["ARMED"] = "ARMADO", ["--TARGET--"] = "--ALVO--", ["SEARCHING"] = "BUSCANDO",
        ["FOR MINERALS"] = "MINERIOS", ["BROWSE MODE"] = "MODO MAPA",
        ["BUILDER"] = "CONSTRUTOR", ["LIGHT TANK"] = "TANQUE LEVE", ["HEAVY TANK"] = "TANQUE PES.",
        ["SCOUT"] = "BATEDOR", ["SCOUT CAR"] = "BATEDOR", ["INFANTRY"] = "INFANTARIA",
        ["FRIGATE"] = "FRAGATA", ["FIGHTER JET"] = "CACA A JATO", ["FIGHTER"] = "CACA A JATO",
        ["HEADQUARTERS"] = "QUARTEL-GEN.", ["HEADQUARTR"] = "QUARTEL-GEN.",
        ["SMELTER"] = "FUNDICAO", ["GAS REFINERY"] = "REFINARIA GAS",
        ["POWER STATN"] = "USINA ENERG.", ["PWR STATION"] = "USINA ENERG.",
        ["SOLAR PANEL"] = "PAINEL SOLAR", ["FACTORY"] = "FABRICA",
        ["RADAR STATN"] = "RADAR", ["RADAR STAT"] = "RADAR",
        ["MISSILE SILO"] = "SILO MISSEIS", ["PYRAMID"] = "PIRAMIDE QG",
        ["PYRAMID HQ"] = "PIRAMIDE QG", ["PROT FACTORY"] = "FAB. PROTOID",
        ["BIO-EXTRACT"] = "BIO-EXTRATOR", ["ENERGY CORE"] = "NUCLEO ENERG",
        ["PROTOID"] = "PROTOID", ["SENTRY POD"] = "TORRE SENT.",
        ["SENTRY MODE"] = "MODO SENT.", ["ASSAULT MODE"] = "MODO ASSALTO",
        ["BUILD BLDG"] = "CONSTRUIR", ["BULLDOZE"] = "BULLDOZE",
        ["PICKUP ROCK"] = "PEGAR PEDRA", ["DROP OFF"] = "SOLTAR",
        ["BRICK WALL"] = "MURO", ["BRIDGE"] = "PONTE",
        ["AUTO ATTACK"] = "ATAQUE AUTO", ["MANUAL ATTACK"] = "MIRA MANUAL",
        ["SELF DESTRUCT"] = "AUTODESTRUIR", ["BUILD NUKE"] = "CRIAR MISSIL",
        ["LAUNCH NUKE"] = "LANCAR MISSIL", ["ABORT ORDER"] = "CANCELAR",
        ["ABORT QUEUE"] = "LIMPAR FILA", ["CANCEL BUILD"] = "CANCELAR",
        ["MORE BLDGS"] = "MAIS PREDIOS", ["PREV BLDGS"] = "VOLTAR",
        ["METALLIC SCAN"] = "SCAN METAL", ["HYDROSCAN"] = "SCAN AGUA",
        ["THERMAL SCAN"] = "SCAN GAS", ["OSCILLATE"] = "SCAN MINERIO",
        ["KEY:B BLDG MEN"] = "B: PREDIOS", ["KEY:B BLDG MENU"] = "B: PREDIOS",
        ["KEY:Z CLEAR"] = "Z: LIMPAR", ["AUTO HARVEST"] = "AUTO-COLETA",
        ["KEY:D UNLOAD"] = "D: SOLTAR", ["SPACE / R-CLK"] = "ESPACO / DIR.",
        ["REFUNDS QUEUE"] = "DEVOLVE FILA", ["ESC / R-CLICK"] = "ESC / DIR.",
        ["ENTER: PAGE 2"] = "ENTER: PAG 2", ["ENTER: PAGE 1"] = "ENTER: PAG 1",
        ["KEY:A CANCEL"] = "A: CANCELAR", ["KEY:A UNPACK"] = "A: RECOLHER",
        ["KEY:D DETONATE"] = "D: DETONAR",
        ["UNDER ATTACK!"] = "SOB ATAQUE!", ["QUEUE IS FULL!"] = "FILA CHEIA!",
        ["REQ. TO BUILD:"] = "NECESSARIO:", ["MAX UNIT"] = "LIMITE MAX.",
        ["MAX BUILDING"] = "LIMITE MAX.", ["LIMIT REACHED"] = "ATINGIDO",
        ["FACTORY EXIT"] = "SAIDA FABRICA", ["IS BLOCKED!"] = "BLOQUEADA!",
        ["CANNOT MOVE"] = "NAO PODE", ["THIS OBJECT!"] = "MOVER ISSO!",
        ["SOMETHING IS"] = "ALGO ESTA", ["IN THE WAY!"] = "NO CAMINHO!",
        ["CAN'T BULLDOZE"] = "NAO PODE", ["THAT!"] = "QUEBRAR ISSO!",
        ["NO UNITS FOUND"] = "SEM UNIDADES", ["TARGET OUT OF"] = "ALVO FORA DE",
        ["RANGE!"] = "ALCANCE!", ["MUST DROP ITEM"] = "SOLTE O ITEM",
        ["FIRST!"] = "PRIMEIRO!", ["MUST BUILD ON"] = "CONSTRUA EM",
        ["GAS VENTS!"] = "POCO DE GAS!", ["CANNOT BUILD"] = "NAO PODE",
        ["THERE!"] = "CONSTRUIR AI!", ["NOT IN BROWSE"] = "FORA DO MODO",
        ["MODE!"] = "MAPA!", ["PRESS ANY KEY"] = "APERTE QUALQUER TECLA",
        ["RADAR SCAN RESULTS"] = "RESULTADO DO RADAR",
        ["MULTIPLAYER - VICTORY!"] = "MULTIPLAYER - VITORIA!",
        ["MULTIPLAYER - DEFEAT!"] = "MULTIPLAYER - DERROTA!",
        ["GAME OVER - HUMANS WIN!"] = "FIM DE JOGO - HUMANOS VENCEM!",
        ["GAME OVER - PROTOIDS WIN!"] = "FIM DE JOGO - PROTOIDS VENCEM!",
        ["HUMANS"] = "HUMANOS", ["PROTOIDS"] = "PROTOIDS",
        ["BUILDINGS"] = "PREDIOS", ["GROUND UNITS"] = "UNIDADES",
        ["ELAPSED TIME"] = "TEMPO DECORRIDO",
        ["REMAINING RESOURCES:"] = "RECURSOS RESTANTES:",
        ["PRESS -M- TO RETURN TO THE MAIN MENU"] = "APERTE -M- PARA VOLTAR AO MENU",
    },
    ja = {
        ["UNIT"] = "部隊", ["BLDG"] = "建物", ["CTR"] = "中央", ["MENU"] = "ﾒﾆｭｰ",
        ["HEALTH="] = "耐久=", ["UNIT #="] = "番号=", ["WORKING"] = "生産中",
        ["CARRYING:"] = "運搬中:", ["VEHICLES:"] = "車両:", ["BUILDNGS:"] = "建物:",
        ["CONNECTED"] = "接続済", ["PANELS:"] = "パネル:", ["POWERING"] = "給電先",
        ["UNIT:"] = "番号:", ["NOT"] = "未接続", ["CONNECTED!"] = "発電所!",
        ["ARMED"] = "装填済", ["--TARGET--"] = "--目標--", ["SEARCHING"] = "鉱石を",
        ["FOR MINERALS"] = "探索中", ["BROWSE MODE"] = "閲覧モード",
        ["BUILDER"] = "ビルダー", ["LIGHT TANK"] = "軽戦車", ["HEAVY TANK"] = "重戦車",
        ["SCOUT"] = "偵察車", ["SCOUT CAR"] = "偵察車", ["INFANTRY"] = "歩兵",
        ["FRIGATE"] = "フリゲート", ["FIGHTER JET"] = "戦闘機", ["FIGHTER"] = "戦闘機",
        ["HEADQUARTERS"] = "本部", ["HEADQUARTR"] = "本部",
        ["SMELTER"] = "精錬所", ["GAS REFINERY"] = "ガス精製所",
        ["POWER STATN"] = "発電所", ["PWR STATION"] = "発電所",
        ["SOLAR PANEL"] = "ソーラー", ["FACTORY"] = "工場",
        ["RADAR STATN"] = "レーダー", ["RADAR STAT"] = "レーダー",
        ["MISSILE SILO"] = "サイロ", ["PYRAMID"] = "ピラミッド",
        ["PYRAMID HQ"] = "ピラミッド", ["PROT FACTORY"] = "プロト工場",
        ["BIO-EXTRACT"] = "バイオ抽出", ["ENERGY CORE"] = "コア",
        ["PROTOID"] = "プロトイド", ["SENTRY POD"] = "セントリー",
        ["SENTRY MODE"] = "砲台モード", ["ASSAULT MODE"] = "通常形態",
        ["BUILD BLDG"] = "建設", ["BULLDOZE"] = "整地",
        ["PICKUP ROCK"] = "岩を拾う", ["DROP OFF"] = "降ろす",
        ["BRICK WALL"] = "壁を建てる", ["BRIDGE"] = "橋を架ける",
        ["AUTO ATTACK"] = "自動攻撃", ["MANUAL ATTACK"] = "手動照準",
        ["SELF DESTRUCT"] = "自爆", ["BUILD NUKE"] = "核弾頭製造",
        ["LAUNCH NUKE"] = "核発射", ["ABORT ORDER"] = "命令中止",
        ["ABORT QUEUE"] = "生産中止", ["CANCEL BUILD"] = "建設中止",
        ["MORE BLDGS"] = "次のページ", ["PREV BLDGS"] = "前のページ",
        ["METALLIC SCAN"] = "金属探知", ["HYDROSCAN"] = "水脈探知",
        ["THERMAL SCAN"] = "熱源探知", ["OSCILLATE"] = "鉱脈探知",
        ["KEY:B BLDG MEN"] = "B: 建設ﾒﾆｭｰ", ["KEY:B BLDG MENU"] = "B: 建設ﾒﾆｭｰ",
        ["KEY:Z CLEAR"] = "Z: 整地", ["AUTO HARVEST"] = "自動採取",
        ["KEY:D UNLOAD"] = "D: 降ろす", ["SPACE / R-CLK"] = "Space / 右",
        ["REFUNDS QUEUE"] = "予約返金", ["ESC / R-CLICK"] = "ESC / 右",
        ["ENTER: PAGE 2"] = "Enter: 2頁", ["ENTER: PAGE 1"] = "Enter: 1頁",
        ["KEY:A CANCEL"] = "A: 中止", ["KEY:A UNPACK"] = "A: 展開解除",
        ["KEY:D DETONATE"] = "D: 起爆",
        ["UNDER ATTACK!"] = "攻撃を受けている!", ["QUEUE IS FULL!"] = "予約がいっぱい!",
        ["REQ. TO BUILD:"] = "必要資源:", ["MAX UNIT"] = "ユニット上限",
        ["MAX BUILDING"] = "建物上限", ["LIMIT REACHED"] = "に達しました",
        ["FACTORY EXIT"] = "工場の出口が", ["IS BLOCKED!"] = "塞がれています!",
        ["CANNOT MOVE"] = "これは動かせ", ["THIS OBJECT!"] = "ません!",
        ["SOMETHING IS"] = "障害物が", ["IN THE WAY!"] = "あります!",
        ["CAN'T BULLDOZE"] = "整地でき", ["THAT!"] = "ません!",
        ["NO UNITS FOUND"] = "部隊なし", ["TARGET OUT OF"] = "射程外",
        ["RANGE!"] = "です!", ["MUST DROP ITEM"] = "先に荷物を",
        ["FIRST!"] = "降ろして!", ["MUST BUILD ON"] = "ガス噴出口に",
        ["GAS VENTS!"] = "建設して!", ["CANNOT BUILD"] = "ここには建設",
        ["THERE!"] = "できません!", ["NOT IN BROWSE"] = "閲覧モード",
        ["MODE!"] = "専用!", ["PRESS ANY KEY"] = "キーを押してください",
        ["RADAR SCAN RESULTS"] = "レーダースキャン結果",
        ["MULTIPLAYER - VICTORY!"] = "マルチプレイヤー - 勝利!",
        ["MULTIPLAYER - DEFEAT!"] = "マルチプレイヤー - 敗北!",
        ["GAME OVER - HUMANS WIN!"] = "ゲーム終了 - 人類の勝利!",
        ["GAME OVER - PROTOIDS WIN!"] = "ゲーム終了 - プロトイドの勝利!",
        ["HUMANS"] = "人類", ["PROTOIDS"] = "プロトイド",
        ["BUILDINGS"] = "建物", ["GROUND UNITS"] = "地上部隊",
        ["ELAPSED TIME"] = "経過時間",
        ["REMAINING RESOURCES:"] = "残り資源:",
        ["PRESS -M- TO RETURN TO THE MAIN MENU"] = "-M-キーでメインメニューに戻る",
    },
    he = {
        ["UNIT"] = "יחידה", ["BLDG"] = "מבנה", ["CTR"] = "מרכז", ["MENU"] = "תפריט",
        ["HEALTH="] = "חיים=", ["UNIT #="] = "מס'=", ["WORKING"] = "מייצר",
        ["CARRYING:"] = "נושא:", ["VEHICLES:"] = "רכבים:", ["BUILDNGS:"] = "מבנים:",
        ["CONNECTED"] = "מחובר", ["PANELS:"] = "לוחות:", ["POWERING"] = "מזין",
        ["UNIT:"] = "יחידה:", ["NOT"] = "לא", ["CONNECTED!"] = "מחובר!",
        ["ARMED"] = "חמוש", ["--TARGET--"] = "--מטרה--", ["SEARCHING"] = "מחפש",
        ["FOR MINERALS"] = "מינרלים", ["BROWSE MODE"] = "מצב עיון",
        ["BUILDER"] = "בנאי", ["LIGHT TANK"] = "טנק קל", ["HEAVY TANK"] = "טנק כבד",
        ["SCOUT"] = "סיור", ["SCOUT CAR"] = "רכב סיור", ["INFANTRY"] = "רגלים",
        ["FRIGATE"] = "פריגטה", ["FIGHTER JET"] = "מטוס קרב", ["FIGHTER"] = "מטוס קרב",
        ["HEADQUARTERS"] = "מפקדה", ["HEADQUARTR"] = "מפקדה",
        ["SMELTER"] = "כבשן", ["GAS REFINERY"] = "בית זיקוק",
        ["POWER STATN"] = "תחנת כוח", ["PWR STATION"] = "תחנת כוח",
        ["SOLAR PANEL"] = "לוח סולארי", ["FACTORY"] = "מפעל",
        ["RADAR STATN"] = "מכ״ם", ["RADAR STAT"] = "מכ״ם",
        ["MISSILE SILO"] = "משגר טילים", ["PYRAMID"] = "פירמידה",
        ["PYRAMID HQ"] = "פירמידה", ["PROT FACTORY"] = "מפעל פרוט.",
        ["BIO-EXTRACT"] = "ביו-מחלץ", ["ENERGY CORE"] = "ליבת כוח",
        ["PROTOID"] = "פרוטואיד", ["SENTRY POD"] = "מגדל שמירה",
        ["SENTRY MODE"] = "מצב שמירה", ["ASSAULT MODE"] = "מצב תקיפה",
        ["BUILD BLDG"] = "בנה מבנה", ["BULLDOZE"] = "דחפור",
        ["PICKUP ROCK"] = "אסוף אבן", ["DROP OFF"] = "פרוק",
        ["BRICK WALL"] = "חומה", ["BRIDGE"] = "גשר",
        ["AUTO ATTACK"] = "תקיפה אוטו'", ["MANUAL ATTACK"] = "כיוון ידני",
        ["SELF DESTRUCT"] = "השמדה עצמית", ["BUILD NUKE"] = "בנה טיל",
        ["LAUNCH NUKE"] = "שגר טיל", ["ABORT ORDER"] = "בטל פקודה",
        ["ABORT QUEUE"] = "נקה תור", ["CANCEL BUILD"] = "בטל בנייה",
        ["MORE BLDGS"] = "עוד מבנים", ["PREV BLDGS"] = "מבנים קודמים",
        ["METALLIC SCAN"] = "סריקת מתכת", ["HYDROSCAN"] = "סריקת מים",
        ["THERMAL SCAN"] = "סריקת גז", ["OSCILLATE"] = "סריקת מינרל",
        ["KEY:B BLDG MEN"] = "B: תפריט בנייה", ["KEY:B BLDG MENU"] = "B: תפריט בנייה",
        ["KEY:Z CLEAR"] = "Z: פינוי", ["AUTO HARVEST"] = "איסוף אוטו'",
        ["KEY:D UNLOAD"] = "D: פריקה", ["SPACE / R-CLK"] = "רווח / ימני",
        ["REFUNDS QUEUE"] = "החזר תור", ["ESC / R-CLICK"] = "ESC / ימני",
        ["ENTER: PAGE 2"] = "Enter: עמוד 2", ["ENTER: PAGE 1"] = "Enter: עמוד 1",
        ["KEY:A CANCEL"] = "A: ביטול", ["KEY:A UNPACK"] = "A: קיפול",
        ["KEY:D DETONATE"] = "D: פיצוץ",
        ["UNDER ATTACK!"] = "תחת התקפה!", ["QUEUE IS FULL!"] = "התור מלא!",
        ["REQ. TO BUILD:"] = "נדרש לבנייה:", ["MAX UNIT"] = "מגבלת יחידות",
        ["MAX BUILDING"] = "מגבלת מבנים", ["LIMIT REACHED"] = "הושגה",
        ["FACTORY EXIT"] = "יציאת המפעל", ["IS BLOCKED!"] = "חסומה!",
        ["CANNOT MOVE"] = "לא ניתן להזיז", ["THIS OBJECT!"] = "עצם זה!",
        ["SOMETHING IS"] = "משהו חוסם", ["IN THE WAY!"] = "את הדרך!",
        ["CAN'T BULLDOZE"] = "לא ניתן לפנות", ["THAT!"] = "את זה!",
        ["NO UNITS FOUND"] = "אין יחידות", ["TARGET OUT OF"] = "המטרה מחוץ",
        ["RANGE!"] = "לטווח!", ["MUST DROP ITEM"] = "פרוק מטען",
        ["FIRST!"] = "קודם!", ["MUST BUILD ON"] = "בנה על פתח",
        ["GAS VENTS!"] = "גז בלבד!", ["CANNOT BUILD"] = "לא ניתן לבנות",
        ["THERE!"] = "שם!", ["NOT IN BROWSE"] = "רק במצב",
        ["MODE!"] = "עיון!", ["PRESS ANY KEY"] = "לחץ על מקש כלשהו",
        ["RADAR SCAN RESULTS"] = "תוצאות סריקת מכ״ם",
        ["MULTIPLAYER - VICTORY!"] = "מרובה משתתפים - ניצחון!",
        ["MULTIPLAYER - DEFEAT!"] = "מרובה משתתפים - תבוסה!",
        ["GAME OVER - HUMANS WIN!"] = "סיום משחק - בני האדם ניצחו!",
        ["GAME OVER - PROTOIDS WIN!"] = "סיום משחק - הפרוטואידים ניצחו!",
        ["HUMANS"] = "בני אדם", ["PROTOIDS"] = "פרוטואידים",
        ["BUILDINGS"] = "מבנים", ["GROUND UNITS"] = "יחידות קרקע",
        ["ELAPSED TIME"] = "זמן משחק",
        ["REMAINING RESOURCES:"] = "משאבים שנותרו:",
        ["PRESS -M- TO RETURN TO THE MAIN MENU"] = "לחץ -M- לחזרה לתפריט הראשי",
    },
}

--- Translate an in-game HUD string (from FONT.VGA calls) if a non-English language is active.
function M.translate_hud(str)
    if M.current == "en" or not str or #str == 0 then return str end
    local tbl = HUD[M.current]
    if not tbl then return str end
    local trimmed = str:gsub("^%s+", ""):gsub("%s+$", ""):upper()
    if tbl[trimmed] then return tbl[trimmed] end

    -- Dynamic resource / queue formats
    local qn = trimmed:match("^WORK %+(%d+)Q$")
    if qn then
        if M.current == "pt" then return "PROD +" .. qn
        elseif M.current == "ja" then return "生産 +" .. qn
        elseif M.current == "he" then return "ייצור +" .. qn end
    end
    local m1, g1 = trimmed:match("^MIN:(%d+) GAS:(%d+)$")
    if m1 then
        if M.current == "pt" then return "MIN:" .. m1 .. " GAS:" .. g1
        elseif M.current == "ja" then return "鉱石:" .. m1 .. " ガス:" .. g1
        elseif M.current == "he" then return "מינ:" .. m1 .. " גז:" .. g1 end
    end
    local e1 = trimmed:match("^ENERGY:(%d+)$")
    if e1 then
        if M.current == "pt" then return "ENERGIA:" .. e1
        elseif M.current == "ja" then return "電力:" .. e1
        elseif M.current == "he" then return "אנרגיה:" .. e1 end
    end
    local mn = trimmed:match("^MINERALS:(%d+)$")
    if mn then
        if M.current == "pt" then return "MINERIOS:" .. mn
        elseif M.current == "ja" then return "鉱石:" .. mn
        elseif M.current == "he" then return "מינרלים:" .. mn end
    end
    local gn = trimmed:match("^GAS:(%d+)$")
    if gn then
        if M.current == "pt" then return "GAS:" .. gn
        elseif M.current == "ja" then return "ガス:" .. gn
        elseif M.current == "he" then return "גז:" .. gn end
    end
    return str
end

return M
