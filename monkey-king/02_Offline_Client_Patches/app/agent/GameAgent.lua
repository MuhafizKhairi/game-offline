local GameAgent = class("GameAgent")
local PrioritySignal = require("yoka.event.PrioritySignal")
local Version = require("yoka.utils.Version")
local PopupAlert = require("app.ui.popup.PopupAlert")
local UIPopupHelper = require("app.utils.UIPopupHelper")
local NativeConst = require("app.const.NativeConst")
local RealNameHelper = require("app.scene.view.login.RealNameHelper")
local LangUtils = require("app.utils.LangUtils")
local FunctionCheck = require("app.utils.logic.FunctionCheck")

local sharedDirector = cc.Director:getInstance()

local SERVER_STATE_GRAY = 11


local SDK_LOGIN_TYPE_GOOGLE = "google"
local SDK_LOGIN_TYPE_FACEBOOK = "facebook"
local SDK_LOGIN_TYPE_TWITTER = "twitter"
local SDK_LOGIN_TYPE_LINE = "line"
local SDK_LOGIN_TYPE_EMAIL = "email"
local SDK_LOGIN_TYPE_APPLE = "apple"
local SDK_LOGIN_TYPE_GAMECENTER = "gamecenter"
local SDK_LOGIN_TYPE_PASSWORD = "accountPassword"

--
function GameAgent:ctor()
	self._server = nil
	self._ticket = nil
	self._topUserID = nil
	self._sdkUserName = nil
	self._sdkUserID = nil
	self._wantAutoEnterGame = false
	self._needVersionUpdate = false
	self._isLogin = false
	self._isInit = false
	self._loginUserId = 0
	self._loginServer = 0
	self._openExitGamePopupAlert = false

	self._isRealName = false --是否实名认证
	self._gpt = nil --gpt
	self._isAdult = false --是否成年
	self._grayTestLocalType = 0 --是否灰度测试版本
	self._age = 0
	self._bCanEnterMainview = false --是否已经登录过，走直接登录
	self._bCanEnterCreate = false --是否已经登录过，走直接创角
	self._idCardOnlineTime = 0 --当前身份证下今日在线时长
	self._idCardRechargeMonth = 0 --当前身份证下月度累计充值
	self._isBlockAutoJump = false --屏蔽自动跳转
	self._autoJumpSceneFuncId = nil --自动跳转的场景
	self._bindResult = ""
	self._const = "n"
	self._typePay = "0"
    self:_loadGrayTestFile()
	
	self._sdkRealName = false --sdk传入的是否已经实名认证
	
	self._enterMainState = false

    self._signalNative = nil
    G_NetworkManager:beginCache(self.__cname)
    G_NetworkManager:add(MessageIDConst.ID_S2C_Login, handler(self, self._recvLogin))
    G_NetworkManager:add(MessageIDConst.ID_S2C_ActivateAccount, handler(self, self._recvActivateAccount))
	G_NetworkManager:add(MessageIDConst.ID_S2C_Create, handler(self, self._recvCreateRole))
	G_NetworkManager:add(MessageIDConst.ID_S2C_SetRoleCamp, handler(self,self._s2cSetRoleCamp))
	G_NetworkManager:add(MessageIDConst.ID_S2C_Flush, handler(self, self._recvFlush))
	G_NetworkManager:add(MessageIDConst.ID_S2C_KickOutUser, handler(self, self._recvKickOutUser))
	G_NetworkManager:add(MessageIDConst.ID_S2C_AuthVerify, handler(self, self._recvAuthVerify))
	G_NetworkManager:add(MessageIDConst.ID_S2C_IsAutoCreate, handler(self, self._recvIsAutoCreate))
	--G_NetworkManager:add(MessageIDConst.ID_S2C_GetAuthVerify, handler(self, self._recvGetAuthVerifyAge))
	G_NetworkManager:endCache()

	G_SignalManager:beginCache(self.__cname)
	G_SignalManager:add(SignalConst.EVENT_USER_LEVELUP, handler(self, self._onEventLevelUp))
	G_SignalManager:add(SignalConst.EVENT_CHANGE_SCENE, handler(self, self._onEventChangeScene))
	G_SignalManager:endCache()

	self:addKeyBackListener()

	if OFFLINE_MODE then
		self:_initOfflineIdentity()
	end
end

-- =============================================================================
-- [OFFLINE] BATCH_2 / Plan 5 : tanpa Playbest GSDK
--   * identitas "sudah login" lokal (topUserID tetap, tanpa token server)
--   * initSDK  -> tidak memanggil G_NativeAgent:init(); EVENT_SDK_CHECKVERSION langsung
--   * openLoginPlatform -> "login SDK" palsu (EVENT_SDK_LOGIN) tanpa UI SDK
--   * loginGame -> C2S_Login dengan token "offline:<sid>:<slot>" ke OfflineRouter
--   * logoutPlatform / Switch Account in-game -> kembali ke layar Login (pilih slot)
-- =============================================================================
local OFFLINE_TOP_USER_ID = "offline_player"

-- Event native yang tetap diproses saat offline (selain ini diabaikan, terutama
-- hasil login/logout/bind SDK yang akan menimpa identitas offline).
local OFFLINE_NATIVE_ALLOWED = {}

function GameAgent:_initOfflineIdentity()
	self._isLogin = true
	self._topUserID = OFFLINE_TOP_USER_ID
	self._sdkUserName = "OfflinePlayer"
	self._sdkUserID = "0"
	self._sdkUserType = "offline"
	self._ticket = ""
	self._sdkRealName = true
	self._isRealName = true
	self._isAdult = true
	self._age = 18
	if G_NativeAgent then
		G_NativeAgent.switchInCenter = function()
			self:offlineSwitchAccount()
		end
		G_NativeAgent.bindInCenter = function()
			if G_Prompt and G_Prompt.showTip then
				G_Prompt:showTip("Akun berhasil di-bind! Mengklaim hadiah bind akun...")
			end
			if G_UserData and G_UserData.getBase and G_UserData:getBase() and G_UserData:getBase().c2sBindAccountAward then
				G_UserData:getBase():c2sBindAccountAward()
			elseif G_NetworkManager and MessageIDConst and MessageIDConst.ID_C2S_BindAccountAward then
				G_NetworkManager:send(MessageIDConst.ID_C2S_BindAccountAward, {})
			end
		end
	end
end

function GameAgent:_offlineSdkLogin()
	crashPrint("[GameAgent] _offlineSdkLogin")
	G_WaitingMask:showWaiting(false)
	self:_initOfflineIdentity()
	G_RoleListManager:checkUpdateList()
	G_SignalManager:dispatch(SignalConst.EVENT_SDK_LOGIN)
	if self._wantAutoEnterGame then
		self._wantAutoEnterGame = false
		self:checkAndLoginGame()
	end
end

-- Kembali ke layar Login untuk memilih slot/server lain (pengganti SDK switch account)
-- PLAN FIX 14: Mendukung autoEnter=true untuk langsung login ke slot target di server yang sama
function GameAgent:offlineSwitchAccount(autoEnter, targetSid, targetSlot)
	crashPrint("[GameAgent] offlineSwitchAccount autoEnter=" .. tostring(autoEnter))
	if FunctionCheck and FunctionCheck.clearCache then
		pcall(FunctionCheck.clearCache)
	end
	if G_OfflineDB then
		local curAcc = G_OfflineDB:getCurrentAccount()
		if curAcc then
			local info = G_OfflineDB:getServerInfo(curAcc.server_id)
			if info then
				info.last_slot = curAcc.slot
			end
		end
		G_OfflineDB:clearCurrentSession()
		if targetSid and targetSlot then
			G_OfflineDB:setLastServerId(targetSid)
			G_OfflineDB:setSelectedSlot(targetSid, targetSlot)
			if G_ServerListManager then
				if G_ServerListManager.setLastServerId then
					G_ServerListManager:setLastServerId(targetSid)
				end
				local targetSrv = G_ServerListManager.getServerById and G_ServerListManager:getServerById(targetSid)
				if targetSrv then
					self:setLoginServer(targetSrv)
				end
			end
		else
			G_OfflineDB:saveMeta()
		end
	end
	self._blockEnter = false
	if G_RoleListManager and G_RoleListManager.checkUpdateList then
		G_RoleListManager:checkUpdateList()
	end
	local scene = G_SceneManager:getRunningSceneName()
	if autoEnter == true then
		self._wantAutoEnterGame = true
		if scene ~= "login" then
			self:returnToLogin(true)
		else
			self._wantAutoEnterGame = false
			self:checkAndLoginGame()
		end
	else
		self._wantAutoEnterGame = false
		if scene ~= "login" then
			self:returnToLogin(false)
		end
	end
end

function GameAgent:clear()
	self:removeKeyBackListener()
	G_NetworkManager:removeCache(self.__cname)
	G_SignalManager:removeCache(self.__cname)
	if self._signalNative then
		self._signalNative:remove()
		self._signalNative = nil
	end
end


--------------------------------------------------------------------------------------------------------------------
-- 初始化sdk
function GameAgent:initSDK()
	if OFFLINE_MODE then
		self._isInit = true
		if not self._signalNative then
			self._signalNative = G_NativeAgent.signal:add(handler(self, self._onNativeCallback))
		end
		self:_initOfflineIdentity()
		-- frame berikutnya, seperti callback SDKCheckVersionResult asli
		local scheduler = require("cocos.framework.scheduler")
		scheduler.performWithDelayGlobal(function()
			G_SignalManager:dispatch(SignalConst.EVENT_SDK_CHECKVERSION)
		end, 0)
		return
	end
	self._isInit = true
	self._signalNative = G_NativeAgent.signal:add(handler(self, self._onNativeCallback))
	G_NativeAgent:init()
	G_NativeAgent:hideYouke()

	-- --
	--G_VoiceAgent:setAppId("1698864032")
	--G_VoiceAgent:setAppKey("f3faf617681b352187b72193119f7697")
	--G_VoiceAgent:setOpenId("0")
	--G_VoiceAgent:init()
end

--
function GameAgent:isInit()
	return self._isInit
end

function GameAgent:isRealName()
	return self._sdkRealName
end

function GameAgent:isAdult()
	return self._isAdult
end

--是否先行服测试
function GameAgent:isGrayTest()
	return self._grayTestLocalType == SERVER_STATE_GRAY
end

function GameAgent:getGrayOpId(...)
	return 90000
	--灰度测试 先行服测试
end

function GameAgent:getGrayOpGameId(...)
	return 90000
	--灰度测试 先行服测试
end

function GameAgent:_loadGrayTestFile()
	local data = G_StorageManager:load("grayFile") or {}
	self._grayTestLocalType = data["grayTest"] or 0
end

function GameAgent:_writeGrayTestFile(serverState)
	local data = G_StorageManager:load("grayFile") or {}
	data["grayTest"] = serverState
	G_StorageManager:save("grayFile", data)
end

--灰度测试，版本比较，灰度状态比较
function GameAgent:_checkGrayVesion(message)
	dump(message)
	--已经登录过了，则不需要验证灰度
	if G_UserData:isLogin() == true then
		return false
	end
	logWarn(" GameAgent:_checkGrayVesion ")
	local serverVersion = rawget(message, "server_version") or 0
	local serverState = rawget(message, "server_status") or 0
	local currentResVersion = Version.toNumber(VERSION_RES)

	--服务器版本号没下发，应该是登录失败
	if serverVersion == 0 then
		return false
	end

	crashPrint(
		string.format(
			"[GameAgent] _checkGrayVesion, clientState[%d] serverState[%d] clientVersion[%d] serverVersion[%d]",
			self._grayTestLocalType,
			serverState,
			currentResVersion,
			serverVersion
		)
	)

	if serverState == nil then
		return false
	end

	local grayToNormal = self:isGrayTest() and serverState ~= SERVER_STATE_GRAY
	local normalToGray = not self:isGrayTest() and serverState == SERVER_STATE_GRAY

	dump(grayToNormal)
	dump(normalToGray)

	if self._grayTestLocalType == serverState then
		return false
	end

	local function delUpdateFile()
		--删除更新文件
		G_Prompt:showTip("delUpdateFile")
		local writeDir = cc.FileUtils:getInstance():getWritablePath()
		local function delSuc()
			--G_Prompt:showTip('删除成功')
		end

		--删除pkg文件夹，会导致客户端闪退。。
		cc.FileUtils:getInstance():removeDirectory(writeDir .. "package/", delSuc)
	end

	local function callBackfunc(serverState)
		logWarn("GameAgent:_checkGrayVesion callBackfunc")
		self:_writeGrayTestFile(serverState)
		local server = self:getLoginServer()
		G_ServerListManager:setLastServerId(server:getServer())
		self:reloadModule()
	end

	local function callBackDelFunc(serverState)
		logWarn("GameAgent:_checkGrayVesion callBackDelFunc")

		self:_writeGrayTestFile(serverState)
		local server = self:getLoginServer()
		G_ServerListManager:setLastServerId(server:getServer())
		delUpdateFile()

		self:reloadModule()
	end

	if grayToNormal then
		crashPrint(
			string.format(
				"[GameAgent] Gray to Noraml  clientState[%d] serverState[%d] clientVersion[%d] serverVersion[%d]",
				self._grayTestLocalType,
				serverState,
				currentResVersion,
				serverVersion
			)
		)
		if currentResVersion > serverVersion then --客户端版本高于服务器版本， 删除客户端文件
			UIPopupHelper.showGrayTestDialog(serverState, currentResVersion, serverVersion, callBackDelFunc)
		end
		if currentResVersion <= serverVersion then --客户端版本低于服务器版本， 切换状态。。
			callBackfunc() --直接切换状态不弹出提示框
		end

		return true
	end

	if normalToGray then
		crashPrint(
			string.format(
				"[GameAgent] Normal to Gray clientState[%d] serverState[%d] clientVersion[%d] serverVersion[%d]",
				self._grayTestLocalType,
				serverState,
				currentResVersion,
				serverVersion
			)
		)

		if currentResVersion <= serverVersion then --客户端版本低于服务器版本， 切换状态。。
			UIPopupHelper.showGrayTestDialog(serverState, currentResVersion, serverVersion, callBackfunc)
		end
		if currentResVersion > serverVersion then --客户端版本高于服务器版本， 删除客户端文件
			UIPopupHelper.showGrayTestDialog(serverState, currentResVersion, serverVersion, callBackDelFunc)
		end

		return true
	end

	return false
end

