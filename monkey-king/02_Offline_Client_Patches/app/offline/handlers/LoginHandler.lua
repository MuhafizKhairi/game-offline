-- =============================================================================
-- LoginHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_2 / Plan 6 : Login, Buat Karakter, & Paket Masuk Main City
--
-- Alur client asli (GameAgent.lua) yang dilayani handler ini:
--
--   C2S_Login(token "offline:<sid>:<slot>")
--     slot kosong  -> S2C_Login ret = RET_NO_FIND_USER (3)
--                     -> GameAgent:_onNeedCreateRole -> scene "create" (pilih faksi 1..4)
--                     -> C2S_Create{name="", type=faksi}
--                     -> akun dibuat (server dormant aktif -> Server Day 1), S2C_Create OK
--     slot terisi  -> S2C_Login ret = RET_OK {uid, sid, time, zone}
--   GameAgent:_onLoginSuccess -> C2S_Flush
--     -> S2C_GetUser, S2C_GetCurrency, S2C_GetRecover, S2C_GetHero, S2C_GetFormation,
--        S2C_GetItem, S2C_GetFragment, S2C_GetEquipment, S2C_GetDailyCount
--     -> S2C_Flush {ret = RET_OK}  (pemicu GameAgent:_onLoginedGame)
--   Akun baru (change_name_count = 0, skip_guide = 1) -> scene "create/create_name"
--     -> C2S_ChangeName -> S2C_GetUser (nama baru) + S2C_ChangeName OK -> Main City
--   Akun lama -> langsung Main City (tutorial skrip dimatikan, lihat config.lua)
--
-- Catatan desain:
--   * Client v3.5.70 TIDAK punya pilihan Pria/Wanita di layar Create: yang dipilih
--     adalah 4 faksi (1 仙 / 2 圣 / 3 冥 / 4 妖) dengan hero utama 7001..7004
--     (lihat create/CreateViewHelper.lua). Gender ikut config hero tsb.
--   * Kode "belum punya karakter" yang benar = MessageErrorConst.RET_NO_FIND_USER (3),
--     bukan 2 seperti tertulis di rencana awal.
--   * Data awal (hero utama, formasi, mata uang, stamina) dibuat oleh ensureStarterData()
--     secara idempoten -> aman dipanggil ulang untuk akun lama/clone.
-- =============================================================================

local LoginHandler = {}

local ServerConst = require("app.const.ServerConst")

local function log(fmt, ...)
    print("[LoginHandler] " .. string.format(fmt, ...))
end

-- Hero utama per faksi (type C2S_Create = tagId CreateViewAvatar)
LoginHandler.MAIN_HERO_BY_CAMP = {7001, 7002, 7003, 7004}
LoginHandler.STARTER_YAN_BASE_ID = 2402   -- Elder Sister Yan (燕师姐), diberikan setelah pilih faksi/karakter
LoginHandler.HERO_UID_MUL = 100   -- hero.id = acc.uid * 100 + n (unik lintas akun)

-- Mata uang & stamina awal per kategori server
--   resId: 1 = Jade/仙玉 (RES_DIANQUAN), 3 = Gold/银两 (RES_GOLD)
--   recover: 4 = Stamina/体力 (RES_VIT), 5 = Energy/精力 (RES_SPIRIT)
LoginHandler.STARTER = {
    normal  = {currencies = {["1"] = 300,     ["3"] = 20000},     vit = 120, spirit = 30},
    fantasy = {currencies = {["1"] = 3000,    ["3"] = 200000},    vit = 200, spirit = 60},
    dev     = {currencies = {["1"] = 9999999, ["3"] = 999999999}, vit = 999, spirit = 999},
}

-- Server & slot yang sedang dalam proses login/create (diisi saat C2S_Login)
local state = {
    sid = nil,
    slot = nil,
}

local function now(sid)
    return G_OfflineDB:getServerTime(sid)
end

local function mid(name)
    return MessageIDConst[name]
end

local function serverName(sid)
    local SLM = require("app.manager.ServerListManager")
    if SLM.getOfflineServerName then
        return SLM.getOfflineServerName(sid)
    end
    return G_OfflineDB.getServerName(sid)
end

-- -----------------------------------------------------------------------------
-- Data awal akun (idempoten)
-- -----------------------------------------------------------------------------
function LoginHandler.ensureStarterData(acc)
    local db = G_OfflineDB
    local sid = acc.server_id
    local role = acc.role
    local group = G_OfflineDB.getServerGroup(sid) or "normal"
    local starter = LoginHandler.STARTER[group] or LoginHandler.STARTER.normal

    -- faksi & hero utama (New Guide 2.0 memulai prolog dengan camp = 5 sebelum pilih faksi)
    if not role.camp or (not role.is_new_guide and (role.camp < 1 or role.camp > 4)) or role.camp < 1 or role.camp > 5 then
        local fromBase = (role.base_id or 0) - 7000
        role.camp = (fromBase >= 1 and fromBase <= 4) and fromBase or (role.is_new_guide and 5 or 1)
    end
    if not role.base_id or role.base_id == 0 then
        role.base_id = LoginHandler.MAIN_HERO_BY_CAMP[role.camp] or 7001
    end
    if role.skip_guide == nil then
        role.skip_guide = role.is_new_guide and 0 or 1
    end
    role.new_process = tonumber(role.new_process) or (role.is_new_guide and 1 or 0)
    if type(role.new_guide_ids) ~= "table" then
        role.new_guide_ids = {}
    end
    role.change_name_count = role.change_name_count or 0
    role.guide_id = role.guide_id or 0
    role.level = role.level or 1
    role.exp = role.exp or 0
    role.power = role.power or 0

    -- mata uang
    acc.currencies = acc.currencies or {}
    if next(acc.currencies) == nil then
        for resId, num in pairs(starter.currencies) do
            acc.currencies[resId] = num
        end
    end

    -- stamina / energy
    acc.recovers = acc.recovers or {}
    local t = now(sid)
    if acc.recovers["4"] == nil then
        acc.recovers["4"] = {num = starter.vit, time = t}
    end
    if acc.recovers["5"] == nil then
        acc.recovers["5"] = {num = starter.spirit, time = t}
    end

    -- hero
    local heroes = db:getModule(acc, "heroes", nil)
    if type(heroes) ~= "table" or type(heroes.list) ~= "table" then
        heroes = {next_index = 1, list = {}}
        db:setModule(acc, "heroes", heroes)
    end
    local mainHero = nil
    for _, h in pairs(heroes.list) do
        if h.is_main then
            mainHero = h
            break
        end
    end
    if not mainHero then
        local heroId = acc.uid * LoginHandler.HERO_UID_MUL + heroes.next_index
        heroes.next_index = heroes.next_index + 1
        mainHero = {
            id = heroId,
            base_id = role.base_id,
            level = 1,
            exp = 0,
            rank_lv = 0,
            star_level = 0,
            is_main = true,
        }
        heroes.list[tostring(heroId)] = mainHero
    end
    mainHero.base_id = role.base_id   -- hero utama selalu mengikuti faksi akun
    mainHero.level = math.max(mainHero.level or 1, role.level or 1)   -- Batch 4: level hero utama = level akun
    local okHT, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okHT and HT and HT.normalizeHeroExp then
        for _, h in pairs(heroes.list) do
            HT.normalizeHeroExp(h)
        end
    end

    -- formasi 6 slot (embattle hanya non-zero untuk slot yang berisi hero; slot kosong = 0)
    local formation = db:getModule(acc, "formation", nil)
    if type(formation) ~= "table" or type(formation.hero_ids) ~= "table" then
        formation = {
            hero_ids = {mainHero.id, 0, 0, 0, 0, 0},
            embattle = {2, 0, 0, 0, 0, 0},
        }
        db:setModule(acc, "formation", formation)
    end
    if okHT and HT and HT.normalizeEmbattle then
        HT.normalizeEmbattle(acc)
    end

    db:getModule(acc, "items", {})
    db:getModule(acc, "fragments", {})
    db:getModule(acc, "daily_count", {})
    local okInv, Inv = pcall(require, "app.offline.OfflineInventory")
    -- PLAN FIX 12: auto-migrasi save lama (gabungkan kartu hero dobel -> fragmen secara idempoten)
    if okInv and Inv and Inv.deduplicateHeroes then
        local removed = Inv.deduplicateHeroes(acc)
        if removed and removed > 0 and okHT and HT and HT.normalizeEmbattle then
            HT.normalizeEmbattle(acc)
        end
    end
    -- Batch 8 / Plan 22: Hero.curskin mengikuti collection.skin_equip (juga save lama)
    if okInv and Inv and Inv.syncHeroSkins then
        Inv.syncHeroSkins(acc)
    end
    db:markServerDirty(sid)
