-- =============================================================================
-- OfflineDB.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_1 / Plan 1 : Core Offline Database & 31-Server Save Engine
--
-- Lokasi save : cc.FileUtils:getWritablePath() .. "userdata/"
--   offline_global_meta.json      -> daftar 31 server + pengaturan global
--   offline_server_<id>.json      -> LAZY: hanya dibuat saat akun pertama dibuat
--
-- Aturan yang diimplementasikan (lihat README.md bagian 3 & 4):
--   * SEA-1..15  : server normal  (cluster cross-server "normal"  = 1..15)
--   * SEA-16..30 : server fantasy (isFantasy_server = true, cluster "fantasy" = 16..30)
--   * DEV-31     : developer/observatory (1 akun, 0 bot, FREEPAY permanen)
--   * Dormant Server Rule : server tanpa akun -> is_initialized=false, tanpa file
--   * UID user : 10 SS AAAA  (10000000 + sid*10000 + slot)
--   * UID bot  : 90 SS BBBB  (90000000 + sid*10000 + botIndex)
--
-- Catatan cjson: semua map di-key dengan STRING ("1","2",..) supaya tidak ada
-- masalah "sparse array" saat json.encode, dan tidak ada nilai nil di tabel.
-- =============================================================================

local OfflineDB = class("OfflineDB")

local FileUtils = cc.FileUtils:getInstance()

-- -----------------------------------------------------------------------------
-- Konstanta
-- -----------------------------------------------------------------------------
OfflineDB.VERSION              = 1
OfflineDB.SERVER_COUNT         = 33
OfflineDB.NORMAL_FIRST         = 1
OfflineDB.NORMAL_LAST          = 15
OfflineDB.FANTASY_FIRST        = 16
OfflineDB.FANTASY_LAST         = 30
OfflineDB.DEV_SERVER_ID        = 31
OfflineDB.TEST_NORMAL_SERVER_ID  = 32
OfflineDB.TEST_FANTASY_SERVER_ID = 33

OfflineDB.MAX_ACCOUNTS         = 60   -- per server SEA-1..30 & TEST-32..33
OfflineDB.MAX_ACCOUNTS_DEV     = 1    -- DEV-31
OfflineDB.BOT_COUNT            = 1000 -- per server aktif SEA-1..30 & TEST-32..33
OfflineDB.MAX_GUILDS           = 20   -- per server

OfflineDB.USER_UID_BASE        = 10000000
OfflineDB.BOT_UID_BASE         = 90000000
OfflineDB.UID_SERVER_MUL       = 10000

OfflineDB.GROUP_NORMAL         = "normal"
OfflineDB.GROUP_FANTASY        = "fantasy"
OfflineDB.GROUP_DEV            = "dev"
OfflineDB.GROUP_TEST_NORMAL    = "test_normal"
OfflineDB.GROUP_TEST_FANTASY   = "test_fantasy"
OfflineDB.AUTO_SEED_TEST_SERVERS = true

OfflineDB.DAY_SECONDS          = 86400
-- Batas tabungan AFK (detik) yang boleh menumpuk per akun (default 7 hari).
OfflineDB.AFK_BANK_CAP_SECONDS = 7 * 86400

local META_FILE   = "offline_global_meta.json"
local SERVER_FILE = "offline_server_%d.json"

-- -----------------------------------------------------------------------------
-- Util lokal
-- -----------------------------------------------------------------------------
local function k(n)
    return tostring(n)
end

local function deepCopy(obj, seen)
    if type(obj) ~= "table" then
        return obj
    end
    seen = seen or {}
    if seen[obj] then
        return seen[obj]
    end
    local res = {}
    seen[obj] = res
    for key, value in pairs(obj) do
        res[deepCopy(key, seen)] = deepCopy(value, seen)
    end
    return res
end

local function safeEncode(data)
    local ok, str = pcall(json.encode, data)
    if ok and type(str) == "string" then
        return str
    end
    print("[OfflineDB] json.encode gagal: " .. tostring(str))
    return nil
end

local function safeDecode(str)
    if type(str) ~= "string" or str == "" then
        return nil
    end
    local ok, data = pcall(json.decode, str)
    if ok and type(data) == "table" then
        return data
    end
    print("[OfflineDB] json.decode gagal / file rusak")
    return nil
end

local function log(fmt, ...)
    (release_print or print)("[OfflineDB] " .. string.format(fmt, ...))   -- release_print: tetap muncul di logcat build rilis
end

-- -----------------------------------------------------------------------------
-- Konstruktor
-- -----------------------------------------------------------------------------
function OfflineDB:ctor()
    local writable = FileUtils:getWritablePath()
    if string.sub(writable, -1) ~= "/" then
        writable = writable .. "/"
    end
    self._dir = writable .. "userdata/"
    if not FileUtils:isDirectoryExist(self._dir) then
        FileUtils:createDirectory(self._dir)
    end

    self._serverCache = {}     -- [sid(number)] = serverData (yang sudah di-load)
    self._dirtyServers = {}    -- [sid(number)] = true
    self._metaDirty = false

    self._curServerId = nil    -- sesi aktif
    self._curSlot = nil

    self._mirrorAt = {}        -- Batch 8: [filename] = os.time() cermin terakhir
    self._mirrorPending = {}   -- [filename] = true (ditunda karena interval)
    pcall(self._restoreFromMirror, self)

    self:_loadMeta()
    if OfflineDB.AUTO_SEED_TEST_SERVERS ~= false then
        local okS, Seeder = pcall(require, "app.offline.OfflineEndgameSeeder")
        if okS and Seeder and Seeder.ensureTestServers then
            local okRun, created = pcall(Seeder.ensureTestServers, self)
            if not okRun then
                log("ensureTestServers gagal: %s", tostring(created))
            elseif (tonumber(created) or 0) > 0 then
                self:flush()
            end
        elseif not okS then
            log("require OfflineEndgameSeeder gagal: %s", tostring(Seeder))
        end
    end
