-- =============================================================================
-- OfflineEndgameSeeder.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- Dedicated Endgame Test Server Seeder KHUSUS untuk:
--   * TEST-32 [Endgame Normal]  (sid = 32, Normal ruleset, Day 181, Lv.155 Max)
--   * TEST-33 [Endgame Fantasy] (sid = 33, Fantasy/Prestise ruleset, Day 181, Lv.155 Max)
--
-- ATURAN MUTLAK ISOLASI (PLAN FIX 15):
--   Seluruh fungsi seeding, unlock instan, backdate 180 hari, guild_meta.pioneered,
--   mata uang 99 juta, & modul endgame HANYA berjalan bila db:isTestEndgameServer(sid)
--   bernilai true (sid == 32 atau sid == 33). SEA-1..30 & DEV-31 DILARANG tersentuh!
-- =============================================================================

local M = {}

M.SEEDER_VER         = 4     -- Naikkan bila struktur seed berubah untuk auto-migrasi save TEST-32/33
M.ENDGAME_DAY_OFFSET = 180   -- open_time = os.time() - 180 hari (day_offset = 0!) -> Server Day 181
M.MAX_ROLE_LEVEL     = 155
M.MAX_OFFICER_LEVEL  = 14
M.EQUIP_SET_IDS      = {705, 706, 707, 708} -- Set Equipment Emas terbaik (slot 1..4)
M.TOP_FORMATION_PREF = {7101, 7102, 7103, 7110, 1603, 2603, 3603, 4603}

-- Daftar item usang / deprecated di item.lua ("作废" / "废弃" / "Invalid")
M.DEPRECATED_ITEM_IDS = {
    [6] = true,
    [9] = true,
    [97] = true,
    [136] = true,
    [140] = true,
    [2011] = true,
    [3998] = true,
    [3999] = true,
    [4000] = true,
    [6001] = true,
    [11055] = true,
}

local function log(fmt, ...)
    print("[OfflineEndgameSeeder] " .. string.format(fmt, ...))
end

local function safeRequire(name)
    local ok, mod = pcall(require, name)
    if ok then
        return mod
    end
    return nil
end

local function cfgModule(name)
    return safeRequire("app.config." .. name)
end

local function field(row, key, default)
    if not row then return default end
    local ok, v = pcall(function() return row[key] end)
    if ok and v ~= nil then return v end
    return default
end

local function num(row, key, default)
    return tonumber(field(row, key, default or 0)) or (default or 0)
end

local function str(row, key)
    local v = field(row, key, "")
    return type(v) == "string" and v or ""
end

local function hasDeprecatedMarker(text)
    if type(text) ~= "string" or text == "" then
        return false
    end
    if string.find(text, "作废", 1, true) or string.find(text, "废弃", 1, true) then
        return true
    end
    local low = string.lower(text)
    if string.find(low, "invalid", 1, true) then
        return true
    end
    return false
end

function M.isDeprecatedItem(row, itemId)
    local id = tonumber(itemId) or num(row, "id", 0)
    if id <= 0 or M.DEPRECATED_ITEM_IDS[id] then
        return true
    end
    if not row then
        return false
    end
    if hasDeprecatedMarker(str(row, "name"))
        or hasDeprecatedMarker(str(row, "description"))
        or hasDeprecatedMarker(str(row, "description_short")) then
        return true
    end
    local itype = num(row, "item_type", -1)
    if itype < 0 then
        return true
    end
    return false
end

local function detectMaxRoleLevel()
    local roleCfg = cfgModule("role")
    if not roleCfg or not roleCfg.length then
        return M.MAX_ROLE_LEVEL
    end
    local maxLv = 100
    for i = 1, roleCfg.length() do
        local row = roleCfg.indexOf(i)
        local lv = num(row, "level", 0)
        local exp = num(row, "exp", 0)
        if lv > maxLv and exp > 0 then
            maxLv = lv
        end
    end
    return maxLv
end

local function detectMaxOfficerLevel()
    local cfg = cfgModule("official_rank")
    if not cfg or not cfg.length then
        return M.MAX_OFFICER_LEVEL
    end
    local maxLv = 0
    for i = 1, cfg.length() do
        local row = cfg.indexOf(i)
        local id = num(row, "id", 0)
        if id > maxLv then
            maxLv = id
        end
    end
    return maxLv > 0 and maxLv or M.MAX_OFFICER_LEVEL
end

local function seedCurrenciesAndItems(acc, Inv, realNow)
    acc.currencies = acc.currencies or {}
    acc.currencies["1"] = 99999999   -- Jade (RES_DIANQUAN)
    acc.currencies["2"] = 99999999   -- Ingot (RES_DIAMOND)
    acc.currencies["3"] = 999999999  -- Silver / Gold (RES_GOLD)
    acc.currencies["36"] = 99999999  -- Voucher / Jade Berbayar (DataConst.RES_VOUCHERS)
    acc.currencies["38"] = 9999999   -- Hongmeng Yuan / Harmoni (DataConst.RES_HONGMENG)

    -- Isi seluruh currency sah dari resource_info (selain recover 4/5, exp 6/7, & deprecated 8)
    local resCfg = cfgModule("resource_info")
    if resCfg and resCfg.length then
        for i = 1, resCfg.length() do
            local row = resCfg.indexOf(i)
            local rid = num(row, "id", 0)
            local rname = str(row, "name")
            if rid >= 6 and rid ~= 6 and rid ~= 7 and rid ~= 8 and rid <= 200 and not hasDeprecatedMarker(rname) then
                local cur = tonumber(acc.currencies[tostring(rid)]) or 0
                local target = (rid == 36) and 99999999 or 9999999
                if cur < target then
                    acc.currencies[tostring(rid)] = target
                end
            end
        end
    end

    local now = realNow or os.time()
    acc.recovers = acc.recovers or {}
    acc.recovers["4"] = {num = 9999, time = now}
    acc.recovers["5"] = {num = 9999, time = now}

    acc.voucher_balance = 999999
    acc.voucher_total_earned = 999999
    acc.freepay_on = true

    -- Isi tas dengan item sah (tanpa item deprecated seperti ID 6 "Invalid")
    acc.modules = acc.modules or {}
    acc.modules.items = acc.modules.items or {}
    local items = acc.modules.items
    local itemCfg = cfgModule("item")

    -- Bersihkan item deprecated yang mungkin tertinggal di save TEST-32/33 lama
    for k in pairs(items) do
        local iid = tonumber(k) or 0
        local row = (itemCfg and itemCfg.get) and (select(2, pcall(itemCfg.get, iid))) or nil
        if M.isDeprecatedItem(row, iid) then
            items[k] = nil
        end
    end

    local stockItems = {
        [1] = 999, [2] = 999,       -- Stamina & Vigor pills
        [7] = 9999,                 -- Thousand Jade / Gold Recruit token
        [7002] = 99,                -- Giok Master (掌门玉牌 — buat Sekte)
        [7006] = 9999,              -- Lonceng Harmoni (Hongmeng Special Draw)
        [11] = 9999, [12] = 9999, [13] = 9999, [14] = 99999, -- Refine & upgrade stones
        [15] = 9999, [16] = 9999, [17] = 9999, [18] = 9999,
        [21] = 9999, [22] = 9999, [23] = 9999, [28] = 9999,
        [96] = 9999, [112] = 999, [115] = 999, [121] = 99999,
        [131] = 99999, [171] = 9999, [410] = 999,
        [2004] = 99, [2009] = 99, [2010] = 99, [8000] = 999, [9001] = 999,
    }
    for itemId, cnt in pairs(stockItems) do
        local okG, row = pcall(function() return itemCfg and itemCfg.get and itemCfg.get(itemId) or nil end)
        if (not itemCfg or (okG and row ~= nil)) and not M.isDeprecatedItem(row, itemId) then
            items[tostring(itemId)] = math.max(tonumber(items[tostring(itemId)]) or 0, cnt)
        end
    end
    -- Tambah juga seluruh buku EXP hero sah (item_type == 4 / 5, bebas item deprecated)
    if itemCfg and itemCfg.length then
        for i = 1, itemCfg.length() do
            local row = itemCfg.indexOf(i)
            local id = num(row, "id", 0)
            local itype = num(row, "item_type", 0)
            if id > 0 and (itype == 4 or itype == 5) and id <= 500 and not M.isDeprecatedItem(row, id) then
                items[tostring(id)] = math.max(tonumber(items[tostring(id)]) or 0, 9999)
            end
        end
    end
