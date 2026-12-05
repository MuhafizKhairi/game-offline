--@ Module: 阵容主界面
--@ Author: Duangx
--@ Date: 2019-09-12 15:41:17

local ViewBase = require("app.ui.ViewBase")
local TeamView = class("TeamView", ViewBase)

local TeamHeroNode = require("app.scene.view.team.TeamHeroNode")
local TeamViewHelper = import(".TeamViewHelper")
local TeamConst = require("app.const.TeamConst")
local PopupChooseHeroHelper = require("app.ui.popup.PopupChooseHeroHelper")
local TeamHeroIcon = import(".TeamHeroIcon")
local TeamDataHelper = require("app.utils.data.TeamDataHelper")
local AttrDataHelper = require("app.utils.data.AttrDataHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local HeroBackground = require("app.scene.view.hero.HeroBackground")
local HideUILogic = require("app.scene.view.team.HideUILogic")
local AvatarDataHelper = require("app.utils.data.AvatarDataHelper")
local HeroAwakenLevel = require("app.scene.view.heroAwaken.HeroAwakenLevel2")
local HeroAwakenHelper = require("app.scene.view.heroAwaken.HeroAwakenHelper")
local HeroDataHelper = require("app.utils.data.HeroDataHelper")
local EffectConst = require("app.const.EffectConst")
local UIHelper = require("yoka.utils.UIHelper")
local HeroConst = require("app.const.HeroConst")
local HeroRes = require("app.config.hero_res")
local Hero = require("app.config.hero")
local RedPointHelper = require("app.data.RedPointHelper")
local ChapterConst = require("app.data.chapter.ChapterConst")
local TeamViceIcon = require("app.scene.view.team.TeamViceIcon")
local HeroTrainLayer = require("app.scene.view.heroTrain.HeroTrainLayer")
local MOUDULE_NUM = 5

--local lfunctimer = require("app.utils.lfunctimer")

function TeamView:ctor(pos,breakUnvalidInfo)
    self._pos = pos or 1
    self._intervalTime = 0
	self._breakUnValidInfo = breakUnvalidInfo
	self._pageTouch = false
    local resource = {
        file = Path.getCSB("TeamView", "team"),
        size = G_ResolutionManager:getDesignSize(),
        binding = {
            _btnEmbattle = {
                events = {{event = "touch", method = "_onEmbattleClick"}}
            },
			_btnUpJin = {
				events = {{event = "touch", method = "_onClickRedUpGold"}}
			},
			_imgColorBg = {
				events = {{event = "touch", method = "_onOpenSelect"}}
			}
			
        }
    }
    self:setName("TeamView")
    TeamView.super.ctor(self, resource)
end

function TeamView:onCreate()
    --属性详情
    -- TeamViewHelper.createDebugAttrButton(self)
	self._nodeSelect:setVisible(false)--if 1 then return end
	self._listViewLineup:setPositionY(545)
	UIHelper.attachBtnPressAction(self._btnEmbattle)
    self:_initCurPos()
    self:_initRegularView()
    self:_initContent()
    self:_initListView()
	self._pageView:setScrollDuration(0.3)
    self._pageView:addEventListener(handler(self, self._onPageViewEvent))
    self._heroBack = HeroBackground.new(self._nodeHeroEffect, self._imageBg)

    self._awakenLv = HeroAwakenLevel.new(self._awakenLvNode,EffectConst.VIEW_TEAM)
	self._awakenLv:showInitVib()
	self._awakenPanel:addTouchEventListener(handler(self, self._onAwakenPanelTouch))
	
    self._isFirstEntered = true
    self._playIdles = {}
    if CONFIG_SHOW_ATTR then
        TeamViewHelper.createDebugAttrButton(self._panelDesign)
    end
    G_UserData:getAttr():recordPowerWithKey(FunctionConst.FUNC_TEAM)
	UIHelper.adaptLabelContentNoSplit(self._textEmbattle,86,42,20,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	
	self._textUpJin:setString(Lang.get("lang_hero_up_gold_11"))
	UIHelper.adaptLabelContentNoSplit(self._textUpJin,118,46,22,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_CENTER)
	
	UIHelper.attachBtnPressAction(self._btnUpJin)
	
	self:_initSelectPage()
end


function TeamView:hideUI(hide)
    self._heroNode:setVisible(not hide)
    self._listViewLineup:setVisible(not hide)
    self._topbarBase:setVisible(not hide)
    self._btnEmbattle:setVisible(not hide)
    self._nodePower:setVisible(not hide)
    -- self._imageListBg:setVisible(not hide)
    local scene = G_SceneManager:getRunningScene()
    local aimApear = ccui.Helper:seekNodeByName(scene, "AimGuideAperture")
    if aimApear then
        aimApear:setVisible(not hide)
    end
end

function TeamView:isUIVisible()
    return self._heroNode:isVisible()
end

function TeamView:onEnter(reInit)
    -- G_Profiler:activate()
    -- lfunctimer.start() -- set hook on "call"s and "return"s
	if self._trainLayer then
		return
	end
    G_SignalManager:beginCache(self.__cname)
    G_SignalManager:add(SignalConst.EVENT_CHANGE_HERO_FORMATION_SUCCESS, handler(self, self._onEventChangeHeroFormation))
    G_SignalManager:add(SignalConst.EVENT_CHANGE_HERO_TEAM_SUCCESS, handler(self, self._onEventChangeHeroTeamSuccess))
    --穿戴装备的回调
    G_SignalManager:add(SignalConst.EVENT_EQUIP_ADD_SUCCESS, handler(self, self._onEventAddEquip))
    --卸下装备的回调
    G_SignalManager:add(SignalConst.EVENT_EQUIP_CLEAR_SUCCESS, handler(self, self._onEventClearEquip))
    --一键强化的回调
    G_SignalManager:add(SignalConst.EVENT_EQUIP_SUPER_UPGRADE_SUCCESS, handler(self, self._onEventEquipSuperUpSuccess))
    --穿戴宝物的回调
    G_SignalManager:add(SignalConst.EVENT_TREASURE_ADD_SUCCESS, handler(self, self._onEventTreasureAddSuccess))
    --卸下宝物的回调
    G_SignalManager:add(SignalConst.EVENT_TREASURE_REMOVE_SUCCESS, handler(self, self._onEventTreasureClearSuccess))
    --穿戴神兵
    G_SignalManager:add(SignalConst.EVENT_INSTRUMENT_ADD_SUCCESS, handler(self, self._onEventAddInstrument))
    --从合击激活返回的回调
    G_SignalManager:add(SignalConst.EVENT_PUSH_ACTIVE_JOINT, handler(self, self._onEventPushActiveJoint))
    -- 断线重连
    -- G_SignalManager:add(SignalConst.EVENT_RECV_ROLE_INFO, handler(self, self._onEventRecvRoleInfo))
    G_SignalManager:add(SignalConst.EVENT_RECV_FLUSH_DATA, handler(self, self._onEventRecvRoleInfo))
    G_SignalManager:add(SignalConst.EVENT_SPELLS_EQUIP_SUCCESS, handler(self, self._onEventSpellsEquipSucces))
    G_SignalManager:add(SignalConst.EVENT_SPELLS_CLEAR_SUCCESS, handler(self, self._onEventSpellsClearSuccess))
    
	-- 坐骑上阵
	G_SignalManager:add(SignalConst.EVENT_MOUNT_UP_SUCCESS, handler(self,self._onEventMountUpSuccess))
	G_SignalManager:add(SignalConst.EVENT_HERO_GOD_BOUND_ACTIVE, handler(self, self._onBoundActive))
	
	G_SignalManager:add(SignalConst.EVENT_HERO_RED_UP_GOLD, handler(self, self._onHeroUpGold))
	
	
	G_SignalManager:add(SignalConst.EVENT_SUBSTITUTE_LINEUP_SUCCESS, handler(self, self._onHeroViceUpSuccess))
	G_SignalManager:add(SignalConst.EVENT_SUBSTITUTE_LINK_SUCCESS,   handler(self, self._onSubstituteLinkSuccess))
	G_SignalManager:add(SignalConst.EVENT_SUBSTITUTE_UNLINK_SUCCESS, handler(self, self._onSubstituteUnlinkSuccess))
	G_SignalManager:add(SignalConst.EVENT_SUBSTITUTE_SLOT_UNLOCK, handler(self, self._onSubstituteSlotUnlock))
	
	
	G_SignalManager:endCache()
	self._pageView:setPositionX(-95)
    self:hideUI(false)
    self:_updateData()
    self:_initPageView(reInit)
    self:_updateListView(true)
    self:_updateRedPoint()
    self:_doEnterEffect()
    --self:_updatePower()		-- 重复调用了,_updateContent有调用
    self:_updateContent()
    self:_checkFirst()
    self:playHappy()
    self._isFirstEntered = false

    require("app.scene.view.heroTrain.CommonLayout").new()
    -- G_Profiler:deactivate()
    -- G_Profiler:print_results()
	
	self:_checkHeroBreakState()
	self:_showViceNode(true)
end

function TeamView:_checkHeroBreakState()
	if self._breakUnValidInfo then
		if self._breakUnValidInfo.type == ChapterConst.BREAK_TYPE_NUM_UNVALID then
			self._listViewLineup:onItemSelect(self._breakUnValidInfo.index)
			local nextHeroIcon = self._teamHeroIconList[self._breakUnValidInfo.index + 1]
			if nextHeroIcon then
				nextHeroIcon:showBreakUnvalidEffect()
			end

		else
			self._listViewLineup:onItemSelect(self._breakUnValidInfo.index)
			--local heroId = G_UserData:getTeam():getHeroIdWithPos(self._breakUnValidInfo.index)
			--G_SceneManager:showScene("heroTrain", HeroConst.HERO_RANGE_TYPE_2, HeroConst.HERO_TRAIN_BREAK, heroId)
			self._heroNode:checkHeroBreakState(self._breakUnValidInfo)
		end
	end

	self._breakUnValidInfo = nil
end

function TeamView:_checkFirst()
    if not self._isFirstEntered then
        self._heroNode:checkPrompt()
    end
end

function TeamView:_updateData()
	
	self._iconData = {}
	self._showHeroDatas = {}
	
    local showData = TeamViewHelper.getHeroShowData()
	local viceShowData = TeamViewHelper.getHeroViceShowData()
	
	for k, v in pairs(showData) do
		table.insert(self._showHeroDatas,v)
	end
	
	for k, v in pairs(viceShowData) do
		table.insert(self._showHeroDatas,v)
	end
	
	local iconData = TeamViewHelper.getHeroIconData()
	local viceIconData = TeamViewHelper.getHeroViceIconData()
	
	for k, v in pairs(iconData) do
		table.insert(self._iconData,v)
	end
	
	for k, v in pairs(viceIconData) do
		table.insert(self._iconData,v)
	end
end

function TeamView:_updateRedPoint()
    local red = G_UserData:getTeam():getRedPoint(FunctionConst.FUNC_REINFORCEMENTS, 1)
    self._redPointEmbattle:setVisible(red)
    self._listViewLineup:updateRedPoint(self._pos)
	
	self:_updateAwakenRedPoint()
end

function TeamView:_updateAwakenRedPoint(curPos)
	
	curPos = curPos or G_UserData:getTeam():getCurPos()
	local heroData = self._showHeroDatas[curPos].unitData
	local redAwaken = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_AWAKEN, heroData)
	self._awakenRed:setVisible(redAwaken)
end

function TeamView:onExit()
    G_SignalManager:removeCache(self.__cname)
    self._listViewLineup:format()
    self._heroNode:resetPos()
    self._panelMask:setVisible(false)
end

function TeamView:onCleanup()
    G_EffectGfxMgr:clearSpriteFrames(EffectConst.VIEW_TEAM)
    self._heroBack:clearSpriteFrames()
end

--初始化pos，默认设置第一位
function TeamView:_initCurPos()
    local state = G_UserData:getTeam():getStateWithPos(self._pos)
    G_UserData:getTeam():setCurPos(self._pos)
    if state == TeamConst.STATE_OPEN then
        G_UserData:getTeam():setCurPos(1)
    end
end

--初始化一般ui
function TeamView:_initRegularView()
    -- self._topbarBase:setAlignOffset(14)
    self._topbarBase:setTitle(Lang.get("lang_sys_team_title"))
    self._topbarBase:hideBG1()
    local TopBarStyleConst = require("app.const.TopBarStyleConst")
    self._topbarBase:updateUI(TopBarStyleConst.STYLE_COMMON)
    self._playTime = math.random(5, 8)
    self:scheduleUpdateWithPriorityLua(handler(self, self._update), 0)
    self._nodePower:setNeedAmout(true)
    self._listViewLineup:setSwallowTouches(true)
    self._avatarList = {}
    self._pageView:removeAllPages()
end

function TeamView:_update(dt)
    if self._isPlayingAction then
        return
    end
    self._intervalTime = self._intervalTime + dt
    if self._intervalTime > self._playTime then
        self._intervalTime = 0
        self._playTime = math.random(5, 8)
        self._isPlayingAction = true
        local curPos = G_UserData:getTeam():getCurPos()
        self._playIdles[curPos] = true
    end
end

--初始化heronode
function TeamView:_initContent()
    local layer = TeamHeroNode.new(self)
    self._heroNode = layer
    self._nodeContent:addChild(layer)
end

--初始化列表
function TeamView:_initListView()
    self._listViewLineup:setCallback(
        handler(self, self._onLeftIconClicked),
        handler(self, self._checkCanSelect),
        handler(self, self._checkCanClick)
    )
    self._listViewLineup:setCellSpace(30)
    --前置空格
    local iconBg1 = TeamViewHelper.createWidgetIcon()
    self._listViewLineup:pushBackCustomItem(iconBg1)
    --icon
	
	self._teamHeroIconList = {}
    local num = TeamViewHelper.getListNum()
    for i = 1, num do
        local icon = TeamHeroIcon.new(i, self)
        self._listViewLineup:pushBackCustomItem(icon, true)
		table.insert(self._teamHeroIconList,icon)
    end

	
	--偏将头像框
	self._viceSlotIcons = {}
	local viceIconData = TeamViewHelper.getHeroViceIconData()
	for i, data in ipairs(viceIconData) do
		local icon = TeamViceIcon.new(data.pos, self)
		table.insert(self._viceSlotIcons, icon)
		self._listViewLineup:pushBackCustomItem(icon, true)
	end
	
	--后置空格
	local iconBg2 = TeamViewHelper.createWidgetIcon()
	self._listViewLineup:pushBackCustomItem(iconBg2)
	local iconBg3 = TeamViewHelper.createWidgetIcon()
	self._listViewLineup:pushBackCustomItem(iconBg3)
	
end


function TeamView:_onEventAddEquip(id)
    self:_notifyUpdate()
    self._heroNode:checkPrompt(nil,nil,id)
end

function TeamView:_onEventClearEquip(id)
    self:_notifyUpdate()
    self._heroNode:checkPrompt()
end

function TeamView:_onEventEquipSuperUpSuccess(id, crits, saveMoney)
    self:_notifyUpdate()
    --[[self._heroNode:playEquipSuperUpEffect(function ()
			self._heroNode:checkPrompt(
				{
					type = TeamConst.ONE_KEY_STR,
					crits = crits,
					saveMoney = saveMoney
				}
			)
	end)]]
	
	self._heroNode:playEquipSuperUpEffect({
		type = TeamConst.ONE_KEY_STR,
		crits = crits,
		saveMoney = saveMoney
	})
    
end

function TeamView:_onEventTreasureAddSuccess(id)
    self:_notifyUpdate()
    self._heroNode:checkPrompt()
end

function TeamView:_onEventTreasureClearSuccess(id)
    self:_notifyUpdate()
    self._heroNode:checkPrompt()
end

function TeamView:_onEventAddInstrument(id)
	
	local curPos =  G_UserData:getTeam():getCurPos()
	local heroData = self._showHeroDatas[curPos].unitData
	if heroData:isRedUpGold() then
		local popup = require("app.scene.view.instrumentTrain.PopupInstrumentUpGoldSuccess").new(heroData,function()
			self:_notifyUpdate()
			self._heroNode:checkPrompt()
		end)
		popup:open()
	else
		self:_notifyUpdate()
		self._heroNode:checkPrompt()
	end

end

function TeamView:_onEventPushActiveJoint(id)
    self:_notifyUpdate()
end

function TeamView:_onEventRecvRoleInfo(id)
    self:_updateData()
    self:_updateContent()
    self:_updateRedPoint()
end

function TeamView:_onEventSpellsEquipSucces(id)
    self:_notifyUpdate()
    self._heroNode:checkPrompt()
end

function TeamView:_onEventSpellsClearSuccess(id)
    self:_notifyUpdate()
    self._heroNode:checkPrompt()
end

-- 坐骑上阵
function TeamView:_onEventMountUpSuccess()
	self:_updateContent()
end

function TeamView:_notifyUpdate()
    self:_updateContent()
    self:_updateRedPoint()
end

--点击左侧Icon
function TeamView:_onLeftIconClicked(pos)
    -- local lfunctimer = require("app.utils.lfunctimer")
    -- lfunctimer.set_config({key = self.__cname})
    -- lfunctimer.start() -- set hook on "call"s and "return"s
	if self._trainLayer then
		return
	end

	if self._listIndexToPosMap then
		pos = self._listIndexToPosMap[pos] or pos
	end

	if TeamViewHelper.isVicePos(pos) then
		
		local state = G_UserData:getTeam():getViceStateWithPos(pos)
		if state == TeamConst.STATE_HERO then
			self:_selectedHero(pos)
		elseif state == TeamConst.STATE_OPEN then
			self:_chooseViceHero(pos)
		elseif state == TeamConst.STATE_LOCK then
			G_Prompt:showTip(Lang.get("lang_hero_vice5",{num = TeamViewHelper.getViceSlotUnlockLife(pos)}) )
		end
		
		return
	end
    logWarn("TeamView:_onLeftIconClicked " .. pos)
    local info = self._iconData[pos]
    local state, tips = G_UserData:getTeam():getStateWithPos(pos)
    if state == TeamConst.STATE_HERO then
        self:_selectedHero(pos)
    elseif state == TeamConst.STATE_OPEN then
        self:_chooseHero(pos)
    elseif state == TeamConst.STATE_LOCK then
        G_Prompt:showTip(tips)
    end
    G_SignalManager:dispatch(SignalConst.EVENT_TOUCH_AIM_GUIDE)
    -- lfunctimer.stop() -- set hook to noop
    -- lfunctimer.print_data() -- print result of function timer
end

--判断icon是否可移动
function TeamView:_checkCanSelect(pos)

	if self._listIndexToPosMap then
		pos = self._listIndexToPosMap[pos] or pos
	end
	if TeamViewHelper.isVicePos(pos) then
		local state = G_UserData:getTeam():getViceStateWithPos(pos)
		if state == TeamConst.STATE_HERO then
			return true
		else
			return false
		end
		return
	end
	
    local state = G_UserData:getTeam():getStateWithPos(pos)
    if state == TeamConst.STATE_HERO then
        return true
    else
        return false
    end
end

--判断icon是否可点击
function TeamView:_checkCanClick(pos)

	if self._listIndexToPosMap then
		pos = self._listIndexToPosMap[pos] or pos
	end

	if TeamViewHelper.isVicePos(pos) then
		local state = G_UserData:getTeam():getViceStateWithPos(pos)
		if state == TeamConst.STATE_HERO then
			return true
		elseif state == TeamConst.STATE_OPEN then
			return false
		elseif state == TeamConst.STATE_LOCK then
			return false
		end
		return
	end
	
    local state = G_UserData:getTeam():getStateWithPos(pos)
    if state == TeamConst.STATE_HERO then
		self._cliekPos = pos
        return true
    elseif state == TeamConst.STATE_OPEN then
        local isEmpty = PopupChooseHeroHelper.checkIsEmpty(PopupChooseHeroHelper.FROM_TYPE1)
        if isEmpty then
            return true
        else
            return true
        end
    elseif state == TeamConst.STATE_LOCK then
        return true
    end
end

---------------------------选择英雄---------------------------
--点击左侧按钮是已上阵的英雄
function TeamView:_selectedHero(pos)
	self._cliekPos = false
    local curPos = G_UserData:getTeam():getCurPos()
    if pos == curPos then
        return
    end
    -- logError("TeamView:_selectedHero(pos) " .. pos)
    G_UserData:getTeam():setCurPos(pos)
    self:_updateContent(true)
    self:playHappy()
end

function TeamView:_updatePower(change,curPos)
    curPos = curPos or G_UserData:getTeam():getCurPos()

    if self._showHeroDatas and self._showHeroDatas[curPos] then
        local heroUnit = self._showHeroDatas[curPos].unitData
        if heroUnit and heroUnit:isSubstitute() and heroUnit:isOnVicePos() then
            local power = 0
            if heroUnit:isViceHeroLink() then
				power = G_UserData:getBase():getPowerByPos(heroUnit:getPos())
            end
            self._nodePower:updateUI(power, not change)
            return
        end
    end

    local power = G_UserData:getBase():getPowerByPos(curPos)
    self._nodePower:updateUI(power,not change)
end

--刷新heronode
function TeamView:_updateContent(change)
    local showHeroShowDatas = self._showHeroDatas
    local curPos = G_UserData:getTeam():getCurPos()

   	 self._heroNode:updateInfo(showHeroShowDatas, curPos)

	self:updateAwaken(curPos)
    --SPINE更换
    self:_updateHero(curPos)
    self:_updatePower(change,curPos)
    --bg
    self:playHeroEffect()
end

function TeamView:updateAwaken(curPos,hideUpGold)
	if not curPos then
		curPos = G_UserData:getTeam():getCurPos()
	end
	
	self:_updateData()

	self:_initPageView()
	self:playHeroEffect()

	local heroData = self._showHeroDatas[curPos].unitData
	local iconData = self._iconData[curPos]
	--local isCanUpGold = heroData:isCanUpGold()
	
	local param = HeroDataHelper.getHeroAvatarParam(heroData)
	if self._avatarList[curPos] then
		self._avatarList[curPos]:updateAvatar(param)
		self._avatarList[curPos]:setCanUpdate(true)
	end
	
	local isShowUpGold = heroData:isShowTeam()
	
	local awakenOpen = iconData.awakenOpen
	
	self._awakenLv:setVisible(awakenOpen and not isShowUpGold and not heroData:isRedUpGold())
	
	self._awakenPanel:setVisible(awakenOpen and not heroData:isRedUpGold())
	
	self._nodeUpJin:setVisible(isShowUpGold and not heroData:isRedUpGold()  )
	
	local isRedUpGold = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_RED_TO_GOLD, heroData)
	self._redUpGold:setVisible(isRedUpGold )
	
	if awakenOpen then
		self:_updateAwakenRedPoint(curPos)
		self._awakenLv:updateUI(iconData.awakenLv)
	end
	if hideUpGold then
		self._nodeUpJin:setVisible(false)
	end
	
	if not self._isPlayUpred then
		self._nodeUpJin:setOpacity(0)
		self._nodeUpJin:runAction(cc.FadeIn:create(0.5))
		self._isPlayUpred = true
	end

