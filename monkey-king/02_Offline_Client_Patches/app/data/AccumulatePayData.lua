local BaseData = require("app.data.BaseData")
local AccumulatePayData = class("AccumulatePayData", BaseData)
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local AccumulatePayCfg = require("app.config.accumulate_pay")
local AccumulatePayHelper = require("app.utils.data.ArtifactSoulDataHelper")
local PayCfg = require("app.config.pay")
local FirstPayCfg = require("app.config.first_pay")
local FunctionCheck = require("app.utils.logic.FunctionCheck")
local ActivityConst = require("app.const.ActivityConst")
local FunctionConst	= require("app.const.FunctionConst")
local LangUtils = require("app.utils.LangUtils")

function AccumulatePayData:ctor()
    self._firstPayList = {}
    self:_initListener()
    self:_initData()
end

function AccumulatePayData:_initListener()
    G_NetworkManager:beginCache(self.__cname)
        G_NetworkManager:add(MessageIDConst.ID_S2C_GetUser, handler(self, self._s2cGetUser))
        G_NetworkManager:add(MessageIDConst.ID_S2C_ActRechargeAward, handler(self, self._s2cActRechargeAward))
        G_NetworkManager:add(MessageIDConst.ID_S2C_ActGetRechargeAward, handler(self, self._s2cActGetRechargeAward))
		G_NetworkManager:add(MessageIDConst.ID_S2C_GetFirstRechargeAward, handler(self, self._s2cGetFirstRechargeAward))
	
	
    G_NetworkManager:endCache()
    --普通事件
    G_SignalManager:beginCache(self.__cname)
         G_SignalManager:add(SignalConst.EVENT_FIRST_PAY_LOGIN_TIME_NTF, handler(self, self._setLoginTime))
        G_SignalManager:add(SignalConst.EVENT_USER_LEVELUP, handler(self, self._onLevelUp))
    G_SignalManager:endCache()
end

function AccumulatePayData:clear()
    G_NetworkManager:removeCache(self.__cname)
    G_SignalManager:removeCache(self.__cname)
    self._infoList = nil
	self._firstPayRecvList = nil
end

function AccumulatePayData:_initOpenTime()
	local paramContent
	if LangUtils.isChinese() then
		paramContent = G_Parameter:get("special_firstpay_time_cn")
	else
		paramContent = G_Parameter:get("special_firstpay_time")
	end
	local cfgTime = G_ServerTime:convertDateToTimeStr(paramContent)
	local openTime = G_UserData:getBase():getServer_open_time()
	self._showOpenTime = (openTime < cfgTime) and 1 or 2
end

function AccumulatePayData:_initData()

	self:_initAccumulatePayData()
	--self:_initFirstPayData()

end

-- 首冲数据（任意金额送道具）
function AccumulatePayData:_initFirstPayData()
	self._firstPayInfoList = {}
	self._firstPayRecordInfo = nil
	self._firstPayRecvList = nil
	self._charge_level = 0
	
	local len = FirstPayCfg.length()
	for idx = 1, len do
		local cfg = FirstPayCfg.indexOf(idx)
		if cfg.open_time == self._showOpenTime then
			local item = {}
			item.id = cfg.id
			item.money = cfg.charge
			item.rwds = {}
			for i = 1, 4 do
				local rwd = {}
				rwd.type = cfg["type_"..i]
				if not rwd.type then
					break
				end
				rwd.value = cfg["value_"..i]
				rwd.size = cfg["size_"..i]
				table.insert(item.rwds,rwd)
			end
			table.insert(self._firstPayInfoList,item)
		end
	end
end

-- 新首冲数据
function AccumulatePayData:_initNewFirstPayData(dataNum)
	if not self._showOpenTime then
		self:_initOpenTime()
	end
	self._firstPayList = {} 
	
	local len = FirstPayCfg.length()
	for idx = 1, len do
		local cfg = FirstPayCfg.indexOf(idx)
		if dataNum and dataNum == cfg.team and cfg.open_time == self._showOpenTime then
			self._firstPayList[cfg.id] = {cfg = cfg,state = 0}
		end
	end
	
