local Path = {}
local LangUtils = require("app.utils.LangUtils")

local function addPath(paths)
	for k, v in pairs(paths) do
		Path[k] = v
	end
end

addPath(import(".PathNew"))

--
local png_suffix = ".png"
local jpg_suffix = ".jpg"
local json_suffix = ".json"
local mp3_suffix = ".mp3"
local csb_suffix = ".csb"
local plist_suffix = ".plist"
local ttf_suffix = ".ttf"

local fnt_suffix = ".fnt"
local shader_suffix = ".fsh"

local acb_suffix = ".acb"

local SERVER_STATUS_IMGS = {
	"login_t1",
	"login_t1",
	"login_t2",
	"login_t3",
	"login_t3",
	"login_t3",
	"login_t1",
	"login_t1",
	"",
	"",
	"server_xianxing02"
}
local SERVER_STATUS_IMGS_2 = {
	"",
	"server_xinfu",
	"server_huobao",
	"server_preserve",
	"server_preserve",
	"server_preserve",
	"server_xinfu",
	"server_xinfu",
	"",
	"",
	"server_xianxing"
}

-- 多语言，获得实际图片路径
function Path.getLanguagePath(cnPath)
	if Lang.lang == Lang.CN then
		return cnPath
	end

	local index = string.find(cnPath,"/")
	if not index then
		return cnPath
	end
	local languangePath = "res/i18n/"..Lang.lang.."/"..cnPath
	-- print("[ Path.getLanguagePath cnPath "..cnPath..", languagePath "..languangePath.." ]")
	if cc.FileUtils:getInstance():isFileExist(languangePath) then
		return languangePath
	end
	return cnPath
end

-- 获取实际语言路径，中文直接返回，海外的如果没有对应语言的，返回英文的
function Path.getLanguagePath2(cnPath)
	if Lang.lang == Lang.CN then
		return cnPath
	end

	local index = string.find(cnPath,"/")
	if not index then
		return cnPath
	end
	
	local languangePath = "res/i18n/"..Lang.lang.."/"..cnPath
	-- print("[ Path.getLanguagePath cnPath "..cnPath..", languagePath "..languangePath.." ]")
	if cc.FileUtils:getInstance():isFileExist(languangePath) then
		return languangePath
	end
	
	return "res/i18n/en/"..cnPath
end

--多语言，获取语音实际路径 (PLAN 1.1: cek res/i18n/ & i18n/ di extra.assets + fallback ke en / cnPath)
function Path.getVoiceLanguagePath(cnPath)
	if not cnPath or cnPath == "" then
		return cnPath
	end
	if Lang.voiceLang == nil or Lang.voiceLang == Lang.CN then
		return cnPath
	end

	local index = string.find(cnPath,"/")
	if not index then
		return cnPath
	end
	local lang = Lang.voiceLang
	if lang == Lang.JA then
		lang = "jp"
	end
	local fu = cc.FileUtils and cc.FileUtils:getInstance()
	local candidates = {
		"res/i18n/"..lang.."/"..cnPath,
		"i18n/"..lang.."/"..cnPath,
	}
	if lang ~= "en" then
		table.insert(candidates, "res/i18n/en/"..cnPath)
		table.insert(candidates, "i18n/en/"..cnPath)
	end
	table.insert(candidates, "res/"..cnPath)
	table.insert(candidates, cnPath)
	if fu and fu.isFileExist then
		for _, p in ipairs(candidates) do
			if fu:isFileExist(p) then
				return p
			end
		end
	end
	return cnPath
end

-- 多语言，获得实际图片路径,找不到也不转换为中文路径
function Path.getLanguagePathNoConvert(cnPath)
	if Lang.lang == Lang.CN then
		return cnPath
	end
	return "res/i18n/"..Lang.lang.."/"..cnPath
end

function Path.getCommonFont()
	return Path.getFont("HYWenHei-75W")
end

function Path.getFontJson()
	return "fonts/font.json"
end

function Path.getFont(id)
	return "fonts/" .. id .. ttf_suffix
end

function Path.getCSB(id, sceneName)
	return "csui/" .. (sceneName == nil and "" or (sceneName .. "/")) .. id .. csb_suffix
end

-- shader
function Path.getShader(id)
	return "shaders/" .. id .. shader_suffix
end
--

-- 剧情json
function Path.getStoryDataPath(filePath, id)
	return "csui/storyPlayJson/" .. filePath .. "/StoryPlayNode_" .. id .. json_suffix
end
--

-- 特效相关
function Path.getEffectSpine(id)
	return "ui_effect/spine/" .. id
end
--

-- 战斗相关
function Path.getFightEffectSpine(id)
	return "fight/effect/" .. id
end

function Path.getSceneAction(id)
	return "fight/action/" .. id .. "_scene.ani"
end

function Path.getAttackerAction(id)
	return "fight/action/" .. id .. "_attacker.ani"
end

function Path.getTargetAction(id, cell)
	if cell then
		return "fight/action/" .. id .. "_target_" .. cell .. ".ani"
	end
	return "fight/action/" .. id .. "_target.ani"
end

function Path.getBuffFightIcon(id)
	return "ui2/battle/buffcard/" .. id .. png_suffix
end

-- spine相关
function Path.getSpine(id)
	return "spine/" .. id
end

function Path.getChatRoleRes(id)
	return "storyres/" .. id .. png_suffix
end

function Path.getStorySpine(id)
	return "storyspine/" .. id .. "_big"
end

function Path.getStorySpinePointAsset(id)
	return "storyspine/" .. id
end

function Path.getStorySpineBg(id,suffix)
	if suffix then
		return "storyspine/"..id.."_bigbg"..suffix
	end
	return "storyspine/"..id.."_bigbg"	
end
--

-- audio相关
function Path.getAudio(src)
	return src
end

function Path.getPcmData(id)
	return "pcm/" .. id .. ".txt"
end

function Path.getHeroVoice(id)
	return Path.getVoiceLanguagePath("audio/voice/" .. id .. acb_suffix)
end

function Path.getSkillVoice(id)
	return Path.getVoiceLanguagePath("audio/voice/" .. id .. acb_suffix)
end

function Path.getEffectVoice(id)
	return Path.getVoiceLanguagePath("audio/voice/" .. id .. acb_suffix)
end

function Path.getChineseEffectVoice(id)
	return "audio/voice/" .. id .. acb_suffix
end

function Path.getSkillVoiceWithNoSuffix(id)
	return Path.getVoiceLanguagePath("audio/tempVoice/"..id)
end

function Path.getFightSound(id)
	local FightSkillTool = require("app.scene.view.test.fightSkill.FightSkillTool")
	if FightSkillTool.TEST_WAV then
		return "audio/skill/" .. id .. mp3_suffix
	else
		--if Lang.voiceLang == Lang.CN or Lang.voiceLang == Lang.TW then
			---- 语音时中文
			--return "audio/skill/" .. id .. acb_suffix
		--else
			---- 语音非中文
			--return "i18n/"..Lang.voiceLang.."/audio/skill/"..id..acb_suffix
		--end
		return "audio/skill/" .. id .. acb_suffix		
	end
end

-- icon相关
function Path.getMainIconImage(id)
    return Path.getLanguagePath("icon/main2/" .. id .. png_suffix)
end