end

function TeamView:setAwakenPanel(vib)
	
	local curPos = G_UserData:getTeam():getCurPos()
	if not curPos then
		return 
	end
	local heroData = self._showHeroDatas[curPos].unitData
	if not heroData then
		return 
	end
	self._awakenPanel:setVisible(vib and not heroData:isRedUpGold() )
end

function TeamView:_onClickRedUpGold()
	self:_clickAwaken()
end
--跳转觉醒

function TeamView:_onAwakenPanelTouch(sender, state)
	if UIHelper.isClick(sender, state) then
		self:_clickAwaken()
	end
end

function TeamView:_clickAwaken()
	local curPos = G_UserData:getTeam():getCurPos()
	local heroId = G_UserData:getTeam():getHeroIdWithPos(curPos)

	local heroUnitData = G_UserData:getHero():getUnitDataWithId(heroId)
	if heroUnitData then
		local heroCfg = heroUnitData:getConfig()
		if heroCfg and heroCfg.awaken_open <= 0 then
			G_Prompt:showTip(Lang.get("lang_hero_not_awaken_tips"))
			return
		end
	end
	
	local isShowUpGold = heroUnitData:isShowTeam()
	if heroUnitData:isCanUpGold() or heroUnitData:isRedUpGold()  then
		if self._trainLayer then
			self._trainLayer:setSelectItem(HeroConst.HERO_TRAIN_UP_GOLD)
		else
			self:showTrainLayer(HeroConst.HERO_RANGE_TYPE_2, HeroConst.HERO_TRAIN_UP_GOLD, heroId)
		end
	elseif isShowUpGold then
		G_Prompt:showTip(Lang.get("lang_hero_up_gold_15"))
	else

		if self._trainLayer then
			self._trainLayer:setSelectItem(HeroConst.HERO_TRAIN_AWAKEN)
		else
			self:showTrainLayer(HeroConst.HERO_RANGE_TYPE_2, HeroConst.HERO_TRAIN_AWAKEN, heroId)
		end
		local heroData = self._showHeroDatas[curPos].unitData
		if heroData then
			local isOpenAwakenBySer = HeroAwakenHelper.heroIsOpenAwakenByServer(heroData:getBase_id())
			if isOpenAwakenBySer then
				local RedPointConst = require("app.const.RedPointConst")
				G_UserData:getRedPoint():c2sRedPointClear(RedPointConst.REDPOINT_HERO_NEW_AWAKEN, heroData:getBase_id())
			end
		end
	end
