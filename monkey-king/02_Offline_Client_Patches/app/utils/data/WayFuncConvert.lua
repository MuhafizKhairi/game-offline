--跳转界面函数
--根据function_level  的id 做函数映射
--代码结构上看起来比较清晰，不用一堆if else
local FunctionConst = require("app.const.FunctionConst")
local WayFuncConvert = {}
local ShopConst = require("app.const.ShopConst")
local DataConst = require("app.const.DataConst")
local TopBarStyleConst = require("app.const.TopBarStyleConst")
function WayFuncConvert.getReturnFunc(funcId)
	local funcName = FunctionConst.getFuncName(funcId)

	local retFunc = WayFuncConvert["_" .. funcName]
	if retFunc ~= nil and type(retFunc) == "function" then
		return retFunc
	end
	return nil
end

-- 龙宫夺宝
function WayFuncConvert._FUNC_EQUIPMENT_ACTIVITY()
	local returnFunc = function(...)
		G_SceneManager:showScene("fish")
	end
	return returnFunc
end

-- 龙宫夺宝商店
function WayFuncConvert._FUNC_EQUIPMENT_ACTIVITY_SOPE()
	local returnFunc = function(...)
		G_SceneManager:showScene("fishShop")
	end
	return returnFunc
end

-- 红包
function WayFuncConvert._FUNC_GUILD_REDPACKET()
	local returnFunc = function(...)
		require("app.scene.view.guildRedPacket.PopupGuildRedPacket").new():openWithAction()
	end
	return returnFunc
end

--福利
function WayFuncConvert._FUNC_WELFARE()
	local returnFunc = function(actId)
		local ActivityConst = require("app.const.ActivityConst")
		G_SceneManager:showScene("activity",actId,ActivityConst.VIEW_TYPE_WELFARE)
	end
	return returnFunc
end

-- 灵虚组队邀请列表
function WayFuncConvert._FUNC_INVITATION_LIST()
	local returnFunc = function(...)
		require("app.scene.view.multiDungeon.PopupMultiDungeonInviteList").new():openWithAction()
	end
	return returnFunc
end

-- 灵虚副本
function WayFuncConvert._FUNC_MULTIDUNGEON()
	local returnFunc = function(...)
		-- G_Prompt:showTip(Lang.get("lang_function_not_open"))
		G_SceneManager:showScene("multiDungeon")
		--G_SceneManager:showPhyScene("dungeon")
	end
	return returnFunc
end

-- 灵虚副本地图
function WayFuncConvert._FUNC_MULTIDUNGEON_PLAY()
	local returnFunc = function(...)
		-- G_Prompt:showTip(Lang.get("lang_function_not_open"))
		G_SceneManager:showScene("dungeon")
	end
	return returnFunc
end

-- 主城灵脉，进入矿战
function WayFuncConvert._FUNC_MINE_CRAFT()
	local returnFunc = function(...)
		logWarn("[ 点击灵脉，进入矿战 ]")

		local signal = nil
		local function onMsgCallBack()
			if signal then
				signal:remove()
			end

			local MineCraftHelper = require("app.scene.view.mineCraft.MineCraftHelper")
			MineCraftHelper.enterMineOnce = true
			G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
			
			
			local finish = MineCraftHelper.isSeasonFinish()

			if finish then
				G_SceneManager:showScene("mineFinish")
			else
				MineCraftHelper.initMinePreloads()
				local imgSrcs = MineCraftHelper.getMinePreloads()
				local imgNum = #imgSrcs
				local imgIndex = 0
				for i, v in ipairs(imgSrcs) do
					display.loadImage(
						v,
						function()
							imgIndex = imgIndex + 1
							if imgIndex >= imgNum then
								G_SceneManager:showScene("mineCraft")
							end
						end
					)
				end
			end
		end
		signal = G_SignalManager:add(SignalConst.EVENT_GET_MINE_WORLD, onMsgCallBack)
		G_UserData:getMineCraftData():clearAllMineUser()
		G_UserData:getMineCraftData():c2sGetMineWorld()
	end
	return returnFunc
end

-- 矿战主城快捷入口
function WayFuncConvert._FUNC_MINE_CRAFT_PROMPT()
	local returnFunc = function(...)
		local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
		WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_MINE_CRAFT)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MINE_CRAFT_PROMPT2()
	local returnFunc = function(...)
		local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
		WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_MINE_CRAFT)
	end
	return returnFunc
end

-- 进入灵脉，打开矿战特权
function WayFuncConvert._FUNC_MINE_CRAFT_VIP()
	local returnFunc = function(...)
		local signal = nil
		local function onMsgCallBack()
			if signal then
				signal:remove()
			end
			
			G_UserData:getUserSetting():setMineVipPromptBefore()
			local MineCraftHelper = require("app.scene.view.mineCraft.MineCraftHelper")
			MineCraftHelper.enterMineOnce = true
			G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)


			local finish = MineCraftHelper.isSeasonFinish()

			if finish then
				G_SceneManager:showScene("mineFinish")
			else
				MineCraftHelper.initMinePreloads()
				local imgSrcs = MineCraftHelper.getMinePreloads()
				local imgNum = #imgSrcs
				local imgIndex = 0
				for i, v in ipairs(imgSrcs) do
					display.loadImage(
						v,
						function()
							imgIndex = imgIndex + 1
							if imgIndex >= imgNum then
								G_SceneManager:showScene("mineCraft",0,0,true)
							end
						end
					)
				end
			end
		end
		signal = G_SignalManager:add(SignalConst.EVENT_GET_MINE_WORLD, onMsgCallBack)
		G_UserData:getMineCraftData():clearAllMineUser()
		G_UserData:getMineCraftData():c2sGetMineWorld()
	end
	return returnFunc
end

-- 矿战大地图，攻城拔寨
function WayFuncConvert._FUNC_MINE_ATTACK(mineFinish)
	local returnFunc = function(...)
		local PopupMineAttack = require("app.scene.view.mineCraft.PopupMineAttack").new(mineFinish)
		PopupMineAttack:openWithAction2()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_OFFICIAL()
	local returnFunc = function(noGaussiar)
		local PopupOfficialUpView = require("app.scene.view.official.PopupOfficialUpView").new(noGaussiar)
		PopupOfficialUpView:open()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SYSTEM_SET()
	local returnFunc = function(...)
		local PopupPlayerDetail = require("app.scene.view.playerDetail.PopupPlayerDetail").new()
		PopupPlayerDetail:openWithAction2()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HERO_SKIN()
	local returnFunc = function(heroData)
		G_SceneManager:showScene("heroSkin", heroData)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_CONVERT()
	local returnFunc = function(...)
		G_SceneManager:showScene("transform")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MAIN_STRONGER(...)
	local returnFunc = function(...)
		G_SceneManager:showScene("stronger")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_BECOME_STRONGER()
	local returnFunc = function(...)
		G_SceneManager:showScene("stronger")
	end
	return returnFunc
end

-- 邮件
function WayFuncConvert._FUNC_MAIL()
	local returnFunc = function(...)
		local popup = require("app.scene.view.mail.PopupMailView").new()
		popup:openWithAction2()
	end
	return returnFunc
end

-- 邮件快捷
function WayFuncConvert._FUNC_MAIL_1()
	return WayFuncConvert._FUNC_MAIL()
end

function WayFuncConvert._FUNC_MAIL_RED(...)
	return WayFuncConvert._FUNC_MAIL(...)
end

function WayFuncConvert._FUNC_RECHARGE()
	local returnFunc = function(...)
		local ActivityConst = require("app.const.ActivityConst")
		local sceneName = G_SceneManager:getRunningSceneName()
		local beforeScene = G_SceneManager:getSceneStackName(G_SceneManager:getSceneStackSize() - 1) 
		if sceneName == "activity" or beforeScene == "activity" then
			G_SceneManager:replaceSceneWithParams("activity", ActivityConst.ACT_ID_ACT_RECHARGEN)
		else
			G_SceneManager:showScene("activity",ActivityConst.ACT_ID_ACT_RECHARGEN)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECYCLE()
	local returnFunc = function(recoryId)
		local RecoveryUIHelper = require("app.scene.view.recovery.RecoveryUIHelper")
		local index = RecoveryUIHelper.getTabIndexByTabId(recoryId)
		G_SceneManager:showScene("recovery", index)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MORE()
	local returnFunc = function(params)
		local popupMoreLogic = require("app.scene.view.main.PopupMoreLogic").new(params)
		popupMoreLogic:open()
	end
	return returnFunc
end
function WayFuncConvert._FUNC_ADVENTURE()
	local returnFunc = function(...)
		local runningSceneName = G_SceneManager:getRunningSceneName()
		if runningSceneName == "chapter" then
			print("已经处于冒险大地图界面了，不再跳进去")
			return
		end
		G_SceneManager:showScene("chapter")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TEAM()
	local returnFunc = function(...)
		G_SceneManager:showScene("team")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HAND_BOOK()
	local returnFunc = function(...)
		G_SceneManager:showScene("handbook", nil)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HAND_BOOK_HERO()
	local returnFunc = function(...)
		G_SceneManager:showScene("handbookHero", ...)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HAND_BOOK_EQUIPMENT()
	local returnFunc = function(...)
		local HandBookConst = require("app.const.HandBookConst")
		G_SceneManager:showScene("handBookEquipItem", HandBookConst.EQUIP_ITEM_TAB_ID_EQUIPMENT)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HAND_BOOK_SKILL_BAG()
	local returnFunc = function(...)
		local HandBookConst = require("app.const.HandBookConst")
		G_SceneManager:showScene("handBookEquipItem", HandBookConst.EQUIP_ITEM_TAB_ID_SKILL_BAG)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HAND_BOOK_AWAKEN()
	local returnFunc = function(...)
		G_SceneManager:showScene("handBookAwaken")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_AWAKE_BAG()
	local returnFunc = function()
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local index = PackageHelper.getPackageAwarkTabIndx()
		G_SceneManager:showScene("package", index)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ITEM_BAG(touchBag)
	local returnFunc = function(subIndex)
		local PackageViewConst = require("app.const.PackageViewConst")
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local index = PackageHelper.getIndexByTabType(PackageViewConst.TAB_ITEM)
		logWarn(" WayFuncConvert._FUNC_KEEPSAKE_BAG " .. index)
		G_SceneManager:showScene("package", index, subIndex,touchBag)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_KEEPSAKE_BAG()
	local returnFunc = function(...)
		local PackageViewConst = require("app.const.PackageViewConst")
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local index = PackageHelper.getIndexByTabType(PackageViewConst.TAB_KEEPSAKE)
		logWarn(" WayFuncConvert._FUNC_KEEPSAKE_BAG " .. index)
		G_SceneManager:showScene("package", index)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RUNES_BAG()
	local returnFunc = function(...)
		local PackageViewConst = require("app.const.PackageViewConst")
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local index = PackageHelper.getIndexByTabType(PackageViewConst.TAB_RUNES)
		logWarn(" WayFuncConvert._FUNC_RUNES_BAG " .. index)
		G_SceneManager:showScene("package", index)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PET_EQUIPMENT_BAG()
	local PackageViewConst = require("app.const.PackageViewConst")
	local PackageHelper = require("app.scene.view.package.PackageHelper")
	local index = PackageHelper.getIndexByTabType(PackageViewConst.TAB_PET_EQUIP)
	G_SceneManager:showScene("package", index)
end

function WayFuncConvert._FUNC_PET_EQUIPMENT_DROP()
	local returnFunc = function(callBack)
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		local isOpen,tips = FunctionCheck.funcIsOpened(FunctionConst.FUNC_PET_EQUIPMENT_DROP)
		if not isOpen then
			G_Prompt:showTip(tips)
			return
		end
		
		local scene = G_SceneManager:getRunningScene()
		
		local sceneName = scene:getName()
		if sceneName == "petPosition" or sceneName == "petStage" then
			local pop = scene:getPopupByName("PetEquipWishView")
			if pop then
				G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
				return
			end
		end
		
		if scene:getPopupByName("PetEquipWishView") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		
		local PetEquipWishView = require("app.scene.view.petEquipWish.PetEquipWishView")
		local pop = PetEquipWishView.new(callBack)
		pop:open()
	end
	return returnFunc
end
--任务入口
function WayFuncConvert._FUNC_MISSION()
	local returnFunc = function(...)
		G_SceneManager:showScene("dailyMission")
	end
	return returnFunc
end

--日常任务入口
function WayFuncConvert._FUNC_DAILY_MISSION()
	local returnFunc = function(...)
		G_SceneManager:showScene("dailyMission")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ACHIEVEMENT()
	local returnFunc = function(...)
		G_SceneManager:showScene("achievement", 1)
	end
	return returnFunc
end

-- 跳转装备列表
function WayFuncConvert._FUNC_EQUIP_LIST()
	local returnFunc = function(...)
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local PackageViewConst = require("app.const.PackageViewConst")
		if G_SceneManager:getRunningSceneName() == "package" then
			local package = G_SceneManager:getRunningScene():getSceneView()
			package:changeTabView(PackageHelper.getIndexByTabType(PackageViewConst.TAB_EQUIPMENT))
		else
			G_SceneManager:showScene("package", PackageHelper.getIndexByTabType(PackageViewConst.TAB_EQUIPMENT))
		end
	end
	return returnFunc
end

-- 跳转装备列表（结算页）
function WayFuncConvert._FUNC_STRONGER_EQUIP()
	local returnFunc = function(needReplace)
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local PackageViewConst = require("app.const.PackageViewConst")
		if G_SceneManager:getRunningSceneName() == "package" then
			local package = G_SceneManager:getRunningScene():getSceneView()
			package:changeTabView(PackageHelper.getIndexByTabType(PackageViewConst.TAB_EQUIPMENT))
		else
			if needReplace then
				G_SceneManager:replaceSceneWithParams("package", PackageHelper.getIndexByTabType(PackageViewConst.TAB_EQUIPMENT))
			else
				G_SceneManager:showScene("package", PackageHelper.getIndexByTabType(PackageViewConst.TAB_EQUIPMENT))
			end
		end
	end
	return returnFunc
end

-- 跳转到器灵
function WayFuncConvert._FUNC_STRONGER_TREASURE()
	local returnFunc = function(needReplace)
		if needReplace then
			G_SceneManager:replaceSceneWithParams("artifactSoul")
		else
			G_SceneManager:showScene("artifactSoul")
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_INSTRUMENT_LIST()
	local returnFunc = function(...)
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local PackageViewConst = require("app.const.PackageViewConst")
		if G_SceneManager:getRunningSceneName() == "package" then
			local package = G_SceneManager:getRunningScene():getSceneView()
			package:changeTabView(1)
		else
			G_SceneManager:showScene("package", 1)
		end
	end
	return returnFunc
end

-- 跳转到神将
function WayFuncConvert._FUNC_HERO_LIST()
	local returnFunc = function(...)
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local PackageViewConst = require("app.const.PackageViewConst")
		if G_SceneManager:getRunningSceneName() == "package" then
			local package = G_SceneManager:getRunningScene():getSceneView()
			package:changeTabView(PackageHelper.getIndexByTabType(PackageViewConst.TAB_HERO))
		else
			G_SceneManager:showScene("package", PackageHelper.getIndexByTabType(PackageViewConst.TAB_HERO))
		end
	end
	return returnFunc
end

-- 跳转到神将（结算）
function WayFuncConvert._FUNC_STRONGER_HERO()
	local returnFunc = function(needReplace)
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local PackageViewConst = require("app.const.PackageViewConst")

		if needReplace then
			G_SceneManager:replaceSceneWithParams("team")
		else
			G_SceneManager:showScene("team")
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TEAM_SLOT1(pos)
	pos = pos or 1
	local returnFunc = function(...)
		local state = G_UserData:getTeam():getStateWithPos(pos)
		local TeamConst = require("app.const.TeamConst")
		local PopupChooseHeroHelper = require("app.ui.popup.PopupChooseHeroHelper")
		if state == TeamConst.STATE_HERO then
			G_SceneManager:showScene("team", pos)
		elseif state == TeamConst.STATE_OPEN then
			local isEmpty = PopupChooseHeroHelper.checkIsEmpty(PopupChooseHeroHelper.FROM_TYPE1)
			if isEmpty then
				G_Prompt:showTip(Lang.get("hero_popup_list_empty_tip" .. PopupChooseHeroHelper.FROM_TYPE1))
			else
				local callBack = function(heroId, pos)
					local TeamViewHelper = require("app.scene.view.team.TeamViewHelper")
					TeamViewHelper.changeHeroCallBack(heroId, pos)
				end
				local popup =
					require("app.scene.view.heroChoose.PopupHeroChoose").new(pos, PopupChooseHeroHelper.FROM_TYPE1, callBack)
				popup:openWithAction()
			end
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TEAM_SLOT2()
	return WayFuncConvert._FUNC_TEAM_SLOT1(2)
end
function WayFuncConvert._FUNC_TEAM_SLOT3()
	return WayFuncConvert._FUNC_TEAM_SLOT1(3)
end
function WayFuncConvert._FUNC_TEAM_SLOT4()
	return WayFuncConvert._FUNC_TEAM_SLOT1(4)
end
function WayFuncConvert._FUNC_TEAM_SLOT5()
	return WayFuncConvert._FUNC_TEAM_SLOT1(5)
end
function WayFuncConvert._FUNC_TEAM_SLOT6()
	return WayFuncConvert._FUNC_TEAM_SLOT1(6)
end

function WayFuncConvert._FUNC_TEAM_OTHER()
	return WayFuncConvert._FUNC_TEAM_SLOT1(1)
end

function WayFuncConvert._FUNC_NEW_STAGE()
	local ChapterConst = require("app.data.chapter.ChapterConst")
	local returnFunc = function(...)
		local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
		local chaperId = ChapterDataHelper.getMainChapterId()
		G_SceneManager:showScene("stageMain", chaperId)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FIGHT_SCENE()
	return WayFuncConvert._FUNC_NEW_STAGE()
end

function WayFuncConvert._FUNC_XIANHE_NPC()
	return WayFuncConvert._FUNC_NEW_STAGE()
end

function WayFuncConvert._FUNC_XIANHE_AVATAR()
	return WayFuncConvert._FUNC_NEW_STAGE()
end

function WayFuncConvert._FUNC_DAILY_STAGE()
	local returnFunc = function(...)
		G_SceneManager:showScene("dailyChallenge")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FAIR_BATTLE()
	local returnFunc = function(...)
		local FairBattleHelper = require("app.scene.view.fairBattle.FairBattleHelper")
		local isOpened = FairBattleHelper.checkIsOpened()
		if not isOpened then
			return
		end
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "fairBattle" then
			G_SceneManager:showScene("fairBattle")
		else
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FAIR_FIGHT_SHOP()
	local returnFunc = function(...)
        local openTime = G_UserData:getFairBattle():getStartTime()
        local endTime = G_UserData:getFairBattle():getEndTime()
        local curTime = G_ServerTime:getTime()
        if curTime < openTime or curTime > endTime then
            G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
            return false
        end

        if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
            G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
            return false
        end

        local TopBarStyleConst = require("app.const.TopBarStyleConst")
        G_SceneManager:showScene("activityShop", ShopConst.SHOP_FAIR_BATTLE_SHOP, TopBarStyleConst.STYLE_FAIR_BATTLE_SHOP)
		
		return true
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FAIR_BATTLE_ICON()
	local returnFunc = function(...)
		G_SceneManager:showScene("fairBattle")
	end
	return returnFunc
end

-- 跳转到招募
function WayFuncConvert._FUNC_DRAW_HERO()
	local returnFunc = function(fromWayPopup)
		if not fromWayPopup then
			local FunctionCheck = require("app.utils.logic.FunctionCheck")
			if FunctionCheck.funcIsOpened(FunctionConst.FUNC_HENSHIN_ACTIVITY) or
                FunctionCheck.funcIsOpened(FunctionConst.FUNC_EQUIPMENT_ACTIVITY) or 
                FunctionCheck.funcIsOpened(FunctionConst.FUNC_MYTHIC_EQUIPMENT_SUMMON) then
				if G_SceneManager:getRunningSceneName() == "drawCardSelect" then
					G_SceneManager:showScene("drawCard")
				else
					G_SceneManager:showScene("drawCardSelect")
				end
			else
				G_SceneManager:showScene("drawCard")
			end
		else
			G_SceneManager:showScene("drawCard")
		end
	end
	return returnFunc
end

-- 跳转到普通招募
function WayFuncConvert._FUNC_RECRUIT_NORMAL()
	local returnFunc = function(...)
		local TYPE_NORMAL = 1 --普通招募
		G_SceneManager:showScene("drawCard", TYPE_NORMAL)
	end
	return returnFunc
end

-- 跳转到高级招募
function WayFuncConvert._FUNC_RECRUIT_HIGH()
	local returnFunc = function(...)
		local TYPE_GOLD = 2 --高级招募
		G_SceneManager:showScene("drawCard", TYPE_GOLD)
	end
	return returnFunc
end

-- 跳转到招募（结算页使用）
function WayFuncConvert._FUNC_STRONGER_CALL()
	local returnFunc = function(needReplace)
		if needReplace then
			G_SceneManager:replaceSceneWithParams("drawCard")
		else
			G_SceneManager:showScene("drawCard")
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SHOP_SCENE()
	local returnFunc = function(...)
		logWarn("WayFuncConvert._FUNC_SHOP_SCENE")
		G_SceneManager:showScene("shop")
	end
	return returnFunc
end

