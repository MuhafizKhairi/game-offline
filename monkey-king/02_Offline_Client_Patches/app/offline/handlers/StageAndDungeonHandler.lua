-- =============================================================================
-- StageAndDungeonHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_4 / Plan 12 : Main Story, Elite, Tower, Daily Dungeon, Server First Clear,
--                     & hadiah Saldo Voucher Top-Up dari grinding
--
-- Request yang dilayani (StageData / ChapterData / TowerData / DailyDungeonData asli):
--   Story (chapter type 1/2, config story_chapter + story_stage)
--     C2S_GetChapterList, C2S_GetChapterInfo{chapter_id}, C2S_GetStageList{stage_ids}
--     C2S_FirstEnterChapter{ch_id}, C2S_ExecuteStage{stage_id}, C2S_FastExecuteStage{stage_id,count}
--     C2S_FinishChapterBoxRwd{ch_id, box_type 1..4}, C2S_ReceiveStageBox{stage_id}
--   Elite (story_stage_difficult): C2S_ChallengeEliteDungeon{stage_id} -> stage_star bit 1/2/4
--   Tower (tower_dungeon)        : C2S_GetTower, C2S_ExecuteTower{star, layer},
--                                  C2S_FastExecuteTower, C2S_GetTowerBox{layer}
--   Daily Dungeon (daily_dungeon): C2S_EnterDailyDungeonData, C2S_FirstEnterDailyDungeon{id},
--                                  C2S_ExecuteDailyDungeon{id, op_type 1 tantang / 2 sweep}
--
-- Battle: OfflineBattleBuilder.fightAndStore (tim formasi User vs monster_team) ->
--   battle_report id -> client memanggil C2S_GetNormalBattleReport sendiri.
--
-- Aturan Server First Clear (rekor di serverData.server_records lewat OfflineDB):
--   * "chapter_<id>" saat stage terakhir chapter story pertama kali ditamatkan User,
--     "tower_<layerId>" tiap kelipatan 5 lantai. Bot TIDAK PERNAH tercatat
--     (OfflineDB:setServerRecord menolak UID bot).
--   * Pemegang rekor: S2C_NewFirstKill (nama di stage) + RollNotice paomadeng 2010.
--   * Semua Akun User di server tsb boleh klaim hadiah First Clear sekali per rekor
--     (otomatis saat login / setelah battle, dicatat di acc.modules.first_clear_claimed).
-- Voucher Top-Up ($1-$5): first clear pribadi stage terakhir (boss) chapter story, dan
--   setiap kelipatan 5 lantai Tower baru -> OfflineDB:addVoucher + tip di layar.
-- Leaderboard: OfflineBotEngine.setUserProgress 10 (story), 26 (elite), 4 (tower).
-- Belum dicakup (Batch berikut): Gem Maze, Pet Stage, Battle Soul Tower, Puppet Theatre.
-- =============================================================================

local StageAndDungeonHandler = {}
local SH = StageAndDungeonHandler

local Builder = require("app.offline.OfflineBattleBuilder")
local Inv = require("app.offline.OfflineInventory")
local Engine = require("app.offline.OfflineBotEngine")

SH.CHAPTER_NORMAL, SH.CHAPTER_BRANCH, SH.CHAPTER_ELITE, SH.CHAPTER_SHIE = 1, 2, 3, 4
SH.TOWER_MILESTONE = 5
SH.FIRST_CLEAR_REWARD = {{type = 5, value = 1, size = 100}, {type = 5, value = 3, size = 20000}}
SH.BOX_GOLD = 5000
SH.BOX_JADE = 20
SH.ELITE_ROUND_LIMIT = 8
SH.ROLL_NOTICE_CHAPTER = 2010

local function log(fmt, ...)
    print("[StageAndDungeonHandler] " .. string.format(fmt, ...))
end

local function safeRequire(name)
    local ok, m = pcall(require, name)
    if ok then
        return m
    end
    return nil
end

local function OK()
    return MessageErrorConst.RET_OK
end

local function ERR()
    return MessageErrorConst.RET_ERROR
end

local function cfg(name)
    return safeRequire("app.config." .. name)
end

local function today(acc)
    return G_OfflineDB:getServerDay(acc.server_id)
end

-- Field teks config (nama) dibaca lewat TextDictionary -> selalu aman (pcall)
local function textField(row, key)
    if not row then
        return ""
    end
    local ok, v = pcall(function() return row[key] end)
    if ok and type(v) == "string" then
        return v
    end
    return ""
end

-- -----------------------------------------------------------------------------
-- Indeks config (dibangun sekali)
-- -----------------------------------------------------------------------------
local _idxCache = nil

local function isNewGuideAcc(acc)
    return acc ~= nil and acc.role ~= nil and (acc.role.is_new_guide == true or (tonumber(acc.role.new_process) or 0) > 0)
end

local function index()
    if _idxCache then
        return _idxCache
    end
    -- dibangun di tabel lokal lalu dipasang di akhir (tidak pernah setengah jadi)
    local _idx = {
        chapters = {}, chaptersNew = {}, chapterOrder = {},
        stagesOf = {}, stagesOfNew = {},
        prev = {}, prevNew = {},
        stageCfg = {}, stageCfgNew = {},
        towerOrder = {}, towerPos = {},
    }
    local chapter = cfg("story_chapter")
    if chapter then
        for i = 1, chapter.length() do
            local c = chapter.indexOf(i)
            _idx.chapters[c.id] = {id = c.id, type = c.type, name = textField(c, "name"), cfg = c}
            table.insert(_idx.chapterOrder, c.id)
        end
    end
    local chapterNew = cfg("story_chapter_new")
    if chapterNew then
        for i = 1, chapterNew.length() do
            local c = chapterNew.indexOf(i)
            _idx.chaptersNew[c.id] = {id = c.id, type = c.type, name = textField(c, "name"), cfg = c}
            if not _idx.chapters[c.id] then
                _idx.chapters[c.id] = _idx.chaptersNew[c.id]
                table.insert(_idx.chapterOrder, c.id)
            end
        end
    end
    local stage = cfg("story_stage")
    if stage then
        for i = 1, stage.length() do
            local s = stage.indexOf(i)
            _idx.stageCfg[s.id] = s
            if s.guide_type == 0 then
                _idx.stagesOf[s.chapter_id] = _idx.stagesOf[s.chapter_id] or {}
                table.insert(_idx.stagesOf[s.chapter_id], s.id)
                if (s.next_id or 0) ~= 0 then
                    _idx.prev[s.next_id] = s.id
                end
            end
        end
    end
    local stageNew = cfg("story_stage_new") or stage
    if stageNew then
        local byChapter = {}
        for i = 1, stageNew.length() do
            local s = stageNew.indexOf(i)
            _idx.stageCfgNew[s.id] = s
            if not _idx.stageCfg[s.id] then
                _idx.stageCfg[s.id] = s
            end
            byChapter[s.chapter_id] = byChapter[s.chapter_id] or {}
            table.insert(byChapter[s.chapter_id], s)
        end
        for chId, list in pairs(byChapter) do
            local hasGuide1 = false
            for _, s in ipairs(list) do
                if (s.guide_type or 0) ~= 0 then
                    hasGuide1 = true
                    break
                end
            end
            _idx.stagesOfNew[chId] = {}
            for _, s in ipairs(list) do
                if (hasGuide1 and (s.guide_type or 0) ~= 0) or (not hasGuide1 and (s.guide_type or 0) == 0) then
                    table.insert(_idx.stagesOfNew[chId], s.id)
                    if (s.next_id or 0) ~= 0 then
                        _idx.prevNew[s.next_id] = s.id
                    end
                end
            end
        end
    end
    local diff = cfg("story_stage_difficult")
    if diff then
        for i = 1, diff.length() do
            local s = diff.indexOf(i)
            _idx.stageCfg[s.id] = s
            _idx.stageCfgNew[s.id] = s
            local chId = s.chapter_id or 0
            _idx.stagesOf[chId] = _idx.stagesOf[chId] or {}
            table.insert(_idx.stagesOf[chId], s.id)
            _idx.stagesOfNew[chId] = _idx.stagesOfNew[chId] or {}
            table.insert(_idx.stagesOfNew[chId], s.id)
            if (s.next_id or 0) ~= 0 then
                _idx.prev[s.next_id] = s.id
                _idx.prevNew[s.next_id] = s.id
            end
        end
    end
    for _, list in pairs(_idx.stagesOf) do
        table.sort(list)
    end
    for _, list in pairs(_idx.stagesOfNew) do
        table.sort(list)
    end
    local tower = cfg("tower_dungeon")
    if tower then
        for i = 1, tower.length() do
            local t = tower.indexOf(i)
            table.insert(_idx.towerOrder, t.id)
            _idx.towerPos[t.id] = i
        end
    end
    _idxCache = _idx
    return _idx
end
SH.index = index

local function stageConfig(stageId, acc)
    local id = tonumber(stageId) or 0
    local idx = index()
    if isNewGuideAcc(acc) then
        return idx.stageCfgNew[id] or idx.stageCfg[id]
    end
    return idx.stageCfg[id] or idx.stageCfgNew[id]
end

local function chapterConfig(chId, acc)
    local id = tonumber(chId) or 0
    local idx = index()
    if isNewGuideAcc(acc) then
        return idx.chaptersNew[id] or idx.chapters[id]
    end
    return idx.chapters[id] or idx.chaptersNew[id]
end

local function stagesOfChapter(acc, chId)
    local idx = index()
    if isNewGuideAcc(acc) then
        return idx.stagesOfNew[chId] or idx.stagesOf[chId] or {}
    end
    return idx.stagesOf[chId] or {}
end

local function chapterOfStage(stageId, acc)
    local s = stageConfig(stageId, acc)
    return s and chapterConfig(s.chapter_id, acc) or nil, s
end

-- -----------------------------------------------------------------------------
-- Data per akun
-- -----------------------------------------------------------------------------
local function modOf(acc, name)
    acc.modules = acc.modules or {}
    if type(acc.modules[name]) ~= "table" then
        acc.modules[name] = {}
    end
    return acc.modules[name]
end

local function stageState(acc, stageId)
    local stages = modOf(acc, "stages")
    local key = tostring(stageId)
    local st = stages[key]
    if not st then
        st = {star = 0, count = 0, day = 0, finished = false, box = false, reset = 0}
        stages[key] = st
    end
    local d = today(acc)
    if st.day ~= d then
        st.day, st.count, st.reset = d, 0, 0
    end
    return st
end

local function chapterState(acc, chId)
    local chapters = modOf(acc, "chapters")
    local key = tostring(chId)
    chapters[key] = chapters[key] or {entered = false, boxes = {}}
    chapters[key].boxes = chapters[key].boxes or {}
    return chapters[key]
end

local function killerOf(acc, stageId)
    local rec = G_OfflineDB:getServerRecord(acc.server_id, "stage_" .. tostring(stageId))
    if not rec then
        return nil
    end
    local holder = G_OfflineDB:getAccountByUid(rec.uid)
    return {id = stageId, user_id = rec.uid, name = holder and holder.name or ""}
end

function SH.buildStage(acc, stageId)
    local st = stageState(acc, stageId)
    local msg = {
        id = stageId,
        star = st.star or 0,
        execute_count = st.count or 0,
        is_finished = st.finished == true,
        reset_count = st.reset or 0,
        receive_box = st.box == true,
    }
    local kill = killerOf(acc, stageId)
    if kill then
        msg.first_kill = kill
    end
    return msg
end

