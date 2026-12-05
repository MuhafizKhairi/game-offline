local ActivitySubView = require("app.scene.view.activity.ActivitySubView")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local DataConst = require("app.const.DataConst")
local MonthlyCardView = class("MonthlyCardView", ActivitySubView)
local MonthCardHelper = require("app.scene.view.activity.monthlycard.MonthCardHelper")
local UIHelper = require("yoka.utils.UIHelper")
local MonthlyCardItem = require("app.scene.view.activity.monthlycard.MonthlyCardItem")
local MonthlyCardConst = require("app.const.MonthlyCardConst")

local MAX_ITEM = 3
local HERO_RYE = 1506

function MonthlyCardView:ctor(mainView, activityId)
	self._mainView = mainView
	self._activityId = activityId
	--self._textTitle = nil
	self._fileNode1 = nil
	self._fileNode2 = nil
	self._cardNodeList = {}
	self._cardDataList = G_UserData:getActivityMonthCard():getMonthCardCfgList()
	self._reqSequence = nil
	--支付请求的记号
	local resource = {
		file = Path.getCSB("MonthlyCardView", "activity/monthlycard"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
			_btnBuyAndGet = {events = {{event = "touch", method = "_onBtnClick"}}},
			_btnFree = {events = {{event = "touch", method = "_onBtnFreeClick"}}}
		}
	}
	MonthlyCardView.super.ctor(self, resource)
end

function MonthlyCardView:_pullData()
	local hasActivityServerData = G_UserData:getActivity():hasActivityData(self._activityId)
	if not hasActivityServerData then
		G_UserData:getActivity():pullActivityData(self._activityId)
	end
	return hasActivityServerData
end

function MonthlyCardView:onCreate()
	self._panelFree:setVisible(true)
	UIHelper.attachBtnPressAction(self._btnBuyAndGet)
	-- self._payRes:setFontSize(24)
	-- self._payRes:setCountColor(Colors.getConfigColor("c1"))
	-- self._payRes:setFontName(Path.getSpecialFont())
	-- self._payRes:setTextCountPosY(13)
	local size = self._btnBuyAndGet:getContentSize()
	self._payNode:setTouchSize(size.width,size.height)
	self._heroAvatar:updateUI(HERO_RYE)
	local resList = MonthCardHelper.getMonthCardResList()
	for i = 1, #resList do
		self["_card" .. i] = MonthlyCardItem.new(self["_cardNode" .. i], i)
		self["_card" .. i]:updateUI(resList[i])
		--
		if i ~= 1 then
			self["_card" .. i]:setBgVisible(false)
			self["_card" .. i]:setTextBubbleVisible(false)
		end
	end
	local monthCard = MonthCardHelper.getMonthCard()
	local text = UIHelper.createAdaptRichTextWithString(Lang.get("lang_month_card_content_ex", {total = monthCard.txt1, size = monthCard.txt, num = monthCard.txt2,num1 = 31*monthCard.reward4_size})
		,24,470,60)
	text:setHorizontalAlignment(cc.TEXT_ALIGNMENT_RIGHT)
	text:setAnchorPoint(cc.p(1, 1))
	self._nodeRich:addChild(text)

	self._textDes:setString(Lang.get("lang_month_card_3", {day = monthCard.day}))
	local width = self._textDes:getContentSize().width
	self._imageTextBg:setContentSize(cc.size(width + 14, 46))
	self._textDes:setPositionX(self._imageTextBg:getContentSize().width/2)
	
    UIHelper.adaptCommonImageAndWord(self._imageHadGet)
	
	self._textFree:setString(Lang.get("lang_free_active_txt"))
	UIHelper.adaptCommonImageAndWord(self._btnFree)
end

function MonthlyCardView:onEnter()
	G_SignalManager:beginCache(self.__cname)
	G_SignalManager:add(
		SignalConst.EVENT_WELFARE_MONTH_CARD_GET_REWARD,
		handler(self, self._onEventWelfareMonthCardGetReward)
	)
	G_SignalManager:add(SignalConst.EVENT_RECHARGE_GET_INFO, handler(self, self._onEventRechargeGetInfo))
	G_SignalManager:add(SignalConst.EVENT_MONTHCARD_BUY_SUCCESS, handler(self, self._onEventMonthCardBuySuccess))
	G_SignalManager:add(SignalConst.EVENT_FANTASY_MONTHCARD_ACTIVE_SUCCESS, handler(self, self._onEventFreeMonthCardBuySuccess))
	
	
	G_SignalManager:endCache()

	local hasServerData = self:_pullData()
	if hasServerData and G_UserData:getActivityMonthCard():isExpired() then
		G_UserData:getActivity():pullActivityData(self._activityId)
	end

	if hasServerData then
		self:refreshCardInfo()
	
	end
end