end

function TeamView:_checkEffectPre()
    local curPos = G_UserData:getTeam():getCurPos()
    if self._isFirstEntered == false then
        return false
    else
        self._listViewLineup:setOpacity(0)
        -- self._avatarList[curPos]:setOpacity(0)
        self._nodePower:setOpacity(0)
        self._heroNode:hideUI()
        return true
    end
end

function TeamView:_playFixEffect()
    self._panelMask:setVisible(true)
    self._nodeFixEffect:removeAllChildren()
    local curPos = G_UserData:getTeam():getCurPos()
    local function effectFunctionLeft(effect)
        if string.find(effect, "effect_") then
            local subEffect = EffectGfxNode.new(effect)
            subEffect:setPrefixPath("ui_effect")
            subEffect:play()
            return subEffect
        end
        if effect == "smoving_zhenrong_renwu1" then
            local node = display.newNode()
            -- G_EffectGfxMgr:applyUISingleGfx(self._nodeFate, effect)
            return node
        end
        if effect == "smoving_zhenrong_buzhen1" then
            local node = display.newNode()

            G_EffectGfxMgr:applyUISingleGfx(self._btnEmbattle, effect)
            local nodeBtn = self._heroNode:getBtnNode()
            G_EffectGfxMgr:applyUISingleGfx(nodeBtn, effect)

            return node
        end
    end
    local items = self._listViewLineup:getAllItems()
    for i = 1, #items do
        items[i]:onEnter()
    end
    local function callbackFunctionLeft(event)
        if event == "renwu1" then
            local item = self._listViewLineup:getTabByIndex(curPos - 1)
            if item then
                G_EffectGfxMgr:applyUISingleGfx(item, "smoving_zhenrong_renwu1", nil, nil, nil)
            end

            local item = self._listViewLineup:getTabByIndex(curPos)
            if item then
                G_EffectGfxMgr:applyUISingleGfx(item, "smoving_zhenrong_renwu1", nil, nil, nil)
            end

            local item = self._listViewLineup:getTabByIndex(curPos + 1)
            if item then
                G_EffectGfxMgr:applyUISingleGfx(item, "smoving_zhenrong_renwu1", nil, nil, nil)
            end

            local item = self._listViewLineup:getTabByIndex(curPos + 2)
            if item then
                G_EffectGfxMgr:applyUISingleGfx(item, "smoving_zhenrong_renwu1", nil, nil, nil)
            end

            local item = self._listViewLineup:getTabByIndex(curPos + 3)
            if item then
                G_EffectGfxMgr:applyUISingleGfx(item, "smoving_zhenrong_renwu1", nil, nil, nil)
            end
			
			
        end
        if event == "finish" then
            logWarn(" moving_zhenrong_zuoui1 ->>999")
            self._panelMask:setVisible(false)
            self._listViewLineup:setOpacity(255)
            G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_ENTER_TEAM_EFFECT_END)
			if G_UserData:getBase():isNewGuide2() then
				G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_DO_TUTORIAL, "xinwu")
			end
        end
    end
    --left
    local effect3 =
        G_EffectGfxMgr:createUIPlayMovingGfx(
        self._nodeFixEffect,
        "moving_zhenrong_zuoui1",
        effectFunctionLeft,
        callbackFunctionLeft,
        false
    )
	self._heroNode:doEnterEffectMid(self._nodeFixEffect, self._nodePower, self._avatarList[curPos])
	self._heroNode:doEnterEffectRight(self._nodeFixEffect, self._nodePower, self._avatarList[curPos])
   -- self._heroNode:doEnterEffect(self._nodeFixEffect, self._nodePower, self._avatarList[curPos])
