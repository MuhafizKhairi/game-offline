--- author:liushiyin
--- date: 2020-03-05 11:01:00
--- des: 手指
local TutorialCfgBehavior = import(".TutorialCfgBehavior")
local TutorialFinger = class("TutorialFinger", TutorialCfgBehavior)
local TutorialBehaviorHelper = require("app.scene.view.tutorial.TutorialBehaviorHelper")
local TutorialLocalPosition = require("app.scene.view.tutorial.TutorialLocalPosition")
local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")

local TOUCH_RECT = 100

--local TutorialFinger = {}
-- 查找引导手指配置 begin
TutorialFinger._finger_enter_zhaomu = {
    eventFunc = function(target)
        G_SceneManager:showScene("drawCard", 2)
        return true
    end
}

TutorialFinger._finger_call_zhaomu = {
    eventFunc = function(target)
        target:bindProtoMsg(MessageIDConst.ID_C2S_RecruitGoldOne, TutorialConfig.MAP_NAME_TO_ID["zhaomu"] + 1)
        G_SceneManager:getRunningScene():getSceneView():doGoldRecruit(1)
    end
}

TutorialFinger._finger_close_zhaomu = {
    eventFunc = function(target)
        G_SceneManager:backToMainInZhaomu()
        return true
    end
}

TutorialFinger._finger_enter_zhuxian = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_FIGHT_SCENE)
        return true
    end
}

TutorialFinger._finger_enter_team = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_TEAM_SLOT2)
        return true
    end
}

TutorialFinger._finger_enter_upgrade = {
    eventFunc = function(target)
        local HeroConst = require("app.const.HeroConst")
        local ids = G_UserData:getTeam():getHeroIdsInBattle()
        G_SceneManager:showScene("heroTrain", HeroConst.HERO_RANGE_TYPE_2, HeroConst.HERO_TRAIN_UPGRADE, ids[2])
        return true
    end
}

TutorialFinger._finger_click_upgrade = {
    eventFunc = function(target)
        local upgradeLayer = G_SceneManager:getRunningScene():getSubNodeByName("HeroTrainUpgradeLayer")
        target:bindProtoMsg(MessageIDConst.ID_C2S_HeroLevelUp, TutorialConfig.MAP_NAME_TO_ID["shengji"] + 1)
        upgradeLayer:doUpgradeFive()
    end
}

TutorialFinger._finger_backToMain = {
    eventFunc = function(target)
        local PopupNewFunction = ccui.Helper:seekNodeByName(G_SceneManager:getRunningScene(), "PopupNewFunction")
        if PopupNewFunction then
            PopupNewFunction:close()
        end
        G_SceneManager:backToMain()
        return true
    end
}

TutorialFinger._finger_backToMainHideAim = {
    eventFunc = function(target)
        local scene = G_SceneManager:backToMain()
        local menuLayer = scene:getSubNodeByName("MainMenuLayer")
        menuLayer:setAimHideFlag()
        return true
    end
}

TutorialFinger._finger_enterFight = {
    eventFunc = function(target)
        G_SceneManager:showScene("chapter")
        return true
    end
}

TutorialFinger._finger_clickBox = {
    eventFunc = function(target)
        local viewBranch = G_SceneManager:getRunningScene():getSubNodeByName("StageViewBranch")
        target:bindProtoMsg(MessageIDConst.ID_C2S_ReceiveStageBox, TutorialConfig.MAP_NAME_TO_ID["tupo"] + 1)
        local sender = ccui.Helper:seekNodeByName(viewBranch, "box_60001")
        viewBranch:getStageBoxNode():onBoxTouch(sender)
    end
}

TutorialFinger._finger_closeGetReward = {
    eventFunc = function(target)
        local getRewardPopup = G_SceneManager:getRunningScene():getSubNodeByName("PopupGetRewards")
        getRewardPopup:close()
    end
}

TutorialFinger._finger_enter_team1 = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_TEAM_SLOT1)
        return true
    end
}

TutorialFinger._finger_enter_break = {
    eventFunc = function(target)
        local HeroConst = require("app.const.HeroConst")
        local ids = G_UserData:getTeam():getHeroIdsInBattle()
        G_SceneManager:showScene("heroTrain", HeroConst.HERO_RANGE_TYPE_2, HeroConst.HERO_TRAIN_BREAK, ids[1])
        return true
    end
}

TutorialFinger._finger_click_break = {
    eventFunc = function(target)
        local upgradeLayer = G_SceneManager:getRunningScene():getSubNodeByName("HeroTrainBreakLayer")
        target:bindProtoMsg(MessageIDConst.ID_C2S_HeroRankUp, TutorialConfig.MAP_NAME_TO_ID["tupo2"] + 1)
        upgradeLayer:doHeroBreak()
    end
}

TutorialFinger._finger_popScene = {
    eventFunc = function(target)
        G_SceneManager:popScene()
        return true
    end
}

TutorialFinger._finger_clickBox2 = {
    eventFunc = function(target)
        local viewBranch = G_SceneManager:getRunningScene():getSubNodeByName("StageViewBranch")
        target:bindProtoMsg(MessageIDConst.ID_C2S_ReceiveStageBox, TutorialConfig.MAP_NAME_TO_ID["zhuangbei"] + 1)
        local sender = ccui.Helper:seekNodeByName(viewBranch, "box_60003")
        viewBranch:getStageBoxNode():onBoxTouch(sender)
    end
}

TutorialFinger._finger_clickTeamSlot1 = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_TEAM_SLOT1)
        return true
    end
}

TutorialFinger._finger_clickCloseNewFunc = {
    eventFunc = function(target)
        local popupNewFunction = G_SceneManager:getRunningScene():getSubNodeByName("PopupNewFunction")
        popupNewFunction:close()
        return
    end
}

TutorialFinger._finger_clickEquip1 = {
    eventFunc = function(target)
        local PopupChooseEquipHelper = require("app.ui.popup.PopupChooseEquipHelper")
        local popup =
            require("app.scene.view.equipChoose.PopupEquipChoose").new(
            1,
            1,
            callBack,
            PopupChooseEquipHelper.FROM_TYPE1
        )
        popup:openWithAction()
        return
    end
}

TutorialFinger._finger_clickSeleetEquip = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSubNodeByName("PopupEquipChoose")
        sceneView:onSelectedFirst()
    end
}

TutorialFinger._finger_clickChuanEquip = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSubNodeByName("PopupEquipChoose")
        target:bindProtoMsg(MessageIDConst.ID_C2S_AddFightEquipment, TutorialConfig.MAP_NAME_TO_ID["zhuangbei2"] + 1)
        sceneView:forceEquip()
        sceneView:close()
        return
    end
}

TutorialFinger._finger_clickGoEquipDetail = {
    eventFunc = function(target)
        local heros = G_UserData:getTeam():getHeroUnitDataInBattle()
        local equipmenData = heros[1]:getEquipmenDatas()[1]
        local EquipConst = require("app.const.EquipConst")
        G_SceneManager:showScene(
            "equipTrain",
            equipmenData:getId(),
            EquipConst.EQUIP_TRAIN_STRENGTHEN,
            EquipConst.EQUIP_RANGE_TYPE_2
        )
        return true
    end
}

TutorialFinger._finger_clickGoEquipStrength = {
    eventFunc = function(target)
        local heros = G_UserData:getTeam():getHeroUnitDataInBattle()
        local equipmenData = heros[1]:getEquipmenDatas()[1]
        G_SceneManager:showScene("equipTrain", equipmenData:getId())
        return true
    end
}

TutorialFinger._finger_clickStrengFive = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        target:bindProtoMsg(MessageIDConst.ID_C2S_UpgradeEquipment, TutorialConfig.MAP_NAME_TO_ID["zhuangbei3"] + 1)
        local equipStrengthLayer = G_SceneManager:getRunningScene():getSubNodeByName("EquipTrainStrengthenLayer")
        equipStrengthLayer:onStrengLevel(5)
    end
}

TutorialFinger._finger_clickGoArtifact = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_TRAVEL)
        return true
    end
}

TutorialFinger._finger_clickOneArtifact = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        sceneView:goFirstArtifact()
        return true
    end
}

TutorialFinger._finger_clickFirstJuling = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_ArtifactCall,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        G_UserData:getArtifactData():c2sArtifactCall(1)
    end
}

TutorialFinger._finger_closePopupLevel = {
    eventFunc = function(target)
        local popupLevelUp = G_SceneManager:getRunningScene():getSubNodeByName("PopupPlayerLevelUp")
        popupLevelUp:close()
    end
}

TutorialFinger._finger_enterArena = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_GetArenaInfo,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_ARENA)
        return true
    end
}

TutorialFinger._finger_enterBranchChoose = {
    eventFunc = function(target)
        local WorldExploreChapter = require("app.config.world_explore_chapter")
        local branchData = WorldExploreChapter.indexOf(1)
        G_SceneManager:showScene("stageBranchChoose", branchData)
        return true
    end
}

TutorialFinger._finger_enterBranch2001 = {
    eventFunc = function(target)
        G_SceneManager:showScene("stage", 20101)
        return true
    end
}

TutorialFinger._finger_click_empty = {
    eventFunc = function(target)
    end
}

