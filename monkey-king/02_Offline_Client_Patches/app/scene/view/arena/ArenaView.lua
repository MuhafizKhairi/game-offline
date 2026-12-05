--竞技场主页面
local ViewBase = require("app.ui.ViewBase")
local ArenaView = class("ArenaView", ViewBase)
local ArenaScrollNode = require("app.scene.view.arena.ArenaScrollNode")
local DataConst = require("app.const.DataConst")
local PopupArenaSweep = require("app.scene.view.arena.PopupArenaSweep")
local AudioConst = require("app.const.AudioConst")
local ArenaHelper = require("app.scene.view.arena.ArenaHelper")
local PopupRankUpReward = require("app.scene.view.arena.PopupRankUpReward")
local UIHelper = require("yoka.utils.UIHelper")
-- local lfunctimer = require("app.utils.lfunctimer")
local OTHER_OFFSET = 109

function ArenaView:waitEnterMsg(callBack)
    local function onMsgCallBack()
        callBack()
    end
    G_UserData:getArenaData():c2sGetArenaInfo()
    local signal = G_SignalManager:add(SignalConst.EVENT_ARENA_GET_ARENA_INFO, onMsgCallBack)
    return signal
end

function ArenaView:ctor()
    self._needRequest = false

    local resource = {
        file = Path.getCSB("ArenaView", "arena"),
        size = G_ResolutionManager:getDesignSize(),
        binding = {
            _btnShop = {
                events = {{event = "touch", method = "_onBtnShop"}}
            },
            _btnTeam = {
                events = {{event = "touch", method = "_onBtnTeam"}}
            },
            _btnRankReward = {
                events = {{event = "touch", method = "_onBtnRankReward"}}
            },
            _btnReport = {
                events = {{event = "touch", method = "_onBtnReport"}}
            },
            _btnRank = {
                events = {{event = "touch", method = "_onBtnRank"}}
            }
        },
        noLanguage = true
    }
    self:setName("ArenaView")
    ArenaView.super.ctor(self, resource)
end

function ArenaView:onCreate()
    self._topbarBase:setTitle(Lang.get("lang_sys_arena_title"))
    local TopBarStyleConst = require("app.const.TopBarStyleConst")
    self._topbarBase:updateUI(TopBarStyleConst.STYLE_ARENA)
    local RuleConst = require("app.const.RuleConst")
    self._topbarBase:setTopbarHelp(RuleConst.ARENA_RULE)

    self._btnRankReward:updateUI(FunctionConst.FUNC_ARENA_RANK_REWARD)
	self._btnShop:updateUI(FunctionConst.FUNC_ARENA_SHOP)
	self._btnReport:updateUI(FunctionConst.FUNC_ARENA_REPORT)
	self._btnRank:updateUI(FunctionConst.FUNC_ARENA_RANK,nil,nil,nil,3)
	self._btnTeam:updateUI(FunctionConst.FUNC_TEAM)
	self._btnTeam:loadCustomIcon(Path.getCommonIcon("main2", "com_zhenrong"))
    self._btnTeam:setDescTextShow()
	
	-- 按钮文字
	-- 后续添加入口，这里也要添加
	local labels = nil
	if Lang.lang == Lang.JP or Lang.lang == Lang.KR then
		labels = {
			self._btnRankReward:getTextDes(),
			self._btnShop:getTextDes(),
			self._btnReport:getTextDes(),
			self._btnTeam:getTextDes()
		}
	else
		labels = {
			self._btnRankReward:getTextDes(),
			self._btnShop:getTextDes(),
			self._btnReport:getTextDes(),
			self._btnRank:getTextDes(),
			self._btnTeam:getTextDes()
		}
	end
    UIHelper.adaptLabelsToMinFontSize(labels,88,48,18,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)


    self._areaScrollNode = ArenaScrollNode.new(self)
    local posX = self._nodeScrollView:getPositionX()
    self._nodeScrollView:addChild(self._areaScrollNode)
    self._arenaFuncConst = require("app.config.function_cost").get(DataConst.VIP_FUNC_TYPE_ARENA_TIMES)
    assert(self._arenaFuncConst, "can not find funcion_cost cfg by id " .. DataConst.VIP_FUNC_TYPE_ARENA_TIMES)
    self._panelTouch:setVisible(false)
    self._needJump = true
    -- lfunctimer.set_config({key = self.__cname}) -- set config before start hook
