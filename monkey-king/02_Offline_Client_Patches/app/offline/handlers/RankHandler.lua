-- =============================================================================
-- RankHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_3 / Plan 8 : Leaderboard Top 100 (ComplexRankView & papan lain)
-- BATCH_3 / Plan 9 : Inspect pemain (GetUserBaseInfo / GetUserDetailInfo / Power Compare)
--
-- Request yang dilayani (lihat app/data/ComplexRankData.lua & UserBaseData.lua):
--   C2S_GetRank{rank_type}      -> S2C_GetRank{ret, rank_type, ranks[UserRankInfo], self_rank, value1, value2}
--        rank_type: 1 Level, 2 CP, 4 Tower, 10 Story, 25 Koleksi Hero, 26 Elite, 27 Pet Stage,
--                   31 Shie, 39 Gem Maze, 200000+towerId Battle Soul, 210000+n Theatre,
--                   100000+heroBaseId Single Hero, 240000+mountId Mount, 300002 CP Cross-Server
--   C2S_GetArenaTopInfo         -> S2C_GetArenaTopInfo (tab Arena; urutan sementara = CP,
--                                  diganti klasemen Arena asli oleh Batch 5 / Plan 13)
--   C2S_GetGuildRank            -> S2C_GetGuildRank (dari serverData.guilds; diisi Batch 5 / Plan 14)
--   C2S_GetUserBaseInfo         -> S2C_GetUserBaseInfo   (klik nama di leaderboard/chat)
--   C2S_GetUserDetailInfo       -> S2C_GetUserDetailInfo (Lihat Formasi & Power Compare/isPeek)
--
-- Cakupan papan:
--   * SEA-1..30            : akun User server tsb + 1.000 bot (bot disembunyikan jika BOT_OFF)
--   * 300002 (Cross)       : semua server AKTIF di cluster yang sama (1..15 normal / 16..30 fantasy)
--   * DEV-31 (Observatory) : semua server AKTIF SEA-1..30, nama diberi tag "[SEA-X] "
--   Nilai <= 0 tidak masuk papan. Urutan: value1 desc, value2 desc, User sebelum bot, uid asc.
-- =============================================================================

local RankHandler = {}

local Engine = require("app.offline.OfflineBotEngine")
local RT = Engine.RANK

RankHandler.TOP_N = 100

local function log(fmt, ...)
    print("[RankHandler] " .. string.format(fmt, ...))
end

local function DBClass()
    return require("app.offline.OfflineDB")
end

local function serverDisplayName(sid)
    local ok, SLM = pcall(require, "app.manager.ServerListManager")
    if ok and SLM and SLM.getOfflineServerName then
        return SLM.getOfflineServerName(sid)
    end
    return DBClass().getServerName(sid)
end

local function accName(acc)
    if acc.name and acc.name ~= "" then
        return acc.name
    end
    return "Slot #" .. tostring(acc.slot)
end

-- -----------------------------------------------------------------------------
-- Entri papan (bentuk seragam untuk User & bot)
-- -----------------------------------------------------------------------------
local function formationBaseIds(acc)
    local ids = {}
    local formation = acc.modules and acc.modules.formation
    local heroes = acc.modules and acc.modules.heroes
    local list = heroes and heroes.list or {}
    if formation and formation.hero_ids then
        for _, hid in ipairs(formation.hero_ids) do
            local h = list[tostring(hid)]
            if h and h.base_id then
                table.insert(ids, h.base_id)
            end
        end
    end
    return ids
end

function RankHandler.userEntry(acc, rankType)
    local v1, v2 = Engine.getUserValue(acc, rankType)
    local role = acc.role or {}
    return {
        kind = "user",
        uid = acc.uid,
        sid = acc.server_id,
        name = accName(acc),
        level = role.level or 1,
        officer_level = role.officer_level or 0,
        base_id = role.base_id or 0,
        power = role.power or 0,
        rank_lv = 0,
        heroes = formationBaseIds(acc),
        guild_id = acc.guild_id or 0,
        value1 = v1,
        value2 = v2,
        acc = acc,
        title = tonumber(role.title) or 0,                -- Batch 7 / Plan 21
        head_frame_id = tonumber(role.head_frame_id) or 0,
    }
end

