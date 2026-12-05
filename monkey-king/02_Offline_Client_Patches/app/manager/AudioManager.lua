local AudioManager = class("AudioManager")
local SystemSound = require("app.config.system_sound")
local AudioConst = require("app.const.AudioConst")
local AudioHelper = require("app.utils.AudioHelper")
local FightSkillTool    = require("app.scene.view.test.fightSkill.FightSkillTool")
local PrioritySignal = require("yoka.event.PrioritySignal")
local ResourceExManager = require("app.manager.ResouceExManager")
local scheduler = require("cocos.framework.scheduler")
local Version = require("yoka.utils.Version")
--
function AudioManager:ctor()
	self._musicEnabled = true
	self._soundEnabled = true

    self._lastMusicId     = nil

	self._musicPath = ""
	self._musicVolume = 1
	self._soundVolume = 1
	self._soundList = {}--音效列表
	
	self._musicVolumeFactor = 1			-- 音乐最大分贝系数
	self._soundVolumeFactor = 1			-- 音效最大分贝系数
	
	self:_setVolumeFactor()
end

function AudioManager:_setVolumeFactor()
	local maxMusicFactor = G_Parameter:get("music_volumn_max")
	self._musicVolumeFactor = maxMusicFactor * 0.01
	
	local maxSoundVolumnFactor = G_Parameter:get("voice_volumn_max")
	self._soundVolumeFactor = maxSoundVolumnFactor * 0.01
end

function AudioManager:getLastMusicId()
    return self._lastMusicId
end

--
function AudioManager:isSoundEnabled()
    return self._soundEnabled
end

-- 剩余是否有效，非中文语音下，4级前，不合法
function AudioManager:isSoundValid()
	if OFFLINE_MODE then
		return true
	end
	if Lang.voiceLang == Lang.CN then
		return true
	end
	
	local level = G_UserData:getBase():getLevel()
	if level < 4 then
		return false
	end
	
	return true
end

function AudioManager:setSoundEnabled(enable)
	if enable ~= self._soundEnabled then
		self._soundEnabled = enable
	end
end

function AudioManager:isMusicEnabled()
    return self._musicEnabled
end

function AudioManager:setMusicEnabled(enable)
	if enable ~= self._musicEnabled then
		self._musicEnabled = enable

		if not self._musicEnabled then
			self:stopMusic(true)
		else
			if self._musicPath ~= "" then
                local path  = self._musicPath
                self._musicPath     = nil
				self:playMusic(path)
			else
				self:playMusicWithId(AudioConst.MUSIC_CITY)
			end
		end
	end
end

function AudioManager:playMusicWithId(id,forcePlay)
	if not G_UserData:getBase():isNewGuide() then
		if not forcePlay and CONFIG_TUTORIAL_ENABLE then
			local TutorialBehaviorHelper = require("app.scene.view.tutorial.TutorialBehaviorHelper")
			-- 不强制播放某个音乐时处理
			local name = "qiming2"
			if G_UserData:getBase():isNewGuide2() then
				name = "qiming"
			end
			local guideId   = TutorialBehaviorHelper.getTutoriaIdByName(name)
			if G_UserData:getBase():getGuide_id() <= guideId then
				-- 如果新手，没进入过主线第一章（第一次进就可以），只播放创角的背景音乐
				id = AudioConst.MUSIC_CREATE_ROLE
			end
		end
	end
    
	local audioInfo = SystemSound.get(id)
	if audioInfo then
		local convertStr = self:getConvertPath(audioInfo.file_name)
        self:playMusic(convertStr)
        
        self._lastMusicId       = id
    else
        self._lastMusicId       = nil
	end
end

function AudioManager:playMusic(path)
	if self._musicEnabled then
		--音乐id有效，并且路径一致，则代表播放同一个背景音乐，则返回
		if self._musicPath == path then
			return
        end
		
		self:stopMusic(true)
		local convertStr = self:getConvertPath(path)

        if cc.FileUtils:getInstance():isFileExist(convertStr) then
            AudioHelper.playMusic(convertStr)
		    self._musicPath = convertStr
        end
	end
end

function AudioManager:stopMusic()
    AudioHelper.stopMusic()
end

function AudioManager:clearMusicPath()
	self._musicPath = ""
end

function AudioManager:getMusicVolume()
    return self._musicVolume
end

function AudioManager:setMusicVolume(volume)
	print("AudioManager:setMusicVolume volume is "..tostring(volume)..", factor "..tostring(self._musicVolumeFactor))
	self._musicVolume = volume
    AudioHelper.setMusicVolume(volume * self._musicVolumeFactor)
end

function AudioManager:getSoundVolume()
    return self._soundVolume
