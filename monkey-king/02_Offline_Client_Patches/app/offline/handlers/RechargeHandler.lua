-- =============================================================================
-- RechargeHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_6 / Plan 17 : Top-Up offline (GameAgent:pay), Voucher grinding, FREEPAY
--
-- Alur:
--   UI asli (CommonPayMoney / PopupShopGift / ShopViewItemSingle ...) memanggil
--   G_GameAgent:pay(..., payConfig)  -> (patch OFFLINE_MODE) RechargeHandler.requestPay()
--     -> popup konfirmasi asli (PopupAlert):
--          FREEPAY  : "Mode FREEPAY Aktif! ... (Saldo Voucher ... tidak akan terpotong)"
--          GRINDING : "Konfirmasi Pembelian: Beli X seharga $Y? (Saldo Voucher: $Z)"
--     -> [Lanjut Beli] RechargeHandler.confirmPay(payConfig)
--          FREEPAY  -> gratis, voucher utuh
--          GRINDING -> voucher >= harga ? potong voucher : tip "Saldo Voucher Top-Up belum cukup"
--     -> RechargeHandler.purchase(r, acc, payConfig) :
--          * 仙玉 (res 1) = gold + gold_rebate_1 (top-up pertama tier tsb) / gold_rebate_2
--          * paket 代金券 (is_coupon = 1) -> res 36 (RES_VOUCHERS) sebesar rmb
--          * barang toko ber-harga RMB (shop_fix / shop_active, price type 99 = pay id)
--            -> isi barang + buy_count (ShopHandler) + S2C_GetShopInfo
--          * Kartu Bulanan (act_monthcard.pay_value) -> reward1 langsung + 31 hari (maks
--            `limit`), klaim harian reward2..4 lewat C2S_UseMonthlyCard
--          * VIP EXP += rmb x 10 (vip_level.vip_exp: VIP1 = 60 = 6 RMB), level VIP
--            disimpan di acc.role.vip_level (client versi ini tidak punya listener S2C_GetVip)
--          * recharge_total / today / month (RMB) -> S2C_GetUser; recharge_money (首充) &
--            month_card -> S2C_GetRecharge; S2C_OpObject; S2C_RechargeNotice (rewards ->
--            GameScene memunculkan PopupGetRewards)
--   C2S_CouponRecharge (bayar pakai 代金券 res 36, jalur PAY_TICKET asli) -> purchase tanpa
--   menyentuh Saldo Voucher Top-Up.
--   Batch 7.5 / Plan 21B: FREEPAY juga membebaskan jalur 代金券 (res 36 utuh); harga diskon skin
--   (shop_fix.price1_discount_payid) dipetakan ke barang yang sama; purchase memanggil
--   PassAndPayPackHandler.onRecharge (Universal payId Resolver / Battle Pass / Fund / paket event).
--
-- Catatan: Growth Fund / Level Gift / Daily Pack / First Recharge / Accumulate Pay
-- adalah aktivitas dengan protokol klaim sendiri (Batch 7). Pembeliannya DICATAT di
-- acc.modules.recharge (paid[payId], total_rmb, daily[day], first_time) agar handler
-- aktivitas Batch 7 tinggal membaca. Paket tsb tetap memberi 仙玉/VIP EXP di sini.
--
-- API:
--   RechargeHandler.priceUsd(payConfig)               -> harga $ (payConfig.my / 100)
--   RechargeHandler.buildConfirmText(acc, payConfig)  -> teks popup, isFreepay
--   RechargeHandler.requestPay(payConfig)             -> tampilkan popup (dipanggil GameAgent)
--   RechargeHandler.confirmPay(payConfig, r)          -> true | false, alasan
--   RechargeHandler.purchase(r, acc, payConfig, opts) -> rewards (tanpa cek voucher)
--   RechargeHandler.state(acc)                        -> acc.modules.recharge
-- =============================================================================

local RechargeHandler = {}

local Inv = require("app.offline.OfflineInventory")

RechargeHandler.RES_DIANQUAN   = 1     -- DataConst.RES_DIANQUAN (仙玉, hasil top-up)
RechargeHandler.RES_VOUCHERS   = 36    -- DataConst.RES_VOUCHERS (代金券)
RechargeHandler.PRICE_RMB      = 99
RechargeHandler.VIP_EXP_PER_RMB = 10
RechargeHandler.TOPUP_SHOPS    = {[2] = true, [11] = true}   -- ShopConst.DIANQUAN_SHOP / GOLD_SHOP

