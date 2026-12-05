-- =============================================================================
-- ActivityAndMiniGameHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_7 / Plan 19 : Aktivitas pemain baru, klaim aktivitas Top-Up, Banner Nezha,
--                     DrawActiveInfo rotasi mingguan, & hadiah Mini-Game Arcade
--
-- Protokol yang ditangani:
--   7-Day Carnival  : C2S_GetSevenDaysData / SevenDaysReward / SevenDaysShop (+S2C_UpdateSevenDaysInfo)
--   7-Day Sign      : C2S_SevenDaysSign (+ push S2C_SevenDaysSignNotify, bitmask hari)
--   Monthly Sign-in : C2S_GetActCheckin / ActCheckin / ActReCheckin (sign_in_reward, hari 0-based)
--   First Recharge  : C2S_GetFirstRechargeAward + C2S_ActRechargeAward(types = 0)
--   Accumulate Pay  : C2S_ActGetRechargeAward  + C2S_ActRechargeAward(types = 1)
--   Growth Fund     : C2S_GetActFund / ActFund / BuyFund (act_fund + act_fund_group, beli via pay id)
--   Level Gift      : C2S_GetActLevelWelfareInfo / GetActLevelWelfareAward (act_level_welfare)
--   Open Act        : C2S_GetOpenActInfo / GetOpenActAward (3 gachaBack, 4 dailypay, 5 dayspay)
--   Event terbatas  : C2S_GetCustomActivityInfo (drawActive dari OfflineEventScheduler)
--   Banner Nezha    : C2S_ActNezhaEnter / ActNezhaGacha / ActNezhaLeave -> GachaHandler.drawBanner
--
-- Data akun: acc.modules.activity = {
--   day7 = {claimed = {[taskId]=true}, shop = {[id]=n}},  sign7 = {mask=},
--   checkin = {key=, group=, days={[d]=true}, count=},       first_pay = {[id]=t},
--   accum = {[level]=t},  fund = {groups={[g]=t}, claimed={[id]=true}},
--   level_gift = {claimed={[id]=true}, bought={[id]=true}, unlock={[id]=t}},
--   open_act = {gacha={[id]=true}, dailyPay={[id]=true}, daysPay={[id]=true}},
--   nezha = {cycle=, pray=, day=, day_count=, free_day=}, minigame = {day=, plays={[game]=n}} }
--
-- Sambungan Batch 6: RechargeHandler.purchase memanggil M.onRecharge(r, acc, payConfig, op)
--   -> beli Growth Fund (act_fund_group.pay_value) / Level Gift berbayar (price_value)
--   -> push ulang First Recharge / Accumulate / OpenAct agar tombol klaim langsung aktif.
-- Mini-game: M.playMiniGame(r, acc, game, score) -> Saldo Voucher Top-Up ($) + Jade (mail).
-- =============================================================================

local M = {}

local Inv = require("app.offline.OfflineInventory")

M.MINIGAME_DAILY_REWARDS = 3            -- main berhadiah per mini-game per hari
M.MINIGAME_VOUCHER_MIN = 0.5            -- $ per main (skor 0)
M.MINIGAME_VOUCHER_MAX = 2.0            -- $ per main (skor 100)
M.MINIGAME_JADE_MIN = 50
M.MINIGAME_JADE_MAX = 200
M.NEZHA_JADE_ONE = 200                  -- 仙玉 per doa (pray_type 3)
M.NEZHA_JADE_TEN = 1800
M.NEZHA_ITEM = 7                        -- 招贤令 (pray_type 2)
M.RECHECKIN_JADE = 20
M.FIRST_PAY_TEAM = 2                    -- first_pay.team (open_time 2 = server baru)
M.TASK_TYPE_LOGIN = 1
M.TASK_TYPE_ARENA = 60402

local function log(fmt, ...)
    print("[ActivityAndMiniGame] " .. string.format(fmt, ...))
end

local function RET()
    return MessageErrorConst
end

local function cfgModule(name)
    local ok, m = pcall(require, "app.config." .. name)
    if ok then
        return m
    end
    return nil
end

local function cfgGet(mod, ...)
    if not mod then
        return nil
    end
    local ok, v = pcall(mod.get, ...)
    if ok then
        return v
    end
    return nil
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

local function rows(name)
    local mod = cfgModule(name)
    local list = {}
    if mod then
        for i = 1, mod.length() do
            table.insert(list, mod.indexOf(i))
        end
    end
    return list
end

local function Sched()
    return require("app.offline.OfflineEventScheduler")
end

local function now(acc)
    return G_OfflineDB:getServerTime(acc.server_id)
end

local function dayStart(t)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec = 0, 0, 0
    return os.time(d)
end

local function serverDay(acc)
    local d = G_OfflineDB:getServerDay(acc.server_id)
    return d > 0 and d or 1
end

-- umur akun (hari ke-1 = hari karakter dibuat), dipakai 7-Day Carnival & 7-Day Sign
function M.accountDay(acc)
    local created = acc.create_time or now(acc)
    return math.max(math.floor((dayStart(now(acc)) - dayStart(created)) / 86400 + 0.5) + 1, 1)
end

function M.state(acc)
    acc.modules = acc.modules or {}
    local s = acc.modules.activity
    if type(s) ~= "table" then
        s = {}
        acc.modules.activity = s
    end
    s.day7 = s.day7 or {claimed = {}, shop = {}}
    s.day7.claimed = s.day7.claimed or {}
    s.day7.shop = s.day7.shop or {}
    s.sign7 = s.sign7 or {mask = 0, group = 1}
    s.sign7.group = tonumber(s.sign7.group) or 1
    -- Migrasi otomatis bug lama: di Hari ke-1 bitmask terset 2 (2^1) bukannya 1 (2^0)
    if tonumber(s.sign7.mask) == 2 and (serverDay(acc) == 1 or M.accountDay(acc) == 1) then
        s.sign7.mask = 1
    end
    s.checkin = s.checkin or {key = 0, days = {}, count = 0, last_server_day = 0, v2 = true}
    local curSrvDay = serverDay(acc)
    if s.ea_lot_day ~= curSrvDay then
        s.ea_lot_day = curSrvDay
        if acc.role then
            acc.role.ea_daily_lot = 0
            acc.role.daily_gift_key = 0
        end
    end
    s.first_pay = s.first_pay or {}
    s.accum = s.accum or {}
    s.fund = s.fund or {groups = {}, claimed = {}}
    s.fund.groups = s.fund.groups or {}
    s.fund.claimed = s.fund.claimed or {}
    s.level_gift = s.level_gift or {claimed = {}, bought = {}, unlock = {}}
    s.level_gift.claimed = s.level_gift.claimed or {}
    s.level_gift.bought = s.level_gift.bought or {}
    s.level_gift.unlock = s.level_gift.unlock or {}
    s.open_act = s.open_act or {gacha = {}, dailyPay = {}, daysPay = {}}
    s.open_act.gacha = s.open_act.gacha or {}
    s.open_act.dailyPay = s.open_act.dailyPay or {}
    s.open_act.daysPay = s.open_act.daysPay or {}
    s.nezha = s.nezha or {}
    s.minigame = s.minigame or {day = 0, plays = {}}
    return s
end

local function save(acc)
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
end

local function rewardsOf(cfg, typeKey, valueKey, sizeKey, maxN)
    local list = {}
    for i = 1, maxN do
        local t = tonumber(field(cfg, string.format(typeKey, i), 0)) or 0
        local v = tonumber(field(cfg, string.format(valueKey, i), 0)) or 0
        local s = tonumber(field(cfg, string.format(sizeKey, i), 0)) or 0
        if t > 0 and s > 0 then
            table.insert(list, {type = t, value = v, size = s})
        end
    end
    return list
end

local function grant(r, acc, awards)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)   -- tipe 32/17/33/10/11/40/44 ditangani OfflineInventory (Plan 21)
    Inv.flush(r, op)
    return awards
end
M.grant = grant

local function intMapList(map)
    local list = {}
    for k, v in pairs(map) do
        table.insert(list, {Key = tonumber(k) or 0, Value = math.max(math.floor(tonumber(v) or 0), 0)})
    end
    table.sort(list, function(a, b) return a.Key < b.Key end)
    return list
end

local function idList(map)
    local list = {}
    for k, v in pairs(map) do
        if v then
            table.insert(list, tonumber(k) or 0)
        end
    end
    table.sort(list)
    return list
end

-- =============================================================================
-- 7-Day Carnival (seven_days_task / seven_days_discount)
-- =============================================================================
local function heroList(acc)
    return acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}
end

local function lineup(acc)
    local list = heroList(acc)
    local f = acc.modules and acc.modules.formation
    local out = {}
    for _, hid in ipairs(f and f.hero_ids or {}) do
        local h = list[tostring(hid)]
        if h then
            table.insert(out, h)
        end
    end
    return out
end

-- PLAN FIX 19: Hitung statistik equipment dari gear TERPASANG di 6 slot formasi (bukan gear Lv.1 menganggur di tas!)
local function equipStats(acc)
    local mods = acc.modules or {}
    local eqList = mods.equipments and mods.equipments.list or {}
    local slots = mods.equip_slots or {}
    local f = mods.formation or {}
    local eqCfgMod = cfgModule("equipment")
    local wornN, bluePlus, maxLv, minLv, maxR, minR = 0, 0, 0, nil, 0, nil
    for pos = 1, 6 do
        if (tonumber((f.hero_ids or {})[pos]) or 0) > 0 then
            local worn = slots[tostring(pos)] or slots[pos]
            if type(worn) == "table" then
                for s = 1, 4 do
                    local eid = worn[tostring(s)] or worn[s]
                    local e = eid and eqList[tostring(eid)] or nil
                    if e then
                        wornN = wornN + 1
                        local lv = tonumber(e.level) or 1
                        local rl = tonumber(e.r_level) or 0
                        maxLv = math.max(maxLv, lv)
                        maxR = math.max(maxR, rl)
                        minLv = minLv and math.min(minLv, lv) or lv
                        minR = minR and math.min(minR, rl) or rl
                        local ec = eqCfgMod and cfgGet(eqCfgMod, tonumber(e.base_id) or 0) or nil
                        local col = ec and (tonumber(field(ec, "color", 0)) or 0) or 3
                        if col >= 3 then
                            bluePlus = bluePlus + 1
                        end
                    end
                end
            end
        end
    end
    return bluePlus, maxLv, (wornN >= 24 and minLv or 0), maxR, (wornN >= 24 and minR or 0)
end

local function totalRecruit(acc)
    local g = acc.modules and acc.modules.gacha
    if type(g) ~= "table" then
        return 0
    end
    local n = 0
    for _, s in pairs(g.types or {}) do
        n = n + (tonumber(s.total) or 0)
    end
    for _, s in pairs(g.banner or {}) do
        n = n + (tonumber(s.total) or 0)
    end
    return math.max(n, tonumber(g.total) or 0)
end
M.totalRecruit = totalRecruit

local task7Cache = nil
local function day7Tasks()
    if not task7Cache then
        task7Cache = {list = rows("seven_days_task"), maxByType = {}}
        for _, c in ipairs(task7Cache.list) do
            local t = c.task_type
            task7Cache.maxByType[t] = math.max(task7Cache.maxByType[t] or 0, c.task_value_1 or 0)
        end
    end
    return task7Cache
end

-- nilai progres per task_type. Tipe yang sistemnya belum disimulasikan offline
-- dianggap selesai agar 7-Day Carnival tetap 100% bisa diklaim.
function M.day7TaskValue(acc, taskType)
    local role = acc.role or {}
    local mods = acc.modules or {}
    local Engine = require("app.offline.OfflineBotEngine")
    if taskType == M.TASK_TYPE_LOGIN then
        return M.accountDay(acc)
    elseif taskType == 100101 then
        return role.level or 1
    elseif taskType == 100102 then
        return math.max(tonumber(role.power) or 0, tonumber(role.max_power) or 0)
    elseif taskType == 70102 then
        return role.recharge_total or 0
    elseif taskType == 70201 then
        return totalRecruit(acc)
    elseif taskType == 20202 then
        local engStar = Engine.getUserProgress(acc, Engine.RANK.STORY_STAR) or 0
        local stageStar = 0
        local diffCfg = cfgModule("story_stage_difficult")
        for sid, st in pairs(mods.stages or {}) do
            if type(st) == "table" and (st.finished == true or (tonumber(st.star) or 0) > 0) then
                if not (diffCfg and cfgGet(diffCfg, tonumber(sid))) then
                    stageStar = stageStar + (tonumber(st.star) or 0)
                end
            end
        end
        return math.max(engStar, stageStar)
    elseif taskType == 20301 then
        local engStar = Engine.getUserProgress(acc, Engine.RANK.ELITE_STAR) or 0
        local eliteStar = 0
        local diffCfg = cfgModule("story_stage_difficult")
        if diffCfg then
            for sid, st in pairs(mods.stages or {}) do
                if type(st) == "table" and (st.finished == true or (tonumber(st.star) or 0) > 0) and cfgGet(diffCfg, tonumber(sid)) then
                    eliteStar = eliteStar + (tonumber(st.star) or 0)
                end
            end
        end
        return math.max(engStar, eliteStar)
    elseif taskType == 60102 then
        local _, towerId = Engine.getUserProgress(acc, Engine.RANK.TOWER)
        local best = tonumber(towerId) or 0
        if type(mods.tower) == "table" then
            best = math.max(best, tonumber(mods.tower.max_layer) or 0)
        end
        if type(mods.collect_god) == "table" then
            for _, maxSid in pairs(mods.collect_god.stages or {}) do
                best = math.max(best, tonumber(maxSid) or 0)
            end
        end
        return best
    elseif taskType == M.TASK_TYPE_ARENA then
        local best = 0
        local ar = mods.arena
        if type(ar) == "table" then
            local mr = tonumber(ar.max_rank) or 0
            if mr > 0 then best = mr end
        end
        local okA, AH = pcall(require, "app.offline.handlers.ArenaAndPvpHandler")
        if okA and AH and AH.getRank then
            local okR, v = pcall(AH.getRank, acc.server_id, acc.uid)
            local liveRank = okR and tonumber(v) or 0
            if liveRank > 0 then
                best = (best > 0) and math.min(best, liveRank) or liveRank
            end
        end
        return (best > 0) and best or 99999
    elseif taskType == 30203 or taskType == 30301 or taskType == 30302 or taskType == 30303 then
        local team = lineup(acc)
        if #team == 0 then
            return 0
        end
        local minLv, maxRank, minRank, rank5 = nil, 0, nil, 0
        for _, h in ipairs(team) do
            minLv = minLv and math.min(minLv, h.level or 1) or (h.level or 1)
            maxRank = math.max(maxRank, h.rank_lv or 0)
            minRank = minRank and math.min(minRank, h.rank_lv or 0) or (h.rank_lv or 0)
            if (h.rank_lv or 0) >= 5 then
                rank5 = rank5 + 1
            end
        end
        if #team < 6 then
            minLv, minRank = 0, 0
        end
        if taskType == 30203 then return minLv end
        if taskType == 30301 then return maxRank end
        if taskType == 30302 then return minRank end
        return rank5
    elseif taskType == 30601 then
        -- Magic study/upgrade count (PLAN 17)
        local mg = mods.magic or {}
        local total = 0
        for _, sp in pairs(mg.spells or {}) do
            if type(sp) == "table" then
                total = total + math.max(tonumber(sp.level) or 1, 1)
            end
        end
        local ast = mods.aim_stats or {}
        return math.max(total, tonumber(ast.magic_total) or 0)
    elseif taskType == 40101 or taskType == 40104 or taskType == 40105 or taskType == 40107 or taskType == 40108 then
        local bluePlus, maxLv, minLv, maxR, minR = equipStats(acc)
        if taskType == 40101 then return bluePlus end
        if taskType == 40104 then return maxLv end
        if taskType == 40105 then return minLv end
        if taskType == 40107 then return maxR end
        return minR
    elseif taskType == 40201 then
        local as = mods.artifact_soul or {}
        local ast = mods.aim_stats or {}
        return math.max(tonumber(ast.spirit_train_total) or 0, tonumber(as.train_total) or 0, tonumber(as.train_today) or 0)
    elseif taskType == 40202 then
        local souls = mods.artifact_soul and mods.artifact_soul.souls or {}
        local cnt = 0
        for _ in pairs(souls) do cnt = cnt + 1 end
        return cnt
    elseif taskType == 60702 then
        local ast = mods.aim_stats or {}
        local ach = mods.achievements and mods.achievements.counters or {}
        return math.max(tonumber(ast.horse_total) or 0, tonumber(ach["60701"]) or 0)
    elseif taskType == 60801 then
        local art = mods.artifact or {}
        local ast = mods.aim_stats or {}
        local dt = mods.daily_tasks and mods.daily_tasks.counters or {}
        return math.max(tonumber(ast.artifact_call_total) or 0, tonumber(art.call_total) or 0, tonumber(art.call_today) or 0, tonumber(dt["60801"]) or 0)
    elseif taskType == 80201 then
        local cnt = 0
        for _, h in ipairs(lineup(acc)) do
            if (tonumber(h.favor_lv) or 0) >= 2 then cnt = cnt + 1 end
        end
        return cnt
    elseif taskType == 80204 then
        local best = 0
        for _, h in pairs(heroList(acc)) do
            best = math.max(best, tonumber(h.favor_lv) or 0)
        end
        return best
    end
    return day7Tasks().maxByType[taskType] or 0   -- otomatis selesai untuk sistem belum offline
