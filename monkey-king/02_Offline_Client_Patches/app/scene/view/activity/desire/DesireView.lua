---------------------------------------------------------------------
-- runtime (C) CompanyName, All Rights Reserved
-- Created by: AuthorName
-- Date: 2022-05-27 15:47:26
---------------------------------------------------------------------

-- To edit this template in: Data/Config/Template.lua
-- To disable this template, check off menuitem: Options-Enable Template File

---@class DesireView
local ActivitySubView = require("app.scene.view.activity.ActivitySubView")
local DesireView = class("DesireView", ActivitySubView)
local Actadmin = require("app.config.act_admin")
local DesireNode = require("app.scene.view.activity.desire.DesireNode")
local RuleText = require("app.config.rule_text")
local UIHelper = require("yoka.utils.UIHelper")
local EffectConst = require("app.const.EffectConst")
local DesireReward = require("app.config.desire_reward")

local TEXTID = 79
local WIDTH = 670
local COUNT = 12
local BRUSH_DAY = 30

function DesireView:ctor(mainView, activityId)
	self._mainView = mainView
	self._activityId = activityId
	self._itemList = {}

	local resource = {
		file = Path.getCSB("DesireView", "activity/desire"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
			_btnDesire = {events = {{event = "touch", method = "_onBtnDesire"}}},
			_btnInfo = {events = {{event = "touch", method = "_onBtnInfo"}}},
			_btnTips = {events = {{event = "touch", method = "_onBtnTips"}}},
		}
	}
	DesireView.super.ctor(self, resource)
end

function DesireView:onCreate()
	
	UIHelper.attachBtnPressAction(self._btnDesire)
	self._textDesire:setString(Lang.get("guild_btn_ok2"))
	self._textHasDesire:setString("Wish Selesai")
	self._textHasDesire:setVisible(false)
	if self._txtTips then
		self._txtTips:setString("Setiap top-up harian mendapat kesempatan Wish (Maks 5x/hari)")
	end
	if self._textTips then
		self._textTips:setString("Setiap top-up harian mendapat kesempatan Wish (Maks 5x/hari)")
	end
	if self._txtTimes then
		self._txtTimes:setString("Kesempatan Wish: 5")
	end
	if self._textCountTitle then
		self._textCountTitle:setString("Kesempatan Wish: ")
	end

	self:_createTips()
	self:_createChineseTips()
	
	self._panelTips:setVisible(false)
	self._panelTips:addTouchEventListener(handler(self, self._onEventCallBack))
	self._panelTips:setSwallowTouches(false)
	
	
	self._panelTips1:setVisible(false)
	self._panelTips1:addTouchEventListener(handler(self, self._onEventCallBack1))
	self._panelTips1:setSwallowTouches(false)
	
	self._panelGoPay:setVisible(false)
	self._panelGoPay:addTouchEventListener(handler(self, self._onGoPayCallBack))
	
	self._btnInfo:setPositionX(self._imgTitle:getPositionX()+self._imgTitle:getContentSize().width*0.5)
	
	G_EffectGfxMgr:createUIPlayMovingGfx(self._effectNode,"moving_meirixuyuan_middle", nil, nil,false,EffectConst.VIEW_ACTIVITY)
end

function DesireView:onEnter()

	G_SignalManager:beginCache(self.__cname)
	G_SignalManager:add(SignalConst.EVENT_ACTIVITY_DESIRE_INFO, handler(self, self._onActityDesireInfo))
	G_SignalManager:add(SignalConst.EVENT_ACTIVITY_DESIRE, handler(self, self._onActityDesire))
	G_SignalManager:endCache()
	self:_updateUI()
end

function DesireView:onExit()
	G_SignalManager:removeCache(self.__cname)
end

function DesireView:enterModule()

end

function DesireView:exitModule()
	self._panelTips:setVisible(false)
end


function DesireView:_createTips()
	
	self._panelTips:setLocalZOrder(10)
	local text = RuleText.get(TEXTID).text
	local size = self._imgTips:getContentSize()
	local labelDes = cc.Label:createWithTTF(text, Path.getCommonFont(), 18)
	labelDes:setString(text,true)
	labelDes:setAnchorPoint(cc.p(0, 1))
	labelDes:setWidth(WIDTH)
	labelDes:setColor(Colors.getConfigColor("a4"))
	self._nodeText:addChild(labelDes)
	self._imgTips:setContentSize(cc.size(size.width,labelDes:getContentSize().height+20))
end


function DesireView:_createChineseTips()

	self._panelTips1:setLocalZOrder(10)
	local size = self._imgTips:getContentSize()
	local text = "Setiap top-up harian mendapat kesempatan Wish (Maks 5x/hari)"
	local labelDes = cc.Label:createWithTTF(text, Path.getCommonFont(), 18)
	labelDes:setString(text,true)
	labelDes:setAnchorPoint(cc.p(0, 1))
	labelDes:setWidth(250)
	labelDes:setColor(Colors.getConfigColor("a4"))
	self._nodeText1:addChild(labelDes)

end

function DesireView:_resetVisible()
	
	for i = 1, COUNT do
		self["_txtCont"..i]:setVisible(false)
		self._itemList[i]:updateUI(false)
	end
end