local function log(fmt, ...)
    print("[RechargeHandler] " .. string.format(fmt, ...))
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

-- field teks config bisa error di beberapa bahasa/harness -> baca aman
local function field(cfg, key, default)
    local ok, v = pcall(function() return cfg[key] end)
    if ok and v ~= nil then
        return v
    end
    return default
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

local function today(acc)
    local d = G_OfflineDB:getServerDay(acc.server_id)
    return d > 0 and d or 1
end

function RechargeHandler.state(acc)
    local s = modOf(acc, "recharge")
    s.paid = s.paid or {}        -- ["payId"] = jumlah beli
    s.money = s.money or {}      -- ["payId"] = waktu beli pertama (首充档位)
    s.cards = s.cards or {}      -- ["cardId"] = {expire_day=, claim_day=}
    s.daily = s.daily or {}      -- {day=, rmb=}
    s.total_rmb = s.total_rmb or 0
    s.total_usd = s.total_usd or 0
    s.orders = s.orders or 0
    return s
end

-- -----------------------------------------------------------------------------
-- Harga & teks
-- -----------------------------------------------------------------------------
function RechargeHandler.priceUsd(payConfig)
    local my = tonumber(field(payConfig, "my", 0)) or 0
    return math.floor(my + 0.5) / 100
end

local function money(v)
    v = tonumber(v) or 0
    if math.abs(v - math.floor(v)) < 0.005 then
        return string.format("%d", math.floor(v + 0.5))
    end
    return string.format("%.2f", v)
end
RechargeHandler.formatMoney = money

local function payName(payConfig)
    local n = field(payConfig, "name", nil)
    if type(n) ~= "string" or n == "" then
        n = "Paket #" .. tostring(field(payConfig, "id", 0))
    end
    return n
end

function RechargeHandler.buildConfirmText(acc, payConfig)
    local db = G_OfflineDB
    local voucher = db:getVoucherBalance(acc)
    if db:isFreepay(acc) then
        return string.format("Mode FREEPAY Aktif!\nLanjut klaim paket %s secara gratis?\n"
            .. "(Saldo Voucher Top-Up Anda: $%s tidak akan terpotong)", payName(payConfig), money(voucher)), true
    end
    return string.format("Konfirmasi Pembelian:\nBeli %s seharga $%s?\n(Saldo Voucher Top-Up Anda: $%s)",
        payName(payConfig), money(RechargeHandler.priceUsd(payConfig)), money(voucher)), false
end

function RechargeHandler.notEnoughText(acc, payConfig)
    return string.format("Saldo Voucher Top-Up belum cukup ($%s / $%s). Dapatkan Voucher dari Daily "
        .. "Quest/Boss atau ketik FREEPAY_ON di Gift Code.",
        money(G_OfflineDB:getVoucherBalance(acc)), money(RechargeHandler.priceUsd(payConfig)))
end

-- -----------------------------------------------------------------------------
-- Index pay id -> sumber barang
-- -----------------------------------------------------------------------------
local cache = {}

local function shopGoodsByPay(payId)
    if not cache.shopPay then
        local idx = {}
        local activeByPay = {}
        local sf = cfgModule("shop_fix")
        if sf then
            for i = 1, sf.length() do
                local r = sf.indexOf(i)
                -- shop 2 (充值商店) & 11 (元宝充值) = daftar tier top-up 仙玉 (barangnya hanya ikon)
                if r.price1_type == RechargeHandler.PRICE_RMB and not RechargeHandler.TOPUP_SHOPS[r.shop_id] then
                    -- Batch 7.5 / Plan 21B: harga normal (price1_value) DAN harga diskon skin
                    -- (price1_discount_payid, PopupSkinSaled saat masa diskon) -> barang yang sama
                    local disc = tonumber(field(r, "price1_discount_payid", 0)) or 0
                    for _, pid in ipairs({r.price1_value, disc}) do
                        if pid and pid > 0 then
                            local e = idx[pid]
                            -- utamakan barang toko tetap yang aktif (is_true = 1)
                            if not e or (e.active ~= true and r.is_true == 1) then
                                idx[pid] = {shop_id = r.shop_id, goods_id = r.id, active = r.is_true == 1,
                                            discount = pid == disc, kind = "shop_fix", cfg = r}
                            end
                        end
                    end
                end
            end
        end
        local sa = cfgModule("shop_active")
        if sa then
            for i = 1, sa.length() do
                local r = sa.indexOf(i)
                for _, k in ipairs({"or_price1", "or_price2", "and_price1", "and_price2"}) do
                    local ptype = tonumber(field(r, k .. "_type", 0)) or 0
                    local pid = tonumber(field(r, k .. "_value", 0)) or 0
                    if ptype == RechargeHandler.PRICE_RMB and pid > 0 then
                        local entry = {shop_id = r.shop_id, goods_id = r.id, active = false, kind = "shop_active", cfg = r}
                        activeByPay[pid] = activeByPay[pid] or {}
                        table.insert(activeByPay[pid], entry)
                        if not idx[pid] then
                            idx[pid] = entry
                        end
                    end
                end
            end
        end
        cache.shopPay = idx
        cache.shopActivePay = activeByPay
    end
    return cache.shopPay[payId], (cache.shopActivePay and cache.shopActivePay[payId]) or nil
