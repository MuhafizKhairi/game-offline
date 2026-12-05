-- =============================================================================
-- ChaseHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- PLAN FIX 13 : Aktivasi Penuh Bansos "Subsidi Perjalanan ke Barat" (CHASE_REWARD)
--
-- Protokol resmi (cs.proto 41300..41306):
--   S2C_ChaseStateNotify   (41304) : push saat C2S_Flush & pasca tiap klaim/beli
--   C2S_GetChaseResReward  (41300) -> S2C_GetChaseResReward  (41301)
--   C2S_BuyChasePrivilege  (41302) -> S2C_BuyChasePrivilege  (41303)
--   C2S_GetChaseFuncReward (41305) -> S2C_GetChaseFuncReward (41306)
--
-- Desain adaptif mode offline:
--   * Terlambat masuk server (lateDays >= 1): grantDays = min(lateDays, 7) persis asli.
--   * Masuk di Hari 1 (lateDays == 0): Subsidi Pemula 2 Hari agar ikon & semua sub-tab
--     langsung aktif di Lv.5+.
--   * Melewatkan hari tidak login (missedDays = curDay - last_day - 1 >= 1): kuota
--     subsidi otomatis bertambah sesuai hari terlewat (dibatasi cap 7 hari).
-- =============================================================================

local ChaseHandler = {}
local CH = ChaseHandler

local Inv = require("app.offline.OfflineInventory")

CH.PRIVILEGE_COST = 50   -- 50 Ingot (DataConst.RES_DIAMOND = 2)
CH.MAX_DAYS_CAP   = 7
CH.STARTER_DAYS   = 2

-- Kuota per hari untuk 7 entri chase_res_reward.lua
local RES_PER_DAY = {
    [1] = 240,  -- Stamina-Pemulihan Alami (50/klaim)
    [2] = 48,   -- Vigor-Pemulihan Alami   (20/klaim)
    [3] = 150,  -- Stamina-Ikut Jamuan     (50/klaim)
    [4] = 10,   -- 10X Setiap Hari         (10 Thousand Jade/klaim)
}

local WEEKEND_RES_IDS = {5, 6, 7}
local WEEKEND_CAP     = 3

local PRIVILEGE_REWARDS = {
    [1] = {type = Inv.TYPE_RESOURCE, value = Inv.RES_VIT,    size = 50}, -- Beli Stamina
    [2] = {type = Inv.TYPE_RESOURCE, value = Inv.RES_SPIRIT, size = 20}, -- Beli Vigor
}

local function log(fmt, ...)
    print("[ChaseHandler] " .. string.format(fmt, ...))
end

local function safeRequire(name)
    local ok, mod = pcall(require, name)
    if ok then return mod end
    return nil
end

local function OK() return MessageErrorConst.RET_OK end
local function ERR() return MessageErrorConst.RET_ERROR end

local function getState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.chase
    if type(st) ~= "table" then
        st = {
            initialized = false,
            last_day = 0,
            late_days = 0,
            res = {},
            privileges = {
                ["1"] = {freeTime = 0, buyTime = 0},
                ["2"] = {freeTime = 0, buyTime = 0},
            },
            func = {},
            trigger_func = {},
        }
        acc.modules.chase = st
    end
    st.res = st.res or {}
    st.privileges = st.privileges or {}
    st.privileges["1"] = st.privileges["1"] or {freeTime = 0, buyTime = 0}
    st.privileges["2"] = st.privileges["2"] or {freeTime = 0, buyTime = 0}
    st.func = st.func or {}
    st.trigger_func = st.trigger_func or {}
    return st
end
CH.state = getState

