-- =============================================================================
-- EndgameSystemsHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- PLAN FIX 17 : Aktivasi Penuh Seluruh Menu Endgame yang Tidak Bisa Dipencet:
--   Sub-Modul A : Spirit / Mount (MountTrain, MountDraw, MountGame, MountEquip,
--                 MountAlchemy, MountParadise / MountBox)
--   Sub-Modul B : Yuling — Holy Pet (GetPet, GetPetFormation, GetActivePetPhoto,
--                 PetEquip, PetRecycle/Glyph/Domain) & Titah Langit (ImmortalArtifact)
--   Sub-Modul C : Sihir / Spells / Magic (GetActHero, GetMagicInfo, Study/Upgrade/Equip/Clear/Reborn/Exchange/Correlative)
--   Sub-Modul D : Kartu Godlike / Avatar / Henshin (GetAvatar, GetActiveAvatarPhoto,
--                 EquipAvatar, EnhanceAvatar, LifeRank, Recycling, Skin, Reborn, ActivePhoto)
--   Sub-Modul E : Sukma / GodSoul / HeroSoul (GetGodSoulInfo, Equip, Clear, Lock, Upgrade,
--                 OneKey, StarUp, Compose, Merge, BlessEquip/Clear, Awakening, Reborn, Recycle)
--   Sub-Modul F : Artefak Purba / Dukun Purba / Wizard & Perkakas Wu (WizardGetInfo,
--                 WizardActive, TakeOn/TakeOffEquipment, LevelUp, Reborn, Awaken)
--
-- Semua handler adalah handler gameplay resmi yang berfungsi normal pada SEMUA server
-- (kosong/minimal secara alami di Lv.1 SEA-1..30, dan terisi penuh di TEST-32/33).
-- =============================================================================

local M = {}
local H = {} -- tabel handler agar aman dari batas 60 upvalue LuaJIT

local Inv = require("app.offline.OfflineInventory")

M.ENDGAME_BONUS_CAP = 1.50 -- batas tambahan CP endgame di luar ItemAndCollectionHandler

local function log(fmt, ...)
    print("[EndgameSystems] " .. string.format(fmt, ...))
end

local function RET()
    return MessageErrorConst
end

local function mid(name)
    return MessageIDConst[name]
end

local function cfgModule(name)
    local ok, m = pcall(require, "app.config." .. name)
    return ok and m or nil
end

local function cfgGet(mod, ...)
    if not mod or not mod.get then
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

local function num(cfg, key, default)
    return tonumber(field(cfg, key, default or 0)) or (default or 0)
end

local function serverNow(acc)
    if G_OfflineDB and G_OfflineDB.getServerTime and acc then
        return G_OfflineDB:getServerTime(acc.server_id)
    end
    return os.time()
end

local function serverDay(acc)
    if G_OfflineDB and G_OfflineDB.getServerDay and acc then
        return G_OfflineDB:getServerDay(acc.server_id)
    end
    return 1
end

local function save(acc)
    if G_OfflineDB and acc then
        G_OfflineDB:markServerDirty(acc.server_id)
        G_OfflineDB:saveServer(acc.server_id)
    end
end

local function currentAcc(r, id)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR}, {silent = true})
    end
    return acc
end

local function syncPower(r, acc)
    local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okH and HT and HT.syncPower then
        pcall(HT.syncPower, r, acc, nil)
    end
end

local function getCol(acc)
    local okIC, IC = pcall(require, "app.offline.handlers.ItemAndCollectionHandler")
    if okIC and IC and IC.col then
        return IC.col(acc)
    end
    return Inv.collection(acc)
end

local function nextUid(acc, bucket, offset)
    acc.modules = acc.modules or {}
    acc.modules.endgame_seq = acc.modules.endgame_seq or {}
    local seq = (tonumber(acc.modules.endgame_seq[bucket]) or 0) + 1
    acc.modules.endgame_seq[bucket] = seq
    return (tonumber(acc.uid) or 1) * 10000 + (offset or 1000) + seq
end

-- RNG deterministik lokal
local rngSeed = 71717
local function randInt(n)
    rngSeed = (rngSeed * 16807) % 2147483647
    return (rngSeed % math.max(n, 1)) + 1
end

-- =============================================================================
-- SUB-MODUL A : SPIRIT / MOUNT, MOUNT DRAW, MOUNT GAME, EQUIP, ALCHEMY, PARADISE
-- =============================================================================
local function mountExt(acc)
    acc.modules = acc.modules or {}
    local me = acc.modules.mount_ext
    if type(me) ~= "table" then
        me = {}
        acc.modules.mount_ext = me
    end
    me.equips = type(me.equips) == "table" and me.equips or {}
    me.equip_photos = type(me.equip_photos) == "table" and me.equip_photos or {}
    if type(me.alchemy) ~= "table" then
        me.alchemy = {}
    end
    me.alchemy.items = type(me.alchemy.items) == "table" and me.alchemy.items or {}
    if type(me.alchemy.junior) ~= "table" then
        me.alchemy.junior = {dropID = 1, surprise = 0, drawNum = 0, guarantee = 0}
    end
    if type(me.alchemy.senior) ~= "table" then
        me.alchemy.senior = {dropID = 2, surprise = 0, drawNum = 0, guarantee = 0}
    end
    if type(me.game) ~= "table" then
        me.game = {}
    end
    me.game.stage = math.max(tonumber(me.game.stage) or 1, 1)
    me.game.start_time = tonumber(me.game.start_time) or serverNow(acc)
    me.game.dur_time = tonumber(me.game.dur_time) or 0
    me.game.daily_max = tonumber(me.game.daily_max) or 10
    me.game.his_max = type(me.game.his_max) == "table" and me.game.his_max or {}
    me.game.history = type(me.game.history) == "table" and me.game.history or {}
    me.game.levels = type(me.game.levels) == "table" and me.game.levels or {}
    me.game.afk_times = type(me.game.afk_times) == "table" and me.game.afk_times or {}

    if type(me.draw) ~= "table" then
        me.draw = {}
    end
    me.draw.last_pool = math.max(tonumber(me.draw.last_pool) or 1, 1)
    me.draw.wish = type(me.draw.wish) == "table" and me.draw.wish or {}
    local today = serverDay(acc)
    if me.draw.today_day ~= today then
        me.draw.today_day = today
        me.draw.today_cnt = 0
        for _, wp in pairs(me.draw.wish) do
            if type(wp) == "table" then
                wp.wishHit = false
            end
        end
    end
    me.draw.today_cnt = tonumber(me.draw.today_cnt) or 0

    if type(me.box) ~= "table" then
        me.box = {}
    end
    me.box.act_id = math.max(tonumber(me.box.act_id) or 1, 1)
    me.box.sub_id = math.max(tonumber(me.box.sub_id) or 1, 1)
    me.box.cur_layer = math.max(tonumber(me.box.cur_layer) or 1, 1)
    me.box.season = tonumber(me.box.season) or 0
    me.box.cells = type(me.box.cells) == "table" and me.box.cells or {}
    me.box.tasks = type(me.box.tasks) == "table" and me.box.tasks or {}
    me.box.pass_awards = type(me.box.pass_awards) == "table" and me.box.pass_awards or {}
    me.box.daily_awards = type(me.box.daily_awards) == "table" and me.box.daily_awards or {}
    return me
end

function M.buildMountMgr(acc)
    local c = getCol(acc)
    local mounts, keys = {}, {}
    for k in pairs(c.mounts or {}) do
        table.insert(keys, tonumber(k))
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local m = c.mounts[tostring(k)]
        if m then
            table.insert(mounts, Inv.buildMount(m))
        end
    end
    local posList, pKeys = {}, {}
    for k in pairs(c.mount_pos or {}) do
        table.insert(pKeys, tonumber(k))
    end
    table.sort(pKeys)
    for _, k in ipairs(pKeys) do
        local midVal = tonumber(c.mount_pos[tostring(k)]) or 0
        if midVal > 0 then
            table.insert(posList, {pos = k, id = midVal})
        end
    end
    local photos, seen = {}, {}
    for k, v in pairs(c.mount_photos or {}) do
        local pid = tonumber(k)
        if pid and pid > 0 and v and not seen[pid] then
            seen[pid] = true
            table.insert(photos, pid)
        end
    end
    for _, m in ipairs(mounts) do
        if m.base_id > 0 and not seen[m.base_id] then
            seen[m.base_id] = true
            table.insert(photos, m.base_id)
        end
    end
    table.sort(photos)
    return {mounts = mounts, mount_pos = posList, mount_photos = photos}
end

local function ensureMountDrawPools(acc)
    local me = mountExt(acc)
    local dsCfg = cfgModule("mount_draw_season")
    local poolIds = {}
    if dsCfg and dsCfg.length then
        for i = 1, dsCfg.length() do
            local row = dsCfg.indexOf(i)
            local pid = num(row, "id", 0)
            if pid > 0 then
                table.insert(poolIds, pid)
            end
        end
    end
    if #poolIds == 0 then
        poolIds = {1, 2, 3}
    end
    table.sort(poolIds)
    for _, pid in ipairs(poolIds) do
        local key = tostring(pid)
        if type(me.draw.wish[key]) ~= "table" then
            me.draw.wish[key] = {
                pool = pid,
                wishMount = 0,
                wishHit = false,
                wishNoHitNum = 0,
                failTimes = 0,
                totalDrawCnt = 0,
            }
        else
            me.draw.wish[key].pool = pid
        end
    end
    return me.draw, poolIds
end

function M.buildMountDrawMgr(acc)
    local draw, poolIds = ensureMountDrawPools(acc)
    local wish = {}
    for _, pid in ipairs(poolIds) do
        local w = draw.wish[tostring(pid)]
        table.insert(wish, {
            pool = pid,
            wishMount = tonumber(w.wishMount) or 0,
            wishHit = w.wishHit == true,
            wishNoHitNum = tonumber(w.wishNoHitNum) or 0,
            failTimes = tonumber(w.failTimes) or 0,
            totalDrawCnt = tonumber(w.totalDrawCnt) or 0,
        })
    end
    return {
        wish = wish,
        last_pool = tonumber(draw.last_pool) or poolIds[1] or 1,
        today_drwa_cnt = tonumber(draw.today_cnt) or 0,
    }
end

local function buildOneMountEquip(eq)
    local skills = {}
    for _, s in ipairs(eq.skills or {}) do
        table.insert(skills, {slot = tonumber(s.slot) or 1, skill_id = tonumber(s.skill_id) or 0})
    end
    local tskills = {}
    for _, s in ipairs(eq.temp_skills or {}) do
        table.insert(tskills, {slot = tonumber(s.slot) or 1, skill_id = tonumber(s.skill_id) or 0})
    end
    return {
        id = tonumber(eq.id) or 0,
        baseId = tonumber(eq.baseId or eq.base_id) or 0,
        equipMount = tonumber(eq.equipMount or eq.mount_id) or 0,
        skills = skills,
        temp_skills = tskills,
    }
end

function M.buildMountEquipmentMgr(acc)
    local me = mountExt(acc)
    local list, keys = {}, {}
    for k in pairs(me.equips) do
        table.insert(keys, tostring(k))
    end
    table.sort(keys)
    local photos, seen = {}, {}
    for _, k in ipairs(keys) do
        local eq = me.equips[k]
        if type(eq) == "table" then
            local built = buildOneMountEquip(eq)
            if built.id > 0 and built.baseId > 0 then
                table.insert(list, built)
                if not seen[built.baseId] then
                    seen[built.baseId] = true
                    table.insert(photos, built.baseId)
                end
            end
        end
    end
    for k, v in pairs(me.equip_photos) do
        local bid = tonumber(k)
        if bid and bid > 0 and v and not seen[bid] then
            seen[bid] = true
            table.insert(photos, bid)
        end
    end
    table.sort(photos)
    return {mountEqs = list, mount_eq_photos = photos}
end

local function buildOneAlchemy(a)
    return {
        uuID = tonumber(a.uuID or a.id) or 0,
        baseID = tonumber(a.baseID or a.base_id) or 101,
        mountID = tonumber(a.mountID or a.mount_id) or 0,
        star = math.max(tonumber(a.star) or 1, 1),
        expend = type(a.expend) == "table" and a.expend or {},
    }
end

function M.buildAlchemyAll(acc)
    local me = mountExt(acc)
    local list, keys = {}, {}
    for k in pairs(me.alchemy.items) do
        table.insert(keys, tostring(k))
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local a = me.alchemy.items[k]
        if type(a) == "table" then
            table.insert(list, buildOneAlchemy(a))
        end
    end
    local j = me.alchemy.junior
    local s = me.alchemy.senior
    return {
        ret = RET().RET_OK,
        alc = list,
        junior = {
            dropID = math.max(tonumber(j.dropID) or 1, 1),
            surprise = tonumber(j.surprise) or 0,
            drawNum = tonumber(j.drawNum) or 0,
            guarantee = tonumber(j.guarantee) or 0,
        },
        senior = {
            dropID = math.max(tonumber(s.dropID) or 2, 1),
            surprise = tonumber(s.surprise) or 0,
            drawNum = tonumber(s.drawNum) or 0,
            guarantee = tonumber(s.guarantee) or 0,
        },
    }
end

function M.buildMountGameInfo(acc)
    local me = mountExt(acc)
    local g = me.game
    local mdCfg = cfgModule("mount_dungeon")
    local day = serverDay(acc)
    local stage = 1
    if mdCfg and mdCfg.length then
        for i = 1, mdCfg.length() do
            local row = mdCfg.indexOf(i)
            local lv = num(row, "level", 1)
            local openDay = num(row, "strat_time", 1)
            if day >= openDay and lv > stage then
                stage = lv
            end
        end
    end
    g.stage = math.max(tonumber(g.stage) or 1, stage)
    local histroy, hisMax, levels = {}, {}, {}
    for gidStr, arr in pairs(g.history) do
        local gid = tonumber(gidStr)
        if gid and type(arr) == "table" then
            table.insert(histroy, {id = gid, ids = arr})
        end
    end
    for gidStr, val in pairs(g.his_max) do
        local gid = tonumber(gidStr)
        if gid then
            table.insert(hisMax, {Key = gid, Value = tonumber(val) or 0})
        end
    end
    for gidStr, arr in pairs(g.levels) do
        local gid = tonumber(gidStr)
        if gid and type(arr) == "table" then
            table.insert(levels, {id = gid, ids = arr})
        end
    end
    table.sort(histroy, function(a, b) return a.id < b.id end)
    table.sort(hisMax, function(a, b) return a.Key < b.Key end)
    table.sort(levels, function(a, b) return a.id < b.id end)
    return {
        ret = RET().RET_OK,
        stage = g.stage,
        durTime = tonumber(g.dur_time) or 0,
        startTime = tonumber(g.start_time) or serverNow(acc),
        dailyMax = tonumber(g.daily_max) or 10,
        histroy = histroy,
        hisMax = hisMax,
        levels = levels,
    }
end

function M.buildMountBoxData(acc)
    local me = mountExt(acc)
    local b = me.box
    local nowTs = serverNow(acc)
    local taskProgress, passAward, dailyAward, cellAward = {}, {}, {}, {}
    for k, v in pairs(b.tasks) do
        if tonumber(k) then
            table.insert(taskProgress, {Key = tonumber(k), Value = tonumber(v) or 0})
        end
    end
    for k, v in pairs(b.pass_awards) do
        if tonumber(k) then
            table.insert(passAward, {Key = tonumber(k), Value = tonumber(v) or 1})
        end
    end
    for k, v in pairs(b.daily_awards) do
        if tonumber(k) then
            table.insert(dailyAward, {Key = tonumber(k), Value = tonumber(v) or 1})
        end
    end
    for k, aw in pairs(b.cells) do
        if tonumber(k) and type(aw) == "table" then
            table.insert(cellAward, {cellID = tonumber(k), awards = aw})
        end
    end
    return {
        actID = tonumber(b.act_id) or 1,
        startTime = nowTs - 86400,
        endTime = nowTs + 30 * 86400,
        subID = tonumber(b.sub_id) or 1,
        curLayer = math.max(tonumber(b.cur_layer) or 1, 1),
        taskProgress = taskProgress,
        passAward = passAward,
        dailyAward = dailyAward,
        cellAward = cellAward,
        season = tonumber(b.season) or 0,
    }
end

-- Mount C2S Handlers
function H.onGetMountInfo(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, mount_mgr = M.buildMountMgr(acc)})
end

function H.onGetMountDrawInfo(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, mount_draw_mgr = M.buildMountDrawMgr(acc)})
end

function H.onGetMountEquipmentInfo(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, mount_eq_mgr = M.buildMountEquipmentMgr(acc)})
end

function H.onGetUserMount(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local reqMountId = tonumber(msg.req_mount_id) or 0
    r:reply(id, {
        ret = RET().RET_OK,
        req_mount_id = reqMountId,
        mount_mgr = M.buildMountMgr(acc),
        mount_eq_mgr = M.buildMountEquipmentMgr(acc),
    })
end

function H.onSetWishMount(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local pool = math.max(tonumber(msg.wishPool) or 1, 1)
    local wishMount = tonumber(msg.wishMount) or 0
    local draw = ensureMountDrawPools(acc)
    local key = tostring(pool)
    draw.wish[key] = draw.wish[key] or {pool = pool, wishMount = 0, wishHit = false, wishNoHitNum = 0, failTimes = 0, totalDrawCnt = 0}
    draw.wish[key].wishMount = wishMount
    draw.last_pool = pool
    save(acc)
    r:reply(id, {ret = RET().RET_OK, wishPool = pool, wishMount = wishMount})
end

local function mountDrawCandidates(pool)
    local dsCfg = cfgModule("mount_draw_season")
    local ids = {}
    if dsCfg then
        local row = cfgGet(dsCfg, pool)
        local raw = field(row, "draw_wish", "")
        for s in string.gmatch(tostring(raw), "%d+") do
            local v = tonumber(s)
            if v and v > 0 then table.insert(ids, v) end
        end
    end
    if #ids == 0 then
        local mCfg = cfgModule("mount")
        if mCfg and mCfg.length then
            for i = 1, math.min(mCfg.length(), 12) do
                local row = mCfg.indexOf(i)
                local v = num(row, "id", 0)
                if v > 0 then table.insert(ids, v) end
            end
        end
    end
    if #ids == 0 then ids = {8501, 8502, 8503} end
    return ids
end

function H.onMountDraw(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local times = math.max(math.min(math.floor(tonumber(msg.draw_times) or 1), 50), 1)
    local pool = math.max(math.floor(tonumber(msg.draw_pool) or 1), 1)
    local recycleTag = msg.recycle_tag == true
    local draw = ensureMountDrawPools(acc)
    local dsRow = cfgGet(cfgModule("mount_draw_season"), pool)
    local ticketType = num(dsRow, "draw_item_type", Inv.TYPE_ITEM)
    local ticketId = num(dsRow, "draw_item_id", 9601)
    local op = Inv.newOp(acc)
    if ticketType == Inv.TYPE_ITEM and ticketId > 0 and Inv.getItem(acc, ticketId) >= times then
        Inv.cost(acc, op, Inv.TYPE_ITEM, ticketId, times)
    end
    local wp = draw.wish[tostring(pool)] or {pool = pool, wishMount = 0, wishHit = false, wishNoHitNum = 0, failTimes = 0, totalDrawCnt = 0}
    draw.wish[tostring(pool)] = wp
    draw.last_pool = pool
    draw.today_cnt = (tonumber(draw.today_cnt) or 0) + times
    wp.totalDrawCnt = (tonumber(wp.totalDrawCnt) or 0) + times

    local cands = mountDrawCandidates(pool)
    local awards, mountList = {}, {}
    local c = getCol(acc)
    for i = 1, times do
        local pick = cands[randInt(#cands)]
        if i == times and (tonumber(wp.wishMount) or 0) > 0 and not wp.wishHit then
            pick = wp.wishMount
            wp.wishHit = true
            wp.failTimes = 0
        end
        Inv.add(acc, op, Inv.TYPE_MOUNT, pick, 1)
        c.mount_photos = c.mount_photos or {}
        c.mount_photos[tostring(pick)] = true
        table.insert(awards, {type = Inv.TYPE_MOUNT, value = pick, size = 1})
    end
    for midKey in pairs(op.mount_insert or {}) do
        table.insert(mountList, tonumber(midKey))
    end
    table.sort(mountList)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        draw_times = times,
        draw_pool = {
            pool = pool,
            wishMount = tonumber(wp.wishMount) or 0,
            wishHit = wp.wishHit == true,
            wishNoHitNum = tonumber(wp.wishNoHitNum) or 0,
            failTimes = tonumber(wp.failTimes) or 0,
            totalDrawCnt = tonumber(wp.totalDrawCnt) or 0,
        },
        awards = awards,
        mount_list = mountList,
        recycle_tag = recycleTag,
    })
end

function H.onMountGameInfo(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, M.buildMountGameInfo(acc))
end

function H.onMountGameAfksTime(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    local me = mountExt(acc)
    local nowTs = serverNow(acc)
    local list = {}
    for _, gid in ipairs({101, 201, 301}) do
        local t = tonumber(me.game.afk_times[tostring(gid)]) or (nowTs - 3600)
        table.insert(list, {Key = gid, Value = t})
    end
    r:reply(id, {ret = RET().RET_OK, info = list})
end

function H.onMountGameAfkAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local me = mountExt(acc)
    local gid = math.max(tonumber(msg.gameID) or 101, 1)
    local nowTs = serverNow(acc)
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 50000}}
    if msg.view ~= true then
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
        me.game.afk_times[tostring(gid)] = nowTs
        save(acc)
    end
    r:reply(id, {ret = RET().RET_OK, afkTm = tonumber(me.game.afk_times[tostring(gid)]) or nowTs, awards = awards})
end

function H.onMountGamePK(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local stage = math.max(tonumber(msg.stage) or 1, 1)
    local gameID = math.max(tonumber(msg.gameID) or 101, 1)
    local level = math.max(tonumber(msg.level) or 1, 1)
    local me = mountExt(acc)
    me.game.cur_pk = {stage = stage, gameID = gameID, level = level}
    save(acc)
    r:reply(id, {ret = RET().RET_OK, stage = stage, gameID = gameID, level = level})
end

function H.onMountGamePKElite(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 20000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards, posX = tonumber(msg.posX) or 0, posY = tonumber(msg.posY) or 0})
end

function H.onMountGamePKBoss(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local reportId = 0
    if msg.report == true then
        local okB, BB = pcall(require, "app.offline.OfflineBattleBuilder")
        if okB and BB and BB.fightUserVsMonster then
            local okF, rid = pcall(BB.fightUserVsMonster, acc, 100101, {power_scale = 0.5})
            if okF and tonumber(rid) then reportId = tonumber(rid) end
        end
    end
    r:reply(id, {ret = RET().RET_OK, isWin = true, report = reportId})
end

local function recordMountGamePass(me, gameID, level)
    local key = tostring(gameID)
    me.game.his_max[key] = math.max(tonumber(me.game.his_max[key]) or 0, level)
    me.game.history[key] = me.game.history[key] or {}
    local seen = false
    for _, v in ipairs(me.game.history[key]) do
        if tonumber(v) == level then seen = true break end
    end
    if not seen then table.insert(me.game.history[key], level) end
end

function H.onMountGamePKFinish(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local me = mountExt(acc)
    local pk = me.game.cur_pk
    if msg.isWin ~= false and pk then
        recordMountGamePass(me, pk.gameID, pk.level)
    end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 30000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards})
end

function H.onMountGameQuickPk(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local stage = math.max(tonumber(msg.stage) or 1, 1)
    local gameID = math.max(tonumber(msg.gameID) or 101, 1)
    local level = math.max(tonumber(msg.level) or 1, 1)
    local me = mountExt(acc)
    recordMountGamePass(me, gameID, level)
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 30000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, stage = stage, gameID = gameID, level = level, isWin = true, report = 0, awards = awards})
end

function H.onMountGameStageBox(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gameID = math.max(tonumber(msg.gameID) or 101, 1)
    local stageID = math.max(tonumber(msg.stageID) or 1, 1)
    local me = mountExt(acc)
    local key = tostring(gameID)
    me.game.levels[key] = me.game.levels[key] or {}
    local dup = false
    for _, v in ipairs(me.game.levels[key]) do
        if tonumber(v) == stageID then dup = true break end
    end
    if not dup then table.insert(me.game.levels[key], stageID) end
    local awards = {{type = Inv.TYPE_RESOURCE, value = 2, size = 200}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, gameID = gameID, stageID = stageID, awards = awards})
end

-- MountParadise / MountBox
function H.onGetMountBoxData(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    if mid("ID_S2C_NotifyMountBoxData") then
        r:push(mid("ID_S2C_NotifyMountBoxData"), {data = M.buildMountBoxData(acc)})
    end
end

function H.onClickCellByMountBox(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local cellId = math.max(tonumber(msg.cellID) or 1, 1)
    local me = mountExt(acc)
    local awards = {{type = Inv.TYPE_RESOURCE, value = 2, size = 100}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    me.box.cells[tostring(cellId)] = awards
    local count = 0
    for _ in pairs(me.box.cells) do count = count + 1 end
    local pass = (count >= 9) and 1 or 0
    if pass == 1 then
        me.box.cur_layer = (tonumber(me.box.cur_layer) or 1) + 1
        me.box.cells = {}
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, pass = pass, awards = awards, cellID = cellId, cellAward = {}})
end

function H.onAutoClickByMountBox(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    local me = mountExt(acc)
    local awards = {{type = Inv.TYPE_RESOURCE, value = 2, size = 300}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    me.box.cur_layer = (tonumber(me.box.cur_layer) or 1) + 1
    me.box.cells = {}
    save(acc)
    r:reply(id, {ret = RET().RET_OK, passCellID = 1, cellAward = {{cellID = 1, awards = awards}}})
end

function H.onDailyAwardByMountBox(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local taskId = tonumber(msg.taskID) or 1
    local me = mountExt(acc)
    me.box.daily_awards[tostring(taskId)] = 1
    local awards = {{type = Inv.TYPE_RESOURCE, value = 2, size = 100}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards, taskID = taskId})
end

function H.onPassAwardByMountBox(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local passNum = tonumber(msg.passNum) or 1
    local me = mountExt(acc)
    me.box.pass_awards[tostring(passNum)] = 1
    local awards = {{type = Inv.TYPE_RESOURCE, value = 2, size = 200}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards, passNum = passNum})
end

-- MountTrain / Equip / Alchemy
function H.onMountUpgradeLevel(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local mountId = tonumber(msg.id) or 0
    local c = getCol(acc)
    local m = c.mounts[tostring(mountId)]
    if not m then
        r:reply(id, {ret = RET().RET_ERROR, id = mountId})
        return
    end
    local op = Inv.newOp(acc)
    local addExp = 0
    for _, mat in ipairs(msg.materials or {}) do
        local iid, n = tonumber(mat.id) or 0, tonumber(mat.num) or 0
        if iid > 0 and n > 0 and Inv.getItem(acc, iid) >= n then
            Inv.cost(acc, op, Inv.TYPE_ITEM, iid, n)
            addExp = addExp + n * 100
        end
    end
    if addExp <= 0 then addExp = 100 end
    m.exp = (tonumber(m.exp) or 0) + addExp
    m.level = math.max(tonumber(m.level) or 1, 1)
    while m.level < 150 and m.exp >= m.level * 100 do
        m.exp = m.exp - m.level * 100
        m.level = m.level + 1
    end
    Inv.touchCollection(acc, op, "mount", mountId)
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = mountId, level = m.level, exp = m.exp})
end

function H.onMountEvolutionUpgrade(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local mountId = tonumber(msg.id) or 0
    local c = getCol(acc)
    local m = c.mounts[tostring(mountId)]
    if not m then
        r:reply(id, {ret = RET().RET_ERROR, id = mountId})
        return
    end
    local evoLv = math.max(tonumber(m.evolution_level) or 1, 1)
    local subLv = (tonumber(m.evolution_sub_level) or 0) + 1
    if subLv >= 5 then
        evoLv = evoLv + 1
        subLv = 0
    end
    m.evolution_level = evoLv
    m.evolution_sub_level = subLv
    local op = Inv.newOp(acc)
    Inv.touchCollection(acc, op, "mount", mountId)
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = mountId, mount = Inv.buildMount(m), success_upgrade = true})
end

function H.onMountSynthesis(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local baseId = tonumber(msg.mount_base_id) or 0
    if baseId <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, mount_id = 0})
        return
    end
    local op = Inv.newOp(acc)
    Inv.add(acc, op, Inv.TYPE_MOUNT, baseId, 1)
    local newId = 0
    for k in pairs(op.mount_insert or {}) do newId = tonumber(k) or 0 end
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, mount_id = newId})
end

