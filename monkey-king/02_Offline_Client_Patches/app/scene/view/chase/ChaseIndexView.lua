-- Description:
-- Company: yoka
-- Author: chenzhongjie
-- Date: 2024-05-31 10:49:24
-- [OFFLINE PATCH - PLAN FIX 13] Teks ramah Subsidi Pemula / Hari Terlewat saat lateDay <= 0

local ViewBase = require("app.ui.ViewBase")
local ChaseIndexView = class("ChaseIndexView", ViewBase)
local SchedulerHelper = require ("app.utils.SchedulerHelper")
local TopBarStyleConst = require("app.const.TopBarStyleConst")
local RuleConst = require("app.const.RuleConst")
local UIHelper = require("yoka.utils.UIHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")

function ChaseIndexView:ctor()
	self:_init()
	local resource = {
		file = Path.getCSB("ChaseIndexView", "chase"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
			_btnRes  = {
				events  = {{event = "touch", method = "_onBtnResClick"}}
			},
			_btnFunc  = {
				events  = {{event = "touch", method = "_onBtnFuncClick"}}
			},
		}
	}
	self:setName("ChaseIndexView")
	ChaseIndexView.super.ctor(self, resource)
end

function ChaseIndexView:_init()
end

function ChaseIndexView:onCreate()
	self:_initUI()
end

function ChaseIndexView:onEnter()
	G_SignalManager:beginCache(self.__cname)
	    --G_SignalManager:add(SignalConst.EVENT_LUCKY_TOWER_SET,handler(self,self._onEventSet))
	G_SignalManager:endCache()
	self:updateUI()
    self:_resetLeftTime()
end

function ChaseIndexView:onExit()
    G_SignalManager:removeCache(self.__cname)
end

function ChaseIndexView:onCleanup()
    G_EffectGfxMgr:clearSpriteFrames(self.__cname)
end

function ChaseIndexView:_initUI()
	self:_updateRichText()
	self._titleRes:setString(Lang.get("lang_chase_2"))
	UIHelper.adaptLabelContent3(self._titleRes, 320)
	self._titleFunc:setString(Lang.get("lang_chase_3"))
	UIHelper.adaptLabelContent3(self._titleFunc, 320)
	self._desRes:setString(Lang.get("lang_chase_5"))
	UIHelper.adaptLabelContent(self._desRes, 280, 70, nil, cc.TEXT_ALIGNMENT_LEFT, cc.VERTICAL_TEXT_ALIGNMENT_TOP, true)
	self._desFunc:setString(Lang.get("lang_chase_6"))
	UIHelper.adaptLabelContent(self._desFunc, 280, 70, nil, cc.TEXT_ALIGNMENT_LEFT, cc.VERTICAL_TEXT_ALIGNMENT_TOP, true)
	self._btnRes:setString(Lang.get("common_btn_go_to"))
	self._btnFunc:setString(Lang.get("common_btn_go_to"))
end

function ChaseIndexView:updateUI()
end

function ChaseIndexView:_resetLeftTime()
end

function ChaseIndexView:_updateRichText()
	local serverOpenTime = G_UserData:getBase():getServer_open_time()
	local openDate = G_ServerTime:getDateObject(serverOpenTime)
	local createTime = G_UserData:getBase():getCreate_time()
	local lateDay = math.floor((createTime - serverOpenTime) / 86400)

	local strServerDay = openDate.year .. "/" .. openDate.month .. "/" .. openDate.day

	self._nodeRich:setVisible(true)
	local content
	if lateDay <= 0 then
		content = "$a4_Waktu pembukaan server ini adalah $$b4_" .. strServerDay
			.. "$$a4_\nAnda dapat $$b4_100%$$a4_ mengklaim kembali hadiah sumber daya & gameplay yang terlewatkan$"
	elseif lateDay >= 7 then
		content = Lang.get("lang_chase_15", {day = lateDay, time = strServerDay})
	else
		content = Lang.get("lang_chase_12", {day = lateDay, time = strServerDay})
	end
	local richTipText = ParseRichTextStringHelp.parse(content,
		{
			defaultSize = 18,
			defaultColor = Colors.colorToNumber(Colors.getConfigColor("a4")),
			other = {
				{fontSize = 18, color = Colors.colorToNumber(Colors.getConfigColor("a4"))},
				{fontSize = 18, color = Colors.colorToNumber(Colors.getConfigColor("b4"))}
			}
		}
	)
	local richText = UIHelper.createAdaptRichText(richTipText, 18, 600)
	richText:setHorizontalAlignment(cc.TEXT_ALIGNMENT_CENTER)
	richText:setAnchorPoint(cc.p(0.5, 0.5))
	richText:setName("RICHTEXT_DESC")
	self._nodeRich:removeAllChildren()
	self._nodeRich:addChild(richText)
end

-------------------------------------------------------------------
-----------------------------回调-----------------------------------
-------------------------------------------------------------------
function ChaseIndexView:_onBtnResClick()
	G_SignalManager:dispatch(SignalConst.EVENT_CHASE_CLICK_GO, 2)
end

function ChaseIndexView:_onBtnFuncClick()
	G_SignalManager:dispatch(SignalConst.EVENT_CHASE_CLICK_GO, 3)
end

return ChaseIndexView