end

-- PLAN FIX 19: Push real-time ID_S2C_UpdateSevenDaysInfo bila nilai berubah
function M.syncDay7Types(r, acc, taskTypes, cache)
    if not r or not acc or type(taskTypes) ~= "table" then return end
    if not MessageIDConst.ID_S2C_UpdateSevenDaysInfo then return end
    for _, tt in ipairs(taskTypes) do
        local v = math.max(math.floor(tonumber(M.day7TaskValue(acc, tt)) or 0), 0)
        if not cache or cache[tt] ~= v then
            if cache then cache[tt] = v end
            r:push(MessageIDConst.ID_S2C_UpdateSevenDaysInfo, {task = M.buildDay7Task(acc, tt)}, {silent = true})
        end
    end
end

local function day7TaskReached(acc, cfg)
    local v = M.day7TaskValue(acc, cfg.task_type)
    if cfg.task_type == M.TASK_TYPE_ARENA then
        return v <= (cfg.task_value_1 or 0)
    elseif cfg.task_type == M.TASK_TYPE_LOGIN then
        return true
    end
    return v >= (cfg.task_value_1 or 0)
end

local function day7Window(acc)
    local day = M.accountDay(acc)
    return day, 1, 7, 8
end

function M.buildDay7Task(acc, taskType)
    local s = M.state(acc)
    local claimed = {}
    for _, c in ipairs(day7Tasks().list) do
        if c.task_type == taskType and s.day7.claimed[tostring(c.id)] then
            table.insert(claimed, c.id)
        end
    end
    table.sort(claimed)
    local v = M.day7TaskValue(acc, taskType)
    return {task_type = taskType, task_value = math.max(math.floor(v), 0), task_rewards = claimed}
end

function M.buildDay7(acc)
    local s = M.state(acc)
    local types, seen = {}, {}
    for _, c in ipairs(day7Tasks().list) do
        if not seen[c.task_type] then
            seen[c.task_type] = true
            table.insert(types, c.task_type)
        end
    end
    table.sort(types)
    local tasks = {}
    for _, t in ipairs(types) do
        table.insert(tasks, M.buildDay7Task(acc, t))
    end
    local shopIds = {}
    for id, n in pairs(s.day7.shop) do
        for _ = 1, tonumber(n) or 0 do
            table.insert(shopIds, tonumber(id))
        end
    end
    table.sort(shopIds)
    local day, startDay, endDay, rewardDay = day7Window(acc)
    return {ret = RET().RET_OK, tasks = tasks, shop_ids = shopIds, start_time = startDay, end_time = endDay,
            reward_time = rewardDay, current_day = day}
end

local function currentAcc(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR})
    end
    return acc
end

local function onGetSevenDaysData(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildDay7(acc))
    end
end

local function onSevenDaysReward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local taskId = tonumber(msg.id) or 0
    local cfg = cfgGet(cfgModule("seven_days_task"), taskId)
    local s = M.state(acc)
    local day, _, _, rewardDay = day7Window(acc)
    if not cfg or cfg.day > day or day > rewardDay or s.day7.claimed[tostring(taskId)] or not day7TaskReached(acc, cfg) then
        r:reply(id, {ret = RET().RET_ERROR, id = taskId})
        return
    end
    local awards = rewardsOf(cfg, "type_%d", "value_%d", "size_%d", 4)
    local idx = tonumber(msg.reward_index) or 0
    if idx > 0 and awards[idx] and field(cfg, "reward_type", 1) == 2 then
        awards = {awards[idx]}
    end
    s.day7.claimed[tostring(taskId)] = true
    grant(r, acc, awards)
    r:push(MessageIDConst.ID_S2C_UpdateSevenDaysInfo, {task = M.buildDay7Task(acc, cfg.task_type)})
    r:reply(id, {ret = RET().RET_OK, id = taskId, awards = awards})
    save(acc)
end

local function onSevenDaysShop(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local gid = tonumber(msg.id) or 0
    local cfg = cfgGet(cfgModule("seven_days_discount"), gid)
    local s = M.state(acc)
    local day, _, endDay = day7Window(acc)
    local bought = tonumber(s.day7.shop[tostring(gid)]) or 0
    local limit = tonumber(field(cfg, "buy_num", 1)) or 1
    local price = tonumber(field(cfg, "gold_price", 0)) or 0
    if not cfg or cfg.day > day or day > endDay or bought >= math.max(limit, 1)
       or Inv.getCurrency(acc, Inv.RES_JADE) < price then
        r:reply(id, {ret = RET().RET_ERROR, id = gid})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, price)
    local awards = rewardsOf(cfg, "type_%d", "value_%d", "size_%d", 4)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    s.day7.shop[tostring(gid)] = bought + 1
    r:reply(id, {ret = RET().RET_OK, id = gid, awards = awards})
    save(acc)
end

-- =============================================================================
-- 7-Day Sign (seven_days_sign, bitmask hari terklaim)
-- =============================================================================
local function sign7Rows(group)
    local list = {}
    for _, c in ipairs(rows("seven_days_sign")) do
        if (c.group or 1) == group then
            table.insert(list, c)
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

local function bitOn(mask, day)
    day = tonumber(day) or 0
    if day < 1 then
        return false
    end
    local p = 2 ^ (day - 1)
    return math.floor((tonumber(mask) or 0) / p) % 2 == 1
end

local function getSevenDaysShowHero(group)
    local paramKey = (group == 3 and "seven_days_showhero_new_3")
        or (group == 2 and "seven_days_showhero_new")
        or "seven_days_showhero"
    local paramIdx = (group == 3 and 350) or (group == 2 and 349) or 347
    local ok, Parameter = pcall(require, "app.config.parameter")
    if ok and Parameter then
        local row = (Parameter.get and Parameter.get(paramKey))
            or (Parameter.indexOf and Parameter.indexOf(paramIdx))
        if row and type(row.content) == "string" and row.content ~= "" then
            return row.content
        end
    end
    return (group == 3 and "1602|2602|3601|4601")
        or (group == 2 and "1509|2509|3509|4509")
        or "4502|2502|1502|3502"
end

function M.buildSign7Notify(acc)
    local s = M.state(acc)
    local grp = tonumber(s.sign7.group) or 1
    return {
        id = math.floor(tonumber(s.sign7.mask) or 0),
        time = now(acc),
        group = grp,
        show_hero = getSevenDaysShowHero(grp),
    }
end

local function onSevenDaysSign(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local day = tonumber(msg.id or msg.day) or 0
    local s = M.state(acc)
    local grp = tonumber(s.sign7.group) or 1
    local list = sign7Rows(grp)
    local cfg = list[day]
    if not cfg or day < 1 or day > M.accountDay(acc) or bitOn(s.sign7.mask or 0, day) then
        r:reply(id, {ret = RET().RET_ERROR, id = day})
        return
    end
    s.sign7.mask = (tonumber(s.sign7.mask) or 0) + (2 ^ (day - 1))
    local awards = grant(r, acc, rewardsOf(cfg, "type_%d", "value_%d", "size_%d", 4))
    r:reply(id, {ret = RET().RET_OK, id = day, awards = awards, time = now(acc)})
    save(acc)
end

-- =============================================================================
-- Monthly Sign-in (sign_in_reward: group x day, akumulatif per bulan)
-- =============================================================================
local function signGroups()
    local n = 0
    for _, c in ipairs(rows("sign_in_reward")) do
        n = math.max(n, c.group or 1)
    end
    return math.max(n, 1)
end

local function monthInfo(acc)
    local t = os.date("*t", now(acc))
    local key = t.year * 100 + t.month
    local nextMonth = os.time({year = t.year + (t.month == 12 and 1 or 0), month = t.month % 12 + 1, day = 1, hour = 12})
    local days = os.date("*t", nextMonth - 86400).day
    return key, t.day, days, ((t.year * 12 + t.month - 1) % signGroups()) + 1
end

local function checkinState(acc)
    local s = M.state(acc)
    local key, _, days, group = monthInfo(acc)
    local sDay = serverDay(acc)
    if s.checkin.key ~= key or not s.checkin.v2 or s.checkin.count == nil then
        local oldCount = (s.checkin.key == key) and (tonumber(s.checkin.count) or 0) or 0
        if oldCount < 0 or oldCount > sDay then
            oldCount = 0
        end
        local migratedDays = {}
        for i = 1, oldCount do
            migratedDays[tostring(i)] = true
        end
        s.checkin = {
            key = key,
            days = migratedDays,
            count = oldCount,
            group = group,
            last_server_day = (oldCount > 0) and (tonumber(s.checkin.last_server_day) or sDay) or 0,
            v2 = true,
        }
    end
    s.checkin.group = s.checkin.group or group
    s.checkin.days = s.checkin.days or {}
    return s.checkin, sDay, days
end

local function signReward(acc, group, day)
    local cfg = cfgGet(cfgModule("sign_in_reward"), group, day)
    if not cfg then
        return {}
    end
    local t, v, s = field(cfg, "type", 0), field(cfg, "value", 0), field(cfg, "size", 0)
    if (t or 0) > 0 and (s or 0) > 0 then
        local size = s
        local vipReq = tonumber(field(cfg, "vip", 0) or field(cfg, "vip_double", 0)) or 0
        local vipLv = tonumber(acc and acc.role and acc.role.vip_level) or 0
        local mult = tonumber(field(cfg, "double", 1)) or 1
        if vipReq > 0 and vipLv >= vipReq and mult > 1 then
            size = size * mult
        end
        return {{type = t, value = v, size = size}}, vipReq
    end
    return {}
end

function M.buildCheckin(acc)
    local c, sDay, days = checkinState(acc)
    local count = tonumber(c.count) or 0
    local signedToday = (c.last_server_day == sDay)
    local states = {}
    for d = 1, days do
        if d <= count or c.days[tostring(d)] then
            states[d] = 3 -- CHECKIN_STATE_PASS_TIME (sudah diklaim)
        elseif d == (count + 1) and not signedToday then
            states[d] = 1 -- CHECKIN_STATE_RIGHT_TIME (bisa diklaim hari ini)
        else
            states[d] = 0 -- CHECKIN_STATE_WRONG_TIME (hari berikutnya)
        end
    end
    return {
        ret = RET().RET_OK,
        checkin_count = count,
        checkin_group = c.group or 1,
        checkin_day = states,
        sign_achieve = {},
    }
end

local function onGetActCheckin(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildCheckin(acc))
    end
end

local function doCheckin(r, id, acc, day, cost, isReCheckin)
    local c, sDay, days = checkinState(acc)
    if day < 1 or day > days or c.days[tostring(day)] or (not isReCheckin and c.last_server_day == sDay) then
        r:reply(id, {ret = RET().RET_ERROR, day = math.max(day - 1, 0)})
        return
    end
    if cost > 0 and Inv.getCurrency(acc, Inv.RES_JADE) < cost then
        r:reply(id, {ret = RET().RET_ERROR, day = day - 1})
        return
    end
    if cost > 0 then
        local op = Inv.newOp(acc)
        Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, cost)
        Inv.flush(r, op)
    end
    c.days[tostring(day)] = true
    c.count = math.max((tonumber(c.count) or 0) + 1, day)
    if not isReCheckin then
        c.last_server_day = sDay
    end
    local awards = grant(r, acc, (signReward(acc, c.group or 1, day)))
    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
    if okDE and DE and DE.notifyProgress then
        pcall(DE.notifyProgress, r, acc, 10202, 1)
    end
    r:reply(id, {ret = RET().RET_OK, day = day - 1, reward = awards})
    save(acc)
end