function RankHandler.botEntry(bot, rankType, ctx)
    local v1, v2 = Engine.getBotValue(bot, rankType, ctx)
    local ids = {}
    for _, h in ipairs(bot.heroes) do
        table.insert(ids, h.base_id)
    end
    return {
        kind = "bot",
        uid = bot.uid,
        sid = bot.sid,
        name = bot.name,
        level = bot.level,
        officer_level = bot.officer_level,
        base_id = bot.base_id,
        power = bot.power,
        rank_lv = bot.rank_lv,
        heroes = ids,
        guild_id = 0,
        value1 = v1,
        value2 = v2,
        bot = bot,
        lazy_title = true,                                -- Title bot dievaluasi saat dibangun (Plan 21)
    }
end

-- true jika a berada di atas b
local function better(a, b)
    if a.value1 ~= b.value1 then
        return a.value1 > b.value1
    end
    if a.value2 ~= b.value2 then
        return a.value2 > b.value2
    end
    if a.kind ~= b.kind then
        return a.kind == "user"
    end
    return a.uid < b.uid
end
RankHandler.better = better

-- -----------------------------------------------------------------------------
-- Cakupan server
-- -----------------------------------------------------------------------------
-- return daftar sid, apakah nama perlu tag server
function RankHandler.getScope(sid, rankType)
    local db = G_OfflineDB
    if db:isDevServer(sid) then
        return db:getObservatoryServers(), true
    end
    if rankType == RT.CROSS_POWER then
        return db:getCrossServerCluster(sid), false
    end
    return {sid}, false
end

-- Semua entri bernilai > 0 di satu server (User + bot bila terlihat)
function RankHandler.collectServer(sid, rankType)
    local db = G_OfflineDB
    local list = {}
    for _, acc in pairs(db:getAccounts(sid)) do
        local e = RankHandler.userEntry(acc, rankType)
        if e.value1 > 0 then
            table.insert(list, e)
        end
    end
    if Engine.isBotVisible() then
        local cache = Engine.getServerBots(sid)
        if cache then
            local ctx = Engine.makeRankContext(sid, rankType)
            for _, bot in ipairs(cache.sorted) do
                local e = RankHandler.botEntry(bot, rankType, ctx)
                if e.value1 > 0 then
                    table.insert(list, e)
                end
            end
        end
    end
    return list
end

-- Papan lengkap: top (<= TOP_N entri terurut), myRank, myV1, myV2
function RankHandler.buildBoard(sid, rankType, acc, topN)
    topN = topN or RankHandler.TOP_N
    local servers, tagNames = RankHandler.getScope(sid, rankType)
    local myEntry = acc and RankHandler.userEntry(acc, rankType) or nil
    local merged = {}
    local myRank = 0
    local myInScope = false
    for _, s in ipairs(servers) do
        if acc and s == acc.server_id then
            myInScope = true
        end
    end
    local betterCount = 0
    for _, s in ipairs(servers) do
        local list = RankHandler.collectServer(s, rankType)
        table.sort(list, better)
        for i, e in ipairs(list) do
            if myInScope and myEntry and e.uid ~= myEntry.uid and better(e, myEntry) then
                betterCount = betterCount + 1
            end
            if i <= topN then
                table.insert(merged, e)
            end
        end
    end
    table.sort(merged, better)
    local top = {}
    for i = 1, math.min(topN, #merged) do
        local e = merged[i]
        e.rank = i
        e.tag = tagNames and ("[" .. DBClass().getServerName(e.sid) .. "] ") or ""
        top[i] = e
    end
    if myInScope and myEntry and myEntry.value1 > 0 then
        myRank = betterCount + 1
    end
    return top, myRank, myEntry and myEntry.value1 or 0, myEntry and myEntry.value2 or 0
end

-- -----------------------------------------------------------------------------
-- Builder pesan (skema cs.proto)
-- -----------------------------------------------------------------------------
-- Batch 7 / Plan 21: Title & Head Frame asli User / Bot (bukan hardcode 0)
local function entryTitleFrame(e)
    if e.title_cache == nil then
        if e.kind == "bot" then
            local t, f = Engine.getTitleFrame(e.uid)
            e.title_cache, e.frame_cache = t or 0, f or 0
        else
            e.title_cache, e.frame_cache = e.title or 0, e.head_frame_id or 0
        end
    end
    return e.title_cache, e.frame_cache
end
RankHandler.entryTitleFrame = entryTitleFrame

-- hero terbatas (emas / hero event) milik User untuk S2C_GetUserDetailInfo.limit_heros
local function userLimitHeros(acc)
    local list, seen = {}, {}
    local okG, GH = pcall(require, "app.offline.handlers.GachaHandler")
    local golden = {}
    if okG and GH and GH.pools then
        local okP, p = pcall(GH.pools)
        for _, id in ipairs(okP and p.golden or {}) do golden[id] = true end
        for _, id in ipairs(okP and p.hidden or {}) do golden[id] = true end
    end
    for _, h in pairs(acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}) do
        if golden[h.base_id] and not seen[h.base_id] then
            seen[h.base_id] = true
            table.insert(list, h.base_id)
        end
    end
    table.sort(list)
    return list
