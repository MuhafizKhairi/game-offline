local ViewBase = require("app.ui.ViewBase")
local DrawCardView = class("DrawCardView", ViewBase)
local DrawCardCell = require("app.scene.view.drawCard.DrawCardCell")
local DrawTenEffect = require("app.scene.view.drawCard.DrawTenEffect")
local DrawOneEffect = require("app.scene.view.drawCard.DrawOneEffect")
local DrawNormalEffect = require("app.scene.view.drawCard.DrawNormalEffect")
local DrawBoxCell = require("app.scene.view.drawCard.DrawBoxCell")
local ParameterIDConst = require("app.const.ParameterIDConst")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local DataConst = require("app.const.DataConst")
local FunctionConst = require("app.const.FunctionConst")
local LogicCheckHelper = require("app.utils.LogicCheckHelper")
local DrawTabCell = require("app.scene.view.drawCard.DrawTabCell")
local DrawCardHelpr = require("app.scene.view.drawCard.DrawCardHelpr")
local DrawCardResourceInfo = require("app.scene.view.drawCard.DrawCardResourceInfo")
local RedPointHelper = require("app.data.RedPointHelper")
local TopBarStyleConst = require("app.const.TopBarStyleConst")
local ShopCheck = require("app.utils.logic.ShopCheck")
local Fragment = require("app.config.fragment")
local Hero = require("app.config.hero")
local UIHelper = require("yoka.utils.UIHelper")
local ScoringHelper = require("app.scene.view.scoring.ScoringHelper")
local OpenActHelper = require("app.scene.view.openAct.OpenActHelper")

local CriVideoHelper    = require("app.utils.CriVideoHelper")
local UserDataHelper = require("app.utils.UserDataHelper")
local OpenRankEnterNode = require("app.scene.view.openRank.OpenRankEnterNode")
local OpenRankConst = require("app.scene.view.openRank.OpenRankConst")
local TutorialBehaviorHelper = require("app.scene.view.tutorial.TutorialBehaviorHelper")
local FunctionCheck = require("app.utils.logic.FunctionCheck")
local UIActionHelper = require("app.utils.UIActionHelper")
local RuleText = require("app.config.rule_text")
local ShopFixHelper = require("app.scene.view.shopFix.ShopFixHelper")
local ShopConst = require("app.const.ShopConst")
local ActSprintBtn  = require("app.scene.view.actSprint.ActSprintBtn")

DrawCardView.ZORDER_EFFECT = 1000

DrawCardView.MONEY_DRAW_FREE = 1
DrawCardView.MONEY_DRAW_TOKEN = 2

DrawCardView.TYPE_NORMAL = 1 --普通招募
DrawCardView.TYPE_GOLD = 2 --高级招募

DrawCardView.GOLD_DRAW_FREE = 1
DrawCardView.GOLD_DRAW_TOKEN = 2
DrawCardView.GOLD_DRAW_GOLD = 3

local CONVERT_TIPS_RULE_TEXT_ID = 70 --智能转换说明rule_text表的id
local RED_TIPS_RULE_TEXT_ID_1 = 78 --智能转换说明rule_text表的id
local FAST_DRAW_TIPS_RULE_TEXT_ID = 121 --快速召唤
local TAB_NUM = 2
local TAB_INDEX_1 = 1 -- 普通招募
local TAB_INDEX_2 = 2 -- 鸿蒙招募
local RED_TIPS_RULE_TEXT_ID_2 = 651 -- 鸿蒙招募祈愿值说明

local GachaHelper = require("app.scene.view.gacha.GachaHelper")
local COST_ITEM = GachaHelper.getParameter("gacha_item") -- 鸿蒙招募抽卡道具
local special_limit = DrawCardHelpr.getParameter("special_limit")
local special_lucky = DrawCardHelpr.getParameter("special_lucky")
local special_use_limit = DrawCardHelpr.getParameter("special_use_limit")
local skip_limit = DrawCardHelpr.getParameter("skip_limit")

function DrawCardView:ctor(type, tabIndex)
	-- local isBanshu = tonumber(G_Parameter:get(ParameterIDConst.DRAW_BANSHU_OPEN))
	-- if isBanshu == 1 then
	-- 	self._isBanshu = true
	-- else
	-- 	self._isBanshu = false
	-- end

	--默认进入
	self._drawType = DrawCardView.TYPE_GOLD
	self._wikiFingerDt = 0
	self._enterTabIndex = tabIndex or TAB_INDEX_1

	local resource = {
		file = Path.getCSB(self.__cname, "drawCard"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
			_btnBook = {
				events = {{event = "touch", method = "_onBookClick"}}
			},
			_btnInfo = {
				events = {{event = "touch", method = "_onInfoClick"}}
			},
			_onceCall = {
				events = {{event = "touch", method = "_onGoldClick"}}
			},
			_tenceCall = {
				events = {{event = "touch", method = "_onGoldTenClick"}}
			},
			_btnPreview = {
				events = {{event = "touch", method = "_onPreViewClick"}}
			},
			_btnMourning = {
				events = {{event = "touch", method = "_onMourningClick"}}
			},
			_btnAction = {
				events = {{event = "touch", method = "_onActionClick"}}
			},
			_btnIsConvert = {
				events = {{event = "touch", method = "_onIsConvertClick"}}
			},
			_btnIsFastDraw= {
				events = {{event = "touch", method = "_onIsFastDrawClick"}}
			},
			_btnConvertTips= {
				events = {{event = "touch", method = "_onConvertTipsClick"}}
			},
			_btnFastDrawTip= {
				events = {{event = "touch", method = "_onFastDrawTipsClick"}}
			},
			_touchConvertTips= {
				events = {{event = "touch", method = "_onHideConvertTipsClick"}}
			},
			_touchFastDrawTips= {
				events = {{event = "touch", method = "_onHideFastDrawTipsClick"}}
			},
			_touchRedTips= {
				events = {{event = "touch", method = "_onHideRedTipsClick"}}
			},
			_btnRedTip= {
				events = {{event = "touch", method = "_onBtnRedTipClick"}}
			},
			_btnChange = {
				events = {{event = "touch", method = "_onBtnChangeClick"}}
			},
			_btnWiki = {
				events = {{event = "touch", method = "_onBtnWikiClick"}}
			},
			_btnFund = {
				events = {{event = "touch", method = "_onBtnFundClick"}}
			},
			_btnLevelHelp = {
				events = {{event = "touch", method = "_onBtnLevelHelpClick"}}
			},
			_btnRecruit1 = {
				events = {{event = "touch", method = "_onBtnRecruit1Click"}}
			},
			_btnRecruit5 = {
				events = {{event = "touch", method = "_onBtnRecruit5Click"}}
			},
			_comFrame1 = {
				events = {{event = "touch", method = "_onBtnComAdd1Click"}}
			},
			_comFrame2 = {
				events = {{event = "touch", method = "_onBtnComAdd2Click"}}
			},
			_btnShop = {
				events = {{event = "touch", method = "_onBtnShopClick"}}
			},
			_btnComLock = {
				events = {{event = "touch", method = "_onBtnComLockClick"}}
			}
		}
	}
	

	if G_StorageManager:loadUser("decruit_is_recycle") == nil then
		self._isRecycle = false
	else
		self._isRecycle = G_StorageManager:loadUser("decruit_is_recycle").isRecycle
	end
	
	if G_StorageManager:loadUser("is_fast_draw") == nil then
		self._isFastDraw = false
	else
		self._isFastDraw = G_StorageManager:loadUser("is_fast_draw").isFastDraw
	end

	self:setName(self.__cname)
	-- DrawCardView.super.ctor(self, resource, G_SceneIdConst.SCENE_ID_DRAW_CARD)
	DrawCardView.super.ctor(self, resource)
end

function DrawCardView:onCreate()
	self._isFirstEnter = true
	
	if G_UserData:getBase():isFantasy_server() then
		local FantasyHelper = require("app.scene.view.fantasyServer.FantasyHelper")
		self._wishOpen = FantasyHelper.getFantasyParameter("FS_WISH_LIST_EARLY")
	else
		self._wishOpen = G_Parameter:get("wish_open")
	end

	self._sprintBtn = ActSprintBtn.new(FunctionConst.FUNC_SPECIAL_DRAW)
	self._sprintNode:addChild(self._sprintBtn)

	self._wishs = {}
	self:_initRegularUI()
	self:_initView()
	self:_initTab()
	ScoringHelper.resetTriggerDrawCard()

	self._openRankEnterNode = OpenRankEnterNode.new(self._nodeOpenRank)
    local OpenRankConfigHelper = require("app.scene.view.openRank.OpenRankConfigHelper")
    local rankConfig = OpenRankConfigHelper.getConfig(OpenRankConst.TYPE_HERO_STAR)
    self._openRankEnterNode:setString(Lang.get("lang_openRank_19", {name = rankConfig.name}))
    self._nodeOpenRank:setVisible(self._openRankEnterNode:isShow(OpenRankConst.TYPE_HERO_STAR))
	
self:_initGachaBack()
end

function DrawCardView:_initRegularUI()
	self._topNode:updateUI(TopBarStyleConst.STYLE_DRAW_CARD)
	self._topNode:setTitle(Lang.get("explore_get_hero"))
    self._topNode:setHelpTouchCallBack(function ()
        local RuleConst = require("app.const.RuleConst")
		local ruleId = self._tabIndex == TAB_INDEX_1 and RuleConst.RULE_DRAW or RuleConst.RULE_DRAW_GACHA
        local popup = require("app.scene.view.drawCard.PopupRulePreview").new(ruleId)
        popup:openWithAction()
    end)
	require("yoka.utils.UIHelper").attachBtnPressAction(self._btnPreview)
	require("yoka.utils.UIHelper").attachBtnPressAction(self._btnMourning)
	UIHelper.attachBtnPressAction(self._btnRecruit1)
	UIHelper.attachBtnPressAction(self._btnRecruit5)
	UIHelper.attachBtnPressAction(self._btnFund)
	UIHelper.attachBtnPressAction(self._btnShop)
	self._textFund:setString(Lang.get("lang_draw_card_fund"))
    UIHelper.adaptLabelContent(self._textFund, 85, 40, 20)
	self._textShop:setString(Lang.get("guild_tab_4"))
    UIHelper.adaptLabelContent(self._textShop, 80, 40, 16)
end

