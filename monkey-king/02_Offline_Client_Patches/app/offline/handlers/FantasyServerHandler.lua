-- =============================================================================
-- FantasyServerHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- PLAN FIX 8 & PLAN FIX 20 : Server Prestise (Fantasy Server SEA-16..30 & TEST-33)
--   * C2S_FantasyServerGet (37730) / S2C_FantasyServerGet (37731)
--   * C2S_FantasySignRewardGet (37732) -> Absen 7 Hari Prestise (bitmask 2^(day-1))
--   * C2S_FantasyMonthCardActivate (37734) -> Gratis Aktivasi Kado Travel (card_id=1)
--   * C2S_FantasyLevelRewardGet (37740) -> Benefit Level Prestise
--   * C2S_FantasyHeroBagSetHero (37736) & C2S_FantasyHeroBagGet (37738)
--   * C2S_FantasyRebateActive (37742) & C2S_FantasyRebateTake (37744)
--   * C2S_FantasyNewSign (37746)
--   * C2S_FantasyGoldSign (37748) & C2S_FantasyGoldRebate (37750)
--   * C2S_FantasyGoldSignRewardGet (37752) & C2S_FantasyGoldSignChoose (37754)
-- =============================================================================

local FantasyServerHandler = {}
local M = FantasyServerHandler

local Inv = require("app.offline.OfflineInventory")

local function log(fmt, ...)
    print("[FantasyServerHandler] " .. string.format(fmt, ...))
end

local function RET()
    return MessageErrorConst
end

local function cfgModule(name)
    local ok, mod = pcall(require, "app.config." .. name)
    return ok and mod or nil
end

local function cfgGet(mod, ...)
    if not mod then return nil end
    local ok, v = pcall(mod.get, ...)
    return ok and v or nil
end

local function field(cfg, key, default)
    if not cfg then return default end
    local ok, v = pcall(function() return cfg[key] end)
    if ok and v ~= nil then return v end
    return default
end

local function num(cfg, key)
    return tonumber(field(cfg, key, 0)) or 0
end

local function currentAcc(r, id)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR})
    end
    return acc
end

local function save(acc)
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
end

local function serverDay(acc)
    local d = G_OfflineDB and G_OfflineDB:getServerDay(acc.server_id) or 1
    return d > 0 and d or 1
end

local function accountDay(acc)
    local now = G_OfflineDB and G_OfflineDB:getServerTime(acc.server_id) or os.time()
    local ctime = tonumber(acc and acc.create_time) or now
    local function resetDayIndex(ts)
        local dt = os.date("*t", ts)
        if not dt then return math.floor(ts / 86400) end
        local base = os.time({year = dt.year, month = dt.month, day = dt.day, hour = 4, min = 0, sec = 0})
        if ts < base then
            base = base - 86400
        end
        return math.floor(base / 86400)
    end
    local diff = resetDayIndex(now) - resetDayIndex(ctime) + 1
    local sDay = serverDay(acc)
    local d = math.max(diff, sDay, 1)
    return d
end

local function calcEndTime(acc, endDay)
    local info = G_OfflineDB and G_OfflineDB:getServerInfo(acc.server_id) or {}
    local openTime = tonumber(info.open_time) or os.time()
    local dt = os.date("*t", openTime)
    local resetBase = openTime
    if dt then
        resetBase = os.time({year = dt.year, month = dt.month, day = dt.day, hour = 4, min = 0, sec = 0})
        if openTime < resetBase then
            resetBase = resetBase - 86400
        end
    end
    return resetBase + (tonumber(endDay) or 15) * 86400
end