local function chapterSummary(acc, chId)
    local list = stagesOfChapter(acc, chId)
    local stars, passed, hasBox = 0, 0, false
    local stages = acc.modules and acc.modules.stages
    if stages then
        for _, sid in ipairs(list) do
            local st = stages[tostring(sid)]
            if st and st.finished then
                stars = stars + (st.star or 0)
                passed = passed + 1
                local s = stageConfig(sid, acc)
                if s and (s.box_id or 0) ~= 0 and not st.box then
                    hasBox = true
                end
            end
        end
    end
    return stars, passed, #list, hasBox
end

-- Node cerita utama (ChapterUnitData.pointIndex): dipulihkan dari save atau
-- diinfer dari stage yang sudah tamat (supaya akun lama yang sudah tamat
-- stage 100101..100104 tidak terulang ke Chapter 1 saat relogin).
local function storyPointOf(acc, chId)
    local ch = chapterConfig(chId, acc)
    local maxPt = 0
    if ch and ch.cfg then
        if isNewGuideAcc(acc) then
            local okP, pNew = pcall(function() return ch.cfg.chapter_point_new end)
            maxPt = (okP and (tonumber(pNew) or 0) > 0) and tonumber(pNew) or (ch.cfg.chapter_point or 0)
        else
            maxPt = ch.cfg.chapter_point or 0
        end
    end
    if maxPt <= 0 then
        return 0
    end
    local rawCs = acc.modules and acc.modules.chapters and acc.modules.chapters[tostring(chId)]
    local pt = rawCs and tonumber(rawCs.story_point) or 0
    local _, passed, total = chapterSummary(acc, chId)
    if total > 0 and passed >= total and pt < maxPt then
        pt = maxPt
        chapterState(acc, chId).story_point = pt
    elseif passed > 0 then
        local stages = acc.modules and acc.modules.stages or {}
        for _, sid in ipairs(stagesOfChapter(acc, chId)) do
            local st = stages[tostring(sid)]
            if st and st.finished then
                local s = stageConfig(sid, acc)
                local op = s and tonumber(s.owner_point) or 0
                if op > pt then
                    pt = op
                end
            end
        end
        if pt > 0 then
            chapterState(acc, chId).story_point = pt
        end
    end
    return pt
end

local function buildStoryPoints(acc)
    local storyPoints = {}
    for _, chId in ipairs(index().chapterOrder) do
        local pt = storyPointOf(acc, chId)
        if pt > 0 then
            table.insert(storyPoints, {Key = chId, Value = pt})
        end
    end
    return storyPoints
end

local function hasAnyBranchStageFinished(acc)
    local stages = acc and acc.modules and acc.modules.stages
    if type(stages) ~= "table" then
        return false
    end
    for key, st in pairs(stages) do
        if type(st) == "table" and st.finished == true then
            local sid = tonumber(key)
            if sid then
                local sCfg = stageConfig(sid, acc)
                if sCfg and (tonumber(sCfg.chapter_id) or 0) >= 20000 then
                    return true
                end
            end
        end
    end
    return false
end

-- PLAN FIX 10: Pastikan Chapter 1 (id = 1) benar-benar selesai (stages + story_point)
-- agar client ChapterData:_s2cGetStoryPoint tidak meng-clamp pointIndex turun dan
-- seluruh Bab 2..28 di Peta Dunia (WorldChapterView) terbuka otomatis.
function SH.ensureMainChapter1Complete(acc, force)
    if not acc or not acc.role then
        return false
    end
    local role = acc.role
    local isNew = isNewGuideAcc(acc)
    local camp = tonumber(role.camp) or 0
    local skipGuide = tonumber(role.skip_guide) or 0
    local guideId = tonumber(role.guide_id) or 0
    local ch1 = chapterConfig(1, acc)
    local maxPt = 13
    if ch1 and ch1.cfg then
        if isNew then
            local okP, pNew = pcall(function() return ch1.cfg.chapter_point_new end)
            maxPt = (okP and (tonumber(pNew) or 0) > 0) and tonumber(pNew) or (tonumber(ch1.cfg.chapter_point) or 6)
        else
            maxPt = tonumber(ch1.cfg.chapter_point) or 13
        end
    elseif isNew then
        maxPt = 6
    end
    local rawCs = acc.modules and acc.modules.chapters and acc.modules.chapters["1"]
    local curPt = rawCs and (tonumber(rawCs.story_point) or 0) or 0

    local shouldComplete = (force == true)
        or (G_OfflineDB and G_OfflineDB.isDevServer and G_OfflineDB:isDevServer(acc.server_id) == true)
        or (guideId >= 20000)
        or (isNew and (skipGuide > 0 or (camp >= 1 and camp <= 4)))
        or (curPt >= maxPt and maxPt > 0)
        or hasAnyBranchStageFinished(acc)
    if not shouldComplete then
        return false
    end

    local changed = false
    local list = stagesOfChapter(acc, 1)
    for _, sid in ipairs(list) do
        local st = stageState(acc, sid)
        if st.finished ~= true then
            st.finished = true
            changed = true
        end
        if (tonumber(st.star) or 0) < 3 then
            st.star = 3
            changed = true
        end
        if (tonumber(st.count) or 0) < 1 then
            st.count = 1
            changed = true
        end
    end
    local cs = chapterState(acc, 1)
    if cs.entered ~= true then
        cs.entered = true
        changed = true
    end
    if (tonumber(cs.story_point) or 0) < maxPt then
        cs.story_point = maxPt
        changed = true
    end
    return changed
end

local chapterListMessage

-- Hadiah peti dari config story_box.lua (fallback ke gold/jade bila drop_id = 0)
local function boxAwards(dropId, fallbackGold, fallbackJade)
    local awards = {}
    local boxCfg = cfg("story_box")
    local row = (tonumber(dropId) or 0) > 0 and boxCfg and boxCfg.get and boxCfg.get(tonumber(dropId)) or nil
    if row then
        for i = 1, 10 do
            local ty, v, sz = row["type_" .. i], row["value_" .. i], row["size_" .. i]
            if (ty or 0) > 0 and (sz or 0) > 0 then
                table.insert(awards, {type = ty, value = v, size = sz})
            end
        end
    end
    if #awards == 0 then
        if (fallbackGold or 0) > 0 then
            table.insert(awards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = fallbackGold})
        end
        if (fallbackJade or 0) > 0 then
            table.insert(awards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = fallbackJade})
        end
    end
    return awards, (row and tonumber(row.value_exp) or 0)
end

function SH.buildChapter(acc, chId, withStages)
    local rawCs = acc.modules and acc.modules.chapters and acc.modules.chapters[tostring(chId)]
    local boxes = rawCs and rawCs.boxes or {}
    local stars, passed, total, hasBox = chapterSummary(acc, chId)
    local msg = {
        id = chId,
        total_star = stars,
        breward = boxes["1"] and 1 or 0,
        sreward = boxes["2"] and 1 or 0,
        greward = boxes["3"] and 1 or 0,
        preward = boxes["4"] and 1 or 0,
        has_entered = rawCs ~= nil and rawCs.entered == true,
        has_stage_box = hasBox,
        is_pass = total > 0 and passed >= total,
        pass_count = passed,
        stages = {},
    }
    if withStages then
        for _, sid in ipairs(stagesOfChapter(acc, chId)) do
            table.insert(msg.stages, SH.buildStage(acc, sid))
        end
    end
    return msg
end

-- Stage terbuka: stage pertama di urutan, atau stage sebelumnya sudah tamat
local function isStageOpen(acc, stageId)
    local idx = index()
    local prev = isNewGuideAcc(acc) and idx.prevNew[stageId] or idx.prev[stageId]
    if not prev then
        return true
    end
    local stages = modOf(acc, "stages")
    local st = stages[tostring(prev)]
    if st ~= nil and st.finished == true then
        return true
    end
    local altPrev = isNewGuideAcc(acc) and idx.prev[stageId] or idx.prevNew[stageId]
    if altPrev and altPrev ~= prev then
        local altSt = stages[tostring(altPrev)]
        if altSt ~= nil and altSt.finished == true then
            return true
        end
    end
    return false
end

-- -----------------------------------------------------------------------------
-- EXP akun & level up
-- -----------------------------------------------------------------------------
function SH.addRoleExp(acc, exp, r)
    local role = acc.role
    local oldLv = tonumber(role.level) or 1
    role.exp = (role.exp or 0) + math.max(exp or 0, 0)
    local roleCfg = (isNewGuideAcc(acc) and cfg("role_new")) or cfg("role")
    local up = 0
    while roleCfg do
        local nextRow = roleCfg.get((role.level or 1) + 1)
        if not nextRow or role.exp < (nextRow.exp or 0) then
            break
        end
        role.exp = role.exp - (nextRow.exp or 0)
        role.level = (role.level or 1) + 1
        up = up + 1
        -- level up: stamina bonus
        acc.recovers = acc.recovers or {}
        local vit = acc.recovers["4"] or {num = 0, time = 0}
        vit.num = (vit.num or 0) + (nextRow.lvup_power or 0)
        acc.recovers["4"] = vit
    end
    if up > 0 then
        -- PLAN FIX 26 (7F): Invalidate cache bot server agar level bot segera mengikuti < level pemain
        local okEng, Eng = pcall(require, "app.offline.OfflineBotEngine")
        if okEng and Eng and Eng.invalidateServer then
            Eng.invalidateServer(acc.server_id)
        end
        -- hero utama mengikuti level akun
        local mainHeroes = {}
        for _, h in pairs((acc.modules.heroes or {}).list or {}) do
            if h.is_main then
                h.level = role.level
                table.insert(mainHeroes, h)
            end
        end
        if r then
            -- PLAN FIX 20 (Bug 3A): Push S2C_OpObject (update.hero & update.recover) real-time saat naik level
            local lvOp = Inv.newOp(acc)
            for _, mh in ipairs(mainHeroes) do
                Inv.touchHero(acc, lvOp, mh)
            end
            if Inv.touchRecover then
                Inv.touchRecover(acc, lvOp, Inv.RES_VIT)
            else
                lvOp.recover[Inv.RES_VIT] = true
                lvOp.changed = true
            end
            Inv.flush(r, lvOp)

            local okAct, Act = pcall(require, "app.offline.handlers.ActivityAndMiniGameHandler")
            if okAct and Act then
                if Act.pushLevelWelfare then
                    Act.pushLevelWelfare(r, acc, {silent = true})
                end
                if oldLv < 15 and (tonumber(role.level) or 1) >= 15 and MessageIDConst.ID_S2C_GetCustomActivityInfo and Act.buildCustomActivity then
                    r:push(MessageIDConst.ID_S2C_GetCustomActivityInfo, Act.buildCustomActivity(acc), {silent = true})
                end
            end
            -- PLAN FIX 20: Sinkronisasi real-time Benefit Level Prestise di Server Fantasy
            if G_OfflineDB and G_OfflineDB:isFantasyServer(acc.server_id) and MessageIDConst.ID_S2C_FantasyServerGet then
                local okFS, FS = pcall(require, "app.offline.handlers.FantasyServerHandler")
                if okFS and FS and FS.buildServerGet then
                    r:push(MessageIDConst.ID_S2C_FantasyServerGet, FS.buildServerGet(acc), {silent = true})
                end
            end
            -- PLAN FIX 20 & 26: Sinkronisasi real-time AimGuide, Bantuan Erlang, Event 7 Hari, Prestasi, & Leaderboard/OpenRank
            local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
            if okPS and PS and PS.sync then
                pcall(PS.sync, r, acc, {"level", "hero", "power"})
            end
        end
    end
    return up
end

