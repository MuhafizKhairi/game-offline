--
-- Author: Liangxu
-- Date: 2017-04-06 11:28:23
-- 装备数据
local BaseData = require("app.data.BaseData")
local EquipmentData = class("EquipmentData", BaseData)
local EquipmentUnitData = require("app.data.EquipmentUnitData")
local UserDataHelper = require("app.utils.UserDataHelper")
local TeamDataHelper = require("app.utils.data.TeamDataHelper")
local EquipDataHelper = require("app.utils.data.EquipDataHelper")

-- local EquipTrainHelper = require("app.scene.view.equipTrain.EquipTrainHelper")

local schema = {}
schema["curEquipId"] = {"number", 0} --当前选中的装备Id
schema["dirty"] = {"boolean", true}
EquipmentData.schema = schema

function EquipmentData:ctor(properties)
    EquipmentData.super.ctor(self, properties)

    self._equipmentList = {}
    self._cacheSortData = {}
    self._goldenMapIds = {}
    G_NetworkManager:beginCache(self.__cname)
    G_NetworkManager:add(MessageIDConst.ID_S2C_GetEquipment, handler(self, self._s2cGetEquipment))
    G_NetworkManager:add(MessageIDConst.ID_S2C_AddFightEquipment, handler(self, self._s2cAddFightEquipment))
    G_NetworkManager:add(MessageIDConst.ID_S2C_ClearFightEquipment, handler(self, self._s2cClearFightEquipment))
    G_NetworkManager:add(MessageIDConst.ID_S2C_UpgradeEquipment, handler(self, self._s2cUpgradeEquipment))
    G_NetworkManager:add(MessageIDConst.ID_S2C_RefineEquipment, handler(self, self._s2cRefineEquipment))
    G_NetworkManager:add(MessageIDConst.ID_S2C_EquipmentRecycle, handler(self, self._s2cEquipmentRecycle))
    G_NetworkManager:add(MessageIDConst.ID_S2C_EquipmentReborn, handler(self, self._s2cEquipmentReborn))
    G_NetworkManager:add(MessageIDConst.ID_S2C_SuperUpgradeEquipment, handler(self, self._s2cSuperUpgradeEquipment))
    G_NetworkManager:add(MessageIDConst.ID_S2C_EquipmentLimitCost, handler(self, self._s2cEquipmentLimitCost))
	G_NetworkManager:add(MessageIDConst.ID_S2C_EquipmentAwaken, handler(self,self._s2cEquipmentAwaken))
	G_NetworkManager:add(MessageIDConst.ID_S2C_ExchangeEquipment, handler(self,self._s2cExchangeEquipment))
	G_NetworkManager:add(MessageIDConst.ID_S2C_EquipmentAdvanced, handler(self,self._s2cEquipmentUpJin))
	G_NetworkManager:add(MessageIDConst.ID_S2C_GetGoldenMapInfo, handler(self,self._s2cGetGoldenMapInfo))
	G_NetworkManager:add(MessageIDConst.ID_S2C_GoldenMapActive, handler(self,self._s2cGoldenMapActive))
	G_NetworkManager:add(MessageIDConst.ID_S2C_UpgradeGoldenMapLevel, handler(self,self._s2cUpgradeGoldenMapLevel))
	G_NetworkManager:add(MessageIDConst.ID_S2C_EquipmentImprint, handler(self,self._s2cEquipmentImprint))
	G_NetworkManager:add(MessageIDConst.ID_S2C_EquipmentImprintSure, handler(self,self._s2cEquipmentImprintSure))
	G_NetworkManager:add(MessageIDConst.ID_S2C_EquipmentTranImprint, handler(self,self._s2cEquipmentTranImprint))
	
	
	
    G_NetworkManager:endCache()

    self:_initMasterMapConfig()
end

function EquipmentData:clear()
    G_NetworkManager:removeCache(self.__cname)
end

