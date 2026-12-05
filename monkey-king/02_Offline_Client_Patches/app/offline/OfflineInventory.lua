-- =============================================================================
-- OfflineInventory.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_4 / Plan 11-12 : Dompet akun (mata uang, stamina, item, fragment, hero)
--                        + perakit paket sinkron S2C_OpObject.
--
-- Pemakaian:
--   local Inv = require("app.offline.OfflineInventory")
--   local op = Inv.newOp(acc)
--   Inv.cost(acc, op, 5, 3, 1000)          -- kurangi 1000 gold (type 5 resource)
--   Inv.add(acc, op, 6, 10001, 3)          -- tambah 3 item 10001
--   Inv.touchHero(acc, op, heroEntry)      -- tandai hero berubah (update)
--   Inv.flush(r, op)                       -- push S2C_OpObject bila ada perubahan
--
-- Tipe award (TypeConvertHelper): 1 hero, 2 equipment, 5 resource, 6 item, 7 fragment
-- Resource: 4 stamina & 5 energi -> recovers; 6 = EXP akun (role.exp); lainnya ->
--           currencies[id] (1 jade/仙玉, 3 gold/银两, ...).
-- =============================================================================

local OfflineInventory = {}

OfflineInventory.TYPE_HERO      = 1
OfflineInventory.TYPE_EQUIPMENT = 2
OfflineInventory.TYPE_RESOURCE  = 5
OfflineInventory.TYPE_ITEM      = 6
OfflineInventory.TYPE_FRAGMENT  = 7

-- Batch 7 / Plan 21: koleksi (TypeConvertHelper)
OfflineInventory.TYPE_AVATAR           = 9
OfflineInventory.TYPE_PET              = 10
OfflineInventory.TYPE_SILKBAG          = 11
OfflineInventory.TYPE_HEAD_FRAME       = 17
OfflineInventory.TYPE_ARTIFACT_SOUL    = 30
OfflineInventory.TYPE_KEEPSAKE         = 31
OfflineInventory.TYPE_TITLE            = 32
OfflineInventory.TYPE_HERO_SKIN        = 33
OfflineInventory.TYPE_SPELLS           = 35
OfflineInventory.TYPE_SUPREME_TREASURE = 38
OfflineInventory.TYPE_BATTLE_SOUL      = 40
OfflineInventory.TYPE_HERO_SOUL        = 42
OfflineInventory.TYPE_MOUNT            = 44
OfflineInventory.TYPE_MOUNT_EQUIPMENT  = 45
OfflineInventory.TYPE_IMMORTAL_ARTIFACT = 48

OfflineInventory.RES_JADE  = 1
OfflineInventory.RES_GOLD  = 3
OfflineInventory.RES_VIT   = 4
OfflineInventory.RES_SPIRIT = 5
OfflineInventory.RES_EXP   = 6

local function db()
    return G_OfflineDB
end

local function mod(acc, name)
    acc.modules = acc.modules or {}
    if type(acc.modules[name]) ~= "table" then
        acc.modules[name] = {}
    end
    return acc.modules[name]
end

function OfflineInventory.newOp(acc)
    return {
        acc = acc,
        currency = {},   -- [id] = true
        recover = {},
        item = {},
        fragment = {},
        hero_update = {},  -- [heroId] = entry
        hero_insert = {},
        equip_update = {},
        equip_insert = {},
        role_exp = 0,
        changed = false,
        -- Batch 7 / Plan 21
        title_insert = {}, frame_insert = {}, title_cur = false, frame_cur = false,
        pet_insert = {}, silkbag_insert = {}, skin_insert = {}, soul_insert = {}, mount_insert = {},
        new_titles = {},   -- award title/frame baru -> S2C_TitleFrameNotify
        -- Batch 7.5 / Plan 21A: koleksi yang berubah (equip/level/star) -> section update
        pet_update = {}, silkbag_update = {}, skin_update = {}, soul_update = {}, mount_update = {},
        -- PLAN FIX 11: misc_objects baru yang terpetakan ke ResPhoto (Rune/PetEquip/WizardEquip)
        misc_insert = {},
        -- PLAN FIX 21: flag sinkronisasi modul khusus (Spirit, Avatar, Keepsake, Magic, SupremeTreasure, GodSoul, ImmortalArtifact)
        artifact_soul_dirty = false,
        avatar_dirty = false,
        keepsake_dirty = false,
        magic_dirty = false,
        supreme_treasure_dirty = false,
        god_soul_dirty = false,
        immortal_artifact_dirty = false,
        mount_equip_dirty = false,
    }
end

-- Batch 7.5 / Plan 21A: tandai entri koleksi berubah (kind = pet|silkbag|skin|soul|mount)
-- key = id unit (pet/silkbag/mount) atau base_id (skin/soul)
function OfflineInventory.touchCollection(acc, op, kind, key)
    if not op or key == nil then
        return
    end
    local ins, upd = op[kind .. "_insert"], op[kind .. "_update"]
    if not upd then
        op[kind .. "_update"] = {}
        upd = op[kind .. "_update"]
    end
    if not (ins and ins[key]) then
        upd[key] = true
    end
    op.changed = true
end

-- -----------------------------------------------------------------------------
-- Koleksi: Title / Head Frame / Skin / Pet / Silkbag / Battle Soul / Mount
-- -----------------------------------------------------------------------------
function OfflineInventory.titleFrame(acc)
    local tf = mod(acc, "title_frame")
    tf.titles = tf.titles or {}     -- ["id"] = expire_time (0 = permanen)
    tf.frames = tf.frames or {}
    tf.red_titles = tf.red_titles or {}
    tf.red_frames = tf.red_frames or {}
    if next(tf.frames) == nil then
        tf.frames["1"] = 0          -- head_frame 1 = bingkai default
    end
    return tf
end

function OfflineInventory.collection(acc)
    local c = mod(acc, "collection")
    c.pets = c.pets or {}
    c.silkbags = c.silkbags or {}
    c.skins = c.skins or {}
    c.souls = c.souls or {}
    c.mounts = c.mounts or {}
    c.next_id = c.next_id or 1
    return c
end

local function collectId(acc, c)
    local id = acc.uid * 1000 + 800 + c.next_id
    c.next_id = c.next_id + 1
    return id
end

local function skinHeroId(skinId)
    local ok, m = pcall(require, "app.config.hero_skin")
    if ok and m then
        local okG, row = pcall(m.get, skinId)
        if okG and row then
            local okF, v = pcall(function() return row.hero_id end)
            if okF and tonumber(v) then
                return tonumber(v)
            end
        end
    end
    return 0
end

