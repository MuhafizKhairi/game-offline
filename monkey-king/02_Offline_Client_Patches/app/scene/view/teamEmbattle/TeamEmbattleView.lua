--@ Module: 布阵界面
--@ Author: Duangx
--@ Date: 2019-09-04 14:03:23

local ViewBase = require("app.ui.ViewBase")
local TeamEmbattleView = class("TeamEmbattleView", ViewBase)
local CSHelper = require("yoka.utils.CSHelper")
local AvatarDataHelper = require("app.utils.data.AvatarDataHelper")
local HeroDataHelper = require("app.utils.data.HeroDataHelper")
local TeamHeroFateCell = require("app.scene.view.team.TeamHeroFateCell")
local TeamEmbattleRainforceNode = require("app.scene.view.teamEmbattle.TeamEmbattleRainforceNode")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local TeamEmbattleKnight = require("app.scene.view.teamEmbattle.TeamEmbattleKnight")
local UIConst = require("app.const.UIConst")
local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
local CommonTouchAlphaMask = require("app.scene.view.home.CommonTouchAlphaMask")
local UIHelper = require("yoka.utils.UIHelper")
local TopBarStyleConst = require("app.const.TopBarStyleConst")
local FunctionCheck = require("app.utils.logic.FunctionCheck")
local FunctionConst = require("app.const.FunctionConst")
local KeepSakeUIHelper = require("app.scene.view.keepSake.KeepSakeUIHelper")

local HERO_ORDER = {
	[1] = 4,
	[2] = 5,
	[3] = 6,
	[4] = 1,
	[5] = 2,
	[6] = 3
}

local HERO_SCALE = {
	[1] = 0.75,
	[2] = 0.85,
	[3] = 0.9,
	[4] = 0.75,
	[5] = 0.85,
	[6] = 0.9
}

local HERO_TITLE_SCALE = {
	[1] = 0.9,
	[2] = 0.95,
	[3] = 1,
	[4] = 0.9,
	[5] = 0.95,
	[6] = 1
}

local HERO_POS = {
	[1] = cc.p(14, 5),
	[2] = cc.p(15, 5),
	[3] = cc.p(10, 5),
	[4] = cc.p(14, 5),
	[5] = cc.p(9, 5),
	[6] = cc.p(14, 5)
}

local RAINFORCE_NUM = 8
local TEAM_HERO_COUNT = 6

local DRAG_HERO = 1 -- 拖动武将
local DRAG_RAINFORCE = 2 -- 拖动援军

function TeamEmbattleView:ctor(bShowEmpty)
	self._bShowEmpty = bShowEmpty == nil and true or bShowEmpty
	local resource = {
		file = Path.getCSB("TeamEmbattle", "teamEmbattle"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
			_btnRainforce = {
				events = {{event = "touch", method = "_onBtnRainForceClick"}}
			},
			_btnBack = {
				events = {{event = "touch", method = "_onBtnBackClick"}}
			},
			_btnTuiJian = {
				events = {{event = "touch", method = "_onTuiJianClick"}}
			},
			_btnWiki = {
				events = {{event = "touch", method = "_onWikiClick"}}
			},
			_btnTeamSet = {
				events = {{event = "touch", method = "_onTeamSetClick"}}
			},
			_btnShare = {
				events = {{event = "touch", method = "_onShareClick"}}
			},
			_btnEquip = {
				events = {{event = "touch", method = "_onEquipClick"}}
			},
		}
	}
	self:setName("TeamEmbattleView")
	TeamEmbattleView.super.ctor(self, resource)
end

function TeamEmbattleView:onCreate()
	self._isRain = false
	self._hasKeepSake = false
	self:_initParam()
	self:_initRegularUI()
	self:_initRainforce()
end

function TeamEmbattleView:_initRegularUI()
	-- require("yoka.utils.UIHelper").attachBtnPressAction(self._btnHelp)
	
	self._topbarBase:setTitle(Lang.get("lang_sys_embattle_title"))
	self._topbarBase:updateUI(TopBarStyleConst.STYLE_EMBATTLE)
	self._topbarBase:hideBG1()
	self._topbarBase:setRightShow(self._bShowEmpty)

	self._textDesc:setString(Lang.get("embattle_desc"))
	self._panelKnight:setSwallowTouches(false)
	self._imageEmpty:setVisible(false)
	self._touchMask = CommonTouchAlphaMask.new(self._imageEmpty, 30)
	self._touchMask:setPosition(cc.p(0, 0))
	self._imageEmpty:addChild(self._touchMask)
	
	self._textWiki:setString(Lang.get("lang_hero_wiki_title"),true)
	self._textTeamSet:setString(Lang.get("lang_team_set_tips"),true)
	self._textTuiJian:setString(self._textTuiJian:getString(),true)
	self._textEquip:setString(Lang.get("lang_immortal_artifact_label4"),true)
	
	self:_initGoldHeroUpTips()
	
	local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HERO_WIKI)
	self._btnWiki:setVisible(isOpen)

	local isOpen1 = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_QUICK_TEAM)
	self._btnTeamSet:setVisible(isOpen1)
	
	local isShareOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_STAGE_TEAM_SHARE)
	self._btnShare:setVisible(isShareOpen and require("app.utils.LangUtils").isChinese())
end

