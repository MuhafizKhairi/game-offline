-- =============================================================================
-- ItemAndCollectionHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_7.5 / Plan 21A : Buka peti/kotak di Tas, gabung pecahan, & pasang/upgrade koleksi
--
-- Protokol:
--   Tas        : C2S_UseItem (30050) / C2S_DropRune (30058) / C2S_SyntheticFragments (30100)
--   Skin       : C2S_EquipSkin / UnlockSkin / UseSkinTicket / HeroSkinAct / GetUnlockSkin
--   Pet        : C2S_PetOnTeam / PetLevelUp / PetStarUp / ActivePetPhoto / FightsSetPet
--   Silkbag    : C2S_EquipSilkbag
--   Mount      : C2S_GetMountInfo (Batch 8) / MountEquipOnTeam / MountEquipOffTeam / MountUsePellets
--   (Batch 8 / Plan 22: EquipSkin juga memperbarui Hero.curskin lewat S2C_OpObject)
--   Battle Soul: C2S_GetBattleSoulInfo / ActiveBattleSoul / UpgradeBattleSoulStar / ActiveBattleSoulPhoto
--
-- Aturan buka item (item.lua, PackageViewConst):
--   item_type 2 / 32 (Peti Pilihan N-pilih-1) : box.lua (box.item_id == item.item_value),
--       baris = msg.box_id, pilihan = msg.idx (1..4) x amount
--   item_type 26 (铭文原胚, C2S_DropRune)      : acak dari semua pilihan box item_value
--   item_type 8 (黄金宝箱)                      : butuh kunci item.key_value (ikut dipotong)
--   item lain dengan drop.lua[item_value]      : isi drop (type 999 = sub-drop) x amount.
--       Item di M.RANDOM_ITEMS (deskripsi CN asli "概率/随机") -> 1 isi acak per buka,
--       selainnya ("内含 ...") -> semua isi. Tipe drop khusus server 995-998 dilewati.
--   item_type 15 (ganti avatar) / 12 (ikon VIP) : dipakai tanpa hadiah.
-- Data koleksi: acc.modules.collection (OfflineInventory) + equip:
--   skin_equip[heroId]=skinId, pet_photos, fight_pets, silkbag_equip["pos:index"]=id,
--   mount_pos[pos]=id, soul_photos.
-- Bonus CP koleksi: M.collectionBonusPct(acc) dipakai HeroAndTeamHandler.recalcPower.
-- =============================================================================

local M = {}

local Inv = require("app.offline.OfflineInventory")

M.SKIP_DROP_TYPES = {[995] = true, [996] = true, [997] = true, [998] = true}
M.PET_EXP_PER_LEVEL = 100        -- EXP pet per level (level x 100)
M.PET_STAR_FRAG = 10             -- pecahan pet per bintang (x bintang berikutnya)
M.PET_MAX_LEVEL = 150
M.MOUNT_PELLET_EXP = 10
M.SOUL_STAR_FRAG = 10            -- pecahan battle soul per bintang (x bintang berikutnya)
M.BONUS_CAP = 15.0
-- PLAN FIX 24: Bobot CP aktivasi Galeri Jenderal urut ketat per grade (Hijau < Biru < Ungu < Oranye < Merah < Emas) + boost 40%
M.HERO_PHOTO_BOOST_MULT = 1.40
M.HERO_PHOTO_GRADE_BASE = {
    [2] = 0.0040, -- Hijau (Common)    -> +0.56%
    [3] = 0.0080, -- Biru (Rare)       -> +1.12%
    [4] = 0.0140, -- Ungu (Epic)       -> +1.96%
    [5] = 0.0250, -- Oranye (Legendary)-> +3.50%
    [6] = 0.0450, -- Merah (Mythic)    -> +6.30%
    [7] = 0.0700, -- Emas (Gold/God)   -> +9.80%
}
M.ITEM_TYPE_BOX = {[2] = true, [32] = true}
M.ITEM_TYPE_NO_AWARD = {[12] = true, [15] = true, [16] = true}
M.RES_DIAMOND = 2                -- 元宝
M.EMPTY_DROP_DIAMOND = 50        -- drop kosong (isi ditentukan server asli): 元宝 x kualitas

-- item drop ber-isi ACAK (dibangkitkan dari deskripsi CN item.lua: 概率/几率/随机 tanpa 内含)
M.RANDOM_ITEMS = {
[21]=1,[191]=1,[1108]=1,[2001]=1,[2005]=1,[2007]=1,[2014]=1,[2015]=1,[2016]=1,[2031]=1,[2032]=1,[2033]=1,
[2034]=1,[2035]=1,[2101]=1,[2104]=1,[4006]=1,[4007]=1,[4008]=1,[4009]=1,[5005]=1,[5101]=1,[9405]=1,[9406]=1,
[9417]=1,[9490]=1,[9491]=1,[10004]=1,[10007]=1,[10009]=1,[13078]=1,[13101]=1,[13201]=1,[14001]=1,[14002]=1,
[14003]=1,[14101]=1,[15001]=1,[15002]=1,[15003]=1,[15004]=1,[15005]=1,[15006]=1,[15007]=1,[15008]=1,[15009]=1,
[15010]=1,[15011]=1,[15012]=1,[200001]=1,[200002]=1,[200006]=1,[200007]=1,[200008]=1,[200009]=1,[310601]=1,
[310602]=1,[310603]=1,[310604]=1,[310605]=1,[310606]=1,[310607]=1,[310608]=1,[310609]=1,[310610]=1,[310611]=1,
[310612]=1,[325070]=1,[330001]=1,[333001]=1,[333002]=1,[333003]=1,[338015]=1,[338016]=1,[338017]=1,[338027]=1,
[338030]=1,[341249]=1,[341441]=1,[341602]=1,[341605]=1,[341606]=1,[341607]=1,[341608]=1,[341621]=1,[342003]=1,
[342041]=1,[342042]=1,[342043]=1,[342044]=1,[390001]=1,[390002]=1,[390003]=1,[390012]=1,[390013]=1,
}

local function log(fmt, ...)
    print("[ItemAndCollection] " .. string.format(fmt, ...))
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

-- RNG deterministik (Park-Miller, aman presisi double Lua 5.1)
local seed = 20250
function M.setSeed(s)
    seed = math.max(math.floor(tonumber(s) or 1) % 2147483647, 1)
end
function M.rand(n)
    seed = (seed * 16807) % 2147483647
    return (seed % math.max(n, 1)) + 1
end

-- gabungkan award sejenis (type+value)
function M.merge(list)
    local out, idx = {}, {}
    for _, a in ipairs(list) do
        if (a.type or 0) > 0 and (a.size or 0) > 0 then
            local k = a.type .. ":" .. a.value
            if idx[k] then
                idx[k].size = idx[k].size + a.size
            else
                idx[k] = {type = a.type, value = a.value, size = a.size}
                table.insert(out, idx[k])
            end
        end
    end
    return out
end

-- =============================================================================
-- Drop / Box
-- =============================================================================
local function dropRow(dropId)
    return cfgGet(cfgModule("drop"), dropId)
end

-- semua isi drop (sub-drop 999 diperluas). flat = true -> daftar pilihan (untuk acak)
function M.dropEntries(dropId, depth, out)
    out = out or {}
    depth = depth or 0
    local d = dropRow(dropId)
    if not d or depth > 6 then
        return out
    end
    for j = 1, 10 do
        local t, v, s = num(d, "type_" .. j), num(d, "value_" .. j), num(d, "size_" .. j)
        if t == 999 then
            M.dropEntries(v, depth + 1, out)
        elseif t > 0 and not M.SKIP_DROP_TYPES[t] and s > 0 then
            table.insert(out, {type = t, value = v, size = s})
        end
    end
    return out
end

