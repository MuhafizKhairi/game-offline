--@ Module: shopView帮助类
--@ Author: Duangx
--@ Date: 2019-07-02 09:57:15

local ShopHelper = {}
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local ShopDataHelper = require("app.utils.data.ShopDataHelper")
local FairBattleHelper = require("app.scene.view.fairBattle.FairBattleHelper")

local ShopConst = require("app.const.ShopConst")

local ShopTop = require("app.config.shop_top")

ShopHelper.SHOP_COMMODITY_TAB_INDEX = 2 -- 商品的tab索引

ShopHelper.cacheShopTop = nil 			-- shop_top表缓存

function ShopHelper.clearCache()
	ShopHelper.cacheShopTop = nil
end

--获取tabList
function ShopHelper.getShopTab(entranceType, index)
	if not entranceType then
		entranceType = ShopConst.ENTRANCE.DEFAULT_SHOP
	end

	local shoptabList = {}
	local FunctionCheck = require("app.utils.logic.FunctionCheck")
	local shopList = ShopDataHelper.getShopDataByTopIndex(index)

	for i, value in ipairs(shopList) do
		if FunctionCheck.funcIsOpenedNoCommit(value.function_id) then
			if value.default_create == 1 then
				table.insert(shoptabList, value)
			end
		end
	end
	table.sort(
		shoptabList,
		function(a, b)
			return a.order < b.order
		end
	)
	return shoptabList, shopList
end

function ShopHelper.getTabNum()
	local shopInfoList = ShopDataHelper.getShopTab()
	return #shopInfoList
end

--根据tab index 获取shopid
function ShopHelper.getIdByTabIndex(topIndex, index)
	local list = ShopDataHelper.getShopDataByTopIndex(topIndex)

	table.sort(list, function(a, b)
		return a.order < b.order
	end)

	local shopId = list[index].shop_id

	return shopId
end

--根据shopid 获取tabIndex
function ShopHelper.getIndexById(topIndex, shopId)
	local list = ShopDataHelper.getShopDataByTopIndex(topIndex)
	table.sort(list, function(a, b)
		return a.order < b.order
	end)

	local tabIndex = nil
	for i, v in ipairs(list) do
		if v.shop_id == shopId then
			tabIndex = i
		end
	end

	return tabIndex
end

function ShopHelper.getTypeById(shopId)
	local ShopCfg = require("app.config.shop")
	local type = ShopCfg.get(shopId).shop_type
	return type
end

--获取subTablist
function ShopHelper.getSubTabById(shopId)
	local ShopCfg = require("app.config.shop")
	local shopCfg = ShopCfg.get(shopId)
	local tabNameList = {}
	local idxInfo = {}
	local showTagRedPoint = {}
	local newArray = nil
	for i = 1, 6 do
		local tabName = shopCfg["tab_name" .. i]
		if tabName and tabName ~= "" then
			if shopId == ShopConst.ARENA_SHOP and
				((i == ShopConst.SHOP_SELECT_INDEX_HIGH_ARENA and not G_UserData:getHighArena():isOpen()) or
				(i == ShopConst.SHOP_SELECT_INDEX_FAIR_BATTLE and not FairBattleHelper.checkIsOpened())) then
				--高阶竞技场没有开放 竞技商店 高阶竞技场页签隐藏
			else
				--checkData
				local checkData = ShopDataHelper.getItemListForShow(shopId, i)
				local count = 0
				for i, v in ipairs(checkData) do
					if next(v) then
						count = count + 1
					end
				end
				if count > 0 then
					if not newArray then
						newArray = string.split(shopCfg.new, "|")
					end
					table.insert(tabNameList, tabName)
					table.insert(idxInfo, i)
					table.insert(showTagRedPoint, newArray[i] and tonumber(newArray[i]) or 0)
				end
			end
		end
	end
	
	if shopCfg.new == "1" then
		if shopId == ShopConst.SHOP_MOUNT then
			table.insert(showTagRedPoint,true)
		end
	end
	return tabNameList,idxInfo, showTagRedPoint
end

