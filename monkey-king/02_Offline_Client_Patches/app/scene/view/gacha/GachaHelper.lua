--
--- author: Nil
--- date: 2022-03-22
--- des: 哪吒活动帮助类
--

local Config     = require("app.config.gacha_hero_config")
local RankConfig = require("app.config.gacha_hero_happy_rank")
local DrawConfig = require("app.config.gacha_hero_happy_draw")
local RoomConfig = require("app.config.gacha_hero_boss_room")
local BossConfig = require("app.config.gacha_hero_boss_xy")
local HeroStory  = require("app.config.gacha_hero_story")
local StoryNode  = require("app.config.story_node_new_hero")
local RockChange = require("app.config.gacha_hero_rock_change")
local GachaBonus = require("app.config.gacha_bonus")
local GuildBonus = require("app.config.gacha_bonus_guild")

local UserDataHelper = require("app.utils.UserDataHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local LangUtils = require("app.utils.LangUtils")

local GachaHelper = {}

function GachaHelper.getConfig(heroId)
	local cfg
	if heroId and heroId > 0 then
		for i = 1, Config.length() do
			local config = Config.indexOf(i)
			if config.hero == heroId then
				cfg = config
				break
			end
		end
	end
	if cfg then return cfg end
	local subType = G_UserData:getGacha():getSubType()
	assert(Config.get(subType), "gacha_hero_config表无此id = " .. tostring(subType))
	return Config.get(subType)
end

function GachaHelper.getHeros()
	local HeroConfig = require("app.config.hero")
	local FragmentConfig = require("app.config.fragment")
	local subType = G_UserData:getGacha():getSubType()
	local heroId = G_UserData:getGacha():getDrawHeroId()
	local heros = {}
	for i = 1, Config.length() do
		local new = false
		local config = Config.indexOf(i)
		if config.type == subType and heroId == 0 then
			--当前神将，且未设置过抽卡神将，则显示新
			new = true
		end

		local fStr = nil
		local fragment_id = HeroConfig.get(config.hero).fragment_id
		-- local unit = G_UserData:getHero():getUnitDataWithBaseId(config.hero)
		local fragmentNum = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_FRAGMENT, fragment_id)
		local maxNum = FragmentConfig.get(fragment_id).fragment_num
		-- if not unit then
			fStr = fragmentNum .. "/" .. maxNum
		-- end

		local hero = {
			value = config.hero, type = TypeConvertHelper.TYPE_HERO, size = 1,
			isNew = new, fragStr = fStr
		}
		if config.type == subType then
			table.insert(heros, 1, hero)
		else
			table.insert(heros, hero)
		end
	end

	return heros
end

function GachaHelper.getSubTypeWithHeroId(heroId)
	if heroId and heroId > 0 then
		for i = 1, Config.length() do
			local config = Config.indexOf(i)
			if config.hero == heroId then
				return config.type
			end
		end
	end
	return 1001
end

GachaHelper._parameter = {}
local parameter = require("app.config.gacha_hero_parmeter")
for i = 1, parameter.length() do
	local config = parameter.indexOf(i)
	GachaHelper._parameter[config.key] = config.content
end
function GachaHelper.getParameter(key)
	assert(GachaHelper._parameter[key], "gacha_hero_parmeter表无此key = " .. tostring(key))
	return tonumber(GachaHelper._parameter[key]) or GachaHelper._parameter[key]
end

function GachaHelper.getRankAwardData(rankType)
	local hero = GachaHelper.getConfig().hero
	local t = {}
	for i = 1, RankConfig.length() do
		local config = RankConfig.indexOf(i)
		if config.hero == hero and config.rank_type == rankType then
			table.insert(t, config)
		end
	end
	table.sort(t, function (a, b)
		return a.order < b.order
	end)
	return t
end

--- 如果在排名时间内，则返回true和本轮剩余时间，否则返回false和开始时间
function GachaHelper.isInRankTime()
	local rs = G_UserData:getGacha():getRankState()
	if rs.state == 1 then
		return true, 7200 + rs.startTime - G_ServerTime:getTime()
	else
		return false, rs.startTime
	end
