local BaseData = require("app.data.BaseData")
local ConfigManager = class("ConfigManager", BaseData)
local PrioritySignal = require("yoka.event.PrioritySignal")
local PatchCode = require("yoka.utils.PatchCode")

local schema = {}

-- 公告
schema["popupUrl"]					= {"string", ""}             -- 已接入

local language = require("app.config.language_length")
for i = 1, language.length() do
    schema["popupUrl_" .. language.indexOf(i).language] = {"string", ""}
end

-- 默认服务器
schema["defaultServer"]				= {"number", 0}              -- 已接入
-- 基础包整包
schema["appVersion"]				= {"string", "0.0.0"}        -- 已接入
schema["appVersionDesc"]			= {"string", ""}
schema["appVersionUrl"]				= {"string", ""}
schema["appVersionType"]			= {"string", ""}

-- 资源包整包
schema["extraAppVersion"]           = {"string","0.0.0"}
schema["extraUrl"]           		= {"string", ""}

-- 基础包更新
schema["resVersion"]				= {"string", "0.0.0"}        -- 已接入
schema["resVersionUrl"]				= {"string", ""}

-- 资源包更新
schema["extraVersion"]				= {"string", "0.0.0"}        -- 已接入
schema["extraVersionUrl"]			= {"string", ""}

-- 是否自动下载，GM配置开关(false表示手动选择下载，true，表示自动下载)
schema["autoExtra"]                 = {"boolean",false} 

schema["cacheVersionUrl"]           = {"string", ""}            -- 已废弃

-- 是否关闭敏感词汇屏蔽，如果关闭，可以输入，显示xxx；如果打开，不能输入
schema["blackUnit"]                 = {"boolean",false}         -- 已接入

-- 可运行code
schema["runCode"] 					= {"number", 0}              -- 未接入
schema["runCodeDesc"]				= {"string", ""}
-- 错误战报上报
schema["reportFight"]				= {"boolean", false}         -- 未接入
-- lua错误提示
schema["error"]						= {"boolean", false}         -- 已接入
schema["errorTip"]					= {"string", ""}
-- 未开服
schema["serverNotAllowedTip"]		= {"string", ""}             -- 已接入
-- 未知错误提示
schema["serverUnknownErrorTip"]		= {"string", ""}             -- 已接入
-- 礼品码
schema["giftcode"]                  = {"boolean", true}         -- 已接入
-- 永远显示sdk悬浮icon
schema["alwaysShowToolBar"]         = {"boolean", false}         -- 已接入
-- 是否校验资源
schema["verifyPatch"]               = {"boolean", true}         -- 已接入
-- dnspod
schema["dnspod"]                    = {"boolean", false}         -- 未接入
-- 充值
schema["recharge"]					= {"boolean", true}         -- 未接入
schema["rechargeTip"]				= {"boolean", false}
-- 沙盒环境
schema["sandbox"]					= {"boolean", false}         -- 未接入
-- appstore审核
schema["appstore"]					= {"boolean", false}         -- 未接入
-- 是否显示微信绑定
schema["showBindWeChat"]            = {"boolean", false}         -- 未接入   
-- 分享开关
schema["share"]                     = {"boolean", false}
-- 评论开关
schema["review"]                    = {"boolean", false}
-- 服务器列表
schema["remoteServer"]              = {"boolean", true}          -- 已接入
schema["serverCacheTime"]           = {"number", 60}
schema["listServer"]                = {"string", ""}
schema["addServer"]                 = {"string", ""}
-- 网关列表
schema["remoteGateway"]             = {"boolean", true}          -- 已接入
schema["gatewayCacheTime"]          = {"number", 900}
schema["listGateway"]               = {"string", ""}
schema["addGateway"]                = {"string", ""}
-- 屏蔽字
schema["blackList"]                 = {"string", ""}             -- 已接入
-- 黑科技
schema["patchCode"]                 = {"string", ""}             -- 已接入
-- 渠道黑科技
schema["patchCode_channel"] 		= {"string", ""} 			-- 已接入

--
schema["notification"]              = {"boolean", true}          --