local function addCollection(acc, op, rtype, value, delta)
    local T = OfflineInventory
    if rtype == T.TYPE_TITLE or rtype == T.TYPE_HEAD_FRAME then
        local tf = T.titleFrame(acc)
        local map = (rtype == T.TYPE_TITLE) and tf.titles or tf.frames
        local red = (rtype == T.TYPE_TITLE) and tf.red_titles or tf.red_frames
        if map[tostring(value)] == nil then
            map[tostring(value)] = 0
            red[tostring(value)] = true
            if op then
                local ins = (rtype == T.TYPE_TITLE) and op.title_insert or op.frame_insert
                ins[value] = true
                table.insert(op.new_titles, {type = rtype, value = value, size = 1})
            end
        end
        return true
    end
    local c = T.collection(acc)
    if rtype == T.TYPE_HERO_SKIN then
        if not c.skins[tostring(value)] then
            c.skins[tostring(value)] = {base_id = value, hero_id = skinHeroId(value), is_unlock = true}
            if op then op.skin_insert[value] = c.skins[tostring(value)] end
        end
        return true
    elseif rtype == T.TYPE_BATTLE_SOUL then
        if not c.souls[tostring(value)] then
            c.souls[tostring(value)] = {
                base_id = value,
                is_battle = false,
                star = 0,
                level = {level = 1, pos_id = {}},
                talent = {},
                biography_record = {},
                scars = {},
                battle_pos = 0,
                handle = 0,
            }
            if op then op.soul_insert[value] = c.souls[tostring(value)] end
        end
        return true
    end
    for _ = 1, math.max(delta, 1) do
        local id = collectId(acc, c)
        if rtype == T.TYPE_PET then
            local p = {id = id, base_id = value, level = 1, exp = 0, star = 0, team = 0, position = 0, awake_base_id = 0}
            c.pets[tostring(id)] = p
            if op then op.pet_insert[id] = p end
        elseif rtype == T.TYPE_SILKBAG then
            local s = {id = id, base_id = value}
            c.silkbags[tostring(id)] = s
            if op then op.silkbag_insert[id] = s end
        elseif rtype == T.TYPE_MOUNT then
            local m = {id = id, base_id = value, level = 1, exp = 0}
            c.mounts[tostring(id)] = m
            if op then op.mount_insert[id] = m end
        else
            return false
        end
    end
    return true
end
OfflineInventory.addCollection = addCollection

local COLLECTION_TYPES = {[10] = true, [11] = true, [17] = true, [32] = true, [33] = true, [40] = true, [44] = true}
OfflineInventory.COLLECTION_TYPES = COLLECTION_TYPES

-- section S2C_OpObject untuk koleksi (insert = semua bila full = true)
function OfflineInventory.buildCollectionOp(acc, op, full)
    local T = OfflineInventory
    local msg = {}
    local tf = T.titleFrame(acc)
    local function idsOf(set)
        local list = {}
        for k in pairs(set) do table.insert(list, tonumber(k)) end
        table.sort(list)
        return list
    end
    local function entries(ids, map)
        local list = {}
        for _, id in ipairs(ids) do
            table.insert(list, {id = id, expire_time = tonumber(map[tostring(id)]) or 0})
        end
        return list
    end
    local tIns = full and idsOf(tf.titles) or (op and idsOf(op.title_insert) or {})
    if #tIns > 0 or full or (op and op.title_cur) then
        msg.title = {cur_title = tonumber(acc.role and acc.role.title) or 0, red_point_id = idsOf(tf.red_titles)}
        if #tIns > 0 then msg.title.insert = entries(tIns, tf.titles) end
    end
    local fIns = full and idsOf(tf.frames) or (op and idsOf(op.frame_insert) or {})
    if #fIns > 0 or full or (op and op.frame_cur) then
        msg.head_frame = {cur_head_frame = tonumber(acc.role and acc.role.head_frame_id) or 0, red_point_id = idsOf(tf.red_frames)}
        if #fIns > 0 then msg.head_frame.insert = entries(fIns, tf.frames) end
    end
    local c = T.collection(acc)
    local function listOf(set, map, build)
        local list, keys = {}, {}
        for k in pairs(set or {}) do table.insert(keys, tonumber(k)) end
        table.sort(keys)
        for _, k in ipairs(keys) do
            local v = map[tostring(k)]
            if v then table.insert(list, build(v)) end
        end
        return list
    end
    local function section(kind, map, build)
        local insSet = {}
        if full then
            for k in pairs(map) do insSet[tonumber(k)] = true end
        elseif op then
            insSet = op[kind .. "_insert"] or {}
        end
        local ins = listOf(insSet, map, build)
        local upd = (op and not full) and listOf(op[kind .. "_update"], map, build) or {}
        if #ins == 0 and #upd == 0 then
            return nil
        end
        local t = {}
        if #ins > 0 then t.insert = ins end
        if #upd > 0 then t.update = upd end
        return t
    end
    msg.pet = section("pet", c.pets, function(p)
        return {id = p.id, base_id = p.base_id, level = p.level or 1, exp = p.exp or 0, star = p.star or 0,
                team = p.team or 0, position = p.position or 0, awake_base_id = p.awake_base_id or 0}
    end)
    msg.silkbag = section("silkbag", c.silkbags, function(s) return {id = s.id, base_id = s.base_id} end)
    msg.skin = section("skin", c.skins, function(s)
        return {base_id = s.base_id, hero_id = s.hero_id or 0, is_unlock = s.is_unlock ~= false}
    end)
    msg.battleSoul = section("soul", c.souls, OfflineInventory.buildBattleSoul)
    msg.mount = section("mount", c.mounts, OfflineInventory.buildMount)
    return msg
end

function OfflineInventory.buildBattleSoul(s)
    local lv = 1
    local posId = {}
    if type(s.level) == "table" then
        lv = tonumber(s.level.level) or 1
        if type(s.level.pos_id) == "table" then
            posId = s.level.pos_id
        end
    elseif tonumber(s.level) then
        lv = tonumber(s.level)
    end
    return {
        base_id = tonumber(s.base_id) or 0,
        is_battle = s.is_battle == true,
        star = tonumber(s.star) or 0,
        level = {level = lv, pos_id = posId},
        talent = type(s.talent) == "table" and s.talent or {},
        biography_record = type(s.biography_record) == "table" and s.biography_record or {},
        scars = type(s.scars) == "table" and s.scars or {},
        battle_pos = tonumber(s.battle_pos) or 0,
        handle = tonumber(s.handle) or 0,
    }
end

function OfflineInventory.buildMount(m)
    local quals = {}
    if type(m.qualifications) == "table" and #m.qualifications > 0 then
        for _, q in ipairs(m.qualifications) do
            table.insert(quals, {Key = tonumber(q.Key) or 1, Value = tonumber(q.Value) or 100})
        end
    else
        quals = {{Key = 1, Value = 100}, {Key = 2, Value = 100}, {Key = 3, Value = 100}, {Key = 4, Value = 100}}
    end
    local pellets = {}
    if type(m.pellets) == "table" then
        for k, v in pairs(m.pellets) do
            local kid = tonumber(k)
            if kid and (tonumber(v) or 0) > 0 then
                table.insert(pellets, {Key = kid, Value = tonumber(v)})
            end
        end
        table.sort(pellets, function(a, b) return a.Key < b.Key end)
    end
    local assists = {}
    if type(m.assistMounts) == "table" then
        for k, v in pairs(m.assistMounts) do
            local kid = tonumber(k)
            if kid and (tonumber(v) or 0) > 0 then
                table.insert(assists, {Key = kid, Value = tonumber(v)})
            end
        end
        table.sort(assists, function(a, b) return a.Key < b.Key end)
    end
    local color = tonumber(m.color) or 0
    if color <= 0 then
        local ok, mCfg = pcall(require, "app.config.mount")
        if ok and mCfg and mCfg.get then
            local okR, row = pcall(mCfg.get, tonumber(m.base_id) or 0)
            if okR and row then
                local okC, c = pcall(function() return row.color end)
                if okC and tonumber(c) then color = tonumber(c) end
            end
        end
    end
    return {
        id = tonumber(m.id) or 0,
        base_id = tonumber(m.base_id) or 0,
        qualifications = quals,
        level = math.max(tonumber(m.level) or 1, 1),
        skill_list = type(m.skill_list) == "table" and m.skill_list or {},
        exp = tonumber(m.exp) or 0,
        channeling = tonumber(m.channeling) or 0,
        evolution_level = math.max(tonumber(m.evolution_level) or 1, 1),
        evolution_sub_level = tonumber(m.evolution_sub_level) or 0,
        color = color,
        pellets = pellets,
        enchant_tag = m.enchant_tag == true,
        book_tag = m.book_tag == true,
        evolution_up_weight = tonumber(m.evolution_up_weight) or 0,
        isFirst = m.isFirst == true,
        equipments = type(m.equipments) == "table" and m.equipments or {},
        assistMounts = assists,
        assistOtherMount = tonumber(m.assistOtherMount) or 0,
        unionMount = tonumber(m.unionMount) or 0,
        unionOtherMount = tonumber(m.unionOtherMount) or 0,
        alchemy_id = tonumber(m.alchemy_id) or 0,
    }
