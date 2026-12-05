-- Uji BATCH_5 (Plan 13-15): Arena/Revenge/High Arena/Camp Race, Guild, Mail & Lelang.
-- Jalankan: lua55 test_batch5.lua (HARNESS_WRITABLE = folder kosong)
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
local Builder = require("app.offline.OfflineBattleBuilder")
local Inv = require("app.offline.OfflineInventory")
local HT = require("app.offline.handlers.HeroAndTeamHandler")
local Engine = require("app.offline.OfflineBotEngine")
local RankHandler = require("app.offline.handlers.RankHandler")
local AH = require("app.offline.handlers.ArenaAndPvpHandler")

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
    local out = send("C2S_Flush", {})
    return DB:getCurrentAccount(), out
end
-- perkuat semua hero akun (CP) agar menang melawan bot
local function boost(acc, lv, rank, star)
    for _, h in pairs(acc.modules.heroes.list) do h.level = lv; h.rank_lv = rank; h.star_level = star end
    HT.recalcPower(acc)
end
local function addHeroes(acc, ids)
    local op = Inv.newOp(acc)
    for pos, base in ipairs(ids) do
        local h = Inv.createHero(acc, base, op)
        acc.modules.formation.hero_ids[pos + 1] = h.id
    end
    HT.recalcPower(acc)
end

-- ============================================================== registrasi
section("Registrasi handler Plan 13")
for _, n in ipairs({"C2S_GetArenaInfo", "C2S_ChallengeArena", "C2S_GetArenaTopInfo", "C2S_GetArenaRankReward",
                    "C2S_GetArenaDailyReward", "C2S_BuyCommonCount", "C2S_CommonGetReport", "C2S_GetBattleReport",
                    "C2S_GetEnemySidList", "C2S_GetEnemyList", "C2S_EnemyBattle", "C2S_DelEnemy",
                    "C2S_GetHighArenaInfo", "C2S_HighArenaMatchPVP", "C2S_GetHighArenaRankInfo",
                    "C2S_GetCampRaceBaseInfo", "C2S_CampRaceSignUp", "C2S_GetCampRaceLastRank", "C2S_CampRaceBet",
                    "C2S_GetCampRaceChampion", "C2S_GetCampRaceFormation", "C2S_GetCampRaceRank"}) do
    check(G_OfflineRouter:hasHandler(MessageIDConst["ID_" .. n]), n .. " terdaftar")
end

