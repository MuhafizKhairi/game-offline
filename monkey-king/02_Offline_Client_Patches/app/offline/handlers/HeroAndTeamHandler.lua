-- =============================================================================
-- HeroAndTeamHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_4 / Plan 11 : Line-Up, Upgrade Hero/Equipment & Sinkronisasi CP Real-Time
--
-- Request yang dilayani (TeamData.lua / HeroData.lua / EquipmentData.lua asli):
--   Formasi
--     C2S_ChangeHeroFormation{pos, hero_id}  pos 1..6 pasang/tukar, pos 0 = lepas hero
--        -> S2C_GetFormation (push) + S2C_ChangeHeroFormation{pos, hero_id, old_hero_id, old_hero_pos}
--     C2S_ChangeEmbattle{positions[6]}       embattle[slot] = posisi tempur 1..6 (pos 4..9 di battle)
--     C2S_ChangeHeroTeam{hero_id, team_id=1, param} -> pasang ke slot kosong / slot param
--   Hero
--     C2S_HeroLevelUp{id, materials}   EXP item (item.item_value) -> hero_levelup(lvup_id, lv).exp
--     C2S_HeroRankUp{id}               hero_rank(rank_id, rank+1): silver + material + level_limit
--     C2S_HeroLevelRankUp              gabungan keduanya
--     C2S_HeroStarLevelUp{hero_id}     fragment hero (hero.fragment_id), maks star_limit
--     C2S_HeroAwaken{hero_id}          awaken_level +1 (maks awaken_max), biaya gold
--     C2S_HeroSkillLevelUp{hero_id}    normal/anger skill lv +1 (bergantian)
--   Equipment
--     C2S_AddFightEquipment{pos, equip_param[{slot,id}]} / C2S_ClearFightEquipment{pos, slot}
--     C2S_UpgradeEquipment{id, times} / C2S_SuperUpgradeEquipment{pos}
--     C2S_RefineEquipment{id, type, item}
--
-- Setiap perubahan:
--   1. HeroAndTeamHandler.recalcPower(acc)  -> h.power tiap hero, formation.hero_powers,
--      acc.role.power (CP total) -- rumus OfflinePowerCalc (+ equipment, instrument,
--      dan bonus acc.modules.growth = {pet_level, pet_star, mount_level, totem_level,
--      soul_level, silkbag_count, jade_count} yang diisi modul Pet/Mount/Totem nanti)
--   2. S2C_OpObject (hero/item/currency/equipment yang berubah)
--   3. S2C_GetUser (power & hero_powers baru)  -> Main City, TeamView, Leaderboard,
--      Arena & profil Inspect dari akun lain langsung melihat CP baru
--   4. OfflineDB:markServerDirty + saveServer (tersimpan ke file save detik itu juga)
-- Biaya material divalidasi oleh UI client asli sebelum request dikirim; handler
-- hanya mengurangi saldo (tidak pernah minus).
-- =============================================================================

local HeroAndTeamHandler = {}

local Calc = require("app.offline.OfflinePowerCalc")
local Inv = require("app.offline.OfflineInventory")

HeroAndTeamHandler.EQUIP_SLOTS = 4
HeroAndTeamHandler.EQUIP_LEVEL_PER_ROLE = 2      -- level enhance maks = level akun * 2
HeroAndTeamHandler.EQUIP_UPGRADE_GOLD = 100      -- gold per level enhance (x level)
HeroAndTeamHandler.AWAKEN_GOLD = 20000
HeroAndTeamHandler.STAR_FRAGMENT = 10            -- fragment per bintang (x star berikutnya)
HeroAndTeamHandler.DEFAULT_EXP_ITEM = 500

local function log(fmt, ...)
    print("[HeroAndTeamHandler] " .. string.format(fmt, ...))
end

local function safeRequire(name)
    local ok, m = pcall(require, name)
    if ok then
        return m
    end
    return nil
end

local function RET()
    return MessageErrorConst
end

local function heroCfg(baseId)
    local hero = safeRequire("app.config.hero")
    return hero and hero.get and hero.get(tonumber(baseId) or 0) or nil
end

-- -----------------------------------------------------------------------------
-- Akses data akun
-- -----------------------------------------------------------------------------
local function heroesOf(acc)
    acc.modules = acc.modules or {}
    acc.modules.heroes = acc.modules.heroes or {next_index = 1, list = {}}
    acc.modules.heroes.list = acc.modules.heroes.list or {}
    return acc.modules.heroes.list
end

local function getHero(acc, id)
    return heroesOf(acc)[tostring(id)]
end

HeroAndTeamHandler.DEFAULT_EMBATTLE_ORDER = {2, 4, 6, 1, 3, 5}

local function formationOf(acc)
    acc.modules = acc.modules or {}
    local f = acc.modules.formation
    if type(f) ~= "table" then
        f = {}
        acc.modules.formation = f
    end
    f.hero_ids = f.hero_ids or {0, 0, 0, 0, 0, 0}
    f.embattle = f.embattle or {0, 0, 0, 0, 0, 0}
    f.sub_hero_ids = f.sub_hero_ids or {0, 0, 0, 0, 0, 0}
    f.second_hero_ids = f.second_hero_ids or {0, 0, 0, 0, 0, 0}
    for i = 1, 6 do
        f.hero_ids[i] = tonumber(f.hero_ids[i]) or 0
        f.embattle[i] = tonumber(f.embattle[i]) or 0
        f.sub_hero_ids[i] = tonumber(f.sub_hero_ids[i]) or 0
        f.second_hero_ids[i] = tonumber(f.second_hero_ids[i]) or 0
    end
    return f
end

-- Pastikan setiap slot terisi (hero_ids[i] > 0) punya posisi tempur unik 1..6,
-- dan slot kosong (hero_ids[i] == 0) bernilai 0 agar TeamEmbattleView tidak crash saat render.
function HeroAndTeamHandler.normalizeEmbattle(acc)
    local f = formationOf(acc)
    local used = {}
    local res = {0, 0, 0, 0, 0, 0}
    for i = 1, 6 do
        if (tonumber(f.hero_ids[i]) or 0) > 0 then
            local p = math.floor(tonumber(f.embattle[i]) or 0)
            if p >= 1 and p <= 6 and not used[p] then
                used[p] = true
                res[i] = p
            end
        end
    end
    for i = 1, 6 do
        if (tonumber(f.hero_ids[i]) or 0) > 0 and res[i] == 0 then
            local assigned = 0
            for _, cand in ipairs(HeroAndTeamHandler.DEFAULT_EMBATTLE_ORDER) do
                if not used[cand] then
                    assigned = cand
                    break
                end
            end
            if assigned == 0 then
                for cand = 1, 6 do
                    if not used[cand] then
                        assigned = cand
                        break
                    end
                end
            end
            used[assigned] = true
            res[i] = assigned
        end
    end
    f.embattle = res
    return res
end

local function equipmentsOf(acc)
    acc.modules = acc.modules or {}
    acc.modules.equipments = acc.modules.equipments or {next_index = 1, list = {}}
    acc.modules.equipments.list = acc.modules.equipments.list or {}
    return acc.modules.equipments.list
end

local function equipSlotsOf(acc)
    acc.modules = acc.modules or {}
    acc.modules.equip_slots = acc.modules.equip_slots or {}
    return acc.modules.equip_slots
end

local function slotOfHero(f, heroId)
    for i = 1, 6 do
        if f.hero_ids[i] == heroId and heroId ~= 0 then
            return i
        end
    end
    return 0
end

local function save(acc)
    local db = G_OfflineDB
    db:markServerDirty(acc.server_id)
    db:saveServer(acc.server_id)
end

-- -----------------------------------------------------------------------------
-- CP real-time
-- -----------------------------------------------------------------------------
function HeroAndTeamHandler.equipPower(e)
    if not e then
        return 0
    end
    local P = Calc
    return P.EQUIP_BASE + (e.level or 1) * P.EQUIP_PER_LEVEL + (e.r_level or 0) * P.EQUIP_PER_REFINE
        + (e.star or 0) * P.EQUIP_BASE
end

function HeroAndTeamHandler.growthPower(acc)
    local g = acc.modules and acc.modules.growth or {}
    local P = Calc
    local officerLv = tonumber(acc.role and acc.role.officer_level) or 0
    local officerBonus = (P.officerPower and P.officerPower(officerLv)) or 0
    return officerBonus + (g.pet_level or 0) * P.PET_PER_LEVEL + (g.pet_star or 0) * P.PET_PER_STAR
        + (g.mount_level or 0) * P.MOUNT_PER_LEVEL + (g.totem_level or 0) * P.TOTEM_PER_LEVEL
        + (g.soul_level or 0) * P.SOUL_PER_LEVEL + (g.silkbag_count or 0) * P.SILKBAG_BASE
        + (g.jade_count or 0) * P.JADE_BASE
end

-- Batch 7 / Plan 21: persentase bonus CP dari semua Title yang dimiliki (cap 30%),
-- disimpan juga di acc.modules.growth.title_pct
HeroAndTeamHandler.TITLE_BONUS_CAP = 0.30
function HeroAndTeamHandler.titleBonusPct(acc)
    local tf = acc.modules and acc.modules.title_frame
    local pct = 0
    if tf and tf.titles and next(tf.titles) then
        local okE, Engine = pcall(require, "app.offline.OfflineBotEngine")
        local cfg = okE and Engine.titleConfig and Engine.titleConfig() or {titles = {}}
        for id in pairs(tf.titles) do
            local t = cfg.titles[tonumber(id)]
            if t then
                pct = pct + ((t.attr_value1 or 0) + (t.attr_value2 or 0)) / 2 / 1000
            end
        end
    end
    pct = math.min(pct, HeroAndTeamHandler.TITLE_BONUS_CAP)
    acc.modules.growth = acc.modules.growth or {}
    acc.modules.growth.title_pct = pct
    return pct
end

