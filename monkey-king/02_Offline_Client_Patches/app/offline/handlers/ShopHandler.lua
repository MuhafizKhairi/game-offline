-- =============================================================================
-- ShopHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_6 / Plan 16 : Seluruh toko dalam game
--
--   * Toko Tetap (shop_type 0, shop_fix.lua) & Toko Event (shop_type 3, shop_active.lua)
--       - buy_count per barang per periode (num_ban_type):
--           0 tanpa batas (counter harian utk harga bertingkat price*_add)
--           1 seumur hidup, 2 harian, 3 mingguan (Senin), 4 siklus num_ban_range hari,
--           5 bulanan, 6 musim 28 hari
--       - periode dihitung dari Server Day / jam server (jam HP + offset NEXTDAY) ->
--         hari berganti / NEXTDAY otomatis me-reset kuota ke 0 (tanpa job terjadwal).
--       - harga: price1 DAN price2 (bila ada) dibayar (sama dengan PopupShopItemBuy);
--         price*_add -> harga bertingkat dari price.lua (id, time).
--       - barang ber-harga RMB (price1_type 99) ditolak di sini -> dibeli lewat
--         GameAgent:pay -> RechargeHandler (Plan 17).
--   * Toko Acak (shop_type 1: shop 10 Instrument/法宝, shop 139 Immortal Ruins)
--       - slot = cell_1..cell_6 di shop.lua (heap shop_random.lua); tiap heap memilih
--         item_group berbobot `rate` sesuai level & Server Day, lalu barang dari
--         shop_random_items.lua (filter hari-dalam-minggu, hindari duplikat).
--       - Auto-Refresh saat Server Day berganti; refresh manual C2S_ShopRefresh:
--           1 = gratis (free_times_max, +1 tiap free_times_time detik)
--           2 = Refresh Token (item DataConst.ITEM_REFRESH_TOKEN = 5) bila is_cost = 1
--           3 = resource (buy_type/buy_value/buy_size, mis. 20 元宝) maks buy_time/hari
--   * Toko Acak Global (shop_type 2: shop 4 神龛) -> g_random_shop dari shop_random
--     bila ada baris untuk shop tsb (saat ini tidak ada -> daftar kosong tapi valid).
--
-- Koreksi rencana: Hero Soul/Awakening/Equipment/Pet/Guild Shop di versi ini adalah
-- toko TETAP (shop_type 0); hanya shop 10 & 139 yang acak. shop_crystal tidak
-- dipakai client (tak ada listener S2C_GetShopCrystal) -> tidak di-handle.
--
-- State akun: acc.modules.shop = {
--     fix    = { ["shopId"] = { ["goodsId"] = {n = jumlah, p = "kunci periode"} } },
--     random = { ["shopId"] = {born_time, day, free_cnt, free_time, manual_day,
--                              manual_cnt, goods = {{no, id, buy}}} },
-- }
-- API untuk modul lain:
--   ShopHandler.buildShopInfo(acc, shopId)  -> tabel ShopInfo (tanpa ret)
--   ShopHandler.pushShopInfo(r, acc, shopId)
--   ShopHandler.getFixBuyCount(acc, shopId, goodsId)
--   ShopHandler.addFixBuyCount(acc, shopId, goodsId, n)  (dipakai Plan 17 utk barang RMB)
-- =============================================================================

local ShopHandler = {}

local Inv = require("app.offline.OfflineInventory")

ShopHandler.TYPE_FIX           = 0
ShopHandler.TYPE_RANDOM        = 1
ShopHandler.TYPE_GLOBAL_RANDOM = 2
ShopHandler.TYPE_ACTIVE        = 3

ShopHandler.PRICE_RMB          = 99   -- ShopConst.NORMAL_SHOP_SUB_MONEY
ShopHandler.ITEM_REFRESH_TOKEN = 5    -- DataConst.ITEM_REFRESH_TOKEN
ShopHandler.REFRESH_FREE       = 1
ShopHandler.REFRESH_TOKEN      = 2
ShopHandler.REFRESH_RESOURCE   = 3
ShopHandler.MAX_BUY_PER_CALL   = 999

local DAY = 86400

local function log(fmt, ...)
    print("[ShopHandler] " .. string.format(fmt, ...))
end

local function RET(name)
    return MessageErrorConst[name] or MessageErrorConst.RET_ERROR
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

local function modOf(acc, name)
    acc.modules = acc.modules or {}
    if type(acc.modules[name]) ~= "table" then
        acc.modules[name] = {}
    end
    return acc.modules[name]
end

local function shopState(acc)
    local s = modOf(acc, "shop")
    s.fix = s.fix or {}
    s.random = s.random or {}
    return s
end

local function now(acc)
    return G_OfflineDB:getServerTime(acc.server_id)
end

local function serverDay(acc)
    local d = G_OfflineDB:getServerDay(acc.server_id)
    if d <= 0 then
        d = 1
    end
    return d
end

