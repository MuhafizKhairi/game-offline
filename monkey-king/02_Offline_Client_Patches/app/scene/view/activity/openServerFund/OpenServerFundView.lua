--@Author:Conley

local EffectConst = require("app.const.EffectConst")
local ActivitySubView = require("app.scene.view.activity.ActivitySubView")
local OpenServerFundItemCell = import(".OpenServerFundItemCell")
local TabButtonGroup = require("app.utils.TabButtonGroup")
local UIHelper = require("yoka.utils.UIHelper")
local ActivityOpenServerFundConst = require("app.const.ActivityOpenServerFundConst")
local UserDataHelper = require("app.utils.UserDataHelper")
local OpenServerFundView = class("OpenServerFundView", ActivitySubView)
local RedPointHelper = require("app.data.RedPointHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local OpenServerFundHelper = require("app.scene.view.activity.openServerFund.OpenServerFundHelper")
local ScrollNum = require("app.scene.view.activity.openServerFund.ScrollNum")
local ImageLabel = require("app.scene.view.activity.openServerFund.ImageLabel")
local LangUtils = require("app.utils.LangUtils")

OpenServerFundView.FUND_TYPE_LIST = {
    ActivityOpenServerFundConst.FUND_TYPE_GROW,
    ActivityOpenServerFundConst.FUND_TYPE_SERVER_REWARD
}

local SPEC_NUM = {
    [6000] = "lv_txt_6000",
    [1000] = "lv_txt_10000",
    [19600] = "lv_txt_19600"
}

local NPC_DIALOGUE_RICH_TEXT_WIDTH = 330
local MAX_DIGIT_NUMBER = 4
--购买人数的数字位数

function OpenServerFundView:ctor(mainView, activityId)
    self._mainView = mainView
    self._activityId = activityId
    self._currGroup = G_UserData:getActivityOpenServerFund():getCurrGroup()
    local resource = {
        file = Path.getCSB("OpenServerFundView", "activity/openServerFund"),
        size = G_ResolutionManager:getDesignSize(),
        binding = {
            _commonBuy = {
                events = {{event = "touch", method = "_onBuyFund"}}
            },
            _btnServerBuy = {events = {{event = "touch", method = "_onBtnServerBuyClick"}}}
        }
    }
    OpenServerFundView.super.ctor(self, resource)
	if Lang.lang == Lang.CN then
		OpenServerFundView.super:onInitCsb()
	end
end

function OpenServerFundView:_pullData()
    local hasActivityServerData = G_UserData:getActivity():hasActivityData(self._activityId)
    if not hasActivityServerData then
        G_UserData:getActivity():pullActivityData(self._activityId)
    end
    return hasActivityServerData
end

function OpenServerFundView:onCreate()
    --设置按钮内容
	
	self._listItemSource:setTemplate(OpenServerFundItemCell)
	self._listItemSource:setCallback(handler(self, self._onItemUpdate), handler(self, self._onItemSelected))
	self._listItemSource:setCustomCallback(handler(self, self._onItemTouch))

    self._textGroup:setString(Lang.get("lang_server_fund_group", {num = self._currGroup}))
	UIHelper.adaptLabelContent3(self._textGroup,144,18)


    self._textTipMid = ImageLabel.new()
    self._nodeTipMid:addChild(self._textTipMid)
	UIHelper.adaptLabelContent(self._textTotalBuy,218,38,22)
    self:_initNum()
    
    UIHelper.adaptCommonImageAndWord(self._imagehasBuy)
	
	
	if not LangUtils.isInternational() then
		--国内版
		self._commonBuy:loadTextureNormal(Path.getCommonButtonImage("btn_guild_boss_tiaozhan"))
		self._commonBuy:loadTextureDisabled(Path.getFundRes("fund_adventure_btn_goumai3"))
		self._commonBuy:ignoreContentAdaptWithSize(true)
		self._bubble:setPositionX(self._commonBuy:getPositionX())
		self._payNode:setPositionY(self._commonBuy:getContentSize().height / 2 + 5)
	else
	end
	
	UIHelper.attachBtnPressAction(self._commonBuy)
	
	local size = self._commonBuy:getContentSize()
	self._payNode:setTouchSize(size.width,size.height)
end

function OpenServerFundView:_resetTextImages()
    OpenServerFundView.super._resetTextImages(self)
end

function OpenServerFundView:_initNum()
    for i = 1, 4 do
        self["_scrollNum" .. i] = ScrollNum.new()
        self["_nodeNum" .. i]:addChild(self["_scrollNum" .. i])
    end
end

function OpenServerFundView:_updateNum(num, anim)
    local nums = OpenServerFundHelper.splitNumber(num)
    for i = 1, 4 do
        if nums[i] then
            self["_scrollNum" .. i]:setNum(nums[i], anim)
        else
            self["_scrollNum" .. i]:setNum(0, anim)
        end
    end
end

function OpenServerFundView:onEnter()
    self._signalFundOpenServerInfo =
        G_SignalManager:add(
        SignalConst.EVENT_WELFARE_FUND_OPEN_SERVER_GET_INFO,
        handler(self, self._onEventWelfareFundOpenServerGetInfo)
    )
    self._signalFundGetReward =
        G_SignalManager:add(
        SignalConst.EVENT_WELFARE_FUND_OPEN_SERVER_GET_REWARD,
        handler(self, self._onEventWelfareFundOpenServerGetReward)
    )
    self._signalOpenServerUpdate =
        G_SignalManager:add(SignalConst.EVENT_FUND_OPEN_SERVER_NUM_UPDATE, handler(self, self._onServerRecordChange))
    self._signalRedPointUpdate =
        G_SignalManager:add(SignalConst.EVENT_RED_POINT_UPDATE, handler(self, self._onEventRedPointUpdate))
    self._signalFundServerBuy =
        G_SignalManager:add(SignalConst.EVENT_FUND_OPEN_SERVER_BUY_SUCCESS, handler(self, self._onEventOpenServerBuy))

    local hasServerData = self:_pullData()
    if hasServerData and G_UserData:getActivityOpenServerFund():isExpired() then
        G_UserData:getActivity():pullActivityData(self._activityId)
    end

    self:_refreshBuyFundView()
    self:_refreshFundPeopleView()

    self:_refreshListData(true)
    self:_refreshRedPoint()
end

function OpenServerFundView:onExit()
    self._signalFundOpenServerInfo:remove()
    self._signalFundOpenServerInfo = nil
    self._signalFundGetReward:remove()
    self._signalFundGetReward = nil
    self._signalOpenServerUpdate:remove()
    self._signalOpenServerUpdate = nil
    self._signalRedPointUpdate:remove()
    self._signalRedPointUpdate = nil
    self._signalFundServerBuy:remove()
    self._signalFundServerBuy = nil
end

function OpenServerFundView:_refreshRedPoint()
    local redPoint =
        G_UserData:getActivityOpenServerFund():hasRewardCanReceiveByFundType(
        ActivityOpenServerFundConst.FUND_TYPE_SERVER_REWARD
    )
    self._imageServerRed:setVisible(redPoint)
end

function OpenServerFundView:_onEventRedPointUpdate(event, funcId, param)
    if funcId ~= FunctionConst.FUNC_ACT_WELFARE then
        return
    end
    if not param or type(param) ~= "table" then
        return
    end
    local ActivityConst = require("app.const.ActivityConst")
    if param.actId == ActivityConst.ACT_ID_OPEN_SERVER_FUND then
        self:_refreshRedPoint()
    end
end

function OpenServerFundView:_onEventWelfareFundOpenServerGetInfo(event, id, message)
    --刷新列表
    logWarn("OpenServerFundView:_onEventWelfareFundOpenServerGetInfo")
    self:refreshData()
end

function OpenServerFundView:_onEventWelfareFundOpenServerGetReward(event, id, message)
    local fundId = message.id
    --领取的id

    self:_refreshListData()
    self:_refreshBuyFundView()

    if not self:isInShow() then --非当前显示的活动，不展示奖励
        return
    end

    --显示奖励弹窗
    local actOpenServerUnitData = G_UserData:getActivityOpenServerFund():getUnitDataById(fundId)
    if actOpenServerUnitData then
        local cfg = actOpenServerUnitData:getConfig()
        local awards = {
            {type = cfg.reward_type, value = cfg.reward_value, size = cfg.reward_size}
        }
        if awards then
            if cfg.fund_type == ActivityOpenServerFundConst.FUND_TYPE_GROW then
                -- local popupGet = require("app.ui.popup.PopupGetRewards").new()
                G_Prompt:showAwards(awards)
            elseif cfg.fund_type == ActivityOpenServerFundConst.FUND_TYPE_SERVER_REWARD then
                G_Prompt:showAwards(awards)
            end
        end
    end
end

function OpenServerFundView:_onServerRecordChange(event)
    --刷新全服奖励列表和购买人数
    self:_refreshListData()
    self:_refreshFundPeopleView(true)
end

function OpenServerFundView:_onGoRechargeBtnClick()
    local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
    WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_ACT_RECHARGE)
