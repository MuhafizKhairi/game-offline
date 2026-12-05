-- =============================================================================
-- ArenaAndPvpHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_5 / Plan 13 : Arena, Revenge Log (Enemy), High Arena, Camp Race (turnamen
--                     antar-akun 4 faksi x 8 besar = 32 peserta) + Watch Replay + Bet
--
-- ARENA (ArenaData / ArenaView asli)
--   Klasemen per server = serverData.arena.ladder (array UID, persist). Isi awal:
--   1.000 bot (botIndex 1 = terkuat) lalu Akun User ditambahkan di bawah saat pertama
--   kali muncul. BOT_OFF -> bot disembunyikan dari tampilan (peringkat dihitung ulang).
--     C2S_GetArenaInfo         -> 18 awan: Top 3 + sekitar peringkat User (termasuk diri)
--     C2S_ChallengeArena{rank,num} num 1 = tantang (battle report), num 5 = Sapu Bersih 5x
--     C2S_GetArenaTopInfo      -> Top 100 klasemen ASLI (menimpa versi CP di RankHandler)
--     C2S_GetArenaRankReward   -> hadiah First Rank / Rank Break (arena_reward type 3)
--     C2S_GetArenaDailyReward  -> hadiah peringkat harian (arena_reward type 1, 7 hari)
--     C2S_BuyCommonCount{10001}-> beli +5 tiket (maks 4x/hari)
--     C2S_CommonGetReport{1|2|5} -> log bertahan / menyerang / revenge
--     C2S_GetBattleReport{id}  -> Watch Replay (report dibangun ulang dari spec di save)
--   Lawan = Akun User lain di server yang sama (formasi real-time lewat
--   RankHandler.getProfile) + bot. 1 akun saja -> semua lawan bot.
--
-- BOT MENYERANG PERTAHANAN (Battle Log / Revenge Log)
--   Tiap 4 jam (jam server, ikut NEXTDAY) & tiap ganti hari: 1-3 bot dari peringkat
--   di bawah User menyerang. ~55% Defense Success, sisanya bot menang tipis dan
--   bertukar peringkat (selisih <= 15). Bot pemenang masuk Daftar Musuh (Friend ->
--   tab Musuh, FUNC_ENEMY_REVENGE_LOG) + log revenge (report_type 5).
--   C2S_EnemyBattle (Serang Balik) -> DIJAMIN 100% MENANG (forceFight), peringkat
--   direbut kembali bila musuh berada di atas User, + hadiah.
--
-- HIGH ARENA: skor ELO sederhana (high_arena_rank min/max/base_win/base_lose),
--   lawan = akun User lain + bot (skor bot deterministik), riwayat & papan lokal/cross.
--
-- CAMP RACE (jadwal asli pvppro_parameter: hari 1|4, buka 21:00):
--   < 21:00                    STATE_PRE_OPEN  (C2S_CampRaceSignUp)
--   21:00 .. 21:00+20m+3x60s   STATE_PLAY_OFF  (babak 8->4->2->1 tiap 60 detik setelah 21:20)
--   sesudahnya s.d. hari lomba berikutnya : STATE_FINISH (bagan & replay tetap bisa ditonton)
--   Peserta per faksi: SEMUA Akun User faksi tsb (CP > 0, maks 8) + bot terkuat faksi tsb.
--   Bet (C2S_CampRaceBet) 30 jade sebelum babak 1 selesai, juara tebakan benar -> 300 jade.
--
-- Belum dicakup (fallback senyap Router): Peak PvP (41xxx), Single Race (325xx), PvpAll.
-- =============================================================================

local ArenaAndPvpHandler = {}
local AH = ArenaAndPvpHandler

local Builder = require("app.offline.OfflineBattleBuilder")
local Inv = require("app.offline.OfflineInventory")
local Engine = require("app.offline.OfflineBotEngine")

AH.FREE_COUNT        = 10      -- function_cost 10001 free_count
AH.BUY_ADD           = 5       -- function_cost 10001 buy_add_count
AH.BUY_LIMIT         = 4       -- ArenaConst.MAX_ATTACK_BUY_NUM
AH.CLOUDS            = 18      -- ArenaConst.CLOUD_NUMS
AH.TOP_N             = 100
AH.LOG_MAX           = 10      -- PopupArenaReport.MAX_REPORT_SIZE
AH.ENEMY_MAX         = 20
AH.REVENGE_PER_DAY   = 10
AH.SIM_INTERVAL      = 4 * 3600
AH.SIM_MAX_EVENTS    = 3
AH.SIM_RANK_SPAN     = 15
AH.SIM_DEFENSE_RATE  = 0.55
AH.REPLAY_CAP        = 100
AH.RES_PRESTIGE      = 9       -- DataConst.RES_ARENA (神将币)
AH.VIP_FUNC_ARENA    = 10001   -- DataConst.VIP_FUNC_TYPE_ARENA_TIMES
AH.RANK_TYPE_DAILY   = 1
AH.RANK_TYPE_BREAK   = 3       -- ArenaConst.RANK_BREAK_AWARD
AH.HONOR_TITLE_ARENA = 1       -- honor_title id 1 (img_title01)

local function log(fmt, ...)
    print("[ArenaAndPvpHandler] " .. string.format(fmt, ...))
end

local function safeRequire(name)
    local ok, m = pcall(require, name)
    if ok then
        return m
    end
    return nil
end

local function OK() return MessageErrorConst.RET_OK end
local function ERR() return MessageErrorConst.RET_ERROR end

local function DBC() return require("app.offline.OfflineDB") end
local function RH() return require("app.offline.handlers.RankHandler") end

local function now(sid)
    return G_OfflineDB:getServerTime(sid)
end

local function today(sid)
    return G_OfflineDB:getServerDay(sid)
end

local function modOf(acc, name)
    acc.modules = acc.modules or {}
    if type(acc.modules[name]) ~= "table" then
        acc.modules[name] = {}
    end
    return acc.modules[name]
end

local function accName(acc)
    if acc.name and acc.name ~= "" then
        return acc.name
    end
    return "Slot #" .. tostring(acc.slot)
end

-- nama guild (Plan 14) - aman bila GuildHandler belum ada
local function guildNameOf(sid, uid)
    local GH = safeRequire("app.offline.handlers.GuildHandler")
    if GH and GH.getGuildNameOf then
        local ok, name = pcall(GH.getGuildNameOf, sid, uid)
        if ok and type(name) == "string" then
            return name
        end
    end
    return ""
end

-- angka acak deterministik [0,1)
local function rnd(seed, salt)
    return Engine.rand(math.floor(seed or 0), salt or 0)
end

-- -----------------------------------------------------------------------------
-- Replay: spec battle disimpan ringkas di save, report dibangun ulang saat ditonton
-- -----------------------------------------------------------------------------
local function packTeam(t, scale)
    local units = {}
    for i, u in ipairs(t.units or {}) do
        units[i] = {b = u.base_id or 0, m = u.monster_id or 0, l = u.level or 1, r = u.rank_lv or 0,
                    s = u.star or 0, p = math.max(math.floor((u.power or 1) * (scale or 1)), 1), o = u.pos or 4,
                    k = u.is_leader and 1 or 0}
    end
    return {n = t.name or "", b = t.base_id or 0, p = t.power or 0, f = t.officer_level or 0,
            id = t.uid or 0, uu = t.is_user and 1 or 0, u = units}
end

local function unpackTeam(p)
    local units = {}
    for i, u in ipairs(p.u or {}) do
        units[i] = {base_id = u.b, monster_id = u.m or 0, level = u.l, rank_lv = u.r, star = u.s, limit_lv = 0,
                    power = u.p, pos = u.o, is_leader = u.k == 1}
    end
    return {name = p.n or "", base_id = p.b or 0, power = p.p or 0, officer_level = p.f or 0,
            uid = p.id or 0, is_user = p.uu == 1, units = units}
end

local function scaledTeam(t, f)
    if f == 1 then
        return t
    end
    local c = {name = t.name, base_id = t.base_id, power = t.power, officer_level = t.officer_level,
               is_user = t.is_user, uid = t.uid, units = {}}
    for i, u in ipairs(t.units) do
        local cu = {}
        for k, v in pairs(u) do
            cu[k] = v
        end
        cu.power = math.max(math.floor((u.power or 1) * f), 1)
        c.units[i] = cu
    end
    return c
end

local function replayStore(sid)
    local data = G_OfflineDB:getServerData(sid)
    data.pvp_replays = data.pvp_replays or {order = {}, specs = {}}
    data.pvp_replays.order = data.pvp_replays.order or {}
    data.pvp_replays.specs = data.pvp_replays.specs or {}
    return data.pvp_replays
end

-- Battle PvP + simpan spec. wantWin: nil = alami, true/false = paksa hasil (sisi lawan
-- dilemahkan bertahap; CP yang ditampilkan tetap asli). return reportId, result
function AH.pvpFight(sid, attacker, defender, opts)
    opts = opts or {}
    local seed = opts.seed or (math.floor(now(sid)) % 1000000 * 37 + math.random(1, 9999))
    local factors = {1}
    if opts.want_win ~= nil then
        local f = 1
        for _ = 1, 40 do
            f = f * 0.6
            table.insert(factors, f)
        end
    end
    local report, result, fa, fd
    for _, f in ipairs(factors) do
        fa, fd = 1, 1
        if opts.want_win == true then
            fd = f
        elseif opts.want_win == false then
            fa = f
        end
        report, result = Builder.fight({attacker = scaledTeam(attacker, fa), defender = scaledTeam(defender, fd),
                                        seed = seed, pk_type = Builder.PK_PVP,
                                        attack_level = opts.attack_level, defense_level = opts.defense_level})
        if opts.want_win == nil or result.is_win == opts.want_win then
            break
        end
    end
    local id = Builder.storeReport(report)
    local store = replayStore(sid)
    store.specs[tostring(id)] = {seed = seed, a = packTeam(attacker, fa), d = packTeam(defender, fd),
                                 al = opts.attack_level or 0, dl = opts.defense_level or 0}
    table.insert(store.order, id)
    while #store.order > AH.REPLAY_CAP do
        local old = table.remove(store.order, 1)
        store.specs[tostring(old)] = nil
    end
    G_OfflineDB:markServerDirty(sid)
    return id, result
