--
-- Author: JerryHe
-- Date: 2020-02-27 13:24:05
-- Desc: 宴会

local SchedulerHelper 	= require("app.utils.SchedulerHelper")

local ActivitySubView 	= require("app.scene.view.activity.ActivitySubView")
local DinnerView 		= class("DinnerView", ActivitySubView)

local MAX_DINNER_NUM 	= 5 	-- 最多5个西瓜
local NPC_TEXT_WIDTH 	= 186

local TIME_BEGIN_1      = 12
local TIME_END_1        = 14

local TIME_BEGIN_2      = 18
local TIME_END_2        = 20

local TIME_BEGIN_3      = 21
local TIME_END_3        = 23

local CD_POSY           = 72
local TIP_POSY          = 98

local SPINE_ANIMATION_CHI       = "chi"             -- 吃瓜
local SPINE_ANIMATION_CHIBAO    = "chibao"          -- 吃饱
local SPINE_ANIMATION_MEICHI    = "meichi"          -- 活动未开始时的待机状态
local SPINE_ANIMATION_XIANGCHI  = "xiangchi"        -- 活动开始 准备吃西瓜的状态

local POS_CHI_X         = 430
local POS_OTHER         = 470

local BUBBLE_SHOW_TIME      = 5             -- bubble显示时间
local BUBBLE_HIDE_TIME_1    = 3             -- bubble隐藏最短时间
local BUBBLE_HIDE_TIME_2    = 10            -- bubble隐藏最大时间

local ACTION_SHOW           = 1
local ACTION_HIDE           = 2
local UIHelper = require("yoka.utils.UIHelper")

function DinnerView:ctor(mainView,activityId)
	self:_init(mainView,activityId)
    
    local resource = {
        file = Path.getCSB("DinnerView", "activity/dinner"),
        size        = G_ResolutionManager:getDesignSize(),
        binding = {
		},
    }
    DinnerView.super.ctor(self, resource)
end

function DinnerView:_init(mainView,activityId)
	self._mainView 		= mainView
	self._activityId 	= activityId

	self._textDinnerTime01 = nil--用餐时间
    self._textDinnerTime02 = nil
    self._textDinnerTime03 = nil
	self._textDinnerName01 = nil--用餐标题
	self._textDinnerName02 = nil
	self._textDinnerName03 = nil
    self._textCD            = nil--cd内容
	self._textCDTitle       = nil--cd标题
	self._dinnerNameTimeTexts   = nil--用餐标题时间控件列表
	self._refreshHandler    = nil
    self._clickEffectShow   = nil--吃包子的提示是否显示了
    
    self._clickIndex        = nil

    self._dinnerIndexInfo   = self:_getDinnerInfo()

    self._refreshRedPointFinish     = false         -- 西瓜吃完时，是否派发消息

    self._spineAnimation        = nil
    self._spineAnimationState   = true              -- 是否循环播放，只有吃是flase

    self._actionIndex   = ACTION_SHOW
    self._actionTime    = BUBBLE_SHOW_TIME
end

function DinnerView:_pullData()
	local hasActivityServerData = G_UserData:getWelfare():hasActivityData(self._activityId)
	if not hasActivityServerData  then
		G_UserData:getWelfare():pullActivityData(self._activityId)
	end
	return hasActivityServerData
end

function DinnerView:onCreate()

    self._bubbleNode:setVisible(false)

	self._dinnerNameTimeTexts 	= {
		{self._textDinnerName01,self._textDinnerTime01},
		{self._textDinnerName02,self._textDinnerTime02},
		{self._textDinnerName03,self._textDinnerTime03},
	}

    self:_initDinnerTimeText()
    
    self._imgDinnerList 		= {}
    for i = 1, MAX_DINNER_NUM do
        local imgDinner         = self["_imgDinner"..i]
        imgDinner:setTouchEnabled(true)
        imgDinner:addTouchEventListener(handler(self,self._onDinnerClick))
        imgDinner.dinnerIndex   = i

        self._imgDinnerList[i]  = imgDinner
    end

    self._titleLabel:setString(Lang.get("lang_activity_dinner_time_title"))
	UIHelper.adaptLabelContent3(self._titleLabel,95,20)
	
	self._titleLabel:setPositionX(self._imgBoard:getContentSize().width*0.5)
	self._imgTitleLeft:setPositionX(self._titleLabel:getPositionX() - self._titleLabel:getContentSize().width*0.5 - 10)
	self._imgTitleRight:setPositionX(self._titleLabel:getPositionX() + self._titleLabel:getContentSize().width*0.5 + 10)
	
	local param = {
		text = Lang.get("lang_activity_dinner_tips1",nil,true),
		other = {
			defaultSize = 18,
		}
	}
	
	local aligment = Lang.isLangChinese() and 2 or 1
	local label = UIHelper.createMultiAutoCenterRichTextByParam(param.text, param.other, nil, aligment ,380)
	label = UIHelper.adaptRichNode(label,param,380,nil,aligment)

	self._nodeTipsRich:addChild(label)
	local size = label:getContentSize()
	self._imgTipsDi:setContentSize(cc.size(self._imgTipsDi:getContentSize().width,size.height + 10))
	self._imgTipsDi:setPosition(cc.p(247.07,492.65 - self._imgTipsDi:getContentSize().height*0.5))
	self._nodeTipsRich:setPosition(cc.p(247.07,self._imgTipsDi:getPositionY()))
    self:asyncLoadEffectSpines()
    -- self:_initEffectSpines()
