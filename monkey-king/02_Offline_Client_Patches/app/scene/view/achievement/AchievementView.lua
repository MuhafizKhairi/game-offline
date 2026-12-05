--
-- Author: neo
-- Date: 2017-06-13 13:32:07
--

local TARGETMOVETIME = 0.4--目标cell位移时间
local TARGETFADETIME = 0.4--目标cell淡出时间
local BEHINDMOVETIME = 0.4--后面cell向前位移时间


local AchievementItem = require("app.scene.view.achievement.AchievementItem")
local ViewBase = require("app.ui.ViewBase")
local AchievementView = class("AchievementView", ViewBase)
local AchievementItemCell = require("app.scene.view.achievement.AchievementItemCell")
local TabScrollView = require("app.utils.TabScrollView")
local AchievementBox = require("app.scene.view.achievement.AchievementBox")
local FunctionCheck = require("app.utils.logic.FunctionCheck")

local UIHelper = require("yoka.utils.UIHelper")
--local TAB_ICON_NAME = {
	--[1] = {"zonglan01","zonglan02"},
	--[2] = {"achievement_richang01","achievement_richang02"},
	--[3] = {"yangcheng01","yangcheng02"},
	--[4] = {"achievement_menpai01","achievement_menpai02"},
	--[5] = {"achievement_huodong01","achievement_huodong02"},
	--[6] = {"achievement_shouji01","achievement_shouji02"},
	--[7] = {"achievement_shouji01","achievement_shouji02"},
--}
local TAB_NUM = 7
local MAX_BOX_SIZE = 6 --最多6个宝箱

