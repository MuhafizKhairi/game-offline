---------------------------------------------------------------------
-- runtime (C) CompanyName, All Rights Reserved
-- Created by: AuthorName
-- Date: 2021-12-28 12:01:20
---------------------------------------------------------------------

-- To edit this template in: Data/Config/Template.lua
-- To disable this template, check off menuitem: Options-Enable Template File

---@class FundView
local ActivitySubView = require("app.scene.view.activity.ActivitySubView")
local FundView = class("FundView", ActivitySubView)
local FundHelper = require("app.scene.view.activity.fund.FundHelper")
local FundItemCell = require("app.scene.view.activity.fund.FundItemCell")
local Actadmin = require("app.config.act_admin")
local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
local UserDataHelper = require("app.utils.UserDataHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local DataConst = require("app.const.DataConst")
local UIHelper = require("yoka.utils.UIHelper")
local ServerRecordConst = require("app.const.ServerRecordConst")
local ShopDataHelper = require("app.utils.data.ShopDataHelper")
local LangUtils 		= require("app.utils.LangUtils")
local FUND_STORY = 1 --冒险
local FUND_TOWER = 2 --幻境
local FUND_PET_TOWER = 3 --秘境
local FUND_SHIE = "释厄"

function FundView:ctor(mainView, activityId)
	self._mainView = mainView
	self._activityId = activityId
	self._serData = nil
	
	local resource = {
		file = Path.getCSB("FundView", "activity/fund"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
			_commonBuy = {events = {{event = "touch", method = "_onBtnBuyClick"}}},
			_btnPeopleBuy = {events = {{event = "touch", method = "_onBtnPeopleBuyClick"}}}
		}
	}
	FundView.super.ctor(self, resource)
end

function FundView:onCreate()
	self._listView:setTemplate(FundItemCell)
	self._listView:setCallback(handler(self, self._onItemUpdate), handler(self, self._onItemSelected))
	self._listView:setCustomCallback(handler(self, self._onItemTouch))
end

function FundView:onEnter()

	G_SignalManager:beginCache(self.__cname..self._activityId)
	G_SignalManager:add(SignalConst.EVENT_ACTIVITY_FUND_REWARD,handler(self, self._onEventReward))
	G_SignalManager:add(SignalConst.EVENT_ACTIVITY_FUND_BUY_OK,handler(self, self._onEventBuy))
	G_SignalManager:add(SignalConst.EVENT_ACTIVITY_FUND_FULI_REWARD,handler(self, self._onEventFuli))
	G_SignalManager:add(SignalConst.EVENT_ACTIVITY_FUND_BRUSH,handler(self, self._onEventBrush))
	G_SignalManager:add(SignalConst.EVENT_SERVER_RECORD_CHANGE, handler(self, self._onServerRecordChange))
	G_SignalManager:endCache()
	if not G_UserData:getActivityFund():getFundData(self._activityId) then
		G_NetworkManager:send(MessageIDConst.ID_C2S_GetFundsInfo, {})
	end
	self:_initUI()
end

function FundView:onExit()
	G_SignalManager:removeCache(self.__cname..self._activityId)
end

function FundView:enterModule()
	
	self._isInShow = true

	self:_updateUI()
	self:_updateList()
	self:_jumpItem()
end
function FundView:_initUI()
	
	local res = FundHelper.getResource(self._activityId)
	self._res = res
	self._res.name = Actadmin.get(self._activityId).name --基金名字
	self._imgBg:loadTexture(Path.getMapListImage("fund/"..res.bg1_res)..".jpg")
	self._fundBg:loadTexture(Path.getFundRes(res.bg2_res))
	self._commonBuy:loadTextureNormal(Path.getFundRes(res.buy_button))
	--self._commonBuy:loadTextureNormal(Path.getFundRes(res.buy_button))
	--self._commonBuy:loadTextureNormal(Path.getFundRes(res.buy_button))
	
	if not LangUtils.isInternational() then
		self._fundBg:loadTexture(Path.getFundRes(res.bg2_res))
		self._commonBuy:loadTextureNormal(Path.getFundRes(res.buy_button))

		--local txtBuy2 = FundHelper.getTextData(res.buy_txt_style)
		--local txtBuy3 = FundHelper.getTextData(res.buy_txtbg_style)
		--self._txtBuyCost:setFontSize(txtBuy2.size)
		--self._txtBuyCost:setColor(txtBuy2.color)
		--self._txtBuyCost_1:setFontSize(txtBuy2.size)
		--self._txtBuyCost_1:setColor(txtBuy3.color)
		
	else
		self._fundBg:loadTexture(Path.getFundRes(res.bg2_res_oversea))
		self._commonBuy:loadTextureNormal(Path.getFundRes(res.buy_button_oversea))
		self._commonBuy:ignoreContentAdaptWithSize(true)
		self._commonBuy:setPositionY(435)
		self._imgHasBuy:loadTexture(Path.getFundRes("fund_btn_goumai_oversea"))
		self._imgHasBuy:setPositionY(435)
		self._imgHasBuy:ignoreContentAdaptWithSize(true)
		self._txtHasBuy:setPosition(cc.p(self._imgHasBuy:getContentSize().width/2,self._imgHasBuy:getContentSize().height/2+2))
		
		--local txtBuy2 = FundHelper.getTextData(res.buy_number_style_oversea)
		--local txtBuy3 = FundHelper.getTextData(res.buy_numberbg_style_oversea)
		--self._txtBuyCost:setFontSize(txtBuy2.size)
		--self._txtBuyCost:setColor(txtBuy2.color)
		--self._txtBuyCost_1:setFontSize(txtBuy2.size)
		--self._txtBuyCost_1:setColor(txtBuy3.color)
		
		--self._txtBuyCost:setPosition(cc.p(self._commonBuy:getContentSize().width/2+2,self._commonBuy:getContentSize().height/2))
		--self._txtBuyCost_1:setPosition(cc.p(self._commonBuy:getContentSize().width/2+2,self._commonBuy:getContentSize().height/2))
	end

	UIHelper.attachBtnPressAction(self._commonBuy)
	self._imgInitBg:loadTexture(Path.getFundRes(res.award_bg1))

	local txtGroup = FundHelper.getTextData(res.group_style)
	self._textGroup:setFontSize(txtGroup.size)
	self._textGroup:setColor(txtGroup.color)
	self._imgHero:loadTexture(Path.getFundRes(res.hero))
	self._btnPeopleBuy:loadTextureNormal(Path.getFundRes(res.fuli_button))
	
	self._imgPeopleBuy:loadTexture(Path.getFundTextRes(res.fuli_title))
	self._img_total_buy:loadTexture(Path.getFundRes(res.fuli_txt_bg))
	
	self._imgNormal:loadTexture(Path.getFundRes(res.normal_icon))
	self._imgMaster:loadTexture(Path.getFundRes(res.luxury_icon))
	
	self._imgTxtNormal:loadTexture(Path.getFundTextRes(res.normal_txt))
	self._imgTxtMaster:loadTexture(Path.getFundTextRes(res.luxury_txt))
	
	for i = 1, 5 do
		local spRes = res["decorate_res"..i]
		local pos   = res["decorate_pos"..i] 
		local sprite = self["_image"..i]
		sprite:setVisible(false)
		if spRes and spRes ~= "" and pos  and pos ~= "" then
			sprite:setVisible(true)
			pos = string.split(pos,"|")
			sprite:setTexture(Path.getFundRes(spRes))
			sprite:setPosition( cc.p(tonumber(pos[1]),tonumber(pos[2])) )
		end
	end
end

--更新UI
function FundView:_updateUI()
	local serData = G_UserData:getActivityFund():getFundData(self._activityId)
	self._serData = serData
	if not serData then return end
	local isBuy = serData.group.value
	self._commonBuy:setVisible(not isBuy)
	self._imgHasBuy:setVisible(isBuy)
	self._imgTips:setVisible(not isBuy)
	self._textTotalBuy:removeAllChildren()
	local richContents = ParseRichTextStringHelp.parse(Lang.get("lang_total_buy_times_tips",
			{count = serData.fund_num}),{defaultSize = 18})
	local label = ccui.RichText:create()
	--label:ignoreContentAdaptWithSize(false)
	label:setHorizontalAlignment(cc.TEXT_ALIGNMENT_CENTER)
	label:setRichText(richContents)
	label:formatText()
	local virtualSize = label:getVirtualRendererSize()
	if virtualSize.width > 200 then
		label:setScale(200/virtualSize.width)
	end
	self._textTotalBuy:addChild(label)
	self._textTotalBuy:setString("")
	self._textGroup:setString(Lang.get("lang_server_fund_group",{num=serData.group.key}))
	
	self._resource = FundHelper.getCostRes(self._activityId)
	self._imageText:setTexture(Path.getFundTextRes(self._resource.title))
	
	local price,payCfg = ShopDataHelper.getMoneyPriceBuyPayId(self._resource.pay_value)
	self._payCfg = payCfg
	
	
	local size = self._commonBuy:getContentSize()
	self._payNode:setTouchSize(size.width,size.height)
	if not LangUtils.isInternational() then
		local txtBuy2 = FundHelper.getTextData(self._res.buy_txt_style)
		local txtBuy3 = FundHelper.getTextData(self._res.buy_txtbg_style)
		self._payNode:updateUI(self._resource.pay_value,txtBuy2.size,txtBuy2.color)
		self._payNode:enableOutline(txtBuy3.color)
	else
		local txtBuy2 = FundHelper.getTextData(self._res.buy_number_style_oversea)
		local txtBuy3 = FundHelper.getTextData(self._res.buy_numberbg_style_oversea)
		self._payNode:updateUI(self._resource.pay_value,txtBuy2.size,txtBuy2.color)
		self._payNode:enableOutline(txtBuy3.color)
		self._payNode:setPosition(cc.p(self._commonBuy:getContentSize().width/2+2,self._commonBuy:getContentSize().height/2))
	end
	
	if LangUtils.isInternational() then
		self._imgTips:setPosition(cc.p(625,473))
	end
	
	local itemParam = require("app.utils.TypeConvertHelper").convert(self._resource.pay_type, self._resource.pay_value)
	local text = string.format(Lang.get("lang_pay_extra_gift"), itemParam.config.gold)
	local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
	local richContents = ParseRichTextStringHelp.parse(text,
		{
			defaultSize = 18,
			defaultColor = Colors.colorToNumber(Colors.getConfigColor("a2")),
			other = {{color = cc.c3b(0xff, 0xff, 0xff), width = 26, height = 26}}
		}
	)
	local richText = ccui.RichText:create()
	richText:setRichText(richContents)
	richText:setAnchorPoint(cc.p(0, 0.5))
	richText:setPosition(cc.p(10, self._imgTips:getContentSize().height - 10))
	richText:formatText()
	self._imgTips:setContentSize(cc.size(richText:getContentSize().width + 30, 40))
	self._imgTips:removeAllChildren()
	self._imgTips:addChild(richText)
	
	self:_onEventFuli()
end


function FundView:_updateList(ani)

	local data = FundHelper.getShowData(self._activityId)
	self._data = data
	if self._data then
		self._listView:resize(#data.list)
	end
	
	if ani then
		self._listView:setLocation(1)
		self._listView:playEnterEffect2(
			function()
			end
		)
	end
	
	local textStr = self._res.subtitle_txt
	if not data.maxFinish then
		data.maxFinish = Lang.get("lang_no_doing_tips")
	end
	local text = string.gsub(textStr,"%%d",data.maxFinish)
	self._textTip:setString(text)
end

function FundView:_jumpItem()
	
	local index = 1
	local data = self._data.list
	if not data then return end
	local lock = nil
	local reward = false
	for k, v in pairs(data) do
		if not v.lock then
			if not v.isReward1 then
				index = k
				reward = true
				break
			end
			if v.isBuy and not v.isReward2 then
				index = k
				reward = true
				break
			end
		else
			if not lock then
				lock = k
			end
		end
	end
	
	if not reward and not lock then
		index = 10
	else
		if index <= 1 then
			if lock then
				if lock > 5 then
					index = lock+1
				else
					index = lock - 1
				end
			end
		else
			index = index - 1
		end
	end
	
	if index <= 1 then
		index = 1
	end

	self._listView:setLocation(index)
end

function FundView:_onItemUpdate(item, index)

	local idx = (index+1)
	item:updateUI(self._data.list[idx],self._res)
end

function FundView:_onItemSelected(item, index)
end

function FundView:_onItemTouch(index, missonId)
end

--购买提示
function FundView:_buyPopule(type)
	if self._payNode and self._payNode.doPayOperation then
		self._payNode:doPayOperation()
	elseif self._payCfg then
		G_GameAgent:pay(self._payCfg.id, self._payCfg.my, self._payCfg.product_id, self._payCfg.name, self._payCfg.name, self._payCfg)
	end
end

--跳转仙玉购买
function FundView:_pricePopule()

	local title = Lang.get("lang_buy_draw_diamond_title")
	local content = Lang.get("lang_change_name_money_not_enough")
	local ShopConst = require("app.const.ShopConst")
	local PopupSystemAlert =
	require("app.ui.popup.PopupSystemAlert").new(title, content, function()
		local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
		WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_ACT_RECHARGE)
		--G_SceneManager:showScene("shop",ShopConst.FIX_TYPE_ID.CHONGZHI_DIANJUAN)
	end)
	PopupSystemAlert:setCheckBoxVisible(false)
	PopupSystemAlert:openWithAction()
end

function FundView:_onBtnBuyClick(sender, state)
	if state ~= nil and type(state) == "number" and not UIHelper.isClick(sender, state) then
		return
	end
	self:_buyPopule()
end

function FundView:_onBtnPeopleBuyClick(sender, data)
	local popup = require("app.scene.view.activity.fund.PopupFundPeople").new(self._activityId)
	popup:openWithAction()
end

function FundView:_onEventReward(id,message)
	
	if not self:isInShow() then
		return
	end
	if not message or not message.id then
		return
	end
	local id = message.id
	local awards = message.awards
	self._data = FundHelper.getShowData(self._activityId)
	for k, v in pairs(self._data.list) do
		if id == v.id then
			local items = self._listView:getItems()
			if items then
				for k, item in pairs(items) do
					if item:getId() == id then
						item:updateUI(v,self._res)
						break
					end
				end
			end
			break
		end
	end
	if awards then
		G_Prompt:showAwards(awards)
	end
end

function FundView:_onEventBuy(id,message)

	if not self:isInShow() then
		return 
	end
	self:_updateUI()
	self:_updateList()
end

function FundView:_onEventFuli()
	local red = FundHelper.haveFuliRewarRed(self._activityId)
	self._imgRed:setVisible(red)
end

function FundView:_onEventBrush()
	
	if not self:isInShow() then
		return
	end
	self:_initUI()
	self:_updateUI()
	self:_updateList(true)
end

function FundView:_onServerRecordChange()
	
	--if not self._isInShow then
	--	return
	--end
	G_UserData:getActivityFund():updateRecord()
	self:_updateUI()
end




return FundView