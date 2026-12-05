--奖励
local PopupRootAction = require("app.ui.popup.PopupRootAction")
local PopupGetRewards = class("PopupGetRewards", PopupRootAction)
local CSHelper = require("yoka.utils.CSHelper")
local AnimationConst = require("app.const.AnimationConst")
local AudioConst = require("app.const.AudioConst")
local RewardItem = require("app.scene.view.package.RewardItem")
local UIActionHelper = require("app.utils.UIActionHelper")
local UIHelper = require("yoka.utils.UIHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local UserDataHelper = require("app.utils.UserDataHelper")
local SoulCardHelper = require("app.scene.view.keepSake.keepSakeSoulCard.SoulCardHelper")

local LINE_ITEM_COUNT = 5 -- 一行5个ICON
local LINE_ITEM_BLACK = 12 -- 小物品横排间隔
local LINE_ITEM_BLACK_BIG = 32 -- 大item间隔
local LINE_ITEM_BLACK_V = 8 -- 物品竖排间隔
local LINE_ITEM_VERTICAL_BLACK = 142

local SINGLE_MAX_ITEMS = 10 -- 单次最大显示item个数

local ONE_LINE_OFFST_Y = -68
local ONE_LINE_OFFST_Y_2 = -63

local BIG_STYLE_NUMS = 5

local LINE_OFFSET = {
    [1] = 0,
    [2] = 58,
    [3] = 63
}

local TITLE_SRC = "txt_effect_gongxihuode"

function PopupGetRewards:ctor(callback,delayTime, autoClose,isAllBig,noShowSoulFrag, resource)
	self._delayTime = delayTime
    self._awards = nil
    self._fromText = nil
    self._tipsText = nil
    self._finishCallback = callback
    self._btn = nil
    self._layerColor = nil
    self._scrollView = nil
    self._commonContinueNode = nil
    self._itemShowTimes = 1
	self._isAllBig = isAllBig
    self._autoClose = autoClose and autoClose or false
	self._noShowSoulFrag = noShowSoulFrag
	self._layerTouchValid = true
	if not delayTime then
		self._canTouch = true
		if self._autoClose then
			self:runAction(cc.Sequence:create(cc.DelayTime:create(1),cc.CallFunc:create(function()
				self:close()
			end)))
		end
	else
		self._canTouch = false
		self:runAction(cc.Sequence:create(cc.DelayTime:create(delayTime),cc.CallFunc:create(function()
			self._canTouch = true
		end)))
	end

    if not resource then
        resource = {
            file = Path.getCSB("PopupGetRewards", "popup"),
            size = G_ResolutionManager:getDesignSize(),
            binding = {
                _btnCancel = {
                    events = {{event = "touch", method = "_onClickCancel"}}
                },
                _btnContinue = {
                    events = {{event = "touch", method = "_onClickContinue"}}
                },
            }
        }
    end
    PopupGetRewards.super.ctor(self, resource, false, true)
    self:setName("PopupGetRewards")
    self._isBig = false
end

function PopupGetRewards:onCreate()
	self._topBarBase:setVisible(false)
    self._itemNodes = {}
	self._itemNodeTouchValid = true
    UIActionHelper.playBlinkEffect2(self._imageDianjiguanbi)
    if self._imageDianjiguanbi and self._imageDianjiguanbi.setTouchEnabled then
        self._imageDianjiguanbi:setTouchEnabled(true)
        if self._imageDianjiguanbi.addClickEventListenerEx then
            self._imageDianjiguanbi:addClickEventListenerEx(function()
                self:_handleEmptySpaceTap()
            end)
        elseif self._imageDianjiguanbi.addClickEventListener then
            self._imageDianjiguanbi:addClickEventListener(function()
                self:_handleEmptySpaceTap()
            end)
        end
    end
    self:setShowFinish(false)
end

function PopupGetRewards:onEnter()
    self._itemShowTimes = 1
	
	G_AudioManager:playPopupGetRewardSound()
	
	self:_setBigItemTouchEnabled(true)
    -- Fallback anti-stuck: jika sequence sebelum self:open() tidak berjalan, pastikan isShowFinish aktif
    self:runAction(cc.Sequence:create(
        cc.DelayTime:create(0.45),
        cc.CallFunc:create(function()
            if not self:isShowFinish() then
                self:setShowFinish(true)
                self._isSpecialStop = true
                if G_SignalManager then
                    G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_ENTER_GET_REWARD)
                end
            end
        end)
    ))