function TeamEmbattleView:_initGoldHeroUpTips()
	local hasGold = false
	local heroUnits = G_UserData:getTeam():getHeroUnitDataInBattle()
	for i, v in ipairs(heroUnits) do
		if v:getConfig().color >= 7 then
			hasGold = true
			break
		end
	end
	
	if not hasGold then
		self._nodeGoldHeroTips:setVisible(false)
		return
	end

	self._nodeGoldHeroTips:removeAllChildren()
	local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
	local content = Lang.get("lang_team_up_hero_label_1",{num = HeroDataHelper.getShowBattleHeroJinNum()})
	local params = ParseRichTextStringHelp.parse(content,{defaultSize = 20})
	local goldHerotips = ccui.RichText:create()
	goldHerotips:setRichText(params)
	goldHerotips:setAnchorPoint(cc.p(0.5,0.5))
	goldHerotips:setPositionY(10)

	self._nodeGoldHeroTips:addChild(goldHerotips)	
	self._nodeGoldHeroTips:setVisible(true)
end

function TeamEmbattleView:setRainfirce(isRain, noAim)
	self._isRain = isRain
	self._btnBack:setVisible(isRain)
	self._imageBlack:setVisible(isRain)
	
	if isRain then
		self._btnShare:setVisible(false)
	else
		local isShareOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_STAGE_TEAM_SHARE)
		self._btnShare:setVisible(isShareOpen and require("app.utils.LangUtils").isChinese())
        if G_NativeAgent:getNativeType() == "ohos" then
            self._btnShare:setVisible(false)
        end
	end

	if noAim then
		for i = 1, RAINFORCE_NUM do
			self["_fileNodeReinforce" .. i]:setVisible(isRain and not self["_rainforceNode" .. i]:isHide())
			self["_fileNodeReinforce" .. i]:setPosition(cc.p(self._reinforcePosList[i]))
		end
	else
		self:_doReinforceIconAction(isRain)
	end
	for k, v in pairs(self._embattlePos2Data) do
		v.spine:setJointVisible(isRain)
	end
	self._textDesc:setVisible(not isRain)
	self._panelOther:setVisible(not isRain)
	self._nodeRainforce:setVisible(not isRain)
	if self._bShowEmpty then
		self._btnTuiJian:setVisible(not isRain)
		--self._btnWiki:setVisible(not isRain)
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HERO_WIKI)
		self._btnWiki:setVisible(isOpen and not isRain)
		
		local isOpen1 = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_QUICK_TEAM)
		self._btnTeamSet:setVisible(isOpen1 and not isRain)
		
		if not self._btnTeamSet:isVisible() then
			self._btnWiki:setPositionX(-148)
		else
			self._btnWiki:setPositionX(-243)
		end
		
		local isOpen2 = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_IMMORTALARTIFACT_HOME)
		self._btnEquip:setVisible(isOpen2 and not isRain)
	else
		self._btnTuiJian:setVisible(false)
		self._btnWiki:setVisible(false)
		self._btnTeamSet:setVisible(false)
		self._btnEquip:setVisible(false)
	end

	self:_resetRightBtnPos()
end

function TeamEmbattleView:_resetRightBtnPos()
	local btnList = {self._btnTuiJian, self._btnTeamSet, self._btnWiki, self._btnEquip}
	local startPos, delta = -55, -93
	local idx = 0
	for i, v in ipairs(btnList) do
		if v:isVisible() then
			v:setPositionX(-55 + idx * delta)
			idx = idx + 1
		end
	end
end

function TeamEmbattleView:_getVisibleReinforceCount()
	local count = 0
	for i = 1, RAINFORCE_NUM do
		if not self["_rainforceNode" .. i]:isHide() then
			count = count + 1
		end
	end
	return count
end

function TeamEmbattleView:_doReinforceIconAction(show)
	if self:_getVisibleReinforceCount() <= 1 then
		self["_fileNodeReinforce" .. 1]:setVisible(show and not self["_rainforceNode" .. 1]:isHide())
	else
		self._isAction = true
		for i = 1, RAINFORCE_NUM do
			local from = self._reinforcePosList[i]
			local to = self._reinforcePosList[1]
			if show then
				local temp = from
				from = to
				to = temp
			end
			self["_fileNodeReinforce" .. i]:setVisible(true and not self["_rainforceNode" .. i]:isHide())
			self["_fileNodeReinforce" .. i]:stopAllActions()
			self["_fileNodeReinforce" .. i]:setPosition(from)
			local moveTo = cc.MoveTo:create(0.3, to)
			local sequence =
				cc.Sequence:create(
				moveTo,
				cc.CallFunc:create(
					function()
						self["_fileNodeReinforce" .. i]:setVisible(show and not self["_rainforceNode" .. i]:isHide())
						if i == RAINFORCE_NUM then
							self._isAction = false
						end
					end
				)
			)
			self["_fileNodeReinforce" .. i]:runAction(sequence)
		end
	end
end

function TeamEmbattleView:_initParam()
	self._embattleCopy = {} --布阵数据
	self._embattleMapping = {} --映射表，key-布阵位 value-阵容位
	self._embattlePos2Data = {}
	self._reinforcePosList = {}
	self._originalPos = nil
	self._targetInfo = nil
	self._isTouch = false
end