end

-- -----------------------------------------------------------------------------
-- BATCH_8 / Plan 24: cermin cadangan save di folder app-specific eksternal.
-- writablePath (userdata/) ada di memori internal -> tidak bisa diambil lewat USB tanpa root.
-- Setiap simpan (maks. 1x per MIRROR_INTERVAL detik per file, selalu saat flush/background)
-- salinan JSON ditulis ke <MIRROR_DIRS>/offline_saves/ -> push_to_real_device_usb.ps1 -Action PullSaves.
-- Pulihkan: jika userdata kosong (install baru) atau ada file RESTORE_NOW di folder cermin,
-- save dari folder cermin disalin ke userdata sebelum meta dibaca.
-- -----------------------------------------------------------------------------
OfflineDB.MIRROR_DIRS = {
    "/storage/emulated/0/Android/data/com.playbest.zzxy/files/offline_saves/",
    "/sdcard/Android/data/com.playbest.zzxy/files/offline_saves/",
}
OfflineDB.MIRROR_INTERVAL = 60
OfflineDB.MIRROR_ENABLED = nil     -- nil = otomatis (hanya Android), true/false = paksa (uji PC)

local function fileExists(p)
    local f = io.open(p, "rb")
    if f then
        f:close()
        return true
    end
    return false
end

-- Android 11+: folder Android/data/<pkg>/ hanya dibuat sistem (dengan pemilik = app) saat Java
-- memanggil Context.getExternalFilesDir/getExternalCacheDir; mkdir langsung dari native ditolak,
-- dan folder buatan "adb push" dimiliki shell (2770) sehingga tidak bisa dibaca game.
-- Cocos tidak memanggilnya, jadi dipicu lewat LuaJavaBridge ke method static SDK bawaan APK
-- (exception Java ditangkap bridge -> aman dicoba berurutan).
OfflineDB.EXTERNAL_DIR_TRIGGERS = {
    {"com/gme/av/utils/QLog", "getDefaultDir", {}, "()Ljava/lang/String;"},
    {"net/aihelp/utils/DownloadHelper", "getTargetSavePath", {"offline", "probe"},
        "(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;"},
}
OfflineDB.EXTERNAL_SUBDIRS = {"offline/", "offline_saves/"}   -- titipan extra.assets & cermin save

function OfflineDB.ensureExternalAppDir()
    if OfflineDB._extDirDone ~= nil then
        return OfflineDB._extDirDone
    end
    OfflineDB._extDirDone = ""
    local okL, luaj = pcall(require, "cocos.cocos2d.luaj")
    if not okL or not luaj then
        return ""
    end
    for _, t in ipairs(OfflineDB.EXTERNAL_DIR_TRIGGERS) do
        local okC, ok, ret = pcall(luaj.callStaticMethod, t[1], t[2], t[3], t[4])
        log("pemicu folder eksternal %s.%s -> %s %s", t[1], t[2], tostring(okC and ok), tostring(ret))
        if okC and ok and type(ret) == "string" and ret ~= "" then
            OfflineDB._extDirDone = ret
            break
        end
    end
    -- subfolder dibuat oleh app sendiri (pemilik app) sebelum adb push mengisinya
    for _, base in ipairs(OfflineDB.MIRROR_DIRS) do
        local root = string.gsub(base, "offline_saves/$", "")
        for _, sub in ipairs(OfflineDB.EXTERNAL_SUBDIRS) do
            pcall(function() FileUtils:createDirectory(root .. sub) end)
        end
    end
    return OfflineDB._extDirDone
end

function OfflineDB:_mirrorDir()
    if self._mirrorResolved ~= nil then
        return self._mirrorResolved or nil
    end
    self._mirrorResolved = false
    local enabled = OfflineDB.MIRROR_ENABLED
    if enabled == nil then
        enabled = false
        pcall(function()
            enabled = cc.Application:getInstance():getTargetPlatform() == cc.PLATFORM_OS_ANDROID
        end)
        if enabled then
            pcall(OfflineDB.ensureExternalAppDir)
        end
    end
    if not enabled then
        return nil
    end
    for _, dir in ipairs(OfflineDB.MIRROR_DIRS) do
        pcall(function() FileUtils:createDirectory(dir) end)
        local probe = io.open(dir .. ".probe", "wb")
        if probe then
            probe:write("ok")
            probe:close()
            os.remove(dir .. ".probe")
            self._mirrorResolved = dir
            log("cermin cadangan save: %s", dir)
            return dir
        end
    end
    log("folder cermin cadangan tidak bisa ditulis (lewati)")
    return nil
end

function OfflineDB:_mirror(filename, str, force)
    local dir = self:_mirrorDir()
    if not dir or not str then
        return false
    end
    local now = os.time()
    local last = self._mirrorAt[filename]
    if not force and last and now - last < OfflineDB.MIRROR_INTERVAL then
        self._mirrorPending[filename] = true
        return false
    end
    local tmp = dir .. filename .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then
        return false
    end
    f:write(str)
    f:close()
    os.remove(dir .. filename)
    if not os.rename(tmp, dir .. filename) then
        os.remove(tmp)
        return false
    end
    self._mirrorAt[filename] = now
    self._mirrorPending[filename] = nil
    return true
end