--实名认证
function GameAgent:setRealName(strName, strId)
	-- local url = "https://configmjz.sanguosha.com/api?service=realname"

	-- local url = "http://10.235.102.205:12167/updateauthinfo?"
	local url = "https://authservmjz.sanguosha.com/updateauthinfo?"

	local urlContent = ""
	urlContent = urlContent .. "uuid=" .. string.urlencode(self:getTopUserId())
	urlContent = urlContent .. "&uid=" .. string.urlencode(G_UserData:getBase():getId())
	urlContent = urlContent .. "&server_id=" .. self._loginServer
	urlContent = urlContent .. "&name=" .. string.urlencode(strName)
	urlContent = urlContent .. "&idcard=" .. tostring(strId)
	url = url .. urlContent

	print("----------------------------", url, "----------------------------")

	local xhr = cc.XMLHttpRequest:new()
	xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
	xhr:open("GET", url)
	local function onCallback()
		if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
			local ret = json.decode(xhr.response)
			if ret then --ret and ret.status == 1
				local retCode = tonumber(ret.ret)
				local errorMsg = ret.msg
				if retCode == 1 then
					self._isRealName = true
					self:_writeRealNameFile(retCode)
				end
				G_SignalManager:dispatch(SignalConst.EVENT_REAL_NAME_RET, retCode, errorMsg)
			end
		end
		xhr:unregisterScriptHandler()
	end

	xhr:registerScriptHandler(onCallback)
	xhr:send()
end

function GameAgent:_writeRealNameFile(retCode)
	local data = G_StorageManager:load("realName") or {}
	local uuid = self:getTopUserId()
	data[uuid] = retCode
	G_StorageManager:save("realName", data)
end

function GameAgent:getRealNameState(callback)
	local data = G_StorageManager:load("realName") or {}
	local uuid = self:getTopUserId()
	if not data[uuid] then
		-- local url = "http://10.235.102.205:12167/getauthinfo?uuid="
		local url = "https://authservmjz.sanguosha.com/getauthinfo?uuid="
		local urlContent = ""
		urlContent = urlContent .. uuid
		url = url .. urlContent

		local xhr = cc.XMLHttpRequest:new()
		xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
		xhr:open("GET", url)
		local function onCallback()
			if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
				local ret = json.decode(xhr.response)
				if ret then --ret and ret.status == 1
					local retCode = ret.ret
					if retCode == 1 then
						if self._isRealName == false then
							self._isRealName = true
							G_SignalManager:dispatch(SignalConst.EVENT_MAIN_CITY_CHECK_BTNS)
						end
						self._isRealName = true
					elseif retCode == 0 then
						self._isRealName = false
						if callback then
							callback()
						end
					end
					self:_writeRealNameFile(retCode)
				end
			end
			xhr:unregisterScriptHandler()
		end

		xhr:registerScriptHandler(onCallback)
		xhr:send()
	end
	if data[uuid] == 0 then
		self._isRealName = false
		if callback then
			callback()
		end
	elseif data[uuid] == 1 then
		if self._isRealName == false then
			self._isRealName = true
			G_SignalManager:dispatch(SignalConst.EVENT_MAIN_CITY_CHECK_BTNS)
		end
		self._isRealName = true
	end
end

--
function GameAgent:addKeyBackListener()
	if self._listenerKeyBack == nil then
		local listener = cc.EventListenerKeyboard:create()
		listener:registerScriptHandler(
			function(keyCode, event)
				if keyCode == cc.KeyCode.KEY_BACK then
					self:exitGame()
				elseif keyCode == cc.KeyCode.KEY_MENU then
					--label:setString("MENU clicked!")
				end
			end,
			cc.Handler.EVENT_KEYBOARD_RELEASED
		)

		local eventDispatcher = sharedDirector:getEventDispatcher()
		eventDispatcher:addEventListenerWithFixedPriority(listener, 1)
		self._listenerKeyBack = listener
	end
end

--
function GameAgent:removeKeyBackListener()
	if self._listenerKeyBack ~= nil then
		local eventDispatcher = sharedDirector:getEventDispatcher()
		eventDispatcher:removeEventListener(self._listenerKeyBack)
		self._listenerKeyBack = nil
	end
end

--
function GameAgent:openLoginPlatform()
	crashPrint("[GameAgent] openLoginPlatform")
	if OFFLINE_MODE then
		self:_offlineSdkLogin()
		return
	end
	if not self._isLogin then
		--self._wantAutoEnterGame = false
		if LangUtils.isChinese() then
			if G_ConfigManager:isYokaLoginEnable() then
				G_NativeAgent:showYokaLogin(true)
				G_NativeAgent:setOnlyPhoneLogin(0)
			else
				G_NativeAgent:showYokaLogin(false)
				if G_ConfigManager:isOnlyPhoneLogin() then
					G_NativeAgent:setOnlyPhoneLogin(1)
				end
			end
		else
			if G_ConfigManager:isOnlyPhoneLogin() then
				G_NativeAgent:setOnlyPhoneLogin(1)
			end
		end
		if LangUtils.isChinese() then
			local AgreementSetting = require("app.data.AgreementSetting")
			if AgreementSetting.isAgreementCheckMayLogin() then
				if G_NativeAgent:isChannelHuawei() then
					--华为登录加个loading
					G_WaitingMask:showWaiting(true)
				end
                if G_NativeAgent:getBooleanAgreement() then
                    G_NativeAgent:login()
                else
                    G_NativeAgent:openAgreement()
                end
			else
				G_WaitingMask:showWaiting(false)
                if G_NativeAgent:getBooleanAgreement() then
                    G_NativeAgent:login()
                else
                    G_NativeAgent:openAgreement()
                end
			end
		else
			G_NativeAgent:login()
		end
	else
		G_WaitingMask:showWaiting(false)
	end
end

-- 登录平台账号
function GameAgent:loginPlatform()
	crashPrint("[GameAgent] loginPlatform")
	--self._wantAutoEnterGame = false
	self:_loginPlatform()
end

-- 进入游戏
function GameAgent:enterGame()
	if self._isLogin then
		crashPrint("[GameAgent] enterGame<loginGame>")
		self:checkAndLoginGame()
	else
		crashPrint("[GameAgent] enterGame<loginPlatform>")
		--self._wantAutoEnterGame = true
		self:_loginPlatform()
	end
	--self:queryProductDetails()
end

function GameAgent:checkAndLoginGame()
	-- [OFFLINE] tanpa verifikasi nama asli SDK
	if OFFLINE_MODE then
		self:loginGame()
		return
	end
    --根据协议是否全同意判断是否需要弹框
    if G_ConfigManager:isRealName() == false then --没开启sdk认证功能
        self:loginGame()
    elseif NOT_REAL_NAME then
        self:loginGame()
    else
        if self._sdkRealName then --已经实名认证
            print("[GameAgent:checkAndLoginGame] 已经实名认证")
            self:loginGame()
        else
            print("[GameAgent:checkAndLoginGame] 未实名认证")
            self:openRealName()
        end
        --不做http请求了
        --self:_checkSdkRealName()
        --self:_getIdCardOnlineTimeAndRecharge()
    end
end

-- 退出平台账号
function GameAgent:logoutPlatform()
	if OFFLINE_MODE then
		self:offlineSwitchAccount()
		return
	end
    local t = G_NativeAgent:getLogoutType()
    if t == NativeConst.LOGOUT_TYPE_HAS_DIALOG then
		-- sdk内部有确认框
		crashPrint("[GameAgent] logoutPlatform<open sdk logout>")
		G_ServerListManager:clearLastRemoteTime()
		G_NativeAgent:logout()
		--if LangUtils.isChinese() then
		--local AgreementSetting = require("app.data.AgreementSetting")
		--AgreementSetting.saveAgreementIsCheck(false, "check")
		--AgreementSetting.saveAgreementIsCheck(false, AgreementSetting.getPrivacyWords())
		--end
	else
		crashPrint("[GameAgent] logoutPlatform<openPopupLogout>")
		self:_openPopupLogout()
	end
end

--
function GameAgent:_loginPlatform()
	if self._blockLoginPlatform then
		return
	end

	self._blockLoginPlatform = true
	local scheduler = require("cocos.framework.scheduler")
	scheduler.performWithDelayGlobal(function()
			self._blockLoginPlatform = false
		end, 1.0)
	
	
	if not self._isLogin then
        crashPrint("[GameAgent] _loginPlatform<login> 2")		
		if LangUtils.isChinese() then
			if G_ConfigManager:isYokaLoginEnable() then
				G_NativeAgent:showYokaLogin(true)
				G_NativeAgent:setOnlyPhoneLogin(0)
			else
				G_NativeAgent:showYokaLogin(false)
				if G_ConfigManager:isOnlyPhoneLogin() then
					G_NativeAgent:setOnlyPhoneLogin(1)
				end
			end
		else
			if G_ConfigManager:isOnlyPhoneLogin() then
				G_NativeAgent:setOnlyPhoneLogin(1)
			end
		end
		G_NativeAgent:login()
	else
		crashPrint("[GameAgent] _loginPlatform<logout> 1")
		self:logoutPlatform()
	end
end

--
function GameAgent:_openPopupLogout()
	local callback = function()
		--if LangUtils.isChinese() then
		--local AgreementSetting = require("app.data.AgreementSetting")
		--AgreementSetting.saveAgreementIsCheck(false, "check")
		--AgreementSetting.saveAgreementIsCheck(false, AgreementSetting.getPrivacyWords())
		--end
		local loginName = G_NativeAgent:getLoginName()
		G_ServerListManager:clearLastRemoteTime()
		G_NativeAgent:logout()
	end
	local alert = PopupAlert.new(Lang.get("sdk_title_tishi"), Lang.get("sdk_exit_message"), callback)
	alert:openWithAction()
end

--
function GameAgent:exitGame()
	if G_TopLevelNode:closeHumanCheck() then
		return
	end
	
		local t = G_NativeAgent:getExitType()
		if t == NativeConst.EXIT_TYPE_HAS_DIALOG then
			G_NativeAgent:exit()
		else
			self:_openExitLogout()
            G_SignalManager:dispatch(SignalConst.EVENT_BTN_ESC_CLICK)
		end
	
    
	-- local scene = G_SceneManager:getRunningSceneName()
	-- if G_TopLevelNode:isExistExitGameLevel() then
	-- 	G_TopLevelNode:removeExitGameLevel()
	-- 	return
	-- end
	-- if scene == "login" or scene == "create" then
	-- 	if G_SceneManager:isPopupExist("PopupServerList") or 
	-- 		G_SceneManager:isPopupExist("PopupAlert") then
	-- 		local runningScene = G_SceneManager:getRunningScene()
	-- 		local rootPopupNode = runningScene:getPopupNode()
	-- 		if rootPopupNode ~= nil then
	-- 			local childrens = rootPopupNode:getChildren()
	-- 			local numChild = #childrens
	-- 			local list = {}
	-- 			if numChild > 0 then
	-- 				childrens[numChild]:close()
	-- 				return true
	-- 			end
	-- 		end
	-- 	else
	-- 		self:_openExitLogout()
	-- 	end
	-- else
	-- 	local FightTool = require("app.fight.FightTool")
	-- 	if scene == "stageMain" or scene == "fairBattleEmbattle" or
	-- 		scene == "westLakeChess" or scene == "westLakePitcher" or
	-- 		scene == "nationalDayChess" or scene == "nationalDayPitcher" or
	-- 		scene == "nineGridChess" or scene == "horseRace" or
    --         scene == "labyrinth/view" or scene == "mountGame" or
	-- 		scene == "mount/draw" or scene == "escape" or
	-- 		G_SceneManager:isPopupExist("PopupNineGridChessMatchResult") or
	-- 		G_SceneManager:isPopupExist("PopupWestLakeChessMatchResult") or
	-- 		G_SceneManager:isPopupExist("PopupNationalDayChessMatchResult") or
	-- 		G_SceneManager:isPopupExist("PopupDownload") or
	-- 		G_SceneManager:isPopupExist("offlineDialog") or
	-- 		G_SceneManager:isPopupExist("RealNameDialog") or
	-- 		G_SceneManager:isPopupExist("PopupStageSweep") or
	-- 		G_SceneManager:isPopupExist("PopupPlayerLevelUp") or
	-- 		G_SceneManager:isPopupExist("PopupStageDetail") or
	-- 		G_SceneManager:isPopupExist("HighArenaFightStartAnimation") or
	-- 		G_SceneManager:isPopupExist("ArenaFightStartAnimation") or
	-- 		G_SceneManager:isPopupExist("PopupCreateName") or
	-- 		G_SceneManager:isPopupExist("PopupSpringFestivalRain") or
	-- 		G_TutorialManager:isDoingStep() or
	-- 		G_UserData:getBase():getLevel() < 4 or 
	-- 		FightTool.IN_FIGHT_VIEW or 
	-- 		scene == "home" or 
	-- 		scene == "bone3Hit" or
	-- 		scene == "drawCardMoving" or
	-- 		scene == "tour/story" or
	-- 		scene == "excaliburWar" or
	-- 		scene == "gvg" or scene == "gvg/city" or scene == "crossminecraft" or scene == "fishing/fishing" then
	-- 		self:_openExitLogout()
	-- 		return
	-- 	end
	-- 	local ret = G_SceneManager:sceneBack()
	-- 	if not ret then
	-- 		--没有弹窗
	-- 		if scene == "main" then
	-- 			self:_openExitLogout()
	-- 		end
	-- 	end
	-- end
end

--
function GameAgent:_openExitLogout()
	if self._openExitGamePopupAlert == false then
		self._openExitGamePopupAlert = true
		local callbackOk = function()
			self._openExitGamePopupAlert = false
			local t = G_NativeAgent:getExitType()
			if t == NativeConst.EXIT_TYPE_NO_DIALOG then
				G_NativeAgent:exit()
			else
				G_NativeAgent:exitGame()
			end
		end
		local callbackCancel = function()
			self._openExitGamePopupAlert = false
        end
		
		local GameScene = require("app.scene.GameScene")

        local alert =
            PopupAlert.new(
			Lang.get("sdk_title_tishi"),
			Lang.get("sdk_exit_game"),
			callbackOk,
			callbackCancel,
			callbackCancel
		)
		--alert:openWithAction(GameScene.ZORDER_EXIT_GAME)

		alert:openToExitGameLevel()
		G_SignalManager:dispatch(SignalConst.EVENT_CLOSE_NOTICE_ALERT)
	end
end