function H.onMountAssistOn(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local midVal = tonumber(msg.mount_id) or 0
    local aid = tonumber(msg.assist_mount) or 0
    local apos = tonumber(msg.assist_pos) or 1
    local c = getCol(acc)
    local m = c.mounts[tostring(midVal)]
    local am = c.mounts[tostring(aid)]
    if not m or not am then
        r:reply(id, {ret = RET().RET_ERROR, mount_id = midVal, assist_mount = aid, assist_pos = apos})
        return
    end
    m.assistMounts = m.assistMounts or {}
    m.assistMounts[tostring(apos)] = aid
    am.assistOtherMount = midVal
    local op = Inv.newOp(acc)
    Inv.touchCollection(acc, op, "mount", midVal)
    Inv.touchCollection(acc, op, "mount", aid)
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, mount_id = midVal, assist_mount = aid, assist_pos = apos})
end

function H.onMountAssistOff(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local midVal = tonumber(msg.mount_id) or 0
    local apos = tonumber(msg.assist_pos) or 1
    local c = getCol(acc)
    local m = c.mounts[tostring(midVal)]
    if not m then
        r:reply(id, {ret = RET().RET_ERROR, mount_id = midVal, assist_pos = apos})
        return
    end
    local oldAid = m.assistMounts and tonumber(m.assistMounts[tostring(apos)]) or 0
    if m.assistMounts then m.assistMounts[tostring(apos)] = nil end
    local op = Inv.newOp(acc)
    if oldAid > 0 and c.mounts[tostring(oldAid)] then
        c.mounts[tostring(oldAid)].assistOtherMount = 0
        Inv.touchCollection(acc, op, "mount", oldAid)
    end
    Inv.touchCollection(acc, op, "mount", midVal)
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, mount_id = midVal, assist_pos = apos})
end

function H.onMountSetUnion(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local midVal, uidVal = tonumber(msg.mount_id) or 0, tonumber(msg.union_mount) or 0
    local c = getCol(acc)
    local m, um = c.mounts[tostring(midVal)], c.mounts[tostring(uidVal)]
    if not m or not um then
        r:reply(id, {ret = RET().RET_ERROR, mount_id = midVal, union_mount = uidVal})
        return
    end
    m.unionMount = uidVal
    um.unionOtherMount = midVal
    local op = Inv.newOp(acc)
    Inv.touchCollection(acc, op, "mount", midVal)
    Inv.touchCollection(acc, op, "mount", uidVal)
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, mount_id = midVal, union_mount = uidVal})
end

function H.onMountOffUnion(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local midVal = tonumber(msg.mount_id) or 0
    local c = getCol(acc)
    local m = c.mounts[tostring(midVal)]
    if not m then
        r:reply(id, {ret = RET().RET_ERROR, mount_id = midVal})
        return
    end
    local oldU = tonumber(m.unionMount) or 0
    m.unionMount = 0
    local op = Inv.newOp(acc)
    if oldU > 0 and c.mounts[tostring(oldU)] then
        c.mounts[tostring(oldU)].unionOtherMount = 0
        Inv.touchCollection(acc, op, "mount", oldU)
    end
    Inv.touchCollection(acc, op, "mount", midVal)
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, mount_id = midVal})
end

function H.onMountEquipmentOn(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eqId, mountId = tonumber(msg.mount_eq_id) or 0, tonumber(msg.mount_id) or 0
    local me = mountExt(acc)
    local c = getCol(acc)
    local eq, m = me.equips[tostring(eqId)], c.mounts[tostring(mountId)]
    if not eq or not m then
        r:reply(id, {ret = RET().RET_ERROR, mount_eq_id = eqId, mount_id = mountId})
        return
    end
    eq.equipMount = mountId
    m.equipments = m.equipments or {}
    local dup = false
    for _, v in ipairs(m.equipments) do if tonumber(v) == eqId then dup = true break end end
    if not dup then table.insert(m.equipments, eqId) end
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {
            user_id = acc.uid,
            mount = {update = {Inv.buildMount(m)}},
            mount_equipment = {update = {buildOneMountEquip(eq)}},
        })
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, mount_eq_id = eqId, mount_id = mountId})
end

function H.onMountEquipmentOff(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eqId, mountId = tonumber(msg.mount_eq_id) or 0, tonumber(msg.mount_id) or 0
    local me = mountExt(acc)
    local c = getCol(acc)
    local eq, m = me.equips[tostring(eqId)], c.mounts[tostring(mountId)]
    if not eq then
        r:reply(id, {ret = RET().RET_ERROR, mount_eq_id = eqId, mount_id = mountId})
        return
    end
    eq.equipMount = 0
    if m and type(m.equipments) == "table" then
        for i = #m.equipments, 1, -1 do
            if tonumber(m.equipments[i]) == eqId then table.remove(m.equipments, i) end
        end
    end
    if mid("ID_S2C_OpObject") then
        local payload = {user_id = acc.uid, mount_equipment = {update = {buildOneMountEquip(eq)}}}
        if m then payload.mount = {update = {Inv.buildMount(m)}} end
        r:push(mid("ID_S2C_OpObject"), payload)
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, mount_eq_id = eqId, mount_id = mountId})
end

function H.onMountEquipmentUpgrade(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eqId = tonumber(msg.mount_eq_id) or 0
    local me = mountExt(acc)
    local eq = me.equips[tostring(eqId)]
    if not eq then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, mount_eq = buildOneMountEquip(eq)})
end

function H.onMountEquipmentRandSkill(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eqId = tonumber(msg.mount_eq_id) or 0
    local me = mountExt(acc)
    local eq = me.equips[tostring(eqId)]
    if not eq then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local slots = msg.rand_slots or {1}
    eq.temp_skills = {}
    for _, s in ipairs(slots) do
        table.insert(eq.temp_skills, {slot = tonumber(s) or 1, skill_id = 1001})
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, mount_eq = buildOneMountEquip(eq), rand_slots = slots})
end

function H.onMountEquipmentSaveSkill(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eqId = tonumber(msg.mount_eq_id) or 0
    local sureType = tonumber(msg.sure_type) or 1
    local me = mountExt(acc)
    local eq = me.equips[tostring(eqId)]
    if not eq then
        r:reply(id, {ret = RET().RET_ERROR, sure_type = sureType})
        return
    end
    if sureType == 1 and type(eq.temp_skills) == "table" and #eq.temp_skills > 0 then
        eq.skills = eq.temp_skills
    end
    eq.temp_skills = {}
    save(acc)
    r:reply(id, {ret = RET().RET_OK, mount_eq = buildOneMountEquip(eq), sure_type = sureType})
end

function H.onMountEquipmentRecycle(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local me = mountExt(acc)
    local del = {}
    for _, eid in ipairs(msg.mount_eq_ids or {}) do
        local k = tostring(tonumber(eid) or 0)
        if me.equips[k] then
            me.equips[k] = nil
            table.insert(del, tonumber(eid))
        end
    end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000 * math.max(#del, 1)}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    if #del > 0 and mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, mount_equipment = {delete = del}})
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards})
end

function H.onMountStudySkill(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local mountId, itemId = tonumber(msg.id) or 0, tonumber(msg.item_id) or 0
    local m = getCol(acc).mounts[tostring(mountId)]
    if not m then
        r:reply(id, {ret = RET().RET_ERROR, id = mountId})
        return
    end
    local op = Inv.newOp(acc)
    if itemId > 0 and Inv.getItem(acc, itemId) > 0 then
        Inv.cost(acc, op, Inv.TYPE_ITEM, itemId, 1)
    end
    local tmp = {pos = 1, id = itemId > 0 and itemId or 1, level = 1, init_skill = false}
    m.temp_book_skill = tmp
    m.book_tag = true
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = mountId, temp_skill = tmp})
end

function H.onMountSureSkill(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local mountId, sureType = tonumber(msg.id) or 0, tonumber(msg.sure_type) or 1
    local m = getCol(acc).mounts[tostring(mountId)]
    if not m then
        r:reply(id, {ret = RET().RET_ERROR, id = mountId})
        return
    end
    local newSkill = m.temp_book_skill and (tonumber(m.temp_book_skill.id) or 0) or 0
    if sureType == 1 and m.temp_book_skill then
        m.skill_list = m.skill_list or {}
        table.insert(m.skill_list, m.temp_book_skill)
    end
    m.temp_book_skill = nil
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = mountId, mount = Inv.buildMount(m), old_skill = 0, new_skill = newSkill})
end

function H.onMountEnchant(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local mountId = tonumber(msg.id) or 0
    local m = getCol(acc).mounts[tostring(mountId)]
    if not m then
        r:reply(id, {ret = RET().RET_ERROR, id = mountId})
        return
    end
    m.channeling = (tonumber(m.channeling) or 0) + 1
    m.enchant_tag = true
    local temp = {
        temp_qualifications = {{Key = 1, Value = 110}, {Key = 2, Value = 110}, {Key = 3, Value = 110}, {Key = 4, Value = 110}},
        temp_skill_list = m.skill_list or {},
        temp_color = tonumber(m.color) or 5,
    }
    m.temp_enchant = temp
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = mountId, temp_enchant = temp, channeling = m.channeling, is_stop = true})
end

function H.onMountSureEnchant(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local mountId, sureType = tonumber(msg.id) or 0, tonumber(msg.sure_type) or 1
    local m = getCol(acc).mounts[tostring(mountId)]
    if not m then
        r:reply(id, {ret = RET().RET_ERROR, id = mountId, sure_type = sureType})
        return
    end
    if sureType == 1 and type(m.temp_enchant) == "table" then
        m.qualifications = m.temp_enchant.temp_qualifications
    end
    m.temp_enchant = nil
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = mountId, mount = Inv.buildMount(m), sure_type = sureType})
end

function H.onMountRecycle(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local c = getCol(acc)
    local del = {}
    for _, midVal in ipairs(msg.id or {}) do
        local k = tostring(tonumber(midVal) or 0)
        if c.mounts[k] then
            c.mounts[k] = nil
            table.insert(del, tonumber(midVal))
        end
    end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 20000 * math.max(#del, 1)}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    if #del > 0 and mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, mount = {delete = del}})
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = del, awards = awards})
end

function H.onMountReborn(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local mountId = tonumber(msg.id) or 0
    local m = getCol(acc).mounts[tostring(mountId)]
    if not m then
        r:reply(id, {ret = RET().RET_ERROR, id = mountId})
        return
    end
    m.level, m.exp, m.evolution_level, m.evolution_sub_level = 1, 0, 1, 0
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = mountId, awards = awards, mount = Inv.buildMount(m)})
end

function H.onMountInherit(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local recvId, consId = tonumber(msg.recv_id) or 0, tonumber(msg.consume_id) or 0
    local c = getCol(acc)
    local rm, cm = c.mounts[tostring(recvId)], c.mounts[tostring(consId)]
    if not rm or not cm then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    rm.level, rm.exp = cm.level or 1, cm.exp or 0
    rm.evolution_level, rm.evolution_sub_level = cm.evolution_level or 1, cm.evolution_sub_level or 0
    cm.level, cm.exp, cm.evolution_level, cm.evolution_sub_level = 1, 0, 1, 0
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, recv_mount = Inv.buildMount(rm)})
end

function H.onMountBookCompose(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local ctype = tonumber(msg.compose_type) or 1
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, compose_type = ctype, awards = awards})
end

-- Alchemy C2S
function H.onAlchemySurprise(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local mode = math.max(tonumber(msg.mode) or 1, 1)
    local me = mountExt(acc)
    local slot = (mode == 2) and me.alchemy.senior or me.alchemy.junior
    slot.surprise = (tonumber(slot.surprise) or 0) + 20
    slot.drawNum = (tonumber(slot.drawNum) or 0) + 1
    local alCfg = cfgModule("alchemy")
    local baseId = 101
    if alCfg and alCfg.length and alCfg.length() > 0 then
        local row = alCfg.indexOf(randInt(alCfg.length()))
        baseId = num(row, "id", 101)
    end
    local uid = nextUid(acc, "alchemy", 2000)
    local newItem = {uuID = uid, baseID = baseId, mountID = 0, star = 1, expend = {}}
    me.alchemy.items[tostring(uid)] = newItem
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, alchemy = {update = {buildOneAlchemy(newItem)}}})
    end
    save(acc)
    local all = M.buildAlchemyAll(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        mode = mode,
        junior = all.junior,
        senior = all.senior,
        awards = {{type = 52, value = baseId, size = 1}},
    })
end

function H.onAlchemyUpgradeStar(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local targetId = tonumber(msg.target) or 0
    local me = mountExt(acc)
    local item = me.alchemy.items[tostring(targetId)]
    if not item then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    item.star = math.min((tonumber(item.star) or 1) + 1, 5)
    local built = buildOneAlchemy(item)
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, alchemy = {update = {built}}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, alc = built})
end

function H.onAlchemyUnion(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid, midVal = tonumber(msg.alchemy_id) or 0, tonumber(msg.mount_id) or 0
    local me = mountExt(acc)
    local item = me.alchemy.items[tostring(aid)]
    local m = getCol(acc).mounts[tostring(midVal)]
    if not item or not m then
        r:reply(id, {ret = RET().RET_ERROR, alchemy_id = aid, mount_id = midVal})
        return
    end
    item.mountID = midVal
    m.alchemy_id = aid
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {
            user_id = acc.uid,
            alchemy = {update = {buildOneAlchemy(item)}},
            mount = {update = {Inv.buildMount(m)}},
        })
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, alchemy_id = aid, mount_id = midVal})
end

function H.onAlchemyUnUnion(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid, midVal = tonumber(msg.alchemy_id) or 0, tonumber(msg.mount_id) or 0
    local me = mountExt(acc)
    local item = me.alchemy.items[tostring(aid)]
    local m = getCol(acc).mounts[tostring(midVal)]
    if item then item.mountID = 0 end
    if m then m.alchemy_id = 0 end
    if mid("ID_S2C_OpObject") then
        local payload = {user_id = acc.uid}
        if item then payload.alchemy = {update = {buildOneAlchemy(item)}} end
        if m then payload.mount = {update = {Inv.buildMount(m)}} end
        r:push(mid("ID_S2C_OpObject"), payload)
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, alchemy_id = aid, mount_id = midVal})
end

function H.onAlchemyReset(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid = tonumber(msg.alchemy_id) or 0
    local me = mountExt(acc)
    local item = me.alchemy.items[tostring(aid)]
    if not item then
        r:reply(id, {ret = RET().RET_ERROR, alchemy_id = aid})
        return
    end
    item.star = 1
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, alchemy = {update = {buildOneAlchemy(item)}}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, alchemy_id = aid, awards = {}})
end

-- =============================================================================
-- SUB-MODUL B : YULING — HOLY PET (PET, PET EQUIP, RECYCLE) & TITAH LANGIT (IMMORTAL ARTIFACT)
-- =============================================================================
local function petExt(acc)
    acc.modules = acc.modules or {}
    local pe = acc.modules.pet_ext
    if type(pe) ~= "table" then
        pe = {glyph_lv = 0, domains = {}, equips = {}, wish_id = 0, draw_cnt = 0, show_red = 0, wish_cnt = 0}
        acc.modules.pet_ext = pe
    end
    pe.domains = type(pe.domains) == "table" and pe.domains or {}
    pe.equips = type(pe.equips) == "table" and pe.equips or {}
    return pe
end

local function buildOnePet(p)
    local lv = math.max(math.min(math.floor(tonumber(p.level) or 1), 150), 1)
    return {
        id = tonumber(p.id) or 0,
        base_id = tonumber(p.base_id) or 0,
        level = lv,
        exp = tonumber(p.exp) or 0,
        star = math.max(math.min(math.floor(tonumber(p.star) or 0), 5), 0),
        team = tonumber(p.team) or 0,
        position = tonumber(p.position) or 0,
        pet_equipment_id = tonumber(p.pet_equipment_id) or 0,
        awaken_level = tonumber(p.awaken_level) or 0,
        num = math.max(tonumber(p.num) or 1, 1),
        awake_base_id = tonumber(p.awake_base_id) or 0,
    }
end

function M.buildGetPet(acc)
    local c = getCol(acc)
    local pe = petExt(acc)
    local pets, keys = {}, {}
    for k in pairs(c.pets or {}) do
        table.insert(keys, tonumber(k))
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local p = c.pets[tostring(k)]
        if p then
            table.insert(pets, buildOnePet(p))
        end
    end
    local domains = {}
    for k, d in pairs(pe.domains) do
        if tonumber(k) and type(d) == "table" then
            table.insert(domains, {
                domainID = tonumber(k),
                domainLv = tonumber(d.domainLv) or 0,
                expend = {},
            })
        end
    end
    table.sort(domains, function(a, b) return a.domainID < b.domainID end)
    return {
        pets = pets,
        glyphLv = tonumber(pe.glyph_lv) or 0,
        expend = {},
        domains = domains,
    }
end

function M.buildPetFormation(acc)
    local c = getCol(acc)
    local ids = {0, 0, 0}
    for _, p in pairs(c.pets or {}) do
        if (tonumber(p.team) or 0) == 1 then
            local pos = tonumber(p.position) or 0
            if pos >= 1 and pos <= 3 then
                ids[pos] = tonumber(p.id) or 0
            end
        end
    end
    return {pet_ids = ids}