end

function TeamView:playHeroEffect()
    local curPos = G_UserData:getTeam():getCurPos()
	if not curPos then
		return 
	end
    local unitata = self._showHeroDatas[curPos].unitData
	if not unitata then
		return 
	end
    local heroBaseId = AvatarDataHelper.getShowHeroBaseIdByCheckSkin(unitata)
	if heroBaseId > 0 then
		self._heroBack:play(heroBaseId,function()end)
	end

end

--入场特效
function TeamView:_doEnterEffect()
    if not self:_checkEffectPre() then
        return
    end
    --mid
    self:_playFixEffect()
    self:_doNodeSelectSlideIn()
end

function TeamView:_doNodeSelectSlideIn()
	if 1 then
		return
	end
    local LogicCheckHelper = require("app.utils.LogicCheckHelper")
    if not LogicCheckHelper.funcIsShow(FunctionConst.FUNC_SUBSTITUTE_GENERAL) then
        return
    end
    --if not TeamViewHelper.isBattleSlotFull() then
        --return
    --end
    local node = self._nodeSelect
    node:setVisible(true)
    local origX = node:getPositionX()
    local origY = node:getPositionY()
    node:stopAllActions()
    node:setPositionX(origX - G_ResolutionManager:getDesignCCSize().width)
    node:runAction(
        cc.EaseSineOut:create(
            cc.MoveTo:create(0.38, cc.p(origX, origY))
        )
    )