-- Hitung ulang semua CP akun. return daftar hero yang power-nya berubah
function HeroAndTeamHandler.recalcPower(acc)
    local list = heroesOf(acc)
    local f = formationOf(acc)
    local eqList = equipmentsOf(acc)
    local slots = equipSlotsOf(acc)
    local changed = {}
    local slotByHero = {}
    for i = 1, 6 do
        if f.hero_ids[i] ~= 0 then
            slotByHero[f.hero_ids[i]] = i
        end
    end
    for _, h in pairs(list) do
        local p = Calc.heroBasePower(h)
        if (h.instrument_lv or 0) > 0 then
            p = p + Calc.INSTRUMENT_BASE + h.instrument_lv * Calc.INSTRUMENT_PER_LV
        end
        if (tonumber(h.ascension_id) or 0) > 0 or (tonumber(h.ascensionId_period) or 0) > 0 then
            p = p + ((tonumber(h.ascension_id) or 0) * 9 + (tonumber(h.ascensionId_period) or 0)) * 3500
        end
        local slot = slotByHero[h.id]
        if slot then
            local worn = slots[tostring(slot)] or {}
            for s = 1, HeroAndTeamHandler.EQUIP_SLOTS do
                local eid = worn[tostring(s)]
                if eid then
                    p = p + HeroAndTeamHandler.equipPower(eqList[tostring(eid)])
                end
            end
        end
        p = math.floor(p)
        if h.power ~= p then
            h.power = p
            table.insert(changed, h)
        end
    end
    local total = 0
    local powers = {}
    for i = 1, 6 do
        local h = list[tostring(f.hero_ids[i])]
        powers[i] = h and h.power or 0
        total = total + powers[i]
    end
    if total > 0 then
        total = total + HeroAndTeamHandler.growthPower(acc)
        -- Batch 7 / Plan 21: bonus stat Title (attr_value1/2 title.lua, 千分比 HP%/DEF%)
        -- Batch 7.5 / Plan 21A: bonus koleksi (skin dimiliki, pet/mount/battle soul/silkbag terpasang)
        local colPct = 0
        local okC, IC = pcall(require, "app.offline.handlers.ItemAndCollectionHandler")
        if okC and IC and IC.collectionBonusPct then
            local okP, v = pcall(IC.collectionBonusPct, acc)
            colPct = okP and (tonumber(v) or 0) or 0
        end
        local rf = acc.modules and acc.modules.role_fly
        if type(rf) == "table" then
            total = total + ((tonumber(rf.level) or 0) * 15000) + ((tonumber(rf.train_level) or 0) * 6000) + ((tonumber(rf.train_id) or 0) * 1200) + ((tonumber(rf.practice_level) or 0) * 5000)
        end
        local gm = acc.modules and acc.modules.golden_map
        if type(gm) == "table" then
            for _, lv in pairs(gm) do
                total = total + (tonumber(lv) or 0) * 4000
            end
        end
        total = total * (1 + HeroAndTeamHandler.titleBonusPct(acc) + colPct)
    end
    f.hero_powers = powers
    acc.role = acc.role or {}
    acc.role.power = math.floor(total)
    return changed
end

-- Push data CP & formasi terbaru ke client
function HeroAndTeamHandler.syncPower(r, acc, op, opts)
    opts = opts or {}
    local changed = HeroAndTeamHandler.recalcPower(acc)
    if not op and #changed > 0 then
        op = Inv.newOp(acc)
    end
    if op then
        for _, h in ipairs(changed) do
            Inv.touchHero(acc, op, h)
        end
        Inv.flush(r, op)
    end
    local LoginHandler = require("app.offline.handlers.LoginHandler")
    if opts.formation then
        r:push(MessageIDConst.ID_S2C_GetFormation, LoginHandler.buildFormation(acc))
    end
    r:push(MessageIDConst.ID_S2C_GetUser, {user = LoginHandler.buildUser(acc)})
    -- PLAN FIX 19: Sinkronisasi real-time AimGuide, Bantuan Erlang, Event 7 Hari, & Prestasi
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then
        pcall(PS.sync, r, acc, {"level", "power", "hero", "formation", "equip", "officer", "keepsake", "instrument"})
    elseif acc and acc.role and acc.role.is_new_guide == true and LoginHandler.syncAimGuide then
        LoginHandler.syncAimGuide(r, acc, true)
    end
    save(acc)
end

-- -----------------------------------------------------------------------------
-- Formasi
-- -----------------------------------------------------------------------------
local function onChangeHeroFormation(r, id, msg)
    local db = G_OfflineDB
    local acc = db:getCurrentAccount()
    local pos = math.floor(tonumber(msg.pos) or -1)
    local heroId = tonumber(msg.hero_id) or 0
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local f = formationOf(acc)
    local h = getHero(acc, heroId)
    if not h or pos < 0 or pos > 6 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local reply = {ret = RET().RET_OK, pos = pos, hero_id = heroId, old_hero_id = 0, old_hero_pos = 0}
    local cur = slotOfHero(f, heroId)
    if pos == 0 then
        -- lepas hero dari formasi (hero utama tidak boleh dilepas)
        if cur == 0 or h.is_main then
            r:reply(id, {ret = RET().RET_ERROR})
            return
        end
        f.hero_ids[cur] = 0
        reply.old_hero_id = heroId
        reply.old_hero_pos = cur
    else
        local old = f.hero_ids[pos]
        local oldHero = getHero(acc, old)
        if oldHero and oldHero.is_main and cur == 0 then
            r:reply(id, {ret = RET().RET_ERROR})   -- hero utama tidak bisa diganti hero cadangan
            return
        end
        -- satu base_id hanya boleh sekali di formasi
        for i = 1, 6 do
            local other = getHero(acc, f.hero_ids[i])
            if i ~= pos and i ~= cur and other and other.base_id == h.base_id then
                r:reply(id, {ret = RET().RET_ERROR})
                return
            end
        end
        if cur ~= 0 then
            f.hero_ids[cur] = old        -- tukar posisi
        end
        f.hero_ids[pos] = heroId
        reply.old_hero_id = old
    end
    HeroAndTeamHandler.normalizeEmbattle(acc)
    local op = Inv.newOp(acc)
    HeroAndTeamHandler.syncPower(r, acc, op, {formation = true})
    r:reply(id, reply)
end

local function onChangeEmbattle(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local positions = msg.positions or {}
    if not acc or #positions ~= 6 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local f = formationOf(acc)
    local seen, list = {}, {}
    for i = 1, 6 do
        local p = math.floor(tonumber(positions[i]) or 0)
        if p < 0 or p > 6 or (p > 0 and seen[p]) then
            r:reply(id, {ret = RET().RET_ERROR})
            return
        end
        if p > 0 then
            seen[p] = true
        end
        list[i] = p
    end
    f.embattle = list
    HeroAndTeamHandler.normalizeEmbattle(acc)
    HeroAndTeamHandler.syncPower(r, acc, nil, {formation = true})
    r:reply(id, {ret = RET().RET_OK})
end

local function onChangeHeroTeam(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local heroId = tonumber(msg.hero_id) or 0
    if not acc or not getHero(acc, heroId) or (tonumber(msg.team_id) or 1) ~= 1 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local f = formationOf(acc)
    if slotOfHero(f, heroId) == 0 then
        local target = math.floor(tonumber(msg.param) or 0)
        if target < 1 or target > 6 or f.hero_ids[target] ~= 0 then
            target = 0
            for i = 1, 6 do
                if f.hero_ids[i] == 0 then
                    target = i
                    break
                end
            end
        end
        if target == 0 then
            r:reply(id, {ret = RET().RET_ERROR})
            return
        end
        f.hero_ids[target] = heroId
    end
    HeroAndTeamHandler.normalizeEmbattle(acc)
    HeroAndTeamHandler.syncPower(r, acc, Inv.newOp(acc), {formation = true})
    r:reply(id, {ret = RET().RET_OK})
end

-- -----------------------------------------------------------------------------
-- Upgrade hero
-- -----------------------------------------------------------------------------
local function heroLevelCap(acc, h)
    local roleLv = (acc.role and acc.role.level) or 1
    return math.max(roleLv, 1)
end

local function heroLvupTemplet(cfg, h)
    if cfg then
        if h and (tonumber(h.red_up_gold) or 0) > 0 then
            local upGold = safeRequire("app.config.hero_up_gold")
            local row = upGold and upGold.get and upGold.get(cfg.id) or nil
            if row and row.redToGold_lvup_id then
                return row.redToGold_lvup_id
            end
        end
        return cfg.lvup_id
    end
    return nil
end

local function expToNext(cfg, level, h)
    local lvup = safeRequire("app.config.hero_levelup")
    local templet = heroLvupTemplet(cfg, h)
    if lvup and lvup.get and templet then
        local row = lvup.get(templet, level + 1)
        if row then
            return math.max(row.exp or 0, 1)
        end
        return nil   -- tidak ada level berikutnya
    end
    return 100 * level * level
end

-- Total EXP kumulatif sejak Lv.1 untuk mencapai `level` (identik dengan HeroDataHelper.getHeroNeedExpWithLevel)
local function cumulativeHeroExp(cfg, level, h)
    local targetLv = math.max(math.floor(tonumber(level) or 1), 1)
    local lvup = safeRequire("app.config.hero_levelup")
    local templet = heroLvupTemplet(cfg, h)
    local total = 0
    if lvup and lvup.get and templet then
        for i = 1, targetLv do
            local row = lvup.get(templet, i)
            if row then
                total = total + (tonumber(row.exp) or 0)
            else
                break
            end
        end
        return total
    end
    for i = 1, targetLv - 1 do
        total = total + 100 * i * i
    end
    return total
end
HeroAndTeamHandler.cumulativeHeroExp = cumulativeHeroExp

-- Pastikan h.exp selalu berbentuk total EXP kumulatif sejak Lv.1 (migrasi otomatis save lama)
-- + PLAN FIX 15: sanitasi awaken_level & rank_lv terhadap hero.lua (cegah crash hero Emas awaken_open == 0)
function HeroAndTeamHandler.normalizeHeroExp(h)
    if not h then
        return h
    end
    local lv = math.max(math.floor(tonumber(h.level) or 1), 1)
    h.level = lv
    local cfg = heroCfg(h.base_id)
    if cfg then
        local okAO, awakenOpen = pcall(function() return cfg.awaken_open end)
        local okAM, awakenMax = pcall(function() return cfg.awaken_max end)
        local aOpen = okAO and (tonumber(awakenOpen) or 0) or 0
        local aMax = okAM and (tonumber(awakenMax) or 0) or 0
        if aOpen <= 0 or aMax <= 0 then
            h.awaken_level = 0
        elseif (tonumber(h.awaken_level) or 0) > aMax then
            h.awaken_level = aMax
        end
        local okRM, rankMax = pcall(function() return cfg.rank_max end)
        local rMax = okRM and (tonumber(rankMax) or 0) or 0
        if rMax > 0 and (tonumber(h.rank_lv) or 0) > rMax then
            h.rank_lv = rMax
        end
    end
    local baseExp = cumulativeHeroExp(cfg, lv, h)
    local curExp = math.max(math.floor(tonumber(h.exp) or 0), 0)
    if lv > 1 and curExp < baseExp then
        h.exp = baseExp + curExp
    else
        h.exp = curExp
    end
    return h
end

-- tambah EXP kumulatif sejak Lv.1 & naikkan level; return jumlah level naik
function HeroAndTeamHandler.addHeroExp(acc, h, exp)
    local cfg = heroCfg(h.base_id)
    local cap = heroLevelCap(acc, h)
    HeroAndTeamHandler.normalizeHeroExp(h)
    h.exp = (tonumber(h.exp) or 0) + math.max(tonumber(exp) or 0, 0)
    local up = 0
    while (h.level or 1) < cap do
        local need = expToNext(cfg, h.level or 1, h)
        if not need then
            break
        end
        local nextTotal = cumulativeHeroExp(cfg, (h.level or 1) + 1, h)
        if h.exp < nextTotal then
            break
        end
        h.level = (h.level or 1) + 1
        up = up + 1
    end
    local curBase = cumulativeHeroExp(cfg, h.level or 1, h)
    if h.exp < curBase then
        h.exp = curBase
    end
    if (h.level or 1) >= cap then
        local need = expToNext(cfg, h.level or 1, h)
        if need then
            h.exp = math.min(h.exp, curBase + need - 1)
        end
    end
    return up
end

local function itemExp(itemId)
    local item = safeRequire("app.config.item")
    local row = item and item.get and item.get(tonumber(itemId) or 0)
    local v = row and tonumber(row.item_value) or 0
    if v <= 0 then
        v = HeroAndTeamHandler.DEFAULT_EXP_ITEM
    end
    return v
end

local function doLevelUp(acc, op, h, materials)
    local exp = 0
    for _, m in ipairs(materials or {}) do
        local num = math.min(tonumber(m.num) or 0, Inv.getItem(acc, m.id))
        if num > 0 then
            exp = exp + itemExp(m.id) * num
            Inv.cost(acc, op, Inv.TYPE_ITEM, m.id, num)
        end
    end
    HeroAndTeamHandler.addHeroExp(acc, h, exp)
    Inv.touchHero(acc, op, h)
end

local function doRankUp(acc, op, h)
    local cfg = heroCfg(h.base_id)
    local rankMax = cfg and cfg.rank_max or 15
    if (h.rank_lv or 0) >= rankMax then
        return false
    end
    local rankCfg = safeRequire("app.config.hero_rank")
    local row = cfg and rankCfg and rankCfg.get and rankCfg.get(cfg.rank_id, (h.rank_lv or 0) + 1)
    if row then
        if (row.level_limit or 0) > (h.level or 1) and not h.is_main then
            return false
        end
        Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_GOLD, row.silver or 0)
        for i = 1, 2 do
            local t, v, s = row["type_" .. i], row["value_" .. i], row["size_" .. i]
            if (t or 0) > 0 and (s or 0) > 0 then
                Inv.cost(acc, op, t, v, s)
            end
        end
    end
    h.rank_lv = (h.rank_lv or 0) + 1
    Inv.touchHero(acc, op, h)
    return true
end

local function heroRequest(handler)
    return function(r, id, msg)
        local acc = G_OfflineDB:getCurrentAccount()
        local heroId = tonumber(msg.id or msg.hero_id) or 0
        local h = acc and getHero(acc, heroId)
        if not h then
            r:reply(id, {ret = RET().RET_ERROR})
            return
        end
        local op = Inv.newOp(acc)
        local reply = handler(acc, op, h, msg)
        if not reply then
            r:reply(id, {ret = RET().RET_ERROR})
            return
        end
        if reply._abortRet then
            r:reply(id, {ret = reply._abortRet})
            return
        end
        HeroAndTeamHandler.syncPower(r, acc, op)
        local dCond = reply._dailyCond
        reply._dailyCond = nil
        if dCond then
            local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
            if okDE and DE and DE.notifyProgress then
                pcall(DE.notifyProgress, r, acc, dCond, 1)
            end
        end
        reply.ret = reply.ret or RET().RET_OK
        r:reply(id, reply)
    end
end

local function notifyDaily(r, acc, cond, delta)
    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
    if okDE and DE and DE.notifyProgress then
        pcall(DE.notifyProgress, r, acc, cond, delta or 1)
    end
end

local onHeroLevelUp = heroRequest(function(acc, op, h, msg)
    doLevelUp(acc, op, h, msg.materials)
    return {_dailyCond = 30201}
end)

local onHeroRankUp = heroRequest(function(acc, op, h, msg)
    if not doRankUp(acc, op, h) then
        return nil
    end
    return {baseID = h.base_id}
end)

local onHeroLevelRankUp = heroRequest(function(acc, op, h, msg)
    doLevelUp(acc, op, h, msg.materials)
    doRankUp(acc, op, h)
    return {baseID = h.base_id, _dailyCond = 30201}
end)

local onHeroStarLevelUp = heroRequest(function(acc, op, h, msg)
    local cfg = heroCfg(h.base_id)
    local limit = cfg and cfg.star_limit or 5
    if limit <= 0 then limit = 5 end
    if (h.star_level or 0) >= limit then
        return nil
    end
    if cfg and (cfg.fragment_id or 0) > 0 then
        Inv.cost(acc, op, Inv.TYPE_FRAGMENT, cfg.fragment_id, HeroAndTeamHandler.STAR_FRAGMENT * ((h.star_level or 0) + 1))
    end
    h.star_level = (h.star_level or 0) + 1
    Inv.touchHero(acc, op, h)
    return {}
end)

local onHeroAwaken = heroRequest(function(acc, op, h, msg)
    local cfg = heroCfg(h.base_id)
    local maxLv = 30
    if cfg then
        local okAO, awakenOpen = pcall(function() return cfg.awaken_open end)
        local okAM, awakenMax = pcall(function() return cfg.awaken_max end)
        local aOpen = okAO and (tonumber(awakenOpen) or 0) or 0
        maxLv = okAM and (tonumber(awakenMax) or 0) or 0
        if aOpen <= 0 or maxLv <= 0 then
            return nil
        end
    end
    if (h.awaken_level or 0) >= maxLv then
        return nil
    end
    Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_GOLD, HeroAndTeamHandler.AWAKEN_GOLD * ((h.awaken_level or 0) + 1))
    h.awaken_level = (h.awaken_level or 0) + 1
    Inv.touchHero(acc, op, h)
    return {}
end)