function DrawCardView:_initView()
	self._drawCardRes1 = DrawCardResourceInfo.new(self._resource1)
	self._drawCardRes2 = DrawCardResourceInfo.new(self._resource2)
	self._nodeVideo:setScale(display.width / 1400)
	self._videoPlayer   = CriVideoHelper.createVideoHandler(self._nodeVideo,cc.p(0,0),nil)
	self._videoPlayer:stopVideo()
    self._videoPlayer:setVisible(false)
	self._nodeMid:setCascadeOpacityEnabled(true)
	self._touchPanel:addTouchEventListener(handler(self, self._onTouchEvent))
	self._textTitle1:setString(Lang.get("lang_recovery_tip_text"))
	self._textTitle2:setString(Lang.get("lang_recovery_tip_text"))
	self._txtDrawTouch:setString(Lang.get("lang_drawcard_touch_tip"))
	self._textConvertTitle:setString(Lang.get("lang_drawcard_is_convert_tip"))
	self._textFastDrawTitle:setString(Lang.get("lang_fast_drawcard"))
	UIHelper.adaptLabelContent(self._textConvertTitle,200,46,20,cc.TEXT_ALIGNMENT_LEFT)
	UIHelper.adaptLabelContent(self._textFastDrawTitle,200,46,20,cc.TEXT_ALIGNMENT_LEFT)
	self._btnConvertTips:setPositionX(
		self._textConvertTitle:getPositionX() + 
		self._textConvertTitle:getContentSize().width + 
		self._btnConvertTips:getContentSize().width / 2 + 3
	)
	self._btnFastDrawTip:setPositionX(
		self._textFastDrawTitle:getPositionX() +
		self._textFastDrawTitle:getContentSize().width +
		self._btnFastDrawTip:getContentSize().width / 2 + 3
	)
	UIHelper.adaptLabelContent3(self._textLimitTimes_1, 86)

	self._textWiki:setString(Lang.get("lang_battle_soul_handbook"))
	UIHelper.adaptLabelContent3(self._textWiki, 86)
	
	self._textConvertTips:setTextAreaSize(cc.size(340,0))
	self._textConvertTips:setString(RuleText.get(CONVERT_TIPS_RULE_TEXT_ID).text)
	
	local size = self._textConvertTips:getContentSize()
	
	self._imgConvertTipsDi:setContentSize(cc.size(size.width + 20,size.height + 20))
	self._textConvertTips:setPositionY(self._imgConvertTipsDi:getContentSize().height/2)
	self._textConvertTips:setPositionX(self._imgConvertTipsDi:getContentSize().width/2)
	self._textConvertTips:setPositionY(9.5)
	
	
	self._textFastDrawTips:setTextAreaSize(cc.size(340,0))
	self._textFastDrawTips:setString(RuleText.get(FAST_DRAW_TIPS_RULE_TEXT_ID).text)

	local size = self._textFastDrawTips:getContentSize()
	
	self._imgFastDrawDi:setContentSize(cc.size(size.width + 20,size.height + 20))
	self._textFastDrawTips:setPositionY(self._imgFastDrawDi:getContentSize().height/2)
	self._textFastDrawTips:setPositionX(self._imgFastDrawDi:getContentSize().width/2)
	self._textFastDrawTips:setPositionY(9.5)
	
	local recruit_parameter = require("app.config.recruit_parameter")
	self._moveLen = tonumber(recruit_parameter.get(1).content) / 10
	
	self._textLimitTimesTitle2:setString(Lang.get("lang_drawcard_red_hero"))

	self._textWish:setString(Lang.get("lang_draw_card_wish_title"))
	UIHelper.adaptLabelContent3(self._textWish, 78, 20, true)
	if Lang.lang == Lang.TH then
		self._textWish:setFontSize(11)
	end
	self._textWillBe:setString(Lang.get("lang_draw_card_wish_tip8"))
	UIHelper.adaptLabelContent3(self._textWillBe, 58, 14, true)

	--心愿单
	for i = 1, 3 do
		self["_imgAdd" .. i .. "_0"]:setVisible(false)
		UIActionHelper.playBlinkEffect(self["_imgAdd" .. i .. "_0"])
		self["_imgAdd" .. i]:addTouchEventListener(function (sender, state)
			if UIHelper.isClick(sender, state) then
				self:_onBtnChangeClick()
			end
		end)
	end

	self._nodeFantasy:setVisible(false)
	if G_TutorialManager:isDoingStep() and G_UserData:getBase():getLevel() <= 3 then
		self._nodeWish:setVisible(false)
	else
		self._nodeWish:setVisible(true)
		self:_resetFantasyInfo()
	end

	local wishs = G_UserData:getRecruitData():getWishs()
	if wishs then
		self:_onEventGetWishList(nil, wishs)
	end

	local isOpen = FunctionCheck.funcIsOpened(FunctionConst.FUNC_HAND_BOOK)
	local isDoneChapterNew = TutorialBehaviorHelper.isDoneOneChapterNew()
	self._btnWiki:setVisible(isOpen and isDoneChapterNew)
end

function DrawCardView:_initGachaBack()
	self._panelGachaBack:addClickEventListener(function ()
		local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
		WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_OPENACT_GACHABACK)
	end)
	local cfg = OpenActHelper.getAdminConfig(FunctionConst.FUNC_OPENACT_GACHABACK)
	self._textGachaBack:setString(cfg.name)
	UIHelper.adaptLabelContent(self._textGachaBack, 124, 34, 20, cc.TEXT_ALIGNMENT_CENTER, cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM, true)
	self._nodeGachaBack:setVisible(OpenActHelper.isGachaBackOpen())
	G_EffectGfxMgr:createUIPlayGfx(self._nodeEffectGacha, "effect_kelingqu_quan", nil, false, nil, self)
end

function DrawCardView:_updateGachaBack()
	local data = OpenActHelper.getGachaBackConfig()
	local num = G_UserData:getOpenAct():getGachaNum()
	local haveGet = false
	local cfg = data[#data].cfg
	for i, v in ipairs(data) do
		if num >= v.cfg.num then
			if v.isGet ~= true then
				haveGet = true
				cfg = v.cfg
				break
			end
		else
			cfg = v.cfg
			break
		end
	end

	local param = TypeConvertHelper.convert(cfg.type_1, cfg.value_1)
	self._gachaIcon:ignoreContentAdaptWithSize(true)
	-- self._gachaIcon:loadTexture(param.icon)
	self._textGachaNum:setString("")
	self._textGachaProcess:setString(num .. "/" .. cfg.num)
	self._textGachaProcess:setColor(Colors.getConfigColor(num >= cfg.num and "a8" or "a5"))
	self._imgGachaRedPoint:setVisible(haveGet)
	self._nodeEffectGacha:setVisible(haveGet)
end

function DrawCardView:_resetFantasyInfo()
	if not G_UserData:getBase():isFantasy_server() then
		self._nodeFantasy:setVisible(false)
		return
	end
	local nowCount = G_UserData:getRecruitData():getTotalDrawCountByType(self._drawType) or 0
	if nowCount >= self._wishOpen then
		self._nodeFantasy:setVisible(false)
		return
	end
	self._nodeFantasy:setVisible(true)
	
	self._textFantasy1:setString(Lang.get("lang_fantasy_title"))
	UIHelper.adaptLabelContent3(self._textFantasy1,100,18)
	local nowCount = G_UserData:getRecruitData():getTotalDrawCountByType(self._drawType) or 0
	
	self._textFantasy2:setString(Lang.get("lang_fantasy_draw_card_label",{num = self._wishOpen,str = nowCount.."/"..self._wishOpen}))
	UIHelper.adaptLabelContent3(self._textFantasy2,320,18)
	
	local width1 = self._textFantasy1:getContentSize().width
	if width1 >= 74 then
		self._imgFantasy1:setContentSize(cc.size(87 + width1 - 74,24))
		self._textFantasy1:setPositionX(4)
	end
	
	local width2 = self._textFantasy2:getContentSize().width
	if width2 >= 286 then
		self._imgFantasy2:setContentSize(cc.size(347 + width2 - 286,24))
		self._textFantasy2:setPositionX(180 - 173 + self._imgFantasy2:getContentSize().width * 0.5)
	else
		self._textFantasy2:setPositionX(180)
	end
	
	local totalWidth = self._imgFantasy1:getContentSize().width + self._imgFantasy2:getContentSize().width - 24
	self._imgFantasy1:setPositionX(-totalWidth * 0.5)
	self._imgFantasy2:setPositionX(-totalWidth * 0.5 + self._imgFantasy1:getContentSize().width - 24)
end

function DrawCardView:_updateFastDrawBtn()
	if self._tabIndex ~= TAB_INDEX_1 then
		return
	end

	local hasDrawCount = G_UserData:getRecruitData():getTotalDrawCount()
	local drawCountLimt = tonumber(G_Parameter:get("fast_recruit"))
	if hasDrawCount >= drawCountLimt then
		self._btnIsFastDraw:setVisible(true)
	else
		self._btnIsFastDraw:setVisible(false)
	end
	if not self._btnIsConvert:isVisible() then
		self._btnIsFastDraw:setPosition(self._btnIsConvert:getPosition())
	end
end

function DrawCardView:_initDrawCellTab()
	self._listViewLineup:setCallback(
		handler(self, self._onLeftIconClicked),
		handler(self, self._checkCanSelect),
		handler(self, self._checkCanSelect)
	)
	self._listViewLineup:setContentSize(cc.size(310, 400))
	--前置空格
	local iconBg = ccui.Layout:create()
	local iconBgSize = cc.size(310, 125)
	iconBg:setContentSize(iconBgSize)
	iconBg:setAnchorPoint(cc.p(0, 0))

	self._listViewLineup:pushBackCustomItem(iconBg)
	for i = 1, 2 do
		local icon = DrawTabCell.new(i, self._listViewLineup)
		self._listViewLineup:pushBackCustomItem(icon, true)
	end

	local index = self:_getFirstEnterIndex()
	self._listViewLineup:onItemSelect(index, true)
end

function DrawCardView:_getFirstEnterIndex()
	if self._drawType then
		return self._drawType
	end
	--useless need
	local index = 1
	--跳转至第一个可以足够资源招募的页签
	local value1 = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_NORMAL_COST1))
	local myCount = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_TOKEN)
	if value1 <= myCount then
		return index
	end

	local value2 = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_GOLD_COST1))
	local myCount2 = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_GOLD_TOKEN)
	if value2 <= myCount2 then
		index = 2
		return index
	end
	--lang_draw_card_times_limit_tip
	return index
end

function DrawCardView:_onLeftIconClicked(pos)
	if self._tabIndex ~= TAB_INDEX_1 then
		return
	end
	if pos == 3 then
		return
	end
	for i = 1, 2 do
		self["_imageBg" .. i]:setVisible(pos == i)
	end
	self._bg = self["_imageBg" .. pos]
	--更改招募类型
	self._drawType = pos
	--刷新资源显示
	if self._drawType == 1 then
		self._topNode:updateUI(TopBarStyleConst.STYLE_DRAW_CARD)
		local value1 = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_NORMAL_COST1))
		self._drawCardRes1:updateUI(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_TOKEN, value1)
		local value2 = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_NORMAL_COST10))
		self._drawCardRes2:updateUI(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_TOKEN, value2)
	elseif self._drawType == 2 then
		self._topNode:updateUI(TopBarStyleConst.STYLE_DRAW_CARD2)
		local value1 = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_GOLD_COST1))
		self._drawCardRes1:updateUI(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_GOLD_TOKEN, value1)
		local value2 = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_GOLD_COST10))
		self._drawCardRes2:updateUI(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_GOLD_TOKEN, value2)
	end

	local hasDrawCount = G_UserData:getRecruitData():getCountByType(self._drawType) or 0
	local totalCount = G_UserData:getRecruitData():getTotalCountByType(self._drawType) or 2000
	if hasDrawCount then
		self._textLimitTimes:setString(tostring(hasDrawCount) .. "/" .. tostring(totalCount))
		self._txtDrawTimesTip:setString(Lang.get("lang_draw_card_times_limit_tip",{times = G_UserData:getRecruitData():getNextHighColorHeroTimes(self._drawType) or 30}))

		local hitCount, redTotalCount = G_UserData:getRecruitData():getNextRedColorHeroTimes(self._drawType)
		hitCount = hitCount or 0
		local max = DrawCardHelpr.getNextRedColorHeroTimesMax() or redTotalCount or 400
		self._textLimitTimes2:setString(tostring(hitCount) .. "/" .. tostring(max))
		
		self:_adaptTxtBgSize()
	end
	self:_updateRedPoint()
	
	self:_resetPos()
end

function DrawCardView:_resetPos()
	
	local textSize1 = self._textTitle1:getContentSize()
	local resSize = self._drawCardRes1:getAllSize()
	self._resource1:setPositionX(textSize1.width+self._textTitle1:getPositionX()+self._drawCardRes1:getResSize().width+8)
	self._nodeCall1:setPositionX(self._onceCall:getContentSize().width/2- (textSize1.width+resSize.width)*0.5 )
	
	local textSize2 = self._textTitle2:getContentSize()
	local resSize2 = self._drawCardRes2:getAllSize()
	self._resource2:setPositionX(textSize2.width+self._textTitle2:getPositionX()+self._drawCardRes2:getResSize().width+8)
	self._nodeCall2:setPositionX(self._tenceCall:getContentSize().width/2- (textSize2.width+resSize2.width)*0.5 )
end

function DrawCardView:_checkCanSelect(pos)
	if pos == 3 then
		return false
	else
		return true
	end
end