end

function PopupGetRewards:_fastForwardShow()
    self:setShowFinish(true)
    self._isSpecialStop = true
    for i = 1, #(self._itemWidgets or {}) do
        local w = self._itemWidgets[i]
        if w then
            pcall(function()
                if w.stopApearAction then
                    w:stopApearAction()
                else
                    w:stopAllActions()
                end
                w:setOpacity(255)
                w:setScale(1)
                w:setVisible(true)
                if not (G_TutorialManager and G_TutorialManager:isDoingStep()) then
                    w:setTouchEnabled(self._itemNodeTouchValid ~= false)
                end
            end)
        end
    end
    if self.signal then
        pcall(function() self.signal:dispatch("anim") end)
    end
    if G_SignalManager then
        pcall(function() G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_ENTER_GET_REWARD) end)
    end
end

function PopupGetRewards:_handleEmptySpaceTap()
    if self:isShowFinish() ~= true then
        self:_fastForwardShow()
        if self._totalAwards and #self._totalAwards > 0 then
            return
        end
    end
    if self._isSpecialMode then
        if self._isSpecialStop then
            if self._canTouch and self._layerTouchValid then
                self:close()
            end
        else
            self:_fastForwardShow()
        end
        return
    end
    if self._totalAwards and #self._totalAwards > 0 then
        self:_show()
    else
        if not self._canTouch then
            return
        end
        if not self._layerTouchValid then
            return
        end
        self:close()
    end
end

function PopupGetRewards:_setBigItemTouchEnabled(enabled)
	if self._isBig then
		local actions = {}
		actions[1] = cc.DelayTime:create(0.5)
		actions[2] = cc.CallFunc:create(function()
			for i = 1, #(self._itemWidgets or {}) do
				self._itemWidgets[i]:setTouchEnabled(enabled and self._itemNodeTouchValid)
			end
		end)
		self:runAction(cc.Sequence:create(actions))
	end
end

function PopupGetRewards:onClose(...)
    -- body
	pcall(function()
        G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_STAGE_REWARD)
    end)
	
    if self._finishCallback then
        pcall(self._finishCallback)
    end
    pcall(function()
        G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_CLOSE_GET_REWARDS)
        local TutorialBehaviorHelper = require("app.scene.view.tutorial.TutorialBehaviorHelper")
        if TutorialBehaviorHelper.equipPreDone() then
            G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_GO_TUTORIAL)
        end
    end)
end

function PopupGetRewards:onExit()
	self:stopAllActions()
end

function PopupGetRewards:onCleanup()
    G_EffectGfxMgr:clearSpriteFrames(self.__cname)
end