local onHeroSkillLevelUp = heroRequest(function(acc, op, h, msg)
    local cfg = heroCfg(h.base_id)
    local starLimit = 0
    local skillMax = 5
    if cfg then
        local okSL, sl = pcall(function() return cfg.star_limit end)
        local okSK, sk = pcall(function() return cfg.skill_limt end)
        starLimit = okSL and (tonumber(sl) or 0) or 0
        local skNum = okSK and (tonumber(sk) or 0) or 0
        if skNum > 0 then
            skillMax = skNum
        end
    end
    if starLimit <= 0 then
        starLimit = 15
    end
    local curStar = tonumber(h.star_level) or 0
    if curStar >= starLimit then
        return {_abortRet = RET().RET_ERROR}
    end

    -- Validasi biaya resmi dari hero_skill_cost.lua (cost_type 1 = Fragmen hero, 2 = Buku Surga item 3)
    local okSC, HSC = pcall(require, "app.config.hero_skill_cost")
    local costCfg = (okSC and HSC and HSC.get) and select(2, pcall(HSC.get, h.base_id)) or nil
    local costType = tonumber(msg.cost_type) or 1
    local costMode, costId, costQty = nil, 0, 0
    if costCfg then
        if costType == 2 then
            local okI, itemId = pcall(function() return costCfg.item_id end)
            local okS, needSize = pcall(function() return costCfg.size end)
            costId = okI and (tonumber(itemId) or 0) or 0
            costQty = okS and (tonumber(needSize) or 0) or 0
            if costId <= 0 or costQty <= 0 or Inv.getItem(acc, costId) < costQty then
                return {_abortRet = RET().RET_ITEM_NOT_ENOUGH or RET().RET_ERROR}
            end
            costMode = "item"
        else
            local okF, fragId = pcall(function() return cfg and cfg.fragment_id end)
            local okN, needFrag = pcall(function() return costCfg.fragment_number end)
            costId = okF and (tonumber(fragId) or 0) or 0
            costQty = okN and (tonumber(needFrag) or 0) or 0
            if costId <= 0 or costQty <= 0 or Inv.getFragment(acc, costId) < costQty then
                return {_abortRet = RET().RET_ITEM_NOT_ENOUGH or RET().RET_ERROR}
            end
            costMode = "frag"
        end
    end

    -- Pilih acak 1 dari skill 1 (N.A), 2 (S.A), 3 (A.L) yang memiliki entri valid di hero_skill_level / hero_union + skill_info
    local okHSL, HSL = pcall(require, "app.config.hero_skill_level")
    local okHU, HU = pcall(require, "app.config.hero_union")
    local okSI, SI = pcall(require, "app.config.skill_info")
    local function hasValidSkillInfo(sid)
        sid = tonumber(sid) or 0
        if sid <= 0 then return false end
        if not (okSI and SI and SI.get) then return true end
        local okR, row = pcall(SI.get, sid)
        return okR and row ~= nil
    end

    local candidates = {}
    local curN = tonumber(h.normal_skill_lv) or 0
    local curA = tonumber(h.anger_skill_lv) or 0
    local curU = tonumber(h.unit_skill_lv) or 0
    if okHSL and HSL and HSL.get then
        if curN < skillMax then
            local ok1, r1 = pcall(HSL.get, h.base_id, 1, curN + 1)
            if ok1 and r1 and hasValidSkillInfo(r1.skill_id) then
                table.insert(candidates, {stype = 1, nextLv = curN + 1})
            end
        end
        if curA < skillMax then
            local ok2, r2 = pcall(HSL.get, h.base_id, 2, curA + 1)
            if ok2 and r2 and hasValidSkillInfo(r2.skill_id) then
                table.insert(candidates, {stype = 2, nextLv = curA + 1})
            end
        end
    end
    if okHU and HU and HU.get and curU < skillMax then
        local ok3, r3 = pcall(HU.get, h.base_id, curU + 1)
        if ok3 and r3 and hasValidSkillInfo(r3.skill_id) then
            table.insert(candidates, {stype = 3, nextLv = curU + 1})
        end
    end

    local pick = nil
    if #candidates > 0 then
        pick = candidates[math.random(1, #candidates)]
    elseif not costCfg then
        -- Fallback hanya untuk hero sintetis tanpa config (mis. test unit legacy)
        if curN <= curA then
            pick = {stype = 1, nextLv = curN + 1}
        else
            pick = {stype = 2, nextLv = curA + 1}
        end
    else
        return {_abortRet = RET().RET_ERROR}
    end

    -- Potong bahan hanya setelah semua validasi & kandidat skill terjamin valid
    if costMode == "item" then
        Inv.cost(acc, op, Inv.TYPE_ITEM, costId, costQty)
        h.skill_up_cost_item_num = (tonumber(h.skill_up_cost_item_num) or 0) + costQty
    elseif costMode == "frag" then
        Inv.cost(acc, op, Inv.TYPE_FRAGMENT, costId, costQty)
        h.skill_up_cost_frag_num = (tonumber(h.skill_up_cost_frag_num) or 0) + costQty
    end

    if pick.stype == 1 then
        h.normal_skill_lv = pick.nextLv
    elseif pick.stype == 2 then
        h.anger_skill_lv = pick.nextLv
    else
        h.unit_skill_lv = pick.nextLv
    end
    h.skill_lv1 = h.normal_skill_lv or 0
    h.skill_lv2 = h.anger_skill_lv or 0
    h.skill_lv3 = h.unit_skill_lv or 0
    h.star_level = math.min(curStar + 1, starLimit)
    Inv.touchHero(acc, op, h)
    return {hero_id = h.id, skill_type = pick.stype, skill_level = pick.nextLv, awards = {}}
end)

-- -----------------------------------------------------------------------------
-- Equipment
-- -----------------------------------------------------------------------------
local function findEquipSlot(acc, equipId)
    for pos, worn in pairs(equipSlotsOf(acc)) do
        for slot, eid in pairs(worn) do
            if tonumber(eid) == equipId then
                return tonumber(pos), tonumber(slot)
            end
        end
    end
    return 0, 0
end

local function onAddFightEquipment(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local pos = math.floor(tonumber(msg.pos) or 0)
    if not acc or pos < 1 or pos > 6 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local eqList = equipmentsOf(acc)
    local slots = equipSlotsOf(acc)
    local resp = {}
    for _, p in ipairs(msg.equip_param or {}) do
        local slot = math.floor(tonumber(p.slot) or 0)
        local eid = tonumber(p.id) or 0
        if slot >= 1 and slot <= HeroAndTeamHandler.EQUIP_SLOTS and eqList[tostring(eid)] then
            local oldPos, oldSlot = findEquipSlot(acc, eid)
            if oldPos > 0 then
                slots[tostring(oldPos)][tostring(oldSlot)] = nil
            end
            slots[tostring(pos)] = slots[tostring(pos)] or {}
            local oldId = tonumber(slots[tostring(pos)][tostring(slot)]) or 0
            slots[tostring(pos)][tostring(slot)] = eid
            table.insert(resp, {slot = slot, id = eid, old_id = oldId, old_pos = oldPos, old_slot = oldSlot})
        end
    end
    if #resp == 0 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    HeroAndTeamHandler.syncPower(r, acc, Inv.newOp(acc))
    r:reply(id, {ret = RET().RET_OK, pos = pos, equip_param = resp})
end

local function onClearFightEquipment(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local pos, slot = math.floor(tonumber(msg.pos) or 0), math.floor(tonumber(msg.slot) or 0)
    local worn = acc and equipSlotsOf(acc)[tostring(pos)]
    local oldId = worn and tonumber(worn[tostring(slot)]) or 0
    if oldId == 0 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    worn[tostring(slot)] = nil
    HeroAndTeamHandler.syncPower(r, acc, Inv.newOp(acc))
    r:reply(id, {ret = RET().RET_OK, pos = pos, slot = slot, old_id = oldId})
end

local function upgradeEquip(acc, op, e, times)
    local cap = ((acc.role and acc.role.level) or 1) * HeroAndTeamHandler.EQUIP_LEVEL_PER_ROLE
    local done = 0
    for _ = 1, times do
        if (e.level or 1) >= cap then
            break
        end
        local cost = HeroAndTeamHandler.EQUIP_UPGRADE_GOLD * (e.level or 1)
        if Inv.getCurrency(acc, Inv.RES_GOLD) < cost then
            break
        end
        Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_GOLD, cost)
        e.money = (e.money or 0) + cost
        e.level = (e.level or 1) + 1
        done = done + 1
    end
    if done > 0 then
        Inv.touchEquipment(acc, op, e)
    end
    return done
end

local function onUpgradeEquipment(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local e = acc and equipmentsOf(acc)[tostring(tonumber(msg.id) or 0)]
    if not e then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local op = Inv.newOp(acc)
    local done = upgradeEquip(acc, op, e, math.max(math.floor(tonumber(msg.times) or 1), 1))
    if done == 0 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    HeroAndTeamHandler.syncPower(r, acc, op)
    notifyDaily(r, acc, 40103, done)
    r:reply(id, {ret = RET().RET_OK, times = done, crit_times = 0, break_reason = 0, level = e.level, crits = {}, save_money = 0})
end

local function onSuperUpgradeEquipment(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local pos = math.floor(tonumber(msg.pos) or 0)
    local worn = acc and equipSlotsOf(acc)[tostring(pos)]
    if not worn then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local op = Inv.newOp(acc)
    local eqList = equipmentsOf(acc)
    local total = 0
    for s = 1, HeroAndTeamHandler.EQUIP_SLOTS do
        local e = eqList[tostring(worn[tostring(s)] or 0)]
        if e then
            total = total + upgradeEquip(acc, op, e, 999)
        end
    end
    if total == 0 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    HeroAndTeamHandler.syncPower(r, acc, op)
    notifyDaily(r, acc, 40103, total)
    r:reply(id, {ret = RET().RET_OK, crits = {}, save_money = 0, critss = {}})
end

local function onRefineEquipment(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local e = acc and equipmentsOf(acc)[tostring(tonumber(msg.id) or 0)]
    if not e then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local op = Inv.newOp(acc)
    local used = {}
    for _, it in ipairs(msg.item or {}) do
        local num = math.min(tonumber(it.num) or 0, Inv.getItem(acc, it.id))
        if num > 0 then
            Inv.cost(acc, op, Inv.TYPE_ITEM, it.id, num)
            table.insert(used, {id = it.id, num = num})
        end
    end
    local steps = (tonumber(msg.type) == 2) and 5 or 1
    e.r_level = (e.r_level or 0) + steps
    e.r_exp = 0
    Inv.touchEquipment(acc, op, e)
    HeroAndTeamHandler.syncPower(r, acc, op)
    notifyDaily(r, acc, 40106, steps)
    r:reply(id, {ret = RET().RET_OK, r_level = e.r_level, r_exp = 0, sub_item = used})
end

-- -----------------------------------------------------------------------------
-- Promosi / Officer Level Up (30870) & Function Manual / Naikkan Stat (36342)
-- -----------------------------------------------------------------------------
local function onUpOfficerLevel(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    acc.role = acc.role or {}
    local curLv = math.floor(tonumber(acc.role.officer_level) or 0)
    local OfficialRank = safeRequire("app.config.official_rank")
    local cfg = OfficialRank and OfficialRank.get and OfficialRank.get(curLv) or nil
    local nextCfg = OfficialRank and OfficialRank.get and OfficialRank.get(curLv + 1) or nil
    if OfficialRank and OfficialRank.get and not nextCfg then
        r:reply(id, {ret = RET().RET_ERROR, level = curLv})
        return
    end
    local op = Inv.newOp(acc)
    if cfg then
        for i = 1, 2 do
            local t = tonumber(cfg["type_" .. i]) or 0
            local v = tonumber(cfg["value_" .. i]) or 0
            local s = tonumber(cfg["size_" .. i]) or 0
            if t > 0 and v > 0 and s > 0 then
                local have = Inv.getAmount(acc, t, v)
                local spend = math.min(have, s)
                if spend > 0 then
                    Inv.cost(acc, op, t, v, spend)
                end
            end
        end
    end
    acc.role.officer_level = curLv + 1
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, level = acc.role.officer_level})
end

local function buildFuncManualList(acc)
    local list = {}
    local fmCfg = safeRequire("app.config.function_manual")
    local ftCfg = safeRequire("app.config.function_task")
    if not fmCfg or not fmCfg.length then
        return list
    end
    acc.modules = acc.modules or {}
    local awarded = acc.modules.func_manual_awarded or {}
    local roleLv = tonumber(acc.role and acc.role.level) or 1
    local tasksByFunc = {}
    if ftCfg and ftCfg.length then
        for i = 1, ftCfg.length() do
            local t = ftCfg.indexOf(i)
            if t then
                tasksByFunc[t.id] = tasksByFunc[t.id] or {}
                local val = 0
                if roleLv >= (tonumber(t.level) or 1) then
                    val = (tonumber(t.tag_2) == 1) and 1 or (tonumber(t.task_value_1) or 1)
                end
                table.insert(tasksByFunc[t.id], {
                    task_type = tonumber(t.task_type) or 0,
                    task_value = val,
                })
            end
        end
    end
    for i = 1, fmCfg.length() do
        local row = fmCfg.indexOf(i)
        if row then
            table.insert(list, {
                functionId = row.id,
                tasks = tasksByFunc[row.id] or {},
                is_award = awarded[tostring(row.id)] == true,
            })
        end
    end
    return list
end

local function onGetFuncManualInfo(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR, func_manuals = {}})
        return
    end
    r:reply(id, {
        ret = RET().RET_OK,
        func_manuals = buildFuncManualList(acc),
    })
end

local function onGetFuncManualAward(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local funcId = math.floor(tonumber(msg.funcId) or 0)
    if not acc or funcId <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, funcId = funcId, awards = {}})
        return
    end
    acc.modules = acc.modules or {}
    acc.modules.func_manual_awarded = acc.modules.func_manual_awarded or {}
    local awards = {}
    if not acc.modules.func_manual_awarded[tostring(funcId)] then
        acc.modules.func_manual_awarded[tostring(funcId)] = true
        local fmCfg = safeRequire("app.config.function_manual")
        local row = fmCfg and fmCfg.get and fmCfg.get(funcId) or nil
        if row then
            for i = 1, 2 do
                local t = tonumber(row["rewardtype_" .. i]) or 0
                local v = tonumber(row["rewardvalue_" .. i]) or 0
                local s = tonumber(row["size_" .. i]) or 0
                if t > 0 and v > 0 and s > 0 then
                    table.insert(awards, {type = t, value = v, size = s})
                end
            end
        end
        if #awards > 0 then
            local op = Inv.newOp(acc)
            Inv.addAwards(acc, op, awards)
            Inv.flush(r, op)
        end
        save(acc)
    end
    r:reply(id, {ret = RET().RET_OK, funcId = funcId, awards = awards})
end

-- -----------------------------------------------------------------------------
-- Builder data login (dipakai LoginHandler.pushInitialData)
-- -----------------------------------------------------------------------------
function HeroAndTeamHandler.buildEquipments(acc)
    local list = {}
    for _, e in pairs(equipmentsOf(acc)) do
        table.insert(list, Inv.buildEquipment(acc, e))
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function HeroAndTeamHandler.buildBattleResource(acc)
    local list = {}
    for pos, worn in pairs(equipSlotsOf(acc)) do
        for slot, eid in pairs(worn) do
            table.insert(list, {pos = tonumber(pos), id = tonumber(eid), flag = 1, slot = tonumber(slot)})
        end
    end
    -- Batch 8 / Plan 22: Silkbag terpasang (BattleResourceConst.TYPE_SILKBAG = 5) agar tidak
    -- tampak terlepas setelah relogin. Sumber: collection.silkbag_equip["pos:index"] = silkbagId
    local c = acc.modules and acc.modules.collection
    if type(c) == "table" and type(c.silkbag_equip) == "table" then
        for key, sid in pairs(c.silkbag_equip) do
            local p, i = string.match(tostring(key), "^(%d+):(%d+)$")
            local id = tonumber(sid) or 0
            if p and id ~= 0 then
                table.insert(list, {pos = tonumber(p), id = id, flag = 5, slot = tonumber(i)})
            end
        end
    end
    table.sort(list, function(a, b)
        if a.pos ~= b.pos then
            return a.pos < b.pos
        end
        if a.flag ~= b.flag then
            return a.flag < b.flag
        end
        return a.slot < b.slot
    end)
    return list
end

-- =============================================================================
-- PLAN FIX 18: HeroAscension, EquipmentAwaken, GoldenMap, Instrument, Keepsake
-- Semua handler baru dimasukkan ke tabel P18 agar aman dari batas 60 upvalue LuaJIT.
-- =============================================================================
local P18 = {}

local function safeCfgField(row, key, def)
    if not row then return def end
    local ok, v = pcall(function() return row[key] end)
    if ok and v ~= nil then return v end
    return def
end

local function safeCfgNum(row, key, def)
    return tonumber(safeCfgField(row, key, def or 0)) or (def or 0)
end

local function findAscensionRow(realmId, period)
    local cfg = safeRequire("app.config.hero_ascension")
    if not cfg then return nil end
    if cfg.get then
        local ok, row = pcall(cfg.get, realmId, period)
        if ok and row then return row end
    end
    if cfg.length then
        for i = 1, cfg.length() do
            local row = cfg.indexOf(i)
            if row and safeCfgNum(row, "realm_id", -1) == realmId and safeCfgNum(row, "period", -1) == period then
                return row
            end
        end
    end
    return nil
end

local function stepAscension(acc, op, h, steps)
    local done = 0
    local lastUpType = 1
    for _ = 1, steps do
        local realmId = tonumber(h.ascension_id) or 0
        local period = tonumber(h.ascensionId_period) or 0
        local row = findAscensionRow(realmId, period)
        if not row then break end
        local upType = safeCfgNum(row, "up_type", 1)
        for k = 1, 2 do
            local ty = safeCfgNum(row, "type" .. k, 0)
            local val = safeCfgNum(row, "value" .. k, 0)
            local sz = safeCfgNum(row, "size" .. k, 0)
            if ty > 0 and sz > 0 then
                Inv.cost(acc, op, ty, val, sz)
            end
        end
        if upType == 2 or period >= 8 then
            if findAscensionRow(realmId + 1, 0) then
                h.ascension_id = realmId + 1
                h.ascensionId_period = 0
            else
                h.ascension_id = realmId + 1
                h.ascensionId_period = 0
            end
        else
            h.ascensionId_period = period + 1
        end
        lastUpType = upType
        done = done + 1
        if steps == 9 and (upType == 2 or period >= 8) then
            break
        end
    end
    return done, lastUpType
end

function P18.onHeroAscension(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local h = acc and getHero(acc, tonumber(msg.hero_id) or 0) or nil
    if not acc or not h then
        r:reply(id, {ret = RET().RET_ERROR, op = 0})
        return
    end
    local op = Inv.newOp(acc)
    local done, upType = stepAscension(acc, op, h, 1)
    if done <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, op = 0})
        return
    end
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, op = upType})
end

