
local scheduler = require("cocos.framework.scheduler")
local CommonBaseEx = require("app.ui.CommonBaseEx")
local ShopViewItemSingle = class("ShopViewItemSingle", CommonBaseEx)
local ShopDataHelper = require("app.utils.data.ShopDataHelper")
local ShopConst = require("app.const.ShopConst")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local ShopCheck = require("app.utils.logic.ShopCheck")
local UIHelper = require("yoka.utils.UIHelper")
local LogicCheckHelper = require("app.utils.LogicCheckHelper")
local LangUtils = require("app.utils.LangUtils")
local ShopFix = require("app.config.shop_fix")
local ICON_DIFF = {
	[1] = -6,
	[2] = -20,
	[3] = -24,
	[4] = -36
}

local TAG_DIFF = {
	[1] = 79,
	[2] = 76,
	[3] = 74,
	[4] = 71
}

local TOP_DIFF = {
	[1] = 0,
	[2] = -10,
	[3] = -20,
	[4] = -36
}

function ShopViewItemSingle:ctor(target)
	self._root = target
	self._buttonOK = nil -- ok按钮
	self._iconTemplate = nil -- icon模板
	self._iconTopImage = nil -- 顶部icon图片
	self._costRes1 = nil -- 消耗资源1
	self._costRes2 = nil -- 消耗资源2
	self._imageItemName = nil -- 名称底
	self._textItemName = nil -- 物品名称
	self._imageDiscount = nil --折扣（icon左上角）
	self._textBtnDesc = nil --描述
	self._imageBuyed = nil --已购买图片

	---

	self._callBack = nil
	local binding = {
		_buttonOK = {
			events = {{event = "touch", method = "_onButtonClick"}}
		}
	}

	ShopViewItemSingle.super.ctor(self, target, binding)
end

function ShopViewItemSingle:onCreate()
	self._imageCondition:setVisible(false)
	self._imageDiscount:setVisible(false)
	self._imageBuyed:setVisible(false)
	self._textBtnDesc:setVisible(false)
	self._imageDescBg:setVisible(false)
	self:_initData()
	self._buttonOK:setSwallowTouches(false)
	self._mediumIcon:setSwallowTouches(false)
	if self._mediumIcon.setCallBack then
		self._mediumIcon:setCallBack(function(sender)
			self:_onButtonClick(sender)
		end)
	end
	self._payNode2:setTouchEnabled(false)
	for i = 1, 2 do
		self["_costRes" .. i]:setTextColor(Colors.getConfigColor("a5"))
	end

	self._originX = self._iconTopImage:getPositionX()

	-- self._buttonOK:setString(Lang.get("shop_btn_buy"))
end

function ShopViewItemSingle:_initData()
	self._singleResPosX = (self._costRes1:getPositionX() + self._costRes2:getPositionX()) / 2
end

--item:shopItemData
function ShopViewItemSingle:update(item, itemTemplate, index, adaptName,nameMaxWidth)
	self._textTimeLimit:stopAllActions()
	self._textTimeLimit:setString("")
	self._imageTimeLimitBg:setVisible(false)
	
	self._target:setName("ShopViewItemSingle" .. itemTemplate.goodsId) -- 引导所需
	self._itemTemplate = itemTemplate
	self._isMonthCard = false
	self._item = item
	self._index = index
	self._nameMaxWidth = nameMaxWidth
	local giftInfo = self:_getGiftInfo(self._itemTemplate)
	if giftInfo then
		self._isMonthCard = self._itemTemplate.txt_type == 2
	end
	
	self._shopFixCfg = (itemTemplate.shopType == ShopConst.TYPE.FIX_SHOP) and ShopFix.get(itemTemplate.goodsId) or nil
	--print("ShopViewItemSingle:update")
	--dump(itemTemplate,nil,1000)
	--dump(shopFixCfg,nil,1000)
	if self._shopFixCfg and self._shopFixCfg.type == TypeConvertHelper.TYPE_HERO_SKIN then
		self:_updateCost()
		self:_updateSkinInfo(self._shopFixCfg)
		return
	end
	self._adaptName = adaptName
	self._mediumIcon:setDark(1)
	self._iconTopImage:setColor(cc.c3b(255, 255, 255))
	self._panelInfo:setColor(cc.c3b(255, 255, 255))
	self._imageDiscount:setColor(cc.c3b(255, 255, 255))
	self:_updatePos(index)
	self:_updateIcon()
	self:_updateButton()
	self:_updateCost()
	self:_updateDesc()
	self:_updateSubscript()
	local redValue = ShopDataHelper.hasRedPointShopItem(item)
	self._imageRed:setVisible(redValue)
	local DataConst = require("app.const.DataConst")
	if self._itemTemplate.icon.type == TypeConvertHelper.TYPE_ITEM and self._itemTemplate.icon.value == DataConst.ITEM_TOUZI then
		self._imageRed:setPosition(cc.p(180,188))
	elseif self._itemTemplate.shopId == ShopConst.SHOP_MOUNT_ACTIVE_SHOP then
		self._imageRed:setPosition(cc.p(195,205))
	else
		self._imageRed:setPosition(cc.p(156,172))
	end
end

function ShopViewItemSingle:updateChargeTip(chargeInfo)
	self._imageDouble:setVisible(chargeInfo.double)
	self._imageDouble:loadTexture(chargeInfo.doubleName)
	self._imageChargeTip:setVisible(chargeInfo.tip ~= nil)
	if chargeInfo.tip and chargeInfo.tip > 0 then
		self._textTipNum:setString(chargeInfo.tip)
		local scale = 1
		if chargeInfo.tip > 999 then
			scale = 0.9
		end
		self._textTipNum:setScaleX(scale)
		self._imgTipCoin:setPositionX(
			self._textTipNum:getPositionX() + self._textTipNum:getContentSize().width * scale +
				self._imgTipCoin:getContentSize().width / 2 -
				3
		)
	end
end

function ShopViewItemSingle:resetPos()
	self._nodeContent:setPositionX(-20)
	self._imageCondition:setPositionX(102)
	self._iconTopImage:setPositionX(208)
end

function ShopViewItemSingle:showNameBg()
	if self._imageItemName then
		self._imageItemName:setVisible(Lang.lang == Lang.CN or Lang.lang == Lang.TW)
	end
end

--根据四个位置调整对应ui位置
function ShopViewItemSingle:_updatePos(index)
	self._nodeContent:setPositionX(ICON_DIFF[index])
	self._imageCondition:setPositionX(120 + ICON_DIFF[index])
	self._iconTopImage:setPositionX(self._originX + TOP_DIFF[index])
end