function PopupGetRewards:_updateAwards(rewardParentNodes, awards)
    rewardParentNodes:removeAllChildren()
    local itemScale = 1
    ---缩放80%
    local itemWidgets = {}
    local lineNum = math.ceil(#awards / LINE_ITEM_COUNT)
    --行数
    local maxCol = lineNum <= 1 and #awards or LINE_ITEM_COUNT
    local commonTemSize = cc.size(0, 0)

    local black = LINE_ITEM_BLACK
    if self._isBig then
        black = LINE_ITEM_BLACK_BIG
    end

    self._infoList = {}

    local FramentCfg = require("app.config.fragment")
    local SoulCfg = require("app.config.soul")
    local ImmortalArtifactCfg = require("app.config.immortal_artifact")
    local soulFrag = {}
    local soulNums = {} --本次获得的核心神魂数量
    for i = 1, #awards do
        local award = awards[i]
        if award.type == TypeConvertHelper.TYPE_HERO_SOUL then
            local cfg = SoulCfg.get(award.value)
            if cfg.shape == 0 then
                if soulNums[cfg.name_id] == nil then
                    soulNums[cfg.name_id] = 0
                end
                soulNums[cfg.name_id] = soulNums[cfg.name_id] + award.size
            end
        end
    end

    for i = 1, #awards do
        local award = awards[i]

        local showSoulFrag = false
        if award.type == TypeConvertHelper.TYPE_HERO_SOUL then
            local cfg = SoulCfg.get(award.value)
            if soulNums[cfg.name_id] then
                -- 核心
                if award.size > 1 then
                    showSoulFrag = true
                else
                    local fraNum = FramentCfg.get(cfg.fragment_id).fragment_num
                    local bagNum = G_UserData:getFragments():getFragNumByID(cfg.fragment_id) + fraNum
                    local curNum = soulNums[cfg.name_id] * fraNum
                    if bagNum == curNum then
                        if soulFrag[cfg.name_id] then
                            -- 首次拿到，有多个，第一个整，其余转化为碎片
                            showSoulFrag = true
                        end
                    else
                        -- 有此神魂
                        showSoulFrag = true
                    end
                end
                soulFrag[cfg.name_id] = true
            end
        elseif award.type == TypeConvertHelper.TYPE_IMMORTAL_ARTIFACT then
            local ImmortalArtifactHelper = require("app.scene.view.immortalArtifact.ImmortalArtifactHelper")
            local cfg = ImmortalArtifactCfg.get(award.value)
            local have = G_UserData:getImmortalArtifact():haveImmortalArtifact(cfg.id) 
            if not have then
                local ownNum = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_FRAGMENT,cfg.fragment)
                local needNum = FramentCfg.get(cfg.fragment).fragment_num
                local lastOwnNum = ownNum - award.size * needNum
                if lastOwnNum >= needNum then
                    have = true
                end
            end
           if not have then
                if award.size > 1 then
                    showSoulFrag = true
                end
            else
                showSoulFrag = true
            end
        end

        local itemNode, itemSize = self:_instancItemNode(award, showSoulFrag)
        rewardParentNodes:addChild(itemNode)

        table.insert(self._itemNodes,itemNode)
        -- 行数
        local currLineNum = math.ceil(i / LINE_ITEM_COUNT)
        --
        local currCol = i % LINE_ITEM_COUNT
        currCol = currCol == 0 and LINE_ITEM_COUNT or currCol

        local x = (currCol - 1) * itemSize.width * itemScale + (currCol - 1) * black
        local y =
            (lineNum - currLineNum + 1) * itemSize.height * itemScale + (lineNum - currLineNum) * LINE_ITEM_BLACK_V - 20

        --补上最后一排的道具名
        itemNode:setPositionX(x + itemSize.width * itemScale * 0.5)
        if self._isBig then
            itemNode:setPositionY(y + itemSize.height * itemScale * 0.5 + 50)
            itemNode:showEffect(self)
        else
            itemNode:setPositionY(y + itemSize.height * itemScale * 0.5)
        end
        itemNode:setScale(itemScale)
        itemWidgets[i] = itemNode
        commonTemSize = itemSize

        -- itemNode:retain()
    end

    local totalW = maxCol * commonTemSize.width * itemScale + math.max(maxCol - 1, 0) * black
    local totalH = lineNum * commonTemSize.height * itemScale + math.max(lineNum - 1, 0) * LINE_ITEM_BLACK_V

    if lineNum > 0 then
        totalH = totalH + LINE_ITEM_BLACK_V + 20
    --补上最后一排的道具名
    end

    rewardParentNodes:setContentSize(cc.size(totalW, totalH))
    return itemWidgets
end

function PopupGetRewards:_bigItemAppear(item)
    item:appearAction(nil,false)
end

function PopupGetRewards:_miniItemAppear(item, line, i)
	local delayTime = cc.DelayTime:create(0.1 * line + 0.1)
	item:setOpacity(0)
	local fade = cc.FadeIn:create(0.5)
	local sequence = cc.Sequence:create(delayTime, fade)
	item:runAction(sequence)
end

