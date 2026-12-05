--
-- Author: JerryHe
-- Date: 2024-05-28
-- Desc: 等级福利奖励
--

local UIHelper = require("yoka.utils.UIHelper")
local CSHelper = require("yoka.utils.CSHelper")

local LevelGiftConst = require("app.scene.view.welfare.levelGift.LevelGiftConst")
local LevelGiftHelper = require("app.scene.view.welfare.levelGift.LevelGiftHelper")

local ViewBase = require("app.ui.ViewBase")
local LevelGiftReward = class("LevelGiftReward",ViewBase)

local ICON_FROM = cc.p(86,55)
local ICON_OFFSET = 94
local ICON_SCALE = 0.8

function LevelGiftReward:ctor(data)
	self._data = data
	local resource = {
		file = Path.getCSB("LevelGiftReward", "welfare/levelGift"),
		binding = {
			_btnGo = {
				events = {{event = "touch", method = "_onClickGo"}}
			},	
			_btnGet = {
				events = {{event = "touch", method = "_onClickGet"}}
			},
		},
	}
	LevelGiftReward.super.ctor(self, resource)
end

function LevelGiftReward:onCreate()
	self._btnGo:setString(Lang.get("lang_favor_event_go_text"))
	self._btnGet:setString(Lang.get("lang_life_remake_btn_get_title"))
	if self._btnGo.addClickEventListenerEx then
		self._btnGo:addClickEventListenerEx(handler(self, self._onClickGo))
	end
	if self._btnGet.addClickEventListenerEx then
		self._btnGet:addClickEventListenerEx(handler(self, self._onClickGet))
	end
	self._btnGo:setLocalZOrder(20)
	self._btnGet:setLocalZOrder(20)
	
	self._btnBuy:addClickEventListener(handler(self,self._onClickBuy))
	UIHelper.attachBtnPressAction(self._btnBuy)
	
	UIHelper.adaptCommonImageAndWord(self._imgFinish)
	
	self:_initPriceOff()
	self:_initRewards()
	self:_initButton()
end

function LevelGiftReward:_initPriceOff()
	if self._data.type == LevelGiftConst.TYPE_FREE then
		self._imgPayOff1:setVisible(false)
		self._imgPayOff2:setVisible(false)
	else
		local label = nil
		
		local value1 = 10 * self._data.price_size / self._data.price1_size_pre
		if value1 == math.floor(value1) then

		else
			value1 = string.format("%0.1f",value1)
			if (value1 * 10) % 10 == 0 then
				value1 = math.floor(value1)
			end
		end
		
		local scaleValue = value1
		if Lang.isLangChinese() then
			self._imgPayOff2:setVisible(false)
			self._textOff1:setString(Lang.get("lang_hot_gift_txt_12",{value = scaleValue}))
		else
			self._imgPayOff1:setVisible(false)
			label = self._textOff2
			
			if Lang.isLangEA() or Lang.lang == Lang.VN then
				scaleValue = math.floor((100 - scaleValue * 10))
			else
				scaleValue = scaleValue * 10
			end
			
			self._textOff2:setString(Lang.get("lang_hot_gift_txt_12",{value = scaleValue}))
			UIHelper.adaptLabelContent(self._textOff2,40,40,16)
		end
	end
end

function LevelGiftReward:_initRewards()
	local index = 0
	for i = 1, 3 do
		local type = self._data["type"..i]
		if type ~= 0 then
			local icon = CSHelper.loadResourceNode(Path.getCSB("CommonIconTemplate", "common"))
			icon:updateIconUI(type,self._data["value"..i],self._data["size"..i])
			icon:setPosition(ICON_FROM.x + index * ICON_OFFSET,ICON_FROM.y)
			icon:setScale(ICON_SCALE)
			index = index + 1
			
			self._imgContent:addChild(icon)
		end
	end
end

function LevelGiftReward:_initButton()
	self._textLabel1:setVisible(false)
	self._textLabel2:setVisible(false)
	self._textLabel1:setFontSize(18)
	self._textLabel2:setFontSize(18)
	
	self._btnBuy:setVisible(false)
	self._imgFinish:setVisible(false)
	if self._payNode and self._payNode.setTouchEnabled then
		self._payNode:setTouchEnabled(false)
	end
	
	local ids = G_UserData:getLevelGiftData():getIds()
	if self._data.type == LevelGiftConst.TYPE_FREE then
		local userLevel = G_UserData:getBase():getLevel()
		if userLevel < self._data.level then
			self._textLabel1:setVisible(true)
			self._textLabel2:setVisible(true)
			
			self._textLabel1:setString(userLevel)
			self._textLabel2:setString("/"..Lang.get("linkage_activity_btn_level",{level = self._data.level}))
			
			local centerX = self._btnGet:getPositionX()
			local width1 = self._textLabel1:getContentSize().width
			local width2 = self._textLabel2:getContentSize().width
			local totalWidth = width1 + width2
			
			if totalWidth > 150 then
				local newFontSize = 18 * 150 / totalWidth
				self._textLabel1:setFontSize(newFontSize)
				self._textLabel2:setFontSize(newFontSize)
				width1 = self._textLabel1:getContentSize().width
				width2 = self._textLabel2:getContentSize().width
				totalWidth = width1 + width2
			end
			
			self._textLabel1:setPositionX(centerX - totalWidth * 0.5)
			self._textLabel2:setPositionX(self._textLabel1:getPositionX() + width1)
			
			self._btnGo:setVisible(true)
			self._btnGet:setVisible(false)
		else
			self._btnGo:setVisible(false)
			
			if not ids[self._data.id] then
				self._btnGet:setVisible(true)
			else
				self._btnGet:setVisible(false)
				self._imgFinish:setVisible(true)
			end
		end
	else
		self._btnGo:setVisible(false)
		self._btnGet:setVisible(false)
		local isSaled = LevelGiftHelper.isGoodSaled(self._data.id)
		if not isSaled then
			self._imgFinish:setVisible(false)
			self._btnBuy:setVisible(true)
			local size = self._btnBuy:getContentSize()
			if self._payNode and self._payNode.setTouchEnabled then
				self._payNode:setTouchEnabled(true)
			end
			self._payNode:setTouchSize(size.width,size.height)
			self._payNode:updateUI(self._data.price_value,nil,Colors.getConfigColor("a2"))
		else
			self._imgFinish:setVisible(true)
			self._btnBuy:setVisible(false)
		end
	end
end

function LevelGiftReward:onEnter()
	
end

function LevelGiftReward:onExit()
	
end

function LevelGiftReward:getContentSize()
	return self._imgContent:getContentSize()
end

function LevelGiftReward:_onClickGo()
	local popup = require("app.scene.view.aimGuide.PopupMainHeroUpWay").new()
	popup:openWithAction()
end

function LevelGiftReward:_onClickGet()
	G_UserData:getLevelGiftData():c2sGetActLevelWelfareAward(self._data.id)
end

function LevelGiftReward:_onClickBuy()
	if self._payNode and self._payNode.doPayOperation then
		self._payNode:doPayOperation()
	end
end

return LevelGiftReward