end

function TeamView:_updateHeroSpine()
end

--spine刷新
function TeamView:_updateHero(curPos)
    curPos = curPos or G_UserData:getTeam():getCurPos()
    self._pageView:setCurrentPageIndex(curPos-1)
end

function TeamView:playHappy()
	if self._pageTouch then
		self._pageTouch = false
		return 
	end
    local curPos = G_UserData:getTeam():getCurPos()
    self._isPlayingAction = true
    self._avatarList[curPos]:playAnimationOnceForce(
        "idle2",
        function()
            self._isPlayingAction = false
            self._intervalTime = 0
        end
    )
end

---------------------------选择加号---------------------------
function TeamView:_chooseHero(pos)
	local nextHeroIcon = self._teamHeroIconList[pos]
	if nextHeroIcon then
		nextHeroIcon:removeBreakUnvalidEffect()
	end
	
    local isEmpty = PopupChooseHeroHelper.checkIsEmpty(PopupChooseHeroHelper.FROM_TYPE1)
    if isEmpty then
        G_Prompt:showTip(Lang.get("hero_popup_list_empty_tip" .. PopupChooseHeroHelper.FROM_TYPE1))
    else
        dump(self._listViewLineup:getTouchType())
        if self._listViewLineup:getTouchType() == 2 then
            return
        end
        if self._popupChoose then
            return
        end
        logWarn("TeamView:_chooseHero(pos)" .. pos)
        self._listViewLineup:stopAllActions()
        local nextPos = TeamViewHelper.findNextEmptyPos()
        local callBack = handler(self, self._changeHeroCallBack)
        self._popupChoose =
            require("app.scene.view.heroChoose.PopupHeroChoose").new(
            nextPos,
            PopupChooseHeroHelper.FROM_TYPE1,
            callBack,
            nil,
            function()
                self._popupChoose = nil
            end
        )
        self._popupChoose:openWithAction()
    end
end

--选择更换武将后的回调（这里需要check一下，具体为什么发协议，协议内容）
function TeamView:_changeHeroCallBack(heroId, pos)
    TeamViewHelper.changeHeroCallBack(heroId, pos)
end

--阵容更换成功回调
function TeamView:_onEventChangeHeroFormation(eventName, pos, oldHeroId, isUnload)
	if not pos then
		return 
	end
    G_UserData:getTeam():setCurPos(pos)
    local heroId = G_UserData:getTeam():getHeroIdWithPos(pos)
    local curHeroData = G_UserData:getHero():getUnitDataWithId(heroId)
    local isActive = curHeroData:isActiveJoint() and not isUnload
    if isUnload then
        self._avatarList = {}
        self._pageView:removeAllPages()
    end
    self:_updateData()

    self:_updateListView()
    self:_initPageView()
    self:_updateContent(true)
    self:_showViceNode(true)
    self:_updateRedPoint()

	if curHeroData:isHeroJin() and not curHeroData:isRedUpGold() and not curHeroData:isSubstitute() then
		self:_showHeroJinUnion(curHeroData)
	else
		if isActive then
			local popupActive =
			require("app.scene.view.team.PopupActiveJoint").new(
				curHeroData,
				function()
					if curHeroData:getConfig().union_type == 3 then
						self._heroNode:checkPrompt(nil,nil,nil,true)
					else
						self:_checkHeroUnoinType3(true)
					end
				end
			)
			popupActive:openWithAction()
		else
			self:_checkHeroUnoinType3(true)
		end
	end
	

    self._pageView:setTouchEnabled(true)
end

function TeamView:_checkHeroUnoinType3(change)
	local unHeros = G_UserData:getTeam():getHeroUnionType3()
	if unHeros then
		for k, v in pairs(unHeros) do
			local popupActive =
			require("app.scene.view.team.PopupActiveJoint").new(
				v,
				function()
					if k == #unHeros then
						self._heroNode:checkPrompt(nil,nil,nil,true)
					end
				end
			)
			popupActive:openWithAction()
		end
	else
		self._heroNode:checkPrompt(nil,nil,nil,true)
	end
end


function TeamView:_showHeroJinUnion(curHeroData)
	if curHeroData:isGodDemon() then
		self._heroNode:checkPrompt(nil,nil,nil,true)
		return 
	end
	local popupActive = require("app.scene.view.heroJin.PopupJinActiveJoint").new(
		curHeroData,
		function ()
			self._heroNode:checkPrompt(nil,nil,nil,true)
		end
		)
	popupActive:openWithAction()
end

function TeamView:_onEventChangeHeroTeamSuccess()
    self:_updateData()
    self:_updateListView()
    self:_initPageView()
    self:_updateContent()
    self:_updateRedPoint()
    self:_showViceNode(true)
    self._heroNode:checkPrompt()
end

function TeamView:updateTeamRedPoint()
    self:_updateRedPoint()
end

--------------------------------------------------------------

--刷新列表
function TeamView:_updateListView(isFirstEnter)

    local filteredData = self:_getFilteredIconData()
    local realItems = self._listViewLineup:getAllItems()
    if not realItems or #filteredData ~= #realItems then
        local curPos = G_UserData:getTeam():getCurPos()
        self:_rebuildListView(true)
        G_UserData:getTeam():setCurPos(curPos)
        local listIndex = self:_posToListIndex(curPos) or curPos
        self._listViewLineup._oldSelectIndex = listIndex
        self._listViewLineup:onItemSelect(listIndex, isFirstEnter)
        return
    end
    self._listViewLineup:updateItems(filteredData)

    --更新选中
    local curPos = G_UserData:getTeam():getCurPos()
    local listIndex = self:_posToListIndex(curPos) or curPos
    self._listViewLineup:onItemSelect(listIndex, isFirstEnter)
end

function TeamView:onItemTouch(sender, eventType, pos)
	if self._listIndexToPosMap then
		pos = self:_posToListIndex(pos) or pos
	end
    self._listViewLineup:onItemTouch(sender, eventType, pos)
end


function TeamView:onItemTouch2(sender, eventType, pos)
	if self._listIndexToPosMap then
		pos = self:_posToListIndex(pos) or pos
	end
	self:_chooseViceHero(pos)
end

function TeamView:_preLoadEmbattleSpine(callBack)
    --预加载布阵所需援军及阵位上神将小人
    local HeroRes = require("app.config.hero_res")
    local Hero = require("app.config.hero")
    local battleIds = G_UserData:getTeam():getHeroBaseIdsInBattle()
    local secondDataList = G_UserData:getTeam():getHeroDataInReinforcements()

    local params = {}
    params.spines = {}

    for i, heroId in ipairs(battleIds) do
        local heroInfo = Hero.get(heroId)

        local heroRes = HeroRes.get(heroInfo.res_id)
        local spinePath = Path.getSpine(heroRes.fight_res)

        table.insert(params.spines, spinePath)
    end

    for i, unitData in ipairs(secondDataList) do
        local heroInfo = Hero.get(unitData:getBase_id())

        local heroRes = HeroRes.get(heroInfo.res_id)
        local spinePath = Path.getSpine(heroRes.fight_res)

        table.insert(params.spines, spinePath)
    end

    G_AsyncLoadManager:asyncLoad(
        params,
        function()
            if callBack then
                callBack()
            end
        end
    )
end

--点击布阵
function TeamView:_onEmbattleClick()
    self:stopAllActions()
    --self:_preLoadEmbattleSpine(function()
    --
    --end)

    G_SceneManager:showScene("teamEmbattle")