--获取商店名称
function ShopHelper.getShopNameById(shopId)
	local ShopCfg = require("app.config.shop")
	local name = ShopCfg.get(shopId).shop_name
	return name
end

--获取资源列表
function ShopHelper.getResListByIndex(topIndex, index)
	local ShopConst = require("app.const.ShopConst")
	local ShopCfg = require("app.config.shop")
	local TopBarStyleConst = require("app.const.TopBarStyleConst")
	local id = ShopHelper.getIdByTabIndex(topIndex, index)
	local topId = 1
	if ShopConst.TOP_RES[id] then
		topId = ShopConst.TOP_RES[id]
	end
	local resList = TopBarStyleConst.getStyleValue(topId)
    if id == ShopConst.SKIN_SHOP  then
        for i, res in pairs(resList) do
            local UserDataHelper = require("app.utils.UserDataHelper")
            if res.type == TypeConvertHelper.TYPE_ITEM and 
                res.value == ShopConst.TOP_RES_HENSHIN_ITEM then
                --典藏皮肤兑换券数量为0不显示在top
                local curItem = UserDataHelper.getNumByTypeAndValue(res.type, res.value)
                if curItem == 0 then
                    table.remove(resList, i)
                end
            end            
        end
    end

	return resList
end

local function safeConfigField(cfg, key, default)
	if not cfg then
		return default
	end
	local ok, val = pcall(function() return cfg[key] end)
	if ok and val ~= nil then
		return val
	end
	return default
end

-- 下架时间
function ShopHelper.getGoOutTime(shopId,id,itemData,date,curTime,zeroTime)
	local itemData = itemData or G_UserData:getShop():getShopItemData(shopId, id)
	if itemData == nil then
		return -1
	end

	local config = itemData:getConfig()
	date = date or G_ServerTime:getDateObject()
	local banType = safeConfigField(config, "num_ban_type", 0)
	if banType == ShopConst.LIMIT_BUY_TYPE.WEEK then
		-- 每周限购 (shop_active tidak punya weekday_min/weekday_max -> default 1..7)
		local time = 0
		local weekDay = date.wday - 1
		if weekDay == 0 then
			weekDay = 7
		end
		local limitMin = safeConfigField(config, "weekday_min", nil)
		local limitMax = safeConfigField(config, "weekday_max", nil)
		if limitMin == nil or limitMax == nil or (limitMin == 0 and limitMax == 0) then
			limitMin, limitMax = 1, 7
		end
		if weekDay >= limitMin and weekDay <= limitMax then
			zeroTime = zeroTime or G_ServerTime:getNextZeroTime()
			curTime = curTime or G_ServerTime:getTime()
			local dtTime = zeroTime - curTime
			local addTime = (limitMax - weekDay) * 86400
			time = addTime + dtTime
		end
		return time
	elseif banType == ShopConst.LIMIT_BUY_TYPE.ROUND then
		-- 周期限制
		local time = 0
		local TimeConst = require("app.const.TimeConst")
		local openDay = G_UserData:getBase():getOpenServerDayNum(TimeConst.RESET_TIME_ZERO)
		local limitDay = safeConfigField(config, "day", 1)
		local rangeDay = safeConfigField(config, "num_ban_range", 0)
		if rangeDay <= 0 then
			return -1
		end
		if openDay >= limitDay then
			local duguoDay = openDay - limitDay + 1
			local nextDay = math.ceil(duguoDay / rangeDay) * rangeDay + limitDay - 1
			zeroTime = zeroTime or G_ServerTime:getNextZeroTime()
			curTime = curTime or G_ServerTime:getTime()
			local dtTime = zeroTime - curTime
			local addTime = (nextDay - openDay) * 86400
			time = dtTime + addTime
		end
		return time
	elseif banType == ShopConst.LIMIT_BUY_TYPE.MONTH then
		-- 每月限购
		local time = 0
		local yday = date.yday
		local leftDay = ShopConst.DAY_NUM[date.month] - yday
		if date.month ~= 2 then
			-- 非2月
		else
			-- 2月要，判断是否是闰年，如果是leftDay+1
			if (date.year % 400 == 0 or (date.year % 4 == 0 and date.year % 100 ~= 0)) then
				leftDay = leftDay + 1
			end
		end

		zeroTime = zeroTime or G_ServerTime:getNextZeroTime()
		curTime = curTime or G_ServerTime:getTime()
		local dtTime = zeroTime - curTime
		local addTime = leftDay * 86400
		time = addTime + dtTime
		
		return time
    elseif banType == ShopConst.LIMIT_BUY_TYPE.LIMIT_LABYRINTH_SEASON then
        -- 四周寻宝赛季限制
        return -1
    end
	return -1
