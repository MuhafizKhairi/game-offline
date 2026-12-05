local ViewBase = require("app.ui.ViewBase")
local LoginView = class("LoginView", ViewBase)

local AgreementSetting = require("app.data.AgreementSetting")
local scheduler = require("cocos.framework.scheduler")
local Version = require("yoka.utils.Version")
local UIPopupHelper = require("app.utils.UIPopupHelper")
local AudioConst = require("app.const.AudioConst")
local LangUtils = require("app.utils.LangUtils")
local NativeConst = require("app.const.NativeConst")
local PopupNoticeLocal = require("app.scene.view.login.PopupNoticeLocal")
local FunctionCheck = require("app.utils.logic.FunctionCheck")
local MainUIHelper = require("app.scene.view.main.MainUIHelper")
local MainSceneConst    = require("app.const.MainSceneConst")
local EffectHelper = require("app.effect.EffectHelper")
local PopupAlert = require("app.ui.popup.PopupAlert")
local StoryChatHelper = require("app.scene.view.storyChat.StoryChatHelper")

local fileUtils = cc.FileUtils:getInstance()

local NOTICE_DELAY_TIME     = 4         -- 最多3秒，等待公告

local NOTICE_ALERT_ALWAYS 	= 2 		-- 公告一直弹
local NOTICE_ALERT_ONCE 	= 1 		-- 公告弹一次
local NOTICE_ALERT_NONE 	= 0			-- 公告不弹
--local NOTICE_ALERT_ALWAYS 	= "always" 		-- 公告一直弹
--local NOTICE_ALERT_ONCE 	= "one" 		-- 公告弹一次
--local NOTICE_ALERT_NONE 	= "off"			-- 公告不弹

local COPYRIGHT_CN = "备案查询：https://beian.miit.gov.cn/ 健康游戏忠告：抵制不良游戏，拒绝盗版游戏。注意自我保护，谨防受骗上当。适度游戏益脑，沉迷游戏伤身。合理安排时间，享受健康生活。"

--
function LoginView:ctor(autoLogin,doNotShowSdkLogin,backToLogin)
    self._autoLogin = autoLogin
    self._doNotShowSdkLogin = doNotShowSdkLogin
    self._backToLogin = backToLogin
    self._install = {}
    self._updateState = {}

    local resource = {
        file = Path.getCSB("LoginView", "login"),
        size = G_ResolutionManager:getDesignSize(),
        binding = {
            _panelPrivacyTouch = {
                events = {{event = "touch", method = "_onClickPrivacyAgreement"}}
            },
            _panelServiceTouch = {
                events = {{event = "touch", method = "_onClickServiceAgreement"}}
            },
            _beian = {
                events = {{event = "touch", method = "_onClickBeian"}}
            }
        }
    }

    LoginView.super.ctor(self, resource)
end
--
function LoginView:isRootScene()
    return true
end
--
function LoginView:onCreate()
	G_UserData:getUserSetting():updateMusic()
	
    local classBG = "app.scene.view.login.LoginBG1"
	
	self._imgCover:setVisible(false)
	
	if CC_DESIGN_RESOLUTION.width == 1136 then
		self._imgLogo:setPositionX(80)
	end
	
	-- todo Jerry 这里暂时没有版号，版号设置""
    self._textCopyrightInfo2:setString("")
    
    local isCheck = AgreementSetting.isAgreementCheck("check")
    local isPrivacy = AgreementSetting.isAgreementCheck(AgreementSetting.getPrivacyWords())
	local targetPlatform = cc.Application:getInstance():getTargetPlatform()
	if LangUtils.isChinese() then
        local isCheckCN = AgreementSetting.getAgreementSettingCN()
		if not AgreementSetting.isExistAgreementSettingCN() then
			--第一次
            local Version = require("yoka.utils.Version")
            local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
            if appVersionNumber > 20029 then
                self._checkBoxPrivacy:setSelected(false)
            else
                AgreementSetting.saveAgreementCN(true, "check")
                self._checkBoxPrivacy:setSelected(true)
            end
		else
            self._checkBoxPrivacy:setSelected(isCheckCN)
		end
	elseif LangUtils.isVietnam() then
		local isCheckVN = AgreementSetting.getAgreementSettingVN()
		if not AgreementSetting.isExistAgreementSettingVN() then
			--第一次
			self._checkBoxPrivacy:setSelected(isCheckVN)
		else
			self._checkBoxPrivacy:setSelected(isCheckVN)
		end
	elseif LangUtils.isEastAsian() then
		local isCheckCN = false
		if self._backToLogin then
			isCheckCN = true
		else
			isCheckCN = AgreementSetting.getAgreementSettingCN()
		end
		self._checkBoxPrivacy:setSelected(isCheckCN)
	else
		self._checkBoxPrivacy:setSelected(isCheck and isPrivacy)
		AgreementSetting.saveAgreementIsCheck(true, "check")
		AgreementSetting.saveAgreementIsCheck(true, AgreementSetting.getPrivacyWords())
	end
    self._checkBoxPrivacy:addEventListener(handler(self, self._onClickCheckBox))

    self._loginBG = require(classBG).create()
    self._loginBG:setPosition(G_ResolutionManager:getDesignCCPoint())
    self:addChild(self._loginBG, -1)

    self._loginView = require("app.scene.view.login.StartView").new(self)
    self:addChild(self._loginView)
    self._loginView:setVisible(false)

    self._updateView = require("app.scene.view.login.UpdateView").create()
    self:addChild(self._updateView)
    self._updateView:setVisible(false)

    self:_formatMultiLanguage()
	
	self:_sendCustomEvent()
	
	--if self._autoLogin then
		--local screenHight = 640
		--local screenWidth = 1400
		--self._touchPanel = ccui.Layout:create()
		--self._touchPanel:setPosition(cc.p(screenWidth * 0.5, screenHight * 0.5))
		--self._touchPanel:setContentSize(cc.size(screenWidth, screenHight))
		--self._touchPanel:setAnchorPoint(cc.p(0.5, 0.5))
		--self._touchPanel:setTouchEnabled(true)
		--self._touchPanel:setSwallowTouches(true)
		--self:addChild(self._touchPanel)
	--end
	
	self._langChannel = LangUtils.getLanguageVersion()	-- 国内还是海外
	if LangUtils.isChinese() or LangUtils.isVietnam() or LangUtils.isEastAsian() then
		self._nodeCopyrightInfo3:setVisible(true)
	else
		self._nodeCopyrightInfo3:setVisible(false)
	end
	-- 海外版，默认选择同意了隐私协议
	if LangUtils.isChinese() then
		--self._textCopyrightInfoCN:setString(COPYRIGHT_CN)
		self._textCopyrightInfoCN:setVisible(true)
		self._beian:setVisible(true)
		
        if G_GameAgent:isLogin() then
            local isCheckCN = AgreementSetting.getAgreementSettingCN()
            if isCheckCN then
                self._nodeAgreementContent:setVisible(false)
            else
                self._nodeAgreementContent:setVisible(true)
            end
        else
            self._nodeAgreementContent:setVisible(false)
        end
	elseif LangUtils.isVietnam() or LangUtils.isEastAsian() then
        self._beian:setVisible(false)
        if G_GameAgent:isLogin() then
            self._nodeAgreementContent:setVisible(true)
        else
            self._nodeAgreementContent:setVisible(false)
        end
		self._textCopyrightInfoCN:setVisible(false)
		self._textCopyrightInfo:setVisible(false)
		self._textCopyrightInfo2:setVisible(false)
	else
        self._beian:setVisible(false)
		AgreementSetting.saveAgreementIsCheck(true, "check")
		AgreementSetting.saveAgreementIsCheck(true, AgreementSetting.getPrivacyWords())
		self._textCopyrightInfoCN:setVisible(false)
		
		self._nodeAgreementContent:setVisible(false)
	end
	
	self:_preLoadMainSkin()
	self:_preloadData()
