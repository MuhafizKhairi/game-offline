-- =============================================================================
-- PassAndPayPackHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_7.5 / Plan 21B : Universal payId Resolver + Battle Pass / WarOrder / Level Order /
--                        Fund tambahan / Special First Pay / Login Discount
--
-- Sambungan: RechargeHandler.purchase -> M.onRecharge(r, acc, payConfig, op, {shop_info, card})
--   (dipanggil SAMA PERSIS untuk FREEPAY, potong Saldo Voucher $, maupun C2S_CouponRecharge).
--
-- Universal payId Resolver (M.PAY_TABLES): setiap pay id di tabel paket berbayar dipetakan ke
--   barisnya. Isi paket dibaca generik dari kolom type_N/value_N/size_N, typeN/valueN/sizeN,
--   reward_typeN.., goods_typeN.., award_typeN.., type/value/size|num, item_type/value/size,
--   rewardback_*, string "6|5|5" (lantern_gift) -> langsung masuk OfflineInventory + ikut
--   rewards S2C_RechargeNotice (PopupGetRewards). Tabel yang sudah ditangani modul lain tidak
--   diulang: shop_fix/shop_active (RechargeHandler), act_monthcard, act_fund_group &
--   act_level_welfare (ActivityAndMiniGameHandler). Bila pay id sudah memberi barang toko
--   (shop_info) / Kartu Bulanan, isi generik tidak diberikan lagi (anti dobel).
--
-- Jenis khusus (status/klaim):
--   Battle Pass utama (battlepass_parameter price1/2/3) : war_order 1 NORMAL / 2 MASTER (+10 level
--       untuk MASTER), bonus 元宝 battlepass_buy_reward, push S2C_BuyWarOrder + S2C_GetWarOrderInfo.
--       C2S_GetWarOrderInfo / GetWarOrderAward (color 0 gratis, 1 normal, 2 master) /
--       GetWarOrderTask / BuyWarOrderLevel (元宝) / BuyWarOrder.
--   WarOrder mini (battlepassmini / battlepassmini_pro) : color 1 (豪华). Daftar sub-aktivitas
--       CustomAct belum disimulasikan offline -> saat dibeli SELURUH hadiah jalur berbayar
--       semua level langsung masuk (tercatat terklaim). C2S_WarOrderGetAward / GetTask / BuyLevel.
--   Level Order (level_order_function/award) : isPay + C2S_GetLevelOrderInfo / GainLevelOrderAward.
--   Fund tambahan (fund_group 49 grup + fund_config) : C2S_GetFundsInfo / GainFundAward /
--       BuyFundTicket / GainServerAward. fund_treasure_tree_config -> tercatat + 仙玉 return_num.
--   Special First Pay (special_first_pay) : C2S_GetFirstGiftInfo / GetFirstGiftAward (2 bisa klaim).
--   Login Discount (act_login_discount) : C2S_GetActLoginDiscount / BuyActLoginDiscount.
--   7-Day Pro (seven_days_pro -> seven_days_pro_good) : semua hari langsung masuk.
-- Data akun: acc.modules.paypack = {bought = {["tabel:baris"] = n}}, battlepass, war_order,
--   level_order, fund2, first_gift, login_discount.
-- =============================================================================

local M = {}

local Inv = require("app.offline.OfflineInventory")

M.PRICE_RMB = 99
M.RES_DIAMOND = 2           -- 元宝 (harga level Battle Pass & bonus beli pass)
M.BP_MASTER_BONUS_LEVEL = 10
M.SEVEN_GOODS_PAY_ID = 10901 -- Barisan Summon (Recharge7DayGiftView / seven_days_goods)

M.PAY_TABLES = {
    {name = "act_login_discount", pay = {"price_value"}, ptype = "price_type", kind = "login_discount"},
    {name = "act_level_discount", pay = {"price_value"}, ptype = "price_type", kind = "level_discount"},
    {name = "daily_pkg", pay = {"price_value"}, ptype = "price_type", kind = "daily_pkg"},
    {name = "special_first_pay", pay = {"price_value"}, ptype = "price_type", kind = "first_gift"},
    {name = "seven_days_pro", pay = {"pay"}, kind = "seven_pro"},
    {name = "zero_pay_shopping", pay = {"price1_value"}, ptype = "price1_type", kind = "zero_pay"},
    {name = "gacha_skin_gift", pay = {"pay_id"}, kind = "gacha_skin_gift"},
    {name = "fantasy_server_herobag", pay = {"price1_value"}, ptype = "price1_type"},
    {name = "shop_hero_bag", pay = {"price1_value"}, ptype = "price1_type"},
    {name = "optional_gift", pay = {"price_value"}, ptype = "price_type", kind = "optional_gift"},
    {name = "relay_award", pay = {"price_value"}, ptype = "price_type"},
    {name = "mount_active_gift", pay = {"pay_id"}},
    {name = "spring_festival_gift", pay = {"pay1", "pay2"}},
    {name = "lantern_gift", pay = {"pay_id"}},
    {name = "summer_helpgift", pay = {"pay_id1", "pay_id2", "pay_id3", "pay_id4", "pay_id5"}, kind = "helpgift"},
    {name = "summer_newshop", pay = {"or_price1_value"}, ptype = "or_price1_type"},
    {name = "national_day_sign", pay = {"pay"}},
    {name = "mayday_guild_bonus", pay = {"price_value"}, ptype = "price_type"},
    {name = "richkitty_charge", pay = {"cost_value"}, ptype = "cost_type"},
    {name = "shopping_festival_pdd", pay = {"pay_id"}},
    {name = "return_special", pay = {"pay_id"}},
    {name = "return_three", pay = {"pay_id"}, kind = "template"},
    {name = "draw_sprint_type", pay = {"pay_id"}, kind = "unlock"},
    {name = "fund_group", pay = {"pay_value"}, ptype = "pay_type", kind = "fund"},
    {name = "fund_treasure_tree_config", pay = {"pay_id1", "pay_id2"}, kind = "tree_fund"},
    {name = "level_order_function", pay = {"pay_value"}, ptype = "pay_type", kind = "level_order"},
    {name = "battlepassmini", pay = {"pay_id"}, kind = "mini"},
    {name = "battlepassmini_pro", pay = {"pay_id"}, kind = "mini_pro"},
}
-- jenis yang tetap diproses walau pay id juga memberi barang toko (status, bukan isi dobel)
M.STATE_KINDS = {first_gift = true, fund = true, tree_fund = true, level_order = true, mini = true,
                 mini_pro = true, unlock = true, login_discount = true, level_discount = true,
                 daily_pkg = true, gacha_skin_gift = true, seven_pro = true, optional_gift = true}

local function log(fmt, ...)
    print("[PassAndPayPack] " .. string.format(fmt, ...))
end

local function RET()
    return MessageErrorConst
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

local function num(cfg, key)
    return tonumber(field(cfg, key, 0)) or 0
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

local function modOf(acc, name)
    acc.modules = acc.modules or {}
    if type(acc.modules[name]) ~= "table" then
        acc.modules[name] = {}
    end
    return acc.modules[name]
end

local function now(acc)
    return G_OfflineDB:getServerTime(acc.server_id)
end

local function serverDay(acc)
    local d = G_OfflineDB:getServerDay(acc.server_id)
    return d > 0 and d or 1
end

local function dayStart(t)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec = 0, 0, 0
    return os.time(d)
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

local function grant(r, acc, awards)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    return awards
end

local function merge(list)
    local out, idx = {}, {}
    for _, a in ipairs(list) do
        if (a.type or 0) > 0 and (a.size or 0) > 0 then
            local k = a.type .. ":" .. a.value
            if idx[k] then
                idx[k].size = idx[k].size + a.size
            else
                idx[k] = {type = a.type, value = a.value, size = a.size}
                table.insert(out, idx[k])
            end
        end
    end
    return out
end
M.merge = merge

local function payCfg(payId)
    return cfgGet(cfgModule("pay"), payId)
end

local function confirmPay(r, payId)
    local p = payCfg(payId)
    local okR, RH = pcall(require, "app.offline.handlers.RechargeHandler")
    if p and okR and RH then
        return RH.confirmPay(p, r)
    end
    return false
end

-- =============================================================================
-- Ekstraksi isi paket generik
-- =============================================================================
local PATTERNS = {
    {"type_%d", "value_%d", "size_%d"}, {"type%d", "value%d", "size%d"},
    {"reward_type%d", "reward_value%d", "reward_size%d"}, {"goods_type%d", "goods_value%d", "goods_size%d"},
    {"award_type%d", "award_value%d", "award_size%d"},
}
local SINGLES = {
    {"type", "value", "size"}, {"type", "value", "num"}, {"item_type", "value", "size"},
    {"goods_type", "goods_value", "goods_size"}, {"rewardback_type", "rewardback_value", "rewardback_size"},
}

local function splitNums(v)
    local list = {}
    for s in string.gmatch(tostring(v or ""), "[^|]+") do
        table.insert(list, tonumber(s) or 0)
    end
    return list
end

function M.rowRewards(mod, row)
    local out = {}
    local function has(k)
        local ok, v = pcall(mod.hasKey, k)
        return ok and v
    end
    for _, p in ipairs(PATTERNS) do
        for i = 1, 10 do
            local tk, vk, sk = string.format(p[1], i), string.format(p[2], i), string.format(p[3], i)
            if has(tk) and has(vk) and has(sk) then
                local t, v, s = num(row, tk), num(row, vk), num(row, sk)
                if t > 0 and t < 990 and s > 0 then
                    table.insert(out, {type = t, value = v, size = s})
                end
            end
        end
    end
    for _, p in ipairs(SINGLES) do
        if has(p[1]) and has(p[2]) and has(p[3]) then
            local tv, vv, sv = field(row, p[1]), field(row, p[2]), field(row, p[3])
            if type(tv) == "string" then
                local ts, vs, ss = splitNums(tv), splitNums(vv), splitNums(sv)
                for i = 1, #ts do
                    if (ts[i] or 0) > 0 and (ss[i] or 0) > 0 then
                        table.insert(out, {type = ts[i], value = vs[i] or 0, size = ss[i]})
                    end
                end
            else
                local t, v, s = tonumber(tv) or 0, tonumber(vv) or 0, tonumber(sv) or 0
                if t > 0 and t < 990 and s > 0 then
                    table.insert(out, {type = t, value = v, size = s})
                end
            end
        end
    end
    return merge(out)
end

-- =============================================================================
-- Index pay id -> baris tabel paket
-- =============================================================================
local cache = {}

function M.payIndex()
    if cache.idx then
        return cache.idx
    end
    local idx = {}
    for _, spec in ipairs(M.PAY_TABLES) do
        local mod = cfgModule(spec.name)
        if mod then
            for i = 1, mod.length() do
                local row = mod.indexOf(i)
                local typeOk = true
                if spec.ptype then
                    typeOk = num(row, spec.ptype) == M.PRICE_RMB
                end
                for ci, col in ipairs(spec.pay) do
                    local pid = num(row, col)
                    if typeOk and pid > 100 then
                        idx[pid] = idx[pid] or {}
                        table.insert(idx[pid], {spec = spec, mod = mod, row = row, index = i, col = ci})
                    end
                end
            end
        end
    end
    cache.idx = idx
    return idx
end

-- pay id Battle Pass utama: [payId] = "price1" | "price2" | "price3"
function M.bpParam(key)
    for _, p in ipairs(rows("battlepass_parameter")) do
        if p.key == key then
            return p.content
        end
    end
    return nil
end

function M.bpPayKind(payId)
    for _, k in ipairs({"price1", "price2", "price3"}) do
        if tonumber(M.bpParam("battlepass_" .. k)) == payId then
            return k
        end
    end
    return nil
end