function DrawCardView:onEnter()
	print("DrawCardView:onEnter---------------------->")
	self._panelDesign:stopAllActions()
	self._imageBlack:setVisible(false)
	self._panelDesign:setScale(1)
	self._hasClickedTen = false
	self._hasClickOnce = false
	self._imageCheckConvert:setVisible(self._isRecycle)
	self._imageCheckFastDraw:setVisible(self._isFastDraw)
	self._btnIsConvert:setVisible(self._tabIndex == TAB_INDEX_1 and DrawCardHelpr.isConvertRecycleOpen())
	
	-- --判断是否过期
	-- if G_UserData:getRecruitData():isExpired() == true then
	G_UserData:getRecruitData():c2sRecruitInfo()
	-- end
	G_SignalManager:beginCache(self.__cname)
	G_SignalManager:add(SignalConst.EVENT_RECRUIT_INFO, handler(self, self._onEventRecruitInfo))
	-- G_SignalManager:add(SignalConst.EVENT_BUY_ITEM, handler(self, self._buyNext))
	
	G_SignalManager:add(SignalConst.EVENT_RECRUIT_NORMAL, handler(self, self._onEventRecruitNormal))
	G_SignalManager:add(SignalConst.EVENT_RECRUIT_GOLD, handler(self, self._onEventRecruitGold))

	G_SignalManager:add(SignalConst.EVENT_RECRUIT_GOLD_TEN, handler(self, self._onEventRecruitGoldTen))

	G_SignalManager:add(SignalConst.EVENT_RECRUIT_POINT_GET, handler(self, self._onEventRecruitPointGet))
	
	G_SignalManager:add(SignalConst.EVENT_TOPBAR_PAUSE, handler(self, self._onEventTopBarPause))
	G_SignalManager:add(SignalConst.EVENT_TOPBAR_START, handler(self, self._onEventTopBarStart))

	G_SignalManager:add(SignalConst.EVENT_DRAW_CARD_GET_WISH_LIST, handler(self, self._onEventGetWishList))
	G_SignalManager:add(SignalConst.EVENT_DRAW_CARD_SET_WISH_SLOT, handler(self, self._onEventSetWishSlot))

	G_SignalManager:add(SignalConst.EVENT_SPECIAL_DRAW_DO, handler(self, self._onEventSpecialDrawDo))
	G_SignalManager:add(SignalConst.EVENT_SPECIAL_DRAW_INFO, handler(self, self._onEventSpecialDrawInfo))
	G_SignalManager:add(SignalConst.EVENT_SPECIAL_DRAW_SET_UP_HERO, handler(self, self._onEventSpecialDrawSetUpHero))
	G_SignalManager:add(SignalConst.EVENT_SPECIAL_DRAW_GET_REWARD, handler(self, self._onEventSpecialDrawGetReward))
	G_SignalManager:add(SignalConst.EVENT_SPRINT_INFO_NOTIFY, handler(self, self._onEventSprintInfoNotify))
	G_SignalManager:endCache()

	self._btnBook:updateUI(FunctionConst.FUNC_DRAW_CARD_HAND_BOOK)
	-- self._btnBook:addClickEventListenerEx(handler(self, self._onBookClick))

	-- self._btnRule:setIconAndString("btn_pass_explain_nml", Lang.get("recruit_rule"))
	-- self._btnRule:addClickEventListenerEx(handler(self, self._onRuleClick))

	self:_updateMourningState()
	self:_initDrawCellTab()
	self:_updateRedPoint()

	G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_ENTER_DRAW_CARD, self.__cname)
	
	self:_createSceneEffect()
	G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_GO_TUTORIAL)
	
	G_SignalManager:dispatch(SignalConst.EVENT_TOPBAR_START)
	ScoringHelper.checkTriggerDrawCard()
	
	self:_updateFastDrawBtn()
	self:_resetFantasyInfo()
	local AudioConst        = require("app.const.AudioConst")
	G_AudioManager:playMusicWithId(AudioConst.MUSIC_DRAWCARD, true)

	self:_updateGachaBack()

	self:scheduleUpdateWithPriorityLua(handler(self, self._update), 0)

	G_UserData:getRecruitData():c2sSpecialDrawInfo()
end

--神龛商店btn状态刷新
function DrawCardView:_updateMourningState()
	local limitNum = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_MOURNING_COUNT)) or 0
	local nowCount = G_UserData:getRecruitData():getTotalDrawCountByType(self._drawType) or 0
	-- print("*********** 已抽的次数 "..nowCount)
	local FunctionCheck = require("app.utils.logic.FunctionCheck")
	if FunctionCheck.funcIsShow(FunctionConst.FUNC_MOURNING_HALL) then
		self._btnMourning:setVisible(nowCount >= limitNum)
	else
		self._btnMourning:setVisible(false)
	end
	
end

function DrawCardView:_updateRedPoint()
	--页签
	self._listViewLineup:updateRedPoint()
	--content
	self._redShow = RedPointHelper.isModuleSubReach(FunctionConst.FUNC_DRAW_HERO, "pageRP", self._drawType)
	self._redPointTence:setVisible(self._redShow )

	local redWiki = RedPointHelper.isModuleReach(FunctionConst.FUNC_HAND_BOOK)
	self._redPointWiki:setVisible(redWiki)
end

function DrawCardView:onExit()
	print("DrawCardView:onExit")
	G_SignalManager:removeCache(self.__cname)

	self._listViewLineup:removeAllItems()
	self:unscheduleUpdate()
end

function DrawCardView:onCleanup()
	-- 不能在onExit移除，这里可以跳转其他场景
	G_EffectGfxMgr:clearSpriteFrames(self)
end

DrawCardView.BOX_NUM = 3

function DrawCardView:_refreshBoxState()
	-- local myPoint = G_UserData:getRecruitData():getRecruit_point()
	-- local state = G_UserData:getRecruitData():getRecruit_point_get()
	-- local box3Point = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_BOX3_POINT))
	-- self._myPoint:setString(myPoint)
	-- local boxStates = bit.tobits(state)
	-- for i = 1, DrawCardView.BOX_NUM do
	-- 	local box = self["_pointBox" .. i]
	-- 	if myPoint >= box:getBoxPoint() then
	-- 		if boxStates[i] and boxStates[i] == 1 then
	-- 			box:setBoxState(DrawBoxCell.STATE_EMPTY)
	-- 		else
	-- 			box:setBoxState(DrawBoxCell.STATE_OPEN)
	-- 		end
	-- 	else
	-- 		box:setBoxState(DrawBoxCell.STATE_NORMAL)
	-- 	end
	-- end
	self._textTips:setString(Lang.get("recruit_baodi_1", {count = G_UserData:getRecruitData():getGold_baodi_cnt()}))
end

function DrawCardView:_refreshMoneyCell()
	local recruitData = G_UserData:getRecruitData()
	local freeCount = recruitData:getNormal_cnt()
	local lastRecuritTime = recruitData:getNormal_free_time()
	local freeTime = lastRecuritTime + tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_TNTERVAL))
	local tblFreeCount = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_NORMAL_COUNT))
	if freeCount >= tblFreeCount then
		self._moneyDrawCell:setRedPointVisible(false)
		self._moneyDrawCell:setFreeVisible(false)
		self._moneyDrawCell:setResourceVisible(true)
		self._moneyDrawCell:setTextCountDown()
		self._moneyDrawType = DrawCardView.MONEY_DRAW_TOKEN
	elseif G_ServerTime:getTime() > freeTime then
		self._moneyDrawCell:setRedPointVisible(true)
		self._moneyDrawCell:setFreeVisible(true)
		self._moneyDrawCell:setResourceVisible(false)
		self._moneyDrawCell:setTextCountDown()
		self._moneyDrawType = DrawCardView.MONEY_DRAW_FREE
		self._moneyDrawCell:setTextCountDown(
			Lang.get("recruit_free_cnt", {count1 = tblFreeCount - freeCount, count2 = tblFreeCount})
		)
	else
		self._moneyDrawCell:setRedPointVisible(false)
		self._moneyDrawCell:setFreeVisible(false)
		self._moneyDrawCell:setResourceVisible(true)
		local timeDiff = freeTime - G_ServerTime:getTime()
		local timeString = G_ServerTime:_secondToString(timeDiff)
		self._moneyDrawCell:setTextCountDown(Lang.get("recruit_time_count_down", {count = timeString}))
		self._moneyDrawType = DrawCardView.MONEY_DRAW_TOKEN
	end
	local token = G_UserData:getItems():getItemNum(DataConst.ITEM_RECRUIT_TOKEN)
	if token > 0 then
		self._moneyDrawCell:setRedPointVisible(true)
	end
	if self._isBanshu then
		local leftCount = tonumber(G_Parameter:get(ParameterIDConst.DRAW_BANSHU_CNT)) - recruitData:getDaily_normal_cnt()
		local getMoney = tonumber(G_Parameter:get(ParameterIDConst.DRAW_NORMAL_GIVE))
		self._moneyDrawCell:refreshBanshuInfo(getMoney, leftCount, 1)
	end
end

function DrawCardView:_refreshGoldCell()
	if self._isBanshu then
		self._goldDrawCell:setRedPointVisible(false)
		self._goldDrawCell:setFreeVisible(false)
		self._goldDrawCell:setResourceVisible(true)
		self._goldDrawCell:updateResourceInfo(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_GOLD_TOKEN, 1)
		local leftCount =
			tonumber(G_Parameter:get(ParameterIDConst.DRAW_BANSHU_MONEY_CNT)) - G_UserData:getRecruitData():getDaily_gold_cnt()
		local getMoney = tonumber(G_Parameter:get(ParameterIDConst.DRAW_MONEY_GIVE))
		self._goldDrawCell:refreshBanshuInfo(getMoney, leftCount, 1)
		local token = G_UserData:getItems():getItemNum(DataConst.ITEM_RECRUIT_GOLD_TOKEN)
		if token > 0 then
			self._goldDrawType = DrawCardView.GOLD_DRAW_TOKEN
		else
			self._goldDrawType = DrawCardView.GOLD_DRAW_GOLD
		end
		if G_UserData:getRecruitData():getGold_baodi_cnt() == 1 then
			self._goldDrawCell:setTextCountDown(Lang.get("recruit_must_baodi"))
		else
			self._goldDrawCell:setTextCountDown(
				Lang.get("recruit_baodi_1", {count = G_UserData:getRecruitData():getGold_baodi_cnt()})
			)
		end
		return
	end
	local recruitData = G_UserData:getRecruitData()
	local token = G_UserData:getItems():getItemNum(DataConst.ITEM_RECRUIT_GOLD_TOKEN)
	if recruitData:getGold_cnt() == 0 then
		self._goldDrawCell:setRedPointVisible(true)
		self._goldDrawCell:setFreeVisible(true)
		self._goldDrawCell:setResourceVisible(false)
		self._goldDrawType = DrawCardView.GOLD_DRAW_FREE
	elseif token > 0 then
		self._goldDrawCell:setRedPointVisible(true)
		self._goldDrawCell:setFreeVisible(false)
		self._goldDrawCell:setResourceVisible(true)
		self._goldDrawCell:updateResourceInfo(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_GOLD_TOKEN, 1)
		self._goldDrawType = DrawCardView.GOLD_DRAW_TOKEN
	else
		self._goldDrawCell:setRedPointVisible(false)
		self._goldDrawCell:setFreeVisible(false)
		self._goldDrawCell:setResourceVisible(true)
		local value = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_GOLD_COST1))
		self._goldDrawCell:updateResourceInfo(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_DIAMOND, value)
		self._goldDrawType = DrawCardView.GOLD_DRAW_GOLD
	end
	-- if token > 0 then
	-- 	self._goldDrawCell:setRedPointVisible(true)
	-- end
	if recruitData:getGold_baodi_cnt() == 1 then
		self._goldDrawCell:setTextCountDown(Lang.get("recruit_must_baodi"))
	else
		self._goldDrawCell:setTextCountDown(Lang.get("recruit_baodi_1", {count = recruitData:getGold_baodi_cnt()}))
	end
end

function DrawCardView:_refreshGoldTenCell()
	if self._isBanshu then
		self._goldTenDrawCell:setRedPointVisible(false)
		self._goldTenDrawCell:setFreeVisible(false)
		self._goldTenDrawCell:setResourceVisible(true)
		self._goldTenDrawCell:updateResourceInfo(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_GOLD_TOKEN, 10)
		local leftCount =
			tonumber(G_Parameter:get(ParameterIDConst.DRAW_BANSHU_MONEY_CNT)) - G_UserData:getRecruitData():getDaily_gold_cnt()
		local tenCount = math.floor(leftCount / 10)
		local getMoney = tonumber(G_Parameter:get(ParameterIDConst.DRAW_MONEY_GIVE)) * 10
		self._goldTenDrawCell:refreshBanshuInfo(getMoney, tenCount, 10)
		local recruitData = G_UserData:getRecruitData()
		local count = recruitData:getGold_baodi_cnt()

		local next = 1
		if count > 10 then
			next = 2
		end
		local goldBaodiCnt = Lang.get("recruit_baodi_count")[next]
		self._goldTenDrawCell:setTextCountDown(Lang.get("recruit_baodi_10", {count = goldBaodiCnt}))
		return
	end
	local recruitData = G_UserData:getRecruitData()
	if recruitData:getGold_baodi_cnt() == 1 then
		self._goldTenDrawCell:setTextCountDown(Lang.get("recruit_must_baodi"))
	else
		self._goldTenDrawCell:setTextCountDown(Lang.get("recruit_baodi_1", {count = recruitData:getGold_baodi_cnt()}))
	end

	local token = G_UserData:getItems():getItemNum(DataConst.ITEM_RECRUIT_GOLD_TOKEN)
	if token >= 10 then
		self._goldTenDrawCell:setRedPointVisible(true)
		self._goldTenDrawCell:updateResourceInfo(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_GOLD_TOKEN, 10)
		self._goldDrawTenType = DrawCardView.GOLD_DRAW_TOKEN
	else
		self._goldTenDrawCell:setRedPointVisible(false)
		local value = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_GOLD_COST10))
		self._goldTenDrawCell:updateResourceInfo(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_DIAMOND, value)
		self._goldDrawTenType = DrawCardView.GOLD_DRAW_GOLD
	end