end

-- Report dari cache RAM, atau dibangun ulang dari spec (setelah game dibuka ulang)
function AH.ensureReport(sid, reportId)
    reportId = tonumber(reportId) or 0
    if Builder.getReport(reportId) then
        return true
    end
    local spec = replayStore(sid).specs[tostring(reportId)]
    if not spec then
        return false
    end
    local report = Builder.fight({attacker = unpackTeam(spec.a), defender = unpackTeam(spec.d), seed = spec.seed,
                                  pk_type = Builder.PK_PVP, attack_level = spec.al, defense_level = spec.dl})
    Builder.storeReportAs(reportId, report)
    return true
end

-- -----------------------------------------------------------------------------
-- Profil peserta (User / bot) -> tim battle & pesan
-- -----------------------------------------------------------------------------
local function profileOf(uid)
    return RH().getProfile(uid)
end

local function teamOf(uid)
    local p = profileOf(uid)
    if not p then
        return nil, nil
    end
    if p.kind == "user" and p.acc then
        return Builder.makeUserTeam(p.acc), p
    end
    return Builder.makeProfileTeam(p), p
end

local function simpleHeroes(p)
    local list = {}
    for _, h in ipairs(p and p.heroes or {}) do
        table.insert(list, {hero_id = h.base_id, rank_lv = h.rank_lv or 0, star_level = h.star_level or 0})
    end
    return list
end

-- -----------------------------------------------------------------------------
-- Klasemen Arena
-- -----------------------------------------------------------------------------
-- Klasemen SPARSE (aturan 0 KB bot): bot ke-i default di peringkat i, hanya entitas
-- yang posisinya berbeda dari default yang disimpan -> serverData.arena.pos["uid"] = rank.
-- Akun User selalu tercatat (peringkat awal = botCount + urutan bergabung).
local function arenaServer(sid)
    local data = G_OfflineDB:getServerData(sid)
    if not data then
        return nil
    end
    data.arena = data.arena or {}
    local ar = data.arena
    ar.pos = ar.pos or {}
    if ar.n == nil then
        ar.n = Engine.getBotCount(sid)
        ar.total = ar.n
    end
    return ar
end

local function rankIn(ar, uid)
    local p = ar.pos[tostring(uid)]
    if p then
        return p
    end
    local kind, _, idx = DBC().parseUid(uid)
    if kind == "bot" and idx <= ar.n then
        return idx
    end
    return 0
end

local function setRank(ar, uid, rank)
    local kind, _, idx = DBC().parseUid(uid)
    if kind == "bot" and idx == rank then
        ar.pos[tostring(uid)] = nil   -- kembali ke posisi default -> tidak disimpan
    else
        ar.pos[tostring(uid)] = rank
    end
end

-- Susun daftar lengkap (array uid per peringkat) dari data sparse
local function fullLadder(sid, ar)
    local Cls = DBC()
    local inv = {}
    for key, rank in pairs(ar.pos) do
        inv[rank] = tonumber(key)
    end
    local list = {}
    for rk = 1, ar.total do
        local uid = inv[rk]
        if not uid and rk <= ar.n then
            uid = Cls.makeBotUid(sid, rk)
        end
        list[rk] = uid or 0
    end
    return list
end

-- Pastikan semua akun tercatat (akun baru di bawah, akun terhapus -> lubangnya diisi
-- penghuni peringkat terakhir). return array uid per peringkat
function AH.ensureLadder(sid)
    local ar = arenaServer(sid)
    if not ar then
        return {}
    end
    local Cls = DBC()
    local accounts = G_OfflineDB:getAccounts(sid)
    local changed = false
    -- akun terhapus (dikumpulkan dulu: tabel tidak diubah selama pairs)
    local removed = {}
    for key in pairs(ar.pos) do
        local uid = tonumber(key)
        local kind, s, idx = Cls.parseUid(uid)
        if kind == "user" and (s ~= sid or accounts[tostring(idx)] == nil) then
            table.insert(removed, key)
        end
    end
    for _, key in ipairs(removed) do
        local uid = tonumber(key)
        do
            local hole = ar.pos[key]
            local list = fullLadder(sid, ar)
            local lastUid = list[ar.total]
            ar.pos[key] = nil
            if lastUid and lastUid ~= uid and lastUid ~= 0 then
                setRank(ar, lastUid, hole)
            end
            ar.total = ar.total - 1
            changed = true
        end
    end
    -- akun baru
    local newcomers = {}
    for _, acc in pairs(accounts) do
        if not ar.pos[tostring(acc.uid)] then
            table.insert(newcomers, acc)
        end
    end
    table.sort(newcomers, function(a, b) return a.slot < b.slot end)
    for _, acc in ipairs(newcomers) do
        ar.total = ar.total + 1
        ar.pos[tostring(acc.uid)] = ar.total
        changed = true
    end
    if changed then
        G_OfflineDB:markServerDirty(sid)
        ar.ver = (ar.ver or 0) + 1
    end
    return fullLadder(sid, ar), ar
end

-- Tampilan klasemen (BOT_OFF menyembunyikan bot). return list uid, map uid->rank
local _viewCache = {}

function AH.view(sid)
    local showBots = Engine.isBotVisible()
    local ar = arenaServer(sid)
    -- cache: valid selama versi klasemen, jumlah akun & BOT_ON/OFF tidak berubah
    local c = _viewCache[sid]
    if ar and c and c.ver == (ar.ver or 0) and c.bots == showBots and c.data == G_OfflineDB:getServerData(sid)
        and c.accounts == G_OfflineDB:getAccountCount(sid) then
        return c.list, c.rankOf
    end
    local ladder = AH.ensureLadder(sid)
    local list, rankOf = {}, {}
    local Cls = DBC()
    for _, uid in ipairs(ladder) do
        if showBots or Cls.isUserUid(uid) then
            table.insert(list, uid)
            rankOf[uid] = #list
        end
    end
    if ar then
        _viewCache[sid] = {ver = ar.ver or 0, bots = showBots, data = G_OfflineDB:getServerData(sid),
                           accounts = G_OfflineDB:getAccountCount(sid), list = list, rankOf = rankOf}
    end
    return list, rankOf
end

function AH.getRank(sid, uid)
    local _, rankOf = AH.view(sid)
    return rankOf[uid] or 0
end

local function swapLadder(sid, uidA, uidB)
    AH.ensureLadder(sid)
    local ar = arenaServer(sid)
    local ra, rb = rankIn(ar, uidA), rankIn(ar, uidB)
    if ra > 0 and rb > 0 and ra ~= rb then
        setRank(ar, uidA, rb)
        setRank(ar, uidB, ra)
        ar.ver = (ar.ver or 0) + 1
        G_OfflineDB:markServerDirty(sid)
        return true
    end
    return false
end

-- -----------------------------------------------------------------------------
-- State Arena per akun
-- -----------------------------------------------------------------------------
local function rankRewardRow(rank, rtype)
    local cfg = safeRequire("app.config.arena_reward")
    if not cfg or rank <= 0 then
        return nil
    end
    local best = nil
    for i = 1, cfg.length() do
        local row = cfg.indexOf(i)
        if row.type == rtype and rank <= row.rank_min and (best == nil or row.rank_min < best.rank_min) then
            best = row
        end
    end
    return best
end

local function rowAwards(row)
    local list = {}
    for j = 1, 3 do
        local t, v, s = row["award_type_" .. j], row["award_value_" .. j], row["award_size_" .. j]
        if (t or 0) > 0 and (v or 0) > 0 and (s or 0) > 0 then
            table.insert(list, {type = t, value = v, size = s})
        end
    end
    return list
end