end

local function clearFunctionCheckCache()
    pcall(function()
        local FC = require("app.utils.logic.FunctionCheck")
        if FC and FC.clearCache then
            FC.clearCache()
        end
    end)
end

-- PLAN FIX 15: State RoleFly (满级养成 / Ascension Lv.155+) agar MainPlayerNode &
-- UserDataHelper.getUserLevelInfo() tidak pernah crash nil pada level maksimal.
function LoginHandler.ensureRoleFly(acc)
    acc.modules = acc.modules or {}
    local rf = acc.modules.role_fly
    if type(rf) ~= "table" then
        rf = {}
        acc.modules.role_fly = rf
    end
    local roleLv = tonumber(acc.role and acc.role.level) or 1
    local isMax = roleLv >= 155
    local minLv = isMax and 1 or 0
    rf.level = math.max(math.floor(tonumber(rf.level) or minLv), minLv)
    rf.train_level = math.max(math.floor(tonumber(rf.train_level) or minLv), minLv)
    rf.train_id = math.max(math.floor(tonumber(rf.train_id) or 0), 0)
    rf.practice_level = math.max(math.floor(tonumber(rf.practice_level) or minLv), minLv)
    rf.practice_id = math.max(math.floor(tonumber(rf.practice_id) or 0), 0)
    rf.practice_exp = math.max(math.floor(tonumber(rf.practice_exp) or 0), 0)
    rf.practice_all_exp = math.max(math.floor(tonumber(rf.practice_all_exp) or 0), 0)
    return rf
end

function LoginHandler.buildRoleFly(acc)
    local rf = LoginHandler.ensureRoleFly(acc)
    return {
        level = rf.level,
        train_level = rf.train_level,
        train_id = rf.train_id,
        practice_level = rf.practice_level,
        practice_id = rf.practice_id,
        practice_exp = rf.practice_exp,
        practice_all_exp = rf.practice_all_exp,
    }
end

-- -----------------------------------------------------------------------------
-- Builder pesan S2C (skema cs.proto)
-- -----------------------------------------------------------------------------
function LoginHandler.buildUser(acc)
    local db = G_OfflineDB
    local sid = acc.server_id
    local role = acc.role
    local info = db:getServerInfo(sid) or {}
    local openTime = info.open_time or 0
    -- Batch 4 / Plan 11: CP per slot formasi (UserBaseData:getPowerByPos)
    local f = db:getModule(acc, "formation", nil) or {}
    local heroPowers = {}
    for i = 1, 6 do
        heroPowers[i] = (f.hero_powers and tonumber(f.hero_powers[i])) or 0
    end
    return {
        hero_powers = heroPowers,
        id = acc.uid,
        name = acc.name or "",
        level = role.level or 1,
        exp = role.exp or 0,
        create_time = acc.create_time or 0,
        power = role.power or 0,
        officer_level = role.officer_level or 0,
        server_name = serverName(sid),
        change_name_count = role.change_name_count or 0,
        recharge_total = role.recharge_total or 0,
        recharge_today = role.recharge_today or 0,
        recharge_month = role.recharge_month or 0,
        -- Batch 7 / Plan 19: AccumulatePayData & OpenAct membaca field "fake" + rechargeTodayMoney
        recharge_fake_total = role.recharge_total or 0,
        recharge_fake_today = (role.recharge_day == db:getServerDay(sid)) and (role.recharge_today or 0) or 0,
        rechargeTodayMoney = (role.recharge_day == db:getServerDay(sid)) and (role.recharge_today or 0) or 0,
        guide_id = role.guide_id or 0,
        today_init_level = role.level or 1,
        server_open_time = openTime,
        fot = openTime,
        avatar_base_id = tonumber(role.avatar_base_id) or 0,
        camp = role.camp or 1,
        initCamp = role.camp or 1,
        base_id = role.base_id or 0,
        lang = (Lang and Lang.lang) or "",
        serverID = sid,
        skip_guide = (role.skip_guide ~= nil) and tonumber(role.skip_guide) or ((role.change_name_count or 0) >= 1 and 0 or 1),
        ea_daily_lot = (acc.modules and acc.modules.activity and acc.modules.activity.ea_lot_day == db:getServerDay(sid))
            and (tonumber(role.ea_daily_lot) or 0) or 0,
        fantasy_server = db:isFantasyServer(sid),
        new_process = tonumber(role.new_process) or (role.is_new_guide and 1 or 0),
        is_new_guide = (role.is_new_guide == true),
        new_guide_ids = type(role.new_guide_ids) == "table" and role.new_guide_ids or {},
        close_recharge = false,
        bind_ac_award = (role.bind_ac_award == true),
        gacha_skin_gift = tonumber(role.gacha_skin_gift) or 0,
        role_fly = LoginHandler.buildRoleFly(acc),
    }
end

function LoginHandler.buildCurrencies(acc)
    local list = {}
    for resId, num in pairs(acc.currencies or {}) do
        table.insert(list, {id = tonumber(resId), num = num})
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function LoginHandler.buildRecovers(acc)
    local byId = {}
    for recoverId, v in pairs(acc.recovers or {}) do
        local rid = tonumber(recoverId)
        if rid and rid > 0 then
            byId[rid] = {recover_id = rid, recover_num = v.num or 0, refresh_time = v.time or 0}
        end
    end
    -- QA-B08: Sertakan seluruh recover_id dari app.config.recover (termasuk energy_resources Pusaka Langit 51..55, 169 & 147)
    -- agar G_UserData:getBase():getRecoverData(id) tidak pernah mengembalikan nil di SupremeTreasureData:hasSupItemRedPoint!
    local okCfg, recCfg = pcall(require, "app.config.recover")
    if okCfg and recCfg and recCfg.length then
        for i = 1, recCfg.length() do
            local row = recCfg.indexOf(i)
            local rid = row and tonumber(row.id) or 0
            if rid > 0 and not byId[rid] then
                byId[rid] = {recover_id = rid, recover_num = 0, refresh_time = 0}
            end
        end
    end
    local list = {}
    for _, item in pairs(byId) do
        table.insert(list, item)
    end
    table.sort(list, function(a, b) return a.recover_id < b.recover_id end)
    return list
