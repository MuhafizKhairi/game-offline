---------------------------------------------------------------------
-- runtime (C) CompanyName, All Rights Reserved
-- Created by: AuthorName
-- Date: 2022-06-16 16:58:13
-- PATCHED (PLAN FIX 17 / QA-B05): Deduplicate single-tap double trigger
-- between _onTouchCallBack and parent doPayOperation(), and guard against
-- stacking duplicate PopupPayMoney instances.
---------------------------------------------------------------------

---@class CommonPayMoney


local UIHelper = require("yoka.utils.UIHelper")
local CommonPayMoney = class("CommonPayMoney")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local DataConst = require("app.const.DataConst")
local ShopDataHelper = require("app.utils.data.ShopDataHelper")
local ShopConst = require("app.const.ShopConst")
local PopupPayMoney = require("app.ui.popup.PopupPayMoney")
local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
local EXPORTED_METHODS = {
	"updateUI",
	"getPayInfo",
	"setTouchEnabled",
	"getWidth",
	"getPayType",
	"setTouchSize",
	"setSwallowTouches",
	"enableOutline",
	"setIconScale",
	"setIconOffsetX",
	"adaptText",
	"doPayOperation",
	"adaptLabelWithIcon",
	"resetLabels",
	"enableOutline2",
}

--icon与文字的间距
local DIS_DIFF = -1

-- Global debounce per payId to prevent _onTouchCallBack + parent doPayOperation double firing on one tap
local _lastTriggerPayId = nil
local _lastTriggerClock = 0

local function isDuplicatePayTrigger(payId)
	local nowClock = os.clock()
	if _lastTriggerPayId == payId and (nowClock - _lastTriggerClock) < 0.15 then
		return true
	end
	_lastTriggerPayId = payId
	_lastTriggerClock = nowClock
	return false
end

function CommonPayMoney:setIconScale(scale)
	self._imageRes:setScale(scale)
end

function CommonPayMoney:setTextColor(color)
	self._textCount:setColor(color)
end

function CommonPayMoney:ctor()
	self._payType = nil
end

function CommonPayMoney:_init()
	self._imageRes = ccui.Helper:seekNodeByName(self._target, "Image")
	self._text = ccui.Helper:seekNodeByName(self._target, "Text")
	self._panelTouch = ccui.Helper:seekNodeByName(self._target, "PanelBtn") 
	self._panelTouch:addTouchEventListener(handler(self, self._onTouchCallBack))
	self._panelTouch:setSwallowTouches(false)
end

function CommonPayMoney:bind(target)
	self._target = target
	self:_init()
	cc.setmethods(target, self, EXPORTED_METHODS)
end

function CommonPayMoney:unbind(target)
	cc.unsetmethods(target, EXPORTED_METHODS)
end

--goldColor 显示钱的颜色
--ticketColor显示卷的颜色
--fontSize 文本大小
function CommonPayMoney:updateUI(payId,fontSize,goldColor,ticketColor,isVoucher,sid,uid,strFormat)

	local price,payCfg = ShopDataHelper.getMoneyPriceBuyPayId(tonumber(payId))
	local vouchesNum = G_UserData:getBase():getResValue(DataConst.RES_VOUCHERS)
	self._payCfg = payCfg
	self._sid = sid
	self._uid = uid
	self._text:setLocalZOrder(2)

	if fontSize then
		self._text:setFontSize(fontSize)
	end
	
	if vouchesNum >= payCfg.rmb and not isVoucher then
		-- 代金券足够，并且购买的商品不是代金券
		local itemParams = TypeConvertHelper.convert(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_VOUCHERS)
		if itemParams.res_mini then
			self._imageRes:loadTexture(itemParams.res_mini)
			self._imageRes:ignoreContentAdaptWithSize(true)
		end
		
		self._text:setAnchorPoint(0,0.5)
		self._imageRes:setVisible(true)
		self._payType = DataConst.PAY_TICKET
		self._text:setString(payCfg.rmb)
		local imgWidth = self._imageRes:getContentSize().width
		local width = imgWidth + self._text:getContentSize().width
		self._width = width
		self._imageRes:setPositionX(-width*0.5)
		self._text:setPositionX(self._imageRes:getPositionX()+imgWidth+DIS_DIFF)
		if ticketColor then
			self._text:setColor(ticketColor)
		else
			self._text:setColor(cc.c3b(117,77,39))
		end
	else
		self._text:setAnchorPoint(0.5,0.5)
		self._payType = DataConst.PAY_MONEY
        if strFormat then
            self._text:setString(string.format(strFormat, price))
        else
            self._text:setString(price)
        end
		self._imageRes:setVisible(false)
		local width = self._text:getContentSize().width
		self._width = width
		self._text:setPositionX(0)
		if goldColor then
			self._text:setColor(goldColor)
		else
			self._text:setColor(cc.c3b(255,242,206))
		end
	end

	return price,payCfg
end

function CommonPayMoney:enableOutline(color,size,offy)
	if not self._text then
		return 
	end
	if self._uiText then
		self._uiText:removeFromParent()
		self._uiText = nil
	end
	
	local posx 	= self._text:getPositionX()
	local posy 	= self._text:getPositionY()
	local point = self._text:getAnchorPoint()
	local fontSize = self._text:getFontSize()

	if size then
		fontSize = size
	end
	self._uiText = ccui.Text:create("", Path.getCommonFont(), fontSize)
	self._uiText:setAnchorPoint(point)
	self._uiText:setColor(color)
	self._uiText:setString(self._text:getString())
	if offy then
		self._uiText:setPosition(cc.p(posx,posy-offy))
	else
		self._uiText:setPosition(cc.p(posx,posy-2))
	end
	self._target:addChild(self._uiText,1)
end


