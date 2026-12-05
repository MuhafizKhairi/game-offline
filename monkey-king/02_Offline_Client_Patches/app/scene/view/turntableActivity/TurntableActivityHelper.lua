-- 
-- Author: sxf
-- Date: 2021-03-22
-- Desc: 转盘活动帮助类
-- 

local DrawActivityConst = require("app.const.DrawActivityConst")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local DataConst = require("app.const.DataConst")
local UserDataHelper = require("app.utils.UserDataHelper")
local turntable_progress_rewards = require("app.config.turntable_progress_rewards")
local TurntableActivityHelper     = {}

TurntableActivityHelper.STATUS_DRAW_AWARD_PROGRESS = 0
TurntableActivityHelper.STATUS_DRAW_AWARD_CAN_RECEIVE = 1
TurntableActivityHelper.STATUS_DRAW_AWARD_RECEIVED = 2

function TurntableActivityHelper.getActivityCfg()
	local actCfg = require("app.config.draw_active").get(DrawActivityConst.DRAW_ACTIVE_TYPE_LUCK)
	return actCfg
end

--不能让两个特殊奖励区域挨着
function TurntableActivityHelper.getSortTurntableInfo()
	local turntableInfo = G_UserData:getTurntableActivity():getTurnTableInfo()
	local showTurntableInfo = {}
	local hideTurntableInfo = {}
	for i,data in ipairs(turntableInfo) do
		if data.weight > 0 then
			table.insert(showTurntableInfo,data)
		else
			table.insert(hideTurntableInfo,data)
		end
	end

	local needSort = false
	local preSlotTypeBegin = 0
	local preSlotType = 0
	local specialNum = 0
	local normalNum = 0

	for i,data in ipairs(showTurntableInfo) do
		local cfg = G_UserData:getTurntableActivity():getTurntableSlotDataBySlotId(data.slot)
		if cfg.special == 1 then
			specialNum = specialNum + 1
		else
			normalNum = normalNum + 1
		end
		if i == 1 then
			preSlotTypeBegin = cfg.special
		elseif i == #showTurntableInfo then
			if cfg.special == 1 and (preSlotType == 1 or preSlotTypeBegin == 1) then
				needSort = true
			end
		else
			if cfg.special == 1 and preSlotType == 1 then
				needSort = true
			end
		end
		preSlotType = cfg.special
	end

	if needSort and specialNum <= normalNum then
		local sortTurntableInfo = {}
		local isSpecial = true
		while(specialNum > 0)
			do
				for i,data in ipairs(showTurntableInfo) do
					local cfg = G_UserData:getTurntableActivity():getTurntableSlotDataBySlotId(data.slot)
					if isSpecial and cfg.special == 1 then
						table.insert(sortTurntableInfo,data)
						table.remove(showTurntableInfo,i)
						specialNum = specialNum - 1
						isSpecial = false
						break
					elseif not isSpecial and cfg.special ~= 1 then
						table.insert(sortTurntableInfo,data)
						table.remove(showTurntableInfo,i)
						normalNum = normalNum - 1
						isSpecial = true
						break
					end
				end
			end

			for i,data in ipairs(showTurntableInfo) do
				table.insert(sortTurntableInfo,data)
			end
			for i,data in ipairs(hideTurntableInfo) do
				table.insert(sortTurntableInfo,data)
			end
			return sortTurntableInfo
		end
	return turntableInfo
end

function TurntableActivityHelper.getActivityEndStr()
	local endTime = G_UserData:getDrawActivity():getActivityEndTime(DrawActivityConst.DRAW_ACTIVE_TYPE_LUCK)
	local timeLeft = G_ServerTime:getLeftSeconds(endTime)
	local PetWishHelper = require("app.scene.view.petWish.PetWishHelper")
	local str = PetWishHelper.formatActivityLeftTime(timeLeft)
	return str,timeLeft > 0
end
	
function TurntableActivityHelper.isOpen()
	local openTime = G_UserData:getDrawActivity():getActivityOpenTime(DrawActivityConst.DRAW_ACTIVE_TYPE_LUCK)
	local time = G_ServerTime:getTime()
	return openTime <= time
end

function TurntableActivityHelper:getMaxPointerNum()
	local freeTime = G_UserData:getTurntableActivity():getFreeTimes()
	local actCfg = TurntableActivityHelper.getActivityCfg()
	local maxNum = tonumber(G_Parameter:get("pointer_num"))
	local totalItemNum = TurntableActivityHelper.getTotalItemNum()
	maxNum = math.min(maxNum,totalItemNum)
	if freeTime > 0 then
		local lastDrawTimes = G_UserData:getTurntableActivity():getLastDrawTimes()
		local replyTime = actCfg.reply_time
		local serverTime = G_ServerTime:getTime()
		if serverTime - replyTime >= lastDrawTimes then
			return 1
		end
	end

	local UserDataHelper = require("app.utils.UserDataHelper")
	local currNum = UserDataHelper.getNumByTypeAndValue(actCfg.type, actCfg.value)
	if currNum > 0 then
		return math.min(maxNum,currNum)
	end
	
	--local curMoney = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_DIANQUAN)
	--local moneyNum = math.floor(curMoney/actCfg.amount_money)
	--if moneyNum>0 then
	--	return math.min(moneyNum,maxNum)
	--end
	
	return 1