end

-- 累充数据
function AccumulatePayData:_initAccumulatePayData()
	self._infoList = {}
	local count = AccumulatePayCfg.length()
	for i = 1, count do
		local item = {}
		local cfg = AccumulatePayCfg.indexOf(i)
		item.money = cfg.RMB
		item.rwds = {}
		item.id = cfg.level
		item.limitLv = cfg.show_lv
		for i = 1, 6 do
			local rwd = {}
			rwd.type = cfg["type_"..i]
			if rwd.type ~= 0 then
				rwd.value = cfg["value_"..i]
				rwd.size = cfg["size_"..i]
				table.insert(item.rwds, rwd)
			end
		end
		self._infoList[item.id] = item
	end
	self._totalMoney = 0
end

--距离下一个充值奖励还差多少
function AccumulatePayData:getNextAccumulatePayGap()
	local list = self:getAccumulatePayInfoArr()
	local gap = 0
	for k,v in ipairs(list) do
		if v.money > self._totalMoney then
			gap = gap > 0 and gap or v.money - self._totalMoney
			gap = math.min(gap,v.money - self._totalMoney)
		end
	end
	return gap
end
--1跟2分别代表不同的期数
function AccumulatePayData:getTeamNum()
	return self._team or 1
end
--[[
    数据get方法
]]
function AccumulatePayData:getAccumulatePayInfoArr()
    local arr = {}
    local lv = G_UserData:getBase():getLevel()
    for id, v in pairs(self._infoList) do
        if v.limitLv == 0 or self._infoList[v.limitLv].canRwd then
            table.insert(arr, v)
        end
    end
    local function compare(t1,t2)
        if t1.canRwd and not t1.isRecv and (not t2.canRwd or t2.isRecv) then
            return true
        elseif t2.canRwd and not t2.isRecv and (not t1.canRwd or t1.isRecv) then
            return false
        end
        if t1.isRecv and not t2.isRecv then
            return false
        elseif t2.isRecv and not t1.isRecv then
            return true
        end
        return t1.id < t2.id
    end
    -- table.sort(arr, compare)
    return arr
end

function AccumulatePayData:getTotalMoney()
    return self._totalMoney
end

function AccumulatePayData:setViewShow()
    self._lastState = true
    cc.UserDefault:getInstance():setBoolForKey("accumulateOpen_"..G_UserData:getBase():getId(),self._lastState)
    cc.UserDefault:getInstance():flush()
    self:_updateInfoList(self._totalMoney)
    G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE,FunctionConst.FUNC_ACT_WELFARE,{actId = ActivityConst.ACT_ID_ACCUMLATE_PAY_SIGN})
end

function AccumulatePayData:_onLevelUp(event)
    --若刚刚开启首充功能，则强制显示首充首次登录红点
     if not self._lastState and FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_FIRST_RECHARGE) then
         print("enter---------->")
        -- self:_setLoginTime(event,0)
		self._lastState = true
     end
    G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE,FunctionConst.FUNC_ACT_WELFARE,{actId = ActivityConst.ACT_ID_ACCUMLATE_PAY_SIGN})
end

 function AccumulatePayData:_setLoginTime(event,time)
	self.viewShow = not (time == 0)
	G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE)
	
	if time <= 0 then
		self._firstEnter = true
		cc.UserDefault:getInstance():setBoolForKey("firstEnterFirstPay"..G_UserData:getBase():getId(),true)
	else
		self._firstEnter = false
	end
 end

--other public
function AccumulatePayData:hasRedPoint()
	if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_RECHARGE_REBATE) then
		return false
	end
    if not self._lastState and FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_ACT_WELFARE) then
        self._isRed = true
    end

    return self._isRed
end

function AccumulatePayData:isExpired()
    return false
end