-- semua pay id yang dikenali resolver (dipakai uji audit)
function M.knownPayIds()
    local set = {}
    for pid in pairs(M.payIndex()) do
        set[pid] = true
    end
    for _, k in ipairs({"price1", "price2", "price3"}) do
        local v = tonumber(M.bpParam("battlepass_" .. k))
        if v then
            set[v] = true
        end
    end
    set[M.SEVEN_GOODS_PAY_ID] = true
    return set
end

function M.hasPayId(payId)
    payId = tonumber(payId) or 0
    if payId <= 0 then
        return false
    end
    if payId == M.SEVEN_GOODS_PAY_ID or M.bpPayKind(payId) ~= nil then
        return true
    end
    local entries = M.payIndex()[payId]
    return entries ~= nil and #entries > 0
end

local function state(acc)
    local s = modOf(acc, "paypack")
    s.bought = s.bought or {}
    return s
end

local function keyOf(e)
    return e.spec.name .. ":" .. e.index
end

-- =============================================================================
-- Battle Pass utama (战令 / 卷宗)
-- =============================================================================
function M.bpTurnInfo(acc)
    local list = rows("battlepass")
    local dur = math.max(tonumber(M.bpParam("battlepass_time")) or 28, 1)
    local day = serverDay(acc)
    local cycle = math.floor((day - 1) / dur)
    local row = list[(cycle % math.max(#list, 1)) + 1]
    local openDay = dayStart(now(acc)) - (day - 1) * 86400
    local open = openDay + cycle * dur * 86400
    return row, open, open + dur * 86400
end

function M.bpState(acc)
    local s = modOf(acc, "battlepass")
    local row, open, close = M.bpTurnInfo(acc)
    local turn = row and row.turn or 1
    if s.turn ~= turn or s.open_time ~= open then
        local keepNew = s.turn ~= nil
        for k in pairs(s) do
            s[k] = nil
        end
        s.turn, s.open_time, s.end_time = turn, open, close
        s.stage = row and row.reward_level_stage or turn
        s.war_order, s.level, s.exp = 0, 0, 0
        s.claimed, s.tasks = {}, {}
        s.is_new = keepNew
    end
    s.row = nil
    local d, w = serverDay(acc), math.floor((serverDay(acc) - 1) / 7)
    if s.task_day ~= d then
        s.task_day, s.daily_claimed = d, {}
    end
    if s.task_week ~= w then
        s.task_week, s.weekly_claimed, s.week_exp = w, {}, 0
    end
    return s, row
end

local function bpLimit(row)
    return math.max(num(row, "battlepass_level_limit"), 1), math.max(num(row, "battlepass_level_exp"), 1)
end

function M.bpAddExp(acc, exp)
    local s, row = M.bpState(acc)
    local limit, per = bpLimit(row)
    s.exp = (s.exp or 0) + exp
    s.week_exp = (s.week_exp or 0) + exp
    while s.level < limit and s.exp >= per do
        s.exp = s.exp - per
        s.level = s.level + 1
    end
    if s.level >= limit then
        s.exp = 0
    end
end

local function bpTaskRows()
    return rows("battlepass_task")
end

-- progres tugas: login = 1, tipe lain dianggap tercapai (sistem asal belum semuanya
-- disimulasikan offline; sama dengan kebijakan 7-Day Carnival Batch 7)
function M.bpTaskProgress(acc, reqType)
    if reqType == 10201 then
        return 1
    end
    local maxV = 0
    for _, c in ipairs(bpTaskRows()) do
        if c.require_type == reqType then
            maxV = math.max(maxV, c.require_value or 0)
        end
    end
    return maxV
end

local function bpTaskList(acc, s, tab)
    local byType, order = {}, {}
    local lv = acc.role and acc.role.level or 1
    local claimed = (tab == 1) and s.daily_claimed or s.weekly_claimed
    for _, c in ipairs(bpTaskRows()) do
        if (c.tab or 1) == tab and lv >= (c.level_star or 0) and lv <= math.max(c.level_end or 9999, 1) then
            local t = byType[c.require_type]
            if not t then
                t = {id = c.require_type, type = tab, value = M.bpTaskProgress(acc, c.require_type), id_slice = {}}
                byType[c.require_type] = t
                table.insert(order, t)
            end
            if claimed[tostring(c.id)] then
                table.insert(t.id_slice, c.id)
            end
        end
    end
    return order
end

function M.buildWarOrderInfo(acc)
    local s, row = M.bpState(acc)
    local limit = bpLimit(row)
    local stage = {}
    for lv = 1, math.min(s.level, limit) do
        for color = 0, s.war_order do
            table.insert(stage, {level = lv, color = color, status = s.claimed[lv .. ":" .. color] and 1 or 0})
        end
    end
    local wk = math.floor((serverDay(acc) - 1) / 7)
    local openDay = dayStart(now(acc)) - (serverDay(acc) - 1) * 86400
    local info = {
        turn = s.turn, stageId = s.stage or s.turn, open_time = s.open_time, end_time = s.end_time,
        war_order = s.war_order, level = s.level, exp = s.exp, weekExp = s.week_exp or 0,
        last_day_fresh_time = dayStart(now(acc)), last_week_fresh_time = openDay + wk * 7 * 86400,
        daily_tasks = bpTaskList(acc, s, 1), Weekly_tasks = bpTaskList(acc, s, 2), stage_awards = stage,
        user_daily_level = acc.role and acc.role.level or 1, user_weekly_level = acc.role and acc.role.level or 1,
        week_end_time = openDay + (wk + 1) * 7 * 86400, is_new_act = s.is_new == true,
    }
    s.is_new = false
    return info
end

function M.pushWarOrderInfo(r, acc)
    r:push(MessageIDConst.ID_S2C_GetWarOrderInfo, {ret = RET().RET_OK, war_order = M.buildWarOrderInfo(acc)})
end

-- hadiah level lv untuk color (0 gratis, 1 normal, 2 master)
function M.bpLevelAward(stage, lv, color)
    local rw = cfgGet(cfgModule("battlepass_level_reward"), stage, lv)
    if not rw then
        return nil
    end
    local g = "gear" .. (color + 1)
    local t, v, sz = num(rw, g .. "_type"), num(rw, g .. "_value"), num(rw, g .. "_size")
    if t > 0 and sz > 0 then
        return {type = t, value = v, size = sz}
    end
    return nil
end

-- beli Battle Pass (dipanggil dari onRecharge)
function M.bpBuy(r, acc, op, kind)
    local s = M.bpState(acc)
    local before = s.war_order
    local target = (kind == "price1") and 1 or 2
    if before >= target then
        return {}
    end
    local bonus = splitNums(M.bpParam("battlepass_buy_reward"))
    local dia = 0
    if target == 1 then
        dia = bonus[1] or 0
    else
        dia = (bonus[2] or 0) + ((before < 1 and kind == "price2") and (bonus[1] or 0) or 0)
    end
    s.war_order = target
    if target == 2 then
        local _, row = M.bpState(acc)
        local limit = bpLimit(row)
        s.level = math.min(s.level + M.BP_MASTER_BONUS_LEVEL, limit)
    end
    local awards = {}
    if dia > 0 then
        awards = {{type = Inv.TYPE_RESOURCE, value = M.RES_DIAMOND, size = dia}}
        Inv.addAwards(acc, op, awards)
    end
    r:push(MessageIDConst.ID_S2C_BuyWarOrder, {ret = RET().RET_OK, war_order = target, awards = awards})
    M.pushWarOrderInfo(r, acc)
    return awards
end

local function onGetWarOrderInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, war_order = M.buildWarOrderInfo(acc)})
        save(acc)
    end
end

local function onBuyWarOrder(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local want = tonumber(msg.war_order) or 1
    local s = M.bpState(acc)
    if s.war_order < want then
        local key = (want == 1) and "price1" or ((s.war_order >= 1) and "price3" or "price2")
        confirmPay(r, tonumber(M.bpParam("battlepass_" .. key)) or 0)   -- -> onRecharge -> push S2C_BuyWarOrder
    end
    if s.war_order < want then
        r:reply(id, {ret = RET().RET_ERROR, war_order = s.war_order})
    end
end

local function onGetWarOrderAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local s = M.bpState(acc)
    local lvReq, colorReq, all = tonumber(msg.level) or 0, tonumber(msg.color) or 0, msg.award_all == true
    local awards = {}
    local function take(lv, color)
        local k = lv .. ":" .. color
        if lv >= 1 and lv <= s.level and color <= s.war_order and not s.claimed[k] then
            local a = M.bpLevelAward(s.stage or s.turn, lv, color)
            s.claimed[k] = true
            if a then
                table.insert(awards, a)
            end
        end
    end
    if all then
        for lv = 1, s.level do
            for color = 0, s.war_order do
                take(lv, color)
            end
        end
    else
        take(lvReq, colorReq)
    end
    awards = merge(awards)
    if #awards == 0 then
        r:reply(id, {ret = RET().RET_ERROR, level = lvReq, color = colorReq, award_all = all})
        return
    end
    grant(r, acc, awards)
    r:reply(id, {ret = RET().RET_OK, level = lvReq, color = colorReq, award_all = all, awards = awards})
    M.pushWarOrderInfo(r, acc)
    save(acc)
end

local function onGetWarOrderTask(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local tid = tonumber(msg.task_id) or 0
    local cfg = cfgGet(cfgModule("battlepass_task"), tid)
    local s = M.bpState(acc)
    local claimed = cfg and (((cfg.tab or 1) == 1) and s.daily_claimed or s.weekly_claimed)
    if not cfg or claimed[tostring(tid)] or M.bpTaskProgress(acc, cfg.require_type) < (cfg.require_value or 0) then
        r:reply(id, {ret = RET().RET_ERROR, task_id = tid})
        return
    end
    claimed[tostring(tid)] = true
    local exp = cfg.exp or 0
    if s.war_order >= 1 then
        exp = math.floor(exp * (1 + (tonumber(M.bpParam("battlepass_exp_addition")) or 0) / 1000))
    end
    M.bpAddExp(acc, exp)
    r:reply(id, {ret = RET().RET_OK, task_id = tid, exp = exp})
    M.pushWarOrderInfo(r, acc)
    save(acc)
end

local function onBuyWarOrderLevel(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local up = math.max(tonumber(msg.up_level) or 1, 1)
    local s, row = M.bpState(acc)
    local limit = bpLimit(row)
    up = math.min(up, limit - s.level)
    local cost = up * math.max(num(row, "battlepass_level_price"), 0)
    if up <= 0 or Inv.getCurrency(acc, M.RES_DIAMOND) < cost then
        r:reply(id, {ret = RET().RET_ERROR, up_level = tonumber(msg.up_level) or 0})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_RESOURCE, M.RES_DIAMOND, cost)
    Inv.flush(r, op)
    s.level = s.level + up
    r:reply(id, {ret = RET().RET_OK, up_level = up, level = s.level})
    M.pushWarOrderInfo(r, acc)
    save(acc)
end

-- =============================================================================
-- WarOrder mini (battlepassmini / battlepassmini_pro)
-- =============================================================================
local function miniTables(kind)
    if kind == "mini" then
        return "battlepassmini", "battlepassmini_level_reward", "battlepassmini_task"
    end
    return "battlepassmini_pro", "battlepassmini_pro_level_reward", "battlepassmini_pro_task"
end

function M.miniState(acc, kind, warId)
    local w = modOf(acc, "war_order")
    w.passes = w.passes or {}
    w.acts = w.acts or {}
    local key = kind .. ":" .. warId
    local s = w.passes[key]
    if not s then
        s = {kind = kind, war_id = warId, level = 0, exp = 0, color = 0, claimed = {}, task_day = 0, tasks = {}}
        w.passes[key] = s
    end
    return s
end

local function miniCfg(kind, warId)
    local t = miniTables(kind)
    return cfgGet(cfgModule(t), warId)
end

function M.miniLevelAward(kind, bank, lv, color)
    local _, rt = miniTables(kind)
    local rw = cfgGet(cfgModule(rt), bank, lv)
    if not rw then
        return nil
    end
    local g = "gear" .. (color + 1)
    local t, v, sz = num(rw, g .. "_type"), num(rw, g .. "_value"), num(rw, g .. "_size")
    if t > 0 and sz > 0 then
        return {type = t, value = v, size = sz}
    end
    return nil
end

local function miniBuy(acc, op, kind, warId)
    local s = M.miniState(acc, kind, warId)
    if s.color >= 1 then
        return {}
    end
    s.color = 1
    local cfg = miniCfg(kind, warId)
    local bank, maxLv = num(cfg, "reward_bank"), num(cfg, "level_max")
    local awards = {}
    for lv = 1, math.max(maxLv, 0) do
        local a = M.miniLevelAward(kind, bank, lv, 1)
        s.claimed[lv .. ":1"] = true
        if a then
            table.insert(awards, a)
        end
    end
    awards = merge(awards)
    Inv.addAwards(acc, op, awards)
    return awards
end

-- act_id -> {kind, war_id}: dipetakan saat pertama kali dipakai; act tak dikenal = id battlepassmini_pro
local function miniOfAct(acc, actId)
    local w = modOf(acc, "war_order")
    w.acts = w.acts or {}
    local m = w.acts[tostring(actId)]
    if m then
        return m.kind, m.war_id
    end
    if miniCfg("mini_pro", actId) then
        return "mini_pro", actId
    end
    if miniCfg("mini", actId) then
        return "mini", actId
    end
    return nil
end

local function miniStageList(s)
    local list = {}
    for k in pairs(s.claimed) do
        local lv, c = string.match(k, "^(%d+):(%d+)$")
        table.insert(list, {level = tonumber(lv), color = tonumber(c), status = 1})
    end
    table.sort(list, function(a, b) return a.level * 10 + a.color < b.level * 10 + b.color end)
    return list
end

local function onWarOrderGetAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local actId = tonumber(msg.act_id) or 0
    local kind, warId = miniOfAct(acc, actId)
    if not kind then
        r:reply(id, {ret = RET().RET_ERROR, act_id = actId})
        return
    end
    local s = M.miniState(acc, kind, warId)
    local bank = num(miniCfg(kind, warId), "reward_bank")
    local awards, upd = {}, {}
    local function take(lv, color)
        local k = lv .. ":" .. color
        if lv >= 1 and lv <= s.level and color <= s.color and not s.claimed[k] then
            s.claimed[k] = true
            table.insert(upd, {level = lv, color = color, status = 1})
            local a = M.miniLevelAward(kind, bank, lv, color)
            if a then
                table.insert(awards, a)
            end
        end
    end
    if msg.award_all ~= false then
        for lv = 1, s.level do
            for color = 0, s.color do
                take(lv, color)
            end
        end
    else
        take(tonumber(msg.level) or 0, tonumber(msg.color) or 0)
    end
    awards = merge(awards)
    grant(r, acc, awards)
    r:reply(id, {ret = (#upd > 0) and RET().RET_OK or RET().RET_ERROR, act_id = actId, awards = awards,
                 update_stage_awards = upd})
    save(acc)
end

local function onWarOrderGetTask(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local actId = tonumber(msg.act_id) or 0
    local kind, warId = miniOfAct(acc, actId)
    if not kind then
        r:reply(id, {ret = RET().RET_ERROR, act_id = actId})
        return
    end
    local s = M.miniState(acc, kind, warId)
    local cfg = miniCfg(kind, warId)
    local _, _, taskT = miniTables(kind)
    local bank, perLv, maxLv = num(cfg, "task_bank"), math.max(num(cfg, "level_exp"), 1), num(cfg, "level_max")
    local d = serverDay(acc)
    if s.task_day ~= d then
        s.task_day, s.tasks = d, {}
    end
    local exp, ids, awards = 0, {}, {}
    for _, t in ipairs(rows(taskT)) do
        if num(t, "bank_id") == bank and not s.tasks[tostring(t.id)] then
            s.tasks[tostring(t.id)] = true
            exp = exp + num(t, "exp")
            table.insert(ids, t.id)
            for i = 1, 2 do
                local rt, rv, rs = num(t, "reward_type" .. i), num(t, "reward_value" .. i), num(t, "reward_size" .. i)
                if rt > 0 and rs > 0 then
                    table.insert(awards, {type = rt, value = rv, size = rs})
                end
            end
        end
    end
    if #ids == 0 then
        r:reply(id, {ret = RET().RET_ERROR, act_id = actId})
        return
    end
    s.exp = s.exp + exp
    while s.exp >= perLv and (maxLv <= 0 or s.level < maxLv) do
        s.exp = s.exp - perLv
        s.level = s.level + 1
    end
    awards = merge(awards)
    grant(r, acc, awards)
    r:reply(id, {ret = RET().RET_OK, act_id = actId, awards = awards, exp = s.exp, level = s.level, task_ids = ids})
    save(acc)
end

local function onWarOrderBuyLevel(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local actId = tonumber(msg.act_id) or 0
    local kind, warId = miniOfAct(acc, actId)
    local cfg = kind and miniCfg(kind, warId)
    local up = math.max(tonumber(msg.up_level) or 1, 1)
    local s = kind and M.miniState(acc, kind, warId)
    local maxLv = num(cfg, "level_max")
    if s and maxLv > 0 then
        up = math.min(up, maxLv - s.level)
    end
    local cost = up * math.max(num(cfg, "buy_level"), 0)
    if not s or up <= 0 or Inv.getCurrency(acc, M.RES_DIAMOND) < cost then
        r:reply(id, {ret = RET().RET_ERROR, act_id = actId})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_RESOURCE, M.RES_DIAMOND, cost)
    Inv.flush(r, op)
    s.level = s.level + up
    r:reply(id, {ret = RET().RET_OK, act_id = actId, exp = s.exp, level = s.level})
    save(acc)
end

-- =============================================================================
-- Level Order (等级战令 / 基金)
-- =============================================================================
local function loState(acc)
    local s = modOf(acc, "level_order")
    s.orders = s.orders or {}
    return s
end

local function loOrder(acc, cfg)
    local s = loState(acc)
    local key = tostring(cfg.type)
    local o = s.orders[key]
    if not o then
        o = {pay = false, gain = {}, start = now(acc)}
        s.orders[key] = o
    end
    return o
end

function M.buildLevelOrders(acc)
    local list = {}
    local lv = acc.role and acc.role.level or 1
    for _, c in ipairs(rows("level_order_function")) do
        local o = loState(acc).orders[tostring(c.type)]
        if lv >= num(c, "function_level") or o then
            o = o or loOrder(acc, c)
            local gains = {}
            for k in pairs(o.gain) do
                table.insert(gains, tonumber(k))
            end
            table.sort(gains)
            local days = math.max(num(c, "days"), 1)
            table.insert(list, {id = c.type, isPay = o.pay == true, gain_levels = gains, startTime = o.start,
                                endTime = math.max(o.start + days * 86400, now(acc) + 86400)})
        end
    end
    return list
end

local function onGetLevelOrderInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, level_orders = M.buildLevelOrders(acc)})
        save(acc)
    end
end

local function onGainLevelOrderAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local oid, level = tonumber(msg.id) or 0, tonumber(msg.level) or 0
    local cfg = cfgGet(cfgModule("level_order_function"), oid)
    local awardRows = {}
    for _, a in ipairs(rows("level_order_award")) do
        if a.type == oid and (level == 0 or a.level == level) then
            table.insert(awardRows, a)
        end
    end
    local o = cfg and loOrder(acc, cfg)
    local lv = acc.role and acc.role.level or 1
    local awards = {}
    for _, a in ipairs(awardRows) do
        local free = num(a, "is_first") == 1
        if o and not o.gain[tostring(a.level)] and lv >= a.level and (o.pay or free) then
            o.gain[tostring(a.level)] = true
            for i = 1, 3 do
                local t, v, s = num(a, "type_" .. i), num(a, "value_" .. i), num(a, "size_" .. i)
                if t > 0 and s > 0 then
                    table.insert(awards, {type = t, value = v, size = s})
                end
            end
        end
    end
    awards = merge(awards)
    if #awards == 0 then
        r:reply(id, {ret = RET().RET_ERROR, id = oid, level = level})
        return
    end
    grant(r, acc, awards)
    r:reply(id, {ret = RET().RET_OK, id = oid, level = level, awards = awards})
    r:push(MessageIDConst.ID_S2C_GetLevelOrderInfo, {ret = RET().RET_OK, level_orders = M.buildLevelOrders(acc)})
    save(acc)
end

-- =============================================================================
-- Fund tambahan (fund_group + fund_config)
-- =============================================================================
local function fundState(acc)
    local s = modOf(acc, "fund2")
    s.bought = s.bought or {}       -- ["type:group"] = t
    s.current = s.current or {}     -- ["type"] = group
    s.free = s.free or {}           -- [cfgId] = true
    s.paid = s.paid or {}
    s.server = s.server or {}
    return s
end

local function fundGroups(ftype)
    local list = {}
    for _, g in ipairs(rows("fund_group")) do
        if g.type == ftype then
            table.insert(list, g)
        end
    end
    table.sort(list, function(a, b) return a.group < b.group end)
    return list
end

local function fundTypes()
    local set, list = {}, {}
    for _, g in ipairs(rows("fund_group")) do
        if not set[g.type] then
            set[g.type] = true
            table.insert(list, g.type)
        end
    end
    table.sort(list)
    return list
end

local function fundCfgRows(ftype, group)
    local list = {}
    for _, c in ipairs(rows("fund_config")) do
        if num(c, "fund_type") == ftype and num(c, "group") == group then
            table.insert(list, c)
        end
    end
    return list
end

-- grup aktif: grup terkecil yang belum tuntas (semua hadiah gratis + berbayar bila dibeli)
function M.fundCurrent(acc, ftype)
    local s = fundState(acc)
    local groups = fundGroups(ftype)
    local cur = tonumber(s.current[tostring(ftype)]) or (groups[1] and groups[1].group or 1)
    for _, g in ipairs(groups) do
        if g.group >= cur then
            local done = s.bought[ftype .. ":" .. g.group] ~= nil
            for _, c in ipairs(fundCfgRows(ftype, g.group)) do
                if not s.free[tostring(c.id)] or not s.paid[tostring(c.id)] then
                    done = false
                end
            end
            if not done then
                s.current[tostring(ftype)] = g.group
                return g.group, g
            end
        end
    end
    s.current[tostring(ftype)] = cur
    return cur, groups[#groups]
end

function M.buildFunds(acc)
    local s = fundState(acc)
    local funds = {}
    local allFundCfg = rows("fund_config")
    for _, t in ipairs(fundTypes()) do
        local group = M.fundCurrent(acc, t)
        local free, paid, seenFree = {}, {}, {}
        for _, c in ipairs(fundCfgRows(t, group)) do
            if s.free[tostring(c.id)] then
                table.insert(free, c.id)
                seenFree[c.id] = true
            end
            if s.paid[tostring(c.id)] then table.insert(paid, c.id) end
        end
        -- Sertakan seluruh klaim Bonus Universal (fund_config == 2 / FULI) untuk tipe fund ini
        for _, c in ipairs(allFundCfg) do
            if num(c, "fund_type") == t and num(c, "fund_config") == 2 and s.server[tostring(c.id)] and not seenFree[c.id] then
                table.insert(free, c.id)
                seenFree[c.id] = true
            end
        end
        table.insert(funds, {type = t, fund_num = serverDay(acc) * 50,
            group = {key = group, value = s.bought[t .. ":" .. group] ~= nil},
            fund_free_record = free, fund_pay_record = paid, is_total_gain = false})
    end
    return funds
end

function M.pushFunds(r, acc)
    r:push(MessageIDConst.ID_S2C_GetFundsInfo, {ret = RET().RET_OK, funds = M.buildFunds(acc)})
end

local function onGetFundsInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, funds = M.buildFunds(acc)})
    end
end

local function onGainFundAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local cid = tonumber(msg.id) or 0
    local free = msg.is_free == true
    local c = cfgGet(cfgModule("fund_config"), cid)
    local s = fundState(acc)
    local ftype, group = num(c, "fund_type"), num(c, "group")
    local map = free and s.free or s.paid
    local ok = c ~= nil and not map[tostring(cid)] and (free or s.bought[ftype .. ":" .. group] ~= nil)
    if not ok then
        r:reply(id, {ret = RET().RET_ERROR, id = cid})
        return
    end
    map[tostring(cid)] = true
    local i = free and 1 or 2
    local awards = {}
    local t, v, sz = num(c, "reward_type" .. i), num(c, "reward_value" .. i), num(c, "reward_size" .. i)
    if t > 0 and sz > 0 then
        awards = grant(r, acc, {{type = t, value = v, size = sz}})
    end
    r:reply(id, {ret = RET().RET_OK, id = cid, awards = awards})
    M.pushFunds(r, acc)
    save(acc)
end

local function onBuyFundTicket(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local ftype = tonumber(msg.type) or 0
    local s = fundState(acc)
    local group, g = M.fundCurrent(acc, ftype)
    if g and not s.bought[ftype .. ":" .. group] then
        confirmPay(r, num(g, "pay_value"))
    end
    local ok = s.bought[ftype .. ":" .. group] ~= nil
    r:reply(id, {ret = ok and RET().RET_OK or RET().RET_ERROR, awards = {}})
end

local function onGainServerAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local cid = tonumber(msg.id) or 0
    local s = fundState(acc)
    local c = cfgGet(cfgModule("fund_config"), cid)
    if not c or s.server[tostring(cid)] then
        r:reply(id, {ret = RET().RET_ERROR, id = cid})
        return
    end
    s.server[tostring(cid)] = true
    local t, v, sz = num(c, "reward_type1"), num(c, "reward_value1"), num(c, "reward_size1")
    local awards = (t > 0 and sz > 0) and grant(r, acc, {{type = t, value = v, size = sz}}) or {}
    M.pushFunds(r, acc)
    r:reply(id, {ret = RET().RET_OK, id = cid, awards = awards})
    save(acc)
end

-- =============================================================================
-- Special First Pay (首充特惠: Value 2 = bisa klaim, 1 = sudah klaim)
-- =============================================================================
local function firstGift(acc)
    local s = modOf(acc, "first_gift")
    s.state = s.state or {}
    return s
end

function M.buildFirstGift(acc)
    local list = {}
    for k, v in pairs(firstGift(acc).state) do
        table.insert(list, {Key = tonumber(k), Value = tonumber(v)})
    end
    table.sort(list, function(a, b) return a.Key < b.Key end)
    return list
end

local function onGetFirstGiftInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, gift = M.buildFirstGift(acc)})
    end
end

local function onGetFirstGiftAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local gid, heroId = tonumber(msg.gift_id) or 0, tonumber(msg.hero_id) or 0
    local s = firstGift(acc)
    local mod = cfgModule("special_first_pay")
    local cfg = cfgGet(mod, gid)
    if not cfg or tonumber(s.state[tostring(gid)]) ~= 2 then
        r:reply(id, {ret = RET().RET_ERROR, gift_id = gid, hero_id = heroId})
        return
    end
    local awards = M.rowRewards(mod, cfg)
    -- hadiah pertama = Peti Pilihan hero -> diganti hero pilihan pemain
    if heroId > 0 and awards[1] and awards[1].type == Inv.TYPE_ITEM then
        local okH, hm = pcall(require, "app.config.hero")
        local okG, hrow = false, nil
        if okH and hm then
            okG, hrow = pcall(hm.get, heroId)
        end
        if okG and hrow then
            awards[1] = {type = Inv.TYPE_HERO, value = heroId, size = 1}
        end
    end
    s.state[tostring(gid)] = 1
    grant(r, acc, awards)
    r:reply(id, {ret = RET().RET_OK, gift_id = gid, hero_id = heroId, state = 1, awards = awards})
    r:push(MessageIDConst.ID_S2C_GetFirstGiftInfo, {ret = RET().RET_OK, gift = M.buildFirstGift(acc)})
    save(acc)
end

-- =============================================================================
-- Login Discount (act_login_discount)
-- =============================================================================
local function loginState(acc)
    local s = modOf(acc, "login_discount")
    s.start = s.start or {}
    s.buy = s.buy or {}
    return s
end

function M.buildLoginDiscount(acc)
    local s = loginState(acc)
    local lv = acc.role and acc.role.level or 1
    local list = {}
    for _, c in ipairs(rows("act_login_discount")) do
        if num(c, "if_effect") == 1 and lv >= num(c, "show_level") then
            local k = tostring(c.id)
            s.start[k] = s.start[k] or now(acc)
            table.insert(list, {id = c.id, start_time = s.start[k], buy = s.buy[k] == true})
        end
    end
    return list
end

local function onGetActLoginDiscount(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, login_discount = M.buildLoginDiscount(acc)})
        save(acc)
    end