function Path.getExploreTreasureBigIcon(id)
    return Path.getLanguagePath("icon/treasurebig/" .. id .. png_suffix)
end

function Path.getResourceMiniIcon(id)
    return Path.getLanguagePath("icon/resourcemini/" .. id .. png_suffix)
end

function Path.getChapterBox(id)
    return Path.getLanguagePath("icon/common/" .. id .. png_suffix)
end

function Path.getCommonIcon(module,id,noLanguage)
	if noLanguage then
		return "icon/"..module.."/"..id..png_suffix
	end
    return Path.getLanguagePath("icon/" .. module .. "/" .. id .. png_suffix)
end

function Path.getCommonIconBox(id)
    return Path.getLanguagePath("icon/common/" .. id .. png_suffix)
end

function Path.getInstrumentIcon(id)
    return Path.getLanguagePath("icon/instrument/" .. id .. png_suffix)
end

function Path.getInstrumentImage(id)
	return "ui2/instrument/" .. id .. png_suffix
end

function Path.getInstrumentText(id)
	return Path.getLanguagePath("ui2/text/instrument/" .. id .. png_suffix)
end

function Path.getWorldBossIcon(id)
	if not id then
        return Path.getLanguagePath("icon/main2/btn_main_enter_worldboss1" .. png_suffix)
	end

    return Path.getLanguagePath("icon/main2/btn_main_enter_worldboss" .. id .. png_suffix)
end

------------------ 以下部分是新UI路径 -------------------------
--获取各种frame
function Path.getUICommonFrame(id)
	return "ui2/common/frame/" .. id .. png_suffix
end
function Path.getCommonImage(id)
	return "ui2/common/" .. id .. png_suffix
end

function Path.getCommonButtonImage(id)
	return "ui2/common/btn/" .. id .. png_suffix
end

function Path.getTeamUI(id)
	return "ui2/team/" .. id .. png_suffix
end
function Path.getCommonSignImage(id)
	return "ui2/common/sign/" .. id .. png_suffix
end

--获取武将阵营icon
local COUNTRY_IMG = {
	[1] = "xian",
	[2] = "sheng",
	[3] = "ming",
	[4] = "yao",
	[5] = "quan",
	[6] = "shenmo"
}
function Path.getCountryImg(id)
	if not COUNTRY_IMG[id] then
		return "ui2/common/sign/" .. "rebel_sign_wushuxing_s" .. png_suffix
	end

	return "ui2/common/sign/" .. "sign_com_" .. COUNTRY_IMG[id] .. png_suffix
end

function Path.getCountryImgSmall(id)
	if not COUNTRY_IMG[id] then
		return "ui2/common/sign/" .. "rebel_sign_wushuxing_s" .. png_suffix
	end
	return "ui2/common/sign/sign_com_" .. COUNTRY_IMG[id] .. png_suffix
end

function Path.getCountryImgBig(id)
	return "ui2/common/sign/sign_com_"..COUNTRY_IMG[id].."02"..png_suffix
end

function Path.getCommonSign(id)
	return "ui2/common/sign/" .. id .. png_suffix
end

function Path.getArenaRes(id,suffix)
	if suffix then
		return "ui2/arena/"..id..suffix
	end
	return "ui2/arena/" .. id .. png_suffix
end

function Path.getTeamComImg(id)
	return "ui2/common/" .. id .. png_suffix
end

--icon medium背景资源
function Path.getFrame(id)
	return "ui2/common/frame/" .. id .. png_suffix
end

function Path.getMailImg(id) --邮件
	return "ui2/mail/" .. id .. png_suffix
end

function Path.getCommonUI(id)
	return "ui2/common/" .. id .. png_suffix
end

function Path.getCommonBtnUI(id)
	return "ui2/common/btn/" .. id .. png_suffix
end

function Path.getArenaNum(id)
	return "ui2/arena/num/" .. id .. png_suffix
end

--器灵
function Path.getArtifactSoulImgNew(id)
	return "ui2/artifactSoul/" .. id .. png_suffix
end

function Path.getArtifactRes(id)
	return "ui2/artifact/" .. id .. png_suffix
end

function Path.getHomeRes(id)
	return "ui2/home/" .. id .. png_suffix
end

function Path.getHomeBtnRes(id)
	return "ui2/home/btn/" .. id .. png_suffix
end

function Path.getHomeFurnitureRes(id)
	return "maplist/home/furniture/" .. id .. png_suffix
end

-- 背包
function Path.getPackageImage(id)
	return "ui2/package/" .. id .. png_suffix
end

-- 矿战
function Path.getMineCraftImage(id)
	return "ui2/mine/" .. id .. png_suffix
end

-- 矿坑图
function Path.getMinePictureImage(id)
	return "maplist/mine/pit_picture/" .. id
end

function Path.getAuctionRes(id)
	return "ui2/auction/" .. id .. png_suffix
end

function Path.getEmbattle(id)
	return "ui2/embattle/" .. id .. png_suffix
end

-- 每日副本
function Path.getDailyDungeonImage(id, noSuffix)
	if noSuffix then
		return "ui2/dailyDungeon/" .. id
	else
		return "ui2/dailyDungeon/" .. id .. png_suffix
	end
end

function Path.getEquipmentImage(id)
	return "ui2/equipment/" .. id .. png_suffix
end

-- maplist资源获取
function Path.getMapListImage(id)
	if not id or id == "" or id == "0" then
		return nil
	end
	return "maplist/" .. id
end

-- 获得插画需要的资源
function Path.getInsertImage(id)
	return "maplist/main_story/picture/" .. id .. jpg_suffix
end

--排行榜
function Path.getRankIcon(id)
	return "ui2/complexRank/com/com_rank_icon" .. id .. png_suffix
end

function Path.getRankBgNew(id)
	return "ui2/complexRank/com/rank_mcbg" .. id .. png_suffix
end

-- 主城
function Path.getMainImage(id)
	return "ui2/main/" .. id .. png_suffix
end

function Path.getTerritoryImgRes(id)
	return "ui2/territory/" .. id .. png_suffix
end

-- 阵营竞技
function Path.getCampRaceImage(id)
	return "ui2/campRace/" .. id .. png_suffix
end

-- 阵营竞技阵营图标（大）
function Path.getCampRaceCountryImage(id)
	return "ui2/campRace/icon" .. id .. png_suffix
end

-- 至宝
function Path.getSupremeTreasureIcon(id)
	return "maplist/supreme_treasure/" .. id .. png_suffix
end

function Path.getSupremeTreasureBg(id, suffix)
	suffix = suffix or png_suffix
	return "maplist/supreme_treasure/bg/" .. id .. suffix
end

function Path.getSupremeTreasureName(id)
    return Path.getLanguagePath("ui2/text/supTreasure/"..id..png_suffix)
end

--
--图鉴
function Path.getHandBookNewResByModule(module, id, suffix)
	suffix = suffix or png_suffix
	return "ui2/handbook/" .. module .. "/" .. id .. suffix
end

function Path.getHandbookNewImage(id)
	return "ui2/handbook/" .. id .. png_suffix
end

function Path.getHandBookHeroTabImg(id)
	if not COUNTRY_IMG[id] then
		return "ui2/handbook/com/" .. "sign_com_" .. COUNTRY_IMG[1] .. "02" .. png_suffix
	end
	return "ui2/handbook/com/" .. "sign_com_" .. COUNTRY_IMG[id] .. "02" .. png_suffix
