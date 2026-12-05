--场景点击Node
--场景上的功能节点
--处理 文字update， 点击事件等

local scheduler             = require("cocos.framework.scheduler")
local MineCraftHelper       = require("app.scene.view.mineCraft.MineCraftHelper")
local MythicDrawDataHelper  = require("app.scene.view.mythicEquipDraw.MythicDrawDataHelper")

local MineConst = require("app.const.MineConst")

local ViewBase = require("app.ui.ViewBase")
local MainFuncNode = class("MainFuncNode", ViewBase)
local FunctionCheck = require("app.utils.logic.FunctionCheck")
local RedPointHelper = require("app.data.RedPointHelper")
local UIHelper = require("yoka.utils.UIHelper")

function MainFuncNode:ctor(parent)
    self._resourceNode = nil
    self._panelClick = nil
    self._touchEnabled = true
    self._parent = parent

    self._timeInterval  = 0

    local resource = {
        file = Path.getCSB("MainFuncNode", "main"),
        binding = {}
    }
    MainFuncNode.super.ctor(self, resource)
end

function MainFuncNode:onCreate()
    self._panelClick:addClickEventListenerEx(handler(self, self._onPanelClick))
    self._panelClick:setSwallowTouches(true)
    if self._imgNameBk then
        self._imgNameBk:setTouchEnabled(true)
        self._imgNameBk:setSwallowTouches(true)
        self._imgNameBk:addClickEventListenerEx(handler(self, self._onPanelClick))
    end
    if self._imgTips then
        self._imgTips:setTouchEnabled(true)
        self._imgTips:setSwallowTouches(true)
        self._imgTips:addClickEventListenerEx(handler(self, self._onPanelClick))
    end
end

function MainFuncNode:onEnter()
    self._signalEventUserLevelUp = G_SignalManager:add(SignalConst.EVENT_USER_LEVELUP, handler(self, self.refreshUI))
    self._signalEventRedPointUpdate =  G_SignalManager:add(SignalConst.EVENT_RED_POINT_UPDATE, handler(self,self._onEventRedPointUpdate))
    self._signalEventClearScheduler = G_SignalManager:add(SignalConst.EVENT_CLEAR_SCHEDULER, handler(self,self._onEventClearScheduler))
	self:_updateRedPoint()

    self:_initTimeHandler()
    self:_checkMineNewFlag()
    self:_checkMythicDrawNewFlag()
end

function MainFuncNode:onExit()
    self._signalEventUserLevelUp:remove()
    self._signalEventUserLevelUp = nil

    self._signalEventRedPointUpdate:remove()
    self._signalEventRedPointUpdate = nil
	
	self._signalEventClearScheduler:remove()
	self._signalEventClearScheduler = nil
    
    self._imgTips:stopAllActions()
    self._imgTips:setVisible(false)

    self:_removeTimeHandler()
end

function MainFuncNode:onCleanup()
	G_EffectGfxMgr:clearSpriteFrames(self)
end

function MainFuncNode:_onEventRedPointUpdate(eventName,funcId)
	if self._userData and funcId and funcId ~= self._userData.function_id then
		-- 有下发func_id，并且func_id不是自己，不处理相关红点
		return
	end
    self:_updateRedPoint()
end

function MainFuncNode:refreshUI()
    local isOpen = FunctionCheck.funcIsOpenedNoCommit(self._userData.function_id)
    self._imgNameBk:setVisible(isOpen)
    self._panelClick:setVisible(isOpen)

    self:_checkMineNewFlag()
    self:_checkMythicDrawNewFlag()
end

function MainFuncNode:_updateRedPoint()
    local red = RedPointHelper.isModuleReach(self._userData.function_id)
    if not red then
        self._redPoint:setVisible(false)
        self._nodeEffect:setVisible(false)
        return
    end

    self._nodeEffect:setVisible(true)
    if self._imgNewFlg then
        if not self._imgNewFlg:isVisible() then
            self._redPoint:setVisible(true)
        else
            self._redPoint:setVisible(false)
        end
    else
        self._redPoint:setVisible(true)
    end
end

function MainFuncNode:updateUI(data)
    self:setName("MainFuncNode" .. data.function_id)
    
    self._imgTips:setVisible(false)

    local openDay = G_UserData:getBase():getOpenServerDayNum()
    if openDay <= 3 then
        if data.function_id == "DRAW_HERO" then
            self._textTips:setString(Lang.get("lang_main_draw_hero"))
            UIHelper.adaptLabelContent(self._textTips,120,55,20,nil,nil,true)
            self._imgTips:setVisible(true)

            self._imgTips:setScale(0.1)
            self._imgTips:setOpacity(0)

            local actions = {}
            actions[1] = cc.ScaleTo:create(0.2, 1)
            actions[2] = cc.FadeIn:create(0.2)

            self._imgTips:runAction(cc.Spawn:create(actions[1], actions[2]))
        end
    end

    self._userData = data
    self:setPosition(data.res_x + data.res_width/2, data.res_y)
    self._imageLock:setVisible(false)
    local clickW = math.max(data.res_width or 168, 200)
    local clickH = math.max(data.res_high or 145, (data.name_y or 0) + 70)
    self._panelClick:setContentSize(cc.size(clickW, clickH))
    if data.function_id == "DRAW_HERO" or (FunctionConst and data.function_id == FunctionConst.FUNC_DRAW_HERO) then
        self:setLocalZOrder(2500)
    end
    
    self._textName:setString(data.name)
    self._imgNameBk:setPosition(cc.p(0, data.res_high))
    local hasFunc = (self._userData.function_id ~= "")
    self._panelClick:setTouchEnabled(hasFunc)
    if self._imgNameBk then
        self._imgNameBk:setTouchEnabled(hasFunc)
    end
    if self._imgTips then
        self._imgTips:setTouchEnabled(hasFunc)
    end

    self:changeLanguage()

    self:_showDrawEffect()
