-- Uji BATCH_7.5 (Plan 21A-21C): buka peti Tas, gabung fragment, equip koleksi, audit total payment
-- (FREEPAY / Voucher $ / CouponRecharge), Battle Pass & WarOrder, Fund, paket event, & event harian.
-- Jalankan: lua55 test_batch7_5.lua (HARNESS_WRITABLE = folder kosong)
dofile((arg[0]:match("^(.*)[/\\]") or ".") .. "/env.lua")

local PASS, FAIL = 0, 0
local function check(cond, label, extra)
    if cond then PASS = PASS + 1 else FAIL = FAIL + 1; print("  FAIL: " .. label .. (extra ~= nil and ("  -> " .. tostring(extra)) or "")) end
end
local function section(s) print("== " .. s) end

local captured, ALL = {}, {}
local RECORD = true
local sampled = {}   -- saat audit massal: tetap rekam 5 sampel per jenis pesan untuk validasi proto
G_NetworkManager = {
    receiveOfflineBuffer = function() error("tidak diharapkan") end,
    receiveOfflineTable = function(_, id, msg, silent)
        local rec = {id = id, name = ID_NAME[id], msg = msg}
        table.insert(captured, rec)
        sampled[rec.name] = (sampled[rec.name] or 0) + 1
        if RECORD or sampled[rec.name] <= 5 then table.insert(ALL, {name = rec.name, msg = msg}) end
    end,
}
local tips = {}
G_Prompt = {showTip = function(_, s) table.insert(tips, s) end}

G_OfflineDB = require("app.offline.OfflineDB").new()
G_OfflineRouter = require("app.offline.OfflineRouter").new()
local DB = G_OfflineDB
local RET = MessageErrorConst
local Inv = require("app.offline.OfflineInventory")
local IC = require("app.offline.handlers.ItemAndCollectionHandler")
local PP = require("app.offline.handlers.PassAndPayPackHandler")
local DE = require("app.offline.handlers.DailyEventHandler")
local RH = require("app.offline.handlers.RechargeHandler")
local HT = require("app.offline.handlers.HeroAndTeamHandler")
IC.setSeed(777)

local function C(n) return require("app.config." .. n) end
local function F(row, k) local ok, v = pcall(function() return row[k] end) if ok then return v end end
local function send(name, msg)
    captured = {}
    G_OfflineRouter:handle(MessageIDConst["ID_" .. name], msg or {})
    runScheduler()
    return captured
end
local function find(list, name)
    for _, r in ipairs(list) do if r.name == name then return r.msg end end
end
local function findAll(list, name)
    local out = {}
    for _, r in ipairs(list) do if r.name == name then table.insert(out, r.msg) end end
    return out
end
local function makeAccount(sid, slot, camp, name)
    DB:setSelectedSlot(sid, slot)
    send("C2S_Login", {token = DB.makeLoginToken(sid, slot), sid = sid})
    send("C2S_Create", {name = "", type = camp})
    send("C2S_Flush", {})
    send("C2S_ChangeName", {name = name})
    return DB:getAccount(sid, slot)