--
function GameAgent:_onNativeCallback(data)
    local event = data.event
    local ret = data.ret
    local param = data.param

    crashPrint("[GameAgent] _onNativeCallback<" .. event .. ", " .. ret .. ">")
	if OFFLINE_MODE then
		local allowed = OFFLINE_NATIVE_ALLOWED[event]
		if allowed == nil then
			allowed = (event == NativeConst.SDKExitResult or event == NativeConst.SDKShareResult
				or event == NativeConst.SDKGetPermissionResult or event == NativeConst.SDKSavePhotoResult)
			OFFLINE_NATIVE_ALLOWED[event] = allowed
		end
		if not allowed then
			crashPrint("[GameAgent] OFFLINE abaikan event native " .. tostring(event))
			return
		end
	end
	--G_TopLevelNode:showDebug("[GameAgent] _onNativeCallback<" .. event .. ", " .. ret .. "> param = " .. (param == nil and "" or param))
	if event == NativeConst.SDKCheckVersionResult then
		if ret == NativeConst.CHECK_VERSION_TYPE_NEW then
			-- 检查到有版本更新
			return
			--elseif ret == NativeConst.CHECK_VERSION_TYPE_WITHOUT_NEW then
			-- 检查到没有版本更新
			--elseif ret == NativeConst.CHECK_VERSION_TYPE_WITHOUT then
			-- 没有版本更新接口
			--else
        -- 检查失败
        end
        G_NativeAgent:initSDKParam()

		self:queryProductDetails()
		
		local platform  = G_NativeAgent:getNativeType()
		if LangUtils.isInternational() and platform ~= "win32" and platform ~= "windows" then
			-- 国际版的先要查询商店所在地区，查询后，才算初始化sdk完成
			self._queryFinish = false
			
			-- 查询设置2秒超时，2秒后认为查询结束
			local scheduler = require("cocos.framework.scheduler")
			scheduler.performWithDelayGlobal(function()
				if not self._queryFinish then
					G_SignalManager:dispatch(SignalConst.EVENT_SDK_CHECKVERSION)
				end
				self._queryFinish = true
				
			end,2)
		else
			-- 国内版，只要sdk初始化完成就算
			G_SignalManager:dispatch(SignalConst.EVENT_SDK_CHECKVERSION)
		end
        
    elseif event == NativeConst.SDKLoginResult then
		--{"extension":"","topUserID":"361230","topUserName":"1645594743320.pb","topUsername":"1645594743320.pb","sign":"f425782a1bad7bed7e3406f720fcfc22","platformID":"1004","sdkUserName":"vt_NktmKt","sdkUserID":"642716","channelID":"214","token":"da07932a4c824b0b1b7866f182bca5d8","timestamp":"1646376298658","type":"email","bindResult":"{\"email\":\"\"}"}
		--G_TopLevelNode:showDebug("NativeConst.SDKLoginResult:" .. param)
		G_NativeAgent:going2Foregroud()
		if ret == NativeConst.STATUS_SUCCESS then
            G_NativeAgent:eventCustom("AT_sdk_login_success", "sdk_login_success") --TOPSDK登录成功
            G_NativeAgent:preEvent("30", "sdk_login_success")--SDK登录成功
			crashPrint("GameAgent:_onNativeCallback ret == success")
			self._gpt = nil
			--self._isRealName = false
			self._isAdult = false
			self._isLogin = true
			print("SDKLoginResult param = " .. param)
			local sdkInfo = json.decode(param)
			dump(sdkInfo)
			self._topUserID = sdkInfo.topUserName --1609990596803.yoka
			self._sdkUserName = sdkInfo.sdkUserName --chenzhongjie42
			self._sdkUserID = sdkInfo.sdkUserID --210163724763
			self._sdkUserType = sdkInfo.type --"yk"
			self._bindResult = sdkInfo.bindResult
            --param = 
			if sdkInfo.dev == 1 then
				self._ticket = sdkInfo.token
			else
				self._ticket = base64.encode(param)
			end
            
            local platform = G_NativeAgent:getNativeType()
            if platform == "ohos" then
                self:_extensionProc(sdkInfo)
            else
                if self:isNewSDK() then--GSSDK版本
                    self:_extensionProc(sdkInfo)
                else
                    if sdkInfo.extension then
                        local exts = string.split(sdkInfo.extension, "|")
                        if #exts >= 3 then
                            self._gpt = exts[1]
                            -- self._isRealName = exts[2] == "1"
                            self._sdkRealName = exts[2] == "1"
                            self._isAdult = exts[3] == "1"
                        end
                    end 
                end
            end

			
			G_RoleListManager:checkUpdateList()
            G_SignalManager:dispatch(SignalConst.EVENT_SDK_LOGIN)
            -- 进入游戏
			if self._wantAutoEnterGame then
				self._wantAutoEnterGame = false
				
				self:checkAndLoginGame()
			end
            G_NativeAgent:getAccountInfo()
		else
			G_WaitingMask:showWaiting(false)
		end
	elseif event == NativeConst.SDKLogoutResult then
		if ret == NativeConst.STATUS_SUCCESS then
			self._ticket = nil
			self._topUserID = nil
			self._sdkUserName = nil
			self._isLogin = false

			self._gpt = nil
			self._isRealName = false
			self._isAdult = false
			self._sdkRealName = nil
			self._bCanEnterMainview = false --是否已经登录过，走直接登录
			self._bCanEnterCreate = false --是否已经登录过，走直接创角
			--
            
            G_NativeAgent:setAgreementStatus(0)
            if G_NativeAgent:getBooleanAgreement() then
                G_SignalManager:dispatch(SignalConst.EVENT_SDK_LOGOUT)
                self:returnToLogin()
            else
                G_SignalManager:dispatch(SignalConst.EVENT_SDK_LOGOUT)
                self:_logoutProc()
                self:returnToLogin()
            end
            
			-- 返回登陆界面
			local scene = G_SceneManager:getRunningSceneName()
			G_NativeAgent:openPopupLogin()
			if LangUtils.isChinese() and scene == "login" then
				--self:loginPlatform()
			end
		end
	elseif event == NativeConst.SDKExitResult then
		if ret == NativeConst.STATUS_SUCCESS then
			G_NativeAgent:exitGame()
		end
	elseif event == NativeConst.SDKPayResult then
		local platform = G_NativeAgent:getNativeType()
		if LangUtils.isChinese() and platform == "android" then
			return
		end
		if ret == NativeConst.STATUS_SUCCESS then
			G_NetworkManager:checkConnection()
			if G_ConfigManager:isRechargeTip() then
				G_Prompt:showTip(Lang.get("sdk_platform_recharge"))
			end

			local strPayParam = self:_buildPayParam(param, true)
			G_NativeAgent:eventPay("AT_Pay_Success", strPayParam)
		elseif ret == NativeConst.STATUS_PROCESS then
			local platform = G_NativeAgent:getNativeType()
			if platform == "ios" then
				G_NativeAgent:eventCustom("ios_pay_code", param)
			end
		else
			if platform == "ios" then
				if
					param == "000917" or param == "000910" or param == "000904" or param == "000906" or
					param == "000902" or
					param == "000907" or
					param == "00909"
					then
					G_Prompt:showTip(Lang.get("sdk_recharge_ios_" .. param))
				end
			end
			local strPayParam = self:_buildPayParam(param, false)
			G_NativeAgent:eventPay("AT_Pay_Fail", strPayParam)
		end
	elseif event == NativeConst.SDKPayChinaResult then
		if LangUtils.isInternational() then
			return
		end
		if ret == NativeConst.STATUS_SUCCESS then
			G_NetworkManager:checkConnection()
			if G_ConfigManager:isRechargeTip() then
				G_Prompt:showTip(Lang.get("sdk_platform_recharge"))
			end

			local strPayParam = self:_buildPayParam(param, true)
			G_NativeAgent:eventPay("AT_Pay_Success", strPayParam)
		elseif ret == NativeConst.STATUS_PROCESS then
			local platform = G_NativeAgent:getNativeType()
			if platform == "ios" then
				G_NativeAgent:eventCustom("ios_pay_code", param)
			end
		else
			local platform = G_NativeAgent:getNativeType()
			if platform == "ios" then
				if
					param == "000917" or param == "000910" or param == "000904" or param == "000906" or
					param == "000902" or
					param == "000907" or
					param == "00909"
					then
					G_Prompt:showTip(Lang.get("sdk_recharge_ios_" .. param))
				end
			end
			local strPayParam = self:_buildPayParam(param, false)
			G_NativeAgent:eventPay("AT_Pay_Fail", strPayParam)
		end
	elseif event == NativeConst.SDKShareResult then
		if ret == NativeConst.STATUS_SUCCESS then
			G_Prompt:showTip(Lang.get("label_rebel_share_success"))
		elseif ret == NativeConst.STATUS_CANCEL then
			G_Prompt:showTip(Lang.get("lang_share_cancel"))
		else
			G_Prompt:showTip(Lang.get("lang_share_failed"))
		end
		G_SignalManager:dispatch(SignalConst.EVENT_SHARE_RESULT_NOTICE, ret)
	elseif event == NativeConst.SDKBindIDCardResult then
		release_print("SDKBindIDCardResult param = " .. param)
		print("SDKBindIDCardResult param = " .. param)
		if ret == NativeConst.STATUS_SUCCESS then
			local info = json.decode(param)
			self._age = info.age
			self._isAdult = info.age > 18
			self._sdkRealName = info.isRealName
		end
	elseif event == NativeConst.SDKIdResult then
		release_print("SDKIdResult param = " .. param)
		local platform = G_NativeAgent:getNativeType()
		local realNameInfo = json.decode(param)
		if ret ~= NativeConst.STATUS_SUCCESS then
			return
		end
		self._sdkRealName = true
		self._age = realNameInfo.userAge
		self._isAdult = realNameInfo.isAdult == 1

		if G_ConfigManager:isRealName() == false then --没开启sdk认证功能
			self:loginGame()
		elseif NOT_REAL_NAME then
			self:loginGame()
		else
			local platform          = G_NativeAgent:getNativeType()
			if platform == "win32" or platform == "windows" then
				self:loginGame()
			else
				self:_checkSdkRealName()
				self:_getIdCardOnlineTimeAndRecharge()
			end
        end
        
        G_SignalManager:dispatch(SignalConst.EVENT_REAL_ID_SUCCESS)
        
        if self._isAdult then
			G_Prompt:showTip(Lang.get("lang_binding_ok2_tips"))
		else
			G_Prompt:showTip(Lang.get("lang_binding_ok1_tips"))
		end
		
	elseif event == "VoiceApplyMessageKey" then
		G_Prompt:showTip(ret .. ": " .. ret .. ", param: " .. param)
	elseif event == "VoiceUploadFile" then
		G_Prompt:showTip(ret .. ": " .. ret .. ", param: " .. param)
	elseif event == "VoiceDownloadFile" then
		G_Prompt:showTip(ret .. ": " .. ret .. ", param: " .. param)
	elseif event == "VoicePlayRecordedFile" then
		G_Prompt:showTip(ret .. ": " .. ret .. ", param: " .. param)
	elseif event == "VoiceSpeechToText" then
		G_Prompt:showTip(ret .. ": " .. ret .. ", param: " .. param)
	elseif event == "SDKBindResult" then
		--local data = "{\"event\":\"SDKBindResult\", \"ret\":0, \"param\":{\"channel\":\"google\", \"type\":\"switch\", \"extension\":\"\"}}"
		--self:_onNativeCallback(json.decode(data))
		release_print("SDKBindResult param = " .. param)
		local bindInfo = json.decode(param)
        
        local Version = require("yoka.utils.Version")
        local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
        if self:isNewSDK() and appVersionNumber > 30027 and LangUtils.isEastAsian() then
            release_print("SDKBindResult newSDK bindResult")
        elseif self:isNewSDK() and appVersionNumber >= 30242 and LangUtils.getLanguageVersion() == LangUtils.LANGVERSION_INTERNATIONAL then
            release_print("SDKBindResult newSDK bindResult 222")
        else
            self._bindResult = bindInfo.bindResult
        end
		if bindInfo.type == "switch" then --切换账号成功
			--切换账号不发logout消息了
			G_ServerListManager:clearLastRemoteTime()
			self._ticket = nil
			self._topUserID = nil
			self._sdkUserName = nil
			self._isLogin = false

			self._gpt = nil
			self._isRealName = false
			self._isAdult = false
			self._sdkRealName = nil
			self._bCanEnterMainview = false --是否已经登录过，走直接登录
			self._bCanEnterCreate = false --是否已经登录过，走直接创角
			--
			G_SignalManager:dispatch(SignalConst.EVENT_SDK_LOGOUT)
			-- 返回登陆界面
			self:returnToLogin(true)
			--G_WaitingMask:showWaiting(true)
			G_NativeAgent:openPopupLogin()
			
			G_RoleListManager:clearLastRemoteTime()
			G_NativeAgent:login()
			
			--local delayTime = cc.DelayTime:create(2.5)
			--local login = cc.CallFunc:create(
				--function()
			--G_GameAgent:goEnterGame()
			--end
			--)
			--G_TopLevelNode:runAction(cc.Sequence:create(delayTime, login))
		elseif bindInfo.type == "bind" then --绑定账号成功
			G_SignalManager:dispatch(SignalConst.EVENT_BIND_ACCOUNT_SUCCESS)
			G_Prompt:showTip(Lang.get("lang_account_bind_success"))
		elseif bindInfo.type == "unbind" then --解绑成功
			G_SignalManager:dispatch(SignalConst.EVENT_UNBIND_ACCOUNT_SUCCESS, 0)
			--G_Prompt:showTip(Lang.get("lang_account_unbind_success"))
		end
	elseif event == "SDKGetProductDetailResult" then
		print("SDKGetProductDetailResult param = " .. param)
		--G_TopLevelNode:showDebug("SDKGetProductDetailResult param = " .. param)
		if self._testCallback then
			--self._testCallback(param)
		end
		
		if ret == NativeConst.STATUS_SUCCESS then
			print("SDKGetProductDetailResult success")
			local detailInfo = json.decode(param)
			dump(detailInfo)
			self._shopDetail = detailInfo
		else
			print("SDKGetProductDetailResult failed")
		end
		
		if LangUtils.isInternational() then
			-- 国际版的先要查询商店所在地区，查询后，才算初始化sdk完成
			if not self._queryFinish then
				G_SignalManager:dispatch(SignalConst.EVENT_SDK_CHECKVERSION)
			end
			self._queryFinish = true
		else
			-- 国内版
		end
		
	elseif event == "SDKLoginWithCitationCodeResult" then
		-- 苹果引继码登录成功
		--{
		--"account" : "vt_HBXTXV",
		--"message" : "登录成功",
		--"userId" : "800309",
		--"token" : "0b49260ac3fc04a4639e3e9273cd51d3"
		--}
		print("SDKLoginWithCitationCodeResult param = " .. param)
		--G_TopLevelNode:showDebug("SDKLoginWithCitationCodeResult param = " .. param)
		local info = json.decode(param)
		
		--切换账号不发logout消息了
		G_ServerListManager:clearLastRemoteTime()
		self._ticket = nil
		self._topUserID = nil
		self._sdkUserName = nil
		self._isLogin = false

		self._gpt = nil
		self._isRealName = false
		self._isAdult = false
		self._sdkRealName = nil
		self._bCanEnterMainview = false --是否已经登录过，走直接登录
		self._bCanEnterCreate = false --是否已经登录过，走直接创角
		--
		G_SignalManager:dispatch(SignalConst.EVENT_SDK_LOGOUT)
		-- 返回登陆界面
		self:returnToLogin(true)
		G_NativeAgent:openPopupLogin()
	elseif event == NativeConst.SDKGenCitationCodeResult then --i18n 获取引继码结果
		local codeInfo = json.decode(param)
		dump(codeInfo,"SDKGenCitationCodeResult codeInfo")
		if ret == NativeConst.STATUS_SUCCESS then
			local citationCode = codeInfo["citationCode"]
			dump(citationCode,"SDKGenCitationCodeResult citationCode")			
			local PopupCodeResult = require("app.scene.view.playerDetail.PopupCodeResult")
			local popupCodeResult = PopupCodeResult.new(citationCode)
			popupCodeResult:openWithAction()
			--上报引继码奖励
			--local funcId = G_GameAgent:getSdkBindChannelRewardFuncId(NativeConst.SDK_CHANNEL_CITATIONCODE)
			--G_GameAgent:c2sReportEvent({type="2",param=funcId})
		else
			if codeInfo["error"] then
				G_Prompt:showTip(codeInfo["error"])
			elseif codeInfo["message"] then
				G_Prompt:showTip(codeInfo["message"])
			end
		end
	elseif event == NativeConst.SDKGetPermissionResult then --权限请求结果
		self:_onGetPermissionProc(param)
	elseif event == NativeConst.SDKSavePhotoResult then --i18n 保存到相册
		local imagePath =  cc.FileUtils:getInstance():getWritablePath()..NativeConst.SDK_TEMP_CITATIONCODE_IMG
		local aTrue = cc.FileUtils:getInstance():isFileExist(imagePath)
		if aTrue then
			cc.FileUtils:getInstance():removeFile(imagePath)
		end

		if ret == NativeConst.STATUS_SUCCESS then
			--G_Prompt:showTip(Lang.get("save_success"))
			G_SignalManager:dispatch(SignalConst.EVENT_NATIVE_SAVE_PHOTO_CALLBACK,NativeConst.STATUS_SUCCESS)
		elseif ret == NativeConst.STATUS_FAILED then
			if tostring(param) == "1" then
				--G_Prompt:showTip(Lang.get("lang_permission_tip_save_photo"))
				G_SignalManager:dispatch(SignalConst.EVENT_NATIVE_SAVE_PHOTO_CALLBACK,NativeConst.STATUS_FAILED)
			else
				--G_Prompt:showTip(Lang.get("save_failed"))
			end
		end
	elseif event == NativeConst.SDKAgreementResult then --隐私协议回调
		self:_onAgreementResultProc(ret, param)
	elseif event == NativeConst.SDKACEReport then --隐私协议回调
		
    elseif event == NativeConst.SDKUnbindResult then --鸿蒙解绑
        self:_harmonyUnbindProc(ret)
    elseif event == NativeConst.SDKGetAccountInfo then --账号绑定信息
        self:_getAccountInfoProc(ret, param)
	end