end
function LoginView:_preloadData()
	local PetDataHelper = require("app.utils.data.PetDataHelper")
	PetDataHelper.refreshPetMaps()
end

--预加载主城皮肤
function LoginView:_preLoadMainSkin()
	local mainSkinId = G_StorageManager:load("main_skin_id")
	if not mainSkinId then
		return 
	end
	local mainBgId = MainUIHelper.getMainBgIndexBySkinId(mainSkinId)
	local bgSettings = MainUIHelper.getMainLevelBgConfigs()
	local bgSetting = bgSettings[mainBgId]
	local cacheSpines = {}
	for i, value in ipairs(bgSetting) do
		if value.res_type == MainSceneConst.TYPE_EFFECT then
			local movingFile = "ui_moving/"..value.res_name..".json"
			local data = EffectHelper.decodeJsonFile(movingFile)
			for k, v in pairs(data) do
				if string.find(k,"spine_") then
					local content = string.split(k,"_")
					if content[1] == "spine" then
						table.insert(cacheSpines,content[2])
					end
				end
			end
		end
	end
	local spineIndex = 0
	for _,spineName in ipairs(cacheSpines) do
		local src = Path.getEffectSpine(spineName)
		local ret = G_SpineManager:addSpineAsync(src, 1, function ()
				spineIndex = spineIndex + 1
				if spineIndex >= #cacheSpines then
					G_SpineManager:removeSpineLoadHandlerByTarget(self)
				end
			end, self,true)
	end
end

function LoginView:_sendCustomEvent()
	-- 安装自定义事件
	local history = G_StorageManager:load("custom_event_save")
	history = history or {}
	if not history["app_install"] then
		crashPrint("<G_NativeAgent:eventCustom send custom App Installs event>")
		G_NativeAgent:eventCustom("AT_First_Open","App Installs")
	end

	history["app_install"] = true
	G_StorageManager:save("custom_event_save",history)
end

-- 多语言后，需要适配
function LoginView:_formatMultiLanguage()
    local totalWidth = 0

    local checkBoxWidth = self._checkBoxPrivacy:getContentSize().width * self._checkBoxPrivacy:getScale()
    totalWidth = totalWidth + checkBoxWidth
    for i = 1, 4 do
        local labelWidth = self["_multiText"..i]:getContentSize().width
        totalWidth = totalWidth + labelWidth
    end

    self._checkBoxPrivacy:setPositionX(-totalWidth/2 + checkBoxWidth/2)

    local curWidth = checkBoxWidth/2 + 1
    local curPosX = self._checkBoxPrivacy:getPositionX()
    for i = 1, 4 do
        self["_multiText"..i]:setPositionX(curPosX + curWidth)
        curWidth = curWidth + self["_multiText"..i]:getContentSize().width + 1
    end

    self._panelPrivacyTouch:setPositionX(self._multiText2:getPositionX())
    self._panelPrivacyTouch:setContentSize(self._multiText2:getContentSize())

    self._panelServiceTouch:setPositionX(self._multiText4:getPositionX())
    self._panelServiceTouch:setContentSize(self._multiText4:getContentSize())
end