local function addQuotaForDays(st, days, includeWeekend)
    days = math.max(math.floor(tonumber(days) or 0), 0)
    if days <= 0 then return end

    -- 1) Tarik Resource (ID 1..4 skala hari, ID 5..7 bonus weekend)
    for id, perDay in pairs(RES_PER_DAY) do
        local key = tostring(id)
        local cap = perDay * CH.MAX_DAYS_CAP
        local cur = tonumber(st.res[key]) or 0
        st.res[key] = math.min(cur + perDay * days, cap)
    end
    for _, id in ipairs(WEEKEND_RES_IDS) do
        local key = tostring(id)
        local cur = tonumber(st.res[key]) or 0
        if includeWeekend then
            st.res[key] = math.min(cur + 1, WEEKEND_CAP)
        elseif st.res[key] == nil then
            st.res[key] = 0
        end
    end

    -- 2) Pembelian kembali Hak Istimewa (ID 1 Stamina, ID 2 Vigor)
    for _, pid in ipairs({"1", "2"}) do
        local p = st.privileges[pid]
        p.freeTime = math.min((tonumber(p.freeTime) or 0) + 8 * days, 8 * CH.MAX_DAYS_CAP)
        p.buyTime  = math.min((tonumber(p.buyTime) or 0)  + 4 * days, 4 * CH.MAX_DAYS_CAP)
    end

    -- 3) Kejar Gameplay (chase_function_reward.lua dengan reward_switch == 1)
    local funcCfg = safeRequire("app.config.chase_function_reward")
    if funcCfg then
        for i = 1, funcCfg.length() do
            local row = funcCfg.indexOf(i)
            if row and (tonumber(row.reward_switch) or 0) == 1 then
                local fid = tonumber(row.id) or 0
                local key = tostring(fid)
                local rtype = tonumber(row.reward_type) or 0
                local rsize = tonumber(row.reward_size) or 0
                local s1    = tonumber(row.size1) or 0
                local perDay
                if rtype == 5 then
                    -- reward_type 5: ChaseFuncCell menampilkan count * size1 -> count = jumlah hari
                    perDay = 1
                elseif rtype == 4 then
                    -- reward_type 4: ChaseFuncCell menampilkan count langsung
                    perDay = math.max(s1, 1)
                else
                    perDay = (rsize > 0) and rsize or 1
                end
                local cap = perDay * CH.MAX_DAYS_CAP
                local cur = tonumber(st.func[key]) or 0
                st.func[key] = math.min(cur + perDay * days, cap)
                if rtype == 5 and st.func[key] > 0 then
                    -- Langsung siap diklaim saat fitur terbuka di mode offline
                    st.trigger_func[key] = 1
                end
            end
        end
    end
end

function CH.syncState(acc)
    if not acc then return nil end
    local db = G_OfflineDB
    local sid = acc.server_id
    local st = getState(acc)
    local curDay = db:getServerDay(sid)
    local info = db:getServerInfo(sid) or {}
    local openTime = tonumber(info.open_time) or 0
    local createTime = tonumber(acc.create_time) or openTime
    local lateDays = math.floor(math.max(createTime - openTime, 0) / 86400)

    if not st.initialized then
        local grantDays = math.min(math.max(lateDays, CH.STARTER_DAYS), CH.MAX_DAYS_CAP)
        st.initialized = true
        st.late_days = lateDays
        st.last_day = curDay
        addQuotaForDays(st, grantDays, true)
        db:markServerDirty(sid)
    elseif curDay > (tonumber(st.last_day) or 0) then
        local missed = curDay - (tonumber(st.last_day) or 0) - 1
        if missed >= 1 then
            local addDays = math.min(missed, CH.MAX_DAYS_CAP)
            st.late_days = (tonumber(st.late_days) or 0) + addDays
            addQuotaForDays(st, addDays, missed >= 3)
        end
        st.last_day = curDay
        db:markServerDirty(sid)
    end
    return st
end

local function mapToIntMapList(tbl)
    local keys = {}
    for k in pairs(tbl or {}) do
        local n = tonumber(k)
        if n then table.insert(keys, n) end
    end
    table.sort(keys)
    local out = {}
    for _, id in ipairs(keys) do
        local val = math.max(math.floor(tonumber(tbl[tostring(id)]) or 0), 0)
        table.insert(out, {Key = id, Value = val})
    end
    return out
