--小红点帮助类
--该模块会关联所有data模块
local RedPointHelper = {}
local FunctionConst = require("app.const.FunctionConst")
local UserDataHelper = require("app.utils.UserDataHelper")
local HeroDataHelper = require("app.utils.data.HeroDataHelper")
local EquipDataHelper = require("app.utils.data.EquipDataHelper")
local BattlePassHelper = require("app.scene.view.battlePass.BattlePassHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local TeamViewHelper = require("app.scene.view.team.TeamViewHelper")
local SilkbagConst = require("app.const.SilkbagConst")
local HeroAscensionHelper = require("app.scene.view.heroTrainAscension.HeroAscensionHelper")
local ImmortalArtifactHelper = require("app.scene.view.immortalArtifact.ImmortalArtifactHelper")

local FunctionCheck = require("app.utils.logic.FunctionCheck")

function RedPointHelper.getMoudleTable(funcId)
	local funcName = FunctionConst.getFuncName(funcId)
	local retFunc = RedPointHelper["_" .. funcName]

	if retFunc ~= nil and type(retFunc) == "table" then
		return retFunc
	end
	return nil
end

--检测某个模块，小红点是否开启
function RedPointHelper.isModuleReach(functionId, params)
	-- body

	local isFunctionOpen = FunctionCheck.funcIsShow(functionId)
	if isFunctionOpen == false then
		return false
	end

	local isArrow = false
	local retValue = false
	local moudleTable = RedPointHelper.getMoudleTable(functionId)
	if moudleTable and moudleTable.mainRP then
		retValue, isArrow = moudleTable.mainRP(params)
	end
	return retValue, isArrow
end

--检测某个模块中小模块，小红点是否开启
function RedPointHelper.isModuleSubReach(functionId, key, params)
	-- body
	local isFunctionOpen = FunctionCheck.funcIsShow(functionId)
	if (isFunctionOpen == false) then
		return false
	end

	local moudleTable = RedPointHelper.getMoudleTable(functionId)
	if moudleTable and moudleTable[key] then
		return moudleTable[key](params)
	end

	return false
end

----------------------------------------------------------------------------------
----------------------------------------------------------------------------------
--RP是redPoint缩写

--福利红点
RedPointHelper._FUNC_WELFARE = {
	mainRP = function(params)
		return G_UserData:getWelfare():hasRedPoint(true)
	end,
	subActivity = function(actId)
		return G_UserData:getWelfare():hasRedPointForSubAct(actId)
	end
}

--主城皮肤红点
RedPointHelper._FUNC_MAIN_SKIN = {
	mainRP = function(params)
		return G_UserData:getMainSkin():hasRedPoint()
	end
}

--邮箱小红点逻辑
RedPointHelper._FUNC_MAIL = {
	--主界面红点,入口小红点
	mainRP = function(params)
		local redValue = G_UserData:getMails():hasRedPoint()
		return redValue
	end
}

RedPointHelper._FUNC_SUPREME_TREASURE = {
	mainRP = function(params)
		local redValue = G_UserData:getSupremeTreasure():hasRed()
		return redValue
	end,
	newRP = function(params)
		local redValue = G_UserData:getSupremeTreasure():hasNewTreasure()
		return redValue
	end
}

-- 灵虚红点
RedPointHelper._FUNC_MULTIDUNGEON = {
	-- 主入口红点
	mainRP = function(params)
		local result = G_UserData:getGroups():hasRedPoint()
		return result > 0
	end
}

--矿站战报
RedPointHelper._FUNC_MINE_CRAFT = {
	reportRP = function(params)
		local value = false
		-- G_UserData:getRedPoint():isMineNewReport()
		local count = 0
		-- G_UserData:getRedPoint():getCount(18)
		return value, count
	end,
	mainRP = function(params)
		local MineCraftHelper = require("app.scene.view.mineCraft.MineCraftHelper")
		return MineCraftHelper.isMineCraftRedPoint()
	end
}

RedPointHelper._FUNC_FAIRY_BATTLE = {
	mainRP = function(params)
		local redValue = function()
			return G_UserData:getFairBattle():isHomeEntranceMenuRedPoint()
		end
		return redValue
	end,
	awardRP = function(params)
		return G_UserData:getRedPoint():isFairFightDailyRewardPoint()
	end
}

RedPointHelper._FUNC_FAIR_BATTLE = {
	mainRP = function(params)
		return G_UserData:getFairBattle():isHomeEntranceMenuRedPoint() or 
                RedPointHelper.isModuleSubReach(FunctionConst.FUNC_FAIR_BATTLE, "starAwardRP") or 
                RedPointHelper.isModuleSubReach(FunctionConst.FUNC_FAIR_BATTLE, "shop")
	end,
	awardRP = function(params)
		return G_UserData:getRedPoint():isFairFightDailyRewardPoint()
	end,
    starAwardRP = function(params)
        local FairBattleHelper = require("app.scene.view.fairBattle.FairBattleHelper")
        return FairBattleHelper.isShowStarAwardRedPoint()
    end,
    shop = function()
        local ActivityShopHelper = require("app.scene.view.activityShop.ActivityShopHelper")
        local ShopConst = require("app.const.ShopConst")
        return ActivityShopHelper.hasRedPointByShopId(ShopConst.SHOP_FAIR_BATTLE_SHOP)
    end
}

--竞技场小红点逻辑
RedPointHelper._FUNC_ARENA = {
	--主界面红点,入口小红点
	mainRP = function(params)
		-- local redValue2 = function()
		-- 	return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARENA, "peekRP")
		-- end
		local redValue4 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARENA, "awardRP")
		end
		-- local redValueAtk = function()
		-- 	return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARENA, "atkTime")
		-- end
		-- dump(redValue4)
		-- local redValue6 = function()
		-- 	return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARENA, "arenaShop")
		-- end
		return redValue4() --or redValueAtk()
	end,
	atkTime = function(params)
		-- body
		local arenaData = G_UserData:getArenaData():getMyArenaData()
		if arenaData and arenaData.arenaCount then
			return arenaData.arenaCount > 0
		end
		return false
	end,
	atkRP = function(params)
		local redValue = G_UserData:getRedPoint():isArenaAtkReport()
		return redValue
	end,
	defRP = function(params)
		local redValue = G_UserData:getRedPoint():isArenaDefReport()
		return redValue
	end,
	peekRP = function(params)
		local redValue = G_UserData:getRedPoint():isArenaPeekReport()
		return redValue
	end,
	awardRP = function(params)
		-- local isFirst = G_UserData:getArenaData():getArenaFirstBattle()
		local redValue = G_UserData:getRedPoint():isArenaRewadPoint()
		return redValue --and isFirst ~= 1
	end,
	dailyRP = function(params)
		-- local ArenaHelper = require("app.scene.view.arena.ArenaHelper")
		-- local redValue = ArenaHelper.hasRedDailyReward()
		return false
	end,
	arenaShop = function(params)
		local ShopConst = require("app.const.ShopConst")
		local ShopDataHelper = require("app.utils.data.ShopDataHelper")
		local redValue = ShopDataHelper.hasRedPointShopId(ShopConst.ARENA_SHOP)
		return redValue
	end
}

--每日任务
RedPointHelper._FUNC_MISSION = {
	--主界面红点,入口小红点
	mainRP = function(params)
		local redValue1 = function()
			return G_UserData:getDailyMission():getNewAward()
		end
		local redValue2 = function()
			return BattlePassHelper.hasReward()
		end
		local redValue3 = function()
			local value1,value2 = BattlePassHelper.hasMissionReward()
			return value1 or value2
		end
		local redValue5 = function()
			return G_UserData:getGuildActive():hasRedPoint()
		end
		local redValue6 = function()
			local ActivityLimitHelper = require("app.scene.view.activityLimit.ActivityLimitHelper")
			return ActivityLimitHelper.hasQuickSignUpRed()
		end
		return redValue1() or redValue2() or redValue3() or redValue5() or redValue6()
	end,
	dailyRP = function(params)
		local redValue1 = G_UserData:getDailyMission():getNewAward()
		return redValue1
	end
}

RedPointHelper._FUNC_ACHIEVEMENT = {
	mainRP = function()
		local redValue1 = function()
			return G_UserData:getAchievement():hasTotalAward()
		end
		local redValue2 = function()
			return G_UserData:getAchievement():getNewAward()
		end
		-- logWarn("AchievementData:getNewAward " .. tostring(redValue))
		-- return redValue
		return redValue1() or redValue2()
	end,
	totalRP = function()
		local redValue = G_UserData:getAchievement():hasTotalAward()
		return redValue
	end,
	otherRP = function(params)
		local index = params
		print(index)
		local redValue = G_UserData:getAchievement():hasAnyAwardCanGet(index)
		return redValue
	end
}

RedPointHelper._FUNC_MORE = {
	mainRP = function()
		local MainUIHelper = require("app.scene.view.main.MainUIHelper")
		local moreList = MainUIHelper.getMainMoreList()

		for i, v in ipairs(moreList) do
			if RedPointHelper.isModuleReach(v.cfg.id) then
				logWarn("[ 更多中包含的 " .. v.cfg.id .. " 有红点，更多也要显示 ]")
				return true
			end
		end
		return false
	end,
	newRP = function()
		local MainUIHelper = require("app.scene.view.main.MainUIHelper")
		local moreList = MainUIHelper.getMainMoreList()

		for i, v in ipairs(moreList) do
			if RedPointHelper.isModuleSubReach(v.cfg.id, "newRP") then
				logWarn("[ 更多中包含的 " .. v.cfg.id .. " 有红点，更多也要显示 ]")
				return true
			end
		end
		return false
	end,
}

RedPointHelper._FUNC_OFFICIAL = {
	mainRP = function()
		local LogicCheckHelper = require("app.utils.LogicCheckHelper")
		local redValue = LogicCheckHelper.checkOfficialLevelUp()
		return redValue
	end
}

--充值icon
RedPointHelper._FUNC_RECHARGE = {
	mainRP = function()
		local redValue = G_UserData:getVip():hasVipGiftCanBuy()
		return redValue
	end
}

--酒馆功能小红点
RedPointHelper._FUNC_DRAW_HERO = {
	mainRP = function()
		--1.免费10次
		--2.特殊10次
		local TYPE_NORMAL = 1
		local TYPE_SPECIAL = 2

		local redValue1 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HENSHIN_ACTIVITY, "mainRP")
		-- local redValue1 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_DRAW_HERO, "pageRP", TYPE_NORMAL)
		local redValue2 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_DRAW_HERO, "pageRP", TYPE_SPECIAL)
		local redValue3 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_ACTIVITY, "mainRP")
		-- local hasFreeTimeGold = G_UserData:getRecruitData():hasFreeGoldCount()
		-- local hasFreeTime = G_UserData:getRecruitData():hasFreeNormalCount()
		-- local valueBox = G_UserData:getRecruitData():hasBoxToGet()
		-- local DataConst = require("app.const.DataConst")
		-- local hasToken1 = G_UserData:getItems():getItemNum(DataConst.ITEM_RECRUIT_TOKEN) > 0
		-- local hasToken2 = G_UserData:getItems():getItemNum(DataConst.ITEM_RECRUIT_GOLD_TOKEN) > 0
		-- print("_FUNC_DRAW_HERO " .. "redValue1 ".. redValue1 .."redValue2 "..redValue2)
		return redValue2 or redValue1 or redValue3
		-- hasFreeTime or hasFreeTimeGold or valueBox or hasToken1 or hasToken2
	end,
	pageRP = function(tabInex)
		local Recruit = require("app.config.recruit")
		local value1 = Recruit.get(tabInex).cost10_item_num
		local myCount = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, Recruit.get(tabInex).cost_item_id)
		local hasDrawCount = G_UserData:getRecruitData():getCountByType(2) or 0
		local totalCount = G_UserData:getRecruitData():getTotalCountByType(2)
		print("value1 " .. value1 .. "myCount " .. myCount)
		print("hasDrawCount " .. hasDrawCount .. "totalCount " .. totalCount)
		local DrawCardHelpr = require("app.scene.view.drawCard.DrawCardHelpr")
		return (value1 <= myCount and hasDrawCount < totalCount) or DrawCardHelpr.isHaveSpecialRedPoint()
	end
}

--阵容小红点逻辑
RedPointHelper._FUNC_TEAM = {
	mainRP = function()
		local redMount = function()
			local MountHelper = require("app.scene.view.mount.MountHelper")
			return MountHelper.hasMountDataUnEmbattle()
		end
		
		local redValue1 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_TEAM, "posRP")
		end
		local redValue2 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_TEAM, "reinforcementPosRP")
		end
		-- 偏将位可上阵红点
		local redSubstitute = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_SUBSTITUTE_GENERAL)
		end

		-- 偏将位命阶红点
		local redVicePos = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_TEAM, "vicePosRP")
		end

		local redValue = redMount() or redValue1() or redValue2() or redSubstitute() or redVicePos()
		
		local upArrow = false

		return redValue,upArrow
	end,
	posRP = function()
		local redValue = function()
			local TEAM_NUM = 6
			for pos = 1, TEAM_NUM do
				local red = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_TEAM, "teamHeroPosRP", pos)
				if red == true then
					return true
				end
			end
			local isHaveEmptyPos = HeroDataHelper.isHaveEmptyPos()
			local isHaveHeroNotInBattle = G_UserData:getHero():isHaveHeroNotInBattle()
			local isCanUp = isHaveEmptyPos and isHaveHeroNotInBattle
			if isCanUp then
				return true
			end
			return false
		end
		return redValue()
	end,
	vicePosRP = function()
		local viceHeroIds = G_UserData:getTeam():getVice_hero_ids()
		for i, heroId in pairs(viceHeroIds) do
			if heroId and heroId > 0 then
				local unitData = G_UserData:getHero():getUnitDataWithId(heroId)
				if unitData then
					local redLifeRank = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_LIFE_RANK, unitData)
					if redLifeRank then
						return true
					end
					
					--local param = {pos = i, unitData = unitData}
					--local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_INSTRUMENT, "posRP", param)
					--if redValue then
						
					--end
					local redValue1 = false
					local isActive = unitData:getInstrument_active()
					local InstrumentDataHelper = require("app.utils.data.InstrumentDataHelper")
					local insId, insBaseId = InstrumentDataHelper.getInstrumentIdByPos(i, unitData:getBase_id())
					redValue1 = isActive == 0 and insId and true or false
					if redValue1 then
						return true
					end
										
				end
			end
		end

		
		
		
		return false
	end,
	reinforcementEmptyRP = function()
		local isHaveEmptyReinforcementPos = HeroDataHelper.isHaveEmptyReinforcementPos()
		return isHaveEmptyReinforcementPos
	end,
	reinforcementPosRP = function()
		--援军位提示
		local battleCount = G_UserData:getTeam():getHeroCountInBattle()
		if battleCount < 6 then
			-- 上阵不足6人，肯定没有援军
			return false
		end
		local isHaveEmptyReinforcementPos = HeroDataHelper.isHaveEmptyReinforcementPos()
		if not isHaveEmptyReinforcementPos then
			-- 没有援军位
			return false
		end
		local isHaveActiveYokeHeroNotInBattle = G_UserData:getHero():isHaveHeroNotInBattle()
		return isHaveActiveYokeHeroNotInBattle
		--return battleCount >= 6 and isHaveEmptyReinforcementPos and isHaveActiveYokeHeroNotInBattle
		-- return false
	end,
	teamHeroPosRP = function(pos)
		--local FunctionCheck = require("app.utils.logic.FunctionCheck")
		--local isFucOpen = FunctionCheck.funcIsOpened(FunctionConst["FUNC_TEAM_SLOT" .. pos])
		--if not isFucOpen then
			--return false
		--end
		local TeamDataHelper = require("app.utils.data.TeamDataHelper")
		local isFucOpen = TeamDataHelper.isTeamSlotOpen(pos)
		if not isFucOpen then
			return false
		end

		local isCanChange = false
		local red = false
		local redValue1 = false
		local heroId = G_UserData:getTeam():getHeroIdWithPos(pos)
		--local emptyPos = TeamViewHelper.findNextEmptyPos()

		if heroId and heroId ~= 0 then
			local unitData = G_UserData:getHero():getUnitDataWithId(heroId)
			if not unitData then
				return false
			end
			local isBetterColor = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HERO_CHANGE, "betterColorRP", unitData)
			if isBetterColor then
				return true
			end
			--upgrade
			local redUpgrade = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_TRAIN_TYPE1, unitData)
			if redUpgrade then
				return true
			end
			--break
			local redBreak = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_TRAIN_TYPE2, unitData)
			if redBreak then
				return true
			end
			
			--jinbreak
			local redJinBreak = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_GOLD_TRAIN_TYPE2, unitData)
			if redJinBreak then
				return true
			end
			
			local redLifeRank = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_LIFE_RANK, unitData)
			if redLifeRank then
				return true
			end
			
			local redUnion = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_UNION_SPECIAL, unitData)
			if redUnion then
				return true
			end
			
			local redRecy  = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_RECYCLING, unitData)
			if redRecy then
				return true
			end
			
			local unionHeroId = unitData:getRedHeroBaseID()
			if unionHeroId > 0 then
				local uionUnit = G_UserData:getHero():getUnitDataWithBaseId(unionHeroId)
				if uionUnit then
					if uionUnit:isHeroJin() then
						if HeroDataHelper.isHeroLifeRankUp(uionUnit) and not uionUnit:isRedUpGold() then
							return true
						end
					else
						local redStar1 = HeroDataHelper.isPromptHeroSkillLevelUp(uionUnit)-- RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_TRAIN_TYPE3, uionUnit)
						if redStar1 then
							return true
						end
					end
					
				end
			end
			
			--升星
			local redStar = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_TRAIN_TYPE3, unitData)
			if redStar then
				return true 
			end
			--破境
			local redAscen = RedPointHelper.isModuleReach(FunctionConst.FUNC_ASCENSION, unitData)
			if redAscen then
				return true
			end
			--装备
			for j = 1, 4 do
				local redValue3 = EquipDataHelper.isEquipIconHasRed(pos, j)
				if redValue3 then
					return true
				end
			end

			local redValue = RedPointHelper.isModuleReach(FunctionConst.FUNC_SILKBAG, pos)
			if redValue == true then
				return redValue
			end
			--信物红点
			local redValueKeep = RedPointHelper.isModuleReach(FunctionConst.FUNC_KEEPSAKE, unitData)
			if redValueKeep == true then
				return redValueKeep
			end
            
            --战魂
            local redValueSoulCard = RedPointHelper.isModuleReach(FunctionConst.FUNC_SOULCARD_INFO, unitData)
			if redValueSoulCard == true then
				return redValueSoulCard
			end

			local redValue = G_UserData:getTeam():getRedPoint(FunctionConst.FUNC_INSTRUMENT, pos, unitData)
			if redValue == true then
				return redValue
			end

			if unitData:isLeader() then
				local redValueAvatar = RedPointHelper.isModuleReach(FunctionConst.FUNC_HENSHIN)
				if redValueAvatar then
					return true
				end
			end

			local redAwaken = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_AWAKEN, unitData)
			if redAwaken then
				return true
			end

			local redSkin = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_SKIN, unitData)
			if redSkin then
				return true
			end
			
			local redSoulWear = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SOUL,"wearRP", pos)
			if redSoulWear then
				return true
			end
			local redSoulBless = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SOUL,"blessRP", pos)
			if redSoulBless then
				return true
			end
			
			local redSoulMerge = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SOUL,"coreSoulMerge", pos)
			if redSoulMerge then
				return true
			end
			
			local MountHelper = require("app.scene.view.mount.MountHelper")
			local redMountUnion = MountHelper.isUnionMountPos(pos)
			if redMountUnion then
				return true
			end
			
			local JinHelper = require("app.scene.view.heroJin.HeroJinHelper")
			local bondRed = JinHelper.isBoundRed(unitData)
			if bondRed then
				return true
			end
			
			local godDemonSkillRed = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_LIFE_RANK_SPECIAL, unitData)
			if godDemonSkillRed then
				return true
			end
			
			local redUpGoldRed = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_RED_TO_GOLD, unitData)
			if redUpGoldRed then
				return true
			end

			-- 偏将命阶红点（复用金将命阶规则）
			if unitData:isSubstitute() then
				local redSubstLifeRank = RedPointHelper.isModuleReach(FunctionConst.FUNC_HERO_LIFE_RANK, unitData)
				if redSubstLifeRank then
					return true
				end
			end

			
			return false
		else
			local PopupChooseHeroHelper = require("app.ui.popup.PopupChooseHeroHelper")
			local isNoHero = PopupChooseHeroHelper.checkIsEmpty(PopupChooseHeroHelper.FROM_TYPE1)
			redValue1 = isFucOpen and not isNoHero
			if redValue1 then
				return true
			end
			return false
		end
	end
}