local function onActCheckin(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        local c = checkinState(acc)
        local nextDay = (tonumber(c.count) or 0) + 1
        doCheckin(r, id, acc, nextDay, 0, false)
    end
end

local function onActReCheckin(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        local c, _, days = checkinState(acc)
        local day = (tonumber(msg.day) or 0) + 1   -- server 0-based
        if day < 1 or day > days or c.days[tostring(day)] then
            r:reply(id, {ret = RET().RET_ERROR, day = math.max(day - 1, 0)})
            return
        end
        doCheckin(r, id, acc, day, M.RECHECKIN_JADE, true)
    end
end

-- =============================================================================
-- First Recharge (first_pay) & Accumulate Pay (accumulate_pay)
-- =============================================================================
local function rechargeState(acc)
    local okR, RH = pcall(require, "app.offline.handlers.RechargeHandler")
    if okR and RH and RH.state then
        return RH.state(acc)
    end
    acc.modules.recharge = acc.modules.recharge or {total_rmb = 0}
    return acc.modules.recharge
end

local function totalRmb(acc)
    return math.max(tonumber(acc.role and acc.role.recharge_total) or 0, tonumber(rechargeState(acc).total_rmb) or 0)
end
M.totalRmb = totalRmb

local function firstPayDay(acc)
    local first = rechargeState(acc).first_time
    if not first then
        return 0
    end
    return math.max(math.floor((dayStart(now(acc)) - dayStart(first)) / 86400 + 0.5) + 1, 1)
end

local function firstPayRows()
    local list = {}
    for _, c in ipairs(rows("first_pay")) do
        if (c.team or 1) == M.FIRST_PAY_TEAM then
            table.insert(list, c)
        end
    end
    return list
end

function M.buildFirstRecharge(acc)
    local s = M.state(acc)
    local charge = totalRmb(acc)
    local day = firstPayDay(acc)
    local groups = {}
    for _, c in ipairs(firstPayRows()) do
        local achieve = charge >= (c.charge or 0) and day >= (c.day or 1)
        table.insert(groups, {id = c.id, is_achieve = achieve, is_award = s.first_pay[tostring(c.id)] ~= nil})
    end
    return {ret = RET().RET_OK, groups = groups, day = math.max(day, 1), charge_num = charge, team = M.FIRST_PAY_TEAM}
end

function M.buildAccumulate(acc)
    local s = M.state(acc)
    return {ret = RET().RET_OK, record = intMapList(s.first_pay), accumu_record = intMapList(s.accum)}
end

local function onGetFirstRechargeAward(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildFirstRecharge(acc))
    end
end

local function onActGetRechargeAward(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildAccumulate(acc))
    end
end

local function onActRechargeAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local s = M.state(acc)
    local types = tonumber(msg.types) or 0
    local rec = tonumber(msg.record) or 0
    local charge = totalRmb(acc)
    if types == 1 then
        local cfg = cfgGet(cfgModule("accumulate_pay"), rec)
        if not cfg or s.accum[tostring(rec)] or charge < (field(cfg, "RMB", 0) or 0) then
            r:reply(id, {ret = RET().RET_ERROR, types = types})
            return
        end
        s.accum[tostring(rec)] = now(acc)
        local awards = grant(r, acc, rewardsOf(cfg, "type_%d", "value_%d", "size_%d", 6))
        for _, a in ipairs(awards) do
            a.is_big_award = 0
        end
        r:reply(id, {ret = RET().RET_OK, record = intMapList(s.accum), rewrad = awards, types = 1})
    else
        local cfg = cfgGet(cfgModule("first_pay"), rec)
        local day = firstPayDay(acc)
        if not cfg or s.first_pay[tostring(rec)] or charge < (cfg.charge or 0) or day < (cfg.day or 1) then
            r:reply(id, {ret = RET().RET_ERROR, types = types})
            return
        end
        s.first_pay[tostring(rec)] = now(acc)
        local awards = grant(r, acc, rewardsOf(cfg, "type_%d", "value_%d", "size_%d", 4))
        r:reply(id, {ret = RET().RET_OK, record = intMapList(s.first_pay), rewrad = awards, types = 0})
        r:push(MessageIDConst.ID_S2C_GetFirstRechargeAward, M.buildFirstRecharge(acc))
    end
    save(acc)
end

-- =============================================================================
-- Growth Fund (act_fund: fund_type 1 = level fund per group, 2 = welfare jumlah pembeli)
-- =============================================================================
local function fundGroupByPay(payId)
    for _, g in ipairs(rows("act_fund_group")) do
        if g.pay_type == 99 and g.pay_value == payId then
            return g
        end
    end
    return nil
end

-- jumlah pembeli se-server: akun User yang membeli + simulasi pembeli bot (naik per Server Day)
function M.fundBuyerCount(sid)
    local n = 0
    for _, a in pairs(G_OfflineDB:getAccounts(sid)) do
        local f = a.modules and a.modules.activity and a.modules.activity.fund
        if f and f.groups and next(f.groups) then
            n = n + 1
        end
    end
    local bots = G_OfflineDB:getBotCount(sid)
    local day = math.min(G_OfflineDB:getServerDay(sid), 30)
    return n + math.floor(bots * 0.012 * day)
end

function M.buildFund(acc)
    local s = M.state(acc)
    return {ret = RET().RET_OK, fund_num = M.fundBuyerCount(acc.server_id), group = idList(s.fund.groups),
            ids = idList(s.fund.claimed)}
end

local function onGetActFund(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildFund(acc))
    end
end

local function onActFund(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local fid = tonumber(msg.id) or 0
    local cfg = cfgGet(cfgModule("act_fund"), fid)
    local s = M.state(acc)
    local ok = cfg ~= nil and not s.fund.claimed[tostring(fid)]
    if ok and cfg.fund_type == 1 then
        ok = s.fund.groups[tostring(cfg.group)] ~= nil and (acc.role.level or 1) >= (cfg.fund_value or 0)
    elseif ok and cfg.fund_type == 2 then
        ok = M.fundBuyerCount(acc.server_id) >= (cfg.fund_value or 0)
    end
    if not ok then
        r:reply(id, {ret = RET().RET_ERROR, id = fid})
        return
    end
    s.fund.claimed[tostring(fid)] = true
    grant(r, acc, {{type = cfg.reward_type, value = cfg.reward_value, size = cfg.reward_size}})
    r:reply(id, {ret = RET().RET_OK, id = fid})
    save(acc)
end

local function onBuyFund(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local group = tonumber(msg.group) or 0
    local s = M.state(acc)
    if not s.fund.groups[tostring(group)] then
        local g = cfgGet(cfgModule("act_fund_group"), group)
        local payCfg = g and cfgGet(cfgModule("pay"), g.pay_value)
        local okR, RH = pcall(require, "app.offline.handlers.RechargeHandler")
        if payCfg and okR and RH then
            RH.confirmPay(payCfg, r)   -- FREEPAY / Voucher -> purchase -> M.onRecharge menandai grup
        end
    end
    local bought = s.fund.groups[tostring(group)] ~= nil
    r:reply(id, {ret = bought and RET().RET_OK or RET().RET_ERROR, group = group})
    if bought then
        r:push(MessageIDConst.ID_S2C_GetActFund, M.buildFund(acc))
    end
end

-- =============================================================================
-- Level Gift (act_level_welfare: type 1 gratis, lainnya berbayar 48 jam)
-- =============================================================================
local function levelRows()
    return rows("act_level_welfare")
end

local function levelRewards(cfg)
    return rewardsOf(cfg, "type%d", "value%d", "size%d", 4)
end

function M.buildLevelWelfare(acc)
    local s = M.state(acc).level_gift
    local lv = acc.role.level or 1
    local t = now(acc)
    local welfares = {}
    for _, c in ipairs(levelRows()) do
        if (c.type or 0) ~= 1 and lv >= (c.level or 0) then
            local key = tostring(c.id)
            if not s.unlock[key] then
                s.unlock[key] = t
            end
            local expire = s.unlock[key] + (c.time_limit or 48) * 3600
            if expire > t or s.bought[key] then
                table.insert(welfares, {id = c.id, expire_tm = expire, has_sell_out = s.bought[key] == true})
            end
        end
    end
    return {ret = RET().RET_OK, welfares = welfares, ids = idList(s.claimed)}
end

function M.pushLevelWelfare(r, acc, opts)
    if r and acc and MessageIDConst.ID_S2C_GetActLevelWelfareInfo then
        r:push(MessageIDConst.ID_S2C_GetActLevelWelfareInfo, M.buildLevelWelfare(acc), opts)
    end
end

local function onGetActLevelWelfareInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildLevelWelfare(acc))
        save(acc)
    end
end

local function onGetActLevelWelfareAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local gid = tonumber(msg.id) or 0
    local cfg = cfgGet(cfgModule("act_level_welfare"), gid)
    local s = M.state(acc).level_gift
    if not cfg or (cfg.type or 0) ~= 1 or (acc.role.level or 1) < (cfg.level or 0) or s.claimed[tostring(gid)] then
        M.pushLevelWelfare(r, acc)
        r:reply(id, {ret = RET().RET_ERROR, id = gid})
        return
    end
    s.claimed[tostring(gid)] = true
    local awards = grant(r, acc, levelRewards(cfg))
    r:reply(id, {ret = RET().RET_OK, id = gid, awards = awards})
    M.pushLevelWelfare(r, acc)
    save(acc)
end

-- =============================================================================
-- Benefit -> 10X Setiap Hari (ID_C2S_GainDailyLotteryEa = 37903 & ID_C2S_GainDailyGiftKey = 37901)
-- =============================================================================
local function dailyGiftKeyAwards()
    local okConst, GConst = pcall(require, "app.const.GainDailyGiftKeyConst")
    local itemId = (okConst and GConst and tonumber(GConst.GAIN_DAILY_GIFT_ITEM_ID)) or 7
    local itemNum = (okConst and GConst and tonumber(GConst.GAIN_DAILY_GIFT_NUM)) or 10
    return {{type = Inv.TYPE_ITEM, value = itemId, size = itemNum}}
end

local function onGainDailyLotteryEa(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local s = M.state(acc)
    local d = serverDay(acc)
    acc.role = acc.role or {}
    if (tonumber(acc.role.ea_daily_lot) or 0) > 0 and s.ea_lot_day == d then
        r:reply(id, {ret = RET().RET_ERROR, id = tonumber(acc.role.ea_daily_lot) or 1, award = {}})
        return
    end
    local signId = ((d - 1) % 7) + 1
    local awards = grant(r, acc, dailyGiftKeyAwards())
    acc.role.ea_daily_lot = signId
    s.ea_lot_day = d
    local okL, LH = pcall(require, "app.offline.handlers.LoginHandler")
    if okL and LH and LH.buildUser then
        r:push(MessageIDConst.ID_S2C_GetUser, {user = LH.buildUser(acc)})
    end
    r:reply(id, {
        ret = RET().RET_OK,
        id = signId,
        award = awards,
    })
    save(acc)
end

local function onGainDailyGiftKey(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local s = M.state(acc)
    local d = serverDay(acc)
    acc.role = acc.role or {}
    if (tonumber(acc.role.daily_gift_key) or 0) > 0 and s.ea_lot_day == d then
        r:reply(id, {ret = RET().RET_ERROR, award = {}})
        return
    end
    local awards = grant(r, acc, dailyGiftKeyAwards())
    acc.role.daily_gift_key = 1
    s.ea_lot_day = d
    r:reply(id, {
        ret = RET().RET_OK,
        award = awards,
    })
    save(acc)
end

-- =============================================================================
-- Open Act (openAct_gachaBack 3, openAct_dailypay 4, openAct_dayspay 5)
-- =============================================================================
local function todayRmb(acc)
    local d = rechargeState(acc).daily
    if type(d) == "table" and d.day == serverDay(acc) then
        return tonumber(d.rmb) or 0
    end
    return 0
end
M.todayRmb = todayRmb

function M.buildOpenAct(acc)
    local o = M.state(acc).open_act
    return {ret = RET().RET_OK, data = {gaChaNum = totalRecruit(acc), lastTimes = {},
            gaCha = idList(o.gacha), dailyPay = idList(o.dailyPay), daysPay = idList(o.daysPay)}}
end

local function onGetOpenActInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildOpenAct(acc))
    end
end

local function onGetOpenActAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local actId = tonumber(msg.actID) or 0
    local idx = tonumber(msg.idx) or 0
    local o = M.state(acc).open_act
    local cfg, map, ok
    if actId == 3 then
        cfg, map = cfgGet(cfgModule("openAct_gachaBack"), idx), o.gacha
        ok = cfg and totalRecruit(acc) >= (field(cfg, "num", 0) or 0)
    elseif actId == 4 then
        cfg, map = cfgGet(cfgModule("openAct_dailypay"), idx), o.dailyPay
        ok = cfg and (cfg.day or 0) == serverDay(acc) and todayRmb(acc) >= (field(cfg, "RMB", 0) or 0)
    elseif actId == 5 then
        cfg, map = cfgGet(cfgModule("openAct_dayspay"), idx), o.daysPay
        ok = cfg and totalRmb(acc) >= (field(cfg, "RMB", 0) or 0)
    end
    if not ok or map[tostring(idx)] then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    map[tostring(idx)] = true
    local awards = grant(r, acc, rewardsOf(cfg, "type_%d", "value_%d", "size_%d", 4))
    r:reply(id, {ret = RET().RET_OK, awards = awards})
    r:push(MessageIDConst.ID_S2C_GetOpenActInfo, M.buildOpenAct(acc))
    save(acc)
end

-- =============================================================================
-- Event terbatas: DrawActiveInfo rotasi mingguan
-- =============================================================================
function M.buildCustomActivity(acc)
    local sid = acc and acc.server_id or 1
    local lv = tonumber(acc and acc.role and acc.role.level) or 1
    local isDev = G_OfflineDB and G_OfflineDB:isDevServer(sid)
    local forcedMap = G_OfflineDB and G_OfflineDB.getSetting and G_OfflineDB:getSetting("forced_events")
    local hasForced = (type(forcedMap) == "table" and next(forcedMap) ~= nil)
        or (Sched().getForcedEvent and Sched().getForcedEvent(sid) ~= nil)
    local draw = {}
    if isDev or lv >= 15 or hasForced then
        draw = Sched().getDrawActives(sid)
    end
    return {ret = RET().RET_OK, activity = {}, quest = {}, user_quest = {},
            drawActive = draw}
end

local function onGetCustomActivityInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildCustomActivity(acc))
    end
end

-- =============================================================================
-- Banner Emas Nezha (ActNezha*) -> GachaHandler.drawBanner(acc, op, "golden", n, {top_id})
-- =============================================================================
local function nezhaConfigHeroId(acc, banner)
    local s = M.state(acc).nezha
    local cfgMod = cfgModule("gacha_hero_config")
    local function hasConfig(hid)
        hid = tonumber(hid) or 0
        if hid <= 0 or not cfgMod then
            return false
        end
        for i = 1, cfgMod.length() do
            local row = cfgMod.indexOf(i)
            if tonumber(field(row, "hero", 0)) == hid then
                return true
            end
        end
        return false
    end
    if hasConfig(s.hero_id) then
        return tonumber(s.hero_id)
    end
    if banner and hasConfig(banner.base_id) then
        return tonumber(banner.base_id)
    end
    return 1603
end

local function nezhaRoomRows(heroId)
    local all = rows("gacha_hero_boss_room")
    local list = {}
    for _, row in ipairs(all) do
        if tonumber(field(row, "hero_id", 0)) == heroId then
            table.insert(list, row)
        end
    end
    if #list == 0 then
        for _, row in ipairs(all) do
            if tonumber(field(row, "hero_id", 0)) == 1603 then
                table.insert(list, row)
            end
        end
    end
    table.sort(list, function(a, b)
        return (tonumber(field(a, "id", 0)) or 0) < (tonumber(field(b, "id", 0)) or 0)
    end)
    return list
end

local function nezhaState(acc, banner)
    local s = M.state(acc).nezha
    local cycleNo = Sched().getCycle(acc.server_id)
    if s.cycle ~= cycleNo then
        s.cycle, s.pray, s.pray_rewards = cycleNo, 0, {}
        s.reward_storys = {}
        s.win_room_id = 0
        s.guild_progress = 3
        s.guild_rewards = {}
        s.guild_records = {}
        s.drop_data = {}
        s.get_gift_count = 0
        s.rock_records = {get = {}, cost = {}}
        s.guild_gifts = nil
        s.my_gifts = nil
        s.next_gift_id = 1001
    end
    local d = serverDay(acc)
    if s.day ~= d then
        s.day, s.day_count, s.free_used, s.free_count, s.last_free_ts, s.reward_time = d, 0, false, 0, 0, 0
    end
    s.pray_rewards = s.pray_rewards or {}
    s.guild_rewards = s.guild_rewards or {}
    s.guild_records = s.guild_records or {}
    s.drop_data = s.drop_data or {}
    s.reward_storys = s.reward_storys or {}
    s.reward_time = tonumber(s.reward_time) or 0
    s.guild_progress = tonumber(s.guild_progress) or 3
    s.get_gift_count = tonumber(s.get_gift_count) or 0
    s.last_free_ts = tonumber(s.last_free_ts) or 0
    s.free_count = tonumber(s.free_count) or (s.free_used and 1 or 0)
    s.rock_records = s.rock_records or {get = {}, cost = {}}
    s.rock_records.get = s.rock_records.get or {}
    s.rock_records.cost = s.rock_records.cost or {}
    s.next_gift_id = tonumber(s.next_gift_id) or 1001
    return s
end

local function buildNezhaDropData(s)
    local out = {}
    for k, cnt in pairs(s.drop_data or {}) do
        local fid = tonumber(k) or 0
        local c = tonumber(cnt) or 0
        if fid > 0 and c > 0 then
            table.insert(out, {fragment_id = fid, count = c})
        end
    end
    table.sort(out, function(a, b) return a.fragment_id < b.fragment_id end)
    return out
end

local function buildNezhaGuildRecords(s)
    local out = {}
    for k, cnt in pairs(s.guild_records or {}) do
        local aid = tonumber(k) or 0
        local c = tonumber(cnt) or 0
        if aid > 0 and c > 0 then
            table.insert(out, {id = aid, cnt = c})
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

local function ensureNezhaGifts(acc, s)
    local role = acc.role or {}
    local myName = (acc.name and acc.name ~= "") and acc.name or ("Slot #" .. tostring(acc.slot or 1))
    if type(s.guild_gifts) ~= "table" then
        s.guild_gifts = {}
        local okE, Engine = pcall(require, "app.offline.OfflineBotEngine")
        local bots = (okE and Engine and Engine.getTopBots) and (Engine.getTopBots(acc.server_id, 3) or {}) or {}
        if #bots == 0 then
            bots = {
                {uid = 900001, name = "SunWukong", officer_level = 4},
                {uid = 900002, name = "YangJian", officer_level = 3},
            }
        end
        for idx, b in ipairs(bots) do
            if idx <= 3 then
                local gid = s.next_gift_id
                s.next_gift_id = gid + 1
                table.insert(s.guild_gifts, {
                    uid = tonumber(b.uid) or (900000 + idx),
                    user_name = tostring(b.name or ("SekteBot" .. idx)),
                    target_user_name = myName,
                    state = 1,
                    gift_id = gid,
                    officer_level = tonumber(b.officer_level) or 2,
                    awd_type = Inv.TYPE_RESOURCE,
                    awd_value = 38,
                    awd_size = 10,
                    target_uid = acc.uid,
                })
            end
        end
    end
    if type(s.my_gifts) ~= "table" then
        s.my_gifts = {}
        local gid = s.next_gift_id
        s.next_gift_id = gid + 1
        table.insert(s.my_gifts, {
            uid = acc.uid,
            user_name = myName,
            target_user_name = "",
            state = 0,
            gift_id = gid,
            officer_level = tonumber(role.officer_level) or 0,
            awd_type = Inv.TYPE_RESOURCE,
            awd_value = 38,
            awd_size = 10,
            target_uid = 0,
        })
    end
end

function M.buildNezhaUser(acc, s)
    local srvName = require("app.offline.OfflineDB").getServerName(acc.server_id)
    -- PLAN FIX 24: last_free_time = timestamp terakhir kali gacha gratis dipakai (0 jika belum dipakai hari ini)
    local lastFreeTs = tonumber(s.last_free_ts) or 0
    return {
        uid = acc.uid,
        pray_count = s.pray or 0,
        free_count = tonumber(s.free_count) or (s.free_used and 1 or 0),
        last_pray_time = s.last or 0,
        day_count = s.day_count or 0,
        server_name = srvName,
        reward_storys = s.reward_storys or {},
        reward_time = s.reward_time or 0,
        last_free_time = lastFreeTs,
        pray_rewards = s.pray_rewards or {},
        guild_rewards = s.guild_rewards or {},
        drop_data = buildNezhaDropData(s),
        get_gift_count = tonumber(s.get_gift_count) or 0,
    }
end

local function onActNezhaEnter(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local banner = Sched().getMainBanner(acc.server_id)
    if not banner then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local s = nezhaState(acc, banner)
    local t = now(acc)
    local heroId = tonumber(s.hero_id) or banner.base_id
    r:reply(id, {
        ret = RET().RET_OK,
        acd_data = {
            act_id = 4,
            start_time = banner.start_time,
            end_time = banner.end_time,
            act_state = 1,
            left_time = math.max(banner.end_time - t, 0),
        },
        user_info = M.buildNezhaUser(acc, s),
        reborn_start_time = banner.start_time,
        hero_id = heroId,
        progress = tonumber(s.guild_progress) or 0,
        default_hero_id = banner.base_id,
        records = buildNezhaGuildRecords(s),
    })
end

local function onActNezhaGacha(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local banner = Sched().getMainBanner(acc.server_id)
    local n = math.max(math.min(tonumber(msg.pray_count) or 1, 10), 1)
    local ptype = tonumber(msg.pray_type) or 3
    if not banner then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local s = nezhaState(acc, banner)
    local t = now(acc)
    local op = Inv.newOp(acc)
    if ptype == 1 then
        if s.free_used or (tonumber(s.free_count) or 0) >= 1 then
            r:reply(id, {ret = RET().RET_ERROR})
            return
        end
        n = 1
        s.free_used = true
        s.free_count = (tonumber(s.free_count) or 0) + 1
        s.last_free_ts = t
    elseif ptype == 2 then
        local bellItem = 7006
        if Inv.getItem(acc, bellItem) >= n then
            Inv.cost(acc, op, Inv.TYPE_ITEM, bellItem, n)
        elseif Inv.getItem(acc, M.NEZHA_ITEM) >= n then
            Inv.cost(acc, op, Inv.TYPE_ITEM, M.NEZHA_ITEM, n)
        else
            r:reply(id, {ret = RET().RET_ITEM_NOT_ENOUGH or RET().RET_ERROR})
            return
        end
    else
        local price = (n >= 10) and M.NEZHA_JADE_TEN or (M.NEZHA_JADE_ONE * n)
        if Inv.getCurrency(acc, Inv.RES_JADE) < price then
            r:reply(id, {ret = RET().RET_ERROR})
            return
        end
        Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, price)
    end
    local GH = require("app.offline.handlers.GachaHandler")
    local topHeroId = tonumber(s.hero_id) or banner.base_id
    local awards = GH.drawBanner(acc, op, banner.banner or "golden", n, {top_id = topHeroId}) or {}
    -- Beri koin Harmoni (RES_HONGMENG = 38) sebesar gacha_points (10) per tarikan untuk Tab Tukar Shop 66
    Inv.add(acc, op, Inv.TYPE_RESOURCE, 38, 10 * n)
    -- Update progres fragmen drop_data & deteksi hero baru
    local heroMod = cfgModule("hero")
    local gotHero = false
    for _, a in ipairs(awards) do
        if a.type == Inv.TYPE_FRAGMENT and (tonumber(a.value) or 0) > 0 then
            local fk = tostring(a.value)
            s.drop_data[fk] = (tonumber(s.drop_data[fk]) or 0) + (tonumber(a.size) or 1)
        elseif a.type == Inv.TYPE_HERO and (tonumber(a.value) or 0) > 0 then
            gotHero = true
            local hc = cfgGet(heroMod, a.value)
            local fid = hc and tonumber(field(hc, "fragment_id", 0)) or 0
            if fid > 0 then
                local fk = tostring(fid)
                s.drop_data[fk] = (tonumber(s.drop_data[fk]) or 0) + 120
            end
        end
    end
    local prevPray = tonumber(s.pray) or 0
    s.pray = prevPray + n
    s.day_count = (tonumber(s.day_count) or 0) + n
    s.guild_progress = (tonumber(s.guild_progress) or 0) + n
    s.last = t
    -- Setiap kelipatan 10 tarikan, tambahkan 1 kado Harmoni sekte siap kirim
    if math.floor(s.pray / 10) > math.floor(prevPray / 10) then
        ensureNezhaGifts(acc, s)
        local gid = s.next_gift_id
        s.next_gift_id = gid + 1
        local myName = (acc.name and acc.name ~= "") and acc.name or ("Slot #" .. tostring(acc.slot or 1))
        table.insert(s.my_gifts, {
            uid = acc.uid,
            user_name = myName,
            target_user_name = "",
            state = 0,
            gift_id = gid,
            officer_level = tonumber(acc.role and acc.role.officer_level) or 0,
            awd_type = Inv.TYPE_RESOURCE,
            awd_value = 38,
            awd_size = 10,
            target_uid = 0,
        })
    end
    Inv.flush(r, op)
    for _, a in ipairs(awards) do
        local color = GH.heroColor(a.value)
        if color >= 6 and GH.buildRareNotice then
            local okN, notice = pcall(GH.buildRareNotice, acc, a.value, color, false)
            if okN and notice then
                r:push(MessageIDConst.ID_S2C_RollNotice, notice)
            end
        end
    end
    -- Day7 / Daily Quest recruit counter (Batch 6 daily_stats)
    acc.modules.daily_stats = acc.modules.daily_stats or {}
    acc.modules.daily_stats.recruit_gold = (tonumber(acc.modules.daily_stats.recruit_gold) or 0) + n
    if gotHero then
        local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
        if okH and HT and HT.syncPower then
            pcall(HT.syncPower, r, acc)
        end
    end
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then
        pcall(PS.sync, r, acc, {"gacha", "hero"})
    end
    r:reply(id, {
        ret = RET().RET_OK,
        user_info = M.buildNezhaUser(acc, s),
        awards = awards,
        progress = tonumber(s.guild_progress) or 0,
        gift_hero_id = 0,
    })
    save(acc)
end

local function onActNezhaLeave(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    r:reply(id, {ret = RET().RET_OK, uid = acc and acc.uid or 0})
end

-- =============================================================================
-- Mini-Game Arcade: hadiah Voucher Top-Up ($) + Jade
-- =============================================================================
M.MINIGAMES = {
    fishing = "Memancing", td = "Tower Defense", bone3Hit = "Bone 3-Hit", monopoly = "Monopoli",
    nineGridChess = "Catur Sembilan Kotak", westLakeChess = "Catur Danau Barat", pushBox = "Sokoban",
    liarBar = "Liar's Bar", gamePeach = "Panen Persik", gameShoot = "Menembak", soulcardVoyage = "Balap Perahu",
}

-- game aktif bila event-nya sedang berputar minggu ini / DEV-31 / dipanggil Gift Code (force)
function M.isMiniGameActive(acc, game)
    if G_OfflineDB:isDevServer(acc.server_id) then
        return true
    end
    for _, e in ipairs(Sched().getActiveByKind(acc.server_id, "minigame")) do
        if e.game == game then
            return true
        end
    end
    return false
end

-- return awards, voucher, sisaMainBerhadiah | nil, alasan
function M.playMiniGame(r, acc, game, score, opts)
    opts = opts or {}
    if not M.MINIGAMES[game] then
        return nil, "unknown"
    end
    if not opts.force and not M.isMiniGameActive(acc, game) then
        return nil, "inactive"
    end
    local mg = M.state(acc).minigame
    local d = serverDay(acc)
    if mg.day ~= d then
        mg.day, mg.plays = d, {}
    end
    local played = tonumber(mg.plays[game]) or 0
    if played >= M.MINIGAME_DAILY_REWARDS then
        return nil, "limit"
    end
    score = math.max(math.min(tonumber(score) or 50, 100), 0)
    local voucher = M.MINIGAME_VOUCHER_MIN + (M.MINIGAME_VOUCHER_MAX - M.MINIGAME_VOUCHER_MIN) * score / 100
    voucher = math.floor(voucher * 100 + 0.5) / 100
    local jade = math.floor(M.MINIGAME_JADE_MIN + (M.MINIGAME_JADE_MAX - M.MINIGAME_JADE_MIN) * score / 100)
    mg.plays[game] = played + 1
    G_OfflineDB:addVoucher(voucher, acc)
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = jade}}
    local okM, Mail = pcall(require, "app.offline.OfflineMail")
    if okM and Mail and Mail.send then
        Mail.send(acc, {title = "Hadiah Arcade: " .. M.MINIGAMES[game],
            content = string.format("Skor %d! Saldo Voucher Top-Up +$%s (saldo $%s) dan Jade x%d.", score,
                tostring(voucher), tostring(G_OfflineDB:getVoucherBalance(acc)), jade),
            awards = awards})
    else
        grant(r, acc, awards)
    end
    acc.modules.daily_stats = acc.modules.daily_stats or {}
    acc.modules.daily_stats.minigame = (tonumber(acc.modules.daily_stats.minigame) or 0) + 1
    save(acc)
    return awards, voucher, M.MINIGAME_DAILY_REWARDS - mg.plays[game]
end

-- =============================================================================
-- Sambungan Top-Up (dipanggil RechargeHandler.purchase setelah pembayaran sah)
-- return hadiah tambahan (ikut ditampilkan di PopupGetRewards via S2C_RechargeNotice)
-- =============================================================================
function M.isPayLimitReached(acc, payId, r)
    payId = tonumber(payId) or 0
    if not acc or payId <= 0 then
        return false
    end
    local s = M.state(acc)
    -- 1) Growth Fund (act_fund_group) - 1x per grup
    local g = fundGroupByPay(payId)
    if g and s.fund and s.fund.groups and s.fund.groups[tostring(g.group_id)] ~= nil then
        if r and MessageIDConst.ID_S2C_GetActFund then
            r:push(MessageIDConst.ID_S2C_GetActFund, M.buildFund(acc))
        end
        return true
    end
    -- 2) Level Gift berbayar (act_level_welfare) - 1x per tier level yang terbuka
    local matchedAny, allBought = false, true
    local lv = acc.role and acc.role.level or 1
    for _, c in ipairs(levelRows()) do
        if (c.type or 0) ~= 1 and field(c, "price_type", 0) == 99 and field(c, "price_value", 0) == payId
           and lv >= (c.level or 0) then
            matchedAny = true
            if not (s.level_gift and s.level_gift.bought and s.level_gift.bought[tostring(c.id)]) then
                allBought = false
                break
            end
        end
    end
    if matchedAny and allBought then
        if r then M.pushLevelWelfare(r, acc) end
        return true
    end
    return false
end

function M.onRecharge(r, acc, payConfig, op)
    local payId = tonumber(field(payConfig, "id", 0)) or 0
    local s = M.state(acc)
    local extra = {}
    -- 1) Growth Fund
    local g = fundGroupByPay(payId)
    if g then
        s.fund.groups[tostring(g.group_id)] = now(acc)
        r:push(MessageIDConst.ID_S2C_GetActFund, M.buildFund(acc))
        if MessageIDConst.ID_S2C_BuyFund then
            r:push(MessageIDConst.ID_S2C_BuyFund, {ret = RET().RET_OK, group = g.group_id})
        end
    end
    -- 2) Level Gift berbayar
    for _, c in ipairs(levelRows()) do
        if (c.type or 0) ~= 1 and field(c, "price_type", 0) == 99 and field(c, "price_value", 0) == payId
           and not s.level_gift.bought[tostring(c.id)] and (acc.role.level or 1) >= (c.level or 0) then
            s.level_gift.bought[tostring(c.id)] = true
            local awards = levelRewards(c)
            Inv.addAwards(acc, op, awards)
            for _, a in ipairs(awards) do
                table.insert(extra, a)
            end
            r:push(MessageIDConst.ID_S2C_GetActLevelWelfareInfo, M.buildLevelWelfare(acc))
            break
        end
    end
    -- 3) First Recharge / Accumulate / OpenAct / 7-Day (tugas top-up) ikut diperbarui
    r:push(MessageIDConst.ID_S2C_GetFirstRechargeAward, M.buildFirstRecharge(acc))
    r:push(MessageIDConst.ID_S2C_ActGetRechargeAward, M.buildAccumulate(acc))
    r:push(MessageIDConst.ID_S2C_GetOpenActInfo, M.buildOpenAct(acc))
    r:push(MessageIDConst.ID_S2C_UpdateSevenDaysInfo, {task = M.buildDay7Task(acc, 70102)})
    return extra