function LoginView:_initAgreementContent()
	local description = Lang.get("lang_login_agreement_ea")
	local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
	local UTF8 = require("app.utils.UTF8")
	local elements = ParseRichTextStringHelp.parse(description, {
		defaultSize = 18,
		defaultColor = Colors.getConfigColor("at41"),
		outLineColor = Colors.getConfigOutlineColor("at41"),
		outLineSize = 1})
	local maxWidth = 600
	local curWidth = 0
	local curHeight = 0
	local clickIndex = 0
	local list = {}
	local item = ccui.Layout:create()
	for i, info in ipairs(elements) do
		local msg = info.msg
		local label = ccui.Text:create()
		label:setAnchorPoint(0,1)
		label:setFontName(Path.getCommonFont())
		label:setColor(info.color)
	    label:enableOutline(info.outlineColor, 1) 
		label:setFontSize(18)
		local touch = false
		if string.find(msg,"click_") then
			touch = true
			msg = string.gsub(msg,"click_","")
			msg = string.gsub(msg,"_click","")
		end
		label:setString(msg)
		local labelSize = label:getContentSize()
		if labelSize.width + curWidth > maxWidth then
			-- 超宽了，需要拆分
			if touch then
				clickIndex = clickIndex + 1
			end
			local strTable = UTF8.utf8ToTable(msg)
			for i, str in ipairs(strTable) do
				local newLabel = ccui.Text:create()
				newLabel:setAnchorPoint(0,1)
				newLabel:setFontName(Path.getCommonFont())
				newLabel:setColor(info.color)
				newLabel:setString(str)
				newLabel:setFontSize(18)
				item:addChild(newLabel)
				local newSize = newLabel:getContentSize()
				if newSize.width + curWidth > maxWidth then
					curWidth = 0
					curHeight = curHeight - newSize.height
				end
				newLabel:setPosition(curWidth,curHeight)
				curWidth = curWidth + newSize.width
				table.insert(list,newLabel)
				if touch then
					local panel = ccui.Layout:create()
					newLabel:addChild(panel)
					newLabel.clickIndex = clickIndex
					panel:setTouchEnabled(true)
					panel:setContentSize(newSize)
					panel:addClickEventListener(function()
						self:_onClickAgreement(newLabel.clickIndex)
					end)
				end
			end
		else
			label:setPosition(curWidth,curHeight)
			item:addChild(label)
			table.insert(list,label)
			curWidth = curWidth + labelSize.width
			if touch then
				clickIndex = clickIndex + 1
				local panel = ccui.Layout:create()
				label:addChild(panel)
				label.clickIndex = clickIndex
				panel:setTouchEnabled(true)
				panel:setContentSize(labelSize)
				panel:addClickEventListener(function()
					self:_onClickAgreement(label.clickIndex)
				end)
			end
		end
	end
	item:setContentSize(cc.size(maxWidth,-curHeight))
	for i, v in ipairs(list) do
		v:setPositionY(v:getPositionY() - curHeight)
	end
	self._nodeAgreementContent:addChild(item)
	item:setPosition(cc.p(self._checkBoxPrivacy:getPositionX() + 32, curHeight / 2 - 12))
end
--
function LoginView:onEnter()
	self._hasClickEnterBtn = false
	
	StoryChatHelper.storyChatCaches = {}
	
	local sharedScheduler = cc.Director:getInstance():getScheduler()
	sharedScheduler:setTimeScale(1)
	G_AssistantManager:clear()
	
	FunctionCheck.clearCache()

    G_SceneManager:getRunningScene():setGaussianEnabled(false)
    G_TouchEffect:start()
    G_ServiceManager:stop()
		
	self:_initListener()
    self._signalSdkVersion = G_SignalManager:add(SignalConst.EVENT_SDK_CHECKVERSION, handler(self, self._onInitSDK))
    self._signalVersionUpdate =
        G_SignalManager:add(SignalConst.EVENT_LOGIN_VERSION_UPDATE, handler(self, self._onRefreshConfig))
    self._signalAgreeSecret =
        G_SignalManager:add(SignalConst.EVENT_AGREE_SECRET, handler(self, self._onRefreshCheckBoxService))
	
	self._signalSdkLogout = G_SignalManager:add(SignalConst.EVENT_SDK_LOGOUT, handler(self, self._onSdkLogout))
	self._signalSdkLogin = G_SignalManager:add(SignalConst.EVENT_SDK_LOGIN, handler(self, self._onSdkLogin))
	
	self._signalExtraBaseFailed = G_SignalManager:add(SignalConst.EVENT_EXTRA_BASE_FAILED, handler(self,self._onEventExtraBaseFailed))
	self._signalAppToForground = G_SignalManager:add(SignalConst.EVENT_APP_TO_FORGROUND, handler(self,self._onEventAppToForground))
	self._signalCheckPrivacy = G_SignalManager:add(SignalConst.EVENT_DO_CHECK_PRIVACY, handler(self,self._onEventCheckPrivacy))
	
	self._signalNative = G_NativeAgent.signal:add(handler(self, self._onNativeCallback))
	
    self:initSDK()
	
	
    if LangUtils.isEastAsian() then
        self:_imageLogoUpdateEA()
    else
	self._imgLogo:loadTexture(Path.getLanguagePath("ui2/text/login/logo.png"))
    end
	if LangUtils.isChinese() then
		self._imgLogo:setPositionX(30)
    elseif LangUtils.isVietnam() then
        self._imgLogo:setPositionY(500)
	end
	
	self._underLogin = true
	
	G_TopLevelNode:removeHongmengWaterMark()
	G_TopLevelNode:removePurchaseWaterMark()
	G_TopLevelNode:cacheMainViewSpine()
	G_UserData:cacheConfigs()
    G_NativeAgent:preEvent("80", "进入游戏登入界面")
end
function LoginView:_imageLogoUpdateEA()
    if G_NativeAgent:isJpKr() then
        if Lang.lang == Lang.KR then
            self._imgLogo:loadTexture("res/i18n/kr/ui2/text/login/logo.png")
            self._imgLogo:ignoreContentAdaptWithSize(true)
        else
            self._imgLogo:loadTexture("res/i18n/jp/ui2/text/login/logo.png")
            self._imgLogo:ignoreContentAdaptWithSize(true)
        end
    elseif G_NativeAgent:isHkTw() then
        self._imgLogo:loadTexture("res/i18n/tw/ui2/text/login/logo.png")
        self._imgLogo:ignoreContentAdaptWithSize(true)
    end
end
--
function LoginView:onExit()
	self:_removeListener()
	if self._signalSdkVersion then
	self._signalSdkVersion:remove()
    self._signalSdkVersion = nil
	end
	if self._signalVersionUpdate then
    self._signalVersionUpdate:remove()
    self._signalVersionUpdate = nil
	end
	if self._signalAgreeSecret then
    self._signalAgreeSecret:remove()
    self._signalAgreeSecret = nil
	end
	
	if self._signalExtraBaseFailed then
	self._signalExtraBaseFailed:remove()
	self._signalExtraBaseFailed = nil
	end
	if self._signalAppToForground then
		self._signalAppToForground:remove()
		self._signalAppToForground = nil
	end
	if self._signalCheckPrivacy then
		self._signalCheckPrivacy:remove()
		self._signalCheckPrivacy = nil
	end

    if self._signalLoadNoticeUrlFinish then
        self._signalLoadNoticeUrlFinish:remove()
        self._signalLoadNoticeUrlFinish = nil
    end

    if self._signalCloseNoticeAlert then
        self._signalCloseNoticeAlert:remove()
        self._signalCloseNoticeAlert    = nil
    end

    if self._hotPatchSignal then
        self._hotPatchSignal:remove()
        self._hotPatchSignal    = nil
    end

    if self._noUpdateSignal then
        self._noUpdateSignal:remove()
        self._noUpdateSignal    = nil
    end

    if self._hotPatchBeginSignal then
        self._hotPatchBeginSignal:remove()
        self._hotPatchBeginSignal   = nil
    end
	
	if self._signalNative then
		self._signalNative:remove()
		self._signalNative = nil
	end
	
	if self._signalSdkLogout then
		self._signalSdkLogout:remove()
		self._signalSdkLogout = nil
	end
	if self._signalSdkLogin then
		self._signalSdkLogin:remove()
		self._signalSdkLogin = nil
	end
	
	self._underLogin = false
