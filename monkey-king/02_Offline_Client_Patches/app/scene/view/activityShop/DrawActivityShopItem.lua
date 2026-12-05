-- 

local UIHelper = require("yoka.utils.UIHelper")
local CSHelper = require("yoka.utils.CSHelper")

local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local ShopDataHelper = require("app.utils.data.ShopDataHelper")

local ShopConst = require("app.const.ShopConst")

local Item = require("app.config.item")
local Drop = require("app.config.drop")
local Box = require("app.config.box")
local Pay = require("app.config.pay")

local CommonBaseEx = require("app.ui.CommonBaseEx")
local DrawActivityShopItem = class("DrawActivityShopItem", CommonBaseEx)

local ITEM_TYPE_DROP = 1 	-- drop表
local ITEM_TYPE_BOX = 2 	-- box表

local ICON_SCALE = 0.55
local ICON_SIZE = 84

function DrawActivityShopItem:ctor(target,topBarId,topBarSplit,isShopFix)
	self._target = target
	self._topBarId = topBarId
	self._touchCall = nil
	self._topBarSplit = topBarSplit or 0
	self._isShopFix = isShopFix
	local binding = {}
	DrawActivityShopItem.super.ctor(self, target, binding)
end

function DrawActivityShopItem:onCreate()
	local size = self._panelBuy:getContentSize()
	self._payNode:setTouchSize(size.width,size.height)
	
	UIHelper.adaptCommonImageAndWord(self._imageCover2)
	self._imagePrice:ignoreContentAdaptWithSize(true)
	
	self._textFree:setString(Lang.get("common_price_free"))
	
	self._panelTouch:setSwallowTouches(false)
	self._panelTouch:addClickEventListener(handler(self,self._onClickBuy))
	
	self._panelBuy:setSwallowTouches(false)
	self._panelBuy:addClickEventListener(handler(self,self._onClickBuyDirect))
end

function DrawActivityShopItem:onEnter()
	
end

function DrawActivityShopItem:onExit()
	
end

function DrawActivityShopItem:setVisible(visible)
	self._target:setVisible(visible)
end

function DrawActivityShopItem:refreshGiftGood(goodId)
	if self._data then
		local config = self._data:getConfig()
		if goodId then
			if config.id == goodId then
				self._data = G_UserData:getShop():getShopItemData(config.shop_id,goodId)
				self:updateUI(self._data)
			end
		else
			self._data = G_UserData:getShop():getShopItemData(config.shop_id,config.id)
			self:updateUI(self._data)
		end
		
	end
end

function DrawActivityShopItem:updateUI(data)
	self._data = data
	local config = data:getConfig()
	local itemCfg = Item.get(config.value)
	
	-- 价格
	self:_initPriceInfo(config)
	
	-- 限购
	self:_initLimitInfo(config)
	
	-- 热销
	self._imageHot:setVisible(false)

	-- 名字
	
	-- 显示名字
	self._itemName:setVisible(true)
	self._itemName:setString(itemCfg.name)
	self._itemName:setColor(Colors.getConfigColor("b"..(itemCfg.color - 1)))
		
	UIHelper.adaptLabelContent(self._itemName,156,28,18)
	
	-- 商品包含的具体内容
	if itemCfg.item_type == ITEM_TYPE_DROP then
		self:_initDropInfo(itemCfg.id,itemCfg.item_value)
	elseif itemCfg.item_type == ITEM_TYPE_BOX then
		self:_initBoxInfo(itemCfg.id,itemCfg.item_value)
	end
	
	-- 是否还有购买次数
	if self._data:getConfig().num_ban_type == 0 then --不限购
		self._imageCover:setVisible(false)
		self._imageCover2:setVisible(false)
		self._imageSaleCover:setVisible(false)
		self._textLimitCount:setVisible(false)
		self._payNode:setTouchEnabled(true)
	elseif self._data:getRestBuyCount() > 0 then
		self._imageCover:setVisible(false)
		self._imageCover2:setVisible(false)
		self._imageSaleCover:setVisible(false)
		self._textLimitCount:setVisible(true)
		self._payNode:setTouchEnabled(true)
	else
		self._imageRedPoint:setVisible(false)
		self._imageCover:setVisible(true)
		self._imageCover2:setVisible(true)
		self._imageSaleCover:setVisible(true)
		self._textLimitCount:setVisible(false)
		self._payNode:setTouchEnabled(false)
	end
	
	-- 没有这块，有热销，热销上移到折扣位置
	if self._imageSaleDi:isVisible() then
		self._imageHot:setPositionY(86)
	else
		self._imageHot:setPositionY(108)
	end