end

function ArenaView:onEnter()
    -- lfunctimer.start() -- set hook on "call"s and "return"s
    local runningScene = G_SceneManager:getRunningScene()
    runningScene:addGetUserBaseInfoEvent()
    G_UserData:getUserSetting():setArenaEnter()
    G_AudioManager:playMusicWithId(AudioConst.MUSIC_BGM_ARENA)

    G_SignalManager:beginCache(self.__cname)
    G_SignalManager:add(SignalConst.EVENT_ARENA_FIGHT_COUNT, handler(self, self._onEventGetChallengeArena))
    G_SignalManager:add(SignalConst.EVENT_ARENA_GET_ARENA_INFO, handler(self, self._onGetArenaInfo))
    G_SignalManager:add(SignalConst.EVENT_RED_POINT_UPDATE, handler(self, self._onEventRedPointUpdate))
    G_SignalManager:add(SignalConst.EVENT_ARENA_WIN_POPUP_AWARD, handler(self, self._onEventPopupWinAward))
    G_SignalManager:add(SignalConst.EVENT_ARENA_BUY_COUNT, handler(self, self._onEventGetBuyArenaCount))
    G_SignalManager:add(SignalConst.EVENT_ARENA_DAILY_REWARDS, handler(self, self._onEventGetDailyRewards))
    G_SignalManager:add(SignalConst.EVENT_ARENA_GET_REWARD, handler(self, self._onEventGetReward))
    G_SignalManager:add(SignalConst.EVENT_ARENA_FIGHT_FAIL, handler(self, self._onEventFightFail))
	G_SignalManager:add(SignalConst.EVENT_COMMON_ZERO_NOTICE, handler(self, self._onEventCommonZeroNotice))
	G_SignalManager:endCache()

	G_UserData:getArenaData():clearUserDetailInfos()
    if self._needRequest then
        G_UserData:getArenaData():c2sGetArenaInfo()
        self._needRequest = false
    else
        self:_updateAreaUI()
    end

    --
    self:_onEventRedPointUpdate()
    self:_onEventGetReward()

    if self._needJump then
        local myRank = G_UserData:getArenaData():getMyArenaData().rank
        if myRank <= 10 then
            self._areaScrollNode:jumpPercent(0)
        else
            self._areaScrollNode:jumpPercent(100)
        end
        self._areaScrollNode:playFirst()
        self._needJump = false
		
		self:_preloadBattleScene(myRank)
    end
	
	--如果数据过期请求刷新
	if G_UserData:getArenaData():isExpired() == true then
		G_UserData:getArenaData():c2sGetArenaInfo()
	end
    
    G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_DO_TUTORIAL,"jingjichang")

    local isDoTutorial = G_TutorialManager:isDoingStep()
    if isDoTutorial then
        local myRank = G_UserData:getArenaData():getMyArenaData().rank
        if myRank < 8000 then
            local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
            G_TutorialManager:oneKeyJumpTutorial()
            G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID["jingjichang2"] + 1)
            
            local scheduler = require("cocos.framework.scheduler")
            scheduler.performWithDelayGlobal(function()
                G_TutorialManager:removeTipLayer()
            end, 0.5)
        end
    end

    self:_initOpenAct()

    self:scheduleUpdateWithPriorityLua(handler(self, self._update), 0)
end

