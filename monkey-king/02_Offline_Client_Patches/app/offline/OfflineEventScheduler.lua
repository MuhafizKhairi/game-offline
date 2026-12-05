-- =============================================================================
-- OfflineEventScheduler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_7 / Plan 19 : Penjadwal otomatis 74+ event bergilir per Server Day
--
-- Konsep:
--   * Event PEMAIN BARU mengikuti umur server (Server Day): 7-Day Carnival (hari 1-7,
--     klaim s.d. hari 8), 14-Day Login, Open Server Rank (hari 1-7), Level Gift &
--     Monthly Sign-in (selalu), First Recharge / Accumulate Pay / Growth Fund / Daily Pack.
--   * Event TERBATAS (74+ entri di EVENTS) berputar abadi tiap siklus 7 hari:
--       cycleNo    = floor((serverDay - 1) / 7)            (0, 1, 2, ...)
--       cycleIndex = cycleNo % totalCycles
--       event aktif siklus = EVENTS[(cycleIndex * PER_CYCLE + k) % #EVENTS + 1], k = 0..PER_CYCLE-1
--     -> setiap event (gratis maupun berbayar) pasti muncul bergantian, lalu berulang.
--   * Jendela waktu siklus memakai jam server offline (jam HP + offset NEXTDAY server),
--     sehingga NEXTDAY otomatis memajukan rotasi HANYA untuk server tsb.
--   * DEV-31 : semua event aktif sekaligus.  Gift Code EVENT_<KEY> memaksa satu event
--     aktif di semua server (setting "forced_events"), EVENT_RESET menghapus paksaan.
--   * Event Gacha Hero (Limited Red / Banner Emas / Nezha) memilih 1 hero per siklus
--     secara deterministik (seed server + siklus). Hero ini juga dipakai bot di
--     OfflineBotEngine (bot ikut gacha event) & RollNotice -> 100% sinkron.
--
-- API utama:
--   S.getServerDay(sid), S.getCycle(sid) -> cycleNo, cycleIndex, startTime, endTime
--   S.getActiveEvents(sid)      -> {event + start_time/end_time/award_time}
--   S.isActive(sid, key)        -> bool, event
--   S.getEventHeroes(sid)       -> {{key=, base_id=, color=, golden=}}  (event gacha aktif)
--   S.getDrawActives(sid)       -> DrawActiveInfo[] untuk S2C_GetCustomActivityInfo
--   S.getNewPlayerStatus(sid)   -> tabel status event pemain baru
--   S.forceEvent(key, on) / S.clearForced()
--   S.describe(sid)             -> teks ringkas (Gift Code EVENT_LIST / debug)
-- =============================================================================

local S = {}

S.CYCLE_DAYS = 7
S.PER_CYCLE  = 6          -- event terbatas aktif bersamaan per siklus
S.DAY_SECONDS = 86400

-- id DrawActivityConst (DrawActiveInfo.act_id)
S.DRAW = {ORE = 1, LUCK = 3, GACHA = 4, MYTHIC1 = 5, MYTHIC2 = 6, PARADISE = 7, MOUNT_PARADISE = 8, HARMONY = 9}

-- -----------------------------------------------------------------------------
-- Katalog event terbatas (urutan = urutan rotasi). kind:
--   hero_gacha : gacha hero terbatas (hero = "gold" / "red") -> bot ikut gacha
--   draw       : aktivitas draw berbasis DrawActiveInfo (act_id = draw)
--   minigame   : arcade berhadiah Voucher Top-Up ($) + Jade (ActivityAndMiniGameHandler)
--   festival   : festival musiman / event tema
--   pay        : event berbayar (paket / akumulasi top-up / scratch)
--   rank       : event peringkat mingguan (#1 -> Title event)
-- title = id title.lua untuk Juara #1 event (dipakai evaluasi Title bot Plan 21)
-- -----------------------------------------------------------------------------
S.EVENTS = {
    -- siklus 0
    {key = "NEZHA_GOLD",        name = "Banner Emas Nezha",            kind = "hero_gacha", hero = "gold", banner = "golden", title = 33, draw = 4},
    {key = "FISHING",           name = "Memancing (Fishing)",          kind = "minigame", game = "fishing", title = 114},
    {key = "LUCKY_TURNTABLE",   name = "Turntable Keberuntungan",      kind = "draw", draw = 3},
    {key = "GRAND_FESTIVAL",    name = "Grand Festival",               kind = "festival", title = 17},
    {key = "DAILY_TOPUP_BONUS", name = "Bonus Top-Up Harian",          kind = "pay"},
    {key = "TOWER_DEFENSE",     name = "Tower Defense (td)",           kind = "minigame", game = "td"},
    -- siklus 1
    {key = "LIMITED_RED_HERO",  name = "Gacha Hero Merah Terbatas",    kind = "hero_gacha", hero = "red", banner = "golden", title = 84},
    {key = "MONOPOLY",          name = "Monopoli",                     kind = "minigame", game = "monopoly"},
    {key = "LABYRINTH",         name = "Labyrinth",                    kind = "festival", title = 87},
    {key = "TICKET_SCRATCH",    name = "Ticket Scratch",               kind = "pay"},
    {key = "INSCRIPTION_ORE",   name = "Gali Prasasti (Ore)",          kind = "draw", draw = 1},
    {key = "NINE_GRID_CHESS",   name = "Catur Sembilan Kotak",         kind = "minigame", game = "nineGridChess"},
    -- siklus 2
    {key = "GOLDEN_HERO",       name = "Golden Hero Pray",             kind = "hero_gacha", hero = "gold", banner = "golden", title = 101, draw = 4},
    {key = "PUSH_BOX",          name = "Sokoban (Push Box)",           kind = "minigame", game = "pushBox"},
    {key = "LUCKY_TOWER",       name = "Lucky Tower",                  kind = "draw"},
    {key = "SPRING_FESTIVAL",   name = "Festival Musim Semi",          kind = "festival", title = 102},
    {key = "ACCUMULATE_TOPUP",  name = "Akumulasi Top-Up Mingguan",    kind = "pay"},
    {key = "LIAR_BAR",          name = "Liar's Bar",                   kind = "minigame", game = "liarBar"},
    -- siklus 3
    {key = "MYTHIC_EQUIP_1",    name = "Recruit Senjata Mitos I",      kind = "draw", draw = 5},
    {key = "GAME_PEACH",        name = "Panen Persik",                 kind = "minigame", game = "gamePeach"},
    {key = "SUMMER_FESTIVAL",   name = "Festival Musim Panas",         kind = "festival", title = 106},
    {key = "ARENA_WEEK_RANK",   name = "Peringkat Arena Mingguan",     kind = "rank"},
    {key = "LIMITED_RED_HERO_2", name = "Gacha Hero Merah Terbatas II", kind = "hero_gacha", hero = "red", banner = "golden", title = 84},
    {key = "GAME_SHOOT",        name = "Menembak (Shoot)",             kind = "minigame", game = "gameShoot"},
    -- siklus 4
    {key = "RABBIT_PARADISE",   name = "Taman Kelinci",                kind = "draw", draw = 7},
    {key = "SOULCARD_VOYAGE",   name = "Balap Perahu Jiwa",            kind = "minigame", game = "soulcardVoyage"},
    {key = "HALLOWEEN",         name = "Halloween",                    kind = "festival", title = 108},
    {key = "RECHARGE_REBATE",   name = "Rebate Top-Up",                kind = "pay"},
    {key = "WEST_LAKE_CHESS",   name = "Catur Danau Barat",            kind = "minigame", game = "westLakeChess"},
    {key = "POWER_WEEK_RANK",   name = "Peringkat CP Mingguan",        kind = "rank"},
    -- siklus 5
    {key = "NEZHA_GOLD_2",      name = "Banner Emas Nezha II",         kind = "hero_gacha", hero = "gold", banner = "golden", title = 33, draw = 4},
    {key = "BONE_3HIT",         name = "Bone 3-Hit",                   kind = "minigame", game = "bone3Hit"},
    {key = "MID_AUTUMN",        name = "Festival Pertengahan Musim Gugur", kind = "festival", title = 102},
    {key = "MOUNT_PARADISE",    name = "Taman Tunggangan",             kind = "draw", draw = 8},
    {key = "HOT_GIFT_PACK",     name = "Paket Hot Sale",               kind = "pay"},
    {key = "ICE_CRUSH",         name = "Hancurkan Es",                 kind = "minigame", game = "iceCrush"},
    -- siklus 6
    {key = "MYTHIC_EQUIP_2",    name = "Recruit Senjata Mitos II",     kind = "draw", draw = 6},
    {key = "WINTER_SNOW",       name = "Festival Musim Dingin",        kind = "festival", title = 106},
    {key = "IGNITE",            name = "Nyalakan Lentera",             kind = "minigame", game = "ignite"},
    {key = "PET_DRAW_WISH",     name = "Doa Hewan Peliharaan",         kind = "draw"},
    {key = "SEVEN_DAY_GOODS",   name = "Paket 7 Hari",                 kind = "pay"},
    {key = "STAGE_WEEK_RANK",   name = "Peringkat Stage Mingguan",     kind = "rank"},
    -- siklus 7
    {key = "LIMITED_RED_HERO_3", name = "Gacha Hero Merah Terbatas III", kind = "hero_gacha", hero = "red", banner = "golden", title = 84},
    {key = "YUANXIAO",          name = "Festival Lampion",             kind = "festival", title = 17},
    {key = "WEST_HUNT",         name = "Perburuan Barat",              kind = "minigame", game = "westHunt"},
    {key = "HARMONY_SPRINT",    name = "Sprint Harmoni",               kind = "draw", draw = 9},
    {key = "DAILY_DRAW_10",     name = "Sepuluh Tarikan Harian",       kind = "pay"},
    {key = "NATIONAL_CHESS",    name = "Catur Hari Nasional",          kind = "minigame", game = "nationalDayChess"},
    -- siklus 8
    {key = "GOLDEN_HERO_2",     name = "Golden Hero Pray II",          kind = "hero_gacha", hero = "gold", banner = "golden", title = 101, draw = 4},
    {key = "JACKPOT",           name = "Jackpot",                      kind = "minigame", game = "jackpot"},
    {key = "DUANWU",            name = "Festival Perahu Naga",         kind = "festival", title = 87},
    {key = "BENEFIT_FROM_SKY",  name = "Berkah dari Langit",           kind = "pay"},
    {key = "TOTEM_ACT",         name = "Event Totem",                  kind = "draw"},
    {key = "SPRING_COUPLET",    name = "Bait Musim Semi",              kind = "minigame", game = "springCouplet"},
    -- siklus 9
    {key = "TOWER_WEEK_RANK",   name = "Peringkat Tower Mingguan",     kind = "rank"},
    {key = "MAZE_TREASURE",     name = "Harta Labirin",                kind = "minigame", game = "maze"},
    {key = "SUMMER_2",          name = "Festival Musim Panas II",      kind = "festival", title = 106},
    {key = "SKIN_SALE",         name = "Diskon Skin",                  kind = "pay"},
    {key = "LIMITED_RED_HERO_4", name = "Gacha Hero Merah Terbatas IV", kind = "hero_gacha", hero = "red", banner = "golden", title = 84},
    {key = "RUNNING_MAN",       name = "Balap Lari Guru",              kind = "minigame", game = "runningMan"},
    -- siklus 10
    {key = "DOLL_MACHINE",      name = "Mesin Boneka",                 kind = "minigame", game = "doll"},
    {key = "RELAY_GIFT",        name = "Hadiah Estafet",               kind = "pay"},
    {key = "THANKSGIVING",      name = "Festival Syukur",              kind = "festival", title = 108},
    {key = "AVATAR_DRAW",       name = "Recruit Kartu Avatar",         kind = "draw"},
    {key = "NEZHA_GOLD_3",      name = "Banner Emas Nezha III",        kind = "hero_gacha", hero = "gold", banner = "golden", title = 33, draw = 4},
    {key = "SUPREME_TREASURE",  name = "Harta Tertinggi",              kind = "minigame", game = "supremeTreasure"},
    -- siklus 11
    {key = "GUILD_ACTIVE_WEEK", name = "Pekan Aktif Guild",            kind = "rank"},
    {key = "LUCKY_BOX",         name = "Kotak Keberuntungan",          kind = "minigame", game = "luckyBox"},
    {key = "NEW_YEAR",          name = "Festival Tahun Baru",          kind = "festival", title = 17},
    {key = "WEEKEND_BENEFIT",   name = "Bonus Akhir Pekan",            kind = "pay"},
    {key = "DESIRE_REWARD",     name = "Hadiah Harapan",               kind = "draw"},
    {key = "GAME_SHIP",         name = "Kapal Harta",                  kind = "minigame", game = "gameShip"},
    -- siklus 12
    {key = "GOLDEN_HERO_3",     name = "Golden Hero Pray III",         kind = "hero_gacha", hero = "gold", banner = "golden", title = 101, draw = 4},
    {key = "PEOPLE_MAGIC",      name = "Sihir Rakyat",                 kind = "festival", title = 102},
    {key = "HOME_PARTY",        name = "Pesta Homestay",               kind = "minigame", game = "homeParty"},
    {key = "RED_HERO_GIFT",     name = "Paket Hero Merah",             kind = "pay"},
    {key = "CROSS_POWER_RANK",  name = "Peringkat CP Lintas Server",   kind = "rank"},
    {key = "FISHING_2",         name = "Memancing Akbar",              kind = "minigame", game = "fishing", title = 114},
}

S.KIND_NAME = {
    hero_gacha = "Gacha Hero", draw = "Draw", minigame = "Mini-Game", festival = "Festival", pay = "Top-Up", rank = "Peringkat",
}

local byKey = nil
local function index()
    if not byKey then
        byKey = {}
        for i, e in ipairs(S.EVENTS) do
            e.order = i
            byKey[e.key] = e
        end
    end
    return byKey
end

function S.getEvent(key)
    return index()[tostring(key or "")]
end

function S.totalCycles()
    return math.ceil(#S.EVENTS / S.PER_CYCLE)
end

-- -----------------------------------------------------------------------------
-- Hash deterministik (sama dengan OfflineBotEngine, aman untuk LuaJIT)
-- -----------------------------------------------------------------------------
local MOD = 2147483647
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

local function db()
    return G_OfflineDB
end

local function dayStart(t)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec = 0, 0, 0
    return os.time(d)
end

-- -----------------------------------------------------------------------------
-- Waktu & siklus
-- -----------------------------------------------------------------------------
function S.getServerDay(sid)
    local d = db()
    if not d then
        return 1
    end
    local day = d:getServerDay(sid)
    return day > 0 and day or 1
end

-- awal hari ke-`day` server (jam server offline)
function S.dayStartTime(sid, day)
    local d = db()
    local open = d and d:getServerOpenTime(sid) or 0
    if open <= 0 then
        open = d and d:getServerTime(sid) or os.time()
    end
    return dayStart(open) + (math.max(day, 1) - 1) * S.DAY_SECONDS
end

function S.getCycle(sid)
    local day = S.getServerDay(sid)
    local cycleNo = math.floor((day - 1) / S.CYCLE_DAYS)
    local cycleIndex = cycleNo % S.totalCycles()
    local startTime = S.dayStartTime(sid, cycleNo * S.CYCLE_DAYS + 1)
    local endTime = startTime + S.CYCLE_DAYS * S.DAY_SECONDS - 1
    return cycleNo, cycleIndex, startTime, endTime, day
end

-- event terbatas milik siklus cycleIndex (tanpa DEV/forced)
function S.getCycleEvents(cycleIndex)
    local list = {}
    local n = #S.EVENTS
    for k = 0, S.PER_CYCLE - 1 do
        local e = S.EVENTS[(cycleIndex * S.PER_CYCLE + k) % n + 1]
        table.insert(list, e)
    end
    return list
end

local function forcedSet()
    local d = db()
    local f = d and d:getSetting("forced_events")
    if type(f) ~= "table" then
        return {}
    end
    return f
end

function S.forceEvent(key, on)
    local e = S.getEvent(key)
    local d = db()
    if not e or not d then
        return false
    end
    local f = forcedSet()
    local copy = {}
    for k, v in pairs(f) do
        copy[k] = v
    end
    copy[e.key] = (on ~= false) or nil
    d:setSetting("forced_events", copy)
    return true, e
end

function S.clearForced()
    local d = db()
    if d then
        d:setSetting("forced_events", {})
    end
end

local function decorate(e, startTime, endTime, source)
    local x = {}
    for k, v in pairs(e) do
        x[k] = v
    end
    x.start_time = startTime
    x.end_time = endTime
    x.award_time = endTime
    x.source = source
    return x
end

-- Semua event terbatas aktif di server (urutan katalog)
function S.getActiveEvents(sid)
    index()   -- memastikan e.order terisi
    local d = db()
    local cycleNo, cycleIndex, startTime, endTime = S.getCycle(sid)
    local active, seen = {}, {}
    local isDev = d and d:isDevServer(sid)
    if isDev then
        for _, e in ipairs(S.EVENTS) do
            seen[e.key] = true
            table.insert(active, decorate(e, startTime, endTime, "dev"))
        end
        return active, cycleNo
    end
    for _, e in ipairs(S.getCycleEvents(cycleIndex)) do
        if not seen[e.key] then
            seen[e.key] = true
            table.insert(active, decorate(e, startTime, endTime, "cycle"))
        end
    end
    for key in pairs(forcedSet()) do
        local e = S.getEvent(key)
        if e and not seen[e.key] then
            seen[e.key] = true
            table.insert(active, decorate(e, startTime, endTime, "forced"))
        end
    end
    table.sort(active, function(a, b) return a.order < b.order end)
    return active, cycleNo
end

function S.isActive(sid, key)
    for _, e in ipairs(S.getActiveEvents(sid)) do
        if e.key == key then
            return true, e
        end
    end
    return false
end

function S.getActiveByKind(sid, kind)
    local list = {}
    for _, e in ipairs(S.getActiveEvents(sid)) do
        if e.kind == kind then
            table.insert(list, e)
        end
    end
    return list
end

-- -----------------------------------------------------------------------------
-- Hero event (Limited Red / Gold) per siklus - deterministik per server
-- -----------------------------------------------------------------------------
local heroPoolCache = nil
local function heroPools()
    if heroPoolCache then
        return heroPoolCache
    end
    local gold, red = {}, {}
    local ok, GH = pcall(require, "app.offline.handlers.GachaHandler")
    if ok and GH and GH.pools then
        local okP, p = pcall(GH.pools)
        if okP and p then
            for _, id in ipairs(p.golden or {}) do table.insert(gold, id) end
            for _, id in ipairs(p.byColor and p.byColor[6] or {}) do table.insert(red, id) end
        end
    end
    table.sort(gold)
    table.sort(red)
    heroPoolCache = {gold = gold, red = red}
    return heroPoolCache
end
S._heroPools = heroPools

function S.resetCache()
    heroPoolCache = nil
end

local function heroColorOf(baseId)
    local ok, GH = pcall(require, "app.offline.handlers.GachaHandler")
    if ok and GH and GH.heroColor then
        local okC, c = pcall(GH.heroColor, baseId)
        if okC and c then
            return c
        end
    end
    return 0
end

-- hero spotlight untuk satu event pada siklus tertentu
function S.heroForEvent(sid, e, cycleNo)
    local pools = heroPools()
    local list = (e.hero == "gold") and pools.gold or pools.red
    if #list == 0 then
        list = pools.red
    end
    if #list == 0 then
        return nil
    end
    local h = mix(sid * 1009 + (cycleNo or 0) * 131 + (e.order or 1) * 17)
    return list[h % #list + 1]
end

function S.getEventHeroes(sid)
    local list = {}
    local active, cycleNo = S.getActiveEvents(sid)
    for _, e in ipairs(active) do
        if e.kind == "hero_gacha" then
            local id = S.heroForEvent(sid, e, cycleNo)
            if id then
                local color = heroColorOf(id)
                table.insert(list, {key = e.key, name = e.name, base_id = id, color = color,
                                    golden = e.hero == "gold", title = e.title, start_time = e.start_time,
                                    end_time = e.end_time, banner = e.banner})
            end
        end
    end
    return list, cycleNo
end

-- Event gacha banner utama (dipakai ActNezha*/GoldHero*): event hero_gacha pertama
function S.getMainBanner(sid)
    local heroes = S.getEventHeroes(sid)
    return heroes[1]
end

-- -----------------------------------------------------------------------------
-- DrawActiveInfo (S2C_GetCustomActivityInfo.drawActive)
-- -----------------------------------------------------------------------------
function S.getDrawActives(sid)
    local list, seen = {}, {}
    for _, e in ipairs(S.getActiveEvents(sid)) do
        local actId = e.draw
        if actId and not seen[actId] then
            seen[actId] = true
            table.insert(list, {act_id = actId, open_time = e.start_time, end_time = e.end_time,
                                drop_id = 0, use_free = 0, last_draw_time = 0})
        end
    end
    table.sort(list, function(a, b) return a.act_id < b.act_id end)
    return list
end

-- -----------------------------------------------------------------------------
-- Event pemain baru (mengikuti Server Day)
-- -----------------------------------------------------------------------------
S.NEW_PLAYER = {
    {key = "DAY7_CARNIVAL",   name = "7-Day Carnival",        from = 1, to = 7, reward_to = 8},
    {key = "LOGIN_14",        name = "14-Day Login",          from = 1, to = 14, reward_to = 14},
    {key = "OPEN_SERVER_RANK", name = "Open Server Rank",     from = 1, to = 7, reward_to = 8},
    {key = "OPEN_ACT_DAILYPAY", name = "Daily Pack Pembukaan", from = 1, to = 14, reward_to = 14},
    {key = "LEVEL_GIFT",      name = "Level Gift",            from = 1, to = 0},
    {key = "MONTH_SIGN",      name = "Monthly Sign-in",       from = 1, to = 0},
    {key = "FIRST_RECHARGE",  name = "First Recharge",        from = 1, to = 0},
    {key = "ACCUMULATE_PAY",  name = "Accumulate Pay",        from = 1, to = 0},
    {key = "GROWTH_FUND",     name = "Growth Fund",           from = 1, to = 0},
}

function S.getNewPlayerStatus(sid)
    local day = S.getServerDay(sid)
    local list = {}
    for _, e in ipairs(S.NEW_PLAYER) do
        local open = day >= e.from and (e.to == 0 or day <= e.to)
        local claim = day >= e.from and (e.to == 0 or day <= (e.reward_to or e.to))
        table.insert(list, {key = e.key, name = e.name, open = open, claim = claim,
                            from = e.from, to = e.to, reward_to = e.reward_to or e.to})
    end
    return list, day
end

function S.isNewPlayerOpen(sid, key)
    for _, e in ipairs(S.getNewPlayerStatus(sid)) do
        if e.key == key then
            return e.open, e.claim
        end
    end
    return false, false
end

-- -----------------------------------------------------------------------------
-- Ringkasan
-- -----------------------------------------------------------------------------
function S.describe(sid)
    local cycleNo, cycleIndex, startTime, endTime, day = S.getCycle(sid)
    local parts = {}
    for _, e in ipairs(S.getActiveEvents(sid)) do
        table.insert(parts, e.name)
    end
    return string.format("Server Day %d | Siklus #%d (rotasi %d/%d, %s - %s): %s", day, cycleNo + 1,
        cycleIndex + 1, S.totalCycles(), os.date("%d/%m", startTime), os.date("%d/%m", endTime),
        table.concat(parts, ", "))
end

return S