end

function M.buildActivePetPhoto(acc)
    local c = getCol(acc)
    local list, seen = {}, {}
    for k, v in pairs(c.pet_photos or {}) do
        local pid = tonumber(k)
        if pid and pid > 0 and v and not seen[pid] then
            seen[pid] = true
            table.insert(list, pid)
        end
    end
    table.sort(list)
    return {pet_photo = list}
end

local function buildOnePetEquip(eq)
    return {
        id = tonumber(eq.id) or 0,
        base_id = tonumber(eq.base_id) or 0,
        star = tonumber(eq.star) or 0,
        level = math.max(tonumber(eq.level) or 1, 1),
        exp = tonumber(eq.exp) or 0,
        r_exp = tonumber(eq.r_exp) or 0,
        pet_id = tonumber(eq.pet_id) or 0,
    }
end

function M.buildPetEquipmentInfo(acc)
    local pe = petExt(acc)
    local list, keys = {}, {}
    for k in pairs(pe.equips) do table.insert(keys, tostring(k)) end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local eq = pe.equips[k]
        if type(eq) == "table" then
            table.insert(list, buildOnePetEquip(eq))
        end
    end
    return {
        ret = RET().RET_OK,
        pet_equipments = list,
        wish_id = tonumber(pe.wish_id) or 0,
        draw_cnt = tonumber(pe.draw_cnt) or 0,
        show_red = tonumber(pe.show_red) or 0,
        wish_cnt = tonumber(pe.wish_cnt) or 0,
    }
end

function H.onPetAwakeUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local petId = tonumber(msg.pet_id) or 0
    local p = getCol(acc).pets[tostring(petId)]
    if not p then
        r:reply(id, {ret = RET().RET_ERROR, pet_id = petId})
        return
    end
    p.awaken_level = (tonumber(p.awaken_level) or 0) + 1
    local op = Inv.newOp(acc)
    Inv.touchCollection(acc, op, "pet", petId)
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, pet_id = petId})
end

function H.onPetFragCompose(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local petBaseId = tonumber(msg.pet_id) or 0
    if petBaseId <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, pet_id = petBaseId})
        return
    end
    local op = Inv.newOp(acc)
    Inv.add(acc, op, Inv.TYPE_PET, petBaseId, 1)
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, pet_id = petBaseId})
end

function H.onPetGlyphLvUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local pe = petExt(acc)
    local step = (msg.up_ten == true) and 10 or 1
    pe.glyph_lv = math.min((tonumber(pe.glyph_lv) or 0) + step, 100)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, curLv = pe.glyph_lv})
end

function H.onPetDomainLvUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local did = math.max(tonumber(msg.domainID) or 1, 1)
    local pe = petExt(acc)
    local d = pe.domains[tostring(did)] or {domainID = did, domainLv = 0}
    d.domainLv = math.min((tonumber(d.domainLv) or 0) + 1, 20)
    pe.domains[tostring(did)] = d
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, domain = {domainID = did, domainLv = d.domainLv, expend = {}}})
end

function H.onPetDomainReset(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    local pe = petExt(acc)
    pe.domains = {}
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = {}})
end

function H.onGetPetEquipmentInfo(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, M.buildPetEquipmentInfo(acc))
end

function H.onEquipPetEquipment(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local petId, eqId = tonumber(msg.pet_id) or 0, tonumber(msg.pet_equipment_id) or 0
    local pe = petExt(acc)
    local p = getCol(acc).pets[tostring(petId)]
    local eq = pe.equips[tostring(eqId)]
    if not p or not eq then
        r:reply(id, {ret = RET().RET_ERROR, pet_id = petId, pet_equipment_id = eqId, before_equipment_id = 0})
        return
    end
    local prev = tonumber(p.pet_equipment_id) or 0
    if prev > 0 and pe.equips[tostring(prev)] then
        pe.equips[tostring(prev)].pet_id = 0
    end
    p.pet_equipment_id = eqId
    eq.pet_id = petId
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {
            user_id = acc.uid,
            pet = {update = {buildOnePet(p)}},
            petEquipment = {update = {buildOnePetEquip(eq)}},
        })
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, pet_id = petId, pet_equipment_id = eqId, before_equipment_id = prev})
end

function H.onClearPetEquipment(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local petId, eqId = tonumber(msg.pet_id) or 0, tonumber(msg.pet_equipment_id) or 0
    local pe = petExt(acc)
    local p = getCol(acc).pets[tostring(petId)]
    local eq = pe.equips[tostring(eqId)]
    if p then p.pet_equipment_id = 0 end
    if eq then eq.pet_id = 0 end
    if mid("ID_S2C_OpObject") then
        local payload = {user_id = acc.uid}
        if p then payload.pet = {update = {buildOnePet(p)}} end
        if eq then payload.petEquipment = {update = {buildOnePetEquip(eq)}} end
        r:push(mid("ID_S2C_OpObject"), payload)
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, pet_id = petId, pet_equipment_id = eqId})
end

function H.onRefinePetEquipment(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eqId = tonumber(msg.pet_equipment_id) or 0
    local pe = petExt(acc)
    local eq = pe.equips[tostring(eqId)]
    if not eq then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    eq.level = math.min((tonumber(eq.level) or 1) + 1, 50)
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, petEquipment = {update = {buildOnePetEquip(eq)}}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = {}})
end

function H.onUpStarPetEquipment(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eqId = tonumber(msg.pet_equipment_id) or 0
    local pe = petExt(acc)
    local eq = pe.equips[tostring(eqId)]
    if not eq then
        r:reply(id, {ret = RET().RET_ERROR, pet_equipment_id = eqId})
        return
    end
    eq.star = math.min((tonumber(eq.star) or 0) + 1, 5)
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, petEquipment = {update = {buildOnePetEquip(eq)}}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, pet_equipment_id = eqId, consume_ids = msg.consume_ids or {}})
end

function H.onRebornPetEquipment(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eqId = tonumber(msg.pet_equipment_id) or 0
    local pe = petExt(acc)
    local eq = pe.equips[tostring(eqId)]
    if eq then
        eq.level, eq.star, eq.exp = 1, 0, 0
        if mid("ID_S2C_OpObject") then
            r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, petEquipment = {update = {buildOnePetEquip(eq)}}})
        end
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = {}})
end

function H.onRecyclePetEquipment(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local pe = petExt(acc)
    local del = {}
    for _, eid in ipairs(msg.pet_equipment_ids or {}) do
        if pe.equips[tostring(eid)] then
            pe.equips[tostring(eid)] = nil
            table.insert(del, tonumber(eid))
        end
    end
    if #del > 0 and mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, petEquipment = {delete = del}})
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = {}})
end

function H.onDrawPetEquipment(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local times = math.max(math.min(tonumber(msg.times) or 1, 20), 1)
    local pe = petExt(acc)
    pe.draw_cnt = (tonumber(pe.draw_cnt) or 0) + times
    local cfg = cfgModule("pet_equipment")
    local awards, ins = {}, {}
    for _ = 1, times do
        local bid = 101
        if cfg and cfg.length and cfg.length() > 0 then
            bid = num(cfg.indexOf(randInt(cfg.length())), "id", 101)
        end
        local uid = nextUid(acc, "pet_eq", 3000)
        local eq = {id = uid, base_id = bid, star = 0, level = 1, exp = 0, r_exp = 0, pet_id = 0}
        pe.equips[tostring(uid)] = eq
        table.insert(ins, buildOnePetEquip(eq))
        table.insert(awards, {type = 39, value = bid, size = 1})
    end
    if #ins > 0 and mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, petEquipment = {insert = ins}})
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards, draw_cnt = pe.draw_cnt, show_red = pe.show_red or 0, wish_cnt = pe.wish_cnt or 0})
end

function H.onSetPetEquipmentWish(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local wishId = tonumber(msg.wish_id) or 0
    petExt(acc).wish_id = wishId
    save(acc)
    r:reply(id, {ret = RET().RET_OK, wish_id = wishId})
end

-- ImmortalArtifact (Titah Langit)
local function iaState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.immortal_artifacts
    if type(st) ~= "table" then
        st = {list = {}, power_activate = 0, guide_complete = 0}
        acc.modules.immortal_artifacts = st
    end
    st.list = type(st.list) == "table" and st.list or {}
    return st
end

local function buildOneIA(a)
    local aid = tonumber(a.id or a.base_id) or 0
    local cls = math.max(tonumber(a.class) or 0, 0)
    local lv = math.max(math.min(tonumber(a.level) or 0, 5), 0)
    local cfg = cfgGet(cfgModule("immortal_artifact"), aid)
    local lvCfg = cfgModule("immortal_artifact_levelup")
    if cfg and lvCfg and lvCfg.get then
        local color = num(cfg, "color", 4)
        if not cfgGet(lvCfg, color, cls, lv) then
            cls, lv = 0, 0
        end
    end
    return {
        id = aid,
        level = lv,
        class = cls,
        star = math.max(tonumber(a.star) or 0, 0),
        equip_slot = tonumber(a.equip_slot or a.pos) or 0,
        connect_lv = tonumber(a.connect_lv) or 0,
    }
end

function M.buildImmortalArtifactInfo(acc)
    local st = iaState(acc)
    local list, keys = {}, {}
    for k in pairs(st.list) do table.insert(keys, tonumber(k)) end
    table.sort(keys)
    local hasAny = false
    for _, k in ipairs(keys) do
        local a = st.list[tostring(k)]
        if type(a) == "table" and k > 0 then
            local built = buildOneIA(a)
            if built.id > 0 then
                table.insert(list, built)
                hasAny = true
            end
        end
    end
    return {
        artifacts = list,
        power_activate = (tonumber(st.power_activate) == 1 or hasAny) and 1 or 0,
    }
end

local function pushOpIA(r, acc, item, isInsert)
    if mid("ID_S2C_OpObject") then
        local built = buildOneIA(item)
        r:push(mid("ID_S2C_OpObject"), {
            user_id = acc.uid,
            immortal_artifact = isInsert and {insert = {built}} or {update = {built}},
        })
    end
end

function H.onImmortalArtifactUnlock(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid = tonumber(msg.artifact_id) or 0
    if aid <= 0 or not cfgGet(cfgModule("immortal_artifact"), aid) then
        r:reply(id, {ret = RET().RET_ERROR, artifact_id = aid})
        return
    end
    local st = iaState(acc)
    local isNew = st.list[tostring(aid)] == nil
    local item = st.list[tostring(aid)] or {id = aid, level = 0, class = 0, star = 0, equip_slot = 0, connect_lv = 0}
    st.list[tostring(aid)] = item
    st.power_activate = 1
    pushOpIA(r, acc, item, isNew)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, artifact_id = aid})
end

function H.onImmortalArtifactUpgrade(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid = tonumber(msg.artifact_id) or 0
    local st = iaState(acc)
    local item = st.list[tostring(aid)]
    if not item then
        r:reply(id, {ret = RET().RET_ERROR, artifact_id = aid})
        return
    end
    local cfg = cfgGet(cfgModule("immortal_artifact"), aid)
    local color = num(cfg, "color", 4)
    local lvCfg = cfgModule("immortal_artifact_levelup")
    local cls, lv = tonumber(item.class) or 0, (tonumber(item.level) or 0) + 1
    if lvCfg and not cfgGet(lvCfg, color, cls, lv) then
        if cfgGet(lvCfg, color, cls + 1, 0) then
            cls, lv = cls + 1, 0
        else
            lv = tonumber(item.level) or 0
        end
    end
    item.class, item.level = cls, lv
    pushOpIA(r, acc, item, false)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, artifact_id = aid})
end

function H.onImmortalArtifactUpStar(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid = tonumber(msg.artifact_id) or 0
    local item = iaState(acc).list[tostring(aid)]
    if not item then
        r:reply(id, {ret = RET().RET_ERROR, artifact_id = aid})
        return
    end
    local nextStar = (tonumber(item.star) or 0) + 1
    if cfgGet(cfgModule("immortal_artifact_star"), aid, nextStar) then
        item.star = nextStar
    end
    pushOpIA(r, acc, item, false)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, artifact_id = aid})
end

function H.onImmortalArtifactEquip(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = iaState(acc)
    local updated = {}
    for _, item in pairs(st.list) do
        if (tonumber(item.equip_slot) or 0) > 0 then
            item.equip_slot = 0
            updated[item.id] = item
        end
    end
    for _, kv in ipairs(msg.artifact_equips or {}) do
        local slot, aid = tonumber(kv.Key) or 0, tonumber(kv.Value) or 0
        if slot > 0 and aid > 0 and st.list[tostring(aid)] then
            st.list[tostring(aid)].equip_slot = slot
            updated[aid] = st.list[tostring(aid)]
        end
    end
    st.power_activate = 1
    local updList = {}
    for _, item in pairs(updated) do table.insert(updList, buildOneIA(item)) end
    if #updList > 0 and mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, immortal_artifact = {update = updList}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

function H.onImmortalArtifactConnect(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid = tonumber(msg.artifact_id) or 0
    local item = iaState(acc).list[tostring(aid)]
    if not item then
        r:reply(id, {ret = RET().RET_ERROR, artifact_id = aid})
        return
    end
    item.connect_lv = (tonumber(item.connect_lv) or 0) + 1
    pushOpIA(r, acc, item, false)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, artifact_id = aid})
end

function H.onImmortalArtifactAwaken(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid = tonumber(msg.artifact_id) or 0
    local item = iaState(acc).list[tostring(aid)]
    if not item then
        r:reply(id, {ret = RET().RET_ERROR, artifact_id = aid})
        return
    end
    pushOpIA(r, acc, item, false)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, artifact_id = aid})
end

function H.onImmortalArtifactGuide(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    iaState(acc).guide_complete = 1
    save(acc)
    r:reply(id, {ret = RET().RET_OK, guide_complete = 1})
end

-- =============================================================================
-- SUB-MODUL C : SIHIR / SPELLS / MAGIC
-- =============================================================================
local function magicState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.magic
    if type(st) ~= "table" then
        st = {spells = {}}
        acc.modules.magic = st
    end
    st.spells = type(st.spells) == "table" and st.spells or {}
    return st
end

local function buildOneMagic(sp)
    local bid = tonumber(sp.base_id or sp.id) or 0
    local lv = math.max(tonumber(sp.level) or 1, 1)
    local mlCfg = cfgModule("magic_level")
    if mlCfg and mlCfg.get and not cfgGet(mlCfg, bid, lv) then
        lv = 1
    end
    return {
        base_id = bid,
        level = lv,
        equip_hero = tonumber(sp.equip_hero) or 0,
        cost_any_fragment = type(sp.cost_any_fragment) == "table" and sp.cost_any_fragment or {},
    }
end

function M.buildMagicInfo(acc)
    local st = magicState(acc)
    local list, keys = {}, {}
    for k in pairs(st.spells) do table.insert(keys, tonumber(k)) end
    table.sort(keys)
    local msCfg = cfgModule("magic_spell")
    for _, k in ipairs(keys) do
        local sp = st.spells[tostring(k)]
        if type(sp) == "table" and k > 0 and (not msCfg or cfgGet(msCfg, k)) then
            table.insert(list, buildOneMagic(sp))
        end
    end
    return {magics = list}
end

local function findHeroByBaseId(acc, baseId)
    local hlist = acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}
    for _, h in pairs(hlist) do
        if tonumber(h.base_id) == baseId then
            return h
        end
    end
    return nil
end

local function setHeroMagicSlot(acc, op, heroBaseId, slot, magicBaseId)
    local h = findHeroByBaseId(acc, heroBaseId)
    if not h then return end
    h.magics = type(h.magics) == "table" and h.magics or {0, 0, 0, 0}
    for i = 1, math.max(slot, 4) do
        h.magics[i] = tonumber(h.magics[i]) or 0
    end
    if slot >= 1 and slot <= 6 then
        h.magics[slot] = magicBaseId
    end
    Inv.touchHero(acc, op, h)
end

local function pushOpMagic(r, acc, sp, isInsert)
    if mid("ID_S2C_OpObject") then
        local built = buildOneMagic(sp)
        r:push(mid("ID_S2C_OpObject"), {
            user_id = acc.uid,
            magic = isInsert and {insert = {built}} or {update = {built}},
        })
    end
end

function H.onGetActHero(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    local ids, seen = {}, {}
    local c = getCol(acc)
    for k, active in pairs(c.hero_photo or {}) do
        local bid = tonumber(k)
        if active and bid and bid > 0 and not seen[bid] then
            seen[bid] = true
            table.insert(ids, bid)
        end
    end
    local hlist = acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}
    for _, h in pairs(hlist) do
        local bid = tonumber(h.base_id) or 0
        if bid > 0 and not seen[bid] then
            seen[bid] = true
            table.insert(ids, bid)
        end
    end
    table.sort(ids)
    r:reply(id, {ret = RET().RET_OK, base_ids = ids})
end

function H.onGetMagicInfo(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, M.buildMagicInfo(acc))
end

function H.onMagicStudy(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local bid = tonumber(msg.magic_baseId) or 0
    if bid <= 0 or not cfgGet(cfgModule("magic_spell"), bid) then
        r:reply(id, {ret = RET().RET_ERROR, magic_baseId = bid})
        return
    end
    local st = magicState(acc)
    local isNew = st.spells[tostring(bid)] == nil
    local sp = st.spells[tostring(bid)] or {base_id = bid, level = 1, equip_hero = 0, cost_any_fragment = {}}
    st.spells[tostring(bid)] = sp
    pushOpMagic(r, acc, sp, isNew)
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS then
        if PS.bumpAimStat then PS.bumpAimStat(acc, "magic_total", 1, false) end
        if PS.sync then pcall(PS.sync, r, acc, "magic") end
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, magic_baseId = bid})
end

function H.onMagicUpgrade(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local bid = tonumber(msg.magic_baseId) or 0
    local sp = magicState(acc).spells[tostring(bid)]
    if not sp then
        r:reply(id, {ret = RET().RET_ERROR, magic_baseId = bid, magic_level = 0})
        return
    end
    local nextLv = (tonumber(sp.level) or 1) + 1
    if cfgGet(cfgModule("magic_level"), bid, nextLv) then
        sp.level = nextLv
    end
    pushOpMagic(r, acc, sp, false)
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS then
        if PS.bumpAimStat then PS.bumpAimStat(acc, "magic_total", 1, false) end
        if PS.sync then pcall(PS.sync, r, acc, "magic") end
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, magic_baseId = bid, magic_level = sp.level})
end

function H.onMagicEquip(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local heroBaseId = tonumber(msg.hero_baseId) or 0
    local magicBaseId = tonumber(msg.magic_baseId) or 0
    local slot = math.max(tonumber(msg.magic_slot) or 1, 1)
    local st = magicState(acc)
    local sp = st.spells[tostring(magicBaseId)]
    if not sp then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local op = Inv.newOp(acc)
    local oldHero = tonumber(sp.equip_hero) or 0
    if oldHero > 0 and oldHero ~= heroBaseId then
        local oh = findHeroByBaseId(acc, oldHero)
        if oh and type(oh.magics) == "table" then
            for i, mId in ipairs(oh.magics) do
                if tonumber(mId) == magicBaseId then oh.magics[i] = 0 end
            end
            Inv.touchHero(acc, op, oh)
        end
    end
    sp.equip_hero = heroBaseId
    setHeroMagicSlot(acc, op, heroBaseId, slot, magicBaseId)
    Inv.flush(r, op)
    pushOpMagic(r, acc, sp, false)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

function H.onMagicClear(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local heroBaseId = tonumber(msg.hero_baseId) or 0
    local magicBaseId = tonumber(msg.magic_baseId) or 0
    local slot = math.max(tonumber(msg.magic_slot) or 1, 1)
    local sp = magicState(acc).spells[tostring(magicBaseId)]
    local op = Inv.newOp(acc)
    if sp then
        sp.equip_hero = 0
        pushOpMagic(r, acc, sp, false)
    end
    setHeroMagicSlot(acc, op, heroBaseId, slot, 0)
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

function H.onMagicReborn(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local bid = tonumber(msg.magic_baseId) or 0
    local sp = magicState(acc).spells[tostring(bid)]
    if not sp then
        r:reply(id, {ret = RET().RET_ERROR, awards = {}})
        return
    end
    sp.level = 1
    pushOpMagic(r, acc, sp, false)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = {}})
end

function H.onExchangeMagic(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local m1, m2 = msg.magic1 or {}, msg.magic2 or {}
    local op = Inv.newOp(acc)
    local st = magicState(acc)
    local h1, id1, s1 = tonumber(m1.hero_baseId) or 0, tonumber(m1.magic_baseId) or 0, tonumber(m1.magic_slot) or 1
    local h2, id2, s2 = tonumber(m2.hero_baseId) or 0, tonumber(m2.magic_baseId) or 0, tonumber(m2.magic_slot) or 1
    if h1 > 0 then setHeroMagicSlot(acc, op, h1, s1, id2) end
    if h2 > 0 then setHeroMagicSlot(acc, op, h2, s2, id1) end
    local upd = {}
    if id1 > 0 and st.spells[tostring(id1)] then
        st.spells[tostring(id1)].equip_hero = h2
        table.insert(upd, buildOneMagic(st.spells[tostring(id1)]))
    end
    if id2 > 0 and st.spells[tostring(id2)] then
        st.spells[tostring(id2)].equip_hero = h1
        table.insert(upd, buildOneMagic(st.spells[tostring(id2)]))
    end
    Inv.flush(r, op)
    if #upd > 0 and mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, magic = {update = upd}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

-- =============================================================================
-- SUB-MODUL D : KARTU GODLIKE / AVATAR / HENSHIN
-- =============================================================================
local function avatarState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.avatars
    if type(st) ~= "table" then
        st = {list = {}, active_id = 0, active_base_id = 0, photos = {}}
        acc.modules.avatars = st
    end
    st.list = type(st.list) == "table" and st.list or {}
    st.photos = type(st.photos) == "table" and st.photos or {}
    return st
end

local function buildOneAvatar(av)
    local bid = tonumber(av.base_id) or 0
    local lv = math.max(tonumber(av.level) or 0, 0)
    local hRow = cfgGet(cfgModule("henshin"), bid)
    local hlCfg = cfgModule("henshin_level")
    if hRow and hlCfg and hlCfg.get then
        local costId = num(hRow, "cost_id", 0)
        if costId > 0 and not cfgGet(hlCfg, costId, lv) then
            lv = 0
        end
    end
    return {
        id = tonumber(av.id) or 0,
        base_id = bid,
        level = lv,
        num = math.max(tonumber(av.num) or 1, 1),
        skin_id = tonumber(av.skin_id) or 0,
        awaken_level = tonumber(av.awaken_level) or 0,
        goldRecycling = type(av.goldRecycling) == "table" and av.goldRecycling or {},
        goldRecyclingCost = {},
        goldMagicOpen = tonumber(av.goldMagicOpen) or 0,
        goldUnion2Open = tonumber(av.goldUnion2Open) or 0,
        starLevel = tonumber(av.starLevel or av.star) or 0,
    }
end

function M.buildGetAvatar(acc)
    local st = avatarState(acc)
    local list, keys = {}, {}
    local henCfg = cfgModule("henshin")
    for k in pairs(st.list) do table.insert(keys, tostring(k)) end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local av = st.list[k]
        if type(av) == "table" then
            local bid = tonumber(av.base_id) or 0
            if bid > 0 and (not henCfg or cfgGet(henCfg, bid)) then
                table.insert(list, buildOneAvatar(av))
            end
        end
    end
    return {avatars = list}
end

function M.buildActiveAvatarPhoto(acc)
    local st = avatarState(acc)
    local c = getCol(acc)
    local list, seen = {}, {}
    local hhCfg = cfgModule("henshin_handbook")
    local function addMap(map)
        for k, v in pairs(map or {}) do
            local hid = tonumber(k)
            if hid and hid > 0 and v and not seen[hid] and (not hhCfg or cfgGet(hhCfg, hid)) then
                seen[hid] = true
                local lv = (type(v) == "number" and v > 0) and v or 1
                table.insert(list, {active_type = 5, active_id = hid, active_lv = lv})
            end
        end
    end
    addMap(st.photos)
    addMap(c.avatar_photos)
    table.sort(list, function(a, b) return a.active_id < b.active_id end)
    return {avatar_photo = list}
end

local function pushOpAvatar(r, acc, av, isInsert)
    if mid("ID_S2C_OpObject") then
        local built = buildOneAvatar(av)
        r:push(mid("ID_S2C_OpObject"), {
            user_id = acc.uid,
            avatar = isInsert and {insert = {built}} or {update = {built}},
        })
    end
end

function H.onEquipAvatar(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local avId = tonumber(msg.avatar_id) or 0
    local st = avatarState(acc)
    if avId == 0 then
        st.active_id, st.active_base_id = 0, 0
        acc.role.avatar_id, acc.role.avatar_base_id = 0, 0
    else
        local av = st.list[tostring(avId)]
        if not av then
            r:reply(id, {ret = RET().RET_ERROR, avatar_id = avId})
            return
        end
        st.active_id = avId
        st.active_base_id = tonumber(av.base_id) or 0
        acc.role.avatar_id = avId
        acc.role.avatar_base_id = st.active_base_id
    end
    local okL, LH = pcall(require, "app.offline.handlers.LoginHandler")
    if okL and LH and LH.buildUser and mid("ID_S2C_GetUser") then
        r:push(mid("ID_S2C_GetUser"), {user = LH.buildUser(acc)})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, avatar_id = avId})
end

function H.onEnhanceAvatar(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local avId = tonumber(msg.avatar_id) or 0
    local av = avatarState(acc).list[tostring(avId)]
    if not av then
        r:reply(id, {ret = RET().RET_ERROR, avatar_id = avId})
        return
    end
    local hRow = cfgGet(cfgModule("henshin"), tonumber(av.base_id) or 0)
    local costId = num(hRow, "cost_id", 0)
    local nextLv = (tonumber(av.level) or 0) + 1
    if costId <= 0 or cfgGet(cfgModule("henshin_level"), costId, nextLv) then
        av.level = nextLv
    end
    pushOpAvatar(r, acc, av, false)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, avatar_id = avId})