function ShopViewItemSingle:_updateName(itemParam)
	local size = self._itemTemplate.icon.size
	local name = size == 1 and itemParam.name or itemParam.name .. "*" .. size
	
	if self._item.avatarAwaken then
		self._textItemName:setString(itemParam.cfg.name,true)
	else
		self._textItemName:setString(name,true)
	end
	
	local color = itemParam.color

	self._textItemName:setColor(Colors.getColor(color, true))
	self._textItemName:enableOutline(Colors.getColorOutline(color,true), 1)
	if self._adaptName then
		local maxWidth = self._nameMaxWidth or 160
		if Lang.isLangChinese() then
			UIHelper.adaptLabelContent3(self._textItemName, maxWidth, 18, true)
		else
			UIHelper.adaptLabelContent(self._textItemName,maxWidth,45,nil,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_CENTER)
		end
	else
		if Lang.lang == Lang.JP then
			UIHelper.adaptLabelContent3(self._textItemName,self._nameMaxWidth or 170)
		else
			UIHelper.adaptLabelContent(self._textItemName,self._nameMaxWidth or 160,45,nil,nil,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
		end		
	end
end

function ShopViewItemSingle:_updateButton()
	--购买次数是否足够
	self._imageAvatarMask:setVisible(false)
	local isEnable = ShopCheck.isButtonEnable(self._itemTemplate)

	if isEnable and self._itemTemplate.icon.type == TypeConvertHelper.TYPE_MAIN_SKIN and G_UserData:getMainSkin():isMainSkinGet(self._itemTemplate.icon.value) then
		self._itemTemplate.restBuyCount = 0
	end
	
	if self._itemTemplate.restBuyCount ~= 0 then
		self._panelInfo:setVisible(true)
		self._imageBuyed:setVisible(false)
	elseif self._itemTemplate.timeLimit then
		self._panelInfo:setVisible(true)
		self._imageBuyed:setVisible(false)
	else
		if self._itemTemplate.shopId == ShopConst.SHOP_AVATAR_ACT then
			--self._imageAvatarMask:setVisible(true)
		end
		self._panelInfo:setVisible(true)
		self._imageBuyed:setVisible(true)
		self._mediumIcon:setDark(0.5)
		self._iconTopImage:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
		self._panelInfo:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
		self._imageDiscount:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
	end
end

function ShopViewItemSingle:_updateIcon()
	------------------------------------------------
	local EffectGfxNode = require("app.effect.EffectGfxNode")
	local iconData = self._itemTemplate.fixIcon or self._itemTemplate.icon
	self._mediumIcon:updateUI(iconData.type, iconData.value, iconData.size)
	
	if self._itemTemplate.shopId == ShopConst.SHOP_AVATAR_ACT then
		self:updateImageNew(self._itemTemplate.goodsId)
	end
	
	local itemParam = self._mediumIcon:getItemParams()
	self:_updateName(itemParam)
	self._effectNode:removeAllChildren()
    self._nodeEffect:removeAllChildren()
	if (not self._itemTemplate.limitDesc or 
		self._itemTemplate.limitDesc == "") and 
		itemParam.effect and 
		itemParam.effect ~= "" then
		local subEffect = EffectGfxNode.new(itemParam.effect)
		self._effectNode:addChild(subEffect)
		subEffect:play()
	end
	
	if iconData.type ~= TypeConvertHelper.TYPE_FRAGMENT and 
		iconData.type ~= TypeConvertHelper.TYPE_SILKBAG then 
		self._nodeEffect:removeAllChildren()
		if iconData.type == TypeConvertHelper.TYPE_AVATAR then 
			--变身卡只有橙色特效--by 李振一、徐帅
			if itemParam.color == 5 or itemParam.color == 6 or itemParam.color == 7 then
				self._nodeEffect:removeAllChildren()
				local subEffect = EffectGfxNode.new("effect_shangdian_cheng")
				self._nodeEffect:addChild(subEffect)
				subEffect:play()
			end
			return
		end

		local giftInfo = self:_getGiftInfo(self._itemTemplate)
		if (self._itemTemplate.shopId == ShopConst.SHOP_GACHA_HERO_SHOP or self._itemTemplate.shopId == ShopConst.SHOP_GOLDEN_HERO) and giftInfo then
			-- 哪吒和金将的礼包将红色特效强行写成橙色特效
			if itemParam.color >= 5 then
				local subEffect = EffectGfxNode.new("effect_shangdian_cheng")
				self._nodeEffect:addChild(subEffect)
				subEffect:play()
			end
		else
			if itemParam.color == 5 then
				local subEffect = EffectGfxNode.new("effect_shangdian_cheng")
				self._nodeEffect:addChild(subEffect)
				subEffect:play()
			elseif itemParam.color == 6 then
				local subEffect = EffectGfxNode.new("effect_shangdian_hong")
				self._nodeEffect:addChild(subEffect)
				subEffect:play()
            elseif itemParam.color == 7 then
                if itemParam.type == TypeConvertHelper.TYPE_ITEM and itemParam.value == 5022 then
                    --金色碎片三选一不显示特效
                    local subEffect = EffectGfxNode.new("effect_shangdian_hong")
                    self._nodeEffect:addChild(subEffect)
                    subEffect:play()
                else
                    local subEffect = EffectGfxNode.new("effect_shangdian_jin")
                    self._nodeEffect:addChild(subEffect)
                    subEffect:play()
                end
			end
		end
	end
	
	------------------------------------------------
end

function ShopViewItemSingle:_createTimeLimit()
	self._textTimeLimit:stopAllActions()
	local function timeCall()
		local currTime = G_ServerTime:getTime()
		if 0 < self._itemTemplate.timeLimitEndTime then
			local time = G_ServerTime:getSecondTimeWithDiffType(self._itemTemplate.timeLimitEndTime)
			self._textTimeLimit:setString(Lang.get("lang_shop_behind_tip", {time = time}))
			self._itemTemplate.timeLimitEndTime = self._itemTemplate.timeLimitEndTime - 1
			UIHelper.adaptLabelContent(self._textTimeLimit,156,32,20)
			if self._shopFixCfg and self._shopFixCfg.type == TypeConvertHelper.TYPE_HERO_SKIN then
				self._imageTimeLimitBg:setVisible(true)
			end
			
		else
			self._imageTimeLimitBg:setVisible(false)
			self._textTimeLimit:setString("")
			self._textTimeLimit:stopAllActions()
			self._itemTemplate.timeLimit = false
			self:_updateCost()
		end
	end
	local delay = cc.DelayTime:create(1)
	local sequence = cc.Sequence:create(cc.CallFunc:create(timeCall), delay)

	local action = cc.RepeatForever:create(sequence)
	self._textTimeLimit:runAction(action)
	timeCall()
end

function ShopViewItemSingle:_updateCost()
	--如果还未上架，显示上架时间
	self._textOr:setVisible(false)
	if self._itemTemplate.timeLimit then
		self._costRes1:setVisible(false)
		self._costRes2:setVisible(false)
		--self._textCostRMB:setVisible(false)
		self._payNode2:setVisible(false)
		self._textCostFree:setVisible(false)
		self:_createTimeLimit()
		return
	else
		self._textTimeLimit:setString("")
		self._imageTimeLimitBg:setVisible(false)
	end
	--免费
	if type(self._itemTemplate.cost) ~= "table" then
		-- and not self._itemTemplate.timeLimit
		self._costRes1:setVisible(false)
		self._costRes2:setVisible(false)
		--self._textCostRMB:setVisible(false)
		self._payNode2:setVisible(false)
		self._textCostFree:setVisible(true)
		return
	end
	self._textCostFree:setVisible(false)
	self._textOr:setVisible(self._itemTemplate.isCostOr or false)

	for i = 1, 2 do
		local cost = type(self._itemTemplate.cost) == "table" and self._itemTemplate.cost[i]
		local price = 0
		if cost then
			price = cost.priceSize
			if cost and cost.add and cost.add > 0 then
				local UserDataHelper = require("app.utils.UserDataHelper")
				local haveNums = UserDataHelper.getNumByTypeAndValue(cost.type, cost.value)
				price = ShopDataHelper.getTotalPrice(self._itemTemplate, i, 1, haveNums)
			end
			if cost.type and cost.type == ShopConst.NORMAL_SHOP_SUB_MONEY then
				self._costRes1:setVisible(false)
				self._costRes2:setVisible(false)
				--self._textCostRMB:setVisible(true)
				--self._textCostRMB:setString(Lang.get("shop_RMB_cost", {value = cost.priceSize}))
				--local priceStr,payConfig = ShopDataHelper.getMoneyPriceBuyPayId(cost.value)
				--self._textCostRMB:setString(priceStr)
				self._payNode2:setVisible(true)
				self._payNode2:updateUI(cost.value,20,cc.c3b(255,255,255),cc.c3b(255,255,255))
				return
			end
			--self._textCostRMB:setVisible(false)
			self._payNode2:setVisible(false)
			if cost.type and cost.type > 0 and not self._itemTemplate.timeLimit then
				self["_costRes" .. i]:updateUI(cost.type, cost.value, price == 0 and cost.priceSize or price)
				self["_costRes" .. i]:setVisible(true)
			else
				self["_costRes" .. i]:setVisible(false)
			end
		else
			self["_costRes" .. i]:setVisible(false)
		end
	end
	--位置修正
	if self._itemTemplate.cost[2] and self._itemTemplate.cost[2].type and self._itemTemplate.cost[2].type > 0 then
		self:_adaptCostPos(2, self._itemTemplate.isCostOr)
	else
		-- self["_costRes" .. 1]:setPositionX(self._singleResPosX)
		self:_adaptCostPos(1)
	end
end

function ShopViewItemSingle:_updateDesc()
	self._textBtnDesc:setString(self._itemTemplate.desc)
	self._textBtnDesc:setVisible(true)
	self._imageDescBg:setVisible(false)

	if self._itemTemplate.desc and self._itemTemplate.desc ~= "" then
		self._imageDescBg:setVisible(true)
	end

	if self._itemTemplate.limitDesc and self._itemTemplate.limitDesc ~= "" then
		if self._itemTemplate.shopId == ShopConst.SHOP_CA_ACT then
			self._imageCondition:setVisible(false)
		else
			self._imageCondition:setVisible(true)
			self._textCondition:setString(self._itemTemplate.limitDesc)
			UIHelper.adaptLabelContent(self._textCondition,180,42,18,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM,true)
			self._panelInfo:setVisible(true)

			-- if self._itemTemplate.shopId ~= ShopConst.SHOP_CA_ACT then
				self._mediumIcon:setDark(0.5)
				self._iconTopImage:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
				self._panelInfo:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))

				self._imageDescBg:setVisible(false)
				self._textBtnDesc:setVisible(false)
			-- end
			if self._itemTemplate.shopId == ShopConst.SHOP_ANNIVERSARY2_SHOP then
				self._panelInfo:setColor(cc.c3b(255, 255, 255))
				self._imageChargeTip:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
				self._panelCost:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
				self._textCostFree:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
				self._textCostRMB:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
				self._payNode2:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
			elseif self._itemTemplate.shopId == ShopConst.SHOP_CROSS_MINE_JUN_PERSON then
				self._panelInfo:setColor(cc.c3b(255, 255, 255))
			end
			self._textCondition:setVisible(true)
			if self._itemTemplate.shopId == ShopConst.SHOP_NATIONAL_DAY_SHOP then
				self._textCondition:setVisible(false)
				self._panelInfo:setColor(cc.c3b(255, 255, 255))
			end
		end

	else
		self._imageCondition:setVisible(false)
	end

	if self._itemTemplate.timeLimit and not self._itemTemplate.timeLimitEndTime then
		self._textBtnDesc:setVisible(true)
		self._imageDescBg:setVisible(true)
		if self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_WEEK then
			self._textBtnDesc:setString(Lang.get("lang_shop_buy_week_tims_tip", {time = self._itemTemplate.banValue}))
		elseif self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_ROUND then
			self._textBtnDesc:setString(
				Lang.get("lang_shop_buy_tims_tip", {rang = self._itemTemplate.banRange, time = self._itemTemplate.banValue})
			)
		elseif self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_MONTH then
			self._textBtnDesc:setString(Lang.get("lang_shop_buy_month_times_tip", {time = self._itemTemplate.banValue}))
		end
        
    --elseif self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_LABYRINTH_SEASON then
        --self._textBtnDesc:setString(Lang.get("lang_labyrinth_label_36", {time = self._itemTemplate.banValue}))
        --self._textBtnDesc:setVisible(true)
        --self._imageDescBg:setVisible(true)
	elseif self._itemTemplate.timeLimit == false and self._itemTemplate.timeLimitEndTime == 0 and self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_MONTH then
		-- 每月限购，显示限购次数
		--self._textBtnDesc:setVisible(true)
		--self._textBtnDesc:setString(Lang.get("lang_shop_buy_month_times_tip", {time = self._itemTemplate.banValue}))
		--self._imageDescBg:setVisible(true)
	elseif self._itemTemplate.timeLimitEndTime then
		self._imageDescBg:setVisible(false)
		self._textBtnDesc:setVisible(false)
	end

	if self._itemTemplate.restBuyCount == 0 then
		self._textBtnDesc:setVisible(true)
		self._imageDescBg:setVisible(true)
		--0-无限制：不提示
		--1-终生限制：不提示
		--2-每日限制：明日可继续购买
		--3-每周限制：下周可继续购买
		--4-周期限制：不提示（这块复杂，暂时先不做，回头有商品了再搞）
		--5-每月限制：下月可继续购买
		if self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.NO_LIMIT or 
			self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_LIFE  then
			self._textBtnDesc:setVisible(false)
			self._imageDescBg:setVisible(false)
		elseif self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_DAY then
			self._textBtnDesc:setVisible(true)
			self._imageDescBg:setVisible(true)
			self._textBtnDesc:setString(Lang.get("lang_shop_can_buy_tomorrow"))
		elseif self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_WEEK then
			self._textBtnDesc:setVisible(true)
			self._imageDescBg:setVisible(true)
			self._textBtnDesc:setString(Lang.get("lang_shop_can_buy_next_week"))
		elseif self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_MONTH then
			self._textBtnDesc:setVisible(true)
			self._imageDescBg:setVisible(true)
			self._textBtnDesc:setString(Lang.get("lang_shop_can_buy_next_month"))
		elseif self._itemTemplate.banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_ROUND then
			self._textBtnDesc:setVisible(true)
			self._imageDescBg:setVisible(true)
		end
	end
	self._isMonthCardLimit = false
	if self._isMonthCard then
		local MonthCardHelper = require("app.scene.view.activity.monthlycard.MonthCardHelper")
		local day = MonthCardHelper.getMonthCardRemainDay()
		local tip = nil
		if day >= 180 then
			self._isMonthCardLimit = true
			tip = Lang.get("lang_month_card_shop_limit_tip", {["day"] = day - 180 + 1})
		end
		if tip then
			self._textTimeLimit:setString(tip)
			UIHelper.adaptLabelContent(self._textTimeLimit,156,32,20)

			self._panelCost:setVisible(false)
			self._panelInfo:setVisible(true)
			self._imageBuyed:setVisible(true)
			self._mediumIcon:setDark(0.5)
			self._iconTopImage:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
			self._panelInfo:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
			self._imageDiscount:setColor(cc.c3b(255 * 0.6, 255 * 0.6, 255 * 0.6))
		else
			self._imageDescBg:setVisible(false)
			self._textBtnDesc:setVisible(false)
		end
	end

	if self._itemTemplate.shopType == ShopConst.TYPE.RANDOM_SHOP then
		local visible = self._itemTemplate.desc and #self._itemTemplate.desc > 0
		self._textBtnDesc:setVisible(visible)
		self._imageDescBg:setVisible(visible)
	elseif self._itemTemplate.shopType == ShopConst.TYPE.CHARGE_SHOP then
		--活动商店的购买类型与其它商店不一样，单独处理
		if self._itemTemplate.shopId == ShopConst.SHOP_CA_ACT then
			if self._itemTemplate.limitDesc and self._itemTemplate.limitDesc ~= "" then
				self._textBtnDesc:setVisible(false)
				self._imageDescBg:setVisible(false)
				self._costRes1:setVisible(false)
				self._costRes2:setVisible(false)
				self._payNode2:setVisible(false)
				self._textCostFree:setVisible(false)

				self._textTimeLimit:setString(self._itemTemplate.limitDesc)
				self._textTimeLimit:setPositionY(42)
				UIHelper.adaptLabelContent(self._textTimeLimit,156,40,18,nil,nil,true)
			else
				self._textBtnDesc:setString(self._itemTemplate.desc)
				local visible = self._itemTemplate.desc and #self._itemTemplate.desc > 0
				self._textBtnDesc:setVisible(visible)
				self._imageDescBg:setVisible(visible)
			end
		else
			self._textBtnDesc:setString(self._itemTemplate.desc)
			local visible = self._itemTemplate.desc and #self._itemTemplate.desc > 0
			self._textBtnDesc:setVisible(visible)
			self._imageDescBg:setVisible(visible)
		end
	end

    UIHelper.adaptLabelContent3(self._textBtnDesc,190)