function M.state(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.fantasy
    if type(st) ~= "table" then
        st = {}
        acc.modules.fantasy = st
    end
    st.sign_mask = math.floor(tonumber(st.sign_mask) or 0)
    st.month_card_active = (st.month_card_active == true)
    st.level_award = st.level_award or {}
    st.hero_bag = st.hero_bag or {set_hero = 0, record = {}}
    st.hero_bag.record = st.hero_bag.record or {}
    st.gold_sign = st.gold_sign or {}
    st.gold_sign_choose = math.floor(tonumber(st.gold_sign_choose) or 0)
    -- PLAN FIX 20: State persisten untuk Rebate Active/Take, New Sign, Gold Sign/Rebate
    st.rebate_active = (st.rebate_active == true)
    st.fake_money = math.floor(tonumber(st.fake_money) or 0)
    st.new_sign = st.new_sign or {}
    st.rebate_free = st.rebate_free or {}
    st.rebate_pay = st.rebate_pay or {}
    st.rebate_recharge = st.rebate_recharge or {}
    st.gold_rebate_sign = st.gold_rebate_sign or {}
    st.gold_rebate_take = st.gold_rebate_take or {}
    st.return_gold_reward = (st.return_gold_reward == true)
    return st
end

local function buildHeroBag(hb)
    hb = hb or {set_hero = 0, record = {}}
    local recs = {}
    for bagId, heroBaseId in pairs(hb.record or {}) do
        table.insert(recs, {
            bag_id = tonumber(bagId) or 0,
            hero_base_id = tonumber(heroBaseId) or 0,
        })
    end
    table.sort(recs, function(a, b) return a.bag_id < b.bag_id end)
    return {
        record = recs,
        set_hero = math.floor(tonumber(hb.set_hero) or 0),
    }
end

local function buildLevelAwardList(map)
    local list = {}
    for lv, claimed in pairs(map or {}) do
        if claimed then
            table.insert(list, tonumber(lv) or 0)
        end
    end
    table.sort(list)
    return list
end

local function pushRecordMap(out, keyId, map)
    local vals = {}
    for k, v in pairs(map or {}) do
        local ki = tonumber(k)
        local vi = tonumber(v) or 0
        if ki and vi > 0 then
            table.insert(vals, {Key = ki, Value = vi})
        end
    end
    table.sort(vals, function(a, b) return a.Key < b.Key end)
    if #vals > 0 then
        table.insert(out, {Key = keyId, Values = vals})
    end
end

local function buildRecords(st)
    local out = {}
    -- FantasyServerData.lua:168 -> Key 1:NewSign, 2:RebateFree, 3:RebatePay, 4:RechargeRec,
    -- 5:GoldSign, 6:GoldRebate, 7:Gold7DaySign, 8:Gold7DayChoose
    pushRecordMap(out, 1, st.new_sign)
    pushRecordMap(out, 2, st.rebate_free)
    pushRecordMap(out, 3, st.rebate_pay)
    pushRecordMap(out, 4, st.rebate_recharge)
    pushRecordMap(out, 5, st.gold_rebate_sign)
    pushRecordMap(out, 6, st.gold_rebate_take)
    pushRecordMap(out, 7, st.gold_sign)
    if (st.gold_sign_choose or 0) > 0 then
        table.insert(out, {Key = 8, Values = {{Key = 1, Value = st.gold_sign_choose}}})
    end
    return out
end

function M.buildServerGet(acc)
    local st = M.state(acc)
    return {
        ret = RET().RET_OK,
        sign_stats = math.floor(tonumber(st.sign_mask) or 0),
        sign_time = calcEndTime(acc, 15),
        is_active_month_card = (st.month_card_active == true),
        hero_bag = buildHeroBag(st.hero_bag),
        level_has_award = buildLevelAwardList(st.level_award),
        nezha_open = false,
        fake_money = math.floor(tonumber(st.fake_money) or 0),
        records = buildRecords(st),
        return_gold_reward = st.return_gold_reward and 1 or 0,
        gold_open_day = serverDay(acc),
    }
end

local function onFantasyServerGet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, M.buildServerGet(acc))
end

local function isBitSet(mask, day)
    local bitVal = 2 ^ (day - 1)
    return math.floor((tonumber(mask) or 0) / bitVal) % 2 == 1
end

local function onFantasySignRewardGet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local day = math.floor(tonumber(msg.id) or 0)
    local cfg = cfgGet(cfgModule("fantasy_server_sign"), day)
    local st = M.state(acc)
    if not cfg or day < 1 or day > accountDay(acc) or isBitSet(st.sign_mask, day) then
        r:reply(id, {ret = RET().RET_ERROR, id = day})
        return
    end
    st.sign_mask = (tonumber(st.sign_mask) or 0) + (2 ^ (day - 1))
    local awards = {}
    local t1, v1, s1 = num(cfg, "type_1"), num(cfg, "value_1"), num(cfg, "size_1")
    if t1 > 0 and s1 > 0 then
        table.insert(awards, {type = t1, value = v1, size = s1})
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        id = day,
        awards = awards,
        time = calcEndTime(acc, 15),
    })
    log("FantasySignRewardGet day=%d uid=%d mask=%d", day, acc.uid, st.sign_mask)