--器灵
function WayFuncConvert._FUNC_ARTIFACT_SOUL()
	local returnFunc = function(...)
		logWarn("WayFuncConvert._FUNC_ARTIFACT_SOUL")
		G_SceneManager:showScene("artifactSoul")
		-- G_SceneManager:showScene("shop")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_EQUIP_SHOP()
	local returnFunc = function(...)
		G_SceneManager:showScene("shop", ShopConst.EQUIP_SHOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SIEGE_SHOP()
	local returnFunc = function(...)
		G_SceneManager:showScene("shop", ShopConst.INSTRUMENT_SHOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PET_SHOP(...)
	-- body
	local returnFunc = function(...)
		G_SceneManager:showScene("shop", ShopConst.PET_SHOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HORSE_SHOP()
	local returnFunc = function(...)
		G_SceneManager:showScene("shop", ShopConst.HORSE_SHOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HERO_SHOP()
	local returnFunc = function(...)
		G_SceneManager:showScene("shop", ShopConst.HERO_SHOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GUILD_SHOP()
	local returnFunc = function(...)
		local isInGuild = G_UserData:getGuild():isInGuild()
		if isInGuild == false then
			G_Prompt:showTip(Lang.get("lang_guild_shop_no_open"))
		else
			G_SceneManager:showScene("shop", ShopConst.GUILD_SHOP)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ARENA_SHOP(tab)
	local returnFunc = function(...)
		G_SceneManager:showScene("shop", ShopConst.ARENA_SHOP,tab)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_AWAKE_SHOP()
	local returnFunc = function(...)
		G_SceneManager:showScene("shop", ShopConst.AWAKE_SHOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_KEEPSAKE_SHOP()
	local returnFunc = function(...)
		G_SceneManager:showScene("shop", ShopConst.KEEPSAKE_SHOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_AUCTION(params)
	local returnFunc = function(params)

		local scene = G_SceneManager:getRunningScene()
		local name = scene:getName()
		if name == "auction" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		G_SceneManager:showScene("auction", -1, params)
	end
	return returnFunc
end
function WayFuncConvert._FUNC_ARENA()
	local returnFunc = function(...)
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		if not FunctionCheck.funcIsOpened(FunctionConst.FUNC_ARENA) then
			return
		end
		G_SceneManager:showScene("arena")
	end
	return returnFunc
end

--装备强化界面
function WayFuncConvert._FUNC_EQUIP_TRAIN_TYPE1()
	local returnFunc = function(...)
		local firstEquipId = G_UserData:getBattleResource():getFirstEquipId()
		if not firstEquipId then
			G_Prompt:showTip(Lang.get("equipment_strengthen_fetch_equip_hint"))
		else
			local EquipTrainHelper = require("app.scene.view.equipTrain.EquipTrainHelper")
			if EquipTrainHelper.isOpen(FunctionConst.FUNC_EQUIP_TRAIN_TYPE1) == false then
				return
			end
			G_SceneManager:showScene("equipTrain", firstEquipId)
		end
	end
	return returnFunc
end

--装备强化界面-精炼
function WayFuncConvert._FUNC_EQUIP_TRAIN_TYPE2()
	local returnFunc = function(...)
		local firstEquipId = G_UserData:getBattleResource():getFirstEquipId()
		if not firstEquipId then
			G_Prompt:showTip(Lang.get("equipment_strengthen_fetch_equip_hint"))
		else
			local EquipTrainHelper = require("app.scene.view.equipTrain.EquipTrainHelper")
			if EquipTrainHelper.isOpen(FunctionConst.FUNC_EQUIP_TRAIN_TYPE2) == false then
				return
			end
			local EquipConst = require("app.const.EquipConst")
			G_SceneManager:showScene("equipTrain", firstEquipId, EquipConst.EQUIP_TRAIN_REFINE)
		end
	end
	return returnFunc
end

--游历游历
function WayFuncConvert._FUNC_TRAVEL()
	local returnFunc = function(...)
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		local isOpen = FunctionCheck.funcIsOpened(FunctionConst.FUNC_TRAVEL)
		if not isOpen then
			return
		end

		G_SceneManager:showScene("artifact")
	end
	return returnFunc
end

--游历10次
function WayFuncConvert._FUNC_EXPLORE_ROLL_TEN()
	return WayFuncConvert._FUNC_TRAVEL()
end

--兜率夺宝
function WayFuncConvert._FUNC_PVE_SIEGE()
	local returnFunc = function(...)
		G_SceneManager:showScene("rebel")
	end
	return returnFunc
end

-- 兜率夺宝（二级界面）
function WayFuncConvert._FUNC_PVE_SIEGE_SECOND()
	local returnFunc = function(...)
		G_SceneManager:showScene("rebel")
	end
	return returnFunc
end

--爬塔
function WayFuncConvert._FUNC_PVE_TOWER()
	local returnFunc = function(...)
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		if not FunctionCheck.funcIsOpened(FunctionConst.FUNC_PVE_TOWER) then
			return
		end
		G_SceneManager:showScene("tower")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FIRST_RECHARGE()
	local returnFunc = function(...)
		local firstPayView = G_SceneManager:getRunningScene():getPopupByName("PopupFirstPayView")
		if firstPayView then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		local OpenActHelper = require("app.scene.view.openAct.OpenActHelper")
		if OpenActHelper.checkOpen() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		if G_UserData:getAccumulatePayData():getTeamNum() == 1 then
			
			local PopupFirstPayView = require("app.scene.view.firstpay.PopupFirstPayView")
			local popup = PopupFirstPayView.new()
			popup:openWithAction2()
			
		elseif G_UserData:getAccumulatePayData():getTeamNum() == 2 then	
			local PopupFirstPayView2 = require("app.scene.view.firstpay.PopupFirstPayView2")
			local popup = PopupFirstPayView2.new()
			popup:openWithAction2()
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_LOGIN_GIFT()
	local returnFunc = function(...)
		local loginGiftView = G_SceneManager:getRunningScene():getPopupByName("PopupLoginGiftView")
		if loginGiftView then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local PopupLoginGiftView = require("app.scene.view.loginGift.PopupLoginGiftView")
		local popup = PopupLoginGiftView.new()
		popup:openWithAction2()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WEEK_ACTIVITY()
	local returnFunc = function(...)
		local PopupDay7Activity = require("app.scene.view.day7activity.DaySevenActivityView")
		local popup = PopupDay7Activity.new()
		popup:open()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WEEK_ACTIVITY2()
	local returnFunc = function(...)
		local DayWeek2ActivityView = require("app.scene.view.dayWeek2Activity.DayWeek2ActivityView")
		local popup = DayWeek2ActivityView.new()
		popup:open()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SPECIAL_BAGS_HERO_2505()
	local returnFunc = function(...)
		local PopupDirecSale = require("app.scene.view.direcSale.PopupDirecSale")
		local popup = PopupDirecSale.new()
		popup:open()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GUILD()
	local returnFunc = function(...)
		--local ParameterHelper = require("app.utils.ParameterHelper")
		local limitTime =  G_Parameter:get("guild_prepare_time")-- ParameterHelper.getInstance():get("guild_prepare_time")
		local curTime = G_ServerTime:getTime()
		local targetTime = G_UserData:getBase():getServer_open_time() + limitTime
		if targetTime > curTime then
			local popup = require("app.scene.view.guild.PopupGuildWaiting").new(targetTime)
			popup:openWithAction2()
			return
		end

		local isInGuild = G_UserData:getGuild():isInGuild()
		if isInGuild then
			G_SceneManager:showScene("guild")
		else
			local PopupGuildList = require("app.scene.view.guild.PopupGuildList")
			local signal = nil
			local function showDlg()
				local pop = PopupGuildList.new()
				pop.requested = PopupGuildList.requested
				pop:openWithAction2()
				PopupGuildList.requested = false
				if signal then
					signal:remove()
				end
			end
			signal = PopupGuildList.waitEnterMsg(PopupGuildList, showDlg)
		end
	end
	return returnFunc
end
function WayFuncConvert._FUNC_ACTIVITY()
	local returnFunc = function(...)
		local CustomActivityView = require("app.scene.view.customactivity.CustomActivityView")
		local popup = CustomActivityView.new()
		popup:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PVE_TERRITORY()
	local returnFunc = function(...)
		G_SceneManager:showScene("territory")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PATROL_AWARDS_ICON()
	return WayFuncConvert._FUNC_PVE_TERRITORY()
end

--跳转到第一章节第一个关
function WayFuncConvert._FUNC_TUTORIAL_JUMP_PVE()
	local returnFunc = function(...)
		G_SceneManager:popToRootAndReplaceScene("stage", 1)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TUTORIAL_JUMP_MAIN()
	local returnFunc = function(...)
		logWarn("FUNC_TUTORIAL_JUMP_MAIN")
		local scene, view = G_SceneManager:createScene("main")
		G_SceneManager:popToRootScene()
		G_SceneManager:replaceScene(scene)
	end
	return returnFunc
end

--跳转到第2章节第一个关
function WayFuncConvert._FUNC_TUTORIAL_JUMP_PVE2()
	local returnFunc = function(...)
		G_SceneManager:popToRootAndReplaceScene("stage")
	end
	return returnFunc
end

--跳转到第3章节第一个关
function WayFuncConvert._FUNC_TUTORIAL_JUMP_PVE3()
	local returnFunc = function(...)
		G_SceneManager:popToRootAndReplaceScene("stage")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TUTORIAL_TEAM_VIEW_SOLT1()
	local returnFunc = function(...)
		logWarn("FUNC_TUTORIAL_TEAM_VIEW_SOLT1")
		G_SceneManager:popToRootAndReplaceScene("team", 1)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_INDULGE()
	local returnFunc = function(...)
		--[[
		local UIPopupHelper = require("app.utils.UIPopupHelper")
		local TimeConst = require("app.const.TimeConst")
		if  G_UserData:getBase():getOnlineTime() >= TimeConst.INDULGE_TIME_01 then
			local isInStage2 = G_UserData:getBase():getOnlineTime() >= TimeConst.INDULGE_TIME_02
			local hintStr =  Lang.get(isInStage2 and "publish_require_indulge_hint02" or "publish_require_indulge_hint01")
			UIPopupHelper.popupNoticeDialog(hintStr)
		end
		]]
	end
	return returnFunc
end

-- 跳转到问卷调查
function WayFuncConvert._FUNC_QUESTION()
	local returnFunc = function()
		local UIPopupHelper = require("app.utils.UIPopupHelper")
		UIPopupHelper.popupQuestionDialog(
			function()
				local questionList = G_UserData:getQuestionnaire():getQuestionList()
				if #questionList > 0 then
					local queUnitData = questionList[1]
					G_NativeAgent:openURL(queUnitData:getUrl())
					G_UserData:getQuestionnaire():setSendedQid(queUnitData:getId())
					G_UserData:getQuestionnaire():c2sQuestionnaire(queUnitData:getId())
				end
			end
		)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RANK()
	local returnFunc = function(selectIndex)
		G_SceneManager:showScene("complexrankShow")
	end

	return returnFunc
end

function WayFuncConvert._FUNC_SHOPPING_FESTIVAL()
	local returnFunc = function(selectIndex)
		if G_UserData:getShopFes():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getShopFes():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene == "shopFes" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("shopFes")
	end

	return returnFunc
end

function WayFuncConvert._FUNC_SHOPPING_FESTIVAL_AUCTION()
	local returnFunc = function(selectIndex)
		if G_UserData:getShopFes():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getShopFes():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene == "shopFes/auction" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("shopFes/auction")
	end

	return returnFunc
end

function WayFuncConvert._FUNC_SHOPPING_FESTIVAL_GROUP()
	local returnFunc = function(selectIndex)
		if G_UserData:getShopFes():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getShopFes():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene == "shopFes/groupBuy" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("shopFes/groupBuy")
	end

	return returnFunc
end

function WayFuncConvert._FUNC_SHOPPING_FESTIVAL_PDD()
	local returnFunc = function()
		if G_UserData:getShopFes():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getShopFes():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local myGId = G_UserData:getGuild():getMyGuild().id
		if not myGId or myGId == 0 then
			G_Prompt:showTip(Lang.get("auction_no_guild"))
			return
		end
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene == "shopFes/pdd" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("shopFes/pdd")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WEST_LAKE_PARTY()
	local returnFunc = function()
		if G_UserData:getWestLake():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getWestLake():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene == "westLake" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("westLake")
	end

	return returnFunc
end

function WayFuncConvert._FUNC_WEST_LAKE_PARTY_CENTER(tabIndex)
	local returnFunc = function()
		if G_UserData:getWestLake():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getWestLake():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local have = G_SceneManager:getRunningScene():getPopupByName("PopupWestLakeGameCentre")
		if have then
			G_SignalManager:dispatch(SignalConst.EVENT_WEST_LAKE_TASK_JUMP_TAB, tabIndex)
			return
		end
		local pop = require("app.scene.view.westLakeCentre.PopupWestLakeGameCentre").new(tabIndex)
		pop:openWithAction()
	end

	return returnFunc
end

function WayFuncConvert._FUNC_WEST_LAKE_PARTY_SHOP()
	local returnFunc = function()
		if G_UserData:getWestLake():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getWestLake():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("activityShop", ShopConst.SHOP_WEST_LAKE, TopBarStyleConst.STYLE_WEST_LAKE_SHOP)
	end

	return returnFunc
end

function WayFuncConvert._FUNC_WEST_LAKE_PARTY_SKIN()
	return WayFuncConvert._FUNC_HERO_SKIN_ADV_PROMPT()	
end

function WayFuncConvert._FUNC_WEST_LAKE_PARTY_SHOOT()
	local returnFunc = function()
		if G_UserData:getWestLake():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getWestLake():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local have = G_SceneManager:getRunningScene():getPopupByName("PopupWestLakePitcherStart")
		if have then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local pop = require("app.scene.view.westLakePitcher.PopupWestLakePitcherStart").new()
		pop:openWithAction()
	end

	return returnFunc
end

function WayFuncConvert._FUNC_WEST_LAKE_PARTY_CHESS()
	local returnFunc = function()
		if G_UserData:getAnniversary():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getAnniversary():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local have = G_SceneManager:getRunningScene():getPopupByName("PopupNineGridChessMatch")
		if have then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local pop = require("app.scene.view.nineGridChess.PopupNineGridChessMatch").new()
		pop:openWithAction()
	end

	return returnFunc
end

function WayFuncConvert._FUNC_WEST_LAKE_PARTY_BOAT()
	local returnFunc = function()
		if G_UserData:getWestLake():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local WestLakeConfig = require("app.config.west_lake_config")
		local cfg = WestLakeConfig.get(4)
		local startTime = cfg.start_time + G_UserData:getWestLake():getStartTime()
		local funcInfo = require("app.config.function_level").get(FunctionConst.FUNC_WEST_LAKE_PARTY_BOAT)
		local buildName = funcInfo.name
		local curr_time = G_ServerTime:getTime()
		if curr_time < startTime then
			local date = G_ServerTime:getDateObject(startTime)
			local day = string.format("%d",date.day)
			local month = string.format("%d",date.month)
			G_Prompt:showTip(Lang.get("lang_westlake_build_open_tips", {name = buildName, month = month,day = day}))
			return
		end
		
		G_SceneManager:showScene("gameShip")
	end

	return returnFunc
end

--国庆活动
function WayFuncConvert._FUNC_NATIONAL_DAY(noTips)
	local returnFunc = function(noTips)
		if G_UserData:getNationalDay():getStartTime() > G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			end
			
			return
		end
		if G_UserData:getNationalDay():getEndTime() < G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			end
			
			return
		end
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene == "nationalDay" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("nationalDay")
		return true
	end

	return returnFunc
end

function WayFuncConvert._FUNC_NATIONAL_DAY_CENTER(tabIndex)
	local returnFunc = function()
		if G_UserData:getNationalDay():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getNationalDay():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local have = G_SceneManager:getRunningScene():getPopupByName("PopupNationalDayGameCentre")
		if have then
			G_SignalManager:dispatch(SignalConst.EVENT_NATIONAL_DAY_TASK_JUMP_TAB, tabIndex)
			return
		end
		local pop = require("app.scene.view.nationalDayCentre.PopupNationalDayGameCentre").new(tabIndex)
		pop:openWithAction()
	end

	return returnFunc
end

function WayFuncConvert._FUNC_NATIONAL_DAY_CENTER_SHOP()
	local returnFunc = function()
		if G_UserData:getNationalDay():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getNationalDay():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("activityShop", ShopConst.SHOP_WEST_LAKE, TopBarStyleConst.STYLE_WEST_LAKE_SHOP)
	end

	return returnFunc
end

function WayFuncConvert._FUNC_NATIONAL_DAY_SHOP()
	local returnFunc = function()
		if G_UserData:getNationalDay():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getNationalDay():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		local NationalDayHelper = require("app.scene.view.nationalDay.NationalDayHelper")
		local defaultTabIndex = NationalDayHelper.getShopDefaultTabIndex()
		G_SceneManager:showScene("nationalDayMarket/shop", ShopConst.SHOP_NATIONAL_DAY_SHOP, TopBarStyleConst.STYLE_NATIONAL_DAY_MARKET, defaultTabIndex)
		return true
	end

	return returnFunc
end

function WayFuncConvert._FUNC_NATIONAL_DAY_SKIN()
	return WayFuncConvert._FUNC_HERO_SKIN_ADV_PROMPT()	
end

function WayFuncConvert._FUNC_NATIONAL_DAY_SHOOT()
	local returnFunc = function()
		if G_UserData:getNationalDay():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getNationalDay():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local have = G_SceneManager:getRunningScene():getPopupByName("PopupNationalDayPitcherStart")
		if have then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local pop = require("app.scene.view.nationalDayPitcher.PopupNationalDayPitcherStart").new()
		pop:openWithAction()
	end

	return returnFunc
end

function WayFuncConvert._FUNC_NATIONAL_DAY_CHESS()
	local returnFunc = function()
		if G_UserData:getNationalDay():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getNationalDay():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local have = G_SceneManager:getRunningScene():getPopupByName("PopupNineGridChessMatch")
		if have then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local pop = require("app.scene.view.nineGridChess.PopupNineGridChessMatch").new("nationalDay")
		pop:openWithAction()
	end

	return returnFunc
end

--国庆活动 灯轮宝市
function WayFuncConvert._FUNC_NATIONAL_DAY_MARKET()
	local returnFunc = function()
		if G_UserData:getNationalDay():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getNationalDay():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		G_SceneManager:showScene("nationalDayMarket")
	end

	return returnFunc
end

function WayFuncConvert._FUNC_NATIONAL_DAY_GIFT_SHOP()
	local returnFunc = function()
		if G_UserData:getNationalDay():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getNationalDay():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local runningSceneName = G_SceneManager:getRunningSceneName()
		if runningSceneName == "nationalDayMarket" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_NATIONAL_DAY_GIFT_SHOP)
			return
		end
		G_SceneManager:showScene("nationalDayMarket", 2)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TOWER_RANK()
	local returnFunc = function()
		local ComplexRankConst = require("app.scene.view.complexrank.ComplexRankConst")
		G_SceneManager:showScene("complexrank", ComplexRankConst.TOWER_RANK)
	end

	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE1()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_HERO_REBORN)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE2()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_HERO)
	end
	return returnFunc
end

-- 神装回收
function WayFuncConvert._FUNC_RECOVERY_TYPE3()
	local returnFunc = function()
		G_SceneManager:showScene("recovery", FunctionConst.FUNC_RECOVERY_TYPE3)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE4()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_EQUIP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE5()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_5)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE6()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_6)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE7()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_7)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE8()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_8)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE9()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_9)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE10()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_HERO_REBORN0)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE11()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_HERO_REBORN1)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE12()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_HERO_REBORN2)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE13()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_HERO_REBORN3)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE14()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", RecoveryConst.RECOVERY_TYPE_HERO_REBORN4)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_TYPE18()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		G_SceneManager:showScene("recovery", FunctionConst.FUNC_RECOVERY_TYPE18)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_SOUL_TYPE2()
	local returnFunc = function()
		local scene = G_SceneManager:getRunningScene()
		local name = scene:getName()
		if name == "recovery" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", "RECOVERY_SOUL_TYPE2")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_SOUL_TYPE1()
	local returnFunc = function()
		local scene = G_SceneManager:getRunningScene()
		local name = scene:getName()
		if name == "recovery" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", "RECOVERY_SOUL_TYPE1")
	end
	return returnFunc
end


function WayFuncConvert._FUNC_RECOVERY_PET_EQUIPMENT_TYPE2()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "recovery" then
			G_SceneManager:showScene("recovery", FunctionConst.FUNC_RECOVERY_PET_EQUIPMENT_TYPE2)
		else
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		end
		
	end
	return returnFunc
end


function WayFuncConvert._FUNC_DINNER()
	local returnFunc = function(params)
		local ActivityConst = require("app.const.ActivityConst")
		G_SceneManager:showScene("activity",ActivityConst.WELFARE_ID_DINNER,ActivityConst.VIEW_TYPE_WELFARE)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ACTIVITY_RESOURCE_BACK()
	local returnFunc = function()
		local ActivityConst = require("app.const.ActivityConst")
		G_SceneManager:showScene("activity",ActivityConst.WELFARE_ID_RESOURCE_BACK,ActivityConst.VIEW_TYPE_WELFARE)
	end
	return returnFunc
end

-- 每日签到
function WayFuncConvert._FUNC_SIGN()
	local returnFunc = function()
		-- if not G_UserData:getDailySignin():checkSignFinish() then
		-- 	print("[ 能抽签，进入抽签页面 ]")
		-- 	-- 能抽签，进入抽签页面
		-- 	local DailySigninView = require("app.scene.view.dailySignin.DailySigninView")
		-- 	local signinView = DailySigninView.new()
		-- 	signinView:open()
		-- else
		-- 	-- 已经抽签完成，进入
		-- 	print("[ 抽签已完毕，进入展示奖励页面 ]")
		-- 	local PopupDailySigninResult = require("app.scene.view.dailySignin.PopupDailySigninResult")
		-- 	local resultView = PopupDailySigninResult.new()
		-- 	resultView:open()
		-- end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MONTHCARD()
	local returnFunc = function()

		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "activity" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return 
		end
		local ActivityConst = require("app.const.ActivityConst")
		G_SceneManager:showScene("activity", ActivityConst.ACT_ID_MONTHLY_CARD, ActivityConst.MONTHCARD)
	end
	return returnFunc
end

-- 每日签到快捷入口
function WayFuncConvert._FUNC_SIGN_1()
	return WayFuncConvert._FUNC_SIGN()
end

function WayFuncConvert._FUNC_TUTORIAL_JUMP_ARENA_AWARD()
	local ShopConst = require("app.const.ShopConst")
	local returnFunc = function()
		G_SceneManager:showScene("shop", ShopConst.ARENA_SHOP, ShopConst.ARENA_SHOP_SUB_AWARD)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WORLD_BOSS()
	local returnFunc = function()
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "worldBoss" then
			G_SceneManager:showScene("worldBoss")
		else
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		end
	end
	return returnFunc
end

-- 聊天
function WayFuncConvert._FUNC_CHAT()
	local returnFunc = function(channel, chatPlayerData, isPrivateInner)
		-- G_Prompt:showTip(Lang.get("module_not_open"))
		local ChatConst = require("app.const.ChatConst")
		local chatMainView = G_SceneManager:getRunningScene():getPopupByName("ChatMainView")
		if chatMainView then
			chatMainView:retain()
			chatMainView:removeFromParent()
			dump(chatPlayerData)
			chatMainView:refreshUI(channel, chatPlayerData,isPrivateInner)
			chatMainView:open()
			chatMainView:release()
		else
			local ChatMainView = require("app.scene.view.chat.ChatMainView")
			local popupChatMainView = ChatMainView.new(channel, chatPlayerData, isPrivateInner)
			popupChatMainView:open()
			popupChatMainView:setName("ChatMainView")
		end
	end
	return returnFunc
end

-- 私聊
function WayFuncConvert._FUNC_CHAT_1()
	return WayFuncConvert._FUNC_CHAT()
end

--领地援助
function WayFuncConvert._FUNC_RIOT_HELP()
	local returnFunc = function()
		G_SceneManager:showDialog("app.scene.view.territory.PopupTerritoryRiotHelp")
	end
	return returnFunc
end

--领地援助
function WayFuncConvert._FUNC_RIOT_INFO()
	local returnFunc = function()
		G_SceneManager:showScene("territory", true)
		-- G_SceneManager:showDialog("app.scene.view.territory.PopupTerritoryRiotInfo")
	end
	return returnFunc
end
--巡逻奖励
function WayFuncConvert._FUNC_PATROL_AWARDS()
	local returnFunc = function()
		G_SceneManager:showScene("territory")
	end
	return returnFunc
end
--暴动奖励
function WayFuncConvert._FUNC_RIOT_AWARDS()
	local returnFunc = function()
		G_SceneManager:showScene("territory", true)
	end
	return returnFunc
end
--暴动发生
function WayFuncConvert._FUNC_RIOT_HAPPEN()
	local returnFunc = function()
		G_SceneManager:showScene("territory", true)
	end
	return returnFunc
end

--每周礼包
function WayFuncConvert._FUNC_WEEKLY_GIFTPKG()
	local ActivityConst = require("app.const.ActivityConst")
	local returnFunc = function()
		G_SceneManager:showScene("activity", ActivityConst.ACT_ID_WEEKLY_GIFT_PKG,ActivityConst.VIEW_TYPE_ACT,ShopConst.HOT_SHOP.LIMIT_WEEK_SHOP)
	end
	return returnFunc
end

--每日礼包
function WayFuncConvert._FUNC_LUXURY_GIFTPKG()
	local ActivityConst = require("app.const.ActivityConst")
	local returnFunc = function()
		G_SceneManager:showScene("activity", ActivityConst.ACT_ID_LUXURY_GIFT_PKG,ActivityConst.VIEW_TYPE_ACT,ShopConst.HOT_SHOP.LIMIT_SHOP)
	end
	return returnFunc
end

--好友
function WayFuncConvert._FUNC_FRIEND()
	local returnFunc = function()
		G_SceneManager:showScene("friend")
		-- G_SceneManager:showDialog("app.scene.view.friend.FriendView")
	end
	return returnFunc
end

--阵容推荐
function WayFuncConvert._FUNC_TEAM_SUGGEST()
	local returnFunc = function()
		-- G_Prompt:showTip(Lang.get("module_not_open"))
		G_SceneManager:showScene("recommendedFormation")
	end
	return returnFunc
end

--军团捐献
function WayFuncConvert._FUNC_GUILD_CONTRIBUTION()
	local GuildConst = require("app.scene.view.guild.GuildConst")
	local returnFunc = function()
		local isInGuild = G_UserData:getGuild():isInGuild()
		if isInGuild then
			local UserCheck = require("app.utils.logic.UserCheck")
			if not UserCheck.checkGuildModuleIsOpen(GuildConst.CITY_CONTRIBUTION_ID) then
				return
			end

			local sceneName = G_SceneManager:getRunningSceneName()
			if sceneName ~= "guild" then
				----军团贡献建筑ID
				G_SceneManager:showScene("guild", GuildConst.CITY_CONTRIBUTION_ID)
			else
				--军团贡献建筑ID
				local view = G_SceneManager:getRunningScene():getSceneView()
				view:openBuild(GuildConst.CITY_CONTRIBUTION_ID)
			end
		else
			G_SceneManager:showDialog("app.scene.view.guild.PopupGuildListView")
		end
	end
	return returnFunc
end

--军团战
function WayFuncConvert._FUNC_GUILD_FIGHT()
	local returnFunc = function()
		-- G_SceneManager:showScene("countryboss")
	end
	return returnFunc
end

--军团副本
function WayFuncConvert._FUNC_GUILD_DUNGEON()
	local GuildConst = require("app.scene.view.guild.GuildConst")
	local returnFunc = function()
		local isInGuild = G_UserData:getGuild():isInGuild()
		if isInGuild then
			local UserCheck = require("app.utils.logic.UserCheck")
			if not UserCheck.checkGuildModuleIsOpen(GuildConst.CITY_DUNGEON_ID) then --军团副本ID
				return
			end

			local sceneName = G_SceneManager:getRunningSceneName()
			if sceneName ~= "guild" then
				G_SceneManager:showScene("guild", GuildConst.CITY_DUNGEON_ID)
			else
				local view = G_SceneManager:getRunningScene():getSceneView()
				view:openBuild(GuildConst.CITY_DUNGEON_ID)
			end
		else
			G_SceneManager:showDialog("app.scene.view.guild.PopupGuildListView")
		end
	end
	return returnFunc
end

--军团求援
function WayFuncConvert._FUNC_GUILD_HELP()
	local returnFunc = function()
		local isInGuild = G_UserData:getGuild():isInGuild()
		if isInGuild then
			local LogicCheckHelper = require("app.utils.LogicCheckHelper")
			if not LogicCheckHelper.funcIsOpened(FunctionConst.FUNC_GUILD_HELP) then
				return false
			end
			G_SceneManager:showScene("guildSupport")
		else
			local pop = require("app.scene.view.guild.PopupGuildList").new()
			pop:openWithAction2()
		end
	end
	return returnFunc
end

-- 军团答题
function WayFuncConvert._FUNC_GUILD_ANSWER()
	local returnFunc = function(...)
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "guildAnswer" then
			G_SceneManager:showScene("guildAnswer")
		else
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		end
	end
	return returnFunc
end

--阵营竞技
function WayFuncConvert._FUNC_CAMP_RACE()
	local returnFunc = function()
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "campRace" then
			G_SceneManager:showScene("campRace")
		else
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		end
	end
	return returnFunc
end

--阵营竞技新人王
function WayFuncConvert._FUNC_CAMP_RACE_CHAMPION()
	local returnFunc = function()
		G_SceneManager:showScene("campRace")
	end
	return returnFunc
end

--防沉迷
function WayFuncConvert._FUNC_AVOID_GAME()
	local returnFunc = function()
		G_RealNameService:openRealNameDlg()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PET_LIST(...)
	-- body
	local returnFunc = function()
		G_SceneManager:showScene("pet")
	end
	return returnFunc
end

-- 荒神站位选择
function WayFuncConvert._FUNC_PET_HOME(...)
	local returnFunc = function()
		G_SceneManager:showScene("petPosition")
	end
	return returnFunc
end

-- 荒神秘境
function WayFuncConvert._FUNC_PET_TOWER(...)
	local returnFunc = function()
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "petStage" then
			
			-- 荒神秘境入口，除了有开启等级，还有支线前置关卡需要通关
			local PetStageHelper = require("app.scene.view.petStage.PetStageHelper")
			local funcInfo = require("app.config.function_level").get(FunctionConst.FUNC_PET_TOWER)
			if not PetStageHelper.isWorldChapterNeedPass(funcInfo.story_stage) then
				-- 前置大支线关卡未开启
				G_Prompt:showTip(funcInfo.comment2)
				return
			end
			
			G_SceneManager:showScene("petStage")
		else
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		end
		
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PET_HELP(...)
	-- body
	local returnFunc = function()
		local PetConst = require("app.const.PetConst")
		local popupDlg = require("app.scene.view.petMain.PopupPetAttrAdd").new(PetConst.PET_DLG_HELP_ADD)
		popupDlg:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PET_HAND_BOOK(...)
	-- body
	local returnFunc = function()
		G_SceneManager:showScene("handbookPet")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PET_TEAM_SLOT(...)
	-- body
	local petTeamId = G_UserData:getBase():getOn_team_pet_id()

	return WayFuncConvert._FUNC_TEAM_SLOT1(7)
end

function WayFuncConvert._FUNC_PET_HELP_SLOT1(pos)
	pos = pos or 1
	local petList = G_UserData:getTeam():getPetIdsInHelpWithZero()
	local petId = petList[pos]
	dump(petId)
	if petId and petId > 0 then
		local returnFunc = function(...)
			local PetConst = require("app.const.PetConst")
			logWarn(" _FUNC_TEAM_SLOT  G_SceneManager:showScene(team) pos : " .. pos)
			G_SceneManager:showScene("petDetail", petId, PetConst.PET_RANGE_TYPE_3)
		end
		return returnFunc
	else
		local function changePetCallBack(petId, param, petData)
			G_UserData:getPet():c2sPetOnTeam(petId, 2, pos - 1)
		end

		local returnFunc = function()
			local PopupChoosePet = require("app.ui.popup.PopupChoosePet")
			local PopupChoosePetHelper = require("app.ui.popup.PopupChoosePetHelper")

			local isEmpty = PopupChoosePetHelper.checkIsEmpty(PopupChoosePetHelper.FROM_TYPE3, {petId})
			if isEmpty then
				G_Prompt:showTip(Lang.get("pet_popup_list_empty_tip" .. PopupChoosePetHelper.FROM_TYPE3))
			else
				local PopupChoosePet = PopupChoosePet.new()
				PopupChoosePet:setTitle(Lang.get("pet_help_replace_title"))
				PopupChoosePet:updateUI(PopupChoosePetHelper.FROM_TYPE3, changePetCallBack, petId)
				PopupChoosePet:openWithAction()
			end
		end
		return returnFunc
	end
end

function WayFuncConvert._FUNC_PET_HELP_SLOT2()
	return WayFuncConvert._FUNC_PET_HELP_SLOT1(2)
end
function WayFuncConvert._FUNC_PET_HELP_SLOT3()
	return WayFuncConvert._FUNC_PET_HELP_SLOT1(3)
end
function WayFuncConvert._FUNC_PET_HELP_SLOT4()
	return WayFuncConvert._FUNC_PET_HELP_SLOT1(4)
end
function WayFuncConvert._FUNC_PET_HELP_SLOT5()
	return WayFuncConvert._FUNC_PET_HELP_SLOT1(5)
end
function WayFuncConvert._FUNC_PET_HELP_SLOT6()
	return WayFuncConvert._FUNC_PET_HELP_SLOT1(6)
end

function WayFuncConvert._FUNC_PET_HELP_SLOT7()
	return WayFuncConvert._FUNC_PET_HELP_SLOT1(7)
end