end

--icon左上角角标
--优先级:if 神将 上阵 > 仙缘 elseif item：折扣
function ShopViewItemSingle:_updateSubscript()
	local subscript = self._itemTemplate.subscript
	------------------------------------------------
	if subscript then
		self._iconTopImage:loadTexture(subscript)
		self._iconTopImage:ignoreContentAdaptWithSize(true)
		self._iconTopImage:setVisible(true)
	else
		self._iconTopImage:setVisible(false)
	end
	------------------------------------------------
	local discount = self._itemTemplate.discount
	if discount and (discount >= 0 and discount < 10) then
		self._imageDiscount:loadTexture(Path.getNewShopSubModuleTextRes("shop_" .. discount .. "zhe"))
		self._imageDiscount:setVisible(true)
	else
		self._imageDiscount:setVisible(false)
	end
end

function ShopViewItemSingle:_onButtonClick(sender, state)
	if state ~= nil and type(state) == "number" and not UIHelper.isClick(sender, state) then
		return
	end
	-- PLAN FIX 24: Debounce agar _mediumIcon + _buttonOK tidak memicu 2 popup bersamaan dalam 1 ketukan
	local nowTick = os.clock()
	if self._lastClickTick and (nowTick - self._lastClickTick) < 0.25 then
		return
	end
	self._lastClickTick = nowTick
	
	if self._shopFixCfg and self._shopFixCfg.type == TypeConvertHelper.TYPE_HERO_SKIN then
		local shopItemData = G_UserData:getShop():getShopItemData(self._shopFixCfg.shop_id,self._shopFixCfg.id)

		--if shopItemData:getRestBuyCount() <= 0 or G_UserData:getHeroSkin():isHaveSkinById(self._shopFixCfg.value) then
			--G_Prompt:showTip(Lang.get("lang_skin_saled_has_skin"))
			--return
		--end
		
		local PopupSkinSaled = require("app.scene.view.welfare.skin_saled.PopupSkinSaled")
		local pop = PopupSkinSaled.new(self._itemTemplate,shopItemData)
		pop:openWithAction()
		
		
		return
	end
	
	self:doBuyFunc(sender)