function P18.onHeroFastAscension(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local h = acc and getHero(acc, tonumber(msg.hero_id) or 0) or nil
    if not acc or not h then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local op = Inv.newOp(acc)
    local done = stepAscension(acc, op, h, 9)
    if done <= 0 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK})
end

function P18.onHeroFiveAscension(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local h = acc and getHero(acc, tonumber(msg.hero_id) or 0) or nil
    if not acc or not h then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local op = Inv.newOp(acc)
    local done = stepAscension(acc, op, h, 5)
    if done <= 0 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK})
end

-- Equipment Awaken (30820) & GoldenMap (38150/38152/38154)
function P18.onEquipmentAwaken(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local eqId = tonumber(msg.id) or 0
    local eqList = acc and equipmentsOf(acc) or nil
    local e = eqList and eqList[tostring(eqId)] or nil
    if not acc or not e then
        r:reply(id, {ret = RET().RET_ERROR, id = eqId})
        return
    end
    local eqCfgMod = safeRequire("app.config.equipment")
    local curCfg = eqCfgMod and eqCfgMod.get and eqCfgMod.get(tonumber(e.base_id) or 0) or nil
    local nextId = safeCfgNum(curCfg, "awaken_id", 0)
    if nextId <= 0 or not (eqCfgMod and eqCfgMod.get and eqCfgMod.get(nextId)) then
        r:reply(id, {ret = RET().RET_ERROR, id = eqId})
        return
    end
    local op = Inv.newOp(acc)
    e.awaken_materials = type(e.awaken_materials) == "table" and e.awaken_materials or {}
    for _, mat in ipairs(msg.materials or {}) do
        local ty = tonumber(mat.type) or 0
        local val = tonumber(mat.value) or 0
        local sz = tonumber(mat.size) or 0
        if ty > 0 and sz > 0 then
            Inv.cost(acc, op, ty, val, sz)
            table.insert(e.awaken_materials, {type = ty, value = val, size = sz})
        end
    end
    local eqMatNum = tonumber(msg.eq_material_num) or 0
    if eqMatNum > 0 then
        e.awaken_eq_materials = (tonumber(e.awaken_eq_materials) or 0) + eqMatNum
    end
    local delIds = {}
    for _, midEq in ipairs(msg.material_equipment or {}) do
        local midNum = tonumber(midEq) or 0
        if midNum > 0 and midNum ~= eqId and eqList[tostring(midNum)] then
            eqList[tostring(midNum)] = nil
            table.insert(delIds, midNum)
        end
    end
    e.base_id = nextId
    Inv.touchEquipment(acc, op, e)
    HeroAndTeamHandler.syncPower(r, acc, op)
    if #delIds > 0 and MessageIDConst.ID_S2C_OpObject then
        r:push(MessageIDConst.ID_S2C_OpObject, {user_id = acc.uid, equipment = {delete = delIds}})
    end
    r:reply(id, {ret = RET().RET_OK, id = eqId})
end

local function goldenMapOf(acc)
    acc.modules = acc.modules or {}
    if type(acc.modules.golden_map) ~= "table" then
        acc.modules.golden_map = {}
    end
    return acc.modules.golden_map
end

function P18.onGetGoldenMapInfo(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR, goldens = {}})
        return
    end
    local gm = goldenMapOf(acc)
    local list = {}
    for k, lv in pairs(gm) do
        local gid = tonumber(k) or 0
        local lvl = tonumber(lv) or 0
        if gid > 0 and lvl > 0 then
            table.insert(list, {id = gid, level = lvl})
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    r:reply(id, {ret = RET().RET_OK, goldens = list})
end

