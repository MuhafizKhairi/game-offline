local App = class("App")

function App:ctor()
    --
    math.randomseed(os.time())

    if CONFIG_READ_FIX_FILES then
		
        local DynamicRequire    = require("app.utils.DynamicRequire")
		
        DynamicRequire.reloadConfigFiles()
        DynamicRequire.reloadDevelopFiles()
    end
    
    --
    require("app.init")
    require("app.ui.component.init")

    -- 多语言
    require("app.i18n.init")
	
	G_UserData:initDataParam()

	
    -- require developer
    local status, ret = pcall(function ()
        require("app.develop.init")
    end)
    if not status then print(ret) end

    -- import proto
    pbc.readFile("proto/cs.proto", "cs.proto")

    -- [OFFLINE] pastikan database & router offline siap (normalnya dibuat di app.init)
    if OFFLINE_MODE then
        if not G_OfflineDB then
            cc.exports.G_OfflineDB = require("app.offline.OfflineDB").new()
        end
        if not G_OfflineRouter then
            cc.exports.G_OfflineRouter = require("app.offline.OfflineRouter").new()
        end
        print("[ App OFFLINE_MODE aktif, MAIN_FRAME_MAX = " .. tostring(MAIN_FRAME_MAX) .. " ]")
    end
end
    
----
function App:run()
    cc.Director:getInstance():setDisplayStats(false)
    if CONFIG_DEBUG_MODE then
        cc.Director:getInstance():setDisplayStats(CONFIG_DEBUG_MODE)
    end
    
    cc.CSLoader:loadLanguageFile(Lang.getEditorLanguageFile())
    cc.Director:getInstance():setAnimationInterval(1/G_UserData:getUserSetting():getMainFrameMax())
    cc.Device:setKeepScreenOn(true)
    
    
    cc.Device:setKeyBoardDefaultEnglish()
    --注册视频播放
    --cc.SpriteVideoPlayer:avRegisterAll()

    -- 注册音频
    self:_registerCriwareAtom()

    local fileUtils = cc.FileUtils:getInstance()

    local switchOpen    = G_StorageManager:load("fight_test_always_switch")

    if switchOpen and tonumber(switchOpen) == 1 then
        CONFIG_PLAY_REPORT_ALWAYS   = true
    end

    if CONFIG_PLAY_REPORT_ALWAYS then
        G_SceneManager:showScene("fightTestAlways")
    else
        --if fileUtils:isFileExist("logo.usm") == false then 
            --G_SceneManager:showScene("logo")
        --else 
            --G_SceneManager:showScene("login")
        --end
		--G_GatewayListManager:requestAreaInfo()
		
		local firstLogin = G_StorageManager:load("login_video_kongque")
		if not firstLogin then
			G_StorageManager:save("login_video_kongque",{firstLogin = true})
			
			local videoSrcs = {"movie/gacha_nezha_pv.usm"}
			local videoValid = tue
			for i, videoSrc in ipairs(videoSrcs) do
				if not cc.FileUtils:getInstance():isFileExist(videoSrc) then
					videoValid = false
				end
			end
			if videoValid then
				G_SceneManager:showScene("loginVideo",videoSrcs)
			else
				G_SceneManager:showScene("login")
			end
		else
			G_SceneManager:showScene("login")
		end
    end

    print("[ App version "..tostring(VERSION_RES).." ]")
end

function App:_registerCriwareAtom()
    print("[ App:run register criware atom ]")
    local platform  = G_NativeAgent:getNativeType()
    local writePath = cc.FileUtils:getInstance():getWritablePath()

    local acfFile   = "audio/ConvertWave.acf"

    cc.CCriAtomSimplePlay:getInstance():registerAcfFile(acfFile)
end

return App