end

-- -----------------------------------------------------------------------------
-- Batch 8 / Plan 22: skin terpasang (Hero.curskin) - HeroSkinView/HeroUnitData membaca
-- heroUnit:getCurskin(), sumbernya acc.modules.collection.skin_equip[base_id] = skinId
-- -----------------------------------------------------------------------------
local function equippedSkin(acc, baseId)
    local c = acc.modules and acc.modules.collection
    local eq = type(c) == "table" and c.skin_equip or nil
    if type(eq) ~= "table" then
        return 0
    end
    return tonumber(eq[tostring(baseId)]) or 0
end

-- pasang skinId ke semua hero ber-base_id sama; hero yang berubah ditandai di op
function OfflineInventory.applyHeroSkin(acc, op, baseId, skinId)
    baseId, skinId = tonumber(baseId) or 0, tonumber(skinId) or 0
    local heroes = mod(acc, "heroes")
    local changed = {}
    for _, h in pairs(heroes.list or {}) do
        if tonumber(h.base_id) == baseId and (tonumber(h.curskin) or 0) ~= skinId then
            h.curskin = skinId
            OfflineInventory.touchHero(acc, op, h)
            table.insert(changed, h)
        end
    end
    return changed
end

-- samakan curskin semua hero dengan skin_equip (dipanggil saat login / ensureStarterData)
function OfflineInventory.syncHeroSkins(acc)
    local heroes = mod(acc, "heroes")
    for _, h in pairs(heroes.list or {}) do
        local s = equippedSkin(acc, h.base_id)
        if s ~= 0 or h.curskin ~= nil then
            h.curskin = s
        end
    end
end

-- -----------------------------------------------------------------------------
-- Baca saldo
-- -----------------------------------------------------------------------------
function OfflineInventory.getCurrency(acc, id)
    acc.currencies = acc.currencies or {}
    return tonumber(acc.currencies[tostring(id)]) or 0
end

function OfflineInventory.getItem(acc, id)
    return tonumber(mod(acc, "items")[tostring(id)]) or 0
end

function OfflineInventory.getFragment(acc, id)
    return tonumber(mod(acc, "fragments")[tostring(id)]) or 0
end

function OfflineInventory.getAmount(acc, rtype, value)
    rtype, value = tonumber(rtype) or 0, tonumber(value) or 0
    if rtype == OfflineInventory.TYPE_RESOURCE then
        if value == OfflineInventory.RES_VIT or value == OfflineInventory.RES_SPIRIT then
            local rec = acc.recovers and acc.recovers[tostring(value)]
            return rec and rec.num or 0
        end
        return OfflineInventory.getCurrency(acc, value)
    elseif rtype == OfflineInventory.TYPE_ITEM then
        return OfflineInventory.getItem(acc, value)
    elseif rtype == OfflineInventory.TYPE_FRAGMENT then
        return OfflineInventory.getFragment(acc, value)
    elseif rtype == OfflineInventory.TYPE_ARTIFACT_SOUL then
        local st = acc.modules and acc.modules.artifact_soul
        return (type(st) == "table" and type(st.souls) == "table" and st.souls[tostring(value)]) and 1 or 0
    elseif rtype == OfflineInventory.TYPE_AVATAR then
        local st = acc.modules and acc.modules.avatars
        if type(st) == "table" and type(st.list) == "table" then
            local total = 0
            for _, av in pairs(st.list) do
                if type(av) == "table" and tonumber(av.base_id) == value then
                    total = total + math.max(tonumber(av.num) or 1, 1)
                end
            end
            return total
        end
        return 0
    elseif rtype == OfflineInventory.TYPE_KEEPSAKE then
        local st = acc.modules and acc.modules.keepsakes
        if type(st) == "table" and type(st.list) == "table" then
            local cnt = 0
            for _, ks in pairs(st.list) do
                if type(ks) == "table" and tonumber(ks.base_id) == value then cnt = cnt + 1 end
            end
            return cnt
        end
        return 0
    elseif rtype == OfflineInventory.TYPE_SPELLS then
        local st = acc.modules and acc.modules.magic
        return (type(st) == "table" and type(st.spells) == "table" and st.spells[tostring(value)]) and 1 or 0
    elseif rtype == OfflineInventory.TYPE_SUPREME_TREASURE then
        local st = acc.modules and acc.modules.supreme_treasure
        return (type(st) == "table" and type(st.treasures) == "table" and st.treasures[tostring(value)]) and 1 or 0
    elseif rtype == OfflineInventory.TYPE_HERO_SOUL then
        local st = acc.modules and acc.modules.god_souls
        if type(st) == "table" and type(st.list) == "table" then
            local cnt = 0
            for _, gs in pairs(st.list) do
                if type(gs) == "table" and tonumber(gs.baseId or gs.base_id) == value then cnt = cnt + 1 end
            end
            return cnt
        end
        return 0
    elseif rtype == OfflineInventory.TYPE_IMMORTAL_ARTIFACT then
        local st = acc.modules and acc.modules.immortal_artifacts
        return (type(st) == "table" and type(st.list) == "table" and st.list[tostring(value)]) and 1 or 0
    elseif rtype == OfflineInventory.TYPE_MOUNT_EQUIPMENT then
        local me = acc.modules and acc.modules.mount_ext
        if type(me) == "table" and type(me.equips) == "table" then
            local cnt = 0
            for _, eq in pairs(me.equips) do
                if type(eq) == "table" and tonumber(eq.baseId or eq.base_id) == value then cnt = cnt + 1 end
            end
            return cnt
        end
        return 0
    elseif rtype > 0 and not COLLECTION_TYPES[rtype] and rtype ~= OfflineInventory.TYPE_HERO
           and rtype ~= OfflineInventory.TYPE_EQUIPMENT then
        return tonumber(mod(acc, "misc_objects")[rtype .. ":" .. value]) or 0
    end
    return 0
end

-- -----------------------------------------------------------------------------
-- Ubah saldo (delta boleh negatif, saldo tidak pernah < 0)
-- -----------------------------------------------------------------------------
local function changeMap(map, id, delta)
    local key = tostring(id)
    local v = (tonumber(map[key]) or 0) + delta
    if v < 0 then
        v = 0
    end
    map[key] = v
    return v
end