function PopupGetRewards:_instancItemNode(award, showSoulFrag)
    local itemNode = nil
    if not self._isBig then
		if rawget(award,"isMountData") then
			local itemNode = CSHelper.loadResourceNode(Path.getCSB("CommonMountIcon", "common"))
			itemNode:updateUIByUnitData(award.data)
		elseif award.type == TypeConvertHelper.TYPE_AVATAR then
			itemNode = require("app.ui.component.ComponentIconHelper").createIcon(award.type, award.value, award.size)
			itemNode:setBgScale(0.5)
		else
			local extra = rawget(award, "isExtra")
			itemNode = require("app.ui.component.ComponentIconHelper").createIcon(award.type, award.value, award.size,award.keepsake or nil, extra or nil)
			itemNode:hideWayToTip()
			itemNode:showName(false, 80)
			UIHelper.initCascadeOpacity(itemNode)
            if award.type == TypeConvertHelper.TYPE_SOUL_CARD then
            	if award.soul_card_id and award.soul_card_id ~= 0 then
	            	itemNode:setUuID(award.soul_card_id) 
	            	itemNode:setIconStar(true)
	            	local unit = SoulCardHelper.getSoulCardDataByUuid(award.soul_card_id)
					itemNode:setIconKeepSake(true,unit)
				end
            end
		end
    else
		if self._noShowSoulFrag then
			showSoulFrag = false
		end
		if rawget(award,"isMountData") then
			itemNode = CSHelper.loadResourceNode(Path.getCSB("CommonMountBigIcon", "common"))
			itemNode:updateUIByUnitData(award.data)
		else
			itemNode = RewardItem.new(nil,showSoulFrag)
			itemNode:updateUI(award)
			itemNode._item._itemTemplate:getIconTemplate():hideWayToTip()
			itemNode:setNodeInstrumentVisible(false)
			if award.type == TypeConvertHelper.TYPE_SOUL_CARD then
				if award.soul_card_id and award.soul_card_id ~= 0 then
					local unit = SoulCardHelper.getSoulCardDataByUuid(award.soul_card_id)
					itemNode:updateSoulCardData(unit)
				end
			end
		end
    end
    if G_TutorialManager:isDoingStep() then -- 引导里不能点
        itemNode:setTouchEnabled(false)
    else
        itemNode:setTouchEnabled(true)
    end
    itemNode:setSwallowTouchesEnabled(true)
    local itemSize = itemNode:getPanelSize()
    return itemNode, itemSize
end

-- 自动合并相同的道具
function PopupGetRewards:showRewardsWithAutoMerge(awards, finishCallback, banSort, zorder)
    local tempAwards = {}
    local keyMap = {}
    for k, v in ipairs(awards) do
        local key = string.format("%s_%s", v.type, v.value)
        if v.type == TypeConvertHelper.TYPE_HERO then
            key = k .. "_"
        end
		if v.type == TypeConvertHelper.TYPE_KEEPSAKE then
			key = key .. k
		end
        local isExtra = rawget(v, 'isExtra') or false
        local index = keyMap[key]
        if not index then
            index = k
            keyMap[key] = index
            local temp = {}
            temp.type = v.type
            temp.value = v.value
            temp.isExtra = isExtra
            temp.size = 0
			temp.keepsake = v.keepsake or nil
            tempAwards[index] = temp
        end
        tempAwards[index].size = tempAwards[index].size + v.size
    end
    local list = {}
    for k, v in pairs(tempAwards) do
        table.insert(list, v)
    end
    self:show(list, nil, nil, finishCallback, banSort, nil, zorder)
end

function PopupGetRewards:showRewards(awards, finishCallback, banSort, banMerge, zorder)
    if banMerge then
        self:show(awards, nil, nil, finishCallback, banSort, nil, zorder)
    else
        self:showRewardsWithAutoMerge(awards, finishCallback, banSort, zorder)
    end
end

function PopupGetRewards:_createTouchLayer()
    --创建屏蔽层
    local UIConst = require("app.const.UIConst")
    local numAlpha = UIConst.COMMON_POP_BASE_COVER_OPACITY
    local layerColor = cc.LayerColor:create(cc.c4b(0, 0, 0, 255 * numAlpha))
    layerColor:setIgnoreAnchorPointForPosition(false)
    layerColor:setTouchMode(cc.TOUCHES_ONE_BY_ONE)
    layerColor:setTouchEnabled(true)

    layerColor:registerScriptTouchHandler(
        function(event, x, y)
            if event == "began" then
                return true
            elseif event == "ended" then
                self:_handleEmptySpaceTap()
            end
        end
    )
    self._touchNode:addChild(layerColor)
    self._layerColor = layerColor
end

function PopupGetRewards:_splitAwards()
    local result = {}
	local count = self._isAllBig == true and LINE_ITEM_COUNT or SINGLE_MAX_ITEMS
    for i = 1, count do
        if #self._totalAwards > 0 then
            table.insert(result, self._totalAwards[1])
            table.remove(self._totalAwards, 1)
        end
    end
    return result
end

function PopupGetRewards:_show(noEffect)
    local awards = self:_splitAwards()
    if #awards > 0 then
        if noEffect then
            self:_showSpecialEffect(awards)
        else
            self:_onlyShow(awards)
        end
    end
end

