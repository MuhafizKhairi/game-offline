--玩家信息弹框

local FunctionCheck     = require("app.utils.logic.FunctionCheck")
local PopupBase = require("app.ui.popup.PopupBase")
local PopupPlayerDetail = class("PopupPlayerDetail", PopupBase)
local UIHelper = require("yoka.utils.UIHelper")

local TextHelper = require("app.utils.TextHelper")
local UserDataHelper = require("app.utils.UserDataHelper")
local PlayerSoundSlider = require("app.scene.view.playerDetail.PlayerSoundSlider")
local PopupPlayerFrame = require("app.scene.view.playerDetail.PopupPlayerFrame")
local PopupTitle = require("app.scene.view.playerDetail.PopupTitle")
local HeadFrameTitleHelper = require("app.scene.view.playerDetail.HeadFrameTitleHelper")
local PlayerSettingLanguageCell = require("app.scene.view.playerDetail.PlayerSettingLanguageCell")
local PlayerSettingVoiceLanguageCell = require("app.scene.view.playerDetail.PlayerSettingVoiceLanguageCell")
local PopupPlayerDelete = require("app.scene.view.playerDetail.PopupPlayerDelete")
local LangUtils = require("app.utils.LangUtils")
local DataConst = require("app.const.DataConst")

local TAB_NUM = 4

local TAB_LANGUAGE_SETTING = 3  -- 语言设置项

local SETTING_OFFSET = 10 -- 每次增加、减少的数值

local INDEX_VIT     = 1     -- 体力序号
local INDEX_SPRITE  = 2     -- 精力序号
local INDEX_REBEL   = 4     -- 心魔序号

function PopupPlayerDetail:ctor(title, callback)
	--
	self._title = title or Lang.get("player_detail_title")
	self._callback = callback

	self._intervalTime = 0
	self._restoreTime = {}

	for i = 1, 3 do
		self._restoreTime[i] = 0
	end

	local resource = {
		file = Path.getCSB("PopupPlayerSetting", "playerDetail"),
		binding = {
			_btnModifyName = {
				events = {{event = "touch", method = "_onBtnModifyName"}}
			},
			_btnGameReward = {
				events = {{event = "touch", method = "_onBtnGiftCode"}}
			},
			_btnSwitchAccount = {
				events = {{event = "touch", method = "_onSwidthAccount"}}
			},
			_btnGameAnnounce = {
				events = {{event = "touch", method = "_onGameAnnounce"}}
			},
			_btnUserProtocol = {
				events = {{event = "touch", method = "_onClickUserProtocol"}}
			},
			_btnChangeTitle = {
				events = {{event = "touch", method = "_onClickChangeTitle"}} -- 修改称号
			},
			_btnFrame = {
				events = {{event = "touch", method = "_onClickBtnFrame"}}
			},
			_btnBind = {
				events = {{event = "touch", method = "_onClickBtnBind"}}
			},
			_btnAIHelp = {
				events = {{event = "touch", method = "_onClickBtnAIHelp"}}
			},
			_btnSwitch = {
				events = {{event = "touch", method = "_onSwidth"}}
			},
			_btnDelete = {
				events = {{event = "touch", method = "_onClickBtnDelete"}}
			},
			_btnCancelDelete = {
				events = {{event = "touch", method = "_onClickBtnCancelDelete"}}
			},
			_btnCode = {
				events = {{event = "touch", method = "_onClickBtnCode"}}
			},
			_btnJpRule = {
				events = {{event = "touch", method = "_onClickBtnJpRule"}}
			},
			_btnJpPrivacy = {
				events = {{event = "touch", method = "_onClickBtnJpPrivacy"}}
			},
			_btnJpMoneyTips = {
				events = {{event = "touch", method = "_onClickBtnJpMoneyTips"}}
			},
			_touchJpMoneyTips= {
				events = {{event = "touch", method = "_onHideJpMoneyTipsClick"}}
			},
			_btnDeleteTab1 = {
				events = {{event = "touch", method = "_onClickBtnDelete"}}
			},
			_btnCancelDeleteTab1 = {
				events = {{event = "touch", method = "_onClickBtnCancelDelete"}}
			},
			_btnCNRule1 = {
				events = {{event = "touch", method = "_onClickBtnCNRule1"}}
			},
			_btnCNRule2 = {
				events = {{event = "touch", method = "_onClickBtnCNRule2"}}
			},
            _btnPrivacySetting = {
				events = {{event = "touch", method = "_onClickPrivacySetting"}}
			},
			_btnWeChatBound = {
				events = {{event = "touch", method = "_onClickBtnWeChatBound"}}
			},
		},
        noLanguage = true,
	}
	PopupPlayerDetail.super.ctor(self, resource, true)
end

--
function PopupPlayerDetail:onCreate()
	self._langVersion = LangUtils.getLanguageVersion()
	
	self:_initSound()

    self:_initRecoverInfo()

	self._commonBase:addCloseEventListener(handler(self, self.onBtnCancel))

    self._imageInfoDi:addClickEventListener(handler(self,self._onClickInfoDi))
    self._btnLanguage:addClickEventListener(handler(self,self._onClickLanguageChoose))
	self._btnVoiceLang:addClickEventListener(handler(self,self._onClickVoiceLangChoose))

	self._imgOfficial:setTouchEnabled(true)
	self._imgOfficial:addTouchEventListener(handler(self, self._onOfficialClick))
	self._imgOfficial:ignoreContentAdaptWithSize(true)
	self._imagePlayerName:setPositionX(self._imgOfficial:getPositionX() + self._imgOfficial:getContentSize().width / 2)
	
	self._btnCopyUserId:setTouchEnabled(true)
	self._btnCopyUserId:addClickEventListener(handler(self,self._onClickCopyUserId))

	self._textGuild:setTouchEnabled(true)
	self._textGuild:addTouchEventListener(handler(self, self._onGuildClick))

	self._imgTitle:ignoreContentAdaptWithSize(true)

	UIHelper.attachBtnPressAction(self._btnFrame)
	UIHelper.attachBtnPressAction(self._btnChangeTitle)
    UIHelper.attachBtnPressAction(self._btnModifyName)

	self:_initTabInfo()
	self:_initGameSettingInfo()
	self:_initLanguageLabel()
    self:_initTabNodeContent3()
	self:_initVoiceLang()
	--国内隐私协议
	self:_initCNTab()

	self:_updatePlayerInfo()
	self:_updateGameSetting()
	
	if LangUtils.isInternational() then
		self._btnTab4:setVisible(true)
		self._btnTab3:setVisible(true)
	else
		self._btnTab4:setVisible(false)
		self._btnTab3:setVisible(false)
	end

	-- PLAN FIX 20 (Bug 3B): Tambah baris tombol Buat Akun & Pilih Akun di Pengaturan -> Akun
	self:_initOfflineAccountRows()
    
end

function PopupPlayerDetail:_initRecoverInfo()
    self._recoverIndexs     = {INDEX_VIT,INDEX_SPRITE}

	-- 这里隐藏了心魔攻击次数
    --if FunctionCheck.funcIsOpened(FunctionConst.FUNC_PVE_SIEGE) then
        --table.insert(self._recoverIndexs,INDEX_REBEL)
    --end
	self._nodeTab1:getChildByName("ImageDi2"):setVisible(false)
end

function PopupPlayerDetail:_initGameSettingInfo()
	self._btnPower:setTouchEnabled(true)
	self._btnPower:addClickEventListener(handler(self, self._onClickPowerModel))
	
	self._btnNotice:setTouchEnabled(true)
	self._btnNotice:addClickEventListener(handler(self, self._onClickNoticeModel))
	if G_NativeAgent:getNativeType() ~= "ios" then
		self._btnNotice:setVisible(false)
	end

	self._btnEasyBuff:setTouchEnabled(true)
	self._btnEasyBuff:addClickEventListener(handler(self, self._onClickEasyBuffModel))
	if self._btnNotice:isVisible() then
		self._btnEasyBuff:setPositionX(690)
	else
		self._btnEasyBuff:setPositionX(553)
	end

	self._btnPV:setTouchEnabled(true)
	self._btnPV:addClickEventListener(handler(self, self._onClickPVModel))

	self._btnMusic:setTouchEnabled(true)
	self._btnMusic:addClickEventListener(handler(self, self._onClickMusic))

	self._btnSound:setTouchEnabled(true)
	self._btnSound:addClickEventListener(handler(self, self._onClickSound))

	self._btnMusicIncrease:setTouchEnabled(true)
	self._btnMusicIncrease:addClickEventListener(handler(self, self._onMusicIncrease))
	self._btnMusicDecrease:setTouchEnabled(true)
	self._btnMusicDecrease:addClickEventListener(handler(self, self._onMusicDecrease))

	self._btnSoundIncrease:setTouchEnabled(true)
	self._btnSoundIncrease:addClickEventListener(handler(self, self._onSoundIncrease))
	self._btnSoundDecrease:setTouchEnabled(true)
	self._btnSoundDecrease:addClickEventListener(handler(self, self._onSoundDecrease))
end

function PopupPlayerDetail:_refreshVoiceLanguage()
	self._imgVoiceLangChoose:setVisible(false)
	self:_initVoiceLang()
	--通知主城角色切换语音
	G_SignalManager:dispatch(SignalConst.EVENT_CHANGE_VOICE_LANGUAGE)
end