-- -----------------------------------------------------------------------------
-- PLAN FIX 12: Duplikat Hero -> Fragmen & Auto-Migrasi Save Lama
-- -----------------------------------------------------------------------------
local DEFAULT_HERO_FRAG_NUM = {[3] = 10, [4] = 40, [5] = 80, [6] = 120, [7] = 160}

local function safeCfgField(cfg, key, default)
    if not cfg then
        return default
    end
    local ok, v = pcall(function() return cfg[key] end)
    if ok and v ~= nil then
        return v
    end
    return default
end

-- Baca info fragmen & daur ulang hero (ReadOnlyTable-safe)
function OfflineInventory.heroFragmentInfo(baseId)
    baseId = tonumber(baseId) or 0
    local info = {
        fragment_id = 0,
        fragment_num = 0,
        color = 0,
        recycle_type = 0,
        recycle_value = 0,
        recycle_size = 0,
    }
    if baseId <= 0 then
        return info
    end
    local okH, heroMod = pcall(require, "app.config.hero")
    if not okH or not heroMod or not heroMod.get then
        return info
    end
    local okRow, hRow = pcall(heroMod.get, baseId)
    if not okRow or not hRow then
        return info
    end
    local color = tonumber(safeCfgField(hRow, "color", 0)) or 0
    local fragId = tonumber(safeCfgField(hRow, "fragment_id", 0)) or 0
    info.color = color
    info.fragment_id = fragId
    if fragId <= 0 then
        return info
    end
    local fragNum = DEFAULT_HERO_FRAG_NUM[color] or 0
    local okF, fragMod = pcall(require, "app.config.fragment")
    if okF and fragMod and fragMod.get then
        local okFR, fRow = pcall(fragMod.get, fragId)
        if okFR and fRow then
            local cfgNum = tonumber(safeCfgField(fRow, "fragment_num", 0)) or 0
            if cfgNum > 0 then
                fragNum = cfgNum
            end
            info.recycle_type = tonumber(safeCfgField(fRow, "recycle_type", 0)) or 0
            info.recycle_value = tonumber(safeCfgField(fRow, "recycle_value", 0)) or 0
            info.recycle_size = tonumber(safeCfgField(fRow, "recycle_size", 0)) or 0
        end
    end
    info.fragment_num = fragNum
    return info
end

-- Cek apakah akun sudah memiliki unit hero dengan base_id tertentu
function OfflineInventory.hasHeroBaseId(acc, baseId)
    baseId = tonumber(baseId) or 0
    if baseId <= 0 then
        return nil
    end
    local list = acc and acc.modules and acc.modules.heroes and acc.modules.heroes.list
    if type(list) ~= "table" then
        return nil
    end
    for _, h in pairs(list) do
        if type(h) == "table" and tonumber(h.base_id) == baseId then
            return h
        end
    end
    return nil
end

-- Auto-migrasi save lama (idempoten): gabungkan duplikat kartu hero -> fragmen,
-- pertahankan 1 kopi terbaik per base_id tanpa merusak formasi maupun equipment.
function OfflineInventory.deduplicateHeroes(acc)
    local heroes = acc and acc.modules and acc.modules.heroes
    if type(heroes) ~= "table" or type(heroes.list) ~= "table" then
        return 0
    end
    local f = acc.modules and acc.modules.formation
    local inFormation = {}
    if type(f) == "table" then
        for _, hid in ipairs(f.hero_ids or {}) do
            local n = tonumber(hid) or 0
            if n > 0 then
                inFormation[n] = true
            end
        end
        for _, hid in ipairs(f.backup_hero_ids or {}) do
            local n = tonumber(hid) or 0
            if n > 0 then
                inFormation[n] = true
            end
        end
    end

    local groups = {}
    local baseIds = {}
    for _, h in pairs(heroes.list) do
        if type(h) == "table" then
            local bid = tonumber(h.base_id) or 0
            if bid > 0 then
                if not groups[bid] then
                    groups[bid] = {}
                    table.insert(baseIds, bid)
                end
                table.insert(groups[bid], h)
            end
        end
    end
    table.sort(baseIds)

    local removedCount = 0
    local formChanged = false
    local eqList = acc.modules and acc.modules.equipments and acc.modules.equipments.list
    local eqSlots = acc.modules and acc.modules.equip_slots

    local function cmpBest(a, b)
        local am, bm = (a.is_main == true) and 1 or 0, (b.is_main == true) and 1 or 0
        if am ~= bm then return am > bm end
        local af = inFormation[tonumber(a.id) or 0] and 1 or 0
        local bf = inFormation[tonumber(b.id) or 0] and 1 or 0
        if af ~= bf then return af > bf end
        local alv, blv = tonumber(a.level) or 1, tonumber(b.level) or 1
        if alv ~= blv then return alv > blv end
        local ark, brk = tonumber(a.rank_lv) or 0, tonumber(b.rank_lv) or 0
        if ark ~= brk then return ark > brk end
        local ast, bst = tonumber(a.star_level) or 0, tonumber(b.star_level) or 0
        if ast ~= bst then return ast > bst end
        local aaw, baw = tonumber(a.awaken_level) or 0, tonumber(b.awaken_level) or 0
        if aaw ~= baw then return aaw > baw end
        local aex, bex = tonumber(a.exp) or 0, tonumber(b.exp) or 0
        if aex ~= bex then return aex > bex end
        return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
    end

    for _, bid in ipairs(baseIds) do
        local group = groups[bid]
        if #group > 1 then
            table.sort(group, cmpBest)
            local keep = group[1]
            local keepId = tonumber(keep.id) or 0
            local finfo = OfflineInventory.heroFragmentInfo(bid)
            local keepInForm = false
            if type(f) == "table" and type(f.hero_ids) == "table" then
                for slot = 1, 6 do
                    if (tonumber(f.hero_ids[slot]) or 0) == keepId then
                        keepInForm = true
                        break
                    end
                end
            end

            for i = 2, #group do
                local dup = group[i]
                if dup.is_main ~= true then
                    local dupId = tonumber(dup.id) or 0
                    if type(f) == "table" and type(f.hero_ids) == "table" then
                        for slot = 1, 6 do
                            if (tonumber(f.hero_ids[slot]) or 0) == dupId then
                                if not keepInForm then
                                    f.hero_ids[slot] = keepId
                                    keepInForm = true
                                    inFormation[keepId] = true
                                else
                                    f.hero_ids[slot] = 0
                                    if type(f.embattle) == "table" then
                                        f.embattle[slot] = 0
                                    end
                                    if type(eqSlots) == "table" then
                                        eqSlots[tostring(slot)] = nil
                                    end
                                end
                                formChanged = true
                            end
                        end
                    end
                    if type(eqList) == "table" then
                        for _, eq in pairs(eqList) do
                            if type(eq) == "table" and (tonumber(eq.hero_id) or 0) == dupId then
                                eq.hero_id = 0
                            end
                        end
                    end
                    heroes.list[tostring(dup.id)] = nil
                    heroes.list[dup.id] = nil
                    if finfo and finfo.fragment_id > 0 and finfo.fragment_num > 0 then
                        changeMap(mod(acc, "fragments"), finfo.fragment_id, finfo.fragment_num)
                    end
                    removedCount = removedCount + 1
                end
            end
        end
    end

    if formChanged then
        local okHT, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
        if okHT and HT and HT.normalizeEmbattle then
            HT.normalizeEmbattle(acc)
        end
    end
    if removedCount > 0 and db() then
        db():markServerDirty(acc.server_id)
    end
    return removedCount
