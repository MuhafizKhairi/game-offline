--
-- Author: yangchaojie
-- Date: 2026-04-02
-- Desc: 新引导2.0-引导管理器
--
local TutorialNewBehaviorManager = class("TutorialNewBehaviorManager")
local TutorialBehaviorParser = import(".TutorialBehaviorParser")
local TutorialBehaviorHelper = import(".TutorialBehaviorHelper")
local TutorialConst = require("app.const.TutorialConst")
local scheduler = require("cocos.framework.scheduler")
local TutorialConfig = import(".TutorialConfig")

local FIRST_TUTORIAL = 100

local function nowSec()
    return (os and os.time and os.time()) or (os and os.clock and os.clock()) or 0
end

function TutorialNewBehaviorManager:ctor()
    self._signalList = {}
    self._tutorialQueue = {}
    self._curTree = nil
    self._isRun = false
    self._treeWaitSignals = {}
    self._pendingWaitEvents = {}
    self._activeWaitCounts = {}
    self:_init()
end

function TutorialNewBehaviorManager:_init()
    self._tutorialConfigMap = TutorialBehaviorHelper.getTutorialConfigList()
    self._enabled = true
    self:_initEvent()
    self:_registerHandler()
end

function TutorialNewBehaviorManager:resetConfigList()
	if not G_UserData:getBase():isNewGuide() then
		return
	end
	
	if self._resetCfgDone then
		return
	end
	self._resetCfgDone = true
	self._tutorialConfigMap = TutorialBehaviorHelper.getTutorialConfigList()
end

function TutorialNewBehaviorManager:_initEvent()
    table.insert(
        self._signalList,
        G_SignalManager:add(SignalConst.EVENT_TUTORIAL_GO_TUTORIAL, handler(self, self._onEventTutorialGo))
    )

    table.insert(
        self._signalList,
        G_SignalManager:add(SignalConst.EVENT_TUTORIAL_DO_TUTORIAL, handler(self, self._onEventTutorialDo))
    )
end

function TutorialNewBehaviorManager:_registerHandler()
    self:_deleteHandler()
    self._handler = scheduler.scheduleUpdateGlobal(handler(self, self._update))
end

function TutorialNewBehaviorManager:_deleteHandler()
    if self._handler then
        scheduler.unscheduleGlobal(self._handler)
        self._handler = nil
    end
end

function TutorialNewBehaviorManager:_goTutorial(tutorialName, notGoTick)
    if not self._enabled then
        return
    end
    if CONFIG_TUTORIAL_ENABLE ~= nil and CONFIG_TUTORIAL_ENABLE == false then
        return
    end
    -- logError("TutorialNewBehaviorManager:_goTutorial 1 " .. tutorialName)
    local curTutorialName = tutorialName
    while self._tutorialConfigMap[curTutorialName] do -- 循环查找
    
        local isActive, status = TutorialBehaviorHelper.checkNewTutorialIsActive(self._tutorialConfigMap[curTutorialName],curTutorialName)
        if not isActive then
            if status == 2 then
                break
            end
            local nextTutorialName = TutorialBehaviorHelper.getNextTutorialName(curTutorialName)
            crashPrint("TutorialNewBehaviorManager:_goTutorial Next " .. nextTutorialName)
            -- logError("TutorialNewBehaviorManager:_goTutorial Next " .. nextTutorialName)
            curTutorialName = nextTutorialName
        else
            crashPrint("TutorialNewBehaviorManager:_goTutorial 2 " .. curTutorialName)
            -- logError("TutorialNewBehaviorManager:_goTutorial 3 " .. curTutorialName)
            local tree = TutorialBehaviorParser.parse(curTutorialName, self._tutorialConfigMap[curTutorialName])
            self:_destroyCurTree()
            self._curTree = tree
            self:_attachTreeWaitCache(self._curTree)
            if self._curTree and (not notGoTick) then
                self._curTree:tick() -- 立刻执行一帧不等下一帧再执行了
                if self._curTree:isDone() then
                    self:_destroyCurTree()
                    local nextTutorialName = TutorialBehaviorHelper.getNextTutorialName(curTutorialName)
                    crashPrint("TutorialNewBehaviorManager:_goTutorial Next " .. nextTutorialName)
                    -- logError("TutorialNewBehaviorManager:_goTutorial Next " .. nextTutorialName)
                    curTutorialName = nextTutorialName
                else
                    break
                end
            else
                break
            end
        end
    end