end

function DrawCardView:_onMoneyDrawClick()
	if self._moneyDrawType == DrawCardView.MONEY_DRAW_FREE then
		self:_saveHeroList()
		G_UserData:getRecruitData():c2sRecruitNormal(self._moneyDrawType)
	else
		if self._isBanshu then
			local leftCount =
				tonumber(G_Parameter:get(ParameterIDConst.DRAW_BANSHU_CNT)) - G_UserData:getRecruitData():getDaily_normal_cnt()
			if leftCount <= 0 then
				G_Prompt:showTip(Lang.get("recruit_no_count"))
				return
			end
		end
		local success = LogicCheckHelper.enoughValue(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_TOKEN, 1)
		if success then
			self:_saveHeroList()
			G_UserData:getRecruitData():c2sRecruitNormal(self._moneyDrawType)
		end
	end
end

function DrawCardView:_onGoldClick()
    if G_UserData:getBase():isNewGuide2() and not TutorialBehaviorHelper.isExtraPackageAssetFinish() then
        G_Prompt:showTip(Lang.get("lang_new_guide_label_1"))
        return 
    end
    
	if self._hasClickOnce then
		return
	end

	
	if self._drawType == DrawCardView.TYPE_NORMAL then -- 普通招募
		local recruitConfig = require("app.config.recruit").get(self._drawType)
		-- tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_NORMAL_COST1))
		local value1 = recruitConfig.cost_item_num
		local myCount = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, recruitConfig.cost_item_id)
		if value1 > myCount then
			--G_Prompt:showTip(Lang.get("recruit_no_tips"))
			-- local name = TypeConvertHelper.convert(TypeConvertHelper.TYPE_ITEM,  DataConst.ITEM_RECRUIT_TOKEN).name
			-- local PopupAlert =
			-- 	require("app.ui.popup.PopupAlert").new(
			-- 	Lang.get("recruit_choose_no_token", {name = name}),
			-- 	Lang.get("recruit_no_desc", {name = name}),
			-- 	function()
			-- 		self:_gotoShop()
			-- 	end
			-- )
			-- PopupAlert:openWithAction()
			local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
			WayFuncDataHelper.gotoWay(TypeConvertHelper.TYPE_ITEM, recruitConfig.cost_item_id)
			self._hasClickOnce = false
		else
			self:_doNormalRecruit(1)
		end
	elseif self._drawType == DrawCardView.TYPE_GOLD then
		if G_TutorialManager and G_TutorialManager:isDoingStep() then
			self._hasClickOnce = true
			self:doGoldRecruit(1)
			return
		end
		local recruitConfig = require("app.config.recruit").get(self._drawType)
		local value1 = recruitConfig.cost_item_num
		-- local value1 = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_GOLD_COST1))
		local myCount = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, recruitConfig.cost_item_id)
		local costFunc = function (autoBuys)
			self._hasClickOnce = true
			self:doGoldRecruit(1,autoBuys)
		end
		if not ShopCheck.tryToCostGoods(3101,1,costFunc) then
			self._hasClickOnce = false
		end
	end
end

function DrawCardView:_doNormalRecruit(times)
	--check资源是否足够
	self:_saveHeroList()
	--发协议做招募
	G_UserData:getRecruitData():c2sRecruitNormal(1, times)
end

function DrawCardView:doGoldRecruit(times,autoBuys)
	if times == 10 then
		self:_saveHeroList()
		G_SignalManager:dispatch(SignalConst.EVENT_TOPBAR_PAUSE)
		G_UserData:getRecruitData():c2sRecruitGoldTen(1,autoBuys,self._isRecycle)
	elseif times == 1 then
		self:_saveHeroList()
		G_UserData:getRecruitData():c2sRecruitGoldOne(1,autoBuys,self._isRecycle)
	end
end

function DrawCardView:_sendGoldDraw()
	--如果是版署版本，首先判断下次数
	if self._isBanshu then
		local leftCount =
			tonumber(G_Parameter:get(ParameterIDConst.DRAW_BANSHU_MONEY_CNT)) - G_UserData:getRecruitData():getDaily_gold_cnt()
		if leftCount <= 0 then
			G_Prompt:showTip(Lang.get("recruit_no_count"))
			return
		end
	end
	local needValue = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_GOLD_COST1))
	local success = LogicCheckHelper.enoughValue(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_DIAMOND, needValue)
	if success then
		self:_saveHeroList()
		G_UserData:getRecruitData():c2sRecruitGoldOne(self._goldDrawType)
	end
end

function DrawCardView:_onGoldTenClick()
    if G_UserData:getBase():isNewGuide2() and not TutorialBehaviorHelper.isExtraPackageAssetFinish() then
        G_Prompt:showTip(Lang.get("lang_new_guide_label_1"))
        return
    end
    
	if self._hasClickedTen then
		return
	end

	G_SignalManager:dispatch(SignalConst.EVENT_TOUCH_AIM_GUIDE)
	
	if self._drawType == DrawCardView.TYPE_NORMAL then -- 普通招募
		local recruitConfig = require("app.config.recruit").get(self._drawType)
		-- tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_NORMAL_COST1))
		local value1 = recruitConfig.cost10_item_num
		-- local value1 = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_NORMAL_COST10))
		local myCount = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, recruitConfig.cost_item_id)
		if value1 > myCount then
			-- 	local name = TypeConvertHelper.convert(TypeConvertHelper.TYPE_ITEM,  DataConst.ITEM_RECRUIT_TOKEN).name
			-- 	local PopupAlert =
			-- 		require("app.ui.popup.PopupAlert").new(
			-- 		Lang.get("recruit_choose_no_token", {name = name}),
			-- 		Lang.get("recruit_no_desc", {name = name}),
			-- 		function()
			-- 			self:_gotoShop()
			-- 		end
			-- 	)
			-- 	PopupAlert:openWithAction()
			-- G_Prompt:showTip(Lang.get("recruit_no_tips"))
			local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
			WayFuncDataHelper.gotoWay(TypeConvertHelper.TYPE_ITEM, recruitConfig.cost_item_id)
			self._hasClickedTen = false
		else
			self:_doNormalRecruit(10)
		end
	elseif self._drawType == DrawCardView.TYPE_GOLD then
		if G_TutorialManager and G_TutorialManager:isDoingStep() then
			self._hasClickedTen = true
			self:doGoldRecruit(10)
			return
		end
		local recruitConfig = require("app.config.recruit").get(self._drawType)
		-- tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_NORMAL_COST1))
		local value1 = recruitConfig.cost10_item_num
		local myCount = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, recruitConfig.cost_item_id)
		local costFunc = function (autoBuys)
			self._hasClickedTen = true
			self:doGoldRecruit(10,autoBuys)
		end
		if not ShopCheck.tryToCostGoods(3101,10,costFunc) then
			self._hasClickedTen = false
		end
	end
end

function DrawCardView:_onPreViewClick()
	local popupPreview = require("app.scene.view.drawCard.PopupRulePreview").new(self._drawType)
	popupPreview:openWithAction()
end

function DrawCardView:_createSceneEffect()
	self._nodeEffect:removeAllChildren()
	local EffectGfxNode = require("app.effect.EffectGfxNode")
	local function effectFunction(effect)
		return display.newNode()
	end
	local function eventFunction(event)
	end

	local effect = G_EffectGfxMgr:createUIPlayMovingGfx(self._nodeEffect, "moving_zhaomu_changjing", effectFunction, eventFunction, false, self)
end

function DrawCardView:_sendGoldTenDraw()
	if self._isBanshu then
		local leftCount =
			tonumber(G_Parameter:get(ParameterIDConst.DRAW_BANSHU_MONEY_CNT)) - G_UserData:getRecruitData():getDaily_gold_cnt()
		local leftTenCount = math.floor(leftCount / 10)
		if leftTenCount <= 0 then
			G_Prompt:showTip(Lang.get("recruit_no_count"))
			return
		end
	end
	local needValue = tonumber(G_Parameter:get(ParameterIDConst.RECRUIT_GOLD_COST10))
	local success = LogicCheckHelper.enoughValue(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_DIAMOND, needValue)
	if success then
		self:_saveHeroList()
		G_UserData:getRecruitData():c2sRecruitGoldTen(self._goldDrawTenType)
	end
end

function DrawCardView:_onEventRecruitInfo(eventName, message)
	if self._tabIndex == TAB_INDEX_1 then
		local hitCount, totalCount = G_UserData:getRecruitData():getNextRedColorHeroTimes(self._drawType)
		local max = DrawCardHelpr.getNextRedColorHeroTimesMax()
		self._textLimitTimes2:setString(hitCount .. "/" .. max)

		local hasDrawCount = G_UserData:getRecruitData():getCountByType(self._drawType)
		local totalCount2 = G_UserData:getRecruitData():getTotalCountByType(self._drawType)
		self._textLimitTimes:setString(hasDrawCount .. "/" .. totalCount2)
		self._txtDrawTimesTip:setString(Lang.get("lang_draw_card_times_limit_tip",{times = G_UserData:getRecruitData():getNextHighColorHeroTimes(self._drawType)}))
	else
		local lucky_count = G_UserData:getRecruitData():getSpecialDrawNum()
		self._textLimitTimes2:setString(lucky_count .. "/" .. special_lucky)

		local todayNum = G_UserData:getRecruitData():getSpecialDrawTodayNum()
		self._textLimitTimes:setString(todayNum .. "/" .. special_use_limit)
	end
	
	self:_adaptTxtBgSize()

	local nowCount = G_UserData:getRecruitData():getTotalDrawCountByType(self._drawType)
	if self._isFirstEnter and nowCount >= self._wishOpen then
		G_UserData:getRecruitData():c2sGetWishList()
	end
end

function DrawCardView:_adaptTxtBgSize()
	local size = self._imgNumTipBg:getContentSize()
	local width1 = self._textLimitTimes:getContentSize().width + self._textLimitTimesTitle:getContentSize().width
	local width2 = self._textLimitTimes2:getContentSize().width + self._textLimitTimesTitle2:getContentSize().width
	local width = math.max(width1, width2)
	size.width = width + 20
	self._imgNumTipBg:setContentSize(size)
	self._textLimitTimesTitle:setPositionX(self._imgNumTipBg:getPositionX() - size.width + 5)
	self._textLimitTimes:setPositionX(self._imgNumTipBg:getPositionX() - 5)
	UIHelper.adaptLabelContent3(self._txtDrawTimesTip, 532)
	
	local size = self._imgNumTipBg2:getContentSize()
	size.width = width + 20
	self._imgNumTipBg2:setContentSize(size)
	self._textLimitTimesTitle2:setPositionX(self._imgNumTipBg2:getPositionX() - size.width + 5)
	self._textLimitTimes2:setPositionX(self._imgNumTipBg2:getPositionX() - 5)
end

function DrawCardView:_onEventRecruitNormal(eventName, awards)
	-- local AudioConst = require("app.const.AudioConst")
	-- G_AudioManager:playSoundWithId(AudioConst.SOUND_DRAW_CARD1)
	-- local popupGetRewards = require("app.ui.popup.PopupGetRewards").new()
	local awards = self:_processAwards(awards)
	-- popupGetRewards:showRewards(awards, nil, true)
	self:_playShowOneEffect(awards)
	self:_updateFastDrawBtn()
	-- self:_refreshMoneyCell()
	-- self:_refreshBoxState()
	
	self._nodeFantasy:setVisible(false)
end

