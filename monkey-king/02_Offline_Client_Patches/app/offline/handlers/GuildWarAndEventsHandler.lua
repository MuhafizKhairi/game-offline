-- =============================================================================
-- GuildWarAndEventsHandler.lua  (Monkey King: Arena of Heroes - Full Offline)
-- PLAN FIX 23 : Modul terpisah untuk ekosistem Sekte (Guild):
--   1. Perang Sekte Harian (DailyGuildWar / MOBA — Seluruh 12 C2S)
--   2. Kuis Lintas Server (GuildServerAnswer — 4 C2S)
--   3. Mail Sekte (ID_C2S_Mail = 30607) & Translate Pengumuman (ID_C2S_Translate)
-- =============================================================================

local M = {}
local H = {}

local Inv = require("app.offline.OfflineInventory")

local function OK()
    return MessageErrorConst.RET_OK
end

local function ERR()
    return MessageErrorConst.RET_ERROR
end

local function mid(name)
    return MessageIDConst[name]
end

local function safeRequire(name)
    local ok, mod = pcall(require, name)
    return ok and mod or nil
end

local function GH()
    return safeRequire("app.offline.handlers.GuildHandler")
end

local function RH()
    return safeRequire("app.offline.handlers.RankHandler")
end

local function curAcc()
    return G_OfflineDB and G_OfflineDB:getCurrentAccount() or nil
end

local function now(sid)
    return G_OfflineDB and G_OfflineDB:getServerTime(sid) or os.time()
end

local function today(sid)
    return G_OfflineDB and G_OfflineDB:getServerDay(sid) or math.floor(os.time() / 86400)
end

local function accName(acc)
    return (acc and acc.role and acc.role.name) or ("Pemain" .. tostring(acc and acc.uid or 0))
end

local function myGuild(acc)
    local gh = GH()
    if not acc or not gh or not acc.guild_id or acc.guild_id <= 0 then
        return nil
    end
    return gh.getGuild(acc.server_id, acc.guild_id)
end

local function profile(uid)
    local rh = RH()
    if rh and rh.getProfile then
        return rh.getProfile(uid)
    end
    return nil
end

local function mobaState(acc)
    local s = G_OfflineDB:getModule(acc, "daily_guild_war", nil)
    if type(s) ~= "table" then
        s = {}
        acc.modules.daily_guild_war = s
    end
    local d = today(acc.server_id)
    if s.day ~= d then
        s.day = d
        s.attNum = 6
        s.donate = 0
        s.isRev = true
        s.redBuilds = nil
        s.blueBuilds = nil
        s.attackReports = {}
        s.defendReports = {}
    end
    if type(s.attNum) ~= "number" then s.attNum = 6 end
    if type(s.donate) ~= "number" then s.donate = 0 end
    if type(s.attackReports) ~= "table" then s.attackReports = {} end
    if type(s.defendReports) ~= "table" then s.defendReports = {} end
    return s
end

local function buildDefaultHouses(camp, memberUids)
    local list = {}
    local baseStart = (camp == 1) and 1 or 101
    local mIdx = 1
    for i = 0, 9 do
        local bid = baseStart + i
        local maxHp = (i == 9) and 500 or 200
        local maxGuard = (i == 9) and 5 or 3
        local defs = {}
        if memberUids and #memberUids > 0 then
            for pos = 1, maxGuard do
                if mIdx <= #memberUids then
                    table.insert(defs, { userID = memberUids[mIdx], pos = pos })
                    mIdx = mIdx + 1
                end
            end
        end
        table.insert(list, {
            bID = bid,
            hp = maxHp,
            forceIdx = 0,
            defender = defs,
            reserve = {},
        })
    end
    return list
end

local function ensureMobaBoards(acc, g)
    local s = mobaState(acc)
    local gh = GH()
    local sid = acc.server_id
    local rivals = (gh and gh.rivals) and gh.rivals(sid) or {}
    local enemy = rivals[1]

    if not s.redBuilds then
        local redMembers = (g and gh and gh.getMembers) and gh.getMembers(sid, g) or { acc.uid }
        s.redBuilds = buildDefaultHouses(1, redMembers)
    end
    if not s.blueBuilds then
        local blueMembers = (enemy and gh and gh.getMembers) and gh.getMembers(sid, enemy) or {}
        s.blueBuilds = buildDefaultHouses(2, blueMembers)
    end
    return s, enemy
