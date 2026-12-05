-- =============================================================================
-- OfflineBattleBuilder.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_4 / Plan 10 : Generator laporan pertarungan cs.BattleReport secara lokal
--
-- Alur client asli yang dilayani (sama persis dengan server):
--   handler mode (Stage/Tower/Arena...) memanggil OfflineBattleBuilder.fight{...}
--     -> simulasi wave/round/turn -> tabel cs.BattleReport
--     -> OfflineBattleBuilder.storeReport(report) -> report_id
--   S2C_<Mode> {battle_report_id = report_id, ...}
--   client: G_SceneManager:registerGetReport(report_id) -> C2S_GetNormalBattleReport
--   handler di modul ini -> S2C_GetNormalBattleReport {report, is_begin, is_end}
--     (dikirim lewat pbc.encode/decode di OfflineRouter, jadi bentuk tabel & nilai
--      default-nya identik dengan respons server asli)
--   FightReportData -> EVENT_ENTER_FIGHT_SCENE -> ReportParser.parse -> Engine.lua
--
-- Format yang dipakai (lihat cs.proto BattleReport, ReportTool.lua, WaveData.lua):
--   * Posisi unit 4..9 (1..3 = slot summon, dilarang FightReportCheck)
--   * member id unik = side*100 + pos ; order_pos = side<<16 | side<<8 | pos
--   * Turn  : {teamIndex = side, memPos = pos, member = id, actions = {...}}
--   * Action: {oneAttack = {...}, angers = {...}}  lalu  {deaths = {...}} terpisah
--             (deaths tidak boleh di action pertama; target mati -> is_live=false)
--   * Skill : hero_skill_level.get(baseId, 1|2, lv).skill_id (1 = normal, 2 = ultimate)
--             -> animasi Spine, koreografi .ani, voice & video .usm dibaca client
--               sendiri dari hero_skill_active/hero_skill_play berdasarkan skill id.
--   * Bintang stage dihitung client dari members vs members_final camp 1
--     (0 mati = 3 bintang, 1 mati = 2, >=2 mati = 1).
--
-- Model pertarungan (deterministik per seed):
--   HP = power * HP_MUL, ATK = power * ATK_MUL. Damage = ATK * skillMul *
--   (Pa/Pd)^0.6 * acak(0.9..1.1), crit 15% (x1.5), dodge 5% (hurt_info 1/2).
--   Anger awal 2; serangan normal +2, terkena serangan +1 (maks 4); anger 4 ->
--   ultimate (-4). Target ultimate dibaca dari deskripsi hero_skill_active
--   (全体 semua, 前排/后排 baris, N人 acak N, 己方 = heal sekutu).
-- =============================================================================

local OfflineBattleBuilder = {}

local Calc = require("app.offline.OfflinePowerCalc")

OfflineBattleBuilder.MAX_ROUND      = 15
OfflineBattleBuilder.HP_MUL         = 4
OfflineBattleBuilder.ATK_MUL        = 0.5
OfflineBattleBuilder.NORMAL_MUL     = 1.0
OfflineBattleBuilder.ULT_MUL_SINGLE = 2.2
OfflineBattleBuilder.ULT_MUL_MULTI  = 1.15
OfflineBattleBuilder.HEAL_MUL       = 1.2
OfflineBattleBuilder.CRIT_RATE      = 0.15
OfflineBattleBuilder.DODGE_RATE     = 0.05
OfflineBattleBuilder.ANGER_START    = 2
OfflineBattleBuilder.ANGER_MAX      = 4
OfflineBattleBuilder.ANGER_ATTACK   = 2
OfflineBattleBuilder.ANGER_HIT      = 1
OfflineBattleBuilder.REPORT_CACHE   = 30

OfflineBattleBuilder.PK_PVE = 1
OfflineBattleBuilder.PK_PVP = 2

local FRONT = {[4] = true, [5] = true, [6] = true}

local function log(fmt, ...)
    print("[OfflineBattleBuilder] " .. string.format(fmt, ...))
end

local function safeRequire(name)
    local ok, mod = pcall(require, name)
    if ok then
        return mod
    end
    return nil
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- -----------------------------------------------------------------------------
-- RNG deterministik (LCG 31-bit, aman untuk double Lua 5.1/LuaJIT)
-- -----------------------------------------------------------------------------
local function newRng(seed)
    local state = math.floor(math.abs(tonumber(seed) or os.time())) % 2147483647
    if state == 0 then
        state = 1234567
    end
    return function()
        state = (state * 16807) % 2147483647
        return state / 2147483647
    end
end

-- -----------------------------------------------------------------------------
-- Skill
-- -----------------------------------------------------------------------------
local _skillCache = {}     -- ["baseId_type_lv"] = skillId
local _targetCache = {}    -- [skillId] = {ally=, mode=, count=}

function OfflineBattleBuilder.getSkillId(baseId, skillType, level)
    baseId = tonumber(baseId) or 0
    level = tonumber(level) or 0
    local key = baseId .. "_" .. skillType .. "_" .. level
    local cached = _skillCache[key]
    if cached ~= nil then
        return cached
    end
    local cfg = safeRequire("app.config.hero_skill_level")
    local id = 0
    if cfg and cfg.get then
        local row = cfg.get(baseId, skillType, level)
        if not row and level ~= 0 then
            row = cfg.get(baseId, skillType, 0)
        end
        if row then
            id = row.skill_id or 0
        end
    end
    _skillCache[key] = id
    return id
end

local function safeField(row, key, default)
    if not row then return default end
    local ok, v = pcall(function() return row[key] end)
    if ok and v ~= nil then return v end
    return default
end

local function decodeRangeCount(rp, defaultCount)
    rp = math.floor(tonumber(rp) or 0)
    if rp >= 11 and rp <= 16 then
        return rp - 10
    elseif rp >= 1 and rp <= 6 then
        return rp
    end
    return defaultCount or 1
end

local _specCache = {}