-- hadiah membuka drop sebanyak amount
function M.rollDrop(dropId, amount, random)
    local entries = M.dropEntries(dropId)
    local awards = {}
    if #entries == 0 then
        return awards
    end
    if random then
        for _ = 1, amount do
            local e = entries[M.rand(#entries)]
            table.insert(awards, {type = e.type, value = e.value, size = e.size})
        end
    else
        for _, e in ipairs(entries) do
            table.insert(awards, {type = e.type, value = e.value, size = e.size * amount})
        end
    end
    return M.merge(awards)
end

-- baris box.lua untuk item (box.item_id == itemValue)
function M.boxRows(itemValue)
    local mod = cfgModule("box")
    local list = {}
    if mod then
        for i = 1, mod.length() do
            local b = mod.indexOf(i)
            if b.item_id == itemValue then
                table.insert(list, b)
            end
        end
    end
    return list
end

local function boxOption(b, idx)
    local t, v, s = num(b, "type_" .. idx), num(b, "value_" .. idx), num(b, "size_" .. idx)
    if t > 0 and s > 0 then
        return {type = t, value = v, size = s}
    end
    return nil
end

-- return awards | nil, alasan
function M.openItem(acc, op, itemId, amount, opts)
    opts = opts or {}
    amount = math.max(math.floor(tonumber(amount) or 1), 1)
    local cfg = cfgGet(cfgModule("item"), itemId)
    if not cfg then
        return nil, "no_item_cfg"
    end
    if Inv.getItem(acc, itemId) < amount then
        return nil, "not_enough"
    end
    local itype, ivalue = num(cfg, "item_type"), num(cfg, "item_value")
    local awards
    if M.ITEM_TYPE_BOX[itype] then
        local rows = M.boxRows(ivalue)
        local row = nil
        local boxId = tonumber(opts.box_id) or 0
        for _, b in ipairs(rows) do
            if b.id == boxId then
                row = b
            end
        end
        row = row or rows[1]
        local opt = row and boxOption(row, math.max(tonumber(opts.idx) or 1, 1))
        if not opt then
            return nil, "bad_choice"
        end
        awards = {{type = opt.type, value = opt.value, size = opt.size * amount}}
    elseif itype == 26 then
        local opts2 = {}
        for _, b in ipairs(M.boxRows(ivalue)) do
            for i = 1, 4 do
                local o = boxOption(b, i)
                if o then
                    table.insert(opts2, o)
                end
            end
        end
        if #opts2 == 0 then
            return nil, "no_rune"
        end
        awards = {}
        for _ = 1, amount do
            local o = opts2[M.rand(#opts2)]
            table.insert(awards, {type = o.type, value = o.value, size = o.size})
        end
        awards = M.merge(awards)
    elseif M.ITEM_TYPE_NO_AWARD[itype] then
        awards = {}
    else
        if itype == 8 then
            local key = tonumber(field(cfg, "key_value", "")) or 0
            if key > 0 then
                if Inv.getItem(acc, key) < amount then
                    return nil, "no_key"
                end
                Inv.cost(acc, op, Inv.TYPE_ITEM, key, amount)
            end
        end
        if not dropRow(ivalue) then
            return nil, "not_usable"
        end
        awards = M.rollDrop(ivalue, amount, M.RANDOM_ITEMS[itemId] ~= nil)
        if #awards == 0 then
            -- isi ditentukan server asli (drop kosong di client, mis. 黄金宝箱 21) -> nilai
            -- daur ulang item, atau 元宝 sebanding kualitas item
            local rt, rv, rs = num(cfg, "recycle_type"), num(cfg, "recycle_value"), num(cfg, "recycle_size")
            if rt > 0 and rs > 0 then
                awards = {{type = rt, value = rv, size = rs * amount}}
            else
                awards = {{type = Inv.TYPE_RESOURCE, value = M.RES_DIAMOND, size = M.EMPTY_DROP_DIAMOND
                           * math.max(num(cfg, "color"), 1) * amount}}
            end
        end
    end
    Inv.cost(acc, op, Inv.TYPE_ITEM, itemId, amount)
    Inv.addAwards(acc, op, awards)
    return awards
end

local function onUseItem(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local itemId = tonumber(msg.id) or 0
    local amount = math.max(tonumber(msg.amount) or 1, 1)
    local op = Inv.newOp(acc)
    local awards, why = M.openItem(acc, op, itemId, amount, {box_id = msg.box_id, idx = msg.idx})
    if not awards then
        log("UseItem %d x%d ditolak: %s", itemId, amount, tostring(why))
        r:reply(id, {ret = RET().RET_ERROR, id = itemId, amount = amount})
        return
    end
    Inv.flush(r, op)
    r:reply(id, {ret = RET().RET_OK, id = itemId, amount = amount, awards = awards,
                 target = tonumber(msg.target) or 0, hero_id = tonumber(msg.hero_id) or 0})
    save(acc)
end

local function onDropRune(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local itemId = tonumber(msg.item) or 0
    local times = math.max(tonumber(msg.drop_times) or 1, 1)
    local op = Inv.newOp(acc)
    local awards = M.openItem(acc, op, itemId, times, {})
    if not awards then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    Inv.flush(r, op)
    r:reply(id, {ret = RET().RET_OK, awards = awards})
    save(acc)
end

-- =============================================================================
-- Gabung pecahan (fragment.lua: comp_type / comp_value / fragment_num)
-- =============================================================================
function M.synthesize(acc, op, fragId, wanted)
    local cfg = cfgGet(cfgModule("fragment"), fragId)
    if not cfg then
        return nil, "no_cfg"
    end
    local per = math.max(num(cfg, "fragment_num"), 1)
    local have = Inv.getFragment(acc, fragId)
    local maxN = math.floor(have / per)
    local count = math.floor(tonumber(wanted) or 0)
    if count <= 0 or count > maxN then
        count = maxN
    end
    if count <= 0 then
        return nil, "not_enough"
    end
    local ctype, cvalue = num(cfg, "comp_type"), num(cfg, "comp_value")
    if ctype == Inv.TYPE_HERO then
        if Inv.hasHeroBaseId(acc, cvalue) then
            return nil, "owned"
        end
        count = 1
    elseif ctype == Inv.TYPE_BATTLE_SOUL then
        local c = Inv.collection(acc)
        if c.souls[tostring(cvalue)] then
            return nil, "owned"
        end
        count = 1
    end
    Inv.cost(acc, op, Inv.TYPE_FRAGMENT, fragId, count * per)
    local awards = {{type = ctype, value = cvalue, size = count}}
    Inv.addAwards(acc, op, awards)
    return awards, count
end

local function onSyntheticFragments(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local fragId = tonumber(msg.id) or 0
    local op = Inv.newOp(acc)
    local awards, count = M.synthesize(acc, op, fragId, msg.num)
    if not awards then
        r:reply(id, {ret = RET().RET_ERROR, id = fragId, num = tonumber(msg.num) or 0})
        return
    end
    Inv.flush(r, op)
    local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okH and HT.syncPower then
        pcall(HT.syncPower, r, acc, nil)
    end
    r:reply(id, {ret = RET().RET_OK, id = fragId, num = count, awards = awards})
    save(acc)
end

-- =============================================================================
-- Skin
-- =============================================================================
local function col(acc)
    local c = Inv.collection(acc)
    c.skin_equip = c.skin_equip or {}
    c.pet_photos = c.pet_photos or {}
    c.fight_pets = c.fight_pets or {}
    c.silkbag_equip = c.silkbag_equip or {}
    c.mount_pos = c.mount_pos or {}
    c.soul_photos = c.soul_photos or {}
    -- PLAN FIX 11: Item Log (HandBook) persisten
    c.res_photo_history = c.res_photo_history or {}
    c.hero_photo = c.hero_photo or {}
    c.picture_seen = c.picture_seen or {}
    c.picture_unlocked = c.picture_unlocked or {}
    c.favor_video_pictures = c.favor_video_pictures or {}
    c.skillbag_resonance = c.skillbag_resonance or {}
    return c
end
M.col = col

local function skinCfg(skinId)
    return cfgGet(cfgModule("hero_skin"), skinId)
end

local function onEquipSkin(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local heroId, skinId = tonumber(msg.hero_id) or 0, tonumber(msg.skin_id) or 0
    local c = col(acc)
    local cfg = skinCfg(skinId)
    -- skin default (hero_base ~= 2 / tidak perlu dibeli) selalu boleh = lepas skin
    local isDefault = cfg and num(cfg, "item_id") == 0 and num(cfg, "if_sell") == 0
    if skinId ~= 0 and not c.skins[tostring(skinId)] and not isDefault then
        r:reply(id, {ret = RET().RET_ERROR, hero_id = heroId, skin_id = skinId})
        return
    end
    c.skin_equip[tostring(heroId)] = skinId
    -- Batch 8 / Plan 22: hero_id = base_id (HeroSkinView). UI membaca Hero.curskin, jadi
    -- semua hero ber-base_id ini diperbarui lewat S2C_OpObject sebelum balasan EquipSkin.
    local op = Inv.newOp(acc)
    Inv.applyHeroSkin(acc, op, heroId, skinId)
    Inv.flush(r, op)
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, hero_id = heroId, skin_id = skinId})
    save(acc)
end

local function onUnlockSkin(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local heroId, skinId = tonumber(msg.hero_id) or 0, tonumber(msg.skin_id) or 0
    local s = col(acc).skins[tostring(skinId)]
    if not s then
        r:reply(id, {ret = RET().RET_ERROR, hero_id = heroId, skin_id = skinId})
        return
    end
    s.is_unlock = true
    local op = Inv.newOp(acc)
    Inv.touchCollection(acc, op, "skin", skinId)
    Inv.flush(r, op)
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, hero_id = heroId, skin_id = skinId})
    save(acc)
end

-- beli skin dari shop_fix memakai tiket skin (hero_skin.item_id)
function M.useSkinTicket(acc, op, shopId, goodsId, count)
    count = math.max(math.floor(tonumber(count) or 1), 1)
    local g = cfgGet(cfgModule("shop_fix"), goodsId)
    if not g or num(g, "type") ~= Inv.TYPE_HERO_SKIN then
        return nil, "no_goods"
    end
    local skinId = num(g, "value")
    local sc = skinCfg(skinId)
    local ticket = num(sc, "item_id")
    local need = 1
    for i = 1, 4 do
        if num(g, "price" .. i .. "_type") == Inv.TYPE_ITEM and num(g, "price" .. i .. "_value") == ticket then
            need = math.max(num(g, "price" .. i .. "_size"), 1)
        end
    end
    if col(acc).skins[tostring(skinId)] then
        return nil, "owned"
    end
    if ticket <= 0 or Inv.getItem(acc, ticket) < need then
        return nil, "no_ticket"
    end
    Inv.cost(acc, op, Inv.TYPE_ITEM, ticket, need)
    local awards = {{type = Inv.TYPE_HERO_SKIN, value = skinId, size = 1}}
    Inv.addAwards(acc, op, awards)
    local okS, SH = pcall(require, "app.offline.handlers.ShopHandler")
    if okS and SH and SH.addFixBuyCount then
        pcall(SH.addFixBuyCount, acc, shopId, goodsId, 1)
    end
    return awards
end

local function onUseSkinTicket(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local op = Inv.newOp(acc)
    local shopId, goodsId = tonumber(msg.shop_id) or 0, tonumber(msg.goods_id) or 0
    local awards = M.useSkinTicket(acc, op, shopId, goodsId, msg.buy_count)
    if not awards then
        r:reply(id, {ret = RET().RET_ERROR, shop_id = shopId, goods_id = goodsId, buy_count = tonumber(msg.buy_count) or 0})
        return
    end
    Inv.flush(r, op)
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, shop_id = shopId, goods_id = goodsId, buy_count = 1, awards = awards})
    save(acc)
end

local function onHeroSkinAct(r, id, msg)
    local skinId = math.floor(tonumber(msg.skin_id) or 0)
    local skinCfg = cfgGet(cfgModule("hero_skin"), skinId)
    local heroBaseId = num(skinCfg, "hero_id")
    if heroBaseId <= 0 then
        heroBaseId = skinId
    end
    local actId = num(skinCfg, "hero_act_id")
    if actId <= 0 and skinCfg then
        local resCfg = cfgGet(cfgModule("hero_res"), num(skinCfg, "res_id"))
        actId = num(resCfg, "hero_act")
    end
    if actId <= 0 then
        actId = heroBaseId
    end
    local act = cfgGet(cfgModule("hero_act"), actId) or cfgGet(cfgModule("hero_act"), heroBaseId)

    local okB, BB = pcall(require, "app.offline.OfflineBattleBuilder")
    if not okB or not BB or not BB.fightAndStore then
        r:reply(id, {ret = RET().RET_ERROR, skin_id = skinId, battle_report_id = 0})
        return
    end

    local attTeam = act and BB.makeMonsterTeam(num(act, "attack_id"), {power_scale = 3.0}) or nil
    if not attTeam or #(attTeam.units or {}) == 0 then
        attTeam = {
            name = "",
            base_id = heroBaseId,
            power = 50000,
            officer_level = 0,
            is_user = false,
            uid = 0,
            units = {{
                base_id = heroBaseId,
                monster_id = 0,
                level = 80,
                rank_lv = 5,
                star = 3,
                limit_lv = 0,
                power = 50000,
                pos = 5,
                is_leader = false,
                skin_id = skinId,
                start_anger = BB.ANGER_MAX,
            }},
        }
    else
        -- Pasang skin_id & start_anger penuh pada hero target (monster_id=0 agar ReportTool tidak menimpa skin_id!)
        local matched = false
        for _, u in ipairs(attTeam.units) do
            if u.base_id == heroBaseId then
                u.skin_id = skinId
                u.monster_id = 0
                u.start_anger = BB.ANGER_MAX
                matched = true
            else
                u.start_anger = u.start_anger or BB.ANGER_START
            end
        end
        if not matched and attTeam.units[1] then
            attTeam.units[1].base_id = heroBaseId
            attTeam.units[1].skin_id = skinId
            attTeam.units[1].monster_id = 0
            attTeam.units[1].start_anger = BB.ANGER_MAX
        end
    end

    local defTeam = act and BB.makeMonsterTeam(num(act, "defense_id"), {power_scale = 0.4}) or nil
    if not defTeam or #(defTeam.units or {}) == 0 then
        defTeam = {
            name = "",
            base_id = 1401,
            power = 10000,
            officer_level = 0,
            is_user = false,
            uid = 0,
            units = {{
                base_id = 1401,
                monster_id = 0,
                level = 20,
                rank_lv = 0,
                star = 0,
                limit_lv = 0,
                power = 10000,
                pos = 5,
                is_leader = false,
            }},
        }
    end

    local reportId = BB.fightAndStore({
        attacker = attTeam,
        defender = defTeam,
        max_round = 3,
        first_order = 1,
        demo = true,
    })
    r:reply(id, {ret = RET().RET_OK, skin_id = skinId, battle_report_id = reportId})
end

-- =============================================================================
-- Pet
-- =============================================================================
local function getPet(acc, petId)
    return col(acc).pets[tostring(petId)]
end

local function petStarCfg(baseId, star)
    return cfgGet(cfgModule("pet_star"), baseId, star)
end

local function petLevelCap(p)
    local sc = petStarCfg(p.base_id, p.star or 0)
    local cap = num(sc, "lv_limt")
    return cap > 0 and cap or M.PET_MAX_LEVEL
end

local function onPetOnTeam(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local petId, pos = tonumber(msg.pet_id) or 0, tonumber(msg.pos) or 0
    local p = getPet(acc, petId)
    if not p then
        r:reply(id, {ret = RET().RET_ERROR, pet_id = petId, pos = pos})
        return
    end
    local op = Inv.newOp(acc)
    for _, other in pairs(col(acc).pets) do
        if other.id ~= petId and (other.team or 0) > 0 and (other.position or 0) == pos and pos > 0 then
            other.team, other.position = 0, 0
            Inv.touchCollection(acc, op, "pet", other.id)
        end
    end
    p.team = pos > 0 and 1 or 0
    p.position = pos
    Inv.touchCollection(acc, op, "pet", petId)
    Inv.flush(r, op)
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, pet_id = petId, pos = pos})
    save(acc)
end

local function itemPetExp(itemId)
    local cfg = cfgGet(cfgModule("item"), itemId)
    local v = num(cfg, "item_value")
    return v > 0 and v or M.PET_EXP_PER_LEVEL
end

function M.petAddExp(p, exp)
    p.exp = (p.exp or 0) + exp
    local cap = petLevelCap(p)
    while p.level < cap and p.exp >= M.PET_EXP_PER_LEVEL * p.level do
        p.exp = p.exp - M.PET_EXP_PER_LEVEL * p.level
        p.level = p.level + 1
    end
    if p.level >= cap then
        p.exp = math.min(p.exp, M.PET_EXP_PER_LEVEL * p.level)
    end
end

local function onPetLevelUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local petId = tonumber(msg.pet_id) or 0
    local p = getPet(acc, petId)
    local mats = msg.materials or {}
    local ok = p ~= nil and #mats > 0
    for _, m in ipairs(mats) do
        if Inv.getItem(acc, tonumber(m.id) or 0) < (tonumber(m.num) or 0) then
            ok = false
        end
    end
    if not ok or (p.level or 1) >= petLevelCap(p) then
        r:reply(id, {ret = RET().RET_ERROR, pet_id = petId, materials = {}})
        return
    end
    local op = Inv.newOp(acc)
    local used = {}
    for _, m in ipairs(mats) do
        local n = tonumber(m.num) or 0
        if n > 0 then
            Inv.cost(acc, op, Inv.TYPE_ITEM, m.id, n)
            M.petAddExp(p, itemPetExp(m.id) * n)
            table.insert(used, {id = tonumber(m.id), num = n})
        end
    end
    Inv.touchCollection(acc, op, "pet", petId)
    Inv.flush(r, op)
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, pet_id = petId, materials = used})
    save(acc)
end

function M.petStarCost(p)
    local pc = cfgGet(cfgModule("pet"), p.base_id)
    return num(pc, "fragment_id"), M.PET_STAR_FRAG * ((p.star or 0) + 1), num(pc, "star_max")
end

local function onPetStarUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local petId = tonumber(msg.pet_id) or 0
    local p = getPet(acc, petId)
    local frag, need, maxStar = 0, 0, 0
    if p then
        frag, need, maxStar = M.petStarCost(p)
    end
    if not p or frag <= 0 or Inv.getFragment(acc, frag) < need or (maxStar > 0 and (p.star or 0) >= maxStar) then
        r:reply(id, {ret = RET().RET_ERROR, pet_id = petId})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_FRAGMENT, frag, need)
    p.star = (p.star or 0) + 1
    Inv.touchCollection(acc, op, "pet", petId)
    Inv.flush(r, op)
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, pet_id = petId})
    save(acc)