-- -----------------------------------------------------------------------------
-- Hadiah
-- -----------------------------------------------------------------------------
local function rollDrops(row, mult)
    local awards = {}
    for i = 1, 6 do
        local t, v, s, c = row["type_" .. i], row["value_" .. i], row["size_" .. i], row["chance_" .. i]
        if (t or 0) > 0 and (s or 0) > 0 then
            if c == nil or c >= 1000 or math.random(1, 1000) <= c then
                table.insert(awards, {type = t, value = v, size = s * (mult or 1)})
            end
        end
    end
    return awards
end

local function voucherTip(amount, balance)
    if G_Prompt and G_Prompt.showTip then
        pcall(function()
            G_Prompt:showTip(string.format("Saldo Voucher Top-Up +$%d (total $%d)", amount, balance))
        end)
    end
end

local function giveVoucher(acc, seed)
    local amount = 1 + (math.floor(seed or 0) % 5)
    local balance = G_OfflineDB:addVoucher(amount, acc)
    voucherTip(amount, balance)
    log("voucher +$%d uid %d (saldo $%s)", amount, acc.uid, tostring(balance))
    return amount
end

-- Klaim hadiah First Clear server yang belum diambil akun ini
function SH.claimServerFirstRewards(acc, op)
    local data = G_OfflineDB:getServerData(acc.server_id)
    if not data or not data.server_records then
        return 0
    end
    local claimed = modOf(acc, "first_clear_claimed")
    local n = 0
    for key, rec in pairs(data.server_records) do
        local k = tostring(key)
        if (string.find(k, "^chapter_") or string.find(k, "^tower_")) and not claimed[k] and type(rec) == "table" then
            claimed[k] = true
            Inv.addAwards(acc, op, SH.FIRST_CLEAR_REWARD)
            n = n + 1
        end
    end
    return n
end

local function announceFirstClear(r, acc, chapterName)
    local name = (acc.name and acc.name ~= "") and acc.name or ("Slot #" .. tostring(acc.slot))
    name = string.gsub(name, "[|,]", "")
    r:push(MessageIDConst.ID_S2C_RollNotice, {
        msg = string.format("%s|1|%d,%s", name, acc.role.officer_level or 0, tostring(chapterName or "")),
        notice_type = 0,
        notice_id = SH.ROLL_NOTICE_CHAPTER,
        location = {1, 2},
        send_id = acc.uid,
        send_time = G_OfflineDB:getServerTime(acc.server_id),
    }, {silent = true})
end

-- Rekor First Clear server: return true jika akun ini pemegang rekor baru
local function tryServerRecord(r, acc, recordId, label)
    if G_OfflineDB:setServerRecord(acc.server_id, recordId, acc.uid) then
        log("SERVER FIRST CLEAR %s oleh uid %d", recordId, acc.uid)
        announceFirstClear(r, acc, label)
        return true
    end
    return false
end

-- -----------------------------------------------------------------------------
-- Progres leaderboard
-- -----------------------------------------------------------------------------
local function updateStoryProgress(acc, chapterType)
    local total, lastChapter = 0, 0
    for key, st in pairs(modOf(acc, "stages")) do
        if st.finished then
            local ch = chapterOfStage(tonumber(key))
            if ch and ch.type == chapterType then
                total = total + (st.star or 0)
                if ch.id > lastChapter then
                    lastChapter = ch.id
                end
            end
        end
    end
    local rt = (chapterType == SH.CHAPTER_ELITE) and Engine.RANK.ELITE_STAR
        or ((chapterType == SH.CHAPTER_SHIE) and Engine.RANK.SHIE_STAR or Engine.RANK.STORY_STAR)
    Engine.setUserProgress(acc, rt, total, lastChapter)
end

-- -----------------------------------------------------------------------------
-- Battle stage (dipakai Story, Elite, Daily, Tower)
-- -----------------------------------------------------------------------------
local function runBattle(acc, monsterTeamId, opts)
    opts = opts or {}
    local attacker = Builder.makeUserTeam(acc)
    local waves = Builder.makeMonsterWaves(monsterTeamId, {name = opts.name, power_scale = opts.power_scale,
                                                           max_wave = opts.wave})
    return Builder.fightAndStore({
        attacker = attacker,
        waves = waves,
        pk_type = Builder.PK_PVE,
        defense_name = opts.name or "",
        attack_level = acc.role.level or 1,
    })
end

local function syncAfter(r, acc, op)
    -- level akun / hero / CP berubah -> sinkron real-time (Plan 11) + AimGuide (Plan Fix 1.1)
    local HT = require("app.offline.handlers.HeroAndTeamHandler")
    HT.syncPower(r, acc, op)
end

-- Rumus EXP & Silver stage sesuai parameter.lua (pve_exp = 2, pve_money = 3):
--   Chapter 1: 100101 (cost=0 -> 0 EXP), 100102..100104 (cost=5 -> 10 EXP x 3 = 30 EXP -> tepat Level 4)
--   Branch 1-1 & 1-2: cost=5 -> 10 EXP per stage (PopupStageDetail:_refreshExpMoney)
local function stageExpAndMoney(acc, s, isElite)
    if isElite then
        return 0, 0
    end
    local cost = s.cost or 0
    local exp = s.value_exp or 0
    if exp <= 0 and cost > 0 then
        exp = cost * 2
    end
    local money = s.value_money or 0
    if money <= 0 and cost > 0 then
        money = (acc.role.level or 1) * cost * 3
    end
    return exp, money
end

-- PLAN FIX 9: Kurva CP statis untuk Bab Normal yang show_combat == 0 (tidak ikut membesar mengikuti CP pemain!)
local EARLY_CHAPTER_STATIC_CAP = {
    [1] = 1500, [2] = 4000, [3] = 10000, [4] = 18000, [5] = 30000,
    [6] = 45000, [7] = 65000, [8] = 90000, [9] = 120000, [10] = 150000,
    [20101] = 1200, [20102] = 1800,
}

local function stagePowerScale(acc, s, ch, isElite, firstPass, hasFakeReport)
    if firstPass and hasFakeReport then
        return 0.15
    end
    local rawTeam = Builder.makeMonsterTeam(s.monster_team_id or 0, {wave = 1})
    local rawPower = math.max(rawTeam.power or 1, 1)
    local staticCap = nil
    if (s.show_combat or 0) > 0 then
        staticCap = s.show_combat
    elseif not isElite and ((ch and ch.type == SH.CHAPTER_NORMAL) or s.chapter_id == 20101 or s.chapter_id == 20102) then
        staticCap = EARLY_CHAPTER_STATIC_CAP[tonumber(s.chapter_id) or 0]
    end
    local scale = nil
    if staticCap and rawPower > staticCap then
        scale = staticCap / rawPower
    end
    -- Anti-stuck KHUSUS pemain pemula (hanya menurunkan jika CP pemain masih di bawah target bab, TIDAK PERNAH menaikkan!)
    if not isElite and ((ch and ch.type == SH.CHAPTER_NORMAL) or s.chapter_id == 20101 or s.chapter_id == 20102) then
        local userTeam = Builder.makeUserTeam(acc)
        local targetCp = staticCap or rawPower
        if (userTeam.power or 0) < targetCp * 1.2 then
            local capScale = (math.max(userTeam.power or 1, 1) * 0.45) / rawPower
            scale = scale and math.min(scale, capScale) or math.min(1, capScale)
        end
    end
    return scale
end

