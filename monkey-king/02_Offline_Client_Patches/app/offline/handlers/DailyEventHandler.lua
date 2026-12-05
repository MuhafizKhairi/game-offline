-- =============================================================================
-- DailyEventHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_7.5 / Plan 21C : Handler dasar fitur Batch 7 yang masih "Belum"
--
--   Makan / Stamina (act_dinner)  : C2S_GetActDinner / ActDinner / ActReDinner
--       Jam makan dibuka 00:00-23:59 (act_dinner.set) -> tiap jamuan bisa dimakan `limit` kali,
--       tiap makan +vit_reward Stamina (RES_VIT). Jamuan kemarin yang terlewat -> ActReDinner.
--   Homestay (HomeData)           : C2S_GetHomeInfo / Home_ReceieveAward (hadiah harian) /
--       HomeSignin_AwardGet (home_sign)
--   World Boss (boss_info)        : C2S_EnterWorldBoss / AttackWorldBoss (battle report asli)
--   Country Boss (guild_boss_info): C2S_EnterCountryBoss / AttackCountryBoss
--   Kuis Guild (answer)           : C2S_EnterGuildAnswer / AnswerGuildQuestion
--   Balap Lari (play_horse_*)     : C2S_PlayHorseInfo / PlayHorseBet / PlayHorseResult
-- Semua event buka 24 jam (sejalan GiftCodeAndQoLHandler.applyAllDayWindows).
-- Data akun: acc.modules.daily_event = {dinner, home, wboss, cboss, answer, horse}
-- =============================================================================

local M = {}

local Inv = require("app.offline.OfflineInventory")

M.WBOSS_DAILY = 5                -- serangan World Boss per hari
M.CBOSS_DAILY = 5
M.WBOSS_GOLD_PER_POINT = 20
M.ANSWER_COUNT = 10
M.ANSWER_RIGHT = {{type = 5, value = 3, size = 3000}}
M.ANSWER_WRONG = {{type = 5, value = 3, size = 800}}
M.HOME_DAILY = {{type = 5, value = 3, size = 20000}, {type = 5, value = 1, size = 50}}
M.HORSE_HEROES = 5
M.DINNER_ALLDAY_START = "00|00|00"
M.DINNER_ALLDAY_END = "23|59|59"

local function log(fmt, ...)
    print("[DailyEvent] " .. string.format(fmt, ...))
end

local function RET()
    return MessageErrorConst
end

local function cfgModule(name)
    local ok, m = pcall(require, "app.config." .. name)
    return ok and m or nil
end

local function cfgGet(mod, ...)
    if not mod then
        return nil
    end
    local ok, v = pcall(mod.get, ...)
    return ok and v or nil
end

local function field(cfg, key, default)
    if not cfg then
        return default
    end
    local ok, v = pcall(function() return cfg[key] end)
    if ok and v ~= nil then
        return v
    end
    return default
end

local function num(cfg, key)
    return tonumber(field(cfg, key, 0)) or 0
end

local function rows(name)
    local mod = cfgModule(name)
    local list = {}
    if mod then
        for i = 1, mod.length() do
            table.insert(list, mod.indexOf(i))
        end
    end
    return list
end

local function now(acc)
    return G_OfflineDB:getServerTime(acc.server_id)
end

local function serverDay(acc)
    local d = G_OfflineDB:getServerDay(acc.server_id)
    return d > 0 and d or 1
end

local function dayStart(t)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec = 0, 0, 0
    return os.time(d)
end

local function save(acc)
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
end

local function currentAcc(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = RET().RET_ERROR})
    end
    return acc
end

local function grant(r, acc, awards)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    return awards
end

function M.state(acc, key)
    acc.modules = acc.modules or {}
    local s = acc.modules.daily_event
    if type(s) ~= "table" then
        s = {}
        acc.modules.daily_event = s
    end
    s[key] = s[key] or {}
    return s[key]
end

-- reset harian sub-state
local function daily(acc, key)
    local s = M.state(acc, key)
    local d = serverDay(acc)
    if s.day ~= d then
        -- PLAN FIX 14: Sebelum mereset data dinner hari lama, amankan total makan ke counter prestasi
        -- kumulatif (10203) agar nilai prestasi yang sudah dilaporkan tidak pernah turun menjadi 0!
        if key == "dinner" and type(s.data) == "table" then
            local prevSum = 0
            for _, v in pairs(s.data) do
                prevSum = prevSum + (tonumber(v) or 0)
            end
            if prevSum > 0 then
                acc.modules = acc.modules or {}
                local a = acc.modules.achievements
                if type(a) ~= "table" then
                    a = {reward_ids = {}, points = {}, counters = {}}
                    acc.modules.achievements = a
                end
                a.counters = a.counters or {}
                local cur = tonumber(a.counters["10203"]) or 0
                if cur < prevSum then
                    a.counters["10203"] = prevSum
                end
            end
        end
        -- "kemarin": data hari terakhir bila tepat kemarin; bila kemarin tidak dibuka sama
        -- sekali -> kemarin kosong (semua terlewat). Akun baru (belum pernah) -> tanpa kemarin.
        local prev = nil
        if s.day == d - 1 then
            prev = {day = s.day, data = s.data}
        elseif s.day ~= nil then
            prev = {day = d - 1, data = {}}
        end
        for k in pairs(s) do
            s[k] = nil
        end
        s.day, s.data, s.prev = d, {}, prev
    end
    return s
end

-- =============================================================================
-- Makan / Stamina (act_dinner)
-- =============================================================================
function M.applyDinnerAllDay()
    local mod = cfgModule("act_dinner")
    if not mod or not mod.set then
        return 0
    end
    local n = 0
    for _, c in ipairs(rows("act_dinner")) do
        pcall(mod.set, c.id, "start_time", M.DINNER_ALLDAY_START)
        pcall(mod.set, c.id, "end_time", M.DINNER_ALLDAY_END)
        n = n + 1
    end
    return n
end

local function dinnerRows()
    local list = rows("act_dinner")
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function M.buildDinner(acc)
    local s = daily(acc, "dinner")
    local ids, states = {}, {}
    for _, c in ipairs(dinnerRows()) do
        table.insert(ids, c.id)
        table.insert(states, tonumber(s.data[tostring(c.id)]) or 0)
    end
    local list = {{day = s.day, ids = ids, states = states}}
    -- jamuan kemarin yang belum habis -> bisa dimakan ulang (ActReDinner)
    if s.prev and s.prev.day and s.prev.day == s.day - 1 and not s.re_done then
        local pids, pstates = {}, {}
        for _, c in ipairs(dinnerRows()) do
            table.insert(pids, c.id)
            table.insert(pstates, tonumber((s.prev.data or {})[tostring(c.id)]) or 0)
        end
        table.insert(list, 1, {day = s.prev.day, ids = pids, states = pstates})
    end
    return {ret = RET().RET_OK, day = s.day, dinner = list}
end

local function onGetActDinner(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildDinner(acc))
        save(acc)
    end
end

local function onActDinner(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local s = daily(acc, "dinner")
    local pick
    for _, c in ipairs(dinnerRows()) do
        local st = tonumber(s.data[tostring(c.id)]) or 0
        if not pick and st < math.max(num(c, "limit"), 1) then
            pick = c
        end
    end
    if not pick then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local st = (tonumber(s.data[tostring(pick.id)]) or 0) + 1
    s.data[tostring(pick.id)] = st
    local awards = grant(r, acc, {{type = Inv.TYPE_RESOURCE, value = Inv.RES_VIT, size = num(pick, "vit_reward")}})
    M.notifyProgress(r, acc, 10203, 1)
    r:reply(id, {ret = RET().RET_OK, id = pick.id, awards = awards, state = st})
    save(acc)
end

local function onActReDinner(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local s = daily(acc, "dinner")
    local vit, cost, missTotal = 0, 0, 0
    if s.prev and s.prev.day == s.day - 1 and not s.re_done then
        for _, c in ipairs(dinnerRows()) do
            local st = tonumber((s.prev.data or {})[tostring(c.id)]) or 0
            local miss = math.max(math.max(num(c, "limit"), 1) - st, 0)
            missTotal = missTotal + miss
            vit = vit + miss * num(c, "vit_reward")
            cost = cost + (miss > 0 and num(c, "retrieve") or 0)
        end
    end
    if vit <= 0 or Inv.getCurrency(acc, Inv.RES_JADE) < cost then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    s.re_done = true
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_JADE, cost)
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_VIT, size = vit}}
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    if missTotal > 0 then
        M.notifyProgress(r, acc, 10203, missTotal)
    end
    r:reply(id, {ret = RET().RET_OK, awards = awards, state = 1})
    save(acc)
end

-- =============================================================================
-- Homestay / MANOR (HomeData & HomeInviteData) — PLAN FIX 24 (Aktif penuh Lv.14+)
-- =============================================================================
local function homeState(acc)
    local h = M.state(acc, "home")
    local d = serverDay(acc)
    h.sign = h.sign or {}
    h.items = h.items or {}
    h.events = h.events or {}
    h.elixirs = h.elixirs or {}
    h.game_guide = h.game_guide or {}
    h.peaches = h.peaches or {}
    if h.peaches.day ~= d then
        h.peaches = {day = d, r1 = 0, r2 = 0, r3 = 0, n1 = 0, n2 = 0, best_score = h.peaches.best_score or 0, awards = {}}
    end
    -- Spawn 3 ikan Koi harian (bit 1..3 aktif = siap diklaim; bit 1 spesial)
    if h.sign_reset_day ~= d then
        h.sign_reset_day = d
        h.sign_avail = {["1"] = true, ["2"] = true, ["3"] = true}
        h.sign_special = {["1"] = true}
    end
    h.sign_avail = h.sign_avail or {}
    h.sign_special = h.sign_special or {}
    h.invite = h.invite or {}
    if h.invite.day ~= d then
        h.invite.day = d
        h.invite.mails = h.invite.mails or {}
        h.invite.areas = h.invite.areas or {}
        h.invite.leaves = h.invite.leaves or {}
        h.invite.events = h.invite.events or {}
        -- Seed 1 undangan tamu jenderal harian bila belum ada tamu/surat aktif
        if #h.invite.mails == 0 and #h.invite.areas == 0 then
            local hiMod = cfgModule("home_invite")
            local row = hiMod and cfgGet(hiMod, 1) or nil
            local mailId = 150811
            local areaId = 3
            local heroId = 1508
            local inviteId = 1
            if row then
                inviteId = tonumber(field(row, "id", 1)) or 1
                heroId = tonumber(field(row, "hero", 1508)) or 1508
                areaId = tonumber(field(row, "area", 3)) or 3
                local msgStr = tostring(field(row, "invite_message", "150811") or "150811")
                mailId = tonumber(string.match(msgStr, "^(%d+)")) or 150811
            end
            table.insert(h.invite.mails, {
                invite_id = inviteId,
                mail_id = mailId,
                invite_area = areaId,
                invite_hero = heroId,
                start_time = now(acc),
                stay_time = 86400,
            })
        end
    end
    h.invite.mails = h.invite.mails or {}
    h.invite.areas = h.invite.areas or {}
    h.invite.leaves = h.invite.leaves or {}
    h.invite.events = h.invite.events or {}
    return h
