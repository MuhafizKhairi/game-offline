-- =============================================================================
-- GiftCodeAndQoLHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_7 / Plan 21 : Konsol Perintah Gift Code, Title/Head Frame User, & QoL
--
-- Menu Gift Code asli (PopupGiftCode -> C2S_GetGameGiftBag{code_id}) dipakai sebagai
-- konsol. Kode tidak peka huruf besar/kecil. Daftar perintah (M.HELP):
--   NEXTDAY / NEXTDAY_<n>   : server aktif maju +n hari (maks 30) - akun & bot server lain tetap
--   FREEPAY_ON / FREEPAY_OFF: top-up gratis tanpa potong Voucher (akun aktif)
--   GUILD_FILL              : isi penuh guild (akun User lain + bot)
--   CLONE_<slot>            : salin progres slot <slot> server yang sama ke akun aktif
--   BOT_ON / BOT_OFF        : tampil/sembunyikan bot di leaderboard
--   RATE_ORI / RATE_2X / RATE_5X : multiplier peluang gacha
--   FPS_60 / FPS_120        : frame rate
--   FUNC_HALF / FUNC_ORI    : kurva buka fitur Mid-Grind (~50%) / syarat asli
--   TITLE_ALL               : buka 118 Title + 61 Head Frame
--   HERO_<id> SKIN_<id> PET_<id> MOUNT_<id> SOUL_<id> SILKBAG_<id> TITLE_<id> FRAME_<id>
--                           : Peti Pilihan koleksi (GachaHandler.grantSelector)
--   ITEM_<id>_<n> FRAG_<id>_<n> RES_<id>_<n> EQUIP_<id>_<n> (Batch 7.5): item/pecahan/resource/
--                             equipment bertumpuk, mis. ITEM_7_100, FRAG_17101_160, RES_1_5000
--   EVENT_<KEY> / EVENT_RESET / EVENT_LIST : paksa event rotasi aktif (OfflineEventScheduler)
--   PLAY_<GAME>[_<skor>]    : main Mini-Game Arcade -> Voucher Top-Up ($) + Jade
--   MERCENARY               : pinjam hero terkuat Akun Utama (SocialAndCoopHandler)
--   MONKEYKING / ROGPHONE / VOUCHER100 / JADE88888 : kode hadiah standar (1x per akun)
--
-- Title & Head Frame (HeadFrameTitleData): C2S_EquipTitle / ClearTitleRedPoint /
--   ChangeHeadFrame / ClearHeadFrameRedPoint. Data: acc.modules.title_frame (OfflineInventory),
--   terpakai: acc.role.title / acc.role.head_frame_id. Flush mengirim semua koleksi lewat
--   S2C_OpObject (title/head_frame/skin/pet/silkbag/battleSoul/mount).
-- Jam event 24 jam: activityNew (World Boss, Country Boss, Kuis Guild, Balap Lari, Makan
--   Malam) dibuka 04:00-27:59 (= sepanjang hari server) + C2S_GetActList.
-- =============================================================================

local M = {}

local Inv = require("app.offline.OfflineInventory")

M.ALLDAY_FUNCS = {WORLD_BOSS = true, COUNTRY_BOSS = true, GUILD_ANSWER = true, NEW_ANSWER = true,
                  RUNNING_MAN = true, DINNER = true, CROSS_BOSS = true}
M.ALLDAY_WINDOW = "04:00-27:59"

M.STANDARD_CODES = {
    MONKEYKING = {awards = {{type = 5, value = 1, size = 8888}, {type = 5, value = 3, size = 888888}}},
    ROGPHONE   = {awards = {{type = 5, value = 1, size = 5000}, {type = 6, value = 7, size = 20}}},
    VOUCHER100 = {voucher = 100},
    JADE88888  = {awards = {{type = 5, value = 1, size = 88888}}},
}

M.SELECTOR = {HERO = 1, EQUIP = 2, RES = 5, ITEM = 6, FRAG = 7, PET = 10, SILKBAG = 11, FRAME = 17, TITLE = 32,
              SKIN = 33, SOUL = 40, MOUNT = 44}