function MonthlyCardView:onExit()
	G_SignalManager:removeCache(self.__cname)
end

function MonthlyCardView:enterModule()
	self:_playEnter()
end

function MonthlyCardView:_onEventWelfareMonthCardGetReward(event, id, message)
	local awards = rawget(message, "reward")
	if awards then
		G_Prompt:showAwards(awards)
	end
end

function MonthlyCardView:_onEventRechargeGetInfo(event, id, message)
	--购买月卡后刷新
	self:refreshCardInfo()

end

function MonthlyCardView:_onEventRechargeNotice(event, id, message)
	if not self._reqSequence or self._reqSequence ~= message.product_id then
		--不是购买月卡的支付通知
		return
	end
	self._reqSequence = nil
end

function MonthlyCardView:_onEventMonthCardBuySuccess(id, reward)
	if reward and #reward > 0 then
		local popup = require("app.ui.popup.PopupGetRewards").new()
		popup:showRewards(reward)
	end

end

function MonthlyCardView:_onEventFreeMonthCardBuySuccess(id, reward)
	if reward and #reward > 0 then
		local popup = require("app.ui.popup.PopupGetRewards").new()
		popup:showRewards(reward)
	end
	G_Prompt:showTip(Lang.get("lang_fantasy_month_free_active_txt"))
	self:refreshCardInfo()
end


function MonthlyCardView:refreshCardInfo()
	self._btnBuyAndGet:setContentSize(cc.size(160,52))
	local payPrice = MonthCardHelper.getMothCardPayPrice()
	local itemParam = require("app.utils.TypeConvertHelper").convert(payPrice.type, payPrice.value)
	self._payNode:setVisible(true)
	if self._payNode.setTouchEnabled then
		self._payNode:setTouchEnabled(true)
	end
	self._payNode:updateUI(payPrice.value,24,cc.c3b(153,75,9))
	
	--self._textPayPrice:setString(itemParam.price)
	
	--self._imagePayIcon:loadTexture(itemParam.res_mini)
	
	local size = self._btnBuyAndGet:getContentSize()
	local hasBuy = G_UserData:getActivityMonthCard():hasBuyCard()
	self._btnEffect:removeAllChildren()
	if hasBuy then
		local monthCard = MonthCardHelper.getMonthCard()
		local monthData = G_UserData:getActivityMonthCard():getMonthCardDataById(monthCard.id)
		self._textRemainDay:setString(Lang.get("lang_month_card_valid_day", {day = monthData:getRemainDay()}))
		UIHelper.adaptLabelContent3(self._textRemainDay,388)
		if monthData:isCanReceive() then
			logWarn("MonthlyCardView:refreshCardInfo")
			--G_EffectGfxMgr:createUIPlayGfx(self._btnEffect, "effect_fulianniu")
			self._textGet:setString(Lang.get("lang_rebel_reward_btn_get"))
			self._btnBuyAndGet:setVisible(true)
			self._imageHadGet:setVisible(false)
			
			self._textGet:setVisible(true)
			self._payRes:setVisible(false)
			self._payNode:setVisible(false)
			if self._payNode.setTouchEnabled then
				self._payNode:setTouchEnabled(false)
			end
		elseif monthData:getRemainDay() < MonthlyCardConst.CAN_RENEW_DAY then
			self._textPayTip:setString(Lang.get("lang_month_card_renew"))
			self._imageHadGet:setVisible(false)
			self._btnBuyAndGet:setVisible(true)
			self._textGet:setVisible(false)
			self._payRes:setVisible(true)
			self._payNode:setVisible(true)
			if self._payNode.setTouchEnabled then
				self._payNode:setTouchEnabled(true)
			end
		else
			self._textGet:setString(Lang.get("common_btn_had_get_award"))
			self._btnBuyAndGet:setVisible(false)
			self._imageHadGet:setVisible(true)
			
			self._textGet:setVisible(true)
			self._payRes:setVisible(false)
			self._payNode:setVisible(false)
			if self._payNode.setTouchEnabled then
				self._payNode:setTouchEnabled(false)
			end
		end
		self._imageRemain:setVisible(true)
		self._bubble:setVisible(false)
	else
		self._imageHadGet:setVisible(false)
		self._btnBuyAndGet:setVisible(true)
		self._imageRemain:setVisible(false)
		self._textGet:setVisible(false)
		self._payRes:setVisible(true)
		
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
		richText:setPosition(cc.p(10, self._bubble:getContentSize().height - 10))
		richText:formatText()
		self._bubble:setContentSize(cc.size(richText:getContentSize().width + 20, 40))
		self._bubble:removeAllChildren()
		self._bubble:addChild(richText)	
		self._bubble:setVisible(true)
	end
	
	self._payRes:setPositionX(self._btnBuyAndGet:getContentSize().width / 2)
	self._textGet:setPositionX(self._btnBuyAndGet:getContentSize().width / 2)
	--local totalW = self._textPayTip:getContentSize().width + self._textPayPrice:getContentSize().width + self._imagePayIcon:getContentSize().width + 5
	--self._textPayPrice:setPositionX(0)
	--self._imagePayIcon:setPositionX(self._textPayPrice:getPositionX() + self._textPayPrice:getContentSize().width + 2.5)
	--self._textPayTip:setPositionX(self._imagePayIcon:getPositionX() + self._imagePayIcon:getContentSize().width + 2.5)

	--if totalW > 140 then
		--self._payRes:setScale(140/totalW)
	--end
	self:_checkGetFree()