end

function LoginView:_initListener()
	G_SignalManager:beginCache(self.__cname)
		G_SignalManager:add(SignalConst.EVENT_GET_ROLE_LIST_SUCCESS, handler(self,self._onEventGetRoleListSuccess))
	G_SignalManager:endCache()
end

function LoginView:_removeListener()
	G_SignalManager:removeCache(self.__cname)
end

function LoginView:_onNativeCallback(data)
	crashPrint("LoginView:_onNativeCallback")
	local event = data.event
	local ret = data.ret
	local param = data.param
	
	crashPrint("event is "..tostring(event)..", ret is "..tostring(ret))
	
	if event == NativeConst.SDKLoginResult then
		if ret == NativeConst.STATUS_SUCCESS then
			crashPrint("LoginView:_onNativeCallback status success")
			self:runAction(cc.Sequence:create(cc.DelayTime:create(0.02),cc.CallFunc:create(function()
				-- 延迟1帧，等待GameAgent初始化topUserid
				if not G_GameAgent:getTopUserId() then
					crashPrint("[No top user id, not need requrest notice!!!]")
					return
				end

				crashPrint("[Have top user id, need request notice state first.]")
				self:_requestNoticeState()
			end)))
		end
	end
end

--
function LoginView:showVersion()
    print("[ LoginView:showVersion ]")
    local resVersion = VERSION_RES
    local version = "a "..cc.Application:getInstance():getVersion() .. ":" .. BUILD_NUM .. "_" .. resVersion .." r "

	if G_GameAssetManager:isExtraAssetExist() then
		print("[ LoginView:showVersion isAssetExtraExist ]")
		local strExtraCode  = G_GameAssetManager:getExtraBaseVersion()
		version     = version .. strExtraCode
	else
		version     = version .. "0.0.0"
	end
	version = version .. "_" .. G_ConfigManager:getExtraVersion()

    self._labelVersion:setString(version)
    self._labelVersion:setVisible(true)
end

--
function LoginView:showLoginView(notShowNotice)
    crashPrint("[ LoginView:showLoginView ]")
    if not notShowNotice then
        self:showLoginNotice()
    end
	
	G_TopLevelNode:setDownloadBallVisible(true)
	
	--self._loginBG:setUpdateState(false)
    
    self._loginView:showView()
    self._updateView:hideView()
    
	if LangUtils.isChinese() or LangUtils.isVietnam() or LangUtils.isEastAsian() then
		self._nodeCopyrightInfo3:setVisible(true)
	else
		self._nodeCopyrightInfo3:setVisible(false)
	end
	self._imgCover:setVisible(self._langChannel == LangUtils.LANGVERSION_CHINESE)
    self._labelVersion:setVisible(true)
    -- 推送进入登录界面事件
    G_NativeAgent:eventEnterLogin()
end

--
function LoginView:showUpdateView(version)
	self._imgCover:setVisible(true)
	G_TopLevelNode:setDownloadBallVisible(false)
	
	--self._loginBG:setUpdateState(true)
	
    self._loginView:hideView()
    self._updateView:showView(version)
	
    self._nodeCopyrightInfo3:setVisible(false)
    self._labelVersion:setVisible(false)
end

function LoginView:_onSdkLogout()
	self._checkBoxPrivacy:setSelected(false)
	if LangUtils.isVietnam() or LangUtils.isChinese() or LangUtils.isEastAsian() then
		--if G_NativeAgent:isRecord() then
			--return
		--end
		self._nodeAgreementContent:setVisible(false)
		AgreementSetting.saveAgreementVN(false, "check")
		AgreementSetting.saveAgreementCN(false, "check")
		local scheduler = require("cocos.framework.scheduler")
		scheduler.performWithDelayGlobal(function()
			G_GameAgent:openLoginPlatform()
		end, 1.0)
	end
end
function LoginView:_onSdkLogin()
	if LangUtils.isVietnam() or LangUtils.isEastAsian() then
        self._nodeAgreementContent:setVisible(true)
    elseif LangUtils.isChinese() then
        local isCheckCN = AgreementSetting.getAgreementSettingCN()
        if isCheckCN then
            self._nodeAgreementContent:setVisible(false)
        else
            self._nodeAgreementContent:setVisible(true)
        end
	end
end

function LoginView:setClickEnterBtn(state)
	print("LoginView:setClickEnterBtn state "..tostring(state))
	self._hasClickEnterBtn = state
end

function LoginView:isHasClickEnterBtn()
	return self._hasClickEnterBtn
end

function LoginView:showNoticeAlert()
    crashPrint("LoginView:showNoticeAlert")
    -- 主动点击
	if G_SceneManager:getRunningScene():getPopupByName("PopupNotice") then
		return
	end
	local pop = PopupNoticeLocal.new(self._noticeConfig,self,function()
		self._loginView:setObtainGonggaoState(true)
	end)
	pop:openWithAction()
end

function LoginView:saveNoticeConfig(noticeCfg)
	self._noticeConfig = noticeCfg
end

function LoginView:showLoginNotice()
    crashPrint("[ LoginView:showLoginNotice ]")
	G_GameAgent:openLoginPlatform()
end

