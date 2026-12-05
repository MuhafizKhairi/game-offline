local ActivitySubView = require("app.scene.view.activity.ActivitySubView")
local ArenaRankView = class("ArenaRankView", ActivitySubView)
local ArenaRankCell = require("app.scene.view.activity.arenaRank.ArenaRankCell")
local UIHelper = require("yoka.utils.UIHelper")

local arena_act_end_day = tonumber(G_Parameter:get("arena_act_end_day"))
local arena_act_reward_rank = tonumber(G_Parameter:get("arena_act_reward_rank"))
local arena_act_reward_item = string.split(G_Parameter:get("arena_act_reward_item"), "|")

local BG_RES = {
	[1] = "favour_bg_xian",
	[2] = "favour_bg_sheng",
	[3] = "favour_bg_ming",
	[4] = "favour_bg_yao"
}

function ArenaRankView:ctor(parent)
	self._intervalTime = 1
	self._totalDt = 1
	self._parent = parent
	local resource = {
		file = Path.getCSB("ArenaRankView", "activity/arenaRank"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
			_btnGet =
			{
				events = {{event = "touch", method = "_onBtnGetClick"}}
            },
		}
	}
	ArenaRankView.super.ctor(self, resource)
end

function ArenaRankView:onCreate()
	self:_initUI()

	self._panelPreview:addTouchEventListener(handler(self, self._onPanelTouchClick))

	self._txtRank:setString(Lang.get("lang_rebel_rank_title_rank"))
	self._txtInfo:setString(Lang.get("lang_rebel_rank_title_info1"))
	self._txtAward:setString(Lang.get("lang_arena_rank_reward_title"))
	self._txtTarget1:setString(Lang.get("lang_act_arena_tip2"))
	self._textPreview:setString(Lang.get("lang_act_arena_tip3"))
	self._txtMyRank0:setString(Lang.get("lang_arena_rank_reward_my_text"))
	self._textNoAward:setString(Lang.get("lang_act_arena_tip4"), true)
	self._textReach:setString(Lang.get("arena_reward_btn_unreach"))

	UIHelper.adaptLabelContent3(self._txtRank, 161, 20, true)
	UIHelper.adaptLabelContent3(self._txtInfo, 161, 20, true)
	UIHelper.adaptLabelContent3(self._txtAward, 161, 20, true)
	UIHelper.adaptLabelContent3(self._txtMyRank0, 93, 18, true)
	UIHelper.adaptLabelContent(self._textNoAward, 165, 44, 18, cc.TEXT_ALIGNMENT_CENTER, cc.VERTICAL_TEXT_ALIGNMENT_CENTER)

	self._imgRecv:ignoreContentAdaptWithSize(true)
    UIHelper.adaptCommonImageAndWord(self._imgRecv)
	self._imgReach:ignoreContentAdaptWithSize(true)
    UIHelper.adaptCommonImageAndWord(self._imgReach)
end

function ArenaRankView:_initListener()
	G_SignalManager:beginCache(self.__cname)
		G_SignalManager:add(SignalConst.EVENT_ARENA_ACT_GET_AWARD, handler(self, self._onGetRwds))
		G_SignalManager:add(SignalConst.EVENT_ARENA_ACT_RANK_LIST, handler(self, self._onRefresh))
    G_SignalManager:endCache()
end

function ArenaRankView:_initUI()
	self._scrollView:setTemplate(ArenaRankCell)
    self._scrollView:setCallback(handler(self, self._onTaskItemUpdate), handler(self, self._onItemSelected))
	-- self._scrollView:setSpacing(8)

	self._imgTitle:ignoreContentAdaptWithSize(true)
	self._heroAvatar:setPositionX(self._heroAvatar:getPositionX() + (G_ResolutionManager:getBangDesignWidth() - 1136) / 2)
	self._nodeNo1:setPositionX(self._nodeNo1:getPositionX() + (G_ResolutionManager:getBangDesignWidth() - 1136) / 2)
	self._panelPreview:setPositionX(self._panelPreview:getPositionX() + (G_ResolutionManager:getBangDesignWidth() - 1136) / 2)

	self._imgNo1Official:ignoreContentAdaptWithSize(true)
	self._btnGet:setString(Lang.get("arena_reward_btn_take"))

	local data = G_UserData:getArenaData():getActRankData()
	if data then
		self._isFirstEnter = true
		self:_onRefresh(nil, data.self_rank, data.data, data.reward_state)
	end