end

local function buildMobaUsers(sid, g, s, isRed)
    local gh = GH()
    local members = (g and gh and gh.getMembers) and gh.getMembers(sid, g) or {}
    local out = {}
    local ts = now(sid)
    local limit = math.min(#members, 30)
    for i = 1, limit do
        local uid = members[i]
        local p = profile(uid)
        table.insert(out, {
            userID = uid,
            name = (p and p.name) or ("Anggota #" .. tostring(i)),
            power = (p and p.power) or 100000,
            midJoin = false,
            hp = 100,
            title = (i == 1) and 1 or 4,
            attNum = isRed and (s.attNum or 6) or 6,
            officialLv = (p and p.officer_level) or 0,
            baseID = (p and p.base_id) or 101,
            headFrame = 0,
            avatarSkinId = 0,
            avatarBaseId = 0,
            ailNum = 0,
            donate = isRed and (s.donate or 0) or 0,
            timestamp = ts,
        })
    end
    return out
end

-- =============================================================================
-- 1. PERANG SEKTE HARIAN (DailyGuildWar / MOBA — 12 C2S)
-- =============================================================================
function H.onFetchMobaSimpleFightingData(r, id)
    local acc = curAcc()
    if not acc then
        r:reply(id, { ret = ERR() })
        return
    end
    local g = myGuild(acc)
    local t = now(acc.server_id)
    local s, enemy = ensureMobaBoards(acc, g)
    local blueId = enemy and enemy.id or (g and g.id or 0)
    r:reply(id, {
        ret = OK(),
        state = g and 3 or 0, -- 3 = StateFighting saat punya sekte, 0 = StateIdling
        stateStartTime = t - 3600,
        stateEndTime = t + 10 * 3600,
        builds = s.blueBuilds or {},
        seasonStartTime = t - 2 * 86400,
        seasonEndTime = t + 12 * 86400,
        cond = g ~= nil,
        attNum = s.attNum or 6,
        blueID = blueId,
    })
end

function H.onFetchMobaFightingData(r, id)
    local acc = curAcc()
    if not acc then
        r:reply(id, { ret = ERR() })
        return
    end
    local sid = acc.server_id
    local g = myGuild(acc)
    local t = now(sid)
    local s, enemy = ensureMobaBoards(acc, g)
    local srvName = "Server " .. tostring(sid)

    local redGuild = {
        guildID = g and g.id or 0,
        guideName = g and (g.name or "") or "",
        serverID = sid,
        serverName = srvName,
        points = (s.donate or 0) + 1200,
        blueDissolute = false,
        users = g and buildMobaUsers(sid, g, s, true) or {},
        builds = s.redBuilds or {},
        winID = 0,
        blue = enemy and enemy.id or 0,
        rank = 1,
        incID = 1,
    }
    local blueGuild = {
        guildID = enemy and enemy.id or 0,
        guideName = enemy and (enemy.name or "Sekte Rival") or "Sekte Rival",
        serverID = sid,
        serverName = srvName,
        points = 950,
        blueDissolute = false,
        users = enemy and buildMobaUsers(sid, enemy, s, false) or {},
        builds = s.blueBuilds or {},
        winID = 0,
        blue = g and g.id or 0,
        rank = 2,
        incID = 2,
    }

    r:reply(id, {
        ret = OK(),
        state = g and 3 or 0,
        red = redGuild,
        blue = blueGuild,
        seasonStartTime = t - 2 * 86400,
        seasonEndTime = t + 12 * 86400,
        stateStartTime = t - 3600,
        stateEndTime = t + 10 * 3600,
    })
end

function H.onMobaSetIsRev(r, id, msg)
    local acc = curAcc()
    if acc then
        mobaState(acc).isRev = (msg and msg.isRev) == true
    end
    r:reply(id, { ret = OK(), isRev = (msg and msg.isRev) == true })
end

function H.onMobaGetGuildRank(r, id)
    local acc = curAcc()
    if not acc then
        r:reply(id, { ret = ERR(), rank = {} })
        return
    end
    local sid = acc.server_id
    local gh = GH()
    local guilds = (gh and gh.listGuilds) and gh.listGuilds(sid) or {}
    local ranks = {}
    for i, g in ipairs(guilds) do
        local lp = profile(g.leader or 0)
        table.insert(ranks, {
            guild_id = g.id,
            guild_name = g.name or "",
            leader = (lp and lp.name) or "Ketua Sekte",
            points = math.max(100, (g.exp or 0) + (21 - i) * 500),
            rank = i,
            server_id = sid,
            server_name = "Server " .. tostring(sid),
            officialLv = (lp and lp.officer_level) or 0,
            icon = g.icon or 1,
            para = 0,
            leaderID = g.leader or 0,
            paraVal = "",
            users = (gh and gh.memberCount) and gh.memberCount(sid, g) or 1,
        })
    end
    r:reply(id, { ret = OK(), rank = ranks })
end

function H.onFindMobaBattleReport(r, id)
    local acc = curAcc()
    if not acc then
        r:reply(id, { ret = ERR(), attack = {}, defend = {}, isBegin = true, isEnd = true })
        return
    end
    local s = mobaState(acc)
    r:reply(id, {
        ret = OK(),
        attack = s.attackReports or {},
        defend = s.defendReports or {},
        isBegin = true,
        isEnd = true,
    })
end

function H.onAddDefenders(r, id, msg)
    local acc = curAcc()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, { ret = ERR() })
        return
    end
    local s = ensureMobaBoards(acc, g)
    for _, b in ipairs((msg and msg.builds) or {}) do
        for _, rb in ipairs(s.redBuilds or {}) do
            if rb.bID == b.bID then
                rb.defender = b.defender or rb.defender
                break
            end
        end
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, { ret = OK() })
end