end

function H.onAvatarLifeRankUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local avId = tonumber(msg.avatar_id) or 0
    local av = avatarState(acc).list[tostring(avId)]
    if not av then
        r:reply(id, {ret = RET().RET_ERROR, avatar_id = avId, starLevel = 0})
        return
    end
    av.starLevel = math.min((tonumber(av.starLevel) or 0) + 1, 5)
    pushOpAvatar(r, acc, av, false)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, avatar_id = avId, starLevel = av.starLevel})
end

function H.onAvatarLifeRankReset(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local avId = tonumber(msg.avatar_id) or 0
    local av = avatarState(acc).list[tostring(avId)]
    if av then
        av.starLevel = 0
        pushOpAvatar(r, acc, av, false)
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, avatar_id = avId, awards = {}})
end

function H.onAvatarRecyclingUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local avId, upId = tonumber(msg.avatar_id) or 0, tonumber(msg.upgrade_id) or 1
    local av = avatarState(acc).list[tostring(avId)]
    if not av then
        r:reply(id, {ret = RET().RET_ERROR, avatar_id = avId, upgrade_id = upId})
        return
    end
    av.goldRecycling = av.goldRecycling or {}
    local found = false
    for _, kv in ipairs(av.goldRecycling) do
        if tonumber(kv.Key) == upId then
            kv.Value = (tonumber(kv.Value) or 0) + 1
            found = true
            break
        end
    end
    if not found then table.insert(av.goldRecycling, {Key = upId, Value = 1}) end
    pushOpAvatar(r, acc, av, false)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, avatar_id = avId, upgrade_id = upId})
end

function H.onAvatarRecyclingReset(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local avId = tonumber(msg.avatar_id) or 0
    local av = avatarState(acc).list[tostring(avId)]
    if av then
        av.goldRecycling = {}
        pushOpAvatar(r, acc, av, false)
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, avatar_id = avId, awards = {}})
end

function H.onAvatarEquipSkin(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local avId, skinId = tonumber(msg.avatar_id) or 0, tonumber(msg.skin_id) or 0
    local av = avatarState(acc).list[tostring(avId)]
    if av then
        av.skin_id = skinId
        pushOpAvatar(r, acc, av, false)
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, avatar_id = avId, skin_id = skinId})
end

function H.onRebornAvatar(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local avId = tonumber(msg.avatar_id) or 0
    local av = avatarState(acc).list[tostring(avId)]
    if av then
        av.level = 0
        pushOpAvatar(r, acc, av, false)
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = {}})
end

function H.onActiveAvatarPhoto(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local hid = tonumber(msg.id) or 0
    if hid <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, id = hid, lv = 0})
        return
    end
    local st = avatarState(acc)
    local lv = (tonumber(st.photos[tostring(hid)]) or 0) + 1
    st.photos[tostring(hid)] = lv
    getCol(acc).avatar_photos[tostring(hid)] = lv
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = hid, lv = lv})
end

function H.onAwakenLimitedRedAvatarPhoto(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local hid = tonumber(msg.id) or 0
    local st = avatarState(acc)
    local lv = (tonumber(st.photos[tostring(hid)]) or 0) + 1
    st.photos[tostring(hid)] = lv
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = hid, lv = lv})
end

function H.onGoldAvatarSetCamp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local newCamp = math.max(math.min(tonumber(msg.camp) or 1, 4), 1)
    local oldCamp = tonumber(acc.role.avatar_camp) or tonumber(acc.role.camp) or 1
    acc.role.avatar_camp = newCamp
    save(acc)
    r:reply(id, {ret = RET().RET_OK, camp = newCamp, old = oldCamp})
end

-- =============================================================================
-- SUB-MODUL E : SUKMA / GODSOUL / HEROSOUL
-- =============================================================================
local function godSoulState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.god_souls
    if type(st) ~= "table" then
        st = {list = {}}
        acc.modules.god_souls = st
    end
    st.list = type(st.list) == "table" and st.list or {}
    return st
end

local function buildOneGodSoul(gs)
    local bid = tonumber(gs.baseId or gs.base_id) or 0
    local cfg = cfgGet(cfgModule("soul"), bid)
    local maxLv = math.max(num(cfg, "max_level", 20), 1)
    local lv = math.max(math.min(tonumber(gs.level) or 1, maxLv), 1)
    return {
        id = tonumber(gs.id) or 0,
        baseId = bid,
        type = tonumber(gs.type) or num(cfg, "shape", 1),
        level = lv,
        exp = tonumber(gs.exp) or 0,
        totalExp = tonumber(gs.totalExp) or 0,
        star = tonumber(gs.star) or num(cfg, "star", 0),
        posIndex = tonumber(gs.posIndex or gs.pos) or 0,
        slotIndex = tonumber(gs.slotIndex) or 0,
        isLock = gs.isLock == true,
        blessPosIndex = tonumber(gs.blessPosIndex) or 0,
        blessSlotIndex = tonumber(gs.blessSlotIndex) or 0,
        awakening_level = tonumber(gs.awakening_level) or 0,
        awaken_star = tonumber(gs.awaken_star) or 0,
        awaken_star_cost = {},
    }
end

function M.buildGodSoulInfo(acc)
    local st = godSoulState(acc)
    local list, keys = {}, {}
    local sCfg = cfgModule("soul")
    for k in pairs(st.list) do table.insert(keys, tostring(k)) end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local gs = st.list[k]
        if type(gs) == "table" then
            local bid = tonumber(gs.baseId or gs.base_id) or 0
            if bid > 0 and (not sCfg or cfgGet(sCfg, bid)) then
                table.insert(list, buildOneGodSoul(gs))
            end
        end
    end
    return {ret = RET().RET_OK, godSoulInfos = list}
end

local function findGodSoul(acc, gsId)
    local st = godSoulState(acc)
    local direct = st.list[tostring(gsId)]
    if direct and tonumber(direct.id) == gsId then return direct, tostring(gsId) end
    for k, v in pairs(st.list) do
        if type(v) == "table" and tonumber(v.id) == gsId then
            return v, k
        end
    end
    return nil, nil
end

local function pushOpGodSoul(r, acc, ins, upd, del)
    if mid("ID_S2C_OpObject") then
        local g = {}
        if ins and #ins > 0 then g.insert = ins end
        if upd and #upd > 0 then g.update = upd end
        if del and #del > 0 then g.delete = del end
        if next(g) then
            r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, godSoul = g})
        end
    end
end

function H.onGetGodSoulInfo(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, M.buildGodSoulInfo(acc))
end

function H.onGodSoulEquip(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = godSoulState(acc)
    local slots, replaced, upd = {}, {}, {}
    for _, info in ipairs(msg.equipInfo or {}) do
        local pos = tonumber(info.position) or 1
        local slot = tonumber(info.slot) or 1
        local gsId = tonumber(info.id) or 0
        local gs = findGodSoul(acc, gsId)
        if gs then
            for _, other in pairs(st.list) do
                if tonumber(other.id) ~= gsId and tonumber(other.posIndex) == pos and tonumber(other.slotIndex) == slot then
                    other.posIndex, other.slotIndex = 0, 0
                    table.insert(replaced, tonumber(other.id))
                    table.insert(upd, buildOneGodSoul(other))
                end
            end
            gs.posIndex, gs.slotIndex = pos, slot
            table.insert(upd, buildOneGodSoul(gs))
            table.insert(slots, {slotId = slot, id = gsId, base_id = tonumber(gs.baseId or gs.base_id) or 0, pos = pos})
        end
    end
    pushOpGodSoul(r, acc, nil, upd, nil)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, godSoulSlot = slots, replace_soul = replaced, type = tonumber(msg.type) or 0})
end

function H.onGodSoulClear(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gsId = tonumber(msg.id) or 0
    local gs = findGodSoul(acc, gsId)
    if not gs then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local slotInfo = {slotId = tonumber(gs.slotIndex) or 0, id = gsId, base_id = tonumber(gs.baseId or gs.base_id) or 0, pos = tonumber(gs.posIndex) or 0}
    gs.posIndex, gs.slotIndex = 0, 0
    pushOpGodSoul(r, acc, nil, {buildOneGodSoul(gs)}, nil)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, godSoulSlot = slotInfo})
end

function H.onGodSoulLock(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gs = findGodSoul(acc, tonumber(msg.id) or 0)
    if not gs then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    gs.isLock = not (gs.isLock == true)
    local built = buildOneGodSoul(gs)
    pushOpGodSoul(r, acc, nil, {built}, nil)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, godSoulInfo = built})
end

function H.onGodSoulUpgrade(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gs = findGodSoul(acc, tonumber(msg.id) or 0)
    if not gs then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local cfg = cfgGet(cfgModule("soul"), tonumber(gs.baseId or gs.base_id) or 0)
    local maxLv = math.max(num(cfg, "max_level", 20), 1)
    gs.level = math.min((tonumber(gs.level) or 1) + 1, maxLv)
    local built = buildOneGodSoul(gs)
    pushOpGodSoul(r, acc, nil, {built}, nil)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, godSoulInfo = built, awards = {}})
end

function H.onGodSoulUpgradeOneKey(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local pos = tonumber(msg.pos) or 1
    local st = godSoulState(acc)
    local upd = {}
    for _, gs in pairs(st.list) do
        if tonumber(gs.posIndex) == pos then
            local cfg = cfgGet(cfgModule("soul"), tonumber(gs.baseId or gs.base_id) or 0)
            local maxLv = math.max(num(cfg, "max_level", 20), 1)
            gs.level = math.min((tonumber(gs.level) or 1) + 1, maxLv)
            table.insert(upd, buildOneGodSoul(gs))
        end
    end
    pushOpGodSoul(r, acc, nil, upd, nil)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, godSoulInfo = upd, awards = {}})
end

function H.onGodSoulStarUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gs = findGodSoul(acc, tonumber(msg.id) or 0)
    if not gs then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local cfg = cfgGet(cfgModule("soul"), tonumber(gs.baseId or gs.base_id) or 0)
    local nextId = num(cfg, "next_star", 0)
    if nextId > 0 and cfgGet(cfgModule("soul"), nextId) then
        gs.baseId = nextId
        gs.star = num(cfgGet(cfgModule("soul"), nextId), "star", (tonumber(gs.star) or 0) + 1)
    else
        gs.star = (tonumber(gs.star) or 0) + 1
    end
    local built = buildOneGodSoul(gs)
    pushOpGodSoul(r, acc, nil, {built}, nil)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, godSoulInfo = built})
end

function H.onGodSoulCompose(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local targetBase = tonumber(msg.target_id) or 0
    if targetBase <= 0 then
        local sCfg = cfgModule("soul")
        targetBase = (sCfg and sCfg.length and sCfg.length() > 0) and num(sCfg.indexOf(1), "id", 101) or 101
    end
    local uid = nextUid(acc, "god_soul", 4000)
    local gs = {id = uid, baseId = targetBase, level = 1, exp = 0, totalExp = 0, star = 0, posIndex = 0, slotIndex = 0, isLock = false}
    godSoulState(acc).list[tostring(uid)] = gs
    local built = buildOneGodSoul(gs)
    pushOpGodSoul(r, acc, {built}, nil, nil)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = uid, base_id = targetBase, godSoulInfos = {built}})
end

function H.onGodSoulMerge(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local baseId = tonumber(msg.base_id) or 0
    local uid = nextUid(acc, "god_soul", 4000)
    local gs = {id = uid, baseId = baseId, level = 1, exp = 0, totalExp = 0, star = 0, posIndex = 0, slotIndex = 0}
    godSoulState(acc).list[tostring(uid)] = gs
    pushOpGodSoul(r, acc, {buildOneGodSoul(gs)}, nil, nil)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, base_id = baseId, awards = {}})
end

function H.onGodSoulBlessEquip(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gsId = tonumber(msg.soul_id) or 0
    local bPos, bSlot = tonumber(msg.bless_pos) or 1, tonumber(msg.bless_slot) or 1
    local gs = findGodSoul(acc, gsId)
    if not gs then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local upd = {}
    for _, other in pairs(godSoulState(acc).list) do
        if tonumber(other.id) ~= gsId and tonumber(other.blessPosIndex) == bPos and tonumber(other.blessSlotIndex) == bSlot then
            other.blessPosIndex, other.blessSlotIndex = 0, 0
            table.insert(upd, buildOneGodSoul(other))
        end
    end
    gs.blessPosIndex, gs.blessSlotIndex = bPos, bSlot
    table.insert(upd, buildOneGodSoul(gs))
    pushOpGodSoul(r, acc, nil, upd, nil)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

function H.onGodSoulBlessClear(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gs = findGodSoul(acc, tonumber(msg.soul_id) or 0)
    if gs then
        gs.blessPosIndex, gs.blessSlotIndex = 0, 0
        pushOpGodSoul(r, acc, nil, {buildOneGodSoul(gs)}, nil)
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

function H.onGodSoulAwakening(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gs = findGodSoul(acc, tonumber(msg.id) or 0)
    if not gs then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    gs.awakening_level = (tonumber(gs.awakening_level) or 0) + 1
    local built = buildOneGodSoul(gs)
    pushOpGodSoul(r, acc, nil, {built}, nil)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, godSoulInfo = built})
end

function H.onGodSoulReborn(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gs = findGodSoul(acc, tonumber(msg.id) or 0)
    if gs then
        gs.level, gs.exp, gs.totalExp = 1, 0, 0
        pushOpGodSoul(r, acc, nil, {buildOneGodSoul(gs)}, nil)
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = {}})
end

function H.onGodSoulRecycle(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = godSoulState(acc)
    local del = {}
    for _, gid in ipairs(msg.ids or {}) do
        local _, k = findGodSoul(acc, tonumber(gid) or 0)
        if k then
            st.list[k] = nil
            table.insert(del, tonumber(gid))
        end
    end
    pushOpGodSoul(r, acc, nil, nil, del)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = {}})
end

-- =============================================================================
-- SUB-MODUL F : ARTEFAK PURBA / DUKUN PURBA (WIZARD & PERKAKAS WU)
-- =============================================================================
local function wizardState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.wizards
    if type(st) ~= "table" then
        st = {list = {}, equips = {}}
        acc.modules.wizards = st
    end
    st.list = type(st.list) == "table" and st.list or {}
    st.equips = type(st.equips) == "table" and st.equips or {}
    return st
end

local function buildOneWizard(w)
    local eqs = {}
    local src = w.equipments or w.equips or {}
    for k, v in pairs(src) do
        local slot = tonumber(k)
        local eid = tonumber(v) or 0
        if slot and slot > 0 and eid > 0 then
            table.insert(eqs, {Key = slot, Value = eid})
        end
    end
    table.sort(eqs, function(a, b) return a.Key < b.Key end)
    return {
        base_id = tonumber(w.base_id or w.id) or 0,
        equipments = eqs,
        isActive = (w.isActive == true or w.active == true),
    }
end

local function buildOneWizardEquip(eq)
    local bid = tonumber(eq.base_id) or 0
    local lv = math.max(tonumber(eq.level) or 1, 1)
    local cfg = cfgGet(cfgModule("wizard_equipment"), bid)
    local lvCfg = cfgModule("wizard_equipment_levelup")
    if cfg and lvCfg and lvCfg.get then
        local tpl = num(cfg, "levelup", 0)
        if tpl > 0 and not cfgGet(lvCfg, tpl, lv) then
            lv = 1
        end
    end
    return {
        id = tonumber(eq.id) or 0,
        base_id = bid,
        level = lv,
        exp = tonumber(eq.exp) or 0,
        equip_wizard = tonumber(eq.equip_wizard) or 0,
    }
end

function M.buildWizardMgr(acc)
    local st = wizardState(acc)
    local wizards, wKeys = {}, {}
    local wCfg = cfgModule("wizard")
    for k in pairs(st.list) do table.insert(wKeys, tonumber(k)) end
    table.sort(wKeys)
    for _, k in ipairs(wKeys) do
        local w = st.list[tostring(k)]
        if type(w) == "table" and k > 0 and (not wCfg or cfgGet(wCfg, k)) then
            table.insert(wizards, buildOneWizard(w))
        end
    end
    local equips, eKeys = {}, {}
    local weCfg = cfgModule("wizard_equipment")
    for k in pairs(st.equips) do table.insert(eKeys, tostring(k)) end
    table.sort(eKeys)
    for _, k in ipairs(eKeys) do
        local eq = st.equips[k]
        if type(eq) == "table" then
            local bid = tonumber(eq.base_id) or 0
            if bid > 0 and (not weCfg or cfgGet(weCfg, bid)) then
                table.insert(equips, buildOneWizardEquip(eq))
            end
        end
    end
    return {wizards = wizards, wizard_equipments = equips}
end

local function findWizardEquip(acc, eqId)
    local st = wizardState(acc)
    local direct = st.equips[tostring(eqId)]
    if direct and tonumber(direct.id) == eqId then return direct end
    for _, v in pairs(st.equips) do
        if type(v) == "table" and tonumber(v.id) == eqId then
            return v
        end
    end
    return nil
end

function H.onWizardGetInfo(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, wizard_mgr = M.buildWizardMgr(acc)})
end

function H.onWizardActive(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local wid = tonumber(msg.wizard_base_id) or 0
    if wid <= 0 or not cfgGet(cfgModule("wizard"), wid) then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local st = wizardState(acc)
    local w = st.list[tostring(wid)] or {base_id = wid, equipments = {}, isActive = false}
    w.base_id = wid
    w.isActive = true
    st.list[tostring(wid)] = w
    local built = buildOneWizard(w)
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, wizard = {update = {built}}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, wizard = built})
end

function H.onWizardTakeOnEquipment(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local wid = tonumber(msg.wizard_base_id) or 0
    local st = wizardState(acc)
    local w = st.list[tostring(wid)] or {base_id = wid, equipments = {}, isActive = false}
    w.base_id = wid
    w.equipments = w.equipments or w.equips or {}
    st.list[tostring(wid)] = w
    local eqIds, updEq = {}, {}
    local beforeWiz = nil
    for _, eidRaw in ipairs(msg.equipment_id or {}) do
        local eid = tonumber(eidRaw) or 0
        local eq = findWizardEquip(acc, eid)
        if eq then
            local cfg = cfgGet(cfgModule("wizard_equipment"), tonumber(eq.base_id) or 0)
            local slot = math.max(num(cfg, "type", 1), 1)
            local prevWid = tonumber(eq.equip_wizard) or 0
            if prevWid > 0 and prevWid ~= wid and st.list[tostring(prevWid)] then
                local pw = st.list[tostring(prevWid)]
                for sk, sv in pairs(pw.equipments or {}) do
                    if tonumber(sv) == eid then pw.equipments[sk] = nil end
                end
                beforeWiz = buildOneWizard(pw)
            end
            w.equipments[tostring(slot)] = eid
            eq.equip_wizard = wid
            table.insert(eqIds, eid)
            table.insert(updEq, buildOneWizardEquip(eq))
        end
    end
    if #updEq > 0 and mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, wizard_equipment = {update = updEq}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, equipment_id = eqIds, wizard = buildOneWizard(w), wizard_before = beforeWiz})
end

function H.onWizardTakeOffEquipment(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local wid = tonumber(msg.wizard_base_id) or 0
    local st = wizardState(acc)
    local w = st.list[tostring(wid)]
    local eqIds, updEq = {}, {}
    for _, eidRaw in ipairs(msg.equipment_id or {}) do
        local eid = tonumber(eidRaw) or 0
        local eq = findWizardEquip(acc, eid)
        if eq then
            eq.equip_wizard = 0
            table.insert(eqIds, eid)
            table.insert(updEq, buildOneWizardEquip(eq))
        end
        if w and type(w.equipments) == "table" then
            for sk, sv in pairs(w.equipments) do
                if tonumber(sv) == eid then w.equipments[sk] = nil end
            end
        end
    end
    if #updEq > 0 and mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, wizard_equipment = {update = updEq}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, equipment_id = eqIds, wizard = w and buildOneWizard(w) or nil})
end

function H.onWizardEquipmentLevelUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eid = tonumber(msg.equipment_id) or 0
    local eq = findWizardEquip(acc, eid)
    if not eq then
        r:reply(id, {ret = RET().RET_ERROR, equipment_id = eid})
        return
    end
    local prevLv, prevExp = tonumber(eq.level) or 1, tonumber(eq.exp) or 0
    local cfg = cfgGet(cfgModule("wizard_equipment"), tonumber(eq.base_id) or 0)
    local tpl = num(cfg, "levelup", 0)
    if tpl <= 0 or cfgGet(cfgModule("wizard_equipment_levelup"), tpl, prevLv + 1) then
        eq.level = prevLv + 1
    end
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, wizard_equipment = {update = {buildOneWizardEquip(eq)}}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        equipment_id = eid,
        level = eq.level,
        exp = eq.exp or 0,
        before_level = prevLv,
        before_exp = prevExp,
        back_awards = {},
    })