TutorialFinger._finger_click_just_juling = {
    eventFunc = function(target)
        G_UserData:getArtifactData():c2sArtifactCall(1)
    end
}

TutorialFinger._finger_artifactAnswer = {
    eventFunc = function(target)
        local ArtifactConst = require("app.const.ArtifactConst")
        local popupEventBase =
            require("app.scene.view.artifactEvent.ArtifactEventView").new(
            ArtifactConst.EVENT_TYPE_ANSWER,
            function()
                G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_EXIT_ANSWER)
            end
        )
        popupEventBase:open()
    end
}

TutorialFinger._finger_closeArtifactAnswer = {
    eventFunc = function(target)
        local eventView = G_SceneManager:getRunningScene():getSubNodeByName("ArtifactEventView")
        eventView:close()
    end
}

TutorialFinger._finger_clickArtifactAnswer = {
    eventFunc = function(target)
        local eventView = G_SceneManager:getRunningScene():getSubNodeByName("ArtifactEventView")
        local answerNode = eventView:getTabView(1)
        local index = answerNode:getRightAnswer()
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_ArtifactEventOp,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        answerNode:onAnswerClick(index)
    end
}

TutorialFinger._finger_backStageBreak = {
    eventFunc = function()
        TutorialBehaviorHelper.gotoStage(20101)
        return true
    end
}

TutorialFinger._finger_backStageEquip = {
    eventFunc = function(target)
        local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
        target:log(" TutorialAction:_action_saveGuideId " .. target:getTutorialName())
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
        if G_SceneManager:getSceneStackSize() > 2 then
            G_SceneManager:popSceneByTimes(2)
        else
            G_SceneManager:backToMain()
            G_SceneManager:showSceneForce("stage", 20102)
        end
        return true
    end
}

TutorialFinger._finger_gotoFriendView = {
    eventFunc = function()
        G_SceneManager:showScene("heroFriend", 1)
        return true
    end
}

TutorialFinger._finger_activeFriend1 = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_HeroActiveDestiny,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        local heroFriendIcon = G_SceneManager:getRunningScene():getSceneView():getFriendIcon(1)
        heroFriendIcon:activeOneIcon(1)
    end
}

TutorialFinger._finger_activeFriend2 = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_HeroActiveDestiny,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        local heroFriendIcon = G_SceneManager:getRunningScene():getSceneView():getFriendIcon(2)
        heroFriendIcon:activeOneIcon(1)
    end
}

TutorialFinger._finger_fightArena = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_ChallengeArena,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        local cloudNode = G_SceneManager:getRunningScene():getSubNodeByName("ArenaCloudHeroNode1")
        cloudNode:goFight()
        return true
    end
}

TutorialFinger._finger_popupRankReward = {
    eventFunc = function()
        local ArenaHelper = require("app.scene.view.arena.ArenaHelper")
        ArenaHelper.goToFunc(FunctionConst.FUNC_ARENA_RANK_REWARD)
    end
}

TutorialFinger._finger_getArenaRankReward = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_GetArenaRankReward,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        local ARENA_FIRST_RANK_REWARD_ID = 14 -- 竞技场第一次排行奖励id
        G_UserData:getArenaData():c2sGetArenaRankReward(ARENA_FIRST_RANK_REWARD_ID)
    end
}

TutorialFinger._finger_closeArenaRankReward = {
    eventFunc = function()
        local popuoRank = G_SceneManager:getRunningScene():getSubNodeByName("PopupRankReward")
        popuoRank:close()
    end
}

TutorialFinger._finger_homeChangeFur = {
    eventFunc = function()
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        sceneView:getBuildPanel():buyClick(true)
        G_NativeAgent:eventCustom("AT_guide_041", "guide_041") --玩法--家园--点击床位摆放
    end
}

TutorialFinger._finger_homeChangeFur2 = {
    eventFunc = function()
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        sceneView:getBuildPanel():buyClick(false)
    end
}

TutorialFinger._finger_clickHeroBubble = {
    eventFunc = function(target)
        local HomeViewHelper = require("app.scene.view.home.HomeViewHelper")
        HomeViewHelper.homeGuidePlayBubbleTalk()
    end
}

TutorialFinger._finger_clickHomeFish = {
    eventFunc = function()
        local popup = require("app.scene.view.homeGame.PopupHomeDailyFish").new()
        popup:openWithAction()
    end
}

TutorialFinger._finger_gotoHome = {
    eventFunc = function(target)
        local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
        target:log(" TutorialAction:_action_saveGuideId " .. target:getTutorialName())
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_HOME)
        return true
    end
}

TutorialFinger._finger_enterHome = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_HOME)
        return true
    end
}

TutorialFinger._finger_clickMore = {
    eventFunc = function()
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_MORE)
    end
}

TutorialFinger._finger_gotoOffcial = {
    eventFunc = function()
        local popuoMore = G_SceneManager:getRunningScene():getSubNodeByName("PopupMoreLogic")
        popuoMore:close()
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_OFFICIAL)
    end
}

TutorialFinger._finger_gotoMagic = {
	eventFunc = function()
		local popuoMore = G_SceneManager:getRunningScene():getSubNodeByName("PopupMoreLogic")
		popuoMore:close()
		local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
		WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_MAGIC)
	end
}

TutorialFinger._finger_longPress = {
    eventFunc = function()
        local homeView = G_SceneManager:getRunningScene():getSceneView()
        homeView:setMaskFlag(false)
    end
}

TutorialFinger._finger_clickFish = {
    eventFunc = function()
        G_UserData:getHomeData():c2sHomeStageSet()
        G_UserData:getHomeData():c2sHomeSigninAwardGet(3)
        G_NativeAgent:eventCustom("AT_guide_042", "guide_042") --玩法--家园--首次点击锦鲤
    end
}

TutorialFinger._finger_gotoTower = {
    eventFunc = function()
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_PVE_TOWER)
        return true
    end
}

TutorialFinger._finger_enterTowerFight = {
    eventFunc = function()
        local tower_chapter = require("app.config.tower_chapter").indexOf(1) -- 第一个塔
        G_SceneManager:showScene("towerFight", tower_chapter.id)
        return true
    end
}

TutorialFinger._finger_fightPreview = {
    eventFunc = function()
        local towerFightView = G_SceneManager:getRunningScene():getSceneView()
        local cell = towerFightView:getFirstItemCell()
        cell:onChatAfter()
    end
}

TutorialFinger._finger_fightTower = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_ChallengeCollectGod,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        local towerFightView = G_SceneManager:getRunningScene():getSceneView()
        local data = towerFightView:getFirstItemData()
        G_UserData:getTowerNewData():c2sChallengeCollectGod(data.cfg.id)
    end
}

TutorialFinger._finger_gotoTerritory = {
    eventFunc = function()
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_PVE_TERRITORY)
        return true
    end
}

TutorialFinger._finger_gotoTerritoryFight = {
    eventFunc = function(target)
        local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
        target:log(" TutorialAction:_action_saveGuideId " .. target:getTutorialName())
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
        G_SceneManager:showScene("territoryPatrol", 1) -- 第一个领地
    end
}

TutorialFinger._finger_showFurDetail = {
    eventFunc = function(target)
        local HomeViewHelper = require("app.scene.view.home.HomeViewHelper")
        local config = HomeViewHelper.getNeedUnlockFurniture()
        local sender = G_SceneManager:getRunningScene():getSubNodeByName("+panelIcon")
        local popup = require("app.scene.view.home.PopupHomeFurDetail").new(config, sender)
        popup:openWithAction()
    end
}

TutorialFinger._finger_gotoDailyStage = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_DAILY_STAGE)
        return true
    end
}

TutorialFinger._finger_enterDailyStageDetail = {
    eventFunc = function(target)
        local DailyDungeonType = require("app.config.daily_dungeon_type")
        local DailyChallengeHelper = require("app.scene.view.dailyChallenge.DailyChallengeHelper")
        local dataList = {}
        for i = 1, DailyDungeonType.length() do
            local data = DailyDungeonType.indexOf(i)
            dataList[i] = data
        end
        local unitDataList = DailyChallengeHelper.getDailyChallengeCellDatas(dataList)
        local data = unitDataList[1]
        G_SceneManager:showScene("dailyChallengeDetail", data)
        return true
    end
}

TutorialFinger._finger_fightDailyStage = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_ExecuteDailyDungeon,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        local DailyDungeonType = require("app.config.daily_dungeon_type")
        local DailyChallengeHelper = require("app.scene.view.dailyChallenge.DailyChallengeHelper")
        local dataList = {}
        for i = 1, DailyDungeonType.length() do
            local data = DailyDungeonType.indexOf(i)
            dataList[i] = data
        end
        local unitDataList = DailyChallengeHelper.getDailyChallengeCellDatas(dataList)
        local dungeonId = unitDataList[1].id
        local challengeDatas = DailyChallengeHelper.getAllChallengeDatas(dungeonId)
        local stageId = challengeDatas[1].id

        local DailyDungeonConst = require("app.const.DailyDungeonConst")
        local opType = DailyDungeonConst.OP_TYPE_CHALLENGE
        local dailyChallengeDetailView = G_SceneManager:getRunningScene():getSceneView()
        dailyChallengeDetailView:enterFight(challengeDatas[1], opType)
		
		local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
		G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID["richang"] + 1)
    end
}

