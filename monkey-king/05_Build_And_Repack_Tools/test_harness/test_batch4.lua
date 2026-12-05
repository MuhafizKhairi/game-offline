-- Uji BATCH_4 (Plan 10-12): battle offline, formasi/upgrade/CP real-time, stage/tower/daily,
-- Server First Clear & voucher. Jalankan: lua55 test_batch4.lua (HARNESS_WRITABLE = folder kosong)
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
local tips = {}
G_Prompt = {showTip = function(_, s) table.insert(tips, s) end}

G_OfflineDB = require("app.offline.OfflineDB").new()
G_OfflineRouter = require("app.offline.OfflineRouter").new()
local DB = G_OfflineDB
local RET = MessageErrorConst
local Builder = require("app.offline.OfflineBattleBuilder")
local Inv = require("app.offline.OfflineInventory")
local HT = require("app.offline.handlers.HeroAndTeamHandler")
local SH = require("app.offline.handlers.StageAndDungeonHandler")
local Engine = require("app.offline.OfflineBotEngine")
local RankHandler = require("app.offline.handlers.RankHandler")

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

-- ============================================================== registrasi
section("Registrasi handler")
for _, n in ipairs({"C2S_GetNormalBattleReport", "C2S_ChangeHeroFormation", "C2S_ChangeEmbattle", "C2S_HeroLevelUp",
                    "C2S_HeroRankUp", "C2S_AddFightEquipment", "C2S_UpgradeEquipment", "C2S_ExecuteStage",
                    "C2S_FastExecuteStage", "C2S_GetChapterList", "C2S_ExecuteTower", "C2S_ExecuteDailyDungeon"}) do
    check(G_OfflineRouter:hasHandler(MessageIDConst["ID_" .. n]), n .. " terdaftar")
end