function AchievementView:ctor(tabIdx, params)
	self._listViewList = {}
	self._selectTabIndex = tabIdx
	self._params = params
	local resource = {
		file = Path.getCSB("AchievementView", "achievement"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {

		},
	}
	AchievementView.super.ctor(self, resource)
end

function AchievementView:onCreate()
	self._firstEnter = true
	local listView = self._listView
	listView:setTemplate(AchievementItemCell)
	listView:setCallback(handler(self, self._onItemUpdate), handler(self, self._onItemSelected))
	listView:setCustomCallback(handler(self, self._onItemTouch))

	self._topbarBase:setTitle(Lang.get("lang_achivement_title"))

	local TopBarStyleConst = require("app.const.TopBarStyleConst")
	self._topbarBase:updateUI(TopBarStyleConst.ACHI_VIEW)
	
	self._achiBox ={}
	for i =1, MAX_BOX_SIZE do
		local box = self["_box"..i]
		self._achiBox[i] = AchievementBox.new(box,i)
	end
	
	self:_refreshTabGroup()

    for i = 1, TAB_NUM - 1 do
        self["_text"..i]:setString(Lang.get("achievement_sub_title"..i))
		UIHelper.adaptLabelContent3(self["_text"..i],108)
    end
	

	self._achiveList = {}

end

function AchievementView:onEnter()
	G_SignalManager:beginCache(self.__cname)
		G_SignalManager:add(SignalConst.EVENT_GET_ACHIEVEMENT_INFO, handler(self,self._onEventGetAchievementInfo))
		G_SignalManager:add(SignalConst.EVENT_GET_ACHIEVEMENT_AWARD, handler(self,self._onEventGetAchievementReward))
		G_SignalManager:add(SignalConst.EVENT_GET_ACHIEVEMENT_UPDATE, handler(self,self._onEventUpdateAchievementInfo))
		G_SignalManager:add(SignalConst.EVENT_RED_POINT_UPDATE, handler(self, self._onEventRedPointUpdate))
	G_SignalManager:endCache()

	self:_onEventRedPointUpdate()

	if self._selectTabIndex > 0 then
		self:_updateListView(self._selectTabIndex)
	end
	for i, tabNode in ipairs(self._tabList) do
		tabNode:updateChoose(self._selectTabIndex)
	end

	if G_UserData:getAchievement():isExpired() == true then
		G_UserData:getAchievement():c2sGetAchievementInfo()
	end

	self._firstEnter = false
end

function AchievementView:onExit()
	G_SignalManager:removeCache(self.__cname)
end

--创建左边页面按钮列表
function AchievementView:_refreshTabGroup()
	local tabTextList = {}
	self._tabList = {}
	local imageList = {}
	local height = 0
	local itemSize = cc.size(98,106)

	--第一行空出来
	local firstItem = ccui.Layout:create()
	firstItem:setContentSize(cc.size(itemSize.width,90))
	self._listTab:addChild(firstItem)
	height = height + 90

	local labels = {}
	local index = 1
	for i=1, TAB_NUM do
		if self["_image"..i] then 
			self["_image"..i]:setVisible(false)
		end
		if self:_isConfigData(i) or self:_isUnlockTab(i) then
			
			local title = Lang.get("achievement_tab_title"..i)
			local item = ccui.Layout:create()
			item:setContentSize(itemSize)

			local node = AchievementItem.new(index,title,handler(self,self._onClickTab),self._listTab,i)
			node:setAnchorPoint(0.5,0.5)
			node:setPosition(itemSize.width/2,itemSize.height/2)
			item:addChild(node)

			table.insert(self._tabList,node)
			self._listTab:addChild(item)
			height = height + itemSize.height
			self._tabOffsetY = itemSize.height
			
			local label1,label2 = node:getLabel()
			table.insert(labels,label1)
			table.insert(labels,label2)
			index = index + 1
			
			if i >= 2 and self["_image" .. i-1] then
				table.insert(imageList,self["_image" .. i-1])
			end
		else
			self["_box"..i-1]:setVisible(false)
		end
	end
	UIHelper.setLabelsToMinFontSize(labels)

	self._listTabInnerView = self._listTab:getInnerContainer()
	self._listTab:setScrollBarEnabled(false)
	self._listTab:setInnerContainerSize(cc.size(itemSize.width,height))
	self._maxOffsetY = self._listTabInnerView:getPositionY()
	
	for i = 1, #imageList do
		imageList[i]:setVisible(true)
		imageList[i]:setPositionX((i-1)*162)
	end
	self._panelTotal:setContentSize(#imageList*162, 491)
	self._panelTotal:setPositionX(65-self._panelTotal:getContentSize().width/2)
end

function AchievementView:_isConfigData(tabidx)
	if tabidx <= 1 then return true end
	local data = G_UserData:getAchievement():getAchievementListData(tabidx-1) or nil
	if not data or #data <= 0 then 
		return false
	end
	return true
end

function AchievementView:_isUnlockTab(tabIdx)
	if tabIdx == 7 then
		--历程
		return FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_ACHIEVEMENT_SIGN)
	end
	return false
end


--选择标签
function AchievementView:_onClickTab(index)
	if self._selectTabIndex == index then
		return
	end

	self._lockListView = false
	self._selectTabIndex = index
	self:_updateListView(self._selectTabIndex)

	for i, tabNode in ipairs(self._tabList) do
		tabNode:updateChoose(index)
	end
end

function AchievementView:_onTabSelect(index, sender)
	if self._selectTabIndex == index then
		return
	end

	self._lockListView = false
	self._selectTabIndex = index
	self:_updateListView(self._selectTabIndex)
end


function AchievementView:_getTabType(index)
	
	for k, v in pairs(self._tabList) do
		if v:getType() == index then
			return true
		end
	end
	return false
end

function AchievementView:_onEventRedPointUpdate()
	
    local redOrders = {}
    for i = 1, TAB_NUM do
        redOrders[i] = {redPos = i,order = i,jump = false}
    end

	local RedPointHelper = require("app.data.RedPointHelper")
	local totalRP = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ACHIEVEMENT,"totalRP")
	self._tabList[1]:updateRedPoint(totalRP)

    redOrders[1].jump = totalRP

	for i= 2,TAB_NUM do
		if self:_getTabType(i) then
			local redValue = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_ACHIEVEMENT,"otherRP",i-1)
			self._tabList[i]:updateRedPoint(redValue)
			redOrders[i].jump = redValue
		end
	end

    -- 任务跳转
    local function comp(a,b)
        if a.jump and b.jump then
            return a.order < b.order
        elseif a.jump then
            return true
        elseif b.jump then
            return false
        end

        return false
    end
    table.sort(redOrders,comp)

    for i, v in ipairs(redOrders) do
		if v.jump then
			if v.order > 4 then
                local percent = (self._tabOffsetY * (v.order - 5) + 30) / (-1*self._maxOffsetY)
                self._listTab:jumpToPercentVertical(100 * percent)
				break
			end
		end
	end
end


--更新初始页面进度状态
function AchievementView:_updateNodeTotal(tabIndex)
	self._nodeTotal:setVisible(true)
	local totalData = G_UserData:getAchievement():getAchievementTotalData()
	--初始化宝箱
	for i =1, MAX_BOX_SIZE do
        local index = i
        if i == 3 then
            index = 5
        elseif i == 5 then
            index = 3
        end
		self._achiBox[i]:updateBox(totalData[index])
	end