end

function TeamView:_showTeamNode(vib)
	self._node_2:setVisible(vib)
	self._listViewLineup:setVisible(vib)
	self._nodeLeft:setVisible(vib)
	self._nodeContent:setVisible(vib)
	self._topbarBase:setVisible(vib)
end



function TeamView:_initPageView(reInit,pos)

	local allHeros = {}
	local viewSize = self._pageView:getContentSize()
	local heros = G_UserData:getTeam():getHeroUnitDataInBattle()
	local viceHeros = TeamViewHelper.isBattleSlotFull() and G_UserData:getTeam():getViceHeroUnitDataInBattle() or {}
	for k, v in pairs(heros) do
		table.insert(allHeros,v)
	end
	for k, v in pairs(viceHeros) do
		table.insert(allHeros,v)
	end
	
	self._heroCount = #allHeros
	
	if reInit then
		self._avatarList = {}
		self._pageView:removeAllPages()
	end


	if not self._trainLayer then
		for i, unitData in ipairs(allHeros) do
			if self._avatarList[i] then
				self:_updatePageItem(i, unitData)
			else
				local widget, avatar = self:_createPageItem(viewSize.width, viewSize.height, unitData, i)
				self._pageView:addPage(widget)
			end
		end
	end

	if self._endWidget then
		self._pageView:removePage(self._endWidget)
	end
	self._endWidget = nil

	if self._headWidget  then
		self._pageView:removePage(self._headWidget)
	end
	self._headWidget = nil
	
	if self._trainLayer then
		self._headWidget,self._headAvatar = self:_createPageItem(viewSize.width, viewSize.height, allHeros[self._heroCount],0,true )
		self._pageView:insertPage(self._headWidget,0)
		self._endWidget = self:_createPageItem(viewSize.width, viewSize.height,allHeros[1],0,true )
		self._pageView:insertPage(self._endWidget,self._heroCount+1)
	end

	local curPos = pos or G_UserData:getTeam():getCurPos()
	local pageIdx = self._trainLayer and curPos or math.max(0, (curPos or 1) - 1)
	self._pageView:setCurrentPageIndex(pageIdx)
	self._pageView:setTouchBegin(false)
end

function TeamView:_updatePageItem(i, unitData)
    local param = HeroDataHelper.getHeroAvatarParam(unitData)
    self._avatarList[i]:updateAvatar(param)
	self._avatarList[i]:setCanUpdate(true)
end

function TeamView:_createPageItem(width, height, unitData, i ,noList)
    -- local  = AvatarDataHelper.getShowHeroBaseIdByCheck(unitData)
    local param = HeroDataHelper.getHeroAvatarParam(unitData)
    local widget = ccui.Widget:create()
    widget:setContentSize(width, height)

    local CSHelper = require("yoka.utils.CSHelper")
    local avatar = CSHelper.loadResourceNode(Path.getCSB("CommonStoryAvatar", "common"))

    avatar:setTouchEnabled(true)
    avatar:setSwallowTouches(false)
    avatar:updateAvatar(param)
	avatar:showStoryAvatarBg(true)
    local size = widget:getContentSize()
    avatar:setPosition(cc.p(size.width / 2, 0))

    widget:addChild(avatar)

	if not noList then
		self._avatarList[i] = avatar
		self._avatarList[i]:setCallback(
			function()
				local curHeroPos = i
				if self._cliekPos  then
					curHeroPos = self._cliekPos
				end
				local heroId = G_UserData:getTeam():getHeroIdWithPos(curHeroPos)
				if heroId and heroId  <= 0 then
					heroId = G_UserData:getTeam():getVicetHeroIdWithPos(curHeroPos)
				end
				if heroId and heroId > 0 then

					G_UserData:getTeam():setCurPos(curHeroPos)
					local curPos = G_UserData:getTeam():getCurPos()
					if self._trainLayer and not tolua.isnull(self._trainLayer) then
						self._trainLayer:playIdle2()
						return
					end
					
					self:showTrainLayer(HeroConst.HERO_RANGE_TYPE_2, HeroConst.HERO_TRAIN_DETAIL,heroId)
				end
			end
		)

		local spine = avatar:getSpine()
		spine.signalComplet:add(
			function()
				self:_avatarActionCompolete(i)
			end
		)
	end
    return widget, avatar
end

function TeamView:showTrainLayer(type,model,heroId,heroIds,breakUnvalidInfo,slot)
	self._nodeUpJin:setVisible(false)
	G_SceneManager:clearWaitEnterSignal()
	self:onExit()
	self:_showTeamNode(false)
	self:_showViceNode(false)
	self._trainLayer = HeroTrainLayer.new(type,model,heroId,nil,breakUnvalidInfo,self,slot)
	self._trainLayer:setParentCallBack(function (state)

            G_SignalManager:dispatch(SignalConst.EVENT_TOUCH_AIM_GUIDE)
		if self._trainLayer and not tolua.isnull(self._trainLayer) then
			self._trainLayer:removeFromParent()
		end
		self._trainLayer = nil
		self:_resetSelectToAll()
		self._ignorePageEvent = true
		self:onEnter(true)
		self._ignorePageEvent = false
		self:_showTeamNode(true)
		self:_showViceNode(true)
	end)
	self._nodeTrain:addChild(self._trainLayer)
	self:_initPageView()

	G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_ENTER_SCENE)
end

function TeamView:getCurAvatar()
	local curPos = G_UserData:getTeam():getCurPos()
	return self._avatarList[curPos]
end

function TeamView:_onHeroUpGold()
	
	local curPos = G_UserData:getTeam():getCurPos()
	if not curPos then
		return
	end
	local unitata = self._showHeroDatas[curPos].unitData
	if not unitata then
		return
	end
	
	local isRedUpGold = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_RED_TO_GOLD, unitata)
	self._redUpGold:setVisible(isRedUpGold)
end

function TeamView:_avatarActionCompolete(index)
    if self._playIdles[index] == true then
        self._playIdles[index] = false
        self._avatarList[index]:playAnimationOnce(
            "idle2",
            function()
                self._isPlayingAction = false
            end
        )
    end
end

function TeamView:_onPageViewEvent(sender, event)
    -- if event == ccui.PageViewEventType.turning and sender == self._pageView then

	if self._ignorePageEvent then
		return
	end

	self._pageTouch = true
	if self._trainLayer then
		local targetPos = self._pageView:getCurrentPageIndex()

		if targetPos <= 0 then
			targetPos = self._heroCount
			self._pageView:runAction(cc.Sequence:create(cc.CallFunc:create(function()
					self._pageView:setCurrentPageIndex(targetPos)
					if self._trainLayer and not tolua.isnull(self._trainLayer) then
						self._trainLayer:onPageChange(targetPos)
					end

			end)))
		
		elseif targetPos >= self._heroCount + 1 then
			targetPos = 1
			self._pageView:runAction(cc.Sequence:create(cc.CallFunc:create(function()
					self._pageView:setCurrentPageIndex(targetPos)
					if self._trainLayer and not tolua.isnull(self._trainLayer) then
						self._trainLayer:onPageChange(targetPos)
					end

			end)))
		else
			self._trainLayer:onPageChange(targetPos)
			self._pageView:setCurrentPageIndex(targetPos)
		end
	else
		local targetPos = self._pageView:getCurrentPageIndex() + 1
		local listIndex = self:_posToListIndex(targetPos) or targetPos
		self._listViewLineup:onItemSelect(listIndex)
	end

end

function TeamView:getPageView()
	return self._pageView
end
function TeamView:getStackBg()
	return self._imageStackBg

end