end

local function expandShopItems(cfg, rawItems)
    local okIC, IC = pcall(require, "app.offline.handlers.ItemAndCollectionHandler")
    local itemMod = cfgModule("item")
    if not (okIC and IC and IC.rollDrop and itemMod) then
        return rawItems
    end
    local directUse = (tonumber(field(cfg, "direct_use", 0)) or 0) == 1
        or (tonumber(field(cfg, "direct_use_server", 0)) or 0) == 1
    local out = {}
    for _, a in ipairs(rawItems) do
        local itCfg = (a.type == Inv.TYPE_ITEM) and cfgGet(itemMod, a.value) or nil
        local itType = itCfg and (tonumber(field(itCfg, "item_type", 0)) or 0) or 0
        local itVal = itCfg and (tonumber(field(itCfg, "item_value", 0)) or 0) or 0
        local showType = itCfg and (tonumber(field(itCfg, "show_type", 0)) or 0) or 0
        if itCfg and itType == 1 and itVal > 0 and (directUse or showType == 1) then
            local drops = IC.rollDrop(itVal, a.size, IC.RANDOM_ITEMS and IC.RANDOM_ITEMS[itCfg.id] ~= nil)
            if drops and #drops > 0 then
                for _, da in ipairs(drops) do
                    table.insert(out, da)
                end
            else
                table.insert(out, a)
            end
        else
            table.insert(out, a)
        end
    end
    return (IC.merge and #out > 0) and IC.merge(out) or out
end

local function monthCardByPay(payId)
    local mod = cfgModule("act_monthcard")
    if not mod then
        return nil
    end
    for i = 1, mod.length() do
        local c = mod.indexOf(i)
        if c.pay_type == RechargeHandler.PRICE_RMB and c.pay_value == payId then
            return c
        end
    end
    return nil
end

local function monthCardById(id)
    return cfgGet(cfgModule("act_monthcard"), id)
end

-- -----------------------------------------------------------------------------
-- VIP
-- -----------------------------------------------------------------------------
-- total EXP -> level & sisa EXP level (vip_level.vip_exp = EXP untuk naik dari level tsb)
function RechargeHandler.vipFromExp(totalExp)
    local mod = cfgModule("vip_level")
    local lv, rest = 0, totalExp
    if not mod then
        return 0, totalExp
    end
    local rows = {}
    for i = 1, mod.length() do
        table.insert(rows, mod.indexOf(i))
    end
    table.sort(rows, function(a, b) return a.vip_level < b.vip_level end)
    for _, row in ipairs(rows) do
        local need = row.vip_exp or 0
        if need <= 0 or rest < need then
            lv = row.vip_level
            break
        end
        rest = rest - need
        lv = row.vip_level + 1
    end
    return lv, rest
end

function RechargeHandler.addVipExp(acc, exp)
    local role = acc.role
    role.vip_exp = (role.vip_exp or 0) + exp
    role.vip_level = RechargeHandler.vipFromExp(role.vip_exp)
    return role.vip_level
end

-- -----------------------------------------------------------------------------
-- Kartu Bulanan
-- -----------------------------------------------------------------------------
local function cardRemain(acc, card)
    if not card or not card.expire_day then
        return 0
    end
    return math.max(card.expire_day - today(acc) + 1, 0)
end

function RechargeHandler.buildMonthCards(acc)
    local s = RechargeHandler.state(acc)
    local list = {}
    local ids = {}
    for id in pairs(s.cards) do
        table.insert(ids, tonumber(id))
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local c = s.cards[tostring(id)]
        local remain = cardRemain(acc, c)
        if remain > 0 then
            table.insert(list, {id = id, expire_days = remain, using_state = c.claim_day ~= today(acc)})
        end
    end
    return list
end

function RechargeHandler.buildRechargeMoney(acc)
    local s = RechargeHandler.state(acc)
    local list = {}
    for pid, t in pairs(s.money) do
        table.insert(list, {Key = tonumber(pid), Value = tonumber(t) or 0})
    end
    table.sort(list, function(a, b) return a.Key < b.Key end)
    return list
end

function RechargeHandler.pushRecharge(r, acc)
    r:push(MessageIDConst.ID_S2C_GetRecharge, {ret = MessageErrorConst.RET_OK,
        month_card = RechargeHandler.buildMonthCards(acc), recharge_money = RechargeHandler.buildRechargeMoney(acc)})
end

local function cardAwards(cfg, from, to)
    local awards = {}
    for i = from, to do
        local t = cfg["reward" .. i .. "_type"] or 0
        local v = (i == 1) and cfg.reward1_value or cfg["reward" .. i .. "_type_value"]
        local s = cfg["reward" .. i .. "_size"] or 0
        if t > 0 and (v or 0) > 0 and s > 0 then
            table.insert(awards, {type = t, value = v, size = s})
        end
    end
    return awards
end

-- -----------------------------------------------------------------------------
-- Inti pembelian (dipanggil setelah pembayaran sah)
-- opts.shop_id / opts.goods_id : paksa barang toko tertentu
-- -----------------------------------------------------------------------------
local function pushUser(r, acc)
    local okL, LH = pcall(require, "app.offline.handlers.LoginHandler")
    if okL and LH.buildUser then
        r:push(MessageIDConst.ID_S2C_GetUser, {user = LH.buildUser(acc)})
    end
end

function RechargeHandler.purchase(r, acc, payConfig, opts)
    opts = opts or {}
    local s = RechargeHandler.state(acc)
    local payId = tonumber(field(payConfig, "id", 0)) or 0
    -- PLAN FIX 25 (Bug 7D): guard defensif Busana Indah Hongmeng (batas 1x seumur hidup)
    if payId >= 18327 and payId <= 18330 and acc.role and (tonumber(acc.role.gacha_skin_gift) or 0) >= 1 then
        if r and MessageIDConst.ID_S2C_GachaSkinGiftNotify then
            r:push(MessageIDConst.ID_S2C_GachaSkinGiftNotify, {gacha_skin_gift = 1, is_have_skin = 1, rewards = {}})
        end
        if r then
            pushUser(r, acc)
        end
        return {}, 0
    end
    local rmb = tonumber(field(payConfig, "rmb", 0)) or 0
    local t = now(acc)
    local op = Inv.newOp(acc)
    local rewards = {}
    local first = s.money[tostring(payId)] == nil

    -- 1) 仙玉 dasar + bonus top-up pertama / normal
    local gold = (tonumber(field(payConfig, "gold", 0)) or 0)
        + (first and (tonumber(field(payConfig, "gold_rebate_1", 0)) or 0)
                  or (tonumber(field(payConfig, "gold_rebate_2", 0)) or 0))
    if gold > 0 then
        Inv.add(acc, op, Inv.TYPE_RESOURCE, RechargeHandler.RES_DIANQUAN, gold)
    end
    -- 2) paket 代金券
    if tonumber(field(payConfig, "is_coupon", 0)) == 1 and rmb > 0 then
        local a = {type = Inv.TYPE_RESOURCE, value = RechargeHandler.RES_VOUCHERS, size = rmb}
        Inv.addAwards(acc, op, {a})
        table.insert(rewards, a)
    end

    -- 3) barang toko ber-harga RMB
    local shopInfo, activeEntries = nil, nil
    if opts.shop_id and opts.goods_id then
        shopInfo = {shop_id = opts.shop_id, goods_id = opts.goods_id}
    else
        shopInfo, activeEntries = shopGoodsByPay(payId)
    end
    -- PLAN FIX 22: jangan biarkan barang shop_fix non-aktif (is_true == 0) menabrak/memblokir paket event PassAndPayPackHandler
    if shopInfo and shopInfo.kind == "shop_fix" and shopInfo.active == false and (not activeEntries or #activeEntries == 0) then
        local okPChk, PPChk = pcall(require, "app.offline.handlers.PassAndPayPackHandler")
        if okPChk and type(PPChk) == "table" and PPChk.hasPayId and PPChk.hasPayId(payId) then
            shopInfo = nil
        end
    end
    local SH = nil
    local extraActiveShops = {}
    if shopInfo then
        local okS, mod = pcall(require, "app.offline.handlers.ShopHandler")
        SH = okS and mod or nil
        local cfg = shopInfo.cfg or cfgGet(cfgModule("shop_fix"), shopInfo.goods_id)
        if not cfg or cfg.shop_id ~= shopInfo.shop_id then
            cfg = cfgGet(cfgModule("shop_active"), shopInfo.goods_id)
        end
        if cfg then
            local rawItems = {}
            if (cfg.type or 0) > 0 and (cfg.size or 0) > 0 then
                table.insert(rawItems, {type = cfg.type, value = cfg.value, size = cfg.size})
            end
            -- type2 hanya ada di shop_active (metatable config assert pada key asing)
            local t2, s2 = field(cfg, "type2", 0) or 0, field(cfg, "size2", 0) or 0
            if t2 > 0 and s2 > 0 then
                table.insert(rawItems, {type = t2, value = field(cfg, "value2", 0), size = s2})
            end
            -- Untuk daily_pkg (shop 133), simpan juga item paket mentah agar kompatibel dengan Daily Pkg check
            if shopInfo.shop_id == 133 then
                Inv.addAwards(acc, op, rawItems)
            end
            local items = (shopInfo.shop_id == 133) and {} or expandShopItems(cfg, rawItems)
            Inv.addAwards(acc, op, items)
            for _, a in ipairs(items) do
                table.insert(rewards, a)
            end
            if SH then
                SH.addFixBuyCount(acc, shopInfo.shop_id, shopInfo.goods_id, 1)
                if activeEntries then
                    for _, ae in ipairs(activeEntries) do
                        if ae.shop_id ~= shopInfo.shop_id or ae.goods_id ~= shopInfo.goods_id then
                            SH.addFixBuyCount(acc, ae.shop_id, ae.goods_id, 1)
                            extraActiveShops[ae.shop_id] = ae
                            -- Jika payId tertabrak dengan shop_fix non-aktif, gunakan shop_active sbg target notice
                            if shopInfo.kind == "shop_fix" then
                                shopInfo = ae
                            end
                        end
                    end
                end
            end
        end
    end

    -- 4) Kartu Bulanan
    local card = monthCardByPay(payId)
    if card then
        local c = s.cards[tostring(card.id)] or {claim_day = 0}
        local remain = cardRemain(acc, c)
        local add = card.day or 31
        if (card.limit or 0) > 0 then
            add = math.max(math.min(add, card.limit - remain), 0)
        end
        c.expire_day = today(acc) + remain + add - 1
        s.cards[tostring(card.id)] = c
        local a1 = cardAwards(card, 1, 1)
        Inv.addAwards(acc, op, a1)
        for _, a in ipairs(a1) do
            table.insert(rewards, a)
        end
    end

    -- 5) catatan, VIP & total top-up
    s.paid[tostring(payId)] = (s.paid[tostring(payId)] or 0) + 1
    if first then
        s.money[tostring(payId)] = t
    end
    s.first_time = s.first_time or t
    s.total_rmb = s.total_rmb + rmb
    s.total_usd = s.total_usd + RechargeHandler.priceUsd(payConfig)
    s.orders = s.orders + 1
    local d = today(acc)
    if s.daily.day ~= d then
        s.daily = {day = d, rmb = 0}
    end
    s.daily.rmb = s.daily.rmb + rmb
    local role = acc.role
    local mon = os.date("*t", t)
    local monKey = mon.year * 100 + mon.month
    if role.recharge_month_key ~= monKey then
        role.recharge_month_key, role.recharge_month = monKey, 0
    end
    if role.recharge_day ~= d then
        role.recharge_day, role.recharge_today = d, 0
    end
    role.recharge_total = (role.recharge_total or 0) + rmb
    role.recharge_today = (role.recharge_today or 0) + rmb
    role.recharge_month = (role.recharge_month or 0) + rmb
    RechargeHandler.addVipExp(acc, rmb * RechargeHandler.VIP_EXP_PER_RMB)

    -- 5b) Batch 7 / Plan 19: aktivitas top-up (Growth Fund, Level Gift berbayar,
    --     First Recharge / Accumulate / OpenAct / 7-Day) ikut diperbarui
    local okA, AM = pcall(require, "app.offline.handlers.ActivityAndMiniGameHandler")
    if okA and type(AM) == "table" and AM.onRecharge then
        local okH, extra = pcall(AM.onRecharge, r, acc, payConfig, op)
        if okH and type(extra) == "table" then
            for _, a in ipairs(extra) do
                table.insert(rewards, a)
            end
        elseif not okH then
            log("onRecharge aktivitas gagal: %s", tostring(extra))
        end
    end

    -- 5c) Batch 7.5 / Plan 21B: Universal payId Resolver (Battle Pass, WarOrder, Level Order,
    --     Fund tambahan, Special First Pay, Login/Level Discount, Daily Pkg, 7-Day Pro, Zero Pay,
    --     paket event berbayar 25+ tabel) -> isi paket langsung masuk / status pass terbuka
    local okP, PP = pcall(require, "app.offline.handlers.PassAndPayPackHandler")
    if okP and type(PP) == "table" and PP.onRecharge then
        local okH, extra = pcall(PP.onRecharge, r, acc, payConfig, op, {shop_info = shopInfo, card = card})
        if okH and type(extra) == "table" then
            for _, a in ipairs(extra) do
                table.insert(rewards, a)
            end
        elseif not okH then
            log("onRecharge paket/pass gagal: %s", tostring(extra))
        end
    end

    -- 6) sinkron ke client
    Inv.flush(r, op)
    pushUser(r, acc)
    RechargeHandler.pushRecharge(r, acc)
    if SH and shopInfo then
        SH.pushShopInfo(r, acc, shopInfo.shop_id)
        for sid in pairs(extraActiveShops) do
            if sid ~= shopInfo.shop_id then
                SH.pushShopInfo(r, acc, sid)
            end
        end
    end
    -- GameScene:_onEventRechargeNotice melewati PopupGetRewards bila gold > 0 dan #rewards <= 1 (kecuali skin type 33)
    if gold > 0 and #rewards == 1 and rewards[1].type ~= Inv.TYPE_HERO_SKIN
       and not (rewards[1].type == Inv.TYPE_RESOURCE and rewards[1].value == RechargeHandler.RES_DIANQUAN) then
        table.insert(rewards, {type = Inv.TYPE_RESOURCE, value = RechargeHandler.RES_DIANQUAN, size = gold})
    end
    if not opts.no_notice then
        r:push(MessageIDConst.ID_S2C_RechargeNotice, {
            ret = MessageErrorConst.RET_OK,
            uid = acc.uid,
            order_id = string.format("OFF%d%06d", acc.uid, s.orders),
            gold = gold,
            product_id = tostring(field(payConfig, "product_id", "") or ""),
            charge_time = t,
            rewards = rewards,
            shop_id = shopInfo and shopInfo.shop_id or nil,
            goods_id = shopInfo and shopInfo.goods_id or nil,
        })
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    log("top-up %s ($%s, %d RMB) uid %d -> gold %d, VIP %d", tostring(payId),
        money(RechargeHandler.priceUsd(payConfig)), rmb, acc.uid, gold, role.vip_level or 0)
    return rewards, gold