RedPointHelper._FUNC_SOUL = {
	
	mainRP = function()
		
		local SoulHelper = require("app.scene.view.hero.heroSoul.HeroSoulHelper")
		local MergeHelper = require("app.scene.view.hero.heroSoulMerge.HeroSoulMergeHelper")
		for i = 1, 6 do
			local redWear = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SOUL,"wearRP", i)
			if redWear then
				return true
			end

			local redBless = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SOUL,"blessRP", i)
			if redBless then
				return true
			end

			local redAwaken = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SOUL,"soulAwaken", i)
			if redAwaken then
				return true
			end
			
			local redAwakenStar = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SOUL,"soulAwakenStar", i)
			if redAwakenStar then
				return true
			end
		end
		
		local redSoulMerge = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SOUL,"coreSoulMerge")
		if redSoulMerge then
			return true
		end
		
		return false

	end,

	wearRP = function(pos)
		--主神魂
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_SOUL)
		if not isOpen then
			return false
		end
		local SoulHelper = require("app.scene.view.hero.heroSoul.HeroSoulHelper")

		local soulEmpty = SoulHelper.isSideEmptyAndCanUp(pos) or SoulHelper.isCoreEmptyAndCanUp(pos)
		if soulEmpty then
			return true
		end

		local redValue = SoulHelper.isSoulCoreCanLvUpWithPos(pos)
		if redValue then
			return true
		end

		local MergeHelper = require("app.scene.view.hero.heroSoulMerge.HeroSoulMergeHelper")
		local redMerge = MergeHelper.hasCanMergeRed()
		if redMerge then
			return true
		end
	end,

	blessRP = function(pos)
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_SOUL)
		if not isOpen then
			return false
		end
		local SoulHelper = require("app.scene.view.hero.heroSoul.HeroSoulHelper")
		local HeroSoulConst = require("app.const.HeroSoulConst")
		local isUnlock = SoulHelper.getSoulBlessState() == HeroSoulConst.BLESS_STATE.UNLOCK
		if not isUnlock then
			return false
		end
		--主神魂
		local soulEmpty = SoulHelper.isCoreEmptyAndCanUp(pos)
		if soulEmpty then
			return true
		end
		-- local redValue = SoulHelper.isSoulCoreCanLvUpWithPos(pos)
		-- if redValue then
		-- 	return true
		-- end
	
		--左右护佑神魂
		for i = 1, 2 do
			if SoulHelper.isBlessSoulCanLvUpWithPosAndSlot(pos, i) or SoulHelper.isBlessSoulEmptyAndCanUp(pos, i) then
				return true
			end
		end
		return false
	end,
	
	coreSoulMerge = function(pos)
		local GoldSoulMergeHelper = require("app.scene.view.hero.goldSoulMerge.GoldSoulMergeHelper")
		return GoldSoulMergeHelper.isCoreSoulMergeRed()
	end,
	
	soulAwaken = function(pos)
		local HeroSoulHelper = require("app.scene.view.hero.heroSoul.HeroSoulHelper")
		return HeroSoulHelper.isSideCanAwaken(pos)
	end,
	
	soulAwakenStar = function(pos)
		local HeroSoulHelper = require("app.scene.view.hero.heroSoul.HeroSoulHelper")
		return HeroSoulHelper.isSideCanAwakenStar(pos)
	end
}

RedPointHelper._FUNC_HERO_AWAKEN = {
	mainRP = function(heroUnitData)
		--local FunctionCheck = require("app.utils.logic.FunctionCheck")
		--local isOpen = FunctionCheck.funcIsOpened(FunctionConst.FUNC_HERO_AWAKEN)
		--if not isOpen then
			--return false
		--end
		
		--local config = heroUnitData:getConfig()
		--if config.awaken_open == 0 then
			--return false
		--end
		local HeroAwakenHelper = require("app.scene.view.heroAwaken.HeroAwakenHelper")
		local isOpen = HeroAwakenHelper.heroIsOpenAwaken(heroUnitData)
		if not isOpen then
			return false
		end
		
		local config = heroUnitData:getConfig()
		local maxLevel = config.awaken_max
		local awakenLevel = heroUnitData:getAwaken_level()
		if awakenLevel >= maxLevel then
			return false
		end
		
		local isOpenAwakenBySer = HeroAwakenHelper.heroIsOpenAwakenByServer(heroUnitData:getBase_id())
		if isOpenAwakenBySer then
			return true
		end

		if heroUnitData:getConfig().is_limited == 1 then
			local red = HeroAwakenHelper.isHeroAwakenRed2(heroUnitData)
			if red then
				return true
			end
		else
			local awakenId = config.awaken_id
			local nextlevel = awakenLevel + 1
			local costCfg = require("app.config.hero_awaken_level").get(awakenId, nextlevel)
			--assert(costCfg, "can not found cfg in hero_awaken_level by id=" .. awakenId .. " level=" .. nextlevel)
			if costCfg and heroUnitData:getLevel() < costCfg.level_limit then
				return false
			end
			--local HeroAwakenHelper = require("app.scene.view.heroAwaken.HeroAwakenHelper")
			--local costList = HeroAwakenHelper.getHeroAwakenCost(heroUnitData)

			if nextlevel >= maxLevel then
				nextlevel = maxLevel
			end

			local HeroDataHelper = require("app.utils.data.HeroDataHelper")
			local costList = HeroDataHelper.cacheAwakeCosts[awakenId.."-"..nextlevel] or {}

			local redValue = true
			for i = 1, #costList do
				local haveNum = UserDataHelper.getNumByTypeAndValue(costList[i].type,costList[i].value)
				if haveNum < costList[i].size then
					redValue = false
					break
				end
			end
			return redValue
		end
	end
}

RedPointHelper._FUNC_HERO_SKIN = {
	mainRP = function(heroUnitData)
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HERO_SKIN)
		if not isOpen then
			return false
		end
		local redValue = G_UserData:getHeroSkin():isHaveSkinNotEquiped(heroUnitData:getBase_id())
		return redValue
	end
}

RedPointHelper._FUNC_KEEPSAKE = {
	mainRP = function(heroUnitData)
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_KEEPSAKE)
		if not isOpen then
			return false
		end
		if not heroUnitData:isInBattle() then
			return false
		end
		local KeepSakeUIHelper = require("app.scene.view.keepSake.KeepSakeUIHelper")
		local AwakenHelper = require("app.scene.view.keepSake.keepSakeAwaken.KeepSakeAwakenHelper")
		local keepInfo = heroUnitData:getKeepsake()
		local pos = keepInfo.equip_pos or "0-0-0-0"
		local posS = string.split(pos, "-")
		local redValue = false
		for i = 1, #posS do
			local id = tonumber(posS[i])
			if id == 0 then
				local havePos = G_UserData:getKeepSake():haveKeepSakeByPos(i)
				if havePos then
					redValue = true
				end
			else
				local keepsakeUnit = G_UserData:getKeepSake():getUnitDataById(id)
				if AwakenHelper.isSakeAwaken(keepsakeUnit) then
					return true
				end
				--if KeepSakeUIHelper.keepSakeCanLvUp(keepsakeUnit) then
				--	return true
				--end
			end
		end
		local canEquip = KeepSakeUIHelper.heroCanEquipKeepSake(heroUnitData)
		if canEquip then
			return redValue
		else
			local FavorDegreeViewHelper = require("app.scene.view.favorDegree.FavorDegreeViewHelper")
			local totalExp = G_UserData:getItems():getTotalFavorExp()
			local curExp = FavorDegreeViewHelper.getHeroLevelUnLockKeepSakeExp(heroUnitData)
			return redValue and totalExp >= curExp
		end
		return false
	end,
	upArrow = function(heroUnitData)
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_KEEPSAKE)
		if not isOpen then
			return false
		end
		if not heroUnitData:isInBattle() then
			return false
		end
		local KeepSakeUIHelper = require("app.scene.view.keepSake.KeepSakeUIHelper")
		local keepInfo = heroUnitData:getKeepsake()
		local pos = keepInfo.equip_pos or "0-0-0-0"
		local posS = string.split(pos, "-")
		local redValue = false
		for i = 1, #posS do
			local id = tonumber(posS[i])
			if id == 0 then
			else
				local keepsakeUnit = G_UserData:getKeepSake():getUnitDataById(id)
				if KeepSakeUIHelper.keepSakeCanLvUp(keepsakeUnit) then
					return true
				end
			end
		end
		return false
	end
}

RedPointHelper._FUNC_KEEPSAKE_AWAKE = {
	
	mainRP = function(heroUnitData)
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_KEEPSAKE_AWAKE)
		if not isOpen then
			return false
		end
		if not heroUnitData or not heroUnitData:isInBattle() then
			return false
		end
		local AwakenHelper = require("app.scene.view.keepSake.keepSakeAwaken.KeepSakeAwakenHelper")
		local keepInfo = heroUnitData:getKeepsake()
		local pos = keepInfo.equip_pos or "0-0-0-0"
		local posS = string.split(pos, "-")

		for i = 1, #posS do
			local id = tonumber(posS[i])
			if id > 0 then
				local keepsakeUnit = G_UserData:getKeepSake():getUnitDataById(id)
				if AwakenHelper.isSakeAwaken(keepsakeUnit) then
					return true
				end

			end
		end
		return false
	end
}

RedPointHelper._FUNC_SOULCARD_INFO = {
	mainRP = function(heroUnitData)
		if heroUnitData:isOnVicePos() then
			return false
		end
		local isSoulCardOpen = FunctionCheck.funcIsOpened(FunctionConst.FUNC_SOULCARD_INFO)
        if not isSoulCardOpen then
            return false
        end
        local SoulCardHelper = require("app.scene.view.keepSake.keepSakeSoulCard.SoulCardHelper")
        return SoulCardHelper.hasSoulCardRedPoint(heroUnitData)
	end
}

--一件强化红点
RedPointHelper._FUNC_EQUIP_STRENG_ONEKEY = {
	mainRP = function(curPos)
	end,
	oneKeyEquipRP = function(curPos)
		local emptySlots = TeamViewHelper.getHeroEmptyEquipSlot(curPos)
		local isOneKeyEquip = false
		if #emptySlots > 0 then
			local bests = G_UserData:getEquipment():getBestBySlots(emptySlots)
			isOneKeyEquip = table.nums(bests) > 0
		else
			local bests = G_UserData:getEquipment():getBestsByPos(curPos)
			isOneKeyEquip = table.nums(bests) > 0
		end
		
		if not isOneKeyEquip then
			local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIP_TRAIN_TYPE1, "mainRP",curPos)
			isOneKeyEquip = redValue
		end
			
		return isOneKeyEquip
	end,
	arrowRP = function(curPos)
		local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIP_STRENG_ONEKEY, "oneKeyEquipRP", curPos)
		if not redValue then
			local value = EquipDataHelper.getOneKeyStrengNextLevelCost(curPos)
			return value == 0
		end
		return false
	end
}

--武将更换小红点
RedPointHelper._FUNC_HERO_CHANGE = {
	mainRP = function(heroUnitData)
		local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HERO_CHANGE, "betterColorRP", heroUnitData)

		return redValue
	end,
	betterColorRP = function(heroUnitData) --有品质更好的武将
		if heroUnitData:isLeader() then
			return false
		end
		local isPrompt, isLowRed = HeroDataHelper.isPromptHeroBetterColor(heroUnitData)
		if isPrompt == false then
			return false
		end
		if G_UserData:getUserSetting():isExistNewRedHero() == 1 then
			return true
		else
			return isLowRed
		end
	end
}

--装备小红点
RedPointHelper._FUNC_EQUIP = {
	mainRP = function()
		local heroIds = G_UserData:getTeam():getHeroIds()
		for i, heroId in ipairs(heroIds) do
			if heroId > 0 then
				local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIP, "posRP", i)
				if redValue then
					return true
				end
			end
		end
		return false
	end,
	slotRP = function(param)
		if not param or not param.noCheckFunc then
			if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_EQUIP) then
				return false
			end
		end
		
		local pos = param.pos
		local slot = param.slot
		local isEmtpy = G_UserData:getBattleResource():isHaveEmptyEquipPos(pos, slot)
		if isEmtpy then
			local isHave = G_UserData:getEquipment():isHaveEquipmentNotInPos(slot)

			return isHave
		else
			local isBetter = G_UserData:getEquipment():isHaveBetterEquip(pos, slot)
			return isBetter
		end
	end,
	posRP = function(pos) --没装备时的检测
		if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_EQUIP) then
			return false
		end
		for i = 1, 4 do
			local param = {pos = pos, slot = i,noCheckFunc = true}
			local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIP, "slotRP", param)
			if redValue then
				return true
			end
		end
		return false
	end
}

--法宝小红点
RedPointHelper._FUNC_INSTRUMENT = {
	mainRP = function()
		local heroIds = G_UserData:getTeam():getHeroIds()
		for i, heroId in ipairs(heroIds) do
			if heroId > 0 then
				local unitData = G_UserData:getHero():getUnitDataWithId(heroId)
				local heroBaseId = unitData:getBase_id()
				local param = {pos = i, unitData = unitData}
				local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_INSTRUMENT, "posRP", param)
				if redValue then
					return true
				end
			end
		end
		return false
	end,
	posRP = function(param)
		local pos = param.pos
		local unitData = param.unitData
		--1.未装备法宝且有法宝可装备
		local redValue1 = false
		local isActive = unitData:getInstrument_active()
		local InstrumentDataHelper = require("app.utils.data.InstrumentDataHelper")
		local insId, insBaseId = InstrumentDataHelper.getInstrumentIdByPos(pos, unitData:getBase_id())
		redValue1 = isActive == 0 and insId and true or false
		--2.可进阶
		local redValue2 = isActive == 1 and RedPointHelper.isModuleReach(FunctionConst.FUNC_INSTRUMENT_TRAIN_TYPE1, unitData)

		--3.可升品
		local redValue3 = isActive == 1 and RedPointHelper.isModuleReach(FunctionConst.FUNC_INSTRUMENT_BREAK, unitData)

		--4 灵纹
		local redValue4 = isActive == 1 and RedPointHelper.isModuleReach(FunctionConst.FUNC_INSTRUMENT_EQUIPMENT, unitData)

		--5.可升金
		local redValue5 = isActive == 1 and RedPointHelper.isModuleReach(FunctionConst.FUNC_INSTRUMENT_GILD, unitData)

		return redValue1 or redValue2 or redValue3 or redValue4 or redValue5
	end
}

--战马小红点
RedPointHelper._FUNC_HORSE = {
	mainRP = function()
		local reach1 = RedPointHelper.isModuleReach(FunctionConst.FUNC_HORSE_LIST)
		local reach3 = not require("app.scene.view.horseRace.HorseRaceHelper").isRewardFull()
		local reach4 = RedPointHelper.isModuleReach(FunctionConst.FUNC_HORSE_BOOK) --是否有图鉴可以激活
		return reach1 or reach3 or reach4
	end,
	slotRP = function(param)
		local pos = param.pos
		local slot = param.slot
		local heroBaseId = param.heroBaseId
		local isEmtpy = G_UserData:getBattleResource():isHaveEmptyHorsePos(pos, slot)
		if isEmtpy then
			local isHave = G_UserData:getHorse():isHaveHorseNotInPos(heroBaseId)
			return isHave
		else
			local isBetter = G_UserData:getHorse():isHaveBetterHorse(pos, heroBaseId)

			if param.notCheckEquip then
				return isBetter
			else
				local horseId = G_UserData:getBattleResource():getResourceId(pos, HorseConst.FLAG, 1)
				local hasEquip = G_UserData:getHorseEquipment():isHaveHorseEquipRP(horseId)
				return isBetter or hasEquip
			end
		end
	end,
	posRP = function(param)
		local pos = param.pos
		local heroBaseId = param.heroBaseId
		local temp = {pos = pos, slot = 1, heroBaseId = heroBaseId}
		local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HORSE, "slotRP", temp)
		if redValue then
			return true
		end
		return false
	end
}

-- --战马装备小红点
RedPointHelper._FUNC_HORSE_EQUIP = {
	slotRP = function(param)
		local result = G_UserData:getHorseEquipment():isHorseEquipRP(param)
		return result
	end
}

--神兽升级小红点
RedPointHelper._FUNC_PET_TRAIN_TYPE1 = {
	mainRP = function(petUnit)
		local redValue = UserDataHelper.isPromptPetUpgrade(petUnit)
		return redValue
	end
}

--神兽升星小红点
RedPointHelper._FUNC_PET_TRAIN_TYPE2 = {
	mainRP = function(petUnit)
		local redValue = UserDataHelper.isPromptPetBreak(petUnit)
		return redValue
	end
}

--武将升级小红点
RedPointHelper._FUNC_HERO_TRAIN_TYPE1 = {
	mainRP = function(heroUnitData)
		if heroUnitData:isLeader() then
			return false
		end
		local redValue = heroUnitData:isInBattle() and HeroDataHelper.isPromptHeroUpgrade(heroUnitData) and not heroUnitData:isOnVicePos()
		return redValue
	end
}

--武将突破小红点
RedPointHelper._FUNC_HERO_TRAIN_TYPE2 = {
	mainRP = function(heroUnitData)
		local redValue = not heroUnitData:isSpecialHeroJin() and heroUnitData:isInBattle() and HeroDataHelper.isPromptHeroBreak(heroUnitData)
		return redValue
	end
}

--金将突破小红点
RedPointHelper._FUNC_HERO_GOLD_TRAIN_TYPE2 = {
	mainRP = function(heroUnitData)
		local redValue = heroUnitData:isHeroJin() and heroUnitData:isInBattle() and HeroDataHelper.isPromptHeroJinBreak(heroUnitData)
		return redValue
	end
}

--金将命阶小红点
RedPointHelper._FUNC_HERO_LIFE_RANK = { 
	mainRP = function(heroUnitData)

		local redValue = heroUnitData:isHeroJin() and not heroUnitData:isGodDemon() and heroUnitData:isInBattle() and HeroDataHelper.isHeroLifeRankUp(heroUnitData)
		return redValue
	end
}

--金将进阶
RedPointHelper._FUNC_HERO_RECYCLING = {
	mainRP = function(heroUnitData)
		local JinHelper = require("app.scene.view.heroJin.HeroJinHelper")
		local redValue = heroUnitData:isHeroJin() and heroUnitData:isInBattle() and JinHelper.isHeroRecyPointRed(heroUnitData)
		return redValue
	end
}
--偏将有链接神将
RedPointHelper._FUNC_HERO_RECYCLING = {
	mainRP = function(heroUnitData)
		local JinHelper = require("app.scene.view.heroJin.HeroJinHelper")
		local redValue = heroUnitData:isHeroJin() and heroUnitData:isInBattle() and JinHelper.isHeroRecyPointRed(heroUnitData)
		return redValue
	end
}
--偏将位可上阵红点（阵容入口icon和偏将槽位）
RedPointHelper._FUNC_SUBSTITUTE_GENERAL = {
	mainRP = function()
		local LogicCheckHelper = require("app.utils.LogicCheckHelper")
		local FunctionConst = require("app.const.FunctionConst")
		-- 功能未开启
		if not LogicCheckHelper.funcIsShow(FunctionConst.FUNC_SUBSTITUTE_GENERAL) then
			return false
		end
		-- 无开放的偏将位
		local viceSlots = G_UserData:getTeam():getUnlockViceSlots()
		if not viceSlots or viceSlots <= 0 then
			return false
		end
		-- 有未上阵偏将 → 红点
		local heroList = G_UserData:getHero():getAllHeros()
		for _, heroData in pairs(heroList) do
			if heroData:isSubstitute() and not heroData:isInBattle() then
				return true
			end
		end
		
		local hasLink = TeamViewHelper.isHaveLinkHeroJin()
		if hasLink then
			local viceHeroIds = G_UserData:getTeam():getVice_hero_ids()
			for _, heroId in pairs(viceHeroIds) do
				if heroId and heroId > 0 then
					local unitData = G_UserData:getHero():getUnitDataWithId(heroId)
					if unitData  then
						if unitData:isOnVicePos() and not unitData:isViceHeroLink() then
							return true
						end
					end
				end
			end
		end
		
		return false
	end
}

--金将连携小红点
RedPointHelper._FUNC_HERO_UNION_SPECIAL = {
	mainRP = function(heroUnitData)
		local HeroJinHelper = require("app.scene.view.heroJin.HeroJinHelper")
		local redValue = heroUnitData:isHeroJin() and heroUnitData:isInBattle() and HeroJinHelper.isHeroJinUnion(heroUnitData)
		return redValue
	end
}

--武将修炼小红点
RedPointHelper._FUNC_HERO_TRAIN_TYPE3 = {
	mainRP = function(heroUnitData)
		local redValue = not heroUnitData:isHeroJin() and heroUnitData:isInBattle() and HeroDataHelper.isPromptHeroSkillLevelUp(heroUnitData)

		return redValue
	end
}

--武将界限小红点
RedPointHelper._FUNC_HERO_TRAIN_TYPE4 = {
	mainRP = function(heroUnitData)
		if FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HERO_TRAIN_TYPE4) == false then
			return false
		end
		local redValue = false -- UserDataHelper.isPromptHeroLimit(heroUnitData)
		return redValue
	end
}

