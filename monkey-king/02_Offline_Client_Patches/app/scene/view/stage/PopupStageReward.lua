local PopupBase = require("app.ui.popup.PopupBase")
local PopupStageReward = class("PopupStageReward", PopupBase)
local CSHelper  = require("yoka.utils.CSHelper")
local UIHelper  = require("yoka.utils.UIHelper")

function PopupStageReward:ctor(chapterData, boxDatas, callback)
    self._chapterData = chapterData
    self._boxDatas  = boxDatas
    self._panelFinish = nil
    self._finish = false
    self._mapBoxes = {}
    self._starBoxes = {}
    self._callback = callback
    self._notCallBack = false
    self._boxCount = 0
    self._btnConfirm = nil
    self._starNode = {}
    self._mapNode = {}
    self._isClosed = false

    self:setName("PopupStageReward")

    self:_initBoxData()

    local resource = {
		file = Path.getCSB("PopupStageReward", "stage"),
		binding = {
			_btnGetAll = {
				events = {{event = "touch", method = "_onClickGetAll"}}
			},
		}
	}
	PopupStageReward.super.ctor(self, resource)
end

function PopupStageReward:onCreate()
    self._commonBase:resetContent("txt_effect_lingqubaoxiang",handler(self,self._createBoxBtn),self.__cname)
    self._btnGetAll:setString(Lang.get("stage_one_btn_get"))
end

function PopupStageReward:onEnter()
    G_SignalManager:beginCache(self.__cname)
    G_SignalManager:add(SignalConst.EVENT_CHAPTER_BOX, handler(self, self._onEventSingleBox))
    G_SignalManager:add(SignalConst.EVENT_CHAPTER_STAGE_BOX, handler(self, self._onEventSingleBox))
    G_SignalManager:add(SignalConst.EVENT_GET_ALL_BOX, handler(self, self._onEventGetAllAwardBox))
    G_SignalManager:endCache()
end

function PopupStageReward:_onEventSingleBox()
    if tolua.isnull(self) or self._isClosed then
        return
    end
    self:onBoxGet()
end

function PopupStageReward:_onEventGetAllAwardBox(eventName, rewards)
    if tolua.isnull(self) or self._isClosed then
        return
    end
    self:onBoxGet()
    self:close()
end

function PopupStageReward:close()
    if self._isClosed then
        return
    end
    self._isClosed = true
    PopupStageReward.super.close(self)
end

function PopupStageReward:onClose()
    if self._callback and not self._notCallBack then
		self._callback()
	end
end

function PopupStageReward:onExit()
    G_SignalManager:removeCache(self.__cname)
    G_EffectGfxMgr:clearSpriteFrames(self.__cname)
end

function PopupStageReward:onBoxGet()
	if tolua.isnull(self) or self._isClosed then
		return
	end
	local isAllget = true
	for _,v in pairs(self._boxDatas)do
		if not v:isAlreadyGet(v) then
			isAllget = false
			break
		end
	end
	for _,v in pairs(self._boxItems or {})do
		v:updateUI()
	end
	if isAllget then
		self._btnGetAll:setString(Lang.get("common_btn_sure"))
	end
end

function PopupStageReward:_onFinishTouch(sender, event)
    -- if event == 2 and self._finish then
    --     self:close()
    -- end
end

function PopupStageReward:_onClickGetAll(sender, event)
	local isAllget = true
	for _,v in pairs(self._boxDatas)do
		if not v:isAlreadyGet(v) then
			isAllget = false
			break
		end
	end

	if G_UserData:getBase():isNewGuide2() then
    	local TutorialBehaviorHelper = require("app.scene.view.tutorial.TutorialBehaviorHelper")
    	local guideId = TutorialBehaviorHelper.getTutoriaIdByName("tongguan1") + 1
        G_UserData:getBase():c2sUpdateGuideId(guideId) 
    end

	if isAllget then
		self:close()
		if G_UserData:getBase():isNewGuide2() then
			local TutorialBehaviorHelper = require("app.scene.view.tutorial.TutorialBehaviorHelper")
            local guideId = TutorialBehaviorHelper.getTutoriaIdByName("tongguan1") + 1
            if G_UserData:getBase():getCurNewGuideId() == guideId then
                G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_GO_TO_CHAPTER)
            end
        end
	else
		G_UserData:getChapter():c2sGetAllAwardBox(self._chapterData:getId())
		self._notCallBack = true
	end
end

function PopupStageReward:_getBoxReward(data)
	if not data then
		return
	end

	if data.isAlreadyGet(data) then
		return
	end

	if data.type == "passBox" then
		G_UserData:getChapter():c2sFinishChapterBoxRwd(self._chapterData:getId(), data.id)
	elseif data.type == "starBox" then
		G_UserData:getChapter():c2sFinishChapterBoxRwd(self._chapterData:getId(), data.id)
	elseif data.type == "stageBox" then
		G_UserData:getChapter():c2sReceiveStageBox(data.id)
	end
end

function PopupStageReward:_initBoxData()
    local clickHandle = handler(self, self._getBoxReward)
    
    for i, v in ipairs(self._boxDatas) do
        self._boxDatas[i].clickCallback = clickHandle
    end
end

function PopupStageReward:_createBoxBtn()
    local nodeBox = CSHelper.loadResourceNode(Path.getCSB("StageRewardNode", "stage"))
	local boxParent = ccui.Helper:seekNodeByName(nodeBox, "BoxParent")
	local StageRewardBoxNode = require("app.scene.view.stage.StageRewardBoxNode")
    self._boxItems = {}
    
	local gap = 120
	for k, v in pairs(self._boxDatas) do
		local box = StageRewardBoxNode.new(v)
		box:updateUI()
		boxParent:addChild(box)
		box:setPositionX((k-1)*gap)
		table.insert(self._boxItems, box)
	end
    boxParent:setPositionX(-1*(#self._boxDatas - 1)*gap/2)
    nodeBox:setPositionY(270)
    nodeBox:setPositionX(self._panelBase:getContentSize().width/2)
	UIHelper.adaptLabelContent(ccui.Helper:seekNodeByName(nodeBox, "TextBoxTitle"), 700, 60)
	self._panelBase:addChild(nodeBox)
end

function PopupStageReward:checkBoxDataValid()
    if not self._boxDatas or #self._boxDatas <= 0 then
        return false
    end

    return true
end

return PopupStageReward