function P18.onGoldenMapActive(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local mapId = tonumber(msg.id) or 0
    if not acc or mapId <= 0 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local gmCfg = safeRequire("app.config.equipment_golden_map")
    local row = gmCfg and gmCfg.get and gmCfg.get(mapId) or nil
    local op = Inv.newOp(acc)
    if row then
        local ty = safeCfgNum(row, "type_1", 0)
        local val = safeCfgNum(row, "value_1", 0)
        local sz = safeCfgNum(row, "size_1", 0)
        if ty > 0 and sz > 0 then Inv.cost(acc, op, ty, val, sz) end
    end
    local gm = goldenMapOf(acc)
    gm[tostring(mapId)] = math.max(tonumber(gm[tostring(mapId)]) or 0, 1)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, golden = {id = mapId, level = gm[tostring(mapId)]}})
end

function P18.onUpgradeGoldenMapLevel(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local mapId = tonumber(msg.id) or 0
    if not acc or mapId <= 0 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local gmCfg = safeRequire("app.config.equipment_golden_map")
    local row = gmCfg and gmCfg.get and gmCfg.get(mapId) or nil
    local maxLv = math.max(safeCfgNum(row, "level_max", 10), 1)
    local op = Inv.newOp(acc)
    if row then
        local ty = safeCfgNum(row, "type_1", 0)
        local val = safeCfgNum(row, "value_1", 0)
        local sz = safeCfgNum(row, "size_1", 0)
        if ty > 0 and sz > 0 then Inv.cost(acc, op, ty, val, sz) end
    end
    local gm = goldenMapOf(acc)
    local cur = tonumber(gm[tostring(mapId)]) or 0
    local nextLv = math.min(cur + 1, maxLv)
    gm[tostring(mapId)] = nextLv
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, golden = {id = mapId, level = nextLv}})
end

-- Instrument / Artefak (31243..31298 & InstrumentEquip 40240..40256)
local function instrumentsOf(acc)
    acc.modules = acc.modules or {}
    if type(acc.modules.instruments) ~= "table" then
        acc.modules.instruments = {list = {}}
    end
    acc.modules.instruments.list = type(acc.modules.instruments.list) == "table" and acc.modules.instruments.list or {}
    return acc.modules.instruments.list
end

function HeroAndTeamHandler.buildInstruments(acc)
    local list = {}
    for _, inst in pairs(instrumentsOf(acc)) do
        if type(inst) == "table" then
            local bid = tonumber(inst.base_id or inst.id) or 0
            local iid = tonumber(inst.id) or bid
            local n = tonumber(inst.num) or 1
            if bid > 0 and n > 0 then
                table.insert(list, {id = iid, base_id = bid, num = n})
            end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

local function heroAtPos(acc, pos)
    local f = formationOf(acc)
    local hid = tonumber(f.hero_ids[pos]) or 0
    if hid <= 0 then return nil end
    return getHero(acc, hid)
end

function P18.onAddFightInstrument(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local pos = math.floor(tonumber(msg.pos) or 0)
    local h = acc and heroAtPos(acc, pos) or nil
    if not acc or not h then
        r:reply(id, {ret = RET().RET_ERROR, pos = pos, instrument_id = 0, old_id = 0})
        return
    end
    local hCfg = heroCfg(h.base_id)
    local instBaseId = safeCfgNum(hCfg, "instrument_id", tonumber(h.base_id) or 0)
    h.instrument_active = 1
    h.instrument_lv = math.max(tonumber(h.instrument_lv) or 0, 1)
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, pos = pos, instrument_id = instBaseId, old_id = 0})
end

function P18.onClearFightInstrument(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local pos = math.floor(tonumber(msg.pos) or 0)
    local h = acc and heroAtPos(acc, pos) or nil
    if not acc or not h then
        r:reply(id, {ret = RET().RET_ERROR, pos = pos, old_id = 0})
        return
    end
    local hCfg = heroCfg(h.base_id)
    local instBaseId = safeCfgNum(hCfg, "instrument_id", 0)
    h.instrument_active = 0
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, pos = pos, old_id = instBaseId})
end

function P18.onInstrumentUpLevel(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local h = acc and getHero(acc, tonumber(msg.hero_id) or 0) or nil
    if not acc or not h then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local nextLv = (tonumber(h.instrument_lv) or 0) + 1
    local lvCfg = safeRequire("app.config.instrument_level")
    local op = Inv.newOp(acc)
    if lvCfg and lvCfg.length then
        for i = 1, lvCfg.length() do
            local row = lvCfg.indexOf(i)
            if row and safeCfgNum(row, "level", -1) == nextLv then
                local ct = safeCfgNum(row, "cost_type", 0)
                local cv = safeCfgNum(row, "cost_id", 0)
                local cs = safeCfgNum(row, "cost_size", 0)
                local silver = safeCfgNum(row, "cost_silver", 0)
                if ct > 0 and cs > 0 then Inv.cost(acc, op, ct, cv, cs) end
                if silver > 0 then Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_GOLD, silver) end
                break
            end
        end
    end
    h.instrument_active = 1
    h.instrument_lv = nextLv
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK})
end

function P18.onInstrumentStarLevelUp(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local iid = tonumber(msg.instrument_id) or 0
    local insts = instrumentsOf(acc)
    for _, inst in pairs(insts) do
        if tonumber(inst.id) == iid or tonumber(inst.base_id) == iid then
            inst.star = (tonumber(inst.star) or 0) + 1
            break
        end
    end
    HeroAndTeamHandler.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK})
end

function P18.onInstrumentUpLimitLevel(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    if not acc then r:reply(id, {ret = RET().RET_ERROR}) return end
    HeroAndTeamHandler.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK})
end

function P18.onInstrumentLimitLvPutRes(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local pos = tonumber(msg.pos) or 0
    if not acc then r:reply(id, {ret = RET().RET_ERROR, pos = pos}) return end
    local op = Inv.newOp(acc)
    for _, it in ipairs(msg.sub_item or {}) do
        local iid = tonumber(it.id) or 0
        local num = tonumber(it.num) or 0
        if iid > 0 and num > 0 then Inv.cost(acc, op, Inv.TYPE_ITEM, iid, num) end
    end
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, pos = pos})
end

