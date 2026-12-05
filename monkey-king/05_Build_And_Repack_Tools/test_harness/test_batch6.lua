-- Uji BATCH_6 (Plan 16-18): Shop, Top-Up offline (Voucher/FREEPAY), Gacha.
-- Jalankan: lua55 test_batch6.lua (HARNESS_WRITABLE = folder kosong)
dofile((arg[0]:match("^(.*)[/\\]") or ".") .. "/env.lua")

local PASS, FAIL = 0, 0
local function check(cond, label, extra)
    if cond then PASS = PASS + 1 else FAIL = FAIL + 1; print("  FAIL: " .. label .. (extra ~= nil and ("  -> " .. tostring(extra)) or "")) end
end
local function section(s) print("== " .. s) end

local captured, ALL = {}, {}
G_NetworkManager = {
    receiveOfflineBuffer = function() error("tidak diharapkan") end,
    receiveOfflineTable = function(_, id, msg, silent)
        local rec = {id = id, name = ID_NAME[id], msg = msg}
        table.insert(captured, rec)
        table.insert(ALL, {name = rec.name, msg = msg})
    end,
}
local tips = {}
G_Prompt = {showTip = function(_, s) table.insert(tips, s) end}

G_OfflineDB = require("app.offline.OfflineDB").new()
G_OfflineRouter = require("app.offline.OfflineRouter").new()
local DB = G_OfflineDB
local RET = MessageErrorConst
local Inv = require("app.offline.OfflineInventory")
local SH = require("app.offline.handlers.ShopHandler")
local RH = require("app.offline.handlers.RechargeHandler")
local GH = require("app.offline.handlers.GachaHandler")
SH.setSeed(12345)
GH.setSeed(777)

local function send(name, msg)
    captured = {}
    G_OfflineRouter:handle(MessageIDConst["ID_" .. name], msg or {})
    runScheduler()
    return captured
end
local function find(list, name)
    for _, r in ipairs(list) do if r.name == name then return r.msg end end
end
local function count(list, name)
    local n = 0
    for _, r in ipairs(list) do if r.name == name then n = n + 1 end end
    return n
end
local function makeAccount(sid, slot, camp, name)
    DB:setSelectedSlot(sid, slot)
    send("C2S_Login", {token = DB.makeLoginToken(sid, slot), sid = sid})
    send("C2S_Create", {name = "", type = camp})
    send("C2S_Flush", {})
    send("C2S_ChangeName", {name = name})
    return DB:getAccount(sid, slot)
end
local function login(sid, slot)
    DB:clearCurrentSession()
    send("C2S_Login", {token = DB.makeLoginToken(sid, slot), sid = sid})
    send("C2S_Flush", {})
    return DB:getCurrentAccount()
end
local function infoGoods(info, gid)
    for _, g in ipairs(info.fixed_shop and info.fixed_shop.goods or {}) do
        if g.goods_id == gid then return g.buy_count end
    end
    return 0
end

-- ============================================================== registrasi
section("Registrasi handler Batch 6")
for _, n in ipairs({"C2S_GetShopInfo", "C2S_GetShopsInfo", "C2S_BuyShopGoods", "C2S_MultiBuyShopGoods", "C2S_ShopRefresh",
                    "C2S_GetRecharge", "C2S_UseMonthlyCard", "C2S_CouponRecharge", "C2S_GetRechargeList",
                    "C2S_RecruitInfo", "C2S_RecruitNormal", "C2S_RecruitGoldOne", "C2S_RecruitGoldTen",
                    "C2S_GetWishList", "C2S_SetWishSlot", "C2S_DrawRewardGet"}) do
    check(G_OfflineRouter:hasHandler(MessageIDConst["ID_" .. n]), n .. " terdaftar")
end

