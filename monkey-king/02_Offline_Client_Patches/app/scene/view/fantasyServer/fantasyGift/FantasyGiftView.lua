--
-- Author: JerryHe
-- Date: 2024-03-11
-- Desc: 幻想服，幻想礼包（以启航礼包为基类）
--

local scheduler = require("cocos.framework.scheduler")
local FantasyHelper =require("app.scene.view.fantasyServer.FantasyHelper")

local FantasyGiftCell = require("app.scene.view.fantasyServer.fantasyGift.FantasyGiftCell")
local HotGiftView = require("app.scene.view.activity.hot_gift.HotGiftView")
local FantasyGiftView = class("FantasyGiftView",HotGiftView)

local LINE_NUM = 3 				-- 每行3个

function FantasyGiftView:ctor(parent,funcId,shopId)
	FantasyGiftView.super.ctor(self,parent,funcId,shopId)
end

function FantasyGiftView:onCreate()
	FantasyGiftView.super.onCreate(self)
	
	self._imgBg:loadTexture(Path.getMapListImage("fantasyServer/fuli_bg01.jpg"))
	self._imgBg2:loadTexture(Path.getMapListImage("fantasyServer/fuli_bg02.png"))
	self._imgCountDownFantasy:setVisible(true)
	self:_resetCoundDownLabel()
end

--function FantasyGiftView:onEnter()
	
--end

--function FantasyGiftView:onExit()
	
--end

function FantasyGiftView:onCleanup()
	FantasyGiftView.super.onCleanup(self)
	self:_removeTimeHandler()
end

function FantasyGiftView:_initData()
	self._curSelectedIndex = 0
	self._goods = FantasyHelper.getFantasyGiftDatas()

	self:_initAccumulatePayConfig()
	self:_initHeroAvatarList()
	
	self:_initCloseTime()
end

function FantasyGiftView:_initHeroAvatarList()
	self._heroIndex = 1
	local curServer = G_GameAgent:getLoginServer()
	local heroIds = FantasyHelper.getFantasyParameter(curServer:getFantasyserver() == 301 and "FS_GOLD_SHOP_RES" or "FS_SHOP_SHOW")
	local heroIdContent = string.split(heroIds,"|")
	self._intervalTime = G_Parameter:get("accumulate_pay_time") * 2
	self._totalDt = 0
	self._heroList = {}
	for i = 1, #heroIdContent do
		local temp = {id = tonumber(heroIdContent[i])}
		table.insert(self._heroList,temp)
	end
	
	self:_initTimeHandler()

	self._hero:updateUI(self._heroList[self._heroIndex].id)
end

function FantasyGiftView:_initCloseTime()
	local shopCfg = self._goods[1].shopCfg
	local closeDay = shopCfg.close_day
	local startDay = shopCfg.open_day
	local openTime = G_UserData:getBase():getServer_open_time()
	local seconds = G_ServerTime:secondsFromToday(openTime)
	local startTime = openTime - seconds + 14400 + (startDay - 1) * 86400
	local endTime = openTime - seconds + 14400 + (closeDay) * 86400 

	self._finalTime = endTime
	print("FantasyGiftView:_initCloseTime openTime "..openTime..", seconds "..seconds..", startTime "..startTime..", endTime "..endTime)
end

function FantasyGiftView:_removeTimeHandler()
	if self._timeHandler then
		scheduler.unscheduleGlobal(self._timeHandler)
		self._timeHandler = nil
	end
end

function FantasyGiftView:_initTimeHandler()
	self:_removeTimeHandler()
	self._timeHandler = scheduler.scheduleGlobal(handler(self,self._update),1)
end

function FantasyGiftView:_initTab()
	-- 子类重写，没有tab页签
	self._nodeTabRoot:setVisible(false)
end

function FantasyGiftView:_resetCoundDownLabel()
	local curTime = G_ServerTime:getTime()
	local leftTime = self._finalTime - curTime
	if leftTime > 0 then
		local str = G_ServerTime:formatLeftTimeDayHourMinSec(leftTime)
		self._textCountDownFantasy:setString(Lang.get("lang_fantasy_gift_count_down",{str = str}))
	else
		self._textCountDownFantasy:setString(Lang.get("lang_fantasy_gift_count_down2"))
	end
	
	local size = self._textCountDownFantasy:getContentSize()
	if size.width > 245 then
		self._imgCountDownFantasy:setContentSize(cc.size(269 + size.width - 245,23))
		self._textCountDownFantasy:setPositionX(self._imgCountDownFantasy:getContentSize().width * 0.5)
	end