end

-- -----------------------------------------------------------------------------
-- Aktivasi Gratis Kartu Bulanan Server Prestise (PLAN FIX 8)
-- -----------------------------------------------------------------------------
function RechargeHandler.activateFreeMonthCard(r, acc, cardId)
    local s = RechargeHandler.state(acc)
    local cfg = monthCardById(cardId)
    if not cfg then
        return nil
    end
    local c = s.cards[tostring(cfg.id)] or {claim_day = 0}
    local remain = cardRemain(acc, c)
    local add = cfg.day or 31
    if (cfg.limit or 0) > 0 then
        add = math.max(math.min(add, cfg.limit - remain), 0)
    end
    c.expire_day = today(acc) + remain + add - 1
    s.cards[tostring(cfg.id)] = c
    local op = Inv.newOp(acc)
    local a1 = cardAwards(cfg, 1, 1)
    if #a1 > 0 then
        Inv.addAwards(acc, op, a1)
        Inv.flush(r, op)
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    return a1
end

local function isGachaSkinGiftPay(payId)
    payId = tonumber(payId) or 0
    if payId >= 18327 and payId <= 18330 then
        return true
    end
    local mod = cfgModule("gacha_skin_gift")
    if mod and mod.length then
        for i = 1, mod.length() do
            local row = mod.indexOf(i)
            if tonumber(field(row, "pay_id", 0)) == payId then
                return true
            end
        end
    end
    return false