end

local SERVER_STATUS_IMGS = {
	"fwq_sign_3",
	"fwq_sign_3",
	"fwq_sign_2",
	"fwq_sign_1",
	"fwq_sign_1",
	"fwq_sign_1",
	"fwq_sign_1",
	"fwq_sign_3",
	"",
	"",
	"server_xianxing02"
}
local SERVER_STATUS_IMGS_2 = {
	"",
	"server_xinfu",
	"server_huobao",
	"server_preserve",
	"server_preserve",
	"server_preserve",
	"server_xinfu",
	"server_xinfu",
	"",
	"",
	"server_xianxing"
}

function Path.getChooseServerRes(id)
	return "ui2/login/" .. id .. png_suffix
end

function Path.getServerStatusIcon(status)
	local img = SERVER_STATUS_IMGS[status]
	local statusIcon = Path.getChooseServerRes(img)
	return statusIcon, img and img ~= ""
end

function Path.getServerStatusBigIcon(status)
	return Path.getChooseServerRes(SERVER_STATUS_IMGS_2[status])
end

function Path.getLogin(id,suffix,noSuffix)
	if noSuffix then
		return "ui2/login/"..id
	end
	
	if suffix then
		return "ui2/login/" .. id .. suffix
	else
		return "ui2/login/" .. id .. png_suffix
	end
	
end

--获取文字图片
function Path.getComSignet(id)
	return "ui2/common/sign/" .. id .. png_suffix
end

function Path.getChatFaceMiniRes(id)
	return "ui2/face/mini/" .. id .. png_suffix
end

function Path.getHomeSignRes(id)
	return "maplist/home/sign/" .. id .. png_suffix
end

function Path.getChatFaceRes(id, noSuffix)
	if noSuffix then
		return "ui2/face/mini/"..id
	end
	return "ui2/face/mini/" .. id .. png_suffix
end

function Path.getChatImg(id)
	return "ui2/chat/" .. id .. png_suffix
end

--门派boss
function Path.getWorldBossImag(id)
	return "ui2/worldBoss/" .. id .. png_suffix
end

function Path.getWorldBossBtn(id)
	return "ui2/countryboss/btn/" .. id .. png_suffix
end

function Path.getEquipmentRes(id)
	return "ui2/equipment/" .. id .. png_suffix
end

function Path.getTowerImg(id)
	return "ui2/tower/" .. id .. png_suffix
end

function Path.getFriendRes(id)
	return "ui2/friend/" .. id .. png_suffix
end

--商店
function Path.getNewShopSubModuleRes(module, resId)
	return "ui2/shopNew/" .. module .. "/" .. resId .. png_suffix
end

function Path.getNewShopRes(resId)
	return "ui2/shopNew/" .. resId .. png_suffix
end

function Path.getMainMoreRes(id)
	return "ui2/common/btn/" .. id .. png_suffix
end

function Path.getAchievementNewPath(id)
	return "ui2/achievement/" .. id .. png_suffix
end

function Path.getNewDailyMissionRes(resId)
	return "ui2/dailyMission/" .. resId .. png_suffix
end

function Path.getGuildResNew(id)
	return "ui2/guild/" .. id .. png_suffix
end

function Path.getGuildFlagRes(id)
	return "ui2/guild/flag/" .. id .. png_suffix
end

function Path.getFavorBg(id)
	return "maplist/favourability/" .. id .. png_suffix
end

-- 战力对比
function Path.getPowerCompare(id)
	return "ui2/powerCompare/" .. id .. png_suffix
end

function Path.getWayBg(id)
	return "ui2/wayBg/" .. id .. png_suffix
end

function Path.getJoystick(id)
	return "ui2/joystick/" .. id .. png_suffix
end

function Path.getStageBoxRes(id)
	return "ui2/stage/" .. id .. png_suffix
end

function Path.redPacketRes(id)
	return "ui2/guildPacket/" .. id .. png_suffix
end

--远征
function Path.getCrusadeRes(id, module)
	if module then
		return "ui2/crusade/" .. module .. "/" .. id .. png_suffix
	else
		return "ui2/crusade/" .. id .. png_suffix
	end
end

function Path.getRunningMan(id)
	return "ui2/runningMan/" .. id .. png_suffix
end

function Path.getRunningManMap(id)
	return "maplist/runningMan/" .. id .. png_suffix
end

-- 灵虚副本
function Path.getMultiDungeonImg(id)
	return "ui2/multiDungeon/" .. id .. png_suffix
end

-- 信物
function Path.getKeepSakeFrameRes(id)
	return "ui2/keepSake/frame/" .. id .. png_suffix
end

function Path.getKeepSakeRes(id)
	return "ui2/keepSake/" .. id .. png_suffix
end

function Path.getKeepSakeIcon(id)
    return Path.getLanguagePath("icon/keepsake/" .. id .. png_suffix)
end

function Path.getRebelColorSignImg(id)
	return "ui2/rebel/tfxm_sign_" .. id .. png_suffix
end

function Path.getRebelImage(id)
	return "ui2/rebel/" .. id .. png_suffix
end

function Path.getDungeonCase(id)
	return "ui2/dungeon/" .. id
end

-- 获得玩家圆头像
function Path.getHeroRoundIcon(id)
    return Path.getLanguagePath("icon/heroround/" .. id .. png_suffix)
end

-- 获得接桃子资源
function Path.getGamePeachMapImage(id, suffix)
	suffix = suffix or png_suffix
	return "maplist/game_peaches/" .. id .. suffix
end

function Path.getGamePeachImage(id)
	return "ui2/game_peaches/" .. id .. png_suffix
end

function Path.getGamePeachText(id)
	return "ui2/text/game_peaches/" .. id .. png_suffix
end

--称号物品icon，即邮件发送或其它地方显示的物品icon
function Path.getTitleItemIcon(id)
    return Path.getLanguagePath("icon/title/" .. id .. png_suffix)
end

function Path.getHeadFrameIcon(id)
    return Path.getLanguagePath("icon/head_frame/" .. id .. png_suffix)
end

--招募资源
function Path.getDrawCardRes(id, suffix)
	suffix = suffix or png_suffix
	return "ui2/drawCard/" .. id .. suffix
end

function Path.getArtifactMapListRes(dir, src)
	return "maplist/" .. dir .. "/" .. src
end

--资源找回图片
function Path.getResourceBackImage(id)
	return "ui2/resourceFound/" .. id .. png_suffix
end

function Path.getAvatarRes(id)
	return "ui2/avatar/" .. id .. png_suffix
end

-- 军团旗帜相关
-- 矿战旗帜
function Path.getMineFlag(id)
	return "ui2/guild/flag/flagVertical" .. id .. png_suffix
end

function Path.getGuildHorizonFlag(id)
	return "ui2/guild/flag/flagSmal" .. id .. png_suffix
end

function Path.getPetRes(id, module, suffix)
	suffix = suffix or png_suffix
	if module then
        return Path.getLanguagePath("ui2/pet/" .. module .. "/" .. id .. suffix)
	else
        return Path.getLanguagePath("ui2/pet/" .. id .. suffix)
	end
end

--门派试练地图资源
function Path.getGuildCelebrateMapRes(id)
	return "maplist/guild_celebrate/" .. id .. png_suffix
