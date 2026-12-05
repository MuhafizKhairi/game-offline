-- =============================================================================
-- OfflineProgressSync.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- PLAN FIX 19 : Unified Real-Time Progress Hub
--
-- Satu pintu sinkronisasi real-time untuk keempat sistem progres sekaligus:
--   1. AimGuide (Misi Panduan pojok kiri bawah)  -> ID_S2C_NotifyMissionInfo (30414)
--   2. Bantuan Erlang (NewbieRedHero)            -> ID_S2C_NotifyNewbieRedHeroInfo (41288)
--   3. Event 7 Hari (SevenDays / Day7Activity)   -> ID_S2C_UpdateSevenDaysInfo (30184)
--   4. Prestasi (AchievementData)                -> ID_S2C_UpdateAchievementInfo (30954)
--
-- Delta cache disimpan di weak-table in-memory (TIDAK ikut ke save JSON) sehingga:
--   - 0 spam paket saat nilai tidak berubah
--   - 100% real-time begitu aksi selesai tanpa perlu relog
-- =============================================================================

local M = {}

local rtCache = setmetatable({}, {__mode = "k"})
local syncing = setmetatable({}, {__mode = "k"})

local function safeRequire(name)
    local ok, mod = pcall(require, name)
    return ok and mod or nil
end

local function serverDay(acc)
    if G_OfflineDB and G_OfflineDB.getServerDay and acc and acc.server_id then
        local d = G_OfflineDB:getServerDay(acc.server_id)
        if d and d > 0 then return d end
    end
    return 1
end

local function getCache(acc)
    local c = rtCache[acc]
    if not c then
        c = {
            aim = nil,        -- {mission_id, award_state, value}
            newbie = {},      -- [task_id] = "progress:award_state", _stage = cur_stage
            day7 = {},        -- [task_type] = task_value
            ach = {},         -- [require_type] = value
            open_rank = {},   -- [1..4] = score (PLAN FIX 26: OpenRank & ComplexRank real-time)
            lb = {},          -- [rank_type] = value1 (Story/Elite/Tower)
        }
        rtCache[acc] = c
    end
    return c
end

function M.reset(acc)
    if acc then
        rtCache[acc] = nil
        syncing[acc] = nil
    end
end