function OfflineDB:_restoreFromMirror()
    local dir = self:_mirrorDir()
    if not dir then
        return 0
    end
    local force = fileExists(dir .. "RESTORE_NOW")
    if not force and FileUtils:isFileExist(self:_path(META_FILE)) then
        return 0
    end
    local files = {META_FILE}
    for sid = 1, OfflineDB.SERVER_COUNT do
        table.insert(files, string.format(SERVER_FILE, sid))
    end
    local n = 0
    for _, name in ipairs(files) do
        local f = io.open(dir .. name, "rb")
        if f then
            local s = f:read("*a")
            f:close()
            if s and safeDecode(s) then
                local cur = self:_path(name)
                if FileUtils:isFileExist(cur) then
                    FileUtils:writeStringToFile(FileUtils:getStringFromFile(cur), cur .. ".before_restore")
                end
                FileUtils:writeStringToFile(s, cur)
                n = n + 1
            end
        end
    end
    if force then
        os.remove(dir .. "RESTORE_NOW")
    end
    if n > 0 then
        log("save dipulihkan dari cermin: %d file%s", n, force and " (RESTORE_NOW)" or "")
    end
    return n
end

-- -----------------------------------------------------------------------------
-- File IO (tulis ke .tmp lalu ganti nama -> anti korup jika HP mati mendadak)
-- -----------------------------------------------------------------------------
function OfflineDB:_path(filename)
    return self._dir .. filename
end

function OfflineDB:_readJson(filename)
    local path = self:_path(filename)
    if FileUtils:isFileExist(path) then
        local data = safeDecode(FileUtils:getStringFromFile(path))
        if data then
            return data
        end
    end
    -- Batch 8: HP mati di antara rename (utama -> .bak, .tmp -> utama): .tmp = tulisan terbaru yang utuh
    local tmp = path .. ".tmp"
    if FileUtils:isFileExist(tmp) then
        local data = safeDecode(FileUtils:getStringFromFile(tmp))
        if data then
            log("memakai %s (penyimpanan terakhir sempat terputus)", filename .. ".tmp")
            return data
        end
    end
    -- fallback ke backup jika file utama rusak / hilang
    local bak = path .. ".bak"
    if FileUtils:isFileExist(bak) then
        log("memakai backup %s", filename .. ".bak")
        return safeDecode(FileUtils:getStringFromFile(bak))
    end
    return nil
end

function OfflineDB:_writeJson(filename, data)
    local str = safeEncode(data)
    if not str then
        return false
    end
    local path = self:_path(filename)
    local tmpName = filename .. ".tmp"
    local tmpPath = self:_path(tmpName)

    if not FileUtils:writeStringToFile(str, tmpPath) then
        -- fallback: tulis langsung
        return FileUtils:writeStringToFile(str, path)
    end

    -- simpan versi lama sebagai .bak
    if FileUtils:isFileExist(path) then
        local bakPath = path .. ".bak"
        if FileUtils:isFileExist(bakPath) then
            FileUtils:removeFile(bakPath)
        end
        local okBak = pcall(function()
            FileUtils:renameFile(self._dir, filename, filename .. ".bak")
        end)
        if not okBak and FileUtils:isFileExist(path) then
            FileUtils:removeFile(path)
        end
    end

    local okRename, renamed = pcall(function()
        return FileUtils:renameFile(self._dir, tmpName, filename)
    end)
    if not okRename or renamed == false or not FileUtils:isFileExist(path) then
        FileUtils:writeStringToFile(str, path)
        if FileUtils:isFileExist(tmpPath) then
            FileUtils:removeFile(tmpPath)
        end
    end
    pcall(self._mirror, self, filename, str, false)   -- Batch 8: cermin cadangan USB
    return true
end

-- -----------------------------------------------------------------------------
-- META GLOBAL (offline_global_meta.json)
-- -----------------------------------------------------------------------------
function OfflineDB.getServerGroup(sid)
    if sid >= OfflineDB.NORMAL_FIRST and sid <= OfflineDB.NORMAL_LAST then
        return OfflineDB.GROUP_NORMAL
    elseif sid >= OfflineDB.FANTASY_FIRST and sid <= OfflineDB.FANTASY_LAST then
        return OfflineDB.GROUP_FANTASY
    elseif sid == OfflineDB.DEV_SERVER_ID then
        return OfflineDB.GROUP_DEV
    elseif sid == OfflineDB.TEST_NORMAL_SERVER_ID then
        return OfflineDB.GROUP_TEST_NORMAL
    elseif sid == OfflineDB.TEST_FANTASY_SERVER_ID then
        return OfflineDB.GROUP_TEST_FANTASY
    end
    return nil
end

function OfflineDB.getServerName(sid)
    if sid == OfflineDB.DEV_SERVER_ID then
        return "DEV-" .. sid
    elseif sid == OfflineDB.TEST_NORMAL_SERVER_ID or sid == OfflineDB.TEST_FANTASY_SERVER_ID then
        return "TEST-" .. sid
    end
    return "SEA-" .. sid
end

function OfflineDB:_defaultServerEntry(sid)
    local group = OfflineDB.getServerGroup(sid)
    return {
        id = sid,
        name = OfflineDB.getServerName(sid),
        group = group,
        is_fantasy = (group == OfflineDB.GROUP_FANTASY or group == OfflineDB.GROUP_TEST_FANTASY),
        is_dev = (group == OfflineDB.GROUP_DEV),
        is_test_endgame = (group == OfflineDB.GROUP_TEST_NORMAL or group == OfflineDB.GROUP_TEST_FANTASY),
        is_initialized = false,
        open_time = 0,
        day_offset = 0,       -- jumlah hari yang dimajukan lewat NEXTDAY
        account_count = 0,
        last_slot = 0,        -- slot terakhir yang dipakai login di server ini
    }
end