-- PLAN FIX 9: Spesifikasi skill akurat dari app.config.skill_info & app.config.effect_info (numerik, lintas bahasa)
function OfflineBattleBuilder.getSkillSpec(skillId, skillType)
    skillId = tonumber(skillId) or 0
    skillType = tonumber(skillType) or 1
    local cacheKey = skillId .. "_" .. skillType
    local cached = _specCache[cacheKey]
    if cached then
        return cached
    end
    local defaultMul = (skillType == 2) and OfflineBattleBuilder.ULT_MUL_MULTI or OfflineBattleBuilder.NORMAL_MUL
    local spec = {
        ally = false,
        mode = (skillType == 2) and "random" or "single",
        count = (skillType == 2) and 3 or 1,
        effct_type = 1,
        skill_range = (skillType == 2) and 209 or 201,
        range_param = (skillType == 2) and 3 or 1,
        parameter_a = 0,
        coef = defaultMul,
        isHeal = false,
        isPureBuff = false,
        isPureDebuff = false,
        isDamage = true,
        energy_type = 0,
        energy_num = 0,
        effects = {},
    }
    local siCfg = safeRequire("app.config.skill_info")
    local row = siCfg and siCfg.get and select(2, pcall(siCfg.get, skillId)) or nil
    if row then
        local et = tonumber(safeField(row, "effct_type", 1)) or 1
        local sr = tonumber(safeField(row, "skill_range", skillType == 2 and 209 or 201)) or (skillType == 2 and 209 or 201)
        local rp = tonumber(safeField(row, "range_parameter", 1)) or 1
        local pa = tonumber(safeField(row, "parameter_a", 0)) or 0
        spec.effct_type = et
        spec.skill_range = sr
        spec.range_param = rp
        spec.parameter_a = pa
        spec.energy_type = tonumber(safeField(row, "energy_type", 0)) or 0
        spec.energy_num = tonumber(safeField(row, "energy_num", 0)) or 0
        spec.ally = (et == 2) or (sr >= 100 and sr < 200)
        spec.isHeal = (et == 2 and (pa > 0 or sr == 172))
        spec.isPureBuff = (spec.ally and not spec.isHeal)
        spec.isPureDebuff = (not spec.ally and et == 3 and pa == 0)
        spec.isDamage = (not spec.ally and not spec.isPureDebuff)
        if pa > 0 then
            spec.coef = pa / 1000
        elseif spec.isHeal then
            spec.coef = (skillType == 2) and OfflineBattleBuilder.HEAL_MUL or 0.9
        end
        if spec.ally then
            if sr == 102 then
                spec.mode, spec.count = "all", 6
            elseif sr == 118 then
                spec.mode, spec.count = "lowest_hp", decodeRangeCount(rp, 1)
            elseif sr == 121 or sr == 173 then
                spec.mode, spec.count = "highest_atk", decodeRangeCount(rp, 1)
            elseif sr == 151 then
                spec.mode, spec.count = "next_ally", 1
            elseif sr == 172 then
                spec.mode, spec.count = "revive_or_lowest", 1
            else
                spec.mode, spec.count = "lowest_hp", decodeRangeCount(rp, 1)
            end
        else
            if sr == 201 then
                spec.mode, spec.count = "single", 1
            elseif sr == 202 then
                spec.mode, spec.count = "back_single", 1
            elseif sr == 203 then
                spec.mode, spec.count = "column", 2
            elseif sr == 204 then
                spec.mode, spec.count = "front", 3
            elseif sr == 205 then
                spec.mode, spec.count = "back", 3
            elseif sr == 206 then
                spec.mode, spec.count = "adjacent", 4
            elseif sr == 208 then
                spec.mode, spec.count = "all", 6
            elseif sr == 209 then
                spec.mode, spec.count = "random", decodeRangeCount(rp, 3)
            elseif sr == 224 then
                spec.mode, spec.count = "lowest_hp", 1
            elseif sr == 227 then
                spec.mode, spec.count = "highest_atk", 1
            elseif sr == 239 then
                spec.mode, spec.count = "back_cross", 4
            elseif sr == 240 then
                spec.mode, spec.count = "odd_pos", 3
            elseif sr == 250 then
                spec.mode, spec.count = "front_order", decodeRangeCount(rp, 2)
            elseif sr == 252 then
                spec.mode, spec.count = "scaling_single", 1
            else
                spec.mode, spec.count = (skillType == 2) and "random" or "single", decodeRangeCount(rp, skillType == 2 and 3 or 1)
            end
        end
        local efCfg = safeRequire("app.config.effect_info")
        if efCfg and efCfg.get then
            for i = 1, 12 do
                local eid = tonumber(safeField(row, "effect_" .. i .. "_id", 0)) or 0
                if eid > 0 then
                    local okE, er = pcall(efCfg.get, eid)
                    if okE and er then
                        local etype = tonumber(safeField(er, "type", 0)) or 0
                        if etype == 1 or etype == 2 or etype == 3 or etype == 18 or etype == 19 then
                            table.insert(spec.effects, {
                                id = eid,
                                type = etype,
                                time = tonumber(safeField(er, "time", 0)) or 0,
                                range = tonumber(safeField(er, "range", 0)) or 0,
                                prob = tonumber(safeField(er, "probability", 1000)) or 1000,
                                p1 = tonumber(safeField(er, "parameter_1", 0)) or 0,
                                p2 = tonumber(safeField(er, "parameter_2", 0)) or 0,
                                p3 = tonumber(safeField(er, "parameter_3", 0)) or 0,
                                p4 = tonumber(safeField(er, "parameter_4", 0)) or 0,
                            })
                        end
                    end
                end
            end
        end
    else
        -- Fallback legacy (hero_skill_active) hanya jika skillId tidak ada di skill_info
        local cfg = safeRequire("app.config.hero_skill_active")
        local lrow = cfg and cfg.get and select(2, pcall(cfg.get, skillId)) or nil
        local desc = lrow and safeField(lrow, "description", "") or ""
        if type(desc) == "string" and desc ~= "" then
            local function has(s) return string.find(desc, s, 1, true) ~= nil end
            if has("己方") and not has("敌方") then
                spec.ally, spec.isHeal, spec.isDamage = true, true, false
            end
            if has("全体") then
                spec.mode, spec.count = "all", 6
            elseif has("前排") then
                spec.mode, spec.count = "front", 3
            elseif has("后排") then
                spec.mode, spec.count = "back", 3
            end
        end
    end
    _specCache[cacheKey] = spec
    return spec
