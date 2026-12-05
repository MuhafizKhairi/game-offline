
local UIHelper  = require("yoka.utils.UIHelper")
local ViewBase = require("app.ui.ViewBase")
local StartView = class("StartView", ViewBase)
local UIPopupHelper = require("app.utils.UIPopupHelper")
local PopupServerList = require("app.scene.view.login.PopupServerList")
local DebugStartConst = require("app.const.DebugStartConst")
local ServerListDataHelper  = require("app.scene.view.login.ServerListDataHelper")
local LangUtils = require("app.utils.LangUtils")
local AudioConst = require("app.const.AudioConst")
local scheduler = require("cocos.framework.scheduler")
local AgreementSetting = require("app.data.AgreementSetting")
local FantasyReserHelper = require("app.scene.view.fantasyServer.reser.FantasyReserHelper")

local SERVER_TYPE_NUM = 9  

local btnOrder = {
	{name = "_buttonGongGao"},
	{name = "_buttonAIHelp"},
	{name = "_buttonFix"},
	{name = "_buttonLogoutAccount"},
	{name = "_buttonSwitch"},
    {name = "_buttonUnbind"},
}
--
function StartView:ctor(parent)
    self._parent    = parent

	local resource = {
		file = Path.getCSB("StartView", "login"),
		size = G_ResolutionManager:getDesignSize(),
		binding = {
			-- _nodeEnter = {
			-- 	events = {{event = "touch", method = "onButtonEnter"}}
			-- },
			_btnUser = {
				events = {{event = "touch", method = "onButtonUser"}}
			},
			_btnServer = {
				events = {{event = "touch", method = "onButtonServer"}}
			},
			_buttonGongGao = {
				events = {{event = "touch", method = "_onGongGaoButton"}}
			},
			_buttonLogoutAccount = {
				events = {{event = "touch", method = "_onLogoutAccountButton"}}
			},
			_buttonDebug = {
				events = {{event = "touch", method = "_onDebugButton"}}
			},
            _buttonAgeTips = {
                events = {{event = "touch", method = "_onAgeTipsClick"}}
            },
			_buttonAIHelp = {
				events = {{event = "touch", method = "_onAIHelpClick"}}
			},
			_buttonSwitch = {
				events = {{event = "touch", method = "_onSwitchClick"}}	
			},
			_buttonFix = {
				events = {{event = "touch", method = "_onFixClick"}}	
			},
			_btnFantasyReser = {
				events = {{event = "touch", method = "_onFantasyReser"}}
			},
            _buttonUnbind = {
                events = {{event = "touch", method = "_onUnbind"}}
            }
			
			
		}
	}
	StartView.super.ctor(self, resource)
end