function P18.onInstrumentRecycle(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    if not acc then r:reply(id, {ret = RET().RET_ERROR, awards = {}}) return end
    local insts = instrumentsOf(acc)
    local delIds = {}
    local updList = {}
    local totalSilver = 0
    for _, rec in ipairs(msg.instruments or {}) do
        local bid = tonumber(rec.base_id) or 0
        local cnt = math.max(tonumber(rec.num) or 1, 1)
        for k, inst in pairs(insts) do
            if tonumber(inst.base_id) == bid then
                local curN = tonumber(inst.num) or 1
                if curN <= cnt then
                    table.insert(delIds, tonumber(inst.id) or bid)
                    insts[k] = nil
                else
                    inst.num = curN - cnt
                    table.insert(updList, {id = tonumber(inst.id) or bid, base_id = bid, num = inst.num})
                end
                totalSilver = totalSilver + cnt * 5000
                break
            end
        end
    end
    local awards = {}
    if totalSilver > 0 then
        table.insert(awards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = totalSilver})
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    if (#delIds > 0 or #updList > 0) and MessageIDConst.ID_S2C_OpObject then
        local opInst = {}
        if #delIds > 0 then opInst.delete = delIds end
        if #updList > 0 then opInst.update = updList end
        r:push(MessageIDConst.ID_S2C_OpObject, {user_id = acc.uid, instrument = opInst})
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards})
end

function P18.onInstrumentReborn(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.hero_id) or 0
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then
        r:reply(id, {ret = RET().RET_ERROR, hero_id = hid, awards = {}})
        return
    end
    local prevLv = tonumber(h.instrument_lv) or 0
    h.instrument_lv = 0
    h.inBreakStre = {}
    h.inUpgradeInfo = nil
    local awards = prevLv > 0 and {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = prevLv * 5000}} or {}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, hero_id = hid, awards = awards})
end

function P18.onInstrumentBreak(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.heroID) or 0
    local bid = tonumber(msg.breakID) or 1
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then
        r:reply(id, {ret = RET().RET_ERROR, heroID = hid, breakID = bid})
        return
    end
    local op = Inv.newOp(acc)
    for _, a in ipairs(msg.awards or {}) do
        if (tonumber(a.type) or 0) > 0 and (tonumber(a.size) or 0) > 0 then
            Inv.cost(acc, op, a.type, a.value, a.size)
        end
    end
    h.inBreakStre = type(h.inBreakStre) == "table" and h.inBreakStre or {}
    local exists = false
    for _, v in ipairs(h.inBreakStre) do
        if tonumber(v) == bid then exists = true break end
    end
    if not exists then table.insert(h.inBreakStre, bid) end
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, heroID = hid, breakID = bid})
end

function P18.onInstrumentUpgradeGold(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.heroID) or 0
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then
        r:reply(id, {ret = RET().RET_ERROR, heroID = hid, upgradeGoldLv = 0})
        return
    end
    local op = Inv.newOp(acc)
    for _, list in ipairs({msg.choose_awards1 or {}, msg.choose_awards2 or {}}) do
        for _, a in ipairs(list) do
            if (tonumber(a.type) or 0) > 0 and (tonumber(a.size) or 0) > 0 then
                Inv.cost(acc, op, a.type, a.value, a.size)
            end
        end
    end
    h.inUpgradeInfo = type(h.inUpgradeInfo) == "table" and h.inUpgradeInfo or {inUpgradeGoldLv = 0, inUpgradeGoldCost = {}}
    h.inUpgradeInfo.inUpgradeGoldLv = (tonumber(h.inUpgradeInfo.inUpgradeGoldLv) or 0) + 1
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, heroID = hid, upgradeGoldLv = h.inUpgradeInfo.inUpgradeGoldLv})
end

local function makeInstEquip(acc, slot, color, star)
    acc.modules.inst_eq_seq = (tonumber(acc.modules.inst_eq_seq) or 0) + 1
    local eid = (tonumber(acc.uid) or 1) * 10000 + 6000 + acc.modules.inst_eq_seq
    return {
        slot = slot,
        color = color or 5,
        star = star or 1,
        base_attr = {{Key = 1, Value = 1200 * (star or 1)}},
        special_attr = {},
        is_power_higher = 1,
        id = eid,
        is_wear_flag = false,
        special_all_attr = {},
    }
end

function P18.onInstrumentEquipActive(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.hero_id) or 0
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then r:reply(id, {ret = RET().RET_ERROR, hero_id = hid}) return end
    h.instrument_equip_draw_level = math.max(tonumber(h.instrument_equip_draw_level) or 0, 1)
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, hero_id = hid})
end

function P18.onInstrumentEquipDraw(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.hero_id) or 0
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then r:reply(id, {ret = RET().RET_ERROR, hero_id = hid}) return end
    local slot = ((tonumber(acc.modules.inst_eq_seq) or 0) % 4) + 1
    h.instrument_equip_new = makeInstEquip(acc, slot, 5, 1)
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, hero_id = hid})
end

function P18.onInstrumentEquipAutoDraw(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.hero_id) or 0
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then r:reply(id, {ret = RET().RET_ERROR, hero_id = hid, is_stop = true, awards = {}}) return end
    local slot = ((tonumber(acc.modules.inst_eq_seq) or 0) % 4) + 1
    h.instrument_equip_new = makeInstEquip(acc, slot, math.max(tonumber(msg.limit_color) or 5, 5), math.max(tonumber(msg.limit_star) or 1, 1))
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, hero_id = hid, is_stop = true, awards = {}})
end

function P18.onInstrumentEquipDrawUpLevel(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.hero_id) or 0
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then r:reply(id, {ret = RET().RET_ERROR, hero_id = hid}) return end
    h.instrument_equip_draw_level = (tonumber(h.instrument_equip_draw_level) or 1) + 1
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, hero_id = hid})
end

function P18.onInstrumentEquipReplace(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.hero_id) or 0
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h or type(h.instrument_equip_new) ~= "table" then
        r:reply(id, {ret = RET().RET_ERROR, hero_id = hid, is_decompose_old_equip = false, awards = {}})
        return
    end
    local ne = h.instrument_equip_new
    ne.is_wear_flag = true
    h.instrument_equip_list = type(h.instrument_equip_list) == "table" and h.instrument_equip_list or {}
    local replaced = false
    for i, cur in ipairs(h.instrument_equip_list) do
        if cur.slot == ne.slot then
            h.instrument_equip_list[i] = ne
            replaced = true
            break
        end
    end
    if not replaced then table.insert(h.instrument_equip_list, ne) end
    h.instrument_equip_new = nil
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, hero_id = hid, is_decompose_old_equip = msg.is_decompose_old_equip == true, awards = {}})
end

function P18.onInstrumentEquipDecompose(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.hero_id) or 0
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then r:reply(id, {ret = RET().RET_ERROR, hero_id = hid, awards = {}}) return end
    h.instrument_equip_new = nil
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 5000}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.touchHero(acc, op, h)
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, hero_id = hid, awards = awards})
end

function P18.onInstrumentEquipResonanceActive(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.hero_id) or 0
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then r:reply(id, {ret = RET().RET_ERROR, hero_id = hid, old_level = 0, new_level = 0}) return end
    local oldLv = tonumber(h.instrument_equip_resonance_level) or 0
    local newLv = oldLv + 1
    h.instrument_equip_resonance_level = newLv
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, hero_id = hid, old_level = oldLv, new_level = newLv})
end

function P18.onInstrumentEquipReborn(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.hero_id) or 0
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then r:reply(id, {ret = RET().RET_ERROR, hero_id = hid, awards = {}}) return end
    h.instrument_equip_draw_level = 0
    h.instrument_equip_resonance_level = 0
    h.instrument_equip_list = {}
    h.instrument_equip_new = nil
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, hero_id = hid, awards = {}})
end

function P18.onInstrumentEquipExchange(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local lid = tonumber(msg.left_hero_id) or 0
    local rid = tonumber(msg.right_hero_id) or 0
    local lh = acc and getHero(acc, lid) or nil
    local rh = acc and getHero(acc, rid) or nil
    if not acc or not lh or not rh then
        r:reply(id, {ret = RET().RET_ERROR, left_hero_id = lid, right_hero_id = rid})
        return
    end
    lh.instrument_equip_list, rh.instrument_equip_list = rh.instrument_equip_list or {}, lh.instrument_equip_list or {}
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, lh)
    Inv.touchHero(acc, op, rh)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, left_hero_id = lid, right_hero_id = rid})
end

-- Keepsake / Pusaka / Jimat (34001..34027)
local function keepsakeState(acc)
    acc.modules = acc.modules or {}
    if type(acc.modules.keepsakes) ~= "table" then
        acc.modules.keepsakes = {list = {}, suits = {}, next_suit = 1}
    end
    local st = acc.modules.keepsakes
    st.list = type(st.list) == "table" and st.list or {}
    st.suits = type(st.suits) == "table" and st.suits or {}
    st.next_suit = tonumber(st.next_suit) or 1
    return st
end

local function buildOneKeepsake(ks)
    return {
        id = tonumber(ks.id) or 0,
        base_id = tonumber(ks.base_id) or 0,
        hero_id = tonumber(ks.hero_id) or 0,
        level = tonumber(ks.level) or 0,
        exp = tonumber(ks.exp) or 0,
        lock_status = ks.lock_status == true,
        main_attrs = type(ks.main_attrs) == "table" and ks.main_attrs or {{Key = 101, Value = 500}},
        sub_attrs = type(ks.sub_attrs) == "table" and ks.sub_attrs or {},
        suit_ids = type(ks.suit_ids) == "table" and ks.suit_ids or {},
        time_stamp = tonumber(ks.time_stamp) or 0,
        refines = type(ks.refines) == "table" and ks.refines or {},
    }
end

local function buildOneKeepsakeSuit(s)
    return {
        suit_id = tonumber(s.suit_id) or 0,
        suit_name = tostring(s.suit_name or ""),
        equip_pos = tostring(s.equip_pos or "0-0-0-0"),
        hero_id = tonumber(s.hero_id) or 0,
        is_favor = s.is_favor == true,
        favor_time = tonumber(s.favor_time) or 0,
        soul_card_id = tonumber(s.soul_card_id) or 0,
    }
end

function HeroAndTeamHandler.buildKeepsakes(acc)
    local st = keepsakeState(acc)
    local list = {}
    for _, ks in pairs(st.list) do
        if type(ks) == "table" and (tonumber(ks.id) or 0) > 0 then
            table.insert(list, buildOneKeepsake(ks))
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function HeroAndTeamHandler.buildKeepsakeSuits(acc)
    local st = keepsakeState(acc)
    local list = {}
    for _, s in pairs(st.suits) do
        if type(s) == "table" and (tonumber(s.suit_id) or 0) > 0 then
            table.insert(list, buildOneKeepsakeSuit(s))
        end
    end
    table.sort(list, function(a, b) return a.suit_id < b.suit_id end)
    return list
end

local function parseEquipPos(str)
    local res = {0, 0, 0, 0}
    local idx = 1
    for part in string.gmatch(tostring(str or "0-0-0-0"), "[^%-]+") do
        if idx <= 4 then
            res[idx] = tonumber(part) or 0
            idx = idx + 1
        end
    end
    return res
end

local function formatEquipPos(arr)
    return string.format("%d-%d-%d-%d", arr[1] or 0, arr[2] or 0, arr[3] or 0, arr[4] or 0)
end

