-- 玩家拥有的所有武将数据
-- Author: Liangxu
-- Date: 2017-02-15 15:35:23
--
local BaseData = require("app.data.BaseData")
local HeroData = class("HeroData", BaseData)
local HeroUnitData = require("app.data.HeroUnitData")
local UserDataHelper = require("app.utils.UserDataHelper")
local HeroDataHelper = require("app.utils.data.HeroDataHelper")
local HeroConst = require("app.const.HeroConst")
local SchedulerHelper = require("app.utils.SchedulerHelper")

local schema = {}
schema["curHeroId"] = {"number", 0} --当前选中的武将Id
schema["listDataDirty"] = {"boolean", false} --武将排序数据是否为脏
schema["rangeDataDirty"] = {"boolean", false} --武将切换排序结果是否为脏
schema["replaceDataDirty"] = {"boolean", false} --武将替换排序数据是否为脏
schema["replaceReinforcementDataDirty"] = {"boolean", false} --援军替换排序数据是否为脏
schema["recoveryDataDirty"] = {"boolean", false} --武将回收数据是否为脏
schema["recoveryAutoDataDirty"] = {"boolean", false} --武将回收自动添加数据是否为脏
schema["rebornDataDirty"] = {"boolean", false} --武将重生数据是否为脏
schema["fragmentDataDirty"] = {"boolean", false} --武将碎片排序数据是否为脏
schema["recordLimitHeroAwaken"] = {"table", {}} -- 记录限定红觉醒前数据
HeroData.schema = schema

function HeroData:ctor(properties)
    HeroData.super.ctor(self, properties)

    self._formulaTable = nil
    self._defaultId = 7001
    self._heroList = {}
    self._baseIdMapUnit = {}
    self._heroCanBattleList = {}
    self._cacheData = {}
    self._heroHaveMap = {}

    self._fateMap = {} --武将对应的和他相关的羁绊表
    self._fateHeroMap = {} --神将和其有羁绊关系的神将
	self._fate567Map = {} --武将对应的和他相关的羁绊表

    G_SignalManager:beginCache(self.__cname)
    --更换武将的回调
    G_SignalManager:add(SignalConst.EVENT_WILL_ACTIVE_FATE_COUNT_UPDATE, handler(self, self._onEventFateUpdate))
    G_SignalManager:add(SignalConst.EVENT_GET_ACT_HEROS, handler(self, self._onEventGetActHeros))
    G_SignalManager:endCache()

    G_NetworkManager:beginCache(self.__cname)
    G_NetworkManager:add(MessageIDConst.ID_S2C_GetHero, handler(self, self._s2cGetHero))
    G_NetworkManager:add(MessageIDConst.ID_S2C_HeroLevelUp, handler(self, self._s2cHeroLevelUp))
    G_NetworkManager:add(MessageIDConst.ID_S2C_HeroRankUp, handler(self, self._s2cHeroRankUp))
    G_NetworkManager:add(MessageIDConst.ID_S2C_HeroRecycle, handler(self, self._s2cHeroRecycle))
    G_NetworkManager:add(MessageIDConst.ID_S2C_HeroReborn, handler(self, self._s2cHeroReborn))
    G_NetworkManager:add(MessageIDConst.ID_S2C_HeroStarLevelUp, handler(self, self._s2cHeroStarLevelUp))
    G_NetworkManager:add(MessageIDConst.ID_S2C_HeroSkillLevelUp, handler(self, self._s2cHeroSkillLevelUp))
    G_NetworkManager:add(MessageIDConst.ID_S2C_HeroAwaken, handler(self, self._s2cHeroAwaken))
	G_NetworkManager:add(MessageIDConst.ID_S2C_HeroSkillReborn, handler(self, self._s2cHeroSkillReborn))
	G_NetworkManager:add(MessageIDConst.ID_S2C_HeroAscension, handler(self, self._s2cHeroAscension))
	G_NetworkManager:add(MessageIDConst.ID_S2C_HeroFastAscension, handler(self, self._s2cHeroOneKeyAscension))
	G_NetworkManager:add(MessageIDConst.ID_S2C_HeroFiveAscension, handler(self, self._s2cHeroFiveAscension))
	G_NetworkManager:add(MessageIDConst.ID_S2C_GoldAddUnionSpecial, handler(self, self._s2cGoldAddUnionSpecial))
	G_NetworkManager:add(MessageIDConst.ID_S2C_GoldRemUnionSpecial, handler(self, self._s2cGoldRemUnionSpecial))
	G_NetworkManager:add(MessageIDConst.ID_S2C_GoldLifeRankUp, handler(self, self._s2cGoldLifeRankUp))
	G_NetworkManager:add(MessageIDConst.ID_S2C_LimitHeroAwaken, handler(self, self._s2cLimitHeroAwaken))
	G_NetworkManager:add(MessageIDConst.ID_S2C_GoldRecyclingUpgrade, handler(self, self._s2cGoldRecyclingUpgrade))
	G_NetworkManager:add(MessageIDConst.ID_S2C_HeroShenMoSkillUp, handler(self, self._s2cHeroShenMoSkillUp))
	G_NetworkManager:add(MessageIDConst.ID_S2C_HeroShenMoBond, handler(self, self._s2cHeroBoundActive))
	G_NetworkManager:add(MessageIDConst.ID_S2C_HeroRedUpGold, handler(self, self._s2cHeroRedUpGold))
	G_NetworkManager:add(MessageIDConst.ID_S2C_HeroRedUpGoldReborn, handler(self, self._s2cHeroRedUpGoldReborn))
    G_NetworkManager:add(MessageIDConst.ID_S2C_HeroLevelRankUp, handler(self, self._s2cHeroLevelRankUp))
	

    G_NetworkManager:endCache(self.__cname)

    self:_createFateMap()
	self:_createFate567Map()
    -- self:_createFateRelatedMap()
end