end

local function guildNameFor(sid, uid)
    local ok, GH = pcall(require, "app.offline.handlers.GuildHandler")
    if ok and GH and GH.getGuildNameOf then
        local okN, nm = pcall(GH.getGuildNameOf, sid, uid)
        if okN and type(nm) == "string" then return nm end
    end
    return ""
end

function RankHandler.buildSimpleUser(e)
    local t, fr = entryTitleFrame(e)
    local leader = tonumber(e.base_id) or 0
    if leader <= 0 then
        leader = 7001
    end
    return {
        user_id = e.uid,
        name = (e.tag or "") .. e.name,
        officer_level = e.officer_level,
        leader = leader,
        avatar_base_id = 0,
        avatar_skin_id = 0,
        title = t,
        level = e.level,
        power = e.power,
        guild_name = guildNameFor(e.sid, e.uid),
        guild_flag = 1,
        rank_lv = e.rank_lv or 0,
        head_frame_id = fr,
        heros = e.heroes,
        server_name = serverDisplayName(e.sid),
        server_id = e.sid,
        guild_id = e.guild_id or 0,
    }
end

local function buildSimpleHeroes(e)
    local list = {}
    if e.bot then
        for _, h in ipairs(e.bot.heroes) do
            table.insert(list, {hero_id = h.base_id, rank_lv = h.rank_lv, star_level = h.star_level})
        end
    elseif e.acc then
        local heroes = e.acc.modules and e.acc.modules.heroes
        local byId = heroes and heroes.list or {}
        local formation = e.acc.modules and e.acc.modules.formation
        for _, hid in ipairs(formation and formation.hero_ids or {}) do
            local h = byId[tostring(hid)]
            if h then
                table.insert(list, {hero_id = h.base_id, rank_lv = h.rank_lv or 0, star_level = h.star_level or 0})
            end
        end
    end
    return list
end

local function onGetRank(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local acc = db:getCurrentAccount()
    local rankType = math.floor(tonumber(msg.rank_type) or 0)
    if not acc or rankType <= 0 then
        r:reply(id, {ret = RET.RET_ERROR, rank_type = rankType}, {silent = true})
        return
    end
    local top, myRank, v1, v2 = RankHandler.buildBoard(acc.server_id, rankType, acc)
    local ranks = {}
    for i, e in ipairs(top) do
        ranks[i] = {
            user_info = RankHandler.buildSimpleUser(e),
            rank = e.rank,
            value1 = e.value1,
            value2 = e.value2,
        }
    end
    r:reply(id, {
        ret = RET.RET_OK,
        rank_type = rankType,
        ranks = ranks,
        self_rank = myRank,
        value1 = v1,
        value2 = v2,
    })
end

local function onGetArenaTopInfo(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local acc = db:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET.RET_ERROR}, {silent = true})
        return
    end
    local top, myRank = RankHandler.buildBoard(acc.server_id, RT.ARENA, acc)
    local list = {}
    for i, e in ipairs(top) do
        list[i] = {
            user_id = e.uid,
            rank = e.rank,
            name = (e.tag or "") .. e.name,
            base_id = e.base_id,
            power = e.power,
            avatar_base_id = 0,
            heros = buildSimpleHeroes(e),
            officer_level = e.officer_level,
            guild_name = "",
            title = (entryTitleFrame(e)),
            head_frame_id = select(2, entryTitleFrame(e)),
            level = e.level,
            is_robot = false,   -- true membuat client menerjemahkan nama lewat TextParameter
        }
    end
    r:reply(id, {
        ret = RET.RET_OK,
        user_list = list,
        user_arena_rank = myRank,
        power = acc.role.power or 0,
    })