function AH.state(acc)
    local a = modOf(acc, "arena")
    local sid = acc.server_id
    a.atk = a.atk or {}
    a.def = a.def or {}
    a.enemies = a.enemies or {}
    a.enemy_reports = a.enemy_reports or {}
    a.reward_ids = a.reward_ids or {}
    a.reward_ranks = a.reward_ranks or {}
    a.max_rank = a.max_rank or 0
    local d = today(sid)
    if a.day ~= d then
        -- hadiah peringkat harian untuk hari yang lewat (maks 7 entri)
        if a.day and a.day > 0 then
            local rank = AH.getRank(sid, acc.uid)
            local passed = math.min(math.max(d - a.day, 1), 7)
            local Mail = safeRequire("app.offline.OfflineMail")
            for _ = 1, passed do
                if rank > 0 then
                    local row = rankRewardRow(rank, AH.RANK_TYPE_DAILY)
                    if Mail and row then
                        -- Plan 15: hadiah peringkat harian lewat Kotak Surat (template mail 2, #rank#)
                        Mail.send(acc, {mid = Mail.MID_ARENA, params = {rank = rank}, awards = rowAwards(row)})
                    else
                        table.insert(a.reward_ranks, rank)
                    end
                end
            end
            -- Gelar Kehormatan (honor_title) untuk Juara Arena #1
            if Mail and rank == 1 and not (acc.modules.titles and acc.modules.titles[tostring(AH.HONOR_TITLE_ARENA)]) then
                Mail.send(acc, {title = "Gelar Kehormatan", content = "Juara Arena #1 - gelar kehormatan untukmu!",
                                awards = {{type = Mail.TYPE_TITLE, value = AH.HONOR_TITLE_ARENA, size = 1}}})
            end
            while #a.reward_ranks > 7 do
                table.remove(a.reward_ranks, 1)
            end
            a.reward_time = now(sid)
            a.new_day = true
        end
        a.day = d
        a.count = AH.FREE_COUNT
        a.buy = 0
        a.revenge_left = AH.REVENGE_PER_DAY
    end
    a.count = a.count or AH.FREE_COUNT
    a.buy = a.buy or 0
    a.revenge_left = a.revenge_left or AH.REVENGE_PER_DAY
    a.reward_time = a.reward_time or 0
    return a
end

local function updateMaxRank(acc, a, rank)
    if rank > 0 and (a.max_rank == 0 or rank < a.max_rank) then
        a.max_rank = rank
        return true
    end
    return false
end

local function pushLog(list, entry)
    table.insert(list, 1, entry)
    while #list > AH.LOG_MAX do
        table.remove(list)
    end
end

local function makeReportEntry(p, reportId, changeRank, num, battleNum, winCnt, t)
    return {
        change_rank = math.max(changeRank or 0, 0),
        report_id = reportId or 0,
        base_id = p and p.base_id or 0,
        level = p and p.level or 1,
        fight_time = t,
        name = p and p.name or "",
        uid = p and p.uid or 0,
        num = num or 1,
        battle_num = battleNum or 1,
        win_cnt = winCnt or 0,
        officer_level = p and p.officer_level or 0,
        power = p and p.power or 0,
        hero_ids = {},
        heros = simpleHeroes(p),
    }
end

local function addEnemy(acc, p, t)
    local a = AH.state(acc)
    local key = tostring(p.uid)
    local e = a.enemies[key] or {uid = p.uid, value = 0}
    e.time = t
    e.value = (e.value or 0) + 1
    a.enemies[key] = e
    -- buang musuh tertua bila melebihi batas
    local n, oldestKey, oldestTime = 0, nil, nil
    for k, v in pairs(a.enemies) do
        n = n + 1
        if not oldestTime or (v.time or 0) < oldestTime then
            oldestKey, oldestTime = k, v.time or 0
        end
    end
    if n > AH.ENEMY_MAX and oldestKey then
        a.enemies[oldestKey] = nil
    end
end

local function addEnemyReport(acc, p, userWon, t)
    local a = AH.state(acc)
    table.insert(a.enemy_reports, 1, {fight_time = t, tar_uid = p.uid, name = p.name or "", win_type = userWon == true,
                                      grap_value = 0, officer_level = p.officer_level or 0})
    while #a.enemy_reports > AH.LOG_MAX do
        table.remove(a.enemy_reports)
    end
end

-- -----------------------------------------------------------------------------
-- Simulasi bot menyerang pertahanan Arena User
-- -----------------------------------------------------------------------------
function AH.simulateDefense(r, acc, force)
    local sid = acc.server_id
    if Engine.getBotCount(sid) <= 0 or not Engine.isBotVisible() then
        return 0
    end
    local a = AH.state(acc)
    local t = now(sid)
    if not a.sim_time or a.sim_time <= 0 then
        a.sim_time = t
        if not force then
            return 0
        end
    end
    local events = math.floor((t - a.sim_time) / AH.SIM_INTERVAL)
    if a.new_day then
        events = math.max(events, 1 + math.floor(rnd(acc.uid + t, 3) * AH.SIM_MAX_EVENTS))
        a.new_day = nil
    end
    if force then
        events = math.max(events, force == true and 1 or force)
    end
    events = math.min(events, AH.SIM_MAX_EVENTS)
    if events <= 0 then
        return 0
    end
    a.sim_time = t
    local Cls = DBC()
    local done = 0
    for e = 1, events do
        local list, rankOf = AH.view(sid)
        local myRank = rankOf[acc.uid] or 0
        local total = #list
        if myRank <= 0 or myRank >= total then
            break
        end
        a.sim_seq = (a.sim_seq or 0) + 1
        local seed = acc.uid * 31 + math.floor(t / 60) + e * 977 + a.sim_seq * 7919
        local span = math.min(AH.SIM_RANK_SPAN, total - myRank)
        local botUid = nil
        for try = 0, span do
            local rk = myRank + 1 + ((math.floor(rnd(seed, 5) * span) + try) % span)
            local uid = list[rk]
            if uid and Cls.isBotUid(uid) then
                botUid = uid
                break
            end
        end
        if not botUid then
            break
        end
        local botRank = rankOf[botUid]
        local defenseWin = rnd(seed, 9) < AH.SIM_DEFENSE_RATE
        local botTeam, botProfile = teamOf(botUid)
        if botTeam then
            local userTeam = Builder.makeUserTeam(acc)
            local reportId = AH.pvpFight(sid, botTeam, userTeam, {want_win = not defenseWin, seed = seed,
                                                                  attack_level = botProfile.level,
                                                                  defense_level = acc.role.level or 1})
            local ft = t - (events - e) * 60
            local change = 0
            if not defenseWin then
                swapLadder(sid, botUid, acc.uid)
                change = botRank - myRank
                addEnemy(acc, botProfile, ft)
                addEnemyReport(acc, botProfile, false, ft)
            end
            pushLog(a.def, makeReportEntry(botProfile, reportId, change, 1, 1, defenseWin and 1 or 0, ft))
            done = done + 1
            log("bot %d menyerang uid %d: %s", botUid, acc.uid, defenseWin and "Defense Success" or ("kalah, turun " .. change))
        end
    end
    if done > 0 then
        G_OfflineDB:markServerDirty(sid)
        if r and MessageIDConst.ID_S2C_EnemyRespond then
            r:push(MessageIDConst.ID_S2C_EnemyRespond, {}, {silent = true})
        end
    end
    return done
end

-- -----------------------------------------------------------------------------
-- Pesan Arena
-- -----------------------------------------------------------------------------
function AH.buildChallengeUser(sid, uid, rank)
    local p = profileOf(uid)
    if not p then
        return nil
    end
    return {
        user_id = uid,
        rank = rank,
        name = p.name or "",
        base_id = p.base_id or 0,
        power = p.power or 0,
        avatar_base_id = 0,
        heros = simpleHeroes(p),
        officer_level = p.officer_level or 0,
        guild_name = guildNameOf(sid, uid),
        title = p.title or 0,                 -- Batch 7 / Plan 21: Title & Head Frame asli
        head_frame_id = p.head_frame_id or 0,
        guild_flag = 0,
        level = p.level or 1,
        is_robot = false,
        avatar_skin_id = 0,
    }
end

-- 18 peringkat: Top 3 + di sekitar User (12 di atas dengan jarak, diri, 2 di bawah)
function AH.challengeRanks(myRank, total)
    local set, list = {}, {}
    local function add(rk)
        if rk >= 1 and rk <= total and not set[rk] then
            set[rk] = true
            table.insert(list, rk)
        end
    end
    if total <= 0 then
        return list
    end
    if myRank <= AH.CLOUDS then
        for rk = 1, math.min(AH.CLOUDS, total) do
            add(rk)
        end
        return list
    end
    add(1); add(2); add(3)
    add(myRank)
    add(myRank + 1)
    add(myRank + 2)
    -- sisa awan diisi lawan di atas User dengan jarak yang melebar sesuai peringkat
    local step = (myRank <= 100 and 1) or (myRank <= 500 and 3) or (myRank <= 2000 and 8) or 20
    local k = 1
    while #list < AH.CLOUDS and myRank - k * step > 3 do
        add(myRank - k * step)
        k = k + 1
    end
    k = myRank - 1
    while #list < AH.CLOUDS and k > 3 do   -- jarak terlalu lebar: isi rapat
        add(k)
        k = k - 1
    end
    table.sort(list)
    return list
end

local function arenaInfoMessage(acc)
    local sid = acc.server_id
    local a = AH.state(acc)
    local list, rankOf = AH.view(sid)
    local myRank = rankOf[acc.uid] or 0
    updateMaxRank(acc, a, myRank)
    local challenge = {}
    for _, rk in ipairs(AH.challengeRanks(myRank, #list)) do
        local u = AH.buildChallengeUser(sid, list[rk], rk)
        if u then
            table.insert(challenge, u)
        end
    end
    return {
        ret = OK(),
        user_id = acc.uid,
        rank = myRank,
        arena_cnt = a.count,
        buy_arena_cnt = a.buy,
        to_challenge_list = challenge,
        max_rank = a.max_rank,
        first_battle = a.fought and 0 or 1,
        reward_ranks = a.reward_ranks,
        daily_reward_time = a.reward_time,
        rank_reward_ids = a.reward_ids,
    }
end

local function rankRewardClientMessage(acc)
    local a = AH.state(acc)
    return {
        ret = OK(),
        max_rank = a.max_rank,
        reward_id = a.reward_ids,
        arena_cnt = a.count,
        last_rank_time = a.reward_time,
        ranks = a.reward_ranks,
        last_get_rank_reward_time = a.claim_time or 0,
    }
end

local function onGetArenaInfo(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    AH.simulateDefense(r, acc)
    r:reply(id, arenaInfoMessage(acc))
end

local function fightAwards(acc, win)
    local lv = acc.role.level or 1
    if win then
        return {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 2000 + 20 * lv},
                {type = Inv.TYPE_RESOURCE, value = AH.RES_PRESTIGE, size = 30}}
    end
    return {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 1000 + 10 * lv},
            {type = Inv.TYPE_RESOURCE, value = AH.RES_PRESTIGE, size = 10}}
end

local function bumpDaily(acc, key, n)
    local ds = modOf(acc, "daily_stats")
    local d = today(acc.server_id)
    if ds.day ~= d then
        for k in pairs(ds) do
            ds[k] = nil
        end
        ds.day = d
    end
    ds[key] = (ds[key] or 0) + (n or 1)
end
AH.bumpDaily = bumpDaily

-- inti tantang (dipakai C2S_ChallengeArena). return reply atau nil, errCode
function AH.challenge(r, acc, targetRank, num)
    local sid = acc.server_id
    local a = AH.state(acc)
    local list, rankOf = AH.view(sid)
    local myRank = rankOf[acc.uid] or 0
    local targetUid = list[targetRank]
    if not targetUid or targetUid == acc.uid then
        return nil
    end
    if targetRank <= 3 and myRank > 20 then
        return nil
    end
    -- PLAN FIX 19: Gunakan kuota harian + subsidi Chase (FUN_ID_ARENA = 11)
    local okCH, CH = pcall(require, "app.offline.handlers.ChaseHandler")
    local chaseLeft = (okCH and CH and CH.getFuncCount) and CH.getFuncCount(acc, 11) or 0
    local dailyLeft = math.max(math.floor(tonumber(a.count) or 0), 0)
    local totalAvail = dailyLeft + chaseLeft
    if totalAvail <= 0 then
        return nil
    end
    local fights = (num == 1) and 1 or math.min(5, totalAvail)
    local attackerTeam = Builder.makeUserTeam(acc)
    local defenderTeam, p = teamOf(targetUid)
    if not defenderTeam then
        return nil
    end
    local op = Inv.newOp(acc)
    local arenaFight = {}
    local oldRank, wins, lastReport = myRank, 0, 0
    local usedChase = 0
    local t = now(sid)
    for i = 1, fights do
        local reportId, result = AH.pvpFight(sid, attackerTeam, defenderTeam, {
            seed = acc.uid + math.floor(t) + i * 7919, attack_level = acc.role.level or 1, defense_level = p.level})
        lastReport = reportId
        if (tonumber(a.count) or 0) > 0 then
            a.count = a.count - 1
        else
            usedChase = usedChase + 1
        end
        a.fought = true
        local awards = fightAwards(acc, result.is_win)
        Inv.addAwards(acc, op, awards)
        local before = AH.getRank(sid, acc.uid)
        if result.is_win then
            wins = wins + 1
            local tr = AH.getRank(sid, targetUid)
            if tr > 0 and tr < before then
                swapLadder(sid, targetUid, acc.uid)
            end
        end
        local after = AH.getRank(sid, acc.uid)
        local entry = {rewards = awards, add_rewards = {}, result = result.is_win}
        if num == 1 then
            entry.battle_report = reportId
            entry.old_rank = before
            entry.new_rank = after
        end
        table.insert(arenaFight, entry)
        -- defender Akun User lain: catat di log bertahannya (+ musuh bila kalah)
        if p.kind == "user" and p.acc then
            local da = AH.state(p.acc)
            local me = profileOf(acc.uid)
            pushLog(da.def, makeReportEntry(me, reportId, result.is_win and (after < before and before - after or 0) or 0,
                                            1, 1, result.is_win and 0 or 1, t))
            if result.is_win then
                addEnemy(p.acc, me, t)
                addEnemyReport(p.acc, me, false, t)
            end
        end
    end
    if usedChase > 0 and okCH and CH and CH.consumeFuncCount then
        CH.consumeFuncCount(r, acc, 11, usedChase)
    end
    local newRank = AH.getRank(sid, acc.uid)
    local improved = updateMaxRank(acc, a, newRank)
    pushLog(a.atk, makeReportEntry(p, lastReport, oldRank > newRank and (oldRank - newRank) or 0, num, fights, wins, t))
    bumpDaily(acc, "arena", fights)
    local aimStats = modOf(acc, "aim_stats")
    aimStats.arena_total = (tonumber(aimStats.arena_total) or 0) + fights
    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
    if okDE and DE and DE.notifyProgress then
        pcall(DE.notifyProgress, r, acc, 60401, fights)
    end
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then
        pcall(PS.sync, r, acc, {"arena", "daily_task"})
    end
    Inv.flush(r, op)
    if improved then
        r:push(MessageIDConst.ID_S2C_SendArenaRankRewardClient, rankRewardClientMessage(acc))
    end
    -- PLAN FIX 21: Push real-time Kontes 3 Hari Arena & Top 100 Arena pasca kemenangan / perubahan peringkat
    if (wins > 0 or newRank ~= oldRank) and MessageIDConst.ID_S2C_GetArenaActRank then
        r:push(MessageIDConst.ID_S2C_GetArenaActRank, AH.buildArenaActRank(acc), {silent = true})
    end
    if newRank ~= oldRank and MessageIDConst.ID_S2C_GetArenaTopInfo
        and ((newRank > 0 and newRank <= AH.TOP_N) or (oldRank > 0 and oldRank <= AH.TOP_N)) then
        r:push(MessageIDConst.ID_S2C_GetArenaTopInfo, AH.buildArenaTopInfo(acc), {silent = true})
    end
    G_OfflineDB:saveServer(sid)
    return {
        ret = OK(),
        arena_fight = arenaFight,
        arena_cnt = a.count,
        max_rank_reward = {},
        first_battle = 0,
        num = num,
    }
end

local function onChallengeArena(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local rank = math.floor(tonumber(msg.rank) or 0)
    local num = math.floor(tonumber(msg.num) or 1)
    num = (num == 5) and 5 or 1
    local reply = acc and AH.challenge(r, acc, rank, num)
    if not reply then
        r:reply(id, {ret = ERR(), num = num})
        return
    end
    r:reply(id, reply)
end

function AH.buildArenaTopInfo(acc)
    local sid = acc.server_id
    local list, rankOf = AH.view(sid)
    local top = {}
    for rk = 1, math.min(AH.TOP_N, #list) do
        local u = AH.buildChallengeUser(sid, list[rk], rk)
        if u then
            table.insert(top, u)
        end
    end
    return {ret = OK(), user_list = top, user_arena_rank = rankOf[acc.uid] or 0, power = acc.role.power or 0}
end

local function onGetArenaTopInfo(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()}, {silent = true})
        return
    end
    r:reply(id, AH.buildArenaTopInfo(acc))
end

local function onGetArenaTopTenReport(r, id, msg)
    -- tab "Peak": BattleUser butuh pesan User lengkap -> dikosongkan (log Atk/Def tetap ada)
    r:reply(id, {ret = OK(), report = {}})
end

local function onGetArenaRankReward(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local rewardId = math.floor(tonumber(msg.reward_id) or 0)
    local cfg = safeRequire("app.config.arena_reward")
    local row = cfg and cfg.get(rewardId)
    if not acc or not row or row.type ~= AH.RANK_TYPE_BREAK then
        r:reply(id, {ret = ERR(), reward_id = rewardId})
        return
    end
    local a = AH.state(acc)
    for _, rid in ipairs(a.reward_ids) do
        if rid == rewardId then
            r:reply(id, {ret = ERR(), reward_id = rewardId})
            return
        end
    end
    if a.max_rank <= 0 or a.max_rank > row.rank_min then
        r:reply(id, {ret = ERR(), reward_id = rewardId})
        return
    end
    table.insert(a.reward_ids, rewardId)
    local awards = rowAwards(row)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), reward_id = rewardId, award = awards})
end

local function onGetArenaDailyReward(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local a = AH.state(acc)
    if #a.reward_ranks == 0 then
        r:reply(id, {ret = ERR()})
        return
    end
    local merged, order = {}, {}
    for _, rank in ipairs(a.reward_ranks) do
        local row = rankRewardRow(rank, AH.RANK_TYPE_DAILY)
        for _, aw in ipairs(row and rowAwards(row) or {}) do
            local k = aw.type .. "_" .. aw.value
            if not merged[k] then
                merged[k] = {type = aw.type, value = aw.value, size = 0}
                table.insert(order, k)
            end
            merged[k].size = merged[k].size + aw.size
        end
    end
    local awards = {}
    for _, k in ipairs(order) do
        table.insert(awards, merged[k])
    end
    a.reward_ranks = {}
    a.claim_time = now(acc.server_id)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), award = awards, get_reward_time = a.claim_time})