function DrawCardView:_onEventRecruitGold(eventName, awards)
	self._hasClickOnce = false
	if not awards then
		return
	end
	-- local AudioConst = require("app.const.AudioConst")
	-- G_AudioManager:playSoundWithId(AudioConst.SOUND_DRAW_CARD1)
	-- local popupGetRewards = require("app.ui.popup.PopupGetRewards").new()
	local awards = self:_processAwards(awards)
	-- popupGetRewards:showRewards(awards, nil, true)
	self:_playShowOneEffect(awards)
	self:_updateFastDrawBtn()
	-- self:_refreshGoldCell()
	-- self:_refreshGoldTenCell()
	-- self:_refreshBoxState()
	
	self._nodeFantasy:setVisible(false)
	
	if G_TutorialManager:isDoingStep() then
		-- 招募小空空完成，新剧情上报打点
		G_UserData:getBase():sendNewGuidePoint("draw_hero_2401")
        G_NativeAgent:guideEvent("110", "AT_NEW_DRAW_HERO_2401")--获得小空空
	end
end

function DrawCardView:_onEventRecruitGoldTen(eventName, awards)
	self._hasClickedTen = false
	if not awards then
		return
	end
	-- local popupGetRewards = require("app.ui.popup.PopupGetRewards").new()
	local awards = self:_processAwards(awards)
	-- popupGetRewards:showRewards(awards, nil, true)
	self:_playShowTenEffect(awards)
	self:_updateFastDrawBtn()
	-- self:_refreshGoldCell()
	-- self:_refreshGoldTenCell()
	-- self:_refreshBoxState()
	
	self._nodeFantasy:setVisible(false)
end

function DrawCardView:_boxTouch(sender)
	for i = 1, 3 do
		local box = self["_pointBox" .. i]
		if box == sender then
			local boxIndex = i
			local state = sender:getState()
			self:_openBox(boxIndex, state)
			break
		end
	end
end

function DrawCardView:_openBox(index, state)
	if state == DrawBoxCell.STATE_EMPTY then
		G_Prompt:showTip(Lang.get("recruit_already_get_hero"))
		return
	end
	local boxId = tonumber(G_Parameter:get(ParameterIDConst["RECRUIT_POINT_BOX_" .. index]))
	self._selectedBoxIndex = index
	local UIPopupHelper = require("app.utils.UIPopupHelper")
	local itemList = UIPopupHelper.getBoxItemList(boxId)
	local popupSelectRewardTab =
		require("app.ui.popup.PopupSelectRewardTab").new(
		Lang.get("recruit_point_box_title"),
		handler(self, self._getBoxReward)
	)
	popupSelectRewardTab:updateUI(itemList)
	popupSelectRewardTab:openWithAction()
	if state == DrawBoxCell.STATE_NORMAL then
		popupSelectRewardTab:setBtnEnabled(false)
	end
end

function DrawCardView:_getBoxReward(data)
	--检查背包
	local bagFull = LogicCheckHelper.isPackFull(TypeConvertHelper.TYPE_HERO)
	if bagFull then
		return
	end
	self:_saveHeroList()
	G_UserData:getRecruitData():c2sRecruitPointGet(self._selectedBoxIndex, data.boxId, data.index)
end

function DrawCardView:_onEventRecruitPointGet(eventName, awards)
	-- if awards and #awards > 0 then
	-- 	local PopupGetRewards = require("app.ui.popup.PopupGetRewards").new()
	-- 	PopupGetRewards:showRewards(awards)
	-- end
	-- self:_refreshBoxState()
end

function DrawCardView:_onBookClick()
	local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_HAND_BOOK)
end

-- function DrawCardView:_onRuleClick()
-- 	local PopupSystemAlert = require("app.ui.PopupSystemAlert")
-- 	local popupSystemAlert = PopupSystemAlert.new(Lang.get("recruit_rule"), Lang.get("recruit_rule_detal"))
-- 	popupSystemAlert:setCheckBoxVisible(false)
-- 	popupSystemAlert:openWithAction()
-- end

function DrawCardView:_onInfoClick()
	local popupInfo = require("app.scene.view.drawCard.PopupInfo").new()
	popupInfo:openWithAction()
end

function DrawCardView:_gotoShop()
	G_SceneManager:showScene("shop")
end

--because of server's,do translate
function DrawCardView:_processAwards(awards)
	local newAwards = {}
	for i, hero in ipairs(awards) do
		-- local unitData = G_UserData:getHero():getUnitDataWithBaseId(hero.value)
		local isOwned = false
		if self._heroIdSet[hero.value] then
			isOwned = true
		end
		if i > 1 then
			for j = 1, i - 1 do
				if awards[j].value == hero.value then
					isOwned = true
				end
			end
		end

		if not isOwned then
			local heroAward = {
				award = hero,
				isNew = true
			}
			table.insert(newAwards, heroAward)
		else
			local fragment = {
				award = hero,
				isNew = false
			}
			-- local heroCfg = Hero.get(hero.value)
			-- local fragCfg = Fragment.get(heroCfg.fragment_id)
			-- local fragment = {
			-- 	type = 7,
			-- 	value = heroCfg.fragment_id,
			-- 	size = fragCfg.fragment_num
			-- }
			table.insert(newAwards, fragment)
		end
	end
	return newAwards
end

function DrawCardView:_saveHeroList()
	self._heroIdSet = {}
	local heroList = G_UserData:getHero():getAllHeros()
	for _, v in pairs(heroList) do
		self._heroIdSet[v:getBase_id()] = true
	end
end

function DrawCardView:_onMourningClick()
	local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_MOURNING_HALL)
end

--测试动画
function DrawCardView:_onActionClick()
	-- G_SceneManager:showScene("drawCardMoving")
	local EffectGfxNode = require("app.effect.EffectGfxNode")
	local function effectFunction(effect)
		if string.find(effect, "effect_") then
			local subEffect = EffectGfxNode.new(effect)
			subEffect:setPrefixPath("ui_effect")
			subEffect:play()
			return subEffect
		end
	end

	local hongCallFunction
	hongCallFunction = function(event)
		if event == "finish" then
			local effect =
				G_EffectGfxMgr:createUIPlayMovingGfx(self._nodeShining, "moving_zhaomufazheng_4", effectFunction, nil, true,self)
		end
	end
	
end

function DrawCardView:_onIsConvertClick()
	self._isRecycle = not self._isRecycle
	self._imageCheckConvert:setVisible(self._isRecycle)
	
	G_StorageManager:saveWithUser("decruit_is_recycle", {isRecycle = self._isRecycle})
end

function DrawCardView:_onIsFastDrawClick()
	self._isFastDraw = not self._isFastDraw
	self._imageCheckFastDraw:setVisible(self._isFastDraw)
	
	G_StorageManager:saveWithUser("is_fast_draw", {isFastDraw = self._isFastDraw})
end

function DrawCardView:_onConvertTipsClick()
	self._touchConvertTips:setVisible(true)
end

function DrawCardView:_onFastDrawTipsClick()
	self._touchFastDrawTips:setVisible(true)
end

function DrawCardView:_onHideConvertTipsClick()
	self._touchConvertTips:setVisible(false)
end

function DrawCardView:_onHideFastDrawTipsClick()
	self._touchFastDrawTips:setVisible(false)
end

function DrawCardView:_onHideRedTipsClick()
	self._touchRedTips:setVisible(false)
end

function DrawCardView:_onBtnRedTipClick()
	self._touchRedTips:setVisible(true)
end

function DrawCardView:_onPanelTouch(sender, state)
	if state == ccui.TouchEventType.began then
		self._nodePos:setVisible(true)
		self._beganPos = cc.p(sender:getTouchBeganPosition())
		self:_updatetPos(self._beganPos)
		-- for i = 1, 5 do
		-- 	G_EffectGfxMgr:createUIPlayGfx(_nodeShining, "effect_chupin_bowen", nil, true)
		-- end
		G_EffectGfxMgr:createUIPlayGfx(self._nodeShining, "effect_chupin_bowen", nil, true,self)
	elseif state == ccui.TouchEventType.moved then
		logWarn("state == ccui.TouchEventType.moved")
		local endPos = cc.p(sender:getTouchMovePosition())
		-- local startPos = self._beganPos
		-- local drawNode = cc.DrawNode:create()
		-- local image = ccui.ImageView:create()
		-- image:loadTexture(Path.getGuildRes("guild_bar01"))
		-- image:setScale9Enabled(true)
		-- image:setAnchorPoint(0,0.5)
		-- local width = math.sqrt( (endPos.x - startPos.x)*(endPos.x - startPos.x) + (endPos.y - startPos.y)*(endPos.y - startPos.y) )
		-- -- print("width**** "..width)
		-- image:setContentSize(cc.size(width ,image:getContentSize().height))
		-- image:setPosition(endPos)

		-- local r = math.deg(math.atan(endPos.y - startPos.y,endPos.x - startPos.x))
		-- image:setRotation(-r)
		-- drawNode:drawLine(startPos,
		-- endPos, cc.c4f(1, 1, 1, 1))
		-- self._beganPos = endPos
		-- self._imageBlack:addChild(drawNode)

		-- endPos = self._streak1:convertToNodeSpace(endPos)
		-- self._streak1:setPosition(endPos)
		self:_updatetPos(endPos)
		self._nodeShining:setPosition(endPos)
	elseif state == ccui.TouchEventType.ended or state == ccui.TouchEventType.canceled then
		-- self._nodePos:setVisible(false)
		self._nodePos:runAction(cc.FadeOut:create(0.5))
	end
end

function DrawCardView:_updatetPos(pos1)
	pos1 = self._streak1:convertToNodeSpace(pos1)
	local x = pos1.x
	local y = pos1.y
	self._streak1:setPosition(cc.p(x, y))
	for i = 2, 6 do
		local cos = math.cos(2 * (i - 1) * math.pi / 6)
		local sin = math.sin(2 * (i - 1) * math.pi / 6)
		self["_streak" .. i]:setPosition(cc.p(x * cos - y * sin, x * sin + y * cos))
	end
end

function DrawCardView:_update(dt)
	self:_checkAimGuideShow()
	self._wikiFingerDt = self._wikiFingerDt + dt
	if self._wikiFingerDt >= G_Parameter:get("aim_guide_new2_draw_finger") then
		self._wikiFingerDt = 0
		self:_checkGuideWiki()
	end
end

function DrawCardView:_checkAimGuideShow()
	local aimTip = self._panelDesign:getChildByName("AimTip")
	if aimTip then
		aimTip:setVisible(self._topNode:isVisible())
	end
end

function DrawCardView:_checkGuideWiki()
	local myCount = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, DataConst.ITEM_RECRUIT_GOLD_TOKEN)
	local scene = G_SceneManager:getRunningScene()
    local nodeApear = ccui.Helper:seekNodeByName(scene, "AimGuideApertureNodeAttach")
	local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
	local isFinish = ChapterDataHelper.isChapterFinish(G_Parameter:get("aim_guide_new2_draw_finger_close"))
	if myCount < 10 and not isFinish and not nodeApear and self._topNode:isVisible() and self._btnWiki:isVisible() and self._redPointWiki:isVisible() then
		if self._wikiFinger == nil then
			local AimGuideAperture = require("app.scene.view.aimGuide.AimGuideAperture")
			local circleCfg = {
				shift_x = 0,
				shift_y = 50,
				finger_type = 0,
				finger_x = -50,
				finger_y = 50
			}
			self._wikiFinger = AimGuideAperture.new(self, circleCfg)
			self._wikiFinger:setTouchEffectVisible(false)
			self._wikiFinger:setPosition(cc.p(33.5, 33.5))
			self._wikiFinger:setName("wikiFinger")
			self._btnWiki:addChild(self._wikiFinger)
		end
	elseif self._wikiFinger then
		self._wikiFinger:removeFromParent()
		self._wikiFinger = nil
	end
end

function DrawCardView:_playShowOneEffect(awards)
	self._mask:setVisible(true)
	self._nodeRight:setVisible(false)
	self._nodeLeft:setVisible(false)
	self._nodeMid2:setVisible(false)
	self:_moveToStarrySky(awards)
	-- CriVideoHelper.playVideo(self._videoPlayer,"zhaomu1","movie/temp/",function ()
	-- 	self._videoPlayer:stopVideo()
	-- 	self._videoPlayer:setVisible(false)
	-- 	self._mask:setVisible(false)
	-- 	self._bgEffNode:removeAllChildren()
	-- 	self._bg:setVisible(true)
	-- 	-- self._bgNode:setVisible(false)
	-- 	-- self._bgNode:setPosition(cc.p(0,0))
	-- 	G_SceneManager:showScene("drawCardMoving", awards,true)
	-- end)
end