end

local function computeSignMasks(h)
    local mask, specMask = 0, 0
    for k, avail in pairs(h.sign_avail or {}) do
        local bitIdx = math.floor(tonumber(k) or 0)
        if avail and bitIdx >= 1 and bitIdx <= 30 then
            local v = 2 ^ (bitIdx - 1)
            mask = mask + v
            if h.sign_special and h.sign_special[tostring(bitIdx)] then
                specMask = specMask + v
            end
        end
    end
    return math.floor(mask), math.floor(specMask)
end

local function buildHomeItems(h)
    local out = {}
    local ids = {}
    for k in pairs(h.items or {}) do
        local nid = tonumber(k)
        if nid and nid > 0 then
            table.insert(ids, nid)
        end
    end
    table.sort(ids)
    for _, nid in ipairs(ids) do
        local it = h.items[tostring(nid)]
        if type(it) == "table" then
            local entry = {
                id = nid,
                style = tonumber(it.style) or 1,
                start_time = tonumber(it.start_time) or 0,
                show_story = it.show_story == true,
                dress = it.dress or {},
                is_use = it.is_use == true,
            }
            if (tonumber(it.patrol_hero) or 0) > 0 then
                entry.home_patrol = {
                    hero_id = tonumber(it.patrol_hero),
                    expire_time = tonumber(it.patrol_expire) or 0,
                }
            end
            table.insert(out, entry)
        end
    end
    return out
end

local function buildHomeEvents(h)
    local out = {}
    for _, ev in pairs(h.events or {}) do
        if type(ev) == "table" and (tonumber(ev.id) or 0) > 0 then
            table.insert(out, {
                id = tonumber(ev.id),
                refresh_type = tonumber(ev.refresh_type) or 2,
                end_time = tonumber(ev.end_time) or 0,
                state = tonumber(ev.state) or 2,
            })
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

local function buildElixirList(acc)
    local h = homeState(acc)
    local out = {}
    local mod = cfgModule("elixir")
    if mod then
        for i = 1, mod.length() do
            local row = mod.indexOf(i)
            local eid = tonumber(field(row, "id", 0)) or 0
            if eid > 0 then
                table.insert(out, {
                    id = eid,
                    use_num = tonumber(h.elixirs[tostring(eid)]) or 0,
                    limit_num = 99,
                })
            end
        end
    end
    return out
end

local function shallowCopyList(list)
    local out = {}
    for _, v in ipairs(list or {}) do
        table.insert(out, v)
    end
    return out
end

function M.buildHomeInvite(acc)
    local h = homeState(acc)
    return {
        ret = RET().RET_OK,
        invite_mails = shallowCopyList(h.invite.mails),
        invite_areas = shallowCopyList(h.invite.areas),
        leave_mails = shallowCopyList(h.invite.leaves),
        Tag = 0,
        invite_events = shallowCopyList(h.invite.events),
    }
end

function M.buildHome(acc)
    local h = homeState(acc)
    local d = serverDay(acc)
    local mask, specMask = computeSignMasks(h)
    local guides = {}
    for k, v in pairs(h.game_guide or {}) do
        local gid = tonumber(k)
        if v and gid and gid > 0 then
            table.insert(guides, gid)
        end
    end
    table.sort(guides)
    local p = h.peaches or {}
    return {
        ret = RET().RET_OK,
        daily_receieved = (h.daily_day == d) and 1 or 0,
        items = buildHomeItems(h),
        home_events = buildHomeEvents(h),
        stageId = h.stage or 1,
        signinData = mask,
        signinSpecial = specMask,
        peachesReward1 = tonumber(p.r1) or 0,
        peachesReward2 = tonumber(p.r2) or 0,
        peachesReward3 = tonumber(p.r3) or 0,
        peachesNum1 = tonumber(p.n1) or 0,
        peachesNum2 = tonumber(p.n2) or 0,
        peache_awards = p.awards or {},
        game_id = tonumber(h.game_id) or 10000,
        game_guide = guides,
    }
end

local function pushHomeSignNotify(r, h)
    if MessageIDConst.ID_S2C_HomeSigninData_Notify then
        local mask, specMask = computeSignMasks(h)
        r:push(MessageIDConst.ID_S2C_HomeSigninData_Notify, {
            signinData = mask,
            signinSpecial = specMask,
        }, {silent = true})
    end
end

local function onGetHomeInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildHome(acc))
    end
end

-- QA-B10 (PLAN FIX 20): Skip / selesaikan tahap intro Manor (ID_C2S_Home_StageSet 32057 -> 32058)
local function onHomeStageSet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local h = homeState(acc)
    -- HomeConst.MAX_GUIDE_STEP = 6: langsung tuntaskan mode intro agar HUD Manor tampil penuh pasca skip
    -- Wajib kirim non-empty awards agar HomeView:_onEventHomeStepSetSuccess memicu G_Prompt:showAwards -> "guideAward"
    local awards = {}
    if (tonumber(h.stage) or 0) < 6 then
        awards = grant(r, acc, M.HOME_DAILY)
    end
    h.stage = math.max(math.floor(tonumber(h.stage) or 0) + 1, 6)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, awards = awards, stage_id = h.stage})
end

local function onHomeReceieveAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local h = homeState(acc)
    local d = serverDay(acc)
    if h.daily_day == d then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    h.daily_day = d
    local awards = grant(r, acc, M.HOME_DAILY)
    M.notifyProgress(r, acc, 80101, 3)
    M.notifyProgress(r, acc, 80102, 2)
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "home") end
    r:reply(id, {ret = RET().RET_OK, awards = awards})
    r:push(MessageIDConst.ID_S2C_GetHomeInfo, M.buildHome(acc))
    save(acc)
end

local function koiAwardsFor(sid, isSpecial)
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = isSpecial and 30000 or 15000}}
    if isSpecial then
        table.insert(awards, {type = Inv.TYPE_RESOURCE, value = 2, size = 50})
    end
    return awards
end

local function onHomeSigninAwardGet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local sid = math.floor(tonumber(msg.id) or 0)
    local h = homeState(acc)
    local mod = cfgModule("home_sign")
    local cfg = cfgGet(mod, sid)
    local d = serverDay(acc)
    if not cfg or not h.sign_avail[tostring(sid)] then
        r:reply(id, {ret = RET().RET_ERROR, id = sid})
        return
    end
    local isSpecial = h.sign_special[tostring(sid)] == true
    local awards = koiAwardsFor(sid, isSpecial)
    h.sign_avail[tostring(sid)] = nil
    h.sign_special[tostring(sid)] = nil
    h.sign[tostring(sid)] = d
    h.sign_day = d
    grant(r, acc, awards)
    pushHomeSignNotify(r, h)
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "home") end
    r:reply(id, {ret = RET().RET_OK, id = sid, awards = awards, special = isSpecial})
    save(acc)
end

local function onHomeSigninMultiAwardGet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local h = homeState(acc)
    local d = serverDay(acc)
    local allAwards = {}
    local claimedAny = false
    for sid = 1, 16 do
        local key = tostring(sid)
        if h.sign_avail[key] then
            claimedAny = true
            local isSpecial = h.sign_special[key] == true
            for _, a in ipairs(koiAwardsFor(sid, isSpecial)) do
                table.insert(allAwards, a)
            end
            h.sign_avail[key] = nil
            h.sign_special[key] = nil
            h.sign[key] = d
            h.sign_day = d
        end
    end
    if not claimedAny then
        r:reply(id, {ret = RET().RET_ERROR, awards = {}})
        return
    end
    local okIC, IC = pcall(require, "app.offline.handlers.ItemAndCollectionHandler")
    if okIC and IC and IC.merge then
        allAwards = IC.merge(allAwards)
    end
    grant(r, acc, allAwards)
    pushHomeSignNotify(r, h)
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "home") end
    r:reply(id, {ret = RET().RET_OK, awards = allAwards})
    save(acc)
end

local function onHomePeachesGetReward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local h = homeState(acc)
    local p = h.peaches
    local ty1 = math.max(math.floor(tonumber(msg.ty1Num) or 0), 0)
    local ty2 = math.max(math.floor(tonumber(msg.ty2Num) or 0), 0)
    local gainSilver = math.min((ty1 * 500 + ty2 * 1500), 50000)
    local gainDiamond = math.min(ty2 * 10 + math.floor(ty1 / 5) * 5, 100)
    if gainSilver <= 0 then gainSilver = 5000 end
    p.n1 = (tonumber(p.n1) or 0) + ty1
    p.n2 = (tonumber(p.n2) or 0) + ty2
    p.r1 = math.min((tonumber(p.r1) or 0) + gainSilver, 100000)
    p.r2 = math.min((tonumber(p.r2) or 0) + gainDiamond, 300)
    p.r3 = math.min((tonumber(p.r3) or 0) + (ty2 > 0 and 1 or 0), 5)
    local score = math.min(math.max(ty1 * 3 + ty2 * 10, 10), 100)
    local isNewRec = score > (tonumber(p.best_score) or 0)
    if isNewRec then p.best_score = score end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = gainSilver}}
    if gainDiamond > 0 then
        table.insert(awards, {type = Inv.TYPE_RESOURCE, value = 2, size = gainDiamond})
    end
    grant(r, acc, awards)
    p.awards = awards
    save(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        ty1Num = ty1,
        ty2Num = ty2,
        reward1Num = p.r1,
        reward2Num = p.r2,
        reward3Num = p.r3,
        sumPeachesNum1 = p.n1,
        sumPeachesNum2 = p.n2,
        awards = awards,
        score = score,
        isNewRecord = isNewRec,
        beyondPercent = math.min(score, 99),
        peache_awards = awards,
    })
end