-- inti ExecuteStage / ChallengeEliteDungeon. return reply table
local function executeStage(r, acc, stageId, isElite)
    local s = stageConfig(stageId, acc)
    local ch = s and chapterConfig(s.chapter_id, acc)
    if not s or not isStageOpen(acc, stageId) then
        return nil
    end
    local st = stageState(acc, stageId)
    if (s.challenge_num or 0) > 0 and st.count >= s.challenge_num then
        return nil
    end
    local cost = s.cost or 0
    if cost > 0 and Inv.getAmount(acc, Inv.TYPE_RESOURCE, Inv.RES_VIT) < cost then
        return nil
    end

    local firstPass = not st.finished
    local hasFakeReport = (not isElite) and type(s.false_report) == "string" and s.false_report ~= ""
    local powerScale = stagePowerScale(acc, s, ch, isElite, firstPass, hasFakeReport)
    local reportId, result = runBattle(acc, s.monster_team_id or 0, {
        name = textField(s, "name"),
        wave = s.wave,
        power_scale = powerScale,
    })
    if firstPass and hasFakeReport and not result.is_win then
        result.is_win = true
        result.star = 3
    end
    local op = Inv.newOp(acc)
    local reply = {
        ret = OK(),
        stage_id = stageId,
        type = s.type or 0,
        battle_report = reportId,
        is_win = result.is_win,
        awards = {},
        first_awards = {},
        chapter_awards = {},
        add_awards = {},
        stage_money = 0,
        stage_exp = 0,
    }
    local starBits = isElite and Builder.eliteStarBits(result, SH.ELITE_ROUND_LIMIT) or result.star
    if result.is_win then
        if cost > 0 then
            Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_VIT, cost)
        end
        st.count = st.count + 1
        st.finished = true
        local starCount = isElite and ((starBits % 2) + math.floor(starBits / 2) % 2 + math.floor(starBits / 4) % 2) or result.star
        st.star = math.max(st.star or 0, starCount)
        if isElite then
            st.star_bits = math.max(st.star_bits or 0, starBits)
        end
        if ch and ch.type == SH.CHAPTER_NORMAL and (s.owner_point or 0) > 0 then
            local cs = chapterState(acc, ch.id)
            cs.story_point = math.max(tonumber(cs.story_point) or 0, s.owner_point)
        end
        local exp, money = stageExpAndMoney(acc, s, isElite)
        reply.stage_money, reply.stage_exp = money, exp
        Inv.add(acc, op, Inv.TYPE_RESOURCE, Inv.RES_GOLD, money)
        SH.addRoleExp(acc, exp, r)
        local drops = rollDrops(s, firstPass and 2 or 1)
        Inv.addAwards(acc, op, drops)
        reply.awards = drops
        Inv.touchHero(acc, op, nil)

        -- PLAN FIX 10: auto-heal Chapter 1 jika akun lama baru menamatkan stage Branch/Elite
        local ch1Fixed = SH.ensureMainChapter1Complete(acc)
        local lastOfChapter = false
        -- stage terakhir chapter -> first clear pribadi (voucher) & rekor server
        if firstPass and ch then
            local list = stagesOfChapter(acc, ch.id)
            if list[#list] == stageId then
                lastOfChapter = true
                giveVoucher(acc, ch.id)
                if not isElite and tryServerRecord(r, acc, "chapter_" .. ch.id, ch.name) then
                    G_OfflineDB:setServerRecord(acc.server_id, "stage_" .. stageId, acc.uid)
                    r:push(MessageIDConst.ID_S2C_NewFirstKill, {stage_id = stageId, user_id = acc.uid, first_kill_name = acc.name or ""})
                end
            end
        end
        SH.claimServerFirstRewards(acc, op)
        updateStoryProgress(acc, ch and ch.type or SH.CHAPTER_NORMAL)
        if ch1Fixed or lastOfChapter then
            r:push(MessageIDConst.ID_S2C_GetChapterList, chapterListMessage(acc), {silent = true})
            if ch1Fixed and MessageIDConst.ID_S2C_GetStoryPoint then
                local storyPoints = buildStoryPoints(acc)
                if #storyPoints > 0 then
                    r:push(MessageIDConst.ID_S2C_GetStoryPoint, {ret = OK(), story_points = storyPoints}, {silent = true})
                end
            end
        end
    end
    reply.stage_star = starBits
    reply.stage = SH.buildStage(acc, stageId)
    syncAfter(r, acc, op)
    if result.is_win then
        local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
        if okDE and DE and DE.notifyProgress then
            pcall(DE.notifyProgress, r, acc, isElite and 20303 or 20204, 1)
        end
        local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
        if okPS and PS and PS.sync then
            pcall(PS.sync, r, acc, {"stage", "level"})
        end
    end
    return reply
end

local function onExecuteStage(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local reply = acc and executeStage(r, acc, tonumber(msg.stage_id) or 0, false)
    if not reply then
        r:reply(id, {ret = ERR(), stage_id = tonumber(msg.stage_id) or 0})
        return
    end
    r:reply(id, reply)
end

local function onChallengeEliteDungeon(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local reply = acc and executeStage(r, acc, tonumber(msg.stage_id) or 0, true)
    if not reply then
        r:reply(id, {ret = ERR(), stage_id = tonumber(msg.stage_id) or 0, stage_star = 0})
        return
    end
    r:reply(id, {
        ret = reply.ret, is_win = reply.is_win, stage_id = reply.stage_id, type = reply.type,
        stage = reply.stage, stage_star = reply.stage_star, battle_report = reply.battle_report,
        awards = reply.awards, chapter_awards = {},
    })
end

-- Sweep: hanya stage 3 bintang, tanpa battle
local function onFastExecuteStage(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local stageId = tonumber(msg.stage_id) or 0
    local s = stageConfig(stageId)
    local st = acc and s and stageState(acc, stageId)
    if not st or not st.finished then
        r:reply(id, {ret = ERR(), stage_id = stageId})
        return
    end
    local count = math.max(math.floor(tonumber(msg.count) or 1), 1)
    if (s.challenge_num or 0) > 0 then
        count = math.min(count, s.challenge_num - st.count)
    end
    local cost = s.cost or 0
    if cost > 0 then
        count = math.min(count, math.floor(Inv.getAmount(acc, Inv.TYPE_RESOURCE, Inv.RES_VIT) / cost))
    end
    if count <= 0 then
        r:reply(id, {ret = ERR(), stage_id = stageId})
        return
    end
    local op = Inv.newOp(acc)
    local rewards = {}
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    for _ = 1, count do
        if cost > 0 then
            Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_VIT, cost)
        end
        st.count = st.count + 1
        local drops = rollDrops(s, 1)
        local exp, money = stageExpAndMoney(acc, s, false)
        Inv.addAwards(acc, op, drops)
        if okPS and PS and PS.bumpSweepItem then
            for _, d in ipairs(drops) do
                if (tonumber(d.type) or 0) == Inv.TYPE_ITEM then
                    PS.bumpSweepItem(acc, d.value, d.size)
                end
            end
        end
        Inv.add(acc, op, Inv.TYPE_RESOURCE, Inv.RES_GOLD, money)
        SH.addRoleExp(acc, exp, r)
        table.insert(rewards, {awards = drops, stage_money = money, stage_exp = exp,
                               stage_star = st.star or 0, add_awards = {}, sup_awards = {}})
    end
    syncAfter(r, acc, op)
    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
    if okDE and DE and DE.notifyProgress then
        local isEl = (cfg("story_stage_difficult") and cfg("story_stage_difficult").get(stageId) ~= nil)
        pcall(DE.notifyProgress, r, acc, isEl and 20303 or 20204, count)
    end
    if okPS and PS and PS.sync then
        pcall(PS.sync, r, acc, {"stage", "level", "sweep"})
    end
    r:reply(id, {ret = OK(), stage_id = stageId, stage = SH.buildStage(acc, stageId), rewards = rewards})
end

chapterListMessage = function(acc)
    local explore = {}
    for k, v in pairs(modOf(acc, "explore_chapters")) do
        local wid = tonumber(k)
        if wid and v == true then
            table.insert(explore, {id = wid, get_reward = true})
        end
    end
    table.sort(explore, function(a, b) return a.id < b.id end)
    local msg = {ret = OK(), chapters = {}, region_chapters = {}, e_chapters = {}, shie_chapters = {},
                 hero_chapters = {}, hero_chapter_ids = {}, chapter_box_ids = {}, first_kill = {},
                 explore_chapters = explore, is_begin = true, is_end = true}
    local totals = {[1] = 0, [2] = 0, [3] = 0, [4] = 0}
    for _, chId in ipairs(index().chapterOrder) do
        local ch = index().chapters[chId]
        local c = SH.buildChapter(acc, chId, false)
        totals[ch.type] = (totals[ch.type] or 0) + c.total_star
        if ch.type == SH.CHAPTER_NORMAL then
            table.insert(msg.chapters, c)
        elseif ch.type == SH.CHAPTER_BRANCH then
            table.insert(msg.region_chapters, c)
        elseif ch.type == SH.CHAPTER_ELITE then
            table.insert(msg.e_chapters, c)
        elseif ch.type == SH.CHAPTER_SHIE then
            table.insert(msg.shie_chapters, c)
        end
    end
    msg.total_star = totals[1]
    msg.total_e_star = totals[2]
    msg.total_elite_star = totals[3]
    msg.total_shie_star = totals[4]
    -- bintang elite per stage (bit) untuk EliteDungeon.star_records tidak dikirim:
    -- client membaca Stage.star dari GetStageList.
    return msg
end

local function allKnownStages(acc)
    local list = {}
    for key in pairs(modOf(acc, "stages")) do
        local sid = tonumber(key)
        if sid and stageConfig(sid) then
            table.insert(list, SH.buildStage(acc, sid))
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

local function onGetChapterList(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    if SH.ensureMainChapter1Complete(acc) then
        G_OfflineDB:markServerDirty(acc.server_id)
    end
    r:reply(id, chapterListMessage(acc))
end

local function onGetChapterInfo(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local chId = tonumber(msg.chapter_id) or 0
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local c = SH.buildChapter(acc, chId, true)
    local kills = {}
    for _, s in ipairs(c.stages) do
        if s.first_kill then
            table.insert(kills, s.first_kill)
        end
    end
    r:reply(id, {ret = OK(), stages = c.stages, first_kill = kills})
end

local function onGetStageList(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local list = {}
    for _, sid in ipairs(msg.stage_ids or {}) do
        if stageConfig(sid) then
            table.insert(list, SH.buildStage(acc, tonumber(sid)))
        end
    end
    r:reply(id, {ret = OK(), stages = list})
end

local function onFirstEnterChapter(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local chId = tonumber(msg.ch_id) or 0
    if not acc then
        r:reply(id, {ret = ERR(), ch_id = chId})
        return
    end
    chapterState(acc, chId).entered = true
    G_OfflineDB:markServerDirty(acc.server_id)
    local kills = {}
    for _, sid in ipairs(index().stagesOf[chId] or {}) do
        local k = killerOf(acc, sid)
        if k then
            table.insert(kills, k)
        end
    end
    r:reply(id, {ret = OK(), ch_id = chId, first_kill = kills})
end

local function onFinishChapterBoxRwd(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local chId, boxType = tonumber(msg.ch_id) or 0, math.floor(tonumber(msg.box_type) or 0)
    local cs = acc and chapterState(acc, chId)
    if not cs or boxType < 1 or boxType > 4 or cs.boxes[tostring(boxType)] then
        r:reply(id, {ret = ERR(), ch_id = chId, box_type = boxType})
        return
    end
    local ch = index().chapters[chId]
    local stars, passed, total = chapterSummary(acc, chId)
    local need = 0
    if ch and boxType <= 3 then
        need = ({ch.cfg.copperbox_star, ch.cfg.silverbox_star, ch.cfg.goldbox_star})[boxType] or 0
    end
    if (boxType == 4 and passed < total) or stars < need then
        r:reply(id, {ret = ERR(), ch_id = chId, box_type = boxType})
        return
    end
    cs.boxes[tostring(boxType)] = true
    local dropId = ch and ({ch.cfg.copperbox_drop_id, ch.cfg.silverbox_drop_id, ch.cfg.goldbox_drop_id, ch.cfg.chapterbox_drop_id})[boxType] or 0
    local awards, boxExp = boxAwards(dropId, SH.BOX_GOLD * boxType, SH.BOX_JADE * boxType)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    if boxExp > 0 then
        SH.addRoleExp(acc, boxExp, r)
        syncAfter(r, acc, op)
    else
        Inv.flush(r, op)
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), ch_id = chId, box_type = boxType, awards = awards})
end

local function onReceiveStageBox(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local stageId = tonumber(msg.stage_id) or 0
    local s = stageConfig(stageId)
    local st = acc and s and stageState(acc, stageId)
    if not st or not st.finished or st.box then
        r:reply(id, {ret = ERR(), stage_id = stageId})
        return
    end
    st.box = true
    local awards, boxExp = boxAwards(s.box_id, SH.BOX_GOLD, 0)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    if boxExp > 0 then
        SH.addRoleExp(acc, boxExp, r)
        syncAfter(r, acc, op)
    else
        Inv.flush(r, op)
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), stage_id = stageId})
end

-- Klaim semua peti (stage box + star/pass box) dalam satu chapter (PopupStageReward / StageBoxNode)
local function onGetAllAwardBox(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local chId = tonumber(msg.chapter_id) or 0
    local ch = acc and index().chapters[chId]
    if not acc or not ch then
        r:reply(id, {ret = ERR(), chapter_id = chId, box_type = {}, stage_ids = {}, awards = {}})
        return
    end
    local cs = chapterState(acc, chId)
    local stars, passed, total = chapterSummary(acc, chId)
    local stageList = index().stagesOf[chId] or {}
    local lastSid = stageList[#stageList]
    local lastSt = lastSid and stageState(acc, lastSid)
    local lastFinished = (total > 0 and passed >= total) or (lastSt ~= nil and (lastSt.finished or (lastSt.star or 0) > 0))
    local boxTypes, stageIds, awards, totalExp = {}, {}, {}, 0
    local seenStage = {}
    local function tryClaimStageBox(sid, s)
        if not sid or seenStage[sid] or not s or (s.box_id or 0) == 0 then
            return
        end
        seenStage[sid] = true
        local st = stageState(acc, sid)
        if st and (st.finished or (st.star or 0) > 0 or lastFinished) and not st.box then
            st.box = true
            table.insert(stageIds, sid)
            local a, exp = boxAwards(s.box_id, SH.BOX_GOLD, 0)
            totalExp = totalExp + exp
            for _, item in ipairs(a) do
                table.insert(awards, item)
            end
        end
    end
    for _, sid in ipairs(stageList) do
        tryClaimStageBox(sid, stageConfig(sid))
    end
    local rawStageCfg = (ch.type == SH.CHAPTER_ELITE) and cfg("story_stage_difficult") or cfg("story_stage")
    if rawStageCfg and rawStageCfg.length then
        for i = 1, rawStageCfg.length() do
            local s = rawStageCfg.indexOf(i)
            if s and s.chapter_id == chId and (s.box_id or 0) > 0 then
                tryClaimStageBox(s.id, s)
            end
        end
    end
    local needs = {ch.cfg.copperbox_star or 0, ch.cfg.silverbox_star or 0, ch.cfg.goldbox_star or 0, 0}
    local drops = {ch.cfg.copperbox_drop_id or 0, ch.cfg.silverbox_drop_id or 0, ch.cfg.goldbox_drop_id or 0, ch.cfg.chapterbox_drop_id or 0}
    for boxType = 1, 4 do
        local canClaim = not cs.boxes[tostring(boxType)]
        if boxType <= 3 then
            canClaim = canClaim and (needs[boxType] > 0 or drops[boxType] > 0) and stars >= needs[boxType]
        else
            canClaim = canClaim and lastFinished
        end
        if canClaim then
            cs.boxes[tostring(boxType)] = true
            table.insert(boxTypes, boxType)
            local a, exp = boxAwards(drops[boxType], SH.BOX_GOLD * boxType, SH.BOX_JADE * boxType)
            totalExp = totalExp + exp
            for _, item in ipairs(a) do
                table.insert(awards, item)
            end
        end
    end
    local op = Inv.newOp(acc)
    if #awards > 0 then
        Inv.addAwards(acc, op, awards)
    end
    if totalExp > 0 then
        SH.addRoleExp(acc, totalExp, r)
        syncAfter(r, acc, op)
    else
        Inv.flush(r, op)
    end
    r:push(MessageIDConst.ID_S2C_GetChapterList, chapterListMessage(acc))
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), chapter_id = chId, box_type = boxTypes, stage_ids = stageIds, awards = awards})
end

-- Peti besar penyelesaian chapter peta dunia (world_explore_chapter)
local function onGetWorldExploreChapterReward(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local wid = tonumber(msg.id) or 0
    local wcfg = cfg("world_explore_chapter")
    local row = acc and wcfg and wcfg.get and wcfg.get(wid)
    if not acc or not row then
        r:reply(id, {ret = ERR(), id = wid, awards = {}})
        return
    end
    local expMap = modOf(acc, "explore_chapters")
    if expMap[tostring(wid)] then
        r:reply(id, {ret = ERR(), id = wid, awards = {}})
        return
    end
    expMap[tostring(wid)] = true
    local awards, boxExp = boxAwards(row.chapterbox_drop_id, SH.BOX_GOLD * 4, SH.BOX_JADE * 4)
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    if boxExp > 0 then
        SH.addRoleExp(acc, boxExp, r)
        syncAfter(r, acc, op)
    else
        Inv.flush(r, op)
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), id = wid, awards = awards})
end