function DrawCardView:_playShowTenEffect(awards)
	self._mask:setVisible(true)
	self._nodeRight:setVisible(false)
	self._nodeLeft:setVisible(false)
	self._nodeMid2:setVisible(false)
	self:_moveToStarrySky(awards)
	-- CriVideoHelper.playVideo(self._videoPlayer,"zhaomu10","movie/temp/",function ()
	-- 	self._videoPlayer:stopVideo()
	-- 	self._videoPlayer:setVisible(false)
	-- 	self._mask:setVisible(false)
	-- 	self._bgEffNode:removeAllChildren()
	-- 	self._bg:setVisible(true)
	-- 	-- self._bgNode:setVisible(false)
	-- 	-- self._bgNode:setPosition(cc.p(0,0))
	-- 	G_SceneManager:showScene("drawCardMoving", awards,true)
	-- end)
end
function DrawCardView:_onTouchEvent(sender, state)
	if not self._needTouch then
		return
	end
    if state == ccui.TouchEventType.began then
        self._sPos = sender:getTouchBeganPosition()
		self._startTime = os.clock()
		self._mPos = sender:getTouchBeganPosition()
		return true
	elseif state == ccui.TouchEventType.moved then
		local pos = sender:getTouchMovePosition()
		local dis = cc.pGetDistance(pos,self._sPos)
		local movDis = cc.pGetDistance(pos,self._mPos)
        if dis >= self._moveLen * 10 then
			local time = os.clock() - self._startTime
            self:_showLeftStarBreakEff(time)
		elseif movDis >= self._moveLen then
			self:_showStarBreakEff()
			self._startTime = os.clock()
			self._mPos = pos
        end
	elseif state == ccui.TouchEventType.ended then
		local time = os.clock() - self._startTime
		self:_showLeftStarBreakEff(time)
	elseif state == ccui.TouchEventType.canceled then

	end
end

function DrawCardView:_initStarEff(awards)
	local posArr = {}
	if #awards == 1 then
		posArr[1] = cc.p(0,0)
	else

		local recruitPosCfg = require("app.config.recruit_xy")
		local count = recruitPosCfg.length()
		local cfgs = {}
		local chanceArr = {}
		local totalNum = 0

		for i = 1, count do
			local cfg = recruitPosCfg.indexOf(i)
			cfgs[i] = cfg
			totalNum = totalNum + cfg.chance
			chanceArr[i] = totalNum
		end

		local randomNum = math.random( 0,totalNum )
		local cfg = nil
		for i, chance in ipairs(chanceArr) do
			if chance >= randomNum then
				cfg = cfgs[i]
				break
			end
		end

		for i = 1, 10 do
			local str = cfg["xy_"..i]
			local arr = string.split(str,"|")
			local pos = cc.p(tonumber(arr[1]),tonumber(arr[2]))
			posArr[i] = pos
		end
	end

	local function _getParam(index)
		local item = awards[index].award
		local heroCfg = Hero.get(item.value)
		local fragCfg = nil
		local hid = item.value
		if not heroCfg then
			fragCfg = Fragment.get(item.value)
			hid = fragCfg.comp_value
			heroCfg = Hero.get(hid)--
		else
			fragCfg = Fragment.get(heroCfg.fragment_id)
		end

		local fragNum = 0
		local recycleNum = 0
		if item.recycleState == 1 then
			recycleNum = fragCfg.recycle_size * fragCfg.fragment_num
		else
			fragNum = awards[index].isNew and 0 or fragCfg.fragment_num
		end

		local param = {
			isNew = awards[index].isNew,
			heroId = hid,
			fragNum = fragNum,
			color = heroCfg.color,
			recycleNum = recycleNum
		}
		return param
	end

	--getNode
	local colorNames = {[3]= "blue",[4]="purple",[5]="yellow",[6]="red"}
	self._nodeInfos = {}
	for i, pos in ipairs(posArr) do
		local lastPos = posArr[i-1]
		local award = awards[i]
		local param = _getParam(i)
		local nodeInfo = {play = false}

		if lastPos then
			local disPos = cc.pMul(cc.pSub(pos,lastPos),0.5)
			local rotaion = (cc.pToAngleSelf(disPos) / 3.14) * 180--
			local LinePos = cc.pAdd(lastPos,disPos)
			local lineSize = cc.size(320,80)
			local distance = cc.pGetDistance(lastPos,pos)
			local lineScaleX = distance / lineSize.width
			--normal line
			local node = G_EffectGfxMgr:createUIPlayGfx(self._starEffNode, "effect_zhaomuxin_xian",nil,nil,nil,self)
			node:setPosition(LinePos)
			node:setScaleX(lineScaleX)
			node:setRotation(-rotaion)
			nodeInfo.normalLine = node

			--actline
			local node = G_EffectGfxMgr:createUIPlayGfx(self._starEffNode, "effect_zhaomuxin_xianblue",nil,nil,nil,self)
			node:setPosition(LinePos)
			node:setScaleX(lineScaleX)
			node:setRotation(-rotaion)
			node:setVisible(false)
			nodeInfo.actLine = node
		end

		--normal
		local node = G_EffectGfxMgr:createUIPlayGfx(self._starEffNode, "effect_zhaomuxin_chushi",nil,nil,nil,self)
		node:setPosition(pos)
		nodeInfo.normal = node

		--act
		local node = G_EffectGfxMgr:createUIPlayGfx(self._starEffNode, "effect_zhaomuxin_"..colorNames[param.color],nil,nil,nil,self)
		node:setPosition(pos)
		node:setVisible(false)
		nodeInfo.act = node
		nodeInfo.color = param.color

		--actBreak
		local node = G_EffectGfxMgr:createUIPlayGfx(self._starEffNode, "effect_zhaomuxin_"..colorNames[param.color].."bao",function ()
			if not nodeInfo.play then
				return
			end
			self:_showStarBreakEffEnd(i)
		end,nil,nil,self)
		node:setPosition(pos)
		node:setVisible(false)
		nodeInfo.actBreak = node

		--finishBreak
		local node = G_EffectGfxMgr:createUIPlayGfx(self._starEffNode, "effect_zhaomuxin_"..colorNames[param.color].."dabao",nil,nil,nil,self)
		node:setPosition(pos)
		node:setVisible(false)
		nodeInfo.finishBreak = node
		table.insert(self._nodeInfos,nodeInfo)
	end
end

function DrawCardView:_moveToStarrySky(awards)
	self._touchPanel:setVisible(false)
	self._topNode:setVisible(false)
	local moveTime = 0.8
	if self._isFastDraw then
		moveTime = moveTime / 2
	end
	local x = self._nodeMid:getPositionX()
	local move = cc.MoveTo:create(moveTime, cc.p(x,-160))
	self._nodeMid:runAction(move)
	self:_initStarEff(awards)
	self._starEffNode:setOpacity(0)
	local fade = cc.FadeIn:create(moveTime)
	local calFunc = cc.CallFunc:create(function ()
		G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_WAIT_ENTER_DRAWCARD_MOVING)
		self._needTouch = true
		self._actStarIdx = 0
		self._touchPanel:setVisible(true)
		local fadein = cc.FadeIn:create(1)
		local fadeout = cc.FadeOut:create(1)
		local seq = cc.Sequence:create(fadein,fadeout)
		local repeatAction = cc.RepeatForever:create(seq)
		self._txtDrawTouch:runAction(repeatAction)
			
			if self._isFastDraw then
				self:_showLeftStarBreakEff(0.01, true)
			end
	end)
	local seq = cc.Sequence:create(fade, calFunc)
	self._starEffNode:runAction(seq)
	self._drawAwards = awards

	self._txtDrawTouch:setOpacity(0)
	
	G_AudioManager:playDrawcardMoveSky()
	-- local fade = cc.FadeIn:create(moveTime)
	-- local calFunc = cc.CallFunc:create(function ()
		
	-- end)
	-- local seq = cc.Sequence:create(fade, calFunc)
	-- self._txtDrawTouch:runAction(seq)
end

function DrawCardView:_showLeftStarBreakEff(time, isFast)
	local leftCount = #self._nodeInfos - self._actStarIdx
	if self._autoShow and leftCount < 1 then
		return
	end
	time = math.max(0.00001,time)
	self._autoShow = true
	local recruit_parameter = require("app.config.recruit_parameter")
	if leftCount == #self._nodeInfos then
		if isFast then
			self._showTime = 1/30
		else
			self._showTime = 1/30 * 5
		end
	else
		self._showTime = time / leftCount
	end
	self:_showNext()
end

function DrawCardView:_showNext()
	if self._actStarIdx == #self._nodeInfos then
		return
	end
	self:_showStarBreakEff()
	local seq = cc.Sequence:create(
			cc.DelayTime:create(self._showTime),
			cc.CallFunc:create(function ()
				self:_showNext()
			end)
		)
	self:runAction(seq)
end

function DrawCardView:_showStarBreakEff()
	local idx = self._actStarIdx + 1
	if idx > #self._nodeInfos then
		return
	end
	local nodeInfo = self._nodeInfos[idx]
	nodeInfo.play = true
	G_AudioManager:playDrawcardStar(nodeInfo.color)
	local delayTime = 0
	if nodeInfo.actLine then
		nodeInfo.actLine:setVisible(true)
		nodeInfo.actLine:play()
		delayTime = 0.025	
	end
	local function actBreak()
		nodeInfo.actBreak:setVisible(true)
		nodeInfo.actBreak:play()

		local seq = cc.Sequence:create(
			cc.DelayTime:create(0.15),
			cc.CallFunc:create(function ()
				nodeInfo.act:setVisible(true)
				nodeInfo.act:play()
			end)
		)
		self:runAction(seq)
	end
	if delayTime > 0 then
		local seq = cc.Sequence:create(
			cc.DelayTime:create(delayTime),
			cc.CallFunc:create(function ()
				actBreak()
			end)
		)
		self:runAction(seq)
	else
		actBreak()
	end
	if idx == #self._nodeInfos then
		self._starBreakEndFunc = function (idx)
			if idx == #self._nodeInfos then
				self:_showLightBreakEff()
			end
		end
	end
	self._actStarIdx = idx
end

function DrawCardView:_showStarBreakEffEnd(idx)
	if self._starBreakEndFunc then
		self._starBreakEndFunc(idx)
	end
end

function DrawCardView:_showLightBreakEff()
	self:stopAllActions()
	G_AudioManager:playDrawcardJump2Show()
	self._starBreakEndFunc = nil
	self._needTouch = false
	self._autoShow = false
	self._touchPanel:setVisible(false)
	for i, nodeInfo in ipairs(self._nodeInfos) do
		nodeInfo.finishBreak:setVisible(true)
		nodeInfo.finishBreak:play()
	end
	self._lightPanel:setOpacity(0)
	self._lightPanel:setVisible(true)
	local time = 0.3
	local fade = cc.FadeIn:create(time)
	local calFunc = cc.CallFunc:create(function ()
		self._mask:setVisible(false)
		self._nodeMid:setPositionY(320)
		self._bg:setVisible(true)
		self._starEffNode:removeAllChildren()
		self._lightPanel:setVisible(false)
		self._touchPanel:setVisible(false)
		self._nodeRight:setVisible(true)
		self._nodeLeft:setVisible(true)
		self._topNode:setVisible(true)
		self._txtDrawTouch:stopAllActions()
		self._txtDrawTouch:setOpacity(0)
		self._nodeMid2:setVisible(true)
		
		if #self._drawAwards > 1 and self._isFastDraw then
			local newHeroList = {}
			local param = {}
			for i = 1, 10 do
				if self._drawAwards[i].isNew then
					table.insert(newHeroList, self._drawAwards[i])
				end
				param[i] = self:_getParam(i)
			end
			if #newHeroList > 0 then
				--有新将
				G_SceneManager:showScene("drawCardMoving", newHeroList, true, self._drawAwards)	
			else
				--没有新将
				G_SceneManager:showScene("drawCardResult", param)
			end
		else
			G_SceneManager:showScene("drawCardMoving", self._drawAwards, true, self._drawAwards, self._isFastDraw)	
		end

		
		local nowCount = G_UserData:getRecruitData():getTotalDrawCountByType(self._drawType)
		if nowCount >= self._wishOpen then
			if self._isFirstEnter then
				G_UserData:getRecruitData():c2sGetWishList()
			else
				self:_refreshWish()
			end
		end
	end)
	local seq = cc.Sequence:create(fade, calFunc)
	self._lightPanel:runAction(seq)
end


