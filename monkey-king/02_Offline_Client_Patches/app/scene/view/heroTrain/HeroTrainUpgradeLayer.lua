--
-- Author: cjq
-- Date:
-- 武将升级
local ViewBase = require("app.ui.ViewBase")
local HeroTrainUpgradeLayer = class("HeroTrainUpgradeLayer", ViewBase)
local HeroConst = require("app.const.HeroConst")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local HeroDataHelper = require("app.utils.data.HeroDataHelper")
local DataConst = require("app.const.DataConst")
local EffectGfxNode = require("app.effect.EffectGfxNode")
local UIHelper = require("yoka.utils.UIHelper")
local UIConst = require("app.const.UIConst")
local HeroTrainHelper = require("app.scene.view.heroTrain.HeroTrainHelper")
local TextHelper = require("app.utils.TextHelper")
local AttrDataHelper = require("app.utils.data.AttrDataHelper")
local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
local TeamViewHelper = require("app.scene.view.team.TeamViewHelper")
local TrainHeroName = require("app.scene.view.heroTrain.TrainHeroName")
local EffectConst = require("app.const.EffectConst")
function HeroTrainUpgradeLayer:ctor(parentView)
    self._parentView = parentView

    local resource = {
        file = Path.getCSB("HeroTrainUpgradeLayer", "hero"),
        binding = {
            _buttonUpgradeOne = {
                events = {{event = "touch", method = "_onButtonUpgradeOneClicked"}}
            },
            _buttonUpgradeFive = {
                events = {{event = "touch", method = "_onButtonUpgradeFiveClicked"}}
            }
        },
        noLanguage = true,
    }
    self:setName("HeroTrainUpgradeLayer")
    HeroTrainUpgradeLayer.super.ctor(self, resource)
end

function HeroTrainUpgradeLayer:onCreate()
    self:_initData()
    self:_initView()
	UIHelper.adaptLabelContent3(self._textDetailTitle,260,22)
	UIHelper.adaptLabelContent(self._textTips,260,42,18,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_TOP)
	UIHelper.adaptLabelContent(self._textRoleUpgradeTips,260,70,20)
	UIHelper.adaptLabelContent(self._textRoleUpgradeTips2,260,70,20)
end

function HeroTrainUpgradeLayer:onEnter()
end

function HeroTrainUpgradeLayer:onExit()
    self:stopActions()
    self:_clearTextSummary()
end

function HeroTrainUpgradeLayer:updateInfo(heroData,id)
	self._id = id
    self:_updateData()
    self:_updateView()
end

function HeroTrainUpgradeLayer:_initData()
    self._recordAttr = G_UserData:getAttr():createRecordData(FunctionConst.FUNC_HERO_TRAIN_TYPE1)
end

function HeroTrainUpgradeLayer:_initView()
    self._panelDesign:setVisible(false)
    self._buttonUpgradeOne:setString(Lang.get("hero_upgrade_btn_upgrade_1"))
    self._buttonUpgradeFive:setString(Lang.get("hero_upgrade_btn_upgrade_5"))
    for i = 1, HeroConst.MAX_MATERIAL_NUM do
        local itemId = DataConst["ITEM_HERO_LEVELUP_MATERIAL_" .. i]
        self["_fileNodeMaterial" .. i]:updateUI(
            itemId,
            handler(self, self._onClickMaterialIcon),
            handler(self, self._onStepClickMaterialIcon)
        )
        self["_fileNodeMaterial" .. i]:setStartCallback(handler(self, self._onStartCallback))
        self["_fileNodeMaterial" .. i]:setStopCallback(handler(self, self._onStopCallback))
        self["_fileNodeMaterial" .. i]:showValue(true)
		self["_fileNodeMaterial" .. i]:adaptName(82)
    end
    --滚动的进度条
    self._loadingBarExp = require("app.ui.component.CommonRollLoadingBar").new(self._loadingBarExp)
    self._loadingBarExp:setCallback(handler(self, self._updateLoadingInfo))
    self._loadingBarExp:setEndCallback(
        function()
        end
    )
    self._trainName = TrainHeroName.new(self._trainHeroName)
    self._loadingBarExp:setStep(3)
    self._loadingBarExp:setFrameValue(1/60)
end

function HeroTrainUpgradeLayer:_updateData()
    self._limitLevel = G_UserData:getBase():getLevel()
    local curHeroId = G_UserData:getHero():getCurHeroId()
    self._heroUnitData = G_UserData:getHero():getUnitDataWithId(self._id or curHeroId)
    local heroConfig = self._heroUnitData:getConfig()
    self._isLeader = heroConfig.type == 1
    local templet = heroConfig.lvup_id
	if self._heroUnitData:isRedUpGold() then
		templet = require("app.config.hero_up_gold").get(heroConfig.id).redToGold_lvup_id
	end
	
    self._limitExp = HeroDataHelper.getHeroNeedExpWithLevel(templet, self._limitLevel)

    self:_updateAttrData()
    self:_recordData()
    G_UserData:getAttr():recordPower()
