--
-- AUthor: JerryHe
-- Date: 2022-04-30
-- Desc: 绑定账号奖励
--

local UIHelper = require("yoka.utils.UIHelper")

local UserDataHelper = require("app.utils.UserDataHelper")

local PopupBase = require("app.ui.popup.PopupBase")
local PopupBindReward = class("PopupBindReward",PopupBase)

function PopupBindReward:ctor()
	UserDataHelper.bindRewardQuickDone = true
	self:_saveEnterToday()
	
	G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
	G_SignalManager:dispatch(SignalConst.EVENT_ENTER_BIND_REWARD)
	
	local resource = {
		file = Path.getCSB("PopupBindReward", "bind_reward"),
		binding = {}
	}
	PopupBindReward.super.ctor(self, resource,false,true)
end

function PopupBindReward:onCreate()
	if not Lang.isLangChinese() then
		self._imgFlag2:setVisible(false)
		self._imgFlag3:setVisible(false)
		UIHelper.adaptLabelContent(self._textTips1,302,66,20,cc.TEXT_ALIGNMENT_LEFT,cc.VERTICAL_TEXT_ALIGNMENT_TOP)
	else
		self._textTips1:setTextAreaSize(cc.size(302,66))
	end
	
	self._nodeCheckBox:setPositionX(self._panelBase:getContentSize().width * 0.5)
	
	self._btnClose:setTouchEnabled(true)
	self._btnClose:addClickEventListener(handler(self,self.close))
	UIHelper.attachBtnPressAction(self._btnClose)
	
	self._btnReward:setTouchEnabled(true)
	self._btnReward:addClickEventListener(handler(self,self._onClickReward))
	UIHelper.attachBtnPressAction(self._btnReward)

	self:_resetState()
	
	self._itemNoShow:setString(Lang.get("lang_today_not_prompt"))
	
	self._checkBox:addEventListener(handler(self, self._onBtnCheckBox))
	self._checkBox:setSelected(self:_isShowCheck())
	
	-- 多语言适配
	local width1 = self._checkBox:getContentSize().width
	local width2 = self._itemNoShow:getContentSize().width
	local totalWidth = width1 + width2 + 3
	self._checkBox:setPositionX(-totalWidth * 0.5 + width1 * 0.5)
	self._itemNoShow:setPositionX(self._checkBox:getPositionX() + width1 * 0.5 + 3)
	
	self._panelCheckBox:setContentSize(cc.size(totalWidth,60))
	self._panelCheckBox:addClickEventListener(handler(self,self._onClickCheck))
	
	UIHelper.adaptLabelContent3(self._textTips2,300,18)
	
	-- 初始化奖励
	self:_initReward()
end

function PopupBindReward:onEnter()
	self:_initListener()
end

function PopupBindReward:onExit()
	self:_removeListener()
end

function PopupBindReward:_resetState()
	if G_GameAgent:isExistLoginType() then
		self._textReward:setString(Lang.get("lang_territory_get_reward"))
	else
		self._textReward:setString(Lang.get("lang_bind_now"))
	end
end

function PopupBindReward:_initListener()
	G_NetworkManager:beginCache(self.__cname)
		G_NetworkManager:add(MessageIDConst.ID_S2C_BindAccountAward, handler(self, self._s2cBindAccountAward))
	G_NetworkManager:endCache()
	
	G_SignalManager:beginCache(self.__cname)
		G_SignalManager:add(SignalConst.EVENT_BIND_ACCOUNT_SUCCESS, handler(self,self._onEventBindAccountSuccess))
	G_SignalManager:endCache()	
end

function PopupBindReward:_removeListener()
	G_NetworkManager:removeCache(self.__cname)
	G_SignalManager:removeCache(self.__cname)
end

function PopupBindReward:_initReward()
	local dropId = G_Parameter:get("bound_award")
	
	local dropInfo = require("app.config.drop").get(dropId)
	
	for i = 1, 2 do
		local rewardType = dropInfo["type_"..i]
		local rewardValue = dropInfo["value_"..i]
		local rewardSize = dropInfo["size_"..i]
		self["_reward"..i]:initUI(rewardType,rewardValue,rewardSize)
	end
end

function PopupBindReward:openWithAction()
	self:open()
end

function PopupBindReward:closeWithAction()
	self:close()
end

function PopupBindReward:_onBtnCheckBox(sender)
	local isCheck = sender:isSelected()
	self._isCheck = isCheck
	
	self:_saveBindCheck()
end

function PopupBindReward:_onClickCheck()
	local isCheck = self._checkBox:isSelected()
	self._checkBox:setSelected(not isCheck)
	self._isCheck = isCheck
	
	self:_saveBindCheck()
end

function PopupBindReward:_onClickReward()
	if G_GameAgent:isExistLoginType() then
		G_NetworkManager:send(MessageIDConst.ID_C2S_BindAccountAward,{})
	elseif G_NativeAgent and G_NativeAgent.bindInCenter then
		G_NativeAgent:bindInCenter()
	else
		G_NetworkManager:send(MessageIDConst.ID_C2S_BindAccountAward,{})
	end
end

function PopupBindReward:_saveBindCheck()
	local history = G_StorageManager:loadUser("bind_reward_check")
	history = history or {}
	local data = os.date("*t",G_ServerTime:getTime())
	local str = data.year.."_"..data.month.."_"..data.day
	
	history[str] = self._isCheck
	G_StorageManager:saveWithUser("bind_reward_check",history)
end

function PopupBindReward:_saveEnterToday()
	local history = G_StorageManager:loadUser("bind_reward_enter_today")
	history = history or {}
	
	local data = os.date("*t",G_ServerTime:getTime())
	local str = data.year.."_"..data.month.."_"..data.day
	history[str] = true
	
	G_StorageManager:saveWithUser("bind_reward_enter_today",history)
end

function PopupBindReward:_isShowCheck()
	local UserDataHelper = require("app.utils.UserDataHelper")
	
	local isCheck = UserDataHelper.isBindRewardCheckCheckToday()
	print("PopupBindReward:_isShowCheck isCheck "..tostring(isCheck))
	return isCheck
end

function PopupBindReward:_s2cBindAccountAward(event,message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	
	G_UserData:getBase():setBind_ac_award(true)
	G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
	
	local function callback()
		self:close()
	end
	
	local awards = rawget(message,"awards") or {}
	local PopupGetRewards = require("app.ui.popup.PopupGetRewards").new(callback)
	PopupGetRewards:showRewards(awards)
end

function PopupBindReward:_onEventBindAccountSuccess(event)
	self:_resetState()
end

return PopupBindReward