end

local function checkShopPurchaseLimit(acc, payId, r)
    -- PLAN FIX 25 (Bug 7D): tolak pembelian ulang Busana Indah Hongmeng (1x seumur hidup)
    if isGachaSkinGiftPay(payId) and acc and acc.role and (tonumber(acc.role.gacha_skin_gift) or 0) >= 1 then
        if r and MessageIDConst.ID_S2C_GachaSkinGiftNotify then
            r:push(MessageIDConst.ID_S2C_GachaSkinGiftNotify, {gacha_skin_gift = 1, is_have_skin = 1, rewards = {}})
        end
        if r then
            pushUser(r, acc)
        end
        return true, nil, "Paket skin ini sudah dibeli (batas 1x seumur hidup)"
    end
    -- PLAN FIX 22: cek batas pembelian paket one-time/harian di PassAndPayPackHandler & ActivityAndMiniGameHandler
    local okP, PP = pcall(require, "app.offline.handlers.PassAndPayPackHandler")
    if okP and type(PP) == "table" and PP.isPayLimitReached and PP.isPayLimitReached(acc, payId, r) then
        return true, nil
    end
    local okA, AM = pcall(require, "app.offline.handlers.ActivityAndMiniGameHandler")
    if okA and type(AM) == "table" and AM.isPayLimitReached and AM.isPayLimitReached(acc, payId, r) then
        return true, nil
    end
    local shopInfo, activeEntries = shopGoodsByPay(payId)
    if not shopInfo then
        return false, nil
    end
    local okS, SH = pcall(require, "app.offline.handlers.ShopHandler")
    if not okS or not SH or not SH.isFixLimitReached then
        return false, nil
    end
    local targets = {}
    if activeEntries and #activeEntries > 0 then
        for _, ae in ipairs(activeEntries) do
            table.insert(targets, ae)
        end
    elseif shopInfo.kind ~= "shop_fix" or shopInfo.active ~= false then
        table.insert(targets, shopInfo)
    end
    if #targets == 0 then
        return false, nil
    end
    local blockedTarget = nil
    for _, tgt in ipairs(targets) do
        if not SH.isFixLimitReached(acc, tgt.shop_id, tgt.goods_id, 1) then
            return false, nil
        end
        blockedTarget = blockedTarget or tgt
    end
    if blockedTarget then
        if r and SH.pushShopInfo then
            SH.pushShopInfo(r, acc, blockedTarget.shop_id)
        end
        return true, blockedTarget
    end
    return false, nil