TutorialFinger._finger_enter_teamPos2 = {
    eventFunc = function(target)
        G_SceneManager:showScene("team", 2)
        return true
    end
}

TutorialFinger._finger_shangzhenwujiang = {
    eventFunc = function(target)
        local PopupChooseHeroHelper = require("app.ui.popup.PopupChooseHeroHelper")
        local popupChoose =
            require("app.scene.view.heroChoose.PopupHeroChoose").new(4, PopupChooseHeroHelper.FROM_TYPE1)
        popupChoose:open()
    end
}

TutorialFinger._finger_selectedFirstHero = {
    eventFunc = function(target)
        local heroChoose = G_SceneManager:getRunningScene():getSubNodeByName("PopupHeroChoose")
        local data = heroChoose:getFirstData()
        heroChoose:_onEventItemSelect(nil, data, true)
    end
}

TutorialFinger._finger_clickGoBattle = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_ChangeHeroFormation,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        local heroChoose = G_SceneManager:getRunningScene():getSubNodeByName("PopupHeroChoose")
        local data = heroChoose:getFirstData()
        G_UserData:getTeam():c2sChangeHeroFormation(4, data:getId(), false)
        heroChoose:close()
    end
}

TutorialFinger._finger_clickEmbattle = {
    eventFunc = function(target)
        G_SceneManager:showScene("teamEmbattle")
    end
}

TutorialFinger._finger_gotoArtifactSoul = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_ARTIFACT_SOUL)
        return true
    end
}

TutorialFinger._finger_unlockArtifact = {
    eventFunc = function(target)
        local firstCfg = require("app.config.artifact_soul").indexOf(1)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_ArtifactSoulUnlock,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        G_UserData:getArtifactSoul():c2sArtifactSoulUnlock(firstCfg.id)
    end
}

TutorialFinger._finger_trainTenArtifact = {
    eventFunc = function(target)
        local firstCfg = require("app.config.artifact_soul").indexOf(1)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_ArtifactSoulLevelUp,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        G_UserData:getArtifactSoul():c2sArtifactSoulLevelUp(firstCfg.id, 5)
    end
}

TutorialFinger._finger_enterHomeAndSave = {
    eventFunc = function(target)
        local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_HOME)
        return true
    end
}

TutorialFinger._finger_enterCrusade = {
    eventFunc = function()
        G_SceneManager:showScene("crusadePve")
        return true
    end
}

TutorialFinger._finger_crusadeFightFirst = {
    eventFunc = function(target)
        local data = G_UserData:getCrusade():getStageLayerDatas()
        local netDatas = data:getNetDatas()
        local stages = netDatas.stages
        local stageData = stages[1]
        G_SignalManager:dispatch(SignalConst.EVENT_CRUSADE_STAGE_CHANLLAGE_FORMATION, stageData, 1)
        local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
    end
}

TutorialFinger._finger_gotoMain = {
    eventFunc = function(target)
        G_SceneManager:backToMain()
        return true
    end
}

TutorialFinger._finger_enter_zhuxian2 = {
    eventFunc = function(target)
        local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
        local node = G_SceneManager:getRunningScene():getSubNodeByName("MainCraneNode1")
        local parant = node:getParent()
        if node then
            return node:clickForce()
        end
    end
}

TutorialFinger._finger_gotoMineCraft = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_MINE_CRAFT)
        return true
    end
}

TutorialFinger._finger_gotoPackage = {
    eventFunc = function()
        local PackageViewConst = require("app.const.PackageViewConst")
        local PackageHelper = require("app.scene.view.package.PackageHelper")
        local index = PackageHelper.getIndexByTabType(PackageViewConst.TAB_HERO)
        logWarn(" WayFuncConvert._FUNC_KEEPSAKE_BAG " .. index)
        G_SceneManager:showScene("package", index)
        return true
    end
}

TutorialFinger._finger_gotoXiulian = {
    eventFunc = function()
        local HeroConst = require("app.const.HeroConst")
        local heroUnit = G_UserData:getHero():getUnitDataWithBaseId(2402) -- 燕师姐
        G_SceneManager:showScene("heroTrain", HeroConst.HERO_RANGE_TYPE_1, HeroConst.HERO_TRAIN_STAR, heroUnit:getId())
        return true
    end
}

TutorialFinger._finger_clickXiulian = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_HeroSkillLevelUp,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        G_UserData:getAttr():recordPower()
        local heroUnit = G_UserData:getHero():getUnitDataWithBaseId(2402) -- 燕师姐
        G_UserData:getHero():c2sHeroSkillLevelUp(heroUnit:getId(), 1)
    end
}

TutorialFinger._finger_gotoFairyArray = {
    eventFunc = function()
        G_SceneManager:showScene("fairyArray")
        return true
    end
}

TutorialFinger._finger_clickFairySee = {
    eventFunc = function(target)
        local nodeRoot = G_SceneManager:getRunningScene():getSubNodeByName("PopupFairyArrayAward")
        local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
        nodeRoot:close()
    end
}

TutorialFinger._finger_clickElite = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        sceneView:switchIndex(2)
    end
}

TutorialFinger._finger_enterEliteChoose = {
    eventFunc = function(target)
        local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
        local branchData = ChapterDataHelper.getFirstEliteChapter()
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        sceneView:_checkChapterEnter(branchData)
        return true
    end
}

TutorialFinger._finger_enterEliteStage = {
    eventFunc = function(target)
        local StoryChapter = require("app.config.story_chapter")
        local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
        local branchData = ChapterDataHelper.getFirstEliteChapter()
        local advStage = string.split(branchData.adv_stage, "|")
        local data = StoryChapter.get(tonumber(advStage[1]))
        G_SceneManager:showScene("eliteStage", data.id)
        return true
    end
}

TutorialFinger._finger_enterEliteStageFight = {
    eventFunc = function(target)
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
        local stageNode = G_SceneManager:getRunningScene():getSubNodeByName("stageNode_301101")
        stageNode:_dealPanelTouch(stageNode)
    end
}

TutorialFinger._finger_start_peach = {
    eventFunc = function(target)
		local scenePeach = G_SceneManager:getRunningScene():getSceneView()
		scenePeach:_onClickStart()
		G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
    end
}

TutorialFinger._finger_openSpellFragment = {
    eventFunc = function(target)
		local sceneSpell = G_SceneManager:getRunningScene():getSceneView()
		local heroView = sceneSpell:_getModuleView(1)
		heroView:openFragmentTutorial()
    end
}

TutorialFinger._finger_openTeamKeepSake = {
	eventFunc = function(target)
		local teamHeroNode = G_SceneManager:getRunningScene():getSubNodeByName("TeamHeroNode")
		teamHeroNode._btnNode:_onPanelKeepSakeClick()
	end
}

TutorialFinger._finger_openKeepSake1 = {
	eventFunc = function(target)
		local heroKeepSakeLayer = G_SceneManager:getRunningScene():getSubNodeByName("HeroKeepSakeLayer")
		heroKeepSakeLayer._slotSake1:_onPanelTouchClick()
	end
}

TutorialFinger._finger_openKeepSake2 = {
	eventFunc = function(target)
		local heroKeepSakeLayer = G_SceneManager:getRunningScene():getSubNodeByName("HeroKeepSakeLayer")
		heroKeepSakeLayer._slotSake2:_onPanelTouchClick()
	end
}

TutorialFinger._finger_clickKeepSakeCell1 = {
	eventFunc = function(target)
		local selectKeepSakeList = G_SceneManager:getRunningScene():getSubNodeByName("SelectKeepSakeList")
		selectKeepSakeList:_onItemTouch(0, 1)
	end
}

TutorialFinger._finger_keepSakeEquip = {
	eventFunc = function(target)
		local keepSakeTipEquip = G_SceneManager:getRunningScene():getSubNodeByName("KeepSakeTipEquip")
		keepSakeTipEquip:_onBtnReplaceClicked()
	end
}

TutorialFinger._finger_keepSakeStrength = {
	eventFunc = function(target)
		local keepSakeTipEquip = G_SceneManager:getRunningScene():getSubNodeByName("KeepSakeTipEquip")
		keepSakeTipEquip:_onBtnStrengthClicked()
	end
}

TutorialFinger._finger_keepSakeUpOne = {
	eventFunc = function(target)
		local keepSakeTipEquip = G_SceneManager:getRunningScene():getSubNodeByName("KeepSakeTipUpgrade")
		keepSakeTipEquip:_onUpOneClick()
	end
}


TutorialFinger._finger_selectedFirstHeroFragment = {
	eventFunc = function(target)
		local heroChoose = G_SceneManager:getRunningScene():getSubNodeByName("PopupHeroFragmentChoose")
		heroChoose:_onItemTouch(0, 1, ccui.TouchEventType.began, 1)--SpellsConst.TOUCH_ALL
		--heroChoose:_onItemTouch(0, 1, ccui.TouchEventType.ended, 1)
	end
}

TutorialFinger._finger_oneKeyHeroFragment = {
	eventFunc = function(target)
		local heroChoose = G_SceneManager:getRunningScene():getSubNodeByName("PopupHeroFragmentChoose")
		heroChoose:_onBtnOneKeyClicked()
	end
}

