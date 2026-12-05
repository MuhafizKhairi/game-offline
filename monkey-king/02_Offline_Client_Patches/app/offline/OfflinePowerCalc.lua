-- =============================================================================
-- OfflinePowerCalc.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_4 / Plan 10-11 : Rumus CP (Combat Power) bersama untuk hero User, monster
--                        PvE, & battle offline (OfflineBattleBuilder).
--
-- Satu rumus dipakai di semua tempat supaya kesulitan stage, CP leaderboard, dan
-- hasil battle konsisten:
--   unitPower = (BASE + LV_A*lv + LV_B*lv^2) * (1 + RANK_K*rank) * (1 + STAR_K*star)
--               * (1 + AWAKEN_K*awaken) * (1 + LIMIT_K*limit) * COLOR_MUL[color]
--   heroPower = unitPower + bonus equipment/instrument/jade/silkbag/totem/battle soul
--   rolePower = jumlah heroPower hero di formasi + bonus pet/mount (lihat Plan 11)
-- =============================================================================

local OfflinePowerCalc = {}

OfflinePowerCalc.BASE      = 800
OfflinePowerCalc.LV_A      = 180
OfflinePowerCalc.LV_B      = 6
OfflinePowerCalc.RANK_K    = 0.12
OfflinePowerCalc.STAR_K    = 0.15
OfflinePowerCalc.SKILL_K   = 0.03
OfflinePowerCalc.AWAKEN_K  = 0.05
OfflinePowerCalc.LIMIT_K   = 0.20
OfflinePowerCalc.COLOR_MUL = {0.6, 0.7, 0.8, 1.0, 1.25, 1.6, 2.0}

-- bonus per unit item (dipakai HeroAndTeamHandler)
OfflinePowerCalc.EQUIP_PER_LEVEL   = 120    -- tiap level enhance equipment
OfflinePowerCalc.EQUIP_PER_REFINE  = 600    -- tiap level refine equipment
OfflinePowerCalc.EQUIP_BASE        = 1500   -- equipment terpasang
OfflinePowerCalc.INSTRUMENT_BASE   = 3000
OfflinePowerCalc.INSTRUMENT_PER_LV = 250
OfflinePowerCalc.JADE_BASE         = 1200
OfflinePowerCalc.SILKBAG_BASE      = 2000
OfflinePowerCalc.PET_PER_LEVEL     = 200
OfflinePowerCalc.PET_PER_STAR      = 4000
OfflinePowerCalc.MOUNT_PER_LEVEL   = 300
OfflinePowerCalc.TOTEM_PER_LEVEL   = 400
OfflinePowerCalc.SOUL_PER_LEVEL    = 350

local _heroColor = nil

local function safeRequire(name)
    local ok, mod = pcall(require, name)
    if ok then
        return mod
    end
    return nil
end

-- Warna/kualitas hero dari config hero (fallback 4 = ungu)
function OfflinePowerCalc.getHeroColor(baseId)
    baseId = tonumber(baseId) or 0
    if not _heroColor then
        _heroColor = {}
        local hero = safeRequire("app.config.hero")
        if hero and hero.length then
            for i = 1, hero.length() do
                local row = hero.indexOf(i)
                if row then
                    _heroColor[row.id] = row.color
                end
            end
        end
    end
    local c = _heroColor[baseId]
    if c then
        return c
    end
    if baseId >= 7001 and baseId <= 7004 then
        return 5
    end
    return 4
end

function OfflinePowerCalc.unitPower(level, rank, star, color, awaken, limit)
    local lv = math.max(tonumber(level) or 1, 1)
    local P = OfflinePowerCalc
    local base = P.BASE + P.LV_A * lv + P.LV_B * lv * lv
    local mul = (1 + P.RANK_K * (tonumber(rank) or 0))
        * (1 + P.STAR_K * (tonumber(star) or 0))
        * (1 + P.AWAKEN_K * (tonumber(awaken) or 0))
        * (1 + P.LIMIT_K * (tonumber(limit) or 0))
        * (P.COLOR_MUL[tonumber(color) or 4] or 1)
    return math.floor(base * mul)
end

-- h = entri hero di acc.modules.heroes.list
function OfflinePowerCalc.heroBasePower(h)
    if not h then
        return 0
    end
    local base = OfflinePowerCalc.unitPower(h.level, h.rank_lv, h.star_level,
        OfflinePowerCalc.getHeroColor(h.base_id), h.awaken_level, h.limit_level)
    local skillSum = (tonumber(h.normal_skill_lv or h.skill_lv1) or 0)
        + (tonumber(h.anger_skill_lv or h.skill_lv2) or 0)
        + (tonumber(h.unit_skill_lv or h.skill_lv3) or 0)
    if skillSum > 0 then
        base = math.floor(base * (1 + (OfflinePowerCalc.SKILL_K or 0.03) * skillSum))
    end
    return base
end

-- Bonus CP dari level promosi / official_rank (0..14)
function OfflinePowerCalc.officerPower(officerLevel)
    local lv = math.floor(tonumber(officerLevel) or 0)
    if lv <= 0 then
        return 0
    end
    local OfficialRank = safeRequire("app.config.official_rank")
    if OfficialRank and OfficialRank.get then
        local total = 0
        for i = 0, lv do
            local row = OfficialRank.get(i)
            if row then
                total = total + (tonumber(row.all_combat) or 0)
            end
        end
        if total > 0 then
            return total
        end
    end
    return lv * 12000
end

function OfflinePowerCalc.recalcAndApply(acc)
    if not acc then
        return 0
    end
    local HT = safeRequire("app.offline.handlers.HeroAndTeamHandler")
    if HT and HT.recalcPower then
        HT.recalcPower(acc)
    end
    return tonumber(acc.role and acc.role.power) or 0
end

return OfflinePowerCalc
