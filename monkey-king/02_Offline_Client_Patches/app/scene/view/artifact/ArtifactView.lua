--- author:liushiyin
--- date: 2019-12-16 17:54:18
--- des: #des#

local ViewBase = require("app.ui.ViewBase")
local ArtifactView = class("ArtifactView", ViewBase)
local ArtifactStageCell = require("app.scene.view.artifact.ArtifactStageCell")
local ArtifactUIHelper = require("app.scene.view.artifact.ArtifactUIHelper")
local BigImagesNode = require("app.utils.BigImagesNode")
local ArtifactHeroNode = require("app.scene.view.artifact.ArtifactHeroNode")
local ArtifactConst = require("app.const.ArtifactConst")
local UserCheck = require("app.utils.logic.UserCheck")
local UIActionHelper = require("app.utils.UIActionHelper")
local FunctionCheck = require("app.utils.logic.FunctionCheck")
local ArtifactMapViewIcons = require("app.scene.view.artifactMerge.ArtifactMapViewIcons")
local TopBarStyleConst = require("app.const.TopBarStyleConst")
local RuleConst = require("app.const.RuleConst")

local DRAG = 40

local BUTTON_FONT_COLOR = "c5"
local BUTTON_FONT_SIZE = 20

function ArtifactView:ctor()
	local resource = {
		file = Path.getCSB("ArtifactView", "artifact"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
			_arrowUp = {
				events = {{event = "touch", method = "_onArrowUp"}}
			},
			_arrowDown = {
				events = {{event = "touch", method = "_onArrowDown"}}
			}
		}
	}
	ArtifactView.super.ctor(self, resource)
end

function ArtifactView:onCreate()
	self._topbarBase:setTitle(Lang.get("lang_sys_artifact_title"))
	self._topbarBase:updateUI(TopBarStyleConst.STYLE_EXPLORE)
	self._topbarBase:setTopbarHelp(RuleConst.ARTIFACT_RULE)

	local width = G_ResolutionManager:getDesignWidth()
	self._screenHeight = G_ResolutionManager:getDesignHeight()

	self._bigBg = BigImagesNode.new(Path.getArtifactSceneBg("bg1"))
	self._nodeRoot:addChild(self._bigBg)
	local bgSize = self._bigBg:getContentSize()
	self._bigBg:setPositionX(-(bgSize.width - width) * 0.5)
	self._bgSize = bgSize

	self._nodeBack = cc.Node:create()
	self._bigBg:addChild(self._nodeBack)
	self._nodeMid = cc.Node:create()
	self._bigBg:addChild(self._nodeMid)
	self._nodeFront = cc.Node:create()
	self._bigBg:addChild(self._nodeFront)

	local bigBg2 = BigImagesNode.new(Path.getArtifactSceneBg("bg2"))
	self._nodeMid:addChild(bigBg2)
	local bigBg3 = BigImagesNode.new(Path.getArtifactSceneBg("bg3"))
	self._nodeFront:addChild(bigBg3)

	self:_loadEffect()

	self._heroNode = ArtifactHeroNode.new()
	self._heroNode:setPosition(ArtifactConst.HERO_POS)
	self._nodeMid:addChild(self._heroNode)

	self._cellNode = cc.Node:create()
	self._cellNode:setPosition(cc.p(0, 0))
	self._nodeMid:addChild(self._cellNode)

	self._btnSouls:updateUI(FunctionConst.FUNC_ARTIFACT_SOUL_SECOND)

	self._eventIcons = ArtifactMapViewIcons.new()
	self._scrollEvents:addChild(self._eventIcons)

	self._btnSouls:addClickEventListenerEx(handler(self, self._onBtnSoulsClick))

	self._panelTouch:addTouchEventListener(handler(self, self._onPanelTouchClick))
end

function ArtifactView:_createEffect(parent,effectName,posX,posY)
    local effectFunction = function()
	end
	local eventFunction = function()
	end
    local effectNode = G_EffectGfxMgr:createUIPlayMovingGfx(
		parent,
		effectName,
		effectFunction,
		eventFunction,
		false,
		self
	)

    effectNode:setPosition(posX,posY)
end