end

function ShopViewItemSingle:doBuyFunc(sender)
	sender = sender or self._buttonOK
	G_SignalManager:dispatch(SignalConst.EVENT_AIM_NOTIFY, self._itemTemplate.goodsId)
	local isEnable = ShopCheck.isButtonEnable(self._itemTemplate)
	if self._itemTemplate.shopId == ShopConst.SHOP_EXCALIBUR then
		if isEnable and self._itemTemplate.icon.type == 36 and self._itemTemplate.icon.value == 5 and G_UserData:getMainSkin():isMainSkinGet(5) then
			isEnable = false
		end
	end
	if not isEnable then
		-- G_Prompt:showTip(Lang.get("shop_enable_tips"))
		--弹出获取途径
		if self._itemTemplate.shopId == ShopConst.SHOP_AVATAR_ACT then
			--消掉红点
			ShopDataHelper.setShopItemRedPointRecord(self._itemTemplate.goodsId)
			self:updateImageNew(self._itemTemplate.goodsId)
			G_SignalManager:dispatch(SignalConst.EVETN_AVATAR_SHOP_CLICK)
		end
        
        if self._itemTemplate.icon.type == TypeConvertHelper.TYPE_WIZARD_EQUIPMENT then
        	local temp = {}
        	temp.base_id = self._itemTemplate.icon.value
        	temp.equip_wizard = 0
        	temp.exp = 0
        	temp.id = 0
        	temp.level = 1
        	local WizardEquipUnitData = require("app.data.WizardEquipUnitData")
        	local unitData = WizardEquipUnitData.new()
			unitData:updateData(temp)
            local wizardEquipInfo = require("app.scene.view.wizard.PopupWizardEquipInfo").new(sender)
         	local WizardConst = require("app.const.WizardConst")
			wizardEquipInfo:updateUI(unitData,WizardConst.EQUIP_INFO_STATE.EMPTY)
			wizardEquipInfo:openWithAction()
        else
        	local PopupItemTips = require("app.ui.popup.PopupItemTips").new(nil, nil, sender)
			local icon = self._itemTemplate.fixIcon or self._itemTemplate.icon
			PopupItemTips:updateUI(icon.type, icon.value)
			PopupItemTips:openWithAction()
        end
		return
	end
	local shopType = self._itemTemplate.shopType
	--Rmb购买，活动商店的礼包应先展现礼包界面
	local giftInfo = self:_getGiftInfo(self._itemTemplate)
	if type(self._itemTemplate.cost) == "table" and not giftInfo then
		for i = 1, 2 do
			local cost = self._itemTemplate.cost[i]
			if cost and cost.type == ShopConst.NORMAL_SHOP_SUB_MONEY then
				if G_UserData:getBase():isClose_recharge() then
					G_Prompt:showTip(Lang.get("module_not_open"))
					return
				end
				-- G_Prompt:showTip("进入RMB购买界面")
				--临时

				local payConfig = require("app.config.pay").get(cost.value)
				assert(payConfig, "can't find id in pay config. id = " .. cost.value)
				--G_GameAgent:pay(payConfig.id, payConfig.rmb, payConfig.product_id, payConfig.name, payConfig.name)
				G_GameAgent:pay(payConfig.id, payConfig.my, payConfig.product_id, payConfig.name, payConfig.name, payConfig)
				--G_NativeAgent:pay(payConfig.id, payConfig.rmb, payConfig.product_id, payConfig.name, payConfig.name)

				return
			end
		end
	end
	local iconData = self._itemTemplate.icon

	local bagFull = LogicCheckHelper.isPackFull(iconData.type, iconData.value)
	if bagFull then
		--local popupAlert = require("app.ui.popup.PopupAlert").new(nil, Lang.get("auction_no_guild_notice"), onOkClick)
		--popupAlert:setOKBtn(Lang.get("auction_no_guild_btn"))
		--popupAlert:openWithAction()
        return
	end
	local typeName = ShopDataHelper.getTypeName(shopType)
	self["_onBtn_" .. typeName](self)
	--根据不同商店类型做不同响应
end

function ShopViewItemSingle:_getGiftInfo(itemTemplate)
	local icon = itemTemplate.fixIcon or itemTemplate.icon
	if icon.type == TypeConvertHelper.TYPE_ITEM then
		local itemConfig = require("app.config.item").get(icon.value)
		assert(itemConfig, "can not found config in item by id=" .. icon.value)
		if itemConfig.show_type == 1 then
			return itemConfig
		end
	end