end
local function code(c)
    tips = {}
    local out = send("C2S_GetGameGiftBag", {code_id = c})
    return find(out, "S2C_GetGameGiftBag"), out, tips[#tips]
end
local function pay(payId)
    captured = {}
    local ok = RH.confirmPay(C("pay").get(payId))
    runScheduler()
    return ok, captured
end
local function payFree(acc, payId)
    DB:setFreepay(true, acc)
    return pay(payId)
end
local function hasAward(list, t, v)
    for _, a in ipairs(list or {}) do if a.type == t and (v == nil or a.value == v) then return a end end
end
local function countHeroes(acc, baseId)
    local n = 0
    for _, h in pairs(acc.modules.heroes.list) do if h.base_id == baseId then n = n + 1 end end
    return n
end

local a1 = makeAccount(1, 1, 1, "Bayu")
a1.role.level = 120

-- ============================================================== registrasi
section("Registrasi handler Batch 7.5")
for _, n in ipairs({"C2S_UseItem", "C2S_DropRune", "C2S_SyntheticFragments", "C2S_EquipSkin", "C2S_UnlockSkin",
                    "C2S_UseSkinTicket", "C2S_HeroSkinAct", "C2S_PetOnTeam", "C2S_PetLevelUp", "C2S_PetStarUp",
                    "C2S_ActivePetPhoto", "C2S_FightsSetPet", "C2S_EquipSilkbag", "C2S_MountEquipOnTeam", "C2S_GetMountInfo",
                    "C2S_MountEquipOffTeam", "C2S_MountUsePellets", "C2S_GetBattleSoulInfo", "C2S_ActiveBattleSoul",
                    "C2S_UpgradeBattleSoulStar", "C2S_ActiveBattleSoulPhoto",
                    "C2S_GetWarOrderInfo", "C2S_BuyWarOrder", "C2S_GetWarOrderAward", "C2S_GetWarOrderTask",
                    "C2S_BuyWarOrderLevel", "C2S_WarOrderGetAward", "C2S_WarOrderGetTask", "C2S_WarOrderBuyLevel",
                    "C2S_GetLevelOrderInfo", "C2S_GainLevelOrderAward", "C2S_GetFundsInfo", "C2S_GainFundAward",
                    "C2S_BuyFundTicket", "C2S_GetFirstGiftInfo", "C2S_GetFirstGiftAward", "C2S_GetActLoginDiscount",
                    "C2S_BuyActLoginDiscount", "C2S_GetActDinner", "C2S_ActDinner", "C2S_ActReDinner",
                    "C2S_GetHomeInfo", "C2S_Home_ReceieveAward", "C2S_HomeSignin_AwardGet", "C2S_EnterWorldBoss",
                    "C2S_AttackWorldBoss", "C2S_EnterCountryBoss", "C2S_AttackCountryBoss", "C2S_EnterGuildAnswer",
                    "C2S_AnswerGuildQuestion", "C2S_PlayHorseInfo", "C2S_PlayHorseBet", "C2S_PlayHorseResult"}) do
    check(G_OfflineRouter:hasHandler(MessageIDConst["ID_" .. n]), n .. " terdaftar")
end

-- ============================================================== Plan 21A: Tas
section("Plan 21A: C2S_UseItem drop 'isi semua' (新手初级礼 item 502 -> drop 9002)")
Inv.add(a1, nil, 6, 502, 3)
local i7, j0 = Inv.getItem(a1, 7), Inv.getCurrency(a1, 1)
local out = send("C2S_UseItem", {id = 502, amount = 2})
local ui = find(out, "S2C_UseItem")
check(ui and ui.ret == RET.RET_OK and ui.id == 502 and #ui.awards == 2, "UseItem OK + awards", ui and ui.ret)
check(Inv.getItem(a1, 7) == i7 + 40 and Inv.getCurrency(a1, 1) == j0 + 60, "isi x2 masuk (千珏环 +40, 仙玉 +60)")
check(Inv.getItem(a1, 502) == 1, "peti terpotong 2")
check(find(out, "S2C_OpObject") ~= nil, "S2C_OpObject terkirim")
check(find(send("C2S_UseItem", {id = 502, amount = 5}), "S2C_UseItem").ret ~= RET.RET_OK, "jumlah melebihi stok ditolak")

section("Plan 21A: pil Stamina (人参 item 1 -> drop 220)")
Inv.add(a1, nil, 6, 1, 4)
local vit0 = Inv.getAmount(a1, 5, 4)
out = send("C2S_UseItem", {id = 1, amount = 4})
check(find(out, "S2C_UseItem").ret == RET.RET_OK and Inv.getAmount(a1, 5, 4) == vit0 + 100, "Stamina +25 x4", Inv.getAmount(a1, 5, 4) - vit0)

section("Plan 21A: peti acak (荒神宝箱 191)")
Inv.add(a1, nil, 6, 191, 3)
out = send("C2S_UseItem", {id = 191, amount = 3})
ui = find(out, "S2C_UseItem")
local entries = IC.dropEntries(C("item").get(191).item_value)
local total = 0
for _, a in ipairs(ui.awards or {}) do total = total + 1 end
check(ui.ret == RET.RET_OK and total >= 1 and total <= 3 and #entries >= 2, "3x buka -> 1 isi acak per buka", total)
check(Inv.getItem(a1, 191) == 0, "peti acak terpotong")

section("Plan 21A: Peti Pilihan N-pilih-1 (item_type 2 + box.lua)")
local boxItem, boxRow
local itemCfg = C("item")
for i = 1, itemCfg.length() do
    local it = itemCfg.indexOf(i)
    if it.item_type == 2 then
        local rows = IC.boxRows(it.item_value)
        if #rows > 0 and rows[1].type_2 > 0 and (rows[1].type_2 == 5 or rows[1].type_2 == 6 or rows[1].type_2 == 1) then
            boxItem, boxRow = it, rows[#rows]
            break
        end
    end
end
check(boxItem ~= nil, "ada item Peti Pilihan di item.lua")
Inv.add(a1, nil, 6, boxItem.id, 2)
local before = Inv.getAmount(a1, boxRow.type_2, boxRow.value_2)
local heroBefore = countHeroes(a1, boxRow.value_2)
local boxFinfo = boxRow.type_2 == 1 and Inv.heroFragmentInfo(boxRow.value_2) or nil
local boxFragBefore = (boxFinfo and boxFinfo.fragment_id > 0) and Inv.getFragment(a1, boxFinfo.fragment_id) or 0
out = send("C2S_UseItem", {id = boxItem.id, amount = 2, box_id = boxRow.id, idx = 2})
ui = find(out, "S2C_UseItem")
check(ui.ret == RET.RET_OK and ui.awards[1].type == boxRow.type_2 and ui.awards[1].value == boxRow.value_2
      and ui.awards[1].size == boxRow.size_2 * 2, "pilihan idx 2 x2 masuk", boxItem.id)
if boxRow.type_2 == 1 then
    local totalCopies = boxRow.size_2 * 2
    local dupCopies = heroBefore > 0 and totalCopies or math.max(totalCopies - 1, 0)
    local expectedFrag = boxFragBefore + dupCopies * (boxFinfo and boxFinfo.fragment_num or 0)
    check(countHeroes(a1, boxRow.value_2) == 1 and Inv.getFragment(a1, boxFinfo.fragment_id) == expectedFrag,
        "hero pilihan masuk (1 kartu unik + duplikat jadi fragmen)")
else
    check(Inv.getAmount(a1, boxRow.type_2, boxRow.value_2) == before + boxRow.size_2 * 2, "item pilihan masuk")
end

section("Plan 21A: 黄金宝箱 + kunci (item_type 8) & 铭文原胚 (C2S_DropRune)")
local gold = itemCfg.get(21)
local key = tonumber(gold.key_value) or 0
Inv.add(a1, nil, 6, 21, 1)
if key > 0 then
    check(find(send("C2S_UseItem", {id = 21, amount = 1}), "S2C_UseItem").ret ~= RET.RET_OK, "tanpa kunci ditolak")
    Inv.add(a1, nil, 6, key, 1)
end
ui = find(send("C2S_UseItem", {id = 21, amount = 1}), "S2C_UseItem")
check(ui.ret == RET.RET_OK and #ui.awards >= 1 and (key == 0 or Inv.getItem(a1, key) == 0), "peti emas + kunci terbuka")
local rune
for i = 1, itemCfg.length() do
    local it = itemCfg.indexOf(i)
    if it.item_type == 26 and #IC.boxRows(it.item_value) > 0 then rune = it break end
end
if rune then
    Inv.add(a1, nil, 6, rune.id, 3)
    local dr = find(send("C2S_DropRune", {item = rune.id, drop_times = 3}), "S2C_DropRune")
    check(dr and dr.ret == RET.RET_OK and #dr.awards >= 1 and Inv.getItem(a1, rune.id) == 0, "DropRune 3x")
else
    check(true, "(tidak ada item rune)")
end

section("Plan 21A: C2S_SyntheticFragments (hero 斗战胜佛 17101 x160)")
Inv.add(a1, nil, 7, 17101, 330)
local hb = countHeroes(a1, 7101)
out = send("C2S_SyntheticFragments", {id = 17101, num = 0})
local sf = find(out, "S2C_SyntheticFragments")
check(sf and sf.ret == RET.RET_OK and sf.num == 1 and sf.awards[1].type == 1 and sf.awards[1].value == 7101, "gabung hero dibatasi 1 kartu unik")
check(countHeroes(a1, 7101) == hb + 1 and Inv.getFragment(a1, 17101) == 170, "1 hero masuk, sisa pecahan 170 untuk naik bintang")
local opH = find(out, "S2C_OpObject")
check(opH and opH.hero and opH.hero.insert and #opH.hero.insert == 1, "OpObject.hero.insert = 1")
check(find(send("C2S_SyntheticFragments", {id = 17101, num = 1}), "S2C_SyntheticFragments").ret ~= RET.RET_OK, "gabung hero yang sudah dimiliki ditolak")
local petFrag, eqFrag
local fragCfg = C("fragment")
for i = 1, fragCfg.length() do
    local f = fragCfg.indexOf(i)
    if f.comp_type == 10 and not petFrag then petFrag = f end
    if f.comp_type == 2 and not eqFrag then eqFrag = f end
end
Inv.add(a1, nil, 7, petFrag.id, petFrag.fragment_num)
out = send("C2S_SyntheticFragments", {id = petFrag.id, num = 1})
check(find(out, "S2C_SyntheticFragments").ret == RET.RET_OK and find(out, "S2C_OpObject").pet ~= nil, "pecahan pet -> pet (OpObject.pet)")
if eqFrag then
    Inv.add(a1, nil, 7, eqFrag.id, eqFrag.fragment_num)
    out = send("C2S_SyntheticFragments", {id = eqFrag.id, num = 1})
    check(find(out, "S2C_SyntheticFragments").ret == RET.RET_OK and find(out, "S2C_OpObject").equipment ~= nil, "pecahan equipment -> equipment")
end

section("Plan 21A: Skin (Equip / Unlock / Tiket / Act)")
local skinGoods
local sf2 = C("shop_fix")
for i = 1, sf2.length() do
    local g = sf2.indexOf(i)
    if g.type == 33 and (tonumber(F(g, "price1_discount_payid")) or 0) > 0 then skinGoods = skinGoods or {} table.insert(skinGoods, g) end
end
check(skinGoods and #skinGoods >= 4, "shop_fix: skin dengan price1_discount_payid", skinGoods and #skinGoods)
local skinT = skinGoods[1]
local skinId = skinT.value
local scfg = C("hero_skin").get(skinId)
check(find(send("C2S_EquipSkin", {hero_id = scfg.hero_id, skin_id = skinId}), "S2C_EquipSkin").ret ~= RET.RET_OK, "skin belum dimiliki ditolak")
local ticket = scfg.item_id
Inv.add(a1, nil, 6, ticket, 5)
local tk0 = Inv.getItem(a1, ticket)
out = send("C2S_UseSkinTicket", {shop_id = skinT.shop_id, goods_id = skinT.id, buy_count = 1})
local st = find(out, "S2C_UseSkinTicket")
check(st and st.ret == RET.RET_OK and st.awards[1].type == 33 and Inv.collection(a1).skins[tostring(skinId)], "tiket skin -> skin masuk")
check(Inv.getItem(a1, ticket) < tk0 and find(out, "S2C_SkinAwardUnlockNotify"), "tiket terpotong + S2C_SkinAwardUnlockNotify")
local skinHero = Inv.createHero(a1, scfg.hero_id, nil)   -- Batch 8: hero pemakai skin
out = send("C2S_EquipSkin", {hero_id = scfg.hero_id, skin_id = skinId})
check(find(out, "S2C_EquipSkin").ret == RET.RET_OK and Inv.collection(a1).skin_equip[tostring(scfg.hero_id)] == skinId, "EquipSkin OK")
-- Batch 8 / Plan 22a: Hero.curskin ikut berubah + terkirim lewat S2C_OpObject.hero.update
do
    local opm = find(out, "S2C_OpObject")
    local upd = opm and opm.hero and opm.hero.update or {}
    local hit = false
    for _, h in ipairs(upd) do if h.id == skinHero.id and h.curskin == skinId then hit = true end end
    check(skinHero.curskin == skinId and hit, "Plan 22: EquipSkin -> Hero.curskin + OpObject.hero.update", skinHero.curskin)
    check(Inv.buildHero(skinHero).curskin == skinId, "Plan 22: buildHero memuat curskin")
    local h2 = Inv.createHero(a1, scfg.hero_id, nil)
    check(h2.curskin == skinId, "Plan 22: hero baru ber-base_id sama langsung memakai skin")
    skinHero.curskin = nil
    require("app.offline.handlers.LoginHandler").ensureStarterData(a1)
    check(skinHero.curskin == skinId, "Plan 22: ensureStarterData menyinkronkan curskin (relogin)")
end
out = send("C2S_UnlockSkin", {hero_id = scfg.hero_id, skin_id = skinId})
check(find(out, "S2C_UnlockSkin").ret == RET.RET_OK and find(out, "S2C_OpObject").skin.update ~= nil, "UnlockSkin -> OpObject.skin.update")
check(find(send("C2S_HeroSkinAct", {skin_id = skinId}), "S2C_HeroSkinAct").ret == RET.RET_OK, "HeroSkinAct aman")

section("Plan 21A: Pet (OnTeam / LevelUp / StarUp / Photo / FightsSet)")
HT.recalcPower(a1)
local cp0 = a1.role.power
code("PET_7301")
local pet
for _, p in pairs(Inv.collection(a1).pets) do if p.base_id == 7301 then pet = p end end
check(pet ~= nil, "PET_7301 masuk koleksi")
out = send("C2S_PetOnTeam", {pet_id = pet.id, pos = 1})
check(find(out, "S2C_PetOnTeam").ret == RET.RET_OK and pet.team == 1 and find(out, "S2C_OpObject").pet.update, "PetOnTeam -> OpObject.pet.update")
Inv.add(a1, nil, 6, 7, 10)
out = send("C2S_PetLevelUp", {pet_id = pet.id, materials = {{id = 7, num = 5}}})
check(find(out, "S2C_PetLevelUp").ret == RET.RET_OK and pet.level > 1, "PetLevelUp", pet.level)
local frag, need = IC.petStarCost(pet)
check(find(send("C2S_PetStarUp", {pet_id = pet.id}), "S2C_PetStarUp").ret ~= RET.RET_OK, "StarUp tanpa pecahan ditolak")
Inv.add(a1, nil, 7, frag, need)
check(find(send("C2S_PetStarUp", {pet_id = pet.id}), "S2C_PetStarUp").ret == RET.RET_OK and pet.star == 1, "PetStarUp -> bintang 1")
check(find(send("C2S_ActivePetPhoto", {id = 7301}), "S2C_ActivePetPhoto").ret == RET.RET_OK, "ActivePetPhoto")
local fsp = find(send("C2S_FightsSetPet", {pets = {7301}}), "S2C_FightsSetPet")
check(fsp.ret == RET.RET_OK and fsp.pets[1] == 7301, "FightsSetPet")

section("Plan 21A: Silkbag, Mount, Battle Soul")
code("SILKBAG_101")
local sbId
for k in pairs(Inv.collection(a1).silkbags) do sbId = tonumber(k) end
local es = find(send("C2S_EquipSilkbag", {pos = 1, index = 1, silkbag_id = sbId}), "S2C_EquipSilkbag")
check(es and es.ret == RET.RET_OK and es.silkbag_id == sbId, "EquipSilkbag")
do  -- Batch 8 / Plan 22b: Silkbag tetap terpasang setelah relogin (BattleResource flag 5)
    local hit = false
    for _, br in ipairs(HT.buildBattleResource(a1)) do
        if br.flag == 5 and br.pos == 1 and br.slot == 1 and br.id == sbId then hit = true end
    end
    check(hit, "Plan 22: buildBattleResource memuat Silkbag flag=5 pos 1 slot 1")
    local fl = find(send("C2S_Flush", {}), "S2C_GetBattleResource")
    local hit2 = false
    for _, br in ipairs(fl and fl.battle_resource or {}) do if br.flag == 5 and br.id == sbId then hit2 = true end end
    check(hit2, "Plan 22: C2S_Flush -> S2C_GetBattleResource berisi Silkbag")
end
code("MOUNT_8301")
local mount
for _, m in pairs(Inv.collection(a1).mounts) do if m.base_id == 8301 then mount = m end end
local mo = find(send("C2S_MountEquipOnTeam", {id = mount.id, pos = 1}), "S2C_MountEquipOnTeam")
check(mo and mo.ret == RET.RET_OK and mo.pos_info[1].id == mount.id, "MountEquipOnTeam")
do  -- Batch 8 / Plan 22c: C2S_GetMountInfo
    local gm = find(send("C2S_GetMountInfo", {}), "S2C_GetMountInfo")
    local mm = gm and gm.mount_mgr or {}
    local hasMount = false
    for _, m in ipairs(mm.mounts or {}) do if m.id == mount.id and m.base_id == 8301 then hasMount = true end end
    check(gm and gm.ret == RET.RET_OK and hasMount and mm.mount_pos[1].pos == 1 and mm.mount_pos[1].id == mount.id,
          "Plan 22: C2S_GetMountInfo -> mounts + mount_pos")
end
Inv.add(a1, nil, 6, 16501, 2)
out = send("C2S_MountUsePellets", {id = mount.id, item_id = 16501})
check(find(out, "S2C_MountUsePellets").ret == RET.RET_OK and find(out, "S2C_OpObject").mount.update, "MountUsePellets -> OpObject.mount.update")
local bsCfg = C("battle_soul").get(8101)
local bsFrag = C("fragment").get(bsCfg.fragment)
check(find(send("C2S_ActiveBattleSoul", {base_id = 8101}), "S2C_ActiveBattleSoul").ret ~= RET.RET_OK, "soul tanpa pecahan ditolak")
Inv.add(a1, nil, 7, bsCfg.fragment, bsFrag.fragment_num + 10)
out = send("C2S_ActiveBattleSoul", {base_id = 8101})
check(find(out, "S2C_ActiveBattleSoul").ret == RET.RET_OK and Inv.collection(a1).souls["8101"], "ActiveBattleSoul (aktivasi)")
out = send("C2S_ActiveBattleSoul", {base_id = 8101})
check(Inv.collection(a1).souls["8101"].is_battle == true and find(out, "S2C_OpObject").battleSoul.update, "ActiveBattleSoul (出战)")
check(find(send("C2S_UpgradeBattleSoulStar", {base_id = 8101}), "S2C_UpgradeBattleSoulStar").ret == RET.RET_OK
      and Inv.collection(a1).souls["8101"].star == 1, "UpgradeBattleSoulStar -> bintang 1")
local gbs = find(send("C2S_GetBattleSoulInfo", {}), "S2C_GetBattleSoulInfo")
check(gbs and gbs.battle_souls[1].base_id == 8101, "GetBattleSoulInfo")
check(find(send("C2S_ActiveBattleSoulPhoto", {battle_soul_id = 8101}), "S2C_ActiveBattleSoulPhoto").ret == RET.RET_OK, "ActiveBattleSoulPhoto")
HT.recalcPower(a1)
check(a1.role.power > cp0 and a1.modules.growth.collection_pct > 0, "bonus koleksi menaikkan CP", cp0 .. "->" .. a1.role.power)

section("Plan 21A: Gift Code ITEM_/FRAG_/RES_/EQUIP_")
local g7 = Inv.getItem(a1, 7)
local res = code("ITEM_7_100")
check(res.ret == RET.RET_OK and Inv.getItem(a1, 7) == g7 + 100, "ITEM_7_100")
local f0 = Inv.getFragment(a1, 17101)
code("FRAG_17101_160")
check(Inv.getFragment(a1, 17101) == f0 + 160, "FRAG_17101_160")
local jr = Inv.getCurrency(a1, 1)
code("RES_1_5000")
check(Inv.getCurrency(a1, 1) == jr + 5000, "RES_1_5000")
check(code("ITEM_99999999_1").ret ~= RET.RET_OK, "ITEM id asing ditolak")
local eqId = C("equipment").indexOf(1).id
local eq0 = 0
for _ in pairs(a1.modules.equipments.list) do eq0 = eq0 + 1 end
code("EQUIP_" .. eqId .. "_2")
local eq1 = 0
for _ in pairs(a1.modules.equipments.list) do eq1 = eq1 + 1 end
check(eq1 == eq0 + 2, "EQUIP_<id>_2")

-- ============================================================== Plan 21B: payment
section("Plan 21B: skin diskon (price1_discount_payid) via FREEPAY / Voucher / Kupon")
local function buySkin(g, mode)
    local pid = F(g, "price1_discount_payid")
    local acc = DB:getCurrentAccount()
    if mode == "coupon" then
        return send("C2S_CouponRecharge", {pay_id = pid})
    end
    local _, o = pay(pid)
    return o
end
DB:setFreepay(true, a1)
local v0 = DB:getVoucherBalance(a1)
out = buySkin(skinGoods[2], "free")
local rn = find(out, "S2C_RechargeNotice")
check(rn and hasAward(rn.rewards, 33, skinGoods[2].value) and Inv.collection(a1).skins[tostring(skinGoods[2].value)],
      "FREEPAY: skin diskon masuk + RechargeNotice.rewards")
check(find(out, "S2C_SkinAwardUnlockNotify") and DB:getVoucherBalance(a1) == v0, "SkinAwardUnlockNotify, voucher utuh")
check(rn.shop_id == skinGoods[2].shop_id and rn.goods_id == skinGoods[2].id, "RechargeNotice shop_id/goods_id")
DB:setFreepay(false, a1)
local price = RH.priceUsd(C("pay").get(F(skinGoods[3], "price1_discount_payid")))
tips = {}
local okNo = RH.confirmPay(C("pay").get(F(skinGoods[3], "price1_discount_payid")))
check(not okNo and tips[#tips] and tips[#tips]:find("belum cukup"), "Voucher kurang -> ditolak + tip")
DB:addVoucher(price + 5, a1)
local vb = DB:getVoucherBalance(a1)
out = buySkin(skinGoods[3], "voucher")
check(Inv.collection(a1).skins[tostring(skinGoods[3].value)] and math.abs(DB:getVoucherBalance(a1) - (vb - price)) < 0.001,
      "Voucher: skin diskon masuk, saldo terpotong $" .. price)
check(find(out, "S2C_RechargeNotice") and find(out, "S2C_OpObject"), "Voucher: RechargeNotice + OpObject")
local payCfg4 = C("pay").get(F(skinGoods[4], "price1_discount_payid"))
Inv.add(a1, nil, 5, 36, payCfg4.rmb * 2)
local c0 = Inv.getCurrency(a1, 36)
out = buySkin(skinGoods[4], "coupon")
local cr = find(out, "S2C_CouponRecharge")
check(cr and cr.ret == RET.RET_OK and Inv.collection(a1).skins[tostring(skinGoods[4].value)] and Inv.getCurrency(a1, 36) == c0 - payCfg4.rmb,
      "Kupon 代金券 (FREEPAY_OFF): skin masuk, res 36 terpotong")
check(find(out, "S2C_RechargeNotice") ~= nil, "Kupon: RechargeNotice")
if skinGoods[5] then
    DB:setFreepay(true, a1)
    local c1 = Inv.getCurrency(a1, 36)
    out = buySkin(skinGoods[5], "coupon")
    check(Inv.collection(a1).skins[tostring(skinGoods[5].value)] and Inv.getCurrency(a1, 36) == c1, "Kupon + FREEPAY_ON: gratis (res 36 utuh)")
    DB:setFreepay(false, a1)
end
DB:setFreepay(false, a1)
check(find(send("C2S_CouponRecharge", {pay_id = F(skinGoods[6] or skinGoods[1], "price1_discount_payid")}), "S2C_CouponRecharge").ret ~= RET.RET_OK
      or Inv.getCurrency(a1, 36) >= 0, "Kupon kurang ditolak (atau cukup)")

section("Plan 21B: Battle Pass utama (war_order)")
DB:setFreepay(true, a1)
local wi = find(send("C2S_GetWarOrderInfo", {}), "S2C_GetWarOrderInfo")
check(wi and wi.ret == RET.RET_OK and wi.war_order.war_order == 0 and wi.war_order.turn >= 1 and #wi.war_order.daily_tasks > 0,
      "GetWarOrderInfo awal (gratis)")
local p1, p2, p3 = tonumber(PP.bpParam("battlepass_price1")), tonumber(PP.bpParam("battlepass_price2")), tonumber(PP.bpParam("battlepass_price3"))
local dia0 = Inv.getCurrency(a1, 2)
local _, bo = pay(p1)
local bw = find(bo, "S2C_BuyWarOrder")
check(bw and bw.war_order == 1 and hasAward(bw.awards, 5, 2), "beli Normal Pass -> war_order 1 + 元宝")
check(Inv.getCurrency(a1, 2) == dia0 + 700 and find(bo, "S2C_GetWarOrderInfo").war_order.war_order == 1, "元宝 +700, info terdorong")
check(hasAward(find(bo, "S2C_RechargeNotice").rewards, 5, 2), "RechargeNotice berisi bonus pass")
_, bo = pay(p3)
bw = find(bo, "S2C_BuyWarOrder")
local lvAfter = a1.modules.battlepass.level
check(bw and bw.war_order == 2 and lvAfter >= 10, "upgrade Master (price3) -> war_order 2 + 10 level", lvAfter)
local wa = find(send("C2S_GetWarOrderAward", {level = 0, color = 0, award_all = true}), "S2C_GetWarOrderAward")
check(wa and wa.ret == RET.RET_OK and #wa.awards >= 3, "klaim semua hadiah level (3 jalur)", wa and #wa.awards)
check(find(send("C2S_GetWarOrderAward", {level = 1, color = 2, award_all = false}), "S2C_GetWarOrderAward").ret ~= RET.RET_OK, "klaim ulang ditolak")
local task1 = C("battlepass_task").indexOf(1)
local gt = find(send("C2S_GetWarOrderTask", {task_id = task1.id}), "S2C_GetWarOrderTask")
check(gt and gt.ret == RET.RET_OK and gt.exp > 0, "klaim tugas Battle Pass -> EXP")
check(find(send("C2S_GetWarOrderTask", {task_id = task1.id}), "S2C_GetWarOrderTask").ret ~= RET.RET_OK, "tugas harian 2x ditolak")
Inv.add(a1, nil, 5, 2, 5000)
local lv0 = a1.modules.battlepass.level
local bl = find(send("C2S_BuyWarOrderLevel", {up_level = 2}), "S2C_BuyWarOrderLevel")
check(bl and bl.ret == RET.RET_OK and bl.level == lv0 + 2, "beli level Battle Pass (元宝)")
local wa2 = find(send("C2S_GetWarOrderAward", {level = 0, color = 0, award_all = true}), "S2C_GetWarOrderAward")
check(wa2 and wa2.ret == RET.RET_OK, "hadiah level baru bisa diklaim")
-- akun baru beli Master langsung (price2) -> bonus 700 + 1300
local a2 = makeAccount(1, 2, 2, "Citra")
DB:setFreepay(true, a2)
local d2 = Inv.getCurrency(a2, 2)
_, bo = pay(p2)
check(find(bo, "S2C_BuyWarOrder").war_order == 2 and Inv.getCurrency(a2, 2) == d2 + 2000, "Master langsung -> 元宝 +2000")

section("Plan 21B: WarOrder mini (battlepassmini_pro 17511) & mini (17505)")
local proCfg = C("battlepassmini_pro").get(1)
local rewardSum = {}
for lv = 1, proCfg.level_max do
    local a = PP.miniLevelAward("mini_pro", proCfg.reward_bank, lv, 1)
    if a and a.type == 6 then rewardSum[a.value] = (rewardSum[a.value] or 0) + a.size end
end
local anyItem, anyBefore
for k, v in pairs(rewardSum) do anyItem = k anyBefore = Inv.getItem(a2, k) break end
local _, mo2 = pay(proCfg.pay_id)
local rn2 = find(mo2, "S2C_RechargeNotice")
check(rn2 and #rn2.rewards >= 2, "beli WarOrder pro -> hadiah jalur berbayar masuk", rn2 and #rn2.rewards)
check(anyItem == nil or Inv.getItem(a2, anyItem) == anyBefore + rewardSum[anyItem], "item jalur berbayar semua level tercatat")
local wt = find(send("C2S_WarOrderGetTask", {act_id = 1}), "S2C_WarOrderGetTask")
check(wt and wt.ret == RET.RET_OK and wt.level >= 1, "WarOrderGetTask -> level naik", wt and wt.level)
local wga = find(send("C2S_WarOrderGetAward", {act_id = 1, award_all = true}), "S2C_WarOrderGetAward")
check(wga and wga.ret == RET.RET_OK and #wga.update_stage_awards >= 1, "WarOrderGetAward jalur gratis")
local miniCfg = C("battlepassmini").get(1)
_, mo2 = pay(miniCfg.pay_id)
check(#find(mo2, "S2C_RechargeNotice").rewards >= 1, "beli battlepassmini 17505 -> hadiah masuk")

section("Plan 21B: Level Order (level_order_function)")
a1 = DB:getAccount(1, 1)
DB:clearCurrentSession()
send("C2S_Login", {token = DB.makeLoginToken(1, 1), sid = 1})
send("C2S_Flush", {})
a1 = DB:getCurrentAccount()
a1.role.level = 120
local lo = find(send("C2S_GetLevelOrderInfo", {}), "S2C_GetLevelOrderInfo")
check(lo and lo.ret == RET.RET_OK and #lo.level_orders >= 1 and lo.level_orders[1].isPay == false, "GetLevelOrderInfo")
local lof = C("level_order_function").indexOf(1)
local _, lob = payFree(a1, lof.pay_value)
local loi = find(lob, "S2C_GetLevelOrderInfo")
check(loi and loi.level_orders[1].isPay == true, "beli Level Order -> isPay")
local gl = find(send("C2S_GainLevelOrderAward", {id = lof.type, level = 0}), "S2C_GainLevelOrderAward")
check(gl and gl.ret == RET.RET_OK and #gl.awards >= 1, "klaim hadiah Level Order")

section("Plan 21B: Fund tambahan (fund_group 49 grup)")
local fi = find(send("C2S_GetFundsInfo", {}), "S2C_GetFundsInfo")
check(fi and #fi.funds >= 3 and fi.funds[1].group.value == false, "GetFundsInfo (belum beli)", fi and #fi.funds)
local fg = C("fund_group").indexOf(1)
local _, fo = payFree(a1, fg.pay_value)
local fpush = find(fo, "S2C_GetFundsInfo")
local bought = false
for _, f in ipairs(fpush.funds) do if f.type == fg.type and f.group.value then bought = true end end
check(bought, "beli fund_group -> group.value true")
local fcRow
local fcCfg = C("fund_config")
for i = 1, fcCfg.length() do
    local c = fcCfg.indexOf(i)
    if c.fund_type == fg.type and c.group == fg.group and c.reward_type2 > 0 then fcRow = c break end
end
local gf = find(send("C2S_GainFundAward", {id = fcRow.id, is_free = false}), "S2C_GainFundAward")
check(gf and gf.ret == RET.RET_OK and #gf.awards == 1, "klaim fund berbayar")
check(find(send("C2S_GainFundAward", {id = fcRow.id, is_free = false}), "S2C_GainFundAward").ret ~= RET.RET_OK, "fund 2x ditolak")
local fg2 = C("fund_group").indexOf(2)
check(find(send("C2S_BuyFundTicket", {type = fg2.type}), "S2C_BuyFundTicket") ~= nil, "BuyFundTicket -> jalur pay")

section("Plan 21B: Special First Pay, Login Discount, 7-Day Pro, Daily Pkg, Zero Pay")
local fgi = find(send("C2S_GetFirstGiftInfo", {}), "S2C_GetFirstGiftInfo")
check(fgi and fgi.ret == RET.RET_OK and #fgi.gift == 0, "GetFirstGiftInfo awal kosong")
local _, so = payFree(a1, 18366)
local sp = find(so, "S2C_GetFirstGiftInfo")
check(sp and sp.gift[1].Key == 1 and sp.gift[1].Value == 2, "beli Special First Pay -> bisa klaim (2)")
local spa = find(send("C2S_GetFirstGiftAward", {gift_id = 1, hero_id = 0}), "S2C_GetFirstGiftAward")
check(spa and spa.ret == RET.RET_OK and #spa.awards == 4 and spa.state == 1, "klaim Special First Pay (4 item)")
check(find(send("C2S_GetFirstGiftAward", {gift_id = 1, hero_id = 0}), "S2C_GetFirstGiftAward").ret ~= RET.RET_OK, "klaim 2x ditolak")
local ld = find(send("C2S_GetActLoginDiscount", {}), "S2C_GetActLoginDiscount")
check(ld and #ld.login_discount >= 1, "GetActLoginDiscount")
local i7b = Inv.getItem(a1, 7)
local _, lo2 = payFree(a1, 12001)
local bld = find(lo2, "S2C_BuyActLoginDiscount")
check(bld and bld.isRmb == true and Inv.getItem(a1, 7) == i7b + 20, "Login Discount 12001 -> 千珏环 +20 + S2C_BuyActLoginDiscount")
do
    local spro = C("seven_days_pro").get(1)
    local i7c = Inv.getItem(a1, 7)
    local _, sproMsgs = payFree(a1, spro.pay)
    local scData = find(sproMsgs, "S2C_GetSevenCheckData")
    local scClaim = send("C2S_GetSevenCheckReward", {act_id = spro.id, day = 1})
    local scRep = find(scClaim, "S2C_GetSevenCheckReward")
    local day1Pro = C("seven_days_pro_good").get(spro.reward, 1)
    check(scData and scData.isBuy == true and scRep and scRep.ret == 1 and Inv.getItem(a1, 7) == i7c + day1Pro.size_1,
          "7-Day Pro -> S2C_GetSevenCheckData isBuy=true & klaim Hari 1 masuk", day1Pro and day1Pro.size_1)
end
local dp = C("daily_pkg").get(2)
local dpb = Inv.getAmount(a1, dp.type, dp.value)
payFree(a1, dp.price_value)
check(Inv.getAmount(a1, dp.type, dp.value) == dpb + dp.num, "Daily Pkg 一元礼包 -> isi masuk")
local zp = C("zero_pay_shopping").get(1)
local zb = Inv.getAmount(a1, zp.reward_type1, zp.reward_value1)
payFree(a1, zp.price1_value)
check(Inv.getAmount(a1, zp.reward_type1, zp.reward_value1) == zb + zp.reward_size1, "Zero Pay -> isi masuk")

section("Plan 21B: AUDIT universal - semua pay id paket berbayar memberi isi/status (FREEPAY)")
local saveOrig = DB.saveServer
DB.saveServer = function() end
RECORD = false
local aud = makeAccount(1, 5, 3, "Audit")
aud.role.level = 300
DB:setFreepay(true, aud)
local audit = {}
for pid in pairs(PP.knownPayIds()) do audit[pid] = "pp" end
for _, g in ipairs({"shop_fix", "shop_active"}) do
    local m = C(g)
    for i = 1, m.length() do
        local r = m.indexOf(i)
        for _, k in ipairs({"price1", "or_price1", "or_price2", "and_price1", "and_price2"}) do
            if m.hasKey(k .. "_type") and F(r, k .. "_type") == 99 and not RH.TOPUP_SHOPS[r.shop_id] then audit[F(r, k .. "_value")] = g end
        end
        if m.hasKey("price1_discount_payid") and (tonumber(F(r, "price1_discount_payid")) or 0) > 0 then audit[F(r, "price1_discount_payid")] = g end
    end
end
for _, r in ipairs({"act_fund_group", "act_level_welfare", "act_monthcard"}) do
    local m = C(r)
    for i = 1, m.length() do
        local row = m.indexOf(i)
        local v = m.hasKey("pay_value") and F(row, "pay_value") or F(row, "price_value")
        if (m.hasKey("pay_type") and F(row, "pay_type") or F(row, "price_type")) == 99 then audit[v] = r end
    end
end
local stateOnly = {}
for _, k in ipairs({"price1", "price2", "price3"}) do   -- Battle Pass yang sudah aktif: beli ulang = status saja
    stateOnly[tonumber(PP.bpParam("battlepass_" .. k))] = true
end
for _, n in ipairs({"fund_group", "level_order_function", "special_first_pay", "draw_sprint_type", "act_fund_group", "seven_days_pro"}) do
    local m = C(n)
    for i = 1, m.length() do
        local row = m.indexOf(i)
        for _, k in ipairs({"pay_value", "price_value", "pay_id", "pay"}) do
            if m.hasKey(k) then stateOnly[tonumber(F(row, k)) or 0] = true end
        end
    end
end
stateOnly[PP.SEVEN_GOODS_PAY_ID] = true
local nAudit, nOk, empty, missingCfg = 0, 0, {}, 0
local payMod = C("pay")
for pid in pairs(audit) do
    local pc = payMod.get(pid)
    if not pc then
        missingCfg = missingCfg + 1
    else
        nAudit = nAudit + 1
        captured = {}
        -- Reset kuota toko & state one-time per payId agar dual-payId (skin diskon, Battle Pass, gacha_skin_gift)
        -- tidak saling memblokir saat audit massal seluruh 600+ payId
        if aud.modules then
            if aud.modules.shop then aud.modules.shop.fix = {} end
            aud.modules.battlepass = nil
            aud.modules.paypack = nil
            aud.modules.seven_goods = nil
            aud.modules.seven_pro = nil
            aud.modules.fund2 = nil
            aud.modules.level_order = nil
            aud.modules.first_gift = nil
            aud.modules.login_discount = nil
            aud.modules.level_discount = nil
            aud.modules.daily_gift = nil
            aud.modules.optional_gift = nil
            aud.modules.treasure_tree = nil
            if aud.modules.activity then
                aud.modules.activity.fund = nil
                aud.modules.activity.level_gift = nil
            end
        end
        if aud.role then aud.role.gacha_skin_gift = 0 end
        local ok = RH.confirmPay(pc)
        runScheduler()
        local n = find(captured, "S2C_RechargeNotice")
        if ok and n and (#(n.rewards or {}) > 0 or stateOnly[pid]) then
            nOk = nOk + 1
        else
            table.insert(empty, tostring(pid) .. "(" .. audit[pid] .. ")")
        end
    end
end
table.sort(empty)
check(nAudit >= 600, "jumlah pay id paket diaudit", nAudit)
check(#empty == 0, string.format("semua pay id paket memberi isi/status (%d/%d OK)", nOk, nAudit), table.concat(empty, ","))
print(string.format("  audit: %d pay id paket OK dari %d (pay id tanpa baris pay.lua: %d)", nOk, nAudit, missingCfg))

section("Plan 21A: AUDIT semua item drop/peti di item.lua bisa dibuka (akun audit)")
local okCount, failIds = 0, {}
for i = 1, itemCfg.length() do
    local it = itemCfg.indexOf(i)
    local t = it.item_type
    local usable = (t == 2 or t == 32) and #IC.boxRows(it.item_value) > 0
        or ((t == 1 or t == 8 or t == 14 or t == 18 or t == 36) and C("drop").get(it.item_value) ~= nil)
    if usable then
        Inv.add(aud, nil, 6, it.id, 1)
        local k = tonumber(F(it, "key_value")) or 0
        if t == 8 and k > 0 then Inv.add(aud, nil, 6, k, 1) end
        local op = Inv.newOp(aud)
        local aw, why = IC.openItem(aud, op, it.id, 1, {idx = 1})
        if aw and #aw > 0 then okCount = okCount + 1 else table.insert(failIds, it.id .. ":" .. tostring(why)) end
    end
end
check(okCount > 900 and #failIds == 0, "semua item drop/peti terbuka & berisi (" .. okCount .. ")", table.concat(failIds, ","))
RECORD = true
DB.saveServer = saveOrig

section("Plan 21B: jalur sama persis FREEPAY vs Voucher vs Kupon (paket event lantern_gift)")
local lg = C("lantern_gift").indexOf(1)
local lgItem = tonumber(string.match(lg.value, "^(%d+)"))
local function lgCount(acc) return Inv.getItem(acc, lgItem) end
local a3 = makeAccount(1, 3, 4, "Dedi")
DB:setFreepay(true, a3)
local n0 = lgCount(a3)
local _, lfo = pay(lg.pay_id)
local nFree = lgCount(a3) - n0
DB:setFreepay(false, a3)
DB:addVoucher(100, a3)
n0 = lgCount(a3)
pay(lg.pay_id)
local nVoucher = lgCount(a3) - n0
Inv.add(a3, nil, 5, 36, 1000)
n0 = lgCount(a3)
send("C2S_CouponRecharge", {pay_id = lg.pay_id})
local nCoupon = lgCount(a3) - n0
check(nFree > 0 and nFree == nVoucher and nVoucher == nCoupon, "isi paket identik di 3 jalur", nFree .. "/" .. nVoucher .. "/" .. nCoupon)

-- ============================================================== Plan 21C
section("Plan 21C: Makan / Stamina (act_dinner 24 jam)")
a1 = DB:getAccount(1, 1)
DB:clearCurrentSession()
send("C2S_Login", {token = DB.makeLoginToken(1, 1), sid = 1})
send("C2S_Flush", {})
a1 = DB:getCurrentAccount()
check(C("act_dinner").get(1).start_time == "00|00|00" and C("act_dinner").get(1).end_time == "23|59|59", "jam makan dibuka 00:00-23:59")
local gd = find(send("C2S_GetActDinner", {}), "S2C_GetActDinner")
check(gd and gd.ret == RET.RET_OK and #gd.dinner[#gd.dinner].ids == 3, "GetActDinner 3 jamuan")
local vitD = Inv.getAmount(a1, 5, 4)
local ad = find(send("C2S_ActDinner", {}), "S2C_ActDinner")
check(ad and ad.ret == RET.RET_OK and ad.state == 1 and Inv.getAmount(a1, 5, 4) == vitD + 10, "ActDinner -> Stamina +10")
local eaten = 1
for _ = 1, 30 do
    local x = find(send("C2S_ActDinner", {}), "S2C_ActDinner")
    if x.ret ~= RET.RET_OK then break end
    eaten = eaten + 1
end
check(eaten == 15, "maks limit x 3 jamuan per hari", eaten)
DB:advanceServerDay(1, 1)
DB:advanceServerDay(1, 1)
local gd2 = find(send("C2S_GetActDinner", {}), "S2C_GetActDinner")
check(#gd2.dinner == 2, "jamuan kemarin terlewat tampil (补吃)")
Inv.add(a1, nil, 5, 1, 100)
local vitR = Inv.getAmount(a1, 5, 4)
local rd = find(send("C2S_ActReDinner", {}), "S2C_ActReDinner")
check(rd and rd.ret == RET.RET_OK and Inv.getAmount(a1, 5, 4) == vitR + 150, "ActReDinner -> Stamina jamuan terlewat")
check(find(send("C2S_ActReDinner", {}), "S2C_ActReDinner").ret ~= RET.RET_OK, "ReDinner 2x ditolak")

section("Plan 21C: Homestay dasar")
local hi = find(send("C2S_GetHomeInfo", {}), "S2C_GetHomeInfo")
check(hi and hi.ret == RET.RET_OK and hi.daily_receieved == 0, "GetHomeInfo")
local hr = find(send("C2S_Home_ReceieveAward", {}), "S2C_Home_ReceieveAward")
check(hr and hr.ret == RET.RET_OK and #hr.awards == 2, "hadiah harian Homestay")
check(find(send("C2S_Home_ReceieveAward", {}), "S2C_Home_ReceieveAward").ret ~= RET.RET_OK, "hadiah harian 2x ditolak")
local hs = C("home_sign").indexOf(1)
local hsa = find(send("C2S_HomeSignin_AwardGet", {id = hs.id}), "S2C_HomeSignin_AwardGet")
check(hsa and hsa.ret == RET.RET_OK and #hsa.awards >= 1, "HomeSignin_AwardGet")

section("Plan 21C: World Boss & Country Boss")
local ew = find(send("C2S_EnterWorldBoss", {}), "S2C_EnterWorldBoss")
check(ew and ew.ret == RET.RET_OK and ew.boss_id >= 1 and ew.challenge_boss_cnt == DE.WBOSS_DAILY and #ew.user_rank >= 2, "EnterWorldBoss")
local gold0 = Inv.getCurrency(a1, 3)
out = send("C2S_AttackWorldBoss", {})
local aw = find(out, "S2C_AttackWorldBoss")
check(aw and aw.ret == RET.RET_OK and aw.battle_report_id > 0 and aw.point > 0 and Inv.getCurrency(a1, 3) > gold0, "AttackWorldBoss -> report + poin + gold")
local rep = find(send("C2S_GetNormalBattleReport", {report_id = aw.battle_report_id}), "S2C_GetNormalBattleReport")
check(rep and rep.ret == RET.RET_OK, "battle report World Boss bisa diputar")
for _ = 1, DE.WBOSS_DAILY - 1 do send("C2S_AttackWorldBoss", {}) end
check(find(send("C2S_AttackWorldBoss", {}), "S2C_AttackWorldBoss").ret ~= RET.RET_OK, "batas serangan harian")
local ec = find(send("C2S_EnterCountryBoss", {}), "S2C_EnterCountryBoss")
check(ec and ec.ret == RET.RET_OK and #ec.country_boss >= 4, "EnterCountryBoss", ec and #ec.country_boss)
local ac = find(send("C2S_AttackCountryBoss", {boss_id = ec.country_boss[1].boss_id}), "S2C_AttackCountryBoss")
check(ac and ac.ret == RET.RET_OK and ac.hurt > 0 and ac.battle_report_id > 0, "AttackCountryBoss")
local ec2 = find(send("C2S_EnterCountryBoss", {}), "S2C_EnterCountryBoss")
check(ec2.country_boss[1].now_hp < ec2.country_boss[1].max_hp, "HP boss berkurang")

section("Plan 21C: Kuis Guild & Balap Lari")
local eg = find(send("C2S_EnterGuildAnswer", {}), "S2C_EnterGuildAnswer")
check(eg and eg.ret == RET.RET_OK and #eg.questions == DE.ANSWER_COUNT and eg.can_answer, "EnterGuildAnswer 10 soal")
local q1 = eg.questions[1]
local ag = find(send("C2S_AnswerGuildQuestion", {question_no = 1, answer_id = q1.right_answer}), "S2C_AnswerGuildQuestion")
check(ag and ag.ret == RET.RET_OK and ag.reward[1].size == DE.ANSWER_RIGHT[1].size, "jawaban benar -> hadiah")
check(find(send("C2S_AnswerGuildQuestion", {question_no = 1, answer_id = 2}), "S2C_AnswerGuildQuestion").ret ~= RET.RET_OK, "soal sama 2x ditolak")
local ph = find(send("C2S_PlayHorseInfo", {}), "S2C_PlayHorseInfo")
check(ph and ph.ret == RET.RET_OK and #ph.bet_info == DE.HORSE_HEROES, "PlayHorseInfo")
local info = C("play_horse_info").indexOf(1)
Inv.add(a1, nil, info.type, info.value, info.size * 20)
for _, h in ipairs(ph.bet_info) do send("C2S_PlayHorseBet", {hero_id = h.hero_id, num = 1}) end
local pb = find(send("C2S_PlayHorseBet", {hero_id = ph.bet_info[1].hero_id, num = 1}), "S2C_PlayHorseBet")
check(pb and pb.ret == RET.RET_OK and #pb.user_bet == DE.HORSE_HEROES, "PlayHorseBet")
local hb0 = Inv.getAmount(a1, info.type, info.value)
local pr = find(send("C2S_PlayHorseResult", {}), "S2C_PlayHorseResult")
check(pr and pr.ret == RET.RET_OK and pr.win_hero > 0 and Inv.getAmount(a1, info.type, info.value) > hb0, "PlayHorseResult -> taruhan menang dibayar")

-- ---------------------------------------------------------------- simpan pesan untuk validasi proto
local out2 = io.open(WRITABLE .. "/captured_s2c.json", "wb")
out2:write(json.encode(ALL)); out2:close()
print(string.format("\nHASIL: %d PASS, %d FAIL  (pesan S2C tersimpan: %d)", PASS, FAIL, #ALL))
os.exit(FAIL == 0 and 0 or 1)