function TeamEmbattleView:onEnter()
	
	self:_showUI(true)
	
	UIHelper.adaptLabelContent3(self._textReinforce,134,24)
	UIHelper.adaptLabelContent3(self._textBtnBack,134,24)
	UIHelper.adaptLabelContent(self._textUnLoad,144,58,20)

	UIHelper.adaptLabelsToMinFontSize({self._textTuiJian,self._textWiki,self._textTeamSet, self._textEquip},88,38,20,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	G_UserData:getAttr():recordPower()
	self._embattleCopy = clone(G_UserData:getTeam():getEmbattle())
	self:_initKnights()
	self._panelKnight:addTouchEventListener(handler(self, self._onTouchEvent))
	self:_updateFate()
	self:_updateRainforce()
	self:setRainfirce(false, true)

	G_SignalManager:beginCache(self.__cname)
	G_SignalManager:add(SignalConst.EVENT_CHANGE_HERO_SECOND_FORMATION, handler(self, self._changeHeroSecondFormation))
	G_SignalManager:add(
		SignalConst.EVENT_CHANGE_HERO_SECOND_FORMATION_BY_NEW_TYPE,
		handler(self, self._changeHeroSecondFormation2)
	)
	G_SignalManager:add(SignalConst.EVENT_TOWER_SEASON_FINAL, handler(self, self._onEventTowerSeasonFinal))
	G_SignalManager:add(
		SignalConst.EVENT_CHANGE_HERO_FORMATION_SUCCESS,
		handler(self, self._onEventChangeHeroFormationSuccess)
	)
	G_SignalManager:add(SignalConst.EVENT_CHANGE_HERO_TEAM_SUCCESS, handler(self, self._onEventHeroTeamSuccess))
	G_SignalManager:add(SignalConst.EVENT_CHANGE_HERO_TEAM_FAIL, handler(self,self._onEventChangeHeroTeamFail))
	G_SignalManager:endCache()
end

function TeamEmbattleView:_onEventChangeHeroFormationSuccess(id, pos)
	self:_initGoldHeroUpTips()
	G_UserData:getAttr():recordPower()
	G_UserData:getAttr():recordPowerWithKey(FunctionConst.FUNC_TEAM)
	self._embattleCopy = {}
	self._embattleCopy = clone(G_UserData:getTeam():getEmbattle())
	self:_initKnights()
	self:_updateFate()
	self:_updateRainforce()
	local summary = {}
	local param1 = {
		content = ParseRichTextStringHelp.parse(Lang.get("summary_hero_unload"), {outLineSize = 1, defaultSize = 22}),
		startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR_EMABTTLE},
		newType = true
	}
	table.insert(summary, param1)
	
	if self._hasKeepSake then
		
		local param2 = {
			content = ParseRichTextStringHelp.parse(Lang.get("lang_keep_sake_down"), {outLineSize = 1, defaultSize = 22}),
			startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR_EMABTTLE},
			newType = true
		}
		table.insert(summary, param2)
		self._hasKeepSake = false
	end
	
	G_Prompt:showSummary(summary)
	G_Prompt:playTotalPowerSummary(UIConst.SUMMARY_OFFSET_X_ATTR_EMABTTLE, nil, summary)
end

function TeamEmbattleView:_onEventHeroTeamSuccess(id, pos)
	G_UserData:getAttr():recordPower()
	self:_onEventChangeHeroFormationSuccess(id, pos)
	-- local heroId = G_UserData:getTeam():getHeroIdWithPos(pos)
	-- if heroId then
	-- 	local curHeroData = G_UserData:getHero():getUnitDataWithId(heroId)
	-- 	local isActive = curHeroData:isActiveJoint()
	-- 	if isActive then
	-- 		local popupActive = require("app.scene.view.team.PopupActiveJoint").new(curHeroData)
	-- 		popupActive:openWithAction()
	-- 	end
	-- end
end

function TeamEmbattleView:_onEventChangeHeroTeamFail(id)
	self:_updateRainforce()
end

function TeamEmbattleView:_changeHeroSecondFormation(eventName, heroId, oldHeroId)
	G_UserData:getAttr():recordPower()
	self:_updateFate()
	self:_updateRainforce()
	self:_updateEmbattleAvatar()
	local summary = {}
	if heroId and heroId ~= 0 and type(heroId) == "number" then
		local callPopupSummary = function()
			local unHeros = G_UserData:getTeam():getHeroUnionType3(heroId,true)
			if unHeros then
				for k, v in pairs(unHeros) do
					self:_addPromptData(summary,v)
					local popupActive =
					require("app.scene.view.team.PopupActiveJoint").new(
						v,
						function()
							if k == #unHeros then
								self:_playPrompt(heroId, oldHeroId, summary)
								G_Prompt:playTotalPowerSummary(0, nil, summary)
							end
						end
					)
					popupActive:openWithAction()
				end
			else
				self:_playPrompt(heroId, oldHeroId, summary)
				G_Prompt:playTotalPowerSummary(0, nil, summary)
			end
		end
		local curHeroData = G_UserData:getHero():getUnitDataWithId(heroId)
		local union_hero = curHeroData:getConfig().union_hero
		local unionUnit = G_UserData:getTeam():getBattleHeroByBaseId(union_hero)
		if unionUnit then -- 判断连携激活
			
			self:_addPromptData(summary,curHeroData)
			local popupActive = require("app.scene.view.team.PopupActiveJoint").new(curHeroData, callPopupSummary)
			popupActive:openWithAction()
		else
			callPopupSummary()
		end
	else
		G_Prompt:playTotalPowerSummary(0, nil, summary)
	end
end

function TeamEmbattleView:_addPromptData(summary,unitData)

	local HeroStar = require("app.config.hero_union")
	--临时todo soar
	local starCfg = HeroStar.get(unitData:getBase_id(), 0)
	assert(starCfg, "can't find id in hero_skill_level.id,: " .. unitData:getBase_id())
	local SkillInfo = require("app.config.skill_info")
	local skillCfg = SkillInfo.get(starCfg.skill_id)
	assert(skillCfg, "can't find id in skill_info!id: " .. starCfg.skill_id)
	local param2 = {
		content = ParseRichTextStringHelp.parse(
			Lang.get(
				"summary_joint_new_active",
				{
					name = skillCfg.name
				}
			),
			{outLineSize = 1, defaultSize = 22}
		),
		newType = true
	}
	table.insert(summary, param2)
end