end

function ShopViewItemSingle:_onBtn_FIX_SHOP()
	if self._isMonthCardLimit then
		G_Prompt:showTip(Lang.get("lang_month_card_shop_max_day"))
		return
	end
	local function callbackOnceFunction()
		local message = {
			shop_id = self._itemTemplate.shopId,
			goods_id = self._itemTemplate.goodsId,
			buy_count = 1
		}
		if self:_checkCanBuy() then
			G_UserData:getShop():c2sBuyShopGoods(message)
		end
		return false
	end

	local function callbackFunction(num)
		--这里购买发协议
		local message = {
			shop_id = self._itemTemplate.shopId,
			goods_id = self._itemTemplate.goodsId,
			buy_count = num
		}
		if self:_checkCanBuy() then
			G_UserData:getShop():c2sBuyShopGoods(message)
		end
		return false
	end
	
	local shopId = self._itemTemplate.shopId
	local function openCallback()
		scheduler.performWithDelayGlobal(function()
			G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, FunctionConst.FUNC_SHOP_SCENE, shopId)
		end,0.02)
	end
	
	-- if self._itemTemplate.shopId == ShopConst.GOLDEN_SHOP then
	G_UserData:getUserSetting():setShopItemFakeRedFlag(self._itemTemplate.goodsId)
	
	
	local redValue = ShopDataHelper.hasRedPointShopItem(self._item)
	self._imageRed:setVisible(redValue)
	if type(self._itemTemplate.cost) == "table" then
		local giftInfo = self:_getGiftInfo(self._itemTemplate)
		if giftInfo then
			local PopupShopGift = require("app.ui.popup.PopupShopGift")
			local popupGIft = PopupShopGift.new(self._itemTemplate, PopupShopGift.TYPE_SHOP)
			if self._itemTemplate.cost[1].type == ShopConst.NORMAL_SHOP_SUB_MONEY and self._itemTemplate.shopId == ShopConst.SHOP_HONGMENG_SHOP2 then
				popupGIft:setMaxLimit(1)
			end
			popupGIft:openWithAction()
			return
		end
		if
			self._itemTemplate.restBuyCount == 1 
			
			--or self._itemTemplate.cost[1].priceTotal or
				--self._itemTemplate.cost[2].priceTotal
		 then
			local title = Lang.get("common_title_buy_confirm")
			local PopupShopItemBuy = require("app.ui.popup.PopupShopItemBuy").new(title, callbackOnceFunction,openCallback)
			-- local iconData = self._itemTemplate.icon
			PopupShopItemBuy:updateUI(self._itemTemplate)
			PopupShopItemBuy:hideTips()
			local cost = self._itemTemplate.cost[1]
			-- PopupBuyOnce:setCostInfo(cost.type, cost.value, cost.priceSize)
			PopupShopItemBuy:openWithAction()
		else
			local PopupShopItemBuy = require("app.ui.popup.PopupShopItemBuy").new(Lang.get("shop_pop_title"), callbackFunction,openCallback)
			PopupShopItemBuy:updateUI(self._itemTemplate)
			PopupShopItemBuy:openWithAction()
		end
	else
		--免费
		local message = {
			shop_id = self._itemTemplate.shopId,
			goods_id = self._itemTemplate.goodsId,
			buy_count = 1
		}
		if self:_checkCanBuy() then
			G_UserData:getShop():c2sBuyShopGoods(message)
			local giftInfo = self:_getGiftInfo(self._itemTemplate)
			if giftInfo and self._shopFixCfg and (self._shopFixCfg.direct_use or 0) == 0 and (self._shopFixCfg.direct_use_server or 0) == 0 then
				local icon = self._itemTemplate.fixIcon or self._itemTemplate.icon
				if icon and icon.value then
					G_UserData:getItems():c2sUseItem(icon.value, 1, 0, 0)
				end
			end
		end
		
		openCallback()
	end
end

function ShopViewItemSingle:_onBtn_RANDOM_SHOP()
	local function callbackFunction(buyItemId)
		-- logWarn("confirm PopupBuyOnce item id is id: "..buyItemId)
		local message = {
			shop_id = self._itemTemplate.shopId,
			goods_id = self._itemTemplate.goodsId,
			buy_count = 1
		}
		if self:_checkCanBuy() then
			G_UserData:getShop():c2sBuyShopGoods(message)
		end
		return false
	end
	local UserDataHelper = require("app.utils.UserDataHelper")
	local key = "checkBox_randomShopBuyDiamond" .. "_" .. G_UserData:getBase():getId()
	local valueStr = cc.UserDefault:getInstance():getStringForKey(key)
	local pass = false
	if valueStr and #valueStr > 1 then
		local TimeConst = require("app.const.TimeConst")
		local day = G_UserData:getBase():getOpenServerDayNum(TimeConst.RESET_TIME_ZERO)
		local values = string.split(valueStr, ":")
		if day == tonumber(values[1]) and values[2] == "1" then
			pass = true
		end
	end
	local title = Lang.get("common_title_buy_confirm")

	-- local iconData = self._itemTemplate.icon

	local DataConst = require("app.const.DataConst")
	if not pass and self._itemTemplate.cost[1].value == DataConst.RES_DIAMOND then
		local PopupShopItemBuy = require("app.ui.popup.PopupShopItemBuy").new(title, callbackFunction)
		PopupShopItemBuy:updateUI(self._itemTemplate)
		local cost = self._itemTemplate.cost[1]
		PopupShopItemBuy:setItemOnceBuy()
		-- PopupShopItemBuy:setCostInfo(cost.type, cost.value, cost.priceSize)
		PopupShopItemBuy:setModuleName("randomShopBuyDiamond")
		PopupShopItemBuy:openWithAction()
	elseif not pass then --朱砂丹购买
		local key = "checkBox_randomShopBuyRes" .. "_" .. G_UserData:getBase():getId()
		local valueStr = cc.UserDefault:getInstance():getStringForKey(key)
		local pass = false
		if valueStr and #valueStr > 1 then
			local TimeConst = require("app.const.TimeConst")
			local day = G_UserData:getBase():getOpenServerDayNum(TimeConst.RESET_TIME_ZERO)
			local values = string.split(valueStr, ":")
			if day == tonumber(values[1]) and values[2] == "1" then
				pass = true
			end
		end
		if pass == true then
			callbackFunction()
			return
		end
		local PopupShopItemBuy = require("app.ui.popup.PopupShopItemBuy").new(title, callbackFunction)
		PopupShopItemBuy:updateUI(self._itemTemplate)
		local cost = self._itemTemplate.cost[1]
		if self._itemTemplate and self._itemTemplate.shopId == ShopConst.SHOP_IMMORTAL_IUNS_SHOP then
			PopupShopItemBuy:setItemOnceBuy(Lang.get("lang_avatar_call_today_tips"))
		else
			PopupShopItemBuy:setItemOnceBuy(Lang.get("lang_today_not_tip_buy1"))
		end
		-- PopupShopItemBuy:setCostInfo(cost.type, cost.value, cost.priceSize)
		PopupShopItemBuy:setModuleName("randomShopBuyRes")
		PopupShopItemBuy:openWithAction()
	else
		callbackFunction()
	end
end