function H.onRemoveDefenders(r, id, msg)
    local acc = curAcc()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, { ret = ERR() })
        return
    end
    local s = ensureMobaBoards(acc, g)
    for _, b in ipairs((msg and msg.builds) or {}) do
        for _, rb in ipairs(s.redBuilds or {}) do
            if rb.bID == b.bID then
                local rm = {}
                for _, d in ipairs(b.defender or {}) do
                    rm[tostring(d.userID)] = true
                end
                local kept = {}
                for _, d in ipairs(rb.defender or {}) do
                    if not rm[tostring(d.userID)] then
                        table.insert(kept, d)
                    end
                end
                rb.defender = kept
                break
            end
        end
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, { ret = OK() })
end

function H.onMoveDefenders(r, id, msg)
    local acc = curAcc()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, { ret = ERR() })
        return
    end
    local s = ensureMobaBoards(acc, g)
    local fromBID = tonumber(msg and msg.fromBID) or 0
    local fromPos = tonumber(msg and msg.fromPos) or 1
    local toBID = tonumber(msg and msg.toBID) or 0
    local toPos = tonumber(msg and msg.toPos) or 1
    local srcBuild, dstBuild
    for _, rb in ipairs(s.redBuilds or {}) do
        if rb.bID == fromBID then srcBuild = rb end
        if rb.bID == toBID then dstBuild = rb end
    end
    if srcBuild and dstBuild then
        local moved = nil
        for i, d in ipairs(srcBuild.defender or {}) do
            if d.pos == fromPos then
                moved = table.remove(srcBuild.defender, i)
                break
            end
        end
        if moved then
            moved.pos = toPos
            dstBuild.defender = dstBuild.defender or {}
            table.insert(dstBuild.defender, moved)
        end
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, { ret = OK() })
end

function H.onOneKeyAddDefenders(r, id)
    local acc = curAcc()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, { ret = ERR() })
        return
    end
    local s = mobaState(acc)
    local gh = GH()
    local redMembers = (gh and gh.getMembers) and gh.getMembers(acc.server_id, g) or { acc.uid }
    s.redBuilds = buildDefaultHouses(1, redMembers)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, { ret = OK() })
