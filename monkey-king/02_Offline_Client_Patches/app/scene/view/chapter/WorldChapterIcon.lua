--
-- Author: JerryHe
-- Date: 2019-11-18
-- Desc: 世界地图中的支线关卡入口（每个关卡入口包含多个支线关卡）
-- [OFFLINE] PLAN FIX 10: Sinkronisasi load Spine awan (setAssetSync) & hardening
-- _showCloudDisappear (idempoten + safety timeout + fallback sinkron) agar pulau
-- Bab 2..28 tidak pernah stuck tertutup awan putih yunzhedang.

local EffectConst           = require("app.const.EffectConst")

local UIHelper              = require("yoka.utils.UIHelper")
local SpineNode             = require("yoka.node.SpineNode")

local StoryChapter          = require("app.config.story_chapter")

local ChapterConst          = require("app.data.chapter.ChapterConst")
local ChapterDataHelper     = require("app.data.chapter.ChapterDataHelper")
local DropRewardHelper      = require("app.utils.data.DropRewardHelper")

local ViewBase              = require("app.ui.ViewBase")
local WorldChapterIcon      = class("WorldChapterIcon", ViewBase)

local _dropLevelNeed        = G_Parameter:get(G_ParameterIDConst.STAGE_DROP_SHOW1)

function WorldChapterIcon:ctor(data, index, initPos, chapterEnter)
	self._branchData = data
	self._branchIndex = index

	self._chapterEnter = chapterEnter

	self._initPos = initPos

	self._canTouch = true

	self._firstEnter = true
	
	self._breakUnvalidInfo = nil 			-- 突破限制

	local resource = {
		file = Path.getCSB("WorldChapterIcon", "chapter"),
		binding = {},
		noLanguage = true
	}
	self:setName("WorldChapterIcon" .. index)
	WorldChapterIcon.super.ctor(self, resource)
end

function WorldChapterIcon:onCreate()
	self._nodeTouch:addClickEventListener(handler(self, self._onClickBranchIcon))
	self._nodeTouch:setSwallowTouches(false)
	
	self._imgName1:ignoreContentAdaptWithSize(true)
	
	--self:_initNameInfo()
	self:_initCloudInfo()

	UIHelper.adaptCommonImageAndWord(self._imgPerfect)
end

function WorldChapterIcon:onEnter()
	self:_refreshRedPoint()
	--self:_refreshDrops()
	self:_refreshPerfect()
end

function WorldChapterIcon:switchBranch(data)
	self._breakTipsDone = false
	
	self._branchData = data
	self:_initNameInfo()
	
	self:_initNameBg()
	self._worldChapterFinish = false
	self._nodeCloud:stopAllActions()
	self._nodeCloud:setVisible(false)
	self:_initCloudInfo()
	self:_refreshRedPoint()
	self:_refreshDrops()
	self:_refreshPerfect()
end

function WorldChapterIcon:_initNameBg()
	if self._branchData.type == ChapterConst.CHAPTER_TYPE_ELITE then
		self._imgName1:loadTexture(Path.getEliteStageRes("FB-jingying_title2"))
	elseif self._branchData.type == ChapterConst.CHAPTER_TYPE_SHIE then
		self._imgName1:loadTexture(Path.getEliteStageRes("FB-shie_title2"))
	else
		if self._breakUnvalidInfo then
			self._imgName1:loadTexture(Path.getStageBoxRes("map_title"))
		else
			self._imgName1:loadTexture(Path.getStageBoxRes("map_title1"))
		end
	end
end

function WorldChapterIcon:onExit()
	if self._nodeCloud and not (tolua and tolua.isnull and tolua.isnull(self._nodeCloud)) then
		self._nodeCloud:stopAllActions()
	end
	if self._finger then
		self._finger:removeFromParent()
		self._finger = nil
	end
end

function WorldChapterIcon:onCleanup()
end