end

function H.onWizardEquipmentReborn(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eid = tonumber(msg.equipment_id) or 0
    local eq = findWizardEquip(acc, eid)
    if eq then
        eq.level, eq.exp = 1, 0
        if mid("ID_S2C_OpObject") then
            r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, wizard_equipment = {update = {buildOneWizardEquip(eq)}}})
        end
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, equipment_id = eid, awards = {}})
end

function H.onWizardEquipmentAwaken(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eid = tonumber(msg.equipment_id) or 0
    local eq = findWizardEquip(acc, eid)
    if not eq then
        r:reply(id, {ret = RET().RET_ERROR, id = eid})
        return
    end
    local cfg = cfgGet(cfgModule("wizard_equipment"), tonumber(eq.base_id) or 0)
    local newBase = num(cfg, "awaken_id", 0)
    if newBase > 0 and cfgGet(cfgModule("wizard_equipment"), newBase) then
        eq.base_id = newBase
    end
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {user_id = acc.uid, wizard_equipment = {update = {buildOneWizardEquip(eq)}}})
    end
    syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = eid})
end

-- =============================================================================
-- BONUS CP ENDGAME REAL-TIME
-- =============================================================================
function M.endgameBonusPct(acc)
    if not acc or type(acc.modules) ~= "table" then return 0 end
    local pct = 0
    local ia = acc.modules.immortal_artifacts
    if type(ia) == "table" and type(ia.list) == "table" then
        for _, a in pairs(ia.list) do
            pct = pct + 0.005 + 0.002 * (tonumber(a.star) or 0)
        end
    end
    local mg = acc.modules.magic
    if type(mg) == "table" and type(mg.spells) == "table" then
        for _, sp in pairs(mg.spells) do
            pct = pct + 0.003 * (tonumber(sp.level) or 1)
        end
    end
    local av = acc.modules.avatars
    if type(av) == "table" and type(av.list) == "table" then
        for _, a in pairs(av.list) do
            pct = pct + 0.004 + 0.001 * (tonumber(a.level) or 0)
        end
    end
    local gs = acc.modules.god_souls
    if type(gs) == "table" and type(gs.list) == "table" then
        for _, s in pairs(gs.list) do
            if (tonumber(s.posIndex) or 0) > 0 then
                pct = pct + 0.005 + 0.001 * (tonumber(s.level) or 1)
            end
        end
    end
    local wz = acc.modules.wizards
    if type(wz) == "table" and type(wz.list) == "table" then
        for _, w in pairs(wz.list) do
            if w.isActive == true or w.active == true then
                pct = pct + 0.01
            end
        end
    end
    local fa = acc.modules.fairy_array
    if type(fa) == "table" and type(fa.levels) == "table" then
        for _, lv in pairs(fa.levels) do
            pct = pct + 0.002 * (tonumber(lv) or 0)
        end
    end
    return math.min(pct, M.ENDGAME_BONUS_CAP)
end

-- =============================================================================
-- PLAN FIX 18: SUB-MODUL G..M (FairyArray, BattleSoulDraw, GemMaze, SoulTower,
--              WizardTrial, EinherjarTower, Theatre, Library, Crusade,
--              FairBattle, PeakPvp)
-- Seluruh helper diletakkan di U18 dan handler di H agar aman dari batas
-- 60 upvalue & 200 local LuaJIT ARM64.
-- =============================================================================
local U18 = {}

function U18.nextReportId(acc)
    acc.modules = acc.modules or {}
    acc.modules.p18_report_seq = (tonumber(acc.modules.p18_report_seq) or 0) + 1
    return (tonumber(acc.uid) or 1) * 100000 + 80000 + acc.modules.p18_report_seq
end

function U18.buildSimpleUserFromAcc(acc)
    local role = acc.role or {}
    local f = acc.modules and acc.modules.formation or {}
    local heroIds = {}
    local heroList = acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}
    for i = 1, 6 do
        local hid = tonumber(f.hero_ids and f.hero_ids[i]) or 0
        local h = hid > 0 and heroList[tostring(hid)] or nil
        if h and (tonumber(h.base_id) or 0) > 0 then
            table.insert(heroIds, tonumber(h.base_id))
        end
    end
    return {
        user_id = tonumber(acc.uid) or 1,
        name = tostring(acc.name or "Player"),
        officer_level = tonumber(role.officer_level) or 0,
        leader = tonumber(role.base_id) or 7001,
        avatar_base_id = tonumber(role.avatar_base_id) or 0,
        title = tonumber(role.title) or 0,
        level = tonumber(role.level) or 1,
        power = tonumber(role.power) or 10000,
        guild_name = "",
        rank_lv = 0,
        head_frame_id = tonumber(role.head_frame_id) or 1,
        heros = heroIds,
        guild_flag = 0,
        avatar_skin_id = 0,
        hero_stars = {},
        hero_detail = {},
        server_name = G_OfflineDB and G_OfflineDB.getServerName and G_OfflineDB.getServerName(acc.server_id) or "SEA-1",
        division = 1,
        server_id = tonumber(acc.server_id) or 1,
        guild_id = tonumber(acc.modules and acc.modules.guild and acc.modules.guild.guild_id) or 0,
        up_gold_heros = {},
    }
end

function U18.buildSimpleUserFromBot(bot, sid)
    local heros = {}
    for _, h in ipairs(bot.heroes or bot.heros or {}) do
        local bid = type(h) == "table" and tonumber(h.base_id) or tonumber(h)
        if bid and bid > 0 then table.insert(heros, bid) end
    end
    if #heros == 0 then heros = {7001, 1501, 2501, 3501, 4501, 1502} end
    return {
        user_id = tonumber(bot.uid) or 90000001,
        name = tostring(bot.name or "Bot"),
        officer_level = tonumber(bot.officer_level) or 5,
        leader = tonumber(bot.base_id or bot.leader) or 7001,
        avatar_base_id = tonumber(bot.avatar_base_id) or 0,
        title = tonumber(bot.title) or 0,
        level = tonumber(bot.level) or 100,
        power = tonumber(bot.power) or 1000000,
        guild_name = tostring(bot.guild_name or ""),
        rank_lv = tonumber(bot.rank_lv) or 8,
        head_frame_id = tonumber(bot.head_frame_id) or 1,
        heros = heros,
        guild_flag = tonumber(bot.guild_flag) or 0,
        avatar_skin_id = 0,
        hero_stars = {},
        hero_detail = {},
        server_name = G_OfflineDB and G_OfflineDB.getServerName and G_OfflineDB.getServerName(sid) or "SEA-1",
        division = 1,
        server_id = tonumber(sid) or 1,
        guild_id = tonumber(bot.guild_id) or 0,
        up_gold_heros = {},
    }
end

function U18.getBots(acc, limit)
    local okE, Engine = pcall(require, "app.offline.OfflineBotEngine")
    if not okE or not Engine or not Engine.getServerBots then return {} end
    local okB, cache = pcall(Engine.getServerBots, acc.server_id)
    if not okB or type(cache) ~= "table" then return {} end
    local bots = cache.sorted or cache.bots or cache
    if type(bots) ~= "table" then return {} end
    local res = {}
    local n = math.min(#bots, limit or 20)
    for i = 1, n do
        if bots[i] then table.insert(res, bots[i]) end
    end
    return res
end

function U18.buildQuickReport(acc, isWin, defName, defPower, defBaseId)
    local okB, BB = pcall(require, "app.offline.OfflineBattleBuilder")
    if okB and BB and BB.buildSimpleReport then
        local okR, rep = pcall(BB.buildSimpleReport, acc, {
            is_win = isWin ~= false,
            defense_name = defName or "Guardian",
            defense_power = defPower or math.floor((tonumber(acc.role and acc.role.power) or 10000) * 0.7),
            defense_base_id = defBaseId or 1501,
        })
        if okR and type(rep) == "table" then return rep end
    end
    return {
        waves = {},
        pk_type = 1,
        is_win = isWin ~= false,
        skill_ids = {},
        attack_name = tostring(acc.name or "Player"),
        attack_base_id = tonumber(acc.role and acc.role.base_id) or 7001,
        attack_power = tonumber(acc.role and acc.role.power) or 10000,
        attack_hurt = 100000,
        defense_name = defName or "Guardian",
        defense_base_id = defBaseId or 1501,
        defense_power = defPower or 5000,
        attack_officer_level = tonumber(acc.role and acc.role.officer_level) or 0,
        defense_officer_level = 1,
        max_round_num = 20,
        first_order = 1,
        achievements = {},
        version = 1,
    }
end

-- -----------------------------------------------------------------------------
-- SUB-MODUL G : FORMASI PERI (FairyArray 33960 / 33962 / 33965)
-- -----------------------------------------------------------------------------
function U18.fairyState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.fairy_array
    if type(st) ~= "table" then
        st = {levels = {}, res_provide = {}}
        acc.modules.fairy_array = st
    end
    st.levels = type(st.levels) == "table" and st.levels or {}
    st.res_provide = type(st.res_provide) == "table" and st.res_provide or {}
    local faCfg = cfgModule("fairy_array")
    if faCfg and faCfg.length then
        for i = 1, faCfg.length() do
            local row = faCfg.indexOf(i)
            local fid = num(row, "id", 0)
            if fid > 0 and st.levels[tostring(fid)] == nil then
                st.levels[tostring(fid)] = 0
            end
        end
    end
    return st
end

function H.onGetFairyArray(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.fairyState(acc)
    local arr = {}
    for k, lv in pairs(st.levels) do
        local fid = tonumber(k) or 0
        if fid > 0 then
            table.insert(arr, {id = fid, level = tonumber(lv) or 0})
        end
    end
    table.sort(arr, function(a, b) return a.id < b.id end)
    local prov = {}
    for k, v in pairs(st.res_provide) do
        local hid = tonumber(k) or 0
        local val = tonumber(v) or 0
        if hid > 0 and val > 0 then
            table.insert(prov, {Key = hid, Value = val})
        end
    end
    r:reply(id, {ret = RET().RET_OK, fairy_arrays = arr, res_provide_info = prov})
end

function H.onFairyArrayUpgrade(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local fid = tonumber(msg.id) or 1
    local st = U18.fairyState(acc)
    local curLv = tonumber(st.levels[tostring(fid)]) or 0
    local nextLv = curLv + 1
    local faCfg = cfgModule("fairy_array")
    local lvCfg = cfgModule("fairy_array_levelup")
    local row = cfgGet(faCfg, fid)
    local lvupId = num(row, "lvup_id", fid)
    local op = Inv.newOp(acc)
    if lvCfg and lvCfg.length then
        for i = 1, lvCfg.length() do
            local lr = lvCfg.indexOf(i)
            if lr and num(lr, "id", 0) == lvupId and num(lr, "level", -1) == nextLv then
                for k = 1, 2 do
                    local pt = num(lr, "price" .. k .. "_type", 0)
                    local pv = num(lr, "price" .. k .. "_value", 0)
                    local ps = num(lr, "price" .. k .. "_size", 0)
                    if pt > 0 and ps > 0 then Inv.cost(acc, op, pt, pv, ps) end
                end
                break
            end
        end
    end
    st.levels[tostring(fid)] = nextLv
    Inv.flush(r, op)
    syncPower(r, acc)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        fairy_array = {id = fid, level = nextLv},
        power = tonumber(acc.role and acc.role.power) or 0,
    })
end

function H.onFairyArrayResInfoClear(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.fairyState(acc)
    st.res_provide = {}
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

-- -----------------------------------------------------------------------------
-- SUB-MODUL H : REKRUT ROH PERANG (BattleSoulDraw 37120 / 37123 / 37125)
-- -----------------------------------------------------------------------------
function U18.bsDrawState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.battle_soul_draw
    if type(st) ~= "table" then
        st = {draw_battle_soul = 8101, lucky_cnt = 0, is_first_meet = false, first_meet_lucky = 0, today_cnt = 0, day = serverDay(acc)}
        acc.modules.battle_soul_draw = st
    end
    local d = serverDay(acc)
    if st.day ~= d then
        st.day = d
        st.today_cnt = 0
    end
    if (tonumber(st.draw_battle_soul) or 0) <= 0 then
        local bsCfg = cfgModule("battle_soul")
        st.draw_battle_soul = (bsCfg and bsCfg.length and bsCfg.length() > 0) and num(bsCfg.indexOf(1), "id", 8101) or 8101
    end
    return st
end

function H.onGetBattleSoulDrawInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.bsDrawState(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        draw_battle_soul = tonumber(st.draw_battle_soul) or 8101,
        lucky_cnt = tonumber(st.lucky_cnt) or 0,
        is_first_meet = st.is_first_meet == true,
        first_meet_lucky = tonumber(st.first_meet_lucky) or 0,
        today_cnt = tonumber(st.today_cnt) or 0,
    })
end

function H.onSetBattleSoulDraw(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local baseId = tonumber(msg.base_id) or 8101
    local st = U18.bsDrawState(acc)
    st.draw_battle_soul = baseId
    save(acc)
    r:reply(id, {ret = RET().RET_OK, base_id = baseId})
end

function H.onDrawBattleSoul(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.bsDrawState(acc)
    local times = math.min(math.max(math.floor(tonumber(msg.times) or 1), 1), 10)
    local targetSoul = tonumber(st.draw_battle_soul) or 8101
    local bsRow = cfgGet(cfgModule("battle_soul"), targetSoul)
    local fragId = num(bsRow, "fragment", 400001)
    local awards = {}
    local op = Inv.newOp(acc)
    for i = 1, times do
        st.lucky_cnt = (tonumber(st.lucky_cnt) or 0) + 1
        st.today_cnt = (tonumber(st.today_cnt) or 0) + 1
        if st.lucky_cnt >= 50 or (i == times and times == 10 and (st.today_cnt % 20 == 0)) then
            st.lucky_cnt = 0
            table.insert(awards, {type = Inv.TYPE_BATTLE_SOUL, value = targetSoul, size = 1})
        else
            table.insert(awards, {type = Inv.TYPE_FRAGMENT, value = fragId, size = (i % 3 == 0) and 5 or 2})
        end
    end
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        awards = awards,
        is_first_meet = msg.is_first_meet == true,
        today_cnt = st.today_cnt,
    })
end

-- -----------------------------------------------------------------------------
-- SUB-MODUL I : LABIRIN PERMATA (GemMaze 36600..36612)
-- -----------------------------------------------------------------------------
function U18.mazeState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.gem_maze
    if type(st) ~= "table" then
        st = {max_open_floor = 1, max_pass_floor = 0, floors = {}, reports = {}}
        acc.modules.gem_maze = st
    end
    st.floors = type(st.floors) == "table" and st.floors or {}
    st.reports = type(st.reports) == "table" and st.reports or {}
    st.max_open_floor = math.max(tonumber(st.max_open_floor) or 1, 1)
    st.max_pass_floor = tonumber(st.max_pass_floor) or 0
    return st
end

function U18.ensureMazeFloor(st, floorNum)
    local key = tostring(floorNum)
    if type(st.floors[key]) == "table" then
        return st.floors[key]
    end
    local monsters = {}
    local mCfg = cfgModule("maze_monster")
    if mCfg and mCfg.length then
        for i = 1, mCfg.length() do
            local row = mCfg.indexOf(i)
            if row and num(row, "floor", 0) == floorNum then
                table.insert(monsters, {
                    monster_type = num(row, "type", 2),
                    order = num(row, "order", 1),
                    state = true,
                })
            end
        end
    end
    local boxes = {}
    local bCfg = cfgModule("maze_box")
    if bCfg and bCfg.length then
        for i = 1, bCfg.length() do
            local row = bCfg.indexOf(i)
            if row and num(row, "floor", 0) == floorNum then
                table.insert(boxes, {box = num(row, "box", 1), state = true})
            end
        end
    end
    local fl = {
        floor = floorNum,
        monsters = monsters,
        boxes = boxes,
        is_award = false,
        schedule = 0,
        is_pass = false,
    }
    st.floors[key] = fl
    return fl
end

function U18.recalcMazeFloor(fl)
    local total = #fl.monsters + #fl.boxes
    local done = 0
    local bossAlive = false
    for _, m in ipairs(fl.monsters) do
        if m.state == false then
            done = done + 1
        elseif m.monster_type == 3 then
            bossAlive = true
        end
    end
    for _, b in ipairs(fl.boxes) do
        if b.state == false then done = done + 1 end
    end
    fl.schedule = total > 0 and math.floor(done * 100 / total) or 100
    if not bossAlive and done > 0 then fl.is_pass = true end
end

function H.onGemMazeEnterScene(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.mazeState(acc)
    local floors = {}
    for flNum = 1, st.max_open_floor do
        table.insert(floors, U18.ensureMazeFloor(st, flNum))
    end
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        floors = floors,
        max_open_floor = st.max_open_floor,
        max_pass_floor = st.max_pass_floor,
    })
end

function H.onGemMazeEnterFloor(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local flNum = math.max(math.floor(tonumber(msg.floor) or 1), 1)
    local st = U18.mazeState(acc)
    local fl = U18.ensureMazeFloor(st, flNum)
    if flNum > st.max_open_floor then st.max_open_floor = flNum end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, floor = fl, max_open_floor = st.max_open_floor})
end

function H.onGemMazeAttackMonster(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local flNum = math.max(math.floor(tonumber(msg.floor) or 1), 1)
    local mType = tonumber(msg.monster_type) or 2
    local mOrder = tonumber(msg.order) or 1
    local st = U18.mazeState(acc)
    local fl = U18.ensureMazeFloor(st, flNum)
    for _, m in ipairs(fl.monsters) do
        if m.monster_type == mType and m.order == mOrder then
            m.state = false
            break
        end
    end
    local awards = {}
    local mCfg = cfgModule("maze_monster")
    if mCfg and mCfg.length then
        for i = 1, mCfg.length() do
            local row = mCfg.indexOf(i)
            if row and num(row, "floor", 0) == flNum and num(row, "type", 0) == mType and num(row, "order", 0) == mOrder then
                for k = 1, 4 do
                    local ty, val, sz = num(row, "type" .. k, 0), num(row, "value" .. k, 0), num(row, "size" .. k, 0)
                    if ty > 0 and sz > 0 then table.insert(awards, {type = ty, value = val, size = sz}) end
                end
                break
            end
        end
    end
    if #awards == 0 then
        table.insert(awards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000})
    end
    U18.recalcMazeFloor(fl)
    if fl.is_pass then
        st.max_pass_floor = math.max(st.max_pass_floor, flNum)
        local mfCfg = cfgModule("maze_floor")
        local maxFl = (mfCfg and mfCfg.length and mfCfg.length()) or 50
        st.max_open_floor = math.min(math.max(st.max_open_floor, flNum + 1), maxFl)
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    local repId = U18.nextReportId(acc)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        floor = flNum,
        monster_type = mType,
        order = mOrder,
        result = {
            is_win = true,
            report_id = repId,
            user_reduce_hp = 0,
            monster_reduce_hp = 100,
            awards = awards,
        },
    })
end

function H.onGemMazeOpenBox(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local flNum = math.max(math.floor(tonumber(msg.floor) or 1), 1)
    local boxId = tonumber(msg.box) or 1
    local st = U18.mazeState(acc)
    local fl = U18.ensureMazeFloor(st, flNum)
    for _, b in ipairs(fl.boxes) do
        if b.box == boxId then b.state = false break end
    end
    local awards = {}
    local bCfg = cfgModule("maze_box")
    if bCfg and bCfg.length then
        for i = 1, bCfg.length() do
            local row = bCfg.indexOf(i)
            if row and num(row, "floor", 0) == flNum and num(row, "box", 0) == boxId then
                for k = 1, 4 do
                    local ty, val, sz = num(row, "type" .. k, 0), num(row, "value" .. k, 0), num(row, "size" .. k, 0)
                    if ty > 0 and sz > 0 then table.insert(awards, {type = ty, value = val, size = sz}) end
                end
                break
            end
        end
    end
    if #awards == 0 then
        table.insert(awards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 5000})
    end
    U18.recalcMazeFloor(fl)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, floor = flNum, box = boxId, awards = awards})
end

function H.onGemMazeGainFloorAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local flNum = math.max(math.floor(tonumber(msg.floor) or 1), 1)
    local st = U18.mazeState(acc)
    local fl = U18.ensureMazeFloor(st, flNum)
    local awards = {}
    if not fl.is_award then
        fl.is_award = true
        local mfRow = cfgGet(cfgModule("maze_floor"), flNum)
        if mfRow then
            for k = 1, 4 do
                local ty, val, sz = num(mfRow, "type" .. k, 0), num(mfRow, "value" .. k, 0), num(mfRow, "size" .. k, 0)
                if ty > 0 and sz > 0 then table.insert(awards, {type = ty, value = val, size = sz}) end
            end
        end
        if #awards == 0 then
            table.insert(awards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 100})
        end
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
        save(acc)
    end
    r:reply(id, {ret = RET().RET_OK, floor = flNum, awards = awards})
end

function H.onGemMazeGetReportList(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.mazeState(acc)
    r:reply(id, {ret = RET().RET_OK, report_list = st.reports or {}})
end

function H.onGemMazeAttackMonsterOneKey(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local flNum = math.max(math.floor(tonumber(msg.floor) or 1), 1)
    local st = U18.mazeState(acc)
    local fl = U18.ensureMazeFloor(st, flNum)
    for _, m in ipairs(fl.monsters) do m.state = false end
    for _, b in ipairs(fl.boxes) do b.state = false end
    fl.is_pass = true
    fl.schedule = 100
    st.max_pass_floor = math.max(st.max_pass_floor, flNum)
    st.max_open_floor = math.max(st.max_open_floor, flNum + 1)
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 25000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, reason = 0, awards = awards, floors = {fl}, max_open_floor = st.max_open_floor})
end