end

-- =============================================================================
-- Data awal saat Flush (LoginHandler.EXTRA_INIT_MODULES)
-- =============================================================================
local function accountFor(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
    end
    return acc
end

local function intList(map)
    local out = {}
    for key, value in pairs(map or {}) do
        if value then
            table.insert(out, tonumber(key) or 0)
        end
    end
    table.sort(out)
    return out
end

local function turntableState(acc)
    local s = M.state(acc)
    s.turntable = s.turntable or {day = 0, free_times = 1, draw_times = 0, claimed = {}, remaining = {}}
    local t = s.turntable
    t.claimed = t.claimed or {}
    t.remaining = t.remaining or {}
    local d = serverDay(acc)
    if t.day ~= d then
        t.day = d
        t.free_times = 1
        t.daily_draws = 0
    end
    t.draw_times = tonumber(t.draw_times) or 0
    t.free_times = tonumber(t.free_times) or 0
    return t
end

local function turntableRows(period)
    local all = rows("turntable_slot")
    local selected, selectedPeriod = {}, tonumber(period) or 0
    if selectedPeriod == 0 then
        for _, row in ipairs(all) do
            selectedPeriod = tonumber(field(row, "period", 0)) or 0
            if selectedPeriod > 0 then
                break
            end
        end
    end
    for _, row in ipairs(all) do
        if tonumber(field(row, "period", 0)) == selectedPeriod then
            table.insert(selected, row)
        end
    end
    table.sort(selected, function(a, b)
        return (tonumber(field(a, "slot", 0)) or 0) < (tonumber(field(b, "slot", 0)) or 0)
    end)
    return selectedPeriod, selected
end

local function splitPipe(str)
    local out = {}
    for part in string.gmatch(tostring(str or ""), "[^|]+") do
        table.insert(out, part)
    end
    return out
end

local function turntableSlotAward(row, state, forDraw)
    local slot = tonumber(field(row, "slot", 0)) or 0
    local isChoose = tonumber(field(row, "choose", 0)) == 1
    if isChoose then
        if state.selected_slot == slot and state.selected_award then
            return state.selected_award
        end
        if not forDraw then
            return {
                type = tonumber(field(row, "type1", 11)) or 11,
                value = tonumber(field(row, "value1", 0)) or 0,
                size = tonumber(field(row, "size1", 1)) or 1,
            }
        end
    end
    local t = tonumber(field(row, "type1", 0)) or 0
    local v = tonumber(field(row, "value1", 0)) or 0
    local n = tonumber(field(row, "size1", 0)) or 0
    if t > 0 and v > 0 and n > 0 then
        return {type = t, value = v, size = n}
    end
    return {type = 6, value = 13, size = 10}
end

local function buildTurntableInfo(acc)
    local state = turntableState(acc)
    local period, configured = turntableRows(state.period)
    state.period = period
    local info = {}
    for _, row in ipairs(configured) do
        local slot = tonumber(field(row, "slot", 0)) or 0
        local award = turntableSlotAward(row, state, false)
        local left = tonumber(state.remaining[tostring(slot)])
        if left == nil then
            left = tonumber(field(row, "num", 0)) or 0
        end
        left = math.max(left, 0)
        local weight = (left > 0) and (tonumber(field(row, "prob", 0)) or 0) or 0
        table.insert(info, {
            slot = slot,
            award_type = award.type,
            award_value = award.value,
            award_size = award.size,
            num = left,
            weight = weight,
        })
    end
    return {
        ret = MessageErrorConst.RET_OK,
        last_draw_times = tonumber(state.last_draw_times) or 0,
        free_times = state.free_times,
        draw_times = state.draw_times,
        period = period,
        turn_table_info = info,
        award_ids = intList(state.claimed),
    }
end

local function onGetTurntableInfo(r, id)
    local acc = accountFor(r, id)
    if acc then
        r:reply(id, buildTurntableInfo(acc))
    end
end

local function onSetTurntableSlot(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local slot = math.floor(tonumber(msg.slot) or 0)
    local awardType = math.floor(tonumber(msg.award_type or msg.type) or 0)
    local awardValue = math.floor(tonumber(msg.award_base_id or msg.value) or 0)
    local period, configured = turntableRows(turntableState(acc).period)
    local foundRow = nil
    for _, row in ipairs(configured) do
        if tonumber(field(row, "slot", 0)) == slot and tonumber(field(row, "choose", 0)) == 1 then
            foundRow = row
            break
        end
    end
    if not foundRow or awardType <= 0 or awardValue <= 0 then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR, slot = slot})
        return
    end
    local awardSize = 1
    for i = 1, 8 do
        if tonumber(field(foundRow, "type" .. i, 0)) == awardType then
            local v = tonumber(field(foundRow, "value" .. i, 0)) or 0
            local sz = tonumber(field(foundRow, "size" .. i, 1)) or 1
            if v == awardValue or v == 0 then
                awardSize = math.max(sz, 1)
                break
            end
        end
    end
    local state = turntableState(acc)
    state.period = period
    state.selected_slot = slot
    state.selected_award = {type = awardType, value = awardValue, size = awardSize}
    save(acc)
    r:reply(id, {ret = MessageErrorConst.RET_OK, slot = slot, award = state.selected_award})
    -- PLAN FIX 26 (7H): Push S2C_GetTurnTableInfo agar ikon slot terpilih ter-update real-time
    if MessageIDConst.ID_S2C_GetTurnTableInfo then
        r:push(MessageIDConst.ID_S2C_GetTurnTableInfo, buildTurntableInfo(acc), {silent = true})
    end