end

local function onBuyActLoginDiscount(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local gid = tonumber(msg.id) or 0
    local mod = cfgModule("act_login_discount")
    local cfg = cfgGet(mod, gid)
    local s = loginState(acc)
    if not cfg or s.buy[tostring(gid)] then
        r:reply(id, {ret = RET().RET_ERROR, id = gid})
        return
    end
    local ptype = num(cfg, "price_type")
    if ptype == M.PRICE_RMB then
        confirmPay(r, num(cfg, "price_value"))   -- -> onRecharge mengirim S2C_BuyActLoginDiscount
        if not s.buy[tostring(gid)] then
            r:reply(id, {ret = RET().RET_ERROR, id = gid})
        end
        return
    end
    local price = num(cfg, "price_size")
    if Inv.getAmount(acc, ptype, num(cfg, "price_value")) < price then
        r:reply(id, {ret = RET().RET_ERROR, id = gid})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, ptype, num(cfg, "price_value"), price)
    local awards = M.rowRewards(mod, cfg)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    s.buy[tostring(gid)] = true
    r:reply(id, {ret = RET().RET_OK, id = gid, awards = awards, isRmb = false})
    save(acc)
end

-- =============================================================================
-- Hadiah Harian Moon Rabbit (DailyGiftData / daily_pkg / daily_pkg_show)
-- =============================================================================
local function dailyGiftState(acc)
    local s = modOf(acc, "daily_gift")
    local d = serverDay(acc)
    if s.day ~= d then
        s.day = d
        s.daily_free_get = 0
        s.daily_recharge_get = {}
    end
    s.daily_free_get = tonumber(s.daily_free_get) or 0
    s.daily_recharge_get = type(s.daily_recharge_get) == "table" and s.daily_recharge_get or {}
    s.continuous_buy_start = tonumber(s.continuous_buy_start) or 0
    s.continuous_buy_end = tonumber(s.continuous_buy_end) or 0
    return s