--网络
function AccumulatePayData:_s2cGetUser(id,message)
    -- if message.ret ~= 1 then
    --     return
    -- end
    local data = message.user
    local real = rawget(data,"recharge_total") or 0
    local fake = rawget(data,"recharge_fake_total") or 0
	self._totalMoney = fake
    self._lastState = cc.UserDefault:getInstance():getBoolForKey("accumulateOpen_"..G_UserData:getBase():getId())
	
    if not self._recvList  then --if not self._recvList or not self._firstPayRecvList then
        self:c2sActGetRechargeAward()
    else
        self:_updateInfoList(self._totalMoney)
		--self:_updateRecord(self._totalMoney)
    end
    G_SignalManager:dispatch(SignalConst.EVENT_FIRST_PAY_CHANGE_NTF)
	self._lastState = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_FIRST_RECHARGE)
end

function AccumulatePayData:c2sActGetRechargeAward()
    G_NetworkManager:send(MessageIDConst.ID_C2S_ActGetRechargeAward,{},true)
end


function AccumulatePayData:_s2cActGetRechargeAward(id,message)
    if message.ret ~= 1 then
        return
    end
    local accumu_record = rawget(message, "accumu_record")
    self:_updateRecvList(accumu_record)
	
	--local record = rawget(message, "record")
	--self:_updateFirstPayRecvList(record) 
end

--新首充数据
function AccumulatePayData:_s2cGetFirstRechargeAward(id,message)
	if message.ret ~= 1 then
		return
	end
	if not self._team then
		self._team = rawget(message, "team") or 1
		self:_initNewFirstPayData(self._team)
		
		self._isShowFirstPay = G_StorageManager:loadUser("firstPayGetAll")
		local createTime = G_UserData:getBase():getCreate_time()
		local nowTime = G_ServerTime:getTime()
		if createTime > 0 and createTime <= 1718791372  then
			self._isShowFirstPay = true
		end

	end
	
	local groups = rawget(message, "groups") or {}
	for k, v in pairs(groups) do
		if self._firstPayList[v.id] then
			if v.is_award then --已经领取
				self._firstPayList[v.id].state = 2
			elseif v.is_achieve then --已达成
				self._firstPayList[v.id].state = 1
			end
		end
	end
	
	self._charge_level  = 0
	local chargeNum = rawget(message, "charge_num") or 0
	local chargeData = self:getShowChargeData()
	local num = #chargeData
	for i = num, 1, -1 do
		local price = chargeData[i]
		if chargeNum >= price then
			self._charge_level = i
			break
		end
	end

	
	local day1 = rawget(message, "day") or 1
	self._day = day1
	
	G_SignalManager:dispatch(SignalConst.EVENT_FIRST_PAY_CHANGE_NTF)
end


-- 累充数据
function AccumulatePayData:_updateRecvList(record)
    local idx = 1
    self._recvList = {}
    while record and record[idx] do
        table.insert(self._recvList, clone(record[idx]))
        idx = idx + 1
    end
    self:_updateInfoList(self._totalMoney)
end

function AccumulatePayData:_updateInfoList(totalMoney)
    self._isRed = false
    for id, item in pairs(self._infoList) do
        item.canRwd = totalMoney >= item.money
        item.isRecv = false
        item.cur = totalMoney
        for i, data in ipairs(self._recvList) do
            local id =  data.Key
            if item.id == id then
                item.isRecv  = true
                break
            end
        end
        if not item.isRecv and item.canRwd and ( item.limitLv == 0 or self._infoList[item.limitLv].canRwd ) then
            self._isRed = true
        end
    end
    self:_onLevelUp(nil)
end

-- 领奖励，传入id是累充的；不传是首冲的
function AccumulatePayData:c2sActRechargeAward(id)
	G_NetworkManager:send(MessageIDConst.ID_C2S_ActRechargeAward, {["record"] = id,types = 1})
end
--仅仅用于首充
function AccumulatePayData:c2sActFirstPayAward(id)
	G_NetworkManager:send(MessageIDConst.ID_C2S_ActRechargeAward, {["record"] = id,types = 0})
end