function EquipmentData:_initMasterMapConfig()
    local EquipMasterHelper = require("app.scene.view.equipTrain.EquipMasterHelper")
    self._masterMapConfig = EquipMasterHelper.getMasterConfigMap()
end

function EquipmentData:getMasterMapConfig()
    return self._masterMapConfig
end

--创建临时装备数据
function EquipmentData:createTempEquipUnitData(baseId)
    local baseData = {}
    baseData.id = 1
    baseData.base_id = baseId or 1
    baseData.level = 1
    baseData.exp = 1
    baseData.star = 1
    baseData.rank = 1
    baseData.money = 1
    baseData.time = 1
    baseData.user_id = 1
    baseData.r_level = 0
    baseData.r_exp = 1
    baseData.all_exp = 1
    local unitData = EquipmentUnitData.new()
    unitData:updateData(baseData)
    unitData:setIsUserEquip(false)

    return unitData
end

function EquipmentData:reset()
    self._equipmentList = {}
end

function EquipmentData:getEquips()
	return self._equipmentList
end

function EquipmentData:_setEquipmentData(data)
    local unitData = self._equipmentList["k_" .. tostring(data.id)]
    if not unitData then
        unitData = EquipmentUnitData.new()
    end
    unitData:updateData(data)
    self._equipmentList["k_" .. tostring(data.id)] = unitData
    self:setDirty(true)
end

function EquipmentData:_s2cGetEquipment(id, message)
    self._equipmentList = {}
    local equipmentList = rawget(message, "equipments") or {}
    for i, data in ipairs(equipmentList) do
        self:_setEquipmentData(data)
    end
end

--
function EquipmentData:getEquipmentIdsWithBaseId(base_id)
    local ids = {}
    for i, data in pairs(self._equipmentList) do
        if data:getBase_id() == base_id and data:getId() ~= self:getCurEquipId() then
            table.insert(ids, data:getId())
        end
    end
    return ids
end

function EquipmentData:getEquipmentDataWithId(id)
    return self._equipmentList["k_" .. id]
end

function EquipmentData:updateData(data)
    if data == nil or type(data) ~= "table" then
        return
    end
    if self._equipmentList == nil then
        return
    end
    for i = 1, #data do
        self:_setEquipmentData(data[i])
    end
end

function EquipmentData:insertData(data)
    if data == nil or type(data) ~= "table" then
        return
    end
    if self._equipmentList == nil then
        return
    end
    for i = 1, #data do
        self:_setEquipmentData(data[i])
    end
    G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, FunctionConst.FUNC_EQUIP)
end

function EquipmentData:deleteData(data)
    if data == nil or type(data) ~= "table" then
        return
    end
    if self._equipmentList == nil then
        return
    end
    for i = 1, #data do
        local id = data[i]
        self._equipmentList["k_" .. tostring(id)] = nil
    end
    self:setDirty(true)
end

function EquipmentData:getEquipTotalCount()
    local count = 0
    for k, v in pairs(self._equipmentList) do
        count = count + 1
    end
    return count
end

function EquipmentData:getEquipIdWithBaseId(baseId)
    for k, data in pairs(self._equipmentList) do
        if data:getBase_id() == baseId then
            return data:getId()
        end
    end
    return nil
end

--获取排序后的装备列表数据
function EquipmentData:getListDataBySort()
    if self._cacheSortData == nil or self:isDirty() then
        local result = {}
        local wear = {} --已穿戴
        local noWear = {} --未穿戴

        local function sortFun(a, b)
            local configA = a:getConfig()
            local configB = b:getConfig()
            if configA.potential ~= configB.potential then
                -- if configA.color ~= configB.color then
                -- return configA.color > configB.color
                return configA.potential > configB.potential
            elseif a:getLevel() ~= b:getLevel() then
                return a:getLevel() > b:getLevel()
            elseif a:getR_level() ~= b:getR_level() then
                return a:getR_level() > b:getR_level()
            else
                return configA.id < configB.id
            end
        end

        for k, data in pairs(self._equipmentList) do
            local isInBattle = data:isInBattle()
            if isInBattle then
                table.insert(wear, data)
            else
                table.insert(noWear, data)
            end
        end

        table.sort(wear, sortFun)
        table.sort(noWear, sortFun)

        for i, data in ipairs(wear) do
            table.insert(result, data)
        end

        for i, data in ipairs(noWear) do
            table.insert(result, data)
        end
        self:setDirty(false)
        self._cacheSortData = result
    end

    return self._cacheSortData