end

function HeroTrainUpgradeLayer:_updateAttrData()
    local config = self._heroUnitData:getConfig()
    local curLevel = self._heroUnitData:getLevel()
    self._curAttrData = HeroDataHelper.getBasicAttrWithLevel(config, curLevel,self._heroUnitData:isRedUpGold())
    self._nextAttrData = HeroDataHelper.getBasicAttrWithLevel(config, curLevel + 1,self._heroUnitData:isRedUpGold())
    self._recordAttr:updateData(self._curAttrData)
end

function HeroTrainUpgradeLayer:_updateView()
    -- self:_updateBaseInfo()
	local officeLv 
	if self._heroUnitData:isLeader() then
		officeLv = G_UserData:getBase():getOfficer_level()
	end
	
    self._state = TeamViewHelper.getBgStateByUnitData(self._heroUnitData)
    self:_updateLoadingBar()
    self:_updateLevel()
    self:_updateAttr()
    self:_updateCost()
    local nameRankLv = self._heroUnitData:getRank_lv()
    local nameAscensionId = self._heroUnitData:getAscension_id()
    local nameIsRedUpGold = self._heroUnitData:isRedUpGold()
    if self._heroUnitData:isSubstitute() and self._heroUnitData:isOnVicePos() and self._heroUnitData:isViceHeroLink() then
        local linkBaseId = self._heroUnitData:getViceHeroLinkBaseId()
        local linkUnit = G_UserData:getHero():getUnitDataWithBaseId(linkBaseId)
        if linkUnit then
            nameRankLv = linkUnit:getRank_lv()
            nameAscensionId = linkUnit:getAscension_id()
            nameIsRedUpGold = linkUnit:isRedUpGold()
        end
    end
    self._trainName:updateUI(self._heroUnitData:getBase_id(),
		nameRankLv,
		nil,nil,
		nameAscensionId,
		officeLv,nameIsRedUpGold)
    self:_updateViceTips()
end

function HeroTrainUpgradeLayer:_updateBaseInfo()
    self:setButtonEnable(true)
end

--刷新进度条相关信息
function HeroTrainUpgradeLayer:_updateLoadingInfo(oldLevel, diffLevel, nowPercent, isLevelUp)
    -- print("********** HeroTrainUpgradeLayer:_updateLoadingInfo")
    -- logWarn("oldLevel"..oldLevel)
    -- logWarn("diffLevel "..diffLevel)
    local heroConfig = self._heroUnitData:getConfig()
    local templet = heroConfig.lvup_id
	if self._heroUnitData:isRedUpGold() then
		templet = require("app.config.hero_up_gold").get(heroConfig.id).redToGold_lvup_id
	end
    if self._heroUnitData:isSubstitute() and self._heroUnitData:isOnVicePos() and self._heroUnitData:isViceHeroLink() then
        local linkBaseId = self._heroUnitData:getViceHeroLinkBaseId()
        local linkUnit = G_UserData:getHero():getUnitDataWithBaseId(linkBaseId)
        if linkUnit then
            local linkConfig = linkUnit:getConfig()
            templet = linkConfig.lvup_id
            if linkUnit:isRedUpGold() then
                templet = require("app.config.hero_up_gold").get(linkConfig.id).redToGold_lvup_id
            end
        end
    end
    local temporaryLevel = oldLevel + diffLevel
    -- logWarn("temporaryLevel "..temporaryLevel)

    local needCurExp = HeroDataHelper.getHeroLevelUpExp(temporaryLevel, templet) or 0
    --如果升级了，则刷新总经验和等级
    local exp = HeroDataHelper.getHeroNeedExpWithLevel(templet, temporaryLevel) or 0

    -- logWarn("nowPercent "..nowPercent)
    -- logWarn("needCurExp "..needCurExp)
    -- local totalExp = totalExp or self._heroUnitData:getExp()
    local nowExp = needCurExp * (nowPercent / 100) - (needCurExp * (nowPercent / 100)) % 1
    if self._isLeader then
        nowExp = G_UserData:getBase():getExp() or 0
        local userNeed = HeroDataHelper.getUserLevelUpExp()
        needCurExp = (type(userNeed) == "number") and userNeed or 0
    end
	if nowExp <= 0 then
		nowExp = 0
	end
    local maxLevel = HeroTrainHelper.getTrainMaxLevel()
    local curLevel = self._heroUnitData:getLevel()
    if self._heroUnitData:isSubstitute() and self._heroUnitData:isOnVicePos() and self._heroUnitData:isViceHeroLink() then
        local linkBaseId = self._heroUnitData:getViceHeroLinkBaseId()
        local linkUnit = G_UserData:getHero():getUnitDataWithBaseId(linkBaseId)
        if linkUnit then
            curLevel = linkUnit:getLevel()
        end
    end
    if curLevel >= maxLevel then
        self._loadingBarExp:setPercent(0)
        self._textExpPercent1:setString(0 .. "/" .. Lang.get("lang_common_max_text"))
    else
        self._textExpPercent1:setString(nowExp .. "/" .. needCurExp)
    end
    --日常刷新目前的经验
    -- self._textExpPercent1:setString(nowExp)