function WayFuncConvert._FUNC_RECHARGE_REBATE()
	local returnFunc = function(...)
		local ActivityConst = require("app.const.ActivityConst")
		G_SceneManager:showScene("activity", ActivityConst.ACT_ID_ACCUMLATE_PAY_SIGN)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SILKBAG()
	local returnFunc = function()
		G_SceneManager:showScene("silkbag")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_CRYSTAL_SHOP()
	local returnFunc = function()
		local ShopConst = require("app.const.ShopConst")
		G_SceneManager:showScene("shop", ShopConst.SKILL_BAG_SHOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_AVATAR_MORE_BTN()
	local returnFunc = function()
		G_SceneManager:showScene("avatar")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HENSHIN_ACTIVITY()
	local returnFunc = function(...)
		-- local DrawActivityConst = require("app.const.DrawActivityConst")
		-- local curTime = G_ServerTime:getTime()
		-- local openTime = G_UserData:getDrawActivity():getActivityOpenTime(DrawActivityConst.DRAW_ACTIVE_TYPE_AVATAR)
		-- local endTime = G_UserData:getDrawActivity():getActivityEndTime(DrawActivityConst.DRAW_ACTIVE_TYPE_AVATAR)
		-- if curTime >= openTime and curTime <= endTime then
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		if FunctionCheck.funcIsOpened(FunctionConst.FUNC_HENSHIN_ACTIVITY) then
			G_SceneManager:showScene("avatarActivity")
		else
			G_Prompt:showTip(Lang.get("lang_function_not_open"))
		end
		-- else
		-- 	G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
		-- end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HENSHIN_ACTIVITY_SHOP()
	local returnFunc = function(...)
		-- local DrawActivityConst = require("app.const.DrawActivityConst")
		-- local curTime = G_ServerTime:getTime()
		-- local openTime = G_UserData:getDrawActivity():getActivityOpenTime(DrawActivityConst.DRAW_ACTIVE_TYPE_AVATAR)
		-- local endTime = G_UserData:getDrawActivity():getActivityEndTime(DrawActivityConst.DRAW_ACTIVE_TYPE_AVATAR)
		-- if curTime >= openTime and curTime <= endTime then
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		if FunctionCheck.funcIsOpened(FunctionConst.FUNC_HENSHIN_ACTIVITY) then
			G_SceneManager:showScene("avatarActShop", 1)
		else
			G_Prompt:showTip(Lang.get("lang_function_not_open"))
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_EQUIP_ACTIVITY()
	local returnFunc = function(...)
		-- local actUnitData = G_UserData:getCustomActivity():getEquipActivity()
		-- if actUnitData and G_UserData:getCustomActivity():isEquipActivityVisible() then
		-- 	local CustomActivityView = require("app.scene.view.customactivity.CustomActivityView")
		-- 	local popup = CustomActivityView.new(actUnitData:getAct_id())
		-- 	popup:openWithAction()
		-- else
		-- 	G_Prompt:showTip(Lang.get("customactivity_equip_act_not_open"))
		-- end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_EQUIP_ACTIVITY_SHOP()
	local returnFunc = function(...)
		local ShopConst = require("app.const.ShopConst")
		G_SceneManager:showScene("shop", ShopConst.INSTRUMENT_SHOP)
		-- local actUnitData = G_UserData:getCustomActivity():getEquipActivity()
		-- if actUnitData and G_UserData:getCustomActivity():isEquipActivityVisible() then
		-- 	G_SceneManager:showScene("equipActiveShop")
		-- else
		-- 	G_Prompt:showTip(Lang.get("customactivity_equip_act_not_open"))
		-- end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PET_ACTIVITY()
	local returnFunc = function(...)
		local runningSceneName = G_SceneManager:getRunningSceneName()
		if runningSceneName == "petWish" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("petWish")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PET_ACTIVITY_SHOP()
	local returnFunc = function(...)
		local actUnitData = G_UserData:getCustomActivity():getPetActivity()
		if actUnitData and G_UserData:getCustomActivity():isPetActivityVisible() then
			G_SceneManager:showScene("petActiveShop")
		else
			G_Prompt:showTip(Lang.get("customactivity_pet_act_not_open"))
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RUNNING_MAN(...)
	-- body
	logWarn("WayFuncConvert._FUNC_RUNNING_MAN")
	local returnFunc = function(...)
		-- body
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "runningMan" then
			G_SceneManager:showScene("runningMan")
		else
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		end
	end
	return returnFunc
end

--分享跳转
function WayFuncConvert._FUNC_SHARE_GO(...)
	-- body
	local returnFunc = function(...)
		local PopupShare = require("app.scene.view.share.PopupShare")
		local popup = PopupShare.new()
		popup:open()
		popup:setPosition(G_ResolutionManager:getDesignCCPoint())
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RUNNING_BET(...)
	-- body
	logWarn("WayFuncConvert.FUNC_RUNNING_BET")
	local returnFunc = function(...)
		local PopupRunningMan = require("app.scene.view.runningMan.PopupRunningMan")
		local popup = PopupRunningMan.new()
		popup:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ENEMY_REVENGE_LOG(...)
	-- body
	local returnFunc = function(...)
		local FriendConst = require("app.const.FriendConst")
		G_SceneManager:showScene("friend", FriendConst.ENEMY_LIST, true)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_COUNTRY_BOSS()
	local returnFunc = function(...)
		-- local isInGuild = G_UserData:getGuild():isInGuild()
		-- if not isInGuild then
		-- 	G_Prompt:showTip(Lang.get("country_boss_no_guild_tip"))
		-- 	return
		-- end
		logWarn("WayFuncConvert._FUNC_COUNTRY_BOSS()")
		local CountryBossHelper = require("app.scene.view.countryboss.CountryBossHelper")
		CountryBossHelper.enterCountryBossView()
	end
	return returnFunc
end

--门派战
function WayFuncConvert._FUNC_GUILD_WAR()
	local returnFunc = function()
		local myGuild = G_UserData:getGuild():getMyGuild()
		local needLevel = require("app.scene.view.guildWar.GuildWarHelper").Parameter["guild_lv_limit"]
		if not myGuild.id then
			G_Prompt:showTip(Lang.get("auction_no_guild"))
			return
		elseif myGuild.level < needLevel then
			G_Prompt:showTip(Lang.get("lang_guild_war_need_guild_level", {level = needLevel}))
			return
		end
		local ActivityLimitConst = require("app.const.ActivityLimitConst")
		local info = G_UserData:getActivityLimitData():getOneActivityLimitConfig(ActivityLimitConst.ACT_TYPE_GUILD_WAR)
		if info then
			if info.openState == ActivityLimitConst.STATE_COUNT_DOWN then
				G_SceneManager:showScene("guildWarMap", 2)
			else
				if G_SceneManager:getRunningScene():getPopupByName("PopupGuildWarEnter") then
					G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
				else
					local popup = require("app.scene.view.guildWar.PopupGuildWarEnter").new()
					popup:setName("PopupGuildWarEnter")
					popup:open()
				end
			end
		else
			G_Prompt:showTip(Lang.get("country_boss_open_tip"))
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HORSE()
	local returnFunc = function()
		G_SceneManager:showScene("horse")
	end
	return returnFunc
end

-- 八戒娶亲
function WayFuncConvert._FUNC_HORSE_RACE()
	local returnFunc = function()
		local HorseRaceConst = require("app.const.HorseRaceConst")
		local gameType = G_UserData:getHorseRaceData():getGame_type()
		if gameType == HorseRaceConst.GAME_TYPE_ANNIVERSARY2 then
			G_SceneManager:showDialog("app.scene.view.horseRace.PopupHorseRace2Entrance")
		elseif gameType == HorseRaceConst.GAME_TYPE_ANNIVERSARY3 then
			G_SceneManager:showDialog("app.scene.view.horseRace.PopupHorseRace3Entrance")
		else
			G_SceneManager:showDialog("app.scene.view.horseRace.PopupHorseRaceEntrance")
		end
	end
	return returnFunc
end

-- 周年庆拼图
function WayFuncConvert._FUNC_ANNIVERSARY_PUZZLE()
	local returnFunc = function()
		G_SceneManager:showDialog("app.scene.view.anniversaryPuzzle.PopupAnniversaryPuzzle")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_OPPO_FORUM(...)
	local returnFunc = function(...)
		if G_NativeAgent:hasForum() then
			G_NativeAgent:openForum()
		end
	end
	return returnFunc
end

--跨服个人竞技
function WayFuncConvert._FUNC_SINGLE_RACE()
	local returnFunc = function(...)
		G_SceneManager:showScene("single_race")
	end
	return returnFunc
end

--跨服个人竞技冠军
function WayFuncConvert._FUNC_SINGLE_RACE_CHAMPION()
	local returnFunc = function(...)
		G_SceneManager:showScene("single_race")
	end
	return returnFunc
end

--跨服军团战
function WayFuncConvert._FUNC_GUILD_CROSS_WAR(...)
	-- body
	local returnFunc = function(...)
		G_SceneManager:showScene("guildCrossWar")
	end
	return returnFunc
end

-- 玉魂
function WayFuncConvert._FUNC_EQUIP_TRAIN_TYPE3(...)
	-- body
	local returnFunc = function(...)
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		if not FunctionCheck.funcIsOpened(FunctionConst.FUNC_EQUIP_TRAIN_TYPE3) then
			return
		end
		-- local sceneName = G_SceneManager:getRunningSceneName()
		-- -- logWarn("WayFuncConvert._FUNC_EQUIP_TRAIN_TYPE3 "..scenename)
		-- if sceneName~="package" then
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local PackageViewConst = require("app.const.PackageViewConst")
		local tabIndex = PackageHelper.getIndexByTabType(PackageViewConst.TAB_JADESTONE)
		G_SceneManager:showScene("package", tabIndex) -- 跳到
		-- else
		-- 	G_Prompt:showTip("")
		-- end
	end
	return returnFunc
end

-- 军团演武列表
function WayFuncConvert._FUNC_GUILD_MEMBER_LIST(...)
	local returnFunc = function(...)
		-- body
		local isInGuild = G_UserData:getGuild():isInGuild()
		if isInGuild then
			local GuildConst = require("app.scene.view.guild.GuildConst")
			G_SceneManager:showScene("guildRoutine", GuildConst.TAB_MEMBER)
		else
			G_SceneManager:showDialog("app.scene.view.guild.PopupGuildListView")
		end
	end
	return returnFunc
end

-- 主城福利
function WayFuncConvert._FUNC_ACT_WELFARE()
	local returnFunc = function(...)
		G_SceneManager:showScene("activity", ...)
	end
	return returnFunc
end

-- 副本星星排行榜
function WayFuncConvert._FUNC_STORY_STAR_RANK(...)
	local returnFunc = function(...)
		G_SceneManager:showScene("complexrank", ...)
	end
	return returnFunc
end

--神将养成
function WayFuncConvert._FUNC_HERO_TRAIN(...)
	local returnFunc = function(...)
		G_SceneManager:showScene("heroTrain")
	end

	return returnFunc
end

--神将养成页签1
function WayFuncConvert._FUNC_HERO_TRAIN_TYPE1()
	local returnFunc = function(...)
		local HeroConst = require("app.const.HeroConst")
		G_SceneManager:showScene(
			"heroTrain",
			HeroConst.HERO_RANGE_TYPE_1,
			HeroConst.HERO_TRAIN_UPGRADE,
			G_UserData:getTeam():getHeroIdWithPos(2),
			G_UserData:getTeam():getHeroUnitDataInBattle()
		)
	end

	return returnFunc
end
--神将养成页签2
function WayFuncConvert._FUNC_HERO_TRAIN_TYPE2()
	local returnFunc = function(...)
		local HeroConst = require("app.const.HeroConst")
		G_SceneManager:showScene("heroTrain", nil, HeroConst.HERO_TRAIN_BREAK)
	end

	return returnFunc
end
--神将养成页签3
function WayFuncConvert._FUNC_HERO_TRAIN_TYPE3()
	local returnFunc = function(...)
		local heroId = G_UserData:getHero():getPackageList(0)[1]:getId()
		local HeroConst = require("app.const.HeroConst")
		G_SceneManager:showScene("heroTrain", nil, HeroConst.HERO_TRAIN_STAR, heroId)
	end

	return returnFunc
end

--法宝进阶
function WayFuncConvert._FUNC_INSTRUMENT_TRAIN_TYPE1()
	local returnFunc = function()
		--主角页
		G_UserData:getTeam():setCurPos(1)
		local heroId = G_UserData:getTeam():getHeroIdWithPos(1)
		local heroData = G_UserData:getHero():getUnitDataWithId(heroId)
		if heroData:getInstrument_active() == 1 then
			local InstrumentConst = require("app.const.InstrumentConst")
			G_SceneManager:showScene("instrumentTrain", heroData, InstrumentConst.INSTRUMENT_TRAIN_ADVANCE)
		else
			G_Prompt:showTip(Lang.get("instrument_no_wear_tip"))
		end
	end

	return returnFunc
end

--法宝灵纹
function WayFuncConvert._FUNC_INSTRUMENT_EQUIPMENT()
	local returnFunc = function()
		local InstrumentTrainHelper = require("app.scene.view.instrumentTrain.InstrumentTrainHelper")
		InstrumentTrainHelper.gotoFunc()
	end
	return returnFunc
end


--法宝升品
function WayFuncConvert._FUNC_INSTRUMENT_BREAK()
	local returnFunc = function()
		
	end

	return returnFunc
end

function WayFuncConvert._FUNC_ARENA_RANK_REWARD(...)
	local returnFunc = function(...)
		local PopupRankReward = require("app.scene.view.arena.PopupRankReward").new()
		PopupRankReward:openWithAction()
	end

	return returnFunc
end

function WayFuncConvert._FUNC_ARENA_REPORT(...)
	local returnFunc = function(...)
		G_SceneManager:showDialog("app.scene.view.arena.PopupArenaReport")
		-- local PopupArenaReport = require("app.scene.view.arena.PopupArenaReport").new()
		-- PopupArenaReport:openWithAction()
	end

	return returnFunc
end

function WayFuncConvert._FUNC_ARENA_RANK(...)
	local returnFunc = function(...)
		G_SceneManager:showDialog("app.scene.view.arena.PopupArenaRank")
	end

	return returnFunc
end

function WayFuncConvert._FUNC_ADD_VIT()
	local returnFunc = function(...)
		local PopupVitGuider = require("app.ui.popup.PopupVitGuider").new(DataConst.RES_VIT)
		PopupVitGuider:openWithAction()
	end

	return returnFunc
end

function WayFuncConvert._FUNC_ADD_SPRIT()
	local returnFunc = function(...)
		local PopupVitGuider = require("app.ui.popup.PopupVitGuider").new(DataConst.RES_SPIRIT)
		PopupVitGuider:openWithAction()
	end

	return returnFunc
end

function WayFuncConvert._FUNC_BAG_HERO()
	return WayFuncConvert._FUNC_HERO_LIST()
end

function WayFuncConvert._FUNC_BAG_ITEM()
	return WayFuncConvert._FUNC_ITEM_BAG()
end

function WayFuncConvert._FUNC_BAG_EQUIP()
	return WayFuncConvert._FUNC_EQUIP_LIST()
end

-- 限时活动，主城入口
function WayFuncConvert._FUNC_DEADLINE_ACTIVITY()
	local returnFunc = function(...)
		G_SceneManager:showScene("activityLimit")
	end

	return returnFunc
end

function WayFuncConvert._FUNC_HOME()
	local returnFunc = function(...)
		local funcInfo = require("app.config.function_level").get(FunctionConst.FUNC_HOME)
		if funcInfo.story_stage ~= 0 then
			local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
			local chapterUnitData = ChapterDataHelper.getGlobalChapterById(funcInfo.story_stage)
			if chapterUnitData and not chapterUnitData:isIs_pass() then
				G_Prompt:showTip(funcInfo.comment2)
				local scheduler = require("cocos.framework.scheduler")
	            scheduler.performWithDelayGlobal(function()
	                G_TutorialManager:removeTipLayer()
	            end, 0.5)
				return
			end
		end

		local scene = G_SceneManager:getRunningScene()
		if scene:getName() == "home" then
			local pop = scene:getPopupByName("PopupItemGuider")
			if pop then
				pop:close()
			end
		else
			G_SceneManager:showScene("home")
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HOME_ELIXIR()
	local returnFunc = function(...)
		local scene = G_SceneManager:getRunningScene()
		if scene:getName() == "home" then
			local pop = scene:getPopupByName("PopupItemGuider")
			if pop then
				pop:close()
			end
		else
			G_SceneManager:showScene("home", nil, FunctionConst.FUNC_HOME_ELIXIR)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_STORYSPINE_RESEARCH()
	local returnFunc = function(...)
		local popup = require("app.scene.view.hero.PopupHeroVote").new()
		popup:open()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_STAGE_DIFFICULT()
	local returnFunc = function()
        local ChapterConst = require("app.data.chapter.ChapterConst")
		G_SceneManager:showScene("eliteChapter",ChapterConst.CHAPTER_INDEX_ELITE)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_STAGE_SHIE()
	local returnFunc = function()
		local ChapterConst = require("app.data.chapter.ChapterConst")
		G_SceneManager:showScene("eliteChapter",ChapterConst.CHAPTER_INDEX_SHIE)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ANTI_ADDICTION()
	local returnFunc = function(...)
		local popup = require("app.scene.view.system.PopupAvoidInfo").new()
		popup:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FAVOURABILITY()
	local returnFunc = function(heroId)
		if heroId and type(heroId) == "number" then
			local heroUnit = G_UserData:getHero():getUnitDataWithId(heroId)
			if heroUnit then
				G_SceneManager:showScene("favorTrain", 1, 1, heroId)
			else
				G_SceneManager:showScene("favorDegree")
			end
		else
			G_SceneManager:showScene("favorDegree")
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ACT_LEVEL_DISCOUNT()
	local returnFunc = function(...)
		local PopupLevelGift = require("app.scene.view.activity.levelGift.PopupLevelGift")
		local popupLevelGift = PopupLevelGift.new()
		popupLevelGift:openWithAction()
	end

	return returnFunc
end

function WayFuncConvert._FUNC_PVE_CRUSADE()
	local returnFunc = function(...)
		
		if G_UserData:getCrusade():isShowCrusade() then
			G_UserData:getCrusade():saveClickCrusade(true)
		end
		G_SceneManager:showScene("crusadePve")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GOLD_BAG()
	local returnFunc = function(...)
		local popupGoldBag = require("app.scene.view.main.PopupGoldBag").new()
		popupGoldBag:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_KEEPSAKE()
	local returnFunc = function(...)
		local HeroConst = require("app.const.HeroConst")
		local heroId = G_UserData:getTeam():getHeroIdWithPos(1)
		G_SceneManager:showScene("heroTrain", HeroConst.HERO_RANGE_TYPE_2, HeroConst.HERO_TRAIN_KEEPSAKE, heroId)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SIGN_IN_REWARD()
	local returnFunc = function()
		local ActivityConst = require("app.const.ActivityConst")
		local sceneName = G_SceneManager:getRunningSceneName()
		local ActivityConst = require("app.const.ActivityConst")
		if sceneName == "activity" then
			G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB, ActivityConst.WELFARE_ID_MONTH_SIGNIN)
		else
			G_SceneManager:showScene("activity",ActivityConst.WELFARE_ID_MONTH_SIGNIN,ActivityConst.VIEW_TYPE_WELFARE)
		end
		
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HENSHIN()
	local returnFunc = function()
		G_SceneManager:showScene("avatar")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HENSHIN_HANDBOOK()
	local returnFunc = function()
		G_SceneManager:showScene("avatarHB")
	end
	return returnFunc
end

-- 太虚仙阵
function WayFuncConvert._FUNC_FAIRY_ARRAY(index)
	local returnFunc = function()
		G_SceneManager:showScene("fairyArray", index)
	end
	return returnFunc
end

--门派试练
function WayFuncConvert._FUNC_GUILD_CELEBRATE()
	local returnFunc = function()
		G_SceneManager:showScene("guildCelebrate")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SILKBAG_SHOP()
	local returnFunc = function()
		local ShopConst = require("app.const.ShopConst")
		G_SceneManager:showScene("shop", ShopConst.SKILL_BAG_SHOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MAGIC()
	local returnFunc = function(spellsId)
		if type(spellsId) == "boolean" then
			spellsId = nil
		end
		
		if spellsId then
			local cfg = require("app.config.magic_spell").get(spellsId)
			local SpellsConst = require("app.const.SpellsConst")
			if cfg.type == SpellsConst.TYPE2 then
				G_SceneManager:showScene("spellsFetter", cfg)
				return
			end
		end
		
		G_SceneManager:showScene("spells", spellsId)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SKILL_GENESIS_MAIN()
	
	local returnFunc = function()
		local SpellsConst = require("app.const.SpellsConst")
		G_SceneManager:showScene("spells", nil,SpellsConst.TYPE3)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GUILD_INSTANCE_BONE3HIT()
	local returnFunc = function()
		--local mmoViewData = G_UserData:getMMO():getBone3HitViewData()
		--local isOpen = mmoViewData:isOpen()
		--if isOpen then
			--G_UserData:getUserSetting():setActTipsWithFuncIdCall(FunctionConst.FUNC_GUILD_INSTANCE_BONE3HIT,true)
		--end
		G_SceneManager:showScene("bone3Hit")
	end
	return returnFunc
end

-- 跳转金玉满堂场景
function WayFuncConvert._FUNC_RICHKITTY()
    local returnFunc = function()
		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "cakeActivity" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("cakeActivity")
		end
	end
	return returnFunc
end

--主城换皮
function WayFuncConvert._FUNC_MAIN_SKIN()
	local returnFunc = function()
		G_SceneManager:showScene("mainSkin")
	end
	return returnFunc
end

--跳转全民法术
function WayFuncConvert._FUNC_PEOPLE_MAGIC()
	local returnFunc = function()
		local ActivityConst = require("app.const.ActivityConst")
		G_SceneManager:showScene("activity",ActivityConst.WELFARE_ID_PEOPLE_MAGIC,ActivityConst.VIEW_TYPE_WELFARE)
	end
	return returnFunc
end

--琼霄盛会
function WayFuncConvert._FUNC_ACT_GRANDFESTIVAL()
	local returnFunc = function()
		G_SceneManager:showScene("grandfestival")
	end
	return returnFunc
end

--琼霄舞台
function WayFuncConvert._FUNC_ACT_GRANDFESTIVAL_STAGE()
	local returnFunc = function()
		G_SceneManager:showScene("grandfestival/stage")
	end
	return returnFunc
end

--琼霄游戏
function WayFuncConvert._FUNC_ACT_GRANDFESTIVAL_GAME()
	local returnFunc = function()
		G_SceneManager:showScene("grandfestival/game")
	end
	return returnFunc
end

--琼霄盛会商店（蜃楼商会）
function WayFuncConvert._FUNC_ACT_GRANDFESTIVAL_SHOP()
	local returnFunc = function()
		local GrandfestivalHelper = require("app.scene.view.grandfestival.GrandfestivalHelper")
		local confg = GrandfestivalHelper.getResConfig()
        G_SceneManager:showScene("grandfestivalShop", ShopConst.SHOP_GF_ACT, confg.shop_top, 1)
	end
	return returnFunc
end

--九州问剑商店
function WayFuncConvert._FUNC_EXCALIBUR_SHOP()
	local returnFunc = function()
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("activityShop", ShopConst.SHOP_EXCALIBUR, TopBarStyleConst.STYLE_EXCALIBUR_SHOP)
	end
	return returnFunc
end

--FaceBook-主界面
function WayFuncConvert._FUNC_FACEBOOK_1()
	local returnFunc = function(...)
		require("app.ui.popup.PopupFaceBook").new():openWithAction()
	end
	return returnFunc
end

--FaceBook-更多
function WayFuncConvert._FUNC_FACEBOOK()
	--local returnFunc = function()
	--	local FaceBookConst = require("app.const.FaceBookConst")
	--	G_NativeAgent:openURL(FaceBookConst.FACEBOOK_LINK_URL)
	--end
	local returnFunc = function(...)
		require("app.ui.popup.PopupFaceBook").new():openWithAction()
	end
	return returnFunc
end

--Discord-主界面
function WayFuncConvert._FUNC_DISCORD_1()
	local returnFunc = function(...)
		local loadData = G_StorageManager:loadUser("main_discord_btn")
		loadData = loadData or {}
		loadData.isShowed = true
		G_StorageManager:saveWithUser("main_discord_btn",loadData)
		G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
		G_NativeAgent:openURL("https://discord.gg/cexPdDTute")
	end
	return returnFunc
end

--Discord-更多
function WayFuncConvert._FUNC_DISCORD()
	local returnFunc = function(...)
		local loadData = G_StorageManager:loadUser("main_discord_btn")
		loadData = loadData or {}
		loadData.isShowed = true
		G_StorageManager:saveWithUser("main_discord_btn",loadData)
		G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
		G_NativeAgent:openURL("https://discord.gg/cexPdDTute")
	end
	return returnFunc
end

--幸运转盘
function WayFuncConvert._FUNC_TURNTABLE()
	local returnFunc = function()
		G_SceneManager:showScene("turntableActivity")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WORLD_BOSS_1()
	local returnFunc = function()
		local ActivityLimitHelper = require("app.scene.view.activityLimit.ActivityLimitHelper")
		ActivityLimitHelper.setActivityLimitCallWithFuncId(FunctionConst.FUNC_WORLD_BOSS)

		G_SceneManager:showScene("worldBoss")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GUILD_ANSWER_1()
	local returnFunc = function(...)
		local ActivityLimitHelper = require("app.scene.view.activityLimit.ActivityLimitHelper")
		ActivityLimitHelper.setActivityLimitCallWithFuncId(FunctionConst.FUNC_GUILD_ANSWER)
		G_SceneManager:showScene("guildAnswer")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_CAMP_RACE_1()
	local returnFunc = function(...)
		local ActivityLimitHelper = require("app.scene.view.activityLimit.ActivityLimitHelper")
		ActivityLimitHelper.setActivityLimitCallWithFuncId(FunctionConst.FUNC_CAMP_RACE)
		G_SceneManager:showScene("campRace")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_COUNTRY_BOSS_1()
	local returnFunc = function(...)
		local ActivityLimitHelper = require("app.scene.view.activityLimit.ActivityLimitHelper")
		ActivityLimitHelper.setActivityLimitCallWithFuncId(FunctionConst.FUNC_COUNTRY_BOSS)
		local CountryBossHelper = require("app.scene.view.countryboss.CountryBossHelper")
		CountryBossHelper.enterCountryBossView()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SINGLE_RACE_1()
	local returnFunc = function(...)
		local ActivityLimitHelper = require("app.scene.view.activityLimit.ActivityLimitHelper")
		ActivityLimitHelper.setActivityLimitCallWithFuncId(FunctionConst.FUNC_SINGLE_RACE)
		G_SceneManager:showScene("single_race")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GUILD_CELEBRATE_1()
	local returnFunc = function(...)
		local ActivityLimitHelper = require("app.scene.view.activityLimit.ActivityLimitHelper")
		ActivityLimitHelper.setActivityLimitCallWithFuncId(FunctionConst.FUNC_GUILD_CELEBRATE)
		G_SceneManager:showScene("guildCelebrate")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GUILD_WAR_1()
	local returnFunc = function(...)	
		local ActivityLimitHelper = require("app.scene.view.activityLimit.ActivityLimitHelper")
		ActivityLimitHelper.setActivityLimitCallWithFuncId(FunctionConst.FUNC_GUILD_WAR)
		local myGuild = G_UserData:getGuild():getMyGuild()
		local needLevel = require("app.scene.view.guildWar.GuildWarHelper").Parameter["guild_lv_limit"]
		if not myGuild.id then
			G_Prompt:showTip(Lang.get("auction_no_guild"))
			return
		elseif myGuild.level < needLevel then
			G_Prompt:showTip(Lang.get("lang_guild_war_need_guild_level", {level = needLevel}))
			return
		end
		local ActivityLimitConst = require("app.const.ActivityLimitConst")
		local info = G_UserData:getActivityLimitData():getOneActivityLimitConfig(ActivityLimitConst.ACT_TYPE_GUILD_WAR)
		if info then
			if info.openState == ActivityLimitConst.STATE_COUNT_DOWN then
				G_SceneManager:showScene("guildWarMap", 2)
			else
				require("app.scene.view.guildWar.PopupGuildWarEnter").new():open()
			end
		else
			G_Prompt:showTip(Lang.get("country_boss_open_tip"))
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_BOUND_AWARD_1()
	local returnFunc = function(...)
		local PopupBindReward = require("app.ui.popup.PopupBindReward")
		local pop = PopupBindReward.new()
		pop:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_BOUND_AWARD()
	local returnFunc = function(...)
		local PopupBindReward = require("app.ui.popup.PopupBindReward")
		local pop = PopupBindReward.new()
		pop:openWithAction()
	end
	return returnFunc
end

--充值返还领取页面
function WayFuncConvert._FUNC_TEST_REBATE_2()
	local returnFunc = function()
		require("app.scene.view.welfare.rechargeRebate.PopupRechargeRebateAward").new():openWithAction()
	end
	return returnFunc
end

--哪吒总控
function WayFuncConvert._FUNC_GACHA_HERO()
	local returnFunc = function()
		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "gacha" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("gacha")
		end
	end
	return returnFunc
end

--哪吒祈愿商店
function WayFuncConvert._FUNC_GACHA_HERO_SHOP()
	local returnFunc = function()
		local GachaHelper = require("app.scene.view.gacha.GachaHelper")
		if not GachaHelper.isActivityOpen2() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		elseif GachaHelper.isOver() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "activityShop" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			local GachaHelper = require("app.scene.view.gacha.GachaHelper")
			local confg = GachaHelper.getConfig()
			G_SceneManager:showScene("activityShop", confg.shop_id, confg.shop_top)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GACHA_HERO_LIMITED_RECOVERY()
	local returnFunc = function()
		local GachaHelper = require("app.scene.view.gacha.GachaHelper")
		if not GachaHelper.isConvertOpen() then
			G_Prompt:showTip(Lang.get("lang_gacha_convert_tip6"))
			return
		-- elseif GachaHelper.isOver() then
		-- 	G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
		-- 	return
		end

		G_SceneManager:showScene("recovery", FunctionConst.FUNC_GACHA_HERO)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GACHA_HERO_BOSS()
	local returnFunc = function()
		local GachaHelper = require("app.scene.view.gacha.GachaHelper")
		if not GachaHelper.isActivityOpen2() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		elseif GachaHelper.isOver() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local lastTime = G_UserData:getGacha():getRebornStartTime() - G_ServerTime:getTime()
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		local isOpen, _, funcLevelInfo = FunctionCheck.funcIsOpened(FunctionConst.FUNC_GACHA_HERO_BOSS)
		if lastTime > 0 then
			local day, hour, min, sec = G_ServerTime:convertSecondToDayHourMinSecond(lastTime)
			if hour > 0 then
				G_Prompt:showTip(hour .. Lang.get("lang_gacha_boss_open1"))
			else
				min = min + 1
				G_Prompt:showTip(min .. Lang.get("lang_gacha_boss_open2"))
			end
			return
		elseif not isOpen then
			G_Prompt:showTip(Lang.get("lang_gacha_boss_open3", {level = funcLevelInfo.level}))
			return
		end

		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "gachaRebornTrial" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			local have = G_SceneManager:getRunningScene():getPopupByName("PopupGachaSelectRoom")
			if have then
				G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
				return
			end

			local PopupGachaSelectRoom = require("app.scene.view.gacha.PopupGachaSelectRoom")
			local signal = nil
			local function showDlg()
				local popup = PopupGachaSelectRoom.new()
				popup:open2()
				if signal then
					signal:remove()
				end
			end
			signal = PopupGachaSelectRoom.waitEnterMsg(PopupGachaSelectRoom, showDlg)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GACHA_HERO_STORY()
	local returnFunc = function()
		local GachaHelper = require("app.scene.view.gacha.GachaHelper")
		if not GachaHelper.isActivityOpen2() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		elseif GachaHelper.isOver() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		--重复弹窗，已经在剧情界面时，再次跳转会出现此问题
		if G_SceneManager:getRunningScene():getPopupByName("PopupGachaStoryEnter") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			require("app.scene.view.gachaStory.PopupGachaStoryEnter").new():open()
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GACHA_HERO_GACHA()
	local returnFunc = function()
		local GachaHelper = require("app.scene.view.gacha.GachaHelper")
		if not GachaHelper.isActivityOpen2() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		elseif GachaHelper.isOver() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "gachaDrawCardView" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("gachaDrawCardView")
		end
	end
	return returnFunc
end

-- 热销礼包
function WayFuncConvert._FUNC_HOT_BAGS(isJumpFromWelfare)
	isJumpFromWelfare = isJumpFromWelfare or false
	local returnFunc = function()
		local ActivityConst = require("app.const.ActivityConst")
		local sceneName = G_SceneManager:getRunningSceneName()
		if  not isJumpFromWelfare and sceneName == "activity" then
			G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB,FunctionConst.FUNC_HOT_BAGS)
		else
			G_SceneManager:showScene("activity",ActivityConst.ACT_ID_HOT_BAGS)
		end
		G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
	end
	return returnFunc