function HeroData:getPackageList(index)
    -- logWarn("HeroData:getPackageList() 1")
    local dataType = HeroConst.PACKAGE_DATA
    if self:_isCacheDataDirty(dataType) == false then
        -- logWarn("HeroData:getPackageList() 2")
        return self._cacheData[dataType].list[index]
    end
    local hero = require("app.config.hero")
    local length = hero.length()
    local haveBaseIds = {}
    local haveHeros = {}
    local canMergeHeros = {}
    local fragHeros = {}

    for _, unit in pairs(self._heroList) do
        if not unit:isLeader() and unit:getConfig().fragment_id > 0 then
            table.insert(haveHeros, unit)
            haveBaseIds[unit:getBase_id()] = true
        end
    end
    local heroSortFunc = function(a, b)
        local inBattleA = a:isInBattle() and 1 or 0
        local inBattleB = b:isInBattle() and 1 or 0
        if inBattleA == 1 and inBattleB == 1 then
            return a:getPos() < b:getPos()
        end
        if inBattleA ~= inBattleB then
            return inBattleA > inBattleB
        end

        -- local slUpA = HeroDataHelper.isPromptHeroSkillLevelUp2(a) and 1 or 0
        -- local slUpB = HeroDataHelper.isPromptHeroSkillLevelUp2(b) and 1 or 0
        -- if slUpA ~= slUpB then
        --     return slUpA > slUpB
        -- end

        local colorA = a:getConfig().color
        local colorB = b:getConfig().color

        if colorA ~= colorB then
            return colorA > colorB
        end

        local levelA = a:getLevel()
        local levelB = b:getLevel()

        if levelA ~= levelB then
            return levelA > levelB
        end

        local rLevelA = a:getRank_lv()
        local rLevelB = b:getRank_lv()
        if rLevelA ~= rLevelB then
            return rLevelA > rLevelB
        end

        return a:getBase_id() < b:getBase_id()
    end
    table.sort(haveHeros, heroSortFunc)

    local HandBookHeroHelper = require("app.scene.view.handbookHero.HandBookHeroHelper")
    local HeroConst = require("app.const.HeroConst")
    for i = 1, length do
        local config = hero.indexOf(i)
        if config.is_show ~= 0 and not haveBaseIds[config.id] and HandBookHeroHelper.isHeroShowByCfg(config) then
            local fragId = config.fragment_id
            local fragData = G_UserData:getFragments():getFragDataByID(fragId)
            if fragData then
                if fragData:canMerge() then
                    table.insert(canMergeHeros, fragData)
                else
                    table.insert(fragHeros, fragData)
                end
            else
                if fragId > 0 then
                    table.insert(fragHeros, G_UserData:getFragments():createFragTemplate({id = fragId, num = 0}))
                end
            end
        end
    end
    local fragSortFunc = function(a, b)
        local qa, qb = a:getConfig().color, b:getConfig().color
        if qa ~= qb then
            return qa > qb
        end

        local heroIdA = a:getConfig().comp_value
        local heroIdB = b:getConfig().comp_value
        local yokeA = (HeroDataHelper.isHaveYokeWithHeroBaseId(heroIdA)) and 1 or 0
        local yokeB = (HeroDataHelper.isHaveYokeWithHeroBaseId(heroIdB)) and 1 or 0
        if yokeA ~= yokeB then
            return yokeA > yokeB
        end

        local numA, numB = a:getNum(), b:getNum()
        --数量多的排前面
        if numA ~= numB then
            return numA > numB
        end

        return heroIdA > heroIdB
    end
    table.sort(fragHeros, fragSortFunc)
    table.sort(canMergeHeros, fragSortFunc)

    local packageList = {
        [0] = {}, -- 全部
        [1] = {}, -- 仙
        [2] = {}, -- 圣
        [3] = {}, -- 冥
        [4] = {}, -- 妖
		[5] = {}, -- 神魔
		[6] = {}  --全界
    }
    for i = 1, #canMergeHeros do
        table.insert(packageList[0], canMergeHeros[i])
        local heroCfg = hero.get(canMergeHeros[i]:getConfig().comp_value)
        table.insert(packageList[heroCfg.country], canMergeHeros[i])
    end
    for i = 1, #haveHeros do
        table.insert(packageList[0], haveHeros[i])
        table.insert(packageList[haveHeros[i]:getCountry()], haveHeros[i])
    end
    for i = 1, #fragHeros do
        table.insert(packageList[0], fragHeros[i])
        local heroCfg = hero.get(fragHeros[i]:getConfig().comp_value)
        table.insert(packageList[heroCfg.country], fragHeros[i])
    end
    self:_updateCacheData(dataType, packageList)
    -- logWarn("HeroData:getPackageList() 3")
    return packageList[index]
end

function HeroData:getFavorHeroList()
    local result = {}
    for _, unit in pairs(self._heroList) do
        if not unit:isLeader() then
            table.insert(result, unit)
        end
    end
    table.sort(
        result,
        function(a, b)
            local battlea = a:isInBattle() and 1 or 0
            local battleb = b:isInBattle() and 1 or 0
            if battlea ~= battleb then
                return battlea > battleb
            end

            local bioa = a:hasFavorBioRed() and 1 or 0
            local biob = b:hasFavorBioRed() and 1 or 0
            if bioa ~= biob then
                return bioa > biob
            end

            local favorLevel = a:getFavorLevel()
            local favorLevel2 = b:getFavorLevel()
            if favorLevel ~= favorLevel2 then
                return favorLevel > favorLevel2
            end

            local colorA = a:getConfig().color
            local colorB = b:getConfig().color
            if colorA ~= colorB then
                return colorA > colorB
            end

            return a:getBase_id() < b:getBase_id()
        end
    )
    local countryList = {
        [1] = {},
        [2] = {},
        [3] = {},
        [4] = {},
		[5] = {},
		[6] = {}
    }
    for i = 1, #result do
        table.insert(countryList[result[i]:getCountry()], result[i])
    end
    return result, countryList
end

--获取心愿神将
function HeroData:getWishHeros()
    local allList = {}
    local countryList = {
        [1] = {},
        [2] = {},
        [3] = {},
        [4] = {}
    }
    local hero = require("app.config.hero")
    for i = 1, hero.length() do
        local config = hero.indexOf(i)
        if config.is_show ~= 0 and config.wish_open == 1 then
            table.insert(allList, {cfg = config, isHave = self:getHeroCountWithBaseId(config.id) > 0})
        end
    end
    table.sort(allList, function (a, b)
        local colorA = a.cfg.color
        local colorB = b.cfg.color
        if colorA ~= colorB then
            return colorA > colorB
        end

        return a.cfg.id > b.cfg.id
    end)
    for i = 1, #allList do
        table.insert(countryList[allList[i].cfg.country], allList[i])
    end
    return allList, countryList
end

function HeroData:setHeroPackageDirty()
    local dataType = HeroConst.PACKAGE_DATA
    self._cacheData[dataType] = {}
    self._cacheData[dataType].list = nil
    self._cacheData[dataType].isDirty = true
end

function HeroData:clear()
    G_SignalManager:removeCache(self.__cname)
    G_NetworkManager:removeCache(self.__cname)
end

--获得公式属性列表
function HeroData:getFormulaTable()
    if self._formulaTable == nil then
        self._formulaTable = {}
        local TextHelper = require("app.utils.TextHelper")
        local formula = require("app.config.formula").get(1).formula
        local parseTable = TextHelper.parseConfigText(formula)
        for index, value in ipairs(parseTable) do
            if value.isKeyWord == true then
                self._formulaTable["#" .. value.content .. "#"] = 0
            end
        end
    end
    return self._formulaTable
end

function HeroData:_initHeroFate()
    self._heroFateMap = {}
    local HeroFate = require("app.config.hero_fate")
    local length = HeroFate.length()
    for i = 1, length do
        local config = HeroFate.indexOf(i)
        if not self._heroFateMap[config.id] then
            self._heroFateMap[config.id] = {}
        end
        table.insert(self._heroFateMap[config.id], config)
    end
end

function HeroData:reset()
    self._heroList = {}
    for i, v in pairs(self._cacheData) do
        v = nil
    end
end

--创建对应的羁绊表
function HeroData:_createFateMap()
    local function formatMap(map, info)
        local heroId = info.id
        if heroId > 0 then
            if map[heroId] == nil then
                map[heroId] = {}
            end
            table.insert(map[heroId], info)
        end
        for j = 1, 4 do
            local id = info["fate_id_" .. j]
            if id > 0 then
                if map[id] == nil then
                    map[id] = {}
                end
                table.insert(map[id], info)
            end
        end
    end

    local Config = require("app.config.hero_fate")
    local Hero = require("app.config.hero")
    local len = Config.length()
    for i = 1, len do
        local info = Config.indexOf(i)
        local heroCfg = Hero.get(info.id)
        assert(heroCfg, "can't find id in hero(by hero_fate). id: " .. info.id)
        local fateId = heroCfg.fate_team_id
        if fateId ~= 0 then
            local fateType = info.fate_type
            self._fateMap[fateType] = self._fateMap[fateType] or {}
            formatMap(self._fateMap[fateType], info)
        end
    end
