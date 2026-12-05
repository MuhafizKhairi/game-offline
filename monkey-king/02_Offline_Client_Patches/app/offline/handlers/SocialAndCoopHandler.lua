-- =============================================================================
-- SocialAndCoopHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_7 / Plan 20 : Teman & Stamina, Co-op tanpa matchmaking, Patroli Wilayah +
--                     Bantuan Kerusuhan (Riot), & Pinjam Hero (Mercenary) antar-akun
--
-- Berfungsi penuh walau User hanya punya 1 akun (rekan = akun User lain se-server,
-- lalu Bot Pendamping/Bot Sahabat deterministik dari OfflineBotEngine, 0 KB).
--
-- Teman (FriendData):
--   C2S_GetFriendList / RecommandFriend / AddFriend / ConfirmAddFriend / DelFriend
--   C2S_FriendPresent / GetFriendPresent / FriendSendAndGet
--   Daftar = semua akun User lain di server + 15 Bot Sahabat. Setiap hari (Server Day /
--   NEXTDAY) semua teman otomatis mengirim Stamina balik -> Daily Quest teman 100% beres.
-- Co-op (Team): C2S_CreateTeam -> slot rekan langsung terisi (akun User lain / Bot
--   Pendamping), semua siap -> tombol Start aktif. C2S_TeamOpReady / GetTeamList / LeaveTeam.
-- Wilayah (TerritoryData, territory_performance):
--   C2S_GetTerritory / AttackTerritory / PatrolTerritory / GetPatrolAward / GetAllPatrolAward
--   Kerusuhan (event_type 100): C2S_TerritoryForHelp -> langsung diredam teman/guild lokal
--   (2 assister), C2S_GetTerritoryRiotAward mencairkan hadiah. C2S_GetTerritoryForHelp
--   (riot teman) selalu kosong + C2S_TerritoryHelpRepressRiot dijawab hadiah kecil.
-- Mercenary: M.borrowHero(r, acc) menyalin hero terkuat Akun Utama (akun User ber-CP
--   tertinggi di server) sebagai hero pinjaman (mercenary_of = uid). Dipanggil Gift Code
--   MERCENARY (Plan 21). Pinjaman lama diganti, tidak bisa dipinjam dari diri sendiri.
-- =============================================================================

local M = {}

local Inv = require("app.offline.OfflineInventory")

M.BOT_FRIENDS = 15
M.FRIEND_MAX = 50                 -- parameter friend_number
M.FRIEND_GIFT_MAX = 30            -- parameter friend_gift (klaim stamina per hari)
M.FRIEND_GIFT_SPIRIT = 2          -- 精力 per hadiah teman
M.RIOT_EVENT_TYPE = 100           -- TerritoryConst.RIOT_TYPE_OPEN
M.NORMAL_EVENT_TYPE = 1
M.PATROL_PROFIT_TIME = 1800       -- territory_parameter patrol_profit_time
M.RIOT_CONTINUE = 7200
M.ASSIST_NUMS = 2                 -- TerritoryConst.ASSIT_NUMS
M.TEAM_SIZE = 3

local function log(fmt, ...)
    print("[SocialAndCoop] " .. string.format(fmt, ...))
end

local function RET()
    return MessageErrorConst
end

local function Engine()
    return require("app.offline.OfflineBotEngine")
end

local function DBC()
    return require("app.offline.OfflineDB")
end

local function cfgModule(name)
    local ok, m = pcall(require, "app.config." .. name)
    return ok and m or nil
end

local function cfgGet(mod, ...)
    if not mod then
        return nil
    end
    local ok, v = pcall(mod.get, ...)
    return ok and v or nil
end

local function field(cfg, key, default)
    if not cfg then
        return default
    end
    local ok, v = pcall(function() return cfg[key] end)
    if ok and v ~= nil then
        return v
    end
    return default
end

local function now(acc)
    return G_OfflineDB:getServerTime(acc.server_id)
end

local function serverDay(acc)
    local d = G_OfflineDB:getServerDay(acc.server_id)
    return d > 0 and d or 1
end

local function save(acc)
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
end

local function currentAcc(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR})
    end
    return acc
end

local function bump(acc, key, n)
    acc.modules.daily_stats = acc.modules.daily_stats or {}
    local s = acc.modules.daily_stats
    s[key] = (tonumber(s[key]) or 0) + (n or 1)
end

local function accName(acc)
    return (acc.name and acc.name ~= "") and acc.name or ("Slot #" .. tostring(acc.slot))
end

local function titleOf(uid)
    local okV, t, f = pcall(Engine().getTitleFrame, uid)
    if okV then
        return t or 0, f or 0
    end
    return 0, 0
end

-- =============================================================================
-- Kandidat rekan / teman: akun User lain (CP tertinggi dulu) lalu bot
-- =============================================================================
function M.otherAccounts(acc)
    local list = {}
    for _, a in pairs(G_OfflineDB:getAccounts(acc.server_id)) do
        if a.uid ~= acc.uid then
            table.insert(list, a)
        end
    end
    table.sort(list, function(a, b)
        local pa, pb = a.role and a.role.power or 0, b.role and b.role.power or 0
        if pa ~= pb then
            return pa > pb
        end
        return a.uid < b.uid
    end)
    return list