end

--活动充值
function WayFuncConvert._FUNC_ACT_RECHARGE(isJumpFromWelfare)
	isJumpFromWelfare = isJumpFromWelfare or false
	local returnFunc = function()
		local ActivityConst = require("app.const.ActivityConst")
		local sceneName = G_SceneManager:getRunningSceneName()
		
		if not isJumpFromWelfare and sceneName == "activity" then
			local sceneView = G_SceneManager:getRunningScene():getSceneView()
			local viewType = sceneView:getViewType()
			if viewType and viewType == ActivityConst.VIEW_TYPE_WELFARE then
				G_SceneManager:showScene("activity",ActivityConst.ACT_ID_ACT_RECHARGEN)
			else
				G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB,FunctionConst.FUNC_ACT_RECHARGE)
			end
		else
			G_SceneManager:showScene("activity",ActivityConst.ACT_ID_ACT_RECHARGEN)
		end
	end
	return returnFunc
end	

--限时活动礼包商店 捕鱼
function WayFuncConvert._FUNC_EQUIPMENT_ACTIVITY_GIFTSHOP()
	local returnFunc = function()
		local DrawActivityConst = require("app.const.DrawActivityConst")
		local isOpen = G_UserData:getDrawActivity():isActivityOpen(DrawActivityConst.DRAW_ACTIVE_TYPE_EQUIP)
		if not isOpen then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(DrawActivityConst.DRAW_ACTIVE_TYPE_EQUIP)
		PopupDrawShop:openWithAction2()
	end
	return returnFunc
end

--限时活动礼包商店 转盘
function WayFuncConvert._FUNC_TURNTABLE_GIFTSHOP()
	local returnFunc = function()
		local DrawActivityConst = require("app.const.DrawActivityConst")
		local isOpen = G_UserData:getDrawActivity():isActivityOpen(DrawActivityConst.DRAW_ACTIVE_TYPE_LUCK)
		if not isOpen then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(DrawActivityConst.DRAW_ACTIVE_TYPE_LUCK)
		PopupDrawShop:openWithAction2()
	end
	return returnFunc
end

--限时活动礼包商店 荒神
function WayFuncConvert._FUNC_PET_ACTIVITY_GIFTSHOP()
	local returnFunc = function()
		local DrawActivityConst = require("app.const.DrawActivityConst")
		local isOpen = G_UserData:getDrawActivity():isActivityOpen(DrawActivityConst.DRAW_ACTIVE_TYPE_PET)
		if not isOpen then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		
		local PetWishHelper = require("app.scene.view.petWish.PetWishHelper")
		local actCfg = PetWishHelper.getActivityCfg()
		local params = {}
		params.shopId = ShopConst.SHOP_PET_2
		params.topId = TopBarStyleConst.PET_SHOP
		params.petId = 7503
		params.isShopFix = true
		params.endTimeStyle = 2
		params.spineOffset = cc.p(0,240)
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil, params)
		PopupDrawShop:openWithAction2()
	end
	return returnFunc
end

--限时活动礼包商店 羲和之境
function WayFuncConvert._FUNC_HENSHIN_ACTIVITY_GIFTSHOP()
	local returnFunc = function()
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		if not FunctionCheck.funcIsOpened(FunctionConst.FUNC_HENSHIN_ACTIVITY) then
			G_Prompt:showTip(Lang.get("lang_function_not_open"))
			return
		end
		
		if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		
		-- local DrawActivityConst = require("app.const.DrawActivityConst")
		-- local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(DrawActivityConst.DRAW_ACTIVE_TYPE_AVATAR)
		-- PopupDrawShop:openWithAction2()
		
		local runningScene = G_SceneManager:getRunningScene()
		if runningScene:getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local ShopConst = require("app.const.ShopConst")
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		
		local params = {}
		params.shopId = ShopConst.SHOP_DRAW_ACTIVE_AVATAR
		params.topId = 412
		params.spineId = 4507
		params._spineOffset = cc.p(0,0)
		params.isShopFix = true
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil,params)
		PopupDrawShop:openWithAction2()
	end
	return returnFunc
end

-- 前往福利-皮肤
function WayFuncConvert._FUNC_HERO_SKIN_ADV_PROMPT()
	local returnFunc = function()
		
		-- 保存宣传页，下次不再提示
		local SkinSaledHelper = require("app.scene.view.welfare.skin_saled.SkinSaledHelper")
		local skinList = G_UserData:getSkinSaledData():getSkinList()
		SkinSaledHelper.saveSkinNotice(skinList)
		
		G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
		
		local ActivityConst = require("app.const.ActivityConst")
		G_SceneManager:showScene("activity",FunctionConst.FUNC_HERO_SKIN_ADV_1,ActivityConst.VIEW_TYPE_WELFARE)
	end
	return returnFunc
end

--功能手册
function WayFuncConvert._FUNC_FUNCTION_MANUAL()
	local returnFunc = function()
		G_SceneManager:showScene("functionManual")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HERO_SKIN_SHOP()
	local returnFunc = function()
		G_SceneManager:showScene("shop", ShopConst.SKIN_SHOP)
	end
	return returnFunc
end

--破境
function WayFuncConvert._FUNC_ASCENSION()
	local returnFunc = function(...)
		local HeroConst = require("app.const.HeroConst")
		G_SceneManager:showScene("heroTrain", nil, HeroConst.HERO_TRAIN_ASCENSION)
	end

	return returnFunc
end


--line
function WayFuncConvert._FUNC_LINE()
	local returnFunc = function(...)
		local popup = require("app.scene.view.main.PopupInviteLine").new()
		popup:open()
	end

	return returnFunc
end

-- 跳转觉醒
function WayFuncConvert._FUNC_HERO_AWAKEN(param)
	local returnFunc = function()
		local HeroSkin = require("app.config.hero_skin")
		local heroId = HeroSkin.get(param).hero_id
		local heroUnit = G_UserData:getHero():getUnitDataWithBaseId(heroId)
		if not heroUnit then
			G_Prompt:showTip(Lang.get("hero_list_no_get_tips"))
			return
		end
		
		local HeroConst = require("app.const.HeroConst")
		G_SceneManager:showScene("heroTrain",HeroConst.HERO_RANGE_TYPE_3,HeroConst.HERO_TRAIN_AWAKEN,heroUnit:getId())
	end
	return returnFunc
end

-- 千珏唤神令
function WayFuncConvert._FUNC_SEVENDAYS_GOODS(param)
	if param == true then
		--从左下角的小按钮进入的
		G_UserData:getUserSetting():setSevenGoodsEnter()
	end
	local returnFunc = function()
		local ActivityConst = require("app.const.ActivityConst")
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "activity" then
			G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB, ActivityConst.ACT_ID_SEVENDAYS_GOODS)
		else
			G_SceneManager:showScene("activity", ActivityConst.ACT_ID_SEVENDAYS_GOODS)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SEVENDAYS_GOODSPRO(param)
	if param == true then
		--从左下角的小按钮进入的
		local iActId = G_UserData:getSevenDayProGift():getActiveId()
		local openTime = G_UserData:getSevenDayProGift():getOpenTime(iActId)
		G_UserData:getUserSetting():setSevenGoodsProEnter(iActId, openTime)
	end
	local returnFunc = function()
		local ActivityConst = require("app.const.ActivityConst")
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "activity" then
			G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB, ActivityConst.ACT_ID_SEVENDAYS_GOODSPRO)
		else
			G_SceneManager:showScene("activity", ActivityConst.ACT_ID_SEVENDAYS_GOODSPRO)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FUND_TREASURE_TREE(param)
	if param == true then
		--从左下角的小按钮进入的
		local time = G_UserData:getTreasureTreeFund():getStartTime()
		G_UserData:getUserSetting():setTreasureTreeFundEntranceOnce(time)
	end
	local returnFunc = function()
		local ActivityConst = require("app.const.ActivityConst")
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "activity" then
			G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB, ActivityConst.ACT_ID_FUND_TREASURE_TREE)
		else
			G_SceneManager:showScene("activity", ActivityConst.ACT_ID_FUND_TREASURE_TREE)
		end
	end
	return returnFunc
end

--器灵宝石
function WayFuncConvert._FUNC_BAG_GEM()
	local returnFunc = function(...)
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local PackageViewConst = require("app.const.PackageViewConst")
		if G_SceneManager:getRunningSceneName() == "package" then
			local package = G_SceneManager:getRunningScene():getSceneView()
			package:changeTabView(PackageHelper.getIndexByTabType(PackageViewConst.TAB_ARTIFACT_GEM))
		else
			G_SceneManager:showScene("package", PackageHelper.getIndexByTabType(PackageViewConst.TAB_ARTIFACT_GEM))
		end
	end
	return returnFunc
end

--全服答题
function WayFuncConvert._FUNC_NEW_ANSWER()
	local returnFunc = function()
		G_SceneManager:showScene("guildServerAnswer")
	end
	return returnFunc
end

--欢庆佳节
function WayFuncConvert._FUNC_FESTIVAL_CELE()
	local returnFunc = function(...)
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "celebration" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		
		local fesId = G_UserData:getCeleData():getFesId()
		if not fesId or fesId <= 0 then
			G_Prompt:showTip(Lang.get("country_boss_open_tip"))
			return
		end
		
		
		local endTime = G_UserData:getCeleData():getEndTime() or 0
		if G_ServerTime:getTime() > endTime then
			G_Prompt:showTip(Lang.get("country_boss_open_tip"))
			return
		end
		
		G_SceneManager:showScene("celebration")
	end
	return returnFunc
end

--宝石迷阵
function WayFuncConvert._FUNC_GEM_MAZE()
	local returnFunc = function(...)
		G_SceneManager:showScene("mazeEnter")
	end
	return returnFunc
end

--高阶竞技场
function WayFuncConvert._FUNC_HIGH_ARENA()
	local returnFunc = function(...)
		G_SceneManager:showScene("highArena")
	end
	return returnFunc
end

-- 至宝
function WayFuncConvert._FUNC_SUPREME_TREASURE()
	local returnFunc = function(...)
		G_SceneManager:showScene("supremeTreasure")
	end
	return returnFunc
end

--家园邀约
function WayFuncConvert._FUNC_HOME_INVITE_ICON()
	local returnFunc = function(...)
		local layer = require("app.scene.view.homeInvite.PopupRequestLayer").new()
		layer:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HOME_INVITE_LEAVE_ICON()
	local returnFunc = function(...)
		
		local mails = G_UserData:getHomeInviteData():getLeaveMails()
		if not mails or #mails <= 0 then
			return
		end
		local HomeInviteHelper = require("app.scene.view.homeInvite.HomeInviteHelper")
		local inviteCfg = HomeInviteHelper.getHomeInviteCfg(mails[1].invite_id)
		local layer = require("app.scene.view.homeInvite.PopupLeaveLayer").new(inviteCfg)
		layer:openWithAction()
	end
	return returnFunc
end

--阵营石和法宝转化
function WayFuncConvert._FUNC_DISPLACE()
	local returnFunc = function(...)
		G_SceneManager:showScene("displace")
	end
	return returnFunc
end

--绑定公众号快捷入口
function WayFuncConvert._FUNC_WECHAT_BOUND_ICON()
    local returnFunc = function(...)
        local ActivityConst = require("app.const.ActivityConst")
        G_SceneManager:showScene("activity",ActivityConst.WELFARE_ID_WECHAT_BOUND,ActivityConst.VIEW_TYPE_WELFARE)
    end
    return returnFunc
end

function WayFuncConvert._FUNC_SPRING_FESTIVAL()
	local returnFunc = function(...)
		local FestivalConst = require("app.const.SpringFestivalConst")
		local sceneName = G_SceneManager:getRunningSceneName()
		local phase = G_UserData:getSpringFestival():getPhase()
		if phase == FestivalConst.YEAR_RABBIT then
			if sceneName == "springFestival" then
				G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
				return false
			end
			G_SceneManager:showScene("springFestival")
		elseif phase == FestivalConst.YEAR_DRAGON then
			if sceneName == "springFestival2" then
				G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
				return false
			end
			G_SceneManager:showScene("springFestival2")
		elseif phase == FestivalConst.YEAR_SNAKE then
			if sceneName == "springFestival3" then
				G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
				return false
			end
			G_SceneManager:showScene("springFestival3")
		elseif phase == FestivalConst.YEAR_HORSE then
			if sceneName == "springFestival3" then
				G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
				return false
			end
			G_SceneManager:showScene("springFestival3")
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SPRING_FESTIVAL_RAIN()
	local returnFunc = function(...)
		local phase = G_UserData:getSpringFestival():getPhase()
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "springFestival" or sceneName == "springFestival2" then
			local springFestivalRain = require("app.scene.view.springFestivalRain.PopupSpringFestivalRain").new()
			springFestivalRain:open()
		else
			if phase == 1 then
				G_SceneManager:showScene("springFestival", true)
			else
				G_SceneManager:showScene("springFestival2", FunctionConst.FUNC_SPRING_FESTIVAL_RAIN)
			end
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SPRING_FESTIVAL_YEAR_MONSTER()
	local returnFunc = function(...)
		
		local FestivalConst = require("app.const.SpringFestivalConst")
		local phase = G_UserData:getSpringFestival():getPhase()
		if phase == FestivalConst.YEAR_HORSE then
			local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
			festivalHelper.showMonster()
			return
		end
		
		local isOpened, msg = G_UserData:getSpringFestival():isFestivalBuildingOpened(FunctionConst.FUNC_SPRING_FESTIVAL_YEAR_MONSTER)
		if not isOpened then
			if msg then
				G_Prompt:showTip(msg)
			else
				G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			end
			return
		end
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "springFestivalMonster" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return false
		end
		G_SceneManager:showScene("springFestivalMonster")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SPRING_FESTIVAL_SKIN()
	return WayFuncConvert._FUNC_HERO_SKIN_ADV_PROMPT()
end

function WayFuncConvert:_FUNC_SPRING_FESTIVAL_SHOP()
	local returnFunc = function(...)
		if G_UserData:getSpringFestival():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getSpringFestival():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("activityShop", ShopConst.SHOP_SPRING_FESTIVAL, TopBarStyleConst.STYPE_SPRING_FESTIVAL_SHOP)
	end
	return returnFunc	
end

function WayFuncConvert:_FUNC_SPRING_FESTIVAL_LUCK()
	local returnFunc = function(...)
		local springFestivalLottery = require("app.scene.view.springFestivalLottery.PopupSpringFestivalLottery").new()
		springFestivalLottery:open()
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_SPRING_FESTIVAL_COUPLET()
	local returnFunc = function(data)
		G_SceneManager:showScene("springFestivalCouplet",data)
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_SPRING_FESTIVAL_SIGN()
	local returnFunc = function(...)
		if G_UserData:getSpringFestival():getStartTime() > G_ServerTime:getTime() then
			-- G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getSpringFestival():getEndTime() < G_ServerTime:getTime() then
			-- G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		require("app.scene.view.springFestivalSign.PopupSpringFestivalSign").new():openWithAction()
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_SPRING_FESTIVAL_TASK()
	local returnFunc = function(...)
		if G_UserData:getSpringFestival():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getSpringFestival():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local phase = G_UserData:getSpringFestival():getPhase()
		if phase == 1 then
			if G_SceneManager:getRunningScene():getPopupByName("PopupSpringFestivalTask") then
				G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
				return
			end
			local springFestivalLottery = require("app.scene.view.springFestivalTask.PopupSpringFestivalTask").new()
			springFestivalLottery:openWithAction()
		elseif phase == 2 then
			if G_SceneManager:getRunningScene():getPopupByName("PopupSpringFestivalTask2") then
				G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
				return
			end
			require("app.scene.view.springFestivalTask.PopupSpringFestivalTask2").new():open()
		end
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_SPRING_FESTIVAL_GAME()
	local returnFunc = function(...)
		local isOpened, msg = G_UserData:getSpringFestival():isFestivalBuildingOpened(FunctionConst.FUNC_SPRING_FESTIVAL_GAME)
		if not isOpened then
			if msg then
				G_Prompt:showTip(msg)
			else
				G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			end
			return
		end
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "lifeRemake" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return false
		end
		G_SceneManager:showScene("lifeRemake")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SPRING_FESTIVAL_GRANDFESTIVAL()
	local FunctionCheck = require("app.utils.logic.FunctionCheck")
    local isOpen = FunctionCheck.funcIsOpened(FunctionConst.FUNC_ACT_GRANDFESTIVAL)
	if not isOpen then
		return false
	end
	local CakeActivityConst = require("app.const.CakeActivityConst")
	local acts = G_UserData:getCakeActivity():getCustom_acts()[CakeActivityConst.ACTIVITY_TYPE_2]
    if not acts or not acts[1] then
        return false
    end
	return WayFuncConvert._FUNC_ACT_GRANDFESTIVAL()
end

--代言人
function WayFuncConvert:_FUNC_SPOKESMAN()
	local returnFunc = function(...)
		local pop = require("app.scene.view.spokesman.PopupSpokesman").new()
		pop:openWithAction()
	end
	return returnFunc
end

-- 日常门派战
function WayFuncConvert._FUNC_DAILY_GUILD_WAR()
	local returnFunc = function(...)
		G_SceneManager:showScene("daily_guild_war")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_DAILY_GUILD_WAR_1()
	local returnFunc = function(...)
		G_SceneManager:showScene("daily_guild_war")
	end
	return returnFunc
end

--西域寻宝
function WayFuncConvert:_FUNC_WEST_HUNT_MAIN()
	local returnFunc = function(...)
		if not G_UserData:getWestHunt():isOpen() then
			G_Prompt:showTip(Lang.get("lang_gacha_convert_back_tip2"))
			return
		end
		
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "westHunt" then
			return 
		end
		G_SceneManager:showScene("westHunt")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_YEAR_MONSTER_SHOP()
	local returnFunc = function()
		local FestivalConst = require("app.const.SpringFestivalConst")
		local phase = G_UserData:getSpringFestival():getPhase()
		local isOpened, msg = G_UserData:getSpringFestival():isFestivalBuildingOpened(FunctionConst.FUNC_SPRING_FESTIVAL_YEAR_MONSTER)
		if phase == FestivalConst.YEAR_HORSE then
			isOpened, msg = G_UserData:getSpringFestival():isFestivalBuildingOpened(FunctionConst.FUNC_HORSE_YEAR_MONSTER)
		end
		
		if not isOpened then
			if msg then
				G_Prompt:showTip(msg)
			else
				G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			end
			return
		end
		if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		local params = {}
		params.shopId = ShopConst.SHOP_YEAR_MONSTER
		params.endTime = G_UserData:getSpringFestival():getEndTime()
		params.petId = 7503
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		params.topId = TopBarStyleConst.STYLE_YEAR_MONSTER_SHOP
		params.endTimeStyle = 1
		params.spineOffset = cc.p(0,240)
		params.scale = 1.1
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil, params)
		PopupDrawShop:openWithAction2()
	end
	return returnFunc
end

--限时活动礼包商店 西域寻宝
function WayFuncConvert._FUNC_WEST_HUNT_SHOP()
	local returnFunc = function()
		local WestHuntHelper = require("app.scene.view.westHunt.WestHuntHelper")
		if not WestHuntHelper.isActive() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		
		if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		local params = {}
		params.shopId = ShopConst.SHOP_WEST_HUNT_SHOP
		params.endTime = G_UserData:getWestHunt():getEndTime()
		params.spineId = 2304
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		params.topId = TopBarStyleConst.STYLE_WEST_HUNT_SHOP
		local WestHuntConst = require("app.scene.view.westHunt.WestHuntConst")
		params.topRedNodeSplit = WestHuntConst.TOP_RES_NODE_SPLIT
		params.endTimeStyle = 1
		params.spineOffset = cc.p(70,22)
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil,params)
		PopupDrawShop:openWithAction2()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WEST_HUNT_SHOP2()
	local returnFunc = function(...)
		if not G_UserData:getWestHunt():isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "westHunt/shop" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("westHunt/shop")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WEST_HUNT_BATTLEPASS()
	local returnFunc = function(...)
		local WestHuntHelper = require("app.scene.view.westHunt.WestHuntHelper")
		if not WestHuntHelper.isActive() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		
		G_SceneManager:showScene("westHuntBattlePass")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WEST_HUNT_EXCHANGE()
	local returnFunc = function(...)
		local WestHuntHelper = require("app.scene.view.westHunt.WestHuntHelper")
		if not WestHuntHelper.isActive() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		if not G_UserData:getWestHunt():isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		
		local PopupWestHuntExchangeShop = require("app.scene.view.westHunt.PopupWestHuntExchangeShop")
		local pop = PopupWestHuntExchangeShop.new()
		pop:openWithAction2()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WEST_HUNT_EXCHANGE_OLD()
	local returnFunc = function(...)
		WayFuncConvert._FUNC_WEST_HUNT_EXCHANGE()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WEST_HUNT_TAST()
	local returnFunc = function(...)
		-- if not G_UserData:getWestHunt():isOpen() then
		-- 	G_Prompt:showTip(Lang.get("lang_gacha_convert_back_tip2"))
		-- 	return
		-- end
		
		-- if G_SceneManager:getRunningScene():getPopupByName("PopupWestHuntTask") then
		-- 	G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		-- 	return
		-- end
		
		-- local PopupWestHuntTask = require("app.scene.view.westHunt.PopupWestHuntTask")
		-- local pop = PopupWestHuntTask.new()
		-- pop:openWithAction2()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WEST_HUNT_ROUND_TASK()
	local returnFunc = function(...)
		if not G_UserData:getWestHunt():isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		
		if G_SceneManager:getRunningScene():getPopupByName("PopupWestHuntRound") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		
		local PopupWestHuntRound = require("app.scene.view.westHunt.PopupWestHuntRound")
		local pop = PopupWestHuntRound.new()
		pop:openWithAction2()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WEST_HUNT_GO()
	local returnFunc = function(...)
		local WestHuntHelper = require("app.scene.view.westHunt.WestHuntHelper")
		if not WestHuntHelper.isActive() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "westHuntMap" then
			return
		end
		
		G_SceneManager:showScene("westHuntMap")
	end
	return returnFunc
end

--兔兔乐园
function WayFuncConvert._FUNC_RABBIT_PARADISE()
	local returnFunc = function()
		local DrawActivityConst = require("app.const.DrawActivityConst")
		local openTime = G_UserData:getDrawActivity():getActivityOpenTime(DrawActivityConst.DRAW_ACTIVE_TYPE_PARADISE)
		local endTime = G_UserData:getDrawActivity():getActivityEndTime(DrawActivityConst.DRAW_ACTIVE_TYPE_PARADISE)
		if endTime <= G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "openBox" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_OPEN_BOX_SELECT_TAP, 1)
			return false
		end
		G_SceneManager:showScene("openBox", 1)
	end
	return returnFunc
end

--兔兔乐园
function WayFuncConvert._FUNC_RABBIT_PARADISE_BOX()
	local returnFunc = function()
		if G_UserData:getOpenBox():getEndTime() <= G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "openBox" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_OPEN_BOX_SELECT_TAP, 2)
			return false
		end
		G_SceneManager:showScene("openBox", 2)
	end
	return returnFunc