end

local function hasRechargeGet(list, gid)
    for _, v in ipairs(list or {}) do
        if tonumber(v) == gid then
            return true
        end
    end
    return false
end

local function addRechargeGet(list, gid)
    if not hasRechargeGet(list, gid) then
        table.insert(list, gid)
        table.sort(list)
    end
end

function M.dailyPkgShowAwards(giftId)
    local showMod = cfgModule("daily_pkg_show")
    local showRow = cfgGet(showMod, giftId)
    if showRow then
        local out = M.rowRewards(showMod, showRow)
        if #out > 0 then
            return out
        end
    end
    local pkgMod = cfgModule("daily_pkg")
    local pkgRow = cfgGet(pkgMod, giftId)
    if pkgRow then
        local out = M.rowRewards(pkgMod, pkgRow)
        local okIC, IC = pcall(require, "app.offline.handlers.ItemAndCollectionHandler")
        local itemMod = cfgModule("item")
        if okIC and IC and IC.rollDrop and itemMod and #out == 1 and out[1].type == Inv.TYPE_ITEM then
            local itCfg = cfgGet(itemMod, out[1].value)
            if itCfg and num(itCfg, "item_type") == 1 and num(itCfg, "item_value") > 0 then
                local drops = IC.rollDrop(num(itCfg, "item_value"), out[1].size, false)
                if drops and #drops > 0 then
                    return drops
                end
            end
        end
        return out
    end
    return {}
end

function M.buildDailyGiftPkgInfo(acc)
    local s = dailyGiftState(acc)
    local list = {}
    for _, v in ipairs(s.daily_recharge_get or {}) do
        table.insert(list, tonumber(v) or 0)
    end
    return {
        daily_free_get = tonumber(s.daily_free_get) or 0,
        daily_recharge_get = list,
        continuous_buy_start = tonumber(s.continuous_buy_start) or 0,
        continuous_buy_end = tonumber(s.continuous_buy_end) or 0,
        is_end = false,
    }
end

function M.pushDailyGiftPkgInfo(r, acc)
    if MessageIDConst.ID_S2C_DailyGiftPkgInfo then
        r:push(MessageIDConst.ID_S2C_DailyGiftPkgInfo, M.buildDailyGiftPkgInfo(acc))
    end
end

local function onGetDailyGiftPkgAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local giftId = tonumber(msg.gift_id) or 1
    local s = dailyGiftState(acc)
    local pkgRow = cfgGet(cfgModule("daily_pkg"), giftId)
    if not pkgRow then
        r:reply(id, {ret = RET().RET_ERROR, gift_id = giftId, awards = {}})
        return
    end
    if giftId == 1 or num(pkgRow, "price_size") == 0 then
        if s.daily_free_get == 1 then
            r:reply(id, {ret = RET().RET_ERROR, gift_id = giftId, awards = {}})
            return
        end
        s.daily_free_get = 1
    else
        if hasRechargeGet(s.daily_recharge_get, giftId) then
            r:reply(id, {ret = RET().RET_ERROR, gift_id = giftId, awards = {}})
            return
        end
        addRechargeGet(s.daily_recharge_get, giftId)
    end
    local awards = M.dailyPkgShowAwards(giftId)
    grant(r, acc, awards)
    M.pushDailyGiftPkgInfo(r, acc)
    r:reply(id, {ret = RET().RET_OK, gift_id = giftId, awards = awards})
    save(acc)
end

-- =============================================================================
-- Wish Harian (ActivityDesireData / DesireView / desire_reward.lua)
-- =============================================================================
local function desireState(acc)
    local s = modOf(acc, "desire")
    local d = serverDay(acc)
    if s.day ~= d then
        s.day = d
        s.times = 5
        s.is_up_daily = true
    end
    if s.times == nil then
        s.times = 5
    end
    if s.is_up_daily == nil then
        s.is_up_daily = true
    end
    s.award_ids = type(s.award_ids) == "table" and s.award_ids or {}
    return s
end

function M.buildDesireInfo(acc)
    local s = desireState(acc)
    local ids = {}
    for _, v in ipairs(s.award_ids or {}) do
        table.insert(ids, tonumber(v) or 0)
    end
    return {
        ret = RET().RET_OK,
        times = tonumber(s.times) or 0,
        is_up_daily = s.is_up_daily == true,
        award_ids = ids,
    }
end

function M.pushDesireInfo(r, acc)
    if MessageIDConst.ID_S2C_GetDesireInfo then
        r:push(MessageIDConst.ID_S2C_GetDesireInfo, M.buildDesireInfo(acc))
    end
end

local function onGetDesireInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildDesireInfo(acc))
    end
end

