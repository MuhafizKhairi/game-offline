-- Uji BATCH_3 (Plan 7-9): bot prosedural, leaderboard Top 100, inspect, RollNotice.
-- Jalankan: lua55 test_batch3.lua   (HARNESS_WRITABLE = folder save kosong)
dofile((arg[0]:match("^(.*)[/\\]") or ".") .. "/env.lua")

local PASS, FAIL = 0, 0
local function check(cond, label, extra)
    if cond then PASS = PASS + 1 else FAIL = FAIL + 1; print("  FAIL: " .. label .. (extra and ("  -> " .. tostring(extra)) or "")) end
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

G_OfflineDB = require("app.offline.OfflineDB").new()
G_OfflineRouter = require("app.offline.OfflineRouter").new()
local Engine = require("app.offline.OfflineBotEngine")
local Gen = require("app.offline.OfflineRollNoticeGenerator")
local RankHandler = require("app.offline.handlers.RankHandler")
-- Batch 4: CP kini dihitung ulang dari hero saat Flush (HeroAndTeamHandler.recalcPower).
-- Uji ini mensimulasikan akun ber-CP besar -> CP dikunci lewat fixPower (khusus uji).
local HT = require("app.offline.handlers.HeroAndTeamHandler")
local origRecalc = HT.recalcPower
HT.recalcPower = function(a)
    local changed = origRecalc(a)
    if a._fixed_power then a.role.power = a._fixed_power end
    return changed
end
local function fixPower(a, p) a._fixed_power = p; a.role.power = p end
local DB = G_OfflineDB
local RET = MessageErrorConst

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

-- ============================================================== Plan 7
section("Plan 7: aturan jumlah bot")
check(Engine.getBotCount(1) == 0 and Engine.getServerBots(1) == nil, "SEA-1 dormant -> 0 bot")
check(G_OfflineRouter:hasHandler(MessageIDConst.ID_C2S_GetRank), "RankHandler terdaftar")
local a1 = makeAccount(1, 1, 2, "Budi")
check(a1 and a1.uid == 10010001, "akun SEA-1 slot 1")
check(Engine.getBotCount(1) == 1000, "SEA-1 aktif -> 1000 bot", Engine.getBotCount(1))
makeAccount(31, 1, 1, "Dewa")
check(Engine.getBotCount(31) == 0 and Engine.getServerBots(31) == nil, "DEV-31 -> 0 bot")

section("Plan 7: identitas deterministik")
local cache = Engine.getServerBots(1)
local names, okUid, okCamp, okForm, okFaction = {}, true, true, true, true
local dupNames = 0
for idx, b in ipairs(cache.bots) do
    if names[b.name] then dupNames = dupNames + 1 end
    names[b.name] = true
    if b.uid ~= 90010000 + idx then okUid = false end
    if b.camp < 1 or b.camp > 4 then okCamp = false end
    if #b.heroes ~= 6 or b.heroes[1].base_id ~= 7000 + b.camp then okForm = false end
    local seen = {}
    for s = 2, 6 do
        local id = b.heroes[s].base_id
        if seen[id] then okForm = false end
        seen[id] = true
        if id < 7000 and math.floor(id / 1000) ~= b.camp then okFaction = false end
    end
    if string.find(b.name, "[,#|]") then okForm = false end
end
check(okUid, "UID = 90000000 + sid*10000 + idx")
check(dupNames == 0, "1000 nama unik per server", dupNames)
check(okCamp, "faksi 1..4")
check(okForm, "formasi 6 hero (slot 1 = hero utama, tanpa duplikat)")
check(okFaction, "hero pendamping sesuai faksi")
local b7 = cache.bots[7]
local snap = {b7.name, b7.camp, b7.heroes[3].base_id, b7.power}
Engine.clearCache()
local b7b = Engine.getBot(1, 7)
check(b7b.name == snap[1] and b7b.camp == snap[2] and b7b.heroes[3].base_id == snap[3] and b7b.power == snap[4],
    "bot sama setelah cache dibuang (deterministik)")
check(Engine.getBotByUid(90010007).name == snap[1], "getBotByUid")

section("Plan 7: kurva CP & cap 90%")
cache = Engine.getServerBots(1)
check(cache.sorted[1].power == Engine.CP_FLOOR_TOP, "User CP 0 -> bot #1 = lantai " .. Engine.CP_FLOOR_TOP, cache.sorted[1].power)
local last = cache.sorted[1000].power
check(last >= 14000 and last <= 16000, "bot #1000 ~15.000 CP", last)
local strict = true
for i = 2, Engine.STABLE_TOP do
    if cache.bots[i].power >= cache.bots[i - 1].power then strict = false end