-- Simpan node cerita utama (StageViewMain & PopupCreateName di Node 1_12)
local function onSaveStoryPoint(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local storyId = tonumber(msg.story_id) or 0
    local storyPoint = tonumber(msg.story_point) or 0
    if not acc or storyId <= 0 then
        r:reply(id, {ret = ERR(), story_id = storyId, story_point = storyPoint, awards = {}, result = ""})
        return
    end
    local cs = chapterState(acc, storyId)
    cs.entered = true
    cs.story_point = math.max(tonumber(cs.story_point) or 0, storyPoint)
    local rawName = type(msg.param) == "string" and string.gsub(msg.param, "^%s*(.-)%s*$", "%1") or ""
    if rawName ~= "" then
        acc.name = rawName
        acc.role.change_name_count = (acc.role.change_name_count or 0) + 1
        local LH = safeRequire("app.offline.handlers.LoginHandler")
        if LH and LH.buildUser then
            r:push(MessageIDConst.ID_S2C_GetUser, {user = LH.buildUser(acc)})
        end
    end
    if acc.role and acc.role.is_new_guide == true then
        local LH = safeRequire("app.offline.handlers.LoginHandler")
        if LH and LH.syncAimGuide then
            LH.syncAimGuide(r, acc, true)
        end
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), story_id = storyId, story_point = storyPoint, awards = {}, result = ""})
end

-- Hadiah progresif "Send Orange Hero" (all_orange_hero.lua / all_orange_hero_new.lua) di Adventure / Main City
local function orangeHeroHistory(acc)
    local list = {}
    for k, v in pairs(modOf(acc, "orange_hero")) do
        local oid = tonumber(k)
        if oid and v == true then
            table.insert(list, oid)
        end
    end
    table.sort(list)
    return list
end

local function onAllOrangeHero(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local ohCfg = (isNewGuideAcc(acc) and cfg("all_orange_hero_new")) or cfg("all_orange_hero")
    if not acc or not ohCfg then
        r:reply(id, {ret = ERR(), histroy = {}, awards = {}})
        return
    end
    local claimed = modOf(acc, "orange_hero")
    local stages = modOf(acc, "stages")
    local camp = tonumber(acc.role and acc.role.camp) or 1
    if camp < 1 or camp > 4 then
        camp = 1
    end
    local awards = {}
    for i = 1, ohCfg.length() do
        local row = ohCfg.indexOf(i)
        local key = tostring(row.id)
        if not claimed[key] then
            local st = stages[tostring(row.condition)]
            if st and st.finished then
                claimed[key] = true
                local ty, val, sz = row["type" .. camp], row["value" .. camp], row["size" .. camp]
                if (ty or 0) > 0 and (sz or 0) > 0 then
                    table.insert(awards, {type = ty, value = val, size = sz})
                end
            else
                break
            end
        end
    end
    local op = Inv.newOp(acc)
    if #awards > 0 then
        Inv.addAwards(acc, op, awards)
        syncAfter(r, acc, op)
    else
        G_OfflineDB:saveServer(acc.server_id)
    end
    r:reply(id, {ret = OK(), histroy = orangeHeroHistory(acc), awards = awards})
end

-- Reset hitungan tantangan harian stage
local function onResetStage(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local stageId = tonumber(msg.stage_id) or 0
    local st = acc and stageConfig(stageId) and stageState(acc, stageId)
    if not st then
        r:reply(id, {ret = ERR(), stage_id = stageId})
        return
    end
    st.count = 0
    st.reset = (st.reset or 0) + 1
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), stage_id = stageId, stage = SH.buildStage(acc, stageId), next_reset_cost = 0})
end

-- -----------------------------------------------------------------------------
-- Tower
-- -----------------------------------------------------------------------------
local function towerState(acc)
    local t = modOf(acc, "tower")
    t.layers = t.layers or {}
    t.now_layer, t.now_star = t.now_layer or 0, t.now_star or 0
    t.max_layer, t.max_star = t.max_layer or 0, t.max_star or 0
    local d = today(acc)
    if t.day ~= d then
        -- reset harian: naik ulang dari lantai 1, rekor tertinggi tetap
        t.day, t.now_layer, t.now_star = d, 0, 0
        for _, l in pairs(t.layers) do
            l.now_star = 0
        end
    end
    return t
end

function SH.buildTower(acc)
    local t = towerState(acc)
    local layers = {}
    for key, l in pairs(t.layers) do
        table.insert(layers, {id = tonumber(key), star = l.star or 0, now_star = l.now_star or 0, receive_box = l.box == true})
    end
    table.sort(layers, function(a, b) return a.id < b.id end)
    return {now_layer = t.now_layer, now_star = t.now_star, max_layer = t.max_layer, max_star = t.max_star,
            layers = layers, surprise = {}}
end

local function seasonInfo(acc)
    local open = G_OfflineDB:getServerOpenTime(acc.server_id) or 0
    local len = 30 * 86400
    local now = G_OfflineDB:getServerTime(acc.server_id)
    local n = math.max(math.floor((now - open) / len), 0)
    local from = open + n * len
    return {cur_season_id = n + 1, cur_season_open_time = from, cur_season_close_time = from + len,
            next_season_id = n + 2, next_season_open_time = from + len, next_season_close_time = from + 2 * len, shop_id = 0}
end

local function nextTowerLayer(t)
    local order = index().towerOrder
    if t.now_layer == 0 then
        return order[1]
    end
    local pos = index().towerPos[t.now_layer]
    return pos and order[pos + 1] or nil
end

local function towerAwards(row, star)
    local awards = {}
    for i = 1, 4 do
        local ty, v, s = row["type_" .. i], row["value_" .. i], row["size_" .. i]
        if (ty or 0) > 0 and (s or 0) > 0 then
            table.insert(awards, {type = ty, value = v, size = s * math.max(star, 1)})
        end
    end
    return awards
end

local function onGetTower(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR(), spuer_cnt = 0})
        return
    end
    r:reply(id, {ret = OK(), tower = SH.buildTower(acc), tower_super_stage = {}, spuer_cnt = 0, season_info = seasonInfo(acc)})
end

-- naik lantai (dipakai tantang & sweep). return awards
local function climb(r, acc, op, t, layerId, star)
    local l = t.layers[tostring(layerId)] or {star = 0, now_star = 0, box = false}
    t.layers[tostring(layerId)] = l
    l.now_star = star
    l.star = math.max(l.star or 0, star)
    t.now_layer = layerId
    t.now_star = t.now_star + star
    local pos = index().towerPos[layerId] or 0
    local maxPos = index().towerPos[t.max_layer] or 0
    if pos > maxPos then
        t.max_layer = layerId
        if pos % SH.TOWER_MILESTONE == 0 then
            giveVoucher(acc, pos / SH.TOWER_MILESTONE)
            tryServerRecord(r, acc, "tower_" .. layerId, "Tower " .. tostring(pos))
        end
    end
    t.max_star = math.max(t.max_star, t.now_star)
    local row = cfg("tower_dungeon").get(layerId)
    local awards = row and towerAwards(row, star) or {}
    Inv.addAwards(acc, op, awards)
    Engine.setUserProgress(acc, Engine.RANK.TOWER, t.max_star, t.max_layer)
    return awards
end

local function onExecuteTower(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local t = towerState(acc)
    local layerId = tonumber(msg.layer) or 0
    local star = math.min(math.max(math.floor(tonumber(msg.star) or 1), 1), 3)
    local row = cfg("tower_dungeon") and cfg("tower_dungeon").get(layerId)
    if not row or nextTowerLayer(t) ~= layerId then
        r:reply(id, {ret = ERR(), layer = layerId})
        return
    end
    local reportId, result = runBattle(acc, row.monster_team_id, {name = textField(row, "name"), power_scale = 0.8 + 0.2 * star})
    local op = Inv.newOp(acc)
    local awards = {}
    if result.is_win then
        awards = climb(r, acc, op, t, layerId, star)
        SH.claimServerFirstRewards(acc, op)
    end
    syncAfter(r, acc, op)
    if result.is_win then
        local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
        if okDE and DE and DE.notifyProgress then
            pcall(DE.notifyProgress, r, acc, 60101, 1)
        end
    end
    r:reply(id, {ret = OK(), layer = layerId, battle_report = reportId, tower = SH.buildTower(acc),
                 total_award = awards, surprise = 0, add_award = {}})
end

local function onFastExecuteTower(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local t = towerState(acc)
    local op = Inv.newOp(acc)
    local rewards = {}
    local maxPos = index().towerPos[t.max_layer] or 0
    while true do
        local nextId = nextTowerLayer(t)
        local pos = nextId and index().towerPos[nextId] or 0
        if not nextId or pos > maxPos then
            break
        end
        local l = t.layers[tostring(nextId)]
        local star = (l and l.star or 0)
        if star <= 0 then
            break
        end
        local awards = climb(r, acc, op, t, nextId, star)
        table.insert(rewards, {layerId = nextId, total_award = awards, box_award = {}, surprise = 0, add_award = {}})
    end
    if #rewards == 0 then
        r:reply(id, {ret = ERR()})
        return
    end
    syncAfter(r, acc, op)
    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
    if okDE and DE and DE.notifyProgress then
        pcall(DE.notifyProgress, r, acc, 60101, #rewards)
    end
    r:reply(id, {ret = OK(), tower = SH.buildTower(acc), award = rewards})
end

local function onGetTowerBox(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local layerId = tonumber(msg.layer) or 0
    local t = acc and towerState(acc)
    local l = t and t.layers[tostring(layerId)]
    if not l or l.box or (l.star or 0) <= 0 then
        r:reply(id, {ret = ERR(), layer = layerId})
        return
    end
    l.box = true
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = SH.BOX_GOLD * (l.star or 1)}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), layer = layerId, box_reward = awards})
end