local function onMakeDesire(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local s = desireState(acc)
    if (tonumber(s.times) or 0) <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, award_id = 0, rewards = {}})
        return
    end
    local mod = cfgModule("desire_reward")
    if not mod then
        r:reply(id, {ret = RET().RET_ERROR, award_id = 0, rewards = {}})
        return
    end
    local dayIdx = serverDay(acc) >= 30 and 30 or 1
    local taken = {}
    for _, aid in ipairs(s.award_ids or {}) do
        taken[tonumber(aid) or 0] = true
    end
    local candidates = {}
    for cid = 1, 12 do
        if not taken[cid] then
            local cfg = cfgGet(mod, cid, dayIdx) or cfgGet(mod, cid, 1)
            if cfg then
                table.insert(candidates, cfg)
            end
        end
    end
    if #candidates == 0 then
        s.award_ids = {}
        for cid = 1, 12 do
            local cfg = cfgGet(mod, cid, dayIdx) or cfgGet(mod, cid, 1)
            if cfg then
                table.insert(candidates, cfg)
            end
        end
    end
    local chosen = candidates[math.random(1, #candidates)]
    if not chosen then
        r:reply(id, {ret = RET().RET_ERROR, award_id = 0, rewards = {}})
        return
    end
    local awards = {{type = num(chosen, "type"), value = num(chosen, "value"), size = num(chosen, "size")}}
    table.insert(s.award_ids, chosen.id)
    s.times = math.max((tonumber(s.times) or 1) - 1, 0)
    grant(r, acc, awards)
    M.pushDesireInfo(r, acc)
    r:reply(id, {ret = RET().RET_OK, award_id = chosen.id, rewards = awards})
    save(acc)
end

-- =============================================================================
-- PLAN FIX 22: 6 Sistem Paket Berbayar / Top-Up Baru + LevelDiscount + Limit
--   1. Barisan Summon (Recharge7DayGift, payId = 10901, seven_days_goods)
--   2. 7-Day Pro Gift (SevenDayProGift, payId = 10902..10905, seven_days_pro)
--   3. Dana Pohon Harta (TreasureTreeFund, fund_treasure_tree_config/award)
--   4. Kembali Resource (ResourceBack, resource_found)
--   5. Event Hero Baru (ActiveNewHero, active_newhero_sign)
--   6. Kado Pilihan (OptionalGift, optional_gift/optional_gift_type)
--   7. Level Discount (act_level_discount)
-- =============================================================================
local H = {}

-- 1) Barisan Summon (Recharge7DayGift / seven_days_goods / payId = 10901)
function M.sevenGoodsState(acc)
    local s = modOf(acc, "seven_goods")
    s.claimed = type(s.claimed) == "table" and s.claimed or {}
    s.bought = s.bought == true
    s.buy_day = tonumber(s.buy_day) or 0
    local t = now(acc)
    if (tonumber(s.open_time) or 0) <= 0 then
        s.open_time = dayStart(t)
    elseif not s.bought and (tonumber(s.open_time) + 7 * 86400) <= t then
        -- Jika belum dibeli dan timer 7 hari lewat di offline mode, segarkan open_time agar tetap bisa dibeli
        s.open_time = dayStart(t)
    end
    return s
end

local function sevenGoodsElapsedDay(acc, s)
    if not s.bought then
        return 1
    end
    local d = serverDay(acc)
    local bday = tonumber(s.buy_day) or d
    if bday <= 0 then
        bday = d
    end
    return math.max(1, math.min(7, d - bday + 1))
end

function M.buildSevenGoodsData(acc)
    local s = M.sevenGoodsState(acc)
    local curDay = sevenGoodsElapsedDay(acc, s)
    local mod = cfgModule("seven_days_goods")
    local totalDays = mod and mod.length() or 7
    local record = {}
    for d = 1, totalDays do
        if s.claimed[tostring(d)] then
            record[d] = 1   -- sudah diklaim
        elseif s.bought and d <= curDay then
            record[d] = 2   -- bisa diklaim
        else
            record[d] = 0   -- terkunci
        end
    end
    return {
        ret = RET().RET_OK,
        isBuy = s.bought == true,
        goodsRecord = record,
        currentDay = curDay,
        openTime = tonumber(s.open_time) or dayStart(now(acc)),
    }
end

function M.pushSevenGoodsData(r, acc)
    if r and acc and MessageIDConst.ID_S2C_GetSevenGoodsData then
        r:push(MessageIDConst.ID_S2C_GetSevenGoodsData, M.buildSevenGoodsData(acc))
    end
end

function H.onGetSevenGoodsReward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local day = math.floor(tonumber(msg.day) or 0)
    local s = M.sevenGoodsState(acc)
    local curDay = sevenGoodsElapsedDay(acc, s)
    local mod = cfgModule("seven_days_goods")
    local cfg = mod and cfgGet(mod, day) or nil
    if not cfg or not s.bought or day < 1 or day > curDay or s.claimed[tostring(day)] then
        M.pushSevenGoodsData(r, acc)
        r:reply(id, {ret = RET().RET_ERROR, day = day, awards = {}})
        return
    end
    local awards = M.rowRewards(mod, cfg)
    s.claimed[tostring(day)] = true
    grant(r, acc, awards)
    M.pushSevenGoodsData(r, acc)
    r:reply(id, {ret = RET().RET_OK, day = day, awards = awards})
    save(acc)
end

-- 2) 7-Day Pro Gift (SevenDayProGift / seven_days_pro / seven_days_pro_good)
function M.sevenProState(acc)
    local s = modOf(acc, "seven_pro")
    s.acts = type(s.acts) == "table" and s.acts or {}
    s.active_id = tonumber(s.active_id) or 1
    return s
end

local function sevenProEntry(acc, actId)
    local s = M.sevenProState(acc)
    actId = tonumber(actId) or s.active_id or 1
    local k = tostring(actId)
    local e = s.acts[k]
    if type(e) ~= "table" then
        e = {bought = false, buy_day = 0, open_time = dayStart(now(acc)), claimed = {}}
        s.acts[k] = e
    end
    e.claimed = type(e.claimed) == "table" and e.claimed or {}
    e.bought = e.bought == true
    e.buy_day = tonumber(e.buy_day) or 0
    local cfg = cfgGet(cfgModule("seven_days_pro"), actId)
    local durSec = math.max(num(cfg, "duration"), 168) * 3600
    local t = now(acc)
    if (tonumber(e.open_time) or 0) <= 0 or (not e.bought and (tonumber(e.open_time) + durSec) <= t) then
        e.open_time = dayStart(t)
    end
    return e, cfg
end

local function sevenProElapsedDay(acc, e)
    if not e.bought then
        return 1
    end
    local d = serverDay(acc)
    local bday = tonumber(e.buy_day) or d
    if bday <= 0 then
        bday = d
    end
    return math.max(1, math.min(7, d - bday + 1))
end

function M.buildSevenCheckData(acc, actId)
    local s = M.sevenProState(acc)
    actId = tonumber(actId) or s.active_id or 1
    local e = sevenProEntry(acc, actId)
    local curDay = sevenProElapsedDay(acc, e)
    local record = {}
    for d = 1, 7 do
        if e.claimed[tostring(d)] then
            record[d] = 1
        elseif e.bought and d <= curDay then
            record[d] = 2
        else
            record[d] = 0
        end
    end
    return {
        ret = RET().RET_OK,
        act_id = actId,
        isBuy = e.bought == true,
        goodsRecord = record,
        currentDay = curDay,
        openTime = tonumber(e.open_time) or dayStart(now(acc)),
    }
end

function M.pushSevenCheckData(r, acc, actId)
    if r and acc and MessageIDConst.ID_S2C_GetSevenCheckData then
        r:push(MessageIDConst.ID_S2C_GetSevenCheckData, M.buildSevenCheckData(acc, actId))
    end
end

function H.onGetSevenCheckReward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local actId = tonumber(msg.act_id) or M.sevenProState(acc).active_id or 1
    local day = math.floor(tonumber(msg.day) or 0)
    local e, cfg = sevenProEntry(acc, actId)
    local curDay = sevenProElapsedDay(acc, e)
    local rewardTpl = cfg and num(cfg, "reward") or 1
    local goodMod = cfgModule("seven_days_pro_good")
    local goodCfg = goodMod and cfgGet(goodMod, rewardTpl, day) or nil
    if not cfg or not goodCfg or not e.bought or day < 1 or day > curDay or e.claimed[tostring(day)] then
        M.pushSevenCheckData(r, acc, actId)
        r:reply(id, {ret = RET().RET_ERROR, day = day, act_id = actId, awards = {}})
        return
    end
    local awards = M.rowRewards(goodMod, goodCfg)
    e.claimed[tostring(day)] = true
    grant(r, acc, awards)
    M.pushSevenCheckData(r, acc, actId)
    r:reply(id, {ret = RET().RET_OK, day = day, act_id = actId, awards = awards})
    save(acc)
end

-- 3) Dana Pohon Harta (TreasureTreeFund / fund_treasure_tree_config & award)
function M.treasureTreeState(acc)
    local s = modOf(acc, "treasure_tree")
    s.types = type(s.types) == "table" and s.types or {}
    s.active_type = tonumber(s.active_type) or 1
    return s
end

local function treasureTreeEntry(acc, actType)
    local s = M.treasureTreeState(acc)
    actType = tonumber(actType) or s.active_type or 1
    local k = tostring(actType)
    local e = s.types[k]
    if type(e) ~= "table" then
        e = {bought = false, buy_day = 0, claimed = {}, sender_name = "", send_history = {}}
        s.types[k] = e
    end
    e.claimed = type(e.claimed) == "table" and e.claimed or {}
    e.send_history = type(e.send_history) == "table" and e.send_history or {}
    return e
end

function M.buildTreasureTreeDetail(acc, actType)
    local e = treasureTreeEntry(acc, actType)
    local d = serverDay(acc)
    local bday = tonumber(e.buy_day) or d
    local actDay = e.bought and math.max(1, math.min(15, d - (bday > 0 and bday or d) + 1)) or 1
    local rewardDays = {}
    for k, v in pairs(e.claimed) do
        if v then
            table.insert(rewardDays, tonumber(k) or 0)
        end
    end
    table.sort(rewardDays)
    return {
        act_day = actDay,
        reward_day = rewardDays,
        is_active = e.bought and 1 or 0,
        sender_name = tostring(e.sender_name or ""),
        send_history = e.send_history or {},
    }
end

function M.pushTreasureTreePurchase(r, acc, actType, retCode, awards)
    if r and acc and MessageIDConst.ID_S2C_FundTreasurePurchase then
        r:push(MessageIDConst.ID_S2C_FundTreasurePurchase, {
            ret = retCode or RET().RET_OK,
            type = tonumber(actType) or M.treasureTreeState(acc).active_type or 1,
            awards = awards or {},
        })
    end
end

