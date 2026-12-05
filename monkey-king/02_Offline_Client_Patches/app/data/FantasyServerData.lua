--
-- Desc: 幻想服数据类
--

local FunctionCheck = require("app.utils.logic.FunctionCheck")
local BaseData = require("app.data.BaseData")
local FantasySerData =  class("FantasySerData", BaseData)

local schema = {}
schema["endTime"] = {"number", 0}
schema["group"] = {"number",1}
schema["show_heros"] = {"table",{}}
schema["redHeroBag"] = {"table",{}}				-- 幻想服红将豪礼
schema["fake_money"] = {"number", 0}
schema["Rebate"] = {"table",{{},{},{},{},{},{}}} -- 幻想服返利活动数据 1:免费签到 2:免费返利签到 3:付费返利 4:充值记录 5:金将签到 6:金将累充
schema["return_gold_reward"] = {"number", 0} --重逢福利签到
schema["gold_open_day"] = {"number", 0} -- 金将自在服天数
schema["gold_sign_choose_id"] = {"number", 0} --金将服签到第七天已选神将奖励id
FantasySerData.schema = schema


function FantasySerData:ctor(properties)
	FantasySerData.super.ctor(self, properties)
	self:_initListener()
	self._signGetStatus = {}
	self._goldSignGetStatus = {}
	self._levelWelfare = {}
end

function FantasySerData:_initListener()
	G_NetworkManager:beginCache(self.__cname)
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyServerGet, handler(self, self._s2cFantasyServerGet))
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasySignRewardGet, handler(self, self._s2cFantasySignRewardGet))
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyGoldSignRewardGet, handler(self, self._s2cFantasyGoldSignRewardGet))
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyHeroBagSetHero, handler(self,self._s2cFantasyHeroBagSetHero))
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyHeroBagGet, handler(self,self._s2cFantasyHeroBagGet))
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyLevelRewardGet, handler(self,self._s2cFantasyLevelRewardGet))
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyMonthCardActivate, handler(self,self._s2cFantasyMonthCardActivate))
		G_NetworkManager:add(MessageIDConst.ID_S2C_GetH5ShareToken, handler(self,self._s2cFantasyGetH5ShareToken))
		-- 返利活动
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyRebateActive, handler(self, self._s2cFantasyRebateActive))
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyRebateTake, handler(self, self._s2cFantasyRebateTake))
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyNewSign, handler(self, self._s2cFantasyNewSign))
		--金将返利
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyGoldSign, handler(self, self._s2cFantasyGoldSign))
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyGoldRebate, handler(self, self._s2cFantasyGoldRebate))
		G_NetworkManager:add(MessageIDConst.ID_S2C_FantasyGoldSignChoose, handler(self, self._s2cFantasyGoldSignChoose))
	G_NetworkManager:endCache()
	
	G_SignalManager:beginCache(self.__cname)
		G_SignalManager:add(SignalConst.EVENT_USER_LEVELUP, handler(self, self._onEventUserLevelUpdate))
		G_SignalManager:add(SignalConst.EVENT_COMMON_ZERO_NOTICE, handler(self, self._onEventCommonZeroNotice))
	G_SignalManager:endCache()
end


function FantasySerData:clear()
	G_NetworkManager:removeCache(self.__cname)
	G_SignalManager:removeCache(self.__cname)
end

function FantasySerData:getCurrentDay()
	return G_UserData:getBase():getOpenServerDayNum()
end

function FantasySerData:canGetDayReward(day)
	local curDay =  G_UserData:getBase():getCreateServerDayNum()-- self:getCurrentDay()
	if curDay >= day and self:getDayStatus(day) == 0 then
		return true
	end
	return false
end

function FantasySerData:getDayStatus(day)
	local curServer = G_GameAgent:getLoginServer()
	--金将自在服
	if curServer:getFantasyserver() == 301 then
		return self._goldSignGetStatus[day] or 0
	else
		return self._signGetStatus[day] or 0
	end
end


function FantasySerData:getMonthCardActive()
	return self._isMonthCardActive or false
end

function FantasySerData:getLevelFelfare(level)
	
	return self._levelWelfare[level] or false
	
end

function FantasySerData:getNezhaEnd()
	return self._nezha_open
end

-- 红将豪礼，初始化设置神将和历史记录
function FantasySerData:_initRedHeroBag(hero_bag)
	hero_bag = hero_bag or {}
	local temp = {}
	for i, v in ipairs(hero_bag.record or {}) do
		temp[v.bag_id] = v.hero_base_id
	end
	local redHeroBag = {}
	redHeroBag.record = temp
	redHeroBag.set_hero = hero_bag.set_hero or 0
	self:setRedHeroBag(redHeroBag)
end

-- 获取商店数据
function FantasySerData:requestShopInfo()
	if self._shopInfoDone then
		return
	end
	
	if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_FANTASY_SERVER_SHOP) then
		-- func level不符合条件
		return
	end
	
	if not G_UserData:getBase():isFantasy_server() then
		-- 不是幻想服，不拉取幻想服的特惠商店
		return
	end
	
	local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
	local validIds = FantasyHelper.getValidFantasyShopIds()
	if #validIds <= 0 then
		return
	end
	
	for i, shopId in ipairs(validIds) do
		G_UserData:getShop():c2sGetShopInfo(shopId)
	end
	self._shopInfoDone = true
