--成就数据
local BaseData = import(".BaseData")
local AchievementData = class("AchievementData",BaseData)

local AchievementInfo = require("app.config.achievement")
local FunctionLevelInfo = require("app.config.function_level")

local LangUtils = require("app.utils.LangUtils")

local AchievementTab  = require("app.config.achievement_tab")
local FunctionCheck = require("app.utils.logic.FunctionCheck")
local ACHI_SERVER_PREV = "achi_server_"
local ACHI_CONFIG_PREV = "achi_config_"
local ACHI_TYPE_PREV = "achi_type_"

local ARENA_TYPE = 60402

local POWER_TYPE = 100102

AchievementData.DAILY   = 1 --日常
AchievementData.GROW_UP = 2 --成长
AchievementData.GUILD   = 3 --工会
AchievementData.ACIVITY = 4 --活动
AchievementData.COLLECT = 5 --收集
AchievementData.SIGN    = 6 --历程
AchievementData.SECRET  = 7 --秘闻
AchievementData.MAX_TAB = 6 
function AchievementData:c2sGetAchievementInfo()
 
    G_NetworkManager:send(MessageIDConst.ID_C2S_GetAchievementInfo, {})
end

function AchievementData:c2sGetAchievementReward(achId)
    --判断是否过期
    if self:isExpired() == true then
        self:c2sGetAchievementInfo()
        return
    end

	if achId then
		self._sendId = achId
		local message = {
			id = achId
		}
		G_NetworkManager:send(MessageIDConst.ID_C2S_GetAchievementReward, message)
	end
end

function AchievementData:ctor()
    AchievementData.super.ctor(self)
    self:_initData()
    G_NetworkManager:beginCache(self.__cname)
        G_NetworkManager:add(MessageIDConst.ID_S2C_GetAchievementInfo, handler(self, self._s2cGetAchievementInfo))
        G_NetworkManager:add(MessageIDConst.ID_S2C_UpdateAchievementInfo, handler(self, self._s2cUpdateAchievementInfo))
        G_NetworkManager:add(MessageIDConst.ID_S2C_GetAchievementReward, handler(self, self._s2cGetAchievementReward))
    G_NetworkManager:endCache()
end


-- 清除
function AchievementData:clear()
    G_NetworkManager:removeCache(self.__cname)
end

-- 重置
function AchievementData:reset()

end

--初始化数据
function AchievementData:_initData()
    self._achiServerData = {}         --成就服务器数据缓存
    self._achiListData = {} 
    self._achiCfgData = {}
    self._achiTotalData = {}         --成就汇总数据
    self._achiCfgTotalData ={}
	self._rewardIds = {}			--领取过列表
    self._dataIsDirty = false         --是否是脏数据
    self._dataTotalDirty = false
	
	self:_initAchievementInfo()
end

-- 初始化成就配表，现在的逻辑是每个tab都会重新遍历一次
function AchievementData:_initAchievementInfo()
	self._achievementInfo = {}
	for loopi = 1, AchievementInfo.length() do
		local record = AchievementInfo.indexOf(loopi)
		self._achievementInfo[record.tab] = self._achievementInfo[record.tab] or {}
		table.insert(self._achievementInfo[record.tab],record)
	end
end


function AchievementData:_s2cUpdateAchievementInfo(id, message)

	if self._sendId then
		self._rewardIds[self._sendId] = self._sendId
		self._sendId = nil
	end
	self:_updateAchievementData(message)
    self:_setDataIsDirty(true)
	G_SignalManager:dispatch(SignalConst.EVENT_GET_ACHIEVEMENT_UPDATE, message)
	G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, FunctionConst.FUNC_ACHIEVEMENT)
end


function AchievementData:_s2cGetAchievementReward(id, message)


    self:_setDataIsDirty(true)
    if message.ret == MessageErrorConst.RET_OK then
        G_SignalManager:dispatch(SignalConst.EVENT_GET_ACHIEVEMENT_AWARD, message)
        G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, FunctionConst.FUNC_ACHIEVEMENT)
    else
        -- PLAN FIX 14: Bersihkan _sendId & tetap kirim sinyal agar AchievementView membuka _lockListView
        self._sendId = nil
        G_SignalManager:dispatch(SignalConst.EVENT_GET_ACHIEVEMENT_AWARD, message)
    end
	
