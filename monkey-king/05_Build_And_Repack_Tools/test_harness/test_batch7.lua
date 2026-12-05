-- Uji BATCH_7 (Plan 19-21): Event Scheduler & aktivitas, Sosial/Co-op, Gift Code & Title.
-- Jalankan: lua55 test_batch7.lua (HARNESS_WRITABLE = folder kosong)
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
local Sched = require("app.offline.OfflineEventScheduler")
local Engine = require("app.offline.OfflineBotEngine")
local AM = require("app.offline.handlers.ActivityAndMiniGameHandler")
local SC = require("app.offline.handlers.SocialAndCoopHandler")
local GC = require("app.offline.handlers.GiftCodeAndQoLHandler")
local RH = require("app.offline.handlers.RechargeHandler")
local GH = require("app.offline.handlers.GachaHandler")
GH.setSeed(4242)

local function send(name, msg)
    captured = {}
    G_OfflineRouter:handle(MessageIDConst["ID_" .. name], msg or {})
    runScheduler()
    return captured
end
local function find(list, name)
    for _, r in ipairs(list) do if r.name == name then return r.msg end end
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
local function code(c)
    tips = {}
    local out = send("C2S_GetGameGiftBag", {code_id = c})
    return find(out, "S2C_GetGameGiftBag"), out, tips[#tips]
end
local function payFree(acc, payId)
    DB:setFreepay(true, acc)
    captured = {}
    local ok = RH.confirmPay(require("app.config.pay").get(payId))
    runScheduler()
    return ok, captured
end

-- ============================================================== registrasi
section("Registrasi handler Batch 7")
for _, n in ipairs({"C2S_GetSevenDaysData", "C2S_SevenDaysReward", "C2S_SevenDaysShop", "C2S_SevenDaysSign",
                    "C2S_GetActCheckin", "C2S_ActCheckin", "C2S_ActReCheckin", "C2S_GetFirstRechargeAward",
                    "C2S_ActGetRechargeAward", "C2S_ActRechargeAward", "C2S_GetActFund", "C2S_ActFund", "C2S_BuyFund",
                    "C2S_GetActLevelWelfareInfo", "C2S_GetActLevelWelfareAward", "C2S_GainDailyLotteryEa", "C2S_GainDailyGiftKey",
                    "C2S_GetOpenActInfo", "C2S_GetOpenActAward",
                    "C2S_GetCustomActivityInfo", "C2S_ActNezhaEnter", "C2S_ActNezhaGacha", "C2S_ActNezhaLeave",
                    "C2S_GetFriendList", "C2S_FriendSendAndGet", "C2S_FriendPresent", "C2S_GetFriendPresent",
                    "C2S_RecommandFriend", "C2S_AddFriend", "C2S_DelFriend", "C2S_CreateTeam", "C2S_TeamOpReady",
                    "C2S_GetTerritory", "C2S_AttackTerritory", "C2S_PatrolTerritory", "C2S_GetPatrolAward",
                    "C2S_TerritoryForHelp", "C2S_GetTerritoryRiotAward", "C2S_GetTerritoryForHelp",
                    "C2S_GetGameGiftBag", "C2S_EquipTitle", "C2S_ClearTitleRedPoint", "C2S_ChangeHeadFrame",
                    "C2S_ClearHeadFrameRedPoint", "C2S_GetActList"}) do
    check(G_OfflineRouter:hasHandler(MessageIDConst["ID_" .. n]), n .. " terdaftar")
end

-- ============================================================== Plan 19: scheduler
section("Plan 19: katalog & rotasi mingguan")
check(#Sched.EVENTS >= 74, "74+ event terbatas", #Sched.EVENTS)
local covered = {}
for c = 0, Sched.totalCycles() - 1 do
    local list = Sched.getCycleEvents(c)
    check(#list == Sched.PER_CYCLE, "siklus " .. c .. " berisi " .. Sched.PER_CYCLE .. " event")
    for _, e in ipairs(list) do covered[e.key] = true end
end
local nCovered = 0
for _ in pairs(covered) do nCovered = nCovered + 1 end
check(nCovered == #Sched.EVENTS, "semua event muncul bergiliran dalam 1 putaran rotasi", nCovered)
local kinds = {}
for _, e in ipairs(Sched.EVENTS) do kinds[e.kind] = (kinds[e.kind] or 0) + 1 end
check((kinds.minigame or 0) >= 11 and (kinds.hero_gacha or 0) >= 6 and (kinds.pay or 0) >= 6 and (kinds.festival or 0) >= 6,
      "gratis & berbayar: minigame/hero_gacha/pay/festival ada")

local a1 = makeAccount(1, 1, 1, "Budi")
local act0, cyc0 = Sched.getActiveEvents(1)
check(#act0 == Sched.PER_CYCLE and cyc0 == 0, "Server Day 1 -> siklus #0, 6 event aktif")
check(act0[1].start_time <= DB:getServerTime(1) and act0[1].end_time > DB:getServerTime(1), "jendela waktu siklus mencakup jam server")
DB:advanceServerDay(1, 7)
local act1, cyc1 = Sched.getActiveEvents(1)
check(cyc1 == 1 and act1[1].key ~= act0[1].key, "NEXTDAY +7 -> rotasi berganti ke siklus #1")
local dev = makeAccount(31, 1, 2, "Dev")
check(#Sched.getActiveEvents(31) == #Sched.EVENTS, "DEV-31: semua event aktif")
check(Sched.getActiveEvents(2) and #Sched.getActiveEvents(2) == Sched.PER_CYCLE, "server lain tetap 6 event")
a1 = login(1, 1)

section("Plan 19: Banner Emas Nezha (forced EVENT_NEZHA_GOLD) + DrawActiveInfo")
local gr, _, t = code("EVENT_NEZHA_GOLD")
check(gr and gr.ret == RET.RET_OK and t:find("Banner Emas Nezha"), "Gift Code EVENT_NEZHA_GOLD", t)
local banner = Sched.getMainBanner(1)
check(banner and banner.base_id > 0 and banner.golden, "hero spotlight emas siklus ini", banner and banner.base_id)
local out = send("C2S_GetCustomActivityInfo", {})
local ca = find(out, "S2C_GetCustomActivityInfo")
local hasGacha = false
for _, d in ipairs(ca and ca.drawActive or {}) do if d.act_id == 4 and d.end_time > DB:getServerTime(1) then hasGacha = true end end
check(ca and ca.ret == RET.RET_OK and hasGacha, "drawActive act_id 4 (Gacha) terbuka")
out = send("C2S_ActNezhaEnter", {})
local ne = find(out, "S2C_ActNezhaEnter")
check(ne and ne.ret == RET.RET_OK and ne.hero_id == banner.base_id and ne.acd_data.end_time > 0, "ActNezhaEnter -> hero event")
Inv.add(a1, nil, 5, 1, 5000)
local jadeNz = Inv.getCurrency(a1, 1)
out = send("C2S_ActNezhaGacha", {pray_count = 10, pray_type = 3})
local ng = find(out, "S2C_ActNezhaGacha")
check(ng and ng.ret == RET.RET_OK and #ng.awards == 10 and ng.user_info.pray_count == 10, "ActNezhaGacha 10x (仙玉)")
check(Inv.getCurrency(a1, 1) == jadeNz - AM.NEZHA_JADE_TEN, "biaya 10x = " .. AM.NEZHA_JADE_TEN)
out = send("C2S_ActNezhaGacha", {pray_count = 1, pray_type = 1})
check(find(out, "S2C_ActNezhaGacha").ret == RET.RET_OK, "doa gratis harian")
out = send("C2S_ActNezhaGacha", {pray_count = 1, pray_type = 1})
check(find(out, "S2C_ActNezhaGacha").ret ~= RET.RET_OK, "doa gratis 2x ditolak")
local op = Inv.newOp(a1)
local bw = GH.drawBanner(a1, op, "golden", 80, {top_id = banner.base_id})
local gotSpot = false
for _, a in ipairs(bw) do if a.value == banner.base_id then gotSpot = true end end
check(gotSpot, "pity 80 -> hero spotlight event")

section("Plan 19: bot ikut gacha event (formasi + pajangan + RollNotice)")
Engine.clearCache(1)
local cache = Engine.getServerBots(1)
local inLineup, display, lineupOk = 0, 0, true
for _, b in ipairs(cache.sorted) do
    if #b.event_heroes > 0 then
        inLineup = inLineup + 1
        local found = false
        for _, h in ipairs(b.heroes) do if h.base_id == b.event_heroes[1] then found = true end end
        lineupOk = lineupOk and found
    end
    if #b.limit_heros > #b.event_heroes then display = display + 1 end
end
check(inLineup > 0 and lineupOk, "bot kompetitif memasang hero event di formasi", inLineup)
check(display > 0, "bot kolektor memajang hero event (limit_heros)", display)
local owner
for _, b in ipairs(cache.sorted) do if #b.event_heroes > 0 then owner = b break end end
out = send("C2S_GetUserDetailInfo", {user_id = owner.uid})
local ud = find(out, "S2C_GetUserDetailInfo")
check(ud and #ud.limit_heros >= 1 and ud.limit_heros[1] == owner.limit_heros[1], "Inspect bot: limit_heros = hero event")
local Gen = require("app.offline.OfflineRollNoticeGenerator")
local rseq = {0.1, 0.0, 0.5}
local ri = 0
local function rnd() ri = ri + 1; return rseq[(ri - 1) % #rseq + 1] end
local content = Gen.composeContent({kind = "bot", uid = owner.uid, sid = 1, name = owner.name, officer_level = 1,
    heroes = owner.heroes, power_rank = 500, bot = owner}, 8, rnd)
local owned = false
for _, id in ipairs(owner.limit_heros) do if content and content.event_hero == id then owned = true end end
check(content and owned, "RollNotice event hanya mengumumkan hero yang benar-benar dimiliki bot")

section("Plan 19: 7-Day Carnival")
out = send("C2S_GetSevenDaysData", {})
local sd = find(out, "S2C_GetSevenDaysData")
check(sd and sd.ret == RET.RET_OK and #sd.tasks > 10 and sd.reward_time == 8, "GetSevenDaysData", sd and #sd.tasks)
check(sd.current_day == 8, "umur akun 8 hari (dibuat hari 1, NEXTDAY +7)", sd.current_day)
local tcfg = require("app.config.seven_days_task")
local loginTask, levelTask
for i = 1, tcfg.length() do
    local c = tcfg.indexOf(i)
    if c.task_type == 10201 and c.day == 1 and not loginTask then loginTask = c end
    if c.task_type == 100101 and c.task_value_1 >= 20 and not levelTask then levelTask = c end
end
out = send("C2S_SevenDaysReward", {id = loginTask.id})
local sr = find(out, "S2C_SevenDaysReward")
check(sr and sr.ret == RET.RET_OK and #sr.awards >= 1 and find(out, "S2C_UpdateSevenDaysInfo"), "klaim tugas login hari 1")
out = send("C2S_SevenDaysReward", {id = loginTask.id})
check(find(out, "S2C_SevenDaysReward").ret ~= RET.RET_OK, "klaim 2x ditolak")
out = send("C2S_SevenDaysReward", {id = levelTask.id})
check(find(out, "S2C_SevenDaysReward").ret ~= RET.RET_OK, "tugas level belum tercapai ditolak")
a1.role.level = levelTask.task_value_1
out = send("C2S_SevenDaysReward", {id = levelTask.id})
check(find(out, "S2C_SevenDaysReward").ret == RET.RET_OK, "tugas level tercapai -> OK")
a1.role.level = 1

section("Plan 19: 7-Day Sign & Monthly Sign-in")
out = send("C2S_SevenDaysSign", {id = 1})
local ss = find(out, "S2C_SevenDaysSign")
check(ss and ss.ret == RET.RET_OK and #ss.awards >= 1, "SevenDaysSign hari 1")
local s7n = AM.buildSign7Notify(a1)
check(s7n and s7n.id == 1 and s7n.show_hero == "4502|2502|1502|3502", "SevenDaysSign hari 1 bitmask=1 (2^0) & show_hero terisi", s7n and s7n.id)
check(find(send("C2S_SevenDaysSign", {id = 1}), "S2C_SevenDaysSign").ret ~= RET.RET_OK, "SevenDaysSign 2x ditolak")
out = send("C2S_ActCheckin", {})
local ck = find(out, "S2C_ActCheckin")
check(ck and ck.ret == RET.RET_OK and ck.day == 0 and #ck.reward >= 1, "ActCheckin hari ke-1 (0-indexed day=0)")
check(find(send("C2S_ActCheckin", {}), "S2C_ActCheckin").ret ~= RET.RET_OK, "ActCheckin 2x ditolak")
local gc = find(send("C2S_GetActCheckin", {}), "S2C_GetActCheckin")
check(gc and gc.checkin_count == 1 and gc.checkin_day[1] == 3 and gc.checkin_day[2] == 0, "GetActCheckin: hari ke-1 status 3 (sudah), hari ke-2 status 0")

section("Plan 19: First Recharge & Accumulate Pay (data Batch 6)")
local fr = find(send("C2S_GetFirstRechargeAward", {}), "S2C_GetFirstRechargeAward")
check(fr and fr.ret == RET.RET_OK and #fr.groups > 0 and fr.charge_num == 0, "First Recharge sebelum top-up")
local fp1
for _, g in ipairs(fr.groups) do
    local c = require("app.config.first_pay").get(g.id)
    if c.day == 1 and c.charge <= 30 and not fp1 then fp1 = c end
end
check(find(send("C2S_ActRechargeAward", {record = fp1.id, types = 0}), "S2C_ActRechargeAward").ret ~= RET.RET_OK,
      "klaim first pay sebelum top-up ditolak")
local okPay, payOut = payFree(a1, 10002)  -- 30 RMB
check(okPay and find(payOut, "S2C_GetFirstRechargeAward") and find(payOut, "S2C_ActGetRechargeAward"), "top-up -> push aktivitas")
out = send("C2S_ActRechargeAward", {record = fp1.id, types = 0})
local ra = find(out, "S2C_ActRechargeAward")
check(ra and ra.ret == RET.RET_OK and #ra.rewrad >= 1 and ra.types == 0, "klaim First Recharge hari 1")
out = send("C2S_ActRechargeAward", {record = 1, types = 1})
ra = find(out, "S2C_ActRechargeAward")
check(ra and ra.ret == RET.RET_OK and #ra.record == 1 and ra.record[1].Key == 1, "klaim Accumulate Pay tier 6 RMB")
check(find(send("C2S_ActRechargeAward", {record = 4, types = 1}), "S2C_ActRechargeAward").ret ~= RET.RET_OK,
      "tier 200 RMB belum tercapai")
local gu = find(send("C2S_Flush", {}), "S2C_GetUser")
check(gu and gu.user.recharge_fake_total == 30, "S2C_GetUser.recharge_fake_total (AccumulatePayData)")

section("Plan 19: Growth Fund, Level Gift, OpenAct")
out = send("C2S_BuyFund", {group = 1})
check(find(out, "S2C_BuyFund").ret == RET.RET_OK, "BuyFund grup 1 (FREEPAY -> pay id act_fund_group)")
local af = find(send("C2S_GetActFund", {}), "S2C_GetActFund")
check(af and #af.group == 1 and af.group[1] == 1, "grup fund tercatat")
check(find(send("C2S_ActFund", {id = 1010}), "S2C_ActFund").ret == RET.RET_OK, "klaim fund level 0")
check(find(send("C2S_ActFund", {id = 1016}), "S2C_ActFund").ret ~= RET.RET_OK, "fund level 50 belum")
check(find(send("C2S_ActFund", {id = 1010}), "S2C_ActFund").ret ~= RET.RET_OK, "fund 2x ditolak")
check(find(send("C2S_GetActLevelWelfareAward", {id = 1}), "S2C_GetActLevelWelfareAward").ret ~= RET.RET_OK, "level gift Lv10 belum")
a1.role.level = 10
local lw = find(send("C2S_GetActLevelWelfareAward", {id = 1}), "S2C_GetActLevelWelfareAward")
check(lw and lw.ret == RET.RET_OK and #lw.awards == 3, "level gift gratis Lv10")
local li = find(send("C2S_GetActLevelWelfareInfo", {}), "S2C_GetActLevelWelfareInfo")
check(li and #li.welfares >= 1 and li.ids[1] == 1, "level gift berbayar terbuka 48 jam + id gratis terklaim")
local paid = require("app.config.act_level_welfare").get(2)
local itemB = Inv.getAmount(a1, paid.type2, paid.value2)
payFree(a1, paid.price_value)
check(Inv.getAmount(a1, paid.type2, paid.value2) == itemB + paid.size2, "beli level gift berbayar -> isi paket")
a1.role.level = 1
local oa = find(send("C2S_GetOpenActInfo", {}), "S2C_GetOpenActInfo")
check(oa and oa.data.gaChaNum >= 11, "OpenAct gaChaNum = total recruit", oa and oa.data.gaChaNum)
local gb = find(send("C2S_GetOpenActAward", {actID = 3, idx = 1}), "S2C_GetOpenActAward")
check(gb and gb.ret == RET.RET_OK and #gb.awards >= 1, "gachaBack 30x tercapai (doa Nezha ikut dihitung)", oa.data.gaChaNum)
check(find(send("C2S_GetOpenActAward", {actID = 3, idx = 1}), "S2C_GetOpenActAward").ret ~= RET.RET_OK, "gachaBack 2x ditolak")
local ds = find(send("C2S_GetOpenActAward", {actID = 5, idx = 1}), "S2C_GetOpenActAward")
check(ds and ds.ret ~= RET.RET_OK, "dayspay 68 RMB belum")
payFree(a1, 10003)
ds = find(send("C2S_GetOpenActAward", {actID = 5, idx = 1}), "S2C_GetOpenActAward")
check(ds and ds.ret == RET.RET_OK and #ds.awards >= 1, "dayspay 68 RMB tercapai", a1.role.recharge_total)
DB:setFreepay(false, a1)

section("Plan 19: Mini-Game Arcade -> Voucher + Jade")
local v0 = DB:getVoucherBalance(a1)
local awards, voucher, left = AM.playMiniGame(nil, a1, "fishing", 100, {force = true})
check(awards and voucher == AM.MINIGAME_VOUCHER_MAX and left == 2, "skor 100 -> $2 voucher", voucher)
check(math.abs(DB:getVoucherBalance(a1) - v0 - 2) < 0.001, "Saldo Voucher bertambah")
AM.playMiniGame(nil, a1, "fishing", 0, {force = true})
AM.playMiniGame(nil, a1, "fishing", 0, {force = true})
local x, why = AM.playMiniGame(nil, a1, "fishing", 0, {force = true})
check(x == nil and why == "limit", "maks 3 main berhadiah per hari")
check(AM.playMiniGame(nil, dev, "pushBox", 50) ~= nil, "DEV-31: mini-game selalu aktif")
check(select(2, AM.playMiniGame(nil, DB:getAccount(1, 1), "unknownGame", 1)) == "unknown", "mini-game asing ditolak")

-- ============================================================== Plan 20
section("Plan 20: Teman & Stamina harian")
local a2 = makeAccount(1, 2, 3, "Citra")
a1 = login(1, 1)
local fl = find(send("C2S_GetFriendList", {}), "S2C_GetFriendList")
local hasUser, botCount = false, 0
for _, f in ipairs(fl.friend) do
    if f.id == a2.uid then hasUser = true end
    if DB.isBotUid(f.id) then botCount = botCount + 1 end
end
check(fl.ret == RET.RET_OK and hasUser and botCount == SC.BOT_FRIENDS, "teman = akun User lain + 15 Bot Sahabat", botCount)
check(fl.friend[1].getpresent == true and fl.friend[1].present == true, "teman otomatis mengirim stamina")
local sp0 = Inv.getAmount(a1, 5, 5)
out = send("C2S_FriendSendAndGet", {id = 0})
local sg = find(out, "S2C_FriendSendAndGet")
check(sg and #sg.send_uids == #fl.friend and #sg.get_uids == #fl.friend, "kirim & klaim semua sekali tekan")
check(Inv.getAmount(a1, 5, 5) == sp0 + SC.FRIEND_GIFT_SPIRIT * #fl.friend, "stamina (精力) bertambah")
check((a1.modules.daily_stats.friend_present or 0) == #fl.friend, "Daily Quest teman tercatat")
check(find(send("C2S_GetFriendPresent", {id = 0}), "S2C_GetFriendPresent").ret ~= RET.RET_OK, "klaim ulang hari sama ditolak")
DB:advanceServerDay(1, 1)
a1 = login(1, 1)
fl = find(send("C2S_GetFriendList", {}), "S2C_GetFriendList")
check(fl.friend[1].getpresent == true and fl.get_present_num == 0, "hari baru: stamina teman datang lagi")
local rec = find(send("C2S_RecommandFriend", {}), "S2C_RecommandFriend")
check(rec and rec.ret == RET.RET_OK and #rec.friends > 0, "RecommandFriend (bot CP dekat)")

section("Plan 20: Co-op tanpa matchmaking")
out = send("C2S_CreateTeam", {team_type = 1, team_target = 0})
local ct = find(out, "S2C_CreateTeam")
check(ct and ct.ret == RET.RET_OK and #ct.team.team.members == SC.TEAM_SIZE, "slot rekan terisi penuh", ct and #ct.team.team.members)
local allReady, hasA2 = true, false
for _, m in ipairs(ct.team.team.members) do
    allReady = allReady and m.isReady
    if m.user.user_id == a2.uid then hasA2 = true end
end
check(allReady and hasA2, "semua siap; akun User lain jadi rekan pertama")
check(find(out, "S2C_UpdateTeamInfo") ~= nil, "S2C_UpdateTeamInfo dikirim")

section("Plan 20: Patroli Wilayah & Bantuan Kerusuhan")
out = send("C2S_AttackTerritory", {id = 1})
check(find(out, "S2C_AttackTerritory").ret == RET.RET_OK, "buka kota 1")
check(find(send("C2S_AttackTerritory", {id = 3}), "S2C_AttackTerritory").ret ~= RET.RET_OK, "kota 3 butuh kota 2")
out = send("C2S_PatrolTerritory", {patrols = {{id = 1, patrol_type = 1}}})
local pt = find(out, "S2C_PatrolTerritory")
check(pt and pt.patrolRets[1].ret == RET.RET_OK and #pt.patrolRets[1].territory.patrol_events >= 2, "patroli 4 jam + event")
local riotId
for _, e in ipairs(pt.patrolRets[1].territory.patrol_events) do if e.event_type == SC.RIOT_EVENT_TYPE then riotId = e.id end end
check(riotId ~= nil, "ada kerusuhan (event_type 100)")
check(find(send("C2S_GetTerritoryRiotAward", {event_id = riotId}), "S2C_GetTerritoryRiotAward").ret ~= RET.RET_OK,
      "kerusuhan belum diredam -> belum bisa klaim")
out = send("C2S_TerritoryForHelp", {event_id = riotId})
check(find(out, "S2C_TerritoryForHelp").ret == RET.RET_OK, "Minta Bantuan -> instan")
local tt = find(out, "S2C_GetTerritory")
local repressed
for _, e in ipairs(tt.territorys[1].patrol_events) do if e.id == riotId then repressed = e end end
check(repressed and repressed.is_repress and #repressed.assisters == SC.ASSIST_NUMS, "diredam 2 teman/guild lokal")
local rr = find(send("C2S_GetTerritoryRiotAward", {event_id = riotId}), "S2C_GetTerritoryRiotAward")
check(rr and rr.ret == RET.RET_OK and #rr.awards >= 1, "hadiah kerusuhan cair")
check(find(send("C2S_GetPatrolAward", {id = 1}), "S2C_GetPatrolAward").ret ~= RET.RET_OK, "patroli belum selesai")
DB:advanceServerDay(1, 1)
a1 = login(1, 1)
local pa = find(send("C2S_GetPatrolAward", {id = 1}), "S2C_GetPatrolAward")
check(pa and pa.ret == RET.RET_OK and #pa.awards >= 1 and #pa.other_awards >= 1, "hadiah patroli + event")

section("Plan 20: Mercenary (pinjam hero Akun Utama)")
local Login = require("app.offline.handlers.LoginHandler")
local strong = Inv.createHero(a1, 1508, nil)
strong.level, strong.rank_lv, strong.power = 80, 7, 999999
a2 = login(1, 2)
local mres, mtext = code("MERCENARY")
local merc
for _, h in pairs(a2.modules.heroes.list) do if h.mercenary_of then merc = h end end
check(mres and mres.ret == RET.RET_OK and merc and merc.base_id == 1508 and merc.level == 80 and merc.mercenary_of == a1.uid,
      "hero terkuat Akun Utama dipinjam", mtext)
code("MERCENARY")
local n = 0
for _, h in pairs(a2.modules.heroes.list) do if h.mercenary_of then n = n + 1 end end
check(n == 1, "pinjaman lama diganti (maks 1)")

-- ============================================================== Plan 21
section("Plan 21: Gift Code console")
a1 = login(1, 1)
local res = code("TIDAKADA")
check(res and res.ret ~= RET.RET_OK, "kode asing ditolak")
res = code("freepay_on")
check(res.ret == RET.RET_OK and DB:isFreepay(a1), "FREEPAY_ON (huruf kecil OK)")
code("FREEPAY_OFF")
check(not DB:isFreepay(a1), "FREEPAY_OFF")
code("BOT_OFF")
check(not Engine.isBotVisible(), "BOT_OFF")
code("BOT_ON")
check(Engine.isBotVisible(), "BOT_ON")
code("RATE_5X")
check(DB:getSetting("gacha_rate_mult") == 5, "RATE_5X")
code("RATE_ORI")
code("FPS_120")
check(DB:getSetting("fps") == 120, "FPS_120")
local day1, day2 = DB:getServerDay(1), DB:getServerDay(2)
local nd, ndOut, ndTip = code("NEXTDAY")
check(nd.ret == RET.RET_OK and DB:getServerDay(1) == day1 + 1 and DB:getServerDay(2) == day2, "NEXTDAY hanya server aktif", ndTip)
check(find(ndOut, "S2C_GetServerTime") and find(ndOut, "S2C_GetUser"), "NEXTDAY sinkron jam server & user")
code("NEXTDAY_2")
check(DB:getServerDay(1) == day1 + 3, "NEXTDAY_2 -> +2 hari")
local j0 = Inv.getCurrency(a1, 1)
res = code("JADE88888")
check(res.ret == RET.RET_OK and #res.awards == 1 and Inv.getCurrency(a1, 1) == j0 + 88888, "JADE88888")
check(code("JADE88888").ret ~= RET.RET_OK, "kode standar 1x per akun")
local vb = DB:getVoucherBalance(a1)
code("VOUCHER100")
check(DB:getVoucherBalance(a1) == vb + 100, "VOUCHER100")
res = code("HERO_1508")
check(res.ret == RET.RET_OK and res.awards[1].type == 1, "Peti Pilihan HERO_<id>")
res, out = code("SKIN_101")
local opSkin = find(out, "S2C_OpObject")
check(res.ret == RET.RET_OK and opSkin and opSkin.skin and opSkin.skin.insert[1].base_id == 101, "SKIN_<id> -> OpObject.skin")
res, out = code("PET_3001")
check(find(out, "S2C_OpObject").pet ~= nil, "PET_<id> -> OpObject.pet")
res, out = code("MOUNT_1")
check(find(out, "S2C_OpObject").mount ~= nil, "MOUNT_<id> -> OpObject.mount")
res, out = code("SOUL_1")
check(find(out, "S2C_OpObject").battleSoul ~= nil, "SOUL_<id> -> OpObject.battleSoul")
res, out = code("SILKBAG_1")
check(find(out, "S2C_OpObject").silkbag ~= nil, "SILKBAG_<id> -> OpObject.silkbag")
local el, _, elTip = code("EVENT_LIST")
check(el.ret == RET.RET_OK and elTip:find("Siklus"), "EVENT_LIST", elTip)
code("EVENT_RESET")
local pl, _, plTip = code("PLAY_PUSHBOX_80")
check(pl.ret == RET.RET_OK and plTip:find("Voucher"), "PLAY_<GAME>_<skor>", plTip)
local hp = code("HELP")
check(hp.ret == RET.RET_OK, "HELP")
local a3 = makeAccount(1, 3, 2, "Dedi")
code("CLONE_1")
check(DB:getAccount(1, 3).role.recharge_total == 0 and DB:getAccount(1, 3).cloned_from == a1.uid, "CLONE_1 ke akun aktif")

section("Plan 21: Title & Head Frame User")
a1 = login(1, 1)
local tf0 = find(send("C2S_Flush", {}), "S2C_OpObject")
check(tf0 and tf0.head_frame and tf0.head_frame.insert[1].id == 1, "Flush: OpObject head_frame (default 1)")
out = send("C2S_EquipTitle", {id = 9})
check(find(out, "S2C_EquipTitle").ret ~= RET.RET_OK, "Title belum dimiliki ditolak")
Engine.clearTitleCache(1)
HTpow = require("app.offline.handlers.HeroAndTeamHandler")
HTpow.recalcPower(a1)
local p0 = a1.role.power
res, out = code("TITLE_ALL")
local tfc = Inv.titleFrame(a1)
local nt, nf = 0, 0
for _ in pairs(tfc.titles) do nt = nt + 1 end
for _ in pairs(tfc.frames) do nf = nf + 1 end
check(nt == 118 and nf == 61, "TITLE_ALL: 118 Title & 61 Head Frame", nt .. "/" .. nf)
check(a1.role.power > p0, "bonus stat Title menaikkan CP", p0 .. "->" .. a1.role.power)
check(a1.modules.growth.title_pct > 0 and a1.modules.growth.title_pct <= 0.3, "growth.title_pct (cap 30%)")
out = send("C2S_EquipTitle", {id = 9})
local et = find(out, "S2C_EquipTitle")
local opT = find(out, "S2C_OpObject")
check(et and et.ret == RET.RET_OK and et.cur_id == 9 and a1.role.title == 9 and opT.title.cur_title == 9, "EquipTitle 9")
out = send("C2S_ChangeHeadFrame", {id = 6})
check(find(out, "S2C_ChangeHeadFrame").cur_id == 6 and a1.role.head_frame_id == 6, "ChangeHeadFrame 6")
out = send("C2S_ClearTitleRedPoint", {title_ids = {9}})
check(find(out, "S2C_ClearTitleRedPoint").ret == RET.RET_OK and not tfc.red_titles["9"], "ClearTitleRedPoint")
send("C2S_ClearHeadFrameRedPoint", {head_frame_ids = {}})
check(next(tfc.red_frames) == nil, "ClearHeadFrameRedPoint semua")
local opMail = Inv.newOp(a1)
local fresh = makeAccount(1, 4, 1, "Eka")
local fop = Inv.newOp(fresh)
Inv.add(fresh, fop, 32, 11, 1)
captured = {}
Inv.flush(G_OfflineRouter, fop)
runScheduler()
check(find(captured, "S2C_TitleFrameNotify") and find(captured, "S2C_OpObject").title.insert[1].id == 11,
      "award TYPE_TITLE 32 -> OpObject.title + S2C_TitleFrameNotify")

section("Plan 21: Title progresif 1.000 bot")
a1 = login(1, 1)
for _, a in pairs(DB:getAccounts(1)) do a.role.power = 1 end
Engine.clearCache(1); Engine.clearTitleCache(1)
cache = Engine.getServerBots(1)
local top = cache.sorted[1]
local tTop = Engine.getTitleFrame(top.uid)
check(tTop == 9 or Engine.titleBetter(tTop, 9) or tTop == 9, "bot #1 CP memakai Title >= 'Mencapai Puncak'", tTop)
local info = Engine.getBotTitleInfo(top)
local has9 = false
for _, id in ipairs(info.earned) do if id == 9 then has9 = true end end
check(has9, "bot #1 CP memperoleh Title 9")
local second = cache.sorted[5]
local i2 = Engine.getBotTitleInfo(second)
local has10 = false
for _, id in ipairs(i2.earned) do if id == 10 then has10 = true end end
check(has10, "bot #5 CP memperoleh Title 10 (Power Top 10)")
local weak = cache.sorted[cache.count]
check(Engine.getBotTitleInfo(weak).frame >= 1, "bot lemah tetap punya Head Frame default")
-- User menyalip #1 CP
a1.role.power = top.power * 10
Engine.clearTitleCache(1)
info = Engine.getBotTitleInfo(top)
has9 = false
for _, id in ipairs(info.earned) do if id == 9 then has9 = true end end
check(not has9 and info.title ~= 9, "disalip User -> bot kehilangan Title 9, turun ke Title berikutnya", info.title)
local gr2 = find(send("C2S_GetRank", {rank_type = 2}), "S2C_GetRank")
local botTitled = false
for _, rk in ipairs(gr2.ranks) do
    if DB.isBotUid(rk.user_info.user_id) and rk.user_info.title > 0 then botTitled = true end
end
check(gr2.ranks[1].user_info.user_id == a1.uid and gr2.ranks[1].user_info.title == 9, "Leaderboard: User #1 dengan Title 9")
check(botTitled, "Leaderboard: Title bot asli (bukan 0)")
local bi = find(send("C2S_GetUserBaseInfo", {user_id = top.uid}), "S2C_GetUserBaseInfo")
check(bi and bi.title_id == info.title and bi.head_frame_id == info.frame, "Inspect bot: title_id & head_frame_id")
local at = find(send("C2S_GetArenaTopInfo", {}), "S2C_GetArenaTopInfo")
local anyTitle = false
for _, u in ipairs(at.user_list) do if u.title > 0 then anyTitle = true end end
check(anyTitle, "Arena Top: Title tampil")

section("Plan 21: Jam event 24 jam & Mid-Grind")
local rows = GC.applyAllDayWindows(true)
check(#rows >= 4, "World Boss/Country Boss/Kuis/Balap/Makan dibuka sepanjang hari", #rows)
local actNew = require("app.config.activityNew")
local wb
for i = 1, actNew.length() do
    local r = actNew.indexOf(i)
    if r.function_id == "WORLD_BOSS" and r.open == 1 then wb = r end
end
check(wb and wb.stage_value1 == GC.ALLDAY_WINDOW, "WORLD_BOSS stage 04:00-27:59", wb and wb.stage_value1)
local al = find(send("C2S_GetActList", {}), "S2C_GetActList")
check(al and al.ret == RET.RET_OK and #al.actObjs >= 3 and al.actObjs[1].openState == 1, "GetActList: event terbuka")
local okFC, FC = pcall(require, "app.utils.logic.FunctionCheck")
if okFC and FC.getLevelInfo then
    local fl = require("app.config.function_level")
    local sample
    for i = 1, fl.length() do
        local r = fl.indexOf(i)
        if r.level >= 50 then sample = r break end
    end
    local p = FC.getLevelInfo(sample.function_id)
    local expectedLv = (sample.level <= 20) and sample.level or (20 + math.ceil((sample.level - 20) / 2))
    check(p.level == expectedLv, "function_level Smart Tiered Curve ~50%", sample.level .. "->" .. p.level)
    check(p.description == sample.description, "field lain tetap asli")
    code("FUNC_ORI")
    check(FC.getLevelInfo(sample.function_id).level == sample.level, "FUNC_ORI -> syarat asli")
    code("FUNC_HALF")
else
    print("  (FunctionCheck tidak termuat di harness: " .. tostring(FC) .. ")")
end

-- ---------------------------------------------------------------- simpan pesan untuk validasi proto
local out2 = io.open(WRITABLE .. "/captured_s2c.json", "wb")
out2:write(json.encode(ALL)); out2:close()
print(string.format("\nHASIL: %d PASS, %d FAIL  (pesan S2C tersimpan: %d)", PASS, FAIL, #ALL))
os.exit(FAIL == 0 and 0 or 1)