end

function MainFuncNode:_onPanelClick(sender, state)
    if UIHelper.isClick(sender, state) then
        if self._userData and self._touchEnabled then
            local funcId    = self._userData.function_id
            local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
            WayFuncDataHelper.gotoModuleByFuncId(funcId)
            self._parent:setNotDispatchTouch(true)
        end
    end
end

function MainFuncNode:setTouchEnabled(enabled)
    self._touchEnabled = enabled
end

-- 矿战定时器，判断新赛季是否开始，如果开始并且没有进入过，要显示“新”
function MainFuncNode:_initTimeHandler()
    if self._userData.function_id ~= FunctionConst.FUNC_MINE_CRAFT then
        return
    end

    if not self._imgNameBk:isVisible() then
        return
    end

    if not self._scheduler then
        self._scheduler         = scheduler.scheduleUpdateGlobal(handler(self, self._update))
    end
end

function MainFuncNode:_removeTimeHandler()
    if self._scheduler then
		scheduler.unscheduleGlobal(self._scheduler)
		self._scheduler = nil
	end
end

function MainFuncNode:_update(dt)
    self._timeInterval  = self._timeInterval + dt
    if self._timeInterval >= 1 then
        self._timeInterval  = 0

        self:_checkMineNewFlag(true)
    end
end

function MainFuncNode:_checkMineNewFlag(isTimeHandle)
    if not isTimeHandle then
        if self._userData.function_id ~= FunctionConst.FUNC_MINE_CRAFT then
            return
        end
    
        if not self._imgNameBk:isVisible() then
            return
        end
    end

    if MineCraftHelper.checkMineTimeValid() then
        -- 周二8点到周日23点
        local thisWeekFinish = MineCraftHelper.checkMineNewFlagInMainFinish()

        self._imgNewFlg:setVisible(not thisWeekFinish)
    else
        -- logWarn("[ 不在合法时间内，不显示 ]")
        self._imgNewFlg:setVisible(false)
    end

    self:_updateRedPoint()
end

function MainFuncNode:_checkMythicDrawNewFlag(isTimeHandle)
    if self._userData.function_id ~= FunctionConst.FUNC_DRAW_HERO then
        return
    end
    if not self._imgNameBk:isVisible() then
        return
    end

    if MythicDrawDataHelper.isShowNewLimitDraw() then
        self._imgNewFlg:setVisible(true)
    else
        -- logWarn("[ 不在合法时间内，不显示 ]")
        self._imgNewFlg:setVisible(false)
    end

    self:_updateRedPoint()
end

function MainFuncNode:_showDrawEffect()
    if self._userData.function_id ~= FunctionConst.FUNC_DRAW_HERO then
        return
    end

    if self._drawEffect then
        return
    end
    self._drawEffect =  G_EffectGfxMgr:createUIPlayGfx(self._nodeEffect,"effect_zhaomurukou_tx",nil,nil,nil,self)
end

function MainFuncNode:changeLanguage()
	if self._lastLang and self._lastLang == Lang.lang then
		return
	end
	
	self._lastLang = Lang.lang
    self._textName:setTextAreaSize(cc.size(0,0))
    self._textName:setTextHorizontalAlignment(cc.TEXT_ALIGNMENT_CENTER)
    self._textName:setTextVerticalAlignment(cc.VERTICAL_TEXT_ALIGNMENT_CENTER)
    self._textName:setString(self._userData.name)

    self._imgNewFlg:ignoreContentAdaptWithSize(true)
    self._imgNewFlg:loadTexture(Path.getCommonText("sign_com_new"))

    self._imgNameBk:ignoreContentAdaptWithSize(true)
    if Lang.lang ~= Lang.CN and Lang.lang ~= Lang.TW and Lang.lang ~= Lang.JP then
        self._imgNameBk:loadTexture(Path.getMainImage("main_bulidbg_en"))

        self._imgNameBk:setAnchorPoint(0.5,0.5)
        self._imgNameBk:setPosition(0, self._userData.name_y)

        local imgNameBkSize = self._imgNameBk:getContentSize()

        self._imgNewFlg:setPosition(0,imgNameBkSize.height * 0.5)
        self._redPoint:setPosition(imgNameBkSize.width - 5,imgNameBkSize.height - 5)

        self._textName:setAnchorPoint(0.5,0.5)
        self._textName:setPosition(imgNameBkSize.width * 0.5,imgNameBkSize.height * 0.5)

        UIHelper.adaptLabelContent3(self._textName,124,18)
    else
        self._imgNameBk:loadTexture(Path.getMainImage("main_bulidbg"))
        self._imgNameBk:setAnchorPoint(0,1)
        self._imgNameBk:setPosition(0,self._userData.res_high)

        local imgNameBkSize = self._imgNameBk:getContentSize()

        self._textName:setFontSize(20)
        self._textName:setTextAreaSize(cc.size(22,100))
        self._textName:setAnchorPoint(0.5,0.5)
        self._textName:setPosition(imgNameBkSize.width * 0.5,imgNameBkSize.height * 0.5)

        self._redPoint:setPosition(imgNameBkSize.width - 5,imgNameBkSize.height - 5)

        self._imgNewFlg:setPosition(imgNameBkSize.width * 0.5,imgNameBkSize.height - 5)
    end
end

function MainFuncNode:_onEventClearScheduler()
	print("MainFuncNode:_onEventClearScheduler")
	self:_removeTimeHandler()
end

return MainFuncNode