end

--门派试练ui资源
function Path.getGuildCelebrateUIRes(id)
	return "ui2/guildCelebrate/" .. id .. png_suffix
end

--门派晚宴食谱icon资源
function Path.getGuildCelebrateIcon(id)
    return Path.getLanguagePath("icon/guildcelebrate/" .. id .. png_suffix)
end

function Path.getMlineEffectYuegong(id)
	return "mline/effect/yuegong/" .. id
end

function Path.getFairyArrayIcon(id)
	return "ui2/fairy_array/btn/txxz_icon" .. id .. png_suffix
end

function Path.getAvatarActivityRes(id)
	return "ui2/avatarActivity/" .. id .. png_suffix
end

--抓鱼
function Path.getFishRes(id)
	return "ui2/fish/" .. id .. png_suffix
end

function Path.getSlikBagRes(id)
	return "ui2/silkbag/" .. id .. png_suffix
end

function Path.getLevelGiftRes(id)
	return "ui2/levelGift/" .. id .. png_suffix
end

-- 跨服个人竞技
function Path.getSingleRaceImage(id)
	return "ui2/single_race/" .. id .. png_suffix
end

function Path.getSingleRaceButtonImage(id)
	return "ui2/single_race/btn/" .. id .. png_suffix
end

function Path.getGuildAnswerRes(id)
	return "ui2/guildAnswer/" .. id .. png_suffix
end

function Path.getSpintEffectUI(id)
	return "ui_effect/spine/" .. id
end

function Path.getEliteStageRes(id)
	return "ui2/eliteStage/" .. id .. png_suffix
end

--门派战地图资源
function Path.getGuildWarMapRes(id)
	return "maplist/guild_war/" .. id .. png_suffix
end

--门派战ui资源
function Path.getGuildWarUIRes(id)
	return "ui2/guildWar/" .. id .. png_suffix
end

function Path.getHeroAwakenRes(id)
	return "ui2/heroAwaken/" .. id .. png_suffix
end

-- 头像框spine
function Path.getFrameSpine(id)
	return "frame_spine/" .. id
end

-- 器灵maplist
function Path.getArtifactSoulMaplist(id, noSuffix)
	if noSuffix then
		return "maplist/artifact_soul/" .. id
	else
		return "maplist/artifact_soul/" .. id .. png_suffix
	end
end

function Path.getSpellsRes(id)
	return "ui2/spells/" .. id .. png_suffix
end

--白骨精地图资源
function Path.getBone3HitMapRes(id)
	return "maplist/bone3Hit/" .. id .. png_suffix
end

--白骨精资源
function Path.getBone3HitRes(id)
	return "ui2/bone3Hit/" .. id .. png_suffix
end

-- 金玉满堂
function Path.getCakeActivityImage(id)
    return "ui2/cakeActivity/"..id..png_suffix
end

function Path.getCakeActivityText(id)
    return Path.getLanguagePath("ui2/text/cakeActivity/"..id..png_suffix)
end

-- 特效切片字
function Path.getEffectText(id)
    return Path.getLanguagePath("ui2/text/effect/"..id..png_suffix)
end

-- 基金
function Path.getFundRes(id)
	return "ui2/fund/"..id..png_suffix
end

-- 基金
function Path.getFundTextRes(id)
	return Path.getLanguagePath("ui2/text/fund/"..id..png_suffix)
end

--琼霄盛会image资源
function Path.getGrandfestivalRes(id)
	return "ui2/grandfestival/"..id..png_suffix
end

--琼霄盛会text资源
function Path.getGrandfestivalTextRes(id)
	return Path.getLanguagePath("ui2/text/grandfestival/"..id..png_suffix)
end

--琼霄盛会地图资源
function Path.getGrandfestivalMapRes(id)
	return "maplist/grandfestival/"..id..jpg_suffix
end

--破境
function Path.getAscensionRes(id)
	return "ui2/heroTrainAscension/"..id..png_suffix
end

--哪吒活动
function Path.getGachaRes(id)
	return "ui2/gacha/"..id..png_suffix
end

function Path.getGachaMapImage(id,suffix)
	if suffix then
		return "maplist/gacha_hero/" .. id..suffix
	end
	return "maplist/gacha_hero/" .. id
end

function Path.getGachaText(id)
	return Path.getLanguagePath("ui2/text/gacha/" .. id .. png_suffix)
end

-- 皮肤商店
function Path.getSkinSaledBg(id)
	return "maplist/skin_saled/"..id
end

function Path.getSkinTag(id)
	return Path.getLanguagePath("ui2/text/heroSkin/"..id..png_suffix)
end

-- 红将豪礼
function Path.getRedHeroGiftImg(id)
	return "ui2/red_hero_gift/"..id..png_suffix
end

-- 欢庆佳节
function Path.getCelebrationImage(id)
	return "ui2/celebration/"..id..png_suffix
end

-- 嫦娥助手
function Path.getAssistantImage(id)
	return "ui2/assistant/"..id..png_suffix
end

--全服答题背景图
function Path.getNewAnswerBg(id)
	return "ui2/guildServerAnswer/"..id..jpg_suffix
end

--全服答题ui
function Path.getNewAnswerRes(id)
	return "ui2/guildServerAnswer/"..id..png_suffix
end

--全服答题切片字
function Path.getAnswerText(id)
	return "ui2/text/guildAnswer/"..id..png_suffix
end


function Path.getCelebrationBg(id)
	return "maplist/celebration/"..id..jpg_suffix
end

function Path.getCelebrationText(id)
	return Path.getLanguagePath("ui2/text/celebration/"..id..png_suffix)
end

function Path.getHomeInvite(id)
	return "ui2/homeInvite/"..id..png_suffix
end

function Path.getSkinSaledImage(id)
	return "ui2/skin_saled/"..id..png_suffix
end

function Path.getDayWeek2ActivityRes(id)
	return "ui2/dayWeek2Activity/"..id..png_suffix
end

-- 获取兔兔乐园资源
function Path.getOpenBoxRes(id)
	return "ui2/openBox/"..id..png_suffix
end

-- 获取日常门派战地图
function Path.getDailyGuildWarMap()
	return "maplist/daily_guild_war/daily_guild_war_map.jpg"	
end

-- 获取日常门派战资源
function Path.getDailyGuildImage(id)
	return "ui2/daily_guild_war/"..id..png_suffix
end

-- 获取日常门派战切片字
function Path.getDailyGuildTextImage(id)
	return Path.getLanguagePath("ui2/text/daily_guild_war/"..id..png_suffix)
end

function Path.getBattleSpIcon(id)
	return Path.getLanguagePath("ui2/battle/sp_buff/" .. id .. png_suffix)
end

function Path.getBattleRes(id)
    return "ui2/battle/" .. id .. png_suffix
end


-- 获取日常门派战切片字
function Path.getGameShootRes(id)
return "ui2/gameShoot/"..id..png_suffix
end

-- 天降洪福
function Path.getBenefitText(id)
	return Path.getLanguagePath("ui2/text/welfare/benefit/" .. id .. png_suffix)
end

function Path.getBenefitImage(id)
	return "ui2/welfare/benefit/"..id..png_suffix
end

-- 荒神秘宝
function Path.getPetEquipWishRes(id)
	return "ui2/petEquipWish/"..id..png_suffix
end