TutorialFinger._finger_okHeroFragment = {
	eventFunc = function(target)
		local heroChoose = G_SceneManager:getRunningScene():getSubNodeByName("PopupHeroFragmentChoose")
		heroChoose:_onBtnOkClicked()
	end
}

TutorialFinger._finger_spellUpgrade = {
	eventFunc = function(target)
		local sceneSpell = G_SceneManager:getRunningScene():getSceneView()
		local heroView = sceneSpell:_getModuleView(1)
		heroView:_onBtnUpgradeClicked()
		G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
	end
}

TutorialFinger._finger_enter_spell_equip = {
	eventFunc = function(target)
		local HeroConst = require("app.const.HeroConst")
		local allHeros = G_UserData:getTeam():getHeroUnitDataInBattle()
		
		local AvatarDataHelper = require("app.utils.data.AvatarDataHelper")
		local realBaseId = AvatarDataHelper.getShowHeroBaseIdByCheck(allHeros[1])
		local pop =
		require("app.scene.view.spells.PopupSpellsChoose").new(
			allHeros[1],
			function(selectdId)
				if selectdId > 0 then
					G_UserData:getSpells():c2sMagicEquip(1, selectdId, allHeros[1]:getBase_id())
				end
			end
		)
		pop:open()
	end
}

TutorialFinger._finger_spell_equip_choose = {
	eventFunc = function(target)
		local heroChoose = G_SceneManager:getRunningScene():getSubNodeByName("PopupSpellsChoose")
		heroChoose:_onItemTouch(0, 1)
	end
}

TutorialFinger._finger_spell_equip_choose_ok = {
	eventFunc = function(target)
		local heroChoose = G_SceneManager:getRunningScene():getSubNodeByName("PopupSpellsChoose")
		heroChoose:_onBtnOkClicked()
	end
}

TutorialFinger._finger_show_draw_tip = {
	eventFunc = function(target)
		local drawCardView = G_SceneManager:getRunningScene():getSubNodeByName("DrawCardView")
		drawCardView:_onConvertTipsClick()
	end
}

TutorialFinger._finger_show_fast_crasade = {
	eventFunc = function(target)
		local drawCardView = G_SceneManager:getRunningScene():getSubNodeByName("crusadePve")
		drawCardView._btnCheck:setSelected(true)
		drawCardView:_onCheckClick()
	end
}

TutorialFinger._finger_labyrinth_move = {
	eventFunc = function(target)
		local labyrinthView = G_SceneManager:getRunningScene():getSceneView()
        labyrinthView:tutorialMoveRight()
	end
}

TutorialFinger._finger_labyrinth_click_east = {
	eventFunc = function(target)
        local labyrinthView = G_SceneManager:getRunningScene():getSceneView()
        labyrinthView:tutorialEastClick()
	end
}

TutorialFinger._finger_labyrinth_click_map = {
	eventFunc = function(target)
        local labyrinthView = G_SceneManager:getRunningScene():getSceneView()
        labyrinthView:tutorialOpenMap()
	end
}

TutorialFinger._finger_labyrinth_click_portal = {
	eventFunc = function(target)
        local LabyrinthConst = require("app.const.LabyrinthConst")
        G_SignalManager:dispatch(SignalConst.EVENT_LABYRINTH_TOUCH_MAP_PORTAL, LabyrinthConst.TUTORIAL_PORTAL_Y, LabyrinthConst.TUTORIAL_PORTAL_X, LabyrinthConst.CASE_TYPE_7)
	end
}

TutorialFinger._finger_labyrinth_close_map = {
	eventFunc = function(target)
        local labyrinthView = G_SceneManager:getRunningScene():getSceneView()
        labyrinthView:tutorialCloseMap()
	end
}

TutorialFinger._finger_labyrinth_open_tip = {
	eventFunc = function(target)
        local PopupLabyrinthTiredTip = require("app.scene.view.labyrinth.PopupLabyrinthTiredTip")
        local popup = PopupLabyrinthTiredTip.new()
        popup:setCloseWithAction(false)
        popup:open()
	end
}


TutorialFinger._finger_gvg_null = {
    eventFunc = function(target)
    end
}

TutorialFinger._finger_gvg_show_guide_shadow = {
	eventFunc = function(target)
        local gvgView = G_SceneManager:getRunningScene():getSceneView()
        gvgView:showGuideShadow1()
	end
}

TutorialFinger._finger_gvg_hide_guide_shadow = {
	eventFunc = function(target)
        local gvgView = G_SceneManager:getRunningScene():getSceneView()
        gvgView:hideGuideShadow()
	end
}

TutorialFinger._finger_gvg_zoom_out = {
	eventFunc = function(target)
        local gvgView = G_SceneManager:getRunningScene():getSceneView()
        gvgView:doSmall()
	end
}

TutorialFinger._finger_gvg_zoom_out3 = {
	eventFunc = function(target)
        local gvgView = G_SceneManager:getRunningScene():getSceneView()
        gvgView:guideDoSmall()
	end
}

TutorialFinger._finger_gvg_click_center_city = {
    eventFunc = function(target)
        local gvgView = G_SceneManager:getRunningScene():getSceneView()
        gvgView:hideGuideShadow()
        gvgView:go2MyPos()
    end
}

TutorialFinger._finger_gvg_click_task_open = {
    eventFunc = function(target)
        local gvgView = G_SceneManager:getRunningScene():getSceneView()
        gvgView:openTask()
        gvgView:showGuideShadow3()
    end
}

TutorialFinger._finger_gvg_click_task = {
    eventFunc = function(target)
        local gvgView = G_SceneManager:getRunningScene():getSceneView()
        gvgView:hideGuideShadow()
        G_SignalManager:dispatch(SignalConst.EVENT_GVG_GOTO_CITY, {isCity = true})
    end
}

TutorialFinger._finger_gvg_click_city = {
    eventFunc = function(target)
        local gvgCityView = G_SceneManager:getRunningScene():getSceneView()
        gvgCityView:guideShowTip()
    end
}

TutorialFinger._finger_gvg_click_city_goto = {
    eventFunc = function(target)
        local gvgCityView = G_SceneManager:getRunningScene():getSceneView()
        gvgCityView:guideGo2City()
    end
}

TutorialFinger._finger_gvg_click_finish_city_task = {
    eventFunc = function(target)
        local TaskConst = require("app.const.TaskConst")
        G_UserData:getTask():c2sGetTaskReward(101, TaskConst.TYPE_GVG)
    end
}

--前往资源
TutorialFinger._finger_gvg_click_task_city_res = {
    eventFunc = function(target)
        local gvgCityView = G_SceneManager:getRunningScene():getSceneView()
        gvgCityView:guideGo2CityRes()
    end
}

--资源弹窗点空白
TutorialFinger._finger_gvg_click_city_res_null = {
    eventFunc = function(target)
        local gvgCityView = G_SceneManager:getRunningScene():getSceneView()
        gvgCityView:hidePopupResShadow()
    end
}

TutorialFinger._finger_gvg_click_city_res = {
    eventFunc = function(target)
        local gvgCityView = G_SceneManager:getRunningScene():getSceneView()
        gvgCityView:guideOpenResTip()
    end
}

TutorialFinger._finger_gvg_go_matrix = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_FAIRY_ARRAY)
    end
}

TutorialFinger._finger_gvg_matrix_click_2 = {
    eventFunc = function(target)
        local fairyArrayView = G_SceneManager:getRunningScene():getSceneView()
        fairyArrayView:_onClickIconEnter(2)
    end
}

TutorialFinger._finger_gvg_matrix_click_up = {
    eventFunc = function(target)
        local fairyArrayView = G_SceneManager:getRunningScene():getSceneView()
        fairyArrayView:_onClickUp()
    end
}

TutorialFinger._finger_gvg_task_click_tab3 = {
    eventFunc = function(target)
        local popupGVGTask = G_SceneManager:getPopupByName("PopupGVGTask")
        popupGVGTask:clickTab3()
    end
}

TutorialFinger._finger_gvg_city_tip_click_gift = {
    eventFunc = function(target)
        local gvgCityView = G_SceneManager:getRunningScene():getSceneView()
        gvgCityView:clickCityTipGift()
    end
}

TutorialFinger._finger_crossmine_null = {
    eventFunc = function(target)
    end
}

TutorialFinger._finger_crossmine_click_one_city = {
    eventFunc = function(target)
        local crossMineView = G_SceneManager:getRunningScene():getSceneView()
        crossMineView:clickGuideOneCity()
    end
}

TutorialFinger._finger_crossmine_click_go_city1 = {
    eventFunc = function(target)
        local crossMineView = G_SceneManager:getRunningScene():getSceneView()
        crossMineView:clickGuideGoCity1()
    end
}

TutorialFinger._finger_crossmine_click_go_city2 = {
    eventFunc = function(target)
        local crossMineView = G_SceneManager:getRunningScene():getSceneView()
        crossMineView:clickGuideGoCity2()
    end
}

TutorialFinger._finger_crossmine_click_show_junji = {
    eventFunc = function(target)
        local crossMineView = G_SceneManager:getRunningScene():getSceneView()
        crossMineView:showGuideJunji()
    end
}

