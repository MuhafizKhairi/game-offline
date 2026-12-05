local ViewBase = require("app.ui.ViewBase")
local ChaseMainView = class("ChaseMainView", ViewBase)
local SchedulerHelper = require ("app.utils.SchedulerHelper")
local TopBarStyleConst = require("app.const.TopBarStyleConst")
local RuleConst = require("app.const.RuleConst")
local UIHelper = require("yoka.utils.UIHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local RedPointHelper = require("app.data.RedPointHelper")
local FunctionConst = require("app.const.FunctionConst")
local ChaseIndexView = require("app.scene.view.chase.ChaseIndexView")
local ChaseResView = require("app.scene.view.chase.ChaseResView")
local ChaseFuncView = require("app.scene.view.chase.ChaseFuncView")

function ChaseMainView:ctor()
	self:_init()
	local resource = {
		file = Path.getCSB("ChaseMainView", "chase"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
            _btnTab1  = {
                events  = {{event = "touch", method = "_onBtnTabClick1"}}
            },
			_btnTab2  = {
				events  = {{event = "touch", method = "_onBtnTabClick2"}}
			},
			_btnTab3  = {
				events  = {{event = "touch", method = "_onBtnTabClick3"}}
			}
		}
	}
	self:setName("ChaseMainView")
	ChaseMainView.super.ctor(self, resource)
end

function ChaseMainView:_init()
	self._tabIndex = 1
	self._views = {}
end

function ChaseMainView:onCreate()
	self:_initUI()
end

function ChaseMainView:onEnter()
	self._topbarBase:updateUI(TopBarStyleConst.STYLE_CHASE)
	local funcLevelInfo = require("app.config.function_level").get(FunctionConst.FUNC_CHASE_REWARD)
	self._topbarBase:setTitle(funcLevelInfo.name)
	self._topbarBase:setTopbarHelp(RuleConst.RULE_CHASE)
	self._topbarBase:setBtnBackRes(Path.getOpenAct("btn_kfhd_close"))

	G_SignalManager:beginCache(self.__cname)
		G_SignalManager:add(SignalConst.EVENT_CHASE_CLICK_GO,handler(self,self._onEventChaseClickGo))
	G_SignalManager:endCache()
	self:_updateTab()
	self:_updateRedDot()
end

function ChaseMainView:onExit()
	G_SignalManager:removeCache(self.__cname)
	UIHelper.reloadLua("app.scene.view.chase.ChaseIndexView")
	UIHelper.reloadLua("app.scene.view.chase.ChaseResCell")
	UIHelper.reloadLua("app.scene.view.chase.ChaseResView")
	UIHelper.reloadLua("app.scene.view.chase.ChaseFuncView")
	UIHelper.reloadLua("app.scene.view.chase.ChaseMainView")
	UIHelper.reloadLua("app.scene.view.chase.init")
end

function ChaseMainView:onCleanup()
	G_EffectGfxMgr:clearSpriteFrames(self.__cname)
end

function ChaseMainView:_initUI()
	local width = 50
	if not Lang.isLangChinese() then
		width = 100
	end
	self._textTab1:setString(Lang.get("lang_chase_1"))
	self._textTab2:setString(Lang.get("lang_chase_2"))
	self._textTab3:setString(Lang.get("lang_chase_3"))
	if Lang.isLangChinese() then
		UIHelper.adaptLabelContent(self._textTab1, width, 90, nil, nil, nil, true)
		UIHelper.adaptLabelContent(self._textTab2, width, 90, nil, nil, nil, true)
		UIHelper.adaptLabelContent(self._textTab3, width, 90, nil, nil, nil, true)
	else
		UIHelper.adaptLabelContent(self._textTab1, width, 90, 20)
		UIHelper.adaptLabelContent(self._textTab2, width, 90, 20)
		UIHelper.adaptLabelContent(self._textTab3, width, 90, 20)
	end
end
-- 更新红点显示
function ChaseMainView:_updateRedDot()
	-- tab1 (资源找回) 红点：有可领取的奖励
	--local resRed = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_CHASE_REWARD, "resRP")
	--self._redPoint1:setVisible(resRed)

	-- tab2 (特权找回) 红点：有可购买体力/精力次数
	local resRed = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_CHASE_REWARD, "resRP")
	local privilegeRed = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_CHASE_REWARD, "privilegeRP")
	self._redPoint2:setVisible(resRed or privilegeRed)

	-- tab3 (玩法追赶) 红点：有未查看/新增的玩法名片
	local funcRed = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_CHASE_REWARD, "funcRP")
	self._redPoint3:setVisible(funcRed)
end

function ChaseMainView:_resetLeftTime()
    --local str = Lang.get("lang_pet_wish_left_time").." "..LuckyTowerDataHelper.getActivityEndStr()
    --self._textTime:setString(str)
end

function ChaseMainView:_updateTab()
	for i = 1, 3 do
		if i == self._tabIndex then
			self["_btnTab" .. i]:loadTextures(Path.getChaseImage("ChaseFuncView_12"), Path.getChaseImage("ChaseFuncView_12"), Path.getChaseImage("ChaseFuncView_12"))
			self["_textTab" .. i]:setColor(cc.c3b(0x9d,0x37,0x00))
		else
			self["_btnTab" .. i]:loadTextures(Path.getChaseImage("xxbt_btn_changtai"), Path.getChaseImage("xxbt_btn_changtai"), Path.getChaseImage("xxbt_btn_changtai"))
			self["_textTab" .. i]:setColor(cc.c3b(0xFF,0xF3,0xA4))
		end
	end
	for i = 1, 3 do
		if self._views[i] then
			self._views[i]:setVisible(false)
		end
	end
	if not self._views[self._tabIndex] then
		self._nodeNodeRight:setVisible(false)
		if self._tabIndex == 1 then
			local view = ChaseIndexView.new()
			self._subView:addChild(view)
			self._views[self._tabIndex] = view
		elseif self._tabIndex == 2 then
			local view = ChaseResView.new()
			self._subView:addChild(view)
			self._views[self._tabIndex] = view
		elseif self._tabIndex == 3 then
			local view = ChaseFuncView.new()
			self._subView:addChild(view)
			self._views[self._tabIndex] = view
		end
	end
	if self._views[self._tabIndex] then
		self._views[self._tabIndex]:setVisible(true)
	end
end

-------------------------------------------------------------------
-----------------------------回调-----------------------------------
-------------------------------------------------------------------

function ChaseMainView:_update(dt)
    --self:_resetLeftTime()

    --local currentTime = G_ServerTime:getTime()
    --if currentTime > G_UserData:getLuckyTower():getEndTime() then
        --if self._scheduleHandler then
            --SchedulerHelper.cancelSchedule(self._scheduleHandler)
            --self._scheduleHandler = nil
        --end
        --G_Prompt:showTip(Lang.get("lang_fish_over"), function() G_SceneManager:popScene() end) -- 活动结束
    --end
end

function ChaseMainView:_onBtnTabClick1(dt)
	self._tabIndex = 1
	self:_updateTab()
end

function ChaseMainView:_onBtnTabClick2(dt)
	self._tabIndex = 2
	self:_updateTab()
end

function ChaseMainView:_onBtnTabClick3(dt)
	self._tabIndex = 3
	self:_updateTab()
end

function ChaseMainView:_onEventChaseClickGo(e, index)
	self._tabIndex = index
	self:_updateTab()
end



return ChaseMainView