end

function DinnerView:_resetTextImages()
    DinnerView.super._resetTextImages(self)
    
    local imgLangLabelWidth = self._imgLangLabel:getContentSize().width
    local imgLangLabelPosX  = self._imgLangLabel:getPositionX()
    self._imgLangLabelLeft:setPositionX(imgLangLabelPosX - imgLangLabelWidth * 0.5)
    self._imgLangLabelRight:setPositionX(imgLangLabelPosX + imgLangLabelWidth * 0.5)
end

function DinnerView:onEnter()
	self:_initListener()

	local hasServerData = self:_pullData()
	local dinnerData = G_UserData:getActivityDinner()
	if not dinnerData._isGotActDinnerData then
		dinnerData:c2sGetActDinner()
	elseif hasServerData and dinnerData:isExpired() then
		G_UserData:getWelfare():pullActivityData(self._activityId)
	end

	self:_refreshData()

    self:_initHandler()

    -- self._bubbleNode:setScale(1)
    -- self._bubbleNode:setVisible(true)

    self._actionIndex   = ACTION_SHOW
    self._actionTime    = BUBBLE_SHOW_TIME
end

function DinnerView:onExit()
	self:_removeListener()
    self:_removeHandler()
    
    self._bubbleNode:stopAllActions()
    self._imageTemp:stopAllActions()
end

function DinnerView:onCleanup()
    G_EffectGfxMgr:clearSpriteFrames(self.__cname)
    G_SpineManager:removeSpineLoadHandlerByTarget(self)
end

-- 初始化点击
function DinnerView:_initDinnerInfo()
    self._currDinnerUnitData    = G_UserData:getActivityDinner():getCurrDinnerUnitData()
    self._imgVisibleNum         = G_UserData:getActivityDinner():getLeftDinnerNum()
    self._dinnerIndexInfo       = self:_getDinnerInfo()

    if self._dinnerIndexInfo and self._imgVisibleNum > 0 then
        self._refreshRedPointFinish     = false
    else
        if not self._refreshRedPointFinish then
            self._refreshRedPointFinish     = true
            local ActivityConst     = require("app.const.ActivityConst")
            G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE,FunctionConst.FUNC_WELFARE,{actId = ActivityConst.WELFARE_ID_DINNER} )
        end
    end

    if not self._dinnerIndexInfo.time or self._imgVisibleNum <= 0 then
        for i, v in ipairs(self._imgDinnerList) do
            v:setVisible(false)
        end
        self._imgHand:setVisible(false)
        return
    end

    for i, v in ipairs(self._imgDinnerList) do
        if self._dinnerIndexInfo["dinner_"..i] then
            v:setVisible(false)
        else
            v:setVisible(true)
        end
    end

    self._imgCD1:setVisible(self._imgVisibleNum <= 0)
    self._imgCD2:setVisible(self._imgVisibleNum <= 0)
    self._imgHand:setVisible(self._imgVisibleNum > 0)
end

function DinnerView:_initListener()
	G_SignalManager:beginCache(self.__cname)
		G_SignalManager:add(SignalConst.EVENT_WELFARE_DINNER_GET_INFO, handler(self, self._onEventWelfareDinnerGetInfo))
		G_SignalManager:add(SignalConst.EVENT_WELFARE_DINNER_EAT, handler(self, self._onEventWelfareDinnerEat))
	G_SignalManager:endCache()