-- 获取兔兔乐园资源
function Path.getOpenBoxRes(id)
	return "ui2/openBox/"..id..png_suffix
end

-- 公平竞技
function Path.getFairBattleRes(id, isbig)
	if isbig then
		return "ui2/fairBattle/" .. id .. "_b" .. png_suffix
	else
		return "ui2/fairBattle/" .. id .. png_suffix
	end
end

function Path.getFairBattleMainRes(id)
	return "ui2/fairBattle/main/" .. id .. png_suffix
end

function Path.getFightBattleEmbattleRes(id)
	return "ui2/fairBattle/embattle/" .. id .. png_suffix	
end

function Path.getFairBattleTextRes(id)
	return Path.getLanguagePath("ui2/text/fairBattle/" .. id .. png_suffix)
end

-- 获取荒神装备
function Path.getPetEquipRes(id)
	return "ui2/petEquip/"..id..png_suffix
end

-- 荒神秘宝
function Path.getPetEquipWishRes(id)
	return "ui2/petEquipWish/"..id..png_suffix
end


function Path.getHeroTeamSetRes(id)
	return Path.getLanguagePath("ui2/heroTeamSet/" .. id .. png_suffix)
end

function Path.getSilkbagMergeRes(id)
	return "ui2/silkbagMerge/" .. id .. png_suffix
end

function Path.getEinherjarTowerRes(id)
	return Path.getLanguagePath("ui2/einherjarTower/" .. id .. png_suffix)
end

function Path.getTheatreRes(id)
	return Path.getLanguagePath("ui2/theatre/" .. id .. png_suffix)
end

function Path.getExcaliburWarMapRes(id)
	return "maplist/excaliburWar/" .. id .. png_suffix
end

function Path.getExcaliburWarRes(id)
	return "ui2/excaliburWar/" .. id .. png_suffix
end

function Path.getExcaliburWarTextRes(id)
	return Path.getLanguagePath("ui2/text/excaliburWar/" .. id .. png_suffix)
end

function Path.getDollRes(id)
	return "ui2/doll/" .. id .. png_suffix
end

function Path.getSummerRes(id)
	return "ui2/summer/" .. id .. png_suffix
end

function Path.getSummerBuffRes(id)
	-- if small then
	-- 	return "ui2/summer/buff_s/" .. id .. png_suffix
	-- else
		return "ui2/summer/buff/" .. id .. png_suffix
	-- end
end

function Path.getShopAssistantRes(id)
	return "ui2/assistant/" .. id .. png_suffix
end
function Path.getDollBig(id)
	return "icon/dollbig/" .. id .. png_suffix
end

-- 满级养成
function Path.getSpiritImage(id)
	return "ui2/spirit/"..id..png_suffix
end

function Path.getSpiritText(id)
	return Path.getLanguagePath("ui2/text/spirit/" .. id .. png_suffix)
end

function Path.getHotGiftImage(id)
	return "ui2/hot_gift/"..id..png_suffix
end

function Path.getWestLake(id)
	return "ui2/westLake/"..id..png_suffix
end

function Path.getWestLakeChess(id)
	return "ui2/westLakeChess/"..id..png_suffix
end

function Path.getWestLakeChessText(id)
	return Path.getLanguagePath("ui2/text/westLakeChess/"..id..png_suffix)
end

function Path.getGameShip(id)
	return "ui2/gameShip/"..id..png_suffix
end

function Path.getGameShipText(id)
	return Path.getLanguagePath("ui2/text/gameShip/" .. id .. png_suffix)
end

function Path.getAnniversaryPuzzleImage(id)
	return "ui2/anniversaryPuzzle/puzzle/" .. id .. png_suffix
end

function Path.getAnniversaryPuzzleRes(id)
	return "ui2/anniversaryPuzzle/puzzle/" .. id .. png_suffix
end

function Path.getAnniversaryImage(id)
	return "ui2/anniversary/" .. id .. png_suffix
end

function Path.getAnniversaryGalleryImage(id)
	return "ui2/anniversary/gallery/" .. id .. jpg_suffix
end

function Path.getHorseRaceSound(id)
	return "audio/horseRace/"..id..acb_suffix
end

function Path.getHorseRaceImg(id)
	return "ui2/horserace/"..id..png_suffix
end


function Path.getHeroJin(id)
	return "ui2/heroJin/"..id..png_suffix
end

function Path.getHeroJinText(id)
	return Path.getLanguagePath("ui2/text/heroJin/"..id..png_suffix)
end

function Path.getHorseRaceText(id)
	return Path.getLanguagePath("ui2/text/horserace/"..id..png_suffix)
end

-- 新春活动 贴春联
function Path.getSpringFestivalCouplet(id)
	return "ui2/springFestival/couplet/" .. id .. png_suffix
end

--新春活动 人生重开模拟器
function Path.getLifeRemake(id)
	return "ui2/springFestival/lifeRemake/" .. id .. png_suffix
end

function Path.getSprintFestivalMain(id)
	return "ui2/springFestival/main/"..id..png_suffix
end

--新春红包雨
function Path.getSprintFestivalRain(id)
	return "ui2/springFestival/rain/"..id..png_suffix
end

--新春签到
function Path.getSprintFestivalSign(id)
	return "ui2/springFestival/sign/"..id..png_suffix
end

function Path.getAnniversaryPuzzleImage(id)
	return "ui2/anniversaryPuzzle/puzzle/" .. id .. png_suffix
end

function Path.getAnniversary2PuzzleImage(id)
	return "ui2/anniversary2Puzzle/" .. id .. png_suffix
end

function Path.getAnniversaryImage(id)
	return "ui2/anniversary/" .. id .. png_suffix
end

function Path.getAnniversaryGalleryImage(id)
	return "ui2/anniversary/gallery/" .. id .. jpg_suffix
end

--金将活动
function Path.getGoldenActivityRes(id)
	return "ui2/goldenActivity/" .. id .. png_suffix
end

function Path.getGoldenActivityMapImage(id)
	return "maplist/goldenActivity/" .. id
end

function Path.getGoldenActivityText(id)
	return Path.getLanguagePath("ui2/text/goldenActivity/" .. id .. png_suffix)
end

-- mini战令
function Path.getMiniBattlePassRes(id)
	return "ui2/miniBattlePass/"..id..png_suffix
end

function Path.getMiniBattlePassText(id)
	return Path.getLanguagePath("ui2/text/miniBattlePass/"..id..png_suffix)
end

--大富翁
function Path.getMonopolyImage(id)
	return Path.getLanguagePath("ui2/monopoly/" .. id .. png_suffix)
end

--大富翁文字
function Path.getMonopolyTextImage(id)
	return  Path.getLanguagePath("ui2/text/monopoly/" .. id .. png_suffix)
end

--大富翁
function Path.getMonopolyGalleryImage(id)
	return Path.getLanguagePath("ui2/monopoly/gallery/" .. id .. png_suffix)
end

--迷宫探索
function Path.getLabyrinthRes(id)
	return "ui2/labyrinth/" .. id .. png_suffix
end

--迷宫探索图片字
function Path.getLabyrinthText(id)
	return Path.getLanguagePath("ui2/text/labyrinth/" .. id .. png_suffix)
end

function Path.getTourStoryImg(id)
	return "ui2/tour/story/"..id..png_suffix
end