end

function HeroData:_createFate567Map()
	
	local Config = require("app.config.hero_fate")
	local Hero = require("app.config.hero")
	local len = Config.length()
	
	for i = 1, len do
		
		local info = Config.indexOf(i)
		local heroCfg = Hero.get(info.id)

		local fateId = heroCfg.fate_team_id
		if fateId ~= 0 then
			local fateType = info.fate_type
			
			if fateType >= HeroConst.FAKE_HERO_TYPE5 and fateType <= HeroConst.FAKE_HERO_TYPE7 then
				
				if not self._fate567Map[info.id] then
					self._fate567Map[info.id] = {}
				end
				table.insert(self._fate567Map[info.id],info)
			end
		end
	end
	
end

function HeroData:getFate567Map()
	return self._fate567Map
end


function HeroData:getHeroFateMap()
    local HeroConst = require("app.const.HeroConst")
	
	local type1 = self._fateMap[HeroConst.FAKE_HERO_TYPE] or {}
	local type5 = self._fateMap[HeroConst.FAKE_HERO_TYPE5] or {}
	local type6 = self._fateMap[HeroConst.FAKE_HERO_TYPE6] or {}
	local type7 = self._fateMap[HeroConst.FAKE_HERO_TYPE7] or {}
	
	local result = {}
	for k, v in pairs(type1) do
		result[k] = v
	end
	for k, v in pairs(type5) do
		result[k] = v
	end
	for k, v in pairs(type6) do
		result[k] = v
	end
	for k, v in pairs(type7) do
		result[k] = v
	end
	
    return result--self._fateMap[HeroConst.FAKE_HERO_TYPE]
end

function HeroData:getEquipFateMap()
    local HeroConst = require("app.const.HeroConst")
    return self._fateMap[HeroConst.FAKE_EQUIP_TYPE]
end

function HeroData:getInstrumentFateMap()
    local HeroConst = require("app.const.HeroConst")
    return self._fateMap[HeroConst.FAKE_INSTRUMENT_TYPE]
end

function HeroData:heroExistFate(baseId)
    local HeroConst = require("app.const.HeroConst")
    local fate1 = self._fateMap[HeroConst.FAKE_HERO_TYPE][baseId]
    local fate2 = self._fateMap[HeroConst.FAKE_INSTRUMENT_TYPE][baseId]
    return fate1 or fate2
end

--创建临时英雄数据
function HeroData:createTempHeroUnitData(data)
    assert(data and type(data) == "table", "HeroData:createTempHeroUnitData data must be table")

    local baseData = {}
    baseData.id = data.id or 1
    baseData.base_id = data.baseId or 1
    baseData.level = data.level or 1
    baseData.star_level = data.star_level or 0
    baseData.exp = data.exp or 1
    baseData.quality = data.quality or 1
    baseData.rank_lv = data.rank_lv or 0
    baseData.instrument_lv = data.instrument_lv or 0
    baseData.instrument_rank = data.instrument_rank or 0
    baseData.instrument_exp = data.instrument_exp or 0
    baseData.awaken_level = data.awaken_level or 0
    baseData.limit_level = data.limit_level or 0
    baseData.association = data.association or {}
	baseData.red_up_gold = data.red_up_gold or 0
	baseData.curskin = data.curskin or 0

    local unitData = HeroUnitData.new()
    unitData:updateData(baseData)
    unitData:setUserHero(false)

    return unitData
end
-------------------- 保留 -------------------------------
function HeroData:_setHeroData(data)
    local unitData = self._heroList["k_" .. tostring(data.id)]
    if not unitData then
        unitData = HeroUnitData.new()
    end
	data.goldRankUpCost = data.goldRankUpCost or {}
    data.association = data.association or {}
    unitData:updateData(data)
    local baseId = unitData:getBase_id()
    local prev = self._heroHaveMap[baseId]
    if not prev or prev:getId() == unitData:getId() or unitData:isInBattle()
        or (not prev:isInBattle() and unitData:getLevel() >= prev:getLevel()) then
        self._heroHaveMap[baseId] = unitData
    end
    self._heroList["k_" .. tostring(data.id)] = unitData
end

function HeroData:_s2cGetHero(id, message)
    self._heroList = {}
    local heroList = rawget(message, "heros") or {}
    for k, hero in pairs(heroList) do
        self:_setHeroData(hero)
    end
    for i, v in pairs(self._heroList) do
        v:updateWillActiveFateCount()
    end
    -- self:getPackageList(1)
end
----------------------------------------------------
function HeroData:updateData(data)
    if data == nil or type(data) ~= "table" then
        return
    end
    if self._heroList == nil then
        return
    end
    for i = 1, #data do
        self:_setHeroData(data[i])
    end
end

function HeroData:insertData(data)
    if data == nil or type(data) ~= "table" then
        return
    end
    if self._heroList == nil then
        return
    end
    for i = 1, #data do
        self:_setHeroData(data[i])
        G_UserData:getUserSetting():recordNewHero(data[i].base_id)
        G_UserData:getKarma():insertData(data[i])
    end

    self:setSortDataDirty(true)
    G_SignalManager:dispatch(SignalConst.EVENT_HERO_INSERT_SUCCESS)
    G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, FunctionConst.FUNC_TEAM)
end

function HeroData:deleteData(data)
    if data == nil or type(data) ~= "table" then
        return
    end
    if self._heroList == nil then
        return
    end
    for i = 1, #data do
        local id = data[i]
        self._heroList["k_" .. tostring(id)] = nil
    end
    self:setSortDataDirty(true)
end

function HeroData:getAllHeros()
    return self._heroList
end

function HeroData:getHeroCountWithBaseId(baseId)
    local count = 0
    for _, unit in pairs(self._heroList) do
        if unit:getBase_id() == baseId then
            count = count + 1
        end
    end
    return count
end

--获取武将总数
function HeroData:getHeroTotalCount()
    local count = 0
    for k, v in pairs(self._heroList) do
        count = count + 1
    end
    return count
end

function HeroData:getUnitDataWithBaseId(baseId)
    return self._heroHaveMap[baseId]
end

function HeroData:getUnitDataWithId(id)
    if id == nil or id == 0 then
        return
    end
    local unitData = self._heroList["k_" .. tostring(id)]
    -- assert(unitData, string.format("HeroData:getUnitDataWithId is Wrong, id = %d", id))

    return unitData
end

function HeroData:setSortDataDirty(dirty)
    for k, v in pairs(self._cacheData) do
        v.isDirty = dirty
    end
    -- self:setListDataDirty(dirty)
    -- self:setRangeDataDirty(dirty)
    -- self:setReplaceDataDirty(dirty)
    -- self:setReplaceReinforcementDataDirty(dirty)
    -- self:setRecoveryDataDirty(dirty)
    -- self:setRecoveryAutoDataDirty(dirty)
    -- self:setRebornDataDirty(dirty)
    -- self:setFragmentDataDirty(dirty)