end

local function onDrawTurntable(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local state = turntableState(acc)
    local n = math.floor(tonumber(msg.times) or 1)
    local drawType = math.floor(tonumber(msg.draw_type) or 1)
    if n < 1 or n > 5 or (drawType == 1 and n ~= 1) then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
        return
    end

    local drawCfg = cfgGet(cfgModule("draw_active"), 3)
    local payType = tonumber(field(drawCfg, "type", 6)) or 6
    local payItem = tonumber(field(drawCfg, "value", 410)) or 410
    local payCount = tonumber(field(drawCfg, "number", 1)) or 1
    local jadeCost = tonumber(field(drawCfg, "amount_money", 30)) or 30
    if drawType == 1 then
        if state.free_times < 1 then
            r:reply(id, {ret = MessageErrorConst.RET_ERROR})
            return
        end
    elseif drawType == 2 then
        local cost = payCount * n
        if Inv.getAmount(acc, payType, payItem) < cost then
            r:reply(id, {ret = MessageErrorConst.RET_ERROR})
            return
        end
    elseif drawType == 3 then
        local cost = jadeCost * n
        if Inv.getAmount(acc, Inv.TYPE_RESOURCE, Inv.RES_JADE) < cost then
            r:reply(id, {ret = MessageErrorConst.RET_ERROR})
            return
        end
    else
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
        return
    end

    local period, configured = turntableRows(state.period)
    state.period = period
    local function availableSlots()
        local choices, totalWeight = {}, 0
        for _, row in ipairs(configured) do
            local slot = tonumber(field(row, "slot", 0)) or 0
            local left = tonumber(state.remaining[tostring(slot)])
            if left == nil then left = tonumber(field(row, "num", 0)) or 0 end
            local weight = tonumber(field(row, "prob", 0)) or 0
            if left > 0 and weight > 0 then
                totalWeight = totalWeight + weight
                table.insert(choices, {row = row, slot = slot, max = totalWeight})
            end
        end
        return choices, totalWeight
    end
    local choices, totalWeight = availableSlots()
    if #choices == 0 then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
        return
    end

    local op = Inv.newOp(acc)
    if drawType == 1 then
        state.free_times = state.free_times - 1
        state.last_draw_times = now(acc)
    elseif drawType == 2 then
        Inv.cost(acc, op, payType, payItem, payCount * n)
    else
        Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, jadeCost * n)
    end

    local slots, awards = {}, {}
    for _ = 1, n do
        choices, totalWeight = availableSlots()
        if totalWeight <= 0 then break end
        local pick = math.random(1, totalWeight)
        local chosen
        for _, candidate in ipairs(choices) do
            if pick <= candidate.max then
                chosen = candidate
                break
            end
        end
        if not chosen then break end
        local row, slot = chosen.row, chosen.slot
        local left = tonumber(state.remaining[tostring(slot)])
        if left == nil then left = tonumber(field(row, "num", 0)) or 0 end
        state.remaining[tostring(slot)] = math.max(left - 1, 0)
        table.insert(slots, slot)
        table.insert(awards, turntableSlotAward(row, state, true))
        state.draw_times = state.draw_times + 1
        state.daily_draws = (tonumber(state.daily_draws) or 0) + 1
    end
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    local _, remainingWeight = availableSlots()
    r:reply(id, {ret = MessageErrorConst.RET_OK, slots = slots, awards = awards, is_empty = remainingWeight == 0})
end

local function onDrawTurntableReward(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local state = turntableState(acc)
    local reqId = math.floor(tonumber(msg.task_id) or 0)
    local draws = tonumber(state.draw_times) or 0
    local toClaim = {}
    if reqId > 0 then
        local cfg = cfgGet(cfgModule("turntable_progress_rewards"), reqId)
        if cfg and draws >= (tonumber(field(cfg, "num", 0)) or 0) and not state.claimed[tostring(reqId)] then
            table.insert(toClaim, cfg)
        end
    else
        -- Klien (TurntableActivityData:c2sDrawTurnGetReward) selalu mengirim task_id = 0 untuk klaim semua milestone tercapai
        local list = rows("turntable_progress_rewards")
        table.sort(list, function(a, b)
            return (tonumber(field(a, "id", 0)) or 0) < (tonumber(field(b, "id", 0)) or 0)
        end)
        for _, cfg in ipairs(list) do
            local cid = tonumber(field(cfg, "id", 0)) or 0
            local need = tonumber(field(cfg, "num", 0)) or 0
            if cid > 0 and draws >= need and not state.claimed[tostring(cid)] then
                table.insert(toClaim, cfg)
            end
        end
    end
    if #toClaim == 0 then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR, task_id = reqId})
        return
    end
    local awards, lastId = {}, reqId
    for _, cfg in ipairs(toClaim) do
        local cid = tonumber(field(cfg, "id", 0)) or 0
        state.claimed[tostring(cid)] = true
        lastId = cid
        local t = tonumber(field(cfg, "type1", 0)) or 0
        local v = tonumber(field(cfg, "value1", 0)) or 0
        local n = tonumber(field(cfg, "size1", 0)) or 0
        if t > 0 and v > 0 and n > 0 then
            table.insert(awards, {type = t, value = v, size = n})
        end
    end
    grant(r, acc, awards)
    save(acc)
    r:push(MessageIDConst.ID_S2C_GetTurnTableInfo, buildTurntableInfo(acc))
    r:reply(id, {ret = MessageErrorConst.RET_OK, task_id = lastId, awards = awards})
end

local openRankPointCache = nil
local function openRankPointTables()
    if openRankPointCache then
        return openRankPointCache
    end
    local heroQuality, starPts = {}, {}
    for _, row in ipairs(rows("openRank_pointChange")) do
        local t = tonumber(field(row, "type", 0)) or 0
        local q = tonumber(field(row, "quality", 0)) or 0
        local pt = tonumber(field(row, "point", 0)) or 0
        if t == 1 then
            heroQuality[q] = pt
        elseif t == 2 then
            starPts[q] = pt
        end
    end
    openRankPointCache = {quality = heroQuality, star = starPts}
    return openRankPointCache
end

local function openRankState(acc)
    acc.modules = acc.modules or {}
    acc.modules.open_rank = acc.modules.open_rank or {claimed = {}, max_scores = {}}
    acc.modules.open_rank.claimed = acc.modules.open_rank.claimed or {}
    acc.modules.open_rank.max_scores = acc.modules.open_rank.max_scores or {}
    return acc.modules.open_rank
end

local function computeOpenRankRawScore(acc, rankType)
    if rankType == 1 then
        return tonumber(acc.role and acc.role.level) or 1
    elseif rankType == 2 then
        -- Poin bintang hero formasi (memakai openRank_pointChange; fallback semua hero jika formasi kosong)
        local pts = openRankPointTables()
        local heroCfgMod = cfgModule("hero")
        local team = lineup(acc)
        if #team == 0 then
            for _, h in pairs(heroList(acc)) do
                table.insert(team, h)
            end
        end
        local total = 0
        for _, h in ipairs(team) do
            if not h.is_main then
                local cfg = heroCfgMod and cfgGet(heroCfgMod, tonumber(h.base_id) or 0)
                local color = tonumber(field(cfg, "color", 4)) or 4
                local isLimited = tonumber(field(cfg, "is_limited", 0)) or 0
                local qKey = (color == 6 and isLimited > 0) and 61 or color
                local basePt = pts.quality[qKey] or pts.quality[color] or 30
                local star = math.max(math.floor(tonumber(h.star_level or h.star) or 0), 0)
                local starMult = pts.star[star] or (star * 5)
                total = total + basePt + starMult * math.max(color - 2, 1)
            end
        end
        return math.floor(total)
    elseif rankType == 3 then
        -- Poin refine equipment terpasang (battle_resources atau semua equipment ber-r_level)
        local pts = openRankPointTables()
        local eqCfgMod = cfgModule("equipment")
        local eqList = acc.modules and acc.modules.equipments and acc.modules.equipments.list or {}
        local br = acc.modules and acc.modules.battle_resources or {}
        local equippedIds = {}
        for _, slotData in pairs(br) do
            if type(slotData) == "table" then
                for _, eid in pairs(slotData.equips or slotData.equipments or {}) do
                    if tonumber(eid) and tonumber(eid) > 0 then
                        equippedIds[tostring(eid)] = true
                    end
                end
            end
        end
        local useEquippedOnly = next(equippedIds) ~= nil
        local total = 0
        for eid, eq in pairs(eqList) do
            if not useEquippedOnly or equippedIds[tostring(eid)] then
                local cfg = eqCfgMod and cfgGet(eqCfgMod, tonumber(eq.base_id) or 0)
                local color = tonumber(field(cfg, "color", 4)) or 4
                local basePt = pts.quality[color] or 30
                local rLv = math.max(math.floor(tonumber(eq.r_level) or 0), 0)
                total = total + basePt + rLv * (pts.star[math.min(color, 9)] or 15)
            end
        end
        return math.floor(total)
    elseif rankType == 4 then
        return tonumber(acc.role and acc.role.power) or 0
    end
    return 0
end

local function openRankScore(acc, rankType)
    local cur = computeOpenRankRawScore(acc, rankType)
    local state = openRankState(acc)
    local key = tostring(rankType)
    local best = tonumber(state.max_scores[key]) or 0
    if cur > best then
        best = cur
        state.max_scores[key] = best
    end
    return best
end
M.openRankScore = openRankScore

local function buildOpenRankSingle(acc, rankType)
    local state = openRankState(acc)
    local score = openRankScore(acc, rankType)
    local rewardList = {}
    for id, claimed in pairs(state.claimed) do
        local rewardCfg = cfgGet(cfgModule("openRank_myReward"), tonumber(id))
        if claimed and tonumber(field(rewardCfg, "type", 0)) == rankType then
            table.insert(rewardList, tonumber(id))
        end
    end
    table.sort(rewardList)
    return {id = rankType, myScore = score, myRankScore = score, rewardList = rewardList}
end

local function buildOpenRankInfo(acc)
    local configs = rows("openRank_config")
    local ranks = {}
    for _, cfg in ipairs(configs) do
        local rankType = tonumber(field(cfg, "id", 0)) or 0
        if rankType > 0 then
            table.insert(ranks, buildOpenRankSingle(acc, rankType))
        end
    end
    return {ret = MessageErrorConst.RET_OK, open_rank_mgr = {ranks = ranks}}
end
M.buildOpenRankInfo = buildOpenRankInfo

-- PLAN FIX 26 (7F): Push real-time OpenRank + papan peringkat ComplexRank saat skor berubah
function M.syncOpenRank(r, acc, cache, domainSet)
    if not r or not acc then return end
    cache = cache or {}
    local OPEN_TO_COMPLEX = {
        [1] = {1, 54},
        [2] = {55},
        [3] = {56},
        [4] = {2, 57},
    }
    local changedTypes, lbTypes, seenLb = {}, {}, {}
    for openType = 1, 4 do
        local score = openRankScore(acc, openType)
        if cache[openType] ~= score then
            cache[openType] = score
            table.insert(changedTypes, openType)
            local single = buildOpenRankSingle(acc, openType)
            if MessageIDConst.ID_S2C_OpenRankNotify then
                r:push(MessageIDConst.ID_S2C_OpenRankNotify, {ret = MessageErrorConst.RET_OK, rank = single}, {silent = true})
            end
            if MessageIDConst.ID_S2C_OpenRankMyScoreNotify then
                r:push(MessageIDConst.ID_S2C_OpenRankMyScoreNotify, {ret = MessageErrorConst.RET_OK, rank_type = openType, my_score = score}, {silent = true})
            end
            for _, cid in ipairs(OPEN_TO_COMPLEX[openType] or {}) do
                if not seenLb[cid] then
                    seenLb[cid] = true
                    table.insert(lbTypes, cid)
                end
            end
        end
    end
    if #changedTypes > 0 then
        if MessageIDConst.ID_S2C_GetOpenRankInfo then
            r:push(MessageIDConst.ID_S2C_GetOpenRankInfo, buildOpenRankInfo(acc), {silent = true})
        end
        local okRH, RH = pcall(require, "app.offline.handlers.RankHandler")
        if okRH and RH and RH.pushRankUpdate and #lbTypes > 0 then
            pcall(RH.pushRankUpdate, r, acc, lbTypes)
        end
    end
end

local function onGetOpenRankInfo(r, id)
    local acc = accountFor(r, id)
    if acc then r:reply(id, buildOpenRankInfo(acc)) end
end

local function onOpenRankGetRankDescDetail(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local rt = math.floor(tonumber(msg and msg.rank_type) or 1)
    if rt < 1 or rt > 4 then rt = 1 end
    local okRH, RH = pcall(require, "app.offline.handlers.RankHandler")
    local myRank = 1
    if okRH and RH and RH.buildBoard then
        local mapRt = {[1] = 54, [2] = 55, [3] = 56, [4] = 57}
        local _, rk = RH.buildBoard(acc.server_id, mapRt[rt] or 54, acc, 10)
        if rk and rk > 0 then myRank = rk end
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, rank_type = rt, old_rank = myRank, now_rank = myRank})
end