end

--刷新参与基金人数
function OpenServerFundView:_refreshFundPeopleView(anim)
    self:_updateNum(G_UserData:getActivityOpenServerFund():getFundNum(), anim)
end

function OpenServerFundView:_getListViewData(index)
    local currGroup = G_UserData:getActivityOpenServerFund():getCurrGroup()
    if self._currGroup ~= currGroup then
        self._anim = true
    -- G_EffectGfxMgr:createUIPlayGfx(
    --     self._textGroup,
    --     "effect_chengzhangriqitx",
    --     function()
    --     end
    -- )
    end
    self._currGroup = currGroup
    self._textGroup:setString(Lang.get("lang_server_fund_group", {num = self._currGroup}))
    UIHelper.adaptLabelContent3(self._textGroup,144,18)
	local config = OpenServerFundHelper.getGroupConfig(self._currGroup)
	local resParam = TypeConvertHelper.convert(config.pay_type, config.pay_value)
    local num = tonumber(config.txt)
    if SPEC_NUM[num] then
        self._textTipMid:setSpecialNum(Path.getWelfareRes(SPEC_NUM[num]))
    else
        self._textTipMid:setNum(num)
    end
    self._textTipMid:centerAlign()
	
	local hasBuy = G_UserData:getActivityOpenServerFund():isHasBuyCurrFund(self._currGroup)
	self._payNode:setVisible(not hasBuy)
	self._textBuy:setVisible(hasBuy)
	self._textBuy1:setVisible(hasBuy)
	
	if hasBuy then
		self._textBuy:setString(Lang.get("shop_btn_buyed"))
		self._textBuy1:setString(Lang.get("shop_btn_buyed"))
		self._textBuy:setColor(cc.c3b(0xff, 0xf7, 0xd2))
		self._textBuy1:setColor(cc.c3b(0x99, 0x4b, 0x09))
		self._textBuy:setPosition(cc.p(self._commonBuy:getContentSize().width/2,self._commonBuy:getContentSize().height/2 + 3))
		self._textBuy1:setPosition(cc.p(self._commonBuy:getContentSize().width/2,self._commonBuy:getContentSize().height/2 + 3))
		self._imageHasBuy1:setVisible(true)
		self._commonBuy:setVisible(false)
	else
		self._payNode:updateUI(config.pay_value,26,cc.c3b(0x99, 0x4b, 0x09))
		self._payNode:enableOutline(cc.c3b(0xff, 0xf7, 0xd2),26)
		if not LangUtils.isInternational() then
			self._payNode:setPosition(cc.p(self._commonBuy:getContentSize().width/2+2,self._commonBuy:getContentSize().height/2 + 5))
		else
			self._payNode:setPosition(cc.p(self._commonBuy:getContentSize().width/2+2,self._commonBuy:getContentSize().height/2))
		end
		self._imageHasBuy1:setVisible(false)
		self._commonBuy:setVisible(true)
	end
    self:_layoutTipText()
    local fundType = OpenServerFundView.FUND_TYPE_LIST[index]
    return G_UserData:getActivityOpenServerFund():getUnitDataListByFundType(fundType, self._currGroup)