function LoginView:_requestNoticeState()
	if self._requestStateDone then
		return
	end
	
	self._requestStateDone = true

	-- [OFFLINE] BATCH_2 / Plan 5 : tidak ada server pengumuman (HTTP) -> lewati.
	-- Pengumuman tetap bisa dibuka manual lewat tombol Gonggao (PopupNoticeLocal).
	if OFFLINE_MODE then
		return
	end

	self._noticeTimeBegin = os.clock()
	
    local noticeStateUrl    = G_ConfigManager:getNoticeStateUrl()
	
	print("LoginView:_requestNoticeState noticeStateUrl is "..noticeStateUrl)

    local xhr = cc.XMLHttpRequest:new()
    xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
    xhr:open("GET", noticeStateUrl)

    local function onReadyStateChange()
		print("LoginView:_requestNoticeState onReadyStateChange 111")
		if not self._underLogin then
			print("[LoginView:_requestNoticeState onReadyStateChange not in login 222]")
			return
		end
		
		local curTime = os.clock()
		if curTime - self._noticeTimeBegin > NOTICE_DELAY_TIME then
			print("LoginView:_requestNoticeState onReadyStateChange time out 333")
			self._loginView:setObtainGonggaoState(true)
			return
		end
		
		print("LoginView:_requestNoticeState onReadyStateChange 444")
        if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
            if xhr.response ~= nil and xhr.response ~= "" then
                local ret = json.decode(xhr.response)

                if ret ~= nil and ret.code ~= nil and ret.code == 0 then
                    local stateData     = ret.data
					print("LoginView:_requestNoticeState onReadyStateChange 555")
					dump(stateData,nil,1000)
                    if stateData.is_alert ~= nil then
						
						if stateData.is_alert == NOTICE_ALERT_ALWAYS then
							-- 一直弹
							print("LoginView:_requestNoticeState alert always")
							self:_requestWebJsonContent(true)
						elseif stateData.is_alert == NOTICE_ALERT_ONCE then
							print("LoginView:_requestNoticeState alert once")
							-- 只弹一次
							local noticeId = stateData.id or 0
							noticeId = tostring(noticeId)
							local alertBefore = self:_checkNoticeAlert(noticeId)
							print("LoginView:_requestNoticeState alertBefore "..tostring(alertBefore))
							if alertBefore then
								-- 当前公告id之前有弹出过，不弹了
								self:_requestWebJsonContent(false)
							else
								-- 当前公告id之前没有弹出过，弹
								self:_saveNoticeAlert(noticeId)
								self:_requestWebJsonContent(true)
							end
						else
							-- 不弹
							if stateData.is_alert == true then
								-- 老版本的，是true,false
								self:_requestWebJsonContent(true)
							else
								self:_requestWebJsonContent(false)
							end
						end
                    end
                end
            end
        end
    end

    xhr:registerScriptHandler(onReadyStateChange)
    xhr:send()
end

function LoginView:_requestWebJsonContent(autoPop)
	if self._hasClickEnterBtn or OFFLINE_MODE then
		return
	end
	local url = G_ConfigManager:getCurPopupUrl()

	print("LoginView:_requestWebJsonContent url is "..url)

	local xhr = cc.XMLHttpRequest:new()
	xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
	xhr:open("GET", url)

	local function onReadyStateChange()
		print("LoginView:_requestWebJsonContent onReadyStateChange 111")
		if not self._underLogin then
			print("[LoginView:_requestWebJsonContent onReadyStateChange not in login 222]")
			return
		end
		
		if self._hasClickEnterBtn then
			return
		end

		print("LoginView:_requestWebJsonContent onReadyStateChange 444 time Pass ")
		if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
			if xhr.response ~= nil and xhr.response ~= "" then
				local ret = json.decode(xhr.response)

				if ret ~= nil and ret.code ~= nil and ret.code == 0 then
					local stateData     = ret.data
					print("LoginView:_requestWebJsonContent onReadyStateChange 555")
					dump(stateData,nil,1000)
					
					self._noticeConfig = stateData
						
					local curTime = os.clock()
					if autoPop and (curTime - self._noticeTimeBegin <= NOTICE_DELAY_TIME) then
						print("LoginView:_requestWebJsonContent onReadyStateChange show alert")
						self:showNoticeAlert()
					else
						self._loginView:setObtainGonggaoState(true)
					end
				end
			end
		end
	end

	xhr:registerScriptHandler(onReadyStateChange)
	xhr:send()
end

-- 初始化sdk
function LoginView:initSDK()
    -- 如果已经初始化SDK完成，直接获取GM前端配置
    if G_GameAgent:isInit() == true then
        self:freshConfig()
    else
        G_GameAgent:initSDK()
    end
end

-- 初始化sdk返回处理
function LoginView:_onInitSDK()
    -- 标记sdk已经初始化完成，防止内更新后再次初始化sdk
    self:freshConfig()
end

-- 刷新前端配置
function LoginView:_onRefreshConfig()
    self._loginView:hideView()
    self:freshConfig()
end

-- 刷新隐私协议的按钮
function LoginView:_onRefreshCheckBoxService()
    self._checkBoxPrivacy:setSelected(AgreementSetting.isAgreementCheck())
end

-- 刷新GM前端配置
function LoginView:freshConfig()
    --
    G_ConfigManager.signal:addOnce(
        function(event, opId, opgameId)
			
			local curSceneName = G_SceneManager:getRunningSceneName()
			if curSceneName ~= "login" then
				return
			end
            --
            if G_ConfigManager:isAppstore() then
                local params = {
                    hideWeixin = "true",
                    hideQQ = "true",
                    boundIdCardType = "1",
                    payEnvironment = "1"
                }
                G_NativeAgent:setPluginParams("TopSdkUserYokaAppstore", params)
            end
            if event == "success" then
                G_GameAssetManager:checkExtra()
                self:checkAppVersion()
				self:showVersion()
				self:changeLanguage()
				self._loginView:changeLanguage()
				self._loginView:updateVn18Node()
                if LangUtils.isEastAsian() then
                    self:_imageLogoUpdateEA()
                end
				self._multiText1:setVisible(not LangUtils.isEastAsian())
				self._multiText2:setVisible(not LangUtils.isEastAsian())
				self._multiText3:setVisible(not LangUtils.isEastAsian())
				self._multiText4:setVisible(not LangUtils.isEastAsian())
				self._panelPrivacyTouch:setTouchEnabled(not LangUtils.isEastAsian())
				self._panelServiceTouch:setTouchEnabled(not LangUtils.isEastAsian())
				if LangUtils.isEastAsian() then
					self:_initAgreementContent()
				else
					local TextParameterHelper = require("app.utils.TextParameterHelper")
					self._multiText1:setString(TextParameterHelper:getEditorKey("myReadAll"))
					self._multiText2:setString(TextParameterHelper:getEditorKey("youkayinsi"))
					self._multiText3:setString(TextParameterHelper:getEditorKey("andText"))
					self._multiText4:setString(TextParameterHelper:getEditorKey("youkatongxinzhengxieyi"))
					self:_formatMultiLanguage()
				end
            else
                local callback = function()
                    self:freshConfig()
                end
                local str = Lang.get("lang_config_manager_refresh_fail")
                UIPopupHelper.popupOkDialog(nil, str, callback)
            end
        end
    )

    print("freshConfig")
    G_ConfigManager:fresh(true)