function H.onFundTreasureTargetList(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local tabId = tonumber(msg.tab_id) or 1
    local list = {}
    local bots = G_OfflineDB.getBots and G_OfflineDB:getBots(acc.server_id) or {}
    local count = 0
    for _, b in pairs(bots) do
        if type(b) == "table" and (tonumber(b.uid) or 0) > 0 then
            count = count + 1
            table.insert(list, {
                uid = tonumber(b.uid) or count,
                name = tostring(b.name or ("Guardian " .. count)),
                officer_level = tonumber(b.officer_level) or 0,
                head_frame = tonumber(b.head_frame) or 1,
                avatar_skin_id = 0,
                avatar_base_id = tonumber(b.base_id) or 101,
                activate = 0,
                guild_name = tostring(b.guild_name or ""),
                power = tonumber(b.power) or 10000,
                level = tonumber(b.level) or 30,
                base_id = tonumber(b.base_id) or 101,
            })
            if count >= 10 then
                break
            end
        end
    end
    r:reply(id, {ret = RET().RET_OK, tab_id = tabId, data = list})
end

function H.onFundTreasureTreeGetAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local s = M.treasureTreeState(acc)
    local actType = s.active_type or 1
    local day = math.floor(tonumber(msg.day) or 0)
    local e = treasureTreeEntry(acc, actType)
    local detail = M.buildTreasureTreeDetail(acc, actType)
    local mod = cfgModule("fund_treasure_tree_award")
    local cfg = mod and cfgGet(mod, actType, day) or nil
    if not cfg or not e.bought or day < 1 or day > detail.act_day or e.claimed[tostring(day)] then
        r:reply(id, {ret = RET().RET_ERROR, day = day, data = detail})
        return
    end
    local awards = {}
    local at, av, as = num(cfg, "award_type"), num(cfg, "award_value"), num(cfg, "award_size")
    if at > 0 and as > 0 then
        table.insert(awards, {type = at, value = av, size = as})
    end
    e.claimed[tostring(day)] = true
    grant(r, acc, awards)
    r:reply(id, {ret = RET().RET_OK, day = day, data = M.buildTreasureTreeDetail(acc, actType)})
    save(acc)
end

-- 4) Kembali Resource (ResourceBack / resource_found)
function M.resourceBackState(acc)
    local s = modOf(acc, "resource_back")
    s.claimed = type(s.claimed) == "table" and s.claimed or {}
    local d = serverDay(acc)
    if s.last_day == nil then
        s.last_day = d
        s.offline_day = tonumber(s.offline_day) or 0
    elseif d > s.last_day then
        local gap = d - s.last_day - 1
        if gap > 0 then
            s.offline_day = math.min(7, gap)
            s.claimed = {}
        end
        s.last_day = d
    end
    s.offline_day = tonumber(s.offline_day) or 0
    return s
end

function M.resourceBackAwards(cfg, mult)
    mult = math.max(tonumber(mult) or 1, 1)
    local rtype = num(cfg, "record_type")
    if rtype == 1 then
        return {{type = Inv.TYPE_RESOURCE, value = Inv.RES_EXP, size = 1000 * mult}}
    elseif rtype == 2 then
        return {{type = Inv.TYPE_RESOURCE, value = Inv.RES_VIT, size = 60 * mult}}
    elseif rtype == 3 then
        return {{type = Inv.TYPE_RESOURCE, value = Inv.RES_SPIRIT, size = 20 * mult}}
    elseif rtype == 4 then
        return {{type = Inv.TYPE_RESOURCE, value = M.RES_DIAMOND, size = 100 * mult}}
    elseif rtype == 5 then
        return {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 20000 * mult}}
    else
        return {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 15000 * mult}}
    end
end

local function buildResourceBackEntry(cfg, s, mult)
    local claimed = s.claimed[tostring(cfg.id)] == true
    local tab = num(cfg, "tab")
    if tab == 3 then
        return {
            id = cfg.id,
            value_map = {{Key = 1, Value = math.min(mult + 1, 3)}},
            state = claimed and 1 or 0,
        }
    end
    local currency = {}
    local ct, cv, cs = num(cfg, "type_1"), num(cfg, "value_1"), num(cfg, "size_1")
    if ct > 0 and cs > 0 then
        table.insert(currency, {type = ct, value = cv, size = cs * mult})
    end
    return {
        id = cfg.id,
        awards = M.resourceBackAwards(cfg, mult),
        currency = currency,
        state = claimed and 1 or 0,
        multiple_val = mult,
    }
end

function M.buildResourceBackData(acc)
    local s = M.resourceBackState(acc)
    local normal, special, play = {}, {}, {}
    local offDay = tonumber(s.offline_day) or 0
    if offDay > 0 then
        for _, cfg in ipairs(rows("resource_found")) do
            if num(cfg, "is_open") == 1 then
                local tab = num(cfg, "tab")
                local item = buildResourceBackEntry(cfg, s, offDay)
                if tab == 1 then
                    table.insert(normal, item)
                elseif tab == 2 then
                    table.insert(special, item)
                elseif tab == 3 then
                    table.insert(play, item)
                end
            end
        end
    end
    return {
        offline_day = offDay,
        normal_list = normal,
        special_list = special,
        play_list = play,
    }
end

function M.pushResourceBackData(r, acc)
    if r and acc and MessageIDConst.ID_S2C_GetResourceBackData then
        r:push(MessageIDConst.ID_S2C_GetResourceBackData, M.buildResourceBackData(acc))
    end
end

function H.onActResourceBackAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local rid = tonumber(msg.id) or 0
    local cfg = cfgGet(cfgModule("resource_found"), rid)
    local s = M.resourceBackState(acc)
    if not cfg or num(cfg, "is_open") ~= 1 or s.claimed[tostring(rid)] then
        r:reply(id, {ret = RET().RET_ERROR, id = rid, awards = {}})
        return
    end
    local mult = math.max(tonumber(s.offline_day) or 1, 1)
    local ct, cv, cs = num(cfg, "type_1"), num(cfg, "value_1"), num(cfg, "size_1") * mult
    if ct > 0 and cs > 0 and Inv.getAmount(acc, ct, cv) < cs then
        r:reply(id, {ret = RET().RET_ITEM_NOT_ENOUGH or RET().RET_ERROR, id = rid, awards = {}})
        return
    end
    local op = Inv.newOp(acc)
    if ct > 0 and cs > 0 then
        Inv.cost(acc, op, ct, cv, cs)
    end
    local awards = M.resourceBackAwards(cfg, mult)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    s.claimed[tostring(rid)] = true
    local diff = {normal_list = {}, special_list = {}, play_list = {}}
    local tab = num(cfg, "tab")
    local upd = buildResourceBackEntry(cfg, s, mult)
    if tab == 1 then
        table.insert(diff.normal_list, upd)
    elseif tab == 2 then
        table.insert(diff.special_list, upd)
    elseif tab == 3 then
        table.insert(diff.play_list, upd)
    end
    if MessageIDConst.ID_S2C_SyncResourceBackDiffData then
        r:push(MessageIDConst.ID_S2C_SyncResourceBackDiffData, diff)
    end
    r:reply(id, {ret = RET().RET_OK, id = rid, awards = awards})
    save(acc)
end

-- 5) Event Hero Baru (ActiveNewHero / active_newhero_sign)
function M.newHeroSignState(acc)
    local s = modOf(acc, "new_hero_sign")
    s.act_type = tonumber(s.act_type) or 1
    s.claimed = type(s.claimed) == "table" and s.claimed or {}
    return s
end

function H.onNewHeroGetAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local s = M.newHeroSignState(acc)
    local actId = tonumber(msg.act_id) or s.act_type or 1
    local day = math.floor(tonumber(msg.day) or 0)
    local mod = cfgModule("active_newhero_sign")
    local cfg = mod and cfgGet(mod, actId, day) or nil
    local actType = actId
    if not cfg then
        actType = s.act_type or 1
        cfg = mod and cfgGet(mod, actType, day) or nil
    end
    local key = actType .. ":" .. day
    if not cfg or day < 1 or serverDay(acc) < day or s.claimed[key] then
        r:reply(id, {ret = RET().RET_ERROR, day = day, awards = {}})
        return
    end
    local awards = {{type = num(cfg, "type"), value = num(cfg, "value"), size = num(cfg, "size")}}
    s.claimed[key] = true
    grant(r, acc, awards)
    r:reply(id, {ret = RET().RET_OK, day = day, awards = awards})
    save(acc)
end

-- 6) Kado Pilihan (OptionalGift / optional_gift & optional_gift_type)
function M.optGiftState(acc)
    local s = modOf(acc, "optional_gift")
    s.theme_id = tonumber(s.theme_id) or 1
    s.choices = type(s.choices) == "table" and s.choices or {}
    s.buy_record = type(s.buy_record) == "table" and s.buy_record or {}
    return s
end

local function buildOptBuyRecord(s)
    local list = {}
    for k, v in pairs(s.buy_record or {}) do
        local gid, cnt = tonumber(k) or 0, tonumber(v) or 0
        if gid > 0 and cnt > 0 then
            table.insert(list, {Key = gid, Value = cnt})
        end
    end
    table.sort(list, function(a, b) return a.Key < b.Key end)
    return list
end

function M.buildOptionalGiftUser(acc)
    local s = M.optGiftState(acc)
    local gifts = {}
    for k, choices in pairs(s.choices) do
        local lid = tonumber(k) or 0
        if lid > 0 and type(choices) == "table" then
            table.insert(gifts, {id = lid, gift_choices = choices})
        end
    end
    table.sort(gifts, function(a, b) return a.id < b.id end)
    return {
        uid = acc.uid,
        gifts = gifts,
        buy_record = buildOptBuyRecord(s),
        theme_id = s.theme_id or 1,
    }
end

function M.pushOptionalGiftInfo(r, acc)
    if r and acc and MessageIDConst.ID_S2C_GetOptionalGiftInfo then
        r:push(MessageIDConst.ID_S2C_GetOptionalGiftInfo, {
            ret = RET().RET_OK,
            gift_user = M.buildOptionalGiftUser(acc),
        })
    end
end

function M.optionalGiftAwards(acc, row)
    local s = M.optGiftState(acc)
    local typeMod = cfgModule("optional_gift_type")
    local chosenBySlot = {}
    for _, ch in ipairs(s.choices[tostring(row.gift)] or {}) do
        chosenBySlot[tonumber(ch.slot_id) or 0] = ch
    end
    local awards = {}
    for slot = 1, 3 do
        local poolType = num(row, "type_" .. slot)
        if poolType > 0 and typeMod then
            local ch = chosenBySlot[slot]
            local tRow = ch and cfgGet(typeMod, tonumber(ch.gift_type) or poolType, tonumber(ch.gift_id) or 0) or nil
            if not tRow then
                -- fallback ke opsi pertama pool bila belum memilih slot
                for i = 1, typeMod.length() do
                    local cand = typeMod.indexOf(i)
                    if num(cand, "type") == poolType then
                        tRow = cand
                        break
                    end
                end
            end
            if tRow then
                local it, iv, isz = num(tRow, "item_type"), num(tRow, "item_value"), num(tRow, "item_size")
                if it > 0 and isz > 0 then
                    table.insert(awards, {type = it, value = iv, size = isz})
                end
            end
        end
    end
    local t4, v4, s4 = num(row, "type_4"), num(row, "value_4"), num(row, "size_4")
    if t4 > 0 and s4 > 0 then
        table.insert(awards, {type = t4, value = v4, size = s4})
    end
    return merge(awards)
end

function H.onGetOptionalGiftInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, gift_user = M.buildOptionalGiftUser(acc)})
    end
end