local function level(acc)
    return (acc.role and acc.role.level) or 1
end

-- RNG lokal (tidak mengganggu math.random global modul lain)
local rngState = (os.time() % 2147483647) + 1
local function rand(n)
    rngState = (rngState * 1103515245 + 12345) % 2147483648
    if not n or n <= 1 then
        return 1
    end
    return math.floor(rngState / 65536) % n + 1
end
function ShopHandler.setSeed(seed)
    rngState = (math.floor(tonumber(seed) or 1) % 2147483647) + 1
end

-- -----------------------------------------------------------------------------
-- Config cache
-- -----------------------------------------------------------------------------
local cache = {}

local function shopCfg(shopId)
    return cfgGet(cfgModule("shop"), shopId)
end

local function shopType(shopId)
    local c = shopCfg(shopId)
    return c and c.shop_type or nil
end

-- id goods -> config (shop_fix utk type 0, shop_active utk type 3)
local function goodsCfg(shopId, goodsId)
    local t = shopType(shopId)
    local c
    if t == ShopHandler.TYPE_ACTIVE then
        c = cfgGet(cfgModule("shop_active"), goodsId)
    else
        c = cfgGet(cfgModule("shop_fix"), goodsId)
    end
    if c and c.shop_id == shopId then
        return c
    end
    return nil
end

-- price.lua -> [id] = {[time] = price, max = time terbesar}
local function priceIndex()
    if cache.price then
        return cache.price
    end
    local idx = {}
    local mod = cfgModule("price")
    if mod then
        for i = 1, mod.length() do
            local p = mod.indexOf(i)
            local e = idx[p.id]
            if not e then
                e = {max = 0}
                idx[p.id] = e
            end
            e[p.time] = p.price
            if p.time > e.max then
                e.max = p.time
            end
        end
    end
    cache.price = idx
    return idx
end

-- harga total untuk membeli `n` barang ke-(bought+1)..(bought+n) dari tabel bertingkat
function ShopHandler.growthPrice(addId, bought, n)
    local e = priceIndex()[addId]
    if not e then
        return 0
    end
    local total = 0
    for t = bought + 1, bought + n do
        local tt = math.min(t, e.max)
        local p = e[tt]
        while p == nil and tt > 1 do
            tt = tt - 1
            p = e[tt]
        end
        total = total + (p or 0)
    end
    return total
end

-- shop_random: [shopId][heap] = {rows...}
local function randomIndex()
    if cache.random then
        return cache.random
    end
    local idx = {}
    local mod = cfgModule("shop_random")
    if mod then
        for i = 1, mod.length() do
            local r = mod.indexOf(i)
            idx[r.shop_id] = idx[r.shop_id] or {}
            idx[r.shop_id][r.heap] = idx[r.shop_id][r.heap] or {}
            table.insert(idx[r.shop_id][r.heap], r)
        end
    end
    cache.random = idx
    return idx
end

-- shop_random_items: [item_group] = {rows...}
local function groupIndex()
    if cache.group then
        return cache.group
    end
    local idx = {}
    local mod = cfgModule("shop_random_items")
    if mod then
        for i = 1, mod.length() do
            local r = mod.indexOf(i)
            idx[r.item_group] = idx[r.item_group] or {}
            table.insert(idx[r.item_group], r)
        end
    end
    cache.group = idx
    return idx
end

-- -----------------------------------------------------------------------------
-- Periode kuota
-- -----------------------------------------------------------------------------
local function dayNumber(t)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec = 12, 0, 0
    return math.floor(os.time(d) / DAY)
end

-- Senin = 1 .. Minggu = 7
local function weekday(t)
    local w = tonumber(os.date("%w", t)) or 0   -- 0 = Minggu
    if w == 0 then
        return 7
    end
    return w
end

function ShopHandler.periodKey(acc, cfg)
    local ban = cfg.num_ban_type or 0
    local t = now(acc)
    if ban == 1 then
        return "L"
    elseif ban == 0 or ban == 2 then
        return "D" .. serverDay(acc)
    elseif ban == 3 then
        return "W" .. math.floor((dayNumber(t) + 3) / 7)   -- 1970-01-01 = Kamis
    elseif ban == 4 then
        -- num_ban_range hanya ada di shop_fix (metatable config assert pada key asing)
        local okR, rv = pcall(function() return cfg.num_ban_range end)
        local range = okR and tonumber(rv) or 0
        if range <= 0 then
            range = 7
        end
        return "R" .. math.floor((serverDay(acc) - 1) / range)
    elseif ban == 5 then
        local d = os.date("*t", t)
        return "M" .. (d.year * 100 + d.month)
    elseif ban == 6 then
        return "S" .. math.floor((serverDay(acc) - 1) / 28)
    end
    return "L"
end

-- batas beli; nil = tanpa batas
local function banMax(cfg)
    local ban = cfg.num_ban_type or 0
    if ban == 0 then
        return nil
    end
    local v = tonumber(cfg.num_ban_value) or 0
    if v <= 0 then
        return nil
    end
    return v