-- 拉取角色列表开关
schema["getRoleList"]               = {"boolean", true}         -- 未接入   

-- 语音自动播放开关
schema["voiceAutoPay"]              = {"boolean", true}         -- 未接入   

--政策相关
--充值限制
schema["rechargeLimit"]             = {"number", 0}
--实名认证
schema["realName"]                  = {"boolean", false} 
--防沉迷
schema["avoidHooked"]               = {"boolean", false}
--沉迷时间
schema["avoidOnlineTime"]           = {"number", 10800}
schema["police"]                    = {"boolean", false}   --是否接入公安系统的实名库
schema["yokaLoginEnable"]           = {"boolean", false}   --是否打开游卡登录

--开启超级VIP
schema["svipOpen"]             = {"boolean", false}          -- 已接入
--专属Vip客服QQ号
schema["svipQQ"]               = {"string", ""}            -- 已接入
--专属Vip客服图片 
schema["svipImage"]            =  {"string", ""}        -- 已接入
--高级VIP认证
schema["svipRegisteOpen"]            =  {"boolean", false}        -- 已接入

--大额充值项
schema["largeCashReCharge"]            =  {"boolean", false}        -- 已接入

--只能用手机登录
schema["onlyPhoneLogin"]            =  {"boolean", false}        -- 已接入

--手杀联动
schema["downloadThreeKindoms"]      =  {"boolean", false}        -- 已接入
schema["downloadThreeKindomsUrl"]	= {"string", ""}

--是否是大蓝（用于判断去除水印之类的大蓝特殊操作）
schema["dalanVersion"] = {"boolean", false}

schema["serverListReIndex"] = {"boolean", false}

-- 是否允许改名
schema["canChangeUserName"] = {"boolean",true}          -- 已接入

-- 是否允许军团改名
schema["canChangeGuildName"] = {"boolean",true}         -- 已接入

-- 是否允许聊天
schema["canChat"] = {"boolean", true} 					-- 已接入

--多语言
schema["langs"]				= {"string", ""} --支持多语言
schema["lang"]				= {"string", ""} --当前语言

--多语言语音
schema["voiceLangs"]				= {"string", ""} --支持多语言语音
schema["voiceLang"]				= {"string", ""} --当前语言语音

-- 是否显示时区和今天时间
schema["displayTime"] = {"boolean",false}       -- 是否显示时区

--是否开启诱导评分
schema["scoring"]				= {"boolean", true}

--是否开启测试返还累计阶段
schema["rebate_open_1"]				= {"boolean", true}

--是否开启测试返还领取阶段
schema["rebate_open_2"]				= {"boolean", true}

-- 禁止台湾地区登入
schema["forbid_tw"] = {"boolean",false} 			-- 默认都允许，只有GM设置禁止，才不允许
-- 公告状态
schema["alert_state"] = {"string",""} 	

--是否显示修复按钮
schema["showFix"]				= {"boolean", false}		

--创角验证码地址		
schema["humanCheckUrl"]			= {"string", ""}		

-- 是否使用游卡协议，默认true，如果false，使用游一卡的
schema["use_yoka_agreement"] = {"boolean", true} 	-- 已接入	

-- 是否显示客服按钮
schema["show_customer_service"] = {"boolean", false} 	-- 已接入
-- 提审状态隐藏付费入口
schema["hidePay"] = {"boolean",false}

ConfigManager.schema = schema

function ConfigManager:ctor(properties)
	ConfigManager.super.ctor(self, properties)
	--
	self.signal = PrioritySignal.new("string")
    self._tryCount = 0
    self._maxTryCount = 0
    self._wait = true

    self._configUrl     = ""

    self._passId        = nil
    --self._noticeStateUrl    = "http://xyannouncement.sanguosha.com/api/v1/notice/isAlert?pass_id="
	
	self._getGMDone = false 		-- 是否获取过GM配置
end

--
function ConfigManager:clear()
    
end

--
function ConfigManager:reset()
    
end

function ConfigManager:getConfigUrl()
    return self._configUrl
end

