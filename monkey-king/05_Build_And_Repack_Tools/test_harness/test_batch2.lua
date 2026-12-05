-- Uji alur BATCH_2 (Plan 4-6) dengan modul offline asli + stub cocos.
-- Jalankan: lua55 test_batch2.lua   (HARNESS_WRITABLE = folder save kosong)
dofile((arg[0]:match("^(.*)[/\\]") or ".") .. "/env.lua")

local PASS, FAIL = 0, 0
local function check(cond, label, extra)
    if cond then PASS = PASS + 1 else FAIL = FAIL + 1; print("  FAIL: " .. label .. (extra and ("  -> " .. tostring(extra)) or "")) end
end
local function section(s) print("== " .. s) end

-- ---------------------------------------------------------------- tangkap S2C
local captured = {}
local ALL = {}
G_NetworkManager = {
    receiveOfflineBuffer = function(_, id, buf) error("tidak diharapkan (pbc stub mengembalikan '')") end,
    receiveOfflineTable = function(_, id, msg, silent)
        local rec = {id = id, name = ID_NAME[id], msg = msg, silent = silent}
        table.insert(captured, rec)
        table.insert(ALL, {name = rec.name, msg = msg})
    end,
}

G_OfflineDB = require("app.offline.OfflineDB").new()
G_OfflineRouter = require("app.offline.OfflineRouter").new()

local function send(name, msg)
    captured = {}
    G_OfflineRouter:handle(MessageIDConst["ID_" .. name], msg or {})
    runScheduler()
    return captured
end
local function find(list, name)
    for _, r in ipairs(list) do if r.name == name then return r.msg end end
end
local RET = MessageErrorConst