local function onOpenRankGainReward(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local rewardId = math.floor(tonumber(msg.reward_id) or 0)
    local cfg = cfgGet(cfgModule("openRank_myReward"), rewardId)
    local rankType = tonumber(field(cfg, "type", 0)) or 0
    if not cfg or rankType <= 0 or openRankScore(acc, rankType) < (tonumber(field(cfg, "rank", 0)) or 0) then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR, reward_id = rewardId})
        return
    end
    local state = openRankState(acc)
    if state.claimed[tostring(rewardId)] then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR, reward_id = rewardId})
        return
    end
    local awards = {}
    for i = 1, 2 do
        local t = tonumber(field(cfg, "reward" .. i .. "_type", 0)) or 0
        local v = tonumber(field(cfg, "reward" .. i .. "_value", 0)) or 0
        local n = tonumber(field(cfg, "reward" .. i .. "_size", 0)) or 0
        if t > 0 and v > 0 and n > 0 then table.insert(awards, {type = t, value = v, size = n}) end
    end
    state.claimed[tostring(rewardId)] = true
    grant(r, acc, awards)
    save(acc)
    r:reply(id, {ret = MessageErrorConst.RET_OK, reward_id = rewardId, awards = awards})
end

local function onOpenRankRankEndView(r, id)
    local acc = accountFor(r, id)
    if acc then
        r:reply(id, {ret = MessageErrorConst.RET_OK})
    end
end

local function onGetNezhaRooms(r, id)
    local acc = accountFor(r, id)
    if not acc then return end
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    local cfgHeroId = nezhaConfigHeroId(acc, banner)
    local roomCfgs = nezhaRoomRows(cfgHeroId)
    local rooms = {}
    for idx, row in ipairs(roomCfgs) do
        local roomId = tonumber(field(row, "id", idx)) or idx
        local botPop = math.max(1, 14 - idx)
        table.insert(rooms, {room_id = roomId, count = botPop})
    end
    if #rooms == 0 then
        for roomId = 1, 11 do
            table.insert(rooms, {room_id = roomId, count = math.max(1, 12 - roomId)})
        end
    end
    -- last_room_id = 0 agar GachaMainView membuka PopupGachaSelectRoom (tidak langsung skip ke EnterRoom)
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        rooms = rooms,
        last_room_id = 0,
        win_room_id = tonumber(s.win_room_id) or 0,
    })
end

local function buildNezhaRoomUsers(acc)
    local role = acc.role or {}
    local users = {
        {
            uid = acc.uid,
            level = role.level or 1,
            guild_name = "",
            guild_id = acc.guild_id or 0,
            name = (acc.name and acc.name ~= "") and acc.name or ("Slot #" .. tostring(acc.slot)),
            frame_id = tonumber(role.head_frame_id) or 0,
            title_id = tonumber(role.title) or 0,
            base_id = tonumber(role.base_id) or 7001,
            avatar_id = 0,
            office_level = tonumber(role.officer_level) or 0,
            skin_id = 0,
        },
    }
    local okE, Engine = pcall(require, "app.offline.OfflineBotEngine")
    if okE and Engine and Engine.isBotVisible and Engine.isBotVisible() and Engine.getTopBots then
        for _, bot in ipairs(Engine.getTopBots(acc.server_id, 4)) do
            table.insert(users, {
                uid = bot.uid,
                level = bot.level or 1,
                guild_name = "",
                guild_id = 0,
                name = bot.name or "",
                frame_id = bot.head_frame_id or 0,
                title_id = bot.title or 0,
                base_id = bot.base_id or 7001,
                avatar_id = 0,
                office_level = bot.officer_level or 0,
                skin_id = 0,
            })
        end
    end
    return users
end

local function onActNezhaEnterRoom(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    local roomId = math.floor(tonumber(msg.room_id) or 0)
    local cfg = cfgGet(cfgModule("gacha_hero_boss_room"), roomId)
    if not cfg then
        local fallback = nezhaRoomRows(nezhaConfigHeroId(acc, banner))[1]
        roomId = fallback and (tonumber(field(fallback, "id", 1)) or 1) or 1
    end
    s.cur_room_id = roomId
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        users = buildNezhaRoomUsers(acc),
        monster_state = 0,
        attack_enable_time = 0,
        room_id = roomId,
        reborn_time = 0,
    })
end

local function onActNezhaLeaveRoom(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local roomId = math.floor(tonumber(msg.room_id) or 0)
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    s.cur_room_id = 0
    r:reply(id, {ret = MessageErrorConst.RET_OK, room_id = roomId})
end

local function onActNezhaAttackMonster(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    local maxRewards = 5
    local roomId = math.floor(tonumber(msg.room_id) or s.cur_room_id or 1)
    local cfg = cfgGet(cfgModule("gacha_hero_boss_room"), roomId)
    if not cfg or (tonumber(s.reward_time) or 0) >= maxRewards then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
        return
    end
    local Builder = require("app.offline.OfflineBattleBuilder")
    local userTeam = Builder.makeUserTeam(acc)
    local monsterTeam = Builder.makeMonsterTeam(tonumber(field(cfg, "monster_team_id", 500001)) or 500001, {
        name = field(cfg, "room_level", "Boss"),
        power_scale = 0.65,
    })
    local report, result = Builder.fight({
        attacker = userTeam,
        defender = monsterTeam,
        pk_type = Builder.PK_PVE,
        attack_level = acc.role and acc.role.level or 1,
    })
    local gifts = {}
    if result and result.is_win then
        s.reward_time = (tonumber(s.reward_time) or 0) + 1
        s.win_room_id = math.max(tonumber(s.win_room_id) or 0, roomId)
        local diamond = tonumber(field(cfg, "value_money", 50)) or 50
        if diamond > 0 then
            table.insert(gifts, {type = Inv.TYPE_RESOURCE, value = Inv.RES_DIAMOND or 2, size = diamond})
        end
        local t1 = tonumber(field(cfg, "type_1", 0)) or 0
        local v1 = tonumber(field(cfg, "value_1", 0)) or 0
        local sz1 = tonumber(field(cfg, "size_1", 0)) or 0
        if t1 > 0 and v1 > 0 and sz1 > 0 then
            table.insert(gifts, {type = t1, value = v1, size = sz1})
        end
        grant(r, acc, gifts)
        save(acc)
    end
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        report = report,
        gifts = gifts,
        reward_time = s.reward_time or 0,
        attack_enable_time = now(acc) + 10,
    })
end

local function onActNezhaPrayHero(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local heroId = math.floor(tonumber(msg.hero_id) or 0)
    if heroId <= 0 then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
        return
    end
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    s.hero_id = heroId
    save(acc)
    r:reply(id, {ret = MessageErrorConst.RET_OK, hero_id = heroId, last_room_id = 0})
end

local function onActNezhaParyProgressAward(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local awardId = math.floor(tonumber(msg.award_id) or 0)
    local cfg = cfgGet(cfgModule("gacha_bonus"), awardId)
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    local already = false
    for _, got in ipairs(s.pray_rewards) do
        if tonumber(got) == awardId then
            already = true
            break
        end
    end
    if not cfg or already or (tonumber(s.pray) or 0) < (tonumber(field(cfg, "num", 0)) or 0) then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR, award_id = awardId})
        return
    end
    local awards = {}
    local t1 = tonumber(field(cfg, "type_1", 0)) or 0
    local v1 = tonumber(field(cfg, "value_1", 0)) or 0
    local sz1 = tonumber(field(cfg, "size_1", 0)) or 0
    if t1 > 0 and v1 > 0 and sz1 > 0 then
        table.insert(awards, {type = t1, value = v1, size = sz1})
    end
    table.insert(s.pray_rewards, awardId)
    grant(r, acc, awards)
    save(acc)
    r:reply(id, {ret = MessageErrorConst.RET_OK, get_awards = awards, award_id = awardId})
end

local function onActNezhaStoryReward(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local storyId = math.floor(tonumber(msg.story_id) or 0)
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    local matched = nil
    for _, row in ipairs(rows("gacha_hero_story")) do
        if tonumber(field(row, "story", 0)) == storyId and storyId > 0 then
            matched = row
            break
        end
    end
    local order = matched and (tonumber(field(matched, "order", 0)) or 0) or 0
    for _, doneOrder in ipairs(s.reward_storys) do
        if tonumber(doneOrder) == order then
            r:reply(id, {ret = MessageErrorConst.RET_ERROR, story_id = storyId})
            return
        end
    end
    local awards = matched and rewardsOf(matched, "type_%d", "value_%d", "size_%d", 3) or {}
    table.insert(s.reward_storys, order)
    if #awards > 0 then
        grant(r, acc, awards)
    end
    save(acc)
    r:reply(id, {ret = MessageErrorConst.RET_OK, awards = awards, story_id = storyId})
end

-- PLAN FIX 24: Lengkapi 10 C2S ActNezha (Tukar Batu Faksi, Hadiah Progres Sekte, Kado Sekte, UpdateStory)
local function onGetCampExchangeInfo(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local banner = Sched().getMainBanner(acc.server_id)
    local t = now(acc)
    local startTime = banner and banner.start_time or (t - 3600)
    local endTime = banner and banner.end_time or (t + 604800)
    r:reply(id, {ret = MessageErrorConst.RET_OK, start_time = startTime, end_time = endTime})
end

local function findRockChangeRow(orgVal1, tarVal1)
    for _, row in ipairs(rows("gacha_hero_rock_change")) do
        if tonumber(field(row, "value_1", 0)) == orgVal1 and tonumber(field(row, "reward_value_1", 0)) == tarVal1 then
            return row
        end
    end
    return nil
end

local function appendMergedAward(list, t, v, sz)
    t, v, sz = tonumber(t) or 0, tonumber(v) or 0, tonumber(sz) or 0
    if t <= 0 or v <= 0 or sz <= 0 then return end
    for _, a in ipairs(list) do
        if a.type == t and a.value == v then
            a.size = (tonumber(a.size) or 0) + sz
            return
        end
    end
    table.insert(list, {type = t, value = v, size = sz})
end

local function onActNezhaCampRockChange(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    local orgVal1 = math.floor(tonumber(msg.org_value1) or 0)
    local tarVal1 = math.floor(tonumber(msg.tar_value1) or 0)
    local cnt = math.max(math.floor(tonumber(msg.count) or 1), 1)
    local cfg = findRockChangeRow(orgVal1, tarVal1)
    if not cfg then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local t1, v1, sz1 = tonumber(field(cfg, "type_1", 0)) or 0, tonumber(field(cfg, "value_1", 0)) or 0, (tonumber(field(cfg, "size_1", 0)) or 0) * cnt
    local t2, v2, sz2 = tonumber(field(cfg, "type_2", 0)) or 0, tonumber(field(cfg, "value_2", 0)) or 0, (tonumber(field(cfg, "size_2", 0)) or 0) * cnt
    local rt1, rv1, rsz1 = tonumber(field(cfg, "reward_type_1", 0)) or 0, tonumber(field(cfg, "reward_value_1", 0)) or 0, (tonumber(field(cfg, "reward_size_1", 0)) or 0) * cnt
    if (sz1 > 0 and Inv.getAmount(acc, t1, v1) < sz1) or (sz2 > 0 and Inv.getAmount(acc, t2, v2) < sz2) then
        r:reply(id, {ret = RET().RET_ITEM_NOT_ENOUGH or RET().RET_ERROR})
        return
    end
    local op = Inv.newOp(acc)
    if sz1 > 0 then Inv.cost(acc, op, t1, v1, sz1) end
    if sz2 > 0 then Inv.cost(acc, op, t2, v2, sz2) end
    local rock = {type = rt1, value = rv1, size = rsz1}
    Inv.add(acc, op, rock.type, rock.value, rock.size)
    appendMergedAward(s.rock_records.get, rock.type, rock.value, rock.size)
    if sz1 > 0 then appendMergedAward(s.rock_records.cost, t1, v1, sz1) end
    if sz2 > 0 then appendMergedAward(s.rock_records.cost, t2, v2, sz2) end
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = MessageErrorConst.RET_OK, rock = rock})
end

local function cloneAwardList(list)
    local out = {}
    for _, a in ipairs(list or {}) do
        table.insert(out, {type = a.type, value = a.value, size = a.size})
    end
    return out
end

local function onActNezhaGetRockChangeRecord(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        get_awards = cloneAwardList(s.rock_records.get),
        cost_awards = cloneAwardList(s.rock_records.cost),
    })
end

local function onActNezhaRockChangeBack(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    local resId = math.floor(tonumber(msg.res_id) or 0)
    local desId = math.floor(tonumber(msg.des_id) or 0)
    local cnt = math.max(math.floor(tonumber(msg.count) or 1), 1)
    local cfg = findRockChangeRow(desId, resId)
    if not cfg then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local rt1, rv1, rsz1 = tonumber(field(cfg, "reward_type_1", 0)) or 0, tonumber(field(cfg, "reward_value_1", 0)) or 0, (tonumber(field(cfg, "reward_size_1", 0)) or 0) * cnt
    if Inv.getAmount(acc, rt1, rv1) < rsz1 then
        r:reply(id, {ret = RET().RET_ITEM_NOT_ENOUGH or RET().RET_ERROR})
        return
    end
    local t1, v1, sz1 = tonumber(field(cfg, "type_1", 0)) or 0, tonumber(field(cfg, "value_1", 0)) or 0, (tonumber(field(cfg, "size_1", 0)) or 0) * cnt
    local t2, v2, sz2 = tonumber(field(cfg, "type_2", 0)) or 0, tonumber(field(cfg, "value_2", 0)) or 0, (tonumber(field(cfg, "size_2", 0)) or 0) * cnt
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, rt1, rv1, rsz1)
    local display = {}
    if sz1 > 0 then
        Inv.add(acc, op, t1, v1, sz1)
        table.insert(display, {type = t1, value = v1, size = sz1})
    end
    if sz2 > 0 then
        Inv.add(acc, op, t2, v2, sz2)
        table.insert(display, {type = t2, value = v2, size = sz2})
    end
    -- Kurangi catatan konversi sesuai jumlah yang dikembalikan
    local function decRec(list, t, v, sz)
        for i = #list, 1, -1 do
            if list[i].type == t and list[i].value == v then
                list[i].size = math.max((tonumber(list[i].size) or 0) - sz, 0)
                if list[i].size <= 0 then
                    table.remove(list, i)
                end
                break
            end
        end
    end
    decRec(s.rock_records.get, rt1, rv1, rsz1)
    if sz1 > 0 then decRec(s.rock_records.cost, t1, v1, sz1) end
    if sz2 > 0 then decRec(s.rock_records.cost, t2, v2, sz2) end
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        display_awards = display,
        get_awards = cloneAwardList(s.rock_records.get),
        cost_awards = cloneAwardList(s.rock_records.cost),
    })
