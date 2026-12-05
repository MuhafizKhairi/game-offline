-- =============================================================================
-- GachaHandler.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_6 / Plan 18 : Recruit / Draw Card, Wish List, Pity, Banner Emas & katalog koleksi
--
--   * C2S_RecruitInfo / RecruitNormal (Recruit biasa, 招募令 item 6) /
--     RecruitGoldOne / RecruitGoldTen (Recruit lanjutan, 招贤令 item 7; autobuys dari
--     toko dibeli dulu lewat ShopHandler.buy)
--       - peluang warna dasar (draw_rate_show lv1): biru 70.05%, ungu 25%, oranye 4.7%,
--         merah 0.25%; bonus level kolam (draw_levelup, +10 EXP/tarikan lanjutan)
--       - pengali G_OfflineDB setting gacha_rate_mult (RATE_ORI 1x / RATE_2X / RATE_5X)
--         berlaku utk oranye & merah
--       - Pity: oranye dijamin pada tarikan ke-30 (draw.lua id 10 number 29+1), merah
--         pada draw_lucky[draw_level] (400 -> 200) = hit_num {merah, oranye}
--       - batas harian recruit.recruit_max (2000)
--       - +perak per tarikan (silver_1 = 1000 biasa / silver_2 = 2000 lanjutan)
--   * Wish List (C2S_GetWishList / C2S_SetWishSlot): slot 1-2 hero oranye, slot 3 hero
--     merah (hero.wish_open = 1). Oranye keluar -> 30% (wish_chance_5) hero wish;
--     merah keluar -> 60% (wish_chance_6_1), bila gagal merah berikutnya 100%
--     (wish_chance_6_2, weight 100000 = "Will Be"). Slot yang didapat -> is_finish
--     (reset saat ganti hari).
--   * C2S_DrawRewardGet: hadiah kumulatif recruit lanjutan (draw_reward.times).
--   * Hero Merah/Emas dari gacha -> S2C_RollNotice berkilau (paomadeng 32/33, 31 Lucky).
--   * Banner Emas / Mythic (GachaHandler.drawBanner(acc, op, "golden", n)): kolam
--     hero emas (color 7) + hero merah tersembunyi (is_show = 0) -> dipakai event
--     Gacha Batch 7 (ActNezha*/Golden Hero) & Gift Code.
--   * GachaHandler.collectionCatalog(): audit 100% hero (hero.lua type 2) masuk minimal
--     satu kolam (Recruit / Wish / Banner Emas). Skin/Pet/Mount/Battle Soul tidak punya
--     handler protokol di versi ini -> GachaHandler.grantSelector() (Peti Pilihan
--     universal) siap dipakai Gift Code / Event Batch 7.
--
-- State akun: acc.modules.gacha = {
--     types = {["1"|"2"] = {day, daily, total, red_hit, orange_hit, week_key, week}},
--     total, draw_level, draw_exp, award_ids = {times...},
--     wish = {day, red_willbe, slots = {["1".."3"] = {hero, finish}}},
--     banner = {["golden"] = {total, red_hit}} }
-- =============================================================================

local GachaHandler = {}

local Inv = require("app.offline.OfflineInventory")

GachaHandler.TYPE_NORMAL = 1
GachaHandler.TYPE_GOLD   = 2
GachaHandler.ORANGE_PITY = 20            -- PLAN FIX 21: diturunkan dari 30 -> 20
GachaHandler.DEFAULT_RED_PITY = 150      -- PLAN FIX 21: diturunkan dari 400 -> 150
GachaHandler.SPECIAL_RED_RATE = 800      -- PLAN FIX 21: Special Draw Merah 8.0% (dari 3.5%)
GachaHandler.SPECIAL_ORANGE_RATE = 2500  -- PLAN FIX 21: Special Draw Oranye 25.0% (dari 18.0%)
GachaHandler.EXP_PER_GOLD_DRAW = 10      -- draw_parameter normal_cost_exp
GachaHandler.WISH_ORANGE  = 30000        -- wish_chance_5   (/100000)
GachaHandler.WISH_RED_1   = 60000        -- wish_chance_6_1
GachaHandler.WISH_RED_2   = 100000       -- wish_chance_6_2
GachaHandler.WISH_FULL    = 100000
GachaHandler.SILVER = {[1] = 1000, [2] = 2000}

-- PLAN FIX 21: persen dasar (x100 = basis 10000): boosted Oranye & Merah
--   TYPE_GOLD   (Thousand Realm): Oranye 15.0% (1500), Merah 6.0% (600), Ungu 25.0% (2500), Biru 54.0% (5400)
--   TYPE_NORMAL (Biasa)         : Oranye 10.0% (1000), Merah 2.0% (200), Ungu 25.0% (2500), Biru 63.0% (6300)
GachaHandler.BASE_RATE = {
    [1] = {[3] = 6300, [4] = 2500, [5] = 1000, [6] = 200},
    [2] = {[3] = 5400, [4] = 2500, [5] = 1500, [6] = 600},
}
-- bonus relatif per level kolam (100% sesuai draw_rate_show.lua): % tambahan untuk oranye / merah
GachaHandler.LEVEL_BONUS_ORANGE = {0, 5, 10, 16, 22, 28, 34, 41, 48, 55, 71, 88, 106, 127, 150}
GachaHandler.LEVEL_BONUS_RED    = {0, 0, 0, 0, 4, 8, 12, 14, 24, 33, 40, 52, 60, 80, 100}

local function log(fmt, ...)
    print("[GachaHandler] " .. string.format(fmt, ...))
end

local function cfgModule(name)
    local ok, m = pcall(require, "app.config." .. name)
    if ok then
        return m
    end
    return nil
