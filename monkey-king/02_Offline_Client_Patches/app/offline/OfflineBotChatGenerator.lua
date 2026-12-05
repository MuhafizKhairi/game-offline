-- =============================================================================
-- OfflineBotChatGenerator.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- PLAN FIX 9 : Ambient Global (World/Lang) & Guild Bot Chat Hidup
--   * 0 perubahan ke file save / OfflineDB (murni push S2C_Chat 30037)
--   * Otomatis nonaktif bila BOT_OFF, tidak ada sesi, di layar create, atau tutorial aktif
--   * Roster dinamis activeChatters (65% nama familiar nimbrung lagi, 35% nama bot baru)
--   * Mini-dialog 2 giliran & balasan santai opsional saat player mengirim chat
-- =============================================================================

local OfflineBotChatGenerator = {}
local Gen = OfflineBotChatGenerator

local Engine = require("app.offline.OfflineBotEngine")

Gen.TICK = 1.0
Gen.CHANNEL_WORLD = 1
Gen.CHANNEL_GUILD = 3
Gen.CHANNEL_LANG  = 8

Gen.WINDOWS = {
    {from = 0,    to = 59,   min = 50,  max = 95},
    {from = 100,  to = 559,  min = 90,  max = 180},
    {from = 600,  to = 1129, min = 35,  max = 75},
    {from = 1130, to = 1359, min = 25,  max = 50},
    {from = 1400, to = 1829, min = 35,  max = 75},
    {from = 1830, to = 2359, min = 15,  max = 35},
}

local WORLD_LINES = {
    "Ada yang lagi gacha? barusan dapet oranye dobel wkwk",
    "Tim Saint Realm enak banget dipake push story",
    "Jangan lupa makan semangka sama klaim 10x harian gaes",
    "Lagi nabung Thousand Jade buat banner berikutnya",
    "Baru naik CP lumayan abis enhance equip semua slot",
    "Arena hari ini ketat banget, tipis-tipis CP nya",
    "Elder Sister Yan nge-heal nya kerasa banget sekarang",
    "Misi harian 100 aktif udah beres semua hari ini?",
    "Stage bab baru drop equip lumayan, gas sweep aja",
    "Ada rekomendasi formasi buat lawan boss guild?",
    "Semangat push tower hari ini!",
    "Baru kelar event harian, lumayan dapet banyak ingot",
    "Immortal sama Demon Realm enakan mana ya buat mid game?",
    "Hoki hari ini lumayan, akhirnya dapet fragmen yang dicari",
    "Sore semua, selamat main~",
    "Malem gaes, rame juga jam segini",
    "Jangan lupa absen harian biar ga kelewat hadiahnya",
    "Equip resonance +10 nambah CP gede juga ternyata",
}

local DIALOG_PAIRS = {
    {"Gaes, healer yang paling enak buat awal apa ya?", "Sister Yan mantap tuh, gampang dinaikin bintangnya"},
    {"Kalian udah kelarin semua misi harian belum?", "Udah dong, lumayan dapet banyak EXP sama ingot"},
    {"Tadi ada yang hoki dapet jenderal merah?", "Belum nih, masih nabung pity hehe"},
    {"Mending upgrade senjata dulu atau baju zirah dulu ya?", "Senjata dulu biar DPS cepet kelar stage"},
    {"Lelang guild hari ini ada barang bagus ga?", "Lumayan ada bahan refine sama equip tadi"},
    {"Boss harian hari ini pada tembus berapa damage?", "Baru naik dikit dari kemarin, masih kurang refine"},
}

local GUILD_LINES = {
    "Jangan lupa donasi guild hari ini ya teman-teman!",
    "Ayo ramein boss guild biar dividen lelangnya gede",
    "Semangat semua anggota guild~",
    "Ada yang butuh bantuan? langsung gas aja",
    "Mantap, rank guild kita naik lagi hari ini",
}

local PLAYER_REPLIES = {
    "Halo juga! semangat mainnya~",
    "Mantap tuh, gas terus!",
    "Bener banget wkwk",
    "Siap, sama-sama lagi push nih",
    "Keren, lanjut terus bro!",
    "Iya nih, rame juga hari ini",
}

local state = {
    handle = nil,
    left = nil,
    msgSeq = 900000,
    activeChatters = {},
    rosterSid = 0,
    rosterAt = 0,
    pendingReply = nil,
    lastPlayerReplyAt = 0,
    seededUid = 0,
    sent = 0,
}

local function log(fmt, ...)
    print("[OfflineBotChat] " .. string.format(fmt, ...))
end

local function DBClass()
    return require("app.offline.OfflineDB")
end

local function isBusyUi()
    if G_SceneManager and G_SceneManager.getRunningSceneName then
        local sname = G_SceneManager:getRunningSceneName()
        if sname == "create" or sname == "login" then
            return true
        end
    end
    if G_TutorialManager and G_TutorialManager.isDoingStep and G_TutorialManager:isDoingStep() then
        return true
    end
    return false
end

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

