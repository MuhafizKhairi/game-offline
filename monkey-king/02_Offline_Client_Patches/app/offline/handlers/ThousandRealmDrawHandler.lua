-- =============================================================================
-- ThousandRealmDrawHandler.lua  (Monkey King: Arena of Heroes - Full Offline)
-- Memperbaiki 4 pintu Thousand Realm (DrawCardSelectView) yang macet di waitEnterMsg:
--   1. Perburuan Harta       (FishActivity: Info, Draw, GetCntReward)
--   2. Pet Wish              (PetDrawAct: Info, Rand, TaskReward, AchieveReward)
--   3. Panggilan Harta Abadi (FixAct: Info, Draw, GetFixActReward + SpecialAct 5/6)
--   4. Realm Xihe            (AvatarActivity: Info, Draw)
--   + Generic SpecialActInfo / PlaySpecialActivity / TaskAward / RechargeReward
-- =============================================================================

local M = {}
local H = {}

local Inv = require("app.offline.OfflineInventory")

local MYTHIC_EQUIP_DRAW_BASE = 999999

local function RET()
    return MessageErrorConst
end

local function OK()
    return MessageErrorConst.RET_OK
end

local function mid(name)
    return MessageIDConst[name]
end

local function db()
    return G_OfflineDB
end

local function activeAcc()
    return db() and db():getCurrentAccount() or nil
end

local function markDirty(acc)
    if db() and acc and acc.server_id then
        if db().markServerDirty then
            db():markServerDirty(acc.server_id)
        elseif db().saveServer then
            db():saveServer(acc.server_id)
        end
    end
end

local function cfgMod(name)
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

local function splitNums(str)
    local out = {}
    if type(str) ~= "string" or str == "" then
        return out
    end
    for tok in string.gmatch(str, "[^|]+") do
        table.insert(out, tonumber(tok) or 0)
    end
    return out
end

local function pickWeighted(weights)
    local total = 0
    for i = 1, #weights do
        local w = tonumber(weights[i]) or 0
        if w > 0 then
            total = total + w
        end
    end
    if total <= 0 then
        return #weights > 0 and math.random(1, #weights) or nil
    end
    local roll = math.random(1, total)
    local acc = 0
    for i = 1, #weights do
        local w = tonumber(weights[i]) or 0
        if w > 0 then
            acc = acc + w
            if roll <= acc then
                return i
            end
        end
    end
    return #weights
end

local function hasValue(list, v)
    if type(list) ~= "table" then
        return false
    end
    for i = 1, #list do
        if list[i] == v then
            return true
        end
    end
    return false
end

local function appendRecord(list, v, maxLen)
    list = list or {}
    table.insert(list, v)
    maxLen = maxLen or 100
    while #list > maxLen do
        table.remove(list, 1)
    end
    return list
end

local function dayKey(r)
    local now = r and r:getServerTime() or os.time()
    return math.floor(now / 86400)
end

local function weekKey(r)
    local now = r and r:getServerTime() or os.time()
    return math.floor(now / (86400 * 7))
end

local function state(acc, r)
    acc.modules = acc.modules or {}
    if type(acc.modules.thousand_realm_draw) ~= "table" then
        acc.modules.thousand_realm_draw = {}
    end
    local s = acc.modules.thousand_realm_draw
    local dk = dayKey(r)
    local wk = weekKey(r)

    s.fish = s.fish or { records = {}, total_cnt = 0, week_cnt = 0, week_cnt_reward = {}, today_cnt = 0, day = dk, week = wk }
    if s.fish.day ~= dk then
        s.fish.today_cnt = 0
        s.fish.day = dk
    end
    if s.fish.week ~= wk then
        s.fish.week_cnt = 0
        s.fish.week_cnt_reward = {}
        s.fish.week = wk
    end

    s.avatar = s.avatar or { records = {}, today_cnt = 0, day = dk }
    if s.avatar.day ~= dk then
        s.avatar.today_cnt = 0
        s.avatar.day = dk
    end

    s.pet = s.pet or {
        day_draw_cnt = 0,
        weekly_draw_cnt = 0,
        total_draw_cnt = 0,
        achieve_ids = {},
        task_claimed = {},
        records = {},
        day = dk,
        week = wk,
    }
    if s.pet.day ~= dk then
        s.pet.day_draw_cnt = 0
        s.pet.day = dk
    end
    if s.pet.week ~= wk then
        s.pet.weekly_draw_cnt = 0
        s.pet.achieve_ids = {}
        s.pet.week = wk
    end

    s.fix = s.fix or {}
    s.special = s.special or {}
    return s