end

-- 检查整包版本号
function LoginView:checkAppVersion()
    --读取完配置后建立分包下载管理器

    local latestRunCode = G_ConfigManager:getRunCode()
    local currentRunCode = G_NativeAgent:getRunCode()
    if currentRunCode < latestRunCode then
        -- 检查runcode,如果runcode小于GM前端配置视为失效版本
        local callback = function()
			os.exit()
            return true
        end
        UIPopupHelper.popupOkDialog(nil, G_ConfigManager:getRunCodeDesc(), callback, Lang.get("wozhidaole_text"))
        return
    end

    local latestAppVersion = G_ConfigManager:getAppVersion()
    local currentAppVersion = G_NativeAgent:getAppVersion()

    local r = Version.compare(latestAppVersion, currentAppVersion)
    if r == Version.LATEST then
        local platform = G_NativeAgent:getNativeType()
        local appVersionUrl = G_ConfigManager:getAppVersionUrl()
        local appVersionDesc = G_ConfigManager:getAppVersionDesc()
        local appVersionType = G_ConfigManager:getAppVersionType()
        if appVersionType == "json" then
            local appVersionData = json.decode(appVersionUrl)
            if appVersionData then
                if appVersionData[platform] ~= nil then
                    appVersionUrl = appVersionData[platform]["url"]
                    appVersionType = appVersionData[platform]["type"]
                end
            end
        end
        --
        if appVersionUrl ~= nil and appVersionUrl ~= "" and appVersionType ~= nil and appVersionType ~= "" then
            local callback = function()
                if platform == "ios" then
                    G_NativeAgent:openURL(appVersionUrl)
                elseif platform == "android" then
                    if appVersionType == "download" then
						local function notEnoughSpackCallback()
							--重新检查版本
							G_TopLevelNode:runAction(cc.Sequence:create(
									cc.DelayTime:create(0.1),
									cc.CallFunc:create(function ()
											self:checkAppVersion()
										end)))
						end
						--剩余容量小于1G
						if G_NativeAgent:getFreeDiskSize() < 1024 then
							G_TopLevelNode:runAction(cc.Sequence:create(
									cc.DelayTime:create(0.1),
									cc.CallFunc:create(function ()
											local UIPopupHelper = require("app.utils.UIPopupHelper")
											UIPopupHelper.popupOkDialog(nil, "剩余空间不足1G，请释放空间后重试", notEnoughSpackCallback, "重试")
										end)))
						else
							G_NativeAgent:downloadApk(appVersionUrl)
						end
                    else
                        G_NativeAgent:openURL(appVersionUrl)
						return true
                    end
                end
            end
            local tip = Lang.get("found_new_version_text")
            if appVersionDesc ~= nil and appVersionDesc ~= "" then
                tip = appVersionDesc
            end

            UIPopupHelper.popupOkDialog(nil, tip, callback, Lang.get("now_update_text"))
        else
            UIPopupHelper.popupOkDialog(
                nil,
                Lang.get("app_update_error_text"),
                function()
                end,
                Lang.get("wozhidaole_text")
            )
        end
    else
        self:checkResVersion()
    end
end

-- 检查GM后台配置版本号
function LoginView:checkResVersion()
    print("[ LoginView:checkResVersion 1 ]")
    
    if not self._noUpdateSignal then
        self._noUpdateSignal = G_GameAssetManager.noUpdateSignal:addOnceWithPriority(
        function(event)
            if event == "hotpatch_no_update" then
                -- 无需更新，打开登陆界面
                if G_GameAssetManager:verifyPatchBase() and G_GameAssetManager:verifyPatchExtra() then
                    self:showLoginView(self._doNotShowSdkLogin)
                else
                    self:_resVerifyFailedProc()
                end
            end
        end,10)
    end
    
    if not self._hotPatchBeginSignal then
        self._hotPatchBeginSignal = G_GameAssetManager.hotPathBeginSignal:add(
            function(event,assetId,totalSize,callback)
                -- 检查到新版本需要更新
                local txt = string.format(Lang.get("login_update_hint"), totalSize)
                print("new version file size = " .. totalSize)

                local popupCallback = function()
                    G_NativeAgent:preEvent("40", "开始更新")
                    G_GameAssetManager:setExtraAutoState(true)
                    self:showUpdateView(assetId)
                    self._updateView:setTotalSize(totalSize)
                    if callback then
                        callback()
                    end
                end

                -- wifi下或者更新<10M，不弹窗，直接更新
                if totalSize < 10 or G_NativeAgent:getNetworkType() == "wifi" then
                    popupCallback()
                    return
                end

                local title     = Lang.get("lang_system_title_update")
                local btnStr    = Lang.get("lang_system_update_btn_str")
                UIPopupHelper.popupOkDialog(title, txt, popupCallback,btnStr)
            end
        )
    end

    G_GameAssetManager:checkHotPatch()

    if not self._hotPatchSignal then
        self._hotPatchSignal = G_GameAssetManager.signal:add(
            function(event, eventCode, assetId,params)
                self:_onHotPatchUpdateEvent(event, eventCode, assetId,params)
            end
        )
    end
end

function LoginView:_resVerifyFailedProc()
    local callbackOk = function()
        G_GameAssetManager:removePatches()
    end
    local callbackCancel = function()
        G_NativeAgent:exitGame()
    end
    
    local popupAlert = require("app.ui.popup.PopupAlert2").new(
        Lang.get("common_title_notice"),
        nil,
        callbackCancel,
        callbackOk,
        nil,
        cc.TEXT_ALIGNMENT_CENTER,
        false
    )
    popupAlert:setLineVisible(false)
    popupAlert:showCancelBtn()
    popupAlert:setIsCloseWithOutCallBack(true)
    popupAlert:setBtnStr(Lang.get("common_btn_name_cancel"),Lang.get("common_btn_sure"))
    popupAlert:setParseText(Lang.get("lang_update_verify")) --游戏文件校检失败，点击重试尝试解决此问题
    popupAlert:openWithAction()
    popupAlert:changeOkAndCancelPosition()
    popupAlert:setTextYOffset(-15)