end

function AudioManager:setSoundVolume(volume)
	print("AudioManager:setSoundVolume volume is "..tostring(volume)..", factor "..tostring(self._soundVolumeFactor))
	self._soundVolume = volume

    AudioHelper.setSoundVolume(volume * self._soundVolumeFactor)
end

function AudioManager:playSoundWithId(id, p)
	local pitch = p or 1
	local audioInfo = SystemSound.get(id)
	if audioInfo then
		assert(audioInfo, "Could not find the autio info with id: "..tostring(id))
		local convertStr = self:getConvertPath(audioInfo.file_name)
		local soundId = self:playSound(convertStr, pitch)
		return soundId
	end
end

local function resolveOfflineAudioPath(convertStr)
    if type(convertStr) ~= "string" or convertStr == "" then
        return convertStr
    end
    local fu = cc.FileUtils and cc.FileUtils:getInstance()
    if not (fu and fu.isFileExist) then
        return convertStr
    end
    if fu:isFileExist(convertStr) then
        return convertStr
    end
    local hasRes = (string.sub(convertStr, 1, 4) == "res/")
    local alt = hasRes and string.sub(convertStr, 5) or ("res/" .. convertStr)
    if fu:isFileExist(alt) then
        return alt
    end
    return convertStr
end

function AudioManager:playSound(path, pitch)
	if self._soundEnabled and self:isSoundValid() then
        local convertStr = resolveOfflineAudioPath(self:getConvertPath(path))
        local resPath = (string.sub(convertStr, 1, 4) == "res/") and convertStr or ("res/" .. convertStr)
		ResourceExManager.getInstance():addResource(resPath)
        if cc.FileUtils:getInstance():isFileExist(convertStr) then
            local soundId = AudioHelper.playSoundWithCriware(convertStr)

            return soundId
        end
    end

    return nil
end

function AudioManager:playSoundWithMusicState(path)
	if self._musicEnabled then
		local convertStr = resolveOfflineAudioPath(path)
		if cc.FileUtils:getInstance():isFileExist(convertStr) then
			local soundId = AudioHelper.playSoundWithCriware(convertStr)

			return soundId
		end
	end
end

-- 播放加速声音，主要是技能释放时，武器的音效
function AudioManager:playSoundSpeed(path,speed)
    if self._soundEnabled and self:isSoundValid() then

        local convertStr = resolveOfflineAudioPath(self:getConvertPath(path))
        local resPath = (string.sub(convertStr, 1, 4) == "res/") and convertStr or ("res/" .. convertStr)
		ResourceExManager.getInstance():addResource(resPath)
        if cc.FileUtils:getInstance():isFileExist(convertStr) then
            print("[ AudioManager:playSoundSpeed file is "..convertStr.." speed "..speed.." ]")

            local soundId = nil
            if FightSkillTool.TEST_WAV then
                soundId = AudioHelper.playSoundSpeedWithAudioEngine(convertStr)
            else
                soundId = AudioHelper.playSoundSpeedWithCriware(convertStr,speed)
            end
             
            return soundId
        else
            print("[ AudioManager:playSoundSpeed file "..convertStr.." not exist ]")
        end
        
    end

    return nil
end

function AudioManager:setSoundSpeed(speed)
	cc.CCriAtomSimplePlay:getInstance():setSoundSpeed(speed)
end

function AudioManager:stopSound(soundId)
	AudioHelper.stopSoundWithCriware(soundId)
end

function AudioManager:clearSoundCache()
    print("[ AudioManager:clearSoundCache ]")
    AudioHelper.clearSoundCache()
end

function AudioManager:clear()
	AudioHelper.clear()
end

function AudioManager:setCallback(soundID, callback)
	AudioHelper.setCallback(soundID, callback)
end

function AudioManager:isSoundEnable()
	return self._soundEnabled
end

function AudioManager:decodeJsonFile(jsonFileName)
    
    local jsonString=cc.FileUtils:getInstance():getStringFromFile(jsonFileName)
    assert(jsonString, "Could not read the json file with path: "..tostring(jsonFileName))

    local jsonConfig = json.decode(jsonString)
    assert(jsonConfig, "Invalid json string: "..tostring(jsonString).." with name: "..tostring(jsonFileName))
    
    return jsonConfig
end


local JSON_CONVERT_FILE = ""
function AudioManager:getConvertPath(key)
	local fileUtils = cc.FileUtils:getInstance()
	if fileUtils:isFileExist(JSON_CONVERT_FILE) then
		local jsonConfig = self:decodeJsonFile(JSON_CONVERT_FILE)
		--local convertStr = cc.CSLoader:getLocalizationString(audioInfo.file_name)
		local realPath = jsonConfig[key]
		if realPath then
			return realPath
		end
	end
	return key