end

function GameAgent:isNewSDK()
    local Version = require("yoka.utils.Version")
    local platform = G_NativeAgent:getNativeType()
    local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
    return (appVersionNumber >= 30000 and (platform == "android" or platform == "ios") and LangUtils.isChinese()) or
            (appVersionNumber >= 30000 and (platform == "android" or platform == "ios") and LangUtils.isEastAsian()) or 
            (appVersionNumber >= 30182 and (platform == "android" or platform == "ios") and LangUtils.isInternational() and not LangUtils.isVietnam())--GSSDK版本
end

function GameAgent:_extensionProc(sdkInfo)
    -- self._isRealName = exts[2] == "1"
    self._sdkRealName = sdkInfo.realNameStatus == 1
    self._isAdult = sdkInfo.isAdult == 1
end


function GameAgent:_logoutProc()
    if LangUtils.isChinese() then
        G_NativeAgent:setAgreementStatus(0)
        local scheduler = require("cocos.framework.scheduler")
        scheduler.performWithDelayGlobal(function()
                --G_NativeAgent:openAgreement()
            end, 1.0)
    end
end

function GameAgent:_onGetPermissionProc(param)
	local result = param
	local result = string.split(result, "|")
	local type = result[1]
	local isAgree = result[2]
	local delayTime = cc.DelayTime:create(1)
	local login = cc.CallFunc:create(
		function()
			if type == "1" then
				if isAgree == "0" then
					--拒绝
					G_Prompt:showTip(Lang.get("lang_permission_tip_voice"))
					local voiceAuth = G_StorageManager:load("voice_auth") or {}
					voiceAuth["authed"] = false
					G_StorageManager:save("voice_auth", voiceAuth)
				elseif isAgree == "1" then
					local voiceAuth = G_StorageManager:load("voice_auth") or {}
					voiceAuth["authed"] = true
					G_StorageManager:save("voice_auth", voiceAuth)
				end
			end
			
			if type == "2" then --相册
				
				if isAgree == "0" then --失败
					G_SignalManager:dispatch(SignalConst.EVENT_NATIVE_SAVE_PHOTO_CALLBACK,NativeConst.STATUS_FAILED)
				end
			end
			
			--if type == "2" and isAgree == "0" then
				----拒绝
				--G_Prompt:showTip(Lang.get("lang_permission_tip_save_photo"))
			--end
		end
	)
	G_TopLevelNode:runAction(cc.Sequence:create(delayTime, login))
end

function GameAgent:_onAgreementResultProc(ret, param)
	if ret == NativeConst.STATUS_SUCCESS then
		--同意协议
		print("_onAgreementResultProc STATUS_SUCCESS")
		G_NativeAgent:setAgreementStatus(1)
		local AgreementSetting = require("app.data.AgreementSetting")
		AgreementSetting.saveAgreementIsCheck(true, "check")
		AgreementSetting.saveAgreementIsCheck(true, AgreementSetting.getPrivacyWords())
		--G_SignalManager:dispatch(SignalConst.EVENT_AGREE_SECRET)
	else
		--拒绝协议
		print("_onAgreementResultProc STATUS_FAILED")
		G_NativeAgent:setAgreementStatus(0)
        os.exit()
	end
end

--{
	--"event_id":"99",
	--"label":"client_deposit",
	--"start_time":1650427440075,   ---支付时间戳
	--"parameters":{
		--"recharge_channle":"PayPal",---PayPal,WeChatPay,Alipay,CodaPay等支付渠道
		--"userLev":20,    ---角色等级
		--"vipLev": "1",   ---vip等级
		--"is_success":"true",-----支付成功:true,支付失败:false
		--"userName":"33Sm1g0uco2g9cb.pb",----账号id
		--"role_name":"TomJerry",  ------角色名称
		--"userId":"130000008363",------角色id
		--"areaName": "100100001",---区服id
		--"product_id": "com.sanguosha.mjz.gift3",---购买商品名称
		--"amount":"99",----------购买商品金额
		--"order_id": "2677740688359030784",---订单id
		--"currency_unit": "USD",---货币单位
	--}
--}
--currencyUnit,
--isSuccess,
--roleName,
--orderId,
--amount,
--productId,
--areaName,
--rechargeChannle,
--userLevel,
--vipLevel,
--userId,
--userName,
--sid,
function GameAgent:_buildPayParam(param, success)
	local payInfo = json.decode(param)
	dump(payInfo)
	local payType = payInfo.payType
	local orderId = payInfo.payOrderID
	local productId = payInfo.skuId
	local productName = payInfo.skuName
	local amount = tonumber(payInfo.price)
	local currencyUnit = "USD"
	local appOrderId = ""
	if LangUtils.isChinese() then
		-- "<var>" = {
		--     "buyNum"        = 0
		--     "coinName"      = ""
		--     "coinNum"       = 0
		--     "extension"     = "{"app_order_id":"2798726373441536000","orderid":"1590995561100742656","payType":"alipay"}"
		--     "gameNotifyUrl" = ""
		--     "orderID"       = "2798726373441536000"
		--     "orderName"     = "自在西游-6仙玉"
		--     "payNotifyUrl"  = ""
		--     "price"         = 600
		--     "productDesc"   = "6仙玉"
		--     "productId"     = "com.yokaverse.zzxy.6jadestones"
		--     "productName"   = "6仙玉"
		--     "ratio"         = 0
		--     "roleId"        = "30000000115"
		--     "roleLevel"     = "6"
		--     "roleName"      = "czj"
		--     "roleParty"     = ""
		--     "sdkUserId"     = "210163724763"
		--     "serverId"      = "4"
		--     "serverName"    = "提审服"
		--     "userId"        = 13148
		--     "vip"           = ""
		-- }
		local Version = require("yoka.utils.Version")
		local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
		if appVersionNumber < 10100 then--公测版本
			return
		end
		currencyUnit = "RMB"
		local platform = G_NativeAgent:getNativeType()
		--"{\"product_id\":\"com.yokaverse.zzxy.6jadestones\",\"order_id\":\"1592070819418628096\",\"payType\":\"1009\",\"app_orderid\":\"2800401105744297984\",\"price\":\"6.00\",\"pay_type\":\"1009\",\"orderid\":\"1592070819418628096\",\"productid\":\"com.yokaverse.zzxy.6jadestones\"}",
		if platform == "ios" then
			if payInfo.pay_type == "" or payInfo.pay_type == nil then
				payType = "iOS"
			else
				payType = payInfo.pay_type------
			end
			orderId = payInfo.orderid
			if payInfo.product_id == "" or payInfo.product_id == nil then
				productId = self._curPayProductId
			else
				productId = payInfo.product_id
			end
			productName = payInfo.productName
			appOrderId = payInfo.app_orderid---
			amount = success and amount or self._curPayPrice
			if not success and payInfo.fail_desc and payInfo.fail_desc ~= "" then
				G_Prompt:showTip(payInfo.fail_desc)
			end
			if payInfo.currency_code ~= "" then
				currencyUnit = payInfo.currency_code
			end
		elseif platform == "android" then
			local extension = payInfo.extension
			if extension then
				local extensionArray = json.decode(extension)
				appOrderId = extensionArray.app_order_id
				payType = extensionArray.payType
				orderId = extensionArray.orderid
			end
			amount = success and amount or 0
			--amount = amount / 100 --使用元作为单位
			productId = payInfo.productId
			productName = payInfo.productName
		end
	end
	
	--local ShopDataHelper = require("app.utils.data.ShopDataHelper")
	--local currency = ShopDataHelper.getShopDetailCurrency()
	--local currencyUnit = currency == nil and "USD" or currency
	
	local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
	if appVersionNumber < 10000 then
		--小于1.0.0版本
		local targetPlatform = cc.Application:getInstance():getTargetPlatform()
		if device.language == "vn" or device.language == "ids" then
			--越南、印尼
			if amount and targetPlatform == cc.PLATFORM_OS_ANDROID then
				amount = amount / 100
			end
		end
	end
	
	
	local recharge_channle = payType == nil and "" or payType
	local userLev = tostring(G_UserData:getBase():getLevel())
	local vipLev = "0"
	local is_success = success and "true" or "false"
	local userName = self._topUserID == nil and "" or self._topUserID
	local role_name = G_UserData:getBase():getName() == nil and "" or G_UserData:getBase():getName()
	local userId = G_UserData:getBase():getId() == nil and "" or tostring(G_UserData:getBase():getId())
	local server = self:getLoginServer()
	local areaName = "0"
	if server then
		areaName = tostring(server:getServer())
	end
	local product_id = productId == nil and "" or productId
	local amount = tostring(amount)
	local order_id = orderId == nil and "" or orderId
	local currency_unit = currencyUnit
	local app_orderId = appOrderId == nil and "" or appOrderId
	
	local data = {
		recharge_channle = recharge_channle,
		userLev = userLev,
		vipLev = vipLev,
		is_success = is_success,
		userName = userName,
		role_name = role_name,
		userId = userId,
		areaName = areaName,
		product_id = product_id,
		amount = amount,
		order_id = order_id,
		currency_unit = currency_unit,
		app_orderid = app_orderId,
	}
	print("_buildPayParam data:")
	dump(data)
	return data
end

function GameAgent:queryProductDetails(callback)
	if callback then
		--self._testCallback = callback
	end
	local PayHelper = require("app.utils.PayHelper")
	local productIds = PayHelper.getAllProductId()
	local strProductId = ""
	for _, productId in pairs(productIds) do
		strProductId = strProductId .. productId .. ","
	end
	strProductId = string.sub(strProductId, 1, string.len(strProductId) - 1)
	G_NativeAgent:queryProductDetail(strProductId)
end

--------------------------------------------------------------------------------------------------------------------
-- 登陆游戏
function GameAgent:loginGame()
    crashPrint("[GameAgent] loginGame")
	if self._bCanEnterMainview then
		--直接进游戏
		self:_onLoginedGame()
	elseif self._bCanEnterCreate then
		self._bCanEnterCreate = false
		G_SceneManager:showScene("create")
	elseif OFFLINE_MODE then
		-- [OFFLINE] token membawa (serverId, slotId) yang dipilih di layar Login
		local server = self:getLoginServer()
		if server and G_OfflineDB then
			local sid = server:getServer()
			local slot = G_OfflineDB:getSelectedSlot(sid)
			self._ticket = G_OfflineDB.makeLoginToken(sid, slot)
			crashPrint("[GameAgent] loginGame OFFLINE sid=" .. sid .. " slot=" .. slot)
			self:_sendLoginGame(self._ticket, sid, "offline", "offline")
		end
	else
        local channel_id
        if G_GameAgent:isNewSDK() then
            channel_id = G_NativeAgent:getCpsId()
        else
            channel_id = G_NativeAgent:getChannelId()
        end
        if channel_id == "" or channel_id == nil then
            channel_id = "0"
        end
		local device_id = G_NativeAgent:getDeviceId()
		local server = self:getLoginServer()
		if server then
            if not self:isNewSDK() and not G_NativeAgent:isChannelBiliBili() and not G_NativeAgent:isChannelLeidian() then
                --非B站渠道 需要打点前移
                G_NativeAgent:eventLogin()
            end
			self:_sendLoginGame(self._ticket, server:getServer(), channel_id, device_id)
		end
	end
end

-- 发送登陆协议
function GameAgent:_sendLoginGame(token, sid, channel_id, device_id)
	-- 新老账号的引导id
	-- local configGuideName   = G_Parameter:get("guide_point")
	-- if G_UserData:getBase():isNewGuide2() then
	-- 	configGuideName = G_Parameter:get("guide_point_new")
	-- end
	-- local TutorialConfig    = require("app.scene.view.tutorial.TutorialConfig")
	-- local guildId           = TutorialConfig.MAP_NAME_TO_ID[configGuideName] + 1

	-- 新老引导都会卡点在900，这里直接写死了，因为登录的时候还不知道是不是新引导2.0
	local guildId = 901

    -- 资源包整包是否完成
    local extraFinish       = true
    local platform          = G_NativeAgent:getNativeType() 
    if platform == "win32" or platform == "windows" then
        -- windows不处理资源下载
    else
        extraFinish         = G_GameAssetManager:checkExtraPackageAssetFinish() 
    end
    
    local osVersion 		= G_NativeAgent:getOSVersion()
    G_NetworkManager:send(
        MessageIDConst.ID_C2S_Login,
		{
			token = token,
			sid = sid,
			channel_id = channel_id,
			device_id = device_id .. "####" .. osVersion,
			version = Version.toNumber(VERSION_RES),
			isFullPackages = extraFinish,
			guide_id = guildId
		}
	)
end

--
function GameAgent:activateAccount(code)
	G_NetworkManager:send(
		MessageIDConst.ID_C2S_ActivateAccount,
		{
			code = code
		}
	)
