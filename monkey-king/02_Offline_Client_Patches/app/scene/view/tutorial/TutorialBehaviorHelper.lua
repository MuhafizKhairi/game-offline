--- author:liushiyin
--- date: 2020-03-05 11:01:00
--- des: #des#
local TutorialBehaviorHelper = {}
local guide = require("app.config.guide")
local gvg_guide = require("app.config.gvg_guide")
local cross_minecraft_guide = require("app.config.cross_minecraft_guide")
local tower_defense_guide = require("app.config.tower_defense_guide")
local TutorialConfig = import(".TutorialConfig")

function TutorialBehaviorHelper.getTutorialConfigList()
    local result = {}
	if G_UserData:getBase():isNewGuide() then
		guide = require("app.config.guide_new")
	end

    if G_UserData:getBase():isNewGuide2() then
        guide = require("app.config.guide_new2")
    end

    local len = guide.length()
    for i = 1, len do
        local config = guide.indexOf(i)
        result[config.tutorial_name] = result[config.tutorial_name] or {}
        table.insert(result[config.tutorial_name], config)
    end
    return result
end

--chapters:章节是否完成
function TutorialBehaviorHelper.getGVGTutorialConfigList()
    local result = {}
    local len = gvg_guide.length()
    for i = 1, len do
        local config = gvg_guide.indexOf(i)
        result[config.tutorial_name] = result[config.tutorial_name] or {}
        table.insert(result[config.tutorial_name], config)
    end
    return result
end

--chapters:章节是否完成
function TutorialBehaviorHelper.getCrossMineTutorialConfigList()
    local result = {}
    local len = cross_minecraft_guide.length()
    for i = 1, len do
        local config = cross_minecraft_guide.indexOf(i)
        result[config.tutorial_name] = result[config.tutorial_name] or {}
        table.insert(result[config.tutorial_name], config)
    end
    return result
end
function TutorialBehaviorHelper.getTDTutorialConfigList()
    local result = {}
    local len = tower_defense_guide.length()
    for i = 1, len do
        local config = tower_defense_guide.indexOf(i)
        result[config.tutorial_name] = result[config.tutorial_name] or {}
        table.insert(result[config.tutorial_name], config)
    end
    return result, tower_defense_guide
end

function TutorialBehaviorHelper.getTutorialTreeByConfigList(configList)
    if not configList then
        return
    end
    local tree = {name = "sequence", children = {}}
    local tutorialName = nil
    for i, config in ipairs(configList) do
        tutorialName = config.tutorial_name
        table.insert(tree.children, {name = "sequence", cfg = config, children = {}})
    end
    tree.tutorialName = tutorialName
    local myConfig = TutorialConfig[tutorialName]
    if not myConfig then
        return
    end
    for i, child in ipairs(tree.children) do
        child.children = myConfig.children[i] or {}
    end
    return tree
end

function TutorialBehaviorHelper.getTutorialNameByViewName(viewName)
    local result = {}
    local viewMaps = TutorialConfig.VIEW_TO_TUTORIAL[viewName] or {}
    for i, value in ipairs(viewMaps) do
        table.insert(result, {name = value, id = TutorialConfig.MAP_NAME_TO_ID[value]})
    end
    table.sort(
        result,
        function(a, b)
            return a.id < b.id
        end
    )
    local curguildeId = G_UserData:getBase():getGuide_id()
    for i, tutorial in ipairs(result) do
        if curguildeId % 100 == 0 then -- 当前引导还没执行
            if tutorial.id >= curguildeId then
                return tutorial.name
            end
        else -- 当前引导执行完了
            if tutorial.id > curguildeId then
                return tutorial.name
            end
        end
    end
    return ""
end

function TutorialBehaviorHelper.checkTutorialIsActive(configList)
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 1)
    local status = 1
    if not configList then
        return false, status
    end
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 2)
    local config = configList[1]
    if config.open_id == 0 then
        return false, status
    end
    local level = G_UserData:getBase():getLevel()
    if config.level_min == 0 and config.level_max == 0 then
        logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 3)
        return true, status
    end
    if level >= config.level_min and level <= config.level_max then
        logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 4)
        return true, status
    end
    if level < config.level_min then
        status = 2
    end
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 5)
    return false, status
end

function TutorialBehaviorHelper.checkGVGTutorialIsActive(configList)
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 1)
    local status = 1
    if not configList then
        return false, status
    end
    
    local config = configList[1]
    if TutorialBehaviorHelper.isFinish(config.chapter) then
        return false, status
    end
    
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 2)
    local level = G_UserData:getBase():getLevel()
    if config.level_min == 0 and config.level_max == 0 then
        logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 3)
        return true, status
    end
    if level >= config.level_min and level <= config.level_max then
        logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 4)
        return true, status
    end
    if level < config.level_min then
        status = 2
    end
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 5)
    
    return false, status