end

--兔兔乐园
function WayFuncConvert._FUNC_RABBIT_PARADISE_GIFT()
	local returnFunc = function()
		if G_UserData:getOpenBox():getEndTime() <= G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "openBox" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_OPEN_BOX_SELECT_TAP, 3)
			return false
		end
		G_SceneManager:showScene("openBox", 3)
	end
	return returnFunc
end

--兔兔乐园
function WayFuncConvert._FUNC_RABBIT_PARADISE_SHOP()
	local returnFunc = function()
		if G_UserData:getOpenBox():getEndTime() <= G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "openBox" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_OPEN_BOX_SELECT_TAP, 5)
			return false
		end
		G_SceneManager:showScene("openBox", 5)
	end
	return returnFunc
end

--全服副本
function WayFuncConvert._FUNC_LIMIT_BOSS()
	local returnFunc = function()
		G_SceneManager:showScene("limitBoss")
	end
	return returnFunc
end

--湛蓝之境
function WayFuncConvert._FUNC_BLUE_LAKE()
	local returnFunc = function()
		local sceneName = G_SceneManager:getRunningSceneName()
		local ActivityConst = require("app.const.ActivityConst")
		if sceneName == "activity" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB, ActivityConst.WELFARE_ID_BLUE_LAKE)
		else
			G_SceneManager:showScene("activity",ActivityConst.WELFARE_ID_BLUE_LAKE,ActivityConst.VIEW_TYPE_WELFARE)
		end
	end
	return returnFunc
end

-- 天天十连
function WayFuncConvert._FUNC_DAILY_DRAW()
	local returnFunc = function()
		local sceneName = G_SceneManager:getRunningSceneName()
		local ActivityConst = require("app.const.ActivityConst")
		if sceneName == "activity" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB, ActivityConst.WELFARE_ID_GAIN_DAILY_GIFT_KEY)
		else
			G_SceneManager:showScene("activity",ActivityConst.WELFARE_ID_GAIN_DAILY_GIFT_KEY,ActivityConst.VIEW_TYPE_WELFARE)
		end
	end
	return returnFunc
end

--画卷提示
function WayFuncConvert._FUNC_PVE_CRUSADE_1()
	local returnFunc = function(...)

		G_UserData:getCrusade():saveClickCrusade(true)
		G_SceneManager:showScene("crusadePve")
	end

	return returnFunc
end

--天降洪福
function WayFuncConvert._FUNC_ACTIVE_BENEFITS()
	local returnFunc = function()
		local sceneName = G_SceneManager:getRunningSceneName()
		local ActivityConst = require("app.const.ActivityConst")
		if sceneName == "activity" then
			--G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB, ActivityConst.WELFARE_ID_ACTIVE_BENEFITS)
		else
			G_SceneManager:showScene("activity",ActivityConst.WELFARE_ID_ACTIVE_BENEFITS,ActivityConst.VIEW_TYPE_WELFARE)
		end
	end
	return returnFunc
end

--战灵副本
function WayFuncConvert._FUNC_EINHERJAR_TOWER()
	local returnFunc = function()
		G_SceneManager:showScene("einherjarTower")
	end
	return returnFunc
end

--战灵
function WayFuncConvert._FUNC_BATTLE_SOUL()
	local returnFunc = function(...)
		G_SceneManager:showScene("battleSoul")
	end
	return returnFunc
end

--战灵商店
function WayFuncConvert._FUNC_BATTLE_SOUL_SHOP()
	local returnFunc = function(...)
		local runningScene = G_SceneManager:getRunningScene()
		if runningScene:getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local ShopConst = require("app.const.ShopConst")
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		
		local params = {}
		params.shopId = ShopConst.SHOP_BATTLE_SOUL
		params.topId = TopBarStyleConst.STYLE_BATTLESOUL_SHOP
		params.imgSrc = Path.getBattleSoul("shangdian_lihui")
		params.imgOffset = cc.p(0,0)
		params.isShopFix = true
		params.imgTitleSrc = Path.getBattleSoulText("txt_zhanlinglibao")
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil,params)
		PopupDrawShop:openWithAction2()
	end
	return returnFunc
end

--战灵抽卡
function WayFuncConvert._FUNC_BATTLE_SOUL_GACHA()
	local returnFunc = function(...)
		G_SceneManager:showScene("battleSoulDraw")
	end
	return returnFunc
end


--命格合成
function WayFuncConvert._FUNC_SILKBAG_MERGE()
	local returnFunc = function()
		G_SceneManager:showScene("silkbagMerge")
	end
	return returnFunc
end

--玩偶副本
function WayFuncConvert._FUNC_THEATRE()
	local returnFunc = function()
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "theatre" then
			G_SceneManager:showScene("theatre")
		else
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		end
	end
	return returnFunc
end

--玩偶
function WayFuncConvert._FUNC_DOLL()
	local returnFunc = function(...)
		G_SceneManager:showScene("doll")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_EXCALIBUR()
	local returnFunc = function()
		local isInGuild = G_UserData:getGuild():isInGuild()
		if isInGuild then
			local curScene = G_SceneManager:getRunningSceneName()
			if curScene ~= "summer" then
				if G_UserData:getSummer():getStartTime() > G_ServerTime:getTime() then
					G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
					return
				end
				if G_UserData:getSummer():getEndTime() < G_ServerTime:getTime() then
					G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
					return
				end
				G_SceneManager:showScene("summer")
			else
				G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			end
		else
			local function onOkClick()
				local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
				WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_GUILD)
			end
			local popupAlert = require("app.ui.popup.PopupAlert").new(nil, Lang.get("lang_summer_join_guild_first"), onOkClick)
			popupAlert:setOKBtn(Lang.get("auction_no_guild_btn"))
			popupAlert:openWithAction()
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_DOLL_BOX_SHOP()
	local returnFunc = function(...)
		G_SceneManager:showScene("shop", ShopConst.DOLL_BOX_SHOP)
	end
	return returnFunc
end

--玩偶商店
function WayFuncConvert._FUNC_DOLL_SHOP()
	local returnFunc = function(...)
		local runningScene = G_SceneManager:getRunningScene()
		if runningScene:getPopupByName("PopupDrawActivityShop") then
			--G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local ShopConst = require("app.const.ShopConst")
		local TopBarStyleConst = require("app.const.TopBarStyleConst")

		local params = {}
		params.shopId = ShopConst.DOLL_SHOP
		params.topId = TopBarStyleConst.STYLE_DOLL_SHOP
		params.imgSrc = Path.getDollRes("manghe_zhuangshi")
		params.imgOffset = cc.p(-220,-20)
		params.isShopFix = true
		params.imgTitleSrc = Path.getDollText("manghe_biaoti")
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil,params)
		PopupDrawShop:openWithAction2()
	end
	return returnFunc
end

--购物节商店
function WayFuncConvert._FUNC_SHOPPING_FESTIVAL_SHOP()
	local returnFunc = function(...)
		local runningScene = G_SceneManager:getRunningScene()
		if runningScene:getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local ShopConst = require("app.const.ShopConst")
		local TopBarStyleConst = require("app.const.TopBarStyleConst")

		local params = {}
		params.shopId = ShopConst.SHOP_FESTIVAL_AUCTION
		params.topId = TopBarStyleConst.STYLE_SHOPPING_FESTIVAL_AUCTION
		params.spineId = 4406
		local ratio = G_ResolutionManager:getWidthHeightRatio()
		if ratio > 1.8 then
			params.spineOffset = cc.p(74, -32)
		end
		params.imgSrc = Path.getShopFestival("gwj_lihui2")
		params.imgOffset = cc.p(-220, -20)
		params.endTime = G_UserData:getShopFes():getEndTime()
		params.endTimeStyle = 1
		params.isShopFix = false
		params.imgTitleSrc = Path.getShopFestivalText("gwj_txt02")
		params.titleShineEffect = "effect_tongyong_xd"
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil, params)
		PopupDrawShop:openWithAction2()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_DOLL_BAG()
	
	local returnFunc = function(subIndex)
		local PackageViewConst = require("app.const.PackageViewConst")
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local index = PackageHelper.getIndexByTabType(PackageViewConst.TAB_DOLL)
		G_SceneManager:showScene("package", index, subIndex)
	end
	return returnFunc
end

-- 满级养成（神识）
function WayFuncConvert._FUNC_ROLE_FLY()
	local returnFunc = function()
		G_SceneManager:showScene("spirit")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ROLE_FLY_TRAINING()
	local returnFunc = function()
		G_SceneManager:showScene("spirit",1)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ROLE_FLY_PRACTICE()
	local returnFunc = function()
		G_SceneManager:showScene("spirit",3)
	end
	return returnFunc
end

--九州问剑内部
function WayFuncConvert._FUNC_EXCALIBUR_WAR()
	local returnFunc = function()
		G_SceneManager:showScene("excaliburWar")
	end
	return returnFunc
end

--九州问剑内部
function WayFuncConvert._FUNC_EXCALIBUR_WAR_1()
	local returnFunc = function()
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "excaliburWar" then
			G_SceneManager:showScene("excaliburWar")
		else
			G_UserData:getUserSetting():setExcaliburWarBattleTip(1)
			G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
		end
	end
	return returnFunc
end

-- 小助手
function WayFuncConvert._FUNC_HELPER()
	local returnFunc = function()
		local assistantBtn = G_AssistantManager:getAssistantBtn()
		assistantBtn:doClick()
	end
	
	return returnFunc
end

--迷宫探索
function WayFuncConvert._FUNC_ACT_LABYRINTH()
	local returnFunc = function()
        local LabyrinthHelper = require("app.scene.view.labyrinth.LabyrinthHelper")
        local curZone = G_UserData:getLabyrinth():getCurZone()
        local curChapter = G_UserData:getLabyrinth():getCurChapter()
        local curZoneIsSpecialZone = curZone == tonumber(LabyrinthHelper.getParameter("special_zone"))
        local curSceneName = G_SceneManager:getRunningSceneName()
        if curSceneName == "labyrinth/view" then
            G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
            return
        end
        if curZone > 0 and curChapter > 0 then
            local info = G_UserData:getLabyrinth():getInfo()
            if info.temp_quit_zone ~= 0 and info.temp_quit_chapter ~= 0 then
                G_SceneManager:showScene("labyrinth")
            else
                G_UserData:getLabyrinth():setGo2Labyrinth()
                G_UserData:getLabyrinth():c2sLabyrinthGetActInfo()
            end
        else
            G_SceneManager:showScene("labyrinth")
        end
	end
	return returnFunc
end
--周年庆-锦鲤抽奖
function WayFuncConvert._FUNC_ANNIVERSARY()
	local returnFunc = function()
		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "anniversary" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("anniversary")
		end
	end
	return returnFunc
end

--周年庆-锦鲤抽奖
function WayFuncConvert._FUNC_ANNIVERSARY_LUCK()
	local jumpToLottery = function()
		local signal = nil
		local function msgCallback()
			if signal then
				signal:remove()
			end
			
			G_SceneManager:showDialog("app.scene.view.annivLottery.PopupAnnivLotteryView")
		end
		
		G_UserData:getAnnivLottery():c2sAnniversaryKoiUserGet()
		signal = G_SignalManager:add(SignalConst.EVENT_ANNIVERSARY_GET_USERS, msgCallback)			
	end
	
	local returnFunc = function()
		if G_UserData:getAnniversary():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getAnniversary():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "anniversary" then
			G_SceneManager:showScene("anniversary", jumpToLottery)
		else
			jumpToLottery()
		end
	end
	return returnFunc
end

-- 金将活动相关
function WayFuncConvert._FUNC_GOLDEN_HERO()
	local returnFunc = function()
		local GoldenActivityHelper = require("app.scene.view.goldenActivity.GoldenActivityHelper")
		if not GoldenActivityHelper.isActivityOpen2() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		elseif GoldenActivityHelper.isOver() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "goldenActivity" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("goldenActivity")
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GOLDEN_HERO_1()
	G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
	return WayFuncConvert._FUNC_GOLDEN_HERO_BOSS(true)
end

--金将活动商店
function WayFuncConvert._FUNC_GOLDEN_HERO_SHOP()
	local returnFunc = function()
		local GoldenActivityHelper = require("app.scene.view.goldenActivity.GoldenActivityHelper")
		if not GoldenActivityHelper.isActivityOpen2() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		elseif GoldenActivityHelper.isOver() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "activityShop" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			local confg = GoldenActivityHelper.getConfig()
			G_SceneManager:showScene("activityShop", confg.shop_id, confg.shop_top)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GOLDEN_HERO_LIMITED_RECOVERY()
	local returnFunc = function()
		local GoldenActivityHelper = require("app.scene.view.goldenActivity.GoldenActivityHelper")
		if not GoldenActivityHelper.isConvertOpen() then
			G_Prompt:showTip(Lang.get("lang_gacha_convert_tip6"))
			return
		end

		G_SceneManager:showScene("recovery", FunctionConst.FUNC_GOLDEN_HERO)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GOLDEN_HERO_BOSS(isMiniEnter)
	local returnFunc = function()
		local GoldenActivityHelper = require("app.scene.view.goldenActivity.GoldenActivityHelper")
		if not GoldenActivityHelper.isActivityOpen2() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		elseif GoldenActivityHelper.isOver() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "goldenActivity/fight" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("goldenActivity/fight", isMiniEnter)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GOLDEN_HERO_STORY()
	local returnFunc = function()
		local GoldenActivityHelper = require("app.scene.view.goldenActivity.GoldenActivityHelper")
		if not GoldenActivityHelper.isActivityOpen2() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		elseif GoldenActivityHelper.isOver() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		--重复弹窗，已经在剧情界面时，再次跳转会出现此问题
		if G_SceneManager:getRunningScene():getPopupByName("PopupGoldenStoryEnter") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			require("app.scene.view.goldenActivity.story.PopupGoldenStoryEnter").new():open()
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_GOLDEN_HERO_GOLDEN()
	local returnFunc = function()
		local GoldenActivityHelper = require("app.scene.view.goldenActivity.GoldenActivityHelper")
		if not GoldenActivityHelper.isActivityOpen2() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		elseif GoldenActivityHelper.isOver() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "goldenActivity/draw" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			if G_UserData:getGoldenActivity():isDemon_gold() then
				G_SceneManager:showScene("goldenActivity/demonDraw")
			else
				G_SceneManager:showScene("goldenActivity/draw")
			end
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ANNIVERSARY_BATTLEPASS()
	local returnFunc = function()
		local serverTime = G_ServerTime:getTime()
		local actTime = G_UserData:getAnniversary():getStartTime()
		if actTime <= 0 or actTime > serverTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		local config = G_UserData:getMiniBattlePassData():getConfig()
		local battlePassFinishTime = G_UserData:getAnniversary():getStartTime() + config.day * 86400
		if serverTime > battlePassFinishTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "miniBattlePass" then
			G_SceneManager:showScene("miniBattlePass")
		else
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		end
	end
	return returnFunc
end

--新春活动-大富翁
function WayFuncConvert._FUNC_SPRING_FESTIVAL_MONOPOLY()
	local returnFunc = function()
		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "monopoly" then
			local runningScene = G_SceneManager:getRunningScene()
			local pop = runningScene:getPopupByName("PopupMonopolyRecruit")
			if pop then
				G_SignalManager:dispatch(SignalConst.EVENT_MONOPOLY_FORCE_TO_NORMAL)
				pop:close()
			end
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("monopoly")
		end
	end
	return returnFunc
end

-- 踏青活动
function WayFuncConvert._FUNC_TOUR()
	local returnFunc = function()
		local serverTime = G_ServerTime:getTime()
		local actTime = G_UserData:getTourData():getStartTime()
		if actTime <= 0 or actTime > serverTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		local endTime = G_UserData:getTourData():getEndTime()
		if endTime <= serverTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return 
		end
		
		G_SceneManager:showScene("tour")
	end
	
	return returnFunc
end

-- 踏青活动八戒摇树
function WayFuncConvert._FUNC_TOUR_TREE()
	local returnFunc = function()
		local TourHelper = require("app.scene.view.tour.TourHelper")
		TourHelper.gotoTourTree()
	end

	return returnFunc
end

-- 踏青活动制作青团
function WayFuncConvert._FUNC_TOUR_COLLECT()
	local returnFunc = function()
		local TourHelper = require("app.scene.view.tour.TourHelper")
		TourHelper.gotoTourCollect()
	end

	return returnFunc
end

-- 踏青兑换商店
function WayFuncConvert._FUNC_TOUR_SHOP()
	local returnFunc = function(noPrompt)
		local TourHelper = require("app.scene.view.tour.TourHelper")
		return TourHelper.gotoTourShop(noPrompt)
	end
	
	return returnFunc
end

-- 踏青出游
function WayFuncConvert._FUNC_TOUR_STORY()
	local returnFunc = function()
		local TourHelper = require("app.scene.view.tour.TourHelper")
		TourHelper.gotoTourStory()
	end

	return returnFunc
end

-- 春季礼包
function WayFuncConvert._FUNC_TOUR_SALE()
	local returnFunc = function()
		local TourHelper = require("app.scene.view.tour.TourHelper")
		TourHelper.gotoTourSale()
	end

	return returnFunc
end

-- 芳菲四月
function WayFuncConvert._FUNC_TOUR_FRAGRANCE()
	local returnFunc = function()
		local TourHelper = require("app.scene.view.tour.TourHelper")
		TourHelper.gotoTourFragrance()
	end

	return returnFunc
end

-- 芳菲四月(任务)
function WayFuncConvert._FUNC_TOUR_TASK()
	local returnFunc = function()
		local TourHelper = require("app.scene.view.tour.TourHelper")
		TourHelper.gotoTourTask()
	end

	return returnFunc
end

-- 踏青八戒摇树限时礼包
function WayFuncConvert._FUNC_TOUR_TREE_SHOP()
	local returnFunc = function()
		local TourHelper = require("app.scene.view.tour.TourHelper")
		TourHelper.gotoTourTreeShop()
	end
	
	return returnFunc
end

function WayFuncConvert._FUNC_GVG_WORLD_WAR()
	local returnFunc = function()
		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "gvg" or curSceneName == "gvg/city" or curSceneName == "gvg/ready" or curSceneName == "gvg/display" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			local myGId = G_UserData:getGuild():getMyGuild().id
			if not myGId or myGId == 0 then
				G_Prompt:showTip(Lang.get("auction_no_guild"))
				return
			end

			local scene = "gvg"
			local GVGConst = require("app.const.GVGConst")
			local stage = G_UserData:getGVG():getStage().curState
			if stage == nil or stage == GVGConst.STAGE_RD or stage == "idle" then
				scene = "gvg/ready"
			elseif stage == GVGConst.STAGE_DP then
				scene = "gvg/display"
			end
			G_SceneManager:showScene(scene)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FANTASY_SERVER_ADMIN()
	local returnFunc = function(activeId)
		G_SceneManager:showScene("fantasyServer",activeId)
	end
	return returnFunc
end

-- 五一活动
function WayFuncConvert._FUNC_MAYDAY()
	local returnFunc = function()
		local MayDayHelper = require("app.scene.view.mayDay.MayDayHelper")
		MayDayHelper.gotoMayDay()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MAYDAY_SALE()
	local returnFunc = function()
		local MayDayHelper = require("app.scene.view.mayDay.MayDayHelper")
		MayDayHelper.gotoMayDaySale()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MAYDAY_TASK()
	local returnFunc = function()
		local MayDayHelper = require("app.scene.view.mayDay.MayDayHelper")
		MayDayHelper.gotoMayDayTask()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MAYDAY_BONUS()
	local returnFunc = function()
		local MayDayHelper = require("app.scene.view.mayDay.MayDayHelper")
		MayDayHelper.gotoMayDayBonus()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MAYDAY_PLANT()
	local returnFunc = function()
		local MayDayHelper = require("app.scene.view.mayDay.MayDayHelper")
		MayDayHelper.gotoMayDayPlant()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MAYDAY_SHOP()
	local returnFunc = function(noPrompt)
		local MayDayHelper = require("app.scene.view.mayDay.MayDayHelper")
		return MayDayHelper.gotoMayDayShop(noPrompt)
	end
	return returnFunc
end

-- 国服竞技场
function WayFuncConvert._FUNC_ACT_PVPALL()
	local returnFunc = function()
		local serverTime = G_ServerTime:getTime()
		local actTime = G_UserData:getPVPAllData():getStartTime()
		if actTime <= 0 or actTime > serverTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		local endTime = G_UserData:getPVPAllData():getEndTime()
		if endTime <= serverTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local PVPAllHelper = require("app.scene.view.pvpAll.PVPAllHelper")
		local PVPAllConst = require("app.scene.view.pvpAll.PVPAllConst")
		if PVPAllHelper.isMatchEnd() then
			PVPAllHelper.openPVPAllChampionView()
			return
		end

		local runningSceneName = G_SceneManager:getRunningSceneName()
		if runningSceneName == "pvpAll" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return true
		end

		G_SceneManager:showScene("pvpAll")
	end
	
	return returnFunc
end

function WayFuncConvert._FUNC_ACT_PVPALL_BUBBLE()
	local returnFunc = function()
		local serverTime = G_ServerTime:getTime()
		local actTime = G_UserData:getPVPAllData():getStartTime()
		if actTime <= 0 or actTime > serverTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		local endTime = G_UserData:getPVPAllData():getEndTime()
		if endTime <= serverTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		G_SceneManager:showScene("pvpAll")
	end
	
	return returnFunc
end

-- 国服竞技场商店
function WayFuncConvert._FUNC_ACT_PVPALL_SHOP()
	local returnFunc = function()
		local serverTime = G_ServerTime:getTime()
		local actTime = G_UserData:getPVPAllData():getStartTime()
		if actTime <= 0 or actTime > serverTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end

		local endTime = G_UserData:getPVPAllData():getEndTime()
		if endTime <= serverTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		local PVPAllHelper = require("app.scene.view.pvpAll.PVPAllHelper")
		G_SceneManager:showScene("activityShop", ShopConst.SHOP_PVPALL_SHOP, PVPAllHelper.getTopBarStyle())
	end
	
	return returnFunc
end

function WayFuncConvert._FUNC_ACT_PVPALL_H5()
    local FantasyConst = require("app.const.FantasyConst")
	G_UserData:getPVPAllData():c2sGetH5ShareToken(FantasyConst.H5_TYPE_4)
end

--光谱
function WayFuncConvert._FUNC_EQUIP_GOLDEN_MAP()
	
	local returnFunc = function()
		G_SceneManager:showScene("equipTrain/equipJinMap")
	end
	return returnFunc

end

--自在同行
function WayFuncConvert._FUNC_FANTASY_SERVER_LBF()
    local returnFunc = function()
        local FantasyConst = require("app.const.FantasyConst")
        local data = {}
        data.check = 1
        G_StorageManager:saveWithUser("FANTASY_SERVER_LBF", data)
        G_UserData:getFantasySerData():c2sFantasyGetH5ShareToken(FantasyConst.H5_TYPE_1)
        G_SignalManager:dispatch(SignalConst.EVENT_ENTER_BIND_REWARD)
    end
    return returnFunc
end

--自在启航
function WayFuncConvert._FUNC_FANTASY_SERVER_LB()
    local returnFunc = function()
        local FantasyConst = require("app.const.FantasyConst")
        local data = {}
        data.check = 1
        G_StorageManager:saveWithUser("FANTASY_SERVER_LB", data)
        G_UserData:getFantasySerData():c2sFantasyGetH5ShareToken(FantasyConst.H5_TYPE_2)
        G_SignalManager:dispatch(SignalConst.EVENT_ENTER_BIND_REWARD)
    end
    return returnFunc
end

-- 铭文挖宝
function WayFuncConvert._FUNC_ORE()
    local returnFunc = function(...)
        local OreDataHelper = require("app.scene.view.ore.OreDataHelper")
        if not OreDataHelper.isValid() then
            G_Prompt:showTip(Lang.get("lang_function_not_open"))
            return
        end
		
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "ore" then
			G_SignalManager:dispatch(SignalConst.EVENT_ORE_GO)
			return false
		end
        G_SceneManager:showScene("ore")
    end
    return returnFunc
end

--铭文挖宝限时活动礼包商店
function WayFuncConvert._FUNC_ORE_SHOP()
    local returnFunc = function()
        local FunctionCheck = require("app.utils.logic.FunctionCheck")
        if not FunctionCheck.funcIsOpened(FunctionConst.FUNC_ORE) then
            G_Prompt:showTip(Lang.get("lang_function_not_open"))
            return
        end

        if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
            G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
            return
        end
        
        local OreDataHelper = require("app.scene.view.ore.OreDataHelper")
        if not OreDataHelper.isValid() then
            G_Prompt:showTip(Lang.get("lang_function_not_open"))
            return
        end

        -- local DrawActivityConst = require("app.const.DrawActivityConst")
        -- local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(DrawActivityConst.DRAW_ACTIVE_TYPE_AVATAR)
        -- PopupDrawShop:openWithAction2()

        local runningScene = G_SceneManager:getRunningScene()
        if runningScene:getPopupByName("PopupDrawActivityShop") then
            G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
            return
        end

        local DrawActivityConst = require("app.const.DrawActivityConst")
        local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(DrawActivityConst.DRAW_ACTIVE_TYPE_ORE)
        PopupDrawShop:openWithAction2()
    end
    return returnFunc
end

function WayFuncConvert._FUNC_EQUIPMENT_PERMANENT_SHOP()
    local returnFunc = function()
        local FunctionCheck = require("app.utils.logic.FunctionCheck")
        if not FunctionCheck.funcIsOpened(FunctionConst.FUNC_ORE) then
            G_Prompt:showTip(Lang.get("lang_function_not_open"))
            return
        end

        if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
            G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
            return
        end

        -- local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(DrawActivityConst.DRAW_ACTIVE_TYPE_AVATAR)
        -- PopupDrawShop:openWithAction2()

        local runningScene = G_SceneManager:getRunningScene()
        if runningScene:getPopupByName("PopupDrawActivityShop") then
            G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
            return
        end
        
        local DrawActivityConst = require("app.const.DrawActivityConst")
        local ShopConst = require("app.const.ShopConst")
        local TopBarStyleConst = require("app.const.TopBarStyleConst")

        local FishConfigHelper = require("app.scene.view.fish.FishConfigHelper")
        local actCfg = FishConfigHelper.getActivityCfg()
        local params = {}
        params.shopId = ShopConst.SHOP_FISH_2
        params.topId = TopBarStyleConst.STYLE_FISH_GIFT2
        params.spineId = actCfg.giftbag_spine
        params.isShopFix = true
        params.endTimeStyle = 2
        local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil,params)
        PopupDrawShop:openWithAction2()
    end
    return returnFunc
end

-- 端午活动
function WayFuncConvert._FUNC_DUANWU(noTips)
	local returnFunc = function(noTips)
		local DuanwuHelper = require("app.scene.view.duanwu.DuanwuHelper")
		if not DuanwuHelper.isDuanwuActivityValid(noTips) then
			return
		end

		G_SceneManager:showScene("duanwu")
		return true
	end
	return returnFunc
end

-- 端午任务
function WayFuncConvert._FUNC_DUANWU_TASK()
	local returnFunc = function()
		local DuanwuHelper = require("app.scene.view.duanwu.DuanwuHelper")
		if not DuanwuHelper.isDuanwuActivityValid() then
			return
		end
		
		if G_SceneManager:getRunningScene():getPopupByName("PopupDuanwuTask") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
        local PopupDrawTask = require("app.scene.view.duanwu.PopupDuanwuTask").new()
        PopupDrawTask:open()
	end
	return returnFunc
end

-- 端午龙舟
function WayFuncConvert._FUNC_DUANWU_BOAT()
	local returnFunc = function()
        G_SceneManager:showScene("gameShip")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_DUANWU_BOAT2()
	local returnFunc = function()
		G_SceneManager:showScene("gameShip")
	end
	return returnFunc
end