end

function HeroTrainUpgradeLayer:_fakeUpdateLoadingBar(withAni, fakeLevel, fakeCurExp)
end

--进度条
function HeroTrainUpgradeLayer:_updateLoadingBar(withAni, level, totalExp, oldLevel)
    local level = level or self._heroUnitData:getLevel()
    local heroConfig = self._heroUnitData:getConfig()
    local templet = heroConfig.lvup_id
	if self._heroUnitData:isRedUpGold() then
		templet = require("app.config.hero_up_gold").get(heroConfig.id).redToGold_lvup_id
	end
    local needCurExp = HeroDataHelper.getHeroLevelUpExp(level, templet) or 0

    local exp = HeroDataHelper.getHeroNeedExpWithLevel(templet, level) or 0
    print("@@@@ level " .. level)

    local totalExp = totalExp or self._heroUnitData:getExp() or 0
    if not withAni and self._heroUnitData:isSubstitute() and self._heroUnitData:isOnVicePos() and self._heroUnitData:isViceHeroLink() then
        local linkBaseId = self._heroUnitData:getViceHeroLinkBaseId()
        local linkUnit = G_UserData:getHero():getUnitDataWithBaseId(linkBaseId)
        if linkUnit then
            level = linkUnit:getLevel()
            totalExp = linkUnit:getExp() or 0
            local linkConfig = linkUnit:getConfig()
            templet = linkConfig.lvup_id
            if linkUnit:isRedUpGold() then
                templet = require("app.config.hero_up_gold").get(linkConfig.id).redToGold_lvup_id
            end
            needCurExp = HeroDataHelper.getHeroLevelUpExp(level, templet) or 0
            exp = HeroDataHelper.getHeroNeedExpWithLevel(templet, level) or 0
        end
    end
    local nowExp = math.max((totalExp or 0) - (exp or 0), 0)
    print("@@@ totalExp " .. tostring(totalExp))
    print("@@@ needexp " .. tostring(exp))

    local oldLevel = oldLevel or self._oldLevel

    if self._isLeader then
        nowExp = G_UserData:getBase():getExp() or 0
        needCurExp = HeroDataHelper.getUserLevelUpExp()
    end
    print("needExp: " .. tostring(needCurExp))
    print("nowExp: " .. tostring(nowExp))
    if type(needCurExp) == "number" and needCurExp > 0 then
        local percent = 100 * nowExp / needCurExp
        local TrainHelper = require("app.utils.TrainHelper")
        self._textExpPercent1:setVisible(true)
        local oldPercent = self._loadingBarExp:getPercent()
        local curPercent = percent
        local diffLevel = self._diffLevel
        -- local param = {
        --     nowExp = nowExp,

        -- }
        if withAni then
            print("oldLevel " .. self._oldLevel)
            print("level " .. level)
            print("curPercent " .. curPercent)
            self._loadingBarExp:updateValue(oldLevel, level, curPercent)
        else
            print("@@@@@@@@@@ percent" .. percent)
            self._loadingBarExp:setPercent(percent)
            self:_updateLoadingInfo(level, 0, percent, true)
        end
    else
        self._loadingBarExp:setPercent(0)
        self._textExpPercent1:setString(nowExp .. "/" .. Lang.get("lang_common_max_text"))
    end
end

function HeroTrainUpgradeLayer:stopActions()
    self._loadingBarExp:stopRolling()
end