end

function TutorialBehaviorHelper.checkCrossMineTutorialIsActive(configList)
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 1)
    local status = 1
    if not configList then
        return false, status
    end
    
    local config = configList[1]
    if TutorialBehaviorHelper.isCrossMineFinish(config.chapter) then
        return false, status
    end
    
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 2)
    local level = G_UserData:getBase():getLevel()
    if config.level_min == 0 and config.level_max == 0 then
        logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 3)
        return true, status
    end
    if level >= config.level_min and level <= config.level_max then
        logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 4)
        return true, status
    end
    if level < config.level_min then
        status = 2
    end
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 5)
    
    return false, status
end

function TutorialBehaviorHelper.checkTDTutorialIsActive(configList)
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 1)
    local status = 1
    if not configList then
        return false, status
    end
    local config = configList[1]
    if TutorialBehaviorHelper.isTDFinish(config.chapter) then
        return false, status
    end
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 2)
    local level = G_UserData:getBase():getLevel()
    if config.level_min == 0 and config.level_max == 0 then
        logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 3)
        return true, status
    end
    if level >= config.level_min and level <= config.level_max then
        logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 4)
        return true, status
    end
    if level < config.level_min then
        status = 2
    end
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 5)
    return false, status
end
function TutorialBehaviorHelper.checkNewTutorialIsActive(configList,tutorialName)
    logError("TutorialBehaviorHelper.checkNewTutorialIsActive " .. 1)
    local status = 1
    if not configList then
        return false, status
    end

    local curguildeId = TutorialConfig.MAP_NAME_TO_ID[tutorialName] or 0
    if TutorialBehaviorHelper.isNewGuideFinish(curguildeId + 1) then
        return false, status
    end

    local config = configList[1]
    logError("TutorialBehaviorHelper.checkNewTutorialIsActive " .. 2)
    local level = G_UserData:getBase():getLevel()
    if config.level_min == 0 and config.level_max == 0 then
        logError("TutorialBehaviorHelper.checkNewTutorialIsActive " .. 3)
        return true, status
    end
    if level >= config.level_min and level <= config.level_max then
        logError("TutorialBehaviorHelper.checkNewTutorialIsActive " .. 4)
        return true, status
    end
    if level < config.level_min then
        status = 2
    end
    logError("TutorialBehaviorHelper.checkTutorialIsActive " .. 5)

    return false, status
end

function TutorialBehaviorHelper.isFinish(chapterId)
    local guideIds = G_UserData:getGVG():getGuideIds()
    if guideIds[chapterId] == true then
        return true
    end
    return false
end

function TutorialBehaviorHelper.isCrossMineFinish(chapterId)
    local guideIds = G_UserData:getCrossMineCraftData():getGuideIds()
    if guideIds[chapterId] == true then
        return true
    end
    return false
end

function TutorialBehaviorHelper.isTDFinish(guideId)
    local guideIds = G_UserData:getTowerDefenseData():getGuideIds()
    if guideIds[guideId] == true then
        return true
    end
    return false
end

function TutorialBehaviorHelper.isNewGuideFinish(guideId)
    local guideIds = G_UserData:getBase():getGuideIds()
    if guideIds[guideId] == true then
        return true
    end
    return false
end

-- -- 绑定指定的协议，捆绑打包发送新手引导id
-- function TutorialBehaviorHelper.bindProtoMsg(msgId, guideId)
--     if not msgId or type(msgId) ~= "number" then
--     end
--     logNewT(string.format("TutorialStageBase:bindProtoMsg MsgId[%d],", msgId))
--     local NetworkManager = G_NetworkManager
--     local oldSend = NetworkManager.send

--     -- 将发送出去的消息二次打包，只针对新手引导涉及到的引导步骤，其他消息照旧
--     NetworkManager.send = function(manager, id, buff)
--         -- 必须是绑定的消息才打包引导id，因为这里面可能会混入其他的协议，比如心跳，同步时间之类的
--         if msgId == id then
--             -- 最后要把方法赋值回去
--             --有中断节点则发送协议给服务器
--             local nextStepId = guideId
--             --发送中断阶段给服务器
--             local encodeBuff = pbc.encode(MessageConst["cs" .. id], buff)
--             local msgBuffer = {
--                 guideid = nextStepId,
--                 sub_msgid = id,
--                 sub_msg = encodeBuff
--             }

--             dump(msgBuffer)
--             oldSend(manager, MessageIDConst.ID_C2S_GeneralGuide, msgBuffer)
--             logNewT(string.format("NetworkManager.send guide stage to nextStepId[%d] MsgId[%d],", nextStepId, msgId))
--         else
--             oldSend(manager, id, buff)
--         end
--         NetworkManager.send = oldSend
--     end
-- end