end

--获取排序后的武将列表数据
function HeroData:getListDataBySort()
    --品质排序，上阵位排序
    return {}
end

function HeroData:_isCacheDataDirty(dataType)
    if not self._cacheData[dataType] or self._cacheData[dataType].isDirty == true then
        return true
    end
    return false
end

function HeroData:_updateCacheData(dataType, dataList)
    self._cacheData[dataType] = {}
    self._cacheData[dataType].list = dataList
    self._cacheData[dataType].isDirty = false
end

--
function HeroData:getRangeDataBySort()
    local dataType = HeroConst.RANGE_DATA
    if self:_isCacheDataDirty(dataType) == false then
        return self._cacheData[dataType].list
    end
    --品质排序，上阵位排序
    local result = {}
    for k, unit in pairs(self._heroList) do
        if unit:getConfig().type == 2 or unit:getConfig().type == 1 then --排除狗粮卡
            table.insert(result, unit)
        end
    end

    table.sort(
        result,
        function(a, b)
            if a:getConfig().type ~= b:getConfig().type then
                return a:getConfig().type < b:getConfig().type
            elseif a:isInBattle() ~= b:isInBattle() then
                return a:isInBattle() == true
            elseif a:getConfig().color ~= b:getConfig().color then
                return a:getConfig().color > b:getConfig().color
            elseif a:getLevel() ~= b:getLevel() then
                return a:getLevel() > b:getLevel()
            elseif a:getRank_lv() ~= b:getRank_lv() then
                return a:getRank_lv() > b:getRank_lv()
            elseif a:getStar_level() ~= b:getStar_level() then
                return a:getStar_level() > b:getStar_level()
            elseif a:getConfig().country ~= b:getConfig().country then
                return a:getConfig().country > b:getConfig().country
            else
                return a:getBase_id() > b:getBase_id()
            end
        end
    )
    self:_updateCacheData(dataType, result)
    return self._cacheData[dataType].list
end

function HeroData:getReplaceData(filterId, beReplacedId)
    local restHeroList = {}
    local seenBase = {}
    local teamData = G_UserData:getTeam()
    for k, unit in pairs(self._heroList) do
        local isInBattle = unit:isInBattle()
        -- local isInReinforcements = unit:isInReinforcements()
        local baseId = unit:getBase_id()
        local same = teamData and teamData:isHaveSameName(baseId, beReplacedId or filterId) or false
        local heroType = unit:getConfig().type
        if not isInBattle and not same and heroType == 2 and unit:getGoldHeroBaseID() <= 0 then
            local prev = seenBase[baseId]
            if not prev or unit:getLevel() > prev:getLevel()
                or (unit:getLevel() == prev:getLevel() and unit:getStar_level() > prev:getStar_level()) then
                seenBase[baseId] = unit
            end
        end
    end
    for _, unit in pairs(seenBase) do
        table.insert(restHeroList, unit)
    end

    return restHeroList
end

--获取排序后的更换武将数据
function HeroData:getReplaceDataBySort(filterId, pos)
    local dataType = HeroConst.REPLACE_DATA

    -- Selama tutorial pasang hero ke-4 (shangzhen1), prioritaskan ketat: tier tertinggi (color/quality)
    -- lalu urutan dapat paling awal (id terkecil) tanpa disela oleh isActiveJoint.
    local isTutDeploy = false
    pcall(function()
        local base = G_UserData and G_UserData:getBase()
        if base and base:isNewGuide2() then
            local team = G_UserData:getTeam()
            local cnt = team and team.getHeroCountInBattle and team:getHeroCountInBattle() or 0
            if cnt < 4 then
                isTutDeploy = true
            end
        end
    end)

    local function heroTier(u)
        local c = (u.getColor and u:getColor()) or (u:getConfig() and u:getConfig().color) or 0
        local q = (u.getQuality and u:getQuality()) or 0
        return math.max(tonumber(c) or 0, tonumber(q) or 0)
    end

    local sortFuc = function(a, b)
        local tierA, tierB = heroTier(a), heroTier(b)
        if tierA ~= tierB then
            return tierA > tierB
        end
        if not isTutDeploy then
            local aJoint = a:isActiveJoint() and 1 or 0
            local bJoint = b:isActiveJoint() and 1 or 0
            if aJoint ~= bJoint then
                return aJoint > bJoint
            end
        end
        ----激活羁绊数
        --local awillActivateFateCount = a:getWillActiveFateCount(pos)
        --local bwillActivateFateCount = b:getWillActiveFateCount(pos)

        --if awillActivateFateCount ~= bwillActivateFateCount then
            --return awillActivateFateCount > bwillActivateFateCount
        --end

        if a:getLevel() ~= b:getLevel() then
            return a:getLevel() > b:getLevel()
        end
        --星级
        if a:getStar_level() ~= b:getStar_level() then
            return a:getStar_level() > b:getStar_level()
        end
        --进阶
        if a:getRank_lv() ~= b:getRank_lv() then
            return a:getRank_lv() > b:getRank_lv()
        end
        -- Urutan perolehan (id lebih kecil = didapat lebih dulu saat gacha)
        local idA = tonumber(a:getId()) or 0
        local idB = tonumber(b:getId()) or 0
        if idA ~= idB then
            return idA < idB
        end
        if a:getBase_id() ~= b:getBase_id() then
            return a:getBase_id() < b:getBase_id()
        end
        return false
    end
    local restHeroList = {}
    local teamData = G_UserData:getTeam()
    for k, unit in pairs(self._heroList) do
        local isInBattle = unit:isInBattle()
        -- local isInReinforcements = unit:isInReinforcements()
        local baseId = unit:getBase_id()
        local same = teamData and teamData:isHaveSameName(baseId, filterId) or false
        local heroType = unit:getConfig().type
        local color = unit:getConfig().color
        if not isInBattle and not same and heroType == 2 and color > 2 then
            table.insert(restHeroList, unit)
        end
    end

    table.sort(restHeroList, sortFuc)
    local dedupList = {}
    local seenBase = {}
    for _, unit in ipairs(restHeroList) do
        local baseId = unit:getBase_id()
        if not seenBase[baseId] then
            seenBase[baseId] = true
            table.insert(dedupList, unit)
        end
    end
    self:_updateCacheData(dataType, dedupList)

    return self._cacheData[dataType].list
end