--等级
function HeroTrainUpgradeLayer:_updateLevel(level)
    local level = level or self._heroUnitData:getLevel()

    -- 偏将位等级处理
    if self._heroUnitData:isSubstitute() and self._heroUnitData:isOnVicePos() then
        if self._heroUnitData:isViceHeroLink() then
            local linkBaseId = self._heroUnitData:getViceHeroLinkBaseId()
            local linkUnit = G_UserData:getHero():getUnitDataWithBaseId(linkBaseId)
            if linkUnit then
                level = linkUnit:getLevel()
            else
                level = 1
            end
        else
            level = 1
        end
    end

    self._textOldLevel2:setString(level .. "/" .. self._limitLevel)
    self._textCurLevel:setString(Lang.get("hero_check_cell_value_1", {level = level})) --level .. "/" .. self._limitLevel)
    local maxLevel = HeroTrainHelper.getTrainMaxLevel()
    if level >= maxLevel then
        self._textNextLevel:setString(Lang.get("instrument_level_limit"))
    else
        self._textNextLevel:setString(level + 1 .. "/" .. self._limitLevel)
    end
end

--属性
function HeroTrainUpgradeLayer:_updateAttr(curAttrData, nextAttrData)
	UIHelper.adaptLabelContent3(self._textLevel,64,20)
    local state = TeamViewHelper.getBgStateByUnitData(self._heroUnitData)
    local curColor = state == "light" and Colors.getConfigColor("a2") or Colors.getConfigColor("a4")
    local nextColor = state == "light" and Colors.getConfigColor("a3") or Colors.getConfigColor("a8")
    local nameColor = state == "light" and Colors.getConfigColor("a1") or Colors.getConfigColor("a7")
    local tipsColor = state == "light" and Colors.getConfigColor("a2") or Colors.getConfigColor("a14")

    -- 偏将位属性按对应等级计算
    if not curAttrData and self._heroUnitData:isSubstitute() and self._heroUnitData:isOnVicePos() then
        local viceLevel = 1
        local linkConfig = self._heroUnitData:getConfig()
        local linkIsRedUpGold = self._heroUnitData:isRedUpGold()
        if self._heroUnitData:isViceHeroLink() then
            local linkBaseId = self._heroUnitData:getViceHeroLinkBaseId()
            local linkUnit = G_UserData:getHero():getUnitDataWithBaseId(linkBaseId)
            if linkUnit then
                viceLevel = linkUnit:getLevel()
                linkConfig = linkUnit:getConfig()
                linkIsRedUpGold = linkUnit:isRedUpGold()
            end
        end
        curAttrData = HeroDataHelper.getBasicAttrWithLevel(linkConfig, viceLevel, linkIsRedUpGold)
        nextAttrData = HeroDataHelper.getBasicAttrWithLevel(linkConfig, viceLevel + 1, linkIsRedUpGold)
    end

    local curAttrData = curAttrData or self._curAttrData
    local nextAttrData = nextAttrData or self._nextAttrData
    local level = self._heroUnitData:getLevel()
    if self._heroUnitData:isSubstitute() and self._heroUnitData:isOnVicePos() and self._heroUnitData:isViceHeroLink() then
        local linkBaseId = self._heroUnitData:getViceHeroLinkBaseId()
        local linkUnit = G_UserData:getHero():getUnitDataWithBaseId(linkBaseId)
        if linkUnit then
            level = linkUnit:getLevel()
        end
    end
    local maxLevel = HeroTrainHelper.getTrainMaxLevel()
    local TextHelper = require("app.utils.TextHelper")
    for i = 1, HeroConst.MAX_ATTR_NUM do
        local attrId = HeroConst.RECORD_ATTR_LIST[i]
        local name = TextHelper.getAttrBasicText(attrId, 0)
        self["_textCurAttrName" .. i]:setString(name)
		UIHelper.adaptLabelContent3(self["_textCurAttrName" .. i],64,20)
        local curVal = (curAttrData and curAttrData[attrId]) or 0
        self["_textCurAttr" .. i]:setString(tostring(curVal))
        if level >= maxLevel or not nextAttrData or nextAttrData[attrId] == nil then
            self["_textNextAttr" .. i]:setString(Lang.get("instrument_level_limit"))
        else
            self["_textNextAttr" .. i]:setString(tostring(nextAttrData[attrId]))
        end
		UIHelper.adaptLabelContent3(self["_textNextAttr" .. i],112,20)
    end
end

--花费
function HeroTrainUpgradeLayer:_updateCost()
    local state = TeamViewHelper.getBgStateByUnitData(self._heroUnitData)
    self._nodeLimit:setVisible(false)

    -- 偏将位隐藏升级消耗和操作按钮
    if self._heroUnitData:isSubstitute() and self._heroUnitData:isOnVicePos() then
        self:_changeUI(false)
        self._panelLeader:setVisible(false)
        return
    end

    if self._isLeader then
        self:_changeUI(false)
    else
        for i = 1, HeroConst.MAX_MATERIAL_NUM do
            self["_fileNodeMaterial" .. i]:updateCount()
            self["_fileNodeMaterial" .. i]:updateState(state)
        end
        local level = self._heroUnitData:getLevel()
        local maxLevel = HeroTrainHelper.getTrainMaxLevel()
        if level >= maxLevel then
            self:_changeUI(false)
            self._panelLeader:setVisible(false)
            self._nodeLimit:setVisible(true)
        else
            self:_changeUI(true)
        end
    end