end

function TutorialNewBehaviorManager:_collectWaitEvents(node, out)
    if not node then
        return
    end
    local cname = node.getName and node:getName() or node.__cname
    if cname == "TutorialWait" and node._content and node._content.eventId then
        local ev = node._content.eventId
        if not (SignalConst and ev == SignalConst.EVENT_TUTORIAL_CURRENT_END) then
            out[ev] = true
        end
    end
    local children = node._children
    if type(children) == "table" then
        for _, child in ipairs(children) do
            self:_collectWaitEvents(child, out)
        end
    end
end

function TutorialNewBehaviorManager:_clearTreeWaitCache()
    if self._treeWaitSignals then
        for _, sig in ipairs(self._treeWaitSignals) do
            if sig and sig.remove then
                pcall(function() sig:remove() end)
            end
        end
    end
    self._treeWaitSignals = {}
    self._pendingWaitEvents = {}
    self._activeWaitCounts = {}
end

function TutorialNewBehaviorManager:_attachTreeWaitCache(tree)
    self:_clearTreeWaitCache()
    if not tree or not G_SignalManager or not G_SignalManager.add then
        return
    end
    local events = {}
    self:_collectWaitEvents(tree, events)
    for eventId, _ in pairs(events) do
        local ev = eventId
        local sig = G_SignalManager:add(ev, function()
            if (self._activeWaitCounts[ev] or 0) <= 0 then
                self._pendingWaitEvents[ev] = nowSec()
            end
        end)
        if sig then
            table.insert(self._treeWaitSignals, sig)
        end
    end
end

function TutorialNewBehaviorManager:registerActiveWait(eventId)
    if not eventId then
        return
    end
    self._activeWaitCounts = self._activeWaitCounts or {}
    self._activeWaitCounts[eventId] = (self._activeWaitCounts[eventId] or 0) + 1
end

function TutorialNewBehaviorManager:unregisterActiveWait(eventId)
    if not eventId or not self._activeWaitCounts then
        return
    end
    local cur = (self._activeWaitCounts[eventId] or 0) - 1
    if cur < 0 then
        cur = 0
    end
    self._activeWaitCounts[eventId] = cur
end

function TutorialNewBehaviorManager:consumePendingWaitEvent(eventId, maxAgeSec)
    if not eventId or not self._pendingWaitEvents then
        return false
    end
    local ts = self._pendingWaitEvents[eventId]
    if not ts then
        return false
    end
    self._pendingWaitEvents[eventId] = nil
    local age = nowSec() - ts
    if age < 0 or age <= (maxAgeSec or 3) then
        return true
    end
    return false
end

function TutorialNewBehaviorManager:_destroyCurTree()
    self:_clearTreeWaitCache()
    if self._curTree then
        self._curTree:destroy()
        self._curTree = nil
    end
    if self._tipLayer and not tolua.isnull(self._tipLayer) then
        self._tipLayer:clearTip(true)
    end
end

function TutorialNewBehaviorManager:_curTreeIsDone()
    if self._curTree then
        return self._curTree:isDone()
    end
    return true
end

function TutorialNewBehaviorManager:_getLastTutorialName()
    if self._curTree then
        return self._curTree:getTutorialName()
    end
    return ""
end

function TutorialNewBehaviorManager:_getCurGuideId(curTutorial)
    local guildeId = TutorialConfig.MAP_NAME_TO_ID[curTutorial.name or ""] or 0
    crashPrint("TutorialNewBehaviorManager:_getCurGuideId 1 " .. guildeId)
    -- logError("TutorialNewBehaviorManager:_getCurGuideId 1 " .. guildeId)
    local curguildeId = G_UserData:getBase():getCurNewGuideId()
    if curguildeId == 0 then -- 还没进行过引导默认第一个
        curguildeId = FIRST_TUTORIAL
    end
    crashPrint("TutorialNewBehaviorManager:_getCurGuideId 2 " .. curguildeId)
    -- logError("TutorialNewBehaviorManager:_getCurGuideId 2 " .. curguildeId)
    if guildeId == 0 then
        if curguildeId % 100 ~= 0 then -- 当前引导执行完了
            curguildeId = math.ceil(curguildeId / 100) * 100
        end
        crashPrint("TutorialNewBehaviorManager:_getCurGuideId 3 " .. curguildeId)
        -- logError("TutorialNewBehaviorManager:_getCurGuideId 3 " .. curguildeId)
        return curguildeId
    else
        if guildeId >= curguildeId then
            crashPrint("TutorialNewBehaviorManager:_getCurGuideId 4 " .. guildeId)
            -- logError("TutorialNewBehaviorManager:_getCurGuideId 4 " .. guildeId)
            return guildeId
        else
            crashPrint("TutorialNewBehaviorManager:_getCurGuideId 5 " .. 0)
            -- logError("TutorialNewBehaviorManager:_getCurGuideId 5 " .. 0)
            return 0
        end
    end