end

local function onActivePetPhoto(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local pid = tonumber(msg.id) or 0
    col(acc).pet_photos[tostring(pid)] = true
    r:reply(id, {ret = RET().RET_OK, id = pid})
    save(acc)
end

local function onFightsSetPet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local list = {}
    for _, v in ipairs(msg.pets or {}) do
        table.insert(list, tonumber(v) or 0)
    end
    col(acc).fight_pets = list
    r:reply(id, {ret = RET().RET_OK, pets = list})
    save(acc)
end

-- =============================================================================
-- Silkbag
-- =============================================================================
local function onEquipSilkbag(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local pos, index, sid = tonumber(msg.pos) or 0, tonumber(msg.index) or 0, tonumber(msg.silkbag_id) or 0
    local c = col(acc)
    if sid ~= 0 and not c.silkbags[tostring(sid)] then
        r:reply(id, {ret = RET().RET_ERROR, pos = pos, index = index, silkbag_id = sid})
        return
    end
    local key = pos .. ":" .. index
    local old = tonumber(c.silkbag_equip[key]) or 0
    -- silkbag yang sama dipindah dari slot lain
    local oldPos, oldIndex = 0, 0
    for k, v in pairs(c.silkbag_equip) do
        if tonumber(v) == sid and k ~= key and sid ~= 0 then
            local p, i = string.match(k, "^(%d+):(%d+)$")
            oldPos, oldIndex = tonumber(p) or 0, tonumber(i) or 0
            c.silkbag_equip[k] = nil
        end
    end
    c.silkbag_equip[key] = (sid ~= 0) and sid or nil
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, pos = pos, index = index, silkbag_id = sid,
                 old_pos = oldPos, old_index = oldIndex, old_silkbag_id = old})
    save(acc)
end

function M.buildSilkbags(acc)
    local c = col(acc)
    local list, keys = {}, {}
    for k in pairs(c.silkbags or {}) do
        table.insert(keys, tonumber(k))
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local s = c.silkbags[tostring(k)]
        if s and (tonumber(s.base_id) or 0) > 0 then
            table.insert(list, {id = tonumber(s.id) or k, base_id = tonumber(s.base_id) or 0})
        end
    end
    return list
end

local function onExchangeSilkbag(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local pos1 = math.floor(tonumber(msg.pos1) or 0)
    local slot1 = math.floor(tonumber(msg.slot1) or 0)
    local pos2 = math.floor(tonumber(msg.pos2) or 0)
    local slot2 = math.floor(tonumber(msg.slot2) or 0)
    local exchangeAll = msg.exchange_all == true
    local c = col(acc)
    local list1, list2 = {}, {}
    local function swapOne(pA, sA, pB, sB)
        local kA = pA .. ":" .. sA
        local kB = pB .. ":" .. sB
        local idA = tonumber(c.silkbag_equip[kA]) or 0
        local idB = tonumber(c.silkbag_equip[kB]) or 0
        c.silkbag_equip[kA] = (idB ~= 0) and idB or nil
        c.silkbag_equip[kB] = (idA ~= 0) and idA or nil
        table.insert(list1, {pos = pA, index = sA, silkbag_id = idB, old_pos = pB, old_index = sB, old_silkbag_id = idA})
        table.insert(list2, {pos = pB, index = sB, silkbag_id = idA, old_pos = pA, old_index = sA, old_silkbag_id = idB})
    end
    if exchangeAll then
        for s = 1, 10 do
            local idA = tonumber(c.silkbag_equip[pos1 .. ":" .. s]) or 0
            local idB = tonumber(c.silkbag_equip[pos2 .. ":" .. s]) or 0
            if idA ~= 0 or idB ~= 0 then
                swapOne(pos1, s, pos2, s)
            end
        end
    elseif pos1 > 0 and slot1 > 0 and pos2 > 0 and slot2 > 0 then
        swapOne(pos1, slot1, pos2, slot2)
    else
        r:reply(id, {ret = RET().RET_ERROR, pos1 = pos1, silkbag1 = {}, pos2 = pos2, silkbag2 = {}})
        return
    end
    M.syncPower(r, acc)
    save(acc)
    r:reply(id, {ret = RET().RET_OK, pos1 = pos1, silkbag1 = list1, pos2 = pos2, silkbag2 = list2})
end

-- =============================================================================
-- Mount
-- =============================================================================
local function mountPosInfo(c)
    local list = {}
    local keys = {}
    for k in pairs(c.mount_pos) do
        table.insert(keys, tonumber(k))
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        table.insert(list, {pos = k, id = tonumber(c.mount_pos[tostring(k)]) or 0})
    end
    return list
end

-- Batch 8 / Plan 22: MountData:c2sGetMountInfo() memuat daftar mount + posisi terpasang
function M.buildMountMgr(acc)
    local c = col(acc)
    local mounts, keys = {}, {}
    for k in pairs(c.mounts) do
        table.insert(keys, tonumber(k))
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local m = c.mounts[tostring(k)]
        if m then
            table.insert(mounts, Inv.buildMount(m))
        end
    end
    return {mounts = mounts, mount_pos = mountPosInfo(c), mount_photos = {}}
end

local function onGetMountInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    r:reply(id, {ret = RET().RET_OK, mount_mgr = M.buildMountMgr(acc)})
end

local function onMountEquipOnTeam(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local mid, pos = tonumber(msg.id) or 0, tonumber(msg.pos) or 0
    local c = col(acc)
    if not c.mounts[tostring(mid)] or pos <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, id = mid})
        return
    end
    for k, v in pairs(c.mount_pos) do
        if tonumber(v) == mid then
            c.mount_pos[k] = nil
        end
    end
    c.mount_pos[tostring(pos)] = mid
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, id = mid, pos_info = mountPosInfo(c)})
    save(acc)
end

local function onMountEquipOffTeam(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local mid, pos = tonumber(msg.id) or 0, tonumber(msg.pos) or 0
    local c = col(acc)
    local off = 0
    for k, v in pairs(c.mount_pos) do
        if tonumber(v) == mid or tonumber(k) == pos then
            off = tonumber(v) or 0
            c.mount_pos[k] = nil
        end
    end
    if off == 0 then
        r:reply(id, {ret = RET().RET_ERROR})
        return
    end
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, off_mount_id = off, pos_info = mountPosInfo(c)})
    save(acc)
end

local function onMountUsePellets(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local mid, itemId = tonumber(msg.id) or 0, tonumber(msg.item_id) or 0
    local m = col(acc).mounts[tostring(mid)]
    if not m or Inv.getItem(acc, itemId) < 1 then
        r:reply(id, {ret = RET().RET_ERROR, id = mid, item_id = itemId})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_ITEM, itemId, 1)
    m.pellets = m.pellets or {}
    m.pellets[tostring(itemId)] = (tonumber(m.pellets[tostring(itemId)]) or 0) + 1
    m.exp = (m.exp or 0) + M.MOUNT_PELLET_EXP
    while m.exp >= 100 * (m.level or 1) do
        m.exp = m.exp - 100 * (m.level or 1)
        m.level = (m.level or 1) + 1
    end
    Inv.touchCollection(acc, op, "mount", mid)
    Inv.flush(r, op)
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, id = mid, item_id = itemId})
    save(acc)
end

-- =============================================================================
-- Battle Soul (战灵)
-- =============================================================================
local function soulFrag(baseId)
    local cfg = cfgGet(cfgModule("battle_soul"), baseId)
    local frag = num(cfg, "fragment")
    local fc = cfgGet(cfgModule("fragment"), frag)
    return frag, math.max(num(fc, "fragment_num"), 1), cfg
end

local function soulMaxStar(baseId)
    local mod = cfgModule("battle_soul_star")
    local maxStar = 0
    if mod then
        for i = 1, mod.length() do
            local row = mod.indexOf(i)
            if row.id == baseId then
                maxStar = math.max(maxStar, row.level or 0)
            end
        end
    end
    return maxStar
end

function M.buildSouls(acc)
    local list, keys = {}, {}
    for k in pairs(col(acc).souls) do
        table.insert(keys, tonumber(k))
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local s = col(acc).souls[tostring(k)]
        table.insert(list, Inv.buildBattleSoul(s))
    end
    return list
end

local function onGetBattleSoulInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, battle_souls = M.buildSouls(acc)})
    end
end