end

function DrawActivityShopItem:_initPriceInfo(config)
	local isFree = false
	local scaleValue = 0
	self._buyType = nil
	if self._isShopFix then
		-- 固定商店
		self._buyType = config.price1_type
		
		if config.price_free == 1 then
			isFree = true
		end
		
		if config.price1_size_pre ~= 0 then
			-- 有配置原价
			local value1 = config.price1_size/config.price1_size_pre
			if value1 == math.floor(value1) then

			else
				value1 = tonumber(string.format("%0.2f",value1))
				if (value1 * 10) % 10 == 0 then
					value1 = math.floor(value1)
				end
			end


			scaleValue = value1 * 10
			if not Lang.isLangChinese() then
				if Lang.isLangEA() then
					scaleValue = math.floor((100 - scaleValue * 10))
				else
					scaleValue = scaleValue * 10
				end
			end
		end
	else
		-- 活动商店
		self._buyType = config.or_price1_type
		
		if config.or_price1_size == 0 then
			isFree = true
		end
		
		if config.discount ~= 0 then
			local value1 = config.discount/10
			if value1 == math.floor(value1) then

			else
				value1 = string.format("%0.1f",value1)
				if (value1 * 10) % 10 == 0 then
					value1 = math.floor(value1)
				end
			end


			scaleValue = value1
			if not Lang.isLangChinese() then
				if Lang.isLangEA() then
					scaleValue = math.floor((100 - scaleValue * 10))
				else
					scaleValue = scaleValue * 10
				end
			end
		end
	end
	
	if isFree then
		-- 免费
		self._textFree:setVisible(true)
		self._textPrice:setVisible(false)
		self._payNode:setVisible(false)
		self._resPrice:setVisible(false)

		self._imageRedPoint:setVisible(true)

		-- 折扣不显示
		self._imageSaleDi:setVisible(false)
	else
		-- 付费
		self._textFree:setVisible(false)
			
		self._imageRedPoint:setVisible(false)
			
		-- 折扣显示
		if scaleValue ~= 0 then
			self._imageSaleDi:setVisible(true)
			self._textSaleValue:setString(Lang.get("lang_hot_gift_txt_12",{value = scaleValue}))

			UIHelper.adaptLabelContent3(self._textSaleValue,64,18)
		else
			self._imageSaleDi:setVisible(false)
		end
			
		if self._buyType == ShopConst.NORMAL_SHOP_SUB_MONEY then
			-- 人民币直购
			-- 这里要处理下，价格显示
			local payStr,showValue = self:_initPayValue(config)
			self._resPrice:setVisible(false)
			
			self._payNode:setVisible(true)
			self._payNode:updateUI(showValue,nil,Colors.getConfigColor("a2"))
		else
			self._resPrice:setVisible(true)
			self._textPrice:setVisible(false)
			if self._isShopFix then
				self._textPrice:setString(config.price1_size)
				self._resPrice:updateUI(config.price1_type, config.price1_value, config.price1_size)
			else
				self._textPrice:setString(config.or_price1_size)
				self._resPrice:updateUI(config.or_price1_type, config.or_price1_value, config.or_price1_size)
			end
			
		end
	end
end

function DrawActivityShopItem:_initLimitInfo(config)
	if config.num_ban_type == 0 then
		-- 不限制
		self._textLimitCount:setVisible(false)
	else
		self._textLimitCount:setVisible(true)
		
		if self._isShopFix then
			if config.num_ban_type == 1 then
				-- 终身限购
				self._textLimitCount:setString(string.format(Lang.get("lang_hot_gift_txt_7"),self._data:getRestBuyCount()))
			elseif config.num_ban_type == 2 then
				-- 每日
				self._textLimitCount:setString(string.format(Lang.get("lang_hot_gift_txt_8"),self._data:getRestBuyCount()))
			elseif config.num_ban_type == 3 then
				-- 每周
				self._textLimitCount:setString(string.format(Lang.get("lang_hot_gift_txt_9"),self._data:getRestBuyCount()))
			elseif config.num_ban_type == 5 then
				-- 每月
				self._textLimitCount:setString(string.format(Lang.get("lang_hot_gift_txt_10"),self._data:getRestBuyCount()))
			end
		else
            if config.num_ban_type == 3 then
                --每日限购
                self._textLimitCount:setString(string.format(Lang.get("lang_hot_gift_txt_13"),self._data:getRestBuyCount()))
            else
                self._textLimitCount:setString(string.format(Lang.get("lang_hot_gift_txt_7"),self._data:getRestBuyCount()))
            end
		end
		
		
		UIHelper.adaptLabelContent3(self._textLimitCount,84,16)
	end