function TeamEmbattleView:_changeHeroSecondFormation2(eventName, heroIds)
	G_UserData:getAttr():recordPower()
	self:_updateFate()
	self:_updateRainforce()
	self:_updateEmbattleAvatar()
end

function TeamEmbattleView:_playPrompt(heroId, oldHeroId, summary)
	--援军更换成功
	local param1 = {
		content = ParseRichTextStringHelp.parse(Lang.get("summary_second_hero_change"), {outLineSize = 1, defaultSize = 22}),
		-- startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR},
		newType = true
	}
	table.insert(summary, param1)
	--羁绊激活情况
	local baseId = G_UserData:getHero():getUnitDataWithId(heroId):getBase_id()
	local oldBaseId = nil
	if oldHeroId ~= 0 then
		oldBaseId = G_UserData:getHero():getUnitDataWithId(oldHeroId):getBase_id()
	end
	local count, info = HeroDataHelper.getWillActivateYokeCount(baseId, oldBaseId, true)
	
	for i, v in ipairs(info) do
		local heroParam = TypeConvertHelper.convert(TypeConvertHelper.TYPE_HERO, v.heroId)
		local param = {
			content = Lang.get(
				"summary_fate_active",
				{
					heroName = heroParam.name,
					fateName = v.config.fate_name,
					color = Colors.getColorName(heroParam.color,true),
					color2 = "a11",	
					color3 = "at51"
				}
			),
			showType = 2
			-- startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR}g
		}
		table.insert(summary, param)
	end

	G_Prompt:showSummary(summary)
	--总战力
end

function TeamEmbattleView:onClose()
end

function TeamEmbattleView:onExit()
	self:_checkPullData()
	G_SignalManager:removeCache(self.__cname)
	self:_removeKnights()
end

function TeamEmbattleView:_checkPullData()
	if self:_checkIsChanged() then
		G_UserData:getTeam():c2sChangeEmbattle(self._embattleCopy)
	end
end

function TeamEmbattleView:_removeKnights()
	for i = 1, 6 do
		if self._embattlePos2Data[i] then
			self._embattlePos2Data[i].spine:removeFromParent()
			self._embattlePos2Data[i] = nil
		end
	end
	self._embattlePos2Data = {}
end

function TeamEmbattleView:_updateFate()
	--总共激活fate数
	local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
	local heroDatas = G_UserData:getTeam():getHeroDataInBattle()
	local count = HeroDataHelper.getActivatedYokeTotalCount(heroDatas)
	local desContent =
		Lang.get(
		"hero_yoke_activated_total_count",
		{
			count = count
		}
	)
	--local richText = ccui.RichText:create()
	--richText:setRichText(ParseRichTextStringHelp.parse(desContent))
	
	local richText = UIHelper.createMultiAutoCenterRichTextByParam(desContent,{defaultSize = 20 })
	local size = richText:getContentSize()
	
	if size.width > 280 then
		local dx = size.width - 280
		self._imageFateNum:setContentSize(cc.size(321 + dx,self._imageFateNum:getContentSize().height))
	end
	
	self._nodeFateNum:removeAllChildren()
	self._nodeFateNum:addChild(richText)
end

--初始化援军相关
function TeamEmbattleView:_initRainforce()
	for i = 1, RAINFORCE_NUM do
		self["_rainforceNode" .. i] =
			TeamEmbattleRainforceNode.new(self["_fileNodeReinforce" .. i], i, self._imageRainforceRed)
		table.insert(self._reinforcePosList, cc.p(self["_fileNodeReinforce" .. i]:getPosition()))
	end
	for i = 1, TEAM_HERO_COUNT do
		self["_nodeKnight" .. i] = TeamEmbattleKnight.new(self["_nodePos" .. i], i)
	end
end

function TeamEmbattleView:_updateRainforce()
	local secondHeroDatas = G_UserData:getTeam():getHeroDataInReinforcements()
	local infoList = HeroDataHelper.getPartnersInfo(secondHeroDatas)
	for i = 1, RAINFORCE_NUM do
		self["_rainforceNode" .. i]:updateUI(infoList[i], self._isRain)
	end
	local battleCount = G_UserData:getTeam():getHeroCountInBattle()
	self._imageRainforceRed:setVisible(battleCount >= 6 and HeroDataHelper.isParterHaveEmpty(secondHeroDatas) and  G_UserData:getHero():isHaveHeroNotInBattle() )
end

function TeamEmbattleView:_updateEmbattleAvatar()
	self._embattleMapping = self:getEmbattleMappingTable()
	for i = 1, 6 do
		local lineupPos = self._embattleMapping[i]
		if lineupPos then
			local heroId = G_UserData:getTeam():getHeroIdWithPos(lineupPos)
			local heroUnitData = G_UserData:getHero():getUnitDataWithId(heroId)
			if heroUnitData and self._embattlePos2Data[i] and self._embattlePos2Data[i].spine then
				self._embattlePos2Data[i].spine:updateUI(heroUnitData, self._isRain, nil, G_UserData:getBase():getCountry())
			end
		end
	end
end

--获取布阵位对应阵容位的映射表 {key-布阵位, value-阵容位}
function TeamEmbattleView:getEmbattleMappingTable()
	local result = {}
	for i, embattlePos in ipairs(self._embattleCopy) do
		if embattlePos > 0 then
			local heroId = G_UserData:getTeam():getHeroIdWithPos(i)
			if heroId and heroId > 0 then
				result[embattlePos] = i
			end
		end
	end
	return result
end