end
check(strict, "peringkat 1..49 stabil & menurun")
local stableFloor = cache.bots[Engine.STABLE_TOP].power
local okJitter = true
for i = Engine.STABLE_TOP + 1, 1000 do
    if cache.bots[i].power >= stableFloor then okJitter = false end
end
check(okJitter, "fluktuasi peringkat >49 tidak menembus papan atas")

fixPower(a1, 2000000)
DB:advanceServerDay(1, 20)
cache = Engine.getServerBots(1)
local top1 = cache.sorted[1].power
check(cache.day == 21, "Server Day 21 setelah NEXTDAY +20", cache.day)
check(top1 <= 2000000 * 0.92 and top1 >= 2000000 * 0.88, "bot #1 dikunci 88-92% CP User", top1)
local allUnder = true
for _, b in ipairs(cache.bots) do if b.power > 2000000 * 0.92 then allUnder = false end end
check(allUnder, "tidak ada bot > 92% CP User")
-- PLAN FIX 26 (7F): Level bot selalu dikunci < level pemain (Lv.1 -> max 1; Lv.60 -> tumbuh hingga 59)
check(cache.sorted[1].level == 1, "level bot dikunci saat pemain Lv.1", cache.sorted[1].level)
a1.role.level = 60
Engine.invalidateServer(1)
local cacheLv60 = Engine.getServerBots(1)
check(cacheLv60.sorted[1].level > 35 and cacheLv60.sorted[1].level < 60, "level bot tumbuh mengikuti level pemain (< 60)", cacheLv60.sorted[1].level)
a1.role.level = 1
Engine.invalidateServer(1)
fixPower(a1, 100000)
cache = Engine.getServerBots(1)
check(cache.sorted[1].power <= 92000, "cap ikut turun saat maxUserCP berubah", cache.sorted[1].power)
fixPower(a1, 2000000)
section("Plan 7: batas capaian Stage/Tower")
local ctx = Engine.makeRankContext(1, 10)
check(Engine.getBotValue(cache.bots[1], 10, ctx) == 0, "User belum clear story -> bot 0")
Engine.setUserProgress(a1, 10, 30, 5)
check(not Engine.setUserProgress(a1, 10, 20, 3), "setUserProgress tidak turun")
ctx = Engine.makeRankContext(1, 10)
local maxBot = 0
for _, b in ipairs(cache.bots) do
    local v = Engine.getBotValue(b, 10, ctx)
    if v > maxBot then maxBot = v end
end
check(maxBot == 29, "bot terbaik story = maxUser - 1 (29)", maxBot)
Engine.setUserProgress(a1, 4, 50, 1050)
local tv1, tv2 = Engine.getBotValue(cache.bots[1], 4, Engine.makeRankContext(1, 4))
check(tv1 == 49 and tv2 > 0 and tv2 <= 1050, "tower bot #1 = 49 bintang, id tower valid", tv1 .. "/" .. tv2)