end

function FantasySerData:_s2cFantasyServerGet(id,message)
	local sign_stats = rawget(message, "sign_stats") or 0
	local sign_time = rawget(message, "sign_time")
	self._signGetStatus = bit.tobits(sign_stats)
	
	self._isMonthCardActive = rawget(message, "is_active_month_card") or false
	
	self._nezha_open = rawget(message, "nezha_open") or false
	
	local hero_bag = rawget(message,"hero_bag") 
	self:_initRedHeroBag(hero_bag)
	
	self:setEndTime(sign_time)
	
	-- 收到幻想服数据时，获取下幻想服的特惠商店
	self:requestShopInfo()
	
	
	
	local levelWelfare = rawget(message, "level_has_award") or {}
	for k, v in pairs(levelWelfare) do
		self._levelWelfare[v] = true
	end

	local rebate = self:getRebate()
	local records = rawget(message, "records")
	if records then
		for _, record in ipairs(records) do
			-- Key => 1:免费签到 2:免费返利签到 3:付费返利 4:充值记录 7:金将自在服七日签到
			for _, v in ipairs(record.Values) do
				if record.Key == 7 then
					self._goldSignGetStatus[v.Key] = v.Value
				elseif record.Key == 8 then
					self:setGold_sign_choose_id(v.Value)
				else
					rebate[record.Key][v.Key] = v.Value
				end
			end
		end
	end
	self:setFake_money(message.fake_money)
	
	self:setReturn_gold_reward(message.return_gold_reward or 0)
	self:setGold_open_day(message.gold_open_day or 0)
end

--领取
function FantasySerData:_s2cFantasySignRewardGet(id,message)
	
	if message.ret ~= 1 then
		return
	end
	local awards = rawget(message, "awards")
	local id = rawget(message, "id")
	local time = rawget(message, "time")

	self._signGetStatus[id] = 1
	self:setEndTime(time)
	G_SignalManager:dispatch(SignalConst.EVENT_FANTASY_DAY7SIGN_GET_REWARD_SUCCESS, awards,id)
end

--领取
function FantasySerData:_s2cFantasyGoldSignRewardGet(id,message)
	
	if message.ret ~= 1 then
		return
	end
	local awards = rawget(message, "awards")
	local id = rawget(message, "id")
	local time = rawget(message, "time")

	self._goldSignGetStatus[id] = 1
	self:setEndTime(time)
	G_SignalManager:dispatch(SignalConst.EVENT_FANTASY_DAY7SIGN_GET_REWARD_SUCCESS, awards,id)
end

function FantasySerData:c2sFantasySignRewardGet(id)
	G_NetworkManager:send(MessageIDConst.ID_C2S_FantasySignRewardGet, {id = id})
end

function FantasySerData:c2sFantasyGoldSignRewardGet(id)
	G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyGoldSignRewardGet, {id = id})
end


-- 幻想服，红将豪礼，设置红将
function FantasySerData:c2sFantasyHeroBagSetHero(heroId)
	G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyHeroBagSetHero, {hero_base_id = heroId})
end

function FantasySerData:_s2cFantasyHeroBagSetHero(id,message)
	if message.ret ~= 1 then
		return
	end
	
	local hero_bag = rawget(message,"hero_bag") or {}
	self:_initRedHeroBag(hero_bag)
	
	local redHeroBag = self:getRedHeroBag()

	G_SignalManager:dispatch(SignalConst.EVENT_RED_HERO_GIFT_SET_HERO, redHeroBag.set_hero)
end

-- 幻想服，红将豪礼，领奖
function FantasySerData:c2sFantasyHeroBagGet(giftId)
	G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyHeroBagGet, {bag_id = giftId})
end

function FantasySerData:_s2cFantasyHeroBagGet(id,message)
	if message.ret ~= 1 then
		return
	end
	
	local redHeroBag = self:getRedHeroBag()
	local bag_id = rawget(message,"bag_id") or 0
	
	local hero_bag = rawget(message,"hero_bag") or {}
	self:_initRedHeroBag(hero_bag)

	local awards = rawget(message,"awards") or {}

	G_SignalManager:dispatch(SignalConst.EVENT_RED_HERO_GIFT_FREE_REWARD,awards)
end

-- 等级变化
function FantasySerData:_onEventUserLevelUpdate()
	self:requestShopInfo()
end

-- 4点需要刷新商店
function FantasySerData:_onEventCommonZeroNotice(event, hour)
	local TimeConst = require("app.const.TimeConst")
	if hour ~= TimeConst.RESET_TIME then
		return
	end
	
	-- 4点了，刷新商店
	self._shopInfoDone = false
	self:requestShopInfo()
end

--幻想服月卡激活
function FantasySerData:c2sMonthCardActivate(cardId)

	G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyMonthCardActivate, {card_id = cardId})
end