function ArenaView:_initOpenAct()
    local OpenActHelper = require("app.scene.view.openAct.OpenActHelper")
    if OpenActHelper.checkOpen() and OpenActHelper._check_open_ARENA_ACT() then
        if self._openRankEnterNode == nil then
            local OpenRankEnterNode = require("app.scene.view.openRank.OpenRankEnterNode")
            self._openRankEnterNode = OpenRankEnterNode.new(self._nodeOpenRank)
            self._openRankEnterNode:setGo2Type(OpenRankEnterNode.TYPE_ARENAACT)
            local FunctionLevel = require("app.config.function_level")
            local funcCfg = FunctionLevel.get(FunctionConst.FUNC_ARENA_ACT)
            self._openRankEnterNode:setString(Lang.get("lang_openRank_19", {name = funcCfg.name}))
            self._openRankEnterNode:setIcon(Path.getOpenRank("tiaozhuan_icon07"))
            self._openRankEnterNode:showNode(true)
        end
        self._nodeOpenRank:setVisible(true)
    else
        self._nodeOpenRank:setVisible(false)
        self._btnShop:setPositionY(527)
    end
end

function ArenaView:scrollToBottom()
    self._areaScrollNode:scrollToBottom()
end

function ArenaView:onExit()
    G_SignalManager:removeCache(self.__cname)
    self._battleData = nil
    self:unscheduleUpdate()
end

function ArenaView:_update(dt)
	self:_checkAimGuideShow()
end

function ArenaView:_checkAimGuideShow()
	local aimTip = self._panelDesign:getChildByName("AimTip")
	if aimTip then
		aimTip:setVisible(not G_TutorialManager:isDoingStep())
	end
end

-- 预加载battleScene的背景、特效
function ArenaView:_preloadBattleScene(myRank)
	if self._cacheNode then
		return
	end
	
	local spineList = ArenaHelper.getPreloadBattleSceneInfo(myRank)
	
	self._cacheNode = display.newNode()
	self:addChild(self._cacheNode)
	self._cacheNode:setVisible(false)
	
	local SpineNode = require("yoka.node.SpineNode")
	for i, v in ipairs(spineList) do
		local node = SpineNode.new()
		node:setAsset(v)
		self._cacheNode:addChild(node)
	end
end

function ArenaView:_onBtnShop()
    ArenaHelper.goToFunc(FunctionConst.FUNC_ARENA_SHOP)
end

function ArenaView:_onBtnTeam()
    ArenaHelper.goToFunc(FunctionConst.FUNC_TEAM)
end

function ArenaView:_onBtnReport()
    ArenaHelper.goToFunc(FunctionConst.FUNC_ARENA_REPORT)
end

function ArenaView:_onBtnRankReward()
    ArenaHelper.goToFunc(FunctionConst.FUNC_ARENA_RANK_REWARD)
end

function ArenaView:_onBtnRank()
    ArenaHelper.goToFunc(FunctionConst.FUNC_ARENA_RANK)
end

function ArenaView:_onClickHeroAvatar(playerInfo, isClickBtn)
    if self._panelTouch:isVisible() == true then
        return
    end
    isClickBtn = isClickBtn or false
    assert(playerInfo, "playerInfo is null")
    local myArenaData = G_UserData:getArenaData():getMyArenaData()
    local myRank = myArenaData.rank
    if myRank == playerInfo.rank then
        G_Prompt:showTip(Lang.get("arena_challeng_rank_no_self"))
        return
    end
    -- 20名内可挑战
    if playerInfo.rank <= 3 then
        if myRank > 20 then --玩家排名在20名以内才能挑战
            G_Prompt:showTip(Lang.get("arena_challeng_rank_no_enough", {rank = 20}))
            return
        end
    end
    -- PLAN FIX 19: Jumlahkan sisa tantangan harian + kuota subsidi Chase (persis UserDataHelper.lua:111-116)
    local ChaseConst = require("app.scene.view.chase.ChaseConst")
    local chaseMgr = G_UserData and G_UserData.getChase and G_UserData:getChase() or nil
    local chaseArenaCount = (chaseMgr and chaseMgr.getFuncCountById)
        and (tonumber(chaseMgr:getFuncCountById(ChaseConst.FUN_ID_ARENA)) or 0) or 0
    local totalArenaCount = (tonumber(myArenaData.arenaCount) or 0) + chaseArenaCount
    if totalArenaCount <= 0 then
        self:_onAddTimes()
        return
    end
    self._targetUserId = playerInfo.uid
    self._lastRank = playerInfo.rank
    local nums = isClickBtn and 5 or 1
    if nums == 1 and playerInfo.rank <= 1000 then
        G_UserData:getBase():c2sGetUserBaseInfo(
            self._targetUserId,
            nil,
            function(message, param, extParam)
				if not tolua.isnull(self) then
                	self:_fightPopup(playerInfo.rank, nums, self._targetUserId, message)
				end
            end
        )
    else
        local isSuccess = G_UserData:getArenaData():c2sChallengeArena(playerInfo.rank, nums)
		self._panelTouch:setVisible(isSuccess)
    end