function Path.getTourStoryText(id)
	return Path.getLanguagePath("ui2/text/tour/"..id..png_suffix)
end

function Path.getTourGiftImg(id)
	return "ui2/tour/gift/"..id..png_suffix
end

function Path.getTourSignImg(id)
	return "ui2/tour/fragranceApril/"..id..png_suffix
end

function Path.getTourSignTxtBg(id)
	return "ui2/tour/fragranceApril/"..id..png_suffix
end 

function Path.getTourSound(id)
	return "audio/tour/"..id..acb_suffix
end

function Path.getFantasyImg(id)
	return "ui2/fantasyServer/"..id..png_suffix
end

function Path.getFantasyText(id)
	return Path.getLanguagePath("ui2/text/fantasyServer/"..id..png_suffix)
end

function Path.getLanguageAudioSrc(cnPath)
	return Path.getLanguagePath(cnPath)
end

function Path.getTourSignImg(id)
	return "ui2/tour/fragranceApril/"..id..png_suffix
end

function Path.getTourSignTxtBg(id)
	return "ui2/tour/fragranceApril/"..id..png_suffix
end 

function Path.getSimingImg(id)
	return Path.getLanguagePath("ui2/spellSiming/" .. id .. png_suffix)
end


function Path.getSimingText(id)
	return Path.getLanguagePath("ui2/text/spellSiming/" .. id .. png_suffix)
end

function Path.getGVGRes(id, ext)
	return "ui2/gvg/" .. id .. (ext or png_suffix)
end

function Path.getGVGText(id)
	return Path.getLanguagePath("ui2/text/gvg/" .. id .. png_suffix)
end

-- 五一活动
function Path.getMayDayImage(id)
	return "ui2/mayDay/"..id..png_suffix
end

function Path.getMayDayText(id)
	return Path.getLanguagePath("ui2/text/mayDay/"..id..png_suffix)
end

function Path.getMayDayPlantImage(id)
	return "ui2/mayDay/plant/"..id..png_suffix
end

-- 端午活动
function Path.getDuanwuImage(id)
	return "ui2/duanwu/"..id..png_suffix
end

function Path.getDuanwuText(id)
	return Path.getLanguagePath("ui2/text/duanwu/"..id..png_suffix)
end

function Path.getEquipImprint(id)
	return "ui2/equipment/equipEngrave/" .. id .. png_suffix
end
-- 神魂幻境
function Path.getSoulTowerImage(id)
	return "ui2/soulTower/" .. id .. png_suffix
end

--神魂
function Path.getHeroSoul(id)
	return "ui2/heroSoul/" .. id .. png_suffix
end

-- 推箱子
function Path.getPushBoxRes(id)
	return "ui2/pushBox/" .. id .. png_suffix
end

-- 累充活动
function Path.getTotalRechargeImage(id)
	return "ui2/totalRecharge/" .. id .. png_suffix
end

-- 全服预告福利
function Path.getUpComingImage(id)
	return "ui2/upcoming/"..id..png_suffix
end

function Path.getUpComingText(id)
	return Path.getLanguagePath("ui2/text/upcoming/" .. id .. png_suffix)
end

function Path.getUpComingBackground(id)
	return "maplist/upcoming/"..id..jpg_suffix
end

-- 奖池转盘
function Path.getJackpotImage(id)
	return "ui2/jackpot/"..id..png_suffix
end

-- 国服竞技场
function Path.getPVPAllImage(id)
	return "ui2/pvpAll/" .. id .. png_suffix
end

function Path.getPVPAllTextImage(id)
	return  Path.getLanguagePath("ui2/text/pvpAll/" .. id .. png_suffix)
end

-- 战令活动
function Path.getWarOrderRes(id,folder)
	if folder then
		return "ui2/warOrder/"..folder.."/"..id..png_suffix
	end
	return "ui2/warOrder/"..id..png_suffix
end

function Path.getWarOrderText(id,folder)
	if folder then
		return Path.getLanguagePath("ui2/text/warOrder/"..folder.."/"..id..png_suffix)
	end
	return Path.getLanguagePath("ui2/text/warOrder/"..id..png_suffix)
end

-- 首充
function Path.getFirstImage(id)
	return "ui2/fristpay/"..id..png_suffix
end

function Path.getFirstText(id)
	return Path.getLanguagePath("ui2/text/firstpay/"..id..png_suffix)
end

-- 接力礼包
function Path.getRelayGiftImage(id)
	return "ui2/relayGift/"..id..png_suffix
end

--跨服boss
function Path.getCrossBossImag(id)
	return "ui2/crossBoss/" .. id .. png_suffix
end

function Path.getCrossBossBtn(id)
	return "ui2/countryboss/btn/" .. id .. png_suffix
end

function Path.getCrossBossIcon(id)
	if not id then
        return Path.getLanguagePath("icon/main2/btn_main_enter_crossboss1" .. png_suffix)
	end

    return Path.getLanguagePath("icon/main2/btn_main_enter_crossboss" .. id .. png_suffix)
end

-- 等级战令
function Path.getLevelOrderImage(id)
	return "ui2/levelOrder/"..id..png_suffix
end

-- 七夕活动
function Path.getQixiImage(id)
	return "ui2/qixi/"..id..png_suffix
end

function Path.getQixiText(id)
	return Path.getLanguagePath("ui2/text/qixi/"..id..png_suffix)
end

-- 灵虚boss
function Path.getDungeonBoss(id)
    return "ui2/dungeonBoss/"..id..png_suffix
end
-- GM boss
function Path.getGmBoss(id)
	return "ui2/gmBoss/"..id..png_suffix
end

-- 中秋活动
function Path.getMidAutumnImage(id)
	return "ui2/midAutumn/"..id..png_suffix
end

function Path.getMidAutumnTextImage(id)
	return Path.getLanguagePath("ui2/text/midAutumn/"..id..png_suffix)
end

function Path.getBallPath(id)
	return "ui2/ball/" .. id .. png_suffix
end

function Path.getMountMapListImage(id,suffix)
	if suffix then
		return "maplist/mount/"..id..suffix
	end
	return "maplist/mount/"..id..jpg_suffix
end

function Path.getMountEquipmentImage(id)
	return "ui2/mount/equipment/"..id..png_suffix
end

--国庆活动
function Path.getNationalDayImage(id)
	return "ui2/nationalDay/"..id..png_suffix
end

function Path.getNationalDayTextImage(id)
	return Path.getLanguagePath("ui2/text/nationalDay/"..id..png_suffix)
end

function Path.getNationalDayMap(id, suffix)
	if suffix then
		return "maplist/nationalDay/" .. id .. suffix
	else
		return "maplist/nationalDay/" .. id .. jpg_suffix
	end
end

function Path.getBallPath(id)
	return "ui2/ball/" .. id .. png_suffix
end


-- 坐骑相关
function Path.getMountImage(id)
	return "ui2/mount/"..id..png_suffix
end

function Path.getMountTextImage(id)
	return Path.getLanguagePath("ui2/text/mount/"..id..png_suffix)
end

function Path.getMountGameImage(id, suffix)
	return "ui2/mountGame/" .. id .. (suffix or png_suffix)
end

function Path.getMountGameText(id)
	return Path.getLanguagePath("ui2/text/mountGame/" .. id .. png_suffix)
end