function TutorialBehaviorHelper.isInScene(scene)
    local node = G_SceneManager:getRunningScene()
    local a = node:getName()
    if node:getName() == scene then
        return true
    end
    return false
end

function TutorialBehaviorHelper.isMainRoleRankUp()
    local MAIN_ROLE_INDEX = 1
    local datas = G_UserData:getTeam():getHeroUnitDataInBattle()
    local unit = datas[MAIN_ROLE_INDEX]
    return unit:isDidBreak()
end

function TutorialBehaviorHelper.isHaveEquipmentInBattle()
    local datas = G_UserData:getTeam():getHeroUnitDataInBattle()
    local isHave = false
    for _, unit in ipairs(datas) do
        local equips = unit:getEquipmenDatas()
        isHave = isHave or #equips > 0
        if isHave then
            return isHave
        end
    end
    return isHave
end

-- 存在已经强化过的装备
function TutorialBehaviorHelper.isHaveEquipmentStrength()
    local datas = G_UserData:getTeam():getHeroUnitDataInBattle()
    local isHave = false
    for _, unit in ipairs(datas) do
        local equips = unit:getEquipmenDatas()
        for _, equipUnit in pairs(equips) do
            if equipUnit:getLevel() > 1 then
                return true
            end
        end
    end
    return isHave
end

function TutorialBehaviorHelper.equipPreDone()
    local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
    local ChapterConst = require("app.data.chapter.ChapterConst")
    local chapter = ChapterDataHelper.getGlobalChapterById(ChapterConst.CHAPTER_ZHI_TWO)
	if chapter:isHas_stage_box() then
		return false
	end
    --local hasBoxGet = chapter:hasGetBoxByBoxId(60003)
    --if not hasBoxGet then
        --return false
    --end

    if not G_UserData:getBattleResource():getResourceId(1, 1, 1) then
        return false
    end
    if TutorialBehaviorHelper.isHaveEquipmentStrength() then
        return false
    end
    local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
    local name = "zhuangbei2_1"
    local preId = G_UserData:getBase():getGuide_id()
    if G_UserData:getBase():isNewGuide() then
        preId = G_UserData:getBase():getCurNewGuideId()
    end    
    local doingId = TutorialConfig.MAP_NAME_TO_ID[name]
    local tupo2Id = TutorialConfig.MAP_NAME_TO_ID["tupo2"]
    return preId < (doingId - 100 + 1)
end

function TutorialBehaviorHelper.getNextTutorialName(tutorialName)
    local curId = TutorialConfig.MAP_NAME_TO_ID[tutorialName] or 0
    if curId > 0 then
        local nextId = curId + 100
        local nextTutotialName = TutorialConfig.getTutorialNameById(nextId)
        return nextTutotialName
    end
    return ""
end

function TutorialBehaviorHelper.gotoStage(id)
    G_SceneManager:popSceneByTimes(2)
end

function TutorialBehaviorHelper.getTutoriaIdByName(name)
    local guideId = 0
    local TutorialConfig = require("app.scene.view.tutorial.TutorialConfig")
    guideId = TutorialConfig.MAP_NAME_TO_ID[name] or 0
    return guideId
end


--是否新引导2.0通关支线1-1
function TutorialBehaviorHelper.isDoneOneChapterNew()
    local guideId = TutorialBehaviorHelper.getTutoriaIdByName("tongguan1")
    if G_UserData:getBase():getCurNewGuideId() >= guideId then
        return true
    end
    return false
end

--是否新引导2.0领取完橙将
function TutorialBehaviorHelper.isDoneGetOrangeHeroNew()
    local guideId = TutorialBehaviorHelper.getTutoriaIdByName("songjiang1")
    if G_UserData:getBase():getCurNewGuideId() >= guideId then
        return true
    end
    return false
end

--是否新引导2.0打完1-1第一个怪
function TutorialBehaviorHelper.isDoneOneChapterOneMonster()
    local guideId = TutorialBehaviorHelper.getTutoriaIdByName("renwu1")
    if G_UserData:getBase():getCurNewGuideId() >= guideId then
        return true
    end
    return false
end

--基础包是否下载完成
function TutorialBehaviorHelper.isExtraPackageAssetFinish()
    return true
end

function TutorialBehaviorHelper.showPopupDownload()
    local historyDownload = G_SceneManager:getRunningScene():getPopupByName("PopupDownload")
    if historyDownload then
        return
    end

    local PopupDownload = require("app.scene.view.download.PopupDownload")
    local pop = PopupDownload.new(nil,nil,true)
    pop:setName("PopupDownload")
    pop:openWithAction()
    pop:setBtnCloseVisible(true)
end

return TutorialBehaviorHelper