end

local function fixEntry(acc, shopId, goodsId, cfg)
    local s = shopState(acc)
    local key = tostring(shopId)
    s.fix[key] = s.fix[key] or {}
    local e = s.fix[key][tostring(goodsId)]
    local p = ShopHandler.periodKey(acc, cfg)
    if not e then
        e = {n = 0, p = p}
        s.fix[key][tostring(goodsId)] = e
    elseif e.p ~= p then
        e.n, e.p = 0, p   -- periode baru -> kuota reset
    end
    return e
end

function ShopHandler.getFixBuyCount(acc, shopId, goodsId)
    local cfg = goodsCfg(shopId, goodsId)
    if not cfg then
        return 0
    end
    return fixEntry(acc, shopId, goodsId, cfg).n
end

function ShopHandler.addFixBuyCount(acc, shopId, goodsId, n)
    local cfg = goodsCfg(shopId, goodsId)
    if not cfg then
        return 0
    end
    local e = fixEntry(acc, shopId, goodsId, cfg)
    e.n = e.n + (n or 1)
    G_OfflineDB:markServerDirty(acc.server_id)
    return e.n
end

-- -----------------------------------------------------------------------------
-- Toko acak
-- -----------------------------------------------------------------------------
local function heapsOf(shopId)
    local c = shopCfg(shopId)
    local list = {}
    if c then
        for i = 1, 6 do
            local h = c["cell_" .. i] or 0
            if h > 0 then
                table.insert(list, h)
            end
        end
    end
    if #list == 0 then
        -- tanpa definisi cell: semua heap yang ada di shop_random (urut)
        local heaps = randomIndex()[shopId] or {}
        for h in pairs(heaps) do
            table.insert(list, h)
        end
        table.sort(list)
    end
    return list
end