end
--刷新当前选择成就
function AchievementView:_updateNodeAchievement(tabIndex,noEnterEffect,noClear)
	
	local type = tabIndex
	for i, tabNode in ipairs(self._tabList) do
		if tabIndex == tabNode:getIndex() then
			type = tabNode:getType()
			break
		end
	end
	
	self._nodeAchievement:setVisible(true)
	self._listView:stopAutoScroll()
	self._dataList = G_UserData:getAchievement():getAchievementListData(type-1) or {}
	if self._lockListView then
		return
	end
    
    if not noClear then
        self._listView:clearAll()
    end
    
	self._listView:resize(#self._dataList)
    if not noEnterEffect then
        self._listView:playEnterEffect2()
    end
end

function AchievementView:_updateListView(tabIndex,noEnterEffect,noClear)
	tabIndex = tabIndex or 1
	self._nodeTotal:setVisible(false)
	self._nodeAchievement:setVisible(false)
	self._nodeSignAchi:setVisible(false)
	if tabIndex == 1 then--总览
		self:_updateNodeTotal(tabIndex)
	elseif tabIndex == 7 then
		--历程
		if not self._nodeAchievementSign then
			local AchievementSignView = require("app.scene.view.achievementSign.AchievementSignView")
			self._nodeAchievementSign = AchievementSignView.new(self, self._params)
			self._nodeSignAchi:addChild(self._nodeAchievementSign)
			self._nodeAchievementSign:setPosition(cc.p(0,0))
		end
		self._nodeSignAchi:setVisible(true)
		if self._firstEnter then
			self._listTab:jumpToPercentVertical(100 * (tabIndex - 1) / (TAB_NUM - 1))
		end
	elseif tabIndex > 1 then
		self:_updateNodeAchievement(tabIndex,noEnterEffect,noClear)
	end
end

--更新成就
function AchievementView:_onItemUpdate(item, index)
	local data = self._dataList[index+1]
	if data then
		item:updateUI(index,data)
	end
end

function AchievementView:_onItemSelected(item, index)

end

function AchievementView:_onItemTouch(index, achId)
	self._lockListView = true
	self._achiveList[achId] = index + 1
	G_UserData:getAchievement():c2sGetAchievementReward(achId)
end

function AchievementView:_onEventGetAchievementReward(eventId, message)
	if message.ret ~= 1 then
		self._lockListView = false
		return
	end
	local awards = rawget(message, "awards") or {}
	G_Prompt:showAwards(awards)
	if not self._dataList then
		self._lockListView = false
		return
	end
	local id = rawget(message, "id")
	local idx = self._achiveList[id]
	
	if idx then
		self:_doCellMoveAndFadeAction(idx)
	else
		self._lockListView = false
		self:_updateListView(self._selectTabIndex, true, true)
	end
end

function AchievementView:_doCellMoveAndFadeAction(idx)
	if true then
		self._lockListView = false
		self:_updateListView(self._selectTabIndex,true,true)
		return 
	end
	local targetCell = nil
	local behindCells = {}
	local items = self._listView:getItems()
	local lastCell = nil
	local lastIdx = 0
	for i, cell in ipairs(items) do
		local index = cell:getTag()
		if index + 1 == idx then
			targetCell = cell
		elseif index + 1 > idx then
			if lastIdx < index then
				lastIdx = index
				lastCell = cell
			end
			table.insert(behindCells, cell)
		end
	end
	local fakeCell = nil
	if lastIdx > 0 and lastIdx + 1 < #self._dataList then
		fakeCell = AchievementItemCell.new()
		self:_onItemUpdate(fakeCell,lastIdx + 1)
		fakeCell:setAnchorPoint(cc.p(0,0))
		fakeCell:setPosition(cc.p(lastCell:getPositionX() + lastCell:getContentSize().width + 5,lastCell:getPositionY()))
		lastCell:getParent():addChild(fakeCell)
	end
	local setNodeAndChildrenCascadeOpacityEnabled = nil
	setNodeAndChildrenCascadeOpacityEnabled = function ( node )
		node:setCascadeOpacityEnabled(true)
		local children = node:getChildren()
		for i, node in ipairs(children) do
			setNodeAndChildrenCascadeOpacityEnabled(node)
		end
	end
	setNodeAndChildrenCascadeOpacityEnabled(targetCell)
	local size = targetCell:getContentSize()
	--move and fade
	local actions = {}
	local action = cc.Spawn:create(
		cc.EaseExponentialOut:create(
			cc.Spawn:create(cc.FadeOut:create(TARGETFADETIME), cc.MoveBy:create(TARGETMOVETIME, cc.p(0, -size.height * 0.3 )),cc.CallFunc:create(function ()
				for i, cell in ipairs(behindCells) do
					local actions = cc.Sequence:create(
						cc.DelayTime:create(TARGETMOVETIME * 0.4),
						cc.EaseExponentialOut:create(
							cc.MoveBy:create(BEHINDMOVETIME, cc.p(-size.width, 0))
						)
					)
					cell:runAction(actions)
				end
				if fakeCell then
					local actions = cc.Sequence:create(
						cc.DelayTime:create(TARGETMOVETIME * 0.4),
						cc.EaseExponentialOut:create(
							cc.MoveBy:create(BEHINDMOVETIME, cc.p(-size.width, 0))
						),
						cc.CallFunc:create(function ()
							fakeCell:removeFromParent()
						end)
					)
					fakeCell:runAction(actions)
				end
			end))
		))
	table.insert(actions, action)

	local action = cc.CallFunc:create(function ()
		self._lockListView = false
		targetCell:setOpacity(255)
		self:_updateListView(self._selectTabIndex)
		self._mask:setVisible(false)
	end)
	table.insert(actions, action)
	targetCell:runAction(cc.Sequence:create(actions))
end

function AchievementView:_onEventUpdateAchievementInfo(eventId, message)
	self:_updateListView(self._selectTabIndex,true)
end

function AchievementView:_onEventGetAchievementInfo(eventId, message)
	self:_updateListView(self._selectTabIndex,true)
end

return AchievementView