local function onHomeEatElixir(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local eid = math.floor(tonumber(msg.id) or 0)
    local cfg = cfgGet(cfgModule("elixir"), eid)
    if not cfg or Inv.getItem(acc, eid) < 1 then
        r:reply(id, {ret = RET().RET_ITEM_NOT_ENOUGH or RET().RET_ERROR, id = eid})
        return
    end
    local h = homeState(acc)
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_ITEM, eid, 1)
    h.elixirs[tostring(eid)] = (tonumber(h.elixirs[tostring(eid)]) or 0) + 1
    Inv.flush(r, op)
    local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okH and HT and HT.syncPower then
        pcall(HT.syncPower, r, acc)
    end
    if MessageIDConst.ID_S2C_GetElixirInfo then
        r:push(MessageIDConst.ID_S2C_GetElixirInfo, {elixirs = buildElixirList(acc)}, {silent = true})
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = eid})
end

local function onHomeEvenGetReward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local evId = math.floor(tonumber(msg.id) or 0)
    local h = homeState(acc)
    local ev = h.events[tostring(evId)]
    if ev then
        ev.state = 3
    end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 15000}}
    grant(r, acc, awards)
    if MessageIDConst.ID_S2C_Home_EventNotify then
        r:push(MessageIDConst.ID_S2C_Home_EventNotify, {
            home_events = {{id = evId, refresh_type = 2, end_time = now(acc), state = 3}},
        }, {silent = true})
    end
    h.events[tostring(evId)] = nil
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = evId, awards = awards})
end

local function onHomeChangeStyle(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local itemId = math.floor(tonumber(msg.item_id) or 0)
    local style = math.floor(tonumber(msg.style) or 1)
    if itemId <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, item_id = itemId, style = style})
        return
    end
    local h = homeState(acc)
    local it = h.items[tostring(itemId)] or {id = itemId, start_time = now(acc)}
    it.style = style
    h.items[tostring(itemId)] = it
    save(acc)
    r:reply(id, {ret = RET().RET_OK, item_id = itemId, style = style})
end

local function onHomeUnlockStore(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local itemId = math.floor(tonumber(msg.item_id) or 0)
    local style = math.floor(tonumber(msg.style) or 0)
    local cfg = cfgGet(cfgModule("home_furniture_group"), itemId)
    if itemId <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, item_id = itemId, style = style})
        return
    end
    local op = Inv.newOp(acc)
    if cfg then
        local ct = tonumber(field(cfg, "consume_type", 0)) or 0
        local cv = tonumber(field(cfg, "consume_value", 0)) or 0
        local cs = tonumber(field(cfg, "consume_size", 0)) or 0
        if ct > 0 and cv > 0 and cs > 0 then
            if Inv.getAmount(acc, ct, cv) < cs then
                r:reply(id, {ret = RET().RET_ITEM_NOT_ENOUGH or RET().RET_ERROR, item_id = itemId, style = style})
                return
            end
            Inv.cost(acc, op, ct, cv, cs)
        end
    end
    local h = homeState(acc)
    local startT = now(acc)
    local finalStyle = (style > 0) and style or 1
    h.items[tostring(itemId)] = {
        id = itemId,
        style = finalStyle,
        start_time = startT,
        show_story = false,
        dress = {},
        is_use = false,
    }
    Inv.flush(r, op)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, item_id = itemId, style = finalStyle, start_time = startT, dress = {}})
end

local function onHomeReplaceDress(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gid = math.floor(tonumber(msg.home_group_id) or 0)
    local h = homeState(acc)
    for k, it in pairs(h.items or {}) do
        if type(it) == "table" then
            it.is_use = (tonumber(k) == gid)
        end
    end
    if gid > 0 then
        h.items[tostring(gid)] = h.items[tostring(gid)] or {id = gid, style = 1, start_time = now(acc)}
        h.items[tostring(gid)].is_use = true
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, home_group_id = gid})
end

local function onHomeStoreShowStory(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local storeId = math.floor(tonumber(msg.home_store_id) or 0)
    local h = homeState(acc)
    if storeId > 0 then
        h.items[tostring(storeId)] = h.items[tostring(storeId)] or {id = storeId, style = 1, start_time = now(acc)}
        h.items[tostring(storeId)].show_story = true
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, home_store_id = storeId})
end

local function onHomeHeroPatrol(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local heroId = math.floor(tonumber(msg.id) or 0)
    local storeId = math.floor(tonumber(msg.store_id) or 0)
    local expire = now(acc) + 3600
    local h = homeState(acc)
    if storeId > 0 then
        h.items[tostring(storeId)] = h.items[tostring(storeId)] or {id = storeId, style = 1, start_time = now(acc)}
        h.items[tostring(storeId)].patrol_hero = heroId
        h.items[tostring(storeId)].patrol_expire = expire
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = heroId, store_id = storeId, expire_time = expire})
end

local function onHomeGameGuide(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local gid = math.floor(tonumber(msg.game_id) or 0)
    local h = homeState(acc)
    if gid > 0 then
        h.game_guide[tostring(gid)] = true
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, game_id = gid})
end

-- =============================================================================
-- Boss (World Boss & Country Boss) -> battle report OfflineBattleBuilder
-- =============================================================================
local function fightMonster(acc, monsterTeam, name)
    local okB, Builder = pcall(require, "app.offline.OfflineBattleBuilder")
    if not okB or not monsterTeam or monsterTeam <= 0 then
        return 0, nil
    end
    local ok, reportId, result = pcall(function()
        local attacker = Builder.makeUserTeam(acc)
        local waves = Builder.makeMonsterWaves(monsterTeam, {name = name})
        return Builder.fightAndStore({attacker = attacker, waves = waves, pk_type = Builder.PK_PVE,
                                      defense_name = name or "", attack_level = acc.role.level or 1})
    end)
    if not ok then
        log("battle boss gagal: %s", tostring(reportId))
        return 0, nil
    end
    return tonumber(reportId) or 0, result
end

-- kerusakan: dari CP tim (boss PvE tidak pernah mati dalam 1 serangan)
local function bossHurt(acc, result)
    local power = tonumber(acc.role and acc.role.power) or 0
    local h = math.floor(math.max(power, 1000) * (0.8 + ((result and result.win) and 0.4 or 0.2)))
    return h
end

