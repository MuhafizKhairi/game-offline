-- =============================================================================
-- MailAndAuctionHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_5 / Plan 15 : Kotak Surat (Klaim Semua) + Lelang Guild/Server + Dividen Jade
--
-- MAIL (MailData asli):
--   Flush -> S2C_SendSimpleMail. C2S_GetMail{ids} -> detail, C2S_ProcessMail{id} (klaim/baca),
--   C2S_ProcessAllMail{ids} ("Klaim Semua"), C2S_DelAllMail{ids}, C2S_Mail (mail guild /
--   ke akun User lain). Penyimpanan & API kirim: app/offline/OfflineMail.lua.
--
-- LELANG (AuctionData / AuctionView asli, config auction.lua + *_auction_content):
--   Sesi lelang serverData.auction.sessions["<sid>"] dibuka oleh:
--     * Guild Boss harian (simulasi bot) -> config 101 "门派首领" untuk tiap Guild User
--       (sekali per Server Day, saat ada request lelang / login)
--     * Camp Race selesai -> config 301 "阵营竞技" (dari ArenaAndPvpHandler, cakupan server)
--     * API MailAndAuctionHandler.openAuction(sid, configId, guildId, opts) untuk World Boss /
--       Country Boss / mode lain di Batch berikutnya.
--   Durasi offline 4 jam (lebih panjang dari config 10 menit agar sempat ditawar).
--   C2S_Auction{auction_type 1 tawar / 2 beli langsung}: bayar 元宝 (resource 2); penawar
--   User sebelumnya di-refund lewat mail 15. Beli langsung -> item lewat mail 14.
--   Bot sesekali menawar item yang TIDAK ditawar User (tidak pernah menyalip User).
--   Saat sesi berakhir: pemenang User -> mail 14, total penjualan -> Dividen Jade
--   (mail 16) ke SEMUA akun User di guild tsb (lelang guild) / semua akun peserta
--   (lelang server).
-- =============================================================================

local MailAndAuctionHandler = {}
local MH = MailAndAuctionHandler

local Inv = require("app.offline.OfflineInventory")
local Engine = require("app.offline.OfflineBotEngine")
local Mail = require("app.offline.OfflineMail")

MH.MAIN_GUILD, MH.MAIN_WORLD, MH.MAIN_CAMP = 1, 2, 3
MH.CFG_GUILD_BOSS = 101
MH.CFG_WORLD      = 201
MH.CFG_CAMP_RACE  = 301
MH.DURATION       = 4 * 3600
MH.COST_TYPE      = 2        -- 元宝 (DataConst.RES_DIAMOND)
MH.ITEMS_PER_SESSION = 6
MH.INIT_PRICE, MH.ADD_PRICE, MH.FINAL_PRICE = 100, 20, 400
MH.BOT_BID_CHANCE = 0.35     -- peluang bot menawar per jam per item
MH.DIVIDEND_MULT  = 5        -- dividen per akun = max(MIN, total/anggota * MULT)
MH.DIVIDEND_MIN   = 20
MH.LOG_KEEP       = 30

local function log(fmt, ...)
    print("[MailAndAuctionHandler] " .. string.format(fmt, ...))
end

local function safeRequire(name)
    local ok, m = pcall(require, name)
    if ok then return m end
    return nil
end

local function OK() return MessageErrorConst.RET_OK end
local function ERR() return MessageErrorConst.RET_ERROR end
local function DBC() return require("app.offline.OfflineDB") end
local function now(sid) return G_OfflineDB:getServerTime(sid) end
local function today(sid) return G_OfflineDB:getServerDay(sid) end

local function textField(row, key)
    local ok, v = pcall(function() return row[key] end)
    if ok and type(v) == "string" then return v end
    return ""
end