function TeamView:_onBoundActive()
	self:_updateRedPoint()
end


function TeamView:hideOtherPages()
	
	for k, v in pairs(self._avatarList) do
		v:setVisible(false)
	end
	self:getCurAvatar():setVisible(true)
	
end

function TeamView:showOtherPages()
	for k, v in pairs(self._avatarList) do
		v:setVisible(true)
	end
end

function TeamView:selctTeamPos(pos)
    self._aimAutoPos = 0
    if pos ~= G_UserData:getTeam():getCurPos() then
        local listIndex = self:_posToListIndex(pos) or pos
        if listIndex > 1 then
            local scheduler = require("cocos.framework.scheduler")
            scheduler.performWithDelayGlobal(function()
                self._listViewLineup:onItemSelect(listIndex, false)
            end, 0.6)
        else
            self._listViewLineup:onItemSelect(listIndex, false)
        end
        self._aimAutoPos = pos
    end
end

function TeamView:isAimPosChange()
    return  G_UserData:getTeam():getCurPos() ~= self._aimAutoPos
end

function TeamView:getKeepSakePos()
	-- 按1234的顺序获取空的信物槽位
	local curPos = G_UserData:getTeam():getCurPos()
    local heroUnit = self._showHeroDatas[curPos].unitData
	local KeepSakeUIHelper = require("app.scene.view.keepSake.KeepSakeUIHelper")
	local keepSakes = KeepSakeUIHelper.getHeroKeepSake(heroUnit)
	local slotSakeNode = "_slotSake1"
	if keepSakes[1] == nil then
		slotSakeNode = "_slotSake1"
	elseif keepSakes[2] == nil then
		slotSakeNode = "_slotSake2"
	elseif keepSakes[3] == nil then
		slotSakeNode = "_slotSake3"
	elseif keepSakes[4] == nil then
		slotSakeNode = "_slotSake4"
	end
    return G_SceneManager:getRunningScene():getSubNodeByName(slotSakeNode)
end

function TeamView:getKeepSakePos2()
	-- 按1234的顺序获取有信物的槽位
	local curPos = G_UserData:getTeam():getCurPos()
    local heroUnit = self._showHeroDatas[curPos].unitData
	local KeepSakeUIHelper = require("app.scene.view.keepSake.KeepSakeUIHelper")
	local keepSakes = KeepSakeUIHelper.getHeroKeepSake(heroUnit)
	local slotSakeNode = "_slotSake1"
	if keepSakes[1] ~= nil then
		slotSakeNode = "_slotSake1"
	elseif keepSakes[2] ~= nil then
		slotSakeNode = "_slotSake2"
	elseif keepSakes[3] ~= nil then
		slotSakeNode = "_slotSake3"
	elseif keepSakes[4] ~= nil then
		slotSakeNode = "_slotSake4"
	end
    return G_SceneManager:getRunningScene():getSubNodeByName(slotSakeNode)
end

--偏将

function TeamView:_initSelectPage()
	self._selectIdx = 1
	self._panelCloseSelect:setContentSize(G_ResolutionManager:getDesignCCSize())
	self._panelCloseSelect:addTouchEventListener(handler(self, self._onPanelClose))
	self._panelCloseSelect:setVisible(false)
	self._nodeChoose:setVisible(false)

	for i = 1, 3 do
		self["_panelSelect"..i]:addTouchEventListener(handler(self, self._onPanelSelectTouch))
		self["_panelSelect"..i]:setSwallowTouches(false)
		self["_txtSelect"..i]:setString(Lang.get("lang_hero_vice"..i))
	end

	self._caiLiaoTxt:setString(Lang.get("lang_hero_vice".. self._selectIdx))
	for i = 1, 3 do
		self["_selectBg" ..i]:setVisible(i == self._selectIdx)
	end
end


function TeamView:_onOpenSelect(sender,state)
	
	if self._nodeChoose:isVisible() then
		self._nodeChoose:setVisible(false)
		self._panelCloseSelect:setVisible(false)
		return
	end

	self._nodeChoose:setVisible(true)
	self._panelCloseSelect:setVisible(true)
end


function TeamView:_onPanelClose(sender, state)

	if UIHelper.isClick(sender, state) then
		self._nodeChoose:setVisible(false)
		self._panelCloseSelect:setVisible(false)
	end
end

function TeamView:_onPanelSelectTouch(sender, state)

	if UIHelper.isClick(sender, state) then
		local tag = sender:getTag()
		self:_updateSelect(tag)

	end
end

function TeamView:_updateSelect(idx)


	self._nodeChoose:setVisible(false)
	self._panelCloseSelect:setVisible(false)
	if idx == TeamConst.HERO_VICE then
		if not TeamViewHelper.isBattleSlotFull() or TeamViewHelper.getViceSlots() <= 0 then
			G_Prompt:showTip(Lang.get("lang_hero_vice30"))
			return
		end
		local viceHeros = G_UserData:getTeam():getViceHeroUnitDataInBattle()
		if #viceHeros <= 0 then
			G_Prompt:showTip(Lang.get("lang_hero_vice30"))
			return
		end
	end
	

	self._selectIdx = idx
	self._caiLiaoTxt:setString(Lang.get("lang_hero_vice"..idx))

	for i = 1, 3 do
		self["_selectBg" ..i]:setVisible(i == idx)
	end

	-- 重建列表内容
	self:_rebuildListView()

end

function TeamView:_resetSelectToAll()
	self._selectIdx = 1
	self._caiLiaoTxt:setString(Lang.get("lang_hero_vice1"))
	for i = 1, 3 do
		self["_selectBg" ..i]:setVisible(i == 1)
	end
	self._listIndexToPosMap = nil
end

-- 根据 _selectIdx 重建 _listViewLineup 内容
function TeamView:_rebuildListView(skipSelect)
	self._listViewLineup:stopAllActions()
	self._listViewLineup:removeAllItems()
	self._listViewLineup:setCellSpace(30)
	local iconBg1 = TeamViewHelper.createWidgetIcon()
	self._listViewLineup:pushBackCustomItem(iconBg1)

	self._teamHeroIconList = {}
	self._viceSlotIcons = {}
	self._listIndexToPosMap = nil

	-- 先刷新数据
	self:_updateData()
	local filteredData = self:_getFilteredIconData()

	if self._selectIdx == 1 or self._selectIdx == 2 then
		-- 全部 或 神将：显示正常位
		local num = TeamViewHelper.getListNum()
		for i = 1, num do
			local icon = TeamHeroIcon.new(i, self)
			self._listViewLineup:pushBackCustomItem(icon, true)
			table.insert(self._teamHeroIconList, icon)
		end
	end

	if self._selectIdx == 1 or self._selectIdx == 3 then
		-- 全部 或 偏将：显示偏将位
		local viceIconData = TeamViewHelper.getHeroViceIconData()
		if self._selectIdx == 3 then
			self._listIndexToPosMap = {}
		end
		for i, data in ipairs(viceIconData) do
			local icon = TeamViceIcon.new(data.pos, self)
			table.insert(self._viceSlotIcons, icon)
			self._listViewLineup:pushBackCustomItem(icon, true)
			if self._selectIdx == 3 then
				self._listIndexToPosMap[i] = data.pos
			end
		end
	end

	--后置空格
	local iconBg2 = TeamViewHelper.createWidgetIcon()
	self._listViewLineup:pushBackCustomItem(iconBg2)
	local iconBg3 = TeamViewHelper.createWidgetIcon()
	self._listViewLineup:pushBackCustomItem(iconBg3)

	-- 刷新列表显示
	self._listViewLineup:updateItems(filteredData)

	-- 默认选中第一个有效位
	if not skipSelect then
		local firstPos, firstListIndex = self:_getFirstValidPos(filteredData)
		if firstPos then
			G_UserData:getTeam():setCurPos(firstPos)
			-- 偏将筛选时用动画滚动到位，避免停在最顶部
			local isFirst = self._selectIdx ~= TeamConst.HERO_VICE
			self._listViewLineup._oldSelectIndex = firstListIndex
			self._listViewLineup:onItemSelect(firstListIndex, isFirst)
			self:_updateContent()
			self:_updateRedPoint()
		end
	end
