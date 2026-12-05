-- =============================================================================
-- OfflineRollNoticeGenerator.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_3 / Plan 9 : Pita pengumuman (跑马灯) mengikuti jam HP
--
-- Mengirim S2C_RollNotice (30045) berkala selama ada sesi akun aktif. Format pesan
-- sama dengan server asli (RollNoticeData:pullMsg -> config paomadeng):
--   notice_id = id paomadeng, msg = parameter "nama|1|pangkat,heroId|12,..." (urut placeholder)
--   location  = {1} pita atas (tambahkan 2 di LOCATION agar ikut tampil di chat Sistem)
--
-- Kepadatan menurut jam HP (os.date, BUKAN jam server NEXTDAY):
--   00:00-00:59  sisa malam   30-60 dtk
--   01:00-05:59  dini hari   120-240 dtk
--   06:00-11:29  pagi         45-90 dtk
--   11:30-13:59  istirahat    15-35 dtk
--   14:00-18:29  sore         30-60 dtk
--   18:30-23:59  prime-time    8-20 dtk (30% beruntun: 1 pengumuman lagi 2-4 dtk kemudian)
--
-- Pelaku: 1.000 bot server tsb (atau akun User lain di server yang sama).
--   BOT_OFF -> hanya akun User lain. DEV-31 -> bot/akun dari semua server aktif dengan
--   tag "[SEA-X] ", dan tidak ada pengumuman sama sekali jika BOT_OFF.
-- Isi menyesuaikan Server Day (Day 1-3 oranye, Day 4+ merah, Day 15+ merah-emas).
--
-- Catatan: client hanya menampilkan pita jika ChapterDataHelper.isMainFirstFinish()
-- (bab pertama story selesai) -> akan terlihat setelah handler Stage Batch 4 aktif.
-- =============================================================================

local OfflineRollNoticeGenerator = {}
local Gen = OfflineRollNoticeGenerator

local Engine = require("app.offline.OfflineBotEngine")

Gen.TICK = 1.0
Gen.LOCATION = {1, 2}
Gen.BURST_CHANCE = 0.3

-- jam dalam format hhmm
Gen.WINDOWS = {
    {from = 0,    to = 59,   min = 30,  max = 60},
    {from = 100,  to = 559,  min = 120, max = 240},
    {from = 600,  to = 1129, min = 45,  max = 90},
    {from = 1130, to = 1359, min = 15,  max = 35},
    {from = 1400, to = 1829, min = 30,  max = 60},
    {from = 1830, to = 2359, min = 8,   max = 20, burst = true},
}

-- id paomadeng & notice_type (RollNoticeConst)
Gen.NOTICE = {
    RECRUIT_BY_COLOR = {[3] = 29, [4] = 29, [5] = 30, [6] = 32, [7] = 33},
    RECRUIT_LUCKY = 31,
    HERO_RANK = 20,
    ARENA = 51,
    PET_STAGE = 61,
}
local TYPE_HERO_RANK, TYPE_HERO_GET, TYPE_ARENA = 2, 3, 5
local PARAM_USER, PARAM_HERO = 1, 12

local state = {
    handle = nil,
    left = nil,
    burstPending = false,
    sent = 0,
}

local function log(fmt, ...)
    print("[RollNoticeGen] " .. string.format(fmt, ...))
end

local function DBClass()
    return require("app.offline.OfflineDB")
end

-- -----------------------------------------------------------------------------
-- Jadwal
-- -----------------------------------------------------------------------------
function Gen.getWindow(t)
    t = t or os.date("*t")
    local hhmm = (t.hour or 0) * 100 + (t.min or 0)
    for _, w in ipairs(Gen.WINDOWS) do
        if hhmm >= w.from and hhmm <= w.to then
            return w
        end
    end
    return Gen.WINDOWS[#Gen.WINDOWS]
end

-- detik sampai pengumuman berikutnya
function Gen.nextInterval(t, rnd)
    rnd = rnd or math.random
    local w = Gen.getWindow(t)
    return w.min + math.floor(rnd() * (w.max - w.min + 1)), w
end

-- -----------------------------------------------------------------------------
-- Pemilihan pelaku
-- -----------------------------------------------------------------------------
local function paomadengExists(id)
    local ok, cfg = pcall(require, "app.config.paomadeng")
    if not ok or not cfg then
        return true   -- tanpa config (harness): anggap ada
    end
    local okGet, row = pcall(cfg.get, id)
    return okGet and row ~= nil
end

local function cleanName(s)
    return (string.gsub(tostring(s or ""), "[,#|]", ""))
end

-- actor = {uid, sid, name, officer_level, heroes={{base_id,rank_lv}}, power_rank, kind}
local function actorFromBot(bot, tag)
    return {
        kind = "bot", uid = bot.uid, sid = bot.sid, name = (tag or "") .. bot.name,
        officer_level = bot.officer_level, heroes = bot.heroes, power_rank = bot.power_rank,
        bot = bot,
    }
end

local function actorFromAcc(acc, tag)
    local heroes = {}
    local list = acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}
    for _, h in pairs(list) do
        table.insert(heroes, {base_id = h.base_id, rank_lv = h.rank_lv or 0, is_main = h.is_main})
    end
    table.sort(heroes, function(a, b) return a.base_id < b.base_id end)
    local name = (acc.name and acc.name ~= "") and acc.name or ("Slot #" .. tostring(acc.slot))
    return {
        kind = "user", uid = acc.uid, sid = acc.server_id, name = (tag or "") .. name,
        officer_level = acc.role and acc.role.officer_level or 0, heroes = heroes, acc = acc,
    }