-- =============================================================================
-- MAIL
-- =============================================================================
local function onGetMail(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local list = {}
    for _, mid in ipairs(msg.ids or {}) do
        local mail = Mail.get(acc, tonumber(mid))
        if mail then table.insert(list, Mail.build(mail)) end
    end
    r:reply(id, {ret = OK(), mails = list})
end

local function formatUsd(n)
    n = tonumber(n) or 0
    if math.floor(n) == n then
        return tostring(math.floor(n))
    end
    return string.format("%.2f", n)
end

local function notifyVoucherTip(addedUsd, totalBal)
    if (tonumber(addedUsd) or 0) > 0 and G_Prompt and G_Prompt.showTip then
        G_Prompt:showTip(string.format("Saldo Voucher Top-Up +$%s (total $%s)", formatUsd(addedUsd), formatUsd(totalBal)))
    end
end

local function processOne(acc, op, mail, merged)
    if mail.deal then
        return false, 0, 0
    end
    mail.deal, mail.read = true, true
    local addedUsd, totalBal = Mail.grantMail(acc, op, mail)
    for _, a in ipairs(mail.awards or {}) do
        table.insert(merged, {type = a.type, value = a.value, size = a.size})
    end
    return true, addedUsd or 0, totalBal or 0
end

local function syncAfterClaim(r, acc, op)
    local HT = safeRequire("app.offline.handlers.HeroAndTeamHandler")
    if HT and HT.syncPower and (next(op.hero_insert) or next(op.equip_insert)) then
        HT.syncPower(r, acc, op)
    else
        Inv.flush(r, op)
    end
end

local function onProcessMail(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local mailId = tonumber(msg.id) or 0
    local mail = acc and Mail.get(acc, mailId)
    if not mail then
        r:reply(id, {ret = ERR(), id = mailId})
        return
    end
    local op = Inv.newOp(acc)
    local awards = {}
    local okOne, addedUsd, totalBal = processOne(acc, op, mail, awards)
    if not okOne then
        r:reply(id, {ret = ERR(), id = mailId})
        return
    end
    syncAfterClaim(r, acc, op)
    G_OfflineDB:saveServer(acc.server_id)
    notifyVoucherTip(addedUsd, totalBal)
    r:reply(id, {ret = OK(), id = mailId, del = false, awards = awards}, {raw = true})
end

local function mergeAwards(list)
    local merged, order = {}, {}
    for _, a in ipairs(list) do
        local k = a.type .. "_" .. a.value
        if not merged[k] then
            merged[k] = {type = a.type, value = a.value, size = 0}
            table.insert(order, k)
        end
        merged[k].size = merged[k].size + a.size
    end
    local out = {}
    for _, k in ipairs(order) do table.insert(out, merged[k]) end
    return out
end

local function onProcessAllMail(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local ids = msg.ids or {}
    if #ids == 0 then
        for _, mail in ipairs(Mail.list(acc)) do table.insert(ids, mail.id) end
    end
    local op = Inv.newOp(acc)
    local done, awards = {}, {}
    local voucherTotal, lastBal = 0, G_OfflineDB:getVoucherBalance(acc)
    for _, mid in ipairs(ids) do
        local mail = Mail.get(acc, tonumber(mid))
        if mail then
            local okOne, addedUsd, bal = processOne(acc, op, mail, awards)
            if okOne then
                table.insert(done, mail.id)
                if (addedUsd or 0) > 0 then
                    voucherTotal = voucherTotal + addedUsd
                    lastBal = bal
                end
            end
        end
    end
    if #done == 0 then
        r:reply(id, {ret = ERR()})
        return
    end
    syncAfterClaim(r, acc, op)
    G_OfflineDB:saveServer(acc.server_id)
    notifyVoucherTip(voucherTotal, lastBal)
    r:reply(id, {ret = OK(), ids = done, awards = mergeAwards(awards)}, {raw = true})
end

local function onDelAllMail(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local done = {}
    for _, mid in ipairs(msg.ids or {}) do
        local mail = Mail.get(acc, tonumber(mid))
        -- mail berhadiah / ber-voucher yang belum diklaim tidak ikut terhapus
        if mail and (mail.deal or (#mail.awards == 0 and (tonumber(mail.voucher_usd) or 0) <= 0)) then
            Mail.remove(acc, mail.id)
            table.insert(done, mail.id)
        end
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), ids = done})
end

-- C2S_Mail{uid, title, content}: uid 0 = semua akun User di guild sendiri
local function onSendMail(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local uid = tonumber(msg.uid) or 0
    local content = tostring(msg.content or "")
    local targets = {}
    if uid == 0 then
        local GH = safeRequire("app.offline.handlers.GuildHandler")
        if GH and (acc.guild_id or 0) > 0 then
            targets = GH.getUserMembers(acc.server_id, acc.guild_id)
        end
    else
        local t = G_OfflineDB:getAccountByUid(uid)
        if t then targets = {t} end
    end
    for _, t in ipairs(targets) do
        if t ~= acc then
            Mail.send(t, {mid = Mail.MID_GUILD, content = content, sender = acc.uid})
        end
    end
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK()})
end

-- =============================================================================
-- LELANG
-- =============================================================================
local function auctionData(sid)
    local data = G_OfflineDB:getServerData(sid)
    if not data then return nil end
    data.auction = data.auction or {}
    local a = data.auction
    a.sessions = a.sessions or {}
    a.logs = a.logs or {}
    a.seq = a.seq or 0
    a.daily = a.daily or {}
    return a
end

local function cfgRow(configId)
    local cfg = safeRequire("app.config.auction")
    return cfg and cfg.get(configId) or nil
end

-- item lelang dari tabel konten config (id/type/value/size), deterministik per sesi
-- PLAN FIX 26 (7G): Simpan order_id = row.id asli & item_config_id sumber (cfg_name valid)
-- agar AuctionItemData:update() tidak pernah assert nil (khususnya Lelang Dunia 201 yg cfg_name="")!
local function resolveItemSourceCfg(configId)
    local row = cfgRow(configId)
    local name = row and textField(row, "cfg_name") or ""
    if name ~= "" then
        return configId, name
    end
    local fallbackRow = cfgRow(MH.CFG_GUILD_BOSS)
    local fallbackName = fallbackRow and textField(fallbackRow, "cfg_name") or "boss_auction_content"
    return MH.CFG_GUILD_BOSS, fallbackName
end

local function rollItems(configId, seed)
    local sourceCfgId, name = resolveItemSourceCfg(configId)
    local content = name ~= "" and safeRequire("app.config." .. name) or nil
    local pool, seenTv = {}, {}
    if content then
        for i = 1, content.length() do
            local c = content.indexOf(i)
            local okId, rid = pcall(function() return c.id end)
            local okT, t = pcall(function() return c.type end)
            local okV, v = pcall(function() return c.value end)
            local okS, s = pcall(function() return c.size end)
            rid = okId and math.floor(tonumber(rid) or 0) or 0
            t = okT and math.floor(tonumber(t) or 0) or 0
            v = okV and math.floor(tonumber(v) or 0) or 0
            s = math.max(okS and math.floor(tonumber(s) or 1) or 1, 1)
            if rid > 0 and t > 0 and v > 0 then
                local tvKey = tostring(t) .. "_" .. tostring(v)
                if not seenTv[tvKey] then
                    seenTv[tvKey] = true
                    table.insert(pool, {order_id = rid, item_config_id = sourceCfgId, type = t, value = v, size = s})
                end
            end
        end
    end
    if #pool == 0 then
        pool = {{order_id = 10123, item_config_id = MH.CFG_GUILD_BOSS, type = 6, value = 23, size = 1}}
    end
    local items, used = {}, {}
    for i = 1, MH.ITEMS_PER_SESSION do
        local idx = 1 + math.floor(Engine.rand(seed + i * 31, 7) * #pool)
        local tries = 0
        while used[idx] and tries < #pool do
            idx = (idx % #pool) + 1
            tries = tries + 1
        end
        used[idx] = true
        local p = pool[idx]
        table.insert(items, {
            order_id = p.order_id,
            item_config_id = p.item_config_id,
            award = {type = p.type, value = p.value, size = p.size},
        })
    end
    return items
end

-- Auto-heal sesi lelang dari save lama yang memiliki order_id/item_config_id tidak valid di tabel config
local function sanitizeSessionItems(s)
    if not s or type(s.items) ~= "table" then return false end
    local dirty = false
    local fallbackList = nil
    for i, it in ipairs(s.items) do
        local srcId = tonumber(it.item_config_id) or s.config_id
        local resolvedId, cfgName = resolveItemSourceCfg(srcId)
        local mod = cfgName ~= "" and safeRequire("app.config." .. cfgName) or nil
        local oid = tonumber(it.order_id) or 0
        local validRow = mod and oid > 0 and mod.get and mod.get(oid) or nil
        if not validRow or it.item_config_id ~= resolvedId then
            if not fallbackList then
                fallbackList = rollItems(s.config_id, (tonumber(s.id) or 1) * 131 + 7)
            end
            local rep = fallbackList[((i - 1) % #fallbackList) + 1]
            it.order_id = rep.order_id
            it.item_config_id = rep.item_config_id
            if not it.item or (tonumber(it.item.type) or 0) <= 0 then
                it.item = rep.award
            end
            dirty = true
        end
    end
    return dirty
end

-- buka sesi lelang. return session
function MH.openAuction(sid, configId, guildId, opts)
    opts = opts or {}
    local a = auctionData(sid)
    if not a then return nil end
    local row = cfgRow(configId)
    local mainType = row and row.auction_type or ((configId == MH.CFG_WORLD) and MH.MAIN_WORLD or MH.MAIN_GUILD)
    a.seq = a.seq + 1
    local t = now(sid)
    local key = tostring(a.seq)
    local s = {id = a.seq, config_id = configId, main_type = mainType, guild_id = guildId or 0,
               start = t, end_time = t + (opts.duration or MH.DURATION), items = {}, settled = false,
               name = row and textField(row, "name") or "", participants = opts.participants or {}}
    for i, picked in ipairs(rollItems(configId, sid * 977 + a.seq * 131 + (guildId or 0))) do
        table.insert(s.items, {
            id = i,
            order_id = picked.order_id,
            item_config_id = picked.item_config_id,
            item = picked.award,
            init = MH.INIT_PRICE,
            add = MH.ADD_PRICE,
            final = MH.FINAL_PRICE,
            now_price = 0,
            now_buyer = 0,
            mark = false,
            sold = false,
        })
    end
    a.sessions[key] = s
    G_OfflineDB:markServerDirty(sid)
    log("lelang %d dibuka (config %d, guild %d, %d item)", s.id, configId, guildId or 0, #s.items)
    return s
end

local function addLog(a, s, it, priceType, buyerName, buyerLv, t)
    table.insert(a.logs, 1, {id = it.id, main_type = s.main_type, deal_time = t, item = it.item, price = it.now_price,
                             price_type = priceType, buyer_name = buyerName or "", buyer_of_level = buyerLv or 0,
                             cost_type = MH.COST_TYPE, guild_id = s.guild_id})
    while #a.logs > MH.LOG_KEEP do table.remove(a.logs) end
end

local function buyerInfo(uid)
    local Cls = DBC()
    if Cls.isBotUid(uid) then
        local b = Engine.getBotByUid(uid)
        return b and b.name or "", b and b.officer_level or 0
    end
    local acc = G_OfflineDB:getAccountByUid(uid)
    return acc and acc.name or "", acc and acc.role.officer_level or 0
end

-- penerima dividen: akun User di guild (lelang guild) / peserta (lelang server)
local function dividendReceivers(sid, s)
    if s.guild_id and s.guild_id > 0 then
        local GH = safeRequire("app.offline.handlers.GuildHandler")
        if GH then
            local g = GH.getGuild(sid, s.guild_id)
            return GH.getUserMembers(sid, s.guild_id), g and GH.memberCount(sid, g) or 1
        end
    end
    local list = {}
    for _, uid in ipairs(s.participants or {}) do
        local acc = G_OfflineDB:getAccountByUid(uid)
        if acc then table.insert(list, acc) end
    end
    if #list == 0 then
        list = G_OfflineDB:listAccounts(sid)
    end
    return list, math.max(#list, 1)
end

-- bot menawar item yang tidak ditawar User; sesi berakhir -> mail & dividen
local function tick(sid)
    local a = auctionData(sid)
    if not a then return end
    local t = now(sid)
    local Cls = DBC()
    local changed = false
    for key, s in pairs(a.sessions) do
        if not s.settled then
            -- bot menawar per jam yang lewat
            local last = s.bot_time or s.start
            local hours = math.floor((math.min(t, s.end_time) - last) / 3600)
            if hours > 0 then
                s.bot_time = last + hours * 3600
                for _, it in ipairs(s.items) do
                    if not it.sold and not Cls.isUserUid(it.now_buyer) then
                        for h = 1, hours do
                            if Engine.rand(sid * 13 + s.id * 101 + it.id * 7 + h + math.floor(last / 3600), 5) < MH.BOT_BID_CHANCE then
                                local bot = Engine.pickRandomBot(sid, Engine.rand(s.id + it.id + h, 9))
                                if bot then
                                    it.now_price = (it.now_price > 0) and math.min(it.now_price + it.add, it.final) or it.init
                                    it.now_buyer = bot.uid
                                    if it.now_price >= it.final then
                                        it.sold = true
                                        addLog(a, s, it, 2, bot.name, bot.officer_level, last + h * 3600)
                                        break
                                    end
                                end
                            end
                        end
                        changed = true
                    end
                end
            end
            if t >= s.end_time then
                -- selesai
                local total = 0
                for _, it in ipairs(s.items) do
                    if it.now_buyer ~= 0 then
                        total = total + it.now_price
                        if not it.sold then
                            local n, lv = buyerInfo(it.now_buyer)
                            addLog(a, s, it, 1, n, lv, s.end_time)
                            it.sold = true
                            if Cls.isUserUid(it.now_buyer) then
                                local acc = G_OfflineDB:getAccountByUid(it.now_buyer)
                                if acc then
                                    Mail.send(acc, {mid = Mail.MID_AUCTION_WIN, awards = {it.item}})
                                end
                            end
                        end
                    else
                        addLog(a, s, it, 3, "", 0, s.end_time)
                    end
                end
                s.total = total
                local receivers, memberCount = dividendReceivers(sid, s)
                local share = math.max(MH.DIVIDEND_MIN, math.floor(total / math.max(memberCount, 1) * MH.DIVIDEND_MULT))
                -- Lelang Dunia (MAIN_WORLD = 201) tanpa peserta khusus tidak membagikan dividen massal ke akun luar sekte
                local allowDividend = (s.main_type ~= MH.MAIN_WORLD) or (#(s.participants or {}) > 0)
                if total > 0 and allowDividend then
                    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
                    for _, acc in ipairs(receivers) do
                        Mail.send(acc, {mid = Mail.MID_AUCTION_BONUS, params = {name = s.name ~= "" and s.name or "Lelang"},
                                        awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_JADE, size = share}}})
                        if okDE and DE and DE.bumpDaily then
                            pcall(DE.bumpDaily, acc, 50301, 1)
                        end
                    end
                end
                s.dividend = share
                s.settled = true
                changed = true
                log("lelang %d selesai: total %d, dividen %d jade x %d akun", s.id, total, share, #receivers)
            end
        end
    end
    -- buang sesi lama yang sudah selesai (> 2 hari)
    for key, s in pairs(a.sessions) do
        if s.settled and t - s.end_time > 2 * 86400 then
            a.sessions[key] = nil
            changed = true
        end
    end
    if changed then
        G_OfflineDB:markServerDirty(sid)
    end
end
MH.tick = tick

-- lelang Guild Boss harian untuk guild User akun aktif
local function ensureDailyGuildAuction(acc)
    local sid = acc.server_id
    if (acc.guild_id or 0) <= 0 then return end
    local GH = safeRequire("app.offline.handlers.GuildHandler")
    local g = GH and GH.getGuild(sid, acc.guild_id)
    if not g or g.rival then return end
    local a = auctionData(sid)
    local key = tostring(g.id)
    local d = today(sid)
    if a.daily[key] ~= d then
        a.daily[key] = d
        MH.openAuction(sid, MH.CFG_GUILD_BOSS, g.id)
    end
end

-- PLAN FIX 26 (7G): Auto-seed Lelang Dunia harian (MAIN_WORLD = 2, config_id = 201)
-- agar pemain tanpa Sekte tetap memiliki sesi lelang aktif & AuctionView tidak pernah kosong/stuck!
local function ensureDailyWorldAuction(acc)
    local sid = acc.server_id
    local a = auctionData(sid)
    if not a then return end
    local d = today(sid)
    local t = now(sid)
    local hasActiveWorld = false
    for _, s in pairs(a.sessions) do
        if not s.settled and s.main_type == MH.MAIN_WORLD and (tonumber(s.end_time) or 0) > t then
            for _, it in ipairs(s.items or {}) do
                if not it.sold then
                    hasActiveWorld = true
                    break
                end
            end
        end
        if hasActiveWorld then break end
    end
    if a.daily["world"] ~= d or not hasActiveWorld then
        a.daily["world"] = d
        MH.openAuction(sid, MH.CFG_WORLD, 0)
    end
end

local function itemMessage(s, it, acc)
    local marks = acc and acc.modules and acc.modules.auction_marks or {}
    local itemCfgId = tonumber(it.item_config_id) or ((s.config_id == MH.CFG_WORLD) and MH.CFG_GUILD_BOSS or s.config_id)
    return {id = it.id, order_id = it.order_id, config_id = itemCfgId, item = it.item, init_price = it.init,
            add_price = it.add, final_price = it.final, now_price = it.now_price, now_buyer = it.now_buyer,
            open_time = s.start, start_time = s.start, end_time = s.end_time,
            mark = marks[s.id .. "_" .. it.id] == true, cost_type = MH.COST_TYPE,
            offline_uid = 0, offline_price = 0, offline_belong_to = 0}
end

-- sesi yang terlihat oleh akun: lelang guild hanya guild sendiri
local function visibleSessions(acc, mainType)
    local sid = acc.server_id
    local list = {}
    local dirty = false
    for _, s in pairs(auctionData(sid).sessions) do
        if not s.settled and (mainType == nil or s.main_type == mainType)
            and (s.guild_id == 0 or s.guild_id == (acc.guild_id or 0)) then
            if sanitizeSessionItems(s) then
                dirty = true
            end
            table.insert(list, s)
        end
    end
    if dirty then
        G_OfflineDB:markServerDirty(sid)
    end
    table.sort(list, function(x, y) return x.id < y.id end)
    return list
end

local function infoMessage(s, acc, memberCount)
    local items = {}
    local total = 0
    for _, it in ipairs(s.items) do
        if not it.sold then table.insert(items, itemMessage(s, it, acc)) end
        if it.now_buyer ~= 0 then total = total + it.now_price end
    end
    local canBonus = (s.main_type ~= MH.MAIN_WORLD) or (#(s.participants or {}) > 0)
    local share = canBonus and math.floor(total / math.max(memberCount or 1, 1) * MH.DIVIDEND_MULT) or 0
    return {config_id = s.config_id, bonus = 0, canBonus = canBonus, end_time = s.end_time, auction_items = items,
            main_type = s.main_type, id = s.id, bonus_ticket = share}
end

local function memberCountOf(acc, s)
    local _, n = dividendReceivers(acc.server_id, s)
    return n
end

local function prepare()
    local acc = G_OfflineDB:getCurrentAccount()
    if acc then
        ensureDailyGuildAuction(acc)
        ensureDailyWorldAuction(acc)
        tick(acc.server_id)
    end
    return acc
end

local function onGetAuctionInfo(r, id, msg)
    local acc = prepare()
    local mainType = math.floor(tonumber(msg.auction_type) or 1)
    if not acc then
        r:reply(id, {ret = ERR(), main_type = mainType})
        return
    end
    local list = {}
    for _, s in ipairs(visibleSessions(acc, mainType)) do
        table.insert(list, infoMessage(s, acc, memberCountOf(acc, s)))
    end
    r:reply(id, {ret = OK(), main_type = mainType, auction_info = list, isBegin = true, isEnd = true})
end

local function onGetAllAuctionInfo(r, id, msg)
    local acc = prepare()
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local list = {}
    for _, s in ipairs(visibleSessions(acc, nil)) do
        table.insert(list, infoMessage(s, acc, memberCountOf(acc, s)))
    end
    r:reply(id, {ret = OK(), auctions = list, isBegin = true, isEnd = true})
end

local function findItem(acc, configId, itemId, mainType)
    for _, s in ipairs(visibleSessions(acc, nil)) do
        if s.config_id == configId and (mainType == nil or mainType == 0 or s.main_type == mainType) then
            for _, it in ipairs(s.items) do
                if it.id == itemId and not it.sold then
                    return s, it
                end
            end
        end
    end
    return nil, nil
end

local function refundUser(uid, s, price)
    local Cls = DBC()
    if not Cls.isUserUid(uid) or price <= 0 then return end
    local acc = G_OfflineDB:getAccountByUid(uid)
    if acc then
        Mail.send(acc, {mid = Mail.MID_AUCTION_REFUND, params = {name = s.name ~= "" and s.name or "Lelang"},
                        awards = {{type = Inv.TYPE_RESOURCE, value = MH.COST_TYPE, size = price}}})
    end
end

MH.BID_ADD, MH.BID_BUYOUT = 1, 2

local function onAuction(r, id, msg)
    local acc = prepare()
    local configId = math.floor(tonumber(msg.config_id) or 0)
    local itemId = math.floor(tonumber(msg.item_id) or 0)
    local mainType = math.floor(tonumber(msg.main_type) or 0)
    local bidType = math.floor(tonumber(msg.auction_type) or 1)
    local s, it = nil, nil
    if acc then
        s, it = findItem(acc, configId, itemId, mainType)
    end
    if not acc or not it or it.now_buyer == acc.uid then
        r:reply(id, {ret = ERR(), main_type = mainType, config_id = configId, item_id = itemId, auction_type = bidType})
        return
    end
    local sid = acc.server_id
    local price
    if bidType == MH.BID_BUYOUT then
        price = it.final
    else
        price = (it.now_price > 0) and math.min(it.now_price + it.add, it.final) or it.init
    end
    if Inv.getAmount(acc, Inv.TYPE_RESOURCE, MH.COST_TYPE) < price then
        r:reply(id, {ret = ERR(), main_type = mainType, config_id = configId, item_id = itemId, auction_type = bidType})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_RESOURCE, MH.COST_TYPE, price)
    Inv.flush(r, op)
    refundUser(it.now_buyer, s, it.now_price)
    it.now_price = price
    it.now_buyer = acc.uid
    local a = auctionData(sid)
    local deleted = false
    if price >= it.final then
        it.sold = true
        deleted = true
        addLog(a, s, it, 2, acc.name or "", acc.role.officer_level or 0, now(sid))
        Mail.send(acc, {mid = Mail.MID_AUCTION_WIN, awards = {it.item}})
    end
    G_OfflineDB:saveServer(sid)
    r:reply(id, {ret = OK(), main_type = s.main_type, config_id = configId, item_id = itemId, now_price = price,
                 now_price_uid = acc.uid, auction_type = bidType, cd_time = 0})
    r:push(MessageIDConst.ID_S2C_UpdateAuctionItem, {config_id = configId, item_id = itemId, main_type = s.main_type,
                                                     delete = deleted, now_price = price, now_buyer = acc.uid,
                                                     end_time = s.end_time, share_bonus = 0,
                                                     share_bonus_ticket = infoMessage(s, acc, memberCountOf(acc, s)).bonus_ticket,
                                                     offline_uid = 0, offline_price = 0, offline_belong_to = 0},
           {silent = true})
end

local function onGetAuctionLog(r, id, msg)
    local acc = prepare()
    local mainType = math.floor(tonumber(msg.auction_type) or 0)
    if not acc then
        r:reply(id, {ret = ERR()})
        return
    end
    local list = {}
    for _, l in ipairs(auctionData(acc.server_id).logs) do
        if (mainType == 0 or l.main_type == mainType) and ((l.guild_id or 0) == 0 or l.guild_id == (acc.guild_id or 0)) then
            table.insert(list, {id = l.id, main_type = l.main_type, deal_time = l.deal_time, item = l.item, price = l.price,
                                price_type = l.price_type, buyer_name = l.buyer_name, buyer_of_level = l.buyer_of_level,
                                cost_type = l.cost_type})
        end
    end
    r:reply(id, {ret = OK(), logs = list})
end

local function onMarkAuction(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local configId = math.floor(tonumber(msg.config_id) or 0)
    local itemId = math.floor(tonumber(msg.item_id) or 0)
    local mainType = math.floor(tonumber(msg.main_type) or 0)
    local s = acc and findItem(acc, configId, itemId, mainType)
    if not s then
        r:reply(id, {ret = ERR(), main_type = mainType, config_id = configId, item_id = itemId})
        return
    end
    acc.modules.auction_marks = acc.modules.auction_marks or {}
    acc.modules.auction_marks[s.id .. "_" .. itemId] = msg.mark == true or nil
    G_OfflineDB:markServerDirty(acc.server_id)
    r:reply(id, {ret = OK(), main_type = mainType, config_id = configId, item_id = itemId, mark = msg.mark == true})
end

-- PLAN FIX 26 (7G): Lelang Offline (Auto-Bid) — Info, SetGood, UpdateGood, DeleteGood
local function offlineStore(acc)
    acc.modules = acc.modules or {}
    if type(acc.modules.auction_offline) ~= "table" then
        acc.modules.auction_offline = {}
    end
    return acc.modules.auction_offline
end

local function offlineGoodsList(acc)
    local store = offlineStore(acc)
    local list = {}
    for k, v in pairs(store) do
        local gid = math.floor(tonumber(v and v.good_id or k) or 0)
        local cnt = math.floor(tonumber(v and v.cnt) or 0)
        local price = math.floor(tonumber(v and v.pay_price) or 0)
        if gid > 0 and cnt > 0 and price > 0 then
            table.insert(list, {good_id = gid, cnt = cnt, pay_price = price})
        end
    end
    table.sort(list, function(a, b) return a.good_id < b.good_id end)
    return list
end

local function offlineTotalLocked(store)
    local sum = 0
    for _, v in pairs(store or {}) do
        local cnt = math.max(math.floor(tonumber(v and v.cnt) or 0), 0)
        local price = math.max(math.floor(tonumber(v and v.pay_price) or 0), 0)
        sum = sum + cnt * price
    end
    return sum
end

local function onAuctionOfflineInfo(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR(), goods = {}})
        return
    end
    r:reply(id, {ret = OK(), goods = offlineGoodsList(acc)})
end

local function onAuctionOfflineSetGood(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR(), goods = {}, awards = {}})
        return
    end
    local store = offlineStore(acc)
    local oldTotal = offlineTotalLocked(store)
    local nextStore = {}
    local outGoods = {}
    for _, g in ipairs(msg.goods or {}) do
        local gid = math.floor(tonumber(g.good_id) or 0)
        local cnt = math.max(math.floor(tonumber(g.cnt) or 0), 0)
        local price = math.max(math.floor(tonumber(g.pay_price) or 0), 0)
        if gid > 0 then
            if cnt > 0 and price > 0 then
                nextStore[tostring(gid)] = {good_id = gid, cnt = cnt, pay_price = price}
            end
            table.insert(outGoods, {good_id = gid, cnt = cnt, pay_price = price})
        end
    end
    local newTotal = offlineTotalLocked(nextStore)
    local diff = newTotal - oldTotal
    if diff > 0 and Inv.getAmount(acc, Inv.TYPE_RESOURCE, MH.COST_TYPE) < diff then
        r:reply(id, {ret = ERR(), goods = {}, awards = {}})
        return
    end
    local op = Inv.newOp(acc)
    local awards = {}
    if diff > 0 then
        Inv.cost(acc, op, Inv.TYPE_RESOURCE, MH.COST_TYPE, diff)
        Inv.flush(r, op)
    elseif diff < 0 then
        local refund = -diff
        awards = {{type = Inv.TYPE_RESOURCE, value = MH.COST_TYPE, size = refund}}
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
    end
    acc.modules.auction_offline = nextStore
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), goods = outGoods, awards = awards})
end

local function onAuctionOfflineUpdateGood(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    local g = type(msg.good) == "table" and msg.good or nil
    local gid = g and math.floor(tonumber(g.good_id) or 0) or 0
    if not acc or gid <= 0 then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    local cnt = math.max(math.floor(tonumber(g.cnt) or 0), 0)
    local price = math.max(math.floor(tonumber(g.pay_price) or 0), 0)
    local store = offlineStore(acc)
    local key = tostring(gid)
    local old = store[key]
    local oldCost = old and (math.max(tonumber(old.cnt) or 0, 0) * math.max(tonumber(old.pay_price) or 0, 0)) or 0
    local newCost = (cnt > 0 and price > 0) and (cnt * price) or 0
    local diff = newCost - oldCost
    if diff > 0 and Inv.getAmount(acc, Inv.TYPE_RESOURCE, MH.COST_TYPE) < diff then
        r:reply(id, {ret = ERR(), awards = {}})
        return
    end
    local op = Inv.newOp(acc)
    local awards = {}
    if diff > 0 then
        Inv.cost(acc, op, Inv.TYPE_RESOURCE, MH.COST_TYPE, diff)
        Inv.flush(r, op)
    elseif diff < 0 then
        awards = {{type = Inv.TYPE_RESOURCE, value = MH.COST_TYPE, size = -diff}}
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
    end
    local outGood = {good_id = gid, cnt = cnt, pay_price = price}
    if cnt > 0 and price > 0 then
        store[key] = outGood
    else
        store[key] = nil
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), good = outGood, awards = awards})
end

local function onAuctionOfflineDeleteGood(r, id, msg)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = ERR(), ids = {}, awards = {}})
        return
    end
    local store = offlineStore(acc)
    local deleted, refund = {}, 0
    for _, rawId in ipairs(msg.ids or {}) do
        local gid = math.floor(tonumber(rawId) or 0)
        if gid > 0 then
            local key = tostring(gid)
            local old = store[key]
            if old then
                refund = refund + math.max(tonumber(old.cnt) or 0, 0) * math.max(tonumber(old.pay_price) or 0, 0)
                store[key] = nil
            end
            table.insert(deleted, gid)
        end
    end
    local awards = {}
    if refund > 0 then
        local op = Inv.newOp(acc)
        awards = {{type = Inv.TYPE_RESOURCE, value = MH.COST_TYPE, size = refund}}
        Inv.addAwards(acc, op, awards)
        Inv.flush(r, op)
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = OK(), ids = deleted, awards = awards})
end