end

function DrawActivityShopItem:_initDropInfo(itemId,itemValue)
	local dropCfg = Drop.get(itemValue)
	--dump(self._data:getConfig())
	--assert(dropCfg,"itemValue is "..tostring(itemValue))
	self:_createDrop(itemId,dropCfg,dropCfg.drop_id,10)
end

function DrawActivityShopItem:_initBoxInfo(itemId,itemValue)
	local boxCfg = Box.get(itemValue)
	
	self:_createDrop(itemId,boxCfg,boxCfg.id,4)
end

function DrawActivityShopItem:_createDrop(itemId,config,id,num)
	if self._lastId and self._lastId == id then
		return
	end
	self._lastId = id
	
	self._item1:unInitUI()
	self._item1:initUI(TypeConvertHelper.TYPE_ITEM,itemId,1,true)
	self._item1:setImageBgVisible(false)
	self._item1:setTouchEnabled(false)
	
	local iconList = {}
	for i = 1, num do
		local rType = config["type_"..i]
		local rValue = config["value_"..i]
		local rSize = config["size_"..i]
		if rType ~= 0 and rValue ~= 0 then
			iconList[#iconList + 1] = {rType = rType,rValue = rValue,rSize = rSize}
		end
	end
	
	if #iconList<= 3 then
		self._listView:setVisible(false)
		self._nodeOther:setVisible(true)
		self._nodeOther:removeAllChildren()
		
		local centerX = 0
		local offset = 10
		local totalWidth = ICON_SCALE * ICON_SIZE * #iconList + offset * (#iconList - 1)
		local fromX = -totalWidth * 0.5 + ICON_SCALE * ICON_SIZE * 0.5
		
		for i, v in ipairs(iconList) do
			local uiNode = CSHelper.loadResourceNode(Path.getCSB("CommonIconTemplate", "common"))
			uiNode:initUI(v.rType, v.rValue, v.rSize)
			uiNode:setScale(ICON_SCALE)
			self._nodeOther:addChild(uiNode)
			
			uiNode:setPositionX(fromX + (i-1) * (ICON_SIZE * ICON_SCALE + offset))
			uiNode:setTouchEnabled(false)
			--uiNode:setSwallowTouchesEnabled(true)
			uiNode:setCountScale(0.8/ICON_SCALE)

			if self._data:getShopId() == ShopConst.SHOP_FESTIVAL_AUCTION and i == #iconList then
				uiNode:showAddition(Path.getShopFestival("gwj_txtbg11"), Lang.get("lang_fund_treasure_tree_give2"), 1/ICON_SCALE)
			end
		end
		
	else
		self._listView:removeAllChildren()
		self._listView:setVisible(true)
		self._nodeOther:setVisible(false)
		local size = 80 * 0.65
		for i, v in ipairs(iconList) do
			local item = ccui.Layout:create()
			item:setContentSize(cc.size(size,size))
			local uiNode = CSHelper.loadResourceNode(Path.getCSB("CommonIconTemplate", "common"))
			uiNode:initUI(v.rType, v.rValue, v.rSize)
			uiNode:setScale(ICON_SCALE)
			uiNode:setPosition(23,25)
			item:addChild(uiNode)
			self._listView:pushBackCustomItem(item)
			uiNode:setTouchEnabled(false)
			uiNode:setCountScale(0.8/ICON_SCALE)
			
			if self._data:getShopId() == ShopConst.SHOP_FESTIVAL_AUCTION and i == #iconList then
				uiNode:showAddition(Path.getShopFestival("gwj_txtbg11"), Lang.get("lang_fund_treasure_tree_give2"), 1/ICON_SCALE)
			end
		end
	end
end

function DrawActivityShopItem:_onClickBuy()
	if UIHelper.isClick(self._panelTouch) then
		
		if self._data:getConfig().num_ban_type ~= 0 and self._data:getRestBuyCount() <= 0 then
			G_Prompt:showTip(Lang.get("lang_hot_gift_txt_1"))
			return
		end
		
		local shopItemData = self._data
		local itemTemplate = ShopDataHelper.getItemTemplate(shopItemData)
		--itemTemplate.isMoney = true
		itemTemplate.priceStr = self._textPrice:getString()
		if self._buyType == ShopConst.NORMAL_SHOP_SUB_MONEY then
			itemTemplate.restBuyCount = 1
		end
		
		if self._isShopFix then
			-- 固定商店
			if self._data:getConfig().price1_size == 0 then
				local message = {
					shop_id = itemTemplate.shopId,
					goods_id = itemTemplate.goodsId,
					buy_count = 1
				}
				G_UserData:getShop():c2sBuyShopGoods(message)
				return
			end
		else
			if self._data:getConfig().or_price1_size == 0 then
				local message = {
					shop_id = itemTemplate.shopId,
					goods_id = itemTemplate.goodsId,
					buy_count = 1
				}
				G_UserData:getShop():c2sBuyShopGoods(message)
				return
			end
		end
		
		-- 弹窗询问购买
		local PopupShopGift = require("app.ui.popup.PopupShopGift")
		local popupGIft = PopupShopGift.new(itemTemplate, PopupShopGift.TYPE_SHOP)
		popupGIft:openWithAction()
		popupGIft:updateTopBar(self._topBarId,self._topBarSplit)
	end
end

function DrawActivityShopItem:_onClickBuyDirect()
	if UIHelper.isClick(self._panelBuy) then
		if self._data:getConfig().num_ban_type ~= 0 and self._data:getRestBuyCount() <= 0 then
			G_Prompt:showTip(Lang.get("lang_hot_gift_txt_1"))
			return
		end

		local shopItemData = self._data
		local itemTemplate = ShopDataHelper.getItemTemplate(shopItemData)
		--itemTemplate.isMoney = true
		itemTemplate.priceStr = self._textPrice:getString()
		
		if self._buyType == ShopConst.NORMAL_SHOP_SUB_MONEY then
			itemTemplate.restBuyCount = 1
		end
		
		if self._isShopFix then
			if self._data:getConfig().price1_size == 0 then
				local message = {
					shop_id = itemTemplate.shopId,
					goods_id = itemTemplate.goodsId,
					buy_count = 1
				}
				G_UserData:getShop():c2sBuyShopGoods(message)
				return
			end
		else
			if self._data:getConfig().or_price1_size == 0 then
				local message = {
					shop_id = itemTemplate.shopId,
					goods_id = itemTemplate.goodsId,
					buy_count = 1
				}
				G_UserData:getShop():c2sBuyShopGoods(message)
				return
			end
		end
		
		if self._buyType == ShopConst.NORMAL_SHOP_SUB_MONEY then
			if self._payConfig then
				local DataConst = require("app.const.DataConst")
				local vouchesNum = G_UserData:getBase():getResValue(DataConst.RES_VOUCHERS)
				if vouchesNum >= (self._payConfig.rmb or 0) and (self._payConfig.rmb or 0) > 0 then
					G_UserData:getShop():c2sCouponRecharge(self._payConfig.id)
				else
					G_GameAgent:pay(self._payConfig.id, self._payConfig.my, self._payConfig.product_id, self._payConfig.name, self._payConfig.name, self._payConfig)
				end
			end
		else
			-- 弹窗询问购买
			local PopupShopGift = require("app.ui.popup.PopupShopGift")
			local popupGIft = PopupShopGift.new(itemTemplate, PopupShopGift.TYPE_SHOP)
			popupGIft:openWithAction()
			popupGIft:updateTopBar(self._topBarId,self._topBarSplit)
		end
	end
end

function DrawActivityShopItem:_initPayValue(config)
	local priceStr = nil
	local payConfig = nil
	local showValue = nil
	if self._isShopFix then
		showValue = config.price1_value
	else
		showValue = config.or_price1_value
	end
	
	priceStr,payConfig = ShopDataHelper.getMoneyPriceBuyPayId(showValue)
	
	self._payConfig = payConfig
	return priceStr,showValue
end

return DrawActivityShopItem