function AccumulatePayData:_s2cActRechargeAward(id,message)
    if message.ret ~= 1 then
        return
    end
	
	if rawget(message,"types") == 1 then
		local rechargeList = rawget(message, "record") or {}
		self:_updateRecvList(rechargeList)
		local rwds = rawget(message, "rewrad")
		G_SignalManager:dispatch(SignalConst.EVENT_ACCUMULATE_PAY_RWD_NTF,rwds)
		G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE,FunctionConst.FUNC_ACT_WELFARE,{actId = ActivityConst.ACT_ID_ACCUMLATE_PAY_SIGN})
	elseif rawget(message,"types") == 0 then
		local rechargeList = rawget(message, "record") or {}
		--self:_updateFirstPayRecvList(rechargeList)
		local rwds = rawget(message, "rewrad")
		G_SignalManager:dispatch(SignalConst.EVENT_FIRST_PAY_RWD_NTF,rwds,"firstPay")
		G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE)
		G_SignalManager:dispatch(SignalConst.EVENT_ACTIVITY_LIMIT_REFRESH)
	end
    
end

--首冲相关接口，原ActivityFirstPay.lua中
function AccumulatePayData:hasFirstPayRedPoint(params)

	if self._firstEnter then
		return true
	end
	
	for k, v in pairs(self._firstPayList or {}) do
		if v.state == 1 then
			return true
		end
	end
	return false
end

function AccumulatePayData:setHasFirstPayEnter()
	self._firstEnter = false
	cc.UserDefault:getInstance():setBoolForKey("firstEnterFirstPay"..G_UserData:getBase():getId(),self._firstEnter)
	cc.UserDefault:getInstance():flush()
	G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE)
end

function AccumulatePayData:setViewShowOver()
	self.viewShow = true
	G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE)
end


function AccumulatePayData:needShowFirstPayAct()
	
	local show = false
	for k, v in pairs(self._firstPayList or {}) do
		if v.state ~= 2 then
			show = true
			break
		end
	end
	if not show and self._isShowFirstPay  then
		return false
	end

	if not show then
		G_StorageManager:saveWithUser("firstPayGetAll", true)
	end
	
	return true
end

function AccumulatePayData:getCurRecordInfo()
	return self._firstPayRecordInfo
end

function AccumulatePayData:getPayRwd(record)
	record = record or self._firstPayRecordInfo.id
	local rwds = nil
	for i, v in ipairs(self._firstPayInfoList) do
		if v.id == record then
			rwds = v.rwds
			break
		end
	end
	if not rwds then--说明全部领取完毕
		rwds = self._firstPayInfoList[#self._firstPayInfoList].rwds
	end
	return rwds
end

-- 首冲数据
function AccumulatePayData:_updateFirstPayRecvList(record)
	local idx = 1
	self._firstPayRecvList = {}
	while record and record[idx] do
		table.insert(self._firstPayRecvList, clone(record[idx]))
		idx = idx + 1
	end
	self:_updateRecord(self._totalMoney)
end

function AccumulatePayData:_updateRecord(totalMoney)
	self._firstPayRecordInfo = {id = 1, canRwd = false}
	for i, item in ipairs(self._firstPayInfoList) do
		local isRecv = false

		for i, data in ipairs(self._firstPayRecvList) do
			local id =  data.Key
			if item.id == id then
				isRecv  = true
				break
			end
		end
		if not isRecv then
			self._firstPayRecordInfo.id = item.id
			self._firstPayRecordInfo.canRwd = item.money<= totalMoney
			G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE)
			return
		end
	end
	--说明已经全部领取完成
	self._firstPayRecordInfo = {id = 0,canRwd = false}
	G_SignalManager:dispatch(SignalConst.EVENT_ACTIVITY_LIMIT_REFRESH)
end

function AccumulatePayData:getFirstPayList()
	return self._firstPayList
end

function AccumulatePayData:getChargeLv()
	return self._charge_level
end

function AccumulatePayData:getDay()
	return self._day
end

function AccumulatePayData:getShowChargeData()
	local charge = {}
	local data = {}
	for _, v in pairs(self._firstPayList or {}) do
		if v.cfg.day == 1 then
			table.insert(data, v.cfg)
		end
	end
	table.sort(data, function(a, b)
		return a.charge < b.charge
	end)
	for _, v in ipairs(data) do
		table.insert(charge, v.charge)
	end
	return charge
end

return AccumulatePayData