function CommonPayMoney:_onTouchCallBack(sender, state)
	
	if UIHelper.isClick(sender, state) then
		if not self._payCfg then
			return
		end
		if isDuplicatePayTrigger(self._payCfg.id) then
			return
		end
		if self._payType == DataConst.PAY_TICKET then
			self:_payTicketPopule()
		elseif self._payType == DataConst.PAY_MONEY then
			G_GameAgent:pay(self._payCfg.id, self._payCfg.my, self._payCfg.product_id, self._payCfg.name, self._payCfg.name, self._payCfg, self._sid, self._uid)
		end
	end
end

function CommonPayMoney:doPayOperation(buyCheck)
	if not self._payCfg then
		return
	end
	if isDuplicatePayTrigger(self._payCfg.id) then
		return
	end
	if self._payType == DataConst.PAY_TICKET then
		self:_payTicketPopule(buyCheck)
	elseif self._payType == DataConst.PAY_MONEY then
		G_GameAgent:pay(self._payCfg.id, self._payCfg.my, self._payCfg.product_id, self._payCfg.name, self._payCfg.name, self._payCfg, self._sid, self._uid)
	end
end

function CommonPayMoney:_payTicketPopule(buyCheck)
	local flag = G_UserData:getUserSetting():getPayVouchersDayOnce()

	local ext = json.encode({sid = self._sid, userId = self._uid})
	if flag ~= 0 then --今日点过
		local buyValid = true
		if buyCheck then
			buyValid = buyCheck()
		end
		if not buyValid then
			return
		end
		G_UserData:getShop():c2sCouponRecharge(self._payCfg.id, ext)
	else
		-- PLAN FIX 17 (QA-B05): Cegah PopupPayMoney ganda menumpuk
		if PopupPayMoney.isShowing and PopupPayMoney.isShowing() then
			return
		end
		local runningScene = G_SceneManager and G_SceneManager:getRunningScene()
		if runningScene and runningScene.getPopupByName and runningScene:getPopupByName("PopupPayMoney") then
			return
		end
		local title = Lang.get("lang_vouchers_title")
		local content = Lang.get("lang_popup_vouchers_tips",{gold = self._payCfg.rmb})
		local popup = PopupPayMoney.new(title,content,function()
				local buyValid = true
				if buyCheck then
					buyValid = buyCheck()
				end
				if not buyValid then
					return
				end
				G_UserData:getShop():c2sCouponRecharge(self._payCfg.id, ext)
			end)

		local vouchesNum = G_UserData:getBase():getResValue(DataConst.RES_VOUCHERS)
		local richText = string.format(Lang.get("lang_popup_vouchers_tips1"),vouchesNum)
		popup:addRichTextSmall(richText, cc.c3b(0,0,20), 18)
		popup:open()
	end
end


function CommonPayMoney:getPayType()
	return self._payType
end


function CommonPayMoney:setTouchEnabled(vib)
	self._panelTouch:setTouchEnabled(vib)
end

function CommonPayMoney:getWidth()
	return self._width or 0
end

function CommonPayMoney:setTouchSize(w,h,pointy,offx,offy)
	if pointy then
		self._panelTouch:setAnchorPoint(0.5,pointy)
	end
	if w and h then
		if not pointy then
			w = w + 2
			h = h + 2
		end
		self._panelTouch:setContentSize(cc.size(w,h))
	end
	if offx then
		local posx = self._panelTouch:getPositionX()
		self._panelTouch:setPositionX(posx+offx)
	end
	if offy then
		local posy = self._panelTouch:getPositionY()
		self._panelTouch:setPositionY(posy+offy)
	end
end
function CommonPayMoney:setSwallowTouches(enb)
	self._panelTouch:setSwallowTouches(enb)
end

--设置icon的偏移量
function CommonPayMoney:setIconOffsetX(ofx)
	self._imageRes:setPositionX(self._imageRes:getPositionX() + ofx)
end

function CommonPayMoney:adaptText(maxWidth, fontSize)
	UIHelper.adaptLabelContent3(self._text, maxWidth, fontSize, true)
end

function CommonPayMoney:adaptLabelWithIcon(addIcon)
	if self._imageRes:isVisible() then
		-- 代金卷适配
		addIcon:setAnchorPoint(0,0.5)
		
		local width1 = addIcon:getContentSize().width
		local width2 = self._imageRes:getContentSize().width
		local width3 = self._text:getContentSize().width
		local totalWidth = width1 + width2 + width3
		
		addIcon:setPositionX(-totalWidth * 0.5)
		self._imageRes:setPositionX(addIcon:getPositionX() + width1)
		self._text:setPositionX(self._imageRes:getPositionX() + width2)
	else
		-- 人民币适配
		addIcon:setAnchorPoint(0,0.5)
		self._text:setAnchorPoint(0,0.5)
		
		local width1 = addIcon:getContentSize().width
		local width2 = self._text:getContentSize().width
		local totalWidth = width1 + width2 + 2
		
		addIcon:setPositionX(-totalWidth * 0.5)
		self._text:setPositionX(addIcon:getPositionX() + width1 + 2)
	end
end

function CommonPayMoney:resetLabels()
	if self._imageRes:isVisible() then
		-- 代金卷适配
		local width2 = self._imageRes:getContentSize().width
		local width3 = self._text:getContentSize().width
		local totalWidth = width2 + width3 
		self._imageRes:setPositionX(-totalWidth * 0.5)
		self._text:setPositionX(self._imageRes:getPositionX() + width2)
	else
		-- 人民币适配
		self._text:setAnchorPoint(0.5,0.5)
		self._text:setPositionX(0)
	end
end

function CommonPayMoney:enableOutline2(color, size)
	self._text:enableOutline(color, size)
end

return CommonPayMoney