section("Plan 7: 0 KB save bloat")
DB:flush()
local f = io.open(WRITABLE .. "userdata/offline_server_1.json", "rb")
local content = f:read("a"); f:close()
check(not string.find(content, "9001000"), "file save tidak memuat UID bot")
check(not string.find(content, cache.bots[1].name, 1, true), "file save tidak memuat nama bot")
check(#content < 20000, "ukuran save kecil (" .. #content .. " byte)")

-- ============================================================== Plan 8
section("Plan 8: leaderboard se-server")
local cur = login(1, 1)
local r = send("C2S_GetRank", {rank_type = 2})
local rk = find(r, "S2C_GetRank")
check(rk and rk.ret == RET.RET_OK and rk.rank_type == 2, "S2C_GetRank OK")
check(#rk.ranks == 100, "Top 100", #rk.ranks)
local ordered = true
for i = 2, #rk.ranks do
    if rk.ranks[i].value1 > rk.ranks[i - 1].value1 or rk.ranks[i].rank ~= i then ordered = false end
end
check(ordered, "urut CP menurun & rank 1..100")
check(rk.ranks[1].user_info.user_id == cur.uid and rk.self_rank == 1, "User 2M CP = #1 (bot dikunci 90%)", rk.self_rank)
check(rk.value1 == 2000000, "value1 milik sendiri")
check(rk.ranks[2].user_info.server_name ~= nil and rk.ranks[2].user_info.leader >= 7001, "SimpleUser lengkap")

-- akun ke-2 Level 1 mulai dari bawah
local a2 = makeAccount(1, 2, 3, "Kedua")
fixPower(a2, 10000)
r = send("C2S_GetRank", {rank_type = 2})
rk = find(r, "S2C_GetRank")
check(rk.self_rank == 1002, "akun ke-2 (CP 10rb) di peringkat 1002 (di bawah 1000 bot + akun 1)", rk.self_rank)
fixPower(a2, 60000)
r = send("C2S_GetRank", {rank_type = 2})
rk = find(r, "S2C_GetRank")
check(rk.self_rank > 100 and rk.self_rank < 1002, "naik saat CP bertambah", rk.self_rank)

r = send("C2S_GetRank", {rank_type = 1})
rk = find(r, "S2C_GetRank")
check(#rk.ranks == 100 and rk.ranks[1].value1 >= rk.ranks[100].value1, "papan level")
r = send("C2S_GetRank", {rank_type = 10})
rk = find(r, "S2C_GetRank")
check(rk.ranks[1].user_info.user_id == a1.uid and rk.ranks[1].value1 == 30, "papan story: User #1 (30 bintang)")
check(rk.ranks[2].value1 <= 29, "bot di bawah User di story")
r = send("C2S_GetRank", {rank_type = 25})
check(#find(r, "S2C_GetRank").ranks == 100, "papan koleksi hero")
r = send("C2S_GetRank", {rank_type = 240001})
check(#find(r, "S2C_GetRank").ranks == 0, "papan mount: bot tidak ikut")
r = send("C2S_GetRank", {rank_type = 208101})
check(#find(r, "S2C_GetRank").ranks == 0, "Battle Soul Tower: User belum clear -> kosong")

section("Plan 8: BOT_OFF")
DB:setSetting("bot_visible", false)
r = send("C2S_GetRank", {rank_type = 2})
rk = find(r, "S2C_GetRank")
check(#rk.ranks == 2, "BOT_OFF -> hanya 2 akun User", #rk.ranks)
DB:setSetting("bot_visible", true)

section("Plan 8: cross-server cluster")
-- server lain harus lebih kuat agar terlihat di Top 100 gabungan (bot SEA-1 s/d ~1,8 jt CP)
makeAccount(2, 1, 4, "Dua")
fixPower(DB:getAccount(2, 1), 3000000)
makeAccount(16, 1, 1, "Fantasi")
fixPower(DB:getAccount(16, 1), 5000000)
local okScope = RankHandler.getScope(1, 300002)
check(#okScope == 2 and okScope[1] == 1 and okScope[2] == 2, "scope cluster normal = {1,2}")
login(1, 1)
r = send("C2S_GetRank", {rank_type = 300002})
rk = find(r, "S2C_GetRank")
local sids = {}
for _, e in ipairs(rk.ranks) do sids[e.user_info.server_id] = true end
check(rk.rank_type == 300002 and #rk.ranks == 100, "cross 300002 Top 100")
check(sids[1] and sids[2] and not sids[16], "cluster normal: SEA-1 + SEA-2, tanpa SEA-16")
login(16, 1)
r = send("C2S_GetRank", {rank_type = 300002})
rk = find(r, "S2C_GetRank")
sids = {}
for _, e in ipairs(rk.ranks) do sids[e.user_info.server_id] = true end
check(sids[16] and not sids[1] and not sids[2], "cluster fantasy: hanya SEA-16")

section("Plan 8: Observatory DEV-31")
login(31, 1)
r = send("C2S_GetRank", {rank_type = 2})
rk = find(r, "S2C_GetRank")
sids = {}
local tagged = true
for _, e in ipairs(rk.ranks) do
    sids[e.user_info.server_id] = true
    if not string.find(e.user_info.name, "^%[SEA%-%d+%] ") then tagged = false end
end
check(#rk.ranks == 100 and sids[1] and sids[2] and sids[16] and not sids[31], "global SEA-1/2/16, tanpa DEV-31")
check(tagged, "nama diberi tag [SEA-X]")
check(rk.ranks[1].user_info.user_id == DB:getAccount(16, 1).uid, "#1 global = User SEA-16 (5 jt CP)")
check(rk.self_rank == 0, "akun DEV tidak ikut papan")

section("Plan 8: Arena & Guild")
login(1, 1)
r = send("C2S_GetArenaTopInfo", {})
local ar = find(r, "S2C_GetArenaTopInfo")
-- Batch 5 / Plan 13: klasemen Arena asli (bukan CP) -> User baru mulai di bawah 1.000 bot
check(ar and ar.ret == RET.RET_OK and #ar.user_list == 100 and ar.user_arena_rank > 1000, "Arena top 100, User mulai di bawah bot",
      ar and ar.user_arena_rank)
check(#ar.user_list[2].heros == 6 and ar.user_list[2].is_robot == false, "arena: 6 hero, is_robot=false")
r = send("C2S_GetGuildRank", {})
local gr = find(r, "S2C_GetGuildRank")
check(gr and gr.ret == RET.RET_OK and #gr.rank_list == 0, "guild rank kosong sampai Batch 5")

-- ============================================================== Plan 9
section("Plan 9: Inspect pemain")
local bot = Engine.getTopBots(1, 3)[3]
r = send("C2S_GetUserBaseInfo", {user_id = bot.uid, server_id = 0})
local bi = find(r, "S2C_GetUserBaseInfo")
check(bi and bi.ret == RET.RET_OK and bi.name == bot.name and #bi.heros == 6 and bi.sid == 1, "base info bot")
r = send("C2S_GetUserDetailInfo", {user_id = bot.uid, param = 2, isPeek = false, server_id = 0})
local di = find(r, "S2C_GetUserDetailInfo")
check(di and di.ret == RET.RET_OK and di.param == 2 and di.isPeek == false, "detail bot: param diteruskan")
check(#di.user.heros == 6 and #di.user.formation == 6 and di.user.formation[1] == di.user.heros[1].id, "detail bot: formasi 6 hero")
local sumPow = 0
for _, p in ipairs(di.user.hero_powers) do sumPow = sumPow + p end
check(math.abs(sumPow - bot.power) <= 6, "hero_powers ~ total CP", sumPow .. " vs " .. bot.power)
r = send("C2S_GetUserDetailInfo", {user_id = a2.uid, isPeek = true})
di = find(r, "S2C_GetUserDetailInfo")
check(di and di.isPeek == true and di.user.name == "Kedua" and #di.user.heros == 1 and di.user.formation[2] == 0, "detail User (power compare)")
r = send("C2S_GetUserBaseInfo", {user_id = 90990001})
check(find(r, "S2C_GetUserBaseInfo").ret == RET.RET_ERROR, "uid tidak dikenal -> error")

section("Plan 9: jadwal RollNotice")
check(Gen.getWindow({hour = 3, min = 0}).min == 120, "03:00 dini hari 120-240")
check(Gen.getWindow({hour = 11, min = 29}).min == 45, "11:29 pagi")
check(Gen.getWindow({hour = 11, min = 30}).min == 15, "11:30 istirahat siang")
check(Gen.getWindow({hour = 18, min = 29}).min == 30, "18:29 sore")
local prime = Gen.getWindow({hour = 21, min = 0})
check(prime.min == 8 and prime.max == 20 and prime.burst, "21:00 prime-time + beruntun")
local lo, hi = 999, 0
for i = 1, 200 do
    local s = Gen.nextInterval({hour = 12, min = 0})
    if s < lo then lo = s end
    if s > hi then hi = s end
end
check(lo >= 15 and hi <= 35, "interval siang 15-35", lo .. "-" .. hi)

section("Plan 9: isi RollNotice")
local seq = 0
local function rnd() seq = (seq * 7 + 3) % 97; return seq / 97 end
local okFmt, n = true, 0
for i = 1, 60 do
    local nt = Gen.buildNotice(DB:getCurrentAccount(), rnd)
    if nt then
        n = n + 1
        local nm = string.match(nt.msg, "^([^,|]+)|1|%d+")
        if not nm or not DB.isBotUid(nt.send_id) and not DB.isUserUid(nt.send_id) then okFmt = false end
        if nt.send_id == DB:getCurrentUid() then okFmt = false end
        if nt.location[1] ~= 1 then okFmt = false end
    end
end
check(n >= 50, "pengumuman terbentuk", n)
check(okFmt, "format 'nama|1|pangkat,...' & bukan dari akun sendiri")
captured = {}
check(Gen.emit(rnd), "emit")
runScheduler()
local rn = find(captured, "S2C_RollNotice")
check(rn and rn.notice_id and rn.msg ~= "", "S2C_RollNotice terkirim")
DB:setSetting("bot_visible", false)
local fromUser = Gen.buildNotice(DB:getCurrentAccount(), rnd)
check(fromUser and fromUser.send_id == a2.uid, "BOT_OFF: pelaku = akun User lain di server")
login(31, 1)
check(Gen.buildNotice(DB:getCurrentAccount(), rnd) == nil, "DEV-31 + BOT_OFF: tanpa pengumuman")
DB:setSetting("bot_visible", true)
local dn = Gen.buildNotice(DB:getCurrentAccount(), rnd)
check(dn and string.find(dn.msg, "^%[SEA%-%d+%] "), "DEV-31: pelaku bertag [SEA-X]", dn and dn.msg)
-- timer: tidak berjalan tanpa sesi
DB:clearCurrentSession()
Gen.tick(1)
check(Gen.emit(rnd) == false, "tanpa sesi -> tidak ada pengumuman")

-- ---------------------------------------------------------------- simpan pesan untuk validasi proto
local out = io.open(WRITABLE .. "/captured_s2c.json", "wb")
out:write(json.encode(ALL)); out:close()
print(string.format("\nHASIL: %d PASS, %d FAIL  (pesan S2C tersimpan: %d)", PASS, FAIL, #ALL))
os.exit(FAIL == 0 and 0 or 1)