end

-- Guild: data guild dibuat oleh Batch 5 / Plan 14 di serverData.guilds["id"].
-- Field dibaca defensif agar format akhir Batch 5 tetap kompatibel.
local function onGetGuildRank(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local acc = db:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET.RET_ERROR}, {silent = true})
        return
    end
    local servers, tagNames = RankHandler.getScope(acc.server_id, RT.GUILD)
    local guilds = {}
    for _, s in ipairs(servers) do
        local data = db:getServerData(s)
        for key, g in pairs(data and data.guilds or {}) do
            if type(g) == "table" then
                local members = g.member_count
                if not members and type(g.members) == "table" then
                    members = 0
                    for _ in pairs(g.members) do
                        members = members + 1
                    end
                end
                table.insert(guilds, {
                    guild_id = tonumber(g.id or g.guild_id or key) or 0,
                    name = (tagNames and ("[" .. DBClass().getServerName(s) .. "] ") or "") .. tostring(g.name or ""),
                    leader_name = tostring(g.leader_name or ""),
                    leader_office_level = tonumber(g.leader_office_level) or 0,
                    level = tonumber(g.level) or 1,
                    base_id = tonumber(g.flag or g.base_id) or 1,
                    avatar_base_id = 0,
                    member_count = tonumber(members) or 0,
                    title = 0,
                    language = 0,
                })
            end
        end
    end
    table.sort(guilds, function(a, b)
        if a.level ~= b.level then
            return a.level > b.level
        end
        if a.member_count ~= b.member_count then
            return a.member_count > b.member_count
        end
        return a.guild_id < b.guild_id
    end)
    local list, selfRank, guildLevel = {}, 0, 0
    for i, g in ipairs(guilds) do
        g.rank = i
        if i <= RankHandler.TOP_N then
            table.insert(list, g)
        end
        if acc.guild_id and acc.guild_id ~= 0 and g.guild_id == acc.guild_id then
            selfRank, guildLevel = i, g.level
        end
    end
    r:reply(id, {ret = RET.RET_OK, rank_list = list, self_rank = selfRank, guild_level = guildLevel})
end

-- -----------------------------------------------------------------------------
-- Plan 9 : Inspect pemain (User 10xxxxxx dari OfflineDB, bot 90xxxxxx dari OfflineBotEngine)
-- -----------------------------------------------------------------------------
-- Profil terpadu: {kind, uid, sid, name, base_id, level, officer_level, power,
--                  heroes = {{id, base_id, level, rank_lv, star_level, power, is_main}} (urut slot),
--                  arena_rank, story_star, tower_level, pet_tower_level}
local _heroPhotoPool = nil
local function heroPhotoPool()
    if _heroPhotoPool then return _heroPhotoPool end
    local pool = {}
    local ok, mod = pcall(require, "app.config.hero")
    if ok and mod and mod.length then
        for i = 1, mod.length() do
            local row = mod.indexOf(i)
            local id = tonumber(row and row.id) or 0
            if id >= 1000 and id < 9000 then
                table.insert(pool, id)
            end
        end
    end
    if #pool == 0 then
        pool = {1101, 1102, 1103, 1201, 1202, 1301, 1401, 2101, 2201, 3101, 3201, 4101}
    end
    _heroPhotoPool = pool
    return pool
end