function OfflineDB:_defaultMeta()
    local servers = {}
    for sid = 1, OfflineDB.SERVER_COUNT do
        servers[k(sid)] = self:_defaultServerEntry(sid)
    end
    return {
        version = OfflineDB.VERSION,
        created_time = os.time(),
        last_server_id = 1,
        servers = servers,
        settings = {
            freepay_mode = false,  -- FREEPAY global SEA-1..30 (DEV-31 selalu ON)
            gacha_rate_mult = 1,   -- RATE_ORI=1 / RATE_2X=2 / RATE_5X=5
            bot_visible = true,    -- BOT_ON / BOT_OFF
            fps = 60,              -- FPS_60 / FPS_120
        },
    }
end

function OfflineDB:_loadMeta()
    local meta = self:_readJson(META_FILE)
    local def = self:_defaultMeta()
    if not meta then
        self._meta = def
        self._metaDirty = true
        self:saveMeta()
        log("meta baru dibuat (%d server)", OfflineDB.SERVER_COUNT)
        return
    end

    -- migrasi / lengkapi field yang hilang
    meta.servers = meta.servers or {}
    for sid = 1, OfflineDB.SERVER_COUNT do
        local entry = meta.servers[k(sid)]
        local defEntry = def.servers[k(sid)]
        if type(entry) ~= "table" then
            meta.servers[k(sid)] = defEntry
        else
            for field, value in pairs(defEntry) do
                if entry[field] == nil then
                    entry[field] = value
                end
            end
            -- nama/group selalu mengikuti aturan terbaru
            entry.id = sid
            entry.name = defEntry.name
            entry.group = defEntry.group
            entry.is_fantasy = defEntry.is_fantasy
            entry.is_dev = defEntry.is_dev
            entry.is_test_endgame = defEntry.is_test_endgame
        end
    end
    meta.settings = meta.settings or {}
    for field, value in pairs(def.settings) do
        if meta.settings[field] == nil then
            meta.settings[field] = value
        end
    end
    meta.version = OfflineDB.VERSION
    meta.last_server_id = meta.last_server_id or 1
    self._meta = meta
end

function OfflineDB:saveMeta()
    if self:_writeJson(META_FILE, self._meta) then
        self._metaDirty = false
        return true
    end
    return false
end

function OfflineDB:getMeta()
    return self._meta
end

function OfflineDB:getSetting(key)
    return self._meta.settings[key]
end

function OfflineDB:setSetting(key, value)
    self._meta.settings[key] = value
    self:saveMeta()
end

function OfflineDB:getLastServerId()
    return self._meta.last_server_id or 1
end

function OfflineDB:setLastServerId(sid)
    self._meta.last_server_id = sid
    self:saveMeta()
end

-- -----------------------------------------------------------------------------
-- Info server
-- -----------------------------------------------------------------------------
function OfflineDB:isValidServerId(sid)
    return type(sid) == "number" and sid >= 1 and sid <= OfflineDB.SERVER_COUNT
end

function OfflineDB:getServerInfo(sid)
    return self._meta.servers[k(sid)]
end

-- Daftar 31 server (urut id). Dipakai ServerListManager / PopupServerList (Batch 2).
function OfflineDB:getServerList()
    local list = {}
    for sid = 1, OfflineDB.SERVER_COUNT do
        table.insert(list, self._meta.servers[k(sid)])
    end
    return list
end

function OfflineDB:isServerInitialized(sid)
    local info = self:getServerInfo(sid)
    return info ~= nil and info.is_initialized == true
end

function OfflineDB:isFantasyServer(sid)
    local info = self:getServerInfo(sid)
    return info ~= nil and info.is_fantasy == true
end

function OfflineDB:isDevServer(sid)
    return sid == OfflineDB.DEV_SERVER_ID
end

function OfflineDB:isTestEndgameServer(sid)
    return sid == OfflineDB.TEST_NORMAL_SERVER_ID or sid == OfflineDB.TEST_FANTASY_SERVER_ID
end

function OfflineDB:getMaxAccounts(sid)
    if self:isDevServer(sid) then
        return OfflineDB.MAX_ACCOUNTS_DEV
    end
    return OfflineDB.MAX_ACCOUNTS
end

-- Jumlah bot virtual yang hidup di server (0 jika dormant / DEV-31).
function OfflineDB:getBotCount(sid)
    if self:isDevServer(sid) or not self:isServerInitialized(sid) then
        return 0
    end
    return OfflineDB.BOT_COUNT
end

-- Server aktif dalam cluster cross-server yang sama (1..15 / 16..30).
-- DEV-31 tidak punya cluster sendiri (pakai getObservatoryServers).
function OfflineDB:getCrossServerCluster(sid)
    local group = OfflineDB.getServerGroup(sid)
    local first, last
    if group == OfflineDB.GROUP_NORMAL then
        first, last = OfflineDB.NORMAL_FIRST, OfflineDB.NORMAL_LAST
    elseif group == OfflineDB.GROUP_FANTASY then
        first, last = OfflineDB.FANTASY_FIRST, OfflineDB.FANTASY_LAST
    elseif group == OfflineDB.GROUP_TEST_NORMAL or group == OfflineDB.GROUP_TEST_FANTASY then
        return self:isServerInitialized(sid) and {sid} or {}
    else
        return {}
    end
    local list = {}
    for id = first, last do
        if self:isServerInitialized(id) then
            table.insert(list, id)
        end
    end
    return list
end

-- Semua server aktif SEA-1..30 (Global Observatory DEV-31).
function OfflineDB:getObservatoryServers()
    local list = {}
    for id = 1, OfflineDB.FANTASY_LAST do
        if self:isServerInitialized(id) then
            table.insert(list, id)
        end
    end
    return list
end