--破境
RedPointHelper._FUNC_ASCENSION = {
	mainRP = function(heroUnitData)
		local redValue = HeroAscensionHelper.isAscensionRed(heroUnitData)
		return redValue
	end
}

--命魂
RedPointHelper._FUNC_HERO_LIFE_RANK_SPECIAL = {
	mainRP = function(heroUnitData)
		local JinHelper = require("app.scene.view.heroJin.HeroJinHelper")
		local redValue = heroUnitData:isGodDemon() and heroUnitData:isInBattle() and JinHelper.isGodDemonSkillRed(heroUnitData)
		return redValue
	end
}

--升金
RedPointHelper._FUNC_HERO_RED_TO_GOLD = {
	
	mainRP = function(heroUnitData)
		local JinHelper = require("app.scene.view.heroJin.HeroJinHelper")
		local redValue =  heroUnitData:isInBattle() and JinHelper.isUpGoldRed(heroUnitData)
		return redValue
	end
	
}


RedPointHelper._FUNC_SPRING_FESTIVAL = {
	mainRP = function()
		local _func_ids = {
			FunctionConst.FUNC_SPRING_FESTIVAL_RAIN,
			FunctionConst.FUNC_SPRING_FESTIVAL_LUCK,
			FunctionConst.FUNC_SPRING_FESTIVAL_TASK,
			FunctionConst.FUNC_SPRING_FESTIVAL_COUPLET,
			FunctionConst.FUNC_SPRING_FESTIVAL_GAME,
			FunctionConst.FUNC_SPRING_FESTIVAL_MONOPOLY,
			FunctionConst.FUNC_SPRING_FESTIVAL_SHOP,
			FunctionConst.FUNC_HORSE_YEAR_TASK,
			FunctionConst.FUNC_HORSE_YEAR_MONSTER,
			FunctionConst.FUNC_HORSE_YEAR_SHOP,
			FunctionConst.FUNC_HORSE_YEAR_MONOPOLY,
			FunctionConst.FUNC_HORSE_YEAR_GIFT,
			FunctionConst.FUNC_HORSE_YEAR_ESCAPE,
			FunctionConst.FUNC_HORSE_YEAR_SIGN,
			FunctionConst.FUNC_LIAR_BAR,
		}
		for _, func_id in ipairs(_func_ids) do
			local has_red = G_UserData:getSpringFestival():hasRedPoint(func_id)
			if has_red then
				return true
			end
		end
		return false
	end
}


--装备强化小红点
RedPointHelper._FUNC_EQUIP_TRAIN_TYPE1 = {
	mainRP = function(pos)
		for i = 1, 4 do
			local equipId = G_UserData:getBattleResource():getResourceId(pos, 1, i)
			if equipId then
				local equipUnitData = G_UserData:getEquipment():getEquipmentDataWithId(equipId)
				local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIP_TRAIN_TYPE1, "slotRP", equipUnitData)
				if redValue then
					return true
				end
			end
		end
		return false
	end,
	slotRP = function(equipUnitData)
		local redValue = EquipDataHelper.isPromptEquipStrengthen(equipUnitData)
		return redValue
	end
}

RedPointHelper._FUNC_EQUIP_TRAIN_TYPE3 = {
	mainRP = function(pos)
		for i = 1, 4 do
			local equipId = G_UserData:getBattleResource():getResourceId(pos, 1, i)
			if equipId then
				local EquipTrainHelper = require("app.scene.view.equipTrain.EquipTrainHelper")
				local redValue = EquipTrainHelper.needJadeRedPoint(equipId)
				if redValue then
					return true
				end
			end
		end
		return false
	end
}

--装备精炼小红点
RedPointHelper._FUNC_EQUIP_TRAIN_TYPE2 = {
	mainRP = function(pos)
		for i = 1, 4 do
			local equipId = G_UserData:getBattleResource():getResourceId(pos, 1, i)
			if equipId then
				local equipUnitData = G_UserData:getEquipment():getEquipmentDataWithId(equipId)
				local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIP_TRAIN_TYPE2, "slotRP", equipUnitData)
				if redValue then
					return true
				end
			end
		end
	end,
	slotRP = function(equipUnitData)
		local redValue = EquipDataHelper.isPromptEquipRefine(equipUnitData)
		return redValue
	end
}


--装备觉醒小红点
RedPointHelper._FUNC_EQUIP_AWAKEN = {
	mainRP = function(pos)
		for i = 1, 4 do
			local equipId = G_UserData:getBattleResource():getResourceId(pos, 1, i)
			if equipId then
				local equipUnitData = G_UserData:getEquipment():getEquipmentDataWithId(equipId)
				local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIP_AWAKEN, "slotRP", equipUnitData)
				if redValue then
					return true
				end
			end
		end
	end,
	slotRP = function(equipUnitData)

		local EquipAwakenHelper = require("app.scene.view.equipAwaken.EquipAwakenHelper")
		local red = EquipAwakenHelper.getEquipAwakenRed(equipUnitData)
		return red
	end
}

--装备进阶小红点
RedPointHelper._FUNC_EQUIP_ADVANCED = {
	mainRP = function(pos)
		for i = 1, 4 do
			local equipId = G_UserData:getBattleResource():getResourceId(pos, 1, i)
			if equipId then
				local equipUnitData = G_UserData:getEquipment():getEquipmentDataWithId(equipId)
				local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIP_ADVANCED, "slotRP", equipUnitData)
				if redValue then
					return true
				end
			end
		end
	end,
	slotRP = function(equipUnitData)
		local EquipUpJinHelper = require("app.scene.view.equipTrain.equipUpJin.EquipUpJinHelper")
		local red = EquipUpJinHelper.isEquipCanUp(equipUnitData)
		return red
	end
}

RedPointHelper._FUNC_EQUIP_IMPRINT = {
	
	mainRP = function(pos)
		for i = 1, 4 do
			local equipId = G_UserData:getBattleResource():getResourceId(pos, 1, i)
			if equipId then
				local equipUnitData = G_UserData:getEquipment():getEquipmentDataWithId(equipId)
				local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIP_IMPRINT, "slotRP", equipUnitData)
				if redValue then
					return true
				end
			end
		end
	end,
	slotRP = function(equipUnitData)
		local imprintHelper = require("app.scene.view.equipTrain.equipImprint.EquipImprintHelper")
		local red = imprintHelper.hasImprintRed(equipUnitData)
		return red
	end
	
}

RedPointHelper._FUNC_EQUIP_GOLDEN_MAP = {

	mainRP = function()
		return  G_UserData:getRedPoint():isEquipJinPu()
	end
}

--神兵进阶小红点
RedPointHelper._FUNC_INSTRUMENT_TRAIN_TYPE1 = {
	mainRP = function(unitData)
		local InstrumentDataHelper = require("app.utils.data.InstrumentDataHelper")
		local redValue = InstrumentDataHelper.isPromptInstrumentAdvance(unitData) and true or false
		return redValue
	end
}

--神兵突界小红点
RedPointHelper._FUNC_INSTRUMENT_TRAIN_TYPE2 = {
	mainRP = function(pos)
		for i = 1, 1 do
			local instrumentId = G_UserData:getBattleResource():getResourceId(pos, 3, i)
			if instrumentId then
				local instrumentUnitData = G_UserData:getInstrument():getInstrumentDataWithId(instrumentId)
				local redValue =
					RedPointHelper.isModuleSubReach(FunctionConst.FUNC_INSTRUMENT_TRAIN_TYPE2, "slotRP", instrumentUnitData)
				if redValue then
					return true
				end
			end
		end
		return false
	end,
	slotRP = function(instrumentUnitData)
		local redValue = UserDataHelper.isPromptInstrumentLimit(instrumentUnitData)
		return redValue
	end
}

--神兵升品小红点
RedPointHelper._FUNC_INSTRUMENT_BREAK = {
	mainRP = function(unitData)
		local InstrumentDataHelper = require("app.utils.data.InstrumentDataHelper")
		local redValue = InstrumentDataHelper.checkInstrumentCanBreak(unitData)
		return redValue
	end
}

--神兵升金小红点
RedPointHelper._FUNC_INSTRUMENT_GILD = {
	mainRP = function(unitData)
		local InstrumentDataHelper = require("app.utils.data.InstrumentDataHelper")
		local redValue = InstrumentDataHelper.checkInstrumentCanGild(unitData)
		return redValue
	end
}

--法宝灵纹小红点
RedPointHelper._FUNC_INSTRUMENT_EQUIPMENT = {
	mainRP = function(unitData)
		if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_INSTRUMENT_EQUIPMENT) then
			return false
		end
		if unitData:getInstrumentColor() < 5 then
			return false
		end
		return  RedPointHelper.isModuleSubReach(FunctionConst.FUNC_INSTRUMENT_EQUIPMENT, "canDraw", unitData)
			-- or RedPointHelper.isModuleSubReach(FunctionConst.FUNC_INSTRUMENT_EQUIPMENT, "canDrawLevelUp", unitData)
			or RedPointHelper.isModuleSubReach(FunctionConst.FUNC_INSTRUMENT_EQUIPMENT, "canResonance", unitData)
			or RedPointHelper.isModuleSubReach(FunctionConst.FUNC_INSTRUMENT_EQUIPMENT, "showAutoRed", unitData)
			or RedPointHelper.isModuleSubReach(FunctionConst.FUNC_INSTRUMENT_EQUIPMENT, "canEquipActive", unitData)
	end,
	--感悟升级
	canDrawLevelUp = function(unitData)
		local InstrumentDataHelper = require("app.utils.data.InstrumentDataHelper")
		local redValue = InstrumentDataHelper.checkInstrumentEquipBreakCost(unitData)
		return redValue
	end,
	--第一次开启自动模式
	showAutoRed = function()
		local firstOpen = G_StorageManager:load("first_open_instrument_equip_auto") or {}
		if not firstOpen.open then
			local InstrumentTrainHelper = require("app.scene.view.instrumentTrain.InstrumentTrainHelper")
			local autoDrawOpen = InstrumentTrainHelper.checkInstrumentEquipAutoDrawOpen()
			if autoDrawOpen then
				return true
			end
		end
		return false
	end,
	--灵纹共鸣
	canResonance = function(unitData)
		local InstrumentDataHelper = require("app.utils.data.InstrumentDataHelper")
		local redValue = InstrumentDataHelper.checkInstrumentEquipResonanceCanActivate(unitData)
		return redValue
	end,
	--感悟材料够
	canDraw = function(unitData)
		local InstrumentDataHelper = require("app.utils.data.InstrumentDataHelper")
		local redValue = InstrumentDataHelper.checkInstrumentEquipDrawCostEnough(unitData, true)
		return redValue
	end,
	--灵纹能激活
	canEquipActive = function(unitData)
		return unitData:getInstrument_equip_draw_level() == 0
	end
}

--战马升星小红点
RedPointHelper._FUNC_HORSE_TRAIN = {
	mainRP = function(pos)
		for i = 1, 1 do
			local horseId = G_UserData:getBattleResource():getResourceId(pos, HorseConst.FLAG, i)
			if horseId then
				local horseUnitData = G_UserData:getHorse():getUnitDataWithId(horseId)
				local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HORSE_TRAIN, "slotRP", horseUnitData)
				if redValue then
					return true
				end
			end
		end
		return false
	end,
	slotRP = function(horseUnitData)
		local redValue = require("app.utils.data.HorseDataHelper").isPromptHorseUpStar(horseUnitData)
		return redValue
	end
}

--缘分小红点
RedPointHelper._FUNC_HERO_FRIEND = {
	mainRP = function(heroUnitData)
		local config = heroUnitData:getConfig()
		local karmaData = HeroDataHelper.getHeroKarmaData(config)

		for i, data in ipairs(karmaData) do
			local active_friend_id = bit.bor(bit.blshift(data.config.id, 16), data.config.friend_id)
			local isActivated = G_UserData:getKarma():isActivated(active_friend_id)
			local isCanActivate = true
			local heroIds = data.heroIds
			for i = 1, 2 do
				local heroId = heroIds[i]
				if heroId then
					local isHaveHero = G_UserData:getKarma():isHaveHero(heroId)
					isCanActivate = isCanActivate and isHaveHero
				end
			end

			if isCanActivate and not isActivated then
				return true
			end
		end
		return false
	end
}

--回收小红点
local FuncRecycleList = {
	FunctionConst.FUNC_RECOVERY_TYPE1,
	FunctionConst.FUNC_RECOVERY_TYPE3,
	FunctionConst.FUNC_RECOVERY_TYPE15,
	FunctionConst.FUNC_RECOVERY_TYPE18,
}
RedPointHelper._FUNC_RECYCLE = {
	mainRP = function()
		local funcList = FuncRecycleList
		for i, funcId in ipairs(funcList) do
			local redPoint = RedPointHelper.isModuleReach(funcId)
			if redPoint == true then
				return true
			end
		end
		return false
	end
}

--武将回收小红点
RedPointHelper._FUNC_RECOVERY_TYPE1 = {
	mainRP = function()
		local redValue = G_UserData:getHero():isShowRedPointOfHeroRecovery()
		return redValue
	end
}

RedPointHelper._FUNC_RECOVERY_TYPE3 = {
	mainRP = function()
		local list = G_UserData:getBattleResource():getAllEquipedEquipmentList()
		if #list < 24 then
			return false
		end
		local redValue = G_UserData:getEquipment():haveCanOneKeyRecovery()
		-- dump(redValue)
		-- assert(false)
		return redValue
	end
}

RedPointHelper._FUNC_RECOVERY_TYPE15 = {
	mainRP = function()
		local redValue = G_UserData:getArtifactSoul():isSellFragmentsRed()
		return redValue
	end
}
RedPointHelper._FUNC_RECOVERY_TYPE18 = {
	mainRP = function()
		local redValue = G_UserData:getPet():isPetRecoveryRed()
		return redValue
	end
}

-- 冒险功能（支线），红点看关卡内是否有奖励可领取
RedPointHelper._FUNC_ADVENTURE = {
	mainRP = function()
		local redValueWorld = function()
			local WorldExploreChapter = require("app.config.world_explore_chapter")
			local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
			for i = 1, WorldExploreChapter.length() do
				local data = WorldExploreChapter.indexOf(i)
				if ChapterDataHelper.isWorldChapterFinish(data) then
					if RedPointHelper.WORLD_CHAPTER(data, true) then
						return true
					end
				else
					-- 某一大关卡没通关，就不用继续判断了
					if RedPointHelper.WORLD_CHAPTER(data) then
						return true
					end
					break
				end
			end

			return false
		end

		local redValue = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_ARENA)
		end
		local redValue1 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_PVE_TOWER)
		end
		local redValue2 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_TRAVEL)
		end

		-- 优先判断兜率夺宝红点，这个是服务端下发的，不需要计算
		local redValue4 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_PVE_SIEGE)
		end

		-- 荒神秘境红点
		local redValue5 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_PET_TOWER)
		end
		
		--宝石迷阵红点
		local redValue6 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_GEM_MAZE)
		end

		--战灵副本
		local redValue8 = function()
			if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_EINHERJAR_TOWER) then
				return false
			end
			
			local redValue = G_UserData:getUserSetting():getEinherjarTowerEntranceOnce()
			local red2 = RedPointHelper.isModuleReach(FunctionConst.FUNC_EINHERJAR_TOWER)
			return redValue == 0 or red2
		end

		--神魂幻境红点
		local redValue9 = function()
			local isNew = G_UserData:getUserSetting():getSoulTowerEntranceOnce()
			local red = RedPointHelper.isModuleReach(FunctionConst.FUNC_SOUL_TOWER)
			return isNew == 0 or red
		end 

		-- 灵纹玩法红点
		local redValueLingwen = function()
			local redValue = RedPointHelper.isModuleReach(FunctionConst.FUNC_LINGWEN_PVE)
			return redValue
		end
		
		-- 灵纹玩法红点
		local redWizardTrial = function()
			local redValue = RedPointHelper.isModuleReach(FunctionConst.FUNC_WIZARD_TRIAL)
			return redValue
		end
		
		local redValue10 = function()
			local redValue = RedPointHelper.isModuleReach(FunctionConst.FUNC_IMMORTAL_RUINS)
			return redValue
		end

		local redValue11 = function()
			local redValue = RedPointHelper.isModuleReach(FunctionConst.FUNC_SOULCARD_VOYAGE_EVENT)
			return redValue
		end
		
		local redValue12 = function()
			local redValue = RedPointHelper.isModuleReach(FunctionConst.FUNC_LIBRARY)
			return redValue
		end

		return redValue5() or redValue4() or redValueWorld() or redValue() or redValue1() or redValue2() 
		or redValue6() or redValue8() or redValueLingwen() or redWizardTrial() or redValue10() or redValue11() or redValue12()
	end,

	branchRP = function()
		local WorldExploreChapter = require("app.config.world_explore_chapter")
		local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
		local ChapterConst = require("app.data.chapter.ChapterConst")
		for i = 1, WorldExploreChapter.length() do
			local data = WorldExploreChapter.indexOf(i)
			if data.type == ChapterConst.CHAPTER_TYPE_BRANCH then
				if ChapterDataHelper.isWorldChapterFinish(data) then
					if RedPointHelper.WORLD_CHAPTER(data) then
						return true
					end
				else
					-- 某一大关卡没通关，就不用继续判断了
					if RedPointHelper.WORLD_CHAPTER(data) then
						return true
					end
					break
				end
			end
		end

		return false
	end,
	eliteRP = function()
		local WorldExploreChapter = require("app.config.world_explore_chapter")
		local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
		local ChapterConst = require("app.data.chapter.ChapterConst")
		for i = 1, WorldExploreChapter.length() do
			local data = WorldExploreChapter.indexOf(i)
			if data.type == ChapterConst.CHAPTER_TYPE_ELITE then
				if ChapterDataHelper.isWorldChapterFinish(data) then
					if RedPointHelper.WORLD_CHAPTER(data) then
						return true
					end
				else
					-- 某一大关卡没通关，就不用继续判断了
					if RedPointHelper.WORLD_CHAPTER(data) then
						return true
					end
					break
				end
			end
		end

		return false
	end,
	shieRP = function()
		local WorldExploreChapter = require("app.config.world_explore_chapter")
		local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
		local ChapterConst = require("app.data.chapter.ChapterConst")
		for i = 1, WorldExploreChapter.length() do
			local data = WorldExploreChapter.indexOf(i)
			if data.type == ChapterConst.CHAPTER_TYPE_SHIE then
				if ChapterDataHelper.isWorldChapterFinish(data) then
					if RedPointHelper.WORLD_CHAPTER(data) then
						return true
					end
				else
					-- 某一大关卡没通关，就不用继续判断了
					if RedPointHelper.WORLD_CHAPTER(data) then
						return true
					end
					break
				end
			end
		end

		return false
	end
}

-- 支线入口红点（支线关卡内，星级宝箱/通关宝箱/关卡宝箱有奖励可领取）
RedPointHelper.BRANCH_STAGE = function(chapterId)
	local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
	local StageHelper = require("app.scene.view.stage.StageHelper")
	local chapterData = ChapterDataHelper.getGlobalChapterById(chapterId)
	local chapterStar = StageHelper.calcChapterStarDone(chapterData)

	local hasBox = StageHelper.getStageBoxUnReward(chapterData, chapterStar)

	-- logWarn("[ RedPointHelper.BRANCH_STAGE "..chapterId.." box info ]")
	-- dump(boxList)

	return hasBox
end

-- 支线大地图红点（每个支线是否有红点）
RedPointHelper.WORLD_CHAPTER = function(exploreChapterData, checkChapterFinish)
	local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
	-- 查看包含的整体通关宝箱
	if checkChapterFinish then
		local exploreChapters = G_UserData:getChapter():getExploreChapters()
		if not exploreChapters[exploreChapterData.id] then
			-- print("[ has pass box in "..exploreChapterData.id.." ]")
			return true
		end
	end

	-- 查看每一个支线的宝箱
	local branchList = string.split(exploreChapterData.adv_stage, "|")
	-- dump(branchList)
	for i = 1, #branchList do
		local chapterId = tonumber(branchList[i])
		if RedPointHelper.BRANCH_STAGE(chapterId) then
			-- print("[ chapterId has box need get ]")
			return true
		end
	end

	-- print("[ no red point in "..exploreChapterData.id.." ]")
	return false
end

RedPointHelper._FUNC_PVE_TERRITORY = {
	mainRP = function()
		local redValue1 = G_UserData:getTerritory():isShowRedPoint()
		return redValue1
	end,
	riotRP = function()
		local redValue2 = G_UserData:getTerritory():isRiotRedPoint()
		return redValue2
	end,
	friendRP = function()
		local redValue2 = G_UserData:getTerritory():isRiotHelpRedPoint()
		return redValue2
	end
}

--商店
RedPointHelper._FUNC_SHOP_SCENE = {
	mainRP = function(param)
		local ShopDataHelper = require("app.utils.data.ShopDataHelper")
		return ShopDataHelper.hasRedPoint()
	end
}
----------------------------------------------------------------------------------
----------------------福利
RedPointHelper._FUNC_ACT_WELFARE = {
	mainRP = function()
		return G_UserData:getActivity():hasRedPoint()
	end,
	subActivity = function(actId) --福利子活动的活动ID
		return G_UserData:getActivity():hasRedPointForSubAct(actId)
	end,
	openServerFund = function(param) --基金类型（成长基金和全服奖励）
		local fundType, group = param[1], param[2]
		return G_UserData:getActivityOpenServerFund():hasRewardCanReceiveByFundType(fundType, group)
	end
}