end

-- Kompatibilitas API lama
function OfflineBattleBuilder.getSkillTarget(skillId, skillType)
    return OfflineBattleBuilder.getSkillSpec(skillId, skillType)
end

-- -----------------------------------------------------------------------------
-- Pembentukan tim
--   unit = {base_id, monster_id, level, rank_lv, star, limit_lv, power, pos (4..9),
--           is_leader, skin_id, skill_lv1, skill_lv2}
--   team = {name, base_id, power, officer_level, is_user, uid, units = {...}}
-- -----------------------------------------------------------------------------
local function sumPower(units)
    local total = 0
    for _, u in ipairs(units) do
        total = total + (u.power or 0)
    end
    return total
end

-- Tim dari akun User (formasi 6 slot + embattle)
function OfflineBattleBuilder.makeUserTeam(acc)
    local modules = acc and acc.modules or {}
    local formation = modules.formation or {}
    local list = modules.heroes and modules.heroes.list or {}
    local embattle = formation.embattle or {1, 2, 3, 4, 5, 6}
    local units = {}
    local used = {}
    for slot, hid in ipairs(formation.hero_ids or {}) do
        local h = list[tostring(hid)]
        if h and (tonumber(hid) or 0) > 0 then
            local pos = (tonumber(embattle[slot]) or slot) + 3
            if pos < 4 or pos > 9 or used[pos] then
                pos = nil
                for p = 4, 9 do
                    if not used[p] then
                        pos = p
                        break
                    end
                end
            end
            if pos then
                used[pos] = true
                local power = tonumber(h.power) or 0
                if power <= 0 then
                    power = Calc.heroBasePower(h)
                end
                table.insert(units, {
                    hero_id = h.id,
                    base_id = h.base_id,
                    monster_id = 0,
                    level = h.level or 1,
                    rank_lv = h.rank_lv or 0,
                    star = h.star_level or 0,
                    limit_lv = h.limit_level or 0,
                    power = math.max(power, 1),
                    pos = pos,
                    is_leader = h.is_main == true,
                    skin_id = tonumber(h.curskin) or 0,
                    skill_lv1 = h.normal_skill_lv or h.skill_lv1 or 0,
                    skill_lv2 = h.anger_skill_lv or h.skill_lv2 or 0,
                })
            end
        end
    end
    local role = acc and acc.role or {}
    local rawSum = sumPower(units)
    local rolePower = math.floor(tonumber(role.power) or 0)
    -- PLAN FIX 9: distribusikan bonus CP akun (Promosi, Pet, Mount, Totem, Soul, Silkbag, Jade, Title, Collection) ke unit tempur
    if rolePower > rawSum and rawSum > 0 and #units > 0 then
        local scale = rolePower / rawSum
        local distributed = 0
        for i, u in ipairs(units) do
            if i == #units then
                u.power = math.max(rolePower - distributed, u.power)
            else
                u.power = math.max(math.floor(u.power * scale + 0.5), u.power)
                distributed = distributed + u.power
            end
        end
    end
    return {
        name = (acc and acc.name ~= "" and acc.name) or "",
        base_id = role.base_id or 0,
        power = sumPower(units),
        officer_level = role.officer_level or 0,
        is_user = true,
        uid = acc and acc.uid or 0,
        units = units,
    }
end

-- Tim dari profil RankHandler.getProfile (User lain / bot) untuk PvP
function OfflineBattleBuilder.makeProfileTeam(p)
    local units = {}
    local embattle = nil
    if p.acc and p.acc.modules and p.acc.modules.formation then
        embattle = p.acc.modules.formation.embattle
    end
    local used = {}
    for i, h in ipairs(p.heroes or {}) do
        if i > 6 then
            break
        end
        local pos = ((embattle and tonumber(embattle[i])) or i) + 3
        if used[pos] or pos < 4 or pos > 9 then
            for q = 4, 9 do
                if not used[q] then
                    pos = q
                    break
                end
            end
        end
        used[pos] = true
        local power = tonumber(h.power) or 0
        if power <= 0 then
            power = Calc.heroBasePower(h)
        end
        table.insert(units, {
            base_id = h.base_id,
            monster_id = 0,
            level = h.level or 1,
            rank_lv = h.rank_lv or 0,
            star = h.star_level or 0,
            limit_lv = 0,
            power = math.max(power, 1),
            pos = pos,
            is_leader = h.is_main == true,
            skin_id = tonumber(h.curskin) or 0,
            skill_lv1 = h.normal_skill_lv or h.skill_lv1 or 0,
            skill_lv2 = h.anger_skill_lv or h.skill_lv2 or 0,
        })
    end
    return {
        name = p.name or "",
        base_id = p.base_id or 0,
        power = sumPower(units),
        officer_level = p.officer_level or 0,
        is_user = p.kind == "user",
        uid = p.uid or 0,
        units = units,
    }
end