end

function DinnerView:_removeListener()
	G_SignalManager:removeCache(self.__cname)
end

function DinnerView:_initHandler()
	if self._refreshHandler ~= nil then
        return
	end
	self._refreshHandler = SchedulerHelper.newSchedule(handler(self,self._onRefreshTick),1)
end

function DinnerView:_removeHandler()
	if self._refreshHandler ~= nil then
		SchedulerHelper.cancelSchedule(self._refreshHandler)
		self._refreshHandler = nil
	end
end

function DinnerView:enterModule()
	self._currNpcText = nil
	self:_refreshNpcText()
end

function DinnerView:_onRefreshTick(dt)
    self:_refreshData()
    
    self._actionTime    = self._actionTime - dt
    if self._actionTime <= 0 then
        if self._actionIndex == ACTION_SHOW then
            self._actionIndex   = ACTION_HIDE
            self._actionTime    = math.random(BUBBLE_HIDE_TIME_1,BUBBLE_HIDE_TIME_2)
            logWarn("[ 要隐藏的时间 "..self._actionTime.." ]")
            self:_doHideAnimation()
        else
            self._actionIndex   = ACTION_SHOW
            self._actionTime    = BUBBLE_SHOW_TIME
            self:_doShowAnimation()
        end
    end
end

function DinnerView:_refreshData(notSpineAnimation)
    self:_initDinnerInfo()
	self:_refreshDinnerTimeText()
	self:_refreshNpcText()
	self:_refreshCdText()

    local spineAnimation = self:_initSpineAnimation()
    self:_resetSpineAnimation(spineAnimation)
end

function DinnerView:_onEventWelfareDinnerGetInfo(event,id,message)
    self:_refreshData()
end

function DinnerView:_onEventWelfareDinnerEat(event,id,message)    
	if not self._clickIndex then
		for i = 1, MAX_DINNER_NUM do
			if self._imgDinnerList[i]:isVisible() then
				self._clickIndex = self._imgDinnerList[i].dinnerIndex
				break
			end
		end
	end
	if not self._clickIndex then
		return
	end
    print("[ 吃西瓜成功，被吃的西瓜序号 "..self._clickIndex.." ]")
    self._imgDinnerList[self._clickIndex]:setVisible(false)

    self:_saveDinnerIndex(self._clickIndex)

    self._clickIndex    = nil

    self._imgVisibleNum = self._imgVisibleNum - 1

    self._imgCD1:setVisible(self._imgVisibleNum <= 0)
    self._imgCD2:setVisible(self._imgVisibleNum <= 0)
    self._imgHand:setVisible(self._imgVisibleNum > 0)

    print("[ 剩余西瓜 "..self._imgVisibleNum.." ]")
    print("[ 手的可见性 "..tostring(self._imgVisibleNum > 0).." CD 背景可见性 "..tostring(self._imgVisibleNum <= 0).." ]")

    self:_resetSpineAnimation(SPINE_ANIMATION_CHI)

	self:_refreshData()

    self:_onShowRewardItems(message)
end

function DinnerView:_onShowRewardItems(message)
	local awards = rawget(message,"awards") or {}
	if awards then
		G_Prompt:showAwards(awards)
	end
end