-- Batch 7.5 / Plan 21A: tipe bertumpuk -> format <KIND>_<id>_<jumlah> (default 1, maks 999999)
M.STACKABLE = {EQUIP = true, RES = true, ITEM = true, FRAG = true, HERO = true, PET = true}
M.MAX_CODE_AMOUNT = 999999

local function log(fmt, ...)
    print("[GiftCodeAndQoL] " .. string.format(fmt, ...))
end

local function RET()
    return MessageErrorConst
end

local function tip(text)
    if G_Prompt and G_Prompt.showTip then
        pcall(G_Prompt.showTip, G_Prompt, text)
    end
    M.lastTip = text
end

local function save(acc)
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
end

local function Engine()
    return require("app.offline.OfflineBotEngine")
end

local function syncPower(r, acc)
    local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okH and HT and HT.syncPower then
        pcall(HT.syncPower, r, acc, nil)
    end
end

-- =============================================================================
-- Title / Head Frame
-- =============================================================================
local function owns(acc, kind, id)
    local tf = Inv.titleFrame(acc)
    local map = (kind == "title") and tf.titles or tf.frames
    return map[tostring(id)] ~= nil
end

function M.pushTitleFrame(r, acc, full)
    local op = Inv.newOp(acc)
    op.title_cur, op.frame_cur = true, true
    local msg = {user_id = acc.uid}
    for k, v in pairs(Inv.buildCollectionOp(acc, op, full)) do
        msg[k] = v
    end
    r:push(MessageIDConst.ID_S2C_OpObject, msg)
end

function M.equipTitle(r, acc, id)
    if id ~= 0 and not owns(acc, "title", id) then
        return false
    end
    acc.role.title = id
    Engine().clearTitleCache(acc.server_id)
    M.pushTitleFrame(r, acc, false)
    save(acc)
    return true
end

local function onEquipTitle(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local tid = tonumber(msg.id) or 0
    if not acc or not M.equipTitle(r, acc, tid) then
        r:reply(id, {ret = RET().RET_ERROR, cur_id = acc and tonumber(acc.role.title) or 0})
        return
    end
    syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, cur_id = tid})
end

local function onChangeHeadFrame(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local fid = tonumber(msg.id) or 0
    if not acc or (fid ~= 0 and not owns(acc, "frame", fid)) then
        r:reply(id, {ret = RET().RET_ERROR, cur_id = acc and tonumber(acc.role.head_frame_id) or 0})
        return
    end
    acc.role.head_frame_id = fid
    Engine().clearTitleCache(acc.server_id)
    M.pushTitleFrame(r, acc, false)
    syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, cur_id = fid})
    save(acc)
end

local function clearRed(map, ids)
    local cleared = {}
    if not ids or #ids == 0 then
        for k in pairs(map) do
            table.insert(cleared, tonumber(k))
        end
        for _, k in ipairs(cleared) do
            map[tostring(k)] = nil
        end
    else
        for _, v in ipairs(ids) do
            map[tostring(v)] = nil
            table.insert(cleared, tonumber(v))
        end
    end
    table.sort(cleared)
    return cleared
end