end

--发送年龄
function GameAgent:_sendAge(age)
	G_NetworkManager:send(
		MessageIDConst.ID_C2S_AuthVerify,
		{
			verify_age = age
		}
	)
end

--
function GameAgent:_recvActivateAccount(id, msg)
	if msg.ret == MessageErrorConst.RET_OK then
		self:_onVerifyServerStatus()
		G_SignalManager:dispatch(SignalConst.EVENTT_POPUP_CLOSE)
	elseif msg.ret == MessageErrorConst.RET_ACTIVATE_ALREADY_USE then
		--激活码已经被使用
		self:_onUUIDActivateAlreadyUse()
	elseif msg.ret == MessageErrorConst.RET_ACTIVATE_INVALID then
		--无效激活码
		self:_onUUIDActivateInvalid()
	end
end

-- 处理登陆返回协议
function GameAgent:_recvLogin(id, msg)
	--print("GameAgent:_recvLogin")
	--dump(msg,nil,100)
    if self:_checkGrayVesion(msg) then
        return
    end
	
	if msg.time and msg.zone and msg.ret ~= MessageErrorConst.RET_SERVER_MAINTAIN then
		local t = msg.time
		local zoneMiniutes = msg.zone
		zoneMiniutes = zoneMiniutes - 720
		local zone = zoneMiniutes / 60

		print( "_recvLogin ===== set server time: " .. t  .."," .. zone)
		G_ServerTime:setTime(t, zone)
	end
	
    if msg.ret == MessageErrorConst.RET_NO_FIND_USER then
        -- 创建角色
        --G_NetworkManager:setSession(msg.uid,msg.sid)
		local serverStatus = rawget(msg,"server_status")
		if serverStatus then
			local server = G_GameAgent:getLoginServer()
			if server then
				server:setStatus(serverStatus)
			end
		end
		
        self:_onVerifyServerStatus()
    elseif msg.ret == MessageErrorConst.RET_LOGIN_REPEAT then
        -- 重复登录
        self:_onNeedRelogin()
    elseif msg.ret == MessageErrorConst.RET_SERVER_MAINTAIN then
        -- 服务器维护
        self:_onMaintain()
    elseif msg.ret == MessageErrorConst.RET_LOGIN_BAN_USER then
        -- 封号了
		local banTime = rawget(msg,"unban_time") or 0
		local banDuration = rawget(msg,"ban_duration")
		self:_onBanUser(banTime,banDuration)
	elseif msg.ret == MessageErrorConst.RET_LOGIN_TOKEN_TIME_OUT then
		--登录token无效
		self:_onTokenExpired()
	elseif msg.ret == MessageErrorConst.RET_SERVER_NO_OPEN then
		-- 服务器未开启
		self:_onNotAllowed()
	elseif msg.ret == MessageErrorConst.RET_VERSION_ERR then
		-- 客户端版本错误

		self:_onWrongVersion()
	elseif msg.ret == MessageErrorConst.RET_SERVER_CLOSE_REGIST then
		-- 限制注册
		self:_onStopRegister()
	elseif msg.ret == MessageErrorConst.RET_OK then
		-- 登陆成功
		G_NativeAgent:eventCustom("AT_login_success", "login_success") --登录成功
        G_NativeAgent:guideEvent("30", "AT_NEW_ENTER_GAME_SUCCESS")--进入游戏区服成功
		G_NetworkManager:setSession(msg.uid, msg.sid)
		G_UserData:setLogin(true)

		G_AudioManager:removeDelayHandler()
		self:_onLoginSuccess()
	elseif msg.ret == MessageErrorConst.RET_TEMPORARY_BAN then
		-- 临时封号
		self:_onTempBanUser()
	elseif msg.ret == MessageErrorConst.RET_UUID_NOT_ACTIVATE then
		-- 账号未激活
		self:_onUUIDNotActivate()
	elseif msg.ret == MessageErrorConst.RET_LOGIN_BAN_IP_ALL_SERVER then
		--全服封IP
		self:_onBanIp()
	elseif msg.ret == MessageErrorConst.RET_LOGIN_BAN_DEVICE_ALL_SERVER then
		--全服封设备
		self:_onBanDevice()
	elseif msg.ret == MessageErrorConst.RET_LOGIN_NEED_DOWNLOAD_EXTRA then
		-- 老账号，需要下载资源包整包
		self:_onOldUserDownloadExtra()
    elseif msg.ret == MessageErrorConst.RET_CLIENT_NEED_VERIFY then
        self:_getVerifyNotice()
	else
		--未知错误
		self:_onUnknownError(msg)
	end
end

-- 老账户，下载资源整包
function GameAgent:_onOldUserDownloadExtra()
	G_SignalManager:dispatch(SignalConst.EVENT_OLD_USER_DOWNLOAD_EXTRA)
end

function GameAgent:_enterGame()
	G_NetworkManager:setSession(self._uid, self._sid)
	-- is login true
	G_UserData:setLogin(true)
	self:_onLoginSuccess()
end

--强制输入秘钥，成功后创角
function GameAgent:_onVerifyServerStatus()
	local secretKeyInputSuccess = function()
		self:_onNeedCreateRole()
	end
	local isNeedInputSecretKey = function()
		if G_ConfigManager:isAppstore() then
			return false
		end
		local server = G_GameAgent:getLoginServer()
		if not server then
			return false
		end
		local ServerConst = require("app.const.ServerConst")
		--print("---------- server status "..server:getStatus())
		if not ServerConst.isNeedSecretKeyServer(server:getStatus()) then
			return false
		end
		return true
	end
	if isNeedInputSecretKey() then
		--print("GameAgent:_onVerifyServerStatus need input SecretKey")
		local cancelCallback = function()
			G_NetworkManager:reset()
		end

		UIPopupHelper.popupSecretKeyInput(secretKeyInputSuccess, cancelCallback)
	else
		secretKeyInputSuccess()
	end
end

--登陆游戏成功, 此时应该还没取到角色数据
function GameAgent:_onLoginSuccess()
	-- 登录成功自定义事件
	--crashPrint("<GameAgent:_onLoginSuccess send custom login event>")
	--G_NativeAgent:eventLogin()
	G_SignalManager:dispatch(SignalConst.EVENT_REMOVE_VIDEO_SOUND)
	
	G_UserData:getUserSetting():setUserLogin()
	
    --此时保存成功登陆的服务器ID
    local server = self:getLoginServer()
    G_ServerListManager:setLastServerId(server:getServer())
    crashPrint("[GameAgent] _onLoginSuccess<" .. server:getServer() .. ">")

    G_NetworkManager:startHeartBeatService()
    G_NetworkManager:startServerTimeService()
    --这里我们不需要等对时返回,理论上来说这条协议是网关返回,所以肯定是第一条返回的
	--G_HandlersManager.coreHandler:sendFlush() -- 获取基本数据
	local ServerListDataHelper = require("app.scene.view.login.ServerListDataHelper")
	local role = ServerListDataHelper:getRoleWithServerId(server:getServer())
	G_NativeAgent:MTPLogin(
		99,
		server:getServer(),
		self._topUserID .. "_" .. server:getServer(),
		self._sdkUserName
	)
	self:_sendFlush()
    
    --G_NativeAgent:queryProduct()
end

-- 需要创建角色
function GameAgent:_onNeedCreateRole()
    local server = self:getLoginServer()
    G_ServerListManager:setLastServerId(server:getServer())
    crashPrint("[GameAgent] _onNeedCreateRole<" .. server:getServer() .. ">")
	self._bCanEnterCreate = true
	
    local scene = G_SceneManager:getRunningSceneName()
    if scene == "create" then
        crashPrint("[GameAgent] _onNeedCreateRole<create finish>")

        self._bCanEnterCreate = false

        -- 发送缓存协议
        G_NetworkManager:checkLoginedGame()
    else
        -- end
        --
        local createRole = function()
			G_AudioManager:removeDelayHandler()
			
			self._bCanEnterCreate = false
            local sid = tonumber(server and server:getServer()) or 0
            if OFFLINE_MODE and CONFIG_TUTORIAL_ENABLE and G_OfflineDB and not G_OfflineDB:isDevServer(sid) and not G_OfflineDB:getPendingClone(sid) then
                self:createRole("", 5, false)
                return
            end
            G_SceneManager:showScene("create")
        end
        --
        -- if G_TutorialManager:isTutorialEnabled() then
        --     crashPrint("[GameAgent] _onNeedCreateRole<opening tutorial>")
        --     G_TutorialManager:hasOpeningTutorial(createRole)
        -- else
            crashPrint("[GameAgent] _onNeedCreateRole<enter create scene>")
        --createRole()
		
		
		if G_ConfigManager:isAvoidHooked() then
			--开关打开
			--if self:isAdult() or self:isRealNameChecking() then --已成年
			if self:isAdult() then --已成年
				print("[GameAgent:_onNeedCreateRole] 已成年")
				createRole()
			else
				print("[GameAgent:_onNeedCreateRole] 未成年")
				G_Prompt:showTip(Lang.get("lang_before_12_yesrs_tips"))
				self:returnToLogin()
				return
			end
		else
			createRole()
		end
	end
end

--角色在他处登陆
function GameAgent:_onNeedRelogin()
	crashPrint("[GameAgent] _onNeedRelogin")
	G_NetworkManager:reset()
	local opgame = G_NativeAgent:getOpGameId()
	if opgame == "1005" or opgame == "1006" or opgame == "1007" or opgame == "1008" then
		self._ticket = nil
		self._isLogin = false
	end
	self:resetSDK()
	UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_relogin"), true)
end

--维护中
function GameAgent:_onMaintain()
	G_NetworkManager:reset()
	UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_mantain"), true)
end

--玩家被封禁
function GameAgent:_onBanUser(banTime,banDuration)
	G_NetworkManager:reset()
	if banTime == 0 then
		UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_ban_user"),true,Lang.get("lang_common_button_confirm"))
	else
		
		local date = G_ServerTime:getDateObject(banTime)
		local day = string.format("%02d",date.day)
		local month = string.format("%02d",date.month)
		local min = string.format("%02d",date.min)
		local hour = string.format("%02d",date.hour)
		local str = Lang.get("lang_ban_user_tips",{duration = banDuration/86400,year = date.year,month = month,day = day,hour = hour,min = min})
		UIPopupHelper.showOfflineDialog(str, true)
	end
end

--临时封号
function GameAgent:_onTempBanUser()
	G_NetworkManager:reset()
	UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_temp_ban"), true)
end

--token 过期
function GameAgent:_onTokenExpired()
	crashPrint("[GameAgent] _onTokenExpired")
	G_NetworkManager:reset()
	UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_token_expired"), true)
end

-- 即将开服提示
function GameAgent:_onNotAllowed()
	crashPrint("[GameAgent] _onNotAllowed")
	G_NetworkManager:reset()

	local txt = Lang.get("sdk_platform_allowed")
	local server = self:getLoginServer()
	if server and server:getOpentime() then
		local curTime = tostring(G_ServerTime:getTime() or os.time())
		if curTime > server:getOpentime() then
			txt = Lang.get("lang_sdk_platform_state_4")
		else
			local m = os.date("%m", server:getOpentime())
			local d = os.date("%d", server:getOpentime())
			local t = os.date("%H:%M", server:getOpentime())
			txt = Lang.get("sdk_platform_open_time", {month = m, day = d, time = t})
		end
	end

	UIPopupHelper.showOpenServerTips(txt)
end

-- 版本号错误
function GameAgent:_onWrongVersion()
	crashPrint("[GameAgent] _onWrongVersion")
	G_NetworkManager:reset()
	self._needVersionUpdate = true
	local btnStr = Lang.get("sdk_platform_to_update")
	UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_version"), true,btnStr)
end

-- 账号未激活
function GameAgent:_onUUIDNotActivate()
	crashPrint("[GameAgent] _onUUIDNotActivate")
	--G_NetworkManager:reset()
	--UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_uuid_not_activate"), true)

	local callback = function(name, psw)
		self:activateAccount(name)
		return true
		--返回false关闭弹窗，否则保留弹窗
	end
	local cancelCallback = function()
		G_NetworkManager:reset()
	end
	--[[
	local PopupLogin = require("app.ui.PopupLogin")
	local login = PopupLogin.new(callback)
	login:openWithAction()
	]]
	local UIPopupHelper = require("app.utils.UIPopupHelper")
	UIPopupHelper.popupInputAccountActivationCode(callback, cancelCallback)
end

--激活码被使用
function GameAgent:_onUUIDActivateAlreadyUse()
	crashPrint("[GameAgent] _onUUIDActivateAlreadyUse")
	--G_NetworkManager:reset()
	--UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_uuid_activate_already_use"), true)
	G_Prompt:showTip(Lang.get("sdk_platform_uuid_activate_already_use"))
end

--激活码无效
function GameAgent:_onUUIDActivateInvalid()
	crashPrint("[GameAgent] _onUUIDActivateInvalid")
	--G_NetworkManager:reset()
	--UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_uuid_activate_invalid"), true)
	G_Prompt:showTip(Lang.get("sdk_platform_uuid_activate_invalid"))
end

-- 限制注册
function GameAgent:_onStopRegister()
	crashPrint("[GameAgent] _onStopRegister")
	G_NetworkManager:reset()
	UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_stop_register"), true)
end

-- 登陆未知错误
function GameAgent:_onUnknownError(decodeBuffer)
	crashPrint("[GameAgent] _onUnknownError")
	G_NetworkManager:reset()

	local msg = Lang.get("sdk_platform_unknown_error")
	local okStr = nil
	if decodeBuffer ~= nil and decodeBuffer.ret ~= nil then
		local msgInfo = require("app.config.net_msg_error").get(decodeBuffer.ret)
		--角色已删除  按钮文本显示 确认
		if decodeBuffer.ret == 29 then
			okStr = Lang.get("common_btn_sure")
		end
		if msgInfo ~= nil then
			msg = msgInfo.error_msg
		else
			msg = msg .. ":" .. decodeBuffer.ret
		end
	end

	UIPopupHelper.showOfflineDialog(msg, true,okStr)
end

-- ip被封
function GameAgent:_onBanIp()
	crashPrint("[GameAgent] _onBanIp")
	G_NetworkManager:reset()
	UIPopupHelper.showOfflineDialog(Lang.get("sdk_ban_ip"), true)
end

--设备被封
function GameAgent:_onBanDevice()
	crashPrint("[GameAgent] _onBanDevice")
	G_NetworkManager:reset()
	--UIPopupHelper.showOfflineDialog(Lang.get("sdk_ban_device"), true)
	UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_ban_user"),true,Lang.get("lang_common_button_confirm"))
end

--------------------------------------------------------------------------------------------------------------------
--
function GameAgent:createRole(roleName, heroType,isSkip)
	self:_sendCreateRole(roleName,heroType,isSkip)
end

-- 发送创建协议
function GameAgent:_sendCreateRole(roleName,heroType,isSkip)
	G_NetworkManager:send(
		MessageIDConst.ID_C2S_Create,
		{
			name = roleName,
			type = heroType,
			is_skip = isSkip or false
		}
	)