end

function TurntableActivityHelper.getPointerItemNum()
	local actCfg = TurntableActivityHelper.getActivityCfg()
	local currNum = UserDataHelper.getNumByTypeAndValue(actCfg.type, actCfg.value)
	return currNum
end

function TurntableActivityHelper.getPointerMoneyNum()
	local actCfg = TurntableActivityHelper.getActivityCfg()
	local curMoney = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_DIANQUAN)
	local moneyNum = math.floor(curMoney/actCfg.amount_money)
	return moneyNum
end

function TurntableActivityHelper.isPointerHasFreeNum()
	local freeTime = G_UserData:getTurntableActivity():getFreeTimes()
	if freeTime > 0 then
		local actCfg = TurntableActivityHelper.getActivityCfg()
		local lastDrawTimes = G_UserData:getTurntableActivity():getLastDrawTimes()
		local replyTime = actCfg.reply_time
		local serverTime = G_ServerTime:getTime()
		if serverTime - replyTime >= lastDrawTimes then
			return true
		end
	end
	return false
end

function TurntableActivityHelper.getFreeTimeCountDown()
	local freeTime = G_UserData:getTurntableActivity():getFreeTimes()
	local actCfg = TurntableActivityHelper.getActivityCfg()
	if freeTime > 0 then
		local lastDrawTimes = G_UserData:getTurntableActivity():getLastDrawTimes()
		local replyTime = actCfg.reply_time
		local serverTime = G_ServerTime:getTime()
		if serverTime - lastDrawTimes < replyTime then
			return replyTime - (serverTime - lastDrawTimes)
		end
	end
	return 0
end

function TurntableActivityHelper.getTurnClearTitle(num)
	for i = 1, 3 do
		local str = G_UserData:getTurntableActivity():getTurntableParameterContent("evaluate_time"..i)
		local strs = string.split(str, "|")
		local min = tonumber(strs[1])
		local max = tonumber(strs[2])
		if num <= max and num >= min then
			return G_TextParameter:get("TextParameter_turntable_evaluate_time"..i)
		end
	end
	return ""
end

function TurntableActivityHelper.getTotalWeight()
	local turntableInfo = G_UserData:getTurntableActivity():getTurnTableInfo()
	local totalWeight = 0
	for i,data in ipairs(turntableInfo) do
		totalWeight = totalWeight + data.weight
	end
	return totalWeight
end

function TurntableActivityHelper.getTotalItemNum()
	local turntableInfo = G_UserData:getTurntableActivity():getTurnTableInfo()
	local totalNum = 0
	for i,data in ipairs(turntableInfo) do
		totalNum = totalNum + data.weight
	end
	return totalNum
end

function TurntableActivityHelper.isTurntableClear()
	local turntableInfo = G_UserData:getTurntableActivity():getTurnTableInfo()
	local totalNum = 0
	local totalWeight = 0
	for i,data in ipairs(turntableInfo) do
		totalNum = totalNum + data.num
		totalWeight = totalWeight + data.weight
	end
	return totalNum == 0 or totalWeight == 0
end
	
function TurntableActivityHelper.isHasMainRed()
	if not TurntableActivityHelper.isOpen() then
		return false
	end
	
	if TurntableActivityHelper.isTurntableClear() then
		return false
	end
	local canReceive = TurntableActivityHelper.canReceiveProgressAward()
	return TurntableActivityHelper.isPointerHasFreeNum() or TurntableActivityHelper.getPointerItemNum() > 0 or canReceive
end
	
function TurntableActivityHelper.getTurntableSlotCanSelectItems(slot)
	local slotList = G_UserData:getTurntableActivity():getTurntableSlotList()
	local itemList = {}
	for k,v in ipairs(slotList) do
		if v.slot == slot then
			for i = 1, 8 do
				if v["value"..i] and v["value"..i] > 0 then
					table.insert(itemList,{value = v["value"..i],type = v["type"..i],size = v["size"..i]})	
				end
			end
			break
		end
	end
	return itemList
end
	
function TurntableActivityHelper.getCanSelectSkillBags()
	local list = {}
	local silkbagConfig = require("app.config.skill_bag")
	local len = silkbagConfig.length()
	local openServerDay = G_UserData:getBase():getOpenServerDayNum()
		
	local resetList = function (openDay)
		for i = 1, len do
			local cfg = silkbagConfig.indexOf(i)
			if cfg.color == 6 and cfg.show_day <= openDay and cfg.type ~= 2 then
				local data = {value = cfg.id,size = 1,type = TypeConvertHelper.TYPE_SILKBAG,cfg = cfg}
				table.insert(list,data)
			end
		end
	end
		
	resetList(openServerDay)
	
	if #list == 0 then
		resetList(openServerDay + 1)
	end

	-- PLAN FIX 26 (7H): Fallback jika Hari 1-7 belum ada SkillBag Merah ber-show_day <= openDay
	if #list == 0 then
		resetList(9999)
	end
		
	table.sort(list,function(d1,d2)
				return d1.cfg.show_day > d2.cfg.show_day
			end)
	return list