end

function LoginHandler.buildHeroes(acc)
    local list = {}
    local heroes = G_OfflineDB:getModule(acc, "heroes", nil)
    if heroes and heroes.list then
        local Inv = require("app.offline.OfflineInventory")   -- Batch 4: field upgrade lengkap
        for _, h in pairs(heroes.list) do
            table.insert(list, Inv.buildHero(h))
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function LoginHandler.buildFormation(acc)
    local okHT, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okHT and HT and HT.normalizeEmbattle then
        HT.normalizeEmbattle(acc)
    end
    local f = G_OfflineDB:getModule(acc, "formation", nil) or {}
    local heroIds = f.hero_ids or {0, 0, 0, 0, 0, 0}
    local rawEmbattle = f.embattle or {0, 0, 0, 0, 0, 0}
    local rawSub = f.sub_hero_ids or {0, 0, 0, 0, 0, 0}
    local rawSecond = f.second_hero_ids or {0, 0, 0, 0, 0, 0}
    local embattle, subHeroIds, secondHeroIds = {}, {}, {}
    for i = 1, 6 do
        if (tonumber(heroIds[i]) or 0) > 0 then
            embattle[i] = tonumber(rawEmbattle[i]) or 0
        else
            embattle[i] = 0
        end
        subHeroIds[i] = tonumber(rawSub[i]) or 0
        secondHeroIds[i] = tonumber(rawSecond[i]) or 0
    end
    return {
        hero_ids = heroIds,
        embattle = embattle,
        second_hero_ids = secondHeroIds,
        sub_hero_ids = subHeroIds,
    }
end

local function buildIdNumList(map, idKey, numKey)
    local list = {}
    for id, num in pairs(map or {}) do
        if (tonumber(num) or 0) > 0 then
            table.insert(list, {[idKey] = tonumber(id), [numKey] = num})
        end
    end
    table.sort(list, function(a, b) return a[idKey] < b[idKey] end)
    return list
end

-- Mengirim seluruh data inisialisasi akun lalu S2C_Flush (urutan mengikuti server asli:
-- hero harus sampai sebelum formasi karena TeamData memetakan id hero -> unit hero).
function LoginHandler.pushInitialData(r, acc)
    local db = G_OfflineDB
    r:push(mid("ID_S2C_GetUser"), {user = LoginHandler.buildUser(acc)})
    r:push(mid("ID_S2C_GetCurrency"), {currencys = LoginHandler.buildCurrencies(acc)})
    r:push(mid("ID_S2C_GetRecover"), {recovers = LoginHandler.buildRecovers(acc)})
    r:push(mid("ID_S2C_GetHero"), {heros = LoginHandler.buildHeroes(acc)})
    r:push(mid("ID_S2C_GetFormation"), LoginHandler.buildFormation(acc))
    r:push(mid("ID_S2C_GetItem"), {items = buildIdNumList(db:getModule(acc, "items", {}), "id", "num")})
    r:push(mid("ID_S2C_GetFragment"), {fragments = buildIdNumList(db:getModule(acc, "fragments", {}), "id", "num")})
    -- Batch 4 / Plan 11: equipment milik akun + equipment terpasang per slot formasi
    local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if mid("ID_S2C_GetEquipment") then
        r:push(mid("ID_S2C_GetEquipment"), {equipments = okH and HT.buildEquipments(acc) or {}})
    end
    if okH and mid("ID_S2C_GetBattleResource") then
        r:push(mid("ID_S2C_GetBattleResource"), {battle_resource = HT.buildBattleResource(acc)})
    end
    if mid("ID_S2C_GetDailyCount") then
        r:push(mid("ID_S2C_GetDailyCount"), {daily_count = buildIdNumList(db:getModule(acc, "daily_count", {}), "key", "value")})
    end
end