end

--根据装备位置获取更换装备列表
function EquipmentData:getReplaceEquipmentListWithSlot(pos, slot, withoutSort)
    local result = {}
    local noWear = {}
    local wear = {}

    local function sortFun(a, b)
        local configA = a:getConfig()
        local configB = b:getConfig()
        local yokeA = a:isYokeRelation() == true and 1 or 0
        local yokeB = b:isYokeRelation() == true and 1 or 0
        if yokeA ~= yokeB then
            return yokeA > yokeB
        elseif configA.potential ~= configB.potential then
            -- elseif configA.color ~= configB.color then
            -- return configA.color > configB.color
            return configA.potential > configB.potential
        elseif a:getLevel() ~= b:getLevel() then
            return a:getLevel() > b:getLevel()
        elseif a:getR_level() ~= b:getR_level() then
            return a:getR_level() > b:getR_level()
        else
            return configA.id < configB.id
        end
    end

    -- local heroBaseId = TeamDataHelper.getHeroBaseIdWithPos(pos)
	
	local BattleResourceData = G_UserData:getBattleResource()
    for k, unit in pairs(self._equipmentList) do
        if unit:getConfig().type == slot then
            -- local isYoke = EquipDataHelper.isHaveYokeBetweenHeroAndEquip(heroBaseId, unit:getBase_id())
            -- unit:setYokeRelation(isYoke)
            local data = BattleResourceData:getEquipDataWithId(unit:getId())
            if data then
                if data:getPos() ~= pos then
                    table.insert(wear, unit)
                end
            else
                table.insert(noWear, unit)
            end
        end
    end
    if not withoutSort then
        table.sort(wear, sortFun)
        table.sort(noWear, sortFun)
    end

    for i, data in ipairs(noWear) do
        table.insert(result, data)
    end
    for i, data in ipairs(wear) do
        table.insert(result, data)
    end

    return result, noWear, wear
end

-- 获取槽位最好的装备
function EquipmentData:getBestBySlots(slots)
    local function isBetter(a, b)
        local colorA = a:getConfig().potential
        local rLevelA = a:getR_level()
        local levelA = a:getLevel()

        local colorB = b:getConfig().potential
        local levelB = b:getLevel()
        local rLevelB = b:getR_level()

        if colorA ~= colorB then
            return colorA > colorB
        elseif rLevelA ~= rLevelB then
            return rLevelA > rLevelB
        elseif levelA ~= levelB then
            return levelA > levelB
        else
            return a:getId() > b:getId()
        end
    end

    local result = {}
    for k, unit in pairs(self._equipmentList) do
        local isInBattle = unit:isInBattle()
        if not isInBattle then
            for _, slot in pairs(slots) do
                if unit:getConfig().type == slot then
                    if not result[slot] then
                        result[slot] = unit
                    elseif isBetter(unit, result[slot]) then
                        result[slot] = unit
                    end
                end
            end
        end
    end
    return result
end

-- 获取阵位上最好的装备
function EquipmentData:getBestsByPos(pos)
    local function isBetter(a, b)
        local colorA = a:getConfig().potential
        local rLevelA = a:getR_level()
        local levelA = a:getLevel()

        local colorB = b:getConfig().potential
        local rLevelB = b:getR_level()
        local levelB = b:getLevel()

        if colorA ~= colorB then
            return colorA > colorB
        elseif rLevelA ~= rLevelB then
            return rLevelA > rLevelB
        elseif levelA ~= levelB then
            return levelA > levelB
        end
    end

    local bests = self:getBestBySlots({1, 2, 3, 4})
    local equips = G_UserData:getBattleResource():getSlotEquipsWithPos(pos)
    local result = {}
    local MAX_SLOTS = 4
    for slot = 1, MAX_SLOTS do
        if bests[slot] then
            if not equips[slot] then
                result[slot] = bests[slot]
            else
                if isBetter(bests[slot], equips[slot]) then
                    result[slot] = bests[slot]
                end
            end
        end
    end
    return result