end

function TutorialNewBehaviorManager:_update(dt)
    self:_tick(dt)
end

function TutorialNewBehaviorManager:_tick(dt)
    if not self._enabled then
        return
    end
    if CONFIG_TUTORIAL_ENABLE ~= nil and CONFIG_TUTORIAL_ENABLE == false then
        return
    end
    if self._jump then
        self._jump = false
        self:_destroyCurTree()
        return
    end
    if not self._curTree then -- 当前引导执行完看下有没有后续
        self:_popTutorialQueue()
    end
    if not self._curTree then -- 没有流程了，直接删除屏蔽层
        self:removeTipLayer()
        return
    end
    if self._curTree:isDone() then
        self:_destroyCurTree()
		G_AssistantManager:setIgnore(false)
    else
        self._curTree:tick(dt)
        if G_SceneManager:getRunningSceneName() == "labyrinth/view" then
            G_AssistantManager:setIgnore(false)
        else
            G_AssistantManager:setIgnore(true)
        end
    end
end

function TutorialNewBehaviorManager:getTipLayer()
    if not self._tipLayer or tolua.isnull(self._tipLayer) then
        self._tipLayer = require("app.scene.view.tutorial.TutorialTipLayer").new()
        G_TopLevelNode:addChild(self._tipLayer)
    end
    return self._tipLayer
end

function TutorialNewBehaviorManager:removeTipLayer()
    if self._tipLayer then
        if not tolua.isnull(self._tipLayer) then
            self._tipLayer:removeFromParent()
        end
        self._tipLayer = nil
		
		G_AssistantManager:setIgnore(false)
    end
end

function TutorialNewBehaviorManager:filterScene()
    local curSceneName = G_SceneManager:getRunningSceneName()
    local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
    if TutorialConfig.filterScene[curSceneName] then
        return true
    end
    return false
end

function TutorialNewBehaviorManager:_onEventTutorialDo(id, tutorialName)
    if not self._enabled then
        return
    end
    if CONFIG_TUTORIAL_ENABLE ~= nil and CONFIG_TUTORIAL_ENABLE == false then
        return
    end

    if not G_UserData:getBase():isNewGuide2() then
        return
    end

    if tutorialName == "" then
        return
    end

    if not TutorialConfig.MAP_NAME_TO_ID[tutorialName] then
        return
    end
    
    self._tutorialQueue = {}
    for k,v in pairs(self._tutorialConfigMap) do
        if string.find(k, tutorialName) then
            local tutorial = {}
            tutorial.name = k
            tutorial.id = v[1].id
            table.insert(self._tutorialQueue, tutorial)
        end
    end

    table.sort(self._tutorialQueue, function(a, b)
        return a.id < b.id
    end)

    local result = {}
    for i = 2, #self._tutorialQueue do
        table.insert(result, self._tutorialQueue[i])
    end
    self._tutorialQueue = result

    self:_goTutorial(tutorialName)
end

function TutorialNewBehaviorManager:_onEventTutorialGo(id, viewName)
    if not self._enabled then
        return
    end
    if CONFIG_TUTORIAL_ENABLE ~= nil and CONFIG_TUTORIAL_ENABLE == false then
        return
    end
    local viewTutorialName = ""
    if viewName then -- 如果启用用view映射引导没找到引导则不引导
        -- logError("TutorialNewBehaviorManager:_onEventTutorialGo " .. viewName)
        -- viewTutorialName = TutorialBehaviorHelper.getTutorialNameByViewName(viewName)
        -- if viewTutorialName == "" then
        --     return
        -- end
    end
    local tutorial = {}
    tutorial.name = viewTutorialName
    -- logError("TutorialNewBehaviorManager:_onEventTutorialGo " .. viewTutorialName)
    table.insert(self._tutorialQueue, tutorial)
    if not self._curTree then -- 当前没有直接进行
        self:_popTutorialQueue()
    end