end

function H.onOneKeyClearDefenders(r, id)
    local acc = curAcc()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, { ret = ERR() })
        return
    end
    local s = ensureMobaBoards(acc, g)
    for _, rb in ipairs(s.redBuilds or {}) do
        rb.defender = {}
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, { ret = OK() })
end

function H.onMobaSetForce(r, id, msg)
    local acc = curAcc()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, { ret = ERR() })
        return
    end
    local s = ensureMobaBoards(acc, g)
    for _, b in ipairs((msg and msg.builds) or {}) do
        for _, bb in ipairs(s.blueBuilds or {}) do
            if bb.bID == b.bID then
                bb.forceIdx = tonumber(b.forceIdx) or 0
                break
            end
        end
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, { ret = OK() })
end

function H.onMobaEnemyBattle(r, id, msg)
    local acc = curAcc()
    local g = myGuild(acc)
    if not acc or not g then
        r:reply(id, { ret = ERR(), report = 0, awards = {} })
        return
    end
    local s = ensureMobaBoards(acc, g)
    if (s.attNum or 0) <= 0 then
        r:reply(id, { ret = ERR(), report = 0, awards = {} })
        return
    end
    local bID = tonumber(msg and msg.bID) or 101
    local defenderUid = tonumber(msg and msg.userID) or 0
    local ail = (msg and msg.ail) == true

    local targetBuild = nil
    for _, bb in ipairs(s.blueBuilds or {}) do
        if bb.bID == bID then
            targetBuild = bb
            break
        end
    end

    local reduceHp = ail and 15 or 40
    local curHp = 0
    if targetBuild then
        targetBuild.hp = math.max(0, (targetBuild.hp or 200) - reduceHp)
        curHp = targetBuild.hp
    end

    local donateGain = ail and 150 or 300
    s.attNum = math.max(0, (s.attNum or 6) - 1)
    s.donate = (s.donate or 0) + donateGain

    local awards = {
        { type = Inv.TYPE_RESOURCE, value = 7, size = donateGain },
        { type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 25000 },
    }
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)

    -- Buat battle report ID via OfflineBattleBuilder jika tersedia
    local repId = (tonumber(acc.uid) or 1) * 10000 + (now(acc.server_id) % 10000)
    local bb = safeRequire("app.offline.OfflineBattleBuilder")
    if bb and bb.storePvpReport then
        local okRep, rid = pcall(bb.storePvpReport, acc, defenderUid, true)
        if okRep and tonumber(rid) then
            repId = tonumber(rid)
        end
    end

    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {
        ret = OK(),
        report = repId,
        awards = awards,
        curHp = curHp,
        reduceHp = reduceHp,
        donate = donateGain,
        deadNum = 6,
        defender = defenderUid,
        ail = ail,
        bID = bID,
        isWin = true,
    })
end

-- =============================================================================
-- 2. KUIS LINTAS SERVER (GuildServerAnswer — 4 C2S)
-- =============================================================================
local function buildAnswerQuestion(qNo)
    local ansCfg = safeRequire("app.config.answer")
    local qId = 1
    local opts = { "A", "B", "C", "D" }
    local rightAns = 1
    if ansCfg and ansCfg.length and ansCfg.length() > 0 then
        local idx = ((qNo - 1) % ansCfg.length()) + 1
        local row = ansCfg.indexOf(idx)
        if row then
            qId = row.id or idx
            opts = {}
            for k = 1, 4 do
                local d = row["answer" .. k .. "_description"]
                if d and d ~= "" then
                    table.insert(opts, d)
                end
            end
            if #opts == 0 then
                opts = { "Benar", "Salah" }
            end
            rightAns = 1
        end
    end
    return {
        question_no = qNo,
        question_id = qId,
        questions = opts,
        right_answer = rightAns,
        question_param = "",
    }
end