end

function OpenServerFundView:_onEventOpenServerBuy(id)
    G_Prompt:showTip(Lang.get("lang_server_fund_buy_success"))
end

function OpenServerFundView:_refreshListView(listView, itemList, jump)
    if self._anim then
        local lineCount = #itemList
        listView:resize(lineCount)
        self:_gotoFirstCanGet(itemList, listView)
        listView:playEnterEffect2(
            function()
            end
        )
        self._anim = false
    else
        local lineCount = #itemList
        listView:resize(lineCount)
        if jump then
            self:_gotoFirstCanGet(itemList, listView)
        end
    end
end

function OpenServerFundView:_gotoFirstCanGet(itemList, listView)
    local index = 1
    for i = 1, #itemList do
        if not itemList[i]:isHasReceive() then
            index = i
            break
        end
    end
    listView:setLocation(index)
end

function OpenServerFundView:_getListDatas()
    return self._listDatas
end

function OpenServerFundView:_onItemUpdate(item, index)
    local itemList = self:_getListDatas()
    local itemData = itemList[index + 1]
    item:updateUI(itemData, self._currGroup)
end

function OpenServerFundView:_onItemSelected(item, index)
    logWarn("OpenServerFundView:_onItemSelected ")
end

function OpenServerFundView:_onItemTouch(index, itemPos)
end