-- 端午做粽子
function WayFuncConvert._FUNC_DUANWU_MADE()
	local returnFunc = function()
		local DuanwuHelper = require("app.scene.view.duanwu.DuanwuHelper")
		if not DuanwuHelper.isDuanwuActivityValid() then
			return
		end
		
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "duanwu/made" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		G_SceneManager:showScene("duanwu/made")
	end
	return returnFunc
end

-- 端午礼包
function WayFuncConvert._FUNC_DUANWU_SHOP()
	local returnFunc = function()
		local DuanwuHelper = require("app.scene.view.duanwu.DuanwuHelper")
		if not DuanwuHelper.isDuanwuActivityValid() then
			return
		end

		if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		local runningScene = G_SceneManager:getRunningScene()
		if runningScene:getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)

		local ShopConst = require("app.const.ShopConst")
		local TopBarStyleConst = require("app.const.TopBarStyleConst")

		local params = {}
		params.shopId = ShopConst.SHOP_DUANWU
		params.heroResId = 2408
		if CC_DESIGN_RESOLUTION.width == 1400 then
			params.spineOffset = cc.p(100,80)
		else
			params.spineOffset = cc.p(0,80)
		end
		
		params.scaleX = -1
		params.endTime = G_UserData:getDuanwuData():getEndTime()
		params.imgTitleSrc = Path.getDuanwuText("dwhd_xslb")
		params.funcId = FunctionConst.FUNC_DUANWU_SHOP
		params.topId = TopBarStyleConst.STYLE_DUANWU_SHOP
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil,params)
		PopupDrawShop:openWithAction2()
		
		return true
	end
	return returnFunc
end

--装备刻印
function WayFuncConvert._FUNC_EQUIP_IMPRINT()

	local returnFunc = function(...)
		local firstEquipId = G_UserData:getBattleResource():getFirstEquipId()
		if not firstEquipId then
			G_Prompt:showTip(Lang.get("equipment_strengthen_fetch_equip_hint"))
		else
			
			local unit = G_UserData:getEquipment():getEquipmentDataWithId(firstEquipId)
			if unit:getLevel() <= 0 then
				return
			end
			
			local EquipTrainHelper = require("app.scene.view.equipTrain.EquipTrainHelper")
			if EquipTrainHelper.isOpen(FunctionConst.FUNC_EQUIP_IMPRINT) == false then
				return
			end
			local EquipConst = require("app.const.EquipConst")
			G_SceneManager:showScene("equipTrain", firstEquipId, EquipConst.EQUIP_TRAIN_IMPRINT)
		end
	end
	return returnFunc
end
-- 主策严选活动
function WayFuncConvert._FUNC_PLANNER_SHOP()
	local returnFunc = function()
		local serverTime = G_ServerTime:getTime()
		local actTime = G_UserData:getPlannerShopData():getStartTime()
		if actTime <= 0 or actTime > serverTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		local endTime = G_UserData:getPlannerShopData():getEndTime()
		if endTime <= serverTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local PopupPlannerShopView = require("app.scene.view.plannerShop.PopupPlannerShopView").new()
		PopupPlannerShopView:openWithAction()
	end
	
	return returnFunc
end

-- 推箱子
function WayFuncConvert._FUNC_PUSHBOX()
	local returnFunc = function()
		local curTime = G_ServerTime:getTime()
		local startTime = G_UserData:getPushBox():getStartTime()
		if curTime < startTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		local endTime = G_UserData:getPushBox():getEndTime()
		if curTime >= endTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		G_SceneManager:showScene("pushBox")
	end
	
	return returnFunc
end

-- 推箱子商店
function WayFuncConvert._FUNC_PUSHBOX_SHOP()
	local returnFunc = function()
		local curTime = G_ServerTime:getTime()
		local startTime = G_UserData:getPushBox():getStartTime()
		if curTime < startTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		local endTime = G_UserData:getPushBox():getEndTime()
		if curTime >= endTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
	
		local ShopConst = require("app.const.ShopConst")
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		local params = {}
		params.shopId = ShopConst.SHOP_PUSHBOX_SHOP
		params.topId = TopBarStyleConst.STYLE_PUSHBOX_SHOP
		params.endTime = endTime
		params.spineId = 4507
		params._spineOffset = cc.p(0,0)
		params.isShopFix = false
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil, params)
		PopupDrawShop:openWithAction2()
	end
	
	return returnFunc
end

--装备刻印
function WayFuncConvert._FUNC_SOUL()

	local returnFunc = function(...)

		G_SceneManager:showScene("hero/heroSoul",1)
		
	end
	return returnFunc
end

-- 奖池转盘
function WayFuncConvert._FUNC_LOTTERY_ACTIVITY()
	local returnFunc = function()
		local curTime = G_ServerTime:getTime()
		local startTime = G_UserData:getJackpotData():getStartTime()
		if curTime < startTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end

		local endTime = G_UserData:getJackpotData():getEndTime()
		if curTime >= endTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "jackpot" then
			G_SignalManager:dispatch(SignalConst.EVENT_JACKPOT_CHANGE_TAB,FunctionConst.FUNC_LOTTERY_ACTIVITY)
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		G_SceneManager:showScene("jackpot")
	end

	return returnFunc
end

function WayFuncConvert._FUNC_LOTTERY_SHOP()
	local returnFunc = function()
		local curTime = G_ServerTime:getTime()
		local startTime = G_UserData:getJackpotData():getStartTime()
		if curTime < startTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end

		local endTime = G_UserData:getJackpotData():getEndTime()
		if curTime >= endTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "jackpot" then
			G_SignalManager:dispatch(SignalConst.EVENT_JACKPOT_CHANGE_TAB,FunctionConst.FUNC_LOTTERY_SHOP)
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		
		G_SceneManager:showScene("jackpot",FunctionConst.FUNC_LOTTERY_SHOP)
	end
	
	return returnFunc
end

function WayFuncConvert._FUNC_LOTTERY_EXCHANGE()
	local returnFunc = function()
		local curTime = G_ServerTime:getTime()
		local startTime = G_UserData:getJackpotData():getStartTime()
		if curTime < startTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end

		local endTime = G_UserData:getJackpotData():getEndTime()
		if curTime >= endTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "jackpot" then
			G_SignalManager:dispatch(SignalConst.EVENT_JACKPOT_CHANGE_TAB,FunctionConst.FUNC_LOTTERY_EXCHANGE)
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		G_SceneManager:showScene("jackpot",FunctionConst.FUNC_LOTTERY_EXCHANGE)
	end

	return returnFunc
end

-- 累充活动
function WayFuncConvert._FUNC_TOTAL_RECHARGE()
	local returnFunc = function()
		local serverTime = G_ServerTime:getTime()
		local actTime = G_UserData:getTotalRechargeData():getStartTime()
		if actTime <= 0 or actTime > serverTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		
		local endTime = G_UserData:getTotalRechargeData():getEndTime()
		if endTime <= serverTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local PopupTotalRechargeView = require("app.scene.view.totalRecharge.PopupTotalRechargeView").new()
		PopupTotalRechargeView:openWithAction()
	end
	
	return returnFunc
end

-- 神魂幻境
function WayFuncConvert._FUNC_SOUL_TOWER()
	local returnFunc = function(...)
		local scene = G_SceneManager:getRunningScene()
		if scene:getName() == "soulTower" then
			local pop = scene:getPopupByName("PopupItemGuider")
			if pop then
				pop:close()
			end
		else
			G_SceneManager:showScene("soulTower")
		end
	end
	return returnFunc
end


function WayFuncConvert._FUNC_BAG_SOUL()
	local returnFunc = function(subIndex)
		local PackageViewConst = require("app.const.PackageViewConst")
		local PackageHelper = require("app.scene.view.package.PackageHelper")
		local index = PackageHelper.getIndexByTabType(PackageViewConst.TAB_SOUL)
		G_SceneManager:showScene("package", index, subIndex)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SOUL_MERGE()
	local returnFunc = function()
		G_SceneManager:showScene("hero/heroSoulMerge")
	end
	return returnFunc
end

-- 金字塔
function WayFuncConvert._FUNC_LUCKY_TOWER()
	local returnFunc = function()
        local LuckyTowerDataHelper = require("app.scene.view.luckyTower.LuckyTowerDataHelper")
        if not LuckyTowerDataHelper.isValid() then
            G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
            return
        end
        
        local scene = G_SceneManager:getRunningScene()
        if scene:getName() == "luckyTower" then
            local pop = scene:getPopupByName("PopupItemGuider")
            if pop then
                pop:close()
            end
        else
            G_SceneManager:showScene("luckyTower")
        end
	end
	
	return returnFunc
end

function WayFuncConvert._FUNC_LUCKY_TOWER_SHOP()
    local returnFunc = function()
        local FunctionCheck = require("app.utils.logic.FunctionCheck")
        if not FunctionCheck.funcIsOpened(FunctionConst.FUNC_LUCKY_TOWER) then
            G_Prompt:showTip(Lang.get("lang_function_not_open"))
            return
        end

        if G_SceneManager:getRunningScene():getPopupByName("PopupDrawActivityShop") then
            G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
            return
        end

        local DrawActivityConst = require("app.const.DrawActivityConst")
        local ShopConst = require("app.const.ShopConst")
        local TopBarStyleConst = require("app.const.TopBarStyleConst")

        local FishConfigHelper = require("app.scene.view.fish.FishConfigHelper")
        local actCfg = FishConfigHelper.getActivityCfg()
        local params = {}
        params.shopId = ShopConst.SHOP_LUCKY_TOWER_SHOP
        params.topId = TopBarStyleConst.STYLE_LUCKY_TOWER_SHOP
        params.spineId = 4507
        params.endTimeStyle = 1
        params.endTime = G_UserData:getLuckyTower():getEndTime()
        local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil,params)
        PopupDrawShop:openWithAction2()
    end
    return returnFunc
end

-- 活动战令
function WayFuncConvert._FUNC_MINIBATTLEPASS_PRO_1()
	local returnFunc = function()
		local WarOrderHelper = require("app.scene.view.warOrder.WarOrderHelper")
		WarOrderHelper.gotoWarOrderView(FunctionConst.FUNC_MINIBATTLEPASS_PRO_1,1)
	end
	
	return returnFunc
end

function WayFuncConvert._FUNC_MINIBATTLEPASS_PRO_2()
	local returnFunc = function()
		local WarOrderHelper = require("app.scene.view.warOrder.WarOrderHelper")
		WarOrderHelper.gotoWarOrderView(FunctionConst.FUNC_MINIBATTLEPASS_PRO_2,2)
	end

	return returnFunc
end

function WayFuncConvert._FUNC_MINIBATTLEPASS_PRO_3()
	local returnFunc = function()
		local WarOrderHelper = require("app.scene.view.warOrder.WarOrderHelper")
		WarOrderHelper.gotoWarOrderView(FunctionConst.FUNC_MINIBATTLEPASS_PRO_3,3)
	end

	return returnFunc
end

function WayFuncConvert._FUNC_RELAY_GIFT()
	local returnFunc = function()
		local RelayGiftHelper = require("app.scene.view.relayGift.RelayGiftHelper")
		RelayGiftHelper.gotoRelayGiftView()
	end
	return returnFunc
end

-- 跨服boss
function WayFuncConvert._FUNC_CROSS_BOSS()
	local returnFunc = function()
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene ~= "crossBoss" then
            G_SceneManager:showScene("crossBoss")
		else
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_CROSS_BOSS_1()
	local returnFunc = function()
		local ActivityLimitHelper = require("app.scene.view.activityLimit.ActivityLimitHelper")
		ActivityLimitHelper.setActivityLimitCallWithFuncId(FunctionConst.FUNC_CROSS_BOSS)

		G_SceneManager:showScene("crossBoss")
	end
	return returnFunc
end

-- 等级战令
function WayFuncConvert._FUNC_LEVEL_ORDER()
	local returnFunc = function()
		local LevelorderHelper = require("app.scene.view.levelOrder.LevelOrderHelper")
		LevelorderHelper.gotoLevelOrderView()
	end
	return returnFunc
end
-- 七夕活动
function WayFuncConvert._FUNC_QIXI_ACTIVITY()
	local returnFunc = function()
		local QixiHelper = require("app.scene.view.qixi.QixiHelper")
		QixiHelper.gotoQixiMainView()
	end
	
	return returnFunc
end

-- 礼包商店
function WayFuncConvert._FUNC_QIXI_SHOP()
	local returnFunc = function()
		local QixiHelper = require("app.scene.view.qixi.QixiHelper")
		QixiHelper.showQixiShop()
	end

	return returnFunc
end

-- 鹊桥相会
function WayFuncConvert._FUNC_QIXI_BIRD_BRIDEG()
	local returnFunc = function()
		local QixiHelper = require("app.scene.view.qixi.QixiHelper")
		QixiHelper.gotoQixiBirdBridgeView()
	end

	return returnFunc
end


-- 七夕皮肤礼包
function WayFuncConvert._FUNC_QIXI_SKIN_SHOP()
	local returnFunc = function()
		local QixiHelper = require("app.scene.view.qixi.QixiHelper")
		QixiHelper.gotoQixiSkinShop()
	end

	return returnFunc
end


-- 七夕拼图奖励
function WayFuncConvert._FUNC_QIXI_PIECES()
	local returnFunc = function()
		local QixiHelper = require("app.scene.view.qixi.QixiHelper")
		QixiHelper.gotoQixiPiecesView()
	end
    return returnFunc
end

--七夕签到
function WayFuncConvert._FUNC_QIXI_SIGN()
	local returnFunc = function()
		local QixiHelper = require("app.scene.view.qixi.QixiHelper")
		QixiHelper.gotoQixiSignView()
	end
    return returnFunc
end

-- 七夕任务
function WayFuncConvert._FUNC_QIXI_TASK()
	local returnFunc = function()
		local QixiHelper = require("app.scene.view.qixi.QixiHelper")
		QixiHelper.gotoQixiTaskView()
	end
    return returnFunc
end

-- 七夕兑换商店
function WayFuncConvert._FUNC_QIXI_EXCHANGE()
	local returnFunc = function()
		local QixiHelper = require("app.scene.view.qixi.QixiHelper")
		QixiHelper.gotoQixiExchangeShop()
	end
    return returnFunc
end

-- 信物觉醒
function WayFuncConvert._FUNC_KEEPSAKE_AWAKE(...)
	local returnFunc = function(...)
		G_SceneManager:showScene("keepSake/keepSakeAwaken",1)
	end
	return returnFunc
end

-- 灵墟首领
function WayFuncConvert._FUNC_MULTIDUNGEON_BOSS()
	local returnFunc = function()
        G_SceneManager:showScene("multiDungeon", nil, "boss")
	end
	return returnFunc
end

-- BOSS推送
function WayFuncConvert._FUNC_GM_BOSS()
	local returnFunc = function()
		G_SceneManager:showScene("gmBoss")
	end
	return returnFunc
end

-- 中秋活动
function WayFuncConvert._FUNC_MIDAUTUMN_ACTIVITY()
	local returnFunc = function()
		local MidAutumnHelper = require("app.scene.view.midAutumn.MidAutumnHelper")
		MidAutumnHelper.gotoMidAutumnMainView()
	end
	
	return returnFunc
end

-- 双档签到
function WayFuncConvert._FUNC_MIDAUTUMN_SIGN()
	local returnFunc = function()
		local MidAutumnHelper = require("app.scene.view.midAutumn.MidAutumnHelper")
		MidAutumnHelper.gotoMidAutumnSignView()
	end
	
	return returnFunc
end

-- 团圆礼包
function WayFuncConvert._FUNC_MIDAUTUMN_SHOP()
	local returnFunc = function()
		local MidAutumnHelper = require("app.scene.view.midAutumn.MidAutumnHelper")
		MidAutumnHelper.gotoMidAutumnShopView()
	end
	
	return returnFunc
end

-- 节日任务
function WayFuncConvert._FUNC_MIDAUTUMN_TASK()
	local returnFunc = function()
		local MidAutumnHelper = require("app.scene.view.midAutumn.MidAutumnHelper")
		MidAutumnHelper.gotoMidAutumnTaskView()
	end
	
	return returnFunc
end

-- 月兔弹射
function WayFuncConvert._FUNC_MIDAUTUMN_MARBLES()
	local returnFunc = function()
		local MidAutumnHelper = require("app.scene.view.midAutumn.MidAutumnHelper")
		MidAutumnHelper.gotoMidAutumnMarblesView()
	end
	
	return returnFunc
end

-- 月宫探宝
function WayFuncConvert._FUNC_MIDAUTUMN_FIND()
	local returnFunc = function()
		local MidAutumnHelper = require("app.scene.view.midAutumn.MidAutumnHelper")
		MidAutumnHelper.gotoMidAutumnFindView()
	end
	
	return returnFunc
end

-- 赏月宴
function WayFuncConvert._FUNC_MIDAUTUMN_REUNION()
	local returnFunc = function()
		local MidAutumnHelper = require("app.scene.view.midAutumn.MidAutumnHelper")
		MidAutumnHelper.gotoMidAutumnReunionView()
	end
	
	return returnFunc
end

-- 月宫探宝限时礼包
function WayFuncConvert._FUNC_MIDAUTUMN_SHOP_GIFT()
	local returnFunc = function()
		local MidAutumnHelper = require("app.scene.view.midAutumn.MidAutumnHelper")
		MidAutumnHelper.gotoMidAutumnShopGiftView()
	end
	
	return returnFunc
end

function WayFuncConvert._FUNC_GM_BOSS_SHOP()
	local returnFunc = function(...)
		--G_SceneManager:showScene("shop", ShopConst.GM_BOSS_SHOP)
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		--G_SceneManager:showScene("avatarActShop", ShopConst.GM_BOSS_SHOP) --GM_BOSS_SHOP
		G_SceneManager:showScene("gmBoss/gmBossShop", ShopConst.GM_BOSS_SHOP) --GM_BOSS_SHOP
	end
	return returnFunc
end

-- 经验追赶
function WayFuncConvert:_FUNC_EXP_CHASE()
	local returnFunc = function(...)
		require("app.ui.popup.PopupExpChase").new():openWithAction()
	end
	return returnFunc
end

-- 鸿蒙绮裳（鸿蒙皮肤）
function WayFuncConvert._FUNC_GACHA_SKIN_GIFT()
	local returnFunc = function()
		local SkinGiftLayer = require("app.scene.view.gacha.skinGift.PopupSkinGiftLayer").new()
		SkinGiftLayer:openWithAction2()
	end

	return returnFunc
end

-- 御灵
function WayFuncConvert._FUNC_GORYO()
	local returnFunc = function()
        G_SceneManager:showScene("main/mainSelect")
	end
	return returnFunc
end

-- 酒馆
function WayFuncConvert._FUNC_LIAR_BAR()
	local returnFunc = function()
		local isOpen, showMatch = G_UserData:getLiarBar():isOpen(false, true)
		if isOpen or showMatch then
			require("app.scene.view.liarBar.PopupLiarBarMatch").new():openWithAction()
		end
	end
	return returnFunc
end

-- 坐骑
function WayFuncConvert._FUNC_MOUNT()
	local returnFunc = function()
        G_SceneManager:showScene("mount")
	end
	return returnFunc
end

-- 坐骑养成
function WayFuncConvert._FUNC_MOUNT_TRAIN()
    local returnFunc = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		MountHelper.gotoMountTrain()
    end
    return returnFunc
end

-- 坐骑养成资质
function WayFuncConvert._FUNC_MOUNT_TRAIN2()
	local returnFunc = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		local MountConst = require("app.scene.view.mount.MountConst")
		MountHelper.gotoMountTrain(MountConst.TRAIN_TAB_QUALITY)
	end
	return returnFunc
end

-- 坐骑招募
function WayFuncConvert._FUNC_MOUNT_DRAW()
	local returnFunc = function()
		G_SceneManager:showScene("mount/draw")
	end
	return returnFunc
end

-- 坐骑装备
function WayFuncConvert._FUNC_MOUNT_EQUIPMENT()
	local returnFunc = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		MountHelper.gotoMountEquipment()
	end
	return returnFunc
end

-- 坐骑背包
function WayFuncConvert._FUNC_BAG_MOUNT()
	local returnFunc = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		MountHelper.gotoMountBag()
	end
	return returnFunc
end

-- 坐骑重生
function WayFuncConvert._FUNC_RECOVERY_MOUNT_TYPE1()
	local returnFunc = function()
		G_SceneManager:showScene("recovery",FunctionConst.FUNC_RECOVERY_MOUNT_TYPE1)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_MOUNT_TYPE3()
	local returnFunc = function()
		G_SceneManager:showScene("recovery",FunctionConst.FUNC_RECOVERY_MOUNT_TYPE3)
	end
	return returnFunc
end

-- 坐骑副本
function WayFuncConvert._FUNC_MOUNT_DUNGEON()
	local returnFunc = function()
		local runningSceneName = G_SceneManager:getRunningSceneName()
		if runningSceneName == "mountGame/enter" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("mountGame/enter")
	end
	return returnFunc
end

-- 坐骑图鉴
function WayFuncConvert._FUNC_HAND_BOOK_MOUNT()
	local returnFunc = function()
		G_SceneManager:showScene("mount/handbook")
	end
	return returnFunc
end

-- 坐骑礼包商店
function WayFuncConvert._FUNC_MOUNT_DRAW_SHOP()
	local returnFunc = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		MountHelper.gotoGiftShopByPoolId(1)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MOUNT_DRAW_SHOP_S2()
	local returnFunc = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		MountHelper.gotoGiftShopByPoolId(2)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MOUNT_DRAW_SHOP_S3()
	local returnFunc = function()
		local MountHelper = require("app.scene.view.mount.MountHelper")
		MountHelper.gotoGiftShopByPoolId(3)
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_HERO_AWAKEN_LEVEL2()
	local returnFunc = function(heroId)
		local heroUnit = G_UserData:getHero():getUnitDataWithBaseId(heroId)
		if not heroUnit then
			G_Prompt:showTip(Lang.get("hero_list_no_get_tips"))
			return
		end

		local HeroConst = require("app.const.HeroConst")
		G_SceneManager:showScene("heroTrain",HeroConst.HERO_RANGE_TYPE_3,HeroConst.HERO_TRAIN_AWAKEN,heroUnit:getId())
	end
	return returnFunc
end

-- 攻城掠地
function WayFuncConvert._FUNC_CROSS_MINE_CRAFT()
	local returnFunc = function(mineId)
		local scene = G_SceneManager:getRunningScene()
		if scene:getName() == "crossminecraft" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local CrossMineCraftHelper = require("app.scene.view.crossminecraft.CrossMineCraftHelper")
		CrossMineCraftHelper.gotoCrossMineCraft(mineId)
	end
	
	return returnFunc
end

-- 仙缘回赠
function WayFuncConvert._FUNC_CONSUME_REWARD()
	local returnFunc = function(...)
		local popup = G_SceneManager:getRunningScene():getPopupByName("PopupConsumeRewardView")
		if popup then
			popup:close()
		end
		local nowTime = G_ServerTime:getTime()
		if G_UserData:getConsumeReward():getStartTime() > nowTime or G_UserData:getConsumeReward():getEndTime() < nowTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		require("app.scene.view.consumeReward.PopupConsumeRewardView").new():openWithAction()
	end
	return returnFunc
end

-- 坐骑商业活动
function WayFuncConvert._FUNC_MOUNT_ACTIVE()
	local returnFunc = function(noPrompt)
		local MountActiveHelper = require("app.scene.view.mountActive.MountActiveHelper")
		return MountActiveHelper.gotoMountActiveView(noPrompt)
	end
	return returnFunc
end

-- 坐骑商业活动--寻迹招募
function WayFuncConvert._FUNC_MOUNT_ACTIVE_DROP()
	local returnFunc = function()
		local MountActiveHelper = require("app.scene.view.mountActive.MountActiveHelper")
		MountActiveHelper.gotoMountActiveDrop()
	end
	return returnFunc
end

-- 坐骑商业活动--寻迹礼包
function WayFuncConvert._FUNC_MOUNT_ACTIVE_GIFTPACK()
	local returnFunc = function(...)
		local MountActiveHelper = require("app.scene.view.mountActive.MountActiveHelper")
		MountActiveHelper.gotoMountActiveGiftPack()
	end
	return returnFunc
end

-- 坐骑商业活动--兑换商店
function WayFuncConvert._FUNC_MOUNT_ACTIVE_CHSHOP()
	local returnFunc = function(...)
		local MountActiveHelper = require("app.scene.view.mountActive.MountActiveHelper")
		MountActiveHelper.gotoMountActiveChshop()
	end
	return returnFunc
end

-- 坐骑商业活动--每日任务
function WayFuncConvert._FUNC_MOUNT_ACTIVE_TASK()
	local returnFunc = function(...)
		local MountActiveHelper = require("app.scene.view.mountActive.MountActiveHelper")
		MountActiveHelper.gotoMountActiveTask()
	end
	return returnFunc
end

-- 坐骑商业活动--寻迹献礼
function WayFuncConvert._FUNC_MOUNT_ACTIVE_GIFT()
	local returnFunc = function(...)
		local MountActiveHelper = require("app.scene.view.mountActive.MountActiveHelper")
		MountActiveHelper.gotoMountActiveGift()
	end
	return returnFunc
end

-- 坐骑商业活动--灵鹿弹珠
function WayFuncConvert._FUNC_MOUNT_ACTIVE_GAME()
	local returnFunc = function(...)
		local MountActiveHelper = require("app.scene.view.mountActive.MountActiveHelper")
		MountActiveHelper.gotoMountActiveGame()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ANNIVERSARY2()
	local Anniversary2Helper = require("app.scene.view.anniversary2.Anniversary2Helper")
	return Anniversary2Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY2)
end

-- 二周年庆拼图
function WayFuncConvert._FUNC_ANNIVERSARY2_PUZZLE()
	local Anniversary2Helper = require("app.scene.view.anniversary2.Anniversary2Helper")
	return Anniversary2Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY2_PUZZLE)
end

--二周年庆-锦鲤抽奖
function WayFuncConvert._FUNC_ANNIVERSARY2_LUCK()
	local Anniversary2Helper = require("app.scene.view.anniversary2.Anniversary2Helper")
	return Anniversary2Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY2_LUCK)
end

function WayFuncConvert._FUNC_ANNIVERSARY2_BATTLEPASS()
	local Anniversary2Helper = require("app.scene.view.anniversary2.Anniversary2Helper")
	return Anniversary2Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY2_BATTLEPASS)
end

function WayFuncConvert._FUNC_ANNIVERSARY2_RAIN()
	local Anniversary2Helper = require("app.scene.view.anniversary2.Anniversary2Helper")
	return Anniversary2Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY2_RAIN)
end

function WayFuncConvert._FUNC_ANNIVERSARY2_JOURNEY()
	local Anniversary2Helper = require("app.scene.view.anniversary2.Anniversary2Helper")
	return Anniversary2Helper.showAnniversary2JourneyScene()
end

-- 饼干幸运碰
function WayFuncConvert._FUNC_COOKIES()
	local returnFunc = function()
		require("app.scene.view.cookies.PopupCookiesView").new():openWithAction()
	end
	
	return returnFunc
end

function WayFuncConvert:_FUNC_ANNIVERSARY2_DAY_SHOP()
	local returnFunc = function()
		local startTime = G_UserData:getAnniversary2():getStartTime()
		local endTime = G_UserData:getAnniversary2():getEndTime()
		local curTime = G_ServerTime:getTime()
		if curTime < startTime or curTime > endTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return false
		end
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "anniversary2/journey" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_ANNIVERSARY2_JOURNEY_SWITCH, 2)
			return false
		end
		G_SceneManager:showScene("anniversary2/journey", 2)
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_ANNIVERSARY2_GIFT_SHOP()
	local returnFunc = function()
		local startTime = G_UserData:getAnniversary2():getStartTime()
		local endTime = G_UserData:getAnniversary2():getEndTime()
		local curTime = G_ServerTime:getTime()
		if curTime < startTime or curTime > endTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return false
		end
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "anniversary2/journey" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_ANNIVERSARY2_JOURNEY_SWITCH, 3)
			return false
		end
		G_SceneManager:showScene("anniversary2/journey", 3)
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_ANNIVERSARY2_LIFE()
	local Anniversary2Helper = require("app.scene.view.anniversary2.Anniversary2Helper")
	return Anniversary2Helper.showAnniversary2Life()