end

local function onBuyCommonCount(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local funcId = math.floor(tonumber(msg.id) or 0)
    if not acc or funcId ~= AH.VIP_FUNC_ARENA then
        r:reply(id, {ret = ERR(), id = funcId})
        return
    end
    local a = AH.state(acc)
    if a.buy >= AH.BUY_LIMIT then
        r:reply(id, {ret = ERR(), id = funcId})
        return
    end
    local price = 50 * (a.buy + 1)
    local SDH = safeRequire("app.utils.data.ShopDataHelper")
    local cost = safeRequire("app.config.function_cost")
    local row = cost and cost.get(funcId)
    if SDH and row and G_UserData then
        local ok, p = pcall(SDH.getPriceAdd, row.price_id, a.buy + 1)
        if ok and tonumber(p) then
            price = tonumber(p)
        end
    end
    if Inv.getCurrency(acc, Inv.RES_JADE) < price then
        r:reply(id, {ret = ERR(), id = funcId})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, price)
    a.buy = a.buy + 1
    a.count = a.count + ((row and row.buy_add_count) or AH.BUY_ADD)
    Inv.flush(r, op)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), id = funcId, cnt = a.count, buy_cnt = a.buy})
end

local function onCommonGetReport(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local rtype = math.floor(tonumber(msg.report_type) or 0)
    if not acc then
        r:reply(id, {ret = ERR(), report_type = rtype})
        return
    end
    local a = AH.state(acc)
    local reply = {ret = OK(), report_type = rtype}
    if rtype == 1 then
        reply.arena_reports = a.def
    elseif rtype == 2 then
        reply.arena_reports = a.atk
    elseif rtype == 5 then
        reply.enemy_reports = a.enemy_reports
    end
    r:reply(id, reply)
end

local function onGetBattleReport(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local reportId = tonumber(msg.id) or 0
    if not acc or not AH.ensureReport(acc.server_id, reportId) then
        r:reply(id, {ret = ERR(), id = reportId})
        return
    end
    r:reply(id, {ret = OK(), id = reportId, battle_report = reportId})
end

-- -----------------------------------------------------------------------------
-- Enemy / Revenge
-- -----------------------------------------------------------------------------
local function enemyMessage(sid, e, t)
    local p = profileOf(e.uid)
    if not p then
        return nil
    end
    local Cls = DBC()
    return {
        uid = e.uid,
        name = p.name or "",
        level = p.level or 1,
        vip = 0,
        power = p.power or 0,
        online = math.max(t - (e.time or t), 1),
        base_id = p.base_id or 0,
        avatar_base_id = 0,
        guild_name = guildNameOf(sid, e.uid),
        office_level = p.officer_level or 0,
        enemy_value = e.value or 1,
        guild_id = 0,
        sid = p.sid or sid,
        server_name = Cls.getServerName(p.sid or sid),
        head_frame_id = 0,
    }
end

local function sortedEnemies(acc)
    local a = AH.state(acc)
    local list = {}
    for _, e in pairs(a.enemies) do
        table.insert(list, e)
    end
    table.sort(list, function(x, y) return (x.time or 0) > (y.time or 0) end)
    return list
end

local function onGetEnemySidList(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local enemys = {}
    if acc then
        AH.simulateDefense(r, acc)
        local uids = {}
        for _, e in ipairs(sortedEnemies(acc)) do
            table.insert(uids, e.uid)
        end
        if #uids > 0 then
            enemys[1] = {sid = acc.server_id, uids = uids}
        end
    end
    r:reply(id, {enemys = enemys})
end

local function onGetEnemyList(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local a = AH.state(acc)
    local t = now(acc.server_id)
    local list = {}
    for _, e in ipairs(sortedEnemies(acc)) do
        local m = enemyMessage(acc.server_id, e, t)
        if m then
            table.insert(list, m)
        end
    end
    r:reply(id, {ret = OK(), enemys = list, enemys_cnt = a.revenge_left})
end

local function onDelEnemy(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local uid = tonumber(msg.uid) or 0
    if not acc then
        r:reply(id, {ret = ERR(), uid = uid})
        return
    end
    AH.state(acc).enemies[tostring(uid)] = nil
    G_OfflineDB:markServerDirty(acc.server_id)
    r:reply(id, {ret = OK(), uid = uid})
end

AH.REVENGE_AWARDS = {{type = 5, value = 3, size = 5000}, {type = 5, value = 9, size = 50}, {type = 5, value = 1, size = 20}}

-- Serang Balik: dijamin menang 100% + rebut peringkat
function AH.revenge(r, acc, targetUid)
    local sid = acc.server_id
    local a = AH.state(acc)
    local e = a.enemies[tostring(targetUid)]
    if not e or a.revenge_left <= 0 then
        return nil
    end
    local enemyTeam, p = teamOf(targetUid)
    if not enemyTeam then
        return nil
    end
    local userTeam = Builder.makeUserTeam(acc)
    local t = now(sid)
    local reportId, result = AH.pvpFight(sid, userTeam, enemyTeam, {want_win = true, seed = acc.uid + math.floor(t),
                                                                    attack_level = acc.role.level or 1,
                                                                    defense_level = p.level})
    a.revenge_left = a.revenge_left - 1
    a.enemies[tostring(targetUid)] = nil
    local before = AH.getRank(sid, acc.uid)
    local er = AH.getRank(sid, targetUid)
    if er > 0 and before > 0 and er < before then
        swapLadder(sid, targetUid, acc.uid)
    end
    local after = AH.getRank(sid, acc.uid)
    local improved = updateMaxRank(acc, a, after)
    local awards = {}
    for i, aw in ipairs(AH.REVENGE_AWARDS) do
        awards[i] = {type = aw.type, value = aw.value, size = aw.size}
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    addEnemyReport(acc, p, true, t)
    pushLog(a.atk, makeReportEntry(p, reportId, before > after and before - after or 0, 1, 1, 1, t))
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then
        pcall(PS.sync, r, acc, {"arena"})
    end
    if improved then
        r:push(MessageIDConst.ID_S2C_SendArenaRankRewardClient, rankRewardClientMessage(acc))
    end
    -- PLAN FIX 21: Push real-time Kontes 3 Hari Arena & Top 100 Arena pasca Revenge
    if MessageIDConst.ID_S2C_GetArenaActRank then
        r:push(MessageIDConst.ID_S2C_GetArenaActRank, AH.buildArenaActRank(acc), {silent = true})
    end
    if after ~= before and MessageIDConst.ID_S2C_GetArenaTopInfo
        and ((after > 0 and after <= AH.TOP_N) or (before > 0 and before <= AH.TOP_N)) then
        r:push(MessageIDConst.ID_S2C_GetArenaTopInfo, AH.buildArenaTopInfo(acc), {silent = true})
    end
    G_OfflineDB:saveServer(sid)
    return {ret = OK(), awards = awards, report = reportId, is_win = result.is_win}
end

local function onEnemyBattle(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local reply = acc and AH.revenge(r, acc, tonumber(msg.user_id) or 0)
    if not reply then
        r:reply(id, {ret = ERR()})
        return
    end
    r:reply(id, reply)
end

-- -----------------------------------------------------------------------------
-- High Arena
-- -----------------------------------------------------------------------------
AH.HA_START_SCORE = 1000

local function haRows()
    local cfg = safeRequire("app.config.high_arena_rank")
    local rows = {}
    if cfg then
        for i = 1, cfg.length() do
            table.insert(rows, cfg.indexOf(i))
        end
    end
    return rows
end

function AH.haDivision(score)
    local rows = haRows()
    for _, row in ipairs(rows) do
        if score >= (row.min or 0) and score <= (row.max or 0) then
            return row.id, row
        end
    end
    local last = rows[#rows]
    if last and score > (last.max or 0) then
        return last.id, last
    end
    return 1, rows[1]
end

local function weekIndex(sid)
    return math.floor((math.max(today(sid), 1) - 1) / 7)
end

local function haState(acc)
    local h = modOf(acc, "high_arena")
    local w = weekIndex(acc.server_id)
    if h.week ~= w then
        if h.week ~= nil then
            -- musim baru: skor turun ke next_season divisi lama
            local _, row = AH.haDivision(h.score or AH.HA_START_SCORE)
            h.score = (row and row.next_season and row.next_season > 0) and row.next_season or AH.HA_START_SCORE
        end
        h.week = w
        h.win, h.lose = 0, 0
        h.atk, h.def = {}, {}
    end
    h.score = h.score or AH.HA_START_SCORE
    h.win, h.lose = h.win or 0, h.lose or 0
    h.atk, h.def = h.atk or {}, h.def or {}
    return h
end

function AH.haBotScore(bot)
    return math.floor(AH.HA_START_SCORE - 100 + (bot.strength or 0) * 900 + rnd(bot.seed or bot.uid, 41) * 60)
end

-- peserta High Arena: {uid, score, profile}
local function haPool(sid)
    local pool = {}
    for _, acc in pairs(G_OfflineDB:getAccounts(sid)) do
        if (acc.role.power or 0) > 0 then
            table.insert(pool, {uid = acc.uid, score = haState(acc).score})
        end
    end
    if Engine.isBotVisible() then
        local cache = Engine.getServerBots(sid)
        for _, bot in ipairs(cache and cache.sorted or {}) do
            table.insert(pool, {uid = bot.uid, score = AH.haBotScore(bot)})
        end
    end
    table.sort(pool, function(x, y)
        if x.score ~= y.score then return x.score > y.score end
        return x.uid < y.uid
    end)
    return pool
end

local function haSimpleUser(sid, uid, score)
    local p = profileOf(uid)
    if not p then
        return nil
    end
    local ids = {}
    for _, h in ipairs(p.heroes or {}) do
        table.insert(ids, h.base_id)
    end
    return {user_id = uid, name = p.name or "", officer_level = p.officer_level or 0, leader = p.base_id or 0,
            avatar_base_id = 0, title = 0, level = p.level or 1, power = p.power or 0, guild_name = guildNameOf(sid, uid),
            rank_lv = 0, head_frame_id = 0, heros = ids, guild_flag = 0, avatar_skin_id = 0,
            server_name = DBC().getServerName(p.sid or sid), division = (AH.haDivision(score or AH.HA_START_SCORE)),
            server_id = p.sid or sid, guild_id = 0}
end

local function haSelfRank(sid, uid)
    for i, e in ipairs(haPool(sid)) do
        if e.uid == uid then
            return i
        end
    end
    return 0
end

local function seasonEnd(sid)
    local open = G_OfflineDB:getServerOpenTime(sid) or 0
    local d = os.date("*t", open)
    d.hour, d.min, d.sec = 0, 0, 0
    return os.time(d) + (weekIndex(sid) + 1) * 7 * 86400
end

local function onGetHighArenaOpenState(r, id, msg)
    r:reply(id, {ret = OK(), state = 1})
end

local function onGetHighArenaInfo(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local sid = acc.server_id
    local h = haState(acc)
    local rank = haSelfRank(sid, acc.uid)
    r:reply(id, {ret = OK(), season_id = weekIndex(sid) + 1, season_end_time = seasonEnd(sid), score = h.score,
                 self_rank_local = rank, season_win = h.win, season_lose = h.lose, self_rank_cross = rank,
                 division = (AH.haDivision(h.score)), offline_score = 0, next_start_time = 0,
                 honour_season = weekIndex(sid) + 1})
end

local function onHighArenaMatchPVP(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local sid = acc.server_id
    local h = haState(acc)
    local pool = haPool(sid)
    local cand = {}
    for _, e in ipairs(pool) do
        if e.uid ~= acc.uid then
            table.insert(cand, {e = e, d = math.abs(e.score - h.score)})
        end
    end
    if #cand == 0 then
        r:reply(id, {ret = ERR()})
        return
    end
    table.sort(cand, function(x, y)
        if x.d ~= y.d then return x.d < y.d end
        return x.e.uid < y.e.uid
    end)
    local t = now(sid)
    local pick = cand[1 + math.floor(rnd(acc.uid + t, 13) * math.min(5, #cand))].e
    local users = {}
    for i = 1, math.min(10, #cand) do
        local su = haSimpleUser(sid, cand[i].e.uid, cand[i].e.score)
        if su then
            table.insert(users, su)
        end
    end
    local matchUser = haSimpleUser(sid, pick.uid, pick.score)
    r:reply(id, {ret = OK(), match_user = matchUser, users = users, enemy_score = pick.score})

    -- pertarungan langsung (hasil dikirim lewat S2C_HighArenaBattleResult)
    local enemyTeam, p = teamOf(pick.uid)
    local reportId, result = AH.pvpFight(sid, Builder.makeUserTeam(acc), enemyTeam, {
        seed = acc.uid + math.floor(t), attack_level = acc.role.level or 1, defense_level = p.level})
    local oldDiv, row = AH.haDivision(h.score)
    local change = result.is_win and ((row and row.base_win) or 30) or -((row and row.base_lose) or 15)
    h.score = math.max(h.score + change, 0)
    if result.is_win then h.win = h.win + 1 else h.lose = h.lose + 1 end
    local newDiv = AH.haDivision(h.score)
    pushLog(h.atk, {attack_user = haSimpleUser(sid, acc.uid, h.score), defense_user = matchUser, report_id = reportId,
                    change_score = change, is_win = result.is_win and 1 or 0, server_id = sid, is_robot = 0})
    -- lawan Akun User: skor & log bertahan ikut berubah
    if p.kind == "user" and p.acc then
        local eh = haState(p.acc)
        eh.score = math.max(eh.score - change, 0)
        pushLog(eh.def, {attack_user = haSimpleUser(sid, acc.uid, h.score), defense_user = haSimpleUser(sid, p.uid, eh.score),
                         report_id = reportId, change_score = -change, is_win = result.is_win and 0 or 1,
                         server_id = sid, is_robot = 0})
    end
    bumpDaily(acc, "high_arena", 1)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, fightAwards(acc, result.is_win))
    Inv.flush(r, op)
    G_OfflineDB:saveServer(sid)
    r:push(MessageIDConst.ID_S2C_HighArenaBattleResult, {ret = OK(), battle_report_id = reportId, score = h.score,
                                                         division = newDiv, season_win = h.win, season_lose = h.lose,
                                                         change_score = change, old_division = oldDiv})
end

local function onGetHighArenaRankInfo(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local rtype = math.floor(tonumber(msg.rank_type) or 0)
    if not acc then
        r:reply(id, {ret = ERR(), rank_type = rtype})
        return
    end
    local sid = acc.server_id
    local list, selfRank = {}, 0
    for i, e in ipairs(haPool(sid)) do
        if e.uid == acc.uid then
            selfRank = i
        end
        if i <= AH.TOP_N then
            local su = haSimpleUser(sid, e.uid, e.score)
            if su then
                su.score = e.score
                su.self_rank = i
                su.guild_id = nil   -- tidak ada di HighArenaRankUser
                table.insert(list, su)
            end
        end
    end
    r:reply(id, {ret = OK(), rank_type = rtype, rank_users = list, self_rank = selfRank})
end

local function onGetHighArenaHistory(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local h = haState(acc)
    r:reply(id, {ret = OK(), attack_reports = h.atk, defense_reports = h.def})
end

local function onGetHighArenaAtasks(r, id, msg)
    r:reply(id, {ret = OK(), daily_tasks = {}, rank_tasks = {}})
end

local function onHighArenaSeasonTop(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local sid = acc and acc.server_id or 1
    local e = seasonEnd(sid)
    local date = os.date("%Y.%m.%d", e - 7 * 86400) .. "-" .. os.date("%Y.%m.%d", e - 1)
    r:reply(id, {ret = OK(), date = date, season_data = {}})
end

-- -----------------------------------------------------------------------------
-- Camp Race (4 faksi x bagan 8 besar)
-- -----------------------------------------------------------------------------
AH.CR_PRE_OPEN, AH.CR_PRE_MATCH, AH.CR_PLAY_OFF, AH.CR_FINISH = 0, 1, 2, 3
AH.CR_BET_COST, AH.CR_BET_REWARD = 30, 300
AH.CR_CHAMPION_AWARDS = {{type = 5, value = 1, size = 500}, {type = 5, value = 3, size = 100000}}
-- pasangan babak: posisi pemenang = {kiri, kanan}
AH.CR_MATCHES = {
    {9, 1, 2}, {10, 3, 4}, {11, 5, 6}, {12, 7, 8},   -- babak 1
    {13, 9, 10}, {14, 11, 12},                     -- babak 2
    {15, 13, 14},                                  -- final
}
AH.CR_ROUND_OF = {[9] = 1, [10] = 1, [11] = 1, [12] = 1, [13] = 2, [14] = 2, [15] = 3}
AH.CR_SEED_POS = {1, 5, 7, 3, 4, 8, 6, 2}   -- seed ke-i -> posisi bagan

local function crParam(key, default)
    local cfg = safeRequire("app.config.pvppro_parameter")
    if cfg then
        for i = 1, cfg.length() do
            local row = cfg.indexOf(i)
            local okK, k = pcall(function() return row.key end)
            if okK and k == key then
                local okC, c = pcall(function() return row.content end)
                if okC then
                    return c
                end
            end
        end
    end
    return default
end

local function splitNums(s)
    local list = {}
    for v in string.gmatch(tostring(s or ""), "[^|]+") do
        table.insert(list, tonumber(v))
    end
    return list
end

-- Jadwal sesi: return status, sessionStart, playoffStart, roundSec, sessionKey
function AH.crSchedule(sid, t)
    t = t or now(sid)
    local days = {}
    for _, w in ipairs(splitNums(crParam("pvppro_week_limit", "1|4"))) do
        days[w] = true
    end
    local open = splitNums(crParam("pvppro_open_time", "21|00"))
    local preMin = tonumber(crParam("pvppro_pre_time", "20")) or 20
    local roundSec = tonumber(crParam("pvppro_final_time", "60")) or 60
    -- cari sesi lomba terakhir yang sudah dimulai (<= t), maksimal 7 hari ke belakang
    for back = 0, 7 do
        local d = os.date("*t", t - back * 86400)
        if days[d.wday] then
            d.hour, d.min, d.sec = open[1] or 21, open[2] or 0, 0
            local start = os.time(d)
            if start <= t then
                local playoff = start + preMin * 60
                local finish = playoff + 3 * roundSec
                local key = os.date("%Y%m%d", start)
                if t < finish then
                    return AH.CR_PLAY_OFF, start, playoff, roundSec, key
                end
                -- selesai: tetap FINISH sampai hari lomba berikutnya dimulai jam buka pendaftaran
                local nd = os.date("*t", t)
                if days[nd.wday] and back > 0 then
                    local sign = splitNums(crParam("pvppro_sign_time", "04|00"))
                    nd.hour, nd.min, nd.sec = sign[1] or 4, sign[2] or 0, 0
                    if t >= os.time(nd) then
                        return AH.CR_PRE_OPEN, start, playoff, roundSec, key
                    end
                end
                return AH.CR_FINISH, start, playoff, roundSec, key
            end
        end
    end
    return AH.CR_PRE_OPEN, 0, 0, roundSec, ""
end

local function crServer(sid)
    local data = G_OfflineDB:getServerData(sid)
    data.camp_race = data.camp_race or {}
    local cr = data.camp_race
    cr.signed = cr.signed or {}
    cr.bets = cr.bets or {}
    return cr
end

local function crUserData(sid, uid)
    local p = profileOf(uid)
    if not p then
        return {id = uid, base_id = 0, avatar_base_id = 0, name = "", officer_level = 0, score = 0, power = 0,
                guild_name = "", curHeadFrame = 0, avartar_skin_id = 0}
    end
    return {id = uid, base_id = p.base_id or 0, avatar_base_id = 0, name = p.name or "", officer_level = p.officer_level or 0,
            score = math.floor((p.power or 0) / 1000), power = p.power or 0, guild_name = guildNameOf(sid, uid),
            curHeadFrame = 0, avartar_skin_id = 0}
end

-- peserta faksi: semua akun User faksi tsb (CP > 0, terdaftar didahulukan) + bot terkuat faksi
local function crEntrants(sid, camp, cr)
    local users = {}
    for _, acc in pairs(G_OfflineDB:getAccounts(sid)) do
        if (acc.role.camp or 0) == camp and (acc.role.power or 0) > 0 then
            table.insert(users, acc)
        end
    end
    table.sort(users, function(a, b)
        local sa, sb = cr.signed[tostring(a.uid)] and 1 or 0, cr.signed[tostring(b.uid)] and 1 or 0
        if sa ~= sb then return sa > sb end
        if (a.role.power or 0) ~= (b.role.power or 0) then return (a.role.power or 0) > (b.role.power or 0) end
        return a.uid < b.uid
    end)
    local list = {}
    for i = 1, math.min(8, #users) do
        table.insert(list, {uid = users[i].uid, power = users[i].role.power or 0})
    end
    if #list < 8 and Engine.isBotVisible() then
        local cache = Engine.getServerBots(sid)
        for _, bot in ipairs(cache and cache.sorted or {}) do
            if #list >= 8 then break end
            if bot.camp == camp then
                table.insert(list, {uid = bot.uid, power = bot.power})
            end
        end
    end
    table.sort(list, function(a, b)
        if a.power ~= b.power then return a.power > b.power end
        return a.uid < b.uid
    end)
    return list
end

-- Bagan sesi (dibuat sekali saat sesi dimulai)
local function crBracket(sid, key)
    local cr = crServer(sid)
    local fresh = false
    if cr.key ~= key then
        cr.key = key
        cr.camps = {}
        cr.settled = false
        cr.bets = {}
        fresh = true
    end
    for camp = 1, 4 do
        local ck = tostring(camp)
        if not cr.camps[ck] then
            local ids = {}
            for pos = 1, 15 do ids[pos] = 0 end
            for i, e in ipairs(crEntrants(sid, camp, cr)) do
                ids[AH.CR_SEED_POS[i]] = e.uid
            end
            cr.camps[ck] = {ids = ids, reports = {}, users = {}}
            for pos = 1, 8 do
                if ids[pos] ~= 0 then
                    cr.camps[ck].users[tostring(ids[pos])] = crUserData(sid, ids[pos])
                end
            end
            G_OfflineDB:markServerDirty(sid)
        end
    end
    if fresh then
        -- pendaftaran sudah dipakai untuk seeding sesi ini -> sesi berikutnya daftar ulang
        cr.signed = {}
    end
    return cr
end

local function heroBases(team)
    local list = {}
    for _, u in ipairs(team and team.units or {}) do
        table.insert(list, {base_id = u.base_id or 0, skin_id = 0})
    end
    return list
end

-- Mainkan babak yang jatuh tempo. return jumlah babak baru yang selesai
local function crResolve(r, sid, cr, playoff, roundSec, t)
    local resolvedRounds = math.floor((t - playoff) / roundSec)
    if t < playoff then
        resolvedRounds = 0
    end
    resolvedRounds = math.min(math.max(resolvedRounds, 0), 3)
    local newOnes = 0
    for camp = 1, 4 do
        local c = cr.camps[tostring(camp)]
        for _, m in ipairs(AH.CR_MATCHES) do
            local winPos, lp, rp = m[1], m[2], m[3]
            if AH.CR_ROUND_OF[winPos] <= resolvedRounds and c.ids[winPos] == 0 then
                local lu, ru = c.ids[lp], c.ids[rp]
                local winner, report = 0, nil
                if lu ~= 0 and ru ~= 0 then
                    local lt, lpf = teamOf(lu)
                    local rt, rpf = teamOf(ru)
                    local reportId, result = AH.pvpFight(sid, lt, rt, {seed = camp * 1000 + winPos * 17 + #cr.key,
                                                                       attack_level = lpf.level, defense_level = rpf.level})
                    winner = result.is_win and lu or ru
                    report = {id = 1, camp = camp, pos1 = lp, pos2 = rp, win_pos = result.is_win and lp or rp,
                              first_hand = 1, left_power = lt.power or 0, right_power = rt.power or 0,
                              left_heros = heroBases(lt), right_heros = heroBases(rt), report_id = reportId}
                else
                    winner = (lu ~= 0) and lu or ru
                end
                c.ids[winPos] = winner
                if winner ~= 0 and not c.users[tostring(winner)] then
                    c.users[tostring(winner)] = crUserData(sid, winner)
                end
                if report then
                    table.insert(c.reports, report)
                    if r then
                        r:push(MessageIDConst.ID_S2C_AddCampRaceBattleReport, {battle_report = report}, {silent = true})
                    end
                end
                newOnes = newOnes + 1
            end
        end
    end
    if newOnes > 0 then
        G_OfflineDB:markServerDirty(sid)
    end
    return resolvedRounds
end

-- hadiah juara & bet setelah final (sekali per sesi)
local function crSettle(r, sid, cr)
    if cr.settled then
        return
    end
    cr.settled = true
    local Cls = DBC()
    for camp = 1, 4 do
        local champ = cr.camps[tostring(camp)].ids[15]
        if Cls.isUserUid(champ) then
            local acc = G_OfflineDB:getAccountByUid(champ)
            if acc then
                AH.sendReward(r, acc, AH.CR_CHAMPION_AWARDS, "Camp Race Champion")
            end
        end
    end
    for key, bet in pairs(cr.bets) do
        local acc = G_OfflineDB:getAccountByUid(tonumber(key) or 0)
        local c = cr.camps[tostring(bet.camp)]
        if acc and c and c.ids[bet.pos] ~= 0 and c.ids[bet.pos] == c.ids[15] then
            AH.sendReward(r, acc, {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = AH.CR_BET_REWARD}}, "Camp Race Bet")
        end
    end
    -- Plan 15: lelang Camp Race (config 301), dividen ke semua akun User peserta bagan
    local MH = safeRequire("app.offline.handlers.MailAndAuctionHandler")
    if MH and MH.openAuction then
        local participants, seen = {}, {}
        for camp = 1, 4 do
            for pos = 1, 8 do
                local uid = cr.camps[tostring(camp)].ids[pos]
                if Cls.isUserUid(uid) and not seen[uid] then
                    seen[uid] = true
                    table.insert(participants, uid)
                end
            end
        end
        pcall(MH.openAuction, sid, MH.CFG_CAMP_RACE, 0, {participants = participants})
    end
    G_OfflineDB:markServerDirty(sid)
end

-- Hadiah: lewat Mail (Plan 15) bila tersedia, kalau tidak langsung ke dompet
function AH.sendReward(r, acc, awards, title)
    local Mail = safeRequire("app.offline.OfflineMail")
    if Mail and Mail.send then
        local ok = pcall(Mail.send, acc, {title = title, content = title, awards = awards, kind = "pvp"})
        if ok then
            return
        end
    end
    local cur = G_OfflineDB:getCurrentAccount()
    local op = (cur == acc) and Inv.newOp(acc) or nil
    Inv.addAwards(acc, op, awards)
    if op and r then
        Inv.flush(r, op)
    end
end

-- status + bagan terkini (dipanggil semua request Camp Race)
function AH.crTick(r, sid)
    local t = now(sid)
    local status, start, playoff, roundSec, key = AH.crSchedule(sid, t)
    if key == "" then
        return status, nil, 0, 0
    end
    local cr = crBracket(sid, key)
    if start < (G_OfflineDB:getServerOpenTime(sid) or 0) then
        cr.settled = true   -- sesi sebelum server dibuka: hanya riwayat, tanpa hadiah
    end
    local rounds = crResolve(r, sid, cr, playoff, roundSec, t)
    if rounds >= 3 then
        crSettle(r, sid, cr)
    end
    if status == AH.CR_PRE_OPEN then
        -- sesi lama sudah selesai, pendaftaran sesi berikutnya
        return status, cr, 4, 0
    end
    local finalStatus = math.min(rounds + 1, 4)
    local nextTime = (finalStatus <= 3) and (playoff + finalStatus * roundSec) or 0
    return status, cr, finalStatus, nextTime
end

local function myCamp(acc)
    return acc.role.camp or 1
end

local function onGetCampRaceBaseInfo(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local sid = acc.server_id
    local status, cr, finalStatus, nextTime = AH.crTick(r, sid)
    local crs = crServer(sid)
    local signed = crs.signed[tostring(acc.uid)] ~= nil
    local camp = (signed or status ~= AH.CR_PRE_OPEN) and myCamp(acc) or 0
    local endTime = nextTime
    if status == AH.CR_PRE_OPEN then
        local _, start = AH.crSchedule(sid, now(sid) + 7 * 86400)
        endTime = start
    end
    r:reply(id, {ret = OK(), camp = camp, status = status, add_effect_pos = 0, add_effect_id = 0,
                 status_end_time = endTime})
    if cr and status ~= AH.CR_PRE_OPEN then
        for c = 1, 4 do
            r:push(MessageIDConst.ID_S2C_UpdateCampRace, {camp = c, final_status = finalStatus, round = math.min(finalStatus, 3),
                                                         start_time = nextTime}, {silent = true})
        end
        local bet = cr.bets[tostring(acc.uid)]
        r:push(MessageIDConst.ID_S2C_UpdateCampRaceBet, {bet_info = bet and {{camp = bet.camp, pos = bet.pos}} or {}},
               {silent = true})
    end
end

local function onCampRaceSignUp(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    AH.crTick(nil, acc.server_id)   -- bagan sesi lama dibuat dulu agar pendaftaran tidak terhapus
    local cr = crServer(acc.server_id)
    cr.signed[tostring(acc.uid)] = myCamp(acc)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK()})
end

local function onGetCampRaceRank(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local sid = acc.server_id
    local cr = crServer(sid)
    local camps = msg.camp or {}
    if #camps == 0 then
        camps = {1, 2, 3, 4}
    end
    local ranks = {}
    for _, camp in ipairs(camps) do
        local list, selfRank, selfScore = {}, 0, 0
        for i, e in ipairs(crEntrants(sid, camp, cr)) do
            local u = crUserData(sid, e.uid)
            table.insert(list, u)
            if e.uid == acc.uid then
                selfRank, selfScore = i, u.score
            end
        end
        table.insert(ranks, {camp = camp, self_rank = selfRank, self_score = selfScore, ranks = list})
    end
    r:reply(id, {ret = OK(), ranks = ranks})
end

local function onGetCampRaceLastRank(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local camp = math.floor(tonumber(msg.camp) or 0)
    if not acc then
        r:reply(id, {ret = ERR(), camp = camp})
        return
    end
    if camp < 1 or camp > 4 then
        camp = myCamp(acc)
    end
    local sid = acc.server_id
    local status, cr, finalStatus = AH.crTick(r, sid)
    local c = cr and cr.camps[tostring(camp)]
    if not c then
        r:reply(id, {ret = OK(), camp = camp, status = 0, last_race_ids = {}, user_data = {}, battle_report = {},
                     ranks = {}, self_rank = 0})
        return
    end
    local users, selfRank = {}, 0
    for _, u in pairs(c.users) do
        table.insert(users, u)
    end
    table.sort(users, function(a, b) return a.id < b.id end)
    for pos = 1, 8 do
        if c.ids[pos] == acc.uid then
            selfRank = pos
        end
    end
    r:reply(id, {ret = OK(), camp = camp, status = finalStatus, last_race_ids = c.ids, user_data = users,
                 battle_report = c.reports, ranks = users, self_rank = selfRank})
end

local function crFormation(sid, uid, rank, winNum)
    local team, p = teamOf(uid)
    if not team then
        return nil
    end
    local heroData, formation = {}, {}
    for _, u in ipairs(team.units) do
        table.insert(formation, u.hero_id or u.base_id)
        table.insert(heroData, {hero_id = u.hero_id or u.base_id, hero_base_id = u.base_id, avartar_base_id = 0,
                                rank_level = u.rank_lv or 0, limit_rank_level = 0, skin = 0, star_level = u.star or 0,
                                avartar_skin_id = 0})
    end
    return {uid = uid, base_id = p.base_id or 0, name = p.name or "", officer_level = p.officer_level or 0,
            power = p.power or 0, rank = rank or 0, first_hand = true, status = 0, win_num = winNum or 0,
            per_rank = rank or 0, formation = formation, hero_data = heroData, avartar_skin_id = 0}
end

local function onGetCampRaceFormation(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local camp = math.floor(tonumber(msg.camp) or 0)
    local uid = tonumber(msg.uid) or 0
    if not acc then
        r:reply(id, {ret = ERR(), camp = camp})
        return
    end
    local sid = acc.server_id
    local _, cr, finalStatus, nextTime = AH.crTick(r, sid)
    local c = cr and cr.camps[tostring(camp)]
    if not c then
        r:reply(id, {ret = ERR(), camp = camp})
        return
    end
    -- pertandingan babak berjalan yang melibatkan uid
    local left, right = nil, nil
    for _, m in ipairs(AH.CR_MATCHES) do
        if AH.CR_ROUND_OF[m[1]] == math.min(finalStatus, 3) then
            if c.ids[m[2]] == uid or c.ids[m[3]] == uid then
                left = crFormation(sid, c.ids[m[2]], m[2], 0)
                right = crFormation(sid, c.ids[m[3]], m[3], 0)
            end
        end
    end
    r:reply(id, {ret = OK(), camp = camp, round = math.min(finalStatus, 3), start_time = nextTime,
                 left_formation = left, right_formation = right})
end

local function onCampRaceBet(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local camp = math.floor(tonumber(msg.camp) or 0)
    local pos = math.floor(tonumber(msg.pos) or 0)
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local sid = acc.server_id
    local status, cr, finalStatus = AH.crTick(r, sid)
    if status ~= AH.CR_PLAY_OFF or finalStatus ~= 1 or not cr or pos < 1 or pos > 8 or cr.bets[tostring(acc.uid)]
        or not cr.camps[tostring(camp)] or cr.camps[tostring(camp)].ids[pos] == 0 then
        r:reply(id, {ret = ERR()})
        return
    end
    local cost = tonumber(crParam("pvppro_bid_cost", AH.CR_BET_COST)) or AH.CR_BET_COST
    if Inv.getCurrency(acc, Inv.RES_JADE) < cost then
        r:reply(id, {ret = ERR()})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, cost)
    Inv.flush(r, op)
    cr.bets[tostring(acc.uid)] = {camp = camp, pos = pos}
    G_OfflineDB:saveServer(sid)
    r:reply(id, {ret = OK()})
    r:push(MessageIDConst.ID_S2C_UpdateCampRaceBet, {bet_info = {{camp = camp, pos = pos}}})
end

local function onGetCampRaceChampion(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local sid = acc.server_id
    local _, cr, finalStatus = AH.crTick(r, sid)
    local list = {}
    if cr and finalStatus >= 4 then
        for camp = 1, 4 do
            local champ = cr.camps[tostring(camp)].ids[15]
            if champ ~= 0 then
                table.insert(list, {camp = camp, user = cr.camps[tostring(camp)].users[tostring(champ)] or crUserData(sid, champ)})
            end
        end
    end
    r:reply(id, {ret = OK(), champion = list})
end

local function arenaActParam(key, default)
    local p = safeRequire("app.config.parameter")
    if p and p.get then
        local ok, row = pcall(p.get, key)
        if ok and row then
            local okC, val = pcall(function() return row.content end)
            if okC and val ~= nil and val ~= "" then
                return val
            end
        end
    end
    return default
end

local function arenaActTargetAwards()
    local raw = tostring(arenaActParam("arena_act_reward_item", "5-2-200|5-9-2000"))
    local awards = {}
    for entry in string.gmatch(raw, "[^|]+") do
        local t, v, s = string.match(entry, "^(%d+)%-(%d+)%-(%d+)$")
        t, v, s = tonumber(t) or 0, tonumber(v) or 0, tonumber(s) or 0
        if t > 0 and v > 0 and s > 0 then
            table.insert(awards, {type = t, value = v, size = s})
        end
    end
    return awards
end

local function arenaActState(acc)
    acc.modules = acc.modules or {}
    acc.modules.arena_act_rank = acc.modules.arena_act_rank or {target_claimed = false, rank_claimed = false}
    local st = acc.modules.arena_act_rank
    if st.claimed == true and st.target_claimed == nil and st.rank_claimed == nil then
        st.target_claimed = true
        st.rank_claimed = true
    end
    return st
end

local function arenaActCampOf(sid, uid, baseId)
    local p = profileOf(uid)
    if p and p.acc and p.acc.role and (tonumber(p.acc.role.camp) or 0) >= 1 and (tonumber(p.acc.role.camp) or 0) <= 4 then
        return tonumber(p.acc.role.camp)
    end
    local b = tonumber(baseId) or 0
    if b >= 7001 and b <= 7004 then
        return b - 7000
    end
    return 1
end

function AH.buildArenaActRank(acc)
    local sid = acc.server_id
    local list, rankOf = AH.view(sid)
    local srvName = DBC().getServerName(sid)
    local data = {}
    for rank = 1, math.min(#list, 100) do
        local user = AH.buildChallengeUser(sid, list[rank], rank)
        if user then
            table.insert(data, {
                user_id = user.user_id,
                rank = rank,
                name = user.name or "",
                base_id = user.base_id or 0,
                power = user.power or 0,
                avatar_base_id = user.avatar_base_id or 0,
                level = user.level or 1,
                officer_level = user.officer_level or 0,
                guild_name = user.guild_name or "",
                title = user.title or 0,
                head_frame_id = user.head_frame_id or 0,
                guild_flag = user.guild_flag or 0,
                camp = arenaActCampOf(sid, user.user_id, user.base_id),
                svrID = sid,
                svr_name = srvName,
                skin_id = 0,
                history = {},
            })
        end
    end
    local selfRank = rankOf[acc.uid] or 0
    local openDay = today(sid)
    local endDay = tonumber(arenaActParam("arena_act_end_day", "3")) or 3
    local targetRank = tonumber(arenaActParam("arena_act_reward_rank", "500")) or 500
    local state = arenaActState(acc)
    local rewardState = 0
    if openDay <= endDay then
        local bestRank = AH.state(acc).max_rank or 0
        local effRank = (bestRank > 0 and (selfRank <= 0 or bestRank < selfRank)) and bestRank or selfRank
        if state.target_claimed then
            rewardState = 2
        elseif effRank > 0 and effRank <= targetRank then
            rewardState = 1
        end
    else
        local rewardCfg = safeRequire("app.config.arena_act_reward")
        local eligible = selfRank > 0 and rewardCfg and rewardCfg.get(selfRank) ~= nil
        if state.rank_claimed then
            rewardState = 2
        elseif eligible then
            rewardState = 1
        end
    end
    return {
        ret = OK(),
        data = data,
        self_rank = selfRank,
        reward_state = rewardState,
    }
end

local function onGetArenaActRank(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    r:reply(id, AH.buildArenaActRank(acc))
end

local function onGetArenaActReward(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    local sid = acc.server_id
    local state = arenaActState(acc)
    local rank = AH.getRank(sid, acc.uid)
    local openDay = today(sid)
    local endDay = tonumber(arenaActParam("arena_act_end_day", "3")) or 3
    local targetRank = tonumber(arenaActParam("arena_act_reward_rank", "500")) or 500
    local awards = {}
    if openDay <= endDay then
        local bestRank = AH.state(acc).max_rank or 0
        local effRank = (bestRank > 0 and (rank <= 0 or bestRank < rank)) and bestRank or rank
        if state.target_claimed or effRank <= 0 or effRank > targetRank then
            r:reply(id, {ret = ERR(), awards = {}})
            return
        end
        awards = arenaActTargetAwards()
        state.target_claimed = true
    else
        local cfg = safeRequire("app.config.arena_act_reward")
        local row = cfg and cfg.get(rank)
        if state.rank_claimed or rank <= 0 or not row then
            r:reply(id, {ret = ERR(), awards = {}})
            return
        end
        for index = 1, 3 do
            local awardType = tonumber(row["award_type_" .. index]) or 0
            local value = tonumber(row["award_value_" .. index]) or 0
            local size = tonumber(row["award_size_" .. index]) or 0
            if awardType > 0 and value > 0 and size > 0 then
                table.insert(awards, {type = awardType, value = value, size = size})
            end
        end
        state.rank_claimed = true
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    G_OfflineDB:markServerDirty(sid)
    G_OfflineDB:saveServer(sid)
    r:push(MessageIDConst.ID_S2C_GetArenaActRank, AH.buildArenaActRank(acc))
    r:reply(id, {ret = OK(), awards = awards})
end

-- -----------------------------------------------------------------------------
-- Data login (LoginHandler.onFlush) & hook papan Arena untuk RankHandler
-- -----------------------------------------------------------------------------
function AH.pushInitialData(r, acc)
    AH.state(acc)
    AH.simulateDefense(r, acc)
    local rank = AH.getRank(acc.server_id, acc.uid)
    updateMaxRank(acc, AH.state(acc), rank)
    r:push(MessageIDConst.ID_S2C_SendArenaRankRewardClient, rankRewardClientMessage(acc), {silent = true})
    if MessageIDConst.ID_S2C_GetArenaActRank then
        r:push(MessageIDConst.ID_S2C_GetArenaActRank, AH.buildArenaActRank(acc), {silent = true})
    end
end

-- dipakai RankHandler: peringkat Arena asli (bukan CP)
function AH.arenaRankOf(uid)
    local Cls = DBC()
    local _, sid = Cls.parseUid(uid)
    if not sid or not G_OfflineDB:getServerData(sid) then
        return 0
    end
    return AH.getRank(sid, uid)
end

function AH.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    -- Arena
    reg("ID_C2S_GetArenaInfo", onGetArenaInfo)
    reg("ID_C2S_ChallengeArena", onChallengeArena)
    reg("ID_C2S_GetArenaTopInfo", onGetArenaTopInfo)
    reg("ID_C2S_GetArenaTopTenReport", onGetArenaTopTenReport)
    reg("ID_C2S_GetArenaRankReward", onGetArenaRankReward)
    reg("ID_C2S_GetArenaDailyReward", onGetArenaDailyReward)
    reg("ID_C2S_GetArenaActRank", onGetArenaActRank)
    reg("ID_C2S_GetArenaActReward", onGetArenaActReward)
    reg("ID_C2S_BuyCommonCount", onBuyCommonCount)
    reg("ID_C2S_CommonGetReport", onCommonGetReport)
    reg("ID_C2S_GetBattleReport", onGetBattleReport)
    -- Enemy / Revenge
    reg("ID_C2S_GetEnemySidList", onGetEnemySidList)
    reg("ID_C2S_GetEnemyList", onGetEnemyList)
    reg("ID_C2S_DelEnemy", onDelEnemy)
    reg("ID_C2S_EnemyBattle", onEnemyBattle)
    -- High Arena
    reg("ID_C2S_GetHighArenaOpenState", onGetHighArenaOpenState)
    reg("ID_C2S_GetHighArenaInfo", onGetHighArenaInfo)
    reg("ID_C2S_HighArenaMatchPVP", onHighArenaMatchPVP)
    reg("ID_C2S_GetHighArenaRankInfo", onGetHighArenaRankInfo)
    reg("ID_C2S_GetHighArenaHistoryBattleReport", onGetHighArenaHistory)
    reg("ID_C2S_GetHighArenaAtasks", onGetHighArenaAtasks)
    reg("ID_C2S_HighArenaSeasonTop", onHighArenaSeasonTop)
    -- Camp Race
    reg("ID_C2S_GetCampRaceBaseInfo", onGetCampRaceBaseInfo)
    reg("ID_C2S_CampRaceSignUp", onCampRaceSignUp)
    reg("ID_C2S_GetCampRaceRank", onGetCampRaceRank)
    reg("ID_C2S_GetCampRaceLastRank", onGetCampRaceLastRank)
    reg("ID_C2S_GetCampRaceFormation", onGetCampRaceFormation)
    reg("ID_C2S_CampRaceBet", onCampRaceBet)
    reg("ID_C2S_GetCampRaceChampion", onGetCampRaceChampion)
    -- RankHandler memakai klasemen Arena asli untuk inspect & papan rank_type 5
    local okR, R = pcall(RH)
    if okR and R then
        R.arenaRankProvider = AH.arenaRankOf
    end
end

return ArenaAndPvpHandler