local function buildAnswerRanks(sid, myG, myPoints)
    local gh = GH()
    local list = (gh and gh.listGuilds) and gh.listGuilds(sid) or {}
    local out = {}
    for i = 1, math.min(#list, 10) do
        local g = list[i]
        local pts = (myG and g.id == myG.id) and math.max(myPoints, 200) or math.max(50, (11 - i) * 120)
        table.insert(out, {
            guild_id = g.id,
            rank = i,
            name = g.name or "",
            point = pts,
        })
    end
    table.sort(out, function(a, b) return a.point > b.point end)
    for i, v in ipairs(out) do v.rank = i end
    return out
end

function H.onEnterNewAnswer(r, id)
    local acc = curAcc()
    if not acc then
        r:reply(id, { ret = ERR() })
        return
    end
    local sid = acc.server_id
    local t = now(sid)
    local g = myGuild(acc)
    local s = G_OfflineDB:getModule(acc, "guild_server_answer", nil)
    if type(s) ~= "table" then
        s = { qNo = 1, point = 0, timeId = 1 }
        acc.modules.guild_server_answer = s
    end

    local players = {}
    local memberPoints = {}
    local gh = GH()
    local members = (g and gh and gh.getMembers) and gh.getMembers(sid, g) or { acc.uid }
    for i = 1, math.min(#members, 12) do
        local uid = members[i]
        local p = profile(uid)
        local isMe = (uid == acc.uid)
        table.insert(players, {
            user_id = uid,
            name = isMe and accName(acc) or ((p and p.name) or ("Peserta #" .. i)),
            level = (p and p.level) or 50,
            base_id = (p and p.base_id) or 101,
            avatar_base_id = 0,
            side = (i % 2) + 1,
            guild_name = g and (g.name or "") or "",
            guild_id = g and g.id or 0,
            avatar_skin_id = 0,
        })
        table.insert(memberPoints, {
            user_id = uid,
            user_name = isMe and accName(acc) or ((p and p.name) or ("Peserta #" .. i)),
            point = isMe and (s.point or 0) or (i * 20),
            office_level = (p and p.officer_level) or 0,
            rank = i,
        })
    end

    r:reply(id, {
        ret = OK(),
        start_time = t - 30,
        state = 2, -- ANSWER_STATE_PLAYING
        stateEndTime = t + 300,
        cur_player = players,
        curQuestion = buildAnswerQuestion(s.qNo or 1),
        answer_rank = buildAnswerRanks(sid, g, s.point or 0),
        member_point = memberPoints,
    })
end

function H.onGuildAnswerChange(r, id, msg)
    local acc = curAcc()
    local qNo = tonumber(msg and msg.question_no) or 1
    local ans = tonumber(msg and msg.answer) or 1
    if acc then
        local s = G_OfflineDB:getModule(acc, "guild_server_answer", nil)
        if type(s) ~= "table" then
            s = { qNo = 1, point = 0, timeId = 1 }
            acc.modules.guild_server_answer = s
        end
        s.qNo = qNo + 1
        s.point = (s.point or 0) + 50
        local op = Inv.newOp(acc)
        Inv.add(acc, op, Inv.TYPE_RESOURCE, 7, 50)
        Inv.flush(r, op)
        G_OfflineDB:saveServer(acc.server_id)
    end
    r:reply(id, { ret = OK(), question_no = qNo, answer = ans })
end

function H.onLeaveNewAnswer(r, id)
    r:reply(id, { ret = OK() })
end

function H.onSetGuildAnswerTime(r, id, msg)
    local acc = curAcc()
    local timeId = tonumber(msg and msg.time_id) or 1
    local sid = acc and acc.server_id or 1
    local g = acc and myGuild(acc) or nil
    if acc then
        local s = G_OfflineDB:getModule(acc, "guild_server_answer", nil)
        if type(s) ~= "table" then
            s = { qNo = 1, point = 0, timeId = timeId }
            acc.modules.guild_server_answer = s
        else
            s.timeId = timeId
        end
        G_OfflineDB:saveServer(acc.server_id)
    end
    r:reply(id, {
        ret = OK(),
        time_id = timeId,
        answer_rank = buildAnswerRanks(sid, g, 200),
    })
end

-- =============================================================================
-- 3. MAIL SEKTE (ID_C2S_Mail = 30607) & TRANSLATE (ID_C2S_Translate = 36300)
-- =============================================================================
function H.onSendGuildMail(r, id, msg)
    local acc = curAcc()
    if not acc then
        r:reply(id, { ret = ERR() })
        return
    end
    local targetUid = tonumber(msg and msg.uid) or 0
    local title = tostring((msg and msg.title) or "Surat Sekte")
    if title == "" then title = "Surat Sekte" end
    local content = tostring((msg and msg.content) or "")
    local Mail = safeRequire("app.offline.OfflineMail")
    local sid = acc.server_id

    if targetUid == 0 then
        local g = myGuild(acc)
        local gh = GH()
        if g and gh and gh.getUserMembers then
            local userUids = gh.getUserMembers(sid, g.id)
            for _, uid in ipairs(userUids or {}) do
                local memberAcc = G_OfflineDB:getAccountByUid(uid)
                if memberAcc and Mail and Mail.send then
                    Mail.send(memberAcc, {
                        title = title,
                        content = content,
                        sender = accName(acc),
                    })
                end
            end
        elseif Mail and Mail.send then
            Mail.send(acc, { title = title, content = content, sender = accName(acc) })
        end
    else
        local targetAcc = G_OfflineDB:getAccountByUid(targetUid)
        if targetAcc and Mail and Mail.send then
            Mail.send(targetAcc, { title = title, content = content, sender = accName(acc) })
        end
    end

    G_OfflineDB:saveServer(sid)
    r:reply(id, { ret = OK() })
end

function H.onTranslate(r, id, msg)
    r:reply(id, {
        ret = OK(),
        type = tonumber(msg and msg.type) or 0,
        text = tostring((msg and msg.text) or ""),
        get_translated_num = 1,
        lang = "id",
    })
end

-- =============================================================================
-- REGISTRASI ROUTER
-- =============================================================================
local function reg(router, name, fn)
    local cid = mid(name)
    if cid then
        router:register(cid, fn)
    end
end

function M.register(router)
    -- 1. DailyGuildWar / MOBA (12 C2S)
    reg(router, "ID_C2S_FetchMobaSimpleFightingData", H.onFetchMobaSimpleFightingData)
    reg(router, "ID_C2S_FetchMobaFightingData", H.onFetchMobaFightingData)
    reg(router, "ID_C2S_MobaSetIsRev", H.onMobaSetIsRev)
    reg(router, "ID_C2S_MobaGetGuildRank", H.onMobaGetGuildRank)
    reg(router, "ID_C2S_FindMobaBattleReport", H.onFindMobaBattleReport)
    reg(router, "ID_C2S_AddDefenders", H.onAddDefenders)
    reg(router, "ID_C2S_RemoveDefenders", H.onRemoveDefenders)
    reg(router, "ID_C2S_MoveDefenders", H.onMoveDefenders)
    reg(router, "ID_C2S_OneKeyAddDefenders", H.onOneKeyAddDefenders)
    reg(router, "ID_C2S_OneKeyClearDefenders", H.onOneKeyClearDefenders)
    reg(router, "ID_C2S_MobaSetForce", H.onMobaSetForce)
    reg(router, "ID_C2S_MobaEnemyBattle", H.onMobaEnemyBattle)

    -- 2. GuildServerAnswer (4 C2S)
    reg(router, "ID_C2S_EnterNewAnswer", H.onEnterNewAnswer)
    reg(router, "ID_C2S_GuildAnswerChange", H.onGuildAnswerChange)
    reg(router, "ID_C2S_LeaveNewAnswer", H.onLeaveNewAnswer)
    reg(router, "ID_C2S_SetGuildAnswerTime", H.onSetGuildAnswerTime)

    -- 3. Guild Mail (fallback hanya bila MailAndAuctionHandler belum mendaftarkan) & Translate
    local mailCid = mid("ID_C2S_Mail")
    if mailCid and not router:hasHandler(mailCid) then
        router:register(mailCid, H.onSendGuildMail)
    end
    reg(router, "ID_C2S_Translate", H.onTranslate)
end

return M