--获取排序后的更换援军数据
function HeroData:getReplaceReinforcementsDataBySort(beReplacedId,noCheckAvatar)
    local dataType = HeroConst.REPLACE_REINFORCEMENTS
    if self:_isCacheDataDirty(dataType) == false then
        return self._cacheData[dataType].list
    end

    local sortFuc = function(a, b)
        --激活羁绊数
        local awillActivateFateCount = HeroDataHelper.getWillActivateYokeCount(a:getBase_id(), beReplacedId, true)
        local bwillActivateFateCount = HeroDataHelper.getWillActivateYokeCount(b:getBase_id(), beReplacedId, true)
        if awillActivateFateCount ~= bwillActivateFateCount then
            return awillActivateFateCount > bwillActivateFateCount
        end

        if a:getQuality() ~= b:getQuality() then
            return a:getQuality() > b:getQuality()
        end
        local aJoint = a:isActiveJoint() and 1 or 0
        local bJoint = b:isActiveJoint() and 1 or 0
        if aJoint ~= bJoint then
            return aJoint > bJoint
        end

        if a:getLevel() ~= b:getLevel() then
            return a:getLevel() > b:getLevel()
        end
        --星级
        if a:getStar_level() ~= b:getStar_level() then
            return a:getStar_level() > b:getStar_level()
        end
        --进阶
        if a:getRank_lv() ~= b:getRank_lv() then
            return a:getRank_lv() > b:getRank_lv()
        end
        if a:getBase_id() ~= b:getBase_id() then
            return a:getBase_id() > b:getBase_id()
        end
    end

    local restHeroList = {}
    for k, unit in pairs(self._heroList) do
        local isInBattle = unit:isInBattle()
        local isInReinforcements = unit:isInReinforcements()
		local same = G_UserData:getTeam():isHaveSameName(unit:getBase_id(), beReplacedId,nil,noCheckAvatar)
        local heroType = unit:getConfig().type
        if (not isInBattle and heroType == 2 and not same and not isInReinforcements) then
            table.insert(restHeroList, unit)
        end
    end
    table.sort(restHeroList, sortFuc)
    self:_updateCacheData(dataType, restHeroList)
    return self._cacheData[dataType].list
end

--获取排序后的门派援助数据
function HeroData:getGuildHelpDataBySort(noCheckUsed)
    local dataType = HeroConst.GUILD_HELP_DATA
    if self:_isCacheDataDirty(dataType) == false then
        return self._cacheData[dataType].list
    end

    local sortFuc = function(a, b)
        if a:isInBattle() ~= b:isInBattle() then
            return a:isInBattle() == true
        elseif a:getConfig().color ~= b:getConfig().color then
            return a:getConfig().color > b:getConfig().color
        end

        if a:getLevel() ~= b:getLevel() then
            return a:getLevel() > b:getLevel()
        end
        --星级
        if a:getStar_level() ~= b:getStar_level() then
            return a:getStar_level() > b:getStar_level()
        end
        --进阶
        if a:getRank_lv() ~= b:getRank_lv() then
            return a:getRank_lv() > b:getRank_lv()
        end
        if a:getBase_id() ~= b:getBase_id() then
            return a:getBase_id() > b:getBase_id()
        end
    end
    local usedList = {}
    local usedColorTimes = {}
    local Fragment = require("app.config.fragment")
    for j, fragId in ipairs(usedList) do
        local color = Fragment.get(fragId).color

        if not usedColorTimes[color] then
            usedColorTimes[color] = 1
        else
            usedColorTimes[color] = usedColorTimes[color] + 1
        end
    end

    local myHelpList = G_UserData:getGuild():getMyHelpNeedList() or {}
    for i, guildHelpBase in pairs(myHelpList) do
        table.insert(usedList, guildHelpBase.help_id)
    end

    local restHeroList = {}
    local GuildSupport = require("app.config.guild_support")
    local guildLevel = G_UserData:getGuild():getMyGuild().level
    local checkList = clone(self._heroList)
    local fList = G_UserData:getFragments():getFragListByType(1)
    -- local hero = require("app.config.hero")
    -- for i, unit in ipairs(fList) do
    --     if self:getHeroCountWithBaseId(unit:getConfig().comp_value) == 0 then
    --         local heroCfg = hero.get(unit:getConfig().comp_value)
    --         local heroUnit =
    --             self:createTempHeroUnitData({baseId = unit:getConfig().comp_value, quality = heroCfg.color})
    --         table.insert(checkList, heroUnit)
    --     end
    -- end
    for k, unit in pairs(checkList) do
		local cfg = unit:getConfig()
        if cfg.is_show ~= 0 and cfg.guild_wish_open == 1 then
            local guildSptCfg = GuildSupport.get(cfg.color,cfg.is_limited)
            -- assert(guildSptCfg,"can't find id in guild_support ,color = " .. unit:getConfig().color)
            local heroType = cfg.type
            local isEnoughColor = cfg.color > 3
            local isNewId = true
    		
			if not noCheckUsed then
				for j, fragId in ipairs(usedList) do
					if fragId == cfg.fragment_id then
						isNewId = false
					end
				end
			end
    
            if isEnoughColor and heroType == 2 and isNewId then
                --是否是满足门派等级要求
                --次数是否已经超了
                if guildSptCfg then
                    local color = guildSptCfg.color
                    local needLevel = guildSptCfg.guild_lv
                    local maxTimes = guildSptCfg.launch_max
                    local isEnoughLevel = needLevel <= guildLevel
                    local isEnoughTimes = false
                    if not usedColorTimes[color] then
                        isEnoughTimes = true
                    else
                        isEnoughTimes = usedColorTimes[color] < maxTimes
                    end
    
                    if isEnoughTimes and isEnoughLevel then
                        table.insert(restHeroList, unit)
                    end
                else
                    table.insert(restHeroList, unit)
                end
            end
        end
    end
    table.sort(restHeroList, sortFuc)
    self:_updateCacheData(dataType, restHeroList)

    return self._cacheData[dataType].list
end

--获取武将回收列表
function HeroData:getRecoveryList()
    local dataType = HeroConst.RECOVERY_DATA
    if self:_isCacheDataDirty(dataType) == false then
        return self._cacheData[dataType].list
    end

    local sortFun = function(a, b)
        local colorA = a:getConfig().color
        local colorB = b:getConfig().color

        local isTrainA = a:isDidTrain() and 1 or 0
        local isTrainB = b:isDidTrain() and 1 or 0

        if colorA ~= colorB then
            return colorA < colorB
        elseif isTrainA ~= isTrainB then
            return isTrainA < isTrainB
        elseif a:getRank_lv() ~= b:getRank_lv() then
            return a:getRank_lv() < b:getRank_lv()
        elseif a:getLevel() ~= b:getLevel() then
            return a:getLevel() < b:getLevel()
        else
            return a:getBase_id() < b:getBase_id()
        end
    end

    if self._cacheRecoveryList == nil or self:isRecoveryDataDirty() then
        local result = {}
        for k, unit in pairs(self._heroList) do
            local heroConfig = unit:getConfig()
            local heroType = heroConfig.type
            local color = heroConfig.color

            if heroType == 2 and color > 1 and color < 7 then
                local isInBattle = unit:isInBattle()
                local isInReinforcements = unit:isInReinforcements()
                if not isInBattle and not isInReinforcements then
                    table.insert(result, unit)
                end
            end
        end

        table.sort(result, sortFun)
        self:_updateCacheData(dataType, result)
    end

    return self._cacheData[dataType].list
end