--首充
RedPointHelper._FUNC_FIRST_RECHARGE = {
	mainRP = function(params)
		return G_UserData:getAccumulatePayData():hasFirstPayRedPoint(params)
	end
}

--登录礼包
RedPointHelper._FUNC_LOGIN_GIFT = {
	mainRP = function(params)
		return G_UserData:getLoginGiftData():hasLoginGiftRedPoint(params)
	end
}

--元宝礼包(越南)
RedPointHelper._FUNC_ACT_INGOT_GIFT = {
	mainRP = function(params)
		local red = not G_UserData:getUserSetting():getIngotEnter()
		return red
	end
}

--新人特卖小白龙
RedPointHelper._FUNC_SPECIAL_BAGS_HERO_2505 = {
	mainRP = function(params)
		return G_UserData:getDirecSaleData():isRedPoint(params)
	end
}


--配置活动
RedPointHelper._FUNC_ACTIVITY = {
	mainRP = function(params) --活动类型（不传判断整个红点）
		return G_UserData:getTimeLimitActivity():hasRedPoint()
	end,
	subActivityRP = function(params) --活动类型（不传判断整个红点）
		return G_UserData:getTimeLimitActivity():hasRedPointForSubAct(params[1], params[2])
	end
}

--七日活动
RedPointHelper._FUNC_WEEK_ACTIVITY = {
	mainRP = function(params) --活动类型、页签索引（活动类型没有则判断首页红点，页签索引没有则判断活动红点）
		return G_UserData:getDay7Activity():hasRedPoint(params)
	end
}

--14日活动
RedPointHelper._FUNC_WEEK_ACTIVITY2 = {
	mainRP = function(params) --活动类型、页签索引（活动类型没有则判断首页红点，页签索引没有则判断活动红点）
		return G_UserData:getDayWeek2Activity():hasRedPoint(params)
	end
}

-- RedPointHelper._FUNC_AUCTION = {
-- 	mainRP = function(params)

-- 	end
-- }

--聊天
RedPointHelper._FUNC_CHAT = {
	mainRP = function(params) --频道ID（不传判断主页红点）
		return G_UserData:getChat():hasRedPoint(params)
	end,
	personalChatRP = function(params) --玩家ID，与某个人的
		return G_UserData:getChat():hasRedPointWithPlayer(params)
	end
}
--------------------------------------------------------------

RedPointHelper._FUNC_HERO_LIST = {
	mainRP = function(params)
		return G_UserData:getFragments():hasRedPoint({fragType = 1})
	end
}

RedPointHelper._FUNC_EQUIP_LIST = {
	mainRP = function(params)
		return G_UserData:getFragments():hasRedPoint({fragType = 2})
	end
}

RedPointHelper._FUNC_INSTRUMENT_LIST = {
	mainRP = function(params)
		return G_UserData:getFragments():hasRedPoint({fragType = 4})
	end
}

RedPointHelper._FUNC_HORSE_LIST = {
	mainRP = function(params)
		-- local reach1 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HORSE_LIST, "list")
		local reach2 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HORSE_LIST, "fraglist")
		local reach4 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HORSE_LIST, "equipFraglist")
		return reach2 or reach4
	end,
	list = function()
		local reach = false
		local horseDatas = G_UserData:getHorse():getHorseListData()
		for id, unitData in pairs(horseDatas) do
			if RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HORSE_TRAIN, "slotRP", unitData) then
				reach = true
				break
			end
		end
		return reach
	end,
	fraglist = function()
		return G_UserData:getFragments():hasRedPoint({fragType = 12})
	end,
	equipFraglist = function()
		return G_UserData:getFragments():hasRedPoint({fragType = 15})
	end
}

RedPointHelper._FUNC_HORSE_BOOK = {
	mainRP = function(params)
		local reach = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HORSE_BOOK, "horseBook")
	end,
	horseBook = function()
		return G_UserData:getHorse():isHorsePhotoValid()
	end
}

-- 每日副本
RedPointHelper._FUNC_DAILY_STAGE = {
	mainRP = function(params)
		return G_UserData:getDailyDungeonData():hasRedPoint()
	end
}

-- 兜率夺宝，心魔
RedPointHelper._FUNC_PVE_SIEGE = {
	mainRP = function(params)
		if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_PVE_SIEGE) then
			return false
		end

		local redValue = G_UserData:getRedPoint():isRebelArmy()
		return redValue
	end
}

--爬塔扫荡
RedPointHelper._FUNC_TOWER_SWEEP = {
	mainRP = function(params)
		if FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_TOWER_SWEEP) == false then
			return false
		end

		return false
	end
}
--问卷
RedPointHelper._FUNC_QUESTION = {
	mainRP = function(params)
		return G_UserData:getQuestionnaire():isOpen()
	end
}

--世界boss
RedPointHelper._FUNC_WORLD_BOSS = {
	mainRP = function(params)
		return false
	end
}

--背包界面
RedPointHelper._FUNC_ITEM_BAG = {
	mainRP = function(params)
		local hasRed = false
		local hasRedItem = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ITEM_BAG, "itemRP")
		end
		local hasRedFragmentHero, isArrow = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ITEM_BAG, "heroRP")
		local hasRedFragmentEquip = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ITEM_BAG, "equipRP")
		end
		local hasReditemFragmentRP = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ITEM_BAG, "itemFragmentRP")
		end
		local hasInsRp = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ITEM_BAG, "instrumentRP")
		end
		local hasRedHeroSoul = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ITEM_BAG, "heroSoulRP")
		end
		local hasRedMountFragment = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_MOUNT,"FragmentRP")
		end
		local hasRedWizardFragment = function()
			local WizardHelper = require("app.scene.view.wizard.WizardHelper")
			return WizardHelper.hasFragmentCanMerge()
		end
		local hasRedSoulCard = function()
			local SoulCardHelper = require("app.scene.view.keepSake.keepSakeSoulCard.SoulCardHelper")
        	return SoulCardHelper.hasQuickStarUpRedPoint()
		end
		local hasRedTotem = function()
			return G_UserData:getFragments():hasRedPoint({fragType = TypeConvertHelper.TYPE_BATTLE_SOUL_TOTEM})
		end
		hasRed = hasRedItem() or hasRedFragmentEquip() or hasReditemFragmentRP() or hasInsRp() or  hasRedFragmentHero or hasRedHeroSoul() or hasRedMountFragment() or hasRedWizardFragment() or hasRedSoulCard() or hasRedTotem()
		return hasRed, not hasRed and isArrow
    end,
    itemRP = function(param)
        local hasRedItem = G_UserData:getItems():hasRedPoint()
        return hasRedItem
    end,
    heroRP = function(param)
        local hasRedFragmentHero = function()
            return G_UserData:getFragments():hasRedPoint({fragType = 1})
        end

		local red = hasRedFragmentHero()
		return red,false
	end,
	heroRPTop = function(param)
		return G_UserData:getFragments():hasRedPoint({fragType = 1})
	end,
	equipRP = function(param)
		local hasRedFragmentEquip = G_UserData:getFragments():hasRedPoint({fragType = 2})
		return hasRedFragmentEquip
	end,
	itemFragmentRP = function(param)
		local hasRedItem = G_UserData:getFragments():hasRedPoint({fragType = 6})
		return hasRedItem
	end,
	instrumentRP = function(param)
		local redPointShow = G_UserData:getFragments():hasRedPoint({fragType = 4})
		return redPointShow
	end,
	heroSoulRP = function(param)
		local redPointShow = G_UserData:getFragments():hasRedPoint({fragType = 42})
		return redPointShow
	end
	
}

--军团
RedPointHelper._FUNC_GUILD = {
	mainRP = function(params)
		local redValue1 = function()
			return G_UserData:getGuild():hasAddGuildRedPoint()
		end
		local redValue2 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_GUILD, "checkApplicationRP")
		end
		local redValue3 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_GUILD, "helpRP")
		end
		local redValue4 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_GUILD, "checkActValueRwdRP")
		end
		local redValue5 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_GUILD, "redPacketRP")
		end
		
		local redValue6 = function()
			local Bone3HitHelper = require("app.scene.view.bone3Hit.Bone3HitHelper")
			return Bone3HitHelper.isLevelChooseRedPoint()
		end
		-- logWarn(
		-- 	"  " ..
		-- 		tostring(redValue1) ..
		-- 			" " ..
		-- 				tostring(redValue2) .. " " .. tostring(redValue3) .. " " .. tostring(redValue4) .. " " .. tostring(redValue5)
		-- )

		local limitTime = G_Parameter:get("guild_prepare_time")
		local curTime = G_ServerTime:getTime()
		local targetTime = G_UserData:getBase():getServer_open_time() + limitTime
		if targetTime > curTime then
			return not G_UserData:getUserSetting():isGuildWaittingClick()
		end
		
		local redValue7 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_DAILY_GUILD_WAR)
		end
		
		return redValue1() or redValue2() or redValue3() or redValue4() or redValue5() or redValue6() or redValue7()
	end,
	myHelpRP = function(params) --我的求助
		local redValue1 = function()
			return G_UserData:getRedPoint():isHasGuildHelpReward()
		end
		--有奖励
		local redValue2 = function()
			return G_UserData:getRedPoint():isHasGuildHelpReceive()
		end
		--可领取

		local redValue3 = function()
			return G_UserData:getRedPoint():isGuildCanAddHeroHelp() --可求助
		end
		-- logWarn("myHelpRP  " .. tostring(redValue1) .. " " .. tostring(redValue2) .. " " .. tostring(redValue3))

		return redValue1() or redValue2() or redValue3()
	end,
	donateRP = function(params) --军团援助
		local RedPointConst = require("app.const.RedPointConst")
		local redValue1 = G_UserData:getRedPoint():isHasRedPointByMaskIndex(RedPointConst.MASK_INDEX_GUILD_HELP)
		return redValue1
	end,
	helpRP = function(params) --祈福
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_GUILD_HELP) then
			return false
		end

		local redValue1 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_GUILD, "myHelpRP")
		end
		local redValue2 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_GUILD, "donateRP")
		end
		return redValue1() or redValue2()
	end,
	hallRP = function(params) --大厅
		local GuildConst = require("app.scene.view.guild.GuildConst")
		local LogicCheckHelper = require("app.utils.LogicCheckHelper")
		if not LogicCheckHelper.checkGuildModuleIsOpen(GuildConst.CITY_HALL_ID, false) then
			return false
		end

		local redValue1 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_GUILD, "checkApplicationRP")
		end
		local redValue2 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_GUILD, "redPacketRP")
		end
		local redValue3 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_GUILD, "guildTaskRP")
		end
		local redValue4 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_GUILD, "checkActValueRwdRP")
		end

		return redValue1() or redValue2() or redValue3()
	end,
	checkApplicationRP = function(params) --审核申请
		local redValue1 = G_UserData:getRedPoint():isHasGuildCheckApplication()
		return redValue1
	end,
	checkActValueRwdRP = function(params) --活跃度奖励红点
		local userGuildInfo = G_UserData:getGuild():getUserGuild()
		local recvArr = userGuildInfo:getTotal_exp_reward()
		local recvMap = {}
		for i, box_id in ipairs(recvArr) do
			recvMap[box_id] = true
		end
		local myGuild = G_UserData:getGuild():getMyGuild()
		if not myGuild then
			return false
		end
		local nowExp = myGuild.daily_total_exp
		local maxExp = myGuild.today_max_exp
		local GuildMission = require("app.config.guild_mission")
		local length = GuildMission.length()
		local activeList = {}
		for i = 1, length do
			local config = GuildMission.indexOf(i)
			if config.guild_level == myGuild.level then
				activeList[config.box_id] = config
			end
		end

		local redValue1 = false
		for i, cfg in ipairs(activeList) do
			local exp = math.ceil((cfg.need_exp_percen / 1000) * maxExp)
			if exp <= nowExp and not recvMap[i] then
				redValue1 = true
				break
			end
		end

		return redValue1
	end,
	redPacketRP = function(params) --军团红包
		local redValue1 = G_UserData:getRedPoint():isGuildHasRedPacketRedPoint()
		return redValue1
	end,
	contributionRP = function(params) --军团捐献
		local GuildConst = require("app.scene.view.guild.GuildConst")
		local LogicCheckHelper = require("app.utils.LogicCheckHelper")
		if not LogicCheckHelper.checkGuildModuleIsOpen(GuildConst.CITY_CONTRIBUTION_ID, false) then
			return false
		end
		local redValue1 = function()
			return G_UserData:getRedPoint():isGuildHasContributionRedPoint()
		end
		local redValue2 = function()
			return G_UserData:getGuild():hasCanContributionRedPoint()
		end
		return redValue1() or redValue2()
	end,
	guildTaskRP = function(params) --军团基本信息红点
		local redValue1 = G_UserData:getRedPoint():isGuildHasTaskRedPoint()
		return redValue1
	end,
	dungeonRP = function(params) --军团副本
		local GuildConst = require("app.scene.view.guild.GuildConst")
		local LogicCheckHelper = require("app.utils.LogicCheckHelper")
		if not LogicCheckHelper.checkGuildModuleIsOpen(GuildConst.CITY_DUNGEON_ID, false) then --军团副本ID
			return false
		end

		if not LogicCheckHelper.checkGuildDungeonInOpenTime(false) then
			return false
		end

		--[[
		local userGuildInfo = G_UserData:getGuild():getUserGuildInfo()
		return userGuildInfo:getDungeon_cnt() > 0
			]]
		--判断时间

		local RedPointConst = require("app.const.RedPointConst")
		return G_UserData:getRedPoint():isHasRedPointByMaskIndex(RedPointConst.MASK_INDEX_GUILD_DUNGEON)
	end
}

--好友界面
RedPointHelper._FUNC_FRIEND = {
	mainRP = function(params)
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_FRIEND)
		if not isOpen then
			return false
		end
		local redValue1 = function()
			return G_UserData:getFriend():hasApplyRedPoint()
		end
		local redValue2 = function()
			return G_UserData:getFriend():hasGetEnergyRedPoint()
		end
		local redValue3 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_FRIEND, "enemyPR")
		end
		return redValue1() or redValue2() or redValue3()
	end,
	applyPR = function(param)
		local redValue1 = G_UserData:getFriend():hasApplyRedPoint()
		return redValue1
	end,
	energyPR = function(param)
		local redValue2 = G_UserData:getFriend():hasGetEnergyRedPoint()
		return redValue2
	end,
	enemyPR = function(param)
		local redValue = G_UserData:getRedPoint():isEnemyRevengeRedPoint()
		return redValue
	end
}

RedPointHelper._FUNC_AVATAR = {
	mainRP = function()
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_AVATAR)
		if not isOpen then
			return false
		end
		local redValue1 = require("app.utils.data.AvatarDataHelper").isPromptChange()
		local redValue2 = require("app.utils.data.AvatarDataHelper").isCanActiveBook()
		return redValue1 or redValue2
	end
}

--锦囊
RedPointHelper._FUNC_SILKBAG = {
	mainRP = function(pos)
		for i = 1, SilkbagConst.SLOT_MAX do
			local param = {pos = pos, slot = i}
			local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SILKBAG, "slotRP", param)
			if redValue then
				return true
			end
		end
		return false
	end,
	slotRP = function(param)
		local pos = param.pos
		local slot = param.slot
		return G_UserData:getSilkbag():isHaveRedPoint(pos, slot)
	end
}

--拍卖
RedPointHelper._FUNC_AUCTION = {
	mainRP = function(pos)
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_AUCTION)
		if not isOpen then
			return false
		end
		local show, time, color = G_UserData:getLimitTimeActivity():getAuctionLimittyIcon()
		if show and color == 1 then
			return true
		end

		local AuctionHelper = require("app.scene.view.auction.AuctionHelper")
		local auctionOfflineRed = AuctionHelper.checkShowAuctionOfflineRed()
		if auctionOfflineRed  then
			return true
		end
		return false
	end
}

--阵营竞技
RedPointHelper._FUNC_CAMP_RACE = {
	mainRP = function(...)
		return G_UserData:getCampRaceData():hasRedPoint()
	end
}

--跑男系统小红点数据
RedPointHelper._FUNC_RUNNING_MAN = {
	mainRP = function(...)
		-- body
		return G_UserData:getRunningMan():hasRedPoint()
	end
}

--组队红点
RedPointHelper._FUNC_GROUPS = {
	mainRP = function(...)
		return G_UserData:getGroups():hasRedPoint()
	end
}

-- 称号小红点
RedPointHelper._FUNC_TITLE = {
	mainRP = function(...)
		return G_UserData:getTitles():isHasRedPoint()
	end
}

-- 头像框小红点
RedPointHelper._FUNC_HEAD_FRAME = {
	mainRP = function(...)
		return G_UserData:getHeadFrame():hasRedPoint()
	end
}

-- -- 每日抽签
-- RedPointHelper._FUNC_SIGN = {
-- 	mainRP = function()
-- 		local signinFinish = G_UserData:getDailySignin():checkSignFinish()
-- 		print("[ 更多中，每日签到是否完成 " .. tostring(signinFinish) .. " ]")
-- 		return not signinFinish
-- 	end
-- }

RedPointHelper._FUNC_TRAVEL = {
	mainRP = function()
		local UserDataHelper = require("app.utils.UserDataHelper")
		local TypeConvertHelper = require("app.utils.TypeConvertHelper")
		local DataConst = require("app.const.DataConst")
		local num = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_SPIRIT)
		return num >= 10
	end
}

RedPointHelper._FUNC_PVE_TOWER = {
	mainRP = function()
		local TowerHelper = require("app.scene.view.tower.TowerHelper")
		local hasNew, hasPower = TowerHelper.hasNewChapterOrPower()

		return hasNew or hasPower or G_UserData:getTowerNewData():hasRedPoint()
	end
}

-- 仙府
RedPointHelper._FUNC_HOME = {
	mainRP = function()
		local HomeViewHelper = require("app.scene.view.home.HomeViewHelper")
		local redValue1 = function()
			return HomeViewHelper.hadBuyRedPoint()
		end
		local redValue2 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_PVE_TERRITORY)
		end
		local redValue3 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_FAVOURABILITY)
		end
		local redValue5 = function()
			return G_UserData:getHomeData():getRedPoint()
		end
		local redValue6 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_PVE_CRUSADE)
		end
		local redValue7 = function()
			return HomeViewHelper.haveElixir()
		end
		local redValue8 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_DAILY_STAGE)
		end
		--local redValue9 = function()
			--return RedPointHelper.isModuleReach(FunctionConst.FUNC_FAIR_BATTLE)			
		--end
		--local redValue10 = function()
			--local inviteData = G_UserData:getHomeInviteData():getInviteEventData()
			--if inviteData then
				--return true
			--end
			--return false
		--end
		local redValue11 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_DOLL)
		end
		--邀约事件
		local redValue12 = function()
			return G_UserData:getRedPoint():isHomeInviteEventPoint()
		end
		
		return redValue1() or redValue5() or redValue2() or redValue3() or redValue6() 
		or redValue7() or redValue8() or redValue11() or
		redValue12()
		
	end
}

-- RedPointHelper._FUNC_ACT_WELFARE = {
-- 	mainRP = function()
-- 		local redValue= function() return G_UserData:getDay7Sign():hasRedPoint() end
-- 		return redValue()
-- 	end,
-- 	day7SignRP = function()
-- 		local redValue = G_UserData:getDay7Sign():hasRedPoint()
-- 		return redValue
-- 	end
-- }