function DinnerView:_initDinnerTimeText()
	local maxW = 0 --多语言适配用，找出最大的labels组合宽度作为适配的宽度
	local dinnerUnitDatas = G_UserData:getActivityDinner():getTodayAllDinnerUnitDatas()
	for k,nameTimeText in ipairs(self._dinnerNameTimeTexts ) do
		local dinnerUnitData = dinnerUnitDatas[k]
		if not dinnerUnitData then
			nameTimeText[1]:setVisible(false)
			nameTimeText[2]:setVisible(false)
		else
			nameTimeText[1]:setVisible(true)
			nameTimeText[2]:setVisible(true)
			nameTimeText[1]:setString(dinnerUnitData:getConfig().name)
			nameTimeText[2]:setString(G_ServerTime:formatZoneTimeMulti(dinnerUnitData:getConfig().time_txt))
			--UIHelper.adaptLabelContent3(nameTimeText[1],60,20)
			
			if nameTimeText[1]:getContentSize().width + nameTimeText[2]:getContentSize().width > maxW then
				maxW = nameTimeText[1]:getContentSize().width + nameTimeText[2]:getContentSize().width
			end
		end
	end
	
	if not Lang.isLangChinese() then
		local split = 7
		maxW = maxW + split
		local dx = 12.5
		local bgWidth = dx*2 + maxW
		if bgWidth > self._imgBoard:getContentSize().width then
			self._imgBoard:setContentSize(cc.size(bgWidth,self._imgBoard:getContentSize().height))
		end
		local contentW = self._imgBoard:getContentSize().width - dx*2
		local startX = (contentW - maxW)/2 + dx
		local endX = self._imgBoard:getContentSize().width - startX
		for k,nameTimeText in ipairs(self._dinnerNameTimeTexts) do
			nameTimeText[1]:setPositionX(startX)
			nameTimeText[2]:setPositionX(endX - nameTimeText[2]:getContentSize().width)
		end
		self._imgTopLine:setPositionX(self._imgBoard:getContentSize().width*0.5)
		self._imgChoose:setContentSize(cc.size(bgWidth - 14,self._imgChoose:getContentSize().height))
		self._imgLight:setContentSize(cc.size(bgWidth,self._imgLight:getContentSize().height))
		self._imgChoose:setPositionX(bgWidth*0.5)
		self._imgLight:setPositionX(self._imgChoose:getContentSize().width*0.5)
	end
end

-- 领体力中，宴会的字体颜色不需要变化
function DinnerView:_refreshDinnerTimeText()
    local dinnerUnitDatas   = G_UserData:getActivityDinner():getTodayAllDinnerUnitDatas()
    local currUnit          = self._currDinnerUnitData or G_UserData:getActivityDinner():getCurrDinnerUnitData()
    local hasDinner         = false
	for k,nameTimeText in ipairs(self._dinnerNameTimeTexts ) do
		local dinnerUnitData = dinnerUnitDatas[k]
		if dinnerUnitData  then
            if currUnit and dinnerUnitData:getId() == currUnit:getId() and not currUnit:hasEatDinner() then
                hasDinner   = true
                self._imgChoose:setPositionY(nameTimeText[1]:getPositionY())
                break
            elseif not currUnit and dinnerUnitData:isInDinnerTime() then
                hasDinner   = true
                self._imgChoose:setPositionY(nameTimeText[1]:getPositionY())
			end
		end
    end
    
    self._imgChoose:setVisible(hasDinner)
end

function DinnerView:_runClickZoomAction(node)
	node:stopAllActions()
	local action1 = cc.ScaleTo:create(0.6, 1.3)
	local action2 = cc.ScaleTo:create(0.6, 1)
	local seq = cc.Sequence:create(action1, action2)
	local rep = cc.RepeatForever:create(seq)
	node:runAction(rep)
end

function DinnerView:_refreshCdText()
	local hasData = G_UserData:getActivityDinner():getBaseActivityData():isHasData()
    if not hasData then
		self._textCD:setVisible(false)
		self._textCDTitle:setVisible(false)
        self._textCDHint:setVisible(false)
        
        self._imgCD1:setVisible(false)
        self._imgCD2:setVisible(false)
		return
    end
    
	local text,cdText = self:_getCDHintText()

	if cdText then
		self._textCD:setVisible(true)
		self._textCDTitle:setVisible(true)
		self._textCDHint:setVisible(false)

        self._imgCD1:setVisible(true)
        self._imgCD2:setVisible(true)

		self._textCD:setString(cdText)
        self._textCDTitle:setString(text)
        
        self._textCDHint:setPositionY(TIP_POSY)
	else
		self._textCD:setVisible(false)
		self._textCDTitle:setVisible(false)
		self._textCDHint:setVisible(true)
        self._textCDHint:setString(text)

        self._textCDHint:setPositionY((CD_POSY + TIP_POSY)/2)
        
        if text ~= "" then
            self._imgCD1:setVisible(true)
            self._imgCD2:setVisible(true)
        end
	end

end

function DinnerView:_getCDHintText()
	local actDinner = G_UserData:getActivityDinner()
	local currDinnerUnitData = actDinner:getCurrDinnerUnitData()
	if currDinnerUnitData then--在宴会时间点内
		if not currDinnerUnitData:hasEatDinner() then
            return ""
		end
	end

	local nextDinnerUnitData = actDinner:getNextDinnerUnitData()
	if nextDinnerUnitData then
		local curTime = G_ServerTime:getTime()
		local hasSeconds = G_ServerTime:secondsFromToday(curTime)
		local cdSeconds = nextDinnerUnitData:getStartTime()-hasSeconds
		local cdText = G_ServerTime:_secondToString(cdSeconds)
		return Lang.get("lang_activity_dinner_cd_hint_02"),cdText
	else
		return Lang.get("lang_activity_dinner_cd_hint_03")--今天的宴会已经结束
	end