local function buildBotActivePhotos(bot, targetCount)
    local photos, seen = {}, {}
    for _, h in ipairs(bot.heroes or {}) do
        local bid = tonumber(h.base_id) or 0
        if bid > 0 and not seen[bid] then
            seen[bid] = true
            table.insert(photos, {active_type = 1, active_id = bid, active_lv = 1})
        end
    end
    local pool = heroPhotoPool()
    local want = math.max(#photos, math.min(targetCount or 12, #pool))
    local start = ((tonumber(bot.index) or 1) * 7) % #pool
    for i = 1, #pool do
        if #photos >= want then break end
        local hid = pool[((start + i - 1) % #pool) + 1]
        if not seen[hid] then
            seen[hid] = true
            table.insert(photos, {active_type = 1, active_id = hid, active_lv = 1})
        end
    end
    return photos
end

local function buildUserActivePhotos(acc)
    local photos, seen = {}, {}
    local c = acc.modules and acc.modules.collection
    if c and type(c.hero_photo) == "table" then
        for k, v in pairs(c.hero_photo) do
            local hid = tonumber(k)
            if hid and v then
                seen[hid] = true
                table.insert(photos, {active_type = 1, active_id = hid, active_lv = 1})
            end
        end
    end
    local hlist = acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}
    for _, h in pairs(hlist) do
        local bid = tonumber(h.base_id) or 0
        if bid > 0 and not seen[bid] then
            seen[bid] = true
            table.insert(photos, {active_type = 1, active_id = bid, active_lv = 1})
        end
    end
    table.sort(photos, function(a, b) return a.active_id < b.active_id end)
    return photos
end

function RankHandler.getProfile(uid)
    local db = G_OfflineDB
    local Cls = DBClass()
    local kind, sid = Cls.parseUid(uid)
    if kind == "bot" then
        local bot = Engine.getBotByUid(uid)
        if not bot then
            return nil
        end
        local ctx = Engine.makeRankContext(bot.sid, RT.STORY_STAR)
        local story = Engine.getBotValue(bot, RT.STORY_STAR, ctx)
        local tower = Engine.getBotValue(bot, RT.TOWER, Engine.makeRankContext(bot.sid, RT.TOWER))
        local pet = Engine.getBotValue(bot, RT.PET_STAGE, Engine.makeRankContext(bot.sid, RT.PET_STAGE))
        local collect = Engine.getBotValue(bot, RT.HERO_COLLECT, Engine.makeRankContext(bot.sid, RT.HERO_COLLECT))
        local lv = math.max(tonumber(bot.level) or 1, 1)
        local idx = tonumber(bot.index) or 1
        if (tonumber(story) or 0) <= 0 then
            story = math.max(15, math.floor(lv * 10 + (idx % 25)))
        end
        if (tonumber(tower) or 0) <= 0 then
            tower = math.max(5, math.floor(lv * 1.4 + (idx % 12)))
        end
        if (tonumber(pet) or 0) <= 0 then
            pet = math.max(3, math.floor(lv * 0.7 + (idx % 10)))
        end
        local photoCnt = math.max(tonumber(collect) or 0, math.max(12, math.min(90, math.floor(lv * 0.55 + (idx % 8)))))
        local arenaRank = bot.power_rank or bot.index
        if RankHandler.arenaRankProvider then
            arenaRank = RankHandler.arenaRankProvider(bot.uid) or arenaRank
        end
        local title, frame = Engine.getTitleFrame(bot.uid)
        return {
            kind = "bot", uid = bot.uid, sid = bot.sid, name = bot.name, base_id = bot.base_id,
            level = bot.level, officer_level = bot.officer_level, power = bot.power,
            heroes = bot.heroes, arena_rank = arenaRank,
            guild_name = guildNameFor(bot.sid, bot.uid),
            story_star = story, tower_level = tower, pet_tower_level = pet,
            active_photo = buildBotActivePhotos(bot, photoCnt),
            title = title, head_frame_id = frame,
            limit_heros = bot.limit_heros or {},      -- Batch 7: hero event (formasi + pajangan)
        }
    elseif kind == "user" then
        local acc = db:getAccountByUid(uid)
        if not acc then
            return nil
        end
        local role = acc.role or {}
        local list = acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}
        local formation = acc.modules and acc.modules.formation
        local heroes = {}
        for _, hid in ipairs(formation and formation.hero_ids or {}) do
            local h = list[tostring(hid)]
            if h then
                table.insert(heroes, {
                    id = h.id, base_id = h.base_id, level = h.level or 1, rank_lv = h.rank_lv or 0,
                    star_level = h.star_level or 0, power = h.power or 0, is_main = h.is_main == true,
                })
            end
        end
        local arenaRank = 0
        if RankHandler.arenaRankProvider then
            -- Batch 5 / Plan 13: klasemen Arena asli (ArenaAndPvpHandler)
            arenaRank = RankHandler.arenaRankProvider(acc.uid) or 0
        elseif (role.power or 0) > 0 then
            local _, myRank = RankHandler.buildBoard(acc.server_id, RT.ARENA, acc, 1)
            arenaRank = myRank
        end
        local storyStar = tonumber((Engine.getUserProgress(acc, RT.STORY_STAR))) or 0
        if storyStar <= 0 and acc.modules and type(acc.modules.stages) == "table" then
            for _, st in pairs(acc.modules.stages) do
                storyStar = storyStar + (tonumber(st.star) or 0)
            end
        end
        local towerLv = tonumber((Engine.getUserProgress(acc, RT.TOWER))) or 0
        if towerLv <= 0 and acc.modules and type(acc.modules.tower) == "table" then
            towerLv = tonumber(acc.modules.tower.max_layer) or 0
        end
        local petLv = tonumber(acc.modules and acc.modules.pet_tower and acc.modules.pet_tower.total_count) or 0
        if petLv <= 0 then
            petLv = tonumber((Engine.getUserProgress(acc, RT.PET_STAGE))) or 0
        end
        return {
            kind = "user", uid = acc.uid, sid = acc.server_id, name = accName(acc), base_id = role.base_id or 0,
            level = role.level or 1, officer_level = role.officer_level or 0, power = role.power or 0,
            heroes = heroes, arena_rank = arenaRank,
            guild_name = guildNameFor(acc.server_id, acc.uid),
            story_star = storyStar,
            tower_level = towerLv,
            pet_tower_level = petLv,
            active_photo = buildUserActivePhotos(acc),
            acc = acc,
            title = tonumber(role.title) or 0, head_frame_id = tonumber(role.head_frame_id) or 0,
            limit_heros = userLimitHeros(acc),
        }
    end
    return nil
end

function RankHandler.buildBaseInfo(p)
    local heros, embattle = {}, {}
    for i, h in ipairs(p.heroes) do
        heros[i] = {hero_id = h.base_id, rank_lv = h.rank_lv or 0, star_level = h.star_level or 0}
        embattle[i] = i
    end
    return {
        ret = MessageErrorConst.RET_OK,
        user_id = p.uid,
        base_id = p.base_id,
        avatar_id = 0,
        avatar_base_id = 0,
        name = p.name,
        office_level = p.officer_level,
        level = p.level,
        power = p.power,
        guild_name = p.guild_name or "",
        is_friend = false,
        title_id = p.title or 0,
        heros = heros,
        head_frame_id = p.head_frame_id or 0,
        embattle = embattle,
        sid = p.sid,
        sname = serverDisplayName(p.sid),
        is_robot = false,
        avatar_skin_id = 0,
        openDay = G_OfflineDB:getServerDay(p.sid),
    }
end

function RankHandler.buildDetailInfo(p)
    local heros, formation, powers, embattle = {}, {}, {}, {}
    for i, h in ipairs(p.heroes) do
        heros[i] = {
            id = h.id,
            base_id = h.base_id,
            level = h.level or 1,
            exp = 0,
            rank_lv = h.rank_lv or 0,
            star_level = h.star_level or 0,
            isFirst = h.is_main == true,
        }
        formation[i] = h.id
        powers[i] = h.power or 0
    end
    for slot = #formation + 1, 6 do
        formation[slot] = 0
        powers[slot] = 0
    end
    for slot = 1, 6 do
        embattle[slot] = slot
    end
    if p.acc and p.acc.modules and p.acc.modules.formation and p.acc.modules.formation.embattle then
        embattle = p.acc.modules.formation.embattle
    end
    local roleFly = {
        level = (p.level and p.level >= 155) and 1 or 0,
        train_level = (p.level and p.level >= 155) and 1 or 0,
        train_id = 0,
        practice_level = (p.level and p.level >= 155) and 1 or 0,
        practice_id = 0,
        practice_exp = 0,
        practice_all_exp = 0,
    }
    return {
        user_id = p.uid,
        base_id = p.base_id,
        avatar_id = 0,
        avatar_base_id = 0,
        name = p.name,
        level = p.level,
        office_level = p.officer_level,
        heros = heros,
        formation = formation,
        equipments = {},
        team_resource = {},
        avatars = {},
        pets = {},
        silkbags = {},
        keepsakes = {},
        souls = {},
        magics = {},
        gems = {},
        gem_extras = {},
        battle_souls = {},
        god_soul = {},
        imt_artifacts = {},
        sup_treasures = {},
        superpower = {},
        totem = {},
        role_fly = roleFly,
        power = p.power,
        hero_powers = powers,
        active_photo = p.active_photo or {},
        guild_name = p.guild_name or "",
        arena_rank = p.arena_rank or 0,
        region_star = p.story_star or 0,
        tower_level = p.tower_level or 0,
        embattle = embattle,
        pet_tower_level = p.pet_tower_level or 0,
        head_frame_id = p.head_frame_id or 0,
        avatar_skin_id = 0,
        openDay = G_OfflineDB:getServerDay(p.sid),
    }
end

local function onGetUserBaseInfo(r, id, msg)
    local p = RankHandler.getProfile(tonumber(msg.user_id) or 0)
    if not p then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR}, {silent = true})
        return
    end
    r:reply(id, RankHandler.buildBaseInfo(p))