-- -----------------------------------------------------------------------------
-- Daily Dungeon
-- -----------------------------------------------------------------------------
-- PLAN FIX 19: Pemetaan Daily Dungeon type -> Chase func_id (ChaseConst.lua:16-20)
local DAILY_CHASE_FUNC_ID = {
    [4] = 5, -- 日常副本-天工
    [1] = 6, -- 日常副本-琼浆
    [3] = 7, -- 日常副本-灵丹
    [2] = 8, -- 日常副本-千金
    [7] = 9, -- 日常副本-神火
}

local function dailyChaseCount(acc, dtype)
    local fid = DAILY_CHASE_FUNC_ID[tonumber(dtype) or 0]
    if not fid then return 0, nil end
    local okCH, CH = pcall(require, "app.offline.handlers.ChaseHandler")
    if okCH and CH and CH.getFuncCount then
        return CH.getFuncCount(acc, fid), fid
    end
    return 0, fid
end

local function dailyTimes(dtype)
    local c = cfg("daily_dungeon_type")
    local row = c and c.get and c.get(dtype)
    return row and row.daily_times or 2
end

local function dailyState(acc, dtype)
    local dd = modOf(acc, "daily_dungeon")
    local d = today(acc)
    if dd.day ~= d then
        dd.day = d
        for _, v in pairs(dd) do
            if type(v) == "table" and v.max_id ~= nil then
                v.remain = nil
            end
        end
    end
    local key = tostring(dtype)
    dd[key] = dd[key] or {max_id = 0, first_enter_max_id = 0}
    local st = dd[key]
    if st.remain == nil then
        st.remain = dailyTimes(dtype)
    end
    return st
end

local function onEnterDailyDungeonData(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local types, list = {}, {}
    local c = cfg("daily_dungeon")
    if c then
        for i = 1, c.length() do
            local row = c.indexOf(i)
            if not types[row.type] then
                types[row.type] = true
                local st = dailyState(acc, row.type)
                local chaseLeft = dailyChaseCount(acc, row.type)
                table.insert(list, {type = row.type, remain_count = st.remain + chaseLeft, last_battle_time = st.last or 0,
                                    first_enter_max_id = st.first_enter_max_id, max_id = st.max_id})
            end
        end
    end
    table.sort(list, function(a, b) return a.type < b.type end)
    r:reply(id, {ret = OK(), dds = list})
end

local function onFirstEnterDailyDungeon(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local did = tonumber(msg.id) or 0
    local row = cfg("daily_dungeon") and cfg("daily_dungeon").get(did)
    if not acc or not row then
        r:reply(id, {ret = ERR(), id = did})
        return
    end
    local st = dailyState(acc, row.type)
    st.first_enter_max_id = math.max(st.first_enter_max_id or 0, did)
    G_OfflineDB:markServerDirty(acc.server_id)
    r:reply(id, {ret = OK(), id = did})
end

local function onExecuteDailyDungeon(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local did = tonumber(msg.id) or 0
    local opType = math.floor(tonumber(msg.op_type) or 1)
    local row = cfg("daily_dungeon") and cfg("daily_dungeon").get(did)
    if not acc or not row then
        r:reply(id, {ret = ERR(), id = did})
        return
    end
    local st = dailyState(acc, row.type)
    local chaseLeft, chaseFid = dailyChaseCount(acc, row.type)
    local totalAvail = math.max(tonumber(st.remain) or 0, 0) + chaseLeft
    if totalAvail <= 0 or (opType == 2 and did > (st.max_id or 0)) or (row.level or 0) > (acc.role.level or 1) then
        r:reply(id, {ret = ERR(), id = did})
        return
    end
    local op = Inv.newOp(acc)
    local reply = {ret = OK(), id = did, op_type = opType, is_pass = true, battle_report_id = 0, awards = {}, exp = 0}
    local win = true
    if opType ~= 2 then
        local reportId, result = runBattle(acc, row.monster_team_id, {name = textField(row, "difficulty")})
        reply.battle_report_id = reportId
        win = result.is_win
        reply.is_pass = win
    end
    if win then
        if (tonumber(st.remain) or 0) > 0 then
            st.remain = st.remain - 1
        elseif chaseFid then
            local okCH, CH = pcall(require, "app.offline.handlers.ChaseHandler")
            if okCH and CH and CH.consumeFuncCount then
                CH.consumeFuncCount(r, acc, chaseFid, 1)
            end
        end
        st.last = G_OfflineDB:getServerTime(acc.server_id)
        local awards = {}
        for i = 1, 2 do
            local ty, v, s = row["type_" .. i], row["value_" .. i], row["size_" .. i]
            if (ty or 0) > 0 and (s or 0) > 0 then
                table.insert(awards, {type = ty, value = v, size = s})
            end
        end
        if did > (st.max_id or 0) then
            st.max_id = did
            if (row.first_type_1 or 0) > 0 then
                table.insert(awards, {type = row.first_type_1, value = row.first_value_1, size = row.first_size_1})
            end
        end
        Inv.addAwards(acc, op, awards)
        reply.awards = awards
    end
    local newChaseLeft = dailyChaseCount(acc, row.type)
    reply.remain_count = math.max(tonumber(st.remain) or 0, 0) + newChaseLeft
    syncAfter(r, acc, op)
    if win then
        local dd = modOf(acc, "daily_dungeon")
        dd.total_clears = (tonumber(dd.total_clears) or 0) + 1
        dd.stage_clears = type(dd.stage_clears) == "table" and dd.stage_clears or {}
        dd.stage_clears[tostring(did)] = (tonumber(dd.stage_clears[tostring(did)]) or 0) + 1
        local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
        if okDE and DE and DE.notifyProgress then
            pcall(DE.notifyProgress, r, acc, 60201, 1)
        end
    end
    r:reply(id, reply)
end

-- -----------------------------------------------------------------------------
-- Eksplorasi -> Fairyland (CollectGod / TowerNewData: 32600, 32602, 32604)
-- -----------------------------------------------------------------------------
local function collectGodState(acc)
    local cg = modOf(acc, "collect_god")
    cg.stages = cg.stages or {}         -- [tostring(chapter_id)] = maxClearedStageId
    cg.rewards = cg.rewards or {}       -- [tostring(stage_id)] = true
    local d = today(acc)
    if cg.day ~= d then
        cg.day = d
        cg.today_cnt = 0
    end
    cg.today_cnt = tonumber(cg.today_cnt) or 0
    return cg
end

local function buildCollectGodStageList(cg)
    local list, keys = {}, {}
    for k in pairs(cg.stages or {}) do
        table.insert(keys, tonumber(k))
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = tonumber(cg.stages[tostring(k)]) or 0
        if v > 0 then
            table.insert(list, {Key = k, Value = v})
        end
    end
    return list
end

local function buildCollectGodRewardState(cg)
    local list = {}
    for k, v in pairs(cg.rewards or {}) do
        if v then
            table.insert(list, tonumber(k))
        end
    end
    table.sort(list)
    return list
end

local function onGetCollectGod(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR(), stages = {}, reward_state = {}})
        return
    end
    local cg = collectGodState(acc)
    r:reply(id, {
        ret = OK(),
        stages = buildCollectGodStageList(cg),
        reward_state = buildCollectGodRewardState(cg),
    })
end

local function onChallengeCollectGod(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local stageId = math.floor(tonumber(msg.stage_id) or 0)
    local tdMod = cfg("tower_dungeon")
    local row = acc and tdMod and tdMod.get and tdMod.get(stageId) or nil
    if not acc or not row then
        r:reply(id, {ret = ERR(), stage_id = stageId, is_win = 0})
        return
    end
    local cg = collectGodState(acc)
    local chId = tonumber(row.chapter_id) or 1
    local preId = tonumber(row.pre_id) or 0
    if preId > 0 then
        local preRow = tdMod.get(preId)
        local preCh = preRow and tonumber(preRow.chapter_id) or chId
        local preCleared = tonumber(cg.stages[tostring(preCh)]) or 0
        if preCleared < preId then
            r:reply(id, {ret = ERR(), stage_id = stageId, is_win = 0})
            return
        end
    end
    local prevMax = tonumber(cg.stages[tostring(chId)]) or 0
    local firstClear = stageId > prevMax
    local reportId, result = 0, {is_win = true, star = 3}
    local userTeam = Builder.makeUserTeam(acc)
    local rawTeam = Builder.makeMonsterTeam(row.monster_team_id or 0, {wave = 1})
    local rawPower = math.max(rawTeam.power or 1, 1)
    local targetCombat = tonumber(row.team_combat) or 0
    local scale = nil
    if targetCombat > 0 and rawPower > targetCombat then
        scale = targetCombat / rawPower
    end
    if targetCombat > 0 and (userTeam.power or 0) < targetCombat * 1.2 and (userTeam.power or 0) >= math.floor(targetCombat * 0.6) then
        local capScale = (math.max(userTeam.power or 1, 1) * 0.55) / rawPower
        scale = scale and math.min(scale, capScale) or math.min(1, capScale)
    end
    reportId, result = runBattle(acc, row.monster_team_id or 0, {
        name = textField(row, "name"),
        power_scale = scale,
    })
    local awards = {}
    local op = Inv.newOp(acc)
    if result.is_win then
        cg.today_cnt = (tonumber(cg.today_cnt) or 0) + 1
        if firstClear then
            cg.stages[tostring(chId)] = stageId
            for i = 1, 4 do
                local okT, ty = pcall(function() return row["type_" .. i] end)
                local okV, val = pcall(function() return row["value_" .. i] end)
                local okS, sz = pcall(function() return row["size_" .. i] end)
                if okT and okV and okS and (tonumber(ty) or 0) > 0 and (tonumber(sz) or 0) > 0 then
                    table.insert(awards, {type = tonumber(ty), value = tonumber(val) or 0, size = tonumber(sz)})
                end
            end
            if #awards == 0 then
                table.insert(awards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000})
            end
            Inv.addAwards(acc, op, awards)
        end
    end
    syncAfter(r, acc, op)
    if result.is_win then
        local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
        if okDE and DE and DE.notifyProgress then
            pcall(DE.notifyProgress, r, acc, 60101, 1)
        end
    end
    r:reply(id, {
        ret = OK(),
        stage_id = stageId,
        battle_report = reportId,
        stages = buildCollectGodStageList(cg),
        challenge_cnt = cg.today_cnt,
        refresh_time = G_OfflineDB:getServerTime(acc.server_id),
        awards = awards,
        is_win = result.is_win and 1 or 0,
    })
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
end

local function onCollectGodReceiveReq(r, id, msg)
    local resId = MessageIDConst.ID_S2C_CollectGodReceiveRes
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:sendS2C(resId, {ret = ERR(), awards = {}, stage_ids = {}})
        return
    end
    local cg = collectGodState(acc)
    local tdMod = cfg("tower_dungeon")
    local prizeMod = cfg("tower_chapter_prize")
    local claimed, awards = {}, {}
    for _, rawSid in ipairs(msg.stage_ids or {}) do
        local sid = math.floor(tonumber(rawSid) or 0)
        local row = tdMod and tdMod.get and tdMod.get(sid) or nil
        local prize = prizeMod and prizeMod.get and prizeMod.get(sid) or nil
        if row and prize and not cg.rewards[tostring(sid)] then
            local chId = tonumber(row.chapter_id) or 1
            local cleared = tonumber(cg.stages[tostring(chId)]) or 0
            if cleared >= sid then
                cg.rewards[tostring(sid)] = true
                table.insert(claimed, sid)
                local ty, val, sz = tonumber(prize.type) or 0, tonumber(prize.value) or 0, tonumber(prize.size) or 0
                if ty > 0 and sz > 0 then
                    table.insert(awards, {type = ty, value = val, size = sz})
                end
            end
        end
    end
    if #claimed == 0 then
        r:sendS2C(resId, {ret = ERR(), awards = {}, stage_ids = {}})
        return
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    r:sendS2C(resId, {ret = OK(), awards = awards, stage_ids = claimed})
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
end

-- -----------------------------------------------------------------------------
-- Pet Tower / Alam Pet (Pet Realm: pet_tower_dungeon & pet_tower_dungeon_reward)
-- -----------------------------------------------------------------------------
local _petTowerOrder = nil
local function petTowerOrder()
    if _petTowerOrder then return _petTowerOrder end
    local list, byId = {}, {}
    local mod = cfg("pet_tower_dungeon")
    if mod and mod.length then
        for i = 1, mod.length() do
            local row = mod.indexOf(i)
            local id = tonumber(row and row.id) or 0
            local num = tonumber(row and row.num) or 0
            if id > 0 then
                local e = {
                    id = id,
                    num = num,
                    chapter_id = tonumber(row.chapter_id) or 1,
                    dungeon = tonumber(row.dungeon) or 0,
                    monster_team_id = tonumber(row.monster_team_id) or 0,
                    team_combat = tonumber(row.team_combat) or 0,
                    row = row,
                }
                byId[id] = e
                if num > 0 then
                    table.insert(list, e)
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.num ~= b.num then return a.num < b.num end
        return a.id < b.id
    end)
    _petTowerOrder = {list = list, byId = byId}
    return _petTowerOrder
end

local function petTowerState(acc)
    local pt = modOf(acc, "pet_tower")
    local ord = petTowerOrder()
    if not pt.start_time or tonumber(pt.start_time) == 0 then
        pt.start_time = G_OfflineDB:getServerTime(acc.server_id)
    end
    pt.rewards = type(pt.rewards) == "table" and pt.rewards or {}
    -- Sinkronkan chapter/dungeon/total_count dari max_stage (misal hasil seeder TEST-32/33)
    local maxStage = tonumber(pt.max_stage) or 0
    if maxStage > 0 and (tonumber(pt.total_count) or 0) == 0 then
        local e = ord.byId[maxStage]
        if e then
            pt.chapter = e.chapter_id
            pt.dungeon = e.dungeon
            pt.total_count = e.num
        end
    end
    pt.chapter = tonumber(pt.chapter) or 1
    pt.dungeon = tonumber(pt.dungeon) or 0
    pt.total_count = tonumber(pt.total_count) or 0
    return pt
end

local function petTowerRewardSummary(pt)
    local total = tonumber(pt.total_count) or 0
    local rewardDuns = {}
    local nextRewardDun = 0
    local rMod = cfg("pet_tower_dungeon_reward")
    if rMod and rMod.length then
        for i = 1, rMod.length() do
            local row = rMod.indexOf(i)
            local floor = tonumber(row and row.floor) or 0
            local rankId = tonumber(row and row.rank) or 0
            if rankId > 0 and floor > 0 then
                if floor <= total then
                    if not pt.rewards[tostring(rankId)] then
                        table.insert(rewardDuns, rankId)
                    end
                elseif nextRewardDun == 0 or floor < nextRewardDun then
                    nextRewardDun = rankId
                end
            end
        end
    end
    table.sort(rewardDuns)
    return rewardDuns, nextRewardDun
end

local function petTowerAfkGifts(acc, pt)
    local nowT = G_OfflineDB:getServerTime(acc.server_id)
    local elapsed = math.max(0, math.min(nowT - (tonumber(pt.start_time) or nowT), 86400))
    local mins = math.floor(elapsed / 60)
    if mins <= 0 then return {} end
    local ord = petTowerOrder()
    local curId = tonumber(pt.max_stage) or 1000
    local entry = ord.byId[curId] or ord.byId[1000]
    local row = entry and entry.row
    local gifts = {}
    if row then
        for i = 1, 3 do
            local ty = tonumber(row["afk_type_" .. i]) or 0
            local val = tonumber(row["afk_value_" .. i]) or 0
            local sz = tonumber(row["afk_size_" .. i]) or 0
            if ty > 0 and sz > 0 then
                table.insert(gifts, {type = ty, value = val, size = math.max(1, math.floor(sz * mins / 10))})
            end
        end
    end
    return gifts
end

function SH.buildPetTowerData(acc)
    local pt = petTowerState(acc)
    local rewardDuns, nextRewardDun = petTowerRewardSummary(pt)
    return {
        chapter = pt.chapter or 1,
        dungeon = pt.dungeon or 0,
        start_time = tonumber(pt.start_time) or G_OfflineDB:getServerTime(acc.server_id),
        gifts = petTowerAfkGifts(acc, pt),
        friend_data = {},
        total_count = pt.total_count or 0,
        reward_duns = rewardDuns,
        next_reward_dun = nextRewardDun,
    }
end

local function onGetPetTowerData(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    r:reply(id, {ret = OK(), pt_data = SH.buildPetTowerData(acc)})
end

local function onChallengePetTower(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local pt = petTowerState(acc)
    local ord = petTowerOrder()
    local nextIdx = (pt.total_count or 0) + 1
    local target = ord.list[nextIdx]
    if not target then
        r:reply(id, {ret = ERR(), pt_data = SH.buildPetTowerData(acc), is_win = false})
        return
    end
    local myPower = tonumber(acc.role and acc.role.power) or 0
    local isWin = true
    local reportId = 0
    if target.monster_team_id > 0 then
        local rawTeam = Builder.makeMonsterTeam(target.monster_team_id, {wave = 1})
        local rawPower = math.max(rawTeam.power or 1, 1)
        local scale = nil
        if target.team_combat > 0 and rawPower > target.team_combat then
            scale = target.team_combat / rawPower
        end
        if target.team_combat > 0 and myPower >= math.floor(target.team_combat * 0.75) then
            local capScale = (math.max(myPower, 1) * 0.55) / rawPower
            scale = scale and math.min(scale, capScale) or math.min(1, capScale)
        end
        local okB, rid, res = pcall(runBattle, acc, target.monster_team_id, {power_scale = scale})
        if okB and res then
            isWin = res.is_win == true
            reportId = tonumber(rid) or 0
        end
    else
        isWin = (myPower >= target.team_combat * 0.75) or (target.team_combat <= 0)
    end
    if isWin then
        pt.max_stage = target.id
        pt.now_stage = target.id
        pt.max_chapter = target.chapter_id
        pt.chapter = target.chapter_id
        pt.dungeon = target.dungeon
        pt.total_count = target.num
        pt.stages = type(pt.stages) == "table" and pt.stages or {}
        pt.stages[tostring(target.id)] = {star = 3, passed = true}
        local awards = {}
        local row = target.row
        if row then
            for i = 1, 4 do
                local ty = tonumber(row["type_" .. i]) or 0
                local val = tonumber(row["value_" .. i]) or 0
                local sz = tonumber(row["size_" .. i]) or 0
                if ty > 0 and sz > 0 then
                    table.insert(awards, {type = ty, value = val, size = sz})
                end
            end
        end
        if #awards > 0 then
            local op = Inv.newOp(acc)
            Inv.addAwards(acc, op, awards)
            Inv.flush(r, op)
        end
        local okE, Engine = pcall(require, "app.offline.OfflineBotEngine")
        if okE and Engine and Engine.setUserProgress and Engine.RANK and Engine.RANK.PET_STAGE then
            pcall(Engine.setUserProgress, acc, Engine.RANK.PET_STAGE, pt.max_stage, pt.chapter)
        end
        G_OfflineDB:markServerDirty(acc.server_id)
        G_OfflineDB:saveServer(acc.server_id)
    end
    r:reply(id, {
        ret = OK(),
        battle_report = reportId,
        pt_data = SH.buildPetTowerData(acc),
        is_win = isWin,
    })
end

local function onReceivePetTowerGift(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    local pt = petTowerState(acc)
    local gifts = petTowerAfkGifts(acc, pt)
    if #gifts > 0 then
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, gifts)
        Inv.flush(r, op)
    end
    pt.start_time = G_OfflineDB:getServerTime(acc.server_id)
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), awards = gifts, start_time = pt.start_time})
end