function Gen.nextInterval(t, rnd)
    rnd = rnd or math.random
    local w = Gen.getWindow(t)
    return w.min + math.floor(rnd() * (w.max - w.min + 1))
end

local function refreshRoster(sid, accUid, rnd)
    local now = os.time()
    if state.rosterSid == sid and #state.activeChatters >= 6 and (now - state.rosterAt) < 300 then
        return
    end
    state.rosterSid = sid
    state.rosterAt = now
    state.activeChatters = {}
    local seen = {}
    for _ = 1, 16 do
        if #state.activeChatters >= 8 then break end
        local b = Engine.pickRandomBot(sid, rnd())
        if b and b.uid ~= accUid and not seen[b.uid] then
            seen[b.uid] = true
            table.insert(state.activeChatters, b)
        end
    end
end

local function pickBot(acc, rnd, excludeUid)
    rnd = rnd or math.random
    local sid = acc.server_id
    if G_OfflineDB and G_OfflineDB:isDevServer(sid) then
        local obs = G_OfflineDB:getObservatoryServers()
        sid = (obs and #obs > 0) and obs[math.floor(rnd() * #obs) + 1] or 1
    end
    if Engine.getBotCount(sid) <= 0 then
        return nil, sid
    end
    refreshRoster(sid, acc.uid, rnd)
    local bot = nil
    if #state.activeChatters > 0 and rnd() < 0.65 then
        bot = state.activeChatters[math.floor(rnd() * #state.activeChatters) + 1]
    end
    if not bot or bot.uid == excludeUid or bot.uid == acc.uid then
        for _ = 1, 5 do
            local cand = Engine.pickRandomBot(sid, rnd())
            if cand and cand.uid ~= acc.uid and cand.uid ~= excludeUid then
                bot = cand
                break
            end
        end
    end
    return bot, sid
end

local function canUseLangChannel()
    if not Lang or not Lang.lang or Lang.lang == "" then
        return false
    end
    if Lang.getGameLanguageConfig then
        local ok, cfg = pcall(Lang.getGameLanguageConfig)
        if ok and cfg and tonumber(cfg.Chat) == 0 then
            return false
        end
    end
    return true
end

local function pickGuildBot(acc, rnd, excludeUid)
    local gid = tonumber(acc and acc.guild_id) or 0
    if gid <= 0 then
        return nil, ""
    end
    local okG, GH = pcall(require, "app.offline.handlers.GuildHandler")
    if not okG or not GH or not GH.getGuild or not GH.getMembers then
        return nil, ""
    end
    local sid = acc.server_id
    local okRow, g = pcall(GH.getGuild, sid, gid)
    if not okRow or not g then
        return nil, ""
    end
    local gname = tostring(g.name or "")
    local okMem, uids = pcall(GH.getMembers, sid, g)
    if not okMem or type(uids) ~= "table" then
        return nil, gname
    end
    local cands = {}
    for _, uid in ipairs(uids) do
        if uid ~= acc.uid and uid ~= excludeUid then
            local b = Engine.getBotByUid and Engine.getBotByUid(uid) or nil
            if b then
                table.insert(cands, b)
            end
        end
    end
    if #cands > 0 then
        return cands[math.floor(rnd() * #cands) + 1], gname
    end
    return nil, gname
end

function Gen.buildChatMessage(acc, opts)
    opts = opts or {}
    local rnd = opts.rnd or math.random
    if not acc or not Engine.isBotVisible() then
        return nil
    end
    local channel = opts.channel
    if not channel then
        local r = rnd()
        local hasGuild = (tonumber(acc.guild_id) or 0) > 0
        if hasGuild and r < 0.18 then
            channel = Gen.CHANNEL_GUILD
        elseif r < 0.30 and canUseLangChannel() then
            channel = Gen.CHANNEL_LANG
        else
            channel = Gen.CHANNEL_WORLD
        end
    end
    local bot, sid = opts.bot, opts.sid
    local guildName = ""
    if channel == Gen.CHANNEL_GUILD then
        local gBot, gName = pickGuildBot(acc, rnd, opts.excludeUid)
        guildName = gName or ""
        if not bot and gBot then
            bot = gBot
            sid = acc.server_id
        end
    end
    if not bot then
        bot, sid = pickBot(acc, rnd, opts.excludeUid)
    end
    if not bot or bot.uid == acc.uid then
        return nil
    end
    local content = opts.content
    if not content then
        if channel == Gen.CHANNEL_GUILD then
            content = GUILD_LINES[math.floor(rnd() * #GUILD_LINES) + 1]
        else
            content = WORLD_LINES[math.floor(rnd() * #WORLD_LINES) + 1]
        end
    end
    state.msgSeq = state.msgSeq + 1
    local sendTime = opts.sendTime or (G_OfflineDB and G_OfflineDB:getServerTime(acc.server_id) or os.time())
    local sname = DBClass().getServerName(sid or acc.server_id)
    local baseId = tonumber(bot.base_id) or 7001
    if baseId <= 0 then baseId = 7001 end
    return {
        channel = channel,
        sender = tostring(bot.name or "Guardian"),
        sender_id = tonumber(bot.uid) or 900001,
        base_id = baseId,
        avatar_base_id = 0,
        office_level = tonumber(bot.officer_level) or 0,
        content = content,
        control = "",
        msg_id = state.msgSeq,
        msg_type = 1,
        sender_title = tonumber(bot.title_id) or 0,
        parameter = {},
        title = tonumber(bot.title_id) or 0,
        sender_head_frame_id = tonumber(bot.head_frame_id) or 1,
        send_time = sendTime,
        sender_level = tonumber(bot.level) or 1,
        sender_power = tonumber(bot.cp) or 1000,
        sender_server_name = sname,
        cross_sid = sid or acc.server_id,
        is_notice = false,
        any_data = "",
        lang = (Lang and Lang.lang) or "ids",
        is_bullet = false,
        sender_avartar_skin_id = 0,
        guild_name = guildName,
        guild_position = 0,
        role_fly_level = 0,
        return_expire = 0,
    }, bot
end

function Gen.emit(opts)
    if not G_OfflineRouter or not G_OfflineDB or not MessageIDConst or not MessageIDConst.ID_S2C_Chat then
        return false
    end
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc or not Engine.isBotVisible() then
        return false
    end
    local msg, bot = Gen.buildChatMessage(acc, opts)
    if not msg then
        return false
    end
    G_OfflineRouter:push(MessageIDConst.ID_S2C_Chat, msg, {silent = true})
    state.sent = state.sent + 1
    return true, bot
end

function Gen.seedInitialHistory(acc)
    if not acc or state.seededUid == acc.uid or not Engine.isBotVisible() then
        return
    end
    state.seededUid = acc.uid
    local now = G_OfflineDB and G_OfflineDB:getServerTime(acc.server_id) or os.time()
    for i = 3, 1, -1 do
        Gen.emit({channel = Gen.CHANNEL_WORLD, sendTime = now - i * 90})
    end
end

function Gen.onPlayerChat(acc, channel)
    if not acc or not Engine.isBotVisible() then
        return
    end
    if channel ~= Gen.CHANNEL_WORLD and channel ~= Gen.CHANNEL_GUILD and channel ~= Gen.CHANNEL_LANG then
        return
    end
    local now = os.time()
    if (now - state.lastPlayerReplyAt) < 25 then
        return
    end
    if math.random() < 0.35 then
        state.lastPlayerReplyAt = now
        state.pendingReply = {
            left = 3 + math.random(0, 3),
            channel = channel,
            content = PLAYER_REPLIES[math.random(1, #PLAYER_REPLIES)],
            excludeUid = acc.uid,
        }
    end
end

function Gen.tick(dt)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    if not acc or not Engine.isBotVisible() then
        state.left = nil
        state.pendingReply = nil
        return
    end
    if isBusyUi() then
        return
    end
    if state.seededUid ~= acc.uid then
        pcall(Gen.seedInitialHistory, acc)
    end
    dt = dt or Gen.TICK
    if state.pendingReply then
        state.pendingReply.left = state.pendingReply.left - dt
        if state.pendingReply.left <= 0 then
            local rep = state.pendingReply
            state.pendingReply = nil
            pcall(Gen.emit, {
                channel = rep.channel,
                content = rep.content,
                excludeUid = rep.excludeUid,
            })
        end
    end
    if not state.left then
        state.left = 8 + math.random(0, 8)
        return
    end
    state.left = state.left - dt
    if state.left > 0 then
        return
    end
    if math.random() < 0.30 then
        local pair = DIALOG_PAIRS[math.random(1, #DIALOG_PAIRS)]
        local ok, emitted, botA = pcall(Gen.emit, {channel = Gen.CHANNEL_WORLD, content = pair[1]})
        if ok and emitted and type(botA) == "table" and botA.uid then
            state.pendingReply = {
                left = 4 + math.random(0, 5),
                channel = Gen.CHANNEL_WORLD,
                content = pair[2],
                excludeUid = botA.uid,
            }
        end
    else
        pcall(Gen.emit)
    end
    state.left = Gen.nextInterval()
end

function Gen.start()
    if state.handle then
        return
    end
    local okS, scheduler = pcall(require, "cocos.framework.scheduler")
    if not okS or not scheduler or not scheduler.scheduleGlobal then
        return
    end
    state.left = nil
    state.handle = scheduler.scheduleGlobal(function(dt)
        Gen.tick(dt)
    end, Gen.TICK)
end

function Gen.stop()
    if state.handle then
        local okS, scheduler = pcall(require, "cocos.framework.scheduler")
        if okS and scheduler and scheduler.unscheduleGlobal then
            scheduler.unscheduleGlobal(state.handle)
        end
    end
    state.handle = nil
    state.left = nil
    state.pendingReply = nil
end

function Gen.getSentCount()
    return state.sent
end

return OfflineBotChatGenerator
