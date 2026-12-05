-- =============================================================================
-- OfflineRouter.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_1 / Plan 3 : Network Loopback Interceptor
--
-- Alur:
--   G_NetworkManager:send(c2sId, msg)
--     -> RequestService mencatat request (status waiting UI asli)
--     -> G_OfflineRouter:handle(c2sId, msg)
--          -> handler terdaftar  : handler(router, c2sId, msg) memanggil router:sendS2C(...)
--          -> belum ada handler  : balasan senyap {ret = RET_ERROR} ke S2C pasangannya
--   router:sendS2C(s2cId, tabel)
--     -> antre, diproses di frame berikutnya (tidak re-entrant terhadap UI Cocos)
--     -> pbc.encode(cs.S2C_xxx) -> G_NetworkManager:receiveOfflineBuffer()
--        -> _onRecvMessage asli (pbc.decode, cek ret, _receiveSignal, signal per msgId)
--
-- Catatan: pesan S2C sengaja di-encode lalu di-decode lagi lewat pbc supaya bentuk
-- tabelnya identik dengan respons server asli (default field & rawget() semuanya benar).
--
-- Menambah handler (Batch 2+): buat modul app/offline/handlers/<Nama>.lua yang
-- mengembalikan tabel dengan fungsi register(router), lalu tambahkan namanya ke
-- HANDLER_MODULES di bawah. Contoh:
--   local M = {}
--   function M.register(router)
--       router:register(MessageIDConst.ID_C2S_Xxx, function(r, id, msg)
--           r:reply(id, {ret = MessageErrorConst.RET_OK, ...})
--       end)
--   end
--   return M
-- =============================================================================

local OfflineRouter = class("OfflineRouter")

local scheduler = require("cocos.framework.scheduler")

-- Modul handler tambahan yang dimuat otomatis (diisi oleh Batch berikutnya).
local HANDLER_MODULES = {
    "app.offline.handlers.LoginHandler",         -- Batch 2 / Plan 6 (Login, Create, Flush, ChangeName)
    "app.offline.handlers.RankHandler",          -- Batch 3 / Plan 8-9 (Leaderboard Top 100, Inspect pemain)
    "app.offline.OfflineBattleBuilder",          -- Batch 4 / Plan 10 (C2S_GetNormalBattleReport)
    "app.offline.handlers.HeroAndTeamHandler",   -- Batch 4 / Plan 11 (Formasi, upgrade hero/equipment, CP real-time)
    "app.offline.handlers.StageAndDungeonHandler", -- Batch 4 / Plan 12 (Story/Elite/Tower/Daily, First Clear)
    "app.offline.handlers.ArenaAndPvpHandler",   -- Batch 5 / Plan 13 (Arena, Revenge, High Arena, Camp Race)
    "app.offline.handlers.GuildHandler",         -- Batch 5 / Plan 14 (20 Guild, Join Semua/Auto-Fill, rival bot)
    "app.offline.handlers.MailAndAuctionHandler", -- Batch 5 / Plan 15 (Kotak Surat, Lelang, Dividen Jade)
    "app.offline.handlers.ShopHandler",          -- Batch 6 / Plan 16 (Toko Tetap/Event/Acak, refresh)
    "app.offline.handlers.RechargeHandler",      -- Batch 6 / Plan 17 (Top-Up offline, VIP, Voucher/FREEPAY)
    "app.offline.handlers.GachaHandler",         -- Batch 6 / Plan 18 (Recruit, Wish List, pity, Gacha event)
    "app.offline.handlers.ActivityAndMiniGameHandler", -- Batch 7 / Plan 19 (7-Day, Sign-in, aktivitas Top-Up, Nezha, Arcade)
    "app.offline.handlers.SocialAndCoopHandler", -- Batch 7 / Plan 20 (Teman, Co-op, Riot, Homestay, Mercenary)
    "app.offline.handlers.GiftCodeAndQoLHandler", -- Batch 7 / Plan 21 (Gift Code Console, Title/Head Frame)
    "app.offline.handlers.ItemAndCollectionHandler", -- Batch 7.5 / Plan 21A (Buka peti Tas, gabung fragment, equip koleksi)
    "app.offline.handlers.PassAndPayPackHandler",  -- Batch 7.5 / Plan 21B (Universal payId, Battle Pass, Fund, paket)
    "app.offline.handlers.DailyEventHandler",      -- Batch 7.5 / Plan 21C (Makan, Homestay, World/Country Boss, Kuis, Balap)
    "app.offline.handlers.FantasyServerHandler",   -- Plan Fix 8 (Server Prestise / Fantasy Server)
    "app.offline.handlers.ChaseHandler",           -- Plan Fix 13 (Bansos Subsidi Perjalanan ke Barat 41300..41306)
    "app.offline.handlers.EndgameSystemsHandler",  -- Plan Fix 17 (Mount/Spirit, Pet/Titah Langit, Sihir, Avatar, Sukma, Wizard)
    "app.offline.handlers.ThousandRealmDrawHandler", -- Fix 4 pintu Thousand Realm (Perburuan Harta, Pet Wish, Harta Abadi, Realm Xihe)
    "app.offline.handlers.GuildWarAndEventsHandler", -- Plan Fix 23 (DailyGuildWar MOBA 12 C2S, GuildServerAnswer, Guild Mail, Translate)
}