-- belum dimiliki: aktifkan pakai pecahan; sudah dimiliki: jadikan 出战 (is_battle)
local function onActiveBattleSoul(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local baseId = tonumber(msg.base_id) or 0
    local c = col(acc)
    local op = Inv.newOp(acc)
    local s = c.souls[tostring(baseId)]
    if not s then
        local frag, need, cfg = soulFrag(baseId)
        if not cfg or frag <= 0 or Inv.getFragment(acc, frag) < need then
            r:reply(id, {ret = RET().RET_ERROR, base_id = baseId})
            return
        end
        Inv.cost(acc, op, Inv.TYPE_FRAGMENT, frag, need)
        Inv.add(acc, op, Inv.TYPE_BATTLE_SOUL, baseId, 1)
    else
        for k, other in pairs(c.souls) do
            if other.is_battle and other.base_id ~= baseId then
                other.is_battle = false
                Inv.touchCollection(acc, op, "soul", other.base_id)
            end
        end
        s.is_battle = true
        s.battle_pos = 1
        Inv.touchCollection(acc, op, "soul", baseId)
    end
    Inv.flush(r, op)
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, base_id = baseId})
    save(acc)
end

local function onUpgradeBattleSoulStar(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local baseId = tonumber(msg.base_id) or 0
    local s = col(acc).souls[tostring(baseId)]
    local frag = soulFrag(baseId)
    local need = s and M.SOUL_STAR_FRAG * ((s.star or 0) + 1) or 0
    local maxStar = soulMaxStar(baseId)
    if not s or frag <= 0 or Inv.getFragment(acc, frag) < need or (maxStar > 0 and (s.star or 0) >= maxStar) then
        r:reply(id, {ret = RET().RET_ERROR, base_id = baseId})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_FRAGMENT, frag, need)
    s.star = (s.star or 0) + 1
    Inv.touchCollection(acc, op, "soul", baseId)
    Inv.flush(r, op)
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, base_id = baseId})
    save(acc)
end

local function onActiveBattleSoulPhoto(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local sid = tonumber(msg.battle_soul_id) or 0
    col(acc).soul_photos[tostring(sid)] = true
    r:reply(id, {ret = RET().RET_OK, battle_soul_id = sid})
    save(acc)
end

-- =============================================================================
-- Spirit / ArtifactSoul (器灵: 30766..30774) & Artifact Gems (36450..36460)
-- =============================================================================
local function serverDay(acc)
    local d = G_OfflineDB and G_OfflineDB:getServerDay(acc.server_id) or 1
    return d > 0 and d or 1
end

local function serverNow(acc)
    return G_OfflineDB and G_OfflineDB:getServerTime(acc.server_id) or os.time()
end

local function artifactSoulState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.artifact_soul
    if type(st) ~= "table" then
        st = {souls = {}, gems = {}, train_day = 0, train_today = 0}
        acc.modules.artifact_soul = st
    end
    st.souls = st.souls or {}
    st.gems = st.gems or {}
    return st
end

local function buildArtifactSoul(s)
    local cv = s.cul_vals or {0, 0, 0, 0}
    return {
        id = tonumber(s.id) or 0,
        star = tonumber(s.star) or 0,
        cul_val = tonumber(s.cul_val) or 0,
        cul_vals = {tonumber(cv[1]) or 0, tonumber(cv[2]) or 0, tonumber(cv[3]) or 0, tonumber(cv[4]) or 0},
        tag = s.tag == true,
        slots = s.slots or {},
        gem_extra = tonumber(s.gem_extra) or 0,
    }
end

function M.buildArtifactSouls(acc)
    local st = artifactSoulState(acc)
    local keys, list = {}, {}
    for k in pairs(st.souls) do
        table.insert(keys, tonumber(k))
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local s = st.souls[tostring(k)]
        if s then
            table.insert(list, buildArtifactSoul(s))
        end
    end
    return list
end

local function pushArtifactSoulUpdate(r, acc, s)
    if MessageIDConst.ID_S2C_OpObject then
        r:push(MessageIDConst.ID_S2C_OpObject, {
            user_id = acc.uid,
            artifact_soul = {updates = {buildArtifactSoul(s)}},
        })
    end
end

local function onGetArtifactSouls(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {artifacts = M.buildArtifactSouls(acc)})
    end
end

local function onArtifactSoulUnlock(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid = math.floor(tonumber(msg.artiface_id) or 0)
    local cfg = cfgGet(cfgModule("artifact_soul"), aid)
    local st = artifactSoulState(acc)
    if not cfg or st.souls[tostring(aid)] then
        r:reply(id, {ret = RET().RET_ERROR, artiface_id = aid})
        return
    end
    local fragId = num(cfg, "fragment")
    local fragCfg = cfgGet(cfgModule("fragment"), fragId)
    local need = math.max(num(fragCfg, "fragment_num"), 1)
    if fragId > 0 and Inv.getFragment(acc, fragId) < need then
        r:reply(id, {ret = RET().RET_ERROR, artiface_id = aid})
        return
    end
    if fragId > 0 then
        local op = Inv.newOp(acc)
        Inv.cost(acc, op, Inv.TYPE_FRAGMENT, fragId, need)
        Inv.flush(r, op)
    end
    local s = {
        id = aid,
        star = num(cfg, "star_base"),
        cul_val = 0,
        cul_vals = {0, 0, 0, 0},
        tag = false,
        slots = {},
        gem_extra = 0,
    }
    st.souls[tostring(aid)] = s
    if MessageIDConst.ID_S2C_GetArtifactSouls then
        r:push(MessageIDConst.ID_S2C_GetArtifactSouls, {artifacts = M.buildArtifactSouls(acc)})
    end
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, artiface_id = aid})
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "artifact_soul") end
    save(acc)
end

local function onArtifactSoulStarLevelUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid = math.floor(tonumber(msg.artiface_id) or 0)
    local cfg = cfgGet(cfgModule("artifact_soul"), aid)
    local st = artifactSoulState(acc)
    local s = st.souls[tostring(aid)]
    if not cfg or not s then
        r:reply(id, {ret = RET().RET_ERROR, artiface_id = aid})
        return
    end
    local starMod = cfgModule("artifact_soul_star")
    local starType = num(cfg, "star_type")
    local curStar = tonumber(s.star) or num(cfg, "star_base")
    local curCfg = cfgGet(starMod, starType, curStar)
    local nextCfg = cfgGet(starMod, starType, curStar + 1)
    if not curCfg or not nextCfg then
        r:reply(id, {ret = RET().RET_ERROR, artiface_id = aid, artiface_star = curStar})
        return
    end
    local fragId = num(cfg, "fragment")
    local fragNeed = num(curCfg, "soul_num")
    local cType = num(curCfg, "type_1")
    local cVal = num(curCfg, "value_1")
    local cSize = num(curCfg, "size_1")
    if (fragNeed > 0 and Inv.getFragment(acc, fragId) < fragNeed)
        or (cType > 0 and cSize > 0 and Inv.getAmount(acc, cType, cVal) < cSize) then
        r:reply(id, {ret = RET().RET_ERROR, artiface_id = aid, artiface_star = curStar})
        return
    end
    local op = Inv.newOp(acc)
    if fragNeed > 0 and fragId > 0 then
        Inv.cost(acc, op, Inv.TYPE_FRAGMENT, fragId, fragNeed)
    end
    if cType > 0 and cSize > 0 then
        Inv.cost(acc, op, cType, cVal, cSize)
    end
    Inv.flush(r, op)
    s.star = curStar + 1
    pushArtifactSoulUpdate(r, acc, s)
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, artiface_id = aid, artiface_star = s.star})
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "artifact_soul") end
    save(acc)
end

local function onArtifactSoulLevelUp(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid = math.floor(tonumber(msg.artiface_id) or 0)
    local reqTimes = math.max(math.floor(tonumber(msg.times) or 1), 1)
    local cfg = cfgGet(cfgModule("artifact_soul"), aid)
    local st = artifactSoulState(acc)
    local s = st.souls[tostring(aid)]
    if not cfg or not s then
        r:reply(id, {ret = RET().RET_ERROR, artifact_id = aid, times = 0})
        return
    end
    local starCfg = cfgGet(cfgModule("artifact_soul_star"), num(cfg, "star_type"), tonumber(s.star) or num(cfg, "star_base"))
    local trainMod = cfgModule("artifact_soul_levelup")
    local lvType = num(cfg, "levelup_id")
    local trainCfg = nil
    if trainMod then
        for i = 1, trainMod.length() do
            local row = trainMod.indexOf(i)
            if num(row, "levelup_type") == lvType then
                trainCfg = row
                break
            end
        end
    end
    if not starCfg or not trainCfg then
        r:reply(id, {ret = RET().RET_ERROR, artifact_id = aid, times = 0})
        return
    end
    local caps = {num(starCfg, "levelup_1"), num(starCfg, "levelup_2"), num(starCfg, "levelup_3"), num(starCfg, "levelup_4")}
    local adds = {math.max(num(trainCfg, "cultivate_1"), 1), math.max(num(trainCfg, "cultivate_2"), 1),
                  math.max(num(trainCfg, "cultivate_3"), 1), math.max(num(trainCfg, "cultivate_4"), 1)}
    local itemId = num(trainCfg, "item_id")
    local costPer = math.max(num(trainCfg, "cultivate_num"), 1)
    s.cul_vals = s.cul_vals or {0, 0, 0, 0}
    local done = 0
    local op = Inv.newOp(acc)
    for _ = 1, reqTimes do
        local anyRoom = false
        for i = 1, 4 do
            if (tonumber(s.cul_vals[i]) or 0) < caps[i] then
                anyRoom = true
                break
            end
        end
        if not anyRoom then break end
        if itemId > 0 and Inv.getItem(acc, itemId) < costPer then break end
        if itemId > 0 then
            Inv.cost(acc, op, Inv.TYPE_ITEM, itemId, costPer)
        end
        for i = 1, 4 do
            s.cul_vals[i] = math.min((tonumber(s.cul_vals[i]) or 0) + adds[i], caps[i])
        end
        done = done + 1
    end
    if done == 0 then
        r:reply(id, {ret = RET().RET_ERROR, artifact_id = aid, times = 0})
        return
    end
    s.cul_val = (s.cul_vals[1] or 0) + (s.cul_vals[2] or 0) + (s.cul_vals[3] or 0) + (s.cul_vals[4] or 0)
    local d = serverDay(acc)
    if st.train_day ~= d then st.train_day, st.train_today = d, 0 end
    st.train_today = (tonumber(st.train_today) or 0) + done
    st.train_total = (tonumber(st.train_total) or 0) + done
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.bumpAimStat then PS.bumpAimStat(acc, "spirit_train_total", done, false) end
    Inv.flush(r, op)
    pushArtifactSoulUpdate(r, acc, s)
    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
    if okDE and DE and DE.notifyProgress then
        pcall(DE.notifyProgress, r, acc, 40201, done)
    end
    M.syncPower(r, acc)
    r:reply(id, {ret = RET().RET_OK, artifact_id = aid, times = done})
    if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "artifact_soul") end
    save(acc)
end

local function onStarArtifactSoul(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local aid = math.floor(tonumber(msg.artifact_soul_id) or 0)
    local s = artifactSoulState(acc).souls[tostring(aid)]
    if not s then
        r:reply(id, {ret = RET().RET_ERROR, artifact_soul_id = aid})
        return
    end
    s.tag = (msg.tag == true)
    r:reply(id, {ret = RET().RET_OK, artifact_soul_id = aid, tag = s.tag})
    save(acc)
end

local function onGetArtifactGemsInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, gems = {}})
    end
end

-- =============================================================================
-- Eksplorasi Spirit / Artifact Merge (artifact.lua: 32610..32675)
-- =============================================================================
local function artifactExploreState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.artifact
    if type(st) ~= "table" then
        st = {stages = {}, call_day = 0, call_today = 0}
        acc.modules.artifact = st
    end
    st.stages = st.stages or {}
    return st
end

local function artifactStageSlots(cfg)
    local x = math.max(num(cfg, "x_expand"), 1)
    local y = math.max(num(cfg, "y_expand"), 1)
    return x * y
end