function ShopViewItemSingle:_onBtn_CHARGE_SHOP()
	if self._itemTemplate.restBuyCount and self._itemTemplate.restBuyCount <= 0 then
		return
	end

	local GachaHelper = require("app.scene.view.gacha.GachaHelper")
	if self._itemTemplate.shopId == ShopConst.SHOP_GACHA_HERO_SHOP and GachaHelper.isOver() then
		G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
		return
	end

	local GoldenActivityHelper = require("app.scene.view.goldenActivity.GoldenActivityHelper")
	if self._itemTemplate.shopId == ShopConst.SHOP_GOLDEN_HERO and GoldenActivityHelper.isOver() then
		G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
		return
	end

	-- local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	local function callbackFunction(index)
		--这里购买发协议
		local UserDataHelper = require("app.utils.UserDataHelper")
		local cost1 = self._itemTemplate.cost[index]
		local costTokenNum1 = UserDataHelper.getNumByTypeAndValue(cost1.type, cost1.value)
		if costTokenNum1 >= cost1.priceSize then
			local message = {
				shop_id = self._itemTemplate.shopId,
				goods_id = self._itemTemplate.goodsId,
				buy_count = 1,
				buy_type = index
			}
			G_UserData:getShop():c2sBuyShopGoods(message)
		end
	end

	if self._itemTemplate.shopId == ShopConst.SHOP_AVATAR_ACT then
		local PopupShopItemBuy = require("app.scene.view.avatarActShop.PopupAvatarShopBuy").new(callbackFunction)
		PopupShopItemBuy:updateUI(self._itemTemplate)
		PopupShopItemBuy:openWithAction()
	else
		callbackFunction = function(useNum)

			if self._itemTemplate.shopId == ShopConst.SHOP_CROSS_MINE_JUN_PERSON then
		        local CrossMineCraftHelper = require("app.scene.view.crossminecraft.CrossMineCraftHelper")
		        local CrossMineConst = require("app.const.CrossMineConst")
		        local state = CrossMineCraftHelper.getSeasonInfo()
		        if state == CrossMineConst.STATE_MATCHING then
		        	G_Prompt:showTip(Lang.get("cross_mine_label_123"))
		            return
		        end
		    end

			local message = {
				shop_id = self._itemTemplate.shopId,
				goods_id = self._itemTemplate.goodsId,
				buy_count = self._itemTemplate.restBuyCount == 1 and 1 or useNum
			}
			if self:_checkCanBuy() then
				G_UserData:getShop():c2sBuyShopGoods(message)
			end
			return false
		end
		
		local giftInfo = self:_getGiftInfo(self._itemTemplate)
		if giftInfo then
			if type(self._itemTemplate.cost) ~= "table" then
				--免费直接购买
				callbackFunction()
				return
			end
			local ActivityShopHelper = require("app.scene.view.activityShop.ActivityShopHelper")
			local shopId = self._itemTemplate.shopId
			local needShowFastBuy = shopId == ShopConst.SHOP_GOLDEN_HERO and giftInfo.id == 7716
			if (needShowFastBuy and ActivityShopHelper.isGoldenActivityBuyNoTip) or self:_needDirectBuy(shopId) then
				--直接购买
				local DataConst = require("app.const.DataConst")
				local vouchesNum = G_UserData:getBase():getResValue(DataConst.RES_VOUCHERS)
				local cost1 = self._itemTemplate.cost[1]
				local price, payCfg = ShopDataHelper.getMoneyPriceBuyPayId(tonumber(cost1.value))
				if vouchesNum >= payCfg.rmb then
					G_UserData:getShop():c2sCouponRecharge(payCfg.id)
				else
					G_GameAgent:pay(payCfg.id, payCfg.my, payCfg.product_id, payCfg.name, payCfg.name, payCfg)
				end
				return
			end
			local PopupShopGift = require("app.ui.popup.PopupShopGift")
			local popupGIft = PopupShopGift.new(self._itemTemplate, PopupShopGift.TYPE_SHOP)

			if shopId == ShopConst.SHOP_GF_ACT or shopId == ShopConst.SHOP_GACHA_HERO_SHOP
                or shopId == ShopConst.SHOP_GOLDEN_HERO or shopId == ShopConst.SHOP_GF_ACT3 then
				popupGIft:setMaxLimit(1)
			end
			
			if shopId == ShopConst.SHOP_NATIONAL_DAY_GIFT_SHOP or shopId == ShopConst.SHOP_HALLOWEEN or shopId == ShopConst.SHOP_YUANXIAO_GIFT
				or shopId == ShopConst.SHOP_SUMMER_SHOP then
				if self._itemTemplate.cost then
					local cost1 = self._itemTemplate.cost[1]
					if cost1 and cost1.type and cost1.type == ShopConst.NORMAL_SHOP_SUB_MONEY then
						popupGIft:setMaxLimit(1)
						if shopId == ShopConst.SHOP_HALLOWEEN or shopId == ShopConst.SHOP_YUANXIAO_GIFT then
							needShowFastBuy = true
						end
					end
				end
			end
			popupGIft:openWithAction()
			popupGIft:showFastBuy(needShowFastBuy)
			return
		end

		if type(self._itemTemplate.cost) ~= "table" and (self._itemTemplate.shopId == ShopConst.SHOP_GACHA_HERO_SHOP
			or self._itemTemplate.shopId == ShopConst.SHOP_GOLDEN_HERO) then
			--免费直接购买
			callbackFunction()
			return
		end

		local PopupShopItemBuy = require("app.ui.popup.PopupShopItemBuy").new(Lang.get("common_title_buy_confirm"), callbackFunction)
		PopupShopItemBuy:updateUI(self._itemTemplate)
		--PopupShopItemBuy:setItemOnceBuy(Lang.get("lang_avatar_call_today_tips"))
		--PopupShopItemBuy:setModuleName("gfActShopBuyRes")
		PopupShopItemBuy:openWithAction()
		if self._itemTemplate.shopId == ShopConst.SHOP_ANNIVERSARY2_SHOP then
			local TopBarStyleConst = require("app.const.TopBarStyleConst")
			PopupShopItemBuy:setTopId(TopBarStyleConst.STYLE_ANNIVERSARY2_SHOP)
		elseif self._itemTemplate.shopId == ShopConst.SHOP_CROSS_MINE_JUN_PERSON then
            local TopBarStyleConst = require("app.const.TopBarStyleConst")
            PopupShopItemBuy:setTopId(TopBarStyleConst.STYLE_CROSS_MINE_JUNGONGTYPE3)
        end
	end
end

--礼包直接购买
function ShopViewItemSingle:_needDirectBuy(shopId)
	if (shopId == ShopConst.SHOP_HALLOWEEN or shopId == ShopConst.SHOP_YUANXIAO_GIFT) and self._itemTemplate.cost then
		local cost1 = self._itemTemplate.cost[1]
		if cost1 and cost1.type and cost1.type == ShopConst.NORMAL_SHOP_SUB_MONEY then
			local UserDataHelper = require("app.utils.UserDataHelper")
			return not UserDataHelper.getPopGiftShopBuyShow(shopId)
		end
	end
	return false
end