end

local function safeAwakenLevel(row)
    local awakenOpen = num(row, "awaken_open", 0)
    local awakenMax  = num(row, "awaken_max", 0)
    if awakenOpen > 0 and awakenMax > 0 then
        return awakenMax
    end
    return 0
end

local function safeRankLevel(row, target)
    local rankMax = num(row, "rank_max", 0)
    if rankMax > 0 then
        return math.min(target or rankMax, rankMax)
    end
    return target or 0
end

local function safeStarLevel(row, target)
    local starMax = num(row, "star_limit", 0)
    if starMax > 0 then
        return math.min(target or starMax, starMax)
    end
    return 0
end

local function seedAllHeroesAndFormation(acc, maxLv, Inv, HT)
    acc.modules = acc.modules or {}
    local heroes = acc.modules.heroes
    if type(heroes) ~= "table" or type(heroes.list) ~= "table" then
        heroes = {next_index = 1, list = {}}
        acc.modules.heroes = heroes
    end
    acc.modules.fragments = acc.modules.fragments or {}
    local frags = acc.modules.fragments

    local ownedByBase = {}
    local mainHero = nil
    for _, h in pairs(heroes.list) do
        if h.is_main then
            mainHero = h
        end
        if tonumber(h.base_id) then
            ownedByBase[tonumber(h.base_id)] = h
        end
    end

    local heroCfg = cfgModule("hero")
    if not mainHero then
        local hid = acc.uid * 100 + (tonumber(heroes.next_index) or 1)
        heroes.next_index = (tonumber(heroes.next_index) or 1) + 1
        local mBase = acc.role.base_id or 7001
        local mRow = heroCfg and heroCfg.get and heroCfg.get(mBase) or nil
        mainHero = {
            id = hid,
            base_id = mBase,
            level = maxLv,
            exp = 0,
            rank_lv = safeRankLevel(mRow, num(mRow, "rank_max", 15)),
            star_level = safeStarLevel(mRow, num(mRow, "star_limit", 5)),
            awaken_level = safeAwakenLevel(mRow),
            normal_skill_lv = 5,
            anger_skill_lv = 5,
            instrument_lv = 5,
            is_main = true,
        }
        heroes.list[tostring(hid)] = mainHero
        ownedByBase[mainHero.base_id] = mainHero
    end

    local highTierCands = {}
    if heroCfg and heroCfg.length then
        for i = 1, heroCfg.length() do
            local row = heroCfg.indexOf(i)
            local htype = num(row, "type", 0)
            local color = num(row, "color", 0)
            local bid = num(row, "id", 0)
            if htype == 2 and color >= 3 and bid > 0 then
                local h = ownedByBase[bid]
                local rankMax = num(row, "rank_max", 12)
                local starMax = num(row, "star_limit", 5)
                local awakenLv = (color >= 6) and safeAwakenLevel(row) or 0
                if not h then
                    local hid = acc.uid * 100 + (tonumber(heroes.next_index) or 1)
                    while heroes.list[tostring(hid)] do
                        heroes.next_index = (tonumber(heroes.next_index) or 1) + 1
                        hid = acc.uid * 100 + heroes.next_index
                    end
                    heroes.next_index = (tonumber(heroes.next_index) or 1) + 1
                    h = {
                        id = hid,
                        base_id = bid,
                        level = (color >= 6) and maxLv or math.min(maxLv, 100),
                        exp = 0,
                        rank_lv = (color >= 6) and safeRankLevel(row, rankMax) or safeRankLevel(row, math.min(rankMax, 10)),
                        star_level = (color >= 6) and safeStarLevel(row, starMax) or safeStarLevel(row, math.min(starMax, 3)),
                        awaken_level = awakenLv,
                        normal_skill_lv = (color >= 6) and 5 or 2,
                        anger_skill_lv = (color >= 6) and 5 or 2,
                        instrument_lv = (color >= 6) and 5 or 1,
                        is_main = false,
                    }
                    heroes.list[tostring(hid)] = h
                    ownedByBase[bid] = h
                else
                    -- Migrasi save lama: sanitasi awaken_level & rank_lv terhadap hero.lua
                    h.awaken_level = (color >= 6) and safeAwakenLevel(row) or math.min(tonumber(h.awaken_level) or 0, safeAwakenLevel(row))
                    h.rank_lv = safeRankLevel(row, tonumber(h.rank_lv) or 0)
                    h.star_level = safeStarLevel(row, tonumber(h.star_level) or 0)
                end
                if color >= 6 then
                    table.insert(highTierCands, {bid = bid, color = color, h = h})
                end
                -- Stok fragmen jenderal Oranye/Merah/Emas untuk uji upgrade
                local fid = num(row, "fragment_id", 0)
                if fid > 0 and color >= 5 then
                    frags[tostring(fid)] = math.max(tonumber(frags[tostring(fid)]) or 0, 500)
                end
            end
        end
    end

    -- Pilih 6 hero formasi utama: MC + 5 jenderal Emas/Merah terbaik
    local teamIds = {mainHero.id}
    local used = {[mainHero.base_id] = true}
    for _, prefBid in ipairs(M.TOP_FORMATION_PREF) do
        if #teamIds >= 6 then break end
        local h = ownedByBase[prefBid]
        if h and not used[prefBid] then
            used[prefBid] = true
            table.insert(teamIds, h.id)
        end
    end
    table.sort(highTierCands, function(a, b)
        if a.color ~= b.color then return a.color > b.color end
        return a.bid < b.bid
    end)
    for _, c in ipairs(highTierCands) do
        if #teamIds >= 6 then break end
        if not used[c.bid] then
            used[c.bid] = true
            table.insert(teamIds, c.h.id)
        end
    end
    while #teamIds < 6 do
        table.insert(teamIds, 0)
    end

    -- Pastikan 6 hero di formasi & seluruh hero memiliki EXP kumulatif sah & batas config sah
    local teamSet = {}
    for _, hid in ipairs(teamIds) do
        if hid > 0 then teamSet[hid] = true end
    end
    for _, h in pairs(heroes.list) do
        local row = heroCfg and heroCfg.get and heroCfg.get(h.base_id) or nil
        if h.is_main or teamSet[h.id] then
            h.level = maxLv
            h.rank_lv = safeRankLevel(row, num(row, "rank_max", 15))
            h.star_level = safeStarLevel(row, num(row, "star_limit", 5))
            h.awaken_level = safeAwakenLevel(row)
            h.normal_skill_lv = 5
            h.anger_skill_lv = 5
            h.instrument_lv = 5
        else
            h.awaken_level = math.min(tonumber(h.awaken_level) or 0, safeAwakenLevel(row))
            h.rank_lv = safeRankLevel(row, tonumber(h.rank_lv) or 0)
        end
        if HT and HT.normalizeHeroExp then
            HT.normalizeHeroExp(h)
        end
    end

    local embattle = {}
    local order = {2, 1, 3, 4, 5, 6}
    for i = 1, 6 do
        embattle[i] = (teamIds[i] > 0) and order[i] or 0
    end
    acc.modules.formation = {
        hero_ids = teamIds,
        embattle = embattle,
    }

    -- Equipment Emas Lv.300 Refine 50 terpasang penuh untuk 6 slot formasi
    local eqCfg = cfgModule("equipment")
    local setIds = {}
    for slot = 1, 4 do
        local eid = M.EQUIP_SET_IDS[slot]
        if eqCfg and eqCfg.get and not eqCfg.get(eid) then
            local bestId, bestCol = 100 + slot, 0
            for i = 1, eqCfg.length() do
                local r = eqCfg.indexOf(i)
                if num(r, "type", 0) == slot and num(r, "color", 0) >= bestCol then
                    bestCol = num(r, "color", 0)
                    bestId = num(r, "id", bestId)
                end
            end
            eid = bestId
        end
        setIds[slot] = eid
    end

    acc.modules.equipments = {next_index = 1, list = {}}
    acc.modules.equip_slots = {}
    local eqLv = math.min(maxLv * 2, 300)
    for pos = 1, 6 do
        if teamIds[pos] > 0 then
            acc.modules.equip_slots[tostring(pos)] = {}
            for slot = 1, 4 do
                local e = Inv.createEquipment(acc, setIds[slot], nil)
                e.level = eqLv
                -- PLAN FIX 17 (QA-B06): equipment_refine.lua & equipment_master.lua max r_level = 38
                e.r_level = 38
                e.star = 5
                e.rank = 5
                e.imprint = {imprints = {}, temp_imprint = {}}
                acc.modules.equip_slots[tostring(pos)][tostring(slot)] = e.id
            end
        end
    end

    local totalHeroes = 0
    for _ in pairs(heroes.list) do
        totalHeroes = totalHeroes + 1
    end
    return totalHeroes