end

function EquipmentData:getImprintEquips(type)
	
	local result = {}
	for k, unit in pairs(self._equipmentList) do

		if unit:getConfig().imprint_type ~= "" then
			if type then
				if unit:getConfig().type == type then
					table.insert(result,unit)
				end
			else
				table.insert(result,unit)
			end
		end

	end
					
	return result
end

--获取装备回收列表
function EquipmentData:getRecoveryList()
    local result = {}

    local sortFun = function(a, b)
        local colorA = a:getConfig().potential
        local colorB = b:getConfig().potential
        local typeA = a:getConfig().type
        local typeB = b:getConfig().type
        local isTrainA = a:isDidTrain() and 1 or 0
        local isTrainB = b:isDidTrain() and 1 or 0

        if colorA ~= colorB then
            return colorA < colorB
        elseif typeA ~= typeB then
            return typeA < typeB
        elseif isTrainA ~= isTrainB then
            return isTrainA < isTrainB
        elseif a:getR_level() ~= b:getR_level() then
            return a:getR_level() < b:getR_level()
        elseif a:getLevel() ~= b:getLevel() then
            return a:getLevel() < b:getLevel()
        else
            return a:getBase_id() < b:getBase_id()
        end
    end

    for k, unit in pairs(self._equipmentList) do
        local color = unit:getConfig().color
        local isempty = self:isRecoveryEmpty(unit:getConfig())
        if not isempty then --红色不可回收
            local isInBattle = unit:isInBattle()
            if not isInBattle then
                table.insert(result, unit)
            end
        end
    end

    table.sort(result, sortFun)

    return result
end

function EquipmentData:isRecoveryEmpty(config)
    local fragment = require("app.config.fragment").get(config.fragment_id)
    assert(fragment, "can not found cfg in fragment by id=" .. config.fragment_id)
    return fragment.recycle_size == 0
end

--获取装备回收自动添加列表
function EquipmentData:getRecoveryAutoList()
    local result = {}
    local equipmentSlot = EquipDataHelper.getBattleEquipmentSlotMinPotentail()

    local sortFun = function(a, b)
        local colorA = a:getConfig().potential
        local colorB = b:getConfig().potential
        local typeA = a:getConfig().type
        local typeB = b:getConfig().type
        local isTrainA = a:isDidTrain() and 1 or 0
        local isTrainB = b:isDidTrain() and 1 or 0

        if colorA ~= colorB then
            return colorA < colorB
        elseif typeA ~= typeB then
            return typeA < typeB
        elseif isTrainA ~= isTrainB then
            return isTrainA < isTrainB
        elseif a:getR_level() ~= b:getR_level() then
            return a:getR_level() < b:getR_level()
        elseif a:getLevel() ~= b:getLevel() then
            return a:getLevel() < b:getLevel()
        else
            return a:getBase_id() < b:getBase_id()
        end
    end

    for k, unit in pairs(self._equipmentList) do
        local color = unit:getConfig().potential
        local type = unit:getConfig().type
        local isEmpty = self:isRecoveryEmpty(unit:getConfig())
        local minPotential = equipmentSlot[type].min
        local count = equipmentSlot[type].count
        if not isEmpty and count >= 6 and color <= minPotential then
            local isInBattle = unit:isInBattle()
            if not isInBattle then
                table.insert(result, unit)
            end
        end
    end

    table.sort(result, sortFun)

    return result
end