end

function ArenaView:_fightPopup(rank, nums, uid, rankMsg)
    local unit = G_UserData:getArenaData():getChallengeUnitById(uid)
    if not unit then
        return
    end
    local fightInfo = {}
    fightInfo.id_key = "battle_report"
    fightInfo.parse_func = function(message, rwds)
    end
    local requestInfo = {}
    requestInfo.func = function(data, pop)
        pop:close()
		local isSuccess = G_UserData:getArenaData():c2sChallengeArena(rank, nums)
		self._panelTouch:setVisible(isSuccess)
    end
    local data = {}
    data.monsters = {}
	data.monster_skin_id = unit.avatar_skin_id
	if unit.baseTable then
		data.monster_avater_id = unit.baseTable.avatarBaseId
	end
	
	for i = 1, 6 do
		table.insert(data.monsters, {})
	end
	
    --change
    for i = 1, 6 do
		local pos = rankMsg.embattle[i]
		if pos and pos ~= 0 then
			local heroData = rankMsg.heros[i]
			if heroData then
				local id = heroData.hero_id
				local skinId = heroData.skin_id
				local starLv = heroData.star_level
				local rankLv = heroData.rank_lv
				local ascensionId = heroData.ascension_id
				data.monsters[pos] = {hero_id = id, skinId = skinId,star = starLv,rank = rankLv,asc = ascensionId}
			end
		end
    end

    data.monster_power = unit.power
    data.monster_name = unit.name
    data.officer_level = unit.officialLevel
    if rawget(unit, "is_robot") == true then
        data.monster_name = G_TextParameter:get(unit.name)
    end

    local popup =
        require("app.scene.view.crusadePve.PopupCrusadePveFormationView").new(data, fightInfo, requestInfo)
    popup:openWithAction2()
end

function ArenaView:_onEventGetBuyArenaCount(id, message)
    G_Prompt:showTip(Lang.get("arena_buy_times_succ"))
end

function ArenaView:_updateAreaUI()
    local playerList = G_UserData:getArenaData():getArenaChallengeList()
    self._areaScrollNode:updateHeroList(playerList, handler(self, self._onClickHeroAvatar))
    self._areaScrollNode:updateArenaUI()

    local myRank = G_UserData:getArenaData():getArenaRank()
end

function ArenaView:_onAddTimes(sender)
    ArenaHelper.AddArenaTimes(self._arenaFuncConst)
end

function ArenaView:_onEventRedPointUpdate(id, message)
    local RedPointHelper = require("app.data.RedPointHelper")
    local redValue1 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARENA, "peekRP")
    local redValue2 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARENA, "defRP")
    local redValue3 = G_UserData:getArenaData():hasRedRankReward()
    local redValue4 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARENA, "arenaShop")

    self._btnReport:showRedPoint(redValue1 or redValue2)
    self._btnRankReward:showRedPoint(redValue3)
    self._btnShop:showRedPoint(redValue4)
end