end

local function onFantasyMonthCardActivate(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local cardId = math.floor(tonumber(msg.card_id) or 1)
    if cardId <= 0 then cardId = 1 end
    local st = M.state(acc)
    if not (G_OfflineDB and G_OfflineDB:isFantasyServer(acc.server_id)) or st.month_card_active then
        r:reply(id, {ret = RET().RET_ERROR, card_id = cardId})
        return
    end
    local okR, RH = pcall(require, "app.offline.handlers.RechargeHandler")
    if not okR or not RH or not RH.activateFreeMonthCard then
        r:reply(id, {ret = RET().RET_ERROR, card_id = cardId})
        return
    end
    local a1 = RH.activateFreeMonthCard(r, acc, cardId)
    if not a1 then
        r:reply(id, {ret = RET().RET_ERROR, card_id = cardId})
        return
    end
    st.month_card_active = true
    save(acc)
    -- Urutan ketat: S2C_FantasyMonthCardActivate dulu, lalu S2C_GetRecharge agar MonthlyCardView refresh ke tombol Klaim
    r:reply(id, {ret = RET().RET_OK, card_id = cardId})
    if RH.pushRecharge then
        RH.pushRecharge(r, acc)
    end
    log("FantasyMonthCardActivate card=%d uid=%d", cardId, acc.uid)
end

local function onFantasyLevelRewardGet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local lv = math.floor(tonumber(msg.level) or 0)
    local cfg = cfgGet(cfgModule("fantasy_server_levelreward"), lv)
    local st = M.state(acc)
    local curLv = tonumber(acc.role and acc.role.level) or 1
    if not cfg or lv <= 0 or curLv < lv or st.level_award[tostring(lv)] then
        r:reply(id, {ret = RET().RET_ERROR, level = lv})
        return
    end
    st.level_award[tostring(lv)] = true
    local awards = {}
    local t1, v1, s1 = num(cfg, "type_1"), num(cfg, "value_1"), num(cfg, "size_1")
    if t1 > 0 and s1 > 0 then
        table.insert(awards, {type = t1, value = v1, size = s1})
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, level = lv, awards = awards})
    log("FantasyLevelRewardGet lv=%d uid=%d", lv, acc.uid)
end

local function onFantasyHeroBagSetHero(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local heroBaseId = math.floor(tonumber(msg.hero_base_id) or 0)
    if heroBaseId <= 0 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local st = M.state(acc)
    st.hero_bag.set_hero = heroBaseId
    save(acc)
    r:reply(id, {ret = RET().RET_OK, hero_bag = buildHeroBag(st.hero_bag)})
end

local function onFantasyHeroBagGet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local bagId = math.floor(tonumber(msg.bag_id) or 0)
    local cfg = cfgGet(cfgModule("fantasy_server_herobag"), bagId)
    local st = M.state(acc)
    if not cfg or bagId <= 0 or st.hero_bag.record[tostring(bagId)] then
        r:reply(id, {ret = RET().RET_ERROR, bag_id = bagId})
        return
    end
    local heroBaseId = tonumber(st.hero_bag.set_hero) or 0
    local awards = {}
    for i = 1, 3 do
        local t = num(cfg, "type" .. i)
        local v = num(cfg, "value" .. i)
        local sz = num(cfg, "size" .. i)
        if t == 9998 and heroBaseId > 0 and sz > 0 then
            local hCfg = cfgGet(cfgModule("hero"), heroBaseId)
            local fragId = hCfg and num(hCfg, "fragment_id") or 0
            if fragId > 0 then
                table.insert(awards, {type = Inv.TYPE_FRAGMENT, value = fragId, size = sz})
            end
        elseif t > 0 and sz > 0 then
            table.insert(awards, {type = t, value = v, size = sz})
        end
    end
    st.hero_bag.record[tostring(bagId)] = heroBaseId
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, bag_id = bagId, awards = awards, hero_bag = buildHeroBag(st.hero_bag)})
end

local function pushSilentServerGet(r, acc)
    if r and acc and MessageIDConst.ID_S2C_FantasyServerGet then
        r:push(MessageIDConst.ID_S2C_FantasyServerGet, M.buildServerGet(acc), {silent = true})
    end