function EquipmentData:haveCanOneKeyRecovery()
    local equipmentSlot = EquipDataHelper.getBattleEquipmentSlotMinPotentail()
    for k, unit in pairs(self._equipmentList) do
        local color = unit:getConfig().potential
        local type = unit:getConfig().type
        local isEmpty = self:isRecoveryEmpty(unit:getConfig())
        local minPotential = equipmentSlot[type].min
        local count = equipmentSlot[type].count
        if not isEmpty and count >= 6 and color <= minPotential then
            local isInBattle = unit:isInBattle()
            if not isInBattle then
                return true
            end
        end
    end
    return false
end

--获取装备重生列表
function EquipmentData:getRebornList()
    local result = {}

    local sortFun = function(a, b)
        local colorA = a:getConfig().color
        local colorB = b:getConfig().color
        local typeA = a:getConfig().type
        local typeB = b:getConfig().type
        local isTrainA = a:isDidTrain() and 1 or 0
        local isTrainB = b:isDidTrain() and 1 or 0

        if colorA ~= colorB then
            return colorA < colorB
        elseif typeA ~= typeB then
            return typeA < typeB
        elseif isTrainA ~= isTrainB then
            return isTrainA < isTrainB
        elseif a:getR_level() ~= b:getR_level() then
            return a:getR_level() < b:getR_level()
        elseif a:getLevel() ~= b:getLevel() then
            return a:getLevel() < b:getLevel()
        else
            return a:getBase_id() < b:getBase_id()
        end
    end

    for k, unit in pairs(self._equipmentList) do
        local color = unit:getConfig().color
        -- if color ~= 6 then --红色不可回收
        local isDidStrengthen = unit:isDidStrengthen()
        local isDidRefine = unit:isDidRefine()
        local islimit = unit:isLimitUp()
        if isDidStrengthen or isDidRefine or islimit then
            local isInBattle = unit:isInBattle()
            if not isInBattle then
                table.insert(result, unit)
            end
        end
        -- end
    end

    table.sort(result, sortFun)

    return result
end

--判断是否有没穿戴的装备，且装备slot符合要求（红点机制）
function EquipmentData:isHaveEquipmentNotInPos(slot)
    for k, unit in pairs(self._equipmentList) do
        local pos = unit:getPos()
        if pos == nil and unit:getConfig().type == slot then
            return true
        end
    end
    return false
end

--判断是否有更好的装备（红点机制）
function EquipmentData:isHaveBetterEquip(pos, slot)
    local function isBetter(a, b) --retrun true: a比b好
        local colorA = a:getConfig().potential
        local levelA = a:getLevel()
        local rLevelA = a:getR_level()

        local colorB = b:getConfig().potential
        local levelB = b:getLevel()
        local rLevelB = b:getR_level()

        if colorA ~= colorB then
            return colorA > colorB
        elseif rLevelA ~= rLevelB then
            return rLevelA > rLevelB
        elseif levelA ~= levelB then
            return levelA > levelB
        end
    end

    local equipId = G_UserData:getBattleResource():getResourceId(pos, 1, slot)
    if not equipId then
        return false
    end

    local equipData = G_UserData:getEquipment():getEquipmentDataWithId(equipId)
    if not equipData then
        return false
    end

    for k, unit in pairs(self._equipmentList) do
        local pos = unit:getPos()
        if pos == nil and unit:getConfig().type == slot then
            if isBetter(unit, equipData) then
                return true
            end
        end
    end
    return false
end

function EquipmentData:getGoldenMapIds(page)
	if self._goldenMapIds[page] then return self._goldenMapIds[page] end
	local equipment_golden_map = require("app.config.equipment_golden_map")
	local length = equipment_golden_map.length()
	for i = 1, length do 
		local data = equipment_golden_map.indexOf(i)
		if data then
			if not self._goldenMapIds[data.page_type] then
				self._goldenMapIds[data.page_type] = {}
			end
			table.insert(self._goldenMapIds[data.page_type], data)
		end
	end
	return self._goldenMapIds[page]
end