function ArenaView:_onEventGetReward()
    local _, takeDone = ArenaHelper.getArenaRankRewardList()
    self._btnRankReward:setVisible(not takeDone)
    self:_updateLayout()
end

function ArenaView:_updateLayout()
    if self._btnRankReward:isVisible() then
        self._nodeBtnOther:setPositionX(0)
    else
        self._nodeBtnOther:setPositionX(OTHER_OFFSET)
    end
end

function ArenaView:_onEventPopupWinAward(...)
    if self._popRankUpInfo and self._popRankUpInfo.oldData then
        local function onCloseCall(...)
            self._panelTouch:setVisible(false)
            self._popRankUpInfo = nil
            self._targetUserId = nil
        end

        self:_updateAreaUI()
        self._areaScrollNode:jumpToSelfNode()
        --抛出新手事件出新手事件
        local popupRankUpReward = PopupRankUpReward.new(self._popRankUpInfo, onCloseCall)
        popupRankUpReward:openWithAction()
    end
end

function ArenaView:_onEventGetDailyRewards(id, awards)
    if awards then
        local popupGetRewards = require("app.ui.popup.PopupGetRewards").new()
        popupGetRewards:showRewards(awards)
    end

    self:_updateAreaUI()
end

function ArenaView:_onGetArenaInfo(id, message)
    if self._popRankUpInfo and self._popRankUpInfo.oldData then
        G_SignalManager:dispatch(SignalConst.EVENT_ARENA_WIN_POPUP_AWARD)
    else
        G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_NOTIFY_NEXT)
        self:_updateAreaUI(true)
    end
end

function ArenaView:_enterFightView(message)
    local reportData, battleData = ArenaHelper.getFightData(message)
    local arenaAnimOpen =
        require("app.scene.view.arena.ArenaFightStartAnimation").new(
        battleData,
        function()
            self._areaScrollNode:setJumpDelay(10)
            G_SceneManager:showScene("fight", reportData, battleData)
            self._needRequest = true
            local firstBattle = rawget(message, "first_battle")
            local oldRank = battleData.oldRank
            if firstBattle == 1 then
                battleData.oldRank = 0
            end
            local oldAvatar = self._areaScrollNode:getAvatarNodeById(self._targetUserId)
            if battleData.newRank < oldRank then
                self._popRankUpInfo = {
                    oldRank = battleData.oldRank,
                    newRank = battleData.newRank,
                    oldData = oldAvatar:getArenaPlayer()
                }
            else
                self._panelTouch:setVisible(false)
            end
        end
    )
    arenaAnimOpen:open()
end

function ArenaView:_onEventGetChallengeArena(id, message)
	if G_AssistantManager.underMultiAssistant then
		return
	end
	G_UserData:getArenaData():setIsGuideBattle()
    local fightNum = message.num
    if fightNum == 1 then
        local reportId = message.arena_fight[1].battle_report
        G_SceneManager:registerGetReport(
            reportId,
            function()
				if not tolua.isnull(self) then
					self:_enterFightView(message)
				end
            end
        )
    else
		if not self._lastRank then
			return
		end
        local rewardList, fightResult = ArenaHelper.getBattleAwardList(message)
        -- dump(message)
        logWarn("ArenaView:_onEventGetChallengeArena " .. self._lastRank)
        local popupArenaSweep = PopupArenaSweep.new(rewardList, fightResult, self._lastRank)
        popupArenaSweep:openWithAction()
        self._panelTouch:setVisible(false)
    end
end

function ArenaView:_onEventFightFail(id)
    self._panelTouch:setVisible(false)
end

--新一天刷新数据
function ArenaView:_onEventCommonZeroNotice(event, hour)
	local TimeConst = require("app.const.TimeConst")
	if hour ~= TimeConst.RESET_TIME then
		return
	end

	if G_UserData:getArenaData():isExpired() == true then
		G_UserData:getArenaData():c2sGetArenaInfo()
	end
end

return ArenaView