end

--返回NPC文字
function DinnerView:_getNpcText()
	local currtDinnerUnitData = G_UserData:getActivityDinner():getCurrDinnerUnitData()
    if not currtDinnerUnitData then 
		return Lang.get("lang_activity_dinner_npc_hint_1")
	else
		if not currtDinnerUnitData:hasEatDinner() then
			return currtDinnerUnitData:getConfig().chat_before
		else
			return currtDinnerUnitData:getConfig().chat_after
		end
	end
end

function DinnerView:_refreshNpcText()
	local hasData = G_UserData:getActivityDinner():getBaseActivityData():isHasData()
	if not hasData then
		self._textBubble:setVisible(false)
		self._imgBubble:setVisible(false)
	else
		self._textBubble:setVisible(true)
		self._imgBubble:setVisible(true)
		local npcText = self:_getNpcText()
		self._textBubble:setString(npcText)

		local contentSize 	= self._textBubble:getContentSize()
		if contentSize.width > NPC_TEXT_WIDTH then
			local dis 		= contentSize.width - NPC_TEXT_WIDTH
			self._imgBubble:setContentSize(242 + dis,88)
		end
	end
end

function DinnerView:_setNpcText(text)
	-- if self._currNpcText == text then
	-- 	return
	-- end
	-- self._currNpcText = text
	-- self._commonBubble:setString(text,325,true,325,76)
end

-- 新增逻辑
function DinnerView:_onDinnerClick(sender,state)
    if state == ccui.TouchEventType.ended then
        self._clickIndex = sender.dinnerIndex
		G_UserData:getActivityDinner():c2sActDinner()
	end
end

function DinnerView:_getDinnerInfo()
    local result            = {}
    local curServerTime     = os.date("*t", G_ServerTime:getTime())
    local timeStr           = nil

    -- PLAN FIX 2: Makan Semangka 24 Jam — selama ada meal hari ini yang belum dimakan,
    -- selalu isi result.time per mealId (1..3) agar ke-5 semangka selalu muncul 24 jam penuh.
    local currUnit = self._currDinnerUnitData
        or (G_UserData and G_UserData.getActivityDinner and G_UserData:getActivityDinner() and G_UserData:getActivityDinner():getCurrDinnerUnitData())
    if currUnit and not currUnit:hasEatDinner() then
        local mealId = currUnit:getId()
        timeStr = curServerTime.year .. "-" .. curServerTime.month .. "-" .. curServerTime.day .. "-meal-" .. tostring(mealId)
    end

    result.time             = timeStr

    local history   = G_StorageManager:load("dinner_index"..G_UserData:getBase():getId())
    if not history then
        return result
    end

    local content   = json.decode(history)
    if timeStr == nil or type(content) ~= "table" then
        return result
    end

    if content.time ~= timeStr then
        return result
    end

    return content
end

function DinnerView:_saveDinnerIndex(index)
    self._dinnerIndexInfo["dinner_"..index]     = index
    local str       = json.encode(self._dinnerIndexInfo)
    G_StorageManager:save("dinner_index"..G_UserData:getBase():getId(),str)
end

function DinnerView:_createHandEffect()
    G_EffectGfxMgr:createUIPlayGfx(self._imgHand,"effect_chuping_shou",nil,true,cc.p(100,100),self.__cname)
end

function DinnerView:_createEffect()
    G_EffectGfxMgr:createUIPlayMovingGfx(self._nodeEffectBack,"moving_guatian_medium", nil, nil,false,self.__cname)
    G_EffectGfxMgr:createUIPlayMovingGfx(self._nodeEffectFront,"moving_guatian_fore", nil, nil,false,self.__cname)
end

function DinnerView:_createSpineNode()
    self._spineNode = nil
    self._spineNode = require("yoka.node.SpineNode").new(1, cc.size(500, 640))
    self._spineNode:setAsset(Path.getEffectSpine("chigua"))

    self._spineNode:setPosition(cc.p(422,180))

    self._nodeSpine:addChild(self._spineNode)
end