function Path.getMountGameMap(id)
    return "maplist/mountGame/" .. id .. jpg_suffix
end

function Path.getConsumeRewardPath(id)
	return "ui2/consumeReward/" .. id .. png_suffix
end

function Path.getMountActive(id)
	return "ui2/mountActive/" .. id .. png_suffix
end
-- 七曜之约
function Path.getDay7SignText(id)
	return Path.getLanguagePath("ui2/text/day7Sign/"..id..png_suffix)
end


-- 攻城略地
function Path.getCrossMineCraftImg(id)
	return "ui2/cross_minecraft/" .. id .. png_suffix
end

function Path.getMountActiveText(id)
	return Path.getLanguagePath("ui2/text/mountActive/" .. id .. png_suffix)
end

function Path.getAnniversary2Image(id, suffix)
	return "ui2/anniversary2/" .. id .. (suffix or png_suffix)
end

function Path.getAnniversary2Games(id)
	return "ui2/anniversary2/games/" .. id .. png_suffix
end

function Path.getAnniversary2Icon(id)
	return "ui2/anniversary2/icon/" .. id .. png_suffix
end

function Path.getAnniversary2Text(id)
	return Path.getLanguagePath("ui2/text/anniversary2/" .. id .. png_suffix)
end

function Path.getCrossMineCraftTextImage(id)
	return Path.getLanguagePath("ui2/text/cross_minecraft/" .. id .. png_suffix)
end

function Path.getCrossMineCraftPlist(id)
	return "ui2/cross_minecraft/" .. id .. plist_suffix
end

function Path.getCrossMineCraftMap(id)
	return "maplist/cross_minecraft/" .. id .. jpg_suffix
end

-- 全服送橙将
function Path.getSendOrangeHeroImage(id)
	return "ui2/main/orangeHero/"..id..png_suffix
end

--超凡首充
function Path.getSpecialFirstPayImage(id)
	return "ui2/specialFirstPay/" .. id .. png_suffix
end

function Path.getSpecialFirstPayIcon(id)
	return "ui2/specialFirstPay/icon/" .. id .. png_suffix
end

function Path.getSpecialFirstPayTxt(id)
	return Path.getLanguagePath("ui2/text/specialFirstPay/"..id..png_suffix)
end

--金蝉送礼
function Path.getSprintFestivalGift(id)
	return "ui2/springFestival/yearGift/"..id..png_suffix
end

function Path.getSprintFestivalMain3(id)
	return "ui2/springFestival/mian3/"..id..png_suffix
end


-- 越南0元购
function Path.getZeroPayImage(id)
	return "ui2/zeroPay/"..id..png_suffix
end

-- 获取兔兔乐园资源
function Path.getMountParadiseRes(id)
	return "ui2/mountParadise/"..id..png_suffix
end


function Path.getOpenAct(id)
    return "ui2/openAct/" .. id .. png_suffix
end

function Path.getOpenRank(id)
    return "ui2/openRank/" .. id .. png_suffix
end

function Path.getOpenRankText(id)
    return Path.getLanguagePath("ui2/text/openRank/" .. id .. png_suffix)
end

function Path.getReturnImage(id)
	return "ui2/return/" .. id .. png_suffix
end

function Path.getReturnBgImage(id)
	return "ui2/return/" .. id .. jpg_suffix
end

function Path.getCrossGVGRes(id)
	return "ui2/crossGVG/" .. id .. png_suffix
end

function Path.getCrossGVGText(id)
	return Path.getLanguagePath("ui2/text/crossGVG/" .. id .. png_suffix)
end

function Path.getWizardRed(id)
	return Path.getLanguagePath("ui2/wizard/" .. id .. png_suffix)
end
function Path.getLingwen(id)
    return Path.getLanguagePath("ui2/lingwen/" .. id .. png_suffix)
end

function Path.getLingwenText(id)
    return Path.getLanguagePath("ui2/text/lingwen/" .. id .. png_suffix)
end

function Path.getWuxingImage(id)
	return "ui2/wuxing/" .. id .. png_suffix
end

function Path.getWuxingText(id)
	return Path.getLanguagePath("ui2/text/wuxing/" .. id .. png_suffix)
end

function Path.getTotemGMImage(id)
	return "ui2/totemGM/"..id..png_suffix
end

function Path.getTotemGMText(id)
	return Path.getLanguagePath("ui2/text/totemGM/" .. id .. png_suffix)
end
function Path.getTotemActImage(id)
	return "ui2/totemGM/"..id..png_suffix
end

function Path.getTotemActText(id)
	return Path.getLanguagePath("ui2/text/totemGM/" .. id .. png_suffix)
end

function Path.getWizardTrialText(id)
	return Path.getLanguagePath("ui2/text/wizardTrial/" .. id .. png_suffix)
end

function Path.getOptionalGiftImg(id)
	return "ui2/optionalGift/".. id.. png_suffix
end

function Path.getOptionalGiftText(id)
	return Path.getLanguagePath("ui2/text/optionalGift/" .. id .. png_suffix)
end

function Path.getWizardTrialImg(id)
	return "ui2/wizardTrial/".. id.. png_suffix
end

function Path.getDailyGift(id)
    return Path.getLanguagePath("ui2/dailyGift/" .. id .. png_suffix)
end

function Path.getDailyGiftText(id)
    return Path.getLanguagePath("ui2/text/dailyGift/" .. id .. png_suffix)
end

function Path.getMythicEquipDrawImg(id, suffix)
    suffix = suffix or png_suffix
    return "ui2/mythicDraw/" .. id .. suffix
end

function Path.getMythicEquipDrawText(id)
    return Path.getLanguagePath("ui2/text/mythicDraw/" .. id .. png_suffix)
end

-- 神兵养成
function Path.getImmortalArtifactImage(id)
	return "ui2/immortalArtifact/"..id..png_suffix
end

function Path.getImmortalArtifactText(id)
	return Path.getLanguagePath("ui2/text/immortalArtifact/" .. id .. png_suffix)
end

-- icon相关
function Path.getImmortalArtifactIconImage(id)
    return Path.getLanguagePath("icon/immortal_artifact/" .. id .. png_suffix)
end

function Path.getImmortalArtifactBigIcon(id)
    return Path.getLanguagePath("icon/immortal_artifact_big/" .. id .. png_suffix)
end


-- 神兵遗迹
function Path.getImmortalRuinImage(id)
	return "ui2/immortalRuinsMain/"..id..png_suffix
end

function Path.getImmortalRuinText(id)
	return Path.getLanguagePath("ui2/text/immortalRuinsMain/" .. id .. png_suffix)
end

function Path.getImmortalRuinMap(id)
    return "maplist/immortalRuin/" .. id .. png_suffix
end
function Path.getImmortalRuinEventImage(id)
	return "ui2/immortalRuinsMain/events/"..id..png_suffix
end

-- 万圣节
function Path.getHalloweenImage(id)
	return "ui2/halloween/"..id..png_suffix
end

-- 战魂
function Path.getSoulCardRes(id)
	return "ui2/keepSake/soulCard/" .. id .. png_suffix
end

function Path.getSoulCardText(id)
	return Path.getLanguagePath("ui2/text/soulCard/" .. id .. png_suffix)
end

function Path.getSoulCardIcon(id)
    return Path.getLanguagePath("icon/soulCard/" .. id .. png_suffix)