function PopupPlayerDetail:_refreshLanguage()
    self._imgLanguageChoose:setVisible(false)

    G_TextParameter:clear()

    G_UserData:getAchievement():clearAchieveCfg()
    G_UserData:getChat():changeLanguage()               -- 历史聊天信息
    G_UserData:getRollNotice():changeLanguage()         -- 系统消息（聊天界面）
    G_UserData:getTowerNewData():changeLanguage()       -- 爬塔信息
    G_UserData:getHandBookSkillBag():changeLanguage()   -- 命格描述
	G_UserData:getCrusade():changeLanguage()			-- 方寸画卷
    G_TopLevelNode:reCreateWaterMark()
    G_UserData:getActivityLimitData():changeLanguage()
	G_UserData:getMails():changeLanguage()              -- 邮件
    cc.CSLoader:loadLanguageFile(Lang.getEditorLanguageFile())
	
	G_TopLevelNode:removePurchaseWaterMark()
	G_TopLevelNode:createPurchaseWaterMark()
	
	local HeroDataHelper = require("app.utils.data.HeroDataHelper")
	HeroDataHelper.cachePartnerDone = nil

    -- 设置页文本
    self:_initLanguageLabel()

    -- 语言项
    self:_initTabNodeContent3()
	
	--语音
	self:_initVoiceLang()
	
	self:_onEventTitleChange()

    -- 战力
    self._textPowerValue:setString(TextHelper.getAmountText(G_UserData:getBase():getPower()))
	
	--刷新称号
	self:_refreshOfficialInfo()

    -- 资源恢复
	self._recoverLabels = {}
    for index, value in ipairs(self._recoverIndexs) do
        self:_updateRecoverInfo(index)
    end
	if Lang.lang == Lang.TH then
		UIHelper.setLabelsToMinFontSize(self._recoverLabels)
	end

    if G_UserData:getBase():getChange_name_count() < 1 then
		G_UserData:getBase():setName(Lang.get("main_role"))
	end

	local PetDataHelper = require("app.utils.data.PetDataHelper")
	PetDataHelper.refreshPetMaps()
	
    -- 派发消息，通知主城
    G_SignalManager:dispatch(SignalConst.EVENT_CHANGE_LANGUAGE)
	G_SignalManager:dispatch(SignalConst.EVENT_MAIN_CITY_CHECK_BTNS)--主城按钮的刷新
end

function PopupPlayerDetail:_initCNTab()
	if LangUtils.isInternational() then
		self._btnCNRule1:setVisible(false)
		self._btnCNRule2:setVisible(false)
		self._btnPrivacySetting:setVisible(false)
		self._btnWeChatBound:setVisible(false)
		self._btnSwitchAccount:setVisible(false)
	else
		self._btnCNRule1:setVisible(true)
		self._btnCNRule1:setString(Lang.get("secretview_title1"))
		self._btnCNRule2:setString(Lang.get("lang_setting_btn_user_protocol"))
		self._btnPrivacySetting:setString(Lang.get("lang_permission_setting_title"))
        local Version = require("yoka.utils.Version")
        local version = Version.toNumber(G_NativeAgent:getAppVersion())
        local platform = G_NativeAgent:getNativeType()
        if version > 20016 and platform ~= "ohos" then
            self._btnPrivacySetting:setVisible(true)
            self._btnCNRule2:setVisible(false)
        else
            self._btnPrivacySetting:setVisible(false)
            self._btnCNRule2:setVisible(true)
        end
		
		if G_ConfigManager:isShowBindWeChat() then
			if not G_UserData:getWeChatBound():isBan() then
				self._btnWeChatBound:setVisible(true)
				self._btnWeChatBound:setString(Lang.get("lang_wechat_bound_code_title"))

				self._btnSwitchAccount:setPositionX(520)
				self._btnCNRule1:setPositionX(686)
				self._btnCNRule2:setPositionX(852)
				self._btnPrivacySetting:setPositionX(852)
				self._btnWeChatBound:setPositionX(1019)
			else
				self._btnWeChatBound:setVisible(false)
				self._btnSwitchAccount:setPositionX(594)
				self._btnCNRule1:setPositionX(790)
				self._btnCNRule2:setPositionX(987)
				self._btnPrivacySetting:setPositionX(987)
			end
		else
			self._btnWeChatBound:setVisible(false)
			
			self._btnSwitchAccount:setPositionX(594)
			self._btnCNRule1:setPositionX(790)
			self._btnCNRule2:setPositionX(987)
			self._btnPrivacySetting:setPositionX(987)
		end
	end
end

-- 初始化语言设置项
function PopupPlayerDetail:_initTabNodeContent3()
    -- 这里默认写死就行，不存在多语言翻译问题
    local text = Lang.langName[Lang.CN]
	local langs = string.split(G_ConfigManager:getLangs(), "|")
    for index, lang in ipairs(langs) do
        if lang == Lang.lang then
            text = Lang.langName[lang]
            break
        end
    end
    self._textLanguage2:setString(text)
    self._textLanguage:setString(G_TextParameter:getEditorKey("wenbenyuyan"))
	UIHelper.adaptLabelContent3(self._textLanguage,136,22)

    -- 首次才初始化
    if not self._initNode3 then
        self._initNode3 = true
        self._chooseList = {}
        self._imgLanguageChoose:setVisible(false)
        local node = display.newNode()
        local height = 0
        for index, lang in ipairs(langs) do
            local cell = PlayerSettingLanguageCell.new({name = Lang.langName[lang], type = lang}, handler(self,self._refreshLanguage))
            node:addChild(cell)

            height = height + cell:getContentSize().height
            cell:setPositionY(-height)

            table.insert(self._chooseList,cell)
        end

        self._imgLanguageChoose:setContentSize(cc.size(self._imgLanguageChoose:getContentSize().width,height + 6))
        self._imgLanguageChoose:addChild(node)
        node:setPositionY(height + 3)
    else
        for index, cell in ipairs(self._chooseList) do
            cell:updateChooseState()
        end
    end
end

function PopupPlayerDetail:_initVoiceLang()
	local textKey = Lang.voiceLangName[Lang.CN]
	local langs = string.split(G_ConfigManager:getVoiceLangs(), "|")
	for index, lang in ipairs(langs) do
		if lang == Lang.voiceLang then
			textKey = Lang.voiceLangName[lang]
			break
		end
	end
	
	self._textVoiceLang2:setString(Lang.get(textKey))
	self._textVoiceLang:setString(Lang.get("lang_setting_voice_language_tips"))
	UIHelper.adaptLabelContent(self._textVoiceLang,136,56,22,cc.TEXT_ALIGNMENT_LEFT,nil)
	
	-- 首次才初始化
	if not self._initNode3Voice then
		self._initNode3Voice = true
		self._chooseVoiceList = {}
		self._imgVoiceLangChoose:setVisible(false)
		local node = display.newNode()
		local height = 0
		for index, lang in ipairs(langs) do
			local cell = PlayerSettingVoiceLanguageCell.new({name = Lang.get(Lang.voiceLangName[lang]), type = lang}, handler(self,self._refreshVoiceLanguage))
			node:addChild(cell)

			height = height + cell:getContentSize().height
			cell:setPositionY(-height)

			table.insert(self._chooseVoiceList,cell)
		end

		self._imgVoiceLangChoose:setContentSize(cc.size(self._imgVoiceLangChoose:getContentSize().width,height + 6))
		self._imgVoiceLangChoose:addChild(node)
		node:setPositionY(height + 3)
	else
		for index, cell in ipairs(self._chooseVoiceList) do
			cell:updateChooseState()
			cell:refreshLanguage()
		end
	end
end