end

function HeroTrainUpgradeLayer:_changeUI(visible)
    self._panelLeader:setVisible(not visible)
    self._panelMaterial:setVisible(visible)
    self._buttonUpgradeOne:setVisible(visible)
    self._buttonUpgradeFive:setVisible(visible)
end

function HeroTrainUpgradeLayer:_onStartCallback(itemId, count)
    self:_recordData()
    self._materialFakeCount = count
    self._materialFakeCostCount = 0
    self._fakeCurExp = self._heroUnitData:getExp()
    self._fakeLevel = self._heroUnitData:getLevel()
    self._fakeCurAttrData = self._curAttrData
    self._fakeNextAttrData = self._nextAttrData
end

function HeroTrainUpgradeLayer:_onStopCallback()
    -- self._labelCount:setVisible(false)
end

function HeroTrainUpgradeLayer:_onStepClickMaterialIcon(itemId, itemValue)
    if self._materialFakeCount <= 0 then
        return false
    end
    if self._fakeCurExp >= self._limitExp then
        return false
    end
    self._parentView:lockBtn(true)
    self._hasPlayedEffect = true
    self._materialFakeCount = self._materialFakeCount - 1
    self._materialFakeCostCount = self._materialFakeCostCount + 1
    self._fakeCurExp = self._fakeCurExp + itemValue
    self:_fakePlayEffect(itemId)
    self:_fakeUpdateView(itemId)

    return true
end

--假的刷新界面，根据客户端自己算的数据
function HeroTrainUpgradeLayer:_fakeUpdateView(itemId)
    local heroConfig = self._heroUnitData:getConfig()
    local templet = heroConfig.lvup_id
	if self._heroUnitData:isRedUpGold() then
		templet = require("app.config.hero_up_gold").get(heroConfig.id).redToGold_lvup_id
	end
    local newLevel = HeroDataHelper.getCanReachLevelWithExp(self._fakeCurExp, templet)
    --进度条
    -- self:_fakeUpdateLoadingBar(true, self._fakeLevel, self._fakeCurExp)
    self:_updateLoadingBar(false, newLevel, self._fakeCurExp, self._fakeLevel)
    self._fakeLevel = newLevel
    --等级
    self:_updateLevel(self._fakeLevel)
    --属性
    self._fakeCurAttrData = HeroDataHelper.getBasicAttrWithLevel(heroConfig, self._fakeLevel,self._heroUnitData:isRedUpGold())
    self._fakeNextAttrData = HeroDataHelper.getBasicAttrWithLevel(heroConfig, self._fakeLevel + 1,self._heroUnitData:isRedUpGold())
    self:_updateAttr(self._fakeCurAttrData, self._fakeNextAttrData)
    --消耗
    local index = HeroConst.ITEM_ID_2_MATERICAL_INDEX[itemId]
    self["_fileNodeMaterial" .. index]:setCount(self._materialFakeCount)
end

function HeroTrainUpgradeLayer:_fakePlayEffect(itemId)
    self:_playSingleBallEffect(itemId, true)
end

function HeroTrainUpgradeLayer:_onClickMaterialIcon(materials)
    if self:_checkLimitLevel() == false then
        return
    end
    if self:_checkMaterials(materials) == false then
        return
    end
    if self._isLocking then
        return
    end
    self._parentView:lockBtn(true)
    -- self._panelDesign:setVisible(not enable)
    self:_doUpgrade(materials)
end

--检查等级限制
function HeroTrainUpgradeLayer:_checkLimitLevel()
    local level = self._heroUnitData:getLevel()
    if level >= self._limitLevel then
        G_Prompt:showTip(Lang.get("hero_upgrade_level_limit_tip"))
        return false
    end
    return true
end

function HeroTrainUpgradeLayer:_onButtonUpgradeOneClicked()
    if self:_checkLimitLevel() == false then
        return
    end

    local offsetLevel = self._limitLevel - self._heroUnitData:getLevel()
    local materials = HeroTrainHelper.getUpgradeMaterials(self._heroUnitData, 1)
    if self:_checkMaterials(materials) == false then
        return
    end
    self:_doUpgrade(materials)
    self:_recordLoadingBarData()
end

function HeroTrainUpgradeLayer:_recordLoadingBarData()
    --记录一些进度条相关数据，为了动画用
end

function HeroTrainUpgradeLayer:doUpgradeFive()
    self:_onButtonUpgradeFiveClicked()
