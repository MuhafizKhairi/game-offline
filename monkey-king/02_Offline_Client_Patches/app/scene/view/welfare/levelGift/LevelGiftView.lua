--
-- Author: JerryHe
-- Date: 2024-05-28
-- Desc: 等级福利
--

local scheduler = require("cocos.framework.scheduler")

local UIHelper = require("yoka.utils.UIHelper")

local LevelGiftCell = require("app.scene.view.welfare.levelGift.LevelGiftCell")
local LevelGiftHelper = require("app.scene.view.welfare.levelGift.LevelGiftHelper")

local ActivitySubView = require("app.scene.view.activity.ActivitySubView")
local LevelGiftView = class("LevelGiftView",ActivitySubView)

function LevelGiftView:ctor(actView,id)
	self._actView = actView
	self._funcId = id
	local resource = {
		file = Path.getCSB("LevelGiftView","welfare/levelGift"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {

		}
	}

	LevelGiftView.super.ctor(self,resource,false)
end

function LevelGiftView:onCreate()
	self._textTips:setString(Lang.get("lang_level_gift_label_1"))
	UIHelper.adaptLabelContent3(self._textTips,700,18)
	self._nodeHero:updateUI(4506)
	if self._nodeHero.setTouchEnabled then
		self._nodeHero:setTouchEnabled(false)
	end
	
	if CC_DESIGN_RESOLUTION.width == 1136 then
		self._nodeRightContent:setPositionX(-30)
	end
	
	LevelGiftHelper.isEnter = true
end

function LevelGiftView:onEnter()
	if G_NetworkManager and MessageIDConst and MessageIDConst.ID_C2S_GetActLevelWelfareInfo then
		G_NetworkManager:send(MessageIDConst.ID_C2S_GetActLevelWelfareInfo, {})
	end
	self:_initListView()
	self:_initListener()
	self:_initTimeHandler()
end

function LevelGiftView:enterModule()
	if G_NetworkManager and MessageIDConst and MessageIDConst.ID_C2S_GetActLevelWelfareInfo then
		G_NetworkManager:send(MessageIDConst.ID_C2S_GetActLevelWelfareInfo, {})
	end
	self:_initListView(true)
end

function LevelGiftView:onExit()
	self:_removeListener()
	self:_removeTimeHandler()
end

function LevelGiftView:_initListView(setLastPos)
	local lastPosY = self._listView:getInnerContainer():getPositionY()
	self._listView:removeAllChildren()
	self._listView:setScrollBarEnabled(false)
	
	self._cellList = {}
	
	self._dataList = LevelGiftHelper.getLevelGiftData()
	if #self._dataList <= 0 then
		self._emptyImageBg:setVisible(true)
		self._textEmpty:setString(Lang.get("lang_hot_gift_txt_1"))
		return
	end
	self._emptyImageBg:setVisible(false)
	
	local height = 0
	for i, data in ipairs(self._dataList) do
		local item = ccui.Layout:create()
		
		local cell = LevelGiftCell.new(data)
		local size = cell:getContentSize()
		item:setContentSize(size)
		item:addChild(cell)
		
		height = height + size.height
		
		self._listView:addChild(item)
		
		table.insert(self._cellList,cell)
	end
	
	self._listView:setInnerContainerSize(cc.size(self._listView:getContentSize().width,height))
end

function LevelGiftView:_initListener()
	G_SignalManager:beginCache(self.__cname)
		G_SignalManager:add(SignalConst.EVENT_LEVEL_GIFT_CELL_RESET, handler(self,self._onEventLevelGiftCellReset))
		G_SignalManager:add(SignalConst.EVENT_LEVEL_GIFT_REWARD, handler(self,self._onEventLevelGiftReward))
		G_SignalManager:add(SignalConst.EVENT_USER_LEVELUP, handler(self,self._onEventLevelGiftCellReset))
	G_SignalManager:endCache()
end

function LevelGiftView:_removeListener()
	G_SignalManager:removeCache(self.__cname)
end

function LevelGiftView:_initTimeHandler()
	self:_removeTimeHandler()
	self._timeHandler = scheduler.scheduleGlobal(handler(self,self._update),1)
end

function LevelGiftView:_removeTimeHandler()
	if self._timeHandler then
		scheduler.unscheduleGlobal(self._timeHandler)
		self._timeHandler = nil
	end
end

function LevelGiftView:_update(dt)
	self:_updateCellTimes()
end

function LevelGiftView:_updateCellTimes()
	local welfares = G_UserData:getLevelGiftData():getWelfares()
	local serverTime = G_ServerTime:getTime()
	for id, v in pairs(welfares) do
		if serverTime >= v.expire_tm then
			G_UserData:getLevelGiftData():removeExpireData(serverTime)
			self:_initListView()
			return
		end
	end
	
	for i, cell in ipairs(self._cellList) do
		cell:updateLeftTime()
	end
end

-- 监听
function LevelGiftView:_onEventLevelGiftCellReset(event)
	local actions = {}
	actions[1] = cc.DelayTime:create(0.01)
	actions[2] = cc.CallFunc:create(function()
			self:_initListView(true)
	end)
	
	self:stopAllActions()
	self:runAction(cc.Sequence:create(actions))
end

function LevelGiftView:_onEventLevelGiftReward(event,awards)
	local PopupGetRewards = require("app.ui.popup.PopupGetRewards")
	local pop = PopupGetRewards.new()
	pop:show(awards)
	
	self:_initListView(true)
end

return LevelGiftView