end

local function parseParamAward(key, defaultType, defaultVal, defaultSize)
    local pMod = cfgModule("fantasy_server_paramter")
    local row = cfgGet(pMod, key)
    local content = row and field(row, "content", nil)
    if type(content) == "string" and content ~= "" then
        local a, b, c = content:match("^(%d+)|(%d+)|(%d+)$")
        if a and b and c then
            return {type = tonumber(a), value = tonumber(b), size = tonumber(c)}
        end
    end
    return {type = defaultType, value = defaultVal, size = defaultSize}
end

local function getRebateTier(fakeMoney)
    local repayMod = cfgModule("fantasy_server_repay")
    if not repayMod or not repayMod.length then
        return 1
    end
    local money = math.min(math.max(tonumber(fakeMoney) or 0, 500), 100000)
    local freeAll = (money <= 750) and math.floor(money * 0.5) or math.floor(1.6 * (money ^ 0.794) - 68)
    local maxs = {0, 0, 0, 0, 0}
    for i = 1, repayMod.length() do
        local row = repayMod.indexOf(i)
        if row then
            for s = 1, 5 do
                maxs[s] = maxs[s] + num(row, "size_" .. s)
            end
        end
    end
    for s = 1, 5 do
        if freeAll <= maxs[s] then
            return s
        end
    end
    return 5
end

local function getTotalRechargeAmount(acc, st)
    local rmb = tonumber(acc.role and acc.role.recharge_fake_total) or 0
    local recMod = acc.modules and acc.modules.recharge
    if type(recMod) == "table" then
        rmb = math.max(rmb, tonumber(recMod.total_rmb) or 0, tonumber(recMod.fake_total) or 0)
    end
    local recSum = 0
    for _, v in pairs((st and st.rebate_recharge) or {}) do
        recSum = recSum + (tonumber(v) or 0)
    end
    return math.max(rmb, recSum, tonumber(st and st.fake_money) or 0)
end