end

function HeroTrainUpgradeLayer:_onButtonUpgradeFiveClicked()
    if self:_checkLimitLevel() == false then
        return
    end

    local offsetLevel = self._limitLevel - self._heroUnitData:getLevel()
    local materials = HeroTrainHelper.getUpgradeMaterials(self._heroUnitData, 5)
    if self:_checkMaterials(materials) == false then
        return
    end
    self:_doUpgrade(materials)
end

function HeroTrainUpgradeLayer:_checkMaterials(materials)
    if #materials == 0 then
        local popup = require("app.ui.popup.PopupItemGuider").new()
        popup:updateUI(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_HERO_LEVELUP_MATERIAL_3)
        popup:openWithAction()
        return false
    else
        return true
    end
end

function HeroTrainUpgradeLayer:_doUpgrade(materials)
	local heroId = self._heroUnitData:getId()
	G_UserData:getHero():c2sHeroLevelUp(heroId, materials)
	self._costMaterials = materials
	self:setButtonEnable(false)
	G_SignalManager:dispatch(SignalConst.EVENT_TOUCH_AIM_GUIDE)
end

function HeroTrainUpgradeLayer:setButtonEnable(enable)
    self._isLocking = not enable
    self._panelDesign:setVisible(not enable)
    -- self._buttonUpgradeOne:setEnabled(enable)
    -- self._buttonUpgradeFive:setEnabled(enable)
    if self._parentView and self._parentView.setArrowBtnEnable then
        self._parentView:setArrowBtnEnable(enable)
    end
end

function HeroTrainUpgradeLayer:onEventHeroLevelUpSuccess()
    self:_updateData()
    self:_updateCost()
    self:_updateLevel()
    if self._parentView and self._parentView.checkRedPoint then
        self._parentView:checkRedPoint(1)
        self._parentView:checkRedPoint(2)
        self._parentView:checkRedPoint(3)
    end
    if self._hasPlayedEffect then
        self:_playPrompt()
        self._hasPlayedEffect = false
    else
        self:_playTotalEffect()
        self:_playPrompt(0.5)
    end
end

--====================================特效部分==========================================
--isPlayFinishEffect,是否播结束特效
--isPlayPrompt,是否结束播飘字
function HeroTrainUpgradeLayer:_playSingleBallEffect(itemId, isPlayFinishEffect, isPlayPrompt)
    -- self:updateInfo()
    local index = HeroConst.ITEM_ID_2_MATERICAL_INDEX[itemId]
    local itemCfg = require("app.config.item").get(itemId)
    local startPos = UIHelper.convertSpaceFromNodeToNode(self["_fileNodeMaterial" .. index], self, cc.p(0, 0))
    self._parentView:playLevelUpEffect(
        startPos,
        itemCfg.color,
        self,
        function()
            if isPlayFinishEffect then
                self:_playExplodeEffect()
            end
            if isPlayPrompt then
                self:runAction(
                    cc.Sequence:create(
                        cc.CallFunc:create(
                            function()
                                self:_updateLoadingBar(true)
                            end
                        )
                    )
                )
            end
        end
    )
end

function HeroTrainUpgradeLayer:_playTotalEffect()
    for i, material in ipairs(self._costMaterials) do
        local itemId = material.id
        if i == #self._costMaterials then --最后一个球，结束时播爆炸特效并飘字
            self:_playSingleBallEffect(itemId, true, true)
        else
            self:_playSingleBallEffect(itemId)
        end
    end
end

function HeroTrainUpgradeLayer:_playExplodeEffect()
    if self._diffLevel == 0 then
        self._parentView:getNodeEffect():removeAllChildren()
        G_EffectGfxMgr:createUIPlayGfx(
            self._parentView:getNodeEffect(),
            "effect_chijingyanchuji",
            nil,
            nil,
            nil,
			EffectConst.VIEW_HERO_TRAIN
        )
    else
        self._parentView:getNodeEffect():removeAllChildren()
        G_EffectGfxMgr:createUIPlayGfx(
            self._parentView:getNodeEffect(),
            "effect_jingyanshengji",
            nil,
            nil,
            nil,
			EffectConst.VIEW_HERO_TRAIN
        )
    end
end