end


function AchievementData:_s2cGetAchievementInfo(id, message)
	if message.ret ~= 1 then
		return
	end

    self:resetTime()
	self:_setAchievementData(message)
    
    self:_setDataIsDirty(true)
	G_SignalManager:dispatch(SignalConst.EVENT_GET_ACHIEVEMENT_INFO, message)
	G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, FunctionConst.FUNC_ACHIEVEMENT)
end

--缓存服务器端成就数据
--data为服务器端数据
function AchievementData:_setAchievementData(datas)

    if type(datas)~="table" then 
        return 
    end
    self:_initData()
    local achs = datas.achs or {}

	if rawget(datas, "reward_ids") then

		for k, v in pairs(datas.reward_ids) do
			self._rewardIds[v] = v
		end
	end
	
    for i=1,#achs do
        self:_setOneAchievementData(achs[i])
    end
    
end

function AchievementData:_getConfigData(type,value)
    
    local function condition(info)
        if info.type == type and info.value == value then
            return info
        end
    end

    local values = {}
    for i=1, AchievementInfo.length() do
        local info = AchievementInfo.indexOf(i)
        if condition(info) then
            values[#values+1] = info
        end
    end

    return values

end
--缓存一条服务器数据
function AchievementData:_setOneAchievementData( data )
    -- body
    if type(data)~="table" then 
        return 
    end
    
    local achi = {}

    achi.type = data.type   --服务器中的成就类型
    achi.value = data.value

  --  if rawget(data, "reward_ids") then
  --      achi.reward_ids = data.reward_ids
  --  else
   --     achi.reward_ids = {}
  --  end

    self._achiServerData[ACHI_SERVER_PREV..data.type] = achi
end


--只更新成就服务器数据 
function AchievementData:_updateAchievementData(datas)

    if type(datas)~="table" then 
        return 
    end

    local achs = datas.achs or {}

    --更新缓存成就数据
    for i=1, #achs do
        local achiData = achs[i]
        self:_setOneAchievementData(achiData)

        local achiType = achiData.type
        
        --更新服务器数据进度
        for j=1, AchievementData.MAX_TAB do
            if self._achiListData[j] and self._achiListData[j][ACHI_TYPE_PREV..achiType] then
                local hasGetReward = self:_hasGetAward(achiType,self._achiListData[j][ACHI_TYPE_PREV..achiType].cfgData.id)
                local achiValue =  achiData.value
      
                self._achiListData[j][ACHI_TYPE_PREV..achiType].serverData.now_value = achiValue
                self._achiListData[j][ACHI_TYPE_PREV..achiType].serverData.getAward = hasGetReward
            end
        end 
    end
    achs = nil
end



--是否需要更新成就列表 可能需要修改
--function AchievementData:_setDataIsDirty(showArea, isDirty )
function AchievementData:_setDataIsDirty(isDirty )
    -- body
    self._dataIsDirty = isDirty or false
    self._dataTotalDirty = isDirty or false
end


--获得总览数据
function AchievementData:getAchievementTotalData(needUpdate)
    --需要重置下
    if self._dataTotalDirty or #self._achiTotalData == 0 then
        self._achiTotalData = self:_getAchievementTotalData()
        self._dataTotalDirty = false
    end

    local list = {}
    for k, v in pairs(self._achiTotalData) do
        table.insert(list,v)
    end

    table.sort(list, function(item1,item2) 
        return item1.cfgData.tab < item2.cfgData.tab
    end )

    return list
end


--获取成就列表需要显示的数据
function AchievementData:getAchievementListData( tabIndex, needSort)
    if tabIndex == 3 then
        tabIndex = 5
    elseif tabIndex == 5 then
        tabIndex = 3
    end

    if needSort == nil then
        needSort = true
    end
    --需要重置下
    if self._dataIsDirty or self._achiListData[tabIndex] == nil then
        self._achiListData[tabIndex] = self:_getAchievementData(tabIndex)
        self._dataIsDirty = false
    end

    local list = {}

    for k, v in pairs(self._achiListData[tabIndex]) do
        table.insert(list,v)
    end
    if needSort == true then
        self:_sortAchievements(list)
    end
    return list
end




--是否有奖励可以领取 用于显示小红点
function AchievementData:getNewAward()
    for i = AchievementData.DAILY, AchievementData.MAX_TAB do
        if self:hasAnyAwardCanGet(i) then
            return true
        end
    end
  
    return false
end

function AchievementData:hasTotalAward()
    local achiList = self:getAchievementTotalData()
    local canGetAwardNum = 0
    for k, v in pairs(achiList) do
        local nowValue = tonumber(v.serverData["now_value"])
        local maxValue = tonumber(v.serverData["max_value"])
        --达成条件并未领奖
        if not v.serverData.getAward and nowValue >= maxValue then
            return true
        end
    end
    return false
end


--根据是否有奖励可以领取
function AchievementData:hasAnyAwardCanGet(tabIndex)
    if tabIndex == 6 then
        --历程
        if G_UserData:getActivityDailySignin():hasSignAchieveAward() then
            return true
        else
            return false
        end
    end
    local canGetAwardNum = 0

    local achiList = self:getAchievementListData(tabIndex, false)
    if not achiList then return canGetAwardNum end
   

    for k, v in pairs(achiList) do

        local nowValue = tonumber(v.serverData["now_value"])
        local maxValue = tonumber(v.serverData["max_value"])
        local isReceive = v.serverData.getAward
        local canGetAward = nowValue >= maxValue and not isReceive
        if v.serverData.type == ARENA_TYPE and nowValue > 0 then
            canGetAward = nowValue <= maxValue and not isReceive
        end
        --达成条件并未领奖
        if canGetAward == true then
            return canGetAward
        end
    end

    return false

end

--获得成就当前进度和需要达成的目标
function AchievementData:_getAchievementProgress(achieveInfo)

    assert(type(achieveInfo) == "table", "_getAchievementProgress achieveInfo error")

    local nowValue = 0     --当前value
    local maxValue = 0     --需要达到的value

    maxValue = achieveInfo.require_value

    local achiData = self._achiServerData[ACHI_SERVER_PREV..achieveInfo.require_type]
    if achiData then
         nowValue = achiData.value
    end
   
    return  nowValue,  maxValue
end

function AchievementData:clearAchieveCfg()
    self._achiCfgData = {}
    self._achiListData = {} 
end

--根据限制等级遍历AchievementInfo表 缓存起来 提高性能
function AchievementData:_getAchievementConfigData(tabIndex)
    tabIndex = tabIndex or 1
    if type(self._achiCfgData[tabIndex]) == "table" and table.nums(self._achiCfgData[tabIndex]) > 0 then
        return self._achiCfgData[tabIndex]
    end

    self._achiCfgData[tabIndex] = {}
	
	local userLevel = G_UserData:getBase():getLevel()

    local function procCfgData(tabIndex, record)
        --if tabIndex == AchievementData.DAILY then 
        --获取对应模块并满足等级条件的成就记录
        local funcInfo = FunctionLevelInfo.get(record.level)
        if funcInfo and funcInfo.level <= userLevel then
            self._achiCfgData[tabIndex][ACHI_CONFIG_PREV..record.id] = record
        end
        

        --else
        --    if tabIndex <= AchievementData.MAX_TAB then
         --       self._achiCfgData[tabIndex][ACHI_CONFIG_PREV..record.id] = record
         --   end
        --end
    end

    --for loopi = 1, AchievementInfo.length() do 
        --local record = AchievementInfo.indexOf(loopi)
        --if record.tab == tabIndex then
            --procCfgData(tabIndex, record)
        --end
    --end
	for i, record in ipairs(self._achievementInfo[tabIndex] or {}) do
		procCfgData(tabIndex, record)
	end

    return self._achiCfgData[tabIndex]
end



--根据成就类型获得成就奖励汇总
function AchievementData:_getAchievementTabCfg()
    local function procCfgData(record)
        self._achiCfgTotalData[ACHI_CONFIG_PREV..record.id] = record
    end

    local AchievementTab = require("app.config.achievement_tab")
    for loopi = 1, AchievementTab.length() do 
        local record = AchievementTab.indexOf(loopi)
        procCfgData(record)
    end
    return self._achiCfgTotalData
end

function AchievementData:getInfoMax(requireType)
    local maxValue = 0
    local AchievementTab = require("app.config.achievement_tab")
    for loopi = 1, AchievementTab.length() do 
        local record = AchievementTab.indexOf(loopi)
        if record.require_type == requireType then
            maxValue = math.max(record.require_value,maxValue)
        end
    end
    return maxValue
end
--根据模块ID获取成就奖励列表  
function AchievementData:_getAchievementTotalData()
    local AchievementTab = require("app.config.achievement_tab")
    --是否是该类型中最后一个
    local function isLastOneInThisType(aType, id )
        local achievement = AchievementTab.get(id+1)
        --与配表id编号有关 
        if not achievement then
            return true
        else
            if achievement then
                return achievement.require_type ~= aType 
            end
        end

        return false
    end

    --读取配表数据
    local configDatas = self:_getAchievementTabCfg()
    local achiList = {}  --需要返回的成就列表

    for k, cfgData in pairs (configDatas) do

        local info = cfgData
        local needShow = false      --是否需要加入到成就列表 
        local curGetAward = false   --当前成就是否领过奖
        --某类型第一个
        if info.pre_id == 0 then
            curGetAward = self:_hasGetAward(info.require_type,info.id)
            --没有领过或者是最后一个
            if not curGetAward or isLastOneInThisType(info.require_type,info.id) then
                needShow = true
            end
        else
            --检查前置id 是否领奖
            local preAchievement = AchievementTab.get(info.pre_id)
            --前置成就是否领奖
            local preGetAward = self:_hasGetAward(preAchievement.require_type,info.pre_id)
            --当前成就是否领奖 
            curGetAward = self:_hasGetAward(info.require_type,info.id)
            --前置领过奖 并且（当前没领或者已是最后一个成就）
            if preGetAward and (not curGetAward or isLastOneInThisType(info.require_type,info.id)) then
                needShow = true
            end
        end

        if needShow then

            local nowValue, maxValue = self:_getAchievementProgress(info)

            achiList[ACHI_TYPE_PREV..info.require_type] = {
                cfgData = info,
                serverData = {
                    max_value = maxValue,
                    now_value = nowValue, 
                    getAward = curGetAward ,   --是否已领取
                    type = info.require_type,
                    total_value = self:getInfoMax(info.require_type)
                }}
        end
    end


    
    return achiList
end
--根据模块ID获取成就奖励列表  
function AchievementData:_getAchievementData(tabIndex)

    --是否是该类型中最后一个
    local function isLastOneInThisType(aType, id )
        local achievement = AchievementInfo.get(id+1)
        --与配表id编号有关 
        if not achievement then
            return true
        else
            if achievement then
                return achievement.require_type ~= aType 
            end
        end

        return false
    end

    --读取配表数据
    local configDatas = self:_getAchievementConfigData(tabIndex)

    local achiList = {}  --需要返回的成就列表
	
	local openTime = G_UserData:getBase():getFot()
	local isChinese = LangUtils.isChinese()
    for k, cfgData in pairs (configDatas) do
        if cfgData.front_end ~= 0 then
			local showData = true
			local disappearTime = nil
			if isChinese then
				disappearTime = cfgData.disappear_cn
			else
				disappearTime = cfgData.disappear
			end
			if disappearTime ~= "" then
				local cfgTime = G_ServerTime:convertDateToTimeStr(disappearTime)
				if openTime >= cfgTime then
					showData = false
				end		
			end
			
			if showData then
				local info = cfgData
				local needShow = false      --是否需要加入到成就列表
				local curGetAward = false   --当前成就是否领过奖
				--某类型第一个
				if info.pre_id == 0 then
					curGetAward = self:_hasGetAward(info.require_type,info.id)
					--没有领过或者是最后一个
					if not curGetAward or isLastOneInThisType(info.require_type,info.id) then
						needShow = true
					end

				else
					--检查前置id 是否领奖
					local perAchievement = AchievementInfo.get(info.pre_id)
					--前置成就是否领奖
					local preGetAward = self:_hasGetAward(perAchievement.require_type,info.pre_id)
					--当前成就是否领奖
					curGetAward = self:_hasGetAward(info.require_type,info.id)
					--前置领过奖 并且（当前没领或者已是最后一个成就）
					if preGetAward and (not curGetAward or isLastOneInThisType(info.require_type,info.id)) then
						needShow = true
					end
				end

				if needShow then

					local nowValue, maxValue = self:_getAchievementProgress(info)

					--名字拼接
					local achieveName = info["content"]
					local textDesc = achieveName
					if string.find( achieveName, "d") then
						if info["require_type"] == POWER_TYPE then
							textDesc = string.format(achieveName, info["require_value"] / 10000)
						else
							textDesc = string.format(achieveName, info["require_value"])
						end
					end
					--local textDesc = string.format(achieveName, info["require_value"])
					local titleName = info.theme
					if info.number ~= "" then
						titleName = titleName.."."..info.number
					end

					if info.id >= 1505001 and info.id <= 1505010 then
						print(1)
					end

					achiList[ACHI_TYPE_PREV..info.require_type] = {
						cfgData = info,
						desc = textDesc,
						titleName = titleName,
						serverData = {
							max_value = maxValue,
							now_value = nowValue,
							getAward = curGetAward ,   --是否已领取
							type = info.require_type
						}}
				end
			end
        end
    end

    return achiList

end

--检查Id是否领过奖
function AchievementData:_hasGetAward(aType,id)
	
	local award = self._rewardIds[id] or nil
	if award then
		return true
	end
	return false

	--[[local achiData = self._achiServerData[ACHI_SERVER_PREV..aType]

    if achiData and rawget(achiData,"reward_ids") then
        for i = 1 , #(achiData.reward_ids) do
            if achiData.reward_ids[i] == id then
                return true
            end
        end
    end
    return false]]
end


--成就排序
function AchievementData:_sortAchievements(achiList)

	if type(achiList) ~= "table" then
		return
	end

	table.sort(achiList,function (a,b)

        local canGetAward_a = nil
        local canGetAward_b = nil
        if a.cfgData.calculation == 1 then
            canGetAward_a = a.serverData.now_value >= a.serverData.max_value and not a.serverData.getAward
        else
            canGetAward_a = a.serverData.max_value >= a.serverData.now_value and not a.serverData.getAward
        end

        if b.cfgData.calculation == 1 then
            canGetAward_b = b.serverData.now_value >= b.serverData.max_value and not b.serverData.getAward
        else
            canGetAward_b = b.serverData.max_value >= b.serverData.now_value and not b.serverData.getAward
        end

        if a.serverData.getAward ~= b.serverData.getAward then
            return not a.serverData.getAward
        elseif canGetAward_a ~= canGetAward_b then
            return canGetAward_a
        elseif a.cfgData.order ~= b.cfgData.order then
            return a.cfgData.order < b.cfgData.order
        else
            return a.cfgData.id < b.cfgData.id
        end

    end)

end



--商店购买成就条件是否达成
function AchievementData:isShopRequiredReach( requireId )
    -- body
    local bool = false
    local currValue,requireValue = 0,0
    if not requireId or requireId == 0 then return true,currValue,requireValue end 

    --print("rrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrrequire id =".. requireId)

    --local requireData = self:_getRequirementDataById(requireId)

    local requrieInfo = RequirementInfo.get(requireId)
    assert(requrieInfo, "requirement_info can't find requireId =" .. requireId)

    local achiData = self._achiServerData[ACHI_SERVER_PREV..requrieInfo.type]
    --dump(achiData)

    local serverValue = 0
    if achiData then
        --是否离散 0-聚合 1-离散  
        if requrieInfo.is_discrete == 0 then
            serverValue = achiData.values[1]
            -- 计算类型 0-"=填写值满足要求" 1-"≥填写值满足要求" 2-"≤填写值满足要求"  
            if requrieInfo.count_type == 0 then
                bool = serverValue == requrieInfo.value
            elseif requrieInfo.count_type == 1 then
                bool = serverValue >= requrieInfo.value
            else
                bool = serverValue <= requrieInfo.value
            end
        else
            serverValue = achiData.values
            for i=1,#serverValue do
                local subServerValue = serverValue[i]
                if subServerValue == requrieInfo.value then
                    bool = true
                    break
                end
            end
        end
    end

    currValue = serverValue
    requireValue = requrieInfo.value

    return bool,currValue,requireValue

end

return AchievementData