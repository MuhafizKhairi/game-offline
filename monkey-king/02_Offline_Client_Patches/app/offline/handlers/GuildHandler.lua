-- =============================================================================
-- GuildHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_5 / Plan 14 : Ekosistem Guild Dinamis (maks 20 Guild/Server) + "Join Semua /
--                     Auto-Fill", anggota bot loyal, 19 Guild Rival bot, aktivitas harian
--
-- Aturan:
--   * Server baru: 0 Guild. User adalah pelopor (C2S_CreateGuild).
--   * Setelah Guild User pertama berdiri, bot membentuk Guild Rival sebanyak
--     20 - jumlahGuildUser (maks 19), masing-masing 30..50 bot. Rival 100% PROSEDURAL
--     (seed server) -> tidak ada data bot di save.
--   * Anggota bot loyal di Guild User disimpan sebagai POSISI di permutasi bot server
--     (angka kecil 1..1000, bukan UID). Rival memakai bot dari ujung permutasi yang
--     belum diklaim Guild User -> satu bot tidak pernah berada di dua guild.
--   * "Join Semua / Auto-Fill" (tombol di tab Aplikasi, C2S_GuildCheckApplication op=3,
--     juga GuildHandler.autoFill untuk Gift Code GUILD_FILL Batch 7):
--       1) semua akun User lain di server yang belum punya guild langsung bergabung
--       2) sisa kursi (max_member guild_base = 50) diisi bot loyal
--   * Aktivitas harian bot di Guild User (saat ganti hari): donasi -> EXP & kas guild
--     naik (level dari guild_base), 1-2 Angpao (red bag) dibagikan, permintaan fragmen
--     (Guild Support) dibantu 100% saat itu juga.
--   * Rival ikut Leaderboard Guild (C2S_GetGuildRank menimpa versi RankHandler).
--   * Guild War / Cross-GVG / Mine Craft / Guild Boss: belum (data rival sudah siap
--     lewat GuildHandler.listGuilds / getMembers).
-- =============================================================================

local GuildHandler = {}
local GH = GuildHandler

local Inv = require("app.offline.OfflineInventory")
local Engine = require("app.offline.OfflineBotEngine")

GH.MAX_GUILDS      = 20
GH.MAX_MEMBER      = 50
GH.RIVAL_MIN       = 30
GH.RIVAL_MAX       = 50
GH.RIVAL_ID_BASE   = 900000
GH.PAGE_SIZE       = 50
GH.BOT_APPLICANTS  = 5
GH.RES_CONTRIB     = 7      -- DataConst.RES_GUILD_EXP (kontribusi pribadi)
GH.BOT_DONATE_EXP  = 60     -- EXP guild per bot per hari
GH.RED_BAG_KEEP    = 10
GH.MAX_LOGS        = 25
GH.TODAY_MAX_EXP   = 15000
GH.POS_LEADER, GH.POS_VICE, GH.POS_ELDER, GH.POS_MEMBER = 1, 2, 3, 4

GH.RIVAL_NAMES = {
    "Sekte Awan Ungu", "Istana Naga Langit", "Lembah Seribu Bunga", "Paviliun Bulan", "Gunung Hua",
    "Klan Phoenix Merah", "Sekte Pedang Suci", "Kuil Kunlun", "Aliansi Harimau Putih", "Sekte Teratai Emas",
    "Benteng Kura Hitam", "Gerbang Petir", "Sekte Bambu Hijau", "Klan Rubah Sembilan", "Istana Es Utara",
    "Sekte Matahari Senja", "Lembah Kabut", "Paviliun Giok", "Klan Serigala Langit",
}

local function log(fmt, ...)
    print("[GuildHandler] " .. string.format(fmt, ...))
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

local function now(sid) return G_OfflineDB:getServerTime(sid) end
local function today(sid) return G_OfflineDB:getServerDay(sid) end

local function tip(s)
    if G_Prompt and G_Prompt.showTip then
        pcall(function() G_Prompt:showTip(s) end)
    end
end

local function accName(acc)
    if acc.name and acc.name ~= "" then
        return acc.name
    end
    return "Slot #" .. tostring(acc.slot)
end

-- -----------------------------------------------------------------------------
-- Data server
-- -----------------------------------------------------------------------------
local function serverData(sid)
    local data = G_OfflineDB:getServerData(sid)
    if not data then
        return nil
    end
    data.guilds = data.guilds or {}
    data.guild_meta = data.guild_meta or {pioneered = false, ver = 0}
    data.next_guild_id = data.next_guild_id or 1
    return data
end

local function bump(sid)
    local data = serverData(sid)
    data.guild_meta.ver = (data.guild_meta.ver or 0) + 1
    G_OfflineDB:markServerDirty(sid)
end

local function maxMember(level)
    local cfg = safeRequire("app.config.guild_base")
    local row = cfg and cfg.get(level or 1)
    return (row and row.max_member) or GH.MAX_MEMBER
end

-- Permutasi deterministik bot server (posisi 1..N -> botIndex)
local _perm = {}
local function permutation(sid)
    local n = Engine.getBotCount(sid)
    local p = _perm[sid]
    if p and #p == n then
        return p
    end
    p = {}
    for i = 1, n do p[i] = i end
    for i = n, 2, -1 do
        local j = 1 + math.floor(Engine.rand(sid * 7717 + i, 3) * i)
        p[i], p[j] = p[j], p[i]
    end
    _perm[sid] = p
    return p
end

local function botUidAt(sid, pos)
    local p = permutation(sid)
    local idx = p[pos]
    return idx and DBC().makeBotUid(sid, idx) or nil
end

-- posisi permutasi yang sudah dipakai Guild User
local function claimedPositions(sid)
    local claimed = {}
    for _, g in pairs(serverData(sid).guilds) do
        for _, pos in ipairs(g.bots or {}) do
            claimed[pos] = true
        end
    end
    return claimed
end

local function userGuildCount(sid)
    local n = 0
    for _ in pairs(serverData(sid).guilds) do n = n + 1 end
    return n
end

-- -----------------------------------------------------------------------------
-- Guild Rival (prosedural)
-- -----------------------------------------------------------------------------
local _rivalCache = {}

