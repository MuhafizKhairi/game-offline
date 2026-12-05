---------------------------------------------------------------------
-- runtime (C) CompanyName, All Rights Reserved
-- Created by: AuthorName
-- Date: 2024-03-07 15:39:33
---------------------------------------------------------------------

-- To edit this template in: Data/Config/Template.lua
-- To disable this template, check off menuitem: Options-Enable Template File

---@class MonthCardView
local ActivitySubView = require("app.scene.view.activity.ActivitySubView")
local MonthCardView = class("MonthCardView", ActivitySubView)
local SevenDayLayer = require("app.scene.view.fantasyServer.sevenDaySign.SevenDayLayer")
local UIHelper = require("yoka.utils.UIHelper")
local MonthCardHelper = require("app.scene.view.activity.monthlycard.MonthCardHelper")
local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")

local HERO_RYE = 1506
function MonthCardView:ctor(parent, endDay)
	self._parent = parent
	self._endDay = endDay
	self._totalDt = 0
	local resource = {
		file = Path.getCSB("MonthCardView", "fantasyServer/monthCard"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
			_btnBuyAndGet = {events = {{event = "touch", method = "_onBtnGoClick"}}}
		}
	}
	MonthCardView.super.ctor(self, resource)
end

function MonthCardView:onCreate()

	self._textGet:setString(Lang.get("lang_go_and_active_txt"))
	UIHelper.adaptCommonImageAndWord(self._btnBuyAndGet)
	UIHelper.adaptCommonImageAndWord(self._imageHadGet)
	
	self._textFree:setString(Lang.get("lang_fantasy_month_card_free"))
	UIHelper.adaptLabelContent(self._textFree,240,70,24,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_CENTER)
	
	local monthCard = MonthCardHelper.getMonthCard()
	local showStr = Lang.get("lang_fantasy_month_card_tip",{day = monthCard.day,size = monthCard.txt, num = 31, num1 = 31})
	self._nodeRich:removeAllChildren()
	local labelTxt = ccui.Text:create(showStr, Path.getCommonFont(), 20)
	local richTitle = UIHelper.createMultiAutoCenterRichText(showStr, Colors.getConfigColor("a4"), 18, 2, 2, 516,30)
	self._nodeRich:addChild(richTitle)
	
	self._heroAvatar:updateUI(HERO_RYE)
end

function MonthCardView:onEnter()
	
	self:_checkState()
	
end

function MonthCardView:enterModule()
	self:_checkState()
end

function MonthCardView:onExit()
	
	self:unscheduleUpdate()
end

function MonthCardView:_onBtnGoClick()
	
	G_SceneManager:showScene("activity","MONTHCARD")
end

function MonthCardView:_update(dt)

	if self._totalDt then
		self._totalDt = self._totalDt + dt
		if self._totalDt >= 1 then
			self._totalDt = 0
			self:_checkTime()
		end
	end
end


function MonthCardView:_checkState()
	
	local monthActive =  G_UserData:getFantasySerData():getMonthCardActive()
	
	self._imageHadGet:setVisible(monthActive)
	self._btnBuyAndGet:setVisible(not monthActive)
	self._imageRemain:setVisible(not monthActive)
	self._imgRedPoint:setVisible(not monthActive)
	
	if not monthActive then
		--local openDay = G_UserData:getBase():getOpenServerDayNum()
		--local openServerTime = G_UserData:getBase():getServer_open_time()	-- 开服时间
		--local openDate = os.date("*t",openServerTime)
		---- 开服当前04:00:01
		--local openResetTime = os.time({year = openDate.year,month = openDate.month,day = openDate.day,hour = 4,min = 0,sec = 0})
		self._endTime = FantasyHelper.getTaskEndTime(self._endDay)
		--self._endTime = openResetTime + self._endDay * 86400
		self:scheduleUpdateWithPriorityLua(handler(self, self._update), 0)
		
		self:_checkTime()
	end
end

function MonthCardView:_checkTime()
	local time = Lang.get("lang_fish_time_remain") .. ": " .. G_ServerTime:getLeftTimeDayAndHour(self._endTime)
	self._textRemainDay:setString(time)
	if self._endTime <= G_ServerTime:getTime() then
		self._imageRemain:setVisible(false)
		self._txtHadGet:setString(Lang.get("lang_shop_had_go_out"))
		self:unscheduleUpdate()
	end
	UIHelper.adaptLabelContent3(self._textRemainDay,218)
end

return MonthCardView