end

-- 15 Bot Sahabat tetap (posisi tersebar di klasemen CP, deterministik per server)
function M.botFriends(sid, n)
    local cache = Engine().getServerBots(sid)
    local list = {}
    if not cache then
        return list
    end
    n = math.min(n or M.BOT_FRIENDS, cache.count)
    local step = math.max(math.floor(cache.count / (n + 1)), 1)
    for i = 1, n do
        local bot = cache.bots[math.min(i * step, cache.count)]
        if bot then
            table.insert(list, bot)
        end
    end
    return list
end

-- Bot Pendamping co-op: bot dengan CP terdekat di bawah/atas User
function M.companionBots(acc, n)
    local cache = Engine().getServerBots(acc.server_id)
    local list = {}
    if not cache then
        return list
    end
    local my = acc.role and acc.role.power or 0
    local start = cache.count
    for pos, bot in ipairs(cache.sorted) do
        if bot.power <= my then
            start = pos
            break
        end
    end
    for k = 0, cache.count - 1 do
        local bot = cache.sorted[math.max(start - k, 1)]
        if bot and #list < n then
            local dup = false
            for _, b in ipairs(list) do
                if b.uid == bot.uid then dup = true end
            end
            if not dup then
                table.insert(list, bot)
            end
        end
        if #list >= n then
            break
        end
    end
    return list
end

-- =============================================================================
-- Teman
-- =============================================================================
function M.friendState(acc)
    acc.modules = acc.modules or {}
    local f = acc.modules.friend
    if type(f) ~= "table" then
        f = {}
        acc.modules.friend = f
    end
    f.added = f.added or {}
    f.removed = f.removed or {}
    f.black = f.black or {}
    local d = serverDay(acc)
    if f.day ~= d then
        f.day, f.sent, f.got, f.get_count = d, {}, {}, 0
    end
    f.sent = f.sent or {}
    f.got = f.got or {}
    f.get_count = f.get_count or 0
    return f
end

local function friendEntry(acc, who, f)
    local uid = who.uid
    local key = tostring(uid)
    local entry = {
        id = uid, vip = 0, avatar_base_id = 0, guild_name = "", friend_count = 0,
        present = not f.sent[key], getpresent = not f.got[key],   -- semua teman mengirim stamina tiap hari
        sname = DBC().getServerName(acc.server_id), avatar_skin_id = 0, sid = acc.server_id,
        group_tm = 0, group_count = 0, mine_id = 0, mine_pit_name = "", return_expire = 0,
    }
    entry.head_frame_id = select(2, titleOf(uid))
    if who.kind == "bot" then
        entry.name = who.name
        entry.level = who.level or 1
        entry.power = who.power or 0
        entry.base_id = who.base_id or 0
        entry.office_level = who.officer_level or 0
        local hour = math.floor(now(acc) / 3600)
        entry.online = (Engine().rand(who.seed, hour % 1000 + 77) < 0.35) and 0 or (600 + who.index * 37 % 7200)
        entry.vip = math.floor(who.strength * 10)
    else
        local a = who.acc
        entry.name = accName(a)
        entry.level = a.role.level or 1
        entry.power = a.role.power or 0
        entry.base_id = a.role.base_id or 0
        entry.office_level = a.role.officer_level or 0
        entry.vip = a.role.vip_level or 0
        local out = a.last_logout_time or 0
        entry.online = (out > 0) and math.max(now(acc) - out, 1) or 3600
    end
    return entry
end

-- daftar teman efektif: {kind, uid, ...}
function M.friendList(acc)
    local f = M.friendState(acc)
    local list, seen = {}, {}
    local function add(w)
        local key = tostring(w.uid)
        if not seen[key] and not f.removed[key] and not f.black[key] and #list < M.FRIEND_MAX then
            seen[key] = true
            table.insert(list, w)
        end
    end
    for _, a in ipairs(M.otherAccounts(acc)) do
        add({kind = "user", uid = a.uid, acc = a})
    end
    for _, bot in ipairs(M.botFriends(acc.server_id)) do
        add(bot)
    end
    for key in pairs(f.added) do
        local uid = tonumber(key)
        local bot = Engine().getBotByUid(uid)
        if bot then
            add(bot)
        else
            local a = G_OfflineDB:getAccountByUid(uid)
            if a and a.uid ~= acc.uid then
                add({kind = "user", uid = a.uid, acc = a})
            end
        end
    end
    return list
end

function M.buildFriendList(acc)
    local f = M.friendState(acc)
    local friends, black = {}, {}
    for _, w in ipairs(M.friendList(acc)) do
        table.insert(friends, friendEntry(acc, w, f))
    end
    for key in pairs(f.black) do
        local uid = tonumber(key)
        local bot = Engine().getBotByUid(uid)
        local a = (not bot) and G_OfflineDB:getAccountByUid(uid) or nil
        if bot then
            table.insert(black, friendEntry(acc, bot, f))
        elseif a then
            table.insert(black, friendEntry(acc, {kind = "user", uid = a.uid, acc = a}, f))
        end
    end
    return {ret = RET().RET_OK, friend = friends, blacklist = black, friend_req = {}, get_present_num = f.get_count,
            cnt = 0, recently_group = {}}