-- =============================================================================
-- PLAN FIX 13 & 21: Sistem Mail Harian Wajib (Min. 3 Mail/Hari + Overflow + Tips 202)
-- =============================================================================
MH.DAILY_VOUCHER_USD = 100
MH.DAILY_GACHA_JADE  = 500

local DAILY_RANDOM_TITLES = {
    "Bingkisan Istana Langit",
    "Temuan Patroli Gunung Huaguo",
    "Kiriman Perbekalan Travel God",
    "Harta Karun Awan Barat",
    "Persembahan Lembah Teratai",
    "Titipan Biksu Tang",
    "Bekal Ekspedisi Tiga Alam",
    "Karunia Kuil Awan Suci",
}

-- 15 item terverifikasi dari app/config/item.lua & app/config/resource.lua (0 item deprecated)
local DAILY_RANDOM_POOL = {
    {type = 5, value = 2,  min = 300, max = 700},       -- Ingot (元宝)
    {type = 5, value = 3,  silver_lv = true},           -- Silver (银两, skala level)
    {type = 6, value = 1,  min = 2,   max = 4},         -- Pil Stamina / Ginseng (人参)
    {type = 6, value = 2,  min = 2,   max = 4},         -- Pil Vigor / Lingzhi (灵芝)
    {type = 6, value = 3,  min = 150, max = 350},       -- Kitab Tanpa Kata / Breakthrough Pill (无字天书)
    {type = 6, value = 5,  min = 5,   max = 12},        -- Refresh Token (刷新令)
    {type = 6, value = 12, min = 20,  max = 40},        -- Mid Refine Stone (中级精炼石)
    {type = 6, value = 13, min = 15,  max = 30},        -- High Refine Stone (高级精炼石)
    {type = 6, value = 14, min = 10,  max = 20},        -- Rare Refine Stone (稀有精炼石)
    {type = 6, value = 18, min = 25,  max = 60},        -- Equipment Essence (装备精华)
    {type = 6, value = 19, min = 15,  max = 35},        -- Artifact Advance Stone (法宝进阶石)
    {type = 6, value = 20, min = 3,   max = 6},         -- Treasure Hunt Chest (探宝宝箱)
    {type = 6, value = 21, min = 2,   max = 5},         -- Golden Chest (黄金宝箱)
    {type = 5, value = 10, min = 600, max = 1500},      -- Black Iron / God Equip Coin (玄铁)
    {type = 5, value = 9,  min = 600, max = 1500},      -- Prestige / Arena Coin (威望)
}