function WorldChapterIcon:_initNameInfo(str)
	if str then
		self._txtName1:setString(str)
	else
		if self._branchData.type >= ChapterConst.CHAPTER_TYPE_ELITE then
			local typeName = Lang.get("lang_stage_type_"..self._branchData.type)
			if Lang.isLangNeedAddSpace() then
				typeName = typeName.." "
			end
			self._txtName1:setString(typeName..self._branchData.chapter .. " " .. self._branchData.name)
		else
			self._txtName1:setString(self._branchData.chapter .. " " .. self._branchData.name)
		end
	end
	

	UIHelper.adaptLabelContent3(self._txtName1, 250,20)
end

function WorldChapterIcon:_resetStarInfo()
	if self._branchData.adv_stage == "" then
		-- todo Jerry 临时处理
		self._txtStar:setString("0/0")
		return
	end

	if self._worldChapterFinish then
		return
	end
	
	local starNum,stageNum = ChapterDataHelper.getWorldExploreChapterStarNum(self._branchData)
	self._txtStar:setString(starNum .. "/" .. (stageNum * 3))
	
	if starNum >= stageNum * 3 then
		self._worldChapterFinish = true
	end

	self._starNum = starNum
end

function WorldChapterIcon:_refreshPerfect()
	local starNum,stageNum = ChapterDataHelper.getWorldExploreChapterStarNum(self._branchData)

	if starNum >= stageNum * 3 and not self._imgRedPoint:isVisible() then
		self._imgPerfect:setVisible(true)
	else
		self._imgPerfect:setVisible(false)
	end
end

function WorldChapterIcon:_initCloudState(passPoint, totalPoint)
	if passPoint >= totalPoint then
		-- 主线通过
		if self._starNum == 0 then
			-- 大关卡未打过
			local cloudHistory = G_StorageManager:loadUser("world_chapter_icon_cloud")
			if not cloudHistory then
				self._nodeCloud:setVisible(true)
			else
				if not cloudHistory["k_" .. self._branchData.id] then
					self._nodeCloud:setVisible(true)
				end
			end
		end
	end
end