function TeamEmbattleView:_initKnights()
	self._embattleMapping = self:getEmbattleMappingTable()
	for i = 1, 6 do
		if self._embattlePos2Data[i] then
			self._embattlePos2Data[i].spine:removeFromParent()
			self._embattlePos2Data[i] = nil
		end
		local lineupPos = self._embattleMapping[i]
		if lineupPos then
			local heroId = G_UserData:getTeam():getHeroIdWithPos(lineupPos)
			local heroUnitData = G_UserData:getHero():getUnitDataWithId(heroId)
			if heroUnitData then
				local avatar = self:_createHeroAvatar(lineupPos)
				local pos = self["_nodeKnight" .. i]:getPosition()
				local nodeSize = self["_nodeKnight" .. i]:getSize()
				local offsetPos = self["_nodeKnight" .. i]:getOffsetPos()
				local cfgPos = HERO_POS[i]
				avatar:setPosition(
					cc.p(
						cfgPos.x + pos.x + nodeSize.width * 0.5 + offsetPos.x,
						cfgPos.y + pos.y + nodeSize.height * 0.5 + offsetPos.y + 20
					)
				)
				avatar:setHeroScale(HERO_SCALE[i])
				avatar:setLianXieScale(HERO_TITLE_SCALE[i])
				self._panelKnight:addChild(avatar, HERO_ORDER[i] * 10)
				if not self._embattlePos2Data[i] then
					self._embattlePos2Data[i] = {}
				end
				self._embattlePos2Data[i].spine = avatar
				self._embattlePos2Data[i].lineupPos = lineupPos
			end
		end
	end
end

function TeamEmbattleView:_createHeroAvatar(lineupPos)  -- 创建实际显示的武将
	local heroId = G_UserData:getTeam():getHeroIdWithPos(lineupPos)
	local heroUnitData = G_UserData:getHero():getUnitDataWithId(heroId)
	local avatar = require("app.scene.view.teamEmbattle.TeamEmbattleAvatar").new()
	avatar:updateUI(heroUnitData, self._isRain,nil, G_UserData:getBase():getCountry())
	logWarn("TeamEmbattleView:_createHeroAvatar")
	return avatar
end

function TeamEmbattleView:_updateKnights()  -- 进行复位
	for i = 1, 6 do
		local data = self._embattlePos2Data[i]
		self["_nodeKnight" .. i]:setSelected(false)
		if data then
			local pos = self["_nodeKnight" .. i]:getPosition()
			local nodeSize = self["_nodeKnight" .. i]:getSize()
			local offsetPos = self["_nodeKnight" .. i]:getOffsetPos()
			local cfgPos = HERO_POS[i]
			data.spine:setPosition(
				cc.p(
					cfgPos.x + pos.x + nodeSize.width * 0.5 + offsetPos.x,
					cfgPos.y + pos.y + nodeSize.height * 0.5 + offsetPos.y + 20
				)
			)
			data.spine:setLocalZOrder(HERO_ORDER[i] * 10)
			data.spine:setHeroScale(HERO_SCALE[i])
			data.spine:setLianXieScale(HERO_TITLE_SCALE[i])
		end
	end
end

function TeamEmbattleView:_onButtonClose()
	self:close()
end

function TeamEmbattleView:_onTouchEvent(sender, state)
	if state == ccui.TouchEventType.began then
		return self:_onTouchBegin(sender)
	elseif state == ccui.TouchEventType.moved then
		self:_onTouchMoved(sender)
	elseif state == ccui.TouchEventType.ended then
		self:_onTouchEnded(sender:getTouchEndPosition())
	elseif state == ccui.TouchEventType.canceled then
		self:_onTouchEnded(sender:getTouchMovePosition())
	end
end

function TeamEmbattleView:_onTouchBegin(sender)
	self._touchInfo = nil
	self._targetInfo = nil
	self._touchInfo = self:_checkIsSelectedInfo(sender)
	if self._touchInfo then
		if self._touchInfo.drag == DRAG_HERO then    -- 拖起武将
			self:_onKnightHero(sender)
		else
			self:_onKnightRainforce(sender)  -- 拖起援军
		end
		return true
	end
	return false
end

function TeamEmbattleView:_onTouchEnded(location)
	if self._touchInfo then
		self:_onKnightUnselected(location)
	end
	self._imageEmpty:setVisible(false)
	self._btnUnload:loadTexture(Path.getCommonBtnUI("btn_train_xiazhen01"))
	self._touchInfo = nil
end

function TeamEmbattleView:_onTouchMoved(sender)
	if self._touchInfo then
		local movePos = sender:getTouchMovePosition()
		local updatePosAndCheckHit = function()
			if self._bShowEmpty then
				self._imageEmpty:setVisible(true)
			end
			local parentPanel = self._panelKnight
			local localMovePos = parentPanel:convertToNodeSpace(movePos)
			local spinePosX = localMovePos.x --+ self._distanceX
			local spinePosY = localMovePos.y --+ self._distanceY
			self._curSelectedKnightUI:setPosition(cc.p(spinePosX, spinePosY))
			if self._bShowEmpty then
				if self._touchMask:touchIsValid(movePos) then    -- 判断是否拖到下阵位
					self._btnUnload:loadTexture(Path.getCommonBtnUI("btn_train_xiazhen02"))
				else
					self._btnUnload:loadTexture(Path.getCommonBtnUI("btn_train_xiazhen01"))
				end
			end
			self:_checkMoveHit(localMovePos)
		end
		if self._touchInfo.drag == DRAG_RAINFORCE then
			if self._touchInfo.isHero then  -- 只有拖动的存在的援军位才需要进行拖动和判断范围
				local moveOffsetX = math.abs(sender:getTouchMovePosition().x - sender:getTouchBeganPosition().x)
				local moveOffsetY = math.abs(sender:getTouchMovePosition().y - sender:getTouchBeganPosition().y)
				if moveOffsetX > 20 or moveOffsetY > 20 then
					updatePosAndCheckHit()
				end
			end
		else
			updatePosAndCheckHit()
		end
	end