end

-- Kumpulkan entri draw_active_drop berdasarkan dropId (+ optional choosePet)
local function collectDropPool(dropId, choosePet)
    local cfg = cfgMod("draw_active_drop")
    if not cfg then
        return {}
    end
    local pool = {}
    local len = cfg.length and cfg.length() or 0
    for i = 1, len do
        local row = cfg.indexOf(i)
        if row and row.id == dropId then
            if choosePet == nil or row.choose_pet == 0 or row.choose_pet == choosePet then
                table.insert(pool, row)
            end
        end
    end
    if #pool == 0 and choosePet ~= nil then
        for i = 1, len do
            local row = cfg.indexOf(i)
            if row and row.id == dropId then
                table.insert(pool, row)
            end
        end
    end
    return pool
end

local function rollDrawActiveDrop(dropId, count, choosePet)
    local pool = collectDropPool(dropId, choosePet)
    local weights = {}
    for i = 1, #pool do
        weights[i] = tonumber(pool[i].chance) or 1
    end
    local orders, rows = {}, {}
    for _ = 1, count do
        if #pool > 0 then
            local idx = pickWeighted(weights) or 1
            local row = pool[idx]
            table.insert(orders, row.order)
            table.insert(rows, row)
        end
    end
    return orders, rows
end

-- Roll untuk Panggilan Harta Abadi (immortal_artifact_summon_pool)
local function rollMythicPool(poolId, count, curNotHit, guarantee)
    local poolCfg = cfgMod("immortal_artifact_summon_pool")
    guarantee = tonumber(guarantee) or 80
    if guarantee <= 0 then
        guarantee = 80
    end
    local awards = {}
    local notHit = tonumber(curNotHit) or 0

    local rows = {}
    if poolCfg and poolCfg.length then
        for i = 1, poolCfg.length() do
            local row = poolCfg.indexOf(i)
            if row and row.id == poolId then
                table.insert(rows, row)
            end
        end
    end

    for _ = 1, count do
        local nextDraw = notHit + 1
        local pickedRow = nil
        for i = 1, #rows do
            local row = rows[i]
            if nextDraw >= (row.lower_limit or 1) and nextDraw <= (row.upper_limit or guarantee) then
                pickedRow = row
                break
            end
        end
        if not pickedRow and #rows > 0 then
            pickedRow = rows[#rows]
        end

        if pickedRow then
            local tr = splitNums(pickedRow.type_rate)
            local wWhole = tr[1] or 1000
            local wFrag = tr[2] or 9000
            local pickType = (nextDraw >= guarantee) and 1 or (pickWeighted({ wWhole, wFrag }) or 2)

            if pickType == 1 then
                local ids = splitNums(pickedRow.mythic_equipment_id)
                local rates = splitNums(pickedRow.mythic_equipment_rate)
                local idx = pickWeighted(rates) or 1
                local artId = ids[idx] or ids[1] or 10401
                table.insert(awards, { type = Inv.TYPE_IMMORTAL_ARTIFACT, value = artId, size = 1 })
                notHit = 0
            else
                local fids = splitNums(pickedRow.fragment_id)
                local fnums = splitNums(pickedRow.fragment_num)
                local frates = splitNums(pickedRow.fragment_rate)
                local idx = pickWeighted(frates) or 1
                local fid = fids[idx] or fids[1] or 480007
                local fnum = fnums[idx] or fnums[1] or 5
                table.insert(awards, { type = Inv.TYPE_FRAGMENT, value = fid, size = fnum })
                notHit = nextDraw
            end
        else
            table.insert(awards, { type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 50000 })
            notHit = nextDraw
        end
    end

    return awards, notHit
end

-- Bangun daftar CommonTask untuk PetDrawActInfo dari draw_active_task (name == 99997)
local function buildPetTasks(ps)
    local taskCfg = cfgMod("draw_active_task")
    local byCond = {}
    if taskCfg and taskCfg.length then
        for i = 1, taskCfg.length() do
            local row = taskCfg.indexOf(i)
            if row and row.name == 99997 then
                local cond = row.condition
                if not byCond[cond] then
                    byCond[cond] = {
                        ty = cond,
                        process = ps.total_draw_cnt or 0,
                        award_ids = {},
                    }
                end
                if hasValue(ps.task_claimed, row.id) then
                    table.insert(byCond[cond].award_ids, row.id)
                end
            end
        end
    end
    local out = {}
    for _, v in pairs(byCond) do
        table.insert(out, v)
    end
    return out
end

local function buildPetInfoMsg(ps)
    return {
        ret = OK(),
        info = {
            day_draw_cnt = ps.day_draw_cnt or 0,
            weekly_draw_cnt = ps.weekly_draw_cnt or 0,
            total_draw_cnt = ps.total_draw_cnt or 0,
            tasks = buildPetTasks(ps),
            achieve_ids = ps.achieve_ids or {},
            records = ps.records or {},
        },
    }
end

-- =============================================================================
-- 1. PERBURUAN HARTA (FishActivity)
-- =============================================================================
function H.onFishActivityInfo(r, id)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local fs = state(acc, r).fish
    r:reply(id, {
        ret = OK(),
        records = fs.records or {},
        total_cnt = fs.total_cnt or 0,
        week_cnt = fs.week_cnt or 0,
        week_cnt_reward = fs.week_cnt_reward or {},
        today_cnt = fs.today_cnt or 0,
    })
end

function H.onDrawFishActivity(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local times = math.max(1, math.min(50, tonumber(msg and msg.draw_times) or 1))
    local fs = state(acc, r).fish
    local op = Inv.newOp(acc)

    -- Item peluru = 9001; kurangi bila ada, fallback Jade 90/draw bila tidak ada
    local bulletHave = Inv.getItem(acc, 9001)
    if bulletHave >= times then
        Inv.cost(acc, op, Inv.TYPE_ITEM, 9001, times)
    elseif bulletHave > 0 then
        Inv.cost(acc, op, Inv.TYPE_ITEM, 9001, bulletHave)
        local rem = times - bulletHave
        if Inv.getCurrency(acc, Inv.RES_JADE) >= rem * 90 then
            Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, rem * 90)
        end
    else
        if Inv.getCurrency(acc, Inv.RES_JADE) >= times * 90 then
            Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, times * 90)
        end
    end

    local orders, rows = rollDrawActiveDrop(1, times, nil)
    local awards = {}
    for i = 1, #rows do
        local row = rows[i]
        table.insert(awards, { type = row.type, value = row.value, size = row.size })
        appendRecord(fs.records, orders[i], 100)
    end
    Inv.addAwards(acc, op, awards)

    fs.total_cnt = (fs.total_cnt or 0) + times
    fs.week_cnt = (fs.week_cnt or 0) + times
    fs.today_cnt = (fs.today_cnt or 0) + times

    markDirty(acc)
    Inv.flush(r, op)
    r:reply(id, {
        ret = OK(),
        draw_times = times,
        total_cnt = fs.total_cnt,
        week_cnt = fs.week_cnt,
        add_records = orders,
        today_cnt = fs.today_cnt,
    })