end

local function onGetUserDetailInfo(r, id, msg)
    local p = RankHandler.getProfile(tonumber(msg.user_id) or 0)
    if not p then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR}, {silent = true})
        return
    end
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        param = math.floor(tonumber(msg.param) or 0),
        isPeek = msg.isPeek == true,
        user = RankHandler.buildDetailInfo(p),
        server_id = p.sid,
        limit_heros = p.limit_heros or {},
    })
end

-- -----------------------------------------------------------------------------
-- PLAN FIX 26 (7E & 7F): RankShow (Tombol RANK Kanan-Atas) & Push LB Real-Time
-- -----------------------------------------------------------------------------
RankHandler.RANK_SHOW_TOP_N = 5
RankHandler.RANK_SHOW_DAILY_LIKES = 5

local function rankShowState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.rank_show
    if type(st) ~= "table" then
        st = {day = 0, like_left = RankHandler.RANK_SHOW_DAILY_LIKES, liked = {}, declaration = ""}
        acc.modules.rank_show = st
    end
    st.liked = type(st.liked) == "table" and st.liked or {}
    st.declaration = type(st.declaration) == "string" and st.declaration or ""
    local d = G_OfflineDB:getServerDay(acc.server_id)
    if st.day ~= d then
        st.day = d
        st.like_left = RankHandler.RANK_SHOW_DAILY_LIKES
        st.liked = {}
    end
    st.like_left = math.max(math.floor(tonumber(st.like_left) or 0), 0)
    return st