TutorialFinger._finger_crossmine_click_close_junji = {
    eventFunc = function(target)
        local crossMineView = G_SceneManager:getRunningScene():getSceneView()
        crossMineView:closeGuideJunji()
    end
}

TutorialFinger._finger_crossmine_click_show_minimap = {
    eventFunc = function(target)
        local crossMineView = G_SceneManager:getRunningScene():getSceneView()
        crossMineView:showGuideMiniMap()
    end
}

TutorialFinger._finger_crossmine_click_hide_minimap = {
    eventFunc = function(target)
        local crossMineView = G_SceneManager:getRunningScene():getSceneView()
        crossMineView:hideGuideMiniMap()
    end
}

TutorialFinger._finger_crossmine_click_born_next_city = {
    eventFunc = function(target)
        local crossMineView = G_SceneManager:getRunningScene():getSceneView()
        crossMineView:clickGuideGoCity3()
    end
}

TutorialFinger._finger_crossmine_click_help = {
    eventFunc = function(target)
        local crossMineView = G_SceneManager:getRunningScene():getSceneView()
        crossMineView:clickGuideHelp()
    end
}

TutorialFinger._finger_immortal_switch_room = {
    eventFunc = function(target)
        local immortalView = G_SceneManager:getRunningScene():getSceneView()
        immortalView:switchRoom()
    end
}

TutorialFinger._finger_gotoGoryo = {
	eventFunc = function()
		G_SceneManager:showScene("main/mainSelect")
	end
}

TutorialFinger._finger_gotoImmortalArtifact = {
	eventFunc = function()
        --发送获得引导激活仙器的碎片
        -- G_UserData:getImmortalArtifact():c2sImmortalArtifactGuide()
        local ImmortalArtifactHelper = require("app.scene.view.immortalArtifact.ImmortalArtifactHelper")
        local guideId = ImmortalArtifactHelper.getGuideImmortalArtifactId()
		G_SceneManager:showScene("immortalArtifact/main", guideId)
	end
}

--解锁仙器
TutorialFinger._finger_unlockImmortalArtifact = {
    eventFunc = function()
        local ImmortalArtifactHelper = require("app.scene.view.immortalArtifact.ImmortalArtifactHelper")
        local guideId = ImmortalArtifactHelper.getGuideImmortalArtifactId()
		G_UserData:getAttr():recordPower()
        G_UserData:getImmortalArtifact():c2sImmortalArtifactUnlock(guideId)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:hideGuidePanel()
	end
}

--仙器装配
TutorialFinger._finger_gotoEquip = {
    eventFunc = function()
        local ImmortalArtifactHelper = require("app.scene.view.immortalArtifact.ImmortalArtifactHelper")
        local guideId = ImmortalArtifactHelper.getGuideImmortalArtifactId()
        local PopupImmortalArtifactEquip = require("app.scene.view.immortalArtifact.PopupImmortalArtifactEquip").new(guideId)
        PopupImmortalArtifactEquip:openWithAction2()
	end
}

--选中仙技
TutorialFinger._finger_selectImmortalArtifactSkill = {
    eventFunc = function()
        local ImmortalArtifactHelper = require("app.scene.view.immortalArtifact.ImmortalArtifactHelper")
        local guideId = ImmortalArtifactHelper.getGuideImmortalArtifactId()
        local popup = G_SceneManager:getRunningScene():getPopupByName("PopupImmortalArtifactEquip")
        popup:setSelectedId(guideId)
	end
}

--装配仙技
TutorialFinger._finger_equipImmortalArtifactSkill = {
    eventFunc = function()
        local popup = G_SceneManager:getRunningScene():getPopupByName("PopupImmortalArtifactEquip")
        popup:handleClickExchange(1)
	end
}

--仙藏引导结束
TutorialFinger._finger_immortalArtifactGuideEnd = {
    eventFunc = function()
        
	end
}

-- 文魂（战魂）玩法
TutorialFinger._finger_SoulcardVoyage_show_eventlist_shadow = {
	eventFunc = function(target)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:showEventListShadow(true)
	end
}

TutorialFinger._finger_SoulcardVoyage_hide_eventlist_shadow = {
	eventFunc = function(target)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:showEventListShadow(false)
	end
}

TutorialFinger._finger_SoulcardVoyage_click_event = {
	eventFunc = function(target)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:clickEvent()
	end
}

TutorialFinger._finger_SoulcardVoyage_show_event_condition_shadow = {
	eventFunc = function(target)
        local popup = G_SceneManager:getRunningScene():getPopupByName("PopupSoulcardVoyageEventInfo2")
        popup:showGuideVitShadow(false)
        popup:showGuideConditionShadow(true)
	end
}

TutorialFinger._finger_SoulcardVoyage_hide_event_condition_shadow = {
	eventFunc = function(target)
        local popup = G_SceneManager:getRunningScene():getPopupByName("PopupSoulcardVoyageEventInfo2")
        popup:showGuideConditionShadow(false)
	end
}

TutorialFinger._finger_SoulcardVoyage_event_click_btnOneKey = {
	eventFunc = function(target)
        local popup = G_SceneManager:getRunningScene():getPopupByName("PopupSoulcardVoyageEventInfo2")
        popup:_onBtnOneKey()
	end
}

TutorialFinger._finger_SoulcardVoyage_event_click_btnOK = {
	eventFunc = function(target)
        local popup = G_SceneManager:getRunningScene():getPopupByName("PopupSoulcardVoyageEventInfo2")
        popup:_onBtnOK()
        popup:close()
	end
}

TutorialFinger._finger_SoulcardVoyage_click_wharf = {
	eventFunc = function(target)
        G_SceneManager:showScene("soulcardVoyage/wharf", {})
	end
}

TutorialFinger._finger_SoulcardVoyage_show_click_ship_slot = {
	eventFunc = function(target)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:openSelectShip()
	end
}

TutorialFinger._finger_SoulcardVoyage_show_protect_Shadow = {
	eventFunc = function(target)
        local popup = G_SceneManager:getRunningScene():getPopupByName("PopupSoulcardVoyageSelectShip")
        popup:showGuideShadow(true)
	end
}

TutorialFinger._finger_SoulcardVoyage_hide_protect_Shadow = {
	eventFunc = function(target)
        local popup = G_SceneManager:getRunningScene():getPopupByName("PopupSoulcardVoyageSelectShip")
        popup:showGuideShadow(false)
	end
}

TutorialFinger._finger_SoulcardVoyage_show_close_ship_select = {
	eventFunc = function(target)
        local popup = G_SceneManager:getRunningScene():getPopupByName("PopupSoulcardVoyageSelectShip")
        popup:close()
	end
}

TutorialFinger._finger_SoulcardVoyage_show_click_other_ship = {
	eventFunc = function(target)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:_onOtherClick()
	end
}

-- 拍卖
TutorialFinger._finger_auction_click_myauction = {
    eventFunc = function(target)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:clickMyAuction()
    end
}

TutorialFinger._finger_auction_click_offline_set = {
    eventFunc = function(target)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:clickOfflineSet()
    end
}

TutorialFinger._finger_home_snow_man_cloud = {
    eventFunc = function(target)
        local homeView = G_SceneManager:getRunningScene():getSceneView()
        homeView:hideSnowManCloud(function()
            --G_TutorialManager:getTipLayer():clearTip(true)
            G_SignalManager:dispatch("homeClickScreen")
        end)
    end
}

-- 荒神洞府
TutorialFinger._finger_pet_click_glyph = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_PET_RECYCLE_GLYPH)
    end
}

-- 荒神洞府
TutorialFinger._finger_pet_glyph_click_shadow = {
    eventFunc = function(target)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:hideGuideShadow()
    end
}

-- 荒神洞府
TutorialFinger._finger_clickPetDomain = {
    eventFunc = function(target)
        local domainIds = G_UserData:getPetRecycle():getPetDomainIds()
        require("app.scene.view.petGlyph.PopupPetDomainLevelUp").new(domainIds[1]):openWithAction()
    end
}

-- 荒神洞府
TutorialFinger._finger_pet_domain_click_shadow = {
    eventFunc = function(target)
         local popup = G_SceneManager:getPopupByName("PopupPetDomainLevelUp")
        if popup then
            popup:hideGuideShadow()
        end
    end
}

-- 荒神洞府
TutorialFinger._finger_pet_domain_click_close = {
    eventFunc = function(target)
        local popup = G_SceneManager:getPopupByName("PopupPetDomainLevelUp")
        if popup then
            popup:close()
        end
    end
}

TutorialFinger._finger_td_clickMode1 = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_TOWERDEFENSE_MODE_1)
    end
}

-- 点击塔防神将养成
TutorialFinger._finger_td_clickHero = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_TOWERDEFENSE_HERO)
    end
}

-- 点击塔防神将共鸣1
TutorialFinger._finger_td_clickResonace1 = {
    eventFunc = function(target)
        local resonanceSits = G_UserData:getTowerDefenseData():getResonanceSits()
        local heroId = resonanceSits[1]
        local heroUnit = G_UserData:getTowerDefenseData():getHeroUnitData(heroId)
        G_SceneManager:showScene("td/hero/train",heroUnit)
    end
}