--获取武将回收自动添加列表
function HeroData:getRecoveryAutoList()
    local dataType = HeroConst.RECOVERY_AUTO
    if self:_isCacheDataDirty(dataType) == false then
        return self._cacheData[dataType].list
    end

    local sortFun = function(a, b)
        local colorA = a:getConfig().color
        local colorB = b:getConfig().color
        local isTrainA = a:isDidTrain() and 1 or 0
        local isTrainB = b:isDidTrain() and 1 or 0
        if colorA ~= colorB then
            return colorA < colorB
        elseif isTrainA ~= isTrainB then
            return isTrainA < isTrainB
        elseif a:getRank_lv() ~= b:getRank_lv() then
            return a:getRank_lv() < b:getRank_lv()
        elseif a:getLevel() ~= b:getLevel() then
            return a:getLevel() < b:getLevel()
        else
            return a:getBase_id() < b:getBase_id()
        end
    end

    if self._cacheRecoveryAutoList == nil or self:isRecoveryAutoDataDirty() then
        local result = {}
        for k, unit in pairs(self._heroList) do
            local heroConfig = unit:getConfig()
            local heroType = heroConfig.type
            local color = heroConfig.color
            local HeroDataHelper = require("app.utils.data.HeroDataHelper")
            local isYoke = HeroDataHelper.isHaveYokeWithHeroBaseId(unit:getBase_id())
            if heroType == 2 and color > 1 and color < 5 and not isYoke then --自动添加，不加橙色、红色，没有羁绊关系
                local isInBattle = unit:isInBattle()
                local isInReinforcements = unit:isInReinforcements()
                if not isInBattle and not isInReinforcements then
                    table.insert(result, unit)
                end
            end
        end

        table.sort(result, sortFun)
        self:_updateCacheData(dataType, result)
    end

    return self._cacheData[dataType].list
end

--获取武将重生列表
function HeroData:getRebornList()
    local dataType = HeroConst.REBORN_LIST
    if self:_isCacheDataDirty(dataType) == false then
        return self._cacheData[dataType].list
    end

    local sortFun = function(a, b)
        local colorA = a:getConfig().color
        local colorB = b:getConfig().color
        local isTrainA = a:isDidTrain() and 1 or 0
        local isTrainB = b:isDidTrain() and 1 or 0
		local typeA = a:getConfig().type
		local typeB = b:getConfig().type

		if typeA ~= typeB then
			return typeA > typeB
        elseif colorA ~= colorB then
            return colorA < colorB
        elseif isTrainA ~= isTrainB then
            return isTrainA < isTrainB
        elseif a:getRank_lv() ~= b:getRank_lv() then
            return a:getRank_lv() < b:getRank_lv()
        elseif a:getLevel() ~= b:getLevel() then
            return a:getLevel() < b:getLevel()
        else
            return a:getBase_id() < b:getBase_id()
        end
    end

    if self._cacheRebornList == nil or self:isRebornDataDirty() then
        local result = {}
        for k, unit in pairs(self._heroList) do
            local heroConfig = unit:getConfig()
            local heroType = heroConfig.type
            local color = heroConfig.color

			if heroType == 1 then --主角重生
				local isDidBreak = unit:isDidBreak()
				if isDidBreak  then
					table.insert(result, unit)
				end
			elseif heroType == 2 and color > 1 then --其他武将重生
                local isDidTrain = unit:isDidTrain()
                if isDidTrain then
                    local isInBattle = unit:isInBattle()
                    if not isInBattle then
                        table.insert(result, unit)
                    end
                end
            end
        end

        table.sort(result, sortFun)
        self:_updateCacheData(dataType, result)
    end

    return self._cacheData[dataType].list
end

function HeroData:getTransformSrcList()
    return {}
end

--获取主角静态Id
function HeroData:getRoleBaseId()
    for k, data in pairs(self._heroList) do
        local config = data:getConfig()
        if config.type == 1 then
            return config.id
        end
    end
    -- 建号之前，对话需求判断baseid，所以去掉assert
    -- assert(false, "can not find role baseId")
end

-- 调试时使用
function HeroData:setRoleDefaultId(baseId)
    self._defaultId = baseId
end

function HeroData:getRoleDefaultId()
    return self._defaultId
end

--获取主角id
function HeroData:getRoleId()
    for k, data in pairs(self._heroList) do
        local config = data:getConfig()
        if config.type == 1 then
            return data:getId()
        end
    end
end

--获取筛选掉相同baseId后的武将列表信息
function HeroData:getHeroListByFiltSameBaseId()
    local result = {}
    return result
end

function HeroData:isHaveHeroWithBaseId(base_id)
    return self._heroHaveMap[base_id]
end

--判断是否在武将列表中，根据baseId
function HeroData:isInListWithBaseId(baseId)
    for k, data in pairs(self._heroList) do
        local id = data:getBase_id()
        if id == baseId then
            return true
        end
    end
    return false
end

--拥有且与金将连携
function HeroData:isInListAndUnionJin(baseId)
	--for k, data in pairs(self._heroList) do
		--local id = data:getBase_id()
		--if id == baseId and data:getGoldHeroBaseID() > 0 then
			--return true
		--end
	--end
	local unitData = self._heroHaveMap[baseId]
	if unitData and unitData:getGoldHeroBaseID() > 0 then
		return true
	end
	return false
end

--判断是否有未上阵武将
function HeroData:isHaveHeroNotInBattle()
    for k, unit in pairs(self._heroList) do
        if unit:getConfig().type == 2 then
            local isInBattle = unit:isInBattle()
            local isInReinforcements = unit:isInReinforcements()
            -- local same = G_UserData:getTeam():isHaveSameName(unit:getBase_id())
            --未在阵容位，未在援军位，品质绿色及以上，和阵位上已有的武将不同名
            if unit:getGoldHeroBaseID() <= 0 and not isInBattle and not isInReinforcements and unit:getConfig().color >= 2 then
                return true
            end
        end
    end
    return false
end

--判断是否有可激活羁绊的武将
function HeroData:isHaveActiveYokeHeroNotInBattle()
    return false
end

--判断是否显示武将回收的红点
function HeroData:isShowRedPointOfHeroRecovery()
	return false
	--以下屏蔽碎片回收
    --[[local minBattleColor = G_UserData:getTeam():getMinBattleColor()
    local canRecovery = function(unit)
        local isDidTrain = unit:isDidTrain()
        if isDidTrain then
            local isInBattle = unit:isInBattle()
            if not isInBattle then
                return true
            end
        end
    end

    for k, unit in pairs(self._heroList) do
        local heroConfig = unit:getConfig()
        local heroType = heroConfig.type
        local color = heroConfig.color
        if heroType == 2 and color == 3 then -- 蓝将
            if canRecovery(unit) then
                return true
            end
        end
        if heroType == 2 and color == 4 and minBattleColor >= 5 then
            if canRecovery(unit) then
                return true
            end
        end
    end
    return false]]
end

--获取修炼过的英雄
function HeroData:getPractiseHeroList()
	local result = {}
	for _, unit in pairs(self._heroList) do
		if not unit:isLeader() and unit:isPractise() and not unit:isHeroJin() then
			table.insert(result, unit)
		end
	end
	table.sort(
		result,
		function(a, b)
			local linkA = a:getGoldHeroBaseID() > 0 and 1 or 0
			local linkB = b:getGoldHeroBaseID() > 0 and 1 or 0
			if linkA ~= linkB then
				return linkA < linkB
			end

			local battlea = a:isInBattle() and 1 or 0
			local battleb = b:isInBattle() and 1 or 0
			if battlea ~= battleb then
				return battlea > battleb
			end

			local bioa = a:hasFavorBioRed() and 1 or 0
			local biob = b:hasFavorBioRed() and 1 or 0
			if bioa ~= biob then
				return bioa > biob
			end

			local favorLevel = a:getFavorLevel()
			local favorLevel2 = b:getFavorLevel()
			if favorLevel ~= favorLevel2 then
				return favorLevel > favorLevel2
			end

			local colorA = a:getConfig().color
			local colorB = b:getConfig().color
			if colorA ~= colorB then
				return colorA > colorB
			end

			return a:getBase_id() < b:getBase_id()
		end
	)
	return result