end

function FantasyGiftView:_update(dt)
	self._totalDt = self._totalDt + dt
	if self._totalDt >= self._intervalTime then
		self._totalDt = 0
		local index = self._heroIndex + 1
		if index > #self._heroList then
			index = 1
		end
		self:_updatePage(index)
	end

	self:_resetCoundDownLabel()
end


function FantasyGiftView:_updateListView(noAction)
	print("FantasyGiftView:_updateListView")
	self:_resetData()
	if #self._goods <= 0 then
		return
	end
	
	local count = #self._goods[self._curSelectedIndex].goods
	local lineCount = math.ceil(count / LINE_NUM)
	
	self._listView:setTemplate(FantasyGiftCell)
	self._listView:setCallback(handler(self, self._onItemUpdate), handler(self, self._onItemSelected))
	self._listView:setCustomCallback(handler(self, self._onItemTouch))
	self._listView:resize(lineCount)

	if not noAction then
		self._listView:playEnterEffect(function()
			end)
	end

end

function FantasyGiftView:_onItemUpdate(item, index)
	print("FantasyGiftView:_onItemUpdate index "..index)
	local startIndex = index * LINE_NUM + 1
	local endIndex = startIndex + LINE_NUM - 1
	item:setVisible(true)
	local itemLine = {}
	local itemList = self._goods[self._curSelectedIndex].goods
	if #itemList > 0 then
		for i = startIndex, endIndex do
			local itemData = itemList[i]
			if itemData then
				table.insert(itemLine, itemData)
			end
		end
		item:updateUI(index,itemLine,LINE_NUM)
	end
end

function FantasyGiftView:_onEventCommonZeroNotice(event,hour)
	local TimeConst = require("app.const.TimeConst")
	if hour ~= TimeConst.RESET_TIME then
		return
	end
	
	self._goods = FantasyHelper.getFantasyGiftDatas()
	self:_initCloseTime()
	
	self:_updateListView(true)
end

-- 购买礼包回调
function FantasyGiftView:_onEventBuyHotGift(event,shopType,message)
	local awards = rawget(message, "awards")
	if awards then
		for i, v in ipairs(awards) do
			G_UserData:getItems():c2sUseItem(v.value, v.size, 0, 0)
		end
	end

	self:_resetAccumulatePayState()

	G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE,FunctionConst.FUNC_FANTASY_SERVER_SHOP)

	local goodId = rawget(message,"goods_id")
	G_SignalManager:dispatch(SignalConst.EVENT_REFRESH_HOT_GIFT_GOOD,goodId)

	self:_refreshView()
end

-- 支付回调
function FantasyGiftView:_onEventRechargeNotice(event,id,message)
	G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE,FunctionConst.FUNC_FANTASY_SERVER_SHOP)
	G_SignalManager:dispatch(SignalConst.EVENT_REFRESH_HOT_GIFT_GOOD)
end

-- PLAN FIX 8: segarkan tampilan Habis! saat menerima S2C_GetShopInfo
function FantasyGiftView:_onEventShopInfoNTF(event, shopId, goodInfo)
	G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, FunctionConst.FUNC_FANTASY_SERVER_SHOP)
	G_SignalManager:dispatch(SignalConst.EVENT_REFRESH_HOT_GIFT_GOOD)
end

-- 前往累充
function FantasyGiftView:_onClickAccumulatePay()
	local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	local ActivityConst = require("app.const.ActivityConst")
	WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_RECHARGE_REBATE)
end

-- 重写基类
function FantasyGiftView:_updateTabRedPoint()
	-- 这里不需要处理
end

function FantasyGiftView:_saveEnterState()
	-- 这里不需要处理
end

function FantasyGiftView:_initTabCountDown()
	-- 这里不需要处理
end

return FantasyGiftView