end


function WayFuncConvert:_FUNC_ANNIVERSARY2_GIFT()
	local Anniversary2Helper = require("app.scene.view.anniversary2.Anniversary2Helper")
	return Anniversary2Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY2_GIFT)
end


-- 等级福利，跳转到福利-等级礼包
function WayFuncConvert._FUNC_LEVEL_GIFTSHOP2()
	local returnFunc = function()
		local ActivityConst = require("app.const.ActivityConst")
		G_SceneManager:showScene("activity",ActivityConst.WELFARE_ID_LEVEL_GIFTSHOP,ActivityConst.VIEW_TYPE_WELFARE)
	end
	
	return returnFunc
end
--snake year
--horse year

function WayFuncConvert:_FUNC_SNAKE_YEAR_COUPLET()
	local returnFunc = function(data)
		local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
		--G_SceneManager:showScene("springFestivalCouplet",data)
		festivalHelper.showCouplet(data)
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_HORSE_YEAR_SIGN()
	local returnFunc = function(...)
		if G_UserData:getSpringFestival():getStartTime() > G_ServerTime:getTime() then
			-- G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getSpringFestival():getEndTime() < G_ServerTime:getTime() then
			-- G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		require("app.scene.view.springFestivalSign.PopupSpringFestivalSign").new():openWithAction()
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_HORSE_YEAR_TASK()
	local returnFunc = function(...)
		local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
		festivalHelper.showTask()
	end
	return returnFunc
end


function WayFuncConvert._FUNC_HORSE_YEAR_SKIN()
	local returnFunc = function()
		local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
		festivalHelper.showSkin()
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_HORSE_YEAR_SHOP()
	local returnFunc = function(...)
		G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
		festivalHelper.showShop()
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_HORSE_YEAR_LUCK()
	local returnFunc = function(...)
		local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
		festivalHelper.showLottery()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HORSE_YEAR_MONSTER()
	local returnFunc = function(...)
		local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
		festivalHelper.showMonster()
	end
	return returnFunc
end


--新春活动-大富翁
function WayFuncConvert._FUNC_HORSE_YEAR_MONOPOLY()
	local returnFunc = function()
		local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
		festivalHelper.showMonopoly()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SNAKE_YEAR_BOAT()
	local returnFunc = function()
		local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
		festivalHelper.showBoat()
	end
	return returnFunc
end

--纪岁谜影
function WayFuncConvert:_FUNC_HORSE_YEAR_ESCAPE()
	local EscapeHelper = require("app.scene.view.escape.EscapeHelper")
	return EscapeHelper.showScene()
end

--金蝉献礼
function WayFuncConvert:_FUNC_HORSE_YEAR_GIFT()
	local returnFunc = function()
		local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
		festivalHelper.showYearGift()
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_SPECIAL_FIRSTPAY()
	local SpecialFirstPayHelper = require("app.scene.view.specialFirstPay.SpecialFirstPayHelper")
	return SpecialFirstPayHelper.showSpecialFirstPayPop()
end

function WayFuncConvert._FUNC_SNAKE_YEAR_BOAT2()
	local returnFunc = function()
		local festivalHelper = require("app.scene.view.springFestival3.SpringFestivalHelper")
		festivalHelper.showBoat()
	end
	return returnFunc
end

--0元购
function WayFuncConvert._FUNC_ZERO_PAY_SHOPPING()
	local zeroPay = require("app.scene.view.activitySmall.zeroPay.PopupZeroPay").new()
	zeroPay:openWithAction2()
end

function WayFuncConvert._FUNC_GUILD_TOP()
	local returnFunc = function()
		G_SceneManager:showScene("openAct", FunctionConst.FUNC_GUILD_TOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ARENA_ACT()
	local returnFunc = function()
		G_SceneManager:showScene("openAct", FunctionConst.FUNC_ARENA_ACT)
	end
	return returnFunc
end

--灵骑乐园
function WayFuncConvert._FUNC_MOUNT_PARADISE()
	local returnFunc = function()
		local ParadiseHelper = require("app.scene.view.mountParadise.ParadiseHelper")
		ParadiseHelper.mountParadise(1)
	end
	return returnFunc
end

--灵骑乐园
function WayFuncConvert._FUNC_MOUNT_PARADISE_BOX()
	local returnFunc = function()
		local ParadiseHelper = require("app.scene.view.mountParadise.ParadiseHelper")
		ParadiseHelper.mountParadise(2)
	end
	return returnFunc
end

--灵骑乐园
function WayFuncConvert._FUNC_MOUNT_PARADISE_GIFT()
	local returnFunc = function()
		local ParadiseHelper = require("app.scene.view.mountParadise.ParadiseHelper")
		ParadiseHelper.mountParadise(3)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_MOUNT_PARADISE_CHANGE()
	local returnFunc = function()
		local ParadiseHelper = require("app.scene.view.mountParadise.ParadiseHelper")
		ParadiseHelper.mountParadise(4)
	end
	return returnFunc
end
--灵骑乐园
function WayFuncConvert._FUNC_MOUNT_PARADISE_SHOP()
	local returnFunc = function()
		local ParadiseHelper = require("app.scene.view.mountParadise.ParadiseHelper")
		ParadiseHelper.mountParadise(5)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_OPENACT()
	local returnFunc = function()
		G_SceneManager:showScene("openAct")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_OPENACT_DAILYPAY()
	local returnFunc = function()
		G_SceneManager:showScene("openAct", FunctionConst.FUNC_OPENACT_DAILYPAY)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_OPENACT_DAYSPAY()
	local returnFunc = function()
		G_SceneManager:showScene("openAct", FunctionConst.FUNC_OPENACT_DAYSPAY)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_OPENACT_GACHABACK()
	local returnFunc = function()
		G_SceneManager:showScene("openAct", FunctionConst.FUNC_OPENACT_GACHABACK)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_OPENRANK()
	local returnFunc = function(openShop)
        local OpenRankConfigHelper = require("app.scene.view.openRank.OpenRankConfigHelper")
        local endTime = OpenRankConfigHelper.getActivityEndTime()
        local curTime = G_ServerTime:getTime()
        if curTime > endTime then
            G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
            return
        end
        G_SceneManager:showScene("openRank", openShop)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_OPENRANK_PUSHINFO()
    local returnFunc = function(...)
        local OpenRankHelper = require("app.scene.view.openRank.OpenRankHelper")
        OpenRankHelper.openRankChangePush()
    end
    return returnFunc
end

function WayFuncConvert._FUNC_OPENRANK_NEWS()
    local returnFunc = function(...)
        local OpenRankHelper = require("app.scene.view.openRank.OpenRankHelper")
        OpenRankHelper.openRankNews()
    end
    return returnFunc
end

function WayFuncConvert._FUNC_OPENRANK_GIFT()
    local returnFunc = function(...)
        local popup = require("app.scene.view.openRank.PopupOpenRankShop").new()
        popup:openWithAction()
    end
    return returnFunc
end
------------------回归活动-------------------
function WayFuncConvert._FUNC_RETURN()
	local returnFunc = function()
		G_SceneManager:showScene("return")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RETURN_SIGN()
	local returnFunc = function()
		local ReturnConst = require("app.const.ReturnConst")
		G_SceneManager:showScene("return", ReturnConst.FUNC_SIGN)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RETURN_TASK()
	local returnFunc = function()
		local ReturnConst = require("app.const.ReturnConst")
		G_SceneManager:showScene("return", ReturnConst.FUNC_TASK)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RETURN_THREE()
	local returnFunc = function()
		local ReturnConst = require("app.const.ReturnConst")
		G_SceneManager:showScene("return", ReturnConst.FUNC_LIMIT_TIME)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RETURN_SHOP()
	local returnFunc = function()
		local ReturnConst = require("app.const.ReturnConst")
		G_SceneManager:showScene("return", ReturnConst.FUNC_EXCHANGE)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RETURN_SPECIAL()
	local returnFunc = function()
		local ReturnConst = require("app.const.ReturnConst")
		G_SceneManager:showScene("return", ReturnConst.FUNC_REBATE)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RETURN_SALE()
	local returnFunc = function()
		local ReturnConst = require("app.const.ReturnConst")
		G_SceneManager:showScene("return", ReturnConst.FUNC_SHOP)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HENSHIN_AWAKEN()
	local returnFunc = function(baseId)
		G_SceneManager:showScene("avatar/avatarAwaken",baseId)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_CROSS_GVG()
    local returnFunc = function(...)
		local CrossGVGHelper = require("app.scene.view.crossGVG.CrossGVGHelper")
		CrossGVGHelper.gotoCrossGVG()
    end
    return returnFunc
end

function WayFuncConvert._FUNC_CROSS_GVG_1()
    local returnFunc = function(...)
		local CrossGVGHelper = require("app.scene.view.crossGVG.CrossGVGHelper")
		CrossGVGHelper.gotoCrossGVG()
    end
    return returnFunc
end

function WayFuncConvert._FUNC_CROSS_GVG_SHOP()
	local returnFunc = function(...)
		G_SceneManager:showScene("shop", ShopConst.GUILD_SHOP, 4)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WIZARD_EQUIPMENT()
    local returnFunc = function(type)
    	local WizardHelper = require("app.scene.view.wizard.WizardHelper")
    	WizardHelper.gotoWizardEquipment(type)
    end
    return returnFunc
end

function WayFuncConvert._FUNC_WIZARD_EQUIPMENT_TRAIN_TYPE1()
	local returnFunc = function()
		G_SceneManager:showScene("wizard")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_BAG_WIZARD_EQUIPMENT()
    local returnFunc = function(...)
		
    end
    return returnFunc
end

function WayFuncConvert._FUNC_LINGWEN_PVE()
    local returnFunc = function(...)
        G_SceneManager:showScene("lingwen/main")
    end
    return returnFunc
end

function WayFuncConvert._FUNC_LINGWEN_PVP()
    local returnFunc = function(...)
        G_SceneManager:showScene("lingwen/pvp")
    end
    return returnFunc
end


--五行试炼
function WayFuncConvert._FUNC_WIZARD_TRIAL()
	local returnFunc = function(...)
		G_SceneManager:showScene("wizardTrial")
	end
	return returnFunc
end

--五行试炼挑战
function WayFuncConvert._FUNC_WIZARD_TRIAL_PK(bossId)
	local returnFunc = function(...)
		G_SceneManager:showScene("wizardTrial/pk", {boss_id = bossId})
	end
	return returnFunc
end

--五行试炼组队
function WayFuncConvert._FUNC_WIZARD_TRIAL_GROUP()
	local returnFunc = function(...)
		require("app.scene.view.wizardTrial.PopupWizardTrialBossInviteList").new():openWithAction()
	end
	return returnFunc
end

--五行试炼关注boss复活
function WayFuncConvert._FUNC_WIZARD_TRIAL_FOCUS()
	local returnFunc = function(...)
		local WizardTrialHelper = require("app.scene.view.wizardTrial.WizardTrialHelper")
		WizardTrialHelper.gotoFocus()
	end
	return returnFunc
end

--五行试炼申请列表
function WayFuncConvert._FUNC_WIZARD_TRIAL_APPLYINFO()
	local returnFunc = function(...)
		G_UserData:getWizardTrial():setShow_apply_bubble(false)
		G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
		local PopupWizardTrialTeamApply = require("app.scene.view.wizardTrial.PopupWizardTrialTeamApply").new()
		PopupWizardTrialTeamApply:openWithAction2()
	end
	return returnFunc
end

--五行试炼托管跳转
function WayFuncConvert._FUNC_WIZARD_TRIAL_AUTO_1()
	local returnFunc = function(...)
		local WizardTrialConst = require("app.const.WizardTrialConst")
		local WizardTrialHelper = require("app.scene.view.wizardTrial.WizardTrialHelper")
		WizardTrialHelper.gotoAuto(WizardTrialConst.AUTO_STATE.IN_AUTO)
	end
	return returnFunc
end

--五行试炼托管结算
function WayFuncConvert._FUNC_WIZARD_TRIAL_AUTO_2()
	local returnFunc = function(...)
		local WizardTrialConst = require("app.const.WizardTrialConst")
		local WizardTrialHelper = require("app.scene.view.wizardTrial.WizardTrialHelper")
		WizardTrialHelper.gotoAuto(WizardTrialConst.AUTO_STATE.REWARD)
	end
	return returnFunc
end

-- 战灵图腾GM活动
function WayFuncConvert._FUNC_TOTEM_SLOT()
	local returnFunc = function(noPrompt)
		local TotemActHelper = require("app.scene.view.totemAct.TotemActHelper")
		return TotemActHelper.gotoActivity(noPrompt)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TOTEM_SLOT_TASK()
	local returnFunc = function(noPrompt)
		local TotemActHelper = require("app.scene.view.totemAct.TotemActHelper")
		TotemActHelper.gotoTotemTask()
		return true
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TOTEM_SLOT_SHOP1()
	local returnFunc = function(noPrompt)
		local TotemActHelper = require("app.scene.view.totemAct.TotemActHelper")
		TotemActHelper.gotoTotemGift()
		return true
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TOTEM_SLOT_SHOP2()
	local returnFunc = function(noPrompt)
		local TotemActHelper = require("app.scene.view.totemAct.TotemActHelper")
		TotemActHelper.gotoTotemExchange()
		return true
	end
	return returnFunc
end

-- 五行GM活动
function WayFuncConvert._FUNC_CAPSULE_ACTIVE()
	local returnFunc = function(noPrompt)
		local WuxingHelper = require("app.scene.view.wuxing.WuxingHelper")
		return WuxingHelper.gotoActivity(noPrompt)
	end
	return returnFunc
end

-- 五行GM活动限时礼包
function WayFuncConvert:_FUNC_CAPSULE_ACTIVE_GIFTPACK()
	local returnFunc = function(...)
		local WuxingHelper = require("app.scene.view.wuxing.WuxingHelper")
		WuxingHelper.gotoWuxingGift()
	end
	return returnFunc
end

-- 自选礼包
function WayFuncConvert._FUNC_OPTIONAL_GIFT(themeId)
	if G_SceneManager:getRunningScene():getPopupByName("PopupOptionalGift") then
		G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		return
	end
    if themeId == 0 then
       return 
    end
    local PopupOptionalGift = require("app.scene.view.optionalGift.PopupOptionalGift").new(themeId)
    PopupOptionalGift:open()
end

function WayFuncConvert._FUNC_WIZARD()
    local returnFunc = function(...)
		G_SceneManager:showScene("wizard")
    end
    return returnFunc
end

--五行试炼挑战
function WayFuncConvert._FUNC_WIZARD_TRIAL_PK()
	local returnFunc = function(...)
		G_SceneManager:showScene("wizardTrial/pk")
	end
	return returnFunc
end

--五行试炼
function WayFuncConvert._FUNC_WIZARD_TRIAL()
	local returnFunc = function(...)
		G_SceneManager:showScene("wizardTrial")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_SOUL_TYPE3()
	local returnFunc = function()
		local scene = G_SceneManager:getRunningScene()
		local name = scene:getName()
		if name == "recovery" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("recovery", FunctionConst.FUNC_RECOVERY_SOUL_TYPE3)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SOUL_SELF_MERGE()
	
	local returnFunc = function()
		local scene = G_SceneManager:getRunningScene()
		if scene:getName() == "hero/goldSoulMerge" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("hero/goldSoulMerge")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_WECHAT_VIP()
	local returnFunc = function()
        local idx = math.random(1,2)
        local lineUrl = G_Parameter:get("wechat_jump_" .. idx)
        G_NativeAgent:openURL(lineUrl)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_DAILY_SHOP()
	local returnFunc = function()
		G_SceneManager:showScene("dailyGiftshop")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_DAILY_GIFTPKG()
	local returnFunc = function()
		local curSceneName = G_SceneManager:getRunningSceneName()
		if curSceneName == "activity" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local ActivityConst = require("app.const.ActivityConst")
		G_SceneManager:showScene("activity",ActivityConst.ACT_ID_DAILY_GIFTPKG)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_LUCKY_BOX()
	local returnFunc = function()
		require("app.scene.view.luckyBox.PopupLuckyBox").new():open()
	end
	return returnFunc
end
function WayFuncConvert._FUNC_MYTHIC_EQUIPMENT_SUMMON()
	local returnFunc = function()
        local curSceneName = G_SceneManager:getRunningSceneName()
        if curSceneName == "mythicEquipDraw" then
            G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
            return
        end
		G_SceneManager:showScene("mythicEquipDraw")
	end
	return returnFunc
end
function WayFuncConvert._FUNC_IMMORTAL_RUINS()
	local returnFunc = function(...)
		G_SceneManager:showScene("immortalRuinsMain")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_IMMORTALARTIFACT_HOME()
	local returnFunc = function()
		G_SceneManager:showScene("immortalArtifact/main")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FANTASY_SERVER_REPAY_ADMIN()
	local returnFunc = function()
		G_SceneManager:showScene("fantasyServer/rebate")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FANTASY_SERVER_REPAY()
	local returnFunc = function()
		G_SceneManager:showScene("fantasyServer/rebate")
	end
	return returnFunc
end


function WayFuncConvert._FUNC_FANTASY_SERVER_NEW_SIGN()
    local returnFunc = function()
        G_SceneManager:showScene("fantasyServer/rebate", 2)
    end
    return returnFunc
end

-- 塔防
function WayFuncConvert._FUNC_TOWERDEFENSE()
	local returnFunc = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		TowerDefenseHelper.gotoTowerDefense()
	end
	return returnFunc
end

-- 塔防关卡pve
function WayFuncConvert._FUNC_TOWERDEFENSE_MODE_1()
	local returnFunc = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		TowerDefenseHelper.gotoTowerDefenseStage()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TOWERDEFENSE_MODE_2()
	local returnFunc = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		TowerDefenseHelper.gotoTowerDefensePvp()
	end
	return returnFunc
end

-- 塔防核心养成
function WayFuncConvert._FUNC_TOWERDEFENSE_CORE()
	local returnFunc = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		TowerDefenseHelper.gotoTowerDefenseKernal()
	end

	return returnFunc
end

-- 塔防抽卡
function WayFuncConvert._FUNC_TOWERDEFENSE_GACHA()
	local returnFunc = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		TowerDefenseHelper.gotoTowerDefenseDrawMerge()
	end

	return returnFunc
end

-- 塔防神将养成（先跳转列表）
function WayFuncConvert._FUNC_TOWERDEFENSE_HERO()
	local returnFunc = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		TowerDefenseHelper.gotoTowerDefenseHero()
	end

	return returnFunc
end

-- 塔防任务
function WayFuncConvert._FUNC_TOWERDEFENSE_TASK()
	local returnFunc = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		TowerDefenseHelper.gotoTowerDefenseTask()
	end
	return returnFunc
end

-- 塔防兑换商店
function WayFuncConvert._FUNC_TOWERDEFENSE_SHOP()
	local returnFunc = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		TowerDefenseHelper.gotoTowerDefenseShop()
	end
	return returnFunc
end

-- 塔防礼包商店
function WayFuncConvert._FUNC_TOWERDEFENSE_GIFT()
	local returnFunc = function()
		local TowerDefenseHelper = require("app.scene.view.td.TowerDefenseHelper")
		TowerDefenseHelper.gotoDefaultDrawGiftShop()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SOULCARD_VOYAGE_SHIP()
	local returnFunc = function(boatUid)
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "soulcardVoyage" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("soulcardVoyage/wharf", {shipId = boatUid, isMy = true})
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SOULCARD_VOYAGE_SHIP_OTHER()
	local returnFunc = function()
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "soulcardVoyage" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("soulcardVoyage/wharf", {shipId = false, isMy = false})
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SOULCARD_VOYAGE_SHIP_1()
	local returnFunc = function()
		local SoulcardVoyageHelper = require("app.scene.view.soulcardVoyage.SoulcardVoyageHelper")
		SoulcardVoyageHelper.showMiniIcon = false
		G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
		G_SceneManager:showScene("soulcardVoyage/wharf", {openRecord = true})
	end
	return returnFunc
end

--万圣节
function WayFuncConvert._FUNC_HALLOWEEN()
	local returnFunc = function(noTips)
		if G_UserData:getHalloween():getStartTime() > G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			end
			
			return
		end
		if G_UserData:getHalloween():getEndTime() < G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			end
			
			return
		end
		local curScene = G_SceneManager:getRunningSceneName()
		if curScene == "halloween" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("halloween")
		return true
	end

	return returnFunc
end

function WayFuncConvert._FUNC_HALLOWEEN_TASK()
	local returnFunc = function(noTips)
		if G_UserData:getHalloween():getStartTime() > G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			end
			
			return
		end
		if G_UserData:getHalloween():getEndTime() < G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			end
			
			return
		end
		require("app.scene.view.halloween.PopupHalloweenTask").new():openWithAction()
		return true
	end

	return returnFunc
end

function WayFuncConvert._FUNC_HALLOWEEN_GIFT()
	local returnFunc = function(noTips)
		if G_UserData:getHalloween():getStartTime() > G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			end
			
			return
		end
		if G_UserData:getHalloween():getEndTime() < G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			end
			
			return
		end
		require("app.scene.view.halloween.PopupHalloweenGift").new():openWithAction()
		return true
	end

	return returnFunc
end

function WayFuncConvert._FUNC_HALLOWEEN_2048()
	local returnFunc = function(noTips)
		if G_UserData:getHalloween():getStartTime() > G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			end
			
			return
		end
		if G_UserData:getHalloween():getEndTime() < G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			end
			return
		end
		G_SceneManager:showScene("halloween/game/select")
		return true
	end

	return returnFunc
end

function WayFuncConvert._FUNC_HALLOWEEN_CANDY()
	local returnFunc = function(noTips)
		if G_UserData:getHalloween():getStartTime() > G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			end
			
			return
		end
		if G_UserData:getHalloween():getEndTime() < G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			end
			return
		end
		G_SceneManager:showScene("halloween/candy")
		return true
	end

	return returnFunc
end

function WayFuncConvert._FUNC_HALLOWEEN_SIGN()
	local returnFunc = function(noTips)
		if G_UserData:getHalloween():getStartTime() > G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			end
			
			return
		end
		if G_UserData:getHalloween():getEndTime() < G_ServerTime:getTime() then
			if not noTips then
				G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			end
			
			return
		end
		G_SceneManager:showScene("halloween/sign")
		return true
	end

	return returnFunc
end

function WayFuncConvert._FUNC_HALLOWEEN_SHOP()
	local returnFunc = function()
		if G_UserData:getHalloween():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getHalloween():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("halloween/shop", ShopConst.SHOP_HALLOWEEN, 1)
	end

	return returnFunc
end

function WayFuncConvert._FUNC_HALLOWEEN_SHOP2()
	local returnFunc = function()
		if G_UserData:getHalloween():getStartTime() > G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end
		if G_UserData:getHalloween():getEndTime() < G_ServerTime:getTime() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("halloween/shop", ShopConst.SHOP_HALLOWEEN, 2)
	end

	return returnFunc
end

function WayFuncConvert._FUNC_FUND_MOUNT_TREE(param)
	if param == true then
		--从左下角的小按钮进入的
		local time = G_UserData:getTreasureTreeFund():getStartTime()
		G_UserData:getUserSetting():setTreasureTreeFundEntranceOnce(time)
	end
	local returnFunc = function()
		local ActivityConst = require("app.const.ActivityConst")
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "activity" then
			G_SignalManager:dispatch(SignalConst.EVENT_TO_ACTIVITY_TAB, ActivityConst.ACT_ID_FUND_MOUNT_TREE)
		else
			G_SceneManager:showScene("activity", ActivityConst.ACT_ID_FUND_MOUNT_TREE)
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SOULCARD_VOYAGE_EVENT()
	local returnFunc = function()
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "soulcardVoyage" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("soulcardVoyage")
		end
	end
	return returnFunc
end

-- 战魂
function WayFuncConvert._FUNC_SOULCARD_INFO()
	local returnFunc = function(...)
		 G_SceneManager:showScene("keepSake/keepSakeSoulCard")
	end
	return returnFunc
end

-- 战魂图鉴
function WayFuncConvert._FUNC_SOULCARD_HANDBOOK()
	local returnFunc = function(...)
		 G_SceneManager:showScene("keepSake/souCardHandBook")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HENSHIN_GOLDEN()
	local returnFunc = function(baseId)
		G_SceneManager:showScene("avatar/avatarGolden",baseId)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_HENSHIN_GOLDEN_LIFERANK()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", FunctionConst.FUNC_RECOVERY_HENSHIN_GOLDEN_LIFERANK)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_HENSHIN_GOLDEN_RECYCLING()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", FunctionConst.FUNC_RECOVERY_HENSHIN_GOLDEN_RECYCLING)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ANNIVERSARY3()
	local Anniversary3Helper = require("app.scene.view.anniversary3.Anniversary3Helper")
	return Anniversary3Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY3)
end

-- 三周年庆拼图
function WayFuncConvert._FUNC_ANNIVERSARY3_PUZZLE()
	local Anniversary3Helper = require("app.scene.view.anniversary3.Anniversary3Helper")
	return Anniversary3Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY3_PUZZLE)
end

--三周年庆-锦鲤抽奖
function WayFuncConvert._FUNC_ANNIVERSARY3_LUCK()
	local Anniversary3Helper = require("app.scene.view.anniversary3.Anniversary3Helper")
	return Anniversary3Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY3_LUCK)
end

function WayFuncConvert._FUNC_ANNIVERSARY3_BATTLEPASS()
	local Anniversary3Helper = require("app.scene.view.anniversary3.Anniversary3Helper")
	return Anniversary3Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY3_BATTLEPASS)
end

function WayFuncConvert._FUNC_ANNIVERSARY3_RAIN()
	local Anniversary3Helper = require("app.scene.view.anniversary3.Anniversary3Helper")
	return Anniversary3Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY3_RAIN)
end

function WayFuncConvert._FUNC_ANNIVERSARY3_JOURNEY()
	local Anniversary3Helper = require("app.scene.view.anniversary3.Anniversary3Helper")
	return Anniversary3Helper.showAnniversary3JourneyScene()
end

function WayFuncConvert:_FUNC_ANNIVERSARY3_LIFE()
	local Anniversary3Helper = require("app.scene.view.anniversary3.Anniversary3Helper")
	return Anniversary3Helper.showAnniversary3Life()
end

function WayFuncConvert:_FUNC_ANNIVERSARY3_SKIN_SALE()
	G_SceneManager:showScene("shop",ShopConst.SKIN_SHOP)
end

function WayFuncConvert:_FUNC_ANNIVERSARY3_DAY_SHOP()
	local returnFunc = function()
		local startTime = G_UserData:getAnniversary3():getStartTime()
		local endTime = G_UserData:getAnniversary3():getEndTime()
		local curTime = G_ServerTime:getTime()
		if curTime < startTime or curTime > endTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return false
		end
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "anniversary3/journey" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_ANNIVERSARY2_JOURNEY_SWITCH, 2)
			return false
		end
		G_SceneManager:showScene("anniversary3/journey", 2)
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_ANNIVERSARY3_GIFT_SHOP()
	local returnFunc = function()
		local startTime = G_UserData:getAnniversary3():getStartTime()
		local endTime = G_UserData:getAnniversary3():getEndTime()
		local curTime = G_ServerTime:getTime()
		if curTime < startTime or curTime > endTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return false
		end
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "anniversary3/journey" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			G_SignalManager:dispatch(SignalConst.EVENT_ANNIVERSARY2_JOURNEY_SWITCH, 3)
			return false
		end
		G_SceneManager:showScene("anniversary3/journey", 3)
	end
	return returnFunc
end