end


--===================协议部分===================================================================
--武将升级
function HeroData:c2sHeroLevelUp(heroId, materials)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_HeroLevelUp,
        {
            id = heroId,
            materials = materials
        }
    )
end

function HeroData:_s2cHeroLevelUp(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end
    self:setSortDataDirty(true)
    G_UserData:getFragments():checkDirty(1)
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_HERO_TRAIN_TYPE1)
    G_SignalManager:dispatch(SignalConst.EVENT_HERO_LEVELUP)
    logWarn("HeroData:_s2cHeroLevelUp")
end

--武将突破
function HeroData:c2sHeroRankUp(id, heroIds,goldCost)
    if #heroIds == 0 then
        G_NetworkManager:send(
            MessageIDConst.ID_C2S_HeroRankUp,
            {
                id = id,
				goldCost = goldCost
            }
        )
    else
        G_NetworkManager:send(
            MessageIDConst.ID_C2S_HeroRankUp,
            {
                id = id,
                hero_id = heroIds
            }
        )
    end
end

function HeroData:_s2cHeroRankUp(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end
    self:setSortDataDirty(true)
    logWarn("HeroData:_s2cHeroRankUp")
    G_UserData:getFragments():checkDirty(1)
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_HERO_TRAIN_TYPE2)
	local baseID = rawget(message, "baseID") or nil
    G_SignalManager:dispatch(SignalConst.EVENT_HERO_RANKUP,baseID)
	
	G_AudioManager:playHeroBreakSound()
end

function HeroData:c2sHeroSkillLevelUp(heroId, costType)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_HeroSkillLevelUp,
        {
            hero_id = heroId,
            cost_type = costType
        }
    )
end

function HeroData:_s2cHeroSkillLevelUp(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_HERO_TRAIN_TYPE3)
    self:setSortDataDirty(true)
    G_UserData:getFragments():checkDirty(1)
    logWarn("HeroData:_s2cHeroSkillLevelUp")
    G_SignalManager:dispatch(SignalConst.EVENT_HERO_SKILL_LEVEL_UP, message)
end

--武将回收
function HeroData:c2sHeroRecycle(heroIds)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_HeroRecycle,
        {
            hero_id = heroIds
        }
    )
end

function HeroData:_s2cHeroRecycle(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end
    self:setSortDataDirty(true)
    local awards = rawget(message, "awards") or {}
    G_SignalManager:dispatch(SignalConst.EVENT_HERO_RECOVERY_SUCCESS, awards)
end

--武将重生
function HeroData:c2sHeroReborn(heroId)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_HeroReborn,
        {
            hero_id = heroId
        }
    )
end

function HeroData:_s2cHeroReborn(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end
    self:setSortDataDirty(true)
    local awards = rawget(message, "awards") or {}
    G_SignalManager:dispatch(SignalConst.EVENT_HERO_REBORN_SUCCESS, awards, 1)
end



function HeroData:c2SHeroStarLevelUp(heroId)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_HeroStarLevelUp,
        {
            hero_id = heroId
        }
    )
end

