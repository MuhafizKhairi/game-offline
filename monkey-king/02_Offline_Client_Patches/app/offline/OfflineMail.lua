-- =============================================================================
-- OfflineMail.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_5 / Plan 15 : Kotak Surat per akun (acc.modules.mail) + API kirim mail
--
-- Pemakaian (dari handler mana pun):
--   local Mail = require("app.offline.OfflineMail")
--   Mail.send(acc, {title = "Hadiah", content = "Isi", awards = {{type=5,value=1,size=100}}})
--   Mail.send(acc, {mid = 2, params = {rank = 15}, awards = {...}})      -- template config mail
--
-- Template (app/config/mail.lua) yang dipakai:
--   mid 1  (#title#/#content#, berhadiah)  -> judul/isi bebas. Client men-decode nilai
--          KvPair mid 1 & 23 sebagai JSON multi-bahasa -> dikirim {"en":..,"zh":..,..}
--   mid 2  Arena harian (#rank#) | mid 14 lelang menang | mid 15 lelang refund (#name#)
--   mid 16 dividen lelang (#name#) | mid 102 mail guild (#content#)
-- Maks 50 mail per akun (MailConst.MAIL_MAX_COUNT): mail terlama yang sudah diproses
-- dibuang lebih dulu. Mail kedaluwarsa setelah 15 hari (del_time).
-- Award type 32 (Title / honor_title) disimpan di acc.modules.titles (sistem tampilan
-- Title belum di-handle -> Batch berikutnya).
-- =============================================================================

local OfflineMail = {}

OfflineMail.MAX_COUNT   = 50
OfflineMail.EXPIRE_DAYS = 15
OfflineMail.MID_GM      = 1
OfflineMail.MID_ARENA   = 2
OfflineMail.MID_AUCTION_WIN    = 14
OfflineMail.MID_AUCTION_REFUND = 15
OfflineMail.MID_AUCTION_BONUS  = 16
OfflineMail.MID_GUILD       = 102
OfflineMail.MID_GUIDE_EQUIP = 202    -- Tips Kultivasi (panduan enhance equipment Oranye+)
OfflineMail.MID_OPEN_COMP   = 1416   -- Kompensasi Pembukaan Server
OfflineMail.MID_OVERFLOW    = 3301   -- Penggantian Resource Berlebih (AFK Stamina/Vigor)
OfflineMail.TYPE_TITLE      = 32

local JSON_MIDS = {[1] = true, [23] = true}
local LANG_KEYS = {"zh", "cn", "id", "ids", "en", "th", "vn", "tw", "kr", "jp"}

local function now(acc)
    return G_OfflineDB:getServerTime(acc.server_id)
end

local function box(acc)
    acc.modules = acc.modules or {}
    local m = acc.modules.mail
    if type(m) ~= "table" then
        m = {}
        acc.modules.mail = m
    end
    m.list = m.list or {}
    m.seq = m.seq or 0
    return m
end

local function encodeJson(t)
    local enc = json and json.encode
    if enc then
        local ok, s = pcall(enc, t)
        if ok and type(s) == "string" then
            return s
        end
    end
    -- cadangan manual (hanya string)
    local parts = {}
    for k, v in pairs(t) do
        table.insert(parts, string.format("%q:%q", tostring(k), tostring(v)))
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

-- nilai multi-bahasa untuk template JSON (mid 1/23)
local function multiLang(text)
    local s = tostring(text or "")
    if string.sub(s, 1, 1) == "{" then
        return s
    end
    local t = {}
    for _, k in ipairs(LANG_KEYS) do
        t[k] = s
    end
    if Lang and type(Lang.lang) == "string" then
        t[Lang.lang == "cn" and "zh" or Lang.lang] = s
    end
    return encodeJson(t)
end

local function kvList(mid, map)
    local list = {}
    local keys = {}
    for k in pairs(map or {}) do
        table.insert(keys, k)
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = tostring(map[k])
        if JSON_MIDS[mid] then
            v = multiLang(v)
        end
        table.insert(list, {key = k, value = v})
    end
    return list
end

local function trim(acc)
    local m = box(acc)
    local t = now(acc)
    for i = #m.list, 1, -1 do
        if (m.list[i].del_time or 0) > 0 and m.list[i].del_time < t then
            table.remove(m.list, i)
        end
    end
    while #m.list > OfflineMail.MAX_COUNT do
        local idx = nil
        for i, mail in ipairs(m.list) do   -- list terurut lama -> baru
            if mail.deal then idx = i break end
        end
        table.remove(m.list, idx or 1)
    end
end

function OfflineMail.buildSimple(mail)
    local title = mail.title or {}
    return {id = mail.id, mid = mail.mid, is_deal = mail.deal == true, mail_title = kvList(mail.mid, title),
            time = mail.time, is_read = mail.read == true, sender_name = ""}
end

function OfflineMail.build(mail)
    return {id = mail.id, sender_id = mail.sender or 0, mid = mail.mid, time = mail.time,
            mail_contents = kvList(mail.mid, mail.content or {}), mail_title = kvList(mail.mid, mail.title or {}),
            sender_name = {}, awards = mail.awards or {}, is_deal = mail.deal == true, is_read = mail.read == true,
            del_time = mail.del_time or 0}
end

-- opts: mid, title, content (string), params (map template), awards, sender, silent
function OfflineMail.send(acc, opts)
    opts = opts or {}
    local m = box(acc)
    m.seq = m.seq + 1
    local mid = opts.mid or OfflineMail.MID_GM
    local title, content = {}, {}
    if mid == OfflineMail.MID_GM or mid == 23 then
        title.title = opts.title or ""
        content.content = opts.content or opts.title or ""
    elseif mid == OfflineMail.MID_GUILD then
        content.content = opts.content or ""
    end
    for k, v in pairs(opts.params or {}) do
        content[k] = v
    end
    local awards = {}
    for i, a in ipairs(opts.awards or {}) do
        awards[i] = {type = a.type, value = a.value, size = a.size}
    end
    local t = now(acc)
    local voucherUsd = tonumber(opts.voucher_usd) or 0
    local mail = {
        id = acc.uid * 100000 + m.seq,
        mid = mid, time = t, title = title, content = content, awards = awards,
        deal = false, read = false, sender = opts.sender or 0,
        del_time = t + OfflineMail.EXPIRE_DAYS * 86400,
    }
    if voucherUsd > 0 then
        mail.voucher_usd = voucherUsd
    end
    table.insert(m.list, mail)
    trim(acc)
    G_OfflineDB:markServerDirty(acc.server_id)
    -- akun aktif -> notifikasi mail baru di client (simple + detail lengkap)
    local r = G_OfflineRouter
    if r and not opts.silent and acc == G_OfflineDB:getCurrentAccount() then
        if MessageIDConst.ID_S2C_AddSimpleMail then
            r:push(MessageIDConst.ID_S2C_AddSimpleMail, {mails = {OfflineMail.buildSimple(mail)}}, {silent = true})
        end
        if MessageIDConst.ID_S2C_GetMail then
            r:push(MessageIDConst.ID_S2C_GetMail, {ret = 1, mails = {OfflineMail.build(mail)}}, {silent = true})
        end
    end
    return mail
end

function OfflineMail.list(acc)
    trim(acc)
    return box(acc).list
end

function OfflineMail.get(acc, id)
    for _, mail in ipairs(box(acc).list) do
        if mail.id == id then
            return mail
        end
    end
    return nil
end

function OfflineMail.remove(acc, id)
    local m = box(acc)
    for i, mail in ipairs(m.list) do
        if mail.id == id then
            table.remove(m.list, i)
            G_OfflineDB:markServerDirty(acc.server_id)
            return true
        end
    end
    return false
end

-- Klaim lampiran: Title (type 32) disimpan sendiri, sisanya lewat OfflineInventory
function OfflineMail.grant(acc, op, awards)
    local Inv = require("app.offline.OfflineInventory")
    for _, a in ipairs(awards or {}) do
        if a.type == OfflineMail.TYPE_TITLE then
            acc.modules.titles = acc.modules.titles or {}
            acc.modules.titles[tostring(a.value)] = {id = a.value, time = now(acc)}
        else
            Inv.add(acc, op, a.type, a.value, a.size)
        end
    end
end

-- PLAN FIX 13: Klaim lampiran mail sekaligus bonus Saldo Voucher Top-Up ($ USD) bila ada
function OfflineMail.grantMail(acc, op, mail)
    if not mail then
        return 0, G_OfflineDB:getVoucherBalance(acc)
    end
    if mail.awards and #mail.awards > 0 then
        OfflineMail.grant(acc, op, mail.awards)
    end
    local vUsd = tonumber(mail.voucher_usd) or 0
    if vUsd > 0 then
        local bal = G_OfflineDB:addVoucher(vUsd, acc)
        return vUsd, bal
    end
    return 0, G_OfflineDB:getVoucherBalance(acc)
end

function OfflineMail.unclaimedCount(acc)
    local n = 0
    for _, mail in ipairs(box(acc).list) do
        if not mail.deal then n = n + 1 end
    end
    return n
end

return OfflineMail