-- 重置云信息
-- 1.对应的主线关卡未通关，显示云；前置支线未通关，显示云；
function WorldChapterIcon:_resetCloudInfo()
	local showCloud = false
	local showInfoNode = true
	local mainChapterId = self._branchData.chapter_num

	self._txtStar:setVisible(false)
	self._imageStar:setVisible(false)
	self._textCondition:setVisible(false)
	
	-- 神将突破
	self._nodeToTeam:setVisible(false)
	self._txtName1:setColor(cc.c3b(0xff,0xd3,0x5d))
	self._txtName1:disableEffect(cc.LabelEffect.OUTLINE)
	self._imgName1:setPositionY(74)
	self._nodeToTeam:setPositionY(30)
	self._imgName2:setPositionY(48)
	
	self._breakUnvalidInfo = nil

	local conditionStr = nil

	-- print("[ WorldChapterIcon:_resetCloudInfo index = "..self._branchIndex.." starNum "..self._starNum.." ]")
	if self._starNum <= 0 then
		-- 支线大关卡，只要有一个小关通过了，则不管对应的主线是否解锁，前置关卡是否通过
		-- 主线未通过，显示 “通过主线开启”
		local passPoint, totalPoint = ChapterDataHelper.getMainChapterStoryPointState(mainChapterId)
		if passPoint < totalPoint then
			showCloud = true
		end
		
		-- 精英关卡，除了对应主线关卡，还需要对应支线关卡
		if self._branchData.type == ChapterConst.CHAPTER_TYPE_ELITE then
			local branchChapterId = self._branchData.pre_chapter_id 
			if branchChapterId ~= 0 then
				local branchChapterData = require("app.config.world_explore_chapter").get(branchChapterId)
				if not ChapterDataHelper.isWorldChapterFinish(branchChapterData) then
					showCloud = true
				end
			end
		end

		local beforeChapter = ChapterDataHelper.getWorldChapterBeforeChapter(self._branchData.id)
		if beforeChapter and not ChapterDataHelper.isWorldChapterFinish(beforeChapter) then
			-- print("[ 前置关卡未通关 ]")
			showCloud = true
		end

		if not showCloud then
			self:_initCloudState(passPoint, totalPoint)
		end

		local userLevel = G_UserData:getBase():getLevel()
		if userLevel < self._branchData.need_level then
			conditionStr = string.format(Lang.get("story_chapter_condition_level"), self._branchData.need_level)
		end
	else
		local userLevel = G_UserData:getBase():getLevel()
		if userLevel < self._branchData.need_level then
			conditionStr = string.format(Lang.get("story_chapter_condition_level"), self._branchData.need_level)
		end
		showCloud = false
	end

	print("------------------ index "..self._branchIndex..", conditionStr "..tostring(conditionStr))
	
	if conditionStr then
		self:_initNameInfo()
		
		self._textCondition:setVisible(true)
		self._textCondition:setString(conditionStr)
	else
		self._breakUnvalidInfo = ChapterDataHelper.checkHeroBreakUnvalid(self._branchData)
		if not showCloud and self._breakUnvalidInfo then
			---- 武将突破不符合条件
			self._txtName1:setColor(cc.c3b(0xff,0x4a,0x4a))
			self._txtName1:enableOutline(cc.c3b(0x6c,0x21,0x21),1)
			self._nodeToTeam:setVisible(true)
			
			self:_createBreakTips()
			
			self._imgName1:setPositionY(150)
			self._nodeToTeam:setPositionY(116)
			self._imgName2:setPositionY(116)
		else
			-- 武将突破复合条件
			self._txtStar:setVisible(true)
			self._imageStar:setVisible(true)
			
			self:_initNameInfo()
		end
	end
	
	self:_initNameBg()

	-- self._nodeTouch:setVisible(showInfoNode)

	-- print(
	--     "[ WorldChapterIcon:_resetCloudInfo index = " ..
	--         self._branchIndex .. " showCloud " .. tostring(showCloud) .. " ]"
	-- )

	print("ResetCloudInfo, showCloud "..tostring(showCloud)..", name "..self._branchData.type.."-"..self._branchData.chapter)
	-- 之前云显示，现在云不显示，做云散开动画
	if self._nodeCloud:isVisible() and not showCloud then
		self:_showCloudDisappear()
	else
		G_SignalManager:dispatch(SignalConst.EVENT_CHAPTER_CLOUD_DISPEAR)
		self._nodeCloud:setVisible(showCloud)
	end

	self._nodeTouch:setTouchEnabled(not showCloud)

	self._imgName1:setVisible(not showCloud)
	self._imgName2:setVisible(not showCloud)
end

function WorldChapterIcon:_createBreakTips()
	if not self._breakTipsDone then
		self._breakTipsDone = true
		self._textToTeam:setString(Lang.get("lang_resource_back_goto"))
		self._imgLineToTeam:setContentSize(cc.size(self._textToTeam:getContentSize().width,2))
		local width1 = self._textToTeam:getContentSize().width
		local width2 = self._imgDirectToTeam:getContentSize().width
		local width = width1 + width2 + 3
		self._textToTeam:setPositionX(-width*0.5)
		self._imgLineToTeam:setPositionX(-width*0.5)
		self._imgDirectToTeam:setPositionX(self._textToTeam:getPositionX() + width1 + 3)
		
		self._nodeToTeam:setPositionX(self._nodeTouch:getContentSize().width * 0.5)
		
		local str = string.format(Lang.get("lang_hero_break_need"),self._breakUnvalidInfo.playerNum,self._breakUnvalidInfo.rank)
		self:_initNameInfo(str)
		
		self:_createFinger()
	end
end