end

local function isFriend(acc, uid)
    for _, w in ipairs(M.friendList(acc)) do
        if w.uid == uid then
            return true
        end
    end
    return false
end

local function onGetFriendList(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildFriendList(acc))
        save(acc)
    end
end

local function onRecommandFriend(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local f = M.friendState(acc)
    local list = {}
    for _, bot in ipairs(M.companionBots(acc, 12)) do
        if not isFriend(acc, bot.uid) and #list < 6 then
            table.insert(list, friendEntry(acc, bot, f))
        end
    end
    r:reply(id, {ret = RET().RET_OK, friends = list})
end

local function findByName(acc, name)
    for _, a in pairs(G_OfflineDB:getAccounts(acc.server_id)) do
        if accName(a) == name and a.uid ~= acc.uid then
            return a.uid
        end
    end
    local cache = Engine().getServerBots(acc.server_id)
    for _, bot in ipairs(cache and cache.sorted or {}) do
        if bot.name == name then
            return bot.uid
        end
    end
    return nil
end

local function onAddFriend(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local f = M.friendState(acc)
    local ftype = tonumber(msg.friend_type) or 1
    local uid = tonumber(msg.uid) or 0
    if uid == 0 then
        uid = findByName(acc, tostring(msg.name or "")) or 0
    end
    if uid == 0 or uid == acc.uid then
        r:reply(id, {ret = RET().RET_ERROR, friend_type = ftype})
        return
    end
    local key = tostring(uid)
    if ftype == 2 then
        f.black[key] = true
        f.added[key] = nil
    else
        f.added[key] = true    -- teman offline langsung menerima
        f.removed[key] = nil
        f.black[key] = nil
    end
    r:reply(id, {ret = RET().RET_OK, friend_type = ftype, uid = uid})
    r:push(MessageIDConst.ID_S2C_GetFriendList, M.buildFriendList(acc))
    save(acc)
end

local function onConfirmAddFriend(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local uid = tonumber(msg.id) or 0
    if msg.accept and uid ~= 0 then
        M.friendState(acc).added[tostring(uid)] = true
    end
    r:reply(id, {ret = RET().RET_OK, accept = msg.accept == true, add_ret = {{id = uid, ret = RET().RET_OK, delete = true}},
                 id = uid, cnt = 0})
    save(acc)
end

local function onDelFriend(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local f = M.friendState(acc)
    local uid = tonumber(msg.id) or 0
    local ftype = tonumber(msg.friend_type) or 1
    if ftype == 2 then
        f.black[tostring(uid)] = nil
    else
        f.removed[tostring(uid)] = true
        f.added[tostring(uid)] = nil
    end
    r:reply(id, {ret = RET().RET_OK, id = uid, friend_type = ftype})
    save(acc)
end

-- kirim stamina ke 1 teman / semua (id 0). return daftar uid terkirim
function M.sendPresent(acc, uid)
    local f = M.friendState(acc)
    local sent = {}
    for _, w in ipairs(M.friendList(acc)) do
        local key = tostring(w.uid)
        if (uid == 0 or w.uid == uid) and not f.sent[key] then
            f.sent[key] = true
            table.insert(sent, w.uid)
        end
    end
    if #sent > 0 then
        bump(acc, "friend_present", #sent)
    end
    return sent
end

-- klaim stamina dari 1 teman / semua (id 0), dibatasi FRIEND_GIFT_MAX per hari
function M.getPresent(r, acc, uid)
    local f = M.friendState(acc)
    local got = {}
    for _, w in ipairs(M.friendList(acc)) do
        local key = tostring(w.uid)
        if (uid == 0 or w.uid == uid) and not f.got[key] and f.get_count < M.FRIEND_GIFT_MAX then
            f.got[key] = true
            f.get_count = f.get_count + 1
            table.insert(got, w.uid)
        end
    end
    if #got > 0 then
        local op = Inv.newOp(acc)
        Inv.add(acc, op, Inv.TYPE_RESOURCE, Inv.RES_SPIRIT, M.FRIEND_GIFT_SPIRIT * #got)
        Inv.flush(r, op)
        bump(acc, "friend_get", #got)
    end
    return got
end

local function onFriendPresent(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local sent = M.sendPresent(acc, tonumber(msg.id) or 0)
    r:reply(id, {ret = (#sent > 0) and RET().RET_OK or RET().RET_ERROR, id = sent})
    save(acc)
end

local function onGetFriendPresent(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local got = M.getPresent(r, acc, tonumber(msg.id) or 0)
    r:reply(id, {ret = (#got > 0) and RET().RET_OK or RET().RET_ERROR, uid = got})
    save(acc)
end

local function onFriendSendAndGet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local uid = tonumber(msg.id) or 0
    local sent = M.sendPresent(acc, uid)
    local got = M.getPresent(r, acc, uid)
    r:reply(id, {ret = RET().RET_OK, send_uids = sent, get_uids = got,
                 send_ret = (#sent > 0) and RET().RET_OK or RET().RET_ERROR,
                 present_ret = (#got > 0) and RET().RET_OK or RET().RET_ERROR})
    r:push(MessageIDConst.ID_S2C_GetFriendList, M.buildFriendList(acc))
    save(acc)
end

-- =============================================================================
-- Co-op Team: rekan langsung terisi, semua siap
-- =============================================================================
local function teamUser(who)
    local t, fr = titleOf(who.uid)
    if who.kind == "bot" then
        return {user_id = who.uid, base_id = who.base_id, avatar_base_id = 0, name = who.name,
                office_level = who.officer_level or 0, level = who.level or 1, power = who.power or 0,
                guild_name = "", title = t, head_frame_id = fr, avatar_skin_id = 0}
    end
    local a = who.acc
    return {user_id = a.uid, base_id = a.role.base_id or 0, avatar_base_id = 0, name = accName(a),
            office_level = a.role.officer_level or 0, level = a.role.level or 1, power = a.role.power or 0,
            guild_name = "", title = t, head_frame_id = fr, avatar_skin_id = 0}
end

-- rekan co-op: akun User lain dulu, lalu Bot Pendamping
function M.pickCompanions(acc, n)
    local list = {}
    for _, a in ipairs(M.otherAccounts(acc)) do
        if #list < n then
            table.insert(list, {kind = "user", uid = a.uid, acc = a})
        end
    end
    if #list < n then
        for _, bot in ipairs(M.companionBots(acc, n - #list)) do
            table.insert(list, bot)
        end
    end
    return list
end

function M.teamState(acc)
    acc.modules.team = acc.modules.team or {}
    return acc.modules.team
end

function M.buildTeam(acc, t)
    local members = {{user = teamUser({kind = "user", uid = acc.uid, acc = acc}), team_no = 1, isReady = t.ready ~= false,
                      assist = false, ticket_enough = true, autoReady = true, is_scene = false, award_times = 1}}
    for i, uid in ipairs(t.members or {}) do
        local bot = Engine().getBotByUid(uid)
        local who = bot or {kind = "user", uid = uid, acc = G_OfflineDB:getAccountByUid(uid)}
        if bot or who.acc then
            table.insert(members, {user = teamUser(who), team_no = i + 1, isReady = true, assist = false,
                                   ticket_enough = true, autoReady = true, is_scene = false, award_times = 1})
        end
    end
    return {team_id = t.team_id or 1, team_type = t.team_type or 1, team_target = t.team_target or 0,
            min_level = 1, max_level = 999, team_leader = acc.uid, members = members, is_scene = false}
end

local function onCreateTeam(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local t = M.teamState(acc)
    t.team_id = acc.uid % 100000 + 1
    t.team_type = tonumber(msg.team_type) or 1
    t.team_target = tonumber(msg.team_target) or 0
    t.ready = true
    t.members = {}
    for _, w in ipairs(M.pickCompanions(acc, M.TEAM_SIZE - 1)) do
        table.insert(t.members, w.uid)
    end
    local team = M.buildTeam(acc, t)
    r:reply(id, {ret = RET().RET_OK, team = {team = team, joinType = 2}})
    r:push(MessageIDConst.ID_S2C_UpdateTeamInfo, {update = team})
    bump(acc, "coop_team", 1)
    save(acc)
end

local function onTeamOpReady(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local t = M.teamState(acc)
    t.ready = msg.op ~= false
    r:reply(id, {ret = RET().RET_OK, op = t.ready, assist = msg.assist == true})
    if t.team_id then
        r:push(MessageIDConst.ID_S2C_UpdateTeamInfo, {update = M.buildTeam(acc, t)})
    end
end

local function onLeaveTeam(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local t = M.teamState(acc)
    local tid, ttype = t.team_id or 0, t.team_type or 0
    acc.modules.team = {}
    r:reply(id, {ret = RET().RET_OK})
    r:push(MessageIDConst.ID_S2C_UpdateTeamInfo, {del = tid, del_team_type = ttype})
    save(acc)
end

-- =============================================================================
-- Wilayah / Patroli / Kerusuhan
-- =============================================================================
local function terrParam(key, default)
    local mod = cfgModule("territory_parameter")
    if mod then
        for i = 1, mod.length() do
            local row = mod.indexOf(i)
            if row.key == key then
                return field(row, "content", default)
            end
        end
    end
    return default
end

local function patrolSeconds(ptype)
    local s = terrParam("patrol_choice_time" .. tostring(ptype), nil)
    local sec = s and tonumber(string.match(tostring(s), "^(%d+)")) or nil
    return sec or (4 * 3600 * math.max(ptype, 1))
end

function M.territoryState(acc)
    acc.modules = acc.modules or {}
    local t = acc.modules.territory
    if type(t) ~= "table" then
        t = {cities = {}, next_event = 1}
        acc.modules.territory = t
    end
    t.cities = t.cities or {}
    t.next_event = t.next_event or 1
    return t
end

local function cityCfg(id)
    return cfgGet(cfgModule("territory_performance"), id)
end

local function riotCfgFor(cityId, hierarchy)
    local mod = cfgModule("territory_riot")
    local best = nil
    if mod then
        for i = 1, mod.length() do
            local c = mod.indexOf(i)
            if (c.city_type or 1) == cityId and (c.hierarchy or 1) <= hierarchy then
                best = c
            end
        end
        if not best then
            best = mod.indexOf(math.min(math.max(hierarchy, 1), mod.length()))
        end
    end
    return best
end

local function buildEvent(e)
    return {id = e.id, territory_id = e.territory_id, time = e.time, info_id = e.info_id, event_type = e.event_type,
            is_repress = e.is_repress == true, for_help = e.for_help == true, is_award = e.is_award == true,
            assisters = e.assisters or {}, awards = e.awards or {}, trigger_time = e.time}
end

function M.buildTerritory(acc, cityId)
    local c = M.territoryState(acc).cities[tostring(cityId)]
    if not c then
        return {id = cityId}
    end
    local events = {}
    for _, e in ipairs(c.events or {}) do
        table.insert(events, buildEvent(e))
    end
    return {id = cityId, patrol_hero_base_id = c.hero or 0, patrol_type = c.patrol_type or 0,
            patrol_start = c.patrol_start or 0, patrol_end = c.patrol_end or 0, patrol_events = events, npcs = {}}
end

function M.buildTerritoryList(acc)
    local list = {}
    local ids = {}
    for key in pairs(M.territoryState(acc).cities) do
        table.insert(ids, tonumber(key))
    end
    table.sort(ids)
    for _, cid in ipairs(ids) do
        table.insert(list, M.buildTerritory(acc, cid))
    end
    return {ret = RET().RET_OK, territorys = list}
end

local function onGetTerritory(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildTerritoryList(acc))
    end
end

local function cityAwards(cfg, prefix, n)
    local list = {}
    for i = 1, n do
        local t = tonumber(field(cfg, prefix .. "_type" .. i, 0)) or 0
        local s = tonumber(field(cfg, prefix .. "_size" .. i, 0)) or 0
        if t > 0 and s > 0 then
            table.insert(list, {type = t, value = field(cfg, prefix .. "_value" .. i, 0), size = s})
        end
    end
    return list
end

-- membuka kota: CP >= fight_value * 0.6 (offline lebih ramah) atau kota sebelumnya terbuka
local function onAttackTerritory(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local cid = tonumber(msg.id) or 0
    local cfg = cityCfg(cid)
    local t = M.territoryState(acc)
    local pre = tonumber(field(cfg, "pre_id", 0)) or 0
    if not cfg or t.cities[tostring(cid)] or (pre > 0 and not t.cities[tostring(pre)]) then
        r:reply(id, {ret = RET().RET_ERROR, id = cid})
        return
    end
    t.cities[tostring(cid)] = {events = {}}
    local awards = cityAwards(cfg, "clearance_reward", 2)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    r:reply(id, {ret = RET().RET_OK, id = cid, battle_report_id = 0, awards = awards})
    r:push(MessageIDConst.ID_S2C_GetTerritory, M.buildTerritoryList(acc))
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS then
        if PS.bumpAimStat then PS.bumpAimStat(acc, "territory_occupy", 1, false) end
        if PS.sync then pcall(PS.sync, r, acc, "territory") end
    end
    save(acc)
end

-- jadwal event patroli: tiap PATROL_PROFIT_TIME 1 event normal; 1 kerusuhan di tengah patroli
local function genEvents(acc, cid, c, cfg)
    local t = M.territoryState(acc)
    local events = {}
    local dur = (c.patrol_end or 0) - (c.patrol_start or 0)
    local n = math.max(math.floor(dur / M.PATROL_PROFIT_TIME), 1)
    local evMod = cfgModule("territory_event")
    local evCount = evMod and evMod.length() or 0
    for i = 1, n do
        local info = evCount > 0 and ((cid * 7 + i * 13 + (c.patrol_start or 0)) % evCount + 1) or 1
        local ev = evMod and evMod.indexOf(info)
        local awards = {}
        if ev and (ev.event_reward_type or 0) > 0 then
            awards = {{type = ev.event_reward_type, value = ev.event_reward_value, size = ev.event_reward_size}}
        end
        table.insert(events, {id = t.next_event, territory_id = cid, time = c.patrol_start + i * M.PATROL_PROFIT_TIME,
                              info_id = ev and ev.id or info, event_type = M.NORMAL_EVENT_TYPE, awards = awards})
        t.next_event = t.next_event + 1
    end
    local riot = riotCfgFor(cid, math.max(c.patrol_type or 1, 1))
    if riot then
        local awards = {}
        for k = 1, 2 do
            local tp = tonumber(field(riot, "reward_type" .. k, 0)) or 0
            if tp > 0 then
                table.insert(awards, {type = tp, value = field(riot, "reward_value" .. k, 0), size = field(riot, "reward_size" .. k, 0)})
            end
        end
        table.insert(events, {id = t.next_event, territory_id = cid, time = c.patrol_start + math.floor(dur / 2),
                              info_id = riot.id, event_type = M.RIOT_EVENT_TYPE, awards = awards, assisters = {}})
        t.next_event = t.next_event + 1
    end
    return events
end

local function onPatrolTerritory(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local t = M.territoryState(acc)
    local rets = {}
    for _, p in ipairs(msg.patrols or {}) do
        local cid = tonumber(p.id) or 0
        local c = t.cities[tostring(cid)]
        local ptype = math.max(tonumber(p.patrol_type) or 1, 1)
        local cfg = cityCfg(cid)
        if c and cfg and (c.patrol_end or 0) == 0 then
            local start = now(acc)
            c.patrol_type = ptype
            c.patrol_start = start
            c.patrol_end = start + patrolSeconds(ptype)
            c.hero = tonumber(field(cfg, "hero_id", 0)) or 0
            c.events = genEvents(acc, cid, c, cfg)
            table.insert(rets, {ret = RET().RET_OK, id = cid, territory = M.buildTerritory(acc, cid)})
        else
            table.insert(rets, {ret = RET().RET_ERROR, id = cid})
        end
    end
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS then
        if #rets > 0 and PS.bumpAimStat then PS.bumpAimStat(acc, "territory_patrol", #rets, false) end
        if PS.sync then pcall(PS.sync, r, acc, "territory") end
    end
    r:reply(id, {ret = RET().RET_OK, patrolRets = rets})
    save(acc)
end

-- hadiah patroli (event normal yang sudah lewat + back_reward kota) ; kota kembali idle
local function collectPatrol(acc, cid, op)
    local t = M.territoryState(acc)
    local c = t.cities[tostring(cid)]
    local cfg = cityCfg(cid)
    if not c or not cfg or (c.patrol_end or 0) == 0 or now(acc) < c.patrol_end then
        return nil
    end
    local awards, other = cityAwards(cfg, "back_reward", 3), {}
    for _, e in ipairs(c.events or {}) do
        if e.event_type == M.NORMAL_EVENT_TYPE then
            for _, a in ipairs(e.awards or {}) do
                table.insert(other, a)
            end
        end
    end
    Inv.addAwards(acc, op, awards)
    Inv.addAwards(acc, op, other)
    -- kerusuhan yang sudah diredam tapi belum diklaim tetap disimpan agar bisa diklaim
    local keep = {}
    for _, e in ipairs(c.events or {}) do
        if e.event_type == M.RIOT_EVENT_TYPE and e.is_repress and not e.is_award then
            table.insert(keep, e)
        end
    end
    c.events, c.patrol_type, c.patrol_start, c.patrol_end = keep, 0, 0, 0
    return awards, other
end

local function onGetPatrolAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local cid = tonumber(msg.id) or 0
    local op = Inv.newOp(acc)
    local awards, other = collectPatrol(acc, cid, op)
    if not awards then
        r:reply(id, {ret = RET().RET_ERROR, id = cid})
        return
    end
    Inv.flush(r, op)
    bump(acc, "patrol", 1)
    r:reply(id, {ret = RET().RET_OK, id = cid, awards = awards, other_awards = other})
    save(acc)
end

local function onGetAllPatrolAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local op = Inv.newOp(acc)
    local ids, all, allOther = {}, {}, {}
    for key in pairs(M.territoryState(acc).cities) do
        local awards, other = collectPatrol(acc, tonumber(key), op)
        if awards then
            table.insert(ids, tonumber(key))
            for _, a in ipairs(awards) do table.insert(all, a) end
            for _, a in ipairs(other) do table.insert(allOther, a) end
        end
    end
    table.sort(ids)
    Inv.flush(r, op)
    r:reply(id, {ret = (#ids > 0) and RET().RET_OK or RET().RET_ERROR, id = ids, awards = all, other_awards = allOther})
    save(acc)
end

local function findEvent(acc, eventId)
    for key, c in pairs(M.territoryState(acc).cities) do
        for _, e in ipairs(c.events or {}) do
            if e.id == eventId then
                return e, tonumber(key)
            end
        end
    end
    return nil
end

-- pembantu kerusuhan: teman/anggota guild lokal (akun User lain + Bot Sahabat)
function M.riotAssisters(acc)
    local list = {}
    for _, w in ipairs(M.friendList(acc)) do
        if #list >= M.ASSIST_NUMS then
            break
        end
        local t, fr = titleOf(w.uid)
        if w.kind == "bot" then
            table.insert(list, {uid = w.uid, fname = w.name, office_level = w.officer_level or 0, base_id = w.base_id,
                                avatar_base_id = 0, head_frame_id = fr})
        else
            table.insert(list, {uid = w.uid, fname = accName(w.acc), office_level = w.acc.role.officer_level or 0,
                                base_id = w.acc.role.base_id or 0, avatar_base_id = 0, head_frame_id = fr})
        end
    end
    return list
end

-- "Minta Bantuan" -> kerusuhan langsung diredam
local function onTerritoryForHelp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local eid = tonumber(msg.event_id) or 0
    local e, cid = findEvent(acc, eid)
    if not e or e.event_type ~= M.RIOT_EVENT_TYPE or e.is_award then
        r:reply(id, {ret = RET().RET_ERROR, event_id = eid})
        return
    end
    e.for_help = true
    e.is_repress = true
    e.assisters = M.riotAssisters(acc)
    if #e.assisters < M.ASSIST_NUMS then
        -- tanpa teman sama sekali (server DEV tanpa bot): pasukan wilayah meredam sendiri
        e.assisters = e.assisters or {}
    end
    r:reply(id, {ret = RET().RET_OK, territory_id = cid, event_id = eid})
    r:push(MessageIDConst.ID_S2C_GetTerritory, M.buildTerritoryList(acc))
    bump(acc, "riot_help", 1)
    save(acc)
end

local function onGetTerritoryRiotAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local eid = tonumber(msg.event_id) or 0
    local e, cid = findEvent(acc, eid)
    if not e or e.event_type ~= M.RIOT_EVENT_TYPE or not e.is_repress or e.is_award then
        r:reply(id, {ret = RET().RET_ERROR, event_id = eid})
        return
    end
    e.is_award = true
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, e.awards or {})
    Inv.flush(r, op)
    r:reply(id, {ret = RET().RET_OK, territory_id = cid, event_id = eid, awards = e.awards or {}})
    save(acc)
end

local function onGetTerritoryForHelp(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, repress_count = tonumber(acc.modules.daily_stats and acc.modules.daily_stats.riot_help) or 0,
                     friend_riots = {}})
    end
end

local function onTerritoryHelpRepressRiot(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local awards = {{type = Inv.TYPE_RESOURCE, value = 12, size = 120}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    bump(acc, "riot_help", 1)
    r:reply(id, {ret = RET().RET_OK, friend_id = tonumber(msg.friend_id) or 0, territory_id = tonumber(msg.territory_id) or 0,
                 event_id = tonumber(msg.event_id) or 0, repress_count = tonumber(acc.modules.daily_stats.riot_help) or 0,
                 exp = 0, awards = awards, battle_report_id = 0})
    save(acc)
end

-- =============================================================================
-- Mercenary: pinjam 1 hero terkuat dari Akun Utama
-- =============================================================================
-- Akun Utama = akun User lain ber-CP tertinggi di server (selain akun aktif)
function M.mainAccountOf(acc)
    local others = M.otherAccounts(acc)
    return others[1]
end

function M.borrowHero(r, acc)
    local main = M.mainAccountOf(acc)
    if not main then
        return nil, "no_main"
    end
    local best = nil
    for _, h in pairs(main.modules and main.modules.heroes and main.modules.heroes.list or {}) do
        if not h.is_main and not h.mercenary_of and (not best or (h.power or 0) > (best.power or 0)) then
            best = h
        end
    end
    if not best then
        return nil, "no_hero"
    end
    local heroes = acc.modules.heroes
    local op = Inv.newOp(acc)
    -- ganti pinjaman lama (hero pinjaman tidak boleh dipakai di formasi setelah dikembalikan)
    local removed = {}
    for key, h in pairs(heroes.list) do
        if h.mercenary_of then
            heroes.list[key] = nil
            table.insert(removed, h.id)
        end
    end
    local f = acc.modules.formation
    if f and f.hero_ids then
        for i, hid in ipairs(f.hero_ids) do
            for _, rid in ipairs(removed) do
                if hid == rid then
                    f.hero_ids[i] = 0
                end
            end
        end
    end
    local h = Inv.createHero(acc, best.base_id, op)
    for _, k in ipairs({"level", "rank_lv", "star_level", "awaken_level", "limit_level", "normal_skill_lv",
                        "anger_skill_lv", "instrument_lv", "power"}) do
        h[k] = best[k]
    end
    h.mercenary_of = main.uid
    Inv.flush(r, op)
    if #removed > 0 then
        r:push(MessageIDConst.ID_S2C_OpObject, {user_id = acc.uid, hero = {delete = removed}})
        local LH = require("app.offline.handlers.LoginHandler")
        r:push(MessageIDConst.ID_S2C_GetFormation, LH.buildFormation(acc))
    end
    save(acc)
    log("mercenary uid %d meminjam hero %d dari %s", acc.uid, best.base_id, accName(main))
    return h, main
end

-- =============================================================================
-- Chat System (C2S_ChatRequest 30035 -> S2C_ChatRequest 30036 + S2C_Chat 30037)
-- =============================================================================
local function chatState(acc)
    acc.modules = acc.modules or {}
    local c = acc.modules.chat
    if type(c) ~= "table" then
        c = {next_id = 1, history = {}}
        acc.modules.chat = c
    end
    c.history = c.history or {}
    c.next_id = tonumber(c.next_id) or 1
    return c
end

local function onChatRequest(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local ch = tonumber(msg.channel) or 1
    local content = tostring(msg.content or "")
    local msgType = tonumber(msg.msg_type) or 1
    local st = chatState(acc)
    local midVal = st.next_id
    st.next_id = midVal + 1
    local titleId, frameId = titleOf(acc.uid)
    local role = acc.role or {}
    local t = now(acc)
    local sname = DBC().getServerName(acc.server_id)
    local chatPush = {
        channel = ch,
        sender = accName(acc),
        sender_id = acc.uid,
        base_id = tonumber(role.base_id) or 7001,
        avatar_base_id = 0,
        office_level = tonumber(role.officer_level) or 0,
        content = content,
        control = "",
        msg_id = midVal,
        msg_type = msgType,
        sender_title = titleId,
        parameter = msg.parameter or {},
        title = titleId,
        sender_head_frame_id = frameId,
        send_time = t,
        sender_level = tonumber(role.level) or 1,
        sender_power = tonumber(role.power) or 0,
        sender_server_name = sname,
        cross_sid = acc.server_id,
        is_notice = false,
        any_data = tostring(msg.any_data or ""),
        lang = (Lang and Lang.lang) or "",
        is_bullet = msg.is_bullet == true,
        sender_avartar_skin_id = 0,
        guild_name = "",
        guild_position = 0,
        role_fly_level = 0,
        return_expire = 0,
    }
    table.insert(st.history, {id = midVal, channel = ch, content = content, time = t})
    while #st.history > 50 do
        table.remove(st.history, 1)
    end
    r:reply(id, {ret = RET().RET_OK, channel = ch})
    if MessageIDConst.ID_S2C_Chat then
        r:push(MessageIDConst.ID_S2C_Chat, chatPush)
    end
    local okBC, BotChat = pcall(require, "app.offline.OfflineBotChatGenerator")
    if okBC and BotChat and BotChat.onPlayerChat then
        pcall(BotChat.onPlayerChat, acc, ch)
    end
    save(acc)
end

local function onChatGetSimpleMsg(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, msgs = {}})
    end
end

local function onChatGetMsg(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, msgs = {}})
    end
end

local function onLangChatGetMsg(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, msgs = {}})
    end
end

local function onChatMsgStatusUpdate(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK})
    end
end

local function onChatMsgDelete(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK})
    end
end

local function onEnterMine(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {
            ret = RET().RET_OK,
            mine_id = tonumber(msg.mine_id) or 1,
            mine_users = {},
            is_begin = true,
            is_end = true,
            group_id = 1,
        })
    end
end

local function onMineSeasonInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        local t = now(acc)
        r:reply(id, {
            seasonInfo = {
                season_id = 1,
                season_state = 1,
                start_time = math.max(1, t - 86400),
                end_time = t + 86400 * 30,
                servers = {},
            },
        })
    end
end

-- =============================================================================
-- Data awal & registrasi
-- =============================================================================
function M.pushInitialData(r, acc)
    M.friendState(acc)
    r:push(MessageIDConst.ID_S2C_GetFriendList, M.buildFriendList(acc))
end

function M.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_GetFriendList", onGetFriendList)
    reg("ID_C2S_RecommandFriend", onRecommandFriend)
    reg("ID_C2S_AddFriend", onAddFriend)
    reg("ID_C2S_ConfirmAddFriend", onConfirmAddFriend)
    reg("ID_C2S_DelFriend", onDelFriend)
    reg("ID_C2S_FriendPresent", onFriendPresent)
    reg("ID_C2S_GetFriendPresent", onGetFriendPresent)
    reg("ID_C2S_FriendSendAndGet", onFriendSendAndGet)
    reg("ID_C2S_CreateTeam", onCreateTeam)
    reg("ID_C2S_TeamOpReady", onTeamOpReady)
    reg("ID_C2S_LeaveTeam", onLeaveTeam)
    reg("ID_C2S_GetTerritory", onGetTerritory)
    reg("ID_C2S_AttackTerritory", onAttackTerritory)
    reg("ID_C2S_PatrolTerritory", onPatrolTerritory)
    reg("ID_C2S_GetPatrolAward", onGetPatrolAward)
    reg("ID_C2S_GetAllPatrolAward", onGetAllPatrolAward)
    reg("ID_C2S_TerritoryForHelp", onTerritoryForHelp)
    reg("ID_C2S_GetTerritoryRiotAward", onGetTerritoryRiotAward)
    reg("ID_C2S_GetTerritoryForHelp", onGetTerritoryForHelp)
    reg("ID_C2S_TerritoryHelpRepressRiot", onTerritoryHelpRepressRiot)
    reg("ID_C2S_ChatRequest", onChatRequest)
    reg("ID_C2S_ChatGetSimpleMsg", onChatGetSimpleMsg)
    reg("ID_C2S_ChatGetMsg", onChatGetMsg)
    reg("ID_C2S_LangChatGetMsg", onLangChatGetMsg)
    reg("ID_C2S_ChatMsgStatusUpdate", onChatMsgStatusUpdate)
    reg("ID_C2S_ChatMsgDelete", onChatMsgDelete)
    reg("ID_C2S_EnterMine", onEnterMine)
    reg("ID_C2S_MineSeasonInfo", onMineSeasonInfo)
end

return M