end

function ShopHelper.getGoInTime(shopId, id)
	local itemData = G_UserData:getShop():getShopItemData(shopId, id)
	if not itemData then
		return nil, 0
	end
	local ShopDataHelper = require("app.utils.data.ShopDataHelper")
	local config = itemData:getConfig()
	local banType = safeConfigField(config, "num_ban_type", 0)
	local ok, desc, goInTime = pcall(ShopDataHelper.getTimeLimitDesc, itemData, banType)
	if ok then
		return desc, goInTime
	end
	return nil, 0
end

-- · 且显示下架倒计时格式为：
--   还没到： “x天后上架”
--   大于1天：“x天后下架”
--   大于1小时，小于1天：“x小时后下架”
--   大于1分钟，小于1小时：“x分钟后下架”
--   小于1分钟：“x秒后下架
function ShopHelper.getLimitTimeString(time)
	if time == 0 then
		return Lang.get("lang_shop_had_go_out")
	end
	if time < 0 then
		return ""
	end
	local oneMin = 60
	local oneHour = 60 * oneMin
	local oneDay = 25 * oneHour
	local timeDes = nil
	if time >= oneDay then
		local day = math.floor(time / oneDay)
		timeDes = Lang.get("lang_shop_time_day_txt", {time = day})
		return Lang.get("lang_shop_go_out_day", {x = day}),timeDes
	elseif time >= oneHour then
		local hour = math.floor(time / oneHour)
		timeDes = Lang.get("lang_shop_time_hour_txt", {time = hour})
		return Lang.get("lang_shop_go_out_hour", {x = hour}),timeDes
	elseif time >= oneMin then
		local min = math.floor(time / oneMin)
		timeDes = Lang.get("lang_shop_time_min_txt", {time = min})
		return Lang.get("lang_shop_go_out_min", {x = min}),timeDes
	else
		timeDes = Lang.get("lang_shop_time_sec_txt", {["time"] = time})
		return Lang.get("lang_shop_go_out_sec", {x = time}),timeDes
	end
end

-- 判断shopTop是否有效
-- 1.default_create需要配置1；2.如果是皮肤商店，需要判断皮肤商店是否有商品在售
function ShopHelper.isShopTopValid(data)
	-- 判断是否显示
	if data.default_create ~= 1 then
		return false
	end
	
	local isSkinShop = false
	local skinIndex = 1
	for i1 = 1, ShopConst.MAX_ITEM_NUM do
		if data["shop_id"..i1] == ShopConst.SKIN_SHOP then
			isSkinShop = true
			skinIndex = i1
			break
		end
	end
	
	-- 不是皮肤商店，有效
	if not isSkinShop then
		return true
	end
	
	-- 是皮肤商店，需要判别是否有商品在售
	local goodsList, nextGoodsList = G_UserData:getShop():getItemList(ShopConst.SKIN_SHOP)
	goodsList = goodsList or {}
	local itemList = ShopDataHelper.getFixItemList(goodsList, skinIndex)
	if itemList and #itemList > 0 then
		return true
	end
	
	return false
end

function ShopHelper.getTopTabData()
	if ShopHelper.cacheShopTop then
		return ShopHelper.cacheShopTop
	end
	
	local tabData = {}
	for i = 1, ShopTop.length() do
		local data = ShopTop.indexOf(i)
		local valid = ShopHelper.isShopTopValid(data)
		if valid then
			local temp = {}
			temp.cfg = data
			table.insert(tabData,temp)
		end
	end
	
	ShopHelper.cacheShopTop = tabData
	
	return tabData