end

function ArenaRankView:onEnter()
	self:_initListener()
	-- PLAN FIX 21: Selalu minta data terbaru saat membuka Kontes 3 Hari Arena agar peringkat & LB selalu real-time
	if OFFLINE_MODE or self._isFirstEnter == false then
		G_UserData:getArenaData():c2sGetArenaActRank()
	end
	self._isFirstEnter = false
	self:scheduleUpdateWithPriorityLua(handler(self, self._update), 0)
	local runningScene = G_SceneManager:getRunningScene()
    runningScene:addGetUserBaseInfoEvent()
end

function ArenaRankView:onExit()
	G_SignalManager:removeCache(self.__cname)
	self:unscheduleUpdate()
end

function ArenaRankView:enterModule()
	self._scrollView:playEnterEffect()
end

function ArenaRankView:_onTaskItemUpdate(item, index)
	local data = self._datas[index + 1]
	if data then
		item:updateUI(data)
	end
end

function ArenaRankView:_onItemSelected(item, index)

end

function ArenaRankView:_update(dt)
    self._totalDt = self._totalDt + dt
    if self._totalDt >= self._intervalTime then
        self._totalDt = 0

		local openDay = G_UserData:getBase():getOpenServerDayNum()	--开服天数
		if openDay <= 3 then
			local last = G_ServerTime:getNextZeroTime() - 2 * 3600 - G_ServerTime:getTime()
			local dt = (3 - openDay) * 24 * 3600 + last
			if openDay < 3 then
				self._txtTime:setString(Lang.get("lang_guild_war_timer2") .. string.format(Lang.get("common_time_D"), 3 - openDay, math.floor(last / 3600)))
			elseif dt > 0 then
				self._txtTime:setString(Lang.get("lang_guild_war_timer2") .. Lang.get("lang_resource_back_time", {hour = math.floor(dt / 3600), min = math.floor(dt % 3600 / 60)}))
			else
				self._txtTime:setString(Lang.get("customactivity_tips_already_finish"))
			end
			UIHelper.adaptLabelContent3(self._txtTime, 199, 18, true)
		else
			self._txtTime:setString(Lang.get("customactivity_tips_already_finish"))
		end
    end
	self._txtTime:setVisible(false)
end