function PopupGetRewards:_filterAwards(awards)
    local result = {}
    for _, award in pairs(awards) do
        if award.size > 0 then
            table.insert(result, award)
        end
    end
    return result
end

---==========================
---获取奖励弹窗，但以类似提示的样式弹出
---@awards 奖励列表
---@text01 获得来源提示文字
---@text02 tips文字
---@finishCallback 结束回调
---==========================
function PopupGetRewards:showMountRewards(awards)
	self:show(awards,nil,nil,nil,true)
	for i, item in ipairs(self._itemWidgets) do
		item:showMountFlag()
	end
end

-- 要展示坐骑奖励
function PopupGetRewards:showMountRebornAwards(mountData,awards)
	self._totalAwards = self:_filterAwards(awards)
	table.insert(self._totalAwards,1,{isMountData = true,data = mountData})
	self._isBig =  #self._totalAwards <= BIG_STYLE_NUMS
	
	self:_createTouchLayer()
	self._commonBase:resetContent(
		TITLE_SRC,
		function()
			
		end,
		self.__cname
	)

	self:_show()

	self:open()
end

function PopupGetRewards:showSoulCardRewards(soulCardIds)
	local awards = {}
	local datas = G_UserData:getSoulCardData():getSoulCardDatas()
	for k,v in ipairs(soulCardIds) do
		local unitData = datas[v]
		local info = {}
		info.type = TypeConvertHelper.TYPE_SOUL_CARD
		info.value = unitData:getBase_id()
		info.size = 1
        info.soul_card_id = v
		table.insert(awards,info)
	end

	self:show(awards)
end

-- 如果奖励有法术，并且法术已经有了，转换成对应的资源
function PopupGetRewards:_resetAwards(awards)
	local temp = {}
	
	local MagicSpell = nil
	local MagicCost = nil
	local MagicLevel = nil
	local MagicTemplateNormal = nil
	local MagicTemplateHigh = nil
	local HeroCfg = nil
	
	local ITEM_ID = {
		[4] = 197,
		[5] = 192,
		[6] = 195,
		[7] = 196	
	}
	
	local extraAward = nil
	
	for i, v in pairs(awards) do
		if v.type == TypeConvertHelper.TYPE_SPELLS and G_UserData:getSpells():isHaveSpells(v.value) then
			if not MagicSpell then
				MagicSpell = require("app.config.magic_spell")
			end
			if not MagicLevel then
				MagicLevel = require("app.config.magic_level")
			end
			local magicCfg = MagicSpell.get(v.value)
			local levelCfg = MagicLevel.get(v.value,1)
			local magicType = magicCfg.type
			local templateId = levelCfg.cost_template
			
			if magicType == 1 then
				-- 普通法术
				if not MagicTemplateNormal then
					MagicTemplateNormal = require("app.config.magic_cost_template")
				end
				
				local costCfg = MagicTemplateNormal.get(templateId)
				
				local heroId = magicCfg.hero_id
				if not HeroCfg then
					HeroCfg = require("app.config.hero")
				end
				
				local fragId = HeroCfg.get(heroId).fragment_id
				table.insert(temp,{type = TypeConvertHelper.TYPE_FRAGMENT,value = fragId,size = costCfg.same_num})
				
				if costCfg.any_color ~= 0 then
					local itemId = ITEM_ID[costCfg.any_color]
					table.insert(temp,{type = TypeConvertHelper.TYPE_ITEM,value = itemId,size = costCfg.any_num})
				end
			else
				if not MagicTemplateHigh then
					MagicTemplateHigh = require("app.config.magic_cost_correlative")
				end
				
				local costCfg = MagicTemplateHigh.get(templateId)
				for i = 1, 4 do
					if costCfg["consume"..i] ~= 0 then
						table.insert(temp,{type = TypeConvertHelper.TYPE_FRAGMENT,value = costCfg["consume"..i],size = costCfg["consume_num"..i]})
					end
				end
				
				if costCfg.any_color ~= 0 then
					local itemId = ITEM_ID[costCfg.any_color]
					table.insert(temp,{type = TypeConvertHelper.TYPE_ITEM,value = itemId,size = costCfg.any_num})
				end
				
				if costCfg.any_color2 ~= 0 then
					local itemId = ITEM_ID[costCfg.any_color2]
					table.insert(temp,{type = TypeConvertHelper.TYPE_ITEM,value = itemId,size = costCfg.any_num2})
				end
			end
		else
			table.insert(temp,v)
		end
	end
	
	if extraAward then
		table.insert(temp,extraAward)
	end
	return temp