end

-- 播放返回，关闭的音效
function AudioManager:playButtonBackSound()
	self:removeLastClickSound()
	--self:playSound("audio/button/button_back_sound.acb")
end

-- 播放按钮点击音效
function AudioManager:playButtonClickSound()
	self._clickSoundId = self:playSound("audio/button/button_click_sound.acb")
end

-- 播放tab按钮点击音效
function AudioManager:playTabButtonClickSound()
	self:removeLastClickSound()
	
	--self:playSound("audio/button/button_tab_click_sound.acb")
end

-- 播放list enter动画音效
function AudioManager:playListEnterSound()
	self:playSound("audio/button/list_enter_sound.acb")
end

-- 弹窗打开音效
function AudioManager:playPopupOpenSound()
	self:playSound("audio/button/common_pop_open_sound.acb")
end

-- 恭喜获得弹窗音效
function AudioManager:playPopupGetRewardSound()
	--self:playSound("audio/effect/popup_get_reward_sound.acb")
end

-- 武将突破音效
function AudioManager:playHeroBreakSound()
	--self:playSound("audio/effect/hero_break_sound.acb")
end

--招募星星点亮
function AudioManager:playDrawcardStar(color)
	local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
	if not OFFLINE_MODE and appVersionNumber < 10133 then
		return
	end
	if color == 4 then
		color = 3
	end
	self:playSound("audio/drawcard/star" .. color .. ".acb")
end

--镜头向上风声
function AudioManager:playDrawcardMoveSky()
	local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
	if not OFFLINE_MODE and appVersionNumber < 10133 then
		return
	end
	self:playSound("audio/drawcard/moveSky.acb")
end

--跳转到show将
function AudioManager:playDrawcardJump2Show()
	local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
	if not OFFLINE_MODE and appVersionNumber < 10133 then
		return
	end
	self:playSound("audio/drawcard/jump2Show.acb")
end

--牌掉下来的刷刷声
function AudioManager:playDrawcardDrop()
	local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
	if not OFFLINE_MODE and appVersionNumber < 10133 then
		return
	end
	self:playSound("audio/drawcard/cardDrop.acb")
end

--光划过牌面
function AudioManager:playDrawcardLightOnCard()
	local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
	if not OFFLINE_MODE and appVersionNumber < 10133 then
		return
	end
	self:playSound("audio/drawcard/lightOnCard.acb")
end

--heroshow
function AudioManager:playDrawcardHeroShow(color)
	local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
	if not OFFLINE_MODE and appVersionNumber < 10133 then
		return
	end
	if color == 4 then
		color = 3
	end
	self:playSound("audio/drawcard/heroshow" .. color .. ".acb")
end

--抽卡pv前
function AudioManager:playDrawcardHeroPV(heroId)
	local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
	if not OFFLINE_MODE and appVersionNumber < 10133 then
		return
	end
	self:playSound("audio/drawcard/skill_" .. heroId .. "_zm.acb")
end


-- 粒子飞效果(是否需要间隔播放)
function AudioManager:playParticleFlySound(needInterval)
	if not needInterval then
		self:playSound("audio/effect/particle_fly.acb")
	else
		if not self._lastPlayTime or G_ServerTime:getMillisecond() - self._lastPlayTime > AudioConst.PARTICLE_FLY_INTERVAL then
			self._lastPlayTime = G_ServerTime:getMillisecond()
			self:playSound("audio/effect/particle_fly.acb")
		end
	end
end

-- 移除之前的点击音
function AudioManager:removeLastClickSound()
	if self._clickSoundId then
		self:stopSound(self._clickSoundId)
		self._clickSoundId = nil
	end
end

-- 根据soundId，播放点击音效
function AudioManager:playClickSound(soundId)
	if soundId and soundId ~= "START_ENTER" then
		return
	end
	if not OFFLINE_MODE then
		G_AudioManager:setSoundVolume(0.3)
	end
	
	local soundSrc = AudioConst.CLICK_SOUND[soundId]
	if soundSrc then
		self:removeLastClickSound()
		self:playSound(soundSrc)
	end
end

function AudioManager:delayPlayMusic(musicPath,delayTime)
	if not self._delayHandler then
		self._delayHandler = scheduler.performWithDelayGlobal(function()
			self._delayHandler = nil
				G_AudioManager:playMusic(musicPath)
		end,delayTime)
	end
end

function AudioManager:removeDelayHandler()
	if self._delayHandler then
		scheduler.unscheduleGlobal(self._delayHandler)
		self._delayHandler = nil
	end
end

return AudioManager