end

function CH.buildNotify(acc)
    local st = CH.syncState(acc)
    local privList = {}
    for _, pid in ipairs({1, 2}) do
        local p = st.privileges[tostring(pid)] or {}
        table.insert(privList, {
            privilegeId = pid,
            freeTime = math.max(math.floor(tonumber(p.freeTime) or 0), 0),
            buyTime  = math.max(math.floor(tonumber(p.buyTime) or 0), 0),
        })
    end
    return {
        chase_res    = mapToIntMapList(st.res),
        chase_func   = mapToIntMapList(st.func),
        privileges   = privList,
        trigger_func = mapToIntMapList(st.trigger_func),
    }
end

function CH.pushState(r, acc)
    if not r or not acc then return end
    if MessageIDConst.ID_S2C_ChaseStateNotify then
        r:push(MessageIDConst.ID_S2C_ChaseStateNotify, CH.buildNotify(acc), {silent = true})
    end
end

function CH.pushInitialData(r, acc)
    if not acc then return end
    CH.syncState(acc)
    CH.pushState(r, acc)
end

-- PLAN FIX 19: Helper resmi untuk membaca & mengonsumsi kuota Chase (Arena ID 11, Daily Dungeon ID 5..9, dll.)
function CH.getFuncCount(acc, funcId)
    if not acc or not funcId then return 0 end
    local st = CH.syncState(acc)
    if not st or type(st.func) ~= "table" then return 0 end
    return math.max(math.floor(tonumber(st.func[tostring(funcId)]) or 0), 0)
end

function CH.consumeFuncCount(r, acc, funcId, n)
    if not acc or not funcId then return 0 end
    local want = math.max(math.floor(tonumber(n) or 1), 0)
    if want <= 0 then return 0 end
    local st = CH.syncState(acc)
    if not st or type(st.func) ~= "table" then return 0 end
    local key = tostring(funcId)
    local cur = math.max(math.floor(tonumber(st.func[key]) or 0), 0)
    local used = math.min(cur, want)
    if used > 0 then
        st.func[key] = cur - used
        if G_OfflineDB and acc.server_id then
            G_OfflineDB:markServerDirty(acc.server_id)
        end
        if r then
            CH.pushState(r, acc)
        end
    end
    return used
end

-- -----------------------------------------------------------------------------
-- C2S_GetChaseResReward (41300) -> S2C_GetChaseResReward (41301)
-- -----------------------------------------------------------------------------
local function onGetChaseResReward(r, c2sId, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local id = math.floor(tonumber(msg.id) or 0)
    local resCfg = safeRequire("app.config.chase_res_reward")
    local cfg = resCfg and resCfg.get(id) or nil
    if not acc or not cfg then
        r:reply(c2sId, {ret = ERR(), awards = {}})
        return
    end
    local st = CH.syncState(acc)
    local key = tostring(id)
    local curVal = math.floor(tonumber(st.res[key]) or 0)
    if curVal <= 0 then
        r:reply(c2sId, {ret = ERR(), awards = {}})
        return
    end

    local awards = {}
    if (tonumber(cfg.type2) or 0) == 0 then
        -- Single reward (ID 1..4): curVal = total resource/item, klaim per size1
        local step = math.max(tonumber(cfg.size1) or 1, 1)
        local claimSize = math.min(curVal, step)
        st.res[key] = curVal - claimSize
        table.insert(awards, {
            type  = tonumber(cfg.type1) or 0,
            value = tonumber(cfg.value1) or 0,
            size  = claimSize,
        })
    else
        -- Multi reward (ID 5..7): curVal = jumlah kali klaim
        st.res[key] = curVal - 1
        for i = 1, 4 do
            local t = tonumber(cfg["type" .. i]) or 0
            local v = tonumber(cfg["value" .. i]) or 0
            local s = tonumber(cfg["size" .. i]) or 0
            if t > 0 and s > 0 then
                table.insert(awards, {type = t, value = v, size = s})
            end
        end
    end

    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)

    -- Push state notify lebih dulu agar ChaseData sudah terbarui sebelum ChaseResView:_updateUI()
    CH.pushState(r, acc)
    r:reply(c2sId, {ret = OK(), awards = awards})