local function onReceivePetTowerRankAward(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    local pt = petTowerState(acc)
    local reqRankId = math.floor(tonumber(msg.rankd_id) or 0)
    local rMod = cfg("pet_tower_dungeon_reward")
    local chosen = nil
    if rMod and rMod.length then
        for i = 1, rMod.length() do
            local row = rMod.indexOf(i)
            local rankId = tonumber(row and row.rank) or 0
            local floor = tonumber(row and row.floor) or 0
            if rankId > 0 and floor <= (pt.total_count or 0) and not pt.rewards[tostring(rankId)] then
                if reqRankId == 0 or rankId == reqRankId then
                    chosen = row
                    break
                end
            end
        end
    end
    if not chosen then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    pt.rewards[tostring(chosen.rank)] = true
    local awards = {}
    local ty, val, sz = tonumber(chosen.type) or 0, tonumber(chosen.value) or 0, tonumber(chosen.size) or 0
    if ty > 0 and sz > 0 then
        table.insert(awards, {type = ty, value = val, size = sz})
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), awards = awards})
end

-- -----------------------------------------------------------------------------
-- PLAN FIX 26 (7I): Benefit -> Pertama Selesaikan Spirit Ground (DungeonFD)
--   ID_C2S_GetMultiDungeonFirstPassInfo  (35029 -> 35030)
--   ID_C2S_GetMultiDungeonFirstPassAward (35031 -> 35032)
-- -----------------------------------------------------------------------------
local function multiDungeonDiffCount()
    local fdCfg = cfg("act_multidungeon_fd")
    if fdCfg and fdCfg.length then
        local n = math.floor(fdCfg.length() / 2)
        if n > 0 then return n end
    end
    return 10
end

local function multiDungeonFdAccState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.multidungeon_fd
    if type(st) ~= "table" then
        st = {pass_award = {}, all_award = {}, passed = {}}
        acc.modules.multidungeon_fd = st
    end
    st.pass_award = type(st.pass_award) == "table" and st.pass_award or {}
    st.all_award = type(st.all_award) == "table" and st.all_award or {}
    st.passed = type(st.passed) == "table" and st.passed or {}
    return st
end

local function multiDungeonFdServerStore(sid)
    local data = G_OfflineDB:getServerData(sid)
    if not data then return nil end
    if type(data.multidungeon_fd) ~= "table" then
        data.multidungeon_fd = {}
    end
    return data.multidungeon_fd
end

local function buildFdSimpleUser(uid)
    local okRH, RH = pcall(require, "app.offline.handlers.RankHandler")
    local okEng, Eng = pcall(require, "app.offline.OfflineBotEngine")
    if not okRH or not RH or not RH.buildSimpleUser then return nil end
    local acc = G_OfflineDB:getAccountByUid(uid)
    if acc then
        return RH.buildSimpleUser(RH.userEntry(acc, 2))
    end
    if okEng and Eng and Eng.getBotByUid then
        local bot = Eng.getBotByUid(uid)
        if bot then
            return RH.buildSimpleUser(RH.botEntry(bot, 2))
        end
    end
    return nil
end