function ArenaRankView:_updateUI()
	-- self._scrollView:clearAll()
	self._scrollView:resize(#self._datas)
	-- self._scrollView:playEnterEffect()

	local openDay = G_UserData:getBase():getOpenServerDayNum()	--开服天数
	-- local arena_act_show_day = tonumber(G_Parameter:get("arena_act_show_day"))
	if openDay <= arena_act_end_day then
		--个人目标时间
		self._nodeCanGet:setVisible(true)
		self._nodeGeted:setVisible(false)
		local num = 0
		for i = 1, 3 do
			self["_item" .. i]:setVisible(false)
			if arena_act_reward_item[i] then
				num = num + 1
				local item = string.split(arena_act_reward_item[i], "-")
				self["_item" .. num]:setVisible(true)
				self["_item" .. num]:unInitUI()
				self["_item" .. num]:initUI(tonumber(item[1]), tonumber(item[2]), tonumber(item[3]))
			end
		end
		if num == 2 then
			self._nodeItem:setPositionX(22.5)
		elseif num == 1 then
			self._nodeItem:setPositionX(45)
		end
		self._txtTarget2:setString(Lang.get("lang_act_arena_tip1", {rank1 = arena_act_reward_rank, rank2 = self._self_rank}))
		UIHelper.adaptLabelContent(self._txtTarget2, 305, 44, 18, cc.TEXT_ALIGNMENT_LEFT, cc.VERTICAL_TEXT_ALIGNMENT_TOP, true)
		if self._txtTarget2:getContentSize().height <= 22 then
			self._nodeTarget:setPositionY(-8)
		else
			self._nodeTarget:setPositionY(0)
		end
	else
		--排名奖励时间
		self._nodeCanGet:setVisible(false)
		self._nodeGeted:setVisible(true)

		local officer_level = G_UserData:getBase():getOfficialLevel()
		self._fileNodeHeroRoundIcon:updateIcon(G_UserData:getBase():getPlayerShowInfo())
		self._textLevel:setString(G_UserData:getBase():getLevel())
		local OfficialRank = require("app.config.official_rank")
		local rankInfo = OfficialRank.get(officer_level)
		self._imgOfficial:loadTexture(Path.getOfficalText(rankInfo.picture))
		self._textName:setString(G_UserData:getBase():getName())
		UIHelper.setOfficialTextColor(self._textName, officer_level)
		local TextHelper = require("app.utils.TextHelper")
		self._textPower:setString(TextHelper.getAmountText(G_UserData:getBase():getPower()))

		self._textMyRank:setString(self._self_rank)
		if self._self_rank > 999 then
			self._textMyRank:setFontSize(20)
		elseif self._self_rank == 0 then
			self._textMyRank:setFontSize(20)
			self._textMyRank:setString("500+")
		end
		local arena_act_reward = require("app.config.arena_act_reward")
		local cfg = arena_act_reward.get(self._self_rank)
		if cfg then
			local num = 0
			for i = 1, 3 do
				self["_item" .. i]:setVisible(false)
				if cfg["award_type_" .. i] > 0 then
					num = num + 1
					self["_item2_" .. num]:setVisible(true)
					self["_item2_" .. num]:unInitUI()
					self["_item2_" .. num]:initUI(cfg["award_type_" .. i], cfg["award_value_" .. i], cfg["award_size_" .. i])
				end
			end
			if num == 2 then
				self._nodeItem2:setPositionX(22.5)
			elseif num == 1 then
				self._nodeItem2:setPositionX(45)
			end
			self._textNoAward:setVisible(false)
		else
			self._textNoAward:setVisible(true)
		end
	end

	if self._datas[1] then
		self._nodeNo1:setVisible(true)
		local UserDataHelper = require("app.utils.UserDataHelper")
		local baseId, playerHeadInfo = UserDataHelper.convertAvatarId(self._datas[1])
		self._heroAvatar:updateUI(baseId)
		self._heroAvatar:turnBack(true)
		local OfficialRank = require("app.config.official_rank")
		local rankInfo = OfficialRank.get(self._datas[1].officer_level)
		self._imgNo1Official:loadTexture(Path.getOfficalText(rankInfo.picture))
		self._txtNo1Name:setString(self._datas[1].user_id <= 10000 and G_TextParameter:get(self._datas[1].name) or self._datas[1].name)
		self._txtNo1Name:setPositionX(self._imgNo1Official:getPositionX() + self._imgNo1Official:getContentSize().width)
		self._txtNo1Guild:setString(self._datas[1].guild_name ~= "" and self._datas[1].guild_name or Lang.get("lang_multi_dungeon_group_guild_2"))
		UIHelper.adaptLabelContent3(self._txtNo1Guild, 165, 18, true)
		local camp = self._datas[1].camp
		if camp and camp >= 1 and camp <= 4 then
			camp = self._datas[1].camp
		else
			camp = 1
		end
		self._imgBg:loadTexture(Path.getFavorBg(BG_RES[camp]))

		UIHelper.adaptLabelContent3(self._txtNo1Name, 124, 20, true)
		UIHelper.adaptLabelContent3(self._txtNo1Name, 165, 18, true)
		UIHelper.adaptCommonImageAndWord(self._imageGuildTitltBg)
	else
		self._heroAvatar:updateUI(7001)
		self._nodeNo1:setVisible(false)
	end

	self._btnGet:setVisible(self._reward_state == 1)
	self._imgRecv:setVisible(self._reward_state == 2)
	self._imgReach:setVisible(self._reward_state == 0)
end

function ArenaRankView:_onBtnGetClick()
	G_UserData:getArenaData():c2sGetArenaActReward()
end

function ArenaRankView:_onGetRwds(event, awards)
	local popupGetRewards = require("app.ui.popup.PopupGetRewards").new()
	popupGetRewards:showRewards(awards)
	self._btnGet:setVisible(false)
	self._imgRecv:setVisible(true)
end

function ArenaRankView:_onRefresh(e, self_rank, data, reward_state)
	if self_rank == nil or data == nil then
		return
	end
	self._datas = data
	self._self_rank = self_rank
	self._reward_state = reward_state
	table.sort(self._datas, function (a, b)
		return a.rank < b.rank
	end)
	self:_updateUI()
end

function ArenaRankView:_onPanelTouchClick(sender, state)
	if UIHelper.isClick(sender, state) then
		require("app.utils.data.WayFuncDataHelper").gotoModuleByFuncId(FunctionConst.FUNC_ARENA)
	end
end

return ArenaRankView
