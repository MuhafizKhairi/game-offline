-- =============================================================================
-- test_batch8.lua - BATCH_8 / Plan 23: importer extra.assets offline (GameAssetManager)
--   titipan USB /sdcard/Android/data/com.playbest.zzxy/files/offline/extra.assets
--   -> disalin bertahap ke writablePath .. "extra.assets" -> initDownloadAssets("extra")
-- =============================================================================
require("env")
local PASS, FAIL = 0, 0
local function check(cond, label, extra)
    if cond then PASS = PASS + 1 else FAIL = FAIL + 1 print("  FAIL " .. label .. (extra and ("  -> " .. tostring(extra)) or "")) end
end
local function section(s) print("== " .. s) end

-- ---------------------------------------------------------------- stub tambahan
package.preload["app.assets.RemoteConfig"] = function() return {} end
package.preload["app.utils.SchedulerHelper"] = function() return {} end
AssetExtrasManager = {EventCode = {ALREADY_UP_TO_DATE = 4}, State = {}}
local TICKS = {}
local unscheduled = {}
local nextId = 0
cc.Director = {getInstance = function() return {getScheduler = function() return {
    scheduleScriptFunc = function(_, fn) nextId = nextId + 1 TICKS[nextId] = fn return nextId end,
    unscheduleScriptEntry = function(_, id) TICKS[id] = nil unscheduled[id] = true end,
} end} end}
local PLATFORM = 3
cc.PLATFORM_OS_ANDROID = 3
cc.Application = {getInstance = function() return {getTargetPlatform = function() return PLATFORM end} end}
local restarted = 0
local freeMB = 100000
G_NativeAgent = {restartApp = function() restarted = restarted + 1 end, getFreeDiskSize = function() return freeMB end}
local tips = {}
G_Prompt = {showTip = function(_, s) table.insert(tips, s) end}

local GAM = require("app.assets.GameAssetManager")
GAM.OFFLINE_COPY_CHUNK = 1024 * 1024
GAM.OFFLINE_CHUNKS_PER_TICK = 3

local STAGE = WRITABLE .. "stage_sdcard/"
os.execute('mkdir "' .. STAGE:gsub("/", "\\") .. '" 2>nul')
GAM.OFFLINE_STAGE_DIRS = {WRITABLE .. "tidak_ada/", STAGE}

local function size(p) local f = io.open(p, "rb") if not f then return nil end local n = f:seek("end") f:close() return n end
local function readAll(p) local f = io.open(p, "rb") if not f then return nil end local s = f:read("a") f:close() return s end
local function writeAll(p, s) local f = assert(io.open(p, "wb")) f:write(s) f:close() end

local function newMgr()
    local m = setmetatable({}, {__index = GAM})
    m.dispatched = {}
    m.signal = {dispatch = function(_, ev, code) table.insert(m.dispatched, {ev, code}) end}
    m.inits = {}
    m._assetExtrasManager = {initDownloadAssets = function(_, name) table.insert(m.inits, name) end}
    return m
end
local function runTicks(limit)
    local n = 0
    while next(TICKS) and n < (limit or 1000) do
        for id, fn in pairs(TICKS) do fn(0.016) end
        n = n + 1
    end
    return n
end

-- data uji 7,5 MB pola tidak berulang per blok (deteksi salah urut potongan)
local parts = {}
for i = 1, 30 do parts[i] = string.rep(string.format("%08d", i), 32768) end   -- 30 x 256 KB
local DATA = table.concat(parts) .. "TAIL"
local DST = WRITABLE .. "extra.assets"

section("Plan 23: tanpa titipan -> langsung ALREADY_UP_TO_DATE")
os.remove(STAGE .. "extra.assets"); os.remove(DST)
local m = newMgr()
m:checkExtra()
check(#m.dispatched == 1 and m.dispatched[1][1] == "extra" and m.dispatched[1][2] == 4, "dispatch sinkron ALREADY_UP_TO_DATE")
check(next(TICKS) == nil, "tidak ada scheduler")

section("Plan 23: titipan extra.assets -> salin bertahap + initDownloadAssets + restart")
writeAll(STAGE .. "extra.assets", DATA)
local path, sz = GAM:findOfflineStagedExtra()
check(path == STAGE .. "extra.assets" and sz == #DATA, "findOfflineStagedExtra memilih folder yang ada", path)
m = newMgr()
m:checkExtra()
check(#m.dispatched == 0 and next(TICKS) ~= nil, "impor async berjalan, dispatch ditunda")
local ticks = runTicks()
check(ticks >= 3, "disalin dalam beberapa frame", ticks)
check(size(DST) == #DATA and readAll(DST) == DATA, "isi writable/extra.assets identik")
check(size(DST .. ".offline_tmp") == nil, "file sementara dibersihkan")
check(size(STAGE .. "extra.assets") == nil, "titipan dihapus setelah tersalin")
check(m.inits[1] == "extra", "initDownloadAssets('extra') dipanggil")
check(restarted == 1 and #m.dispatched == 0, "Android -> restartApp", restarted)

section("Plan 23: ukuran sama -> tidak disalin ulang + mount extra.assets saat startup")
writeAll(STAGE .. "extra.assets", DATA)
m = newMgr()
m:checkExtra()
check(#m.dispatched == 1 and next(TICKS) == nil, "langsung lanjut tanpa salin")
check(size(STAGE .. "extra.assets") == nil, "titipan duplikat dihapus")
check(m.inits[1] == "extra", "startup tanpa salin tetap memanggil initDownloadAssets('extra') bila extra.assets ada")

section("Plan 23: versi baru + keep_staged + non-Android")
local DATA2 = DATA .. "v2"
writeAll(STAGE .. "extra.assets", DATA2)
writeAll(STAGE .. "keep_staged", "1")
PLATFORM = 1
m = newMgr()
m:checkExtra()
runTicks()
check(readAll(DST) == DATA2, "extra.assets ditimpa versi baru")
check(size(STAGE .. "extra.assets") == #DATA2, "keep_staged -> titipan dipertahankan")
check(#m.dispatched == 1 and restarted == 1, "non-Android -> lanjut tanpa restart")
os.remove(STAGE .. "keep_staged"); os.remove(STAGE .. "extra.assets")

section("Plan 23: ukuran sama tapi isi beda -> tetap disalin ulang")
local DATA3 = DATA .. "v3"
writeAll(STAGE .. "extra.assets", DATA3)
m = newMgr()
m:checkExtra()
runTicks()
check(readAll(DST) == DATA3, "isi beda (ukuran sama) terdeteksi & ditimpa")

section("Plan 23: ruang kosong kurang -> batal aman")
writeAll(STAGE .. "extra.assets", DATA .. "v4x")
freeMB = 10
m = newMgr()
m:checkExtra()
check(#m.dispatched == 1 and next(TICKS) == nil and readAll(DST) == DATA3, "tidak menyalin, extra lama utuh")
check(tips[#tips] and tips[#tips]:find("Ruang kosong kurang") ~= nil, "tip ruang kosong", tips[#tips])
os.remove(STAGE .. "extra.assets"); os.remove(DST)
freeMB = 100000

-- =============================================================================
section("Plan 24: auto-backup save (.bak / .tmp) + cermin USB + pulihkan")
local ODB = require("app.offline.OfflineDB")
local UD = WRITABLE .. "userdata/"
local MIR = WRITABLE .. "cermin_saves/"
os.execute('mkdir "' .. MIR:gsub("/", "\\") .. '" 2>nul')
ODB.MIRROR_ENABLED = true
writeAll(WRITABLE .. "blok", "file, bukan folder")      -- folder di bawahnya mustahil dibuat
ODB.MIRROR_DIRS = {WRITABLE .. "blok/sub/", MIR}
local META = "offline_global_meta.json"
local decode = function(s) local ok, v = pcall(json.decode, s) return ok and v or nil end

local db = ODB.new()
check(db:_mirrorDir() == MIR, "folder cermin pertama yang bisa ditulis dipakai", db:_mirrorDir())
check(readAll(MIR .. META) == readAll(UD .. META), "meta baru langsung dicermin")
db:getMeta().settings.uji_b8 = 1
check(db:saveMeta(), "saveMeta")
db:flush()
check(readAll(MIR .. META) == readAll(UD .. META), "cermin = file internal setelah simpan + flush")
db:getMeta().settings.uji_b8 = 2
db:saveMeta()
local bak = decode(readAll(UD .. META .. ".bak") or "")
check(bak and bak.settings and bak.settings.uji_b8 == 1, ".bak = versi simpan sebelumnya")
check(decode(readAll(MIR .. META)).settings.uji_b8 == 1, "simpan < 60 dtk -> cermin ditunda (hemat tulis)")
check(db._mirrorPending[META] == true, "cermin tertunda dicatat")
db:flush()
check(decode(readAll(MIR .. META)).settings.uji_b8 == 2 and db._mirrorPending[META] == nil, "flush/background -> cermin menyusul")
db:_writeJson("offline_server_5.json", {server_id = 5, uji = "b8"})
check(decode(readAll(MIR .. "offline_server_5.json")).uji == "b8", "file server ikut dicermin")

writeAll(UD .. META, "{rusak")
local db2 = ODB.new()
check(db2:getMeta().settings.uji_b8 == 1, "file utama rusak -> memakai .bak", db2:getMeta().settings.uji_b8)
os.remove(UD .. META)
writeAll(UD .. META .. ".tmp", readAll(MIR .. META))
local fromTmp = db2:_readJson(META)
check(fromTmp and fromTmp.settings.uji_b8 == 2, "file utama hilang -> memakai .tmp utuh (HP mati saat rename)")
os.remove(UD .. META .. ".tmp")

-- install ulang: userdata kosong -> dipulihkan otomatis dari cermin
for _, f in ipairs({META, META .. ".bak", "offline_server_5.json", "offline_server_5.json.bak"}) do os.remove(UD .. f) end
local db3 = ODB.new()
check(db3:getMeta().settings.uji_b8 == 2, "userdata kosong -> meta dipulihkan dari cermin")
check(decode(readAll(UD .. "offline_server_5.json") or "") ~= nil, "file server dipulihkan dari cermin")

-- RESTORE_NOW: timpa save HP dengan cadangan yang dipush dari PC
local m3 = decode(readAll(MIR .. META)); m3.settings.uji_b8 = 99
writeAll(MIR .. META, json.encode(m3))
writeAll(MIR .. "RESTORE_NOW", "1")
local db4 = ODB.new()
check(db4:getMeta().settings.uji_b8 == 99, "RESTORE_NOW -> save cermin menimpa userdata")
check(size(MIR .. "RESTORE_NOW") == nil and size(UD .. META .. ".before_restore") ~= nil, "flag dihapus + salinan .before_restore")
ODB.MIRROR_ENABLED = false
local db5 = ODB.new()
check(db5:_mirrorDir() == nil, "MIRROR_ENABLED=false -> tanpa cermin")
ODB.MIRROR_ENABLED = nil

-- =============================================================================
section("Plan 24+: Audio SFX/Dialog/Combat & Chapter 1 Starter Level 1")
OFFLINE_MODE = true
Lang = Lang or {CN = "zh", EN = "en", JA = "jp"}
Lang.lang = "en"
Lang.voiceLang = "en"
G_UserData = {getBase = function() return {getLevel = function() return 1 end} end}
G_Parameter = {get = function() return 78 end}
package.preload["app.scene.view.test.fightSkill.FightSkillTool"] = function() return {TEST_WAV = false} end
package.preload["app.manager.ResouceExManager"] = function() return {getInstance = function() return {addResource = function() end} end} end
local AudioManager = require("app.manager.AudioManager")
local am = AudioManager.new()
check(am:isSoundValid() == true, "AudioManager:isSoundValid() = true di OFFLINE_MODE walau level 1 & voiceLang='en'")

local existMap = {["res/i18n/en/audio/voice/story1_101.acb"] = true}
local oldIsExist = cc.FileUtils:getInstance().isFileExist
cc.FileUtils:getInstance().isFileExist = function(_, p) return existMap[p] == true end
local Path = require("app.utils.Path")
check(Path.getVoiceLanguagePath("audio/voice/story1_101.acb") == "res/i18n/en/audio/voice/story1_101.acb",
    "Path.getVoiceLanguagePath memakai dubbing i18n jika file tersedia")
check(Path.getVoiceLanguagePath("audio/voice/effects_story_101.acb") == "audio/voice/effects_story_101.acb",
    "Path.getVoiceLanguagePath fallback ke audio/voice/ jika tidak ada di i18n (SFX dialog)")
cc.FileUtils:getInstance().isFileExist = oldIsExist

-- Uji akun baru Level 1 (1 hero starter, CP ~1232) menamatkan Chapter 1 (100101..100104)
-- Disambiguasi ID 31145 yang dipakai ganda di MessageIDConst (GeneralNewGuide vs UpdateCarnivalActivityQuest)
if MessageIDConst.ID_S2C_GeneralNewGuide then
    ID_NAME[MessageIDConst.ID_S2C_GeneralNewGuide] = "S2C_GeneralNewGuide"
end
local captured = {}
local ALL_S2C = {}
G_NetworkManager = {
    receiveOfflineBuffer = function() end,
    receiveOfflineTable = function(_, id, msg)
        local rec = {id = id, name = ID_NAME[id], msg = msg}
        table.insert(captured, rec)
        if rec.name then
            table.insert(ALL_S2C, {name = rec.name, msg = msg})
        end
    end,
}
G_OfflineDB = ODB.new()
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
G_OfflineDB:setSelectedSlot(1, 2)
send("C2S_Login", {token = ODB.makeLoginToken(1, 2), sid = 1})
send("C2S_Create", {name = "", type = 1})
send("C2S_Flush", {})
send("C2S_ChangeName", {name = "HaeStarter"})
local starter = G_OfflineDB:getCurrentAccount()
check(starter and starter.role.level == 1 and (starter.role.power or 0) < 2000, "akun baru Level 1 CP ~1232", starter and starter.role.power)
local ch1Stages = {100101, 100102, 100103, 100104}
local ch1AllWin = true
for _, sid in ipairs(ch1Stages) do
    local outMsgs = send("C2S_ExecuteStage", {stage_id = sid})
    local rep = find(outMsgs, "S2C_ExecuteStage")
    if not (rep and rep.is_win and rep.stage and rep.stage.is_finished) then
        ch1AllWin = false
        break
    end
end
check(ch1AllWin, "akun baru Level 1 menang semua stage Chapter 1 (100101..100104)")
check((starter.role.level or 1) == 4, "tamat Chapter 1 menaikkan level akun tepat ke Level 4 (pve_exp=2)", starter.role.level)

-- Uji Node 1_12 (PopupCreateName -> C2S_SaveStoryPoint dengan param nama) & Node 1_13
local sp12 = find(send("C2S_SaveStoryPoint", {story_id = 1, story_point = 12, param = "HaeFinal"}), "S2C_SaveStoryPoint")
check(sp12 and sp12.ret == 1 and sp12.story_id == 1 and sp12.story_point == 12, "S2C_SaveStoryPoint Node 1_12 OK (PopupCreateName tidak freeze)")
check(starter.name == "HaeFinal", "C2S_SaveStoryPoint param mengubah nama akun", starter.name)
local sp13 = find(send("C2S_SaveStoryPoint", {story_id = 1, story_point = 13}), "S2C_SaveStoryPoint")
check(sp13 and sp13.ret == 1 and sp13.story_point == 13, "S2C_SaveStoryPoint Node 1_13 OK (tamat Chapter 1)")

-- Uji relogin & Flush mem-push S2C_GetStoryPoint (supaya Chapter 1 tidak mengulang dari awal)
local flushMsgs = send("C2S_Flush", {})
local gsp = find(flushMsgs, "S2C_GetStoryPoint")
check(gsp and gsp.ret == 1 and gsp.story_points and gsp.story_points[1] and gsp.story_points[1].Key == 1 and gsp.story_points[1].Value == 13,
    "C2S_Flush mem-push S2C_GetStoryPoint {Key=1, Value=13}")

-- Uji Branch 1-1 (201101..201107) dengan 1 hero starter + buka peti stage_box 60001 & GetAllAwardBox
local br1AllWin = true
for sid = 201101, 201107 do
    local rep = find(send("C2S_ExecuteStage", {stage_id = sid}), "S2C_ExecuteStage")
    if not (rep and rep.is_win and rep.stage and rep.stage.is_finished) then
        br1AllWin = false
        break
    end
end
check(br1AllWin, "akun baru 1 hero starter menang semua stage Branch 1-1 (201101..201107)")
local sb = find(send("C2S_ReceiveStageBox", {stage_id = 201102}), "S2C_ReceiveStageBox")
check(sb and sb.ret == 1, "C2S_ReceiveStageBox 201102 (box 60001 -> Breakthrough Pill) OK")
local Inv = require("app.offline.OfflineInventory")
check(Inv.getAmount(starter, Inv.TYPE_ITEM, 131) >= 10, "box 60001 memberikan >= 10 Breakthrough Pill (item 131)", Inv.getAmount(starter, Inv.TYPE_ITEM, 131))
local gab = find(send("C2S_GetAllAwardBox", {chapter_id = 20101}), "S2C_GetAllAwardBox")
check(gab and gab.ret == 1 and #gab.box_type == 4 and #gab.stage_ids == 2 and #gab.awards > 0, "C2S_GetAllAwardBox 20101 klaim sisa peti stage + 4 peti chapter")
local wec = find(send("C2S_GetWorldExploreChapterReward", {id = 10001}), "S2C_GetWorldExploreChapterReward")
check(wec and wec.ret == 1 and wec.id == 10001 and #wec.awards > 0, "C2S_GetWorldExploreChapterReward OK")
local rst = find(send("C2S_ResetStage", {stage_id = 201107}), "S2C_ResetStage")
check(rst and rst.ret == 1 and rst.stage and rst.stage.execute_count == 0 and rst.stage.reset_count == 1, "C2S_ResetStage OK")
local aoh = find(send("C2S_AllOrangeHero", {}), "S2C_AllOrangeHero")
check(aoh and aoh.ret == 1 and type(aoh.histroy) == "table", "C2S_AllOrangeHero OK")

-- =============================================================================
section("PLAN FIX 1: Promosi Stat (30870), Function Manual (36342), Bind Akun (33071) & Klaim Semua Stage Box (30364)")
local beforePower = starter.role.power or 0
local beforeOffLv = starter.role.officer_level or 0
local upOff = find(send("C2S_UpOfficerLevel", {}), "S2C_UpOfficerLevel")
check(upOff and upOff.ret == 1 and upOff.level == beforeOffLv + 1, "C2S_UpOfficerLevel (30870) menaikkan officer_level dari 0 ke 1", upOff and upOff.level)
check((starter.role.officer_level or 0) == 1 and (starter.role.power or 0) > beforePower, "Promosi officer_level=1 menaikkan CP akun (+12000)", starter.role.power)

local fmi = find(send("C2S_GetFuncManualInfo", {}), "S2C_GetFuncManualInfo")
check(fmi and fmi.ret == 1 and type(fmi.func_manuals) == "table" and #fmi.func_manuals > 0, "C2S_GetFuncManualInfo (36342) mengembalikan daftar func_manuals", fmi and #(fmi.func_manuals or {}))
local fma = find(send("C2S_GetFuncManualAward", {funcId = 101}), "S2C_GetFuncManualAward")
check(fma and fma.ret == 1 and fma.funcId == 101 and type(fma.awards) == "table" and #fma.awards > 0, "C2S_GetFuncManualAward klaim hadiah Function Manual #101")

local ingotBeforeBind = Inv.getAmount(starter, Inv.TYPE_RESOURCE, 2)
local tokenBeforeBind = Inv.getAmount(starter, Inv.TYPE_ITEM, 7)
local bindRep = find(send("C2S_BindAccountAward", {}), "S2C_BindAccountAward")
check(bindRep and bindRep.ret == 1 and type(bindRep.awards) == "table" and #bindRep.awards >= 2, "C2S_BindAccountAward (33071) memberikan hadiah bind akun")
check(starter.role.bind_ac_award == true, "acc.role.bind_ac_award = true setelah klaim")
check(Inv.getAmount(starter, Inv.TYPE_RESOURCE, 2) == ingotBeforeBind + 200 and Inv.getAmount(starter, Inv.TYPE_ITEM, 7) == tokenBeforeBind + 2,
    "Bind akun menambah +200 Ingot (res 2) & +2 Item 7 (Jade Token)")

-- =============================================================================
section("PLAN FIX 1.1: Multi-Language Voice Fallback + New Guide 2.0 + AimGuide + Smart Level Curve + Popup Tap Fix")

-- 1) Multi-language voice fallback (voiceLang = 'id' -> fallback ke 'en' -> fallback ke 'res/audio/voice/...')
local existMap2 = {
    ["i18n/en/audio/voice/1508_attack1.mp3"] = true,
    ["res/audio/voice/2401_skill.mp3"] = true,
}
cc.FileUtils:getInstance().isFileExist = function(_, p) return existMap2[p] == true end
Lang.voiceLang = "id"
check(Path.getVoiceLanguagePath("audio/voice/1508_attack1.mp3") == "i18n/en/audio/voice/1508_attack1.mp3",
    "Path.getVoiceLanguagePath fallback dari voiceLang='id' ke i18n/en/ tanpa prefix res/")
check(Path.getVoiceLanguagePath("audio/voice/2401_skill.mp3") == "res/audio/voice/2401_skill.mp3",
    "Path.getVoiceLanguagePath fallback ke res/audio/voice/ bila tidak ada di i18n")
cc.FileUtils:getInstance().isFileExist = oldIsExist
Lang.voiceLang = "en"

-- 2) Alur Penuh Tutorial New Guide 2.0 di SEA-1 (Slot 3)
G_OfflineDB:setSelectedSlot(1, 3)
send("C2S_Login", {token = ODB.makeLoginToken(1, 3), sid = 1})
local crNew = find(send("C2S_Create", {name = "", type = 5, is_skip = false}), "S2C_Create")
check(crNew and crNew.ret == 1, "C2S_Create type=5 (New Guide 2.0) OK")
local flNew = send("C2S_Flush", {})
local uNew = find(flNew, "S2C_GetUser")
local aimInit = find(flNew, "S2C_NotifyMissionInfo")
local accNew = G_OfflineDB:getCurrentAccount()
check(uNew and uNew.user and uNew.user.is_new_guide == true and uNew.user.new_process == 1 and uNew.user.camp == 5 and uNew.user.skip_guide == 0,
    "S2C_GetUser akun baru New Guide 2.0 memiliki is_new_guide=true, new_process=1, camp=5, skip_guide=0")
check(aimInit and aimInit.mission_id == 201101 and aimInit.award_state == 0,
    "C2S_Flush mem-push S2C_NotifyMissionInfo (33550) mission_id=201101, award_state=0")

-- Prolog Chapter 1 New Guide 2.0 (stage 100105, 100106, 100107 + story_point 1..6)
local prologWin = true
for idx, sid in ipairs({100105, 100106, 100107}) do
    send("C2S_SaveStoryPoint", {story_id = 1, story_point = idx})
    local rep = find(send("C2S_ExecuteStage", {stage_id = sid}), "S2C_ExecuteStage")
    if not (rep and rep.is_win and rep.stage and rep.stage.is_finished) then
        prologWin = false
        break
    end
end
send("C2S_SaveStoryPoint", {story_id = 1, story_point = 6})
check(prologWin, "Akun baru New Guide 2.0 menang semua stage Prolog Chapter 1 (100105..100107)")
check(accNew.role.level == 3, "Tamat Prolog Chapter 1 New Guide 2.0 menaikkan level ke Lv.3 (role_new.lua: 10+10 EXP)", accNew.role.level)

-- Pilih Faksi & Nama di ujung Prolog (ID_C2S_SetRoleCamp = 30085)
local setCampMsgs = send("C2S_SetRoleCamp", {camp = 2, is_skip = false, name = "HaeWukong"})
local setCampRep = find(setCampMsgs, "S2C_SetRoleCamp")
local setCampForm = find(setCampMsgs, "S2C_GetFormation")
check(setCampRep and setCampRep.ret == 1 and accNew.role.camp == 2 and accNew.role.base_id == 7002 and accNew.name == "HaeWukong",
    "C2S_SetRoleCamp mengubah camp=2, base_id=7002, name='HaeWukong'")
check(accNew.role.guide_id == 201, "C2S_SetRoleCamp is_skip=false mencatat guide_id=201 (qiming selesai)", accNew.role.guide_id)
local yanSlot2Id = accNew.modules.formation.hero_ids[2]
local yanUnit = yanSlot2Id and accNew.modules.heroes.list[tostring(yanSlot2Id)]
check(setCampForm and yanUnit and yanUnit.base_id == 2402,
    "C2S_SetRoleCamp langsung memberikan Elder Sister Yan (2402) di slot 2 formasi & push S2C_GetFormation", yanUnit and yanUnit.base_id)

-- Gating drawActive di bawah Lv.15 pada SEA-1..30 (tanpa forced event)
local caEarly = find(send("C2S_GetCustomActivityInfo", {}), "S2C_GetCustomActivityInfo")
check(caEarly and type(caEarly.drawActive) == "table" and #caEarly.drawActive == 0,
    "S2C_GetCustomActivityInfo menahan drawActive={} saat level < 15 di SEA-1 agar tidak membajak RecruitMainView")

-- Stage 201101 -> AimGuide 201101 selesai (award_state=1) -> klaim C2S_GetTargetMissionReward (+1 Item 7)
local st201101Msgs = send("C2S_ExecuteStage", {stage_id = 201101})
local aim201101 = find(st201101Msgs, "S2C_NotifyMissionInfo")
check(aim201101 and aim201101.mission_id == 201101 and aim201101.award_state == 1,
    "Tamat 201101 mem-push S2C_NotifyMissionInfo mission_id=201101, award_state=1")
local tokBeforeAim = Inv.getAmount(accNew, Inv.TYPE_ITEM, 7)
local aimRwdMsgs = send("C2S_GetTargetMissionReward", {})
local aimRwdRep = find(aimRwdMsgs, "S2C_GetTargetMissionReward")
local aimNext = find(aimRwdMsgs, "S2C_NotifyMissionInfo")
check(aimRwdRep and aimRwdRep.ret == 1 and aimRwdRep.id == 201101 and Inv.getAmount(accNew, Inv.TYPE_ITEM, 7) == tokBeforeAim + 1,
    "C2S_GetTargetMissionReward (33551) memberikan +1 Item 7 (Jade Token)")
check(aimNext and aimNext.mission_id == 201102, "AimGuide berlanjut ke mission_id=201102", aimNext and aimNext.mission_id)

-- Tutorial 1x Gold Recruit via C2S_GeneralNewGuide (30042) -> Kong Kong (2401) + auto-slot 2
local gen1Msgs = send("C2S_GeneralNewGuide", {
    guideid = 504,
    sub_msgid = MessageIDConst.ID_C2S_RecruitGoldOne,
    sub_msg = "",
})
local gen1Rep = find(gen1Msgs, "S2C_GeneralNewGuide")
local rec1Rep = find(gen1Msgs, "S2C_RecruitGoldOne")
check(gen1Rep and gen1Rep.ret == 1 and gen1Rep.guide_id == 504, "S2C_GeneralNewGuide (30043) guide_id=504 OK")
check(rec1Rep and rec1Rep.ret == 1 and rec1Rep.awards and rec1Rep.awards[1] and rec1Rep.awards[1].value == 2401,
    "1x Gold Recruit pertama tutorial menjamin hero Kong Kong (2401)")
local s2AfterZ1 = accNew.modules.heroes.list[tostring(accNew.modules.formation.hero_ids[2] or 0)]
local s3AfterZ1 = accNew.modules.heroes.list[tostring(accNew.modules.formation.hero_ids[3] or 0)]
check(s2AfterZ1 and s2AfterZ1.base_id == 2401 and s3AfterZ1 and s3AfterZ1.base_id == 2402,
    "Setelah zhaomu1: Kong Kong (2401) menjadi hero ke-3 di slot 2 (shengji1) & Sister Yan (2402) di slot 3",
    tostring(s2AfterZ1 and s2AfterZ1.base_id) .. "/" .. tostring(s3AfterZ1 and s3AfterZ1.base_id))

-- Tamatkan sisa Branch 1-1 (201102..201107) -> klaim Send Orange Hero (all_orange_hero_new.lua id=1 -> +10 Item 7)
for sid = 201102, 201107 do
    send("C2S_ExecuteStage", {stage_id = sid})
end
local tokBeforeOh = Inv.getAmount(accNew, Inv.TYPE_ITEM, 7)
local ohNewRep = find(send("C2S_AllOrangeHero", {}), "S2C_AllOrangeHero")
check(ohNewRep and ohNewRep.ret == 1 and Inv.getAmount(accNew, Inv.TYPE_ITEM, 7) == tokBeforeOh + 10,
    "C2S_AllOrangeHero pada akun New Guide 2.0 membaca all_orange_hero_new.lua (+10 Item 7 setelah 201107)")

-- Tutorial 10x Gold Recruit via C2S_GeneralNewGuide (30042) -> acak, minimal 1 hero Oranye ke atas (color >= 5)
local gen10Msgs = send("C2S_GeneralNewGuide", {
    guideid = 1205,
    sub_msgid = MessageIDConst.ID_C2S_RecruitGoldTen,
    sub_msg = "",
})
local rec10Rep = find(gen10Msgs, "S2C_RecruitGoldTen")
local GH8 = require("app.offline.handlers.GachaHandler")
local orangePlusCount = 0
for _, a in ipairs((rec10Rep and rec10Rep.awards) or {}) do
    if a.type == Inv.TYPE_HERO and GH8.heroColor(a.value) >= 5 then
        orangePlusCount = orangePlusCount + 1
    end
end
check(rec10Rep and rec10Rep.ret == 1 and #rec10Rep.awards == 10 and orangePlusCount >= 1,
    "10x Gold Recruit pertama tutorial (zhaomu2) acak & menjamin minimal 1 hero Oranye ke atas (color>=5)",
    orangePlusCount)

-- Naikkan level akun ke Lv.15 -> drawActive terbuka
local SH = require("app.offline.handlers.StageAndDungeonHandler")
SH.addRoleExp(accNew, 1000, G_OfflineRouter)
check((accNew.role.level or 1) >= 15, "Akun naik ke Lv.15+", accNew.role.level)
local caLv15 = find(send("C2S_GetCustomActivityInfo", {}), "S2C_GetCustomActivityInfo")
check(caLv15 and type(caLv15.drawActive) == "table" and #caLv15.drawActive > 0,
    "S2C_GetCustomActivityInfo membuka drawActive setelah mencapai Lv.15+")

-- 3) Tombol "Lewati Panduan" (is_skip = true di SetRoleCamp pada SEA-16)
G_OfflineDB:setSelectedSlot(16, 1)
send("C2S_Login", {token = ODB.makeLoginToken(16, 1), sid = 16})
send("C2S_Create", {name = "", type = 5, is_skip = false})
send("C2S_Flush", {})
send("C2S_SetRoleCamp", {camp = 1, is_skip = true, name = "SkipTester"})
local accSkip = G_OfflineDB:getCurrentAccount()
check(accSkip and accSkip.role.camp == 1 and accSkip.role.skip_guide == 1 and (accSkip.role.guide_id or 0) >= 20000,
    "C2S_SetRoleCamp is_skip=true mengatur skip_guide=1 & guide_id=20000", accSkip and accSkip.role.guide_id)
check(accSkip.modules.chapters["1"] and accSkip.modules.chapters["1"].story_point == 6,
    "C2S_SetRoleCamp is_skip=true menandai story_point Chapter 1 = 6")

-- 4) Smart Tiered Level Unlock Curve (FunctionCheck.lua)
FunctionConst = require("app.const.FunctionConst")
local FunctionCheck = require("app.utils.logic.FunctionCheck")
-- Simulasi SEA-1 (Normal: m=0.5), SEA-16 (Fantasy: m=0.25), DEV-31 (Dev: Lv.1)
G_OfflineDB:setCurrentSession(1, 3)
local cfgArenaNormal = FunctionCheck.getFunctionLevelCfg(FunctionConst.FUNC_ARENA)
local cfgLv60Normal = FunctionCheck._applyOfflineLevelCurve({id = 99901, level = 60, show_level = 60, day = 10, show_day = 10})
G_OfflineDB:setCurrentSession(16, 1)
local cfgArenaFantasy = FunctionCheck.getFunctionLevelCfg(FunctionConst.FUNC_ARENA)
local cfgLv60Fantasy = FunctionCheck._applyOfflineLevelCurve({id = 99902, level = 60, show_level = 60, day = 10, show_day = 10})
G_OfflineDB:createAccount(31, 1, {name = "DevTester", base_id = 7001, camp = 1})
G_OfflineDB:setCurrentSession(31, 1)
local cfgLv60Dev = FunctionCheck._applyOfflineLevelCurve({id = 99903, level = 60, show_level = 60, day = 10, show_day = 10})
check(cfgArenaNormal and cfgArenaNormal.level <= 20 and cfgArenaNormal.level == cfgArenaFantasy.level,
    "Smart Level Curve menjaga syarat level <= 20 tetap 100% original di SEA-1 & SEA-16", cfgArenaNormal and cfgArenaNormal.level)
check(cfgLv60Normal.level == 40 and cfgLv60Normal.day == 6,
    "Smart Level Curve Normal (m=0.5): Lv.60 -> Lv.40, Day 10 -> Day 6", cfgLv60Normal.level)
check(cfgLv60Fantasy.level == 30 and cfgLv60Fantasy.day == 4,
    "Smart Level Curve Fantasy (m=0.25): Lv.60 -> Lv.30, Day 10 -> Day 4", cfgLv60Fantasy.level)
check(cfgLv60Dev.level == 1 and cfgLv60Dev.day == 1,
    "Smart Level Curve DEV-31: semua fitur terbuka di Lv.1 Day 1")

-- 5) Unit Test Popup Tap-to-Close ("Tap di tempat kosong") Fix
local PopupBase = require("app.ui.popup.PopupBase")
local closedTouchCount = 0
local dummyPopup = {
    _isClickOtherClose = true,
    _isShowFinish = true,
    _imageDianjiguanbi = {},
    _resourceNode = {
        getBoundingBox = function() return {x = 0, y = 0, width = 1136, height = 640} end,
    },
    convertToNodeSpace = function(_, pt) return pt end,
    getNumberOfRunningActions = function() return 3 end, -- simulasi ada aksi blink berjalan di self
    _isTouchOutsideResource = PopupBase._isTouchOutsideResource,
    closeUnderTouch = function() closedTouchCount = closedTouchCount + 1 end,
}
PopupBase.onTouchHandler(dummyPopup, "ended", 100, 100)
check(closedTouchCount == 1,
    "PopupBase:onTouchHandler tetap menutup popup saat tap di tempat kosong walau getNumberOfRunningActions() > 0 & CSB full-screen")

-- =============================================================================
section("PLAN FIX 2: Semua Tab Benefit (7-Day Sign Bitmask & show_hero, Monthly Check-in, Benefit Upgrade Lv.10, 10X Setiap Hari 37903, & Makan Semangka 24 Jam)")

-- Gunakan akun SEA-1 Slot 3 (accNew) dan reset state aktivitas untuk menguji alur penuh Benefit
G_OfflineDB:setCurrentSession(1, 3)
accNew = G_OfflineDB:getCurrentAccount()
accNew.modules.activity = nil
accNew.role.level = 9
accNew.role.exp = 0
accNew.role.ea_daily_lot = 0

local flushPlan2 = send("C2S_Flush", {})
local s7Init = find(flushPlan2, "S2C_SevenDaysSignNotify")
local ckInit = find(flushPlan2, "S2C_GetActCheckin")
local lwInit = find(flushPlan2, "S2C_GetActLevelWelfareInfo")

-- 1) Kovenan 7 Cahaya (7-Day Sign): show_hero terisi & Hari ke-1 menghasilkan bitmask 1 (2^0 = 1), bukan 2 (Hari ke-2)
check(s7Init and s7Init.id == 0 and s7Init.show_hero == "4502|2502|1502|3502",
    "C2S_Flush mem-push S2C_SevenDaysSignNotify dengan id=0 & show_hero='4502|2502|1502|3502'", s7Init and s7Init.show_hero)
local signDay1Rep = find(send("C2S_SevenDaysSign", {id = 1}), "S2C_SevenDaysSign")
local AM = require("app.offline.handlers.ActivityAndMiniGameHandler")
local s7After1 = AM.buildSign7Notify(accNew)
check(signDay1Rep and signDay1Rep.ret == 1 and s7After1.id == 1,
    "C2S_SevenDaysSign day=1 menghasilkan bitmask id=1 (bit ke-0 untuk Hari ke-1, bukan id=2 Hari ke-2)", s7After1 and s7After1.id)

-- 2) Absen Harian Bulanan: dipush saat Flush (checkin_count=0, checkin_day[1]=1) & klaim Hari 1 mengembalikan day=0 (1 hari terklaim, bukan 25 hari)
check(ckInit and ckInit.ret == 1 and ckInit.checkin_count == 0 and ckInit.checkin_day and ckInit.checkin_day[1] == 1 and ckInit.checkin_day[2] == 0,
    "C2S_Flush mem-push S2C_GetActCheckin dengan checkin_count=0 & checkin_day[1]=1 (CHECKIN_STATE_RIGHT_TIME)")
local actCkRep = find(send("C2S_ActCheckin", {}), "S2C_ActCheckin")
local ckAfter1 = AM.buildCheckin(accNew)
check(actCkRep and actCkRep.ret == 1 and actCkRep.day == 0 and ckAfter1.checkin_count == 1 and ckAfter1.checkin_day[1] == 3 and ckAfter1.checkin_day[2] == 0,
    "C2S_ActCheckin mengembalikan day=0 (0-indexed) sehingga tepat 1 hari terklaim (checkin_count=1, slot #1=3, slot #2=0)")

-- 3) Benefit Upgrade (act_level_welfare): dipush saat Flush, dipush otomatis saat naik ke Lv.10, dan klaim Lv.10 sukses
check(lwInit and lwInit.ret == 1 and type(lwInit.welfares) == "table" and #lwInit.welfares == 0,
    "C2S_Flush mem-push S2C_GetActLevelWelfareInfo (kosong saat Lv.9)")
captured = {}
SH.addRoleExp(accNew, 500, G_OfflineRouter)
runScheduler()
local lwLv10Push = find(captured, "S2C_GetActLevelWelfareInfo")
check((accNew.role.level or 1) >= 10 and lwLv10Push and type(lwLv10Push.welfares) == "table" and #lwLv10Push.welfares >= 1,
    "Naik ke Lv.10 otomatis mem-push S2C_GetActLevelWelfareInfo dengan paket Lv.10 terbuka")
local lwClaimMsgs = send("C2S_GetActLevelWelfareAward", {id = 1})
local lwClaimRep = find(lwClaimMsgs, "S2C_GetActLevelWelfareAward")
local lwInfoAfter = find(lwClaimMsgs, "S2C_GetActLevelWelfareInfo")
check(lwClaimRep and lwClaimRep.ret == 1 and lwClaimRep.id == 1 and #lwClaimRep.awards == 3,
    "C2S_GetActLevelWelfareAward (38423) berhasil mengklaim hadiah gratis Lv.10 (id=1)")
check(lwInfoAfter and lwInfoAfter.ids and lwInfoAfter.ids[1] == 1,
    "Klaim hadiah gratis Lv.10 langsung mem-push S2C_GetActLevelWelfareInfo terbaru (ids={1})")

-- 4) Benefit -> 10X Setiap Hari (ID_C2S_GainDailyLotteryEa = 37903): memberikan 10x Item 7 (Recruit Token) & update user.ea_daily_lot > 0
local tokBeforeLot = Inv.getAmount(accNew, Inv.TYPE_ITEM, 7)
local lotMsgs = send("C2S_GainDailyLotteryEa", {})
local lotRep = find(lotMsgs, "S2C_GainDailyLotteryEa")
local lotUser = find(lotMsgs, "S2C_GetUser")
check(lotRep and lotRep.ret == 1 and (lotRep.id or 0) >= 1 and lotRep.award and lotRep.award[1] and lotRep.award[1].size == 10,
    "C2S_GainDailyLotteryEa (37903) mengembalikan S2C_GainDailyLotteryEa {ret=1, id>=1, award=10x}")
check(Inv.getAmount(accNew, Inv.TYPE_ITEM, 7) == tokBeforeLot + 10 and lotUser and (lotUser.user.ea_daily_lot or 0) == lotRep.id,
    "C2S_GainDailyLotteryEa menambah +10 Item 7 & mem-push S2C_GetUser dengan ea_daily_lot > 0", lotUser and lotUser.user.ea_daily_lot)

-- 5) Makan Semangka 24 Jam (C2S_GetActDinner & C2S_ActDinner 3x meal x 5 semangka)
local dinInfo = find(send("C2S_GetActDinner", {}), "S2C_GetActDinner")
check(dinInfo and dinInfo.ret == 1 and dinInfo.dinner and #dinInfo.dinner >= 1 and #dinInfo.dinner[1].ids == 3,
    "C2S_GetActDinner mengembalikan 3 meal harian")
local vitBeforeDin = (accNew.recovers and accNew.recovers["4"] and accNew.recovers["4"].num) or 0
local eatRep = find(send("C2S_ActDinner", {}), "S2C_ActDinner")
local vitAfterDin = (accNew.recovers and accNew.recovers["4"] and accNew.recovers["4"].num) or 0
check(eatRep and eatRep.ret == 1 and eatRep.id == 1 and vitAfterDin > vitBeforeDin,
    "C2S_ActDinner berhasil mengklaim Stamina semangka kapan saja (24 jam)", vitAfterDin - vitBeforeDin)

-- =============================================================================
section("PLAN FIX 3: Shop Harmoni (shop_active), Hadiah Harian Moon Rabbit (40491), Dana Pertumbuhan/Petualang/Fairyland, Wish Harian (36360/36362), Busana Indah Hongmeng ($19.99 / 18328), & Kado Hot (37210)")

local ShopH = require("app.offline.handlers.ShopHandler")
local RechH = require("app.offline.handlers.RechargeHandler")
local PayCfg = require("app.config.pay")
G_OfflineDB:setFreepay(true, accNew)

-- 1) C2S_Flush mem-push S2C_GetActFund, S2C_GetFundsInfo, S2C_GetCollectGodPassNum, S2C_DailyGiftPkgInfo, S2C_GetDesireInfo, S2C_GetHotBagEnd
check(find(flushPlan2, "S2C_GetActFund") ~= nil, "C2S_Flush mem-push S2C_GetActFund (Dana Pertumbuhan)")
check(find(flushPlan2, "S2C_GetFundsInfo") ~= nil and find(flushPlan2, "S2C_GetCollectGodPassNum") ~= nil,
    "C2S_Flush mem-push S2C_GetFundsInfo & S2C_GetCollectGodPassNum (Dana Petualang & Dana Fairyland)")
check(find(flushPlan2, "S2C_DailyGiftPkgInfo") ~= nil, "C2S_Flush mem-push S2C_DailyGiftPkgInfo (Hadiah Harian Moon Rabbit)")
check(find(flushPlan2, "S2C_GetDesireInfo") ~= nil, "C2S_Flush mem-push S2C_GetDesireInfo (Wish Harian)")
check(find(flushPlan2, "S2C_GetHotBagEnd") ~= nil, "C2S_Flush mem-push S2C_GetHotBagEnd (Kado Hot)")

-- 2) Toko Harmoni (shop_active: shop_id=62 & shop_id=66) item gratis & item Ingot tanpa crash price_free
Inv.add(accNew, nil, Inv.TYPE_RESOURCE, 2, 2000) -- tambah 2000 Ingot (res 2)
local buy62Free = find(send("C2S_BuyShopGoods", {shop_id = 62, goods_id = 6101, buy_count = 1}), "S2C_BuyShopGoods")
local buy62Ingot = find(send("C2S_BuyShopGoods", {shop_id = 62, goods_id = 6102, buy_count = 1}), "S2C_BuyShopGoods")
check(buy62Free and buy62Free.ret == 1 and buy62Ingot and buy62Ingot.ret == 1,
    "C2S_BuyShopGoods pada shop_active (shop_id=62 gratis 6101 & Ingot 6102) berhasil tanpa crash price_free")

local bellBefore = Inv.getAmount(accNew, Inv.TYPE_ITEM, 7006)
local buy66Free = find(send("C2S_BuyShopGoods", {shop_id = 66, goods_id = 7020, buy_count = 1}), "S2C_BuyShopGoods")
local buy66Ingot = find(send("C2S_BuyShopGoods", {shop_id = 66, goods_id = 7027, buy_count = 1}), "S2C_BuyShopGoods")
check(buy66Free and buy66Free.ret == 1 and buy66Ingot and buy66Ingot.ret == 1 and Inv.getAmount(accNew, Inv.TYPE_ITEM, 7006) == bellBefore + 2,
    "Toko Harmoni (shop_id=66) klaim Harmoni Gratis (7020) & beli Ingot (7027) menambah +2 Lonceng Harmoni (7006)")

-- 3) Pembelian paket berbayar ($) di Toko Harmoni (shop_active payId=13001 & payId=10511) membuka isi kotak & menaikkan buy_count
local bellBeforePay = Inv.getAmount(accNew, Inv.TYPE_ITEM, 7006)
captured = {}
RechH.confirmPay(PayCfg.get(13001), G_OfflineRouter)
runScheduler()
local rn13001 = find(captured, "S2C_RechargeNotice")
check(rn13001 and rn13001.shop_id == 66 and rn13001.goods_id == 7021 and Inv.getAmount(accNew, Inv.TYPE_ITEM, 7006) == bellBeforePay + 1,
    "Pembelian payId=13001 ($0.99 Toko Harmoni shop_id=66) membuka box 7101 -> +1 Lonceng Harmoni (7006) & menyertakan shop_id/goods_id")
check(ShopH.getFixBuyCount(accNew, 66, 7021) == 1, "Buy count Toko Harmoni (shop_id=66, goods_id=7021) bertambah menjadi 1")

captured = {}
RechH.confirmPay(PayCfg.get(10511), G_OfflineRouter)
runScheduler()
check(ShopH.getFixBuyCount(accNew, 62, 6104) == 1, "Pembelian payId=10511 juga menaikkan buy count shop_active (shop_id=62, goods_id=6104)")

-- 4) Kado Hot (ID_C2S_GetHotBagEnd = 37210)
local hotRep = find(send("C2S_GetHotBagEnd", {}), "S2C_GetHotBagEnd")
check(hotRep and hotRep.ret == 1 and type(hotRep.BagEnd) == "table", "C2S_GetHotBagEnd (37210) mengembalikan S2C_GetHotBagEnd {ret=1, BagEnd={}}")

-- 5) Hadiah Harian Moon Rabbit (ID_C2S_GetDailyGiftPkgAward = 40491 & payId = 25114 / 29307)
local dgFreeMsgs = send("C2S_GetDailyGiftPkgAward", {gift_id = 1})
local dgFreeRep = find(dgFreeMsgs, "S2C_GetDailyGiftPkgAward")
local dgFreeInfo = find(dgFreeMsgs, "S2C_DailyGiftPkgInfo")
check(dgFreeRep and dgFreeRep.ret == 1 and dgFreeRep.gift_id == 1 and #dgFreeRep.awards == 3 and dgFreeInfo and dgFreeInfo.daily_free_get == 1,
    "C2S_GetDailyGiftPkgAward (40491) gift_id=1 memberikan 3 hadiah gratis & menandai daily_free_get=1")

local rabbitBefore = Inv.getAmount(accNew, Inv.TYPE_ITEM, 338018)
captured = {}
RechH.confirmPay(PayCfg.get(25114), G_OfflineRouter)
runScheduler()
local dgPayInfo = find(captured, "S2C_DailyGiftPkgInfo")
check(Inv.getAmount(accNew, Inv.TYPE_ITEM, 338018) > rabbitBefore and dgPayInfo and dgPayInfo.daily_recharge_get and dgPayInfo.daily_recharge_get[1] == 4,
    "Pembelian payId=25114 ($1.99 Hadiah Harian Moon Rabbit) memberikan hadiah daily_pkg_show (338018) & mengupdate daily_recharge_get={4}")

captured = {}
RechH.confirmPay(PayCfg.get(29307), G_OfflineRouter)
runScheduler()
local dgPassInfo = find(captured, "S2C_DailyGiftPkgInfo")
check(dgPassInfo and (dgPassInfo.continuous_buy_end or 0) > (dgPassInfo.continuous_buy_start or 0),
    "Pembelian payId=29307 ($49.99 Pass Moon Rabbit) mengaktifkan continuous_buy_start..continuous_buy_end")
local dgClaim2 = find(send("C2S_GetDailyGiftPkgAward", {gift_id = 2}), "S2C_GetDailyGiftPkgAward")
check(dgClaim2 and dgClaim2.ret == 1 and dgClaim2.gift_id == 2 and #dgClaim2.awards >= 2,
    "Saat Pass Moon Rabbit aktif, gift_id=2 dapat langsung diklaim via C2S_GetDailyGiftPkgAward (40491)")

-- 6) Wish Harian (ID_C2S_GetDesireInfo = 36360 & ID_C2S_MakeDesire = 36362)
local desInfo = find(send("C2S_GetDesireInfo", {}), "S2C_GetDesireInfo")
check(desInfo and desInfo.ret == 1 and (desInfo.times or 0) >= 5 and desInfo.is_up_daily == true,
    "C2S_GetDesireInfo (36360) memberikan times=5 & is_up_daily=true")
local makeDesMsgs = send("C2S_MakeDesire", {})
local makeDesRep = find(makeDesMsgs, "S2C_MakeDesire")
local desInfoAfter = find(makeDesMsgs, "S2C_GetDesireInfo")
check(makeDesRep and makeDesRep.ret == 1 and (makeDesRep.award_id or 0) >= 1 and #makeDesRep.rewards == 1
      and desInfoAfter and desInfoAfter.times == (desInfo.times - 1) and #desInfoAfter.award_ids == 1,
    "C2S_MakeDesire (36362) memberikan hadiah dari desire_reward.lua & mengurangi times")

-- 7) Pop-up Busana Indah Hongmeng $19.99 (payId = 18328 -> skin 26032 Putri Mahamayuri + 6x Lonceng Harmoni 7006)
local bellBeforeSkin = Inv.getAmount(accNew, Inv.TYPE_ITEM, 7006)
captured = {}
RechH.confirmPay(PayCfg.get(18328), G_OfflineRouter)
runScheduler()
local rnSkin = find(captured, "S2C_RechargeNotice")
local skinNotify = find(captured, "S2C_GachaSkinGiftNotify")
local hasSkinAward = false
for _, a in ipairs((rnSkin and rnSkin.rewards) or {}) do
    if a.type == Inv.TYPE_HERO_SKIN and a.value == 26032 then
        hasSkinAward = true
        break
    end
end
check(hasSkinAward and Inv.collection(accNew).skins["26032"] ~= nil and Inv.getAmount(accNew, Inv.TYPE_ITEM, 7006) == bellBeforeSkin + 6,
    "Pembelian payId=18328 ($19.99 Busana Indah Hongmeng) memberikan Skin Putri Mahamayuri (type=33, value=26032) + 6 Lonceng Harmoni di S2C_RechargeNotice.rewards")
check(skinNotify and skinNotify.gacha_skin_gift == 1 and #skinNotify.rewards >= 2,
    "Pembelian payId=18328 mem-push S2C_GachaSkinGiftNotify (39710)")

-- =============================================================================
section("PLAN FIX 4: Main City Events (Turntable 36310, Open Rank 40100, Nezha Rank 35878, Newbie Red Hero 41284, Act Hero 32803, Special Draw 31721, Arena Act Rank 30934)")

-- 1) Turntable (Roda Harta): info, pilih slot 1, draw gratis, draw item + klaim milestone task_id=0
local turnInfoMsgs = send("C2S_GetTurnTableInfo", {act_id = 3})
local turnInfo = find(turnInfoMsgs, "S2C_GetTurnTableInfo")
check(turnInfo and turnInfo.ret == 1 and turnInfo.period > 0 and #turnInfo.turn_table_info >= 8,
    "C2S_GetTurnTableInfo (36310) memuat konfigurasi roda dan status gratis")
local setSlotRep = find(send("C2S_SetSpecialSlot", {act_id = 3, slot = 1, award_type = 11, award_base_id = 1301}), "S2C_SetSpecialSlot")
check(setSlotRep and setSlotRep.ret == 1 and setSlotRep.slot == 1 and setSlotRep.award and setSlotRep.award.value == 1301,
    "C2S_SetSpecialSlot (36314) menyimpan pilihan hadiah slot 1")
local turnDraw = find(send("C2S_DrawTurnTable", {act_id = 3, times = 1, draw_type = 1}), "S2C_DrawTurnTable")
check(turnDraw and turnDraw.ret == 1 and #turnDraw.slots == 1 and #turnDraw.awards == 1,
    "C2S_DrawTurnTable (36312) menggunakan kesempatan gratis dan memberikan hadiah")
Inv.add(accNew, nil, Inv.TYPE_ITEM, 410, 5)
local turnDraw2 = find(send("C2S_DrawTurnTable", {act_id = 3, times = 2, draw_type = 2}), "S2C_DrawTurnTable")
check(turnDraw2 and turnDraw2.ret == 1 and #turnDraw2.slots == 2,
    "C2S_DrawTurnTable (36312) draw 2x dengan item 410 mencapai 3x total draw")
local turnRewardMsgs = send("C2S_DrawTurnGetReward", {task_id = 0})
local turnReward = find(turnRewardMsgs, "S2C_DrawTurnGetReward")
local turnInfoAfterRwd = find(turnRewardMsgs, "S2C_GetTurnTableInfo")
check(turnReward and turnReward.ret == 1 and #turnReward.awards >= 1 and turnInfoAfterRwd and #turnInfoAfterRwd.award_ids >= 1,
    "C2S_DrawTurnGetReward (36316) dengan task_id=0 (protokol klien asli) mengklaim milestone & mem-push info terbaru")

-- 2) Open Rank (Rank Level): info semua 4 tipe, klaim target, dan leaderboard C2S_GetRank (54..57)
accNew.role.level = math.max(tonumber(accNew.role.level) or 1, 30)
local openRankInfo = find(send("C2S_GetOpenRankInfo", {}), "S2C_GetOpenRankInfo")
local hasHeroStarScore = false
for _, rk in ipairs((openRankInfo and openRankInfo.open_rank_mgr and openRankInfo.open_rank_mgr.ranks) or {}) do
    if rk.id == 2 and (rk.myScore or 0) > 0 then
        hasHeroStarScore = true
    end
end
check(openRankInfo and openRankInfo.ret == 1 and openRankInfo.open_rank_mgr
      and #openRankInfo.open_rank_mgr.ranks == 4 and hasHeroStarScore,
    "C2S_GetOpenRankInfo (40100) mengirim skor valid untuk 4 tipe Open Rank (termasuk Hero Star pairs)")
local openRankClaim = find(send("C2S_OpenRankGainMyReward", {reward_id = 1}), "S2C_OpenRankGainMyReward")
check(openRankClaim and openRankClaim.ret == 1 and openRankClaim.reward_id == 1
      and #openRankClaim.awards > 0,
    "C2S_OpenRankGainMyReward (40102) memberikan hadiah target level yang memenuhi syarat")
local openRankBoard54 = find(send("C2S_GetRank", {rank_type = 54}), "S2C_GetRank")
local openRankBoard55 = find(send("C2S_GetRank", {rank_type = 55}), "S2C_GetRank")
local openRankBoard56 = find(send("C2S_GetRank", {rank_type = 56}), "S2C_GetRank")
local openRankBoard57 = find(send("C2S_GetRank", {rank_type = 57}), "S2C_GetRank")
check(openRankBoard54 and openRankBoard54.ret == 1 and #openRankBoard54.ranks > 0
      and openRankBoard55 and openRankBoard55.ret == 1 and #openRankBoard55.ranks > 0
      and openRankBoard56 and openRankBoard56.ret == 1 and #openRankBoard56.ranks > 0
      and openRankBoard57 and openRankBoard57.ret == 1 and #openRankBoard57.ranks > 0,
    "C2S_GetRank rank_type 54..57 (OpenRankView) terisi daftar peringkat pemain & bot")

-- 3) Dunia Harmoni (Nezha Rooms + Enter/Attack/Leave + StoryReward)
local nezhaRooms = find(send("C2S_ActNezhaGetAllRoom", {}), "S2C_ActNezhaGetAllRoom")
check(nezhaRooms and nezhaRooms.ret == 1 and #nezhaRooms.rooms == 11 and nezhaRooms.last_room_id == 0,
    "C2S_ActNezhaGetAllRoom (35878) mengembalikan 11 room lengkap & last_room_id=0 agar PopupGachaSelectRoom terbuka")
local enterRoom = find(send("C2S_ActNezhaEnterRoom", {room_id = nezhaRooms.rooms[1].room_id}), "S2C_ActNezhaEnterRoom")
check(enterRoom and enterRoom.ret == 1 and #enterRoom.users >= 1 and enterRoom.room_id == nezhaRooms.rooms[1].room_id,
    "C2S_ActNezhaEnterRoom (35880) mengembalikan daftar pemain di ruangan boss")
local atkBoss = find(send("C2S_ActNezhaAttackMonster", {room_id = enterRoom.room_id}), "S2C_ActNezhaAttackMonster")
check(atkBoss and atkBoss.ret == 1 and atkBoss.report ~= nil,
    "C2S_ActNezhaAttackMonster (35884) menghasilkan battle report dan hadiah boss")
local leaveRoom = find(send("C2S_ActNezhaLeaveRoom", {room_id = enterRoom.room_id}), "S2C_ActNezhaLeaveRoom")
check(leaveRoom and leaveRoom.ret == 1,
    "C2S_ActNezhaLeaveRoom (35882) menutup sesi ruangan boss dengan bersih")

-- 4) Bantuan Erlang (NewbieRedHero): semua 12 tugas (stage 1..4), semua 4 condition_type, & Final Reward
accNew.modules.stages = accNew.modules.stages or {}
for _, sid in ipairs({202207, 203307, 204307, 205107}) do
    accNew.modules.stages[tostring(sid)] = {star = 3, is_finished = true}
end
accNew.modules.tower = accNew.modules.tower or {layers = {}, max_layer = 2009, max_star = 30, now_layer = 2009, now_star = 30}
accNew.modules.tower.layers["1006"] = {star = 3}
accNew.modules.tower.layers["2009"] = {star = 3}
for _, hid in ipairs((accNew.modules.formation and accNew.modules.formation.hero_ids) or {}) do
    local h = accNew.modules.heroes and accNew.modules.heroes.list and accNew.modules.heroes.list[tostring(hid)]
    if h then h.rank_lv = math.max(tonumber(h.rank_lv) or 0, 3) end
end
-- Pastikan minimal 4 hero di formasi punya rank_lv >= 3 untuk tugas 2012
local fIds = accNew.modules.formation and accNew.modules.formation.hero_ids or {}
local hMap = accNew.modules.heroes and accNew.modules.heroes.list or {}
local slotIdx = 1
for _, h in pairs(hMap) do
    if slotIdx <= 4 then
        fIds[slotIdx] = h.id
        h.rank_lv = 3
        slotIdx = slotIdx + 1
    end
end
local newbieInfo = find(send("C2S_GetNewbieRedHeroData", {}), "S2C_GetNewbieRedHeroData")
local readyCount = 0
for _, t in ipairs((newbieInfo and newbieInfo.tasks) or {}) do
    if t.award_state == 1 then readyCount = readyCount + 1 end
end
check(newbieInfo and newbieInfo.triggered == 1 and newbieInfo.cur_stage == 1 and #newbieInfo.tasks == 12 and readyCount == 12,
    "C2S_GetNewbieRedHeroData (41284) mengembalikan seluruh 12 tugas (stage 1..4) & semua 4 tipe syarat (2001/1001/2012/8001) terhitung")
local allTaskIds = {10001, 10002, 10003, 10011, 10012, 10013, 10021, 10022, 10023, 10031, 10032, 10033}
local claimedAllOk = true
for _, tid in ipairs(allTaskIds) do
    local rep = find(send("C2S_NewbieRedHeroTaskReward", {task_id = tid}), "S2C_NewbieRedHeroTaskReward")
    if not rep or rep.ret ~= 1 or #rep.awards == 0 then
        claimedAllOk = false
        break
    end
end
check(claimedAllOk, "C2S_NewbieRedHeroTaskReward (41286) berhasil mengklaim seluruh 12 tugas stage 1..4 berurutan")
local newbieFinal = find(send("C2S_NewbieRedHeroFinalReward", {}), "S2C_NewbieRedHeroFinalReward")
check(newbieFinal and newbieFinal.ret == 1 and #newbieFinal.awards >= 3,
    "C2S_NewbieRedHeroFinalReward (41289) memberikan hadiah akhir Hero Merah Erlang/faksi pemain")

-- 5) GetActHero (32803): wajib pairs() pada heroes.list sehingga tidak kosong
local actHero = find(send("C2S_GetActHero", {}), "S2C_GetActHero")
check(actHero and actHero.ret == 1 and type(actHero.base_ids) == "table" and #actHero.base_ids > 0,
    "C2S_GetActHero (32803) mengembalikan daftar base_ids tidak kosong (pairs heroes.list + event heroes)")

-- 6) Special Draw (31721/31723/31719): pity terisolasi (< 120, tidak tercemar g.total) + draw jalan
local specialDrawInfo = find(send("C2S_SpecialDrawInfo", {}), "S2C_SpecialDrawInfo")
check(specialDrawInfo and specialDrawInfo.ret == 1 and specialDrawInfo.draw_level >= 1
      and specialDrawInfo.draw_num >= 0 and specialDrawInfo.draw_num < 120 and specialDrawInfo.hidden_max == 120,
    "C2S_SpecialDrawInfo (31721) memakai counter Hongmeng terisolasi (draw_num < 120, hidden_max=120)")
local setUpRep = find(send("C2S_SpecialDrawSetUpHero", {up_hero_ids = {{Key = 1, Value = 1603}}}), "S2C_SpecialDrawSetUpHero")
check(setUpRep and setUpRep.ret == 1 and #setUpRep.up_hero_ids == 1,
    "C2S_SpecialDrawSetUpHero (31723) menyimpan UP hero Hongmeng")
Inv.add(accNew, nil, Inv.TYPE_ITEM, 7006, 5)
local spDoRep = find(send("C2S_SpecialDrawDo", {draw_level = 1, draw_times = 1}), "S2C_SpecialDrawDo")
check(spDoRep and spDoRep.ret == 1 and #spDoRep.awards == 1 and spDoRep.today_draw_num == 1,
    "C2S_SpecialDrawDo (31719) melakukan gacha Hongmeng dengan item 7006")

-- 7) Arena Act Rank (30934/30936): camp valid + klaim hadiah target Hari 1..3 (5-2-200|5-9-2000)
local arenaActRank = find(send("C2S_GetArenaActRank", {}), "S2C_GetArenaActRank")
check(arenaActRank and arenaActRank.ret == 1 and type(arenaActRank.data) == "table"
      and #arenaActRank.data > 0 and arenaActRank.data[1].camp >= 1 and arenaActRank.data[1].camp <= 4
      and arenaActRank.self_rank > 0 and arenaActRank.reward_state >= 0,
    "C2S_GetArenaActRank (30934) mengembalikan peringkat, camp 1..4, dan reward_state valid")
local AH = require("app.offline.handlers.ArenaAndPvpHandler")
AH.state(accNew).max_rank = 100
local arenaActRankReady = find(send("C2S_GetArenaActRank", {}), "S2C_GetArenaActRank")
local arenaActClaim = find(send("C2S_GetArenaActReward", {}), "S2C_GetArenaActReward")
check(arenaActRankReady and arenaActRankReady.reward_state == 1
      and arenaActClaim and arenaActClaim.ret == 1 and #arenaActClaim.awards == 2
      and arenaActClaim.awards[1].value == 2 and arenaActClaim.awards[1].size == 200,
    "C2S_GetArenaActReward (30936) pada Hari 1-3 memberikan hadiah target parameter (200 Jade + 2000 Prestige)")

-- ============================================================================
-- PLAN FIX 5: Misi Harian (30890), Prestasi (30950), Spirit/Artifact (30772/32612),
--             Fairyland (32600), Pusaka Langit (36420), C2S Flush/Sosial & Endgame Lv.100
-- ============================================================================
;(function()
section("Plan Fix 5: Misi Harian, Prestasi, Spirit/Artifact, Fairyland, Pusaka Langit & Endgame")

-- 1) Misi Harian (30890 / 30892)
local dtInfo = find(send("C2S_GetDailyTaskInfo", {}), "S2C_GetDailyTaskInfo")
check(dtInfo and dtInfo.ret == 1 and type(dtInfo.tasks) == "table" and #dtInfo.tasks > 0,
    "C2S_GetDailyTaskInfo (30890) mengembalikan daftar tugas harian valid")
local DEH = require("app.offline.handlers.DailyEventHandler")
DEH.bumpDaily(accNew, 10202, 1)
DEH.bumpDaily(accNew, 10203, 1)
DEH.bumpDaily(accNew, 30201, 1)
local dtClaim = send("C2S_GetDailyTaskAward", {task_list = {101, 102}})
local dtClaimRep = find(dtClaim, "S2C_GetDailyTaskAward")
local dtUpd = find(dtClaim, "S2C_UpdateDailyTaskInfo")
check(dtClaimRep and dtClaimRep.ret == 1 and #dtClaimRep.ids == 2 and dtUpd ~= nil,
    "C2S_GetDailyTaskAward (30892) klaim misi harian + push S2C_UpdateDailyTaskInfo")

-- 2) Prestasi / Achievement (30950 / 30952)
accNew.role.level = 100
accNew.role.power = 5000000
accNew.role.officer_level = 5
local achInfo = find(send("C2S_GetAchievementInfo", {}), "S2C_GetAchievementInfo")
check(achInfo and achInfo.ret == 1 and type(achInfo.achs) == "table" and #achInfo.achs > 0,
    "C2S_GetAchievementInfo (30950) mengevaluasi progres prestasi dari state akun")
local achCfg = require("app.config.achievement")
local lvAchId = nil
for i = 1, achCfg.length() do
    local row = achCfg.indexOf(i)
    if row.require_type == 100101 and row.pre_id == 0 and row.require_value <= 100 then
        lvAchId = row.id
        break
    end
end
local achClaim = lvAchId and send("C2S_GetAchievementReward", {id = lvAchId}) or {}
local achClaimRep = find(achClaim, "S2C_GetAchievementReward")
local achUpd = find(achClaim, "S2C_UpdateAchievementInfo")
check(lvAchId ~= nil and achClaimRep and achClaimRep.ret == 1 and achUpd ~= nil,
    "C2S_GetAchievementReward (30952) klaim prestasi + push S2C_UpdateAchievementInfo")

-- 3) Spirit / ArtifactSoul (30772 / 30766 / 30768 / 30770 / 30774)
local asInfo = find(send("C2S_GetArtifactSouls", {}), "S2C_GetArtifactSouls")
check(asInfo and type(asInfo.artifacts) == "table", "C2S_GetArtifactSouls (30772) mengembalikan daftar Spirit")
local asCfg = require("app.config.artifact_soul").indexOf(1)
Inv.add(accNew, nil, Inv.TYPE_FRAGMENT, asCfg.fragment, 500)
Inv.add(accNew, nil, Inv.TYPE_ITEM, 121, 50)
local asUnlock = find(send("C2S_ArtifactSoulUnlock", {artiface_id = asCfg.id}), "S2C_ArtifactSoulUnlock")
check(asUnlock and asUnlock.ret == 1 and asUnlock.artiface_id == asCfg.id,
    "C2S_ArtifactSoulUnlock (30766) membuka Spirit dengan pecahan")
local asStar = send("C2S_ArtifactSoulStarLevelUp", {artiface_id = asCfg.id})
local asStarRep = find(asStar, "S2C_ArtifactSoulStarLevelUp")
check(asStarRep and asStarRep.ret == 1 and asStarRep.artiface_star == asCfg.star_base + 1,
    "C2S_ArtifactSoulStarLevelUp (30768) naik bintang Spirit + push OpObject")
local asLv = find(send("C2S_ArtifactSoulLevelUp", {artiface_id = asCfg.id, times = 3}), "S2C_ArtifactSoulLevelUp")
check(asLv and asLv.ret == 1 and asLv.times >= 1,
    "C2S_ArtifactSoulLevelUp (30770) melatih atribut Spirit")
local asTag = find(send("C2S_StarArtifactSoul", {artifact_soul_id = asCfg.id, tag = true}), "S2C_StarArtifactSoul")
check(asTag and asTag.ret == 1 and asTag.tag == true,
    "C2S_StarArtifactSoul (30774) menandai favorit Spirit")

-- 4) Eksplorasi Spirit / Artifact Merge (32610 / 32612 / 32614 / 32673 / 32622 / 32616)
Inv.add(accNew, nil, Inv.TYPE_RESOURCE, Inv.RES_SPIRIT, 500)
local artGet = find(send("C2S_GetArtifact", {}), "S2C_GetArtifact")
check(artGet and artGet.ret == 1 and #artGet.artifacts > 0,
    "C2S_GetArtifact (32610) mengembalikan papan eksplorasi Spirit")
local call1 = find(send("C2S_ArtifactCall", {id = 1}), "S2C_ArtifactCall")
local call2 = find(send("C2S_ArtifactCall", {id = 1}), "S2C_ArtifactCall")
check(call1 and call1.ret == 1 and call1.pos >= 1 and call2 and call2.ret == 1,
    "C2S_ArtifactCall (32612) memanggil Spirit di papan eksplorasi")
local artSt = accNew.modules.artifact.stages["1"]
artSt.roles[1] = 1
artSt.roles[2] = 1
artSt.roles[3] = 0
local compRep = find(send("C2S_ArtifactCompose", {id = 1, from_pos = 1, to_pos = 2}), "S2C_ArtifactCompose")
check(compRep and compRep.ret == 1 and compRep.new_role == 2,
    "C2S_ArtifactCompose (32614) menggabungkan Spirit selevel")
local moveRep = find(send("C2S_ArtifactMove", {id = 1, from_pos = 2, to_pos = 3}), "S2C_ArtifactMove")
check(moveRep and moveRep.ret == 1 and moveRep.role_lv == 2,
    "C2S_ArtifactMove (32673) memindahkan Spirit ke slot kosong")
local clearRep = find(send("C2S_ArtifactClear", {id = 1}), "S2C_ArtifactClear")
check(clearRep and clearRep.ret == 1, "C2S_ArtifactClear (32622) membersihkan sisa papan")
artSt.process = require("app.config.artifact").get(1).artifact_hp
local completeRep = find(send("C2S_ArtifactComplete", {id = 1}), "S2C_ArtifactComplete")
check(completeRep and completeRep.ret == 1 and #completeRep.awards > 0,
    "C2S_ArtifactComplete (32616) menyelesaikan stage eksplorasi Spirit & memberi hadiah")

-- 5) Eksplorasi Fairyland (32600 / 32602 / 32604)
local cgGet = find(send("C2S_GetCollectGod", {}), "S2C_GetCollectGod")
check(cgGet and cgGet.ret == 1, "C2S_GetCollectGod (32600) mengembalikan progres Fairyland")
local tdFirst = require("app.config.tower_dungeon").indexOf(1)
local cgFight = find(send("C2S_ChallengeCollectGod", {stage_id = tdFirst.id, report_no = false}), "S2C_ChallengeCollectGod")
check(cgFight and cgFight.ret == 1 and cgFight.is_win == 1 and #cgFight.stages >= 1,
    "C2S_ChallengeCollectGod (32602) menantang stage Fairyland & mencatat kemenangan")
local prizeFirst = require("app.config.tower_chapter_prize").indexOf(1)
local tdPrize = require("app.config.tower_dungeon").get(prizeFirst.dungeon)
accNew.modules.collect_god.stages[tostring(tdPrize.chapter_id)] = prizeFirst.dungeon
local cgBox = find(send("C2S_CollectGodReceiveReq", {stage_ids = {prizeFirst.dungeon}}), "S2C_CollectGodReceiveRes")
check(cgBox and cgBox.ret == 1 and #cgBox.awards > 0,
    "C2S_CollectGodReceiveReq (32604) mengklaim peti hadiah Fairyland")

-- 6) Pusaka Langit / Supreme Treasure (36420 / 36722 / 36724 / 36726)
local supGet = find(send("C2S_GetSupremeTreasure", {}), "S2C_GetSupremeTreasure")
check(supGet and supGet.ret == 1 and supGet.drop_id == 1,
    "C2S_GetSupremeTreasure (36420) mengembalikan info Pusaka Langit")
Inv.add(accNew, nil, Inv.TYPE_ITEM, 411, 10)
Inv.add(accNew, nil, Inv.TYPE_RESOURCE, 42, 90000)
local supDraw = find(send("C2S_DrawSupremeTreasure", {id = 1, times = 1}), "S2C_DrawSupremeTreasure")
check(supDraw and supDraw.ret == 1 and supDraw.cur_star == 1 and #supDraw.congrats_awards == 1,
    "C2S_DrawSupremeTreasure (36722) membuka Pusaka Langit saat jodoh penuh")
local supCharge = find(send("C2S_ChargeSupremeTreasure", {id = 1}), "S2C_ChargeSupremeTreasure")
local supUse = find(send("C2S_UseSupremeTreasure", {id = 1}), "S2C_UseSupremeTreasure")
check(supCharge and supCharge.ret == 1 and supUse and supUse.ret == 1 and #supUse.awards > 0,
    "C2S_ChargeSupremeTreasure (36724) & UseSupremeTreasure (36726) berfungsi penuh")

-- 7) 6 C2S Flush/Sosial & Fitur Endgame Lv.100
local labRep = find(send("C2S_LabyrinthGetActInfo", {act_id = 1}), "S2C_LabyrinthGetActInfo")
check(labRep and labRep.ret == 1 and labRep.act_info and #labRep.act_info.zones > 0,
    "C2S_LabyrinthGetActInfo (37718) mengembalikan zona Labyrinth lengkap")
local lwRep = find(send("C2S_LingWenPveChapter", {}), "S2C_LingWenPveChapter")
local lwBattle = find(send("C2S_LingWenPveBattle", {chapter_id = 1, stageID = 1}), "S2C_LingWenPveBattle")
local lwRwd = find(send("C2S_LingWenPveReward", {chapter_id = 1, stage_id = {1}}), "S2C_LingWenPveReward")
check(lwRep and lwRep.ret == 1 and lwBattle and lwBattle.ret == 1 and lwRwd and lwRwd.ret == 1,
    "C2S_LingWenPveChapter (40280) / Battle (40274) / Reward (40278) berfungsi")
local gcMenu = find(send("C2S_GuildCelebrateGetFoodMenu", {}), "S2C_GuildCelebrateGetFoodMenu")
check(gcMenu and gcMenu.ret == 1, "C2S_GuildCelebrateGetFoodMenu (35200) mengembalikan menu jamuan guild")
local wlBoat = find(send("C2S_WestLakeGetBoatGameDetail", {}), "S2C_WestLakeGetBoatGameDetail")
check(wlBoat and wlBoat.ret == 1, "C2S_WestLakeGetBoatGameDetail (37405) mengembalikan detail perahu WestLake")
local chatRes = send("C2S_ChatRequest", {channel = 1, msg_type = 1, content = "Halo dunia offline!"})
local chatAck = find(chatRes, "S2C_ChatRequest")
local chatPush = find(chatRes, "S2C_Chat")
check(chatAck and chatAck.ret == 1 and chatPush and chatPush.content == "Halo dunia offline!",
    "C2S_ChatRequest (30035) membalas OK dan mendorong S2C_Chat (30037)")
local rpClear = find(send("C2S_RedPointClear", {module_id = 101, sub_id = 1}), "S2C_RedPointClear")
check(rpClear and rpClear.ret == 1, "C2S_RedPointClear (32561) menghapus red dot")
local trGet = find(send("C2S_GetTreasure", {}), "S2C_GetTreasure")
local cbEnter = find(send("C2S_EnterCrossBoss", {}), "S2C_EnterCrossBoss")
local cbAtk = find(send("C2S_AttackCrossBoss", {}), "S2C_AttackCrossBoss")
local mineRep = find(send("C2S_EnterMine", {mine_id = 1}), "S2C_EnterMine")
check(trGet ~= nil and cbEnter and cbEnter.ret == 1 and cbAtk and cbAtk.ret == 1 and mineRep and mineRep.ret == 1,
    "Endgame Lv.100: GetTreasure (30750), CrossBoss (38060/38062), dan EnterMine (31340) lulus")
end)()

-- ============================================================================
-- PLAN FIX 7: Tutorial Gacha Hardening, TeamView/Equipment/Hero EXP Kumulatif,
--             Anti-Stuck Close 'X' (TutorialTipLayer/PopupBase), & Klaim Email
-- ============================================================================
;(function()
section("Plan Fix 7: Tutorial Gacha, Hero EXP Kumulatif, Formasi/Equip & Klaim Email")

-- 1) TutorialBehaviorHelper.isExtraPackageAssetFinish() selalu true di mode offline
local TBH = require("app.scene.view.tutorial.TutorialBehaviorHelper")
check(TBH.isExtraPackageAssetFinish() == true,
    "TutorialBehaviorHelper.isExtraPackageAssetFinish() selalu mengembalikan true")

-- 2) HeroAndTeamHandler.addHeroExp menyimpan EXP kumulatif sejak Lv.1 & migrasi save lama
local HT = require("app.offline.handlers.HeroAndTeamHandler")
local LH = require("app.offline.handlers.LoginHandler")
local heroCfg = require("app.config.hero")
local testHero = {id = 999001, base_id = 2401, level = 1, exp = 0, rank_lv = 0, star_level = 0}
local cfg2401 = heroCfg.get(2401)
local expLv2 = HT.cumulativeHeroExp(cfg2401, 2, testHero)
local expLv3 = HT.cumulativeHeroExp(cfg2401, 3, testHero)
local expLv5 = HT.cumulativeHeroExp(cfg2401, 5, testHero)
check(expLv2 > 0 and expLv3 > expLv2 and expLv5 > expLv3,
    "cumulativeHeroExp(2401) naik monoton sesuai hero_levelup (" .. expLv2 .. "/" .. expLv3 .. "/" .. expLv5 .. ")")
local up1 = HT.addHeroExp(accNew, testHero, expLv3 + 50)
check(up1 >= 2 and testHero.level == 3 and testHero.exp == expLv3 + 50 and testHero.exp >= HT.cumulativeHeroExp(cfg2401, testHero.level, testHero),
    "addHeroExp menyimpan EXP kumulatif dari Lv.1 (level=" .. testHero.level .. ", exp=" .. testHero.exp .. ")")
-- Migrasi otomatis save lama (h.level=5, h.exp=25 sisa) -> cumulativeHeroExp(5) + 25
local legacyHero = {id = 999002, base_id = 2401, level = 5, exp = 25, rank_lv = 0, star_level = 0}
HT.normalizeHeroExp(legacyHero)
check(legacyHero.exp == expLv5 + 25,
    "normalizeHeroExp memigrasi save lama (sisa EXP) menjadi total kumulatif (" .. legacyHero.exp .. ")")
-- ensureStarterData menormalisasi EXP hero utama ketika level > 1
local savedMainLv = nil
for _, h in pairs(accNew.modules.heroes.list) do
    if h.is_main then
        h.level = 5
        h.exp = 0
        savedMainLv = h
        break
    end
end
LH.ensureStarterData(accNew)
check(savedMainLv and savedMainLv.exp >= HT.cumulativeHeroExp(heroCfg.get(savedMainLv.base_id), savedMainLv.level, savedMainLv),
    "LoginHandler.ensureStarterData memastikan hero utama Lv>1 memiliki EXP kumulatif valid")

-- 3) MailAndAuctionHandler: pushInitialData mengirim S2C_SendSimpleMail + S2C_GetMail,
--    OfflineMail.send mengirim detail + tidak double-encode JSON, dan C2S_ProcessMail mempertahankan awards
local Mail = require("app.offline.OfflineMail")
local MH = require("app.offline.handlers.MailAndAuctionHandler")
local prevLen = #ALL_S2C
local sentMail = Mail.send(accNew, {
    title = "Hadiah Plan 7",
    content = "Uji klaim email offline",
    awards = {{type = 5, value = 1, size = 250}, {type = 5, value = 3, size = 10000}},
})
runScheduler()
local sendPushMsgs = {}
for i = prevLen + 1, #ALL_S2C do sendPushMsgs[#sendPushMsgs + 1] = ALL_S2C[i] end
local addSimplePush = find(sendPushMsgs, "S2C_AddSimpleMail")
local getMailOnSend = find(sendPushMsgs, "S2C_GetMail")
check(addSimplePush ~= nil and getMailOnSend and getMailOnSend.ret == 1 and #getMailOnSend.mails == 1,
    "OfflineMail.send mendorong S2C_AddSimpleMail sekaligus S2C_GetMail detail")

local prevFlushLen = #ALL_S2C
MH.pushInitialData(G_OfflineRouter, accNew)
runScheduler()
local initMailMsgs = {}
for i = prevFlushLen + 1, #ALL_S2C do initMailMsgs[#initMailMsgs + 1] = ALL_S2C[i] end
local initSimple = find(initMailMsgs, "S2C_SendSimpleMail")
local initFull = find(initMailMsgs, "S2C_GetMail")
check(initSimple ~= nil and initFull and initFull.ret == 1 and #initFull.mails >= 1,
    "MailAndAuctionHandler.pushInitialData mem-push S2C_SendSimpleMail & S2C_GetMail saat login")

-- Simulasikan pbc.encode membuang field awards pada jalur non-raw -> cek ProcessMail tetap pakai {raw = true}
local origEncode = pbc.encode
local encodeCalledForProcessMail = false
pbc.encode = function(csName, msg)
    if csName == "cs.S2C_ProcessMail" then
        encodeCalledForProcessMail = true
    end
    return origEncode(csName, msg)
end
local procMsgs = send("C2S_ProcessMail", {id = sentMail.id})
pbc.encode = origEncode
local procRep = find(procMsgs, "S2C_ProcessMail")
check(procRep and procRep.ret == 1 and #procRep.awards == 2 and not encodeCalledForProcessMail,
    "C2S_ProcessMail membalas dengan {raw = true} sehingga awards utuh (#awards=2) tidak terpotong pbc.encode")

-- 4) GachaHandler: tutorial New Guide 2.0 (zhaomu1 & zhaomu2) tidak pernah gagal meski Item 7 = 0
local origGuide = accNew.role.is_new_guide
local origGuideId = accNew.role.guide_id
local origNewGuideIds = accNew.role.new_guide_ids
local origToken7 = Inv.getItem(accNew, 7)
accNew.role.is_new_guide = true
accNew.role.guide_id = 100
accNew.role.new_guide_ids = {101, 201}
accNew.modules.items["7"] = 0
local gState = require("app.offline.handlers.GachaHandler").state(accNew)
gState.tutorial_gold_one_done = false
gState.tutorial_gold_ten_done = false
local tutOne = find(send("C2S_RecruitGoldOne", {}), "S2C_RecruitGoldOne")
local tutTen = find(send("C2S_RecruitGoldTen", {}), "S2C_RecruitGoldTen")
check(tutOne and tutOne.ret == 1 and #tutOne.awards == 1 and tutOne.awards[1].value == 2401,
    "GachaHandler: C2S_RecruitGoldOne tutorial tetap sukses (2401) meski token Item 7 = 0")
check(tutTen and tutTen.ret == 1 and #tutTen.awards == 10,
    "GachaHandler: C2S_RecruitGoldTen tutorial tetap sukses (10 hero) meski token Item 7 = 0")
accNew.role.is_new_guide = origGuide
accNew.role.guide_id = origGuideId
accNew.role.new_guide_ids = origNewGuideIds
accNew.modules.items["7"] = origToken7

-- 5) EquipmentData:_s2cAddFightEquipment mengirim (oldId, pos, slot, equipId) yang benar ke EVENT_EQUIP_ADD_SUCCESS
local dispatchedArgs = nil
local origDispatch = G_SignalManager.dispatch
local origUserData = G_UserData
local origNetMgr = G_NetworkManager
G_SignalManager.dispatch = function(_, sig, ...)
    if sig == SignalConst.EVENT_EQUIP_ADD_SUCCESS then
        dispatchedArgs = {...}
    end
end
local savedSlotCall = nil
G_UserData = {
    getBattleResource = function()
        return {
            setEquipPosTable = function(_, pos, slot, eid, oldId, oldPos, oldSlot)
                savedSlotCall = {pos = pos, slot = slot, id = eid, oldId = oldId}
            end
        }
    end
}
G_NetworkManager = {add = function() return {remove = function() end} end}
local EquipmentData = require("app.data.EquipmentData")
local ed = setmetatable({setDirty = function() end}, {__index = EquipmentData})
ed:_s2cAddFightEquipment(30511, {
    ret = 1,
    pos = 2,
    equip_param = {{slot = 3, id = 88801, old_id = 77701, old_pos = 0, old_slot = 0}}
})
G_SignalManager.dispatch = origDispatch
G_UserData = origUserData
G_NetworkManager = origNetMgr
check(savedSlotCall and savedSlotCall.pos == 2 and savedSlotCall.slot == 3 and savedSlotCall.id == 88801
      and dispatchedArgs and dispatchedArgs[1] == 77701 and dispatchedArgs[2] == 2
      and dispatchedArgs[3] == 3 and dispatchedArgs[4] == 88801,
    "EquipmentData:_s2cAddFightEquipment men-dispatch EVENT_EQUIP_ADD_SUCCESS dengan (oldId=77701, pos=2, slot=3, equipId=88801)")

-- 6) Fix Freeze Tutorial renwu2 (Immortal Crane) & zhaomu1:
--    (a) C2S_GeneralNewGuide menjadwalkan sub_msgid dengan delay RTT >= 0.2s
--    (b) TutorialNewBehaviorManager + TutorialWait menangkap sinyal yang terlanjur dipicu sebelum TutorialWait:tick()
local sched = require("cocos.framework.scheduler")
local origDelayFn = sched.performWithDelayGlobal
local generalSubDelay = nil
sched.performWithDelayGlobal = function(fn, delay)
    if delay and delay >= 0.2 then
        generalSubDelay = delay
    end
    return origDelayFn(fn, delay)
end
local genDelayMsgs = send("C2S_GeneralNewGuide", {
    guideid = 401,
    sub_msgid = MessageIDConst.ID_C2S_GetTargetMissionReward,
    sub_msg = "",
})
sched.performWithDelayGlobal = origDelayFn
check(generalSubDelay ~= nil and generalSubDelay >= 0.2 and find(genDelayMsgs, "S2C_GeneralNewGuide") ~= nil,
    "C2S_GeneralNewGuide menunda sub_msgid dengan RTT >= 0.2s agar TutorialSequence sempat mendaftarkan TutorialWait", generalSubDelay)

-- Uji TutorialNewBehaviorManager buffer + TutorialWait catch-up (renwu2 EVENT_TUTORIAL_REWARD_FINISH)
local origSM = G_SignalManager
local listeners = {}
G_SignalManager = {
    add = function(_, ev, fn)
        listeners[ev] = listeners[ev] or {}
        local h = {fn = fn, dead = false}
        h.remove = function() h.dead = true end
        table.insert(listeners[ev], h)
        return h
    end,
    dispatch = function(_, ev, ...)
        for _, h in ipairs(listeners[ev] or {}) do
            if not h.dead then h.fn(ev, ...) end
        end
    end,
}
local TutorialWait = require("app.scene.view.tutorial.treeNode.TutorialWait")
local TutorialNewBehaviorManager = require("app.scene.view.tutorial.TutorialNewBehaviorManager")
local fakeMgr = setmetatable({
    _treeWaitSignals = {},
    _pendingWaitEvents = {},
    _activeWaitCounts = {},
}, {__index = TutorialNewBehaviorManager})
local waitReward = TutorialWait.new({eventId = SignalConst.EVENT_TUTORIAL_REWARD_FINISH})
waitReward:setManager(fakeMgr)
local waitEnd = TutorialWait.new({eventId = SignalConst.EVENT_TUTORIAL_CURRENT_END})
waitEnd:setManager(fakeMgr)
local fakeTree = {
    _children = {waitReward, waitEnd},
    destroy = function() waitReward:destroy(); waitEnd:destroy() end,
}
fakeMgr:_attachTreeWaitCache(fakeTree)
-- Simulasikan sinyal datang 50ms SEBELUM TutorialWait:tick() dipanggil (bug renwu2!)
G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_REWARD_FINISH)
G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_CURRENT_END)
waitReward:tick()
waitEnd:tick()
check(waitReward:isDone() == true, "TutorialWait langsung selesai jika EVENT_TUTORIAL_REWARD_FINISH sudah dipicu saat tree aktif")
check(waitEnd:isDone() == false, "EVENT_TUTORIAL_CURRENT_END tidak di-buffer prematur oleh _attachTreeWaitCache")
fakeMgr:_clearTreeWaitCache()
fakeTree:destroy()
G_SignalManager = origSM

-- 7) C2S_Flush mem-push S2C_RecruitInfo (recruit_type 1 & 2) & S2C_SpecialDrawInfo agar DrawCardView:onCreate tidak nil crash
local flRecruit = send("C2S_Flush", {})
local riPush = find(flRecruit, "S2C_RecruitInfo")
local sdiPush = find(flRecruit, "S2C_SpecialDrawInfo")
check(riPush and riPush.ret == 1 and type(riPush.recruit_infos) == "table" and #riPush.recruit_infos == 2,
    "C2S_Flush mem-push S2C_RecruitInfo berisi recruit_type 1 & 2", riPush and #(riPush.recruit_infos or {}))
check(sdiPush and sdiPush.ret == 1 and (sdiPush.draw_level or 0) >= 1,
    "C2S_Flush mem-push S2C_SpecialDrawInfo dengan draw_level >= 1")

-- 8) Regresi Bug Tangan Tutorial (zhaomu1 btnBack setelah PopupStoryChat > 5s) & songjiang1
do
    local TutorialTipLayer = require("app.scene.view.tutorial.TutorialTipLayer")
    local origTM = rawget(_G, "G_TutorialManager")
    local origCC = rawget(_G, "cc")
    local origWarn = rawget(_G, "logWarn")
    local origNewT = rawget(_G, "logNewT")
    _G.logWarn = function() end
    _G.logNewT = function() end
    _G.G_TutorialManager = { isDoingStep = function() return true end, removeTipLayer = function() end }
    local ccMock = setmetatable({
        EventCode = { BEGAN = 0, MOVED = 1, ENDED = 2 },
        rect = function(x, y, w, h) return {x = x, y = y, width = w, height = h} end,
        p = function(x, y) return {x = x, y = y} end,
        rectContainsPoint = function(r, pt)
            return r and r.width > 0 and r.height > 0
                and pt.x >= r.x and pt.x <= (r.x + r.width)
                and pt.y >= r.y and pt.y <= (r.y + r.height)
        end,
    }, {__index = origCC})
    _G.cc = ccMock

    local tip = setmetatable({
        _nodeRoot = { getChildrenCount = function() return 0 end, removeAllChildren = function() end },
        _touchRect = ccMock.rect(0, 0, 0, 0),
        _piercethroughRect = ccMock.rect(0, 0, 0, 0),
        _emptyRectSince = os.time() - 20, -- simulasi sudah > 8 detik (mis. baca PopupStoryChat)
        _swallowEnabled = false,
        _touchListener = { setSwallowTouches = function() end },
        convertToNodeSpace = function(_, pt) return pt end,
    }, {__index = TutorialTipLayer})

    local fakeTouch = { getLocation = function() return {x = 60, y = 550} end }
    local evBegan = { getEventCode = function() return ccMock.EventCode.BEGAN end }
    local evEnded = { getEventCode = function() return ccMock.EventCode.ENDED end }

    -- Langkah A: saat PopupStoryChat aktif (_swallowEnabled=false) > 20s, tap lewat tanpa merusak _piercethroughRect
    local rChat = tip:_onTouchEvent(fakeTouch, evBegan)
    check(rChat == false and tip._piercethroughRect.width == 0,
        "TutorialTipLayer saat PopupStoryChat tidak meracuni _piercethroughRect")

    -- Langkah B: escape hatch saat _swallowEnabled=true dan kosong > 8s melepaskan sentuhan TANPA meracuni _piercethroughRect
    tip:setSwallowTouches(true)
    local rEsc = tip:_onTouchEvent(fakeTouch, evBegan)
    check(rEsc == false and tip._piercethroughRect.width == 0,
        "Anti-Stuck escape hatch mengembalikan false tanpa mengisi _piercethroughRect full-screen")

    -- Langkah C: TutorialFinger (new_guide_close_zhaomu) memanggil setTouchRect -> BEGAN swallow (true) & ENDED jalankan callback!
    local fired = false
    tip:setTouchRect(ccMock.rect(10, 500, 100, 100), function() fired = true end)
    local rFingerBegan = tip:_onTouchEvent(fakeTouch, evBegan)
    tip:_onTouchEvent(fakeTouch, evEnded)
    check(rFingerBegan == true and fired == true and tip._swallowEnabled == true,
        "TutorialTipLayer menangkap klik btnBack setelah PopupStoryChat dan mengeksekusi TutorialFinger callback")

    -- Langkah D: clearTip(true) membersihkan seluruh rect & callback
    tip:setPiercethroughTouhRect(ccMock.rect(0, 0, 500, 500), function() end)
    tip:clearTip(true)
    check(tip._piercethroughRect.width == 0 and tip._callback == nil and tip._piercethroughCallback == nil,
        "TutorialTipLayer:clearTip(true) membersihkan _touchRect dan _piercethroughRect")

    _G.cc = origCC
    _G.G_TutorialManager = origTM
    _G.logWarn = origWarn
    _G.logNewT = origNewT
end

-- 9) Regresi Hotfix 7.2: pbc.encode/decode zero-field rawget() (10x Gacha 30707, ChangeHeroFormation 30371, Day7Sign 32683)
do
    -- Simulasi persis perilaku cloudwu pbc: decode menghilangkan field skalar bernilai 0 dari tabel raw
    -- namun menyediakannya melalui metatable __index default skema.
    require("cocos.cocos2d.bit")
    local origPbc = pbc
    local origNM = G_NetworkManager
    local origSig = G_SignalManager
    local origDisplay = rawget(_G, "display")
    local origPopupHelper = package.preload["app.utils.UIPopupHelper"]
    local origTextHelper = package.preload["app.utils.TextHelper"]
    local origTimeout = package.preload["yoka.utils.Timeout"]
    _G.display = origDisplay or {width = 1136, height = 640, cx = 568, cy = 320, center = {x = 568, y = 320}}
    package.preload["app.utils.UIPopupHelper"] = function() return {} end
    package.preload["app.utils.TextHelper"] = function() return {fomatZoneTime = function(s) return s end} end
    package.preload["yoka.utils.Timeout"] = function() return {} end
    local schemaDefaults = {
        ["cs.S2C_RecruitGoldTen"] = {ret = 0, recycle_state = 0, awards = {}, recruit_info = {}},
        ["cs.S2C_ChangeHeroFormation"] = {ret = 0, pos = 0, hero_id = 0, old_hero_id = 0, old_hero_pos = 0, emsit = {}},
        ["cs.S2C_SevenDaysSignNotify"] = {id = 0, time = 0, group = 0, show_hero = ""},
    }
    local encodedStore = {}
    pbc = {
        encode = function(cs, tbl)
            local key = cs .. "#" .. tostring(#encodedStore + 1)
            encodedStore[key] = tbl
            return key
        end,
        decode = function(cs, buf, len)
            local src = encodedStore[buf] or {}
            local defaults = schemaDefaults[cs] or {}
            local raw = {}
            for k, v in pairs(src) do
                if defaults[k] ~= nil and v ~= 0 and v ~= false and v ~= "" then
                    raw[k] = v
                end
            end
            return setmetatable(raw, {
                __index = function(_, k)
                    local d = defaults[k]
                    if d == nil then
                        error("invalid proto field: " .. tostring(k))
                    end
                    return d
                end
            })
        end,
    }
    local nmProto = require("app.network.NetworkManager")
    local recvLog = {}
    local nmFake = setmetatable({
        _receiveSignal = {dispatch = function(_, mid, msg) recvLog[mid] = msg end},
        _signals = {},
        _onMessageError = function() end,
    }, {__index = nmProto})

    -- Uji 3 pesan yang sebelumnya crash di HP asli karena rawget() == nil:
    local srcTen = {
        ret = 1,
        awards = {{type = 1, value = 1508, size = 1}, {type = 1, value = 1402, size = 1}},
        recycle_state = 0,
        _extraInvalid = 999,
    }
    nmFake:receiveOfflineBuffer(MessageIDConst.ID_S2C_RecruitGoldTen, pbc.encode("cs.S2C_RecruitGoldTen", srcTen), srcTen)
    local decTen = recvLog[MessageIDConst.ID_S2C_RecruitGoldTen]
    check(decTen and rawget(decTen, "recycle_state") == 0 and rawget(decTen, "_extraInvalid") == nil,
        "NetworkManager:receiveOfflineBuffer memulihkan rawget(recycle_state)==0 tanpa membocorkan field non-skema",
        decTen and rawget(decTen, "recycle_state"))

    -- Verifikasi RecruitData:_s2cRecruitGoldTen men-dispatch EVENT_RECRUIT_GOLD_TEN tanpa crash bit.tobits(nil)
    local tenDispatched = nil
    G_SignalManager = {
        dispatch = function(_, sig, arg1)
            if sig == SignalConst.EVENT_RECRUIT_GOLD_TEN then
                tenDispatched = arg1
            end
        end
    }
    local RecruitData = require("app.data.RecruitData")
    local rd = setmetatable({updateData = function() end}, {__index = RecruitData})
    local okTen, errTen = pcall(rd._s2cRecruitGoldTen, rd, MessageIDConst.ID_S2C_RecruitGoldTen, decTen)
    check(okTen and type(tenDispatched) == "table" and #tenDispatched == 2 and tenDispatched[1].value == 1508,
        "RecruitData:_s2cRecruitGoldTen sukses tanpa crash bit.tobits(nil) & men-dispatch EVENT_RECRUIT_GOLD_TEN", errTen)

    -- Verifikasi S2C_ChangeHeroFormation memulihkan rawget(old_hero_pos)==0 & S2C_SevenDaysSignNotify memulihkan rawget(id)==0
    local srcForm = {ret = 1, pos = 4, hero_id = 1001000103, old_hero_id = 0, old_hero_pos = 0}
    nmFake:receiveOfflineBuffer(MessageIDConst.ID_S2C_ChangeHeroFormation, pbc.encode("cs.S2C_ChangeHeroFormation", srcForm), srcForm)
    local decForm = recvLog[MessageIDConst.ID_S2C_ChangeHeroFormation]
    check(decForm and rawget(decForm, "old_hero_pos") == 0 and rawget(decForm, "old_hero_id") == 0,
        "NetworkManager:receiveOfflineBuffer memulihkan rawget(old_hero_pos)==0 untuk TeamData:_s2cChangeHeroFormation")

    local srcDay7 = {id = 0, time = 1700000000, group = 1, show_hero = "4502|2502|1502|3502"}
    nmFake:receiveOfflineBuffer(MessageIDConst.ID_S2C_SevenDaysSignNotify, pbc.encode("cs.S2C_SevenDaysSignNotify", srcDay7), srcDay7)
    local decDay7 = recvLog[MessageIDConst.ID_S2C_SevenDaysSignNotify]
    local okBits, bits = pcall(bit.tobits, rawget(decDay7, "id"))
    check(decDay7 and rawget(decDay7, "id") == 0 and okBits and type(bits) == "table",
        "NetworkManager:receiveOfflineBuffer memulihkan rawget(id)==0 untuk Day7SignData bit.tobits()")

    pbc = origPbc
    G_NetworkManager = origNM
    G_SignalManager = origSig
    _G.display = origDisplay
    package.preload["app.utils.UIPopupHelper"] = origPopupHelper
    package.preload["app.utils.TextHelper"] = origTextHelper
    package.preload["yoka.utils.Timeout"] = origTimeout
end
end)()

-- ============================================================== 15. Hotfix 7.3: Embattle 4 Hero, Sorting Hero Pasca-Gacha & Gacha 10x Tutorial Acak
;(function()
section("Hotfix 7.3: Embattle slot kosong = 0, Quality & Urutan Hero Pasca-Gacha, Gacha 10x Tutorial Acak")

local GH = require("app.offline.handlers.GachaHandler")
local LH = require("app.offline.handlers.LoginHandler")
local HT = require("app.offline.handlers.HeroAndTeamHandler")

-- 1) Buat akun baru SEA-1 slot 5, jalankan SetRoleCamp + zhaomu1 + zhaomu2
G_OfflineDB:setSelectedSlot(1, 5)
send("C2S_Login", {token = ODB.makeLoginToken(1, 5), sid = 1})
send("C2S_Create", {name = "", type = 5, is_skip = false})
send("C2S_Flush", {})
send("C2S_SetRoleCamp", {camp = 1, is_skip = false, name = "TutEmbattle"})
local accE = G_OfflineDB:getCurrentAccount()
local f2 = LH.buildFormation(accE)
check(f2.embattle[1] == 2 and f2.embattle[2] == 6 and f2.embattle[3] == 0 and f2.embattle[4] == 0
      and f2.embattle[5] == 0 and f2.embattle[6] == 0,
    "Setelah SetRoleCamp (2 hero): embattle = {2,6,0,0,0,0} (slot kosong wajib 0)",
    table.concat(f2.embattle, ","))

-- Gacha 1x (Kong Kong -> slot 2, Sister Yan -> slot 3)
send("C2S_RecruitGoldOne", {recruit_type = 2})
local f3 = LH.buildFormation(accE)
check(f3.embattle[1] == 2 and f3.embattle[2] == 4 and f3.embattle[3] == 6 and f3.embattle[4] == 0
      and f3.embattle[5] == 0 and f3.embattle[6] == 0,
    "Setelah zhaomu1 (3 hero): embattle = {2,4,6,0,0,0}",
    table.concat(f3.embattle, ","))

-- Gacha 10x tutorial (acak, minimal 1 Oranye+, bukan selalu Chang'e)
local distinctHigh = {}
local anyNotChange = false
local allHaveHigh = true
for trial = 1, 8 do
    GH.setSeed(1000 + trial * 97)
    GH.state(accE).tutorial_gold_ten_done = false
    local msgs10 = send("C2S_RecruitGoldTen", {recruit_type = 2})
    local rep10 = find(msgs10, "S2C_RecruitGoldTen")
    local cntHigh = 0
    for _, a in ipairs((rep10 and rep10.awards) or {}) do
        if a.type == Inv.TYPE_HERO and GH.heroColor(a.value) >= 5 then
            cntHigh = cntHigh + 1
            distinctHigh[a.value] = true
            if a.value ~= 1508 then anyNotChange = true end
        end
    end
    if cntHigh < 1 then allHaveHigh = false end
end
local nDistinct = 0
for _ in pairs(distinctHigh) do nDistinct = nDistinct + 1 end
check(allHaveHigh and anyNotChange and nDistinct >= 3,
    "10x tutorial selalu >= 1 hero Oranye+ dan acak (tidak melulu Chang'e)",
    tostring(allHaveHigh) .. "/distinct=" .. tostring(nDistinct))

-- Setelah tutorial selesai, gacha 10x benar-benar acak (bisa 0 oranye bila RNG hanya biru/ungu)
local sawZeroOrangeAfterTut = false
for trial = 1, 20 do
    GH.setSeed(5000 + trial * 31)
    Inv.add(accE, nil, Inv.TYPE_ITEM, 7, 10)
    local ts2 = GH.state(accE).types["2"]
    ts2.orange_hit, ts2.red_hit = 0, 0
    local msgsPost = send("C2S_RecruitGoldTen", {recruit_type = 2})
    local repPost = find(msgsPost, "S2C_RecruitGoldTen")
    local hi = 0
    for _, a in ipairs((repPost and repPost.awards) or {}) do
        if a.type == Inv.TYPE_HERO and GH.heroColor(a.value) >= 5 then hi = hi + 1 end
    end
    if hi == 0 then sawZeroOrangeAfterTut = true; break end
end
check(sawZeroOrangeAfterTut, "Pasca tutorial: gacha 10x benar-benar acak (bisa dapat tanpa oranye saat tidak pity)")

-- 2) Pasang hero ke-4 -> embattle = {2,4,6,1,0,0}, dan C2S_ChangeEmbattle menerima 0 untuk slot kosong
local fourthId = nil
local inForm = {}
for _, fid in ipairs(accE.modules.formation.hero_ids or {}) do
    if (tonumber(fid) or 0) > 0 then inForm[fid] = true end
end
for _, h in pairs(accE.modules.heroes.list) do
    if not h.is_main and not inForm[h.id] and GH.heroColor(h.base_id) >= 5 then
        fourthId = h.id
        break
    end
end
send("C2S_ChangeHeroFormation", {pos = 4, hero_id = fourthId})
local f4 = LH.buildFormation(accE)
check(f4.embattle[1] == 2 and f4.embattle[2] == 4 and f4.embattle[3] == 6 and f4.embattle[4] == 1
      and f4.embattle[5] == 0 and f4.embattle[6] == 0,
    "Setelah pasang hero ke-4: embattle = {2,4,6,1,0,0} (4 hero di grid, 2 slot kosong = 0)",
    table.concat(f4.embattle, ","))

local ceOut = send("C2S_ChangeEmbattle", {positions = {1, 4, 6, 2, 0, 0}})
local ceRep = find(ceOut, "S2C_ChangeEmbattle")
check(ceRep and ceRep.ret == 1 and accE.modules.formation.embattle[1] == 1 and accE.modules.formation.embattle[4] == 2
      and accE.modules.formation.embattle[5] == 0,
    "C2S_ChangeEmbattle menerima posisi 0 untuk slot kosong saat < 6 hero")

-- 3) Verifikasi OfflineInventory.buildHero menyertakan quality = color & HeroData:getReplaceDataBySort
--    menempatkan hero tier tertinggi yang keluar paling awal (id terkecil) di paling kiri (indeks 1)
local builtOrange = Inv.buildHero({id = 10, base_id = 1508, level = 1})
local builtRed = Inv.buildHero({id = 11, base_id = 1601, level = 1})
check(builtOrange.quality == 5 and builtRed.quality == 6,
    "OfflineInventory.buildHero mengisi field quality sesuai hero.color (oranye=5, merah=6)",
    tostring(builtOrange.quality) .. "/" .. tostring(builtRed.quality))

local origUD = _G.G_UserData
local origDisp = _G.display
_G.display = _G.display or {width = 1136, height = 640, cx = 568, cy = 320}
local HeroData = require("app.data.HeroData")
local function mkUnit(uid, baseId, color, joint)
    return {
        getId = function() return uid end,
        getBase_id = function() return baseId end,
        getColor = function() return color end,
        getQuality = function() return color end,
        getConfig = function() return {type = 2, color = color} end,
        isInBattle = function() return false end,
        isActiveJoint = function() return joint == true end,
        getLevel = function() return 1 end,
        getStar_level = function() return 0 end,
        getRank_lv = function() return 0 end,
    }
end
_G.G_UserData = {
    getTeam = function() return {isHaveSameName = function() return false end} end,
    getBase = function() return {isNewGuide2 = function() return true end, getGuideIds = function() return {} end} end,
}
local hd = setmetatable({
    _heroList = {
        k_1 = mkUnit(1001, 4309, 3, true),   -- biru pull #1 (base_id besar)
        k_2 = mkUnit(1002, 1502, 5, false),  -- oranye pull #2 (id kecil, tanpa joint)
        k_3 = mkUnit(1007, 4502, 5, true),   -- oranye pull #7 (id besar, base_id lebih besar, ada joint)
    },
    _cacheData = {},
}, {__index = HeroData})
local sorted1 = hd:getReplaceDataBySort()
check(sorted1[1] and sorted1[1]:getId() == 1002 and sorted1[2] and sorted1[2]:getId() == 1007,
    "Sorting tutorial: 2 oranye (pull #2 vs #7) -> pull #2 otomatis paling kiri (indeks 1)",
    sorted1[1] and sorted1[1]:getId())

-- Jika ada 1 merah di pull #7 dan 1 oranye di pull #2 -> merah (tier tertinggi) paling kiri
hd._heroList.k_4 = mkUnit(1008, 1601, 6, false)
hd._cacheData = {}
local sorted2 = hd:getReplaceDataBySort()
check(sorted2[1] and sorted2[1]:getId() == 1008 and sorted2[2] and sorted2[2]:getId() == 1002,
    "Sorting tutorial: merah (tier tertinggi) otomatis di paling kiri di atas oranye",
    sorted2[1] and sorted2[1]:getId())
_G.G_UserData = origUD
_G.display = origDisp
end)()

-- ============================================================================
-- PLAN FIX 8: Server Prestise (Fantasy Server SEA-16):
--   1A) Absen 7 Hari (37730 / 37732) bitmask 2^(day-1) & persistensi relog
--   1B) Benefit Langganan Bulanan / Gratis Aktivasi Kado Travel (37734) -> urutan S2C + Klaim Harian (30879)
--   1C) Kado Spesial (Shop 85) persistensi pasca-relog & validasi batas beli Kupon/RMB
--   1D) Benefit Level (37740) & HeroBag (37736 / 37738)
-- ============================================================================
;(function()
section("Plan Fix 8: Server Prestise (SEA-16) — Absen 7 Hari, Kado Travel Gratis, Kado Spesial Shop 85 & Benefit Level")

local RH = require("app.offline.handlers.RechargeHandler")
local payCfgMod = require("app.config.pay")

-- Verifikasi seluruh handler Fantasy Server terdaftar di OfflineRouter
for _, cname in ipairs({
    "ID_C2S_FantasyServerGet",
    "ID_C2S_FantasySignRewardGet",
    "ID_C2S_FantasyMonthCardActivate",
    "ID_C2S_FantasyLevelRewardGet",
    "ID_C2S_FantasyHeroBagSetHero",
    "ID_C2S_FantasyHeroBagGet",
}) do
    check(G_OfflineRouter:hasHandler(MessageIDConst[cname]), cname .. " terdaftar di OfflineRouter")
end

-- Buat akun baru di Server Prestise SEA-16 (Slot 1)
G_OfflineDB:setSelectedSlot(16, 1)
send("C2S_Login", {token = ODB.makeLoginToken(16, 1), sid = 16})
send("C2S_Create", {name = "", type = 1})
local fl16 = send("C2S_Flush", {})
local acc16 = G_OfflineDB:getCurrentAccount()
check(acc16 ~= nil and G_OfflineDB:isFantasyServer(16) == true, "SEA-16 terdeteksi sebagai Fantasy Server")

-- 1A) Absen 7 Hari Prestise
local fsInit = find(fl16, "S2C_FantasyServerGet")
local rechInit = find(fl16, "S2C_GetRecharge")
check(fsInit and fsInit.ret == 1 and fsInit.sign_stats == 0 and fsInit.is_active_month_card == false,
    "C2S_Flush di SEA-16 mem-push S2C_FantasyServerGet (sign_stats=0, is_active_month_card=false)")
check(rechInit and rechInit.ret == 1, "C2S_Flush di SEA-16 juga mem-push S2C_GetRecharge")

local item2003Before = Inv.getItem(acc16, 2003)
local sign1Out = send("C2S_FantasySignRewardGet", {id = 1})
local sign1Rep = find(sign1Out, "S2C_FantasySignRewardGet")
check(sign1Rep and sign1Rep.ret == 1 and sign1Rep.id == 1
      and sign1Rep.awards and sign1Rep.awards[1] and sign1Rep.awards[1].value == 2003
      and Inv.getItem(acc16, 2003) == item2003Before + 1,
    "C2S_FantasySignRewardGet day=1 berhasil & memberi Item 2003 (Box Pilihan 8 Jenderal Merah)")
local fsAfterSign1 = find(send("C2S_FantasyServerGet", {}), "S2C_FantasyServerGet")
check(fsAfterSign1 and fsAfterSign1.sign_stats == 1,
    "S2C_FantasyServerGet.sign_stats == 1 (2^0) setelah klaim Hari 1", fsAfterSign1 and fsAfterSign1.sign_stats)

-- Klaim ulang Hari 1 & klaim Hari 2 di Hari 1 harus ditolak
local sign1Dup = find(send("C2S_FantasySignRewardGet", {id = 1}), "S2C_FantasySignRewardGet")
local sign2Early = find(send("C2S_FantasySignRewardGet", {id = 2}), "S2C_FantasySignRewardGet")
check(sign1Dup and sign1Dup.ret ~= 1 and sign2Early and sign2Early.ret ~= 1,
    "Klaim ulang Hari 1 & klaim Hari 2 di Hari 1 ditolak")

-- Relog (C2S_Flush ulang) tetap mempertahankan sign_stats == 1
local fl16Relog = send("C2S_Flush", {})
local fsRelog = find(fl16Relog, "S2C_FantasyServerGet")
check(fsRelog and fsRelog.sign_stats == 1,
    "Relog C2S_Flush mempertahankan S2C_FantasyServerGet.sign_stats == 1")

-- 1B) Benefit Langganan Bulanan / Gratis Aktivasi Kado Travel (card_id = 1)
local ingotBeforeMc = Inv.getCurrency(acc16, 2)
local mcActOut = send("C2S_FantasyMonthCardActivate", {card_id = 1})
local idxAct, idxRech = nil, nil
for i, rec in ipairs(mcActOut) do
    if rec.name == "S2C_FantasyMonthCardActivate" and not idxAct then idxAct = i end
    if rec.name == "S2C_GetRecharge" and not idxRech then idxRech = i end
end
local mcActRep = find(mcActOut, "S2C_FantasyMonthCardActivate")
local mcRechPush = find(mcActOut, "S2C_GetRecharge")
check(mcActRep and mcActRep.ret == 1 and mcActRep.card_id == 1
      and idxAct ~= nil and idxRech ~= nil and idxAct < idxRech,
    "C2S_FantasyMonthCardActivate membalas S2C_FantasyMonthCardActivate SEBELUM push S2C_GetRecharge",
    tostring(idxAct) .. "<" .. tostring(idxRech))
check(Inv.getCurrency(acc16, 2) == ingotBeforeMc + 800,
    "Gratis Aktivasi Kado Travel memberi hadiah langsung +800 Ingot (reward1)",
    Inv.getCurrency(acc16, 2) - ingotBeforeMc)
check(mcRechPush and mcRechPush.month_card and mcRechPush.month_card[1]
      and mcRechPush.month_card[1].id == 1
      and mcRechPush.month_card[1].expire_days == 31
      and mcRechPush.month_card[1].using_state == true,
    "Push S2C_GetRecharge mengaktifkan Kartu Bulanan (id=1, expire_days=31, using_state=true)")
local fsAfterMc = find(send("C2S_FantasyServerGet", {}), "S2C_FantasyServerGet")
check(fsAfterMc and fsAfterMc.is_active_month_card == true,
    "is_active_month_card berubah menjadi true setelah aktivasi gratis")

-- Aktivasi kedua kali harus ditolak
local mcActDup = find(send("C2S_FantasyMonthCardActivate", {card_id = 1}), "S2C_FantasyMonthCardActivate")
check(mcActDup and mcActDup.ret ~= 1, "Aktivasi gratis Kado Travel kedua kali ditolak")

-- Klaim hadiah harian tepat setelah aktivasi gratis -> 600 Ingot + 1 Item 411 + 1 Item 13010
local ingotBeforeDaily = Inv.getCurrency(acc16, 2)
local i411Before = Inv.getItem(acc16, 411)
local i13010Before = Inv.getItem(acc16, 13010)
local useMcOut = send("C2S_UseMonthlyCard", {id = 1})
local useMcRep = find(useMcOut, "S2C_UseMonthlyCard")
local useMcPush = find(useMcOut, "S2C_GetRecharge")
check(useMcRep and useMcRep.ret == 1
      and Inv.getCurrency(acc16, 2) == ingotBeforeDaily + 600
      and Inv.getItem(acc16, 411) == i411Before + 1
      and Inv.getItem(acc16, 13010) == i13010Before + 1,
    "C2S_UseMonthlyCard pasca aktivasi gratis memberi 600 Ingot + 1 Wolu Trigram (411) + 1 Peti Rahasia (13010)")
check(useMcPush and useMcPush.month_card and useMcPush.month_card[1]
      and useMcPush.month_card[1].using_state == false,
    "Setelah klaim harian Kado Travel, using_state berubah menjadi false")

-- 1C) Kado Spesial (Shop 85, level_min=4) persistensi pasca-relog & validasi batas beli Kupon/RMB
acc16.role.level = 10
local buy8501 = find(send("C2S_BuyShopGoods", {shop_id = 85, goods_id = 8501, buy_count = 1}), "S2C_BuyShopGoods")
check(buy8501 and buy8501.ret == 1 and buy8501.goods_id == 8501,
    "Kado Spesial Shop 85 item gratis 8501 berhasil dibeli")
local buy8501DupOut = send("C2S_BuyShopGoods", {shop_id = 85, goods_id = 8501, buy_count = 1})
local buy8501DupRep = find(buy8501DupOut, "S2C_BuyShopGoods")
local buy8501Resync = find(buy8501DupOut, "S2C_GetShopInfo")
check(buy8501DupRep and buy8501DupRep.ret == MessageErrorConst.RET_SHOP_BUY_COUNT_EXCEED_LIMIT
      and buy8501Resync and buy8501Resync.shop_id == 85,
    "Beli ulang item gratis 8501 ditolak (RET_SHOP_BUY_COUNT_EXCEED_LIMIT) + resync S2C_GetShopInfo")

-- Beli item kupon 8502 (payId = 18051, num_ban_value = 1) via C2S_CouponRecharge
local p18051 = payCfgMod.get(18051)
G_OfflineDB:setFreepay(false, acc16)
Inv.add(acc16, nil, Inv.TYPE_RESOURCE, RH.RES_VOUCHERS, (p18051.rmb or 6) * 3)
local coupBefore1 = Inv.getCurrency(acc16, RH.RES_VOUCHERS)
local coup8502 = find(send("C2S_CouponRecharge", {pay_id = 18051}), "S2C_CouponRecharge")
check(coup8502 and coup8502.ret == 1 and Inv.getCurrency(acc16, RH.RES_VOUCHERS) == coupBefore1 - p18051.rmb,
    "Kado Spesial 8502 (payId=18051, limit=1) berhasil dibeli lewat C2S_CouponRecharge")

-- Simulasi relog (C2S_Flush ulang): S2C_GetShopInfo shop 85 harus langsung di-push dengan 8501=1 & 8502=1
local fl16Shop = send("C2S_Flush", {})
local shop85Push = nil
for _, rec in ipairs(fl16Shop) do
    if rec.name == "S2C_GetShopInfo" and rec.msg and rec.msg.shop_id == 85 then
        shop85Push = rec.msg
        break
    end
end
local cnt8501, cnt8502 = 0, 0
for _, g in ipairs(shop85Push and shop85Push.fixed_shop and shop85Push.fixed_shop.goods or {}) do
    if g.goods_id == 8501 then cnt8501 = g.buy_count end
    if g.goods_id == 8502 then cnt8502 = g.buy_count end
end
check(shop85Push ~= nil and cnt8501 == 1 and cnt8502 == 1,
    "Relog C2S_Flush langsung mem-push S2C_GetShopInfo shop_id=85 dengan buy_count utuh (8501=1, 8502=1)",
    tostring(cnt8501) .. "/" .. tostring(cnt8502))

-- Percobaan beli ulang 8502 via C2S_CouponRecharge HARUS ditolak, kupon utuh, dan S2C_GetShopInfo di-push ulang
local coupBeforeDup = Inv.getCurrency(acc16, RH.RES_VOUCHERS)
local coupDupOut = send("C2S_CouponRecharge", {pay_id = 18051})
local coupDupRep = find(coupDupOut, "S2C_CouponRecharge")
local coupDupShop = find(coupDupOut, "S2C_GetShopInfo")
check(coupDupRep and coupDupRep.ret == MessageErrorConst.RET_SHOP_BUY_COUNT_EXCEED_LIMIT
      and Inv.getCurrency(acc16, RH.RES_VOUCHERS) == coupBeforeDup
      and coupDupShop and coupDupShop.shop_id == 85,
    "Beli ulang 8502 via C2S_CouponRecharge ditolak (limit), kupon tidak terpotong, & resync Shop 85")

-- Percobaan beli ulang 8502 via confirmPay (Saldo Voucher Top-Up / FREEPAY) juga HARUS ditolak
G_OfflineDB:addVoucher(100, acc16)
local vBeforeDup = G_OfflineDB:getVoucherBalance(acc16)
captured = {}
local okPayDup, reasonPayDup = RH.confirmPay(p18051)
runScheduler()
check(okPayDup == false and reasonPayDup == "limit"
      and math.abs(G_OfflineDB:getVoucherBalance(acc16) - vBeforeDup) < 0.001,
    "Beli ulang 8502 via confirmPay ditolak (reason='limit') dan Saldo Voucher tidak terpotong", reasonPayDup)

-- 1D) Benefit Level Prestise (37740) & HeroBag (37736 / 37738)
acc16.role.level = 19
local lvEarly = find(send("C2S_FantasyLevelRewardGet", {level = 20}), "S2C_FantasyLevelRewardGet")
check(lvEarly and lvEarly.ret ~= 1, "C2S_FantasyLevelRewardGet lv=20 ditolak saat akun masih Lv.19")

acc16.role.level = 20
local i7BeforeLv = Inv.getItem(acc16, 7)
local lv20Rep = find(send("C2S_FantasyLevelRewardGet", {level = 20}), "S2C_FantasyLevelRewardGet")
check(lv20Rep and lv20Rep.ret == 1 and lv20Rep.level == 20 and Inv.getItem(acc16, 7) == i7BeforeLv + 10,
    "C2S_FantasyLevelRewardGet lv=20 berhasil & memberi 10x Item 7")
local fsAfterLv = find(send("C2S_FantasyServerGet", {}), "S2C_FantasyServerGet")
local hasLv20 = false
for _, v in ipairs(fsAfterLv and fsAfterLv.level_has_award or {}) do
    if v == 20 then hasLv20 = true end
end
check(hasLv20, "S2C_FantasyServerGet.level_has_award mencatat level 20")
local lv20Dup = find(send("C2S_FantasyLevelRewardGet", {level = 20}), "S2C_FantasyLevelRewardGet")
check(lv20Dup and lv20Dup.ret ~= 1, "Klaim ulang Benefit Level lv=20 ditolak")

-- HeroBag (37736 / 37738)
local hbSet = find(send("C2S_FantasyHeroBagSetHero", {hero_base_id = 1601}), "S2C_FantasyHeroBagSetHero")
check(hbSet and hbSet.ret == 1 and hbSet.hero_bag and hbSet.hero_bag.set_hero == 1601,
    "C2S_FantasyHeroBagSetHero menyimpan pilihan hero merah (1601)")
local hbCfg1 = require("app.config.fantasy_server_herobag").indexOf(1)
if hbCfg1 then
    local hbGet = find(send("C2S_FantasyHeroBagGet", {bag_id = hbCfg1.id}), "S2C_FantasyHeroBagGet")
    check(hbGet and hbGet.ret == 1 and hbGet.bag_id == hbCfg1.id,
        "C2S_FantasyHeroBagGet berhasil mengklaim hadiah bag_id=" .. tostring(hbCfg1.id))
end

-- Hari 2 pada SEA-16 membuka klaim Absen Hari 2 (bitmask 2^0 + 2^1 = 3)
G_OfflineDB:advanceServerDay(16, 1)
local sign2Ok = find(send("C2S_FantasySignRewardGet", {id = 2}), "S2C_FantasySignRewardGet")
local fsDay2 = find(send("C2S_FantasyServerGet", {}), "S2C_FantasyServerGet")
check(sign2Ok and sign2Ok.ret == 1 and fsDay2 and fsDay2.sign_stats == 3,
    "Hari 2 SEA-16: klaim Absen Hari 2 sukses & sign_stats == 3 (bitmask 2^0 + 2^1)",
    fsDay2 and fsDay2.sign_stats)

-- Aktivasi gratis Kado Travel di server non-Prestise (SEA-1) harus ditolak
G_OfflineDB:setSelectedSlot(1, 5)
send("C2S_Login", {token = ODB.makeLoginToken(1, 5), sid = 1})
send("C2S_Flush", {})
local nonFantasyMc = find(send("C2S_FantasyMonthCardActivate", {card_id = 1}), "S2C_FantasyMonthCardActivate")
check(nonFantasyMc and nonFantasyMc.ret ~= 1,
    "C2S_FantasyMonthCardActivate ditolak di server non-Prestise (SEA-1)")
end)()

-- ============================================================================
-- PLAN FIX 9:
--   2A) Skill Engine berbasis skill_info & effect_info (12 Healer Playable + 7402,
--       Buffer, Target DPS, Efek Sekunder, & Simulasi Battle Elder Sister Yan 2402)
--   2B) Scaling Musuh Stage Awal Statis + Distribusi growthPower (One-Shot tanpa Miss)
--   2C) RollNotice (LOCATION={1,2}, _checkPaomadengValid & _checkChatValid)
--   2D) OfflineBotChatGenerator (World/Lang/Guild, activeChatters, mini-dialog, BOT_OFF)
-- ============================================================================
;(function()
section("Plan Fix 9: Skill Healer/Buffer, Stage Awal One-Shot, RollNotice & Ambient Bot Chat")

local Builder = require("app.offline.OfflineBattleBuilder")
local RollGen = require("app.offline.OfflineRollNoticeGenerator")
local ChatGen = require("app.offline.OfflineBotChatGenerator")
local siCfg   = require("app.config.skill_info")

-- ---- 2A: Skill Engine berbasis skill_info & effect_info ----
local yanNorm = Builder.getSkillSpec(24021001, 1)
check(yanNorm and yanNorm.ally == true and yanNorm.isHeal == true
      and yanNorm.mode == "lowest_hp" and yanNorm.count == 1 and math.abs(yanNorm.coef - 1.0) < 0.001,
    "2A: Elder Sister Yan normal (24021001) = heal 1 sekutu HP terendah coef 1.0",
    yanNorm and (tostring(yanNorm.ally) .. "/" .. tostring(yanNorm.mode) .. "/" .. tostring(yanNorm.count)))

local yanUlt = Builder.getSkillSpec(24021002, 2)
check(yanUlt and yanUlt.ally == true and yanUlt.isHeal == true
      and yanUlt.mode == "lowest_hp" and yanUlt.count == 3 and math.abs(yanUlt.coef - 1.44) < 0.001,
    "2A: Elder Sister Yan ult (24021002) = heal 3 sekutu HP terendah coef 1.44",
    yanUlt and (tostring(yanUlt.ally) .. "/" .. tostring(yanUlt.mode) .. "/" .. tostring(yanUlt.count)))

-- Verifikasi 12 hero healer playable di hero_skill_level + skill 74021002 di skill_info
local playableHealers = {1408, 1507, 2203, 2402, 2507, 2603, 3407, 3507, 4205, 4305, 4408, 4507}
local allHealersOk = true
local badHealer = nil
for _, hid in ipairs(playableHealers) do
    for st = 1, 2 do
        local sid = Builder.getSkillId(hid, st, 0)
        local sp = Builder.getSkillSpec(sid, st)
        if not (sid > 0 and sp.ally == true and sp.isHeal == true) then
            allHealersOk = false
            badHealer = hid .. "_st" .. st
            break
        end
    end
end
local h7402 = Builder.getSkillSpec(74021002, 2)
check(allHealersOk and h7402.ally == true and h7402.isHeal == true,
    "2A: Seluruh 12 healer playable + skill 74021002 terdeteksi ally=true & isHeal=true", badHealer)

-- Verifikasi pure buffer (effct_type=2/3, parameter_a=0, ally range)
local pureBuffSpec = Builder.getSkillSpec(75021002, 2)
check(pureBuffSpec and pureBuffSpec.ally == true and pureBuffSpec.isPureBuff == true and pureBuffSpec.isHeal == false,
    "2A: Skill pure buffer (75021002) terdeteksi ally=true, isPureBuff=true, isHeal=false")

-- Verifikasi target DPS dari skill_info (202 back_single, 203 column, 204 front, 205 back, 208 all)
local wantModes = {[202] = "back_single", [203] = "column", [204] = "front", [205] = "back", [208] = "all"}
local foundModes = {}
for i = 1, siCfg.length() do
    local row = siCfg.indexOf(i)
    if row and row.effct_type == 1 and wantModes[row.skill_range] and not foundModes[row.skill_range] then
        local sp = Builder.getSkillSpec(row.id, row.skill_type or 2)
        if sp.mode == wantModes[row.skill_range] and sp.ally == false and sp.isDamage == true then
            foundModes[row.skill_range] = row.id
        end
    end
end
local allDpsModesOk = foundModes[202] and foundModes[203] and foundModes[204] and foundModes[205] and foundModes[208]
check(allDpsModesOk ~= nil, "2A: Target DPS skill_info (202 back_single, 203 column, 204 front, 205 back, 208 all) akurat")

-- Verifikasi effect_info terbaca dengan nama kolom resmi parameter_1..4 (Chang'e 1508 +1 anger, 1501 stun 2001, 2601 drain anger)
local spChange = Builder.getSkillSpec(15081002, 2)
local hasSelfAnger = false
for _, ef in ipairs(spChange.effects or {}) do
    if ef.type == 2 and ef.range == 101 and ef.p1 == 1 then hasSelfAnger = true end
end
local spStun = Builder.getSkillSpec(15011002, 2)
local hasStun2001 = false
for _, ef in ipairs(spStun.effects or {}) do
    if ef.type == 1 and ef.p1 == 2001 then hasStun2001 = true end
end
local spDrain = Builder.getSkillSpec(26011002, 2)
local hasDrainAnger = false
for _, ef in ipairs(spDrain.effects or {}) do
    if ef.type == 3 and ef.p1 == 1 then hasDrainAnger = true end
end
check(hasSelfAnger and hasStun2001 and hasDrainAnger,
    "2A: effect_info terbaca akurat (1508 +anger, 1501 stun 2001, 2601 drain anger)")

-- Simulasi battle penuh dengan Elder Sister Yan (2402) di pos 5 (member id 105) + validasi BattleReport via cs.proto
local healTeam = {
    name = "TimHealer", base_id = 7001, power = 30000, officer_level = 1, is_user = true, uid = 1,
    units = {
        {base_id = 7001, monster_id = 0, level = 20, rank_lv = 2, star = 1, limit_lv = 0, power = 10000, pos = 4, is_leader = true},
        {base_id = 2402, monster_id = 0, level = 20, rank_lv = 2, star = 1, limit_lv = 0, power = 10000, pos = 5, is_leader = false},
        {base_id = 1508, monster_id = 0, level = 20, rank_lv = 2, star = 1, limit_lv = 0, power = 10000, pos = 6, is_leader = false},
    }
}
local enemyTeam = {
    name = "MusuhUji", base_id = 1501, power = 30000, officer_level = 0, is_user = false, uid = 0,
    units = {
        {base_id = 1501, monster_id = 0, level = 20, rank_lv = 1, star = 0, limit_lv = 0, power = 10000, pos = 4, is_leader = false},
        {base_id = 2501, monster_id = 0, level = 20, rank_lv = 1, star = 0, limit_lv = 0, power = 10000, pos = 5, is_leader = false},
        {base_id = 3501, monster_id = 0, level = 20, rank_lv = 1, star = 0, limit_lv = 0, power = 10000, pos = 6, is_leader = false},
    }
}
local yanReportId, yanRes, yanReport = Builder.fightAndStore({
    attacker = healTeam, defender = enemyTeam, seed = 20261127, first_order = 2,
})
local yanRepMsg = find(send("C2S_GetNormalBattleReport", {report_id = yanReportId}), "S2C_GetNormalBattleReport")
check(yanRepMsg and yanRepMsg.ret == 1 and yanRepMsg.report ~= nil,
    "2A: BattleReport simulasi healer valid dikirim via S2C_GetNormalBattleReport")
local yanTurns, yanBadTarget, yanBadType, yanBadFlag = 0, 0, 0, 0
for _, rd in ipairs(yanReport.waves[1].rounds or {}) do
    for _, tr in ipairs(rd.turns or {}) do
        if tr.member == 105 then
            yanTurns = yanTurns + 1
            local oa = tr.actions[1] and tr.actions[1].oneAttack
            if not oa or oa.skill_id_target1 ~= 1 then yanBadFlag = yanBadFlag + 1 end
            for _, ai in ipairs(oa and oa.attack_infos or {}) do
                if ai.type ~= 2 then yanBadType = yanBadType + 1 end
                if (ai.defense_member or 999) >= 200 then yanBadTarget = yanBadTarget + 1 end
            end
        end
    end
end
check(yanTurns >= 1 and yanBadFlag == 0 and yanBadType == 0 and yanBadTarget == 0,
    "2A: Seluruh turn Elder Sister Yan (2402) menargetkan sekutu (skill_id_target1=1, type=2, 0 damage musuh)",
    string.format("turns=%d badFlag=%d badType=%d badTarget=%d", yanTurns, yanBadFlag, yanBadType, yanBadTarget))

-- ---- 2B: Distribusi growthPower & Stage Bab 2 One-Shot Tanpa Miss ----
local acc9 = G_OfflineDB:getCurrentAccount()
acc9.role.level = 30
acc9.role.officer_level = 10
Inv.add(acc9, nil, Inv.TYPE_RESOURCE, Inv.RES_VIT, 500)
-- Simulasikan akun full gear max: bonus growthPower jauh di atas jumlah h.power mentah
acc9.role.power = 250000
local team9 = Builder.makeUserTeam(acc9)
check(team9.power == acc9.role.power,
    "2B: makeUserTeam(acc) mendistribusikan seluruh bonus CP akun (growthPower) ke tim tempur",
    tostring(team9.power) .. "==" .. tostring(acc9.role.power))

-- Pastikan Stage 100201 terbuka (selesaikan 100105..100107 di state save)
acc9.modules.stages = acc9.modules.stages or {}
for _, sidDone in ipairs({100101, 100102, 100103, 100104, 100105, 100106, 100107}) do
    acc9.modules.stages[tostring(sidDone)] = {star = 3, count = 1, finished = true, reset = 0, box = false}
end
local st201Msgs = send("C2S_ExecuteStage", {stage_id = 100201})
local st201Rep = find(st201Msgs, "S2C_ExecuteStage")
local st201Br = st201Rep and st201Rep.battle_report and Builder.getReport(st201Rep.battle_report)
if st201Rep and st201Rep.battle_report then
    send("C2S_GetNormalBattleReport", {report_id = st201Rep.battle_report})
end
local anyMiss201, allOneShot201, dmgHits201 = false, true, 0
local rounds201 = st201Br and st201Br.waves and st201Br.waves[1] and #(st201Br.waves[1].rounds or {}) or 99
for _, rd in ipairs(st201Br and st201Br.waves and st201Br.waves[1] and st201Br.waves[1].rounds or {}) do
    for _, tr in ipairs(rd.turns or {}) do
        if tr.teamIndex == 1 then
            local oa = tr.actions[1] and tr.actions[1].oneAttack
            for _, ai in ipairs(oa and oa.attack_infos or {}) do
                if ai.type == 1 then
                    dmgHits201 = dmgHits201 + 1
                    if ai.is_live ~= false then allOneShot201 = false end
                end
                for _, hi in ipairs(ai.hurt_infos or {}) do
                    if hi.id == 1 then anyMiss201 = true end
                end
            end
        end
    end
end
check(st201Rep and st201Rep.ret == 1 and st201Rep.is_win == true
      and st201Br and st201Br.defense_power <= 5000 and dmgHits201 >= 1 and allOneShot201 and not anyMiss201,
    "2B: Akun full gear (CP=250k) membantai Stage Bab 2 (100201) CP statis<=5000 (1 hit/target & 0 Miss)",
    st201Br and ("defCP=" .. tostring(st201Br.defense_power) .. " rounds=" .. tostring(rounds201)
        .. " hits=" .. tostring(dmgHits201) .. " oneShot=" .. tostring(allOneShot201) .. " miss=" .. tostring(anyMiss201)))

-- Juga uji Boss Bab 2 (100204): 1 hit/target, CP statis<=5000, & 0 Miss
for _, sidDone in ipairs({100202, 100203}) do
    acc9.modules.stages[tostring(sidDone)] = {star = 3, count = 1, finished = true, reset = 0, box = false}
end
local st204Rep = find(send("C2S_ExecuteStage", {stage_id = 100204}), "S2C_ExecuteStage")
local st204Br = st204Rep and st204Rep.battle_report and Builder.getReport(st204Rep.battle_report)
local allOneShot204, anyMiss204, dmgHits204 = true, false, 0
for _, rd in ipairs(st204Br and st204Br.waves and st204Br.waves[1] and st204Br.waves[1].rounds or {}) do
    for _, tr in ipairs(rd.turns or {}) do
        if tr.teamIndex == 1 then
            local oa = tr.actions[1] and tr.actions[1].oneAttack
            for _, ai in ipairs(oa and oa.attack_infos or {}) do
                if ai.type == 1 then
                    dmgHits204 = dmgHits204 + 1
                    if ai.is_live ~= false then allOneShot204 = false end
                end
                for _, hi in ipairs(ai.hurt_infos or {}) do
                    if hi.id == 1 then anyMiss204 = true end
                end
            end
        end
    end
end
check(st204Rep and st204Rep.ret == 1 and st204Rep.is_win == true
      and st204Br and st204Br.defense_power <= 5000 and dmgHits204 >= 1 and allOneShot204 and not anyMiss204,
    "2B: Akun full gear membantai Boss Bab 2 (100204) CP statis<=5000 (1 hit/target & 0 Miss)",
    st204Br and ("defCP=" .. tostring(st204Br.defense_power) .. " hits=" .. tostring(dmgHits204)
        .. " oneShot=" .. tostring(allOneShot204) .. " miss=" .. tostring(anyMiss204)))

-- Uji tim penuh 6 DPS melawan monster Bab 2 (1100211) selesai tuntas dalam 1 round
local fullDps6 = {name = "Full6DPS", base_id = 7001, power = 240000, officer_level = 10, is_user = true, uid = 1, units = {}}
for idx, bid in ipairs({7001, 1501, 1508, 2501, 3501, 4501}) do
    fullDps6.units[idx] = {base_id = bid, monster_id = 0, level = 50, rank_lv = 5, star = 3, limit_lv = 0, power = 40000, pos = idx + 3, is_leader = idx == 1}
end
local m201Raw = Builder.makeMonsterTeam(1100211, {wave = 1})
local m201Scaled = Builder.makeMonsterTeam(1100211, {wave = 1, power_scale = math.min(1, 4000 / math.max(m201Raw.power, 1))})
local _, res6 = Builder.fight({attacker = fullDps6, defender = m201Scaled, seed = 20261127})
check(res6.is_win and res6.rounds == 1 and res6.die_num == 0,
    "2B: Tim penuh 6 DPS full gear menyelesaikan monster Bab 2 dalam tepat 1 round (0 korban)",
    "rounds=" .. tostring(res6.rounds))

-- ---- 2C: RollNotice (Pita Pengumuman + Chat Sistem & Guard Pasca Tutorial) ----
check(RollGen.LOCATION and RollGen.LOCATION[1] == 1 and RollGen.LOCATION[2] == 2,
    "2C: OfflineRollNoticeGenerator.LOCATION = {1, 2} (Pita Atas + Chat Sistem)")
local rnPrev = #ALL_S2C
local rnOk = RollGen.emit()
runScheduler()
local rnPushed = nil
for i = rnPrev + 1, #ALL_S2C do
    if ALL_S2C[i].name == "S2C_RollNotice" then rnPushed = ALL_S2C[i].msg; break end
end
check(rnOk and rnPushed and rnPushed.notice_id > 0 and rnPushed.location and rnPushed.location[1] == 1 and rnPushed.location[2] == 2,
    "2C: OfflineRollNoticeGenerator.emit mendorong S2C_RollNotice valid ke lokasi {1, 2}")

-- Uji RollNoticeData:_checkChatValid() & _checkPaomadengValid() di OFFLINE_MODE
local origOffMode = rawget(_G, "OFFLINE_MODE")
local origTM9 = rawget(_G, "G_TutorialManager")
local origUD9 = rawget(_G, "G_UserData")
local origPrePmd = package.preload["app.config.paomadeng"]
local origPreBs = package.preload["app.config.bullet_screen"]
_G.OFFLINE_MODE = true
local RollNoticeData = require("app.data.RollNoticeData")
local rnInst = setmetatable({}, {__index = RollNoticeData})
_G.G_TutorialManager = { isDoingStep = function() return true end }
_G.G_UserData = { getBase = function() return { getChange_name_count = function() return 1 end, getLevel = function() return 5 end } end }
check(rnInst:_checkChatValid() == true, "2C: RollNoticeData:_checkChatValid() == true di OFFLINE_MODE")
check(rnInst:_checkPaomadengValid() == false, "2C: RollNoticeData:_checkPaomadengValid() == false saat tutorial aktif")
_G.G_TutorialManager = { isDoingStep = function() return false end }
check(rnInst:_checkPaomadengValid() == true, "2C: RollNoticeData:_checkPaomadengValid() == true pasca tutorial (bernama/Lv.3+)")
_G.OFFLINE_MODE = origOffMode
_G.G_TutorialManager = origTM9
_G.G_UserData = origUD9
package.preload["app.config.paomadeng"] = origPrePmd
package.preload["app.config.bullet_screen"] = origPreBs

-- ---- 2D: OfflineBotChatGenerator (World/Lang/Guild, activeChatters, mini-dialog, BOT_OFF) ----
G_OfflineDB:setSetting("bot_visible", true)
local chatPrev = #ALL_S2C
local okW, botW = ChatGen.emit({channel = ChatGen.CHANNEL_WORLD})
local okL, botL = ChatGen.emit({channel = ChatGen.CHANNEL_LANG})
local okG, botG = ChatGen.emit({channel = ChatGen.CHANNEL_GUILD})
runScheduler()
local s2cChats = 0
for i = chatPrev + 1, #ALL_S2C do
    if ALL_S2C[i].name == "S2C_Chat" then s2cChats = s2cChats + 1 end
end
check(okW and okL and okG and botW and botL and botG and s2cChats == 3,
    "2D: OfflineBotChatGenerator.emit mendorong S2C_Chat valid di World/Lang/Guild", s2cChats)

-- Uji variasi nama + pengulangan activeChatters + sender_id ~= acc.uid pada 30 sampel
local nameCounts, distinctNames, hasRepeat, anySelfUid = {}, 0, false, false
for i = 1, 30 do
    local cm = ChatGen.buildChatMessage(acc9, {channel = ChatGen.CHANNEL_WORLD})
    if cm then
        if cm.sender_id == acc9.uid then anySelfUid = true end
        nameCounts[cm.sender] = (nameCounts[cm.sender] or 0) + 1
        if nameCounts[cm.sender] == 1 then
            distinctNames = distinctNames + 1
        elseif nameCounts[cm.sender] >= 2 then
            hasRepeat = true
        end
    end
end
check(not anySelfUid and distinctNames >= 4 and hasRepeat,
    "2D: Bot chat memakai nama bervariasi & ada pengulangan dari activeChatters (tidak pernah pakai uid pemain)",
    string.format("distinct=%d repeat=%s self=%s", distinctNames, tostring(hasRepeat), tostring(anySelfUid)))

-- Uji tick & mini-dialog tidak crash (regresi pcall 3 return value)
local okTick, errTick = pcall(function()
    for _ = 1, 15 do ChatGen.tick(40) end
end)
runScheduler()
check(okTick, "2D: OfflineBotChatGenerator.tick (termasuk mini-dialog 2 giliran) berjalan tanpa error", errTick)

-- Uji BOT_OFF mematikan generator chat sepenuhnya
G_OfflineDB:setSetting("bot_visible", false)
local msgOff = ChatGen.buildChatMessage(acc9, {channel = ChatGen.CHANNEL_WORLD})
local emitOff = ChatGen.emit({channel = ChatGen.CHANNEL_WORLD})
G_OfflineDB:setSetting("bot_visible", true)
check(msgOff == nil and emitOff == false,
    "2D: OfflineBotChatGenerator berhenti total saat BOT_OFF")
end)()

-- ============================================================================
-- PLAN FIX 10:
--   Peta Dunia (WorldChapterView) Hilang / Tertutup Awan Setelah Clear 42/42
--   1) Normal Server (SEA-1, is_new_guide=true, is_skip=false) pasca SetRoleCamp
--   2) Prestige Server (SEA-16, is_new_guide=true, is_skip=true) pasca skip tutorial
--   3) DEV Server (DEV-31, is_new_guide=false) pasca Create + Flush
--   4) Auto-Heal Save Lama (sudah clear 42/42 20101|20102 tapi Ch.1 macet 1/6)
--   5) Hardening WorldChapterIcon:_showCloudDisappear (fallback sinkron + timeout)
-- ============================================================================
;(function()
section("Plan Fix 10: Chapter 1 StoryPoint & pass_count Sync (Normal/Prestise/Dev/Save Lama) + WorldChapterIcon")

local StoryStage = require("app.config.story_stage")

-- Simulasi persis logika client ChapterData:_s2cGetStoryPoint (ChapterData.lua:491-498)
local function simClientClampStoryPoint(isNewGuide, passStageNum, serverPassIndex)
    local stageIdList = isNewGuide and {100105, 100106, 100107} or {100101, 100102, 100103, 100104}
    local passIndex = serverPassIndex
    for i, sid in ipairs(stageIdList) do
        local stageCfg = StoryStage.get(sid)
        if passStageNum < i and stageCfg.owner_point <= passIndex then
            passIndex = stageCfg.owner_point - 1
            break
        end
    end
    return passIndex
end

local function findChapter(chListMsg, chId, field)
    local arr = chListMsg and chListMsg[field or "chapters"] or {}
    for _, c in ipairs(arr) do
        if c.id == chId then return c end
    end
    return nil
end

local function findStoryPoint(spMsg, chId)
    for _, kv in ipairs((spMsg and spMsg.story_points) or {}) do
        if kv.Key == chId then return kv.Value end
    end
    return 0
end

-- 1) Normal Server (SEA-1, slot 6, is_new_guide=true, is_skip=false) pasca C2S_SetRoleCamp
G_OfflineDB:setSelectedSlot(1, 6)
send("C2S_Login", {token = ODB.makeLoginToken(1, 6), sid = 1})
send("C2S_Create", {name = "", type = 5, is_skip = false})
-- Sebelum SetRoleCamp (prolog Node 1_1): Chapter 1 BELUM boleh selesai otomatis
local flPreCamp = send("C2S_Flush", {})
local ch1Pre = findChapter(find(flPreCamp, "S2C_GetChapterList"), 1, "chapters")
check(ch1Pre and ch1Pre.is_pass == false and ch1Pre.pass_count == 0,
    "10.1a: Prolog baru sebelum SetRoleCamp menjaga Chapter 1 belum tamat (pass_count=0)",
    ch1Pre and ch1Pre.pass_count)

-- Setelah SetRoleCamp(camp=1, is_skip=false) -> Flush
send("C2S_SetRoleCamp", {camp = 1, is_skip = false, name = "NormalMap"})
local flNorm = send("C2S_Flush", {})
local ch1Norm = findChapter(find(flNorm, "S2C_GetChapterList"), 1, "chapters")
local ptNorm = findStoryPoint(find(flNorm, "S2C_GetStoryPoint"), 1)
local clampedNorm = simClientClampStoryPoint(true, ch1Norm and ch1Norm.pass_count or 0, ptNorm)
check(ch1Norm and ch1Norm.is_pass == true and ch1Norm.pass_count == 3 and ptNorm == 6 and clampedNorm == 6,
    "10.1b: Normal (is_skip=false) pasca SetRoleCamp -> Ch.1 pass_count=3, is_pass=true, story_point=6 (tidak di-clamp client)",
    string.format("pass=%s cnt=%s pt=%s clamp=%s", tostring(ch1Norm and ch1Norm.is_pass), tostring(ch1Norm and ch1Norm.pass_count), tostring(ptNorm), tostring(clampedNorm)))

-- 2) Prestige Server (SEA-16, slot 4, is_new_guide=true, is_skip=true) pasca skip tutorial
G_OfflineDB:setSelectedSlot(16, 4)
send("C2S_Login", {token = ODB.makeLoginToken(16, 4), sid = 16})
send("C2S_Create", {name = "", type = 5, is_skip = false})
send("C2S_Flush", {})
send("C2S_SetRoleCamp", {camp = 2, is_skip = true, name = "PrestigeMap"})
local flPres = send("C2S_Flush", {})
local ch1Pres = findChapter(find(flPres, "S2C_GetChapterList"), 1, "chapters")
local ptPres = findStoryPoint(find(flPres, "S2C_GetStoryPoint"), 1)
local clampedPres = simClientClampStoryPoint(true, ch1Pres and ch1Pres.pass_count or 0, ptPres)
check(ch1Pres and ch1Pres.is_pass == true and ch1Pres.pass_count == 3 and ptPres == 6 and clampedPres == 6,
    "10.2: Prestige (is_skip=true) pasca skip tutorial -> Ch.1 pass_count=3, is_pass=true, story_point=6 (tidak di-clamp ke 0)",
    string.format("pass=%s cnt=%s pt=%s clamp=%s", tostring(ch1Pres and ch1Pres.is_pass), tostring(ch1Pres and ch1Pres.pass_count), tostring(ptPres), tostring(clampedPres)))

-- 3) DEV Server (DEV-31, slot 1 - MAX_ACCOUNTS_DEV=1, is_new_guide=false):
--    a) Auto-heal akun DEV-31 yang sudah ada sebelumnya (dibuat via OfflineDB:createAccount di atas) saat Flush
G_OfflineDB:setSelectedSlot(31, 1)
send("C2S_Login", {token = ODB.makeLoginToken(31, 1), sid = 31})
local flDevExist = send("C2S_Flush", {})
local ch1DevExist = findChapter(find(flDevExist, "S2C_GetChapterList"), 1, "chapters")
local ptDevExist = findStoryPoint(find(flDevExist, "S2C_GetStoryPoint"), 1)
local clampedDevExist = simClientClampStoryPoint(false, ch1DevExist and ch1DevExist.pass_count or 0, ptDevExist)
check(ch1DevExist and ch1DevExist.is_pass == true and ch1DevExist.pass_count == 4 and ptDevExist == 13 and clampedDevExist == 13,
    "10.3a: DEV-31 save lama -> Flush auto-heal Ch.1 pass_count=4, is_pass=true, story_point=13 (tidak di-clamp)",
    string.format("pass=%s cnt=%s pt=%s clamp=%s", tostring(ch1DevExist and ch1DevExist.is_pass), tostring(ch1DevExist and ch1DevExist.pass_count), tostring(ptDevExist), tostring(clampedDevExist)))

--    b) Akun baru DEV-31 via C2S_Create + C2S_Flush
local devSrv = G_OfflineDB:getServerData(31)
if devSrv and devSrv.accounts then devSrv.accounts["1"] = nil end
G_OfflineDB:clearCurrentSession()
G_OfflineDB:setSelectedSlot(31, 1)
send("C2S_Login", {token = ODB.makeLoginToken(31, 1), sid = 31})
send("C2S_Create", {name = "DevMap", type = 1})
local flDev = send("C2S_Flush", {})
local ch1Dev = findChapter(find(flDev, "S2C_GetChapterList"), 1, "chapters")
local ptDev = findStoryPoint(find(flDev, "S2C_GetStoryPoint"), 1)
local clampedDev = simClientClampStoryPoint(false, ch1Dev and ch1Dev.pass_count or 0, ptDev)
check(ch1Dev and ch1Dev.is_pass == true and ch1Dev.pass_count == 4 and ptDev == 13 and clampedDev == 13,
    "10.3b: DEV-31 baru (is_new_guide=false) -> C2S_Create + Flush: Ch.1 pass_count=4 (100101..100104), is_pass=true, story_point=13",
    string.format("pass=%s cnt=%s pt=%s clamp=%s", tostring(ch1Dev and ch1Dev.is_pass), tostring(ch1Dev and ch1Dev.pass_count), tostring(ptDev), tostring(clampedDev)))

-- 4) Auto-Heal Save Lama: akun sudah clear 42/42 (20101|20102) tapi Ch.1 macet di story_point=1, hanya 100105 selesai
G_OfflineDB:setSelectedSlot(1, 6)
send("C2S_Login", {token = ODB.makeLoginToken(1, 6), sid = 1})
local oldAcc = G_OfflineDB:getCurrentAccount()
oldAcc.modules.chapters["1"] = {entered = true, story_point = 1, boxes = {}}
oldAcc.modules.stages = {
    ["100105"] = {star = 3, count = 1, day = 1, finished = true, box = false, reset = 0},
}
for sid = 201101, 201107 do
    oldAcc.modules.stages[tostring(sid)] = {star = 3, count = 1, day = 1, finished = true, box = false, reset = 0}
end
for sid = 201201, 201207 do
    oldAcc.modules.stages[tostring(sid)] = {star = 3, count = 1, day = 1, finished = true, box = false, reset = 0}
end
local flHeal = send("C2S_Flush", {})
local chListHeal = find(flHeal, "S2C_GetChapterList")
local ch1Heal = findChapter(chListHeal, 1, "chapters")
local br20101 = findChapter(chListHeal, 20101, "region_chapters")
local br20102 = findChapter(chListHeal, 20102, "region_chapters")
local ptHeal = findStoryPoint(find(flHeal, "S2C_GetStoryPoint"), 1)
local clampedHeal = simClientClampStoryPoint(true, ch1Heal and ch1Heal.pass_count or 0, ptHeal)
check(ch1Heal and ch1Heal.is_pass == true and ch1Heal.pass_count == 3 and ptHeal == 6 and clampedHeal == 6,
    "10.4a: Auto-heal save lama 42/42 menyembuhkan Chapter 1 menjadi pass_count=3, is_pass=true, story_point=6",
    string.format("pass=%s cnt=%s pt=%s clamp=%s", tostring(ch1Heal and ch1Heal.is_pass), tostring(ch1Heal and ch1Heal.pass_count), tostring(ptHeal), tostring(clampedHeal)))
check(br20101 and br20101.is_pass == true and br20101.total_star == 21
      and br20102 and br20102.is_pass == true and br20102.total_star == 21,
    "10.4b: Save lama 42/42 melaporkan 20101 & 20102 is_pass=true dengan 21+21=42 bintang",
    string.format("20101=%s/%s 20102=%s/%s", tostring(br20101 and br20101.is_pass), tostring(br20101 and br20101.total_star),
        tostring(br20102 and br20102.is_pass), tostring(br20102 and br20102.total_star)))

-- Juga uji live auto-heal pada C2S_ExecuteStage tanpa perlu relog
oldAcc.modules.chapters["1"] = {entered = true, story_point = 1, boxes = {}}
oldAcc.modules.stages["100106"] = nil
oldAcc.modules.stages["100107"] = nil
oldAcc.modules.stages["201207"] = nil
oldAcc.role.power = 200000
Inv.add(oldAcc, nil, Inv.TYPE_RESOURCE, Inv.RES_VIT, 100)
local liveWinMsgs = send("C2S_ExecuteStage", {stage_id = 201207})
local liveChList = find(liveWinMsgs, "S2C_GetChapterList")
local liveSp = find(liveWinMsgs, "S2C_GetStoryPoint")
local liveCh1 = findChapter(liveChList, 1, "chapters")
local live20102 = findChapter(liveChList, 20102, "region_chapters")
check(liveCh1 and liveCh1.is_pass == true and liveCh1.pass_count == 3
      and findStoryPoint(liveSp, 1) == 6 and live20102 and live20102.is_pass == true,
    "10.4c: Menang stage terakhir 201207 langsung live-push S2C_GetChapterList & S2C_GetStoryPoint (tanpa relog)")

-- 5) Unit Test WorldChapterIcon:_showCloudDisappear (fallback sinkron saat _spine == nil + idempoten saat _spine ada)
local origPreUIH = package.preload["yoka.utils.UIHelper"]
local origPreSpine = package.preload["yoka.node.SpineNode"]
local origPreDrop = package.preload["app.utils.data.DropRewardHelper"]
local origPreView = package.preload["app.ui.ViewBase"]
local origPreChH = package.preload["app.data.chapter.ChapterDataHelper"]
local origParamId = rawget(_G, "G_ParameterIDConst")
local origStorage = rawget(_G, "G_StorageManager")
local origSig = rawget(_G, "G_SignalManager")
local origCCSeq, origCCDelay, origCCCall = cc.Sequence, cc.DelayTime, cc.CallFunc

package.preload["yoka.utils.UIHelper"] = function() return {} end
package.preload["yoka.node.SpineNode"] = function() return {} end
package.preload["app.utils.data.DropRewardHelper"] = function() return {} end
package.preload["app.ui.ViewBase"] = function() return class("ViewBase") end
package.preload["app.data.chapter.ChapterDataHelper"] = function() return {isWorldChapterFinish = function() return false end} end
_G.G_ParameterIDConst = {STAGE_DROP_SHOW1 = 1}
local savedCloudStore = {}
_G.G_StorageManager = {
    loadUser = function() return savedCloudStore end,
    saveWithUser = function(_, _, tbl) savedCloudStore = tbl end,
}
local cloudDisappearSignals = 0
_G.G_SignalManager = {
    dispatch = function(_, sig)
        if sig == SignalConst.EVENT_CHAPTER_CLOUD_DISPEAR then
            cloudDisappearSignals = cloudDisappearSignals + 1
        end
    end,
}
local scheduledCloudFn = nil
cc.DelayTime = {create = function(_, d) return {delay = d} end}
cc.CallFunc = {create = function(_, fn) return {fn = fn} end}
cc.Sequence = {create = function(_, a, b) return {a = a, b = b} end}

package.loaded["app.scene.view.chapter.WorldChapterIcon"] = nil
local WorldChapterIcon = require("app.scene.view.chapter.WorldChapterIcon")

local function makeCloudMockIcon(spineObj)
    local cloudVisible = true
    local name1Visible, name2Visible = false, false
    local resetSwordCalls = 0
    local playedCb = nil
    local nodeCloud = {
        isVisible = function() return cloudVisible end,
        setVisible = function(_, v) cloudVisible = v end,
        stopAllActions = function() end,
        runAction = function(_, seq) scheduledCloudFn = seq and seq.b and seq.b.fn end,
    }
    local inst = setmetatable({
        _branchData = {id = 10002},
        _nodeCloud = nodeCloud,
        _imgName1 = {setVisible = function(_, v) name1Visible = v end},
        _imgName2 = {setVisible = function(_, v) name2Visible = v end},
        _resetSword = function() resetSwordCalls = resetSwordCalls + 1 end,
        _cloudList = {{
            _spine = spineObj,
            playAnimationOnceWithCallback = function(_, anim, cb)
                if anim == "open" then playedCb = cb end
            end,
        }},
    }, {__index = WorldChapterIcon})
    return inst, function() return cloudVisible, name1Visible, name2Visible, resetSwordCalls, playedCb end
end

-- 5a: _spine == nil -> langsung sembunyikan awan secara sinkron & kirim EVENT_CHAPTER_CLOUD_DISPEAR
cloudDisappearSignals = 0
local iconNil, getNilState = makeCloudMockIcon(nil)
iconNil:_showCloudDisappear()
local visNil, n1Nil, n2Nil, swNil = getNilState()
check(visNil == false and n1Nil == true and n2Nil == true and swNil == 1 and cloudDisappearSignals == 1,
    "10.5a: WorldChapterIcon:_showCloudDisappear langsung membuka awan secara sinkron jika _spine == nil",
    string.format("vis=%s sig=%d", tostring(visNil), cloudDisappearSignals))

-- 5b: _spine ada -> putar animasi open + safety timeout 1.2s & guard idempoten (tidak dobel dispatch)
cloudDisappearSignals = 0
scheduledCloudFn = nil
local iconOk, getOkState = makeCloudMockIcon({})
iconOk:_showCloudDisappear()
local visDuring, _, _, _, openCb = getOkState()
check(visDuring == true and type(openCb) == "function" and type(scheduledCloudFn) == "function",
    "10.5b: WorldChapterIcon:_showCloudDisappear memutar animasi 'open' & memasang safety timeout saat _spine siap")
openCb()
scheduledCloudFn() -- simulasi timeout terpanggil setelah callback selesai -> harus no-op (idempoten)
local visAfter, n1After, n2After, swAfter = getOkState()
check(visAfter == false and n1After == true and n2After == true and swAfter == 1 and cloudDisappearSignals == 1,
    "10.5c: Guard idempoten mencegah hideNodeCloud / EVENT_CHAPTER_CLOUD_DISPEAR terpanggil 2x",
    string.format("vis=%s sw=%d sig=%d", tostring(visAfter), swAfter, cloudDisappearSignals))

-- Pulihkan stub
package.preload["yoka.utils.UIHelper"] = origPreUIH
package.preload["yoka.node.SpineNode"] = origPreSpine
package.preload["app.utils.data.DropRewardHelper"] = origPreDrop
package.preload["app.ui.ViewBase"] = origPreView
package.preload["app.data.chapter.ChapterDataHelper"] = origPreChH
_G.G_ParameterIDConst = origParamId
_G.G_StorageManager = origStorage
_G.G_SignalManager = origSig
cc.Sequence, cc.DelayTime, cc.CallFunc = origCCSeq, origCCDelay, origCCCall
end)()

-- =============================================================================
-- PLAN FIX 11: Item Log (HandBook) — Galeri Jenderal, Galeri Divine,
--              Galeri Ilustrasi, Galeri Jenderal Emas, Demo Skill, & Resonansi Jimat
-- =============================================================================
;(function()
print("\n--- PLAN FIX 11: Item Log (HandBook) ---")
local Inv = require("app.offline.OfflineInventory")
local IC = require("app.offline.handlers.ItemAndCollectionHandler")
local HeroCfg = require("app.config.hero")

local function hasResPhoto(msg, rtype, rid)
    for _, item in ipairs((msg and msg.res_photo) or {}) do
        if item.res_type == rtype and item.res_id == rid then
            return true
        end
    end
    return false
end

local function hasInt(list, val)
    for _, v in ipairs(list or {}) do
        if v == val then return true end
    end
    return false
end

-- Login akun baru di SEA-1 (Normal) dan pilih faksi agar punya hero awal + Chapter 1 selesai
send("C2S_Login", {token = "offline:1:11"})
send("C2S_Create", {name = "HandBookTester", type = 1})
send("C2S_Login", {token = "offline:1:11"})
send("C2S_SetRoleCamp", {camp = 1, is_skip = true})
local fl11 = send("C2S_Flush", {})
local acc11 = G_OfflineDB:getCurrentAccount()

-- 1) Galeri Jenderal: C2S_Flush push S2C_GetResPhoto & S2C_GetActiveHeroPhoto + urutan benar
local idxResPhoto, idxActHeroPhoto = 0, 0
for i, m in ipairs(fl11) do
    if m.id == MessageIDConst.ID_S2C_GetResPhoto then idxResPhoto = i end
    if m.id == MessageIDConst.ID_S2C_GetActiveHeroPhoto then idxActHeroPhoto = i end
end
local resPhotoInit = find(fl11, "S2C_GetResPhoto")
local actPhotoInit = find(fl11, "S2C_GetActiveHeroPhoto")
check(resPhotoInit and resPhotoInit.ret == 1 and hasResPhoto(resPhotoInit, 1, 7001) and hasResPhoto(resPhotoInit, 1, 2402),
    "11.1a: C2S_Flush push S2C_GetResPhoto memuat hero awal akun (7001 & 2402)",
    string.format("ret=%s count=%d", tostring(resPhotoInit and resPhotoInit.ret), #(resPhotoInit and resPhotoInit.res_photo or {})))
check(actPhotoInit ~= nil and idxResPhoto > 0 and idxActHeroPhoto > idxResPhoto,
    "11.1b: S2C_GetActiveHeroPhoto di-push saat C2S_Flush SETELAH S2C_GetResPhoto",
    string.format("idxRes=%d idxAct=%d", idxResPhoto, idxActHeroPhoto))

-- Tambah hero baru (Maitreya 2501 / Orange +8% ATK) lewat OfflineInventory.add + flush -> live push S2C_GetResPhoto
local maitreyaId = 2501
local liveRouter = {
    sent = {},
    push = function(self, mid, msg)
        table.insert(self.sent, {id = mid, msg = msg})
        local name = nil
        for k, v in pairs(MessageIDConst) do
            if v == mid and string.sub(k, 1, 7) == "ID_S2C_" then
                name = string.sub(k, 4)
                break
            end
        end
        if name then
            table.insert(ALL_S2C, {name = name, msg = msg})
        end
    end,
}
local opHero = Inv.newOp(acc11)
Inv.add(acc11, opHero, Inv.TYPE_HERO, maitreyaId, 1)
Inv.flush(liveRouter, opHero)
local livePhotoPush = nil
for _, m in ipairs(liveRouter.sent) do
    if m.id == MessageIDConst.ID_S2C_GetResPhoto then livePhotoPush = m.msg end
end
check(livePhotoPush and hasResPhoto(livePhotoPush, 1, maitreyaId),
    "11.1c: OfflineInventory.flush langsung live-push S2C_GetResPhoto saat memperoleh hero baru (tanpa relog)")

-- Aktivasi 1x Galeri Jenderal (32801): CP naik, S2C_GetUser & S2C_GetActiveHeroPhoto di-push sebelum S2C_ActiveHeroPhoto
local cpBefore = acc11.role.power
local actMsgs = send("C2S_ActiveHeroPhoto", {id = maitreyaId})
local idxUser, idxGetAct, idxReplyAct = 0, 0, 0
for i, m in ipairs(actMsgs) do
    if m.id == MessageIDConst.ID_S2C_GetUser then idxUser = i end
    if m.id == MessageIDConst.ID_S2C_GetActiveHeroPhoto then idxGetAct = i end
    if m.id == MessageIDConst.ID_S2C_ActiveHeroPhoto then idxReplyAct = i end
end
local actReply = find(actMsgs, "S2C_ActiveHeroPhoto")
local actListPush = find(actMsgs, "S2C_GetActiveHeroPhoto")
local cpAfter = acc11.role.power
check(actReply and actReply.ret == 1 and actReply.id == maitreyaId and cpAfter > cpBefore,
    "11.1d: C2S_ActiveHeroPhoto (32801) berhasil aktivasi 1x & menaikkan CP akun",
    string.format("cp %d -> %d", cpBefore, cpAfter))
check(idxUser > 0 and idxGetAct > 0 and idxReplyAct > 0 and idxUser < idxReplyAct and idxGetAct < idxReplyAct
      and hasInt(actListPush and actListPush.hero_photo, maitreyaId),
    "11.1e: Urutan paket C2S_ActiveHeroPhoto benar (S2C_GetUser & S2C_GetActiveHeroPhoto sebelum S2C_ActiveHeroPhoto)",
    string.format("user=%d getAct=%d reply=%d", idxUser, idxGetAct, idxReplyAct))

-- Aktivasi kedua untuk hero yang sama ditolak (hanya 1x!)
local actDup = find(send("C2S_ActiveHeroPhoto", {id = maitreyaId}), "S2C_ActiveHeroPhoto")
check(actDup and actDup.ret ~= 1 and acc11.role.power == cpAfter,
    "11.1f: Aktivasi kedua hero yang sama ditolak (RET_ERROR) dan CP tidak bertambah lagi")

-- Aktivasi hero yang belum pernah dimiliki ditolak
local actUnowned = find(send("C2S_ActiveHeroPhoto", {id = 7114}), "S2C_ActiveHeroPhoto")
check(actUnowned and actUnowned.ret ~= 1,
    "11.1g: Aktivasi hero yang belum pernah dimiliki (7114) ditolak (RET_ERROR)")

-- 2) Galeri Divine: Equipment baru via OfflineInventory.add + flush -> live push res_type=2 & persisten saat relog
local eqBaseId = 1401
local opEq = Inv.newOp(acc11)
Inv.add(acc11, opEq, Inv.TYPE_EQUIPMENT, eqBaseId, 1)
liveRouter.sent = {}
Inv.flush(liveRouter, opEq)
local liveEqPush = nil
for _, m in ipairs(liveRouter.sent) do
    if m.id == MessageIDConst.ID_S2C_GetResPhoto then liveEqPush = m.msg end
end
check(liveEqPush and hasResPhoto(liveEqPush, 2, eqBaseId),
    "11.2a: Equipment baru langsung live-push S2C_GetResPhoto (res_type=2) untuk Galeri Divine")
local resPhotoQuery = find(send("C2S_GetResPhoto", {}), "S2C_GetResPhoto")
check(resPhotoQuery and resPhotoQuery.ret == 1 and hasResPhoto(resPhotoQuery, 2, eqBaseId),
    "11.2b: C2S_GetResPhoto (30845) mengembalikan res_type=2 untuk Equipment yang sudah pernah dimiliki")

-- Resonansi Jimat (SkillBag 32806 / 32808) menambah & melepas CP + persisten
local opSb = Inv.newOp(acc11)
Inv.add(acc11, opSb, Inv.TYPE_SILKBAG, 1101, 1)
Inv.flush(liveRouter, opSb)
local sbUnitId = nil
for k, v in pairs(acc11.modules.collection.silkbags or {}) do
    if v.base_id == 1101 then sbUnitId = v.id; break end
end
local cpPreRes = acc11.role.power
local resAddMsgs = send("C2S_SkillBagResonance", {ids = {sbUnitId}})
local resAddReply = find(resAddMsgs, "S2C_SkillBagResonance")
local cpPostRes = acc11.role.power
check(resAddReply and resAddReply.ret == 1 and cpPostRes > cpPreRes,
    "11.2c: C2S_SkillBagResonance (32806) mengaktifkan resonansi Jimat & menaikkan CP",
    string.format("cp %d -> %d", cpPreRes, cpPostRes))
local flRes = send("C2S_Flush", {})
local allResPush = find(flRes, "S2C_AllSkillBagResonanceInfo")
check(allResPush and #(allResPush.resonances or {}) >= 1,
    "11.2d: S2C_AllSkillBagResonanceInfo di-push saat relog (C2S_Flush)")
local resRemReply = find(send("C2S_RemoveSkillBagResonance", {skill_bag_id = 1101}), "S2C_RemoveSkillBagResonance")
check(resRemReply and resRemReply.ret == 1 and acc11.role.power == cpPreRes,
    "11.2e: C2S_RemoveSkillBagResonance (32808) melepas resonansi & mengembalikan CP")

-- 3) Galeri Ilustrasi (30778 / 30776 / 32840)
local picInit = find(send("C2S_GetPicturePhoto", {}), "S2C_GetPicturePhoto")
check(picInit and picInit.ret == 1 and hasInt(picInit.resource_list, 1) and hasInt(picInit.resource_list, 102),
    "11.3a: C2S_GetPicturePhoto (30778) membalas RET_OK + CG Bab 1 (1, 102) sehingga Galeri Ilustrasi bisa terbuka",
    string.format("ret=%s res=%d act=%d", tostring(picInit and picInit.ret), #(picInit and picInit.resource_list or {}), #(picInit and picInit.activity_list or {})))
local picAct = find(send("C2S_ActivePicturePhoto", {id = 1}), "S2C_ActivePicturePhoto")
local picAfter = find(send("C2S_GetPicturePhoto", {}), "S2C_GetPicturePhoto")
check(picAct and picAct.ret == 1 and picAct.id == 1 and hasInt(picAfter and picAfter.activity_list, 1),
    "11.3b: C2S_ActivePicturePhoto (30776) menandai CG sudah dilihat & tersimpan di activity_list")
local favVid = find(send("C2S_HeroFavorVideoPicture", {picture_id = 15081}), "S2C_HeroFavorVideoPicture")
local picFav = find(send("C2S_GetPicturePhoto", {}), "S2C_GetPicturePhoto")
local flFav = send("C2S_Flush", {})
local favInfo = find(flFav, "S2C_GetFavorVideoPictureInfo")
check(favVid and favVid.ret == 1 and hasInt(picFav and picFav.resource_list, 15081) and hasInt(favInfo and favInfo.picture_id, 15081),
    "11.3c: C2S_HeroFavorVideoPicture (32840) menyimpan CG Favor & di-push lewat S2C_GetFavorVideoPictureInfo")

-- 4) Galeri Jenderal Emas (C2S_GetActHero = 32803) konsisten di Server Normal (SEA-1), Prestise (SEA-16), & Dev (DEV-31)
local function checkAll15GoldHeroes(baseIds)
    local demonCnt, allCampCnt, subCnt = 0, 0, 0
    for id = 7101, 7115 do
        if not hasInt(baseIds, id) then return false, demonCnt, allCampCnt, subCnt end
        local cfg = HeroCfg.get(id)
        if cfg.country == 6 then
            demonCnt = demonCnt + 1
        elseif cfg.country == 5 and cfg.hero_type == 1 then
            subCnt = subCnt + 1
        elseif cfg.country == 5 and cfg.hero_type == 0 then
            allCampCnt = allCampCnt + 1
        end
    end
    return (demonCnt == 3 and allCampCnt == 10 and subCnt == 2), demonCnt, allCampCnt, subCnt
end

local actNormal = find(send("C2S_GetActHero", {}), "S2C_GetActHero")
local okN, dN, aN, sN = checkAll15GoldHeroes(actNormal and actNormal.base_ids)
check(okN,
    "11.4a: Server Normal (SEA-1) C2S_GetActHero memuat 15 Jenderal Emas (3 Dewa Iblis, 10 Semua Fraksi, 2 Substitusi)",
    string.format("demon=%d all=%d sub=%d", dN, aN, sN))

-- Server Prestise (SEA-16)
send("C2S_Login", {token = "offline:16:11"})
send("C2S_Create", {name = "PrestigeHB", type = 2})
send("C2S_Login", {token = "offline:16:11"})
send("C2S_SetRoleCamp", {camp = 2, is_skip = true})
send("C2S_Flush", {})
local actPrestige = find(send("C2S_GetActHero", {}), "S2C_GetActHero")
local okP, dP, aP, sP = checkAll15GoldHeroes(actPrestige and actPrestige.base_ids)
check(okP,
    "11.4b: Server Prestise (SEA-16) C2S_GetActHero konsisten 15 Jenderal Emas (tanpa layar kosong)",
    string.format("demon=%d all=%d sub=%d", dP, aP, sP))

-- Server Dev (DEV-31)
send("C2S_Login", {token = "offline:31:11"})
send("C2S_Create", {name = "DevHB", type = 3})
send("C2S_Login", {token = "offline:31:11"})
send("C2S_Flush", {})
local actDev = find(send("C2S_GetActHero", {}), "S2C_GetActHero")
local okD, dD, aD, sD = checkAll15GoldHeroes(actDev and actDev.base_ids)
check(okD,
    "11.4c: Server Dev (DEV-31) C2S_GetActHero konsisten 15 Jenderal Emas",
    string.format("demon=%d all=%d sub=%d", dD, aD, sD))

-- 5) Demo Skill Hero (C2S_HeroSkillAct = 30847) + Ambil Battle Report
local skillAct = find(send("C2S_HeroSkillAct", {hero_act_id = 1401}), "S2C_HeroSkillAct")
local repReply = skillAct and find(send("C2S_GetNormalBattleReport", {report_id = skillAct.battle_report_id}), "S2C_GetNormalBattleReport")
check(skillAct and skillAct.ret == 1 and skillAct.her_act_id == 1401 and skillAct.is_win == true
      and (tonumber(skillAct.battle_report_id) or 0) > 0 and repReply and repReply.ret == 1,
    "11.5a: C2S_HeroSkillAct (30847) menghasilkan demo skill & battle report valid")

-- 6) Unit Test patch defensif HandBookHeroData:_s2cActiveHeroPhoto (cegah double-count _recvNum)
local origNet = rawget(_G, "G_NetworkManager")
local origSigHB = rawget(_G, "G_SignalManager")
local origPreHDH = package.preload["app.utils.data.HeroDataHelper"]
local origPreBD = package.preload["app.data.BaseData"]
local origPreHBC = package.preload["app.const.HandBookConst"]
local origPreTCH = package.preload["app.utils.TypeConvertHelper"]
local origLoadedHBC = package.loaded["app.const.HandBookConst"]
local origLoadedTCH = package.loaded["app.utils.TypeConvertHelper"]
_G.G_NetworkManager = {beginCache = function() end, add = function() end, endCache = function() end, removeCache = function() end}
local hbActiveSignals = 0
_G.G_SignalManager = {
    removeCache = function() end,
    dispatch = function(_, sig)
        if sig == SignalConst.EVENT_HANDBOOK_HERO_ACTIVE then hbActiveSignals = hbActiveSignals + 1 end
    end,
}
package.loaded["app.const.HandBookConst"] = nil
package.loaded["app.utils.TypeConvertHelper"] = nil
package.preload["app.const.HandBookConst"] = function()
    return {TYPES = {HERO = 1, EQUIP = 2, RUNE = 11, PET_EQUIP = 23, WIZARD_EQUIPMENT = 26, MOUNT_ALCHEMY = 28}}
end
package.preload["app.utils.TypeConvertHelper"] = function() return {} end
package.preload["app.utils.data.HeroDataHelper"] = function()
    return {isHeroJin = function(hid) return hid >= 7101 and hid <= 7115 end}
end
package.preload["app.data.BaseData"] = function() return class("BaseData") end
package.loaded["app.data.HandBookHeroData"] = nil
local HandBookHeroData = require("app.data.HandBookHeroData")
local hbData = HandBookHeroData.new()
hbData:_s2cGetResPhoto(0, {ret = 1, res_photo = {{res_type = 1, res_id = 2501, res_lv = 1}, {res_type = 1, res_id = 7105, res_lv = 1}}})
-- Simulasikan urutan push server: S2C_GetActiveHeroPhoto lalu S2C_ActiveHeroPhoto
hbData:_s2cGetActiveHeroPhoto(0, {hero_photo = {2501}})
hbData:_s2cActiveHeroPhoto(0, {ret = 1, id = 2501})
-- Aktivasi Jenderal Emas tanpa S2C_GetActiveHeroPhoto terlebih dulu tetap menambah _attrDataJinMap
hbData:_s2cActiveHeroPhoto(0, {ret = 1, id = 7105})
local recvCnt = hbData:getRecvAndMaxNum()
local normAttrs = hbData:getTotalAttrs()
local jinAttrs = hbData:getTotalJinAttrs()
local mCfg = HeroCfg.get(2501)
local jCfg = HeroCfg.get(7105)
check(recvCnt == 1 and normAttrs[mCfg.attr_type] == mCfg.attr_value
      and jinAttrs[jCfg.attr_type] == jCfg.attr_value and jinAttrs[jCfg.attr_type2] == jCfg.attr_value2
      and hbActiveSignals == 2,
    "11.6a: HandBookHeroData:_s2cActiveHeroPhoto tidak double-count _recvNum & menyinkronkan atribut Biasa/Emas",
    string.format("recv=%d normAttr=%s jin1=%s jin2=%s sig=%d", recvCnt, tostring(normAttrs[mCfg.attr_type]),
        tostring(jinAttrs[jCfg.attr_type]), tostring(jinAttrs[jCfg.attr_type2]), hbActiveSignals))
-- Pulihkan stub
_G.G_NetworkManager = origNet
_G.G_SignalManager = origSigHB
package.preload["app.utils.data.HeroDataHelper"] = origPreHDH
package.preload["app.data.BaseData"] = origPreBD
package.preload["app.const.HandBookConst"] = origPreHBC
package.preload["app.utils.TypeConvertHelper"] = origPreTCH
package.loaded["app.const.HandBookConst"] = origLoadedHBC
package.loaded["app.utils.TypeConvertHelper"] = origLoadedTCH
end)()

-- =============================================================================
-- PLAN FIX 12: Duplikat Hero Gacha/Hadiah -> Fragmen, Auto-Recycle Hero Biru,
--              Auto-Migrasi Save Lama, & Fix Tab Dewa dan Iblis + Semua Fraksi
-- =============================================================================
;(function()
section("Plan Fix 12: Duplikat Hero -> Fragmen, Auto-Recycle Biru, Migrasi Save Lama, & Tab Jenderal Emas")

local Inv = require("app.offline.OfflineInventory")
local GH = require("app.offline.handlers.GachaHandler")
local IC = require("app.offline.handlers.ItemAndCollectionHandler")
local HeroCfg = require("app.config.hero")

local function countHeroByBase(acc, baseId)
    local cnt = 0
    for _, h in pairs((acc.modules and acc.modules.heroes and acc.modules.heroes.list) or {}) do
        if tonumber(h.base_id) == baseId then
            cnt = cnt + 1
        end
    end
    return cnt
end

local function hasDuplicateHero(acc)
    local seen = {}
    for _, h in pairs((acc.modules and acc.modules.heroes and acc.modules.heroes.list) or {}) do
        local bid = tonumber(h.base_id) or 0
        if bid > 0 then
            if seen[bid] then return true, bid end
            seen[bid] = true
        end
    end
    return false, nil
end

local function hasInt(list, val)
    for _, v in ipairs(list or {}) do
        if v == val then return true end
    end
    return false
end

-- Buat akun baru di SEA-1 slot 12 (skip tutorial agar bebas uji semua gacha & sintesis)
G_OfflineDB:setSelectedSlot(1, 12)
send("C2S_Login", {token = ODB.makeLoginToken(1, 12), sid = 1})
send("C2S_Create", {name = "Plan12Hero", type = 1, is_skip = true})
send("C2S_SetRoleCamp", {camp = 1, is_skip = true, name = "Plan12Hero"})
local fl12 = send("C2S_Flush", {})
local acc12 = G_OfflineDB:getCurrentAccount()

-- 1) Duplikat Hero -> Fragmen (OfflineInventory.add) untuk semua 5 rarity
local op12 = Inv.newOp(acc12)
Inv.add(acc12, op12, Inv.TYPE_HERO, 2401, 1) -- Xiao Kongkong (Ungu, frag 12401, x40)
check(countHeroByBase(acc12, 2401) == 1 and Inv.getFragment(acc12, 12401) == 0,
    "12.1a: Tambah 2401 pertama kali -> 1 unit hero & 0 fragmen 12401")
Inv.add(acc12, op12, Inv.TYPE_HERO, 2401, 2) -- 2 kopi duplikat sekaligus
check(countHeroByBase(acc12, 2401) == 1 and Inv.getFragment(acc12, 12401) == 80,
    "12.1b: Tambah 2401 ke-2 & ke-3 -> tetap 1 unit hero & fragmen 12401 = 80 (2x40)",
    string.format("cnt=%d frag=%d", countHeroByBase(acc12, 2401), Inv.getFragment(acc12, 12401)))

local rarityCases = {
    {name = "Biru",   base = 1301, frag = 11301, per = 10},
    {name = "Ungu",   base = 2401, frag = 12401, per = 40},
    {name = "Oranye", base = 1508, frag = 11508, per = 80},
    {name = "Merah",  base = 1602, frag = 11602, per = 120},
    {name = "Emas",   base = 7105, frag = 17105, per = 160},
}
local allRaritiesOk, badRarity = true, nil
for _, tc in ipairs(rarityCases) do
    local finfo = Inv.heroFragmentInfo(tc.base)
    if finfo.fragment_id ~= tc.frag or finfo.fragment_num ~= tc.per then
        allRaritiesOk, badRarity = false, tc.name .. "_cfg"
        break
    end
    if countHeroByBase(acc12, tc.base) == 0 then
        Inv.add(acc12, nil, Inv.TYPE_HERO, tc.base, 1)
    end
    local fBefore = Inv.getFragment(acc12, tc.frag)
    Inv.add(acc12, nil, Inv.TYPE_HERO, tc.base, 1)
    if countHeroByBase(acc12, tc.base) ~= 1 or Inv.getFragment(acc12, tc.frag) ~= fBefore + tc.per then
        allRaritiesOk, badRarity = false, tc.name .. "_add"
        break
    end
end
check(allRaritiesOk,
    "12.1c: Konversi duplikat -> fragmen akurat di seluruh 5 rarity (Biru+10, Ungu+40, Oranye+80, Merah+120, Emas+160)",
    badRarity)

-- 2) Duplikat dalam 1 tarikan 10x Gacha (C2S_RecruitGoldTen): awards tetap 10 TYPE_HERO, 0 duplikat di heroes.list, fragmen tepat
GH.setSeed(20261128)
Inv.add(acc12, nil, Inv.TYPE_ITEM, 7, 100)
local totalDupsVerified, pullAwardsOk, fragMathOk = 0, true, true
for round = 1, 5 do
    local ownedSnap = {}
    for _, h in pairs(acc12.modules.heroes.list) do ownedSnap[tonumber(h.base_id)] = true end
    local fragSnap = {}
    for k, v in pairs(acc12.modules.fragments or {}) do fragSnap[tonumber(k)] = tonumber(v) or 0 end

    local msgs10 = send("C2S_RecruitGoldTen", {recruit_type = 2, is_recycle = false})
    local rep10 = find(msgs10, "S2C_RecruitGoldTen")
    if not rep10 or rep10.ret ~= 1 or #(rep10.awards or {}) ~= 10 or rep10.recycle_state ~= 0 then
        pullAwardsOk = false
        break
    end
    local expFragDelta = {}
    for _, a in ipairs(rep10.awards) do
        if a.type ~= Inv.TYPE_HERO or a.size ~= 1 then pullAwardsOk = false end
        if ownedSnap[a.value] then
            local finfo = Inv.heroFragmentInfo(a.value)
            expFragDelta[finfo.fragment_id] = (expFragDelta[finfo.fragment_id] or 0) + finfo.fragment_num
            totalDupsVerified = totalDupsVerified + 1
        else
            ownedSnap[a.value] = true
        end
    end
    for fid, delta in pairs(expFragDelta) do
        if Inv.getFragment(acc12, fid) ~= (fragSnap[fid] or 0) + delta then
            fragMathOk = false
        end
    end
end
local hasDupGacha, dupBid = hasDuplicateHero(acc12)
check(pullAwardsOk and not hasDupGacha and fragMathOk and totalDupsVerified >= 5,
    "12.2a: 5x10-pull Gacha mengirim 10 TYPE_HERO/pull, 0 hero duplikat di heroes.list, & seluruh duplikat -> fragmen persis",
    string.format("awardsOk=%s dup=%s(%s) fragOk=%s dups=%d", tostring(pullAwardsOk), tostring(hasDupGacha), tostring(dupBid), tostring(fragMathOk), totalDupsVerified))

-- 3) Auto-Recycle Hero Biru (is_recycle = true): bitmask recycle_state = sum(2^(i-1)) & currency recycle bertambah, bukan hero/fragmen biru
local blueRecycleChecked, recycleBitOk, recycleCurrOk, blueNotAddedOk = false, true, true, true
for attempt = 1, 5 do
    local finfoBlue = Inv.heroFragmentInfo(1301) -- rtype=5, rval=28, rsize=1, fnum=10 -> +10 currency 28 per biru
    local recBefore = Inv.getAmount(acc12, finfoBlue.recycle_type, finfoBlue.recycle_value)
    local fragBefore = {}
    for k, v in pairs(acc12.modules.fragments or {}) do fragBefore[tonumber(k)] = tonumber(v) or 0 end
    local heroCntBefore = {}
    for _, h in pairs(acc12.modules.heroes.list) do heroCntBefore[tonumber(h.base_id)] = true end

    local recMsgs = send("C2S_RecruitGoldTen", {recruit_type = 2, is_recycle = true})
    local recRep = find(recMsgs, "S2C_RecruitGoldTen")
    local expectedMask, expectedRecycleGain, blueHits = 0, 0, 0
    for i, a in ipairs(recRep and recRep.awards or {}) do
        if GH.heroColor(a.value) == 3 then
            blueHits = blueHits + 1
            expectedMask = expectedMask + (2 ^ (i - 1))
            local fi = Inv.heroFragmentInfo(a.value)
            expectedRecycleGain = expectedRecycleGain + (fi.recycle_size * fi.fragment_num)
            if (not heroCntBefore[a.value] and countHeroByBase(acc12, a.value) > 0)
               or Inv.getFragment(acc12, fi.fragment_id) ~= (fragBefore[fi.fragment_id] or 0) then
                blueNotAddedOk = false
            end
        end
    end
    if blueHits > 0 then
        blueRecycleChecked = true
        if (recRep and recRep.recycle_state) ~= expectedMask then recycleBitOk = false end
        if Inv.getAmount(acc12, finfoBlue.recycle_type, finfoBlue.recycle_value) ~= recBefore + expectedRecycleGain then
            recycleCurrOk = false
        end
        break
    end
end
check(blueRecycleChecked and recycleBitOk and recycleCurrOk and blueNotAddedOk,
    "12.3a: C2S_RecruitGoldTen(is_recycle=true) mengurai hero Biru -> bitmask recycle_state 2^(i-1) + currency recycle tanpa menambah hero/fragmen biru",
    string.format("checked=%s bitOk=%s currOk=%s noBlue=%s", tostring(blueRecycleChecked), tostring(recycleBitOk), tostring(recycleCurrOk), tostring(blueNotAddedOk)))

-- 4) Auto-Migrasi Save Lama (OfflineInventory.deduplicateHeroes + auto-heal saat C2S_Flush)
G_OfflineDB:setSelectedSlot(1, 13)
send("C2S_Login", {token = ODB.makeLoginToken(1, 13), sid = 1})
send("C2S_Create", {name = "OldDupSave", type = 1, is_skip = true})
send("C2S_SetRoleCamp", {camp = 1, is_skip = true, name = "OldDupSave"})
local oldAcc = G_OfflineDB:getCurrentAccount()
-- Suntikkan 3 kopi 2401 (Lv.1, Lv.15 di formasi slot 3, Lv.5) + 2 kopi 1508 (Lv.1, Lv.20)
local k1 = Inv.createHero(oldAcc, 2401, nil); k1.level = 1
local k2 = Inv.createHero(oldAcc, 2401, nil); k2.level = 15
local k3 = Inv.createHero(oldAcc, 2401, nil); k3.level = 5
oldAcc.modules.formation.hero_ids[3] = k2.id
local c1 = Inv.createHero(oldAcc, 1508, nil); c1.level = 1
local c2 = Inv.createHero(oldAcc, 1508, nil); c2.level = 20
local f2401Before = Inv.getFragment(oldAcc, 12401)
local f1508Before = Inv.getFragment(oldAcc, 11508)
local removed1 = Inv.deduplicateHeroes(oldAcc)
local kept2401 = Inv.hasHeroBaseId(oldAcc, 2401)
local kept1508 = Inv.hasHeroBaseId(oldAcc, 1508)
check(removed1 == 3
      and countHeroByBase(oldAcc, 2401) == 1 and kept2401 and kept2401.id == k2.id and oldAcc.modules.formation.hero_ids[3] == k2.id
      and Inv.getFragment(oldAcc, 12401) == f2401Before + 80
      and countHeroByBase(oldAcc, 1508) == 1 and kept1508 and kept1508.id == c2.id
      and Inv.getFragment(oldAcc, 11508) == f1508Before + 80,
    "12.4a: deduplicateHeroes mempertahankan kopi terbaik (2401 Lv.15 di formasi & 1508 Lv.20) + konversi duplikat jadi fragmen (+80/+80)",
    string.format("rem=%d k2401=%s f2401=%d k1508=%s f1508=%d", removed1, tostring(kept2401 and kept2401.level), Inv.getFragment(oldAcc, 12401), tostring(kept1508 and kept1508.level), Inv.getFragment(oldAcc, 11508)))
local removed2 = Inv.deduplicateHeroes(oldAcc)
check(removed2 == 0 and Inv.getFragment(oldAcc, 12401) == f2401Before + 80 and Inv.getFragment(oldAcc, 11508) == f1508Before + 80,
    "12.4b: deduplicateHeroes idempoten (panggilan ke-2: removed=0, fragmen tidak bertambah ganda)")

-- Uji auto-migrasi otomatis lewat C2S_Flush
local extraDup = Inv.createHero(oldAcc, 1508, nil); extraDup.level = 2
local flMig = send("C2S_Flush", {})
local getHeroMig = find(flMig, "S2C_GetHero")
local seenFlush, dupInFlush = {}, false
for _, h in ipairs(getHeroMig and getHeroMig.heros or {}) do
    if seenFlush[h.base_id] then dupInFlush = true end
    seenFlush[h.base_id] = true
end
check(not dupInFlush and countHeroByBase(oldAcc, 1508) == 1 and Inv.getFragment(oldAcc, 11508) == f1508Before + 160,
    "12.4c: C2S_Flush otomatis memigrasi save lama sebelum push S2C_GetHero & S2C_GetFragment")

-- 5) Tas -> Jenderal (Dewa dan Iblis 3 hero & Semua Fraksi 12 hero), proteksi M.synthesize, & HeroData cache refresh
local actHeroFlush = find(fl12, "S2C_GetActHero")
local demonIds, allCampIds = {}, {}
for id = 7101, 7115 do
    if hasInt(actHeroFlush and actHeroFlush.base_ids, id) then
        local cfg = HeroCfg.get(id)
        if cfg and cfg.country == 6 then
            table.insert(demonIds, id)
        elseif cfg and cfg.country == 5 then
            table.insert(allCampIds, id)
        end
    end
end
check(actHeroFlush ~= nil and #demonIds == 3 and hasInt(demonIds, 7110) and hasInt(demonIds, 7112) and hasInt(demonIds, 7114)
      and #allCampIds == 12,
    "12.5a: C2S_Flush langsung push S2C_GetActHero berisi 3 Dewa & Iblis (7110,7112,7114) + 12 Semua Fraksi",
    string.format("demon=%d allCamp=%d", #demonIds, #allCampIds))

-- Proteksi M.synthesize untuk hero yang sudah dimiliki
G_OfflineDB:setSelectedSlot(1, 12)
send("C2S_Login", {token = ODB.makeLoginToken(1, 12), sid = 1})
Inv.add(acc12, nil, Inv.TYPE_FRAGMENT, 12401, 120)
local synOwned, synErr = IC.synthesize(acc12, Inv.newOp(acc12), 12401, 1)
check(synOwned == nil and synErr == "owned",
    "12.5b: ItemAndCollectionHandler.synthesize menolak sintesis fragmen untuk hero yang sudah dimiliki ('owned')",
    tostring(synErr))

-- Uji HeroData:_onEventGetActHeros() membatalkan cache PACKAGE_DATA saat S2C_GetActHero diterima
local HeroConst = require("app.const.HeroConst")
local origSigHD = rawget(_G, "G_SignalManager")
local origNetHD = rawget(_G, "G_NetworkManager")
local origPreBD12 = package.preload["app.data.BaseData"]
local origPreHU12 = package.preload["app.data.HeroUnitData"]
local origPreUDH12 = package.preload["app.utils.UserDataHelper"]
local origPreHDH12 = package.preload["app.utils.data.HeroDataHelper"]
local origPreSH12 = package.preload["app.utils.SchedulerHelper"]
local registeredSigs = {}
_G.G_SignalManager = {
    beginCache = function() end,
    endCache = function() end,
    removeCache = function() end,
    add = function(_, sig, cb) registeredSigs[sig] = cb end,
}
_G.G_NetworkManager = {beginCache = function() end, endCache = function() end, removeCache = function() end, add = function() end}
package.preload["app.data.BaseData"] = function() return class("BaseData") end
package.preload["app.data.HeroUnitData"] = function() return class("HeroUnitData") end
package.preload["app.utils.UserDataHelper"] = function() return {} end
package.preload["app.utils.data.HeroDataHelper"] = function() return {} end
package.preload["app.utils.SchedulerHelper"] = function() return {} end
package.loaded["app.data.HeroData"] = nil
local HeroData = require("app.data.HeroData")
local hdInst = HeroData.new()
hdInst:_updateCacheData(HeroConst.PACKAGE_DATA, {[0] = {}, [5] = {}, [6] = {}})
local dirtyBeforeSig = hdInst:_isCacheDataDirty(HeroConst.PACKAGE_DATA)
local actCb = registeredSigs[SignalConst.EVENT_GET_ACT_HEROS]
if actCb then actCb() end
local dirtyAfterSig = hdInst:_isCacheDataDirty(HeroConst.PACKAGE_DATA)
check(type(actCb) == "function" and dirtyBeforeSig == false and dirtyAfterSig == true,
    "12.5c: HeroData mendaftarkan listener EVENT_GET_ACT_HEROS dan membatalkan cache PACKAGE_DATA saat S2C_GetActHero tiba")
-- Pulihkan stub
_G.G_SignalManager = origSigHD
_G.G_NetworkManager = origNetHD
package.preload["app.data.BaseData"] = origPreBD12
package.preload["app.data.HeroUnitData"] = origPreHU12
package.preload["app.utils.UserDataHelper"] = origPreUDH12
package.preload["app.utils.data.HeroDataHelper"] = origPreHDH12
package.preload["app.utils.SchedulerHelper"] = origPreSH12
package.loaded["app.data.HeroData"] = nil
end)()

-- =============================================================================
-- PLAN FIX 13: Sistem Mail Harian Wajib (Min. 3 Mail/Hari + Overflow + Tips 202
--              + Klaim Saldo Voucher Top-Up $25) & Bansos Subsidi Perjalanan ke
--              Barat (ChaseHandler 41300..41306)
-- =============================================================================
;(function()
section("Plan Fix 13: Mail Harian Wajib ($25 + 50 Gacha + AFK + Acak) & Bansos ChaseHandler (41300..41306)")

local Inv = require("app.offline.OfflineInventory")
local Mail = require("app.offline.OfflineMail")
local MH = require("app.offline.handlers.MailAndAuctionHandler")
local CH = require("app.offline.handlers.ChaseHandler")
local ItemCfg = require("app.config.item")
local ResCfg = require("app.config.resource")

-- Tangkap G_Prompt:showTip untuk memverifikasi notifikasi saldo Dollar
local origPrompt13 = rawget(_G, "G_Prompt")
local tips13 = {}
_G.G_Prompt = {
    showTip = function(_, text)
        table.insert(tips13, tostring(text or ""))
    end,
}

-- 0) Registrasi 3 C2S ID Chase baru di OfflineRouter
check(G_OfflineRouter:hasHandler(MessageIDConst.ID_C2S_GetChaseResReward)
      and G_OfflineRouter:hasHandler(MessageIDConst.ID_C2S_BuyChasePrivilege)
      and G_OfflineRouter:hasHandler(MessageIDConst.ID_C2S_GetChaseFuncReward),
    "13.0: C2S 41300 (GetChaseResReward), 41302 (BuyChasePrivilege), & 41305 (GetChaseFuncReward) terdaftar di OfflineRouter")

-- Buat akun bersih di SEA-1 slot 14
G_OfflineDB:setSelectedSlot(1, 14)
send("C2S_Login", {token = ODB.makeLoginToken(1, 14), sid = 1})
send("C2S_Create", {name = "Plan13Tester", type = 1, is_skip = true})
send("C2S_SetRoleCamp", {camp = 1, is_skip = true, name = "Plan13Tester"})
local fl13 = send("C2S_Flush", {})
local acc13 = G_OfflineDB:getCurrentAccount()

-- 1) Verifikasi 3 Mail Harian Wajib di Hari 1
local mailsDay1 = Mail.list(acc13)
local mOverflow1, mVoucher1, mRandom1 = nil, nil, nil
for _, m in ipairs(mailsDay1) do
    if m.mid == Mail.MID_OVERFLOW then
        mOverflow1 = m
    elseif (tonumber(m.voucher_usd) or 0) > 0 then
        mVoucher1 = m
    elseif m.mid == Mail.MID_GM and #(m.awards or {}) == 4 then
        mRandom1 = m
    end
end

local function hasAward(awards, t, v, minSize)
    for _, a in ipairs(awards or {}) do
        if a.type == t and a.value == v and a.size >= (minSize or 1) then
            return true, a.size
        end
    end
    return false, 0
end

local ovOk = mOverflow1 ~= nil
    and hasAward(mOverflow1.awards, 5, 4, 120)
    and hasAward(mOverflow1.awards, 5, 5, 30)
    and hasAward(mOverflow1.awards, 5, 3, 20000)
    and hasAward(mOverflow1.awards, 5, 2, 150)
check(#mailsDay1 >= 3 and ovOk,
    "13.1a: Login Hari 1 membentuk minimal 3 mail wajib termasuk Mail #1 AFK/Overflow (mid=3301: Vit/Spi/Silver/Ingot)",
    string.format("count=%d ov=%s", #mailsDay1, tostring(ovOk)))

local vOk = mVoucher1 ~= nil and mVoucher1.voucher_usd == MH.DAILY_VOUCHER_USD and hasAward(mVoucher1.awards, 6, 7, MH.DAILY_GACHA_JADE)
check(vOk,
    "13.1b: Mail #2 Bekal Harian berisi 500x Thousand Jade (6,7,500) + voucher_usd = $100")

local randValid, randSet1 = true, {}
if not mRandom1 or #(mRandom1.awards or {}) ~= 4 then
    randValid = false
else
    for _, a in ipairs(mRandom1.awards) do
        local key = a.type .. ":" .. a.value
        if randSet1[key] or (a.size or 0) <= 0 then randValid = false end
        randSet1[key] = true
        if a.type == 6 then
            local row = ItemCfg.get(a.value)
            if not row or row.name == "作废" then randValid = false end
        elseif a.type == 5 then
            local row = ResCfg.get(a.value)
            if not row or row.name == "作废" then randValid = false end
        else
            randValid = false
        end
    end
end
check(randValid,
    "13.1c: Mail #3 Perintilan Acak berisi tepat 4 item unik valid dari item.lua/resource.lua (0 deprecated)")

-- Idempoten saat login ulang / Flush di hari yang sama
local cntBeforeRelog = #Mail.list(acc13)
send("C2S_Flush", {})
check(#Mail.list(acc13) == cntBeforeRelog,
    "13.1d: Login ulang / C2S_Flush di hari sama tidak menggandakan 3 mail harian (idempoten)",
    string.format("%d vs %d", cntBeforeRelog, #Mail.list(acc13)))

-- 2) Bonus Mail Overflow Real-Time (>= 1 jam offline di hari sama) & Tips Kultivasi (mid=202)
-- PLAN 16 anti-spam guard: tandai mail overflow harian lama sudah diklaim dulu sebelum menguji mail overflow baru 2 jam
for _, m in ipairs(Mail.list(acc13)) do
    if m.mid == Mail.MID_OVERFLOW then m.deal = true end
end
acc13.stamina_bank_seconds = 7200 -- 2 jam -> 20 Stamina + 4 Vigor
acc13.last_settle_time = G_OfflineDB:getServerTime(acc13.server_id)
local ovSent = MH.ensureDailyMails(acc13, {silent = true})
local latestMail = Mail.list(acc13)[#Mail.list(acc13)]
local okVit20, vit20 = hasAward(latestMail and latestMail.awards, 5, 4, 20)
local okSpi4, spi4 = hasAward(latestMail and latestMail.awards, 5, 5, 4)
check(ovSent >= 1 and latestMail and latestMail.mid == Mail.MID_OVERFLOW and okVit20 and vit20 == 20 and okSpi4 and spi4 == 4,
    "13.2a: Offline 7200 detik (2 jam) di hari sama mengirim Mail mid=3301 berisi 20 Stamina & 4 Vigor",
    string.format("vit=%d spi=%d", vit20, spi4))

acc13.role.level = 8
MH.ensureDailyMails(acc13, {silent = true})
local tip202Count, tip202Mail = 0, nil
for _, m in ipairs(Mail.list(acc13)) do
    if m.mid == Mail.MID_GUIDE_EQUIP then
        tip202Count = tip202Count + 1
        tip202Mail = m
    end
end
MH.ensureDailyMails(acc13, {silent = true})
local tip202CountAfter = 0
for _, m in ipairs(Mail.list(acc13)) do
    if m.mid == Mail.MID_GUIDE_EQUIP then tip202CountAfter = tip202CountAfter + 1 end
end
check(tip202Count == 1 and tip202CountAfter == 1 and tip202Mail
      and hasAward(tip202Mail.awards, 6, 11, 10) and hasAward(tip202Mail.awards, 5, 3, 10000),
    "13.2b: Mail Panduan Resmi mid=202 (Tips Kultivasi) terkirim 1x saat Lv.8+ dengan 10 Refine Stone + 10.000 Silver")

-- 3) Klaim Dollar ($100) via C2S_ProcessMail & C2S_ProcessAllMail + NEXTDAY Mail Acak Berbeda
local jadeBefore = Inv.getItem(acc13, 7)
local usdBefore = G_OfflineDB:getVoucherBalance(acc13)
tips13 = {}
local procOneRes = send("C2S_ProcessMail", {id = mVoucher1.id})
local procOneRep = find(procOneRes, "S2C_ProcessMail")
local hasVoucherTip1 = #tips13 > 0 and string.find(tips13[#tips13], "+$" .. tostring(MH.DAILY_VOUCHER_USD), 1, true) ~= nil
check(procOneRep and procOneRep.ret == 1
      and Inv.getItem(acc13, 7) == jadeBefore + MH.DAILY_GACHA_JADE
      and G_OfflineDB:getVoucherBalance(acc13) == usdBefore + MH.DAILY_VOUCHER_USD
      and hasVoucherTip1,
    "13.3a: C2S_ProcessMail pada Mail #2 menambah +500 Thousand Jade, +$100 Saldo Voucher Top-Up, & menampilkan tip saldo",
    string.format("jade=%d->%d usd=%s->%s tip=%s", jadeBefore, Inv.getItem(acc13, 7), tostring(usdBefore), tostring(G_OfflineDB:getVoucherBalance(acc13)), tostring(tips13[#tips13])))

-- Maju ke Hari 2 (NEXTDAY) -> terbentuk 3 mail baru & Mail #3 Hari 2 berbeda dari Hari 1
local cntBeforeDay2 = #Mail.list(acc13)
G_OfflineDB:advanceServerDay(1, 1)
send("C2S_Flush", {})
local mailsDay2 = Mail.list(acc13)
local mVoucher2, mRandom2 = nil, nil
for i = cntBeforeDay2 + 1, #mailsDay2 do
    local m = mailsDay2[i]
    if (tonumber(m.voucher_usd) or 0) > 0 then
        mVoucher2 = m
    elseif m.mid == Mail.MID_GM and #(m.awards or {}) == 4 then
        mRandom2 = m
    end
end
local sameAsDay1 = true
if mRandom2 and #(mRandom2.awards or {}) == 4 then
    for _, a in ipairs(mRandom2.awards) do
        if not randSet1[a.type .. ":" .. a.value] then
            sameAsDay1 = false
            break
        end
    end
end
check(#mailsDay2 >= cntBeforeDay2 + 3 and mVoucher2 ~= nil and mRandom2 ~= nil and not sameAsDay1,
    "13.3b: NEXTDAY ke Hari 2 membentuk 3 mail baru & susunan 4 item Mail #3 berbeda dari Hari 1",
    string.format("added=%d same=%s", #mailsDay2 - cntBeforeDay2, tostring(sameAsDay1)))

-- Klaim Semua (C2S_ProcessAllMail) di Hari 2 -> +500 Thousand Jade & +$100 Dollar lagi
local jadeBeforeAll = Inv.getItem(acc13, 7)
local usdBeforeAll = G_OfflineDB:getVoucherBalance(acc13)
tips13 = {}
local procAllRes = send("C2S_ProcessAllMail", {ids = {}})
local procAllRep = find(procAllRes, "S2C_ProcessAllMail")
local hasVoucherTip2 = #tips13 > 0 and string.find(tips13[#tips13], "+$" .. tostring(MH.DAILY_VOUCHER_USD), 1, true) ~= nil
check(procAllRep and procAllRep.ret == 1
      and Inv.getItem(acc13, 7) == jadeBeforeAll + MH.DAILY_GACHA_JADE
      and G_OfflineDB:getVoucherBalance(acc13) == usdBeforeAll + MH.DAILY_VOUCHER_USD
      and hasVoucherTip2,
    "13.3c: C2S_ProcessAllMail di Hari 2 juga mengakumulasi +500 Thousand Jade & +$100 Saldo Voucher Top-Up (+tip)",
    string.format("usd=%s->%s tip=%s", tostring(usdBeforeAll), tostring(G_OfflineDB:getVoucherBalance(acc13)), tostring(tips13[#tips13])))

-- 4) Bansos Subsidi Perjalanan ke Barat (ChaseHandler 41300..41306)
local chaseNotify = find(fl13, "S2C_ChaseStateNotify")
local function mapLookup(list, key)
    for _, kv in ipairs(list or {}) do
        if kv.Key == key then return kv.Value end
    end
    return nil
end
check(chaseNotify ~= nil
      and #(chaseNotify.chase_res or {}) == 7
      and #(chaseNotify.privileges or {}) == 2
      and chaseNotify.privileges[1].freeTime > 0
      and #(chaseNotify.chase_func or {}) >= 20
      and mapLookup(chaseNotify.chase_func, 19) == nil
      and mapLookup(chaseNotify.trigger_func, 14) == 1,
    "13.4a: C2S_Flush mendorong S2C_ChaseStateNotify (41304) berisi 7 chase_res, 2 privileges (freeTime>0), chase_func (skip switch=0), & trigger_func",
    string.format("res=%d priv=%d func=%d trig14=%s", #(chaseNotify and chaseNotify.chase_res or {}), #(chaseNotify and chaseNotify.privileges or {}), #(chaseNotify and chaseNotify.chase_func or {}), tostring(chaseNotify and mapLookup(chaseNotify.trigger_func, 14))))

-- C2S_GetChaseResReward (41300): ID 1 (Stamina +50), ID 4 (10x Thousand Jade), ID 5 (Bonus Weekend Jumat 3 item)
local st13 = CH.state(acc13)
local vitBeforeC = Inv.getAmount(acc13, 5, 4)
local res1Before = st13.res["1"]
local cRes1 = send("C2S_GetChaseResReward", {id = 1})
local cRes1Rep = find(cRes1, "S2C_GetChaseResReward")
local cRes1Notif = find(cRes1, "S2C_ChaseStateNotify")
check(cRes1Rep and cRes1Rep.ret == 1 and cRes1Notif ~= nil
      and Inv.getAmount(acc13, 5, 4) == vitBeforeC + 50
      and st13.res["1"] == res1Before - 50,
    "13.4b: C2S_GetChaseResReward(id=1) memberi +50 Stamina, mengurangi kuota -50, & push S2C_ChaseStateNotify")

local jadeBeforeC = Inv.getItem(acc13, 7)
local res4Before = st13.res["4"]
local cRes4 = find(send("C2S_GetChaseResReward", {id = 4}), "S2C_GetChaseResReward")
check(cRes4 and cRes4.ret == 1 and Inv.getItem(acc13, 7) == jadeBeforeC + 10 and st13.res["4"] == res4Before - 10,
    "13.4c: C2S_GetChaseResReward(id=4) memberi +10 Thousand Jade & mengurangi kuota -10")

local ingotBeforeC = Inv.getCurrency(acc13, 2)
local ref14Before = Inv.getItem(acc13, 14)
local chest21Before = Inv.getItem(acc13, 21)
local res5Before = st13.res["5"]
local cRes5 = find(send("C2S_GetChaseResReward", {id = 5}), "S2C_GetChaseResReward")
check(cRes5 and cRes5.ret == 1 and #(cRes5.awards or {}) == 3
      and Inv.getCurrency(acc13, 2) == ingotBeforeC + 138
      and Inv.getItem(acc13, 14) == ref14Before + 1
      and Inv.getItem(acc13, 21) == chest21Before + 1
      and st13.res["5"] == res5Before - 1,
    "13.4d: C2S_GetChaseResReward(id=5 Bonus Weekend Jumat) memberi 138 Ingot + 1 Rare Refine + 1 Peti Emas & kuota -1")

-- C2S_BuyChasePrivilege (41302): Gratis lalu berbayar 50 Ingot
local freeBefore = st13.privileges["1"].freeTime
local ingotP0 = Inv.getCurrency(acc13, 2)
local vitP0 = Inv.getAmount(acc13, 5, 4)
local pFreeRes = send("C2S_BuyChasePrivilege", {id = 1})
local pFreeRep = find(pFreeRes, "S2C_BuyChasePrivilege")
check(pFreeRep and pFreeRep.ret == 1
      and st13.privileges["1"].freeTime == freeBefore - 1
      and Inv.getCurrency(acc13, 2) == ingotP0
      and Inv.getAmount(acc13, 5, 4) == vitP0 + 50,
    "13.4e: C2S_BuyChasePrivilege(id=1) saat freeTime>0 gratis tanpa potong Ingot & menambah +50 Stamina")

st13.privileges["1"].freeTime = 0
local buyBefore = st13.privileges["1"].buyTime
Inv.add(acc13, nil, Inv.TYPE_RESOURCE, 2, 200)
local ingotP1 = Inv.getCurrency(acc13, 2)
local vitP1 = Inv.getAmount(acc13, 5, 4)
local pPaidRep = find(send("C2S_BuyChasePrivilege", {id = 1}), "S2C_BuyChasePrivilege")
check(pPaidRep and pPaidRep.ret == 1
      and st13.privileges["1"].buyTime == buyBefore - 1
      and Inv.getCurrency(acc13, 2) == ingotP1 - 50
      and Inv.getAmount(acc13, 5, 4) == vitP1 + 50,
    "13.4f: C2S_BuyChasePrivilege(id=1) saat freeTime=0 memotong 50 Ingot & menambah +50 Stamina")

-- C2S_GetChaseFuncReward (41305): ID 14 (World Boss: count * 500 Guild Contribution [5,12])
local cnt14 = st13.func["14"]
local contribBefore = Inv.getCurrency(acc13, 12)
local cFunc14Res = send("C2S_GetChaseFuncReward", {id = 14})
local cFunc14Rep = find(cFunc14Res, "S2C_GetChaseFuncReward")
local cFunc14Dup = find(send("C2S_GetChaseFuncReward", {id = 14}), "S2C_GetChaseFuncReward")
check(cFunc14Rep and cFunc14Rep.ret == 1
      and Inv.getCurrency(acc13, 12) == contribBefore + cnt14 * 500
      and st13.trigger_func["14"] == 2 and st13.func["14"] == 0
      and cFunc14Dup and cFunc14Dup.ret ~= 1,
    "13.4g: C2S_GetChaseFuncReward(id=14) memberi count*500 Guild Contribution, ubah trigger_func=2 & tolak klaim ganda")

-- Akumulasi subsidi otomatis saat melewatkan hari tidak login (+3 hari = 2 hari terlewat)
local res1BeforeSkip = st13.res["1"]
local freeBeforeSkip = st13.privileges["1"].freeTime
G_OfflineDB:advanceServerDay(1, 3)
local flSkip = send("C2S_Flush", {})
local skipNotif = find(flSkip, "S2C_ChaseStateNotify")
check(skipNotif ~= nil
      and st13.res["1"] == res1BeforeSkip + 240 * 2
      and st13.privileges["1"].freeTime == freeBeforeSkip + 8 * 2
      and st13.trigger_func["14"] == 1 and st13.func["14"] == 2,
    "13.4h: Melewatkan 2 hari tanpa login (+3 hari server) otomatis menambah kuota chase_res, privileges, & chase_func")

_G.G_Prompt = origPrompt13
end)()

-- =============================================================================
-- PLAN FIX 14: Misi Harian Real-Time (30891), Fix Prestasi Netizen & Anti-Lock,
-- Boost Rate Gacha Oranye/Merah, Multi-Slot & Last-Logout Profile, & Test Servers 32/33
-- =============================================================================
section("PLAN FIX 14: Daily Tasks Real-Time, Achievement Fix, Gacha Rate Boost, Multi-Slot, & TEST-32/33")
;(function()
    local RET = MessageErrorConst
    local ODB = require("app.offline.OfflineDB")
    local Inv = require("app.offline.OfflineInventory")
    local DE  = require("app.offline.handlers.DailyEventHandler")
    local GH  = require("app.offline.handlers.GachaHandler")
    local RLM = require("app.manager.RoleListManager").new()

    -- 14.1: Misi Harian real-time push (30891) & akurasi lintas hari (tanpa false-positive)
    G_OfflineDB:setSelectedSlot(2, 1)
    send("C2S_Login", {token = ODB.makeLoginToken(2, 1), sid = 2})
    send("C2S_Create", {name = "Plan14Daily", type = 1, is_skip = true})
    send("C2S_SetRoleCamp", {camp = 1, is_skip = true, name = "Plan14Daily"})
    send("C2S_Flush", {})
    local acc14 = G_OfflineDB:getCurrentAccount()

    -- Absen harian (10202) -> langsung push S2C_UpdateDailyTaskInfo dengan value >= 1
    local ckMsgs = send("C2S_ActCheckin", {})
    local ckUpd = find(ckMsgs, "S2C_UpdateDailyTaskInfo")
    local ckVal = 0
    for _, t in ipairs(ckUpd and ckUpd.tasks or {}) do
        if t.type == 10202 then ckVal = t.value end
    end
    check(ckUpd ~= nil and ckVal >= 1,
        "14.1a: C2S_ActCheckin langsung push S2C_UpdateDailyTaskInfo (10202 >= 1) tanpa relog",
        tostring(ckVal))

    -- Makan Semangka (10203) -> push daily 10203 + simpan prestasi kumulatif 10203
    local din1 = send("C2S_ActDinner", {})
    local din2 = send("C2S_ActDinner", {})
    local dinUpd = find(din2, "S2C_UpdateDailyTaskInfo")
    local dinVal = 0
    for _, t in ipairs(dinUpd and dinUpd.tasks or {}) do
        if t.type == 10203 then dinVal = t.value end
    end
    check(dinUpd ~= nil and dinVal >= 2,
        "14.1b: 2x C2S_ActDinner langsung push S2C_UpdateDailyTaskInfo (10203 >= 2)",
        tostring(dinVal))

    -- Gacha 1x (70201) -> push real-time
    Inv.add(acc14, nil, Inv.TYPE_ITEM, 7, 10)
    local gcMsgs = send("C2S_RecruitGoldOne", {recruit_type = 2, is_recycle = false})
    local gcUpd = find(gcMsgs, "S2C_UpdateDailyTaskInfo")
    local gcVal = 0
    for _, t in ipairs(gcUpd and gcUpd.tasks or {}) do
        if t.type == 70201 then gcVal = t.value end
    end
    check(gcUpd ~= nil and gcVal >= 1,
        "14.1c: C2S_RecruitGoldOne langsung push S2C_UpdateDailyTaskInfo (70201 >= 1)",
        tostring(gcVal))

    -- Upgrade hero (30201) -> Hari 1 = 1, Hari 2 = 0 (tidak false-positive lintas hari!)
    DE.notifyProgress(nil, acc14, 30201, 1)
    DE.notifyProgress(nil, acc14, 70301, 5)
    DE.notifyProgress(nil, acc14, 70302, 5)
    local dtDay1 = DE.buildDailyTasks(acc14)
    local d1Map = {}
    for _, t in ipairs(dtDay1.tasks or {}) do d1Map[t.type] = t.value end
    check((d1Map[30201] or 0) >= 1 and (d1Map[70301] or 0) >= 5 and (d1Map[70302] or 0) >= 5,
        "14.1d: Hari 1 mencatat 30201/70301/70302 akurat")

    -- 14.2: Fix Bug Prestasi dari Video (Makan Semangka Hari 1 -> Ganti Hari 2 -> Buka Dinner -> Klaim Netizen.1 1107001)
    G_OfflineDB:advanceServerDay(2, 1)
    -- Panggil GetActDinner di Hari 2 (mereset dinner.data harian ke {})
    send("C2S_GetActDinner", {})
    local dtDay2 = DE.buildDailyTasks(acc14)
    local d2Map = {}
    for _, t in ipairs(dtDay2.tasks or {}) do d2Map[t.type] = t.value end
    check((d2Map[30201] or 0) == 0 and (d2Map[10202] or 0) == 0 and (d2Map[10203] or 0) == 0,
        "14.1e: Di Hari 2 misi harian 30201/10202/10203 reset ke 0 tanpa false-positive",
        string.format("30201=%s 10202=%s 10203=%s", tostring(d2Map[30201]), tostring(d2Map[10202]), tostring(d2Map[10203])))

    -- Klaim Prestasi Netizen.1 (1107001, require_type=10203, require_value=2) SETELAH dinner Hari 2 di-reset!
    local achClaim = find(send("C2S_GetAchievementReward", {id = 1107001}), "S2C_GetAchievementReward")
    check(achClaim ~= nil and achClaim.ret == 1,
        "14.2a: Klaim Prestasi Netizen.1 (1107001) SUKSES walau hari berganti & dinner harian sudah reset!",
        tostring(achClaim and achClaim.ret))

    -- Cek konsumsi stamina (10101) & vigor (10102) tercatat ke Prestasi saat Inv.cost
    local opSt = Inv.newOp(acc14)
    Inv.add(acc14, opSt, Inv.TYPE_RESOURCE, Inv.RES_VIT, 500)
    Inv.cost(acc14, opSt, Inv.TYPE_RESOURCE, Inv.RES_VIT, 400)
    local achInfo = DE.buildAchievements(acc14)
    local vitAchVal = 0
    for _, x in ipairs(achInfo.achs or {}) do
        if x.type == 10101 then vitAchVal = x.value end
    end
    check(vitAchVal >= 400,
        "14.2b: Konsumsi Stamina lewat Inv.cost tercatat otomatis ke Prestasi 10101 (>= 400)",
        tostring(vitAchVal))

    -- 14.3: Boost Rate Gacha Oranye & Merah (PLAN 21: 15.0%/1500 & 6.0%/600)
    local ratesGold = GH.colorRates(2, 1)
    check(ratesGold[5] == 1500 and ratesGold[6] == 600 and ratesGold[3] > 0,
        "14.3a: Rate dasar Gold Recruit dinaikkan (Oranye=15.0%/1500, Merah=6.0%/600)",
        string.format("O=%s R=%s B=%s", tostring(ratesGold[5]), tostring(ratesGold[6]), tostring(ratesGold[3])))

    -- 14.4: Multi-Slot di Server Sama & Profil Server Mengikuti last_slot Terakhir Logout
    G_OfflineDB:setSelectedSlot(2, 2)
    send("C2S_Login", {token = ODB.makeLoginToken(2, 2), sid = 2})
    send("C2S_Create", {name = "AkunDua", type = 2, is_skip = true})
    send("C2S_SetRoleCamp", {camp = 2, is_skip = true, name = "AkunDua"})
    G_OfflineDB:setSelectedSlot(2, 3)
    send("C2S_Login", {token = ODB.makeLoginToken(2, 3), sid = 2})
    send("C2S_Create", {name = "AkunTiga", type = 3, is_skip = true})
    send("C2S_SetRoleCamp", {camp = 3, is_skip = true, name = "AkunTiga"})
    -- Naikkan level Akun 1 jauh lebih tinggi, tapi logout terakhir dari Akun 3
    G_OfflineDB:getAccount(2, 1).role.level = 80
    G_OfflineDB:setCurrentSession(2, 3)
    G_OfflineDB:clearCurrentSession()
    RLM:_buildOfflineRoleList()
    local sum2 = RLM:getServerSummary(2)
    check(sum2 ~= nil and sum2:getRole_name() == "AkunTiga [3/60]",
        "14.4a: Profil server di Pilih Server mengikuti akun terakhir logout (AkunTiga [3/60], bukan Lv.80 Slot #1)",
        tostring(sum2 and sum2:getRole_name()))

    -- 14.5: Dedicated Endgame Test Servers TEST-32 (Normal) & TEST-33 (Fantasy)
    local a32 = G_OfflineDB:getAccount(32, 1)
    local a33 = G_OfflineDB:getAccount(33, 1)
    local function countMap(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end
    check(a32 ~= nil and not G_OfflineDB:isFantasyServer(32)
          and (a32.role and a32.role.level or 0) >= 150
          and G_OfflineDB:getServerDay(32) >= 180
          and G_OfflineDB:isFreepay(a32)
          and countMap(a32.modules and a32.modules.heroes and a32.modules.heroes.list) >= 80
          and countMap(a32.modules and a32.modules.stages) >= 100
          and (a32.role and a32.role.power or 0) > 1000000,
        "14.5a: TEST-32 [Endgame Normal] ter-seed penuh (Lv.155, Day 181, Semua Hero, Semua Stage Clear, FREEPAY, CP tinggi)",
        string.format("lv=%s day=%s heroes=%d stages=%d cp=%s",
            tostring(a32 and a32.role.level), tostring(G_OfflineDB:getServerDay(32)),
            countMap(a32 and a32.modules and a32.modules.heroes and a32.modules.heroes.list),
            countMap(a32 and a32.modules and a32.modules.stages),
            tostring(a32 and a32.role.power)))

    check(a33 ~= nil and G_OfflineDB:isFantasyServer(33)
          and (a33.role and a33.role.level or 0) >= 150
          and G_OfflineDB:getServerDay(33) >= 180
          and G_OfflineDB:isFreepay(a33)
          and countMap(a33.modules and a33.modules.heroes and a33.modules.heroes.list) >= 80,
        "14.5b: TEST-33 [Endgame Fantasy] ter-seed penuh (Fantasy=true, Lv.155, Day 181, Semua Hero & Fitur)")

    -- Login + Flush ke TEST-32 & TEST-33 -> semua paket S2C valid terhadap cs.proto!
    local fl32 = (function()
        send("C2S_Login", {token = ODB.makeLoginToken(32, 1), sid = 32})
        return send("C2S_Flush", {})
    end)()
    local fl33 = (function()
        send("C2S_Login", {token = ODB.makeLoginToken(33, 1), sid = 33})
        return send("C2S_Flush", {})
    end)()
    local u32 = find(fl32, "S2C_GetUser")
    local u33 = find(fl33, "S2C_GetUser")
    check(find(fl32, "S2C_Flush") ~= nil and u32 and u32.user.fantasy_server == false and u32.user.level >= 150
          and find(fl33, "S2C_Flush") ~= nil and u33 and u33.user.fantasy_server == true and u33.user.level >= 150,
        "14.5c: Login & Flush penuh di TEST-32 & TEST-33 berhasil (S2C valid cs.proto)")

    -- =========================================================================
    -- PLAN FIX 15: role_fly HUD, Kultivasi Hero Emas Lv.155, Isolasi Mutlak, & Seeder Bersih
    -- =========================================================================
    local Seeder = require("app.offline.OfflineEndgameSeeder")
    local rfCfg = require("app.config.role_fly")
    local rf32 = u32 and u32.user and u32.user.role_fly
    local rf33 = u33 and u33.user and u33.user.role_fly
    local rfNext32 = rf32 and rfCfg.get((rf32.level or 0) + 1)
    check(type(rf32) == "table" and (rf32.level or 0) >= 1 and (rf32.train_level or 0) >= 1 and (rf32.practice_level or 0) >= 1
          and rfNext32 ~= nil and (rfNext32.exp or 0) > 0
          and type(rf33) == "table" and (rf33.level or 0) >= 1,
        "15.1a: S2C_GetUser Lv.155 menyertakan role_fly sah (MainPlayerNode/UserDataHelper bebas crash nil)")

    -- Uji handler C2S_RoleFlyUpgrade / Train / Practice pada TEST-32
    send("C2S_Login", {token = ODB.makeLoginToken(32, 1), sid = 32})
    a32.role.exp = 10000
    local rfUp = send("C2S_RoleFlyUpgrade", {})
    local rfTr = send("C2S_RoleFlyTrain", {one_key = false})
    local rfPr = send("C2S_RoleFlyPractice", {objects = {{type = 6, value = 11, size = 1}}})
    local rUp = find(rfUp, "S2C_RoleFlyUpgrade")
    local rTr = find(rfTr, "S2C_RoleFlyTrain")
    local rPr = find(rfPr, "S2C_RoleFlyPractice")
    check(rUp and rUp.ret == MessageErrorConst.RET_OK
          and rTr and rTr.ret == MessageErrorConst.RET_OK
          and rPr and rPr.ret == MessageErrorConst.RET_OK
          and (a32.modules.role_fly.level or 0) >= 2,
        "15.1b: Handler C2S_RoleFlyUpgrade/Train/Practice mengembalikan RET_OK & memajukan state role_fly")

    -- Uji hero Emas (7110, 7112, 7114, 7101) memiliki awaken_level == 0 & rank_lv <= rank_max
    local heroCfg = require("app.config.hero")
    local goldCheckOk, goldDetail = true, ""
    local hero7110Id = nil
    for _, checkBid in ipairs({7101, 7110, 7112, 7114}) do
        local foundH = nil
        for _, h in pairs(a32.modules.heroes.list or {}) do
            if tonumber(h.base_id) == checkBid then
                foundH = h
                break
            end
        end
        local row = heroCfg.get(checkBid)
        if not foundH or (tonumber(foundH.awaken_level) or 0) ~= 0
            or (tonumber(foundH.rank_lv) or 0) > (tonumber(row.rank_max) or 16)
            or (tonumber(foundH.level) or 0) < 155 then
            goldCheckOk = false
            goldDetail = string.format("bid=%d aw=%s rk=%s lv=%s",
                checkBid, tostring(foundH and foundH.awaken_level),
                tostring(foundH and foundH.rank_lv), tostring(foundH and foundH.level))
            break
        end
        if checkBid == 7110 then hero7110Id = foundH.id end
    end
    local awkReject = hero7110Id and find(send("C2S_HeroAwaken", {hero_id = hero7110Id}), "S2C_HeroAwaken") or nil
    check(goldCheckOk and awkReject and awkReject.ret ~= MessageErrorConst.RET_OK,
        "15.1c: Hero Emas 7101/7110/7112/7114 ber-awaken_level=0 & C2S_HeroAwaken menolak awaken_open=0",
        goldDetail)

    -- Uji waktu server nyata (day_offset == 0, open_time backdate 180 hari -> Day 181, bukan 2027) & bebas spam mail overflow
    local info32 = G_OfflineDB:getServerInfo(32)
    local info33 = G_OfflineDB:getServerInfo(33)
    local nowReal = os.time()
    local overflowCnt = 0
    for _, m in pairs((a32.modules.mail and a32.modules.mail.list) or {}) do
        if type(m) == "table" and tonumber(m.mid) == 3301 then
            overflowCnt = overflowCnt + 1
        end
    end
    check(info32 and (tonumber(info32.day_offset) or 0) == 0
          and info33 and (tonumber(info33.day_offset) or 0) == 0
          and G_OfflineDB:getServerDay(32) >= 180 and G_OfflineDB:getServerDay(33) >= 180
          and math.abs(G_OfflineDB:getServerTime(32) - nowReal) < 120
          and math.abs(G_OfflineDB:getServerTime(33) - nowReal) < 120
          and overflowCnt <= 1,
        "15.2a: TEST-32/33 pakai backdate open_time (day_offset=0, Day=181, waktu nyata bukan 2027, nol spam mail)",
        string.format("off32=%s day32=%d dt=%d ovf=%d",
            tostring(info32 and info32.day_offset), G_OfflineDB:getServerDay(32),
            math.abs(G_OfflineDB:getServerTime(32) - nowReal), overflowCnt))

    -- Uji tas bersih (nol item Invalid/deprecated), mata uang 36/38, Giok Master 7002, all_orange_hero, guild rival, rank_progress, & modul endgame
    local itemCfg = require("app.config.item")
    local hasDeprecatedItem = false
    for k, cnt in pairs(a32.modules.items or {}) do
        local iid = tonumber(k) or 0
        if (tonumber(cnt) or 0) > 0 then
            local row = itemCfg.get(iid)
            if Seeder.isDeprecatedItem(row, iid) then
                hasDeprecatedItem = true
                break
            end
        end
    end
    local ohCfg = require("app.config.all_orange_hero")
    local allOhDone = true
    for i = 1, ohCfg.length() do
        local row = ohCfg.indexOf(i)
        if not (a32.modules.orange_hero and a32.modules.orange_hero[tostring(row.id)] == true) then
            allOhDone = false
            break
        end
    end
    local GH = require("app.offline.handlers.GuildHandler")
    local rivals32 = GH.rivals(32)
    local rp32 = a32.modules.rank_progress or {}
    check((not hasDeprecatedItem)
          and (tonumber(a32.modules.items["6"]) or 0) == 0
          and (tonumber(a32.modules.items["7002"]) or 0) > 0
          and (tonumber(a32.currencies["36"]) or 0) >= 99999999
          and (tonumber(a32.currencies["38"]) or 0) >= 9999999
          and allOhDone
          and #rivals32 >= 19
          and (rp32["10"] and rp32["10"].v1 or 0) > 0
          and (rp32["26"] and rp32["26"].v1 or 0) > 0
          and (rp32["4"] and rp32["4"].v1 or 0) > 0
          and (rp32["27"] and rp32["27"].v1 or 0) > 0
          and (rp32["25"] and rp32["25"].v1 or 0) > 0
          and countMap(a32.modules.pet_tower and a32.modules.pet_tower.stages) > 0
          and countMap(a32.modules.wizards and a32.modules.wizards.list) > 0
          and countMap(a32.modules.god_souls and a32.modules.god_souls.list) > 0
          and countMap(a32.modules.magic and a32.modules.magic.spells) > 0
          and countMap(a32.modules.avatars and a32.modules.avatars.list) > 0
          and countMap(a32.modules.supreme_treasure and (a32.modules.supreme_treasure.treasures or a32.modules.supreme_treasure.list)) > 0
          and countMap(a32.modules.immortal_artifacts and a32.modules.immortal_artifacts.list) > 0
          and countMap(a32.modules.collection and a32.modules.collection.silkbags) > 0
          and countMap(a32.modules.collection and a32.modules.collection.hero_photo) >= 80,
        "15.2b: Tas/mata uang/all_orange_hero/19 rival guild/rank_progress/modul endgame TEST-32 ter-seed bersih")

    -- Uji Isolasi Mutlak Server Test (SEA-10 tetap bersih, FunctionCheck tidak anggap TEST-32 Dev & clearCache bekerja)
    local FC = require("app.utils.logic.FunctionCheck")
    -- Pastikan FunctionCheck pada TEST-32 TIDAK memakai multiplier Dev (0) -> fitur Lv.50 tidak dipaksa jadi Lv.1
    send("C2S_Login", {token = ODB.makeLoginToken(32, 1), sid = 32})
    FC.clearCache()
    local flCfgMod = require("app.config.function_level")
    local highFuncId = nil
    for i = 1, flCfgMod.length() do
        local r = flCfgMod.indexOf(i)
        if (tonumber(r.level) or 0) >= 50 then
            highFuncId = r.function_id
            break
        end
    end
    local lvOnTest32 = highFuncId and FC.getLevelInfo(highFuncId).level or 99
    FC.cacheFuncState[99999] = {des = "leak", info = {}}
    -- Buat & login akun baru di SEA-10 setelah dari TEST-32
    local cleanSid = 10
    local log10 = send("C2S_Login", {token = ODB.makeLoginToken(cleanSid, 1), sid = cleanSid})
    local cacheClearedOnSwitch = (FC.cacheFuncState[99999] == nil)
    send("C2S_Create", {name = "IsoUser", type = 1})
    local fl10 = send("C2S_Flush", {})
    local acc10 = G_OfflineDB:getAccount(cleanSid, 1)
    local u10 = find(fl10, "S2C_GetUser")
    local seedBlockedOnSea = (Seeder.seedAccount(acc10) == false)
    local sdata10 = G_OfflineDB:getServerData(cleanSid)
    check(lvOnTest32 > 1
          and cacheClearedOnSwitch
          and seedBlockedOnSea
          and acc10 and (acc10.role.level or 0) == 1
          and G_OfflineDB:getServerDay(cleanSid) == 1
          and (not (sdata10 and sdata10.guild_meta and sdata10.guild_meta.pioneered))
          and (tonumber(acc10.currencies["36"]) or 0) == 0
          and u10 and u10.user and u10.user.role_fly and (u10.user.role_fly.level or 0) == 0,
        "15.3a: Isolasi Mutlak: FunctionCheck bebas Dev-bypass/cache-leak, seedAccount tolak SEA-10, SEA-10 tetap Lv.1 Day 1 bersih",
        string.format("lv32=%s cleared=%s blocked=%s accLv=%s day=%d",
            tostring(lvOnTest32), tostring(cacheClearedOnSwitch), tostring(seedBlockedOnSea),
            tostring(acc10 and acc10.role.level), G_OfflineDB:getServerDay(cleanSid)))
end)()

section("PLAN FIX 16: Carry-Over Plan 15 + Guild + Funds/PetTower + Shop66 + Mail + Dinner + Vote + Bot Inspect")
;(function()
    local RET = MessageErrorConst
    local ODB = require("app.offline.OfflineDB")
    local GH = require("app.offline.handlers.GuildHandler")
    local Inv = require("app.offline.OfflineInventory")
    local Mail = require("app.offline.OfflineMail")
    local MH = require("app.offline.handlers.MailAndAuctionHandler")

    -- Login TEST-32
    send("C2S_Login", {token = ODB.makeLoginToken(32, 1), sid = 32})
    local fl32 = send("C2S_Flush", {})
    local acc32 = G_OfflineDB:getAccount(32, 1)

    -- 16.1 Carry-Over QA-A01 (BattleSoul.level), QA-B01 (sub_hero_ids), QA-B02 (MineSeasonInfo)
    local bsRes = find(send("C2S_GetBattleSoulInfo", {}), "S2C_GetBattleSoulInfo")
    local bsOk = bsRes and bsRes.ret == RET.RET_OK and type(bsRes.battle_souls) == "table" and #bsRes.battle_souls > 0
                 and type(bsRes.battle_souls[1].level) == "table" and (tonumber(bsRes.battle_souls[1].level.level) or 0) >= 1
    local form32 = find(fl32, "S2C_GetFormation")
    local subOk = form32 and type(form32.sub_hero_ids) == "table" and #form32.sub_hero_ids == 6
                  and type(form32.sub_hero_ids[1]) == "number" and type(form32.sub_hero_ids[6]) == "number"
    local msRes = find(send("C2S_MineSeasonInfo", {}), "S2C_MineSeasonInfo")
    local mineOk = msRes and type(msRes.seasonInfo) == "table" and (msRes.seasonInfo.season_id or 0) >= 1
                   and type(msRes.seasonInfo.servers) == "table"
    check(bsOk and subOk and mineOk,
        "16.1: Carry-over QA-A01 (BattleSoul.level), QA-B01 (sub_hero_ids[6]), QA-B02 (S2C_MineSeasonInfo)")

    -- 16.2 Guild: trim nama, offline timestamp valid, Log real-time, GuildHelpReward & SurGuildHelp, QA-C01 rival terbuka
    local rivals32 = GH.rivals(32)
    local openRivals = 0
    for _, rg in ipairs(rivals32) do
        if (rg.limit_st or 0) == 0 then openRivals = openRivals + 1 end
    end
    local cgOut = send("C2S_CreateGuild", {guild_name = "  SektePlan16  ", icon = 1, limit_lv = 0, limit_st = 0, language = 3})
    local cg = find(cgOut, "S2C_CreateGuild")
    local trimmedOk = cg and cg.ret == RET.RET_OK and cg.guild and cg.guild.name == "SektePlan16"
    send("C2S_GuildCheckApplication", {application_id = 0, op = 3}) -- auto-fill bot
    local memRes = find(send("C2S_GetGuildMember", {}), "S2C_GetGuildMember")
    local curT = G_OfflineDB:getServerTime(32)
    local tsOk = memRes and memRes.ret == RET.RET_OK and #(memRes.members or {}) >= 10
    for _, m in ipairs((memRes and memRes.members) or {}) do
        if (m.offline or 0) > 0 and (curT - m.offline > 86400 or m.offline < 1000000000) then
            tsOk = false
        end
    end
    local notifyRes = find(send("C2S_GetGuildSystemNotify", {}), "S2C_GetGuildSystemNotify")
    local logOk = notifyRes and notifyRes.ret == RET.RET_OK and #(notifyRes.notify or {}) >= 2
    -- Permohonan Sekte: 3 slot wish + klaim + peti reward + bantu bot (SurGuildHelp)
    local fragCfg = require("app.config.fragment")
    for slot = 1, 3 do
        send("C2S_AppGuildHelp", {helpNo = slot, helpId = 11500 + slot})
        send("C2S_UseGuildHelp", {helpNo = slot})
    end
    local hrOut = send("C2S_GuildHelpReward", {})
    local hr = find(hrOut, "S2C_GuildHelpReward")
    local ugAfterHr = find(hrOut, "S2C_GetUserGuild")
    local hr2 = find(send("C2S_GuildHelpReward", {}), "S2C_GuildHelpReward")
    local ghRes = find(send("C2S_GetGuildHelp", {}), "S2C_GetGuildHelp")
    local botHelpUid = nil
    local allFragValid = true
    for _, entry in ipairs((ghRes and ghRes.members) or {}) do
        for _, hb in ipairs(entry.help_base or {}) do
            if not fragCfg.get(hb.help_id) then allFragValid = false end
        end
        if not botHelpUid and entry.member and entry.member.uid ~= acc32.uid and entry.help_base and #entry.help_base > 0 then
            botHelpUid = entry.member.uid
        end
    end
    local surOut = botHelpUid and send("C2S_SurGuildHelp", {uid = botHelpUid, helpNo = 1}) or {}
    local sur = find(surOut, "S2C_SurGuildHelp")
    local gbAfter = find(surOut, "S2C_GetGuildBase")
    local helpOk = allFragValid and hr and hr.ret == RET.RET_OK and #(hr.award or {}) > 0
                   and ugAfterHr and ugAfterHr.user_guild and ugAfterHr.user_guild.get_help_reward == 1
                   and hr2 and hr2.ret ~= RET.RET_OK
                   and sur and sur.ret == RET.RET_OK
                   and gbAfter and gbAfter.guild and (gbAfter.guild.daily_total_exp or 0) > 0
                   and #(gbAfter.guild.daily_part_count or {}) > 0
    check(openRivals >= 10 and trimmedOk and tsOk and logOk and helpOk,
        "16.2: Guild (QA-C01 rival terbuka, trim nama, timestamp offline valid, Log real-time, GuildHelpReward & SurGuildHelp)",
        string.format("openRivals=%d trim=%s ts=%s log=%s help=%s", openRivals, tostring(trimmedOk), tostring(tsOk), tostring(logOk), tostring(helpOk)))

    -- 16.3 Funds (Bonus Universal real-time & Buy Luxury push S2C_BuyFundTicket) + PetTower (Dana Pet Realm)
    local ptFlush = find(fl32, "S2C_GetPetTowerData")
    local ptReq = find(send("C2S_GetPetTowerData", {need_friend = 0}), "S2C_GetPetTowerData")
    local ptOk = ptFlush and ptFlush.ret == RET.RET_OK and ptFlush.pt_data and (ptFlush.pt_data.total_count or 0) > 0
                 and ptReq and ptReq.ret == RET.RET_OK and ptReq.pt_data and (ptReq.pt_data.chapter or 0) >= 1
    local fundCfg = require("app.config.fund_config")
    local fuliId = nil
    for i = 1, fundCfg.length() do
        local row = fundCfg.indexOf(i)
        if row and row.fund_config == 2 then fuliId = row.id break end
    end
    local gsaOut = fuliId and send("C2S_GainServerAward", {id = fuliId}) or {}
    local gsa = find(gsaOut, "S2C_GainServerAward")
    local gfiPush = find(gsaOut, "S2C_GetFundsInfo")
    local hasFuliInRec = false
    for _, f in ipairs((gfiPush and gfiPush.funds) or {}) do
        for _, rid in ipairs(f.fund_free_record or {}) do
            if rid == fuliId then hasFuliInRec = true end
        end
    end
    local gsa2 = fuliId and find(send("C2S_GainServerAward", {id = fuliId}), "S2C_GainServerAward") or nil
    local fgCfg = require("app.config.fund_group")
    local payIdFund = fgCfg and fgCfg.length() > 0 and fgCfg.indexOf(1).pay_value or nil
    local RHPay = require("app.offline.handlers.RechargeHandler")
    local buyFundOk = false
    if payIdFund and RHPay and RHPay.purchase then
        local preCap = #ALL_S2C
        local captured = {}
        local origPush = G_OfflineRouter.push
        G_OfflineRouter.push = function(self, mid, body, opts)
            table.insert(captured, {mid = mid, body = body})
            return origPush(self, mid, body, opts)
        end
        local okP, payMod = pcall(require, "app.config.pay")
        local payRow = (okP and payMod and payMod.get and payMod.get(payIdFund)) or {id = payIdFund, rmb = 98, gold = 980}
        pcall(RHPay.purchase, G_OfflineRouter, acc32, payRow, {skipVoucher = true})
        G_OfflineRouter.push = origPush
        for _, p in ipairs(captured) do
            if p.mid == MessageIDConst.ID_S2C_BuyFundTicket then buyFundOk = true end
        end
    end
    check(ptOk and gsa and gsa.ret == RET.RET_OK and hasFuliInRec and gsa2 and gsa2.ret ~= RET.RET_OK and buyFundOk,
        "16.3: Dana (Bonus Universal push fund_free_record, Buy Luxury push S2C_BuyFundTicket) & PetTower aktif",
        string.format("pt=%s fuli=%s rec=%s buyPush=%s", tostring(ptOk), tostring(gsa and gsa.ret), tostring(hasFuliInRec), tostring(buyFundOk)))

    -- 16.4 Shop 66 Tab 1, Mail Klaim Semua + Anti-Spam 3301, Dinner push, DrawingVote, Bot Inspect
    local s66 = find(send("C2S_GetShopInfo", {shop_id = 66}), "S2C_GetShopInfo")
    local buy66 = find(send("C2S_BuyShopGoods", {shop_id = 66, goods_id = 7000, buy_count = 1, buy_type = 1}), "S2C_BuyShopGoods")
    local shop66Ok = s66 and s66.ret == RET.RET_OK and buy66 and buy66.ret == RET.RET_OK
    -- Dinner push on C2S_Flush
    local dinnerPush = find(fl32, "S2C_GetActDinner")
    local dinnerOk = dinnerPush and dinnerPush.ret == RET.RET_OK and #(dinnerPush.dinner or {}) >= 1
    -- Mail anti-spam 3301 + Klaim Semua
    acc32.stamina_bank_seconds = 7200
    MH.ensureDailyMails(acc32, {silent = true})
    acc32.stamina_bank_seconds = 7200
    MH.ensureDailyMails(acc32, {silent = true})
    local ovCnt = 0
    for _, m in ipairs(Mail.list(acc32)) do
        if not m.deal and m.mid == Mail.MID_OVERFLOW then ovCnt = ovCnt + 1 end
    end
    local mailAllRes = find(send("C2S_ProcessAllMail", {ids = {}}), "S2C_ProcessAllMail")
    local mailOk = ovCnt <= 1 and mailAllRes and mailAllRes.ret == RET.RET_OK and Mail.unclaimedCount(acc32) == 0
    -- DrawingVote
    local v1 = find(send("C2S_DrawingVote", {vote = {id = 1101, score = 4}}), "S2C_DrawingVote")
    local vl = find(send("C2S_DrawingVoteList", {}), "S2C_DrawingVoteList")
    local voteFound = false
    for _, it in ipairs((vl and vl.votes) or {}) do
        if it.id == 1101 and it.score == 4 then voteFound = true end
    end
    local voteOk = v1 and v1.ret == RET.RET_OK and voteFound
    -- Bot Inspect
    local botUid = ODB.makeBotUid(32, 1)
    local det = find(send("C2S_GetUserDetailInfo", {user_id = botUid, param = 0, isPeek = false}), "S2C_GetUserDetailInfo")
    local uDet = det and det.user
    local inspectOk = det and det.ret == RET.RET_OK and uDet
                      and (uDet.region_star or 0) > 0
                      and #(uDet.active_photo or {}) > 0
                      and (uDet.tower_level or 0) > 0
                      and (uDet.pet_tower_level or 0) > 0
    check(shop66Ok and dinnerOk and mailOk and voteOk and inspectOk,
        "16.4: Shop 66 Tab 1, Dinner push, Mail Klaim Semua + Anti-Spam 3301, DrawingVote, Bot Inspect",
        string.format("s66=%s din=%s mail=%s(ov=%d) vote=%s insp=%s",
            tostring(shop66Ok), tostring(dinnerOk), tostring(mailOk), ovCnt, tostring(voteOk), tostring(inspectOk)))
end)()

-- ============================================================================
-- PLAN FIX 17: Carry-Over QA-B04/B05/B06 + Aktivasi Penuh Seluruh Menu Endgame
--              (Spirit/Mount, Yuling/Pet/Titah Langit, Sihir, Kartu Godlike,
--               Sukma, Artefak Purba, Pusaka Langit, Talenta) & Isolasi SEA-1
-- ============================================================================
;(function()
    section("Plan Fix 17: Carry-Over QA-B04..B06 + Seluruh Menu Endgame & C2S/S2C + Isolasi SEA-1")
    local RET = MessageErrorConst
    local Seeder = require("app.offline.OfflineEndgameSeeder")
    local EG = require("app.offline.handlers.EndgameSystemsHandler")

    Seeder.ensureTestServers(G_OfflineDB)
    G_OfflineDB:setSelectedSlot(32, 1)
    send("C2S_Login", {token = ODB.makeLoginToken(32, 1), sid = 32})
    local fl32 = send("C2S_Flush", {})
    local acc32 = G_OfflineDB:getCurrentAccount()
    check(acc32 ~= nil and acc32.server_id == 32, "17.0: Login TEST-32 sukses untuk verifikasi PLAN 17")

    -- 17.1 Carry-Over QA-B04 (Equipment.imprint.imprints) & QA-B06 (Equipment.r_level <= 38 & DetailInfo)
    local eqPush = find(fl32, "S2C_GetEquipment")
    local eqRefineCfg = require("app.config.equipment_refine")
    local eqCfg = require("app.config.equipment")
    local imprintOk, refineOk = true, true
    local eqCount = 0
    for _, eq in ipairs((eqPush and eqPush.equipments) or {}) do
        eqCount = eqCount + 1
        if type(eq.imprint) ~= "table" or type(eq.imprint.imprints) ~= "table" then
            imprintOk = false
        end
        local row = eqCfg.get(eq.base_id)
        if row and (eq.r_level or 0) > 0 then
            if not eqRefineCfg.get(eq.r_level, row.refine_templet) then
                refineOk = false
            end
        end
    end
    check(eqCount > 0 and imprintOk and refineOk,
        "17.1: QA-B04 Equipment menyertakan imprint.imprints & QA-B06 r_level valid di equipment_refine",
        string.format("eqCount=%d imprintOk=%s refineOk=%s", eqCount, tostring(imprintOk), tostring(refineOk)))

    -- 17.2 Verifikasi seluruh push C2S_Flush endgame pada TEST-32
    local expectedPushes = {
        "S2C_GetMountInfo",
        "S2C_GetMountDrawInfo",
        "S2C_GetMountEquipmentInfo",
        "S2C_AlchemyAll",
        "S2C_MountGameInfo",
        "S2C_GetPet",
        "S2C_GetPetFormation",
        "S2C_GetActivePetPhoto",
        "S2C_GetPetEquipmentInfo",
        "S2C_GetImmortalArtifactInfo",
        "S2C_GetMagicInfo",
        "S2C_GetAvatar",
        "S2C_GetActiveAvatarPhoto",
        "S2C_GetGodSoulInfo",
        "S2C_WizardGetInfo",
        "S2C_GetSupremeTreasure",
        "S2C_GetSilkbag",
        "S2C_GetPetTowerData",
        "S2C_GetActDinner",
    }
    local missingPushes = {}
    for _, pname in ipairs(expectedPushes) do
        if not find(fl32, pname) then
            table.insert(missingPushes, pname)
        end
    end
    local mDraw = find(fl32, "S2C_GetMountDrawInfo")
    local petPush = find(fl32, "S2C_GetPet")
    local iaPush = find(fl32, "S2C_GetImmortalArtifactInfo")
    local mgPush = find(fl32, "S2C_GetMagicInfo")
    local avPush = find(fl32, "S2C_GetAvatar")
    local gsPush = find(fl32, "S2C_GetGodSoulInfo")
    local wzPush = find(fl32, "S2C_WizardGetInfo")
    local stPush = find(fl32, "S2C_GetSupremeTreasure")
    local sbPush = find(fl32, "S2C_GetSilkbag")
    check(#missingPushes == 0
          and mDraw and mDraw.mount_draw_mgr and #(mDraw.mount_draw_mgr.wish or {}) >= 1
          and petPush and #(petPush.pets or {}) > 0
          and iaPush and #(iaPush.artifacts or {}) > 0
          and mgPush and #(mgPush.magics or {}) > 0
          and avPush and #(avPush.avatars or {}) > 0
          and gsPush and #(gsPush.godSoulInfos or {}) > 0
          and wzPush and wzPush.wizard_mgr and #(wzPush.wizard_mgr.wizards or {}) > 0
          and stPush and #(stPush.treasures or {}) > 0
          and sbPush and #(sbPush.silkbags or {}) > 0,
        "17.2: C2S_Flush TEST-32 mem-push seluruh 19 paket endgame dengan data valid & non-kosong",
        #missingPushes > 0 and ("missing=" .. table.concat(missingPushes, ",")) or "all_present")

    -- 17.3A Spirit / Mount / MountGame / MountDraw / MountBox / Alchemy
    local rMg = find(send("C2S_MountGameInfo", {}), "S2C_MountGameInfo")
    local rAfkT = find(send("C2S_MountGameAfksTime", {}), "S2C_MountGameAfksTime")
    local rAfkA = find(send("C2S_MountGameAfkAward", {view = false, gameID = 101}), "S2C_MountGameAfkAward")
    local rQpk = find(send("C2S_MountGameQuickPk", {stage = 1, gameID = 101, level = 1}), "S2C_MountGameQuickPk")
    local rWish = find(send("C2S_SetWishMount", {wishPool = 1, wishMount = 8501}), "S2C_SetWishMount")
    local rDraw = find(send("C2S_MountDraw", {draw_times = 1, draw_pool = 1, recycle_tag = false}), "S2C_MountDraw")
    local rBoxOut = send("C2S_GetMountBoxData", {})
    local rBox = find(rBoxOut, "S2C_NotifyMountBoxData")
    local rClickBox = find(send("C2S_ClickCellByMountBox", {actID = 1, cellID = 1}), "S2C_ClickCellByMountBox")
    local rAlc = find(send("C2S_AlchemySurprise", {mode = 1}), "S2C_AlchemySurprise")
    local mPush = find(fl32, "S2C_GetMountInfo")
    local firstMountId = mPush and mPush.mount_mgr and mPush.mount_mgr.mounts and mPush.mount_mgr.mounts[1] and mPush.mount_mgr.mounts[1].id or 0
    local rMUp = firstMountId > 0 and find(send("C2S_MountUpgradeLevel", {id = firstMountId, materials = {}}), "S2C_MountUpgradeLevel") or nil
    local rMEvo = firstMountId > 0 and find(send("C2S_MountEvolutionUpgrade", {id = firstMountId, mount_ids = {}}), "S2C_MountEvolutionUpgrade") or nil
    check(rMg and rMg.ret == RET.RET_OK
          and rAfkT and rAfkT.ret == RET.RET_OK
          and rAfkA and rAfkA.ret == RET.RET_OK
          and rQpk and rQpk.ret == RET.RET_OK
          and rWish and rWish.ret == RET.RET_OK
          and rDraw and rDraw.ret == RET.RET_OK
          and rBox and rBox.data and (rBox.data.curLayer or 0) >= 1
          and rClickBox and rClickBox.ret == RET.RET_OK
          and rAlc and rAlc.ret == RET.RET_OK
          and rMUp and rMUp.ret == RET.RET_OK
          and rMEvo and rMEvo.ret == RET.RET_OK,
        "17.3A: Spirit/Mount (MountGame, MountDraw, MountBox/Paradise, Alchemy, Upgrade & Evolution) RET_OK")

    -- 17.3B Yuling: Holy Pet & Titah Langit (ImmortalArtifact)
    local firstIaId = iaPush and iaPush.artifacts and iaPush.artifacts[1] and iaPush.artifacts[1].id or 10601
    local rIaUnl = find(send("C2S_ImmortalArtifactUnlock", {artifact_id = firstIaId}), "S2C_ImmortalArtifactUnlock")
    local rIaUpg = find(send("C2S_ImmortalArtifactUpgrade", {artifact_id = firstIaId}), "S2C_ImmortalArtifactUpgrade")
    local rIaEq = find(send("C2S_ImmortalArtifactEquip", {artifact_equips = {{Key = 1, Value = firstIaId}}}), "S2C_ImmortalArtifactEquip")
    local rPetGly = find(send("C2S_PetGlyphLvUp", {up_ten = false}), "S2C_PetGlyphLvUp")
    local rPetEqDr = find(send("C2S_DrawPetEquipment", {times = 1}), "S2C_DrawPetEquipment")
    local firstPetId = petPush and petPush.pets and petPush.pets[1] and petPush.pets[1].id or 0
    local rPetTeam = firstPetId > 0 and find(send("C2S_PetOnTeam", {pet_id = firstPetId, pos = 1}), "S2C_PetOnTeam") or nil
    local rPetPhoto = find(send("C2S_ActivePetPhoto", {id = 101}), "S2C_ActivePetPhoto")
    check(rIaUnl and rIaUnl.ret == RET.RET_OK
          and rIaUpg and rIaUpg.ret == RET.RET_OK
          and rIaEq and rIaEq.ret == RET.RET_OK
          and rPetGly and rPetGly.ret == RET.RET_OK
          and rPetEqDr and rPetEqDr.ret == RET.RET_OK
          and rPetTeam and rPetTeam.ret == RET.RET_OK
          and rPetPhoto and rPetPhoto.ret == RET.RET_OK,
        "17.3B: Yuling (ImmortalArtifact Unlock/Upgrade/Equip, PetOnTeam/ActivePetPhoto/Glyph/PetEquip) RET_OK")

    -- 17.3C Sihir (Spells/Magic) + 17.3D Kartu Godlike (Avatar/Henshin)
    local rActH = find(send("C2S_GetActHero", {}), "S2C_GetActHero")
    local firstMagicId = mgPush and mgPush.magics and mgPush.magics[1] and mgPush.magics[1].base_id or 2401
    local rMSt = find(send("C2S_MagicStudy", {magic_baseId = firstMagicId}), "S2C_MagicStudy")
    local rMUpg = find(send("C2S_MagicUpgrade", {magic_baseId = firstMagicId}), "S2C_MagicUpgrade")
    local rMEq = find(send("C2S_MagicEquip", {hero_baseId = acc32.role.base_id, magic_baseId = firstMagicId, magic_slot = 1}), "S2C_MagicEquip")
    local rMClr = find(send("C2S_MagicClear", {hero_baseId = acc32.role.base_id, magic_baseId = firstMagicId, magic_slot = 1}), "S2C_MagicClear")
    local firstAvId = avPush and avPush.avatars and avPush.avatars[1] and avPush.avatars[1].id or 0
    local rAvEq = firstAvId > 0 and find(send("C2S_EquipAvatar", {avatar_id = firstAvId}), "S2C_EquipAvatar") or nil
    local rAvEnh = firstAvId > 0 and find(send("C2S_EnhanceAvatar", {avatar_id = firstAvId}), "S2C_EnhanceAvatar") or nil
    local rAvPh = find(send("C2S_ActiveAvatarPhoto", {id = 101}), "S2C_ActiveAvatarPhoto")
    check(rActH and rActH.ret == RET.RET_OK and #(rActH.base_ids or {}) > 0
          and rMSt and rMSt.ret == RET.RET_OK
          and rMUpg and rMUpg.ret == RET.RET_OK
          and rMEq and rMEq.ret == RET.RET_OK
          and rMClr and rMClr.ret == RET.RET_OK
          and rAvEq and rAvEq.ret == RET.RET_OK
          and rAvEnh and rAvEnh.ret == RET.RET_OK
          and rAvPh and rAvPh.ret == RET.RET_OK,
        "17.3C-D: Sihir (GetActHero/Study/Upgrade/Equip/Clear) & Kartu Godlike (Equip/Enhance/Photo) RET_OK")

    -- 17.3E Sukma (GodSoul) + 17.3F Artefak Purba (Wizard) + 17.3G Talenta (ExchangeSilkbag) & Pusaka Langit
    local firstGsId = gsPush and gsPush.godSoulInfos and gsPush.godSoulInfos[1] and gsPush.godSoulInfos[1].id or 0
    local rGsEq = firstGsId > 0 and find(send("C2S_GodSoulEquip", {equipInfo = {{position = 1, slot = 1, id = firstGsId}}, type = 0}), "S2C_GodSoulEquip") or nil
    local rGsUp = firstGsId > 0 and find(send("C2S_GodSoulUpgrade", {id = firstGsId}), "S2C_GodSoulUpgrade") or nil
    local rGsBl = firstGsId > 0 and find(send("C2S_GodSoulBlessEquip", {soul_id = firstGsId, bless_pos = 1, bless_slot = 1}), "S2C_GodSoulBlessEquip") or nil
    local rGsBlC = firstGsId > 0 and find(send("C2S_GodSoulBlessClear", {soul_id = firstGsId}), "S2C_GodSoulBlessClear") or nil
    local rGsClr = firstGsId > 0 and find(send("C2S_GodSoulClear", {id = firstGsId}), "S2C_GodSoulClear") or nil
    local firstWId = wzPush and wzPush.wizard_mgr and wzPush.wizard_mgr.wizards and wzPush.wizard_mgr.wizards[1] and wzPush.wizard_mgr.wizards[1].base_id or 1
    local firstWeId = wzPush and wzPush.wizard_mgr and wzPush.wizard_mgr.wizard_equipments and wzPush.wizard_mgr.wizard_equipments[1] and wzPush.wizard_mgr.wizard_equipments[1].id or 0
    local rWzAct = find(send("C2S_WizardActive", {wizard_base_id = firstWId}), "S2C_WizardActive")
    local rWzOn = firstWeId > 0 and find(send("C2S_WizardTakeOnEquipment", {wizard_base_id = firstWId, equipment_id = {firstWeId}}), "S2C_WizardTakeOnEquipment") or nil
    local rWzUp = firstWeId > 0 and find(send("C2S_WizardEquipmentLevelUp", {equipment_id = firstWeId}), "S2C_WizardEquipmentLevelUp") or nil
    local rWzOff = firstWeId > 0 and find(send("C2S_WizardTakeOffEquipment", {wizard_base_id = firstWId, equipment_id = {firstWeId}}), "S2C_WizardTakeOffEquipment") or nil
    local firstSbId = sbPush and sbPush.silkbags and sbPush.silkbags[1] and sbPush.silkbags[1].id or 0
    local rSbEq = firstSbId > 0 and find(send("C2S_EquipSilkbag", {pos = 1, index = 1, silkbag_id = firstSbId}), "S2C_EquipSilkbag") or nil
    local rSbEx = find(send("C2S_ExchangeSilkbag", {pos1 = 1, slot1 = 1, pos2 = 2, slot2 = 1, exchange_all = false}), "S2C_ExchangeSilkbag")
    local rSupGet = find(send("C2S_GetSupremeTreasure", {}), "S2C_GetSupremeTreasure")
    check(rGsEq and rGsEq.ret == RET.RET_OK
          and rGsUp and rGsUp.ret == RET.RET_OK
          and rGsBl and rGsBl.ret == RET.RET_OK
          and rGsBlC and rGsBlC.ret == RET.RET_OK
          and rGsClr and rGsClr.ret == RET.RET_OK
          and rWzAct and rWzAct.ret == RET.RET_OK
          and rWzOn and rWzOn.ret == RET.RET_OK
          and rWzUp and rWzUp.ret == RET.RET_OK
          and rWzOff and rWzOff.ret == RET.RET_OK
          and rSbEq and rSbEq.ret == RET.RET_OK
          and rSbEx and rSbEx.ret == RET.RET_OK
          and rSupGet and rSupGet.ret == RET.RET_OK,
        "17.3E-G: Sukma (GodSoul), Artefak Purba (Wizard), Talenta (Silkbag Exchange), & Pusaka Langit RET_OK")

    -- 17.4 Isolasi mutlak SEA-1 setelah login TEST-32 (Flush kosong bersih tanpa kebocoran data endgame)
    G_OfflineDB:setSelectedSlot(1, 7)
    send("C2S_Login", {token = ODB.makeLoginToken(1, 7), sid = 1})
    send("C2S_Create", {name = "Clean17", type = 1, is_skip = true})
    local flClean = send("C2S_Flush", {})
    local accClean = G_OfflineDB:getCurrentAccount()
    local cPet = find(flClean, "S2C_GetPet")
    local cIa = find(flClean, "S2C_GetImmortalArtifactInfo")
    local cAv = find(flClean, "S2C_GetAvatar")
    local cGs = find(flClean, "S2C_GetGodSoulInfo")
    local cWz = find(flClean, "S2C_WizardGetInfo")
    local cSb = find(flClean, "S2C_GetSilkbag")
    local cSt = find(flClean, "S2C_GetSupremeTreasure")
    check(accClean and accClean.server_id == 1 and (accClean.role.level or 1) == 1
          and cPet and #(cPet.pets or {}) == 0
          and cIa and #(cIa.artifacts or {}) == 0
          and cAv and #(cAv.avatars or {}) == 0
          and cGs and #(cGs.godSoulInfos or {}) == 0
          and cWz and cWz.wizard_mgr and #(cWz.wizard_mgr.wizards or {}) == 0
          and cSb and #(cSb.silkbags or {}) == 0
          and cSt and #(cSt.treasures or {}) == 0
          and EG.endgameBonusPct(accClean) == 0,
        "17.4: Isolasi SEA-1 mutlak — C2S_Flush endgame kosong bersih tanpa kebocoran data TEST-32")
end)()

-- ============================================================================
-- PLAN FIX 18: AKTIVASI FITUR ENDGAME PERMANEN TERSEMBUNYI
--   RoleFly CP sync, HeroAscension, EquipmentAwaken/GoldenMap, Instrument,
--   Keepsake, FairyArray, BattleSoulDraw, GemMaze, SoulTower, WizardTrial,
--   EinherjarTower, Theatre, Library, Crusade, FairBattle, PeakPvp,
--   GuildWar/GuildDungeon, AssistantShop, HomeInvite + Isolasi SEA-1/DEV-31
-- ============================================================================
;(function()
    section("Plan Fix 18: 31+ C2S Endgame Permanen + Seeder v4 + Isolasi SEA-1/DEV-31")
    local RET = MessageErrorConst
    local Seeder = require("app.offline.OfflineEndgameSeeder")

    -- Login TEST-32 (Seeder v4 otomatis)
    Seeder.ensureTestServers(G_OfflineDB)
    G_OfflineDB:setSelectedSlot(32, 1)
    send("C2S_Login", {token = ODB.makeLoginToken(32, 1), sid = 32})
    local fl32 = send("C2S_Flush", {})
    local acc32 = G_OfflineDB:getCurrentAccount()

    -- 18.1 Push Flush baru: S2C_GetInstrument, S2C_GetKeepsakeInfo, S2C_GetKeepsakeSuitInfo
    local instPush = find(fl32, "S2C_GetInstrument")
    local ksPush = find(fl32, "S2C_GetKeepsakeInfo")
    local kssPush = find(fl32, "S2C_GetKeepsakeSuitInfo")
    check(instPush and #(instPush.instruments or {}) > 0
          and ksPush and #(ksPush.info or {}) > 0
          and kssPush ~= nil,
        "18.1: C2S_Flush TEST-32 mem-push S2C_GetInstrument, S2C_GetKeepsakeInfo (>0), & S2C_GetKeepsakeSuitInfo")

    -- 18.2 RoleFly CP sync + HeroAscension (30790/30792/30794) + EquipmentAwaken (30820) + GoldenMap (38150/38152/38154)
    local cpBeforeRf = acc32.role.power
    local rRfT = find(send("C2S_RoleFlyTrain", {one_key = false}), "S2C_RoleFlyTrain")
    local rRfU = find(send("C2S_RoleFlyUpgrade", {}), "S2C_RoleFlyUpgrade")
    local rRfP = find(send("C2S_RoleFlyPractice", {objects = {}}), "S2C_RoleFlyPractice")
    check(rRfT and rRfT.ret == RET.RET_OK and rRfU and rRfU.ret == RET.RET_OK
          and rRfP and rRfP.ret == RET.RET_OK and acc32.role.power >= cpBeforeRf,
        "18.2A: RoleFly Train/Upgrade/Practice RET_OK & sinkronisasi CP")

    local mainHeroId = acc32.modules.formation.hero_ids[1]
    local rAsc1 = find(send("C2S_HeroAscension", {hero_id = mainHeroId}), "S2C_HeroAscension")
    local rAsc5 = find(send("C2S_HeroFiveAscension", {hero_id = mainHeroId}), "S2C_HeroFiveAscension")
    local rAscF = find(send("C2S_HeroFastAscension", {hero_id = mainHeroId}), "S2C_HeroFastAscension")
    local mainH = acc32.modules.heroes.list[tostring(mainHeroId)]
    check(rAsc1 and rAsc1.ret == RET.RET_OK and rAsc5 and rAsc5.ret == RET.RET_OK
          and rAscF and rAscF.ret == RET.RET_OK and (mainH.ascension_id or 0) >= 1,
        "18.2B: HeroAscension / FiveAscension / FastAscension RET_OK & menaikkan ascension_id")

    local rGmInfo = find(send("C2S_GetGoldenMapInfo", {}), "S2C_GetGoldenMapInfo")
    local rGmAct = find(send("C2S_GoldenMapActive", {id = 7}), "S2C_GoldenMapActive")
    local rGmUp = find(send("C2S_UpgradeGoldenMapLevel", {id = 1}), "S2C_UpgradeGoldenMapLevel")
    -- Test EquipmentAwaken pada equipment yang punya awaken_id
    local eqMod = require("app.config.equipment")
    local awakenBase = 0
    for i = 1, eqMod.length() do
        local row = eqMod.indexOf(i)
        if row and (row.awaken_id or 0) > 0 and eqMod.get(row.awaken_id) then
            awakenBase = row.id
            break
        end
    end
    local eqAwkOk = true
    if awakenBase > 0 then
        local Inv = require("app.offline.OfflineInventory")
        local testEq = Inv.createEquipment(acc32, awakenBase)
        local rEqAwk = find(send("C2S_EquipmentAwaken", {id = testEq.id, material_equipment = {}, materials = {}, eq_material_num = 0}), "S2C_EquipmentAwaken")
        eqAwkOk = (rEqAwk and rEqAwk.ret == RET.RET_OK and testEq.base_id == eqMod.get(awakenBase).awaken_id) == true
    end
    check(rGmInfo and rGmInfo.ret == RET.RET_OK and #(rGmInfo.goldens or {}) >= 6
          and rGmAct and rGmAct.ret == RET.RET_OK
          and rGmUp and rGmUp.ret == RET.RET_OK
          and eqAwkOk,
        "18.2C: EquipmentAwaken & GoldenMap (GetInfo/Active/Upgrade) RET_OK")

    -- 18.3 Instrument (Artefak) & Keepsake (Pusaka/Jimat)
    local rInAdd = find(send("C2S_AddFightInstrument", {pos = 1}), "S2C_AddFightInstrument")
    local rInUp = find(send("C2S_InstrumentUpLevel", {hero_id = mainHeroId, cfg = true}), "S2C_InstrumentUpLevel")
    local rInSt = find(send("C2S_InstrumentStarLevelUp", {instrument_id = instPush.instruments[1].id}), "S2C_InstrumentStarLevelUp")
    local rInBrk = find(send("C2S_InstrumentBreak", {heroID = mainHeroId, breakID = 1, awards = {}}), "S2C_InstrumentBreak")
    local rInGold = find(send("C2S_InstrumentUpgradeGold", {heroID = mainHeroId}), "S2C_InstrumentUpgradeGold")
    local rInEqA = find(send("C2S_InstrumentEquipActive", {hero_id = mainHeroId}), "S2C_InstrumentEquipActive")
    local rInEqD = find(send("C2S_InstrumentEquipDraw", {hero_id = mainHeroId}), "S2C_InstrumentEquipDraw")
    local rInEqR = find(send("C2S_InstrumentEquipReplace", {hero_id = mainHeroId, is_decompose_old_equip = false}), "S2C_InstrumentEquipReplace")
    check(rInAdd and rInAdd.ret == RET.RET_OK
          and rInUp and rInUp.ret == RET.RET_OK
          and rInSt and rInSt.ret == RET.RET_OK
          and rInBrk and rInBrk.ret == RET.RET_OK
          and rInGold and rInGold.ret == RET.RET_OK
          and rInEqA and rInEqA.ret == RET.RET_OK
          and rInEqD and rInEqD.ret == RET.RET_OK
          and rInEqR and rInEqR.ret == RET.RET_OK,
        "18.3A: Instrument (Add/UpLevel/Star/Break/UpgradeGold) & InstrumentEquip (Active/Draw/Replace) RET_OK")

    local firstKs = ksPush.info[1]
    local rKsEq = find(send("C2S_KeepsakeEquip", {id = firstKs.id, hero_id = mainHeroId, slot = 0}), "S2C_KeepsakeEquip")
    local rKsUp = find(send("C2S_KeepsakeUpgrade", {id = firstKs.id, res_num = 100, up_level = 1}), "S2C_KeepsakeUpgrade")
    local rKsLk = find(send("C2S_KeepsakeLock", {id = firstKs.id}), "S2C_KeepsakeLock")
    local rKsRf = find(send("C2S_KeepsakeRefine", {keepsake_id = firstKs.id}), "S2C_KeepsakeRefine")
    local rKsAw = find(send("C2S_KeepsakeAwaken", {keepsake_id = firstKs.id}), "S2C_KeepsakeAwaken")
    local rKsSC = find(send("C2S_KeepsakeSuitCreate", {equip_pos = tostring(firstKs.id) .. "-0-0-0", suit_name = "SetQA"}), "S2C_KeepsakeSuitCreate")
    local rKsSE = rKsSC and find(send("C2S_KeepsakeSuitEquip", {suit_id = rKsSC.suit_id, hero_id = mainHeroId}), "S2C_KeepsakeSuitEquip") or nil
    local rKsClr = find(send("C2S_KeepsakeClear", {hero_id = mainHeroId, slot = 0, clear_all = false}), "S2C_KeepsakeClear")
    check(rKsEq and rKsEq.ret == RET.RET_OK
          and rKsUp and rKsUp.ret == RET.RET_OK
          and rKsLk and rKsLk.ret == RET.RET_OK
          and rKsRf and rKsRf.ret == RET.RET_OK
          and rKsAw and rKsAw.ret == RET.RET_OK
          and rKsSC and rKsSC.ret == RET.RET_OK
          and rKsSE and rKsSE.ret == RET.RET_OK
          and rKsClr and rKsClr.ret == RET.RET_OK,
        "18.3B: Keepsake (Equip/Upgrade/Lock/Refine/Awaken/SuitCreate/SuitEquip/Clear) RET_OK")

    -- 18.4 FairyArray & BattleSoulDraw
    local rFaGet = find(send("C2S_GetFairyArray", {}), "S2C_GetFairyArray")
    local rFaUp = find(send("C2S_FairyArrayUpgrade", {id = 1}), "S2C_FairyArrayUpgrade")
    local rFaClr = find(send("C2S_FairyArrayResInfoClear", {}), "S2C_FairyArrayResInfoClear")
    local rBsdGet = find(send("C2S_GetBattleSoulDrawInfo", {}), "S2C_GetBattleSoulDrawInfo")
    local rBsdSet = find(send("C2S_SetBattleSoulDraw", {base_id = 8102}), "S2C_SetBattleSoulDraw")
    local rBsdDo = find(send("C2S_DrawBattleSoul", {times = 5, is_first_meet = false}), "S2C_DrawBattleSoul")
    check(rFaGet and rFaGet.ret == RET.RET_OK and #(rFaGet.fairy_arrays or {}) > 0
          and rFaUp and rFaUp.ret == RET.RET_OK
          and rFaClr and rFaClr.ret == RET.RET_OK
          and rBsdGet and rBsdGet.ret == RET.RET_OK
          and rBsdSet and rBsdSet.ret == RET.RET_OK
          and rBsdDo and rBsdDo.ret == RET.RET_OK and #(rBsdDo.awards or {}) == 5,
        "18.4: FairyArray (Get/Upgrade/Clear) & BattleSoulDraw (GetInfo/Set/Draw 5x) RET_OK")

    -- 18.5 Mode PvE Endgame: GemMaze, SoulTower, WizardTrial, EinherjarTower, Theatre, Library, Crusade
    local rMzSc = find(send("C2S_GemMazeEnterScene", {}), "S2C_GemMazeEnterScene")
    local rMzFl = find(send("C2S_GemMazeEnterFloor", {floor = 1}), "S2C_GemMazeEnterFloor")
    local rMzAtk = find(send("C2S_GemMazeAttackMonster", {floor = 1, monster_type = 2, order = 1}), "S2C_GemMazeAttackMonster")
    local rMzBox = find(send("C2S_GemMazeOpenBox", {floor = 1, box = 1}), "S2C_GemMazeOpenBox")
    local rMzAw = find(send("C2S_GemMazeGainFloorAward", {floor = 1}), "S2C_GemMazeGainFloorAward")
    local rMzRep = find(send("C2S_GemMazeGetReportList", {}), "S2C_GemMazeGetReportList")
    local rStInfo = find(send("C2S_SoulTowerGetInfo", {}), "S2C_SoulTowerGetInfo")
    local rStRank = find(send("C2S_SoulTowerGetRank", {}), "S2C_SoulTowerGetRank")
    local rStChal = find(send("C2S_SoulTowerChallenge", {dungeon = 1}), "S2C_SoulTowerChallenge")
    local rWtEnt = find(send("C2S_EnterWizardTrial", {id = 1}), "S2C_EnterWizardTrial")
    local firstWtBoss = rWtEnt and rWtEnt.bosses and rWtEnt.bosses[1] and rWtEnt.bosses[1].id or 101
    local rWtBoss = find(send("C2S_EnterWizardTrialBoss", {boss_id = firstWtBoss}), "S2C_EnterWizardTrialBoss")
    local rWtAtk = find(send("C2S_AttackWizardTrialBoss", {boss_id = firstWtBoss}), "S2C_AttackWizardTrialBoss")
    check(rMzSc and rMzSc.ret == RET.RET_OK and rMzFl and rMzFl.ret == RET.RET_OK
          and rMzAtk and rMzAtk.ret == RET.RET_OK and rMzBox and rMzBox.ret == RET.RET_OK
          and rMzAw and rMzAw.ret == RET.RET_OK and rMzRep and rMzRep.ret == RET.RET_OK
          and rStInfo and rStInfo.ret == RET.RET_OK and rStRank and rStRank.ret == RET.RET_OK
          and rStChal and rStChal.ret == RET.RET_OK
          and rWtEnt and rWtEnt.ret == RET.RET_OK and #(rWtEnt.bosses or {}) > 0
          and rWtBoss and rWtBoss.ret == RET.RET_OK and rWtAtk and rWtAtk.ret == RET.RET_OK,
        "18.5A: GemMaze, SoulTower, & WizardTrial seluruh handler utama RET_OK")

    local rEin = find(send("C2S_GetEinherjarTowerInfo", {}), "S2C_GetEinherjarTowerInfo")
    local rEinM = find(send("C2S_EinherjarTowerAttackMonster", {pos_id = 1, is_quick = false}), "S2C_EinherjarTowerAttackMonster")
    local rEinT = find(send("C2S_EinherjarTowerChallengeTower", {id = 10001}), "S2C_EinherjarTowerChallengeTower")
    local rTh = find(send("C2S_GetTheatreChapterInfo", {}), "S2C_GetTheatreChapterInfo")
    local rThC = find(send("C2S_TheatreChapterChallengeTower", {dungeon_id = 10001}), "S2C_TheatreChapterChallengeTower")
    local rLib = find(send("C2S_LibraryMgrGetInfo", {}), "S2C_LibraryMgrGetInfo")
    local rLibB = find(send("C2S_LibraryStageBattle", {stage_id = 1}), "S2C_LibraryStageBattle")
    local rLibR = find(send("C2S_LibraryStageGetRank", {}), "S2C_LibraryStageGetRank")
    local rCru = find(send("C2S_CrusadeGetData", {}), "S2C_CrusadeGetData")
    local rCruA = find(send("C2S_CrusadeAttackStage", {stageId = 1}), "S2C_CrusadeAttackStage")
    check(rEin and rEin.ret == RET.RET_OK and #(rEin.towers or {}) > 0
          and rEinM and rEinM.ret == RET.RET_OK and rEinT and rEinT.ret == RET.RET_OK
          and rTh and rTh.ret == RET.RET_OK and #(rTh.chapters or {}) > 0
          and rThC and rThC.ret == RET.RET_OK
          and rLib and rLib.ret == RET.RET_OK and rLib.stage_info ~= nil
          and rLibB and rLibB.ret == RET.RET_OK and rLibR and rLibR.ret == RET.RET_OK
          and rCru and rCru.ret == RET.RET_OK and rCru.layer ~= nil
          and rCruA and rCruA.ret == RET.RET_OK,
        "18.5B: EinherjarTower, Theatre, Library, & Crusade seluruh handler utama RET_OK")

    -- 18.6 Mode PvP Endgame: FairBattle & PeakPvp
    local rFbEnt = find(send("C2S_FightsEntrance", {}), "S2C_FightsEntrance")
    local rFbLad = find(send("C2S_FightsLadder", {group = 1}), "S2C_FightsLadder")
    local rFbRec = find(send("C2S_FightsGetRecords", {user_id = acc32.uid, sid = 32}), "S2C_FightsGetRecords")
    local rPpInf = find(send("C2S_PeakPvpInfo", {}), "S2C_PeakPvpInfo")
    local rPpTgt = find(send("C2S_PeakPvpGetTargets", {}), "S2C_PeakPvpGetTargets")
    local rPpRnk = find(send("C2S_PeakPvpGetRank", {}), "S2C_PeakPvpGetRank")
    local rPpChp = find(send("C2S_PeakPvpGetChampion", {}), "S2C_PeakPvpGetChampion")
    local rPpGrp = find(send("C2S_PeakPvpEnterGroup", {}), "S2C_PeakPvpEnterGroup")
    local rPpChl = find(send("C2S_PeakPvpChallenge", {target_uid = 90000001}), "S2C_PeakPvpChallenge")
    check(rFbEnt and rFbEnt.ret == RET.RET_OK and (rFbEnt.season_end_time or 0) > 0
          and rFbLad and rFbLad.ret == RET.RET_OK and #(rFbLad.ladder or {}) > 0
          and rFbRec and rFbRec.ret == RET.RET_OK
          and rPpInf and rPpInf.ret == RET.RET_OK and rPpInf.base ~= nil
          and rPpTgt and rPpTgt.ret == RET.RET_OK and #(rPpTgt.targets or {}) > 0
          and rPpRnk and rPpRnk.ret == RET.RET_OK and #(rPpRnk.items or {}) > 0
          and rPpChp and rPpChp.ret == RET.RET_OK
          and rPpGrp and rPpGrp.ret == RET.RET_OK
          and rPpChl and rPpChl.ret == RET.RET_OK,
        "18.6: FairBattle & PeakPvp (Info/Targets/Rank/Champion/EnterGroup/Challenge) RET_OK + data bot")

    -- 18.7 Sekte Lanjutan (GuildWar & GuildDungeon), AssistantShop, & HomeInvite
    send("C2S_CreateGuild", {name = "GuildP18", icon = 1})
    local rGdGet = find(send("C2S_GetGuildDungeon", {}), "S2C_GetGuildDungeon")
    local rGdBat = find(send("C2S_GuildDungeonBattle", {uid = 88000001}), "S2C_GuildDungeonBattle")
    local rGdRec = find(send("C2S_GetGuildDungeonRecord", {}), "S2C_GetGuildDungeonRecord")
    local rGwEnt = find(send("C2S_GuildWarEnter", {reconn = 0}), "S2C_GuildWarEnter")
    local rGwNod = find(send("C2S_GuildWarGetAllNode", {}), "S2C_GuildWarGetAllNode")
    local rGwAtk = find(send("C2S_GuildWarUserAttack", {attack_type = 1, uid = 0}), "S2C_GuildWarUserAttack")
    local rGwQut = find(send("C2S_GuildWarQuit", {}), "S2C_GuildWarQuit")
    local rAsInf = find(send("C2S_GetMultiBuyShopGoodsInfo", {type = 1}), "S2C_GetMultiBuyShopGoodsInfo")
    local rAsBuy = find(send("C2S_AssistantShopBuy", {buy_fix_goods = {}}), "S2C_AssistantShopBuy")
    local rHmInv = find(send("C2S_GetHomeInviteInfo", {}), "S2C_GetHomeInviteInfo")
    local rHmDel = find(send("C2S_DealHomeInvite", {deal_area = 1, deal_type = 1}), "S2C_DealHomeInvite")
    check(rGdGet and rGdGet.ret == RET.RET_OK and #(rGdGet.dungeons or {}) > 0
          and rGdBat and rGdBat.ret == RET.RET_OK
          and rGdRec and rGdRec.ret == RET.RET_OK and #(rGdRec.dungeon_record or {}) >= 1
          and rGwEnt and rGwEnt.ret == RET.RET_OK
          and rGwNod and rGwNod.ret == RET.RET_OK and #(rGwNod.node_state or {}) > 0
          and rGwAtk and rGwAtk.ret == RET.RET_OK
          and rGwQut and rGwQut.ret == RET.RET_OK
          and rAsInf and rAsInf.ret == RET.RET_OK
          and rAsBuy and rAsBuy.ret == RET.RET_OK
          and rHmInv and rHmInv.ret == RET.RET_OK
          and rHmDel and rHmDel.ret == RET.RET_OK,
        "18.7: GuildDungeon, GuildWar, AssistantShop (37332/37320), & HomeInvite (36620/36622) RET_OK")

    -- 18.8 Anti-Kebocoran SEA-1 & DEV-31 (Seeder v4 tidak boleh bocor!)
    G_OfflineDB:setSelectedSlot(1, 8)
    send("C2S_Login", {token = ODB.makeLoginToken(1, 8), sid = 1})
    send("C2S_Create", {name = "Clean18", type = 1, is_skip = true})
    local flC18 = send("C2S_Flush", {})
    local accC18 = G_OfflineDB:getCurrentAccount()
    local c18Inst = find(flC18, "S2C_GetInstrument")
    local c18Ks = find(flC18, "S2C_GetKeepsakeInfo")
    check(accC18 and accC18.server_id == 1 and (accC18.role.level or 1) == 1
          and G_OfflineDB:isTestEndgameServer(1) == false
          and G_OfflineDB:isTestEndgameServer(31) == false
          and c18Inst and #(c18Inst.instruments or {}) == 0
          and c18Ks and #(c18Ks.info or {}) == 0
          and (accC18.modules.golden_map == nil or next(accC18.modules.golden_map) == nil)
          and (accC18.modules.fairy_array == nil or next(accC18.modules.fairy_array.levels or {}) == nil),
        "18.8: Anti-kebocoran SEA-1 & DEV-31 — Seeder v4 (instruments/keepsakes/fairy_array/golden_map) steril 100%")
end)()

-- =============================================================================
-- PLAN FIX 19: Arena Chase Count, Unified Real-Time Progress Hub, & QA-B07..B09
-- =============================================================================
section("PLAN FIX 19: Arena+Chase, OfflineProgressSync, AimGuide 31/31, Erlang/Day7/Prestasi, & QA-B07..B09")

;(function()
    local RET = MessageErrorConst
    local ODB = G_OfflineDB
    local LH = require("app.offline.handlers.LoginHandler")
    local CH = require("app.offline.handlers.ChaseHandler")
    local AH = require("app.offline.handlers.ArenaAndPvpHandler")
    local Act = require("app.offline.handlers.ActivityAndMiniGameHandler")
    local DE = require("app.offline.handlers.DailyEventHandler")
    local HT = require("app.offline.handlers.HeroAndTeamHandler")
    local Inv = require("app.offline.OfflineInventory")
    local PS = require("app.offline.OfflineProgressSync")

    -- Buat akun baru di server 2 slot 9 dengan is_new_guide = true
    ODB:setSelectedSlot(2, 9)
    send("C2S_Login", {token = ODB.makeLoginToken(2, 9), sid = 2})
    send("C2S_Create", {name = "TesterP19", type = 5, is_skip = false})
    local fl19 = send("C2S_Flush", {})
    local acc19 = ODB:getCurrentAccount()
    acc19.role.is_new_guide = true

    -- 19.6a QA-B07 & QA-B08 pada C2S_Flush
    local homeInit = find(fl19, "S2C_GetHomeInfo")
    local recInit = find(fl19, "S2C_GetRecover")
    local newbieInit = find(fl19, "S2C_GetNewbieRedHeroData")
    local recMap = {}
    for _, rv in ipairs((recInit and recInit.recovers) or {}) do
        recMap[rv.recover_id] = true
    end
    check(homeInit and homeInit.ret == RET.RET_OK and homeInit.game_id == 10000
          and newbieInit and newbieInit.triggered == 1 and #(newbieInit.tasks or {}) == 12
          and recMap[51] and recMap[52] and recMap[53] and recMap[54] and recMap[55] and recMap[169] and recMap[147],
        "19.0: Flush push S2C_GetHomeInfo (QA-B07), S2C_GetNewbieRedHeroData, & semua recover_id 51..55/169/147 (QA-B08)")

    -- 19.1 Arena + Chase Bonus Count (arena.count == 0, chase.func['11'] == 20)
    local aState = AH.state(acc19)
    local cState = CH.syncState(acc19)
    aState.count = 0
    cState.func["11"] = 20
    local listArena = AH.view(acc19.server_id)
    local targetRank = nil
    for rk, uid in ipairs(listArena) do
        if uid ~= acc19.uid and rk > 20 then
            targetRank = rk
            break
        end
    end
    local outA1 = send("C2S_ChallengeArena", {rank = targetRank, num = 1})
    local repA1 = find(outA1, "S2C_ChallengeArena")
    local chNotif1 = find(outA1, "S2C_ChaseStateNotify")
    local chaseAfter1 = CH.getFuncCount(acc19, 11)
    local outA5 = send("C2S_ChallengeArena", {rank = targetRank, num = 5})
    local repA5 = find(outA5, "S2C_ChallengeArena")
    local chNotif5 = find(outA5, "S2C_ChaseStateNotify")
    local chaseAfter5 = CH.getFuncCount(acc19, 11)
    aState.count = 0
    cState.func["11"] = 0
    local outA0 = send("C2S_ChallengeArena", {rank = targetRank, num = 1})
    local repA0 = find(outA0, "S2C_ChallengeArena")
    check(repA1 and repA1.ret == RET.RET_OK and chNotif1 ~= nil and chaseAfter1 == 19
          and repA5 and repA5.ret == RET.RET_OK and chNotif5 ~= nil and chaseAfter5 == 14
          and repA0 and repA0.ret ~= RET.RET_OK,
        "19.1a: Arena memakai subsidi Chase saat arena.count==0 (20->19->14 + S2C_ChaseStateNotify) & tolak saat 0+0",
        string.format("c1=%s c5=%s", tostring(chaseAfter1), tostring(chaseAfter5)))

    -- Daily Dungeon memakai subsidi Chase saat remain harian habis
    acc19.role.level = 50
    for _, h in pairs(acc19.modules.heroes.list or {}) do h.level = 50; h.rank_lv = 5 end
    HT.recalcPower(acc19)
    local ddCfg = require("app.config.daily_dungeon")
    local ddRow = ddCfg.indexOf(1)
    local ddMod = acc19.modules.daily_dungeon or {}
    acc19.modules.daily_dungeon = ddMod
    ddMod.day = ODB:getServerDay(acc19.server_id)
    ddMod[tostring(ddRow.type)] = {remain = 0, max_id = 0, first_enter_max_id = 0}
    local ddChaseFid = ({[4] = 5, [1] = 6, [3] = 7, [2] = 8, [7] = 9})[ddRow.type]
    cState.func[tostring(ddChaseFid)] = 4
    local outDD = send("C2S_ExecuteDailyDungeon", {id = ddRow.id, op_type = 1})
    local repDD = find(outDD, "S2C_ExecuteDailyDungeon")
    local ddChaseAfter = CH.getFuncCount(acc19, ddChaseFid)
    check(repDD and repDD.ret == RET.RET_OK and repDD.is_pass and ddChaseAfter == 3 and repDD.remain_count == 3,
        "19.1b: Daily Dungeon memakai subsidi Chase saat remain harian==0 (4->3)", ddChaseAfter)

    -- 19.2 AimGuide Real-Time: 3001 (Pos Eksplorasi Spirit Bangau) & 2023 (Enhance Gear) + 31 require_type
    local ag = acc19.modules.aim_guide or {}
    acc19.modules.aim_guide = ag
    ag.mission_id = 311001 -- require_type=3001, require_value_1=1
    ag.award_state = 0
    ag.value = 0
    PS.recordAimPush(acc19, {mission_id = 311001, award_state = 0, value = 0})
    acc19.modules.artifact = acc19.modules.artifact or {stages = {}}
    local artCfg = require("app.config.artifact").get(1)
    acc19.modules.artifact.stages["1"] = {id = 1, process = artCfg and artCfg.artifact_hp or 100, roles = {0,0,0,0}, passed = false, node_claimed = 0}
    local outArt = send("C2S_ArtifactComplete", {id = 1})
    local repArt = find(outArt, "S2C_ArtifactComplete")
    local aimPushArt = find(outArt, "S2C_NotifyMissionInfo")
    local achPushArt = find(outArt, "S2C_UpdateAchievementInfo")
    local outAimClaim = send("C2S_GetTargetMissionReward", {})
    local repAimClaim = find(outAimClaim, "S2C_GetTargetMissionReward")
    check(repArt and repArt.ret == RET.RET_OK
          and aimPushArt and aimPushArt.mission_id == 311001 and aimPushArt.award_state == 1 and aimPushArt.value == 1
          and achPushArt ~= nil
          and repAimClaim and repAimClaim.ret == RET.RET_OK,
        "19.2a: AimGuide 3001 (Pos Eksplorasi Spirit Bangau) clear real-time tanpa relog + klaim RET_OK")

    -- AimGuide 2023 (8 gear Lv.20) real-time saat upgrade equipment
    ag.mission_id = 140820 -- require_type=2023, v1=8, v2=20
    ag.award_state = 0
    ag.value = 0
    PS.recordAimPush(acc19, {mission_id = 140820, award_state = 0, value = 0})
    local opEq = Inv.newOp(acc19)
    local eqIds = {}
    for i = 1, 8 do
        local e = Inv.createEquipment(acc19, 101, opEq)
        e.level = (i < 8) and 20 or 19
        table.insert(eqIds, e.id)
    end
    Inv.add(acc19, opEq, Inv.TYPE_RESOURCE, Inv.RES_GOLD, 5000000)
    Inv.flush(G_OfflineRouter, opEq)
    local outUpEq = send("C2S_UpgradeEquipment", {id = eqIds[8], times = 1})
    local aimPushEq = find(outUpEq, "S2C_NotifyMissionInfo")
    check(aimPushEq and aimPushEq.mission_id == 140820 and aimPushEq.award_state == 1 and aimPushEq.value >= 8,
        "19.2b: AimGuide 2023 (8 gear Lv.20) push S2C_NotifyMissionInfo real-time saat C2S_UpgradeEquipment")

    -- Evaluasi langsung berbagai require_type AimGuide
    local aimCfg = require("app.config.aim_guide_new2")
    acc19.role.officer_level = 2
    PS.bumpAimStat(acc19, "daily_task_claimed", 5, false)
    PS.bumpAimStat(acc19, "buy_vit", 5, true)
    PS.bumpAimStat(acc19, "buy_spirit", 5, true)
    PS.bumpAimStat(acc19, "spend_spirit", 200, true)
    PS.bumpSweepItem(acc19, 131, 10)
    acc19.modules.artifact_soul = {souls = {["1"] = {id = 1, star = 3, cul_val = 100}}, train_total = 50}
    acc19.modules.tower = {max_layer = 1009, layers = {["1003"] = {star = 3}, ["1006"] = {star = 3}, ["1009"] = {star = 3}}}
    local d2061 = LH.evalAimMission(acc19, aimCfg.get(190100))
    local d2031 = LH.evalAimMission(acc19, aimCfg.get(160100))
    local d2032 = LH.evalAimMission(acc19, aimCfg.get(172050))
    local d2034 = LH.evalAimMission(acc19, aimCfg.get(171000))
    local d4001 = LH.evalAimMission(acc19, aimCfg.get(360005))
    local d7001 = LH.evalAimMission(acc19, aimCfg.get(350003))
    local d8001 = LH.evalAimMission(acc19, aimCfg.get(331003))
    local d20001 = LH.evalAimMission(acc19, aimCfg.get(410105))
    local d20002 = LH.evalAimMission(acc19, aimCfg.get(500005))
    local d20003 = LH.evalAimMission(acc19, aimCfg.get(431150))
    local d21001 = LH.evalAimMission(acc19, aimCfg.get(420110))
    check(d2061 and d2031 and d2032 and d2034 and d4001 and d7001 and d8001 and d20001 and d20002 and d20003 and d21001,
        "19.2c: Evaluator AimGuide akurat untuk 2061/2031/2032/2034/4001/7001/8001/20001/20002/20003/21001")

    -- 19.3 Bantuan Erlang (NewbieRedHero) Real-Time: 2-2 Thousand Hand (202207) & 4 hero +2
    acc19.modules.stages = acc19.modules.stages or {}
    acc19.modules.stages["202207"] = {id = 202207, star = 3, finished = true, count = 1}
    -- Simulasi real-time sync stage tanpa relog
    local beforeLen = #ALL_S2C
    PS.sync(G_OfflineRouter, acc19, {"stage"})
    runScheduler()
    local pushedErlang = false
    for i = beforeLen + 1, #ALL_S2C do
        local p = ALL_S2C[i]
        if p.name == "S2C_NotifyNewbieRedHeroInfo" and p.msg.task and p.msg.task.task_id == 10002
           and p.msg.task.progress == 1 and p.msg.task.award_state == 1 then
            pushedErlang = true
            break
        end
    end
    local repErlang = find(send("C2S_NewbieRedHeroTaskReward", {task_id = 10002}), "S2C_NewbieRedHeroTaskReward")
    check(pushedErlang and repErlang and repErlang.ret == RET.RET_OK,
        "19.3a: Bantuan Erlang stage 2-2 Thousand Hand (st.finished=true) push real-time + klaim RET_OK")

    -- 4 hero formasi rank_lv >= 2 -> task 10003 push real-time
    local opH = Inv.newOp(acc19)
    local formIds = acc19.modules.formation.hero_ids
    local seedHeroBids = {1201, 2201, 3201, 4201, 1202}
    for idx = 2, 6 do
        if (tonumber(formIds[idx]) or 0) == 0 then
            local nh = Inv.createHero(acc19, seedHeroBids[idx - 1], opH)
            formIds[idx] = nh.id
        end
    end
    Inv.flush(G_OfflineRouter, opH)
    for idx = 1, 6 do
        local h = acc19.modules.heroes.list[tostring(formIds[idx])]
        if h then
            h.level = 30
            h.rank_lv = 2
        end
    end
    local beforeH = #ALL_S2C
    HT.syncPower(G_OfflineRouter, acc19, nil)
    runScheduler()
    local pushedErlangH = false
    for i = beforeH + 1, #ALL_S2C do
        local p = ALL_S2C[i]
        if p.name == "S2C_NotifyNewbieRedHeroInfo" and p.msg.task and p.msg.task.task_id == 10003
           and p.msg.task.progress >= 4 and p.msg.task.award_state == 1 then
            pushedErlangH = true
            break
        end
    end
    check(pushedErlangH, "19.3b: Bantuan Erlang 4 hero +2 (task 10003) push S2C_NotifyNewbieRedHeroInfo real-time")

    -- 19.4 Event 7 Hari Real-Time & equipStats hanya hitung gear terpasang (bukan Lv.1 di tas!)
    local opGear = Inv.newOp(acc19)
    acc19.modules.equip_slots = {}
    for pos = 1, 6 do
        acc19.modules.equip_slots[tostring(pos)] = {}
        for sl = 1, 4 do
            local ge = Inv.createEquipment(acc19, 100 + sl, opGear) -- Biru/Ungu
            ge.level = 25
            ge.r_level = 4
            acc19.modules.equip_slots[tostring(pos)][tostring(sl)] = ge.id
        end
    end
    -- Tambahkan gear Lv.1 menganggur di tas (tidak boleh merusak minLv / minR!)
    local bagJunk = Inv.createEquipment(acc19, 101, opGear)
    bagJunk.level = 1
    bagJunk.r_level = 0
    Inv.flush(G_OfflineRouter, opGear)
    local d7_40105 = Act.day7TaskValue(acc19, 40105)
    local d7_40108 = Act.day7TaskValue(acc19, 40108)
    local beforeD7 = #ALL_S2C
    acc19.role.level = 55
    HT.syncPower(G_OfflineRouter, acc19, nil)
    runScheduler()
    local pushedD7Lv = false
    for i = beforeD7 + 1, #ALL_S2C do
        local p = ALL_S2C[i]
        if p.name == "S2C_UpdateSevenDaysInfo" and p.msg.task and p.msg.task.task_type == 100101 and p.msg.task.task_value == 55 then
            pushedD7Lv = true
            break
        end
    end
    check(d7_40105 == 25 and d7_40108 == 4 and pushedD7Lv,
        "19.4: Event 7 Hari equipStats abaikan gear Lv.1 di tas (40105=25, 40108=4) & push real-time S2C_UpdateSevenDaysInfo",
        string.format("40105=%s 40108=%s push=%s", tostring(d7_40105), tostring(d7_40108), tostring(pushedD7Lv)))

    -- 19.5 Prestasi Mapping Akurat & Real-Time Push
    local a30104 = DE.evalAchievementValue(acc19, 30104) -- Immortal (country=1): 1201, 1202
    local a30105 = DE.evalAchievementValue(acc19, 30105) -- Nether (country=3): 3201
    local a30106 = DE.evalAchievementValue(acc19, 30106) -- Demon (country=4): 4201
    local a30107 = DE.evalAchievementValue(acc19, 30107) -- Saint (country=2): 2201
    local a30203 = DE.evalAchievementValue(acc19, 30203) -- min Lv 6 hero formasi = 30
    local a30302 = DE.evalAchievementValue(acc19, 30302) -- min rank_lv 6 hero formasi = 2
    local a40104 = DE.evalAchievementValue(acc19, 40104) -- max enhance = 25
    local a40107 = DE.evalAchievementValue(acc19, 40107) -- max refine = 4
    local a60102 = DE.evalAchievementValue(acc19, 60102) -- Tower max_layer = 1009
    local a60402 = DE.evalAchievementValue(acc19, 60402) -- Arena max_rank > 0
    local a60802 = DE.evalAchievementValue(acc19, 60802) -- Artifact explore passed = 1
    check(a30104 >= 2 and a30105 >= 1 and a30106 >= 1 and a30107 >= 1
          and a30203 == 30 and a30302 == 2
          and a40104 == 25 and a40107 == 4
          and a60102 == 1009 and a60402 > 0 and a60802 >= 1,
        "19.5: Prestasi 30104..30107 (per fraksi), 30203/30302 (6 formasi), 40104/40107, 60102/60402/60802 akurat 100%",
        string.format("fr=%d/%d/%d/%d tm=%d/%d eq=%d/%d tw=%d ar=%d art=%d",
            a30104, a30105, a30106, a30107, a30203, a30302, a40104, a40107, a60102, a60402, a60802))

    -- 19.6b QA-B09: SoulCardVoyage (Peta Sungai dan Kitab Luo: 40680..40706)
    local outVy = send("C2S_SoulCardVoyageInfo", {})
    local rVyInf = find(outVy, "S2C_SoulCardVoyageInfo")
    local evId = rVyInf and rVyInf.player and rVyInf.player.events and rVyInf.player.events[1] and rVyInf.player.events[1].id or 1
    local rVyEv = find(send("C2S_SoulCardVoyageEvent", {event_id = evId, dispatch_unit = {}}), "S2C_SoulCardVoyageEvent")
    local rVyAw = find(send("C2S_SoulCardVoyageEventAward", {eventId = evId}), "S2C_SoulCardVoyageEventAward")
    local rVySh = find(send("C2S_SoulCardVoyageGetShips", {ship_id = 0}), "S2C_SoulCardVoyageGetShips")
    local rVySd = find(send("C2S_SoulCardVoyageSendShip", {base_id = 1, is_protect = 0, slot = 1}), "S2C_SoulCardVoyageSendShip")
    local rHmInv19 = send("C2S_GetHomeInviteInfo", {})
    local pushHm19 = find(rHmInv19, "S2C_GetHomeInfo")
    check(rVyInf and rVyInf.ret == RET.RET_OK and rVyInf.player ~= nil and #(rVyInf.player.events or {}) >= 1
          and rVyEv and rVyEv.ret == RET.RET_OK
          and rVyAw and rVyAw.ret == RET.RET_OK and #(rVyAw.awards or {}) >= 1
          and rVySh and rVySh.ret == RET.RET_OK
          and rVySd and rVySd.ret == RET.RET_OK and rVySd.ship ~= nil
          and pushHm19 and pushHm19.ret == RET.RET_OK,
        "19.6: QA-B09 SoulCardVoyage (40680..40693) & QA-B07 GetHomeInviteInfo -> push S2C_GetHomeInfo RET_OK")
end)()

-- =============================================================================
-- PLAN FIX 20: Bug 3A (Real-Time MC Level & Stamina), Bug 3B (Multi-Akun 60 Slot
--              & getDesignCCSize), Audit Server Fantasy (13 C2S + Parity PLAN 19),
--              & Carry-Over QA-B10 (ID_C2S_Home_StageSet)
-- =============================================================================
;(function()
    section("Plan Fix 20: Bug 3A (MC Level Real-Time), Bug 3B (Multi-Akun), Server Fantasy 13 C2S, & QA-B10")
    local ODB = G_OfflineDB
    local RET = MessageErrorConst
    local SH = require("app.offline.handlers.StageAndDungeonHandler")
    local HT = require("app.offline.handlers.HeroAndTeamHandler")
    local DE = require("app.offline.handlers.DailyEventHandler")
    local CH = require("app.offline.handlers.ChaseHandler")
    local AH = require("app.offline.handlers.ArenaAndPvpHandler")
    local Act = require("app.offline.handlers.ActivityAndMiniGameHandler")
    local Inv = require("app.offline.OfflineInventory")
    local roleCfg = require("app.config.role")

    local function findMainHero(acc)
        for _, h in pairs((acc.modules.heroes or {}).list or {}) do
            if h.is_main then return h end
        end
        return nil
    end

    local function hasOpHeroLevelAndVit(msgs, heroId, targetLv)
        local hasHero, hasVit = false, false
        for _, p in ipairs(msgs or {}) do
            if p.name == "S2C_OpObject" and p.msg then
                for _, h in ipairs((p.msg.hero and p.msg.hero.update) or {}) do
                    if h.id == heroId and h.level == targetLv then
                        hasHero = true
                    end
                end
                for _, rv in ipairs((p.msg.recover and p.msg.recover.update) or {}) do
                    if rv.recover_id == Inv.RES_VIT then
                        hasVit = true
                    end
                end
            end
        end
        return hasHero, hasVit
    end

    -- 20.1 Bug 3A: Klaim Misi Harian naik Lv.18 -> Lv.19 mem-push S2C_OpObject hero utama Lv.19 & Stamina real-time
    ODB:setSelectedSlot(2, 10)
    send("C2S_Login", {token = ODB.makeLoginToken(2, 10), sid = 2})
    send("C2S_Create", {name = "TesterP20", type = 5, is_skip = false})
    send("C2S_Flush", {})
    local acc20 = ODB:getCurrentAccount()
    acc20.role.is_new_guide = false
    acc20.role.level = 18
    local needLv19 = roleCfg.get(19).exp
    acc20.role.exp = math.max(needLv19 - 5, 0)
    local mh20 = findMainHero(acc20)
    mh20.level = 18
    HT.recalcPower(acc20)

    -- Cari daily task yang punya reward_exp > 0 dan buat syaratnya terpenuhi
    local dtCfg = require("app.config.daily_task")
    local pickedTid, pickedCond, pickedReq = nil, nil, nil
    for i = 1, dtCfg.length() do
        local row = dtCfg.indexOf(i)
        if row and (row.reward_exp or 0) > 0 and (row.condition or 0) ~= DE.DAILY_ACTIVITY_TYPE then
            pickedTid = row.id
            pickedCond = row.condition
            pickedReq = row.require_value or 1
            break
        end
    end
    DE.notifyProgress(G_OfflineRouter, acc20, pickedCond, pickedReq + 5)
    runScheduler()
    local vitBefore19 = (acc20.recovers["4"] and acc20.recovers["4"].num) or 0
    local outDaily = send("C2S_GetDailyTaskAward", {task_list = {pickedTid}})
    local repDaily = find(outDaily, "S2C_GetDailyTaskAward")
    local userDaily = find(outDaily, "S2C_GetUser")
    local hasHero19, hasVit19 = hasOpHeroLevelAndVit(outDaily, mh20.id, 19)
    check(repDaily and repDaily.ret == RET.RET_OK
          and acc20.role.level == 19 and mh20.level == 19
          and hasHero19 and hasVit19
          and userDaily and userDaily.user and userDaily.user.level == 19
          and ((acc20.recovers["4"] and acc20.recovers["4"].num) or 0) >= vitBefore19,
        "20.1a: Bug 3A C2S_GetDailyTaskAward naik Lv.18->19 push S2C_OpObject mainHero Lv.19 & Stamina real-time",
        string.format("lv=%s mhLv=%s opHero=%s opVit=%s", tostring(acc20.role.level), tostring(mh20.level), tostring(hasHero19), tostring(hasVit19)))

    -- FastExecuteStage naik Lv.19 -> Lv.20 push S2C_OpObject mainHero Lv.20 real-time
    local needLv20 = roleCfg.get(20).exp
    acc20.role.exp = math.max(needLv20 - 1, 0)
    acc20.modules.stages = acc20.modules.stages or {}
    acc20.modules.stages["100102"] = {id = 100102, star = 3, finished = true, count = 0}
    acc20.recovers["4"] = {num = 200, time = os.time()}
    local outFast = send("C2S_FastExecuteStage", {stage_id = 100102, count = 1})
    local repFast = find(outFast, "S2C_FastExecuteStage")
    local hasHero20, hasVit20 = hasOpHeroLevelAndVit(outFast, mh20.id, 20)
    check(repFast and repFast.ret == RET.RET_OK and acc20.role.level == 20 and mh20.level == 20 and hasHero20 and hasVit20,
        "20.1b: Bug 3A C2S_FastExecuteStage naik Lv.19->20 push S2C_OpObject mainHero Lv.20 real-time")

    -- ArtifactCall naik Lv.20 -> Lv.21 push S2C_OpObject mainHero Lv.21 real-time
    local needLv21 = roleCfg.get(21).exp
    acc20.role.exp = math.max(needLv21 - 1, 0)
    acc20.recovers["5"] = {num = 200, time = os.time()}
    acc20.modules.artifact = {stages = {["1"] = {id = 1, process = 0, roles = {0, 0, 0, 0}, passed = false, node_claimed = 0}}}
    local outArtCall = send("C2S_ArtifactCall", {id = 1})
    local repArtCall = find(outArtCall, "S2C_ArtifactCall")
    local hasHero21, hasVit21 = hasOpHeroLevelAndVit(outArtCall, mh20.id, 21)
    check(repArtCall and repArtCall.ret == RET.RET_OK and acc20.role.level == 21 and mh20.level == 21 and hasHero21 and hasVit21,
        "20.1c: Bug 3A C2S_ArtifactCall naik Lv.20->21 push S2C_OpObject mainHero Lv.21 real-time")

    -- 20.2 Bug 3B: Audit getDesignCCSize di PopupOfflineAccountSlot + multi-slot SEA-16 (Slot 1 & Slot 2 terpisah)
    local popFile = io.open((PATCH_DIR or "../../02_Offline_Client_Patches/") .. "app/offline/ui/PopupOfflineAccountSlot.lua", "rb")
    local popSrc = popFile and popFile:read("a") or ""
    if popFile then popFile:close() end
    local usesCCSize = popSrc:find("getDesignCCSize", 1, true) ~= nil
    local callsBadDesignSize = popSrc:find("G_ResolutionManager:getDesignSize()", 1, true) ~= nil
    local envSizeArr = G_ResolutionManager:getDesignSize()
    local envCCSize = G_ResolutionManager:getDesignCCSize()
    check(usesCCSize and not callsBadDesignSize and envSizeArr.width == nil and envCCSize.width == 1136,
        "20.2a: Bug 3B PopupOfflineAccountSlot memakai getDesignCCSize() (bukan getDesignSize().width)")

    -- Buat 2 akun di Server Fantasy SEA-18 (Slot #1 & Slot #2) dan uji switch bolak-balik
    ODB:setSelectedSlot(18, 1)
    send("C2S_Login", {token = ODB.makeLoginToken(18, 1), sid = 18})
    send("C2S_Create", {name = "FantasySlot1", type = 5, is_skip = false})
    send("C2S_Flush", {})
    local fAcc1 = ODB:getCurrentAccount()
    fAcc1.role.level = 25
    ODB:saveServer(18)

    local freeSlot18 = ODB:getFreeSlot(18)
    ODB:clearCurrentSession()
    ODB:setSelectedSlot(18, freeSlot18)
    send("C2S_Login", {token = ODB.makeLoginToken(18, freeSlot18), sid = 18})
    send("C2S_Create", {name = "FantasySlot2", type = 5, is_skip = false})
    send("C2S_Flush", {})
    local fAcc2 = ODB:getCurrentAccount()
    fAcc2.role.level = 12
    ODB:saveServer(18)

    -- Switch kembali ke Slot #1 di server yang sama
    ODB:clearCurrentSession()
    ODB:setSelectedSlot(18, 1)
    send("C2S_Login", {token = ODB.makeLoginToken(18, 1), sid = 18})
    send("C2S_Flush", {})
    local fBack1 = ODB:getCurrentAccount()
    check(freeSlot18 == 2 and fBack1 and fBack1.slot == 1 and fBack1.name == "FantasySlot1"
          and fBack1.role.level == 25 and ODB:getAccount(18, 2).name == "FantasySlot2"
          and ODB:getAccount(18, 2).role.level == 12 and ODB:getAccountCount(18) == 2,
        "20.2b: Bug 3B Multi-Akun 60 slot di SEA-18 (Slot #1 & Slot #2 terpisah, switch bolak-balik akurat)")

    -- 20.3 Server Fantasy (SEA-18): Semua 13 C2S + real-time Benefit Level + Parity PLAN 19
    local s18Info = ODB:getServerInfo(18)
    s18Info.open_time = os.time() - 7 * 86400
    fBack1.create_time = os.time() - 7 * 86400
    fBack1.role.level = 19
    local fMh = findMainHero(fBack1)
    fMh.level = 19
    fBack1.role.exp = math.max(roleCfg.get(20).exp - 1, 0)
    -- Naik level di Server Fantasy harus push S2C_FantasyServerGet real-time!
    local beforeFS = #ALL_S2C
    SH.addRoleExp(fBack1, 10, G_OfflineRouter)
    runScheduler()
    local pushedFSOnLvUp = false
    for i = beforeFS + 1, #ALL_S2C do
        if ALL_S2C[i].name == "S2C_FantasyServerGet" then
            pushedFSOnLvUp = true
            break
        end
    end
    check(fBack1.role.level == 20 and fMh.level == 20 and pushedFSOnLvUp,
        "20.3a: Server Fantasy naik level push S2C_FantasyServerGet real-time + mainHero Lv.20")

    -- Uji 8 C2S lama + 5 C2S baru di FantasyServerHandler (total 13 C2S!)
    local rFSGet = find(send("C2S_FantasyServerGet", {}), "S2C_FantasyServerGet")
    local rFSSign = find(send("C2S_FantasySignRewardGet", {id = 1}), "S2C_FantasySignRewardGet")
    local rFSMC = find(send("C2S_FantasyMonthCardActivate", {card_id = 1}), "S2C_FantasyMonthCardActivate")
    local lvCfgFirst = require("app.config.fantasy_server_levelreward").indexOf(1)
    fBack1.role.level = math.max(fBack1.role.level, lvCfgFirst and lvCfgFirst.level or 20)
    local rFSLv = find(send("C2S_FantasyLevelRewardGet", {level = lvCfgFirst and lvCfgFirst.level or 10}), "S2C_FantasyLevelRewardGet")
    local rFSHbSet = find(send("C2S_FantasyHeroBagSetHero", {hero_base_id = 1601}), "S2C_FantasyHeroBagSetHero")
    local hbFirst = require("app.config.fantasy_server_herobag").indexOf(1)
    local rFSHbGet = find(send("C2S_FantasyHeroBagGet", {bag_id = hbFirst and hbFirst.id or 1}), "S2C_FantasyHeroBagGet")
    check(rFSGet and rFSGet.ret == RET.RET_OK
          and rFSSign and rFSSign.ret == RET.RET_OK
          and rFSMC and rFSMC.ret == RET.RET_OK
          and rFSLv and rFSLv.ret == RET.RET_OK
          and rFSHbSet and rFSHbSet.ret == RET.RET_OK
          and rFSHbGet and rFSHbGet.ret == RET.RET_OK,
        "20.3b: Server Fantasy 6 C2S dasar (Get/Sign/MonthCard/Level/HeroBagSet/HeroBagGet) seluruhnya RET_OK")

    -- 5 C2S baru: RebateActive, RebateTake (mode 2 & 3), NewSign, GoldSign (idx 0 & 1), GoldRebate (idx 1)
    local rRebAct = find(send("C2S_FantasyRebateActive", {}), "S2C_FantasyRebateActive")
    local rRebFree = find(send("C2S_FantasyRebateTake", {mode = 2, idx = 1}), "S2C_FantasyRebateTake")
    local rRebPay = find(send("C2S_FantasyRebateTake", {mode = 3, idx = 1}), "S2C_FantasyRebateTake")
    local rNewSign = find(send("C2S_FantasyNewSign", {mode = 1, idx = 1}), "S2C_FantasyNewSign")
    local rGoldSign0 = find(send("C2S_FantasyGoldSign", {idx = 0}), "S2C_FantasyGoldSign")
    local rGoldSign1 = find(send("C2S_FantasyGoldSign", {idx = 1}), "S2C_FantasyGoldSign")
    local rGoldReb1 = find(send("C2S_FantasyGoldRebate", {idx = 1}), "S2C_FantasyGoldRebate")
    check(rRebAct and rRebAct.ret == RET.RET_OK
          and rRebFree and rRebFree.ret == RET.RET_OK and #(rRebFree.awards or {}) >= 1
          and rRebPay and rRebPay.ret == RET.RET_OK and #(rRebPay.awards or {}) >= 1
          and rNewSign and rNewSign.ret == RET.RET_OK and rNewSign.awards and rNewSign.awards[1].value == 142
          and rGoldSign0 and rGoldSign0.ret == RET.RET_OK and #(rGoldSign0.awards or {}) >= 1
          and rGoldSign1 and rGoldSign1.ret == RET.RET_OK and #(rGoldSign1.awards or {}) >= 1
          and rGoldReb1 and rGoldReb1.ret == RET.RET_OK and #(rGoldReb1.awards or {}) >= 1,
        "20.3c: Server Fantasy 5 C2S baru (RebateActive/RebateTake/NewSign/GoldSign/GoldRebate) seluruhnya RET_OK & hadiah akurat")

    -- Fix 2 C2S GoldSignRewardGet (pakai fantasy_server_gold_sign, bukan hardcode 7x10) & GoldSignChoose (return id=7)
    local rGSignDay1 = find(send("C2S_FantasyGoldSignRewardGet", {id = 1}), "S2C_FantasyGoldSignRewardGet")
    local rGSignDay7Fail = find(send("C2S_FantasyGoldSignRewardGet", {id = 7}), "S2C_FantasyGoldSignRewardGet")
    local rGSignChoose = find(send("C2S_FantasyGoldSignChoose", {id = 7, award_id = 7102}), "S2C_FantasyGoldSignChoose")
    local rGSignDay7Ok = find(send("C2S_FantasyGoldSignRewardGet", {id = 7}), "S2C_FantasyGoldSignRewardGet")
    local rFSGetAfter = find(send("C2S_FantasyServerGet", {}), "S2C_FantasyServerGet")
    check(rGSignDay1 and rGSignDay1.ret == RET.RET_OK and rGSignDay1.awards and rGSignDay1.awards[1].type == 1 and rGSignDay1.awards[1].value == 7101
          and rGSignDay7Fail and rGSignDay7Fail.ret ~= RET.RET_OK
          and rGSignChoose and rGSignChoose.ret == RET.RET_OK and rGSignChoose.id == 7
          and rGSignDay7Ok and rGSignDay7Ok.ret == RET.RET_OK and rGSignDay7Ok.awards and rGSignDay7Ok.awards[1].value == 7102
          and rFSGetAfter and rFSGetAfter.ret == RET.RET_OK and (rFSGetAfter.fake_money or 0) >= 1000 and rFSGetAfter.return_gold_reward == 1,
        "20.3d: GoldSignRewardGet pakai config resmi (Day1=7101, Day7=pilihan 7102) & GoldSignChoose balas id=7")

    -- Parity PLAN 19 di Server Fantasy SEA-18: Arena Chase +20 + Event 7 Hari + Prestasi
    fMh.level = 80
    fMh.rank_lv = 10
    HT.recalcPower(fBack1)
    local faState = AH.state(fBack1)
    local fcState = CH.syncState(fBack1)
    faState.count = 0
    fcState.func["11"] = 20
    local fArenaList = AH.view(18)
    local myRank18 = AH.getRank(18, fBack1.uid)
    local fRank = (myRank18 and myRank18 > 1) and (myRank18 - 1) or 1
    local fArenaOut = send("C2S_ChallengeArena", {rank = fRank, num = 1})
    local fArenaRep = find(fArenaOut, "S2C_ChallengeArena")
    local fChaseNotif = find(fArenaOut, "S2C_ChaseStateNotify")
    local fDay7Push = find(fArenaOut, "S2C_UpdateSevenDaysInfo")
    local fAchPush = find(fArenaOut, "S2C_UpdateAchievementInfo")
    check(fArenaRep and fArenaRep.ret == RET.RET_OK and fChaseNotif ~= nil and CH.getFuncCount(fBack1, 11) == 19
          and fDay7Push ~= nil and fAchPush ~= nil,
        "20.3e: Parity PLAN 19 di Server Fantasy SEA-18 (Arena Chase 20->19 + Event 7 Hari + Prestasi real-time)",
        string.format("ret=%s ch=%s cnt=%s d7=%s ach=%s", tostring(fArenaRep and fArenaRep.ret), tostring(fChaseNotif ~= nil), tostring(CH.getFuncCount(fBack1, 11)), tostring(fDay7Push ~= nil), tostring(fAchPush ~= nil)))

    -- 20.4 Carry-Over QA-B10: ID_C2S_Home_StageSet (32057 -> 32058) memajukan stage intro Manor ke >= 6 + awards non-empty
    local rHomeStage = find(send("C2S_Home_StageSet", {}), "S2C_Home_StageSet")
    local rHomeInfoAfter = find(send("C2S_GetHomeInfo", {}), "S2C_GetHomeInfo")
    check(rHomeStage and rHomeStage.ret == RET.RET_OK and (rHomeStage.stage_id or 0) >= 6 and #(rHomeStage.awards or {}) >= 1
          and rHomeInfoAfter and rHomeInfoAfter.ret == RET.RET_OK and (rHomeInfoAfter.stageId or 0) >= 6,
        "20.4: QA-B10 C2S_Home_StageSet (32057->32058) menuntaskan intro Manor (stage_id >= 6 + awards pemicu guideAward)")
end)()

-- =============================================================================
-- PLAN FIX 21: BUG 4 (BAGIAN 1/2) — REAL-TIME ARENA LB, EKSPLORASI SPIRIT &
--              TYPE_ARTIFACT_SOUL = 30, URUTAN POPUP CP NAIK (syncPower < reply),
--              BOOST RATE GACHA MERAH/ORANYE, & MAIL HARIAN 500 GACHA + $100
-- =============================================================================
section("PLAN FIX 21: Arena LB Real-Time, Eksplorasi Spirit, Popup CP Naik, Gacha & Mail Harian")
;(function()
    local RET = MessageErrorConst
    local ODB = require("app.offline.OfflineDB")
    local Inv = require("app.offline.OfflineInventory")
    local HT  = require("app.offline.handlers.HeroAndTeamHandler")
    local AH  = require("app.offline.handlers.ArenaAndPvpHandler")
    local GH  = require("app.offline.handlers.GachaHandler")
    local MH  = require("app.offline.handlers.MailAndAuctionHandler")
    local Mail = require("app.offline.OfflineMail")

    local function indexOfS2C(list, name)
        local targetId = MessageIDConst["ID_" .. name]
        for i, p in ipairs(list or {}) do
            if p.id == targetId then return i, p.msg end
        end
        return nil, nil
    end

    -- Buat akun baru bersih di SEA-11 (Normal) untuk uji PLAN 21
    G_OfflineDB:setSelectedSlot(11, 1)
    send("C2S_Login", {token = ODB.makeLoginToken(11, 1), sid = 11})
    send("C2S_Create", {name = "TesterP21", type = 1, is_skip = true})
    send("C2S_SetRoleCamp", {camp = 1, is_skip = true, name = "TesterP21"})
    local fl21 = send("C2S_Flush", {})
    local acc21 = G_OfflineDB:getCurrentAccount()
    check(acc21 ~= nil, "21.0: Akun SEA-11 Slot #1 siap")

    -- 21.1a: Flush mendorong S2C_GetArenaActRank & S2C_GetArtifact sejak login
    local flActRank = find(fl21, "S2C_GetArenaActRank")
    local flArtifact = find(fl21, "S2C_GetArtifact")
    check(flActRank and flActRank.ret == RET.RET_OK and #(flActRank.data or {}) > 0
          and flArtifact and flArtifact.ret == RET.RET_OK and #(flArtifact.artifacts or {}) > 0,
        "21.1a: C2S_Flush mendorong S2C_GetArenaActRank & S2C_GetArtifact untuk sinkron awal real-time")

    -- 21.1b: Arena Challenge naik rank -> S2C_GetArenaActRank langsung ter-push real-time (self_rank baru & reward_state=1)
    acc21.role.level = 50
    for _, h in pairs(acc21.modules.heroes.list) do
        h.level = 50
        h.rank_lv = 8
    end
    HT.recalcPower(acc21)
    local myRankBefore = AH.getRank(11, acc21.uid)
    local targetRank21 = math.min(50, math.max(1, myRankBefore - 10))
    local ch21 = send("C2S_ChallengeArena", {rank = targetRank21, num = 1})
    local chRep21 = find(ch21, "S2C_ChallengeArena")
    local pushAct21 = find(ch21, "S2C_GetArenaActRank")
    local pushTop21 = find(ch21, "S2C_GetArenaTopInfo")
    local myRankAfter = AH.getRank(11, acc21.uid)
    check(chRep21 and chRep21.ret == RET.RET_OK and myRankAfter < myRankBefore
          and pushAct21 and pushAct21.ret == RET.RET_OK and pushAct21.self_rank == myRankAfter and pushAct21.reward_state == 1
          and (myRankAfter > AH.TOP_N or (pushTop21 ~= nil and pushTop21.user_arena_rank == myRankAfter)),
        "21.1b: C2S_ChallengeArena naik rank langsung push S2C_GetArenaActRank (self_rank & reward_state=1) + S2C_GetArenaTopInfo real-time",
        string.format("rank=%s->%s actRank=%s state=%s top=%s", tostring(myRankBefore), tostring(myRankAfter),
            tostring(pushAct21 and pushAct21.self_rank), tostring(pushAct21 and pushAct21.reward_state), tostring(pushTop21 ~= nil)))

    -- 21.1c: Arena Revenge juga mem-push S2C_GetArenaActRank real-time
    local a21 = AH.state(acc21)
    local list11 = AH.view(11)
    local enemyUid = list11[1] ~= acc21.uid and list11[1] or list11[2]
    a21.enemies[tostring(enemyUid)] = {uid = enemyUid, time = G_OfflineDB:getServerTime(11)}
    a21.revenge_left = 5
    local rev21 = send("C2S_EnemyBattle", {user_id = enemyUid})
    local revRep21 = find(rev21, "S2C_EnemyBattle")
    local revAct21 = find(rev21, "S2C_GetArenaActRank")
    check(revRep21 and revRep21.ret == RET.RET_OK and revAct21 and revAct21.ret == RET.RET_OK
          and revAct21.self_rank == AH.getRank(11, acc21.uid),
        "21.1c: C2S_EnemyBattle (Revenge) mem-push S2C_GetArenaActRank real-time")

    -- 21.2a: Eksplorasi Spirit Stage 1 -> TYPE_ARTIFACT_SOUL = 30 masuk inventori Spirit + push S2C_GetArtifactSouls/ArtifactNotify/GetArtifact
    acc21.modules.artifact = acc21.modules.artifact or {stages = {}}
    acc21.modules.artifact.stages["1"] = {id = 1, process = 150, roles = {0,0,0,0,0,0,0,0,0,0,0,0}, passed = false, node_claimed = 3}
    local comp21 = send("C2S_ArtifactComplete", {id = 1})
    local compRep21 = find(comp21, "S2C_ArtifactComplete")
    local compSouls21 = find(comp21, "S2C_GetArtifactSouls")
    local compNotif21 = find(comp21, "S2C_ArtifactNotify")
    local compGet21 = find(comp21, "S2C_GetArtifact")
    local stage1PassedInGet = false
    for _, st in ipairs((compGet21 and compGet21.artifacts) or {}) do
        if st.id == 1 and st.passed == true then stage1PassedInGet = true end
    end
    local soul1Owned = acc21.modules.artifact_soul and acc21.modules.artifact_soul.souls and acc21.modules.artifact_soul.souls["1"] ~= nil
    check(compRep21 and compRep21.ret == RET.RET_OK
          and soul1Owned
          and compSouls21 ~= nil and #(compSouls21.artifacts or {}) >= 1
          and compNotif21 and compNotif21.update and compNotif21.update.id == 1 and compNotif21.update.passed == true
          and stage1PassedInGet,
        "21.2a: C2S_ArtifactComplete(1) memasukkan Spirit #1 (TYPE=30) ke inventori + push S2C_GetArtifactSouls, S2C_ArtifactNotify, & S2C_GetArtifact (passed=true)",
        string.format("soul=%s soulsPush=%s notif=%s getPassed=%s", tostring(soul1Owned), tostring(compSouls21 ~= nil),
            tostring(compNotif21 and compNotif21.update and compNotif21.update.passed), tostring(stage1PassedInGet)))

    -- 21.2b: Duplikat TYPE_ARTIFACT_SOUL = 30 dikonversi jadi fragmen (300001) + audit tipe koleksi modul khusus lain
    local frag300001Before = Inv.getFragment(acc21, 300001)
    local opDup = Inv.newOp(acc21)
    Inv.add(acc21, opDup, Inv.TYPE_ARTIFACT_SOUL, 1, 1)
    Inv.add(acc21, opDup, Inv.TYPE_AVATAR, 1001, 1)
    Inv.add(acc21, opDup, Inv.TYPE_KEEPSAKE, 101, 1)
    Inv.add(acc21, opDup, Inv.TYPE_SPELLS, 1, 1)
    Inv.add(acc21, opDup, Inv.TYPE_SUPREME_TREASURE, 1, 1)
    Inv.add(acc21, opDup, Inv.TYPE_HERO_SOUL, 1001, 1)
    Inv.add(acc21, opDup, Inv.TYPE_IMMORTAL_ARTIFACT, 1, 1)
    Inv.flush(G_OfflineRouter, opDup)
    check(Inv.getFragment(acc21, 300001) > frag300001Before
          and Inv.getAmount(acc21, Inv.TYPE_AVATAR, 1001) >= 1
          and Inv.getAmount(acc21, Inv.TYPE_KEEPSAKE, 101) >= 1
          and Inv.getAmount(acc21, Inv.TYPE_SPELLS, 1) >= 1
          and Inv.getAmount(acc21, Inv.TYPE_SUPREME_TREASURE, 1) >= 1
          and Inv.getAmount(acc21, Inv.TYPE_HERO_SOUL, 1001) >= 1
          and Inv.getAmount(acc21, Inv.TYPE_IMMORTAL_ARTIFACT, 1) >= 1,
        "21.2b: Duplikat TYPE_ARTIFACT_SOUL jadi fragmen 300001 & tipe khusus (Avatar/Keepsake/Spells/SupremeTreasure/GodSoul/ImmortalArtifact) masuk modul masing-masing")

    -- 21.3: Urutan paket Popup CP Naik — S2C_GetUser (CP baru) SELALU dikirim SEBELUM balasan S2C_*
    Inv.add(acc21, nil, Inv.TYPE_RESOURCE, Inv.RES_GOLD, 5000000)
    Inv.add(acc21, nil, Inv.TYPE_ITEM, 11, 50)
    Inv.add(acc21, nil, Inv.TYPE_ITEM, 121, 50)
    Inv.add(acc21, nil, Inv.TYPE_ITEM, 3, 500)
    local eq21 = Inv.createEquipment(acc21, 101, nil)
    local outAddEq = send("C2S_AddFightEquipment", {pos = 1, equip_param = {{slot = 1, id = eq21.id}}})
    local idxU_addEq, msgU_addEq = indexOfS2C(outAddEq, "S2C_GetUser")
    local idxR_addEq = indexOfS2C(outAddEq, "S2C_AddFightEquipment")

    local powBeforeUpEq = acc21.role.power
    local outUpEq = send("C2S_UpgradeEquipment", {id = eq21.id, times = 5})
    local idxU_upEq, msgU_upEq = indexOfS2C(outUpEq, "S2C_GetUser")
    local idxR_upEq = indexOfS2C(outUpEq, "S2C_UpgradeEquipment")

    local powBeforeRefEq = acc21.role.power
    local outRefEq = send("C2S_RefineEquipment", {id = eq21.id, type = 1, item = {{id = 11, num = 1}}})
    local idxU_refEq, msgU_refEq = indexOfS2C(outRefEq, "S2C_GetUser")
    local idxR_refEq = indexOfS2C(outRefEq, "S2C_RefineEquipment")

    local powBeforeSpirit = acc21.role.power
    local outSpiritLv = send("C2S_ArtifactSoulLevelUp", {artiface_id = 1, times = 1})
    local idxU_sp, msgU_sp = indexOfS2C(outSpiritLv, "S2C_GetUser")
    local idxR_sp = indexOfS2C(outSpiritLv, "S2C_ArtifactSoulLevelUp")

    local mainH21 = nil
    for _, h in pairs(acc21.modules.heroes.list) do
        if h.is_main then mainH21 = h; break end
    end
    local powBeforeRank = acc21.role.power
    local outHeroRank = send("C2S_HeroRankUp", {id = mainH21.id})
    local idxU_rk, msgU_rk = indexOfS2C(outHeroRank, "S2C_GetUser")
    local idxR_rk = indexOfS2C(outHeroRank, "S2C_HeroRankUp")

    check(idxU_addEq and idxR_addEq and idxU_addEq < idxR_addEq
          and idxU_upEq and idxR_upEq and idxU_upEq < idxR_upEq and msgU_upEq.user.power > powBeforeUpEq
          and idxU_refEq and idxR_refEq and idxU_refEq < idxR_refEq and msgU_refEq.user.power > powBeforeRefEq
          and idxU_sp and idxR_sp and idxU_sp < idxR_sp and msgU_sp.user.power > powBeforeSpirit
          and idxU_rk and idxR_rk and idxU_rk < idxR_rk and msgU_rk.user.power > powBeforeRank,
        "21.3: Urutan paket Popup CP Naik valid (S2C_GetUser dengan CP baru SELALU mendahului S2C_* di AddEquip/UpEquip/Refine/SpiritLvUp/HeroRankUp)",
        string.format("add=%s<%s up=%s<%s ref=%s<%s sp=%s<%s(%d->%d) rk=%s<%s",
            tostring(idxU_addEq), tostring(idxR_addEq), tostring(idxU_upEq), tostring(idxR_upEq),
            tostring(idxU_refEq), tostring(idxR_refEq), tostring(idxU_sp), tostring(idxR_sp),
            powBeforeSpirit, msgU_sp and msgU_sp.user.power or 0, tostring(idxU_rk), tostring(idxR_rk)))

    -- 21.4a: Tuning Rate Gacha Merah/Oranye + Pity + Special Draw
    local rGold21 = GH.colorRates(GH.TYPE_GOLD, 1)
    local rNorm21 = GH.colorRates(GH.TYPE_NORMAL, 1)
    GH.setSeed(20261204)
    local cntO, cntR = 0, 0
    for _ = 1, 500 do
        local _, col = GH.drawOne(acc21, GH.TYPE_GOLD)
        if col == 5 then cntO = cntO + 1
        elseif col == 6 then cntR = cntR + 1 end
    end
    check(rGold21[5] == 1500 and rGold21[6] == 600 and rGold21[4] == 2500 and rGold21[3] == 5400
          and rNorm21[5] == 1000 and rNorm21[6] == 200
          and GH.ORANGE_PITY == 20 and GH.DEFAULT_RED_PITY == 150 and GH.redPity(1) == 150
          and GH.SPECIAL_RED_RATE == 800 and GH.SPECIAL_ORANGE_RATE == 2500
          and cntO >= 45 and cntR >= 15,
        "21.4a: Rate Gacha Merah/Oranye (Gold 15%/6%, Normal 10%/2%, Special 25%/8%), Pity (20/150), & distribusi 500x tarikan valid",
        string.format("O=%d/500 R=%d/500", cntO, cntR))

    -- 21.4b: Mail Harian #2 -> 500x Thousand Jade + $100 Dollar
    local mail21 = nil
    for _, m in ipairs(Mail.list(acc21)) do
        if (tonumber(m.voucher_usd) or 0) > 0 then mail21 = m; break end
    end
    local mailText21 = type(mail21 and mail21.content) == "table" and (mail21.content.content or "") or tostring(mail21 and mail21.content or "")
    check(MH.DAILY_GACHA_JADE == 500 and MH.DAILY_VOUCHER_USD == 100
          and mail21 ~= nil and mail21.voucher_usd == 100
          and mail21.awards and mail21.awards[1] and mail21.awards[1].type == 6
          and mail21.awards[1].value == 7 and mail21.awards[1].size == 500
          and string.find(mailText21, "500x Thousand Jade", 1, true) ~= nil
          and string.find(mailText21, "+$100", 1, true) ~= nil,
        "21.4b: Mail Harian #2 berisi 500x Thousand Jade (6,7,500) + $100 Dollar dengan teks judul/isi terbaru")
end)()

-- =============================================================================
-- PLAN FIX 22: AUDIT TOTAL 100% PAKET TOP-UP & SHOP BERBAYAR
--   Barisan Summon (10901), 7-Day Pro, TreasureTreeFund, ResourceBack,
--   ActiveNewHero, OptionalGift, LevelDiscount, Anti-Beli-2x, Anti-Reset-Relog,
--   & Jaminan 100% Hadiah Masuk OfflineInventory
-- =============================================================================
print("\n[PLAN FIX 22] Audit Total Paket Top-Up, 6 Sistem Baru, Anti-Beli-2x, & Relog Persisten")
;(function()
    local RH = require("app.offline.handlers.RechargeHandler")
    local PP = require("app.offline.handlers.PassAndPayPackHandler")
    local PayCfg = require("app.config.pay")

    -- Akun QA segar di Server Normal (SEA-2 slot 3) & lv 80 agar semua paket terbuka
    local login22 = find(send("C2S_Login", {token = "OFFLINE_S2_SLOT3", sid = 2}), "S2C_Login")
    if login22 and login22.ret == MessageErrorConst.RET_NO_FIND_USER then
        send("C2S_Create", {name = "QA_Plan22", type = 1})
    end
    local acc22 = G_OfflineDB:getCurrentAccount()
    acc22.role.level = 80
    G_OfflineDB:setFreepay(true, acc22)
    Inv.add(acc22, nil, Inv.TYPE_RESOURCE, 2, 100000) -- 100k Ingot
    Inv.add(acc22, nil, Inv.TYPE_RESOURCE, 36, 5000)  -- 5000 Kupon
    local initFlush22 = send("C2S_Flush", {})

    local function idxOf(msgs, name)
        for i, m in ipairs(msgs or {}) do
            if m.name == name then return i, m.msg end
        end
        return nil, nil
    end

    local function buyPay(payId)
        captured = {}
        local ok, reason = RH.confirmPay(PayCfg.get(payId), G_OfflineRouter)
        runScheduler()
        return ok, reason, captured
    end

    -- 22.0: C2S_Flush mem-push seluruh snapshot awal paket berbayar (termasuk S2C_GetRecharge & 6 sistem baru)
    check(find(initFlush22, "S2C_GetRecharge") ~= nil
          and find(initFlush22, "S2C_GetSevenGoodsData") ~= nil
          and find(initFlush22, "S2C_GetSevenCheckData") ~= nil
          and find(initFlush22, "S2C_GetFirstGiftInfo") ~= nil
          and find(initFlush22, "S2C_GetWarOrderInfo") ~= nil
          and find(initFlush22, "S2C_GetLevelOrderInfo") ~= nil
          and find(initFlush22, "S2C_GetActLoginDiscount") ~= nil
          and find(initFlush22, "S2C_GetActLevelDiscount") ~= nil
          and find(initFlush22, "S2C_GetResourceBackData") ~= nil
          and find(initFlush22, "S2C_GetOptionalGiftInfo") ~= nil
          and find(initFlush22, "S2C_ActGetRechargeAward") ~= nil
          and find(initFlush22, "S2C_GetOpenActInfo") ~= nil,
        "22.0: C2S_Flush mem-push lengkap 12 snapshot paket Top-Up/Berbayar (termasuk Recharge, SevenGoods, SevenCheck, ResourceBack, OptionalGift)")

    -- 22.1: Barisan Summon (10901) - beli 1x langsung terbuka -> klaim Hari 1 -> tolak beli ulang (GameAgent & Coupon) -> relog persisten
    local jadeBefore10901 = Inv.getItem(acc22, 7)
    local ok10901, _, msgs10901 = buyPay(10901)
    local idxSG, sgBuy = idxOf(msgs10901, "S2C_GetSevenGoodsData")
    local idxRN = idxOf(msgs10901, "S2C_RechargeNotice")
    local claimSG1 = send("C2S_GetSevenGoodsReward", {day = 1})
    local repSG1 = find(claimSG1, "S2C_GetSevenGoodsReward")
    local okRebuy10901, reasonRebuy10901 = buyPay(10901)
    local couponRebuy10901 = find(send("C2S_CouponRecharge", {pay_id = 10901}), "S2C_CouponRecharge")
    local relog1 = send("C2S_Flush", {})
    local sgRelog = find(relog1, "S2C_GetSevenGoodsData")
    check(ok10901 == true and sgBuy and sgBuy.isBuy == true and sgBuy.goodsRecord[1] == 2
          and idxSG and idxRN and idxSG < idxRN
          and repSG1 and repSG1.ret == 1 and Inv.getItem(acc22, 7) == jadeBefore10901 + 20
          and okRebuy10901 == false and reasonRebuy10901 == "limit"
          and couponRebuy10901 and couponRebuy10901.ret ~= 1
          and sgRelog and sgRelog.isBuy == true and sgRelog.goodsRecord[1] == 1,
        "22.1: Barisan Summon (10901) beli 1x langsung buka (sebelum notice), klaim Hari 1 (+20 Thousand Jade), tolak beli ulang, & persisten pasca relog")

    -- 22.2: 7-Day Pro Gift (10902) - beli 1x -> klaim Hari 1 (+30 Thousand Jade) -> tolak beli ulang -> relog persisten
    local jadeBeforePro = Inv.getItem(acc22, 7)
    local okPro, _, msgsPro = buyPay(10902)
    local scBuy = find(msgsPro, "S2C_GetSevenCheckData")
    local repPro1 = find(send("C2S_GetSevenCheckReward", {act_id = 1, day = 1}), "S2C_GetSevenCheckReward")
    local okProRebuy = buyPay(10902)
    local scRelog = find(send("C2S_Flush", {}), "S2C_GetSevenCheckData")
    check(okPro == true and scBuy and scBuy.isBuy == true and scBuy.goodsRecord[1] == 2
          and repPro1 and repPro1.ret == 1 and Inv.getItem(acc22, 7) == jadeBeforePro + 30
          and okProRebuy == false
          and scRelog and scRelog.isBuy == true and scRelog.goodsRecord[1] == 1,
        "22.2: 7-Day Pro Gift (10902) beli 1x -> klaim Hari 1 (+30 Thousand Jade) -> tolak beli ulang -> persisten pasca relog")

    -- 22.3: Dana Pohon Harta (TreasureTreeFund, 15011)
    local itemTreeBefore = Inv.getItem(acc22, 11036)
    local okTree, _, msgsTree = buyPay(15011)
    local treePur = find(msgsTree, "S2C_FundTreasurePurchase")
    local treeList = find(send("C2S_FundTreasureTargetList", {tab_id = 1}), "S2C_FundTreasureTargetList")
    local treeClaim = find(send("C2S_FundTreasureTreeGetAward", {uid = acc22.uid, day = 1}), "S2C_FundTreasureTreeGetAward")
    local okTreeRebuy = buyPay(15011)
    check(okTree == true and treePur and treePur.ret == 1 and treePur.type == 1
          and treeList and treeList.ret == 1
          and treeClaim and treeClaim.ret == 1 and treeClaim.day == 1
          and treeClaim.data and treeClaim.data.is_active == 1
          and Inv.getItem(acc22, 11036) == itemTreeBefore + 2
          and okTreeRebuy == false,
        "22.3: Dana Pohon Harta (15011) beli 1x -> S2C_FundTreasurePurchase, target list, klaim Hari 1 (+2 item 11036), & tolak beli ulang")

    -- 22.4: Kembali Resource (ResourceBack)
    local rbSt = PP.resourceBackState(acc22)
    rbSt.offline_day = 2
    local rbFlush = find(send("C2S_Flush", {}), "S2C_GetResourceBackData")
    local vitBeforeRb = Inv.getAmount(acc22, Inv.TYPE_RESOURCE, Inv.RES_VIT)
    local rbClaimMsgs = send("C2S_ActResourceBackAward", {id = 2})
    local rbRep = find(rbClaimMsgs, "S2C_ActResourceBackAward")
    local rbDiff = find(rbClaimMsgs, "S2C_SyncResourceBackDiffData")
    local rbDup = find(send("C2S_ActResourceBackAward", {id = 2}), "S2C_ActResourceBackAward")
    check(rbFlush and rbFlush.offline_day == 2 and #(rbFlush.normal_list or {}) > 0
          and rbRep and rbRep.ret == 1 and Inv.getAmount(acc22, Inv.TYPE_RESOURCE, Inv.RES_VIT) > vitBeforeRb
          and rbDiff and rbDiff.normal_list and rbDiff.normal_list[1] and rbDiff.normal_list[1].state == 1
          and rbDup and rbDup.ret ~= 1,
        "22.4: Kembali Resource push S2C_GetResourceBackData, klaim +Stamina & S2C_SyncResourceBackDiffData, serta tolak klaim ganda")

    -- 22.5: Event Hero Baru (ActiveNewHero)
    local jadeBeforeNH = Inv.getItem(acc22, 7)
    local nhRep = find(send("C2S_NewHeroGetAward", {act_id = 1, day = 1}), "S2C_NewHeroGetAward")
    local nhDup = find(send("C2S_NewHeroGetAward", {act_id = 1, day = 1}), "S2C_NewHeroGetAward")
    check(nhRep and nhRep.ret == 1 and Inv.getItem(acc22, 7) == jadeBeforeNH + 10 and nhDup and nhDup.ret ~= 1,
        "22.5: Event Hero Baru C2S_NewHeroGetAward memberikan 10 Thousand Jade & menolak klaim ganda")

    -- 22.6: Kado Pilihan (OptionalGift - Ingot + RMB 28601 + TYPE_MOUNT_EQUIPMENT=45 masuk inventori + relog persisten)
    local optInfo = find(send("C2S_GetOptionalGiftInfo", {}), "S2C_GetOptionalGiftInfo")
    local optSet = find(send("C2S_SetOptionalGift", {
        level_id = 1,
        gift_choices = {
            {slot_id = 1, gift_type = 1001, gift_id = 3}, -- type 45 (Mount Equipment) val 250
            {slot_id = 2, gift_type = 2001, gift_id = 28},
            {slot_id = 3, gift_type = 2005, gift_id = 58},
        },
    }), "S2C_SetOptionalGift")
    local meBefore = Inv.getAmount(acc22, Inv.TYPE_MOUNT_EQUIPMENT, 250)
    local optBuyMsgs = send("C2S_BuyOptionalGift", {level_id = 1})
    local optBuyRep = find(optBuyMsgs, "S2C_BuyOptionalGift")
    local optRmbOk, _, optRmbMsgs = buyPay(28601)
    local optRmbBuy = find(optRmbMsgs, "S2C_BuyOptionalGift")
    local optRmbRebuy = buyPay(28601)
    local optRelog = find(send("C2S_Flush", {}), "S2C_GetOptionalGiftInfo")
    check(optInfo and optInfo.ret == 1 and optSet and optSet.ret == 1
          and optBuyRep and optBuyRep.ret == 1 and Inv.getAmount(acc22, Inv.TYPE_MOUNT_EQUIPMENT, 250) == meBefore + 1
          and find(optBuyMsgs, "S2C_GetMountEquipmentInfo") ~= nil
          and optRmbOk == true and optRmbBuy and optRmbBuy.ret == 1 and optRmbRebuy == false
          and optRelog and optRelog.gift_user and #(optRelog.gift_user.buy_record or {}) >= 2,
        "22.6: Kado Pilihan Set+Buy Ingot (MountEquip 45 masuk inventori) + Buy RMB (28601) + tolak beli ulang + persisten relog")

    -- 22.7: Audit Lintas Paket Top-Up (OpenServerFund, Fund, LevelGift, SpecialFirstPay, LoginDiscount, LevelDiscount, BattlePass, LevelOrder, DailyGift, MonthlyCard)
    local okOSF, _, osfMsgs = buyPay(require("app.config.act_fund_group").get(1).pay_value)
    local ingBeforeOSF = Inv.getCurrency(acc22, 2)
    local osfClaim = find(send("C2S_ActFund", {id = 1010}), "S2C_ActFund")
    local ingAfterOSF = Inv.getCurrency(acc22, 2)
    local okOSFRebuy = buyPay(require("app.config.act_fund_group").get(1).pay_value)

    local fg1 = require("app.config.fund_group").indexOf(1)
    local okFG, _, fgMsgs = buyPay(fg1.pay_value)
    local okFGRebuy = buyPay(fg1.pay_value)

    local lwRow = nil
    local lwMod = require("app.config.act_level_welfare")
    for i = 1, lwMod.length() do
        local r = lwMod.indexOf(i)
        if (r.type or 0) ~= 1 and r.price_type == 99 and acc22.role.level >= (r.level or 0) then lwRow = r; break end
    end
    local okLW, _, lwMsgs = buyPay(lwRow.price_value)
    local okLWRebuy = buyPay(lwRow.price_value)

    local okSFP, _, sfpMsgs = buyPay(18366)
    local sfpClaim = find(send("C2S_GetFirstGiftAward", {gift_id = 1, hero_id = 0}), "S2C_GetFirstGiftAward")
    local okSFPRebuy = buyPay(18366)

    local okLD, _, ldMsgs = buyPay(12001)
    local okLDRebuy = buyPay(12001)

    local okLvD, _, lvdMsgs = buyPay(10401)
    local okLvDRebuy = buyPay(10401)

    local bpMasterPay = tonumber(PP.bpParam("battlepass_price2"))
    local okBP, _, bpMsgs = buyPay(bpMasterPay)
    local okBPRebuy = buyPay(bpMasterPay)

    local loRow = require("app.config.level_order_function").indexOf(1)
    local okLO, _, loMsgs = buyPay(loRow.pay_value)
    local okLORebuy = buyPay(loRow.pay_value)

    local okDG, _, dgMsgs = buyPay(25112)
    local okDGRebuy = buyPay(25112)

    local mc1 = require("app.config.act_monthcard").indexOf(1)
    local okMC, _, mcMsgs = buyPay(mc1.pay_value)
    local mcUse = find(send("C2S_UseMonthlyCard", {id = mc1.id}), "S2C_UseMonthlyCard")

    local relogAll = send("C2S_Flush", {})
    local rechRelog = find(relogAll, "S2C_GetRecharge")
    local osfRelog = find(relogAll, "S2C_GetActFund")
    local sfpRelog = find(relogAll, "S2C_GetFirstGiftInfo")
    local bpRelog = find(relogAll, "S2C_GetWarOrderInfo")
    local dgRelog = find(relogAll, "S2C_DailyGiftPkgInfo")

    check(okOSF and find(osfMsgs, "S2C_GetActFund") and find(osfMsgs, "S2C_BuyFund")
          and osfClaim and osfClaim.ret == 1 and ingAfterOSF == ingBeforeOSF + 300 and not okOSFRebuy
          and okFG and find(fgMsgs, "S2C_GetFundsInfo") and find(fgMsgs, "S2C_BuyFundTicket") and not okFGRebuy
          and okLW and find(lwMsgs, "S2C_GetActLevelWelfareInfo") and not okLWRebuy
          and okSFP and find(sfpMsgs, "S2C_GetFirstGiftInfo") and sfpClaim and sfpClaim.ret == 1 and not okSFPRebuy
          and okLD and find(ldMsgs, "S2C_BuyActLoginDiscount") and not okLDRebuy
          and okLvD and find(lvdMsgs, "S2C_BuyActLevelDiscount") and not okLvDRebuy
          and okBP and find(bpMsgs, "S2C_GetWarOrderInfo") and not okBPRebuy
          and okLO and find(loMsgs, "S2C_GetLevelOrderInfo") and not okLORebuy
          and okDG and find(dgMsgs, "S2C_DailyGiftPkgInfo") and not okDGRebuy
          and okMC and find(mcMsgs, "S2C_GetRecharge") and mcUse and mcUse.ret == 1
          and rechRelog and #(rechRelog.month_card or {}) >= 1 and rechRelog.month_card[1].using_state == false
          and osfRelog and #(osfRelog.group or {}) >= 1
          and sfpRelog and sfpRelog.gift and sfpRelog.gift[1] and sfpRelog.gift[1].Value == 1
          and bpRelog and bpRelog.war_order and bpRelog.war_order.war_order == 2
          and dgRelog and #(dgRelog.daily_recharge_get or {}) >= 1,
        "22.7: Seluruh 10 sistem Top-Up (OpenServerFund, Fund, LevelGift, SpecialFirstPay, Login/LevelDiscount, BattlePass, LevelOrder, DailyGift, MonthlyCard) beli 1x langsung aktif, tolak beli ulang, & 100% persisten relog",
        string.format("osf=%s/%s/%s fg=%s/%s lw=%s/%s sfp=%s/%s/%s ld=%s/%s lvd=%s/%s bp=%s/%s lo=%s/%s dg=%s/%s mc=%s/%s relog=%s/%s/%s/%s/%s",
            tostring(okOSF), tostring(osfClaim and osfClaim.ret), tostring(okOSFRebuy),
            tostring(okFG), tostring(okFGRebuy), tostring(okLW), tostring(okLWRebuy),
            tostring(okSFP), tostring(sfpClaim and sfpClaim.ret), tostring(okSFPRebuy),
            tostring(okLD), tostring(okLDRebuy), tostring(okLvD), tostring(okLvDRebuy),
            tostring(okBP), tostring(okBPRebuy), tostring(okLO), tostring(okLORebuy),
            tostring(okDG), tostring(okDGRebuy), tostring(okMC), tostring(mcUse and mcUse.ret),
            tostring(rechRelog and rechRelog.month_card and rechRelog.month_card[1] and rechRelog.month_card[1].using_state),
            tostring(osfRelog and #(osfRelog.group or {})),
            tostring(sfpRelog and sfpRelog.gift and sfpRelog.gift[1] and sfpRelog.gift[1].Value),
            tostring(bpRelog and bpRelog.war_order and bpRelog.war_order.war_order),
            tostring(dgRelog and #(dgRelog.daily_recharge_get or {}))))

    -- 22.8: Shop Berbayar (Kado Hot shop 51/52 + Toko Harmoni 66) -> beli 1x hadiah masuk inventori + S2C_GetShopInfo real-time + persisten relog
    local sfMod = require("app.config.shop_fix")
    local hotRow = nil
    for i = 1, sfMod.length() do
        local r = sfMod.indexOf(i)
        if r.shop_id == 51 and r.is_true == 1 and r.price1_type == 99 and (r.num_ban_value or 0) == 1 then
            hotRow = r; break
        end
    end
    local okHot, _, hotMsgs = buyPay(hotRow.price1_value)
    local hotNotice = find(hotMsgs, "S2C_RechargeNotice")
    local hotShopPush = find(hotMsgs, "S2C_GetShopInfo")
    local okHotRebuy = buyPay(hotRow.price1_value)
    local relogHotMsgs = send("C2S_Flush", {})
    local hotRelogCount = 0
    for _, m in ipairs(relogHotMsgs) do
        if m.name == "S2C_GetShopInfo" and m.msg and m.msg.shop_id == 51 and m.msg.fixed_shop then
            for _, g in ipairs(m.msg.fixed_shop.goods or {}) do
                if g.goods_id == hotRow.id then hotRelogCount = g.buy_count or 0 end
            end
        end
    end
    check(okHot == true and hotNotice and #(hotNotice.rewards or {}) > 0
          and hotShopPush and hotShopPush.shop_id == 51
          and okHotRebuy == false and hotRelogCount == 1,
        "22.8: Shop Berbayar (Kado Hot shop 51) beli 1x -> hadiah masuk & S2C_GetShopInfo ter-push, tolak beli ulang, & buy_count=1 persisten pasca relog")
end)()

-- =============================================================================
-- 23. PLAN FIX 23 (Sekte Total) + 4 Pintu Thousand Realm (Perburuan Harta, Pet Wish, Harta Abadi, Realm Xihe)
-- =============================================================================
print("\n--- 23. PLAN FIX 23 & 4 PINTU THOUSAND REALM ---")
;(function()
    -- 23.1: Thousand Realm — Perburuan Harta (Fish) & Realm Xihe (Avatar)
    local fInfo = find(send("C2S_FishActivityInfo", {}), "S2C_FishActivityInfo")
    local fDraw = find(send("C2S_DrawFishActivity", { draw_times = 30 }), "S2C_DrawFishActivity")
    local fRew  = find(send("C2S_FishActivityGetCntReward", { reward_id = 1 }), "S2C_FishActivityGetCntReward")
    local aInfo = find(send("C2S_AvatarActivityInfo", {}), "S2C_AvatarActivityInfo")
    local aDraw = find(send("C2S_DrawAvatarActivity", { draw_times = 5 }), "S2C_DrawAvatarActivity")
    check(fInfo and fInfo.ret == 1
          and fDraw and fDraw.ret == 1 and #(fDraw.add_records or {}) == 30 and (fDraw.week_cnt or 0) >= 30
          and fRew and fRew.ret == 1 and #(fRew.week_cnt_reward or {}) >= 1
          and aInfo and aInfo.ret == 1
          and aDraw and aDraw.ret == 1 and #(aDraw.add_records or {}) == 5,
        "23.1: Thousand Realm Perburuan Harta (Fish) & Realm Xihe (Avatar) Info/Draw/Reward RET_OK")

    -- 23.2: Thousand Realm — Pet Wish & Panggilan Harta Abadi (FixAct + SpecialAct Limit 5/6)
    local pInfo = find(send("C2S_PetDrawActInfo", {}), "S2C_PetDrawActInfo")
    local pDrawMsgs = send("C2S_PetDrawActRand", { draw_num = 5, cost_type = 2, pet_id = 101 })
    local pDraw = find(pDrawMsgs, "S2C_PetDrawActRand")
    local pInfoPush = find(pDrawMsgs, "S2C_PetDrawActInfo")
    local pAch  = find(send("C2S_PetDrawActAchieveReward", { achieve_id = 1 }), "S2C_PetDrawActAchieveReward")
    local fixId = 1000000
    local mInfo = find(send("C2S_FixActInfo", { act_id = fixId }), "S2C_FixActInfo")
    local mDraw = find(send("C2S_FixActDraw", { act_id = fixId, count = 20, mode = 0 }), "S2C_FixActDraw")
    local mRew  = find(send("C2S_GetFixActReward", { act_id = fixId, reward_id = 20, mode = 0 }), "S2C_GetFixActReward")
    local sInfo = find(send("C2S_SpecialActInfo", { act_type = 5 }), "S2C_SpecialActInfo")
    local sDraw = find(send("C2S_PlaySpecialActivity", { act_type = 5, cost_type = 2, draw_times = 5, param1 = 0 }), "S2C_PlaySpecialActivity")
    check(pInfo and pInfo.ret == 1 and pInfo.info
          and pDraw and pDraw.ret == 1 and #(pDraw.awards or {}) == 5 and pInfoPush and pInfoPush.ret == 1
          and pAch and pAch.ret == 1
          and mInfo and mInfo.ret == 1
          and mDraw and mDraw.ret == 1 and #(mDraw.awards or {}) == 20
          and mRew and mRew.ret == 1 and #(mRew.awards or {}) >= 1
          and sInfo and sInfo.ret == 1
          and sDraw and sDraw.ret == 1 and #(sDraw.awards or {}) == 5,
        "23.2: Thousand Realm Pet Wish & Panggilan Harta Abadi (Normal FixAct + Limit SpecialAct 5) RET_OK")

    -- 23.3: Sekte PLAN 23 — ensure active account in guild, today_max_exp > 0, GetGuildTaskReward
    local acc = G_OfflineDB:getCurrentAccount()
    local GH = require("app.offline.handlers.GuildHandler")
    if not acc.guild_id or acc.guild_id == 0 then
        local cMsgs = send("C2S_CreateGuild", { guild_name = "SektePlan23", icon = 1 })
        local cRes = find(cMsgs, "S2C_CreateGuild")
        check(cRes and cRes.ret == 1 and find(cMsgs, "S2C_GetGuildBase") ~= nil,
            "23.3a: CreateGuild mem-push S2C_GetGuildBase & seed Angpao Hari 1")
    end
    local g = GH.getGuild(acc.server_id, acc.guild_id)
    local built = GH.buildGuild(acc.server_id, g, acc)
    g.today_exp = math.max(g.today_exp or 0, built.today_max_exp or 15000)
    local tBox1 = find(send("C2S_GetGuildTaskReward", { box_id = 1 }), "S2C_GetGuildTaskReward")
    local tBox1Dup = find(send("C2S_GetGuildTaskReward", { box_id = 1 }), "S2C_GetGuildTaskReward")
    local ug = GH.buildUserGuild(acc)
    local hasBox1 = false
    for _, b in ipairs(ug.total_exp_reward or {}) do if b == 1 then hasBox1 = true end end
    check((built.today_max_exp or 0) > 0
          and tBox1 and tBox1.ret == 1 and #(tBox1.rewards or {}) > 0
          and tBox1Dup and tBox1Dup.ret ~= 1 and hasBox1,
        "23.3: today_max_exp > 0 (bebas NaN) & C2S_GetGuildTaskReward klaim 1x persisten di total_exp_reward")

    -- 23.4: Auto-Fill + Help + Donation History + PutGuildRedBag & OpenGuildRedBag real-time push
    local afMsgs = send("C2S_GuildCheckApplication", { application_id = 0, op = 3 })
    local afRes = find(afMsgs, "S2C_GuildCheckApplication")
    local multiRes = find(send("C2S_MultiSurGuildHelp", {}), "S2C_MultiSurGuildHelp")
    local donHist = find(send("C2S_GetGuildDonation", {}), "S2C_GetGuildDonation")
    local putMsgs = send("C2S_PutGuildRedBag", { id = 0, commond = "Hoki Sekte!" })
    local putRes = find(putMsgs, "S2C_PutGuildRedBag")
    local openMsgs = send("C2S_OpenGuildRedBag", { id = putRes and putRes.id or 1 })
    local openRes = find(openMsgs, "S2C_OpenGuildRedBag")
    check(afRes and afRes.ret == 1 and find(afMsgs, "S2C_GetGuildBase") ~= nil and find(afMsgs, "S2C_GetGuildMember") ~= nil
          and multiRes and multiRes.ret == 1
          and donHist and #(donHist.info or {}) >= 1
          and putRes and putRes.ret == 1 and find(putMsgs, "S2C_GuildRedBagRespondNew") ~= nil
          and openRes and openRes.ret == 1 and find(openMsgs, "S2C_GetUserGuild") ~= nil,
        "23.4: Auto-Fill push real-time + MultiSurGuildHelp mengisi GetGuildDonation + PutGuildRedBag & OpenGuildRedBag real-time push")

    -- 23.5: GuildActive, LeaderImpeachment & GuildCelebrate lengkap
    local actInfo = find(send("C2S_GetGuildActiveInfo", {}), "S2C_GetGuildActiveInfo")
    local actGain = find(send("C2S_GainGuildActiveAward", { baseId = 1, isRetrieve = false }), "S2C_GainGuildActiveAward")
    local impRes  = find(send("C2S_LeaderImpeachment", {}), "S2C_LeaderImpeachment")
    local cMenu   = find(send("C2S_GuildCelebrateGetFoodMenu", {}), "S2C_GuildCelebrateGetFoodMenu")
    local cBox    = find(send("C2S_GuildCelebrateOpenAwardBox", { box_id = 1 }), "S2C_GuildCelebrateOpenAwardBox")
    local cEnt    = find(send("C2S_GuildCelebrateEnter", {}), "S2C_GuildCelebrateEnter")
    local cMov    = find(send("C2S_GuildCelebrateUserMove", { pos = { x = 500, y = 300 }, turn = true }), "S2C_GuildCelebrateUserMove")
    local cTch    = find(send("C2S_GuildCelebrateUserTouch", { uid = 1, touch_parameter = {} }), "S2C_GuildCelebrateUserTouch")
    local cExp    = find(send("C2S_GuildCelebrateExpression", { expression_id = 1, expression_type = 1 }), "S2C_GuildCelebrateExpression")
    local cQuit   = find(send("C2S_GuildCelebrateQuit", {}), "S2C_GuildCelebrateQuit")
    check(actInfo and actInfo.ret == 1 and #(actInfo.guild_active_info or {}) > 0
          and actGain and actGain.ret == 1 and #(actGain.awards or {}) > 0
          and impRes and impRes.ret == 1
          and cMenu and cMenu.ret == 1 and #(cMenu.food_menu or {}) > 0
          and cBox and cBox.ret == 1 and #(cBox.awards or {}) > 0
          and cEnt and cEnt.ret == 1 and cEnt.sceneInfo ~= nil
          and cMov and cMov.ret == 1 and cTch and cTch.ret == 1
          and cExp and cExp.ret == 1 and cQuit and cQuit.ret == 1,
        "23.5: GuildActive + LeaderImpeachment + GuildCelebrate (Menu/Box/Enter/Move/Touch/Expr/Quit) semua RET_OK")

    -- 23.6: DailyGuildWar MOBA (12 C2S)
    local m1  = find(send("C2S_FetchMobaSimpleFightingData", {}), "S2C_FetchMobaSimpleFightingData")
    local m2  = find(send("C2S_FetchMobaFightingData", {}), "S2C_FetchMobaFightingData")
    local m3  = find(send("C2S_MobaSetIsRev", { isRev = true }), "S2C_MobaSetIsRev")
    local m4  = find(send("C2S_MobaGetGuildRank", {}), "S2C_MobaGetGuildRank")
    local m5  = find(send("C2S_FindMobaBattleReport", {}), "S2C_FindMobaBattleReport")
    local m6  = find(send("C2S_AddDefenders", { builds = { { bID = 1, defender = { { userID = acc.uid, pos = 1 } } } } }), "S2C_AddDefenders")
    local m7  = find(send("C2S_RemoveDefenders", { builds = { { bID = 1, defender = { { userID = acc.uid, pos = 1 } } } } }), "S2C_RemoveDefenders")
    local m8  = find(send("C2S_MoveDefenders", { fromBID = 1, fromPos = 1, toBID = 2, toPos = 1 }), "S2C_MoveDefenders")
    local m9  = find(send("C2S_OneKeyAddDefenders", {}), "S2C_OneKeyAddDefenders")
    local m10 = find(send("C2S_OneKeyClearDefenders", {}), "S2C_OneKeyClearDefenders")
    local m11 = find(send("C2S_MobaSetForce", { builds = { { bID = 101, forceIdx = 1 } } }), "S2C_MobaSetForce")
    local m12 = find(send("C2S_MobaEnemyBattle", { userID = 0, userName = "Rival", bID = 101, sID = acc.server_id, ail = false }), "S2C_MobaEnemyBattle")
    check(m1 and m1.ret == 1 and m2 and m2.ret == 1 and m3 and m3.ret == 1
          and m4 and m4.ret == 1 and m5 and m5.ret == 1 and m6 and m6.ret == 1
          and m7 and m7.ret == 1 and m8 and m8.ret == 1 and m9 and m9.ret == 1
          and m10 and m10.ret == 1 and m11 and m11.ret == 1
          and m12 and m12.ret == 1 and m12.isWin == true and #(m12.awards or {}) > 0,
        "23.6: Seluruh 12 C2S DailyGuildWar (MOBA) RET_OK + battle memberi hadiah")

    -- 23.7: GuildServerAnswer (4 C2S) + Guild Mail + Translate
    local ans1 = find(send("C2S_EnterNewAnswer", {}), "S2C_EnterNewAnswer")
    local ans2 = find(send("C2S_GuildAnswerChange", { question_no = 1, answer = 1 }), "S2C_GuildAnswerChange")
    local ans3 = find(send("C2S_SetGuildAnswerTime", { time_id = 1 }), "S2C_SetGuildAnswerTime")
    local ans4 = find(send("C2S_LeaveNewAnswer", {}), "S2C_LeaveNewAnswer")
    local mailR = find(send("C2S_Mail", { uid = 0, title = "Pengumuman", content = "Ayo Perang Sekte!" }), "S2C_Mail")
    local trR  = find(send("C2S_Translate", { type = 1, text = "Halo Sekte" }), "S2C_Translate")
    check(ans1 and ans1.ret == 1 and ans1.curQuestion ~= nil
          and ans2 and ans2.ret == 1 and ans3 and ans3.ret == 1 and ans4 and ans4.ret == 1
          and mailR and mailR.ret == 1
          and trR and trR.ret == 1 and trR.text == "Halo Sekte",
        "23.7: GuildServerAnswer (4 C2S) + C2S_Mail (Surat Sekte) + C2S_Translate RET_OK")
end)();

-- =============================================================================
-- BLOK 24: PLAN FIX 24 — Bug 6: Dunia Harmoni & Shop 66, CP Galeri Jenderal (+40%),
--          Red Dot Permanen Item Log, & Aktivasi Penuh MANOR (Normal + Fantasy)
-- =============================================================================
(function()
    print("\n--- Blok 24: PLAN FIX 24 (ActNezha/Shop66, CP HandBook +40%, Red Dot Item Log, Manor) ---")
    local IC = require("app.offline.handlers.ItemAndCollectionHandler")
    local RH = require("app.offline.handlers.RechargeHandler")
    local HT = require("app.offline.handlers.HeroAndTeamHandler")
    local SH = require("app.offline.handlers.ShopHandler")
    local AM = require("app.offline.handlers.ActivityAndMiniGameHandler")
    local payCfgMod = require("app.config.pay")

    -- Buat akun bersih di Server Normal (SEA-1 slot 24) Lv.21+ untuk uji menyeluruh
    send("C2S_Login", { token = ODB.makeLoginToken(1, 24), sid = 1 })
    send("C2S_Create", { name = "Plan24Norm", base_id = 7001 })
    send("C2S_Flush", {})
    local acc = G_OfflineDB:getCurrentAccount()
    acc.role.level = math.max(tonumber(acc.role.level) or 1, 21)
    Inv.add(acc, nil, Inv.TYPE_RESOURCE, 2, 5000) -- Ingot untuk Shop 66
    Inv.add(acc, nil, Inv.TYPE_ITEM, 7006, 20)    -- Harmoni untuk gacha 1x & 5x
    Inv.add(acc, nil, Inv.TYPE_ITEM, 102, 4)      -- Batu Faksi Oranye (102)
    Inv.add(acc, nil, Inv.TYPE_ITEM, 7007, 4)     -- Cuilian Ding (7007)
    Inv.add(acc, nil, Inv.TYPE_ITEM, 301, 2)      -- Elixir Manor (301)

    -- 24.1: Toko Harmoni (Shop 66): gratis (7020), Ingot (7027), dan RMB pay_id 13001 (7021)
    local s66 = find(send("C2S_GetShopInfo", { shop_id = 66 }), "S2C_GetShopInfo")
    local before7006 = Inv.getItem(acc, 7006)
    local bFreeMsgs = send("C2S_BuyShopGoods", { shop_id = 66, goods_id = 7020, buy_count = 1 })
    local bFree = find(bFreeMsgs, "S2C_BuyShopGoods")
    local bIngotMsgs = send("C2S_BuyShopGoods", { shop_id = 66, goods_id = 7027, buy_count = 1 })
    local bIngot = find(bIngotMsgs, "S2C_BuyShopGoods")
    local after7006 = Inv.getItem(acc, 7006)
    -- Uji paket berbayar Shop 66 (pay_id 13001 -> goods_id 7021, drop 7101) + urutan push S2C_GetShopInfo sebelum S2C_RechargeNotice
    local p13001 = payCfgMod.get(13001)
    local buyCap = {}
    local function midToName(mid)
        for k, v in pairs(MessageIDConst) do
            if v == mid and string.sub(k, 1, 7) == "ID_S2C_" then
                return string.sub(k, 4)
            end
        end
        return nil
    end
    local capRouter = {
        push = function(_, mid, m)
            table.insert(buyCap, { id = mid, msg = m })
            local nm = midToName(mid)
            if nm then table.insert(ALL_S2C, { name = nm, msg = m }) end
        end,
        reply = function(_, mid, m)
            table.insert(buyCap, { id = mid, msg = m })
            local nm = midToName(mid)
            if nm then table.insert(ALL_S2C, { name = nm, msg = m }) end
        end,
    }
    local payRewards = RH.purchase(capRouter, acc, p13001)
    local idxShopPush, idxNotice = 0, 0
    for i, ev in ipairs(buyCap) do
        if ev.id == MessageIDConst.ID_S2C_GetShopInfo and ev.msg.shop_id == 66 then idxShopPush = i end
        if ev.id == MessageIDConst.ID_S2C_RechargeNotice then idxNotice = i end
    end
    check(s66 and s66.ret == 1 and s66.shop_id == 66
          and bFree and bFree.ret == 1
          and bIngot and bIngot.ret == 1
          and after7006 == before7006 + 2
          and #(payRewards or {}) >= 1
          and SH.getFixBuyCount(acc, 66, 7021) >= 1
          and idxShopPush > 0 and idxNotice > idxShopPush,
        "24.1: Shop 66 gratis (7020), Ingot (7027) -> +2 Harmoni (7006), & paket RMB 13001 push S2C_GetShopInfo sebelum RechargeNotice",
        string.format("7006=%d->%d idxShop=%d idxNotice=%d", before7006, after7006, idxShopPush, idxNotice))

    -- 24.2: ActNezha (Perekrutan Harmoni) penuh + 10 C2S baru & last_free_time akurat
    local neEnt = find(send("C2S_ActNezhaEnter", {}), "S2C_ActNezhaEnter")
    local nePray = find(send("C2S_ActNezhaPrayHero", { hero_id = 1603 }), "S2C_ActNezhaPrayHero")
    local tNow = G_OfflineDB:getServerTime(acc.server_id)
    local neFree = find(send("C2S_ActNezhaGacha", { pray_count = 1, pray_type = 1 }), "S2C_ActNezhaGacha")
    local lastFreeTs = neFree and neFree.user_info and neFree.user_info.last_free_time or 0
    local neItem1 = find(send("C2S_ActNezhaGacha", { pray_count = 1, pray_type = 2 }), "S2C_ActNezhaGacha")
    local neItem5 = find(send("C2S_ActNezhaGacha", { pray_count = 5, pray_type = 2 }), "S2C_ActNezhaGacha")
    local neGuildAwd = find(send("C2S_ActNezhaParyGuildAward", { award_id = 1 }), "S2C_ActNezhaParyGuildAward")
    local neCampInfo = find(send("C2S_GetCampExchangeInfo", {}), "S2C_GetCampExchangeInfo")
    local neRockChg = find(send("C2S_ActNezhaCampRockChange", { org_typ1 = 6, org_value1 = 102, org_typ2 = 6, org_value2 = 7007, tar_typ1 = 6, tar_value1 = 106, count = 1 }), "S2C_ActNezhaCampRockChange")
    local neRockRec = find(send("C2S_ActNezhaGetRockChangeRecord", {}), "S2C_ActNezhaGetRockChangeRecord")
    local neRockBack = find(send("C2S_ActNezhaRockChangeBack", { res_id = 106, des_id = 102, count = 1 }), "S2C_ActNezhaRockChangeBack")
    local neGifts = find(send("C2S_ActNezhaGetAllGift", {}), "S2C_ActNezhaGetAllGift")
    local neMembers = find(send("C2S_ActNezhaGuildMembers", {}), "S2C_ActNezhaGuildMembers")
    local myGiftId = neGifts and neGifts.my_gifts and neGifts.my_gifts[1] and neGifts.my_gifts[1].gift_id or 0
    local gGiftId = neGifts and neGifts.guild_gifts and neGifts.guild_gifts[1] and neGifts.guild_gifts[1].gift_id or 0
    local memUid = neMembers and neMembers.members and neMembers.members[1] and neMembers.members[1].uid or 900001
    local memName = neMembers and neMembers.members and neMembers.members[1] and neMembers.members[1].name or "Bot"
    local neSendGift = find(send("C2S_ActNezhaSendGift", { uid = memUid, name = memName, gift_id = myGiftId }), "S2C_ActNezhaSendGift")
    local neRecvGift = find(send("C2S_ActNezhaReceiveGift", { uid = acc.uid, gift_id = gGiftId }), "S2C_ActNezhaReceiveGift")
    local neUpdStory = find(send("C2S_ActNezhaUpdateStory", { story_id = 1, node_id = 1 }), "S2C_ActNezhaUpdateStory")
    check(neEnt and neEnt.ret == 1
          and nePray and nePray.ret == 1
          and neFree and neFree.ret == 1 and lastFreeTs > 0 and math.abs(lastFreeTs - tNow) < 120
          and neItem1 and neItem1.ret == 1 and neItem5 and neItem5.ret == 1
          and (neItem5.progress or 0) > (neEnt.progress or 0)
          and neGuildAwd and neGuildAwd.ret == 1 and #(neGuildAwd.get_awards or {}) > 0
          and neCampInfo and neCampInfo.ret == 1 and (neCampInfo.end_time or 0) > (neCampInfo.start_time or 0)
          and neRockChg and neRockChg.ret == 1 and neRockChg.rock and neRockChg.rock.value == 106
          and neRockRec and neRockRec.ret == 1 and #(neRockRec.get_awards or {}) >= 1
          and neRockBack and neRockBack.ret == 1 and #(neRockBack.display_awards or {}) >= 1
          and neGifts and neGifts.ret == 1 and #(neGifts.guild_gifts or {}) >= 1 and #(neGifts.my_gifts or {}) >= 1
          and neMembers and neMembers.ret == 1 and #(neMembers.members or {}) >= 1
          and neSendGift and neSendGift.ret == 1
          and neRecvGift and neRecvGift.ret == 1 and #(neRecvGift.get_awards or {}) >= 1
          and neUpdStory and neUpdStory.ret == 1,
        "24.2: ActNezha lengkap (Enter/Gacha free+1x+5x, last_free_time akurat, GuildAward, CampRockChange/Record/Back, Gift/Members/Send/Recv)",
        string.format("ent=%s free=%s ts=%s i5=%s prog=%s->%s gAwd=%s camp=%s rChg=%s rRec=%s rBk=%s gft=%s mem=%s snd=%s rcv=%s",
            tostring(neEnt and neEnt.ret), tostring(neFree and neFree.ret), tostring(lastFreeTs),
            tostring(neItem5 and neItem5.ret), tostring(neEnt and neEnt.progress), tostring(neItem5 and neItem5.progress),
            tostring(neGuildAwd and neGuildAwd.ret), tostring(neCampInfo and neCampInfo.ret),
            tostring(neRockChg and neRockChg.ret), tostring(neRockRec and neRockRec.ret), tostring(neRockBack and neRockBack.ret),
            tostring(neGifts and neGifts.ret), tostring(neMembers and neMembers.ret),
            tostring(neSendGift and neSendGift.ret), tostring(neRecvGift and neRecvGift.ret)))

    -- 24.3: CP Aktivasi Galeri Jenderal urut ketat per grade (Biru < Ungu < Oranye < Merah < Emas) & +40% baseline
    local heroMod = require("app.config.hero")
    local sampleByColor = {}
    for i = 1, heroMod.length() do
        local row = heroMod.indexOf(i)
        if row and row.is_show ~= 0 and row.color and not sampleByColor[row.color] then
            sampleByColor[row.color] = row.id
        end
    end
    local colSaved = acc.modules.collection and acc.modules.collection.hero_photo
    acc.modules.collection = acc.modules.collection or {}
    local deltas = {}
    for _, clr in ipairs({3, 4, 5, 6, 7}) do
        local hid = sampleByColor[clr]
        acc.modules.collection.hero_photo = {}
        HT.recalcPower(acc)
        local pBase = acc.role.power
        local pctBase = IC.collectionBonusPct(acc)
        acc.modules.collection.hero_photo = {[tostring(hid)] = true}
        HT.recalcPower(acc)
        local pAfter = acc.role.power
        local pctAfter = IC.collectionBonusPct(acc)
        deltas[clr] = { cp = pAfter - pBase, pct = pctAfter - pctBase, hid = hid }
    end
    acc.modules.collection.hero_photo = colSaved or {}
    HT.recalcPower(acc)
    local expRedPct = IC.HERO_PHOTO_GRADE_BASE[6] * 1.40
    check(IC.BONUS_CAP == 15.0
          and deltas[3].cp > 0 and deltas[3].cp < deltas[4].cp
          and deltas[4].cp < deltas[5].cp and deltas[5].cp < deltas[6].cp
          and deltas[6].cp < deltas[7].cp
          and math.abs(deltas[6].pct - expRedPct) < 1e-6,
        "24.3: CP Aktivasi Galeri Jenderal monoton (Biru < Ungu < Oranye < Merah < Emas) & tepat +40% baseline (cap 15.0)",
        string.format("B=%d U=%d O=%d M=%d E=%d", deltas[3].cp, deltas[4].cp, deltas[5].cp, deltas[6].cp, deltas[7].cp))

    -- 24.4: Red Dot Permanen Item Log padam 100% di Lv.21 setelah semua hero diaktivasi (walau S2C_GetActHero kirim 15 hero emas)
    local testHero = sampleByColor[5] or 1508
    IC.recordResPhoto(acc, IC.RES_PHOTO_HERO, testHero, 1)
    acc.modules.collection.hero_photo[tostring(testHero)] = nil
    local actMsgs = send("C2S_ActiveHeroPhoto", { id = testHero })
    local idxUser, idxActRep = 0, 0
    for i, ev in ipairs(actMsgs) do
        if ev.name == "S2C_GetUser" then idxUser = i end
        if ev.name == "S2C_ActiveHeroPhoto" then idxActRep = i end
    end
    local resAfter = find(send("C2S_GetResPhoto", {}), "S2C_GetResPhoto")
    local stillInRes = false
    for _, rp in ipairs((resAfter and resAfter.res_photo) or {}) do
        if rp.res_type == 1 and rp.res_id == testHero then stillInRes = true end
    end
    -- Uji langsung HandBookHeroData:hasNewActJinHero() & hasNewRedJinHero() saat fitur emas belum terbuka (Lv.21)
    local origSM = _G.G_StorageManager
    local origFC = package.loaded["app.utils.logic.FunctionCheck"]
    local origUD2 = _G.G_UserData
    _G.G_StorageManager = { loadUser = function() return {} end, saveWithUser = function() end }
    package.loaded["app.utils.logic.FunctionCheck"] = { funcIsOpenedNoCommit = function() return false end }
    _G.G_UserData = { getSpells = function() return { getActHeros = function() return {7101,7102,7103,7104,7105,7106,7107,7108,7109,7110,7111,7112,7113,7114,7115} end } end }
    local HandBookHeroData = require("app.data.HandBookHeroData")
    local hbObj = setmetatable({
        _heroDatas = { { id = testHero, color = 5, camp = 1, open = true, canOpen = false } },
        _heroUpGolds = { [1603] = { id = 1603 } },
    }, { __index = HandBookHeroData })
    local _, jinNew = hbObj:hasNewActJinHero()
    local _, redJinNew = hbObj:hasNewRedJinHero()
    local jinOpen = hbObj:isHeroJinCanOpen()
    _G.G_StorageManager = origSM
    package.loaded["app.utils.logic.FunctionCheck"] = origFC
    _G.G_UserData = origUD2
    check(idxUser > 0 and idxActRep > idxUser
          and not stillInRes
          and jinNew == false and redJinNew == false and jinOpen == false,
        "24.4: S2C_GetUser sebelum S2C_ActiveHeroPhoto, hero aktif hilang dari S2C_GetResPhoto, & red dot Item Log Lv.21 padam total")

    -- 24.5: Aktivasi penuh MANOR (HomeData + HomeInviteData — 18 C2S, Normal + Fantasy)
    local function testManorSuite(label)
        local cur = G_OfflineDB:getCurrentAccount()
        cur.role.level = math.max(tonumber(cur.role.level) or 1, 21)
        Inv.add(cur, nil, Inv.TYPE_ITEM, 301, 2)
        Inv.add(cur, nil, Inv.TYPE_RESOURCE, 21, 500) -- Material dekorasi Manor (home_furniture_group 1001)
        local hi = find(send("C2S_GetHomeInfo", {}), "S2C_GetHomeInfo")
        local hInv = find(send("C2S_GetHomeInviteInfo", {}), "S2C_GetHomeInviteInfo")
        local hStage = find(send("C2S_Home_StageSet", {}), "S2C_Home_StageSet")
        local hDaily = find(send("C2S_Home_ReceieveAward", {}), "S2C_Home_ReceieveAward")
        local hSign1Msgs = send("C2S_HomeSignin_AwardGet", { id = 1 })
        local hSign1 = find(hSign1Msgs, "S2C_HomeSignin_AwardGet")
        local hSignNotify = find(hSign1Msgs, "S2C_HomeSigninData_Notify")
        local hSignMulti = find(send("C2S_HomeSignin_MultiAwardGet", {}), "S2C_HomeSignin_MultiAwardGet")
        local hPeach = find(send("C2S_HomePeachesGetReward", { ty1Num = 5, ty2Num = 2, gameId = 10000 }), "S2C_HomePeachesGetReward")
        local hElixMsgs = send("C2S_HomeEatElixir", { id = 301 })
        local hElix = find(hElixMsgs, "S2C_HomeEatElixir")
        local hElixPush = find(hElixMsgs, "S2C_GetElixirInfo")
        local hUnlock = find(send("C2S_Home_UnlockStore", { item_id = 1001, style = 1 }), "S2C_Home_UnlockStore")
        local hStyle = find(send("C2S_Home_ChangeStyle", { item_id = 1001, style = 2 }), "S2C_Home_ChangeStyle")
        local hDress = find(send("C2S_Home_ReplaceDress", { home_group_id = 1001 }), "S2C_Home_ReplaceDress")
        local hStory = find(send("C2S_HomeStoreShowStory", { home_store_id = 1001 }), "S2C_HomeStoreShowStory")
        local hPatrol = find(send("C2S_Home_HeroPatrol", { id = 1508, store_id = 1001 }), "S2C_Home_HeroPatrol")
        local hGuide = find(send("C2S_Home_GameGuide", { game_id = 10000 }), "S2C_Home_GameGuide")
        local hEvRew = find(send("C2S_Home_EvenGetReward", { id = 1 }), "S2C_Home_EvenGetReward")
        local area1 = (hInv and hInv.invite_mails and hInv.invite_mails[1] and hInv.invite_mails[1].invite_area) or 3
        local invId1 = (hInv and hInv.invite_mails and hInv.invite_mails[1] and hInv.invite_mails[1].invite_id) or 1
        local dInv = find(send("C2S_DealHomeInvite", { deal_area = area1, deal_type = 1 }), "S2C_DealHomeInvite")
        local dDem = find(send("C2S_DealHomeDemand", { deal_area = area1, deal_type = 1 }), "S2C_DealHomeDemand")
        local dKick = find(send("C2S_KickHomeAreaHero", { deal_area = area1 }), "S2C_KickHomeAreaHero")
        local dLeave = find(send("C2S_DealHomeLeave", { invite_id = invId1 }), "S2C_DealHomeLeave")
        local hiAfter = find(send("C2S_GetHomeInfo", {}), "S2C_GetHomeInfo")
        local styleSaved = false
        for _, it in ipairs((hiAfter and hiAfter.items) or {}) do
            if it.id == 1001 and it.style == 2 and it.show_story == true then styleSaved = true end
        end
        check(hi and hi.ret == 1 and (hi.signinData or 0) > 0
              and hInv and hInv.ret == 1 and #(hInv.invite_mails or {}) >= 1
              and hStage and hStage.ret == 1
              and hDaily and hDaily.ret == 1
              and hSign1 and hSign1.ret == 1 and hSignNotify ~= nil
              and hSignMulti and hSignMulti.ret == 1 and #(hSignMulti.awards or {}) >= 1
              and hPeach and hPeach.ret == 1 and #(hPeach.awards or {}) >= 1
              and hElix and hElix.ret == 1 and hElixPush ~= nil
              and hUnlock and hUnlock.ret == 1 and hStyle and hStyle.ret == 1
              and hDress and hDress.ret == 1 and hStory and hStory.ret == 1
              and hPatrol and hPatrol.ret == 1 and hGuide and hGuide.ret == 1
              and hEvRew and hEvRew.ret == 1
              and dInv and dInv.ret == 1 and dDem and dDem.ret == 1
              and dKick and dKick.ret == 1 and dLeave and dLeave.ret == 1 and #(dLeave.awards or {}) >= 1
              and styleSaved,
            "24.5 (" .. label .. "): Seluruh 18 C2S MANOR (HomeData + HomeInviteData) RET_OK, Koi/Elixir push real-time & dekorasi persisten",
            string.format("hi=%s sign=%s inv=%s stg=%s dly=%s s1=%s sm=%s pch=%s elx=%s unl=%s sty=%s drs=%s str=%s ptr=%s gd=%s ev=%s di=%s dd=%s dk=%s dl=%s sv=%s",
                tostring(hi and hi.ret), tostring(hi and hi.signinData), tostring(hInv and hInv.ret),
                tostring(hStage and hStage.ret), tostring(hDaily and hDaily.ret), tostring(hSign1 and hSign1.ret),
                tostring(hSignMulti and hSignMulti.ret), tostring(hPeach and hPeach.ret), tostring(hElix and hElix.ret),
                tostring(hUnlock and hUnlock.ret), tostring(hStyle and hStyle.ret), tostring(hDress and hDress.ret),
                tostring(hStory and hStory.ret), tostring(hPatrol and hPatrol.ret), tostring(hGuide and hGuide.ret),
                tostring(hEvRew and hEvRew.ret), tostring(dInv and dInv.ret), tostring(dDem and dDem.ret),
                tostring(dKick and dKick.ret), tostring(dLeave and dLeave.ret), tostring(styleSaved)))
    end
    testManorSuite("Normal SEA-1")
    -- Uji ulang Manor & Shop 66 di Server Fantasy (SEA-16 slot 24)
    send("C2S_Login", { token = ODB.makeLoginToken(16, 24), sid = 16 })
    send("C2S_Create", { name = "Plan24Fan", base_id = 7001 })
    send("C2S_Flush", {})
    local s66Fan = find(send("C2S_GetShopInfo", { shop_id = 66 }), "S2C_GetShopInfo")
    local bFreeFan = find(send("C2S_BuyShopGoods", { shop_id = 66, goods_id = 7020, buy_count = 1 }), "S2C_BuyShopGoods")
    check(s66Fan and s66Fan.ret == 1 and bFreeFan and bFreeFan.ret == 1,
        "24.5b (Fantasy SEA-16): Shop 66 berfungsi mulus di Server Fantasy")
    testManorSuite("Fantasy SEA-16")
end)()

-- =============================================================================
-- PLAN FIX 25: Bug 7 (Bagian 1/2) — Upstar Hero (HeroSkillLevelUp), Demo Skin
--              (HeroSkinAct), Pola Giliran Battle Dinamis, & gacha_skin_gift
-- =============================================================================
;(function()
    print("\n--- PLAN FIX 25: Bug 7A-7D (Upstar, HeroSkinAct, Dynamic Battle, gacha_skin_gift) ---")
    local Inv = require("app.offline.OfflineInventory")
    local BB = require("app.offline.OfflineBattleBuilder")
    local RH = require("app.offline.handlers.RechargeHandler")
    local ODB = G_OfflineDB
    local HSL = require("app.config.hero_skill_level")
    local HU = require("app.config.hero_union")
    local SI = require("app.config.skill_info")
    local PayCfg = require("app.config.pay")

    local function runPlan25ServerSuite(sid, slot, label)
        send("C2S_Login", { token = ODB.makeLoginToken(sid, slot), sid = sid })
        send("C2S_Create", { name = "P25_" .. sid, base_id = 7001 })
        send("C2S_Flush", {})
        local acc = ODB:getCurrentAccount()
        acc.role.level = 50
        acc.role.gacha_skin_gift = 0

        -- 25.1 (Bug 7A): Upstar Hero (Guanyin 2601 — Fragmen 12601 x120 & Buku Surga item 3 x1)
        local op = Inv.newOp(acc)
        local gy = Inv.createHero(acc, 2601, op)
        Inv.flush(G_OfflineRouter, op); runScheduler()
        send("C2S_ChangeHeroFormation", { pos = 2, hero_id = gy.id })
        -- Tanpa bahan: cost_type=1 dan cost_type=2 wajib ditolak (RET_ITEM_NOT_ENOUGH) tanpa ubah star_level
        local failF = find(send("C2S_HeroSkillLevelUp", { hero_id = gy.id, cost_type = 1 }), "S2C_HeroSkillLevelUp")
        local failB = find(send("C2S_HeroSkillLevelUp", { hero_id = gy.id, cost_type = 2 }), "S2C_HeroSkillLevelUp")
        check(failF and failF.ret ~= 1 and failB and failB.ret ~= 1 and (gy.star_level or 0) == 0,
            "25.1a (" .. label .. "): Upstar ditolak saat Fragmen/Buku Surga kurang & star_level tetap 0")

        -- Beri 360 Fragmen Guanyin (12601) + 3 Buku Surga (item 3)
        Inv.add(acc, nil, Inv.TYPE_FRAGMENT, 12601, 360)
        Inv.add(acc, nil, Inv.TYPE_ITEM, 3, 3)
        local cpBefore = acc.role.power or 0
        local allValidCfg = true
        local orderOk = true
        local prevCp = cpBefore
        local cpMonotonic = true
        for step = 1, 5 do
            local ctype = (step <= 3) and 1 or 2
            local msgs = send("C2S_HeroSkillLevelUp", { hero_id = gy.id, cost_type = ctype })
            local rep = find(msgs, "S2C_HeroSkillLevelUp")
            local idxOp, idxUser, idxRep = 0, 0, 0
            for i, ev in ipairs(msgs) do
                if ev.name == "S2C_OpObject" then idxOp = i end
                if ev.name == "S2C_GetUser" then idxUser = i end
                if ev.name == "S2C_HeroSkillLevelUp" then idxRep = i end
            end
            if not (idxOp > 0 and idxUser > 0 and idxRep > idxOp and idxRep > idxUser) then
                orderOk = false
            end
            if not (rep and rep.ret == 1) then
                allValidCfg = false
            else
                local sc = (rep.skill_type == 3) and HU.get(2601, rep.skill_level) or HSL.get(2601, rep.skill_type, rep.skill_level)
                if not (sc and SI.get(sc.skill_id)) then
                    allValidCfg = false
                end
            end
            if (acc.role.power or 0) <= prevCp then
                cpMonotonic = false
            end
            prevCp = acc.role.power or 0
        end
        local builtHero = Inv.buildHero(gy)
        local skillSum = (gy.normal_skill_lv or 0) + (gy.anger_skill_lv or 0) + (gy.unit_skill_lv or 0)
        check(gy.star_level == 5 and skillSum == 5
              and Inv.getFragment(acc, 12601) == 0 and Inv.getItem(acc, 3) == 1
              and gy.skill_up_cost_frag_num == 360 and gy.skill_up_cost_item_num == 2
              and builtHero.unit_skill_lv == (gy.unit_skill_lv or 0)
              and builtHero.star_level == 5
              and allValidCfg and orderOk and cpMonotonic and (acc.role.power or 0) > cpBefore,
            "25.1b (" .. label .. "): Upstar 5x (3x Fragmen + 2x Buku Surga) naikkan star_level=5, skill valid, bahan terpotong, OpObject/CP sebelum reply",
            string.format("star=%s sum=%d frag=%d book=%d valid=%s ord=%s cp=%d->%d",
                tostring(gy.star_level), skillSum, Inv.getFragment(acc, 12601), Inv.getItem(acc, 3),
                tostring(allValidCfg), tostring(orderOk), cpBefore, acc.role.power or 0))

        -- 25.2 (Bug 7B): Demo Skin (HeroSkinAct) & skin tampil di battle normal
        local function checkSkinDemo(skinId, heroBaseId)
            local actRep = find(send("C2S_HeroSkinAct", { skin_id = skinId }), "S2C_HeroSkinAct")
            local rptId = actRep and tonumber(actRep.battle_report_id) or 0
            local repMsg = rptId > 0 and find(send("C2S_GetNormalBattleReport", { report_id = rptId }), "S2C_GetNormalBattleReport") or nil
            local rpt = repMsg and repMsg.report or nil
            local w1 = rpt and rpt.waves and rpt.waves[1] or nil
            local hasSkinMem, hasFullAnger, r1Ult = false, false, false
            local ultId = BB.getSkillId(heroBaseId, 2, 0)
            for _, m in ipairs((w1 and w1.members) or {}) do
                if m.knight_id == heroBaseId and m.skin_id == skinId and (m.monster_id or 0) == 0 then
                    hasSkinMem = true
                    if m.anger == BB.ANGER_MAX then hasFullAnger = true end
                end
            end
            local t1 = w1 and w1.rounds and w1.rounds[1] and w1.rounds[1].turns and w1.rounds[1].turns[1]
            if t1 and t1.actions and t1.actions[1] and t1.actions[1].oneAttack then
                if t1.actions[1].oneAttack.skill_id == ultId then
                    r1Ult = true
                end
            end
            return actRep and actRep.ret == 1 and rptId > 0 and repMsg and repMsg.ret == 1 and hasSkinMem and hasFullAnger and r1Ult
        end
        local demoMahamayuri = checkSkinDemo(45072, 4507)
        local demoNezha = checkSkinDemo(16032, 1603)
        -- Uji skin terpasang pada hero pemain terbawa ke BattleMember.skin_id di battle normal
        gy.curskin = 26011
        local userTeam = BB.makeUserTeam(acc)
        local skinInUserTeam = false
        for _, u in ipairs(userTeam.units or {}) do
            if u.base_id == 2601 and u.skin_id == 26011 then skinInUserTeam = true end
        end
        check(demoMahamayuri and demoNezha and skinInUserTeam,
            "25.2 (" .. label .. "): HeroSkinAct (45072 Putri Mahamayuri & 16032 Nezha) hasilkan battle report valid dengan skin_id & Ulti R1; curskin terbawa di makeUserTeam",
            string.format("45072=%s 16032=%s userTeam=%s", tostring(demoMahamayuri), tostring(demoNezha), tostring(skinInUserTeam)))

        -- 25.3 (Bug 7C): Pola Giliran Battle Dinamis (Anti-Template) + Sinkronisasi Bar Anger 100%
        local initAngerSet = {}
        local r1Types = { [1] = 0, [2] = 0 }
        local angerSyncOk = true
        local fullAngerAlwaysUlt = true
        local function makeTeam6(ids, power, isUser)
            local units = {}
            for i, bid in ipairs(ids) do
                table.insert(units, {
                    base_id = bid, monster_id = 0, level = 60, rank_lv = (i <= 3) and 4 or 1,
                    star = 2, limit_lv = 0, power = power, pos = i + 3, is_leader = false,
                })
            end
            return { name = "T", base_id = ids[1], power = power * #ids, officer_level = 0, is_user = isUser, uid = 0, units = units }
        end
        local tA = makeTeam6({1601, 1602, 1603, 2601, 2602, 2603}, 50000, true)
        local tB = makeTeam6({3601, 3602, 3603, 4601, 4602, 4603}, 50000, false)
        for sIdx = 1, 10 do
            local rpt = BB.fight({ attacker = tA, defender = tB, seed = 25000 + sIdx * 97, max_round = 6, first_order = 1 })
            local w = rpt.waves[1]
            local tracked = {}
            local baseOf = {}
            for _, m in ipairs(w.members) do
                initAngerSet[m.anger] = true
                tracked[m.id] = m.anger
                baseOf[m.id] = m.knight_id
            end
            for ri, rd in ipairs(w.rounds) do
                for _, turn in ipairs(rd.turns) do
                    local actor = turn.member
                    local act1 = turn.actions and turn.actions[1]
                    if act1 and act1.oneAttack then
                        local sid = act1.oneAttack.skill_id
                        local ultId = BB.getSkillId(baseOf[actor] or 0, 2, 0)
                        local isUlt = (ultId > 0 and sid == ultId)
                        if ri == 1 then
                            r1Types[isUlt and 2 or 1] = r1Types[isUlt and 2 or 1] + 1
                        end
                        if (tracked[actor] or 0) >= BB.ANGER_MAX and ultId > 0 and not isUlt then
                            fullAngerAlwaysUlt = false
                        end
                    end
                    for _, act in ipairs(turn.actions or {}) do
                        for _, ag in ipairs(act.angers or {}) do
                            local cur = tracked[ag.member] or 0
                            if ag.type == 2 then
                                cur = cur + ag.value
                            elseif ag.type == 1 then
                                cur = cur - ag.value
                            end
                            if cur < 0 or cur > BB.ANGER_MAX then
                                angerSyncOk = false
                            end
                            tracked[ag.member] = cur
                        end
                    end
                end
            end
            for _, mf in ipairs(w.members_final) do
                if tracked[mf.id] ~= mf.anger then
                    angerSyncOk = false
                end
            end
        end
        local distinctInit = 0
        for _ in pairs(initAngerSet) do distinctInit = distinctInit + 1 end
        check(distinctInit >= 3 and r1Types[1] > 0 and r1Types[2] > 0 and angerSyncOk and fullAngerAlwaysUlt,
            "25.3 (" .. label .. "): 10 battle dinamis (init anger bervariasi 1..3, R1 ada BA & Skill proc, anger bar 100% sinkron, anger=4 wajib Ulti)",
            string.format("distinctInit=%d r1BA=%d r1Skill=%d sync=%s fullUlt=%s",
                distinctInit, r1Types[1], r1Types[2], tostring(angerSyncOk), tostring(fullAngerAlwaysUlt)))

        -- 25.4 (Bug 7D): Busana Indah Hongmeng ($99.99 / gacha_skin_gift) persisten lintas relog & tolak beli ke-2
        ODB:addVoucher(500, acc)
        local paySkin = PayCfg.get(18327)
        local okBuy1 = RH.confirmPay(paySkin, G_OfflineRouter)
        runScheduler()
        local hasSkinInCol = acc.modules.collection and acc.modules.collection.skins and acc.modules.collection.skins["46032"] ~= nil
        local roleFlagAfterBuy = acc.role.gacha_skin_gift
        -- Simulasi relog penuh (C2S_Login + C2S_Flush) -> S2C_GetUser.user.gacha_skin_gift harus tetap 1!
        send("C2S_Login", { token = ODB.makeLoginToken(sid, slot), sid = sid })
        local flRelog = send("C2S_Flush", {})
        local userRelog = find(flRelog, "S2C_GetUser")
        local relogFlag = userRelog and userRelog.user and userRelog.user.gacha_skin_gift or 0
        -- Coba beli ke-2 via confirmPay & C2S_CouponRecharge -> wajib ditolak!
        local okBuy2, reason2 = RH.confirmPay(paySkin, G_OfflineRouter)
        runScheduler()
        local cp2Msgs = send("C2S_CouponRecharge", { pay_id = 18327 })
        local cp2Rep = find(cp2Msgs, "S2C_CouponRecharge")
        local cp2Notify = find(cp2Msgs, "S2C_GachaSkinGiftNotify")
        check(okBuy1 == true and roleFlagAfterBuy == 1 and hasSkinInCol
              and relogFlag == 1
              and okBuy2 == false and reason2 == "limit"
              and cp2Rep and cp2Rep.ret ~= 1 and cp2Notify and cp2Notify.gacha_skin_gift == 1,
            "25.4 (" .. label .. "): gacha_skin_gift ($99.99) persisten lintas relog (S2C_GetUser.gacha_skin_gift=1) & pembelian ke-2 ditolak",
            string.format("buy1=%s flag=%s skin=%s relog=%s buy2=%s(%s) cp2=%s",
                tostring(okBuy1), tostring(roleFlagAfterBuy), tostring(hasSkinInCol),
                tostring(relogFlag), tostring(okBuy2), tostring(reason2), tostring(cp2Rep and cp2Rep.ret)))
    end

    runPlan25ServerSuite(1, 25, "Normal SEA-1")
    runPlan25ServerSuite(16, 25, "Fantasy SEA-16")
end)()

-- ----------------------------------------------------------------
-- Blok 26 (PLAN FIX 26 - Bug 7 Bagian 2/2):
--   7E: RankShowData (4 C2S: GetRankShowInfo, GetCrossRankShowInfo, LikeRankShow, SetRankShowDeclaration)
--   7F: Cap Level Bot < Level Pemain (Lv.1/15/30/60) & Real-Time Leaderboard/OpenRank
--   7G: Lelang Anti-Stuck (World Auction harian tanpa Sekte, order_id/cfg valid, 3 C2S AuctionOffline*)
--   7H: Roda Harta Preview Hadiah tidak kosong di Hari 1 + C2S_SetSpecialSlot real-time
--   7I: Benefit -> Pertama Selesaikan Spirit Ground (DungeonFD 2 C2S + anti double-claim)
-- ----------------------------------------------------------------
section("Blok 26 (PLAN FIX 26): RankShow, Bot Level Cap & Real-Time LB, Lelang, Roda Harta, Spirit Ground FD (Normal & Fantasy)")
;(function()
    local ODB = require("app.offline.OfflineDB")
    local Inv = require("app.offline.OfflineInventory")
    local Eng = require("app.offline.OfflineBotEngine")
    local SH  = require("app.offline.handlers.StageAndDungeonHandler")
    local PS  = require("app.offline.OfflineProgressSync")
    local AuctionCfg = require("app.config.auction")

    local function runPlan26ServerSuite(sid, slot, label)
        send("C2S_Login", { token = ODB.makeLoginToken(sid, slot), sid = sid })
        send("C2S_Create", { name = "P26_" .. sid, type = 1 })
        send("C2S_Flush", {})
        local acc = G_OfflineDB:getCurrentAccount()
        check(acc ~= nil, "26.0 (" .. label .. "): akun uji PLAN 26 berhasil dibuat")

        -- Pastikan punya cukup resource & tidak tergabung di Sekte untuk uji Lelang Dunia
        acc.guild_id = 0
        acc.currencies["2"] = 50000
        acc.role.power = 50000000

        -- 26.1 (7E): RankShowData (4 C2S)
        local rsMsgs = send("C2S_GetRankShowInfo", {})
        local rsRep = find(rsMsgs, "S2C_GetRankShowInfo")
        local rsValid = rsRep and rsRep.ret == 1 and type(rsRep.infos) == "table" and #rsRep.infos >= 3
            and rsRep.today_like_num == 5
        local rsFieldsOk = true
        if rsValid then
            for _, info in ipairs(rsRep.infos) do
                local ui = info.user_info
                if not ui or (ui.leader or 0) <= 0 or ui.avatar_skin_id == nil or (ui.guild_flag or 0) < 1 then
                    rsFieldsOk = false
                end
            end
        end
        local crsMsgs = send("C2S_GetCrossRankShowInfo", {})
        local crsRep = find(crsMsgs, "S2C_GetCrossRankShowInfo")
        local targetInfo = rsValid and rsRep.infos[1] or nil
        local targetUid = targetInfo and targetInfo.user_info.user_id or 0
        local targetSid = targetInfo and targetInfo.user_info.server_id or sid
        local preLikeNum = targetInfo and targetInfo.like_num or 0
        local preGold = Inv.getAmount(acc, Inv.TYPE_RESOURCE, Inv.RES_GOLD)
        local like1Msgs = send("C2S_LikeRankShow", { like_user = targetUid, like_sid = targetSid })
        local like1Rep = find(like1Msgs, "S2C_LikeRankShow")
        local postGold = Inv.getAmount(acc, Inv.TYPE_RESOURCE, Inv.RES_GOLD)
        local like2Msgs = send("C2S_LikeRankShow", { like_user = targetUid, like_sid = targetSid })
        local like2Rep = find(like2Msgs, "S2C_LikeRankShow")
        local decMsgs = send("C2S_SetRankShowDeclaration", { declaration = "Raja Kera Abadi!" })
        local decRep = find(decMsgs, "S2C_SetRankShowDeclaration")
        local rsAfterDec = find(send("C2S_GetRankShowInfo", {}), "S2C_GetRankShowInfo")
        local foundDec = false
        for _, info in ipairs(rsAfterDec and rsAfterDec.infos or {}) do
            if info.user_info and info.user_info.user_id == acc.uid and info.declaration == "Raja Kera Abadi!" then
                foundDec = true
            end
        end
        check(rsValid and rsFieldsOk
              and crsRep and crsRep.ret == 1 and #(crsRep.infos or {}) >= 3
              and like1Rep and like1Rep.ret == 1 and like1Rep.today_like_num == 4 and like1Rep.like_num == preLikeNum + 1
              and postGold > preGold
              and like2Rep and like2Rep.ret ~= 1
              and decRep and decRep.ret == 1 and decRep.declaration == "Raja Kera Abadi!" and foundDec,
            "26.1 (" .. label .. "): RankShow 4 C2S (Server/Cross/Like+hadiah+anti-double/Declaration) semua RET_OK & valid",
            string.format("rs=%s fields=%s crs=%s like1=%s like2=%s dec=%s foundDec=%s",
                tostring(rsValid), tostring(rsFieldsOk), tostring(crsRep and crsRep.ret),
                tostring(like1Rep and like1Rep.ret), tostring(like2Rep and like2Rep.ret),
                tostring(decRep and decRep.ret), tostring(foundDec)))

        -- 26.2 (7F): Cap Level Bot < Level Pemain (Lv.1, Lv.15, Lv.30, Lv.60) & Real-Time LB
        local lvCapAllOk = true
        local lvCapDiag = {}
        for _, testLv in ipairs({1, 15, 30, 60}) do
            acc.role.level = testLv
            Eng.invalidateServer(sid)
            local cache = Eng.getServerBots(sid)
            local maxBotLv = 0
            for _, b in ipairs(cache and cache.sorted or {}) do
                if (b.level or 0) > maxBotLv then maxBotLv = b.level end
            end
            local okLv = (testLv == 1) and (maxBotLv == 1) or (maxBotLv < testLv and maxBotLv >= 1)
            if not okLv then lvCapAllOk = false end
            table.insert(lvCapDiag, string.format("lv%d->maxBot%d", testLv, maxBotLv))
        end
        acc.role.level = 30
        acc.role.exp = 0
        Eng.invalidateServer(sid)
        local rkLv = find(send("C2S_GetRank", { rank_type = 1 }), "S2C_GetRank")
        local rkOpenLv = find(send("C2S_GetRank", { rank_type = 54 }), "S2C_GetRank")
        local rkCp = find(send("C2S_GetRank", { rank_type = 2 }), "S2C_GetRank")
        PS.seedFromInitial(acc)
        captured = {}
        SH.addRoleExp(acc, 500000, G_OfflineRouter)
        runScheduler()
        local pushedOpenNotify = find(captured, "S2C_OpenRankNotify")
        local pushedOpenScore = find(captured, "S2C_OpenRankMyScoreNotify")
        local pushedOpenInfo = find(captured, "S2C_GetOpenRankInfo")
        local pushedRank = find(captured, "S2C_GetRank")
        local cacheAfterUp = Eng.getServerBots(sid)
        local maxBotAfterUp = 0
        for _, b in ipairs(cacheAfterUp and cacheAfterUp.sorted or {}) do
            if (b.level or 0) > maxBotAfterUp then maxBotAfterUp = b.level end
        end
        check(lvCapAllOk
              and rkLv and rkLv.ret == 1 and rkLv.self_rank == 1
              and rkOpenLv and rkOpenLv.ret == 1 and rkOpenLv.self_rank == 1
              and rkCp and rkCp.ret == 1 and rkCp.self_rank == 1
              and acc.role.level > 30 and maxBotAfterUp < acc.role.level
              and pushedOpenNotify ~= nil and pushedOpenScore ~= nil and pushedOpenInfo ~= nil and pushedRank ~= nil,
            "26.2 (" .. label .. "): Bot level selalu < level pemain (Lv.1/15/30/60), Rank#1 Lv.30, & push LB real-time pasca naik level",
            string.format("%s | selfRank=(%s,%s,%s) lv=%d maxBot=%d pushes=(%s,%s,%s,%s)",
                table.concat(lvCapDiag, ","), tostring(rkLv and rkLv.self_rank), tostring(rkOpenLv and rkOpenLv.self_rank),
                tostring(rkCp and rkCp.self_rank), acc.role.level, maxBotAfterUp,
                tostring(pushedOpenNotify ~= nil), tostring(pushedOpenScore ~= nil),
                tostring(pushedOpenInfo ~= nil), tostring(pushedRank ~= nil)))

        -- 26.3 (7G): Lelang (World Auction tanpa Sekte, order_id/config valid, Bid & Buyout, 3 C2S AuctionOffline*)
        local allAucMsgs = send("C2S_GetAllAuctionInfo", {})
        local allAuc = find(allAucMsgs, "S2C_GetAllAuctionInfo")
        local worldSession = nil
        for _, s in ipairs(allAuc and allAuc.auctions or {}) do
            if s.main_type == 2 and s.config_id == 201 and #(s.auction_items or {}) > 0 then
                worldSession = s
                break
            end
        end
        local itemsCfgValid = (worldSession ~= nil)
        if worldSession then
            for _, it in ipairs(worldSession.auction_items) do
                local aRow = AuctionCfg.get(it.config_id)
                local cName = aRow and aRow.cfg_name or ""
                local okMod, cMod = pcall(require, "app.config." .. cName)
                if not aRow or cName == "" or not okMod or not cMod or not cMod.get or not cMod.get(it.order_id) then
                    itemsCfgValid = false
                end
            end
        end
        local bidItem = worldSession and worldSession.auction_items[1]
        local buyItem = worldSession and worldSession.auction_items[2]
        local bidMsgs = bidItem and send("C2S_Auction", { main_type = 2, config_id = 201, item_id = bidItem.id, auction_type = 1, now_price = 0 }) or {}
        local bidRep = find(bidMsgs, "S2C_Auction")
        local buyMsgs = buyItem and send("C2S_Auction", { main_type = 2, config_id = 201, item_id = buyItem.id, auction_type = 2, now_price = 0 }) or {}
        local buyRep = find(buyMsgs, "S2C_Auction")
        local preDia = Inv.getAmount(acc, Inv.TYPE_RESOURCE, 2)
        local offSetRep = find(send("C2S_AuctionOfflineSetGood", { goods = {{ good_id = 1001, cnt = 2, pay_price = 500 }} }), "S2C_AuctionOfflineSetGood")
        local afterSetDia = Inv.getAmount(acc, Inv.TYPE_RESOURCE, 2)
        local offInfo1 = find(send("C2S_AuctionOfflineInfo", {}), "S2C_AuctionOfflineInfo")
        local offUpdRep = find(send("C2S_AuctionOfflineUpdateGood", { good = { good_id = 1001, cnt = 1, pay_price = 500 } }), "S2C_AuctionOfflineUpdateGood")
        local afterUpdDia = Inv.getAmount(acc, Inv.TYPE_RESOURCE, 2)
        local offDelRep = find(send("C2S_AuctionOfflineDeleteGood", { ids = {1001} }), "S2C_AuctionOfflineDeleteGood")
        local afterDelDia = Inv.getAmount(acc, Inv.TYPE_RESOURCE, 2)
        local offInfo2 = find(send("C2S_AuctionOfflineInfo", {}), "S2C_AuctionOfflineInfo")
        check(allAuc and allAuc.ret == 1 and allAuc.isBegin == true and allAuc.isEnd == true
              and worldSession ~= nil and itemsCfgValid
              and bidRep and bidRep.ret == 1 and buyRep and buyRep.ret == 1
              and offSetRep and offSetRep.ret == 1 and afterSetDia == preDia - 1000
              and offInfo1 and #(offInfo1.goods or {}) == 1
              and offUpdRep and offUpdRep.ret == 1 and afterUpdDia == preDia - 500
              and offDelRep and offDelRep.ret == 1 and afterDelDia == preDia
              and offInfo2 and #(offInfo2.goods or {}) == 0,
            "26.3 (" .. label .. "): Lelang Dunia tanpa Sekte valid (isBegin/isEnd/order_id), Bid/Buyout & 3 C2S AuctionOffline* RET_OK",
            string.format("world=%s cfgOk=%s bid=%s buy=%s off=(%s,%s,%s) dia=(%d->%d->%d->%d)",
                tostring(worldSession ~= nil), tostring(itemsCfgValid),
                tostring(bidRep and bidRep.ret), tostring(buyRep and buyRep.ret),
                tostring(offSetRep and offSetRep.ret), tostring(offUpdRep and offUpdRep.ret), tostring(offDelRep and offDelRep.ret),
                preDia, afterSetDia, afterUpdDia, afterDelDia))

        -- 26.4 (7H): Roda Harta Hari 1 Preview Hadiah tidak kosong & C2S_SetSpecialSlot push real-time
        local oldGUserData = G_UserData
        G_UserData = {
            getBase = function()
                return { getOpenServerDayNum = function() return 1 end }
            end
        }
        package.loaded["app.scene.view.turntableActivity.TurntableActivityHelper"] = nil
        local okTH, TH = pcall(require, "app.scene.view.turntableActivity.TurntableActivityHelper")
        local skillBags = okTH and TH and TH.getCanSelectSkillBags and TH.getCanSelectSkillBags() or {}
        local skillMerges = okTH and TH and TH.getCanSelectSkillMerges and TH.getCanSelectSkillMerges() or {}
        local probBag = okTH and TH and TH.getRewardProbItemSkillBag and TH.getRewardProbItemSkillBag() or nil
        G_UserData = oldGUserData
        local chosenBagId = (skillBags[1] and skillBags[1].value) or 1301
        local setSlotMsgs = send("C2S_SetSpecialSlot", { slot = 1, award_type = 11, award_base_id = chosenBagId })
        local setSlotRep = find(setSlotMsgs, "S2C_SetSpecialSlot")
        local pushedTT = find(setSlotMsgs, "S2C_GetTurnTableInfo")
        local slot1Info = nil
        for _, info in ipairs(pushedTT and pushedTT.turn_table_info or {}) do
            if info.slot == 1 then slot1Info = info; break end
        end
        check(okTH and #skillBags > 0 and #skillMerges > 0 and probBag ~= nil
              and setSlotRep and setSlotRep.ret == 1
              and pushedTT and slot1Info and slot1Info.award_type == 11 and slot1Info.award_value == chosenBagId,
            "26.4 (" .. label .. "): Roda Harta Hari 1 punya pilihan SkillBag & Merge (>0) dan C2S_SetSpecialSlot push S2C_GetTurnTableInfo real-time",
            string.format("bags=%d merges=%d setSlot=%s slot1=(%s,%s)",
                #skillBags, #skillMerges, tostring(setSlotRep and setSlotRep.ret),
                tostring(slot1Info and slot1Info.award_type), tostring(slot1Info and slot1Info.award_value)))

        -- 26.5 (7I): Benefit -> Pertama Selesaikan Spirit Ground (DungeonFD)
        local fdInfo1 = find(send("C2S_GetMultiDungeonFirstPassInfo", {}), "S2C_GetMultiDungeonFirstPassInfo")
        captured = {}
        SH.recordMultiDungeonFirstPass(acc, 1, G_OfflineRouter)
        runScheduler()
        local fdPushed = find(captured, "S2C_GetMultiDungeonFirstPassInfo")
        local fdDiff1 = fdPushed and fdPushed.infos and fdPushed.infos[1]
        local meInUsers = false
        for _, u in ipairs(fdDiff1 and fdDiff1.users or {}) do
            if u.user_id == acc.uid then meInUsers = true end
        end
        local aw1Msgs = send("C2S_GetMultiDungeonFirstPassAward", { award_type = 1, difficulty = 1 })
        local aw1Rep = find(aw1Msgs, "S2C_GetMultiDungeonFirstPassAward")
        local aw1Pushed = find(aw1Msgs, "S2C_GetMultiDungeonFirstPassInfo")
        local aw1Dup = find(send("C2S_GetMultiDungeonFirstPassAward", { award_type = 1, difficulty = 1 }), "S2C_GetMultiDungeonFirstPassAward")
        local aw2Msgs = send("C2S_GetMultiDungeonFirstPassAward", { award_type = 2, difficulty = 1 })
        local aw2Rep = find(aw2Msgs, "S2C_GetMultiDungeonFirstPassAward")
        local aw2Pushed = find(aw2Msgs, "S2C_GetMultiDungeonFirstPassInfo")
        local aw2Dup = find(send("C2S_GetMultiDungeonFirstPassAward", { award_type = 2, difficulty = 1 }), "S2C_GetMultiDungeonFirstPassAward")
        check(fdInfo1 and fdInfo1.ret == 1 and #(fdInfo1.infos or {}) == 10
              and fdDiff1 and fdDiff1.is_pass == true and meInUsers
              and aw1Rep and aw1Rep.ret == 1 and #(aw1Rep.awards or {}) == 2 and aw1Pushed and #(aw1Pushed.passUserAward or {}) == 1
              and aw1Dup and aw1Dup.ret ~= 1
              and aw2Rep and aw2Rep.ret == 1 and #(aw2Rep.awards or {}) == 2 and aw2Pushed and #(aw2Pushed.allUserAward or {}) == 1
              and aw2Dup and aw2Dup.ret ~= 1,
            "26.5 (" .. label .. "): Spirit Ground DungeonFD 10 tingkat valid, recordFirstPass + klaim award tipe 1 & 2 real-time + anti double-claim",
            string.format("infos=%d pass=%s me=%s aw1=%s dup1=%s aw2=%s dup2=%s",
                #(fdInfo1 and fdInfo1.infos or {}), tostring(fdDiff1 and fdDiff1.is_pass), tostring(meInUsers),
                tostring(aw1Rep and aw1Rep.ret), tostring(aw1Dup and aw1Dup.ret),
                tostring(aw2Rep and aw2Rep.ret), tostring(aw2Dup and aw2Dup.ret)))
    end

    runPlan26ServerSuite(5, 1, "Normal SEA-5")
    runPlan26ServerSuite(20, 1, "Fantasy SEA-20")
end)()

-- simpan semua S2C untuk divalidasi validate_proto.py terhadap cs.proto
local out = io.open(WRITABLE .. "/captured_s2c.json", "wb")
out:write(json.encode(ALL_S2C)); out:close()
print(string.format("\nHASIL: %d PASS, %d FAIL", PASS, FAIL))
os.exit(FAIL == 0 and 0 or 1)