end

local function seedAllStagesAndPvE(acc, dayNum)
    acc.modules = acc.modules or {}
    local stages = {}
    local chapters = {}
    local exploreChapters = {}
    acc.modules.stages = stages
    acc.modules.chapters = chapters
    acc.modules.explore_chapters = exploreChapters

    -- 1. Main Story & Branch Chapters + Stages (100% 3-star clear)
    local chCfg = cfgModule("story_chapter")
    local stCfg = cfgModule("story_stage")
    local maxPointByCh = {}
    local storyStars, maxStoryChapter = 0, 1
    if stCfg and stCfg.length then
        for i = 1, stCfg.length() do
            local s = stCfg.indexOf(i)
            local sid = num(s, "id", 0)
            local cid = num(s, "chapter_id", 0)
            local pt = num(s, "owner_point", 0)
            if sid > 0 then
                stages[tostring(sid)] = {
                    star = 3,
                    count = 1,
                    day = dayNum,
                    finished = true,
                    box = true,
                    reset = 0,
                }
                storyStars = storyStars + 3
                if cid > 0 and cid < 1000 and cid > maxStoryChapter then
                    maxStoryChapter = cid
                end
                if cid > 0 and pt > (maxPointByCh[cid] or 0) then
                    maxPointByCh[cid] = pt
                end
            end
        end
    end
    if chCfg and chCfg.length then
        for i = 1, chCfg.length() do
            local c = chCfg.indexOf(i)
            local cid = num(c, "id", 0)
            if cid > 0 then
                chapters[tostring(cid)] = {
                    entered = true,
                    story_point = math.max(maxPointByCh[cid] or 0, 13),
                    boxes = {["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true},
                }
                exploreChapters[tostring(cid)] = true
            end
        end
    end

    -- 1b. Tandai semua hadiah all_orange_hero selesai (hilangkan banner 3-3 Lishan Yuanjun di Main City)
    local ohMap = {}
    for _, cfgName in ipairs({"all_orange_hero", "all_orange_hero_new"}) do
        local ohCfg = cfgModule(cfgName)
        if ohCfg and ohCfg.length then
            for i = 1, ohCfg.length() do
                local row = ohCfg.indexOf(i)
                local oid = num(row, "id", 0)
                if oid > 0 then
                    ohMap[tostring(oid)] = true
                end
            end
        end
    end
    acc.modules.orange_hero = ohMap

    -- 2. Elite Dungeons (story_stage_difficult, 100% 3-star clear)
    local diffCfg = cfgModule("story_stage_difficult")
    local eliteStars, maxEliteChapter = 0, 1
    if diffCfg and diffCfg.length then
        for i = 1, diffCfg.length() do
            local s = diffCfg.indexOf(i)
            local sid = num(s, "id", 0)
            local cid = num(s, "chapter_id", 0)
            if sid > 0 then
                stages[tostring(sid)] = {
                    star = 3,
                    star_bits = 7,
                    count = 1,
                    day = dayNum,
                    finished = true,
                    box = true,
                    reset = 0,
                }
                eliteStars = eliteStars + 3
                if cid > maxEliteChapter then
                    maxEliteChapter = cid
                end
            end
        end
    end

    -- 3. Tower & Fairyland (collect_god) dari tower_dungeon
    local tdCfg = cfgModule("tower_dungeon")
    local towerLayers = {}
    local maxLayerId = 0
    local totalTowerLayers = 0
    local cgStages = {}
    if tdCfg and tdCfg.length then
        for i = 1, tdCfg.length() do
            local row = tdCfg.indexOf(i)
            local tid = num(row, "id", 0)
            local chId = num(row, "chapter_id", 0)
            if tid > 0 then
                totalTowerLayers = totalTowerLayers + 1
                if tid > maxLayerId then maxLayerId = tid end
                towerLayers[tostring(tid)] = {star = 3, box = true}
                if chId > 0 then
                    local prev = tonumber(cgStages[tostring(chId)]) or 0
                    if tid > prev then
                        cgStages[tostring(chId)] = tid
                    end
                end
            end
        end
    end
    local totalTowerStars = totalTowerLayers * 3
    acc.modules.tower = {
        now_layer = maxLayerId,
        max_layer = maxLayerId,
        max_star = totalTowerStars,
        now_star = totalTowerStars,
        max_layer_count = totalTowerLayers,
        layers = towerLayers,
        day = dayNum,
        today_cnt = 0,
    }
    acc.modules.collect_god = {
        stages = cgStages,
        rewards = {},
        day = dayNum,
        today_cnt = 0,
    }

    -- 3b. Pet Tower / Pet Realm (pet_tower_dungeon) untuk Dana Pet Realm & Bot Inspect
    local ptCfg = cfgModule("pet_tower_dungeon")
    local petStages = {}
    local maxPetStageId, maxPetChapter = 0, 1
    if ptCfg and ptCfg.length then
        for i = 1, ptCfg.length() do
            local row = ptCfg.indexOf(i)
            local pid = num(row, "id", 0)
            local pch = num(row, "chapter_id", 0)
            if pid > 0 then
                petStages[tostring(pid)] = {star = 3, passed = true, box = true}
                if pid > maxPetStageId then maxPetStageId = pid end
                if pch > maxPetChapter then maxPetChapter = pch end
            end
        end
    end
    acc.modules.pet_tower = {
        max_stage = maxPetStageId,
        now_stage = maxPetStageId,
        max_chapter = maxPetChapter,
        stages = petStages,
        rewards = {},
        day = dayNum,
        today_cnt = 0,
    }

    -- 4. Daily Dungeon: semua tingkat kesulitan terbuka penuh
    local ddCfg = cfgModule("daily_dungeon")
    local dd = {day = dayNum, total_clears = 100}
    if ddCfg and ddCfg.length then
        for i = 1, ddCfg.length() do
            local row = ddCfg.indexOf(i)
            local dtype = num(row, "type", 0)
            local did = num(row, "id", 0)
            if dtype > 0 and did > 0 then
                local key = tostring(dtype)
                dd[key] = dd[key] or {max_id = 0, first_enter_max_id = 0}
                if did > dd[key].max_id then
                    dd[key].max_id = did
                    dd[key].first_enter_max_id = did
                end
            end
        end
    end
    acc.modules.daily_dungeon = dd

    -- 5. Spirit / ArtifactSoul (semua spirit terbuka & bintang 5) + Eksplorasi Artifact clear semua
    local asCfg = cfgModule("artifact_soul")
    local souls = {}
    if asCfg and asCfg.length then
        for i = 1, asCfg.length() do
            local row = asCfg.indexOf(i)
            local aid = num(row, "id", 0)
            if aid > 0 then
                souls[tostring(aid)] = {
                    id = aid,
                    star = math.max(num(row, "star_base", 1), 5),
                    cul_vals = {500, 500, 500, 500},
                    cul_val = 2000,
                    tag = false,
                }
            end
        end
    end
    acc.modules.artifact_soul = {souls = souls, gems = {}, train_day = dayNum, train_today = 0}

    local artCfg = cfgModule("artifact")
    local artStages = {}
    if artCfg and artCfg.length then
        for i = 1, artCfg.length() do
            local row = artCfg.indexOf(i)
            local aid = num(row, "id", 0)
            if aid > 0 then
                local x = math.max(num(row, "x_expand", 3), 1)
                local y = math.max(num(row, "y_expand", 3), 1)
                local roles = {}
                for k = 1, x * y do roles[k] = 0 end
                artStages[tostring(aid)] = {
                    id = aid,
                    process = math.max(num(row, "artifact_hp", 100), 1),
                    roles = roles,
                    passed = true,
                    node_claimed = num(row, "artifact_schedule", 0),
                }
            end
        end
    end
    acc.modules.artifact = {stages = artStages, call_day = dayNum, call_today = 0}

    return {
        story_stars = storyStars,
        story_chapter = maxStoryChapter,
        elite_stars = eliteStars,
        elite_chapter = maxEliteChapter,
        tower_stars = totalTowerStars,
        tower_layer = maxLayerId,
        pet_stage = maxPetStageId,
        pet_chapter = maxPetChapter,
    }
end

local function seedCollectionsAndEndgameModules(acc, Inv)
    local IC = safeRequire("app.offline.handlers.ItemAndCollectionHandler")
    local Engine = safeRequire("app.offline.OfflineBotEngine")
    if Engine and Engine.titleConfig then
        local okC, cfg = pcall(Engine.titleConfig)
        if okC and cfg then
            local tf = Inv.titleFrame(acc)
            for tid in pairs(cfg.titles or {}) do
                tf.titles[tostring(tid)] = 0
            end
            for fid in pairs(cfg.frames or {}) do
                tf.frames[tostring(fid)] = 0
            end
        end
    end

    local c = (IC and IC.col and IC.col(acc)) or Inv.collection(acc)
    c.pet_photos = c.pet_photos or {}
    c.hero_photo = c.hero_photo or {}
    c.mount_photos = c.mount_photos or {}
    c.avatar_photos = c.avatar_photos or {}
    c.soul_photos = c.soul_photos or {}

    -- 1. Skin
    local skinCfg = cfgModule("hero_skin")
    if skinCfg and skinCfg.length then
        for i = 1, skinCfg.length() do
            local row = skinCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 and not c.skins[tostring(id)] then
                c.skins[tostring(id)] = {base_id = id, hero_id = num(row, "hero_id", 0), is_unlock = true}
            end
        end
    end

    -- 2. Pets (idempoten: jangan duplikat saat re-seed) + pet_photos
    local petByBase = {}
    for _, p in pairs(c.pets or {}) do
        if tonumber(p.base_id) then petByBase[tonumber(p.base_id)] = p end
    end
    local petCfg = cfgModule("pet")
    if petCfg and petCfg.length then
        local teamIdx = 0
        for i = 1, petCfg.length() do
            local row = petCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                if not petByBase[id] then
                    Inv.addCollection(acc, nil, Inv.TYPE_PET, id, 1)
                    for _, p in pairs(c.pets or {}) do
                        if tonumber(p.base_id) == id then
                            p.level = 100
                            p.star = 5
                            if teamIdx < 3 then
                                teamIdx = teamIdx + 1
                                p.team = 1
                                p.position = teamIdx
                            end
                            petByBase[id] = p
                            break
                        end
                    end
                end
                c.pet_photos[tostring(id)] = true
            end
        end
    end

    -- 3. Mounts (idempoten) + Mount Equips + Mount Alchemy + Mount Photos
    local mountByBase = {}
    for _, m in pairs(c.mounts or {}) do
        if tonumber(m.base_id) then mountByBase[tonumber(m.base_id)] = m end
    end
    local mountCfg = cfgModule("mount")
    if mountCfg and mountCfg.length then
        for i = 1, mountCfg.length() do
            local row = mountCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                if not mountByBase[id] then
                    Inv.addCollection(acc, nil, Inv.TYPE_MOUNT, id, 1)
                    for _, m in pairs(c.mounts or {}) do
                        if tonumber(m.base_id) == id then
                            m.level = 50
                            mountByBase[id] = m
                            break
                        end
                    end
                end
                c.mount_photos[tostring(id)] = true
            end
        end
    end

    local mountEquips = {}
    local meCfg = cfgModule("mount_equipment")
    if meCfg and meCfg.length then
        local limit = math.min(meCfg.length(), 24)
        for i = 1, limit do
            local row = meCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                local uid = acc.uid * 1000 + 600 + i
                mountEquips[tostring(uid)] = {id = uid, baseId = id, equipMount = 0, skills = {}, temp_skills = {}}
            end
        end
    end
    local alchemyItems = {}
    local alCfg = cfgModule("alchemy")
    if alCfg and alCfg.length then
        local limit = math.min(alCfg.length(), 12)
        for i = 1, limit do
            local row = alCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                local uid = acc.uid * 1000 + 700 + i
                alchemyItems[tostring(uid)] = {uuID = uid, baseID = id, mountID = 0, star = 1, expend = {}}
            end
        end
    end
    acc.modules.mount_ext = {
        equips = mountEquips,
        equip_photos = {},
        alchemy = {
            items = alchemyItems,
            junior = {dropID = 1, surprise = 0, drawNum = 0, guarantee = 0},
            senior = {dropID = 2, surprise = 0, drawNum = 0, guarantee = 0},
        },
        game = {stage = 5, start_time = os.time(), dur_time = 0, daily_max = 10, his_max = {}, history = {}, levels = {}, afk_times = {}},
        draw = {last_pool = 1, today_cnt = 0, today_day = 0, wish = {}},
        box = {act_id = 1, sub_id = 1, cur_layer = 1, season = 0, cells = {}, tasks = {}, pass_awards = {}, daily_awards = {}},
    }

    -- 4. Battle Souls + soul_photos
    local bsCfg = cfgModule("battle_soul")
    if bsCfg and bsCfg.length then
        for i = 1, bsCfg.length() do
            local row = bsCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                local existing = c.souls[tostring(id)]
                if not existing then
                    c.souls[tostring(id)] = {
                        base_id = id,
                        is_battle = false,
                        star = 5,
                        level = {level = 1, pos_id = {}},
                        talent = {},
                        biography_record = {},
                        scars = {},
                        battle_pos = 0,
                        handle = 0,
                    }
                else
                    if type(existing.level) ~= "table" then
                        existing.level = {level = tonumber(existing.level) or 1, pos_id = {}}
                    else
                        existing.level.level = tonumber(existing.level.level) or 1
                        existing.level.pos_id = type(existing.level.pos_id) == "table" and existing.level.pos_id or {}
                    end
                    existing.talent = type(existing.talent) == "table" and existing.talent or {}
                    existing.biography_record = type(existing.biography_record) == "table" and existing.biography_record or {}
                    existing.scars = type(existing.scars) == "table" and existing.scars or {}
                    existing.battle_pos = tonumber(existing.battle_pos) or 0
                    existing.handle = tonumber(existing.handle) or 0
                end
                c.soul_photos[tostring(id)] = true
            end
        end
    end

    -- 5. Silkbags / Talenta (skill_bag.lua, idempoten)
    local sbByBase = {}
    for _, s in pairs(c.silkbags or {}) do
        if tonumber(s.base_id) then sbByBase[tonumber(s.base_id)] = s end
    end
    local sbCfg = cfgModule("skill_bag")
    if sbCfg and sbCfg.length then
        local limit = math.min(sbCfg.length(), 40)
        for i = 1, limit do
            local row = sbCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 and not sbByBase[id] then
                Inv.addCollection(acc, nil, Inv.TYPE_SILKBAG, id, 1)
                sbByBase[id] = true
            end
        end
    end

    -- 6. Wizards (Artefak Purba) & Wizard Equipment (Perkakas Wu)
    local wizards = {}
    local wCfg = cfgModule("wizard")
    if wCfg and wCfg.length then
        for i = 1, wCfg.length() do
            local row = wCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                wizards[tostring(id)] = {base_id = id, isActive = true, equipments = {}}
            end
        end
    end
    local wizardEquips = {}
    local weCfg = cfgModule("wizard_equipment")
    if weCfg and weCfg.length then
        local limit = math.min(weCfg.length(), 30)
        for i = 1, limit do
            local row = weCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                local uid = acc.uid * 1000 + 200 + i
                wizardEquips[tostring(uid)] = {id = uid, base_id = id, level = 10, exp = 0, equip_wizard = 0}
                if IC and IC.recordResPhoto and IC.RES_PHOTO_WIZARD_EQUIP then
                    IC.recordResPhoto(acc, IC.RES_PHOTO_WIZARD_EQUIP, id, 1)
                end
            end
        end
    end
    acc.modules.wizards = {list = wizards, equips = wizardEquips}

    -- 7. GodSouls / Sukma (soul.lua)
    local godSouls = {}
    local gsCfg = cfgModule("soul")
    if gsCfg and gsCfg.length then
        local limit = math.min(gsCfg.length(), 30)
        for i = 1, limit do
            local row = gsCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                local uid = acc.uid * 1000 + 300 + i
                local maxLv = math.max(num(row, "max_level", 10), 1)
                godSouls[tostring(uid)] = {
                    id = uid,
                    baseId = id,
                    type = num(row, "shape", 1),
                    level = math.min(10, maxLv),
                    exp = 0,
                    totalExp = 0,
                    star = num(row, "star", 0),
                    posIndex = 0,
                    slotIndex = 0,
                    isLock = false,
                    blessPosIndex = 0,
                    blessSlotIndex = 0,
                    awakening_level = 0,
                    awaken_star = 0,
                }
            end
        end
    end
    acc.modules.god_souls = {list = godSouls}

    -- 8. Magic / Sihir (magic_spell.lua)
    local magicMap = {}
    local mgCfg = cfgModule("magic_spell")
    if mgCfg and mgCfg.length then
        local limit = math.min(mgCfg.length(), 24)
        for i = 1, limit do
            local row = mgCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                magicMap[tostring(id)] = {base_id = id, level = 1, equip_hero = 0, cost_any_fragment = {}}
            end
        end
    end
    acc.modules.magic = {spells = magicMap}

    -- 9. Avatars / Kartu Godlike (henshin.lua + henshin_handbook.lua — AvatarUnitData memakai henshin.lua!)
    local avatarMap = {}
    local henCfg = cfgModule("henshin")
    local henLvCfg = cfgModule("henshin_level")
    if henCfg and henCfg.length then
        for i = 1, henCfg.length() do
            local row = henCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                local costId = num(row, "cost_id", 0)
                local safeLv = 0
                if henLvCfg and henLvCfg.get and costId > 0 then
                    for lv = 5, 0, -1 do
                        local okG, lvRow = pcall(henLvCfg.get, costId, lv)
                        if okG and lvRow then
                            safeLv = lv
                            break
                        end
                    end
                end
                local uid = acc.uid * 1000 + 8000 + i
                avatarMap[tostring(uid)] = {
                    id = uid,
                    base_id = id,
                    level = safeLv,
                    num = 1,
                    skin_id = 0,
                    awaken_level = 0,
                    starLevel = 0,
                }
            end
        end
    end
    local hhCfg = cfgModule("henshin_handbook")
    if hhCfg and hhCfg.length then
        for i = 1, hhCfg.length() do
            local row = hhCfg.indexOf(i)
            local hid = num(row, "id", 0)
            if hid > 0 then
                c.avatar_photos[tostring(hid)] = 1
            end
        end
    end
    acc.modules.avatars = {list = avatarMap, active_id = 0, active_base_id = 0, photos = c.avatar_photos}

    -- 10. Supreme Treasure / Pusaka Langit (supreme_treasure_config.lua -> format ItemAndCollectionHandler.supTreasureState)
    local stMap = {}
    local stCfg = cfgModule("supreme_treasure_config")
    local nowTs = os.time()
    if stCfg and stCfg.length then
        for i = 1, stCfg.length() do
            local row = stCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 and num(row, "is_open", 1) == 1 then
                stMap[tostring(id)] = {
                    id = id,
                    star = 3,
                    is_charge = false,
                    gold_last_time = nowTs,
                    gem_count = 0,
                    attrs = {},
                }
            end
        end
    end
    acc.modules.supreme_treasure = {
        drop_id = 1,
        treasures = stMap,
        records = {},
        today_day = 0,
        today_cnt = 0,
        start_time = nowTs,
    }

    -- 11. Immortal Artifacts / Titah Langit (immortal_artifact.lua: class=1, level=0..5)
    local iaMap = {}
    local iaCfg = cfgModule("immortal_artifact")
    if iaCfg and iaCfg.length then
        local eqSlot = 0
        for i = 1, iaCfg.length() do
            local row = iaCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                local slot = 0
                if num(row, "type", 1) == 1 and eqSlot < 3 then
                    eqSlot = eqSlot + 1
                    slot = eqSlot
                end
                iaMap[tostring(id)] = {
                    id = id,
                    level = 0,
                    class = 1,
                    star = 1,
                    equip_slot = slot,
                    connect_lv = 0,
                }
            end
        end
    end
    acc.modules.immortal_artifacts = {list = iaMap, power_activate = 1, guide_complete = 1}

    -- 12. Runes / Segel (runes.lua), Instruments / Artefak (instrument.lua), Gems / Permata (gem.lua)
    local runeMap = {}
    local rnCfg = cfgModule("runes")
    if rnCfg and rnCfg.length then
        local limit = math.min(rnCfg.length(), 24)
        for i = 1, limit do
            local row = rnCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                runeMap[tostring(id)] = {id = acc.uid * 1000 + 400 + i, base_id = id, level = 10}
                if IC and IC.recordResPhoto and IC.RES_PHOTO_RUNE then
                    IC.recordResPhoto(acc, IC.RES_PHOTO_RUNE, id, 1)
                end
            end
        end
    end
    acc.modules.runes = {list = runeMap}

    local instMap = {}
    local inCfg = cfgModule("instrument")
    if inCfg and inCfg.length then
        local limit = math.min(inCfg.length(), 24)
        for i = 1, limit do
            local row = inCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                instMap[tostring(id)] = {id = acc.uid * 1000 + 500 + i, base_id = id, num = 1, level = 25, star = 3}
            end
        end
    end
    acc.modules.instruments = {list = instMap}

    -- Aktifkan Artefak (Instrument) pada 6 hero formasi utama
    local form = acc.modules.formation
    local hList = acc.modules.heroes and acc.modules.heroes.list or {}
    if type(form) == "table" and type(form.hero_ids) == "table" then
        for slot = 1, 6 do
            local hid = tonumber(form.hero_ids[slot]) or 0
            local h = hid > 0 and hList[tostring(hid)] or nil
            if h then
                h.instrument_active = 1
                h.instrument_lv = math.max(tonumber(h.instrument_lv) or 0, 25)
            end
        end
    end

    -- PLAN FIX 18: Seed Keepsake (Pusaka/Jimat), FairyArray (Formasi Peri), & GoldenMap (Peta Emas)
    local ksList = {}
    local ksCfg = cfgModule("keepsake")
    local equippedPos = {0, 0, 0, 0}
    local mainHeroId = (type(form) == "table" and type(form.hero_ids) == "table") and (tonumber(form.hero_ids[1]) or 0) or 0
    if ksCfg and ksCfg.length then
        local candidates = {}
        for i = 1, ksCfg.length() do
            local row = ksCfg.indexOf(i)
            local id = num(row, "id", 0)
            local col = num(row, "color", 0)
            local pos = num(row, "position", 1)
            if id > 0 and col >= 5 then
                table.insert(candidates, {id = id, color = col, pos = pos, mainAttr = field(row, "Main_attribute", "101")})
            end
        end
        table.sort(candidates, function(a, b)
            if a.color ~= b.color then return a.color > b.color end
            return a.id < b.id
        end)
        local limit = math.min(#candidates, 24)
        local nowTs = os.time()
        for i = 1, limit do
            local citem = candidates[i]
            local kid = acc.uid * 10000 + 7000 + i
            local firstAttr = tonumber(string.match(tostring(citem.mainAttr or "101"), "(%d+)")) or 101
            local targetHero = 0
            if mainHeroId > 0 and citem.pos >= 1 and citem.pos <= 4 and equippedPos[citem.pos] == 0 then
                equippedPos[citem.pos] = kid
                targetHero = mainHeroId
            end
            ksList[tostring(kid)] = {
                id = kid,
                base_id = citem.id,
                hero_id = targetHero,
                level = 8,
                exp = 500,
                lock_status = false,
                main_attrs = {{Key = firstAttr, Value = 1500}},
                sub_attrs = {{Key = 102, Value = 600}},
                suit_ids = {},
                time_stamp = nowTs,
                refines = {},
            }
        end
    end
    acc.modules.keepsakes = {list = ksList, suits = {}, next_suit = 1}
    if mainHeroId > 0 and hList[tostring(mainHeroId)] then
        hList[tostring(mainHeroId)].keepsake = {
            equip_pos = string.format("%d-%d-%d-%d", equippedPos[1], equippedPos[2], equippedPos[3], equippedPos[4]),
            suit_id = 0,
        }
    end

    local faLevels = {}
    local faCfg = cfgModule("fairy_array")
    if faCfg and faCfg.length then
        for i = 1, faCfg.length() do
            local row = faCfg.indexOf(i)
            local fid = num(row, "id", 0)
            if fid > 0 then
                faLevels[tostring(fid)] = 5
            end
        end
    end
    acc.modules.fairy_array = {levels = faLevels, res_provide = {}}

    local gmMap = {}
    local gmCfg = cfgModule("equipment_golden_map")
    if gmCfg and gmCfg.length then
        local limit = math.min(gmCfg.length(), 6)
        for i = 1, limit do
            local row = gmCfg.indexOf(i)
            local gid = num(row, "id", 0)
            if gid > 0 then
                gmMap[tostring(gid)] = 1
            end
        end
    end
    acc.modules.golden_map = gmMap

    local gemMap = {}
    local gmCfg = cfgModule("gem")
    if gmCfg and gmCfg.length then
        local limit = math.min(gmCfg.length(), 20)
        for i = 1, limit do
            local row = gmCfg.indexOf(i)
            local id = num(row, "id", 0)
            if id > 0 then
                gemMap[tostring(id)] = 99
            end
        end
    end
    acc.modules.gems = gemMap

    -- 13. Aktivasi penuh Galeri Jenderal (hero_photo) & Backfill Galeri (Item Log)
    for _, h in pairs((acc.modules.heroes and acc.modules.heroes.list) or {}) do
        local bid = tonumber(h.base_id) or 0
        if bid > 0 then
            c.hero_photo[tostring(bid)] = true
        end
    end
    if IC and IC.backfillResPhoto then
        pcall(IC.backfillResPhoto, acc)
    end
end

-- Seed 1 akun penuh menjadi Endgame Max (KHUSUS TEST-32 & TEST-33, idempoten)
function M.seedAccount(acc, opts)
    if not acc then return false end
    opts = opts or {}
    local db = opts.db or G_OfflineDB
    local sid = acc.server_id
    -- GUARD ISOLASI MUTLAK: dilarang keras menyentuh SEA-1..30 maupun DEV-31!
    if not db or not db.isTestEndgameServer or not db:isTestEndgameServer(sid) then
        return false
    end

    local Inv = safeRequire("app.offline.OfflineInventory")
    local HT = safeRequire("app.offline.handlers.HeroAndTeamHandler")
    if not Inv then return false end

    -- Perbaikan waktu server (PLAN FIX 15): mundurkan open_time 180 hari, day_offset = 0!
    -- Sehingga getServerDay(sid) == 181, getServerTime(sid) == tanggal nyata hari ini (bukan 2027).
    local realNow = os.time()
    local targetOpenTime = realNow - M.ENDGAME_DAY_OFFSET * 86400
    local info = db:getServerInfo(sid)
    if info then
        info.day_offset = 0
        if (tonumber(info.open_time) or 0) <= 0 or (tonumber(info.open_time) or 0) > targetOpenTime + 3600 then
            info.open_time = targetOpenTime
        end
        db._metaDirty = true
    end

    -- Sinkronkan timestamp akun agar tidak terjadi lompatan 180 hari di bank offline / spam mail overflow
    acc.create_time = (info and info.open_time) or targetOpenTime
    acc.last_settle_time = realNow
    acc.last_login_time = realNow
    acc.afk_bank_seconds = 0
    acc.stamina_bank_seconds = 0

    -- Bersihkan duplikat mail overflow (mid=3301) sisa migrasi day_offset lama bila ada
    if acc.modules and type(acc.modules.mail) == "table" and type(acc.modules.mail.list) == "table" then
        local seenOverflow = false
        for mk, m in pairs(acc.modules.mail.list) do
            if type(m) == "table" and tonumber(m.mid) == 3301 then
                if seenOverflow then
                    acc.modules.mail.list[mk] = nil
                else
                    seenOverflow = true
                    if (tonumber(m.time) or 0) > realNow + 3600 then
                        m.time = realNow
                    end
                end
            elseif type(m) == "table" and (tonumber(m.time) or 0) > realNow + 3600 then
                m.time = realNow
            end
        end
    end

    local dayNum = db:getServerDay(sid)
    if dayNum < 1 then dayNum = M.ENDGAME_DAY_OFFSET + 1 end

    local maxLv = detectMaxRoleLevel()
    local maxOfficer = detectMaxOfficerLevel()

    acc.role = acc.role or {}
    acc.role.level = maxLv
    acc.role.exp = 0
    acc.role.officer_level = maxOfficer
    if not acc.role.camp or acc.role.camp < 1 or acc.role.camp > 4 then
        acc.role.camp = 1
    end
    acc.role.base_id = 7000 + acc.role.camp
    acc.role.change_name_count = math.max(tonumber(acc.role.change_name_count) or 0, 1)
    acc.role.is_new_guide = false
    acc.role.skip_guide = 1
    acc.role.new_process = 0
    acc.role.guide_id = 20000
    acc.role.bind_ac_award = true
    acc.role.endgame_seeded = true
    acc.role.endgame_seeder_ver = M.SEEDER_VER
    if not acc.name or acc.name == "" then
        local isFan = db:isFantasyServer(sid)
        acc.name = opts.name or (isFan and "TestFantasy" or "TestNormal")
    end

    -- State RoleFly sah untuk Lv.155 (cegah crash MainPlayerNode / UserDataHelper)
    acc.modules = acc.modules or {}
    acc.modules.role_fly = {
        level = 1,
        train_level = 1,
        train_id = 0,
        practice_level = 1,
        practice_id = 0,
        practice_exp = 0,
        practice_all_exp = 0,
    }

    seedCurrenciesAndItems(acc, Inv, realNow)
    local totalHeroes = seedAllHeroesAndFormation(acc, maxLv, Inv, HT)
    local pveStats = seedAllStagesAndPvE(acc, dayNum)
    seedCollectionsAndEndgameModules(acc, Inv)

    -- Aktifkan 19 Sekte rival KHUSUS pada TEST-32 & TEST-33 (SEA-1..30 tidak disentuh!)
    local sdata = db:getServerData(sid)
    if sdata then
        sdata.guild_meta = sdata.guild_meta or {pioneered = true, ver = 1}
        sdata.guild_meta.pioneered = true
        sdata.guild_meta.ver = tonumber(sdata.guild_meta.ver) or 1
    end

    -- Sinkronkan rank_progress untuk OfflineBotEngine (Bot Inspect: Peta, Galeri, Fairyland, Realm > 0)
    local Engine = safeRequire("app.offline.OfflineBotEngine")
    if Engine and Engine.setUserProgress and Engine.RANK then
        local RT = Engine.RANK
        pcall(Engine.setUserProgress, acc, RT.STORY_STAR, pveStats.story_stars, pveStats.story_chapter)
        pcall(Engine.setUserProgress, acc, RT.ELITE_STAR, pveStats.elite_stars, pveStats.elite_chapter)
        pcall(Engine.setUserProgress, acc, RT.TOWER, pveStats.tower_stars, pveStats.tower_layer)
        pcall(Engine.setUserProgress, acc, RT.PET_STAGE, pveStats.pet_stage, pveStats.pet_chapter)
        pcall(Engine.setUserProgress, acc, RT.HERO_COLLECT, totalHeroes, totalHeroes)
    end

    if HT then
        if HT.normalizeEmbattle then pcall(HT.normalizeEmbattle, acc) end
        if HT.recalcPower then pcall(HT.recalcPower, acc) end
    end

    db:markServerDirty(sid)
    db:saveServer(sid)
    db:saveMeta()
    log("Endgame seeded: sid=%d slot=%d name=%s lv=%d day=%d day_offset=%d cp=%s",
        sid, acc.slot or 1, tostring(acc.name), maxLv, dayNum,
        info and (tonumber(info.day_offset) or 0) or 0, tostring(acc.role.power or 0))
    return true
end
M.seedEndgameAccount = M.seedAccount

-- Pastikan TEST-32 (Normal Endgame) & TEST-33 (Fantasy Endgame) sudah punya Slot #1 siap pakai
-- + auto-migrasi save TEST-32/33 lama yang masih memiliki day_offset > 0 atau seeder_ver lama
function M.ensureTestServers(db)
    if not db or not db.isTestEndgameServer then return 0 end
    local targets = {
        {sid = db.TEST_NORMAL_SERVER_ID or 32, name = "TestNormal", camp = 1},
        {sid = db.TEST_FANTASY_SERVER_ID or 33, name = "TestFantasy", camp = 1},
    }
    local touched = 0
    -- Pakai rawget/rawset agar aman terhadap cc.disable_global() di Cocos2d-x Android
    local prevDB = rawget(_G, "G_OfflineDB")
    if not prevDB then
        rawset(_G, "G_OfflineDB", db)
    end
    local okAll, errAll = pcall(function()
        for _, t in ipairs(targets) do
            if db:isValidServerId(t.sid) and db:isTestEndgameServer(t.sid) then
                if not db:isServerInitialized(t.sid) then
                    local acc = db:createAccount(t.sid, 1, {
                        name = t.name,
                        base_id = 7000 + t.camp,
                        camp = t.camp,
                    })
                    if acc then
                        local info = db:getServerInfo(t.sid)
                        if info then
                            info.day_offset = 0
                            info.open_time = os.time() - M.ENDGAME_DAY_OFFSET * 86400
                            info.last_slot = 1
                        end
                        M.seedAccount(acc, {name = t.name, db = db})
                        touched = touched + 1
                    end
                else
                    -- Auto-migrasi save TEST-32/33 lama bila masih pakai day_offset > 0 atau seeder_ver < M.SEEDER_VER
                    local info = db:getServerInfo(t.sid)
                    local acc = db:getAccount(t.sid, 1)
                    if acc and info and ((tonumber(info.day_offset) or 0) > 0 or (tonumber(acc.role and acc.role.endgame_seeder_ver) or 0) < M.SEEDER_VER) then
                        info.day_offset = 0
                        info.open_time = os.time() - M.ENDGAME_DAY_OFFSET * 86400
                        M.seedAccount(acc, {name = t.name, db = db})
                        touched = touched + 1
                    end
                end
            end
        end
    end)
    if not prevDB then
        rawset(_G, "G_OfflineDB", nil)
    end
    if not okAll then
        (release_print or print)("[OfflineEndgameSeeder] ensureTestServers error: " .. tostring(errAll))
        error(errAll)
    end
    return touched
end

return M