end

-- -----------------------------------------------------------------------------
-- C2S_BuyChasePrivilege (41302) -> S2C_BuyChasePrivilege (41303)
-- -----------------------------------------------------------------------------
local function onBuyChasePrivilege(r, c2sId, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local pid = math.floor(tonumber(msg.id) or 0)
    local rewardTpl = PRIVILEGE_REWARDS[pid]
    if not acc or not rewardTpl then
        r:reply(c2sId, {ret = ERR(), awards = {}})
        return
    end
    local st = CH.syncState(acc)
    local p = st.privileges[tostring(pid)]
    if not p then
        r:reply(c2sId, {ret = ERR(), awards = {}})
        return
    end

    local freeTime = math.floor(tonumber(p.freeTime) or 0)
    local buyTime  = math.floor(tonumber(p.buyTime) or 0)
    local op = Inv.newOp(acc)

    if freeTime > 0 then
        p.freeTime = freeTime - 1
    elseif buyTime > 0 then
        if Inv.getCurrency(acc, 2) < CH.PRIVILEGE_COST then
            r:reply(c2sId, {ret = ERR(), awards = {}})
            return
        end
        Inv.cost(acc, op, Inv.TYPE_RESOURCE, 2, CH.PRIVILEGE_COST)
        p.buyTime = buyTime - 1
    else
        r:reply(c2sId, {ret = ERR(), awards = {}})
        return
    end

    local awards = {{type = rewardTpl.type, value = rewardTpl.value, size = rewardTpl.size}}
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)

    CH.pushState(r, acc)
    r:reply(c2sId, {ret = OK(), awards = awards})
end

-- -----------------------------------------------------------------------------
-- C2S_GetChaseFuncReward (41305) -> S2C_GetChaseFuncReward (41306)
-- -----------------------------------------------------------------------------
local function onGetChaseFuncReward(r, c2sId, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local fid = math.floor(tonumber(msg.id) or 0)
    local funcCfg = safeRequire("app.config.chase_function_reward")
    local cfg = funcCfg and funcCfg.get(fid) or nil
    if not acc or not cfg then
        r:reply(c2sId, {ret = ERR(), awards = {}})
        return
    end
    local st = CH.syncState(acc)
    local key = tostring(fid)
    local count = math.floor(tonumber(st.func[key]) or 0)
    local trig  = math.floor(tonumber(st.trigger_func[key]) or 0)
    if count <= 0 or trig ~= 1 then
        r:reply(c2sId, {ret = ERR(), awards = {}})
        return
    end

    local awards = {}
    for i = 1, 4 do
        local t = tonumber(cfg["type" .. i]) or 0
        local v = tonumber(cfg["value" .. i]) or 0
        local s = tonumber(cfg["size" .. i]) or 0
        if t > 0 and s > 0 then
            table.insert(awards, {type = t, value = v, size = s * count})
        end
    end
    if #awards == 0 then
        r:reply(c2sId, {ret = ERR(), awards = {}})
        return
    end

    st.trigger_func[key] = 2   -- ChaseConst.FUNC_STATE_RECEIVED
    st.func[key] = 0

    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)

    CH.pushState(r, acc)
    r:reply(c2sId, {ret = OK(), awards = awards})
end

-- -----------------------------------------------------------------------------
-- Registrasi Router
-- -----------------------------------------------------------------------------
function CH.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_GetChaseResReward",  onGetChaseResReward)
    reg("ID_C2S_BuyChasePrivilege",  onBuyChasePrivilege)
    reg("ID_C2S_GetChaseFuncReward", onGetChaseFuncReward)
end

return ChaseHandler