function DrawCardView:_getParam(index)
	if not self._drawAwards[index] then
		return nil
	end
	local isDrawTen = #self._drawAwards == 10
	local item = self._drawAwards[index].award
	local heroCfg = Hero.get(item.value)
	local fragCfg = nil
	local hid = item.value
	if not heroCfg then
		fragCfg = Fragment.get(item.value)
		hid = fragCfg.comp_value
		heroCfg = Hero.get(hid)--
	else
		fragCfg = Fragment.get(heroCfg.fragment_id)
	end

	local fragNum = 0
	local recycleNum = 0

	if item.recycleState == 1 then
		recycleNum = fragCfg.recycle_size*fragCfg.fragment_num
	else
		fragNum = self._drawAwards[index].isNew and 0 or fragCfg.fragment_num
	end

	local param = {
		isNew = self._drawAwards[index].isNew,
		heroId = hid,
		fragNum = fragNum,
		isDrawTen = isDrawTen,
		color = heroCfg.color,
		recycleNum = recycleNum,
		recycleState = item.recycleState
	}
	return param
end


function DrawCardView:showOrHideUI(show)  -- 引导时函数
	self._nodeBtnPreview:setVisible(show)
	self._nodeRight:setVisible(show)
	self._nodeLeft:setVisible(show)
	self._topNode:setItemListVisible(show)
	if show then 
		self._topNode:updateUI(TopBarStyleConst.STYLE_DRAW_CARD2)
	end
end

function DrawCardView:_onEventTopBarPause()
	self._topNode:pauseUpdate()
end

function DrawCardView:_onEventTopBarStart()
	self._topNode:resumeUpdate()
end

function DrawCardView:_onBtnChangeClick()
	local nowCount = G_UserData:getRecruitData():getTotalDrawCountByType(self._drawType)
	if nowCount < self._wishOpen then
		G_Prompt:showTip(Lang.get("lang_draw_card_wish_tip6", {count = self._wishOpen, rest = self._wishOpen - nowCount}))
	else
		require("app.scene.view.drawCard.PopupDrawWish").new(self._wishs):open()
	end
end

function DrawCardView:_onBtnWikiClick()
	if G_UserData:getBase():isNewGuide2() and not TutorialBehaviorHelper.isExtraPackageAssetFinish() then
		TutorialBehaviorHelper.showPopupDownload()
		return
	end
	if self._wikiFinger then
		self._wikiFinger:removeFromParent()
		self._wikiFinger = nil
		self._wikiFingerDt = 0
	end
	local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
	WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_HAND_BOOK)
end

function DrawCardView:_refreshWish()
	local nowCount = G_UserData:getRecruitData():getTotalDrawCountByType(self._drawType)
	for i = 1, 3 do
		self["_imgAdd" .. i .. "_0"]:setVisible(nowCount >= self._wishOpen)
		self["_item" .. i]:unInitUI()
		if self._wishs[i] and self._wishs[i].hero_id > 0 then
			self["_item" .. i]:initUI(TypeConvertHelper.TYPE_HERO, self._wishs[i].hero_id, 1)
			self["_imgGou" .. i]:setVisible(self._wishs[i].is_finish)
			self["_item" .. i]:setIconDark(self._wishs[i].is_finish)
		end
	end
	self._imgWillBe:setVisible(false)--self._wishs[3] and self._wishs[3].hero_id > 0 and self._wishs[3].weight == 100000)
end

function DrawCardView:_onEventGetWishList(e, wishs)
	self._wishs = wishs
	if self._isFirstEnter then
		self._isFirstEnter = false
		self:_refreshWish()
	end
end

function DrawCardView:_onEventSetWishSlot(e, wishSlot)
	for _, v in ipairs(wishSlot) do
		self["_item" .. 3]:unInitUI()
		if v.Value > 0 then
			self._wishs[v.Key].hero_id = v.Value
			self["_item" .. v.Key]:initUI(TypeConvertHelper.TYPE_HERO, v.Value, 1)
		end
	end
	self:_refreshWish()
end

function DrawCardView:_onEventSpecialDrawDo(e, awards)
	local heros = {}
	local newAwards = {}
	local parma = TypeConvertHelper.convert(TypeConvertHelper.TYPE_RESOURCE, 38)
	local extAward = {type = TypeConvertHelper.TYPE_RESOURCE, value = 38, size = 0, icon = parma.icon} -- 鸿蒙缘单独处理
    for _, v in ipairs(awards) do
        if v.type == TypeConvertHelper.TYPE_HERO then
            table.insert(heros, {type = v.type, value = v.value, size = 1, recycleState = 0})
        end
		if v.type == extAward.type and v.value == extAward.value then
			extAward.size = extAward.size + v.size
		else
			table.insert(newAwards, v)
		end
    end
    if #heros > 0 then
        self._drawAwards = self:_processAwards(heros)
    else
        self._drawAwards = {}
    end

	if self._cbJumpAnimi:isSelected() then
		self:_showSpecialDrawAwards(newAwards, extAward)
	else
		self._nodeVideo:setVisible(true)
		CriVideoHelper.playVideo(self._videoPlayer, "gacha_new_hero", "movie/", function ()
			self:_showSpecialDrawAwards(newAwards, extAward)
		end)
	end
end

function DrawCardView:_onEventSpecialDrawInfo(e)
	self:_updateLevelInfo()

	G_UserData:getSprint():c2sHarmonyDrawSprintInfo()
end

function DrawCardView:_onEventSpecialDrawSetUpHero(e)
	self:_updateUpHeros()
end

function DrawCardView:_onEventSpecialDrawGetReward(e, awards)
	local popup = require("app.ui.popup.PopupGetRewards").new()
	popup:showRewards(awards)
	self:_updateTimesReward()
end

function DrawCardView:_initTab()
	for i = 1, TAB_NUM do
		self["_btnTab" .. i]:addClickEventListener(function ()
			self:_clickTab(i)
		end)
	end
	self:_clickTab(self._enterTabIndex)

	self._panelReward:addClickEventListener(handler(self, self._showRewardTips))
	UIActionHelper.playBlinkEffect(self._btnComAdd1)
	UIActionHelper.playBlinkEffect(self._btnComAdd2)
	self._cbJumpAnimi:addEventListener(handler(self, self._onCheckJumpAnimiClick))
	local isChecked = false
	if G_StorageManager:loadUser("is_jump_animi") then
		isChecked = G_StorageManager:loadUser("is_jump_animi").isJumpAnimi
	end
	self._cbJumpAnimi:setSelected(isChecked)
	self._textScoreTip:setString(Lang.get("lang_draw_card_label_8"))
	self._textScoreTip:setPositionX((self._textScoreTip:getContentSize().width - 32) / 2)
	self._imgScore:setPositionX((self._textScoreTip:getContentSize().width - 32) / 2)
	self._specialDrawRes1 = DrawCardResourceInfo.new(self._specialRes1)
	self._specialDrawRes2 = DrawCardResourceInfo.new(self._specialRes2)
	self._specialDrawRes1:updateUI(TypeConvertHelper.TYPE_ITEM, COST_ITEM, 1)
	self._specialDrawRes2:updateUI(TypeConvertHelper.TYPE_ITEM, COST_ITEM, 5)
	self._textRes1:setString(Lang.get("lang_recovery_tip_text"))
	self._textRes2:setString(Lang.get("lang_recovery_tip_text"))
	self._textJumpAnimi:setString(Lang.get("lang_tour_jump_anim"))

    -- 创建扇形进度条
	self._rewardBar = cc.ProgressTimer:create(cc.Sprite:create(Path.getDrawCardRes("yh/recruit_bar_02b")))
	self._rewardBar:setType(cc.PROGRESS_TIMER_TYPE_RADIAL)
	self._rewardBar:setPercentage(0)
	self._rewardBar:setPosition(cc.p(0, 0))
	self._nodeRewardBar:addChild(self._rewardBar)

	self._imgSpecialTip2:ignoreContentAdaptWithSize(true)

	self:_updateLevelInfo()

	G_EffectGfxMgr:createUIPlayMovingGfx(self._nodeSpecialEffect, "moving_xinzhaomuchangjing", nil, nil, false, self, true)
end

function DrawCardView:_onCheckJumpAnimiClick()
	G_StorageManager:saveWithUser("is_jump_animi", {isJumpAnimi = self._cbJumpAnimi:isSelected()})
end

function DrawCardView:_showRewardTips()
	local times = G_UserData:getRecruitData():getWeekCnt()
	local rewardCfg, canAward = DrawCardHelpr.getCurDrawReward(times)
	if canAward then
		G_UserData:getRecruitData():c2sDrawRewardGet(rewardCfg.times)
	else
		local pos = self._panelReward:convertToWorldSpace(cc.p(0, -15))
		require("app.scene.view.drawCard.PopupDrawCardRewardTips").new(pos):open()
	end
end

function DrawCardView:_updateRedTips()
	local ruleIds = {RED_TIPS_RULE_TEXT_ID_1, RED_TIPS_RULE_TEXT_ID_2}
	local text = RuleText.get(ruleIds[self._tabIndex]).text
	if self._tabIndex == TAB_INDEX_2 then
		local hidden_max = G_UserData:getRecruitData():getHidden_max()
		local pity_count = G_UserData:getRecruitData():getPity_count()
		text = string.gsub(text, "#guarantee_num#", pity_count .. "/" .. hidden_max)
	end

	self._imgRedTipsDi:removeAllChildren()
	local richText = UIHelper.createAdaptRichTextWithString(text, 18, 340, nil, {defaultColor = Colors.getConfigColor("a4"), defaultSize = 18})
	richText:setHorizontalAlignment(cc.TEXT_ALIGNMENT_LEFT)
	richText:setAnchorPoint(cc.p(0, 1))
	local size = richText:getVirtualRendererSize()
	self._imgRedTipsDi:setContentSize(cc.size(size.width + 20, size.height + 20))
	self._imgRedTipsDi:addChild(richText)
	richText:setPosition(10, self._imgRedTipsDi:getContentSize().height - 10)

	local worldPosition = self._btnRedTip:getParent():convertToWorldSpace(cc.p(self._btnRedTip:getPosition()))
	local newPos = self._touchRedTips:convertToNodeSpace(cc.p(worldPosition))
	self._imgRedTipsDi:setPositionX(newPos.x)
end

function DrawCardView:_clickTab(index)
	if self["_imgLock" .. index]:isVisible() then
		G_Prompt:showTip(Lang.get("lang_draw_card_label_7", {level = special_limit}))
	else
		if self._tabIndex == index then
			return
		end
		for i = 1, TAB_NUM do
			self["_btnTabSelect" .. i]:setVisible(i == index)
		end
		if index == TAB_INDEX_1 then
			self._nodeMid:setVisible(true)
			self._nodeWish:setVisible(true)
			self._nodeReward:setVisible(true)
			self._nodeMidSpecial:setVisible(false)
			self._nodeRightSpecial:setVisible(false)
			self._textLimitTimesTitle2:setString(Lang.get("lang_drawcard_red_hero"))
			local hasDrawCount = G_UserData:getRecruitData():getCountByType(self._drawType) or 0
			local totalCount = G_UserData:getRecruitData():getTotalCountByType(self._drawType) or 2000
			self._textLimitTimes:setString(tostring(hasDrawCount) .. "/" .. tostring(totalCount))
			local hitCount, redTotalCount = G_UserData:getRecruitData():getNextRedColorHeroTimes(self._drawType)
			hitCount = hitCount or 0
			local max = DrawCardHelpr.getNextRedColorHeroTimesMax() or redTotalCount or 400
			self._textLimitTimes2:setString(tostring(hitCount) .. "/" .. tostring(max))
			self._btnShop:setVisible(false)
			self._btnPreview:setVisible(false) -- 不需要显示了
			self._btnIsConvert:setVisible(true)
			self:_updateFastDrawBtn()
			self._cbJumpAnimi:setVisible(false)
			self._topNode:updateUI(TopBarStyleConst.STYLE_DRAW_CARD2)
			self._btnWiki:setPositionX(-49)
			self._nodeGachaBack:setVisible(OpenActHelper.isGachaBackOpen())
		elseif index == TAB_INDEX_2 then
			self._nodeMid:setVisible(false)
			self._nodeWish:setVisible(false)
			self._nodeReward:setVisible(false)
			self._nodeMidSpecial:setVisible(true)
			self._nodeRightSpecial:setVisible(true)
			self._textLimitTimesTitle2:setString(Lang.get("lang_draw_card_label_6"))
			local todayNum = G_UserData:getRecruitData():getSpecialDrawTodayNum()
			self._textLimitTimes:setString(todayNum .. "/" .. special_use_limit)
			local lucky_count = G_UserData:getRecruitData():getSpecialDrawNum()
			self._textLimitTimes2:setString(lucky_count .. "/" .. special_lucky)
			self._btnShop:setVisible(true)
			self._btnPreview:setVisible(false)
			self._btnIsConvert:setVisible(false)
			self._btnIsFastDraw:setVisible(false)
			self._cbJumpAnimi:setVisible(G_StorageManager:loadUser("is_show_jump_animi") or G_UserData:getRecruitData():getSpecialDrawNum() >= skip_limit)
			self._topNode:updateUI(TopBarStyleConst.STYLE_GACHA_DRAW_CARD)
			self._btnWiki:setPositionX(-128)
			self._nodeGachaBack:setVisible(false)
		end
		self._tabIndex = index
		self._textHeroDraw:setString(Lang.get(self._tabIndex == 1 and "lang_draw_card_label_4" or "lang_draw_card_label_5"))
		self._textHeroDraw:enableOutline(Colors.toColor3B(self._tabIndex == 1 and 0x36306F or 0x843800), 2)
		self._imgLevelBg:loadTexture(Path.getDrawCardRes("yh/recruit_txtbg_0" .. self._tabIndex))
		self:_updateRedTips()
		self:_adaptTxtBgSize()
	end