end

local function onActNezhaParyGuildAward(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local awardId = math.floor(tonumber(msg.award_id) or 0)
    local cfg = cfgGet(cfgModule("gacha_bonus_guild"), awardId)
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    local already = false
    for _, got in ipairs(s.guild_rewards) do
        if tonumber(got) == awardId then
            already = true
            break
        end
    end
    if not cfg or already or (tonumber(s.guild_progress) or 0) < (tonumber(field(cfg, "num", 0)) or 0) then
        r:reply(id, {ret = RET().RET_ERROR, award_id = awardId})
        return
    end
    local awards = rewardsOf(cfg, "type_%d", "value_%d", "size_%d", 2)
    table.insert(s.guild_rewards, awardId)
    s.guild_records[tostring(awardId)] = (tonumber(s.guild_records[tostring(awardId)]) or 0) + 1
    grant(r, acc, awards)
    save(acc)
    if MessageIDConst.ID_S2C_ActNezhaGuildRecord then
        r:push(MessageIDConst.ID_S2C_ActNezhaGuildRecord, {
            ret = MessageErrorConst.RET_OK,
            records = buildNezhaGuildRecords(s),
        }, {silent = true})
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, get_awards = awards, award_id = awardId})
end

local function onActNezhaGetAllGift(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    ensureNezhaGifts(acc, s)
    save(acc)
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        guild_gifts = s.guild_gifts or {},
        my_gifts = s.my_gifts or {},
    })
end

local function onActNezhaGuildMembers(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local members = {}
    local seen = {[acc.uid] = true}
    local gName = ""
    local okG, GH = pcall(require, "app.offline.handlers.GuildHandler")
    if okG and GH and GH.getGuild and (tonumber(acc.guild_id) or 0) > 0 then
        local g = GH.getGuild(acc.server_id, acc.guild_id)
        if g then
            gName = tostring(g.name or "")
            for _, bot in ipairs(g.bots or {}) do
                local uid = tonumber(bot.uid) or 0
                if uid > 0 and not seen[uid] then
                    seen[uid] = true
                    table.insert(members, {
                        uid = uid,
                        name = tostring(bot.name or ""),
                        officer_level = tonumber(bot.officer_level) or 0,
                        title = tonumber(bot.title) or 0,
                        head_frame_id = tonumber(bot.head_frame_id) or 0,
                        avatar_skin_id = 0,
                        avatar_id = tonumber(bot.avatar_id) or 0,
                        base_id = tonumber(bot.base_id) or 7001,
                        guild_name = gName,
                        level = tonumber(bot.level) or 20,
                        value = 0,
                        power = tonumber(bot.power) or 50000,
                    })
                end
            end
        end
    end
    if #members == 0 then
        local okE, Engine = pcall(require, "app.offline.OfflineBotEngine")
        local bots = (okE and Engine and Engine.getTopBots) and (Engine.getTopBots(acc.server_id, 8) or {}) or {}
        for _, bot in ipairs(bots) do
            local uid = tonumber(bot.uid) or 0
            if uid > 0 and not seen[uid] then
                seen[uid] = true
                table.insert(members, {
                    uid = uid,
                    name = tostring(bot.name or ""),
                    officer_level = tonumber(bot.officer_level) or 0,
                    title = tonumber(bot.title) or 0,
                    head_frame_id = tonumber(bot.head_frame_id) or 0,
                    avatar_skin_id = 0,
                    avatar_id = 0,
                    base_id = tonumber(bot.base_id) or 7001,
                    guild_name = gName,
                    level = tonumber(bot.level) or 20,
                    value = 0,
                    power = tonumber(bot.power) or 50000,
                })
            end
        end
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, members = members})
end

local function onActNezhaSendGift(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    ensureNezhaGifts(acc, s)
    local giftId = math.floor(tonumber(msg.gift_id) or 0)
    local targetUid = tonumber(msg.uid) or 0
    local targetName = tostring(msg.name or "")
    local found = nil
    for _, g in ipairs(s.my_gifts or {}) do
        if tonumber(g.gift_id) == giftId and tonumber(g.state) == 0 then
            found = g
            break
        end
    end
    if not found then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    found.state = 1
    found.target_uid = targetUid
    found.target_user_name = targetName
    save(acc)
    if MessageIDConst.ID_S2C_ActNezhaNotifyGuildGift then
        r:push(MessageIDConst.ID_S2C_ActNezhaNotifyGuildGift, {
            ret = MessageErrorConst.RET_OK,
            gift = found,
            type = 1,
        }, {silent = true})
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, gift = found})
end

local function onActNezhaReceiveGift(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local banner = Sched().getMainBanner(acc.server_id)
    local s = nezhaState(acc, banner)
    ensureNezhaGifts(acc, s)
    local giftId = math.floor(tonumber(msg.gift_id) or 0)
    local found = nil
    for _, g in ipairs(s.guild_gifts or {}) do
        if tonumber(g.gift_id) == giftId and tonumber(g.state) == 1 then
            found = g
            break
        end
    end
    if not found then
        r:reply(id, {ret = RET().RET_ERROR, gift_id = giftId})
        return
    end
    found.state = 2
    s.get_gift_count = (tonumber(s.get_gift_count) or 0) + 1
    local awards = {{
        type = tonumber(found.awd_type) or Inv.TYPE_RESOURCE,
        value = tonumber(found.awd_value) or 38,
        size = tonumber(found.awd_size) or 10,
    }}
    grant(r, acc, awards)
    save(acc)
    if MessageIDConst.ID_S2C_ActNezhaNotifyGuildGift then
        r:push(MessageIDConst.ID_S2C_ActNezhaNotifyGuildGift, {
            ret = MessageErrorConst.RET_OK,
            gift = found,
            type = 2,
        }, {silent = true})
    end
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        gift_id = giftId,
        get_gift_count = s.get_gift_count,
        get_awards = awards,
    })
end

local function onActNezhaUpdateStory(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    r:reply(id, {ret = MessageErrorConst.RET_OK, awards = {}})
end

local function newbieState(acc)
    local s = M.state(acc)
    s.newbie_red = s.newbie_red or {claimed = {}}
    s.newbie_red.claimed = s.newbie_red.claimed or {}
    return s.newbie_red
end

local function newbieTaskRows()
    return rows("newbie_red_general_stage_task")
end

local function newbieStage(acc, state)
    for stage = 1, 4 do
        local hasTasks, complete = false, true
        for _, cfg in ipairs(newbieTaskRows()) do
            if tonumber(field(cfg, "stage_id", 0)) == stage then
                hasTasks = true
                if not state.claimed[tostring(field(cfg, "id", 0))] then complete = false end
            end
        end
        if hasTasks and not complete then return stage end
    end
    return 4
end

local function newbieProgressAndTarget(acc, cfg)
    local conditionType = tonumber(field(cfg, "condition_type", 0)) or 0
    local v1 = tonumber(field(cfg, "condition_value1", 0)) or 0
    local v2 = tonumber(field(cfg, "condition_value2", 0)) or 0
    if conditionType == 2001 then
        -- Level karakter utama >= v1
        return tonumber(acc.role and acc.role.level) or 1, math.max(v1, 1)
    elseif conditionType == 1001 then
        -- Selesaikan stage story v1 (PLAN FIX 19: cek st.finished == true selain is_finished/pass/star!)
        local stages = acc.modules and acc.modules.stages or {}
        local st = stages[tostring(v1)]
        local cleared = st ~= nil and (st.finished == true or st.is_finished == true or st.pass == true or (tonumber(st.star) or 0) > 0)
        return cleared and 1 or 0, 1
    elseif conditionType == 2012 then
        -- v1 hero di formasi memiliki rank_lv >= v2
        local count = 0
        for _, h in ipairs(lineup(acc)) do
            if (tonumber(h.rank_lv) or 0) >= v2 then
                count = count + 1
            end
        end
        return count, math.max(v1, 1)
    elseif conditionType == 8001 then
        -- Selesaikan lantai Tower v1 (cek tower & collect_god)
        local tower = acc.modules and acc.modules.tower
        local cleared = false
        if type(tower) == "table" then
            local layer = tower.layers and tower.layers[tostring(v1)]
            if layer and (tonumber(layer.star) or 0) > 0 then
                cleared = true
            elseif (tonumber(tower.max_layer) or 0) >= v1 then
                cleared = true
            end
        end
        if not cleared and acc.modules and type(acc.modules.collect_god) == "table" then
            for _, maxSid in pairs(acc.modules.collect_god.stages or {}) do
                if (tonumber(maxSid) or 0) >= v1 then
                    cleared = true
                    break
                end
            end
        end
        return cleared and 1 or 0, 1
    end
    return 0, math.max(v1, 1)
end

local function buildNewbieData(acc)
    local state = newbieState(acc)
    local stage = newbieStage(acc, state)
    local tasks = {}
    -- Kembalikan SELURUH tugas stage 1..4 agar NewBieData:isTaskStageCompleted & isFinalRewardCanGain valid!
    for _, cfg in ipairs(newbieTaskRows()) do
        local taskId = tonumber(field(cfg, "id", 0)) or 0
        local progress, target = newbieProgressAndTarget(acc, cfg)
        local claimed = state.claimed[tostring(taskId)] == true
        local awardState = claimed and 2 or ((target > 0 and progress >= target) and 1 or 0)
        table.insert(tasks, {task_id = taskId, progress = progress, award_state = awardState})
    end
    return {triggered = 1, cur_stage = stage, tasks = tasks, final_award = state.final_claimed and 1 or 0}
end
M.buildNewbieData = buildNewbieData

-- PLAN FIX 19: Push real-time ID_S2C_NotifyNewbieRedHeroInfo saat progres/tahap berubah
function M.syncNewbieRedHero(r, acc, cache)
    if not r or not acc then return end
    if not MessageIDConst.ID_S2C_NotifyNewbieRedHeroInfo then return end
    local nd = buildNewbieData(acc)
    local stageChanged = (not cache) or (cache._stage ~= nd.cur_stage)
    if cache then cache._stage = nd.cur_stage end
    local pushedAny = false
    for _, t in ipairs(nd.tasks or {}) do
        local sig = tostring(t.progress or 0) .. ":" .. tostring(t.award_state or 0)
        if not cache or cache[t.task_id] ~= sig then
            if cache then cache[t.task_id] = sig end
            r:push(MessageIDConst.ID_S2C_NotifyNewbieRedHeroInfo, {
                task = t,
                cur_stage = nd.cur_stage,
            }, {silent = true})
            pushedAny = true
        end
    end
    if stageChanged and not pushedAny then
        r:push(MessageIDConst.ID_S2C_NotifyNewbieRedHeroInfo, {
            cur_stage = nd.cur_stage,
        }, {silent = true})
    end
end

local function onGetNewbieData(r, id)
    local acc = accountFor(r, id)
    if acc then r:reply(id, buildNewbieData(acc)) end
end

local function onNewbieTaskReward(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local taskId = math.floor(tonumber(msg.task_id) or 0)
    local cfg = cfgGet(cfgModule("newbie_red_general_stage_task"), taskId)
    local state = newbieState(acc)
    local stage = newbieStage(acc, state)
    local progress, target = 0, 0
    if cfg then
        progress, target = newbieProgressAndTarget(acc, cfg)
    end
    if not cfg or tonumber(field(cfg, "stage_id", 0)) ~= stage or state.claimed[tostring(taskId)]
        or target <= 0 or progress < target then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR, task_id = taskId})
        return
    end
    local awards = {}
    local t, v, n = tonumber(field(cfg, "reward_type1", 0)) or 0,
                    tonumber(field(cfg, "reward_value1", 0)) or 0,
                    tonumber(field(cfg, "reward_size1", 0)) or 0
    if t > 0 and v > 0 and n > 0 then table.insert(awards, {type = t, value = v, size = n}) end
    state.claimed[tostring(taskId)] = true
    grant(r, acc, awards)
    save(acc)
    r:push(MessageIDConst.ID_S2C_NotifyNewbieRedHeroInfo, {
        task = {task_id = taskId, progress = progress, award_state = 2},
        cur_stage = newbieStage(acc, state),
    })
    r:push(MessageIDConst.ID_S2C_GetNewbieRedHeroData, buildNewbieData(acc))
    r:reply(id, {ret = MessageErrorConst.RET_OK, task_id = taskId, awards = awards})
end

local function onNewbieFinalReward(r, id)
    local acc = accountFor(r, id)
    if not acc then return end
    local state = newbieState(acc)
    if state.final_claimed or newbieStage(acc, state) ~= 4 then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR, awards = {}})
        return
    end
    for _, cfg in ipairs(newbieTaskRows()) do
        if not state.claimed[tostring(field(cfg, "id", 0))] then
            r:reply(id, {ret = MessageErrorConst.RET_ERROR, awards = {}})
            return
        end
    end
    local camp = tonumber(acc.role and acc.role.camp) or 1
    if camp < 1 or camp > 4 then camp = 1 end
    local base = cfgGet(cfgModule("newbie_red_general_base"), camp)
        or cfgGet(cfgModule("newbie_red_general_base"), 1)
    local types = splitPipe(field(base, "reward_type", ""))
    local values = splitPipe(field(base, "reward_value", ""))
    local sizes = splitPipe(field(base, "reward_size", ""))
    local awards = {}
    for i, t in ipairs(types) do
        local awardType, value, size = tonumber(t) or 0, tonumber(values[i]) or 0, tonumber(sizes[i]) or 0
        if awardType > 0 and value > 0 and size > 0 then
            table.insert(awards, {type = awardType, value = value, size = size})
        end
    end
    state.final_claimed = true
    grant(r, acc, awards)
    save(acc)
    r:reply(id, {ret = MessageErrorConst.RET_OK, awards = awards})
end

-- PLAN FIX 11: Katalog lengkap seluruh 15 Jenderal Emas resmi (is_show == 2, type == 2: 7101..7115)
-- konsisten di seluruh server (Normal, Prestise, Dev) agar Galeri Jenderal Emas tidak pernah kosong.
function M.buildActHero(acc)
    local baseIds, seen = {}, {}
    local function addId(bid)
        bid = math.floor(tonumber(bid) or 0)
        if bid > 0 and not seen[bid] then
            seen[bid] = true
            table.insert(baseIds, bid)
        end
    end
    -- 1) Seluruh Jenderal Emas katalog resmi di hero.lua (type == 2 and is_show == 2)
    local heroMod = cfgModule("hero")
    if heroMod then
        for i = 1, heroMod.length() do
            local row = heroMod.indexOf(i)
            if (tonumber(field(row, "type", 0)) or 0) == 2 and (tonumber(field(row, "is_show", 0)) or 0) == 2 then
                addId(tonumber(field(row, "id", 0)) or 0)
            end
        end
    end
    -- 2) Hero event aktif siklus ini (bila ada selain daftar di atas)
    local okS, evHeroes = pcall(Sched().getEventHeroes, acc.server_id)
    if okS and type(evHeroes) == "table" then
        for _, eh in ipairs(evHeroes) do
            addId(eh.base_id)
        end
    end
    -- 3) Hero yang sudah dimiliki akun (heroes.list adalah map string-keyed, wajib pairs!)
    for _, hero in pairs((acc.modules and acc.modules.heroes and acc.modules.heroes.list) or {}) do
        addId(hero.base_id)
    end
    table.sort(baseIds)
    return {ret = MessageErrorConst.RET_OK, base_ids = baseIds}