end

function TeamEmbattleView:_onKnightHero(sender)
	local index = self._touchInfo.index
	self._originalPos = index
	local spine = self._embattlePos2Data[index].spine
	local touchBeginPos = self._panelKnight:convertToNodeSpace(sender:getTouchBeganPosition())
	spine:setPosition(touchBeginPos)
	self:_onKnightSelected(spine, true)
	-- self._nodeKnightRoot:setVisible(true)
	self["_nodeKnight" .. index]:setSelected(false)
	self:_checkMoveHit(touchBeginPos)
end

function TeamEmbattleView:_onKnightRainforce(sender)
	local index = self._touchInfo.index
	self._originalPos = index
	local spine = self["_rainforceNode" .. index]:getTarget()

	self:_onKnightSelected(spine)
end

function TeamEmbattleView:_onKnightSelected(target, needOpacity)
	self._curSelectedKnightUI = target
	if needOpacity then
		self._curSelectedKnightUI:setOpacity(180)
	end
	self._curSelectedKnightUI:setLocalZOrder(640)
end

function TeamEmbattleView:_onKnightUnselected(location)
	if self._touchInfo.drag == DRAG_RAINFORCE then
		self:_onKnightUnselectedRainforce(location)
	else
		self:_onKnightUnselectedHero(location)
	end
	self:_updateKnights()
	self._curSelectedKnightUI:setOpacity(255)
end

function TeamEmbattleView:_changeEmbattleWithRainforce()
	if self._targetInfo.drag == DRAG_HERO then
		local data = self._embattlePos2Data[self._targetInfo.index]
		if data then
			-- logWarn("TeamEmbattleView:_changeEmbattleWithRainforce()")
			local targetId = G_UserData:getTeam():getHeroIdWithPos(data.lineupPos)
			local unit = G_UserData:getHero():getUnitDataWithId(targetId)
			if unit:isLeader() then
				G_Prompt:showTip(Lang.get("lang_rein_change_hero_tips"))
				return
			end
			local keeps = KeepSakeUIHelper.getHeroKeepSake(unit)
			self._hasKeepSake = #keeps > 0
			local heroId = self["_rainforceNode" .. self._touchInfo.index]:getHeroId()
			self:_checkPullData()
			self:_popupExChange(
				targetId,
				heroId,
				function(inherit)
					G_UserData:getTeam():c2sChangeHeroTeam(heroId, 1, self._targetInfo.index, inherit, unit:getPos())
				end
			)
		end
	else
		local isHero = self["_rainforceNode" .. self._targetInfo.index]:isHero()  -- 存在武将的援军位
		local lineupPos = self._embattlePos2Data[self._touchInfo.index].lineupPos
		local heroId = G_UserData:getTeam():getHeroIdWithPos(lineupPos)
		local unit = G_UserData:getHero():getUnitDataWithId(heroId)
		if unit:isLeader() then
			G_Prompt:showTip(Lang.get("lang_rein_change_hero_tips"))
			return
		end
		local keeps = KeepSakeUIHelper.getHeroKeepSake(unit)
		self._hasKeepSake = #keeps > 0
		
		if isHero then
			self:_checkPullData()
			-- logWarn("TeamEmbattleView:_changeEmbattleWithRainforce()")
			local heroXXId = self["_rainforceNode" .. self._targetInfo.index]:getHeroId()
			self:_popupExChange(
				heroId,
				heroXXId,
				function(inherit)
					G_UserData:getTeam():c2sChangeHeroTeam(heroId, 2, self._targetInfo.index, inherit)
				end
			)
		end
	end
end

function TeamEmbattleView:_popupExChange(curId, toId, callback)
	local unitA = G_UserData:getHero():getUnitDataWithId(toId)
	local unitB = G_UserData:getHero():getUnitDataWithId(curId)
	if unitA:getLevel() == 1 and unitB:getRank_lv() > unitA:getRank_lv() then
		local popupExChangeHero = require("app.scene.view.team.PopupExChangeHero").new(curId, toId, callback)
		popupExChangeHero:openWithAction()
	else
		if callback then
			callback(false)
		end
	end
end

function TeamEmbattleView:_onKnightUnselectedRainforce(location)
	-- logWarn("TeamEmbattleView:_onKnightUnselectedRainforce() ")
	if self._targetInfo and location then
		if self._targetInfo.drag == DRAG_HERO then
			self:_changeEmbattleWithRainforce()
		end
	else
		if self._bShowEmpty and location and self._touchMask:touchIsValid(location) then
			self:_unloadRainHero(self._touchInfo)
		end
	end
	self["_rainforceNode" .. self._touchInfo.index]:setSelected(false)
	self["_rainforceNode" .. self._touchInfo.index]:setLocalZOrder(self._touchInfo.zorder)
	self["_rainforceNode" .. self._touchInfo.index]:setPosition(self._touchInfo.originPos)
end

function TeamEmbattleView:_onKnightUnselectedHero(location)
	if self._targetInfo and location then
		if self._targetInfo.drag == DRAG_HERO then
			local targetData = self._embattlePos2Data[self._targetInfo.index]
			local originalData = self._embattlePos2Data[self._originalPos]
			self._embattlePos2Data[self._targetInfo.index] = originalData
			self._embattlePos2Data[self._originalPos] = targetData
			local embattleMapping = {}
			for i = 1, 6 do
				local data = self._embattlePos2Data[i]
				if data then
					embattleMapping[i] = data.lineupPos
				end
			end
			local result = {}
			for k, lineupPos in pairs(embattleMapping) do
				result[lineupPos] = k
			end
			for i = 1, 6 do
				if not result[i] then
					result[i] = 0
				end
			end
			self._embattleCopy = result
		else
			self:_changeEmbattleWithRainforce()
		end
	else
		if self._bShowEmpty and location and self._touchMask:touchIsValid(location) then
			self:_unloadTeamHero(self._touchInfo)
		end
	end