end

function ShopHelper.getTopTabIndexById(id)
	local index = 0
	
	local shopTopData = ShopHelper.getTopTabData()
	
	for i, v in ipairs(shopTopData) do
		local cfg = v.cfg
		index = index + 1
		for j = 1, ShopConst.MAX_ITEM_NUM do
			if cfg["shop_id"..j] == id then
				return index
			end
		end
	end

	return 1
end

function ShopHelper.getOpenTips(topData)
	local Shop = require("app.config.shop")
	--local cfg = require("app.config.shop_top").get(index)
	local FunctionLevel = require("app.config.function_level")
	--assert(cfg, "can't find id in shop_top.id = " .. index)
	local level = 999
	for i = 1, ShopConst.MAX_ITEM_NUM do
		local id = topData.cfg["shop_id"..i]
		if id and id ~= 0 then
			local funcId = Shop.get(id).function_id
			level = math.min(FunctionLevel.get(funcId).level, level) 
		end
	end
	return Lang.get("lang_shop_tips",{level = level})
end

function ShopHelper.getGoodsInfoAndShopIdByGoodsId(goodsId)
    local fixTab = require("app.config.shop_fix")
    local randomTab = require("app.config.shop_random_items")
    local count = fixTab.length()
    local goodsInfo = nil
    local shopId = nil
    for i = 1, count do
        local info = fixTab.indexOf(i)
		if info.id == goodsId then
			goodsInfo = info
			break
        end
    end
    if not goodsInfo then
        local count = randomTab.length()
        for i = 1, count do
            local info = randomTab.indexOf(i)
			if info.id == goodsId then
				goodsInfo = info
				break
            end
        end
        shopId = 10
    else
        shopId = goodsInfo.shop_id
	end
    return goodsInfo,shopId
end

function ShopHelper.getGoodsInfoAndShopIdByItemIdAndType(ItemId,itemType)
    local fixTab = require("app.config.shop_fix")
    local randomTab = require("app.config.shop_random_items")
    local count = fixTab.length()
    local goodsInfo = nil
    local shopId = nil
    for i = 1, count do
        local info = fixTab.indexOf(i)
        if info.value == ItemId and info.type == itemType then
			goodsInfo = info
			break
        end
    end
    if not goodsInfo then
        local count = randomTab.length()
        for i = 1, count do
            local info = randomTab.indexOf(i)
            if info.item_id == ItemId and info.item_type == itemType then
				goodsInfo = info
				break
            end
        end
        shopId = 10
    else
        shopId = goodsInfo.shop_id
    end
    return goodsInfo,shopId
end

function ShopHelper.showBuyTipView(title,content,callBack, showTip)
	if showTip then
		local TimeConst = require("app.const.TimeConst")
		local key = "drawCard"
		local user_key = "checkBox_"..key.."_"..G_UserData:getBase():getId()
		local day = cc.UserDefault:getInstance():getStringForKey(user_key)
		local curDay = G_UserData:getBase():getOpenServerDayNum(TimeConst.RESET_TIME_ZERO)
		local needTip = curDay ~= tonumber(day)

		if needTip then
			local popupCancelOk = require("app.ui.popup.PopupCancelOk").new(
				title,
				content,
				callBack,
				function()
				end
			)
			popupCancelOk:setOkText(Lang.get("common_vip_func_btn3"))
			popupCancelOk:setCancelText(Lang.get("common_vip_func_btn1"))
			popupCancelOk:addCheckBook(Lang.get("lang_pet_wish_not_ask_today"), key)
			popupCancelOk:openWithAction()
		else
			callBack()
		end
	else
		local popupCancelOk = require("app.ui.popup.PopupCancelOk").new(
			title,
			content,
			callBack,
			function()
			end
		)
		popupCancelOk:setOkText(Lang.get("common_vip_func_btn3"))
		popupCancelOk:setCancelText(Lang.get("common_vip_func_btn1"))
		popupCancelOk:openWithAction()
	end
end

return ShopHelper