end

function LoginView:_onHotPatchUpdateEvent(event, eventCode, assetId,params)
    print("[ LoginView:_onHotPatchUpdateEvent event "..tostring(event).." ]")
    if event == "hotpatch" then
        -- 参考LoginView:onUpdateEvent
        if eventCode == HotPatchManager.EventCode.UPDATE_PROGRESSION then
            self:_showUpdateProgression(assetId,params)
        elseif eventCode == HotPatchManager.EventCode.ERROR_UPDATING then
            self:_showErrorUpdating()
        elseif eventCode == HotPatchManager.EventCode.UPDATE_FINISHED then
            self:_showUpdateFinished(params)
        elseif eventCode == HotPatchManager.EventCode.ERROR_DECOMPRESS then
			self:_showDecompressError(params.errorCode)
		elseif eventCode == HotPatchManager.EventCode.ERROR_MD5 then
			self:_showMd5Error(params.message)
		elseif eventCode == HotPatchManager.EventCode.CORRECT_MD5 then
        end
	elseif event == "update_hot_patch_size" then
		local size = params.size
		self._updateView:setTotalSize(size)
	elseif event == "extra" then
		if eventCode == AssetExtrasManager.EventCode.ERROR_UPDATING then
			
		end
    end
end

function LoginView:_onEventExtraBaseFailed(event)
	local failedInfo = G_GameAssetManager:getExtraBaseFailedInfo()
	if not failedInfo.extraError then
		return
	end
	local data = json.encode(failedInfo)

	if not CONFIG_SHOW_EXTRA_BASE_FAILED then
		return
	end
	if not self._extraBaseFailedLabel then
		self._extraBaseFailedLabel = cc.Label:createWithTTF(data,Path.getCommonFont(),20)
		self._extraBaseFailedLabel:setColor(cc.c3b(255,255,255))
		self._extraBaseFailedLabel:setAnchorPoint(0.5,1)
		self._extraBaseFailedLabel:setPosition(700,640)
		self._extraBaseFailedLabel:setWidth(1000)

		self:addChild(self._extraBaseFailedLabel)
	end
end

--
function LoginView:reloadModule()
    self._updateView:setProgressString(Lang.get("login_update_reload"))
	if self._loginBG._videoPlayerEx then
		self._loginBG._videoPlayerEx:stopVideo()
		self._loginBG._videoPlayerEx = nil
	end
	if self._loginBG._videoNode then
		self._loginBG._videoNode:removeAllChildren()
	end
	G_AudioManager:stopMusic()
    G_GameAgent:reloadModule()
end

function LoginView:_onClickCheckBox(sender)
	if LangUtils.isVietnam() then
		if sender:isSelected() then
			G_NativeAgent:eventCustom("AT_Check_Privacy", "勾选隐私协议")
			G_GameAgent:vietnamCheckProfile()
		end
		AgreementSetting.saveAgreementVN(sender:isSelected(), "check")
    elseif LangUtils.isChinese() then
        if sender:isSelected() then
            G_NativeAgent:eventCustom("AT_Check_Privacy", "勾选隐私协议")
        end
        AgreementSetting.saveAgreementCN(sender:isSelected(), "check")
	elseif LangUtils.isEastAsian() then
		AgreementSetting.saveAgreementCN(sender:isSelected(), "check")
	else
    AgreementSetting.saveAgreementIsCheck(sender:isSelected(), "check")
    AgreementSetting.saveAgreementIsCheck(sender:isSelected(), AgreementSetting.getPrivacyWords())
	end
end

function LoginView:_onClickAgreement(clickIndex)
	local index = 1
	if clickIndex == 1 then
		index = 2
	end
	local PopupAgreement = require("app.scene.view.playerDetail.PopupAgreement")
	local popupAgreement = PopupAgreement.new(index)
	popupAgreement:openWithAction()	
end

function LoginView:_onClickPrivacyAgreement(sender)
    --G_SceneManager:showDialog("app.scene.view.login.PopupSecretView", nil, nil, nil, 1)
	if LangUtils.isVietnam() then
		local PopupPrivacy = require("app.scene.view.privacy.PopupPrivacy")
		local popup = PopupPrivacy.new("https://dieukhoan.vngcorp.mobi")
		popup:openWithAction()
	elseif LangUtils.isEastAsian() then
		local PopupAgreement = require("app.scene.view.playerDetail.PopupAgreement")
		local popupAgreement = PopupAgreement.new(2)
		popupAgreement:openWithAction()
    elseif LangUtils.isChinese() then
        G_GameAgent:popupCNRule(1)
	end
end

function LoginView:_onClickServiceAgreement(sender)
    --G_SceneManager:showDialog("app.scene.view.login.PopupSecretView", nil, nil, nil, 3)
	if LangUtils.isVietnam() then
		local PopupPrivacy = require("app.scene.view.privacy.PopupPrivacy")
		local popup = PopupPrivacy.new("https://taydu.vnggames.net/content/gioi-thieu/dieu-khoan-su-dung.html")
		popup:openWithAction()
	elseif LangUtils.isEastAsian() then
		local PopupAgreement = require("app.scene.view.playerDetail.PopupAgreement")
		local popupAgreement = PopupAgreement.new(1)
		popupAgreement:openWithAction()
    elseif LangUtils.isChinese() then
        G_GameAgent:popupCNRule(3)
	end
end

function LoginView:_onClickBeian(sender)
    --G_SceneManager:showDialog("app.scene.view.login.PopupSecretView", nil, nil, nil, 3)
	if LangUtils.isChinese() then
        G_NativeAgent:openURL("https://beian.miit.gov.cn")
	end
end

function LoginView:isAutoLogin()
	return self._autoLogin == true
end