function FantasySerData:_s2cFantasyMonthCardActivate(id,message)
	if message.ret ~= 1 then
		return
	end
	self._isMonthCardActive = true
	G_SignalManager:dispatch(SignalConst.EVENT_FANTASY_MONTHCARD_ACTIVE_SUCCESS)
	G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, "FANTASY_SERVER_FREECARD")
end



----幻想服-等级福利
function FantasySerData:c2sFantasyLevelRewardGet(level)

	G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyLevelRewardGet, {level = level})
end

function FantasySerData:_s2cFantasyLevelRewardGet(id,message)
	if message.ret ~= 1 then
		return
	end

	local level = rawget(message, "level") or 0
	self._levelWelfare[level] = true
	
	local awards = rawget(message, "awards") or {}
	G_SignalManager:dispatch(SignalConst.EVENT_FANTASY_LEVEL_WELFARE_SUCCESS,level,awards)
end


----幻想服-H5网页跳转
function FantasySerData:c2sFantasyGetH5ShareToken(ty)
    G_NetworkManager:send(MessageIDConst.ID_C2S_GetH5ShareToken, {ty = ty})
end

function FantasySerData:_s2cFantasyGetH5ShareToken(id,message)
    if message.ret ~= 1 then
        return
    end

    local token = rawget(message, "token") or ""
    local ty = rawget(message, "ty")
    
    local FantasyConst = require("app.const.FantasyConst")
    if ty == FantasyConst.H5_TYPE_1 then
        G_NativeAgent:openURL("http://zzxyfedp.yokaverse.com/#/old?token=" .. token)
    elseif ty == FantasyConst.H5_TYPE_2 then
        G_NativeAgent:openURL("http://zzxyfedp.yokaverse.com/#/new?token=" .. token)
    elseif ty == FantasyConst.H5_TYPE_4 then
        local h5_act_id = rawget(message, "h5_act_id")
        local url = string.format("https://zzxyrank.yokaverse.com/#/?token=%s&activity_id=%s",token,h5_act_id)
        G_NativeAgent:openURL(url)
    end
end

-- 激活返利权利
function FantasySerData:c2sFantasyRebateActive()
    G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyRebateActive, {})
end

function FantasySerData:_s2cFantasyRebateActive(id, message)
    if message.ret ~= 1 then
        return
    end
	G_SignalManager:dispatch(SignalConst.EVENT_FANTASY_REBATE_ACTIVE)
end

-- 领取返利奖励 mode 2免费,3付费 idx第几档
function FantasySerData:c2sFantasyRebateTake(mode, idx)
    G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyRebateTake, {mode = mode, idx = idx})
end

function FantasySerData:_s2cFantasyRebateTake(id, message)
    if message.ret ~= 1 then
        return
    end
	local awards = rawget(message, "awards") or {}
    if #awards > 0 then
        G_SignalManager:dispatch(SignalConst.EVENT_FANTASY_REBATE_TAKE, awards, message.mode, message.idx)
    end
end

function FantasySerData:c2sFantasyNewSign(idx)
    G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyNewSign, {mode = 1, idx = idx})
end

function FantasySerData:_s2cFantasyNewSign(id, message)
    if message.ret ~= 1 then
        return
    end
	local awards = rawget(message, "awards") or {}
    if #awards > 0 then
        G_SignalManager:dispatch(SignalConst.EVENT_FANTASY_NEW_SIGN, awards, message.idx)
    end
end

--金将返利 签到
function FantasySerData:c2sFantasyGoldSign(idx)
	G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyGoldSign, {idx = idx})
end

function FantasySerData:_s2cFantasyGoldSign(id, message)
	if message.ret ~= 1 then
		return
	end
	self:_s2cFantasyGoldSignProc(id, message)
end

function FantasySerData:_s2cFantasyGoldSignProc(id, message)
	local awards = rawget(message, "awards") or {}
	if #awards > 0 then
		G_SignalManager:dispatch(SignalConst.EVENT_FANTASY_GOLD_SIGN, awards, message.idx)
	end
end

--金将返利 返利
function FantasySerData:c2sFantasyGoldRebate(idx)
	G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyGoldRebate, {idx = idx})
end

function FantasySerData:_s2cFantasyGoldRebate(id, message)
	if message.ret ~= 1 then
		return
	end
	self:_s2cFantasyGoldRebateProc(id, message)
end

function FantasySerData:_s2cFantasyGoldRebateProc(id, message)
	local awards = rawget(message, "awards") or {}
	if #awards > 0 then
		G_SignalManager:dispatch(SignalConst.EVENT_FANTASY_GOLD_REBATE, awards, message.idx)
	end
end

--金将返利 返利
function FantasySerData:c2sFantasyGoldSignChoose(id, award_id)
	G_NetworkManager:send(MessageIDConst.ID_C2S_FantasyGoldSignChoose, {id = id, award_id = award_id})
end

function FantasySerData:_s2cFantasyGoldSignChoose(id, message)
	G_SignalManager:dispatch(SignalConst.EVENT_FANTASY_GOLD_SIGN_CHOOSE, rawget(message, "id") or 7)
end
return FantasySerData