local function pushOpKeepsake(r, acc, ins, upd, del)
    if not MessageIDConst.ID_S2C_OpObject then return end
    local sec = {}
    if ins and #ins > 0 then sec.insert = ins end
    if upd and #upd > 0 then sec.update = upd end
    if del and #del > 0 then sec.delete = del end
    if next(sec) then
        r:push(MessageIDConst.ID_S2C_OpObject, {user_id = acc.uid, keepsake = sec})
    end
end

local function pushOpKeepsakeSuit(r, acc, ins, upd, del)
    if not MessageIDConst.ID_S2C_OpObject then return end
    local sec = {}
    if ins and #ins > 0 then sec.insert = ins end
    if upd and #upd > 0 then sec.update = upd end
    if del and #del > 0 then sec.delete = del end
    if next(sec) then
        r:push(MessageIDConst.ID_S2C_OpObject, {user_id = acc.uid, keepsake_suit = sec})
    end
end

function P18.onKeepsakeEquip(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local kid = tonumber(msg.id) or 0
    local hid = tonumber(msg.hero_id) or 0
    local slot0 = math.floor(tonumber(msg.slot) or 0) -- 0..3
    local slotIdx = math.min(math.max(slot0 + 1, 1), 4)
    local st = acc and keepsakeState(acc) or nil
    local ks = st and st.list[tostring(kid)] or nil
    local h = acc and getHero(acc, hid) or nil
    if not acc or not ks or not h then
        r:reply(id, {ret = RET().RET_ERROR, id = kid, hero_id = hid, slot = slot0})
        return
    end
    local op = Inv.newOp(acc)
    local updKs = {}
    -- Lepas dari hero lama jika sebelumnya dipakai hero lain
    if (tonumber(ks.hero_id) or 0) > 0 and tonumber(ks.hero_id) ~= hid then
        local prevH = getHero(acc, ks.hero_id)
        if prevH then
            prevH.keepsake = type(prevH.keepsake) == "table" and prevH.keepsake or {equip_pos = "0-0-0-0", suit_id = 0}
            local arr = parseEquipPos(prevH.keepsake.equip_pos)
            for i = 1, 4 do
                if arr[i] == kid then arr[i] = 0 end
            end
            prevH.keepsake.equip_pos = formatEquipPos(arr)
            Inv.touchHero(acc, op, prevH)
        end
    end
    h.keepsake = type(h.keepsake) == "table" and h.keepsake or {equip_pos = "0-0-0-0", suit_id = 0}
    local arr = parseEquipPos(h.keepsake.equip_pos)
    local oldKid = arr[slotIdx] or 0
    if oldKid > 0 and oldKid ~= kid then
        local oldKs = st.list[tostring(oldKid)]
        if oldKs then
            oldKs.hero_id = 0
            table.insert(updKs, buildOneKeepsake(oldKs))
        end
    end
    arr[slotIdx] = kid
    h.keepsake.equip_pos = formatEquipPos(arr)
    ks.hero_id = hid
    table.insert(updKs, buildOneKeepsake(ks))
    Inv.touchHero(acc, op, h)
    pushOpKeepsake(r, acc, nil, updKs, nil)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, id = kid, hero_id = hid, slot = slot0})
end

function P18.onKeepsakeClear(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local hid = tonumber(msg.hero_id) or 0
    local clearAll = msg.clear_all == true
    local slot0 = math.floor(tonumber(msg.slot) or 0)
    local h = acc and getHero(acc, hid) or nil
    if not acc or not h then
        r:reply(id, {ret = RET().RET_ERROR, hero_id = hid, slot = slot0, clear_all = clearAll})
        return
    end
    local st = keepsakeState(acc)
    h.keepsake = type(h.keepsake) == "table" and h.keepsake or {equip_pos = "0-0-0-0", suit_id = 0}
    local arr = parseEquipPos(h.keepsake.equip_pos)
    local updKs = {}
    if clearAll then
        for i = 1, 4 do
            if arr[i] > 0 then
                local ks = st.list[tostring(arr[i])]
                if ks then ks.hero_id = 0 table.insert(updKs, buildOneKeepsake(ks)) end
                arr[i] = 0
            end
        end
    else
        local slotIdx = math.min(math.max(slot0 + 1, 1), 4)
        if arr[slotIdx] > 0 then
            local ks = st.list[tostring(arr[slotIdx])]
            if ks then ks.hero_id = 0 table.insert(updKs, buildOneKeepsake(ks)) end
            arr[slotIdx] = 0
        end
    end
    h.keepsake.equip_pos = formatEquipPos(arr)
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    pushOpKeepsake(r, acc, nil, updKs, nil)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, hero_id = hid, slot = slot0, clear_all = clearAll})
end

function P18.onKeepsakeLock(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local kid = tonumber(msg.id) or 0
    local st = acc and keepsakeState(acc) or nil
    local ks = st and st.list[tostring(kid)] or nil
    if not acc or not ks then
        r:reply(id, {ret = RET().RET_ERROR, id = kid, lock_status = false})
        return
    end
    ks.lock_status = not (ks.lock_status == true)
    pushOpKeepsake(r, acc, nil, {buildOneKeepsake(ks)}, nil)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = kid, lock_status = ks.lock_status})
end

function P18.onKeepsakeUpgrade(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local kid = tonumber(msg.id) or 0
    local st = acc and keepsakeState(acc) or nil
    local ks = st and st.list[tostring(kid)] or nil
    if not acc or not ks then
        r:reply(id, {ret = RET().RET_ERROR, id = kid})
        return
    end
    local ksCfgMod = safeRequire("app.config.keepsake")
    local row = ksCfgMod and ksCfgMod.get and ksCfgMod.get(tonumber(ks.base_id) or 0) or nil
    local maxLv = math.max(safeCfgNum(row, "lvup_max", 12), 1)
    local curLv = tonumber(ks.level) or 0
    local reqUp = math.max(tonumber(msg.up_level) or 1, 1)
    local newLv = math.min(curLv + reqUp, maxLv)
    local actualUp = newLv - curLv
    local resNum = tonumber(msg.res_num) or 0
    ks.level = newLv
    ks.exp = (tonumber(ks.exp) or 0) + math.max(resNum, actualUp * 100)
    ks.main_attrs = type(ks.main_attrs) == "table" and #ks.main_attrs > 0 and ks.main_attrs or {{Key = 101, Value = 500}}
    local addMain = {}
    for _, attr in ipairs(ks.main_attrs) do
        local inc = actualUp * 150
        attr.Value = (tonumber(attr.Value) or 0) + inc
        if inc > 0 then table.insert(addMain, {Key = attr.Key, Value = inc}) end
    end
    pushOpKeepsake(r, acc, nil, {buildOneKeepsake(ks)}, nil)
    HeroAndTeamHandler.syncPower(r, acc)
    r:reply(id, {
        ret = RET().RET_OK,
        id = kid,
        res_num = resNum,
        up_level = actualUp,
        exp = ks.exp,
        add_main_attrs = addMain,
        add_sub_attrs = {},
    })
end

function P18.onKeepsakeAwaken(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local kid = tonumber(msg.keepsake_id) or 0
    local st = acc and keepsakeState(acc) or nil
    local ks = st and st.list[tostring(kid)] or nil
    if not acc or not ks then
        r:reply(id, {ret = RET().RET_ERROR, keepsake_id = kid, keepsake_base_id = 0, keepsake_level = 0})
        return
    end
    local oldBase = tonumber(ks.base_id) or 0
    local awCfg = safeRequire("app.config.keepsake_awake")
    local row = awCfg and awCfg.get and awCfg.get(oldBase) or nil
    local nextBase = safeCfgNum(row, "awaken_id", 0)
    if nextBase > 0 then
        local op = Inv.newOp(acc)
        for k = 1, 2 do
            local ty = safeCfgNum(row, "type_" .. k, 0)
            local val = safeCfgNum(row, "value_" .. k, 0)
            local sz = safeCfgNum(row, "size_" .. k, 0)
            if ty > 0 and sz > 0 then Inv.cost(acc, op, ty, val, sz) end
        end
        Inv.flush(r, op)
        ks.base_id = nextBase
    end
    pushOpKeepsake(r, acc, nil, {buildOneKeepsake(ks)}, nil)
    HeroAndTeamHandler.syncPower(r, acc)
    r:reply(id, {
        ret = RET().RET_OK,
        keepsake_id = kid,
        keepsake_base_id = oldBase,
        keepsake_level = tonumber(ks.level) or 0,
    })
end

function P18.onKeepsakeRefine(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local kid = tonumber(msg.keepsake_id) or 0
    local st = acc and keepsakeState(acc) or nil
    local ks = st and st.list[tostring(kid)] or nil
    if not acc or not ks then
        r:reply(id, {ret = RET().RET_ERROR, keepsake_id = kid, attr_type = 0, attr_add_value = 0})
        return
    end
    ks.refines = type(ks.refines) == "table" and ks.refines or {}
    local attrType = (ks.main_attrs and ks.main_attrs[1] and tonumber(ks.main_attrs[1].Key)) or 101
    local addVal = 100
    local found = false
    for _, rf in ipairs(ks.refines) do
        if tonumber(rf.attr_type) == attrType then
            rf.attr_value = (tonumber(rf.attr_value) or 0) + addVal
            rf.refine_times = (tonumber(rf.refine_times) or 0) + 1
            found = true
            break
        end
    end
    if not found then
        table.insert(ks.refines, {attr_type = attrType, attr_value = addVal, refine_times = 1})
    end
    pushOpKeepsake(r, acc, nil, {buildOneKeepsake(ks)}, nil)
    HeroAndTeamHandler.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, keepsake_id = kid, attr_type = attrType, attr_add_value = addVal})
end

function P18.onKeepsakeRecycle(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    if not acc then r:reply(id, {ret = RET().RET_ERROR, awards = {}}) return end
    local st = keepsakeState(acc)
    local delIds = {}
    local silver = 0
    for _, kidRaw in ipairs(msg.keepsake_ids or {}) do
        local kid = tonumber(kidRaw) or 0
        local ks = st.list[tostring(kid)]
        if ks and (tonumber(ks.hero_id) or 0) == 0 and ks.lock_status ~= true then
            st.list[tostring(kid)] = nil
            table.insert(delIds, kid)
            silver = silver + 2000
        end
    end
    local awards = silver > 0 and {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = silver}} or {}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    pushOpKeepsake(r, acc, nil, nil, delIds)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards})
end