-- -----------------------------------------------------------------------------
-- Waktu server (jam HP + offset NEXTDAY per server)
-- -----------------------------------------------------------------------------
function OfflineDB:getDayOffset(sid)
    local info = self:getServerInfo(sid)
    return info and info.day_offset or 0
end

function OfflineDB:getServerTime(sid)
    sid = sid or self._curServerId
    local offset = sid and self:getDayOffset(sid) or 0
    return os.time() + offset * OfflineDB.DAY_SECONDS
end

function OfflineDB:getServerOpenTime(sid)
    local info = self:getServerInfo(sid)
    return info and info.open_time or 0
end

-- Server Day (Hari ke-1 = hari server dibuka). 0 jika dormant.
function OfflineDB:getServerDay(sid)
    local info = self:getServerInfo(sid)
    if not info or not info.is_initialized or info.open_time <= 0 then
        return 0
    end
    local function dayStart(t)
        local d = os.date("*t", t)
        d.hour, d.min, d.sec = 0, 0, 0
        return os.time(d)
    end
    local openDay = dayStart(info.open_time)
    local nowDay = dayStart(self:getServerTime(sid))
    local day = math.floor((nowDay - openDay) / OfflineDB.DAY_SECONDS + 0.5) + 1
    return math.max(day, 1)
end

-- -----------------------------------------------------------------------------
-- Data per server (offline_server_<id>.json) - LAZY
-- -----------------------------------------------------------------------------
function OfflineDB:_defaultServerData(sid)
    return {
        version = OfflineDB.VERSION,
        server_id = sid,
        accounts = {},        -- ["slot"] = account
        guilds = {},          -- ["guildId"] = guild (Batch 5)
        auction = {},         -- data lelang (Batch 5)
        server_records = {},  -- rekor First Clear: ["recordId"] = {uid=..,time=..}
        bot_state = {
            seed = sid * 7919 + 12345,
            enabled = not self:isDevServer(sid),
            last_tick_time = 0,
        },
        next_guild_id = 1,
    }
end

-- Mengembalikan data server; nil jika server dormant (file tidak dibuat!).
function OfflineDB:getServerData(sid)
    if not self:isValidServerId(sid) then
        return nil
    end
    local cached = self._serverCache[sid]
    if cached then
        return cached
    end
    if not self:isServerInitialized(sid) then
        return nil
    end
    local data = self:_readJson(string.format(SERVER_FILE, sid))
    if not data then
        -- meta bilang aktif tapi file hilang -> buat ulang kosong
        data = self:_defaultServerData(sid)
        self._dirtyServers[sid] = true
    else
        local def = self:_defaultServerData(sid)
        for field, value in pairs(def) do
            if data[field] == nil then
                data[field] = value
            end
        end
    end
    self._serverCache[sid] = data
    return data
end

function OfflineDB:markServerDirty(sid)
    self._dirtyServers[sid] = true
end

function OfflineDB:saveServer(sid)
    local data = self._serverCache[sid]
    if not data then
        return false
    end
    local ok = self:_writeJson(string.format(SERVER_FILE, sid), data)
    if ok then
        self._dirtyServers[sid] = nil
    end
    return ok
end

-- Simpan semua yang kotor (panggil saat app ke background / interval autosave).
function OfflineDB:flush()
    for sid, _ in pairs(self._dirtyServers) do
        self:saveServer(sid)
    end
    if self._metaDirty then
        self:saveMeta()
    end
    -- Batch 8: cermin yang tertunda interval ditulis sekarang (autosave 30 dtk / background)
    for filename in pairs(self._mirrorPending or {}) do
        pcall(self._mirror, self, filename, FileUtils:getStringFromFile(self:_path(filename)), true)
    end
end

-- Mengaktifkan server (Dormant -> Server Day 1). Dipanggil otomatis oleh createAccount.
function OfflineDB:initServer(sid)
    if not self:isValidServerId(sid) then
        return nil
    end
    local info = self:getServerInfo(sid)
    if info.is_initialized then
        return self:getServerData(sid)
    end
    info.is_initialized = true
    info.open_time = os.time()
    info.day_offset = 0
    info.account_count = 0

    local data = self:_defaultServerData(sid)
    data.bot_state.last_tick_time = info.open_time
    self._serverCache[sid] = data
    self:saveServer(sid)
    self:saveMeta()
    log("server %s aktif (Server Day 1)", info.name)
    return data
end

-- -----------------------------------------------------------------------------
-- UID (8 digit anti-bentrok)
-- -----------------------------------------------------------------------------
function OfflineDB.makeUserUid(sid, slot)
    return OfflineDB.USER_UID_BASE + sid * OfflineDB.UID_SERVER_MUL + slot
end

function OfflineDB.makeBotUid(sid, botIndex)
    return OfflineDB.BOT_UID_BASE + sid * OfflineDB.UID_SERVER_MUL + botIndex
end

function OfflineDB.isUserUid(uid)
    return type(uid) == "number" and uid >= OfflineDB.USER_UID_BASE and uid < 20000000
end

function OfflineDB.isBotUid(uid)
    return type(uid) == "number" and uid >= OfflineDB.BOT_UID_BASE and uid < 100000000
end

-- return kind("user"/"bot"), serverId, slotOrBotIndex  (nil jika bukan UID offline)
function OfflineDB.parseUid(uid)
    local base, kind
    if OfflineDB.isUserUid(uid) then
        base, kind = OfflineDB.USER_UID_BASE, "user"
    elseif OfflineDB.isBotUid(uid) then
        base, kind = OfflineDB.BOT_UID_BASE, "bot"
    else
        return nil
    end
    local rest = uid - base
    local sid = math.floor(rest / OfflineDB.UID_SERVER_MUL)
    local idx = rest % OfflineDB.UID_SERVER_MUL
    return kind, sid, idx