local function makeRng(seed)
    local s = math.abs(math.floor(tonumber(seed) or 1)) % 2147483647
    if s == 0 then s = 13579 end
    return function()
        s = (s * 48271) % 2147483647
        return s / 2147483647
    end
end

local function randInt(rng, lo, hi)
    lo = math.floor(lo)
    hi = math.floor(hi)
    if hi <= lo then return lo end
    return lo + math.floor(rng() * (hi - lo + 1))
end

local function pickKey(indices)
    local copy = {}
    for i, v in ipairs(indices or {}) do copy[i] = tonumber(v) or 0 end
    table.sort(copy)
    return table.concat(copy, ",")
end

local function hasOrangeOrBetterEquip(acc)
    local eqMod = acc.modules and acc.modules.equipments
    local list = eqMod and eqMod.list
    if type(list) ~= "table" or next(list) == nil then
        return false
    end
    local eqCfg = safeRequire("app.config.equipment")
    if not eqCfg then
        return false
    end
    for _, e in pairs(list) do
        local bid = tonumber(e.base_id)
        if bid then
            local ok, color = pcall(function()
                local row = eqCfg.get(bid)
                return row and row.color or 0
            end)
            if ok and (tonumber(color) or 0) >= 5 then
                return true
            end
        end
    end
    return false