function HeroData:_s2cHeroStarLevelUp(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        dump(message)
        return
    end
    G_SignalManager:dispatch(SignalConst.EVENT_HERO_STAR_LEVEL_UP_SUCCESS)
end

function HeroData:setWillActiveFateCountDirty(isDirty)
    for k, unit in pairs(self._heroList) do
        unit:setWillActiveFateCountDirty(isDirty)
    end
end

function HeroData:_onEventGetActHeros()
    self:setSortDataDirty(true)
    if self._cacheData then
        self._cacheData[HeroConst.PACKAGE_DATA] = nil
    end
end

function HeroData:_onEventFateUpdate(event, heroId, oldHeroId)
    print("_onEventFateUpdate")

    --老的heroid和新的heroid对上阵的羁绊的计算
    local battleIds = G_UserData:getTeam():getHeroBaseIdsInBattle()
    for k, v in pairs(battleIds) do
        local unit = self:getUnitDataWithBaseId(v)
        if unit then
            unit:updateWillActiveFateCount()
        end
    end

    --被换下的hero也要重新更新羁绊
    if oldHeroId ~= 0 then
        local unit = self:getUnitDataWithId(oldHeroId)
        unit:updateWillActiveFateCount()
    end

    --初始化一些数据
    -- self._isNeedUpdateFate = true
    -- self._updateFateIndex = 0
    -- self._listBySort = {}
    -- for k, unit in pairs(self._heroList) do
    --     table.insert(self._listBySort, unit)
    -- end
    -- self._totalCount = self:getHeroTotalCount()
end

function HeroData:isNeedUpdateFate()
    return self._isNeedUpdateFate
end

function HeroData:updateHeroWillActiveFate()
    for i = self._updateFateIndex + 1, self._updateFateIndex + 5 do
        if self._listBySort[i] then
            self._listBySort[i]:updateWillActiveFateCount()
        end
    end
    self._updateFateIndex = self._updateFateIndex + 5
    if self._updateFateIndex >= self._totalCount then
        self._isNeedUpdateFate = false
    end
end

function HeroData:c2sHeroAwaken(heroId)
    G_NetworkManager:send(MessageIDConst.ID_C2S_HeroAwaken, {hero_id = heroId})
end

function HeroData:_s2cHeroAwaken(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end
    G_SignalManager:dispatch(SignalConst.EVENT_HERO_AWAKEN_SUCCESS)
end


function HeroData:c2sHeroSkillReborn(heroIds)
	G_NetworkManager:send(MessageIDConst.ID_C2S_HeroSkillReborn, {hero_ids = heroIds})
end

function HeroData:_s2cHeroSkillReborn(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	
	local awards = rawget(message, "award") or {}
	G_SignalManager:dispatch(SignalConst.EVENT_HERO_MAGIC_REBORN_SUCCESS, awards)
end




function HeroData:c2sHeroAscension(heroId)
	G_NetworkManager:send(MessageIDConst.ID_C2S_HeroAscension, {hero_id = heroId})
end

function HeroData:_s2cHeroAscension(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end

	G_SignalManager:dispatch(SignalConst.EVENT_HERO_ASCENSION_SUCCESS, message)
end


function HeroData:c2sHeroOneKeyAscension(heroId)
	
	G_NetworkManager:send(MessageIDConst.ID_C2S_HeroFastAscension, {hero_id = heroId})
end

function HeroData:_s2cHeroOneKeyAscension(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end

	G_SignalManager:dispatch(SignalConst.EVENT_HERO_ONEKEY_ASCENSION_SUCCESS)
end


function HeroData:c2sHeroFiveAscension(heroId)

	G_NetworkManager:send(MessageIDConst.ID_C2S_HeroFiveAscension, {hero_id = heroId})
end

function HeroData:_s2cHeroFiveAscension(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	G_SignalManager:dispatch(SignalConst.EVENT_HERO_FIVE_ASCENSION_SUCCESS)
end


function HeroData:initHeroBaseId()
    local baseId = self:getRoleBaseId()
    if not baseId or baseId == 0 then
        return self:getRoleDefaultId()
    end
    return baseId
end

-- 变身卡数据下发后，需要重置下主角（主角穿了变身卡，可能有皮肤）
function HeroData:resetHeroUnitData()
	for _, unit in pairs(self._heroList) do
		if unit:isLeader() then
			if G_UserData:getBase():isEquipAvatar() then
				local avatarId = G_UserData:getBase():getAvatar_id()
				local avatarData = G_UserData:getAvatar():getUnitDataWithId(avatarId)
				local skin = avatarData:getSkin_id()
				unit:setCurskin(skin)
			else
				unit:setCurskin(0)
			end
			
			break
		end
	end
end


function HeroData:getUpGoldHeroList()
	local result = {}
	for _, unit in pairs(self._heroList) do
		if not unit:isInBattle() and unit:isRedUpGold() then
			table.insert(result, unit)
		end
	end
	table.sort(
		result,
		function(a, b)
			local battlea = a:isInBattle() and 1 or 0
			local battleb = b:isInBattle() and 1 or 0
			if battlea ~= battleb then
				return battlea > battleb
			end

			local bioa = a:hasFavorBioRed() and 1 or 0
			local biob = b:hasFavorBioRed() and 1 or 0
			if bioa ~= biob then
				return bioa > biob
			end

			local favorLevel = a:getFavorLevel()
			local favorLevel2 = b:getFavorLevel()
			if favorLevel ~= favorLevel2 then
				return favorLevel > favorLevel2
			end

			local colorA = a:getConfig().color
			local colorB = b:getConfig().color
			if colorA ~= colorB then
				return colorA > colorB
			end

			return a:getBase_id() < b:getBase_id()
		end
	)
	return result
end


function HeroData:c2sGoldAddUnionSpecial(gold_id, red_id, slot_id)
	
	G_NetworkManager:send(MessageIDConst.ID_C2S_GoldAddUnionSpecial, {gold_id = gold_id,red_id = red_id,slot_id = slot_id})
end

function HeroData:_s2cGoldAddUnionSpecial(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	local slot = rawget(message, "slot_id") or 1
	G_UserData:getHero():setSortDataDirty(true)
	G_SignalManager:dispatch(SignalConst.EVENT_HERO_JIN_UNION_SUCCESSED,slot)
end

function HeroData:c2sGoldRemUnionSpecial(gold_id, slot_id)
	G_NetworkManager:send(MessageIDConst.ID_C2S_GoldRemUnionSpecial, {id = gold_id,slot_id = slot_id})
end

function HeroData:_s2cGoldRemUnionSpecial(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	local slot = rawget(message, "slot_id") or 1
	G_UserData:getHero():setSortDataDirty(true)
	G_SignalManager:dispatch(SignalConst.EVENT_HERO_JIN_UNION_SUCCESSED,slot)
end

function HeroData:c2sGoldLifeRankUp(heroId)
	G_NetworkManager:send(MessageIDConst.ID_C2S_GoldLifeRankUp, {id = heroId})
end

function HeroData:_s2cGoldLifeRankUp(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	G_SignalManager:dispatch(SignalConst.EVENT_HERO_JIN_LIFE_UP_SUCCESSED)
end

-- 要义觉醒时，传costs参数
function HeroData:c2sLimitHeroAwaken(heroId, costs)
	G_NetworkManager:send(MessageIDConst.ID_C2S_LimitHeroAwaken, {hero_id = heroId, costs = costs})
end

function HeroData:_s2cLimitHeroAwaken(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	G_SignalManager:dispatch(SignalConst.EVENT_HERO_LIMIT_AWAKEN_SUCCESS,message)
end


function HeroData:c2sGoldRecyclingUpgrade(upgradeId,heroId,awards1)
	G_NetworkManager:send(MessageIDConst.ID_C2S_GoldRecyclingUpgrade, {upgrade_id = upgradeId,hero_id = heroId,awards = awards1})
end

function HeroData:_s2cGoldRecyclingUpgrade(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	G_SignalManager:dispatch(SignalConst.EVENT_HERO_RECY_UP_SUCCESS,message)
end

function HeroData:c2sHeroShenMoSkillUp(hero_id,skill_type,cost)
	G_NetworkManager:send(MessageIDConst.ID_C2S_HeroShenMoSkillUp, {hero_id = hero_id,skill_type = skill_type,cost = cost})
end

function HeroData:_s2cHeroShenMoSkillUp(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	self:_heroShenMoSkillUp(message)
end

function HeroData:_heroShenMoSkillUp(message)
	
	G_SignalManager:dispatch(SignalConst.EVENT_HERO_GOD_DEMON_SKILL_UP,message)
end


function HeroData:c2sHeroBoundActive(hero_id,bond_id)
	G_NetworkManager:send(MessageIDConst.ID_C2S_HeroShenMoBond, {hero_id = hero_id,bond_id = bond_id})
end

function HeroData:_s2cHeroBoundActive(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	self:_heroBoundActive(message)
end

function HeroData:_heroBoundActive(message)

	G_SignalManager:dispatch(SignalConst.EVENT_HERO_GOD_BOUND_ACTIVE,message)
end


--红升金
function HeroData:c2sHeroRedUpGold(heroId,chooseCost)
	G_NetworkManager:send(MessageIDConst.ID_C2S_HeroRedUpGold, {hero_id = heroId,choose_cost = chooseCost})
end

function HeroData:_s2cHeroRedUpGold(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	self:_heroRedUpGold(message)
end

function HeroData:_heroRedUpGold(message)

	G_SignalManager:dispatch(SignalConst.EVENT_HERO_RED_UP_GOLD,message)
end


function HeroData:setUnionSlotIdx(idx)
	self._selectSlot = idx
end

function HeroData:getUnionSlotIdx()
	return self._selectSlot or 1
end

--红升金武将重生
function HeroData:c2sHeroRedUpGoldReborn(heroId)
	G_NetworkManager:send(
		MessageIDConst.ID_C2S_HeroRedUpGoldReborn,
		{
			hero_id = heroId
		}
	)
end

function HeroData:_s2cHeroRedUpGoldReborn(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	self:_heroRedUpGoldReborn(message)
end

function HeroData:_heroRedUpGoldReborn(message)
	
	self:setSortDataDirty(true)
	local awards = rawget(message, "awards") or {}
	G_SignalManager:dispatch(SignalConst.EVENT_HERO_RED_UP_GOLD_REBORN_SUCCESS, awards, 1)
end

function HeroData:c2sHeroLevelRankUp(id,materials,hero_id,goldCost)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_HeroLevelRankUp,
        {
            id = id,
            materials = materials,
            -- hero_id = hero_id,
            goldCost = goldCost
        }
    )
end

function HeroData:_s2cHeroLevelRankUp(id, message)
    self:_dealWithHeroLevelRankUp(id,message)
end

function HeroData:_dealWithHeroLevelRankUp(id,message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end
    self:setSortDataDirty(true)
    G_UserData:getFragments():checkDirty(1)

    local baseID = rawget(message, "baseID") or nil
    G_SignalManager:dispatch(SignalConst.EVENT_HERO_LEVELUP_AND_RANKUP,baseID)
    G_AudioManager:playHeroBreakSound()
end




return HeroData