--
function StartView:onCreate()
    UIHelper.attachBtnPressAction(self._buttonGongGao)
    UIHelper.attachBtnPressAction(self._buttonLogoutAccount)
	UIHelper.attachBtnPressAction(self._buttonAIHelp)
	UIHelper.attachBtnPressAction(self._buttonSwitch)
	UIHelper.attachBtnPressAction(self._buttonUnbind)
	
	self._btnPlayerBack:addClickEventListener(handler(self,self._onClickPlayerBack))
	UIHelper.attachBtnPressAction(self._btnPlayerBack)
	
	self._textPlayerBack:setString(Lang.get("lang_player_back_label_11"),true)
	if Lang.lang == Lang.TH then
		self._textPlayerBack:setTextHorizontalAlignment(cc.TEXT_ALIGNMENT_CENTER)
	else
		UIHelper.adaptLabelContent(self._textPlayerBack,80,50,18,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	end
	
	
	
	self:_checkDebugButtonVisible()
	self._langChannel = LangUtils.getLanguageVersion()
	self._buttonAgeTips:setVisible(self._langChannel == LangUtils.LANGVERSION_CHINESE)
	
	self._imgKorea12:setVisible(LangUtils.isInternational() and Lang.lang == Lang.KR)

	if LangUtils.isInternational() then
		if LangUtils.isVietnam() then
			self._buttonAIHelp:setVisible(false)
		else
		self._buttonAIHelp:setVisible(true)
		end
		local platform  = G_NativeAgent:getNativeType()
		if(platform ~= "win32" and platform ~= "windows")then
			self._buttonLogoutAccount:setVisible(false)
		else
			self._buttonLogoutAccount:setVisible(true)
			self._buttonSwitch:setVisible(false)
		end
	end

    --self._panelEnterTouch:addTouchEventListener(handler(self,self.onButtonEnter))
    UIHelper.attachBtnPressAction(self._panelEnterTouch,nil,handler(self,self.onButtonEnter),AudioConst.CLICK_START_ENTER,true)

    self._labelServer:setString("")
    
    self._hasOldUserData    = false

    self._textChange:setString(Lang.get("lang_login_text_change"))
    UIHelper.adaptLabelContent3(self._textChange,76,22)

    self._textLogout:setString(Lang.get("lang_login_logout"))
    self._textGonggao:setString(Lang.get("lang_login_gonggao"))
	self._textAIHelp:setString(Lang.get("lang_login_aihelp"))

    UIHelper.adaptLabelContent(self._textGonggao,68,42,18,nil,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
    UIHelper.adaptLabelContent(self._textLogout,68,42,18,nil,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	UIHelper.adaptLabelContent(self._textAIHelp,68,42,18,nil,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	
    self:_doStartEnterAnimation()
	
	self._clickTimes = 0
	self._textDebug = ""
	
	-- 海外切换账号按钮，默认隐藏，等yoka sdk登陆成功后，再判断是否显示
	if LangUtils.isInternational() and G_UserData:getUserSetting():isUserLogin() then
		-- 海外版本，如果断线踢回登录，登录过角色就显示
		local platform  = G_NativeAgent:getNativeType()
		if(platform ~= "win32" and platform ~= "windows")then
			self._buttonSwitch:setVisible(true)
		else
			self._buttonSwitch:setVisible(false)
		end
	else
        if LangUtils.isEastAsian() then
            self._buttonSwitch:setVisible(true)
        else
		self._buttonSwitch:setVisible(false)
        end
	end
	
	if LangUtils.isVietnam() and not self._vn18Node then
		local center = G_ResolutionManager:getDesignCCPoint()
		local offset = 0
		if CC_DESIGN_RESOLUTION.width == 1136 then
			offset = 155
		end
		self._vn18Node = ccui.ImageView:create()
		self._vn18Node:loadTexture("i18n/vn/ui2/login/18age.png")
		self:addChild(self._vn18Node)
        self._vn18Node:setPosition(center.x - 310 + offset,center.y + 215)
        self._vn18Node:setVisible(false)
	end
	
	self._textPlayerBackTime:setVisible(false)
	self:_initEnterEffect()

	self._imageGoldenFantasy:setVisible(false)

	-- [OFFLINE] BATCH_2 / Plan 5 : tombol Ganti Akun selalu tampil (60 slot / server),
	-- tombol logout SDK disembunyikan (tidak ada akun Playbest).
	if OFFLINE_MODE then
		self._buttonSwitch:setVisible(true)
		self._buttonLogoutAccount:setVisible(false)
		self._buttonUnbind:setVisible(false)
		self:_sortBtn()
	end
end

-- [OFFLINE] buka popup pemilihan Slot 1..60 (DEV-31: Slot 1) untuk server terpilih
function StartView:_openOfflineAccountPopup()
	local server = G_GameAgent:getLoginServer()
	if not server then
		G_Prompt:showTip("Pilih server terlebih dahulu")
		return
	end
	local PopupOfflineAccountSlot = require("app.offline.ui.PopupOfflineAccountSlot")
	PopupOfflineAccountSlot.show(server:getServer(), function(slot)
		if tolua.isnull(self) then
			return
		end
		self:updateUserServer()
	end)
end


function StartView:updateVn18Node(bShow)
	if self._vn18Node then
		if G_ConfigManager:is18audit_vn() then
			if G_ConfigManager:get18audit_all_vn() == "1" then
				self._vn18Node:setVisible(true)
				G_TopLevelNode:setShowVN18(true)
			elseif G_ConfigManager:get18audit_all_vn() == "2" then
				self._vn18Node:setVisible(true)
				G_TopLevelNode:setShowVN18(false)
			elseif G_ConfigManager:get18audit_all_vn() == "3" then
				self._vn18Node:setVisible(true)
				G_TopLevelNode:setShowVN18(false)
			end
		else
			self._vn18Node:setVisible(false)
			G_TopLevelNode:setShowVN18(false)
		end
	end
end

function StartView:_initEnterEffect()
	G_EffectGfxMgr:createUIPlayGfx(self._btnEnter,"effect_jingruyouxi_xx",nil,nil,nil,self)
end

function StartView:_doStartEnterAnimation()
    local actions   = {}
    actions[1]      = cc.ScaleTo:create(1,1.05)
    actions[2]      = cc.ScaleTo:create(1,1)
    self._nodeEnter:runAction(cc.RepeatForever:create(cc.Sequence:create(actions)))
end

--
function StartView:onEnter()
	self._signalSdkLogin = G_SignalManager:add(SignalConst.EVENT_SDK_LOGIN, handler(self, self._onEventSdkLogin))
	self._signalSdkLogout = G_SignalManager:add(SignalConst.EVENT_SDK_LOGOUT, handler(self, self._onEventSdkLogout))
	self._signalRefreshServerList = G_SignalManager:add(SignalConst.EVENT_REFRESH_SERVER_LIST, handler(self,self._onEventRefreshServerList))
	self._signalServer = G_ServerListManager.signal:add(handler(self, self.onCheckUpdateList))
    self._signalOldUserDownloadExtra = G_SignalManager:add(SignalConst.EVENT_OLD_USER_DOWNLOAD_EXTRA,handler(self,self._onEventOldUserDownloadExtra))
    self._signalFinishGetExtraConfig = G_SignalManager:add(SignalConst.EVENT_FINISH_GET_EXTRA_CONFIG,handler(self,self._onEventFinishGetExtraConfig))
	
	G_ConfigManager.signal:addOnce(
		function(event, opId, opgameId)
			if tolua.isnull(self) then
				return
			end
			if event == "success" then
				local platform  = G_NativeAgent:getNativeType()
				if G_ConfigManager:isShowFix() and 
					(platform ~= "win32" and platform ~= "windows")then
					self._buttonFix:setVisible(true)
				else
					self._buttonFix:setVisible(false)
				end
                
                local Version = require("yoka.utils.Version")
                local version = Version.toNumber(G_NativeAgent:getAppVersion())
				if self._langChannel == LangUtils.LANGVERSION_CHINESE then
					local showCustomerService = G_ConfigManager:isShow_customer_service()
					if version > 10123 and showCustomerService then
						self._buttonAIHelp:setVisible(true)
					else
						self._buttonAIHelp:setVisible(false)
						self._buttonLogoutAccount:setPosition(cc.p(self._buttonAIHelp:getPosition()))
					end
					self:_updateBtnLogout()
				end
                if G_NativeAgent:isHarmonyNext() and version > 30000 then
                    self._buttonUnbind:setVisible(true)
                else
                    self._buttonUnbind:setVisible(false)
                end
				self:_sortBtn()
			else
				self._buttonFix:setVisible(false)
			end
		end
	)
end

--
function StartView:onExit()
	self._signalSdkLogin:remove()
	self._signalSdkLogin = nil
	self._signalSdkLogout:remove()
	self._signalSdkLogout = nil
	self._signalRefreshServerList:remove()
	self._signalRefreshServerList = nil
	self._signalServer:remove()
	self._signalServer = nil
    self._signalOldUserDownloadExtra:remove()
    self._signalOldUserDownloadExtra = nil   
	self._signalFinishGetExtraConfig:remove()
    self._signalFinishGetExtraConfig = nil
	
	self:_removeTimeHandler()
end

function StartView:onCleanup()
	G_EffectGfxMgr:clearSpriteFrames(self)
end

--
function StartView:showView()
	self:setVisible(true)
	self:updateUserName()
	self:checkUpdateList(false)
end

--
function StartView:hideView()
	self:setVisible(false)
end

function StartView:_onGongGaoButton()
	crashPrint("StartView:_onGongGaoButton")
	self._parent:showNoticeAlert()

	self:runAction(
		cc.Sequence:create(
			cc.DelayTime:create(5),
			cc.CallFunc:create(
				function ()
					self._clickTimes = 0
				end)))
	
	print("StartView:_onGongGaoButton self._clickTimes = " .. self._clickTimes)
	if self._clickTimes == 3 then
		self._debugScrollView:setVisible(false)
	elseif self._clickTimes == 5 then
		if CONFIG_SHOW_EXTRA_BASE_FAILED then
			self._debugScrollView:setVisible(true)
			local filePath  = cc.FileUtils:getInstance():getWritablePath() .. "startLogs.log"
			local logs = cc.FileUtils:getInstance():getStringFromFile(filePath)
			local label = cc.Label:createWithTTF(logs, Path.getCommonFont(), 18)
			label:setAlignment(cc.TEXT_ALIGNMENT_LEFT)
			label:setAnchorPoint(cc.p(0, 1))
			local size = label:getContentSize()
			label:setPosition(cc.p(0, size.height))
			self._debugScrollView:setInnerContainerSize(cc.size(size.width, size.height))
			local innerContainer = self._debugScrollView:getInnerContainer()
			innerContainer:addChild(label)
		end
	end
	self._clickTimes = self._clickTimes + 1
end

function StartView:_onEventOldUserDownloadExtra(event)
    print("[ StartView:_onEventOldUserDownloadExtra 1 ]")
    local extraData = G_GameAssetManager:getExtraData()
    if not extraData then
        local title     = Lang.get("lang_system_title_tips")
        local callback = function()
            G_GameAgent:reloadModule()
        end
        local UIPopupHelper     = require("app.utils.UIPopupHelper")
        UIPopupHelper.popupOkDialog(title, Lang.get("lang_download_error_full"), callback)
        return
    end 
	
	G_TopLevelNode:setDownloadBallVisible(false)
	
    print("[ StartView:_onEventOldUserDownloadExtra 2 popup download ]")
    local popupDownload = require("app.scene.view.download.PopupDownload").new(true,handler(self,self._doEnterGame))
    popupDownload:setName("PopupDownload")
    popupDownload:openWithAction()
end

function StartView:_onLogoutAccountButton(render)
	if OFFLINE_MODE then
		self:_openOfflineAccountPopup()
		return
	end
	logWarn("StartView:_onLogoutAccountButton " .. 1)
	local userName = G_GameAgent:getLoginUserName()
	if userName then
		G_StorageManager:save("old_user_name_data", {userName = userName})
	end
	G_GameAgent:loginPlatform()
end

--
function StartView:onCheckUpdateList(ret)
	print("onCheckUpdateList = " .. ret)
    if ret == "success" then
		print("StartView:onCheckUpdateList is open server list "..tostring(self._openServerList))
		if self._openServerList then
			G_SceneManager:showDialog(
				"app.scene.view.login.PopupServerList",
				nil,
				nil,
                function(server,loginNow,serverData)
					
					if serverData then
						G_RoleListManager:setReturnRole(true)
					end
					self._oldServerData     = server
					self._hasOldUserData    = true
					G_GameAgent:setLoginServer(server)
					self:updateUserServer()
					if loginNow then
						self:_onEnter(serverData ~= nil)
					end
					G_NativeAgent:guideEvent("10", "AT_SELECT_SERVER")--选择区服
					
				end
			)

            self._openServerList = false
		else
            self:updateUserServer()

            -- 根据本地固定账号，自动登录
            self:_checkAutoLogin()
			
			if self._parent:isAutoLogin() then
				G_GameAgent:goEnterGame(true)
			end
			
			--self._obtainServerListDone = true
			--self:_checkOldPlayerBack()
		end
	else
		--失败
		local callback = function()
			self:checkUpdateList()
		end
	
		local textBtn = Lang.get("login_update_button_title")
		local textContent = Lang.get("lang_get_server_list_failed")
		UIPopupHelper.popupOkDialog(nil, textContent, callback, textBtn)
	end
end

function StartView:_checkAutoLogin()
    local AccountData   = require("app.data.AccountData")
    local autoLogin     = AccountData.canAutoLogin()
    if autoLogin then
        AccountData.resetAuto()

        local fixServerId   = AccountData.getServerId()

        if fixServerId then
            local ServerListDataHelper  = require("app.scene.view.login.ServerListDataHelper")
            local serverList    = G_ServerListManager:getList()

            logWarn("[ 888888888888888888888888888 fixServerId "..fixServerId.." ]")
            dump(serverList,nil,100)

            for i, v in ipairs(serverList) do
                if v:getServer() == fixServerId then
                    G_GameAgent:setLoginServer(v)
                    break
                end
            end
        end

        self:onButtonEnter()
    end
end

function StartView:_updateBtnLogout()
	if G_GameAgent:getLoginUserName() ~= nil then
		self._buttonLogoutAccount:setVisible(true)
	else
		self._buttonLogoutAccount:setVisible(false)
	end
	
	self:_sortBtn()
end

function StartView:_sdkLoginedProc()
	print("[ StartView:_sdkLoginedProc ]")
	print(" G_GameAssetManager:isExtraConfigFinish() "..tostring(G_GameAssetManager:isExtraConfigFinish()))
	print("G_GameAgent:getTopUserId() "..tostring(G_GameAgent:getTopUserId()))
	local LangUtils = require("app.utils.LangUtils")
	local langVersion = LangUtils.getLanguageVersion()
	if langVersion == LangUtils.LANGVERSION_CHINESE then
		self:_updateBtnLogout()
	end
	if G_GameAssetManager:isExtraConfigFinish() and G_GameAgent:getTopUserId() then
		print("StartView:_sdkLoginedProc 111")
		G_WaitingMask:showWaiting(false)
		self:updateUserName()

		local function callback()
			if LangUtils.isVietnam() or LangUtils.isEastAsian() then
				--if not AgreementSetting.getAgreementSettingVN() then
					--G_Prompt:showTip(Lang.get("lang_secret_open_tips"))
				--end
			elseif LangUtils.isChinese() then
                local agreeCN = AgreementSetting.getAgreementSettingCN()
				if not agreeCN then
					G_Prompt:showTip(Lang.get("lang_secret_open_tips"))
				end
			end
		end

		local platform  = G_NativeAgent:getNativeType()
		if platform == "win32" or platform == "windows" then
			-- windows，不处理询问玩家是否“边下边玩”还是“稍后下载”
			callback()
			return
		end

		if G_GameAssetManager:checkExtraPackageAssetFinish() then
			-- 已经是整包了，不弹
			callback()
			return
		end

		if G_GameAgent:getTopUserId() and G_NativeAgent:getNetworkType() ~= "wifi" then
			-- GM开关打开，需要询问玩家下载（这时，如果是wifi会自动下，只是要询问下玩家；非wifi，不自动下载）
			
			if G_TopLevelNode:isDownloadBallVisible() and G_GameAssetManager:isExtraAuto() then
				callback()
				return
			end
			
			local popupDownload = require("app.scene.view.download.PopupDownload").new(false, callback)
			popupDownload:setName("PopupDownload")
			popupDownload:openWithAction()
		else
			-- GM开关关闭，不询问玩家是否下载，默认下载
			callback()
		end
	elseif not G_GameAssetManager:isExtraConfigFinish() then
		print("[ StartView:_sdkLoginedProc ] loading~~")
		G_WaitingMask:showWaiting(true)
	end
end

function StartView:_onEventFinishGetExtraConfig(event)
	print("[ StartView:_onEventFinishGetExtraConfig ]")
	self:_sdkLoginedProc()
end

-- top sdk登录完成
function StartView:_onEventSdkLogin()
	print("[ StartView:_onEventSdkLogin ]")
	self:_sdkLoginedProc()
	
	print("G_UserData:getUserSetting():isUserLogin() "..tostring(G_UserData:getUserSetting():isUserLogin()))
	if LangUtils.isInternational() and G_UserData:getUserSetting():isUserLogin() then
		-- 海外版本，并且已经绑定过账号了，才显示切换账号按钮
		self._buttonSwitch:setVisible(true)
	end
end

function StartView:_onEventSdkLogout()
	self:updateUserName()
	if OFFLINE_MODE then
		self._buttonSwitch:setVisible(true)
		return
	end
	if LangUtils.isVietnam() then
		self._buttonSwitch:setVisible(false)
    elseif LangUtils.isChinese() then
        G_NativeAgent:setAgreementStatus(0)
	end
end

--
function StartView:updateUserName()
	local str_name = G_GameAgent:getLoginUserName()
	--if str_name then
	--	self._buttonLogoutAccount:setVisible(true)
	--	self._labelUser:setString(str_name)
	--else
	--	self._buttonLogoutAccount:setVisible(false)
	--	self._labelUser:setString("")
	--end
	local LangUtils = require("app.utils.LangUtils")
	local langVersion = LangUtils.getLanguageVersion()
	if LangUtils.isInternational() then
		self._buttonLogoutAccount:setVisible(false)
		
		local platform = G_NativeAgent:getNativeType()
		if platform == "win32" or platform == "windows" then
			self._buttonLogoutAccount:setVisible(true)
		end
	end
end

--
function StartView:updateUserServer()
	local server = G_GameAgent:getLoginServer()
    if server then
        -- 当前选中的服务器，可能不是最新的状态，更新其状态
        local newServerData = G_ServerListManager:getServerById(server:getServer())
        if newServerData then
            G_GameAgent:updateLoginServerStatus(newServerData:getStatus())
        end

        local status    = server:getStatus()
		local statusIcon, showStatusIcon = Path.getServerStatusIcon(status)
		self._image_server_type:setVisible(showStatusIcon)
		if showStatusIcon then
			self._image_server_type:loadTexture(statusIcon)
		end
        local serverLabel = server:getName()
        if OFFLINE_MODE and G_OfflineDB then
            -- [OFFLINE] tampilkan slot akun aktif: "SEA-1 | Slot 3"
            serverLabel = serverLabel .. " | Slot " .. G_OfflineDB:getSelectedSlot(server:getServer())
        end
        self._labelServer:setString(serverLabel)

        if status >= 1 and status <= SERVER_TYPE_NUM then
            self._label_type:setString(Lang.get("lang_login_text_type_"..status))
        else
            self._label_type:setString(Lang.get("lang_login_text_type_1"))
        end

        -- 服务器名字适配
        UIHelper.adaptLabelContent3(self._labelServer,200,22)

        -- 服务器状态适配
        UIHelper.adaptLabelContent3(self._label_type,76,22)
		
		self:_checkServerFantasyState(server)
		
		self._enterSever = server
	else
		self._image_server_type:setVisible(false)
		self._labelServer:setString("")
	end
end

function StartView:_checkServerFantasyState(server)
	self._imageGoldenFantasy:setVisible(false)
	self._imageRebate:setVisible(false)
	self._imageFantasy:setVisible(false)
	if server:getFantasyserver() > 0 then
		local RealNameHelper = require("app.scene.view.login.RealNameHelper")
		self._imageFantasy:setVisible(true)
		self._textFantasy:setString(RealNameHelper.getFantasySerName(server:getFantasyserver()))
		UIHelper.adaptLabelContent3(self._textFantasy,76,18)
		self._textGoldenFantasy:setString(RealNameHelper.getFantasySerName(server:getFantasyserver()))
		UIHelper.adaptLabelContent(self._textGoldenFantasy, 100, 24, 18, cc.TEXT_ALIGNMENT_CENTER, cc.VERTICAL_TEXT_ALIGNMENT_CENTER)

		self._imageFantasy:setPositionX(self._labelServer:getPositionX() + self._labelServer:getContentSize().width * 0.5 + 10)
		-- 回归返利
		self._textRebate:setString(RealNameHelper.getFantasySerName(server:getFantasyserver()))
		UIHelper.adaptLabelContent3(self._textRebate,93,18)
		if server:getFantasyserver() == 101 then
			-- 仅服显示回归返利，不显示自在服标识
			self._imageFantasy:setVisible(false)
			self._imageRebate:setVisible(true)
			self._imageRebate:setPosition(cc.p(self._imageFantasy:getPosition()))
		elseif server:getFantasyserver() == 301 then
			self._imageFantasy:setVisible(false)
			self._imageGoldenFantasy:setVisible(true)
			self._imageGoldenFantasy:setPosition(cc.p(self._imageFantasy:getPosition()))
		end
	else
		self._imageFantasy:setVisible(false)
	end
end

--
function StartView:checkUpdateList(open)
	print("StartView:checkUpdateList open "..tostring(open))
	self._openServerList = open
	if G_ServerListManager:isCheckUpdate() then
		print("StartView:checkUpdateList 111")
		G_ServerListManager:checkUpdateList()
	else
		print("StartView:checkUpdateList 222")
		self:onCheckUpdateList("success")
	end
end

function StartView:_showErrorAlert(errorMsg)
    local popup =
		require("app.ui.popup.PopupAlert2").new(Lang.get("lang_system_title_tips"), errorMsg, nil)
	popup:onlyShowOkButton()
	popup:setName("offlineDialog")

    local okStr     = Lang.get("lang_common_button_confirm")
	popup:setCloseVisible(false)
	popup:setClickOtherClose(false)
	popup:setBtnStr(okStr)
	popup:openToOfflineLevel()
end

function StartView:_doEnterGame()
    G_AudioManager:playSoundWithId(AudioConst.SOUND_BUTTON_START_GAME)
    release_print("onButtonEnter")
	
    G_GameAgent:goEnterGame()
end

--
function StartView:onButtonEnter()

	self:_onEnter()
end

function StartView:_onEnter(isReturn)
	
	--print("[ Game start begin time is "..os.clock())
	local function clickEnterGame()
		G_NativeAgent:eventCustom("AT_enter_game", "enter_game") --点击登录进入游戏
		if G_ConfigManager:isForbid_tw() then
			if G_GatewayListManager:isAreaTW() then
				G_Prompt:showTip(Lang.get("lang_cur_area_not_allow_login"))
				return
			end
		end

		-- 登录时，设置动画间隔时间是1/100
		cc.Director:getInstance():setAnimationInterval(0.01)

		self._parent:setClickEnterBtn(true)
		self:_doEnterGame()
	end

	local agreeCN = AgreementSetting.getAgreementSettingCN()
	if LangUtils.isEastAsian() and not AgreementSetting.getAgreementSettingCN() then
		-- 如果是东亚版本，并且没有勾选默认隐私协议
		self._parent:showAgreementEastAsian(function()
				clickEnterGame()
			end)
		return
	end

	local enterSerData = self:_checkReturnServer()
	if enterSerData and not isReturn then

		self:_showReturnDialog(enterSerData,function ()
				G_RoleListManager:setReturnRole(true)
				clickEnterGame()
			end)
		--G_GameAgent:sendChooseReturnSer(enterSerData.role:getUuid(),enterSerData.role:getServer_id(),function ()

		--end)
	else
		clickEnterGame()
	end
	
end


function StartView:_showReturnDialog(data,callBack)

	local PopupAlert2 = require("app.ui.popup.PopupAlert2")
	local colorStr = Colors.getConfigColorId(string.lower(Colors.toHexNumStr(Colors.getOfficialColor(data.role:getOfficial_level()))))
	local name = "$" .. colorStr .. "_" .. data.role:getRole_name() .. "$"

	local pop = PopupAlert2.new(Lang.get("lang_return_sure"),nil,
		function()
			callBack()
		end)
	local fontSize = Lang.isLangChinese() and 18 or 16
	pop:setParseText(Lang.get("lang_return_dialog_text", {sever = data.server:getName(), name = name}),nil, {defaultSize = fontSize})
	pop:showCancelBtn()
	pop:setBtnStr(Lang.get("common_btn_ok"),Lang.get("common_btn_cancel"))
	--pop:setHorizontalAlignment(cc.TEXT_ALIGNMENT_CENTER)
	pop:open()


end

--
function StartView:onButtonUser()
	if OFFLINE_MODE then
		self:_openOfflineAccountPopup()
		return
	end
	G_GameAgent:loginPlatform()
end

--
function StartView:onButtonServer()
	print("StartView:onButtonServer time "..os.clock())
    self._oldServerData     = nil
	self:checkUpdateList(true)
	--local a = ""
	--self._adCode = "1001501100002"
	--if string.find(self._adCode, "auto") then
		--self._adCode = string.sub(self._adCode, 1, 18)
		--a = self._adCode
		--local c=  0
	--end
	--if string.len(self._adCode) > 13 then
		--self._adCode = string.sub(self._adCode, 1, 13)
	--end
end

--debug
function StartView:_checkDebugButtonVisible( )
	if not cc.FileUtils:getInstance():isFileExist("app/develop/debug/PopupDebugInGame.lua") then
		self._buttonDebug:setVisible(false)
		self._debugBg:setVisible(false)
		return
	end
	
	local DebugStartHelper = require("app.develop.debug.DebugStartHelper")
	local debugStr = cc.UserDefault:getInstance():getStringForKey("debugStart")
	self._debugList = self._debugList or clone(DebugStartConst.FuncList)
	--若没有debug字符传和config里面的一致
	if not debugStr then
		debugStr = ""
		local strTab = {}
		for i, v in ipairs(self._debugList) do
			local defaultValue = v.default()
			local str = "0"
			if defaultValue then
				str = "1"
			end
			local item = v.name..":"..str
			table.insert(strTab, item)
		end
		debugStr = table.concat( strTab, ";" )
		cc.UserDefault:getInstance():setStringForKey("debugStart",debugStr)
		cc.UserDefault:getInstance():flush()
	end
	local enable = CONFIG_GM_TOOL
	if debugStr:find("1") then
		self._buttonDebug:loadTextureNormal(Path.getDebugImage("debug_start1"))
	else
		self._buttonDebug:loadTextureNormal(Path.getDebugImage("debug_start0"))
	end
	if enable then
		DebugStartHelper.doDebugFunc(debugStr,self._debugList)
	end
	self._buttonDebug:setVisible(enable)
	self._debugBg:setVisible(enable)
end

function StartView:_onDebugButton(render)
	G_SceneManager:showDialog(
				"app.develop.debug.PopupDebugStart",
				nil,
				nil,
				self._debugList,
				function ()
					self:_checkDebugButtonVisible()
				end,
                true
			)
end

function StartView:_onAIHelpClick(sender)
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

function StartView:_onSwitchClick(sender)
	-- [OFFLINE] Switch Account = popup 60 slot lokal (bukan SDK switchInCenter)
	if OFFLINE_MODE then
		self:_openOfflineAccountPopup()
		return
	end
	if LangUtils.isInternational() then
		G_NativeAgent:switchInCenter()
	end
end

function StartView:_onFixClick(sender)
	local pop =
	require("app.ui.popup.PopupAlert2").new(
		Lang.get("common_title_notice"),
		Lang.get("lang_fix_tip"),
		function()
			G_GameAssetManager:fixResource()
		end,
		nil,nil,nil,nil,"PopupAlert3"
	)
	pop:showCancelBtn()
	pop:openWithAction()
	
end

function StartView:_onAgeTipsClick(sender)
    local pop       = require("app.scene.view.login.PopupAgeTips").new()
    pop:openWithAction()
	
	self:runAction(
		cc.Sequence:create(
			cc.DelayTime:create(5),
			cc.CallFunc:create(
				function ()
					self._clickTimes = 0
				end)))
	
	if self._clickTimes == 3 then
		self._debugScrollView:setVisible(false)
	elseif self._clickTimes == 6 then
		if CONFIG_GM_TOOL then
			self._debugScrollView:setVisible(true)
			local filePath  = cc.FileUtils:getInstance():getWritablePath()
			self:_dumpPath(filePath)
			local label = cc.Label:createWithTTF(self._textDebug, Path.getCommonFont(), 18)
			label:setAlignment(cc.TEXT_ALIGNMENT_LEFT)
			label:setAnchorPoint(cc.p(0, 1))
			local size = label:getContentSize()
			label:setPosition(cc.p(0, size.height))
			self._debugScrollView:setInnerContainerSize(cc.size(size.width, size.height))
			local innerContainer = self._debugScrollView:getInnerContainer()
			innerContainer:addChild(label)
		end
	end
	self._clickTimes = self._clickTimes + 1
end

-- 30秒刷新服务器列表
function StartView:_onEventRefreshServerList(event)
	print("StartView:_onEventRefreshServerList")
	self:updateUserServer()
end

function StartView:_dumpPath(path)
	if not cc.FileUtils:getInstance():isAbsolutePath(path) then
		path = cc.FileUtils:getInstance():fullPathForFilename(path)
	end
	local paths = cc.FileUtils:getInstance():listFiles(path)
	for i, v in ipairs(paths) do
		if i== 0 or i == 1 or i == 2 then
			
		else
			if cc.FileUtils:getInstance():isDirectoryExist(v) then
				self:_dumpPath(v)
			else
				if cc.FileUtils:getInstance():isFileExist(v) then
					self._textDebug = self._textDebug .. "\n" .. v
				end
			end
		end
	end
end


-- 
function StartView:_sortBtn()
	local index = 0
	for i = 1, #btnOrder do
		local item = btnOrder[i]
		local btn = self[item.name]
		if btn:isVisible() then
			index = index + 1
		end
		self[item.name]:setPositionY(565 - (index - 1) * 74)
	end
end

-- 判断幻想服逻辑
function StartView:_checkFantasyServer()
	FantasyReserHelper.requestRechargeInfo()
	if FantasyReserHelper.isFantasyValid() then
		local data = G_RoleListManager:getFantasyData()
		self:_showFantasyReser(data)
		
		local history = G_StorageManager:load("fantasy_pop_state")
		history = history or {}
		if history["pop_done"] then
			return
		end

		history["pop_done"] = true
		G_StorageManager:save("fantasy_pop_state",history)
		
		FantasyReserHelper.requestFantasyReserInfo(function(reverse_num)
			FantasyReserHelper.requestRechargeInfo(function (totalFakeMoney)
				local PopupFantasyReser = require("app.scene.view.fantasyServer.reser.PopupFantasyReser").new(self, reverse_num, totalFakeMoney)
				PopupFantasyReser:open()
			end)
		end)
		
		return true
	end
	return false
end

function StartView:_checkOldPlayerBack()
	print("StartView:_checkOldPlayerBack obtain server list state "..tostring(self._obtainRoleListDone)..", obtain gonggao state "..tostring(self._obtainGonggaoDone))
	if not self._obtainGonggaoDone then
		print("尚未获取到公告数据")
		return
	end
	
	if not self._obtainRoleListDone then
		print("尚未获取到角色列表")
		return
	end
	
	print("角色列表和公告状态都完成了")
	if self:_checkFantasyServer() then
		-- 当前要显示幻想服
		return
	end
	
	if G_RoleListManager:isPlayerBackValid() then
		self._btnPlayerBack:setVisible(true)
		
		self:_removeTimeHandler()
		self:_updatePlayerBackLeftTime()
		self._timeHandler = scheduler.scheduleGlobal(function()
			self:_updatePlayerBackLeftTime()
		end,1)
		
		local history = G_StorageManager:load("player_back_state")
		history = history or {}
		if history["pop_done"] then
			return
		end
		
		history["pop_done"] = true
		G_StorageManager:save("player_back_state",history)
		
		if self._parent:isHasClickEnterBtn() then
			return
		end
		
		if G_SceneManager:getRunningScene():getPopupByName("PopupNotice") then
			return
		end
		
		if G_SceneManager:getRunningScene():getPopupByName("PopupServerList") then
			return
		end
		
		local PopupPlayerBack = require("app.scene.view.login.PopupPlayerBack")
		local pop = PopupPlayerBack.new(self)
		pop:open()
	else
		self._btnPlayerBack:setVisible(false)
		self:_removeTimeHandler()
	end
end

function StartView:checkPlayerBackVisible()
	if G_RoleListManager:isPlayerBackValid() then
		self._btnPlayerBack:setVisible(true)

		self:_removeTimeHandler()
		self:_updatePlayerBackLeftTime()
		self._timeHandler = scheduler.scheduleGlobal(function()
				self:_updatePlayerBackLeftTime()
			end,1)
	else
		self._btnPlayerBack:setVisible(false)
		self:_removeTimeHandler()
	end
end

function StartView:setObtainGonggaoState(state)
	self._obtainGonggaoDone = state
	
	self:runAction(cc.Sequence:create(cc.DelayTime:create(0.01),cc.CallFunc:create(function()
		self:_checkOldPlayerBack()
	end)))
	
end

function StartView:setObtainRoleListState(state)
	self._obtainRoleListDone = state
	
	self:_checkOldPlayerBack()
end

function StartView:_onClickPlayerBack()
	local PopupPlayerBack = require("app.scene.view.login.PopupPlayerBack")
	local pop = PopupPlayerBack.new(self)
	pop:open()
end

function StartView:_updatePlayerBackLeftTime()
	
	if 1 then 
		return 
	end
	
	if not self._playerBackLeftTime then
		self._playerBackLeftTime = G_RoleListManager:getPlayerBackLeftTime()
	end
	
	if self._playerBackLeftTime <= 1 then
		self._btnPlayerBack:setVisible(false)
		return
	end
	
	self._playerBackLeftTime = self._playerBackLeftTime - 1
	local str = G_ServerTime:formatLeftTimeDayHourMinSec(self._playerBackLeftTime)
	self._textPlayerBackTime:setString(str)
end

function StartView:_removeTimeHandler()
	if self._timeHandler then
		scheduler.unscheduleGlobal(self._timeHandler)
		self._timeHandler = nil
	end
end

function StartView:_showFantasyReser(data)
	self._nodeFantasyReser:setVisible(true)

	local nowTime = G_ServerTime:getTime()
	if nowTime >= data.reserve_start_time and
		nowTime <= data.reserve_end_time then
		self._txtSerState:setString(Lang.get("lang_fantasy_reser_txt"))

		if data.is_reserve then
			self._txtReserTime:setString(Lang.get("lang_has_reser_txt"))
		else
			self._txtReserTime:setString(G_ServerTime:getLeftTimeDayAndHour(data.reserve_end_time) )
		end
	elseif nowTime >= data.fantasy_start_time and
		nowTime <= data.fantasy_end_time then

		self._txtSerState:setString(Lang.get("lang_fantasy_ser_open_txt"))
		self._txtReserTime:setString(G_ServerTime:getLeftTimeDayAndHour(data.fantasy_end_time) )
	end
end

function StartView:resetFantasyReserveState()
	local data = G_RoleListManager:getFantasyData()
	self:_showFantasyReser(data)
end

function StartView:_onFantasyReser()
	FantasyReserHelper.requestFantasyReserInfo(function(reserve_num)
		FantasyReserHelper.requestRechargeInfo(function (roleCharges)
			local PopupFantasyReser = require("app.scene.view.fantasyServer.reser.PopupFantasyReser").new(self, reserve_num, roleCharges)
			PopupFantasyReser:open()
		end)
	end)
end

function StartView:_onUnbind()
    G_NativeAgent:unBind()
end


function StartView:_checkReturnServer()
	-- [OFFLINE] tidak ada event server kembali (butuh data operator)
	if OFFLINE_MODE then
		return false
	end

	if not self._enterSever then
		return false
	end
	local server = self._enterSever
	local ReturnConfig = require("app.config.return_config")
	local pageDataList = ServerListDataHelper.getServerDataList()
	
	local data = nil
	for k, v in pairs(pageDataList[1]) do
		if v.server:getServer() == server:getServer() then
			data = v
			break
		end
	end
	
	if data and data.role then

		local openDay = G_RoleListManager:getDays(data.server:getOpentime())
		local level = data.role:getRole_lv()
		
		local lastTime = data.role:getOffline_time()
		if lastTime <= 0 then
			lastTime = data.role:getUpdate_time()
		end
		
		local offlineDay = G_RoleListManager:getDays(lastTime)--data.role:getOffline_day()

		 local returnData = G_RoleListManager:getReturnData()
		 if not returnData then
		 	return false
		 end
		 local returnSer = returnData.last_return_server or 0
		 local retrunDay = returnData.last_return_day or 0
		 local tempId    = returnData.temp_id or 0

		 local function checkReturn()

		 	for i = 1, ReturnConfig.length() do
		 		local cfg = ReturnConfig.indexOf(i)
		 		local openDayStr = string.split(cfg.day,"|")
		 		local levelStr 	 = string.split(cfg.level,"|")
		 		local offLine 	 = string.split(cfg.offline,"|")

		 		if openDay >= tonumber(openDayStr[1]) and openDay <= tonumber(openDayStr[2]) and
		 			level >= tonumber(levelStr[1]) and level <= tonumber(levelStr[2]) and
		 			offlineDay >= tonumber(offLine[1]) and offlineDay <= tonumber(offLine[2]) then
		 			return data
		 		end
		 	end
		 	return false
		 end

		 if returnSer > 0 then
		 	local cfg = ReturnConfig.indexOf(tempId)
		 	if cfg then
		 		if retrunDay > cfg.cd then
		 			if checkReturn() then
		 				return data
		 			end
		 		end
		 	end				
			
		 else
		 	return checkReturn()
		 end
	end
	return false
end


return StartView