function DinnerView:_resetSpineAnimation(spineAnimation)
    if not self._spineNode then
        return
    end

    if self._spineAnimation == SPINE_ANIMATION_CHI and spineAnimation ~= self._spineAnimation then
        -- logWarn("[ DinnierView:_resetSpineAnimation, current animation is chi not deal other animation ]")
        return
    end

    if self._spineAnimation ~= SPINE_ANIMATION_CHI and self._spineAnimation == spineAnimation then
        -- logWarn("[ DinnierView:_resetSpineAnimation spineAnimation is "..spineAnimation..", doing no need reset ]")
        return
    end

    self._spineAnimation    = spineAnimation

    if spineAnimation == SPINE_ANIMATION_CHI then
        self._spineAnimationState   = false

        self._spineNode.signalComplet:addOnce(function()
            self._spineAnimationState   = true

            self._spineAnimation = self:_initSpineAnimation()
            
            self._spineNode:setAnimation(self._spineAnimation, self._spineAnimationState)

            self._nodePig:setPositionX(self:_getNoticePosX(self._spineAnimation))
        end)
    else
        self._spineAnimationState   = true
    end

    self._nodePig:setPositionX(self:_getNoticePosX(spineAnimation))

    self._spineNode:setAnimation(self._spineAnimation, self._spineAnimationState)
end

function DinnerView:_initSpineAnimation()
    if not self._imgVisibleNum then
        return
    end
    local spineAnimation        = nil

    local currtDinnerUnitData = G_UserData:getActivityDinner():getCurrDinnerUnitData()

    if currtDinnerUnitData then
        -- 还有活动
        if self._imgVisibleNum > 0 then
            spineAnimation      = SPINE_ANIMATION_XIANGCHI
        else
            spineAnimation      = SPINE_ANIMATION_CHIBAO
        end
    else
        -- 没有活动
        spineAnimation      = SPINE_ANIMATION_MEICHI
    end

    -- logWarn("[ DinnerView:_initSpineAnimation animation "..spineAnimation.." ]")
    return spineAnimation
end

function DinnerView:_getNoticePosX(spineAnimation)
    if spineAnimation == SPINE_ANIMATION_CHI or spineAnimation == SPINE_ANIMATION_XIANGCHI then
        return POS_CHI_X
    else
        return POS_OTHER
    end
end

function DinnerView:_doHideAnimation()
    logWarn("[ DinnerView:_doHideAnimation ]")
    local actions   = {}
    actions[1]      = cc.ScaleTo:create(0.1,0.1)
    actions[2]      = cc.CallFunc:create(function()
        self._bubbleNode:setVisible(false)
    end)

    self._bubbleNode:runAction(cc.Sequence:create(actions))
end

function DinnerView:_doShowAnimation()
    local actions   = {}
    actions[1]      = cc.CallFunc:create(function()
        self._bubbleNode:setVisible(true)
    end)
    actions[2]      = cc.ScaleTo:create(0.1,1)

    self._bubbleNode:runAction(cc.Sequence:create(actions))
end

function DinnerView:_initEffectSpines()
    if self._effectSpines then
        return self._effectSpines
    end

    self._effectSpines  = {"chigua","guatian1","guatian2","guatianlizi"}
    self._spineNum      = 4

    return self._effectSpines
end

function DinnerView:asyncLoadEffectSpines()
    self:_initEffectSpines()

    local spineIndex    = 0
    for key, value in pairs(self._effectSpines) do
        local ret = G_SpineManager:addSpineAsync("res/ui_effect/spine/"..value, 1, function ()
            spineIndex = spineIndex + 1
            if spineIndex >= self._spineNum then
                G_SpineManager:removeSpineLoadHandlerByTarget(self)

                self:_createHandEffect()
                self:_createSpineNode()
                self:_createEffect()

                local spineAnimation = self:_initSpineAnimation()
                if not spineAnimation then
                    print("[ DinnerView:asyncLoadEffectSpines not spineAnimation ]")
                    return
                end
                self:_resetSpineAnimation(spineAnimation)

                local actions   = {}
                actions[1]      = cc.FadeOut:create(1)
                actions[2]      = cc.CallFunc:create(function()
                    self._imageTemp:setVisible(false)
                end)

                self._bubbleNode:setScale(1)
                self._bubbleNode:setVisible(true)

                self._imageTemp:runAction(cc.Sequence:create(actions))
            end
        end, self)
    end
end

return DinnerView