end

-- -----------------------------------------------------------------------------
-- Jalur GameAgent:pay
-- -----------------------------------------------------------------------------
function RechargeHandler.confirmPay(payConfig, r)
    r = r or G_OfflineRouter
    local db = G_OfflineDB
    local acc = db and db:getCurrentAccount()
    if not acc or not r or not payConfig then
        return false, "no_session"
    end
    local payId = tonumber(field(payConfig, "id", 0)) or 0
    if payId > 0 then
        local limitReached, _, limitMsg = checkShopPurchaseLimit(acc, payId, r)
        if limitReached then
            if G_Prompt then
                G_Prompt:showTip(limitMsg or "Batas pembelian item ini sudah habis!")
            end
            return false, "limit"
        end
    end
    local ok = db:spendVoucher(RechargeHandler.priceUsd(payConfig), acc)
    if not ok then
        if G_Prompt then
            G_Prompt:showTip(RechargeHandler.notEnoughText(acc, payConfig))
        end
        return false, "voucher"
    end
    RechargeHandler.purchase(r, acc, payConfig)
    return true
end

function RechargeHandler.requestPay(payConfig)
    local db = G_OfflineDB
    local acc = db and db:getCurrentAccount()
    if not acc or not payConfig then
        if G_Prompt then
            G_Prompt:showTip("Top-Up offline: sesi akun tidak aktif.")
        end
        return 1
    end
    local text = RechargeHandler.buildConfirmText(acc, payConfig)
    local okPopup = pcall(function()
        local PopupAlert = require("app.ui.popup.PopupAlert")
        local popup = PopupAlert.new(nil, text, function()
            RechargeHandler.confirmPay(payConfig)
        end)
        if popup.setBtnStr then
            popup:setBtnStr("Lanjut Beli", "Batal")
        end
        popup:openWithAction()
    end)
    if not okPopup then
        -- tanpa UI (mis. harness) -> langsung proses
        RechargeHandler.confirmPay(payConfig)
    end
    return 0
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