end

-- -----------------------------------------------------------------------------
-- Akun (60 slot / server, 1 slot di DEV-31)
-- -----------------------------------------------------------------------------
-- Struktur akun. Field "role" & "modules" diisi bertahap oleh Batch berikutnya
-- (S2C_GetAll, hero, stage, dll). Semua key map berupa string.
function OfflineDB:_newAccount(sid, slot, opts)
    opts = opts or {}
    local now = self:getServerTime(sid)
    return {
        uid = OfflineDB.makeUserUid(sid, slot),
        slot = slot,
        server_id = sid,
        name = opts.name or "",
        create_time = now,
        last_login_time = 0,
        last_logout_time = 0,
        total_online_seconds = 0,

        -- role dasar (dipetakan ke UserBaseData schema saat S2C_GetUser)
        role = {
            level = 1,
            exp = 0,
            base_id = opts.base_id or 0,   -- hero id karakter utama (pilih gender)
            camp = opts.camp or 0,
            officer_level = 0,
            power = 0,
            guide_id = 0,
            change_name_count = 0,
            recharge_total = 0,
            recharge_today = 0,
            recharge_month = 0,
            vip_exp = 0,
        },
        currencies = {},   -- ["resId"] = num
        recovers = {},     -- ["recoverId"] = {num=, time=}

        -- ekonomi offline
        voucher_balance = 0,      -- Saldo Voucher Top-Up ($) hasil grinding
        voucher_total_earned = 0,
        freepay_on = false,       -- FREEPAY per akun (DEV-31 dipaksa true)

        -- tabungan AFK & stamina (diakumulasi oleh advanceServerDay / login)
        afk_bank_seconds = 0,
        stamina_bank_seconds = 0,
        last_settle_time = now,

        guild_id = 0,
        cloned_from = 0,
        modules = {},      -- ["heroes"], ["stage"], ["items"], ... (Batch 2+)
    }
end

function OfflineDB:getAccounts(sid)
    local data = self:getServerData(sid)
    return data and data.accounts or {}
end

-- Daftar akun terurut slot (array) untuk UI Switch Account.
function OfflineDB:listAccounts(sid)
    local list = {}
    for _, acc in pairs(self:getAccounts(sid)) do
        table.insert(list, acc)
    end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    return list
end

function OfflineDB:getAccount(sid, slot)
    local data = self:getServerData(sid)
    if not data then
        return nil
    end
    return data.accounts[k(slot)]
end

function OfflineDB:getAccountByUid(uid)
    local kind, sid, slot = OfflineDB.parseUid(uid)
    if kind ~= "user" then
        return nil
    end
    return self:getAccount(sid, slot)
end

function OfflineDB:getAccountCount(sid)
    local n = 0
    for _ in pairs(self:getAccounts(sid)) do
        n = n + 1
    end
    return n
end

function OfflineDB:getFreeSlot(sid)
    if not self:isValidServerId(sid) then
        return nil
    end
    local accounts = self:getAccounts(sid)
    for slot = 1, self:getMaxAccounts(sid) do
        if accounts[k(slot)] == nil then
            return slot
        end
    end
    return nil
end

-- Membuat akun baru. slot opsional (nil = slot kosong pertama).
-- opts = {name=, base_id=, camp=, clone_from_slot=}
-- return account atau nil, errMsg
function OfflineDB:createAccount(sid, slot, opts)
    if not self:isValidServerId(sid) then
        return nil, "invalid_server"
    end
    -- Dormant Server Rule: akun pertama mengaktifkan server
    local data = self:getServerData(sid) or self:initServer(sid)

    slot = slot or self:getFreeSlot(sid)
    if not slot then
        return nil, "server_full"
    end
    if slot < 1 or slot > self:getMaxAccounts(sid) then
        return nil, "invalid_slot"
    end
    if data.accounts[k(slot)] then
        return nil, "slot_used"
    end

    local acc = self:_newAccount(sid, slot, opts)
    if self:isDevServer(sid) then
        acc.freepay_on = true
    end
    data.accounts[k(slot)] = acc

    local info = self:getServerInfo(sid)
    info.account_count = self:getAccountCount(sid)

    if opts and opts.clone_from_slot then
        self:cloneAccount(sid, opts.clone_from_slot, slot)
    end

    self:saveServer(sid)
    self:saveMeta()
    log("akun dibuat %s slot %d uid %d", info.name, slot, acc.uid)
    return acc
end

function OfflineDB:deleteAccount(sid, slot)
    local data = self:getServerData(sid)
    if not data or not data.accounts[k(slot)] then
        return false
    end
    data.accounts[k(slot)] = nil
    local info = self:getServerInfo(sid)
    info.account_count = self:getAccountCount(sid)
    if self._curServerId == sid and self._curSlot == slot then
        self._curServerId, self._curSlot = nil, nil
    end
    self:saveServer(sid)
    self:saveMeta()
    return true
end

-- Menyalin progres (role, mata uang, modul hero/stage/dll) dari slot lain di server yang sama.
-- Identitas (uid, slot, nama, create_time) & ekonomi voucher TIDAK ikut disalin.
function OfflineDB:cloneAccount(sid, fromSlot, toSlot)
    local src = self:getAccount(sid, fromSlot)
    local dst = self:getAccount(sid, toSlot)
    if not src then
        return false, "source_not_found"
    end
    if not dst then
        return false, "target_not_found"
    end
    if fromSlot == toSlot then
        return false, "same_slot"
    end

    local keepName = dst.name
    local keepBaseId = dst.role.base_id
    dst.role = deepCopy(src.role)
    dst.role.recharge_total = 0
    dst.role.recharge_today = 0
    dst.role.recharge_month = 0
    if keepBaseId and keepBaseId ~= 0 then
        dst.role.base_id = keepBaseId
    end
    dst.currencies = deepCopy(src.currencies)
    dst.recovers = deepCopy(src.recovers)
    dst.modules = deepCopy(src.modules)
    dst.name = keepName
    dst.guild_id = 0
    dst.cloned_from = src.uid
    dst.last_settle_time = self:getServerTime(sid)

    self:markServerDirty(sid)
    self:saveServer(sid)
    log("clone slot %d -> slot %d (server %d)", fromSlot, toSlot, sid)
    return true