end

--限时淬炼是否开启
function GachaHelper.isConvertOpen()
	local FunctionCheck = require("app.utils.logic.FunctionCheck")
	local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_GACHA_HERO)
	if not isOpen then
		return false
	end
	local curTime = G_ServerTime:getTime()
	local startTime, endTime = G_UserData:getGacha():isCampExchangeTime()
	return curTime >= startTime and curTime < endTime
end

--获取淬炼结束时间
function GachaHelper.getConvertEndTime()
	local startTime, endTime = G_UserData:getGacha():isCampExchangeTime()
	return endTime
end

--获取限时淬炼的活动时间字符串
function GachaHelper.getConvertTimeStr()
	local startTime, endTime = G_UserData:getGacha():isCampExchangeTime()
	return G_ServerTime:getDateAndSec(startTime) .. "~" .. G_ServerTime:getDateAndSec(endTime)
end

--活动是否开启
function GachaHelper.isActivityOpen()
	-- local CakeActivityConst = require("app.const.CakeActivityConst")
    -- local acts = G_UserData:getCakeActivity():getCustom_acts()[CakeActivityConst.ACTIVITY_TYPE_3]
    local DrawActivityConst = require("app.const.DrawActivityConst")
	local info = G_UserData:getDrawActivity():getDrawActivityInfo(DrawActivityConst.DRAW_ACTIVE_TYPE_GACHA)
    -- dump(acts, "acts==>", 100)
    -- if not acts or not acts[1] then
    --     return false
    -- end
	if not info then
		return false
	end

    local curTime = G_ServerTime:getTime()
    if curTime < info.open_time then
        --活动未开始
        return false
    end

	local FunctionCheck = require("app.utils.logic.FunctionCheck")
	local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_GACHA_HERO)
	if not isOpen then
		return false
	end

	return true
end

--活动是否开启，此接口不判断等级
function GachaHelper.isActivityOpen2()
	local DrawActivityConst = require("app.const.DrawActivityConst")
    -- local acts = G_UserData:getCakeActivity():getCustom_acts()[CakeActivityConst.ACTIVITY_TYPE_3]
	local info = G_UserData:getDrawActivity():getDrawActivityInfo(DrawActivityConst.DRAW_ACTIVE_TYPE_GACHA)
    -- dump(acts, "acts==>", 100)
    -- if not acts or not acts[1] then
    --     return false
    -- end
	if not info then
		return false
	end

    local curTime = G_ServerTime:getTime()
    if curTime < info.open_time then
        --活动未开始
        return false
    end

	return true
end

function GachaHelper.isGacha(funcId)
	return funcId == FunctionConst.FUNC_GACHA_HERO or funcId == FunctionConst.FUNC_GACHA_HERO_SHOP or
	funcId == FunctionConst.FUNC_GACHA_HERO_BOSS or funcId == FunctionConst.FUNC_GACHA_HERO_STORY or 
	funcId == FunctionConst.FUNC_GACHA_HERO_GACHA
end

--哪吒活动是否结束
function GachaHelper.isOver()
	local DrawActivityConst = require("app.const.DrawActivityConst")
    -- local acts = G_UserData:getCakeActivity():getCustom_acts()[CakeActivityConst.ACTIVITY_TYPE_3]
	local info = G_UserData:getDrawActivity():getDrawActivityInfo(DrawActivityConst.DRAW_ACTIVE_TYPE_GACHA)
    -- dump(acts, "acts==>", 100)
    -- if not acts or not acts[1] then
    --     return true
    -- end
	if not info then
		return false
	end

    local curTime = G_ServerTime:getTime()
    if curTime >= info.end_time then
        --活动已结束
        return true
    end

	return false
end

--获取锦鲤日历
function GachaHelper.getRewardCalendar()
	local t = {}
	for i = 1, DrawConfig.length() do
		local config = DrawConfig.indexOf(i)
		if not t[config.drop_id] then
			t[config.drop_id] = {}
		end
		table.insert(t[config.drop_id], config)
	end
	return t