end

local function rankShowLikeStore(sid)
    local data = G_OfflineDB:getServerData(sid)
    if not data then return nil end
    if type(data.rank_show_likes) ~= "table" then
        data.rank_show_likes = {}
    end
    return data.rank_show_likes
end

local function getRankShowLikeCount(sid, uid, isBot)
    local store = rankShowLikeStore(sid)
    local key = tostring(uid)
    if store and store[key] ~= nil then
        return math.max(math.floor(tonumber(store[key]) or 0), 0)
    end
    if isBot then
        return 12 + (math.abs(tonumber(uid) or 0) % 39)
    end
    return 0
end

local function bumpRankShowLikeCount(sid, uid, isBot)
    local store = rankShowLikeStore(sid)
    local cur = getRankShowLikeCount(sid, uid, isBot) + 1
    if store then
        store[tostring(uid)] = cur
        G_OfflineDB:markServerDirty(sid)
    end
    return cur
end

local function buildRankShowInfos(acc, isCross)
    local rt = isCross and RT.CROSS_POWER or RT.USER_POWER
    local top = RankHandler.buildBoard(acc.server_id, rt, acc, RankHandler.RANK_SHOW_TOP_N)
    local infos = {}
    for i, e in ipairs(top) do
        local dec = ""
        if e.kind == "user" and e.acc and e.acc.modules and type(e.acc.modules.rank_show) == "table" then
            dec = tostring(e.acc.modules.rank_show.declaration or "")
        end
        infos[i] = {
            user_info = RankHandler.buildSimpleUser(e),
            rank = e.rank,
            like_num = getRankShowLikeCount(e.sid, e.uid, e.kind == "bot"),
            declaration = dec,
        }
    end
    return infos
end