function GH.rivals(sid)
    local data = serverData(sid)
    if not data or not data.guild_meta.pioneered or not Engine.isBotVisible() then
        return {}
    end
    local key = tostring(data.guild_meta.ver) .. ":" .. today(sid)
    local c = _rivalCache[sid]
    if c and c.key == key then
        return c.list
    end
    local count = math.max(0, math.min(GH.MAX_GUILDS - 1, GH.MAX_GUILDS - userGuildCount(sid)))
    local p = permutation(sid)
    local claimed = claimedPositions(sid)
    local cursor = #p
    local list = {}
    local day = math.max(today(sid), 1)
    local usedNames = {}
    for _, ug in pairs(data.guilds) do
        if ug and ug.name then usedNames[ug.name] = true end
    end
    local namePool = {}
    for _, nm in ipairs(GH.RIVAL_NAMES) do
        if not usedNames[nm] then table.insert(namePool, nm) end
    end
    if #namePool == 0 then namePool = GH.RIVAL_NAMES end
    for r = 1, count do
        -- QA-C01: ~2/3 rival terbuka (limit_st = 0) dan punya kursi kosong (maks 48), 1/3 tertutup (limit_st = 2)
        local isClosed = (r % 3 == 0)
        local maxRivalSize = isClosed and GH.RIVAL_MAX or math.min(GH.RIVAL_MAX - 2, 48)
        local size = GH.RIVAL_MIN + math.floor(Engine.rand(sid * 131 + r, 17) * (maxRivalSize - GH.RIVAL_MIN + 1))
        local members = {}
        local botPositions = {}
        while #members < size and cursor >= 1 do
            if not claimed[cursor] then
                table.insert(members, DBC().makeBotUid(sid, p[cursor]))
                table.insert(botPositions, cursor)
            end
            cursor = cursor - 1
        end
        if #members == 0 then
            break
        end
        local power, leader, leaderBot = 0, members[1], nil
        for _, uid in ipairs(members) do
            local b = Engine.getBotByUid(uid)
            if b then
                power = power + b.power
                if not leaderBot or b.power > leaderBot.power then
                    leaderBot, leader = b, uid
                end
            end
        end
        local lv = math.max(1, math.min(10, 1 + math.floor(day / 3 * (1 - (r - 1) / 25) + Engine.rand(sid + r, 23) * 2)))
        table.insert(list, {
            rival = true, id = GH.RIVAL_ID_BASE + r, index = r,
            name = namePool[((r - 1) % #namePool) + 1],
            icon = 1 + (r % 8), level = lv, exp = 0, leader = leader,
            leader_bot = leaderBot, members = members, bot_positions = botPositions, power = power,
            created = (G_OfflineDB:getServerOpenTime(sid) or 0) + r * 600,
            announcement = "", declaration = "", limit_lv = 0, limit_st = isClosed and 2 or 0, language = 0,
        })
    end
    _rivalCache[sid] = {key = key, list = list}
    return list
end

-- -----------------------------------------------------------------------------
-- Akses guild
-- -----------------------------------------------------------------------------
function GH.getGuild(sid, gid)
    gid = tonumber(gid) or 0
    if gid <= 0 then
        return nil
    end
    local g = serverData(sid).guilds[tostring(gid)]
    if g then
        return g
    end
    for _, rg in ipairs(GH.rivals(sid)) do
        if rg.id == gid then
            return rg
        end
    end
    return nil
end

local function ensureGuildFields(g)
    g.members = g.members or {}
    g.bots = g.bots or {}
    g.apps = g.apps or {}
    g.red_bags = g.red_bags or {}
    g.logs = g.logs or {}
    g.part_count = g.part_count or {}
    g.part_exp = g.part_exp or {}
    g.level = g.level or 1
    g.exp = g.exp or 0
    return g
end

function GH.appendLog(g, sid, snType, pairsList, ts)
    if not g or g.rival then return end
    ensureGuildFields(g)
    local compact = {}
    for _, item in ipairs(pairsList or {}) do
        local k = item.k or item.key
        local v = item.v ~= nil and item.v or item.value
        if k and v ~= nil then
            table.insert(compact, {k = tostring(k), v = tostring(v)})
        end
    end
    table.insert(g.logs, 1, {
        t = math.floor(tonumber(snType) or 1),
        ts = math.floor(tonumber(ts) or now(sid)),
        c = compact,
    })
    while #g.logs > GH.MAX_LOGS do
        table.remove(g.logs)
    end
    G_OfflineDB:markServerDirty(sid)
end

local function addGuildPartProgress(g, partType, countDelta, expDelta)
    if not g or g.rival then return end
    ensureGuildFields(g)
    local key = tostring(partType)
    if countDelta and countDelta > 0 then
        g.part_count[key] = math.min(50, (tonumber(g.part_count[key]) or 0) + countDelta)
    end
    if expDelta and expDelta > 0 then
        g.part_exp[key] = (tonumber(g.part_exp[key]) or 0) + expDelta
        g.today_exp = (tonumber(g.today_exp) or 0) + expDelta
        g.exp = (tonumber(g.exp) or 0) + expDelta
    end
end

-- daftar UID anggota (User + bot)
function GH.getMembers(sid, g)
    local list = {}
    if g.rival then
        for _, uid in ipairs(g.members) do table.insert(list, uid) end
        return list
    end
    ensureGuildFields(g)
    for key in pairs(g.members) do table.insert(list, tonumber(key)) end
    table.sort(list)
    for _, pos in ipairs(g.bots) do
        local uid = botUidAt(sid, pos)
        if uid then table.insert(list, uid) end
    end
    return list
end

function GH.memberCount(sid, g)
    if g.rival then
        return #g.members
    end
    local n = #(g.bots or {})
    for _ in pairs(g.members or {}) do n = n + 1 end
    return n
end

-- Akun User di guild (dipakai Plan 15: dividen lelang ke semua akun User di guild)
function GH.getUserMembers(sid, gid)
    local g = GH.getGuild(sid, gid)
    local list = {}
    if not g or g.rival then
        return list
    end
    for key in pairs(g.members or {}) do
        local acc = G_OfflineDB:getAccountByUid(tonumber(key))
        if acc then table.insert(list, acc) end
    end
    table.sort(list, function(a, b) return a.uid < b.uid end)
    return list
end

-- peta bot UID -> guild (cache per versi data guild & hari)
local _botMap = {}
local function botGuildMap(sid)
    local data = serverData(sid)
    local key = tostring(data.guild_meta.ver) .. ":" .. today(sid)
    local c = _botMap[sid]
    if c and c.key == key then
        return c.map
    end
    local map = {}
    for _, g in pairs(data.guilds) do
        for _, pos in ipairs(g.bots or {}) do
            local uid = botUidAt(sid, pos)
            if uid then map[uid] = g end
        end
    end
    for _, rg in ipairs(GH.rivals(sid)) do
        for _, m in ipairs(rg.members) do map[m] = rg end
    end
    _botMap[sid] = {key = key, map = map}
    return map
end

-- guild tempat uid berada (User via acc.guild_id, bot via keanggotaan)
function GH.guildOf(sid, uid)
    local Cls = DBC()
    if Cls.isUserUid(uid) then
        local acc = G_OfflineDB:getAccountByUid(uid)
        if acc and (acc.guild_id or 0) > 0 then
            return GH.getGuild(sid, acc.guild_id)
        end
        return nil
    end
    if not serverData(sid) then
        return nil
    end
    return botGuildMap(sid)[uid]
end

-- Profil ringan (tanpa peringkat Arena/progres) untuk daftar anggota
local function lite(uid)
    local Cls = DBC()
    if Cls.isBotUid(uid) then
        local b = Engine.getBotByUid(uid)
        if not b then return nil end
        return {kind = "bot", uid = uid, sid = b.sid, name = b.name, level = b.level, officer_level = b.officer_level,
                power = b.power, base_id = b.base_id, heroes = b.heroes}
    end
    local acc = G_OfflineDB:getAccountByUid(uid)
    if not acc then return nil end
    local heroes = {}
    local list = acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}
    local f = acc.modules and acc.modules.formation
    for _, hid in ipairs(f and f.hero_ids or {}) do
        local h = list[tostring(hid)]
        if h then table.insert(heroes, {base_id = h.base_id}) end
    end
    local role = acc.role or {}
    return {kind = "user", uid = uid, sid = acc.server_id, name = accName(acc), level = role.level or 1,
            officer_level = role.officer_level or 0, power = role.power or 0, base_id = role.base_id or 0,
            heroes = heroes, acc = acc}
end
GH.lite = lite

-- dipakai Arena (Plan 13)
function GH.getGuildNameOf(sid, uid)
    local g = GH.guildOf(sid, uid)
    return g and g.name or ""
end

function GH.listGuilds(sid)
    local list = {}
    for _, g in pairs(serverData(sid).guilds) do table.insert(list, ensureGuildFields(g)) end
    for _, rg in ipairs(GH.rivals(sid)) do table.insert(list, rg) end
    local power = {}
    local function powerOf(g)
        if power[g] then return power[g] end
        local p = 0
        if g.rival then
            p = g.power
        else
            for _, uid in ipairs(GH.getMembers(sid, g)) do
                local prof = lite(uid)
                p = p + (prof and prof.power or 0)
            end
        end
        power[g] = p
        return p
    end
    table.sort(list, function(a, b)
        if (a.level or 1) ~= (b.level or 1) then return (a.level or 1) > (b.level or 1) end
        local pa, pb = powerOf(a), powerOf(b)
        if pa ~= pb then return pa > pb end
        return a.id < b.id
    end)
    for i, g in ipairs(list) do
        g._rank = i
        g._power = powerOf(g)
    end
    return list
end

-- -----------------------------------------------------------------------------
-- Builder pesan
-- -----------------------------------------------------------------------------
local function profile(uid)
    return lite(uid)
end

function GH.buildMember(sid, g, uid, viewer)
    local p = profile(uid)
    if not p then
        return nil
    end
    local info = (not g.rival) and g.members and g.members[tostring(uid)] or nil
    local position = GH.POS_MEMBER
    if g.leader == uid then
        position = GH.POS_LEADER
    elseif info and info.pos then
        position = info.pos
    end
    local heros = {}
    for _, h in ipairs(p.heroes or {}) do table.insert(heros, h.base_id) end
    local offline = 0
    local curT = now(sid)
    if p.kind == "bot" then
        -- ~40% bot Online (offline = 0), ~60% Offline dengan Unix timestamp valid (1 menit..2 jam lalu)
        local bucket = math.floor(curT / 300)
        if Engine.rand((p.uid or 0) + bucket, 31) < 0.40 then
            offline = 0
        else
            local ago = 60 + math.floor(Engine.rand((p.uid or 0) + today(sid), 33) * 7200)
            offline = math.max(1, curT - ago)
        end
    elseif viewer and viewer.uid ~= uid then
        local last = (p.acc and (tonumber(p.acc.last_logout_time) or tonumber(p.acc.last_login_time))) or (curT - 300)
        if last >= curT then last = curT - 60 end
        offline = math.max(1, math.floor(last))
    end
    local contrib = info and info.contrib or math.floor(Engine.rand((p.uid or 0), 37) * 3000)
    return {
        uid = uid, name = p.name or "", level = p.level or 1, position = position,
        contribution = contrib, time = info and info.time or (g.created or 0), offline = offline,
        base_id = p.base_id or 0, rank_lv = 0, power = p.power or 0,
        week_contribution = info and info.week or math.floor(contrib / 3), vip = 0, avatar = 0,
        officer_level = p.officer_level or 0, heros = heros, dungeon_point = 0, active_cnt = 0,
        head_frame_id = 0, title_id = 0, embattle = {1, 2, 3, 4, 5, 6}, avatar_skin_id = 0,
    }
end

function GH.buildGuild(sid, g, acc, rank)
    local lp = profile(g.leader or 0)
    if not rank then
        rank = 0
        for i, x in ipairs(GH.listGuilds(sid)) do
            if x.id == g.id then rank = i end
        end
    end
    local hasApp = false
    if not g.rival then
        for _ in pairs(g.apps or {}) do hasApp = true end
    end
    local partCountList, partExpList = {}, {}
    for k, v in pairs(g.part_count or {}) do
        local ki, vi = tonumber(k), tonumber(v) or 0
        if ki and vi > 0 then table.insert(partCountList, {Key = ki, Value = vi}) end
    end
    for k, v in pairs(g.part_exp or {}) do
        local ki, vi = tonumber(k), tonumber(v) or 0
        if ki and vi > 0 then table.insert(partExpList, {Key = ki, Value = vi}) end
    end
    table.sort(partCountList, function(a, b) return a.Key < b.Key end)
    table.sort(partExpList, function(a, b) return a.Key < b.Key end)
    return {
        id = g.id, name = g.name or "", level = g.level or 1, exp = g.exp or 0,
        announcement = g.announcement or "", declaration = g.declaration or "",
        leader = g.leader or 0, member_num = GH.memberCount(sid, g), dungeon_score = 0,
        icon = g.icon or 1, guild_rank = rank, created = g.created or 0,
        leader_name = lp and lp.name or "", has_application = hasApp, impeach_time = 0,
        leader_base_id = lp and lp.base_id or 0, daily_total_exp = g.today_exp or 0,
        daily_part_count = partCountList, daily_part_exp = partExpList,
        donate_point = g.donate_point or 0, leader_officer_level = lp and lp.officer_level or 0,
        leader_avater_base_id = 0, kick_member_cnt = 0, entry = false,
        limit_lv = g.limit_lv or 0, limit_st = g.limit_st or 0,
        today_contribution = g.today_contrib or 0, yesterday_contribution = g.yesterday_contrib or 0,
        today_max_exp = math.max(1000, tonumber(g.today_max_exp) or (maxMember(g.level) * 100) or GH.TODAY_MAX_EXP), language = g.language or 0, mail_free = 0,
    }
end

local function guildState(acc)
    local s = G_OfflineDB:getModule(acc, "guild_user", nil)
    if type(s) ~= "table" then
        s = {}
        acc.modules.guild_user = s
    end
    local d = today(acc.server_id)
    if s.day ~= d then
        s.day = d
        s.donate = 0
        s.red_bag_cnt = 0
        s.red_bag_gold = 0
        s.ask_help_cnt = 5
        s.ask_help_buy = 0
        s.finish_help_cnt = 0
        s.get_help_reward = 0
        s.total_exp_reward = {}
        s.guild_active_claimed = {}
        s.celebrate_box_claimed = {}
    end
    s.leave_time = s.leave_time or 0
    s.create_cnt = s.create_cnt or 0
    s.finish_help_cnt = tonumber(s.finish_help_cnt) or 0
    s.get_help_reward = tonumber(s.get_help_reward) or 0
    s.ask_help_cnt = tonumber(s.ask_help_cnt) or 5
    s.ask_help_buy = tonumber(s.ask_help_buy) or 0
    if type(s.total_exp_reward) ~= "table" then s.total_exp_reward = {} end
    if type(s.guild_active_claimed) ~= "table" then s.guild_active_claimed = {} end
    if type(s.celebrate_box_claimed) ~= "table" then s.celebrate_box_claimed = {} end
    return s
end

function GH.buildUserGuild(acc)
    local s = guildState(acc)
    return {
        leave_time = s.leave_time, guild_id = acc.guild_id or 0,
        finish_help_cnt = s.finish_help_cnt or 0, get_help_reward = s.get_help_reward or 0,
        ask_help_cnt = s.ask_help_cnt or 0, dungeon_cnt = 0, dungeon_atk_time = 0, source_reward = {},
        ask_help_time = 0, ask_help_buy = s.ask_help_buy or 0, total_exp_reward = s.total_exp_reward or {}, ask_help_cd_sec = 0, part_count = {},
        donate = s.donate or 0, donate_reward = {}, get_red_bag_cnt = s.red_bag_cnt or 0,
        create_guild_cnt = s.create_cnt or 0, get_red_bag_gold_value = s.red_bag_gold or 0,
    }
end

local function pushUserGuild(r, acc)
    if r and acc == G_OfflineDB:getCurrentAccount() then
        r:push(MessageIDConst.ID_S2C_GetUserGuild, {ret = OK(), user_guild = GH.buildUserGuild(acc)}, {silent = true})
    end
end

local function guildBaseMessage(acc)
    local sid = acc.server_id
    local msg = {ret = OK(), apply_guild = {}}
    local g = GH.getGuild(sid, acc.guild_id)
    if g then
        msg.guild = GH.buildGuild(sid, g, acc)
        msg.self_member = GH.buildMember(sid, g, acc.uid, acc)
    else
        msg.guild = {id = 0, name = "", level = 0, icon = 0, guild_rank = 0}
        for _, x in pairs(serverData(sid).guilds) do
            if x.apps and x.apps[tostring(acc.uid)] then
                table.insert(msg.apply_guild, x.id)
            end
        end
    end
    return msg
end

local function pushGuildBase(r, acc)
    if r and acc == G_OfflineDB:getCurrentAccount() then
        r:push(MessageIDConst.ID_S2C_GetGuildBase, guildBaseMessage(acc), {silent = true})
    end
end

local function membersMessage(sid, g, acc)
    local list = {}
    for _, uid in ipairs(GH.getMembers(sid, g)) do
        local m = GH.buildMember(sid, g, uid, acc)
        if m then table.insert(list, m) end
    end
    return list
end

-- -----------------------------------------------------------------------------
-- Keanggotaan
-- -----------------------------------------------------------------------------
local function joinGuild(acc, g, position)
    ensureGuildFields(g)
    g.members[tostring(acc.uid)] = {pos = position or GH.POS_MEMBER, contrib = 0, week = 0,
                                    time = now(acc.server_id)}
    acc.guild_id = g.id
    for _, x in pairs(serverData(acc.server_id).guilds) do
        if x.apps then x.apps[tostring(acc.uid)] = nil end
    end
    bump(acc.server_id)
end

local function leaveGuild(acc, g)
    if g and g.members then
        g.members[tostring(acc.uid)] = nil
    end
    acc.guild_id = 0
    guildState(acc).leave_time = now(acc.server_id)
    bump(acc.server_id)
end

local function dismissGuild(sid, g)
    for key in pairs(g.members or {}) do
        local a = G_OfflineDB:getAccountByUid(tonumber(key))
        if a then
            a.guild_id = 0
            guildState(a).leave_time = now(sid)
        end
    end
    serverData(sid).guilds[tostring(g.id)] = nil
    bump(sid)
    log("guild %d dibubarkan", g.id)
end

-- posisi permutasi bebas (tidak di Guild User mana pun), dari depan
local function freeBotPositions(sid, n, skip)
    local claimed = claimedPositions(sid)
    local p = permutation(sid)
    local list = {}
    for pos = 1, #p do
        if #list >= n then break end
        if not claimed[pos] and not (skip and skip[pos]) then
            table.insert(list, pos)
        end
    end
    return list
end

local function addBots(sid, g, n)
    ensureGuildFields(g)
    local added = 0
    for _, pos in ipairs(freeBotPositions(sid, n)) do
        table.insert(g.bots, pos)
        added = added + 1
    end
    if added > 0 then bump(sid) end
    return added
end

-- "Join Semua / Auto-Fill": return jumlahAkunUser, jumlahBot
function GH.autoFill(sid, gid)
    local g = GH.getGuild(sid, gid)
    if not g or g.rival then
        return 0, 0
    end
    ensureGuildFields(g)
    local cap = maxMember(g.level)
    local users = 0
    for _, a in ipairs(G_OfflineDB:listAccounts(sid)) do
        if GH.memberCount(sid, g) >= cap then break end
        if (a.guild_id or 0) == 0 then
            joinGuild(a, g, GH.POS_MEMBER)
            users = users + 1
        end
    end
    local bots = 0
    local need = cap - GH.memberCount(sid, g)
    if need > 0 then
        bots = addBots(sid, g, need)
    end
    G_OfflineDB:saveServer(sid)
    log("Auto-Fill guild %d: +%d akun User, +%d bot loyal (total %d/%d)", g.id, users, bots, GH.memberCount(sid, g), cap)
    return users, bots
end

-- Auto-Fill semua Guild User di server (Gift Code GUILD_FILL)
function GH.autoFillAll(sid)
    local tu, tb = 0, 0
    local ids = {}
    for key in pairs(serverData(sid).guilds) do table.insert(ids, tonumber(key)) end
    table.sort(ids)
    for _, gid in ipairs(ids) do
        local u, b = GH.autoFill(sid, gid)
        tu, tb = tu + u, tb + b
    end
    return tu, tb
end

-- -----------------------------------------------------------------------------
-- Aktivitas harian bot di Guild User (donasi, angpao)
-- -----------------------------------------------------------------------------
local function levelUp(g)
    local cfg = safeRequire("app.config.guild_base")
    while cfg do
        local row = cfg.get(g.level)
        local nextRow = cfg.get(g.level + 1)
        if not row or not nextRow or g.exp < (row.exp or 0) then break end
        g.exp = g.exp - row.exp
        g.level = g.level + 1
    end
end

function GH.dailyTick(sid)
    local data = serverData(sid)
    if not data then
        return
    end
    local d = today(sid)
    local changed = false
    for _, g in pairs(data.guilds) do
        ensureGuildFields(g)
        if g.day ~= d then
            local days = (g.day and g.day > 0) and math.min(d - g.day, 7) or 0
            g.day = d
            g.yesterday_contrib = g.today_contrib or 0
            g.today_contrib, g.today_exp = 0, 0
            g.part_count = {}
            g.part_exp = {}
            g.bot_helps = nil
            if days > 0 and #g.bots > 0 then
                local exp = #g.bots * GH.BOT_DONATE_EXP * days
                g.exp = g.exp + exp
                g.today_exp = exp
                g.today_contrib = #g.bots * 10
                g.donate_point = (g.donate_point or 0) + #g.bots * days
                levelUp(g)
                -- 1-2 angpao bot per hari
                local bags = 1 + math.floor(Engine.rand(sid * 977 + g.id + d, 7) * 2)
                for i = 1, bags do
                    local pos = g.bots[1 + math.floor(Engine.rand(g.id + d * 13 + i, 11) * #g.bots)]
                    data.guild_meta.bag_seq = (data.guild_meta.bag_seq or 0) + 1
                    table.insert(g.red_bags, 1, {id = sid * 1000000 + data.guild_meta.bag_seq, cfg = 1 + (i % 4),
                                                 money = 250, sum = 10, pos = pos, day = d, opened = {}})
                end
                while #g.red_bags > GH.RED_BAG_KEEP do table.remove(g.red_bags) end
            end
            changed = true
        end
    end
    if changed then
        G_OfflineDB:markServerDirty(sid)
    end
end

-- -----------------------------------------------------------------------------
-- Handler
-- -----------------------------------------------------------------------------
local function cur()
    local acc = G_OfflineDB:getCurrentAccount()
    if acc then
        GH.dailyTick(acc.server_id)
    end
    return acc
end

local function myGuild(acc)
    if not acc or (acc.guild_id or 0) <= 0 then
        return nil
    end
    local g = GH.getGuild(acc.server_id, acc.guild_id)
    if not g then
        acc.guild_id = 0   -- guild sudah tidak ada
    end
    return g
end

local function myPosition(acc, g)
    if not g then return 0 end
    if g.leader == acc.uid then return GH.POS_LEADER end
    local m = g.members and g.members[tostring(acc.uid)]
    return m and m.pos or GH.POS_MEMBER
end

local function onGetGuildList(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local sid = acc.server_id
    local num = math.max(math.floor(tonumber(msg.num) or 1), 1)
    local all = GH.listGuilds(sid)
    local list = {}
    for i = (num - 1) * GH.PAGE_SIZE + 1, math.min(num * GH.PAGE_SIZE, #all) do
        table.insert(list, GH.buildGuild(sid, all[i], acc, i))
    end
    r:reply(id, {ret = OK(), num = num, total_cnt = #all, guilds = list})
end

local function nameTaken(sid, name, exceptId)
    for _, g in ipairs(GH.listGuilds(sid)) do
        if g.name == name and g.id ~= exceptId then
            return true
        end
    end
    return false
end

local function trimStr(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function onCreateGuild(r, id, msg)
    local acc = cur()
    local name = trimStr(msg.guild_name or msg.name or "")
    if not acc or myGuild(acc) or name == "" then
        r:reply(id, {ret = ERR()})
        return
    end
    local sid = acc.server_id
    if userGuildCount(sid) >= GH.MAX_GUILDS or nameTaken(sid, name) then
        r:reply(id, {ret = ERR()})
        return
    end
    local data = serverData(sid)
    local gid = data.next_guild_id
    data.next_guild_id = gid + 1
    local ts = now(sid)
    local g = ensureGuildFields({
        id = gid, name = name, icon = math.floor(tonumber(msg.icon) or 1), level = 1, exp = 0,
        announcement = "", declaration = "", leader = acc.uid, created = ts,
        limit_lv = math.floor(tonumber(msg.limit_lv) or 0), limit_st = math.floor(tonumber(msg.limit_st) or 0),
        language = math.floor(tonumber(msg.language) or 0), day = today(sid),
    })
    data.guilds[tostring(gid)] = g
    joinGuild(acc, g, GH.POS_LEADER)
    GH.appendLog(g, sid, 1, {{k = "name", v = accName(acc)}}, ts)
    GH.appendLog(g, sid, 4, {{k = "name", v = accName(acc)}, {k = "position", v = tostring(GH.POS_LEADER)}}, ts)
    guildState(acc).create_cnt = (guildState(acc).create_cnt or 0) + 1
    local first = not data.guild_meta.pioneered
    data.guild_meta.pioneered = true
    -- PLAN FIX 23: seed 2 angpao sambutan Hari 1 agar Angpao Sekte langsung hidup
    if #(g.red_bags or {}) == 0 then
        g.red_bags = g.red_bags or {}
        for i = 1, 2 do
            local bid = (data.next_bag_id or 1)
            data.next_bag_id = bid + 1
            table.insert(g.red_bags, {
                id = bid, cfg = 1, money = 200 + i * 100, sum = 10,
                pos = i, opened = {}, command = "",
            })
        end
    end
    bump(sid)
    G_OfflineDB:saveServer(sid)
    log("guild '%s' (%d) didirikan uid %d%s", name, gid, acc.uid, first and " -> rival bot terbentuk" or "")
    pushUserGuild(r, acc)
    pushGuildBase(r, acc)
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "guild") end
    r:reply(id, {ret = OK(), guild = GH.buildGuild(sid, g, acc)})
end

local function onQueryGuildMall(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not g then
        r:reply(id, {ret = ERR()}, {silent = true})
        return
    end
    r:reply(id, {ret = OK(), guild = GH.buildGuild(acc.server_id, g, acc), members = membersMessage(acc.server_id, g, acc)})
end

local function onGetGuildBase(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    r:reply(id, guildBaseMessage(acc))
end

local function onGetUserGuild(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    r:reply(id, {ret = OK(), user_guild = GH.buildUserGuild(acc)})
end

local function onGetGuildMember(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not g then
        r:reply(id, {ret = ERR()})
        return
    end
    r:reply(id, {ret = OK(), members = membersMessage(acc.server_id, g, acc)})
end

local function onGuildApplication(r, id, msg)
    local acc = cur()
    local gid = tonumber(msg.guild_id) or 0
    local op = math.floor(tonumber(msg.op) or 1)
    if not acc then
        r:reply(id, {ret = ERR(), guild_id = gid, op = op})
        return
    end
    local sid = acc.server_id
    local g = GH.getGuild(sid, gid)
    if not g then
        r:reply(id, {ret = ERR(), guild_id = gid, op = op, need_lv = 0})
        return
    end
    if op == 2 then
        if g.apps then g.apps[tostring(acc.uid)] = nil end
        G_OfflineDB:markServerDirty(sid)
        r:reply(id, {ret = OK(), guild_id = gid, op = op})
        return
    end
    if myGuild(acc) then
        r:reply(id, {ret = ERR(), guild_id = gid, op = op, need_lv = 0})
        return
    end
    if g.rival then
        if (g.limit_st or 0) == 2 or GH.memberCount(sid, g) >= maxMember(g.level) then
            tip("Guild rival bot tidak menerima anggota baru")
            r:reply(id, {ret = ERR(), guild_id = gid, op = op, need_lv = 0})
            return
        end
        -- QA-C01: Materialisasi rival terbuka menjadi guild persisten saat pemain bergabung
        local data = serverData(sid)
        local newId = data.next_guild_id
        data.next_guild_id = newId + 1
        local ts = now(sid)
        local newBots = {}
        local cap = maxMember(g.level)
        for _, bpos in ipairs(g.bot_positions or {}) do
            if #newBots < cap - 1 then
                table.insert(newBots, bpos)
            end
        end
        local newG = ensureGuildFields({
            id = newId, name = g.name, icon = g.icon or 1, level = g.level or 1, exp = g.exp or 0,
            announcement = g.announcement or "", declaration = g.declaration or "",
            leader = g.leader or acc.uid, created = g.created or ts,
            limit_lv = g.limit_lv or 0, limit_st = 0, language = g.language or 0, day = today(sid),
            bots = newBots,
        })
        data.guilds[tostring(newId)] = newG
        joinGuild(acc, newG, GH.POS_MEMBER)
        local lp = profile(newG.leader)
        if lp and lp.name then
            GH.appendLog(newG, sid, 4, {{k = "name", v = lp.name}, {k = "position", v = tostring(GH.POS_LEADER)}}, newG.created)
        end
        GH.appendLog(newG, sid, 1, {{k = "name", v = accName(acc)}}, ts)
        G_OfflineDB:saveServer(sid)
        pushUserGuild(r, acc)
        pushGuildBase(r, acc)
        local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
        if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "guild") end
        r:reply(id, {ret = OK(), guild_id = newId, op = op, isJoinGuild = true})
        return
    end
    if GH.memberCount(sid, g) >= maxMember(g.level) or (g.limit_st or 0) == 2 then
        r:reply(id, {ret = ERR(), guild_id = gid, op = op, need_lv = 0})
        return
    end
    if (g.limit_lv or 0) > (acc.role.level or 1) then
        r:reply(id, {ret = ERR(), guild_id = gid, op = op, need_lv = g.limit_lv})
        return
    end
    if (g.limit_st or 0) == 0 then
        joinGuild(acc, g, GH.POS_MEMBER)
        GH.appendLog(g, sid, 1, {{k = "name", v = accName(acc)}})
        G_OfflineDB:saveServer(sid)
        pushUserGuild(r, acc)
        pushGuildBase(r, acc)
        local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
        if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "guild") end
        r:reply(id, {ret = OK(), guild_id = gid, op = op, isJoinGuild = true})
    else
        g.apps[tostring(acc.uid)] = now(sid)
        G_OfflineDB:saveServer(sid)
        r:reply(id, {ret = OK(), guild_id = gid, op = op, isJoinGuild = false})
    end
end

local function applicationMessage(sid, uid, t)
    local p = profile(uid)
    if not p then return nil end
    return {uid = uid, name = p.name or "", power = p.power or 0, offline = 0, base_id = p.base_id or 0,
            rank_lv = 0, level = p.level or 1, officer_level = p.officer_level or 0, avatar = 0,
            apply_time = t or now(sid), title_id = 0, head_frame_id = 0}
end

-- pelamar: akun User yang melamar + bot bebas (maks 5) selama kursi masih ada
local function applicants(sid, g)
    local list = {}
    for key, t in pairs(g.apps or {}) do
        local m = applicationMessage(sid, tonumber(key), t)
        if m then table.insert(list, m) end
    end
    table.sort(list, function(a, b) return a.uid < b.uid end)
    if GH.memberCount(sid, g) < maxMember(g.level) and Engine.isBotVisible() then
        for _, pos in ipairs(freeBotPositions(sid, GH.BOT_APPLICANTS)) do
            local m = applicationMessage(sid, botUidAt(sid, pos), now(sid) - pos * 37)
            if m then table.insert(list, m) end
        end
    end
    return list
end

local function onGetGuildApplication(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not g then
        r:reply(id, {ret = ERR()})
        return
    end
    r:reply(id, {ret = OK(), applications = applicants(acc.server_id, g)})
end

GH.OP_ACCEPT, GH.OP_REFUSE, GH.OP_AUTO_FILL = 1, 2, 3

local function onGuildCheckApplication(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local appId = tonumber(msg.application_id) or 0
    local op = math.floor(tonumber(msg.op) or 0)
    if not g or myPosition(acc, g) > GH.POS_ELDER then
        r:reply(id, {ret = ERR(), op = op, application_id = appId})
        return
    end
    local sid = acc.server_id
    if op == GH.OP_AUTO_FILL then
        local users, bots = GH.autoFill(sid, g.id)
        if users > 0 or bots > 0 then
            local logged = 0
            for i = #g.bots, 1, -1 do
                if logged >= 3 then break end
                local buid = botUidAt(sid, g.bots[i])
                local bp = buid and profile(buid)
                if bp and bp.name then
                    GH.appendLog(g, sid, 1, {{k = "name", v = bp.name}})
                    logged = logged + 1
                end
            end
        end
        if #(g.red_bags or {}) == 0 then
            local data = serverData(sid)
            g.red_bags = g.red_bags or {}
            for i = 1, 2 do
                local bid = (data.next_bag_id or 1)
                data.next_bag_id = bid + 1
                table.insert(g.red_bags, {
                    id = bid, cfg = 1, money = 200 + i * 100, sum = 10,
                    pos = (g.bots and g.bots[i]) or i, opened = {}, command = "",
                })
            end
            G_OfflineDB:saveServer(sid)
        end
        tip(string.format("Join Semua: +%d akun, +%d bot loyal (%d/%d)", users, bots, GH.memberCount(sid, g), maxMember(g.level)))
        r:reply(id, {ret = OK(), op = op, application_id = 0})
        pushGuildBase(r, acc)
        r:push(MessageIDConst.ID_S2C_GetGuildMember, {ret = OK(), members = membersMessage(sid, g, acc)}, {silent = true})
        r:push(MessageIDConst.ID_S2C_GetGuildApplication, {ret = OK(), applications = applicants(sid, g)}, {silent = true})
        return
    end
    local Cls = DBC()
    if op == GH.OP_REFUSE then
        if g.apps then g.apps[tostring(appId)] = nil end
        G_OfflineDB:markServerDirty(sid)
        r:reply(id, {ret = OK(), op = op, application_id = appId})
        pushGuildBase(r, acc)
        r:push(MessageIDConst.ID_S2C_GetGuildApplication, {ret = OK(), applications = applicants(sid, g)}, {silent = true})
        return
    end
    if GH.memberCount(sid, g) >= maxMember(g.level) then
        r:reply(id, {ret = 8105, op = op, application_id = appId})
        return
    end
    if Cls.isUserUid(appId) then
        local a = G_OfflineDB:getAccountByUid(appId)
        if not a or (a.guild_id or 0) > 0 then
            if g.apps then g.apps[tostring(appId)] = nil end
            r:reply(id, {ret = 8095, op = op, application_id = appId})
            return
        end
        joinGuild(a, g, GH.POS_MEMBER)
        GH.appendLog(g, sid, 1, {{k = "name", v = accName(a)}})
    elseif Cls.isBotUid(appId) then
        local pos = nil
        local p = permutation(sid)
        local claimed = claimedPositions(sid)
        for i = 1, #p do
            if not claimed[i] and Cls.makeBotUid(sid, p[i]) == appId then pos = i break end
        end
        if not pos then
            r:reply(id, {ret = 8103, op = op, application_id = appId})
            return
        end
        table.insert(ensureGuildFields(g).bots, pos)
        local bp = profile(appId)
        if bp and bp.name then GH.appendLog(g, sid, 1, {{k = "name", v = bp.name}}) end
        bump(sid)
    else
        r:reply(id, {ret = ERR(), op = op, application_id = appId})
        return
    end
    G_OfflineDB:saveServer(sid)
    r:reply(id, {ret = OK(), op = op, application_id = appId})
    pushGuildBase(r, acc)
    r:push(MessageIDConst.ID_S2C_GetGuildMember, {ret = OK(), members = membersMessage(sid, g, acc)}, {silent = true})
    r:push(MessageIDConst.ID_S2C_GetGuildApplication, {ret = OK(), applications = applicants(sid, g)}, {silent = true})
end

local function onGuildLeave(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not g or g.rival then
        r:reply(id, {ret = ERR()})
        return
    end
    local sid = acc.server_id
    if g.leader == acc.uid then
        -- serahkan ke akun User lain, kalau tidak ada guild bubar
        local nextUid = nil
        for key in pairs(g.members) do
            local uid = tonumber(key)
            if uid ~= acc.uid and (not nextUid or uid < nextUid) then nextUid = uid end
        end
        if nextUid then
            g.leader = nextUid
            g.members[tostring(nextUid)].pos = GH.POS_LEADER
            leaveGuild(acc, g)
            GH.appendLog(g, sid, 3, {{k = "name", v = accName(acc)}})
        else
            dismissGuild(sid, g)
            acc.guild_id = 0
            guildState(acc).leave_time = now(sid)
        end
    else
        leaveGuild(acc, g)
        GH.appendLog(g, sid, 3, {{k = "name", v = accName(acc)}})
    end
    G_OfflineDB:saveServer(sid)
    r:reply(id, {ret = OK()})
    pushUserGuild(r, acc)
    pushGuildBase(r, acc)
end

local function onGuildDismiss(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not g or g.rival or g.leader ~= acc.uid then
        r:reply(id, {ret = ERR()})
        return
    end
    dismissGuild(acc.server_id, g)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK()})
    pushUserGuild(r, acc)
    pushGuildBase(r, acc)
end

local function onGuildKick(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local uid = tonumber(msg.uid) or 0
    if not g or g.rival or myPosition(acc, g) > GH.POS_VICE or uid == acc.uid or uid == g.leader then
        r:reply(id, {ret = ERR(), uid = uid})
        return
    end
    local sid = acc.server_id
    local Cls = DBC()
    local done = false
    if Cls.isUserUid(uid) and g.members[tostring(uid)] then
        local a = G_OfflineDB:getAccountByUid(uid)
        if a then leaveGuild(a, g) else g.members[tostring(uid)] = nil end
        done = true
    elseif Cls.isBotUid(uid) then
        for i, pos in ipairs(g.bots) do
            if botUidAt(sid, pos) == uid then
                table.remove(g.bots, i)
                bump(sid)
                done = true
                break
            end
        end
    end
    if not done then
        r:reply(id, {ret = ERR(), uid = uid})
        return
    end
    local kp = profile(uid)
    if kp and kp.name then
        GH.appendLog(g, sid, 2, {{k = "name", v = kp.name}})
    end
    G_OfflineDB:saveServer(sid)
    r:reply(id, {ret = OK(), uid = uid, hasKickLimit = false, leftKickNum = 0})
    pushGuildBase(r, acc)
    r:push(MessageIDConst.ID_S2C_GetGuildMember, {ret = OK(), members = membersMessage(sid, g, acc)}, {silent = true})
end

local function onGuildPromote(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local uid = tonumber(msg.uid) or 0
    local op = math.floor(tonumber(msg.op) or 0)
    local m = g and not g.rival and g.members[tostring(uid)]
    if not m or myPosition(acc, g) ~= GH.POS_LEADER or op < GH.POS_VICE or op > GH.POS_MEMBER then
        r:reply(id, {ret = ERR(), uid = uid, op = op})
        return
    end
    local oldPos = m.pos or GH.POS_MEMBER
    m.pos = op
    local tp = profile(uid)
    if tp and tp.name then
        if op < oldPos then
            GH.appendLog(g, acc.server_id, 4, {{k = "name", v = tp.name}, {k = "position", v = tostring(op)}})
        elseif op > oldPos then
            GH.appendLog(g, acc.server_id, 5, {{k = "name", v = tp.name}, {k = "position", v = tostring(oldPos)}})
        end
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), uid = uid, op = op})
    pushGuildBase(r, acc)
    r:push(MessageIDConst.ID_S2C_GetGuildMember, {ret = OK(), members = membersMessage(acc.server_id, g, acc)}, {silent = true})
end

local function onGuildTransfer(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local uid = tonumber(msg.uid) or 0
    local m = g and not g.rival and g.members[tostring(uid)]
    if not m or g.leader ~= acc.uid then
        r:reply(id, {ret = ERR(), uid = uid})
        return
    end
    g.leader = uid
    m.pos = GH.POS_LEADER
    g.members[tostring(acc.uid)].pos = GH.POS_MEMBER
    local tp = profile(uid)
    if tp and tp.name then
        GH.appendLog(g, acc.server_id, 4, {{k = "name", v = tp.name}, {k = "position", v = tostring(GH.POS_LEADER)}})
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), uid = uid})
    pushGuildBase(r, acc)
    r:push(MessageIDConst.ID_S2C_GetGuildMember, {ret = OK(), members = membersMessage(acc.server_id, g, acc)}, {silent = true})
end

local function onSetGuildMessage(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local mtype = math.floor(tonumber(msg.type) or 1)
    if not g or g.rival or myPosition(acc, g) > GH.POS_VICE then
        r:reply(id, {ret = ERR(), type = mtype})
        return
    end
    if mtype == 1 then g.announcement = msg.content or "" else g.declaration = msg.content or "" end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), type = mtype, content = msg.content or ""})
    pushGuildBase(r, acc)
end

local function onChangeGuildOption(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not g or g.rival or myPosition(acc, g) > GH.POS_VICE then
        r:reply(id, {ret = ERR()})
        return
    end
    g.icon = math.floor(tonumber(msg.icon_id) or g.icon or 1)
    if msg.limit_type ~= nil then g.limit_st = math.floor(tonumber(msg.limit_type) or 0) end
    if msg.limit_level ~= nil then g.limit_lv = math.floor(tonumber(msg.limit_level) or 0) end
    if msg.language ~= nil then g.language = math.floor(tonumber(msg.language) or 0) end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), icon_id = g.icon, limit_type = g.limit_st, limit_level = g.limit_lv})
    pushGuildBase(r, acc)
end

local function onGuildChangeName(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local name = trimStr(msg.name or "")
    if not g or g.rival or g.leader ~= acc.uid or name == "" or nameTaken(acc.server_id, name, g.id) then
        r:reply(id, {ret = ERR()})
        return
    end
    g.name = name
    bump(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK()})
    pushGuildBase(r, acc)
    pushGuildBase(r, acc)
end

local function buildSystemNotify(sid, g)
    if not g then return {} end
    local raw = g.logs
    local out = {}
    if type(raw) == "table" and #raw > 0 then
        for _, entry in ipairs(raw) do
            local content = {}
            for _, p in ipairs(entry.c or {}) do
                table.insert(content, {
                    key = tostring(p.k or p.key or ""),
                    value = tostring(p.v ~= nil and p.v or (p.value or "")),
                    key_type = 0,
                    key_value = 0,
                })
            end
            table.insert(out, {
                sn_type = math.floor(tonumber(entry.t) or 1),
                content = content,
                time = math.floor(tonumber(entry.ts) or now(sid)),
            })
        end
        return out
    end
    -- Fallback seed untuk guild lama yang belum memiliki g.logs
    local curT = now(sid)
    local lp = profile(g.leader or 0)
    if lp and lp.name then
        table.insert(out, {
            sn_type = 4,
            content = {
                {key = "name", value = lp.name, key_type = 0, key_value = 0},
                {key = "position", value = tostring(GH.POS_LEADER), key_type = 0, key_value = 0},
            },
            time = math.max(1, (g.created or curT) + 5),
        })
        table.insert(out, {
            sn_type = 1,
            content = {{key = "name", value = lp.name, key_type = 0, key_value = 0}},
            time = math.max(1, g.created or (curT - 600)),
        })
    end
    local members = GH.getMembers(sid, g)
    local extra = 0
    for _, uid in ipairs(members) do
        if uid ~= g.leader and extra < 2 then
            local mp = profile(uid)
            if mp and mp.name then
                extra = extra + 1
                table.insert(out, 1, {
                    sn_type = 8,
                    content = {
                        {key = "name", value = mp.name, key_type = 0, key_value = 0},
                        {key = "id", value = "1", key_type = 0, key_value = 0},
                        {key = "prestige", value = "100", key_type = 0, key_value = 0},
                    },
                    time = math.max(1, curT - extra * 180),
                })
            end
        end
    end
    return out
end

local function onGetGuildSystemNotify(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, {ret = OK(), notify = {}})
        return
    end
    r:reply(id, {ret = OK(), notify = buildSystemNotify(acc.server_id, g)})
end

local function simpleMessage(sid, g)
    local lp = profile(g.leader or 0)
    local power = 0
    for _, x in ipairs(GH.listGuilds(sid)) do
        if x.id == g.id then power = x._power end
    end
    return {ret = OK(), guild_id = g.id, guild_name = g.name or "", guild_lv = g.level or 1, guild_flag = g.icon or 1,
            power = power, member_num = GH.memberCount(sid, g), notice = g.declaration or "",
            leader_id = g.leader or 0, leader_name = lp and lp.name or "", leader_base_id = lp and lp.base_id or 0,
            leader_officer_level = lp and lp.officer_level or 0, leader_avater_base_id = 0}
end

local function onGetGuildSimple(r, id, msg)
    local acc = cur()
    local g = acc and GH.getGuild(acc.server_id, msg.guild_id)
    if not g then
        r:reply(id, {ret = ERR()})
        return
    end
    r:reply(id, simpleMessage(acc.server_id, g))
end

local function onGetGuildByName(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local name = msg.guild_name or ""
    for _, g in ipairs(GH.listGuilds(acc.server_id)) do
        if g.name == name then
            r:reply(id, {ret = OK(), guild = GH.buildGuild(acc.server_id, g, acc)})
            return
        end
    end
    r:reply(id, {ret = ERR()})
end

-- Leaderboard Guild (menimpa RankHandler): Guild User + rival, cakupan seperti RankHandler
local function onGetGuildRank(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR()}, {silent = true})
        return
    end
    local servers, tagNames = RH().getScope(acc.server_id, Engine.RANK.GUILD)
    local all = {}
    for _, s in ipairs(servers) do
        if serverData(s) then
            GH.dailyTick(s)
            for _, g in ipairs(GH.listGuilds(s)) do
                local lp = profile(g.leader or 0)
                table.insert(all, {g = g, sid = s, info = {
                    guild_id = g.id, name = (tagNames and ("[" .. DBC().getServerName(s) .. "] ") or "") .. (g.name or ""),
                    leader_name = lp and lp.name or "", leader_office_level = lp and lp.officer_level or 0,
                    level = g.level or 1, base_id = g.icon or 1, avatar_base_id = 0,
                    member_count = GH.memberCount(s, g), title = 0, language = g.language or 0}})
            end
        end
    end
    table.sort(all, function(a, b)
        if a.info.level ~= b.info.level then return a.info.level > b.info.level end
        if a.g._power ~= b.g._power then return a.g._power > b.g._power end
        return a.info.guild_id < b.info.guild_id
    end)
    local list, selfRank, guildLevel = {}, 0, 0
    for i, e in ipairs(all) do
        e.info.rank = i
        if i <= 100 then table.insert(list, e.info) end
        if e.sid == acc.server_id and (acc.guild_id or 0) > 0 and e.g.id == acc.guild_id then
            selfRank, guildLevel = i, e.info.level
        end
    end
    r:reply(id, {ret = OK(), rank_list = list, self_rank = selfRank, guild_level = guildLevel})
end

-- -----------------------------------------------------------------------------
-- Guild Support (permintaan fragmen) - bot membantu 100%
-- -----------------------------------------------------------------------------
local function supportRow(helpId)
    local cfg = safeRequire("app.config.guild_support")
    local fragCfg = safeRequire("app.config.fragment")
    local Calc = safeRequire("app.offline.OfflinePowerCalc")
    local color = 4
    if fragCfg and fragCfg.get then
        local okf, frow = pcall(fragCfg.get, helpId)
        if okf and frow and tonumber(frow.color) then
            color = tonumber(frow.color)
        end
    elseif Calc and Calc.getHeroColor then
        local ok, c = pcall(Calc.getHeroColor, helpId)
        if ok and tonumber(c) then color = tonumber(c) end
    end
    local best = nil
    if cfg then
        for i = 1, cfg.length() do
            local row = cfg.indexOf(i)
            if row.color == color and (row.is_limited or 0) == 0 then best = row end
            if not best and row.color <= color then best = row end
        end
    end
    return best
end

local function helpState(acc)
    local h = G_OfflineDB:getModule(acc, "guild_help", nil)
    if type(h) ~= "table" then
        h = {}
        acc.modules.guild_help = h
    end
    local d = today(acc.server_id)
    if h.day ~= d then
        h.day = d
        h.list = {}
    end
    h.list = h.list or {}
    return h
end

local function helpList(acc)
    local list = {}
    for _, b in pairs(helpState(acc).list) do table.insert(list, b) end
    table.sort(list, function(a, b) return a.help_no < b.help_no end)
    return list
end

local function ensureBotHelps(sid, g)
    if not g or g.rival then return {} end
    local d = today(sid)
    if type(g.bot_helps) == "table" and g.bot_helps.day == d and type(g.bot_helps.entries) == "table" then
        local valid = true
        for _, e in pairs(g.bot_helps.entries) do
            if not e or not e.base or (tonumber(e.base.help_id) or 0) < 10000 then
                valid = false
                break
            end
        end
        if valid and (next(g.bot_helps.entries) ~= nil or #(g.bots or {}) == 0) then
            return g.bot_helps.entries
        end
    end
    local entries = {}
    -- ID fragmen hero Orange valid di app.config.fragment (color=5)
    local fragPool = {11501, 11502, 11503, 11504, 11505, 11506, 11507, 11508}
    local cnt = 0
    for i, pos in ipairs(g.bots or {}) do
        if cnt >= 4 then break end
        local buid = botUidAt(sid, pos)
        if buid then
            cnt = cnt + 1
            local fragId = fragPool[((cnt - 1 + d) % #fragPool) + 1]
            entries[tostring(buid)] = {
                uid = buid,
                base = {
                    help_no = 1,
                    help_id = fragId,
                    limit_max = 5,
                    already_help = 1 + ((i + d) % 2),
                    already_get = 0,
                    time = now(sid) - cnt * 600,
                },
            }
        end
    end
    g.bot_helps = {day = d, entries = entries}
    return entries
end

local function guildHelpFinishReward()
    local awards = {}
    local dropId = 501
    local pCfg = safeRequire("app.config.parameter")
    if pCfg and pCfg.get then
        local ok, row = pcall(pCfg.get, "guild_recourse_finish")
        if ok and row and tonumber(row.content) then
            dropId = tonumber(row.content)
        end
    end
    local dropCfg = safeRequire("app.config.drop")
    if dropCfg and dropCfg.get then
        local ok, drow = pcall(dropCfg.get, dropId)
        if ok and drow then
            for i = 1, 10 do
                local t = tonumber(drow["type_" .. i]) or 0
                local v = tonumber(drow["value_" .. i]) or 0
                local sz = tonumber(drow["size_" .. i]) or 0
                if t > 0 and sz > 0 then
                    table.insert(awards, {type = t, value = v, size = sz})
                end
            end
        end
    end
    if #awards == 0 then
        awards = {
            {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 5000},
            {type = Inv.TYPE_RESOURCE, value = GH.RES_CONTRIB, size = 50},
        }
    end
    return awards
end

local function onGetGuildHelp(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not g then
        r:reply(id, {ret = ERR()})
        return
    end
    local sid = acc.server_id
    -- Jika guild memiliki bot/anggota lain, penuhi permohonan pemain yang belum penuh
    local hasBots = g.rival or #(g.bots or {}) > 0 or GH.memberCount(sid, g) > 1
    if hasBots then
        local h = helpState(acc)
        local filled = false
        for _, b in pairs(h.list) do
            local lim = b.limit_max or 5
            if (b.already_help or 0) < lim then
                b.already_help = lim
                filled = true
            end
        end
        if filled then G_OfflineDB:saveServer(sid) end
    end
    local me = GH.buildMember(sid, g, acc.uid, acc)
    local members = {{member = me, help_base = helpList(acc)}}
    -- Sertakan juga permohonan anggota bot (dan akun user lain di guild) untuk tab Bantu/Donasi
    for key in pairs(g.members or {}) do
        local ouid = tonumber(key)
        if ouid and ouid ~= acc.uid then
            local oacc = G_OfflineDB:getAccountByUid(ouid)
            local olist = oacc and helpList(oacc) or {}
            if #olist > 0 then
                local om = GH.buildMember(sid, g, ouid, acc)
                if om then table.insert(members, {member = om, help_base = olist}) end
            end
        end
    end
    local botHelps = ensureBotHelps(sid, g)
    local buids = {}
    for k in pairs(botHelps) do table.insert(buids, tonumber(k)) end
    table.sort(buids)
    for _, buid in ipairs(buids) do
        local e = botHelps[tostring(buid)]
        if e and e.base and (e.base.already_help or 0) < (e.base.limit_max or 5) then
            local bm = GH.buildMember(sid, g, buid, acc)
            if bm then table.insert(members, {member = bm, help_base = {e.base}}) end
        end
    end
    r:reply(id, {ret = OK(), members = members})
end

local function onAppGuildHelp(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local no = math.floor(tonumber(msg.helpNo) or 0)
    local helpId = math.floor(tonumber(msg.helpId) or 0)
    if not g or no < 1 or no > 3 or helpId <= 0 then
        r:reply(id, {ret = ERR(), helpNo = no, helpId = helpId})
        return
    end
    local h = helpState(acc)
    if h.list[tostring(no)] then
        r:reply(id, {ret = ERR(), helpNo = no, helpId = helpId})
        return
    end
    local row = supportRow(helpId)
    local limit = (row and row.times) or 5
    -- bot guild langsung membantu penuh (100%)
    local hasBots = g.rival or #(g.bots or {}) > 0 or GH.memberCount(acc.server_id, g) > 1
    local base = {help_no = no, help_id = helpId, limit_max = limit, already_help = hasBots and limit or 0,
                  already_get = 0, time = now(acc.server_id)}
    h.list[tostring(no)] = base
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), helpNo = no, helpId = helpId, help_base = base})
end

local function onUseGuildHelp(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local no = math.floor(tonumber(msg.helpNo) or 0)
    local h = acc and helpState(acc)
    local base = h and h.list[tostring(no)]
    if not base or (base.already_help or 0) <= (base.already_get or 0) then
        r:reply(id, {ret = ERR(), helpNo = no})
        return
    end
    local n = base.already_help - base.already_get
    base.already_get = base.already_help
    local awards = {{type = Inv.TYPE_FRAGMENT, value = base.help_id, size = n}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    local s = guildState(acc)
    if base.already_get >= (base.limit_max or 1) then
        local doneCnt = 0
        for _, b in pairs(h.list) do
            if (b.already_get or 0) >= (b.limit_max or 1) then doneCnt = doneCnt + 1 end
        end
        s.finish_help_cnt = math.max(s.finish_help_cnt or 0, doneCnt)
        if g and not g.rival then
            local row = supportRow(base.help_id)
            local expGain = math.max(50, ((row and row.experience) or 20) * math.max(n, 1))
            local contribGain = (row and row.contribution) or 100
            addGuildPartProgress(g, 2, 1, expGain)
            g.today_contrib = (g.today_contrib or 0) + contribGain
            local m = g.members and g.members[tostring(acc.uid)]
            if m then
                m.contrib = (m.contrib or 0) + contribGain
                m.week = (m.week or 0) + contribGain
            end
            levelUp(g)
            GH.appendLog(g, acc.server_id, 9, {
                {k = "name", v = accName(acc)},
                {k = "prestige", v = tostring(expGain)},
            })
        end
    end
    local reply = {ret = OK(), helpNo = no, help_base = base, award = awards}
    G_OfflineDB:saveServer(acc.server_id)
    pushUserGuild(r, acc)
    pushGuildBase(r, acc)
    r:reply(id, reply)
end

local function onSurGuildHelp(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local targetUid = tonumber(msg.uid) or 0
    local helpNo = math.floor(tonumber(msg.helpNo) or 1)
    if not acc or not g or targetUid <= 0 then
        r:reply(id, {ret = ERR(), uid = targetUid, helpNo = helpNo})
        return
    end
    local sid = acc.server_id
    local s = guildState(acc)
    local targetBase = nil
    local botHelps = ensureBotHelps(sid, g)
    local be = botHelps[tostring(targetUid)]
    if be and be.base and be.base.help_no == helpNo then
        targetBase = be.base
    else
        local tAcc = G_OfflineDB:getAccountByUid(targetUid)
        if tAcc then
            targetBase = helpState(tAcc).list[tostring(helpNo)]
        end
    end
    if not targetBase or (targetBase.already_help or 0) >= (targetBase.limit_max or 5) then
        r:reply(id, {ret = ERR(), uid = targetUid, helpNo = helpNo})
        return
    end
    if (s.ask_help_cnt or 0) > 0 then
        s.ask_help_cnt = s.ask_help_cnt - 1
    else
        s.ask_help_buy = (s.ask_help_buy or 0) + 1
    end
    targetBase.already_help = (targetBase.already_help or 0) + 1
    local row = supportRow(targetBase.help_id)
    local contribGain = (row and row.contribution) or 100
    local expGain = math.max(50, ((row and row.experience) or 5) * 10)
    local awards = {{type = Inv.TYPE_RESOURCE, value = GH.RES_CONTRIB, size = contribGain}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    if not g.rival then
        addGuildPartProgress(g, 2, 1, expGain)
        g.today_contrib = (g.today_contrib or 0) + contribGain
        local m = g.members and g.members[tostring(acc.uid)]
        if m then
            m.contrib = (m.contrib or 0) + contribGain
            m.week = (m.week or 0) + contribGain
        end
        levelUp(g)
        g.donations = g.donations or {}
        table.insert(g.donations, {
            type_id = 1, uid = targetUid, time = now(sid),
            heroId = targetBase.help_id or 0, help_no = helpNo,
        })
        while #g.donations > 30 do table.remove(g.donations, 1) end
        GH.appendLog(g, sid, 9, {
            {k = "name", v = accName(acc)},
            {k = "prestige", v = tostring(expGain)},
        })
    end
    G_OfflineDB:saveServer(sid)
    pushUserGuild(r, acc)
    pushGuildBase(r, acc)
    r:reply(id, {ret = OK(), uid = targetUid, helpNo = helpNo, help_base = targetBase, award = awards})
end

local function onGuildHelpReward(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, {ret = ERR(), award = {}})
        return
    end
    local s = guildState(acc)
    local h = helpState(acc)
    local doneCnt = 0
    for _, b in pairs(h.list or {}) do
        if (b.already_get or 0) >= (b.limit_max or 1) then
            doneCnt = doneCnt + 1
        end
    end
    local finishCnt = math.max(s.finish_help_cnt or 0, doneCnt)
    if (s.get_help_reward or 0) == 1 or finishCnt < 3 then
        r:reply(id, {ret = ERR(), award = {}})
        return
    end
    local awards = guildHelpFinishReward()
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    s.finish_help_cnt = finishCnt
    s.get_help_reward = 1
    G_OfflineDB:saveServer(acc.server_id)
    pushUserGuild(r, acc)
    pushGuildBase(r, acc)
    r:reply(id, {ret = OK(), award = awards})
end

local function onGetGuildDonation(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local out = {}
    if g and type(g.donations) == "table" then
        for i = #g.donations, 1, -1 do
            local d = g.donations[i]
            local p = profile(d.uid or 0)
            table.insert(out, {
                type_id = d.type_id or 1,
                info = {
                    relation_id = d.uid or 0,
                    level = p and p.level or 1,
                    head_id = p and p.base_id or 101,
                    head_frame_id = 0,
                    name = p and p.name or "Anggota Sekte",
                    rank = p and p.officer_level or 0,
                },
                time = d.time or 0,
                heroId = d.heroId or 0,
                help_no = d.help_no or 1,
            })
        end
    end
    r:reply(id, {info = out})
end

local function onMultiSurGuildHelp(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, {ret = OK(), award = {}})
        return
    end
    local sid = acc.server_id
    local s = guildState(acc)
    local botHelps = ensureBotHelps(sid, g)
    local totalContrib, totalExp, helped = 0, 0, 0
    g.donations = g.donations or {}
    local ts = now(sid)
    for _, e in pairs(botHelps) do
        if (s.ask_help_cnt or 0) <= 0 then break end
        if e.base and (e.base.already_help or 0) < (e.base.limit_max or 5) then
            s.ask_help_cnt = s.ask_help_cnt - 1
            e.base.already_help = (e.base.already_help or 0) + 1
            local row = supportRow(e.base.help_id)
            totalContrib = totalContrib + ((row and row.contribution) or 100)
            totalExp = totalExp + math.max(50, ((row and row.experience) or 5) * 10)
            helped = helped + 1
            table.insert(g.donations, {
                type_id = 1, uid = e.uid or 0, time = ts,
                heroId = e.base.help_id or 0, help_no = e.base.help_no or 1,
            })
        end
    end
    while #g.donations > 30 do table.remove(g.donations, 1) end
    local awards = {}
    if totalContrib > 0 then
        awards = {{type = Inv.TYPE_RESOURCE, value = GH.RES_CONTRIB, size = totalContrib}}
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
        if not g.rival then
            addGuildPartProgress(g, 2, helped, totalExp)
            g.today_contrib = (g.today_contrib or 0) + totalContrib
            local m = g.members and g.members[tostring(acc.uid)]
            if m then
                m.contrib = (m.contrib or 0) + totalContrib
                m.week = (m.week or 0) + totalContrib
            end
            levelUp(g)
            GH.appendLog(g, sid, 9, {
                {k = "name", v = accName(acc)},
                {k = "prestige", v = tostring(totalExp)},
            })
        end
        G_OfflineDB:saveServer(sid)
        pushUserGuild(r, acc)
        pushGuildBase(r, acc)
    end
    r:reply(id, {ret = OK(), award = awards})
end

-- -----------------------------------------------------------------------------
-- Donasi / Check-in Guild
-- -----------------------------------------------------------------------------
local function onGuildDonate(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local did = math.floor(tonumber(msg.id) or 0)
    local cfg = safeRequire("app.config.guild_donate")
    local row = cfg and cfg.get(did)
    local s = acc and guildState(acc)
    if not g or g.rival or not row or (s.donate or 0) ~= 0 then
        r:reply(id, {ret = ERR(), id = did})
        return
    end
    if Inv.getAmount(acc, row.cost_type, row.cost_value) < (row.cost_size or 0) then
        r:reply(id, {ret = ERR(), id = did})
        return
    end
    local crit = Engine.rand(acc.uid + now(acc.server_id), 19) * 1000 < (row.crit or 0)
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, row.cost_type, row.cost_value, row.cost_size or 0)
    local contrib = crit and row.crit_contribution or row.contribution
    local awards = {{type = Inv.TYPE_RESOURCE, value = GH.RES_CONTRIB, size = contrib or 0}}
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    s.donate = did
    local expGain = (crit and row.crit_exp or row.exp) or 0
    g.exp = (g.exp or 0) + expGain
    g.today_exp = (g.today_exp or 0) + expGain
    g.today_contrib = (g.today_contrib or 0) + (contrib or 0)
    g.donate_point = (g.donate_point or 0) + (row.point or 1)
    local m = g.members[tostring(acc.uid)]
    if m then
        m.contrib = (m.contrib or 0) + (contrib or 0)
        m.week = (m.week or 0) + (contrib or 0)
    end
    levelUp(g)
    GH.appendLog(g, acc.server_id, 8, {
        {k = "name", v = accName(acc)},
        {k = "id", v = tostring(did)},
        {k = "prestige", v = tostring(expGain)},
    })
    G_OfflineDB:saveServer(acc.server_id)
    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
    if okDE and DE and DE.notifyProgress then
        pcall(DE.notifyProgress, r, acc, 50104, 1)
    end
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "guild") end
    r:reply(id, {ret = OK(), id = did, crit = crit, award = awards})
    pushUserGuild(r, acc)
    pushGuildBase(r, acc)
end

-- -----------------------------------------------------------------------------
-- Angpao (Red Bag) dari bot
-- -----------------------------------------------------------------------------
local function bagMessage(sid, g, bag, acc)
    local uid = bag.sender_uid or botUidAt(sid, bag.pos) or 0
    local p = profile(uid)
    local opened = bag.opened[tostring(acc.uid)] ~= nil
    local n = 0
    for _ in pairs(bag.opened) do n = n + 1 end
    return {id = bag.id, red_bag_id = bag.cfg, total_money = bag.money, user_id = uid, user_name = p and p.name or "",
            base_id = p and p.base_id or 0, avatar_base_id = 0, red_bag_state = opened and 2 or 3,
            red_bag_sum = bag.sum, red_bag_type = 1, command = bag.command or "", open_over = (n >= bag.sum) and 1 or 0,
            send_guild_id = g.id, head_frame_id = 0}
end

local function onGetGuildRedBagList(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local list = {}
    if g and not g.rival then
        for _, bag in ipairs(g.red_bags or {}) do
            table.insert(list, bagMessage(acc.server_id, g, bag, acc))
        end
    end
    r:reply(id, {ret = OK(), red_bag_list = list})
end

local function onOpenGuildRedBag(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local bagId = tonumber(msg.id) or 0
    local bag = nil
    for _, b in ipairs(g and g.red_bags or {}) do
        if b.id == bagId then bag = b end
    end
    if not bag then
        r:reply(id, {ret = ERR(), id = bagId})
        return
    end
    local sid = acc.server_id
    local first = 0
    local key = tostring(acc.uid)
    local n = 0
    for _ in pairs(bag.opened) do n = n + 1 end
    if not bag.opened[key] and n < bag.sum then
        local share = math.max(1, math.floor(bag.money / bag.sum * (0.5 + Engine.rand(acc.uid + bagId, 29))))
        bag.opened[key] = share
        first = 1
        local op = Inv.newOp(acc)
        Inv.add(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, share)
        Inv.flush(r, op)
        local s = guildState(acc)
        s.red_bag_cnt = (s.red_bag_cnt or 0) + 1
        s.red_bag_gold = (s.red_bag_gold or 0) + share
        G_OfflineDB:saveServer(sid)
    end
    local users = {}
    for k, money in pairs(bag.opened) do
        local p = profile(tonumber(k))
        table.insert(users, {user_id = tonumber(k), user_name = p and p.name or "", get_money = money})
    end
    table.sort(users, function(a, b) return a.user_id < b.user_id end)
    r:reply(id, {ret = OK(), id = bagId, count = bag.sum, red_bag_list = users, first_open = first})
    if first == 1 then
        pushUserGuild(r, acc)
    end
end

-- -----------------------------------------------------------------------------
-- Guild Celebrate / Jamuan Guild (35200..35208)
-- -----------------------------------------------------------------------------
local function onGuildCelebrateGetFoodMenu(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local t = now(acc.server_id)
    local s = guildState(acc)
    local foodMenu = {}
    local foodCfg = safeRequire("app.config.guild_celebrate_food")
    if foodCfg and foodCfg.length then
        local maxFood = math.min(foodCfg.length(), 12)
        for i = 1, maxFood do
            local row = foodCfg.indexOf(i)
            if row and row.id then
                table.insert(foodMenu, {id = row.id, max_score = 100, first_unlock_time = t - 3600})
            end
        end
    end
    local unlockBoxes = {}
    for k, v in pairs(s.celebrate_box_claimed or {}) do
        if v then
            local bid = tonumber(k)
            if bid then table.insert(unlockBoxes, bid) end
        end
    end
    table.sort(unlockBoxes)
    r:reply(id, {
        ret = OK(),
        food_menu = foodMenu,
        user_unlock_food = {},
        user_unlock_award_box = unlockBoxes,
        user_unlock_food_time = {},
        menu_reset_time = t + 86400,
    })
end

local function onGuildCelebrateOpenAwardBox(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    local s = guildState(acc)
    local boxId = tonumber(msg and (msg.box_id or msg.id)) or 1
    if s.celebrate_box_claimed[tostring(boxId)] then
        r:reply(id, {ret = OK(), awards = {}})
        return
    end
    s.celebrate_box_claimed[tostring(boxId)] = true
    local awards = {
        {type = Inv.TYPE_RESOURCE, value = GH.RES_CONTRIB, size = 300},
        {type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 50},
    }
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), awards = awards})
end

local function onGuildCelebrateChangeMenu(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    r:reply(id, {ret = OK(), target_menu_id = tonumber(msg.target_menu_id) or 0})
end

-- -----------------------------------------------------------------------------
-- PLAN FIX 18: GuildDungeon (31003/31005/31014) & GuildWar (35506..35521)
-- Menggunakan tabel GW agar GH.register tetap jauh di bawah batas 60 upvalue LuaJIT.
-- -----------------------------------------------------------------------------
local GW = {}

function GW.buildDungeonEnemy(acc, g, rankIdx)
    local myPow = tonumber(acc.role and acc.role.power) or 100000
    local enemyPow = math.max(math.floor(myPow * (0.45 + rankIdx * 0.08)), 50000)
    local baseIds = {7001, 1501, 2501, 3501, 4501, 1502}
    local heros = {}
    for slot = 1, 6 do
        table.insert(heros, {
            id = 880000 + rankIdx * 10 + slot,
            base_id = baseIds[slot],
            level = math.max(tonumber(acc.role and acc.role.level) or 60, 60),
            exp = 0,
            quality = 5,
            rank_lv = 8,
            awaken_level = 0,
            limit_level = 0,
            star_level = 3,
            normal_skill_lv = 1,
            anger_skill_lv = 1,
            instrument_active = 1,
            instrument_lv = 15,
            isFirst = (slot == 1),
        })
    end
    return {
        rank = rankIdx,
        dungeon = {
            user = {
                id = 88000000 + rankIdx,
                name = "Penjaga Sekte #" .. rankIdx,
                level = math.max(tonumber(acc.role and acc.role.level) or 60, 60),
                exp = 0,
                power = enemyPow,
                officer_level = 5,
                base_id = baseIds[((rankIdx - 1) % #baseIds) + 1],
                head_frame_id = 1,
            },
            heros = heros,
            equipments = {},
            battle_resources = {},
            treasures = {},
            embattle = {1, 2, 3, 4, 5, 6},
            guild_name = g and tostring(g.name or "") or "",
            guild_flag = g and (tonumber(g.icon) or 1) or 1,
            is_robot = true,
        },
    }
end

function GW.onGetGuildDungeon(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc then
        r:reply(id, {ret = ERR(), dungeons = {}, is_begin = false, is_end = false})
        return
    end
    local dungeons = {}
    for i = 1, 6 do
        table.insert(dungeons, GW.buildDungeonEnemy(acc, g, i))
    end
    r:reply(id, {ret = OK(), dungeons = dungeons, is_begin = true, is_end = false})
end

function GW.onGuildDungeonBattle(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, {ret = ERR(), battle_report = 0, rewards = {}})
        return
    end
    local sid = acc.server_id
    local t = now(sid)
    local targetUid = tonumber(msg.uid) or 88000001
    local targetRank = math.max((targetUid % 100), 1)
    local awards = {
        {type = Inv.TYPE_RESOURCE, value = GH.RES_CONTRIB, size = 500},
        {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 30000},
    }
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    local repId = (tonumber(acc.uid) or 1) * 10000 + (t % 10000)
    g.dungeon_records = type(g.dungeon_records) == "table" and g.dungeon_records or {}
    table.insert(g.dungeon_records, 1, {
        player_id = acc.uid,
        player_name = accName(acc),
        player_officer = tonumber(acc.role and acc.role.officer_level) or 0,
        target_rank = targetRank,
        target_id = targetUid,
        target_name = "Penjaga Sekte #" .. targetRank,
        target_officer = 5,
        is_win = true,
        report_id = repId,
        time = t,
    })
    while #g.dungeon_records > 30 do table.remove(g.dungeon_records) end
    g.dungeon_point = (tonumber(g.dungeon_point) or 0) + 100
    local m = g.members and g.members[tostring(acc.uid)]
    if m then
        m.dungeon_point = (tonumber(m.dungeon_point) or 0) + 100
        m.contrib = (tonumber(m.contrib) or 0) + 500
        m.week = (tonumber(m.week) or 0) + 500
    end
    GH.appendLog(g, sid, 9, {
        {k = "name", v = accName(acc)},
        {k = "prestige", v = "100"},
    })
    G_OfflineDB:markServerDirty(sid)
    G_OfflineDB:saveServer(sid)
    r:reply(id, {ret = OK(), battle_report = repId, rewards = awards})
end

function GW.onGetGuildDungeonRecord(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, {ret = OK(), members = {}, dungeon_record = {}, guild_dungeon_rank = {}, self_rank = 0, self_player_num = 0, self_guild_point = 0})
        return
    end
    local records = type(g.dungeon_records) == "table" and g.dungeon_records or {}
    local pt = tonumber(g.dungeon_point) or 0
    local rankList = {
        {guild_id = g.id, rank = 1, name = tostring(g.name or ""), point = pt, num = 1},
    }
    r:reply(id, {
        ret = OK(),
        members = {},
        dungeon_record = records,
        guild_dungeon_rank = rankList,
        self_rank = 1,
        self_player_num = 1,
        self_guild_point = pt,
    })
end

function GW.onGuildWarEnter(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR(), current_satege = 0, first_enter = 0})
        return
    end
    r:reply(id, {ret = OK(), current_satege = 1, first_enter = 1})
end

function GW.onGuildWarGetAllNode(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc then
        r:reply(id, {ret = ERR(), node_state = {}})
        return
    end
    local nodes = {}
    local okM, mapCfg = pcall(require, "app.config.guild_war_map")
    if okM and mapCfg and mapCfg.length then
        for i = 1, mapCfg.length() do
            local row = mapCfg.indexOf(i)
            if row then
                local okId, nid = pcall(function() return row.ID end)
                local okHp, hp = pcall(function() return row.hp end)
                if okId and tonumber(nid) then
                    table.insert(nodes, {
                        node_id = tonumber(nid),
                        hp = (okHp and tonumber(hp)) or 100000,
                        occupy_guild = g and tonumber(g.id) or 0,
                        occupy_guild_name = g and tostring(g.name or "") or "",
                        rank_info = g and {{guild_id = tonumber(g.id), guild_damage = 50000}} or {},
                    })
                end
            end
        end
    end
    r:reply(id, {ret = OK(), node_state = nodes})
end

function GW.onGuildWarQuit(r, id, msg)
    r:reply(id, {ret = OK()})
end

function GW.onGuildWarUserMove(r, id, msg)
    local acc = cur()
    local t = acc and now(acc.server_id) or os.time()
    r:reply(id, {ret = OK(), arrive_timestamp = t + 2, target_node = tonumber(msg.target_node) or 1})
end

function GW.onGuildWarUserAttack(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc then
        r:reply(id, {ret = ERR(), attack_type = 0, uid = 0, damage = 0, rewards = {}})
        return
    end
    local awards = {
        {type = Inv.TYPE_RESOURCE, value = GH.RES_CONTRIB, size = 300},
        {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 20000},
    }
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    if g then
        GH.appendLog(g, acc.server_id, 9, {
            {k = "name", v = accName(acc)},
            {k = "prestige", v = "150"},
        })
        G_OfflineDB:markServerDirty(acc.server_id)
        G_OfflineDB:saveServer(acc.server_id)
    end
    r:reply(id, {
        ret = OK(),
        attack_type = tonumber(msg.attack_type) or 1,
        uid = tonumber(msg.uid) or 0,
        damage = 50000,
        rewards = awards,
    })
end

function GW.onGuildWarUserChooseRebornNode(r, id, msg)
    r:reply(id, {ret = OK(), nodeID = tonumber(msg.nodeID or msg.node_id) or 1})
end

function GW.onGuildWarSetRallyPoint(r, id, msg)
    r:reply(id, {ret = OK()})
end

-- -----------------------------------------------------------------------------
-- PLAN FIX 23: Peti Tugas Sekte, PutGuildRedBag, GuildActive, LeaderImpeachment,
--              & GuildCelebrate lengkap (disimpan di tabel P23 agar aman upvalue)
-- -----------------------------------------------------------------------------
local P23 = {}

function P23.onGetGuildTaskReward(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local boxId = math.floor(tonumber(msg and msg.box_id) or 0)
    if not acc or not g or g.rival or boxId < 1 or boxId > 4 then
        r:reply(id, {ret = ERR(), box_id = boxId, rewards = {}})
        return
    end
    local s = guildState(acc)
    for _, cid in ipairs(s.total_exp_reward or {}) do
        if cid == boxId then
            r:reply(id, {ret = ERR(), box_id = boxId, rewards = {}})
            return
        end
    end
    local gmCfg = safeRequire("app.config.guild_mission")
    local dropCfg = safeRequire("app.config.drop")
    local row = nil
    if gmCfg and gmCfg.length then
        for i = 1, gmCfg.length() do
            local c = gmCfg.indexOf(i)
            if c and c.guild_level == (g.level or 1) and c.box_id == boxId then
                row = c
                break
            end
        end
    end
    local maxExp = math.max(1000, tonumber(g.today_max_exp) or (maxMember(g.level) * 100) or GH.TODAY_MAX_EXP)
    local needExp = row and math.floor(((row.need_exp_percen or 250) / 1000) * maxExp) or math.floor((boxId * 0.25) * maxExp)
    if (g.today_exp or 0) < needExp then
        r:reply(id, {ret = ERR(), box_id = boxId, rewards = {}})
        return
    end
    local awards = {}
    if row and dropCfg and dropCfg.get then
        local d = dropCfg.get(row.drop)
        if d then
            for k = 1, 5 do
                local t = d["type_" .. k]
                local v = d["value_" .. k]
                local sz = d["size_" .. k]
                if t and t > 0 and t ~= 99 and sz and sz > 0 then
                    table.insert(awards, {type = t, value = v, size = sz})
                end
            end
        end
    end
    if #awards == 0 then
        awards = {
            {type = Inv.TYPE_RESOURCE, value = GH.RES_CONTRIB, size = 200 * boxId},
            {type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 30 * boxId},
        }
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    table.insert(s.total_exp_reward, boxId)
    G_OfflineDB:saveServer(acc.server_id)
    pushUserGuild(r, acc)
    r:reply(id, {ret = OK(), box_id = boxId, rewards = awards})
end

function P23.onPutGuildRedBag(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc or not g or g.rival then
        r:reply(id, {ret = ERR(), id = tonumber(msg and msg.id) or 0})
        return
    end
    local sid = acc.server_id
    local data = serverData(sid)
    local reqId = tonumber(msg and msg.id) or 0
    local cmd = tostring((msg and msg.commond) or "")
    local bag = nil
    for _, b in ipairs(g.red_bags or {}) do
        if reqId > 0 and b.id == reqId then
            bag = b
            break
        end
    end
    if not bag then
        local bid = (reqId > 0) and reqId or (data.next_bag_id or 1)
        data.next_bag_id = math.max((data.next_bag_id or 1), bid + 1)
        bag = {
            id = bid, cfg = 1, money = 500, sum = 10,
            sender_uid = acc.uid, pos = 0, opened = {}, command = cmd,
        }
        g.red_bags = g.red_bags or {}
        table.insert(g.red_bags, 1, bag)
        while #g.red_bags > GH.RED_BAG_KEEP do
            table.remove(g.red_bags)
        end
    else
        bag.command = cmd
        bag.sender_uid = acc.uid
    end
    GH.appendLog(g, sid, 8, {
        {k = "name", v = accName(acc)},
        {k = "id", v = "1"},
        {k = "prestige", v = "100"},
    })
    G_OfflineDB:saveServer(sid)
    if MessageIDConst.ID_S2C_GuildRedBagRespondNew then
        r:push(MessageIDConst.ID_S2C_GuildRedBagRespondNew, {
            new_bag = bagMessage(sid, g, bag, acc),
        }, {silent = true})
    end
    pushUserGuild(r, acc)
    r:reply(id, {ret = OK(), id = bag.id})
end

function P23.buildActiveInfo(acc, g)
    local s = guildState(acc)
    local cfg = safeRequire("app.config.guild_active")
    local list = {}
    local activeDone = (g ~= nil) and ((s.donate or 0) > 0 or (g.today_exp or 0) > 0 or (s.finish_help_cnt or 0) > 0)
    if cfg and cfg.length then
        for i = 1, cfg.length() do
            local row = cfg.indexOf(i)
            if row and row.id then
                local claimed = s.guild_active_claimed[tostring(row.id)] == true
                local complete = activeDone or (row.award_type == 1)
                table.insert(list, {
                    baseId = row.id,
                    isComplete = complete,
                    isAward = claimed,
                })
            end
        end
    end
    return list
end

function P23.onGetGuildActiveInfo(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc then
        r:reply(id, {ret = ERR(), guild_active_info = {}})
        return
    end
    r:reply(id, {
        ret = OK(),
        guild_active_info = P23.buildActiveInfo(acc, g),
    })
end

function P23.onGainGuildActiveAward(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    local baseId = math.floor(tonumber(msg and msg.baseId) or 0)
    if not acc or not g or baseId <= 0 then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    local s = guildState(acc)
    if s.guild_active_claimed[tostring(baseId)] then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    local cfg = safeRequire("app.config.guild_active")
    local row = cfg and cfg.get and cfg.get(baseId)
    local awards = {}
    if row then
        for k = 1, 3 do
            local t = row["type" .. k]
            local v = row["value" .. k]
            local sz = row["size" .. k]
            if t and t > 0 and sz and sz > 0 then
                table.insert(awards, {type = t, value = v, size = sz})
            end
        end
    end
    if #awards == 0 then
        awards = {{type = Inv.TYPE_RESOURCE, value = GH.RES_CONTRIB, size = 200}}
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    s.guild_active_claimed[tostring(baseId)] = true
    G_OfflineDB:saveServer(acc.server_id)
    if MessageIDConst.ID_S2C_GetGuildActiveInfo then
        r:push(MessageIDConst.ID_S2C_GetGuildActiveInfo, {
            ret = OK(),
            guild_active_info = P23.buildActiveInfo(acc, g),
        }, {silent = true})
    end
    r:reply(id, {ret = OK(), awards = awards})
end

function P23.onLeaderImpeachment(r, id, msg)
    local acc = cur()
    local g = myGuild(acc)
    if not acc or not g or g.rival then
        r:reply(id, {ret = ERR()})
        return
    end
    if g.leader == acc.uid then
        tip("Kamu sudah menjadi Ketua Sekte!")
    else
        g.leader = acc.uid
        local m = g.members and g.members[tostring(acc.uid)]
        if m then m.pos = GH.POS_LEADER end
        G_OfflineDB:saveServer(acc.server_id)
        pushGuildBase(r, acc)
    end
    r:reply(id, {ret = OK()})
end

function P23.buildCelebrateUser(acc)
    local p = profile(acc.uid)
    return {
        uid = acc.uid,
        name = accName(acc),
        pos = {x = 640, y = 320},
        base_id = (p and p.base_id) or 101,
        title_id = 0,
        avatar_base_id = 0,
        last_touch_case_id = 0,
        award_times = 0,
        office_level = (p and p.officer_level) or 0,
        award_value = 0,
        last_touch_time = 0,
        food_award_times = 0,
        inScene = true,
        avatar_skin_id = 0,
        turn = false,
    }
end

function P23.onGuildCelebrateEnter(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local t = now(acc.server_id)
    local users = {P23.buildCelebrateUser(acc)}
    local ingredients = {}
    for iid = 1, 6 do
        table.insert(ingredients, {id = iid, count = 5})
    end
    r:reply(id, {
        ret = OK(),
        sceneInfo = {
            user_list = users,
            case_list = {},
        },
        ingredient_list = ingredients,
        start_time = t,
    })
end

function P23.onGuildCelebrateQuit(r, id, msg)
    r:reply(id, {ret = OK()})
end

function P23.onGuildCelebrateUserMove(r, id, msg)
    r:reply(id, {
        ret = OK(),
        pos = (msg and msg.pos) or {x = 640, y = 320},
        turn = (msg and msg.turn) == true,
    })
end

function P23.onGuildCelebrateUserTouch(r, id, msg)
    local acc = cur()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    r:reply(id, {
        ret = OK(),
        user = P23.buildCelebrateUser(acc),
        toush_result = {
            award_ingredient = {id = 1, count = 1},
        },
        touch_parameter = msg and msg.touch_parameter or {},
    })
end

function P23.onGuildCelebrateExpression(r, id, msg)
    local acc = cur()
    r:reply(id, {
        ret = OK(),
        expression_id = tonumber(msg and msg.expression_id) or 1,
        expression_type = tonumber(msg and msg.expression_type) or 1,
        uid = acc and acc.uid or 0,
    })
end

-- -----------------------------------------------------------------------------
-- Data login
-- -----------------------------------------------------------------------------
function GH.pushInitialData(r, acc)
    GH.dailyTick(acc.server_id)
    local g = myGuild(acc)   -- bersihkan guild_id basi
    r:push(MessageIDConst.ID_S2C_GetUserGuild, {ret = OK(), user_guild = GH.buildUserGuild(acc)}, {silent = true})
    r:push(MessageIDConst.ID_S2C_GetGuildBase, guildBaseMessage(acc), {silent = true})
    if g and MessageIDConst.ID_S2C_GetGuildActiveInfo then
        r:push(MessageIDConst.ID_S2C_GetGuildActiveInfo, {
            ret = OK(),
            guild_active_info = P23.buildActiveInfo(acc, g),
        }, {silent = true})
    end
end

function GH.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_GetGuildList", onGetGuildList)
    reg("ID_C2S_CreateGuild", onCreateGuild)
    reg("ID_C2S_QueryGuildMall", onQueryGuildMall)
    reg("ID_C2S_GetGuildBase", onGetGuildBase)
    reg("ID_C2S_GetUserGuild", onGetUserGuild)
    reg("ID_C2S_GetGuildMember", onGetGuildMember)
    reg("ID_C2S_GuildApplication", onGuildApplication)
    reg("ID_C2S_GetGuildApplication", onGetGuildApplication)
    reg("ID_C2S_GuildCheckApplication", onGuildCheckApplication)
    reg("ID_C2S_GuildLeave", onGuildLeave)
    reg("ID_C2S_GuildDismiss", onGuildDismiss)
    reg("ID_C2S_GuildKick", onGuildKick)
    reg("ID_C2S_GuildPromote", onGuildPromote)
    reg("ID_C2S_GuildTransfer", onGuildTransfer)
    reg("ID_C2S_SetGuildMessage", onSetGuildMessage)
    reg("ID_C2S_ChangeGuildOption", onChangeGuildOption)
    reg("ID_C2S_GuildChangeName", onGuildChangeName)
    reg("ID_C2S_GetGuildSystemNotify", onGetGuildSystemNotify)
    reg("ID_C2S_GetGuildSimple", onGetGuildSimple)
    reg("ID_C2S_GetGuildByName", onGetGuildByName)
    reg("ID_C2S_GetGuildRank", onGetGuildRank)
    reg("ID_C2S_GetGuildHelp", onGetGuildHelp)
    reg("ID_C2S_AppGuildHelp", onAppGuildHelp)
    reg("ID_C2S_UseGuildHelp", onUseGuildHelp)
    reg("ID_C2S_SurGuildHelp", onSurGuildHelp)
    reg("ID_C2S_GuildHelpReward", onGuildHelpReward)
    reg("ID_C2S_GetGuildDonation", onGetGuildDonation)
    reg("ID_C2S_MultiSurGuildHelp", onMultiSurGuildHelp)
    reg("ID_C2S_GuildDonate", onGuildDonate)
    reg("ID_C2S_GetGuildRedBagList", onGetGuildRedBagList)
    reg("ID_C2S_OpenGuildRedBag", onOpenGuildRedBag)
    reg("ID_C2S_GuildCelebrateGetFoodMenu", onGuildCelebrateGetFoodMenu)
    reg("ID_C2S_GuildCelebrateOpenAwardBox", onGuildCelebrateOpenAwardBox)
    reg("ID_C2S_GuildCelebrateChangeMenu", onGuildCelebrateChangeMenu)
    -- PLAN FIX 18: GuildDungeon & GuildWar
    reg("ID_C2S_GetGuildDungeon", GW.onGetGuildDungeon)
    reg("ID_C2S_GuildDungeonBattle", GW.onGuildDungeonBattle)
    reg("ID_C2S_GetGuildDungeonRecord", GW.onGetGuildDungeonRecord)
    reg("ID_C2S_GuildWarEnter", GW.onGuildWarEnter)
    reg("ID_C2S_GuildWarGetAllNode", GW.onGuildWarGetAllNode)
    reg("ID_C2S_GuildWarQuit", GW.onGuildWarQuit)
    reg("ID_C2S_GuildWarUserMove", GW.onGuildWarUserMove)
    reg("ID_C2S_GuildWarUserAttack", GW.onGuildWarUserAttack)
    reg("ID_C2S_GuildWarUserChooseRebornNode", GW.onGuildWarUserChooseRebornNode)
    reg("ID_C2S_GuildWarSetRallyPoint", GW.onGuildWarSetRallyPoint)
    -- PLAN FIX 23: Task Reward, PutRedBag, GuildActive, Impeachment, Celebrate Lengkap
    reg("ID_C2S_GetGuildTaskReward", P23.onGetGuildTaskReward)
    reg("ID_C2S_PutGuildRedBag", P23.onPutGuildRedBag)
    reg("ID_C2S_GetGuildActiveInfo", P23.onGetGuildActiveInfo)
    reg("ID_C2S_GainGuildActiveAward", P23.onGainGuildActiveAward)
    reg("ID_C2S_LeaderImpeachment", P23.onLeaderImpeachment)
    reg("ID_C2S_GuildCelebrateEnter", P23.onGuildCelebrateEnter)
    reg("ID_C2S_GuildCelebrateQuit", P23.onGuildCelebrateQuit)
    reg("ID_C2S_GuildCelebrateUserMove", P23.onGuildCelebrateUserMove)
    reg("ID_C2S_GuildCelebrateUserTouch", P23.onGuildCelebrateUserTouch)
    reg("ID_C2S_GuildCelebrateExpression", P23.onGuildCelebrateExpression)
end

return GuildHandler