local function onGetRecharge(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, month_card = RechargeHandler.buildMonthCards(acc),
                 recharge_money = RechargeHandler.buildRechargeMoney(acc)})
end

local function onUseMonthlyCard(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local cardId = tonumber(msg.id) or 0
    local s = RechargeHandler.state(acc)
    local c = s.cards[tostring(cardId)]
    local cfg = monthCardById(cardId)
    if not cfg or cardRemain(acc, c) <= 0 or c.claim_day == today(acc) then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR, id = cardId})
        return
    end
    c.claim_day = today(acc)
    local awards = cardAwards(cfg, 2, 4)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    RechargeHandler.pushRecharge(r, acc)
    r:reply(id, {ret = MessageErrorConst.RET_OK, id = cardId, reward = awards})
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
end

-- bayar dengan 代金券 (res 36) sejumlah rmb -> tidak menyentuh Saldo Voucher Top-Up
local function onCouponRecharge(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local payId = tonumber(msg.pay_id) or 0
    local payConfig = cfgGet(cfgModule("pay"), payId)
    if not payConfig then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR, pay_id = payId})
        return
    end
    local limitReached = checkShopPurchaseLimit(acc, payId, r)
    if limitReached then
        r:reply(id, {ret = MessageErrorConst.RET_SHOP_BUY_COUNT_EXCEED_LIMIT or MessageErrorConst.RET_ERROR, pay_id = payId})
        return
    end
    local need = tonumber(field(payConfig, "rmb", 0)) or 0
    -- Batch 7.5 / Plan 21B: FREEPAY_ON -> jalur 代金券 juga gratis (res 36 tidak dipotong)
    local free = G_OfflineDB:isFreepay(acc)
    if not free and Inv.getCurrency(acc, RechargeHandler.RES_VOUCHERS) < need then
        r:reply(id, {ret = MessageErrorConst.RET_ITEM_NOT_ENOUGH or MessageErrorConst.RET_ERROR, pay_id = payId})
        return
    end
    if not free and need > 0 then
        local op = Inv.newOp(acc)
        Inv.cost(acc, op, Inv.TYPE_RESOURCE, RechargeHandler.RES_VOUCHERS, need)
        Inv.flush(r, op)
    end
    local rewards = RechargeHandler.purchase(r, acc, payConfig)
    r:reply(id, {ret = MessageErrorConst.RET_OK, pay_id = payId, reward = rewards})
