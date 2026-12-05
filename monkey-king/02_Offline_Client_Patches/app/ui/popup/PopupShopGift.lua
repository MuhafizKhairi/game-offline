--- author:liushiyin
--- date: 2020-01-09 14:53:06
--- des: #des#
local PopupRootAction = require("app.ui.popup.PopupRootAction")
-- local PopupBuyBase = require("app.ui.popup.PopupBuyBase")
local PopupShopGift = class("PopupShopGift", PopupRootAction)
local CommonBigItem = require("app.scene.view.package.CommonBigItem")
local DropHelper = require("app.utils.DropHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local ShopHelper = require("app.scene.view.shop.ShopHelper")
local PopupShopGiftCell = require("app.ui.popup.PopupShopGiftCell")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local UserDataHelper = require("app.utils.UserDataHelper")
local UIHelper = require("yoka.utils.UIHelper")
local ShopConst = require("app.const.ShopConst")
local DataConst = require("app.const.DataConst")
PopupShopGift.TYPE_SHOP = 1
PopupShopGift.TYPE_BAG = 2

local MAX_ITEMS = 3
local ITEM_NAME_LEN = 3
local DESC_WDITH = 528.00
local LINE_FONT_SIZE = 23

function PopupShopGift:ctor(info, type, isFromAssistant)
	self._info = info
	self._type = type
	self._useNum = 1
	self._dropList = {}
	self._isFromAssistant = isFromAssistant
	local resource = {
		file = Path.getCSB("PopupShopGift", "popup"),
		binding = {
			_btnOk = {
				events = {{event = "touch", method = "_onBtnOKClicked"}}
			},
			_btnCancel = {
				events = {{event = "touch", method = "_onBtnCloseClicked"}}
			},
			_btnClose = {
				events = {{event = "touch", method = "close"}}
			},
			_btnFastBuy = {
				events = {{event = "touch", method = "_onFastBuyClick"}}
			}
		}
	}
	PopupShopGift.super.ctor(self, resource)
end

function PopupShopGift:onCreate()
	-- self._itemIcon = CommonBigItem.new(self._itemNode)
	-- self._itemIcon:setNumVisible(false)
	-- self._commonNodeBk:setTitle(Lang.get("lang_popup_gift_title"))
	-- self._commonNodeBk:addCloseEventListener(handler(self, self._onBtnCloseClicked))
	
	self._payNode:setTouchEnabled(false)
	self._selectNumNode:setCallBack(handler(self, self._onNumSelect))
	self._selectNumNode:setMaxLimit(self._info.restBuyCount or 999)
	self._selectNumNode:setLimitTip(Lang.get("common_buy_twice_not_enought_text"))
	self._textTitle:setString(Lang.get("lang_popup_gift_title"))
	self._textPrice:setString(Lang.get("lang_popup_shop_gift_price"))
	self._totalDt = 0

	if self._isFromAssistant then
		self._btnOk:setString(Lang.get("common_btn_name_confirm"))
	else
		self._btnOk:setString(Lang.get("lang_popup_gift_btn_" .. self._type))
	end


	self._btnCancel:setString(Lang.get("common_btn_name_cancel"))

	local paramSource = {}
	paramSource.tableCellSizeForIndex = function(obj, index)
		return self:_getCellSize(index)
	end
	self._listView:setTemplate(PopupShopGiftCell, paramSource)
	self._listView:setCallback(handler(self, self._onItemUpdate), handler(self, self._onItemSelected))
	self._listView:setCustomCallback(handler(self, self._onItemTouch))
	
	if not Lang.isLangChinese() then
		self._listView:setContentSize(cc.size(self._listView:getContentSize().width,170))
	end
	
	self._initViewSize = self._listView:getContentSize()
	self._orginPriceY = self._nodePrice:getPositionY()
	self._orginFreeY = self._textFree:getPositionY()
	self._orginlistBgY = self._listBg:getPositionY()
	self._listViewY = self._listView:getPositionY()
	self._textDescTitleY = self._textDescTitle:getPositionY()
	-- self._initLinePosY = self._nodeLine:getPositionY()
	self:setCloseWithAction(false)
	UIHelper.adaptLabelContent3(self._textDescTitle,390)

	self:_initFastBuy()
end

function PopupShopGift:_onNumSelect(num,isAdd)
	--免费
	-- if type(self._itemTemplate.cost) ~= "table" then
	-- 	self._selectNumNode:setAmount(self._useNum)
	-- 	return
	-- end
	logDebug("_onNumSelect :" .. num)
	local lastNum = self._useNum or 1
	self._useNum = num
	-- self._textCostFree:setVisible(false)
	-- self._costResInfo1:setVisible(true)
	local cost = self._info.cost[1]
	self._resPrice:updateUI(cost.type, cost.value, cost.priceSize * self._useNum)
	if self._useNum == self._selectNumNode:getMaxLimit() and lastNum >= self._selectNumNode:getMaxLimit() then--self._info.restBuyCount
		-- local restBuyCount = self._info.restBuyCount
		-- if self._itemTemplate.banType ~= 0 and restBuyCount and restBuyCount > 0 then
		-- 	if not self._isFirstLimit then
		-- 		G_Prompt:showTip(Lang.get("common_buy_twice_not_enought_text"))
		-- 	end
		-- else
		-- 	if not self._isFirstLimit then
		-- 		G_Prompt:showTip(Lang.get("common_buy_twice_limit_text"))
		-- 	end
		-- end
		-- self._isFirstLimit = false
		G_Prompt:showTip(Lang.get("common_buy_twice_limit_text"))
		self._useNum = self._selectNumNode:getMaxLimit()
	else

	end
	self._selectNumNode:setAmount(self._useNum)
end


function PopupShopGift:onEnter()
	self._dropList = {}
	self._signalCacheKey = self.__cname .. "_" .. tostring(self._randomKey or math.random(100000))
	G_SignalManager:beginCache(self._signalCacheKey)
        G_SignalManager:add(SignalConst.EVENT_CLOSE_WAY_GUILDER, handler(self, self._onEventCloseWayGuilder))
	G_SignalManager:endCache()
	self:scheduleUpdateWithPriorityLua(handler(self, self._update), 0)
	if self._type == PopupShopGift.TYPE_SHOP then
		local restBuyCount = self._info.restBuyCount
		local fixIcon = rawget(self._info,"fixIcon")
		if fixIcon then
			self._itemNode:updateUI(fixIcon.type, fixIcon.value, self._info.icon.size)
		else
			self._itemNode:updateUI(self._info.icon.type, self._info.icon.value, self._info.icon.size)
		end
		self._itemNode:setImageBgVisible(false)
		
		-- self._itemIcon:updateUI(self._info.icon)
		local itemParam = self._itemNode:getItemParams()
		if itemParam then
			self._textName:setString(itemParam.name or "")
			if itemParam.color and itemParam.color ~= 0 then
				self._textName:setColor(Colors.getColor(itemParam.color, true))
			end
		end
		
		UIHelper.adaptLabelContent3(self._textName,320,24)
		local size = self._imgNameBg:getContentSize()
		size.width = self._textName:getContentSize().width + 40
		self._imgNameBg:setContentSize(size)
		self._textTip:setString(self._info.desc or "")
		local itemConfig = self:_getGiftInfo(self._info)
		if itemConfig and itemConfig.item_type == 1 then
			if self._info.shopId == ShopConst.SHOP_FESTIVAL_AUCTION then
				self._dropList = DropHelper.getTotalReward(itemConfig.item_value) or {}
			else
				self._dropList = DropHelper.getDropReward(itemConfig.item_value) or {}
			end
		end
		if (not self._dropList or #self._dropList == 0) and self._info and self._info.icon then
			local ic = rawget(self._info, "fixIcon") or self._info.icon
			self._dropList = {{type = ic.type, value = ic.value, size = self._info.icon.size or 1}}
		end
		if type(self._info.cost) ~= "table" then
			self._textFree:setVisible(true)
			self._nodePrice:setVisible(false)
		else
			self._textFree:setVisible(false)
			self._nodePrice:setVisible(true)
			
			local price1_type = rawget(self._info,"price1_type")
			if price1_type and price1_type == ShopConst.NORMAL_SHOP_SUB_MONEY then
				local ShopDataHelper = require("app.utils.data.ShopDataHelper")
				
				--self._textFree:setVisible(true)
				--self._nodePrice:setVisible(false)
				--self._textPrice2:setVisible(true)
				self._payNode:setVisible(true)
				self._resPrice:setVisible(false)
				
				--local priceStr,payConfig = ShopDataHelper.getMoneyPriceBuyPayId(self._info.price1_value)
				--self._textPrice2:setString(priceStr)
				local priceStr,payConfig = self._payNode:updateUI(self._info.price1_value,20,Colors.getConfigColor("a2"))
				
				self._payConfig = payConfig
			else
				local cost = self._info.cost[1]
				if cost.type == ShopConst.NORMAL_SHOP_SUB_MONEY then
					local ShopDataHelper = require("app.utils.data.ShopDataHelper")
					--self._textPrice2:setVisible(true)
					self._payNode:setVisible(true)
					self._resPrice:setVisible(false)

					--local priceStr,payConfig = ShopDataHelper.getMoneyPriceBuyPayId(cost.value)
				--	self._textPrice2:setString(priceStr)
					
					local priceStr,payConfig = self._payNode:updateUI(cost.value,20,Colors.getConfigColor("a2"))

					self._payConfig = payConfig
				else
					self._resPrice:updateUI(cost.type, cost.value, cost.priceSize * (self._useNum or 1))
				end
			end
			
			-- self:updateCostPriceStatus(cost.type, cost.value, cost.priceSize)
		end
		self._payNode:setPositionX(self._textPrice:getPositionX()+self._payNode:getWidth()*0.5+5)
		self:_updateTime()
		--月卡
		if self._info.txt_type == 2 then
			local MonthCardHelper = require("app.scene.view.activity.monthlycard.MonthCardHelper")
			local day = MonthCardHelper.getMonthCardRemainDay()
			if day > 0 then
				self._textTip:setString(Lang.get("lang_month_card_shop_buy",{["day"] = day}))
				self._textLimitTime:setString(self._info.txt)
				self._isMaxDay = day >= 180
			else
				self._textTip:setString(Lang.get("lang_month_card_shop_unbuy"))
			end
			self._selectNumNode:setMaxLimit(1)
		end
	elseif self._type == PopupShopGift.TYPE_BAG then
		self._textFree:setVisible(false)
		self._nodePrice:setVisible(false)
		self._textLimitTime:setVisible(false)
		local itemConfig = self._info
		if itemConfig and itemConfig.item_type == 1 then
			self._dropList = DropHelper.getDropReward(itemConfig.item_value)
		end
		self._itemIcon:updateUI({type = TypeConvertHelper.TYPE_ITEM, value = itemConfig.id})
		local itemParams = self._itemIcon:getItemParams()
		self._textTip:setString(itemParams.description)
	end
	self:_updateDescText()
	local count = math.ceil(#self._dropList / MAX_ITEMS)
	self._listView:resize(count)
	if self._selectNumNode:getMaxLimit() == 1 then
		self._selectNumNode:setVisible(false)
		self._nodePrice:setPositionY(self._orginPriceY + 20)
		self._textFree:setPositionY(self._orginFreeY + 20)
		self._listBg:setPositionY(self._orginlistBgY - 20)
		self._listView:setPositionY(self._listViewY - 20)
		self._textDescTitle:setPositionY(self._textDescTitleY - 20)
	end

	UIHelper.adaptLabelContent3(self._textLimitTime,300)
	UIHelper.adaptLabelContent3(self._textTip,300)
end

function PopupShopGift:_onEventCloseWayGuilder(event)
	self:close()
end

function PopupShopGift:_updateDescText()
	local result = ""
	for i = 1, #self._dropList do
		local itemData = self._dropList[i]
		local name = TypeConvertHelper.convertConfig(itemData).name
		result = result .. name .. "*" .. itemData.size
		if i ~= #self._dropList then
			result = result .. "、"
		end
	end
	self._textDesc:setString(result)
	local size = self._textDesc:getVirtualRendererSize()
	local lineNums = math.ceil(size.width / DESC_WDITH)
	self._textDesc:setContentSize(cc.size(DESC_WDITH, lineNums * LINE_FONT_SIZE))
	-- self._nodeLine:setPositionY(self._initLinePosY - LINE_FONT_SIZE * (lineNums - 1))
	self._listView:setContentSize(
		cc.size(self._initViewSize.width, self._initViewSize.height - LINE_FONT_SIZE * (lineNums - 1))
	)
end

function PopupShopGift:_getGiftInfo(itemTemplate)
	if itemTemplate.icon.type == TypeConvertHelper.TYPE_ITEM then
		local itemConfig = require("app.config.item").get(itemTemplate.icon.value)
		assert(itemConfig, "can not found config in item by id=" .. itemTemplate.icon.value)
		if itemConfig.show_type == 1 then
			return itemConfig
		end
	elseif itemTemplate.icon.type == TypeConvertHelper.TYPE_RMB_ITEM then
		-- 人民币类型的商品
		local fixIcon = rawget(self._info,"fixIcon")
		if fixIcon then
			local itemConfig = require("app.config.item").get(fixIcon.value)
			if itemConfig and itemConfig.show_type == 1 then
				return itemConfig
			end
		else
			local itemConfig = require("app.config.item").get(itemTemplate.icon.value)
			if itemConfig and itemConfig.show_type == 1 then
				return itemConfig
			end
		end
	end
end

function PopupShopGift:onExit()
	self:unscheduleUpdate()
	G_SignalManager:removeCache(self._signalCacheKey or self.__cname)
end

function PopupShopGift:_update(dt)
	self._totalDt = self._totalDt + dt
	if self._totalDt >= 1 then
		self._totalDt = 0
		if self._info and self._info.txt_type ~= 2 then
			self:_updateTime()
		end
	end
end

function PopupShopGift:_updateTime()
	if not self._info then
		return
	end
	if self._type == PopupShopGift.TYPE_SHOP then
		local limitTime = ShopHelper.getGoOutTime(self._info.shopId, self._info.goodsId)
		local str = nil
		if limitTime == 0 then -- 未上架
			local _, goInTime = ShopHelper.getGoInTime(self._info.shopId, self._info.goodsId) --
			if not goInTime then
				goInTime = 0
			end
			local time = G_ServerTime:getSecondTimeWithDiffType(goInTime)
			str = Lang.get("lang_shop_behind_time_tip", {time = time})
		else -- 上架
			local _,des = ShopHelper.getLimitTimeString(limitTime)
			str = des
		end
		local txtSuffix = self._info.txt or ""
		if not str then
			self._textLimitTime:setString(txtSuffix)
		else
			self._textLimitTime:setString(str .. txtSuffix)
		end
	end
end

function PopupShopGift:_getCellSize(index)
	local startIndex = index * MAX_ITEMS + 1
	local endIndex = startIndex + MAX_ITEMS - 1
	local itemLine = {}
	local itemList = self._dropList
	local height = 20
	if #itemList > 0 then
		for i = startIndex, endIndex do
			local itemData = itemList[i]
			if itemData then
				local name = TypeConvertHelper.convertConfig(itemData).name
				local len = require("app.utils.UTF8").utf8len(name)
				if len > ITEM_NAME_LEN then
					height = 40
				end
			end
		end
	end
	local size = cc.size(591, 100 + height)
	return size
end

function PopupShopGift:_onItemUpdate(item, index)
	local startIndex = index * MAX_ITEMS + 1
	local endIndex = startIndex + MAX_ITEMS - 1
	local itemLine = {}
	local itemList = self._dropList
	local row = math.ceil(#self._dropList / MAX_ITEMS)
	if #itemList > 0 then
		for i = startIndex, endIndex do
			local itemData = itemList[i]
			if itemData then
				table.insert(itemLine, itemData)
			end
		end
		item:updateUI(itemLine)
		if self._info.shopId == ShopConst.SHOP_FESTIVAL_AUCTION then
			item:getLastIcon():showAddition(Path.getShopFestival("gwj_txtbg11"), Lang.get("lang_fund_treasure_tree_give2"), 1)
		end
		if row == 1 and #self._dropList <= 3 then
			item:doLayout()
		end
	end
end

function PopupShopGift:_onItemTouch(item, index)
end

function PopupShopGift:_onItemSelected()
end

function PopupShopGift:onClose()
end

function PopupShopGift:_onBtnConfirmClicked()
	G_SignalManager:dispatch(SignalConst.EVENT_SHOP_ASSISTANT_FIX_SELECT, self._info.shopId, self._info.goodsId, 1)
	self:close()
end

function PopupShopGift:_onBtnOKClicked()
	if self._isFromAssistant then
		self:_onBtnConfirmClicked()
		return
	end
	if not self._info then
		self:close()
		return
	end
	if self._type == PopupShopGift.TYPE_SHOP then
		local limitTime = ShopHelper.getGoOutTime(self._info.shopId, self._info.goodsId)
		if limitTime == 0 and self._info.shopType ~= ShopConst.TYPE.CHARGE_SHOP then
			G_Prompt:showTip(Lang.get("lang_shop_can_not_buy"))
			return
		end

		if self._info.txt_type == 2 then
			if self._isMaxDay then
				G_Prompt:showTip(Lang.get("lang_month_card_shop_max_day"))
				return
			end
			-- local mid = 0
			-- local actMonthcard = require("app.config.act_monthcard")
			-- local length = actMonthcard.length()
			-- local map = {}
			-- for i = 1, length do
			-- 	local data = actMonthcard.indexOf(i)
			-- 	map[data.resource_value] = data
			-- end
			-- for i, item in ipairs(self._dropList) do
			-- 	local id = item.value
			-- 	if map[id] then
			-- 		mid = map[id].id
			-- 		break
			-- 	end
			-- end
			-- print("_onBtnOKClicked")
			-- print(mid)
			-- dump(map)
			-- G_UserData:getActivityMonthCard():c2sBuyMonthCard(mid)
			-- return
		end
		
		--if self._callback then
			--self._callback()
			--return
		--end
		if self._payConfig then
			if self._payNode:getPayType() == DataConst.PAY_TICKET then
				G_UserData:getShop():c2sCouponRecharge(self._payConfig.id)

			elseif self._payNode:getPayType() == DataConst.PAY_MONEY then
				G_GameAgent:pay(self._payConfig.id, self._payConfig.my, self._payConfig.product_id, self._payConfig.name, self._payConfig.name, self._payConfig)
			end

			if self._btnFastBuy:isVisible() then
				local ActivityShopHelper = require("app.scene.view.activityShop.ActivityShopHelper")
				ActivityShopHelper.isGoldenActivityBuyNoTip = self._btnFastBuy:isSelected()
			end

			self:close()
			return
		end

		--物品是否不足
		if self._info.cost then
			local cost = self._info.cost[1]
			local costNum = UserDataHelper.getNumByTypeAndValue(cost.type, cost.value)
			if costNum < cost.priceSize * self._useNum then
				local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
				WayFuncDataHelper.gotoWay(cost.type, cost.value)
				return
			end
		end

		local message = {
			shop_id = self._info.shopId,
			goods_id = self._info.goodsId,
			buy_count = self._useNum
		}
		G_UserData:getShop():c2sBuyShopGoods(message)

	elseif self._type == PopupShopGift.TYPE_BAG then
		local itemConfig = self._info
		G_UserData:getItems():c2sUseItem(itemConfig.id, 1, 0, 0)
	end

	self:close()
end

function PopupShopGift:_onBtnCloseClicked()
	self:close()
end

function PopupShopGift:_onBuyMonthCard(event,awards)
	G_Prompt:showAwards(awards)
	self:close()
end

function PopupShopGift:updateTopBar(id,split)
	split = split or 0
	self._commonTop:setResNodeSplit(split)
	self._commonTop:updateUI(id)
end

function PopupShopGift:setMaxLimit(num)
	self._selectNumNode:setMaxLimit(num)
end

function PopupShopGift:_initFastBuy()
	self._textFastBuy:setString(Lang.get("lang_multi_dungeon_no_tip_this_login1"))
	UIHelper.adaptLabelContent3(self._textFastBuy, 325, 20, true)
	self._btnFastBuy:addEventListener(handler(self, self._onFastBuyClick))
    self._btnFastBuy:setSelected(false)
    self._btnFastBuy:setVisible(false)
end

function PopupShopGift:showFastBuy(b)
	self._btnFastBuy:setVisible(b)
end

function PopupShopGift:_onFastBuyClick()
	local isSelected = self._btnFastBuy:isSelected()
	UserDataHelper.setPopGiftShopBuyShow(self._info.shopId, not isSelected)
end

return PopupShopGift