end

function PopupGetRewards:show(awards, fromText, tipsText, finishCallback, banSort, noEffect, zorder)
	self._isSpecialMode = false
	local tempAwards = self:_resetAwards(awards)
    self._totalAwards = self:_filterAwards(tempAwards)
    if #self._totalAwards <= 0 then
        return
    end
    local DropHelper = require("app.utils.DropHelper")
    if not banSort then
        self._totalAwards = DropHelper.sortDropList(self._totalAwards)
    end
    self._isBig =  #self._totalAwards <= BIG_STYLE_NUMS
	if self._isAllBig then
		self._isBig = true
	end
    if finishCallback then
        self._finishCallback = finishCallback
    end
    self._fromText = fromText or TITLE_SRC
    self._tipsText = tipsText
    self._banSort = banSort

    self:_createTouchLayer()
    self._commonBase:resetContent(
        self._fromText,
        function()
            --self:_show(noEffect)
        end,
        self.__cname
    )

	self:_show(noEffect)
	
    self:open(zorder)
end

function PopupGetRewards:showJust(awards, finishCallback)
    self._isSpecialMode = true
    self._totalAwards = awards
    if #self._totalAwards <= 0 then
        return
    end
    self._isBig = #self._totalAwards <= BIG_STYLE_NUMS
	if self._isAllBig then
		self._isBig = true
	end
    if finishCallback then
        self._finishCallback = finishCallback
    end
    self:_createTouchLayer()
    self._commonBase:resetContent(
        TITLE_SRC,
        function()
            --self:_show(true)
        end,
        self.__cname
    )
	
	self:_show(true)
    self._layerColor:registerScriptTouchHandler(
        function(event, x, y)
            if event == "began" then
                return true
            elseif event == "ended" then
                self:_handleEmptySpaceTap()
            end
        end
    )
    self:open()
end