end

local function dailyMailState(acc)
    acc.modules = acc.modules or {}
    local dm = acc.modules.daily_mail
    if type(dm) ~= "table" then
        dm = {last_day = 0, equip_tip_sent = false, last_picks = {}}
        acc.modules.daily_mail = dm
    end
    if type(dm.last_picks) ~= "table" then
        dm.last_picks = {}
    end
    return dm
end

local function sendOrMergeOverflowMail(acc, newAwards, silent)
    if type(newAwards) ~= "table" or #newAwards == 0 then
        return false
    end
    -- Anti-spam guard: maksimal 1 mail overflow (mid=3301) yang belum diklaim pada saat bersamaan
    for _, existing in ipairs(Mail.list(acc)) do
        if not existing.deal and existing.mid == Mail.MID_OVERFLOW then
            local combined = {}
            for _, a in ipairs(existing.awards or {}) do
                table.insert(combined, a)
            end
            for _, a in ipairs(newAwards) do
                table.insert(combined, a)
            end
            existing.awards = mergeAwards(combined)
            existing.time = now(acc.server_id)
            G_OfflineDB:markServerDirty(acc.server_id)
            return false
        end
    end
    Mail.send(acc, {
        mid = Mail.MID_OVERFLOW,
        awards = newAwards,
        silent = silent,
    })
    return true