local function ensureArtifactStage(acc, stageId)
    local st = artifactExploreState(acc)
    local cfg = cfgGet(cfgModule("artifact"), stageId)
    if not cfg then return nil, nil end
    local k = tostring(stageId)
    local s = st.stages[k]
    local slots = artifactStageSlots(cfg)
    if type(s) ~= "table" then
        s = {id = stageId, process = 0, roles = {}, passed = false, node_claimed = 0}
        st.stages[k] = s
    end
    s.roles = s.roles or {}
    for i = 1, slots do
        s.roles[i] = tonumber(s.roles[i]) or 0
    end
    return s, cfg
end

local function buildArtifactStage(s)
    return {
        id = tonumber(s.id) or 0,
        process = tonumber(s.process) or 0,
        roles = s.roles or {},
        passed = s.passed == true,
    }
end

local function artifactSpiritCost()
    local pmod = cfgModule("parameter")
    if pmod then
        for i = 1, pmod.length() do
            local row = pmod.indexOf(i)
            if field(row, "key", "") == "artifact_summoncost" then
                local v = tonumber(field(row, "content", "2"))
                if v and v > 0 then return v end
            end
        end
    end
    return 2
end

local function artifactRewardList(groupId, prefix)
    local row = cfgGet(cfgModule("artifact_rewardgroup"), groupId)
    local out = {}
    if not row then return out end
    for i = 1, 3 do
        local t = num(row, prefix .. i .. "_type")
        local v = num(row, prefix .. i .. "_resource")
        local sz = num(row, prefix .. i .. "_size")
        if t > 0 and sz > 0 then
            table.insert(out, {type = t, value = v, size = sz})
        end
    end
    return out
end

local function artifactAddProcessAndNodeAwards(acc, s, cfg, addExp, op)
    local hp = math.max(num(cfg, "artifact_hp"), 1)
    local sched = math.max(num(cfg, "artifact_schedule"), 0)
    s.process = math.min((tonumber(s.process) or 0) + math.max(addExp, 0), hp)
    local awards = {}
    if sched > 0 then
        local step = hp / (sched + 1)
        local reached = math.min(math.floor(s.process / step), sched)
        local claimed = tonumber(s.node_claimed) or 0
        if reached > claimed then
            local nodeAw = artifactRewardList(num(cfg, "reward_group"), "nodereward")
            for _ = claimed + 1, reached do
                for _, a in ipairs(nodeAw) do
                    table.insert(awards, {type = a.type, value = a.value, size = a.size})
                end
            end
            s.node_claimed = reached
        end
    end
    if #awards > 0 then
        awards = M.merge(awards)
        Inv.addAwards(acc, op, awards)
    end
    return awards
end

function M.buildAllArtifacts(acc)
    local mod = cfgModule("artifact")
    local list = {}
    if mod then
        for i = 1, mod.length() do
            local row = mod.indexOf(i)
            local s = ensureArtifactStage(acc, row.id)
            if s then
                table.insert(list, buildArtifactStage(s))
            end
        end
    end
    return list
end

local function onGetArtifact(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, artifacts = M.buildAllArtifacts(acc), artifact_evts = {}})
end

local function onArtifactCall(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local sid = math.floor(tonumber(msg.id) or 1)
    local s, cfg = ensureArtifactStage(acc, sid)
    if not s or not cfg then
        r:reply(id, {ret = RET().RET_ERROR, id = sid})
        return
    end
    local hp = math.max(num(cfg, "artifact_hp"), 1)
    if (tonumber(s.process) or 0) >= hp then
        r:reply(id, {ret = RET().RET_ERROR, id = sid})
        return
    end
    local slots = artifactStageSlots(cfg)
    local emptyPos = nil
    for i = 1, slots do
        if (tonumber(s.roles[i]) or 0) == 0 then
            emptyPos = i
            break
        end
    end
    local cost = artifactSpiritCost()
    if not emptyPos or Inv.getAmount(acc, Inv.TYPE_RESOURCE, Inv.RES_SPIRIT) < cost then
        r:reply(id, {ret = RET().RET_ERROR, id = sid})
        return
    end
    local remixMax = math.max(num(cfg, "remix_max"), 2)
    local crit = (M.rand(10) <= 2) and 2 or 1
    local role = (crit > 1 and remixMax >= 2) and 2 or 1
    s.roles[emptyPos] = (role >= remixMax) and 0 or role

    local roleRow = cfgGet(cfgModule("artifact_role"), role)
    local addExp = math.max(num(roleRow, "summon_exp"), 1) * crit

    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_RESOURCE, Inv.RES_SPIRIT, cost)
    local awards = artifactAddProcessAndNodeAwards(acc, s, cfg, addExp, op)
    local gold = math.max((tonumber(acc.role and acc.role.level) or 1) * cost * 10, 100)
    Inv.add(acc, op, Inv.TYPE_RESOURCE, Inv.RES_GOLD, gold)
    table.insert(awards, {type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = gold})
    Inv.flush(r, op)

    local okS, SH = pcall(require, "app.offline.handlers.StageAndDungeonHandler")
    if okS and SH and SH.addRoleExp then
        SH.addRoleExp(acc, cost * 2, r)
    end
    M.syncPower(r, acc)

    local st = artifactExploreState(acc)
    local d = serverDay(acc)
    if st.call_day ~= d then st.call_day, st.call_today = d, 0 end
    st.call_today = (tonumber(st.call_today) or 0) + 1
    st.call_total = (tonumber(st.call_total) or 0) + 1
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.bumpAimStat then PS.bumpAimStat(acc, "artifact_call_total", 1, false) end
    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
    if okDE and DE and DE.notifyProgress then
        pcall(DE.notifyProgress, r, acc, 60801, 1)
    end

    if MessageIDConst.ID_S2C_ArtifactNotify then
        r:push(MessageIDConst.ID_S2C_ArtifactNotify, {update = buildArtifactStage(s)})
    end
    r:reply(id, {ret = RET().RET_OK, id = sid, pos = emptyPos, role = role, awards = awards, crit = crit})
    save(acc)
end

