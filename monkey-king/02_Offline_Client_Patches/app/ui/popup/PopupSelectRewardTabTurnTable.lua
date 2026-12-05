--弹出界面
--选择奖励弹窗
--有checkBox进行选择
local PopupSelectReward = require("app.ui.popup.PopupSelectReward")
local PopupSelectRewardTabTurnTable = class("PopupSelectRewardTabTurnTable", PopupSelectReward)
local Path = require("app.utils.Path")
local CSHelper = require("yoka.utils.CSHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local UIHelper = require("yoka.utils.UIHelper")
local PopupSelectTurnTableItemCell = require("app.ui.popup.PopupSelectTurnTableItemCell")

function PopupSelectRewardTabTurnTable:ctor(title, callback)
	--
	self._title = title or Lang.get("common_btn_help")
	self._callback = callback

	self._selectTabIndex = 1
	self._boxIndex = ""
	--control init
	self._btnOK = nil --

	self._listCell = nil
	self._listItem = nil --拥有物品

	PopupSelectRewardTabTurnTable.super.ctor(self, title, callback)
end

function PopupSelectRewardTabTurnTable:onInitCsb()
	local resource = {
		file = Path.getCSB("PopupSelectRewardTabTurnTable", "popup"),
		binding = {
			_btnOK = {
				events = {{event = "touch", method = "onBtnOk"}}
			},
			_btnCancel = {
				events = {{event = "touch", method = "onBtnCancel"}}
			}
			-- _btnGo = {
			-- 	events = {{event = "touch", method = "onBtnOk"}}
			-- }
		}
	}
	if resource then
		CSHelper.createResourceNode(self, resource)
	end
end

--
function PopupSelectRewardTabTurnTable:onCreate()
	PopupSelectRewardTabTurnTable.super.onCreate(self)

	self._listItem:setTemplate(PopupSelectTurnTableItemCell)
    self._listItem:setCallback(handler(self, self._onItemUpdate))
	self._listItem:setCustomCallback(handler(self, self._onItemSelect))
	self._listItem:setSpacing(3)
end

function PopupSelectRewardTabTurnTable:_initTabGroup(type)
	local textList = {Lang.get("lang_turntable_tab_name1"), Lang.get("lang_turntable_tab_name2")}--{"红色命格", "命格图册"}
	if #self._itemList[2] == 0 then
		table.remove(textList, 2)
		self._tabGroup:setVisible(false)
	end
	local param = {
		rootNode = self._nodeTabRoot,
		callback = handler(self, self._onTabSelect),
		isVertical = 2,
		textList = textList,
	}
	self._tabGroup:recreateTabs(param)
	self._tabGroup:setCustomColor(
		{
			[1] = {["color"] = Colors.getConfigColor("c2")},
			[2] = {["color"] = Colors.getConfigColor("c1")},
			[3] = {["color"] = Colors.getConfigColor("c2")}
		}
	)
end

function PopupSelectRewardTabTurnTable:updateUI(itemList)
	self._itemList = itemList
	self:_initTabGroup()
end

function PopupSelectRewardTabTurnTable:selectTab(index)
	self._tabGroup:setTabIndex(index)
end

function PopupSelectRewardTabTurnTable:_onTabSelect(index, sender)
	self._selectTabIndex = index
	local awards = self._itemList[index] or {}
	self:_updateRewards(awards)
end

function PopupSelectRewardTabTurnTable:onEnter()
end

function PopupSelectRewardTabTurnTable:onExit()
end

function PopupSelectRewardTabTurnTable:_formatRewards(awards, needSort)
	if needSort == nil then
		needSort = true
	end
	-- PLAN FIX 26 (7H): Hanya filter avatar berdasarkan show_day bila masih ada >= 1 item tersisa;
	-- jika seluruh daftar bakal terhapus (Hari 1-7), pertahankan daftar penuh agar popup tidak pernah kosong.
	local filter = function()
		local AvatarDataHelper = require("app.utils.data.AvatarDataHelper")
		local openDay = G_UserData:getBase():getOpenServerDayNum()
		local kept = 0
		for index = 1, #awards do
			local award = awards[index]
			local pass = true
			if award.type == TypeConvertHelper.TYPE_AVATAR then
				local cfg = AvatarDataHelper.getAvatarConfig(award.value)
				if cfg and openDay < cfg.show_day then
					pass = false
				end
			end
			if pass then
				kept = kept + 1
			end
		end
		if kept <= 0 then
			return
		end
		for index = #awards, 1, -1 do
			local award = awards[index]
			if award.type == TypeConvertHelper.TYPE_AVATAR then
				local cfg = AvatarDataHelper.getAvatarConfig(award.value)
				if cfg and openDay < cfg.show_day then
					table.remove(awards, index)
				end
			end
		end
	end
	filter()

	if needSort then
		local InstrumentDataHelper = require("app.utils.data.InstrumentDataHelper")
		table.sort(
			awards,
			function(a, b)
				if a.type == TypeConvertHelper.TYPE_SILKBAG and b.type == TypeConvertHelper.TYPE_SILKBAG and a.cfg and b.cfg then
					return a.cfg.order < b.cfg.order
				end
				if a.type == TypeConvertHelper.TYPE_ITEM and b.type == TypeConvertHelper.TYPE_ITEM and a.cfg and b.cfg then
					if a.cfg.show_day ~= b.cfg.show_day then
						return a.cfg.show_day > b.cfg.show_day
					else
						return a.cfg.id < b.cfg.id
					end
					
				end
				return a.value < b.value
			end
		)
	end

	return awards
end

function PopupSelectRewardTabTurnTable:_updateRewards(awards, needSort)
	self._itemList[self._selectTabIndex] = self:_formatRewards(awards, needSort)

	local count = #self._itemList[self._selectTabIndex]

	local templateSize = self._listItem:getTemplateSize()
	local srcSize = self._listItem:getContentSize()
	local width = templateSize.width * count + 3 * (count - 1)
	if width < srcSize.width then
		self._listItem:setScrollSize(cc.size(width, srcSize.height))
		self._listItem:setInnerContainerSize(cc.size(width, srcSize.height))
	end

	self._listItem:clearAll()
	self._listItem:resize(count)
end

function PopupSelectRewardTabTurnTable:_onItemUpdate(item, index)
	local award = self._itemList[self._selectTabIndex][index + 1]
	item:updateUI(award.type, award.value, award.size, award.isNew)
	local indexs = string.split(self._boxIndex, "_")
	local tabIndex, boxIndex = tonumber(indexs[1]), tonumber(indexs[2])
	if tabIndex == self._selectTabIndex then
		item:setCheck((index + 1) == boxIndex)
	else
		item:setCheck(false)
	end
end

function PopupSelectRewardTabTurnTable:_onItemSelect(index, item)
	local items = self._listItem:getItems()
	for i, tmp in ipairs(items) do
		tmp:setCheck(false)
	end

	-- local item = self._listItem:getItem(index)
	if item then
		item:setCheck(true)
		self._boxIndex = self._selectTabIndex .. '_' .. (index + 1)
	end
end

function PopupSelectRewardTabTurnTable:onBtnOk()
	if not self._isShowCheck then
		self:close()
		return
	end
	if self._boxIndex == "" then
		G_Prompt:showTip(Lang.get("recruit_choose_first"))
		return
	end

	local isBreak
	if self._callback then
		local indexs = string.split(self._boxIndex, "_")
		local tabIndex, boxIndex = tonumber(indexs[1]), tonumber(indexs[2])
		local awardItem = self._itemList[tabIndex][boxIndex]

		isBreak = self._callback(awardItem)
	end
	if not isBreak then
		self:close()
	end
end

function PopupSelectRewardTabTurnTable:setBtnEnabled(enable)
	self._btnOK:setEnabled(enable)
end

function PopupSelectRewardTabTurnTable:setClickCheckBox(tabIndex, boxIndex)
	self._boxIndex = tabIndex .. "_" .. boxIndex
	self:selectTab(tabIndex)
end

function PopupSelectRewardTabTurnTable:_onClickCheckBox(boxIndex)
	self._boxIndex = 1 .. "_" .. boxIndex
	self:selectTab(1)
end

return PopupSelectRewardTabTurnTable