-- -----------------------------------------------------------------------------
-- SUB-MODUL J : MENARA SUKMA (SoulTower 38500..38510)
-- -----------------------------------------------------------------------------
function U18.soulTowerState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.soul_tower
    if type(st) ~= "table" then
        st = {
            round = 1,
            star_num = 0,
            formation = {
                {battle_type = 1, pos_data = {{formation_idx = 1, battle_pos = 1}}},
                {battle_type = 2, pos_data = {{formation_idx = 2, battle_pos = 1}, {formation_idx = 3, battle_pos = 2}}},
                {battle_type = 3, pos_data = {{formation_idx = 4, battle_pos = 1}, {formation_idx = 5, battle_pos = 2}, {formation_idx = 6, battle_pos = 3}}},
            },
            dungeons = {},
            star_reward = {},
        }
        acc.modules.soul_tower = st
    end
    st.dungeons = type(st.dungeons) == "table" and st.dungeons or {}
    st.star_reward = type(st.star_reward) == "table" and st.star_reward or {}
    st.formation = type(st.formation) == "table" and st.formation or {}
    return st
end

function H.onSoulTowerGetInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.soulTowerState(acc)
    local dlist = {}
    for k, stars in pairs(st.dungeons) do
        table.insert(dlist, {dungeon = tonumber(k) or 1, stars = tonumber(stars) or 0})
    end
    table.sort(dlist, function(a, b) return a.dungeon < b.dungeon end)
    r:reply(id, {
        ret = RET().RET_OK,
        round = tonumber(st.round) or 1,
        star_num = tonumber(st.star_num) or 0,
        formation = st.formation,
        dungeon_data = dlist,
        star_reward = st.star_reward,
        day_in_round = 1,
        self_rank = 1,
    })
end

function H.onSoulTowerGetRank(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.soulTowerState(acc)
    local t = serverNow(acc)
    local list = {
        {
            user_id = acc.uid,
            officer_level = tonumber(acc.role and acc.role.officer_level) or 0,
            power = tonumber(acc.role and acc.role.power) or 10000,
            time = t,
            name = tostring(acc.name or "Player"),
            star_num = tonumber(st.star_num) or 0,
            guild_name = "",
            avatar_id = tonumber(acc.role and acc.role.avatar_base_id) or 0,
            avatar_skin_id = 0,
            head_frame_id = tonumber(acc.role and acc.role.head_frame_id) or 1,
            base_id = tonumber(acc.role and acc.role.base_id) or 7001,
            server_id = acc.server_id,
            level = tonumber(acc.role and acc.role.level) or 1,
        }
    }
    local bots = U18.getBots(acc, 15)
    for i, b in ipairs(bots) do
        table.insert(list, {
            user_id = tonumber(b.uid) or (90000000 + i),
            officer_level = tonumber(b.officer_level) or 5,
            power = tonumber(b.power) or 1000000,
            time = t - i * 60,
            name = tostring(b.name or ("Bot" .. i)),
            star_num = math.max((tonumber(st.star_num) or 3) - i, 0),
            guild_name = tostring(b.guild_name or ""),
            avatar_id = tonumber(b.avatar_base_id) or 0,
            avatar_skin_id = 0,
            head_frame_id = tonumber(b.head_frame_id) or 1,
            base_id = tonumber(b.base_id or b.leader) or 7001,
            server_id = acc.server_id,
            level = tonumber(b.level) or 100,
        })
    end
    r:reply(id, {ret = RET().RET_OK, rank_data = list, self_rank = 1})
end

function H.onSoulTowerSetFormation(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.soulTowerState(acc)
    st.formation = type(msg.formation) == "table" and msg.formation or st.formation
    save(acc)
    r:reply(id, {ret = RET().RET_OK, formation = st.formation})
end

function H.onSoulTowerChallenge(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.soulTowerState(acc)
    local dId = math.max(tonumber(msg.dungeon) or 1, 1)
    local prevStars = tonumber(st.dungeons[tostring(dId)]) or 0
    local newStars = 3
    if newStars > prevStars then
        st.dungeons[tostring(dId)] = newStars
        st.star_num = (tonumber(st.star_num) or 0) + (newStars - prevStars)
    end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 20000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    local myPow = tonumber(acc.role and acc.role.power) or 100000
    local heroBase = tonumber(acc.role and acc.role.base_id) or 7001
    local reports, bdata = {}, {}
    for bt = 1, 3 do
        table.insert(reports, {battle_type = bt, win = 1, waves = {{hp = 100, monster_hp = 0, sign = 1}}})
        table.insert(bdata, {
            battle_type = bt,
            hero_avatar = {{avatar = heroBase, pos = 1, avatar_skin_id = 0, hero_up_gold = 0}},
            monster_avatar = {{avatar = 1503, pos = 1, avatar_skin_id = 0, hero_up_gold = 0}},
            power = myPow,
            monster_power = math.floor(myPow * 0.6),
            win = 1,
            report = U18.nextReportId(acc),
        })
    end
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        reports = reports,
        dungeon_data = {dungeon = dId, stars = newStars},
        awards = awards,
        battle_data = bdata,
        star_num = st.star_num,
    })
end

function H.onSoulTowerGetStarReward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.soulTowerState(acc)
    local rid = tonumber(msg.id) or 1
    local has = false
    for _, v in ipairs(st.star_reward) do
        if tonumber(v) == rid then has = true break end
    end
    local awards = {}
    if not has then
        table.insert(st.star_reward, rid)
        awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 100}}
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
        save(acc)
    end
    r:reply(id, {ret = RET().RET_OK, star_reward = st.star_reward, awards = awards})
end

function H.onSoulTowerGetReport(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, report = U18.buildQuickReport(acc, true, "Soul Guardian")})
end

-- -----------------------------------------------------------------------------
-- SUB-MODUL K : UJIAN DUKUN (WizardTrial 40401..40434)
-- -----------------------------------------------------------------------------
function U18.wizardTrialState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.wizard_trial
    if type(st) ~= "table" then
        st = {award_time = 0, assist_award_time = 0, scores = {}, follows = {}, repeated = {}}
        acc.modules.wizard_trial = st
    end
    st.scores = type(st.scores) == "table" and st.scores or {}
    st.follows = type(st.follows) == "table" and st.follows or {}
    st.repeated = type(st.repeated) == "table" and st.repeated or {}
    return st
end

function H.onEnterWizardTrial(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local diffId = math.max(tonumber(msg.id) or 1, 1)
    local st = U18.wizardTrialState(acc)
    local bosses = {}
    local dCfg = cfgModule("wizard_trial_dungeon")
    if dCfg and dCfg.length then
        for i = 1, dCfg.length() do
            local row = dCfg.indexOf(i)
            if row and num(row, "diff_id", 0) == diffId then
                local bid = num(row, "id", 0)
                if bid > 0 then
                    table.insert(bosses, {
                        id = bid,
                        relive_time = 0,
                        challenge_count = 0,
                        is_follow = st.follows[tostring(bid)] == true,
                        point = tonumber(st.scores[tostring(bid)]) or 0,
                    })
                end
            end
        end
    end
    r:reply(id, {
        ret = RET().RET_OK,
        bosses = bosses,
        award_time = tonumber(st.award_time) or 0,
        assist_award_time = tonumber(st.assist_award_time) or 0,
        award_time_limit = 5,
    })
end

function H.onEnterWizardTrialBoss(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local bossId = tonumber(msg.boss_id) or 101
    local st = U18.wizardTrialState(acc)
    local t = serverNow(acc)
    local myScore = tonumber(st.scores[tostring(bossId)]) or 0
    local me = U18.buildSimpleUserFromAcc(acc)
    local users = {{user = me, status = 0}}
    local ranks = {{user_id = acc.uid, rank = 1, name = me.name, point = myScore, sid = acc.server_id, teamId = 0, official = me.officer_level}}
    local bots = U18.getBots(acc, 5)
    for i, b in ipairs(bots) do
        local su = U18.buildSimpleUserFromBot(b, acc.server_id)
        table.insert(users, {user = su, status = 0})
        table.insert(ranks, {user_id = su.user_id, rank = i + 1, name = su.name, point = math.max(myScore - i * 100, 0), sid = acc.server_id, teamId = 0, official = su.officer_level})
    end
    r:reply(id, {
        ret = RET().RET_OK,
        boss_id = bossId,
        self_score = myScore,
        team_point = myScore,
        challenge_boss_cnt = 0,
        challenge_boss_time = 0,
        challenge_user_cnt = 0,
        challenge_user_time = 0,
        be_challenge_cnt = 0,
        be_challenge_time = 0,
        self_rank = 1,
        users = users,
        ranks = ranks,
        status_info = {alive_time = t + 3600, beattack_time = 0, hp_add_start_time = 0},
        is_repeated = msg.is_repeated == true or st.repeated[tostring(bossId)] == true,
    })
end

function H.onAttackWizardTrialBoss(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local bossId = tonumber(msg.boss_id) or 101
    local st = U18.wizardTrialState(acc)
    local gain = 5000
    st.scores[tostring(bossId)] = (tonumber(st.scores[tostring(bossId)]) or 0) + gain
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 15000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, boss_id = bossId, point = gain, attack_time = serverNow(acc)})
end

function H.onLeaveWizardTrialBoss(r, id, msg)
    r:reply(id, {ret = RET().RET_OK, boss_id = tonumber(msg.boss_id) or 0})
end

function H.onWizardTrialBossUserRank(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local bossId = tonumber(msg.boss_id) or 101
    local st = U18.wizardTrialState(acc)
    local myScore = tonumber(st.scores[tostring(bossId)]) or 0
    local ranks = {{user_id = acc.uid, rank = 1, name = tostring(acc.name or "Player"), point = myScore, sid = acc.server_id, teamId = 0, official = tonumber(acc.role and acc.role.officer_level) or 0}}
    r:reply(id, {ret = RET().RET_OK, ranks = ranks, self_rank = 1, self_score = myScore})
end

function H.onWizardTrialBossReport(r, id, msg)
    r:reply(id, {ret = RET().RET_OK, reports = {}})
end

function H.onFollowWizardTrialBoss(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local bossId = tonumber(msg.boss_id) or 101
    local flw = msg.is_follow == true
    U18.wizardTrialState(acc).follows[tostring(bossId)] = flw
    save(acc)
    r:reply(id, {ret = RET().RET_OK, boss_id = bossId, is_follow = flw})
end

function H.onGetWizardTrialBossGrabList(r, id, msg)
    r:reply(id, {ret = RET().RET_OK, list = {}})
end

function H.onGrabWizardTrialBossPoint(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, point = 500, report = U18.nextReportId(acc)})
end

function H.onWizardTrialStopAttack(r, id, msg)
    r:reply(id, {ret = RET().RET_OK, boss_id = tonumber(msg.boss_id) or 0})
end

function H.onWizardTrialHosting(r, id, msg)
    r:reply(id, {ret = RET().RET_OK, boss_id = tonumber(msg.boss_id) or 0})
end

function H.onWizardTrialRepeated(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local bossId = tonumber(msg.boss_id) or 101
    local rep = msg.is_repeated == true
    U18.wizardTrialState(acc).repeated[tostring(bossId)] = rep
    save(acc)
    r:reply(id, {ret = RET().RET_OK, boss_id = bossId, is_repeated = rep})
end

-- -----------------------------------------------------------------------------
-- SUB-MODUL L : MENARA PAHLAWAN (EinherjarTower), TEATER (Theatre),
--               PERPUSTAKAAN (Library), & EKSPEDISI (Crusade)
-- -----------------------------------------------------------------------------
function U18.einherjarState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.einherjar_tower
    if type(st) ~= "table" then
        st = {cur_tower_type = 0, schedule = 0, bonus = {}, schedule_bonus = {}, towers = {}, monsters = {}}
        acc.modules.einherjar_tower = st
    end
    st.towers = type(st.towers) == "table" and st.towers or {}
    st.monsters = type(st.monsters) == "table" and st.monsters or {}
    st.bonus = type(st.bonus) == "table" and st.bonus or {}
    st.schedule_bonus = type(st.schedule_bonus) == "table" and st.schedule_bonus or {}
    local twCfg = cfgModule("einherjar_tower")
    local firstType = 0
    if twCfg and twCfg.length then
        for i = 1, twCfg.length() do
            local row = twCfg.indexOf(i)
            local tt = num(row, "tower_type", 0)
            if tt > 0 then
                if firstType == 0 then firstType = tt end
                if not st.towers[tostring(tt)] then
                    st.towers[tostring(tt)] = {tower_type = tt, cur_floor = 0, max_floor = 0}
                end
            end
        end
    end
    if (tonumber(st.cur_tower_type) or 0) <= 0 then
        st.cur_tower_type = firstType > 0 and firstType or 8101
    end
    if not st.towers[tostring(st.cur_tower_type)] then
        st.towers[tostring(st.cur_tower_type)] = {tower_type = st.cur_tower_type, cur_floor = 0, max_floor = 0}
    end
    if next(st.monsters) == nil then
        local siteCfg = cfgModule("einherjar_site")
        local monCfg = cfgModule("einherjar_monster")
        local mCount = (monCfg and monCfg.length and monCfg.length()) or 0
        if siteCfg and siteCfg.length then
            local limit = math.min(siteCfg.length(), 6)
            for i = 1, limit do
                local sr = siteCfg.indexOf(i)
                local pid = num(sr, "id", i)
                local midVal = (mCount > 0) and num(monCfg.indexOf(((i - 1) % mCount) + 1), "id", i) or i
                st.monsters[tostring(pid)] = {pos_id = pid, monster_id = midVal, is_kill = false}
            end
        end
    end
    return st
end

function H.onGetEinherjarTowerInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.einherjarState(acc)
    local tlist, mlist = {}, {}
    for _, t in pairs(st.towers) do table.insert(tlist, t) end
    table.sort(tlist, function(a, b) return a.tower_type < b.tower_type end)
    for _, m in pairs(st.monsters) do table.insert(mlist, m) end
    table.sort(mlist, function(a, b) return a.pos_id < b.pos_id end)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        cur_tower_type = st.cur_tower_type,
        schedule = tonumber(st.schedule) or 0,
        bonus = st.bonus,
        towers = tlist,
        monsters = mlist,
        next_change_time = serverNow(acc) + 86400 * 7,
        is_can_quick = true,
        schedule_bonus = st.schedule_bonus,
    })
end

function H.onEinherjarTowerAttackMonster(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.einherjarState(acc)
    local posId = tonumber(msg.pos_id) or 1
    if st.monsters[tostring(posId)] then
        st.monsters[tostring(posId)].is_kill = true
    end
    st.schedule = (tonumber(st.schedule) or 0) + 10
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 20000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        is_quick = msg.is_quick == true,
        pos_id = posId,
        is_win = true,
        report_id = U18.nextReportId(acc),
        awards = awards,
    })
end

function H.onEinherjarTowerChallengeTower(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.einherjarState(acc)
    local tid = tonumber(msg.id) or 10001
    local tw = st.towers[tostring(st.cur_tower_type)]
    local curFl = 1
    if tw then
        tw.cur_floor = (tonumber(tw.cur_floor) or 0) + 1
        tw.max_floor = math.max(tonumber(tw.max_floor) or 0, tw.cur_floor)
        curFl = tw.cur_floor
    end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 30000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        id = tid,
        is_win = true,
        report_id = U18.nextReportId(acc),
        awards = awards,
        cur_floor = curFl,
    })
end

function H.onEinherjarTowerGetBonus(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.einherjarState(acc)
    local bid = tonumber(msg.id) or 1
    table.insert(st.bonus, bid)
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 100}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = bid, awards = awards})
end

function H.onEinherjarGainScheduleBonus(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.einherjarState(acc)
    local bid = tonumber(msg.id) or 1
    table.insert(st.schedule_bonus, bid)
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 100}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = bid, awards = awards})
end

function H.onEinherjarTowerAttackMonsterOneKey(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.einherjarState(acc)
    for _, m in pairs(st.monsters) do m.is_kill = true end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 50000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        monsters = {awards = awards, reason = 0},
        towers = {awards = {}, reason = 0},
    })
end

-- Teater (Theatre 37140..37146)
function U18.theatreState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.theatre
    if type(st) ~= "table" then
        st = {chapters = {}, is_guide_over = true}
        acc.modules.theatre = st
    end
    st.chapters = type(st.chapters) == "table" and st.chapters or {}
    local tcCfg = cfgModule("theatre_chapter")
    if tcCfg and tcCfg.length then
        for i = 1, tcCfg.length() do
            local row = tcCfg.indexOf(i)
            local cid = num(row, "chapter_id", i)
            if cid > 0 and not st.chapters[tostring(cid)] then
                st.chapters[tostring(cid)] = {tower_type = cid, process = 0, is_open = true, next_open_time = 0}
            end
        end
    end
    return st
end

function H.onGetTheatreChapterInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.theatreState(acc)
    local chs = {}
    for _, ch in pairs(st.chapters) do table.insert(chs, ch) end
    table.sort(chs, function(a, b) return a.tower_type < b.tower_type end)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, chapters = chs, is_guide_over = st.is_guide_over ~= false})
end

function H.onTheatreChapterChallengeTower(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.theatreState(acc)
    local did = tonumber(msg.dungeon_id) or 10001
    local dRow = cfgGet(cfgModule("theatre_dungeon"), did)
    local cid = num(dRow, "chapter_id", 1)
    if st.chapters[tostring(cid)] then
        st.chapters[tostring(cid)].process = did
    end
    local awards = {}
    if dRow then
        for k = 1, 2 do
            local ty, val, sz = num(dRow, "award_type" .. k, 0), num(dRow, "award_value" .. k, 0), num(dRow, "award_size" .. k, 0)
            if ty > 0 and sz > 0 then table.insert(awards, {type = ty, value = val, size = sz}) end
        end
    end
    if #awards == 0 then table.insert(awards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 20000}) end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, dungeon_id = did, is_win = true, report_id = U18.nextReportId(acc), awards = awards})
end

function H.onTheatreChapterClearGuide(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    U18.theatreState(acc).is_guide_over = true
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

function H.onTheatreChapterOneKey(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, results = {}})
end

-- Perpustakaan (Library 41330..41454)
function U18.libraryState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.library
    if type(st) ~= "table" then
        st = {
            library_level = 1,
            cur_stage = 1,
            stage_event = {},
            stage_state = {},
            buff_list = {},
            score = 0,
            daily_award_get = 0,
            boss_info = {},
            package_level = 1,
        }
        acc.modules.library = st
    end
    if next(st.stage_event) == nil then
        local llCfg = cfgModule("library_level")
        local levelId = 101
        if llCfg and llCfg.length and llCfg.length() > 0 then
            local r1 = llCfg.indexOf(1)
            st.library_level = num(r1, "id", 1)
            levelId = num(r1, "level_id", 101)
        end
        local lsCfg = cfgModule("library_level_stage")
        if lsCfg and lsCfg.length then
            for i = 1, lsCfg.length() do
                local row = lsCfg.indexOf(i)
                if row and num(row, "id", 0) == levelId then
                    local ord = num(row, "ordinal", 0)
                    local evStr = tostring(field(row, "event_id", "101001"))
                    local firstEv = tonumber(string.match(evStr, "(%d+)")) or 101001
                    if ord > 0 then
                        st.stage_event[tostring(ord)] = firstEv
                        st.stage_state[tostring(ord)] = 0
                    end
                end
            end
        end
    end
    return st
end

function H.onLibraryMgrGetInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.libraryState(acc)
    local evList, stList = {}, {}
    for k, v in pairs(st.stage_event) do table.insert(evList, {Key = tonumber(k) or 1, Value = tonumber(v) or 101001}) end
    table.sort(evList, function(a, b) return a.Key < b.Key end)
    for k, v in pairs(st.stage_state) do table.insert(stList, {Key = tonumber(k) or 1, Value = tonumber(v) or 0}) end
    table.sort(stList, function(a, b) return a.Key < b.Key end)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        stage_info = {
            library_level = tonumber(st.library_level) or 1,
            cur_stage = tonumber(st.cur_stage) or 1,
            stage_event = evList,
            stage_state = stList,
            next_reset_time = serverNow(acc) + 86400 * 7,
            buff_list = st.buff_list or {},
            score = tonumber(st.score) or 0,
            daily_award_get = tonumber(st.daily_award_get) or 0,
            daily_award = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 100}},
            self_rank = 1,
            boss_info = st.boss_info or {},
            today_key = 5,
        },
        package_info = {
            package_equip = {},
            one_draw_use = 10,
            package_level = tonumber(st.package_level) or 1,
        },
    })
end

function H.onLibraryStageDailyAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.libraryState(acc)
    local awards = {}
    if (tonumber(st.daily_award_get) or 0) == 0 then
        st.daily_award_get = 1
        awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 100}}
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
        save(acc)
    end
    r:reply(id, {ret = RET().RET_OK, awards = awards})
end

function H.onLibraryStageGetRank(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.libraryState(acc)
    local sname = G_OfflineDB and G_OfflineDB.getServerName and G_OfflineDB.getServerName(acc.server_id) or "SEA-1"
    local ranks = {
        {
            user_id = acc.uid,
            rank = 1,
            name = tostring(acc.name or "Player"),
            office_level = tonumber(acc.role and acc.role.officer_level) or 0,
            head_frame_id = tonumber(acc.role and acc.role.head_frame_id) or 1,
            base_id = tonumber(acc.role and acc.role.base_id) or 7001,
            avater_base_id = tonumber(acc.role and acc.role.avatar_base_id) or 0,
            avatar_skin_id = 0,
            title = tonumber(acc.role and acc.role.title) or 0,
            level = tonumber(acc.role and acc.role.level) or 1,
            score = tonumber(st.score) or 0,
            s_name = sname,
            sid = acc.server_id,
            guild_id = 0,
            guild_name = "",
            power = tonumber(acc.role and acc.role.power) or 10000,
        }
    }
    r:reply(id, {ret = RET().RET_OK, ranks = ranks, self_rank = 1, self_score = tonumber(st.score) or 0})
end

function H.onLibraryStageChooseBuff(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.libraryState(acc)
    local bid = tonumber(msg.buff_id) or 0
    if bid > 0 then table.insert(st.buff_list, bid) end
    local sid = tonumber(msg.stage_id) or st.cur_stage
    st.stage_state[tostring(sid)] = 2
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

function H.onLibraryStageBattle(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.libraryState(acc)
    local sid = tonumber(msg.stage_id) or st.cur_stage
    st.stage_state[tostring(sid)] = 1
    st.cur_stage = math.max(tonumber(st.cur_stage) or 1, sid + 1)
    local before = tonumber(st.score) or 0
    st.score = before + 1000
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 15000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        report = U18.buildQuickReport(acc, true, "Library Guardian"),
        awards = awards,
        is_boss = 0,
        boss_damage = 100000,
        now_boss_score = st.score,
        before_boss_score = before,
    })
end

function H.onLibraryStageOpenBox(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards})
end

function H.onLibraryStageBossReward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 100}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards})
end