function P18.onExchangeKeepsake(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local h1id = tonumber(msg.hero_id1) or 0
    local h2id = tonumber(msg.hero_id2) or 0
    local h1 = acc and getHero(acc, h1id) or nil
    local h2 = acc and getHero(acc, h2id) or nil
    if not acc or not h1 or not h2 then
        r:reply(id, {ret = RET().RET_ERROR, hero_id1 = h1id, hero_id2 = h2id})
        return
    end
    local st = keepsakeState(acc)
    h1.keepsake = type(h1.keepsake) == "table" and h1.keepsake or {equip_pos = "0-0-0-0", suit_id = 0}
    h2.keepsake = type(h2.keepsake) == "table" and h2.keepsake or {equip_pos = "0-0-0-0", suit_id = 0}
    local a1 = parseEquipPos(h1.keepsake.equip_pos)
    local a2 = parseEquipPos(h2.keepsake.equip_pos)
    local updKs = {}
    local function swapIdx(idx)
        local k1, k2 = a1[idx] or 0, a2[idx] or 0
        a1[idx], a2[idx] = k2, k1
        if k1 > 0 and st.list[tostring(k1)] then
            st.list[tostring(k1)].hero_id = h2id
            table.insert(updKs, buildOneKeepsake(st.list[tostring(k1)]))
        end
        if k2 > 0 and st.list[tostring(k2)] then
            st.list[tostring(k2)].hero_id = h1id
            table.insert(updKs, buildOneKeepsake(st.list[tostring(k2)]))
        end
    end
    if msg.exchange_all == true then
        for i = 1, 4 do swapIdx(i) end
    else
        local slotIdx = math.min(math.max((tonumber(msg.slot) or 0) + 1, 1), 4)
        swapIdx(slotIdx)
    end
    h1.keepsake.equip_pos = formatEquipPos(a1)
    h2.keepsake.equip_pos = formatEquipPos(a2)
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h1)
    Inv.touchHero(acc, op, h2)
    pushOpKeepsake(r, acc, nil, updKs, nil)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, hero_id1 = h1id, hero_id2 = h2id})
end

function P18.onKeepsakeSuitCreate(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    if not acc then r:reply(id, {ret = RET().RET_ERROR, equip_pos = "0-0-0-0", suit_name = ""}) return end
    local st = keepsakeState(acc)
    local sid = st.next_suit
    st.next_suit = sid + 1
    local ep = tostring(msg.equip_pos or "0-0-0-0")
    local sname = tostring(msg.suit_name or ("Set " .. sid))
    local scId = tonumber(msg.soul_card_id) or 0
    local suit = {suit_id = sid, suit_name = sname, equip_pos = ep, hero_id = 0, is_favor = false, favor_time = 0, soul_card_id = scId}
    st.suits[tostring(sid)] = suit
    pushOpKeepsakeSuit(r, acc, {buildOneKeepsakeSuit(suit)}, nil, nil)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, equip_pos = ep, suit_name = sname, suit_id = sid, type = tonumber(msg.type) or 0, soul_card_id = scId})
end

function P18.onKeepsakeSuitEquip(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local sid = tonumber(msg.suit_id) or 0
    local hid = tonumber(msg.hero_id) or 0
    local st = acc and keepsakeState(acc) or nil
    local suit = st and st.suits[tostring(sid)] or nil
    local h = acc and getHero(acc, hid) or nil
    if not acc or not suit or not h then
        r:reply(id, {ret = RET().RET_ERROR, suit_id = sid, hero_id = hid})
        return
    end
    h.keepsake = {equip_pos = suit.equip_pos, suit_id = sid}
    suit.hero_id = hid
    local op = Inv.newOp(acc)
    Inv.touchHero(acc, op, h)
    pushOpKeepsakeSuit(r, acc, nil, {buildOneKeepsakeSuit(suit)}, nil)
    HeroAndTeamHandler.syncPower(r, acc, op)
    r:reply(id, {ret = RET().RET_OK, suit_id = sid, hero_id = hid})
end

function P18.onKeepsakeSuitEdit(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local sid = tonumber(msg.suit_id) or 0
    local st = acc and keepsakeState(acc) or nil
    local suit = st and st.suits[tostring(sid)] or nil
    if not acc or not suit then
        r:reply(id, {ret = RET().RET_ERROR, suit_id = sid})
        return
    end
    if msg.equip_pos and msg.equip_pos ~= "" then suit.equip_pos = msg.equip_pos end
    if msg.suit_name and msg.suit_name ~= "" then suit.suit_name = msg.suit_name end
    if msg.soul_card_id then suit.soul_card_id = tonumber(msg.soul_card_id) or 0 end
    pushOpKeepsakeSuit(r, acc, nil, {buildOneKeepsakeSuit(suit)}, nil)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, suit_id = sid, type = tonumber(msg.type) or 0, soul_card_id = suit.soul_card_id})
end

function P18.onKeepsakeSuitFavor(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    local sid = tonumber(msg.suit_id) or 0
    local st = acc and keepsakeState(acc) or nil
    local suit = st and st.suits[tostring(sid)] or nil
    if not acc or not suit then
        r:reply(id, {ret = RET().RET_ERROR, suit_id = sid})
        return
    end
    suit.is_favor = not (suit.is_favor == true)
    suit.favor_time = suit.is_favor and os.time() or 0
    pushOpKeepsakeSuit(r, acc, nil, {buildOneKeepsakeSuit(suit)}, nil)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, suit_id = sid, is_favor = suit.is_favor, favor_time = suit.favor_time})
end

function P18.onKeepsakeSuitDel(r, id, msg)
    local acc = G_OfflineDB and G_OfflineDB:getCurrentAccount()
    if not acc then r:reply(id, {ret = RET().RET_ERROR, suit_ids = {}}) return end
    local st = keepsakeState(acc)
    local del = {}
    for _, sidRaw in ipairs(msg.suit_ids or {}) do
        local sid = tonumber(sidRaw) or 0
        if st.suits[tostring(sid)] then
            st.suits[tostring(sid)] = nil
            table.insert(del, sid)
        end
    end
    pushOpKeepsakeSuit(r, acc, nil, nil, del)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, suit_ids = del})
end

function HeroAndTeamHandler.pushInitialData(r, acc)
    if MessageIDConst.ID_S2C_GetInstrument then
        r:push(MessageIDConst.ID_S2C_GetInstrument, {instruments = HeroAndTeamHandler.buildInstruments(acc)}, {silent = true})
    end
    if MessageIDConst.ID_S2C_GetKeepsakeInfo then
        r:push(MessageIDConst.ID_S2C_GetKeepsakeInfo, {info = HeroAndTeamHandler.buildKeepsakes(acc)}, {silent = true})
    end
    if MessageIDConst.ID_S2C_GetKeepsakeSuitInfo then
        r:push(MessageIDConst.ID_S2C_GetKeepsakeSuitInfo, {info = HeroAndTeamHandler.buildKeepsakeSuits(acc)}, {silent = true})
    end
end

-- -----------------------------------------------------------------------------
function HeroAndTeamHandler.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_ChangeHeroFormation", onChangeHeroFormation)
    reg("ID_C2S_ChangeEmbattle", onChangeEmbattle)
    reg("ID_C2S_ChangeHeroTeam", onChangeHeroTeam)
    reg("ID_C2S_HeroLevelUp", onHeroLevelUp)
    reg("ID_C2S_HeroRankUp", onHeroRankUp)
    reg("ID_C2S_HeroLevelRankUp", onHeroLevelRankUp)
    reg("ID_C2S_HeroStarLevelUp", onHeroStarLevelUp)
    reg("ID_C2S_HeroAwaken", onHeroAwaken)
    reg("ID_C2S_HeroSkillLevelUp", onHeroSkillLevelUp)
    reg("ID_C2S_AddFightEquipment", onAddFightEquipment)
    reg("ID_C2S_ClearFightEquipment", onClearFightEquipment)
    reg("ID_C2S_UpgradeEquipment", onUpgradeEquipment)
    reg("ID_C2S_SuperUpgradeEquipment", onSuperUpgradeEquipment)
    reg("ID_C2S_RefineEquipment", onRefineEquipment)
    reg("ID_C2S_UpOfficerLevel", onUpOfficerLevel)
    reg("ID_C2S_GetFuncManualInfo", onGetFuncManualInfo)
    reg("ID_C2S_GetFuncManualAward", onGetFuncManualAward)
    -- PLAN FIX 18: HeroAscension, EquipmentAwaken, GoldenMap, Instrument, Keepsake
    reg("ID_C2S_HeroAscension", P18.onHeroAscension)
    reg("ID_C2S_HeroFastAscension", P18.onHeroFastAscension)
    reg("ID_C2S_HeroFiveAscension", P18.onHeroFiveAscension)
    reg("ID_C2S_EquipmentAwaken", P18.onEquipmentAwaken)
    reg("ID_C2S_GetGoldenMapInfo", P18.onGetGoldenMapInfo)
    reg("ID_C2S_GoldenMapActive", P18.onGoldenMapActive)
    reg("ID_C2S_UpgradeGoldenMapLevel", P18.onUpgradeGoldenMapLevel)
    reg("ID_C2S_AddFightInstrument", P18.onAddFightInstrument)
    reg("ID_C2S_ClearFightInstrument", P18.onClearFightInstrument)
    reg("ID_C2S_InstrumentUpLevel", P18.onInstrumentUpLevel)
    reg("ID_C2S_InstrumentStarLevelUp", P18.onInstrumentStarLevelUp)
    reg("ID_C2S_InstrumentUpLimitLevel", P18.onInstrumentUpLimitLevel)
    reg("ID_C2S_InstrumentLimitLvPutRes", P18.onInstrumentLimitLvPutRes)
    reg("ID_C2S_InstrumentRecycle", P18.onInstrumentRecycle)
    reg("ID_C2S_InstrumentReborn", P18.onInstrumentReborn)
    reg("ID_C2S_InstrumentBreak", P18.onInstrumentBreak)
    reg("ID_C2S_InstrumentUpgradeGold", P18.onInstrumentUpgradeGold)
    reg("ID_C2S_InstrumentEquipActive", P18.onInstrumentEquipActive)
    reg("ID_C2S_InstrumentEquipDraw", P18.onInstrumentEquipDraw)
    reg("ID_C2S_InstrumentEquipAutoDraw", P18.onInstrumentEquipAutoDraw)
    reg("ID_C2S_InstrumentEquipDrawUpLevel", P18.onInstrumentEquipDrawUpLevel)
    reg("ID_C2S_InstrumentEquipReplace", P18.onInstrumentEquipReplace)
    reg("ID_C2S_InstrumentEquipDecompose", P18.onInstrumentEquipDecompose)
    reg("ID_C2S_InstrumentEquipResonanceActive", P18.onInstrumentEquipResonanceActive)
    reg("ID_C2S_InstrumentEquipReborn", P18.onInstrumentEquipReborn)
    reg("ID_C2S_InstrumentEquipExchange", P18.onInstrumentEquipExchange)
    reg("ID_C2S_KeepsakeEquip", P18.onKeepsakeEquip)
    reg("ID_C2S_KeepsakeClear", P18.onKeepsakeClear)
    reg("ID_C2S_KeepsakeRecycle", P18.onKeepsakeRecycle)
    reg("ID_C2S_KeepsakeLock", P18.onKeepsakeLock)
    reg("ID_C2S_KeepsakeUpgrade", P18.onKeepsakeUpgrade)
    reg("ID_C2S_KeepsakeSuitCreate", P18.onKeepsakeSuitCreate)
    reg("ID_C2S_KeepsakeSuitEquip", P18.onKeepsakeSuitEquip)
    reg("ID_C2S_KeepsakeSuitEdit", P18.onKeepsakeSuitEdit)
    reg("ID_C2S_KeepsakeSuitFavor", P18.onKeepsakeSuitFavor)
    reg("ID_C2S_KeepsakeSuitDel", P18.onKeepsakeSuitDel)
    reg("ID_C2S_ExchangeKeepsake", P18.onExchangeKeepsake)
    reg("ID_C2S_KeepsakeAwaken", P18.onKeepsakeAwaken)
    reg("ID_C2S_KeepsakeRefine", P18.onKeepsakeRefine)
end

return HeroAndTeamHandler