-- ============================================================== Plan 11: akun & CP awal
section("Plan 11: CP awal & S2C_GetUser.hero_powers")
local acc = makeAccount(1, 1, 1, "Budi")
check(acc and (acc.role.power or 0) > 0, "CP akun dihitung saat Flush", acc and acc.role.power)
local out = (select(2, login(1, 1)))
local user = find(out, "S2C_GetUser")
check(user and user.user.hero_powers and #user.user.hero_powers == 6, "S2C_GetUser punya hero_powers[6]")
check(user and user.user.hero_powers[1] == user.user.power, "hero_powers[1] = CP hero utama (tanpa hero lain)")
check(find(out, "S2C_GetChapterList") ~= nil, "Flush mengirim S2C_GetChapterList")
check(find(out, "S2C_GetBattleResource") ~= nil, "Flush mengirim S2C_GetBattleResource")
acc = DB:getCurrentAccount()

section("Plan 11: formasi")
local op = Inv.newOp(acc)
local hA = Inv.createHero(acc, 1101, op)      -- hero pendamping (base id dari config faksi)
local hB = Inv.createHero(acc, 1102, op)
local hC = Inv.createHero(acc, 1101, op)      -- base_id kembar dengan hA
Inv.flush(G_OfflineRouter, op); runScheduler()
local p0 = acc.role.power
out = send("C2S_ChangeHeroFormation", {pos = 2, hero_id = hA.id})
local rep = find(out, "S2C_ChangeHeroFormation")
check(rep and rep.ret == RET.RET_OK and rep.pos == 2, "pasang hero ke slot 2")
check(acc.modules.formation.hero_ids[2] == hA.id, "formation.hero_ids[2] tersimpan")
check(find(out, "S2C_GetFormation") ~= nil and find(out, "S2C_GetUser") ~= nil, "push GetFormation + GetUser")
check(acc.role.power > p0, "CP naik real-time setelah pasang hero", acc.role.power .. " vs " .. p0)
check(find(out, "S2C_GetUser").user.power == acc.role.power, "S2C_GetUser.power = CP baru")
local saved = DB:getAccountByUid(acc.uid)
check(saved.role.power == acc.role.power, "OfflineDB menyimpan CP baru")
out = send("C2S_ChangeHeroFormation", {pos = 3, hero_id = hC.id})
check(find(out, "S2C_ChangeHeroFormation").ret ~= RET.RET_OK, "base_id kembar ditolak")
out = send("C2S_ChangeHeroFormation", {pos = 3, hero_id = hB.id})
check(find(out, "S2C_ChangeHeroFormation").ret == RET.RET_OK, "pasang hero B ke slot 3")
out = send("C2S_ChangeHeroFormation", {pos = 3, hero_id = hA.id})
check(acc.modules.formation.hero_ids[3] == hA.id and acc.modules.formation.hero_ids[2] == hB.id, "pindah slot = tukar posisi")
local mainId = acc.modules.formation.hero_ids[1]
out = send("C2S_ChangeHeroFormation", {pos = 0, hero_id = mainId})
check(find(out, "S2C_ChangeHeroFormation").ret ~= RET.RET_OK, "hero utama tidak bisa dilepas")
local pBefore = acc.role.power
out = send("C2S_ChangeHeroFormation", {pos = 0, hero_id = hB.id})
rep = find(out, "S2C_ChangeHeroFormation")
check(rep.ret == RET.RET_OK and rep.old_hero_pos == 2 and acc.modules.formation.hero_ids[2] == 0, "lepas hero (pos 0)")
check(acc.role.power < pBefore, "CP turun setelah lepas hero")
send("C2S_ChangeHeroFormation", {pos = 2, hero_id = hB.id})
out = send("C2S_ChangeEmbattle", {positions = {2, 1, 3, 4, 5, 6}})
check(find(out, "S2C_ChangeEmbattle").ret == RET.RET_OK and acc.modules.formation.embattle[1] == 2, "ubah embattle")
out = send("C2S_ChangeEmbattle", {positions = {1, 1, 3, 4, 5, 6}})
check(find(out, "S2C_ChangeEmbattle").ret ~= RET.RET_OK, "embattle duplikat ditolak")
send("C2S_ChangeEmbattle", {positions = {1, 2, 3, 4, 5, 6}})

section("Plan 11: upgrade hero")
acc.role.level = 40
acc.currencies["3"] = 10000000
local itemId = 0
local itemCfg = require("app.config.item")
for i = 1, itemCfg.length() do
    local row = itemCfg.indexOf(i)
    if row.item_value and row.item_value > 0 then itemId = row.id; break end
end
acc.modules.items[tostring(itemId)] = 50
local lv0 = hA.level
out = send("C2S_HeroLevelUp", {id = hA.id, materials = {{id = itemId, num = 50}}})
check(find(out, "S2C_HeroLevelUp").ret == RET.RET_OK and hA.level > lv0, "HeroLevelUp menaikkan level", hA.level)
check(hA.level <= acc.role.level, "level hero <= level akun")
local opo = find(out, "S2C_OpObject")
check(opo and opo.hero and opo.hero.update and opo.item, "S2C_OpObject hero.update + item")
check((acc.modules.items[tostring(itemId)] or 0) < 50, "item EXP terpakai")
local pLv = acc.role.power
local gold0 = Inv.getCurrency(acc, 3)
out = send("C2S_HeroRankUp", {id = hA.id})
check(find(out, "S2C_HeroRankUp").ret == RET.RET_OK and hA.rank_lv == 1, "HeroRankUp rank_lv +1", hA.rank_lv)
check(acc.role.power > pLv, "CP naik setelah rank up")
check(Inv.getCurrency(acc, 3) <= gold0, "gold berkurang/tetap setelah rank up")
out = send("C2S_HeroStarLevelUp", {hero_id = hA.id})
check(find(out, "S2C_HeroStarLevelUp").ret == RET.RET_OK and hA.star_level == 1, "HeroStarLevelUp")
out = send("C2S_HeroAwaken", {hero_id = hA.id})
check(find(out, "S2C_HeroAwaken").ret == RET.RET_OK and hA.awaken_level == 1, "HeroAwaken")
out = send("C2S_HeroSkillLevelUp", {hero_id = hA.id})
rep = find(out, "S2C_HeroSkillLevelUp")
check(rep.ret == RET.RET_OK and rep.skill_level == 1, "HeroSkillLevelUp")

section("Plan 11: equipment")
op = Inv.newOp(acc)
local eq = Inv.createEquipment(acc, 101, op)
Inv.flush(G_OfflineRouter, op); runScheduler()
local pEq = acc.role.power
out = send("C2S_AddFightEquipment", {pos = 1, equip_param = {{slot = 1, id = eq.id}}})
check(find(out, "S2C_AddFightEquipment").ret == RET.RET_OK, "pakai equipment")
check(acc.role.power > pEq, "CP naik setelah pakai equipment")
out = send("C2S_UpgradeEquipment", {id = eq.id, times = 5})
rep = find(out, "S2C_UpgradeEquipment")
check(rep.ret == RET.RET_OK and eq.level == 6, "enhance equipment 5x", eq.level)
check(find(out, "S2C_OpObject").equipment ~= nil, "OpObject equipment.update")
out = send("C2S_RefineEquipment", {id = eq.id, type = 1, item = {}})
check(find(out, "S2C_RefineEquipment").ret == RET.RET_OK and eq.r_level == 1, "refine equipment")
local pWear = acc.role.power
out = send("C2S_ClearFightEquipment", {pos = 1, slot = 1})
check(find(out, "S2C_ClearFightEquipment").ret == RET.RET_OK and acc.role.power < pWear, "lepas equipment -> CP turun")
send("C2S_AddFightEquipment", {pos = 1, equip_param = {{slot = 1, id = eq.id}}})
out = select(2, login(1, 1))
acc = DB:getCurrentAccount()
local br = find(out, "S2C_GetBattleResource")
check(br and #br.battle_resource == 1 and br.battle_resource[1].id == eq.id, "equipment terpasang dikirim saat login")
check(find(out, "S2C_GetEquipment") and #find(out, "S2C_GetEquipment").equipments == 1, "S2C_GetEquipment berisi equipment akun")
hA = acc.modules.heroes.list[tostring(hA.id)]

-- ============================================================== Plan 10: battle builder
section("Plan 10: struktur BattleReport")
local function validateReport(report, label)
    local ok, why = true, ""
    local function bad(s) ok = false; why = s end
    for wi, w in ipairs(report.waves) do
        local camps, ids = {0, 0}, {}
        for _, m in ipairs(w.members) do
            if m.pos < 4 or m.pos > 9 then bad("pos di luar 4..9") end
            camps[m.camp] = camps[m.camp] + 1
            ids[m.id] = true
            if m.order_pos ~= m.camp * 65536 + m.pos_index * 256 + m.pos then bad("order_pos salah") end
        end
        if camps[1] > 6 or camps[2] > 6 then bad(">6 unit per camp") end
        local dead = {}
        for ri, r in ipairs(w.rounds) do
            if r.round_index ~= ri then bad("round_index tidak berurutan") end
            for _, t in ipairs(r.turns) do
                if dead[t.member] then bad("unit mati masih beraksi") end
                if not ids[t.member] then bad("turn.member tidak dikenal") end
                for ai, a in ipairs(t.actions) do
                    if a.deaths then
                        if ai == 1 then bad("deaths di action pertama") end
                        local prev = t.actions[ai - 1].oneAttack
                        for _, d in ipairs(a.deaths) do
                            dead[d.member_pos] = true
                            local seen = false
                            for _, inf in ipairs(prev.attack_infos) do
                                if inf.defense_member == d.member_pos then
                                    seen = true
                                    if inf.is_live then bad("target mati tapi is_live=true") end
                                end
                            end
                            if not seen then bad("death tanpa serangan sebelumnya") end
                        end
                    end
                    if a.oneAttack then
                        if dead[a.oneAttack.attack_pos] then bad("penyerang sudah mati") end
                        for _, inf in ipairs(a.oneAttack.attack_infos) do
                            if dead[inf.defense_member] and inf.type == 1 then bad("menyerang unit mati") end
                        end
                    end
                end
            end
        end
        for _, m in ipairs(w.members_final) do
            if dead[m.id] then bad("unit mati ada di members_final") end
        end
    end
    check(ok, label, why)
end

local userTeam = Builder.makeUserTeam(acc)
check(#userTeam.units == 3, "tim User = 3 hero formasi", #userTeam.units)
local main = nil
for _, u in ipairs(userTeam.units) do if u.is_leader then main = u end end
check(main and main.pos == 4, "hero utama di posisi 4 (embattle 1 + 3)")
local mon = Builder.makeMonsterTeam(1100112)
check(#mon.units >= 1 and mon.units[1].monster_id > 0, "tim monster dari monster_team 1100112", #mon.units)
local r1, res1 = Builder.fight({attacker = userTeam, defender = mon, seed = 42})
local r2, res2 = Builder.fight({attacker = userTeam, defender = mon, seed = 42})
validateReport(r1, "report valid (aturan FightReportCheck)")
check(res1.is_win == res2.is_win and res1.rounds == res2.rounds and res1.attack_hurt == res2.attack_hurt, "deterministik per seed")
check(#r1.skill_ids > 0, "skill_ids terisi untuk preload", #r1.skill_ids)
local skillOk = false
for _, sid in ipairs(r1.skill_ids) do if sid > 1000 then skillOk = true end end
check(skillOk, "skill id asli dari hero_skill_level")
local strong = Builder.makeUserTeam(acc)
for _, u in ipairs(strong.units) do u.power = u.power * 200 end
strong.power = strong.power * 200
local rs, ress = Builder.fight({attacker = strong, defender = mon, seed = 7})
validateReport(rs, "report menang valid")
check(ress.is_win and ress.star == 3 and #rs.waves[1].members_final >= #strong.units, "tim jauh lebih kuat menang 3 bintang")
local weak = Builder.makeUserTeam(acc)
for _, u in ipairs(weak.units) do u.power = 1 end
weak.power = 3
local rw, resw = Builder.fight({attacker = weak, defender = mon, seed = 7})
validateReport(rw, "report kalah valid")
check(not resw.is_win and resw.star == 0 and not rw.is_win, "tim lemah kalah")
-- PvP profil bot
local bot = Engine.getTopBots(1, 1)[1]
local botProfile = RankHandler.getProfile(bot.uid)
local rp, resp = Builder.fight({attacker = strong, defender = Builder.makeProfileTeam(botProfile), pk_type = 2, seed = 9})
validateReport(rp, "report PvP vs bot valid")
check(#rp.waves[1].members == #strong.units + 6, "PvP: 6 hero bot ikut", #rp.waves[1].members)
-- multi-wave
local rmw, resmw = Builder.fight({attacker = strong, waves = {mon, mon}, seed = 3})
validateReport(rmw, "report 2 wave valid")
check(#rmw.waves == 2 and resmw.is_win, "2 wave dimainkan berurutan")
-- cache & C2S_GetNormalBattleReport
local rid = Builder.storeReport(r1)
out = send("C2S_GetNormalBattleReport", {report_id = rid})
rep = find(out, "S2C_GetNormalBattleReport")
check(rep and rep.ret == RET.RET_OK and rep.report == r1 and rep.is_end == true, "GetNormalBattleReport mengembalikan report")
out = send("C2S_GetNormalBattleReport", {report_id = 1})
check(find(out, "S2C_GetNormalBattleReport").ret ~= RET.RET_OK, "report tidak dikenal -> ret error")

-- ============================================================== Plan 12: story
section("Plan 12: story stage")
-- hero diperkuat agar tamat chapter 1
for _, h in pairs(acc.modules.heroes.list) do h.level = 40; h.rank_lv = 10 end
HT.recalcPower(acc)
acc.recovers["4"].num = 999
local idx = SH.index()
local ch1 = idx.stagesOf[1]
check(ch1 and #ch1 > 1, "chapter 1 punya stage", ch1 and #ch1)
out = send("C2S_ExecuteStage", {stage_id = ch1[2]})
check(find(out, "S2C_ExecuteStage").ret ~= RET.RET_OK, "stage terkunci ditolak")
local voucher0 = acc.voucher_balance or 0
local allWin = true
for _, sid in ipairs(ch1) do
    out = send("C2S_ExecuteStage", {stage_id = sid})
    rep = find(out, "S2C_ExecuteStage")
    if not (rep and rep.ret == RET.RET_OK and rep.is_win and rep.stage.is_finished) then allWin = false; break end
    if not (rep.battle_report > 0 and Builder.getReport(rep.battle_report)) then allWin = false; break end
end
check(allWin, "semua stage chapter 1 menang & report tersimpan")
check(acc.modules.stages[tostring(ch1[1])].star >= 1, "bintang stage tersimpan")
check((acc.voucher_balance or 0) > voucher0, "voucher bertambah saat first clear boss chapter", acc.voucher_balance)
check(#tips > 0 and string.find(tips[#tips], "Voucher", 1, true), "tip voucher tampil")
local rec = DB:getServerRecord(1, "chapter_1")
check(rec and rec.uid == acc.uid, "Server First Clear chapter_1 dicatat atas nama User")
check(find(out, "S2C_NewFirstKill") ~= nil and find(out, "S2C_RollNotice") ~= nil, "NewFirstKill + RollNotice dikirim")
check(DB:setServerRecord(1, "chapter_2", DB.makeBotUid(1, 1)) == false, "bot dilarang mengambil First Clear")
local v1 = Engine.getUserProgress(acc, Engine.RANK.STORY_STAR)
check(v1 > 0, "rank_progress story terisi", v1)
local board, myRank = RankHandler.buildBoard(1, Engine.RANK.STORY_STAR, acc)
check(myRank == 1, "User #1 di leaderboard story (bot <= max-1)", myRank)
out = send("C2S_GetChapterInfo", {chapter_id = 1})
rep = find(out, "S2C_GetChapterInfo")
check(rep and #rep.stages == #ch1 and rep.stages[#ch1].first_kill, "GetChapterInfo + first_kill")
out = send("C2S_GetChapterList", {})
rep = find(out, "S2C_GetChapterList")
check(rep and rep.chapters[1].is_pass == true and rep.total_star > 0, "GetChapterList: chapter 1 is_pass")

section("Plan 12: sweep & kotak chapter")
local st1 = acc.modules.stages[tostring(ch1[1])]
local before = st1.count
out = send("C2S_FastExecuteStage", {stage_id = ch1[1], count = 3})
rep = find(out, "S2C_FastExecuteStage")
local cfg1 = require("app.config.story_stage").get(ch1[1])
local expect = math.min(3, math.max(cfg1.challenge_num - before, 0))
if cfg1.challenge_num == 0 then expect = 3 end
if expect > 0 then
    check(rep.ret == RET.RET_OK and #rep.rewards == expect, "sweep menghasilkan hadiah per putaran", #(rep.rewards or {}))
else
    check(rep.ret ~= RET.RET_OK, "sweep ditolak saat kuota habis")
end
out = send("C2S_FinishChapterBoxRwd", {ch_id = 1, box_type = 4})
check(find(out, "S2C_FinishChapterBoxRwd").ret == RET.RET_OK, "kotak tamat chapter diklaim")
out = send("C2S_FinishChapterBoxRwd", {ch_id = 1, box_type = 4})
check(find(out, "S2C_FinishChapterBoxRwd").ret ~= RET.RET_OK, "kotak tidak bisa diklaim 2x")

section("Plan 12: klaim First Clear oleh akun lain")
local acc2 = makeAccount(1, 2, 3, "Sari")
local claimed = acc2.modules.first_clear_claimed or {}
check(claimed["chapter_1"] == true, "akun ke-2 otomatis klaim hadiah First Clear chapter_1")
acc2 = select(1, login(1, 2))
check(DB:getServerRecord(1, "chapter_1").uid == acc.uid, "pemegang rekor tetap akun pertama")

section("Plan 12: tower")
acc = select(1, login(1, 1))
for _, h in pairs(acc.modules.heroes.list) do h.level = 40; h.rank_lv = 15; h.star_level = 5 end
HT.recalcPower(acc)
out = send("C2S_GetTower", {})
rep = find(out, "S2C_GetTower")
check(rep and rep.ret == RET.RET_OK and rep.tower.now_layer == 0, "GetTower awal")
local order = idx.towerOrder
out = send("C2S_ExecuteTower", {layer = order[2], star = 1})
check(find(out, "S2C_ExecuteTower").ret ~= RET.RET_OK, "lompat lantai ditolak")
local vt = acc.voucher_balance
local climbed = 0
for i = 1, 5 do
    out = send("C2S_ExecuteTower", {layer = order[i], star = 1})
    rep = find(out, "S2C_ExecuteTower")
    if rep and rep.ret == RET.RET_OK and rep.tower.now_layer == order[i] then climbed = climbed + 1 else break end
end
check(climbed == 5, "naik 5 lantai tower", climbed)
check(acc.voucher_balance > vt, "voucher tiap 5 lantai tower")
check(DB:getServerRecord(1, "tower_" .. order[5]) ~= nil, "rekor server tower lantai 5")
check(Engine.getUserProgress(acc, Engine.RANK.TOWER) == 5, "rank_progress tower = total bintang")
out = send("C2S_GetTowerBox", {layer = order[1]})
check(find(out, "S2C_GetTowerBox").ret == RET.RET_OK, "kotak lantai tower")
DB:advanceServerDay(1, 1)
out = send("C2S_FastExecuteTower", {})
rep = find(out, "S2C_FastExecuteTower")
check(rep and rep.ret == RET.RET_OK and #rep.award == 5 and rep.tower.now_layer == order[5], "sweep tower setelah reset harian", rep and #(rep.award or {}))

section("Plan 12: daily dungeon")
out = send("C2S_EnterDailyDungeonData", {})
rep = find(out, "S2C_EnterDailyDungeonData")
check(rep and rep.ret == RET.RET_OK and #rep.dds > 0, "EnterDailyDungeonData")
local dd = require("app.config.daily_dungeon").indexOf(1)
acc.role.level = math.max(acc.role.level, dd.level)
local remain0 = rep.dds[1].remain_count
out = send("C2S_ExecuteDailyDungeon", {id = dd.id, op_type = 1})
rep = find(out, "S2C_ExecuteDailyDungeon")
check(rep and rep.ret == RET.RET_OK and rep.is_pass and rep.battle_report_id > 0 and rep.remain_count == remain0 - 1, "tantang daily dungeon", rep and rep.remain_count)
if remain0 >= 2 then
    out = send("C2S_ExecuteDailyDungeon", {id = dd.id, op_type = 2})
    rep = find(out, "S2C_ExecuteDailyDungeon")
    check(rep.ret == RET.RET_OK and rep.battle_report_id == 0 and rep.remain_count == remain0 - 2, "sweep daily dungeon")
end

-- ---------------------------------------------------------------- simpan pesan untuk validasi proto
local out2 = io.open(WRITABLE .. "/captured_s2c.json", "wb")
out2:write(json.encode(ALL)); out2:close()
print(string.format("\nHASIL: %d PASS, %d FAIL  (pesan S2C tersimpan: %d)", PASS, FAIL, #ALL))
os.exit(FAIL == 0 and 0 or 1)