--==========================协议部分=======================================================
--穿装备
function EquipmentData:c2sAddFightEquipment(pos, slot, id)
    local param = {
        slot = slot,
        id = id
    }
    local list = {}
    table.insert(list, param)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_AddFightEquipment,
        {
            pos = pos,
            equip_param = list
        }
    )
end

--穿装备
function EquipmentData:c2sAddFightEquipments(pos, list)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_AddFightEquipment,
        {
            pos = pos,
            equip_param = list
        }
    )
end

function EquipmentData:_s2cAddFightEquipment(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end

    local pos = rawget(message, "pos")
    local equip_param = rawget(message, "equip_param") or {}
    local lastSlot, lastEquipId, lastOldId = nil, nil, 0
    for i = 1, #equip_param do
        local slot = rawget(equip_param[i], "slot")
        local equipId = rawget(equip_param[i], "id")
        local oldId = rawget(equip_param[i], "old_id") or 0
        local oldPos = rawget(equip_param[i], "old_pos") or 0
        local oldSlot = rawget(equip_param[i], "old_slot") or 0
        lastSlot, lastEquipId, lastOldId = slot, equipId, oldId
        G_UserData:getBattleResource():setEquipPosTable(pos, slot, equipId, oldId, oldPos, oldSlot)
    end
    self:setDirty(true)
    G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_ADD_SUCCESS, lastOldId, pos, lastSlot, lastEquipId, message)
    G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, FunctionConst.FUNC_EQUIP)
end

--脱装备
function EquipmentData:c2sClearFightEquipment(pos, slot)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_ClearFightEquipment,
        {
            pos = pos,
            slot = slot
        }
    )
end

function EquipmentData:_s2cClearFightEquipment(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end

    local pos = rawget(message, "pos")
    local slot = rawget(message, "slot")
    local oldId = rawget(message, "old_id")

    G_UserData:getBattleResource():clearEquipPosTable(pos, slot, oldId)
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_EQUIP)
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_EQUIP_STRENG_ONEKEY, pos)
    self:setDirty(true)
    G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_CLEAR_SUCCESS, oldId, pos, slot)
    G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, FunctionConst.FUNC_EQUIP)
end

--强化装备
function EquipmentData:c2sUpgradeEquipment(id, times)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_UpgradeEquipment,
        {
            id = id,
            times = times
        }
    )
end

function EquipmentData:_s2cUpgradeEquipment(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end

    local times = rawget(message, "times") or 0 --强化次数
    local critTimes = rawget(message, "crit_times") or 0 --暴击次数
    local breakReason = rawget(message, "break_reason") or 0 --结束理由, 1钱不足，2到最大等级
    local level = rawget(message, "level") or 0 --强化后等级
    local crits = rawget(message, "crits") or {} --暴击日志
    local saveMoney = rawget(message, "save_money") or 0 --节省的钱

    local data = {
        times = times,
        critTimes = critTimes,
        breakReason = breakReason,
        level = level,
        crits = crits,
        saveMoney = saveMoney
    }
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_EQUIP)
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_EQUIP_STRENG_ONEKEY)
    G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_UPGRADE_SUCCESS, data)
end

--精炼装备
function EquipmentData:c2sRefineEquipment(id, type, item)
    if item then
        G_NetworkManager:send(
            MessageIDConst.ID_C2S_RefineEquipment,
            {
                id = id,
                type = type,
                item = item
            }
        )
    else
        G_NetworkManager:send(
            MessageIDConst.ID_C2S_RefineEquipment,
            {
                id = id,
                type = type
            }
        )
    end
end

function EquipmentData:_s2cRefineEquipment(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end

    local rLevel = rawget(message, "r_level") or 0 --精炼后的等级
    local rExp = rawget(message, "r_exp") or 0 --精炼后的经验
    local subItem = rawget(message, "sub_item") or {} --所需要的精炼石

    local data = {
        rLevel = rLevel,
        rExp = rExp,
        subItem = subItem
    }
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_EQUIP)
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_EQUIP_STRENG_ONEKEY)
    G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_REFINE_SUCCESS, data)
end