function OpenServerFundView:_refreshListData(jump)
    local listViewData = self:_getListViewData(1)
    self._listDatas = listViewData
    self:_refreshListView(self._listItemSource, listViewData, jump)
end

function OpenServerFundView:refreshData()
    self:_refreshListData()

    self:_refreshFundPeopleView(true)
    self:_refreshBuyFundView()
end

function OpenServerFundView:_onBuyFund(sender, state)
    if state ~= nil and type(state) == "number" and not UIHelper.isClick(sender, state) then
        return
    end
    --已经购买
    if G_UserData:getActivityOpenServerFund():isHasBuyCurrFund(self._currGroup) then
        G_Prompt:showTip(Lang.get("lang_server_fund_had_buy"))
        return
    end
    if self._payNode and self._payNode.doPayOperation then
        self._payNode:doPayOperation()
    end
end

function OpenServerFundView:_refreshBuyFundView()
    local hasBuy = G_UserData:getActivityOpenServerFund():isHasBuyCurrFund(self._currGroup)
	local config = OpenServerFundHelper.getGroupConfig(self._currGroup)
	
	self._payNode:setVisible(not hasBuy )
	self._bubble:setVisible(not hasBuy)
	self._commonBuy:setEnabled(not hasBuy)
	self._textBuy:setVisible(hasBuy)
	self._textBuy1:setVisible(hasBuy)
	
	if hasBuy then
		self._textBuy:setString(Lang.get("shop_btn_buyed"))
		self._textBuy1:setString(Lang.get("shop_btn_buyed"))
		self._textBuy:setColor(cc.c3b(0xff, 0xf7, 0xd2))
		self._textBuy1:setColor(cc.c3b(0x99, 0x4b, 0x09))
		self._imageHasBuy1:setVisible(true)
		self._commonBuy:setVisible(false)
	else

		local itemParam = require("app.utils.TypeConvertHelper").convert(config.pay_type, config.pay_value)
		self._payNode:updateUI(config.pay_value,26,cc.c3b(0x99, 0x4b, 0x09))
		self._payNode:enableOutline(cc.c3b(0xff, 0xf7, 0xd2))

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
		self._imageHasBuy1:setVisible(false)
		self._commonBuy:setVisible(true)
	end
end

function OpenServerFundView:_onBtnServerBuyClick()
    local popup = require("app.scene.view.activity.openServerFund.PopupServerFund").new()
    popup:openWithAction()
end

function OpenServerFundView:_layoutTipText()
    local midPosx = self._nodeTipMid:getPositionX()
    local width = self._textTipMid:getWidth()
    self._textTipLeft:setPositionX(midPosx - width * 0.5)
    self._textTipRight:setPositionX(midPosx + width * 0.5)
end

function OpenServerFundView:playListFadeOut(callback)
    local items = self._listItemSource:getItems()
    for _, item in ipairs(items) do
        item:fadeOut(1)
    end
    local delay = cc.DelayTime:create(1)
    local callfunc = cc.CallFunc:create(callback)
    local sequence = cc.Sequence:create(delay, callfunc)
    self:runAction(sequence)
end

function OpenServerFundView:playListFadeIn()
    local items = self._listItemSource:getItems()
    for i, item in ipairs(items) do
        item:fadeIn(0.2 + 0.06 * i)
    end
end

return OpenServerFundView