local function log(fmt, ...)
    print("[OfflineRouter] " .. string.format(fmt, ...))
end

-- -----------------------------------------------------------------------------
function OfflineRouter:ctor()
    self._handlers = {}        -- [c2sId] = function(router, c2sId, msg)
    self._queue = {}           -- antrean S2C {id=, msg=, silent=}
    self._flushScheduled = false
    self._unhandledLogged = {} -- supaya log C2S yang belum di-handle tidak spam
    self._pairs = self:_buildPairs()

    self:_registerCoreHandlers()
    self:_loadHandlerModules()
end

-- Pasangan C2S -> S2C dari MessageIDConst (sama dengan Request.lua & RequestService.lua)
function OfflineRouter:_buildPairs()
    local ret = {}
    for name, id in pairs(MessageIDConst) do
        if string.sub(name, 4, 6) == "C2S" then
            local s2cName = string.gsub(name, "C2S", "S2C")
            local s2cId = MessageIDConst[s2cName]
            if s2cId ~= nil then
                ret[id] = s2cId
            end
        end
    end
    return ret
end

function OfflineRouter:getResponseId(c2sId)
    return self._pairs[c2sId]
end

-- -----------------------------------------------------------------------------
-- Registrasi handler
-- -----------------------------------------------------------------------------
function OfflineRouter:register(c2sId, fn)
    assert(type(c2sId) == "number", "OfflineRouter:register c2sId harus number")
    assert(type(fn) == "function", "OfflineRouter:register handler harus function")
    if self._handlers[c2sId] then
        log("handler C2S %d ditimpa", c2sId)
    end
    self._handlers[c2sId] = fn
end

function OfflineRouter:unregister(c2sId)
    self._handlers[c2sId] = nil
end

function OfflineRouter:hasHandler(c2sId)
    return self._handlers[c2sId] ~= nil
end

function OfflineRouter:_loadHandlerModules()
    for _, moduleName in ipairs(HANDLER_MODULES) do
        local ok, mod = pcall(require, moduleName)
        if ok and type(mod) == "table" and type(mod.register) == "function" then
            local okReg, err = pcall(mod.register, self)
            if not okReg then
                log("gagal register %s: %s", moduleName, tostring(err))
            end
        else
            log("gagal memuat %s: %s", moduleName, tostring(mod))
        end
    end
end

-- Dipakai modul eksternal untuk mendaftar belakangan (mis. dari App/Login).
function OfflineRouter:loadModule(moduleName)
    local mod = require(moduleName)
    mod.register(self)
end

-- -----------------------------------------------------------------------------
-- Penanganan C2S
-- -----------------------------------------------------------------------------
function OfflineRouter:handle(c2sId, msg)
    local fn = self._handlers[c2sId]
    if fn then
        local ok, err = pcall(fn, self, c2sId, msg or {})
        if not ok then
            log("ERROR handler C2S %d: %s", c2sId, tostring(err))
            if __G__TRACKBACK__ then
                __G__TRACKBACK__(err)
            end
            self:_replyUnhandled(c2sId)
        end
        return
    end
    self:_replyUnhandled(c2sId)
end

-- Balasan senyap {ret = RET_ERROR} untuk C2S yang belum diimplementasikan, supaya
-- waiting mask hilang dan handler UI asli berhenti di "if ret ~= RET_OK then return".
function OfflineRouter:_replyUnhandled(c2sId)
    local s2cId = self._pairs[c2sId]
    if not self._unhandledLogged[c2sId] then
        self._unhandledLogged[c2sId] = true
        log("C2S %d belum di-handle (S2C %s)", c2sId, tostring(s2cId))
    end
    if s2cId then
        self:sendS2C(s2cId, { ret = MessageErrorConst.RET_ERROR }, { silent = true, raw = true })
    end
end