local function onArtifactCompose(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local sid = math.floor(tonumber(msg.id) or 1)
    local fromPos = math.floor(tonumber(msg.from_pos) or 0)
    local toPos = math.floor(tonumber(msg.to_pos) or 0)
    local s, cfg = ensureArtifactStage(acc, sid)
    if not s or not cfg or fromPos <= 0 or toPos <= 0 or fromPos == toPos then
        r:reply(id, {ret = RET().RET_ERROR, id = sid, from_pos = fromPos, to_pos = toPos})
        return
    end
    local r1 = tonumber(s.roles[fromPos]) or 0
    local r2 = tonumber(s.roles[toPos]) or 0
    if r1 <= 0 or r1 ~= r2 then
        r:reply(id, {ret = RET().RET_ERROR, id = sid, from_pos = fromPos, to_pos = toPos})
        return
    end
    local remixMax = math.max(num(cfg, "remix_max"), 2)
    local newRole = r1 + 1
    s.roles[fromPos] = 0
    s.roles[toPos] = (newRole >= remixMax) and 0 or newRole

    local roleRow = cfgGet(cfgModule("artifact_role"), newRole)
    local addExp = math.max(num(roleRow, "remix_exp"), newRole * 2)
    local op = Inv.newOp(acc)
    local awards = artifactAddProcessAndNodeAwards(acc, s, cfg, addExp, op)
    Inv.flush(r, op)
    if MessageIDConst.ID_S2C_ArtifactNotify then
        r:push(MessageIDConst.ID_S2C_ArtifactNotify, {update = buildArtifactStage(s)})
    end
    r:reply(id, {ret = RET().RET_OK, id = sid, from_pos = fromPos, to_pos = toPos,
                 new_role = newRole, awards = awards, crit = 1})
    save(acc)
end

local function onArtifactMove(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local sid = math.floor(tonumber(msg.id) or 1)
    local fromPos = math.floor(tonumber(msg.from_pos) or 0)
    local toPos = math.floor(tonumber(msg.to_pos) or 0)
    local s, cfg = ensureArtifactStage(acc, sid)
    if not s or not cfg or fromPos <= 0 or toPos <= 0 or fromPos == toPos then
        r:reply(id, {ret = RET().RET_ERROR, id = sid, from_pos = fromPos, to_pos = toPos})
        return
    end
    local lv = tonumber(s.roles[fromPos]) or 0
    if lv <= 0 or (tonumber(s.roles[toPos]) or 0) ~= 0 then
        r:reply(id, {ret = RET().RET_ERROR, id = sid, from_pos = fromPos, to_pos = toPos})
        return
    end
    s.roles[fromPos] = 0
    s.roles[toPos] = lv
    r:reply(id, {ret = RET().RET_OK, id = sid, from_pos = fromPos, to_pos = toPos, role_lv = lv})
    save(acc)
end

local function onArtifactClear(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local sid = math.floor(tonumber(msg.id) or 1)
    local s, cfg = ensureArtifactStage(acc, sid)
    if not s or not cfg then
        r:reply(id, {ret = RET().RET_ERROR, id = sid})
        return
    end
    local addExp = 0
    local roleMod = cfgModule("artifact_role")
    for i = 1, #s.roles do
        local lv = tonumber(s.roles[i]) or 0
        if lv > 0 then
            local row = cfgGet(roleMod, lv)
            addExp = addExp + math.max(num(row, "recovery_exp"), 1)
            s.roles[i] = 0
        end
    end
    local op = Inv.newOp(acc)
    local awards = artifactAddProcessAndNodeAwards(acc, s, cfg, addExp, op)
    Inv.flush(r, op)
    if MessageIDConst.ID_S2C_ArtifactNotify then
        r:push(MessageIDConst.ID_S2C_ArtifactNotify, {update = buildArtifactStage(s)})
    end
    -- PLAN FIX 19: Sinkronisasi real-time AimGuide 3001 (Pos Eksplorasi Spirit Bangau) & Prestasi 60802!
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then
        pcall(PS.sync, r, acc, "artifact_explore")
    end
    r:reply(id, {ret = RET().RET_OK, id = sid, awards = awards})
    save(acc)
end

local function onArtifactComplete(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local sid = math.floor(tonumber(msg.id) or 1)
    local s, cfg = ensureArtifactStage(acc, sid)
    if not s or not cfg then
        r:reply(id, {ret = RET().RET_ERROR, id = sid})
        return
    end
    local hp = math.max(num(cfg, "artifact_hp"), 1)
    if (tonumber(s.process) or 0) < hp then
        r:reply(id, {ret = RET().RET_ERROR, id = sid})
        return
    end
    local prefix = s.passed and "reward" or "first"
    local awards = artifactRewardList(num(cfg, "reward_group"), prefix)
    if #awards == 0 then
        awards = artifactRewardList(num(cfg, "reward_group"), "reward")
    end
    if #awards == 0 then
        awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 10000}}
    end
    s.passed = true
    s.process = 0
    s.node_claimed = 0
    for i = 1, #s.roles do
        s.roles[i] = 0
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    -- PLAN FIX 21: Sync CP (bila Spirit baru masuk) + push ArtifactNotify & GetArtifact full list agar Stage 2/3 terbuka & "Sedang eksplorasi" pindah real-time!
    M.syncPower(r, acc)
    if MessageIDConst.ID_S2C_ArtifactNotify then
        r:push(MessageIDConst.ID_S2C_ArtifactNotify, {update = buildArtifactStage(s)})
    end
    if MessageIDConst.ID_S2C_GetArtifact then
        r:push(MessageIDConst.ID_S2C_GetArtifact, {ret = RET().RET_OK, artifacts = M.buildAllArtifacts(acc), artifact_evts = {}}, {silent = true})
    end
    -- PLAN FIX 19 & 21: Sinkronisasi real-time AimGuide 3001 (Pos Eksplorasi Spirit Bangau), Spirit, & Prestasi 60802!
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then
        pcall(PS.sync, r, acc, {"artifact_explore", "artifact_soul"})
    end
    r:reply(id, {ret = RET().RET_OK, id = sid, awards = awards})
    save(acc)
end

local function onArtifactEventOp(r, id, msg)
    r:reply(id, {ret = RET().RET_OK, event_id = tonumber(msg.event_id) or 0, value1 = tonumber(msg.value1) or 0,
                 value2 = 0, awards = {}, battle_report_id = 0})
end

local function onArtifactEventOpBegin(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, {ret = RET().RET_OK, eventId = tonumber(msg.eventId) or 0, endTime = serverNow(acc) + 300})
end

-- =============================================================================
-- Pusaka Langit / Supreme Treasure (supreme_treasure_config.lua: 36420, 36722..36728)
-- =============================================================================
M.SUP_COUPON_ITEM = 411
M.SUP_POINT_RES = 42

local function supTreasureState(acc)
    acc.modules = acc.modules or {}
    local st = acc.modules.supreme_treasure
    if type(st) ~= "table" then
        st = {drop_id = 1, treasures = {}, records = {}, today_day = 0, today_cnt = 0, start_time = serverNow(acc)}
        acc.modules.supreme_treasure = st
    end
    if type(st.treasures) ~= "table" then
        st.treasures = type(st.list) == "table" and st.list or {}
    elseif next(st.treasures) == nil and type(st.list) == "table" and next(st.list) ~= nil then
        st.treasures = st.list
    end
    st.records = st.records or {}
    local d = serverDay(acc)
    if st.today_day ~= d then
        st.today_day, st.today_cnt = d, 0
        for _, tr in pairs(st.treasures) do
            tr.is_charge = false
        end
    end
    return st
end

local function buildSupTreasure(tr)
    return {
        id = tonumber(tr.id) or 1,
        star = tonumber(tr.star) or 1,
        is_charge = tr.is_charge == true,
        gold_last_time = tonumber(tr.gold_last_time) or 0,
        gem_count = tonumber(tr.gem_count) or 0,
        falloff = {},
        attrs = tr.attrs or {},
    }
end

function M.buildSupremeTreasure(acc)
    local st = supTreasureState(acc)
    local list, keys = {}, {}
    for k in pairs(st.treasures) do table.insert(keys, tonumber(k)) end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local tr = st.treasures[tostring(k)]
        if type(tr) == "table" then
            table.insert(list, buildSupTreasure(tr))
        end
    end
    return {
        ret = RET().RET_OK,
        treasures = list,
        start_time = tonumber(st.start_time) or serverNow(acc),
        drop_id = tonumber(st.drop_id) or 1,
        records = st.records,
        today_cnt = tonumber(st.today_cnt) or 0,
    }
end

local function onGetSupremeTreasure(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, M.buildSupremeTreasure(acc))
end

local function onDrawSupremeTreasure(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local st = supTreasureState(acc)
    local tid = math.floor(tonumber(msg.id) or st.drop_id or 1)
    local times = math.max(math.floor(tonumber(msg.times) or 1), 1)
    local cfg = cfgGet(cfgModule("supreme_treasure_config"), tid)
    if not cfg or Inv.getItem(acc, M.SUP_COUPON_ITEM) < times then
        r:reply(id, {ret = RET().RET_ERROR, id = tid})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_ITEM, M.SUP_COUPON_ITEM, times)
    local pointsPer = 266
    local totalPts = pointsPer * times
    Inv.add(acc, op, Inv.TYPE_RESOURCE, M.SUP_POINT_RES, totalPts)
    local awards = {{type = Inv.TYPE_RESOURCE, value = M.SUP_POINT_RES, size = totalPts}}
    local congrats = {}
    local curPts = Inv.getCurrency(acc, M.SUP_POINT_RES)
    local needPts = math.max(num(cfg, "need_points"), 1000)
    local tr = st.treasures[tostring(tid)]
    local oldStar = tr and (tonumber(tr.star) or 0) or 0
    local curStar = oldStar
    local newlyInserted = false
    if curPts >= needPts then
        Inv.cost(acc, op, Inv.TYPE_RESOURCE, M.SUP_POINT_RES, needPts)
        if not tr then
            tr = {id = tid, star = 1, is_charge = false, gold_last_time = serverNow(acc), gem_count = 0, attrs = {}}
            st.treasures[tostring(tid)] = tr
            curStar = 1
            newlyInserted = true
        else
            tr.star = (tonumber(tr.star) or 1) + 1
            curStar = tr.star
        end
        local okTC, TC = pcall(require, "app.utils.TypeConvertHelper")
        local supType = (okTC and TC and TC.TYPE_SUPREME_TREASURE) or 38
        table.insert(congrats, {type = supType, value = tid, size = 1})
    end
    Inv.flush(r, op)
    if tr and curStar > oldStar and MessageIDConst.ID_S2C_OpObject then
        local built = buildSupTreasure(tr)
        r:push(MessageIDConst.ID_S2C_OpObject, {
            user_id = acc.uid,
            supTreasure = newlyInserted and {insert = {built}} or {update = {built}},
        })
        M.syncPower(r, acc)
    end
    st.today_cnt = (tonumber(st.today_cnt) or 0) + times
    local allAwards = {}
    for _, a in ipairs(awards) do table.insert(allAwards, a) end
    for _, a in ipairs(congrats) do table.insert(allAwards, a) end
    r:reply(id, {
        ret = RET().RET_OK,
        id = tid,
        awards = awards,
        congrats_awards = congrats,
        all_awards = allAwards,
        today_cnt = st.today_cnt,
        old_star = oldStar,
        cur_star = curStar,
    })
    save(acc)
end

local function onChargeSupremeTreasure(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local tid = math.floor(tonumber(msg.id) or 0)
    local tr = supTreasureState(acc).treasures[tostring(tid)]
    local cfg = cfgGet(cfgModule("supreme_treasure_config"), tid)
    if not tr or not cfg or tr.is_charge then
        r:reply(id, {ret = RET().RET_ERROR, id = tid})
        return
    end
    tr.is_charge = true
    local energyRes = num(cfg, "energy_resources")
    if energyRes > 0 then
        acc.recovers = acc.recovers or {}
        local rec = acc.recovers[tostring(energyRes)] or {num = 0, time = serverNow(acc)}
        rec.num = (tonumber(rec.num) or 0) + 100
        acc.recovers[tostring(energyRes)] = rec
        if MessageIDConst.ID_S2C_OpObject then
            r:push(MessageIDConst.ID_S2C_OpObject, {
                user_id = acc.uid,
                recover = {update = {{recover_id = energyRes, recover_num = rec.num, refresh_time = rec.time}}},
                supTreasure = {update = {buildSupTreasure(tr)}},
            })
        end
    end
    r:reply(id, {ret = RET().RET_OK, id = tid})
    save(acc)
end

local function onUseSupremeTreasure(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local tid = math.floor(tonumber(msg.id) or 0)
    local tr = supTreasureState(acc).treasures[tostring(tid)]
    local cfg = cfgGet(cfgModule("supreme_treasure_config"), tid)
    if not tr or not cfg then
        r:reply(id, {ret = RET().RET_ERROR, id = tid})
        return
    end
    local awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_VIT, size = 30}}
    if tid == 2 then
        awards = {{type = Inv.TYPE_ITEM, value = 13, size = 5}}
    elseif tid == 3 then
        awards = {{type = Inv.TYPE_RESOURCE, value = M.RES_DIAMOND, size = 100}}
    elseif tid == 4 then
        awards = {{type = Inv.TYPE_RESOURCE, value = Inv.RES_GOLD, size = 20000}}
    end
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    r:reply(id, {ret = RET().RET_OK, id = tid, awards = awards, extra_awards = {}, attr_changes = {}})
    save(acc)
end

local function onGetTreasure(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {treasures = {}})
    end
end

local function onGetSupTreasureRecord(r, id, msg)
    local acc = currentAcc(r, id)
    if acc then
        r:reply(id, {ret = RET().RET_OK, record = {}})
    end
end

-- =============================================================================
-- PLAN FIX 11: Item Log (HandBook) — Galeri Jenderal, Galeri Divine,
--              Galeri Ilustrasi, Demo Skill Hero, & Resonansi Jimat (SkillBag)
-- =============================================================================
M.RES_PHOTO_HERO = 1
M.RES_PHOTO_EQUIP = 2
M.RES_PHOTO_PET = 6
M.RES_PHOTO_SKILL_BAG = 7
M.RES_PHOTO_RUNE = 11
M.RES_PHOTO_PICTURE = 18
M.RES_PHOTO_PET_EQUIP = 23
M.RES_PHOTO_BATTLE_SOUL = 24
M.RES_PHOTO_WIZARD_EQUIP = 26
M.RES_PHOTO_MOUNT_ALCHEMY = 28

M.MISC_TO_RES_PHOTO = {
    [34] = M.RES_PHOTO_RUNE,
    [39] = M.RES_PHOTO_PET_EQUIP,
    [47] = M.RES_PHOTO_WIZARD_EQUIP,
}

function M.recordResPhoto(acc, resType, resId, resLv)
    if not acc then
        return false
    end
    local rt = math.floor(tonumber(resType) or 0)
    local rid = math.floor(tonumber(resId) or 0)
    local lv = math.max(math.floor(tonumber(resLv) or 1), 1)
    if rt <= 0 or rid <= 0 then
        return false
    end
    local c = col(acc)
    local key = rt .. ":" .. rid
    local prev = tonumber(c.res_photo_history[key]) or 0
    if prev < lv then
        c.res_photo_history[key] = lv
        return true
    end
    return false
end

function M.backfillResPhoto(acc)
    if not acc then
        return
    end
    local c = col(acc)
    local mods = acc.modules or {}
    -- 1: HERO
    for _, h in pairs((mods.heroes and mods.heroes.list) or {}) do
        if h and tonumber(h.base_id) then
            M.recordResPhoto(acc, M.RES_PHOTO_HERO, h.base_id, 1)
        end
    end
    -- 2: EQUIP
    for _, e in pairs((mods.equipments and mods.equipments.list) or {}) do
        if e and tonumber(e.base_id) then
            M.recordResPhoto(acc, M.RES_PHOTO_EQUIP, e.base_id, 1)
        end
    end
    -- 6: PET
    for _, p in pairs(c.pets or {}) do
        if p and tonumber(p.base_id) then
            M.recordResPhoto(acc, M.RES_PHOTO_PET, p.base_id, 1)
        end
    end
    -- 7: SKILL_BAG (Silkbag)
    for _, s in pairs(c.silkbags or {}) do
        if s and tonumber(s.base_id) then
            M.recordResPhoto(acc, M.RES_PHOTO_SKILL_BAG, s.base_id, 1)
        end
    end
    -- 24: BATTLE_SOUL
    for _, so in pairs(c.souls or {}) do
        if so and tonumber(so.base_id) then
            M.recordResPhoto(acc, M.RES_PHOTO_BATTLE_SOUL, so.base_id, 1)
        end
    end
    -- 18: PICTURE (Favor / Event unlocked)
    for k, v in pairs(c.picture_unlocked or {}) do
        if v and tonumber(k) then
            M.recordResPhoto(acc, M.RES_PHOTO_PICTURE, tonumber(k), 1)
        end
    end
    -- 11 / 23 / 26: Rune, PetEquip, WizardEquip dari misc_objects
    for k, cnt in pairs(mods.misc_objects or {}) do
        if (tonumber(cnt) or 0) > 0 then
            local tStr, vStr = string.match(tostring(k), "^(%d+):(%d+)$")
            local rt = M.MISC_TO_RES_PHOTO[tonumber(tStr) or 0]
            if rt and tonumber(vStr) then
                M.recordResPhoto(acc, rt, tonumber(vStr), 1)
            end
        end
    end
end

function M.buildResPhoto(acc)
    M.backfillResPhoto(acc)
    local c = col(acc)
    local heroMod = cfgModule("hero")
    local list = {}
    for k, lv in pairs(c.res_photo_history or {}) do
        local rtStr, ridStr = string.match(tostring(k), "^(%d+):(%d+)$")
        local rt = tonumber(rtStr) or 0
        local rid = tonumber(ridStr) or 0
        if rt > 0 and rid > 0 then
            local include = true
            if rt == M.RES_PHOTO_HERO then
                -- PLAN FIX 24: Jangan kirim hero yang sudah aktif di hero_photo atau hero non-show (is_show == 0 kecuali faksi 5 type 2)
                if c.hero_photo and c.hero_photo[tostring(rid)] then
                    include = false
                elseif heroMod then
                    local hc = cfgGet(heroMod, rid)
                    if not hc then
                        include = false
                    else
                        local isShow = num(hc, "is_show")
                        local country = num(hc, "country")
                        local htype = num(hc, "type")
                        if isShow == 0 and htype ~= 1 and not (country == 5 and htype == 2) then
                            include = false
                        end
                    end
                end
            end
            if include then
                table.insert(list, {
                    res_type = rt,
                    res_id = rid,
                    res_lv = math.max(math.floor(tonumber(lv) or 1), 1),
                })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.res_type ~= b.res_type then
            return a.res_type < b.res_type
        end
        return a.res_id < b.res_id
    end)
    return list
end

function M.pushResPhoto(r, acc, opts)
    if r and acc and MessageIDConst.ID_S2C_GetResPhoto then
        r:push(MessageIDConst.ID_S2C_GetResPhoto, {
            ret = RET().RET_OK,
            res_photo = M.buildResPhoto(acc),
        }, opts)
    end
end

function M.buildActiveHeroPhoto(acc)
    local c = col(acc)
    local list = {}
    for k, active in pairs(c.hero_photo or {}) do
        local bid = tonumber(k)
        if active and bid and bid > 0 then
            table.insert(list, bid)
        end
    end
    table.sort(list)
    return list
end

function M.buildOneSkillBagResonance(acc, sbId)
    local c = col(acc)
    local bags = {}
    for _, uid in ipairs(c.skillbag_resonance[tostring(sbId)] or {}) do
        local s = c.silkbags[tostring(uid)]
        table.insert(bags, {
            id = tonumber(uid) or 0,
            base_id = (s and tonumber(s.base_id)) or sbId,
        })
    end
    return {
        skill_bag_id = sbId,
        skill_bags = bags,
    }
end

function M.buildAllSkillBagResonance(acc)
    local c = col(acc)
    local keys = {}
    for k, arr in pairs(c.skillbag_resonance or {}) do
        local bid = tonumber(k)
        if bid and bid > 0 and type(arr) == "table" and #arr > 0 then
            table.insert(keys, bid)
        end
    end
    table.sort(keys)
    local out = {}
    for _, bid in ipairs(keys) do
        table.insert(out, M.buildOneSkillBagResonance(acc, bid))
    end
    return out
end

function M.buildFavorVideoPictures(acc)
    local c = col(acc)
    local list = {}
    for k, v in pairs(c.favor_video_pictures or {}) do
        local pid = tonumber(k)
        if v and pid and pid > 0 then
            table.insert(list, pid)
        end
    end
    table.sort(list)
    return list
end

function M.onGetResPhoto(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    r:reply(id, {
        ret = RET().RET_OK,
        res_photo = M.buildResPhoto(acc),
    })
end

function M.onActiveHeroPhoto(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local baseId = math.floor(tonumber(msg.id) or 0)
    local heroCfg = cfgGet(cfgModule("hero"), baseId)
    if baseId <= 0 or not heroCfg then
        r:reply(id, {ret = RET().RET_ERROR, id = baseId})
        return
    end
    M.backfillResPhoto(acc)
    local c = col(acc)
    local ownedKey = M.RES_PHOTO_HERO .. ":" .. baseId
    if not c.res_photo_history[ownedKey] or c.hero_photo[tostring(baseId)] then
        r:reply(id, {ret = RET().RET_ERROR, id = baseId})
        return
    end
    c.hero_photo[tostring(baseId)] = true
    save(acc)
    -- Urutan wajib untuk popup CP +... & tombol Bonus di HandBookHeroView / HandBookHeroJinView:
    -- 1. S2C_GetUser (CP baru) lebih dulu -> recordPower() menangkap selisih CP
    M.syncPower(r, acc)
    -- 2. S2C_GetActiveHeroPhoto -> memperbarui _attrDataMap / _attrDataJinMap (popup Bonus)
    if MessageIDConst.ID_S2C_GetActiveHeroPhoto then
        r:push(MessageIDConst.ID_S2C_GetActiveHeroPhoto, {
            hero_photo = M.buildActiveHeroPhoto(acc),
        }, {silent = true})
    end
    -- 3. Reply S2C_ActiveHeroPhoto -> memicu EVENT_HANDBOOK_HERO_ACTIVE
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then pcall(PS.sync, r, acc, "collection") end
    r:reply(id, {ret = RET().RET_OK, id = baseId})
end

function M.onHeroSkillAct(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local actId = math.floor(tonumber(msg.hero_act_id) or 0)
    local act = cfgGet(cfgModule("hero_act"), actId)
    if not act then
        r:reply(id, {ret = RET().RET_ERROR, her_act_id = actId, is_win = false, battle_report_id = 0})
        return
    end
    local okB, BB = pcall(require, "app.offline.OfflineBattleBuilder")
    if not okB or not BB or not BB.fightAndStore then
        r:reply(id, {ret = RET().RET_ERROR, her_act_id = actId, is_win = false, battle_report_id = 0})
        return
    end
    local attTeam = BB.makeMonsterTeam(num(act, "attack_id"), {power_scale = 3.0})
    if not attTeam or #(attTeam.units or {}) == 0 then
        attTeam = {
            name = "",
            base_id = actId,
            power = 50000,
            officer_level = 0,
            is_user = false,
            uid = 0,
            units = {{
                base_id = actId,
                monster_id = 0,
                level = 80,
                rank_lv = 5,
                star = 3,
                limit_lv = 0,
                power = 50000,
                pos = 5,
                is_leader = false,
            }},
        }
    end
    local defTeam = BB.makeMonsterTeam(num(act, "defense_id"), {power_scale = 0.4})
    if not defTeam or #(defTeam.units or {}) == 0 then
        defTeam = {
            name = "",
            base_id = 1401,
            power = 10000,
            officer_level = 0,
            is_user = false,
            uid = 0,
            units = {{
                base_id = 1401,
                monster_id = 0,
                level = 20,
                rank_lv = 0,
                star = 0,
                limit_lv = 0,
                power = 10000,
                pos = 5,
                is_leader = false,
            }},
        }
    end
    if attTeam and attTeam.units and attTeam.units[1] then
        attTeam.units[1].start_anger = BB.ANGER_MAX
    end
    local reportId = BB.fightAndStore({
        attacker = attTeam,
        defender = defTeam,
        max_round = 3,
        first_order = 1,
        demo = true,
    })
    r:reply(id, {
        ret = RET().RET_OK,
        her_act_id = actId,
        is_win = true,
        battle_report_id = reportId,
    })
end

function M.buildPicturePhoto(acc)
    local c = col(acc)
    local spMod = cfgModule("story_picture")
    local mods = acc.modules or {}
    -- Hitung progres Main Story (chapter & story_point) serta Branch Stage tertinggi
    local maxMainCh, maxMainPt = 1, 0
    local ch1Passed = false
    local isNewGuide = acc.role and acc.role.is_new_guide == true
    local ch1PassPt = isNewGuide and 6 or 13
    for k, ch in pairs(mods.chapters or {}) do
        local cid = tonumber(k) or 0
        if cid > 0 and cid < 1000 and type(ch) == "table" then
            local pt = tonumber(ch.story_point) or 0
            if ch.entered or pt > 0 then
                if cid > maxMainCh then
                    maxMainCh = cid
                    maxMainPt = pt
                elseif cid == maxMainCh and pt > maxMainPt then
                    maxMainPt = pt
                end
            end
            if cid == 1 and pt >= ch1PassPt then
                ch1Passed = true
            end
        end
    end
    local maxBranchStage = 0
    for k, st in pairs(mods.stages or {}) do
        local sid = tonumber(k) or 0
        local passed = type(st) == "table" and ((tonumber(st.star) or 0) > 0 or st.finished == true)
        if passed then
            if sid == 100107 or sid == 100104 then
                ch1Passed = true
            end
            if sid >= 200000 and sid < 300000 and sid > maxBranchStage then
                maxBranchStage = sid
            end
        end
    end
    if ch1Passed and maxMainCh == 1 and maxMainPt < 13 then
        -- Seluruh CG Bab 1 (way_value1=1, way_value2=1..13) terbuka bila Bab 1 tamat
        maxMainPt = 13
    end

    local resSet, resourceList, activityList = {}, {}, {}
    if spMod then
        for i = 1, spMod.length() do
            local row = spMod.indexOf(i)
            local pid = num(row, "id")
            local ptype = num(row, "type")
            local w1 = num(row, "way_value1")
            local w2 = num(row, "way_value2")
            local unlocked = false
            if ptype == 1 then
                unlocked = (maxMainCh > w1) or (maxMainCh == w1 and maxMainPt >= w2)
            elseif ptype == 3 then
                unlocked = (w1 > 0 and maxBranchStage >= w1)
            else
                unlocked = (c.picture_unlocked[tostring(pid)] == true)
                    or (c.res_photo_history[M.RES_PHOTO_PICTURE .. ":" .. pid] ~= nil)
                    or (c.favor_video_pictures[tostring(pid)] == true)
            end
            if pid > 0 and unlocked and not resSet[pid] then
                resSet[pid] = true
                table.insert(resourceList, pid)
                if c.picture_seen[tostring(pid)] then
                    table.insert(activityList, pid)
                end
            end
        end
    end
    table.sort(resourceList)
    table.sort(activityList)
    return resourceList, activityList
end

function M.onGetPicturePhoto(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local resourceList, activityList = M.buildPicturePhoto(acc)
    r:reply(id, {
        ret = RET().RET_OK,
        resource_list = resourceList,
        activity_list = activityList,
    })
end

function M.onActivePicturePhoto(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local pid = math.floor(tonumber(msg.id) or 0)
    if pid <= 0 or not cfgGet(cfgModule("story_picture"), pid) then
        r:reply(id, {ret = RET().RET_ERROR, id = pid})
        return
    end
    col(acc).picture_seen[tostring(pid)] = true
    save(acc)
    r:reply(id, {ret = RET().RET_OK, id = pid})
end

function M.onHeroFavorVideoPicture(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local pid = math.floor(tonumber(msg.picture_id) or 0)
    if pid <= 0 then
        r:reply(id, {ret = RET().RET_ERROR, picture_id = pid})
        return
    end
    local c = col(acc)
    c.favor_video_pictures[tostring(pid)] = true
    if cfgGet(cfgModule("story_picture"), pid) then
        c.picture_unlocked[tostring(pid)] = true
        M.recordResPhoto(acc, M.RES_PHOTO_PICTURE, pid, 1)
    end
    save(acc)
    r:reply(id, {ret = RET().RET_OK, picture_id = pid})
end

function M.onSkillBagResonance(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local c = col(acc)
    local added, touchedBase = {}, {}
    for _, rawId in ipairs(msg.ids or {}) do
        local uid = math.floor(tonumber(rawId) or 0)
        local sb = uid > 0 and c.silkbags[tostring(uid)] or nil
        if sb then
            local bid = tonumber(sb.base_id) or 0
            local key = tostring(bid)
            c.skillbag_resonance[key] = c.skillbag_resonance[key] or {}
            local dup = false
            for _, existing in ipairs(c.skillbag_resonance[key]) do
                if tonumber(existing) == uid then
                    dup = true
                    break
                end
            end
            if not dup then
                table.insert(c.skillbag_resonance[key], uid)
                table.insert(added, uid)
                touchedBase[bid] = true
            end
        end
    end
    if #added == 0 then
        r:reply(id, {ret = RET().RET_ERROR, ids = {}})
        return
    end
    save(acc)
    M.syncPower(r, acc)
    if MessageIDConst.ID_S2C_SingleSkillBagResonanceInfo then
        for bid in pairs(touchedBase) do
            r:push(MessageIDConst.ID_S2C_SingleSkillBagResonanceInfo, {
                resonance = M.buildOneSkillBagResonance(acc, bid),
            }, {silent = true})
        end
    end
    r:reply(id, {ret = RET().RET_OK, ids = added})
end

function M.onRemoveSkillBagResonance(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local sbId = math.floor(tonumber(msg.skill_bag_id) or 0)
    local c = col(acc)
    local arr = c.skillbag_resonance[tostring(sbId)]
    if sbId <= 0 or type(arr) ~= "table" or #arr == 0 then
        r:reply(id, {ret = RET().RET_ERROR, skill_bag_id = sbId})
        return
    end
    table.remove(arr)
    if #arr == 0 then
        c.skillbag_resonance[tostring(sbId)] = nil
    end
    save(acc)
    M.syncPower(r, acc)
    if MessageIDConst.ID_S2C_SingleSkillBagResonanceInfo then
        r:push(MessageIDConst.ID_S2C_SingleSkillBagResonanceInfo, {
            resonance = M.buildOneSkillBagResonance(acc, sbId),
        }, {silent = true})
    end
    -- Client HandBookSkillBagData:_s2cRemoveSkillBagResonance mengharapkan field id kosong agar melepas slot terakhir
    r:reply(id, {ret = RET().RET_OK, skill_bag_id = sbId})
end

-- =============================================================================
-- Bonus CP koleksi (skin dimiliki + pet/mount/soul/artifact_soul + HandBook hero_photo/skillbag_resonance), cap M.BONUS_CAP
-- =============================================================================
function M.collectionBonusPct(acc)
    local c = acc.modules and acc.modules.collection
    local pct = 0
    if type(c) == "table" then
        for k in pairs(c.skins or {}) do
            local sc = skinCfg(tonumber(k))
            if sc then
                pct = pct + (num(sc, "atk_per") + num(sc, "def_per") + num(sc, "hp_per")) / 3 / 1000
            end
        end
        for _, p in pairs(c.pets or {}) do
            if (p.team or 0) > 0 then
                pct = pct + 0.01 + 0.002 * (p.star or 0) + 0.0001 * (p.level or 1)
            end
        end
        for _, mid in pairs(c.mount_pos or {}) do
            local m = c.mounts and c.mounts[tostring(mid)]
            pct = pct + 0.01 + 0.0002 * (m and (tonumber(m.level) or 1) or 1)
        end
        for _, s in pairs(c.souls or {}) do
            pct = pct + (s.is_battle and 0.01 or 0) + 0.003 * (s.star or 0)
        end
        for _ in pairs(c.silkbag_equip or {}) do
            pct = pct + 0.002
        end
        -- PLAN FIX 24: Bonus CP aktivasi Galeri Jenderal & Jenderal Emas urut ketat per grade (+40% di atas baseline)
        local heroMod = cfgModule("hero")
        for k, active in pairs(c.hero_photo or {}) do
            if active then
                local hc = cfgGet(heroMod, tonumber(k) or 0)
                local color = hc and num(hc, "color") or 4
                local baseW = M.HERO_PHOTO_GRADE_BASE[color]
                if not baseW then
                    baseW = (color >= 7) and 0.0700 or 0.0040
                end
                pct = pct + baseW * M.HERO_PHOTO_BOOST_MULT
            end
        end
        -- PLAN FIX 11: Bonus CP dari Resonansi Jimat (Galeri Divine -> SkillBag)
        local sbMod = cfgModule("skill_bag")
        for sbId, bagIds in pairs(c.skillbag_resonance or {}) do
            if type(bagIds) == "table" and #bagIds > 0 then
                local sc = cfgGet(sbMod, tonumber(sbId) or 0)
                local perSlot = (sc and num(sc, "color") >= 7) and 0.008 or 0.004
                pct = pct + #bagIds * perSlot
            end
        end
    end
    local as = acc.modules and acc.modules.artifact_soul
    if type(as) == "table" and type(as.souls) == "table" then
        for _, s in pairs(as.souls) do
            pct = pct + 0.005 + 0.002 * (tonumber(s.star) or 0) + math.min((tonumber(s.cul_val) or 0) * 0.00005, 0.05)
        end
    end
    -- PLAN FIX 17: bonus CP koleksi endgame (ImmortalArtifact, Magic, Avatar, GodSoul, Wizard)
    local okEG, EG = pcall(require, "app.offline.handlers.EndgameSystemsHandler")
    if okEG and EG and EG.endgameBonusPct then
        pct = pct + (tonumber(EG.endgameBonusPct(acc)) or 0)
    end
    pct = math.min(pct, M.BONUS_CAP)
    acc.modules = acc.modules or {}
    acc.modules.growth = acc.modules.growth or {}
    acc.modules.growth.collection_pct = pct
    return pct
end

function M.syncPower(r, acc)
    local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
    if okH and HT and HT.syncPower then
        pcall(HT.syncPower, r, acc, nil)
    end
end

function M.pushInitialData(r, acc)
    if MessageIDConst.ID_S2C_GetArtifactSouls then
        r:push(MessageIDConst.ID_S2C_GetArtifactSouls, {artifacts = M.buildArtifactSouls(acc)})
    end
    -- PLAN FIX 21: Push progres Eksplorasi Spirit saat C2S_Flush agar status passed & kunci Stage 2/3 selalu sinkron
    if MessageIDConst.ID_S2C_GetArtifact then
        r:push(MessageIDConst.ID_S2C_GetArtifact, {ret = RET().RET_OK, artifacts = M.buildAllArtifacts(acc), artifact_evts = {}}, {silent = true})
    end
    -- PLAN FIX 17: Push Pusaka Langit (SupremeTreasure) & Talenta (Silkbag) saat C2S_Flush
    if MessageIDConst.ID_S2C_GetSupremeTreasure then
        r:push(MessageIDConst.ID_S2C_GetSupremeTreasure, M.buildSupremeTreasure(acc))
    end
    if MessageIDConst.ID_S2C_GetSilkbag then
        r:push(MessageIDConst.ID_S2C_GetSilkbag, {silkbags = M.buildSilkbags(acc)})
    end
    -- PLAN FIX 11: Push Item Log (HandBook) saat login/Flush — GetResPhoto lebih dulu, lalu GetActiveHeroPhoto
    M.pushResPhoto(r, acc)
    if MessageIDConst.ID_S2C_GetActiveHeroPhoto then
        r:push(MessageIDConst.ID_S2C_GetActiveHeroPhoto, {
            hero_photo = M.buildActiveHeroPhoto(acc),
        })
    end
    local resonances = M.buildAllSkillBagResonance(acc)
    if #resonances > 0 and MessageIDConst.ID_S2C_AllSkillBagResonanceInfo then
        r:push(MessageIDConst.ID_S2C_AllSkillBagResonanceInfo, {resonances = resonances})
    end
    local favorPics = M.buildFavorVideoPictures(acc)
    if #favorPics > 0 and MessageIDConst.ID_S2C_GetFavorVideoPictureInfo then
        r:push(MessageIDConst.ID_S2C_GetFavorVideoPictureInfo, {picture_id = favorPics})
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
    reg("ID_C2S_UseItem", onUseItem)
    reg("ID_C2S_DropRune", onDropRune)
    reg("ID_C2S_SyntheticFragments", onSyntheticFragments)
    reg("ID_C2S_EquipSkin", onEquipSkin)
    reg("ID_C2S_UnlockSkin", onUnlockSkin)
    reg("ID_C2S_UseSkinTicket", onUseSkinTicket)
    reg("ID_C2S_HeroSkinAct", onHeroSkinAct)
    reg("ID_C2S_PetOnTeam", onPetOnTeam)
    reg("ID_C2S_PetLevelUp", onPetLevelUp)
    reg("ID_C2S_PetStarUp", onPetStarUp)
    reg("ID_C2S_ActivePetPhoto", onActivePetPhoto)
    reg("ID_C2S_FightsSetPet", onFightsSetPet)
    reg("ID_C2S_EquipSilkbag", onEquipSilkbag)
    reg("ID_C2S_ExchangeSilkbag", onExchangeSilkbag)
    -- ID_C2S_GetMountInfo didelegasikan satu pintu ke EndgameSystemsHandler.lua (PLAN FIX 17)
    reg("ID_C2S_MountEquipOnTeam", onMountEquipOnTeam)
    reg("ID_C2S_MountEquipOffTeam", onMountEquipOffTeam)
    reg("ID_C2S_MountUsePellets", onMountUsePellets)
    reg("ID_C2S_GetBattleSoulInfo", onGetBattleSoulInfo)
    reg("ID_C2S_ActiveBattleSoul", onActiveBattleSoul)
    reg("ID_C2S_UpgradeBattleSoulStar", onUpgradeBattleSoulStar)
    reg("ID_C2S_ActiveBattleSoulPhoto", onActiveBattleSoulPhoto)
    -- Spirit / ArtifactSoul & Gems
    reg("ID_C2S_GetArtifactSouls", onGetArtifactSouls)
    reg("ID_C2S_ArtifactSoulUnlock", onArtifactSoulUnlock)
    reg("ID_C2S_ArtifactSoulStarLevelUp", onArtifactSoulStarLevelUp)
    reg("ID_C2S_ArtifactSoulLevelUp", onArtifactSoulLevelUp)
    reg("ID_C2S_StarArtifactSoul", onStarArtifactSoul)
    reg("ID_C2S_GetArtifactGemsInfo", onGetArtifactGemsInfo)
    -- Eksplorasi Spirit / Artifact Merge
    reg("ID_C2S_GetArtifact", onGetArtifact)
    reg("ID_C2S_ArtifactCall", onArtifactCall)
    reg("ID_C2S_ArtifactCompose", onArtifactCompose)
    reg("ID_C2S_ArtifactMove", onArtifactMove)
    reg("ID_C2S_ArtifactClear", onArtifactClear)
    reg("ID_C2S_ArtifactComplete", onArtifactComplete)
    reg("ID_C2S_ArtifactEventOp", onArtifactEventOp)
    reg("ID_C2S_ArtifactEventOpBegin", onArtifactEventOpBegin)
    -- Pusaka Langit / Supreme Treasure & Treasure
    reg("ID_C2S_GetTreasure", onGetTreasure)
    reg("ID_C2S_GetSupremeTreasure", onGetSupremeTreasure)
    reg("ID_C2S_DrawSupremeTreasure", onDrawSupremeTreasure)
    reg("ID_C2S_ChargeSupremeTreasure", onChargeSupremeTreasure)
    reg("ID_C2S_UseSupremeTreasure", onUseSupremeTreasure)
    reg("ID_C2S_GetSupTreasureRecord", onGetSupTreasureRecord)
    -- PLAN FIX 11: Item Log (HandBook)
    reg("ID_C2S_GetResPhoto", M.onGetResPhoto)
    reg("ID_C2S_ActiveHeroPhoto", M.onActiveHeroPhoto)
    reg("ID_C2S_HeroSkillAct", M.onHeroSkillAct)
    reg("ID_C2S_GetPicturePhoto", M.onGetPicturePhoto)
    reg("ID_C2S_ActivePicturePhoto", M.onActivePicturePhoto)
    reg("ID_C2S_HeroFavorVideoPicture", M.onHeroFavorVideoPicture)
    reg("ID_C2S_SkillBagResonance", M.onSkillBagResonance)
    reg("ID_C2S_RemoveSkillBagResonance", M.onRemoveSkillBagResonance)
end

return M