end

function Path.getSoulCardBigIcon(id)
    return Path.getLanguagePath("icon/soulCard_big/" .. id .. png_suffix)
end

-- 灵骑基金
function Path.getMountFundImage(id)
	return "ui2/mountFund/"..id..png_suffix
end

function Path.getHalloweenTxtName(id)
    return Path.getLanguagePath("ui2/text/halloween/"..id..png_suffix)
end

function Path.getMountUnionImage(id)
	return "ui2/mount/union/"..id..png_suffix
end



-- 塔防
function Path.getTowerDefenceImage(id,module, suffix)
    suffix = suffix or png_suffix
	if module then
		return "ui2/td/"..module.."/"..id..suffix
	end
	return "ui2/td/"..id..suffix
end

function Path.getTowerDefenceText(id)
	return Path.getLanguagePath("ui2/text/td/" .. id .. png_suffix)
end

function Path.getTowerDefenceMaplist(id,suffix)
	suffix = suffix or png_suffix
	return "maplist/td/"..id..suffix
end

-- 塔防
function Path.getTDMap(id)
    return "ui2/td/map/"..id .. ".tmx"
end

function Path.getTDStage(id)
    return "ui2/td/stageConfig/stage/"..id .. ".json"
end

-- 战魂玩法
function Path.getSoulcardVoyageImage(id)
	return "ui2/soulcardVoyage/"..id..png_suffix
end
function Path.getAchievementSignImage(id)
	return "ui2/achievementSign/"..id..png_suffix
end

function Path.getAchievementSignTextImage(id)
    return Path.getLanguagePath("ui2/text/achievementSign/" .. id .. png_suffix)
end


function Path.getGoldenActivityLihuiImage(id)
	return "maplist/goldenActivity/hero/lihui_" .. id .. png_suffix
end

function Path.getAnniversary3Image(id, suffix)
	return "ui2/anniversary3/" .. id .. (suffix or png_suffix)
end


function Path.getAnniversary3PuzzleImage(id)
	return "ui2/anniversary3Puzzle/" .. id .. png_suffix
end

-- 踏雪寻梅
function Path.getSnowImage(id)
	return "ui2/snow/"..id..png_suffix
end

function Path.getSnowText(id)
	return Path.getLanguagePath("ui2/text/snow/" .. id .. png_suffix)
end

function Path.getCommonRuleText(id)
	return Path.getLanguagePath("ui2/text/common/rule/" .. id .. png_suffix)
end

function Path.getHeroUpGold(id)
	return "ui2/heroUpGold/"..id..png_suffix
end

function Path.getHeroUpGoldText(id)
	return Path.getLanguagePath("ui2/text/heroUpGold/" .. id .. png_suffix)
end

-- 钓鱼玩法
function Path.getFishingImage(id, suffix)
	return "ui2/fishing/" .. id .. (suffix or png_suffix)
end

--酒馆
function Path.getLiarBarImage(id)
	return "ui2/liarBar/" .. id .. png_suffix
end

function Path.getLiarBarText(id)
	return Path.getLanguagePath("ui2/text/liarBar/" .. id .. png_suffix)
end

function Path.getYuanxiaoImage(id)
	return "ui2/yuanXiao/" .. id .. png_suffix
end

function Path.getYunxiaoText(id)
	return Path.getLanguagePath("ui2/text/yuanXiao/" .. id .. png_suffix)
end

function Path.getPetGlyphImage(id)
	return "ui2/petGlyph/" .. id .. png_suffix
end

function Path.getEquipmentText(id)
	return Path.getLanguagePath("ui2/text/equipment/" .. id .. png_suffix)
end

function Path.getAimGuideImage(id)
	return "ui2/aimGuide/" .. id .. png_suffix
end

function Path.getTotemImage(id)
	return "ui2/totem/" .. id .. png_suffix
end

function Path.getTotemText(id)
	return Path.getLanguagePath("ui2/text/totem/" .. id .. png_suffix)
end

function Path.getTotemIcon(id)
	return "icon/totem/" .. id .. png_suffix
end

function Path.getHeroVice(id)
	return Path.getLanguagePath("ui2/heroVice/" .. id .. png_suffix)
end

function Path.getHeroViceText(id)
	return Path.getLanguagePath("ui2/text/heroVice/" .. id .. png_suffix)
end

function Path.getSummer2Image(id)
	return "ui2/summer2/" .. id .. png_suffix
end

function Path.getSummer2ImageText(id)
	return Path.getLanguagePath("ui2/text/summer2/" .. id .. png_suffix)
end

function Path.getLaunchBonusImage(id)
	return "ui2/launchBonus/" .. id .. png_suffix
end

function Path.getLaunchBonusImageText(id)
	return Path.getLanguagePath("ui2/text/launchBonus/" .. id .. png_suffix)
end

function Path.getPeakPvpImageText(id)
	return Path.getLanguagePath("ui2/text/peakPvp/" .. id .. png_suffix)
end

function Path.getNewBieImage(id)
	return "ui2/newBie/" .. id .. png_suffix
end

function Path.getNewBieImageText(id)
	return Path.getLanguagePath("ui2/text/newBie/" .. id .. png_suffix)
end


function Path.getSuperPowerImg(id)
	return "ui2/superPower/" .. id .. png_suffix
end

function Path.getSuperPowerImageText(id)
	return Path.getLanguagePath("ui2/text/superPower/" .. id .. png_suffix)
end

function Path.getChaseImage(id)
	return Path.getLanguagePath("ui2/chase/" .. id .. png_suffix)
end

function Path.getChaseImageText(id)
	return Path.getLanguagePath("ui2/text/chase/" .. id .. png_suffix)
end

function Path.getSuperpowerLibraryImg(id, suffix)
	suffix = suffix or png_suffix
	return Path.getLanguagePath("ui2/superpowerLibrary/" .. id .. suffix)
end

function Path.getPeakPvpImage(id)
	return "ui2/peakPvp/" .. id .. png_suffix
end


function Path.getActSprintImage(id)
	return Path.getLanguagePath("ui2/actSprint/" .. id .. png_suffix)
end

function Path.getActSprintImageText(id)
	return Path.getLanguagePath("ui2/text/actSprint/" .. id .. png_suffix)
end
function Path.getLibraryPackageImage(id)
	return "ui2/library/" .. id .. png_suffix
end

function Path.getLibraryPackageIconImage(id)
	return "icon/library_big/" .. id .. png_suffix
end

function Path.getLibraryPackageImageText(id)
	return Path.getLanguagePath("ui2/text/library/" .. id .. png_suffix)
end

function Path.getTicketImage(id)
	return Path.getLanguagePath("ui2/ticket/" .. id .. png_suffix)
end

function Path.getTicketImageText(id)
	return Path.getLanguagePath("ui2/text/ticket/" .. id .. png_suffix)
end

-- 称号spine
function Path.getTitleSpine(id)
	return "title_spine/" .. id
end

function Path.getReturnWelfareImage(id)
	return "ui2/returnWelfare/" .. id .. png_suffix
end


function Path.getGoldRebateImage(id)
	return Path.getLanguagePath("ui2/goldRebate/" .. id .. png_suffix)
end

function Path.getGoldRebateImageText(id)
	return Path.getLanguagePath("ui2/text/goldRebate/" .. id .. png_suffix)
end
return Path