end

function TutorialNewBehaviorManager:_popTutorialQueue() -- 查找当前队列是否有可引导
    if self:filterScene() then
        return
    end
    if #self._tutorialQueue == 0 then
        return
    end
    local startIndex = 0
    local curTutorialName = ""
    for i = 1, #self._tutorialQueue do
        startIndex = i
        local curTutorial = self._tutorialQueue[i]
        local lastName = self:_getLastTutorialName()
        local guildeId = self:_getCurGuideId(curTutorial)
        local tutorialName = TutorialConfig.getTutorialNameById(guildeId)
        crashPrint("TutorialNewBehaviorManager:_popTutorialQueue 1 " .. tutorialName)
        -- logError("TutorialNewBehaviorManager:_popTutorialQueue 1 " .. tutorialName)
        if tutorialName ~= lastName then
            curTutorialName = tutorialName
            break
        end
    end
    local result = {}
    for i = startIndex + 1, #self._tutorialQueue do
        table.insert(result, self._tutorialQueue[i])
    end
    crashPrint("TutorialNewBehaviorManager:_popTutorialQueue 2 " .. curTutorialName)
    -- logError("TutorialNewBehaviorManager:_popTutorialQueue 2 " .. curTutorialName)
    self._tutorialQueue = result

    self:_goTutorial(curTutorialName)
end

-- 一键跳过当前引导
function TutorialNewBehaviorManager:oneKeyJumpTutorial()
    self._jump = true
    if self._curTree then
        local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
        local baseId = TutorialConfig.MAP_NAME_TO_ID[self._curTree:getTutorialName()]
        if baseId then
            G_UserData:getBase():c2sUpdateGuideId(baseId + 1)
        end
    end
end

-- 屏蔽报错可能需要重新改动 ----
function TutorialNewBehaviorManager:clear()
    self:_deleteHandler()
    self:_destroyCurTree()
    self:removeTipLayer()
    for _, signal in ipairs(self._signalList) do
        signal:remove()
    end
    self._signalList = {}
end

function TutorialNewBehaviorManager:isTutorialEnabled()
    return false
end

function TutorialNewBehaviorManager:setTutorialEnabled(enabled)
    self._enabled = enabled
end

function TutorialNewBehaviorManager:hasOpeningTutorial()
end

function TutorialNewBehaviorManager:hasLoginTutorial(callback) -- 登录
    if not self._enabled then
        callback()
        return
    end
    if CONFIG_TUTORIAL_ENABLE ~= nil and CONFIG_TUTORIAL_ENABLE == false then
        callback()
        return
    end
    local guildeId = self:_getCurGuideId({})

    local tutorialName = TutorialConfig.getTutorialNameById(guildeId)

    self:_goTutorial(tutorialName, true)
   
    if not self._curTree then -- 没有直接回调
        callback()
    else
        if not self._curTree:isHaveForceScene() then -- 没有强切场景直接回调
            self:_destroyCurTree()
            callback()
        else
            self._curTree:tick()
            if self._curTree:isDone() then -- 有强切但还没满足条件
                self:_destroyCurTree()
                callback()
            end
        end
    end
end

function TutorialNewBehaviorManager:isDoingStep()
    return (not self:_curTreeIsDone())
end

function TutorialNewBehaviorManager:getCurTutorialName()
    if self._curTree then
        return self._curTree:getTutorialName()
    end
    return ""
end

function TutorialNewBehaviorManager:isInTutorial(name)
    if self._curTree then
        if self._curTree:getTutorialName() == name then
            return true
        end
    end
    return false
end

function TutorialNewBehaviorManager:reset()
    self:clear()
    self:_init()
end

function TutorialNewBehaviorManager:isTutorialDone(name)
    local guideId = G_UserData:getBase():getGuide_id()
    local myGuideId = TutorialConfig.MAP_NAME_TO_ID[name]
    if not myGuideId then
        return true
    end
    if guideId > myGuideId then
        return true
    end
    return false
end

-- 屏蔽报错可能需要重新改动 ----

return TutorialNewBehaviorManager