end

-- 根据 _selectIdx 过滤 iconData
function TeamView:_getFilteredIconData()
	if self._selectIdx == 1 then
		-- 全部
		return self._iconData
	elseif self._selectIdx == 2 then
		-- 神将：只显示正常位(pos<=6)
		local result = {}
		for _, data in ipairs(self._iconData) do
			if data.pos and data.pos <= 6 then
				table.insert(result, data)
			end
		end
		return result
	elseif self._selectIdx == 3 then
		-- 偏将：只显示偏将位(pos>=7)
		local result = {}
		for _, data in ipairs(self._iconData) do
			if data.pos and data.pos >= 7 then
				table.insert(result, data)
			end
		end
		return result
	end
	return self._iconData
end

-- 获取过滤后第一个有英雄的pos及其在列表中的索引
function TeamView:_getFirstValidPos(filteredData)
	for i, data in ipairs(filteredData) do
		if data.id and data.id > 0 then
			return data.pos, i
		end
	end
	-- 没有英雄的数据时返回第一个pos
	if #filteredData > 0 then
		return filteredData[1].pos, 1
	end
	return nil, nil
end

function TeamView:_posToListIndex(pos)
	if self._listIndexToPosMap then
		for idx, p in pairs(self._listIndexToPosMap) do
			if p == pos then
				return idx
			end
		end
	end
	return nil
end

function TeamView:_showViceNode(vib)
	if 1 then
		return
	end
	local LogicCheckHelper = require("app.utils.LogicCheckHelper")
	local show = LogicCheckHelper.funcIsOpened(FunctionConst.FUNC_SUBSTITUTE_GENERAL)
	if not show then
		self._nodeSelect:setVisible(false)
		return
	end
	if not TeamViewHelper.isBattleSlotFull() then
		self._nodeSelect:setVisible(false)
		return
	end
	self._nodeSelect:setVisible(vib)
end

-- 偏将位解锁：重建列表刷新解锁状态
function TeamView:_onSubstituteSlotUnlock()
	local curPos = G_UserData:getTeam():getCurPos()
	self:_updateData()
	self:_rebuildListView(true)
	-- 恢复之前的选中位
	G_UserData:getTeam():setCurPos(curPos)
	local listIndex = self:_posToListIndex(curPos) or curPos
	self._listViewLineup._oldSelectIndex = listIndex
	self._listViewLineup:onItemSelect(listIndex, true)
end


-- 打开选择偏将上阵弹窗
function TeamView:_chooseViceHero()
	
	local isHaveLink = TeamViewHelper.isHaveUpViceHero()
	if not isHaveLink then
		G_Prompt:showTip(Lang.get("lang_hero_vice63"))
		return
	end
	
	local pos = TeamViewHelper.findNextEmptyPosVice()
	local PopupHeroViceChoose = require("app.scene.view.heroChoose.PopupHeroViceChoose")
	local popup = PopupHeroViceChoose.new(pos, function(heroId)
		if heroId and heroId > 0 then
			if G_UserData:getTeam():isInReinforcementsWithId(heroId) then
				TeamViewHelper._changenReinforcementToBattle(heroId, pos)
			else
				local curHeroId = G_UserData:getTeam():getHeroIdWithPos(pos)
				if curHeroId == heroId then
					pos = 0
				end
				G_UserData:getTeam():c2sChangeSubstituteFormation(heroId,pos)
			end

		end
	end)
	popup:openWithAction()
end


function TeamView:_onHeroViceUpSuccess(id,pos,heroId)
	
	
	--if not pos then
		--return
	--end
	----G_UserData:getTeam():setCurPos(pos)
	--local curHeroData = G_UserData:getHero():getUnitDataWithId(heroId)

	--self:_updateData()
	--self:_updateListView()
	--self:_initPageView(nil,pos)
	----self:_updateContent(true)
	--self:_updateHero(pos)
	--self:playHeroEffect()
	
	----self:_updateRedPoint()

	--self._pageView:setTouchEnabled(true)
	
	G_UserData:getTeam():setCurPos(pos)
	local heroId = G_UserData:getTeam():getHeroIdWithPos(pos)
	local curHeroData = G_UserData:getHero():getUnitDataWithId(heroId)

	self:_updateData()
	self:_updateListView()
	self:_initPageView()
	self:_updateContent(true)
	self:_updateRedPoint()
	
	local summary = {}
	local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
	local param1 = {
		content = ParseRichTextStringHelp.parse(
			Lang.get("lang_hero_vice67"),
			{outLineSize = 1, defaultSize = 22}
		),
		startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR},
		newType = true
	}
	table.insert(summary, param1)
	G_Prompt:showSummary(summary)
end

-- 灵魂链接成功：刷新偏将面板（substitute_to 已被本地更新）
function TeamView:_onSubstituteLinkSuccess(eventName, heroId, bindBaseId)
    self:_updateData()
   -- self:_updateSubstituteSlots()
    -- 若当前选中的就是该偏将，重新刷新面板
    local curPos = G_UserData:getTeam():getCurPos()
    if curPos and curPos >= 7 then
        self:_updateContent(true)
    end
    self:_updateRedPoint()
    --local diffPower = G_UserData:getAttr():getPowerDiffValueWithKey(FunctionConst["FUNC_TEAM"])
    --if diffPower ~= 0 then
        --G_Prompt:playTotalPowerSummaryWithKey(FunctionConst["FUNC_TEAM"], 0, 0)
    --end
	G_UserData:getAttr():recordPower()
	-- 弹出链接成功页面
	
	local heroData = G_UserData:getHero():getUnitDataWithId(heroId)
	local UIConst = require("app.const.UIConst")
	local PopupHeroViceLinkSuccess = require("app.scene.view.heroChoose.PopupHeroViceLinkSuccess")
	local successPopup = PopupHeroViceLinkSuccess.new(heroData:getBase_id(), bindBaseId,function()
			
			local summary = {}
			local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
			local param1 = {
				content = ParseRichTextStringHelp.parse(
					Lang.get("lang_hero_vice68"),
					{outLineSize = 1, defaultSize = 22}
				),
				startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR},
				newType = true
			}
			table.insert(summary, param1)
			G_Prompt:showSummary(summary)
			G_Prompt:playTotalPowerSummary(UIConst.SUMMARY_OFFSET_X_ATTR,0,summary)
	end)
	successPopup:openWithAction()

	
end

-- 灵魂解绑成功：同上
function TeamView:_onSubstituteUnlinkSuccess(eventName, data)
    self:_updateData()
--    self:_updateSubstituteSlots()
    local curPos = G_UserData:getTeam():getCurPos()
    if curPos and curPos >= 7 then
        self:_updateContent(true)
    end
    self:_updateRedPoint()
	G_UserData:getAttr():recordPower()
	local summary = {}
	local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
	local param1 = {
		content = ParseRichTextStringHelp.parse(
			Lang.get("lang_hero_vice69"),
			{outLineSize = 1, defaultSize = 22}
		),
		startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR},
		newType = true
	}
	table.insert(summary, param1)
	G_Prompt:showSummary(summary)
	G_Prompt:playTotalPowerSummary(UIConst.SUMMARY_OFFSET_X_ATTR,0,summary)
end

return TeamView