end

--获取当前锦鲤大奖配置，如果当前的结束了，则会返回下一个即将开始的
function GachaHelper.getCurBigReward()
	local rs = G_UserData:getGacha():getRankState()
	for i = 1, DrawConfig.length() do
		local config = DrawConfig.indexOf(i)
		if config.day == rs.segDay and config.time == rs.segHour then
			if rs.state == 1 then
				local lastTime = 7200 + rs.startTime
				return true, lastTime, config
			else
				local cfg = DrawConfig.indexOf(i + 1)
				local lastTime = rs.nextStartTime
				if not cfg then
					--没有下一个，说明活动结束了
					lastTime = -1
					cfg = DrawConfig.indexOf(DrawConfig.length())
				end
				return false, lastTime, cfg
			end
		end
	end
	return false, 0, DrawConfig.indexOf(DrawConfig.length())
end

--获取重生试炼房间列表配置
function GachaHelper.getRoomList()
	local heroId = G_UserData:getGacha():getHeroId()
	local t = {}
	for i = 1, RoomConfig.length() do
		local config = RoomConfig.indexOf(i)
		if config.hero_id == heroId then
			table.insert(t, config)
		end
	end
	if #t == 0 then
		local fallbackHero = GachaHelper.getConfig().hero
		for i = 1, RoomConfig.length() do
			local config = RoomConfig.indexOf(i)
			if config.hero_id == fallbackHero then
				table.insert(t, config)
			end
		end
	end
	return t
end

--获取指定房间配置
function GachaHelper.getRoomConfig(roomId)
	return RoomConfig.get(roomId)
end