end

-- 处理创建返回协议
function GameAgent:_recvCreateRole(id, message)
	if message.ret == MessageErrorConst.RET_OK then
		G_RoleListManager:setPlayerBackUnvalid(true)

		G_NetworkManager:setSession(message.uid, message.sid)
		G_UserData:setLogin(true)
		self:_onCreatedRole()
		self:_onLoginSuccess()
		G_SignalManager:dispatch(SignalConst.EVENT_CREATED_ROLE)
	elseif message.ret == MessageErrorConst.RET_CLIENT_NEED_VERIFY then
		self:_getVerifyNotice()
	end
end

--新引导，修改阵营
function GameAgent:c2sSetRoleCamp(camp,skip,name)
	local is_skip = skip
	if is_skip == nil then
		is_skip = false
	end
	G_NetworkManager:send(MessageIDConst.ID_C2S_SetRoleCamp,{camp = camp,is_skip = is_skip,name = name})
end

-- 新引导，修改阵营
function GameAgent:_s2cSetRoleCamp(id,message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end

	if G_UserData:getBase():isNewGuide2() then
		G_NativeAgent:eventCustom("AT_guide_013", "guide_013") -- 输入名字-创角成功
		local msgResult = rawget(message,"result")
		if msgResult and msgResult ~= "" then
			G_Prompt:showTip(Lang.get("txt_check_error_black_word"))
			-- self:_setName(msgResult)
			return
		end
	end
	
	-- 新引导选择阵营完成，上报打点
	G_UserData:getBase():sendNewGuidePoint("choose_camp")
    G_NativeAgent:guideEvent("90", "AT_NEW_CHOOSE_CAMP")--阵营选择完成
	G_UserData:setFlush(false)
	self:_sendFlush()
end

--
function GameAgent:_onCreatedRole()
	-- 更新数据
    self:_updateGameData()

    --推送创角事件
    G_NativeAgent:eventCreateRole()
    --
    G_NativeAgent:adRegister()
	
	self:_sendCustomEvent()
end

function GameAgent:_sendCustomEvent()
	-- 创角自定义事件
	crashPrint("<G_NativeAgent:eventCustom send custom create event>")
	--G_NativeAgent:eventCreateRole()

	-- 注册自定义事件
	local history = G_StorageManager:load("custom_event_save")
	history = history or {}
	if not history["complete_registration"] then
		crashPrint("<G_NativeAgent:eventCustom send custom Complete Registration event>")
		G_NativeAgent:eventCustom("AT_Reg_Finish","完成注册")
	end
	
	history["complete_registration"] = true
	G_StorageManager:save("custom_event_save",history)
end

--------------------------------------------------------------------------------------------------------------------
-- 发送刷新数据协议
function GameAgent:_sendFlush()
	G_NetworkManager:send(MessageIDConst.ID_C2S_Flush, {})
end

-- 处理刷新返回协议
function GameAgent:_recvFlush(id, message)
	if message.ret == MessageErrorConst.RET_OK then
		G_SignalManager:dispatch(SignalConst.EVENT_RECV_FLUSH_DATA)
		G_NetworkManager:checkLoginedGame()
        G_SignalManager:dispatch(SignalConst.EVENT_LOGIN_SUCCESS)
		G_AssistantManager:checkChangeSpeed()
        if not G_UserData:isFlush() then
            G_SignalManager:dispatch(SignalConst.EVENT_FIRST_PAY_LOGIN_TIME_NTF, message.today_online_time)
            G_UserData:setFlush(true)
            G_UserData:getBase():setOnlineTime(message.today_online_time)
			
			self:_sendRefreshData()
			
			
			local scene = G_SceneManager:getRunningSceneName()
			if scene == "create" then
				self:_onLoginedGame()
				return
			end
			
			self._bCanEnterMainview = true
			if G_ConfigManager:isAvoidHooked() then
				--开关打开
				--if self:isAdult() or self:isRealNameChecking() then --已成年
				if self:isAdult() then --已成年
					print("[GameAgent:_recvFlush] 已成年")
					self:_onLoginedGame()
				else
					print("[GameAgent:_recvFlush] 未成年")
					G_Prompt:showTip(Lang.get("lang_before_12_yesrs_tips"))
					self:returnToLogin()
					return
				end
			else
				self:_onLoginedGame()
			end
		end
	end
end

function GameAgent:_sendRefreshData()
	-- 获取支线关卡数据
	G_UserData:getStage():requestAllStage()
	-- 门派晚宴
	G_UserData:getGuildCelebrate():c2sGuildCelebrateGetFoodMenu()
	
	-- 请求充值商店信息
	G_UserData:getHotGiftData():queryShopData()

	-- 请求战灵商店
	G_UserData:getBattleSoul():queryShopData()

	-- 请求玩偶商店
	G_UserData:getDollData():queryShopData()
	
	-- 开服3天的竞技排行
	local openDay = G_UserData:getBase():getOpenServerDayNum()	--开服天数
	local arena_act_show_day = G_Parameter:get("arena_act_show_day")
	if openDay <= arena_act_show_day and FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUN_ARENA_ACT) then
		G_UserData:getArenaData():c2sGetArenaActRank(true)
	end
	
	-- 上报客户端语言
	G_UserData:getBase():c2sSetClientTag(true)
	
	-- 日常门派战
	G_UserData:getDailyGuildWarData():c2sFetchMobaSimpleFightingData(true)
	
	G_UserData:getWestLake():checkWestLakeChess()
	
	G_UserData:getNineGridChess():checkNineGridChess()
	
	-- if FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_SPECIAL_FIRSTPAY) then
		G_UserData:getSpecialFirstPay():c2sGetFirstGiftInfo()
	-- end

	if FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_WIZARD_TRIAL) and G_UserData:getWizardTrial():getAuto_boss_id() == 0 then
		G_UserData:getWizardTrial():c2sWizardTrialEnterBossScene()
	end

	if FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_SOULCARD_VOYAGE_EVENT) then
		G_UserData:getSoulcardVoyage():c2sSoulCardVoyageInfo()
		G_UserData:getSoulcardVoyage():c2sSoulCardVoyageShipReport()
	end

	if G_UserData:getNewBie():isNewFuncOpenServer() and FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_NEWBIE_RED_GENERAL) then
		G_UserData:getNewBie():c2sGetNewbieRedHeroData()
	end
	if FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_EQUIPMENT_ACTIVITY_SPRINT) or
		FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_PET_ACTIVITY_SPRINT) or
		FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_BATTLE_SOUL_GACHA_SPRINT) or
		FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_MYTHIC_EQUIPMENT_SUMMON_SPRINT) then
		G_UserData:getSprint():c2sDrawSprintInfo()
	end


	if FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_LIBRARY) then
		G_UserData:getLibraryStage():c2sLibraryMgrGetInfo()
	end
	
	if FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_PET_ACTIVITY) then
		local DrawActivityConst = require("app.const.DrawActivityConst")
		G_UserData:getDrawActivity():c2sPetActivityInfo(DrawActivityConst.DRAW_ACTIVE_TYPE_PET)
	end
end

--
function GameAgent:_onLoginedGame()
	crashPrint("[GameAgent] _onLoginedGame")
	self._bCanEnterMainview = false
	--初始化新手引导
	G_ServiceManager:start()
	G_RollNoticeService:start()
	G_RealNameService:start()
	G_TutorialManager:reset()
	G_BulletScreenManager:start()
	G_MineNoticeService:start()
	G_GuildSnatchRedPacketServe:start()
	G_TicketSnatchRedPacketServe:start()
	
	local eventFunc = function()
		local VoiceAgent = require("app.agent.VoiceAgent")
		local gameUserID = G_UserData:getBase():getId()
		G_VoiceAgent:setAppId(VoiceAgent.APP_ID)
		G_VoiceAgent:setAppKey(VoiceAgent.APP_KEY)
		G_VoiceAgent:setOpenId(tostring(gameUserID))
		G_VoiceAgent:init()
		G_VoiceAgent:setMicVolume(100)
		G_VoiceAgent:setSpeakerVolume(100)
		--添加本地通知
		--设置sdk数据
		self:_updateGameData()
		-- 推送登陆成功事件
        if self:isNewSDK() then
            G_NativeAgent:eventLogin()
        else
            if G_NativeAgent:isChannelBiliBili() or G_NativeAgent:isChannelLeidian() then
                --非B站渠道 需要打点前移 B站还是在这打点
                G_NativeAgent:eventLogin()
            end       
        end		
		G_NativeAgent:adLogin()
		G_NativeAgent:retryPay()
        G_NativeAgent:preEvent("210", "角色登录成功" )

	end
	
	local isNewGuide = G_UserData:getBase():isNewGuide()
	print("-------- changeName count "..G_UserData:getBase():getChange_name_count()..", getSkip "..G_UserData:getBase():getSkip_guide())
	
	-- 登陆完成，新剧情上报打点
	G_UserData:getBase():sendNewGuidePoint("enter_game")
	if G_UserData:getBase():getChange_name_count() < 1 and G_UserData:getBase():getSkip_guide() > 0 then
		eventFunc()
		G_SceneManager:showScene("create/create_name")
	else
		-- 如果有新手引导，则会进入新手引导流程，否则进入正常流程
		if not isNewGuide then
			-- 老的引导格式
			G_TutorialManager:hasLoginTutorial(
				function()
					G_SceneManager:showScene("main")
				end
			)
			eventFunc()
		else
			if (CONFIG_TUTORIAL_ENABLE ~= nil and CONFIG_TUTORIAL_ENABLE == false) then
				-- 没有引导
				local camp = G_UserData:getBase():getCamp()
				if camp <= 4 then
					-- 玩家已修改阵营
					G_TutorialManager:hasLoginTutorial(
						function()
							G_SceneManager:showScene("main")
						end
					)
					eventFunc()
				else
					-- 玩家尚未修改阵营
					G_SceneManager:showScene("newCreate")
				end
			else
				-- 新的引导格式
				local TutorialBehaviorHelper = require("app.scene.view.tutorial.TutorialBehaviorHelper")
				local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
				local chapterUnitData = ChapterDataHelper.getGlobalChapterById(1)
				if chapterUnitData:getPointIndex() == 0 then
					G_SceneManager:showScene("newCreate/startStory")
				else
					local camp = G_UserData:getBase():getCamp()
					if camp <= 4 then
						-- 玩家已修改阵营
						G_TutorialManager:hasLoginTutorial(
							function()
								--没有通关支线1-1
								if G_UserData:getBase():isNewGuide2() and not TutorialBehaviorHelper.isDoneOneChapterNew() then
                                    G_SceneManager:popToRootAndReplaceScene("stage", 20101)	
								--没有领完橙将
								elseif G_UserData:getBase():isNewGuide2() and not TutorialBehaviorHelper.isDoneGetOrangeHeroNew() then
							        if not TutorialBehaviorHelper.isExtraPackageAssetFinish() then
	                                    TutorialBehaviorHelper.showPopupDownload()
	                                    G_UserData:setFlush(false)
	                                    return
	                                end
							        local WorldExploreChapter = require("app.config.world_explore_chapter")
							        local worldChapterData = WorldExploreChapter.get(10001)

							        G_SceneManager:popToRootScene()
							        G_SceneManager:showSceneForce("stageBranchChoose", worldChapterData)
								else
									G_SceneManager:showScene("main")
								end
								
							end
						)
						eventFunc()
					else
						-- 玩家尚未修改阵营
						G_SceneManager:showScene("newCreate")
					end
				end
			end
			
			
		end
	end
end

--
function GameAgent:_sendGetServerTime()
	G_NetworkManager:send(MessageIDConst.ID_C2S_GetServerTime, {})
end

-- 踢下线
function GameAgent:_recvKickOutUser(id, message)
    crashPrint("[GameAgent] _recvKickOutUser")
	
	-- 1  普通踢人 2 被封禁 3角色删除
	local reason = rawget(message,"reason") or 1
	local str = nil
	local okStr = nil
	if reason == 1 then
		str = Lang.get("sdk_platform_kickoutuser")
	elseif reason == 2 then
		str = Lang.get("lang_kick_user_forbidden")
	elseif reason == 3 then
		str = Lang.get("lang_kick_user_remove")
		okStr = Lang.get("common_btn_sure")
	end
	
	str = str or Lang.get("sdk_platform_kickoutuser")
	
    G_NetworkManager:reset()
    UIPopupHelper.showOfflineDialog(str, true, okStr)
end

-- 实名认证年龄返回
function GameAgent:_recvAuthVerify(id, message)
	crashPrint("[GameAgent] _recvAuthVerify")
end

-- 是否自动创角
function GameAgent:_recvIsAutoCreate(id, message)
    --推送创角事件
    if self:isNewSDK() then
        self:_newSDKAutoCreate(id, message)
    else
        G_NativeAgent:eventCreateRole()
    end
end

-- 新sdk数据上报
function GameAgent:_newSDKAutoCreate(id, message)
    release_print("GameAgent:_recvIsAutoCreate")
    local userId = rawget(message, "userID") or 0
    local time = rawget(message, "time") or 0
    local name = rawget(message, "name") or ""
    local serverId = self:getLoginServer():getServer()
    local serverName = self:getLoginServer():getName()
    G_NativeAgent:setGameData("gameUserID", userId)
    G_NativeAgent:setGameData("gameUserName", name)
    G_NativeAgent:setGameData("gameUserLevel", 1)
    G_NativeAgent:setGameData("serverId", serverId)
    G_NativeAgent:setGameData("serverName", serverName)
    G_NativeAgent:setGameData("createTime", time)
    G_NativeAgent:eventCreateRole()
end

-- 实名认证年龄返回
--function GameAgent:_recvGetAuthVerifyAge(id, message)
    --crashPrint("[GameAgent] _recvGetAuthVerifyAge")
	--self._age = message.age
--end

function GameAgent:_onEventLevelUp()
    --更新登陆
	local gameUserLevel = G_UserData:getBase():getLevel()
	G_NativeAgent:setGameData("gameUserLevel", gameUserLevel)

	--推送升级事件
	G_NativeAgent:eventLevelup()
end

function GameAgent:_onEventChangeScene(event, enter, sceneName)
	if enter then
		--
		if sceneName ~= "login" and sceneName ~= "logo" then
			-- 登陆过程中注销或切换账号
			if not self._isLogin then
				G_NetworkManager:reset()
				--UIPopupHelper.showOfflineDialog(Lang.get("sdk_platform_logout_sdk"), true)
			end

			-- G_UserData:getBase():checkRealName()
		end

		--
		--[[if sceneName == "main" then
		G_NativeAgent:showToolBar()
		else
		if not G_ConfigManager:isAlwaysShowToolBar() then
		G_NativeAgent:hideToolBar()
		else
		if sceneName == "login" then
		G_NativeAgent:hideToolBar()
		end
		end
		end]]
	end
end