--器灵
RedPointHelper._FUNC_ARTIFACT_SOUL = {
	mainRP = function(soulId)
        local red1 = function()
            return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARTIFACT_SOUL, "unlockRP", soulId)
        end

        local red2 = function()
            return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARTIFACT_SOUL, "starRP", soulId)
        end

        local red3 = function()
            return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARTIFACT_SOUL, "trainRP", {id = soulId})
        end

		local red4 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARTIFACT_SOUL, "gemRP", soulId)
		end
		
		local red5 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARTIFACT_SOUL, "magicRP", soulId)
		end
		
        if red1() or red2() or red3() or red4() or red5() then
            return true
        end

        return false
	end,
	unlockRP = function(soulId)
		if soulId then
			local info = G_UserData:getArtifactSoul():getArtifactSoulInfo(soulId)
            local result = not info.net and info.act
            if result then
                return true
            end
			return false
		else
			local arr = G_UserData:getArtifactSoul():getArtifactSoulInfoArr()
			for i, info in ipairs(arr) do
				if not info.net and info.act then
					return true
				end
			end
			return false
		end
	end,
	starRP = function(soulId)
		local function checkCanStarUp(info)
			--lv
			local limitLv = info.attr.level_limit
			local lv = G_UserData:getBase():getLevel()
			if limitLv > lv or info.attr.isMax then
				return false
			end

			--cost
			for i, costInfo in ipairs(info.attr.cost) do
				local ownNum = UserDataHelper.getNumByTypeAndValue(costInfo.type, costInfo.id)
				if ownNum < costInfo.num then
					return false
				end
			end
			return true
		end
		if soulId then
			local info = G_UserData:getArtifactSoul():getArtifactSoulInfo(soulId)
            local result = info.net and checkCanStarUp(info)
            if result then
                return true
            end
			return false
		else
			local arr = G_UserData:getArtifactSoul():getArtifactSoulInfoArr()
			for i, info in ipairs(arr) do
				if info.net and checkCanStarUp(info) then
					return true
				end
			end
			return false
		end
	end,
	trainRP = function(params)
		params = params or {}
		local soulId = params.id
		local times = params.times or 5
		local function checkCanTrain(info)
			--isFull
			local isFull = true
			local infoArr = info.trainInfo.values
			for i = 1, 4 do
				local attrInfo = infoArr[i]
				if attrInfo.max > attrInfo.value then
					isFull = false
					break
				end
			end
			if isFull then
				return false
			end

			--cost
			local costInfo = info.trainInfo.cost
			local cost = costInfo.num * times
			local costTokenNum = UserDataHelper.getNumByTypeAndValue(costInfo.type, costInfo.id)
			return costTokenNum >= cost
		end

		if soulId then
			local info = G_UserData:getArtifactSoul():getArtifactSoulInfo(soulId)
            local result = info.net and checkCanTrain(info)
            if result then
                return true
            end
			return false
		else
			local arr = G_UserData:getArtifactSoul():getArtifactSoulInfoArr()
			for i, info in ipairs(arr) do
				if info.net and checkCanTrain(info) then
					return true
				end
			end
			return false
		end

	end,
	gemRP = function(soulId)

		
		local ArtifactGemHelper = require("app.scene.view.artifactSoul.artifactGem.ArtifactGemHelper")
		
		
		local function isRed(soulId,info,bagGems)
			local red1 = ArtifactGemHelper.hasEquipGem(soulId,info,bagGems)
			if red1 then
				return true
			end
			
			local count = ArtifactGemHelper.getOpenGemCount()
			for i = 1, count do
				local red = ArtifactGemHelper.hasBigLevelGem(i,soulId,bagGems)
				if red then
					return true
				end
			end

			--local red3 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ARTIFACT_SOUL, "gemUp", soulId)
			return false
		end
		
		if soulId then
			return isRed(soulId)
		else
			local info = G_UserData:getArtifactSoul():getArtifactSoulInfoArr()
			local bagGems = G_UserData:getGemData():getBagGemsList(nil,nil,true)
			for k, v in pairs(info) do
				if isRed(v.id,v,bagGems) then
					return true 
				end
			end
		end
		return false
	end,
	gemUp = function(soulId)
		local ArtifactGemHelper = require("app.scene.view.artifactSoul.artifactGem.ArtifactGemHelper")
		local red = ArtifactGemHelper.hasGemCanLevelUp(soulId)
		return red
	end,
	magicRP = function(soulId)
		local MagicHelper = require("app.scene.view.artifactSoul.artifactMagic.ArtifactMagicHelper")

		if soulId then
			local info = G_UserData:getArtifactSoul():getArtifactSoulInfo(soulId)
			if info and info.net then
				local red = MagicHelper.isArtifactMagicRed(info)
				return red
			end
			return false
		else
			local arr = G_UserData:getArtifactSoul():getArtifactSoulInfoArr()
			for i, info in ipairs(arr) do
				if info and info.net then
					local red = MagicHelper.isArtifactMagicRed(info)
					if red then
						return true
					end
				end
			end
			return false
		end

	end
}

--图鉴
RedPointHelper._FUNC_HAND_BOOK = {
	mainRP = function(params)
		if
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HAND_BOOK, "heroRP", params) or
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HAND_BOOK, "skillBagRP", params) or
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HAND_BOOK, "heroJinRP") or 
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HAND_BOOK, "heroJinAct") or
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HAND_BOOK, "avatarActive") or 
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HAND_BOOK, "avatarLifeRank") or 
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HAND_BOOK, "redUpheroJin")
		 then
			return true
		end
		return false
	end,
	heroRP = function(heroId)
		if heroId then
			local info = G_UserData:getHandBookHero():getHeroDataById(heroId)
			if not info then
				return false
			end
			return info.canOpen and not info.open
		else
			local arr = G_UserData:getHandBookHero():getHeroDataById()
			for i, info in ipairs(arr) do
				if info.canOpen and not info.open and info.color ~= 7 then
					return true
				end
			end
			return false
		end
	end,
	heroJinRP = function()
		if FunctionConst.FUNC_GOLDEN_HERO_GOLDEN and not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_GOLDEN_HERO_GOLDEN) then
			return false
		end
		local red = G_UserData:getHandBookHero():isHeroJinCanOpen()
		return red
	end,
	heroJinAct = function()
		if FunctionConst.FUNC_GOLDEN_HERO_GOLDEN and not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_GOLDEN_HERO_GOLDEN) then
			return false
		end
		local _,red = G_UserData:getHandBookHero():hasNewActJinHero()
		return red == true
	end,
	redUpheroJin = function()
		if FunctionConst.FUNC_HERO_RED_TO_GOLD and not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HERO_RED_TO_GOLD) then
			return false
		end
		local _,red = G_UserData:getHandBookHero():hasNewRedJinHero()
		return red == true
	end,
	skillBagRP = function(params)
		if FunctionConst.FUNC_HAND_BOOK_SKILL_BAG and not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HAND_BOOK_SKILL_BAG) then
			return false
		end
		params = params or {}
		local skillBagId = params.id
		local color = params.color
		if skillBagId then
			return G_UserData:getHandBookSkillBag():isCanActive(skillBagId)
		else
			local arr = G_UserData:getHandBookSkillBag():getList(color)
			for i, info in ipairs(arr) do
				if G_UserData:getHandBookSkillBag():isCanActive(info.id) then
					return true
				end
			end
			return false
		end
	end,
	avatarActive = function()
		if FunctionConst.FUNC_HENSHIN_HANDBOOK and not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HENSHIN_HANDBOOK) then
			return false
		end
		local canActive = G_UserData:getAvatar():hadAvatarHandBookCanActive()
		return canActive
	end,

	avatarLifeRank = function()
		if FunctionConst.FUNC_HENSHIN_HANDBOOK and not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HENSHIN_HANDBOOK) then
			return false
		end
		local AvatarUIHelper = require("app.scene.view.avatar.AvatarUIHelper")
		local lifeRank = AvatarUIHelper.isAvatarGoldLifeRank()
		return lifeRank
	end
}

RedPointHelper._FUNC_FAVOURABILITY = {
	
	mainRP = function(params)
		local isFunctionOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_FAVOURABILITY)
		if not isFunctionOpen then
			return false
		end
		local FavorDegreeViewHelper = require("app.scene.view.favorDegree.FavorDegreeViewHelper")
		local totalExp = G_UserData:getItems():getTotalFavorExp()
		local heroList = G_UserData:getHero():getAllHeros()
		local hasRed = true
		for _, unit in pairs(heroList) do
			if not unit:isLeader() then
				local bioRed = FavorDegreeViewHelper.hasFavorBioRed(unit)
				if bioRed then
					return true
				end
				local curExp, nextExp, isMax = FavorDegreeViewHelper.getHeroCurFavorExp(unit)
				local dxExp = nextExp - curExp
				if totalExp >= dxExp and not isMax then
					return true
				end
			end
		end
		return false
	end,
	
	bioRed = function()
		local isFunctionOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_FAVOURABILITY)
		if not isFunctionOpen then
			return false
		end
		local FavorDegreeViewHelper = require("app.scene.view.favorDegree.FavorDegreeViewHelper")
		local totalExp = G_UserData:getItems():getTotalFavorExp()
		local heroList = G_UserData:getHero():getAllHeros()
		local hasRed = true
		for _, unit in pairs(heroList) do
			if not unit:isLeader() then
				local bioRed = FavorDegreeViewHelper.hasFavorBioRed(unit)
				if bioRed then
					return true
				end
			end
		end
		return false
	end,
	
	upRP = function(params)
		local isFunctionOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_FAVOURABILITY)
		if not isFunctionOpen then
			return false
		end
		local FavorDegreeViewHelper = require("app.scene.view.favorDegree.FavorDegreeViewHelper")
		local totalExp = G_UserData:getItems():getTotalFavorExp()
		local heroList = G_UserData:getHero():getAllHeros()
		local hasRed = true
		for _, unit in pairs(heroList) do
			if not unit:isLeader() then
				local curExp, nextExp, isMax = FavorDegreeViewHelper.getHeroCurFavorExp(unit)
				local dxExp = nextExp - curExp
				if totalExp >= dxExp and not isMax then
					return true
				end
			end
		end
		return false
	end
}

RedPointHelper._FUNC_PVE_CRUSADE = {
	mainRP = function(params)
		local PveRedConst = require("app.const.PveRedConst")
		local crusadeLayerDatas = G_UserData:getCrusade():getStageLayerDatas()

		local stageId = -999
		if crusadeLayerDatas then
			--检查是否有可领取的宝箱
			if crusadeLayerDatas:getRwdIdx() then
				return true
			end
			local stageData = crusadeLayerDatas:getActStage()
			if stageData then
				stageId = stageData.stageId
			end
		end
		if stageId > 0 then
			local pveRed = G_UserData:getPveRed():isRed(PveRedConst.CRUSADE, stageId)
			--若远征未通关，则每日在冒险界面远征入口上提示红点，进入一次后，当日不再提示红点
			if not pveRed then
				return not G_UserData:getUserSetting():getCrusadeFakeRedFlag()
			end

			return true
		end

		return false
	end
}

--等级礼包
RedPointHelper._FUNC_ACT_LEVEL_DISCOUNT = {
	mainRP = function(params)
		return G_UserData:getLevelGift():hasRedPoint()
	end
}

RedPointHelper._FUNC_HENSHIN = {
	mainRP = function()
		local isFunctionOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HENSHIN)
		if not isFunctionOpen then
			return false
		end
		local redValue1 = G_UserData:getAvatar():hadAvatarCanEquip()
		if redValue1 then
			return true
		end
		local redValue2 = G_UserData:getAvatar():hadAvatarCanUp()
		if redValue2 then
			return true
		end
		local redValue3 = G_UserData:getAvatar():hadAvatarHandBookCanActive()
		if redValue3 then
			return true
		end
		local redValue4 = G_UserData:getAvatar():hadAvatarHandBookCanUp()
		if redValue4 then
			return true
		end
		local AvatarUIHelper = require("app.scene.view.avatar.AvatarUIHelper")
		local redValue5 = AvatarUIHelper.isAvatarAwaken()
		if redValue5 then
			return true
		end

		local redValue6 = AvatarUIHelper.isAvatarGoldLifeRank()
		if redValue6 then
			return true
		end
        
        local AvatarDataHelper = require("app.utils.data.AvatarDataHelper")
        local redValue7 = AvatarDataHelper.hasChangeAvatarGoldCampRed()
        if redValue7 then
           return true 
        end
		return false
	end
}

--荒神主入口
RedPointHelper._FUNC_PET_HOME = {
	mainRP = function()
        local redValue1 = function()
            return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_HOME, "posRP")
        end
        local redValue2 = function()
            return RedPointHelper.isModuleReach(FunctionConst.FUNC_PET_LIST)
        end
        local redValue3 = function()
            return RedPointHelper.isModuleReach(FunctionConst.FUNC_PET_HAND_BOOK)
        end
		local redValue4 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_PET_EQUIPMENT_DROP)
		end
		local redValue5 = function()
			return RedPointHelper.isModuleReach(FunctionConst.FUNC_PET_RECYCLE_GLYPH)
		end
        return redValue1() or redValue2() or redValue3() or redValue4() or redValue5()
	end,
	posRP = function(posIds)
		return G_UserData:getPet():isCanInBattle(posIds)
	end
}

--荒神列表
RedPointHelper._FUNC_PET_LIST = {
	mainRP = function(id, baseId)
		if RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_LIST, "unlockRP", id, baseId) or
				RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_LIST, "starRP", id, baseId) or
				RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_LIST, "levelRP", id, baseId) or 
				RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_LIST, "wearEquip", id, baseId) or
				RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_LIST, "upgradableRP", id, baseId)
		 then
			return true
		end
		return false
	end,
	unlockRP = function(id, baseId)
		return G_UserData:getPet():canUnlock(id, baseId, true)
	end,
	starRP = function(id, baseId)
		return G_UserData:getPet():canStarUp(id, baseId)
	end,
	levelRP = function(id, baseId, addLv)
		if type(id) == "table" then --...
			id, baseId, addLv = unpack(id)
		end
		return G_UserData:getPet():canLevelUp(id, baseId, addLv)
	end,
	wearEquip = function(id, baseId)
		local PetEquipHelper = require("app.scene.view.petEquip.PetEquipHelper")
		local red = false
		if not id then
			red = PetEquipHelper.isPetsEquipRed()
			return red
		end
		red = PetEquipHelper.hasEquipRed(id)
		return red
	end,
	upgradableRP = function(id, baseId)
		return G_UserData:getPet():isHaveCostRedPoint(id, baseId)
	end,
}

--荒神图鉴
RedPointHelper._FUNC_PET_HAND_BOOK = {
	mainRP = function(petId)
		return G_UserData:getHandBookPet():checkCanActive(petId)
	end
}

--荒神装备抽卡

RedPointHelper._FUNC_PET_EQUIPMENT_DROP = {
	mainRP = function(petId)
		local PetEquipHelper = require("app.scene.view.petEquip.PetEquipHelper")
		return PetEquipHelper.isCanPetWish()
	end
}


-- 太虚仙阵
RedPointHelper._FUNC_FAIRY_ARRAY = {
	mainRP = function(isInner)
		local mainValid = function()
			return G_UserData:getFairyArray():isMainLevelupValid()
		end

		local branchValid = function()
			local FairyArrayConst = require("app.scene.view.fairyArray.FairyArrayConst")
			for i = 2, FairyArrayConst.ICON_NUM do
				local branchValid = G_UserData:getFairyArray():isBranchLevelupValid(i)
				if branchValid then
					return true
				end
			end

			return false
		end

		if not isInner then
			-- 外部入口，只判断主干是否能升级
			return mainValid()
		else
			-- 更多面板里面，判断主干是否能升级、分支是否能升级
			return mainValid() or branchValid()
		end
	end
}

--幸运转盘
RedPointHelper._FUNC_TURNTABLE = {
	mainRP = function(petId)
		local TurntableActivityHelper = require("app.scene.view.turntableActivity.TurntableActivityHelper")
		local red1 = TurntableActivityHelper.isHasMainRed()
		if red1 then
			return true
		end
		local DrawActivityConst = require("app.const.DrawActivityConst")
		local red2 = G_UserData:getDrawActivity():hasDrawShopRed(DrawActivityConst.DRAW_ACTIVE_TYPE_LUCK)
		return red2
	end,
	hasDrawShop = function(params)
		local DrawActivityConst = require("app.const.DrawActivityConst")
		return G_UserData:getDrawActivity():hasDrawShopRed(DrawActivityConst.DRAW_ACTIVE_TYPE_LUCK)
	end
}

--抓鱼
RedPointHelper._FUNC_EQUIPMENT_ACTIVITY = {
	--主界面红点,入口小红点
	mainRP = function(params)
		if
			--RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIPMENT_ACTIVITY, "hasFreeChance") or
				--RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIPMENT_ACTIVITY, "canBuyRedEquip") or
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_EQUIPMENT_ACTIVITY, "hasDrawShop")
		 then
			return true
		end
		local DrawActivityConst = require("app.const.DrawActivityConst")
		if G_UserData:getDrawActivity():hasTaskReward(DrawActivityConst.DRAW_ACTIVE_TYPE_EQUIP) then
			return true
		end
		
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		
		return ActSprintHelper.isTaskRedPointByFuncName(FunctionConst.FUNC_EQUIPMENT_ACTIVITY, 1) or
		ActSprintHelper.isTaskRedPointByFuncName(FunctionConst.FUNC_EQUIPMENT_ACTIVITY, 2) or
		ActSprintHelper.isPassRedPointByFuncName(FunctionConst.FUNC_EQUIPMENT_ACTIVITY)
	end,
	hasFreeChance = function(params)
		local DrawActivityConst = require("app.const.DrawActivityConst")
		return G_UserData:getDrawActivity():hasFreeChance(DrawActivityConst.DRAW_ACTIVE_TYPE_EQUIP)
	end,
	canBuyRedEquip = function(params)
		local FishDataHelper = require("app.scene.view.fish.FishDataHelper")
		return FishDataHelper.canBuyRedEquipment()
	end,
	hasDrawShop = function(params)
		local DrawActivityConst = require("app.const.DrawActivityConst")
		return G_UserData:getDrawActivity():hasDrawShopRed(DrawActivityConst.DRAW_ACTIVE_TYPE_EQUIP)
	end
}

-- 抽荒神
RedPointHelper._FUNC_PET_ACTIVITY = {
	-- 主界面红点，入口小红点
	mainRP = function(params)
		if
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_ACTIVITY, "hasFreeChance") or
				RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_ACTIVITY, "canBuyPet") or
				RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_ACTIVITY, "hasWishWelfareRed") or
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_PET_ACTIVITY, "hasDrawShop")
		 then
			return true
		end
		local DrawActivityConst = require("app.const.DrawActivityConst")
		if G_UserData:getDrawActivity():hasTaskReward(DrawActivityConst.DRAW_ACTIVE_TYPE_PET) then
			return true
		end
		
		
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		return ActSprintHelper.isTaskRedPointByFuncName(FunctionConst.FUNC_PET_ACTIVITY, 1) or
		ActSprintHelper.isTaskRedPointByFuncName(FunctionConst.FUNC_PET_ACTIVITY, 2) or
		ActSprintHelper.isPassRedPointByFuncName(FunctionConst.FUNC_PET_ACTIVITY)
	end,
	hasFreeChance = function(params)
		local DrawActivityConst = require("app.const.DrawActivityConst")
		return G_UserData:getDrawActivity():hasFreeChance(DrawActivityConst.DRAW_ACTIVE_TYPE_PET)
	end,
	canBuyPet = function(params)
		-- local FishDataHelper = require("app.scene.view.fish.FishDataHelper")
		-- return FishDataHelper.canBuyRedEquipment()
		return false
	end,
	hasDrawShop = function(params)
		local DrawActivityConst = require("app.const.DrawActivityConst")
		return G_UserData:getDrawActivity():hasDrawShopRed(DrawActivityConst.DRAW_ACTIVE_TYPE_PET)
	end,
	hasWishWelfareRed = function(params)
		return G_UserData:getDrawActivity():hasPetWishWelfareRed()
	end
}

RedPointHelper._FUNC_HENSHIN_ACTIVITY = {
	mainRP = function()
		local DrawActivityConst = require("app.const.DrawActivityConst")
		local AvatarDataHelper = require("app.utils.data.AvatarDataHelper")
        local henshinGoldRed = AvatarDataHelper.hasUnlockHenshinGoldRed()
        local canActive = G_UserData:getAvatar():hadAvatarHandBookCanActive()
        local AvatarUIHelper = require("app.scene.view.avatar.AvatarUIHelper")
        local canLifeRank = AvatarUIHelper.isAvatarGoldLifeRank()
        
		return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HENSHIN_ACTIVITY, "times1") or 
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HENSHIN_ACTIVITY, "times5") or
			G_UserData:getDrawActivity():hasTaskReward(DrawActivityConst.DRAW_ACTIVE_TYPE_AVATAR) or
			G_UserData:getDrawActivity():hasDrawShopRed(DrawActivityConst.DRAW_ACTIVE_TYPE_AVATAR) or 
            henshinGoldRed or canActive or canLifeRank
	end,
	times1 = function()
		local isFunctionOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HENSHIN_ACTIVITY)
		if not isFunctionOpen then
			return false
		end

		local AvatarActivityHelper = require("app.scene.view.avatarActivity.AvatarActivityHelper")
		local DataConst = require("app.const.DataConst")
		local haveNum = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, DataConst.AVATAR_HENSHIN)
		if haveNum >= 1 then
			return true
		end

		return false
	end,
	times5 = function()
		local isFunctionOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HENSHIN_ACTIVITY)
		if not isFunctionOpen then
			return false
		end

		local AvatarActivityHelper = require("app.scene.view.avatarActivity.AvatarActivityHelper")
		local DataConst = require("app.const.DataConst")
		local haveNum = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, DataConst.AVATAR_HENSHIN)
		if haveNum >= 1 then
			return true
		end
		return false
	end,
}