end

local function onGetActHero(r, id)
    local acc = accountFor(r, id)
    if not acc then return end
    r:reply(id, M.buildActHero(acc))
end

-- =============================================================================
-- Plan Fix 5: Labyrinth (37718), LingWen PvE (40280), WestLake Boat (37405),
--             & RedPointClear (32561)
-- =============================================================================
local function onLabyrinthGetActInfo(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local actId = tonumber(msg.act_id) or 1
    local t = now(acc)
    local zones = {}
    local stMod = cfgModule("act_labyrinth_stage_info")
    local byZone = {}
    local zoneOrder = {}
    if stMod then
        for i = 1, stMod.length() do
            local row = stMod.indexOf(i)
            local zid = tonumber(field(row, "zone", 0)) or 0
            local cid = tonumber(field(row, "stage", 0)) or 0
            if zid > 0 and cid > 0 then
                if not byZone[zid] then
                    byZone[zid] = {}
                    table.insert(zoneOrder, zid)
                end
                table.insert(byZone[zid], {chapter_id = cid, awardList = {}, process = 0, is_pass = false})
            end
        end
    end
    table.sort(zoneOrder)
    for _, zid in ipairs(zoneOrder) do
        table.insert(zones, {zone_id = zid, chapters = byZone[zid], monster_kill_num = 0})
    end
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        act_info = {
            act_id = actId,
            zones = zones,
            total_score = 0,
            now_open_zone = zoneOrder[1] or 1,
            tasks = {},
            season_end_time = t + 7 * 86400,
            temp_quit_zone = 0,
            temp_quit_chapter = 0,
        },
        is_week_refresh = false,
    })
end

local function onLabyrinthGetRankInfo(r, id, msg)
    local acc = accountFor(r, id)
    if acc then
        r:reply(id, {ret = MessageErrorConst.RET_OK, ranks = {}, my_rank = 0, my_score = 0})
    end
end

local function onLabyrinthGetAwardBagInfo(r, id, msg)
    local acc = accountFor(r, id)
    if acc then
        r:reply(id, {ret = MessageErrorConst.RET_OK, award_bag = {}})
    end
end

local function onLabyrinthTempQuit(r, id, msg)
    local acc = accountFor(r, id)
    if acc then
        r:reply(id, {ret = MessageErrorConst.RET_OK})
    end
end

local function lingwenState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.lingwen
    if type(st) ~= "table" then
        st = {chapters = {}, pve_day = 0, pve_num = 0, reg_chapter = 0}
        acc.modules.lingwen = st
    end
    st.chapters = st.chapters or {}
    local d = serverDay(acc)
    if st.pve_day ~= d then
        st.pve_day, st.pve_num = d, 0
    end
    return st
end

local function onLingWenPveChapter(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local st = lingwenState(acc)
    local d = serverDay(acc)
    local list = {}
    local chMod = cfgModule("lingwen_pve_chapter")
    if chMod then
        for i = 1, chMod.length() do
            local row = chMod.indexOf(i)
            local cid = tonumber(field(row, "id", i)) or i
            local cs = st.chapters[tostring(cid)] or {}
            table.insert(list, {
                chapterID = cid,
                pkProcess = cs.pk or {},
                giftProcess = cs.gift or {},
                isPass = cs.isPass and 1 or 0,
                open_day = tonumber(cs.open_day) or d,
            })
        end
    end
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        chapters = list,
        pve_pk_num = tonumber(st.pve_num) or 0,
        chapter = tonumber(st.reg_chapter) or 0,
    })
end

local function onLingWenPveBattle(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local st = lingwenState(acc)
    local cid = math.floor(tonumber(msg.chapter_id) or 1)
    local sid = math.floor(tonumber(msg.stageID) or 1)
    local cs = st.chapters[tostring(cid)]
    if type(cs) ~= "table" then
        cs = {pk = {}, gift = {}, isPass = false, open_day = serverDay(acc)}
        st.chapters[tostring(cid)] = cs
    end
    local seen = false
    for _, v in ipairs(cs.pk) do
        if tonumber(v) == sid then seen = true break end
    end
    if not seen then
        table.insert(cs.pk, sid)
    end
    st.pve_num = (tonumber(st.pve_num) or 0) + 1
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    r:reply(id, {ret = MessageErrorConst.RET_OK, isWin = true, report_id = 0, awards = awards})
    save(acc)
end

local function onLingWenPveReward(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local st = lingwenState(acc)
    local cid = math.floor(tonumber(msg.chapter_id) or 1)
    local cs = st.chapters[tostring(cid)]
    if type(cs) ~= "table" then
        cs = {pk = {}, gift = {}, isPass = false, open_day = serverDay(acc)}
        st.chapters[tostring(cid)] = cs
    end
    local claimed = {}
    for _, rawSid in ipairs(msg.stage_id or {}) do
        local sid = math.floor(tonumber(rawSid) or 0)
        if sid > 0 then
            local dup = false
            for _, v in ipairs(cs.gift) do if tonumber(v) == sid then dup = true break end end
            if not dup then
                table.insert(cs.gift, sid)
                table.insert(claimed, sid)
            end
        end
    end
    local awards = {}
    if #claimed > 0 then
        awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 15000 * #claimed}}
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, chapter_id = cid, stage_id = claimed, awards = awards})
    save(acc)
end

local function onGetLingWenRank(r, id, msg)
    local acc = accountFor(r, id)
    if acc then
        r:reply(id, {ret = MessageErrorConst.RET_OK, rankType = tonumber(msg.rankType) or 1})
    end
end

local function onGetLingWenBattleLog(r, id, msg)
    local acc = accountFor(r, id)
    if acc then
        r:reply(id, {ret = MessageErrorConst.RET_OK, logs = {}})
    end
end

local function onLingWenPvpReg(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local st = lingwenState(acc)
    st.reg_chapter = math.max(tonumber(st.reg_chapter) or 1, 1)
    r:reply(id, {ret = MessageErrorConst.RET_OK})
    save(acc)
end

local function onWestLakeGetBoatGameDetail(r, id, msg)
    local acc = accountFor(r, id)
    if acc then
        r:reply(id, {
            ret = MessageErrorConst.RET_OK,
            sign_in_state = 0,
            game_state = 0,
            race_start_time = 0,
            race_end_time = 0,
        })
    end
end

local function onRedPointClear(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    acc.modules = acc.modules or {}
    acc.modules.red_points_cleared = acc.modules.red_points_cleared or {}
    local k = tostring(tonumber(msg.module_id) or 0) .. ":" .. tostring(tonumber(msg.sub_id) or 0)
    acc.modules.red_points_cleared[k] = now(acc)
    r:reply(id, {ret = MessageErrorConst.RET_OK})
    save(acc)
end

-- =============================================================================
-- Survey Keakraban (DrawingVote / PopupHeroVote: 32812..32815)
-- =============================================================================
local function drawingVoteState(acc)
    local s = M.state(acc)
    s.drawing_votes = type(s.drawing_votes) == "table" and s.drawing_votes or {}
    return s.drawing_votes
end

local function buildDrawingVoteList(acc)
    local votes = {}
    local dv = drawingVoteState(acc)
    local keys = {}
    for k in pairs(dv) do
        local id = tonumber(k)
        if id then table.insert(keys, id) end
    end
    table.sort(keys)
    for _, id in ipairs(keys) do
        table.insert(votes, {id = id, score = math.floor(tonumber(dv[tostring(id)]) or 0)})
    end
    return {votes = votes}
end

local function onDrawingVoteList(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    r:reply(id, buildDrawingVoteList(acc))
end

local function onDrawingVote(r, id, msg)
    local acc = accountFor(r, id)
    if not acc then return end
    local v = type(msg.vote) == "table" and msg.vote or {}
    local heroId = math.floor(tonumber(v.id) or 0)
    local score = math.max(0, math.min(4, math.floor(tonumber(v.score) or 0)))
    if heroId <= 0 then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
        return
    end
    local dv = drawingVoteState(acc)
    dv[tostring(heroId)] = score
    save(acc)
    r:reply(id, {ret = MessageErrorConst.RET_OK})
end

function M.pushInitialData(r, acc)
    r:push(MessageIDConst.ID_S2C_GetSevenDaysData, M.buildDay7(acc))
    r:push(MessageIDConst.ID_S2C_SevenDaysSignNotify, M.buildSign7Notify(acc))
    r:push(MessageIDConst.ID_S2C_GetActCheckin, M.buildCheckin(acc))
    r:push(MessageIDConst.ID_S2C_GetActLevelWelfareInfo, M.buildLevelWelfare(acc))
    r:push(MessageIDConst.ID_S2C_GetActFund, M.buildFund(acc))
    r:push(MessageIDConst.ID_S2C_GetFirstRechargeAward, M.buildFirstRecharge(acc))
    if MessageIDConst.ID_S2C_ActGetRechargeAward then
        r:push(MessageIDConst.ID_S2C_ActGetRechargeAward, M.buildAccumulate(acc))
    end
    if MessageIDConst.ID_S2C_GetOpenActInfo then
        r:push(MessageIDConst.ID_S2C_GetOpenActInfo, M.buildOpenAct(acc))
    end
    r:push(MessageIDConst.ID_S2C_GetCustomActivityInfo, M.buildCustomActivity(acc))
    if MessageIDConst.ID_S2C_GetActHero then
        r:push(MessageIDConst.ID_S2C_GetActHero, M.buildActHero(acc))
    end
    -- PLAN FIX 19: Push snapshot awal Bantuan Erlang saat C2S_Flush agar NewBieData siap menerima push real-time
    if MessageIDConst.ID_S2C_GetNewbieRedHeroData then
        r:push(MessageIDConst.ID_S2C_GetNewbieRedHeroData, buildNewbieData(acc), {silent = true})
    end
end

-- LuaJIT limit: max 60 upvalues per function. Simpan tabel rute di chunk top-level
-- agar M.register hanya menangkap 2 upvalue (M, log) meski jumlah handler > 60.
M._routes = {
    {"ID_C2S_GetSevenDaysData", onGetSevenDaysData},
    {"ID_C2S_SevenDaysReward", onSevenDaysReward},
    {"ID_C2S_SevenDaysShop", onSevenDaysShop},
    {"ID_C2S_SevenDaysSign", onSevenDaysSign},
    {"ID_C2S_GetActCheckin", onGetActCheckin},
    {"ID_C2S_ActCheckin", onActCheckin},
    {"ID_C2S_ActReCheckin", onActReCheckin},
    {"ID_C2S_GetFirstRechargeAward", onGetFirstRechargeAward},
    {"ID_C2S_ActGetRechargeAward", onActGetRechargeAward},
    {"ID_C2S_ActRechargeAward", onActRechargeAward},
    {"ID_C2S_GetActFund", onGetActFund},
    {"ID_C2S_ActFund", onActFund},
    {"ID_C2S_BuyFund", onBuyFund},
    {"ID_C2S_GetActLevelWelfareInfo", onGetActLevelWelfareInfo},
    {"ID_C2S_GetActLevelWelfareAward", onGetActLevelWelfareAward},
    {"ID_C2S_GainDailyLotteryEa", onGainDailyLotteryEa},
    {"ID_C2S_GainDailyGiftKey", onGainDailyGiftKey},
    {"ID_C2S_GetOpenActInfo", onGetOpenActInfo},
    {"ID_C2S_GetOpenActAward", onGetOpenActAward},
    {"ID_C2S_GetCustomActivityInfo", onGetCustomActivityInfo},
    {"ID_C2S_ActNezhaEnter", onActNezhaEnter},
    {"ID_C2S_ActNezhaGacha", onActNezhaGacha},
    {"ID_C2S_ActNezhaLeave", onActNezhaLeave},
    {"ID_C2S_GetTurnTableInfo", onGetTurntableInfo},
    {"ID_C2S_DrawTurnTable", onDrawTurntable},
    {"ID_C2S_SetSpecialSlot", onSetTurntableSlot},
    {"ID_C2S_DrawTurnGetReward", onDrawTurntableReward},
    {"ID_C2S_GetOpenRankInfo", onGetOpenRankInfo},
    {"ID_C2S_OpenRankGainMyReward", onOpenRankGainReward},
    {"ID_C2S_OpenRankRankEndView", onOpenRankRankEndView},
    {"ID_C2S_ActNezhaGetAllRoom", onGetNezhaRooms},
    {"ID_C2S_ActNezhaEnterRoom", onActNezhaEnterRoom},
    {"ID_C2S_ActNezhaLeaveRoom", onActNezhaLeaveRoom},
    {"ID_C2S_ActNezhaAttackMonster", onActNezhaAttackMonster},
    {"ID_C2S_ActNezhaPrayHero", onActNezhaPrayHero},
    {"ID_C2S_ActNezhaParyProgressAward", onActNezhaParyProgressAward},
    {"ID_C2S_ActNezhaStoryReward", onActNezhaStoryReward},
    {"ID_C2S_ActNezhaUpdateStory", onActNezhaUpdateStory},
    {"ID_C2S_GetCampExchangeInfo", onGetCampExchangeInfo},
    {"ID_C2S_ActNezhaCampRockChange", onActNezhaCampRockChange},
    {"ID_C2S_ActNezhaGetRockChangeRecord", onActNezhaGetRockChangeRecord},
    {"ID_C2S_ActNezhaRockChangeBack", onActNezhaRockChangeBack},
    {"ID_C2S_ActNezhaParyGuildAward", onActNezhaParyGuildAward},
    {"ID_C2S_ActNezhaGetAllGift", onActNezhaGetAllGift},
    {"ID_C2S_ActNezhaGuildMembers", onActNezhaGuildMembers},
    {"ID_C2S_ActNezhaSendGift", onActNezhaSendGift},
    {"ID_C2S_ActNezhaReceiveGift", onActNezhaReceiveGift},
    {"ID_C2S_GetNewbieRedHeroData", onGetNewbieData},
    {"ID_C2S_NewbieRedHeroTaskReward", onNewbieTaskReward},
    {"ID_C2S_NewbieRedHeroFinalReward", onNewbieFinalReward},
    {"ID_C2S_GetActHero", onGetActHero},
    {"ID_C2S_LabyrinthGetActInfo", onLabyrinthGetActInfo},
    {"ID_C2S_LabyrinthGetRankInfo", onLabyrinthGetRankInfo},
    {"ID_C2S_LabyrinthGetAwardBagInfo", onLabyrinthGetAwardBagInfo},
    {"ID_C2S_LabyrinthTempQuit", onLabyrinthTempQuit},
    {"ID_C2S_LingWenPveChapter", onLingWenPveChapter},
    {"ID_C2S_LingWenPveBattle", onLingWenPveBattle},
    {"ID_C2S_LingWenPveReward", onLingWenPveReward},
    {"ID_C2S_GetLingWenRank", onGetLingWenRank},
    {"ID_C2S_GetLingWenBattleLog", onGetLingWenBattleLog},
    {"ID_C2S_LingWenPvpReg", onLingWenPvpReg},
    {"ID_C2S_WestLakeGetBoatGameDetail", onWestLakeGetBoatGameDetail},
    {"ID_C2S_RedPointClear", onRedPointClear},
    {"ID_C2S_DrawingVoteList", onDrawingVoteList},
    {"ID_C2S_DrawingVote", onDrawingVote},
}

function M.register(router)
    for _, pair in ipairs(M._routes) do
        local name, fn = pair[1], pair[2]
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    -- Opsional (di-comment di OpenRankData klien, aktifkan otomatis jika didefinisikan di MessageIDConst)
    if MessageIDConst.ID_C2S_OpenRankGetRankDescDetail then
        router:register(MessageIDConst.ID_C2S_OpenRankGetRankDescDetail, onOpenRankGetRankDescDetail)
    end
end

return M