function H.onSetOptionalGift(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local levelId = tonumber(msg.level_id) or 0
    local s = M.optGiftState(acc)
    local cfg = cfgGet(cfgModule("optional_gift"), s.theme_id or 1, levelId)
    if not cfg then
        r:reply(id, {ret = RET().RET_ERROR, level_id = levelId, gift_choices = {}})
        return
    end
    local clean = {}
    for _, ch in ipairs(msg.gift_choices or {}) do
        if type(ch) == "table" then
            table.insert(clean, {
                slot_id = tonumber(ch.slot_id) or 0,
                gift_type = tonumber(ch.gift_type) or 0,
                gift_id = tonumber(ch.gift_id) or 0,
            })
        end
    end
    s.choices[tostring(levelId)] = clean
    r:reply(id, {ret = RET().RET_OK, level_id = levelId, gift_choices = clean})
    save(acc)
end

function H.onBuyOptionalGift(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local levelId = tonumber(msg.level_id) or 0
    local s = M.optGiftState(acc)
    local cfg = cfgGet(cfgModule("optional_gift"), s.theme_id or 1, levelId)
    local bought = tonumber(s.buy_record[tostring(levelId)]) or 0
    local maxBuy = math.max(num(cfg, "num_max"), 1)
    if not cfg or bought >= maxBuy then
        M.pushOptionalGiftInfo(r, acc)
        r:reply(id, {ret = RET().RET_ERROR, level_id = levelId, awards = {}, buy_record = buildOptBuyRecord(s)})
        return
    end
    local ptype = num(cfg, "price_type")
    if ptype == M.PRICE_RMB then
        confirmPay(r, num(cfg, "price_value"))
        if (tonumber(s.buy_record[tostring(levelId)]) or 0) <= bought then
            r:reply(id, {ret = RET().RET_ERROR, level_id = levelId, awards = {}, buy_record = buildOptBuyRecord(s)})
        end
        return
    end
    local pval, psize = num(cfg, "price_value"), num(cfg, "price_size")
    if ptype > 0 and psize > 0 and Inv.getAmount(acc, ptype, pval) < psize then
        r:reply(id, {ret = RET().RET_ITEM_NOT_ENOUGH or RET().RET_ERROR, level_id = levelId, awards = {}, buy_record = buildOptBuyRecord(s)})
        return
    end
    local op = Inv.newOp(acc)
    if ptype > 0 and psize > 0 then
        Inv.cost(acc, op, ptype, pval, psize)
    end
    local awards = M.optionalGiftAwards(acc, cfg)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    s.buy_record[tostring(levelId)] = bought + 1
    M.pushOptionalGiftInfo(r, acc)
    r:reply(id, {ret = RET().RET_OK, level_id = levelId, awards = awards, buy_record = buildOptBuyRecord(s)})
    save(acc)
end

-- 7) Level Discount (act_level_discount)
local function levelDiscountState(acc)
    local s = modOf(acc, "level_discount")
    s.start = type(s.start) == "table" and s.start or {}
    s.buy = type(s.buy) == "table" and s.buy or {}
    return s
end

function M.buildLevelDiscount(acc)
    local s = levelDiscountState(acc)
    local lv = acc.role and acc.role.level or 1
    local list = {}
    for _, c in ipairs(rows("act_level_discount")) do
        if num(c, "if_effect") == 1 and lv >= num(c, "show_level") then
            local k = tostring(c.id)
            s.start[k] = s.start[k] or now(acc)
            if not s.buy[k] then
                table.insert(list, {id = c.id, start_time = s.start[k]})
            end
        end
    end
    return list
end

function H.onGetActLevelDiscount(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, level_discount = M.buildLevelDiscount(acc)})
        save(acc)
    end
end

function H.onBuyActLevelDiscount(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gid = tonumber(msg.id) or 0
    local mod = cfgModule("act_level_discount")
    local cfg = cfgGet(mod, gid)
    local s = levelDiscountState(acc)
    if not cfg or s.buy[tostring(gid)] then
        r:reply(id, {ret = RET().RET_ERROR, id = gid, awards = {}, isRmb = false})
        return
    end
    local ptype = num(cfg, "price_type")
    if ptype == M.PRICE_RMB then
        confirmPay(r, num(cfg, "price_value"))
        if not s.buy[tostring(gid)] then
            r:reply(id, {ret = RET().RET_ERROR, id = gid, awards = {}, isRmb = true})
        end
        return
    end
    local pval, psize = num(cfg, "price_value"), num(cfg, "price_size")
    if Inv.getAmount(acc, ptype, pval) < psize then
        r:reply(id, {ret = RET().RET_ERROR, id = gid, awards = {}, isRmb = false})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, ptype, pval, psize)
    local awards = M.rowRewards(mod, cfg)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    s.buy[tostring(gid)] = true
    r:reply(id, {ret = RET().RET_OK, id = gid, awards = awards, isRmb = false})
    r:push(MessageIDConst.ID_S2C_GetActLevelDiscount, {ret = RET().RET_OK, level_discount = M.buildLevelDiscount(acc)})
    save(acc)
end

-- =============================================================================
-- PLAN FIX 22: Cek Batas Pembelian One-Time / Harian Seluruh Paket Top-Up
--   Dipanggil RechargeHandler.checkShopPurchaseLimit sebelum potong voucher/kupon
-- =============================================================================
function M.isPayLimitReached(acc, payId, r)
    payId = tonumber(payId) or 0
    if not acc or payId <= 0 then
        return false
    end
    -- 1) Barisan Summon (10901) - 1x permanen
    if payId == M.SEVEN_GOODS_PAY_ID then
        local sg = M.sevenGoodsState(acc)
        if sg.bought then
            if r then M.pushSevenGoodsData(r, acc) end
            return true
        end
        return false
    end
    -- 2) Battle Pass utama (war_order 1 / 2)
    local bpKind = M.bpPayKind(payId)
    if bpKind then
        local s = M.bpState(acc)
        local target = (bpKind == "price1") and 1 or 2
        if (tonumber(s.war_order) or 0) >= target then
            if r then M.pushWarOrderInfo(r, acc) end
            return true
        end
    end
    -- 3) Tabel paket berbayar (M.PAY_TABLES)
    local entries = M.payIndex()[payId]
    if not entries or #entries == 0 then
        return false
    end
    local blocked = false
    for _, e in ipairs(entries) do
        local kind, row = e.spec.kind, e.row
        if kind == "seven_pro" then
            local sp = sevenProEntry(acc, row.id)
            if sp.bought then
                if r then M.pushSevenCheckData(r, acc, row.id) end
                blocked = true
            else
                return false
            end
        elseif kind == "first_gift" then
            local fg = firstGift(acc)
            local st = tonumber(fg.state[tostring(row.id)]) or 0
            if st == 1 or st == 2 then
                if r then
                    r:push(MessageIDConst.ID_S2C_GetFirstGiftInfo, {ret = RET().RET_OK, gift = M.buildFirstGift(acc)})
                end
                blocked = true
            else
                return false
            end
        elseif kind == "fund" then
            local fs = fundState(acc)
            if fs.bought[row.type .. ":" .. row.group] ~= nil then
                if r then M.pushFunds(r, acc) end
                blocked = true
            else
                return false
            end
        elseif kind == "tree_fund" then
            if e.col == 1 then
                local te = treasureTreeEntry(acc, row.id)
                if te.bought then
                    if r then M.pushTreasureTreePurchase(r, acc, row.id, RET().RET_OK, {}) end
                    blocked = true
                else
                    return false
                end
            else
                return false
            end
        elseif kind == "level_order" then
            local o = loState(acc).orders[tostring(row.type)]
            if o and o.pay then
                if r then
                    r:push(MessageIDConst.ID_S2C_GetLevelOrderInfo, {ret = RET().RET_OK, level_orders = M.buildLevelOrders(acc)})
                end
                blocked = true
            else
                return false
            end
        elseif kind == "login_discount" then
            local ls = loginState(acc)
            if ls.buy[tostring(row.id)] then
                if r then
                    r:push(MessageIDConst.ID_S2C_GetActLoginDiscount, {ret = RET().RET_OK, login_discount = M.buildLoginDiscount(acc)})
                end
                blocked = true
            else
                return false
            end
        elseif kind == "level_discount" then
            local lds = levelDiscountState(acc)
            if lds.buy[tostring(row.id)] then
                if r and MessageIDConst.ID_S2C_GetActLevelDiscount then
                    r:push(MessageIDConst.ID_S2C_GetActLevelDiscount, {ret = RET().RET_OK, level_discount = M.buildLevelDiscount(acc)})
                end
                blocked = true
            else
                return false
            end
        elseif kind == "daily_pkg" then
            if num(row, "last_time") <= 0 then
                local dg = dailyGiftState(acc)
                if hasRechargeGet(dg.daily_recharge_get, row.id) then
                    if r then M.pushDailyGiftPkgInfo(r, acc) end
                    blocked = true
                else
                    return false
                end
            else
                return false
            end
        elseif kind == "optional_gift" then
            local os = M.optGiftState(acc)
            local maxBuy = math.max(num(row, "num_max"), 1)
            if (tonumber(os.buy_record[tostring(row.gift)]) or 0) >= maxBuy then
                if r then M.pushOptionalGiftInfo(r, acc) end
                blocked = true
            else
                return false
            end
        elseif kind == "gacha_skin_gift" then
            if acc.role and (tonumber(acc.role.gacha_skin_gift) or 0) >= 1 then
                if r and MessageIDConst.ID_S2C_GachaSkinGiftNotify then
                    r:push(MessageIDConst.ID_S2C_GachaSkinGiftNotify, {gacha_skin_gift = 1, is_have_skin = 1, rewards = {}})
                end
                blocked = true
            else
                return false
            end
        elseif kind == "zero_pay" then
            local ps = state(acc)
            if (tonumber(ps.bought[keyOf(e)]) or 0) >= 1 then
                blocked = true
            else
                return false
            end
        else
            return false
        end
    end
    return blocked
end