end

-- Kandidat server sumber pelaku untuk akun aktif (nil = tidak ada pengumuman)
function Gen.getSourceServers(acc)
    local db = G_OfflineDB
    if db:isDevServer(acc.server_id) then
        if not Engine.isBotVisible() then
            return nil, true
        end
        return db:getObservatoryServers(), true
    end
    return {acc.server_id}, false
end

function Gen.pickActor(acc, rnd)
    rnd = rnd or math.random
    local db = G_OfflineDB
    local servers, tagged = Gen.getSourceServers(acc)
    if not servers or #servers == 0 then
        return nil
    end
    local sid = servers[math.floor(rnd() * #servers) + 1]
    local tag = tagged and ("[" .. DBClass().getServerName(sid) .. "] ") or nil

    local others = {}
    for _, other in pairs(db:getAccounts(sid)) do
        if other.uid ~= acc.uid then
            table.insert(others, other)
        end
    end
    table.sort(others, function(a, b) return a.uid < b.uid end)

    local botsOn = Engine.isBotVisible() and Engine.getBotCount(sid) > 0
    if botsOn and (#others == 0 or rnd() < 0.85) then
        local bot = Engine.pickRandomBot(sid, rnd())
        if bot then
            return actorFromBot(bot, tag)
        end
    end
    if #others > 0 then
        return actorFromAcc(others[math.floor(rnd() * #others) + 1], tag)
    end
    return nil
end

-- -----------------------------------------------------------------------------
-- Isi pengumuman
-- -----------------------------------------------------------------------------
local function nameParam(actor)
    return string.format("%s|%d|%d", cleanName(actor.name), PARAM_USER, actor.officer_level or 0)
end

local function pickHero(actor, rnd)
    local list = {}
    for _, h in ipairs(actor.heroes or {}) do
        if not h.is_main then
            table.insert(list, h)
        end
    end
    if #list == 0 then
        return nil
    end
    return list[math.floor(rnd() * #list) + 1]
end

-- return {notice_id, notice_type, msg} atau nil
function Gen.composeContent(actor, day, rnd)
    rnd = rnd or math.random
    local roll = rnd()
    -- Arena (hanya bot papan atas)
    if actor.kind == "bot" and actor.power_rank and actor.power_rank <= 10 and roll < 0.2 then
        return {notice_id = Gen.NOTICE.ARENA, notice_type = TYPE_ARENA,
                msg = nameParam(actor) .. "," .. tostring(actor.power_rank)}
    end
    -- Batch 7 / Plan 19: gacha Hero Event minggu ini. Hanya bot yang BENAR-BENAR memiliki
    -- hero event (formasi bot.heroes atau pajangan limit_heros) yang diumumkan.
    local bot = actor.bot
    if bot and bot.limit_heros and #bot.limit_heros > 0 and roll < 0.35 then
        local baseId = bot.limit_heros[math.floor(rnd() * #bot.limit_heros) + 1]
        local color = Engine.getHeroColor(baseId)
        local noticeId = Gen.NOTICE.RECRUIT_BY_COLOR[math.min(color, 7)] or Gen.NOTICE.RECRUIT_BY_COLOR[5]
        if rnd() < 0.3 then
            noticeId = Gen.NOTICE.RECRUIT_LUCKY
        end
        return {notice_id = noticeId, notice_type = TYPE_HERO_GET, event_hero = baseId,
                msg = string.format("%s,%d|%d", nameParam(actor), baseId, PARAM_HERO)}
    end
    local hero = pickHero(actor, rnd)
    if not hero then
        -- akun User tanpa hero pendamping: umumkan peringkat Arena-nya (CP) jika masuk 1.000 besar
        if actor.kind == "user" and actor.acc and (actor.acc.role.power or 0) > 0 then
            local RankHandler = require("app.offline.handlers.RankHandler")
            local _, rank = RankHandler.buildBoard(actor.sid, Engine.RANK.ARENA, actor.acc, 1)
            if rank > 0 and rank <= 1000 then
                return {notice_id = Gen.NOTICE.ARENA, notice_type = TYPE_ARENA,
                        msg = nameParam(actor) .. "," .. tostring(rank)}
            end
        end
        return nil
    end
    -- Terobos/breakthrough hero
    if roll < 0.5 and (hero.rank_lv or 0) > 0 then
        return {notice_id = Gen.NOTICE.HERO_RANK, notice_type = TYPE_HERO_RANK,
                msg = string.format("%s,%d|%d,+%d", nameParam(actor), hero.base_id, PARAM_HERO, hero.rank_lv)}
    end
    -- Recruit dari Gacha: warna mengikuti Server Day
    local color = Engine.getHeroColor(hero.base_id)
    if day <= 3 and color > 5 and rnd() < 0.7 then
        color = 5    -- hari awal: kebanyakan oranye
    end
    local noticeId = Gen.NOTICE.RECRUIT_BY_COLOR[color] or Gen.NOTICE.RECRUIT_BY_COLOR[5]
    if color >= 6 and rnd() < 0.25 then
        noticeId = Gen.NOTICE.RECRUIT_LUCKY
    end
    return {notice_id = noticeId, notice_type = TYPE_HERO_GET,
            msg = string.format("%s,%d|%d", nameParam(actor), hero.base_id, PARAM_HERO)}
end

-- Pesan S2C_RollNotice lengkap untuk akun aktif (nil jika tidak ada yang bisa diumumkan)
function Gen.buildNotice(acc, rnd)
    rnd = rnd or math.random
    acc = acc or G_OfflineDB:getCurrentAccount()
    if not acc then
        return nil
    end
    -- beberapa percobaan: pelaku tanpa bahan pengumuman diganti pelaku lain
    local actor, content
    for _ = 1, 4 do
        actor = Gen.pickActor(acc, rnd)
        if not actor then
            return nil
        end
        content = Gen.composeContent(actor, G_OfflineDB:getServerDay(actor.sid), rnd)
        if content and paomadengExists(content.notice_id) then
            break
        end
        content = nil
    end
    if not content then
        return nil
    end
    return {
        msg = content.msg,
        notice_type = content.notice_type,
        notice_id = content.notice_id,
        location = Gen.LOCATION,
        send_id = actor.uid,
        send_time = G_OfflineDB:getServerTime(acc.server_id),
    }
end

function Gen.emit(rnd)
    if not G_OfflineRouter or not G_OfflineDB then
        return false
    end
    local notice = Gen.buildNotice(nil, rnd)
    if not notice then
        return false
    end
    G_OfflineRouter:push(MessageIDConst.ID_S2C_RollNotice, notice, {silent = true})
    state.sent = state.sent + 1
    return true
end

-- -----------------------------------------------------------------------------
-- Timer (scheduleGlobal 1 dtk; berhenti otomatis jika tidak ada sesi)
-- -----------------------------------------------------------------------------
function Gen.tick(dt)
    if not G_OfflineDB or not G_OfflineDB:getCurrentAccount() then
        state.left = nil
        return
    end
    -- PLAN FIX 9: tahan pengumuman selama layar create / tutorial aktif
    if G_SceneManager and G_SceneManager.getRunningSceneName then
        local sname = G_SceneManager:getRunningSceneName()
        if sname == "create" or sname == "login" then
            return
        end
    end
    if G_TutorialManager and G_TutorialManager.isDoingStep and G_TutorialManager:isDoingStep() then
        return
    end
    if not state.left then
        state.left = 3 + math.random(0, 3)
        return
    end
    state.left = state.left - (dt or Gen.TICK)
    if state.left > 0 then
        return
    end
    local ok, err = pcall(Gen.emit)
    if not ok then
        log("emit gagal: %s", tostring(err))
    end
    local interval, window = Gen.nextInterval()
    if window.burst and not state.burstPending and math.random() < Gen.BURST_CHANCE then
        state.burstPending = true
        state.left = 2 + math.random(0, 2)
    else
        state.burstPending = false
        state.left = interval
    end
end

function Gen.start()
    if state.handle then
        return
    end
    local scheduler = require("cocos.framework.scheduler")
    state.left = nil
    state.handle = scheduler.scheduleGlobal(function(dt)
        Gen.tick(dt)
    end, Gen.TICK)
end

function Gen.stop()
    if state.handle then
        local scheduler = require("cocos.framework.scheduler")
        scheduler.unscheduleGlobal(state.handle)
    end
    state.handle = nil
    state.left = nil
end

function Gen.getSentCount()
    return state.sent
end

return OfflineRollNoticeGenerator