function ShopViewItemSingle:_checkCanBuy()
	if type(self._itemTemplate.cost) ~= "table" then
		return true
	end
	
	-- 要检查是否是活动商店，并且如果是活动商店，是否有效商品
	local ActivityShopHelper = require("app.scene.view.activityShop.ActivityShopHelper")
	if not ActivityShopHelper.isShopValid(self._itemTemplate.goodsId,self._itemTemplate.shopType) then
		return false
	end
	
	local UserDataHelper = require("app.utils.UserDataHelper")
	local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	if self._itemTemplate.isCostOr then
		local cost1 = self._itemTemplate.cost[1]
		local costTokenNum1 = UserDataHelper.getNumByTypeAndValue(cost1.type, cost1.value)
		local cost2 = self._itemTemplate.cost[2]
		local costTokenNum2 = UserDataHelper.getNumByTypeAndValue(cost2.type, cost2.value)
		if costTokenNum1 >= cost1.priceSize or costTokenNum2 >= cost2.priceSize then
			return true
		end
		if costTokenNum1 < cost1.priceSize then
			WayFuncDataHelper.gotoWay(cost1.type, cost1.value)
			return false
		end
		if costTokenNum2 < cost2.priceSize then
			WayFuncDataHelper.gotoWay(cost2.type, cost2.value)
			return false
		end
	else
		local cost = self._itemTemplate.cost[1]
		local costTokenNum = UserDataHelper.getNumByTypeAndValue(cost.type, cost.value)
		if cost.priceSize > costTokenNum then
			WayFuncDataHelper.gotoWay(cost.type, cost.value)
			return false
		end
		return true
	end
end

function ShopViewItemSingle:setCallBack()
end

function ShopViewItemSingle:setVisible(isSeen)
	self._root:setVisible(isSeen)
end

function ShopViewItemSingle:_shopLightEffect()
	self._iconTemplate:removeLightEffect()
	self._iconTemplate:showLightEffect()
end

--位置修正
function ShopViewItemSingle:_adaptCostPos(num, isOr)
	local width1 = self._costRes1:getWidth()
	local width2 = self._costRes2:getWidth()
	local addWidth = isOr and self._textOr:getContentSize().width or 0
	local DIFF = 0
	local totalWidth = 0
	if num == 1 then
		totalWidth = width1
	else
		totalWidth = width1 + width2 + DIFF
	end
	totalWidth = totalWidth + addWidth
	local panelWidth = self._panelCost:getContentSize().width
	local pos1 = (panelWidth - totalWidth) / 2
	self._costRes1:setPositionX(pos1)
	local pos2 = pos1 + width1 + DIFF
	if isOr then
		self._textOr:setPositionX(pos2)
		self._costRes2:setPositionX(pos2 + addWidth)
	else
		self._costRes2:setPositionX(pos2)
	end
	if num == 2 then
		self._costRes1:setFontSize(18)
		self._costRes2:setFontSize(18)
		self._costRes1:setIconScale(0.8)
		self._costRes2:setIconScale(0.8)
	else
		self._costRes1:setIconScale(1)
		self._costRes1:setFontSize(20)
	end
end

function ShopViewItemSingle:isMonthCardLimitBuy()
	return self._isMonthCardLimit
end

function ShopViewItemSingle:updateShopInfo(info,shopId)
	if info and self._item and self._item:getId() == info.goods_id then
		self._item = G_UserData:getShop():getShopItemData(shopId,info.goods_id)
		self._itemTemplate = ShopDataHelper.getItemTemplate(self._item)
		self:update(self._item, self._itemTemplate, self._index)
	end
end

function ShopViewItemSingle:updateItemBuySuccess(shopId,goodsId)
	if self._item and self._item:getId() == goodsId then
		--print("ShopViewItemSingle:updateItemBuySuccess shopId "..shopId..", goodsId "..goodsId)
		self._item = G_UserData:getShop():getShopItemData(shopId,goodsId)
		self._itemTemplate = ShopDataHelper.getItemTemplate(self._item)
		self:update(self._item, self._itemTemplate, self._index)
	end
end