-- -----------------------------------------------------------------------------
-- Handler
-- -----------------------------------------------------------------------------
local function onLogin(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local sid, slot = G_OfflineDB.parseLoginToken(msg.token)
    if not sid then
        sid = tonumber(msg.sid)
        slot = sid and db:getSelectedSlot(sid) or nil
    end
    if not sid or not db:isValidServerId(sid) or not db:isValidSlot(sid, slot) then
        log("C2S_Login token tidak valid: %s", tostring(msg.token))
        r:reply(id, {ret = RET.RET_ERROR})
        return
    end

    state.sid, state.slot = sid, slot
    clearFunctionCheckCache()
    local reply = {
        sid = sid,
        time = db:getServerTime(sid),
        zone = r:getZoneValue(),
        server_status = ServerConst.SERVER_STATUS_NORMAL,
    }

    local acc = db:getAccount(sid, slot)
    if acc then
        LoginHandler.ensureStarterData(acc)
        db:setCurrentSession(sid, slot)
        reply.ret = RET.RET_OK
        reply.uid = acc.uid
        reply.platform_uid = tostring(acc.uid)
        log("login %s slot %d uid %d", serverName(sid), slot, acc.uid)
    else
        reply.ret = RET.RET_NO_FIND_USER
        log("login %s slot %d -> belum ada karakter (create)", serverName(sid), slot)
    end
    r:reply(id, reply)
end

local function appendGuideId(acc, guideId)
    guideId = math.floor(tonumber(guideId) or 0)
    if not acc or not acc.role or guideId <= 0 then
        return
    end
    acc.role.guide_id = math.max(tonumber(acc.role.guide_id) or 0, guideId)
    acc.role.new_guide_ids = type(acc.role.new_guide_ids) == "table" and acc.role.new_guide_ids or {}
    for _, v in ipairs(acc.role.new_guide_ids) do
        if tonumber(v) == guideId then
            return
        end
    end
    table.insert(acc.role.new_guide_ids, guideId)
end

-- Evaluasi kondisi misi pojok kiri bawah (aim_guide_new2.lua — lengkap 31/31 require_type)
local function evalAimMission(acc, row)
    if not acc or not row then
        return false, 0
    end
    local rtype = tonumber(row.require_type) or 0
    local req1 = tonumber(row.require_value_1) or 0
    local req2 = tonumber(row.require_value_2) or 0
    local mods = acc.modules or {}
    local stages = mods.stages or {}
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    local function aimStat(key, isDaily)
        if okPS and PS and PS.getAimStat then
            return PS.getAimStat(acc, key, isDaily)
        end
        local st = mods.aim_stats
        if type(st) ~= "table" then return 0 end
        if isDaily then
            return tonumber(st.daily and st.daily[key]) or 0
        end
        return tonumber(st[key]) or 0
    end

    if rtype == 1001 then
        local st = stages[tostring(req1)]
        local done = st ~= nil and (st.finished == true or st.is_finished == true or (tonumber(st.star) or 0) > 0)
        return done, done and 1 or 0
    elseif rtype == 2001 then
        local lv = tonumber(acc.role and acc.role.level) or 1
        local target = req2 > 0 and req2 or req1
        return lv >= target, lv
    elseif rtype == 2002 or rtype == 2012 then
        local f = mods.formation or {}
        local heroes = mods.heroes and mods.heroes.list or {}
        local cnt = 0
        for _, hid in ipairs(f.hero_ids or {}) do
            if (tonumber(hid) or 0) > 0 then
                local h = heroes[tostring(hid)]
                if h then
                    local val = (rtype == 2002) and (tonumber(h.level) or 1) or (tonumber(h.rank_lv) or 0)
                    if val >= req2 then
                        cnt = cnt + 1
                    end
                end
            end
        end
        return cnt >= req1, cnt
    elseif rtype == 2011 then
        -- Breakthrough MC >= req2
        local f = mods.formation or {}
        local heroes = mods.heroes and mods.heroes.list or {}
        local rk = 0
        for _, h in pairs(heroes) do
            if h.is_main or (f.hero_ids and tonumber(h.id) == tonumber(f.hero_ids[1])) then
                rk = math.max(rk, tonumber(h.rank_lv) or 0)
            end
        end
        local target = req2 > 0 and req2 or req1
        return rk >= target, rk
    elseif rtype == 2023 then
        -- Upgrade req1 equipment ke Lv.req2
        local eqList = mods.equipments and mods.equipments.list or {}
        local cnt = 0
        for _, e in pairs(eqList) do
            if (tonumber(e.level) or 1) >= req2 then
                cnt = cnt + 1
            end
        end
        return cnt >= req1, cnt
    elseif rtype == 2024 then
        -- req1 hero formasi memiliki 4 slot equipment terpasang semua >= Lv.req2
        local f = mods.formation or {}
        local eqList = mods.equipments and mods.equipments.list or {}
        local slots = mods.equip_slots or {}
        local cnt = 0
        for pos = 1, 6 do
            if (tonumber((f.hero_ids or {})[pos]) or 0) > 0 then
                local worn = slots[tostring(pos)] or slots[pos]
                if type(worn) == "table" then
                    local okAll = true
                    for s = 1, 4 do
                        local eid = worn[tostring(s)] or worn[s]
                        local e = eid and eqList[tostring(eid)] or nil
                        if not e or (tonumber(e.level) or 1) < req2 then
                            okAll = false
                            break
                        end
                    end
                    if okAll then cnt = cnt + 1 end
                end
            end
        end
        return cnt >= req1, cnt
    elseif rtype == 2031 then
        -- Unlock Artifact Soul ID req1
        local souls = mods.artifact_soul and mods.artifact_soul.souls or {}
        local unlocked = false
        if req1 > 0 then
            unlocked = souls[tostring(req1)] ~= nil
        else
            unlocked = next(souls) ~= nil
        end
        return unlocked, unlocked and 1 or 0
    elseif rtype == 2032 then
        -- Cultivate/train Artifact Soul >= req1 kali
        local as = mods.artifact_soul or {}
        local tot = math.max(aimStat("spirit_train_total", false), tonumber(as.train_total) or 0, tonumber(as.train_today) or 0)
        return tot >= req1, tot
    elseif rtype == 2034 then
        -- req1 Artifact Soul dengan inject/star >= req2
        local souls = mods.artifact_soul and mods.artifact_soul.souls or {}
        local cnt = 0
        for _, s in pairs(souls) do
            if (tonumber(s.star) or 0) >= req2 then
                cnt = cnt + 1
            end
        end
        return cnt >= req1, cnt
    elseif rtype == 2051 then
        local f = mods.formation or {}
        local cnt = 0
        for _, hid in ipairs(f.hero_ids or {}) do
            if (tonumber(hid) or 0) > 0 then cnt = cnt + 1 end
        end
        return cnt >= req1, cnt
    elseif rtype == 2061 then
        local olv = tonumber(acc.role and acc.role.officer_level) or 0
        return olv >= req1, olv
    elseif rtype == 3001 then
        -- Pos Eksplorasi Spirit (artifact.stages[req1].passed == true)
        local ast = mods.artifact and mods.artifact.stages or {}
        local st = ast[tostring(req1)]
        local passed = type(st) == "table" and st.passed == true
        return passed, passed and 1 or 0
    elseif rtype == 4001 then
        local dt = mods.daily_tasks or {}
        local claimedToday = 0
        for _, v in pairs(dt.claimed or {}) do
            if v then claimedToday = claimedToday + 1 end
        end
        local tot = math.max(aimStat("daily_task_claimed", false), claimedToday)
        return tot >= req1, tot
    elseif rtype == 5001 then
        local g = mods.gacha or {}
        local sum = 0
        for _, s in pairs(g.types or {}) do sum = sum + (tonumber(s.total) or 0) end
        for _, s in pairs(g.banner or {}) do sum = sum + (tonumber(s.total) or 0) end
        local tot = math.max(sum, tonumber(g.total) or 0)
        return tot >= req1, tot
    elseif rtype == 7001 then
        local ar = mods.arena or {}
        local ds = mods.daily_stats or {}
        local tot = math.max(aimStat("arena_total", false), #(ar.atk or {}), tonumber(ds.arena) or 0)
        return tot >= req1, tot
    elseif rtype == 8001 then
        -- Tower / 三千幻境 clear layer req1 (cek tower & collect_god)
        local cleared = false
        local tw = mods.tower
        if type(tw) == "table" then
            local ly = tw.layers and tw.layers[tostring(req1)]
            if (ly and (tonumber(ly.star) or 0) > 0) or (tonumber(tw.max_layer) or 0) >= req1 then
                cleared = true
            end
        end
        if not cleared and type(mods.collect_god) == "table" then
            for _, maxSid in pairs(mods.collect_god.stages or {}) do
                if (tonumber(maxSid) or 0) >= req1 then
                    cleared = true
                    break
                end
            end
        end
        return cleared, cleared and 1 or 0
    elseif rtype == 9001 then
        local dd = mods.daily_dungeon or {}
        local tot = tonumber(dd.total_clears) or 0
        return tot >= req1, tot
    elseif rtype == 10001 then
        local ter = mods.territory or {}
        local cities = ter.cities or ter
        local city = type(cities) == "table" and (cities[tostring(req1)] or cities[req1]) or nil
        local ok = (type(city) == "table" and (city.occupied == true or (tonumber(city.state) or 0) > 0 or (tonumber(city.hero_id) or 0) > 0))
            or aimStat("territory_occupy", false) >= 1
        return ok, ok and 1 or 0
    elseif rtype == 10002 then
        local ter = mods.territory or {}
        local pat = aimStat("territory_patrol", false)
        for _, c in pairs(ter.cities or ter) do
            if type(c) == "table" and ((tonumber(c.patrol_count) or 0) > 0 or (tonumber(c.hero_id) or 0) > 0) then
                pat = math.max(pat, tonumber(c.patrol_count) or 1)
            end
        end
        return pat >= req1, pat
    elseif rtype == 12001 then
        local hm = mods.daily_event and mods.daily_event.home or mods.home or {}
        local unlocked = math.max(aimStat("home_unlock", false), #(hm.items or {}), (tonumber(hm.daily_day) or 0) > 0 and 1 or 0)
        return unlocked >= req1, unlocked
    elseif rtype == 20001 or rtype == 20002 then
        local dkey = (rtype == 20001) and "buy_vit" or "buy_spirit"
        local dtCond = (rtype == 20001) and "70301" or "70302"
        local dt = mods.daily_tasks or {}
        local fromDt = tonumber(dt.counters and dt.counters[dtCond]) or 0
        local val = math.max(aimStat(dkey, true), fromDt)
        return val >= req1, val
    elseif rtype == 20003 then
        local spent = aimStat("spend_spirit", true)
        return spent >= req1, spent
    elseif rtype == 21001 then
        local swept = (okPS and PS and PS.getSweepItem) and PS.getSweepItem(acc, req1) or 0
        local Inv = require("app.offline.OfflineInventory")
        local owned = Inv.getItem(acc, req1)
        local val = math.max(swept, owned)
        local target = math.max(req2, 1)
        return val >= target, val
    elseif rtype == 22001 then
        local dd = mods.daily_dungeon or {}
        local sc = dd.stage_clears or {}
        local val = tonumber(sc[tostring(req1)]) or 0
        if val == 0 then
            local okC, ddCfg = pcall(require, "app.config.daily_dungeon")
            local drow = okC and ddCfg and ddCfg.get and ddCfg.get(req1) or nil
            if drow then
                local st = dd[tostring(drow.type)]
                if type(st) == "table" and (tonumber(st.max_id) or 0) >= req1 then
                    val = 1
                end
            end
        end
        local target = math.max(req2, 1)
        return val >= target, val
    elseif rtype == 23001 then
        local mg = mods.magic or {}
        local spells = mg.spells or {}
        local found = false
        if req1 > 0 then
            if spells[tostring(req1)] then
                found = true
            else
                for _, sp in pairs(spells) do
                    if type(sp) == "table" and (tonumber(sp.base_id or sp.id) or 0) == req1 then
                        found = true
                        break
                    end
                end
            end
        else
            found = next(spells) ~= nil
        end
        return found, found and 1 or 0
    elseif rtype == 24001 then
        local favTotal = aimStat("favor_up_total", false)
        local sumFav = 0
        for _, h in pairs((mods.heroes and mods.heroes.list) or {}) do
            sumFav = sumFav + (tonumber(h.favor_lv) or 0)
        end
        local val = math.max(favTotal, sumFav)
        return val >= req1, val
    elseif rtype == 25001 then
        local cr = mods.crusade or {}
        local layers = math.max(aimStat("crusade_total", false), tonumber(cr.cleared_layers) or 0, math.max((tonumber(cr.layer) or 1) - 1, 0))
        return layers >= req1, layers
    elseif rtype == 26001 then
        local ks = mods.keepsakes and mods.keepsakes.list or mods.keepsakes or {}
        local worn = 0
        for _, k in pairs(ks) do
            if type(k) == "table" and ((tonumber(k.pos) or 0) > 0 or (tonumber(k.hero_id) or 0) > 0) then
                worn = worn + 1
            end
        end
        local val = math.max(worn, aimStat("keepsake_equip_total", false))
        return val >= req1, val
    elseif rtype == 27001 then
        local ach = mods.achievements and mods.achievements.counters or {}
        local val = math.max(aimStat("multi_dungeon_total", false), tonumber(ach["60901"]) or 0)
        return val >= req1, val
    end
    local nextId = tonumber(row.next_id) or 0
    if nextId > 0 and stages[tostring(nextId)] and stages[tostring(nextId)].finished then
        return true, math.max(req1, 1)
    end
    return false, 0
end
LoginHandler.evalAimMission = evalAimMission

function LoginHandler.syncAimGuide(r, acc, isPush, force)
    if not r or not acc or not (acc.role and acc.role.is_new_guide) then
        return nil
    end
    local okCfg, aimCfg = pcall(require, "app.config.aim_guide_new2")
    if not okCfg or not aimCfg then
        return nil
    end
    local ag = G_OfflineDB:getModule(acc, "aim_guide", {})
    if not ag.mission_id or tonumber(ag.mission_id) == 0 then
        local firstRow = aimCfg.indexOf(1)
        ag.mission_id = firstRow and firstRow.id or 201101
        ag.award_state = 0
        ag.value = 0
    end
    local row = aimCfg.get(ag.mission_id)
    if row then
        local done, val = evalAimMission(acc, row)
        ag.value = val
        if done and (tonumber(ag.award_state) or 0) == 0 then
            ag.award_state = 1
        end
    end
    local payload = {
        mission_id = tonumber(ag.mission_id) or 201101,
        award_state = tonumber(ag.award_state) or 0,
        value = tonumber(ag.value) or 0,
    }
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if isPush and not force and okPS and PS and PS.hasAimChanged and not PS.hasAimChanged(acc, payload) then
        return payload
    end
    if okPS and PS and PS.recordAimPush then
        PS.recordAimPush(acc, payload)
    end
    if mid("ID_S2C_NotifyMissionInfo") then
        r:push(mid("ID_S2C_NotifyMissionInfo"), payload, isPush and {silent = true} or nil)
    end
    return payload
end

local function onGetTargetMissionReward(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local acc = db:getCurrentAccount()
    local okCfg, aimCfg = pcall(require, "app.config.aim_guide_new2")
    if not acc or not okCfg or not aimCfg then
        r:reply(id, {ret = RET.RET_ERROR, id = 0, awards = {}})
        return
    end
    local ag = db:getModule(acc, "aim_guide", {})
    local curId = tonumber(ag.mission_id) or 201101
    local row = aimCfg.get(curId)
    if not row then
        r:reply(id, {ret = RET.RET_ERROR, id = curId, awards = {}})
        return
    end
    local done = evalAimMission(acc, row)
    if not done and (tonumber(ag.award_state) or 0) < 1 then
        r:reply(id, {ret = RET.RET_ERROR, id = curId, awards = {}})
        return
    end
    local awards = {}
    for i = 1, 2 do
        local ty = tonumber(row["reward_type" .. i]) or 0
        local val = tonumber(row["reward_value" .. i]) or 0
        local sz = tonumber(row["reward_size" .. i]) or 0
        if ty > 0 and sz > 0 then
            table.insert(awards, {type = ty, value = val, size = sz})
        end
    end
    if #awards > 0 then
        local Inv = require("app.offline.OfflineInventory")
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
    end
    local nextId = tonumber(row.next_id) or 0
    if nextId > 0 and aimCfg.get(nextId) then
        ag.mission_id = nextId
        ag.award_state = 0
        ag.value = 0
    else
        ag.award_state = 2
    end
    db:markServerDirty(acc.server_id)
    db:saveServer(acc.server_id)
    r:reply(id, {ret = RET.RET_OK, id = curId, awards = awards})
    LoginHandler.syncAimGuide(r, acc, true, true)
end

local function onCreate(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local sid, slot = state.sid, state.slot
    if not sid or not slot then
        log("C2S_Create tanpa C2S_Login sebelumnya")
        r:reply(id, {ret = RET.RET_ERROR})
        return
    end

    local acc = db:getAccount(sid, slot)
    local isTestEndgame = (db.isTestEndgameServer and db:isTestEndgameServer(sid)) == true
    local shouldCompleteCh1 = db:isDevServer(sid) or isTestEndgame
    if not acc then
        local rawType = math.floor(tonumber(msg.type) or 5)
        local isDev = db:isDevServer(sid)
        local cloneFrom = db:takePendingClone(sid)
        if cloneFrom and (cloneFrom == slot or not db:getAccount(sid, cloneFrom)) then
            cloneFrom = nil
        end
        local isNewGuide = (not isDev) and (not isTestEndgame) and (not cloneFrom) and (rawType > 4 or CONFIG_TUTORIAL_ENABLE == true)
        local camp
        if isNewGuide then
            camp = (rawType >= 1 and rawType <= 4) and rawType or 5
        else
            camp = (rawType >= 1 and rawType <= 4) and rawType or 1
        end
        local baseId = LoginHandler.MAIN_HERO_BY_CAMP[camp] or 7001

        local err
        acc, err = db:createAccount(sid, slot, {
            name = msg.name or "",
            base_id = baseId,
            camp = camp,
            clone_from_slot = cloneFrom,
        })
        if not acc then
            log("createAccount gagal: %s", tostring(err))
            r:reply(id, {ret = RET.RET_ERROR})
            return
        end

        if cloneFrom then
            -- clone memakai hero utama & faksi sumber (modul hero ikut tersalin),
            -- tapi tetap minta nama baru lewat popup create_name
            local src = db:getAccount(sid, cloneFrom)
            acc.role.base_id = src.role.base_id
            acc.role.camp = src.role.camp
            acc.role.change_name_count = 0
            acc.role.skip_guide = 1
            acc.role.is_new_guide = false
            acc.role.new_process = 0
            shouldCompleteCh1 = true
            log("akun slot %d = clone slot %d", slot, cloneFrom)
        elseif isNewGuide then
            acc.role.camp = camp
            acc.role.base_id = baseId
            acc.role.change_name_count = 0
            acc.role.is_new_guide = true
            acc.role.new_process = 1
            acc.role.skip_guide = (msg.is_skip == true or msg.is_skip == 1) and 1 or 0
            acc.role.new_guide_ids = {}
            if acc.role.skip_guide == 1 then
                shouldCompleteCh1 = true
            end
        else
            acc.role.change_name_count = 0
            acc.role.skip_guide = 1
            acc.role.is_new_guide = false
            acc.role.new_process = 0
        end
    end

    LoginHandler.ensureStarterData(acc)
    if isTestEndgame and not (acc.role and acc.role.endgame_seeded) then
        local okSeed, Seeder = pcall(require, "app.offline.OfflineEndgameSeeder")
        if okSeed and Seeder and Seeder.seedAccount then
            pcall(Seeder.seedAccount, acc)
        end
    end
    if shouldCompleteCh1 then
        local okSH, SH = pcall(require, "app.offline.handlers.StageAndDungeonHandler")
        if okSH and SH and SH.ensureMainChapter1Complete then
            SH.ensureMainChapter1Complete(acc, true)
        end
    end
    db:setCurrentSession(sid, slot)
    log("create %s slot %d uid %d (Server Day %d)", serverName(sid), slot, acc.uid, db:getServerDay(sid))
    r:reply(id, {ret = RET.RET_OK, uid = acc.uid, sid = sid})
end

-- Berikan hero pendamping awal Elder Sister Yan (2402 / 燕师姐) setelah pilih faksi & nama
-- agar pemain bertarung berdua di Chapter 1-1 dan Kong Kong (2401) dari gacha 1x menjadi hero ke-3.
function LoginHandler.ensureStarterSisterYan(acc)
    if not acc or not acc.role then
        return false
    end
    local db = G_OfflineDB
    local heroes = db:getModule(acc, "heroes", nil)
    if type(heroes) ~= "table" or type(heroes.list) ~= "table" then
        heroes = {next_index = 1, list = {}}
        db:setModule(acc, "heroes", heroes)
    end
    local yanBaseId = LoginHandler.STARTER_YAN_BASE_ID
    for _, h in pairs(heroes.list) do
        if tonumber(h.base_id) == yanBaseId then
            acc.role.starter_yan_granted = true
            return false
        end
    end
    if acc.role.starter_yan_granted == true then
        return false
    end
    local heroId = acc.uid * LoginHandler.HERO_UID_MUL + (tonumber(heroes.next_index) or 1)
    heroes.next_index = (tonumber(heroes.next_index) or 1) + 1
    local yanHero = {
        id = heroId,
        base_id = yanBaseId,
        level = 1,
        exp = 0,
        rank_lv = 0,
        star_level = 0,
        is_main = false,
    }
    local okHT, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okHT and HT and HT.normalizeHeroExp then
        HT.normalizeHeroExp(yanHero)
    end
    heroes.list[tostring(heroId)] = yanHero
    acc.role.starter_yan_granted = true

    local f = db:getModule(acc, "formation", nil)
    if type(f) == "table" and type(f.hero_ids) == "table" then
        local placedSlot = nil
        for i = 2, 6 do
            if (tonumber(f.hero_ids[i]) or 0) == 0 then
                f.hero_ids[i] = heroId
                placedSlot = i
                break
            end
        end
        -- Tata letak awal sesuai game asli: MC di pos 2 (depan-tengah), Sister Yan di pos 6 (belakang-bawah)
        if placedSlot == 2 and type(f.embattle) == "table" then
            f.embattle = {2, 6, 0, 0, 0, 0}
        end
    end
    if okHT and HT and HT.normalizeEmbattle then
        HT.normalizeEmbattle(acc)
    end
    return true
end

local function onSetRoleCamp(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local acc = db:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET.RET_ERROR})
        return
    end
    local camp = math.floor(tonumber(msg.camp) or 1)
    if camp < 1 or camp > 4 then
        camp = 1
    end
    acc.role.camp = camp
    acc.role.base_id = LoginHandler.MAIN_HERO_BY_CAMP[camp] or 7001
    local heroes = db:getModule(acc, "heroes", nil)
    if heroes and heroes.list then
        for _, h in pairs(heroes.list) do
            if h.is_main then
                h.base_id = acc.role.base_id
            end
        end
    end
    LoginHandler.ensureStarterSisterYan(acc)
    local name = msg.name and string.trim(msg.name) or ""
    if name ~= "" then
        acc.name = name
    end
    acc.role.change_name_count = math.max((acc.role.change_name_count or 0) + 1, 1)
    local isSkip = (msg.is_skip == true or msg.is_skip == 1)
    if isSkip then
        acc.role.skip_guide = 1
        acc.role.guide_id = 20000
        for gid = 100, 4200, 100 do
            appendGuideId(acc, gid + 1)
        end
        appendGuideId(acc, 9900)
        for gid = 10000, 12100, 100 do
            appendGuideId(acc, gid + 1)
        end
        appendGuideId(acc, 20000)
    else
        acc.role.skip_guide = 0
        appendGuideId(acc, 201)
    end
    -- PLAN FIX 10: Selesaikan Chapter 1 penuh (stage 100105..100107 / 100101..100104 + story_point)
    -- pada SEMUA jalur SetRoleCamp (baik normal New Guide 2.0 maupun skip tutorial) agar
    -- client ChapterData:_s2cGetStoryPoint tidak meng-clamp pointIndex turun dan Bab 2..28 terbuka.
    local okSH, SH = pcall(require, "app.offline.handlers.StageAndDungeonHandler")
    if okSH and SH and SH.ensureMainChapter1Complete then
        SH.ensureMainChapter1Complete(acc, true)
    end
    local okHT, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okHT and HT and HT.recalcPower then
        HT.recalcPower(acc)
    end
    db:markServerDirty(acc.server_id)
    db:saveServer(acc.server_id)
    r:push(mid("ID_S2C_GetUser"), {user = LoginHandler.buildUser(acc)})
    r:push(mid("ID_S2C_GetHero"), {heros = LoginHandler.buildHeroes(acc)})
    r:push(mid("ID_S2C_GetFormation"), LoginHandler.buildFormation(acc))
    r:reply(id, {ret = RET.RET_OK, uid = acc.uid, sid = acc.server_id, result = ""})
end

-- Modul Batch 5+ yang mengirim data awal saat Flush (urutan = urutan push)
LoginHandler.EXTRA_INIT_MODULES = {
    "app.offline.handlers.ArenaAndPvpHandler",
    "app.offline.handlers.GuildHandler",
    "app.offline.handlers.MailAndAuctionHandler",
    "app.offline.handlers.RechargeHandler",              -- PLAN FIX 22 (MonthCard & RechargeMoney saat Flush)
    "app.offline.handlers.ActivityAndMiniGameHandler",  -- Batch 7 / Plan 19
    "app.offline.handlers.PassAndPayPackHandler",       -- Plan Fix 3 / 22 (Funds, DailyGift, Desire, SevenGoods, dll.)
    "app.offline.handlers.ShopHandler",                 -- Plan Fix 3 (HotBagEnd & Shop buy_count)
    "app.offline.handlers.SocialAndCoopHandler",        -- Batch 7 / Plan 20
    "app.offline.handlers.GiftCodeAndQoLHandler",       -- Batch 7 / Plan 21 (Title/Head Frame)
    "app.offline.handlers.DailyEventHandler",           -- Plan Fix 5 (Daily Tasks, Achievements)
    "app.offline.handlers.ItemAndCollectionHandler",    -- Plan Fix 5 (ArtifactSouls)
    "app.offline.handlers.GachaHandler",                -- Push S2C_RecruitInfo & S2C_SpecialDrawInfo saat login (cegah DrawCardView crash nil)
    "app.offline.handlers.FantasyServerHandler",        -- Plan Fix 8 (Server Prestise / Fantasy Server)
    "app.offline.handlers.ChaseHandler",                -- Plan Fix 13 (Push S2C_ChaseStateNotify saat Flush)
    "app.offline.handlers.EndgameSystemsHandler",       -- Plan Fix 17 (Mount/Pet/ImmortalArtifact/Magic/Avatar/GodSoul/Wizard)
    "app.offline.handlers.HeroAndTeamHandler",          -- Plan Fix 18 (Instrument/Keepsake/KeepsakeSuit)
}

local function onFlush(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local acc = db:getCurrentAccount()
    if not acc then
        log("C2S_Flush tanpa sesi aktif")
        r:reply(id, {ret = RET.RET_ERROR})
        return
    end
    clearFunctionCheckCache()
    -- PLAN FIX 26 (7F): Invalidate cache bot agar level bot selalu < level akun yang baru login
    local okEng, Eng = pcall(require, "app.offline.OfflineBotEngine")
    if okEng and Eng and Eng.invalidateServer then
        Eng.invalidateServer(acc.server_id)
    end
    LoginHandler.ensureStarterData(acc)
    -- Batch 4 / Plan 11: CP akun dihitung ulang sebelum data dikirim
    local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okH and HT.recalcPower then
        HT.recalcPower(acc)
    end
    LoginHandler.pushInitialData(r, acc)
    -- Batch 4 / Plan 12: data chapter/stage/tower/dungeon
    local okS, SH = pcall(require, "app.offline.handlers.StageAndDungeonHandler")
    if okS and SH.pushInitialData then
        SH.pushInitialData(r, acc)
    end
    -- Batch 5: Arena/Revenge (Plan 13), Guild (Plan 14), Mail & Lelang (Plan 15)
    for _, name in ipairs(LoginHandler.EXTRA_INIT_MODULES) do
        local okM, M = pcall(require, name)
        if okM and type(M) == "table" and M.pushInitialData then
            local okP, err = pcall(M.pushInitialData, r, acc)
            if not okP then
                log("pushInitialData %s gagal: %s", name, tostring(err))
            end
        end
    end
    if acc.role and acc.role.is_new_guide == true then
        LoginHandler.syncAimGuide(r, acc, false, true)
    end
    -- PLAN FIX 19: Seed delta cache real-time progress setelah seluruh snapshot Flush terkirim
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.seedFromInitial then
        pcall(PS.seedFromInitial, acc)
    end
    r:reply(id, {ret = RET.RET_OK, today_online_time = 0})
    db:flush()
    -- Batch 3 / Plan 9: pita pengumuman bot mulai berjalan setelah masuk game
    local okGen, Gen = pcall(require, "app.offline.OfflineRollNoticeGenerator")
    if okGen and type(Gen) == "table" and Gen.start then
        Gen.start()
    end
    -- PLAN FIX 9: ambient Global/Lang/Guild bot chat hidup
    local okChat, ChatGen = pcall(require, "app.offline.OfflineBotChatGenerator")
    if okChat and type(ChatGen) == "table" and ChatGen.start then
        pcall(ChatGen.start)
    end
end

local function onChangeName(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local acc = db:getCurrentAccount()
    local name = msg.name and string.trim(msg.name) or ""
    if not acc or name == "" then
        r:reply(id, {ret = RET.RET_ERROR})
        return
    end
    acc.name = name
    acc.role.change_name_count = (acc.role.change_name_count or 0) + 1
    db:markServerDirty(acc.server_id)
    db:saveServer(acc.server_id)
    -- perbarui UserBaseData (nama) sebelum popup menutup & Main City dibuka
    r:push(mid("ID_S2C_GetUser"), {user = LoginHandler.buildUser(acc)})
    r:reply(id, {ret = RET.RET_OK})
    log("ganti nama uid %d -> %s", acc.uid, name)
end

local function onUpdateGuideId(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local guideId = math.floor(tonumber(msg.guide_id) or 0)
    if acc then
        appendGuideId(acc, guideId)
        G_OfflineDB:markServerDirty(acc.server_id)
        G_OfflineDB:saveServer(acc.server_id)
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, guide_id = guideId})
end

local function onGeneralGuide(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local guideId = math.floor(tonumber(msg.guideid or msg.guide_id) or 0)
    if acc and guideId > 0 then
        appendGuideId(acc, guideId)
        G_OfflineDB:markServerDirty(acc.server_id)
        G_OfflineDB:saveServer(acc.server_id)
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, guide_id = guideId})
    local subId = math.floor(tonumber(msg.sub_msgid) or 0)
    if subId > 0 then
        local subMsg = {}
        if type(msg.sub_msg) == "table" then
            subMsg = msg.sub_msg
        elseif type(msg.sub_msg) == "string" and #msg.sub_msg > 0 then
            if pbc and pbc.decode and MessageConst and MessageConst["cs" .. subId] then
                local okD, dec = pcall(pbc.decode, MessageConst["cs" .. subId], msg.sub_msg)
                if okD and type(dec) == "table" then
                    subMsg = dec
                end
            elseif json and json.decode then
                local okJ, decJ = pcall(json.decode, msg.sub_msg)
                if okJ and type(decJ) == "table" then
                    subMsg = decJ
                end
            end
        end
        -- Simulasikan jeda RTT server asli (~0.25s) agar TutorialSequence selesai
        -- melewati delay(0.1) & TutorialAction lalu sempat mendaftarkan TutorialWait
        -- sebelum paket S2C sub_msgid (renwu2, zhaomu1, shengji1, tupo1, dst.) tiba.
        local okSched, sched = pcall(require, "cocos.framework.scheduler")
        if okSched and sched and sched.performWithDelayGlobal then
            sched.performWithDelayGlobal(function()
                r:handle(subId, subMsg)
            end, 0.25)
        else
            r:handle(subId, subMsg)
        end
    end
end

local function onSetClientTag(r, id, msg)
    r:reply(id, {ret = MessageErrorConst.RET_OK, lang = msg.lang or ""}, {silent = true})
end

local function onUpdateStoryProgress(r, id, msg)
    -- Telemetry client New Guide 2.0 (tidak ada S2C balasan)
end

-- PLAN FIX 15 & 18: Handler RoleFly (满级养成 Lv.155+: 识海 Upgrade / 塑灵 Train / 化物 Practice) + sinkronisasi CP
local function pushRoleFlyUpdate(r, acc)
    local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okH and HT and HT.recalcPower then
        pcall(HT.recalcPower, acc)
    end
    local rfMsg = LoginHandler.buildRoleFly(acc)
    if mid("ID_S2C_OpObject") then
        r:push(mid("ID_S2C_OpObject"), {
            user_id = acc.uid,
            roleFly = {update = rfMsg},
        })
    end
    r:push(mid("ID_S2C_GetUser"), {user = LoginHandler.buildUser(acc)})
end

local function onRoleFlyUpgrade(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local acc = db:getCurrentAccount()
    if not acc or (tonumber(acc.role and acc.role.level) or 1) < 155 then
        r:reply(id, {ret = RET.RET_ERROR})
        return
    end
    local rf = LoginHandler.ensureRoleFly(acc)
    local okCfg, flyCfg = pcall(require, "app.config.role_fly")
    local nextRow = okCfg and flyCfg and flyCfg.get and flyCfg.get(rf.level + 1) or nil
    if not nextRow or (tonumber(nextRow.exp) or 0) <= 0 then
        r:reply(id, {ret = RET.RET_ERROR})
        return
    end
    local needExp = tonumber(nextRow.exp) or 0
    local curExp = tonumber(acc.role.exp) or 0
    if curExp >= needExp then
        acc.role.exp = curExp - needExp
    end
    rf.level = rf.level + 1
    db:markServerDirty(acc.server_id)
    db:saveServer(acc.server_id)
    pushRoleFlyUpdate(r, acc)
    r:reply(id, {ret = RET.RET_OK})
end

local function onRoleFlyTrain(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local acc = db:getCurrentAccount()
    if not acc or (tonumber(acc.role and acc.role.level) or 1) < 155 then
        r:reply(id, {ret = RET.RET_ERROR})
        return
    end
    local rf = LoginHandler.ensureRoleFly(acc)
    local okCfg, trCfg = pcall(require, "app.config.role_fly_training")
    if not okCfg or not trCfg then
        r:reply(id, {ret = RET.RET_ERROR})
        return
    end
    local function findNode(tLv, tId)
        for i = 1, trCfg.length() do
            local row = trCfg.indexOf(i)
            if row.training_level == tLv and row.training_id == tId then
                return row
            end
        end
        return nil
    end
    local steps = (msg and msg.one_key == true) and 10 or 1
    local advanced = 0
    local Inv = require("app.offline.OfflineInventory")
    local op = Inv.newOp(acc)
    for _ = 1, steps do
        local nextNode = findNode(rf.train_level, rf.train_id + 1)
        if not nextNode then
            nextNode = findNode(rf.train_level + 1, 1)
            if nextNode and (tonumber(nextNode.fly_level_limit) or 0) <= rf.level then
                rf.train_level = rf.train_level + 1
                rf.train_id = 0
            else
                break
            end
        end
        if not nextNode or (tonumber(nextNode.fly_level_limit) or 0) > rf.level then
            break
        end
        for k = 1, 2 do
            local ty = tonumber(nextNode["type" .. k]) or 0
            local val = tonumber(nextNode["value" .. k]) or 0
            local sz = tonumber(nextNode["size" .. k]) or 0
            if ty > 0 and sz > 0 then
                Inv.cost(acc, op, ty, val, sz)
            end
        end
        rf.train_id = rf.train_id + 1
        advanced = advanced + 1
    end
    if advanced == 0 then
        r:reply(id, {ret = RET.RET_ERROR})
        return
    end
    Inv.flush(r, op)
    db:markServerDirty(acc.server_id)
    db:saveServer(acc.server_id)
    pushRoleFlyUpdate(r, acc)
    r:reply(id, {ret = RET.RET_OK})
end

local function onRoleFlyPractice(r, id, msg)
    local db = G_OfflineDB
    local RET = MessageErrorConst
    local acc = db:getCurrentAccount()
    if not acc or (tonumber(acc.role and acc.role.level) or 1) < 155 then
        r:reply(id, {ret = RET.RET_ERROR, objects = {}})
        return
    end
    local rf = LoginHandler.ensureRoleFly(acc)
    local Inv = require("app.offline.OfflineInventory")
    local op = Inv.newOp(acc)
    local gainExp = 0
    local used = {}
    for _, obj in ipairs((msg and msg.objects) or {}) do
        local ty = tonumber(obj.type) or 0
        local val = tonumber(obj.value) or 0
        local sz = math.max(math.floor(tonumber(obj.size) or 0), 0)
        if ty > 0 and val > 0 and sz > 0 then
            Inv.cost(acc, op, ty, val, sz)
            gainExp = gainExp + sz * 50
            table.insert(used, {type = ty, value = val, size = sz})
        end
    end
    if gainExp <= 0 then
        gainExp = 50
    end
    rf.practice_exp = rf.practice_exp + gainExp
    rf.practice_all_exp = rf.practice_all_exp + gainExp
    local okCfg, prCfg = pcall(require, "app.config.role_fly_practice")
    if okCfg and prCfg then
        local function findPr(pLv, pId)
            for i = 1, prCfg.length() do
                local row = prCfg.indexOf(i)
                if row.practice_level == pLv and row.practice_id == pId then
                    return row
                end
            end
            return nil
        end
        for _ = 1, 20 do
            local nextPr = findPr(rf.practice_level, rf.practice_id + 1)
            if not nextPr then
                local nextGroup = findPr(rf.practice_level + 1, 1)
                if nextGroup and (tonumber(nextGroup.fly_level_limit) or 0) <= rf.level then
                    rf.practice_level = rf.practice_level + 1
                    rf.practice_id = 0
                    nextPr = nextGroup
                else
                    break
                end
            end
            local need = tonumber(nextPr and nextPr.exp) or 0
            if not nextPr or need <= 0 or (tonumber(nextPr.fly_level_limit) or 0) > rf.level or rf.practice_exp < need then
                break
            end
            rf.practice_exp = rf.practice_exp - need
            rf.practice_id = rf.practice_id + 1
        end
    end
    Inv.flush(r, op)
    db:markServerDirty(acc.server_id)
    db:saveServer(acc.server_id)
    pushRoleFlyUpdate(r, acc)
    r:reply(id, {ret = RET.RET_OK, objects = used})
end

-- -----------------------------------------------------------------------------
function LoginHandler.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_Login", onLogin)
    reg("ID_C2S_Create", onCreate)
    reg("ID_C2S_SetRoleCamp", onSetRoleCamp)
    reg("ID_C2S_Flush", onFlush)
    reg("ID_C2S_ChangeName", onChangeName)
    reg("ID_C2S_UpdateGuideId", onUpdateGuideId)
    reg("ID_C2S_UpdateNewGuideId", onUpdateGuideId)
    reg("ID_C2S_GeneralGuide", onGeneralGuide)
    reg("ID_C2S_GeneralNewGuide", onGeneralGuide)
    reg("ID_C2S_GetTargetMissionReward", onGetTargetMissionReward)
    reg("ID_C2S_SetClientTag", onSetClientTag)
    reg("ID_C2S_UpdateStoryProgress", onUpdateStoryProgress)
    reg("ID_C2S_RoleFlyUpgrade", onRoleFlyUpgrade)
    reg("ID_C2S_RoleFlyTrain", onRoleFlyTrain)
    reg("ID_C2S_RoleFlyPractice", onRoleFlyPractice)
end

return LoginHandler