end

local function onGetRechargeList(r, id, msg)
    local products = {}
    local mod = cfgModule("pay_sea")
    if mod then
        for i = 1, mod.length() do
            local p = mod.indexOf(i)
            table.insert(products, {product_id = tostring(field(p, "product_id", "")),
                                    name = tostring(field(p, "name", "")),
                                    cost_name = tostring(field(p, "cost_name", ""))})
        end
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, products = products})
end

-- C2S_RechargeTest (GM): hanya di DEV-31 / FREEPAY, cari pay id dari product_id/app_id
local function onRechargeTest(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc or not G_OfflineDB:isFreepay(acc) then
        return
    end
    local payConfig = cfgGet(cfgModule("pay"), tonumber(msg.app_id) or 0)
    if payConfig then
        RechargeHandler.purchase(r, acc, payConfig)
    end
end

function RechargeHandler.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_GetRecharge", onGetRecharge)
    reg("ID_C2S_UseMonthlyCard", onUseMonthlyCard)
    reg("ID_C2S_CouponRecharge", onCouponRecharge)
    reg("ID_C2S_GetRechargeList", onGetRechargeList)
    reg("ID_C2S_RechargeTest", onRechargeTest)
end

-- data awal saat Flush (LoginHandler.EXTRA_INIT_MODULES)
function RechargeHandler.pushInitialData(r, acc)
    RechargeHandler.pushRecharge(r, acc)
end

return RechargeHandler