-- 更新皮肤相关
function ShopViewItemSingle:_updateSkinInfo(shopFixCfg)
	self._textTimeLimit:setPositionY(10)
	self._textTimeLimit:setFontSize(16)
	self._textTimeLimit:setColor(Colors.getConfigColor("a10"))
	
	self._buttonOK:setContentSize(cc.size(185,310))
	--self._buttonOK:setAnchorPoint(0.5,0.5)
	--self._buttonOK:setPosition(self._imageSkin:getPosition())
	self._buttonOK:setSwallowTouches(false)
	
	self._panelLabel:setVisible(false)
	self._imageCondition:setVisible(false)
	self._imageDescBg:setVisible(false)
	self._panelInfo:setVisible(false)
	self._nodeContent:setVisible(false)
	
	self._imageSkin:setVisible(true)
	
	local skinParams = TypeConvertHelper.convert(self._itemTemplate.fixIcon.type,self._itemTemplate.fixIcon.value)
	self._imageSkin:loadTexture(Path.getSkinSaledImage("pifu_shopbg0"..skinParams.skin_tag.."_b"))
	self._imageSkinCover:loadTexture(Path.getSkinSaledImage("pifu_shopbg0"..skinParams.skin_tag.."_a"))
	
	self._imageSkinIcon:ignoreContentAdaptWithSize(true)
	self._imageSkinIcon:loadTexture(skinParams.card)
	self._textSkinName1:setString(skinParams.nameShop)
	UIHelper.adaptLabelContent(self._textSkinName1,162,28,20,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	local nameHeight = self._textSkinName1:getContentSize().height
	local flagOffsetY = 0
	if nameHeight > 28 then
		self._imgSkinLabelDi:setContentSize(cc.size(162,28 + nameHeight - 28))
		self._textSkinName1:setPositionY(0)
		flagOffsetY = nameHeight - 28
	end
	
	local HeroSkin = require("app.config.hero_skin")
	local Hero = require("app.config.hero")
	local skinCfg = HeroSkin.get(self._itemTemplate.fixIcon.value)
	local heroCfg = Hero.get(skinCfg.hero_id)
	self._textSkinName2:setString(heroCfg.name)
	
	-- 皮肤标签
	if skinParams.skin_tag == 0 then
		self._imgSkinLevel:setVisible(false)
	else
		self._imgSkinLevel:setVisible(true)
		self._imgSkinLevel:ignoreContentAdaptWithSize(true)
		self._imgSkinLevel:loadTexture(Path.getSkinTag("sjpf_lv"..skinParams.skin_tag))
	end
	
	-- 价格设置
	local openDay = G_UserData:getBase():getOpenServerDayNum() 			-- 按0点	
	local openServerOffStart = shopFixCfg.off_start_server 					-- 新服折扣开始时间
	local openServerOffEnd = shopFixCfg.off_end_server 						-- 新服折扣结束时间
	
	local serverTime = G_ServerTime:getTime()
	
	local offStartDay = shopFixCfg.off_start_day
	local offEndDay = shopFixCfg.off_end_day
	if LangUtils.isChinese() then
		offStartDay = shopFixCfg.off_start_day_2
		offEndDay = shopFixCfg.off_end_day_2
	end
	local time1 = G_ServerTime:convertDateToTimeStr(offStartDay)
	local time2 = G_ServerTime:convertDateToTimeStr(offEndDay)
	
	print("ShopViewItemSingle:_updateSkinInfo skinId "..self._shopFixCfg.value)
	print("serverTime "..serverTime..", time1 "..time1..", time2 "..time2)
	print(self._itemTemplate.discount)

	local priceValue = shopFixCfg.price1_size
	local payId = shopFixCfg.price1_value
	self._imgSkinPayOff:ignoreContentAdaptWithSize(true)
	if openDay >= openServerOffStart and openDay <= openServerOffEnd then
		-- 在开服折扣内
		payId = shopFixCfg.price1_discount_payid
		self._imgSkinPayOff:setVisible(true)
		self._imgSkinPayOff:loadTexture(Path.getNewShopSubModuleTextRes("txt_kaifu8zhe"))
		self._imageSkinOff:setVisible(true)
		
		local leftDay = openServerOffEnd - openDay + 1
		self._textSkinOff:setString(string.format(Lang.get("lang_skin_server_off_left_day"),leftDay))
		UIHelper.adaptLabelContent(self._textSkinOff,160)
		self._imageSkinOff:setContentSize(cc.size(167,self._textSkinOff:getContentSize().height + 7))
		self._textSkinOff:setPositionY(self._imageSkinOff:getContentSize().height * 0.5)
	else
		self._imageSkinOff:setVisible(false)
		if serverTime < time1 or serverTime > time2 then
			priceValue = shopFixCfg.price1_size_pre
			self._imgSkinPayOff:setVisible(false)
		else
			payId = shopFixCfg.price1_discount_payid
			self._imgSkinPayOff:setVisible(true)
			if shopFixCfg.is_award == 1 then
				self._imgSkinPayOff:loadTexture(Path.getNewShopSubModuleTextRes("txt_fanchang" .. self._itemTemplate.discount .. "zhe"))
			else
				self._imgSkinPayOff:loadTexture(Path.getNewShopSubModuleTextRes("shop_" .. self._itemTemplate.discount .. "zhe"))
			end
		end
	end
	
	-- 是否已获得
	self._textSkinWayDescription:setVisible(false)
	local shopItemData = G_UserData:getShop():getShopItemData(shopFixCfg.shop_id,shopFixCfg.id)
	if shopItemData:getRestBuyCount() > 0 and not G_UserData:getHeroSkin():isHaveSkinById(shopFixCfg.value) then
		if shopFixCfg.way_function ~= 0 and (serverTime < time1 or serverTime > time2) then
			-- 活动获取的皮肤，不卖
			self._textSkinWayDescription:setVisible(true)
			self._imgSkinPriceIcon:setVisible(false)
			self._textSkinPriceValue:setVisible(false)
			self._textSkinDone:setVisible(false)
			self._payNode:setVisible(false)
			local WayFunction = require("app.config.way_function")
			local cfg = WayFunction.get(shopFixCfg.way_function)
			self._textSkinWayDescription:setString(cfg.directions)
			UIHelper.adaptLabelContent(self._textSkinWayDescription,144,26,20)
		else
			-- 还有次数
			self._textSkinDone:setVisible(false)

			local id
			local haveCnt = 0
			if HeroSkin.hasKey("item_id") then
				local skinCfg = HeroSkin.get(shopFixCfg.value)
				id = skinCfg.item_id
				haveCnt = require("app.utils.UserDataHelper").getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, id)
			end
			if id and id ~= 0 and haveCnt > 0 then
				self._imgSkinPriceIcon:setVisible(true)
				self._textSkinPriceValue:setVisible(true)
				self._payNode:setVisible(false)

				-- 皮肤券购买
				local itemParams = TypeConvertHelper.convert(TypeConvertHelper.TYPE_ITEM, id)
				self._imgSkinPriceIcon:loadTexture(itemParams.icon_mini)
				self._imgSkinPriceIcon:ignoreContentAdaptWithSize(true)

				self._textSkinPriceValue:setString(1)

				local centerX = self._imgSkinLabelDi:getContentSize().width * 0.5
				local width1 = self._imgSkinPriceIcon:getContentSize().width
				local width2 = self._textSkinPriceValue:getContentSize().width

				local totalWidth = width1 + width2
				self._imgSkinPriceIcon:setPositionX(centerX - totalWidth * 0.5)
				self._textSkinPriceValue:setPositionX(self._imgSkinPriceIcon:getPositionX() + width1)
			else
				if shopFixCfg.price1_type == ShopConst.NORMAL_SHOP_SUB_MONEY then
					local color = cc.c3b(255,255,255)

					self._imgSkinPriceIcon:setVisible(false)
					self._textSkinPriceValue:setVisible(false)
					self._payNode:setVisible(true)
					self._payNode:updateUI(payId,20,color,color)
					self._payNode:setTouchEnabled(false)

					-- 付费购买
					--local priceStr,payConfig = ShopDataHelper.getMoneyPriceBuyPayId(shopFixCfg.price1_value)

					--self._imgSkinPriceIcon:setVisible(false)
					--self._textSkinPriceValue:setAnchorPoint(0.5,0.5)
					--self._textSkinPriceValue:setPositionX(self._imgSkinLabelDi:getContentSize().width * 0.5)
					--self._textSkinPriceValue:setString(priceStr)
				else
					self._imgSkinPriceIcon:setVisible(true)
					self._textSkinPriceValue:setVisible(true)
					self._payNode:setVisible(false)

					-- 玉璧购买
					local itemParams = TypeConvertHelper.convert(shopFixCfg.price1_type,shopFixCfg.price1_value)
					self._imgSkinPriceIcon:loadTexture(itemParams.icon_mini)
					self._imgSkinPriceIcon:ignoreContentAdaptWithSize(true)

					self._textSkinPriceValue:setString(priceValue)

					local centerX = self._imgSkinLabelDi:getContentSize().width * 0.5
					local width1 = self._imgSkinPriceIcon:getContentSize().width
					local width2 = self._textSkinPriceValue:getContentSize().width

					local totalWidth = width1 + width2
					self._imgSkinPriceIcon:setPositionX(centerX - totalWidth * 0.5)
					self._textSkinPriceValue:setPositionX(self._imgSkinPriceIcon:getPositionX() + width1)
				end
			end
		end
	else
		self._textSkinDone:setVisible(true)
		self._textSkinDone:setString(Lang.get("lang_turn_prob_item_got"))
		self._imgSkinPriceIcon:setVisible(false)
		self._textSkinPriceValue:setVisible(false)
		self._payNode:setVisible(false)
		self._imageSkinOff:setVisible(false)
	end
	
	-- 标签
	local subscript = self._itemTemplate.subscript
	------------------------------------------------
	if subscript then
		self._iconSkinFlag:loadTexture(subscript)
		self._iconSkinFlag:ignoreContentAdaptWithSize(true)
		self._iconSkinFlag:setVisible(true)
		
		if Lang.isLangChinese() then
			self._iconSkinFlag:setPosition(195,3)
		else
			self._iconSkinFlag:setPosition(175,30 + flagOffsetY)
		end
	else
		self._iconSkinFlag:setVisible(false)
	end
end

function ShopViewItemSingle:_buySkinResult(isSuccess)
	if isSuccess then
		self:update(self._item,self._itemTemplate,self._index)
	end
end

function ShopViewItemSingle:updateRedPoint()
	if self._item then
		local redValue = ShopDataHelper.hasRedPointShopItem(self._item)
		self._imageRed:setVisible(redValue)
	end
end

function ShopViewItemSingle:updateImageNew(itemId)
	local show = ShopDataHelper.isShopItemRedPoint(itemId)
	self._imageNew:setVisible(show)
end

function ShopViewItemSingle:setMediumIconScale(scale)
	self._mediumIcon:setScale(scale)
	self._nodeEffect:setScale(scale / 0.9)
	self._effectNode:setScale(scale)
end

-- 此方法只在夏日活动商店调用
function ShopViewItemSingle:showSummer2Discount()
	if self._itemTemplate.discount > 0 then
		self._imageDiscount:setVisible(true)
		self._textDiscount1:setString(self._itemTemplate.discount / 10)
		self._textDiscount2:setString(Lang.get("lang_shopfes_group_discount"))
		local dx = (self._textDiscount1:getContentSize().width - self._textDiscount2:getContentSize().width) * 0.5 - 1
		self._textDiscount1:setPositionX(dx)
		self._textDiscount2:setPositionX(dx)
		self._nodeDiscount:setScale(0.8)
	else
		self._imageDiscount:setVisible(false)
	end
end

return ShopViewItemSingle