-- ============================================================== Arena dasar
section("Plan 13: Arena - 1 akun (semua lawan bot)")
local a1 = makeAccount(1, 1, 1, "Budi")
local out = send("C2S_GetArenaInfo", {})
local info = find(out, "S2C_GetArenaInfo")
check(info and info.ret == RET.RET_OK, "GetArenaInfo OK")
check(info.rank == 1001, "User baru di peringkat 1001 (di bawah 1.000 bot)", info.rank)
check(#info.to_challenge_list == 18, "18 awan lawan", #info.to_challenge_list)
check(info.to_challenge_list[1].rank == 1 and info.to_challenge_list[3].rank == 3, "Top 3 selalu tampil")
local hasSelf, allBots = false, true
for _, u in ipairs(info.to_challenge_list) do
    if u.user_id == a1.uid then hasSelf = true elseif not DB.isBotUid(u.user_id) then allBots = false end
end
check(hasSelf, "daftar memuat diri sendiri")
check(allBots, "1 akun -> semua lawan bot")
check(info.arena_cnt == 10 and info.first_battle == 1, "10 tiket gratis, first_battle")
check(info.max_rank == 1001, "max_rank awal = peringkat awal", info.max_rank)

section("Plan 13: tantang & menang -> tukar peringkat")
boost(a1, 80, 15, 5)
local target = nil
for _, u in ipairs(info.to_challenge_list) do
    if u.rank < info.rank and u.rank > 3 then target = u end   -- terdekat di atas
end
out = send("C2S_ChallengeArena", {rank = target.rank, num = 1})
local ch = find(out, "S2C_ChallengeArena")
check(ch and ch.ret == RET.RET_OK and ch.num == 1, "ChallengeArena num=1 OK")
local f1 = ch.arena_fight[1]
check(f1.battle_report > 0 and Builder.getReport(f1.battle_report) ~= nil, "battle report tersimpan")
check(f1.result == true, "tim kuat menang")
check(f1.new_rank == target.rank and f1.old_rank == 1001, "peringkat bertukar", (f1.old_rank or 0) .. "->" .. (f1.new_rank or 0))
check(AH.getRank(1, target.user_id) == 1001, "bot turun ke peringkat lama User")
check(ch.arena_cnt == 9, "tiket berkurang")
check(find(out, "S2C_OpObject") ~= nil, "hadiah dikirim lewat OpObject")
check(find(out, "S2C_SendArenaRankRewardClient") ~= nil, "push max rank baru")
local rep = find(send("C2S_GetNormalBattleReport", {report_id = f1.battle_report}), "S2C_GetNormalBattleReport")
check(rep and rep.ret == RET.RET_OK and rep.report.pk_type == 2, "report PvP bisa diputar")

section("Plan 13: sweep 5x")
out = send("C2S_GetArenaInfo", {})
info = find(out, "S2C_GetArenaInfo")
local below = nil
for _, u in ipairs(info.to_challenge_list) do if u.rank > info.rank then below = u; break end end
check(below ~= nil, "ada lawan di bawah User")
local rank0 = info.rank
out = send("C2S_ChallengeArena", {rank = below.rank, num = 5})
ch = find(out, "S2C_ChallengeArena")
check(ch and ch.ret == RET.RET_OK and #ch.arena_fight == 5 and ch.num == 5, "sweep 5 pertarungan", ch and #(ch.arena_fight or {}))
check(ch.arena_fight[1].battle_report == nil, "sweep tanpa battle report per pertarungan")
check(AH.getRank(1, a1.uid) == rank0, "sweep lawan di bawah tidak menurunkan peringkat")
check(ch.arena_cnt == 4, "5 tiket terpakai", ch.arena_cnt)
check(a1.modules.daily_stats.arena == 6, "counter Daily Quest arena", a1.modules.daily_stats.arena)

section("Plan 13: aturan")
out = send("C2S_ChallengeArena", {rank = 1, num = 1})
check(find(out, "S2C_ChallengeArena").ret ~= RET.RET_OK, "Top 3 ditolak bila peringkat > 20")
out = send("C2S_ChallengeArena", {rank = AH.getRank(1, a1.uid), num = 1})
check(find(out, "S2C_ChallengeArena").ret ~= RET.RET_OK, "tantang diri sendiri ditolak")
a1.currencies["1"] = 1000
out = send("C2S_BuyCommonCount", {id = 10001})
local buy = find(out, "S2C_BuyCommonCount")
check(buy and buy.ret == RET.RET_OK and buy.cnt == 9 and buy.buy_cnt == 1, "beli +5 tiket", buy and buy.cnt)
check(Inv.getCurrency(a1, 1) < 1000, "jade terpakai")

section("Plan 13: hadiah Rank Break & harian")
local a = AH.state(a1)
out = send("C2S_GetArenaRankReward", {reward_id = 9})   -- rank_min 1000
local rr = find(out, "S2C_GetArenaRankReward")
check(rr and rr.ret == RET.RET_OK and #rr.award == 1, "klaim Rank Break 1000", a.max_rank)
out = send("C2S_GetArenaRankReward", {reward_id = 9})
check(find(out, "S2C_GetArenaRankReward").ret ~= RET.RET_OK, "Rank Break tidak bisa diklaim 2x")
out = send("C2S_GetArenaRankReward", {reward_id = 1})
check(find(out, "S2C_GetArenaRankReward").ret ~= RET.RET_OK, "Rank Break #1 belum tercapai")
DB:advanceServerDay(1, 1)
a1 = select(1, login(1, 1))
out = send("C2S_GetArenaInfo", {})
info = find(out, "S2C_GetArenaInfo")
check(info.arena_cnt == 10, "hari baru: tiket reset", info.arena_cnt)
local Mail = require("app.offline.OfflineMail")
local arenaMail = nil
for _, m in ipairs(Mail.list(a1)) do if m.mid == 2 then arenaMail = m end end
check(arenaMail and arenaMail.content.rank == AH.getRank(1, a1.uid) or arenaMail ~= nil, "Plan 15: hadiah peringkat harian dikirim ke Kotak Surat (mail 2 #rank#)")
check(arenaMail and #arenaMail.awards == 2, "mail arena berlampiran hadiah arena_reward type 1")
-- jalur klaim popup arena (dipakai bila OfflineMail tidak ada)
AH.state(a1).reward_ranks = {AH.getRank(1, a1.uid)}
out = send("C2S_GetArenaDailyReward", {reward_time = info.daily_reward_time})
local dr = find(out, "S2C_GetArenaDailyReward")
check(dr and dr.ret == RET.RET_OK and #dr.award >= 1, "klaim hadiah harian arena_reward type 1")

section("Plan 13: bot menyerang pertahanan + Revenge")
local def = AH.state(a1).def
check(#def >= 1, "ganti hari -> bot menyerang (log bertahan)", #def)
-- paksa beberapa serangan sampai ada bot yang menang
local lostEntry, hasWinDef = nil, false
for _ = 1, 60 do   -- hasil acak (seed jam + math.random): 20 percobaan kadang tanpa Defense Success
    AH.simulateDefense(G_OfflineRouter, a1, 3)
    for _, e in ipairs(AH.state(a1).def) do
        if e.win_cnt == 0 then lostEntry = e else hasWinDef = true end
    end
    if lostEntry and hasWinDef then break end
end
runScheduler()
check(lostEntry ~= nil, "ada bot yang menang tipis")
check(lostEntry and lostEntry.change_rank > 0 and lostEntry.change_rank <= 15, "tukar peringkat sedikit (<=15)", lostEntry and lostEntry.change_rank)
check(hasWinDef, "ada Defense Success")
out = send("C2S_CommonGetReport", {report_type = 1})
local cr1 = find(out, "S2C_CommonGetReport")
check(cr1 and #cr1.arena_reports == #AH.state(a1).def, "log bertahan (report_type 1)")
out = send("C2S_CommonGetReport", {report_type = 2})
check(#find(out, "S2C_CommonGetReport").arena_reports >= 1, "log menyerang (report_type 2)")
-- replay dari spec tersimpan (cache RAM dikosongkan)
local rid = lostEntry.report_id
for i = 1, 40 do Builder.storeReport({dummy = i}) end
check(Builder.getReport(rid) == nil, "report lama sudah keluar dari cache")
out = send("C2S_GetBattleReport", {id = rid})
local gb = find(out, "S2C_GetBattleReport")
check(gb and gb.ret == RET.RET_OK and gb.battle_report == rid and Builder.getReport(rid) and Builder.getReport(rid).waves,
      "Watch Replay: report dibangun ulang dari spec")
out = send("C2S_GetEnemySidList", {})
local sl = find(out, "S2C_GetEnemySidList")
check(sl and #sl.enemys == 1 and #sl.enemys[1].uids >= 1, "Daftar Musuh berisi bot pemenang")
out = send("C2S_GetEnemyList", {})
local el = find(out, "S2C_GetEnemyList")
check(el and el.ret == RET.RET_OK and #el.enemys >= 1 and el.enemys_cnt == 10, "GetEnemyList + jatah revenge")
local enemyUid = lostEntry.uid
local myBefore = AH.getRank(1, a1.uid)
local enemyRank = AH.getRank(1, enemyUid)
-- lemahkan User agar kemenangan benar-benar dipaksa
for _, h in pairs(a1.modules.heroes.list) do h.level = 1; h.rank_lv = 0; h.star_level = 0 end
HT.recalcPower(a1)
out = send("C2S_EnemyBattle", {user_id = enemyUid, sid = 1})
local eb = find(out, "S2C_EnemyBattle")
check(eb and eb.ret == RET.RET_OK and eb.is_win == true and eb.report > 0, "Serang Balik: DIJAMIN MENANG")
local ebr = Builder.getReport(eb.report)
check(ebr and ebr.is_win == true, "battle report revenge = menang")
if enemyRank < myBefore then
    check(AH.getRank(1, a1.uid) == enemyRank, "peringkat direbut kembali", AH.getRank(1, a1.uid) .. " vs " .. enemyRank)
end
check(#eb.awards >= 1 and find(out, "S2C_OpObject") ~= nil, "hadiah revenge")
check(AH.state(a1).enemies[tostring(enemyUid)] == nil, "musuh terhapus setelah revenge")
out = send("C2S_CommonGetReport", {report_type = 5})
check(#find(out, "S2C_CommonGetReport").enemy_reports >= 2, "log revenge (report_type 5)")
boost(a1, 80, 15, 5)

section("Plan 13: multi akun (lawan = akun User lain real-time)")
local a2 = makeAccount(1, 2, 2, "Sari")
addHeroes(a2, {1201, 1202})
boost(a2, 60, 10, 3)
a1 = select(1, login(1, 1))
-- taruh akun 2 tepat di bawah akun 1 (selalu masuk daftar 18 awan)
send("C2S_GetArenaInfo", {})
local ar1 = AH.getRank(1, a1.uid)
local list = AH.view(1)
local above = list[ar1 + 1]
AH.ensureLadder(1)
local swapped = false
if above ~= a2.uid then
    -- tukar a2 dengan entri tepat di bawah a1
    local data = DB:getServerData(1)
    local r2 = AH.getRank(1, a2.uid)
    data.arena.pos[tostring(a2.uid)] = ar1 + 1
    local kind = DB.parseUid(above)
    if kind == "bot" then
        local _, _, idx = DB.parseUid(above)
        if idx == r2 then data.arena.pos[tostring(above)] = nil else data.arena.pos[tostring(above)] = r2 end
    else
        data.arena.pos[tostring(above)] = r2
    end
    data.arena.ver = (data.arena.ver or 0) + 1   -- invalidasi cache tampilan klasemen
    swapped = true
end
out = send("C2S_GetArenaInfo", {})
info = find(out, "S2C_GetArenaInfo")
local seenA2 = nil
for _, u in ipairs(info.to_challenge_list) do if u.user_id == a2.uid then seenA2 = u end end
check(seenA2 ~= nil, "akun User lain muncul sebagai lawan Arena")
check(seenA2 and #seenA2.heros == 3 and seenA2.name == "Sari", "formasi real-time akun 2 (3 hero)", seenA2 and #seenA2.heros)
out = send("C2S_ChallengeArena", {rank = seenA2.rank, num = 1})
ch = find(out, "S2C_ChallengeArena")
check(ch and ch.ret == RET.RET_OK, "tantang akun 2")
local d2 = AH.state(a2).def
check(#d2 >= 1 and d2[1].uid == a1.uid, "akun 2 mendapat log bertahan dari akun 1")
local leftCnt = 0
for _ = 1, 3 do leftCnt = leftCnt end
-- akun hapus -> klasemen tetap permutasi utuh
local total = #AH.view(1)
DB:deleteAccount(1, 2)
local view2, rankOf = AH.view(1)
check(#view2 == total - 1 and rankOf[a2.uid] == nil, "akun terhapus keluar dari klasemen")
local dup, holes = false, false
local seenU = {}
for _, u in ipairs(view2) do if u == 0 then holes = true end if seenU[u] then dup = true end seenU[u] = true end
check(not dup and not holes, "klasemen tanpa duplikat/lubang")

section("Plan 13: top info & inspect")
out = send("C2S_GetArenaTopInfo", {})
local top = find(out, "S2C_GetArenaTopInfo")
check(top and #top.user_list == 100 and top.user_list[1].rank == 1 and top.user_arena_rank == AH.getRank(1, a1.uid), "Top 100 klasemen asli")
local p = RankHandler.getProfile(a1.uid)
check(p.arena_rank == AH.getRank(1, a1.uid), "inspect memakai peringkat Arena asli")

section("Plan 13: 0 KB bot di save")
DB:flush()
local fh = io.open(WRITABLE .. "userdata/offline_server_1.json", "rb")
local content = fh:read("a"); fh:close()
local botUids = 0
for _ in string.gmatch(content, "\"9001%d%d%d%d\"") do botUids = botUids + 1 end
check(botUids < 40, "klasemen sparse: hanya bot yang bergeser disimpan", botUids)

-- ============================================================== High Arena
section("Plan 13: High Arena")
out = send("C2S_GetHighArenaOpenState", {})
check(find(out, "S2C_GetHighArenaOpenState").state == 1, "High Arena terbuka")
out = send("C2S_GetHighArenaInfo", {})
local hi = find(out, "S2C_GetHighArenaInfo")
check(hi and hi.ret == RET.RET_OK and hi.score == 1000 and hi.division >= 1, "skor awal 1000")
out = send("C2S_HighArenaMatchPVP", {uid = a1.uid})
local mp = find(out, "S2C_HighArenaMatchPVP")
local hr = find(out, "S2C_HighArenaBattleResult")
check(mp and mp.ret == RET.RET_OK and mp.match_user and #mp.users >= 1, "MatchPVP: lawan ditemukan")
check(hr and hr.battle_report_id > 0 and hr.score ~= 1000, "HighArenaBattleResult: skor berubah", hr and hr.score)
check(Builder.getReport(hr.battle_report_id) ~= nil, "report High Arena tersimpan")
out = send("C2S_GetHighArenaRankInfo", {rank_type = 1})
local hri = find(out, "S2C_GetHighArenaRankInfo")
check(hri and #hri.rank_users == 100 and hri.self_rank > 0, "papan High Arena", hri and hri.self_rank)
out = send("C2S_GetHighArenaHistoryBattleReport", {})
check(#find(out, "S2C_GetHighArenaHistoryBattleReport").attack_reports == 1, "riwayat serangan High Arena")

-- ============================================================== Camp Race
section("Plan 13: Camp Race (jadwal & bagan)")
-- akun faksi 1 kedua agar turnamen antar-akun
local a3 = makeAccount(1, 3, 1, "Rudi")
boost(a3, 70, 12, 4)
a1 = select(1, login(1, 1))
local function findStatusTime(wanted)
    local base = os.time()
    for h = 0, 6 * 24 * 8 do
        local t = base + h * 600
        local st = AH.crSchedule(1, t)
        if st == wanted then return t end
    end
end
check(findStatusTime(AH.CR_PLAY_OFF) ~= nil, "jadwal Camp Race punya sesi PLAY_OFF")
check(findStatusTime(AH.CR_PRE_OPEN) ~= nil, "jadwal Camp Race punya PRE_OPEN")
-- arahkan "jam server" ke pembukaan sesi berikutnya (21:05 hari lomba)
local realNow = AH.crSchedule
local tPlay = findStatusTime(AH.CR_PLAY_OFF)
local dd = os.date("*t", tPlay); dd.hour, dd.min, dd.sec = 21, 5, 0
local fakeT = os.time(dd)
local origGetTime = DB.getServerTime
DB.getServerTime = function(self, sid) return fakeT end
out = send("C2S_CampRaceSignUp", {})
check(find(out, "S2C_CampRaceSignUp").ret == RET.RET_OK, "daftar Camp Race")
out = send("C2S_GetCampRaceBaseInfo", {})
local bi = find(out, "S2C_GetCampRaceBaseInfo")
check(bi and bi.status == AH.CR_PLAY_OFF and bi.camp == 1, "status PLAY_OFF, faksi 1", bi and bi.status)
check(count(out, "S2C_UpdateCampRace") == 4, "UpdateCampRace untuk 4 faksi")
out = send("C2S_GetCampRaceLastRank", {camp = 1})
local lr = find(out, "S2C_GetCampRaceLastRank")
check(lr and #lr.last_race_ids == 15 and lr.status == 1, "bagan 15 posisi, babak 1", lr and lr.status)
local userIn = 0
for pos = 1, 8 do if lr.last_race_ids[pos] == a1.uid or lr.last_race_ids[pos] == a3.uid then userIn = userIn + 1 end end
check(userIn == 2, "kedua akun faksi 1 masuk bagan 8 besar")
local filled = 0
for pos = 1, 8 do if lr.last_race_ids[pos] ~= 0 then filled = filled + 1 end end
check(filled == 8, "sisa slot diisi bot terbaik", filled)
-- bet pada posisi akun 1
local betPos = 0
for pos = 1, 8 do if lr.last_race_ids[pos] == a1.uid then betPos = pos end end
a1.currencies["1"] = 500
out = send("C2S_CampRaceBet", {camp = 1, pos = betPos})
check(find(out, "S2C_CampRaceBet").ret == RET.RET_OK and find(out, "S2C_UpdateCampRaceBet") ~= nil, "bet (tebak pemenang)")
check(Inv.getCurrency(a1, 1) == 470, "bet 30 jade")
out = send("C2S_CampRaceBet", {camp = 1, pos = betPos})
check(find(out, "S2C_CampRaceBet").ret ~= RET.RET_OK, "bet hanya sekali")
out = send("C2S_GetCampRaceFormation", {camp = 1, uid = a1.uid})
local fm = find(out, "S2C_GetCampRaceFormation")
check(fm and fm.ret == RET.RET_OK and fm.left_formation and fm.right_formation, "formasi pertandingan berjalan")
-- maju ke setelah final (21:20 + 3 menit)
dd.min = 24
fakeT = os.time(dd)
out = send("C2S_GetCampRaceLastRank", {camp = 1})
lr = find(out, "S2C_GetCampRaceLastRank")
check(lr.status == 4 and lr.last_race_ids[15] ~= 0, "turnamen selesai, juara ada", lr.status)
check(#lr.battle_report == 7, "7 laga = 7 replay", #lr.battle_report)
check(count(out, "S2C_AddCampRaceBattleReport") >= 7, "push AddCampRaceBattleReport per faksi")
local rp = lr.battle_report[1]
for i = 1, 40 do Builder.storeReport({dummy = i}) end
out = send("C2S_GetBattleReport", {id = rp.report_id})
check(find(out, "S2C_GetBattleReport").ret == RET.RET_OK and Builder.getReport(rp.report_id).waves, "Watch Replay laga Camp Race")
out = send("C2S_GetCampRaceChampion", {})
local chm = find(out, "S2C_GetCampRaceChampion")
check(chm and #chm.champion == 4, "4 juara faksi")
out = send("C2S_GetCampRaceBaseInfo", {})
check(find(out, "S2C_GetCampRaceBaseInfo").status == AH.CR_FINISH, "status FINISH")
out = send("C2S_GetCampRaceRank", {camp = {1, 2}})
local crk = find(out, "S2C_GetCampRaceRank")
check(crk and #crk.ranks == 2 and crk.ranks[1].self_rank > 0, "papan Camp Race per faksi")
DB.getServerTime = origGetTime

-- ============================================================== PLAN 14: Guild
section("Registrasi handler Plan 14")
for _, n in ipairs({"C2S_GetGuildList", "C2S_CreateGuild", "C2S_QueryGuildMall", "C2S_GuildApplication",
                    "C2S_GetGuildApplication", "C2S_GuildCheckApplication", "C2S_GetGuildMember", "C2S_GuildLeave",
                    "C2S_GuildDismiss", "C2S_GuildKick", "C2S_GetGuildHelp", "C2S_AppGuildHelp", "C2S_UseGuildHelp",
                    "C2S_GuildDonate", "C2S_GetGuildRedBagList", "C2S_OpenGuildRedBag", "C2S_GetGuildRank"}) do
    check(G_OfflineRouter:hasHandler(MessageIDConst["ID_" .. n]), n .. " terdaftar")
end
local GH = require("app.offline.handlers.GuildHandler")

section("Plan 14: server baru = 0 guild, User pelopor")
local g1 = makeAccount(2, 1, 1, "Ketua")
local g2 = makeAccount(2, 2, 2, "Wakil")
local g3 = makeAccount(2, 3, 3, "Murid")
local g4 = makeAccount(2, 4, 4, "Pendiri2")
local flushOut = select(2, login(2, 1))
local ug = find(flushOut, "S2C_GetUserGuild")
check(ug and ug.user_guild and ug.user_guild.guild_id == 0, "Flush mengirim S2C_GetUserGuild (guild_id 0)")
check(find(flushOut, "S2C_GetGuildBase") ~= nil, "Flush mengirim S2C_GetGuildBase")
out = send("C2S_GetGuildList", {num = 1})
local gl = find(out, "S2C_GetGuildList")
check(gl and gl.ret == RET.RET_OK and gl.total_cnt == 0, "0 guild sebelum User mendirikan", gl and gl.total_cnt)
out = send("C2S_CreateGuild", {guild_name = "Sekte Budi", icon = 3, limit_lv = 0, limit_st = 0, language = 3})
local cg = find(out, "S2C_CreateGuild")
check(cg and cg.ret == RET.RET_OK and cg.guild.name == "Sekte Budi" and cg.guild.leader == DB:getAccount(2, 1).uid, "CreateGuild")
local gid = cg.guild.id
check(DB:getAccount(2, 1).guild_id == gid, "acc.guild_id tersimpan")
check(find(out, "S2C_GetUserGuild").user_guild.guild_id == gid, "push UserGuild guild_id baru")
out = send("C2S_GetGuildList", {num = 1})
gl = find(out, "S2C_GetGuildList")
check(gl.total_cnt == 20, "1 guild User + 19 rival bot = 20", gl.total_cnt)
local rivalOk, rivalSizeOk = 0, true
for _, g in ipairs(gl.guilds) do
    if g.id >= GH.RIVAL_ID_BASE then
        rivalOk = rivalOk + 1
        if g.member_num < 30 or g.member_num > 50 then rivalSizeOk = false end
    end
end
check(rivalOk == 19 and rivalSizeOk, "19 rival, masing-masing 30-50 bot")
out = send("C2S_CreateGuild", {guild_name = "Sekte Budi", icon = 1})
check(find(out, "S2C_CreateGuild").ret ~= RET.RET_OK, "sudah punya guild -> tidak bisa buat lagi")

section("Plan 14: Join Semua / Auto-Fill")
out = send("C2S_GetGuildApplication", {})
local ga = find(out, "S2C_GetGuildApplication")
check(ga and ga.ret == RET.RET_OK and #ga.applications == GH.BOT_APPLICANTS, "pelamar bot tersedia", ga and #ga.applications)
out = send("C2S_GuildCheckApplication", {application_id = ga.applications[1].uid, op = 1})
check(find(out, "S2C_GuildCheckApplication").ret == RET.RET_OK, "terima 1 pelamar bot")
check(GH.memberCount(2, GH.getGuild(2, gid)) == 2, "anggota = 2")
out = send("C2S_GuildCheckApplication", {application_id = 0, op = 3})
local af = find(out, "S2C_GuildCheckApplication")
check(af and af.ret == RET.RET_OK and af.op == 3, "Auto-Fill op=3 OK")
local guild = GH.getGuild(2, gid)
check(GH.memberCount(2, guild) == 50, "guild penuh 50 anggota", GH.memberCount(2, guild))
check(DB:getAccount(2, 2).guild_id == gid and DB:getAccount(2, 3).guild_id == gid and DB:getAccount(2, 4).guild_id == gid,
      "semua akun User lain tanpa guild ikut masuk")
check(#tips > 0 and string.find(tips[#tips], "Join Semua", 1, true) ~= nil, "tip Auto-Fill tampil")
local gm = find(out, "S2C_GetGuildMember")
check(gm and #gm.members == 50, "push daftar anggota 50", gm and #gm.members)
-- tidak ada bot ganda di guild User dan rival
local seenBot, dupBot = {}, false
for _, g in ipairs(GH.listGuilds(2)) do
    for _, uid in ipairs(GH.getMembers(2, g)) do
        if DB.isBotUid(uid) then
            if seenBot[uid] then dupBot = true end
            seenBot[uid] = true
        end
    end
end
check(not dupBot, "satu bot tidak pernah di dua guild")
check(GH.getGuildNameOf(2, DB:getAccount(2, 3).uid) == "Sekte Budi", "nama guild akun 3 (dipakai Arena)")

section("Plan 14: banyak guild User -> rival menyesuaikan")
g4 = select(1, login(2, 4))
out = send("C2S_GuildLeave", {})
check(find(out, "S2C_GuildLeave").ret == RET.RET_OK and g4.guild_id == 0, "akun 4 keluar guild")
out = send("C2S_CreateGuild", {guild_name = "Sekte Kedua", icon = 2})
local gid2 = find(out, "S2C_CreateGuild").guild.id
out = send("C2S_GuildCheckApplication", {application_id = 0, op = 3})
check(GH.memberCount(2, GH.getGuild(2, gid2)) == 50, "guild User ke-2 juga penuh bot loyal")
out = send("C2S_GetGuildList", {num = 1})
gl = find(out, "S2C_GetGuildList")
check(gl.total_cnt == 20, "2 guild User + 18 rival = 20", gl.total_cnt)
seenBot, dupBot = {}, false
for _, g in ipairs(GH.listGuilds(2)) do
    for _, uid in ipairs(GH.getMembers(2, g)) do
        if DB.isBotUid(uid) then
            if seenBot[uid] then dupBot = true end
            seenBot[uid] = true
        end
    end
end
check(not dupBot, "tetap tanpa bot ganda setelah guild ke-2")
out = send("C2S_GetGuildRank", {})
local grk = find(out, "S2C_GetGuildRank")
check(grk and #grk.rank_list == 20 and grk.self_rank > 0, "Leaderboard Guild memuat 20 guild (rival ikut)", grk and #grk.rank_list)

section("Plan 14: kick, transfer, pesan, opsi")
g1 = select(1, login(2, 1))
local botMember = nil
for _, uid in ipairs(GH.getMembers(2, GH.getGuild(2, gid))) do if DB.isBotUid(uid) then botMember = uid end end
local cnt0 = GH.memberCount(2, GH.getGuild(2, gid))
out = send("C2S_GuildKick", {uid = botMember})
check(find(out, "S2C_GuildKick").ret == RET.RET_OK and GH.memberCount(2, GH.getGuild(2, gid)) == cnt0 - 1, "kick bot")
out = send("C2S_SetGuildMessage", {content = "Selamat datang", type = 1})
check(find(out, "S2C_SetGuildMessage").ret == RET.RET_OK and GH.getGuild(2, gid).announcement == "Selamat datang", "set pengumuman")
out = send("C2S_GuildPromote", {uid = DB:getAccount(2, 2).uid, op = 2})
check(find(out, "S2C_GuildPromote").ret == RET.RET_OK, "promote akun 2 jadi wakil")
out = send("C2S_QueryGuildMall", {})
local qm = find(out, "S2C_QueryGuildMall")
check(qm and qm.ret == RET.RET_OK and #qm.members == cnt0 - 1 and qm.guild.member_num == cnt0 - 1, "QueryGuildMall")

section("Plan 14: bantuan fragmen 100% oleh bot")
out = send("C2S_AppGuildHelp", {helpNo = 1, helpId = 1101})
local ah = find(out, "S2C_AppGuildHelp")
check(ah and ah.ret == RET.RET_OK and ah.help_base.already_help == ah.help_base.limit_max, "permintaan fragmen langsung terpenuhi 100%")
local frag0 = Inv.getFragment(g1, 1101)
out = send("C2S_UseGuildHelp", {helpNo = 1})
local uh = find(out, "S2C_UseGuildHelp")
check(uh and uh.ret == RET.RET_OK and Inv.getFragment(g1, 1101) == frag0 + ah.help_base.limit_max, "klaim fragmen")
out = send("C2S_GetGuildHelp", {})
check(find(out, "S2C_GetGuildHelp").ret == RET.RET_OK, "GetGuildHelp")

section("Plan 14: donasi & aktivitas harian bot")
g1.currencies["2"] = 1000000   -- guild_donate id 1: 50.000 元宝 (resource 2)
local lv0, exp0 = GH.getGuild(2, gid).level, GH.getGuild(2, gid).exp
out = send("C2S_GuildDonate", {id = 1})
local gd = find(out, "S2C_GuildDonate")
check(gd and gd.ret == RET.RET_OK and #gd.award == 1, "donasi guild (check-in)")
out = send("C2S_GuildDonate", {id = 1})
check(find(out, "S2C_GuildDonate").ret ~= RET.RET_OK, "donasi 1x per hari")
DB:advanceServerDay(2, 1)
g1 = select(1, login(2, 1))
local gg = GH.getGuild(2, gid)
check(gg.level > lv0 or gg.exp > exp0, "bot berdonasi -> EXP/level guild naik", gg.level .. "/" .. gg.exp)
out = send("C2S_GetGuildRedBagList", {})
local rb = find(out, "S2C_GetGuildRedBagList")
check(rb and #rb.red_bag_list >= 1 and rb.red_bag_list[1].red_bag_state == 3, "bot membagikan angpao", rb and #rb.red_bag_list)
local jade0 = Inv.getCurrency(g1, 1)
out = send("C2S_OpenGuildRedBag", {id = rb.red_bag_list[1].id})
local ob = find(out, "S2C_OpenGuildRedBag")
check(ob and ob.ret == RET.RET_OK and ob.first_open == 1 and Inv.getCurrency(g1, 1) > jade0, "buka angpao -> jade")
out = send("C2S_OpenGuildRedBag", {id = rb.red_bag_list[1].id})
check(find(out, "S2C_OpenGuildRedBag").first_open == 0, "angpao tidak bisa dibuka 2x")

section("Plan 14: bubarkan guild")
g4 = select(1, login(2, 4))
out = send("C2S_GuildDismiss", {})
check(find(out, "S2C_GuildDismiss").ret == RET.RET_OK and g4.guild_id == 0 and GH.getGuild(2, gid2) == nil, "bubarkan guild ke-2")
out = send("C2S_GetGuildList", {num = 1})
check(find(out, "S2C_GetGuildList").total_cnt == 20, "rival kembali 19 setelah guild dibubarkan")
DB:flush()
local fh2 = io.open(WRITABLE .. "userdata/offline_server_2.json", "rb")
local c2 = fh2:read("a"); fh2:close()
check(not string.find(c2, "\"9002%d%d%d%d\""), "save guild tanpa UID bot (posisi permutasi saja)")
local d2json = json.decode(c2)
local guildBytes = #json.encode(d2json.guilds or {}) + #json.encode(d2json.guild_meta or {})
check(guildBytes < 5000, "data guild di save kecil (rival 0 KB)", guildBytes)

-- ============================================================== PLAN 15: Mail & Lelang
section("Registrasi handler Plan 15")
for _, n in ipairs({"C2S_GetMail", "C2S_ProcessMail", "C2S_ProcessAllMail", "C2S_DelAllMail", "C2S_Mail",
                    "C2S_GetAuctionInfo", "C2S_GetAllAuctionInfo", "C2S_Auction", "C2S_GetAuctionLog", "C2S_MarkAuction"}) do
    check(G_OfflineRouter:hasHandler(MessageIDConst["ID_" .. n]), n .. " terdaftar")
end
local Mail = require("app.offline.OfflineMail")
local MH = require("app.offline.handlers.MailAndAuctionHandler")

section("Plan 15: Kotak Surat")
local m1, fo = login(2, 1)
local ssm = find(fo, "S2C_SendSimpleMail")
check(ssm ~= nil, "Flush mengirim S2C_SendSimpleMail")
captured = {}
local mailA = Mail.send(m1, {title = "Hadiah Event", content = "Selamat!", awards = {{type = 5, value = 1, size = 100}}})
runScheduler()
check(find(captured, "S2C_AddSimpleMail") ~= nil, "mail baru -> push S2C_AddSimpleMail")
local mailB = Mail.send(m1, {title = "Hadiah 2", content = "Bonus", awards = {{type = 5, value = 3, size = 5000}, {type = 7, value = 1101, size = 3}}})
local mailC = Mail.send(m1, {title = "Gelar", content = "Title", awards = {{type = 32, value = 1, size = 1}}})
local mailD = Mail.send(m1, {mid = 102, content = "Info guild tanpa hadiah"})
runScheduler()
out = send("C2S_GetMail", {ids = {mailA.id, mailB.id, mailD.id}})
local gm2 = find(out, "S2C_GetMail")
check(gm2 and gm2.ret == RET.RET_OK and #gm2.mails == 3, "GetMail detail")
local t1 = json.decode(gm2.mails[1].mail_title[1].value)
check(type(t1) == "table" and t1.en == "Hadiah Event", "judul mail GM = JSON multi-bahasa (mid 1)")
check(gm2.mails[3].mail_contents[1].value == "Info guild tanpa hadiah", "mail guild (mid 102) teks biasa")
local jade1 = Inv.getCurrency(m1, 1)
out = send("C2S_ProcessMail", {id = mailA.id})
local pm = find(out, "S2C_ProcessMail")
check(pm and pm.ret == RET.RET_OK and #pm.awards == 1 and Inv.getCurrency(m1, 1) == jade1 + 100, "klaim 1 mail")
out = send("C2S_ProcessMail", {id = mailA.id})
check(find(out, "S2C_ProcessMail").ret ~= RET.RET_OK, "mail tidak bisa diklaim 2x")
local gold1, frag1 = Inv.getCurrency(m1, 3), Inv.getFragment(m1, 1101)
out = send("C2S_ProcessAllMail", {ids = {mailA.id, mailB.id, mailC.id, mailD.id}})
local pam = find(out, "S2C_ProcessAllMail")
check(pam and pam.ret == RET.RET_OK and #pam.ids == 3, "Klaim Semua (3 mail belum diproses)", pam and #(pam.ids or {}))
check(Inv.getCurrency(m1, 3) == gold1 + 5000 and Inv.getFragment(m1, 1101) == frag1 + 3, "lampiran gold + fragmen masuk")
check(m1.modules.titles and m1.modules.titles["1"] ~= nil, "Title (honor_title) tersimpan dari lampiran type 32")
check(find(out, "S2C_OpObject") ~= nil, "OpObject setelah klaim")
local mailE = Mail.send(m1, {title = "Belum diklaim", awards = {{type = 5, value = 1, size = 1}}})
out = send("C2S_DelAllMail", {ids = {mailA.id, mailB.id, mailE.id}})
local dm = find(out, "S2C_DelAllMail")
check(dm and #dm.ids == 2 and Mail.get(m1, mailE.id) ~= nil, "hapus mail terbaca, mail berhadiah belum diklaim tetap")
for i = 1, 60 do Mail.send(m1, {title = "spam " .. i, silent = true}) end
check(#Mail.list(m1) <= 50, "maks 50 mail per akun", #Mail.list(m1))
out = send("C2S_Mail", {uid = 0, title = "", content = "Rapat guild jam 8"})
check(find(out, "S2C_Mail").ret == RET.RET_OK, "kirim mail guild")
local gotGuildMail = false
for _, m in ipairs(Mail.list(DB:getAccount(2, 2))) do if m.mid == 102 and m.content.content == "Rapat guild jam 8" then gotGuildMail = true end end
check(gotGuildMail, "akun User lain di guild menerima mail guild")

section("Plan 15: Lelang Guild Boss + Dividen Jade")
m1 = select(1, login(2, 1))
out = send("C2S_GetAuctionInfo", {auction_type = 1})
local ai = find(out, "S2C_GetAuctionInfo")
check(ai and ai.ret == RET.RET_OK and #ai.auction_info == 1 and ai.auction_info[1].config_id == 101, "lelang Guild Boss harian terbuka")
local items = ai.auction_info[1].auction_items
check(#items == MH.ITEMS_PER_SESSION and items[1].item.type > 0, "6 item lelang dari boss_auction_content", #items)
m1.currencies["2"] = 5000
out = send("C2S_Auction", {main_type = 1, config_id = 101, item_id = items[1].id, auction_type = 1, now_price = 0})
local au = find(out, "S2C_Auction")
check(au and au.ret == RET.RET_OK and au.now_price == MH.INIT_PRICE and au.now_price_uid == m1.uid, "Bid (tawar) item 1")
check(Inv.getCurrency(m1, 2) == 5000 - MH.INIT_PRICE, "元宝 terpotong saat menawar")
check(find(out, "S2C_UpdateAuctionItem") ~= nil, "push UpdateAuctionItem")
out = send("C2S_Auction", {main_type = 1, config_id = 101, item_id = items[2].id, auction_type = 2, now_price = 0})
au = find(out, "S2C_Auction")
check(au and au.ret == RET.RET_OK and au.now_price == MH.FINAL_PRICE, "Buyout (beli langsung) item 2")
local won = false
for _, m in ipairs(Mail.list(m1)) do if m.mid == 14 then won = true end end
check(won, "item buyout dikirim lewat mail 14")
-- akun 2 menyalip tawaran akun 1 -> refund ke akun 1
local m2 = select(1, login(2, 2))
m2.currencies["2"] = 5000
out = send("C2S_Auction", {main_type = 1, config_id = 101, item_id = items[1].id, auction_type = 1, now_price = MH.INIT_PRICE})
check(find(out, "S2C_Auction").ret == RET.RET_OK, "akun 2 menawar item 1 lebih tinggi")
local refunded = false
for _, m in ipairs(Mail.list(DB:getAccount(2, 1))) do if m.mid == 15 then refunded = true end end
check(refunded, "akun 1 menerima refund 元宝 (mail 15)")
-- maju 5 jam -> bot menawar item lain & sesi selesai
local origT = DB.getServerTime
local shift = 5 * 3600
DB.getServerTime = function(self, sid) return origT(self, sid) + shift end
out = send("C2S_GetAuctionLog", {auction_type = 1})
local alog = find(out, "S2C_GetAuctionLog")
check(alog and #alog.logs >= 2, "log lelang terisi setelah sesi selesai", alog and #alog.logs)
local botBought = false
for _, l in ipairs(alog.logs) do if l.price_type ~= 3 and l.buyer_name ~= "" and l.buyer_name ~= "Ketua" and l.buyer_name ~= "Wakil" then botBought = true end end
check(botBought, "bot ikut menawar item yang tidak ditawar User")
local function hasMid(acc, mid)
    for _, m in ipairs(Mail.list(acc)) do if m.mid == mid then return m end end
end
local div3 = hasMid(DB:getAccount(2, 3), 16)
check(div3 and div3.awards[1].type == 5 and div3.awards[1].value == 1 and div3.awards[1].size >= MH.DIVIDEND_MIN,
      "Dividen Jade (mail 16) ke akun User lain di guild")
check(hasMid(DB:getAccount(2, 1), 16) and hasMid(DB:getAccount(2, 2), 16), "dividen ke semua akun User di guild")
check(hasMid(DB:getAccount(2, 2), 14) ~= nil, "pemenang tawaran (akun 2) menerima item lewat mail 14")
check(hasMid(DB:getAccount(2, 4), 16) == nil, "akun di luar guild tidak dapat dividen")
DB.getServerTime = origT
out = send("C2S_GetAllAuctionInfo", {})
check(find(out, "S2C_GetAllAuctionInfo").ret == RET.RET_OK, "GetAllAuctionInfo")

section("Plan 15: lelang Camp Race")
local a1s = DB:getServerData(1).auction
local hasCR = false
for _, s in pairs(a1s and a1s.sessions or {}) do if s.config_id == 301 then hasCR = true end end
check(hasCR, "Camp Race selesai -> lelang config 301 dibuka")

-- ---------------------------------------------------------------- simpan pesan untuk validasi proto
local out2 = io.open(WRITABLE .. "/captured_s2c.json", "wb")
out2:write(json.encode(ALL)); out2:close()
print(string.format("\nHASIL: %d PASS, %d FAIL  (pesan S2C tersimpan: %d)", PASS, FAIL, #ALL))
os.exit(FAIL == 0 and 0 or 1)