end

function H.onFishActivityGetCntReward(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local rewardId = tonumber(msg and msg.reward_id) or 0
    local fs = state(acc, r).fish
    if rewardId <= 0 or hasValue(fs.week_cnt_reward, rewardId) then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local cfg = cfgGet(cfgMod("draw_time_reward"), rewardId)
    if not cfg or (fs.week_cnt or 0) < (cfg.reward_time or 0) then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end

    local op = Inv.newOp(acc)
    Inv.add(acc, op, cfg.reward_type, cfg.reward_value, cfg.reward_size)
    table.insert(fs.week_cnt_reward, rewardId)
    markDirty(acc)
    Inv.flush(r, op)
    r:reply(id, {
        ret = OK(),
        reward_id = rewardId,
        week_cnt_reward = fs.week_cnt_reward,
    })
end

-- =============================================================================
-- 2. REALM XIHE (AvatarActivity)
-- =============================================================================
function H.onAvatarActivityInfo(r, id)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local av = state(acc, r).avatar
    r:reply(id, {
        ret = OK(),
        records = av.records or {},
        today_cnt = av.today_cnt or 0,
    })
end

function H.onDrawAvatarActivity(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local times = math.max(1, math.min(50, tonumber(msg and msg.draw_times) or 1))
    local av = state(acc, r).avatar
    local op = Inv.newOp(acc)

    -- Item Tianji Plate = 8000 (DataConst.AVATAR_HENSHIN)
    local itemId = (DataConst and DataConst.AVATAR_HENSHIN) or 8000
    if Inv.getItem(acc, itemId) >= times then
        Inv.cost(acc, op, Inv.TYPE_ITEM, itemId, times)
    end

    local orders, rows = rollDrawActiveDrop(12, times, nil)
    local awards = {}
    for i = 1, #rows do
        local row = rows[i]
        table.insert(awards, { type = row.type, value = row.value, size = row.size })
        appendRecord(av.records, orders[i], 100)
    end
    Inv.addAwards(acc, op, awards)
    av.today_cnt = (av.today_cnt or 0) + times

    markDirty(acc)
    Inv.flush(r, op)
    r:reply(id, {
        ret = OK(),
        draw_times = times,
        add_records = orders,
        today_cnt = av.today_cnt,
    })
end

-- =============================================================================
-- 3. PET WISH (PetDrawAct)
-- =============================================================================
function H.onPetDrawActInfo(r, id)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local ps = state(acc, r).pet
    r:reply(id, buildPetInfoMsg(ps))
end

function H.onPetDrawActRand(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local times = math.max(1, math.min(50, tonumber(msg and msg.draw_num) or 1))
    local costType = tonumber(msg and msg.cost_type) or 2
    local petId = tonumber(msg and msg.pet_id) or 0
    local ps = state(acc, r).pet
    local op = Inv.newOp(acc)

    -- Ambil konfigurasi biaya dari pet_activity_parameter
    local pParam = cfgMod("pet_activity_parameter")
    local itemId = 201
    local itemNum = 1
    local jadeCost = 36
    if pParam then
        local cVal = cfgGet(pParam, "value")
        local cNum = cfgGet(pParam, "number")
        local cMon = cfgGet(pParam, "amount_money")
        if cVal and tonumber(cVal.content) then itemId = tonumber(cVal.content) end
        if cNum and tonumber(cNum.content) then itemNum = tonumber(cNum.content) end
        if cMon and tonumber(cMon.content) then jadeCost = tonumber(cMon.content) end
    end

    if costType == 3 then
        if Inv.getCurrency(acc, Inv.RES_JADE) >= jadeCost * times then
            Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, jadeCost * times)
        end
    else
        local need = itemNum * times
        if Inv.getItem(acc, itemId) >= need then
            Inv.cost(acc, op, Inv.TYPE_ITEM, itemId, need)
        elseif Inv.getCurrency(acc, Inv.RES_JADE) >= jadeCost * times then
            Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, jadeCost * times)
        end
    end

    local petCfgMod = cfgMod("pet")
    local orders, rows = rollDrawActiveDrop(13, times, petId > 0 and petId or nil)
    local awards = {}
    for i = 1, #rows do
        local row = rows[i]
        appendRecord(ps.records, orders[i], 100)
        if row.pet_id == 1 and petId > 0 then
            table.insert(awards, { type = Inv.TYPE_PET, value = petId, size = 1 })
        elseif row.pet_id == 2 and petId > 0 then
            local pCfg = cfgGet(petCfgMod, petId)
            local fragId = (pCfg and pCfg.fragment_id) or row.value
            table.insert(awards, { type = Inv.TYPE_FRAGMENT, value = fragId, size = row.size or 5 })
        else
            table.insert(awards, { type = row.type, value = row.value, size = row.size })
        end
    end

    Inv.addAwards(acc, op, awards)
    ps.day_draw_cnt = (ps.day_draw_cnt or 0) + times
    ps.weekly_draw_cnt = (ps.weekly_draw_cnt or 0) + times
    ps.total_draw_cnt = (ps.total_draw_cnt or 0) + times

    markDirty(acc)
    Inv.flush(r, op)
    r:reply(id, {
        ret = OK(),
        draw_num = times,
        cost_type = costType,
        pet_id = petId,
        records = orders,
        awards = awards,
        day_draw_cnt = ps.day_draw_cnt,
    })
    -- Push info terbaru agar PetWishView:_refreshView() sinkron real-time
    if mid("ID_S2C_PetDrawActInfo") then
        r:push(mid("ID_S2C_PetDrawActInfo"), buildPetInfoMsg(ps))
    end
end

function H.onPetDrawActTaskReward(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local taskId = tonumber(msg and msg.task_id) or 0
    local ps = state(acc, r).pet
    if taskId <= 0 or hasValue(ps.task_claimed, taskId) then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local cfg = cfgGet(cfgMod("draw_active_task"), taskId)
    local awards = {}
    if cfg and (cfg.reward_type or 0) > 0 then
        table.insert(awards, { type = cfg.reward_type, value = cfg.reward_value, size = cfg.reward_size })
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    table.insert(ps.task_claimed, taskId)
    markDirty(acc)
    Inv.flush(r, op)
    r:reply(id, {
        ret = OK(),
        task_id = taskId,
        awards = awards,
    })
    if mid("ID_S2C_PetDrawActInfo") then
        r:push(mid("ID_S2C_PetDrawActInfo"), buildPetInfoMsg(ps))
    end
end

function H.onPetDrawActAchieveReward(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local achieveId = tonumber(msg and msg.achieve_id) or 0
    local ps = state(acc, r).pet
    if achieveId <= 0 or hasValue(ps.achieve_ids, achieveId) then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local cfg = cfgGet(cfgMod("draw_active_pet_recharge_reward"), achieveId)
    local awards = {}
    if cfg then
        if (cfg.type_1 or 0) > 0 and (cfg.size_1 or 0) > 0 then
            table.insert(awards, { type = cfg.type_1, value = cfg.value_1, size = cfg.size_1 })
        end
        if (cfg.type_2 or 0) > 0 and (cfg.size_2 or 0) > 0 then
            table.insert(awards, { type = cfg.type_2, value = cfg.value_2, size = cfg.size_2 })
        end
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    table.insert(ps.achieve_ids, achieveId)
    markDirty(acc)
    Inv.flush(r, op)
    r:reply(id, {
        ret = OK(),
        achieve_id = achieveId,
        awards = awards,
    })
    if mid("ID_S2C_PetDrawActInfo") then
        r:push(mid("ID_S2C_PetDrawActInfo"), buildPetInfoMsg(ps))
    end
end

-- =============================================================================
-- 4. PANGGILAN HARTA ABADI (FixAct & SpecialAct)
-- =============================================================================
local function fixEntry(s, actId, r)
    local k = tostring(actId)
    local dk = dayKey(r)
    if type(s.fix[k]) ~= "table" then
        s.fix[k] = {
            total_use = 0,
            last_draw_time = 0,
            records = {},
            recharge_reward = {},
            period_draw_times = 0,
            period_not_hit_cnt = 0,
            day = dk,
        }
    end
    local e = s.fix[k]
    if e.day ~= dk then
        e.total_use = 0
        e.day = dk
    end
    return e
end

function H.onFixActInfo(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local actId = tonumber(msg and msg.act_id) or (MYTHIC_EQUIP_DRAW_BASE + 1)
    local e = fixEntry(state(acc, r), actId, r)
    r:reply(id, {
        ret = OK(),
        act_id = actId,
        total_use = e.total_use or 0,
        last_draw_time = e.last_draw_time or 0,
        records = e.records or {},
        task_data = { actId = actId, tasks = {} },
        recharge_reward = e.recharge_reward or {},
        period_draw_times = e.period_draw_times or 0,
        period_not_hit_cnt = e.period_not_hit_cnt or 0,
    })
end

function H.onFixActDraw(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local actId = tonumber(msg and msg.act_id) or (MYTHIC_EQUIP_DRAW_BASE + 1)
    local count = math.max(1, math.min(50, tonumber(msg and msg.count) or 1))
    local mode = tonumber(msg and msg.mode) or 0
    local e = fixEntry(state(acc, r), actId, r)

    local baseId = actId > MYTHIC_EQUIP_DRAW_BASE and (actId - MYTHIC_EQUIP_DRAW_BASE) or actId
    local baseCfg = cfgGet(cfgMod("immortal_artifact_summon_base"), baseId)
    local itemType = (baseCfg and baseCfg.item_type and baseCfg.item_type > 0) and baseCfg.item_type or Inv.TYPE_ITEM
    local itemId = (baseCfg and baseCfg.item_id and baseCfg.item_id > 0) and baseCfg.item_id or 30
    local poolId = (baseCfg and baseCfg.group and baseCfg.group > 0) and baseCfg.group or 1
    local guarantee = (baseCfg and baseCfg.guarantee) or 80

    local op = Inv.newOp(acc)
    if Inv.getAmount(acc, itemType, itemId) >= count then
        Inv.cost(acc, op, itemType, itemId, count)
    end

    local awards, newNotHit = rollMythicPool(poolId, count, e.period_not_hit_cnt or 0, guarantee)
    Inv.addAwards(acc, op, awards)

    e.total_use = (e.total_use or 0) + count
    e.period_draw_times = (e.period_draw_times or 0) + count
    e.period_not_hit_cnt = newNotHit
    e.last_draw_time = r:getServerTime()

    markDirty(acc)
    Inv.flush(r, op)
    r:reply(id, {
        ret = OK(),
        act_id = actId,
        count = count,
        mode = mode,
        used_free = 0,
        total_use = e.total_use,
        last_draw_time = e.last_draw_time,
        add_records = {},
        period_draw_times = e.period_draw_times,
        period_not_hit_cnt = e.period_not_hit_cnt,
        awards = awards,
    })
end

function H.onGetFixActReward(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local actId = tonumber(msg and msg.act_id) or (MYTHIC_EQUIP_DRAW_BASE + 1)
    local rewardId = tonumber(msg and msg.reward_id) or 0
    local mode = tonumber(msg and msg.mode) or 0
    local e = fixEntry(state(acc, r), actId, r)

    if rewardId <= 0 or hasValue(e.recharge_reward, rewardId) then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local cfg = cfgGet(cfgMod("immortal_artifact_stage_rewards"), rewardId)
    local awards = {}
    if cfg and (cfg.type1 or 0) > 0 and (cfg.size1 or 0) > 0 then
        table.insert(awards, { type = cfg.type1, value = cfg.value1, size = cfg.size1 })
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    table.insert(e.recharge_reward, rewardId)
    markDirty(acc)
    Inv.flush(r, op)

    r:reply(id, {
        ret = OK(),
        act_id = actId,
        reward_id = rewardId,
        mode = mode,
        recharge_reward = e.recharge_reward,
        awards = awards,
        period_draw_times = e.period_draw_times or 0,
    })
end

-- =============================================================================
-- 5. SPECIAL ACTIVITY (Tab Limit Panggilan Harta Abadi 5/6 & fallback umum)
-- =============================================================================
local function specialEntry(s, actType, r)
    local k = tostring(actType)
    local dk = dayKey(r)
    if type(s.special[k]) ~= "table" then
        s.special[k] = {
            free_use = 0,
            total_use = 0,
            last_draw_time = 0,
            records = {},
            recharge_reward = {},
            period_draw_times = 0,
            luck_cnt = 0,
            period_not_hit_cnt = 0,
            not_hit_cnt = 0,
            fish_count = 0,
            day = dk,
        }
    end
    local e = s.special[k]
    if e.day ~= dk then
        e.free_use = 0
        e.total_use = 0
        e.day = dk
    end
    return e
end

function H.onSpecialActInfo(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local actType = tonumber(msg and msg.act_type) or 1
    local e = specialEntry(state(acc, r), actType, r)
    local now = r:getServerTime()
    local dropId = 1
    if actType == 9999 then
        dropId = 12
    elseif actType == 99997 then
        dropId = 13
    end
    r:reply(id, {
        ret = OK(),
        act_type = actType,
        free_use = e.free_use or 0,
        total_use = e.total_use or 0,
        last_draw_time = e.last_draw_time or 0,
        records = e.records or {},
        open_time = now - 3600,
        end_time = now + 7 * 86400,
        drop_id = dropId,
        task_data = { actId = actType, tasks = {} },
        fish_count = e.fish_count or 0,
        recharge_reward = e.recharge_reward or {},
        period_draw_times = e.period_draw_times or 0,
        luck_cnt = e.luck_cnt or 0,
        period_not_hit_cnt = e.period_not_hit_cnt or 0,
        not_hit_cnt = e.not_hit_cnt or 0,
        season = 0,
    })
end

function H.onPlaySpecialActivity(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local actType = tonumber(msg and msg.act_type) or 1
    local costType = tonumber(msg and msg.cost_type) or 2
    local times = math.max(1, math.min(50, tonumber(msg and msg.draw_times) or 1))
    local param1 = tonumber(msg and msg.param1) or 0
    local e = specialEntry(state(acc, r), actType, r)
    local op = Inv.newOp(acc)

    local awards = {}
    local addRecords = {}

    if actType == 5 or actType == 6 then
        -- Mythic Equip Limit 1 (act_type=5 -> base 2, pool 2) / Limit 2 (act_type=6 -> base 3, pool 3)
        local baseId = (actType == 5) and 2 or 3
        local baseCfg = cfgGet(cfgMod("immortal_artifact_summon_base"), baseId)
        local poolId = (baseCfg and baseCfg.group) or baseId
        local guarantee = (baseCfg and baseCfg.guarantee) or 80
        -- Item draw limit = 31 (dari draw_active id 5/6)
        if costType == 2 and Inv.getItem(acc, 31) >= times then
            Inv.cost(acc, op, Inv.TYPE_ITEM, 31, times)
        end
        local newNotHit
        awards, newNotHit = rollMythicPool(poolId, times, e.period_not_hit_cnt or 0, guarantee)
        e.period_not_hit_cnt = newNotHit
        e.not_hit_cnt = newNotHit
    else
        local dropId = (actType == 9999) and 12 or ((actType == 99997) and 13 or 1)
        local orders, rows = rollDrawActiveDrop(dropId, times, param1 > 0 and param1 or nil)
        addRecords = orders
        for i = 1, #rows do
            local row = rows[i]
            table.insert(awards, { type = row.type, value = row.value, size = row.size })
            appendRecord(e.records, orders[i], 100)
        end
    end

    Inv.addAwards(acc, op, awards)
    if costType == 1 then
        e.free_use = (e.free_use or 0) + 1
    end
    e.total_use = (e.total_use or 0) + times
    e.period_draw_times = (e.period_draw_times or 0) + times
    e.last_draw_time = r:getServerTime()

    markDirty(acc)
    Inv.flush(r, op)
    r:reply(id, {
        ret = OK(),
        act_type = actType,
        used_free = e.free_use or 0,
        total_use = e.total_use,
        last_draw_time = e.last_draw_time,
        add_records = addRecords,
        param1 = param1,
        fish_count = e.fish_count or 0,
        period_draw_times = e.period_draw_times,
        luck_cnt = e.luck_cnt or 0,
        period_not_hit_cnt = e.period_not_hit_cnt or 0,
        awards = awards,
        not_hit_cnt = e.not_hit_cnt or 0,
    })
end

function H.onGetSpecialActTaskAward(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local taskId = tonumber(msg and msg.id) or 0
    local cfg = cfgGet(cfgMod("draw_active_task"), taskId)
    local awards = {}
    if cfg and (cfg.reward_type or 0) > 0 then
        table.insert(awards, { type = cfg.reward_type, value = cfg.reward_value, size = cfg.reward_size })
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    markDirty(acc)
    Inv.flush(r, op)
    r:reply(id, { ret = OK(), id = taskId, awards = awards })
end

function H.onGetSpecialActRechargeReward(r, id, msg)
    local acc = activeAcc()
    if not acc then
        r:reply(id, { ret = RET().RET_ERROR })
        return
    end
    local actId = tonumber(msg and msg.act_id) or 1
    local rewardId = tonumber(msg and msg.reward_id) or 0
    local e = specialEntry(state(acc, r), actId, r)
    if rewardId > 0 and not hasValue(e.recharge_reward, rewardId) then
        table.insert(e.recharge_reward, rewardId)
    end
    markDirty(acc)
    r:reply(id, {
        ret = OK(),
        act_id = actId,
        reward_id = rewardId,
        recharge_reward = e.recharge_reward,
        awards = {},
    })
end

-- =============================================================================
-- REGISTRASI ROUTER
-- =============================================================================
local function reg(router, name, fn)
    local cid = mid(name)
    if cid then
        router:register(cid, fn)
    end
end

function M.register(router)
    -- 1. Perburuan Harta (FishActivity)
    reg(router, "ID_C2S_FishActivityInfo", H.onFishActivityInfo)
    reg(router, "ID_C2S_DrawFishActivity", H.onDrawFishActivity)
    reg(router, "ID_C2S_FishActivityGetCntReward", H.onFishActivityGetCntReward)

    -- 2. Realm Xihe (AvatarActivity)
    reg(router, "ID_C2S_AvatarActivityInfo", H.onAvatarActivityInfo)
    reg(router, "ID_C2S_DrawAvatarActivity", H.onDrawAvatarActivity)

    -- 3. Pet Wish (PetDrawAct)
    reg(router, "ID_C2S_PetDrawActInfo", H.onPetDrawActInfo)
    reg(router, "ID_C2S_PetDrawActRand", H.onPetDrawActRand)
    reg(router, "ID_C2S_PetDrawActTaskReward", H.onPetDrawActTaskReward)
    reg(router, "ID_C2S_PetDrawActAchieveReward", H.onPetDrawActAchieveReward)

    -- 4. Panggilan Harta Abadi (FixAct + SpecialAct)
    reg(router, "ID_C2S_FixActInfo", H.onFixActInfo)
    reg(router, "ID_C2S_FixActDraw", H.onFixActDraw)
    reg(router, "ID_C2S_GetFixActReward", H.onGetFixActReward)

    -- 5. SpecialAct umum (Tab Limit Panggilan Harta Abadi, dll.)
    reg(router, "ID_C2S_SpecialActInfo", H.onSpecialActInfo)
    reg(router, "ID_C2S_PlaySpecialActivity", H.onPlaySpecialActivity)
    reg(router, "ID_C2S_GetSpecialActTaskAward", H.onGetSpecialActTaskAward)
    reg(router, "ID_C2S_GetSpecialActRechargeReward", H.onGetSpecialActRechargeReward)
end

return M