local function onGetRankShowInfo(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR}, {silent = true})
        return
    end
    local st = rankShowState(acc)
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        infos = buildRankShowInfos(acc, false),
        today_like_num = st.like_left,
        add_like_num = 0,
    })
end

local function onGetCrossRankShowInfo(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR}, {silent = true})
        return
    end
    local st = rankShowState(acc)
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        infos = buildRankShowInfos(acc, true),
        today_like_num = st.like_left,
        add_like_num = 0,
    })
end

local function onLikeRankShow(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local RET = MessageErrorConst
    local likeUser = math.floor(tonumber(msg.like_user) or 0)
    if not acc or likeUser <= 0 then
        r:reply(id, {ret = RET.RET_ERROR, today_like_num = 0, like_user = likeUser, like_num = 0, awards = {}}, {silent = true})
        return
    end
    local st = rankShowState(acc)
    local key = tostring(likeUser)
    if st.like_left <= 0 or st.liked[key] then
        r:reply(id, {ret = RET.RET_ERROR, today_like_num = st.like_left, like_user = likeUser, like_num = 0, awards = {}}, {silent = true})
        return
    end
    local kind, parsedSid = DBClass().parseUid(likeUser)
    local targetSid = (parsedSid and parsedSid > 0) and parsedSid or (math.floor(tonumber(msg.like_sid) or 0))
    if targetSid <= 0 then
        targetSid = acc.server_id
    end
    st.like_left = st.like_left - 1
    st.liked[key] = true
    local newLikeNum = bumpRankShowLikeCount(targetSid, likeUser, kind == "bot")

    local Inv = require("app.offline.OfflineInventory")
    local awards = {
        {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000},
        {type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 50},
    }
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    if targetSid ~= acc.server_id then
        G_OfflineDB:saveServer(targetSid)
    end
    r:reply(id, {
        ret = RET.RET_OK,
        today_like_num = st.like_left,
        like_user = likeUser,
        like_num = newLikeNum,
        awards = awards,
    })
end

local function onSetRankShowDeclaration(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local RET = MessageErrorConst
    if not acc then
        r:reply(id, {ret = RET.RET_ERROR, declaration = ""}, {silent = true})
        return
    end
    local dec = tostring(msg.declaration or "")
    dec = string.gsub(dec, "^%s*(.-)%s*$", "%1")
    if #dec > 120 then
        dec = string.sub(dec, 1, 120)
    end
    local st = rankShowState(acc)
    st.declaration = dec
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = RET.RET_OK, declaration = dec})
end

function RankHandler.pushRankUpdate(r, acc, rankTypes)
    if not r or not acc or type(rankTypes) ~= "table" then return end
    local s2cId = MessageIDConst.ID_S2C_GetRank
    if not s2cId then return end
    for _, rankType in ipairs(rankTypes) do
        local rt = math.floor(tonumber(rankType) or 0)
        if rt > 0 then
            local top, myRank, v1, v2 = RankHandler.buildBoard(acc.server_id, rt, acc)
            local ranks = {}
            for i, e in ipairs(top) do
                ranks[i] = {
                    user_info = RankHandler.buildSimpleUser(e),
                    rank = e.rank,
                    value1 = e.value1,
                    value2 = e.value2,
                }
            end
            r:push(s2cId, {
                ret = MessageErrorConst.RET_OK,
                rank_type = rt,
                ranks = ranks,
                self_rank = myRank,
                value1 = v1,
                value2 = v2,
            }, {silent = true})
        end
    end
end

-- -----------------------------------------------------------------------------
function RankHandler.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_GetRank", onGetRank)
    reg("ID_C2S_GetArenaTopInfo", onGetArenaTopInfo)
    reg("ID_C2S_GetGuildRank", onGetGuildRank)
    reg("ID_C2S_GetUserBaseInfo", onGetUserBaseInfo)
    reg("ID_C2S_GetUserDetailInfo", onGetUserDetailInfo)
    reg("ID_C2S_GetRankShowInfo", onGetRankShowInfo)
    reg("ID_C2S_GetCrossRankShowInfo", onGetCrossRankShowInfo)
    reg("ID_C2S_LikeRankShow", onLikeRankShow)
    reg("ID_C2S_SetRankShowDeclaration", onSetRankShowDeclaration)
end

return RankHandler