-- 点击塔防神将养成升级页签
TutorialFinger._finger_td_clickTrainTab2 = {
    eventFunc = function(target)
        G_SignalManager:dispatch(SignalConst.EVENT_TOWER_DEFENSE_TRAIN_TAB_CLICK,2)
    end
}

-- 点击塔防神将升级按钮
TutorialFinger._finger_td_clickTrainLevelUp = {
    eventFunc = function(target)
        local resonanceSits = G_UserData:getTowerDefenseData():getResonanceSits()
        local heroId = resonanceSits[1]
        local heroUnit = G_UserData:getTowerDefenseData():getHeroUnitData(heroId)
        local targetLevel = heroUnit:getLevel() + 1
        G_UserData:getTowerDefenseData():c2sTowerDefenseHeroLevelUp(heroUnit,targetLevel)
    end
}

TutorialFinger._finger_td_clickChallenge = {
    eventFunc = function(target)
        local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
        local chapterId = TowerDefenseHelper.getCurrentChapterId()
        local dataList = TowerDefenseHelper.getChapterStageList(chapterId)
        G_SceneManager:showScene("td/embattle",dataList[1])
    end
}
TutorialFinger._finger_td_clickEmbattleHero = {
    eventFunc = function(target)
        local heroList = G_UserData:getTowerDefenseData():getHeroList()
        local TowerDefenseConst = require("app.scene.view.td.TowerDefenseConst")
        local formations = G_UserData:getTowerDefenseData():getTeamDataByModuleType(TowerDefenseConst.TYPE_NORMAL)
        formations[1] = heroList[1]:getConfig().id
        G_UserData:getTowerDefenseData():c2sTowerDefenseSetTeam(TowerDefenseConst.TYPE_NORMAL,formations)
    end
}
TutorialFinger._finger_td_clickStartBattle = {
    eventFunc = function(target)
        local TowerDefenseConst = require("app.scene.view.td.TowerDefenseConst")
        local view = G_SceneManager:getRunningScene():getSceneView()
        G_UserData:getTowerDefenseData():c2sTowerDefenseStartBattle(TowerDefenseConst.TYPE_NORMAL,view._stageData.id)
    end
}
-- 塔防，关卡1-2，星数条件弹窗
TutorialFinger._finger_td_clickPanelStar = {
	eventFunc = function(target)
        -- 点击1-2关卡的星星条件
        G_SignalManager:dispatch(SignalConst.EVENT_TOWER_DEFENSE_STAGE_CELL_CLICK_STAR,1,1002)
	end	
}
TutorialFinger._finger_td_clickClosePanelStar = {
    eventFunc = function(target)
        local popup = G_SceneManager:getPopupByName("PopupTowerDefenseStageCondition")
        if popup then
            popup:close()
        end
	end	
}
-- 塔防，上阵神将2
TutorialFinger._finger_td_clickEmbattleHero2 = {
    eventFunc = function(target)
        local TowerDefenseConst = require("app.scene.view.td.TowerDefenseConst")
        -- 查找1001关卡掉落的神将id
        local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
        local heroId = TowerDefenseHelper.getDungeonDropHeroId(1001)
        -- 获取当前上阵神将数据，并将掉落的神将设置到2号位
        local formations = G_UserData:getTowerDefenseData():getTeamDataByModuleType(TowerDefenseConst.TYPE_NORMAL)
        local newFormation = {}
        for pos, id in pairs(formations) do
            newFormation[pos] = id
        end
        if heroId ~= 0 then
            newFormation[2] = heroId
        end
        G_UserData:getTowerDefenseData():c2sTowerDefenseSetTeam(TowerDefenseConst.TYPE_NORMAL,newFormation)
    end
}
-- 塔防，上阵神将3
TutorialFinger._finger_td_clickEmbattleHero3 = {
    eventFunc = function(target)
        local TowerDefenseConst = require("app.scene.view.td.TowerDefenseConst")
        -- 查找1002关卡掉落的神将id
        local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
        local heroId = TowerDefenseHelper.getDungeonDropHeroId(1002)
        -- 获取当前上阵神将数据，并将掉落的神将设置到2号位
        local formations = G_UserData:getTowerDefenseData():getTeamDataByModuleType(TowerDefenseConst.TYPE_NORMAL)
        local newFormation = {}
        for pos, id in pairs(formations) do
            newFormation[pos] = id
        end
        if heroId ~= 0 then
            newFormation[3] = heroId
        end
        G_UserData:getTowerDefenseData():c2sTowerDefenseSetTeam(TowerDefenseConst.TYPE_NORMAL,newFormation)
    end
}
-- 塔防，上阵领主
TutorialFinger._finger_td_clickEmbattleHeroLeader = {
    eventFunc = function(target)
        local TowerDefenseConst = require("app.scene.view.td.TowerDefenseConst")
        local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")

        local curScene = G_SceneManager:getRunningScene():getSceneView()

        -- 获取当前上阵神将数据，并将掉落的神将设置到2号位
        local formations = G_UserData:getTowerDefenseData():getTeamDataByModuleType(TowerDefenseConst.TYPE_NORMAL)
        
        local heroList = curScene:getHeroList()
        local heroId = heroList[1]:getId()
        if not TowerDefenseHelper.isHeroHasLeaderSkill(heroId) then
            -- 为何第一个神将，不是领主？？？？
            G_UserData:getTowerDefenseData():c2sTowerDefenseSetTeam(TowerDefenseConst.TYPE_NORMAL,formations)
            return 
        end
        
        local validPos = TowerDefenseHelper.getFirstValidEmbattlePos(formations)
        if validPos == 0 then
            -- 为何没有空闲的上阵位？？？
            G_UserData:getTowerDefenseData():c2sTowerDefenseSetTeam(TowerDefenseConst.TYPE_NORMAL,formations)
            return
        end
        local leaderPos = TowerDefenseConst.LEADER_POS_1
        if validPos > TowerDefenseConst.LEADER_POS_2 then
            leaderPos = TowerDefenseConst.LEADER_POS_2
        end

        local leaderHeroId = formations[leaderPos]
        local temp = clone(formations)
        temp[validPos] = leaderHeroId
        temp[leaderPos] = heroId
        
        G_UserData:getTowerDefenseData():c2sTowerDefenseSetTeam(TowerDefenseConst.TYPE_NORMAL,temp)
    end
}

-- 塔防，挑战关卡1-2
TutorialFinger._finger_td_clickTowerDefenseStage2 = {
    eventFunc = function(target)
        local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
        local chapterId = TowerDefenseHelper.getCurrentChapterId()
        local dataList = TowerDefenseHelper.getChapterStageList(chapterId)
        G_SceneManager:showScene("td/embattle",dataList[2])
    end
}

-- 塔防，挑战关卡1-3
TutorialFinger._finger_td_clickTowerDefenseStage3 = {
    eventFunc = function(target)
        local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
        local chapterId = TowerDefenseHelper.getCurrentChapterId()
        local dataList = TowerDefenseHelper.getChapterStageList(chapterId)
        G_SceneManager:showScene("td/embattle",dataList[3])
    end
}

-- 塔防，挑战关卡1-4
TutorialFinger._finger_td_clickTowerDefenseStage4 = {
    eventFunc = function(target)
        local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
        local chapterId = TowerDefenseHelper.getCurrentChapterId()
        local dataList = TowerDefenseHelper.getChapterStageList(chapterId)
        G_SceneManager:showScene("td/embattle",dataList[4])
    end
}

-- 塔防，布阵，点击领主icon
TutorialFinger._finger_td_clickEmbattleCell1 = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        local firstCell = sceneView:getFirstCell()
        firstCell:onClickLeaderIcon()
    end
}


-- 塔防，战斗点击太白
TutorialFinger._finger_td_click_tdBattleTower = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        local tdBattleTower = sceneView:getSubNodeByName("tdBattleTower_101501")
        local battleManager = G_UserData:getTowerDefenseData():getTDBattleManager()
        battleManager:selectTower(tdBattleTower)
        --tdBattleTower:setSelect(true)
    end
}

-- 塔防，战斗点击费用
TutorialFinger._finger_td_click_tdBattleCost = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        local battleManager = G_UserData:getTowerDefenseData():getTDBattleManager()
        battleManager:guideResume()
        sceneView:setGuideUIShow(false)
        sceneView:setUIPanelEnable(true)
    end
}

-- 塔防，战斗点击太白技能
TutorialFinger._finger_td_click_tdBattleTowerSkill = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        local tdBattleTower = sceneView:getSubNodeByName("tdBattleTower_101501")
        tdBattleTower:_onToolCastSkill()
        
        local battleManager = G_UserData:getTowerDefenseData():getTDBattleManager()
        battleManager:selectTower()
    end
}

-- 塔防，主界面进入招募
TutorialFinger._finger_td_clickDraw = {
    eventFunc = function(target)
        G_SceneManager:showScene("td/draw")
    end
}