--=========================飘字部分========================================
--记录增加的经验
function HeroTrainUpgradeLayer:_recordData()
    local level = self._heroUnitData:getLevel()
    local heroConfig = self._heroUnitData:getConfig()
    local templet = heroConfig.lvup_id
	if self._heroUnitData:isRedUpGold() then
		templet = require("app.config.hero_up_gold").get(heroConfig.id).redToGold_lvup_id
	end
    local baseNeedExp = HeroDataHelper.getHeroNeedExpWithLevel(templet, level) or 0
    local nowExp = math.max((self._heroUnitData:getExp() or 0) - baseNeedExp, 0)
    if self._isLeader then
        nowExp = G_UserData:getBase():getExp()
    end
    self._oldLevel = self._lastLevel
    self._diffLevel = level - (self._lastLevel or 0)
    self._lastLevel = level
    self._diffExp = nowExp - (self._lastExp or 0)
    self._lastExp = nowExp
end

function HeroTrainUpgradeLayer:_playPrompt()
    self:setButtonEnable(true)

    self._parentView:playSuccessAction()
    self._parentView:lockBtn(false)
    self._oldHeroId = self._heroUnitData:getId()
    local totalSummary = {}
    local summary = {}
    if self._diffLevel == 0 then
        -- totalSummary[1] = summary
        local content =
            ParseRichTextStringHelp.parse(
            Lang.get("summary_hero_exp_add", {value = self._diffExp, defaultSize = 20, outLineSize = 1})
        )
        local param = {
            content = content,
            newType = true,
            startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR},
            dstPosition = UIHelper.convertSpaceFromNodeToWorld(self._textExpPercent1),
            finishCallback = function()
            end
        }
        table.insert(summary, param)
    else
        -- totalSummary[2] = summary
        local content1 =
            ParseRichTextStringHelp.parse(Lang.get("summary_hero_levelup"), {defaultSize = 22, outLineSize = 1})
        local param1 = {
            content = content1,
            isShowEffect = true,
            newType = true,
            startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR},
            dstPosition = UIHelper.convertSpaceFromNodeToWorld(self._textOldLevel2),
            finishCallback = function()
            end
        }
        table.insert(summary, param1)

        --提示可以突破
        self._isReachBreakLimitLevel = HeroDataHelper.isReachBreakLimitLevel(self._heroUnitData, self._diffLevel)
        -- print("self._isReachBreakLimitLevel "..self._isReachBreakLimitLevel)
        if self._isReachBreakLimitLevel and self._isReachBreakLimitLevel <= self._heroUnitData:getConfig().rank_max then
            local heroBaseId = self._heroUnitData:getBase_id()
            local heroParam = TypeConvertHelper.convert(TypeConvertHelper.TYPE_HERO, heroBaseId,nil,nil,nil,nil,nil,self._heroUnitData:isRedUpGold())
            -- local desNode = self:getParent():getParent():getSubNodeByName("_nodeTabIcon2")
			local content2 =
                Lang.get(
                "summary_hero_can_break",
                {
                    name = heroParam.name,
                    color = Colors.getColorName(heroParam.color, true),
                    value = self._isReachBreakLimitLevel,
                    color2 = "at51",
                    color3 = "a11",
                }
            )
            local param2 = {
                content = content2,
                startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR},
                dstPosition = UIHelper.convertSpaceFromNodeToWorld(
                    self._parentView:getTabNode(HeroConst.HERO_TRAIN_BREAK),
                    cc.p(50, 50)
                ),
                finishCallback = function()
                    self:_onSummaryFinish(true)
                end
            }
            table.insert(summary, param2)
        end
        -- totalSummary[1] = summary
        -- local summary = {}
        --属性飘字
        local TrainHelper = require("app.utils.TrainHelper")

        local attr = self._recordAttr:getAttr()
        local desInfo = TextHelper.getAttrInfoBySort(attr)
        local num = 0
        local paramPrompt = {}
        local totalNum = self:_getAttrChangeNum(desInfo)
        for i, info in ipairs(desInfo) do
            local attrId = info.id
            local diffValue = self._recordAttr:getDiffValue(attrId)
            local offsetX = offst or UIConst.SUMMARY_OFFSET_X_TRAIN
            offsetX = 0
            if diffValue ~= 0 then
                local dstPosition =
                    self["_textCurAttr" .. i] and UIHelper.convertSpaceFromNodeToWorld(self["_textCurAttr" .. i]) or nil
                dstPosition = cc.p(dstPosition.x + 100, dstPosition.y)
                local param = {
                    content = AttrDataHelper.getPromptContent(attrId, diffValue),
                    -- isAttr = true,
                    startPosition = {x = UIConst.SUMMARY_OFFSET_X_ATTR},
                    dstPosition = dstPosition,
                    finishCallback = function()
                        num = num + 1
                        local attrValue = self._curAttrData[attrId]
                        local nextValue = self._nextAttrData[attrId]
                        if attrValue then
                            local _, curValue = TextHelper.getAttrBasicText(attrId, attrValue)
                            local _, nextValue = TextHelper.getAttrBasicText(attrId, nextValue)
                            table.insert(paramPrompt, {curValue = curValue, nextValue = nextValue})
                        end
                        if num == totalNum then
                            self:_updateAttr()
                        end
                    end
                }
                table.insert(summary, param)
            end
        end
    end

    G_Prompt:showSummary(summary)
    --总战力
    G_Prompt:playTotalPowerSummary(UIConst.SUMMARY_OFFSET_X_ATTR, UIConst.SUMMARY_OFFSET_Y_ATTR, summary)