-- PLAN FIX 20: 5 C2S Server Fantasy yang sebelumnya UNHANDLED
local function onFantasyRebateActive(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = M.state(acc)
    st.rebate_active = true
    if (st.fake_money or 0) <= 0 then
        local baseMoney = getTotalRechargeAmount(acc, st)
        st.fake_money = math.max(math.floor(baseMoney), 1000)
    end
    save(acc)
    pushSilentServerGet(r, acc)
    r:reply(id, {ret = RET().RET_OK})
    log("FantasyRebateActive uid=%d fake_money=%d", acc.uid, st.fake_money)
end

local function onFantasyRebateTake(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local mode = math.floor(tonumber(msg.mode) or 0)
    local idx = math.floor(tonumber(msg.idx) or 0)
    local st = M.state(acc)
    local openDay = math.max(serverDay(acc), accountDay(acc))
    if idx < 1 or (mode ~= 2 and mode ~= 3) then
        r:reply(id, {ret = RET().RET_ERROR, mode = mode, idx = idx, awards = {}})
        return
    end
    local awards = {}
    if mode == 2 then
        -- Rebate gratis harian (fantasy_server_repay)
        local row = cfgGet(cfgModule("fantasy_server_repay"), idx)
        if not row or idx > openDay or st.rebate_free[tostring(idx)] then
            r:reply(id, {ret = RET().RET_ERROR, mode = mode, idx = idx, awards = {}})
            return
        end
        local tier = getRebateTier(st.fake_money)
        local t = num(row, "type")
        local v = num(row, "value")
        local sz = num(row, "size_" .. tier)
        if t <= 0 then t = Inv.TYPE_RESOURCE end
        if v <= 0 then v = 146 end
        if sz <= 0 then sz = 30 end
        st.rebate_free[tostring(idx)] = sz
        table.insert(awards, {type = t, value = v, size = sz})
    else
        -- mode == 3: Rebate berbayar sesuai total recharge
        if st.rebate_pay[tostring(idx)] then
            r:reply(id, {ret = RET().RET_ERROR, mode = mode, idx = idx, awards = {}})
            return
        end
        local paidDone = 0
        for _, val in pairs(st.rebate_pay) do
            paidDone = paidDone + (tonumber(val) or 0)
        end
        local totalRec = getTotalRechargeAmount(acc, st)
        local claimAmt = math.max(math.floor(totalRec - paidDone), 0)
        if claimAmt <= 0 then
            r:reply(id, {ret = RET().RET_ERROR, mode = mode, idx = idx, awards = {}})
            return
        end
        local payResId = 146
        local pMod = cfgModule("fantasy_server_paramter")
        local pRow = cfgGet(pMod, "FS_REPAY_PAY_RES")
        if pRow and tonumber(field(pRow, "content", nil)) then
            payResId = tonumber(field(pRow, "content", nil))
        end
        st.rebate_pay[tostring(idx)] = claimAmt
        table.insert(awards, {type = Inv.TYPE_RESOURCE, value = payResId, size = claimAmt})
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    pushSilentServerGet(r, acc)
    r:reply(id, {ret = RET().RET_OK, mode = mode, idx = idx, awards = awards})
    log("FantasyRebateTake mode=%d idx=%d uid=%d", mode, idx, acc.uid)
end

local function onFantasyNewSign(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local mode = math.floor(tonumber(msg.mode) or 1)
    local idx = math.floor(tonumber(msg.idx) or 0)
    local cfg = cfgGet(cfgModule("fantasy_server_new_sign"), idx)
    local st = M.state(acc)
    local openDay = math.max(serverDay(acc), accountDay(acc))
    if not cfg or idx < 1 or idx > openDay or st.new_sign[tostring(idx)] then
        r:reply(id, {ret = RET().RET_ERROR, mode = mode, idx = idx, awards = {}})
        return
    end
    st.new_sign[tostring(idx)] = 1
    local awards = {}
    local t1, v1, s1 = num(cfg, "type_1"), num(cfg, "value_1"), num(cfg, "size_1")
    if t1 > 0 and s1 > 0 then
        table.insert(awards, {type = t1, value = v1, size = s1})
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    pushSilentServerGet(r, acc)
    r:reply(id, {ret = RET().RET_OK, mode = mode, idx = idx, awards = awards})
    log("FantasyNewSign idx=%d uid=%d", idx, acc.uid)
end

local function onFantasyGoldSign(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local idx = math.floor(tonumber(msg.idx) or 0)
    local st = M.state(acc)
    local awards = {}
    if idx == 0 then
        -- Hadiah spesial return gold (FS_RETURN_GOLD_REWARD)
        if st.return_gold_reward then
            r:reply(id, {ret = RET().RET_ERROR, idx = idx, awards = {}})
            return
        end
        st.return_gold_reward = true
        table.insert(awards, parseParamAward("FS_RETURN_GOLD_REWARD", Inv.TYPE_ITEM, 54001, 160))
    else
        local cfg = cfgGet(cfgModule("fantasy_server_gold_reward_sign"), idx)
        if not cfg or idx < 1 or idx > serverDay(acc) or st.gold_rebate_sign[tostring(idx)] then
            r:reply(id, {ret = RET().RET_ERROR, idx = idx, awards = {}})
            return
        end
        st.gold_rebate_sign[tostring(idx)] = 1
        local t1, v1, s1 = num(cfg, "type1"), num(cfg, "value1"), num(cfg, "size1")
        if t1 > 0 and s1 > 0 then
            table.insert(awards, {type = t1, value = v1, size = s1})
        end
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    pushSilentServerGet(r, acc)
    r:reply(id, {ret = RET().RET_OK, idx = idx, awards = awards})
    log("FantasyGoldSign idx=%d uid=%d", idx, acc.uid)
end

local function onFantasyGoldRebate(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local idx = math.floor(tonumber(msg.idx) or 0)
    local cfg = cfgGet(cfgModule("fantasy_server_gold_reward_recharge"), idx)
    local st = M.state(acc)
    if not cfg or idx < 1 or st.gold_rebate_take[tostring(idx)] then
        r:reply(id, {ret = RET().RET_ERROR, idx = idx, awards = {}})
        return
    end
    local reqRecharge = num(cfg, "recharge")
    local curRecharge = getTotalRechargeAmount(acc, st)
    if reqRecharge > 0 and curRecharge < reqRecharge then
        r:reply(id, {ret = RET().RET_ERROR, idx = idx, awards = {}})
        return
    end
    st.gold_rebate_take[tostring(idx)] = 1
    local awards = {}
    local t1, v1, s1 = num(cfg, "type1"), num(cfg, "value1"), num(cfg, "size1")
    if t1 > 0 and s1 > 0 then
        table.insert(awards, {type = t1, value = v1, size = s1})
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    pushSilentServerGet(r, acc)
    r:reply(id, {ret = RET().RET_OK, idx = idx, awards = awards})
    log("FantasyGoldRebate idx=%d uid=%d", idx, acc.uid)
end

local function onFantasyGoldSignRewardGet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local day = math.floor(tonumber(msg.id) or 0)
    local cfg = cfgGet(cfgModule("fantasy_server_gold_sign"), day)
    local st = M.state(acc)
    if not cfg or day < 1 or day > accountDay(acc) or (tonumber(st.gold_sign[tostring(day)]) or 0) >= 1 then
        r:reply(id, {ret = RET().RET_ERROR, id = day})
        return
    end
    local awards = {}
    local t1, v1, s1 = num(cfg, "type_1"), num(cfg, "value_1"), num(cfg, "size_1")
    if t1 == 99 then
        -- Hari ke-7: hadiah pilihan hero emas dari C2S_FantasyGoldSignChoose
        local chosen = math.floor(tonumber(st.gold_sign_choose) or 0)
        if chosen <= 0 then
            r:reply(id, {ret = RET().RET_ERROR, id = day})
            return
        end
        table.insert(awards, {type = Inv.TYPE_HERO, value = chosen, size = 1})
    elseif t1 > 0 and s1 > 0 then
        table.insert(awards, {type = t1, value = v1, size = s1})
    end
    st.gold_sign[tostring(day)] = 1
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = day, awards = awards, time = calcEndTime(acc, 15)})
    log("FantasyGoldSignRewardGet day=%d uid=%d", day, acc.uid)
end

local function onFantasyGoldSignChoose(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local dayId = math.floor(tonumber(msg.id) or 7)
    local awardId = math.floor(tonumber(msg.award_id or msg.id) or 0)
    if awardId <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, id = dayId})
        return
    end
    local st = M.state(acc)
    st.gold_sign_choose = awardId
    save(acc)
    pushSilentServerGet(r, acc)
    -- Sesuai FantasyServerData.lua:427 & SevenDayGoldLayer.lua:78 -> kembalikan id hari (7)
    r:reply(id, {ret = RET().RET_OK, id = dayId})
    log("FantasyGoldSignChoose day=%d award_id=%d uid=%d", dayId, awardId, acc.uid)
end

function M.pushInitialData(r, acc)
    if not r or not acc then return end
    if G_OfflineDB and G_OfflineDB:isFantasyServer(acc.server_id) then
        if MessageIDConst.ID_S2C_FantasyServerGet then
            r:push(MessageIDConst.ID_S2C_FantasyServerGet, M.buildServerGet(acc))
        end
        local okR, RH = pcall(require, "app.offline.handlers.RechargeHandler")
        if okR and RH and RH.pushRecharge then
            RH.pushRecharge(r, acc)
        end
    end
end

function M.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        end
    end
    reg("ID_C2S_FantasyServerGet", onFantasyServerGet)
    reg("ID_C2S_FantasySignRewardGet", onFantasySignRewardGet)
    reg("ID_C2S_FantasyMonthCardActivate", onFantasyMonthCardActivate)
    reg("ID_C2S_FantasyLevelRewardGet", onFantasyLevelRewardGet)
    reg("ID_C2S_FantasyHeroBagSetHero", onFantasyHeroBagSetHero)
    reg("ID_C2S_FantasyHeroBagGet", onFantasyHeroBagGet)
    reg("ID_C2S_FantasyRebateActive", onFantasyRebateActive)
    reg("ID_C2S_FantasyRebateTake", onFantasyRebateTake)
    reg("ID_C2S_FantasyNewSign", onFantasyNewSign)
    reg("ID_C2S_FantasyGoldSign", onFantasyGoldSign)
    reg("ID_C2S_FantasyGoldRebate", onFantasyGoldRebate)
    reg("ID_C2S_FantasyGoldSignRewardGet", onFantasyGoldSignRewardGet)
    reg("ID_C2S_FantasyGoldSignChoose", onFantasyGoldSignChoose)
end

return FantasyServerHandler