end

local function cfgGet(mod, ...)
    if not mod then
        return nil
    end
    local ok, v = pcall(mod.get, ...)
    if ok then
        return v
    end
    return nil
end

local function field(cfg, key, default)
    local ok, v = pcall(function() return cfg[key] end)
    if ok and v ~= nil then
        return v
    end
    return default
end

local function modOf(acc, name)
    acc.modules = acc.modules or {}
    if type(acc.modules[name]) ~= "table" then
        acc.modules[name] = {}
    end
    return acc.modules[name]
end

local function today(acc)
    local d = G_OfflineDB:getServerDay(acc.server_id)
    return d > 0 and d or 1
end

local function now(acc)
    return G_OfflineDB:getServerTime(acc.server_id)
end

local function weekKey(acc)
    local d = os.date("*t", now(acc))
    d.hour, d.min, d.sec = 12, 0, 0
    return math.floor((math.floor(os.time(d) / 86400) + 3) / 7)
end

-- RNG lokal (campur os.time + os.clock agar hasil tiap sesi acak alami)
local rngState = ((os.time() + math.floor((os.clock() or 0) * 100000)) % 2147483647) + 7
local function rand(n)
    rngState = (rngState * 1103515245 + 12345) % 2147483648
    if not n or n <= 1 then
        return 1
    end
    return math.floor(rngState / 65536) % n + 1
end
function GachaHandler.setSeed(seed)
    rngState = (math.floor(tonumber(seed) or 1) % 2147483647) + 1
end

local function param(key, default)
    local mod = cfgModule("parameter")
    local row = cfgGet(mod, key)
    local v = row and tonumber(field(row, "content", nil))
    return v or default
end

-- -----------------------------------------------------------------------------
-- Kolam hero
-- -----------------------------------------------------------------------------
local pools = nil

function GachaHandler.pools()
    if pools then
        return pools
    end
    pools = {byColor = {}, wish = {}, golden = {}, hidden = {}, all = {}}
    local hero = cfgModule("hero")
    if hero then
        for i = 1, hero.length() do
            local h = hero.indexOf(i)
            local htype = field(h, "type", 0)
            local color = field(h, "color", 0)
            local show = field(h, "is_show", 0)
            if htype == 2 and color >= 3 then
                table.insert(pools.all, {id = h.id, color = color, show = show})
                if show ~= 0 and color <= 6 then
                    pools.byColor[color] = pools.byColor[color] or {}
                    table.insert(pools.byColor[color], h.id)
                    if field(h, "wish_open", 0) == 1 and (color == 5 or color == 6) then
                        pools.wish[h.id] = color
                    end
                elseif color >= 7 then
                    table.insert(pools.golden, h.id)
                elseif color == 5 or color == 6 then
                    table.insert(pools.hidden, h.id)   -- oranye/merah tersembunyi (is_show = 0)
                end
            end
        end
    end
    for _, list in pairs(pools.byColor) do
        table.sort(list)
    end
    table.sort(pools.golden)
    table.sort(pools.hidden)
    return pools
end

function GachaHandler.heroColor(baseId)
    local h = cfgGet(cfgModule("hero"), baseId)
    return h and field(h, "color", 0) or 0
end

-- -----------------------------------------------------------------------------
-- State
-- -----------------------------------------------------------------------------
function GachaHandler.state(acc)
    local g = modOf(acc, "gacha")
    g.types = g.types or {}
    g.total = g.total or 0
    g.draw_level = g.draw_level or 1
    g.draw_exp = g.draw_exp or 0
    g.award_ids = g.award_ids or {}
    g.special_up_heroes = g.special_up_heroes or {}
    g.wish = g.wish or {slots = {}, red_willbe = false, day = 0}
    g.wish.slots = g.wish.slots or {}
    g.banner = g.banner or {}
    local d = today(acc)
    if g.wish.day ~= d then
        g.wish.day = d
        for _, s in pairs(g.wish.slots) do
            s.finish = false
        end
    end
    return g
end

local function typeState(acc, t)
    local g = GachaHandler.state(acc)
    local key = tostring(t)
    local s = g.types[key]
    if not s then
        s = {day = 0, daily = 0, total = 0, red_hit = 0, orange_hit = 0, week_key = 0, week = 0}
        g.types[key] = s
    end
    local d = today(acc)
    if s.day ~= d then
        s.day, s.daily = d, 0
    end
    local wk = weekKey(acc)
    if s.week_key ~= wk then
        s.week_key, s.week = wk, 0
    end
    return s
end

local function redPity(level)
    local mod = cfgModule("draw_parameter")
    local row = cfgGet(mod, "draw_lucky")
    local str = row and field(row, "content", nil)
    if type(str) == "string" then
        for lv, n in string.gmatch(str, "(%d+):(%d+)") do
            if tonumber(lv) == level then
                -- PLAN FIX 21: Skalakan pity merah proporsional dari basis 400 -> DEFAULT_RED_PITY (150 di lv1 -> 75 di lv15)
                local raw = tonumber(n) or 400
                return math.max(math.min(math.floor(raw * GachaHandler.DEFAULT_RED_PITY / 400), GachaHandler.DEFAULT_RED_PITY), 50)
            end
        end
    end
    return GachaHandler.DEFAULT_RED_PITY
end
GachaHandler.redPity = redPity