function ArtifactView:_loadEffect()
    local posX = self._bgSize.width * 0.5

    -- 后景层2个
    local posY = 320
    self:_createEffect(self._nodeBack,"moving_tanbaoback1",posX,posY)

    posY = 320 + 640 * 3
    self:_createEffect(self._nodeBack,"moving_tanbaoback4",posX,posY)

    -- 前景层3个
    posY = 320
    for i = 1, 3 do
        posY = 320 + (i-1) * 640
        self:_createEffect(self._nodeFront,"moving_tanbaofront"..i,posX,posY)
    end

    -- 中景层4个
    posY = 320
    for i = 1, 4 do
        posY = 320 + (i-1) * 640
        self:_createEffect(self._nodeMid,"moving_tanbaomiddle"..i,posX,posY)
    end
end

function ArtifactView:_onBtnSoulsClick()
	local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_ARTIFACT_SOUL)
end

function ArtifactView:onEnter()
	local isOpen = FunctionCheck.funcIsOpened(FunctionConst.FUNC_ARTIFACT_SOUL)
	self._btnSouls:setVisible(isOpen)
	
	self:_updateRedPoint()

	self._eventIcons:initDataAndUI()

	G_AudioManager:playMusicWithId(AudioConst.MUSIC_ARTIFACT_OUT)
	G_SignalManager:beginCache(self.__cname)
	G_SignalManager:add(SignalConst.EVENT_ARTIFACT_GET_INFO, handler(self, self._onEventGetArtifactInfo))
	-- PLAN FIX 21: Dengarkan EVENT_ARTIFACT_NOTIFY agar Stage 2/3 & badge "Sedang eksplorasi" ter-refresh real-time
	G_SignalManager:add(SignalConst.EVENT_ARTIFACT_NOTIFY, handler(self, self._onEventArtifactNotify))
	G_SignalManager:endCache()
	self:_updateView()
	G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_ENTER_ARTIFACT)
	UserCheck.isLevelUp()
    
    G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_DO_TUTORIAL,"tanbao")
end

function ArtifactView:onExit()
	G_SignalManager:removeCache(self.__cname)
end

function ArtifactView:onCleanup()
	G_EffectGfxMgr:clearSpriteFrames(self)
end

function ArtifactView:_updateRedPoint()
	if not self._btnSouls:isVisible() then
		return
	end
	local RedPointHelper = require("app.data.RedPointHelper")
	local redValue = RedPointHelper.isModuleReach(FunctionConst.FUNC_ARTIFACT_SOUL)
	self._btnSouls:showRedPoint(redValue)
end

function ArtifactView:_onEventGetArtifactInfo(id, message)
	self:_updateRedPoint()
	self:_updateView()
end

function ArtifactView:_onEventArtifactNotify(id, message)
	self:_updateRedPoint()
	self:_updateView()
end

function ArtifactView:_updateView()
	self._cellNode:removeAllChildren()
	self._stageList = ArtifactUIHelper.getArtifactStageList()
	local selectedId = ArtifactUIHelper.getDefaultSelectedId() -- G_UserData:getUserSetting():getArtifactSelectedId()
	-- PLAN FIX 21: Bila stage terpilih sudah passed (tamat) dan ada stage baru yang terbuka & belum tamat,
	-- pindahkan fokus "Sedang eksplorasi" ke stage baru tersebut agar tidak stuck di Stage 1!
	local curUnit = selectedId and G_UserData:getArtifactData():getArtifactUnitData(selectedId) or nil
	if curUnit and curUnit:isPassed() then
		local newestUnlockedUnpassed = nil
		for i = 1, #self._stageList do
			local u = self._stageList[i]
			if not u:isLock() and not u:isPassed() then
				newestUnlockedUnpassed = u:getId()
			end
		end
		if newestUnlockedUnpassed and newestUnlockedUnpassed ~= selectedId then
			selectedId = newestUnlockedUnpassed
			G_UserData:getUserSetting():setArtifactSelectedId(selectedId)
		end
	end
	local maxHeight = 0
	local selectedPosY = 0
	for i = 1, #self._stageList do
		local unit = self._stageList[i]
		local cell = ArtifactStageCell.new(self)
		cell:updateUI(unit)
		self._cellNode:addChild(cell)
		cell:setName("artifactViewCell" .. i)
		if maxHeight < cell:getPositionY() then
			maxHeight = cell:getPositionY()
		end
		if selectedId == unit:getId() then
			selectedPosY = cell:getPositionY()
			cell:attachEffect()
			cell:setScale(1)
			cell:setDoing(true)
		else
			cell:setScale(0.8)
			cell:setDoing(false)
		end
	end
	if maxHeight > self._bgSize.height then
		maxHeight = self._bgSize.height
	end
	self._maxHeight = maxHeight
	self:_jumpToSelectedY(selectedPosY)