--装备回收
function EquipmentData:c2sEquipmentRecycle(equipIds)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_EquipmentRecycle,
        {
            equipment_id = equipIds
        }
    )
end

function EquipmentData:_s2cEquipmentRecycle(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end

    local awards = rawget(message, "awards") or {}
    G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_RECOVERY_SUCCESS, awards, 4)
end

--装备重生
function EquipmentData:c2sEquipmentReborn(equipId)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_EquipmentReborn,
        {
            equipment_id = equipId
        }
    )
end

function EquipmentData:_s2cEquipmentReborn(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end

    local awards = rawget(message, "awards") or {}
    G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_REBORN_SUCCESS, awards, 3)
end

--一键强化
function EquipmentData:c2sSuperUpgradeEquipment(pos)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_SuperUpgradeEquipment,
        {
            pos = pos
        }
    )
end

function EquipmentData:_s2cSuperUpgradeEquipment(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end

    local crits = rawget(message, "critss") or {}
    local saveMoney = rawget(message, "save_money") or 0
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_EQUIP)
    -- G_UserData:getTeam():setRedPointDirty(FunctionConst.FUNC_EQUIP_STRENG_ONEKEY)
    G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_SUPER_UPGRADE_SUCCESS, crits, saveMoney)
end

-- //宝物橙升红
-- message C2S_EquipmentLimitCost {
-- 	optional uint64 id = 1;  正在升阶的装备id唯一
-- 	optional uint32 index = 2; // 0 表示界限突破 1精炼石  2同名卡  3春秋  4战国
-- 	optional Item materials = 3; //升级材料
-- 	repeated uint64 cards = 4; //同名卡id唯一（多个）
-- }
function EquipmentData:c2sEquipmentLimitCost(_id, pos, subItem)
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_EquipmentLimitCost,
        {
            id = _id,
            index = pos,
            materials = subItem,
            cards = {subItem.id}
        }
    )
end

-- message S2C_EquipmentLimitCost {
-- 	optional uint32 ret = 1;
-- 	optional uint32 index = 2;  --操作类型
-- }
function EquipmentData:_s2cEquipmentLimitCost(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
        return
    end
    local index = rawget(message, "index")
    G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_LIMIT_UP_PUT_RES, index)
    G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE)
    if index == 2 then -- 同名卡
        G_SignalManager:dispatch(SignalConst.EVENT_UPDATE_EQUIPMENT_NUMS)
    end
end

--装备觉醒
function EquipmentData:c2sEquipmentAwaken(equipId,itemIds, materials,anyNum)
	
	G_NetworkManager:send(
		MessageIDConst.ID_C2S_EquipmentAwaken,
		{
			id = equipId,
			material_equipment = itemIds,
            materials = materials,
			eq_material_num = anyNum
			
		}
	)
end

function EquipmentData:_s2cEquipmentAwaken(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_AWAKEN_SUCCESS)
end


--交换装备
function EquipmentData:c2sExchangeEquipment(pos1,pos2,slot,exchangeall)
	
	G_NetworkManager:send(
		MessageIDConst.ID_C2S_ExchangeEquipment,
		{
			pos1 = pos1,
			pos2 = pos2,
			slot = slot,
			exchange_all = exchangeall or false 
		}
	)
	
end

function EquipmentData:_s2cExchangeEquipment(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	
	local pos1 = rawget(message, "pos1")
	local pos2 = rawget(message, "pos2")
	
	local equip_param1 = rawget(message, "equip_param1") or {}
	local equip_param2 = rawget(message, "equip_param2") or {}
	
	local function updateEquips(equipParam,pos)
		for i = 1, #equipParam do
			
			local slot = rawget(equipParam[i], "slot")
			local id = rawget(equipParam[i], "id")
			local oldId = rawget(equipParam[i], "old_id") or 0
			local oldPos = rawget(equipParam[i], "old_pos") or 0
			local oldSlot = rawget(equipParam[i], "old_slot") or 0
			
			if id > 0 then
				local eqdata = self:getEquipmentDataWithId(id)
				print("name:",eqdata:getConfig().name)
			end
			
			G_UserData:getBattleResource():setEquipPosTable2(pos, slot, id, oldId, oldPos, oldSlot)
		end
	end

	updateEquips(equip_param1,pos1)
	updateEquips(equip_param2,pos2)
	G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_EXCHANGE_SUCCESS,pos1,pos2)
	