function WorldChapterIcon:_createFinger()
	if self._finger then
		return
	end
	
	local historyFinger = G_StorageManager:loadUser("world_chapter_icon_break_finger")
	if historyFinger and historyFinger["chapter_icon_finger_"..self._branchData.id] then
		-- 入口finger只能出现一次
		return
	end
	
	historyFinger = historyFinger or {}
	historyFinger["chapter_icon_finger_"..self._branchData.id] = true
	G_StorageManager:saveWithUser("world_chapter_icon_break_finger",historyFinger)
	
	local touchSize = self._nodeTouch:getContentSize()
	local AimGuideAperture = require("app.scene.view.aimGuide.AimGuideAperture")
	local circleCfg = {
		shift_x = touchSize.width * 0.5,
		shift_y = touchSize.height * 0.5,
		finger_type = 1,
		finger_x = 50,
		finger_y = -50
	}
	self._finger = AimGuideAperture.new(self, circleCfg)
	self._finger:setPosition(circleCfg.shift_x, circleCfg.shift_y)
	self._nodeTouch:addChild(self._finger)
end

function WorldChapterIcon:_onClickBranchIcon(sender)
	G_TopLevelNode:getAimGuide():setAimKey("WorldChapterIcon" .. self._branchData.id) --引导所需
	if UIHelper.isClick(sender) then
		logWarn("[ 点击支线关卡入口 branchIndex = " .. self._branchIndex .. " canTouch " .. tostring(self._canTouch) .. " ]")

		if not self._canTouch then
			logWarn("[ 关卡暂时不能点击，因为大地图中角色在移动 ]")
			return
		end

		if self._starNum <= 0 then
			-- 只有大关卡中，任意一小关，没通过，才需要判断等级、主线
			local userLevel = G_UserData:getBase():getLevel()
			if userLevel < self._branchData.need_level then
				-- 等级不满足
				local txt = string.format(Lang.get("chapter_branch_level_need"), self._branchData.need_level)
				G_Prompt:showTip(txt)
				return
			end
			
			--if self._branchData.type == ChapterConst.CHAPTER_TYPE_BRANCH then
				--local mainChapterId = self._branchData.chapter_num
				--local passNum, totalNum = ChapterDataHelper.getMainChapterStoryPointState(mainChapterId)
				--if passNum < totalNum then
					---- 对应主线未通关
					---- local data      =   StoryChapter.get(mainChapterId).chapter
					---- local text      = string.format(Lang.get("story_chapter_need_main"),data)
					---- G_Prompt:showTip(text)
					--return
				--end
			--end
		else
			local userLevel = G_UserData:getBase():getLevel()
			if userLevel < self._branchData.need_level then
				-- 等级不满足
				local txt = string.format(Lang.get("chapter_branch_level_need"), self._branchData.need_level)
				G_Prompt:showTip(txt)
				return
			end
		end
		
		if self._breakUnvalidInfo then
			-- 突破相关的不符合限制条件
			print("突破相关的不符合限制条件")
			dump(self._breakUnvalidInfo,nil,100)
			G_SceneManager:showScene("team",self._breakUnvalidInfo.index,self._breakUnvalidInfo)
			return
		end

		if self._chapterEnter then
			self._chapterEnter(self._branchData)
		end
	end
end

function WorldChapterIcon:refresh()
	self:_resetStarInfo()
	self:_resetCloudInfo()
	self:_resetSword()
	self:_refreshDrops()
end

function WorldChapterIcon:_resetSword()
	if self._breakUnvalidInfo then
		self._nodeSword:setVisible(false)
		return
	end
	
	if self._nodeCloud:isVisible() or self._textCondition:isVisible() then
		self._nodeSword:setVisible(false)
		return
	end

	if ChapterDataHelper.isWorldChapterFinish(self._branchData) then
		self._nodeSword:setVisible(false)
		return
	end

	self._nodeSword:setVisible(true)
	self:_createSwordEffect()