-- Tim monster PvE dari monster_team (kunci id + wave, posisi 4..9).
-- opts.power_scale : pengali CP monster (default 1)
-- opts.wave        : nomor wave (default 1)
function OfflineBattleBuilder.makeMonsterTeam(monsterTeamId, opts)
    opts = opts or {}
    local mt = safeRequire("app.config.monster_team")
    local monster = safeRequire("app.config.monster")
    local row = mt and mt.get and mt.get(tonumber(monsterTeamId) or 0, tonumber(opts.wave) or 1)
    local units = {}
    local scale = tonumber(opts.power_scale) or 1
    local bossBase, bossPower = 0, -1
    if row then
        for pos = 4, 9 do
            local mid = tonumber(row["monster_" .. pos]) or 0
            local m = (mid > 0 and monster and monster.get) and monster.get(mid) or nil
            if m then
                local power = Calc.unitPower(m.level, m.rank, m.star, m.color, m.awaken, m.limit)
                power = math.max(math.floor(power * scale), 1)
                table.insert(units, {
                    base_id = m.hero_id,
                    monster_id = mid,
                    level = m.level or 1,
                    rank_lv = m.rank or 0,
                    star = m.star or 0,
                    limit_lv = m.limit or 0,
                    asc_level = m.asc or 0,
                    power = power,
                    pos = pos,
                    is_leader = false,
                })
                if power > bossPower then
                    bossPower, bossBase = power, m.hero_id
                end
            end
        end
    end
    if #units == 0 then
        log("monster_team %s kosong/tidak ditemukan", tostring(monsterTeamId))
    end
    return {
        name = opts.name or "",
        base_id = opts.base_id or bossBase,
        power = sumPower(units),
        officer_level = 0,
        is_user = false,
        uid = 0,
        monster_team_id = tonumber(monsterTeamId) or 0,
        units = units,
    }
end

-- Semua wave monster_team (wave 1..maxWave yang ada di config). Minimal 1 tim.
function OfflineBattleBuilder.makeMonsterWaves(monsterTeamId, opts)
    opts = opts or {}
    local maxWave = math.max(tonumber(opts.max_wave) or 1, 1)
    local waves = {}
    for w = 1, maxWave do
        local o = {name = opts.name, power_scale = opts.power_scale, base_id = opts.base_id, wave = w}
        local team = OfflineBattleBuilder.makeMonsterTeam(monsterTeamId, o)
        if #team.units == 0 and w > 1 then
            break
        end
        table.insert(waves, team)
    end
    return waves
end

-- -----------------------------------------------------------------------------
-- Simulasi
-- -----------------------------------------------------------------------------
local function orderPos(side, pos)
    return side * 65536 + side * 256 + pos
end

local function memberId(side, pos)
    return side * 100 + pos
end

local function makeFighter(u, side, rng, opts)
    local B = OfflineBattleBuilder
    local power = math.max(tonumber(u.power) or 1, 1)
    local maxHp = math.max(math.floor(power * B.HP_MUL), 1)
    local initAnger = B.ANGER_START
    if u.start_anger ~= nil then
        initAnger = clamp(math.floor(tonumber(u.start_anger) or 0), 0, B.ANGER_MAX)
    elseif rng and not (opts and (opts.demo or opts.fixed_anger)) then
        -- PLAN FIX 25 (Bug 7C): variasi anger awal organik (1..3) berbasis rank, posisi, & RNG deterministik
        local r = rng()
        local rankBonus = ((tonumber(u.rank_lv) or 0) >= 3) and 0.18 or 0
        local frontBonus = FRONT[u.pos] and 0.08 or 0
        if r < (0.28 + rankBonus + frontBonus) then
            initAnger = 3
        elseif r < (0.68 + rankBonus * 0.5) then
            initAnger = 2
        else
            initAnger = 1
        end
    end
    local f = {
        side = side,
        pos = u.pos,
        id = memberId(side, u.pos),
        order_pos = orderPos(side, u.pos),
        base_id = u.base_id or 0,
        monster_id = u.monster_id or 0,
        rank_lv = u.rank_lv or 0,
        limit_lv = u.limit_lv or 0,
        asc_level = u.asc_level or 0,
        is_leader = u.is_leader == true,
        skin_id = u.skin_id or 0,
        power = power,
        atk = power * B.ATK_MUL,
        maxHp = maxHp,
        hp = maxHp,
        anger = initAnger,
        alive = true,
        shield = 0,
        atkMod = 1.0,
        dmgRed = 0,
        stunned = 0,
        castCount = 0,
    }
    f.skills = {
        B.getSkillId(f.base_id, 1, u.skill_lv1 or 0),
        B.getSkillId(f.base_id, 2, u.skill_lv2 or 0),
    }
    return f
end

local function memberMsg(f, isFinal)
    return {
        pos = f.pos,
        knight_id = f.base_id,
        monster_id = f.monster_id,
        max_hp = f.maxHp,
        hp = isFinal and f.hp or f.maxHp,
        anger = f.anger,
        rank_lv = f.rank_lv,
        camp = f.side,
        is_user = f.side == 1,
        is_leader = f.is_leader,
        limit_lv = f.limit_lv,
        team_index = f.side,
        hero_type = 0,
        pos_index = f.side,
        combo_val = 0,
        id = f.id,
        is_combo = false,
        skin_id = f.skin_id,
        asc_level = f.asc_level,
        order_pos = f.order_pos,
    }
end

local function aliveOf(list)
    local out = {}
    for _, f in ipairs(list) do
        if f.alive then
            table.insert(out, f)
        end
    end
    return out
end

local function sortFrontFirst(pool)
    table.sort(pool, function(a, b)
        local fa, fb = FRONT[a.pos] and 0 or 1, FRONT[b.pos] and 0 or 1
        if fa ~= fb then return fa < fb end
        return a.pos < b.pos
    end)
end

local function sortBackFirst(pool)
    table.sort(pool, function(a, b)
        local fa, fb = FRONT[a.pos] and 1 or 0, FRONT[b.pos] and 1 or 0
        if fa ~= fb then return fa < fb end
        return a.pos < b.pos
    end)
end

