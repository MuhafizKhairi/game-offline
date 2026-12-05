-- =============================================================================
-- OfflineBotEngine.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_3 / Plan 7 : 1.000 Bot Virtual Prosedural per Server (0 KB save bloat)
--
-- Semua bot dibangkitkan secara deterministik di RAM dari seed
--   seed = serverId * 100000 + botIndex
-- sehingga TIDAK ADA satu byte pun data bot yang ditulis ke file save.
--
-- Aturan:
--   * Server dormant (is_initialized == false) & DEV-31  -> 0 bot (OfflineDB:getBotCount)
--   * UID bot = 90000000 + serverId * 10000 + botIndex   (OfflineDB.makeBotUid)
--   * botIndex 1 = bot terkuat (peringkat dasar #1), botIndex 1000 = terlemah (~15.000 CP)
--   * CP bot #1 = max(LANTAI, min(kurva Server Day, maxUserCP * 88%..92%))
--       -> bot tidak pernah melewati 92% CP akun User terkuat di server tsb.
--       -> saat User belum punya CP (Lv.1) dipakai LANTAI agar tangga tetap berjenjang.
--   * Bot peringkat > 49 berfluktuasi kecil per 2 jam (floor(os.time()/7200)) supaya
--     posisi bawah Top 100 saling salip secara alami. Peringkat 1..49 stabil.
--   * Capaian Stage/Tower/dll bot <= (maxUserValue - 1), dan 0 jika User belum clear.
--
-- Konvensi progres User untuk leaderboard non-CP (dipakai Batch 4 dst.):
--   acc.modules.rank_progress["<rank_type>"] = {v1 = nilai utama, v2 = id config pendamping}
--   contoh: ["10"] = {v1 = bintang story, v2 = story_chapter.id terakhir}
--           ["4"]  = {v1 = bintang tower, v2 = tower_dungeon.id terakhir}
--   Tulis lewat OfflineBotEngine.setUserProgress(acc, rankType, v1, v2) (hanya naik).
-- =============================================================================

local OfflineBotEngine = {}

-- -----------------------------------------------------------------------------
-- Konstanta (bisa di-tweak tanpa mengubah logika)
-- -----------------------------------------------------------------------------
OfflineBotEngine.CP_FLOOR_TOP   = 45000    -- CP minimal bot #1 (User Lv.1 / CP belum dihitung)
OfflineBotEngine.CP_BOTTOM      = 15000    -- CP bot #1000
OfflineBotEngine.CP_DAY_BASE    = 300000   -- kurva alami: BASE * day^EXP
OfflineBotEngine.CP_DAY_EXP     = 1.5
OfflineBotEngine.CAP_MIN        = 0.88     -- batas atas bot #1 terhadap maxUserCP
OfflineBotEngine.CAP_MAX        = 0.92
OfflineBotEngine.STABLE_TOP     = 49       -- peringkat 1..49 tanpa fluktuasi
OfflineBotEngine.FLUCT_AMP      = 0.012    -- +/-1,2% CP untuk peringkat > 49
OfflineBotEngine.FLUCT_PERIOD   = 7200     -- detik (2 jam)
OfflineBotEngine.LEVEL_MAX      = 155      -- HeroConst.LEVEL_MAX
OfflineBotEngine.OFFICER_MAX    = 14       -- official_rank id tertinggi
OfflineBotEngine.HERO_WEIGHTS   = {0.22, 0.18, 0.17, 0.15, 0.14, 0.14}  -- porsi CP per slot formasi

-- Rank type (salinan ComplexRankConst agar modul ini tidak bergantung pada UI)
local RT = {
    USER_LEVEL = 1, USER_POWER = 2, TOWER = 4, ARENA = 5, STORY_STAR = 10,
    HERO_COLLECT = 25, ELITE_STAR = 26, PET_STAGE = 27, SHIE_STAR = 31, GEM_MAZE = 39,
    OPEN_RANK_LEVEL = 54, OPEN_RANK_HERO_STAR = 55, OPEN_RANK_EQUIP_REFINE = 56, OPEN_RANK_POWER = 57,
    GUILD = 99, SINGLE_HERO = 100000, EINHERJAR = 200000, THEATRE = 210000,
    MOUNT = 240000, CROSS_POWER = 300002,
}
OfflineBotEngine.RANK = RT

local MOD = 2147483647

-- -----------------------------------------------------------------------------
-- Hash deterministik (aman untuk double Lua 5.1/LuaJIT: semua produk < 2^53)
-- -----------------------------------------------------------------------------
local function mix(x)
    x = math.floor(math.abs(x)) % MOD
    for i = 1, 3 do
        x = (x * 16807 + 12345 + i * 7919) % MOD
        local a = x % 65536
        local b = math.floor(x / 65536)
        x = (a * 31957 + b * 52711 + (a * b) % 9973) % MOD
    end
    return x
end

-- angka acak [0,1) yang selalu sama untuk (seed, salt)
local function rand(seed, salt)
    return mix(seed * 97 + (salt or 0) * 7) / MOD
end
OfflineBotEngine.rand = rand

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function db()
    return G_OfflineDB
end

local function OfflineDBClass()
    return require("app.offline.OfflineDB")
end

-- -----------------------------------------------------------------------------
-- Data config (dimuat malas sekali)
-- -----------------------------------------------------------------------------
local _cfg = nil

local FALLBACK_NAMES = {
    "Aaban", "Clydia", "Drusie", "Damitri", "Audriauna", "Toliver", "Kyel", "Johnryan",
    "Marcquis", "Khylin", "Eoline", "Kaeliegh", "Daouda", "Delford", "Kaiyanna", "Narain",
}

local function safeRequire(name)
    local ok, mod = pcall(require, name)
    if ok then
        return mod
    end
    return nil
end

local function loadConfig()
    if _cfg then
        return _cfg
    end
    _cfg = {
        latinNames = {},
        surnames = {},
        boyNames = {},
        girlNames = {},
        heroPool = {[1] = {}, [2] = {}, [3] = {}, [4] = {}},  -- [camp][color] = {baseId...}
        goldPool = {},       -- hero merah-emas (color 7) lintas faksi
        mainSex = {},        -- [7001..7004] = sex
        heroColor = {},      -- [baseId] = color (dipakai RollNotice)
        heroCountry = {},    -- [baseId] = faksi (Batch 7: bot ikut gacha event)
        collectTotal = 0,    -- jumlah hero is_show == 1 (pembagi persentase koleksi)
    }
    for camp = 1, 4 do
        for color = 3, 6 do
            _cfg.heroPool[camp][color] = {}
        end
    end

    -- nama latin (server SEA) dari robot Peak PvP
    local robot = safeRequire("app.config.act_peakpvp_robot")
    if robot then
        local seen = {}
        for i = 1, robot.length() do
            local ok, nm = pcall(function() return robot.indexOf(i).name_sa end)
            if ok and type(nm) == "string" and nm ~= "" and not seen[nm] and not string.find(nm, "[,#|_]") then
                seen[nm] = true
                table.insert(_cfg.latinNames, nm)
            end
        end
    end
    if #_cfg.latinNames == 0 then
        _cfg.latinNames = FALLBACK_NAMES
    end

    -- nama CN (marga + nama)
    local surname = safeRequire("app.config.name2_surname")
    local given = safeRequire("app.config.name3_name")
    if surname and given then
        for i = 1, surname.length() do
            table.insert(_cfg.surnames, surname.indexOf(i).surname)
        end
        for i = 1, given.length() do
            local row = given.indexOf(i)
            table.insert(_cfg.boyNames, row.name_boy)
            table.insert(_cfg.girlNames, row.name_girl)
        end
    end

    -- pool hero per faksi & warna
    local hero = safeRequire("app.config.hero")
    if hero then
        for i = 1, hero.length() do
            local h = hero.indexOf(i)
            local id, htype, color, country, show = h.id, h.type, h.color, h.country, h.is_show
            _cfg.heroColor[id] = color
            _cfg.heroCountry[id] = country
            if htype == 1 and id >= 7001 and id <= 7004 then
                _cfg.mainSex[id] = h.sex
            elseif htype == 2 then
                if show == 1 then
                    _cfg.collectTotal = _cfg.collectTotal + 1
                    if country >= 1 and country <= 4 and color >= 3 and color <= 6 then
                        table.insert(_cfg.heroPool[country][color], id)
                    end
                elseif show == 2 and color == 7 then
                    table.insert(_cfg.goldPool, id)
                end
            end
        end
    end
    -- fallback jika config tidak terbaca (mis. harness tanpa config)
    for camp = 1, 4 do
        for color = 3, 6 do
            if #_cfg.heroPool[camp][color] == 0 then
                for n = 1, 4 do
                    table.insert(_cfg.heroPool[camp][color], camp * 1000 + color * 100 + n)
                end
            end
        end
    end
    if _cfg.collectTotal == 0 then
        _cfg.collectTotal = 120
    end
    return _cfg
end
OfflineBotEngine.loadConfig = loadConfig

local function isChineseLang()
    return Lang ~= nil and (Lang.lang == "cn" or Lang.lang == "tw")
end

-- -----------------------------------------------------------------------------
-- Identitas statis bot (nama, faksi, hero formasi) -- tidak pernah berubah
-- -----------------------------------------------------------------------------
local NAME_STYLES = 4

local function makeName(sid, idx, sex, cfg)
    -- permutasi bijektif 1..1000 -> 0..999 (389 koprima dengan 1000) => nama unik per server
    local p = ((idx - 1) * 389 + sid * 131) % 1000
    local seed = sid * 100000 + idx
    if isChineseLang() and #cfg.surnames > 0 then
        local sur = cfg.surnames[p % #cfg.surnames + 1]
        local list = (sex == 2) and cfg.girlNames or cfg.boyNames
        local g = (math.floor(p / #cfg.surnames) * 37 + p) % #list + 1
        local name = sur .. list[g]
        if rand(seed, 41) < 0.35 then
            local g2 = (g * 13 + 5) % #list + 1
            name = name .. list[g2]
        end
        return name
    end
    local count = #cfg.latinNames
    local base = cfg.latinNames[p % count + 1]
    local style = math.floor(p / count) % NAME_STYLES
    if style == 1 then
        return base .. tostring(10 + math.floor(rand(seed, 42) * 89))
    elseif style == 2 then
        return "x" .. base
    elseif style == 3 then
        return base .. "_" .. string.sub(cfg.latinNames[(p * 7 + 3) % count + 1], 1, 3)
    end
    return base
end

-- [sid] = {list = {[idx] = identity}, names = {[name] = true}}
-- Identitas selalu dibuat berurutan idx 1..n oleh getServerBots -> deterministik.
local _identity = {}

local function getIdentity(sid, idx)
    local lang = isChineseLang() and "cn" or "la"
    local store = _identity[sid]
    if not store or store.lang ~= lang then   -- ganti bahasa -> nama dibangun ulang
        store = {list = {}, names = {}, lang = lang}
        _identity[sid] = store
    end
    local cached = store.list[idx]
    if cached then
        return cached
    end
    local cfg = loadConfig()
    local seed = sid * 100000 + idx
    local camp = 1 + math.floor(rand(seed, 1) * 4)
    local mainId = 7000 + camp
    local sex = cfg.mainSex[mainId] or ((camp == 1 or camp == 4) and 2 or 1)
    local ident = {
        uid = OfflineDBClass().makeBotUid(sid, idx),
        sid = sid,
        index = idx,
        seed = seed,
        camp = camp,
        base_id = mainId,
        sex = sex,
        name = makeName(sid, idx, sex, cfg),
        title = 0,
        head_frame_id = 0,
    }
    -- jamin nama unik di dalam server (tambah angka bila bentrok)
    local base, n = ident.name, 1
    while store.names[ident.name] do
        n = n + 1
        ident.name = base .. tostring(n)
    end
    store.names[ident.name] = true
    store.list[idx] = ident
    return ident
end

-- 5 hero pendamping (slot 2..6), kualitas naik mengikuti kekuatan bot & Server Day
local function pickHeroes(ident, strength, day)
    local cfg = loadConfig()
    local seed = ident.seed
    local maxColor = 5
    if (strength >= 0.6 and day >= 2) or day >= 5 then
        maxColor = 6
    end
    local allowGold = (#cfg.goldPool > 0) and strength >= 0.85 and day >= 15
    local picked, used = {}, {}
    for slot = 1, 5 do
        local r = rand(seed, 100 + slot)
        local color
        if allowGold and r < 0.25 then
            color = 7
        elseif maxColor >= 6 and r < 0.35 + strength * 0.5 then
            color = 6
        elseif r < 0.75 then
            color = 5
        else
            color = 4
        end
        local pool = (color == 7) and cfg.goldPool or cfg.heroPool[ident.camp][color]
        local start = math.floor(rand(seed, 200 + slot) * #pool)
        local chosen = nil
        for k = 0, #pool - 1 do
            local id = pool[(start + k) % #pool + 1]
            if not used[id] then
                chosen = id
                break
            end
        end
        if not chosen then  -- pool habis: turun 1 warna
            local alt = cfg.heroPool[ident.camp][5]
            for k = 1, #alt do
                if not used[alt[k]] then
                    chosen = alt[k]
                    break
                end
            end
        end
        if chosen then
            used[chosen] = true
            table.insert(picked, chosen)
        end
    end
    return picked
end

-- -----------------------------------------------------------------------------
-- Kurva CP
-- -----------------------------------------------------------------------------
function OfflineBotEngine.getCapRatio(sid, day)
    local span = OfflineBotEngine.CAP_MAX - OfflineBotEngine.CAP_MIN
    return OfflineBotEngine.CAP_MIN + span * rand(sid * 1000 + day, 3)
end

function OfflineBotEngine.getNaturalTopCP(day)
    day = math.max(day or 1, 1)
    return math.floor(OfflineBotEngine.CP_DAY_BASE * (day ^ OfflineBotEngine.CP_DAY_EXP))
end

-- CP bot #1 + CP bot terbawah untuk server
function OfflineBotEngine.getCPRange(sid)
    local d = db()
    local day = d:getServerDay(sid)
    local maxUser = d:getTopUserPower(sid)
    local cap = math.floor(maxUser * OfflineBotEngine.getCapRatio(sid, day))
    local top = math.max(OfflineBotEngine.CP_FLOOR_TOP, math.min(OfflineBotEngine.getNaturalTopCP(day), cap))
    local bottom = math.min(OfflineBotEngine.CP_BOTTOM, math.floor(top * 0.4))
    return top, bottom, day, maxUser
end

-- porsi kekuatan dasar peringkat i dari n (1 -> 1.0, n -> 0.0)
local function baseFactor(i, n)
    if n <= 1 then
        return 1
    end
    local g = (n - i) / (n - 1)
    return 0.65 * g * g * g + 0.35 * g
end

-- -----------------------------------------------------------------------------
-- Cache statistik per server (dibangun ulang saat Server Day / maxUserCP / jam berubah)
-- -----------------------------------------------------------------------------
local _stats = {}   -- [sid] = {key=, bots={idx->bot}, sorted={...}}

function OfflineBotEngine.clearCache(sid)
    if sid then
        _stats[sid] = nil
    else
        _stats = {}
    end
end

function OfflineBotEngine.invalidateServer(sid)
    OfflineBotEngine.clearCache(sid)
    if OfflineBotEngine.clearTitleCache then
        OfflineBotEngine.clearTitleCache(sid)
    end
end

-- PLAN FIX 26 (7F): Level pemain acuan untuk membatasi level bot agar selalu < level pemain.
-- Prioritas: akun aktif di server tersebut -> level tertinggi akun server -> fallback 1.
function OfflineBotEngine.getTopUserLevel(sid)
    local d = db()
    if not d then
        return 1
    end
    local cur = d:getCurrentAccount()
    if cur and cur.server_id == sid and cur.role then
        return math.max(1, math.floor(tonumber(cur.role.level) or 1))
    end
    local best = 0
    for _, acc in pairs(d:getAccounts(sid) or {}) do
        local lv = math.floor(tonumber(acc.role and acc.role.level) or 0)
        if lv > best then
            best = lv
        end
    end
    return math.max(1, best)
end

function OfflineBotEngine.getBotCount(sid)
    local d = db()
    if not d then
        return 0
    end
    return d:getBotCount(sid)
end

-- BOT_ON / BOT_OFF (OfflineDB setting bot_visible)
function OfflineBotEngine.isBotVisible()
    local d = db()
    return d ~= nil and d:getSetting("bot_visible") ~= false
end

local function buildBot(sid, idx, n, ctx)
    local ident = getIdentity(sid, idx)
    local span = ctx.top - ctx.bottom
    local cp = ctx.bottom + span * baseFactor(idx, n)
    if idx > OfflineBotEngine.STABLE_TOP then
        local jitter = (rand(ident.seed, ctx.bucket % 100000 + 500) - 0.5) * 2 * OfflineBotEngine.FLUCT_AMP
        cp = math.min(cp * (1 + jitter), ctx.stableFloor - 1)
    end
    cp = math.max(math.floor(cp), 1)
    local strength = (span > 0) and clamp((cp - ctx.bottom) / span, 0, 1) or 0
    local day = ctx.day

    local playerLv = math.max(1, math.floor(tonumber(ctx.playerLv) or 1))
    local lvCap = math.max(1, playerLv - 1)
    local lvMax = math.min(OfflineBotEngine.LEVEL_MAX, lvCap)
    local lvLow = math.max(1, math.min(lvMax, math.floor(lvMax * 0.4)))
    local level = math.floor(lvLow + (lvMax - lvLow) * (strength ^ 0.6) + rand(ident.seed, 11) * 2)
    level = clamp(level, 1, lvMax)

    local offMax = math.min(OfflineBotEngine.OFFICER_MAX, 1 + math.floor(day / 2))
    local officer = clamp(math.floor(offMax * (strength ^ 0.8) + 0.5), 0, offMax)

    local rankLv = clamp(math.floor(2 + strength * math.min(13, day * 0.6)), 0, 15)
    local star = clamp(math.floor(strength * 4 + day / 10), 0, 5)

    local heroIds = {ident.base_id}
    for _, id in ipairs(pickHeroes(ident, strength, day)) do
        table.insert(heroIds, id)
    end
    local heroes = {}
    local weights = OfflineBotEngine.HERO_WEIGHTS
    for slot, baseId in ipairs(heroIds) do
        table.insert(heroes, {
            id = ident.uid * 10 + slot,          -- id unik hero bot (uint64)
            base_id = baseId,
            level = level,
            rank_lv = rankLv,
            star_level = (slot == 1) and 0 or star,
            power = math.floor(cp * (weights[slot] or 0.1)),
            is_main = (slot == 1),
        })
    end

    -- Batch 7 / Plan 19: bot ikut Gacha Event aktif (OfflineEventScheduler)
    --   kompetitif (strength >= 0.55, faksi cocok / hero emas lintas faksi) -> dipasang di
    --   formasi + combine (rank/star naik); kolektor -> dipajang di limit_heros.
    local eventHeroes, limitHeros = {}, {}
    local cfg = loadConfig()
    for k, eh in ipairs(ctx.eventHeroes or {}) do
        local luck = rand(ident.seed, 900 + k * 31 + (ctx.cycle or 0) * 7)
        local campOk = eh.golden or cfg.heroCountry[eh.base_id] == ident.camp
        local owned = false
        for _, h in ipairs(heroes) do
            if h.base_id == eh.base_id then
                owned = true
            end
        end
        if not owned then
            if strength >= 0.55 and campOk and luck < 0.2 + strength * 0.6 then
                local slot = clamp(7 - k, 2, #heroes)
                local h = heroes[slot]
                if h then
                    h.base_id = eh.base_id
                    h.rank_lv = clamp(rankLv + 1 + math.floor(strength * 3), 0, 15)
                    h.star_level = clamp(star + 1, 0, 5)
                    h.event = eh.key
                    table.insert(eventHeroes, eh.base_id)
                    table.insert(limitHeros, eh.base_id)
                end
            elseif strength >= 0.15 and luck < 0.12 + strength * 0.35 then
                table.insert(limitHeros, eh.base_id)
            end
        end
    end

    return {
        event_heroes = eventHeroes,   -- hero event di formasi (ikut bertarung)
        limit_heros = limitHeros,     -- semua hero event milik bot (formasi + pajangan profil)
        kind = "bot",
        uid = ident.uid,
        sid = sid,
        index = idx,
        seed = ident.seed,
        name = ident.name,
        camp = ident.camp,
        base_id = ident.base_id,
        sex = ident.sex,
        title = ident.title,
        head_frame_id = ident.head_frame_id,
        power = cp,
        level = level,
        officer_level = officer,
        rank_lv = rankLv,
        strength = strength,
        heroes = heroes,
    }
end

-- Mengembalikan cache statistik server (atau nil jika 0 bot)
function OfflineBotEngine.getServerBots(sid)
    local n = OfflineBotEngine.getBotCount(sid)
    if n <= 0 then
        _stats[sid] = nil
        return nil
    end
    local top, bottom, day, maxUser = OfflineBotEngine.getCPRange(sid)
    local playerLv = OfflineBotEngine.getTopUserLevel(sid)
    local bucket = math.floor(os.time() / OfflineBotEngine.FLUCT_PERIOD)
    -- Batch 7: hero event aktif siklus ini (rotasi mingguan / DEV-31 / Gift Code EVENT_)
    local eventHeroes, cycle = {}, 0
    local okS, Sched = pcall(require, "app.offline.OfflineEventScheduler")
    if okS and type(Sched) == "table" and Sched.getEventHeroes then
        local okE, list, cyc = pcall(Sched.getEventHeroes, sid)
        if okE and type(list) == "table" then
            eventHeroes, cycle = list, cyc or 0
        end
    end
    local evKey = {}
    for _, eh in ipairs(eventHeroes) do
        table.insert(evKey, tostring(eh.base_id))
    end
    local key = table.concat({n, day, maxUser, playerLv, bucket, isChineseLang() and "cn" or "la", cycle,
                              table.concat(evKey, "-")}, ":")
    local cache = _stats[sid]
    if cache and cache.key == key then
        return cache
    end
    local ctx = {
        top = top,
        bottom = bottom,
        day = day,
        playerLv = playerLv,
        bucket = bucket,
        eventHeroes = eventHeroes,
        cycle = cycle,
    }
    ctx.stableFloor = bottom + (top - bottom) * baseFactor(OfflineBotEngine.STABLE_TOP, n)
    local bots, sorted = {}, {}
    for idx = 1, n do
        local bot = buildBot(sid, idx, n, ctx)
        bots[idx] = bot
        sorted[idx] = bot
    end
    table.sort(sorted, function(a, b)
        if a.power ~= b.power then
            return a.power > b.power
        end
        return a.uid < b.uid
    end)
    for pos, bot in ipairs(sorted) do
        bot.power_rank = pos
    end
    cache = {key = key, sid = sid, day = day, top = top, bottom = bottom, maxUser = maxUser,
             bots = bots, sorted = sorted, count = n}
    _stats[sid] = cache
    return cache
end

function OfflineBotEngine.getBot(sid, idx)
    local cache = OfflineBotEngine.getServerBots(sid)
    return cache and cache.bots[idx] or nil
end

function OfflineBotEngine.getBotByUid(uid)
    local kind, sid, idx = OfflineDBClass().parseUid(uid)
    if kind ~= "bot" then
        return nil
    end
    return OfflineBotEngine.getBot(sid, idx)
end

-- Bot terurut CP tertinggi (maks n)
function OfflineBotEngine.getTopBots(sid, n)
    local cache = OfflineBotEngine.getServerBots(sid)
    local list = {}
    if not cache then
        return list
    end
    for i = 1, math.min(n or cache.count, cache.count) do
        list[i] = cache.sorted[i]
    end
    return list
end

-- -----------------------------------------------------------------------------
-- Progres User (rank_progress) & batas atas capaian bot
-- -----------------------------------------------------------------------------
function OfflineBotEngine.getUserProgress(acc, rankType)
    local prog = acc and acc.modules and acc.modules.rank_progress
    local entry = prog and prog[tostring(rankType)]
    if type(entry) ~= "table" then
        return 0, 0
    end
    return tonumber(entry.v1) or 0, tonumber(entry.v2) or 0
end

-- Dipakai handler Stage/Tower (Batch 4): simpan capaian terbaik User (hanya naik)
function OfflineBotEngine.setUserProgress(acc, rankType, v1, v2)
    if not acc then
        return false
    end
    acc.modules = acc.modules or {}
    acc.modules.rank_progress = acc.modules.rank_progress or {}
    local key = tostring(rankType)
    local entry = acc.modules.rank_progress[key] or {v1 = 0, v2 = 0}
    v1 = tonumber(v1) or 0
    if v1 < (entry.v1 or 0) then
        return false
    end
    entry.v1 = v1
    entry.v2 = tonumber(v2) or entry.v2 or 0
    acc.modules.rank_progress[key] = entry
    if db() then
        db():markServerDirty(acc.server_id)
    end
    return true
end

-- Capaian tertinggi User di server: v1 terbesar + v2 milik akun tsb.
function OfflineBotEngine.getUserMaxProgress(sid, rankType)
    local best1, best2 = 0, 0
    for _, acc in pairs(db():getAccounts(sid)) do
        local v1, v2 = OfflineBotEngine.getUserProgress(acc, rankType)
        if v1 > best1 then
            best1, best2 = v1, v2
        end
    end
    return best1, best2
end

local function isStageType(rankType)
    return rankType == RT.STORY_STAR or rankType == RT.ELITE_STAR or rankType == RT.SHIE_STAR
        or rankType == RT.TOWER or rankType == RT.GEM_MAZE or rankType == RT.PET_STAGE
        or (rankType > RT.EINHERJAR and rankType < RT.EINHERJAR + 10000)
        or (rankType >= RT.THEATRE and rankType < RT.THEATRE + 10000)
end
OfflineBotEngine.isStageType = isStageType

-- v2 tower diturunkan proporsional lewat indeks tower_dungeon (agar id selalu valid)
local function scaleTowerId(userTowerId, ratio)
    local tower = safeRequire("app.config.tower_dungeon")
    if not tower or userTowerId <= 0 then
        return userTowerId
    end
    local index = tower.index and tower.index() or nil
    local userIdx = index and index[userTowerId]
    if not userIdx then
        return userTowerId
    end
    local idx = clamp(math.floor(userIdx * ratio), 1, userIdx)
    local row = tower.indexOf(idx)
    return row and row.id or userTowerId
end

-- Konteks per server untuk satu rank type (dihitung sekali per request leaderboard)
function OfflineBotEngine.makeRankContext(sid, rankType)
    local ctx = {sid = sid, rankType = rankType}
    if isStageType(rankType) then
        ctx.maxV1, ctx.maxV2 = OfflineBotEngine.getUserMaxProgress(sid, rankType)
    end
    return ctx
end

-- Nilai (value1, value2) bot untuk rank type. value1 <= 0 -> tidak masuk papan.
function OfflineBotEngine.getBotValue(bot, rankType, ctx)
    if rankType == RT.USER_POWER or rankType == RT.CROSS_POWER or rankType == RT.ARENA or rankType == RT.OPEN_RANK_POWER then
        return bot.power, 0
    elseif rankType == RT.USER_LEVEL or rankType == RT.OPEN_RANK_LEVEL then
        local botExp = (bot.level <= 1) and 0 or math.floor(rand(bot.seed, 54) * 5000)
        return bot.level, (rankType == RT.OPEN_RANK_LEVEL) and botExp or 0
    elseif rankType == RT.OPEN_RANK_HERO_STAR then
        local score = 0
        for _, h in ipairs(bot.heroes or {}) do
            if not h.is_main then
                local color = OfflineBotEngine.getHeroColor(h.base_id)
                local base = (color >= 7 and 1500) or (color == 6 and 750) or (color == 5 and 150) or 30
                score = score + base + (tonumber(h.star_level) or 0) * math.max(color - 2, 1) * 10
            end
        end
        return math.max(math.floor(score), 1), 0
    elseif rankType == RT.OPEN_RANK_EQUIP_REFINE then
        local day = db() and db():getServerDay(bot.sid) or 1
        local score = math.floor(300 + (day * 180 + 1200) * (0.3 + 0.7 * (bot.strength or 0.5)))
        return math.max(score, 1), 0
    elseif rankType == RT.HERO_COLLECT then
        local cfg = loadConfig()
        local day = db():getServerDay(bot.sid)
        local n = math.floor(6 + day * 1.5 * (0.4 + 0.6 * bot.strength) + rand(bot.seed, 21) * 3)
        return clamp(n, #bot.heroes, cfg.collectTotal), 0
    elseif rankType > RT.SINGLE_HERO and rankType < RT.SINGLE_HERO + 100000 then
        local heroBaseId = rankType - RT.SINGLE_HERO
        for _, h in ipairs(bot.heroes) do
            if h.base_id == heroBaseId then
                return h.power, 0
            end
        end
        return 0, 0
    elseif isStageType(rankType) then
        ctx = ctx or OfflineBotEngine.makeRankContext(bot.sid, rankType)
        local maxV1 = ctx.maxV1 or 0
        if maxV1 <= 1 then
            return 0, 0   -- User belum clear -> bot 0 (tidak tampil)
        end
        local ratio = 0.45 + 0.55 * (bot.strength ^ 0.7)
        local v1 = clamp(math.floor((maxV1 - 1) * ratio), 0, maxV1 - 1)
        local v2 = ctx.maxV2 or 0
        if rankType == RT.TOWER then
            v2 = scaleTowerId(v2, v1 / maxV1)
        end
        return v1, v2
    end
    return 0, 0   -- Mount, Guild & tipe lain: bot tidak ikut
end

-- Nilai (value1, value2) akun User untuk rank type
function OfflineBotEngine.getUserValue(acc, rankType)
    local role = acc.role or {}
    if rankType == RT.USER_POWER or rankType == RT.CROSS_POWER or rankType == RT.ARENA or rankType == RT.OPEN_RANK_POWER then
        return role.power or 0, 0
    elseif rankType == RT.USER_LEVEL then
        return role.level or 1, role.fly_level or 0
    elseif rankType == RT.OPEN_RANK_LEVEL then
        return role.level or 1, tonumber(role.exp) or 0
    elseif rankType == RT.OPEN_RANK_HERO_STAR or rankType == RT.OPEN_RANK_EQUIP_REFINE then
        local okA, AM = pcall(require, "app.offline.handlers.ActivityAndMiniGameHandler")
        if okA and AM and AM.openRankScore then
            local openType = (rankType == RT.OPEN_RANK_HERO_STAR) and 2 or 3
            return AM.openRankScore(acc, openType), 0
        end
        return 0, 0
    end
    local heroes = acc.modules and acc.modules.heroes
    local list = heroes and heroes.list or {}
    if rankType == RT.HERO_COLLECT then
        local seen, n = {}, 0
        for _, h in pairs(list) do
            if not h.is_main and h.base_id and not seen[h.base_id] then
                seen[h.base_id] = true
                n = n + 1
            end
        end
        return n, 0
    elseif rankType > RT.SINGLE_HERO and rankType < RT.SINGLE_HERO + 100000 then
        local heroBaseId = rankType - RT.SINGLE_HERO
        local best = 0
        for _, h in pairs(list) do
            if h.base_id == heroBaseId and (h.power or 0) > best then
                best = h.power
            end
        end
        return best, 0
    end
    return OfflineBotEngine.getUserProgress(acc, rankType)
end

-- -----------------------------------------------------------------------------
-- Util untuk RollNotice / Inspect
-- -----------------------------------------------------------------------------
-- Bot acak yang kekuatannya proporsional (bot kuat lebih sering muncul di pengumuman)
function OfflineBotEngine.pickRandomBot(sid, r1, r2)
    local cache = OfflineBotEngine.getServerBots(sid)
    if not cache then
        return nil
    end
    -- r^2 condong ke peringkat atas
    local pos = clamp(math.floor((r1 or math.random()) ^ 2 * cache.count) + 1, 1, cache.count)
    return cache.sorted[pos]
end

-- Warna/kualitas hero dari config (fallback: digit ratusan id)
function OfflineBotEngine.getHeroColor(baseId)
    local cfg = loadConfig()
    return cfg.heroColor[baseId] or (math.floor(baseId / 100) % 10)
end

-- -----------------------------------------------------------------------------
-- Batch 7 / Plan 21 : Title (title.lua) & Head Frame (head_frame.lua) progresif bot
--   Bot hanya memakai Title yang BENAR-BENAR ia capai dari peringkat & progres saat ini,
--   lalu otomatis memasang 1 Title terkuat (color, lalu total bonus stat). Begitu User
--   menyalip (#1 CP / #1 Arena / #1 event / juara faksi), hak Title #1 bot hilang dan
--   bot turun ke Title terkuat berikutnya. Hasil di-cache per kunci cache server.
-- -----------------------------------------------------------------------------
OfflineBotEngine.TITLE = {
    POWER_TOP1 = 9, POWER_TOP10 = 10, ARENA_TOP1 = 11, CAMP_CHAMP = {12, 13, 14, 15},
    HERO_COLLECT = 6, RED_EQUIP = 7, COOP = {36, 37}, CASUAL = {3, 4, 5, 44},
    DAY99 = 16, DAY365 = 109, OPEN_RANK_LEVEL = 89, OPEN_RANK_POWER = 98,
}
OfflineBotEngine.FRAME = {DEFAULT = 1, DAY30 = 3, COOP = 4, HERO_COLLECT = 6}

local _titleCfg = nil
local function titleCfg()
    if _titleCfg then
        return _titleCfg
    end
    _titleCfg = {titles = {}, frames = {}}
    local function num(row, key)
        local ok, v = pcall(function() return row[key] end)
        return (ok and tonumber(v)) or 0
    end
    local t = safeRequire("app.config.title")
    if t then
        for i = 1, t.length() do
            local row = t.indexOf(i)
            local id = num(row, "id")
            _titleCfg.titles[id] = {color = num(row, "color"), attr = num(row, "attr_value1") + num(row, "attr_value2"),
                                    attr_type1 = num(row, "attr_type1"), attr_value1 = num(row, "attr_value1"),
                                    attr_type2 = num(row, "attr_type2"), attr_value2 = num(row, "attr_value2")}
        end
    end
    local f = safeRequire("app.config.head_frame")
    if f then
        for i = 1, f.length() do
            local row = f.indexOf(i)
            _titleCfg.frames[num(row, "id")] = {color = num(row, "color")}
        end
    end
    return _titleCfg
end
OfflineBotEngine.titleConfig = titleCfg

-- urutan kekuatan Title: color lalu total bonus stat lalu id
function OfflineBotEngine.titleBetter(a, b)
    local c = titleCfg().titles
    local ta, tb = c[a] or {color = 0, attr = 0}, c[b] or {color = 0, attr = 0}
    if ta.color ~= tb.color then
        return ta.color > tb.color
    end
    if ta.attr ~= tb.attr then
        return ta.attr > tb.attr
    end
    return a > b
end

local function bestOf(list, cmp)
    local best = nil
    for _, id in ipairs(list) do
        if not best or cmp(id, best) then
            best = id
        end
    end
    return best or 0
end

local _titleMemo = {}   -- [sid] = {key=, map={uid->{title, frame, earned}}}
local _evaluating = false

function OfflineBotEngine.clearTitleCache(sid)
    if sid then
        _titleMemo[sid] = nil
    else
        _titleMemo = {}
    end
end

-- Title bot yang sudah dimiliki User manapun (event #1 direbut User)
local function userTitleSet(sid)
    local set = {}
    for _, acc in pairs(db():getAccounts(sid)) do
        local tf = acc.modules and acc.modules.title_frame
        for id in pairs(tf and tf.titles or {}) do
            set[tonumber(id)] = true
        end
    end
    return set
end

local function evaluateServer(sid, cache)
    local d = db()
    local T, F = OfflineBotEngine.TITLE, OfflineBotEngine.FRAME
    local accounts = {}
    for _, acc in pairs(d:getAccounts(sid)) do
        table.insert(accounts, acc)
    end
    local function usersAbove(power, field)
        local n = 0
        for _, acc in ipairs(accounts) do
            local v = acc.role and acc.role[field or "power"] or 0
            if v > power then
                n = n + 1
            end
        end
        return n
    end
    local day = cache.day
    local userOwned = userTitleSet(sid)
    -- #1 Arena (klasemen asli ArenaAndPvpHandler)
    local arenaTop = nil
    local okA, AH = pcall(require, "app.offline.handlers.ArenaAndPvpHandler")
    -- #1 tiap event mingguan aktif yang punya Title
    local eventTop = {}
    local okS, Sched = pcall(require, "app.offline.OfflineEventScheduler")
    if okS and Sched and Sched.getActiveEvents then
        local okE, active = pcall(Sched.getActiveEvents, sid)
        for _, e in ipairs(okE and active or {}) do
            if e.title and not userOwned[e.title] then
                local best, bestScore = nil, -1
                for pos = 1, math.min(50, cache.count) do
                    local b = cache.sorted[pos]
                    local score = rand(b.seed, 3000 + (e.order or 1) * 101) * (0.5 + b.strength)
                    if score > bestScore then
                        best, bestScore = b, score
                    end
                end
                if best then
                    eventTop[best.uid] = eventTop[best.uid] or {}
                    table.insert(eventTop[best.uid], e.title)
                end
            end
        end
    end
    -- juara faksi (bot ber-CP tertinggi per faksi, belum disalip User faksi tsb) setelah Camp Race pertama
    local campChamp = {}
    if day >= 7 then
        for camp = 1, 4 do
            local userBest = 0
            for _, acc in ipairs(accounts) do
                if (acc.role and acc.role.camp) == camp then
                    userBest = math.max(userBest, acc.role.power or 0)
                end
            end
            for _, b in ipairs(cache.sorted) do
                if b.camp == camp then
                    if b.power > userBest then
                        campChamp[b.uid] = camp
                    end
                    break
                end
            end
        end
    end
    -- peringkat level bot (Open Server Rank Level) - hanya diberikan setelah event selesai (hari 8+)
    local levelRank = {}
    if day >= 8 then
        local byLevel = {}
        for i = 1, math.min(cache.count, 30) do
            table.insert(byLevel, cache.sorted[i])
        end
        table.sort(byLevel, function(a, b)
            if a.level ~= b.level then return a.level > b.level end
            return a.power > b.power
        end)
        for i = 1, math.min(3, #byLevel) do
            levelRank[byLevel[i].uid] = i
        end
    end
    local cfg = loadConfig()
    local map = {}
    for _, b in ipairs(cache.sorted) do
        local earned, frames = {}, {F.DEFAULT}
        local cpRank = b.power_rank + usersAbove(b.power)
        if cpRank == 1 then
            table.insert(earned, T.POWER_TOP1)
        elseif cpRank <= 10 then
            table.insert(earned, T.POWER_TOP10)
        end
        if b.power_rank <= 30 and okA and AH and AH.getRank then
            local okR, rk = pcall(AH.getRank, sid, b.uid)
            if okR and tonumber(rk) == 1 then
                table.insert(earned, T.ARENA_TOP1)
            end
        end
        for _, tid in ipairs(eventTop[b.uid] or {}) do
            table.insert(earned, tid)
        end
        if campChamp[b.uid] then
            table.insert(earned, T.CAMP_CHAMP[campChamp[b.uid]])
        end
        if day >= 8 then
            if levelRank[b.uid] then
                table.insert(earned, T.OPEN_RANK_LEVEL + levelRank[b.uid] - 1)
            end
            if b.power_rank <= 3 then
                table.insert(earned, T.OPEN_RANK_POWER + b.power_rank - 1)
            end
        end
        local collect = OfflineBotEngine.getBotValue(b, RT.HERO_COLLECT)
        if collect >= math.floor(cfg.collectTotal * 0.6) then
            table.insert(earned, T.HERO_COLLECT)
            table.insert(frames, F.HERO_COLLECT)
        end
        if b.strength >= 0.55 and day >= 3 then
            table.insert(earned, T.RED_EQUIP)
        end
        if day >= 10 and b.strength >= 0.45 then
            table.insert(earned, (b.strength >= 0.7) and T.COOP[2] or T.COOP[1])
            table.insert(frames, F.COOP)
        end
        if rand(b.seed, 3301) < 0.15 + math.min(day, 60) / 200 then
            table.insert(earned, T.CASUAL[math.floor(rand(b.seed, 3302) * #T.CASUAL) + 1])
        end
        if day >= 30 then table.insert(frames, F.DAY30) end
        if day >= 99 then table.insert(earned, T.DAY99) end
        if day >= 365 then table.insert(earned, T.DAY365) end
        local fcfg = titleCfg().frames
        local frame = bestOf(frames, function(a, x)
            local ca, cx = (fcfg[a] or {}).color or 0, (fcfg[x] or {}).color or 0
            if ca ~= cx then return ca > cx end
            return a > x
        end)
        map[b.uid] = {title = bestOf(earned, OfflineBotEngine.titleBetter), frame = frame, earned = earned}
    end
    return map
end

-- {title, frame, earned} untuk bot (nil bila bukan bot / server tanpa bot)
function OfflineBotEngine.getBotTitleInfo(bot)
    if not bot then
        return nil
    end
    local cache = OfflineBotEngine.getServerBots(bot.sid)
    if not cache then
        return nil
    end
    -- jalur cepat: satu request leaderboard (detik yang sama) memakai hasil yang sama
    local memo0 = _titleMemo[bot.sid]
    local quick = cache.key .. "@" .. tostring(os.time())
    if memo0 and memo0.quick == quick and memo0.map then
        return memo0.map[bot.uid] or {title = 0, frame = OfflineBotEngine.FRAME.DEFAULT, earned = {}}
    end
    -- kunci: cache bot + CP & title milik User (penyalipan langsung terasa)
    local parts = {cache.key}
    for _, acc in pairs(db():getAccounts(bot.sid)) do
        local tf = acc.modules and acc.modules.title_frame
        local n = 0
        for _ in pairs(tf and tf.titles or {}) do n = n + 1 end
        table.insert(parts, tostring(acc.uid) .. "=" .. tostring(acc.role and acc.role.power or 0) .. "/" .. n)
    end
    table.sort(parts)
    local okA, AH = pcall(require, "app.offline.handlers.ArenaAndPvpHandler")
    if okA and AH and AH.getRank and not _evaluating then
        for _, acc in pairs(db():getAccounts(bot.sid)) do
            _evaluating = true
            local okR, rk = pcall(AH.getRank, bot.sid, acc.uid)
            _evaluating = false
            table.insert(parts, "a" .. tostring(okR and rk or 0))
        end
    end
    local key = table.concat(parts, "|")
    local memo = _titleMemo[bot.sid]
    if not memo or memo.key ~= key then
        if _evaluating then
            return {title = 0, frame = OfflineBotEngine.FRAME.DEFAULT, earned = {}}
        end
        _evaluating = true
        local ok, map = pcall(evaluateServer, bot.sid, cache)
        _evaluating = false
        memo = {key = key, map = ok and map or {}}
        _titleMemo[bot.sid] = memo
    end
    memo.quick = quick
    return memo.map[bot.uid] or {title = 0, frame = OfflineBotEngine.FRAME.DEFAULT, earned = {}}
end

-- Title & Head Frame yang sedang dipakai uid (User: acc.role, Bot: evaluasi progresif)
function OfflineBotEngine.getTitleFrame(uid)
    uid = tonumber(uid) or 0
    local kind = OfflineDBClass().parseUid(uid)
    if kind == "user" then
        local acc = db():getAccountByUid(uid)
        if acc and acc.role then
            return tonumber(acc.role.title) or 0, tonumber(acc.role.head_frame_id) or 0
        end
        return 0, 0
    elseif kind == "bot" then
        local info = OfflineBotEngine.getBotTitleInfo(OfflineBotEngine.getBotByUid(uid))
        if info then
            return info.title or 0, info.frame or 0
        end
    end
    return 0, 0
end

-- Ringkasan semua bot di server (debug / console)
function OfflineBotEngine.describe(sid)
    local cache = OfflineBotEngine.getServerBots(sid)
    if not cache then
        return string.format("server %d: 0 bot", sid)
    end
    local b1, bn = cache.sorted[1], cache.sorted[cache.count]
    return string.format("server %d day %d: %d bot | #1 %s CP %d (cap user %d) | #%d %s CP %d",
        sid, cache.day, cache.count, b1.name, b1.power, cache.maxUser, cache.count, bn.name, bn.power)
end

return OfflineBotEngine