end

function MonthlyCardView:_onBtnClick(sender, data)
	local monthCard = MonthCardHelper.getMonthCard()
	local hasBuy = G_UserData:getActivityMonthCard():hasBuyCard()
	if hasBuy then
		local monthCard = MonthCardHelper.getMonthCard()
		local monthData = G_UserData:getActivityMonthCard():getMonthCardDataById(monthCard.id)
		if monthData:isCanReceive() then
			G_UserData:getActivityMonthCard():c2sUseMonthlyCard(monthCard.id)
			return
		elseif monthData:getRemainDay() >= MonthlyCardConst.CAN_RENEW_DAY then
			return
		end
	else
		--local payPrice = MonthCardHelper.getMothCardPayPrice()
		--local payConfig = require("app.config.pay").get(payPrice.value)
		--assert(payConfig, "[MonthlyCardView] can't find id in pay config. id = " .. payPrice.value)
		--G_GameAgent:pay(payConfig.id, payConfig.my, payConfig.product_id, payConfig.name, payConfig.name)
	end
	
	
	--local UserDataHelper = require("app.utils.UserDataHelper")
	--local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	--local hasNum = UserDataHelper.getNumByTypeAndValue(monthCard.pay_type, monthCard.pay_value)
	--if hasNum >= monthCard.pay_size then
		--local PopupSystemAlert =
			--require("app.ui.popup.PopupCancelOk").new(
			--Lang.get("lang_month_card_buy_title"),
			--Lang.get(
				--"lang_month_card_buy_content",
				--{
					--size = monthCard.pay_size
				--}
			--),
			--function()
				--G_UserData:getActivityMonthCard():c2sBuyMonthCard(monthCard.id)
			--end
		--)
		--PopupSystemAlert:setCancelText(Lang.get("common_btn_name_cancel"))
		--PopupSystemAlert:setOkText(Lang.get("common_btn_name_confirm"))
		--PopupSystemAlert:openWithAction()
	--else
		--WayFuncDataHelper.gotoWay(monthCard.pay_type, monthCard.pay_value)
	--end
end

function MonthlyCardView:_playEnter()
	self:_enterAnim(self._nodeUI, MonthlyCardConst.UI_RIGHT_DIS)
	self:_enterAnim(self._nodeMid, -MonthlyCardConst.UI_LEFT_DIS)
end

function MonthlyCardView:_enterAnim(node, offset)
	local startPos = cc.p(node:getPosition())
	local srcPos = cc.p(startPos.x + offset, startPos.y)
	node:setPosition(srcPos)
	local move = cc.MoveTo:create(1, startPos)
	node:runAction(cc.EaseExponentialOut:create(move))
end


function MonthlyCardView:_onBtnFreeClick()
	local monthCard = MonthCardHelper.getMonthCard()
	
	G_UserData:getFantasySerData():c2sMonthCardActivate(monthCard.id)
end

function MonthlyCardView:_checkGetFree()
	
	local isFantasy = G_UserData:getBase():isFantasy_server()
	if not isFantasy then
		self._panelFree:setVisible(false)
		return 
	end
	
	local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
	local monthActive =  G_UserData:getFantasySerData():getMonthCardActive()
	local openDay = G_UserData:getBase():getOpenServerDayNum()
	local openServerTime = G_UserData:getBase():getServer_open_time()	-- 开服时间
	local openDate = os.date("*t",openServerTime)
	local day = FantasyHelper.getMonthFreeDay()
	-- 开服当前04:00:01
	local openResetTime = os.time({year = openDate.year,month = openDate.month,day = openDate.day,hour = 4,min = 0,sec = 0})
	local endTime = openResetTime + (day - 1) * 86400
	
	local timeStr = Lang.get("lang_fish_time_remain") .. ": " .. G_ServerTime:getLeftTimeDayAndHour(endTime)
	
	self._txtLeftTime:setString(timeStr)
	
	local show = endTime > G_ServerTime:getTime() and not monthActive
	self._panelFree:setVisible(show)
	
	if show then
		self._bubble:setVisible(false)
	end
	
	
end



return MonthlyCardView