-- =============================================================================
-- Helper Counter Ringan untuk AimGuide (`acc.modules.aim_stats`)
-- =============================================================================
local function aimStats(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.aim_stats
    if type(st) ~= "table" then
        st = {day = 0, daily = {}, sweep_items = {}}
        acc.modules.aim_stats = st
    end
    st.daily = type(st.daily) == "table" and st.daily or {}
    st.sweep_items = type(st.sweep_items) == "table" and st.sweep_items or {}
    local d = serverDay(acc)
    if st.day ~= d then
        st.day = d
        st.daily = {}
        st.sweep_items = {}
    end
    return st
end

function M.bumpAimStat(acc, key, delta, isDaily)
    if not acc or not key then return end
    local add = math.floor(tonumber(delta) or 1)
    if add <= 0 then return end
    local st = aimStats(acc)
    if isDaily then
        st.daily[key] = (tonumber(st.daily[key]) or 0) + add
    else
        st[key] = (tonumber(st[key]) or 0) + add
    end
end

function M.getAimStat(acc, key, isDaily)
    if not acc or not key then return 0 end
    local st = aimStats(acc)
    if isDaily then
        return tonumber(st.daily[key]) or 0
    end
    return tonumber(st[key]) or 0
end

function M.bumpSweepItem(acc, itemId, delta)
    if not acc then return end
    local iid = math.floor(tonumber(itemId) or 0)
    local add = math.floor(tonumber(delta) or 0)
    if iid <= 0 or add <= 0 then return end
    local st = aimStats(acc)
    local k = tostring(iid)
    st.sweep_items[k] = (tonumber(st.sweep_items[k]) or 0) + add
end

function M.getSweepItem(acc, itemId)
    if not acc then return 0 end
    local iid = math.floor(tonumber(itemId) or 0)
    if iid <= 0 then return 0 end
    local st = aimStats(acc)
    return tonumber(st.sweep_items[tostring(iid)]) or 0
end

-- =============================================================================
-- Peta Domain -> Sistem & Tipe Kondisi
-- =============================================================================
local NEWBIE_DOMAINS = {
    all = true, stage = true, level = true, hero = true, formation = true, tower = true,
}

local DAY7_BY_DOMAIN = {
    level            = {100101},
    power            = {100102},
    stage            = {20202, 20301},
    hero             = {30203, 30301, 30302, 30303},
    formation        = {30203, 30301, 30302, 30303, 40101, 40104, 40105, 40107, 40108, 40301, 40501, 40502, 40503, 40504, 40510},
    equip            = {40101, 40104, 40105, 40107, 40108},
    gacha            = {70201},
    arena            = {60402},
    tower            = {60102},
    artifact_explore = {60801},
    artifact_soul    = {40201, 40202, 40210},
    magic            = {30601},
    keepsake         = {40501, 40502, 40503, 40504, 40510},
    instrument       = {40301, 40302, 40304},
    favor            = {80201, 80204},
    horse            = {60702},
    auction          = {50301},
    territory        = {60503, 60504},
    crusade          = {61001},
    multi_dungeon    = {60901},
    gem_maze         = {61703},
    recharge         = {70102},
}

local ACH_BY_DOMAIN = {
    level            = {100101},
    power            = {100102},
    officer          = {100103},
    stage            = {20101, 20202, 20301, 20401},
    hero             = {30101, 30102, 30103, 30104, 30105, 30106, 30107, 30203, 30302, 30804, 90102},
    formation        = {100201, 30203, 30302, 30804, 40101, 40102, 40104, 40107, 40301, 40401, 40503, 40505, 40507, 40508},
    equip            = {40101, 40102, 40104, 40107},
    gacha            = {70202, 30101, 30102, 30103, 30104, 30105, 30106, 30107},
    arena            = {60402},
    tower            = {60102},
    daily_dungeon    = {60201},
    artifact_explore = {60802},
    artifact_soul    = {40203, 40204, 40206, 40207, 40208, 40209, 40704},
    daily_task       = {10202, 10203, 10205, 10302},
    guild            = {50101, 50102, 50201, 50206, 50207, 50221, 50301, 61601, 61801},
    res_spend        = {10101, 10102},
    shop_res         = {10101, 10102},
    favor            = {80202, 80203, 80204},
    territory        = {60302, 60303, 60304, 60504},
    keepsake         = {40503, 40505, 40507, 40508},
    instrument       = {40301},
    boss             = {50201, 61601},
    horse            = {60701},
    auction          = {50301},
    collection       = {90102, 30101, 30102, 30103, 30104, 30105, 30106, 30107},
    crusade          = {61003},
    multi_dungeon    = {60901, 60904},
    gem_maze         = {61701},
    einherjar        = {160101},
    home             = {10202},
    sweep            = {10101, 20202, 20301},
}

-- Peta daily_task condition -> domain untuk DailyEventHandler.notifyProgress
M.DAILY_COND_DOMAINS = {
    [10202] = {"daily_task"},
    [10203] = {"daily_task"},
    [10205] = {"daily_task"},
    [20204] = {"stage", "daily_task"},
    [20303] = {"stage", "daily_task"},
    [30201] = {"hero"},
    [30301] = {"hero"},
    [40103] = {"equip"},
    [40106] = {"equip"},
    [40201] = {"artifact_soul"},
    [50103] = {"guild"},
    [50201] = {"guild", "boss"},
    [50206] = {"guild"},
    [50207] = {"guild"},
    [50221] = {"guild"},
    [50301] = {"guild", "auction"},
    [60101] = {"tower"},
    [60201] = {"daily_dungeon"},
    [60301] = {"territory"},
    [60401] = {"arena"},
    [60504] = {"territory"},
    [60701] = {"horse"},
    [60801] = {"artifact_explore"},
    [60901] = {"multi_dungeon"},
    [61003] = {"crusade"},
    [61601] = {"boss"},
    [61801] = {"guild"},
    [70201] = {"gacha"},
    [70301] = {"shop_res"},
    [70302] = {"shop_res"},
    [80101] = {"home"},
    [80102] = {"home"},
}

local function normalizeDomains(domains)
    local set = {}
    if type(domains) == "string" then
        set[domains] = true
    elseif type(domains) == "table" then
        for _, d in ipairs(domains) do
            if type(d) == "string" then
                set[d] = true
            end
        end
    else
        set.all = true
    end
    return set
end

local function collectTypes(domainSet, map)
    local seen, list = {}, {}
    local function addList(arr)
        for _, t in ipairs(arr or {}) do
            if not seen[t] then
                seen[t] = true
                table.insert(list, t)
            end
        end
    end
    if domainSet.all then
        for _, arr in pairs(map) do
            addList(arr)
        end
    else
        for d in pairs(domainSet) do
            addList(map[d])
        end
    end
    table.sort(list)
    return list
end

-- Seed delta cache sesaat setelah C2S_Flush mengirim seluruh snapshot awal
function M.seedFromInitial(acc)
    if not acc then return end
    M.reset(acc)
    local c = getCache(acc)

    -- 1. AimGuide snapshot
    if acc.role and acc.role.is_new_guide == true then
        local ag = acc.modules and acc.modules.aim_guide
        if type(ag) == "table" and tonumber(ag.mission_id) then
            c.aim = {
                mission_id = tonumber(ag.mission_id) or 0,
                award_state = tonumber(ag.award_state) or 0,
                value = tonumber(ag.value) or 0,
            }
        end
    end

    -- 2. NewbieRedHero snapshot
    local Act = safeRequire("app.offline.handlers.ActivityAndMiniGameHandler")
    if Act and Act.buildNewbieData then
        local okN, nd = pcall(Act.buildNewbieData, acc)
        if okN and type(nd) == "table" then
            c.newbie._stage = tonumber(nd.cur_stage) or 1
            for _, t in ipairs(nd.tasks or {}) do
                c.newbie[t.task_id] = tostring(t.progress or 0) .. ":" .. tostring(t.award_state or 0)
            end
        end
    end

    -- 3. Day7 snapshot
    if Act and Act.day7TaskValue then
        local d7Types = collectTypes({all = true}, DAY7_BY_DOMAIN)
        for _, tt in ipairs(d7Types) do
            local okV, v = pcall(Act.day7TaskValue, acc, tt)
            if okV and type(v) == "number" then
                c.day7[tt] = math.max(math.floor(v), 0)
            end
        end
    end

    -- 4. Achievement snapshot
    local DE = safeRequire("app.offline.handlers.DailyEventHandler")
    if DE and DE.evalAchievementValue then
        local achTypes = collectTypes({all = true}, ACH_BY_DOMAIN)
        for _, rt in ipairs(achTypes) do
            local okV, v = pcall(DE.evalAchievementValue, acc, rt)
            if okV and type(v) == "number" then
                c.ach[rt] = math.max(math.floor(v), 0)
            end
        end
    end

    -- 5. PLAN FIX 26 (7F): OpenRank & Stage/Tower Leaderboard snapshot
    if Act and Act.openRankScore then
        for openType = 1, 4 do
            local okV, v = pcall(Act.openRankScore, acc, openType)
            if okV and type(v) == "number" then
                c.open_rank[openType] = math.max(math.floor(v), 0)
            end
        end
    end
    local Eng = safeRequire("app.offline.OfflineBotEngine")
    if Eng and Eng.getUserValue then
        for _, rt in ipairs({4, 10, 26}) do
            local okV, v1 = pcall(Eng.getUserValue, acc, rt)
            if okV and type(v1) == "number" then
                c.lb[rt] = math.max(math.floor(v1), 0)
            end
        end
    end
end

-- Update cache AimGuide dari luar (misal saat C2S_GetTargetMissionReward memajukan misi)
function M.recordAimPush(acc, payload)
    if not acc or type(payload) ~= "table" then return end
    local c = getCache(acc)
    c.aim = {
        mission_id = tonumber(payload.mission_id) or 0,
        award_state = tonumber(payload.award_state) or 0,
        value = tonumber(payload.value) or 0,
    }
end

function M.hasAimChanged(acc, payload)
    if not acc or type(payload) ~= "table" then return true end
    local c = getCache(acc)
    local prev = c.aim
    if not prev then return true end
    return prev.mission_id ~= (tonumber(payload.mission_id) or 0)
        or prev.award_state ~= (tonumber(payload.award_state) or 0)
        or prev.value ~= (tonumber(payload.value) or 0)
end

-- =============================================================================
-- Sinkronisasi Real-Time Terpadu
-- =============================================================================
function M.sync(r, acc, domains)
    if not r or not acc or syncing[acc] then
        return
    end
    syncing[acc] = true
    local okErr, err = pcall(function()
        local domainSet = normalizeDomains(domains)
        local c = getCache(acc)

        -- 1. AimGuide (Misi Panduan pojok kiri bawah)
        if acc.role and acc.role.is_new_guide == true then
            local LH = safeRequire("app.offline.handlers.LoginHandler")
            if LH and LH.syncAimGuide then
                LH.syncAimGuide(r, acc, true, false)
            end
        end

        -- 2. Bantuan Erlang (NewbieRedHero)
        local wantNewbie = false
        for d in pairs(domainSet) do
            if NEWBIE_DOMAINS[d] then
                wantNewbie = true
                break
            end
        end
        local Act = safeRequire("app.offline.handlers.ActivityAndMiniGameHandler")
        if wantNewbie and Act and Act.syncNewbieRedHero then
            Act.syncNewbieRedHero(r, acc, c.newbie)
        end

        -- 3. Event 7 Hari (SevenDays)
        local d7Types = collectTypes(domainSet, DAY7_BY_DOMAIN)
        if #d7Types > 0 and Act and Act.syncDay7Types then
            Act.syncDay7Types(r, acc, d7Types, c.day7)
        end

        -- 4. Prestasi (Achievement)
        local achTypes = collectTypes(domainSet, ACH_BY_DOMAIN)
        local DE = safeRequire("app.offline.handlers.DailyEventHandler")
        if #achTypes > 0 and DE and DE.syncAchievementTypes then
            DE.syncAchievementTypes(r, acc, achTypes, c.ach)
        end

        -- 5. PLAN FIX 26 (7F): Sinkronisasi real-time OpenRank & Leaderboard (Level, CP, Hero, Equip, Stage, Tower)
        if Act and Act.syncOpenRank and (domainSet.all or domainSet.level or domainSet.power
                or domainSet.hero or domainSet.formation or domainSet.equip or domainSet.gacha) then
            Act.syncOpenRank(r, acc, c.open_rank, domainSet)
        end
        if domainSet.all or domainSet.stage or domainSet.tower then
            local Eng = safeRequire("app.offline.OfflineBotEngine")
            local RH = safeRequire("app.offline.handlers.RankHandler")
            if Eng and Eng.getUserValue and RH and RH.pushRankUpdate then
                local checkLb = {}
                if domainSet.all or domainSet.stage then
                    table.insert(checkLb, 10)
                    table.insert(checkLb, 26)
                end
                if domainSet.all or domainSet.tower then
                    table.insert(checkLb, 4)
                end
                local changedLb = {}
                for _, rt in ipairs(checkLb) do
                    local okV, v1 = pcall(Eng.getUserValue, acc, rt)
                    local val = (okV and type(v1) == "number") and math.max(math.floor(v1), 0) or 0
                    if c.lb[rt] ~= val then
                        c.lb[rt] = val
                        table.insert(changedLb, rt)
                    end
                end
                if #changedLb > 0 then
                    RH.pushRankUpdate(r, acc, changedLb)
                end
            end
        end
    end)
    syncing[acc] = nil
    if not okErr then
        print("[OfflineProgressSync] ERROR: " .. tostring(err))
    end
end

return M