function ConfigManager:getCurPopupUrl(showTime)
    local url = ""
    if Lang.lang == Lang.CN or Lang.lang == Lang.ZH then
        url = self:getPopupUrl_zh()
    elseif self["getPopupUrl_" .. Lang.lang] then
        url = self["getPopupUrl_" .. Lang.lang](self)
    end
    if url == nil or url == "" then
        url = self:getPopupUrl()
    end
	
	if showTime then
		return url..os.time()
	end
    return url
end

function ConfigManager:getNoticeStateUrl()
	local alertState = self:getAlert_state()
	self._noticeStateUrl = alertState
	local popupUrl = self:getCurPopupUrl()
	if popupUrl ~= "" then
		local content   = string.split(popupUrl,"?")
		if #content > 1 then
			self._noticeStateUrl = self._noticeStateUrl..content[#content]
		end
	end
    
    return self._noticeStateUrl
end

-- [OFFLINE] Konfigurasi GM lokal pengganti respons HTTP sea-opresty
function ConfigManager:_getOfflineConfig()
    return {
        langs = "en|tw|th|ids",
        lang = "ids",
        voiceLangs = "en|zh|jp",
        voiceLang = "en",
        recharge = true,
        giftcode = true,
        verifyPatch = false,        -- patch Lua offline tidak punya updateMd5 resmi
        remoteServer = false,       -- daftar server dari OfflineDB (Batch 2)
        remoteGateway = false,
        getRoleList = false,
        autoExtra = false,
        appVersion = "0.0.0",       -- tidak pernah minta update APK
        resVersion = "0.0.0",       -- tidak pernah minta hotpatch base
        resVersionUrl = "",
        extraVersion = "0.0.0",     -- tidak pernah minta hotpatch extra
        extraVersionUrl = "",
        extraUrl = "",              -- tidak pernah unduh extra.assets dari CDN
        canChangeUserName = true,
        canChangeGuildName = true,
        canChat = true,
        realName = false,
        avoidHooked = false,
        scoring = false,
        share = false,
        review = false,
        hidePay = false,
        showFix = false,
        notification = true,
        defaultServer = 1,
        patchCode = "",
        patchCode_channel = "",
    }
end

function ConfigManager:_sendFreshOffline(callback)
    self._configUrl = ""
    self:setProperties(self:_getOfflineConfig())
    self:_setLang()
    self._getGMDone = true
    print("[ ConfigManager OFFLINE config loaded ]")
    -- dipanggil di frame berikutnya agar urutan event sama seperti respons HTTP asli
    local scheduler = require("cocos.framework.scheduler")
    scheduler.performWithDelayGlobal(function()
        callback("success")
    end, 0.01)
end

--
function ConfigManager:_sendFresh(callback)
    if OFFLINE_MODE then
        self:_sendFreshOffline(callback)
        return
    end
	--
	local domain = CONFIG_URL
    local url = CONFIG_URL_TEMPLATE
    url = string.gsub(url, "#domain#", domain)
    

    if G_GameAgent:isGrayTest() then
        url = string.gsub(url, "#o#", tostring(G_GameAgent:getGrayOpId()))            --灰度测试id
        url = string.gsub(url, "#g#", tostring(G_GameAgent:getGrayOpGameId()))        --灰度测试id
    else
        url = string.gsub(url, "#o#", tostring(G_NativeAgent:getOpId()))            --运营商id
        url = string.gsub(url, "#g#", tostring(G_NativeAgent:getOpGameId()))        --运营平台id
    end
    url = string.gsub(url, "#g#", tostring(G_NativeAgent:getOpGameId()))        --运营平台id
    url = string.gsub(url, "#v#", G_NativeAgent:getAppVersion())                --App版本
    url = string.gsub(url, "#d#", G_NativeAgent:getDeviceId())                  --设备唯一id
    url = string.gsub(url, "#r#", tostring(VERSION_RES))                        --资源版本
    url = string.gsub(url, "#p#", G_NativeAgent:getNativeType())                --设备类型
    url = string.gsub(url, "#t#", tostring(os.time()))                          --当前时间
    --
    --url = string.gsub(url, "#t#", tostring(os.time()))                          --灰度测试

    print("get setting url = " .. url)
	release_print("get setting url = " .. url)

    self._configUrl     = url
    --
	local xhr = cc.XMLHttpRequest:new()
    xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
    --xhr:setRequestHeader("Host", domain)
    xhr:open("GET", url)

    local function onReadyStateChange()
        local result = "fail"
        if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
            if xhr.response ~= nil and xhr.response ~= "" then
                local ret = json.decode(xhr.response)
                if ret ~= nil and ret.status ~= nil and ret.status == 0 then
                    local data
                    if ret.version ~= nil and ret.version == 1 then
                        data = base64.decode(string.sub(ret.data, 15))
                    else
                        data = ret.data
                    end
                    data = json.decode(data)
    
                    if data ~= nil and data ~= "" then
                        -- dump(data, "ConfigManager:_sendFresh==>", 100)
                        self:setProperties(data)
                        self:_setLang()
                        --self:setError(true)
                        --
						
						-- 通用黑科技
                        local patch = self:getPatchCode()
                        if patch ~= nil and patch ~= "" then
                            --"CLIENT_PATCH_CODE_SIG"
                            local patch_md5 = md5.sum(patch)
							
                            print("compare md5 " .. patch_md5 .. "->" .. tostring(data['patchCodeSig']))
							print(patch)
							print("*************patch**************")
                            if patch_md5 == data['patchCodeSig'] then
                                PatchCode.loadPatchCode(patch) 
                            else
                                error("Error(666)")
                            end
                        end
						
						-- 渠道黑科技
						local patchChannel = self:getPatchCode_channel()
						if patchChannel ~= nil and patchChannel ~= "" then
							local channelMd5 = md5.sum(patchChannel)
							
							print("Patch code channel md5 " .. channelMd5 .. "->" .. tostring(data['patchCodeChannelSig']))
							print(patchChannel)
							print("*************patchChannel**************")
							if channelMd5 == data['patchCodeChannelSig'] then
								PatchCode.loadPatchCode(patchChannel)
							else
								error("Error(channel 666)")
							end
						end

                        result = "success"
                    end
					
					self._getGMDone = true
                end
            end
        end

        print("[ ConfigManager:onReadyStateChagne callback result "..tostring(result).." ]")
        callback(result)
        -- self.signal:dispatch(result, tostring(G_NativeAgent:getOpId()), tostring(G_NativeAgent:getOpGameId()))
    end

    xhr:registerScriptHandler(onReadyStateChange)
    xhr:send()
end

--
function ConfigManager:fresh(wait, trycount)
    self._wait      = wait
    self._maxTryCount = trycount or 0
    self._tryCount = 0
    self:_freshConfig()
end

-- 
function ConfigManager:_freshConfig()

	local function waitOutTimeCallback()
		-- 走到这里，说明http请求，一直没回调，菊花都超时了
		print("ConfigManager:_freshConfig maxTryCount "..tostring(self._maxTryCount)..", tryCount "..tostring(self._tryCount))
		if self._maxTryCount > 0 and self._tryCount < self._maxTryCount then
			self:_freshConfig()
		else
			local opId  = G_NativeAgent:getOpId()
			local opGameId = G_NativeAgent:getOpGameId()
			self.signal:dispatch("fail",tostring(opId),tostring(opGameId))
		end
	end

    if self._wait then
        G_WaitingMask:showWaiting(true,nil,waitOutTimeCallback)
    end
    --
    local callback = function(result)
        if self._wait then
            G_WaitingMask:showWaiting(false)
        end

        local opId  = G_NativeAgent:getOpId()
        local opGameId = G_NativeAgent:getOpGameId()
        if result == "success" then
            self.signal:dispatch(result, tostring(opId), tostring(opGameId))
        else
            if self._maxTryCount > 0 then
                if self._tryCount >= self._maxTryCount then
                    self.signal:dispatch("fail", tostring(opId), tostring(opGameId))
                else
                    self:_freshConfig()
                end
            else
                self.signal:dispatch("fail",tostring(opId),tostring(opGameId))
            end
        end
    end

    self._tryCount = self._tryCount + 1
    self:_sendFresh(callback)
end

--首次登录游戏，使用GM配置多语言
function ConfigManager:_setLang()
    local value = G_StorageManager:load("first_lang_set")
    if value then
        return
    else
		local LangUtils = require("app.utils.LangUtils")
		if LangUtils.isChinese() then
			Lang.lang = Lang.CN
			Lang.voiceLang = Lang.langToAudioMap[Lang.CN]
			return
		end
		
		if LangUtils.isVietnam() then
			device.language = "vn"
		else
			-- 首次设置，非越南版本，如果系统语言是简中、繁重，则默认修改成繁中
			if device.language == "zh" or device.language == "tw" then
				release_print("First enter, system lang is zh or tw, set Lang.lang == Lang.TW")
				Lang.lang = Lang.TW
				Lang.voiceLang = Lang.langToAudioMap[Lang.TW]
				Lang._writeStorage()
				G_NativeAgent:setSdkLanguage(Lang.lang)
				G_TextParameter:clear()
				G_TopLevelNode:reCreateWaterMark()
				cc.CSLoader:loadLanguageFile(Lang.getEditorLanguageFile())
				G_StorageManager:save("first_lang_set", true)
				
				return
			end
		end
		
		print("ConfigManager:_setLang GM lang is<"..self:getLang()..">, langs is <"..self:getLangs()..">")
		release_print("ConfigManager:_setLang GM lang is<"..self:getLang()..">, langs is <"..self:getLangs()..">")
		print("device.language is "..device.language)
		release_print("device.language is "..device.language)
        local error = true
        local lang  = self:getLang()
        local isSys = false--是否有系统语言
        local langs = string.split(self:getLangs(), "|")
        for _, v in ipairs(langs) do
            if lang == v then
                error = false
            end
            if device.language == v then
                --系统语言在配置中，则使用
                isSys = true
                break
            end
        end
		
		print("error is "..tostring(error)..", isSys is "..tostring(isSys))
		release_print("error is "..tostring(error)..", isSys is "..tostring(isSys))
        Lang.lang = Lang.CN
        if isSys then
			print("382, system lang")
			release_print("382, system lang")
            Lang.lang = device.language
        elseif not error then
			print("385, error lang")
			release_print("385, error lang")
            Lang.lang = lang
        elseif #langs > 0 then
			print("default lang")
			release_print("default lang")
            Lang.lang = langs[1]
        end
		
		local voiceLang = nil
		local LangUtils = require("app.utils.LangUtils")
		if LangUtils.getLanguageVersion(true) == LangUtils.LANGVERSION_CHINESE then
			print("ConfigManager:_setLang chinese version.")
			release_print("ConfigManager:_setLang chinese version.")
			voiceLang = Lang.langToAudioMap[Lang.CN]
		else
			print("ConfigManager:_setLang internal version.")
			release_print("ConfigManager:_setLang internal version.")
			voiceLang = Lang.langToAudioMap[Lang.lang] or Lang.langToAudioMap[Lang.EN]
		end
		
		Lang.voiceLang = voiceLang
		
		
		print("Lang.lang is "..Lang.lang.." Lang.voiceLang is "..Lang.voiceLang)
		release_print("Lang.lang is "..Lang.lang.." Lang.voiceLang is "..Lang.voiceLang)
        Lang._writeStorage()
		G_NativeAgent:setSdkLanguage(Lang.lang)
        G_TextParameter:clear()
        G_TopLevelNode:reCreateWaterMark()
        cc.CSLoader:loadLanguageFile(Lang.getEditorLanguageFile())
        G_StorageManager:save("first_lang_set", true)
    end
end

-- 检查GM操作，如果回到前台时，发现没有发送过获取GM配置，重新发送；如果发送过，但是没有收到过GM配置的回调，重新发送
function ConfigManager:checkConfigOperation()
	if not self._getGMDone and G_GameAgent:getTopUserId() == nil then
		G_NativeAgent:init()
		return
	end
	if not self._getGMDone and G_GameAgent:getTopUserId() then
		self:fresh(true)
	end
end


return ConfigManager