-- 荒神秘境
RedPointHelper._FUNC_PET_TOWER = {
	mainRP = function()
        if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_PET_TOWER) then
            return false
        end

        local petStageInfo = G_UserData:getPetStageData():getStageInfo()
        if not petStageInfo.chapter then
            -- 尚未下发
            return false
        end
		
        local timePass = G_ServerTime:getTime() - petStageInfo.start_time
        local timeInterval = G_Parameter:get("afk_award_reddot_time")
        if timePass >= timeInterval then
            return true
        else
            local noticeTime = timeInterval - timePass + G_ServerTime:getTime() 
            G_ServiceManager:registerOneAlarmClock(
                "PET_TOWER_RED_POINT",
                noticeTime,
                function()
                    G_SignalManager:dispatch(SignalConst.EVENT_MAIN_CITY_CHECK_BTNS, FunctionConst.FUNC_PET_TOWER)
                end
            )

			--local wishRed = RedPointHelper.isModuleReach(FunctionConst.FUNC_PET_EQUIPMENT_DROP)
			--if wishRed then
				--return true 
			--end
            return false
        end
	end
}

--铭文
RedPointHelper._FUNC_RUNES_BAG = {
	slotRP = function(equipData)
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_RUNES_BAG)
		if not isOpen then
			return false, false
		end

		local values, froms = G_UserData:getRunes():getRunesPoint(equipData)

		for i, v in ipairs(values) do
			if v then
				return {values = values, froms = froms}, true
			end
		end
		return {values = values, froms = froms}, false
	end
}

RedPointHelper._FUNC_MAGIC = {
	mainRP = function()
		local redValue1 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_MAGIC, "heroRp")
		end
		local redValue2 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_MAGIC, "fetterRP")
		end
		local redValue3 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_MAGIC, "fetterFirstRP")
		end
		local redValue4 = function()
			return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SKILL_GENESIS_MAIN, "mainRP")
		end
		return redValue1() or redValue2() or redValue3() or redValue4()
	end,
	heroRp = function()
		local redValue = G_UserData:getSpells():isHaveUpgradeRed()
		return redValue
	end,
	fetterRP = function()
		local SpellsViewHelper = require("app.scene.view.spells.SpellsViewHelper")
		local redValue = SpellsViewHelper.isFetterSpellCanUp()
		return redValue
	end,
	fetterFirstRP = function()
		local SpellsViewHelper = require("app.scene.view.spells.SpellsViewHelper")
		local isFirst = SpellsViewHelper.isFetterFirstOpen()
		return isFirst
	end
}

RedPointHelper._FUNC_SKILL_GENESIS_MAIN = {
	
	mainRP = function()
		local SpellSimingHelper = require("app.scene.view.spellSiming.SpellSimingHelper")
		return SpellSimingHelper.isSimingRed()
	end
}

-- 金玉满堂
-- 获取材料
RedPointHelper._FUNC_RICHKITTY_TASK = {
	mainRP = function()
		local function redValue1()
			return G_UserData:getCakeActivity():hasTaskReward()
		end
		
		local function redValue2()
			return G_UserData:getCakeActivity():hasFreeMaterialBuy()
		end
		
		return redValue1() or redValue2()
	end
}

-- 金玉满堂，奖励预览
RedPointHelper._FUNC_RICHKITTY_PASSREWARD = {
	mainRP = function()
		local redValue = G_UserData:getCakeActivity():hasLevelReward()
		return redValue
	end	
}

-- 金玉满堂主城红点
RedPointHelper._FUNC_RICHKITTY = {
	mainRP = function()
		if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_RICHKITTY) then
			return false
		end
		
		local hasRed = G_UserData:getRedPoint():isCakeRedPoint()
		return hasRed
	end
}

-- 琼霄盛会
RedPointHelper._FUNC_ACT_GRANDFESTIVAL = {
	mainRP = function()
		-- local GrandfestivalHelper = require("app.scene.view.grandfestival.GrandfestivalHelper")
		-- local _, redPoint1 = GrandfestivalHelper.getTaskData(1)
		-- local _, redPoint2 = GrandfestivalHelper.getTaskData(2)
		return G_UserData:getRedPoint():isGrandfestival()--redPoint1 or redPoint2
	end
}

-- 哪吒活动
RedPointHelper._FUNC_GACHA_HERO = {
	mainRP = function()
		return G_UserData:getRedPoint():isGacha()
	end
}

-- 绑定账号送奖励红点(更多里面的)
RedPointHelper._FUNC_BOUND_AWARD = {
	mainRP = function()
		-- 这里判断是否显示
		local LangUtils = require("app.utils.LangUtils")
		if LangUtils.isInternational() then
			-- 只有海外版才有绑定账号送奖励
			-- 这里要判断是否绑定账号，如果已绑定并且奖励领取过，不显示
			if G_UserData:getBase():isBind_ac_award() then
				return false
			end
			
			if UserDataHelper.isEnterBindRewardToday() then
				return false
			end
			
			return true
		else
			-- 国内版，必定是不显示的
			return false
		end
	end	
}

--测试返还领取红点
RedPointHelper._FUNC_TEST_REBATE_2 = {
	mainRP = function(params)
		return G_UserData:getRechargeRebate():hasAwardRedPoint()
	end
}

-- 热销礼包
RedPointHelper._FUNC_HOT_BAGS = {
	mainRP = function(params)
		return G_UserData:getHotGiftData():hasRedPoint()
	end,
	
	subActivity = function()
		local redValue,redType = G_UserData:getHotGiftData():hasRedPoint()
		return redValue,redType
	end	
}

--功能手册
RedPointHelper._FUNC_FUNCTION_MANUAL = {
	mainRP = function(params)
		return G_UserData:getFunctionManual():hasRedPoint()
	end,

	subActivity = function(id)
		return G_UserData:getFunctionManual():isCanAwardById(id)
	end
}

RedPointHelper._FUNC_RANK = {
	mainRP = function()
		return G_UserData:getRankShow():getTodayLikeNum() > 0
	end
}

--欢庆佳节
RedPointHelper._FUNC_FESTIVAL_CELE = {
	mainRP = function(params)
		local CelebrationHelper = require("app.scene.view.celebration.CelebrationHelper")
		return CelebrationHelper.isShowRed()
	end
}


--宝石迷阵
RedPointHelper._FUNC_GEM_MAZE = {
	mainRP = function(params)
		return G_UserData:getMaze():hasRedPoint()
	end,
}
--高阶竞技场
RedPointHelper._FUNC_HIGH_ARENA = {
	mainRP = function(params)
		local redValue = G_UserData:getRedPoint():isHighArenaPoint()
		if redValue then
			return true
		end
		
		local redValue1 = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_HIGH_ARENA, "awardRP")
		if redValue1 then
			return true
		end
		
		local flag = G_UserData:getUserSetting():getHighArenaEnter()
		if not flag then
			return true
		end
		
		if G_UserData:getHighArena():hasCustomTaskRedPoint() then
			return true
		end
		
		return false
	end,
	awardRP = function(params)
		local HighArenaConst = require("app.scene.view.highArena.HighArenaConst")
		return G_UserData:getHighArena():hasAwardRedPointByType(HighArenaConst.HIGH_ARENA_AWARD_DAILY_TASK)
		or G_UserData:getHighArena():hasAwardRedPointByType(HighArenaConst.HIGH_ARENA_AWARD_DAN)
	end,
}

--高阶竞技场
RedPointHelper._FUNC_ARENA_MAIN = {
	mainRP = function(params)
		local red1 = RedPointHelper.isModuleReach(FunctionConst.FUNC_ARENA)
		if red1 then
			return true
		end
		
		local red2 = RedPointHelper.isModuleReach(FunctionConst.FUNC_HIGH_ARENA)
		if red2 then
			return true
		end
		
		return false
	end,
}

--代言人弹窗
RedPointHelper._FUNC_SPOKESMAN = {
	mainRP = function(params)
		return G_UserData:getSpokesman():hasRedPoint()
	end
}

--西域寻宝
RedPointHelper._FUNC_WEST_HUNT_MAIN = {
	mainRP = function(params)
		local WestHuntHelper = require("app.scene.view.westHunt.WestHuntHelper")
		return WestHuntHelper.isRedPoint()
	end
}

RedPointHelper._FUNC_WEST_LAKE_PARTY = {
	mainRP = function(params)
		return G_UserData:getWestLake():checkRedPoint()
	end
}


-- 国庆活动
RedPointHelper._FUNC_NATIONAL_DAY = {
	mainRP = function(params)
		return G_UserData:getNationalDay():checkRedPoint()
	end
}

RedPointHelper._FUNC_SHOPPING_FESTIVAL = {
	mainRP = function(params)
		local red1 = G_UserData:getShopFes():checkAuctionRedpoint()
		local red2 = G_UserData:getShopFes():checkGroupBuyRedPoint()
		local red3 = G_UserData:getShopFes():checkGroupBuyRedPoint(true)
		if red1 or red2 or red3 then
			return true 
		end
		return false
	end
}

-- 日常门派战
RedPointHelper._FUNC_DAILY_GUILD_WAR = {
	mainRP = function(params)
		local red1 = function()
			return G_UserData:getDailyGuildWarData():hasRedPointFighting()
		end
		
		local red2 = function()
			return G_UserData:getDailyGuildWarData():hasRedPointSetting()
		end
		
		local red3 = function()
			local leftNum = G_UserData:getDailyGuildWarData():getLeftAttackNum()
			return leftNum > 0
		end
		
		return red1() or red2() or red3()
	end	
}

-- 日常门派战
RedPointHelper._FUNC_RABBIT_PARADISE = {
	mainRP = function(params)
		local OpenBoxHelper = require("app.scene.view.openBox.OpenBoxHelper")
		return OpenBoxHelper.isRedPoint()
	end	
}

RedPointHelper._FUNC_EXCALIBUR = {
	mainRP = function(params)
		return G_UserData:getSummer():isRedPoint()
	end	
}


RedPointHelper._FUNC_BLUE_LAKE = {
	subActivity	= function()
		return G_UserData:getBlueLand():hasRedPoint()
	end
}

RedPointHelper._FUNC_ACTIVE_BENEFITS = {
	subActivity = function()
		return G_UserData:getBenefitData():hasRedPoint()
	end	
}

--全服副本
RedPointHelper._FUNC_LIMIT_BOSS = {
	mainRP = function()
		--有未领取奖励或（挑战次数大于0且还有boss）
		local LimitBossHelper = require("app.scene.view.limitBoss.LimitBossHelper")
		local LimitBossConst = require("app.scene.view.limitBoss.LimitBossConst")
		local times = G_UserData:getLimitBoss():getTime()
		local bossIndex = G_UserData:getLimitBoss():getBossIndex()
		return LimitBossHelper.isAwardsNotReceived() or (times > 0 and bossIndex <= LimitBossConst.DAY)
	end
}

RedPointHelper._FUNC_SILKBAG_MERGE = {
	
	mainRP = function()
		local SilkbagMergeHelper = require("app.scene.view.silkbagMerge.SilkbagMergeHelper")
		return SilkbagMergeHelper.hasCanMergeRed()
	end
}

RedPointHelper._FUNC_BATTLE_SOUL_DESTINY = {	
	mainRP = function()
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canLevelUp()
	end,
	unitRp = function(unitData)
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canLevelUpWithUnitData(unitData)
	end
}

RedPointHelper._FUNC_BATTLE_SOUL_STAR = {	
	mainRP = function()
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canStarUp()
	end,
	unitRp = function(unitData)
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canStarUpWithUnitData(unitData)
	end
}

RedPointHelper._FUNC_BATTLE_SOUL_SCAR = {	
	mainRP = function()
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canScarUp() or BattleSoulHelper.canScarShowNew()
	end,
	unitRp = function(unitData)
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canScarUpWithUnitData(unitData)
	end
}

RedPointHelper._FUNC_BATTLE_SOUL_TALENT = {	
	mainRP = function()
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canTalentUp()
	end,
	unitRp = function(unitData)
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canTalentUpWithUnitData(unitData)
	end
}

RedPointHelper._FUNC_BATTLE_SOUL_SHOP = {
	mainRP = function()
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canDraw() or BattleSoulHelper.hasShopFree()
	end
}

RedPointHelper._FUNC_TOTEM1 = {	
	mainRP = function()
		local TotemHelper = require("app.scene.view.totem.TotemHelper")
		return TotemHelper.checkAllTotemRed()
	end,
	unitRp = function(unitData)
		if not unitData:isIs_battle() then return false end
		if not unitData:isEquipTotem() then return false end
		local battlePos = unitData:getBattle_pos()
		local TotemHelper = require("app.scene.view.totem.TotemHelper")
		return TotemHelper.haveUnitSoulTotemRed(battlePos)
	end
}

RedPointHelper._FUNC_BATTLE_SOUL = {
	mainRP = function()
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		return RedPointHelper.isModuleReach(FunctionConst.FUNC_BATTLE_SOUL_DESTINY) or
				RedPointHelper.isModuleReach(FunctionConst.FUNC_BATTLE_SOUL_STAR) or
				RedPointHelper.isModuleReach(FunctionConst.FUNC_BATTLE_SOUL_SCAR) or
				RedPointHelper.isModuleReach(FunctionConst.FUNC_BATTLE_SOUL_TALENT) or
				RedPointHelper.isModuleReach(FunctionConst.FUNC_BATTLE_SOUL_SHOP) or
				RedPointHelper.isModuleReach(FunctionConst.FUNC_TOTEM1) or
				RedPointHelper.isModuleSubReach(FunctionConst.FUNC_BATTLE_SOUL, "story") or 
				RedPointHelper.isModuleSubReach(FunctionConst.FUNC_BATTLE_SOUL, "canActive") or
				RedPointHelper.isModuleSubReach(FunctionConst.FUNC_BATTLE_SOUL, "canHandbookActive") or
				RedPointHelper.isModuleSubReach(FunctionConst.FUNC_BATTLE_SOUL, "canSetBattle") or
				ActSprintHelper.isTaskRedPointByFuncName(FunctionConst.FUNC_BATTLE_SOUL_GACHA, 1) or
				ActSprintHelper.isTaskRedPointByFuncName(FunctionConst.FUNC_BATTLE_SOUL_GACHA, 2) or
				ActSprintHelper.isPassRedPointByFuncName(FunctionConst.FUNC_BATTLE_SOUL_GACHA)    
	end,
	story = function()
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canGetBiographyAward()
	end,
	storyUnit = function(unitData)
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canGetBiographyAwardWithUnitData(unitData)
	end,
	canActive = function()
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canActive()
	end,
	canHandbookActive = function()
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canHanbookActive()
	end,
	canSetBattle = function()
		local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
		return BattleSoulHelper.canSettleBattle()
	end,
    hasNewBattleSoulUnlock = function()
        local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
        return BattleSoulHelper.hasNewBattleSoulUnlock()
    end,
    isFuncEntered = function()
        local BattleSoulHelper = require("app.scene.view.battleSoul.BattleSoulHelper")
        return not BattleSoulHelper.isFuncEntered()
    end
}

RedPointHelper._FUNC_DOLL = {
	mainRP = function()
		local DollHelper = require("app.scene.view.doll.DollHelper")
		return DollHelper.isChapersRed()
	end
}

RedPointHelper._FUNC_EINHERJAR_TOWER = {
	mainRP = function()
		return G_UserData:getRedPoint():hasEinherjarTowerRedPoint()
	end
}

RedPointHelper._FUNC_ROLE_FLY = {
	mainRP = function()
		return G_UserData:getBase():hasRoleFlyRedPoint()
	end	
}

RedPointHelper._FUNC_WEST_LAKE_PARTY_BOAT = {
	
	mainRP = function()
		return G_UserData:getRedPoint():isGameShipEventPoint()
	end
}

--周年庆
RedPointHelper._FUNC_ANNIVERSARY = {
	mainRP = function()
		local redValue1 = function()
			return G_UserData:getAnniversary():getPuzzleRedPoint()
		end
		local redValue2 = function()
			return G_UserData:getAnnivLottery():checkKoiOpened()
		end
		local redValue3 = function()
			return G_UserData:getAnniversary():getSignInRedPoint()
		end
		local redValue4 = function()
			local dayOnce = G_UserData:getNineGridChess():hasRedPointDayOnce()
			if dayOnce then
				return true
			end
			return G_UserData:getNineGridChess():checkAchieveTaskRedPoint()
		end
		local redValue5 = function()
			local onceRed = G_UserData:getMiniBattlePassData():hasRedPointActivityOnce()
			if onceRed then
				return true
			end
			local MiniBattlePassHelper = require("app.scene.view.miniBattlePass.MiniBattlePassHelper")
			local redValue = MiniBattlePassHelper.hasAllRedPoint()
			return redValue
		end
		local redValue6 = function()
			local ActivityShopHelper = require("app.scene.view.activityShop.ActivityShopHelper")
			local ShopConst = require("app.const.ShopConst")
			return ActivityShopHelper.hasRedPointByShopId(ShopConst.SHOP_ANNIVERSARY)
		end
		
		local redValue7 = function()
			return G_UserData:getHorseRaceData():hasRedPoint()
		end

		return redValue1() or redValue2() or redValue3() or redValue4() or redValue5() or redValue6() or redValue7()
	end,
}

RedPointHelper._FUNC_GOLDEN_HERO = {
	mainRP = function()
		local GoldenActivityHelper = require("app.scene.view.goldenActivity.GoldenActivityHelper")
		return GoldenActivityHelper.haveRedPoint()
	end
}

-- 主界面踏青入口红点
RedPointHelper._FUNC_TOUR = {
	mainRP = function()
		local TourHelper = require("app.scene.view.tour.TourHelper")
		return TourHelper.hasRedPoint()
	end	
}

-- 幻想服红点入口
RedPointHelper._FUNC_FANTASY_SERVER_ADMIN = {
	mainRP = function()
		local redGift = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_SHOP)
		if redGift then
			return true
		end
		
		local redHeroBag = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_HEROBAG)
		if redHeroBag then
			return true
		end
		
		local red1 = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_SIGN)
		if red1 then
			return true
		end
		
		local red2 = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_FREECARD)
		if red2 then
			return true
		end
		
		local red3 = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_LEVELREWARD)
		if red3 then
			return true
		end
		
		--local red4 = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_LEVELREWARD)
		--if red4 then
			--return true
		--end
		
		local red5 = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_NEW_SIGN)
		if red5 then
			return true
		end

		local red6 = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_REPAY)
		if red6 then
			return true
		end

		local red7 = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_GOLD_SIGN)
		if red7 then
			return true
		end
		
		local red8 = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_GOLD_SHOP)
		if red8 then
			return true
		end
		
		local red9 = RedPointHelper.isModuleReach(FunctionConst.FUNC_FANTASY_SERVER_GOLD_REWARD)
		if red9 then
			return true
		end

		return false
	end	
}

-- 幻想服礼包红点
RedPointHelper._FUNC_FANTASY_SERVER_SHOP = {
	mainRP = function()
		local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
		return FantasyHelper.hasFantasyGiftRedPoint()
	end	
}

-- 金将特惠礼包红点
RedPointHelper._FUNC_FANTASY_SERVER_GOLD_SHOP = {
	mainRP = function()
		local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
		return FantasyHelper.hasFantasyGiftRedPoint()
	end	
}

-- 幻想服红将豪礼红点
RedPointHelper._FUNC_FANTASY_SERVER_HEROBAG = {
	mainRP = function()
		local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
		return FantasyHelper.hasRedHeroRedPoint()
	end	
}


-- 幻想服7日
RedPointHelper._FUNC_FANTASY_SERVER_SIGN = {
	mainRP = function()
		local SevenDayHelper = require("app.scene.view.fantasyServer.sevenDaySign.SevenDayHelper")
		return SevenDayHelper.isCanGetRed()
	end
}

-- 金台自在服7日
RedPointHelper._FUNC_FANTASY_SERVER_GOLD_SIGN = {
	mainRP = function()
		local SevenDayHelper = require("app.scene.view.fantasyServer.sevenDayGoldSign.SevenDayGoldHelper")
		return SevenDayHelper.isCanGetGoldRed()
	end
}

-- 幻想服月卡
RedPointHelper._FUNC_FANTASY_SERVER_FREECARD = {
	mainRP = function()
		
		return not G_UserData:getFantasySerData():getMonthCardActive()
	end
}


-- 成长福利
RedPointHelper._FUNC_FANTASY_SERVER_LEVELREWARD = {
	mainRP = function()
		local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
		return FantasyHelper.hasGroupUpRed()
	end
}


-- 五一活动
RedPointHelper._FUNC_MAYDAY = {
	mainRP = function()
		local MayDayHelper = require("app.scene.view.mayDay.MayDayHelper")
		return MayDayHelper.hasRedPoint()
	end	
}


