--- author:Nil
--- date: 2022-01-12 11:03:27
--- des: 活动商店

local ViewBase = require("app.ui.ViewBase")
local ActivityShopView = class("ActivityShopView", ViewBase)
local ShopTabItem = require("app.scene.view.shop.ShopTabItem")
local ShopDataHelper = require("app.utils.data.ShopDataHelper")
local ShopHelper = require("app.scene.view.shop.ShopHelper")
local UIHelper = require("yoka.utils.UIHelper")
local ShopConst = require("app.const.ShopConst")
local ShopConfig = require("app.config.shop")
local ActivityShopHelper = require("app.scene.view.activityShop.ActivityShopHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local UserDataHelper = require("app.utils.UserDataHelper")
local DataConst = require("app.const.DataConst")
local TopBarStyleConst = require("app.const.TopBarStyleConst")

function ActivityShopView:ctor(shopId, topBarId, subIndex)
	self._shopId = shopId
	self._topBarId = topBarId
	self._subIndex = subIndex or 1
	if shopId == ShopConst.SHOP_GACHA_HERO_SHOP then
		self._subIndex = 2
	end
	self._confg = ShopConfig.get(shopId)
	self._itemNum = 4
	local resource = {
		file = Path.getCSB("ActivityShopView", "activityShop"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
		}
	}
	ActivityShopView.super.ctor(self, resource)
end

function ActivityShopView:onCreate()
	self._topbarBase:setTitle(self._confg.shop_name)
	self._btnTransform:setVisible(false)
	self._allItemList = ActivityShopHelper.getShopItemList(self._shopId)
	UIHelper.attachBtnPressAction(self._btnTransform)
	self:_initTab()
	self:_initListView()

	--记录一下代金券数量
	self._vouchersNum = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_VOUCHERS)

	if self._shopId ~= ShopConst.SHOP_GACHA_HERO_SHOP then
		if G_TopLevelNode._hongmengWaterMarkNode then
			G_TopLevelNode._hongmengWaterMarkNode:setVisible(false)
		else
			G_TopLevelNode._hongmengWaterMarkNode = display.newNode()
			G_TopLevelNode._root:addChild(G_TopLevelNode._hongmengWaterMarkNode)
		end
	end
	if self._shopId == ShopConst.SHOP_HORSE_SPRING_FESTIVAL then
		self._topbarBase:setBtnBackRes(Path.getEliteStageRes("FB-jingying_titlefanhui"))
	end
end

function ActivityShopView:_initTab()
	local leftList = ActivityShopHelper.getShopTab(self._shopId)
	local params = {
		template = ShopTabItem,
		datas = leftList,
		selectCallback = handler(self, self.onEventTabSelect),
		contentSize = cc.size(115, 534),
		offset = -5
	}
	self._tabListView1:recreatTabs(params)
	self._tabListView1:setSelectByIndex(self._subIndex)
end

function ActivityShopView:_initListView()
	self._scrollViewParam = {
		template = require("app.scene.view.shop.ShopViewItemCell2"),
		updateFunc = handler(self, self._onItemUpdate),
		scrollFunc = handler(self, self._onItemScroll)
	}
	local TabScrollView = require("app.utils.TabScrollView")
	self._tabListView = TabScrollView.new(self._listViewTab, self._scrollViewParam)
end

function ActivityShopView:onEventTabSelect(index)
	if self._subIndex == index then
		return
	end
	self._subIndex = index

	if self._shopId == ShopConst.SHOP_FISHING then
		if index == 1 then
			self._topbarBase:updateUI(TopBarStyleConst.STYLE_FISHING_SHOP1)
		else
			self._topbarBase:updateUI(TopBarStyleConst.STYLE_FISHING_SHOP2)
		end
	end

	self:_updateView()
	-- self:playCoverEffect(true)
	self:playEnterEffect()
end

function ActivityShopView:onEnter()
	self._topbarBase:updateUI(self._topBarId)
	self:_updateView()
	self:playCoverEffect(true)
	self:playEnterEffect()
	self._tabListView1:setPositionY(650)
	local move = cc.EaseExponentialOut:create(cc.MoveTo:create(ShopConst.TAG_MOVE_TIME, cc.p(30, 50)))
	local action = cc.Sequence:create(cc.DelayTime:create(ShopConst.TAG_MOVE_DELAY), move)
	self._tabListView1:stopAllActions()
	self._tabListView1:runAction(action)
	
	G_SignalManager:beginCache(self.__cname)
		G_SignalManager:add(SignalConst.EVENT_BUY_ITEM, handler(self, self._onEventShopBuy))
		G_SignalManager:add(SignalConst.EVENT_SHOP_INFO_NTF, handler(self, self._onEventShopInfoNTF))
		G_SignalManager:add(SignalConst.EVENT_RECHARGE_NOTICE, handler(self, self._onEventRechargeNotice))
		G_SignalManager:add(SignalConst.EVENT_COMMON_ZERO_NOTICE, handler(self, self._onEventCommonZeroNotice))
	G_SignalManager:endCache()
end