end

function DrawCardView:_onBtnFundClick()
	require("app.scene.view.drawCard.PopupDrawCardFund").new(function ()
		self:_updateLevelInfo()
	end):openWithAction()
end

function DrawCardView:_onBtnLevelHelpClick()
	require("app.scene.view.drawCard.PopupDrawCardPool").new(self._tabIndex):openWithAction()
end

function DrawCardView:_updateLevelInfo()
	local level = G_UserData:getRecruitData():getDraw_level()
	local exp = G_UserData:getRecruitData():getDraw_exp()
	local cfg = DrawCardHelpr.getLevelCfg(level)
	local nextCfg = DrawCardHelpr.getLevelCfg(level + 1)
	self._textLevel:setString("Lv." .. level)
	if cfg.draw_level == nextCfg.draw_level then
		-- 满级
		self._barLevel:setPercent(100)
		self._textBar:setString("Max")
	else
		self._barLevel:setPercent(exp / nextCfg.exp * 100)
		self._textBar:setString(exp .. "/" .. nextCfg.exp)
	end

	local up_limit = string.split(cfg.up_limit, "|")
	self._nodeHeroUp:setVisible(tonumber(up_limit[1]) == 1)
	-- self._btnComLock:setVisible(tonumber(up_limit[2]) == 0)
	-- self._btnComAdd2:setVisible(tonumber(up_limit[2]) == 1)

	self._comFrame2:setVisible(false)
	self._itemSpecical2:setVisible(false)
	self._nodeHeroUp:getSubNodeByName("signXian2"):setVisible(false)
	self._btnComLock:setVisible(false)
	self._btnComAdd2:setVisible(false)
	self._comFrame1:setPositionX(self._comFrame2:getPositionX())
	self._itemSpecical1:setPositionX(self._itemSpecical2:getPositionX())
	self._btnComAdd1:setPositionX(self._btnComAdd2:getPositionX())
	self._nodeHeroUp:getSubNodeByName("signXian1"):setPositionX(self._nodeHeroUp:getSubNodeByName("signXian2"):getPositionX())
	self._recruitTxtbg04:setContentSize(cc.size(97, 82))

	self:_updateTimesReward()

	local FundHelper = require("app.scene.view.activity.fund.FundHelper")
	local ActivityConst = require("app.const.ActivityConst")
	self._fundRedPoint:setVisible(FundHelper.haveDrawCardRewarRed() or FundHelper.haveMountGameFuliRewarRed(ActivityConst.FUND_DRAW_CARD))

	local shopRed1 = ShopFixHelper.hasRedPointByShopId(ShopConst.SHOP_HONGMENG_SHOP)
	local shopRed2 = ShopFixHelper.hasRedPointByShopId(ShopConst.SHOP_HONGMENG_SHOP2)
	self._tabRedPoint1:setVisible(false)
	self._tabRedPoint2:setVisible(level >= special_limit and (shopRed1 or shopRed2 or self._fundRedPoint:isVisible()))

	self._imgLock2:setVisible(level < special_limit)
	self._btnTab2:setColor(level < special_limit and cc.c3b(255 * 0.5, 255 * 0.5, 255 * 0.5) or cc.c3b(255, 255, 255))

	self:_updateUpHeros()

	self._btnShopRed:setVisible(shopRed1 or shopRed2)

	local lucky_count = G_UserData:getRecruitData():getSpecialDrawNum()
	if self._tabIndex == TAB_INDEX_2 then
		self._textLimitTimes2:setString(lucky_count .. "/" .. special_lucky)
		local todayNum = G_UserData:getRecruitData():getSpecialDrawTodayNum()
		self._textLimitTimes:setString(todayNum .. "/" .. special_use_limit) 
		self._cbJumpAnimi:setVisible(G_StorageManager:loadUser("is_show_jump_animi") or G_UserData:getRecruitData():getSpecialDrawNum() >= skip_limit)
		if self._cbJumpAnimi:isVisible() then
			G_StorageManager:saveWithUser("is_show_jump_animi", true)
		end
	end

	local hidden_max = G_UserData:getRecruitData():getHidden_max()
	local pity_count = G_UserData:getRecruitData():getPity_count()
	self._textSpecialTip:setString(special_lucky - lucky_count)
	self._imgSpecialTip2:loadTexture(Path.getRecruitTextImage("txt_zhaomu02"))
	self._imgSpecialTip1:setPositionX(0)
	local wd1 = self._imgSpecialTip1:getContentSize().width
	self._textSpecialTip:setPositionX(wd1)
	local wd2 = self._textSpecialTip:getContentSize().width
	self._imgSpecialTip2:setPositionX(wd1 + wd2)
	local wd3 = self._imgSpecialTip2:getContentSize().width
	self._nodeSpecialTip:setPositionX(-(wd1 + wd2 + wd3) / 2)
	self._imgSpecialTipBg:setPositionX((wd1 + wd2 + wd3) / 2)

	self:_updateRedTips()
	self:_adaptTxtBgSize()
	
	self._sprintBtn:updateUI()
end

function DrawCardView:_updateTimesReward()
	local times = G_UserData:getRecruitData():getWeekCnt()
	local rewardCfg, canAward, isMax = DrawCardHelpr.getCurDrawReward(times)
	self._itemReward:updateIconUI(rewardCfg.type, rewardCfg.value, 1)
	self._itemReward:setTouchEnabled(false)
	self._itemReward:setImageBgVisible(false)
	self._textRewardNum:setString(rewardCfg.size)
	if times >= rewardCfg.times and canAward then
		self._itemReward:showLightEffect(0.64, "effect_xiarixinyi_daquan")
	else
		self._itemReward:removeLightEffect()
	end
	self._rewardBar:setPercentage(times / rewardCfg.times * 100)
	local list = DrawCardHelpr.getCurDrawRewardList()
	local maxCfg = list[#list]
	self._textRewardProcess:setString((times > maxCfg.times and maxCfg.times or times) .. "/" .. rewardCfg.times)
	self._rewardRedPoint:setVisible(canAward)
	local isOver = not canAward and isMax
	self._itemReward:setIconDark(isOver)
	self._imgRewardGou:setVisible(isOver)
	-- self._nodeReward:setVisible(not isOver and self._tabIndex == TAB_INDEX_1)
end

function DrawCardView:_updateUpHeros()
	local upHeroIds = G_UserData:getRecruitData():getUpHeroIds()
	for i = 1, 1 do
		if upHeroIds[i] then
			self["_itemSpecical" .. i]:setVisible(true)
			self["_itemSpecical" .. i]:updateIconUI(TypeConvertHelper.TYPE_HERO, upHeroIds[i], 1)
			self["_btnComAdd" .. i]:setVisible(false)
		else
			self["_itemSpecical" .. i]:setVisible(false)
			if i == 1 then
				self["_btnComAdd" .. i]:setVisible(true)
			elseif i == 2 then
				self["_btnComAdd" .. i]:setVisible(not self._btnComLock:isVisible())
			end
		end
	end
end

function DrawCardView:_onBtnRecruit1Click()
	if self._videoPlayer:isVisible() then
		return
	end

	local upHeroIds = G_UserData:getRecruitData():getUpHeroIds()
	local num = table.nums(upHeroIds)
	if (num == 0) then
		G_Prompt:showTip(Lang.get("lang_draw_card_label_15"))
		return
	end

	local itemCount = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, COST_ITEM)
    if itemCount > 0 then
		self:_saveHeroList()
        G_UserData:getRecruitData():c2sSpecialDrawDo(1)
    else
		local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoWay(TypeConvertHelper.TYPE_ITEM, COST_ITEM)
    end
end

function DrawCardView:_onBtnRecruit5Click()
	if self._videoPlayer:isVisible() then
		return
	end

	local upHeroIds = G_UserData:getRecruitData():getUpHeroIds()
	local num = table.nums(upHeroIds)
	if (num == 0) then
		G_Prompt:showTip(Lang.get("lang_draw_card_label_15"))
		return
	end

	local itemCount = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, COST_ITEM)
    if itemCount >= 5 then
		self:_saveHeroList()
        G_UserData:getRecruitData():c2sSpecialDrawDo(5)
    elseif itemCount > 0 then
		self:_saveHeroList()
        G_UserData:getRecruitData():c2sSpecialDrawDo(itemCount)
    else
		local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
        WayFuncDataHelper.gotoWay(TypeConvertHelper.TYPE_ITEM, COST_ITEM)
    end
end

function DrawCardView:_selectUpHero(index)
	local upHeroIds = G_UserData:getRecruitData():getUpHeroIds()
	local heros = {}
	for k, v in pairs(upHeroIds) do
		table.insert(heros, {type = TypeConvertHelper.TYPE_HERO, value = v, size = 1})
	end
	local awards = DrawCardHelpr.getSelectUpHeroList()
	local checkIndex = 0
	if #heros > 0 then
		for i, v in ipairs(awards) do
			if v.value == heros[1].value then
				checkIndex = i
				break
			end
		end
	end
	local PopupSelectReward = require("app.ui.popup.PopupSelectReward")
	local popup = PopupSelectReward.new(Lang.get("hero_check_title_1"), function (reward)
		if reward == nil then
			G_Prompt:showTip(Lang.get("lang_draw_card_label_31"))
			return true
		end
		
		local ids = {}
		table.insert(ids, {Key = 1, Value = reward.value})
		G_UserData:getRecruitData():c2sSpecialDrawSetUpHero(ids)
	end)
	popup:setTip(Lang.get("lang_draw_card_label_30"))
	popup:updateUI(awards, false)
	if checkIndex > 0 then
		popup:setClickCheckBox(checkIndex)
	end
	popup:openWithAction()
end

function DrawCardView:_onBtnComAdd1Click()
	self:_selectUpHero(1)
end

function DrawCardView:_onBtnComAdd2Click()
	self:_selectUpHero(2)
end

function DrawCardView:_onBtnComLockClick()
	local list = DrawCardHelpr.getLevelCfgList()
	for i, v in ipairs(list) do
		if string.split(v.up_limit, "|")[2] == "1" then
			G_Prompt:showTip(Lang.get("lang_draw_card_label_2", {level = v.draw_level}))
			break
		end
	end
end

function DrawCardView:_onBtnShopClick()
	local function_level = require("app.config.function_level")
	local name = function_level.get(FunctionConst.FUNC_HONGMENG_SHOP).name
	G_SceneManager:showScene("shopFix", {ShopConst.SHOP_HONGMENG_SHOP, ShopConst.SHOP_HONGMENG_SHOP2}, TopBarStyleConst.STYLE_GACHA_SHOP, name)
end

function DrawCardView:_showSpecialDrawAwards(awards, extAward)
    self._videoPlayer:stopVideo()
    self._videoPlayer:setVisible(false)
    self._nodeVideo:setVisible(false)

    local func = function()
        local popupGetRewards = require("app.scene.view.drawCard.PopupSpecialGetRewards").new(function ()
			self._drawAwards = {}
		end)
        popupGetRewards:showReward(awards, extAward)
	end
    if #self._drawAwards > 0 then
        G_SceneManager:showScene("drawCardMoving", self._drawAwards, true, self._drawAwards)
        self:runAction(cc.Sequence:create(cc.DelayTime:create(0.01), cc.CallFunc:create(function ()
            func()
        end)))
    else
        func()
    end
end

function DrawCardView:_onEventSprintInfoNotify()
	self._sprintBtn:updateUI()
end

return DrawCardView