end

function TeamEmbattleView:_unloadTeamHero(touchInfo)
	local lineupPos = self._embattlePos2Data[touchInfo.index].lineupPos
	local heroId = G_UserData:getTeam():getHeroIdWithPos(lineupPos)
	local unit = G_UserData:getHero():getUnitDataWithId(heroId)
	if not unit then
		return
	end
	local FunctionCheck = require("app.utils.logic.FunctionCheck")
	local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HERO_UNLOAD)
	if not isOpen then
		G_Prompt:showTip(Lang.get("lang_shenjianxiazhen_no_open"))
		return
	end
	if unit:isLeader() then
		G_Prompt:showTip(Lang.get("lang_rein_change_hero_tips"))
		return
	end
	
	local keeps = KeepSakeUIHelper.getHeroKeepSake(unit)
	self._hasKeepSake = #keeps > 0
	
	local param = TypeConvertHelper.convert(TypeConvertHelper.TYPE_HERO, unit:getBase_id(),nil,nil,nil,nil,nil,unit:isRedUpGold())
	
	local popupCancelOk =
		require("app.ui.popup.PopupCancelOk").new(
		Lang.get("lang_unload_hero_title"),
		Lang.get(
			"lang_unload_hero_content",
			{color = Colors.getColorName(param.color), heroName = param.name}
		),
		function()
			self:_checkPullData()
			G_UserData:getTeam():c2sChangeHeroFormation(0, heroId)
		end,
		function()
		end
	)
	popupCancelOk:setCancelText(Lang.get("lang_unload_hero_cancel"))
	popupCancelOk:setOkText(Lang.get("lang_unload_hero_ok"))
	popupCancelOk:openWithAction()
end

function TeamEmbattleView:_unloadRainHero(touchInfo)
	local heroId = G_UserData:getTeam():getHeroIdInReinforcementsWithPos(touchInfo.index)
	local unit = G_UserData:getHero():getUnitDataWithId(heroId)
	local endPos = self["_rainforceNode" .. touchInfo.index]:getPosition()
	local originPos = touchInfo.originPos
	if cc.pGetDistance(endPos, originPos) < 80 then
		return
	end
	if not unit then
		return
	end
	
	local param = TypeConvertHelper.convert(TypeConvertHelper.TYPE_HERO, unit:getBase_id(),nil,nil,nil,nil,nil,unit:isRedUpGold())
	local popupCancelOk =
		require("app.ui.popup.PopupCancelOk").new(
		Lang.get("lang_unload_hero_title"),
		Lang.get(
			"lang_unload_hero_content",
			{color = Colors.getColorName(param.color), heroName = param.name}
		),
		function()
			self:_checkPullData()
			G_UserData:getTeam():c2sChangeHeroSecondFormaion(touchInfo.index, nil)
		end,
		function()
		end
	)
	popupCancelOk:setOkText(Lang.get("lang_unload_hero_ok")) --setCancelText()
	popupCancelOk:setCancelText(Lang.get("lang_unload_hero_cancel"))
	popupCancelOk:openWithAction()
end

function TeamEmbattleView:_getEmbattlePosWithSpine(knight)
	for k, data in pairs(self._embattlePos2Data) do
		if data.spine == knight then
			return k
		end
	end
	return nil
end

-- 检测按住的是武将还是援军
function TeamEmbattleView:_checkIsSelectedInfo(sender)
	local pos = sender:getTouchBeganPosition()
	for k, data in pairs(self._embattlePos2Data) do
		if data.spine then
			if data.spine:isContainsPoint(pos) then
				return {drag = DRAG_HERO, index = k}
			end
		end
	end
	for i = 1, RAINFORCE_NUM do
		if self["_rainforceNode" .. i]:isContainsPoint(pos) then
			return {
				drag = DRAG_RAINFORCE,
				index = i,
				isHero = self["_rainforceNode" .. i]:isHero(),
				zorder = self["_rainforceNode" .. i]:getLocalZOrder(),
				originPos = self["_rainforceNode" .. i]:getPosition()
			}
		end
	end
	return nil
end

function TeamEmbattleView:_checkMoveHit(location)
	self._targetInfo = nil
	self:_checkHitHero(location)
	self:_checkHitRainforce(location)
end

-- 判断碰到其他武将位
function TeamEmbattleView:_checkHitHero(location)
	for i = 1, 6 do
		local pos = self._panelKnight:convertToWorldSpace(location)
		if self["_nodeKnight" .. i]:isContainsPoint(pos) then
			self["_nodeKnight" .. i]:setSelected(true)
			-- logWarn("TeamEmbattleView:_checkHitHero(location) " .. i)
			self._targetInfo = {drag = DRAG_HERO, index = i}
		else
			self["_nodeKnight" .. i]:setSelected(false)
		end
	end
end

-- 判断碰到其他援军位
function TeamEmbattleView:_checkHitRainforce(location)
	if not self._isRain then
		return
	end
	
	local pos = self._panelKnight:convertToWorldSpace(location)
	for i = 1, RAINFORCE_NUM do
		if self["_rainforceNode" .. i]:isContainsPoint(pos) then
			-- logWarn("TeamEmbattleView:_checkHitRainforce(location) " .. i)
			if not (self._touchInfo.drag == DRAG_RAINFORCE and self._touchInfo.index == i) then
				self._targetInfo = {drag = DRAG_RAINFORCE, index = i}
			end
			if self._touchInfo.drag == DRAG_HERO and self["_rainforceNode" .. i]:isHero() then
				self["_rainforceNode" .. i]:setSelected(true)
			end
		else
			self["_rainforceNode" .. i]:setSelected(false)
		end
	end