-- ---------------------------------------------------------------- Plan 1 dasar
section("OfflineDB awal")
check(#G_OfflineDB:getServerList() == 33, "33 server (SEA 1-30, DEV-31, TEST 32-33)")
check(not G_OfflineDB:isServerInitialized(1), "SEA-1 dormant")
check(G_OfflineDB:isServerInitialized(32) and G_OfflineDB:isServerInitialized(33), "TEST-32 & TEST-33 auto-seeded")
check(G_OfflineDB:getSelectedSlot(1) == 1, "slot default 1")
check(G_OfflineRouter:hasHandler(MessageIDConst.ID_C2S_Login), "LoginHandler terdaftar")

-- ---------------------------------------------------------------- Plan 4: server list
section("ServerListManager / RoleListManager / Helper (Plan 4)")
G_ServerListManager = require("app.manager.ServerListManager").new()
G_RoleListManager = require("app.manager.RoleListManager").new()
local okSig
G_ServerListManager.signal:add(function(r) okSig = r end)
G_ServerListManager:checkUpdateList()
check(okSig == "success", "signal success sinkron")
local list = G_ServerListManager:getList(false, true, true)
check(#list == 33, "getList 33 server", #list)
check(G_ServerListManager:getServerById(1):getName() == "SEA-1", "nama SEA-1")
check(G_ServerListManager:getServerById(16):getName() == "SEA-16 [Fantasy]", "nama SEA-16")
check(G_ServerListManager:getServerById(31):getName() == "DEV-31 [God/Observatory]", "nama DEV-31")
check(G_ServerListManager:getServerById(32):getName() == "TEST-32 [Endgame Normal]", "nama TEST-32")
check(G_ServerListManager:getServerById(33):getName() == "TEST-33 [Endgame Fantasy]", "nama TEST-33")
check(G_ServerListManager:getServerById(16):getFantasyserver() == 1, "fantasyserver=1")
check(G_ServerListManager:getServerById(32):getFantasyserver() == 0 and G_ServerListManager:getServerById(33):getFantasyserver() == 1, "TEST-32 Normal & TEST-33 Fantasy")
check(G_ServerListManager:getServerById(1):getStatus() == 2, "dormant = status NEW(2)")
check(G_ServerListManager:getFirstServer():getServer() == 1, "first server = last(1)")

-- ---------------------------------------------------------------- Plan 6: slot kosong -> create
section("Login slot kosong -> Create (Plan 6)")
local tok = G_OfflineDB.makeLoginToken(1, 1)
check(tok == "offline:1:1", "token format")
local r = send("C2S_Login", {token = tok, sid = 1})
local login = find(r, "S2C_Login")
check(login and login.ret == RET.RET_NO_FIND_USER, "S2C_Login ret=3 untuk slot kosong", login and login.ret)
check(login and login.time and login.zone, "S2C_Login punya time & zone")
check(not G_OfflineDB:isServerInitialized(1), "server masih dormant sebelum create")

r = send("C2S_Create", {name = "", type = 2})
local cr = find(r, "S2C_Create")
check(cr and cr.ret == RET.RET_OK and cr.uid == 10010001 and cr.sid == 1, "S2C_Create OK uid 10010001", cr and cr.uid)
check(G_OfflineDB:isServerInitialized(1), "SEA-1 aktif setelah create")
check(G_OfflineDB:getServerDay(1) == 1, "Server Day 1")
local acc = G_OfflineDB:getCurrentAccount()
check(acc and acc.role.base_id == 7002 and acc.role.camp == 2, "faksi 2 -> hero 7002")

r = send("C2S_Flush", {})
local order = {}
for _, x in ipairs(r) do order[#order + 1] = x.name end
local expected = {"S2C_GetUser", "S2C_GetCurrency", "S2C_GetRecover", "S2C_GetHero", "S2C_GetFormation",
    "S2C_GetItem", "S2C_GetFragment", "S2C_GetEquipment", "S2C_GetBattleResource", "S2C_GetDailyCount",
    "S2C_GetChapterList", "S2C_GetPetTowerData", "S2C_GetMultiDungeonFirstPassInfo", "S2C_SendArenaRankRewardClient", "S2C_GetArenaActRank", "S2C_GetUserGuild", "S2C_GetGuildBase",
    "S2C_SendSimpleMail", "S2C_GetMail", "S2C_GetRecharge", "S2C_GetSevenDaysData", "S2C_SevenDaysSignNotify", "S2C_GetActCheckin",
    "S2C_GetActLevelWelfareInfo", "S2C_GetActFund", "S2C_GetFirstRechargeAward",
    "S2C_ActGetRechargeAward", "S2C_GetOpenActInfo",
    "S2C_GetCustomActivityInfo", "S2C_GetActHero", "S2C_GetNewbieRedHeroData",
    "S2C_GetSevenGoodsData", "S2C_GetSevenCheckData", "S2C_GetFundsInfo", "S2C_GetCollectGodPassNum",
    "S2C_DailyGiftPkgInfo", "S2C_GetDesireInfo", "S2C_GetFirstGiftInfo", "S2C_GetWarOrderInfo",
    "S2C_GetLevelOrderInfo", "S2C_GetActLoginDiscount", "S2C_GetActLevelDiscount",
    "S2C_GetResourceBackData", "S2C_GetOptionalGiftInfo", "S2C_GetHotBagEnd",
    "S2C_GetShopInfo", "S2C_GetShopInfo", "S2C_GetShopInfo", "S2C_GetShopInfo", "S2C_GetShopInfo", "S2C_GetShopInfo",
    "S2C_GetFriendList", "S2C_OpObject", "S2C_GetActDinner", "S2C_GetHomeInfo", "S2C_GetDailyTaskInfo", "S2C_GetAchievementInfo",
    "S2C_GetArtifactSouls", "S2C_GetArtifact", "S2C_GetSupremeTreasure", "S2C_GetSilkbag",
    "S2C_GetResPhoto", "S2C_GetActiveHeroPhoto", "S2C_RecruitInfo", "S2C_SpecialDrawInfo",
    "S2C_ChaseStateNotify",
    "S2C_GetMountInfo", "S2C_GetMountDrawInfo", "S2C_GetMountEquipmentInfo", "S2C_AlchemyAll", "S2C_MountGameInfo",
    "S2C_GetPet", "S2C_GetPetFormation", "S2C_GetActivePetPhoto", "S2C_GetPetEquipmentInfo", "S2C_GetImmortalArtifactInfo",
    "S2C_GetMagicInfo", "S2C_GetAvatar", "S2C_GetActiveAvatarPhoto", "S2C_GetGodSoulInfo", "S2C_WizardGetInfo",
    "S2C_GetInstrument", "S2C_GetKeepsakeInfo", "S2C_GetKeepsakeSuitInfo",
    "S2C_Flush"}
    -- Batch 4: + BattleResource (equipment terpasang) & ChapterList
    -- Batch 5: + SendArenaRankRewardClient (Plan 13), UserGuild/GuildBase (Plan 14), SendSimpleMail (Plan 15)
    -- Batch 7: + 7-Day/Sign/FirstRecharge/CustomActivity (Plan 19), FriendList (Plan 20), OpObject koleksi (Plan 21)
local B5_OPTIONAL = {S2C_EnemyRespond = true, S2C_AddSimpleMail = true}
do
    local filtered = {}
    for _, n in ipairs(order) do if not B5_OPTIONAL[n] then filtered[#filtered + 1] = n end end
    order = filtered
end
check(table.concat(order, ",") == table.concat(expected, ","), "urutan paket Flush", table.concat(order, ","))
local user = find(r, "S2C_GetUser").user
check(user.id == 10010001 and user.change_name_count == 0 and user.skip_guide == 1, "user baru -> create_name")
check(user.fantasy_server == false and user.new_process == 0, "fantasy=false new_process=0")
local heros = find(r, "S2C_GetHero").heros
check(#heros == 1 and heros[1].base_id == 7002 and heros[1].isFirst == true, "1 hero utama")
local form = find(r, "S2C_GetFormation")
check(form.hero_ids[1] == heros[1].id and #form.hero_ids == 6, "formasi slot1 = hero utama")
check(find(r, "S2C_Flush").ret == RET.RET_OK, "S2C_Flush OK")

r = send("C2S_ChangeName", {name = "  Budi  "})
check(r[1] and r[1].name == "S2C_GetUser" and r[1].msg.user.name == "Budi", "GetUser nama baru dulu", r[1] and r[1].name)
check(find(r, "S2C_ChangeName").ret == RET.RET_OK, "S2C_ChangeName OK")
check(G_OfflineDB:getCurrentAccount().role.change_name_count == 1, "change_name_count=1")
r = send("C2S_UpdateGuideId", {guide_id = 701})
check(find(r, "S2C_UpdateGuideId").guide_id == 701, "UpdateGuideId")

-- ---------------------------------------------------------------- re-login
section("Login ulang slot terisi")
G_OfflineDB:clearCurrentSession()
r = send("C2S_Login", {token = tok, sid = 1})
login = find(r, "S2C_Login")
check(login.ret == RET.RET_OK and login.uid == 10010001, "S2C_Login ret=1")
r = send("C2S_Flush", {})
check(find(r, "S2C_GetUser").user.name == "Budi", "nama tersimpan")
check(#find(r, "S2C_GetHero").heros == 1, "hero tidak dobel saat login ulang")

-- ---------------------------------------------------------------- clone
section("Clone slot 1 -> slot 2")
G_OfflineDB:setSelectedSlot(1, 2)
G_OfflineDB:setPendingClone(1, 1)
G_OfflineDB:getAccount(1, 1).role.level = 25
r = send("C2S_Login", {token = G_OfflineDB.makeLoginToken(1, 2), sid = 1})
check(find(r, "S2C_Login").ret == RET.RET_NO_FIND_USER, "slot 2 kosong")
r = send("C2S_Create", {name = "", type = 4})
local a2 = G_OfflineDB:getAccount(1, 2)
check(a2 and a2.uid == 10010002, "uid slot 2")
check(a2 and a2.role.level == 25 and a2.role.base_id == 7002, "clone: level & hero sumber", a2 and a2.role.base_id)
check(a2 and a2.role.change_name_count == 0 and a2.cloned_from == 10010001, "clone minta nama baru")
check(G_OfflineDB:getPendingClone(1) == nil, "pending clone terpakai")

-- ---------------------------------------------------------------- DEV-31 & token salah
section("DEV-31 & validasi")
r = send("C2S_Login", {token = G_OfflineDB.makeLoginToken(31, 2), sid = 31})
check(find(r, "S2C_Login").ret == RET.RET_ERROR, "DEV-31 slot 2 ditolak")
r = send("C2S_Login", {token = G_OfflineDB.makeLoginToken(31, 1), sid = 31})
r = send("C2S_Create", {name = "", type = 1})
r = send("C2S_Flush", {})
local cur = {}
for _, c in ipairs(find(r, "S2C_GetCurrency").currencys) do cur[c.id] = c.num end
check(cur[1] == 9999999 and cur[3] == 999999999, "modal DEV-31")
check(G_OfflineDB:isFreepay(), "DEV-31 FREEPAY")
r = send("C2S_Login", {token = "rusak", sid = 99})
check(find(r, "S2C_Login").ret == RET.RET_ERROR, "token rusak ditolak")
r = send("C2S_Login", {token = G_OfflineDB.makeLoginToken(16, 1), sid = 16})
send("C2S_Create", {name = "", type = 3})
r = send("C2S_Flush", {})
check(find(r, "S2C_GetUser").user.fantasy_server == true, "SEA-16 fantasy_server=true")

-- ---------------------------------------------------------------- unhandled
section("C2S belum di-handle")
r = send("C2S_GetServerTime", {})
check(find(r, "S2C_GetServerTime") ~= nil, "GetServerTime dibalas")

-- ---------------------------------------------------------------- persistensi
section("Persistensi (instance baru membaca file)")
G_OfflineDB:flush()
local db2 = require("app.offline.OfflineDB").new()
check(db2:isServerInitialized(1) and db2:getAccountCount(1) == 2, "SEA-1: 2 akun tersimpan", db2:getAccountCount(1))
check(db2:getAccount(1, 1).name == "Budi", "nama tersimpan di file")
check(db2:getSelectedSlot(1) == 2, "slot terpilih tersimpan")
check(db2:isServerInitialized(31) and db2:isServerInitialized(16), "DEV-31 & SEA-16 aktif")
check(not db2:isServerInitialized(2), "SEA-2 tetap dormant (tanpa file)")

-- ---------------------------------------------------------------- Plan 4 lanjut: role list & helper
section("RoleListManager & ServerListDataHelper (setelah ada akun)")
G_ServerListManager:checkUpdateList()
local sig
G_RoleListManager.signal:add(function(x) sig = x end)
G_RoleListManager:checkUpdateList()
check(sig == nil, "signal role list TIDAK sinkron")
runScheduler()
check(sig == "success", "signal role list frame berikutnya")
check(#G_RoleListManager:getList() == 6, "6 akun di role list (4 uji + TEST-32/33)", #G_RoleListManager:getList())
check(G_RoleListManager:getOfflineAccountCount(1) == 2, "SEA-1 2 akun")
local sum = G_RoleListManager:getServerSummary(1)
check(sum and sum:getRole_name() == "Slot #2 [2/60]", "ringkasan mengikuti last_slot (Slot #2 [2/60])", sum and sum:getRole_name())
local sum31 = G_RoleListManager:getServerSummary(31)
check(sum31 and sum31:getRole_name() == "Slot #1 [1/1]", "ringkasan DEV-31", sum31 and sum31:getRole_name())
check(G_ServerListManager:getServerById(1):getStatus() == 1, "SEA-1 status NORMAL setelah aktif")

local Helper = require("app.scene.view.login.ServerListDataHelper")
local pages, titles = Helper.getServerDataList()
check(#pages == 4 and #titles == 4, "4 tab")
check(#pages[1] == 5 and #pages[2] == 15 and #pages[3] == 15 and #pages[4] == 3, "isi tab", #pages[1] .. "/" .. #pages[2] .. "/" .. #pages[3] .. "/" .. #pages[4])
local rec = Helper.getRecommendServerList()
check(#rec >= 1 and #rec <= 4, "rekomendasi 1..4", #rec)

-- ---------------------------------------------------------------- popup format
section("PopupOfflineAccountSlot (format teks)")
ccui = {Layout = {create = function() return {} end}}
local P = require("app.offline.ui.PopupOfflineAccountSlot")
check(P.formatSlotLine(3, nil) == "[Slot #3] -- Kosong (Buat Akun Baru) --", "baris kosong")
check(P.formatSlotLine(1, {name = "Budi", role = {level = 45, power = 12345678}}) == "[Slot #1] Budi (Lv.45 | CP: 12.3M)", "baris berisi",
    P.formatSlotLine(1, {name = "Budi", role = {level = 45, power = 12345678}}))
check(P.formatPower(999) == "999" and P.formatPower(1500000000) == "1.5B", "format CP")

-- ---------------------------------------------------------------- simpan semua pesan untuk validasi proto
local f = io.open(WRITABLE .. "/captured_s2c.json", "wb")
f:write(json.encode(ALL)); f:close()
print(string.format("\nHASIL: %d PASS, %d FAIL  (pesan S2C tersimpan: %d)", PASS, FAIL, #ALL))
os.exit(FAIL == 0 and 0 or 1)