local function pickTargets(rng, spec, enemies, allies, caster)
    local pool = spec.ally and aliveOf(allies) or aliveOf(enemies)
    if #pool == 0 then
        return {}
    end
    local mode = spec.mode or "single"
    local count = math.max(tonumber(spec.count) or 1, 1)

    if spec.ally then
        if mode == "all" then
            return pool
        elseif mode == "highest_atk" then
            table.sort(pool, function(a, b)
                if a.atk ~= b.atk then return a.atk > b.atk end
                return a.pos < b.pos
            end)
        elseif mode == "next_ally" and caster then
            table.sort(pool, function(a, b)
                local da = (a.pos - caster.pos + 6) % 6
                local db = (b.pos - caster.pos + 6) % 6
                if da == 0 then da = 7 end
                if db == 0 then db = 7 end
                return da < db
            end)
        else
            -- lowest_hp / revive_or_lowest: prioritas HP persen terendah
            table.sort(pool, function(a, b)
                local ra, rb = a.hp / a.maxHp, b.hp / b.maxHp
                if ra ~= rb then return ra < rb end
                return a.pos < b.pos
            end)
        end
        local out = {}
        for i = 1, math.min(count, #pool) do
            out[i] = pool[i]
        end
        return out
    end

    if mode == "all" then
        return pool
    elseif mode == "front" or mode == "back" then
        local wantFront = (mode == "front")
        local row = {}
        for _, f in ipairs(pool) do
            if (FRONT[f.pos] == true) == wantFront then
                table.insert(row, f)
            end
        end
        return (#row > 0) and row or pool
    elseif mode == "single" or mode == "front_order" then
        sortFrontFirst(pool)
        local out = {}
        for i = 1, math.min(count, #pool) do out[i] = pool[i] end
        return out
    elseif mode == "scaling_single" then
        sortFrontFirst(pool)
        local n = math.min(1 + ((caster and caster.castCount) or 0), #pool)
        local out = {}
        for i = 1, n do out[i] = pool[i] end
        return out
    elseif mode == "back_single" then
        sortBackFirst(pool)
        return {pool[1]}
    elseif mode == "column" then
        sortFrontFirst(pool)
        local main = pool[1]
        local col = (main.pos - 4) % 3
        local out = {}
        for _, f in ipairs(pool) do
            if (f.pos - 4) % 3 == col then
                table.insert(out, f)
            end
        end
        return (#out > 0) and out or {main}
    elseif mode == "adjacent" then
        sortFrontFirst(pool)
        local main = pool[1]
        local mRow = FRONT[main.pos] and 0 or 1
        local mCol = (main.pos - 4) % 3
        local out = {main}
        for _, f in ipairs(pool) do
            if f ~= main then
                local r = FRONT[f.pos] and 0 or 1
                local c = (f.pos - 4) % 3
                if (r == mRow and math.abs(c - mCol) == 1) or (c == mCol and r ~= mRow) then
                    table.insert(out, f)
                end
            end
        end
        return out
    elseif mode == "back_cross" then
        sortBackFirst(pool)
        local main = pool[1]
        local mRow = FRONT[main.pos] and 0 or 1
        local mCol = (main.pos - 4) % 3
        local out = {}
        for _, f in ipairs(pool) do
            local r = FRONT[f.pos] and 0 or 1
            local c = (f.pos - 4) % 3
            if r == mRow or c == mCol then
                table.insert(out, f)
            end
        end
        return (#out > 0) and out or {main}
    elseif mode == "odd_pos" then
        local out = {}
        for _, f in ipairs(pool) do
            if f.pos == 4 or f.pos == 6 or f.pos == 8 then
                table.insert(out, f)
            end
        end
        if #out > 0 then return out end
        sortFrontFirst(pool)
        return {pool[1]}
    elseif mode == "lowest_hp" then
        table.sort(pool, function(a, b)
            local ra, rb = a.hp / a.maxHp, b.hp / b.maxHp
            if ra ~= rb then return ra < rb end
            return a.pos < b.pos
        end)
        return {pool[1]}
    elseif mode == "highest_atk" then
        table.sort(pool, function(a, b)
            if a.atk ~= b.atk then return a.atk > b.atk end
            return a.pos < b.pos
        end)
        return {pool[1]}
    end

    -- random N tanpa pengulangan
    local out = {}
    local copy = {}
    for i, f in ipairs(pool) do copy[i] = f end
    for i = 1, math.min(count, #copy) do
        local k = math.floor(rng() * #copy) + 1
        out[i] = table.remove(copy, k)
    end
    return out
end

local function addAnger(f, delta, list)
    if not f.alive or delta == 0 then
        return
    end
    local before = f.anger
    f.anger = clamp(f.anger + delta, 0, OfflineBattleBuilder.ANGER_MAX)
    local real = f.anger - before
    if real ~= 0 then
        table.insert(list, {
            member = f.id,
            stype_and_show_type = 0,
            buff_id = 0,
            type = real > 0 and 2 or 1,
            value = math.abs(real),
        })
    end
end

-- Satu giliran unit -> turn {teamIndex, memPos, member, actions}
local function doTurn(ctx, f)
    local B = OfflineBattleBuilder
    local rng = ctx.rng
    local allies = ctx.sides[f.side]
    local enemies = ctx.sides[3 - f.side]
    if (f.stunned or 0) > 0 then
        f.stunned = f.stunned - 1
        return nil
    end
    -- PLAN FIX 25 (Bug 7C): pola giliran dinamis & organik (anti-template)
    --   * anger >= ANGER_MAX (4/4): wajib Ulti penuh (-4 anger, 100% daya)
    --   * 2 <= anger < ANGER_MAX (non-demo): peluang ~30% proc skill ringan (0.80x daya, kuras anger saat ini)
    --   * selain itu: Basic Attack (+1..+2 anger, +1 ekstra saat crit)
    local skillType = 1
    local skillMulScale = 1.0
    local angerSpend = 0
    if f.anger >= B.ANGER_MAX and f.skills[2] ~= 0 then
        skillType = 2
        skillMulScale = 1.0
        angerSpend = B.ANGER_MAX
    elseif not ctx.demo and f.anger >= 2 and f.anger < B.ANGER_MAX and f.skills[2] ~= 0 and rng() < 0.30 then
        skillType = 2
        skillMulScale = 0.80
        angerSpend = f.anger
    end
    local skillId = f.skills[skillType]
    if skillId == 0 then
        skillType, skillId, skillMulScale, angerSpend = 1, f.skills[1], 1.0, 0
    end
    if skillId == 0 then
        skillId = 1
    end
    ctx.skillSet[skillId] = true

    local spec = (skillId > 2) and B.getSkillSpec(skillId, skillType) or {
        ally = false, mode = "single", count = 1, coef = B.NORMAL_MUL,
        isHeal = false, isPureBuff = false, isPureDebuff = false, isDamage = true, effects = {},
    }
    local targets = pickTargets(rng, spec, enemies, allies, f)
    if #targets == 0 then
        return nil
    end
    f.castCount = (f.castCount or 0) + 1

    local infos, angers, deaths = {}, {}, {}
    local mul = (spec.coef or B.NORMAL_MUL) * skillMulScale
    local didCrit = false

    for _, t in ipairs(targets) do
        if spec.isHeal then
            local heal = math.max(math.floor(f.atk * mul * (0.95 + rng() * 0.1)), 1)
            local real = math.min(heal, t.maxHp - t.hp)
            t.hp = t.hp + real
            table.insert(infos, {
                defense_member = t.id,
                type = 2,
                value = heal,
                actual_value = real,
                is_live = true,
                shield_defend_hurt = 0,
            })
        elseif spec.isPureBuff then
            -- Buffer/Shielder: perkuat sekutu tanpa mengurangi HP musuh
            t.atkMod = math.min((t.atkMod or 1.0) + 0.15, 1.6)
            t.dmgRed = math.min((t.dmgRed or 0) + 0.15, 0.45)
            local shieldGain = math.floor(f.atk * 0.6)
            t.shield = (t.shield or 0) + shieldGain
            table.insert(infos, {
                defense_member = t.id,
                type = 2,
                value = 0,
                actual_value = 0,
                is_live = true,
                shield_defend_hurt = 0,
            })
        elseif spec.isPureDebuff then
            t.atkMod = math.max((t.atkMod or 1.0) - 0.15, 0.65)
            table.insert(infos, {
                defense_member = t.id,
                type = 1,
                value = 0,
                actual_value = 0,
                is_live = true,
                shield_defend_hurt = 0,
            })
        else
            local hurts = {}
            local dmg = 0
            local shieldAbs = 0
            local dodgeRate = (f.power >= t.power * 2.5) and 0 or B.DODGE_RATE
            if rng() < dodgeRate then
                table.insert(hurts, {id = 1, value = 0})
            else
                -- PLAN FIX 9: Overkill ratio (hingga 16x) agar akun full gear one-shot monster stage awal
                local ratio = clamp((f.power / t.power) ^ 0.75, 0.25, 16)
                local atkFactor = (f.atkMod or 1.0) * (1 - (t.dmgRed or 0))
                dmg = math.floor(f.atk * mul * ratio * atkFactor * (0.9 + rng() * 0.2))
                if rng() < B.CRIT_RATE then
                    dmg = math.floor(dmg * 1.5)
                    didCrit = true
                    table.insert(hurts, {id = 2, value = 0})
                end
                dmg = math.max(dmg, 1)
                if (t.shield or 0) > 0 and dmg > 0 then
                    shieldAbs = math.min(t.shield, dmg)
                    t.shield = t.shield - shieldAbs
                    dmg = dmg - shieldAbs
                end
            end
            local real = math.min(dmg, t.hp)
            t.hp = t.hp - real
            ctx.hurt[f.side] = ctx.hurt[f.side] + real
            local live = t.hp > 0
            local entry = {
                defense_member = t.id,
                type = 1,
                value = dmg,
                actual_value = real,
                is_live = live,
                shield_defend_hurt = shieldAbs,
            }
            if #hurts > 0 then
                entry.hurt_infos = hurts
            end
            table.insert(infos, entry)
            if not live then
                t.alive = false
                t.anger = 0
                table.insert(deaths, {member_pos = t.id})
            end
        end
    end

    -- anger dasar: selalu disinkronkan lewat addAnger agar bar UI client 100% akurat
    -- dijalankan sebelum efek sekunder agar refund anger ultimate (mis. Chang'e 1508) tidak terpotong ANGER_MAX
    if skillType == 2 then
        addAnger(f, -(angerSpend > 0 and angerSpend or B.ANGER_MAX), angers)
    else
        local gain = B.ANGER_ATTACK
        if not ctx.demo then
            gain = (rng() < 0.45) and 1 or 2
            if didCrit then
                gain = gain + 1
            end
        end
        addAnger(f, gain, angers)
    end
    if not spec.ally then
        for _, t in ipairs(targets) do
            if ctx.demo or skillType == 2 or rng() < 0.70 then
                addAnger(t, B.ANGER_HIT, angers)
            end
        end
    end

    -- Efek sekunder ringan dari effect_info (anger restore/drain, self heal, shield, buff, stun)
    for _, ef in ipairs(spec.effects or {}) do
        if ef.prob >= 1000 or rng() * 1000 <= ef.prob then
            if ef.type == 2 and ef.p1 ~= 0 then
                if ef.range == 101 then
                    addAnger(f, ef.p1, angers)
                elseif ef.range == 102 or ef.range == 106 then
                    for _, al in ipairs(aliveOf(allies)) do addAnger(al, ef.p1, angers) end
                elseif ef.range == 301 or ef.range == 208 or ef.range == 250 then
                    for _, tg in ipairs(targets) do
                        if tg.alive and tg.side ~= f.side then addAnger(tg, -math.abs(ef.p1), angers) end
                    end
                end
            elseif ef.type == 3 and ef.p1 ~= 0 then
                for _, tg in ipairs(targets) do
                    if tg.alive and tg.side ~= f.side then
                        addAnger(tg, -math.abs(ef.p1), angers)
                    end
                end
            elseif (ef.type == 18 or ef.type == 19) and ef.p1 > 0 then
                if ef.range == 101 and f.alive then
                    local sh = math.floor(f.maxHp * clamp(ef.p1 / 1000, 0.05, 0.35))
                    f.hp = math.min(f.maxHp, f.hp + sh)
                end
            elseif ef.type == 1 then
                if ef.p1 == 2001 then
                    local dur = clamp(ef.p2 > 0 and ef.p2 or 1, 1, 2)
                    for _, tg in ipairs(targets) do
                        if tg.alive and tg.side ~= f.side then
                            tg.stunned = math.max(tg.stunned or 0, dur)
                        end
                    end
                elseif ef.p1 == 2002 then
                    local pct = clamp((ef.p4 > 0 and ef.p4 or 150) / 1000, 0.05, 0.35)
                    if ef.range == 101 and f.alive then
                        f.shield = (f.shield or 0) + math.floor(f.maxHp * pct)
                    elseif ef.range == 102 or ef.range == 106 or ef.range == 107 then
                        for _, al in ipairs(aliveOf(allies)) do
                            al.shield = (al.shield or 0) + math.floor(al.maxHp * pct)
                        end
                    end
                elseif ef.p1 == 1001 or ef.p1 == 1002 or ef.p1 == 1006 then
                    local bonus = clamp((ef.p4 > 0 and ef.p4 or 100) / 1000, 0.05, 0.25)
                    local poolBuff = (ef.range == 101) and {f} or aliveOf(allies)
                    for _, al in ipairs(poolBuff) do
                        if al.alive then
                            if ef.p1 == 1006 then
                                al.dmgRed = math.min((al.dmgRed or 0) + bonus, 0.45)
                            else
                                al.atkMod = math.min((al.atkMod or 1.0) + bonus, 1.6)
                            end
                        end
                    end
                end
            end
        end
    end

    local action = {
        oneAttack = {
            attack_pos = f.id,
            type = 1,
            skill_id = skillId,
            attack_infos = infos,
            is_live = true,
            attack_st = 0,
            main_defenserid = targets[1].id,
            skill_id_target1 = spec.ally and 1 or 0,
        },
    }
    if #angers > 0 then
        action.angers = angers
    end
    local actions = {action}
    if #deaths > 0 then
        table.insert(actions, {deaths = deaths})
    end
    return {
        teamIndex = f.side,
        memPos = f.pos,
        member = f.id,
        actions = actions,
    }
end

local function sideAlive(list)
    for _, f in ipairs(list) do
        if f.alive then
            return true
        end
    end
    return false
end

local function sortByPos(list)
    local out = {}
    for i, f in ipairs(list) do
        out[i] = f
    end
    table.sort(out, function(a, b) return a.pos < b.pos end)
    return out
end

-- Satu wave. Mengembalikan wave msg + jumlah round
local function runWave(ctx, waveIndex, firstOrder)
    local B = OfflineBattleBuilder
    local members = {}
    for side = 1, 2 do
        for _, f in ipairs(ctx.sides[side]) do
            if f.alive then
                local m = memberMsg(f, false)
                -- penyerang yang lanjut ke wave berikutnya membawa HP/anger tersisa
                m.hp = f.hp
                m.anger = f.anger
                table.insert(members, m)
            end
        end
    end
    local rounds = {}
    local ended = false
    for r = 1, ctx.maxRound do
        local a = sortByPos(ctx.sides[firstOrder])
        local b = sortByPos(ctx.sides[3 - firstOrder])
        local order = {}
        for i = 1, math.max(#a, #b) do
            if a[i] then table.insert(order, a[i]) end
            if b[i] then table.insert(order, b[i]) end
        end
        local turns = {}
        for _, f in ipairs(order) do
            if f.alive and sideAlive(ctx.sides[3 - f.side]) then
                local turn = doTurn(ctx, f)
                if turn then
                    table.insert(turns, turn)
                end
            end
            if not sideAlive(ctx.sides[1]) or not sideAlive(ctx.sides[2]) then
                ended = true
                break
            end
        end
        table.insert(rounds, {round_index = r, wave_index = waveIndex, turns = turns})
        ctx.totalRounds = ctx.totalRounds + 1
        if ended then
            break
        end
    end
    local final = {}
    for side = 1, 2 do
        for _, f in ipairs(ctx.sides[side]) do
            if f.alive then
                table.insert(final, memberMsg(f, true))
            end
        end
    end
    return {
        members = members,
        members_final = final,
        rounds = rounds,
        first_order = firstOrder,
        index = waveIndex,
    }
end

-- -----------------------------------------------------------------------------
-- API utama
--   opts.attacker      : team (wajib)
--   opts.defender      : team, atau opts.waves = {team, team, ...} (PvE multi-wave)
--   opts.pk_type       : 1 PvE (default) / 2 PvP
--   opts.max_round     : default MAX_ROUND
--   opts.seed          : seed RNG (default os.time)
--   opts.first_order   : paksa 1/2 (default: CP lebih tinggi menyerang duluan)
--   opts.defense_name  : nama sisi kanan (default team.name)
--   opts.is_robot      : true -> client menerjemahkan defense_name via TextParameter
-- return report (cs.BattleReport), result
--   result = {is_win, star, rounds, die_num, attack_hurt, defense_hurt,
--             attack_power, defense_power, survivors}
-- -----------------------------------------------------------------------------
function OfflineBattleBuilder.fight(opts)
    local B = OfflineBattleBuilder
    local attacker = assert(opts.attacker, "attacker wajib")
    local waves = opts.waves
    if not waves then
        assert(opts.defender, "defender/waves wajib")
        waves = {opts.defender}
    end
    local ctx = {
        rng = newRng(opts.seed or (os.time() + math.floor((os.clock() or 0) * 1000))),
        maxRound = opts.max_round or B.MAX_ROUND,
        demo = opts.demo == true,
        sides = {{}, {}},
        skillSet = {},
        hurt = {0, 0},
        totalRounds = 0,
    }
    for _, u in ipairs(attacker.units) do
        table.insert(ctx.sides[1], makeFighter(u, 1, ctx.rng, opts))
    end
    local startCount = #ctx.sides[1]

    local defensePower = 0
    for _, t in ipairs(waves) do
        defensePower = math.max(defensePower, t.power or sumPower(t.units))
    end
    local attackPower = attacker.power or sumPower(attacker.units)
    local firstOrder = opts.first_order or ((attackPower >= defensePower) and 1 or 2)

    local waveMsgs = {}
    local win = startCount > 0
    for wi, team in ipairs(waves) do
        ctx.sides[2] = {}
        for _, u in ipairs(team.units) do
            table.insert(ctx.sides[2], makeFighter(u, 2, ctx.rng, opts))
        end
        -- preload: semua skill di kedua sisi
        for side = 1, 2 do
            for _, f in ipairs(ctx.sides[side]) do
                for _, sid in ipairs(f.skills) do
                    if sid > 2 then
                        ctx.skillSet[sid] = true
                    end
                end
            end
        end
        if #ctx.sides[1] == 0 or not sideAlive(ctx.sides[1]) then
            win = false
            break
        end
        table.insert(waveMsgs, runWave(ctx, wi, firstOrder))
        if sideAlive(ctx.sides[2]) then
            win = false
            break
        end
    end
    if #waveMsgs == 0 then
        -- tim kosong: tetap kirim 1 wave valid agar client tidak crash
        table.insert(waveMsgs, {members = {}, members_final = {}, rounds = {}, first_order = firstOrder, index = 1})
    end

    local survivors = 0
    for _, f in ipairs(ctx.sides[1]) do
        if f.alive then
            survivors = survivors + 1
        end
    end
    local dieNum = startCount - survivors
    local star = 0
    if win then
        star = (dieNum == 0) and 3 or ((dieNum == 1) and 2 or 1)
    end

    local skillIds = {}
    for sid in pairs(ctx.skillSet) do
        table.insert(skillIds, sid)
    end
    table.sort(skillIds)

    local defender = waves[#waves]
    local report = {
        waves = waveMsgs,
        pk_type = opts.pk_type or B.PK_PVE,
        is_win = win,
        skill_ids = skillIds,
        attack_name = opts.attack_name or attacker.name or "",
        attack_base_id = attacker.base_id or 0,
        attack_power = attackPower,
        attack_hurt = ctx.hurt[1],
        defense_name = opts.defense_name or defender.name or "",
        defense_base_id = defender.base_id or 0,
        defense_power = defensePower,
        attack_officer_level = attacker.officer_level or 0,
        defense_officer_level = defender.officer_level or 0,
        max_round_num = ctx.maxRound,
        first_order = firstOrder,
        is_robot = opts.is_robot == true,
        attack_info = {head_frame_id = 0, titile_id = 0, user_level = opts.attack_level or 0, avatar_skin_id = 0},
        defense_info = {head_frame_id = 0, titile_id = 0, user_level = opts.defense_level or 0, avatar_skin_id = 0},
    }
    local result = {
        is_win = win,
        star = star,
        rounds = ctx.totalRounds,
        die_num = dieNum,
        attack_hurt = ctx.hurt[1],
        defense_hurt = ctx.hurt[2],
        attack_power = attackPower,
        defense_power = defensePower,
        survivors = survivors,
    }
    return report, result
end

-- Bit bintang elite (stage_star: bit1 menang, bit2 <= N ronde, bit3 tanpa korban)
function OfflineBattleBuilder.eliteStarBits(result, roundLimit)
    if not result.is_win then
        return 0
    end
    local bits = 1
    if result.rounds <= (roundLimit or 8) then
        bits = bits + 2
    end
    if result.die_num == 0 then
        bits = bits + 4
    end
    return bits
end

-- -----------------------------------------------------------------------------
-- Cache laporan (RAM, maks REPORT_CACHE) & handler C2S_GetNormalBattleReport
-- -----------------------------------------------------------------------------
local _reports = {}
local _order = {}
local _nextId = nil

function OfflineBattleBuilder.storeReport(report)
    if not _nextId then
        _nextId = (os.time() % 100000000) * 100
    end
    _nextId = _nextId + 1
    local id = _nextId
    _reports[id] = report
    table.insert(_order, id)
    while #_order > OfflineBattleBuilder.REPORT_CACHE do
        local old = table.remove(_order, 1)
        _reports[old] = nil
    end
    return id
end

-- Batch 5: simpan report dengan id tetap (replay yang dibangun ulang dari spec tersimpan
-- di save -> id lama di log Arena/Camp Race tetap valid setelah game dibuka ulang)
function OfflineBattleBuilder.storeReportAs(id, report)
    id = tonumber(id)
    if not id then
        return OfflineBattleBuilder.storeReport(report)
    end
    if not _reports[id] then
        table.insert(_order, id)
    end
    _reports[id] = report
    while #_order > OfflineBattleBuilder.REPORT_CACHE do
        local old = table.remove(_order, 1)
        _reports[old] = nil
    end
    return id
end

function OfflineBattleBuilder.getReport(id)
    return _reports[tonumber(id) or -1]
end

-- fight + simpan sekaligus: return reportId, result, report
function OfflineBattleBuilder.fightAndStore(opts)
    local report, result = OfflineBattleBuilder.fight(opts)
    local id = OfflineBattleBuilder.storeReport(report)
    return id, result, report
end

local function onGetNormalBattleReport(r, id, msg)
    local report = OfflineBattleBuilder.getReport(msg.report_id)
    if not report then
        log("report %s tidak ada di cache", tostring(msg.report_id))
        r:reply(id, {ret = MessageErrorConst.RET_ERROR}, {silent = true})
        return
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, report = report, is_begin = true, is_end = true})
end

function OfflineBattleBuilder.register(router)
    local c2s = MessageIDConst.ID_C2S_GetNormalBattleReport
    if c2s then
        router:register(c2s, onGetNormalBattleReport)
    end
end

return OfflineBattleBuilder
