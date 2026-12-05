--
-- Author: Nil
-- Date: 2025-02-10
-- Desc: 开服活动14日累充
--

local UIHelper = require("yoka.utils.UIHelper")
local CSHelper = require("yoka.utils.CSHelper")
local ListViewCellBase = require("app.ui.ListViewCellBase")
local GachaBackCell = class("GachaBackCell", ListViewCellBase)
local OpenActHelper = require("app.scene.view.openAct.OpenActHelper")

function GachaBackCell:ctor()
	local resource = {
		file = Path.getCSB("GachaBackCell", "openAct/gachaBack"),
		binding = {
			_btnGo = {
				events = {{event = "touch", method = "_onClickGo"}}
			},	
			_btnGet = {
				events = {{event = "touch", method = "_onClickGet"}}
			},
		},
	}
	GachaBackCell.super.ctor(self, resource)
end

function GachaBackCell:onCreate()
	self._btnGo:setString(Lang.get("lang_favor_event_go_text"))
	self._btnGet:setString(Lang.get("lang_life_remake_btn_get_title"))
	self._btnGo:setFontSize(24)
	self._btnGet:setFontSize(24)
	self._btnGo:setLocalZOrder(20)
	self._btnGet:setLocalZOrder(20)
	self._btnGo:addClickEventListenerEx(handler(self, self._onClickGo))
	self._btnGet:addClickEventListenerEx(handler(self, self._onClickGet))
	
	UIHelper.adaptCommonImageAndWord(self._imgFinish)

	self._nodeEffect:setRotation(90)
	G_EffectGfxMgr:createUIPlayGfx(self._nodeEffect, "effect_qiriqiandaodaguangb", nil, false, nil, "OpenActView")

	self._imgContent:ignoreContentAdaptWithSize(true)
	self:showLight(false)
end

function GachaBackCell:getContentSize()
	return self._resourceNode:getContentSize()
end

-- 优先跳转到开服排行的冲刺礼包，若全部买完，则跳转到热销礼包
function GachaBackCell:_onClickGo()
	local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_DRAW_HERO)
end

function GachaBackCell:_onClickGet()
	local config = OpenActHelper.getAdminConfig(FunctionConst.FUNC_OPENACT_GACHABACK)
	G_UserData:getOpenAct():c2sGetOpenActAward(config.id, self._data.cfg.id)
end

function GachaBackCell:_initRewards()
	local cfg = self._data.cfg
	local index = 0
	for i = 1, 2 do
		local type = cfg["type_" .. i]
		if type ~= 0 then
			self["_item" .. i]:setVisible(true)
			self["_imgGou" .. i]:setVisible(true)
			self["_item" .. i]:updateIconUI(type, cfg["value_" .. i], cfg["size_" .. i])
			index = index + 1
		else
			self["_item" .. i]:setVisible(false)
			self["_imgGou" .. i]:setVisible(false)
		end
	end
	self._item1:setScale(index == 1 and 1 or 0.75)
	self._item1:setPositionX(index == 1 and 88 or 51)
	self._imgGou1:setPositionX(index == 1 and 88 or 51)
end

function GachaBackCell:_initButton()
	local total = G_UserData:getOpenAct():getGachaNum()
	if total < self._data.cfg.num then
		self._btnGo:setVisible(true)
		self._btnGet:setVisible(false)
		self._imgFinish:setVisible(false)
		self._imgMask:setVisible(false)
		self._nodeEffect:setVisible(false)
	else
		self._btnGo:setVisible(false)
		self._btnGet:setVisible(not self._data.isGet)
		self._imgFinish:setVisible(self._data.isGet)
		self._imgMask:setVisible(self._data.isGet)
		self._nodeEffect:setVisible(not self._data.isGet)
	end
	self._textProcess:setString(total .. "/" .. self._data.cfg.num)
	self._textProcess:setColor(total < self._data.cfg.num and Colors.toColor3B(0x88551b) or Colors.getConfigColor("a3"))
end

function GachaBackCell:updateUI(data)
	self._data = data
	self._textName:setString(Lang.get("lang_openAct_5", {num = self._data.cfg.num}))
	UIHelper.adaptLabelContent(self._textName, 151, 58, 24, cc.TEXT_ALIGNMENT_CENTER, cc.VERTICAL_TEXT_ALIGNMENT_CENTER, true)
	self:_initRewards()
	self:_initButton()
end

function GachaBackCell:showLight(b)
	self._imgContent:loadTexture(b and Path.getOpenAct("kfhd_zhapmu_renwu1") or Path.getOpenAct("kfhd_zhapmu_renwu2"))
	self._imgContent:setPosition(b and cc.p(86.5, -18.5) or cc.p(86.5, 5.5))
end

return GachaBackCell