--铭文挖宝
RedPointHelper._FUNC_ORE = {
    --主界面红点,入口小红点
    mainRP = function(params)
        if
            RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ORE, "hasDraw") or
            RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ORE, "canReceiveTimeReward") or
            RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ORE, "hasDrawShop")
            then
            return true
        end
        local DrawActivityConst = require("app.const.DrawActivityConst")
        if G_UserData:getDrawActivity():hasTaskReward(DrawActivityConst.DRAW_ACTIVE_TYPE_ORE) then
            return true
        end

        return false
    end,
    hasFreeChance = function(params)
        local DrawActivityConst = require("app.const.DrawActivityConst")
        return G_UserData:getDrawActivity():hasFreeChance(DrawActivityConst.DRAW_ACTIVE_TYPE_ORE)
    end,
    hasDrawShop = function(params)
        local DrawActivityConst = require("app.const.DrawActivityConst")
        return G_UserData:getDrawActivity():hasDrawShopRed(DrawActivityConst.DRAW_ACTIVE_TYPE_ORE)
    end,
    hasDraw = function(params)
        local OreDataHelper = require("app.scene.view.ore.OreDataHelper")
        
        return OreDataHelper.canDraw1RedPoint() or OreDataHelper.canDraw5RedPoint()
    end,
    canReceiveTimeReward = function(params)
        local OreDataHelper = require("app.scene.view.ore.OreDataHelper")
        return OreDataHelper.canReceiveTimeReward()
    end
}

-- 国服竞技场h5
RedPointHelper._FUNC_ACT_PVPALL_H5 = {
	mainRP = function(params)
		local PVPAllHelper = require("app.scene.view.pvpAll.PVPAllHelper")
		local isFirst = PVPAllHelper.isH5FirstOpen()
		return isFirst
	end,
}

--自在同行
RedPointHelper._FUNC_FANTASY_SERVER_LBF = {
    mainRP = function(params)
        local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
        local LangUtils = require("app.utils.LangUtils")
        local info = G_StorageManager:loadUser("FANTASY_SERVER_LBF")
        if not info and FantasyHelper.isLBFBtnShow() and LangUtils.isChinese() then
            return true
        end
        return false
    end,
}

--自在启航
RedPointHelper._FUNC_FANTASY_SERVER_LB = {
    mainRP = function(params)
        local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
        local LangUtils = require("app.utils.LangUtils")
        local info = G_StorageManager:loadUser("FANTASY_SERVER_LB")
        if not info and FantasyHelper.isLBBtnShow() and LangUtils.isChinese() then
            return true
        end
        return false
    end,
}

-- 端午活动
RedPointHelper._FUNC_DUANWU = {
	mainRP = function(params)
		local DuanwuHelper = require("app.scene.view.duanwu.DuanwuHelper")
		return DuanwuHelper.hasRedPoint()
	end	
}

-- 7日累充活动
RedPointHelper._FUNC_SEVEN_DAY_RECHARGE = {
    mainRP = function(params)
        return G_UserData:getDay7Recharge():hasRedPoint()
    end,
}

-- 主策严选
RedPointHelper._FUNC_PLANNER_SHOP = {
	mainRP = function(params)
		return G_UserData:getPlannerShopData():hasRedPoint()
    end,
}

-- 四周寻宝
RedPointHelper._FUNC_ACT_LABYRINTH = {
    mainRP = function(params)
        if RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ACT_LABYRINTH, "hasTicket") or
            RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ACT_LABYRINTH, "hasTaskReached") or
            RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ACT_LABYRINTH, "hasProcessRewardNotRecevied")
            then
            return true
        end
        return false
    end,
    hasTicket = function(params)
        local LabyrinthConst = require("app.const.LabyrinthConst")
        local UserDataHelper = require("app.utils.UserDataHelper")
        local LabyrinthHelper = require("app.scene.view.labyrinth.LabyrinthHelper")
        local curTicket = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_RESOURCE, LabyrinthConst.RES_TICKET)
        return curTicket > 0 and not LabyrinthHelper.getEntered()
    end,
    hasTaskReached = function(params)
        local LabyrinthHelper = require("app.scene.view.labyrinth.LabyrinthHelper")
        local reach1, reach2, reach3 = LabyrinthHelper.hasTaskReached()
        return reach1 or reach2 or reach3
    end,
    hasProcessRewardNotRecevied = function(params)
        local LabyrinthHelper = require("app.scene.view.labyrinth.LabyrinthHelper")
        return LabyrinthHelper.hasProcessRewardNotRecevied()
    end,
}

-- 奖池转盘
RedPointHelper._FUNC_LOTTERY_ACTIVITY = {
	mainRP = function()
		if not G_UserData:getJackpotData():isInitDetailDone() then
			return false
		end
		
		local JackPotHelper = require("app.scene.view.jackpot.JackPotHelper")
		return JackPotHelper.hasRedPoint()
	end	
}

-- 推箱子
RedPointHelper._FUNC_PUSHBOX = {
	mainRP = function()
		local PushBoxHelper = require("app.scene.view.pushBox.PushBoxHelper")
		return PushBoxHelper.isRedPoint()
	end	
}

-- 累充活动
RedPointHelper._FUNC_TOTAL_RECHARGE = {
	mainRP = function(params)
		return G_UserData:getTotalRechargeData():hasRedPoint()
    end,
}
-- 神魂幻境
RedPointHelper._FUNC_SOUL_TOWER = {
	mainRP = function()
		local SoulTowerHelper = require("app.scene.view.soulTower.SoulTowerHelper")
		return SoulTowerHelper.hasRedPoint()
	end	
}


-- 金字塔
RedPointHelper._FUNC_LUCKY_TOWER = {
	mainRP = function()
        if RedPointHelper.isModuleSubReach(FunctionConst.FUNC_LUCKY_TOWER, "hasDrawShop") or
            RedPointHelper.isModuleSubReach(FunctionConst.FUNC_LUCKY_TOWER, "canDraw") or
            RedPointHelper.isModuleSubReach(FunctionConst.FUNC_LUCKY_TOWER, "isChoose")
            then
            return true
        end
        return false
	end,
    hasDrawShop = function(params)
        local ActivityShopHelper = require("app.scene.view.activityShop.ActivityShopHelper")
        local ShopConst = require("app.const.ShopConst")
        return ActivityShopHelper.hasRedPointByShopId(ShopConst.SHOP_LUCKY_TOWER_SHOP)
    end,
    canDraw = function(params)
        local LuckyTowerDataHelper = require("app.scene.view.luckyTower.LuckyTowerDataHelper")
        return LuckyTowerDataHelper.canDraw()
    end,
    isNotChoose = function(params)
        local LuckyTowerDataHelper = require("app.scene.view.luckyTower.LuckyTowerDataHelper")
        return LuckyTowerDataHelper.isNotChoose()
    end
}

-- 国服竞技场
RedPointHelper._FUNC_ACT_PVPALL = {
    mainRP = function(params)
        local PVPAllHelper = require("app.scene.view.pvpAll.PVPAllHelper")
        return PVPAllHelper.hasRedPoint() or PVPAllHelper.getGuessRedPoint()
    end,
}

-- 国服竞技场商店
RedPointHelper._FUNC_ACT_PVPALL_SHOP = {
	pvpAllShop = function(params)
		local ShopConst = require("app.const.ShopConst")
		local ShopDataHelper = require("app.utils.data.ShopDataHelper")
		local redValue = ShopDataHelper.hasRedPointShopId(ShopConst.SHOP_PVPALL_SHOP)
		return redValue
	end
}

-- 国服竞技场任务
RedPointHelper._FUNC_ACT_PVPALL_TASK = {
	awardRP = function(params)
		local flag = false
		local PVPAllConst = require("app.scene.view.pvpAll.PVPAllConst")

		local red1 = function()
			return G_UserData:getPVPAllData():hasAwardRedPointByTag(PVPAllConst.PVP_ALL_AWARD_DAILY_TASK)
		end

		local red2 = function()
			return G_UserData:getPVPAllData():hasAwardRedPointByTag(PVPAllConst.PVP_ALL_AWARD_DAN)
		end
		
		if G_UserData:getPVPAllData():getCurStage() == PVPAllConst.STAGE_ONE then
			flag = red1() or red2()
		else
			flag = red1()
		end
		return flag
	end,
}	

-- 战令活动
RedPointHelper._FUNC_MINIBATTLEPASS_PRO_1 = {
	mainRP = function()
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_MINIBATTLEPASS_PRO_1)
		if not isOpen then
			return false
		end

		local warOrderUnit = G_UserData:getWarOrderData():getValidWarOrderByIndex(1)
		if not warOrderUnit then
			-- 1个有效的战令活动都没有，不显示活动战令1icon
			return false
		end

		if not warOrderUnit.unitData then
			-- 尚未下发具体数据
			return false
		end
		
		local WarOrderHelper = require("app.scene.view.warOrder.WarOrderHelper")
		local red = WarOrderHelper.hasAllRedPoint(warOrderUnit.unitData)
		return red
	end	
}

RedPointHelper._FUNC_MINIBATTLEPASS_PRO_2 = {
	mainRP = function()
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_MINIBATTLEPASS_PRO_2)
		if not isOpen then
			return false
		end

		local warOrderUnit = G_UserData:getWarOrderData():getValidWarOrderByIndex(2)
		if not warOrderUnit then
			-- 1个有效的战令活动都没有，不显示活动战令1icon
			return false
		end

		if not warOrderUnit.unitData then
			-- 尚未下发具体数据
			return false
		end

		local WarOrderHelper = require("app.scene.view.warOrder.WarOrderHelper")
		local red = WarOrderHelper.hasAllRedPoint(warOrderUnit.unitData)
		return red
	end
}

RedPointHelper._FUNC_MINIBATTLEPASS_PRO_3 = {
	mainRP = function()
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_MINIBATTLEPASS_PRO_3)
		if not isOpen then
			return false
		end

		local warOrderUnit = G_UserData:getWarOrderData():getValidWarOrderByIndex(3)
		if not warOrderUnit then
			-- 1个有效的战令活动都没有，不显示活动战令1icon
			return false
		end

		if not warOrderUnit.unitData then
			-- 尚未下发具体数据
			return false
		end

		local WarOrderHelper = require("app.scene.view.warOrder.WarOrderHelper")
		local red = WarOrderHelper.hasAllRedPoint(warOrderUnit.unitData)
		return red
	end
}

RedPointHelper._FUNC_RELAY_GIFT = {
	mainRP = function()
		local RelayGiftHelper = require("app.scene.view.relayGift.RelayGiftHelper")
		return RelayGiftHelper.hasRedPoint()
	end	
}

-- 等级战令
RedPointHelper._FUNC_LEVEL_ORDER = {
	mainRP = function()
		local LevelOrderHelper = require("app.scene.view.levelOrder.LevelOrderHelper")
		return LevelOrderHelper.hasRedPoint()
	end	
}

-- 七夕活动
RedPointHelper._FUNC_QIXI_ACTIVITY = {
	mainRP = function()
		local QixiHelper = require("app.scene.view.qixi.QixiHelper")
		return QixiHelper.hasRedPoint()
	end	
}

RedPointHelper._FUNC_MULTIDUNGEON_BOSS = {
	mainRP = function(params)
        local DungeonBossConfigHelper = require("app.scene.view.dungeonBoss.DungeonBossConfigHelper")
		return DungeonBossConfigHelper.isRedPoint()
	end	
}

-- 中秋活动
RedPointHelper._FUNC_MIDAUTUMN_ACTIVITY = {
	mainRP = function()
		local MidAutumnHelper = require("app.scene.view.midAutumn.MidAutumnHelper")
		return MidAutumnHelper.hasRedPoint()
	end	
}

RedPointHelper._FUNC_GM_BOSS = {
	mainRP = function()
		
		local isOpen = FunctionCheck.funcIsOpened(FunctionConst.FUNC_GM_BOSS)
		if not isOpen then
			return false
		end
		
		local BossHelper = require("app.scene.view.gmBoss.GmBossHelper")
		local redBoss = BossHelper.isRed()
		if redBoss then
			return true
		end
		local redToday = BossHelper.isTodayRed()
		if redToday then
			return true 
		end
		return false
	end
}

-- 主城御灵入口红点
RedPointHelper._FUNC_GORYO = {
	mainRP = function()
		local MainSelectHelper = require("app.scene.view.main.mainSelect.MainSelectHelper")
		return MainSelectHelper.hasRedPoint()
	end	
}


-- 红点
RedPointHelper._FUNC_GACHA_SKIN_GIFT = {
	mainRP = function()

		local key  = G_UserData:getRedPoint():makeCacheKey(FunctionConst.FUNC_GACHA_SKIN_GIFT, {})
		local show = G_UserData:getRedPoint():isTodayShowedRedPoint(key)
		return not show
	end
}



-- 主城坐骑入口
RedPointHelper._FUNC_MOUNT = {
	mainRP = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		return MountHelper.hasRedPoint()
	end,
	FragmentRP = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		return MountHelper.hasFragmentRedPoint()
	end	
}

-- 坐骑养成红点
RedPointHelper._FUNC_MOUNT_TRAIN = {
	mainRP = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		return MountHelper.hasMountTrainRedPoint()
	end	
}

-- 坐骑招募红点
RedPointHelper._FUNC_MOUNT_DRAW = {
	mainRP = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		return MountHelper.hasMountDrawRedPoint()
	end	
}

-- 坐骑图鉴红点
RedPointHelper._FUNC_HAND_BOOK_MOUNT = {
	mainRP = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		return MountHelper.hasMountHandBookRedPoint()
	end	
}

-- 坐骑玩法
RedPointHelper._FUNC_MOUNT_DUNGEON = {
	mainRP = function()
		local MountGameHelper = require("app.scene.view.mountGame.MountGameHelper")
		local redGame = MountGameHelper.haveRedPoint()
		return redGame
	end	
}

-- 坐骑炼丹
RedPointHelper._FUNC_ALCHEMY_LIANDAN = {
	mainRP = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		return MountHelper.hasAlchemyLiandanRedPoint()
	end	
}

RedPointHelper._FUNC_MOUNT_ACTIVE = {
	
	mainRP = function()
		local ActiveHelper = require("app.scene.view.mountActive.MountActiveHelper")
		return ActiveHelper.isActiveRed()
	end
}

RedPointHelper._FUNC_CONSUME_REWARD = {
	mainRP = function()
		return G_UserData:getConsumeReward():hasRedPoint()
	end
}

--周年庆
RedPointHelper._FUNC_ANNIVERSARY2 = {
	mainRP = function()
		local redValue1 = function()
			return G_UserData:getAnniversary2():getPuzzleRedPoint()
		end
		local redValue6 = function()
			return G_UserData:getAnniversary2():showGiftShopRed()
		end
		local redValue4 = function()
			local Anniversary2Helper = require("app.scene.view.anniversary2.Anniversary2Helper")
			return Anniversary2Helper.haveJourneyRedPoint()
		end
		local redValue2 = function()
			return G_UserData:getAnniv2Lottery():checkKoiOpened()
		end
		local redValue3 = function()
			return G_UserData:getAnniversary2():getSignInRedPoint()
		end
		local redValue5 = function()
			local onceRed = G_UserData:getMiniBattlePassData():hasRedPointActivityOnce()
			if onceRed then
				return true
			end
			local MiniBattlePassHelper = require("app.scene.view.miniBattlePass.MiniBattlePassHelper")
			local redValue = MiniBattlePassHelper.hasAllRedPoint()
			return redValue
		end
		local redValue7 = function()
			return G_UserData:getHorseRaceData():hasAnniversary2RedPoint()
		end
		local redValue8 = function()
			return G_UserData:getAnniversary2():isShowRainRed()
		end
		local redValue9 = function()
			local Anniversary2Helper = require("app.scene.view.anniversary2.Anniversary2Helper")
			return Anniversary2Helper.haveJourneyShopRedPoint()
		end
		return redValue1() or redValue2() or redValue3() or redValue4() or redValue5() or redValue6() or redValue7() or redValue8() or redValue9()
	end,
}

-- 攻城掠地
RedPointHelper._FUNC_CROSS_MINE_CRAFT = {
	mainRP = function()
		local CrossMineCraftHelper = require("app.scene.view.crossminecraft.CrossMineCraftHelper")
		return G_UserData:getRedPoint():isCrossMineCraftPoint() or CrossMineCraftHelper.hasJunRedPoint()
	end	
}

--超凡首充红点
RedPointHelper._FUNC_SPECIAL_FIRSTPAY = {
	mainRP = function(params)
		return G_UserData:getSpecialFirstPay():hasRedPoint()
	end
}

RedPointHelper._FUNC_ZERO_PAY_SHOPPING = {

	mainRP = function()

		local hasEnter = G_UserData:getActivitySamllData():getEnterZeroPay()
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_ZERO_PAY_SHOPPING)
		if isOpen and not hasEnter then
			return true
		end
		
		local zeroDatas = G_UserData:getActivitySamllData():getZeroData()
		if not zeroDatas or #zeroDatas <= 0 then
			return false
		end
		
		local serverTime = G_ServerTime:getTime()
		for i, data in ipairs(zeroDatas) do
			if data.isPay and not data.backState then
				if serverTime >= data.backCanGainTime then
					return true
				end
			end
		end
		
		return false
	end
}
RedPointHelper._FUNC_MOUNT_PARADISE = {
	mainRP = function(params)
		local ParadiseHelper = require("app.scene.view.mountParadise.ParadiseHelper")
		return ParadiseHelper.isRedPoint()
	end
}

RedPointHelper._FUNC_OPENACT = {
	mainRP = function()
		local OpenActHelper = require("app.scene.view.openAct.OpenActHelper")
		return OpenActHelper.haveRedPoint()
	end
}

RedPointHelper._FUNC_OPENRANK = {
	mainRP = function()
        local OpenRankHelper = require("app.scene.view.openRank.OpenRankHelper")
		return OpenRankHelper.isAwardNotReceived() or OpenRankHelper.isShopNotReceived()
	end
}

RedPointHelper._FUNC_RETURN = {
	mainRP = function()
		local _func_ids = {
			FunctionConst.FUNC_RETURN_SIGN,
			FunctionConst.FUNC_RETURN_TASK,
			FunctionConst.FUNC_RETURN_THREE,
			FunctionConst.FUNC_RETURN_SHOP,
			FunctionConst.FUNC_RETURN_SALE,
		}
		for _, func_id in ipairs(_func_ids) do
			local has_red = G_UserData:getReturnData():hasRedPoint(func_id)
			if has_red then
				return true
			end
		end
		return false
	end
}

RedPointHelper._FUNC_LINGWEN_PVE = {
	mainRP = function()
		local LingwenDataHelper = require("app.scene.view.lingwen.LingwenDataHelper")
		return LingwenDataHelper.haveRedPoint() or 
            LingwenDataHelper.haveLingwenResetRedPoint() or 
            LingwenDataHelper.haveAwardRedPoint() or 
            LingwenDataHelper.getLingwenRegRedPoint() or 
            LingwenDataHelper.getLingwenChallengeRedPoint()
	end
}

RedPointHelper._FUNC_CAPSULE_ACTIVE = {
	mainRP = function()
		local WuxingHelper = require("app.scene.view.wuxing.WuxingHelper")
		return WuxingHelper.hasRedPoint()
	end	
}

RedPointHelper._FUNC_WIZARD = {
	mainRP = function()
		local WizardHelper = require("app.scene.view.wizard.WizardHelper")
		return WizardHelper.checkWizardsRed()
	end
}

--五行试炼
RedPointHelper._FUNC_WIZARD_TRIAL = {
	mainRP = function()
		dump("RedPointHelper._FUNC_WIZARD_TRIAL")
		local WizardTrialHelper = require("app.scene.view.wizardTrial.WizardTrialHelper")
		return WizardTrialHelper.checkRed()
	end,
}

RedPointHelper._FUNC_TOTEM_SLOT = {
	mainRP = function()
		local TotemActHelper = require("app.scene.view.totemAct.TotemActHelper")
		return TotemActHelper.hasRedPoint()
	end
}

-- 每日礼包
RedPointHelper._FUNC_DAILY_GIFTPKG = {
    mainRP = function(params)
        local DailyGiftDataHelper = require("app.scene.view.activity.dailyGift.DailyGiftDataHelper")
        return DailyGiftDataHelper.isFreeNotBuy() or DailyGiftDataHelper.isShopItemRedPoint()
    end,

    subActivity = function()
        local DailyGiftDataHelper = require("app.scene.view.activity.dailyGift.DailyGiftDataHelper")
        return DailyGiftDataHelper.isFreeNotBuy() or DailyGiftDataHelper.isShopItemRedPoint()
    end
}
-- 每日礼包商店
RedPointHelper._FUNC_DAILY_SHOP = {
    mainRP = function(params)
        local DailyGiftDataHelper = require("app.scene.view.activity.dailyGift.DailyGiftDataHelper")
        return DailyGiftDataHelper.isShopItemRedPoint()
    end
}

--幸运魔盒
RedPointHelper._FUNC_LUCKY_BOX = {
    mainRP = function(id)
        return  G_UserData:getLuckyBox():isShowRed()
    end
}