--------------------------------------------------------------------------------------------------------------------
--从loginView中移过来的
--需要与赛老板讨论，是否搬过来
function GameAgent:reloadModule()
	if G_TopLevelNode:isUnderBackground() then
		self._bReloadModuleBackground = true
		return
	end
	G_GatewayListManager:clear()
	G_ServerListManager:clear()

	G_UserData:clear()
	G_GameAgent:clear()
	G_NativeAgent:clear()

	G_NetworkManager:clear()
	G_SignalManager:clear()

	G_SceneManager:clear()
	G_RecoverMgr:clear()
	G_TutorialManager:clear()
	G_BulletScreenManager:clear()
	G_ServiceManager:stop()
	G_RollNoticeService:clear()
	G_RealNameService:clear()
	G_SpineManager:clear()
	G_MineNoticeService:clear()

	G_GuildSnatchRedPacketServe:clear()
	G_TicketSnatchRedPacketServe:clear()

	G_WaitingMask:clear()
	G_TouchEffect:clear()
	
	-- 加速助手
	G_AssistantManager:clear()

	-- 注意，注意，注意
	-- 跟UI相关的，如果是TopLevelNode的子节点，必须在TopLevelNode clear方法前处理，否则容易引起更新后报错
	G_TopLevelNode:clear()
	G_AudioManager:clear()

	G_AsyncLoadManager:clear()

	G_Parameter:clear()
    G_TextParameter:clear()
    G_GameAssetManager:clear()

    G_AssetExtraUploadManager:clear()

	--
	cc.CSLoader:getInstance():removeAllCacheReaders()
	sp.SpineCache:getInstance():removeSpines()
	cc.SpriteFrameCache:getInstance():removeSpriteFrames()
	cc.Director:getInstance():getTextureCache():removeAllTextures()
	cc.Director:getInstance():purgeCachedData()
	--
	cc.enable_global()
	local function tableContain(t, key)
		for _, v in ipairs(t) do
			if v == key then
				return true
			end
		end
		return false
	end
	for k, _ in pairs(package.loaded) do
		if not tableContain(g_package_loaded, k) then
			package.loaded[k] = nil
			print("package.loaded = " .. k)
		end
	end
	for k, _ in pairs(_G) do
		if not tableContain(g_G, k) then
			_G[k] = nil
			print("_G = " .. k)
		end
	end
	collectgarbage("collect")
	require("main.lua")
end

function GameAgent:returnToLogin(autoLogin, doNotShowSdkLogin)
    crashPrint("[GameAgent] returnToLogin")
	if FunctionCheck and FunctionCheck.clearCache then
		pcall(FunctionCheck.clearCache)
	end
	if OFFLINE_MODE and G_OfflineDB then
		-- simpan & tutup sesi akun aktif sebelum kembali ke layar Login
		G_OfflineDB:clearCurrentSession()
	end
    autoLogin = autoLogin or false
    doNotShowSdkLogin = doNotShowSdkLogin or false
	
    --清除登陆信息
    --self._ticket = nil
    --self._isLogin = false
	self._bCanEnterMainview = false --是否已经登录过，走直接登录
	self._bCanEnterCreate = false --是否已经登录过，走直接创角
	self._isBlockAutoJump = false --屏蔽自动跳转

	G_NetworkManager:stopServerTimeService()
	G_NetworkManager:stopHeartBeatService()
	
	G_SignalManager:dispatch(SignalConst.EVENT_CLEAR_SCHEDULER)

    -- 清除弹幕
    G_BulletScreenManager:clear()
	
    --重置网络
    G_NetworkManager:reset()

    --清除走马灯公告
    G_RollNoticeService:clear()
    --清除防沉迷
    G_RealNameService:clear()
    -- 清除矿战
    G_MineNoticeService:clear()

    --清除userdata
    --G_UserData:reset()
	
    G_UserData:clear()
    --清除引导
    G_TutorialManager:clear()
    --清除武将声音回调
    G_HeroVoiceManager:stopPlayMainMenuVoice()

    G_AsyncLoadManager:clear()

	G_GuildSnatchRedPacketServe:clear()
	G_TicketSnatchRedPacketServe:clear()

    self:_returnLoginCheckResetAgreement()
    -- 返回登陆界面
    local scene = G_SceneManager:getRunningSceneName()
    if scene ~= "login" then
        G_SceneManager:showScene("login",autoLogin,doNotShowSdkLogin,true)
	else
		if self._needVersionUpdate then
            self._needVersionUpdate = false
            G_SignalManager:dispatch(SignalConst.EVENT_LOGIN_VERSION_UPDATE)
        end
    end

	local userDataLog = G_UserData._setUserDataLog
    cc.exports.G_UserData = require("app.data.UserData").new()
	G_UserData:initDataParam(userDataLog)
	
	--刷新角色列表
	G_RoleListManager:checkUpdateList()
	
	
end
--
function GameAgent:_returnLoginCheckResetAgreement()
    if LangUtils.isVietnam() or LangUtils.isChinese() then
        if self._isClickLogout == true then
            local AgreementSetting = require("app.data.AgreementSetting")
            AgreementSetting.saveAgreementVN(false, "check")
            AgreementSetting.saveAgreementCN(false, "check")
            self._isClickLogout = false
        end
    end
end

--
function GameAgent:wantExitGame()
end

--
function GameAgent:_exitGame()
end

--------------------------------------------------------------------------------------------------------------------
--获取上次登陆的server id
function GameAgent:getRecommendServer()
	local server = G_ServerListManager:getLastServer()

	if server == nil then
		server = G_ServerListManager:getFirstServer()
	end

	return server
end

-- 记录当前选择服务器
function GameAgent:setLoginServer(server)
	local id = "nil"
	if server then
		id = server:getServer()
	end
	crashPrint("[GameAgent] setLoginServer<" .. id .. ">")
	self._server = server
end

-- 更新当前选择的服务器状态
function GameAgent:updateLoginServerStatus(status)
	if self._server then
		self._server:setStatus(status)
	end
end

-- 获取当前登录服务器
function GameAgent:getLoginServer()
	if self._server == nil then
		self._server = self:getRecommendServer()
	end
	return self._server
end

-- 获取当前登录用户名称
function GameAgent:getLoginUserName()
	if self._isLogin then
		local name = G_NativeAgent:getLoginName()
		return name and name or Lang.get("sdk_platform_logined")
	end

	return nil
	--Lang.get("sdk_platform_notlogined")
end

--
function GameAgent:hasToken()
	return self._ticket ~= ""
end

--
function GameAgent:getTokenTicket()
	return self._ticket
end

--
function GameAgent:getTopUserId()
	return self._topUserID
end

--
function GameAgent:getSdkUserName()
	return self._sdkUserName
end

--
function GameAgent:pay(appid, price, productId, productName, productDesc, payConfig, sid, uid)
	-- BATCH_6 / Plan 17: tanpa SDK pembayaran -> popup konfirmasi offline (FREEPAY / Voucher Top-Up)
	if OFFLINE_MODE then
		if not payConfig and appid then
			payConfig = require("app.config.pay").get(appid)
		end
		self._curPayProductId = payConfig and payConfig.product_id or productId
		self._curPayPrice = payConfig and payConfig.my or price
		return require("app.offline.handlers.RechargeHandler").requestPay(payConfig)
	end
	appid = payConfig.id
	productId = payConfig.product_id
	productName = payConfig.name
	productDesc = payConfig.name
	local platform  = G_NativeAgent:getNativeType()
	if LangUtils.isInternational() or platform == "win32" or platform == "windows" then
		price = payConfig.my
	else
		price = payConfig.rmb * 100
	end
	self._curPayProductId = productId
	self._curPayPrice = price
	--if G_ConfigManager:isRealName() and not self._isRealName then --未实名认证
	--self:openRealName()
	--return 1
	--end

	--local rechargeLimit = G_ConfigManager:getRechargeLimit()
	--if rechargeLimit ~= 0 and G_UserData:getBase():getRecharge_today() >= rechargeLimit then
	-- local title = Lang.get("recharge_limit_title")
        -- local content = Lang.get("recharge_limit_content", {count = rechargeLimit})
        -- local popupSystemAlert = require("app.ui.PopupSystemAlert").new(title, content)
        -- popupSystemAlert:showGoButton(Lang.get("fight_kill_comfirm"))
        -- popupSystemAlert:setCheckBoxVisible(false)
        -- popupSystemAlert:openWithAction()
        ---- 弹出提示框
        --return 1
    --end
	
	--未成年人充值判断
	--local monthlyRecharge = G_UserData:getBase():getRecharge_month() + G_UserData:getBase():getOtherServerRechargeMonth()
	local function doPay(monthlyRecharge)
		local canPay, tip = RealNameHelper.canPay(self._age, price, monthlyRecharge)
		if not canPay then
			local title = Lang.get("recharge_limit_title")
			local okStr = Lang.get("avoid_tip_btn_ok")
			UIPopupHelper.popupOkDialog(title, tip, nil, okStr)
			return 1
		end
		
		if G_ConfigManager:isRecharge() == false then
	 	    G_Prompt:showTip(Lang.get("lang_can_not_recharge_tips"))
		    return 1
		end

		G_NativeAgent:pay(appid, price, productId, productName, productDesc, sid, uid)
	end
	
	local LangUtils = require("app.utils.LangUtils")
	if LangUtils.isInternational() then
		if G_ConfigManager:isRecharge() == false then
			G_Prompt:showTip(Lang.get("lang_can_not_recharge_tips"))
			return 1
		end

		G_NativeAgent:pay(appid, price, productId, productName, productDesc, sid, uid)
	else
		--self:getIdCardRechargeMonth(doPay)
		if G_ConfigManager:isRecharge() == false then
			G_Prompt:showTip(Lang.get("lang_can_not_recharge_tips"))
			return 1
		end

		G_NativeAgent:pay(appid, price, productId, productName, productDesc, sid, uid)
	end
  	
    return 0
end

--appstore补单
function GameAgent:retryPay()
    G_NativeAgent:retryPay()
end

--
function GameAgent:shareText(platform, scene, content)
	G_NativeAgent:shareText(platform, scene, content)
end

--
function GameAgent:shareWeb(platform, scene, url, title, content)
	G_NativeAgent:shareWeb(platform, scene, url, title, content)
end

--
function GameAgent:shareImage(platform, scene, imagePath)
	G_NativeAgent:shareImage(platform, scene, imagePath)
end

--
function GameAgent:reportCrash(msg, traceback)
	if release_print then
		release_print("[LUA CRASH] " .. tostring(msg) .. "\n" .. tostring(traceback))
	end
	G_NativeAgent:crashReportException(msg, traceback)
end

--
function GameAgent:_updateGameData()
	crashPrint("[GameAgent] _updateGameData")
	local opId = G_NativeAgent:getOpId()
	local opgameId = G_NativeAgent:getOpGameId()
	local serverId = self:getLoginServer():getServer()
	local serverName = self:getLoginServer():getName()
	local gameUserID = G_UserData:getBase():getId()
	local gameUserName = G_UserData:getBase():getName()
	local gameUserLevel = G_UserData:getBase():getLevel()
	local createTime = G_UserData:getBase():getCreate_time()

    local platform = G_NativeAgent:getNativeType()
    if platform == "ohos" then
        local gameData = {}
        table.insert(gameData, {gameUserID = tostring(gameUserID)})
        table.insert(gameData, {gameUserName = gameUserName})
        table.insert(gameData, {gameUserLevel = gameUserLevel})
        table.insert(gameData, {serverId = serverId})
        table.insert(gameData, {serverName = serverName})
        table.insert(gameData, {createTime = createTime})
        G_NativeAgent:setGameData2(gameData)
    else
        G_NativeAgent:setGameData("gameUserID", gameUserID)
        G_NativeAgent:setGameData("gameUserName", gameUserName)
        G_NativeAgent:setGameData("gameUserLevel", gameUserLevel)
        G_NativeAgent:setGameData("serverId", serverId)
        G_NativeAgent:setGameData("serverName", serverName)
        G_NativeAgent:setGameData("createTime", createTime)
    end
    

    self._loginUserId = gameUserID
    self._loginServer = serverId

    G_NativeAgent:crashSetAppVersion(G_NativeAgent:getAppVersion() .. "_" .. VERSION_RES)
    G_NativeAgent:crashSetUserId(opId .. "_" .. opgameId .. "_" .. self._loginUserId .. "_" .. self._loginServer)
end

function GameAgent:goEnterGame(autoEnterGame)
	if self._blockEnter then
		return
	end
	
	self._blockEnter = true
	local scheduler = require("cocos.framework.scheduler")
	scheduler.performWithDelayGlobal(function()
		self._blockEnter = false
	end, 1.0)
    
    G_NativeAgent:preEvent("180", "点击进入游戏区服" )
    G_NativeAgent:guideEvent("20", "AT_CLICK_ENTER_GAME")--点击进入游戏区服
    local server = self:getLoginServer()
    if server == nil then
        return
    end
    local AgreementSetting = require("app.data.AgreementSetting")
	if LangUtils.isVietnam() then
        local agreementSetting
        if LangUtils.isVietnam() then
            agreementSetting = AgreementSetting.getAgreementSettingVN()
        elseif LangUtils.isChinese() then
            agreementSetting = AgreementSetting.getAgreementSettingCN()
		end
		if self._isLogin and not agreementSetting then
			--G_Prompt:showTip(Lang.get("login_tips_agreement_not_agree"))
            local popupAlert =
            require("app.ui.popup.PopupAlert2").new(
                Lang.get("common_title_notice"),
                nil,
                nil,
                function()
                    G_SignalManager:dispatch(SignalConst.EVENT_DO_CHECK_PRIVACY)
                    self._wantAutoEnterGame = autoEnterGame and true or false
                    self:enterGame()
                end,
                nil,
                cc.TEXT_ALIGNMENT_CENTER,
                false
            )
            popupAlert:setLineVisible(false)
            popupAlert:showCancelBtn()
            popupAlert:setIsCloseWithOutCallBack(true)
            popupAlert:setBtnStr(Lang.get("common_btn_name_cancel"),Lang.get("common_btn_sure"))
            popupAlert:setParseText(Lang.get("lang_do_check_privacy")) --您未勾选隐私协议，是否为您勾选隐私协议并开始游戏？
            popupAlert:openWithAction()
            popupAlert:changeOkAndCancelPosition()
            popupAlert:setTextYOffset(-15)
            return
		end
    elseif LangUtils.isChinese() then
        local agreementSetting = AgreementSetting.getAgreementSettingCN()
        if not AgreementSetting.isExistAgreementSettingCN() then
            --第一次
            local Version = require("yoka.utils.Version")
            local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
            if appVersionNumber > 20029 then
                AgreementSetting.saveAgreementCN(false, "check")
                G_Prompt:showTip(Lang.get("login_tips_agreement_not_agree"))
                return
            else
                AgreementSetting.saveAgreementCN(true, "check")
            end
        else
            if self._isLogin and not agreementSetting then
                local callback = function()
                    G_SignalManager:dispatch(SignalConst.EVENT_DO_CHECK_PRIVACY)
                    self._wantAutoEnterGame = autoEnterGame and true or false
                    self:enterGame()
                end
                local PopupAgreementCN = require("app.scene.view.login.PopupAgreementCN")
                local pop = PopupAgreementCN.new(callback)
                pop:open()
                return
            end
            
        end
	end
	self._wantAutoEnterGame = autoEnterGame and true or false
    self:enterGame()
