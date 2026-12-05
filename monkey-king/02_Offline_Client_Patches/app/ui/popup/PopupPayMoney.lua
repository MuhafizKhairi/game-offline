---------------------------------------------------------------------
-- runtime (C) CompanyName, All Rights Reserved
-- Created by: AuthorName
-- Date: 2022-06-17 11:44:22
-- PATCHED (PLAN FIX 17 / QA-B05): Unique SignalManager cache key +
-- active instance tracking so duplicate PopupPayMoney never crashes.
---------------------------------------------------------------------

---@class PopupPayMoney
local PopupBase = require("app.ui.popup.PopupBase")
local PopupPayMoney = class("PopupPayMoney", PopupBase)
local UIHelper = require("yoka.utils.UIHelper")
local TimeConst = require("app.const.TimeConst")

local _activeCount = 0

function PopupPayMoney.isShowing()
	return _activeCount > 0
end

function PopupPayMoney:ctor(title, content1, callbackOK, callbackCancel, isClickOtherClose, isNotCreateShade, params)
	--
	self._title = title
	self._content = content1
	self._descBG = nil
	self._callbackOK = callbackOK
	self._callbackCancel = callbackCancel
	self._callbackClose = nil
	self._isCheck = nil
	self._signalCacheKey = nil
	params = params or {defaultSize = 22}


	if self._content and type(self._content) == "string" then
		local start, stop = string.find(self._content, "%[.*%]")
		if not start or start ~= 1 or stop ~= string.len(self._content) then
			local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
			self._parseContent = ParseRichTextStringHelp.parse(self._content, params)
		end
	end
	local resource = {
		file = Path.getCSB("PopupPayMoney", "popup"),
		binding = {}
	}
	PopupPayMoney.super.ctor(self, resource, isClickOtherClose, isNotCreateShade)
end


function PopupPayMoney:onCreate()
	
	self._itemNoShow:setString(Lang.get("lang_pet_wish_not_ask_today"))
	--self:setCheckBoxVisible(false)
	self._checkBox:addEventListener(handler(self, self.onBtnCheckBox))
	self._checkBox:setSelected(false)
	
	self._itemNoShow:setTouchEnabled(true)
	self._itemNoShow:addClickEventListener(handler(self,self._onItemNoShowClick))
	
	local boxW = self._checkBox:getContentSize().width + self._itemNoShow:getContentSize().width
	self._checkBox:setPositionX(-boxW*0.5)
	self._itemNoShow:setPositionX(-boxW*0.5+self._checkBox:getContentSize().width-2)
end

function PopupPayMoney:onEnter()
	_activeCount = _activeCount + 1
	self._signalCacheKey = tostring(self.__cname) .. "_" .. tostring(self)
	G_SignalManager:beginCache(self._signalCacheKey)
        G_SignalManager:add(SignalConst.EVENT_COMMON_ZERO_NOTICE, handler(self,self._onEventCommonZeroNotice))
    G_SignalManager:endCache()

	-- title
	self._commonBk:setCancelEventListener(handler(self, self.onButtonClose))
	self._commonBk:setOkEventListener(handler(self, self.onButtonOK))
	self._commonBk:setOkBtnString(Lang.get("common_btn_sure"))
	self._commonBk:setCancelBtnString(Lang.get("common_cancel_text"))
	self._commonBk:setTitle(self._title)

	local size = self._descBG:getContentSize()
	local UIHelper = require("yoka.utils.UIHelper")
	local richText = UIHelper.createMultiAutoCenterRichText(self._content, nil, 22)
	richText:setAnchorPoint(cc.p(0.5, 0.5))
	richText:setPosition(size.width * 0.5, size.height-25)
	self._descBG:addChild(richText)
	
end

function PopupPayMoney:onExit()
	if _activeCount > 0 then
		_activeCount = _activeCount - 1
	end
    G_SignalManager:removeCache(self._signalCacheKey or self.__cname)
	self._signalCacheKey = nil
end

function PopupPayMoney:addRichTextSmall(content, defaultColor, fontSize, YGap, alignment, width)
	local UIHelper = require("yoka.utils.UIHelper")
	local richText = UIHelper.createMultiAutoCenterRichText(content, defaultColor, fontSize, YGap, alignment, width)
	local size = self._descBG:getContentSize()
	richText:setAnchorPoint(cc.p(0.5, 0.5))
	richText:setPosition(size.width * 0.5, 30)
	self._descBG:addChild(richText)
end

function PopupPayMoney:addRichTextSmallWithParams(content, defaultColor, fontSize, other)
	local UIHelper = require("yoka.utils.UIHelper")
	local richText = UIHelper.createMultiAutoCenterRichTextByParam(content, {
        defaultColor = defaultColor, 
		defaultSize = fontSize,
		other = other
	})
	local size = self._descBG:getContentSize()
	richText:setAnchorPoint(cc.p(0.5, 0.5))
	richText:setPosition(size.width * 0.5, 30)
	self._descBG:addChild(richText)
end


function PopupPayMoney:onButtonClose()
	if self._callbackClose then
		self._callbackClose()
		self:close()
	else
		self:onButtonCancel()
	end
end

function PopupPayMoney:onButtonOK()
	self:_updateCheckBox()
	self:onButtonGo()
end

function PopupPayMoney:onButtonGo(sender)
	if self._callbackOK then
		self._callbackOK(self)
	end
	self:close()
end

function PopupPayMoney:onButtonCancel()
	if self._callbackCancel then
		self._callbackCancel()
	end
	self:close()
end


function PopupPayMoney:setCheckBoxVisible(visible)
	self._checkBox:setVisible(visible)
	self._itemNoShow:setVisible(visible)
end



function PopupPayMoney:onBtnCheckBox(sender)
	local isCheck = sender:isSelected()
	self._isCheck = isCheck
end


function PopupPayMoney:_onItemNoShowClick()
	local isCheck = self._checkBox:isSelected()
	self._checkBox:setSelected(not isCheck)

	self:onBtnCheckBox(self._checkBox)
end


function PopupPayMoney:setModuleName(moduleDataName)
	self._moduleName = moduleDataName
end


function PopupPayMoney:_updateCheckBox()
	local isCheck = self._isCheck
	if isCheck == nil then
		return
	end
	G_UserData:getUserSetting():setPayVouchersDayOnce()
end

function PopupPayMoney:_onEventCommonZeroNotice(eventName,time)
    if time ~= TimeConst.RESET_TIME_24 then
        return
    end

    self:close()
end

return PopupPayMoney