end

function TeamEmbattleView:_checkIsChanged()
	local embattle = G_UserData:getTeam():getEmbattle()
	for i = 1, 6 do
		if embattle[i] ~= self._embattleCopy[i] then
			return true
		end
	end
	return false
end

function TeamEmbattleView:_onEventTowerSeasonFinal(event)
	self:_onButtonClose()
end

--弹出援军弹窗
function TeamEmbattleView:_onBtnRainForceClick()
	local FunctionCheck = require("app.utils.logic.FunctionCheck")
	local isOpen, des, levelInfo = FunctionCheck.funcIsOpened(FunctionConst["FUNC_REINFORCEMENTS_SLOT" .. 1])
	if not isOpen then
		G_Prompt:showTip(des)
		return
	end
	if self._isAction then
		return
	end
	self:setRainfirce(true)
end

function TeamEmbattleView:_onBtnBackClick()
	if self._isAction then
		return
	end
	self:setRainfirce(false)
end

function TeamEmbattleView:_onTuiJianClick()
    local TutorialBehaviorHelper = require("app.scene.view.tutorial.TutorialBehaviorHelper")
    if G_UserData:getBase():isNewGuide2() and not TutorialBehaviorHelper.isExtraPackageAssetFinish() then
        TutorialBehaviorHelper.showPopupDownload()
        return
    end
	-- TEAM_SUGGEST
	local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_TEAM_SUGGEST)
end

function TeamEmbattleView:_onWikiClick()
    
    local TutorialBehaviorHelper = require("app.scene.view.tutorial.TutorialBehaviorHelper")
    if G_UserData:getBase():isNewGuide2() and not TutorialBehaviorHelper.isExtraPackageAssetFinish() then
        TutorialBehaviorHelper.showPopupDownload()
        return
    end

	local heroDatas = G_UserData:getTeam():getHeroDataInBattle()
	local baseIds = {}
	for k, v in pairs(heroDatas) do
		table.insert(baseIds,v:getBase_id())
	end
	G_SceneManager:showScene("heroWiki", heroDatas[1]:getBase_id(),baseIds)
end

function TeamEmbattleView:_showUI(vib)
	
	self._topbarBase:setVisible(vib)
	self._panelOther:setVisible(vib)
	self._nodeRainforce:setVisible(vib)
	self._textDesc:setVisible(vib)
	self._nodeRight:setVisible(vib)
	G_AssistantManager:setAssistantButtonVisible(vib)
	G_TouchEffect:setVisible(vib)
	G_SignalManager:dispatch(SignalConst.EVENT_SHOW_MAIN_MUNUE_BUTTOM,vib)
end

function TeamEmbattleView:_onTeamSetClick()
	
	if self._lastTime then
		if os.time() - self._lastTime <= 3 then
			return
		end
	end
	self._lastTime = os.time()
	
	local function showHeroSet()
		
		G_SceneManager:showScene("heroTeamSet",function ()
			if tolua.isnull(self) then
				return
			end
			self:runAction(cc.Sequence:create(cc.CallFunc:create(function ()
				self._topbarBase:updateUI(TopBarStyleConst.STYLE_EMBATTLE)
				G_Prompt:playTotalPowerSummary(0, UIConst.SUMMARY_OFFSET_X_YOKE)

			end) ))
		end,true)
	end
	
	--local isShareOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_STAGE_TEAM_SHARE)
	--local LangUtils = require("app.utils.LangUtils")
	--if LangUtils.isChinese() and isShareOpen then
		--self:_takeScreenPhoto(function ()
			--showHeroSet()
		--end)
	--else
		--showHeroSet()
	--end
	self:_takeScreenPhoto(function ()
			showHeroSet()
		end)
end


function TeamEmbattleView:_takeScreenPhoto(callBack)
	
	G_SceneManager:getRunningScene():clearTextSummary()
	self:_showUI(false)

	G_SignalManager:dispatch(SignalConst.EVENT_SUBTITLES_STATE_VALID, false)
	local TeamConst = require("app.const.TeamConst")
	local FileUtils = cc.FileUtils:getInstance()
	local imagePath =  FileUtils:getWritablePath() .. TeamConst.SCREEN_IMG 

	if cc.FileUtils:getInstance():isFileExist(imagePath) then
		display.removeImage(imagePath)
		---cc.FileUtils:getInstance():removeFile(imagePath)
	end
	
	cc.utils:captureScreen(function( ... )
			
		G_SignalManager:dispatch(SignalConst.EVENT_SUBTITLES_STATE_VALID, true)
		--G_RollNoticeService:show()
		if callBack then
			callBack()
		end
	end,imagePath)
end

function TeamEmbattleView:_onShareClick()
	
	if self._lastTime then
		if os.time() - self._lastTime <= 2 then
			return
		end
	end
	self._lastTime = os.time()
	
	self:_takeScreenPhoto(function ()
		local PopupTeamSetShareLayer = require("app.scene.view.heroTeamSet.PopupTeamSetShareLayer").new(function()
			self:_showUI(true)
		end)
		PopupTeamSetShareLayer:open()
	end)

end

function TeamEmbattleView:_onEquipClick()
	local PopupImmortalArtifactEquip = require("app.scene.view.immortalArtifact.PopupImmortalArtifactEquip").new()
    PopupImmortalArtifactEquip:openWithAction2()
end

return TeamEmbattleView