local function onClearTitleRedPoint(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local ids = clearRed(Inv.titleFrame(acc).red_titles, msg.title_ids)
    r:reply(id, {ret = RET().RET_OK, title_ids = ids})
    save(acc)
end

local function onClearHeadFrameRedPoint(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local ids = clearRed(Inv.titleFrame(acc).red_frames, msg.head_frame_ids)
    r:reply(id, {ret = RET().RET_OK, head_frame_ids = ids})
    save(acc)
end

-- semua Title & Head Frame (TITLE_ALL)
function M.unlockAllTitles(r, acc)
    local op = Inv.newOp(acc)
    local n1, n2 = 0, 0
    local cfg = Engine().titleConfig()
    for tid in pairs(cfg.titles) do
        if not owns(acc, "title", tid) then
            Inv.add(acc, op, Inv.TYPE_TITLE, tid, 1)
            n1 = n1 + 1
        end
    end
    for fid in pairs(cfg.frames) do
        if not owns(acc, "frame", fid) then
            Inv.add(acc, op, Inv.TYPE_HEAD_FRAME, fid, 1)
            n2 = n2 + 1
        end
    end
    op.new_titles = {}            -- tanpa ratusan popup notifikasi
    Inv.flush(r, op)
    Engine().clearTitleCache(acc.server_id)
    syncPower(r, acc)
    return n1, n2
end

-- =============================================================================
-- Jam event 24 jam (activityNew) + C2S_GetActList
-- =============================================================================
local allDayApplied = false
local allDayRows = {}

function M.applyAllDayWindows(force)
    if allDayApplied and not force then
        return allDayRows
    end
    allDayApplied = true
    allDayRows = {}
    local ok, act = pcall(require, "app.config.activityNew")
    if not ok or not act or not act.set then
        return allDayRows
    end
    local seen = {}
    for i = 1, act.length() do
        local row = act.indexOf(i)
        local fid = row.function_id
        if M.ALLDAY_FUNCS[fid] and row.open == 1 then
            if seen[fid] then
                pcall(act.set, row.id, "open", 0)          -- satu sesi sepanjang hari, tanpa duplikat
            else
                seen[fid] = true
                pcall(act.set, row.id, "begin_time", "04:00:00|")
                pcall(act.set, row.id, "trailer_time", "03:55-04:00")
                pcall(act.set, row.id, "stage_type1", 4)
                pcall(act.set, row.id, "stage_value1", M.ALLDAY_WINDOW)
                for k = 2, 5 do
                    local okT, st = pcall(function() return row["stage_type" .. k] end)
                    if okT and st == 3 then
                        pcall(act.set, row.id, "stage_value" .. k, "27:59-N")
                    end
                end
                table.insert(allDayRows, {id = row.id, function_id = fid, entrance = row.entrance})
            end
        end
    end
    log("jam event 24 jam diterapkan ke %d aktivitas", #allDayRows)
    return allDayRows
end

local function dayStart4(acc)
    local t = G_OfflineDB:getServerTime(acc.server_id)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec = 4, 0, 0
    local s = os.time(d)
    if t < s then
        s = s - 86400
    end
    return s
end

function M.buildActList(acc)
    local list = {}
    local start = dayStart4(acc)
    for _, row in ipairs(M.applyAllDayWindows()) do
        if row.entrance == 1 then
            local actType = row.id
            if FunctionConst and type(FunctionConst["FUNC_" .. tostring(row.function_id)]) == "number" then
                actType = FunctionConst["FUNC_" .. tostring(row.function_id)]
            end
            table.insert(list, {startTime = start, icons = {{showTIme = start, countDownTimestamp = start + 86399}},
                                actType = actType, openState = 1, objectID = row.id, configID = row.id})
        end
    end
    return {ret = RET().RET_OK, actObjs = list}
end

local function onGetActList(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    r:reply(id, M.buildActList(acc))
end

-- =============================================================================
-- FPS & kurva Mid-Grind
-- =============================================================================
function M.applyFps(fps)
    fps = (tonumber(fps) == 120) and 120 or 60
    pcall(function()
        cc.Director:getInstance():setAnimationInterval(1 / fps)
    end)
    return fps
end

local function clearFunctionCache()
    local okF, FC = pcall(require, "app.utils.logic.FunctionCheck")
    if okF and FC and FC.clearCache then
        FC.clearCache()
    end
end

-- =============================================================================
-- NEXTDAY: hanya server aktif (+ seluruh akun & 1.000 bot di server tsb)
-- =============================================================================
function M.nextDay(r, acc, n)
    local db = G_OfflineDB
    local sid = acc.server_id
    n = math.max(math.min(math.floor(tonumber(n) or 1), 30), 1)
    local ok, day = db:advanceServerDay(sid, n)
    if not ok then
        return false
    end
    Engine().clearCache(sid)
    Engine().clearTitleCache(sid)
    -- proses harian setiap akun di server: hadiah ranking Arena harian (mail), dll.
    local okA, AH = pcall(require, "app.offline.handlers.ArenaAndPvpHandler")
    for _, a in pairs(db:getAccounts(sid)) do
        if okA and AH and AH.state then
            pcall(AH.state, a)
        end
        a.daily_reset_pending = false
    end
    db:saveServer(sid)
    -- sinkron jam server & data harian ke client
    r:push(MessageIDConst.ID_S2C_GetServerTime, {time = db:getServerTime(sid), zone = r:getZoneValue()})
    local LH = require("app.offline.handlers.LoginHandler")
    r:push(MessageIDConst.ID_S2C_GetUser, {user = LH.buildUser(acc)})
    for _, name in ipairs({"app.offline.handlers.RechargeHandler", "app.offline.handlers.ActivityAndMiniGameHandler",
                           "app.offline.handlers.SocialAndCoopHandler"}) do
        local okM, Mod = pcall(require, name)
        if okM and type(Mod) == "table" and Mod.pushInitialData then
            pcall(Mod.pushInitialData, r, acc)
        end
    end
    return true, day
end

-- =============================================================================
-- Gift Code
-- =============================================================================
M.HELP = "Kode: NEXTDAY, FREEPAY_ON/OFF, GUILD_FILL, CLONE_<slot>, BOT_ON/OFF, RATE_ORI/2X/5X, FPS_60/120, "
    .. "FUNC_HALF/ORI, TITLE_ALL, HERO_/SKIN_/PET_/MOUNT_/SOUL_/SILKBAG_/TITLE_/FRAME_<id>, "
    .. "ITEM_/FRAG_/RES_/EQUIP_<id>_<jumlah>, EVENT_<KEY>/RESET/LIST, "
    .. "PLAY_<GAME>, MERCENARY, MONKEYKING, ROGPHONE, VOUCHER100, JADE88888"

-- return awards(tabel) | nil, pesan
function M.useCode(r, acc, raw)
    local db = G_OfflineDB
    local code = string.upper((string.gsub(tostring(raw or ""), "%s", "")))
    if code == "" then
        return nil, "Kode kosong."
    end
    if code == "HELP" then
        return {}, M.HELP
    end

    local n = string.match(code, "^NEXTDAY_?(%d*)$")
    if n then
        local ok, day = M.nextDay(r, acc, tonumber(n) or 1)
        if not ok then
            return nil, "NEXTDAY gagal (server belum aktif)."
        end
        return {}, string.format("%s maju ke Server Day %d. Kembali ke layar login agar semua data hari baru dimuat.",
            require("app.offline.OfflineDB").getServerName(acc.server_id), day)
    end
    if code == "FREEPAY_ON" or code == "FREEPAY_OFF" then
        db:setFreepay(code == "FREEPAY_ON", acc)
        return {}, db:isFreepay(acc) and "Mode FREEPAY aktif: Top-Up gratis tanpa potong Voucher."
            or "Mode FREEPAY mati: Top-Up memotong Saldo Voucher."
    end
    if code == "GUILD_FILL" then
        local okG, GH = pcall(require, "app.offline.handlers.GuildHandler")
        if not okG or not GH.autoFillAll then
            return nil, "Guild belum tersedia."
        end
        local okF, res = pcall(GH.autoFillAll, acc.server_id)
        return {}, okF and ("Guild diisi penuh (" .. tostring(res or "OK") .. ").") or ("GUILD_FILL gagal: " .. tostring(res))
    end
    local slot = string.match(code, "^CLONE_(%d+)$")
    if slot then
        local ok, err = db:cloneAccount(acc.server_id, tonumber(slot), acc.slot)
        if not ok then
            return nil, "CLONE gagal: " .. tostring(err)
        end
        return {}, string.format("Progres Slot #%s disalin ke akun ini. Kembali ke layar login untuk memuat ulang.", slot)
    end
    if code == "BOT_ON" or code == "BOT_OFF" then
        db:setSetting("bot_visible", code == "BOT_ON")
        Engine().clearCache()
        return {}, (code == "BOT_ON") and "Bot ditampilkan di Leaderboard." or "Bot disembunyikan dari Leaderboard."
    end
    local rate = ({RATE_ORI = 1, RATE_2X = 2, RATE_5X = 5})[code]
    if rate then
        db:setSetting("gacha_rate_mult", rate)
        return {}, string.format("Peluang Gacha x%d.", rate)
    end
    local fps = string.match(code, "^FPS_(%d+)$")
    if fps then
        local v = M.applyFps(fps)
        db:setSetting("fps", v)
        return {}, string.format("Frame rate %d FPS.", v)
    end
    if code == "FUNC_HALF" or code == "FUNC_ORI" then
        db:setSetting("func_unlock_mult", (code == "FUNC_HALF") and 0.5 or 1)
        clearFunctionCache()
        return {}, (code == "FUNC_HALF") and "Kurva buka fitur Mid-Grind (~50%)." or "Syarat buka fitur kembali asli."
    end
    if code == "TITLE_ALL" then
        local n1, n2 = M.unlockAllTitles(r, acc)
        return {}, string.format("Semua Title (+%d) & Head Frame (+%d) terbuka.", n1, n2)
    end
    local kind, val, cnt = string.match(code, "^(%u+)_(%d+)_(%d+)$")
    if not kind then
        kind, val = string.match(code, "^(%u+)_(%d+)$")
    end
    if kind and M.SELECTOR[kind] and (cnt == nil or M.STACKABLE[kind]) then
        local amount = math.max(math.min(tonumber(cnt) or 1, M.MAX_CODE_AMOUNT), 1)
        if kind == "HERO" or kind == "PET" or kind == "EQUIP" then
            amount = math.min(amount, 20)   -- unit individual: batasi agar save tidak membengkak
        end
        local rtype, id = M.SELECTOR[kind], tonumber(val)
        if rtype == 6 or rtype == 7 or rtype == 2 or rtype == 1 then
            local okC, mod = pcall(require, "app.config." .. ({[1] = "hero", [2] = "equipment", [6] = "item",
                [7] = "fragment"})[rtype])
            local okG, row = false, nil
            if okC and mod then
                okG, row = pcall(mod.get, id)
            end
            if not (okG and row) then
                return nil, string.format("%s #%s tidak ada di config.", kind, val)
            end
        end
        local GH = require("app.offline.handlers.GachaHandler")
        local op = Inv.newOp(acc)
        local a = GH.grantSelector(acc, op, rtype, id, amount)
        Inv.flush(r, op)
        if kind == "TITLE" or kind == "FRAME" or kind == "SKIN" or kind == "SOUL" then
            Engine().clearTitleCache(acc.server_id)
            syncPower(r, acc)
        end
        save(acc)
        return {a}, string.format("Peti Pilihan: %s #%s x%d", kind, val, amount)
    end
    if code == "EVENT_RESET" then
        require("app.offline.OfflineEventScheduler").clearForced()
        Engine().clearCache()
        return {}, "Paksaan event dihapus, rotasi mingguan normal."
    end
    if code == "EVENT_LIST" then
        return {}, require("app.offline.OfflineEventScheduler").describe(acc.server_id)
    end
    local ekey = string.match(code, "^EVENT_(.+)$")
    if ekey then
        local Sched = require("app.offline.OfflineEventScheduler")
        local ok, e = Sched.forceEvent(ekey, true)
        if not ok then
            return nil, "Event " .. ekey .. " tidak ada. Ketik EVENT_LIST."
        end
        Engine().clearCache()
        local AM = require("app.offline.handlers.ActivityAndMiniGameHandler")
        r:push(MessageIDConst.ID_S2C_GetCustomActivityInfo, AM.buildCustomActivity(acc))
        return {}, "Event aktif: " .. e.name
    end
    local game, score = string.match(code, "^PLAY_([%u%d]+)_?(%d*)$")
    if game then
        local AM = require("app.offline.handlers.ActivityAndMiniGameHandler")
        local key = nil
        for k in pairs(AM.MINIGAMES) do
            if string.upper(k) == game then
                key = k
            end
        end
        if not key then
            return nil, "Mini-game tidak dikenal."
        end
        local awards, voucher, left = AM.playMiniGame(r, acc, key, tonumber(score) or 70, {force = true})
        if not awards then
            return nil, (voucher == "limit") and "Batas hadiah mini-game hari ini habis." or "Mini-game tidak tersedia."
        end
        return {}, string.format("%s selesai! Voucher +$%s, Jade dikirim ke mail (sisa %d main berhadiah).",
            AM.MINIGAMES[key], tostring(voucher), left)
    end
    if code == "MERCENARY" then
        local SC = require("app.offline.handlers.SocialAndCoopHandler")
        local h, main = SC.borrowHero(r, acc)
        if not h then
            return nil, (main == "no_main") and "Butuh akun lain di server ini sebagai Akun Utama." or "Akun Utama belum punya hero."
        end
        return {}, "Hero pinjaman dari " .. tostring(main.name or "Akun Utama") .. " siap dipakai."
    end
    local std = M.STANDARD_CODES[code]
    if std then
        acc.modules.gift_codes = acc.modules.gift_codes or {}
        if acc.modules.gift_codes[code] then
            return nil, "Kode sudah dipakai di akun ini."
        end
        acc.modules.gift_codes[code] = db:getServerTime(acc.server_id)
        local awards = {}
        if std.awards then
            local op = Inv.newOp(acc)
            Inv.addAwards(acc, op, std.awards)
            Inv.flush(r, op)
            awards = std.awards
        end
        if std.voucher then
            db:addVoucher(std.voucher, acc)
        end
        save(acc)
        return awards, std.voucher and string.format("Saldo Voucher Top-Up +$%d (saldo $%s).", std.voucher,
            tostring(db:getVoucherBalance(acc))) or "Hadiah kode diterima!"
    end
    return nil, "Kode tidak dikenal. Ketik HELP."
end

local function onGetGameGiftBag(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local code = tostring(msg.code_id or "")
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR, code_id = code, awards = {}})
        return
    end
    local ok, awards, text = pcall(M.useCode, r, acc, code)
    if not ok then
        log("gift code %s error: %s", code, tostring(awards))
        awards, text = nil, "Kode gagal diproses."
    end
    if text then
        tip(text)
    end
    log("gift code %s -> %s", code, tostring(text))
    if not awards then
        r:reply(id, {ret = RET().RET_ERROR, code_id = code, awards = {}}, {silent = true})
        return
    end
    r:reply(id, {ret = RET().RET_OK, code_id = code, awards = awards})
    save(acc)
end

-- =============================================================================
-- Bind Account Auto-Benefit (ID_C2S_BindAccountAward = 33071 -> 33072)
-- =============================================================================
local function onBindAccountAward(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR, awards = {}})
        return
    end
    acc.role = acc.role or {}
    local awards = {}
    if not acc.role.bind_ac_award then
        acc.role.bind_ac_award = true
        local okP, Parameter = pcall(require, "app.config.parameter")
        local okD, Drop = pcall(require, "app.config.drop")
        local dropId = 0
        if okP and Parameter and Parameter.length then
            for i = 1, Parameter.length() do
                local row = Parameter.indexOf(i)
                if row and row.key == "bound_award" then
                    dropId = tonumber(row.content) or 0
                    break
                end
            end
        end
        if dropId > 0 and okD and Drop and Drop.get then
            local dCfg = Drop.get(dropId)
            if dCfg then
                for k = 1, 10 do
                    local t = tonumber(dCfg["type_" .. k]) or 0
                    local v = tonumber(dCfg["value_" .. k]) or 0
                    local s = tonumber(dCfg["size_" .. k]) or 0
                    if t > 0 and s > 0 then
                        awards[#awards + 1] = {type = t, value = v, size = s}
                    end
                end
            end
        end
        if #awards == 0 then
            awards = {
                {type = 5, value = 2, size = 200},
                {type = 6, value = 7, size = 2},
            }
        end
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
        save(acc)
    end
    local LoginHandler = require("app.offline.handlers.LoginHandler")
    r:push(MessageIDConst.ID_S2C_GetUser, {user = LoginHandler.buildUser(acc)})
    r:reply(id, {
        ret = RET().RET_OK,
        awards = awards,
    })
end

-- =============================================================================
-- Data awal (Flush) & registrasi
-- =============================================================================
function M.pushInitialData(r, acc)
    Inv.titleFrame(acc)
    Inv.collection(acc)
    M.pushTitleFrame(r, acc, true)
    M.applyAllDayWindows()
    local fps = G_OfflineDB:getSetting("fps")
    if fps then
        M.applyFps(fps)
    end
end

function M.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_GetGameGiftBag", onGetGameGiftBag)
    reg("ID_C2S_EquipTitle", onEquipTitle)
    reg("ID_C2S_ClearTitleRedPoint", onClearTitleRedPoint)
    reg("ID_C2S_ChangeHeadFrame", onChangeHeadFrame)
    reg("ID_C2S_ClearHeadFrameRedPoint", onClearHeadFrameRedPoint)
    reg("ID_C2S_GetActList", onGetActList)
    reg("ID_C2S_BindAccountAward", onBindAccountAward)
end

return M