end
	
--可以选择的命格图册
function TurntableActivityHelper.getCanSelectSkillMerges()
	local list = {}
	local silkbagMergeConfig = require("app.config.skill_bag_merge")
	local len = silkbagMergeConfig.length()
	local openServerDay = G_UserData:getBase():getOpenServerDayNum()

	local resetList = function (openDay)
		for i = 1, len do
			local cfg = silkbagMergeConfig.indexOf(i)
			if cfg.show_day <= openDay and cfg.is_lucky_tower == 1 then
				local data = {value = cfg.material_value, size = 1, type = cfg.material_type, cfg = cfg}
				table.insert(list,data)
			end
		end
	end

	resetList(openServerDay)

	if #list == 0 then
		resetList(openServerDay + 1)
	end

	-- PLAN FIX 26 (7H): Fallback jika seluruh merge punya show_day lebih tinggi dari openDay saat ini
	if #list == 0 then
		resetList(9999)
	end

	table.sort(list,function(a, b)
			if a.cfg.show_day ~= b.cfg.show_day then
				return a.cfg.show_day > b.cfg.show_day
			else
				return a.cfg.id < b.cfg.id
			end
		end)
	return list
end
	
function TurntableActivityHelper.getRewardProbItemSkillBag()
	local silkbagConfig = require("app.config.skill_bag")
	local len = silkbagConfig.length()
	local openServerDay = G_UserData:getBase():getOpenServerDayNum() + 1
	local fallback = nil
	for i = 1, len do
		local cfg = silkbagConfig.indexOf(i)
		if cfg.color == 6 then
			if cfg.show_day <= openServerDay then
				local data = {value = cfg.id,size = 1,type = TypeConvertHelper.TYPE_SILKBAG,cfg = cfg}
				return data
			elseif not fallback then
				fallback = {value = cfg.id,size = 1,type = TypeConvertHelper.TYPE_SILKBAG,cfg = cfg}
			end
		end
	end
	return fallback
end
	
function TurntableActivityHelper.getDrawRewardStatus(cfg)
	local awardIdMap = G_UserData:getTurntableActivity():getAwardIdMap()
	if awardIdMap[cfg.id] == 1 then
		return TurntableActivityHelper.STATUS_DRAW_AWARD_RECEIVED
	end
	local times = G_UserData:getTurntableActivity():getDrawTimes()
	if times >= cfg.num then
		return TurntableActivityHelper.STATUS_DRAW_AWARD_CAN_RECEIVE
	else
		return TurntableActivityHelper.STATUS_DRAW_AWARD_PROGRESS
	end	
end	
	
function TurntableActivityHelper.getCurDrawRewardList()
	local list = {}
	for i = 1, turntable_progress_rewards.length() do
		local cfg = turntable_progress_rewards.indexOf(i)
		table.insert(list, cfg)
	end
	return list
end
	
function TurntableActivityHelper.getFirstNotReceivedAward()
	local list = TurntableActivityHelper.getCurDrawRewardList()
	for i = 1, #list do
		local cfg = list[i]
		local status = TurntableActivityHelper.getDrawRewardStatus(cfg)
		if status ~= TurntableActivityHelper.STATUS_DRAW_AWARD_RECEIVED then
			return cfg, status, i
		end
	end
	local status = TurntableActivityHelper.getDrawRewardStatus(list[1])
	return list[1], status, 1
end
	
function TurntableActivityHelper.canReceiveProgressAward()
	local list = TurntableActivityHelper.getCurDrawRewardList()
	for i = 1, #list do
		local cfg = list[i]
		local status = TurntableActivityHelper.getDrawRewardStatus(cfg)
		if status == TurntableActivityHelper.STATUS_DRAW_AWARD_CAN_RECEIVE then
			return true
		end
	end
	return false
end

function TurntableActivityHelper.getCurProgress()
	local MythicDrawConfigHelper = require("app.scene.view.mythicEquipDraw.MythicDrawConfigHelper")
	local maxCount = turntable_progress_rewards.length()
	local times = G_UserData:getTurntableActivity():getDrawTimes()
	local rewards = TurntableActivityHelper.getCurDrawRewardList()

	local cfg, status, index = TurntableActivityHelper.getFirstNotReceivedAward()
	local curDrawTimes = times
	if index + 1 <= #rewards then
		if index - 1 <= 0 then
			local award = rewards[1]
			local awardNext = rewards[2]
			local range = award.num
			local curProgress = curDrawTimes - 0
			return curProgress, range, rewards[index].num
		else
			local awardPre = rewards[index - 1]
			local range =  cfg.num - awardPre.num
			local curProgress = curDrawTimes - awardPre.num
			return curProgress, range, rewards[index].num
		end
	else
		local award = rewards[index]
		local awardNext = rewards[#rewards]
		local range = rewards[1].num - 0
		local curProgress = curDrawTimes - rewards[#rewards - 1].num
		return curProgress, range, rewards[index].num
	end
end

return TurntableActivityHelper