function LoginView:_checkNoticeAlert(noticeId)
	print("LoginView:_checkNoticeAlert noticeId is "..tostring(noticeId))
	local history = G_StorageManager:load("login_notice_alert_once")
	dump(history,nil,100)
	if not history then
		return false
	end
	
	if not history[noticeId] then
		return false
	end
	
	return true
end

function LoginView:_saveNoticeAlert(noticeId)
	local history = G_StorageManager:load("login_notice_alert_once")
	history = history or {}
	history[noticeId] = true
	G_StorageManager:save("login_notice_alert_once",history)
end


function LoginView:_getLanguageFilePath(filePath)
	if not filePath or filePath == "" then
		return false
	end
	if Lang.lang == Lang.CN then
		return true,filePath
	end
	local content = string.split(filePath,"/")
	local languagePath = "res/i18n/"..Lang.lang.."/"
	if content[2] == "res" then
		for i = 3, #content do
			languagePath = languagePath..content[i]
			if i ~= #content then
				languagePath = languagePath.."/"
			end
		end
	else
		for i = 2, #content do
			languagePath = languagePath..content[i]
			if i ~= #content then
				languagePath = languagePath.."/"
			end
		end
	end


	if fileUtils:isFileExist(languagePath) then
		return true,languagePath
	end

	local languagePath2 = "res/i18n/".."en".."/"
	if content[2] == "res" then
		for i = 3, #content do
			languagePath2 = languagePath2..content[i]
			if i ~= #content then
				languagePath2 = languagePath2.."/"
			end
		end
	else
		for i = 2, #content do
			languagePath2 = languagePath2..content[i]
			if i ~= #content then
				languagePath2 = languagePath2.."/"
			end
		end
	end
	-- print("[ Path.getLanguagePath cnPath "..cnPath..", languagePath "..languangePath.." ]")
	if cc.FileUtils:getInstance():isFileExist(languagePath2) then
		return true, languagePath2
	end
	return true, filePath
end

-- 新增内容
function LoginView:_onEventAppToForground()
	print("LoginView:_onEventAppToForground 111")
	if self._isErrorUpdating then
		print("LoginView:_onEventAppToForground error updating.")
		self:_showErrorUpdating()
		self._isErrorUpdating = nil
	end

	if self._updateProgressionData then
		print("LoginView:_onEventAppToForground update progression.")
		local assetId = self._updateProgressionData.assetId
		local params = self._updateProgressionData.params
		self:_showUpdateProgression(assetId,params)
		self._updateProgressionData = nil
	end
	if self._updateFinishData then
		print("LoginView:_onEventAppToForground update finish.")
		self:_showUpdateFinished(self._updateFinishData)
		self._updateFinishData = nil
	end
end

-- 勾选隐私协议
function LoginView:_onEventCheckPrivacy()
    self._checkBoxPrivacy:setSelected(true)
    G_NativeAgent:eventCustom("AT_Check_Privacy", "勾选隐私协议")
    if LangUtils.isVietnam() then
        G_GameAgent:vietnamCheckProfile()
        AgreementSetting.saveAgreementVN(true, "check")
    elseif LangUtils.isChinese() then
        AgreementSetting.saveAgreementCN(true, "check")
    end
    
end

-- 显示更新错误
function LoginView:_showErrorUpdating()
    G_NativeAgent:eventCheckversionFailed()
    local txt = Lang.get("login_update_error")
    local callback = function()
        G_GameAssetManager:removeTempFile()
        self._install = {}
        self._updateState = {}
        self:checkResVersion()
    end
    local title     = Lang.get("lang_system_title_tips")
    UIPopupHelper.popupOkDialog(title, txt, callback,nil,true)
end
-- 显示更新进度
function LoginView:_showUpdateProgression(assetId,params)
    print("assetId = " .. assetId .. ", percent = " .. params.percent)

    if params and params.name and params.name == "base" then
        G_TopLevelNode:setDownloadBallVisible(false)
    end

    local isUpdate = true
    if self._install[assetId] then
        isUpdate = false
    else
        if not self._updateState[assetId] then
            isUpdate = true
            self._updateState[assetId] = params.percent
        else
            if self._updateState[assetId] > params.percent then
                self._install[assetId] = true
                isUpdate = false
            else
                self._updateState[assetId] = params.percent
                isUpdate = true
            end
        end
    end

    if isUpdate then
        print("[ updateview set percent "..params.percent.." ]")
        self._updateView:setPercent(params.percent,nil,params.name)
    else
        print("install assets")
        self._updateView:setPercent(params.percent,Lang.get("login_update_install"))
    end
end

-- 显示更新完成
function LoginView:_showUpdateFinished(params)
    if G_GameAssetManager:verifyPatchBase() and G_GameAssetManager:verifyPatchExtra() then
        G_NativeAgent:eventCheckversionSucceed()
        if params and params.notReload == true then
            -- 只更新extra，不需要重新走登录
            print("[ not reload, just show start view and hide update view ]")
            self._install = {}
            self._updateState = {}
            self:showLoginView(true)
        else
            -- 更新完成，重新加载游戏
            print("[ need reload module ]")
            self:reloadModule()
        end
    else
        self:_resVerifyFailedProc()
    end
end
-- 显示解压错误
function LoginView:_showDecompressError(errorCode)
	print("LoginView:_showDecompressError")
	self._updateView:setPercent(0, Lang.get("login_update_install") .. tostring(errorCode))
end

-- 显示md5错误
function LoginView:_showMd5Error()
	print("LoginView:_showMd5Error")
	local txt = Lang.get("lang_login_md5_error") 
	local callback = function()
		self._install = {}
		self._updateState = {}
		self:checkResVersion()
	end
	local title     = Lang.get("lang_system_title_update")
	UIPopupHelper.popupOkDialog(title, txt, callback,nil,true)
end

function LoginView:_onEventGetRoleListSuccess(event)
	self._loginView:checkPlayerBackVisible()
	self._loginView:setObtainRoleListState(true)
end

function LoginView:showAgreementEastAsian(confirmCallback)
	local function callback()
		AgreementSetting.saveAgreementCN(true)
		self._checkBoxPrivacy:setSelected(true)
		confirmCallback()
	end
	
	local PopupAgreementEA = require("app.scene.view.login.PopupAgreementEA")
	local pop = PopupAgreementEA.new(callback)
	pop:open()
end

return LoginView