-- 塔防，点击五次招募
TutorialFinger._finger_td_clickDrawFive = {
    eventFunc = function(target)
        local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
        local TowerDefenseConst = require("app.scene.view.td.TowerDefenseConst")
        local UserDataHelper = require("app.utils.UserDataHelper")
        local drawConfigs = TowerDefenseHelper.getDrawConfigs()
        local drawCfg = drawConfigs[1]
        local itemNum = UserDataHelper.getNumByTypeAndValue(drawCfg.item_type,drawCfg.item_id)
        if itemNum < drawCfg.item_size then
            return
        end

        local drawNum = math.min(itemNum,TowerDefenseConst.DRAW_FIVE)

        G_UserData:getTowerDefenseData():c2sTowerDefenseDraw(drawCfg.id,drawNum)
    end
}

-- 塔防，关闭招募后的恭喜获得
TutorialFinger._finger_td_clickClosePopupGetReward = {
    eventFunc = function(target)
        local getRewardPopup = G_SceneManager:getRunningScene():getSubNodeByName("PopupGetRewards")
        getRewardPopup:close() 
    end
}

-- 塔防，招募完成，返回主界面
TutorialFinger._finger_td_clickExitDraw = {
    eventFunc = function(target)
        G_SceneManager:popScene()
    end
}

-- 塔防点击核心养成入口
TutorialFinger._finger_td_clickKernalTrain = {
    eventFunc = function(target)
        G_SceneManager:showScene("td/kernal")
    end
}

-- 塔防核心养成，点击升级
TutorialFinger._finger_td_clickKernalTrainLevelUp = {
    eventFunc = function(target)
        G_SignalManager:dispatch(SignalConst.EVENT_TOWER_DEFENSE_KERNAL_TRAIN_CLICK_UP)
    end
}

TutorialFinger._finger_td_battle_result_close = {
    eventFunc = function(target)
        local popup = ccui.Helper:seekNodeByName(G_SceneManager:getRunningScene(), "PopupTDBattleResult")
        if popup then
            popup:close()
            G_SceneManager:popScene()
        end
    end
}
--新引导2.0
TutorialFinger._finger_new_guide_clickAimGuide = {
    eventFunc = function(target)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:clickAimGuideTip()
    end
}

TutorialFinger._finger_new_guide_clickAdventure = {
    eventFunc = function(target)
        local view = G_SceneManager:getRunningScene():getSceneView()
        view:clickAdventure()
    end
}

TutorialFinger._finger_new_guide_clickAimReward = {
    eventFunc = function(target)
        target:bindProtoMsg(MessageIDConst.ID_C2S_GetTargetMissionReward, TutorialConfig.MAP_NAME_TO_ID["renwu2"] + 1)
        G_UserData:getAimGuide():c2sGetTargetMissionReward()
    end
}

TutorialFinger._finger_new_guide_enter_zhaomu = {
    eventFunc = function(target)
        G_SceneManager:showScene("drawCard", 2)
        return true
    end
}

TutorialFinger._finger_new_guide_call_zhaomu = {
    eventFunc = function(target)
        target:bindProtoMsg(MessageIDConst.ID_C2S_RecruitGoldOne, TutorialConfig.MAP_NAME_TO_ID["zhaomu1"] + 1)
        G_SceneManager:getRunningScene():getSceneView():doGoldRecruit(1)
    end
}

TutorialFinger._finger_new_guide_close_zhaomu = {
    eventFunc = function(target)
        G_SceneManager:showScene("stage", 20101)
        return true
    end
}

-- TutorialFinger._finger_new_guide_clickBox1 = {
--     eventFunc = function(target)
--         local viewBranch = G_SceneManager:getRunningScene():getSubNodeByName("StageViewBranch")
--         target:bindProtoMsg(MessageIDConst.ID_C2S_ReceiveStageBox, TutorialConfig.MAP_NAME_TO_ID["shengji1"] + 1)
--         local sender = ccui.Helper:seekNodeByName(viewBranch, "box_60001")
--         viewBranch:getStageBoxNode():onBoxTouch(sender)
--     end
-- }

TutorialFinger._finger_new_guide_clickBtnFormation2 = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_TEAM_SLOT2)
        return true
    end
}

TutorialFinger._finger_new_guide_enter_upgrade = {
    eventFunc = function(target)
        local HeroConst = require("app.const.HeroConst")
        local ids = G_UserData:getTeam():getHeroIdsInBattle()
        G_SceneManager:showScene("heroTrain", HeroConst.HERO_RANGE_TYPE_2, HeroConst.HERO_TRAIN_UPGRADE, ids[2])
        return true
    end
}

TutorialFinger._finger_new_guide_click_upgrade = {
    eventFunc = function(target)
        local upgradeLayer = G_SceneManager:getRunningScene():getSubNodeByName("HeroTrainUpgradeLayer")
        target:bindProtoMsg(MessageIDConst.ID_C2S_HeroLevelUp, TutorialConfig.MAP_NAME_TO_ID["shengji1"] + 1)
        upgradeLayer:doUpgradeFive()
    end
}

TutorialFinger._finger_new_guide_clickBox2 = {
    eventFunc = function(target)
        local viewBranch = G_SceneManager:getRunningScene():getSubNodeByName("StageViewBranch")
        target:bindProtoMsg(MessageIDConst.ID_C2S_ReceiveStageBox, TutorialConfig.MAP_NAME_TO_ID["tupo1"] + 1)
        local sender = ccui.Helper:seekNodeByName(viewBranch, "box_70002")
        viewBranch:getStageBoxNode():onBoxTouch(sender)
    end
}

TutorialFinger._finger_new_guide_clickBtnFormation1 = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_TEAM_SLOT1)
        return true
    end
}

TutorialFinger._finger_new_guide_enter_break = {
    eventFunc = function(target)
        local HeroConst = require("app.const.HeroConst")
        local ids = G_UserData:getTeam():getHeroIdsInBattle()
        G_SceneManager:showScene("heroTrain", HeroConst.HERO_RANGE_TYPE_2, HeroConst.HERO_TRAIN_BREAK, ids[1])
        return true
    end
}

TutorialFinger._finger_new_guide_click_break = {
    eventFunc = function(target)
        local upgradeLayer = G_SceneManager:getRunningScene():getSubNodeByName("HeroTrainBreakLayer")
        target:bindProtoMsg(MessageIDConst.ID_C2S_HeroRankUp, TutorialConfig.MAP_NAME_TO_ID["tupo2"] + 1)
        upgradeLayer:doHeroBreak()
    end
}

TutorialFinger._finger_new_guide_close_break = {
    eventFunc = function(target)
        G_SceneManager:showScene("stage", 20101)
        return true
    end
}

TutorialFinger._finger_new_guide_pass_reward = {
    eventFunc = function(target)
        G_SceneManager:showDialog("app.scene.view.main.orangeHero.PopupSendOrangeHero")
    end
}

TutorialFinger._finger_new_guide_get_orange_hero = {
    eventFunc = function(target)
        if G_UserData and G_UserData.getChapter then
            G_UserData:getChapter():c2sAllOrangeHero()
        end
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID["songjiang1"] + 1)
    end
}

TutorialFinger._finger_new_guide_close_orange_hero = {
    eventFunc = function(target)
        local pop = G_SceneManager:getPopupByName("PopupSendOrangeHero")
        if pop and not tolua.isnull(pop) then
            pop:close()
        end
    end
}

TutorialFinger._finger_new_guide_go_main = {
    eventFunc = function(target)
        local alreadyMain = G_SceneManager:getRunningSceneName() == "main"
        G_SceneManager:backToMain()
        return not alreadyMain
    end
}

TutorialFinger._finger_new_guide_call_zhaomu2 = {
    eventFunc = function(target)
        target:bindProtoMsg(MessageIDConst.ID_C2S_RecruitGoldTen, TutorialConfig.MAP_NAME_TO_ID["zhaomu2"] + 1)
        G_SceneManager:getRunningScene():getSceneView():doGoldRecruit(10)
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
    end
}

TutorialFinger._finger_new_guide_close_zhaomu2 = {
    eventFunc = function(target)
        local alreadyMain = G_SceneManager:getRunningSceneName() == "main"
        G_SceneManager:backToMain()
        return not alreadyMain
    end
}

TutorialFinger._finger_new_guide_enter_teamPos2 = {
    eventFunc = function(target)
        G_SceneManager:showScene("team", 2)
        return true
    end
}

TutorialFinger._finger_new_guide_shangzhenwujiang = {
    eventFunc = function(target)
        local PopupChooseHeroHelper = require("app.ui.popup.PopupChooseHeroHelper")
        local TeamViewHelper = require("app.scene.view.team.TeamViewHelper")
        local heroShowData = TeamViewHelper.getHeroShowData()
        local num = 4
        if heroShowData and next(heroShowData) ~= nil then
            num = #heroShowData + 1
        end
        local popupChoose =
            require("app.scene.view.heroChoose.PopupHeroChoose").new(num, PopupChooseHeroHelper.FROM_TYPE1)
        popupChoose:open()
    end
}

TutorialFinger._finger_new_guide_selectedFirstHero = {
    eventFunc = function(target)
        local heroChoose = G_SceneManager:getRunningScene():getSubNodeByName("PopupHeroChoose")
        local data = heroChoose:getFirstData()
        heroChoose:_onEventItemSelect(nil, data, true)
    end
}