-- 初始化语言配置
function PopupPlayerDetail:_initLanguageLabel()
    self._commonBase:setTitle(Lang.get("lang_setting_title"))

    -- 左边tab按钮文本
    for index, info in ipairs(self._tabList) do
        info.tabLabel:setString(Lang.get("lang_setting_tab_" .. index))
		
		if index == 1 and LangUtils.isInternational() then
			info.tabLabel:setString(Lang.get("lang_setting_tab_" .. index.."_2"))
		end
		
		UIHelper.adaptLabelContent(info.tabLabel,186,60)
    end

	-- 省电模式
	self._textPower:setString(Lang.get("lang_setting_power_1"),true)
	UIHelper.adaptLabelContent(self._textPower,130,62,22,cc.TEXT_ALIGNMENT_LEFT)
	
	-- 消息推送
	self._textNotice:setString(Lang.get("lang_player_setting_notice"),true)
	UIHelper.adaptLabelContent(self._textNotice,130,62,22,cc.TEXT_ALIGNMENT_LEFT)
	if G_NativeAgent:getNativeType() ~= "ios" then
		self._textNotice:setVisible(false)
	end

	-- 简易buff
	self._textEasyBuff:setString(Lang.get("lang_setting_easy_buff"))
	UIHelper.adaptLabelContent(self._textEasyBuff,140,62,22,cc.TEXT_ALIGNMENT_LEFT)
	if self._textNotice:isVisible() then
		self._textEasyBuff:setPositionX(500)
	else
		self._textEasyBuff:setPositionX(356)
	end

	-- 技能动画
	self._textPV:setString(Lang.get("lang_setting_animation_1"),true)
	UIHelper.adaptLabelContent(self._textPV,130,62,22,cc.TEXT_ALIGNMENT_LEFT)

	-- 音效
	self._textSound:setString(Lang.get("lang_setting_sound_1"),true)
	UIHelper.adaptLabelContent(self._textSound,130,62,22,cc.TEXT_ALIGNMENT_LEFT)

	-- 音乐
	self._textMusic:setString(Lang.get("lang_setting_music_1"),true)
	UIHelper.adaptLabelContent(self._textMusic,130,62,22,cc.TEXT_ALIGNMENT_LEFT)

	-- 切换账号
	self._btnSwitchAccount:setString(Lang.get("system_setting_switch_acount"),true)

	-- 游戏公告
	self._btnGameAnnounce:setString(Lang.get("system_setting_game_announce"),true)

	-- 用户协议
	self._btnUserProtocol:setString(Lang.get("lang_setting_btn_user_protocol"),true)

	-- 礼品吗
	self._btnGameReward:setString(Lang.get("system_setting_game_reward"),true)
	
	--账号绑定
	self._btnBind:setString(Lang.get("lang_system_btn_text_bind"))
	self._btnAIHelp:setString(Lang.get("lang_system_btn_text_aihelp"))
	if G_GameAgent:isExistLoginType() then
		self._textBind:setString(Lang.get("lang_setting_account_bind_2"))
	else
		self._textBind:setString(Lang.get("lang_setting_account_bind_1"))
	end
	UIHelper.adaptLabelContent(self._textBind,540,42,22,cc.TEXT_ALIGNMENT_LEFT)
	
	--账号切换
	self._textSwitch:setString(Lang.get("lang_setting_account_switch"))
	self._btnSwitch:setString(Lang.get("lang_setting_account_btn_switch"))
	UIHelper.adaptLabelContent(self._textSwitch,540,42,22,cc.TEXT_ALIGNMENT_LEFT)
	
	self._textTips:setString(Lang.get("lang_setting_account_tips"))
	
	-- 门派
	self._textGuildTitle:setString(Lang.get("lang_setting_guild"))
	UIHelper.adaptLabelContent(self._textGuildTitle,68,38,22,cc.TEXT_ALIGNMENT_LEFT)

	-- 战力
	self._textPowerTitle:setString(Lang.get("lang_setting_power"))
	UIHelper.adaptLabelContent(self._textPowerTitle,68,38,22,cc.TEXT_ALIGNMENT_LEFT)

	-- 等级
	self._textLevelTitle:setString(Lang.get("lang_setting_level"))
	UIHelper.adaptLabelContent(self._textLevelTitle,68,38,22,cc.TEXT_ALIGNMENT_LEFT)
	
	-- 称号
	self._textTitle:setString(Lang.get("lang_setting_chenghao"))
	UIHelper.adaptLabelContent(self._textTitle,68,38,22,cc.TEXT_ALIGNMENT_LEFT)

	-- 编号
	--self._textUserIdTitle:setString(Lang.get("lang_setting_server_id"))
	--UIHelper.adaptLabelContent(self._textUserIdTitle,68,38,22,cc.TEXT_ALIGNMENT_LEFT)
	
	-- 区服
	self._textServerTitle:setString(Lang.get("lang_setting_server_name"),true)
	UIHelper.adaptLabelContent(self._textServerTitle,68,38,22,cc.TEXT_ALIGNMENT_LEFT)
	
	-- 开服日期
	self._textServerTimeTitle:setString(Lang.get("lang_setting_server_open_time"),true)
	
	if Lang.lang == Lang.JP or Lang.lang == Lang.KR then
		UIHelper.adaptLabelContent3(self._textServerTimeTitle,112)
	else
		UIHelper.adaptLabelContentNoSplit(self._textServerTimeTitle,112,38,22,cc.TEXT_ALIGNMENT_LEFT,nil,true)
	end
	
	-- 暂无称号
	self._textNoTitle:setString(Lang.get("lang_setting_no_chenghao"))
	UIHelper.adaptLabelContent(self._textNoTitle,68,38,22,cc.TEXT_ALIGNMENT_LEFT)

	-- 变更
	self._textFrame:setString(Lang.get("lang_setting_change"))
	UIHelper.adaptLabelContent(self._textNoTitle,84,36,20)
	
	-- 引继码
	self._btnCode:setString(Lang.get("lang_code_title"),true)
	self._textCode:setString(Lang.get("lang_code_desc"))
	UIHelper.adaptLabelContent(self._textCode,540,42,22,cc.TEXT_ALIGNMENT_LEFT)
	local ImageCode = ccui.Helper:seekNodeByName(self._nodeTab4, "ImageCode")
	ImageCode:setVisible(false)
	
	local Version = require("yoka.utils.Version")
	local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
	if LangUtils.isInternational() and
		Lang.lang == Lang.JP and
		appVersionNumber >= 10038 then
		local ImageCode = ccui.Helper:seekNodeByName(self._nodeTab4, "ImageCode")
		ImageCode:setVisible(true)
	else
		local ImageCode = ccui.Helper:seekNodeByName(self._nodeTab4, "ImageCode")
		ImageCode:setVisible(false)
	end
	
	--删除角色
	self._textDelete:setString(Lang.get("lang_player_setting_delete_account"),true)
	self._textCancelDelete:setString(Lang.get("lang_log_off_cancel_btn"),true)
	UIHelper.adaptLabelContentNoSplit(self._textDelete,84,36,18,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	UIHelper.adaptLabelContentNoSplit(self._textCancelDelete,84,36,18,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	
	self._textDeleteTab1:setString(Lang.get("lang_player_setting_delete_account"),true)
	self._textCancelDeleteTab1:setString(Lang.get("lang_log_off_cancel_btn"),true)
	UIHelper.adaptLabelContentNoSplit(self._textDeleteTab1,84,36,18,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	UIHelper.adaptLabelContentNoSplit(self._textCancelDeleteTab1,84,36,18,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	
	self._btnJpRule:setString(Lang.get("lang_user_terms"))
	self._btnJpPrivacy:setString(Lang.get("lang_privacy_agreement"),true)
	
	if LangUtils.isInternational() and
		 (Lang.lang == Lang.JP or Lang.lang == Lang.KR) then
		self._btnJpRule:setVisible(true)
		self._btnJpPrivacy:setVisible(true)
	else
		self._btnJpRule:setVisible(false)
		self._btnJpPrivacy:setVisible(false)
	end
	
	if Lang.lang == Lang.JP and LangUtils.isInternational() then
		self._nodeJpMoney:setVisible(true)
		local xianyuNum = G_UserData:getBase():getResValue(DataConst.RES_DIANQUAN)
		local goldNum = G_UserData:getBase():getResValue(DataConst.RES_DIAMOND)
		
		self._textXianyuNum:setString(tostring(xianyuNum))
		self._textGoldNum:setString(tostring(goldNum))
		
		UIHelper.adaptLabelsLeft({self._textGoldTitle,self._textGoldNum})
		UIHelper.adaptLabelsRight({self._textXianyuNum,self._textXianyuTitle})
	else
		self._nodeJpMoney:setVisible(false)
	end
	
	-- 泰语文字适配
	if Lang.lang == Lang.TH then
		local labels = {self._textServerTitle,self._textUserIdTitle,self._textServerTimeTitle,self._textTitle}
		UIHelper.setLabelsToMinFontSize(labels)
	end
end

function PopupPlayerDetail:_onClickTestBtn()
    crashPrint("[ PopupPlayerDetail:_onClickTestBtn ]")
    G_NativeAgent:getClipboard(function(content)
        crashPrint("PopupPlayerDetail:_onClickTestBtn content is "..tostring(content))
        -- print("[ ----------------- ]")
        -- print(content)
        self._btnTest:setString(content)
    end)
end

-- 初始化tab
function PopupPlayerDetail:_initTabInfo()
	self._tabList = {}
	self._tabIndex = 1
	for tabIndex = 1, TAB_NUM do
		local btnTab = self["_btnTab" .. tabIndex]
		local tabLabel = self["_textTab" .. tabIndex]
		local tabNode = self["_nodeTab" .. tabIndex]
		if tabNode then
			btnTab:setTouchEnabled(true)
			btnTab:ignoreContentAdaptWithSize(true)
			btnTab:addClickEventListener(
				function()
					self:_onClickTab(tabIndex)
				end
			)
		end

		self._tabList[tabIndex] = {btnTab = btnTab, tabLabel = tabLabel, tabNode = tabNode}
	end
end

--删除角色
function PopupPlayerDetail:_onClickBtnDelete(sender)
	local LangUtils = require("app.utils.LangUtils")
	if LangUtils.isVietnam() then
		G_NativeAgent:deleteAccount()
    elseif LangUtils.isChinese() then
        --提示并跳转到 https://kf1.yokagames.com/front/index/content-detail?id=342
        local popupAlert =
        require("app.ui.popup.PopupAlert2").new(
            Lang.get("lang_player_setting_delete_account"),
            nil,
            nil,
            function()
                G_NativeAgent:openURL("https://kf1.yokagames.com/front/index/content-detail?id=342")
            end,
            nil,
            cc.TEXT_ALIGNMENT_CENTER,
            false
        )
        popupAlert:setLineVisible(false)
        popupAlert:showCancelBtn()
        popupAlert:setIsCloseWithOutCallBack(true)
        popupAlert:setBtnStr(Lang.get("common_btn_name_cancel"),Lang.get("common_btn_sure"))
        popupAlert:setParseText(Lang.get("lang_player_setting_delete_desc"))
        popupAlert:openWithAction()
        popupAlert:setTextYOffset(-15)
	else
		local popup = PopupPlayerDelete.new()
		popup:openWithAction()
	end
end

--撤销删除角色
function PopupPlayerDetail:_onClickBtnCancelDelete(sender)
	local popupAlert =
	require("app.ui.popup.PopupAlert2").new(
		Lang.get("lang_log_off_cancel_btn"),
		nil,
		nil,
		function()
			G_UserData:getLogOff():c2sCancelLogOff()
		end,
		nil,
		cc.TEXT_ALIGNMENT_LEFT,
		false
	)
	popupAlert:setLineVisible(false)
	popupAlert:showCloseBtn()
	popupAlert:showCancelBtn()
	popupAlert:setIsCloseWithOutCallBack(true)
	popupAlert:setBtnStr(Lang.get("common_btn_name_cancel"),Lang.get("common_btn_sure"))
	local logOffTm = G_UserData:getBase():getLog_off_tm()
	local timeStr = G_ServerTime:getDateSplitByDot(logOffTm)
	popupAlert:setParseText(Lang.get("lang_log_off_cancel_tips", {time = timeStr}))
	popupAlert:openWithAction()
end

function PopupPlayerDetail:_onClickBtnCode(sender)
	local okCallback = function()
		local PopupCode = require("app.scene.view.playerDetail.PopupCode")
		local popupCode = PopupCode.new()
		popupCode:openWithAction()
		
		--local PopupCodeResult = require("app.scene.view.playerDetail.PopupCodeResult")
		--local popupCodeResult = PopupCodeResult.new("valkjfs")
		--popupCodeResult:openWithAction()
	end
	local cancelCallback = function()
	end
	local popup = require("app.ui.popup.PopupAlert2").new(
		Lang.get("lang_code_create"), 
		Lang.get("lang_code_create_tip"), okCallback, cancelCallback, nil)
	popup:setCloseVisible(true)
	popup:setClickOtherClose(true)
	popup:showCancelBtn()
	popup:setBtnStr(Lang.get("common_btn_name_confirm"), Lang.get("common_btn_cancel"))
	popup:openWithAction()
end

function PopupPlayerDetail:_onClickBtnJpRule(sender)
	local PopupAgreement = require("app.scene.view.playerDetail.PopupAgreement")
	local popupAgreement = PopupAgreement.new(1)
	popupAgreement:openWithAction()
end

function PopupPlayerDetail:_onClickBtnJpPrivacy(sender)
	local PopupAgreement = require("app.scene.view.playerDetail.PopupAgreement")
	local popupAgreement = PopupAgreement.new(2)
	popupAgreement:openWithAction()
end

function PopupPlayerDetail:_onClickBtnJpMoneyTips(sender)
	self._touchJpMoneyTips:setVisible(true)
end

function PopupPlayerDetail:_onHideJpMoneyTipsClick()
	self._touchJpMoneyTips:setVisible(false)
end

function PopupPlayerDetail:_onClickBtnFrame(sender)
	local popup = PopupPlayerFrame.new()
	popup:openWithAction()
end

function PopupPlayerDetail:_onClickBtnBind(sender)
	if self._langVersion == LangUtils.LANGVERSION_INTERNATIONAL then
		self._bTimerStart = false
		G_NativeAgent:bindInCenter()
	end
end

function PopupPlayerDetail:_onClickBtnAIHelp(sender)
	if LangUtils.isInternational() then
		G_NativeAgent:openService()
	else
		local platform = G_NativeAgent:getNativeType()
		if platform == "android" then
			G_NativeAgent:openURL("https://kf1.yokagames.com/front/index/templet-show?id=124")
		else
			G_NativeAgent:openURL("https://kf1.yokagames.com/front/index/templet-show?id=124")
		end
	end
end

function PopupPlayerDetail:_onClickChangeTitle(sender)
	local popup = PopupTitle.new()
	popup:openWithAction()
end

function PopupPlayerDetail:_initSound()
	local function updateSound(_control, _name)
		local soundControl = PlayerSoundSlider.new(_control)
		local volume = G_UserData:getUserSetting():getSettingValue(_name) or 1
		soundControl:updateUI(volume * 100)
		G_UserData:getUserSetting():updateMusic()

		soundControl:setCallBack(
			function(_value, _event)
				if _event == "on" then
					if _name == "mus_volume" then
						G_AudioManager:setMusicVolume(_value / 100)
					elseif _name == "sou_volume" then
						G_AudioManager:setSoundVolume(_value / 100)
					end
				elseif _event == "up" then
					G_UserData:getUserSetting():setSettingValue(_name, _value / 100)
					G_UserData:getUserSetting():updateMusic()
				end
			end
		)
	end

	updateSound(self._musicSlider, "mus_volume")
	updateSound(self._soundSlider, "sou_volume")
end

-- 初始化称号信息
function PopupPlayerDetail:_initTitle()
end

--
function PopupPlayerDetail:onSpeakerSlider(sender, event)
	local value = checkint(self._sliderSpeaker:getPercent() * 8)
	if event == ccui.SliderEventType.percentChanged then
		self._textSpeakerValue:setString(value)
	elseif event == ccui.SliderEventType.slideBallUp then
		G_VoiceAgent:setSpeakerVolume(value)
		G_UserData:getUserSetting():setSettingValue("speaker_volume", value)
	end
end

--顶部玩家信息更新
function PopupPlayerDetail:_updatePlayerInfo()
	local baseData = G_UserData:getBase()
	
	local levelInfo = UserDataHelper.getUserLevelInfo()
	self._textPlayerLevel:setString(levelInfo.level)
	if levelInfo.flyLevel ~= 0 then
		self._textPlayerFlyLevel:setVisible(true)
		self._textPlayerFlyLevel:setString("("..levelInfo.flyLevel..")")
	end
	self._textPlayerName:setString(baseData:getName())

	-- 战力
	self._textPowerValue:setString(TextHelper.getAmountText(baseData:getPower()))

	-- 编号
	local hexstr = string.format("%x", baseData:getId())
	self._textUserId:setString(hexstr)
	UIHelper.adaptLabelContent(self._textUserId,214,38,22,cc.TEXT_ALIGNMENT_LEFT)
	
	if not Lang.isLangChinese() then
		self._textUserId:setPositionX(85)
	else
		self._textUserId:setPositionX(76.94)
	end

	self._textGuild:setString(baseData:getGuildName())
	if baseData:getGuildName() == "" then
		self._textGuild:setString(Lang.get("player_detail_no_guild"))
	end

	--玩家经验
	self._textExp:setString(levelInfo.exp .. "/" .. levelInfo.upExp)
	self._loadingbarProcess:setPercent(levelInfo.percent)

	-- 服务器名
	local serverName = baseData:getServer_name()
	self._textServerName:setString(serverName)
	if not Lang.isLangChinese() then
		self._textServerName:setPositionX(85)
	else
		self._textServerName:setPositionX(76.94)
	end

	-- 开服日期
	local serverTime = baseData:getServer_open_time()
	local localdate = G_ServerTime:getDateObject(serverTime)
	local str = string.format(Lang.get("lang_server_open_time"), localdate.year, localdate.month, localdate.day)
	self._textServerTime:setString(str)
	if not Lang.isLangChinese() then
		local x = self._textServerTimeTitle:getVirtualRendererSize().width + self._textServerTimeTitle:getPositionX() + 10
		self._textServerTime:setPositionX(math.max(x,85))
	else
		self._textServerTime:setPositionX(119.33)
	end
	
	self._recoverLabels = {}
    for index, value in ipairs(self._recoverIndexs) do
        self:_updateRecoverInfo(index)
    end
	if Lang.lang == Lang.TH then
		UIHelper.setLabelsToMinFontSize(self._recoverLabels)	
	end
	
	self:_refreshOfficialInfo()

	self._commonHeroIcon:updateIcon(baseData:getPlayerShowInfo())
	self:_onEventEquipHeadFrame()

	self._redPointFrame:setVisible(HeadFrameTitleHelper.isHeadFremeRedPoint())
	self:_onEventTitleChange()
end

-- 更新游戏设置
function PopupPlayerDetail:_updateGameSetting()
	self:_updateMusicState()
	self:_updateSoundState()
	self:_updatePowerModel()
	self:_updateNoticeModel()
	self:_updateEasyBuffModel()
	self:_updatePVModel()

	self:_initSound()
end

-- 音乐
function PopupPlayerDetail:_updateMusicState()
	if G_AudioManager:isMusicEnabled() then
		self._imageMusicState:setVisible(true)
		self._imageMusicOpen:setVisible(true)
		self._imageMusicClose:setVisible(false)
	else
		self._imageMusicState:setVisible(false)
		self._imageMusicOpen:setVisible(false)
		self._imageMusicClose:setVisible(true)
	end
end

-- 音效
function PopupPlayerDetail:_updateSoundState()
	if G_AudioManager:isSoundEnabled() then
		self._imageSoundState:setVisible(true)
		self._imageSoundOpen:setVisible(true)
		self._imageSoundClose:setVisible(false)
	else
		self._imageSoundState:setVisible(false)
		self._imageSoundOpen:setVisible(false)
		self._imageSoundClose:setVisible(true)
	end
end

-- 高帧率
function PopupPlayerDetail:_updatePowerModel()
	local lastModel = G_UserData:getUserSetting():getPowerModel()
	if not lastModel or lastModel == 0 then
		-- 省电关
		self._imagePowerClose:setVisible(true)
		self._imagePowerOpen:setVisible(false)
		self._imagePowerState:setVisible(false)
	else
        -- 省电开
		self._imagePowerClose:setVisible(false)
		self._imagePowerOpen:setVisible(true)
		self._imagePowerState:setVisible(true)
	end
end

-- 消息推送
function PopupPlayerDetail:_updateNoticeModel()
	local lastModel = G_UserData:getUserSetting():getNoticeModel()
	if not lastModel or lastModel == 0 then
		-- 消息推送开
		self._imageNoticeClose:setVisible(false)
		self._imageNoticeOpen:setVisible(true)
		self._imageNoticeState:setVisible(true)
	else
		-- 消息推送关
		self._imageNoticeClose:setVisible(true)
		self._imageNoticeOpen:setVisible(false)
		self._imageNoticeState:setVisible(false)
	end
end

function PopupPlayerDetail:_updateEasyBuffModel()
	local lastModel = G_UserData:getUserSetting():getEasyBuffModel()
	if not lastModel or lastModel == 0 then
		-- 简易buff开
		self._imageEasyBuffClose:setVisible(false)
		self._imageEasyBuffOpen:setVisible(true)
		self._imageEasyBuffState:setVisible(true)
	else
		-- 简易buff关
		self._imageEasyBuffClose:setVisible(true)
		self._imageEasyBuffOpen:setVisible(false)
		self._imageEasyBuffState:setVisible(false)
	end
end

-- 只能技能动画
function PopupPlayerDetail:_updatePVModel()
	local lastModel = G_UserData:getUserSetting():getPVModel()
	if not lastModel or lastModel == 0 then
		-- pv正常打开
		self._imagePVClose:setVisible(false)
		self._imagePVOpen:setVisible(true)
		self._imagePVState:setVisible(true)
	else
		-- pv关闭
		self._imagePVClose:setVisible(true)
		self._imagePVOpen:setVisible(false)
		self._imagePVState:setVisible(false)
	end
end

function PopupPlayerDetail:_onCheckBoxClick(sender)
	local index = sender:isSelected() and 1 or 0

	if sender:getName() == "_checkBox1" then
		local index = sender:isSelected() and 1 or 0
		G_UserData:getUserSetting():setSettingValue("musicEnabled", index)
	end
	if sender:getName() == "_checkBox2" then
		local index = sender:isSelected() and 1 or 0
		G_UserData:getUserSetting():setSettingValue("soundEnabled", index)
	end
	if sender:getName() == "_checkBox3" then
		local index = sender:isSelected() and 1 or 0
		G_UserData:getUserSetting():setSettingValue("gfxEnabled", index)
	end

	G_UserData:getUserSetting():updateMusic()
	--G_NetworkManager:send(MessageIDConst.ID_C2S_SystemSet, message)
end

--更新回复信息
function PopupPlayerDetail:_updateRecoverInfo(index)
    self["_resRecover"..index]:setVisible(true)
	local unitInfo = G_RecoverMgr:getRecoverUnit(self._recoverIndexs[index])
	local serverTime = G_ServerTime:getTime()
	local resId = unitInfo:getResId()
	local recoverCfg = unitInfo:getConfig()

	local currValue = G_UserData:getBase():getResValue(resId)
	local recoverCfg = unitInfo:getConfig()
	local needRestore = unitInfo:getMaxLimit() - currValue

	needRestore = needRestore >= 0 and needRestore or 0

	if needRestore > 0 then
		if self._restoreTime[index] == 0 then
			self._restoreTime[index] = recoverCfg.recover_time
		end
	else
		self._restoreTime[index] = 0
	end

	local restoreFullTime = self._restoreTime[index] + (needRestore - 1) / recoverCfg.recover_num * recoverCfg.recover_time
	restoreFullTime = restoreFullTime >= 0 and restoreFullTime or 0

	local serverTime = G_ServerTime:getTime()
	local currentHour = os.date("%H", serverTime)
	local currentMinute = os.date("%M", serverTime)
	local currentSeconed = os.date("%S", serverTime)
	local totalSeconds = currentHour * 3600 + currentMinute * 60 + currentSeconed
	local blankSeconds = 24 * 3600 - totalSeconds --还差多少秒到达第二天
	local totalRestoreDesc = nil ---全部恢复的描述，要根据今天还是明天，做差异化
	local totalTimeStr = nil
	if blankSeconds - restoreFullTime >= 0 then
		totalTimeStr = UIHelper.fromatHHMMSS(restoreFullTime + totalSeconds)
		totalTimeStr = string.sub(totalTimeStr, 1, -4)
		totalRestoreDesc = Lang.get("player_detail_today", {value = totalTimeStr})
	else
		local tomorrowSeconds = restoreFullTime - blankSeconds
		totalTimeStr = UIHelper.fromatHHMMSS(tomorrowSeconds)
		totalTimeStr = string.sub(totalTimeStr, 1, -4)
		totalRestoreDesc = Lang.get("player_detail_tomorrow", {value = totalTimeStr})
	end

	local recoverWidget = self["_resRecover" .. index]

	recoverWidget:updateLabel("Text_titile", Lang.get("player_detail_restore_desc", {value = recoverCfg.name}))
	local currValueStr = currValue .. "/" .. unitInfo:getMaxLimit()
	recoverWidget:updateLabel("Text_value", {text = currValueStr})
	
	if Lang.isLangNeedAddSpace() then
		recoverWidget:updateLabel("Text_titile_2", string.format(Lang.get("lang_setting_recover_time"), ""))
	else
		recoverWidget:updateLabel("Text_titile_2", string.format(Lang.get("lang_setting_recover_time"), recoverCfg.name))
	end
	
	recoverWidget:updateLabel(
		"Text_time",
		{
			text = restoreFullTime == 0 and Lang.get("player_detail_restore_full") or totalRestoreDesc,
			color = restoreFullTime == 0 and Colors.getConfigColor("a3") or Colors.getConfigColor("a2")
		}
	)
	UIHelper.adaptLabelContentNoSplit(recoverWidget:getSubNodeByName("Text_time"),160,52,22,cc.TEXT_ALIGNMENT_LEFT)

	local miniIcon = Path.getCommonIcon("resourcemini", resId)

	recoverWidget:updateImageView("Image_icon", {texture = miniIcon})
	
	local label1 = recoverWidget:getSubNodeByName("Text_titile")
	local label2 = recoverWidget:getSubNodeByName("Text_titile_2")
	UIHelper.adaptLabelContentNoSplit(label1,94,52,22,cc.TEXT_ALIGNMENT_LEFT)
	UIHelper.adaptLabelContentNoSplit(label2,160,52,22,cc.TEXT_ALIGNMENT_LEFT)
	table.insert(self._recoverLabels,label1)
	table.insert(self._recoverLabels,label2)
	
	self:_updateRecoverTime(index)
end

function PopupPlayerDetail:_updateRecoverTime(index)
    self["_resRecover"..index]:setVisible(true)

	local unitInfo = G_RecoverMgr:getRecoverUnit(self._recoverIndexs[index])
	local currValue = G_UserData:getBase():getResValue(unitInfo:getResId())
	local recoverCfg = unitInfo:getConfig()
	local needRestore = unitInfo:getMaxLimit() - currValue
	needRestore = needRestore >= 0 and needRestore or 0

	local restoreFullTime = 0
	local totalRestoreDesc = ""
	if needRestore > 0 then
		local time1 = UserDataHelper.getRefreshTime(unitInfo:getResId())
		restoreFullTime = time1 - G_ServerTime:getTime()
		totalRestoreDesc = G_ServerTime:_secondToString(restoreFullTime)
	end
	local recoverWidget = self["_resRecover" .. index]

	local currValueStr = currValue .. "/" .. unitInfo:getMaxLimit()
	recoverWidget:updateLabel("Text_value", {text = currValueStr})

	recoverWidget:updateLabel(
		"Text_time",
		{
			text = restoreFullTime == 0 and Lang.get("player_detail_restore_full") or totalRestoreDesc,
			color = restoreFullTime == 0 and Colors.getConfigColor("a3") or Colors.getConfigColor("a2")
		}
	)
	UIHelper.adaptLabelContent(recoverWidget:getSubNodeByName("Text_time"),160,52,22,cc.TEXT_ALIGNMENT_LEFT)
end

function PopupPlayerDetail:onEnter()
	self:scheduleUpdateWithPriorityLua(handler(self, self._onUpdate), 0)

    G_SignalManager:beginCache(self.__cname)
        G_SignalManager:add(SignalConst.EVENT_RECV_ROLE_INFO, handler(self, self._onUserDataUpdate))    --监听user数据更新
        G_SignalManager:add(SignalConst.EVENT_EQUIP_TITLE, handler(self, self._onEventTitleChange)) -- 称号装备
        G_SignalManager:add(SignalConst.EVENT_RED_POINT_TITLE, handler(self, self._onEventRedPointTitle)) --称号红点
        G_SignalManager:add(SignalConst.EVENT_EQUIP_HEAD_FRAME, handler(self, self._onEventEquipHeadFrame)) -- 装备头像框
        G_SignalManager:add(SignalConst.EVENT_RED_POINT_FRAME, handler(self, self._onEventRedPointFrame)) --头像框红点
		G_SignalManager:add(SignalConst.EVENT_RED_POINT_UPDATE, handler(self, self._onEventRedPointUpdate)) --礼包码按钮红点
		G_SignalManager:add(SignalConst.EVENT_BIND_ACCOUNT_SUCCESS, handler(self,self._onEventBindAccountSuccess))--绑定账号成功
		G_SignalManager:add(SignalConst.EVENT_UNBIND_ACCOUNT_SUCCESS, handler(self,self._onEventBindAccountSuccess))--解绑账号成功
		G_SignalManager:add(SignalConst.EVENT_LOG_OFF, handler(self,self._onEventLogOff))--删除角色
    G_SignalManager:endCache()
	
	self._bTimerStart = true
	--是否显示礼包码按钮
	if not FunctionCheck.funcIsShow(FunctionConst.FUNC_GIFT_ECHANGE) then
		self._btnGameReward:setVisible(false)
	end

	--是否打开礼品码
	if G_ConfigManager:isGiftcode() == false then
		self._btnGameReward:setVisible(false)
	end
	
	if G_ConfigManager:isAppstore() then
		self._btnGameReward:setVisible(false)
	end
	
	--local enable = CONFIG_GM_TOOL
	if LangUtils.isInternational() then
		self._btnSwitchAccount:setVisible(false)
		self._btnAIHelp:setVisible(true)
	else
		self._btnSwitchAccount:setVisible(true)
		local Version = require("yoka.utils.Version")
		local version = Version.toNumber(G_NativeAgent:getAppVersion())
		local showCustomerService = G_ConfigManager:isShow_customer_service()
		if version > 10123 and showCustomerService then
			self._btnAIHelp:setVisible(true)
		else
			self._btnAIHelp:setVisible(false)
		end
	end
	
	local logOffTm = G_UserData:getBase():getLog_off_tm()
	self._btnDelete:setVisible(logOffTm == 0)
	self._btnCancelDelete:setVisible(logOffTm > 0)
	
	self._btnDeleteTab1:setVisible(logOffTm == 0 and self._langVersion == LangUtils.LANGVERSION_CHINESE)
	self._btnCancelDeleteTab1:setVisible(logOffTm > 0 and self._langVersion == LangUtils.LANGVERSION_CHINESE)

	--[[if not self._btnGameReward:isVisible() and self._btnSwitchAccount:isVisible() then
		self._btnSwitchAccount:setPositionX(654)
		self._btnGameAnnounce:setPositionX(954)
	elseif not self._btnGameReward:isVisible() and not self._btnSwitchAccount:isVisible() then
		self._btnGameAnnounce:setPositionX(804)
	elseif self._btnGameReward:isVisible() and not self._btnSwitchAccount:isVisible() then
		self._btnGameReward:setPositionX(654)
		self._btnGameAnnounce:setPositionX(954)
	else
		--self._btnGameReward:setPositionX(594)
		--self._btnGameAnnounce:setPositionX(1014)
	end]]--
	
	if not self._btnGameReward:isVisible() then
		--self._btnSwitchAccount:setPositionX(654)
		if self._btnAIHelp:isVisible() then
			self._btnGameAnnounce:setPositionX(954)
			self._btnAIHelp:setPositionX(654)
		else
			self._btnGameAnnounce:setPositionX(804)
		end
	else
		--self._btnSwitchAccount:setPositionX(594)
		if self._btnAIHelp:isVisible() then
			self._btnAIHelp:setPositionX(594)
			self._btnGameAnnounce:setPositionX(1014)
		else
			self._btnGameReward:setPositionX(654)
			self._btnGameAnnounce:setPositionX(954)
		end
	end

	self:_resetRedPoint()

	self:_refreshOfficialInfo()
end

function PopupPlayerDetail:onExit()
	self:unscheduleUpdate()
    G_SignalManager:removeCache(self.__cname)
end

function PopupPlayerDetail:_onUpdate(dt)
	if not self._bTimerStart then
		return
	end
	self._intervalTime = self._intervalTime + dt
	if self._intervalTime >= 1 then
        for index, value in ipairs(self._recoverIndexs) do
            self:_updateRecoverTime(index)
        end
		self._intervalTime = 0
	end
end

function PopupPlayerDetail:_onEventRedPointTitle()
	self:_resetTitlePoint()
end

function PopupPlayerDetail:_onEventRedPointFrame()
	self:_resetHeadFramePoint()
end

function PopupPlayerDetail:_onEventRedPointUpdate(event,funcId)
	if funcId and funcId ~= FunctionConst.FUNC_DAILY_DRAW then
		return
	end
	self:_resetGameRewardPoint()
end

function PopupPlayerDetail:_onEventLogOff(event,logOffTm)
	self._btnDelete:setVisible(logOffTm == 0)
	self._btnCancelDelete:setVisible(logOffTm > 0)
	self._btnDeleteTab1:setVisible(logOffTm == 0)
	self._btnCancelDeleteTab1:setVisible(logOffTm > 0)
	if logOffTm == 0 then
		G_Prompt:showTip(Lang.get("lang_log_off_cancel_success"))
	end
end

function PopupPlayerDetail:_onEventBindAccountSuccess(event, type)
	self:runAction(
		cc.Sequence:create(
			cc.DelayTime:create(1.0),
			cc.CallFunc:create(
			function()
				if type == 0 then
					G_Prompt:showTip(Lang.get("lang_account_unbind_success"))
				end
				self._bTimerStart = true
				if G_GameAgent:isExistLoginType() then
					self._textBind:setString(Lang.get("lang_setting_account_bind_2"))
				else
					self._textBind:setString(Lang.get("lang_setting_account_bind_1"))
				end
				UIHelper.adaptLabelContent(self._textBind,540,42,22,cc.TEXT_ALIGNMENT_LEFT)
			end		
			)
		)
	)
end

function PopupPlayerDetail:_resetRedPoint()
	self:_resetHeadFramePoint()
	self:_resetTitlePoint()
	self:_resetGameRewardPoint()
end

function PopupPlayerDetail:_resetGameRewardPoint()
	self._redPointGameReward:setVisible(false)
	--self._redPointGameReward:setVisible(G_UserData:getGainDailyGiftKey():hasGuideRedPoint())
end

function PopupPlayerDetail:_resetHeadFramePoint()
	self._redPointFrame:setVisible(HeadFrameTitleHelper.isHeadFremeRedPoint())
end

function PopupPlayerDetail:_resetTitlePoint()
	self._redPointTitle:setVisible(HeadFrameTitleHelper.isTitleRedPoint())
end

function PopupPlayerDetail:onBtnOk()
	local isBreak
	if self._callback then
		isBreak = self._callback(self._buyItemId)
	end

	if not isBreak then
		self:close()
	end
end

function PopupPlayerDetail:onBtnCancel()
	if not isBreak then
		self:close()
	end
end

function PopupPlayerDetail:_showModifyNamePop()
    local PopupPlayerModifyName = require("app.scene.view.playerDetail.PopupPlayerModifyName").new()
    PopupPlayerModifyName:openWithAction()
end

function PopupPlayerDetail:_onBtnModifyName(sender)
	if not G_ConfigManager:isCanChangeUserName() then
		G_Prompt:showTip(Lang.get("lang_change_name_close"))
		return
	end
	
	local isOpen,des = FunctionCheck.funcIsOpened(FunctionConst.FUNC_CHANGE_NAME)
	if not isOpen then
		G_Prompt:showTip(des)
		return
	end
    -- 改名卡足够，直接弹
    self:_showModifyNamePop()
end

-- user数据更新
function PopupPlayerDetail:_onUserDataUpdate(_, param)
	self:_updatePlayerInfo()
end

-- 称号装备和卸下事件处理
function PopupPlayerDetail:_onEventTitleChange()
	local curId = HeadFrameTitleHelper.getCurTitle()
	if curId > 0 then
		self._imgTitle:loadTexture(HeadFrameTitleHelper.getTitleIcon(curId))
		self._imgTitle:setScale(0.72)
		HeadFrameTitleHelper.addTitleEffect(curId, self._imgTitle)
	end
	self._imgTitle:setVisible(curId > 0)
	self._textNoTitle:setVisible(curId <= 0)
	self._redPointTitle:setVisible(HeadFrameTitleHelper:isTitleRedPoint())
end

function PopupPlayerDetail:_onEventEquipHeadFrame()
	local curFrame = HeadFrameTitleHelper.getCurHeadFrame()
	if curFrame then
		self._commonHeroIcon:setFrame(curFrame.id)
	end
end

function PopupPlayerDetail:_onBtnGiftCode(sender)
	local isOpened,commit = FunctionCheck.funcIsOpened(FunctionConst.FUNC_GIFT_ECHANGE)
	if not isOpened then
		G_Prompt:showTip(commit)
		return
	end
	local popupGiftCode = require("app.ui.popup.PopupGiftCode").new()
	popupGiftCode:openWithAction()
end

function PopupPlayerDetail:_initOfflineAccountRows()
	if not (OFFLINE_MODE and G_OfflineDB and self._nodeTab4 and self._imageSwitch and self._btnSwitch and self._textSwitch) then
		return
	end
	local descCreate = "Buat akun baru di server ini (maks. 60 akun/server)."
	local btnCreateLabel = "Buat Akun"
	local descPick = "Pilih atau salin (clone) akun lain yang ada di server ini."
	local btnPickLabel = "Pilih Akun"

	if self._offlineAccountRowsInited then
		if self._textOfflineCreate then
			self._textOfflineCreate:setString(descCreate)
			UIHelper.adaptLabelContent(self._textOfflineCreate, 540, 42, 22, cc.TEXT_ALIGNMENT_LEFT)
		end
		if self._btnOfflineCreate then
			self._btnOfflineCreate:setString(btnCreateLabel)
		end
		if self._textOfflinePick then
			self._textOfflinePick:setString(descPick)
			UIHelper.adaptLabelContent(self._textOfflinePick, 540, 42, 22, cc.TEXT_ALIGNMENT_LEFT)
		end
		if self._btnOfflinePick then
			self._btnOfflinePick:setString(btnPickLabel)
		end
		return
	end

	local ok, err = pcall(function()
		local rowParent = self._imageSwitch:getParent() or self._nodeTab4
		local swX, swY = self._imageSwitch:getPosition()
		local swSize = self._imageSwitch:getContentSize()
		local rowH = (swSize and swSize.height and swSize.height > 0) and swSize.height or 84
		local swAnchorY = self._imageSwitch:getAnchorPoint().y or 0.5
		local bindY = self._imageBind and self._imageBind:getPositionY() or (swY + 96)
		local origStep = bindY - swY
		if origStep <= 20 then
			origStep = rowH + 12
		end

		-- Pastikan 2 baris baru tidak bertabrakan dengan _textTips maupun _btnDelete di bagian bawah Tab 4
		local stepY = origStep
		local tipsY = self._textTips and self._textTips:getPositionY() or nil
		local delY = self._btnDelete and self._btnDelete:getPositionY() or nil
		local bottomFloor = nil
		if tipsY and delY then
			bottomFloor = math.max(tipsY + 22, delY + 46)
		elseif tipsY then
			bottomFloor = tipsY + 22
		elseif delY then
			bottomFloor = delY + 46
		end

		local rowScaleY = 1.0
		local origTxtScaleY = self._textSwitch:getScaleY()
		local origBtnScaleY = self._btnSwitch:getScaleY()
		local yRow3 = swY - stepY
		local yRow4 = swY - stepY * 2
		if bottomFloor and bottomFloor < swY - 40 then
			local minY4 = bottomFloor + rowH * swAnchorY + 6
			if yRow4 < minY4 then
				-- Naikkan sedikit posisi baris jika perlu atau rapatkan jarak antar-baris secara proporsional
				local availSpan = bindY - minY4
				if availSpan > 120 then
					stepY = math.floor(availSpan / 3)
					local targetH = math.max(stepY - 6, 56)
					if targetH < rowH then
						rowScaleY = targetH / rowH
						if self._imageBind then
							self._imageBind:setScaleY(rowScaleY)
							if self._textBind and self._textBind:getParent() == self._imageBind then
								self._textBind:setScaleY(self._textBind:getScaleY() / rowScaleY)
							end
							if self._btnBind and self._btnBind:getParent() == self._imageBind then
								self._btnBind:setScaleY(self._btnBind:getScaleY() / rowScaleY)
							end
						end
						self._imageSwitch:setScaleY(rowScaleY)
						if self._textSwitch:getParent() == self._imageSwitch then
							self._textSwitch:setScaleY(self._textSwitch:getScaleY() / rowScaleY)
						end
						if self._btnSwitch:getParent() == self._imageSwitch then
							self._btnSwitch:setScaleY(self._btnSwitch:getScaleY() / rowScaleY)
						end
					end
					swY = bindY - stepY
					self._imageSwitch:setPositionY(swY)
					yRow3 = bindY - stepY * 2
					yRow4 = bindY - stepY * 3
				end
			end
		end

		local textInSwitch = (self._textSwitch:getParent() == self._imageSwitch)
		local btnInSwitch = (self._btnSwitch:getParent() == self._imageSwitch)
		local tx, ty = self._textSwitch:getPosition()
		local bx, by = self._btnSwitch:getPosition()
		local bScaleX = self._btnSwitch:getScaleX()
		local bScaleY = origBtnScaleY
		local bAnchor = self._btnSwitch:getAnchorPoint()
		local origSwY = self._imageSwitch:getPositionY()

		-- Jika _textSwitch / _btnSwitch bukan child dari _imageSwitch, ikut geser sesuai swY baru
		local function buildAccountRow(rowTag, yPos, descStr, btnStr, onClick)
			local row = self._imageSwitch:clone()
			row:setName(rowTag)
			row:setPosition(cc.p(swX, yPos))
			row:setScaleY(rowScaleY)
			row:setVisible(true)
			-- Bersihkan child teks/tombol bawaan jika ikut ter-clone
			local oldTxt = row:getChildByName("_textSwitch")
			if oldTxt then oldTxt:removeFromParent() end
			local oldBtn = row:getChildByName("_btnSwitch")
			if oldBtn then oldBtn:removeFromParent() end
			rowParent:addChild(row, self._imageSwitch:getLocalZOrder())

			local txt = self._textSwitch:clone()
			txt:setName(rowTag .. "_text")
			txt:setString(descStr)
			txt:setVisible(true)
			if textInSwitch then
				txt:setPosition(cc.p(tx, ty))
				txt:setScaleY(origTxtScaleY / rowScaleY)
				row:addChild(txt)
			else
				local tp = self._textSwitch:getParent() or self._nodeTab4
				txt:setPosition(cc.p(tx, ty + (yPos - origSwY)))
				txt:setScaleY(origTxtScaleY)
				tp:addChild(txt, self._textSwitch:getLocalZOrder())
			end
			UIHelper.adaptLabelContent(txt, 540, 42, 22, cc.TEXT_ALIGNMENT_LEFT)

			local btnNode = cc.CSLoader:createNode(Path.getCSB("CommonButtonLevel0Normal", "common"))
			cc.bind(btnNode, "CommonButtonLevel0Normal")
			btnNode:setName(rowTag .. "_btn")
			btnNode:setAnchorPoint(bAnchor)
			btnNode:setScaleX(bScaleX)
			btnNode:setScaleY(btnInSwitch and (bScaleY / rowScaleY) or bScaleY)
			btnNode:setString(btnStr)
			btnNode:addClickEventListenerEx(onClick)
			if btnInSwitch then
				btnNode:setPosition(cc.p(bx, by))
				row:addChild(btnNode)
			else
				local bp = self._btnSwitch:getParent() or self._nodeTab4
				btnNode:setPosition(cc.p(bx, by + (yPos - origSwY)))
				bp:addChild(btnNode, self._btnSwitch:getLocalZOrder())
			end
			return row, txt, btnNode
		end

		self._rowOfflineCreate, self._textOfflineCreate, self._btnOfflineCreate = buildAccountRow(
			"_imageOfflineCreate", yRow3, descCreate, btnCreateLabel,
			handler(self, self._onClickOfflineCreateAccount)
		)
		self._rowOfflinePick, self._textOfflinePick, self._btnOfflinePick = buildAccountRow(
			"_imageOfflinePick", yRow4, descPick, btnPickLabel,
			handler(self, self._onClickOfflinePickAccount)
		)
		self._offlineAccountRowsInited = true
		local logFn = release_print or print
		logFn(string.format("[PopupPlayerDetail] _initOfflineAccountRows OK bindY=%.1f swY=%.1f y3=%.1f y4=%.1f tipsY=%s delY=%s scaleY=%.2f",
			bindY, swY, yRow3, yRow4, tostring(tipsY), tostring(delY), rowScaleY))
	end)
	if not ok then
		local logFn = release_print or print
		logFn("[PopupPlayerDetail] ERROR _initOfflineAccountRows: " .. tostring(err))
	end
end

function PopupPlayerDetail:_onClickOfflineCreateAccount(sender)
	if not (OFFLINE_MODE and G_OfflineDB) then
		return
	end
	local curSid = G_OfflineDB:getCurrentServerId() or G_OfflineDB:getLastServerId() or 1
	if G_OfflineDB:isDevServer(curSid) then
		G_Prompt:showTip("DEV-31 hanya memiliki 1 slot akun")
		return
	end
	local emptySlot = G_OfflineDB:getFreeSlot(curSid)
	if not emptySlot then
		G_Prompt:showTip("Semua slot akun di server ini sudah penuh (" .. tostring(G_OfflineDB:getMaxAccounts(curSid)) .. ")")
		return
	end
	G_OfflineDB:setPendingClone(curSid, nil)
	G_OfflineDB:setSelectedSlot(curSid, emptySlot)
	G_Prompt:showTip("Membuat akun baru di Slot #" .. tostring(emptySlot) .. "...")
	self:close()
	G_GameAgent:offlineSwitchAccount(true, curSid, emptySlot)
end

function PopupPlayerDetail:_onClickOfflinePickAccount(sender)
	self:_openOfflineAccountSlotPopup()
end

function PopupPlayerDetail:_openOfflineAccountSlotPopup()
	if not (OFFLINE_MODE and G_OfflineDB) then
		return false
	end
	local curSid = G_OfflineDB:getCurrentServerId() or G_OfflineDB:getLastServerId() or 1
	local curSlot = G_OfflineDB:getCurrentSlot()
	local okP, SlotPopup = pcall(require, "app.offline.ui.PopupOfflineAccountSlot")
	if not okP or not SlotPopup then
		return false
	end
	SlotPopup.show(curSid, function(pickedSlot)
		if pickedSlot == curSlot and G_OfflineDB:getAccount(curSid, pickedSlot) then
			return
		end
		self:close()
		G_GameAgent:offlineSwitchAccount(true, curSid, pickedSlot)
	end, {
		inGame = true,
		curSlot = curSlot,
		onBackToLogin = function()
			self:close()
			G_GameAgent:offlineSwitchAccount(false)
		end,
	})
	return true
end

function PopupPlayerDetail:_onSwidthAccount(sender)
	if OFFLINE_MODE and G_OfflineDB then
		self:close()
		G_GameAgent:offlineSwitchAccount(false)
		return
	end
	-- 国服切换账号
    local AgreementSetting = require("app.data.AgreementSetting")
    AgreementSetting.saveAgreementCN(false, "check")
    G_GameAgent:setIsLogout(true)
	local userName = G_GameAgent:getLoginUserName()
	G_StorageManager:save("old_user_name_data", {userName = userName})
	G_GameAgent:logoutPlatform()
end

function PopupPlayerDetail:_onSwidth(sender)
	-- PLAN FIX 20 (Bug 3B): Tombol asli Ganti Akun langsung kembali ke Layar Login / pilih server
	if OFFLINE_MODE and G_OfflineDB then
		self._bTimerStart = false
		self:close()
		G_GameAgent:offlineSwitchAccount(false)
		return
	end
	-- 切换账号
	self._bTimerStart = false
	local userName = G_GameAgent:getLoginUserName()
	G_StorageManager:save("old_user_name_data", {userName = userName})

	if LangUtils.isInternational() then
		G_NativeAgent:switchInCenter()
	else
		G_GameAgent:logoutPlatform()
	end
end

function PopupPlayerDetail:_onGameAnnounce(sender)
	-- 打开游戏公告
	--if ccexp.WebView then
		--local url = G_ConfigManager:getCurPopupUrl(true)
		--if url ~= nil and url ~= "" then
			--local PopupNotice = require("app.scene.view.login.PopupNotice")
			--PopupNotice:create(url, nil)
		--end
	--end
	local PopupNoticeLocal = require("app.scene.view.login.PopupNoticeLocal")
	local pop = PopupNoticeLocal.new()
	pop:openWithAction()
end

function PopupPlayerDetail:_onClickUserProtocol()
	G_Prompt:showTip(Lang.get("lang_function_not_open"))
end

-- 仙阶入口前往逻辑
function PopupPlayerDetail:_onOfficialClick(sender, eventType)
	if eventType == ccui.TouchEventType.ended then
		local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
		WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_OFFICIAL)
	end
end

-- 军团入口前往
function PopupPlayerDetail:_onGuildClick(sender, eventType)
	if eventType == ccui.TouchEventType.ended then
		local WayFuncDataHelper = require("app.utils.data.WayFuncDataHelper")
		WayFuncDataHelper.gotoModuleByFuncId(FunctionConst.FUNC_GUILD)
	end
end

-- 刷新仙阶和名字颜色
function PopupPlayerDetail:_refreshOfficialInfo()
	local officialInfo, officialLevel = G_UserData:getBase():getOfficialInfo()
	if officialLevel == 0 then
		self._imgOfficial:loadTexture(Path.getOfficalText("txt_official_1"))
	else
		self._imgOfficial:loadTexture(Path.getOfficalText(officialInfo.picture))
	end
	UIHelper.setOfficialTextColor(self._textPlayerName, officialLevel)

	self._imagePlayerName:setPositionX(self._imgOfficial:getPositionX() + self._imgOfficial:getContentSize().width / 2)
end

-- 点击tab，显示不同内容
function PopupPlayerDetail:_onClickTab(tabIndex)
	if self._tabIndex == tabIndex then
		return
	end
	self._bTimerStart = true

	local lastBtn = self._tabList[self._tabIndex].btnTab
	local lastLabel = self._tabList[self._tabIndex].tabLabel
	local lastNode = self._tabList[self._tabIndex].tabNode
	lastNode:setVisible(false)
	lastBtn:loadTexture(Path.getCommonButtonImage("tab_com_bl2"))
	lastLabel:setColor(Colors.getConfigColor("c2"))

	self._tabIndex = tabIndex
	local newBtn = self._tabList[self._tabIndex].btnTab
	local newLabel = self._tabList[self._tabIndex].tabLabel
	local newNode = self._tabList[self._tabIndex].tabNode
	newBtn:loadTexture(Path.getCommonButtonImage("tab_com_bl1"))
	newLabel:setColor(Colors.getConfigColor("c1"))
	newNode:setVisible(true)

    if tabIndex ~= TAB_LANGUAGE_SETTING then
        self._imageInfoDi:setTouchEnabled(false)
        self._imgLanguageChoose:setVisible(false)
    end
end

-- 点击高帧率模式
function PopupPlayerDetail:_onClickPowerModel()
	local lastModel = G_UserData:getUserSetting():getPowerModel()
	if not lastModel or lastModel == 0 then
		-- 之前省电关，现在省电开
		G_UserData:getUserSetting():recordPowerModel(1)
		logWarn("[ PopupPlayerDetail:_onClickPowerModel model 1 ]")
	else
		-- 之前省电开，现在省电关
		G_UserData:getUserSetting():recordPowerModel(0)
		logWarn("[ PopupPlayerDetail:_onClickPowerModel model 0 ]")
	end

	self:_updatePowerModel()
	cc.Director:getInstance():setAnimationInterval(1 / G_UserData:getUserSetting():getMainFrameMax())
end

-- 消息推送
function PopupPlayerDetail:_onClickNoticeModel()
	local lastModel = G_UserData:getUserSetting():getNoticeModel()
	if not lastModel or lastModel == 0 then
		-- 之前消息开，现在消息关
		G_UserData:getUserSetting():recordNoticeModel(1)
		G_NotifycationManager:cancelAllNotifycation()
	else
		-- 之前消息关，现在消息开
		G_UserData:getUserSetting():recordNoticeModel(0)
		G_NotifycationManager:registerNotifycation()
	end

	self:_updateNoticeModel()
end

-- 简易buff
function PopupPlayerDetail:_onClickEasyBuffModel()
	local lastModel = G_UserData:getUserSetting():getEasyBuffModel()
	if not lastModel or lastModel == 0 then
		-- 之前简易buff开，现在简易buff关
		G_UserData:getUserSetting():recordEasyBuffModel(1)
		G_NotifycationManager:cancelAllNotifycation()
	else
		-- 之前简易buff关，现在简易buff开
		G_UserData:getUserSetting():recordEasyBuffModel(0)
		G_NotifycationManager:registerNotifycation()
	end

	self:_updateEasyBuffModel()
end

-- 点击智能动画模式
function PopupPlayerDetail:_onClickPVModel()
	local lastModel = G_UserData:getUserSetting():getPVModel()
	if not lastModel or lastModel == 0 then
		-- 之前pv打开，现在关闭
		G_UserData:getUserSetting():recordPVModel(1)
		logWarn("[ PopupPlayerDetail:_onClickPVModel model 1 ]")
	else
		-- 之前pv关闭，现在打开
		G_UserData:getUserSetting():recordPVModel(0)
		logWarn("[ PopupPlayerDetail:_onClickPVModel model 0 ]")
	end

	self:_updatePVModel()
end

-- 点击音乐
function PopupPlayerDetail:_onClickMusic()
	local lastState = G_UserData:getUserSetting():getMusicState()
	if not lastState or lastState == 1 then
		-- 之前打开，现在关闭
		G_UserData:getUserSetting():recordMusicState(0)
		G_AudioManager:setMusicEnabled(false)
	else
		-- 之前关闭，现在打开
		G_UserData:getUserSetting():recordMusicState(1)
		G_AudioManager:setMusicEnabled(true)
	end

	G_UserData:getUserSetting():updateMusic()
	self:_updateMusicState()
end

-- 点击音效
function PopupPlayerDetail:_onClickSound()
	local lastState = G_UserData:getUserSetting():getSoundState()
	if not lastState or lastState == 1 then
		-- 之前打开，现在关闭
		G_UserData:getUserSetting():recordSoundState(0)
		G_AudioManager:setSoundEnabled(false)
	else
		-- 之前关闭，现在打开
		G_UserData:getUserSetting():recordSoundState(1)
		G_AudioManager:setSoundEnabled(true)
	end

	G_UserData:getUserSetting():updateMusic()
	self:_updateSoundState()
end

function PopupPlayerDetail:_onMusicIncrease(sender, eventType)
	local lastMusicValue = G_UserData:getUserSetting():getSettingValue("mus_volume")
	if lastMusicValue >= 1 then
		return
	end

	lastMusicValue = lastMusicValue + SETTING_OFFSET / 100
	if lastMusicValue > 1 then
		lastMusicValue = 1
	end
	G_UserData:getUserSetting():setSettingValue("mus_volume", lastMusicValue)
	G_AudioManager:setMusicVolume(lastMusicValue)
	self:_updateMusicState()
	self:_initSound()
end

function PopupPlayerDetail:_onMusicDecrease(sender, eventType)
	local lastMusicValue = G_UserData:getUserSetting():getSettingValue("mus_volume")
	if lastMusicValue <= 0 then
		return
	end

	lastMusicValue = lastMusicValue - SETTING_OFFSET / 100
	if lastMusicValue < 0 then
		lastMusicValue = 0
	end
	G_UserData:getUserSetting():setSettingValue("mus_volume", lastMusicValue)
	G_AudioManager:setMusicVolume(lastMusicValue)
	self:_updateMusicState()
	self:_initSound()
end

function PopupPlayerDetail:_onSoundIncrease(sender, eventType)
	local lastSoundValue = G_UserData:getUserSetting():getSettingValue("sou_volume")
	if lastSoundValue >= 1 then
		return
	end

	lastSoundValue = lastSoundValue + SETTING_OFFSET / 100
	if lastSoundValue > 1 then
		lastSoundValue = 1
	end
	G_UserData:getUserSetting():setSettingValue("sou_volume", lastSoundValue)
	G_AudioManager:setSoundVolume(lastSoundValue)
	self:_updateSoundState()
	self:_initSound()
end

function PopupPlayerDetail:_onSoundDecrease(sender, eventType)
	local lastSoundValue = G_UserData:getUserSetting():getSettingValue("sou_volume")
	if lastSoundValue <= 0 then
		return
	end

	lastSoundValue = lastSoundValue - SETTING_OFFSET / 100
	if lastSoundValue < 0 then
		lastSoundValue = 0
	end
	G_UserData:getUserSetting():setSettingValue("sou_volume", lastSoundValue)
	G_AudioManager:setSoundVolume(lastSoundValue)
	self:_updateSoundState()
	self:_initSound()
end

function PopupPlayerDetail:open()
    PopupPlayerDetail.super.open(self)
end

function PopupPlayerDetail:close()
    PopupPlayerDetail.super.close(self)
end

function PopupPlayerDetail:_onClickInfoDi()
    self._imageInfoDi:setTouchEnabled(false)
    self._imgLanguageChoose:setVisible(false)
	self._imgVoiceLangChoose:setVisible(false)
end

function PopupPlayerDetail:_onClickLanguageChoose()
    self._imageInfoDi:setTouchEnabled(true)

    self._imgLanguageChoose:setVisible(true)
	self._imgVoiceLangChoose:setVisible(false)
end

function PopupPlayerDetail:_onClickVoiceLangChoose()
	self._imageInfoDi:setTouchEnabled(true)

	self._imgVoiceLangChoose:setVisible(true)
	self._imgLanguageChoose:setVisible(false)
end

function PopupPlayerDetail:_onClickCopyUserId()
	G_NativeAgent:clipboard(self._textUserId:getString())
	
	G_Prompt:showTip(Lang.get("lang_gift_key_copy_success"))
end

function PopupPlayerDetail:_onClickBtnCNRule1()
	local Application = cc.Application:getInstance()
	local targetPlatform = Application:getTargetPlatform()
	if targetPlatform == cc.PLATFORM_OS_ANDROID then
		local Version = require("yoka.utils.Version")
		local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
		if appVersionNumber > 10338 and LangUtils.isChinese() then
			G_NativeAgent:showAgreement()
		else
			G_SceneManager:showDialog("app.scene.view.login.PopupSecretView", nil, nil, nil, 1)
		end
	else
		G_SceneManager:showDialog("app.scene.view.login.PopupSecretView", nil, nil, nil, 1)
	end
end

function PopupPlayerDetail:_onClickBtnCNRule2()
	local Application = cc.Application:getInstance()
	local targetPlatform = Application:getTargetPlatform()
	if targetPlatform == cc.PLATFORM_OS_ANDROID then
		local Version = require("yoka.utils.Version")
		local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
		if appVersionNumber > 10338 and LangUtils.isChinese() then
			G_NativeAgent:showAgreement()
		else
			G_SceneManager:showDialog("app.scene.view.login.PopupSecretView", nil, nil, nil, 3)
		end
	else
		G_SceneManager:showDialog("app.scene.view.login.PopupSecretView", nil, nil, nil, 3)
	end
end

function PopupPlayerDetail:_onClickPrivacySetting()
    local PopupPermissionSetting = require("app.scene.view.playerDetail.PopupPermissionSetting")
    local popupPermissionSetting = PopupPermissionSetting.new()
    popupPermissionSetting:openWithAction()
end
function PopupPlayerDetail:_onClickBtnWeChatBound()
	local pop = require("app.scene.view.welfare.weChatBound.PopupWeChatBound").new()
	pop:openWithAction()
end

return PopupPlayerDetail