end

-- Hero baru dari award type 1 (value = base_id)
function OfflineInventory.createHero(acc, baseId, op)
    local heroes = mod(acc, "heroes")
    heroes.list = heroes.list or {}
    heroes.next_index = heroes.next_index or 1
    local id = acc.uid * 100 + heroes.next_index
    while heroes.list[tostring(id)] do
        heroes.next_index = heroes.next_index + 1
        id = acc.uid * 100 + heroes.next_index
    end
    heroes.next_index = heroes.next_index + 1
    local h = {id = id, base_id = tonumber(baseId) or 0, level = 1, exp = 0, rank_lv = 0, star_level = 0}
    local skin = equippedSkin(acc, h.base_id)      -- Batch 8: skin sudah dipasang utk base_id ini
    if skin ~= 0 then
        h.curskin = skin
    end
    heroes.list[tostring(id)] = h
    if op then
        op.hero_insert[id] = h
        op.changed = true
    end
    return h
end

-- Equipment baru dari award type 2 (value = base_id)
function OfflineInventory.createEquipment(acc, baseId, op)
    local eq = mod(acc, "equipments")
    eq.list = eq.list or {}
    eq.next_index = eq.next_index or 1
    local id = acc.uid * 1000 + 500 + eq.next_index
    eq.next_index = eq.next_index + 1
    local e = {id = id, base_id = tonumber(baseId) or 0, level = 1, star = 0, rank = 0, r_level = 0, r_exp = 0,
               time = db() and db():getServerTime(acc.server_id) or os.time(),
               imprint = {imprints = {}, temp_imprint = {}}}
    eq.list[tostring(id)] = e
    if op then
        op.equip_insert[id] = e
        op.changed = true
    end
    return e
end

-- PLAN FIX 21: Penanganan penuh tipe hadiah modul khusus (TYPE_ARTIFACT_SOUL = 30, Avatar, Keepsake, Spells, SupremeTreasure, GodSoul, ImmortalArtifact)
local function nextModuleUid(acc, map, baseOffset)
    local maxId = (tonumber(acc.uid) or 1) * 1000 + baseOffset
    for k, v in pairs(map or {}) do
        local n = tonumber(type(v) == "table" and v.id or k) or 0
        if n >= maxId then
            maxId = n
        end
    end
    return maxId + 1
end

local function addSpecialModuleAward(acc, op, rtype, value, delta)
    local T = OfflineInventory
    if rtype == T.TYPE_ARTIFACT_SOUL then
        local st = mod(acc, "artifact_soul")
        st.souls = type(st.souls) == "table" and st.souls or {}
        st.gems = type(st.gems) == "table" and st.gems or {}
        local starBase, fragId, fragNum = 0, 0, 10
        local okA, asMod = pcall(require, "app.config.artifact_soul")
        if okA and asMod and asMod.get then
            local okR, row = pcall(asMod.get, value)
            if okR and row then
                starBase = tonumber(safeCfgField(row, "star_base", 0)) or 0
                fragId = tonumber(safeCfgField(row, "fragment", 0)) or 0
            end
        end
        if fragId > 0 then
            local okF, fMod = pcall(require, "app.config.fragment")
            if okF and fMod and fMod.get then
                local okFR, fRow = pcall(fMod.get, fragId)
                if okFR and fRow then
                    local cfgNum = tonumber(safeCfgField(fRow, "fragment_num", 0)) or 0
                    if cfgNum > 0 then fragNum = cfgNum end
                end
            end
        end
        for _ = 1, math.max(delta, 1) do
            if not st.souls[tostring(value)] then
                st.souls[tostring(value)] = {
                    id = value,
                    star = starBase,
                    cul_val = 0,
                    cul_vals = {0, 0, 0, 0},
                    tag = false,
                    slots = {},
                    gem_extra = 0,
                }
                if op then op.artifact_soul_dirty = true end
            elseif fragId > 0 then
                -- Duplikat Spirit -> konversi ke fragmen sesuai artifact_soul.fragment & fragment.fragment_num
                changeMap(mod(acc, "fragments"), fragId, fragNum)
                if op then op.fragment[fragId] = true end
            end
        end
        return true
    elseif rtype == T.TYPE_AVATAR then
        local st = mod(acc, "avatars")
        st.list = type(st.list) == "table" and st.list or {}
        st.photos = type(st.photos) == "table" and st.photos or {}
        local found = nil
        for _, av in pairs(st.list) do
            if type(av) == "table" and tonumber(av.base_id) == value then
                found = av
                break
            end
        end
        if found then
            found.num = math.max(tonumber(found.num) or 1, 1) + math.max(delta, 1)
        else
            local id = nextModuleUid(acc, st.list, 9000)
            st.list[tostring(id)] = {
                id = id, base_id = value, level = 0, num = math.max(delta, 1),
                skin_id = 0, awaken_level = 0, goldRecycling = {}, starLevel = 0,
            }
        end
        if op then op.avatar_dirty = true end
        return true
    elseif rtype == T.TYPE_KEEPSAKE then
        local st = mod(acc, "keepsakes")
        st.list = type(st.list) == "table" and st.list or {}
        st.suits = type(st.suits) == "table" and st.suits or {}
        for _ = 1, math.max(delta, 1) do
            local id = nextModuleUid(acc, st.list, 7000)
            st.list[tostring(id)] = {
                id = id, base_id = value, level = 1, star = 0, exp = 0,
                refine_level = 0, awaken_level = 0, is_lock = false,
            }
        end
        if op then op.keepsake_dirty = true end
        return true
    elseif rtype == T.TYPE_SPELLS then
        local st = mod(acc, "magic")
        st.spells = type(st.spells) == "table" and st.spells or {}
        if not st.spells[tostring(value)] then
            st.spells[tostring(value)] = {base_id = value, level = 1, equip_hero = 0, cost_any_fragment = {}}
            if op then op.magic_dirty = true end
        end
        return true
    elseif rtype == T.TYPE_SUPREME_TREASURE then
        local st = mod(acc, "supreme_treasure")
        st.treasures = type(st.treasures) == "table" and st.treasures or {}
        st.records = type(st.records) == "table" and st.records or {}
        local nowTs = db() and db():getServerTime(acc.server_id) or os.time()
        for _ = 1, math.max(delta, 1) do
            local tr = st.treasures[tostring(value)]
            if not tr then
                st.treasures[tostring(value)] = {
                    id = value, star = 1, is_charge = false, gold_last_time = nowTs, gem_count = 0, attrs = {},
                }
            else
                tr.star = (tonumber(tr.star) or 1) + 1
            end
        end
        if op then op.supreme_treasure_dirty = true end
        return true
    elseif rtype == T.TYPE_HERO_SOUL then
        local st = mod(acc, "god_souls")
        st.list = type(st.list) == "table" and st.list or {}
        for _ = 1, math.max(delta, 1) do
            local id = nextModuleUid(acc, st.list, 8000)
            st.list[tostring(id)] = {
                id = id, baseId = value, level = 1, exp = 0, totalExp = 0,
                star = 0, posIndex = 0, slotIndex = 0, isLock = false,
            }
        end
        if op then op.god_soul_dirty = true end
        return true
    elseif rtype == T.TYPE_IMMORTAL_ARTIFACT then
        local st = mod(acc, "immortal_artifacts")
        st.list = type(st.list) == "table" and st.list or {}
        if not st.list[tostring(value)] then
            st.list[tostring(value)] = {id = value, level = 1, star = 0, awaken_level = 0, pos = 0, connect_id = 0}
            if op then op.immortal_artifact_dirty = true end
        end
        return true
    elseif rtype == T.TYPE_MOUNT_EQUIPMENT then
        local me = mod(acc, "mount_ext")
        me.equips = type(me.equips) == "table" and me.equips or {}
        me.equip_photos = type(me.equip_photos) == "table" and me.equip_photos or {}
        for _ = 1, math.max(delta, 1) do
            local id = nextModuleUid(acc, me.equips, 9500)
            me.equips[tostring(id)] = {id = id, baseId = value, equipMount = 0, skills = {}, temp_skills = {}}
        end
        me.equip_photos[tostring(value)] = true
        if op then op.mount_equip_dirty = true end
        return true
    end
    return false