end

function MH.ensureDailyMails(acc, opts)
    if not acc then return 0 end
    local silent = opts and opts.silent == true
    local dm = dailyMailState(acc)
    local day = today(acc.server_id)
    local lv = math.max(tonumber(acc.role and acc.role.level) or 1, 1)
    local sent = 0

    if day > (tonumber(dm.last_day) or 0) then
        -- Mail #1: Hadiah AFK & Penggantian Resource Berlebih (mid = 3301 resmi)
        local sec = G_OfflineDB:takeStaminaBank(acc)
        local afkSec = G_OfflineDB:takeAfkBank(acc)
        local afkHours = math.max(afkSec, sec) / 3600
        local offlineVit = math.floor(sec / 360)
        local offlineSpi = math.floor(sec / 1800)
        local vit = math.min(math.max(offlineVit, 120), 960)
        local spi = math.min(math.max(offlineSpi, 30), 192)
        local mult = math.max(1, math.min(afkHours / 8, 3))
        local silver = math.floor((20000 + lv * 3000) * mult)
        local ingot = 150 + math.min(lv * 5, 350)
        if sendOrMergeOverflowMail(acc, {
            {type = Inv.TYPE_RESOURCE, value = Inv.RES_VIT,    size = vit},
            {type = Inv.TYPE_RESOURCE, value = Inv.RES_SPIRIT, size = spi},
            {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD,   size = silver},
            {type = Inv.TYPE_RESOURCE, value = 2,              size = ingot},
        }, silent) then
            sent = sent + 1
        end

        -- Mail #2: Bekal Harian Guardian: 500 Thousand Jade + $100 Saldo Voucher Top-Up (PLAN FIX 21)
        Mail.send(acc, {
            mid = Mail.MID_GM,
            title = "Bekal Harian Guardian (Hari ke-" .. tostring(day) .. ")",
            content = "Salam Guardian! Berikut jatah harian Anda: 500x Thousand Jade (Bahan Gacha Lanjutan) dan +$100 Saldo Voucher Top-Up (Dollar) yang langsung masuk ke saldo Top-Up saat surat ini diklaim!",
            awards = {
                {type = Inv.TYPE_ITEM, value = 7, size = MH.DAILY_GACHA_JADE},
            },
            voucher_usd = MH.DAILY_VOUCHER_USD,
            silent = silent,
        })
        sent = sent + 1

        -- Mail #3: Paket Perintilan Harian Acak (4 item unik berbeda dari hari kemarin)
        local prevKey = pickKey(dm.last_picks)
        local seedBase = (tonumber(acc.uid) or 1) * 7919 + day * 104729 + (os.time() % 100003)
        local rng = makeRng(seedBase)
        local chosen = nil
        for attempt = 1, 12 do
            local used, picks = {}, {}
            while #picks < 4 do
                local idx = randInt(rng, 1, #DAILY_RANDOM_POOL)
                if not used[idx] then
                    used[idx] = true
                    table.insert(picks, idx)
                end
            end
            if pickKey(picks) ~= prevKey or attempt == 12 then
                chosen = picks
                break
            end
        end
        -- Jaminan ekstra bila RNG kebetulan memilih set sama
        if pickKey(chosen) == prevKey then
            local used = {}
            for _, idx in ipairs(chosen) do used[idx] = true end
            for cand = 1, #DAILY_RANDOM_POOL do
                if not used[cand] then
                    chosen[4] = cand
                    break
                end
            end
        end
        local randAwards = {}
        for _, idx in ipairs(chosen) do
            local entry = DAILY_RANDOM_POOL[idx]
            local size
            if entry.silver_lv then
                local baseS = 50000 + lv * 4000
                size = randInt(rng, baseS, baseS * 2)
            else
                size = randInt(rng, entry.min, entry.max)
            end
            table.insert(randAwards, {type = entry.type, value = entry.value, size = size})
        end
        local titleIdx = ((day + randInt(rng, 0, #DAILY_RANDOM_TITLES - 1)) % #DAILY_RANDOM_TITLES) + 1
        local randTitle = DAILY_RANDOM_TITLES[titleIdx] .. " (Hari ke-" .. tostring(day) .. ")"
        Mail.send(acc, {
            mid = Mail.MID_GM,
            title = randTitle,
            content = "Guardian, berikut bingkisan perintilan harian acak yang berbeda setiap hari untuk menemani perjalanan Anda ke Barat. Silakan diklaim!",
            awards = randAwards,
            silent = silent,
        })
        dm.last_picks = chosen
        dm.last_day = day
        sent = sent + 1
    else
        -- Bonus Mail Overflow Real-Time: login ulang di hari sama setelah offline >= 1 jam
        G_OfflineDB:settleOfflineBank(acc)
        if (acc.stamina_bank_seconds or 0) >= 3600 then
            local sec = G_OfflineDB:takeStaminaBank(acc)
            local vit = math.min(math.floor(sec / 360), 960)
            local spi = math.min(math.floor(sec / 1800), 192)
            local ovAwards = {}
            if vit > 0 then
                table.insert(ovAwards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_VIT, size = vit})
            end
            if spi > 0 then
                table.insert(ovAwards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_SPIRIT, size = spi})
            end
            if #ovAwards > 0 then
                if sendOrMergeOverflowMail(acc, ovAwards, silent) then
                    sent = sent + 1
                end
            end
        end
    end

    -- Bonus Mail Panduan Resmi mid = 202 (Tips Kultivasi) 1x saat punya Equip Oranye+ atau Lv.8+
    if not dm.equip_tip_sent and (lv >= 8 or hasOrangeOrBetterEquip(acc)) then
        dm.equip_tip_sent = true
        local pname = (acc.name and acc.name ~= "") and acc.name or "Guardian"
        Mail.send(acc, {
            mid = Mail.MID_GUIDE_EQUIP,
            params = {name = pname},
            awards = {
                {type = Inv.TYPE_ITEM, value = 11, size = 10},
                {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000},
            },
            silent = silent,
        })
        sent = sent + 1
    end

    if sent > 0 then
        G_OfflineDB:markServerDirty(acc.server_id)
    end
    return sent
end

-- =============================================================================
-- Login & registrasi
-- =============================================================================
function MH.pushInitialData(r, acc)
    MH.ensureDailyMails(acc, {silent = true})
    ensureDailyGuildAuction(acc)
    ensureDailyWorldAuction(acc)
    tick(acc.server_id)
    local rawList = Mail.list(acc)
    local list = {}
    local fullMails = {}
    local last = 0
    for _, mail in ipairs(rawList) do
        table.insert(list, Mail.buildSimple(mail))
        table.insert(fullMails, Mail.build(mail))
        if mail.read and mail.id > last then last = mail.id end
    end
    r:push(MessageIDConst.ID_S2C_SendSimpleMail, {mails = list, last_mail_id = last}, {silent = true})
    if MessageIDConst.ID_S2C_GetMail then
        r:push(MessageIDConst.ID_S2C_GetMail, {ret = OK(), mails = fullMails}, {silent = true})
    end
end

function MH.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_GetMail", onGetMail)
    reg("ID_C2S_ProcessMail", onProcessMail)
    reg("ID_C2S_ProcessAllMail", onProcessAllMail)
    reg("ID_C2S_DelAllMail", onDelAllMail)
    reg("ID_C2S_Mail", onSendMail)
    reg("ID_C2S_GetAuctionInfo", onGetAuctionInfo)
    reg("ID_C2S_GetAllAuctionInfo", onGetAllAuctionInfo)
    reg("ID_C2S_Auction", onAuction)
    reg("ID_C2S_GetAuctionLog", onGetAuctionLog)
    reg("ID_C2S_MarkAuction", onMarkAuction)
    reg("ID_C2S_AuctionOfflineInfo", onAuctionOfflineInfo)
    reg("ID_C2S_AuctionOfflineSetGood", onAuctionOfflineSetGood)
    reg("ID_C2S_AuctionOfflineUpdateGood", onAuctionOfflineUpdateGood)
    reg("ID_C2S_AuctionOfflineDeleteGood", onAuctionOfflineDeleteGood)
end

return MailAndAuctionHandler