-- -----------------------------------------------------------------------------
-- Pengiriman S2C
-- -----------------------------------------------------------------------------
-- opts.silent : jangan munculkan tip error untuk ret ~= RET_OK
-- opts.raw    : lewati pbc, kirim tabel Lua apa adanya
-- opts.delay  : detik (default 0.01) sebelum antrean diproses
function OfflineRouter:sendS2C(s2cId, message, opts)
    opts = opts or {}
    table.insert(self._queue, {
        id = s2cId,
        msg = message or {},
        silent = opts.silent == true,
        raw = opts.raw == true,
    })
    self:_scheduleFlush(opts.delay)
end

-- Balas C2S dengan S2C pasangannya.
function OfflineRouter:reply(c2sId, message, opts)
    local s2cId = self._pairs[c2sId]
    if not s2cId then
        log("C2S %d tidak punya S2C pasangan", c2sId)
        return
    end
    self:sendS2C(s2cId, message, opts)
end

-- Push S2C yang diinisiasi "server" (notifikasi, sinkron data).
function OfflineRouter:push(s2cId, message, opts)
    self:sendS2C(s2cId, message, opts)
end

function OfflineRouter:_scheduleFlush(delay)
    if self._flushScheduled then
        return
    end
    self._flushScheduled = true
    scheduler.performWithDelayGlobal(function()
        self._flushScheduled = false
        self:_flush()
    end, delay or 0.01)
end

function OfflineRouter:_flush()
    -- ambil snapshot: S2C yang di-push di tengah dispatch masuk ke batch berikutnya
    local queue = self._queue
    self._queue = {}
    for _, item in ipairs(queue) do
        local ok, err = pcall(self._deliver, self, item)
        if not ok then
            log("ERROR dispatch S2C %d: %s", item.id, tostring(err))
            if crashPrint then
                crashPrint("[OfflineRouter] ERROR dispatch S2C " .. tostring(item.id) .. ": " .. tostring(err))
            end
            if __G__TRACKBACK__ then
                __G__TRACKBACK__(err)
            end
        end
    end
    if #self._queue > 0 then
        self:_scheduleFlush()
    end
end

function OfflineRouter:_deliver(item)
    local nm = G_NetworkManager
    if not nm then
        return
    end
    if not item.raw then
        local cs = MessageConst["cs" .. item.id]
        if cs then
            local ok, buf = pcall(pbc.encode, cs, item.msg)
            if ok and type(buf) == "string" and string.len(buf) > 0 then
                nm:receiveOfflineBuffer(item.id, buf, item.msg)
                return
            end
            if not ok then
                log("pbc.encode %s gagal (%s), fallback tabel", cs, tostring(buf))
            end
        end
    end
    -- pesan kosong (mis. S2C_KeepAlive) / encode gagal / raw -> tabel langsung
    nm:receiveOfflineTable(item.id, item.msg, item.silent)
end

-- -----------------------------------------------------------------------------
-- Waktu server offline
-- -----------------------------------------------------------------------------
function OfflineRouter:getServerTime()
    if G_OfflineDB then
        return G_OfflineDB:getServerTime()
    end
    return os.time()
end

-- Zona waktu dalam format server: menit + 720 (lihat ServerTimeService:_recvGetServerTime)
function OfflineRouter:getZoneValue()
    local now = os.time()
    local utc = os.time(os.date("!*t", now))
    local offsetMinutes = math.floor((now - utc) / 60 + 0.5)
    return 720 + offsetMinutes
end

-- -----------------------------------------------------------------------------
-- Handler inti Batch 1
-- -----------------------------------------------------------------------------
function OfflineRouter:_registerCoreHandlers()
    -- 30000 -> 30001 : heartbeat
    self:register(MessageIDConst.ID_C2S_KeepAlive, function(r, id, msg)
        r:sendS2C(MessageIDConst.ID_S2C_KeepAlive, {})
    end)

    -- 30011 -> 30012 : jam server = jam HP + offset NEXTDAY server aktif
    self:register(MessageIDConst.ID_C2S_GetServerTime, function(r, id, msg)
        r:sendS2C(MessageIDConst.ID_S2C_GetServerTime, {
            time = r:getServerTime(),
            zone = r:getZoneValue(),
        })
    end)

    -- Pesan satu arah (tanpa S2C) yang cukup diabaikan secara senyap
    local ignore = function() end
    if MessageIDConst.ID_C2S_NotifyDelay then
        self:register(MessageIDConst.ID_C2S_NotifyDelay, ignore)
    end
    if MessageIDConst.ID_C2S_UpdateStoryProgress then
        self:register(MessageIDConst.ID_C2S_UpdateStoryProgress, ignore)
    end
    if MessageIDConst.ID_C2S_SendClientLog then
        self:register(MessageIDConst.ID_C2S_SendClientLog, function(r, id, msg)
            r:reply(id, { ret = MessageErrorConst.RET_OK }, { silent = true })
        end)
    end
end

return OfflineRouter