--神兵招募
RedPointHelper._FUNC_MYTHIC_EQUIPMENT_SUMMON = {
    mainRP = function()
        local MythicDrawDataHelper = require("app.scene.view.mythicEquipDraw.MythicDrawDataHelper")
        return MythicDrawDataHelper.isNormalRedPoint() or MythicDrawDataHelper.isLimitRedPoint()
    end,
    normal = function(params)
        local MythicDrawDataHelper = require("app.scene.view.mythicEquipDraw.MythicDrawDataHelper")
        return MythicDrawDataHelper.isNormalRedPoint()
    end,
    canDrawNormal = function(params)
        local MythicDrawDataHelper = require("app.scene.view.mythicEquipDraw.MythicDrawDataHelper")
        return MythicDrawDataHelper.canDrawNormal(1) or MythicDrawDataHelper.canDrawNormal(5)
    end,
    canReceiveShopNormal = function(params)
        local MythicDrawDataHelper = require("app.scene.view.mythicEquipDraw.MythicDrawDataHelper")
        return MythicDrawDataHelper.canReceiveShopNormal()
    end,
    canReceiveProgressAward = function(params)
        local MythicDrawDataHelper = require("app.scene.view.mythicEquipDraw.MythicDrawDataHelper")
        return MythicDrawDataHelper.canReceiveProgressAward()
    end,
    limit = function(params)
        local MythicDrawDataHelper = require("app.scene.view.mythicEquipDraw.MythicDrawDataHelper")
        return MythicDrawDataHelper.isLimitRedPoint()
    end,
    canDrawLimit = function(params)
        local MythicDrawDataHelper = require("app.scene.view.mythicEquipDraw.MythicDrawDataHelper")
        return MythicDrawDataHelper.canDrawLimit(1) or MythicDrawDataHelper.canDrawLimit(5)
    end,
    canReceiveShopLimit = function(params)
        local MythicDrawDataHelper = require("app.scene.view.mythicEquipDraw.MythicDrawDataHelper")
        return MythicDrawDataHelper.canReceiveShopLimit()
    end
}

RedPointHelper._FUNC_FANTASY_SERVER_REPAY_ADMIN = {
	mainRP = function()
		local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
		return FantasyHelper.isAllRebateRedPoint()
	end
}

--神兵
RedPointHelper._FUNC_IMMORTALARTIFACT_HOME = {
	mainRP = function()
        return  ImmortalArtifactHelper.showRed()
	end,
	unitRP = function(id)
		local red1 = function()
            return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_IMMORTALARTIFACT_HOME, "canUnlock", id)
        end
		
		local red2 = function()
            return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_IMMORTALARTIFACT_HOME, "canLevelUp", id)
        end
		
		local red3 = function()
            return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_IMMORTALARTIFACT_HOME, "canStarUp", id)
        end
		
		local red4 = function()
            return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_IMMORTALARTIFACT_HOME, "canConnect", id)
        end

		local red5 = function()
            return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_IMMORTALARTIFACT_HOME, "canAwaken", id)
        end

        if red1() or red2() or red3() or red4() or red5() then
            return true
        end

        return false
	end,
	canUnlock = function(id)
		return ImmortalArtifactHelper.canCombine(id)
	end,
	canLevelUp = function(id)
		return ImmortalArtifactHelper.canLevelUp(id)
	end,
	canStarUp = function(id)
		return ImmortalArtifactHelper.canStarUp(id)
	end,
	canConnect = function(id)
		return ImmortalArtifactHelper.canConnect(id)
	end,
	canAwaken = function(id)
		return ImmortalArtifactHelper.isAwakeRedPoint(id)
	end,
	canEquip = function()
		return ImmortalArtifactHelper.canEquipSkills()
	end
}

RedPointHelper._FUNC_IMMORTAL_RUINS = {
	
	mainRP = function()
		local ImmortalRuinsHelper = require("app.scene.view.immortalRuinsMain.ImmortalRuinsHelper")
		return ImmortalRuinsHelper.isRedPoint()
		
	end
}
-- 自在服返利签到
RedPointHelper._FUNC_FANTASY_SERVER_NEW_SIGN = {
    mainRP = function()
		local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
        return FantasyHelper.isHaveNewSignRedPoint()
    end
}

-- 自在服返利充值
RedPointHelper._FUNC_FANTASY_SERVER_REPAY = {
    mainRP = function()
		local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
        return FantasyHelper.isHaveRebateRedPoint()
    end
}

-- 万圣节
RedPointHelper._FUNC_HALLOWEEN = {
	mainRP = function()
		local HalloweenHelper = require("app.scene.view.halloween.HalloweenHelper")
		return HalloweenHelper.checkRedPoint()
	end
}

-- 塔防红点
RedPointHelper._FUNC_TOWERDEFENSE = {
	mainRP = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		return TowerDefenseHelper.hasTowerDefenseRedPoint()
	end
}
-- 塔防养成红点
RedPointHelper._FUNC_TOWERDEFENSE_HERO = {
	mainRP = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		return TowerDefenseHelper.hasTrainRedPoint()
	end
}
-- 核心养成红点
RedPointHelper._FUNC_TOWERDEFENSE_CORE = {
	mainRP = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		return TowerDefenseHelper.hasCoreRedPoint()
	end
}
-- 兑换商店红点
RedPointHelper._FUNC_TOWERDEFENSE_SHOP = {
	mainRP = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		return TowerDefenseHelper.getExchangeShopRedPoint()
	end
}

-- 关卡pve红点
RedPointHelper._FUNC_TOWERDEFENSE_MODE_1 = {
	mainRP = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		return TowerDefenseHelper.hasStageRedPoint()
	end
}
-- 塔防招募红点
RedPointHelper._FUNC_TOWERDEFENSE_GACHA = {
	mainRP = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		return TowerDefenseHelper.hasDrawRedPoint()
	end
}
-- 塔防任务红点
RedPointHelper._FUNC_TOWERDEFENSE_TASK = {
	mainRP = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		return TowerDefenseHelper.hasTaskRedPoint()
	end
}
-- 战魂玩法
RedPointHelper._FUNC_SOULCARD_VOYAGE_EVENT = {
	mainRP = function()
		local SoulcardVoyageHelper = require("app.scene.view.soulcardVoyage.SoulcardVoyageHelper")
		return SoulcardVoyageHelper.isRedPoint()
	end
}

--三周年庆
RedPointHelper._FUNC_ANNIVERSARY3 = {
	mainRP = function()
		local Anniversary3Helper = require("app.scene.view.anniversary3.Anniversary3Helper")
		return Anniversary3Helper.showRedPoint()
	end,
}

-- 踏雪寻梅
RedPointHelper._FUNC_WINTER_SNOWMAN = {
	mainRP = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		return SnowHelper.hasRedPoint()
	end
}

-- 踏雪寻梅-堆雪人
RedPointHelper._FUNC_WINTER_SNOWMAN_DRESS_UP = {
	mainRP = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		return SnowHelper.hasSnowmanRedPoint()
	end
}

-- 踏雪寻梅-雪人广场
RedPointHelper._FUNC_WINTER_SNOWMAN_SQUARE = {
	mainRP = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		return SnowHelper.hasSnowSquareRedPoint()
	end
}

-- 踏雪寻梅--碎碎冰商店（礼包商店）
RedPointHelper._FUNC_WINTER_SNOWMAN_SHOP = {
	mainRP = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		return SnowHelper.hasGiftRedPoint()
	end
}

-- 踏雪寻梅--碎碎冰商店-兑换商店
RedPointHelper._FUNC_WINTER_SNOWMAN_ICE_CUBE_SHOP = {
	mainRP = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		return SnowHelper.hasExchangeRedPoint()
	end
}

-- 踏雪寻梅每日礼包
RedPointHelper._FUNC_WINTER_SNOWMAN_DAILY_GIFT = {
	mainRP = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		return SnowHelper.hasDailyGiftUnlockRedPoint()
	end
}

-- 踏雪寻梅-每日任务
RedPointHelper._FUNC_WINTER_SNOWMAN_TASK = {
	mainRP = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		return SnowHelper.hasTaskRewardRedPoint()
	end
}

-- 踏雪寻梅-碎碎冰
RedPointHelper._FUNC_WINTER_SNOWMAN_ICE_CUBE = {
    mainRP = function()
        local IceCrushHelper = require("app.scene.view.snow/iceCrush.IceCrushHelper")
        local SnowHelper = require("app.scene.view.snow.SnowHelper")
        return SnowHelper.hasIceGameRedPoint() or SnowHelper.hasGiftRedPoint()
    end
}

-- 钓鱼
RedPointHelper._FUNC_FISHING = {
	mainRP = function()
		local FishingHelper = require("app.scene.view.fishing.FishingHelper")
		return FishingHelper.getFishingRedPoint()
	end	
}

RedPointHelper._FUNC_LIAR_BAR = {
	mainRP = function()
		local redValue1 = function()
			return G_UserData:getLiarBar():checkAchieveTaskRedPoint()
		end 
		return redValue1() or G_UserData:getLiarBar():isOpen()
	end
}

-- 元宵活动
RedPointHelper._FUNC_YUANXIAO_FESTIVAL = {
	mainRP = function()
		local YuanxiaoFestivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
		return YuanxiaoFestivalHelper.hasRedPoint()
	end
}

-- 元宵活动--每日任务
RedPointHelper._FUNC_YUANXIAO_TASK = {
	mainRP = function()
		local YuanxiaoFestivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
		return YuanxiaoFestivalHelper.hasDailyTaskRedPoint()
	end
}

-- 元宵活动--每日礼包
RedPointHelper._FUNC_YUANXIAO_GIFT = {
	mainRP = function()
		local YuanxiaoFestivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
		return YuanxiaoFestivalHelper.hasDailyGiftRedPoint()
	end
}

-- 元宵活动-- 商店总入口
RedPointHelper._FUNC_YUANXIAO_SHOPMAIN = {
	mainRP = function()
		local YuanxiaoFestivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
		return YuanxiaoFestivalHelper.hasShopRedPoint()
	end
}

-- 元宵活动--砸金蛋
RedPointHelper._FUNC_YUANXIAO_DROP = {
	mainRP = function()
		local YuanxiaoFestivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
		return YuanxiaoFestivalHelper.hasEggRedPoint()
	end
}

--元宵活动--猜灯谜
RedPointHelper._FUNC_YUANXIAO_SIGN = {
	mainRP = function()
		local YuanxiaoFestivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
		return YuanxiaoFestivalHelper.hasLenternRiddleRed()
	end
}

--元宵活动--做元宵
RedPointHelper._FUNC_YUANXIAO_MADE = {
	mainRP = function()
		local YuanxiaoFestivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
		return YuanxiaoFestivalHelper.hasMadeRedPoint()
	end
}

--元宵活动--点花灯
RedPointHelper._FUNC_YUANXIAO_LGNITE = {
	mainRP = function()
        local IgniteHelper = require("app.scene.view.yuanxiaoFestival/ignite.IgniteHelper")
		return IgniteHelper.isNewStageRedPoint() or IgniteHelper.getFirstNotReceivedAward() > 0
	end
}


-- 荒神圣纹
RedPointHelper._FUNC_PET_RECYCLE_GLYPH = {
	mainRP = function()
		return G_UserData:getPetRecycle():showRedPoint()
	end
}

-- 夏日派对活动
RedPointHelper._FUNC_SUMMER = {
	mainRP = function()
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		return Summer2Helper.haveRedPoint()
	end
}

-- 绝学系统
RedPointHelper._FUNC_SUPERPOWER = {
	
	
	mainRP = function()
		
		local isSuperpowerOpen = FunctionCheck.funcIsOpened(FunctionConst.FUNC_SUPERPOWER)
		if not isSuperpowerOpen then
			return 
		end
		
		return RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SUPERPOWER, "discernRP") or
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SUPERPOWER, "bagRP") or
			RedPointHelper.isModuleSubReach(FunctionConst.FUNC_SUPERPOWER, "enshrineRP")
	end,
	discernRP = function()
		
		
		local superpowerData = G_UserData:getSuperpowerData()
		local realizing = superpowerData:getRealizingSuperpower()
		if not realizing then
			local list = superpowerData:getSuperpowerList()
			for _, unitData in pairs(list) do
				if not unitData:isMaxLevel() then
					return true
				end
			end
			return false
		end
		if realizing:isMaxLevel() then
			local list = superpowerData:getSuperpowerList()
			for _, unitData in pairs(list) do
				if not unitData:isMaxLevel() and unitData:getId() ~= realizing:getId() then
					return true
				end
			end
		end
		if superpowerData:isCanBreakthrough() then
			return true
		end
		return false
	end,
	bagRP = function()
		local superpowerData = G_UserData:getSuperpowerData()
		local fragmentList = G_UserData:getFragments():getSuperpowerFragment()
		for _, frag in pairs(fragmentList) do
			local SuperpowerBase = require("app.config.superpower_base")
			local count = frag:getNum() or 0
			local needCount = frag:getConfig().fragment_num or 999
			if count >= needCount then
				return true
			end
		end
		local list = superpowerData:getSuperpowerList()
		for _, unitData in pairs(list) do
			if not unitData:isMaxStar() then
				local materials = superpowerData:getStarUpMaterials(unitData:getId())
				local SuperpowerStarUp = require("app.config.superpower_star_up")
				local config = SuperpowerStarUp.get(unitData:getBaseID(), unitData:getStar())
				if config then
					local needNum = config.cost_num or 1
					if #materials >= needNum then
						return true
					end
				end
			end
			
		end
		return false
	end,
	enshrineRP = function()
		local superpowerData = G_UserData:getSuperpowerData()
		local SuperpowerEnshrine = require("app.config.superpower_enshrine")
		local playerLevel = G_UserData:getBase():getLevel()
		
		local getEnshrineList = superpowerData:getEnshrineList()

		local function sameType(unit)
			for k, v in pairs(getEnshrineList) do
				if v:getConfig().type == unit:getConfig().type then
					return true
				end
			end
			return false
		end
		
		for i = 1, 5 do
			local slotConfig = SuperpowerEnshrine.get(i)
			if slotConfig and playerLevel >= slotConfig.unlock_level then
				local enshrined = superpowerData:getEnshrineBySlot(i)
				if not enshrined then
					local list = superpowerData:getSuperpowerList()
					for _, unitData in pairs(list) do
						if unitData:getStageLv() >= 1 and not unitData:isEnshrined() and not sameType(unitData) then
							return true
						end
					end
				else
					local list = superpowerData:getSuperpowerList()
					for _, unitData in pairs(list) do
						if unitData:getStageLv() > 0 and unitData:getConfig().color > enshrined:getConfig().color  and not unitData:isEnshrined()
							and unitData:getConfig().type == enshrined:getConfig().type then
							return true
						end
					end
				end
			end
		end
		return false
	end,
}


RedPointHelper._FUNC_LAUNCH_BONUS = {
	mainRP = function()
		local LaunchBonusHelper = require("app.scene.view.launchBonus.LaunchBonusHelper")
		return LaunchBonusHelper.showRedPoint()
	end
}

--资源追赶红点
RedPointHelper._FUNC_CHASE_REWARD = {
	--资源追赶主入口红点：资源找回有可领取奖励 OR 特权找回有可购买体力/精力次数 OR 玩法追赶有新增/未查看玩法名片
	mainRP = function(params)
		local ChaseHelper = require("app.scene.view.chase.ChaseHelper")
		return ChaseHelper.hasRedPoint()
	end,
	--资源追赶-资源找回子页红点：有可领取的奖励
	resRP = function(params)
		local ChaseHelper = require("app.scene.view.chase.ChaseHelper")
		return ChaseHelper.hasResRewardCanGet()
	end,
	--玩法追赶子页红点：有未查看/新增的玩法名片
	funcRP = function(params)
		local ChaseHelper = require("app.scene.view.chase.ChaseHelper")
		return ChaseHelper.hasFuncRewardRedPoint()
	end,
	--特权找回子页红点：有可购买体力/精力次数的特权
	privilegeRP = function(params)
		local ChaseHelper = require("app.scene.view.chase.ChaseHelper")
		return ChaseHelper.hasPrivilegeRedPoint()
	end
}

-- 下载有礼
RedPointHelper._FUNC_DOWNLOAD_REWARD = {
	mainRP = function(params)
		local DownloadRewardHelper = require("app.scene.view.welfare.downloadReward.DownloadRewardHelper")
		return DownloadRewardHelper.hasRedPoint()
	end,
}

RedPointHelper._FUNC_LIBRARY = {

	mainRP = function(params)

		local LibraryStageConst = require("app.const.LibraryStageConst")
		local dailyAwardStatus = G_UserData:getLibraryStage():getDailyAwardStatus()
		if dailyAwardStatus ==LibraryStageConst.DAILY_AWARD_NOT_GET then
			return true
		end

		local bag = G_UserData:getLibraryPackage():isRedPointShow()
		if bag then
			return true
		end

		return false
	end,
}

-- 巅峰竞技
RedPointHelper._FUNC_PEAKPVP_MAIN = {
	mainRP = function(params)
		local PeakPvpHelper = require("app.scene.view.peakPvp.PeakPvpHelper")
		return PeakPvpHelper.hasRedPoint()
	end,
}

-- 刮刮乐
RedPointHelper._FUNC_TICKET = {
	mainRP = function(params)
		local TicketHelper = require("app.scene.view.ticket.TicketHelper")
		return TicketHelper.haveRedPoint()
	end,
}

--神装冲刺
RedPointHelper._FUNC_EQUIPMENT_ACTIVITY_SPRINT = {
	mainRP = function(params)
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		local config = ActSprintHelper.getSprintInfoByFunctionId(FunctionConst.FUNC_EQUIPMENT_ACTIVITY)
		local bVisible1 = ActSprintHelper.isTaskRedPointByFuncName(config.function_id, 1)
		local bVisible2 = ActSprintHelper.isTaskRedPointByFuncName(config.function_id, 2)
		local bVisible3 = ActSprintHelper.isPassRedPointByFuncName(config.function_id)
		return bVisible1 or bVisible2 or bVisible3
	end,
}

--荒神冲刺
RedPointHelper._FUNC_PET_ACTIVITY_SPRINT = {
	mainRP = function(params)
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		local config = ActSprintHelper.getSprintInfoByFunctionId(FunctionConst.FUNC_PET_ACTIVITY)
		local bVisible1 = ActSprintHelper.isTaskRedPointByFuncName(config.function_id, 1)
		local bVisible2 = ActSprintHelper.isTaskRedPointByFuncName(config.function_id, 2)
		local bVisible3 = ActSprintHelper.isPassRedPointByFuncName(config.function_id)
		return bVisible1 or bVisible2 or bVisible3
	end,
}
--战灵冲刺
RedPointHelper._FUNC_BATTLE_SOUL_GACHA_SPRINT = {
	mainRP = function(params)
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		local config = ActSprintHelper.getSprintInfoByFunctionId(FunctionConst.FUNC_BATTLE_SOUL_GACHA)
		local bVisible1 = ActSprintHelper.isTaskRedPointByFuncName(config.function_id, 1)
		local bVisible2 = ActSprintHelper.isTaskRedPointByFuncName(config.function_id, 2)
		local bVisible3 = ActSprintHelper.isPassRedPointByFuncName(config.function_id)
		return bVisible1 or bVisible2 or bVisible3
	end,
}
--仙藏冲刺
RedPointHelper._FUNC_MYTHIC_EQUIPMENT_SUMMON_SPRINT = {
	mainRP = function(params)
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		local config = ActSprintHelper.getSprintInfoByFunctionId(FunctionConst.FUNC_MYTHIC_EQUIPMENT_SUMMON)
		local bVisible1 = ActSprintHelper.isTaskRedPointByFuncName(config.function_id, 1)
		local bVisible2 = ActSprintHelper.isTaskRedPointByFuncName(config.function_id, 2)
		local bVisible3 = ActSprintHelper.isPassRedPointByFuncName(config.function_id)
		return bVisible1 or bVisible2 or bVisible3
	end,
}

--重逢福利
RedPointHelper._FUNC_RETURN_WELFARE = {
	mainRP = function(params)
		return G_UserData:getReturnWelfare():hasRedPoint(FunctionConst.FUNC_RETURN_WELFARE)
	end,
}

--金将返利
RedPointHelper._FUNC_FANTASY_SERVER_GOLD_REWARD = {
	mainRP = function(params)
		local GoldRebateHelper = require("app.scene.view.fantasyServer.rebate.GoldRebateHelper")
		local bVisible1 = GoldRebateHelper.isSignRedPoint()
		local bVisible2 = GoldRebateHelper.isRechargeRedPoint()
		return bVisible1 or bVisible2
	end,
}


--鸿蒙冲刺
RedPointHelper._FUNC_SPECIAL_DRAW_SPRINT = {
	mainRP = function(params)
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		local config = ActSprintHelper.getSprintInfoByFunctionId(FunctionConst.FUNC_SPECIAL_DRAW)
		local bVisible1 = ActSprintHelper.isTaskRedPointByFuncName(config.function_id, 1)
		local bVisible2 = ActSprintHelper.isTaskRedPointByFuncName(config.function_id, 2)
		return bVisible1 or bVisible2
	end,
}
RedPointHelper._FUNC_FUND_MOUNT_TREE = {
	mainRP = function(params)
		return G_UserData:getTreasureTreeFund():hasRedPoint()
	end,
}

RedPointHelper._FUNC_FUND_TREASURE_TREE = {
	mainRP = function(params)
		return G_UserData:getTreasureTreeFund():hasRedPoint()
	end,
}

return RedPointHelper