--初始化坐标
function GachaHelper.initBossXy()
	GachaHelper._fixedConfig = {}
	GachaHelper._otherConfig = {}
	for i = 1, BossConfig.length() do
		local config = BossConfig.indexOf(i)
		if config.type == 0 then
			GachaHelper._bossConfig = {pos = cc.p(config.x, config.y), scale = config.size * 0.01}
		elseif config.type == 1 then
			GachaHelper._myConfig = {pos = cc.p(config.x, config.y), scale = config.size * 0.01}
		elseif config.type == 2 then
			table.insert(GachaHelper._fixedConfig, {type = 2, index = #GachaHelper._fixedConfig + 1, pos = cc.p(config.x, config.y), scale = config.size * 0.01, isUsed = false})
		else
			table.insert(GachaHelper._otherConfig, {type = 3, index = #GachaHelper._otherConfig + 1, pos = cc.p(config.x, config.y), scale = config.size * 0.01, isUsed = false})
		end
	end
end
GachaHelper.initBossXy()

--获取重生试炼的玩家站位坐标
--type 0：boss位置，1：我的位置，2：玩家的固定站位，3：其它位置
--如果是固定站位和其他位置，会返回一个没有被占用位置，如果都被占用了，则返回nil
function GachaHelper.getTrialPos(type, random)
	if type == 0 then
		return GachaHelper._bossConfig
	elseif type == 1 then
		return GachaHelper._myConfig
	elseif type == 2 then
		for _, v in ipairs(GachaHelper._fixedConfig) do
			if not v.isUsed then
				return v
			end
		end
	else
		if random then
			return GachaHelper._otherConfig[math.random(1, #GachaHelper._otherConfig)]
		else
			for _, v in ipairs(GachaHelper._otherConfig) do
				if not v.isUsed then
					return v
				end
			end
		end
	end
end

--设置固定位置和其他位置是否被占用
--type 2：固定位置，3：其他位置
function GachaHelper.setTrialPosUsed(type, index, isUsed)
	if type == 2 then
		GachaHelper._fixedConfig[index].isUsed = isUsed
	elseif type == 3 then
		GachaHelper._otherConfig[index].isUsed = isUsed
	end
end

--获取剧情配置
function GachaHelper.getStoryConfig()
	local t = {}
	local hero = GachaHelper.getConfig().hero
	for i = 1, HeroStory.length() do
		local config = HeroStory.indexOf(i)
		if hero == config.id then
			t[tonumber(config.order)] = config
		end
	end
	-- table.sort(t, function (a, b)
	-- 	return a.order < b.order
	-- end)
	return t
end

function GachaHelper.getStoryConfigWithStoryId(id)
	for i = 1, HeroStory.length() do
		local config = HeroStory.indexOf(i)
		if config and id == config.story then
			return config
		end
	end
end

function GachaHelper.getStoryNode(storyId)
	local t = {}
	for i = 1, StoryNode.length() do
		local config = StoryNode.indexOf(i)
		if config.hero_chapter == storyId then
			t[config.node] = config
		end
	end
	table.sort(t, function (a, b)
		return a.node < b.node
	end)
	return t
end

--- 根据红色和橙色阵营石id获取配置数据
---@param reRockId number 红色阵营石id
---@param orangeRockId number 橙色阵营石id
function GachaHelper.getCampRockChangeConfig(redRockId, orangeRockId)
	for i = 1, RockChange.length() do
		local config = RockChange.indexOf(i)
		if config.reward_value_1 == redRockId and config.value_1 == orangeRockId then
			return config
		end
	end
end

--招募是否有红点，有免费抽卡或者招募券足够，且未到上限
function GachaHelper.haveDrawRedPoint()
	local COST1 = 1
	local COST5 = 5
	local COST_ITEM = GachaHelper.getParameter("gacha_item")--抽奖道具
	local itemCount = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, COST_ITEM)
	local FREE_TIMES = GachaHelper.getParameter("gacha_free_times")--免费抽卡最大次数
	local FREE_CD = GachaHelper.getParameter("gacha_free_cd")--免费抽卡冷却时间
	local DAILY_MAX = GachaHelper.getParameter("gacha_daily_max")--抽卡上限

	local mydata = G_UserData:getGacha():getMyData()
	local cd = mydata.last_free_time + FREE_CD - G_ServerTime:getTime()
    local haveFree = mydata.free_count < FREE_TIMES and (mydata.last_free_time == 0 or cd <= 0)

	if mydata.day_count < DAILY_MAX and (haveFree or itemCount >= COST5 or itemCount >= COST1) then
		return true
	end

	local GachaConst = require("app.const.GachaConst")
    local bonus, _ = GachaHelper.getGachaBonus()
	for i = 1, 5 do
        local data = bonus[i]
		local state = G_UserData:getGacha():getAccuAwardState(data.id)
		if state == GachaConst.ACCU_AWARD_STATE_REACHED then
			return true
		end
	end

	if G_UserData:getRedPoint():isGachaGiftAwardPoint() then
		return true
	end

	local has = G_UserData:getGacha():isGuildBonusAwardRedPoint()
	if has then
		return true
	end

	return false
end

--重生试炼是否有红点
function GachaHelper.haveBossRedPoint()
	local boss_reward_times = GachaHelper.getParameter("gacha_boss_reward_times")--每日可挑战的最大奖励次数
	local mydata = G_UserData:getGacha():getMyData()
	if not mydata then
		return false
	end

	if not mydata.reward_time then
		return false
	end
    return boss_reward_times - mydata.reward_time > 0
end

--剧情是否有红点，有开放未通关的剧情
function GachaHelper.haveStoryRedPoint()
	-- local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
	local startTime = G_UserData:getGacha():getStartTime()
	local storyConfig = GachaHelper.getStoryConfig()
	local reward_storys = G_UserData:getGacha():getMyData().reward_storys
    local rewardMap = {}
    for _, storyId in ipairs(reward_storys) do
        rewardMap[storyId] = true
    end
	for i = 1, #storyConfig do
		-- local isPass = rewardMap[storyConfig[i].story]--ChapterDataHelper.isChapterFinish(storyConfig[i].story)
		local isPass = rewardMap[tonumber(storyConfig[i].order)]
		if i == 1 then
			if not isPass then
				return true
			end
		else
			-- local prePass = rewardMap[storyConfig[i - 1].story]--ChapterDataHelper.isChapterFinish(storyConfig[i - 1].story)
			local prePass = rewardMap[tonumber(storyConfig[i - 1].order)]
			local openTime = startTime + storyConfig[i].open_time - G_ServerTime:getTime()
			if prePass and not isPass and openTime <= 0 then
				return true
			end
		end
	end
	return false
end

--阵营石转化是否有红点，有转化道具，且橙色阵营石大于2
function GachaHelper.haveRecoveryRedPoint()
	local unit1 = 1--转换丹需求单位
	local unit2 = 2--橙色阵营石需求单位
	local VALUE1 = GachaHelper.getParameter("gacha_rock_change_item")--转换丹id
	local count1 = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, VALUE1)
	if count1 >= unit1 then
		--橙色阵营石
		for i = 102, 105 do
			local num = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, i)
			if num >= unit2 then
				return true
			end
		end
	end
	return false
end

--阵营石转化是否有红点，每天提示一次
function GachaHelper.haveRecoveryRedPoint2()
	local key = G_UserData:getRedPoint():makeCacheKey(FunctionConst.FUNC_GACHA_HERO_LIMITED_RECOVERY, {tabIndex = 1})
    local red = G_UserData:getRedPoint():isTodayShowedRedPoint(key)
	return not red
end

function GachaHelper.getGachaBonus()
	local GachaConst = require("app.const.GachaConst")

	local groupBonus = {}
	for i = 1, GachaBonus.length(), 1 do
		local cfg = GachaBonus.indexOf(i)
		if cfg then
			local group = math.floor((i - 1) / 5) + 1
			if not groupBonus[group] then
				groupBonus[group] = {}
			end
			table.insert(groupBonus[group], cfg)
		end
	end

	for group, bonus in ipairs(groupBonus) do
		for _, cfg in ipairs(bonus) do
			if G_UserData:getGacha():getAccuAwardState(cfg.id) ~= GachaConst.ACCU_AWARD_STATE_OPENED then
				if group == 1 then
					return bonus, 0
				else
					local preGroup = group - 1
					return bonus, groupBonus[preGroup][#groupBonus[preGroup]].num
				end
			end
		end
	end

	local bonus = {}
	for i = GachaBonus.length() - 5 + 1, GachaBonus.length(), 1 do
		local cfg = GachaBonus.indexOf(i)
		if cfg then
			table.insert(bonus, cfg)
		end
	end
	
	local minProgVal = 0
	local cfg = GachaBonus.indexOf(GachaBonus.length() - 5)
	if cfg then
		minProgVal = cfg.num
	end

	return bonus, minProgVal
end

function GachaHelper.getGachaGuildBonus(prayTimes)
	for i = 1, GuildBonus.length(), 1 do
		local cfg = GuildBonus.indexOf(i)
		if cfg then
			if prayTimes < cfg.num then
				return cfg
			end
		end
	end
	return GuildBonus.indexOf(GuildBonus.length())
end

function GachaHelper.getDrawCardHeroProg()
	local drop_data = G_UserData:getGacha():getDrawCardDropData()
	-- local heroProg = {
	-- 	[1603] = 220,
	-- 	[3603] = 320,
	-- 	[2603] = 260,
	-- 	[4603] = 120,
	-- 	[1604] = 80,
	-- }

	local content = Lang.get("lang_gacha_draw_card_progress") .. '\n'
	if #drop_data == 0 then
		content = content .. Lang.get("common_text_none")
	else
		local TypeConvertHelper = require("app.utils.TypeConvertHelper")
		for _, drop in pairs(drop_data) do
			local itemParams = TypeConvertHelper.convert(TypeConvertHelper.TYPE_FRAGMENT, drop.fragment_id)
			content = content .. itemParams.name .. '(' .. drop.count % 120 .. '/120)' .. '\n'
		end
	end
	return content
end

return GachaHelper