end

function WorldChapterIcon:_createSwordEffect()
	if self._effectSwordFinish then
		-- 避免多次创建
		return
	end
	G_EffectGfxMgr:createUIPlayMovingGfx(self._nodeSword, "moving_shuangjian")
	self._effectSwordFinish = true
end

function WorldChapterIcon:isBranchIconUnlock()
	return not self._nodeCloud:isVisible()
end

function WorldChapterIcon:_refreshRedPoint()
	-- 精英关卡和普通关卡红点逻辑一致
	if self._nodeCloud:isVisible() then
		logWarn("[ 关卡尚未解锁，不用计算红点 ]")
		self._imgRedPoint:setVisible(false)
		return
	end

	-- logWarn("[ 关卡已经解锁，需要计算红点 ]")
	local RedPointHelper = require("app.data.RedPointHelper")
	local redPointVisible = RedPointHelper.WORLD_CHAPTER(self._branchData)
	self._imgRedPoint:setVisible(redPointVisible)
end

function WorldChapterIcon:setChapterIconTouchEnabled(enabled)
	self._canTouch = enabled
end

function WorldChapterIcon:isCloudVisible()
	return self._nodeCloud:isVisible()
end

function WorldChapterIcon:_refreshDrops()
	self._nodeGet:setVisible(false)
	if self._branchData.type == ChapterConst.CHAPTER_TYPE_ELITE then
		return 
	end
	
	if self._breakUnvalidInfo then
		return
	end
	
	if G_UserData:getBase():getLevel() < _dropLevelNeed then
		return
	end

	-- 关卡还未显示，不用计算
	if self._nodeCloud:isVisible() then
		return
	end

	local function callback()
		local dropHeroDatas = DropRewardHelper.getWorldChapterDropDatas(self._branchData.id)

		if #dropHeroDatas <= 0 then
			return
		end

		self._nodeGet:setVisible(true)
		if not self._dropNode then
			local ChapterDropNode = require("app.scene.view.chapter.ChapterDropNode")
			self._dropNode = ChapterDropNode.new(dropHeroDatas)
			self._nodeGet:addChild(self._dropNode)
		else
			self._dropNode:updateDropData(dropHeroDatas)
		end
	end

	if self._firstEnter then
		self._firstEnter = false

		local screenSize = G_ResolutionManager:getDesignCCSize()
		local curPosX = self._branchData.island_x
		local curPosY = self._branchData.island_y

		if
			math.abs(curPosX - self._initPos.posX) > (screenSize.width / 2 + 200) or
			math.abs(curPosY - self._initPos.posY) > (screenSize.height / 2 + 100)
			then
			local actions = {}
			actions[1] = cc.DelayTime:create(0.02)
			actions[2] =
			cc.CallFunc:create(
				function()
					callback()
				end
			)

			self:runAction(cc.Sequence:create(actions))
		else
			callback()
		end
	else
		callback()
	end
end