end

--装备进阶到金
function EquipmentData:c2sEquipmentUpJin(id)

	G_NetworkManager:send(MessageIDConst.ID_C2S_EquipmentAdvanced,{id = id})
	
end

function EquipmentData:_s2cEquipmentUpJin(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_UPJIN_SUCCESS)
end

--光谱信息
function EquipmentData:getJinMapInfo() 
	return self._goldens or  {}
end

function EquipmentData:c2sGetGoldenMapInfo()

	G_NetworkManager:send(MessageIDConst.ID_C2S_GetGoldenMapInfo,{})
end

function EquipmentData:_s2cGetGoldenMapInfo(id, message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	self._goldens = {}
	local goldens = rawget(message, "goldens") or {}
	for k, v in pairs(goldens) do
		self._goldens[v.id] = v
	end
	G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_UPJIN_MAP_INFO_SUCCESS)

end

--激活
function EquipmentData:c2sGoldenMapActive(id)

	G_NetworkManager:send(MessageIDConst.ID_C2S_GoldenMapActive,{id = id})
end

function EquipmentData:_s2cGoldenMapActive(id, message)
	
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	local golden = rawget(message, "golden") or nil
	if golden then
		self._goldens[golden.id] = golden
	end
	G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_UPJIN_MAP_ACTIVE_SUCCESS,golden)
	
end

--升级
function EquipmentData:c2sUpgradeGoldenMapLevel(id)

	G_NetworkManager:send(MessageIDConst.ID_C2S_UpgradeGoldenMapLevel,{id = id})
end

function EquipmentData:_s2cUpgradeGoldenMapLevel(id, message)

	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	local golden = rawget(message, "golden") or nil
	if golden then
		self._goldens[golden.id] = golden
	end
	G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_UPJIN_MAP_ACTIVE_SUCCESS)
	
end

--刻印
function EquipmentData:c2sEquipmentImprint(id,type,slot)

	G_NetworkManager:send(MessageIDConst.ID_C2S_EquipmentImprint,{equipment_id = id,imprint_type = type,slot = slot})
end

function EquipmentData:_s2cEquipmentImprint(id, message)

	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	--local golden = rawget(message, "golden") or nil

	G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_IMPRINT_SUCCESS,message)

	--optional uint32 ret = 1;
	--optional uint32 equipment_id = 2;
	--optional uint32 imprint_type = 3;//1:免费刻印 2:付费道具刻印
	--optional uint32 old_id = 4;
	--optional uint32 old_level = 5;
	--optional uint32 new_id = 6;
	--optional uint32 new_level = 7;
end


--确认刻印

function EquipmentData:c2sEquipmentImprintSure(id,type,slot)

	G_NetworkManager:send(MessageIDConst.ID_C2S_EquipmentImprintSure,{equipment_id = id,sure_type = type,slot = slot})
end


function EquipmentData:_s2cEquipmentImprintSure(id, message)

	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	
	G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_IMPRINT_SURE_SUCCESS,message)
	
	
end

--刻印转移
function EquipmentData:c2sEquipmentTranImprint(id,recv_equipment_id)

	G_NetworkManager:send(MessageIDConst.ID_C2S_EquipmentTranImprint,{equipment_id = id,recv_equipment_id = recv_equipment_id})
end


function EquipmentData:_s2cEquipmentTranImprint(id, message)

	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	local equipId = rawget(message, "recv_equipment_id") or nil
	G_SignalManager:dispatch(SignalConst.EVENT_EQUIP_IMPRINT_CHANGE_SUCCESS,equipId)

end

return EquipmentData