end

--武将升级飘字结束后的回调
function HeroTrainUpgradeLayer:_onSummaryFinish(isEnd)
    if isEnd then
    -- self:setButtonEnable(true)
    end
    local isChangePage = self._oldHeroId ~= self._heroUnitData:getId()
    if isEnd and self._isReachBreakLimitLevel and not isChangePage then
        self:runAction(
            cc.Sequence:create(
                cc.CallFunc:create(
                    function()
                        G_EffectGfxMgr:createPlayGfx(
                            self._parentView:getTabNode(HeroConst.HERO_TRAIN_BREAK),
                            "effect_yangchengicon_tx",
                            nil,
                            true
                        )
                        self._isReachBreakLimitLevel = false
                    end
                )
            )
        )
    end
end

function HeroTrainUpgradeLayer:_clearTextSummary()
    local runningScene = G_SceneManager:getRunningScene()
    runningScene:clearTextSummary()
end

function HeroTrainUpgradeLayer:_getAttrChangeNum(desInfo)
    local num = 0
    for i, info in ipairs(desInfo) do
        local attrId = info.id
        local diffValue = self._recordAttr:getDiffValue(attrId)
        local dstPosition =
            self["_textCurAttr" .. i] and UIHelper.convertSpaceFromNodeToNode(self["_textCurAttr" .. i], self) or nil
        if diffValue ~= 0 and dstPosition then
            num = num + 1
        end
    end
    return num
end

--是否升级
function HeroTrainUpgradeLayer:isLevelUp()
    return self._diffLevel ~= 0
end

function HeroTrainUpgradeLayer:_updateViceTips()
    if not self._heroUnitData:isSubstitute() or not self._heroUnitData:isOnVicePos() then
        if self._nodeVice then
            self._nodeVice:setVisible(false)
        end
        return
    end
    if self._nodeVice then
        self._nodeVice:setVisible(true)
    end
    if self._textViceTips then
        if self._heroUnitData:isViceHeroLink() then
            local linkBaseId = self._heroUnitData:getViceHeroLinkBaseId()
            local linkUnit = G_UserData:getHero():getUnitDataWithBaseId(linkBaseId)
            local heroName = ""
            if linkUnit then
                heroName = linkUnit:getConfig().name or ""
            end
            self._textViceTips:setString("")
            if self._nodeViceRich then
                self._nodeViceRich:removeAllChildren()
            else
                self._nodeViceRich = cc.Node:create()
                self._nodeViceRich:setPosition(self._textViceTips:getPosition())
                self._textViceTips:getParent():addChild(self._nodeViceRich)
            end
            local colorBaseId = linkBaseId
            if linkUnit and linkUnit:isLeader() then
                heroName = G_UserData:getBase():getName()
            end
            local heroParams = TypeConvertHelper.convert(TypeConvertHelper.TYPE_HERO, colorBaseId)
            local colors = Colors.getColorName(heroParams.color)
            local richHeroName = "$" .. colors .. "_" .. heroName .. "$"
            local contentText = Lang.get("lang_hero_vice38", {hero = richHeroName})
            --local richText = UIHelper.createMultiAutoCenterRichText(contentText,
                --self._textViceTips:getColor(), 20, cc.TEXT_ALIGNMENT_CENTER, cc.VERTICAL_TEXT_ALIGNMENT_CENTER)
            --richText:setAnchorPoint(cc.p(0.5, 0.5))
            --self._nodeViceRich:addChild(richText)
			
			local richTips = UIHelper.createMultiAutoCenterRichTextByParam(contentText, {defaultColor = self._textViceTips:getColor()}, cc.TEXT_ALIGNMENT_CENTER, cc.VERTICAL_TEXT_ALIGNMENT_CENTER, 320, 1,40)
			richTips:setAnchorPoint(cc.p(0.5,0.5))
			richTips:ignoreContentAdaptWithSize(true)
			richTips:formatText()
			self._nodeViceRich:addChild(richTips)
			
        else
            self._textViceTips:setString(Lang.get("lang_hero_vice39"))
			UIHelper.adaptLabelContentNoSplit(self._textViceTips,320,40,20,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_CENTER)
        end
    end
end

return HeroTrainUpgradeLayer