local function wbossRow(acc)
    local list = rows("boss_info")
    if #list == 0 then
        return nil
    end
    return list[((serverDay(acc) - 1) % #list) + 1]
end

local function wbossRanks(acc, s)
    local list = {}
    local okE, Engine = pcall(require, "app.offline.OfflineBotEngine")
    local bots = {}
    if okE and Engine.getServerBots then
        local okC, cache = pcall(Engine.getServerBots, acc.server_id)
        if okC and cache and cache.sorted then
            for i = 1, math.min(9, #cache.sorted) do
                local b = cache.sorted[i]
                table.insert(bots, {user_id = b.uid, name = b.name, point = math.floor((b.power or 0) / 1000) * (s.day or 1)})
            end
        end
    end
    table.insert(bots, {user_id = acc.uid, name = acc.role and acc.role.name or "", point = s.point or 0})
    table.sort(bots, function(a, b) return a.point > b.point end)
    local selfRank = 0
    for i, u in ipairs(bots) do
        table.insert(list, {user_id = u.user_id, rank = i, name = u.name or "", point = u.point})
        if u.user_id == acc.uid then
            selfRank = i
        end
    end
    return list, selfRank
end

function M.buildWorldBoss(acc)
    local s = daily(acc, "wboss")
    local row = wbossRow(acc)
    local t0 = dayStart(now(acc))
    local ranks, selfRank = wbossRanks(acc, s)
    return {ret = RET().RET_OK, boss_id = row and row.id or 1, start_time = t0, end_time = t0 + 86399,
            user_point = s.point or 0, challenge_boss_cnt = M.WBOSS_DAILY - (s.attacks or 0), challenge_boss_time = 0,
            challenge_user_cnt = 0, challenge_user_time = 0, bechallenge_cnt = 0, bechallenge_time = 0,
            guild_point = 0, self_user_rank = selfRank, self_guild_rank = 0, user_rank = ranks, guild_rank = {},
            users = {}, self_join_user_num = #ranks, auto = false}
end

local function onEnterWorldBoss(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildWorldBoss(acc))
        save(acc)
    end
end

local function onAttackWorldBoss(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local s = daily(acc, "wboss")
    local row = wbossRow(acc)
    if not row or (s.attacks or 0) >= M.WBOSS_DAILY then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local reportId, result = fightMonster(acc, num(row, "monster_team_id"), field(row, "name", ""))
    local hurt = bossHurt(acc, result)
    local point = math.max(math.floor(hurt / 1000), 1)
    s.attacks = (s.attacks or 0) + 1
    s.point = (s.point or 0) + point
    grant(r, acc, {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = point * M.WBOSS_GOLD_PER_POINT}})
    M.notifyProgress(r, acc, 50201, 1)
    r:reply(id, {ret = RET().RET_OK, battle_report_id = reportId, point = point, hurt = hurt})
    save(acc)
end

function M.buildCountryBoss(acc)
    local s = daily(acc, "cboss")
    s.data = s.data or {}
    local list = {}
    for _, c in ipairs(rows("guild_boss_info")) do
        local maxHp = 50000000 + (c.id or 1) * 5000000
        local hurt = tonumber(s.data[tostring(c.id)]) or 0
        table.insert(list, {boss_id = c.id, max_hp = maxHp, now_hp = math.max(maxHp - hurt, 0)})
    end
    return {ret = RET().RET_OK, challenge_boss_time1 = s.attacks or 0, challenge_boss_time2 = 0,
            challenge_boss_user = 0, country_boss = list}
end

local function onEnterCountryBoss(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildCountryBoss(acc))
    end
end

local function onAttackCountryBoss(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local bossId = tonumber(msg.boss_id) or 0
    local row = cfgGet(cfgModule("guild_boss_info"), bossId)
    local s = daily(acc, "cboss")
    if not row or (s.attacks or 0) >= M.CBOSS_DAILY then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local reportId, result = fightMonster(acc, num(row, "monster_team_id"), field(row, "name", ""))
    local hurt = bossHurt(acc, result)
    s.attacks = (s.attacks or 0) + 1
    s.data[tostring(bossId)] = (tonumber(s.data[tostring(bossId)]) or 0) + hurt
    grant(r, acc, {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = math.max(math.floor(hurt / 50), 100)}})
    M.notifyProgress(r, acc, 50201, 1)
    r:reply(id, {ret = RET().RET_OK, battle_report_id = reportId, hurt = hurt, challenge_boss_time1 = s.attacks,
                 challenge_boss_time2 = 0})
    save(acc)
end

-- =============================================================================
-- Kuis Guild (answer.lua): 10 soal per hari, jawaban benar = answer1 (id 1)
-- =============================================================================
local function answerQuestions(acc)
    local list = rows("answer")
    local out = {}
    if #list == 0 then
        return out
    end
    local base = (serverDay(acc) * 37) % #list
    for i = 1, M.ANSWER_COUNT do
        local q = list[((base + (i - 1) * 7) % #list) + 1]
        local texts = {}
        for k = 1, 4 do
            table.insert(texts, tostring(field(q, "answer" .. k .. "_description", "")))
        end
        table.insert(out, {question_no = i, question_id = q.id, questions = texts,
                           right_answer = num(q, "answer1_id")})
    end
    return out
end

function M.buildAnswer(acc)
    local s = daily(acc, "answer")
    local answers = {}
    for k, v in pairs(s.data) do
        table.insert(answers, {Key = tonumber(k), Value = tonumber(v)})
    end
    table.sort(answers, function(a, b) return a.Key < b.Key end)
    local qs = answerQuestions(acc)
    return {ret = RET().RET_OK, questions = qs, answers = answers, can_answer = #answers < #qs,
            answer_rank = {}, member_point = {}, now_rand_item = {}, start_time = dayStart(now(acc)),
            listPlayer = {}, answer_start_time = dayStart(now(acc))}
end

local function onEnterGuildAnswer(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildAnswer(acc))
        save(acc)
    end
end

local function onAnswerGuildQuestion(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local no, ans = tonumber(msg.question_no) or 0, tonumber(msg.answer_id) or 0
    local s = daily(acc, "answer")
    local q = answerQuestions(acc)[no]
    if not q or s.data[tostring(no)] then
        r:reply(id, {ret = RET().RET_ERROR, question_no = no, answer_id = ans})
        return
    end
    s.data[tostring(no)] = ans
    local right = ans == q.right_answer
    local awards = grant(r, acc, right and M.ANSWER_RIGHT or M.ANSWER_WRONG)
    M.notifyProgress(r, acc, 50207, 1)
    r:reply(id, {ret = RET().RET_OK, question_no = no, answer_id = ans, reward = awards, right_answer = q.right_answer})
    save(acc)
end

-- =============================================================================
-- Balap Lari (play_horse_*): taruhan -> hasil deterministik per hari
-- =============================================================================
local function horseHeroes(acc)
    local list = rows("play_horse_hero")
    local out = {}
    if #list == 0 then
        return out
    end
    local base = serverDay(acc) % #list
    for i = 1, math.min(M.HORSE_HEROES, #list) do
        local h = list[((base + i - 1) % #list) + 1]
        table.insert(out, {hero_id = num(h, "hero_id"), hero_win_rate = 20, hero_bet_rate = 20,
                           hero_odds = 200 + i * 50, road_num = i, is_palyer = 0, power_rank = i})
    end
    return out
end

local function horseWinner(acc, heroes)
    if #heroes == 0 then
        return nil
    end
    return heroes[((serverDay(acc) * 13) % #heroes) + 1]
end

local function horseCost()
    local info = rows("play_horse_info")[1]
    return num(info, "type"), num(info, "value"), num(info, "size")
end

local function userBets(s)
    local list = {}
    for k, v in pairs(s.data) do
        table.insert(list, {hero_id = tonumber(k), bet_num = tonumber(v)})
    end
    table.sort(list, function(a, b) return a.hero_id < b.hero_id end)
    return list
end

function M.buildHorse(acc)
    local s = daily(acc, "horse")
    local t0, t = dayStart(now(acc)), now(acc)
    return {ret = RET().RET_OK, start_time = t0, end_time = t0 + 86399, bet_end = t + 3600, match_start = t + 3600,
            match_end = t + 3660, open_times = 1, bet_info = horseHeroes(acc), histroy = {}, last_match_info = {},
            user_bet = userBets(s)}
end

local function onPlayHorseInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildHorse(acc))
    end
end

local function onPlayHorseBet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local heroId, n = tonumber(msg.hero_id) or 0, math.max(tonumber(msg.num) or 1, 1)
    local s = daily(acc, "horse")
    local valid = false
    for _, h in ipairs(horseHeroes(acc)) do
        if h.hero_id == heroId then
            valid = true
        end
    end
    local ct, cv, cs = horseCost()
    local cost = cs * n
    if not valid or s.settled or (ct > 0 and Inv.getAmount(acc, ct, cv) < cost) then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    if ct > 0 and cost > 0 then
        local op = Inv.newOp(acc)
        Inv.cost(acc, op, ct, cv, cost)
        Inv.flush(r, op)
    end
    s.data[tostring(heroId)] = (tonumber(s.data[tostring(heroId)]) or 0) + n
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS then
        if PS.bumpAimStat then PS.bumpAimStat(acc, "horse_total", 1, false) end
        if PS.sync then pcall(PS.sync, r, acc, "horse") end
    end
    r:reply(id, {ret = RET().RET_OK, user_bet = userBets(s), bet_info = horseHeroes(acc)})
    save(acc)
end

local function onPlayHorseResult(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local s = daily(acc, "horse")
    local heroes = horseHeroes(acc)
    local win = horseWinner(acc, heroes)
    if not win then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local info = {}
    for i, h in ipairs(heroes) do
        local rank = (h.hero_id == win.hero_id) and 1 or (i + 1)
        table.insert(info, {hero_id = h.hero_id, use_time = {60 + rank * 3}, rank = rank})
    end
    if not s.settled then
        s.settled = true
        local bet = tonumber(s.data[tostring(win.hero_id)]) or 0
        local ct, cv, cs = horseCost()
        if bet > 0 and ct > 0 then
            grant(r, acc, {{type = ct, value = cv, size = math.floor(bet * cs * win.hero_odds / 100)}})
            M.notifyProgress(r, acc, 60701, 1)
        end
    end
    r:reply(id, {ret = RET().RET_OK, win_hero = win.hero_id, match_info = info})
    save(acc)
end

-- =============================================================================
-- Misi Harian (daily_task.lua): C2S_GetDailyTaskInfo (30890) / GetDailyTaskAward (30892)
-- & Prestasi (achievement.lua / achievement_tab.lua): C2S_GetAchievementInfo (30950) / Reward (30952)
-- =============================================================================
M.DAILY_ACTIVITY_TYPE = 10301

local function dailyTaskState(acc)
    local s = daily(acc, "daily_task")
    s.values = s.values or {}
    s.claimed = s.claimed or {}
    s.activity = tonumber(s.activity) or 0
    return s
end

local function achState(acc)
    acc.modules = acc.modules or {}
    local a = acc.modules.achievements
    if type(a) ~= "table" then
        a = {reward_ids = {}, points = {}, counters = {}}
        acc.modules.achievements = a
    end
    a.reward_ids = a.reward_ids or {}
    a.points = a.points or {}
    a.counters = a.counters or {}
    return a
end

function M.bumpDaily(acc, cond, delta)
    if not acc or not cond then return end
    local s = dailyTaskState(acc)
    local k = tostring(cond)
    local add = tonumber(delta) or 1
    if add <= 0 then return end
    s.values[k] = (tonumber(s.values[k]) or 0) + add
    local a = achState(acc)
    a.counters[k] = (tonumber(a.counters[k]) or 0) + add
end

function M.bumpAchievement(acc, rtype, delta)
    if not acc or not rtype then return end
    local add = tonumber(delta) or 1
    if add <= 0 then return end
    local a = achState(acc)
    local k = tostring(rtype)
    a.counters[k] = (tonumber(a.counters[k]) or 0) + add
end

local function evalDailyCondition(acc, cond)
    local s = dailyTaskState(acc)
    local d = serverDay(acc)
    local stored = tonumber(s.values[tostring(cond)]) or 0
    if cond == M.DAILY_ACTIVITY_TYPE then
        return tonumber(s.activity) or 0
    end
    local live = 0
    local mods = acc.modules or {}
    if cond == 10202 then -- Absen harian (ActivityAndMiniGameHandler menyimpan di mods.activity.checkin)
        local act = mods.activity or {}
        local ck = act.checkin
        if type(ck) == "table" then
            if tonumber(ck.last_server_day) == d then
                live = 1
            elseif d == 1 and (tonumber(ck.count) or 0) > 0 then
                live = 1
            end
        end
        if live == 0 and (act.checkin_day == d or (d == 1 and (tonumber(act.checkin_count) or 0) > 0)) then
            live = 1
        end
    elseif cond == 10203 then -- Makan semangka hari ini
        local din = mods.daily_event and mods.daily_event.dinner
        if din and din.day == d and type(din.data) == "table" then
            for _, v in pairs(din.data) do live = live + (tonumber(v) or 0) end
        end
    elseif cond == 10204 then -- Kirim stamina teman hari ini
        local fr = mods.friend
        if fr and fr.day == d and type(fr.sent) == "table" then
            for _ in pairs(fr.sent) do live = live + 1 end
        end
    elseif cond == 20204 then -- Stage adventure hari ini
        local diffCfg = cfgModule("story_stage_difficult")
        for sid, st in pairs(mods.stages or {}) do
            if type(st) == "table" and st.day == d and (tonumber(st.count) or 0) > 0 then
                if not (diffCfg and cfgGet(diffCfg, tonumber(sid))) then
                    live = live + (tonumber(st.count) or 0)
                end
            end
        end
    elseif cond == 20303 then -- Elite dungeon hari ini
        local diffCfg = cfgModule("story_stage_difficult")
        for sid, st in pairs(mods.stages or {}) do
            if type(st) == "table" and st.day == d and (tonumber(st.count) or 0) > 0 then
                if diffCfg and cfgGet(diffCfg, tonumber(sid)) then
                    live = live + (tonumber(st.count) or 0)
                end
            end
        end
    elseif cond == 30201 then -- Upgrade level hero (harian; fallback permanen HANYA di Hari 1 bila belum tercatat)
        if d == 1 and stored == 0 then
            local hl = mods.heroes and mods.heroes.list or {}
            for _, h in pairs(hl) do
                if not h.is_main and (tonumber(h.level) or 1) > 1 then live = live + 1 end
            end
        end
    elseif cond == 40103 then -- Enhance equipment (harian; fallback permanen HANYA di Hari 1 bila belum tercatat)
        if d == 1 and stored == 0 then
            local eq = mods.equipments and mods.equipments.list or {}
            for _, e in pairs(eq) do
                if (tonumber(e.level) or 1) > 1 then live = live + 1 end
            end
        end
    elseif cond == 40106 then -- Refine equipment (harian; fallback permanen HANYA di Hari 1 bila belum tercatat)
        if d == 1 and stored == 0 then
            local eq = mods.equipments and mods.equipments.list or {}
            for _, e in pairs(eq) do
                if (tonumber(e.r_level) or 0) > 0 then live = live + 1 end
            end
        end
    elseif cond == 40201 then -- Artifact soul train hari ini
        local as = mods.artifact_soul
        if as and as.train_day == d then live = tonumber(as.train_today) or 0 end
    elseif cond == 50104 then -- Guild donate hari ini
        local g = mods.guild
        if g and g.day == d then
            live = math.max(tonumber(g.donate_count) or 0, ((tonumber(g.donate) or 0) > 0) and 1 or 0)
        end
    elseif cond == 50201 then -- Boss hari ini
        local wb = mods.daily_event and mods.daily_event.wboss
        local cb = mods.daily_event and mods.daily_event.cboss
        if wb and wb.day == d then live = live + (tonumber(wb.attacks) or 0) end
        if cb and cb.day == d then live = live + (tonumber(cb.attacks) or 0) end
    elseif cond == 60101 then -- Fairyland / Tower hari ini
        local cg = mods.collect_god
        if cg and cg.day == d then live = live + (tonumber(cg.today_cnt) or 0) end
        local tw = mods.tower
        if tw and tw.day == d then live = live + (tonumber(tw.today_cnt) or 0) end
    elseif cond == 60201 then -- Daily dungeon hari ini
        local dd = mods.daily_dungeon
        if dd and dd.day == d and type(dd.counts) == "table" then
            for _, v in pairs(dd.counts) do live = live + (tonumber(v) or 0) end
        end
    elseif cond == 60401 then -- Arena hari ini (ArenaAndPvpHandler.bumpDaily -> mods.daily_stats.arena)
        local ds = mods.daily_stats
        if ds and ds.day == d then
            live = math.max(live, tonumber(ds.arena) or 0)
        end
        local ar = mods.arena
        if ar and ar.day == d then
            live = math.max(live, tonumber(ar.today_challenges or ar.used or 0) or 0)
        end
    elseif cond == 60801 then -- Spirit / Artifact call hari ini
        local art = mods.artifact
        if art and art.call_day == d then live = tonumber(art.call_today) or 0 end
    elseif cond == 70201 then -- Gacha hari ini (GachaHandler -> types["1"].daily + types["2"].daily + special.today)
        local gc = mods.gacha
        if gc then
            local sum = 0
            if type(gc.types) == "table" then
                for _, tkey in ipairs({"1", "2"}) do
                    local ts = gc.types[tkey]
                    if type(ts) == "table" and ts.day == d then
                        sum = sum + (tonumber(ts.daily) or 0)
                    end
                end
            end
            if type(gc.special) == "table" and gc.special.day == d then
                sum = sum + (tonumber(gc.special.today) or 0)
            end
            if sum > 0 then
                live = sum
            elseif gc.day == d then
                live = tonumber(gc.today_count) or 0
            elseif d == 1 and (tonumber(gc.total) or 0) > 0 then
                live = tonumber(gc.total) or 0
            end
        end
    elseif cond == 70301 then -- Beli Stamina hari ini
        local ds = mods.daily_stats
        if ds and ds.day == d then
            live = tonumber(ds.buy_stamina) or 0
        end
    elseif cond == 70302 then -- Beli Vigor hari ini
        local ds = mods.daily_stats
        if ds and ds.day == d then
            live = tonumber(ds.buy_vigor) or 0
        end
    elseif cond == 80101 or cond == 80102 then -- Home hari ini
        local hm = mods.daily_event and mods.daily_event.home
        if hm and hm.daily_day == d then live = 3 end
    end
    return math.max(stored, live)
end

local function buildSingleDailyTask(acc, cond)
    local s = dailyTaskState(acc)
    local rewardIds = {}
    for _, row in ipairs(rows("daily_task")) do
        if num(row, "condition") == cond and s.claimed[tostring(row.id)] then
            table.insert(rewardIds, row.id)
        end
    end
    table.sort(rewardIds)
    return {
        type = cond,
        value = evalDailyCondition(acc, cond),
        reward_id = rewardIds,
    }
end

local evalAchievementValue -- forward declaration untuk notifyProgress

-- Kondisi yang merupakan counter kumulatif langsung milik Prestasi (achievement.lua)
local ACH_COUNTER_CONDS = {
    [10101] = true, [10102] = true, [10203] = true, [10302] = true,
    [50201] = true, [50206] = true, [50207] = true, [50221] = true, [50301] = true,
    [60302] = true, [60303] = true, [60304] = true, [60504] = true,
    [60701] = true, [60901] = true, [60904] = true, [61003] = true,
    [61601] = true, [61801] = true,
}

function M.bumpAchCounter(acc, rtype, delta)
    if not acc or not rtype then return end
    local add = math.floor(tonumber(delta) or 1)
    if add <= 0 then return end
    local a = achState(acc)
    local k = tostring(rtype)
    a.counters[k] = (tonumber(a.counters[k]) or 0) + add
end

-- PLAN FIX 19: Catat progres Misi Harian & teruskan ke OfflineProgressSync agar
-- AimGuide, Bantuan Erlang, Event 7 Hari, & Prestasi tersinkron serentak tanpa salah ID!
function M.notifyProgress(r, acc, cond, delta)
    if not acc or not cond then return end
    local add = math.floor(tonumber(delta) or 1)
    if add <= 0 then return end
    M.bumpDaily(acc, cond, add)
    if ACH_COUNTER_CONDS[cond] then
        M.bumpAchCounter(acc, cond, add)
    end
    if r then
        if MessageIDConst and MessageIDConst.ID_S2C_UpdateDailyTaskInfo then
            local task = buildSingleDailyTask(acc, cond)
            pcall(r.push, r, MessageIDConst.ID_S2C_UpdateDailyTaskInfo, {tasks = {task}}, {silent = true})
        end
        local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
        if okPS and PS and PS.sync then
            local domains = (PS.DAILY_COND_DOMAINS and PS.DAILY_COND_DOMAINS[cond]) or {"daily_task"}
            pcall(PS.sync, r, acc, domains)
        end
    end
end

local function dailyTaskRowAwards(row)
    local out = {}
    local at = num(row, "reward_active_type1")
    local av = num(row, "reward_active_value1")
    local as = num(row, "reward_active_size1")
    if at > 0 and as > 0 then
        table.insert(out, {type = at, value = av, size = as})
    end
    for i = 1, 3 do
        local t = num(row, "reward_type" .. i)
        local v = num(row, "reward_value" .. i)
        local sz = num(row, "reward_size" .. i)
        if t > 0 and sz > 0 then
            table.insert(out, {type = t, value = v, size = sz})
        end
    end
    return out
end

function M.buildDailyTasks(acc)
    local s = dailyTaskState(acc)
    local byCond = {}
    local conds = {}
    for _, row in ipairs(rows("daily_task")) do
        local c = num(row, "condition")
        if c > 0 and not byCond[c] then
            byCond[c] = {type = c, value = evalDailyCondition(acc, c), reward_id = {}}
            table.insert(conds, c)
        end
        if c > 0 and s.claimed[tostring(row.id)] then
            table.insert(byCond[c].reward_id, row.id)
        end
    end
    if not byCond[M.DAILY_ACTIVITY_TYPE] then
        byCond[M.DAILY_ACTIVITY_TYPE] = {type = M.DAILY_ACTIVITY_TYPE, value = tonumber(s.activity) or 0, reward_id = {}}
        table.insert(conds, M.DAILY_ACTIVITY_TYPE)
    end
    table.sort(conds)
    local tasks = {}
    for _, c in ipairs(conds) do
        table.sort(byCond[c].reward_id)
        table.insert(tasks, byCond[c])
    end
    return {
        ret = RET().RET_OK,
        level = tonumber(acc.role and acc.role.level) or 1,
        tasks = tasks,
    }
end

local function onGetDailyTaskInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildDailyTasks(acc))
    end
end

local function onGetDailyTaskAward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local s = dailyTaskState(acc)
    local mod = cfgModule("daily_task")
    local reqList = msg.task_list or {}
    local claimedIds, awards = {}, {}
    local totalExp = 0
    local touchedConds = {}

    for _, rawId in ipairs(reqList) do
        local tid = math.floor(tonumber(rawId) or 0)
        local row = cfgGet(mod, tid)
        if row and not s.claimed[tostring(tid)] then
            local cond = num(row, "condition")
            local reqVal = num(row, "require_value")
            local curVal = evalDailyCondition(acc, cond)
            if curVal >= reqVal then
                s.claimed[tostring(tid)] = true
                table.insert(claimedIds, tid)
                touchedConds[cond] = true
                if cond ~= M.DAILY_ACTIVITY_TYPE then
                    local actAdd = num(row, "reward_active")
                    if actAdd > 0 then
                        local prevAct = tonumber(s.activity) or 0
                        s.activity = prevAct + actAdd
                        touchedConds[M.DAILY_ACTIVITY_TYPE] = true
                        if prevAct < 100 and s.activity >= 100 then
                            local a = achState(acc)
                            a.counters["10302"] = (tonumber(a.counters["10302"]) or 0) + 1
                        end
                    end
                    local expAdd = num(row, "reward_exp")
                    if expAdd > 0 then
                        totalExp = totalExp + expAdd
                        table.insert(awards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_EXP, size = expAdd})
                    end
                end
                for _, aw in ipairs(dailyTaskRowAwards(row)) do
                    table.insert(awards, aw)
                end
            end
        end
    end

    if #claimedIds == 0 then
        r:reply(id, {ret = RET().RET_ERROR, ids = {}, awards = {}})
        return
    end

    local op = Inv.newOp(acc)
    for _, aw in ipairs(awards) do
        if not (aw.type == Inv.TYPE_RESOURCE and aw.value == Inv.RES_EXP) then
            Inv.add(acc, op, aw.type, aw.value, aw.size)
        end
    end
    if totalExp > 0 then
        -- PLAN FIX 20 (Bug 3A): Jalankan addRoleExp + syncPower dengan op aktif agar MC level, CP, & Stamina real-time
        local okS, SH = pcall(require, "app.offline.handlers.StageAndDungeonHandler")
        if okS and SH and SH.addRoleExp then
            SH.addRoleExp(acc, totalExp, r)
        end
        local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
        if okH and HT and HT.syncPower then
            pcall(HT.syncPower, r, acc, op)
        end
        if op.changed then
            Inv.flush(r, op)
        end
    else
        Inv.flush(r, op)
    end

    local full = M.buildDailyTasks(acc)
    local updated = {}
    for _, t in ipairs(full.tasks) do
        if touchedConds[t.type] then
            table.insert(updated, t)
        end
    end
    if MessageIDConst.ID_S2C_UpdateDailyTaskInfo and #updated > 0 then
        r:push(MessageIDConst.ID_S2C_UpdateDailyTaskInfo, {tasks = updated})
    end
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS then
        if PS.bumpAimStat then PS.bumpAimStat(acc, "daily_task_claimed", #claimedIds, false) end
        if PS.sync then pcall(PS.sync, r, acc, {"daily_task", "level"}) end
    end
    r:reply(id, {ret = RET().RET_OK, ids = claimedIds, awards = awards})
    save(acc)
end

local function onGameShare(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK})
end

-- Helper internal: kumpulkan daftar hero terpasang di 6 slot formasi
local function formationHeroes(acc)
    local mods = acc.modules or {}
    local f = mods.formation and mods.formation.hero_ids or {}
    local hlist = mods.heroes and mods.heroes.list or {}
    local out = {}
    for _, hid in ipairs(f) do
        if (tonumber(hid) or 0) > 0 then
            local h = hlist[tostring(hid)]
            if h then table.insert(out, h) end
        end
    end
    return out
end

-- Helper internal: kumpulkan equipment terpasang di 6 slot formasi
local function equippedEquipments(acc)
    local mods = acc.modules or {}
    local f = mods.formation and mods.formation.hero_ids or {}
    local eqList = mods.equipments and mods.equipments.list or {}
    local slots = mods.equip_slots or {}
    local out = {}
    for pos = 1, 6 do
        if (tonumber(f[pos]) or 0) > 0 then
            local worn = slots[tostring(pos)] or slots[pos]
            if type(worn) == "table" then
                for s = 1, 4 do
                    local eid = worn[tostring(s)] or worn[s]
                    local e = eid and eqList[tostring(eid)] or nil
                    if e then table.insert(out, e) end
                end
            end
        end
    end
    return out
end

-- Evaluasi nilai prestasi saat ini dari state akun (PLAN FIX 19: audit 100% akurat sesuai achievement.lua)
evalAchievementValue = function(acc, rtype)
    local a = achState(acc)
    local stored = tonumber(a.counters[tostring(rtype)]) or 0
    local role = acc.role or {}
    local mods = acc.modules or {}
    local live = 0

    if rtype == 100101 then
        live = tonumber(role.level) or 1
    elseif rtype == 100102 then
        live = math.max(tonumber(role.power) or 0, tonumber(role.max_power) or 0)
    elseif rtype == 100103 then
        live = tonumber(role.officer_level) or 0
    elseif rtype == 100201 then
        live = #formationHeroes(acc)
    elseif rtype == 10202 then
        local act = mods.activity or {}
        local ck = act.checkin
        local ckCnt = (type(ck) == "table") and (tonumber(ck.count) or 0) or 0
        live = math.max(ckCnt, tonumber(act.checkin_count) or 0, act.checkin_day and 1 or 0)
    elseif rtype == 10203 then
        local din = mods.daily_event and mods.daily_event.dinner
        if din then
            if type(din.data) == "table" then
                for _, v in pairs(din.data) do live = live + (tonumber(v) or 0) end
            end
            if type(din.prev) == "table" and type(din.prev.data) == "table" then
                local prevSum = 0
                for _, v in pairs(din.prev.data) do prevSum = prevSum + (tonumber(v) or 0) end
                live = math.max(live, prevSum)
            end
        end
    elseif rtype == 10205 then
        local fr = mods.friend or {}
        live = tonumber(fr.get_count) or 0
    elseif rtype == 20101 then
        local chs = mods.chapters or {}
        for _, c in pairs(chs) do
            if type(c) == "table" and (tonumber(c.story_point) or 0) > 0 then live = live + 1 end
        end
    elseif rtype == 20202 then
        local diffCfg = cfgModule("story_stage_difficult")
        for sid, st in pairs(mods.stages or {}) do
            if type(st) == "table" and (st.finished == true or (tonumber(st.star) or 0) > 0) then
                if not (diffCfg and cfgGet(diffCfg, tonumber(sid))) then
                    live = live + (tonumber(st.star) or 0)
                end
            end
        end
    elseif rtype == 20301 then
        local diffCfg = cfgModule("story_stage_difficult")
        if diffCfg then
            for sid, st in pairs(mods.stages or {}) do
                if type(st) == "table" and (st.finished == true or (tonumber(st.star) or 0) > 0) and cfgGet(diffCfg, tonumber(sid)) then
                    live = live + (tonumber(st.star) or 0)
                end
            end
        end
    elseif rtype == 20401 then
        local shieCfg = cfgModule("story_stage_shie")
        if shieCfg then
            for sid, st in pairs(mods.stages or {}) do
                if type(st) == "table" and (st.finished == true or (tonumber(st.star) or 0) > 0) and cfgGet(shieCfg, tonumber(sid)) then
                    live = live + (tonumber(st.star) or 0)
                end
            end
        end
    elseif rtype >= 30101 and rtype <= 30107 then
        -- 30101..30103: warna (3=Biru, 4=Ungu, 5=Oranye)
        -- 30104..30107: fraksi (1=Immortal, 3=Nether, 4=Demon, 2=Saint)
        local heroCfg = cfgModule("hero")
        local colorNeed = (rtype == 30101 and 3) or (rtype == 30102 and 4) or (rtype == 30103 and 5) or 0
        local countryNeed = (rtype == 30104 and 1) or (rtype == 30105 and 3) or (rtype == 30106 and 4) or (rtype == 30107 and 2) or 0
        local seen = {}
        local function countHeroBid(bid)
            bid = tonumber(bid) or 0
            if bid <= 0 or seen[bid] then return end
            seen[bid] = true
            local hc = cfgGet(heroCfg, bid)
            if not hc then return end
            if colorNeed > 0 then
                if num(hc, "color") == colorNeed then live = live + 1 end
            elseif countryNeed > 0 then
                if num(hc, "country") == countryNeed then live = live + 1 end
            end
        end
        for _, h in pairs((mods.heroes and mods.heroes.list) or {}) do
            countHeroBid(h.base_id)
        end
        for bid, v in pairs((mods.collection and (mods.collection.hero_photo or mods.collection.hero_photos)) or {}) do
            if v then countHeroBid(bid) end
        end
    elseif rtype == 30203 or rtype == 30302 or rtype == 30804 then
        -- 30203: level min 6 hero formasi; 30302: breakthrough min 6 hero formasi; 30804: ascension min 6 hero formasi
        local team = formationHeroes(acc)
        if #team >= 6 then
            local minVal = nil
            for _, h in ipairs(team) do
                local v
                if rtype == 30203 then
                    v = tonumber(h.level) or 1
                elseif rtype == 30302 then
                    v = tonumber(h.rank_lv) or 0
                else
                    v = tonumber(h.ascension_id) or 0
                end
                minVal = minVal and math.min(minVal, v) or v
            end
            live = minVal or 0
        end
    elseif rtype == 40101 or rtype == 40102 or rtype == 40104 or rtype == 40107 then
        -- 40101: pakai N gear Biru+ (>=3); 40102: pakai N gear Ungu+ (>=4); 40104: max enhance Lv; 40107: max refine Lv
        local worn = equippedEquipments(acc)
        local eqCfg = cfgModule("equipment")
        if rtype == 40101 or rtype == 40102 then
            local colNeed = (rtype == 40101) and 3 or 4
            for _, e in ipairs(worn) do
                local ec = cfgGet(eqCfg, tonumber(e.base_id) or 0)
                if ec and num(ec, "color") >= colNeed then
                    live = live + 1
                end
            end
        else
            local src = (#worn > 0) and worn or ((mods.equipments and mods.equipments.list) or {})
            for _, e in pairs(src) do
                if rtype == 40104 then
                    live = math.max(live, tonumber(e.level) or 1)
                else
                    live = math.max(live, tonumber(e.r_level) or 0)
                end
            end
        end
    elseif rtype == 40203 or rtype == 40204 or rtype == 40206 or rtype == 40207 or rtype == 40208 or rtype == 40209 then
        -- 40203: aktivasi N Spirit Ungu (color >= 4); 40204: Oranye (color >= 5)
        -- 40206/40207/40208: N Spirit inject/star >= 3/5/10; 40209: max inject (star >= 10) + train
        local souls = (mods.artifact_soul and mods.artifact_soul.souls) or {}
        local asCfg = cfgModule("artifact_soul")
        for sid, s in pairs(souls) do
            local aid = tonumber(s.id or sid) or 0
            local sc = cfgGet(asCfg, aid)
            local col = sc and num(sc, "color") or 0
            local star = tonumber(s.star) or 0
            if rtype == 40203 and col >= 4 then
                live = live + 1
            elseif rtype == 40204 and col >= 5 then
                live = live + 1
            elseif rtype == 40206 and star >= 3 then
                live = live + 1
            elseif rtype == 40207 and star >= 5 then
                live = live + 1
            elseif rtype == 40208 and star >= 10 then
                live = live + 1
            elseif rtype == 40209 and star >= 10 and (tonumber(s.cul_val) or 0) > 0 then
                live = live + 1
            end
        end
    elseif rtype == 40301 then
        -- Jumlah instrumen/artefak terpasang di formasi
        local insts = (mods.instruments and mods.instruments.list) or mods.instruments or {}
        for _, ins in pairs(insts) do
            if type(ins) == "table" and ((tonumber(ins.pos) or 0) > 0 or (tonumber(ins.hero_id) or 0) > 0) then
                live = live + 1
            end
        end
    elseif rtype == 40401 then
        -- Jumlah sukma/destiny terpasang
        local gs = (mods.god_souls and mods.god_souls.list) or mods.god_souls or {}
        for _, g in pairs(gs) do
            if type(g) == "table" and ((tonumber(g.pos) or 0) > 0 or (tonumber(g.hero_id) or 0) > 0) then
                live = live + 1
            end
        end
    elseif rtype == 40503 or rtype == 40505 or rtype == 40507 or rtype == 40508 then
        local ksList = (mods.keepsakes and mods.keepsakes.list) or mods.keepsakes or {}
        local ksCfg = cfgModule("keepsake")
        local wornCount, minLv, blueCount = 0, nil, 0
        local suitMap = {}
        for _, k in pairs(ksList) do
            if type(k) == "table" then
                local lv = tonumber(k.level) or 1
                if rtype == 40503 then
                    live = math.max(live, lv)
                end
                local kc = cfgGet(ksCfg, tonumber(k.base_id) or 0)
                local col = kc and num(kc, "color") or 3
                local suitId = kc and num(kc, "suit_id") or 0
                if suitId > 0 then
                    suitMap[suitId] = (suitMap[suitId] or 0) + 1
                end
                if (tonumber(k.pos) or 0) > 0 or (tonumber(k.hero_id) or 0) > 0 then
                    wornCount = wornCount + 1
                    minLv = minLv and math.min(minLv, lv) or lv
                    if col >= 3 then blueCount = blueCount + 1 end
                end
            end
        end
        if rtype == 40505 then
            for _, cnt in pairs(suitMap) do
                if cnt >= 3 then live = live + 1 end
            end
        elseif rtype == 40507 then
            live = (wornCount >= 24 and minLv) or 0
        elseif rtype == 40508 then
            live = blueCount
        end
    elseif rtype == 40704 then
        local souls = (mods.artifact_soul and mods.artifact_soul.souls) or {}
        for _, s in pairs(souls) do
            for _, g in pairs(s.slots or {}) do
                if (tonumber(g) or 0) > 0 then live = live + 1 end
            end
        end
    elseif rtype == 50101 then
        live = ((tonumber(acc.guild_id) or 0) > 0) and 1 or 0
    elseif rtype == 50102 then
        local gid = tonumber(acc.guild_id) or 0
        if gid > 0 then
            local okG, GH = pcall(require, "app.offline.handlers.GuildHandler")
            local g = (okG and GH and GH.getGuild) and GH.getGuild(acc.server_id, gid) or nil
            live = (g and tonumber(g.level)) or 1
        end
    elseif rtype == 60102 then
        -- Tower / 三千幻境: baca tower.max_layer, collect_god.stages, & Engine.RANK.TOWER
        local tw = mods.tower
        if type(tw) == "table" then
            live = math.max(live, tonumber(tw.max_layer) or 0)
        end
        local cg = mods.collect_god and mods.collect_god.stages or {}
        for _, maxSid in pairs(cg) do
            live = math.max(live, tonumber(maxSid) or 0)
        end
        local okE, Engine = pcall(require, "app.offline.OfflineBotEngine")
        if okE and Engine and Engine.getUserProgress then
            local _, tid = Engine.getUserProgress(acc, Engine.RANK.TOWER)
            live = math.max(live, tonumber(tid) or 0)
        end
    elseif rtype == 60201 then
        local dd = mods.daily_dungeon or {}
        live = tonumber(dd.total_clears) or 0
    elseif rtype == 60402 then
        -- Arena rank (calc == 2: semakin kecil semakin baik, jangan pernah tertimpa 0!)
        local ar = mods.arena or {}
        local best = stored
        local function consider(rk)
            rk = tonumber(rk) or 0
            if rk > 0 then
                best = (best > 0) and math.min(best, rk) or rk
            end
        end
        consider(ar.max_rank)
        consider(ar.best_rank)
        consider(ar.rank)
        local okA, AH = pcall(require, "app.offline.handlers.ArenaAndPvpHandler")
        if okA and AH and AH.getRank and acc.server_id and acc.uid then
            local okR, liveRank = pcall(AH.getRank, acc.server_id, acc.uid)
            if okR then consider(liveRank) end
        end
        if best > 0 and best ~= stored then
            a.counters[tostring(rtype)] = best
        end
        return best
    elseif rtype == 60802 then
        local arts = mods.artifact and mods.artifact.stages or {}
        for k, st in pairs(arts) do
            if type(st) == "table" and st.passed then
                live = math.max(live, tonumber(k) or 0)
            end
        end
    elseif rtype == 61701 then
        local gm = mods.gem_maze or {}
        live = math.max(tonumber(gm.max_floor) or 0, tonumber(gm.cur_floor) or 0)
    elseif rtype == 70202 then
        local gc = mods.gacha or {}
        local sum = 0
        for _, s in pairs(gc.types or {}) do sum = sum + (tonumber(s.total) or 0) end
        for _, s in pairs(gc.banner or {}) do sum = sum + (tonumber(s.total) or 0) end
        live = math.max(sum, tonumber(gc.total) or 0)
    elseif rtype == 80202 or rtype == 80203 or rtype == 80204 then
        for _, h in pairs((mods.heroes and mods.heroes.list) or {}) do
            local flv = tonumber(h.favor_lv) or 0
            if rtype == 80202 and flv >= 6 then
                live = live + 1
            elseif rtype == 80203 and flv >= 10 then
                live = live + 1
            elseif rtype == 80204 then
                live = math.max(live, flv)
            end
        end
    elseif rtype == 90102 then
        local photos = (mods.collection and (mods.collection.hero_photo or mods.collection.hero_photos)) or {}
        local cnt = 0
        for _, v in pairs(photos) do
            if v then cnt = cnt + 1 end
        end
        live = (cnt >= 60) and 1 or 0
    elseif rtype == 160101 then
        local et = mods.einherjar_tower or {}
        live = math.max(tonumber(et.max_stage) or 0, tonumber(et.cur_stage) or 0)
    elseif rtype >= 120101 and rtype <= 120110 then
        live = tonumber(a.points[tostring(rtype)]) or 0
    end
    local best = math.max(stored, live)
    -- Persistensi monoton: prestasi kumulatif yang sudah pernah dicapai tidak boleh turun saat ganti hari!
    if best > stored and not (rtype >= 120101 and rtype <= 120110) then
        a.counters[tostring(rtype)] = best
    end
    return best
end
M.evalAchievementValue = evalAchievementValue

-- PLAN FIX 19: Push batch ID_S2C_UpdateAchievementInfo hanya untuk tipe yang nilainya berubah
function M.syncAchievementTypes(r, acc, rtypes, cache)
    if not r or not acc or type(rtypes) ~= "table" then return end
    if not MessageIDConst or not MessageIDConst.ID_S2C_UpdateAchievementInfo then return end
    local changed = {}
    for _, rt in ipairs(rtypes) do
        local v = math.max(math.floor(tonumber(evalAchievementValue(acc, rt)) or 0), 0)
        local prev = cache and cache[rt] or nil
        if v > 0 and prev ~= v then
            if cache then cache[rt] = v end
            table.insert(changed, {type = rt, value = v})
        end
    end
    if #changed > 0 then
        pcall(r.push, r, MessageIDConst.ID_S2C_UpdateAchievementInfo, {achs = changed}, {silent = true})
    end
end

function M.buildAchievements(acc)
    local a = achState(acc)
    local seenTypes = {}
    local typeList = {}
    local function addType(t)
        if t > 0 and not seenTypes[t] then
            seenTypes[t] = true
            table.insert(typeList, t)
        end
    end
    for _, row in ipairs(rows("achievement")) do
        addType(num(row, "require_type"))
    end
    for _, row in ipairs(rows("achievement_tab")) do
        addType(num(row, "require_type"))
    end
    table.sort(typeList)
    local achs = {}
    for _, rt in ipairs(typeList) do
        local v = evalAchievementValue(acc, rt)
        if v > 0 then
            table.insert(achs, {type = rt, value = v})
        end
    end
    local rewardIds = {}
    for k, v in pairs(a.reward_ids) do
        if v then
            table.insert(rewardIds, tonumber(k))
        end
    end
    table.sort(rewardIds)
    return {
        ret = RET().RET_OK,
        achs = achs,
        reward_ids = rewardIds,
    }
end

local function onGetAchievementInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, M.buildAchievements(acc))
    end
end

local function onGetAchievementReward(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local achId = math.floor(tonumber(msg.id) or 0)
    local a = achState(acc)
    local isTab = false
    local row = cfgGet(cfgModule("achievement"), achId)
    if not row then
        row = cfgGet(cfgModule("achievement_tab"), achId)
        isTab = row ~= nil
    end
    if not row or a.reward_ids[tostring(achId)] then
        r:reply(id, {ret = RET().RET_ERROR, id = achId, awards = {}})
        return
    end
    local rtype = num(row, "require_type")
    local reqVal = num(row, "require_value")
    local calc = isTab and 1 or num(row, "calculation")
    local curVal = evalAchievementValue(acc, rtype)
    local reached = (calc == 2) and (curVal > 0 and curVal <= reqVal) or (curVal >= reqVal)
    if not reached then
        r:reply(id, {ret = RET().RET_ERROR, id = achId, awards = {}})
        return
    end
    a.reward_ids[tostring(achId)] = true
    local updatedAchs = {{type = rtype, value = curVal}}
    if not isTab then
        local ptType = num(row, "point_type")
        local pt = num(row, "point")
        if ptType > 0 and pt > 0 then
            local newPt = (tonumber(a.points[tostring(ptType)]) or 0) + pt
            a.points[tostring(ptType)] = newPt
            table.insert(updatedAchs, {type = ptType, value = newPt})
        end
    end
    local awards = {}
    for i = 1, 2 do
        local t = num(row, "reward_type" .. i)
        local v = num(row, "reward_value" .. i)
        local sz = num(row, "reward_size" .. i)
        if t > 0 and sz > 0 then
            table.insert(awards, {type = t, value = v, size = sz})
        end
    end
    if #awards > 0 then
        grant(r, acc, awards)
    end
    if MessageIDConst.ID_S2C_UpdateAchievementInfo then
        r:push(MessageIDConst.ID_S2C_UpdateAchievementInfo, {achs = updatedAchs})
    end
    r:reply(id, {ret = RET().RET_OK, id = achId, awards = awards})
    save(acc)
end

local function onEnterCrossBoss(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local s = daily(acc, "cross_boss")
    local row = wbossRow(acc)
    local t0 = dayStart(now(acc))
    r:reply(id, {
        ret = RET().RET_OK,
        boss_id = row and row.id or 1,
        start_time = t0,
        end_time = t0 + 86399,
        user_point = tonumber(s.point) or 0,
        server_point = tonumber(s.point) or 0,
        guild_point = tonumber(s.point) or 0,
        self_join_user_num = 1,
        challenge_boss_cnt = math.max(M.WBOSS_DAILY - (tonumber(s.attacks) or 0), 0),
        challenge_boss_time = 0,
        challenge_user_cnt = 0,
        challenge_user_time = 0,
        be_challenge_cnt = 0,
        be_challenge_time = 0,
        self_server_rank = 1,
        self_guild_rank = 1,
        break_hit = {},
        users = {},
        server_rank = {},
        guild_rank = {},
        auto = false,
    })
end

local function onAttackCrossBoss(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local s = daily(acc, "cross_boss")
    local row = wbossRow(acc)
    if not row or (tonumber(s.attacks) or 0) >= M.WBOSS_DAILY then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    local reportId, result = fightMonster(acc, num(row, "monster_team_id"), field(row, "name", ""))
    local hurt = bossHurt(acc, result)
    local point = math.max(math.floor(hurt / 1000), 1)
    s.attacks = (tonumber(s.attacks) or 0) + 1
    s.point = (tonumber(s.point) or 0) + point
    grant(r, acc, {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = point * M.WBOSS_GOLD_PER_POINT}})
    r:reply(id, {ret = RET().RET_OK, battle_report_id = reportId, point = point, hurt = hurt, break_hit = {}})
    save(acc)
end

-- PLAN FIX 18 / 24: Homestay Invite lengkap (5 C2S: GetHomeInviteInfo, DealHomeInvite, DealHomeDemand, DealHomeLeave, KickHomeAreaHero)
local function onGetHomeInviteInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    -- Pastikan HomeData._map selalu terinisialisasi sebelum HomeView masuk
    if MessageIDConst.ID_S2C_GetHomeInfo then
        r:push(MessageIDConst.ID_S2C_GetHomeInfo, M.buildHome(acc), {silent = true})
    end
    r:reply(id, M.buildHomeInvite(acc))
end

local function onDealHomeInvite(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local dealArea = math.floor(tonumber(msg.deal_area) or 1)
    local dealType = math.floor(tonumber(msg.deal_type) or 1)
    local h = homeState(acc)
    local picked = nil
    for i = #h.invite.mails, 1, -1 do
        if tonumber(h.invite.mails[i].invite_area) == dealArea then
            picked = table.remove(h.invite.mails, i)
            break
        end
    end
    if dealType == 1 and picked then
        table.insert(h.invite.areas, {
            invite_id = picked.invite_id,
            invite_area = picked.invite_area,
            invite_hero = picked.invite_hero,
            start_time = now(acc),
            stay_time = picked.stay_time or 86400,
        })
        -- Tambahkan 1 event permintaan tamu dari home_invite.demand_event
        local hiRow = cfgGet(cfgModule("home_invite"), picked.invite_id)
        local evId = 1
        if hiRow then
            local evStr = tostring(field(hiRow, "demand_event", "1") or "1")
            evId = tonumber(string.match(evStr, "^(%d+)")) or 1
        end
        table.insert(h.invite.events, {
            event_id = evId,
            invite_area = picked.invite_area,
            invite_hero = picked.invite_hero,
        })
    end
    save(acc)
    if MessageIDConst.ID_S2C_GetHomeInviteInfo then
        r:push(MessageIDConst.ID_S2C_GetHomeInviteInfo, M.buildHomeInvite(acc), {silent = true})
    end
    r:reply(id, {
        ret = RET().RET_OK,
        deal_area = dealArea,
        deal_type = dealType,
    })
end

local function onDealHomeDemand(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local dealArea = math.floor(tonumber(msg.deal_area) or 1)
    local dealType = math.floor(tonumber(msg.deal_type) or 1)
    local h = homeState(acc)
    local ev = nil
    for i = #h.invite.events, 1, -1 do
        if tonumber(h.invite.events[i].invite_area) == dealArea then
            ev = table.remove(h.invite.events, i)
            break
        end
    end
    if dealType == 1 then
        local awards = {}
        local dCfg = ev and cfgGet(cfgModule("home_demand"), ev.event_id) or nil
        if dCfg then
            local rt = tonumber(field(dCfg, "reward_type", 0)) or 0
            local rv = tonumber(field(dCfg, "reward_value", 0)) or 0
            local rs = tonumber(field(dCfg, "reward_size", 0)) or 0
            if rt > 0 and rv > 0 and rs > 0 then
                table.insert(awards, {type = rt, value = rv, size = rs})
            end
        end
        if #awards == 0 then
            awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000}}
        end
        grant(r, acc, awards)
    end
    save(acc)
    if MessageIDConst.ID_S2C_GetHomeInviteInfo then
        r:push(MessageIDConst.ID_S2C_GetHomeInviteInfo, M.buildHomeInvite(acc), {silent = true})
    end
    r:reply(id, {
        ret = RET().RET_OK,
        deal_area = dealArea,
        deal_type = dealType,
    })
end

local function onKickHomeAreaHero(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local dealArea = math.floor(tonumber(msg.deal_area) or 1)
    local h = homeState(acc)
    local kicked = nil
    for i = #h.invite.areas, 1, -1 do
        if tonumber(h.invite.areas[i].invite_area) == dealArea then
            kicked = table.remove(h.invite.areas, i)
            break
        end
    end
    for i = #h.invite.events, 1, -1 do
        if tonumber(h.invite.events[i].invite_area) == dealArea then
            table.remove(h.invite.events, i)
        end
    end
    local inviteId = kicked and tonumber(kicked.invite_id) or 0
    if kicked then
        table.insert(h.invite.leaves, {
            invite_id = inviteId,
            stay_time = math.max(now(acc) - (tonumber(kicked.start_time) or now(acc)), 60),
            leave_time = now(acc),
            awards = {{
                is_demand = false,
                awards = {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000},
            }},
        })
    end
    save(acc)
    if MessageIDConst.ID_S2C_GetHomeInviteInfo then
        r:push(MessageIDConst.ID_S2C_GetHomeInviteInfo, M.buildHomeInvite(acc), {silent = true})
    end
    r:reply(id, {
        ret = RET().RET_OK,
        invite_id = inviteId,
        deal_area = dealArea,
    })
end

local function onDealHomeLeave(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local inviteId = math.floor(tonumber(msg.invite_id) or 0)
    local h = homeState(acc)
    local awards = {}
    for i = #h.invite.leaves, 1, -1 do
        if inviteId == 0 or tonumber(h.invite.leaves[i].invite_id) == inviteId then
            local lm = table.remove(h.invite.leaves, i)
            for _, da in ipairs(lm.awards or {}) do
                if type(da.awards) == "table" then
                    table.insert(awards, da.awards)
                end
            end
            break
        end
    end
    if #awards == 0 then
        awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000}}
    end
    grant(r, acc, awards)
    save(acc)
    if MessageIDConst.ID_S2C_GetHomeInviteInfo then
        r:push(MessageIDConst.ID_S2C_GetHomeInviteInfo, M.buildHomeInvite(acc), {silent = true})
    end
    r:reply(id, {
        ret = RET().RET_OK,
        invite_id = inviteId,
        awards = awards,
    })
end

function M.pushInitialData(r, acc)
    if MessageIDConst.ID_S2C_GetActDinner then
        r:push(MessageIDConst.ID_S2C_GetActDinner, M.buildDinner(acc), {silent = true})
    end
    -- QA-B07 / PLAN FIX 24: Push S2C_GetHomeInfo, S2C_GetHomeInviteInfo (Lv>=14), & S2C_GetElixirInfo saat Flush
    if MessageIDConst.ID_S2C_GetHomeInfo then
        r:push(MessageIDConst.ID_S2C_GetHomeInfo, M.buildHome(acc), {silent = true})
    end
    if (tonumber(acc and acc.role and acc.role.level) or 1) >= 14 then
        if MessageIDConst.ID_S2C_GetHomeInviteInfo then
            r:push(MessageIDConst.ID_S2C_GetHomeInviteInfo, M.buildHomeInvite(acc), {silent = true})
        end
        if MessageIDConst.ID_S2C_GetElixirInfo then
            r:push(MessageIDConst.ID_S2C_GetElixirInfo, {elixirs = buildElixirList(acc)}, {silent = true})
        end
    end
    if MessageIDConst.ID_S2C_GetDailyTaskInfo then
        r:push(MessageIDConst.ID_S2C_GetDailyTaskInfo, M.buildDailyTasks(acc))
    end
    if MessageIDConst.ID_S2C_GetAchievementInfo then
        r:push(MessageIDConst.ID_S2C_GetAchievementInfo, M.buildAchievements(acc))
    end
end

-- =============================================================================
function M.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    pcall(M.applyDinnerAllDay)
    reg("ID_C2S_GetActDinner", onGetActDinner)
    reg("ID_C2S_ActDinner", onActDinner)
    reg("ID_C2S_ActReDinner", onActReDinner)
    reg("ID_C2S_GetHomeInfo", onGetHomeInfo)
    reg("ID_C2S_Home_StageSet", onHomeStageSet)
    reg("ID_C2S_Home_ReceieveAward", onHomeReceieveAward)
    reg("ID_C2S_HomeSignin_AwardGet", onHomeSigninAwardGet)
    reg("ID_C2S_HomeSignin_MultiAwardGet", onHomeSigninMultiAwardGet)
    reg("ID_C2S_HomePeachesGetReward", onHomePeachesGetReward)
    reg("ID_C2S_HomeEatElixir", onHomeEatElixir)
    reg("ID_C2S_Home_EvenGetReward", onHomeEvenGetReward)
    reg("ID_C2S_Home_ChangeStyle", onHomeChangeStyle)
    reg("ID_C2S_Home_UnlockStore", onHomeUnlockStore)
    reg("ID_C2S_Home_ReplaceDress", onHomeReplaceDress)
    reg("ID_C2S_HomeStoreShowStory", onHomeStoreShowStory)
    reg("ID_C2S_Home_HeroPatrol", onHomeHeroPatrol)
    reg("ID_C2S_Home_GameGuide", onHomeGameGuide)
    reg("ID_C2S_EnterWorldBoss", onEnterWorldBoss)
    reg("ID_C2S_AttackWorldBoss", onAttackWorldBoss)
    reg("ID_C2S_EnterCountryBoss", onEnterCountryBoss)
    reg("ID_C2S_AttackCountryBoss", onAttackCountryBoss)
    reg("ID_C2S_EnterGuildAnswer", onEnterGuildAnswer)
    reg("ID_C2S_AnswerGuildQuestion", onAnswerGuildQuestion)
    reg("ID_C2S_PlayHorseInfo", onPlayHorseInfo)
    reg("ID_C2S_PlayHorseBet", onPlayHorseBet)
    reg("ID_C2S_PlayHorseResult", onPlayHorseResult)
    reg("ID_C2S_GetDailyTaskInfo", onGetDailyTaskInfo)
    reg("ID_C2S_GetDailyTaskAward", onGetDailyTaskAward)
    reg("ID_C2S_GameShare", onGameShare)
    reg("ID_C2S_GetAchievementInfo", onGetAchievementInfo)
    reg("ID_C2S_GetAchievementReward", onGetAchievementReward)
    reg("ID_C2S_EnterCrossBoss", onEnterCrossBoss)
    reg("ID_C2S_AttackCrossBoss", onAttackCrossBoss)
    reg("ID_C2S_GetHomeInviteInfo", onGetHomeInviteInfo)
    reg("ID_C2S_DealHomeInvite", onDealHomeInvite)
    reg("ID_C2S_DealHomeDemand", onDealHomeDemand)
    reg("ID_C2S_DealHomeLeave", onDealHomeLeave)
    reg("ID_C2S_KickHomeAreaHero", onKickHomeAreaHero)
end

return M