function WayFuncConvert:_FUNC_ANNIVERSARY3_GIFT()
	local Anniversary3Helper = require("app.scene.view.anniversary3.Anniversary3Helper")
	return Anniversary3Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY3_GIFT)
end

function WayFuncConvert:_FUNC_ANNIVERSARY3_TIKTOK()
	local Anniversary3Helper = require("app.scene.view.anniversary3.Anniversary3Helper")
	return Anniversary3Helper.gotoFunc(FunctionConst.FUNC_ANNIVERSARY3_TIKTOK)
end

-- 踏雪寻梅
function WayFuncConvert._FUNC_WINTER_SNOWMAN()
	local returnFunc = function()
        G_SceneManager:showScene("snow/main")
	end
	return returnFunc
end

-- 踏雪任务
function WayFuncConvert._FUNC_WINTER_SNOWMAN_TASK()
    local returnFunc = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		SnowHelper.gotoModuleByFuncId(FunctionConst.FUNC_WINTER_SNOWMAN_TASK)
    end
    return returnFunc
end

-- 踏雪每日礼包
function WayFuncConvert._FUNC_WINTER_SNOWMAN_DAILY_GIFT()
    local returnFunc = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		SnowHelper.gotoModuleByFuncId(FunctionConst.FUNC_WINTER_SNOWMAN_DAILY_GIFT)
    end
    return returnFunc
end

-- 堆雪人
function WayFuncConvert._FUNC_WINTER_SNOWMAN_DRESS_UP()
    local returnFunc = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		SnowHelper.gotoModuleByFuncId(FunctionConst.FUNC_WINTER_SNOWMAN_DRESS_UP)
    end
    return returnFunc
end

-- 雪人广场
function WayFuncConvert._FUNC_WINTER_SNOWMAN_SQUARE()
    local returnFunc = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		SnowHelper.gotoModuleByFuncId(FunctionConst.FUNC_WINTER_SNOWMAN_SQUARE)
    end
    return returnFunc
end

-- 碎碎冰
function WayFuncConvert._FUNC_WINTER_SNOWMAN_ICE_CUBE()
    local returnFunc = function()
        local SnowHelper = require("app.scene.view.snow.SnowHelper")
		SnowHelper.gotoModuleByFuncId(FunctionConst.FUNC_WINTER_SNOWMAN_ICE_CUBE)
    end
    return returnFunc
end

-- 兑换商店
function WayFuncConvert._FUNC_WINTER_SNOWMAN_ICE_CUBE_SHOP()
    local returnFunc = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
		SnowHelper.gotoModuleByFuncId(FunctionConst.FUNC_WINTER_SNOWMAN_ICE_CUBE_SHOP)
    end
    return returnFunc
end

-- 碎碎冰商店(礼包商店)
function WayFuncConvert._FUNC_WINTER_SNOWMAN_SHOP()
    local returnFunc = function()
		local SnowHelper = require("app.scene.view.snow.SnowHelper")
        SnowHelper.gotoModuleByFuncId(FunctionConst.FUNC_WINTER_SNOWMAN_SHOP)
    end
    return returnFunc
end


-- 钓鱼
function WayFuncConvert._FUNC_FISHING()
	local returnFunc = function()
		local sceneName = G_SceneManager:getRunningSceneName()
		if sceneName == "fishing/fishing" or sceneName == "fishing" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			local FishingHelper = require("app.scene.view.fishing.FishingHelper")
			FishingHelper.showFishing()
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FISHING_SPOT_SELECT()
	local returnFunc = function()
		local sceneName = G_SceneManager:getRunningSceneName()
		local preSceneName = G_SceneManager:getSceneStackName(G_SceneManager:getSceneStackSize() - 1)
		if sceneName == "fishing/spot" or sceneName == "fishing/fishing" or (sceneName == "activityShop" and preSceneName == "fishing/fishing") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
		else
			G_SceneManager:showScene("fishing/spot")
		end
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FISHING_ROD()
	local returnFunc = function()
		local FishingHelper = require("app.scene.view.fishing.FishingHelper")
		FishingHelper.showFishingRod()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FISHING_HANDBOOK()
	local returnFunc = function(id)
		local FishingHelper = require("app.scene.view.fishing.FishingHelper")
		FishingHelper.showFishingHandBook(id)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FISHING_RANK()
	local returnFunc = function()
		local FishingHelper = require("app.scene.view.fishing.FishingHelper")
		FishingHelper.showFishingRank()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FISHING_LICENSE()
	local returnFunc = function()
		local FishingHelper = require("app.scene.view.fishing.FishingHelper")
		FishingHelper.showFishingLicense()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FISHING_SHOP()
	local returnFunc = function(top,index)
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("activityShop", ShopConst.SHOP_FISHING, top, index)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FISHING_SHOP_1()
	local returnFunc = function(top,index)
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("activityShop", ShopConst.SHOP_FISHING, TopBarStyleConst.STYLE_FISHING_SHOP1, 1)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_FISHING_SHOP_2()
	local returnFunc = function(top,index)
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("activityShop", ShopConst.SHOP_FISHING, TopBarStyleConst.STYLE_FISHING_SHOP2, 2)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_PET_RECYCLE_GLYPH()
	if not G_UserData:getPetRecycle():isPetRecycleUnlock() then
		return
	end
	local SchedulerHelper = require("app.utils.SchedulerHelper")
	SchedulerHelper.newScheduleOnce(handler(self, function ()
		local pop = G_SceneManager:getRunningScene():getPopupByName("PopupItemGuider")
		if pop then
			pop:close()
		end
	end), 0.05)
	G_SceneManager:showScene("petGlyph")
end

--元宵
function WayFuncConvert._FUNC_YUANXIAO_FESTIVAL()
	local festivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
	return festivalHelper.gotoYuanxiaoFestival()
end

function WayFuncConvert._FUNC_YUANXIAO_TASK()
	local festivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
	return festivalHelper.gotoDailyTask()
end

function WayFuncConvert._FUNC_YUANXIAO_GIFT()
	local festivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
	return festivalHelper.gotoDailyGift()
end

function WayFuncConvert._FUNC_YUANXIAO_SIGN()
	local festivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
	return festivalHelper.gotoDailySign()
end

function WayFuncConvert._FUNC_YUANXIAO_LGNITE()
	local festivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
	return festivalHelper.gotoIgnite()
end

function WayFuncConvert._FUNC_YUANXIAO_SHOP()
	local festivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
	return festivalHelper.gotoShop()
end

function WayFuncConvert._FUNC_YUANXIAO_SHOP2()
	local festivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
	return festivalHelper.gotoShop2()
end

function WayFuncConvert._FUNC_YUANXIAO_DROP()
	local festivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
	return festivalHelper.gotoYuanxiaoDrop()
end

function WayFuncConvert._FUNC_YUANXIAO_MADE()
	local isInGuild = G_UserData:getGuild():isInGuild()
	if not isInGuild then
		local function onOkClick()
	        local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	        WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_GUILD)
	    end
	    local popupAlert = require("app.ui.popup.PopupAlert").new(nil, Lang.get("auction_no_guild_notice"), onOkClick)
	    popupAlert:setOKBtn(Lang.get("auction_no_guild_btn"))
	    popupAlert:openWithAction()
		return
	end
    local festivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
    return festivalHelper.gotoYuanxiaoMade()
end

function WayFuncConvert._FUNC_YUANXIAO_SHOPMAIN()
	local festivalHelper = require("app.scene.view.yuanxiaoFestival.YuanxiaoFestivalHelper")
	return festivalHelper.gotoShop2()
end
function WayFuncConvert._FUNC_ALCHEMY_LIANDAN()
	local MountConst = require("app.scene.view.mount.MountConst")
	G_SceneManager:showScene("mount/alchemyLiandan",MountConst.MOUNT_ALCHEMY_PAGE_TYPE_1)
end

function WayFuncConvert._FUNC_ALCHEMY_LINGZHONG()
	local MountConst = require("app.scene.view.mount.MountConst")
	G_SceneManager:showScene("mount/alchemyLiandan",MountConst.MOUNT_ALCHEMY_PAGE_TYPE_1)
end

function WayFuncConvert._FUNC_ALCHEMY_NINGDAN()
	local MountConst = require("app.scene.view.mount.MountConst")
	G_SceneManager:showScene("mount/alchemyLiandan",MountConst.MOUNT_ALCHEMY_PAGE_TYPE_2)
end

function WayFuncConvert._FUNC_ALCHEMY_MAIN()
	local returnFunc = function(alchemyData,isShow,mountBaseId)
		local MountConst = require("app.scene.view.mount.MountConst")
		G_SceneManager:showScene("mount/alchemyTrain",MountConst.MOUNT_ALCHEMY_DETAIL_TYPES.INFO,alchemyData,isShow,mountBaseId)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ALCHEMY_DETAILS()
	local returnFunc = function(alchemyData)
		local MountConst = require("app.scene.view.mount.MountConst")
		G_SceneManager:showScene("mount/alchemyTrain",MountConst.MOUNT_ALCHEMY_DETAIL_TYPES.INFO,alchemyData)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ALCHEMY_STARUP()
	local returnFunc = function(alchemyData)
		local MountConst = require("app.scene.view.mount.MountConst")
		G_SceneManager:showScene("mount/alchemyTrain",MountConst.MOUNT_ALCHEMY_DETAIL_TYPES.STAR_UP,alchemyData)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ALCHEMY_HANDBOOK()
	local returnFunc = function(...)
		local HandBookConst = require("app.const.HandBookConst")
		G_SceneManager:showScene("handBookEquipItem", HandBookConst.EQUIP_ITEM_TAB_ID_ALCHEMY_HANDBOOK)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_ALCHEMY_RECYCLE()
	local returnFunc = function(...)
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", FunctionConst.FUNC_MOUNT_ALCHEMY_RECYCLE)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TOTEM1()
	local returnFunc = function(...)
		local TotemHelper = require("app.scene.view.totem.TotemHelper")
		return TotemHelper.gotoTotem1()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SOULCARD_DECOMPOSE()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", FunctionConst.FUNC_SOULCARD_DECOMPOSE)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SOULCARD_RECOVERY()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", FunctionConst.FUNC_SOULCARD_RECOVERY)
	end
	return returnFunc
end


function WayFuncConvert._FUNC_SUMMER()
	local returnFunc = function(...)
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		if not Summer2Helper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		G_SceneManager:showScene("summer2")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SUMMER_SHOP()
	local returnFunc = function()
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		if not Summer2Helper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		G_SceneManager:showScene("summer2/shop", ShopConst.SHOP_SUMMER_SHOP, 1)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SUMMER_SHOP2()
	local returnFunc = function()
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		if not Summer2Helper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		G_SceneManager:showScene("summer2/shop", ShopConst.SHOP_SUMMER_SHOP, 2)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SUMMER_GACHA()
	local returnFunc = function()
			local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		if not Summer2Helper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		G_SceneManager:showScene("summer2/gacha")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SUMMER_NEWSHOP()
	local returnFunc = function()
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		if not Summer2Helper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		G_SceneManager:showScene("summer2/newShop")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SUMMER_BATTLEPASS()
	local returnFunc = function()
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		if not Summer2Helper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		G_SceneManager:showScene("summer2/battlePass")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SUMMER_TASK()
	local returnFunc = function()
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		if not Summer2Helper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local scene = G_SceneManager:getRunningScene()
		if scene:getPopupByName("PopupSummer2Task") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local PopupSummer2Task = require("app.scene.view.summer2.PopupSummer2Task")
		local popup = PopupSummer2Task.new()
		popup:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SUMMER_PUSHINFO()
	local returnFunc = function()
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		if not Summer2Helper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		local PopupGVGTip = require("app.scene.view.gvg.PopupGVGTip")
        local popup = PopupGVGTip.new(Lang.get("lang_summer2_label47", {sale = Summer2Helper.saleSuccess}), false, function ()
            if not Summer2Helper.isHelpgiftOver() then
				G_SceneManager:showScene("summer2/help")
			end
        end, function ()
			Summer2Helper.saleSuccess = 0
			G_SignalManager:dispatch(SignalConst.EVENT_MAIN_CITY_CHECK_BTNS)
		end)
		popup:open()
		popup:setButtonString(Lang.get("lang_skin_saled_go_buy"))
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SUMMER_HELPGIFT()
	local returnFunc = function()
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		if not Summer2Helper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local Summer2Helper = require("app.scene.view.summer2.Summer2Helper")
		if not Summer2Helper.isHelpgiftOver() then
            G_SceneManager:showScene("summer2/help")
		end
	end
	return returnFunc
end

-- 巅峰竞技
function WayFuncConvert._FUNC_PEAKPVP_MAIN()
	local returnFunc = function()
		local serverTime = G_ServerTime:getTime()
		local actTime = G_UserData:getPeakPvpData():getStartTime()
		if actTime <= 0 or actTime > serverTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end

		local endTime = G_UserData:getPeakPvpData():getEndTime()
		if endTime <= serverTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		local PeakPvpConst = require("app.scene.view.peakPvp.PeakPvpConst")
		local PeakPvpHelper = require("app.scene.view.peakPvp.PeakPvpHelper")
		if PeakPvpHelper.getCurPhase() == PeakPvpConst.PHASE_SHOW then
			G_SceneManager:showScene("peakPvp/champion")
			return
		end

		local runningSceneName = G_SceneManager:getRunningSceneName()
		if runningSceneName == "peakPvp" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return true
		end

		if PeakPvpHelper.isMatchPhase() and PeakPvpHelper.isInMatch() then
			G_SceneManager:showScene("peakPvp/match")
			return
		end

		G_SceneManager:showScene("peakPvp")
	end

	return returnFunc
end

-- 巅峰竞技商店
function WayFuncConvert._FUNC_PEAKPVP_SHOP()
	local returnFunc = function()
		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("activityShop", ShopConst.SHOP_PEAKPVP_SHOP, TopBarStyleConst.STYLE_PEAKPVP_SHOP)
		local ShopDataHelper = require("app.utils.data.ShopDataHelper")
		ShopDataHelper.setShopTagsRedPointRecord(ShopConst.SHOP_PEAKPVP_SHOP, 1)
	end
	
	return returnFunc
end

-- 巅峰奖励
function WayFuncConvert._FUNC_PEAKPVP_REWARD()
	local returnFunc = function()

		local serverTime = G_ServerTime:getTime()
		local actTime = G_UserData:getPeakPvpData():getStartTime()
		if actTime <= 0 or actTime > serverTime then
			G_Prompt:showTip(Lang.get("customactivity_avatar_act_not_open"))
			return
		end

		local endTime = G_UserData:getPeakPvpData():getEndTime()
		if endTime <= serverTime then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end

		G_SceneManager:showScene("peakPvp/reward")
	end
	
	return returnFunc
end
function WayFuncConvert._FUNC_SUPERPOWER()
	local returnFunc = function()
		G_SceneManager:showScene("superPower")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SEVEN_DAY_RECHARGE()
	local returnFunc = function()
        require("app.scene.view.7DayRecharge.Popup7DayRechargeView").new():openWithAction()
	end
	return returnFunc
end
--千抽福利
function WayFuncConvert._FUNC_LAUNCH_BONUS()
	local returnFunc = function()
        require("app.scene.view.launchBonus.PopupLaunchBonus").new():open()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_RECOVERY_SUPERPOWER()
	local returnFunc = function()
		local RecoveryConst = require("app.const.RecoveryConst")
		G_SceneManager:showScene("recovery", FunctionConst.FUNC_RECOVERY_SUPERPOWER)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HAND_BOOK_SUPERPOWER()
	local returnFunc = function(...)
		local HandBookConst = require("app.const.HandBookConst")
		G_SceneManager:showScene("handBookEquipItem", HandBookConst.EQUIP_ITEM_TAB_ID_SUPERPOWER)
	end
	return returnFunc
end

--灵印重铸
function WayFuncConvert._FUNC_TOTEM_REFORGE()
	local returnFunc = function()
		local FunctionCheck = require("app.utils.logic.FunctionCheck")
		if not FunctionCheck.funcIsOpened(FunctionConst.FUNC_TOTEM_REFORGE)	then
			return false
		end
		G_SceneManager:showScene("totem/reforge")
	end
	return returnFunc
end

--西行补贴
function WayFuncConvert._FUNC_CHASE_REWARD()
	local returnFunc = function()
		G_SceneManager:showScene("chase")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HERO_RED_TO_GOLD(param)
	local returnFunc = function()
		local HeroSkin = require("app.config.hero_skin")
		local heroSkinCfg = HeroSkin.get(param)
		local heroUnit = heroSkinCfg and G_UserData:getHero():getUnitDataWithBaseId(heroSkinCfg.hero_id)
		if not heroUnit then
			G_Prompt:showTip(Lang.get("hero_list_no_get_tips"))
			return
		end
		if not heroUnit:isCanUpGold() and not heroUnit:isRedUpGold() then
			G_Prompt:showTip(Lang.get("lang_hero_up_gold_15"))
			return
		end

		local HeroConst = require("app.const.HeroConst")
		G_SceneManager:showScene("heroTrain", HeroConst.HERO_RANGE_TYPE_3, HeroConst.HERO_TRAIN_UP_GOLD, heroUnit:getId())
	end

	return returnFunc
end


--
function WayFuncConvert._FUNC_LIBRARY()
	local returnFunc = function()
		
		local totalCount = G_UserData:getLibraryStage():getTotalEventCount()
		if totalCount <= 0 then
			G_Prompt:showTip(Lang.get("lang_openRank_34"))
		else
		G_SceneManager:showScene("superpowerLibrary")
	end
		
		
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TICKET()
	local returnFunc = function()
		local TicketHelper = require("app.scene.view.ticket.TicketHelper")
		if not TicketHelper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local scene = G_SceneManager:getRunningSceneName()
		if scene == "ticket" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("ticket")
	end
	return returnFunc
end


function WayFuncConvert._FUNC_TICKET_TASK()
	local returnFunc = function()
		local TicketHelper = require("app.scene.view.ticket.TicketHelper")
		if not TicketHelper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local scene = G_SceneManager:getRunningScene()
		if scene:getPopupByName("PopupTicketTask") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local PopupTicketTask = require("app.scene.view.ticket.PopupTicketTask")
		local popup = PopupTicketTask.new()
		popup:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TICKET_GACHA()
	local returnFunc = function()
		local TicketHelper = require("app.scene.view.ticket.TicketHelper")
		if not TicketHelper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local scene = G_SceneManager:getRunningSceneName()
		if scene == "ticket/gacha" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("ticket/gacha")
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TICKET_GIFT()
	local returnFunc = function()
		local TicketHelper = require("app.scene.view.ticket.TicketHelper")
		if not TicketHelper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local scene = G_SceneManager:getRunningScene()
		if scene:getPopupByName("PopupTicketGift") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local PopupTicketGift = require("app.scene.view.ticket.PopupTicketGift")
		local popup = PopupTicketGift.new()
		popup:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TICKET_SHOP()
	local returnFunc = function()
		local TicketHelper = require("app.scene.view.ticket.TicketHelper")
		if not TicketHelper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local scene = G_SceneManager:getRunningScene()
		if scene:getPopupByName("PopupDrawActivityShop") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		local params = {}
		params.shopId = ShopConst.SHOP_TICKET_SHOP
		params.topId = TopBarStyleConst.STYLE_TICKET_SHOP
		params.endTime = G_UserData:getTicket():getEndTime()
		params.spineId = 4403
		params.spineOffset = cc.p(0, 0)
		params.isShopFix = false
		params.imgTitleSrc = Path.getTicketImageText("txt_ggl_xslb")
		local PopupDrawShop = require("app.scene.view.activityShop.PopupDrawActivityShop").new(nil, params)
		PopupDrawShop:openWithAction2()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TICKET_SHOP2()
	local returnFunc = function()
		local TicketHelper = require("app.scene.view.ticket.TicketHelper")
		if not TicketHelper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local scene = G_SceneManager:getRunningSceneName()
		if scene == "activityShop" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end

		local TopBarStyleConst = require("app.const.TopBarStyleConst")
		G_SceneManager:showScene("activityShop", ShopConst.SHOP_TICKET_SHOP2, TopBarStyleConst.STYLE_TICKET_SHOP2, 1)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_TICKET_REDPACKET()
	local returnFunc = function()
		local TicketHelper = require("app.scene.view.ticket.TicketHelper")
		if not TicketHelper.isOpen() then
			G_Prompt:showTip(Lang.get("customactivity_tips_already_finish"))
			return
		end
		local scene = G_SceneManager:getRunningScene()
		if scene:getPopupByName("PopupTicketRedpacketList") then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local PopupTicketRedpacketList = require("app.scene.view.ticket.PopupTicketRedpacketList")
		local popup = PopupTicketRedpacketList.new()
		popup:openWithAction()
	end
	return returnFunc
end

function WayFuncConvert._FUNC_LIBRARY_PACKAGE()
	local returnFunc = function(...)
		-- showScene 前截取当前屏幕，作为背包界面的背景（进入背包后画面已切换，无法再截）
		local UIHelper = require("yoka.utils.UIHelper")
		local screenFrame = UIHelper.captureScreenSpriteFrame()
		G_SceneManager:showScene("library/package", screenFrame)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_SPECIAL_DRAW()
	local returnFunc = function(...)
		local level = G_UserData:getRecruitData():getDraw_level()
		local DrawCardHelpr = require("app.scene.view.drawCard.DrawCardHelpr")
		local special_limit = DrawCardHelpr.getParameter("special_limit")
		if level < special_limit then
			G_Prompt:showTip(Lang.get("lang_draw_card_label_7", {level = special_limit}))
			return
		end
		local scene = G_SceneManager:getRunningSceneName()
		if scene == "drawCard" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		G_SceneManager:showScene("drawCard", 2, 2)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HONGMENG_SHOP()
	local returnFunc = function(...)
		local level = G_UserData:getRecruitData():getDraw_level()
		local DrawCardHelpr = require("app.scene.view.drawCard.DrawCardHelpr")
		local special_limit = DrawCardHelpr.getParameter("special_limit")
		if level < special_limit then
			-- PLAN FIX 24: Saat event Dunia Harmoni aktif, langsung arahkan ke Toko Harmoni (Shop 66) alih-alih memblokir level Pool Kartu
			local okG, GachaHelper = pcall(require, "app.scene.view.gacha.GachaHelper")
			if okG and GachaHelper and (GachaHelper.isActivityOpen() or GachaHelper.isActivityOpen2()) and not GachaHelper.isOver() then
				if G_SceneManager:getRunningSceneName() == "activityShop" then
					G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
					return
				end
				local okCfg, confg = pcall(GachaHelper.getConfig)
				local shopId = (okCfg and confg and confg.shop_id) or ShopConst.SHOP_GACHA_HERO_SHOP
				local topBar = (okCfg and confg and confg.shop_top) or TopBarStyleConst.STYLE_GACHA_SHOP
				G_SceneManager:showScene("activityShop", shopId, topBar, 2)
				return
			end
			G_Prompt:showTip(Lang.get("lang_draw_card_label_7", {level = special_limit}))
			return
		end
		local scene = G_SceneManager:getRunningSceneName()
		if scene == "shopFix" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local function_level = require("app.config.function_level")
		local name = function_level.get(FunctionConst.FUNC_HONGMENG_SHOP).name
		G_SceneManager:showScene("shopFix", {ShopConst.SHOP_HONGMENG_SHOP, ShopConst.SHOP_HONGMENG_SHOP2}, TopBarStyleConst.STYLE_GACHA_SHOP, name, 1)
	end
	return returnFunc
end

function WayFuncConvert._FUNC_HONGMENG_SHOP2()
	local returnFunc = function(...)
		local level = G_UserData:getRecruitData():getDraw_level()
		local DrawCardHelpr = require("app.scene.view.drawCard.DrawCardHelpr")
		local special_limit = DrawCardHelpr.getParameter("special_limit")
		if level < special_limit then
			-- PLAN FIX 24: Saat event Dunia Harmoni aktif, langsung arahkan ke Toko Harmoni (Shop 66 Tab Kado)
			local okG, GachaHelper = pcall(require, "app.scene.view.gacha.GachaHelper")
			if okG and GachaHelper and (GachaHelper.isActivityOpen() or GachaHelper.isActivityOpen2()) and not GachaHelper.isOver() then
				if G_SceneManager:getRunningSceneName() == "activityShop" then
					G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
					return
				end
				local okCfg, confg = pcall(GachaHelper.getConfig)
				local shopId = (okCfg and confg and confg.shop_id) or ShopConst.SHOP_GACHA_HERO_SHOP
				local topBar = (okCfg and confg and confg.shop_top) or TopBarStyleConst.STYLE_GACHA_SHOP
				G_SceneManager:showScene("activityShop", shopId, topBar, 2)
				return
			end
			G_Prompt:showTip(Lang.get("lang_draw_card_label_7", {level = special_limit}))
			return
		end
		local scene = G_SceneManager:getRunningSceneName()
		if scene == "shopFix" then
			G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_WAY_GUILDER)
			return
		end
		local function_level = require("app.config.function_level")
		local name = function_level.get(FunctionConst.FUNC_HONGMENG_SHOP).name
		G_SceneManager:showScene("shopFix", {ShopConst.SHOP_HONGMENG_SHOP, ShopConst.SHOP_HONGMENG_SHOP2}, TopBarStyleConst.STYLE_GACHA_SHOP, name, 2)
	end
	return returnFunc
end

--神装冲刺
function WayFuncConvert._FUNC_EQUIPMENT_ACTIVITY_SPRINT()
	local returnFunc = function(...)
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		local config = ActSprintHelper.getSprintInfoByFunctionId(FunctionConst.FUNC_EQUIPMENT_ACTIVITY)
		G_SceneManager:showScene("actSprint", config.id)
	end
	return returnFunc
end
--荒神冲刺
function WayFuncConvert._FUNC_PET_ACTIVITY_SPRINT()
	local returnFunc = function(...)
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		local config = ActSprintHelper.getSprintInfoByFunctionId(FunctionConst.FUNC_PET_ACTIVITY)
		G_SceneManager:showScene("actSprint", config.id)
	end
	return returnFunc
end
--战灵冲刺
function WayFuncConvert._FUNC_BATTLE_SOUL_GACHA_SPRINT()
	local returnFunc = function(...)
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		local config = ActSprintHelper.getSprintInfoByFunctionId(FunctionConst.FUNC_BATTLE_SOUL_GACHA)
		G_SceneManager:showScene("actSprint", config.id)
	end
	return returnFunc
end
--仙藏冲刺
function WayFuncConvert._FUNC_MYTHIC_EQUIPMENT_SUMMON_SPRINT()
	local returnFunc = function(...)
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		local config = ActSprintHelper.getSprintInfoByFunctionId(FunctionConst.FUNC_MYTHIC_EQUIPMENT_SUMMON)
		G_SceneManager:showScene("actSprint", config.id)
	end
	return returnFunc
end



function WayFuncConvert._FUNC_LIBRARY_RANK()
	local returnFunc = function(...)
		local totalCount = G_UserData:getLibraryStage():getTotalEventCount()
		if totalCount <= 0 then
			G_Prompt:showTip(Lang.get("cross_mine_not_open"))
		else
			G_SceneManager:showDialog("app.scene.view.superpowerLibrary.PopupLibraryRankLayer")
		end
		
	end
	return returnFunc
end

--重逢福利
function WayFuncConvert._FUNC_RETURN_WELFARE()
	local returnFunc = function()
		G_SceneManager:showScene("returnWelfare")
	end
	return returnFunc
end

--鸿蒙冲刺
function WayFuncConvert._FUNC_SPECIAL_DRAW_SPRINT()
	local returnFunc = function(...)
		local ActSprintHelper = require("app.scene.view.actSprint.ActSprintHelper")
		local config = ActSprintHelper.getSprintInfoByFunctionId(FunctionConst.FUNC_SPECIAL_DRAW)
		G_SceneManager:showScene("actSprint", config.id)
	end
	return returnFunc
end

return WayFuncConvert