end

function OfflineInventory.change(acc, op, rtype, value, delta)
    rtype, value, delta = tonumber(rtype) or 0, tonumber(value) or 0, math.floor(tonumber(delta) or 0)
    if delta == 0 or value == 0 then
        return
    end
    if rtype == OfflineInventory.TYPE_RESOURCE then
        if value == OfflineInventory.RES_VIT or value == OfflineInventory.RES_SPIRIT then
            acc.recovers = acc.recovers or {}
            local rec = acc.recovers[tostring(value)] or {num = 0, time = 0}
            rec.num = math.max((rec.num or 0) + delta, 0)
            acc.recovers[tostring(value)] = rec
            if op then op.recover[value] = true end
            if delta < 0 then
                -- PLAN FIX 14: catat konsumsi stamina (10101) / vigor (10102) untuk Prestasi
                acc.modules = acc.modules or {}
                local ach = acc.modules.achievements
                if type(ach) ~= "table" then
                    ach = {reward_ids = {}, points = {}, counters = {}}
                    acc.modules.achievements = ach
                end
                ach.counters = ach.counters or {}
                local ak = (value == OfflineInventory.RES_VIT) and "10101" or "10102"
                ach.counters[ak] = (tonumber(ach.counters[ak]) or 0) + (-delta)
                if value == OfflineInventory.RES_SPIRIT then
                    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
                    if okPS and PS and PS.bumpAimStat then
                        PS.bumpAimStat(acc, "spend_spirit", -delta, true)
                    end
                end
            end
        elseif value == OfflineInventory.RES_EXP then
            if op then op.role_exp = op.role_exp + delta end
            acc.role = acc.role or {}
            acc.role.exp = math.max((acc.role.exp or 0) + delta, 0)
        else
            acc.currencies = acc.currencies or {}
            changeMap(acc.currencies, value, delta)
            if op then op.currency[value] = true end
        end
    elseif rtype == OfflineInventory.TYPE_ITEM then
        changeMap(mod(acc, "items"), value, delta)
        if op then op.item[value] = true end
    elseif rtype == OfflineInventory.TYPE_FRAGMENT then
        changeMap(mod(acc, "fragments"), value, delta)
        if op then op.fragment[value] = true end
    elseif rtype == OfflineInventory.TYPE_HERO and delta > 0 then
        for _ = 1, delta do
            if OfflineInventory.hasHeroBaseId(acc, value) then
                local finfo = OfflineInventory.heroFragmentInfo(value)
                if finfo and finfo.fragment_id > 0 and finfo.fragment_num > 0 then
                    changeMap(mod(acc, "fragments"), finfo.fragment_id, finfo.fragment_num)
                    if op then op.fragment[finfo.fragment_id] = true end
                else
                    -- Fallback hanya untuk hero khusus tanpa fragment_id (mis. MC / dummy)
                    OfflineInventory.createHero(acc, value, op)
                end
            else
                OfflineInventory.createHero(acc, value, op)
            end
        end
    elseif rtype == OfflineInventory.TYPE_EQUIPMENT and delta > 0 then
        for _ = 1, delta do
            OfflineInventory.createEquipment(acc, value, op)
        end
    elseif COLLECTION_TYPES[rtype] and delta > 0 then
        addCollection(acc, op, rtype, value, delta)   -- Batch 7 / Plan 21
    elseif delta > 0 and addSpecialModuleAward(acc, op, rtype, value, delta) then
        -- PLAN FIX 21: hadiah modul khusus (Spirit/Avatar/Keepsake/Spells/SupremeTreasure/GodSoul/ImmortalArtifact)
        if op then
            op.misc_insert = op.misc_insert or {}
            table.insert(op.misc_insert, {rtype = rtype, value = value})
        end
    elseif rtype > 0 then
        -- Batch 7.5: tipe yang belum punya sistem offline (法宝 3, 神兵 4, 信物 31, ...) tetap
        -- dicatat agar tidak hilang (bisa dipakai sistem berikutnya / dilihat di save)
        changeMap(mod(acc, "misc_objects"), rtype .. ":" .. value, delta)
        if op and delta > 0 then
            op.misc_insert = op.misc_insert or {}
            table.insert(op.misc_insert, {rtype = rtype, value = value})
        end
    end
    if op then
        op.changed = true
    end
    if db() then
        db():markServerDirty(acc.server_id)
    end
end

function OfflineInventory.add(acc, op, rtype, value, size)
    OfflineInventory.change(acc, op, rtype, value, math.abs(tonumber(size) or 0))
end

function OfflineInventory.cost(acc, op, rtype, value, size)
    OfflineInventory.change(acc, op, rtype, value, -math.abs(tonumber(size) or 0))
end

-- awards = {{type=, value=, size=}, ...}
function OfflineInventory.addAwards(acc, op, awards)
    for _, a in ipairs(awards or {}) do
        OfflineInventory.add(acc, op, a.type, a.value, a.size)
    end
end

function OfflineInventory.touchHero(acc, op, h)
    if op and h and not op.hero_insert[h.id] then
        op.hero_update[h.id] = h
        op.changed = true
    end
end

function OfflineInventory.touchEquipment(acc, op, e)
    if op and e and not op.equip_insert[e.id] then
        op.equip_update[e.id] = e
        op.changed = true
    end
end

function OfflineInventory.touchRecover(acc, op, recoverId)
    local rid = tonumber(recoverId) or 0
    if op and rid > 0 then
        op.recover[rid] = true
        op.changed = true
    end
end

-- -----------------------------------------------------------------------------
-- Builder pesan
-- -----------------------------------------------------------------------------
local function heroQualityByBaseId(baseId)
    local ok, mod = pcall(require, "app.config.hero")
    if ok and mod and mod.get then
        local okG, row = pcall(mod.get, tonumber(baseId) or 0)
        if okG and row then
            local okC, col = pcall(function() return row.color end)
            if okC and tonumber(col) then
                return tonumber(col)
            end
        end
    end
    return 0
end