end

-- Modul data per akun (dipakai Batch 2+ untuk menyimpan hero/stage/item, dll)
function OfflineDB:getModule(acc, name, default)
    acc = acc or self:getCurrentAccount()
    if not acc then
        return nil
    end
    if acc.modules[name] == nil and default ~= nil then
        acc.modules[name] = default
    end
    return acc.modules[name]
end

function OfflineDB:setModule(acc, name, value)
    acc = acc or self:getCurrentAccount()
    if not acc then
        return
    end
    acc.modules[name] = value
    self:markServerDirty(acc.server_id)
end

-- -----------------------------------------------------------------------------
-- Sesi aktif (akun yang sedang login)
-- -----------------------------------------------------------------------------
function OfflineDB:setCurrentSession(sid, slot)
    local acc = self:getAccount(sid, slot)
    if not acc then
        return nil
    end
    self._curServerId = sid
    self._curSlot = slot
    acc.last_login_time = self:getServerTime(sid)
    self:settleOfflineBank(acc)

    local info = self:getServerInfo(sid)
    info.last_slot = slot
    self._meta.last_server_id = sid
    self:saveServer(sid)
    self:saveMeta()
    return acc
end

function OfflineDB:clearCurrentSession()
    local acc = self:getCurrentAccount()
    if acc then
        acc.last_logout_time = self:getServerTime(acc.server_id)
        self:markServerDirty(acc.server_id)
    end
    self:flush()
    self._curServerId, self._curSlot = nil, nil
end

function OfflineDB:getCurrentServerId()
    return self._curServerId
end

function OfflineDB:getCurrentSlot()
    return self._curSlot
end

function OfflineDB:getCurrentAccount()
    if not self._curServerId or not self._curSlot then
        return nil
    end
    return self:getAccount(self._curServerId, self._curSlot)
end

function OfflineDB:getCurrentUid()
    local acc = self:getCurrentAccount()
    return acc and acc.uid or 0
end

-- -----------------------------------------------------------------------------
-- Slot terpilih di layar Login (BATCH_2 / Plan 5)
-- Disimpan di meta (servers[sid].last_slot) agar tetap diingat setelah game ditutup.
-- -----------------------------------------------------------------------------
function OfflineDB:isValidSlot(sid, slot)
    return type(slot) == "number" and slot >= 1 and slot <= self:getMaxAccounts(sid)
end

-- Slot yang akan dipakai tombol "Mulai Game" untuk server sid.
-- Urutan: slot terakhir yang dipilih/dipakai -> akun pertama yang ada -> slot 1.
function OfflineDB:getSelectedSlot(sid)
    if not self:isValidServerId(sid) then
        return 1
    end
    local info = self:getServerInfo(sid)
    local slot = info and info.last_slot or 0
    if self:isValidSlot(sid, slot) then
        return slot
    end
    local list = self:listAccounts(sid)
    if list[1] then
        return list[1].slot
    end
    return 1
end

function OfflineDB:setSelectedSlot(sid, slot)
    if not self:isValidServerId(sid) or not self:isValidSlot(sid, slot) then
        return false
    end
    local info = self:getServerInfo(sid)
    info.last_slot = slot
    self:saveMeta()
    return true
end

-- Clone tertunda: slot sumber yang progresnya disalin saat akun baru dibuat
-- (dipilih lewat tombol "Clone" di popup Ganti Akun). Hanya di memori.
function OfflineDB:setPendingClone(sid, fromSlot)
    self._pendingClone = self._pendingClone or {}
    self._pendingClone[sid] = fromSlot
end

function OfflineDB:getPendingClone(sid)
    return self._pendingClone and self._pendingClone[sid] or nil
end

function OfflineDB:takePendingClone(sid)
    local slot = self:getPendingClone(sid)
    if self._pendingClone then
        self._pendingClone[sid] = nil
    end
    return slot
end

-- Token login offline yang dikirim di C2S_Login.token: "offline:<sid>:<slot>"
function OfflineDB.makeLoginToken(sid, slot)
    return string.format("offline:%d:%d", sid, slot)
end

function OfflineDB.parseLoginToken(token)
    if type(token) ~= "string" then
        return nil
    end
    local sid, slot = string.match(token, "^offline:(%d+):(%d+)$")
    if not sid then
        return nil
    end
    return tonumber(sid), tonumber(slot)
end

-- -----------------------------------------------------------------------------
-- Voucher Top-Up & FREEPAY
-- -----------------------------------------------------------------------------
-- FREEPAY efektif: DEV-31 selalu ON; selain itu flag akun ATAU mode global.
function OfflineDB:isFreepay(acc)
    acc = acc or self:getCurrentAccount()
    if not acc then
        return false
    end
    if self:isDevServer(acc.server_id) or self:isTestEndgameServer(acc.server_id) then
        return true
    end
    return acc.freepay_on == true or self._meta.settings.freepay_mode == true
end