function WorldChapterIcon:_initCloudInfo()
	local cloudGroup = self._branchData.shelter_group
	print("WorldChapterIcon:_initCloudInfo group is "..cloudGroup)

	if self._shelterCfg and self._shelterCfg.group == cloudGroup then
		print("WorldChapterIcon:_initCloudInfo group same, name: "..self._branchData.type.."-"..self._branchData.chapter)
		for i, v in ipairs(self._cloudList or {}) do
			v:setAnimation("idle",true)
		end
		return
	end
	
	local WorldExploreShelter = require("app.config.world_explore_shelter")
	local newCfg = WorldExploreShelter.get(cloudGroup)
	if self._shelterCfg and self._shelterCfg.id_res == newCfg.id_res then
		print("WorldChapterIcon:_initCloudInfo res same, name: "..self._branchData.type.."-"..self._branchData.chapter)
		for i, v in ipairs(self._cloudList or {}) do
			v:setAnimation("idle",true)
		end
		return
	end
	
	self._shelterCfg = newCfg
	
	for i, v in ipairs(self._cloudList or {}) do
		v:setVisible(false)
	end

	local nodeSize = self._nodeCloud:getContentSize()
	self._cloudList = {}
	
	local spineSrc = Path.getEffectSpine(self._shelterCfg.id_res)
	local spineEffect = SpineNode.new(nil,nil,true)
	self._nodeCloud:addChild(spineEffect,100)
	-- [OFFLINE] PLAN FIX 10: Muat Spine awan secara sinkron (cache sudah disiapkan
	-- oleh WorldChapterView:_initCacheCloudSpine) agar _spine langsung siap saat
	-- _showCloudDisappear dipanggil pada frame yang sama.
	if spineEffect.setAssetSync then
		spineEffect:setAssetSync(spineSrc)
	end
	if not spineEffect._spine then
		spineEffect:setAsset(spineSrc)
	end
	spineEffect:setAnimation("idle",true)
	spineEffect:setPosition(nodeSize.width / 2 + self._shelterCfg.res_x, nodeSize.height / 2 + self._shelterCfg.res_y)
	spineEffect:setScale(self._shelterCfg.res_scale / 100)
	table.insert(self._cloudList, spineEffect)
end

function WorldChapterIcon:_showCloudDisappear()
	if not self._nodeCloud:isVisible() then
		G_SignalManager:dispatch(SignalConst.EVENT_CHAPTER_CLOUD_DISPEAR)
		return
	end

	if not self._cloudList or #self._cloudList <= 0 then
		self._nodeCloud:setVisible(false)
		self._imgName1:setVisible(true)
		self._imgName2:setVisible(true)
		self:_resetSword()
		G_SignalManager:dispatch(SignalConst.EVENT_CHAPTER_CLOUD_DISPEAR)
		return
	end

	local cloudHistory = G_StorageManager:loadUser("world_chapter_icon_cloud")
	cloudHistory = cloudHistory or {}
	cloudHistory["k_" .. self._branchData.id] = 1
	G_StorageManager:saveWithUser("world_chapter_icon_cloud", cloudHistory)

	local finished = false
	local function hideNodeCloud()
		if finished then
			return
		end
		finished = true
		if tolua and tolua.isnull and tolua.isnull(self) then
			G_SignalManager:dispatch(SignalConst.EVENT_CHAPTER_CLOUD_DISPEAR)
			return
		end
		if self._nodeCloud and not (tolua and tolua.isnull and tolua.isnull(self._nodeCloud)) then
			self._nodeCloud:stopAllActions()
			self._nodeCloud:setVisible(false)
		end
		if self._imgName1 and not (tolua and tolua.isnull and tolua.isnull(self._imgName1)) then
			self._imgName1:setVisible(true)
		end
		if self._imgName2 and not (tolua and tolua.isnull and tolua.isnull(self._imgName2)) then
			self._imgName2:setVisible(true)
		end

		self:_resetSword()
		G_SignalManager:dispatch(SignalConst.EVENT_CHAPTER_CLOUD_DISPEAR)
	end

	local hasAction = false
	for i, v in ipairs(self._cloudList) do
		local spineObj = (v.getSpine and v:getSpine()) or v._spine
		if spineObj then
			hasAction = true
			v:playAnimationOnceWithCallback("open", function()
				hideNodeCloud()
			end)
		end
	end

	if hasAction then
		-- Safety timeout 1.2 detik jika callback Spine signalComplet gagal terpanggil
		self._nodeCloud:stopAllActions()
		self._nodeCloud:runAction(cc.Sequence:create(
			cc.DelayTime:create(1.2),
			cc.CallFunc:create(hideNodeCloud)
		))
	else
		-- Spine belum siap / gagal dimuat -> buka awan langsung secara sinkron
		hideNodeCloud()
	end
end

return WorldChapterIcon