--获取道具
function DesireView:_setItemDatas()
	local itemList = {}
	local len = DesireReward.length()
	
	local openServerDay = G_UserData:getBase():getOpenServerDayNum()
	local index = openServerDay >= BRUSH_DAY and BRUSH_DAY or 1
	
	local maxId = 1
	for i = 1, len do
		local cfg = DesireReward.indexOf(i)
		maxId = cfg.id
	end
	
	for i = 1, maxId do
		local cfg = DesireReward.get(i,index)
		if not cfg then
			cfg = DesireReward.get(i,1)
		end
		itemList[cfg.id] = cfg
	end
	
	for k, v in pairs(self._itemList) do
		if v then
			v:removeFromParent()
		end
	end
	self._itemList = {}
	
	for k, v in pairs(itemList) do
		local pos = string.split(v.xy,"|")
		local desire = DesireNode.new(v.id,v,cc.p(pos[1],pos[2]))
		self._nodeMid:addChild(desire)
		self._itemList[v.id] = desire
		self["_txtCont"..v.id]:setString("x"..v.size)
	end
	self:_resetVisible()
end


function DesireView:_updateUI()
	
	local data = G_UserData:getActivityDesire():getDesireData()
	if not data then
		G_NetworkManager:send(MessageIDConst.ID_C2S_GetDesireInfo, {})
		data = {ids = {}, times = 5, isUpDaily = true}
	end
	self._data = data
	
	self:_setItemDatas()
	--self:_resetVisible()
	if data.ids then
		for k, v in pairs(data.ids) do
			if self._itemList[v] then
				self._itemList[v]:updateUI(true)
			end
			if self["_txtCont"..v] then
				self["_txtCont"..v]:setVisible(true)
			end
		end
	end

	self._imgTimes:setVisible(data.times and data.times > 0)
	self._txtTimes:setVisible(data.times and data.times > 0)
	self._txtTimes:setString("Kesempatan Wish: " .. tostring(data.times or 0))
	self._imgTimes:setContentSize(cc.size(self._txtTimes:getContentSize().width+15,self._imgTimes:getContentSize().height))

	self._btnDesire:setTouchEnabled(true)
	self._panelGoPay:setVisible(false)
	self._textHasDesire:setVisible(false)
	self._btnDesire:setVisible(true)
	self._btnTips:setVisible(false)
	self._txtTips:setPositionX(40)
	if data.isUpDaily then --今日已经充值
		
		if (data.times or 0) > 0 then
			self._txtTips:setString("Setiap top-up harian mendapat kesempatan Wish (Maks 5x/hari)")
			self._btnDesire:getVirtualRenderer():setState(0)
		else
			self._txtTips:setString("Kesempatan Wish hari ini sudah habis, kembali lagi besok pukul 04:00")
			self._textHasDesire:setVisible(true)
			self._btnDesire:setVisible(false)
		end
	else
		if (data.times or 0) > 0 then
			self._btnDesire:getVirtualRenderer():setState(0)
		else
			self._btnDesire:getVirtualRenderer():setState(1)
			self._panelGoPay:setVisible(true)
		end
		self._btnTips:setVisible(false)
		self._txtTips:setString("Setiap top-up harian mendapat kesempatan Wish (Maks 5x/hari)")
	end
	
	self._imgTipBg:setContentSize(cc.size(self._txtTips:getContentSize().width+100,22))
	
	if Lang.lang ~= Lang.CN and Lang.lang ~= Lang.ZH then
		self._imgTipBg:setScaleY(0.7)
	end
	
end

function DesireView:_onBtnDesire()
	
	if not self._data then
		return 
	end
	if self._data.times > 0 then
		G_UserData:getActivityDesire():C2SMakeDesire()
	end
end


function DesireView:_onGoPayCallBack(sender, state)
	if UIHelper.isClick(sender, state) then
		self:_goPayPopule()
	end
end

function DesireView:_onBtnInfo(sender)
	self._panelTips:setVisible(true)
end

function DesireView:_onBtnTips()
	self._panelTips1:setVisible(true)
end

function DesireView:_onEventCallBack(sender, state)
	
	if UIHelper.isClick(sender, state) then
		self._panelTips:setVisible(false)
	end
end

function DesireView:_onEventCallBack1(sender, state)

	if UIHelper.isClick(sender, state) then
		self._panelTips1:setVisible(false)
	end
end

function DesireView:_onActityDesireInfo(id,message)
	self:_updateUI()
end

function DesireView:_onActityDesire(id,message)

	local rewards = rawget(message, "rewards")
	if not rewards then return end
	local popupBox = require("app.ui.popup.PopupGetRewards").new(function ()
	end)
	popupBox:show(rewards)
end

function DesireView:_goPayPopule()
	
	local title = Lang.get("explore_change_title")
	local content = "Kesempatan Wish hari ini sudah habis atau silakan lakukan Top-Up untuk menambah kesempatan Wish."
	
	local ShopConst = require("app.const.ShopConst")
	local PopupSystemAlert =
	require("app.ui.popup.PopupSystemAlert").new(title, content, function()
			
		local goods = G_UserData:getHotGiftData():getHotGiftDatas()
		if #goods <= 0 then
			G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB,FunctionConst.FUNC_ACT_RECHARGE)
			return	
		end
		G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB,FunctionConst.FUNC_HOT_BAGS)

	end)
	PopupSystemAlert:setCheckBoxVisible(false)
	PopupSystemAlert:openWithAction()
end
return DesireView