function ActivityShopView:_updateView()
	--print("ActivityShopView:_updateView")
	--print(debug.traceback())
	self._itemList = self._allItemList[self._subIndex]
	local dataCount = #self._itemList
	self._rowNum = math.ceil(dataCount / self._itemNum)
	self._tabListView:updateListView(self._subIndex, self._rowNum, self._scrollViewParam)
	self:_updateRedPoint()
end

function ActivityShopView:onExit()
	G_SignalManager:removeCache(self.__cname)
end

function ActivityShopView:_onItemScroll(sender, type)
end

function ActivityShopView:_onItemUpdate(item, index)
	local startIndex = index * self._itemNum
	if self._itemList and ShopDataHelper.getListCount(self._itemList) > 0 then
		local itemLine = {}
		for i = 1, self._itemNum do
			local itemData = ShopDataHelper.getItemByIndex(self._itemList, startIndex + i)
			if itemData then
				table.insert(itemLine, itemData)
			end
		end
		if item then
			item:update(index, itemLine)
		end
	end
end

function ActivityShopView:_onEventShopBuy(id, message)
	local award = rawget(message, "awards") or {}
	local shopId = rawget(message, "shop_id")
    --直接使用
    local type = ShopHelper.getTypeById(shopId)
    if type == ShopConst.TYPE.CHARGE_SHOP then
        local shop_active = require("app.config.shop_active")
        local goods = rawget(message, "goods_id")
        local activeCfg = goods and shop_active.get(goods) or nil
        local direct_use = activeCfg and activeCfg.direct_use or 0
        if direct_use == 1 then
            local itemId = activeCfg.value
            local num = rawget(message, "buy_count") or 1
            local itemCfg = require("app.config.item").get(itemId)
            local haveNum = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, itemId)
            if itemCfg and itemCfg.item_type == 1 and haveNum > 0 then
                G_UserData:getItems():c2sUseItem(itemId, math.min(num, haveNum), 0, 0)
            else
                G_Prompt:showAwards(award)
            end
		else
			G_Prompt:showAwards(award)
        end
	else
		G_Prompt:showAwards(award)
    end
	
	local shop_id = rawget(message,"shop_id")
	local goods_id = rawget(message,"goods_id")
	self:_updateItem(shop_id,goods_id)
end

function ActivityShopView:playCoverEffect(bAction)
	if bAction then
		self._cover:setPosition(cc.p(700, ShopConst.COVER_Y))
		local move1 = cc.MoveBy:create(ShopConst.COVER_DOWN_TIME, cc.p(0, ShopConst.COVER_DOWN_Y))
		local move2 = cc.MoveBy:create(ShopConst.COVER_UP_TIME, cc.p(0, ShopConst.COVER_UP_Y))
		self._cover:stopAllActions()
		self._cover:runAction(cc.Sequence:create(move1, move2))
	else
		self._cover:setPosition(cc.p(10000, 10000))
	end
end

function ActivityShopView:playEnterEffect()
	local chooseView = self._tabListView:getListView(self._subIndex)
	chooseView:playEnterEffect(nil, nil, ShopConst.TAG_CELL_DELAY)
end

-- 获取商店信息回调，用于直购后刷新
function ActivityShopView:_onEventShopInfoNTF(event, shopId, goodInfo)
	if shopId and shopId ~= self._shopId then
		return
	end
	self._allItemList = ActivityShopHelper.getShopItemList(self._shopId)
	self:_updateView()
end

function ActivityShopView:_onEventRechargeNotice(event,id,message)
	local goods_id = rawget(message,"goods_id")
	local shop_id = rawget(message,"shop_id")
	local vouchersNum = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_VOUCHERS)
	--代金券从用光的时候，需刷新全部
	if goods_id and vouchersNum == self._vouchersNum then
		self:_updateItem(shop_id,goods_id)
	else
		self:_updateView()
	end
	self._vouchersNum = vouchersNum
end

function ActivityShopView:_onEventCommonZeroNotice(event, hour)
	local TimeConst = require("app.const.TimeConst")
	if hour ~= TimeConst.RESET_TIME_24 then
		return
	end
	
	local actions = {}
	actions[#actions + 1] = cc.DelayTime:create(1)
	actions[#actions + 1] =  cc.CallFunc:create(function()
		self:_updateView()
	end)
	self:runAction(cc.Sequence:create(actions))
end

function ActivityShopView:_updateRedPoint()
	for index, tabList in ipairs(self._allItemList) do
		self._tabListView1:setRedPointByTabIndex(index, false)
		for i, v in ipairs(tabList) do
			if ActivityShopHelper.hasRedPointShopItem(v) then
				self._tabListView1:setRedPointByTabIndex(index, true)
				break
			end
		end
	end
	local allCells = self._tabListView:getAllCells()
	for i, cellNode in ipairs(allCells or {}) do
		cellNode:updateRedPoint()
	end
end

function ActivityShopView:_updateItem(shopId,goodId)
	local allCells = self._tabListView:getAllCells()
	for i, cellNode in ipairs(allCells or {}) do
		cellNode:updateItemBuySuccess(shopId,goodId)
	end
	self:_updateRedPoint()
end

return ActivityShopView