TutorialFinger._finger_new_guide_clickGoBattle = {
    eventFunc = function(target)
        target:bindProtoMsg(
            MessageIDConst.ID_C2S_ChangeHeroFormation,
            TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1
        )
        local heroChoose = G_SceneManager:getRunningScene():getSubNodeByName("PopupHeroChoose")
        local data = heroChoose:getFirstData()
        local TeamViewHelper = require("app.scene.view.team.TeamViewHelper")
        local heroShowData = TeamViewHelper.getHeroShowData()
        local num = 4
        if heroShowData and next(heroShowData) ~= nil then
            num = #heroShowData + 1
        end
        G_UserData:getTeam():c2sChangeHeroFormation(num, data:getId(), false)
        heroChoose:close()
    end
}

TutorialFinger._finger_new_guide_clickEmbattle = {
    eventFunc = function(target)
        G_SceneManager:showScene("teamEmbattle")
    end
}

TutorialFinger._finger_new_guide_gotoTower = {
    eventFunc = function(target)
        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_PVE_TOWER)
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
    end
}

TutorialFinger._finger_new_guide_clickBox3 = {
    eventFunc = function(target)
        local viewBranch = G_SceneManager:getRunningScene():getSubNodeByName("StageViewBranch")
        target:bindProtoMsg(MessageIDConst.ID_C2S_ReceiveStageBox, TutorialConfig.MAP_NAME_TO_ID["zhuangbei"] + 1)
        local sender = ccui.Helper:seekNodeByName(viewBranch, "box_60003")
        viewBranch:getStageBoxNode():onBoxTouch(sender)
    end
}

TutorialFinger._finger_new_guide_clickEquip1 = {
    eventFunc = function(target)
        local PopupChooseEquipHelper = require("app.ui.popup.PopupChooseEquipHelper")
        local popup =
            require("app.scene.view.equipChoose.PopupEquipChoose").new(
            1,
            1,
            callBack,
            PopupChooseEquipHelper.FROM_TYPE1
        )
        popup:openWithAction()
        return
    end
}

TutorialFinger._finger_new_guide_clickSeleetEquip = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSubNodeByName("PopupEquipChoose")
        sceneView:onSelectedFirst()
    end
}

TutorialFinger._finger_new_guide_clickChuanEquip = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSubNodeByName("PopupEquipChoose")
        target:bindProtoMsg(MessageIDConst.ID_C2S_AddFightEquipment, TutorialConfig.MAP_NAME_TO_ID["zhuangbei2"] + 1)
        sceneView:forceEquip()
        sceneView:close()
        return
    end
}

TutorialFinger._finger_new_guide_clickGoEquipDetail = {
    eventFunc = function(target)
        local heros = G_UserData:getTeam():getHeroUnitDataInBattle()
        local equipmenData = heros[1]:getEquipmenDatas()[1]
        local EquipConst = require("app.const.EquipConst")
        G_SceneManager:showScene(
            "equipTrain",
            equipmenData:getId(),
            EquipConst.EQUIP_TRAIN_STRENGTHEN,
            EquipConst.EQUIP_RANGE_TYPE_2
        )
        return true
    end
}

TutorialFinger._finger_new_guide_clickStrengFive = {
    eventFunc = function(target)
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        target:bindProtoMsg(MessageIDConst.ID_C2S_UpgradeEquipment, TutorialConfig.MAP_NAME_TO_ID["zhuangbei3"] + 1)
        local equipStrengthLayer = G_SceneManager:getRunningScene():getSubNodeByName("EquipTrainStrengthenLayer")
        equipStrengthLayer:onStrengLevel(5)
    end
}

TutorialFinger._finger_new_guide_backStageEquip = {
    eventFunc = function(target)
        local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
        target:log(" TutorialAction:_action_saveGuideId " .. target:getTutorialName())
        G_UserData:getBase():c2sUpdateGuideId(TutorialConfig.MAP_NAME_TO_ID[target:getTutorialName()] + 1)
        if G_SceneManager:getSceneStackSize() > 2 then
            G_SceneManager:popSceneByTimes(2)
        else
            G_SceneManager:backToMain()
            G_SceneManager:showSceneForce("stage", 20102)
        end
        return true
    end
}

-- 获取手指参数，点击事件
function TutorialFinger.fingerParam(event)
    local config = TutorialFinger["_finger_" .. event]
    if config then
        return config
    end
end
--- 查找引导手指配置 end

function TutorialFinger:ctor(content)
    TutorialFinger.super.ctor(self, content)
end

function TutorialFinger:update()
    if not self._tipLayer then
        self._fingerParam = TutorialFinger.fingerParam(self._content.event or "")
        if not self._fingerParam then
            self:log("TutorialFinger:tick not finger self._fingerParam Done")
            self._isDone = true
            return
        end
        local targetPosition = TutorialLocalPosition.getLocalPosition(self._content)
        if not targetPosition then
            self:log("TutorialFinger:tick not targetPosition Done")
            self:getManager():removeTipLayer()
            self._isDone = true
            return
        end
        if self._content.waitEvent then
            self:_addWaitEvent()
        end
        self:log("TutorialFinger:tick go event")
        targetPosition = cc.p(targetPosition.x + self._cfg.light_x, targetPosition.y + self._cfg.light_y)
        self._tipLayer = self:getManager():getTipLayer()
        -- dump(targetPosition)
        if self._content.isPierceth then
            self._tipLayer:setPiercethroughTouhRect(
                self:_getTouchRect(targetPosition),
                handler(self, self._touchHandler)
            )
            logWarn("不需要屏蔽")
        else
            logWarn("需要屏蔽")
            self._tipLayer:setTouchRect(self:_getTouchRect(targetPosition), handler(self, self._touchHandler))
        end
        local configName
        local manager = self:getManager()
        if manager and manager.getConfigName then
            configName = manager:getConfigName()
        end
        self._tipLayer:showHighLightClick(targetPosition, self._cfg, configName)
        dump(cc.p(targetPosition.x + self._cfg.x, targetPosition.y + self._cfg.y))
        local finger = self._tipLayer:showFinger(cc.p(targetPosition.x + self._cfg.x, targetPosition.y + self._cfg.y))
        logWarn("显示手指")
        if self._cfg.finger == 1 then
            finger:setRotation(0)
        elseif self._cfg.finger == 2 then
            finger:setScaleX(-1)
        elseif self._cfg.finger == 3 then
            finger:setRotation(-90)
        else
            finger:setScaleX(-1)
            finger:setRotation(-270)
        end
    end
end

function TutorialFinger:_getTouchRect(center)
    local rectWidth = TOUCH_RECT
    if self._content.rect then
        rectWidth = self._content.rect
    end
    if APP_DEVELOP_MODE then
        self._tipLayer:removeChildByTag(10086)
        local x = center.x - rectWidth * 0.5
        local y = center.y - rectWidth * 0.5
        local points = {
    			cc.p(x, y),
    			cc.p(x + rectWidth, y),
    			cc.p(x + rectWidth, y + rectWidth),
    			cc.p(x, y + rectWidth)
    			}
    	local draw = cc.DrawNode:create()
    	draw:drawPolygon(points, 4, cc.c4f(0, 0, 0, 0), 1, cc.c4f(1, 0, 0, 1))
        draw:setTag(10086)
        self._tipLayer:addChild(draw)
    end
    return cc.rect(center.x - rectWidth * 0.5, center.y - rectWidth * 0.5, rectWidth, rectWidth)
end

function TutorialFinger:_addWaitEvent()
    self._signal = G_SignalManager:add(self._content.waitEvent, handler(self, self._onEventWait))
end

function TutorialFinger:_onEventWait()
    if self._isDone then
        return
    end
    self:log("TutorialFinger:_onEventWait()")
    self._isDone = true
    if self._content.closeTouch then
        self:getManager():removeTipLayer()
    elseif self._tipLayer and not tolua.isnull(self._tipLayer) then
        self._tipLayer:clearTip(true)
    end
end

function TutorialFinger:_touchHandler()
    local isScene = self._fingerParam.eventFunc(self)
    if self._content.waitEvent then
        return
    end
    if isScene then
        self:_addSignal()
    else
        self:log("TutorialFinger:tick simple event Done")
        self._isDone = true
    end
    if self._content.closeTouch then
        self:getManager():removeTipLayer()
    elseif self._tipLayer and not tolua.isnull(self._tipLayer) then
        self._tipLayer:clearTip(true)
    end
end

function TutorialFinger:_addSignal()
    self._signal = G_SignalManager:add(SignalConst.EVENT_TUTORIAL_ENTER_SCENE, handler(self, self._onEvent))
end

function TutorialFinger:_onEvent(id, message)
    if self._isDone then
        return
    end
    if self._content.event == "enter_zhaomu" then
        local sceneView = G_SceneManager:getRunningScene():getSceneView()
        sceneView:showOrHideUI(false)
    end
    self:log("TutorialFinger:_onEvent Done")
    self._isDone = true
end

function TutorialFinger:destroy()
    TutorialFinger.super.destroy(self)
    if self._signal then
        self._signal:remove()
        self._signal = nil
    end
    if not self._isDone and self._tipLayer and not tolua.isnull(self._tipLayer) then
        self._tipLayer:clearTip(true)
    end
end

return TutorialFinger