function OfflineDB:setFreepay(on, acc)
    acc = acc or self:getCurrentAccount()
    if not acc then
        return false
    end
    if self:isDevServer(acc.server_id) then
        acc.freepay_on = true -- permanen
    else
        acc.freepay_on = (on == true)
    end
    self:markServerDirty(acc.server_id)
    self:saveServer(acc.server_id)
    return true
end

function OfflineDB:getVoucherBalance(acc)
    acc = acc or self:getCurrentAccount()
    return acc and acc.voucher_balance or 0
end

function OfflineDB:addVoucher(amount, acc)
    acc = acc or self:getCurrentAccount()
    if not acc or type(amount) ~= "number" or amount <= 0 then
        return 0
    end
    acc.voucher_balance = acc.voucher_balance + amount
    acc.voucher_total_earned = (acc.voucher_total_earned or 0) + amount
    self:markServerDirty(acc.server_id)
    return acc.voucher_balance
end

-- Membayar paket. FREEPAY -> gratis (voucher utuh). Jika tidak -> potong voucher.
-- return true/false, sisaSaldo
function OfflineDB:spendVoucher(price, acc)
    acc = acc or self:getCurrentAccount()
    if not acc then
        return false, 0
    end
    if self:isFreepay(acc) then
        return true, acc.voucher_balance
    end
    price = tonumber(price) or 0
    if acc.voucher_balance < price then
        return false, acc.voucher_balance
    end
    acc.voucher_balance = acc.voucher_balance - price
    self:markServerDirty(acc.server_id)
    self:saveServer(acc.server_id)
    return true, acc.voucher_balance
end

-- -----------------------------------------------------------------------------
-- Tabungan AFK & Stamina
-- -----------------------------------------------------------------------------
-- Menambahkan waktu berlalu sejak last_settle_time ke bank AFK/stamina akun.
-- Logika pencairan hadiah (patroli, stamina) dilakukan oleh Batch 5 (Plan 15).
function OfflineDB:settleOfflineBank(acc, now)
    now = now or self:getServerTime(acc.server_id)
    local last = acc.last_settle_time or now
    local elapsed = now - last
    if elapsed > 0 then
        acc.afk_bank_seconds = math.min((acc.afk_bank_seconds or 0) + elapsed, OfflineDB.AFK_BANK_CAP_SECONDS)
        acc.stamina_bank_seconds = (acc.stamina_bank_seconds or 0) + elapsed
    end
    acc.last_settle_time = now
    self:markServerDirty(acc.server_id)
end

-- Diambil (dan dikosongkan) oleh handler patroli/stamina saat diklaim.
function OfflineDB:takeAfkBank(acc)
    acc = acc or self:getCurrentAccount()
    if not acc then
        return 0
    end
    self:settleOfflineBank(acc)
    local sec = acc.afk_bank_seconds or 0
    acc.afk_bank_seconds = 0
    self:markServerDirty(acc.server_id)
    return sec
end

function OfflineDB:takeStaminaBank(acc)
    acc = acc or self:getCurrentAccount()
    if not acc then
        return 0
    end
    self:settleOfflineBank(acc)
    local sec = acc.stamina_bank_seconds or 0
    acc.stamina_bank_seconds = 0
    self:markServerDirty(acc.server_id)
    return sec
end

-- -----------------------------------------------------------------------------
-- NEXTDAY : maju +N hari untuk 1 server (akun & bot di server lain tidak berubah)
-- -----------------------------------------------------------------------------
function OfflineDB:advanceServerDay(sid, addDays)
    addDays = math.floor(tonumber(addDays) or 1)
    if addDays <= 0 or not self:isServerInitialized(sid) then
        return false
    end
    local data = self:getServerData(sid)
    local info = self:getServerInfo(sid)

    -- 1) settle dulu semua akun pada waktu sebelum maju
    local before = self:getServerTime(sid)
    for _, acc in pairs(data.accounts) do
        self:settleOfflineBank(acc, before)
    end

    -- 2) majukan kalender server
    info.day_offset = (info.day_offset or 0) + addDays
    local after = self:getServerTime(sid)

    -- 3) seluruh akun ikut menabung AFK & stamina untuk hari yang dilompati
    for _, acc in pairs(data.accounts) do
        self:settleOfflineBank(acc, after)
        acc.daily_reset_pending = true -- di-reset oleh handler daily (Batch 5/6)
    end

    -- 4) pertumbuhan bot mengikuti Server Day (Batch 3 membaca getServerDay)
    data.bot_state.last_tick_time = after

    self:markServerDirty(sid)
    self:saveServer(sid)
    self:saveMeta()
    log("NEXTDAY %s +%d hari -> Server Day %d", info.name, addDays, self:getServerDay(sid))
    return true, self:getServerDay(sid)
end

-- -----------------------------------------------------------------------------
-- Server Record (First Clear) - hanya akun user yang boleh mencatat
-- -----------------------------------------------------------------------------
function OfflineDB:getServerRecord(sid, recordId)
    local data = self:getServerData(sid)
    return data and data.server_records[k(recordId)] or nil
end

function OfflineDB:setServerRecord(sid, recordId, uid)
    if not OfflineDB.isUserUid(uid) then
        return false -- bot dilarang mengambil First Clear
    end
    local data = self:getServerData(sid)
    if not data or data.server_records[k(recordId)] then
        return false
    end
    data.server_records[k(recordId)] = { uid = uid, time = self:getServerTime(sid) }
    self:markServerDirty(sid)
    return true
end

-- CP tertinggi akun user di server (dipakai cap CP bot 85%-92% di Batch 3).
function OfflineDB:getTopUserPower(sid)
    local top = 0
    for _, acc in pairs(self:getAccounts(sid)) do
        local p = acc.role and acc.role.power or 0
        if p > top then
            top = p
        end
    end
    return top
end

return OfflineDB