function OfflineInventory.buildHero(h)
    local q = tonumber(h.quality) or 0
    if q <= 0 then
        q = heroQualityByBaseId(h.base_id)
    end
    local ks = type(h.keepsake) == "table" and h.keepsake or nil
    local equipPos = (ks and type(ks.equip_pos) == "string" and ks.equip_pos ~= "") and ks.equip_pos or "0-0-0-0"
    local suitId = (ks and tonumber(ks.suit_id)) or 0
    local instActive = (tonumber(h.instrument_active) == 1 or (tonumber(h.instrument_lv) or 0) > 0) and 1 or 0
    local msg = {
        id = h.id,
        base_id = h.base_id,
        level = h.level or 1,
        exp = h.exp or 0,
        quality = q,
        rank_lv = h.rank_lv or 0,
        awaken_level = h.awaken_level or 0,
        limit_level = h.limit_level or 0,
        star_level = h.star_level or 0,
        normal_skill_lv = h.normal_skill_lv or 0,
        anger_skill_lv = h.anger_skill_lv or 0,
        unit_skill_lv = h.unit_skill_lv or 0,
        skill_up_cost_frag_num = tonumber(h.skill_up_cost_frag_num) or 0,
        skill_up_cost_item_num = tonumber(h.skill_up_cost_item_num) or 0,
        instrument_active = instActive,
        instrument_lv = h.instrument_lv or 0,
        instrument_cost = tonumber(h.instrument_cost) or 0,
        keepsake = {equip_pos = equipPos, suit_id = suitId},
        curskin = tonumber(h.curskin) or 0,       -- Batch 8 / Plan 22
        magics = type(h.magics) == "table" and h.magics or {},
        ascension_id = tonumber(h.ascension_id) or 0,
        ascensionId_period = tonumber(h.ascensionId_period) or 0,
        inBreakStre = type(h.inBreakStre) == "table" and h.inBreakStre or {},
        instrument_equip_draw_level = tonumber(h.instrument_equip_draw_level) or 0,
        instrument_equip_resonance_level = tonumber(h.instrument_equip_resonance_level) or 0,
        instrument_equip_list = type(h.instrument_equip_list) == "table" and h.instrument_equip_list or {},
        isFirst = h.is_main == true,
    }
    if type(h.inUpgradeInfo) == "table" then
        msg.inUpgradeInfo = {
            inUpgradeGoldLv = tonumber(h.inUpgradeInfo.inUpgradeGoldLv) or 0,
            inUpgradeGoldCost = type(h.inUpgradeInfo.inUpgradeGoldCost) == "table" and h.inUpgradeInfo.inUpgradeGoldCost or {},
        }
    end
    if type(h.instrument_equip_new) == "table" then
        msg.instrument_equip_new = h.instrument_equip_new
    end
    return msg
end

function OfflineInventory.buildEquipment(acc, e)
    local imp = type(e.imprint) == "table" and e.imprint or nil
    local imprints = (imp and type(imp.imprints) == "table") and imp.imprints or {}
    local tempImprint = (imp and type(imp.temp_imprint) == "table") and imp.temp_imprint or {}
    -- PLAN FIX 17 (QA-B06): equipment_refine.lua max level = 38; clamp agar EquipDataHelper tidak pernah return nil
    local rLevel = math.min(math.max(math.floor(tonumber(e.r_level) or 0), 0), 38)
    return {
        id = e.id,
        base_id = e.base_id,
        level = e.level or 1,
        star = e.star or 0,
        rank = e.rank or 0,
        money = e.money or 0,
        time = e.time or 0,
        user_id = acc.uid,
        r_level = rLevel,
        r_exp = e.r_exp or 0,
        all_exp = e.all_exp or 0,
        jades = type(e.jades) == "table" and e.jades or {},
        awaken_materials = type(e.awaken_materials) == "table" and e.awaken_materials or {},
        awaken_eq_materials = tonumber(e.awaken_eq_materials) or 0,
        -- PLAN FIX 17 (QA-B04): EquipImprintHelper.lua:22,27 melakukan pairs(equipUnit:getImprint().imprints)
        imprint = {
            imprints = imprints,
            temp_imprint = tempImprint,
        },
    }
end

local function sortedKeys(set)
    local list = {}
    for k in pairs(set) do
        table.insert(list, k)
    end
    table.sort(list)
    return list
end

function OfflineInventory.buildOp(op)
    local acc = op.acc
    local msg = {user_id = acc.uid}
    local cur = {}
    for _, id in ipairs(sortedKeys(op.currency)) do
        table.insert(cur, {id = id, num = OfflineInventory.getCurrency(acc, id)})
    end
    if #cur > 0 then
        msg.currency = {update = cur}
    end
    local rec = {}
    for _, id in ipairs(sortedKeys(op.recover)) do
        local v = acc.recovers[tostring(id)] or {}
        table.insert(rec, {recover_id = id, recover_num = v.num or 0, refresh_time = v.time or 0})
    end
    if #rec > 0 then
        msg.recover = {update = rec}
    end
    local function itemOp(set, getter)
        local upd, del = {}, {}
        for _, id in ipairs(sortedKeys(set)) do
            local n = getter(acc, id)
            if n > 0 then
                table.insert(upd, {id = id, num = n})
            else
                table.insert(del, id)
            end
        end
        if #upd == 0 and #del == 0 then
            return nil
        end
        local t = {}
        if #upd > 0 then t.update = upd end
        if #del > 0 then t.delete = del end
        return t
    end
    msg.item = itemOp(op.item, OfflineInventory.getItem)
    msg.fragment = itemOp(op.fragment, OfflineInventory.getFragment)
    local heroIns, heroUpd = {}, {}
    for _, id in ipairs(sortedKeys(op.hero_insert)) do
        table.insert(heroIns, OfflineInventory.buildHero(op.hero_insert[id]))
    end
    for _, id in ipairs(sortedKeys(op.hero_update)) do
        table.insert(heroUpd, OfflineInventory.buildHero(op.hero_update[id]))
    end
    if #heroIns > 0 or #heroUpd > 0 then
        msg.hero = {}
        if #heroIns > 0 then msg.hero.insert = heroIns end
        if #heroUpd > 0 then msg.hero.update = heroUpd end
    end
    local eqIns, eqUpd = {}, {}
    for _, id in ipairs(sortedKeys(op.equip_insert)) do
        table.insert(eqIns, OfflineInventory.buildEquipment(acc, op.equip_insert[id]))
    end
    for _, id in ipairs(sortedKeys(op.equip_update)) do
        table.insert(eqUpd, OfflineInventory.buildEquipment(acc, op.equip_update[id]))
    end
    if #eqIns > 0 or #eqUpd > 0 then
        msg.equipment = {}
        if #eqIns > 0 then msg.equipment.insert = eqIns end
        if #eqUpd > 0 then msg.equipment.update = eqUpd end
    end
    -- Batch 7 / Plan 21: koleksi (title/head_frame/skin/pet/silkbag/battleSoul/mount)
    if op.title_insert then
        for k, v in pairs(OfflineInventory.buildCollectionOp(acc, op, false)) do
            msg[k] = v
        end
    end
    return msg
end