local function pickWeighted(rows, weightKey)
    local total = 0
    for _, r in ipairs(rows) do
        total = total + (r[weightKey] or 0)
    end
    if total <= 0 then
        return nil
    end
    local roll = rand(total)
    for _, r in ipairs(rows) do
        roll = roll - (r[weightKey] or 0)
        if roll <= 0 then
            return r
        end
    end
    return rows[#rows]
end

local function pickGoods(acc, shopId, heap, used)
    local rows = (randomIndex()[shopId] or {})[heap] or {}
    local lv, day = level(acc), serverDay(acc)
    local cand = {}
    for _, r in ipairs(rows) do
        local okLv = lv >= (r.lv_min or 0) and (r.lv_max == 0 or lv <= r.lv_max)
        local okDay = day >= (r.open_day or 0) and ((r.close_day or 0) == 0 or day <= r.close_day)
        if okLv and okDay and (r.rate or 0) > 0 then
            table.insert(cand, r)
        end
    end
    local wd = weekday(now(acc))
    for _ = 1, 4 do
        local row = pickWeighted(cand, "rate")
        if not row then
            return nil
        end
        local items = {}
        local fallback = {}
        for _, it in ipairs(groupIndex()[row.item_group] or {}) do
            local wmin, wmax = it.weekday_min or 0, it.weekday_max or 0
            local okW = wmin == 0 or (wd >= wmin and wd <= (wmax > 0 and wmax or 7))
            if okW then
                table.insert(fallback, it)
                if not used[it.id] then
                    table.insert(items, it)
                end
            end
        end
        if #items == 0 then
            items = fallback
        end
        if #items > 0 then
            return items[rand(#items)]
        end
    end
    return nil
end

function ShopHandler.generateRandomGoods(acc, shopId)
    local goods, used = {}, {}
    for no, heap in ipairs(heapsOf(shopId)) do
        local it = pickGoods(acc, shopId, heap, used)
        if it then
            used[it.id] = true
            table.insert(goods, {no = no, id = it.id, buy = 0})
        end
    end
    return goods
end

local function regenFree(acc, st, cfg)
    local maxFree = cfg.free_times_max or 0
    local period = cfg.free_times_time or 0
    local t = now(acc)
    if maxFree <= 0 then
        st.free_cnt, st.free_time = 0, t
        return
    end
    if st.free_cnt >= maxFree then
        st.free_cnt = maxFree
        return
    end
    if period > 0 and t > st.free_time then
        local k = math.floor((t - st.free_time) / period)
        if k > 0 then
            st.free_cnt = math.min(maxFree, st.free_cnt + k)
            st.free_time = st.free_time + k * period
            if st.free_cnt >= maxFree then
                st.free_time = t
            end
        end
    end
end

-- state toko acak (auto-refresh saat Server Day berganti)
function ShopHandler.randomState(acc, shopId)
    local cfg = shopCfg(shopId) or {}
    local s = shopState(acc)
    local key = tostring(shopId)
    local st = s.random[key]
    local day = serverDay(acc)
    local t = now(acc)
    if not st then
        st = {born_time = t, day = day, free_cnt = cfg.free_times_max or 0, free_time = t,
              manual_day = day, manual_cnt = 0, goods = ShopHandler.generateRandomGoods(acc, shopId)}
        s.random[key] = st
        G_OfflineDB:markServerDirty(acc.server_id)
    end
    if st.day ~= day then
        st.day = day
        st.born_time = t
        st.goods = ShopHandler.generateRandomGoods(acc, shopId)
        G_OfflineDB:markServerDirty(acc.server_id)
    end
    if st.manual_day ~= day then
        st.manual_day, st.manual_cnt = day, 0
    end
    regenFree(acc, st, cfg)
    return st
end

-- -----------------------------------------------------------------------------
-- Builder pesan
-- -----------------------------------------------------------------------------
local function goodsListForShop(shopId, t)
    -- daftar id goods milik shop (urut) dari shop_fix / shop_active
    cache.shopGoods = cache.shopGoods or {}
    local key = shopId
    if cache.shopGoods[key] then
        return cache.shopGoods[key]
    end
    local list = {}
    local mod = cfgModule(t == ShopHandler.TYPE_ACTIVE and "shop_active" or "shop_fix")
    if mod then
        for i = 1, mod.length() do
            local c = mod.indexOf(i)
            if c.shop_id == shopId and (t == ShopHandler.TYPE_ACTIVE or c.is_true == 1) then
                table.insert(list, c)
            end
        end
    end
    cache.shopGoods[key] = list
    return list
end

local function buildCountList(acc, shopId, t)
    local list = {}
    local s = shopState(acc)
    local saved = s.fix[tostring(shopId)] or {}
    for _, c in ipairs(goodsListForShop(shopId, t)) do
        local e = saved[tostring(c.id)]
        if e then
            local cur = fixEntry(acc, shopId, c.id, c)
            if cur.n > 0 then
                table.insert(list, {goods_id = c.id, buy_count = cur.n})
            end
        end
    end
    return list
end

local function buildRandomGoods(list)
    local out = {}
    for _, g in ipairs(list or {}) do
        table.insert(out, {goods_id = g.id, buy_count = g.buy or 0, goods_no = g.no})
    end
    return out
end

function ShopHandler.buildShopInfo(acc, shopId)
    local t = shopType(shopId)
    if t == nil then
        return nil
    end
    local info = {shop_id = shopId}
    if t == ShopHandler.TYPE_FIX then
        info.fixed_shop = {goods = buildCountList(acc, shopId, t)}
    elseif t == ShopHandler.TYPE_ACTIVE then
        info.active_shop = {goods = buildCountList(acc, shopId, t), param1 = 0}
    elseif t == ShopHandler.TYPE_RANDOM then
        local st = ShopHandler.randomState(acc, shopId)
        info.random_shop = {
            born_time = st.born_time,
            today_manual_count = st.manual_cnt,
            free_cnt_time = st.free_time,
            free_cnt = st.free_cnt,
            goods = buildRandomGoods(st.goods),
        }
    elseif t == ShopHandler.TYPE_GLOBAL_RANDOM then
        local st = ShopHandler.randomState(acc, shopId)
        info.g_random_shop = {
            last_change_time = st.born_time,
            goods = buildRandomGoods(st.goods),
            next_goods = {},
        }
    end
    return info
end

function ShopHandler.pushShopInfo(r, acc, shopId)
    local info = ShopHandler.buildShopInfo(acc, shopId)
    if info then
        info.ret = MessageErrorConst.RET_OK
        r:push(MessageIDConst.ID_S2C_GetShopInfo, info)
    end
end

-- -----------------------------------------------------------------------------
-- Pembayaran
-- -----------------------------------------------------------------------------
-- costs = {{type, value, size}}; return true bila semua cukup
local function canAfford(acc, costs)
    for _, c in ipairs(costs) do
        if Inv.getAmount(acc, c.type, c.value) < c.size then
            return false, c
        end
    end
    return true
end

local function payCosts(acc, op, costs)
    for _, c in ipairs(costs) do
        Inv.cost(acc, op, c.type, c.value, c.size)
    end
end

-- biaya barang toko tetap / event. return costs | nil, retName
local function fixCosts(cfg, shopT, bought, n, buyType)
    local costs = {}
    if shopT == ShopHandler.TYPE_ACTIVE then
        if (tonumber(cfg.and_price1_type) or 0) == 0 and (tonumber(cfg.or_price1_type) or 0) == 0 then
            return costs
        end
    else
        local okFree, pf = pcall(function() return cfg.price_free end)
        if okFree and tonumber(pf) == 1 then
            return costs
        end
    end
    local function addCost(ptype, pvalue, size)
        if (ptype or 0) == 0 or (pvalue or 0) == 0 then
            return true
        end
        if ptype == ShopHandler.PRICE_RMB then
            return false
        end
        if size > 0 then
            table.insert(costs, {type = ptype, value = pvalue, size = size})
        end
        return true
    end
    if shopT == ShopHandler.TYPE_ACTIVE then
        -- shop_active: and_price1+and_price2 (gabungan) atau or_priceN (pilih buy_type)
        local hasAnd = (cfg.and_price1_type or 0) > 0
        if hasAnd and (buyType == nil or buyType == 0 or (cfg.or_price1_type or 0) == 0) then
            for i = 1, 2 do
                if not addCost(cfg["and_price" .. i .. "_type"], cfg["and_price" .. i .. "_value"],
                               (cfg["and_price" .. i .. "_size"] or 0) * n) then
                    return nil, "RET_SHOP_TYPE_ERROR"
                end
            end
        else
            local i = (buyType == 2 and (cfg.or_price2_type or 0) > 0) and 2 or 1
            if not addCost(cfg["or_price" .. i .. "_type"], cfg["or_price" .. i .. "_value"],
                           (cfg["or_price" .. i .. "_size"] or 0) * n) then
                return nil, "RET_SHOP_TYPE_ERROR"
            end
        end
        return costs
    end
    for i = 1, 2 do
        local add = cfg["price" .. i .. "_add"] or 0
        local size
        if add ~= 0 then
            size = ShopHandler.growthPrice(add, bought, n)
        else
            size = (cfg["price" .. i .. "_size"] or 0) * n
        end
        if not addCost(cfg["price" .. i .. "_type"], cfg["price" .. i .. "_value"], size) then
            return nil, "RET_SHOP_TYPE_ERROR"
        end
    end
    return costs
end

local function awardOf(t, v, s)
    return {type = t, value = v, size = s}
end

-- -----------------------------------------------------------------------------
-- Inti beli (dipakai BuyShopGoods & MultiBuyShopGoods)
-- return awards | nil, retName
-- -----------------------------------------------------------------------------
local function buyFixed(acc, op, shopId, shopT, goodsId, n, buyType)
    local cfg = goodsCfg(shopId, goodsId)
    if not cfg then
        return nil, "RET_SHOP_ITEM_NO_EXIST"
    end
    if shopT == ShopHandler.TYPE_FIX then
        local lv = level(acc)
        if cfg.is_true ~= 1 or lv < (cfg.level_min or 0) or ((cfg.level_max or 0) > 0 and lv > cfg.level_max) then
            return nil, "RET_SHOP_ITEM_NO_EXIST"
        end
    end
    local e = fixEntry(acc, shopId, goodsId, cfg)
    local maxN = banMax(cfg)
    if maxN and e.n + n > maxN then
        return nil, "RET_SHOP_BUY_COUNT_EXCEED_LIMIT"
    end
    local costs, err = fixCosts(cfg, shopT, e.n, n, buyType)
    if not costs then
        return nil, err
    end
    if not canAfford(acc, costs) then
        return nil, "RET_ITEM_NOT_ENOUGH"
    end
    payCosts(acc, op, costs)
    e.n = e.n + n
    local awards = {}
    if (cfg.type or 0) > 0 and (cfg.size or 0) > 0 then
        table.insert(awards, awardOf(cfg.type, cfg.value, cfg.size * n))
    end
    if shopT == ShopHandler.TYPE_ACTIVE and (cfg.type2 or 0) > 0 and (cfg.size2 or 0) > 0 then
        table.insert(awards, awardOf(cfg.type2, cfg.value2, cfg.size2 * n))
    end
    local okDS, directSrv = pcall(function() return cfg.direct_use_server end)
    if okDS and tonumber(directSrv) == 1 then
        local okIC, IC = pcall(require, "app.offline.handlers.ItemAndCollectionHandler")
        local itemMod = cfgModule("item")
        if okIC and IC and IC.rollDrop and itemMod then
            local expanded = {}
            for _, a in ipairs(awards) do
                local itCfg = (a.type == Inv.TYPE_ITEM) and cfgGet(itemMod, a.value) or nil
                local itType = itCfg and tonumber(itCfg.item_type) or 0
                local itVal = itCfg and tonumber(itCfg.item_value) or 0
                if itType == 1 and itVal > 0 then
                    local drops = IC.rollDrop(itVal, a.size, IC.RANDOM_ITEMS and IC.RANDOM_ITEMS[itCfg.id] ~= nil)
                    if drops and #drops > 0 then
                        for _, da in ipairs(drops) do
                            table.insert(expanded, da)
                        end
                    else
                        table.insert(expanded, a)
                    end
                else
                    table.insert(expanded, a)
                end
            end
            if #expanded > 0 then
                awards = IC.merge and IC.merge(expanded) or expanded
            end
        end
    end
    Inv.addAwards(acc, op, awards)
    return awards
end

local function buyRandom(acc, op, shopId, goodsNo)
    local st = ShopHandler.randomState(acc, shopId)
    local g
    for _, x in ipairs(st.goods) do
        if x.no == goodsNo then
            g = x
        end
    end
    if not g then
        return nil, "RET_SHOP_ITEM_NO_EXIST"
    end
    if (g.buy or 0) > 0 then
        return nil, "RET_SHOP_BUY_COUNT_EXCEED_LIMIT"
    end
    local it = cfgGet(cfgModule("shop_random_items"), g.id)
    if not it then
        return nil, "RET_SHOP_ITEM_NO_EXIST"
    end
    local costs = {}
    if it.price_free ~= 1 then
        for i = 1, 2 do
            local t, v, s = it["type" .. i] or 0, it["value" .. i] or 0, it["size" .. i] or 0
            if t > 0 and v > 0 and s > 0 then
                table.insert(costs, {type = t, value = v, size = s})
            end
        end
    end
    if not canAfford(acc, costs) then
        return nil, "RET_ITEM_NOT_ENOUGH"
    end
    payCosts(acc, op, costs)
    g.buy = 1
    local awards = {awardOf(it.item_type, it.item_id, it.item_num)}
    Inv.addAwards(acc, op, awards)
    return awards
end

function ShopHandler.isFixLimitReached(acc, shopId, goodsId, addCount)
    local cfg = goodsCfg(shopId, goodsId)
    if not cfg then
        return false
    end
    local maxN = banMax(cfg)
    if not maxN or maxN <= 0 then
        return false
    end
    -- Read-only peek agar pengecekan limit tidak mengotori acc.modules.shop.fix bila pembelian batal
    local s = acc and acc.modules and acc.modules.shop
    local shopMap = s and type(s.fix) == "table" and s.fix[tostring(shopId)]
    local e = type(shopMap) == "table" and shopMap[tostring(goodsId)]
    local curN = 0
    if type(e) == "table" and e.p == ShopHandler.periodKey(acc, cfg) then
        curN = tonumber(e.n) or 0
    end
    return curN + (tonumber(addCount) or 1) > maxN
end

function ShopHandler.buy(acc, op, shopId, goodsId, n, buyType)
    local t = shopType(shopId)
    n = math.floor(tonumber(n) or 1)
    if n < 1 then
        n = 1
    end
    if n > ShopHandler.MAX_BUY_PER_CALL then
        return nil, "RET_SHOP_BUY_COUNT_EXCEED_LIMIT"
    end
    if t == ShopHandler.TYPE_FIX or t == ShopHandler.TYPE_ACTIVE then
        return buyFixed(acc, op, shopId, t, goodsId, n, buyType)
    elseif t == ShopHandler.TYPE_RANDOM or t == ShopHandler.TYPE_GLOBAL_RANDOM then
        return buyRandom(acc, op, shopId, goodsId)
    end
    return nil, "RET_SHOP_TYPE_ERROR"
end

-- -----------------------------------------------------------------------------
-- Handler C2S
-- -----------------------------------------------------------------------------
local function currentAcc(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
    end
    return acc
end

local function onGetShopInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local shopId = tonumber(msg.shop_id) or 0
    local info = ShopHandler.buildShopInfo(acc, shopId)
    if not info then
        r:reply(id, {ret = RET("RET_SHOP_TYPE_ERROR"), shop_id = shopId}, {silent = true})
        return
    end
    info.ret = MessageErrorConst.RET_OK
    r:reply(id, info)
end

local function onGetShopsInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local shops = {}
    for _, sidv in ipairs(msg.shop_ids or {}) do
        local info = ShopHandler.buildShopInfo(acc, tonumber(sidv) or 0)
        if info then
            table.insert(shops, info)
        end
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, shops = shops})
end

local function notifyDailyBuyAwards(r, acc, awards)
    if type(awards) ~= "table" then return end
    local vitBuy, sprBuy = 0, 0
    for _, a in ipairs(awards) do
        local t = tonumber(a.type) or 0
        local v = tonumber(a.value) or 0
        local sz = math.max(math.floor(tonumber(a.size) or 1), 1)
        if (t == Inv.TYPE_ITEM and v == 1) or (t == Inv.TYPE_RESOURCE and v == Inv.RES_VIT) then
            vitBuy = vitBuy + sz
        elseif (t == Inv.TYPE_ITEM and v == 2) or (t == Inv.TYPE_RESOURCE and v == Inv.RES_SPIRIT) then
            sprBuy = sprBuy + sz
        end
    end
    if vitBuy > 0 or sprBuy > 0 then
        local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
        if okPS and PS and PS.bumpAimStat then
            if vitBuy > 0 then PS.bumpAimStat(acc, "buy_vit", vitBuy, true) end
            if sprBuy > 0 then PS.bumpAimStat(acc, "buy_spirit", sprBuy, true) end
        end
        local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
        if okDE and DE and DE.notifyProgress then
            if vitBuy > 0 then pcall(DE.notifyProgress, r, acc, 70301, vitBuy) end
            if sprBuy > 0 then pcall(DE.notifyProgress, r, acc, 70302, sprBuy) end
        end
    end
end

local function onBuyShopGoods(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local shopId = tonumber(msg.shop_id) or 0
    local goodsId = tonumber(msg.goods_id) or 0
    local n = tonumber(msg.buy_count) or 1
    local op = Inv.newOp(acc)
    local awards, err = ShopHandler.buy(acc, op, shopId, goodsId, n, tonumber(msg.buy_type))
    if not awards then
        if err == "RET_SHOP_BUY_COUNT_EXCEED_LIMIT" then
            ShopHandler.pushShopInfo(r, acc, shopId)
        end
        r:reply(id, {ret = RET(err), shop_id = shopId, goods_id = goodsId})
        return
    end
    Inv.flush(r, op)
    notifyDailyBuyAwards(r, acc, awards)
    ShopHandler.pushShopInfo(r, acc, shopId)
    r:reply(id, {ret = MessageErrorConst.RET_OK, shop_id = shopId, goods_id = goodsId,
                 buy_count = math.floor(n), awards = awards})
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
end

local function onMultiBuyShopGoods(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local shopId = tonumber(msg.shop_id) or 0
    local ids = msg.goods_id or {}
    local counts = msg.buy_count or {}
    local op = Inv.newOp(acc)
    local all = {}
    local lastErr
    for i, gid in ipairs(ids) do
        local awards, err = ShopHandler.buy(acc, op, shopId, tonumber(gid) or 0, tonumber(counts[i]) or 1,
                                            tonumber(msg.buy_type))
        if awards then
            for _, a in ipairs(awards) do
                table.insert(all, a)
            end
        else
            lastErr = err
        end
    end
    if #all == 0 then
        r:reply(id, {ret = RET(lastErr or "RET_SHOP_ITEM_NO_EXIST"), shop_id = shopId})
        return
    end
    Inv.flush(r, op)
    ShopHandler.pushShopInfo(r, acc, shopId)
    r:reply(id, {ret = MessageErrorConst.RET_OK, shop_id = shopId, awards = all})
    G_OfflineDB:saveServer(acc.server_id)
end

local function onShopRefresh(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local shopId = tonumber(msg.shop_id) or 0
    local rtype = tonumber(msg.refresh_type) or 0
    local t = shopType(shopId)
    if t ~= ShopHandler.TYPE_RANDOM then
        r:reply(id, {ret = RET("RET_SHOP_TYPE_ERROR"), shop_id = shopId})
        return
    end
    local cfg = shopCfg(shopId)
    local st = ShopHandler.randomState(acc, shopId)
    local op = Inv.newOp(acc)
    if rtype == ShopHandler.REFRESH_FREE then
        if st.free_cnt <= 0 then
            r:reply(id, {ret = RET("RET_SHOP_REFRESH_FREE_ENOUGH"), shop_id = shopId})
            return
        end
        if st.free_cnt >= (cfg.free_times_max or 0) then
            st.free_time = now(acc)   -- regen dimulai saat jatah penuh mulai dipakai
        end
        st.free_cnt = st.free_cnt - 1
    elseif rtype == ShopHandler.REFRESH_TOKEN or rtype == ShopHandler.REFRESH_RESOURCE then
        local maxManual = cfg.buy_time or 0
        if maxManual > 0 and st.manual_cnt >= maxManual then
            r:reply(id, {ret = RET("RET_SHOP_REFRESH_CNT_ENOUGH"), shop_id = shopId})
            return
        end
        if rtype == ShopHandler.REFRESH_TOKEN then
            if cfg.is_cost ~= 1 then
                r:reply(id, {ret = RET("RET_SHOP_REFRESH_ITEM_ERROR"), shop_id = shopId})
                return
            end
            if Inv.getItem(acc, ShopHandler.ITEM_REFRESH_TOKEN) < 1 then
                r:reply(id, {ret = RET("RET_ITEM_NOT_ENOUGH"), shop_id = shopId})
                return
            end
            Inv.cost(acc, op, Inv.TYPE_ITEM, ShopHandler.ITEM_REFRESH_TOKEN, 1)
        else
            local costs = {}
            if (cfg.buy_type or 0) > 0 and (cfg.buy_size or 0) > 0 then
                costs = {{type = cfg.buy_type, value = cfg.buy_value, size = cfg.buy_size}}
            elseif maxManual <= 0 then
                r:reply(id, {ret = RET("RET_SHOP_REFRESH_TYPE_ERROR"), shop_id = shopId})
                return
            end
            if not canAfford(acc, costs) then
                r:reply(id, {ret = RET("RET_ITEM_NOT_ENOUGH"), shop_id = shopId})
                return
            end
            payCosts(acc, op, costs)
        end
        st.manual_cnt = st.manual_cnt + 1
    else
        r:reply(id, {ret = RET("RET_SHOP_REFRESH_TYPE_ERROR"), shop_id = shopId})
        return
    end
    st.goods = ShopHandler.generateRandomGoods(acc, shopId)
    st.born_time = now(acc)
    Inv.flush(r, op)
    ShopHandler.pushShopInfo(r, acc, shopId)
    r:reply(id, {ret = MessageErrorConst.RET_OK, shop_id = shopId})
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
end

local function onGetHotBagEnd(r, id, msg)
    r:reply(id, {ret = MessageErrorConst.RET_OK, BagEnd = {}})
end

-- PLAN FIX 18: Asisten Belanja (PopupAssistantShop: 37332 & 37320)
local function onGetMultiBuyShopGoodsInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local fixData = {}
    local s = acc.modules and acc.modules.shop
    if type(s) == "table" and type(s.fix) == "table" then
        for sidStr, goodsMap in pairs(s.fix) do
            local sidNum = tonumber(sidStr) or 0
            if sidNum > 0 and type(goodsMap) == "table" then
                for gidStr, entry in pairs(goodsMap) do
                    local gidNum = tonumber(gidStr) or 0
                    local cnt = (type(entry) == "table") and (tonumber(entry.n) or 0) or (tonumber(entry) or 0)
                    if gidNum > 0 and cnt > 0 then
                        table.insert(fixData, {shop_id = sidNum, goods_id = gidNum, buy_count = cnt})
                    end
                end
            end
        end
    end
    table.sort(fixData, function(a, b)
        if a.shop_id ~= b.shop_id then return a.shop_id < b.shop_id end
        return a.goods_id < b.goods_id
    end)
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        fix_shop_data = fixData,
        randm_shop_data = {},
        type = tonumber(msg.type) or 1,
    })
end

local function onAssistantShopBuy(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local op = Inv.newOp(acc)
    local results = {}
    local touchedShops = {}
    for _, item in ipairs(msg.buy_fix_goods or {}) do
        local shopId = tonumber(item.shop_id) or 0
        local goodsId = tonumber(item.goods_id) or 0
        local buyCnt = math.max(tonumber(item.buy_count) or 1, 1)
        local buyType = tonumber(item.buy_type)
        local awards = ShopHandler.buy(acc, op, shopId, goodsId, buyCnt, buyType)
        if awards then
            table.insert(results, {
                shop_id = shopId,
                awards = awards,
                reduce = item.reduce or {},
                goods_id = goodsId,
            })
            touchedShops[shopId] = true
        end
    end
    Inv.flush(r, op)
    for sidNum in pairs(touchedShops) do
        ShopHandler.pushShopInfo(r, acc, sidNum)
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = MessageErrorConst.RET_OK, fix_goods = results})
end

function ShopHandler.pushInitialData(r, acc)
    if MessageIDConst.ID_S2C_GetHotBagEnd then
        r:push(MessageIDConst.ID_S2C_GetHotBagEnd, {ret = MessageErrorConst.RET_OK, BagEnd = {}})
    end
    -- PLAN FIX 8: sinkronkan otomatis seluruh shop yang memiliki riwayat beli + shop Prestise (85/86/166)
    if acc and MessageIDConst.ID_S2C_GetShopInfo then
        local seen = {}
        local shopIds = {}
        local function addShop(sid)
            sid = tonumber(sid) or 0
            if sid > 0 and not seen[sid] then
                seen[sid] = true
                table.insert(shopIds, sid)
            end
        end
        local s = acc.modules and acc.modules.shop
        if s and type(s.fix) == "table" then
            for sidStr, goodsMap in pairs(s.fix) do
                if type(goodsMap) == "table" then
                    for _, entry in pairs(goodsMap) do
                        if type(entry) == "table" and (tonumber(entry.n) or 0) > 0 then
                            addShop(sidStr)
                            break
                        end
                    end
                end
            end
        end
        if G_OfflineDB and G_OfflineDB:isFantasyServer(acc.server_id) then
            addShop(85)
            addShop(86)
            addShop(166)
        end
        addShop(51)  -- Kado Hot: New Player
        addShop(52)  -- Kado Hot: Harian
        addShop(53)  -- Kado Hot: Mingguan
        addShop(66)
        addShop(161)
        addShop(162)
        table.sort(shopIds)
        for _, sid in ipairs(shopIds) do
            ShopHandler.pushShopInfo(r, acc, sid)
        end
    end
end

-- -----------------------------------------------------------------------------
function ShopHandler.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_GetShopInfo", onGetShopInfo)
    reg("ID_C2S_GetShopsInfo", onGetShopsInfo)
    reg("ID_C2S_BuyShopGoods", onBuyShopGoods)
    reg("ID_C2S_MultiBuyShopGoods", onMultiBuyShopGoods)
    reg("ID_C2S_ShopRefresh", onShopRefresh)
    reg("ID_C2S_GetHotBagEnd", onGetHotBagEnd)
    reg("ID_C2S_GetMultiBuyShopGoodsInfo", onGetMultiBuyShopGoodsInfo)
    reg("ID_C2S_AssistantShopBuy", onAssistantShopBuy)
end

return ShopHandler