-- cari barang uji di shop_fix
local shop_fix = require("app.config.shop_fix")
local dailyGood, growthGood, lifeGood
for i = 1, shop_fix.length() do
    local c = shop_fix.indexOf(i)
    local shopCfg = require("app.config.shop").get(c.shop_id)
    if c.is_true == 1 and shopCfg and shopCfg.shop_type == 0 and c.price1_type ~= 99 and c.price_free ~= 1
       and c.level_min <= 1 and c.level_max >= 1 and c.type == 6 then
        if not dailyGood and c.num_ban_type == 2 and c.num_ban_value >= 2 and c.price1_add == 0 and c.price2_type == 0 then dailyGood = c end
        if not growthGood and c.price1_add ~= 0 and (c.num_ban_type == 0 or c.num_ban_value >= 3) then growthGood = c end
        if not lifeGood and c.num_ban_type == 1 and c.num_ban_value == 1 and c.price2_type == 0 then lifeGood = c end
    end
end
check(dailyGood ~= nil, "ada barang harian di shop_fix", dailyGood and dailyGood.id)

-- ============================================================== Plan 16: toko tetap
section("Plan 16: Toko Tetap - beli & kuota harian")
local a1 = makeAccount(1, 1, 1, "Budi")
local out = send("C2S_GetShopInfo", {shop_id = dailyGood.shop_id})
local si = find(out, "S2C_GetShopInfo")
check(si and si.ret == RET.RET_OK and si.fixed_shop ~= nil, "GetShopInfo toko tetap OK")
check(infoGoods(si, dailyGood.id) == 0, "buy_count awal 0")
-- dana cukup
Inv.add(a1, nil, dailyGood.price1_type, dailyGood.price1_value, dailyGood.price1_size * 100)
local before = Inv.getAmount(a1, dailyGood.price1_type, dailyGood.price1_value)
local itemBefore = Inv.getAmount(a1, dailyGood.type, dailyGood.value)
out = send("C2S_BuyShopGoods", {shop_id = dailyGood.shop_id, goods_id = dailyGood.id, buy_count = 1})
local buy = find(out, "S2C_BuyShopGoods")
check(buy and buy.ret == RET.RET_OK and #buy.awards == 1, "BuyShopGoods OK + awards", buy and buy.ret)
check(Inv.getAmount(a1, dailyGood.price1_type, dailyGood.price1_value) == before - dailyGood.price1_size, "harga terpotong")
check(Inv.getAmount(a1, dailyGood.type, dailyGood.value) == itemBefore + dailyGood.size, "barang bertambah")
check(find(out, "S2C_OpObject") ~= nil, "OpObject dikirim")
si = find(out, "S2C_GetShopInfo")
check(si and infoGoods(si, dailyGood.id) == 1, "S2C_GetShopInfo push buy_count = 1")
local left = dailyGood.num_ban_value - 1
out = send("C2S_BuyShopGoods", {shop_id = dailyGood.shop_id, goods_id = dailyGood.id, buy_count = left})
check(find(out, "S2C_BuyShopGoods").ret == RET.RET_OK, "beli sisa kuota")
out = send("C2S_BuyShopGoods", {shop_id = dailyGood.shop_id, goods_id = dailyGood.id, buy_count = 1})
check(find(out, "S2C_BuyShopGoods").ret == RET.RET_SHOP_BUY_COUNT_EXCEED_LIMIT, "melebihi kuota harian ditolak")
out = send("C2S_BuyShopGoods", {shop_id = dailyGood.shop_id, goods_id = 999999, buy_count = 1})
check(find(out, "S2C_BuyShopGoods").ret ~= RET.RET_OK, "barang tidak ada ditolak")

section("Plan 16: NEXTDAY -> kuota harian reset ke 0")
DB:advanceServerDay(1, 1)
a1 = login(1, 1)
out = send("C2S_GetShopInfo", {shop_id = dailyGood.shop_id})
check(infoGoods(find(out, "S2C_GetShopInfo"), dailyGood.id) == 0, "kuota harian kembali 0")
out = send("C2S_BuyShopGoods", {shop_id = dailyGood.shop_id, goods_id = dailyGood.id, buy_count = 1})
check(find(out, "S2C_BuyShopGoods").ret == RET.RET_OK, "bisa beli lagi di hari baru")

if lifeGood then
    section("Plan 16: batas seumur hidup tidak reset")
    Inv.add(a1, nil, lifeGood.price1_type, lifeGood.price1_value, lifeGood.price1_size * 3)
    out = send("C2S_BuyShopGoods", {shop_id = lifeGood.shop_id, goods_id = lifeGood.id, buy_count = 1})
    check(find(out, "S2C_BuyShopGoods").ret == RET.RET_OK, "beli barang seumur hidup")
    DB:advanceServerDay(1, 1)
    a1 = login(1, 1)
    out = send("C2S_BuyShopGoods", {shop_id = lifeGood.shop_id, goods_id = lifeGood.id, buy_count = 1})
    check(find(out, "S2C_BuyShopGoods").ret == RET.RET_SHOP_BUY_COUNT_EXCEED_LIMIT, "seumur hidup tetap habis setelah NEXTDAY")
end

if growthGood then
    section("Plan 16: harga bertingkat (price1_add)")
    local p1 = SH.growthPrice(growthGood.price1_add, 0, 1)
    local p2 = SH.growthPrice(growthGood.price1_add, 1, 1)
    local p12 = SH.growthPrice(growthGood.price1_add, 0, 2)
    check(p12 == p1 + p2, "total 2 = harga ke-1 + ke-2", p1 .. "+" .. p2 .. "=" .. p12)
    Inv.add(a1, nil, growthGood.price1_type, growthGood.price1_value, p12 + 10)
    local b0 = Inv.getAmount(a1, growthGood.price1_type, growthGood.price1_value)
    out = send("C2S_BuyShopGoods", {shop_id = growthGood.shop_id, goods_id = growthGood.id, buy_count = 2})
    check(find(out, "S2C_BuyShopGoods").ret == RET.RET_OK, "beli 2 barang harga bertingkat")
    check(b0 - Inv.getAmount(a1, growthGood.price1_type, growthGood.price1_value) == p12, "dipotong harga bertingkat")
end

check(SH.growthPrice(1, 0, 3) == 100 and SH.growthPrice(1, 7, 3) == 150, "price.lua bertingkat (id 1: 0,50,50.. & kapasitas terakhir)",
      SH.growthPrice(1, 7, 3))

section("Plan 16: barang RMB ditolak di BuyShopGoods (jalur GameAgent:pay)")
local rmbGood
for i = 1, shop_fix.length() do
    local c = shop_fix.indexOf(i)
    if c.is_true == 1 and c.price1_type == 99 and c.shop_id == 1 then rmbGood = c; break end
end
if rmbGood then
    out = send("C2S_BuyShopGoods", {shop_id = rmbGood.shop_id, goods_id = rmbGood.id, buy_count = 1})
    check(find(out, "S2C_BuyShopGoods").ret ~= RET.RET_OK, "barang RMB tidak bisa dibeli dengan BuyShopGoods")
end

section("Plan 16: GetShopsInfo & MultiBuy")
out = send("C2S_GetShopsInfo", {shop_ids = {1, 3, 5, 10}})
local ms = find(out, "S2C_GetShopsInfo")
check(ms and ms.ret == RET.RET_OK and #ms.shops == 4, "GetShopsInfo 4 toko", ms and #ms.shops)

-- ============================================================== Plan 16: toko acak
section("Plan 16: Toko Acak (shop 10) - slot, refresh gratis/token/resource")
out = send("C2S_GetShopInfo", {shop_id = 10})
si = find(out, "S2C_GetShopInfo")
local rs = si and si.random_shop
check(rs and #rs.goods == 6, "6 slot barang acak (cell_1..cell_6)", rs and #rs.goods)
check(rs and rs.free_cnt == 10 and rs.today_manual_count == 0, "free_cnt penuh 10, manual 0", rs and rs.free_cnt)
local ids1 = {}
for _, g in ipairs(rs.goods) do ids1[#ids1 + 1] = g.goods_id; check(g.goods_no >= 1 and g.goods_no <= 6, "goods_no valid") end
-- beli satu slot
local g1 = rs.goods[1]
local itemCfg = require("app.config.shop_random_items").get(g1.goods_id)
Inv.add(a1, nil, itemCfg.type1, itemCfg.value1, itemCfg.size1 * 2)
out = send("C2S_BuyShopGoods", {shop_id = 10, goods_id = g1.goods_no, buy_count = 1})
check(find(out, "S2C_BuyShopGoods").ret == RET.RET_OK, "beli barang toko acak (goods_id = goods_no)")
local rs2 = find(out, "S2C_GetShopInfo").random_shop
check(rs2.goods[1].buy_count == 1, "slot ditandai terbeli")
out = send("C2S_BuyShopGoods", {shop_id = 10, goods_id = g1.goods_no, buy_count = 1})
check(find(out, "S2C_BuyShopGoods").ret == RET.RET_SHOP_BUY_COUNT_EXCEED_LIMIT, "slot acak hanya 1x per refresh")
-- refresh gratis
out = send("C2S_ShopRefresh", {shop_id = 10, refresh_type = 1})
check(find(out, "S2C_ShopRefresh").ret == RET.RET_OK, "refresh gratis OK")
local rs3 = find(out, "S2C_GetShopInfo").random_shop
check(rs3.free_cnt == 9, "free_cnt berkurang", rs3.free_cnt)
check(rs3.goods[1].buy_count == 0, "barang baru setelah refresh")
-- refresh token
out = send("C2S_ShopRefresh", {shop_id = 10, refresh_type = 2})
check(find(out, "S2C_ShopRefresh").ret ~= RET.RET_OK, "refresh token tanpa token ditolak")
Inv.add(a1, nil, Inv.TYPE_ITEM, SH.ITEM_REFRESH_TOKEN, 2)
out = send("C2S_ShopRefresh", {shop_id = 10, refresh_type = 2})
check(find(out, "S2C_ShopRefresh").ret == RET.RET_OK and Inv.getItem(a1, SH.ITEM_REFRESH_TOKEN) == 1, "refresh pakai Refresh Token")
-- refresh resource (元宝 res 2 x20)
local shop10 = require("app.config.shop").get(10)
Inv.add(a1, nil, shop10.buy_type, shop10.buy_value, shop10.buy_size)
local res0 = Inv.getAmount(a1, shop10.buy_type, shop10.buy_value)
out = send("C2S_ShopRefresh", {shop_id = 10, refresh_type = 3})
check(find(out, "S2C_ShopRefresh").ret == RET.RET_OK, "refresh pakai resource")
check(res0 - Inv.getAmount(a1, shop10.buy_type, shop10.buy_value) == shop10.buy_size, "biaya refresh resource terpotong")
check(find(out, "S2C_GetShopInfo").random_shop.today_manual_count == 2, "today_manual_count = 2")
-- regen free count
local st = SH.randomState(a1, 10)
st.free_cnt = 0
st.free_time = DB:getServerTime(1) - shop10.free_times_time * 2 - 5
st = SH.randomState(a1, 10)
check(st.free_cnt == 2, "free refresh pulih +1 tiap free_times_time", st.free_cnt)
-- auto-refresh hari baru
st.goods[2].buy = 1
DB:advanceServerDay(1, 1)
a1 = login(1, 1)
out = send("C2S_GetShopInfo", {shop_id = 10})
local rs4 = find(out, "S2C_GetShopInfo").random_shop
local allZero = true
for _, g in ipairs(rs4.goods) do if g.buy_count ~= 0 then allZero = false end end
check(allZero and rs4.today_manual_count == 0, "Auto-Refresh hari baru: barang baru & manual reset")

-- ============================================================== Plan 17: top-up
section("Plan 17: popup konfirmasi & voucher (FREEPAY_OFF)")
local pay = require("app.config.pay")
local pc = pay.get(10002)   -- 30 RMB, my = 499 ($4.99)
check(pc ~= nil and RH.priceUsd(pc) == 4.99, "harga $ dari payConfig.my", pc and RH.priceUsd(pc))
local text, isFree = RH.buildConfirmText(a1, pc)
check(not isFree and text:find("Konfirmasi Pembelian") and text:find("%$4%.99") and text:find("Saldo Voucher Top%-Up Anda: %$0"),
      "teks konfirmasi grinding", text)
tips = {}
local ok, why = RH.confirmPay(pc)
check(ok == false and why == "voucher", "voucher kosong -> ditolak")
check(#tips == 1 and tips[1]:find("belum cukup") and tips[1]:find("FREEPAY_ON"), "tip saldo voucher belum cukup", tips[1])
DB:addVoucher(10, a1)
captured = {}
local jade0 = Inv.getCurrency(a1, 1)
ok = RH.confirmPay(pc)
runScheduler()
check(ok == true, "voucher cukup -> beli")
check(math.abs(DB:getVoucherBalance(a1) - 5.01) < 0.001, "voucher terpotong $4.99", DB:getVoucherBalance(a1))
local gain = Inv.getCurrency(a1, 1) - jade0
check(gain == pc.gold + pc.gold_rebate_1, "仙玉 + bonus top-up pertama", gain)
local notice = find(captured, "S2C_RechargeNotice")
check(notice and notice.ret == RET.RET_OK and notice.gold == gain, "S2C_RechargeNotice dikirim")
local gr = find(captured, "S2C_GetRecharge")
check(gr and #gr.recharge_money == 1 and gr.recharge_money[1].Key == 10002, "recharge_money (首充) tercatat")
local gu = find(captured, "S2C_GetUser")
check(gu and gu.user.recharge_total == 30, "recharge_total +30 RMB", gu and gu.user.recharge_total)
check(a1.role.vip_exp == 300 and a1.role.vip_level == 2, "VIP EXP 300 -> VIP 2", a1.role.vip_level)
-- pembelian kedua: bonus normal (gold_rebate_2)
DB:addVoucher(10, a1)
jade0 = Inv.getCurrency(a1, 1)
RH.confirmPay(pc); runScheduler()
check(Inv.getCurrency(a1, 1) - jade0 == pc.gold + pc.gold_rebate_2, "top-up kedua tanpa bonus pertama")

section("Plan 17: FREEPAY_ON -> gratis, voucher utuh")
DB:setFreepay(true, a1)
local v0 = DB:getVoucherBalance(a1)
text, isFree = RH.buildConfirmText(a1, pc)
check(isFree and text:find("Mode FREEPAY Aktif") and text:find("tidak akan terpotong"), "teks FREEPAY", text)
ok = RH.confirmPay(pc); runScheduler()
check(ok and DB:getVoucherBalance(a1) == v0, "FREEPAY: voucher tidak terpotong")
DB:setFreepay(false, a1)

section("Plan 17: barang toko RMB & Kartu Bulanan")
if rmbGood then
    captured = {}
    local rmbPay = pay.get(rmbGood.price1_value)
    DB:setFreepay(true, a1)
    local itemB = Inv.getAmount(a1, rmbGood.type, rmbGood.value)
    RH.confirmPay(rmbPay); runScheduler()
    check(Inv.getAmount(a1, rmbGood.type, rmbGood.value) == itemB + rmbGood.size, "isi paket toko RMB diberikan", rmbGood.id)
    local nt = find(captured, "S2C_RechargeNotice")
    check(nt and nt.shop_id == rmbGood.shop_id and nt.goods_id == rmbGood.id and #nt.rewards >= 1, "notice membawa shop_id/goods_id + rewards")
    check(SH.getFixBuyCount(a1, rmbGood.shop_id, rmbGood.id) == 1, "buy_count barang RMB naik")
    check(find(captured, "S2C_GetShopInfo") ~= nil, "S2C_GetShopInfo push setelah beli RMB")
end
local mc = require("app.config.act_monthcard").indexOf(1)
captured = {}
local r2Before = Inv.getAmount(a1, mc.reward1_type, mc.reward1_value)
RH.confirmPay(pay.get(mc.pay_value)); runScheduler()
gr = find(captured, "S2C_GetRecharge")
check(gr and #gr.month_card == 1 and gr.month_card[1].expire_days == mc.day and gr.month_card[1].using_state == true,
      "Kartu Bulanan aktif 31 hari & bisa diklaim", gr and gr.month_card[1] and gr.month_card[1].expire_days)
check(Inv.getAmount(a1, mc.reward1_type, mc.reward1_value) >= r2Before + mc.reward1_size, "reward1 kartu langsung")
out = send("C2S_UseMonthlyCard", {id = mc.id})
local um = find(out, "S2C_UseMonthlyCard")
check(um and um.ret == RET.RET_OK and #um.reward >= 1, "klaim harian kartu bulanan")
out = send("C2S_UseMonthlyCard", {id = mc.id})
check(find(out, "S2C_UseMonthlyCard").ret ~= RET.RET_OK, "klaim kartu 2x sehari ditolak")
DB:advanceServerDay(1, 1)
a1 = login(1, 1)
out = send("C2S_GetRecharge", {})
gr = find(out, "S2C_GetRecharge")
check(gr.month_card[1].expire_days == mc.day - 1 and gr.month_card[1].using_state == true, "hari baru: sisa hari -1, bisa klaim lagi")
DB:setFreepay(false, a1)

section("Plan 17: Coupon (代金券 res 36) & DEV-31")
local cp = pay.get(10001)
Inv.add(a1, nil, 5, 36, cp.rmb)
local vb = DB:getVoucherBalance(a1)
out = send("C2S_CouponRecharge", {pay_id = 10001})
local cr = find(out, "S2C_CouponRecharge")
check(cr and cr.ret == RET.RET_OK and Inv.getCurrency(a1, 36) == 0, "CouponRecharge memotong 代金券")
check(DB:getVoucherBalance(a1) == vb, "CouponRecharge tidak menyentuh Saldo Voucher Top-Up")
out = send("C2S_CouponRecharge", {pay_id = 10001})
check(find(out, "S2C_CouponRecharge").ret ~= RET.RET_OK, "代金券 kurang ditolak")
local dev = makeAccount(31, 1, 2, "Dev")
check(DB:isFreepay(dev), "DEV-31 FREEPAY permanen")
check(select(2, RH.buildConfirmText(dev, pc)) == true, "DEV-31 memakai teks FREEPAY")
check(RH.vipFromExp(0) == 0 and RH.vipFromExp(60) == 1 and RH.vipFromExp(59) == 0, "tabel VIP level")

-- ============================================================== Plan 18: gacha
section("Plan 18: kolam & katalog koleksi")
a1 = login(1, 1)
local cat = GH.collectionCatalog()
check(cat.total > 100 and #cat.missing == 0, "100% hero type 2 masuk kolam (Recruit/Wish/Banner Emas)", cat.total .. " miss " .. #cat.missing)
check(cat.golden >= 10 and cat.wish >= 20, "hero emas & hero wish tersedia", cat.golden .. "/" .. cat.wish)
local p = GH.pools()
check(#p.byColor[3] > 0 and #p.byColor[4] > 0 and #p.byColor[5] > 0 and #p.byColor[6] > 0, "kolam biru/ungu/oranye/merah")

section("Plan 18: RecruitInfo & Recruit biasa")
out = send("C2S_RecruitInfo", {})
local ri = find(out, "S2C_RecruitInfo")
check(ri and ri.ret == RET.RET_OK and #ri.recruit_infos == 2, "RecruitInfo 2 tipe")
out = send("C2S_RecruitNormal", {recruit_type = 2, recruit_times = 1})
check(find(out, "S2C_RecruitNormal").ret ~= RET.RET_OK, "tanpa 招募令 ditolak")
Inv.add(a1, nil, Inv.TYPE_ITEM, 6, 11)
local heroCount = 0
local ownedBaseBefore = {}
for _, h in pairs(a1.modules.heroes.list) do heroCount = heroCount + 1; ownedBaseBefore[h.base_id] = true end
local fragTotalBefore = 0
for _, n in pairs(a1.modules.fragments or {}) do fragTotalBefore = fragTotalBefore + (tonumber(n) or 0) end
out = send("C2S_RecruitNormal", {recruit_type = 2, recruit_times = 10})
local rn = find(out, "S2C_RecruitNormal")
check(rn and rn.ret == RET.RET_OK and #rn.awards == 10, "Recruit biasa 10x", rn and rn.ret)
check(rn.recruit_info and rn.recruit_info.recruit_infos[1].daily_cnt == 10, "recruit_info ikut dikirim")
check(Inv.getItem(a1, 6) == 1, "10 招募令 terpakai")
local heroCount2 = 0
for _ in pairs(a1.modules.heroes.list) do heroCount2 = heroCount2 + 1 end
local expectedNew, expectedFragGain = 0, 0
for _, a in ipairs(rn.awards or {}) do
    if ownedBaseBefore[a.value] then
        local finfo = Inv.heroFragmentInfo(a.value)
        expectedFragGain = expectedFragGain + (finfo.fragment_num or 0)
    else
        ownedBaseBefore[a.value] = true
        expectedNew = expectedNew + 1
    end
end
local fragTotalAfter = 0
for _, n in pairs(a1.modules.fragments or {}) do fragTotalAfter = fragTotalAfter + (tonumber(n) or 0) end
check(heroCount2 == heroCount + expectedNew and fragTotalAfter == fragTotalBefore + expectedFragGain,
    "10 tarikan masuk akun (baru -> hero, duplikat -> fragmen)",
    string.format("heroes %d->%d (exp +%d) frags %d->%d (exp +%d)", heroCount, heroCount2, expectedNew, fragTotalBefore, fragTotalAfter, expectedFragGain))
check(find(out, "S2C_OpObject") and (find(out, "S2C_OpObject").hero or find(out, "S2C_OpObject").fragment), "OpObject hero/fragment insert")

section("Plan 18: Recruit lanjutan + autobuys + pity")
local g = GH.state(a1)
Inv.add(a1, nil, Inv.TYPE_ITEM, 7, 10)
out = send("C2S_RecruitGoldTen", {recruit_type = 2})
local rg = find(out, "S2C_RecruitGoldTen")
check(rg and rg.ret == RET.RET_OK and #rg.awards == 10, "Recruit lanjutan 10x")
check(g.draw_exp == 100, "EXP kolam +10/tarikan", g.draw_exp)
-- autobuys: beli 招贤令 dari toko (goods 3101) lalu tarik
local tokenGood = shop_fix.get(3101)
check(tokenGood ~= nil and tokenGood.price1_type ~= 99, "goods 3101 (招贤令) ada di shop_fix")
if tokenGood and tokenGood.price1_type ~= 99 then
    Inv.add(a1, nil, tokenGood.price1_type, tokenGood.price1_value, (tokenGood.price1_size > 0 and tokenGood.price1_size or 1000) * 5)
    out = send("C2S_RecruitGoldOne", {recruit_type = 2, autobuys = {{shop_id = tokenGood.shop_id, good_id = 3101, count = 1}}})
    check(find(out, "S2C_RecruitGoldOne").ret == RET.RET_OK, "autobuys membeli token lalu recruit")
end
-- pity oranye
local ts = g.types["2"]
ts.orange_hit = GH.ORANGE_PITY - 1
ts.red_hit = 0
local id5, c5 = GH.drawOne(a1, 2)
check(c5 >= 5, "pity oranye pada tarikan ke-" .. tostring(GH.ORANGE_PITY), c5)
-- pity merah
ts.red_hit = GH.redPity(g.draw_level) - 1
local id6, c6 = GH.drawOne(a1, 2)
check(c6 == 6 and ts.red_hit == 0, "pity merah draw_lucky", c6)
check(GH.redPity(1) == 150 and GH.redPity(15) == 75, "draw_lucky per level kolam (PLAN 21: 150->75)", GH.redPity(1) .. "/" .. GH.redPity(15))

section("Plan 18: rate multiplier RATE_5X")
local r1 = GH.colorRates(2, 1)
DB:setSetting("gacha_rate_mult", 5)
local r5 = GH.colorRates(2, 1)
check(r5[6] == r1[6] * 5 and r5[5] == r1[5] * 5, "RATE_5X melipatkan oranye & merah", r1[6] .. "->" .. r5[6])
check(r5[3] < r1[3], "biru berkurang")
DB:setSetting("gacha_rate_mult", 1)

section("Plan 18: Wish List")
local orangeWish, redWish
for id, c in pairs(p.wish) do
    if c == 5 and (not orangeWish or id < orangeWish) then orangeWish = id end
    if c == 6 and (not redWish or id < redWish) then redWish = id end
end
out = send("C2S_SetWishSlot", {wishSlot = {{Key = 1, Value = redWish}}})
check(find(out, "S2C_SetWishSlot").ret ~= RET.RET_OK, "hero merah di slot oranye ditolak")
out = send("C2S_SetWishSlot", {wishSlot = {{Key = 1, Value = orangeWish}, {Key = 3, Value = redWish}}})
local sw = find(out, "S2C_SetWishSlot")
check(sw and sw.ret == RET.RET_OK and #sw.wishSlot == 2, "SetWishSlot OK")
local wl = find(out, "S2C_GetWishList")
check(wl and wl.wishSlots[1].hero_id == orangeWish and wl.wishSlots[3].hero_id == redWish and wl.wishSlots[3].weight == 60000,
      "GetWishList push (slot 3 weight 60000)")
-- paksa merah sampai wish: kegagalan pertama -> "Will Be" 100000
local gotWish = false
for _ = 1, 6 do
    ts.red_hit = GH.redPity(g.draw_level) - 1
    local hid, col, isW = GH.drawOne(a1, 2)
    if isW then gotWish = (hid == redWish); break end
    check(g.wish.red_willbe == true, "merah non-wish -> merah berikutnya dijamin wish")
end
check(gotWish, "hero merah wish didapat (maks 2 merah)")
out = send("C2S_GetWishList", {})
wl = find(out, "S2C_GetWishList")
check(wl.wishSlots[3].is_finish == true, "slot wish merah is_finish")
out = send("C2S_SetWishSlot", {wishSlot = {{Key = 3, Value = 0}}})
check(find(out, "S2C_SetWishSlot").ret ~= RET.RET_OK, "slot finish tidak bisa diganti")

section("Plan 18: RollNotice hero merah & DrawRewardGet")
ts.red_hit = GH.redPity(g.draw_level) - 2
Inv.add(a1, nil, Inv.TYPE_ITEM, 7, 10)
out = send("C2S_RecruitGoldTen", {recruit_type = 2})
check(count(out, "S2C_RollNotice") >= 1, "hero merah -> S2C_RollNotice")
local rn1 = find(out, "S2C_RollNotice")
check(rn1 and (rn1.notice_id == 32 or rn1.notice_id == 31 or rn1.notice_id == 33) and rn1.send_id == a1.uid, "notice paomadeng 31/32/33 dari User")
ts.total = math.max(ts.total, 40)
out = send("C2S_DrawRewardGet", {times = 40})
local dr = find(out, "S2C_DrawRewardGet")
check(dr and dr.ret == RET.RET_OK and #dr.awards == 1 and dr.award_ids[1] == 40, "klaim hadiah kumulatif 40 tarikan")
out = send("C2S_DrawRewardGet", {times = 40})
check(find(out, "S2C_DrawRewardGet").ret ~= RET.RET_OK, "hadiah kumulatif tidak bisa 2x")

section("Plan 18: Banner Emas (API Batch 7)")
local op = Inv.newOp(a1)
local bw = GH.drawBanner(a1, op, "golden", 80)
local gotGold = false
for _, a in ipairs(bw) do if GH.heroColor(a.value) >= 7 then gotGold = true end end
check(#bw == 80 and gotGold, "banner emas 80 tarikan -> pasti hero emas (pity 80)")

-- ---------------------------------------------------------------- simpan pesan untuk validasi proto
local out2 = io.open(WRITABLE .. "/captured_s2c.json", "wb")
out2:write(json.encode(ALL)); out2:close()
print(string.format("\nHASIL: %d PASS, %d FAIL  (pesan S2C tersimpan: %d)", PASS, FAIL, #ALL))
os.exit(FAIL == 0 and 0 or 1)