function GachaHandler.buildRecruitInfo(acc)
    local g = GachaHandler.state(acc)
    local infos = {}
    for t = 1, 2 do
        local s = typeState(acc, t)
        table.insert(infos, {
            recruit_type = t,
            daily_cnt = s.daily,
            total_cnt = s.total,
            hit_num = {s.red_hit, s.orange_hit},
            draw_level = g.draw_level,
            draw_exp = g.draw_exp,
            award_ids = (t == GachaHandler.TYPE_GOLD) and g.award_ids or {},
            week_cnt = s.week,
        })
    end
    return {ret = MessageErrorConst.RET_OK, recruit_infos = infos, total_cnt = g.total}
end

-- -----------------------------------------------------------------------------
-- Inti undian
-- -----------------------------------------------------------------------------
local function rateMult()
    local m = tonumber(G_OfflineDB:getSetting("gacha_rate_mult")) or 1
    if m < 1 then
        m = 1
    end
    return m
end

-- tabel peluang warna -> {[color] = bobot basis 10000}
function GachaHandler.colorRates(t, level)
    local base = GachaHandler.BASE_RATE[t] or GachaHandler.BASE_RATE[1]
    local m = rateMult()
    local lv = math.max(1, math.min(level or 1, #GachaHandler.LEVEL_BONUS_ORANGE))
    local orange = base[5]
    local red = base[6]
    if t == GachaHandler.TYPE_GOLD then
        orange = math.floor(orange * (100 + GachaHandler.LEVEL_BONUS_ORANGE[lv]) / 100)
        red = math.floor(red * (100 + GachaHandler.LEVEL_BONUS_RED[lv]) / 100)
    end
    orange, red = orange * m, red * m
    local purple = base[4]
    local blue = math.max(10000 - purple - orange - red, 0)
    return {[3] = blue, [4] = purple, [5] = orange, [6] = red}
end

local function rollColor(rates)
    local total = 0
    for c = 3, 6 do
        total = total + (rates[c] or 0)
    end
    local r = rand(total)
    for c = 3, 6 do
        r = r - (rates[c] or 0)
        if r <= 0 then
            return c
        end
    end
    return 3
end

local function pickFrom(list)
    if not list or #list == 0 then
        return nil
    end
    return list[rand(#list)]
end

-- pilih hero warna `color` dengan aturan Wish List (lanjutan saja)
local function pickHero(acc, t, color)
    local p = GachaHandler.pools()
    if t == GachaHandler.TYPE_GOLD and (color == 5 or color == 6) then
        local g = GachaHandler.state(acc)
        local slots = g.wish.slots
        if color == 5 then
            local cands = {}
            for i = 1, 2 do
                local s = slots[tostring(i)]
                if s and (s.hero or 0) > 0 and not s.finish then
                    table.insert(cands, i)
                end
            end
            if #cands > 0 and rand(100000) <= GachaHandler.WISH_ORANGE then
                local i = cands[rand(#cands)]
                slots[tostring(i)].finish = true
                return slots[tostring(i)].hero, true
            end
        else
            local s = slots["3"]
            if s and (s.hero or 0) > 0 and not s.finish then
                local chance = g.wish.red_willbe and GachaHandler.WISH_RED_2 or GachaHandler.WISH_RED_1
                if rand(100000) <= chance then
                    s.finish = true
                    g.wish.red_willbe = false
                    return s.hero, true
                end
                g.wish.red_willbe = true
            end
        end
    end
    local id = pickFrom(p.byColor[color])
    while not id and color > 3 do
        color = color - 1
        id = pickFrom(p.byColor[color])
    end
    return id, false
end

local function addLevelExp(g, exp)
    g.draw_exp = g.draw_exp + exp
    local mod = cfgModule("draw_levelup")
    if not mod then
        return
    end
    while true do
        local nextRow = cfgGet(mod, g.draw_level + 1)
        if not nextRow or (nextRow.exp or 0) <= 0 or g.draw_exp < nextRow.exp then
            break
        end
        g.draw_exp = g.draw_exp - nextRow.exp
        g.draw_level = g.draw_level + 1
    end
end

-- satu tarikan -> baseId, color, isWish
function GachaHandler.drawOne(acc, t)
    local g = GachaHandler.state(acc)
    local s = typeState(acc, t)
    local color
    local redLimit = redPity(g.draw_level)
    if t == GachaHandler.TYPE_GOLD and s.red_hit + 1 >= redLimit then
        color = 6
    elseif s.orange_hit + 1 >= GachaHandler.ORANGE_PITY then
        color = 5
        local rates = GachaHandler.colorRates(t, g.draw_level)
        if (rates[6] or 0) > 0 and rand(10000) <= rates[6] then
            color = 6
        end
    else
        color = rollColor(GachaHandler.colorRates(t, g.draw_level))
    end
    local heroId, isWish = pickHero(acc, t, color)
    local realColor = GachaHandler.heroColor(heroId)
    if realColor > 0 then
        color = realColor
    end
    if color >= 6 then
        s.red_hit, s.orange_hit = 0, 0
    elseif color == 5 then
        s.orange_hit = 0
        s.red_hit = s.red_hit + 1
    else
        s.orange_hit = s.orange_hit + 1
        s.red_hit = s.red_hit + 1
    end
    s.daily = s.daily + 1
    s.total = s.total + 1
    s.week = s.week + 1
    g.total = g.total + 1
    if t == GachaHandler.TYPE_GOLD then
        addLevelExp(g, GachaHandler.EXP_PER_GOLD_DRAW)
    end
    return heroId, color, isWish
end

-- -----------------------------------------------------------------------------
-- RollNotice hero langka
-- -----------------------------------------------------------------------------
function GachaHandler.buildRareNotice(acc, baseId, color, lucky)
    local okG, Gen = pcall(require, "app.offline.OfflineRollNoticeGenerator")
    local ids = okG and Gen.NOTICE and Gen.NOTICE.RECRUIT_BY_COLOR or {[6] = 32, [7] = 33}
    local noticeId = ids[math.min(color, 7)] or 32
    if lucky and okG and Gen.NOTICE.RECRUIT_LUCKY then
        noticeId = Gen.NOTICE.RECRUIT_LUCKY
    end
    local name = (acc.name and acc.name ~= "") and acc.name or ("Slot #" .. tostring(acc.slot))
    name = string.gsub(name, "[,#|]", "")
    return {
        msg = string.format("%s|1|%d,%d|12", name, (acc.role and acc.role.officer_level) or 0, baseId),
        notice_type = 3,
        notice_id = noticeId,
        location = (okG and Gen.LOCATION) or {1},
        send_id = acc.uid,
        send_time = now(acc),
    }
end

local function announce(r, acc, awards)
    for _, a in ipairs(awards) do
        if a.type == Inv.TYPE_HERO then
            local color = GachaHandler.heroColor(a.value)
            if color >= 6 then
                r:push(MessageIDConst.ID_S2C_RollNotice, GachaHandler.buildRareNotice(acc, a.value, color, a.lucky),
                       {silent = true})
            end
        end
    end
end

-- -----------------------------------------------------------------------------
-- Recruit
-- -----------------------------------------------------------------------------
local function recruitCfg(t)
    return cfgGet(cfgModule("recruit"), t)
end

-- n tarikan tipe t: biaya item recruit, perak, hero. return awards, nil, recycleState | nil, retName
function GachaHandler.recruit(r, acc, t, n, autobuys, isRecycle)
    isRecycle = (isRecycle == true)
    local cfg = recruitCfg(t) or {}
    local s = typeState(acc, t)
    local g = GachaHandler.state(acc)
    local isNewGuide = acc and acc.role and acc.role.is_new_guide == true
    local curGuideId = tonumber(acc and acc.role and acc.role.guide_id) or 0
    if acc and acc.role and type(acc.role.new_guide_ids) == "table" then
        for _, gid in ipairs(acc.role.new_guide_ids) do
            local ng = tonumber(gid) or 0
            if ng > curGuideId then
                curGuideId = ng
            end
        end
    end
    local isTutorialGold = (t == GachaHandler.TYPE_GOLD) and isNewGuide and (
        curGuideId < 1300
        or (n == 1 and not g.tutorial_gold_one_done)
        or (n == 10 and not g.tutorial_gold_ten_done)
    )
    local maxDaily = cfg.recruit_max or 2000
    if (not isTutorialGold) and s.daily + n > maxDaily then
        return nil, "RET_ERROR"
    end
    local op = Inv.newOp(acc)
    -- beli token dari toko lebih dulu (ShopCheck.tryToCostGoods -> autobuys)
    if autobuys and #autobuys > 0 then
        local okS, SH = pcall(require, "app.offline.handlers.ShopHandler")
        if okS then
            for _, ab in ipairs(autobuys) do
                local cnt = tonumber(ab.count) or 0
                if cnt > 0 then
                    local res, err = SH.buy(acc, op, tonumber(ab.shop_id) or 0, tonumber(ab.good_id) or 0, cnt)
                    if not res and not isTutorialGold then
                        Inv.flush(r, op)
                        return nil, err
                    end
                end
            end
        end
    end
    local itemId = cfg.cost_item_id or (t == GachaHandler.TYPE_GOLD and 7 or 6)
    local need = (n >= 10) and (cfg.cost10_item_num or 10) or ((cfg.cost_item_num or 1) * n)
    local haveItem = Inv.getItem(acc, itemId)
    if haveItem < need then
        if isTutorialGold then
            -- Selama fase tutorial New Guide 2.0 (zhaomu1 & zhaomu2), jangan pernah gagal meski token kurang
            if haveItem > 0 then
                Inv.cost(acc, op, Inv.TYPE_ITEM, itemId, haveItem)
            end
        else
            Inv.flush(r, op)
            return nil, "RET_ITEM_NOT_ENOUGH"
        end
    else
        Inv.cost(acc, op, Inv.TYPE_ITEM, itemId, need)
    end
    local awards = {}
    local recycleState = 0
    local function grantRoll(heroId, lucky, allowRecycle)
        local bitIdx = #awards
        local recycled = false
        if allowRecycle and isRecycle and GachaHandler.heroColor(heroId) == 3 then
            local finfo = Inv.heroFragmentInfo(heroId)
            if finfo and finfo.recycle_type > 0 and finfo.recycle_size > 0 and finfo.fragment_num > 0 then
                Inv.add(acc, op, finfo.recycle_type, finfo.recycle_value, finfo.recycle_size * finfo.fragment_num)
                recycleState = recycleState + (2 ^ bitIdx)
                recycled = true
            end
        end
        if not recycled then
            Inv.add(acc, op, Inv.TYPE_HERO, heroId, 1)
        end
        table.insert(awards, {type = Inv.TYPE_HERO, value = heroId, size = 1, lucky = lucky == true})
    end
    local autoPlacedFormation = false
    if isNewGuide and t == GachaHandler.TYPE_GOLD and n == 1 and not g.tutorial_gold_one_done then
        g.tutorial_gold_one_done = true
        -- Tarikan 1x pertama tutorial (zhaomu1): berikan Kong Kong (2401) sebagai hero ke-3.
        -- Di game asli, slot 1 = MC, slot 2 = Kong Kong (di-upgrade saat shengji1), slot 3 = Elder Sister Yan (2402).
        local _, _, _ = GachaHandler.drawOne(acc, t)
        local tutHeroId = 2401
        grantRoll(tutHeroId, false, false)
        local f = acc.modules and acc.modules.formation
        local heroes = acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}
        if f and type(f.hero_ids) == "table" then
            local newestId = nil
            for _, h in pairs(heroes) do
                if tonumber(h.base_id) == tutHeroId and not h.is_main then
                    if not newestId or (tonumber(h.id) or 0) > newestId then
                        newestId = tonumber(h.id)
                    end
                end
            end
            if newestId then
                local slot2Id = tonumber(f.hero_ids[2]) or 0
                local slot3Id = tonumber(f.hero_ids[3]) or 0
                local slot2Hero = slot2Id > 0 and heroes[tostring(slot2Id)] or nil
                if slot2Id == 0 then
                    f.hero_ids[2] = newestId
                    autoPlacedFormation = true
                elseif slot3Id == 0 and slot2Hero and tonumber(slot2Hero.base_id) == 2402 then
                    -- Geser Sister Yan (2402) ke slot 3 dan pasang Kong Kong (2401) di slot 2
                    -- agar posisi tempur Sister Yan (pos 6) tetap & shengji1 (ids[2]) meng-upgrade Kong Kong.
                    f.hero_ids[3] = slot2Id
                    f.hero_ids[2] = newestId
                    if type(f.embattle) == "table" and tonumber(f.embattle[2]) == 6 then
                        f.embattle[2], f.embattle[3] = 4, 6
                    end
                    autoPlacedFormation = true
                elseif slot3Id == 0 then
                    f.hero_ids[3] = newestId
                    autoPlacedFormation = true
                end
            end
        end
    elseif isNewGuide and t == GachaHandler.TYPE_GOLD and n == 10 and not g.tutorial_gold_ten_done then
        g.tutorial_gold_ten_done = true
        -- Tarikan 10x pertama tutorial (zhaomu2): 100% acak (tidak dipatok Chang'e),
        -- dijamin minimal 1 jenderal Oranye ke atas (bisa dapat 2-3+ Oranye atau bahkan Merah bila hoki).
        local inForm = {}
        local f = acc.modules and acc.modules.formation
        local heroes = acc.modules and acc.modules.heroes and acc.modules.heroes.list or {}
        for _, hid in ipairs((f and f.hero_ids) or {}) do
            local h = heroes[tostring(hid)]
            if h and h.base_id then
                inForm[tonumber(h.base_id)] = true
            end
        end
        local redBefore = s.red_hit or 0
        local orangeBefore = s.orange_hit or 0
        local rolls = {}
        local hasHighTier = false
        for i = 1, n do
            local heroId, color, isWish = GachaHandler.drawOne(acc, t)
            if heroId then
                local realCol = GachaHandler.heroColor(heroId)
                if realCol > 0 then
                    color = realCol
                end
                if color >= 5 and not inForm[heroId] then
                    hasHighTier = true
                end
                table.insert(rolls, {heroId = heroId, color = color, isWish = isWish})
            end
        end
        if not hasHighTier and #rolls > 0 then
            -- Belum ada Oranye+ dari 10 tarikan acak -> ganti 1 slot acak (1..10) dengan jenderal Oranye+ acak
            local guarIdx = rand(#rolls)
            local rates = GachaHandler.colorRates(t, g.draw_level)
            local gColor = 5
            if (rates[6] or 0) > 0 and rand(10000) <= math.max((rates[6] or 50) * 2, 100) then
                gColor = 6
            end
            local gHero, gWish = pickHero(acc, t, gColor)
            if not gHero or inForm[gHero] then
                local list = GachaHandler.pools().byColor[gColor] or GachaHandler.pools().byColor[5] or {}
                local cands = {}
                for _, candId in ipairs(list) do
                    if not inForm[candId] then
                        table.insert(cands, candId)
                    end
                end
                gHero = pickFrom(#cands > 0 and cands or list)
                gWish = false
            end
            if gHero then
                rolls[guarIdx] = {heroId = gHero, color = GachaHandler.heroColor(gHero), isWish = gWish}
                -- Sinkronkan ulang hit_num pity sesuai urutan 10 tarikan akhir
                local rHit, oHit = redBefore, orangeBefore
                for _, item in ipairs(rolls) do
                    if (item.color or 0) >= 6 then
                        rHit, oHit = 0, 0
                    elseif (item.color or 0) == 5 then
                        oHit = 0
                        rHit = rHit + 1
                    else
                        oHit = oHit + 1
                        rHit = rHit + 1
                    end
                end
                s.red_hit, s.orange_hit = rHit, oHit
            end
        end
        for _, item in ipairs(rolls) do
            grantRoll(item.heroId, item.isWish, true)
        end
    else
        for _ = 1, n do
            local heroId, color, isWish = GachaHandler.drawOne(acc, t)
            if heroId then
                grantRoll(heroId, isWish, true)
            end
        end
    end
    local silver = (GachaHandler.SILVER[t] or 0) * n
    if silver > 0 then
        Inv.add(acc, op, Inv.TYPE_RESOURCE, Inv.RES_GOLD, silver)
    end
    Inv.flush(r, op)
    if autoPlacedFormation then
        local okH, HT = pcall(require, "app.offline.handlers.HeroAndTeamHandler")
        if okH and HT and HT.recalcPower then
            HT.recalcPower(acc)
        end
        local okL, LH = pcall(require, "app.offline.handlers.LoginHandler")
        if okL and LH then
            if MessageIDConst.ID_S2C_GetFormation and LH.buildFormation then
                r:push(MessageIDConst.ID_S2C_GetFormation, LH.buildFormation(acc), {silent = true})
            end
            if MessageIDConst.ID_S2C_GetUser and LH.buildUser then
                r:push(MessageIDConst.ID_S2C_GetUser, {user = LH.buildUser(acc)}, {silent = true})
            end
        end
    end
    local okPS, PS = pcall(require, "app.offline.OfflineProgressSync")
    if okPS and PS and PS.sync then
        pcall(PS.sync, r, acc, {"gacha", "hero"})
    elseif isNewGuide then
        local okL, LH = pcall(require, "app.offline.handlers.LoginHandler")
        if okL and LH and LH.syncAimGuide then
            LH.syncAimGuide(r, acc, true)
        end
    end
    announce(r, acc, awards)
    -- Daily Quest counter (Batch 7) - konvensi ArenaAndPvpHandler.bumpDaily
    local okA, AH = pcall(require, "app.offline.handlers.ArenaAndPvpHandler")
    if okA and AH.bumpDaily then
        AH.bumpDaily(acc, t == GachaHandler.TYPE_GOLD and "recruit_gold" or "recruit_normal", n)
    end
    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
    if okDE and DE and DE.notifyProgress then
        pcall(DE.notifyProgress, r, acc, 70201, n)
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    local clean = {}
    for _, a in ipairs(awards) do
        table.insert(clean, {type = a.type, value = a.value, size = a.size})
    end
    return clean, nil, recycleState
end

-- -----------------------------------------------------------------------------
-- Wish List
-- -----------------------------------------------------------------------------
function GachaHandler.buildWishSlots(acc)
    local g = GachaHandler.state(acc)
    local list = {}
    for i = 1, 3 do
        local s = g.wish.slots[tostring(i)] or {}
        local weight = (i == 3) and (g.wish.red_willbe and GachaHandler.WISH_RED_2 or GachaHandler.WISH_RED_1)
                       or GachaHandler.WISH_ORANGE
        table.insert(list, {slot_id = i, hero_id = s.hero or 0, weight = weight, is_finish = s.finish == true})
    end
    return list
end

function GachaHandler.setWish(acc, slot, heroId)
    local g = GachaHandler.state(acc)
    slot, heroId = tonumber(slot) or 0, tonumber(heroId) or 0
    if slot < 1 or slot > 3 then
        return false
    end
    local cur = g.wish.slots[tostring(slot)]
    if cur and cur.finish and cur.hero ~= heroId then
        return false
    end
    if heroId ~= 0 then
        local color = GachaHandler.pools().wish[heroId]
        if not color or (slot == 3 and color ~= 6) or (slot < 3 and color ~= 5) then
            return false
        end
    end
    if not cur or cur.hero ~= heroId then
        g.wish.slots[tostring(slot)] = {hero = heroId, finish = false}
        if slot == 3 then
            g.wish.red_willbe = false
        end
    end
    return true
end

-- -----------------------------------------------------------------------------
-- Banner Emas / Mythic & Peti Pilihan (API Batch 7)
-- -----------------------------------------------------------------------------
GachaHandler.BANNER = {
    golden = {pity = 80, rate_top = 350, top = "golden", sub = "hidden", sub_rate = 1000},
}

-- opts.top_id (Batch 7): hero spotlight event minggu ini (Banner Nezha / Golden Hero)
-- -> hadiah utama selalu hero tsb (OfflineEventScheduler.getMainBanner)
function GachaHandler.drawBanner(acc, op, name, n, opts)
    local b = GachaHandler.BANNER[name]
    if not b then
        return nil
    end
    local p = GachaHandler.pools()
    local g = GachaHandler.state(acc)
    local st = g.banner[name] or {total = 0, hit = 0}
    g.banner[name] = st
    local awards = {}
    local m = rateMult()
    local topId = opts and tonumber(opts.top_id) or nil
    for _ = 1, n do
        local id
        st.hit = st.hit + 1
        if st.hit >= b.pity or rand(10000) <= b.rate_top * m then
            id = topId or pickFrom(p[b.top])
            st.hit = 0
        elseif rand(10000) <= b.sub_rate * m then
            id = pickFrom(p[b.sub]) or pickFrom(p.byColor[6])
        else
            id = pickFrom(p.byColor[5]) or pickFrom(p.byColor[4])
        end
        if id then
            Inv.add(acc, op, Inv.TYPE_HERO, id, 1)
            table.insert(awards, {type = Inv.TYPE_HERO, value = id, size = 1})
        end
        st.total = st.total + 1
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    return awards
end

-- Peti Pilihan universal: kind = TypeConvertHelper type (1 hero, 6 item, 7 fragment, ...)
function GachaHandler.grantSelector(acc, op, kind, value, size)
    local a = {type = kind, value = value, size = size or 1}
    Inv.addAwards(acc, op, {a})
    return a
end

-- audit: setiap hero type 2 harus bisa didapat
function GachaHandler.collectionCatalog()
    local p = GachaHandler.pools()
    local inPool = {}
    for _, list in pairs(p.byColor) do
        for _, id in ipairs(list) do
            inPool[id] = "recruit"
        end
    end
    for _, id in ipairs(p.golden) do
        inPool[id] = inPool[id] or "golden"
    end
    for _, id in ipairs(p.hidden) do
        inPool[id] = inPool[id] or "golden"
    end
    local missing = {}
    for _, h in ipairs(p.all) do
        if not inPool[h.id] then
            table.insert(missing, h.id)
        end
    end
    local wishCount = 0
    for _ in pairs(p.wish) do
        wishCount = wishCount + 1
    end
    return {total = #p.all, missing = missing, wish = wishCount, golden = #p.golden, hidden = #p.hidden}
end

-- -----------------------------------------------------------------------------
-- Handler C2S
-- -----------------------------------------------------------------------------
local function RET(name)
    return MessageErrorConst[name] or MessageErrorConst.RET_ERROR
end

local function currentAcc(r, id)
    local acc = G_OfflineDB:getCurrentAccount()
    if not acc then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
    end
    return acc
end

local function onRecruitInfo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    r:reply(id, GachaHandler.buildRecruitInfo(acc))
end

local function doRecruit(r, id, acc, t, n, autobuys, isRecycle)
    local awards, err, recycleState = GachaHandler.recruit(r, acc, t, n, autobuys, isRecycle)
    if not awards then
        r:reply(id, {ret = RET(err)})
        return
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, recruit_info = GachaHandler.buildRecruitInfo(acc),
                 awards = awards, recycle_state = recycleState or 0})
end

local function onRecruitNormal(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local n = (tonumber(msg.recruit_times) or 1) >= 10 and 10 or 1
    doRecruit(r, id, acc, GachaHandler.TYPE_NORMAL, n, nil, msg.is_recycle == true)
end

local function onRecruitGoldOne(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    doRecruit(r, id, acc, GachaHandler.TYPE_GOLD, 1, msg.autobuys, msg.is_recycle == true)
end

local function onRecruitGoldTen(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    doRecruit(r, id, acc, GachaHandler.TYPE_GOLD, 10, msg.autobuys, msg.is_recycle == true)
end

local function onGetWishList(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    r:reply(id, {ret = MessageErrorConst.RET_OK, wishSlots = GachaHandler.buildWishSlots(acc)})
end

local function onSetWishSlot(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local echo = {}
    for _, kv in ipairs(msg.wishSlot or {}) do
        if not GachaHandler.setWish(acc, kv.Key, kv.Value) then
            r:reply(id, {ret = MessageErrorConst.RET_ERROR})
            return
        end
        table.insert(echo, {Key = tonumber(kv.Key) or 0, Value = tonumber(kv.Value) or 0})
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:push(MessageIDConst.ID_S2C_GetWishList, {ret = MessageErrorConst.RET_OK,
                                               wishSlots = GachaHandler.buildWishSlots(acc)})
    r:reply(id, {ret = MessageErrorConst.RET_OK, wishSlot = echo})
end

local function onDrawRewardGet(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then
        return
    end
    local times = tonumber(msg.times) or 0
    local g = GachaHandler.state(acc)
    local s = typeState(acc, GachaHandler.TYPE_GOLD)
    local row = cfgGet(cfgModule("draw_reward"), times)
    local claimed = false
    for _, t in ipairs(g.award_ids) do
        if t == times then
            claimed = true
        end
    end
    if not row or claimed or s.total < times then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR, times = times})
        return
    end
    table.insert(g.award_ids, times)
    local awards = {{type = row.type, value = row.value, size = row.size}}
    local op = Inv.newOp(acc)
    Inv.addAwards(acc, op, awards)
    Inv.flush(r, op)
    G_OfflineDB:markServerDirty(acc.server_id)
    r:reply(id, {ret = MessageErrorConst.RET_OK, times = times, awards = awards, award_ids = g.award_ids})
end

local function specialState(acc)
    local g = GachaHandler.state(acc)
    g.special = g.special or {day = 0, month_key = 0, draw_num = 0, pity_count = 0, lucky_count = 0, today = 0, month = 0}
    local sp = g.special
    local d = today(acc)
    if sp.day ~= d then
        sp.day = d
        sp.today = 0
    end
    local tm = os.date("*t", now(acc))
    local mkey = (tm.year or 2026) * 100 + (tm.month or 1)
    if sp.month_key ~= mkey then
        sp.month_key = mkey
        sp.month = 0
    end
    sp.draw_num = tonumber(sp.draw_num) or 0
    sp.pity_count = tonumber(sp.pity_count) or 0
    sp.lucky_count = tonumber(sp.lucky_count) or 0
    sp.today = tonumber(sp.today) or 0
    sp.month = tonumber(sp.month) or 0
    return sp
end

local function drawParamNum(key, default)
    local row = cfgGet(cfgModule("draw_parameter"), key)
    local v = row and tonumber(field(row, "content", nil))
    return v or default
end

local function specialAvailableUpHeroes(level)
    local out = {}
    local row = cfgGet(cfgModule("draw_levelup"), level)
    local str = row and field(row, "unlock_hero", "") or ""
    for idStr in string.gmatch(tostring(str), "%d+") do
        local hid = tonumber(idStr) or 0
        if hid > 0 then
            table.insert(out, hid)
        end
    end
    return out
end

function GachaHandler.buildSpecialDrawInfo(acc)
    local g = GachaHandler.state(acc)
    local sp = specialState(acc)
    local drawLv = tonumber(g.draw_level) or 1
    local nextRow = cfgGet(cfgModule("draw_levelup"), drawLv + 1)
    local nextExp = nextRow and tonumber(field(nextRow, "exp", 0)) or 0
    local hiddenMax = drawParamNum("special_lucky", 120)
    local upHeroIds = {}
    for _, entry in ipairs(g.special_up_heroes or {}) do
        table.insert(upHeroIds, {
            Key = tonumber(entry.Key) or 0,
            Value = tonumber(entry.Value) or 0,
        })
    end
    return {
        ret = MessageErrorConst.RET_OK,
        draw_num = sp.lucky_count,
        pity_count = sp.pity_count,
        draw_level = drawLv,
        draw_exp = tonumber(g.draw_exp) or 0,
        lucky_count = sp.lucky_count,
        up_hero_ids = upHeroIds,
        available_up_hero_ids = specialAvailableUpHeroes(drawLv),
        today_draw_num = sp.today,
        draw_next_exp = nextExp,
        hidden_max = hiddenMax,
        month_draw_num = sp.month,
    }
end

local function onSpecialDrawInfo(r, id)
    local acc = currentAcc(r, id)
    if not acc then return end
    r:reply(id, GachaHandler.buildSpecialDrawInfo(acc))
end

function GachaHandler.pushInitialData(r, acc)
    if not r or not acc then
        return
    end
    if MessageIDConst.ID_S2C_RecruitInfo then
        r:push(MessageIDConst.ID_S2C_RecruitInfo, GachaHandler.buildRecruitInfo(acc))
    end
    if MessageIDConst.ID_S2C_SpecialDrawInfo then
        r:push(MessageIDConst.ID_S2C_SpecialDrawInfo, GachaHandler.buildSpecialDrawInfo(acc))
    end
end

local function onSpecialDrawSetUpHero(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local g = GachaHandler.state(acc)
    local selected = {}
    for _, entry in ipairs(msg.up_hero_ids or {}) do
        local key, value = tonumber(entry.Key) or 0, tonumber(entry.Value) or 0
        if key > 0 and value > 0 then
            table.insert(selected, {Key = key, Value = value})
        end
    end
    g.special_up_heroes = selected
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {ret = MessageErrorConst.RET_OK, up_hero_ids = selected})
end

local function onSpecialDrawDo(r, id, msg)
    local acc = currentAcc(r, id)
    if not acc then return end
    local g = GachaHandler.state(acc)
    local sp = specialState(acc)
    local n = math.floor(tonumber(msg.draw_times) or 1)
    if n < 1 or n > 10 then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
        return
    end
    local dailyLimit = drawParamNum("special_use_limit", 2000)
    if sp.today + n > dailyLimit then
        r:reply(id, {ret = MessageErrorConst.RET_ERROR})
        return
    end
    local costItem = 7006
    if Inv.getItem(acc, costItem) < n then
        r:reply(id, {ret = RET("RET_ITEM_NOT_ENOUGH")})
        return
    end
    local op = Inv.newOp(acc)
    Inv.cost(acc, op, Inv.TYPE_ITEM, costItem, n)

    local p = GachaHandler.pools()
    local specialLucky = drawParamNum("special_lucky", 120)
    local expPerDraw = drawParamNum("special_cost_exp", 200)
    local upHeroId = nil
    for _, entry in ipairs(g.special_up_heroes or {}) do
        if (tonumber(entry.Value) or 0) > 0 then
            upHeroId = tonumber(entry.Value)
            break
        end
    end
    local avail = specialAvailableUpHeroes(tonumber(g.draw_level) or 1)
    local redFallback = upHeroId or pickFrom(avail) or pickFrom(p.byColor[6]) or 1603
    local awards = {}
    local m = rateMult()
    for _ = 1, n do
        sp.draw_num = sp.draw_num + 1
        sp.lucky_count = sp.lucky_count + 1
        sp.pity_count = sp.pity_count + 1
        sp.today = sp.today + 1
        sp.month = sp.month + 1
        addLevelExp(g, expPerDraw)
        local heroId
        if sp.lucky_count >= specialLucky or rand(10000) <= math.floor((GachaHandler.SPECIAL_RED_RATE or 800) * m) then
            heroId = upHeroId or redFallback
            sp.lucky_count = 0
            sp.pity_count = 0
        elseif rand(10000) <= math.floor((GachaHandler.SPECIAL_ORANGE_RATE or 2500) * m) then
            heroId = pickFrom(p.byColor[5]) or pickFrom(p.byColor[4]) or redFallback
        else
            heroId = pickFrom(p.byColor[4]) or pickFrom(p.byColor[3]) or redFallback
        end
        if heroId then
            Inv.add(acc, op, Inv.TYPE_HERO, heroId, 1)
            table.insert(awards, {type = Inv.TYPE_HERO, value = heroId, size = 1})
        end
    end
    Inv.flush(r, op)
    announce(r, acc, awards)
    local okDE, DE = pcall(require, "app.offline.handlers.DailyEventHandler")
    if okDE and DE and DE.notifyProgress then
        pcall(DE.notifyProgress, r, acc, 70201, n)
    end
    G_OfflineDB:markServerDirty(acc.server_id)
    G_OfflineDB:saveServer(acc.server_id)
    r:reply(id, {
        ret = MessageErrorConst.RET_OK,
        pool_id = tonumber(g.draw_level) or 1,
        group_id = 1,
        drop_id = 1,
        draw_num = sp.lucky_count,
        pity_count = sp.pity_count,
        draw_times = n,
        awards = awards,
        lucky_count = sp.lucky_count,
        today_draw_num = sp.today,
    })
end

function GachaHandler.register(router)
    local function reg(name, fn)
        local c2s = MessageIDConst[name]
        if c2s then
            router:register(c2s, fn)
        else
            log("MessageIDConst.%s tidak ditemukan", name)
        end
    end
    reg("ID_C2S_RecruitInfo", onRecruitInfo)
    reg("ID_C2S_RecruitNormal", onRecruitNormal)
    reg("ID_C2S_RecruitGoldOne", onRecruitGoldOne)
    reg("ID_C2S_RecruitGoldTen", onRecruitGoldTen)
    reg("ID_C2S_GetWishList", onGetWishList)
    reg("ID_C2S_SetWishSlot", onSetWishSlot)
    reg("ID_C2S_DrawRewardGet", onDrawRewardGet)
    reg("ID_C2S_SpecialDrawInfo", onSpecialDrawInfo)
    reg("ID_C2S_SpecialDrawSetUpHero", onSpecialDrawSetUpHero)
    reg("ID_C2S_SpecialDrawDo", onSpecialDrawDo)
end

return GachaHandler