function PopupGetRewards:_showSpecialEffect(awards)
    self._rewardsNode = self:getChildByName("rewardsNode")
    if not self._rewardsNode then
        self._rewardsNode = ccui.Widget:create()
        self._rewardsNode:setCascadeOpacityEnabled(true)
        self._rewardsNode:setName("rewardsNode")
        self:addChild(self._rewardsNode)
    end
    self._itemWidgets = self:_updateAwards(self._rewardsNode, awards)
    if self._isBig then
        self._rewardsNode:setPosition(0, ONE_LINE_OFFST_Y)
    else
        local lineNum = math.ceil(#awards / LINE_ITEM_COUNT)
        self._rewardsNode:setPosition(0, ONE_LINE_OFFST_Y_2 * (lineNum) + LINE_OFFSET[lineNum])
    end
    for i = 1, #self._itemWidgets do
        self._itemWidgets[i]:stopAllActions()
        self._itemWidgets[i]:appearAction(0.03 * (i - 1))
    end
    self:setShowFinish(true)
    G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_ENTER_GET_REWARD)
    local delay = cc.DelayTime:create(0.03 * #self._itemWidgets + 0.4)
    local sequen =
        cc.Sequence:create(
        delay,
        cc.CallFunc:create(
            function()
                self._isSpecialStop = true
            end
        )
    )
    self:runAction(sequen)
end

function PopupGetRewards:_onlyShow(awards, fromText, tipsText, finishCallback, banSort)
    G_AudioManager:playSoundWithId(AudioConst.SOUND_POPUP_REARD)
    self:setShowFinish(false)

    self:playEffectNode(awards, formText, tipsText, finishCallback, banSort)
end

function PopupGetRewards:isAnimEnd()
    return self:isShowFinish()
end
--出现动画
function PopupGetRewards:itemAppearAction(delayTime)
    local time = AnimationConst.FRAME_RATE
    return cc.Sequence:create(
        cc.DelayTime:create(delayTime),
        cc.ScaleTo:create(0, 0.7),
        cc.Show:create(),
        cc.CallFunc:create(
            function(...)
                if self._itemShowTimes > 10 then --音效只能播放10次
                    return
                end
                -- G_AudioManager:playSoundWithId(AudioConst.SOUND_GET_ONE_REARD)
                self._itemShowTimes = self._itemShowTimes + 1
            end
        ),
        cc.Spawn:create(cc.ScaleTo:create(time, 1), cc.FadeIn:create(time))
    ), time
end

function PopupGetRewards:playEffectNode(awards, formText, tipsText, finishCallback, banSort)
    local function callback()
        print("[ --------------- 363 -------------- ]")
        assert(awards or type(awards) == "table", "Invalid awards " .. tostring(awards))

        if #awards == 0 then
            print("awards length is 0")
            return
        end

        --创建奖励父节点
        self._rewardsNode = self:getChildByName("rewardsNode")
        if not self._rewardsNode then
            self._rewardsNode = ccui.Widget:create()
            self._rewardsNode:setCascadeOpacityEnabled(true)
            self._rewardsNode:setName("rewardsNode")
            self:addChild(self._rewardsNode)
        end

        self._itemWidgets = self:_updateAwards(self._rewardsNode, awards)
        if self._isBig then
            self._rewardsNode:setPosition(0, ONE_LINE_OFFST_Y)
        else
            local lineNum = math.ceil(#awards / LINE_ITEM_COUNT)
            self._rewardsNode:setPosition(0, ONE_LINE_OFFST_Y_2 * (lineNum) + LINE_OFFSET[lineNum])
        end
        local delayTime = 0.03
        if self._isBig then
            for i = 1, #self._itemWidgets do
                self:_bigItemAppear(self._itemWidgets[i])
            end
        else
            delayTime = math.ceil(#self._itemWidgets / LINE_ITEM_COUNT) * 0.1 + 0.4
            for i = 1, #self._itemWidgets do
                self:_miniItemAppear(self._itemWidgets[i], math.ceil(i / LINE_ITEM_COUNT), i)
            end
        end
        local delay = cc.DelayTime:create(delayTime + 0.5)
        local sequence =
            cc.Sequence:create(
            delay,
            cc.CallFunc:create(
                function()
                    self.signal:dispatch("anim")
                    self:setShowFinish(true)
                    G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_ENTER_GET_REWARD)
                end
            )
        )
        self:runAction(sequence)
    end
    callback()
end

function PopupGetRewards:getItemWidgets()
    return self._itemWidgets
end

function PopupGetRewards:onTouchHandler(event, x, y)
	if not self._canTouch then
		return
	end
	
	PopupGetRewards.super.onTouchHandler(self,event, x, y)
end

function PopupGetRewards:_onClickCancel()
	if self._continueCancelCallback then
		self._continueCancelCallback(false)
	end
	self:close()
end

function PopupGetRewards:_onClickContinue()
	self._finishCallback = nil
	if self._continueCancelCallback then
		self._continueCancelCallback(true)
	end
	self:close()
end

function PopupGetRewards:showContinueCancelButton(cancelStr,confirmStr,callback)
	self._continueCancelCallback = callback
	self._finishCallback = callback
	self._btnCancel:setVisible(true)
	self._btnContinue:setVisible(true)
	
	self._btnCancel:setString(cancelStr)
	self._btnContinue:setString(confirmStr)
end

function PopupGetRewards:setLayerTouchValid(valid)
	self._layerTouchValid = valid
end

function PopupGetRewards:setContinueNodeVisible(visible)
	self._imageDianjiguanbi:setVisible(visible)
end

function PopupGetRewards:updateTopBar(topbarId)
	self._topBarBase:updateUI(topbarId)
	self._topBarBase:hideBack()
	self._topBarBase:setVisible(true)
end

function PopupGetRewards:updateContinueCost(itemType,itemValue,labelNum,labelColor)
	self._nodeContinueCost:setVisible(true)
	local itemParams = TypeConvertHelper.convert(itemType,itemValue)
	self._imgCost:ignoreContentAdaptWithSize(true)
	self._imgCost:loadTexture(itemParams.icon_mini)
	
	self._textCost:setString(labelNum)
	self._textCost:setColor(labelColor)
	
	local width1 = self._imgCost:getContentSize().width
	local width2 = self._textCost:getContentSize().width
	local totalWidth = width1 + width2 + 5
	self._imgCost:setPositionX(-totalWidth * 0.5)
	self._textCost:setPositionX(-totalWidth * 0.5 + width1 + 5)
end

function PopupGetRewards:setItemNodeToucnEnabled(enabled)
    for i, itemNode in ipairs(self._itemNodes) do
        itemNode:setTouchEnabled(false)
    end
	
	self._itemNodeTouchValid = enabled
end

return PopupGetRewards