-- =============================================================================
-- Universal payId Resolver (dipanggil RechargeHandler.purchase)
-- =============================================================================
local function handleEntry(r, acc, op, e, opts)
    local spec, row, mod = e.spec, e.row, e.mod
    local kind = spec.kind
    local awards = {}
    if kind == "first_gift" then
        local s = firstGift(acc)
        if tonumber(s.state[tostring(row.id)]) ~= 1 then
            s.state[tostring(row.id)] = 2
        end
        r:push(MessageIDConst.ID_S2C_GetFirstGiftInfo, {ret = RET().RET_OK, gift = M.buildFirstGift(acc)})
    elseif kind == "fund" then
        local s = fundState(acc)
        s.bought[row.type .. ":" .. row.group] = now(acc)
        s.current[tostring(row.type)] = row.group
        M.pushFunds(r, acc)
        if MessageIDConst.ID_S2C_BuyFundTicket then
            r:push(MessageIDConst.ID_S2C_BuyFundTicket, {ret = RET().RET_OK, awards = {}})
        end
    elseif kind == "tree_fund" then
        local s = fundState(acc)
        s.bought["tree:" .. row.id .. ":" .. e.col] = now(acc)
        local ts = M.treasureTreeState(acc)
        ts.active_type = row.id
        local te = treasureTreeEntry(acc, row.id)
        local already = te.bought
        if e.col == 1 and not already then
            te.bought = true
            te.buy_day = serverDay(acc)
            local back = num(row, "return_num")
            if back > 0 then
                awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = back}}
            end
            M.pushTreasureTreePurchase(r, acc, row.id, RET().RET_OK, awards)
        else
            local back = num(row, "return_num")
            if back > 0 then
                awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = back}}
            end
            local retCode = already and (RET().RET_FUND_TREASUSRE_TREE_ALREADY_ACTIVE or RET().RET_OK) or RET().RET_OK
            M.pushTreasureTreePurchase(r, acc, row.id, retCode, awards)
        end
        if MessageIDConst.ID_S2C_GetCustomActDetail then
            r:push(MessageIDConst.ID_S2C_GetCustomActDetail, {
                ret = RET().RET_OK,
                act_id = row.id,
                fund_tree = M.buildTreasureTreeDetail(acc, row.id),
            })
        end
    elseif kind == "level_order" then
        local o = loOrder(acc, row)
        o.pay = true
        r:push(MessageIDConst.ID_S2C_GetLevelOrderInfo, {ret = RET().RET_OK, level_orders = M.buildLevelOrders(acc)})
    elseif kind == "mini" or kind == "mini_pro" then
        return miniBuy(acc, op, kind, row.id)
    elseif kind == "unlock" then
        -- hanya membuka fitur (pay.gold tetap masuk dari RechargeHandler)
    elseif kind == "seven_pro" then
        local sp = M.sevenProState(acc)
        sp.active_id = row.id
        local pe = sevenProEntry(acc, row.id)
        pe.bought = true
        pe.buy_day = serverDay(acc)
        M.pushSevenCheckData(r, acc, row.id)
    elseif kind == "optional_gift" then
        local os = M.optGiftState(acc)
        os.theme_id = num(row, "id") > 0 and num(row, "id") or (os.theme_id or 1)
        awards = M.optionalGiftAwards(acc, row)
        os.buy_record[tostring(row.gift)] = (tonumber(os.buy_record[tostring(row.gift)]) or 0) + 1
        if MessageIDConst.ID_S2C_BuyOptionalGift then
            r:push(MessageIDConst.ID_S2C_BuyOptionalGift, {
                ret = RET().RET_OK,
                level_id = row.gift,
                awards = awards,
                buy_record = buildOptBuyRecord(os),
            })
        end
        M.pushOptionalGiftInfo(r, acc)
    elseif kind == "helpgift" then
        local gift = num(row, "gift_id" .. e.col)
        if gift > 0 then
            awards = {{type = Inv.TYPE_ITEM, value = gift, size = 1}}
        end
    elseif kind == "daily_pkg" then
        local dg = dailyGiftState(acc)
        local lastDays = num(row, "last_time")
        if lastDays > 0 then
            -- Paket 7 hari ($14.99 / 25115) atau 30 hari ($49.99 / 29307)
            local t = now(acc)
            if dg.continuous_buy_end < t then
                dg.continuous_buy_start = t - 60
                dg.continuous_buy_end = t + lastDays * 86400
            else
                dg.continuous_buy_end = dg.continuous_buy_end + lastDays * 86400
            end
            for i = 1, mod.length() do
                local other = mod.indexOf(i)
                if num(other, "price_type") == M.PRICE_RMB and num(other, "type") > 0 then
                    for _, a in ipairs(M.rowRewards(mod, other)) do
                        table.insert(awards, a)
                    end
                end
            end
            awards = merge(awards)
        else
            addRechargeGet(dg.daily_recharge_get, row.id)
            awards = M.dailyPkgShowAwards(row.id)
        end
        M.pushDailyGiftPkgInfo(r, acc)
    elseif kind == "gacha_skin_gift" then
        -- Keempat skin di PopupSkinGiftLayer memakai pay_id 18327..18330 (atau pilihan yang tersimpan di PopupSkinGiftLayer)
        local targetRow = row
        local okSt, selId = pcall(function()
            return G_StorageManager and G_StorageManager.loadUser and G_StorageManager:loadUser("PopupSkinGiftLayer")
        end)
        selId = okSt and tonumber(selId) or nil
        if selId and cfgGet(mod, selId) then
            targetRow = cfgGet(mod, selId)
        end
        local skinId = num(targetRow, "id")
        local hadSkin = Inv.collection(acc).skins[tostring(skinId)] ~= nil
        if skinId > 0 then
            table.insert(awards, {type = Inv.TYPE_HERO_SKIN, value = skinId, size = 1})
        end
        for _, a in ipairs(M.rowRewards(mod, targetRow)) do
            table.insert(awards, a)
        end
        awards = merge(awards)
        acc.role = acc.role or {}
        acc.role.gacha_skin_gift = 1
        if skinId > 0 then
            local colSkins = Inv.collection(acc).skins
            if not colSkins[tostring(skinId)] then
                colSkins[tostring(skinId)] = {base_id = skinId, hero_id = 0, is_unlock = true}
                if op and op.skin_insert then
                    op.skin_insert[skinId] = true
                end
            end
        end
        if MessageIDConst.ID_S2C_GachaSkinGiftNotify then
            r:push(MessageIDConst.ID_S2C_GachaSkinGiftNotify, {
                gacha_skin_gift = 1,
                is_have_skin = hadSkin and 1 or 0,
                rewards = awards,
            })
        end
        if G_OfflineDB and acc.server_id then
            G_OfflineDB:markServerDirty(acc.server_id)
            G_OfflineDB:saveServer(acc.server_id)
        end
    elseif kind == "template" then
        local tpl = num(row, "template")
        for i = 1, mod.length() do
            local other = mod.indexOf(i)
            if num(other, "template") == tpl then
                for _, a in ipairs(M.rowRewards(mod, other)) do
                    table.insert(awards, a)
                end
            end
        end
        awards = merge(awards)
    elseif kind == "login_discount" then
        awards = M.rowRewards(mod, row)
        local ls = loginState(acc)
        ls.buy[tostring(row.id)] = true
        ls.start[tostring(row.id)] = ls.start[tostring(row.id)] or now(acc)
        r:push(MessageIDConst.ID_S2C_BuyActLoginDiscount, {ret = RET().RET_OK, id = row.id, awards = awards, isRmb = true})
        r:push(MessageIDConst.ID_S2C_GetActLoginDiscount, {ret = RET().RET_OK, login_discount = M.buildLoginDiscount(acc)})
    elseif kind == "level_discount" then
        awards = M.rowRewards(mod, row)
        local lds = levelDiscountState(acc)
        lds.buy[tostring(row.id)] = true
        lds.start[tostring(row.id)] = lds.start[tostring(row.id)] or now(acc)
        if MessageIDConst.ID_S2C_BuyActLevelDiscount then
            r:push(MessageIDConst.ID_S2C_BuyActLevelDiscount, {ret = RET().RET_OK, id = row.id, awards = awards, isRmb = true})
        end
        if MessageIDConst.ID_S2C_GetActLevelDiscount then
            r:push(MessageIDConst.ID_S2C_GetActLevelDiscount, {ret = RET().RET_OK, level_discount = M.buildLevelDiscount(acc)})
        end
    else
        awards = M.rowRewards(mod, row)
    end
    Inv.addAwards(acc, op, awards)
    return awards
end

-- return hadiah tambahan (ikut S2C_RechargeNotice)
function M.onRecharge(r, acc, payConfig, op, opts)
    opts = opts or {}
    local payId = tonumber(field(payConfig, "id", 0)) or 0
    local s = state(acc)
    -- Tambah kesempatan Wish Harian (+1 tiap top-up, maks 5)
    local ds = desireState(acc)
    ds.is_up_daily = true
    ds.times = math.min((tonumber(ds.times) or 0) + 1, 5)
    M.pushDesireInfo(r, acc)
    local extra = {}
    -- PLAN FIX 22: Barisan Summon (Recharge7DayGift, payId = 10901)
    if payId == M.SEVEN_GOODS_PAY_ID then
        local sg = M.sevenGoodsState(acc)
        if not sg.bought then
            sg.bought = true
            sg.buy_day = serverDay(acc)
        end
        M.pushSevenGoodsData(r, acc)
    end
    local bpKind = M.bpPayKind(payId)
    if bpKind then
        for _, a in ipairs(M.bpBuy(r, acc, op, bpKind)) do
            table.insert(extra, a)
        end
    end
    local shopInfo = opts.shop_info
    local shopActive = shopInfo ~= nil and not (shopInfo.kind == "shop_fix" and shopInfo.active == false)
    local covered = shopActive or opts.card ~= nil
    for _, e in ipairs(M.payIndex()[payId] or {}) do
        if not covered or M.STATE_KINDS[e.spec.kind or ""] then
            local k = keyOf(e)
            s.bought[k] = (s.bought[k] or 0) + 1
            for _, a in ipairs(handleEntry(r, acc, op, e, opts)) do
                table.insert(extra, a)
            end
        end
    end
    return merge(extra)
end

M.onPayDelivered = M.onRecharge

function M.pushInitialData(r, acc)
    M.pushSevenGoodsData(r, acc)
    M.pushSevenCheckData(r, acc)
    M.pushFunds(r, acc)
    if MessageIDConst.ID_S2C_GetCollectGodPassNum then
        r:push(MessageIDConst.ID_S2C_GetCollectGodPassNum, {ret = RET().RET_OK, pass_num = 100})
    end
    M.pushDailyGiftPkgInfo(r, acc)
    M.pushDesireInfo(r, acc)
    if MessageIDConst.ID_S2C_GetFirstGiftInfo then
        r:push(MessageIDConst.ID_S2C_GetFirstGiftInfo, {ret = RET().RET_OK, gift = M.buildFirstGift(acc)})
    end
    M.pushWarOrderInfo(r, acc)
    if MessageIDConst.ID_S2C_GetLevelOrderInfo then
        r:push(MessageIDConst.ID_S2C_GetLevelOrderInfo, {ret = RET().RET_OK, level_orders = M.buildLevelOrders(acc)})
    end
    if MessageIDConst.ID_S2C_GetActLoginDiscount then
        r:push(MessageIDConst.ID_S2C_GetActLoginDiscount, {ret = RET().RET_OK, login_discount = M.buildLoginDiscount(acc)})
    end
    if MessageIDConst.ID_S2C_GetActLevelDiscount then
        r:push(MessageIDConst.ID_S2C_GetActLevelDiscount, {ret = RET().RET_OK, level_discount = M.buildLevelDiscount(acc)})
    end
    M.pushResourceBackData(r, acc)
    M.pushOptionalGiftInfo(r, acc)
    local ts = M.treasureTreeState(acc)
    local te = treasureTreeEntry(acc, ts.active_type)
    if te and te.bought then
        M.pushTreasureTreePurchase(r, acc, ts.active_type, RET().RET_OK, {})
    end
end

-- =============================================================================
function M.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_GetWarOrderInfo", onGetWarOrderInfo)
    reg("ID_C2S_BuyWarOrder", onBuyWarOrder)
    reg("ID_C2S_GetWarOrderAward", onGetWarOrderAward)
    reg("ID_C2S_GetWarOrderTask", onGetWarOrderTask)
    reg("ID_C2S_BuyWarOrderLevel", onBuyWarOrderLevel)
    reg("ID_C2S_WarOrderGetAward", onWarOrderGetAward)
    reg("ID_C2S_WarOrderGetTask", onWarOrderGetTask)
    reg("ID_C2S_WarOrderBuyLevel", onWarOrderBuyLevel)
    reg("ID_C2S_GetLevelOrderInfo", onGetLevelOrderInfo)
    reg("ID_C2S_GainLevelOrderAward", onGainLevelOrderAward)
    reg("ID_C2S_GetFundsInfo", onGetFundsInfo)
    reg("ID_C2S_GainFundAward", onGainFundAward)
    reg("ID_C2S_BuyFundTicket", onBuyFundTicket)
    reg("ID_C2S_GainServerAward", onGainServerAward)
    reg("ID_C2S_GetFirstGiftInfo", onGetFirstGiftInfo)
    reg("ID_C2S_GetFirstGiftAward", onGetFirstGiftAward)
    reg("ID_C2S_GetActLoginDiscount", onGetActLoginDiscount)
    reg("ID_C2S_BuyActLoginDiscount", onBuyActLoginDiscount)
    reg("ID_C2S_GetActLevelDiscount", H.onGetActLevelDiscount)
    reg("ID_C2S_BuyActLevelDiscount", H.onBuyActLevelDiscount)
    reg("ID_C2S_GetDailyGiftPkgAward", onGetDailyGiftPkgAward)
    reg("ID_C2S_GetDesireInfo", onGetDesireInfo)
    reg("ID_C2S_MakeDesire", onMakeDesire)
    -- PLAN FIX 22: 6 sistem paket berbayar / top-up yang sebelumnya MISSING
    reg("ID_C2S_GetSevenGoodsReward", H.onGetSevenGoodsReward)
    reg("ID_C2S_GetSevenCheckReward", H.onGetSevenCheckReward)
    reg("ID_C2S_FundTreasureTargetList", H.onFundTreasureTargetList)
    reg("ID_C2S_FundTreasureTreeGetAward", H.onFundTreasureTreeGetAward)
    reg("ID_C2S_ActResourceBackAward", H.onActResourceBackAward)
    reg("ID_C2S_NewHeroGetAward", H.onNewHeroGetAward)
    reg("ID_C2S_GetOptionalGiftInfo", H.onGetOptionalGiftInfo)
    reg("ID_C2S_SetOptionalGift", H.onSetOptionalGift)
    reg("ID_C2S_BuyOptionalGift", H.onBuyOptionalGift)
end

return M