end

function ArtifactView:_jumpToSelectedY(selectedPosY)
	local count = math.floor(selectedPosY / self._screenHeight)
	logWarn("ArtifactView:_jumpToSelectedY->" .. count)
	local posY = 0
	local isAnimation = G_UserData:getArtifactData():isNeedAnimation()
	G_UserData:getArtifactData():setNeedAnimation(false)
	if
		posY - count * self._screenHeight >= -self._bgSize.height + self._screenHeight and
			math.abs(posY - count * self._screenHeight) < self._maxHeight
	 then
		if isAnimation then
			local PopupGetRewards = require("app.scene.view.artifactMerge.PopupUnlockArtifact")
			local selectedId = G_UserData:getUserSetting():getArtifactSelectedId()
			local unitData = G_UserData:getArtifactData():getArtifactUnitData(selectedId)
			local rewards = ArtifactUIHelper.getStageTreasure(unitData)
			local popup =
				PopupGetRewards.new(
				function()
					self:_moveScreen(posY - count * self._screenHeight)
				end
			)
			popup:updateUI(rewards[1])
			popup:openWithAction()
		else
			self._bigBg:setPositionY(posY - count * self._screenHeight)
			self:_updateArraw()
		end
	end
end

function ArtifactView:_updateArraw()
	local curPosY = self._bigBg:getPositionY()
	self._arrowDown:setVisible(math.abs(curPosY) >= self._screenHeight)
	self._arrowUp:setVisible(math.abs(curPosY) + self._screenHeight < self._maxHeight)
	UIActionHelper.playFloatEffect2(self._arrowDown, true)
	UIActionHelper.playFloatEffect2(self._arrowUp)
end

function ArtifactView:_onPanelTouchClick(sender, state)
	if self._isLock then
		return
	end
	if state == ccui.TouchEventType.began then
		return true
	elseif state == ccui.TouchEventType.moved then
	elseif state == ccui.TouchEventType.ended then
		local moveOffsetY = sender:getTouchEndPosition().y - sender:getTouchBeganPosition().y
		if moveOffsetY > DRAG then
			self:_onArrowDown()
		end
		if moveOffsetY < -DRAG then
			self:_onArrowUp()
		end
	elseif state == ccui.TouchEventType.canceled then
	end
end

function ArtifactView:_moveScreen(posy)
	self._isLock = true
	local targetPos = cc.p(self._bigBg:getPositionX(), posy)
	local moveTo = cc.EaseExponentialOut:create(cc.MoveTo:create(0.5, targetPos))
	local sequence =
		cc.Sequence:create(
		moveTo,
		cc.CallFunc:create(
			function()
				self._isLock = false
				self:_updateArraw()
			end
		)
	)
	self._bigBg:runAction(sequence)
end

function ArtifactView:_onArrowDown()
	local posY = self._bigBg:getPositionY()
	if posY + self._screenHeight <= 0 then
		self:_moveScreen(posY + self._screenHeight)
	end
end

function ArtifactView:_onArrowUp()
	local posY = self._bigBg:getPositionY()
	if
		posY - self._screenHeight >= -self._bgSize.height + self._screenHeight and
			math.abs(posY - self._screenHeight) < self._maxHeight
	 then
		self:_moveScreen(posY - self._screenHeight)
	end
end

function ArtifactView:goFirstArtifact()
	G_UserData:getUserSetting():setArtifactSelectedId(self._stageList[1]:getId())
	G_SceneManager:showScene("artifactMerge", self._stageList[1]:getId())
end

return ArtifactView