end


--------------------------------------------------------------
------------------------实名认证-------------------------------
--------------------------------------------------------------
function GameAgent:getAge()
	return self._age
end

--未成年人不在限制时间
function GameAgent:_popupAlertNotAdult(okBtnCallback)
	self._isBlockAutoJump = true
	local infoBtnCallback = function()
		--了解更多
		local PopupRealNameInfo = require("app.scene.view.login.PopupRealNameInfo")
		PopupRealNameInfo.new():open()
		--self:returnToLogin()
	end
	local startGameCallback = function()
		--开始游戏
		okBtnCallback()
		if self._autoJumpSceneFuncId then
			--自动跳转
			local WayFuncDataHelper     = require("app.utils.data.WayFuncDataHelper")
			WayFuncDataHelper.gotoModuleByFuncId(self._autoJumpSceneFuncId)
			self._autoJumpSceneFuncId = nil
		end
	end
	local tip = RealNameHelper.getNotAdultTip()
	local PopupAlert = require("app.ui.popup.PopupAlert")
	local alert = PopupAlert.new(Lang.get("avoid_tip"), tip, startGameCallback, infoBtnCallback)
	alert:openWithAction()
	alert:setBtnStr(Lang.get("login_start_game"), Lang.get("real_name_alert_btn_info"))
	alert:setAlignmentLeft()
	alert:setBtnIconVisible(false)
end

--未成年人不在限制时间 但是超时了
function GameAgent:_popupAlertTeenTimeOut()
	self._isBlockAutoJump = true
	local tip = RealNameHelper.getTeenTimeOut()
	local okBtnCallback = function()
		self:returnToLogin()
	end
	UIPopupHelper.popupNoticeDialog(tip, okBtnCallback)
end

--未成年人在限制时间
function GameAgent:_popupAlertNotAdultInNoTeenTime()
	self._isBlockAutoJump = true
	local tip = RealNameHelper.getTeenNotAllowTimeTip()
	local okBtnCallback = function()
		self:returnToLogin()
	end
	UIPopupHelper.popupNoticeDialog(tip, okBtnCallback)
end

function GameAgent:openRealName()
	self:openSdkIdView()
end

function GameAgent:openSdkIdView()
	local police = 0
	if G_ConfigManager:isPolice() then
		police = 1
	end
	G_NativeAgent:openIdCardView(police)
end


function GameAgent:isRealNameAdult()
	--if self:isYoka() then
		--return self._sdkRealName and self._isAdult
	--end
	return self._sdkRealName and self._isAdult
end

function GameAgent:isRealNameChecking()
	return self._age == 0
end

--检测sdk实名认证
function GameAgent:_checkSdkRealName()
	--if self:isRealNameAdult() then --已经认证过了
		--self:loginGame()
		--return
	--end

	--if self:isYoka() then
		self:_checkSdkRealNameOfYoka()
	--else
		--self:_checkSdkRealNameOfThirdParty()
	--end
end

--官方游卡检测是否认证过sdk实名
function GameAgent:_checkSdkRealNameOfYoka()
	local domain = REALNAME_URL
	local url = REALNAME_URL_TEMPLATE
	url = string.gsub(url, "#domain#", domain) --"http://121.4.149.7:12167/yokaget?"
	local urlContent = ""
	urlContent = urlContent .. "areaId=" .. 0
	urlContent = urlContent .. "&sndaId=" .. string.urlencode(self._sdkUserID)
	url = url .. urlContent

	local xhr = cc.XMLHttpRequest:new()
	xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
	xhr:open("GET", url)
	print("_checkSdkRealNameOfYoka url = " .. url)
	G_WaitingMask:showWaiting(true)
	local function onCallback()
		G_WaitingMask:showWaiting(false)
		if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
			local response = json.decode(xhr.response)
			if response then
				dump(response)
				local ret = tonumber(response.ret)
				if ret == 1 then
					local msg = response.msg
					local code = msg.return_code
					if code == 0 then
						local data = msg.data
						self._age = data.userAge
						self._idCard = data.idEncrypt
						self:_bindIdCardAccount()
						if data.status == 1 then --已经实名认证
							print("[GameAgent:_checkSdkRealNameOfYoka] 已经实名认证")
							self:loginGame()
						else
							print("[GameAgent:_checkSdkRealNameOfYoka] 未实名认证")
							self:openRealName()
						end
						self:_writeRealNameFile(data.status)
					else
						logError("GameAgent:_checkSdkRealNameOfThirdParty is wrong, code = " .. code)
					end
				else
					logError("GameAgent:_checkSdkRealNameOfYoka is wrong, ret = " .. ret)
				end
			end
		end
		xhr:unregisterScriptHandler()
	end

	xhr:registerScriptHandler(onCallback)
	xhr:send()
end

--绑定身份证和账号
function GameAgent:_bindIdCardAccount()
	if self._isAdult then
		return
	end
	if self._idCard == "" then
		return
	end
	
	local idCardUid = self._idCard
	local url = ROLELIST_URL .. "/realname?"
	local urlContent = ""
	urlContent = urlContent .. "uuid=" .. string.urlencode(self._topUserID) 
	urlContent = urlContent .. "&id_card=" .. idCardUid
	url = url .. urlContent

	local xhr = cc.XMLHttpRequest:new()
	xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
	xhr:open("GET", url)
	print("_checkIdCardPlayTime url = " .. url)
	G_WaitingMask:showWaiting(true)
	local function onCallback()
		G_WaitingMask:showWaiting(false)
		if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
			local response = json.decode(xhr.response)
			if response then
				local ret = response.ret
				if ret == "ok" then
					print("[GameAgent:_bindIdCardAccount] ok")
				else
					logError("GameAgent:_bindIdCardAccount is wrong, ret = " .. ret)
				end
			end
		end
		xhr:unregisterScriptHandler()
	end

	xhr:registerScriptHandler(onCallback)
	xhr:send()
end

--获取在线时间
function GameAgent:_getIdCardOnlineTimeAndRecharge(callback)
	if self._isAdult then
		if callback then
			callback(0)
		end
		return
	end
	
	local url = ROLELIST_URL .. "/getrealname?"
	local urlContent = ""
	urlContent = urlContent .. "uuid=" .. string.urlencode(self._topUserID)
	url = url .. urlContent

	local xhr = cc.XMLHttpRequest:new()
	xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
	xhr:open("GET", url)
	print("_getIdCardOnlineTimeAndRecharge url = " .. url)
	G_WaitingMask:showWaiting(true)
	local function onCallback()
		G_WaitingMask:showWaiting(false)
		if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
			local response = json.decode(xhr.response)
			if response then
				local ret = response.ret
				if ret == "ok" then
					print("[GameAgent:_getIdCardOnlineTimeAndRecharge] ok")
					self._idCardOnlineTime = response.online
					self._idCardRechargeMonth = response.recharge_amt
					if callback then
						callback(self._idCardRechargeMonth)
					end
				else
					logError("GameAgent:_getIdCardOnlineTimeAndRecharge is wrong, ret = " .. ret)
				end
			end
		end
		xhr:unregisterScriptHandler()
	end

	xhr:registerScriptHandler(onCallback)
	xhr:send()
end

--获取当前身份证下今日在线时长
function GameAgent:getIdCardOnlineTime()
	return self._idCardOnlineTime
end

--获取当前身份证下月度累计充值
function GameAgent:getIdCardRechargeMonth(callback)
	self:_getIdCardOnlineTimeAndRecharge(callback)
end


----官方游卡认证sdk实名
--function GameAgent:requestSdkRealNameOfYoka(realName, realId)
	--local url = "https://authservicemjz.sanguosha.com/yokaset?"
	--local urlContent = ""
	--urlContent = urlContent .. "areaId=" .. 0
	--urlContent = urlContent .. "&pgt=" .. string.urlencode(self._gpt)
	--urlContent = urlContent .. "&sndaId=" .. string.urlencode(self._sdkUserID)
	--urlContent = urlContent .. "&realName=" .. string.urlencode(realName)
	--urlContent = urlContent .. "&idCard=" .. string.urlencode(realId)
	--url = url .. urlContent

	--local xhr = cc.XMLHttpRequest:new()
	--xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
	--xhr:open("GET", url)
	--G_WaitingMask:showWaiting(true)
	--print("requestSdkRealNameOfYoka", url, "----------------------------")
	--local function onCallback()
		--G_WaitingMask:showWaiting(false)
		--if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
			--local response = json.decode(xhr.response)
			--if response then
				--local ret = tonumber(response.ret)
				--if ret == 1 then
					--local msg = response.msg
					--local code = msg.return_code
					--local message = msg.return_message
					--local data = msg.data
					--G_SignalManager:dispatch(SignalConst.EVENT_SDK_REAL_NAME_RET, code, message, data)
				--else
					--logError("GameAgent:requestSdkRealNameOfYoka is wrong, ret = " .. ret)
				--end
			--end
		--end
		--xhr:unregisterScriptHandler()
	--end

	--xhr:registerScriptHandler(onCallback)
	--xhr:send()
--end

function GameAgent:isBlockAutoJump()
	return self._isBlockAutoJump
end

function GameAgent:setAutoJumpSceneFuncId(autoJumpSceneFuncId)
	self._autoJumpSceneFuncId = autoJumpSceneFuncId
end

function GameAgent:isGuestLogin()
	return self._sdkUserType == "yk"
end

--{email,google}
function GameAgent:getBindResult()
	print("GameAgent:getBindResult() self._bindResult = " .. self._bindResult)
	return self._bindResult
end

function GameAgent:isExistLoginType()
    local Version = require("yoka.utils.Version")
    local platform = G_NativeAgent:getNativeType()
    local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
    if (self:isNewSDK() and appVersionNumber > 30027 and LangUtils.isEastAsian()) or 
        (self:isNewSDK() and appVersionNumber >= 30182 and LangUtils.getLanguageVersion() == LangUtils.LANGVERSION_INTERNATIONAL) then
        if self._bindResult == nil then
            print("GameAgent:isExistLoginType() self._bindResult = nil ")
            return false
        end
        return self._bindResult[SDK_LOGIN_TYPE_GOOGLE] == "1" or
            self._bindResult[SDK_LOGIN_TYPE_FACEBOOK] == "1" or
            self._bindResult[SDK_LOGIN_TYPE_TWITTER] == "1" or
            self._bindResult[SDK_LOGIN_TYPE_LINE] == "1" or
            self._bindResult[SDK_LOGIN_TYPE_APPLE] == "1" or
            self._bindResult[SDK_LOGIN_TYPE_GAMECENTER] == "1" or
            self._bindResult[SDK_LOGIN_TYPE_PASSWORD] == "1"
    else
	if self._bindResult == nil then
		print("GameAgent:getBindResult() self._bindResult = nil ")
		return false
	end
	if type(self._bindResult) == "table" then
		print("GameAgent:getBindResult() self._bindResult = ")
		dump(self._bindResult)
		self._bindResult = json.encode(self._bindResult)
	end
	
	return string.find(self._bindResult, SDK_LOGIN_TYPE_GOOGLE) ~= nil or 
		string.find(self._bindResult, SDK_LOGIN_TYPE_FACEBOOK) ~= nil or
		string.find(self._bindResult, SDK_LOGIN_TYPE_TWITTER) ~= nil or
		string.find(self._bindResult, SDK_LOGIN_TYPE_LINE) ~= nil or
		string.find(self._bindResult, SDK_LOGIN_TYPE_EMAIL) ~= nil or
		string.find(self._bindResult, SDK_LOGIN_TYPE_APPLE) ~= nil or
		string.find(self._bindResult, SDK_LOGIN_TYPE_GAMECENTER) ~= nil
    end
end

function GameAgent:getShopDetail()
	return self._shopDetail
end

function GameAgent:resetSDK()
	self._ticket = nil
	self._topUserID = nil
	self._sdkUserName = nil
	self._isLogin = false

	self._gpt = nil
	self._isRealName = false
	self._isAdult = false
	self._sdkRealName = nil
	self._bCanEnterMainview = false --是否已经登录过，走直接登录
	self._bCanEnterCreate = false --是否已经登录过，走直接创角
end

function GameAgent:isReloadModuleBackground()
	return self._bReloadModuleBackground == true
end

function GameAgent:delayReload()
	self._bReloadModuleBackground = false
	local scheduler = require("cocos.framework.scheduler")
	scheduler.performWithDelayGlobal(function()
			self:reloadModule()
		end, 0.2)
end

function GameAgent:isLogin()
	return self._isLogin
end

function GameAgent:_isLogout()
	if self._logoutInfo then
		return self._logoutInfo["id"] == 9 and
		self._logoutInfo["i" .. self._const .. "fo"] == "fo" .. self._typePay
	else
		return false
	end
end

--接受服务器校验信息
function GameAgent:_getVerifyNotice()
	if ccexp.WebView then
		local checkUrl = G_ConfigManager:getHumanCheckUrl()
		if not checkUrl or checkUrl == "" then
			return
		end
		local urlTemplate = "#domain#?sid=#sid#&uuid=#uuid#"
		local uuid = string.urlencode(G_GameAgent:getTopUserId())
		local sid = string.urlencode(G_GameAgent:getLoginServer():getServer())
		local url = string.gsub(urlTemplate, "#domain#", checkUrl)
		url = string.gsub(url, "#uuid#", uuid)
		url = string.gsub(url, "#sid#", sid)
		local popupHumanCheck = require("app.scene.view.humanCheck.PopupHumanCheck").new(url)
		popupHumanCheck:openToOfflineLevel()
	end
end

function GameAgent:setIsLogout(isLogout)
    self._isClickLogout = isLogout
end
function GameAgent:setEnterMainState(state)
	self._enterMainState = state
end

function GameAgent:popupCNRule(type)
    local Application = cc.Application:getInstance()
    local targetPlatform = Application:getTargetPlatform()
    if targetPlatform == cc.PLATFORM_OS_ANDROID then
        local Version = require("yoka.utils.Version")
        local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
        if appVersionNumber > 10338 and LangUtils.isChinese() then
            G_NativeAgent:showAgreement()
        else
            G_SceneManager:showDialog("app.scene.view.login.PopupSecretView", nil, nil, nil, type)
        end
    else
        G_SceneManager:showDialog("app.scene.view.login.PopupSecretView", nil, nil, nil, type)
    end
end

function GameAgent:_harmonyUnbindProc(ret)
    if ret == NativeConst.STATUS_SUCCESS then
        G_NativeAgent:logout()
    end
end

function GameAgent:_getAccountInfoProc(ret, param)
    local info = json.decode(param)
    local bindResult = info["data"]["social_bind_type"]
    self._bindResult = bindResult
end
return GameAgent