local function pickFdCompanionUids(acc)
    local uids = {acc.uid}
    local okSC, SC = pcall(require, "app.offline.handlers.SocialAndCoopHandler")
    if okSC and SC and SC.pickCompanions then
        local okP, comps = pcall(SC.pickCompanions, acc, 2)
        if okP and type(comps) == "table" then
            for _, c in ipairs(comps) do
                if c and c.uid and c.uid ~= acc.uid and #uids < 3 then
                    table.insert(uids, c.uid)
                end
            end
        end
    end
    if #uids < 3 then
        local okEng, Eng = pcall(require, "app.offline.OfflineBotEngine")
        if okEng and Eng and Eng.getServerBots then
            local cache = Eng.getServerBots(acc.server_id)
            if cache and cache.sorted then
                for i = 1, math.min(5, #cache.sorted) do
                    local b = cache.sorted[i]
                    if b and b.uid and #uids < 3 then
                        local dup = false
                        for _, u in ipairs(uids) do
                            if u == b.uid then dup = true; break end
                        end
                        if not dup then
                            table.insert(uids, b.uid)
                        end
                    end
                end
            end
        end
    end
    return uids
end

function SH.recordMultiDungeonFirstPass(acc, difficulty, r)
    if not acc then return false end
    local diff = math.floor(tonumber(difficulty) or 0)
    local maxDiff = multiDungeonDiffCount()
    if diff < 1 or diff > maxDiff then return false end
    local st = multiDungeonFdAccState(acc)
    local store = multiDungeonFdServerStore(acc.server_id)
    local key = tostring(diff)
    local t = G_OfflineDB:getServerTime(acc.server_id)
    local changed = false
    if not st.passed[key] then
        st.passed[key] = true
        changed = true
    end
    if store then
        local rec = store[key]
        if type(rec) ~= "table" or not rec.is_pass then
            store[key] = {is_pass = true, time = t, uids = pickFdCompanionUids(acc)}
            changed = true
        else
            -- Pastikan uid pemain tercatat dalam daftar tim jika pemain juga menyelesaikan
            local hasSelf = false
            rec.uids = type(rec.uids) == "table" and rec.uids or {}
            for _, u in ipairs(rec.uids) do
                if u == acc.uid then hasSelf = true; break end
            end
            if not hasSelf then
                table.insert(rec.uids, 1, acc.uid)
                while #rec.uids > 3 do table.remove(rec.uids) end
                changed = true
            end
        end
    end
    if changed then
        G_OfflineDB:markServerDirty(acc.server_id)
        if r and MessageIDConst.ID_S2C_GetMultiDungeonFirstPassInfo then
            r:push(MessageIDConst.ID_S2C_GetMultiDungeonFirstPassInfo, SH.buildMultiDungeonFirstPassInfo(acc), {silent = true})
        end
    end
    return changed
end

function SH.buildMultiDungeonFirstPassInfo(acc)
    local maxDiff = multiDungeonDiffCount()
    local st = multiDungeonFdAccState(acc)
    local store = multiDungeonFdServerStore(acc.server_id) or {}
    -- Akun endgame ter-seed (TEST-32 / TEST-33) sudah menuntaskan seluruh tingkat Spirit Ground
    if (acc.role and acc.role.endgame_seeded) or (acc.modules and acc.modules.endgame_seeded) then
        for d = 1, maxDiff do
            if not st.passed[tostring(d)] then
                SH.recordMultiDungeonFirstPass(acc, d, nil)
            end
        end
    end
    local infos, passAward, allAward = {}, {}, {}
    for d = 1, maxDiff do
        local key = tostring(d)
        local rec = store[key]
        local isPass = (type(rec) == "table" and rec.is_pass == true) or (st.passed[key] == true)
        local users = {}
        local passTime = 0
        if isPass then
            passTime = (type(rec) == "table" and tonumber(rec.time)) or G_OfflineDB:getServerTime(acc.server_id)
            local uids = (type(rec) == "table" and type(rec.uids) == "table" and #rec.uids > 0)
                and rec.uids or pickFdCompanionUids(acc)
            for _, uid in ipairs(uids) do
                local su = buildFdSimpleUser(uid)
                if su then
                    table.insert(users, su)
                end
            end
            -- Pastikan pemain ada di users jika st.passed[key] == true
            if st.passed[key] == true then
                local hasMe = false
                for _, su in ipairs(users) do
                    if su.user_id == acc.uid then hasMe = true; break end
                end
                if not hasMe then
                    local meSu = buildFdSimpleUser(acc.uid)
                    if meSu then
                        table.insert(users, 1, meSu)
                        while #users > 3 do table.remove(users) end
                    end
                end
            end
        end
        table.insert(infos, {
            difficulty = d,
            is_pass = isPass,
            users = users,
            time = passTime,
        })
        if st.pass_award[key] then
            table.insert(passAward, d)
        end
        if st.all_award[key] then
            table.insert(allAward, d)
        end
    end
    return {
        ret = OK(),
        infos = infos,
        passUserAward = passAward,
        allUserAward = allAward,
    }
end

local function onGetMultiDungeonFirstPassInfo(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR(), infos = {}, passUserAward = {}, allUserAward = {}})
        return
    end
    r:reply(id, SH.buildMultiDungeonFirstPassInfo(acc))
end

local function onGetMultiDungeonFirstPassAward(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    local awardType = math.floor(tonumber(msg.award_type) or 0)
    local diff = math.floor(tonumber(msg.difficulty) or 0)
    local maxDiff = multiDungeonDiffCount()
    if (awardType ~= 1 and awardType ~= 2) or diff < 1 or diff > maxDiff then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    local st = multiDungeonFdAccState(acc)
    local store = multiDungeonFdServerStore(acc.server_id) or {}
    local key = tostring(diff)
    local rec = store[key]
    local isServerPass = (type(rec) == "table" and rec.is_pass == true) or (st.passed[key] == true)
    local isMePassed = (st.passed[key] == true)
    if not isMePassed and type(rec) == "table" and type(rec.uids) == "table" then
        for _, u in ipairs(rec.uids) do
            if u == acc.uid then isMePassed = true; break end
        end
    end
    if awardType == 1 then
        if not isMePassed or st.pass_award[key] then
            r:reply(id, {ret = ERR(), awards = {}})
            return
        end
    else
        if not isServerPass or st.all_award[key] then
            r:reply(id, {ret = ERR(), awards = {}})
            return
        end
    end
    local fdCfg = cfg("act_multidungeon_fd")
    local row = fdCfg and fdCfg.get and fdCfg.get(diff, awardType) or nil
    if not row then
        r:reply(id, {ret = ERR(), awards = {}})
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
    if awardType == 1 then
        st.pass_award[key] = true
    else
        st.all_award[key] = true
    end
    if #awards > 0 then
        local op = Inv.newOp(acc)
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    -- Push ulang S2C_GetMultiDungeonFirstPassInfo agar status Klaim -> Terklaim & red dot real-time
    if MessageIDConst.ID_S2C_GetMultiDungeonFirstPassInfo then
        r:push(MessageIDConst.ID_S2C_GetMultiDungeonFirstPassInfo, SH.buildMultiDungeonFirstPassInfo(acc), {silent = true})
    end
    r:reply(id, {ret = OK(), awards = awards})
end

-- -----------------------------------------------------------------------------
-- Data login (dipanggil LoginHandler.onFlush setelah pushInitialData)
-- -----------------------------------------------------------------------------
function SH.pushInitialData(r, acc)
    -- PLAN FIX 10: Auto-heal Chapter 1 sebelum S2C_GetChapterList / S2C_GetStageList / S2C_GetStoryPoint dibangun
    if SH.ensureMainChapter1Complete(acc) then
        G_OfflineDB:markServerDirty(acc.server_id)
    end
    local op = Inv.newOp(acc)
    local n = SH.claimServerFirstRewards(acc, op)
    if n > 0 then
        Inv.flush(r, op)
        log("klaim %d hadiah Server First Clear untuk uid %d", n, acc.uid)
    end
    r:push(MessageIDConst.ID_S2C_GetChapterList, chapterListMessage(acc))
    local stages = allKnownStages(acc)
    if #stages > 0 then
        r:push(MessageIDConst.ID_S2C_GetStageList, {ret = OK(), stages = stages})
    end
    local storyPoints = buildStoryPoints(acc)
    if #storyPoints > 0 and MessageIDConst.ID_S2C_GetStoryPoint then
        r:push(MessageIDConst.ID_S2C_GetStoryPoint, {ret = OK(), story_points = storyPoints})
    end
    local ohHistory = orangeHeroHistory(acc)
    if #ohHistory > 0 and MessageIDConst.ID_S2C_AllOrangeHero then
        r:push(MessageIDConst.ID_S2C_AllOrangeHero, {ret = OK(), histroy = ohHistory, awards = {}})
    end
    if MessageIDConst.ID_S2C_GetPetTowerData then
        r:push(MessageIDConst.ID_S2C_GetPetTowerData, {ret = OK(), pt_data = SH.buildPetTowerData(acc)}, {silent = true})
    end
    if MessageIDConst.ID_S2C_GetMultiDungeonFirstPassInfo then
        r:push(MessageIDConst.ID_S2C_GetMultiDungeonFirstPassInfo, SH.buildMultiDungeonFirstPassInfo(acc), {silent = true})
    end
end

-- -----------------------------------------------------------------------------
function SH.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_GetChapterList", onGetChapterList)
    reg("ID_C2S_GetChapterInfo", onGetChapterInfo)
    reg("ID_C2S_GetStageList", onGetStageList)
    reg("ID_C2S_FirstEnterChapter", onFirstEnterChapter)
    reg("ID_C2S_ExecuteStage", onExecuteStage)
    reg("ID_C2S_FastExecuteStage", onFastExecuteStage)
    reg("ID_C2S_ResetStage", onResetStage)
    reg("ID_C2S_ChallengeEliteDungeon", onChallengeEliteDungeon)
    reg("ID_C2S_FinishChapterBoxRwd", onFinishChapterBoxRwd)
    reg("ID_C2S_ReceiveStageBox", onReceiveStageBox)
    reg("ID_C2S_GetAllAwardBox", onGetAllAwardBox)
    reg("ID_C2S_GetWorldExploreChapterReward", onGetWorldExploreChapterReward)
    reg("ID_C2S_SaveStoryPoint", onSaveStoryPoint)
    reg("ID_C2S_AllOrangeHero", onAllOrangeHero)
    reg("ID_C2S_GetTower", onGetTower)
    reg("ID_C2S_ExecuteTower", onExecuteTower)
    reg("ID_C2S_FastExecuteTower", onFastExecuteTower)
    reg("ID_C2S_GetTowerBox", onGetTowerBox)
    reg("ID_C2S_GetCollectGod", onGetCollectGod)
    reg("ID_C2S_ChallengeCollectGod", onChallengeCollectGod)
    reg("ID_C2S_CollectGodReceiveReq", onCollectGodReceiveReq)
    reg("ID_C2S_EnterDailyDungeonData", onEnterDailyDungeonData)
    reg("ID_C2S_FirstEnterDailyDungeon", onFirstEnterDailyDungeon)
    reg("ID_C2S_ExecuteDailyDungeon", onExecuteDailyDungeon)
    reg("ID_C2S_GetPetTowerData", onGetPetTowerData)
    reg("ID_C2S_ChallengePetTower", onChallengePetTower)
    reg("ID_C2S_ReceivePetTowerGift", onReceivePetTowerGift)
    reg("ID_C2S_ReceivePetTowerRankAward", onReceivePetTowerRankAward)
    reg("ID_C2S_GetMultiDungeonFirstPassInfo", onGetMultiDungeonFirstPassInfo)
    reg("ID_C2S_GetMultiDungeonFirstPassAward", onGetMultiDungeonFirstPassAward)
end

return StageAndDungeonHandler