function H.onLibraryStageActivate(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.libraryState(acc)
    local sid = tonumber(msg.stage_id) or st.cur_stage
    if (tonumber(st.stage_state[tostring(sid)]) or 0) == 0 then
        st.stage_state[tostring(sid)] = 3
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

-- Ekspedisi (Crusade 33701..33714)
function U18.crusadeGroupFor(diff, layer)
    local ctCfg = cfgModule("crusade_stage_team")
    if ctCfg and ctCfg.length then
        for i = 1, ctCfg.length() do
            local row = ctCfg.indexOf(i)
            if row and num(row, "degree", 0) == diff and num(row, "layer_id", 0) == layer then
                return num(row, "group_id", 11)
            end
        end
    end
    return diff * 10 + layer
end

function U18.crusadeState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.crusade
    local t = serverNow(acc)
    if type(st) ~= "table" then
        st = {
            difficulty = 1,
            layer = 1,
            stageGroup = U18.crusadeGroupFor(1, 1),
            last_reset_time = t,
            reset_time = t + 86400 * 2,
            stages = {},
            buffs = {},
        }
        acc.modules.crusade = st
    end
    st.stages = type(st.stages) == "table" and st.stages or {}
    st.buffs = type(st.buffs) == "table" and st.buffs or {}
    if (tonumber(st.reset_time) or 0) <= t then
        st.reset_time = t + 86400 * 2
    end
    return st
end

function H.onCrusadeGetData(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.crusadeState(acc)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        layer = {
            difficulty = tonumber(st.difficulty) or 1,
            layer = tonumber(st.layer) or 1,
            stageGroup = tonumber(st.stageGroup) or 11,
            last_reset_time = tonumber(st.last_reset_time) or serverNow(acc),
            stages = st.stages,
            buffs = st.buffs,
            reset_time = tonumber(st.reset_time) or (serverNow(acc) + 86400 * 2),
        },
    })
end

function H.onCrusadeAttackStage(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.crusadeState(acc)
    local sid = tonumber(msg.stageId) or 1
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 15000}}
    local buffIds = {1, 2, 3}
    local found = false
    for _, s in ipairs(st.stages) do
        if tonumber(s.stageId) == sid then found = true break end
    end
    if not found then
        table.insert(st.stages, {stageId = sid, rewardTag = 0, buffIds = buffIds, chooseBuffId = 0, awards = awards})
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        stageId = sid,
        battleReportId = U18.nextReportId(acc),
        isWin = true,
        awards = awards,
        buffIds = buffIds,
    })
end

function H.onCrusadeGetReward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.crusadeState(acc)
    local sids = msg.stageIds or {}
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000 * math.max(#sids, 1)}}
    for _, sid in ipairs(sids) do
        for _, s in ipairs(st.stages) do
            if tonumber(s.stageId) == tonumber(sid) then s.rewardTag = 1 end
        end
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, stageIds = sids, awards = awards})
end

function H.onCrusadeChooseBuff(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.crusadeState(acc)
    local sid = tonumber(msg.stageId) or 1
    local bid = tonumber(msg.buffId) or 1
    for _, s in ipairs(st.stages) do
        if tonumber(s.stageId) == sid then s.chooseBuffId = bid end
    end
    table.insert(st.buffs, {buffId = bid, buffParam = 1})
    save(acc)
    r:reply(id, {ret = RET().RET_OK, stageId = sid, buffId = bid})
end

function H.onCrusadeOpenNextLayer(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.crusadeState(acc)
    local nextLayer = math.min((tonumber(st.layer) or 1) + 1, 3)
    local groupId = U18.crusadeGroupFor(st.difficulty or 1, nextLayer)
    st.layer = nextLayer
    st.stageGroup = groupId
    st.stages = {}
    save(acc)
    r:reply(id, {ret = RET().RET_OK, layerId = nextLayer, groupId = groupId})
end

function H.onCrusadeResetDifficulty(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.crusadeState(acc)
    st.layer = 1
    st.stageGroup = U18.crusadeGroupFor(st.difficulty or 1, 1)
    st.stages = {}
    st.buffs = {}
    save(acc)
    r:reply(id, {ret = RET().RET_OK})
end

function H.onCrusadeOneKey(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, actions = {}})
end

-- -----------------------------------------------------------------------------
-- SUB-MODUL M : PVP ENDGAME (FairBattle 32130..32209 & PeakPvp 41248..41297)
-- -----------------------------------------------------------------------------
function U18.fairBattleState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.fair_battle
    if type(st) ~= "table" then
        st = {
            now_star = 3,
            max_star = 3,
            history_star = 0,
            group = 1,
            season = 1,
            daily_fight_reward = 0,
            daily_win_reward = 0,
            fight_num = 0,
            win_num = 0,
            season_fight_num = 0,
            season_win_num = 0,
            star_award_ids = {},
            camp = 1,
        }
        acc.modules.fair_battle = st
    end
    st.star_award_ids = type(st.star_award_ids) == "table" and st.star_award_ids or {}
    return st
end

function H.onFightsEntrance(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.fairBattleState(acc)
    local t = serverNow(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        is_inherit = false,
        now_star = tonumber(st.now_star) or 3,
        silkbag_config = {},
        no_entry_end_time = 0,
        is_history_bonus_recved = 1,
        history_star = tonumber(st.history_star) or 0,
        group = tonumber(st.group) or 1,
        season_end_time = t + 86400 * 30,
        season = tonumber(st.season) or 1,
        sid = acc.server_id,
        daily_fight_reward = tonumber(st.daily_fight_reward) or 0,
        daily_win_reward = tonumber(st.daily_win_reward) or 0,
        fight_num = tonumber(st.fight_num) or 0,
        win_num = tonumber(st.win_num) or 0,
        pets = {},
        reduce_star = false,
        be_ongoing = false,
        season_fight_num = tonumber(st.season_fight_num) or 0,
        season_win_num = tonumber(st.season_win_num) or 0,
        hero_sets = {},
        hero_set_bind = {},
        ban_hero_ids = {},
        vote_hero_ids = {},
        vote_time = 0,
        max_star = tonumber(st.max_star) or 3,
        star_award_ids = st.star_award_ids,
        last_win_times = 0,
        battle_soul = 0,
    })
end

function H.onFightsLadder(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.fairBattleState(acc)
    local sname = G_OfflineDB and G_OfflineDB.getServerName and G_OfflineDB.getServerName(acc.server_id) or "SEA-1"
    local ladder = {}
    local bots = U18.getBots(acc, 15)
    for i, b in ipairs(bots) do
        table.insert(ladder, {
            uid = tonumber(b.uid) or (90000000 + i),
            sid = acc.server_id,
            name = tostring(b.name or ("Bot" .. i)),
            star = math.max(30 - i, 1),
            units = {7001, 1501, 2501, 3501, 4501, 1502},
            time = serverNow(acc) - i * 120,
            base_id = tonumber(b.base_id or b.leader) or 7001,
            avatar_base_id = tonumber(b.avatar_base_id) or 0,
            title = tonumber(b.title) or 0,
            fight_count = 20 + i,
            win_count = 15,
            sname = sname,
            avatar_id = 0,
            game_title = 0,
            official_lv = tonumber(b.officer_level) or 5,
            head_frame = tonumber(b.head_frame_id) or 1,
            avatar_skin_id = 0,
        })
    end
    r:reply(id, {
        ret = RET().RET_OK,
        ladder = ladder,
        rank = 1,
        star = tonumber(st.now_star) or 3,
        fight_count = tonumber(st.season_fight_num) or 0,
        win_count = tonumber(st.season_win_num) or 0,
    })
end

function H.onFightsGetRecords(r, id, msg)
    r:reply(id, {ret = RET().RET_OK, fights_reports = {}})
end

function H.onFightsBonus(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local bType = tonumber(msg.bonus_type) or 1
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 100}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards, bonus_type = bType, reward_state = 1})
end

function H.onFightsHeroVoteInfo(r, id, msg)
    r:reply(id, {ret = RET().RET_OK, hero_ids = {}, hero_votes = {}, vote_count = 0})
end

function H.onFightsCancel(r, id, msg)
    r:reply(id, {ret = RET().RET_OK})
end

function H.onGetFightsStarAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.fairBattleState(acc)
    local aid = tonumber(msg.id) or 1
    table.insert(st.star_award_ids, aid)
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 100}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = aid, awards = awards})
end

function H.onFightsSetCamp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local camp = tonumber(msg.camp) or 1
    U18.fairBattleState(acc).camp = camp
    save(acc)
    r:reply(id, {ret = RET().RET_OK, camp = camp})
end

-- PeakPvp (PvP Puncak 41248..41297)
function U18.peakPvpState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.peak_pvp
    if type(st) ~= "table" then
        st = {
            rank_id = 1,
            rank_pos = 1,
            score = 1000,
            sign_state = 1,
            curr_round = 1,
            daily_buy_times = 0,
            highest_rank = 1,
            give_like_cnt = 0,
            reward_ids = {},
            formations = {
                {battle_type = 1, heroes = {{pos = 1, formation_idx = 1}}},
                {battle_type = 2, heroes = {{pos = 1, formation_idx = 2}, {pos = 2, formation_idx = 3}}},
                {battle_type = 3, heroes = {{pos = 1, formation_idx = 4}, {pos = 2, formation_idx = 5}, {pos = 3, formation_idx = 6}}},
                {battle_type = 4, heroes = {{pos = 1, formation_idx = 1}, {pos = 2, formation_idx = 2}, {pos = 3, formation_idx = 3}, {pos = 4, formation_idx = 4}, {pos = 5, formation_idx = 5}, {pos = 6, formation_idx = 6}}},
            },
        }
        acc.modules.peak_pvp = st
    end
    st.reward_ids = type(st.reward_ids) == "table" and st.reward_ids or {}
    return st
end

function U18.buildPeakBase(acc, st)
    return {
        uid = acc.uid,
        rank_id = tonumber(st.rank_id) or 1,
        rank_pos = tonumber(st.rank_pos) or 1,
        fight_value = tonumber(acc.role and acc.role.power) or 100000,
        sign_state = tonumber(st.sign_state) or 1,
        curr_round = tonumber(st.curr_round) or 1,
        daily_buy_times = tonumber(st.daily_buy_times) or 0,
        highest_rank = tonumber(st.highest_rank) or 1,
        give_like_cnt = tonumber(st.give_like_cnt) or 0,
    }
end

function U18.buildPeakTargets(acc, st)
    local targets = {}
    local bots = U18.getBots(acc, 8)
    for i, b in ipairs(bots) do
        local su = U18.buildSimpleUserFromBot(b, acc.server_id)
        table.insert(targets, {
            uid = su.user_id,
            user = su,
            rank_id = tonumber(st.rank_id) or 1,
            score = math.max(1200 - i * 40, 500),
            add_score = 30,
            fight_value = su.power,
            is_robot = 1,
            area_type = 1,
            can_challenge = 1,
        })
    end
    return targets
end

function H.onPeakPvpInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        base = U18.buildPeakBase(acc, st),
        reward_ids = st.reward_ids,
        peak_rank_unlock = true,
        rank_list = {{Key = 1, Value = 20}, {Key = 2, Value = 15}, {Key = 3, Value = 10}},
        rank_show = true,
        settle_before_rank = 0,
        settle_after_rank = 0,
    })
end

function H.onPeakPvpSign(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    st.sign_state = 1
    save(acc)
    r:reply(id, {ret = RET().RET_OK, sign_state = 1})
end

function H.onPeakPvpEnterGroup(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    local pow = tonumber(acc.role and acc.role.power) or 100000
    r:reply(id, {
        ret = RET().RET_OK,
        info = {
            group_id = 1,
            rank_id = tonumber(st.rank_id) or 1,
            rank_pos = tonumber(st.rank_pos) or 1,
            arena_type = 1,
            rank_list = {{Key = 1, Value = 20}},
            group = 20,
            highest_rank = tonumber(st.highest_rank) or 1,
            exit_pos = tonumber(st.rank_pos) or 1,
            exit_arena = 1,
        },
        fight_power = pow,
    })
end

function H.onPeakPvpExitGroup(r, id, msg)
    r:reply(id, {ret = RET().RET_OK})
end

function H.onPeakPvpGetTargets(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    r:reply(id, {ret = RET().RET_OK, targets = U18.buildPeakTargets(acc, st)})
end

function H.onPeakPvpGetRank(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    local items = {
        {user = U18.buildSimpleUserFromAcc(acc), rank_id = st.rank_id or 1, group_id = 1, score = st.score or 1000, rank_pos = 1, sub_rank = 0}
    }
    local bots = U18.getBots(acc, 15)
    for i, b in ipairs(bots) do
        table.insert(items, {
            user = U18.buildSimpleUserFromBot(b, acc.server_id),
            rank_id = st.rank_id or 1,
            group_id = 1,
            score = math.max((st.score or 1000) - i * 25, 100),
            rank_pos = i + 1,
            sub_rank = 0,
        })
    end
    r:reply(id, {ret = RET().RET_OK, items = items, self_rank = 1, self_score = st.score or 1000})
end

function H.onPeakPvpGetChampion(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    local champs = {{user = U18.buildSimpleUserFromAcc(acc), num = 1}}
    local bots = U18.getBots(acc, 2)
    for _, b in ipairs(bots) do
        table.insert(champs, {user = U18.buildSimpleUserFromBot(b, acc.server_id), num = 1})
    end
    r:reply(id, {
        ret = RET().RET_OK,
        users = champs,
        rank_list = {{Key = 1, Value = 20}},
        base = U18.buildPeakBase(acc, st),
        peak_rank_unlock = true,
    })
end

function H.onPeakPvpGetFormation(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    local pow = tonumber(acc.role and acc.role.power) or 100000
    r:reply(id, {
        ret = RET().RET_OK,
        formations = st.formations or {},
        fight_powers = {math.floor(pow * 0.2), math.floor(pow * 0.35), math.floor(pow * 0.5), pow},
    })
end

function H.onPeakPvpSetFormation(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    st.formations = type(msg.formations) == "table" and msg.formations or st.formations
    local pow = tonumber(acc.role and acc.role.power) or 100000
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        formations = st.formations,
        fight_powers = {math.floor(pow * 0.2), math.floor(pow * 0.35), math.floor(pow * 0.5), pow},
        fight_value = pow,
    })
end

function H.onPeakPvpTrySetFormation(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    local pow = tonumber(acc.role and acc.role.power) or 100000
    r:reply(id, {
        ret = RET().RET_OK,
        formations = msg.formations or st.formations or {},
        fight_powers = {math.floor(pow * 0.2), math.floor(pow * 0.35), math.floor(pow * 0.5), pow},
        fight_value = pow,
    })
end

function H.onPeakPvpChallenge(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    local targetUid = tonumber(msg.target_uid) or 90000001
    st.score = (tonumber(st.score) or 1000) + 30
    local myPow = tonumber(acc.role and acc.role.power) or 100000
    local heroBase = tonumber(acc.role and acc.role.base_id) or 7001
    local repIds, details = {}, {}
    for bt = 1, 4 do
        local rid = U18.nextReportId(acc)
        table.insert(repIds, rid)
        table.insert(details, {
            battle_type = bt,
            hero_avatar = {{avatar = heroBase, pos = 1, avatar_skin_id = 0, hero_up_gold = 0, substitute_id = 0}},
            monster_avatar = {{avatar = 7002, pos = 1, avatar_skin_id = 0, hero_up_gold = 0, substitute_id = 0}},
            power = myPow,
            target_power = math.floor(myPow * 0.8),
            win = 1,
            report_id = rid,
        })
    end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 25000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        target_uid = targetUid,
        report_ids = repIds,
        info = {group_id = 1, rank_id = st.rank_id or 1, rank_pos = st.rank_pos or 1},
        details = details,
        targets = U18.buildPeakTargets(acc, st),
        battle_users = {},
        final_win = true,
        awards = awards,
    })
end

function H.onPeakPvpGetReportsSummary(r, id, msg)
    r:reply(id, {ret = RET().RET_OK, report_type = tonumber(msg.report_type) or 1, reports = {}})
end

function H.onPeakPvpRankReward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    local rid = tonumber(msg.reward_id) or 1
    table.insert(st.reward_ids, rid)
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = 100}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, reward_id = rid, awards = awards})
end

function H.onPeakPvpBuyToken(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    st.daily_buy_times = (tonumber(st.daily_buy_times) or 0) + 1
    save(acc)
    r:reply(id, {ret = RET().RET_OK, cnt = st.daily_buy_times, awards = {}})
end

function H.onPeakPvpGiveLike(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = U18.peakPvpState(acc)
    st.give_like_cnt = (tonumber(st.give_like_cnt) or 0) + 1
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, target_uid = tonumber(msg.target_uid) or 0, give_like_cnt = st.give_like_cnt, awards = awards})
end

function H.onPeakPvpSyncPower(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, power = tonumber(acc.role and acc.role.power) or 0})
end

function H.onPeakPvpRedPoint(r, id, msg)
    r:reply(id, {ret = RET().RET_OK, mask = 0})
end

-- =============================================================================
-- PUSH DATA AWAL SAAT C2S_Flush (LoginHandler.EXTRA_INIT_MODULES)
-- =============================================================================
function M.pushInitialData(r, acc)
    if not r or not acc then return end
    -- Sub-Modul A: Spirit / Mount / MountDraw / MountEquip / Alchemy / MountGame
    if mid("ID_S2C_GetMountInfo") then
        r:push(mid("ID_S2C_GetMountInfo"), {ret = RET().RET_OK, mount_mgr = M.buildMountMgr(acc)})
    end
    if mid("ID_S2C_GetMountDrawInfo") then
        r:push(mid("ID_S2C_GetMountDrawInfo"), {ret = RET().RET_OK, mount_draw_mgr = M.buildMountDrawMgr(acc)})
    end
    if mid("ID_S2C_GetMountEquipmentInfo") then
        r:push(mid("ID_S2C_GetMountEquipmentInfo"), {ret = RET().RET_OK, mount_eq_mgr = M.buildMountEquipmentMgr(acc)})
    end
    if mid("ID_S2C_AlchemyAll") then
        r:push(mid("ID_S2C_AlchemyAll"), M.buildAlchemyAll(acc))
    end
    if mid("ID_S2C_MountGameInfo") then
        r:push(mid("ID_S2C_MountGameInfo"), M.buildMountGameInfo(acc))
    end
    -- Sub-Modul B: Holy Pet & Titah Langit (ImmortalArtifact)
    if mid("ID_S2C_GetPet") then
        r:push(mid("ID_S2C_GetPet"), M.buildGetPet(acc))
    end
    if mid("ID_S2C_GetPetFormation") then
        r:push(mid("ID_S2C_GetPetFormation"), M.buildPetFormation(acc))
    end
    if mid("ID_S2C_GetActivePetPhoto") then
        r:push(mid("ID_S2C_GetActivePetPhoto"), M.buildActivePetPhoto(acc))
    end
    if mid("ID_S2C_GetPetEquipmentInfo") then
        r:push(mid("ID_S2C_GetPetEquipmentInfo"), M.buildPetEquipmentInfo(acc))
    end
    if mid("ID_S2C_GetImmortalArtifactInfo") then
        r:push(mid("ID_S2C_GetImmortalArtifactInfo"), M.buildImmortalArtifactInfo(acc))
    end
    -- Sub-Modul C: Sihir (Spells / Magic)
    if mid("ID_S2C_GetMagicInfo") then
        r:push(mid("ID_S2C_GetMagicInfo"), M.buildMagicInfo(acc))
    end
    -- Sub-Modul D: Kartu Godlike (Avatar / Henshin)
    if mid("ID_S2C_GetAvatar") then
        r:push(mid("ID_S2C_GetAvatar"), M.buildGetAvatar(acc))
    end
    if mid("ID_S2C_GetActiveAvatarPhoto") then
        r:push(mid("ID_S2C_GetActiveAvatarPhoto"), M.buildActiveAvatarPhoto(acc))
    end
    -- Sub-Modul E: Sukma (GodSoul / HeroSoul)
    if mid("ID_S2C_GetGodSoulInfo") then
        r:push(mid("ID_S2C_GetGodSoulInfo"), M.buildGodSoulInfo(acc))
    end
    -- Sub-Modul F: Artefak Purba (Wizard)
    if mid("ID_S2C_WizardGetInfo") then
        r:push(mid("ID_S2C_WizardGetInfo"), {ret = RET().RET_OK, wizard_mgr = M.buildWizardMgr(acc)})
    end
end

-- =============================================================================
-- QA-B09 (PLAN FIX 19) — Sub-Modul N: Peta Sungai dan Kitab Luo (SoulCardVoyage: 40680..40706)
-- =============================================================================
function H.voyageState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.soulcard_voyage
    if type(st) ~= "table" then
        st = {level = 1, complete_event_num = 0, events = {}, ships = {}, reports = {}, daily_help_num = 0, next_id = 1}
        acc.modules.soulcard_voyage = st
    end
    st.events = type(st.events) == "table" and st.events or {}
    st.ships = type(st.ships) == "table" and st.ships or {}
    st.reports = type(st.reports) == "table" and st.reports or {}
    st.next_id = tonumber(st.next_id) or 1
    if #st.events == 0 then
        local evMod = cfgModule("soulcard_voyage_event")
        local nowT = serverNow(acc)
        if evMod and evMod.length then
            local count = math.min(evMod.length(), 3)
            for i = 1, count do
                local row = evMod.indexOf(i)
                local bid = row and tonumber(row.id) or 0
                if bid > 0 then
                    local eid = st.next_id
                    st.next_id = eid + 1
                    table.insert(st.events, {
                        id = eid,
                        base_id = bid,
                        state = 0,
                        end_time = nowT + 86400,
                        dispatch_unit = {},
                        return_time = 0,
                        get_award = 0,
                    })
                end
            end
        end
    end
    return st
end

function H.buildVoyagePlayer(acc)
    local st = H.voyageState(acc)
    local events = {}
    for _, e in ipairs(st.events) do
        table.insert(events, {
            id = tonumber(e.id) or 0,
            base_id = tonumber(e.base_id) or 0,
            state = tonumber(e.state) or 0,
            end_time = tonumber(e.end_time) or 0,
            dispatch_unit = type(e.dispatch_unit) == "table" and e.dispatch_unit or {},
            return_time = tonumber(e.return_time) or 0,
            get_award = tonumber(e.get_award) or 0,
        })
    end
    return {
        uid = tonumber(acc.uid) or 0,
        user_name = tostring(acc.name or ""),
        level = math.max(tonumber(st.level) or 1, 1),
        complete_event_num = tonumber(st.complete_event_num) or 0,
        events = events,
        event_boat = 0,
        dispatch_soul = {},
        dispatch_pet = {},
        dispatch_battle_soul = {},
        ships = st.ships or {},
        reports = st.reports or {},
        daily_help_num = tonumber(st.daily_help_num) or 0,
        dispatch_mount = {},
    }
end

function H.onSoulCardVoyageInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local nowT = serverNow(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        player = H.buildVoyagePlayer(acc),
        next_refresh_time = nowT + 3600,
    })
    save(acc)
end