-- Push S2C_OpObject (dan S2C_GetUser bila EXP akun berubah lewat callback onRoleExp)
function OfflineInventory.flush(r, op)
    if not op or not op.changed then
        return false
    end
    r:push(MessageIDConst.ID_S2C_OpObject, OfflineInventory.buildOp(op))
    -- Batch 7.5 / Plan 21B: skin baru (beli paket/peti/gift code) -> notifikasi asli
    -- (HeroSkinData prompt atribut + PopupSkinSaled berubah "Sudah Dimiliki")
    local newSkins = {}
    for k in pairs(op.skin_insert or {}) do
        table.insert(newSkins, tonumber(k))
    end
    if #newSkins > 0 and MessageIDConst.ID_S2C_SkinAwardUnlockNotify then
        table.sort(newSkins)
        r:push(MessageIDConst.ID_S2C_SkinAwardUnlockNotify, {skin_id = newSkins})
        local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
        if okH and HT and HT.recalcPower then
            pcall(HT.recalcPower, op.acc)   -- bonus atk/def/hp_per skin
        end
    end
    -- Title / Head Frame baru -> notifikasi asli (prompt atribut + red point)
    if op.new_titles and #op.new_titles > 0 and MessageIDConst.ID_S2C_TitleFrameNotify then
        r:push(MessageIDConst.ID_S2C_TitleFrameNotify, {awards = op.new_titles})
        local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
        if okH and HT and HT.recalcPower then
            pcall(HT.recalcPower, op.acc)   -- bonus stat Title (growth.title_pct)
        end
    end
    -- PLAN FIX 11: Catat & push live S2C_GetResPhoto saat memperoleh Hero/Equip/Koleksi baru
    local hasPhotoInsert = next(op.hero_insert or {}) ~= nil
        or next(op.equip_insert or {}) ~= nil
        or next(op.pet_insert or {}) ~= nil
        or next(op.silkbag_insert or {}) ~= nil
        or next(op.soul_insert or {}) ~= nil
        or (op.misc_insert and #op.misc_insert > 0)
    if hasPhotoInsert then
        local okIC, IC = pcall(require, "app.offline.handlers.ItemAndCollectionHandler")
        if okIC and IC and IC.recordResPhoto then
            local acc = op.acc
            local newlyAdded = false
            for _, h in pairs(op.hero_insert or {}) do
                if h and h.base_id and IC.recordResPhoto(acc, 1, h.base_id, 1) then
                    newlyAdded = true
                end
            end
            for _, e in pairs(op.equip_insert or {}) do
                if e and e.base_id and IC.recordResPhoto(acc, 2, e.base_id, 1) then
                    newlyAdded = true
                end
            end
            for _, p in pairs(op.pet_insert or {}) do
                if p and p.base_id and IC.recordResPhoto(acc, 6, p.base_id, 1) then
                    newlyAdded = true
                end
            end
            for _, s in pairs(op.silkbag_insert or {}) do
                if s and s.base_id and IC.recordResPhoto(acc, 7, s.base_id, 1) then
                    newlyAdded = true
                end
            end
            for _, so in pairs(op.soul_insert or {}) do
                if so and so.base_id and IC.recordResPhoto(acc, 24, so.base_id, 1) then
                    newlyAdded = true
                end
            end
            for _, m in ipairs(op.misc_insert or {}) do
                local rt = IC.MISC_TO_RES_PHOTO and IC.MISC_TO_RES_PHOTO[m.rtype]
                if rt and IC.recordResPhoto(acc, rt, m.value, 1) then
                    newlyAdded = true
                end
            end
            if newlyAdded and IC.pushResPhoto then
                IC.pushResPhoto(r, acc, {silent = true})
            end
        end
    end
    -- PLAN FIX 21: Push sinkronisasi modul khusus bila ada hadiah baru masuk inventori (TYPE_ARTIFACT_SOUL = 30, dll.)
    if op.artifact_soul_dirty and MessageIDConst.ID_S2C_GetArtifactSouls then
        local okIC, IC = pcall(require, "app.offline.handlers.ItemAndCollectionHandler")
        if okIC and IC and IC.buildArtifactSouls then
            r:push(MessageIDConst.ID_S2C_GetArtifactSouls, {artifacts = IC.buildArtifactSouls(op.acc)})
        end
        local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
        if okH and HT and HT.recalcPower then pcall(HT.recalcPower, op.acc) end
    end
    if op.supreme_treasure_dirty and MessageIDConst.ID_S2C_GetSupremeTreasure then
        local okIC, IC = pcall(require, "app.offline.handlers.ItemAndCollectionHandler")
        if okIC and IC and IC.buildSupremeTreasure then
            r:push(MessageIDConst.ID_S2C_GetSupremeTreasure, IC.buildSupremeTreasure(op.acc))
        end
    end
    if op.keepsake_dirty and MessageIDConst.ID_S2C_GetKeepsakeInfo then
        local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
        if okH and HT and HT.buildKeepsakes then
            r:push(MessageIDConst.ID_S2C_GetKeepsakeInfo, {info = HT.buildKeepsakes(op.acc)}, {silent = true})
        end
    end
    if op.avatar_dirty or op.magic_dirty or op.god_soul_dirty or op.immortal_artifact_dirty or op.mount_equip_dirty then
        local okEG, EG = pcall(require, "app.offline.handlers.EndgameSystemsHandler")
        if okEG and EG then
            if op.avatar_dirty and MessageIDConst.ID_S2C_GetAvatar and EG.buildGetAvatar then
                r:push(MessageIDConst.ID_S2C_GetAvatar, EG.buildGetAvatar(op.acc))
            end
            if op.magic_dirty and MessageIDConst.ID_S2C_GetMagicInfo and EG.buildMagicInfo then
                r:push(MessageIDConst.ID_S2C_GetMagicInfo, EG.buildMagicInfo(op.acc))
            end
            if op.god_soul_dirty and MessageIDConst.ID_S2C_GetGodSoulInfo and EG.buildGodSoulInfo then
                r:push(MessageIDConst.ID_S2C_GetGodSoulInfo, EG.buildGodSoulInfo(op.acc))
            end
            if op.immortal_artifact_dirty and MessageIDConst.ID_S2C_GetImmortalArtifactInfo and EG.buildImmortalArtifactInfo then
                r:push(MessageIDConst.ID_S2C_GetImmortalArtifactInfo, EG.buildImmortalArtifactInfo(op.acc))
            end
            if op.mount_equip_dirty and MessageIDConst.ID_S2C_GetMountEquipmentInfo and EG.buildMountEquipmentMgr then
                r:push(MessageIDConst.ID_S2C_GetMountEquipmentInfo, {
                    ret = MessageErrorConst.RET_OK,
                    mount_eq_mgr = EG.buildMountEquipmentMgr(op.acc),
                })
            end
        end
    end
    local touchedResSpend = op.recover and (op.recover[OfflineInventory.RES_VIT] or op.recover[OfflineInventory.RES_SPIRIT])
    local accRef = op.acc
    op.changed = false
    op.currency, op.recover, op.item, op.fragment = {}, {}, {}, {}
    op.hero_update, op.hero_insert, op.equip_update, op.equip_insert = {}, {}, {}, {}
    op.title_insert, op.frame_insert, op.title_cur, op.frame_cur = {}, {}, false, false
    op.pet_insert, op.silkbag_insert, op.skin_insert, op.soul_insert, op.mount_insert = {}, {}, {}, {}, {}
    op.pet_update, op.silkbag_update, op.skin_update, op.soul_update, op.mount_update = {}, {}, {}, {}, {}
    op.new_titles = {}
    op.misc_insert = {}
    op.artifact_soul_dirty, op.avatar_dirty, op.keepsake_dirty = false, false, false
    op.magic_dirty, op.supreme_treasure_dirty, op.god_soul_dirty, op.immortal_artifact_dirty, op.mount_equip_dirty = false, false, false, false, false
    if touchedResSpend and r and accRef then
        local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
        if okPS and PS and PS.sync then
            pcall(PS.sync, r, accRef, "res_spend")
        end
    end
    return true
end

return OfflineInventory