function H.onSoulCardVoyageEvent(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = H.voyageState(acc)
    local eid = tonumber(msg.event_id) or 0
    local nowT = serverNow(acc)
    for _, e in ipairs(st.events) do
        if tonumber(e.id) == eid then
            e.state = 2
            e.dispatch_unit = type(msg.dispatch_unit) == "table" and msg.dispatch_unit or {}
            e.return_time = nowT
            break
        end
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, event_id = eid})
end

function H.onSoulCardVoyageEventAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = H.voyageState(acc)
    local eid = tonumber(msg.eventId) or 0
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000}}
    for idx, e in ipairs(st.events) do
        if tonumber(e.id) == eid then
            e.get_award = 1
            st.complete_event_num = (tonumber(st.complete_event_num) or 0) + 1
            table.remove(st.events, idx)
            break
        end
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, eventId = eid, awards = awards})
end

function H.onSoulCardVoyageSendShip(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = H.voyageState(acc)
    local bid = math.max(tonumber(msg.base_id) or 1, 1)
    local slot = math.max(tonumber(msg.slot) or 1, 1)
    local sid = st.next_id
    st.next_id = sid + 1
    local ship = {
        ship_id = sid,
        base_id = bid,
        uid = tonumber(acc.uid) or 0,
        user_name = tostring(acc.name or ""),
        sid = tonumber(acc.server_id) or 1,
        s_name = "S" .. tostring(acc.server_id or 1),
        guild_id = tonumber(acc.guild_id) or 0,
        guild_name = "",
        rob_id = 0,
        rob_user_name = "",
        rob_sid = 0,
        rob_s_name = "",
        revenge = false,
        quality = 1,
        is_protect = (tonumber(msg.is_protect) or 0) == 1,
        end_time = serverNow(acc) + 3600,
        basic_awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 20000}},
        rob_awards = {},
        slot = slot,
        call_help = 0,
    }
    table.insert(st.ships, ship)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, base_id = bid, ship = ship})
end

function H.onSoulCardVoyageGetShips(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, ships = {}})
end

function H.onSoulCardVoyageShipReport(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = H.voyageState(acc)
    r:reply(id, {ret = RET().RET_OK, reports = st.reports or {}})
end

function H.onSoulCardVoyageProtectShip(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local sid = tonumber(msg.ship_id) or 0
    for _, sh in ipairs(H.voyageState(acc).ships) do
        if tonumber(sh.ship_id) == sid then sh.is_protect = true end
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, ship_id = sid})
end

function H.onSoulCardVoyageShipAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = H.voyageState(acc)
    local sid = tonumber(msg.ship_id) or 0
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 20000}}
    for idx, sh in ipairs(st.ships) do
        if tonumber(sh.ship_id) == sid then
            table.remove(st.ships, idx)
            break
        end
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, ship_id = sid, awards = awards})
end

function H.onSoulCardVoyageCallHelp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK})
end

function H.onSoulCardVoyageGetHelpList(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, help_ships = {}})
end

function H.onSoulCardVoyageShipExist(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local sid = tonumber(msg.ship_id) or 0
    local found = nil
    for _, sh in ipairs(H.voyageState(acc).ships) do
        if tonumber(sh.ship_id) == sid then found = sh; break end
    end
    r:reply(id, {ret = RET().RET_OK, ship_id = sid, ship = found})
end

-- =============================================================================
-- REGISTRASI ROUTER
-- =============================================================================
function M.register(router)
    local function reg(name, fn)
        local c2s = mid(name)
        if c2s then
            router:register(c2s, fn)
        end
    end

    -- Sub-Modul A: Spirit / Mount / MountDraw / MountGame / MountBox / Alchemy
    reg("ID_C2S_GetMountInfo", H.onGetMountInfo)
    reg("ID_C2S_GetMountDrawInfo", H.onGetMountDrawInfo)
    reg("ID_C2S_GetMountEquipmentInfo", H.onGetMountEquipmentInfo)
    reg("ID_C2S_GetUserMount", H.onGetUserMount)
    reg("ID_C2S_SetWishMount", H.onSetWishMount)
    reg("ID_C2S_MountDraw", H.onMountDraw)
    reg("ID_C2S_MountGameInfo", H.onMountGameInfo)
    reg("ID_C2S_MountGameAfksTime", H.onMountGameAfksTime)
    reg("ID_C2S_MountGameAfkAward", H.onMountGameAfkAward)
    reg("ID_C2S_MountGamePK", H.onMountGamePK)
    reg("ID_C2S_MountGamePKElite", H.onMountGamePKElite)
    reg("ID_C2S_MountGamePKBoss", H.onMountGamePKBoss)
    reg("ID_C2S_MountGamePKFinish", H.onMountGamePKFinish)
    reg("ID_C2S_MountGameQuickPk", H.onMountGameQuickPk)
    reg("ID_C2S_MountGameStageBox", H.onMountGameStageBox)
    reg("ID_C2S_GetMountBoxData", H.onGetMountBoxData)
    reg("ID_C2S_ClickCellByMountBox", H.onClickCellByMountBox)
    reg("ID_C2S_AutoClickByMountBox", H.onAutoClickByMountBox)
    reg("ID_C2S_DailyAwardByMountBox", H.onDailyAwardByMountBox)
    reg("ID_C2S_PassAwardByMountBox", H.onPassAwardByMountBox)
    reg("ID_C2S_MountUpgradeLevel", H.onMountUpgradeLevel)
    reg("ID_C2S_MountEvolutionUpgrade", H.onMountEvolutionUpgrade)
    reg("ID_C2S_MountSynthesis", H.onMountSynthesis)
    reg("ID_C2S_MountAssistOn", H.onMountAssistOn)
    reg("ID_C2S_MountAssistOff", H.onMountAssistOff)
    reg("ID_C2S_MountSetUnion", H.onMountSetUnion)
    reg("ID_C2S_MountOffUnion", H.onMountOffUnion)
    reg("ID_C2S_MountEquipmentOn", H.onMountEquipmentOn)
    reg("ID_C2S_MountEquipmentOff", H.onMountEquipmentOff)
    reg("ID_C2S_MountEquipmentUpgrade", H.onMountEquipmentUpgrade)
    reg("ID_C2S_MountEquipmentRandSkill", H.onMountEquipmentRandSkill)
    reg("ID_C2S_MountEquipmentSaveSkill", H.onMountEquipmentSaveSkill)
    reg("ID_C2S_MountEquipmentRecycle", H.onMountEquipmentRecycle)
    reg("ID_C2S_MountStudySkill", H.onMountStudySkill)
    reg("ID_C2S_MountSureSkill", H.onMountSureSkill)
    reg("ID_C2S_MountEnchant", H.onMountEnchant)
    reg("ID_C2S_MountSureEnchant", H.onMountSureEnchant)
    reg("ID_C2S_MountRecycle", H.onMountRecycle)
    reg("ID_C2S_MountReborn", H.onMountReborn)
    reg("ID_C2S_MountInherit", H.onMountInherit)
    reg("ID_C2S_MountBookCompose", H.onMountBookCompose)
    reg("ID_C2S_AlchemySurprise", H.onAlchemySurprise)
    reg("ID_C2S_AlchemyUpgradeStar", H.onAlchemyUpgradeStar)
    reg("ID_C2S_AlchemyUnion", H.onAlchemyUnion)
    reg("ID_C2S_AlchemyUnUnion", H.onAlchemyUnUnion)
    reg("ID_C2S_AlchemyReset", H.onAlchemyReset)

    -- Sub-Modul B: Holy Pet (ekstra) & ImmortalArtifact (Titah Langit)
    reg("ID_C2S_PetAwakeUp", H.onPetAwakeUp)
    reg("ID_C2S_PetFragCompose", H.onPetFragCompose)
    reg("ID_C2S_PetGlyphLvUp", H.onPetGlyphLvUp)
    reg("ID_C2S_PetDomainLvUp", H.onPetDomainLvUp)
    reg("ID_C2S_PetDomainReset", H.onPetDomainReset)
    reg("ID_C2S_GetPetEquipmentInfo", H.onGetPetEquipmentInfo)
    reg("ID_C2S_EquipPetEquipment", H.onEquipPetEquipment)
    reg("ID_C2S_ClearPetEquipment", H.onClearPetEquipment)
    reg("ID_C2S_RefinePetEquipment", H.onRefinePetEquipment)
    reg("ID_C2S_UpStarPetEquipment", H.onUpStarPetEquipment)
    reg("ID_C2S_RebornPetEquipment", H.onRebornPetEquipment)
    reg("ID_C2S_RecyclePetEquipment", H.onRecyclePetEquipment)
    reg("ID_C2S_DrawPetEquipment", H.onDrawPetEquipment)
    reg("ID_C2S_SetPetEquipmentWish", H.onSetPetEquipmentWish)
    reg("ID_C2S_ImmortalArtifactUnlock", H.onImmortalArtifactUnlock)
    reg("ID_C2S_ImmortalArtifactUpgrade", H.onImmortalArtifactUpgrade)
    reg("ID_C2S_ImmortalArtifactUpStar", H.onImmortalArtifactUpStar)
    reg("ID_C2S_ImmortalArtifactEquip", H.onImmortalArtifactEquip)
    reg("ID_C2S_ImmortalArtifactConnect", H.onImmortalArtifactConnect)
    reg("ID_C2S_ImmortalArtifactAwaken", H.onImmortalArtifactAwaken)
    reg("ID_C2S_ImmortalArtifactGuide", H.onImmortalArtifactGuide)

    -- Sub-Modul C: Sihir / Spells / Magic (ID_C2S_GetActHero sudah terdaftar di ActivityAndMiniGameHandler)
    reg("ID_C2S_GetMagicInfo", H.onGetMagicInfo)
    reg("ID_C2S_MagicStudy", H.onMagicStudy)
    reg("ID_C2S_MagicUpgrade", H.onMagicUpgrade)
    reg("ID_C2S_MagicEquip", H.onMagicEquip)
    reg("ID_C2S_MagicClear", H.onMagicClear)
    reg("ID_C2S_MagicReborn", H.onMagicReborn)
    reg("ID_C2S_ExchangeMagic", H.onExchangeMagic)
    reg("ID_C2S_CorrelativeMagicStudy", H.onMagicStudy)
    reg("ID_C2S_CorrelativeMagicUpgrade", H.onMagicUpgrade)
    reg("ID_C2S_CorrelativeMagicEquip", H.onMagicEquip)
    reg("ID_C2S_CorrelativeMagicReborn", H.onMagicReborn)

    -- Sub-Modul D: Kartu Godlike / Avatar / Henshin
    reg("ID_C2S_EquipAvatar", H.onEquipAvatar)
    reg("ID_C2S_EnhanceAvatar", H.onEnhanceAvatar)
    reg("ID_C2S_AvatarLifeRankUp", H.onAvatarLifeRankUp)
    reg("ID_C2S_AvatarLifeRankReset", H.onAvatarLifeRankReset)
    reg("ID_C2S_AvatarRecyclingUp", H.onAvatarRecyclingUp)
    reg("ID_C2S_AvatarRecyclingReset", H.onAvatarRecyclingReset)
    reg("ID_C2S_AvatarEquipSkin", H.onAvatarEquipSkin)
    reg("ID_C2S_RebornAvatar", H.onRebornAvatar)
    reg("ID_C2S_ActiveAvatarPhoto", H.onActiveAvatarPhoto)
    reg("ID_C2S_AwakenLimitedRedAvatarPhoto", H.onAwakenLimitedRedAvatarPhoto)
    reg("ID_C2S_GoldAvatarSetCamp", H.onGoldAvatarSetCamp)

    -- Sub-Modul E: Sukma / GodSoul / HeroSoul
    reg("ID_C2S_GetGodSoulInfo", H.onGetGodSoulInfo)
    reg("ID_C2S_GodSoulEquip", H.onGodSoulEquip)
    reg("ID_C2S_GodSoulClear", H.onGodSoulClear)
    reg("ID_C2S_GodSoulLock", H.onGodSoulLock)
    reg("ID_C2S_GodSoulUpgrade", H.onGodSoulUpgrade)
    reg("ID_C2S_GodSoulUpgradeOneKey", H.onGodSoulUpgradeOneKey)
    reg("ID_C2S_GodSoulStarUp", H.onGodSoulStarUp)
    reg("ID_C2S_GodSoulCompose", H.onGodSoulCompose)
    reg("ID_C2S_GodSoulMerge", H.onGodSoulMerge)
    reg("ID_C2S_GodSoulBlessEquip", H.onGodSoulBlessEquip)
    reg("ID_C2S_GodSoulBlessClear", H.onGodSoulBlessClear)
    reg("ID_C2S_GodSoulAwakening", H.onGodSoulAwakening)
    reg("ID_C2S_GodSoulReborn", H.onGodSoulReborn)
    reg("ID_C2S_GodSoulRecycle", H.onGodSoulRecycle)

    -- Sub-Modul F: Artefak Purba / Wizard
    reg("ID_C2S_WizardGetInfo", H.onWizardGetInfo)
    reg("ID_C2S_WizardActive", H.onWizardActive)
    reg("ID_C2S_WizardTakeOnEquipment", H.onWizardTakeOnEquipment)
    reg("ID_C2S_WizardTakeOffEquipment", H.onWizardTakeOffEquipment)
    reg("ID_C2S_WizardEquipmentLevelUp", H.onWizardEquipmentLevelUp)
    reg("ID_C2S_WizardEquipmentReborn", H.onWizardEquipmentReborn)
    reg("ID_C2S_WizardEquipmentAwaken", H.onWizardEquipmentAwaken)

    -- PLAN FIX 18 — Sub-Modul G: Formasi Peri (FairyArray)
    reg("ID_C2S_GetFairyArray", H.onGetFairyArray)
    reg("ID_C2S_FairyArrayUpgrade", H.onFairyArrayUpgrade)
    reg("ID_C2S_FairyArrayResInfoClear", H.onFairyArrayResInfoClear)

    -- PLAN FIX 18 — Sub-Modul H: Rekrut Roh Perang (BattleSoulDraw)
    reg("ID_C2S_GetBattleSoulDrawInfo", H.onGetBattleSoulDrawInfo)
    reg("ID_C2S_SetBattleSoulDraw", H.onSetBattleSoulDraw)
    reg("ID_C2S_DrawBattleSoul", H.onDrawBattleSoul)

    -- PLAN FIX 18 — Sub-Modul I: Labirin Permata (GemMaze)
    reg("ID_C2S_GemMazeEnterScene", H.onGemMazeEnterScene)
    reg("ID_C2S_GemMazeEnterFloor", H.onGemMazeEnterFloor)
    reg("ID_C2S_GemMazeAttackMonster", H.onGemMazeAttackMonster)
    reg("ID_C2S_GemMazeOpenBox", H.onGemMazeOpenBox)
    reg("ID_C2S_GemMazeGainFloorAward", H.onGemMazeGainFloorAward)
    reg("ID_C2S_GemMazeGetReportList", H.onGemMazeGetReportList)
    reg("ID_C2S_GemMazeAttackMonsterOneKey", H.onGemMazeAttackMonsterOneKey)

    -- PLAN FIX 18 — Sub-Modul J: Menara Sukma (SoulTower)
    reg("ID_C2S_SoulTowerGetInfo", H.onSoulTowerGetInfo)
    reg("ID_C2S_SoulTowerGetRank", H.onSoulTowerGetRank)
    reg("ID_C2S_SoulTowerSetFormation", H.onSoulTowerSetFormation)
    reg("ID_C2S_SoulTowerChallenge", H.onSoulTowerChallenge)
    reg("ID_C2S_SoulTowerGetStarReward", H.onSoulTowerGetStarReward)
    reg("ID_C2S_SoulTowerGetReport", H.onSoulTowerGetReport)

    -- PLAN FIX 18 — Sub-Modul K: Ujian Dukun (WizardTrial)
    reg("ID_C2S_EnterWizardTrial", H.onEnterWizardTrial)
    reg("ID_C2S_EnterWizardTrialBoss", H.onEnterWizardTrialBoss)
    reg("ID_C2S_AttackWizardTrialBoss", H.onAttackWizardTrialBoss)
    reg("ID_C2S_LeaveWizardTrialBoss", H.onLeaveWizardTrialBoss)
    reg("ID_C2S_WizardTrialBossUserRank", H.onWizardTrialBossUserRank)
    reg("ID_C2S_WizardTrialBossReport", H.onWizardTrialBossReport)
    reg("ID_C2S_FollowWizardTrialBoss", H.onFollowWizardTrialBoss)
    reg("ID_C2S_GetWizardTrialBossGrabList", H.onGetWizardTrialBossGrabList)
    reg("ID_C2S_GrabWizardTrialBossPoint", H.onGrabWizardTrialBossPoint)
    reg("ID_C2S_WizardTrialStopAttack", H.onWizardTrialStopAttack)
    reg("ID_C2S_WizardTrialHosting", H.onWizardTrialHosting)
    reg("ID_C2S_WizardTrialRepeated", H.onWizardTrialRepeated)

    -- PLAN FIX 18 — Sub-Modul L: Menara Pahlawan, Teater, Perpustakaan, Ekspedisi
    reg("ID_C2S_GetEinherjarTowerInfo", H.onGetEinherjarTowerInfo)
    reg("ID_C2S_EinherjarTowerAttackMonster", H.onEinherjarTowerAttackMonster)
    reg("ID_C2S_EinherjarTowerChallengeTower", H.onEinherjarTowerChallengeTower)
    reg("ID_C2S_EinherjarTowerGetBonus", H.onEinherjarTowerGetBonus)
    reg("ID_C2S_EinherjarGainScheduleBonus", H.onEinherjarGainScheduleBonus)
    reg("ID_C2S_EinherjarTowerAttackMonsterOneKey", H.onEinherjarTowerAttackMonsterOneKey)
    reg("ID_C2S_GetTheatreChapterInfo", H.onGetTheatreChapterInfo)
    reg("ID_C2S_TheatreChapterChallengeTower", H.onTheatreChapterChallengeTower)
    reg("ID_C2S_TheatreChapterClearGuide", H.onTheatreChapterClearGuide)
    reg("ID_C2S_TheatreChapterOneKey", H.onTheatreChapterOneKey)
    reg("ID_C2S_LibraryMgrGetInfo", H.onLibraryMgrGetInfo)
    reg("ID_C2S_LibraryStageDailyAward", H.onLibraryStageDailyAward)
    reg("ID_C2S_LibraryStageGetRank", H.onLibraryStageGetRank)
    reg("ID_C2S_LibraryStageChooseBuff", H.onLibraryStageChooseBuff)
    reg("ID_C2S_LibraryStageBattle", H.onLibraryStageBattle)
    reg("ID_C2S_LibraryStageOpenBox", H.onLibraryStageOpenBox)
    reg("ID_C2S_LibraryStageBossReward", H.onLibraryStageBossReward)
    reg("ID_C2S_LibraryStageActivate", H.onLibraryStageActivate)
    reg("ID_C2S_CrusadeGetData", H.onCrusadeGetData)
    reg("ID_C2S_CrusadeAttackStage", H.onCrusadeAttackStage)
    reg("ID_C2S_CrusadeGetReward", H.onCrusadeGetReward)
    reg("ID_C2S_CrusadeChooseBuff", H.onCrusadeChooseBuff)
    reg("ID_C2S_CrusadeOpenNextLayer", H.onCrusadeOpenNextLayer)
    reg("ID_C2S_CrusadeResetDifficulty", H.onCrusadeResetDifficulty)
    reg("ID_C2S_CrusadeOneKey", H.onCrusadeOneKey)

    -- PLAN FIX 18 — Sub-Modul M: PvP Endgame (FairBattle & PeakPvp)
    reg("ID_C2S_FightsEntrance", H.onFightsEntrance)
    reg("ID_C2S_FightsLadder", H.onFightsLadder)
    reg("ID_C2S_FightsGetRecords", H.onFightsGetRecords)
    reg("ID_C2S_FightsBonus", H.onFightsBonus)
    reg("ID_C2S_FightsHeroVoteInfo", H.onFightsHeroVoteInfo)
    reg("ID_C2S_FightsCancel", H.onFightsCancel)
    reg("ID_C2S_GetFightsStarAward", H.onGetFightsStarAward)
    reg("ID_C2S_FightsSetCamp", H.onFightsSetCamp)
    reg("ID_C2S_PeakPvpInfo", H.onPeakPvpInfo)
    reg("ID_C2S_PeakPvpSign", H.onPeakPvpSign)
    reg("ID_C2S_PeakPvpEnterGroup", H.onPeakPvpEnterGroup)
    reg("ID_C2S_PeakPvpExitGroup", H.onPeakPvpExitGroup)
    reg("ID_C2S_PeakPvpGetTargets", H.onPeakPvpGetTargets)
    reg("ID_C2S_PeakPvpGetRank", H.onPeakPvpGetRank)
    reg("ID_C2S_PeakPvpGetChampion", H.onPeakPvpGetChampion)
    reg("ID_C2S_PeakPvpGetFormation", H.onPeakPvpGetFormation)
    reg("ID_C2S_PeakPvpSetFormation", H.onPeakPvpSetFormation)
    reg("ID_C2S_PeakPvpTrySetFormation", H.onPeakPvpTrySetFormation)
    reg("ID_C2S_PeakPvpChallenge", H.onPeakPvpChallenge)
    reg("ID_C2S_PeakPvpGetReportsSummary", H.onPeakPvpGetReportsSummary)
    reg("ID_C2S_PeakPvpRankReward", H.onPeakPvpRankReward)
    reg("ID_C2S_PeakPvpBuyToken", H.onPeakPvpBuyToken)
    reg("ID_C2S_PeakPvpGiveLike", H.onPeakPvpGiveLike)
    reg("ID_C2S_PeakPvpSyncPower", H.onPeakPvpSyncPower)
    reg("ID_C2S_PeakPvpRedPoint", H.onPeakPvpRedPoint)

    -- QA-B09 (PLAN FIX 19) — Sub-Modul N: Peta Sungai dan Kitab Luo (SoulCardVoyage)
    reg("ID_C2S_SoulCardVoyageInfo", H.onSoulCardVoyageInfo)
    reg("ID_C2S_SoulCardVoyageEvent", H.onSoulCardVoyageEvent)
    reg("ID_C2S_SoulCardVoyageEventAward", H.onSoulCardVoyageEventAward)
    reg("ID_C2S_SoulCardVoyageSendShip", H.onSoulCardVoyageSendShip)
    reg("ID_C2S_SoulCardVoyageGetShips", H.onSoulCardVoyageGetShips)
    reg("ID_C2S_SoulCardVoyageShipReport", H.onSoulCardVoyageShipReport)
    reg("ID_C2S_SoulCardVoyageProtectShip", H.onSoulCardVoyageProtectShip)
    reg("ID_C2S_SoulCardVoyageShipAward", H.onSoulCardVoyageShipAward)
    reg("ID_C2S_SoulCardVoyageCallHelp", H.onSoulCardVoyageCallHelp)
    reg("ID_C2S_SoulCardVoyageGetHelpList", H.onSoulCardVoyageGetHelpList)
    reg("ID_C2S_SoulCardVoyageShipExist", H.onSoulCardVoyageShipExist)
end

return M
