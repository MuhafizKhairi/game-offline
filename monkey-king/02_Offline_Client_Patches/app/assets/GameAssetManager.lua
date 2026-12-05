local GameAssetManager = class("GameAssetManager")
local RemoteConfig = require("app.assets.RemoteConfig")
local PrioritySignal = require("yoka.event.PrioritySignal")
local Version = require("yoka.utils.Version")
local SchedulerHelper = require("app.utils.SchedulerHelper")

local HOT_UPDATE_NOT_NEED    = 0        -- 不需要热更
local HOT_UPDATE_NEED        = 1        -- 需要热更，并且能热更
local HOT_UPDATE_ERROR       = 2        -- 需要热更，并且出错了
GameAssetManager.VERIFY_MD5  = false
--
function GameAssetManager:ctor()
    self:_initHistory()

    self._assetExtrasManager = cc.AssetExtrasManager:getInstance()
    self._hotpatchManager   = {}
    self._hotpatchListeners = {}
	self._extraListener = nil
	self._extraAuto = false
    self._userClick = false
	
	self._extraBaseFailed = {}

    self._install = {}
    self._updateState = {}

    self._extraErrorUpdate  = false
    
    self.noUpdateSignal = PrioritySignal.new("string")
    self.hotPathBeginSignal     = PrioritySignal.new("string")                  -- 询问是否热更
    self.signal = PrioritySignal.new("string")                  
    self.assetExtraSignal = PrioritySignal.new("string")                        -- 通知GameScene，显示
     

    self._assetExtrasData = require("app.assets.AssetExtrasData").new()

    self._extraError = nil

    self._baseVersionData = nil
    self._extraVersionData = nil

    self._extraPackageAssetFinish   = false         -- 资源包的基础包是否完成
    self._extraHotPachFinish        = true          -- 资源包的热更是否完成

    self._extraPackagePercent       = 0             -- 资源包的基础包下载百分比
    self._extraHotPatchPercent      = 0             -- 资源包的热更下载百分比

    self._hotPatchExtraRemoveVersion    = ""
	
	self._canDownloadExtra 	= false 		-- 是否允许下载资源包的底包（有基础包热更时，不允许下载;已有底包时不允许下载）
	self._hasUpdate = true 					-- 默认有更新
	
	self._bFinishGetExtraConfig = false
	self._getExtraConfigSuccess = false 	-- 获取资源包整包信息成功
    self:setExtraAutoState()
end

--
function GameAssetManager:clear()
    self:removeEventListenerAssetExtras()
    self:removeEventListenerAssetHotPatch()
end

function GameAssetManager:isExtraErrorUpdate()
    return self._extraErrorUpdate
end

function GameAssetManager:resetExtraError()
    self._extraErrorUpdate = false
end

function GameAssetManager:_initHistory()
    self._history           = G_StorageManager:load("asset_extra_upload")
    if not self._history then
        self._history       = {}
        self._history.full  = false
        self._history.part  = false

        G_StorageManager:save("asset_extra_upload",self._history)
    end
end

function GameAssetManager:_saveHistory()
    G_StorageManager:save("asset_extra_upload",self._history)
end

function GameAssetManager:saveGuileId(guideId)
    if not self._history.guideId then
        self._history.guideId   = guideId
        G_StorageManager:save("asset_extra_upload",self._history)
    end

    if self._assetExtrasManager:isAssetExtraExist() then
        G_AssetExtraUploadManager:checkUploadFullExtra()
    end
end

function GameAssetManager:getAssetExtrasManager()
    return self._assetExtrasManager 
end

function GameAssetManager:setExtraAutoState(auto)
    if auto ~= nil then
        self._extraAuto     = auto
    else
        -- wifi情况下，自动下载；
        if G_NativeAgent:getNetworkType() == "wifi" then
            self._extraAuto     = true
        else
            -- 非wifi下，如果GM开关关闭，也当做wifi模式，自动下;否则需要玩家手动选择
            if G_ConfigManager:isAutoExtra() then
                self._extraAuto = true
            end
        end
    end
end

function GameAssetManager:isExtraAuto()
    return self._extraAuto
end

function GameAssetManager:hasExtraVersionData()
    return self._extraVersionData
end

--
function GameAssetManager:resetExtraData()
    self._assetExtrasData = require("app.assets.AssetExtrasData").new()
end

-- 资源包的基础包是否下载完成
function GameAssetManager:checkExtraPackageAssetFinish()
    return self._extraPackageAssetFinish
end

-- 资源包热更是否完成
function GameAssetManager:checkExtraHotPatchFinish()
    return self._extraHotPachFinish
end

-- 获得资源包底包下载失败的错误信息
function GameAssetManager:getExtraBaseFailedInfo()
	return self._extraBaseFailed
end

-- 资源包的基础包数据
function GameAssetManager:getExtraData()
    if not self._assetExtrasData then
		print("GameAssetManager:getExtraData() 111111111")
        return nil
    end

    local versionData = self._assetExtrasData:getVersionData()
    if not versionData then
		print("GameAssetManager:getExtraData() 22222")
        return nil
    end
	dump(versionData)
    if not versionData["getSize"] then
		print("GameAssetManager:getExtraData() 33333")
        return nil
    end
	dump(self._assetExtrasData)
    return self._assetExtrasData
end

-- 资源包的热更包数据
function GameAssetManager:getExtraHotPatchData()
    if self._hotpatchVersions and self._hotpatchVersions["extra"] then
        return self._hotpatchVersions["extra"]
    end

    return nil
end

-- 资源包的基础包下载百分比
function GameAssetManager:getExtraPackagePercent()
    return self._extraPackagePercent
end

function GameAssetManager:isExtraAssetExist()
    return self._assetExtrasManager:isAssetExtraExist()
end

-- 资源包的热更包下载百分比
function GameAssetManager:getExtraHotPatchPercent()
    return self._extraHotPatchPercent
end
-- =============================================================================
-- [OFFLINE] BATCH_8 / Plan 23: impor extra.assets tanpa internet.
-- getWritablePath() di Android = getFilesDir() (memori internal, tidak bisa di-adb push).
-- push_to_real_device_usb.ps1 menaruh extra.assets gabungan (extra 2.1.99 + hotpatch extra
-- 3.5.70) di folder app-specific eksternal di bawah; saat pertama buka file itu disalin
-- bertahap ke writablePath .. "extra.assets" (lokasi yang sama dengan hasil download asli),
-- lalu dipetakan lewat AssetExtrasManager:initDownloadAssets("extra") + restart aplikasi.
-- File sumber dihapus setelah tersalin utuh (kecuali ada file "keep_staged" di folder itu).
-- =============================================================================
GameAssetManager.OFFLINE_STAGE_DIRS = {
    "/storage/emulated/0/Android/data/com.playbest.zzxy/files/offline/",
    "/sdcard/Android/data/com.playbest.zzxy/files/offline/",
}
GameAssetManager.OFFLINE_COPY_CHUNK = 8 * 1024 * 1024     -- byte per baca/tulis
GameAssetManager.OFFLINE_CHUNKS_PER_TICK = 6              -- ~48 MB per frame

local function offlineFileSize(path)
    local f = io.open(path, "rb")
    if not f then
        return nil
    end
    local size = f:seek("end")
    f:close()
    return size
end

-- sama = ukuran sama + 64 KB awal & 64 KB akhir identik (footer pack ada di akhir file)
local function offlineSameFile(a, b, size)
    if offlineFileSize(a) ~= size or offlineFileSize(b) ~= size then
        return false
    end
    local fa, fb = io.open(a, "rb"), io.open(b, "rb")
    if not fa or not fb then
        if fa then fa:close() end
        if fb then fb:close() end
        return false
    end
    local n = math.min(65536, size)
    local same = fa:read(n) == fb:read(n)
    if same then
        fa:seek("set", size - n)
        fb:seek("set", size - n)
        same = fa:read(n) == fb:read(n)
    end
    fa:close()
    fb:close()
    return same
end

local function offlineTip(text)
    (release_print or print)("[ GameAssetManager:offlineImport ] " .. tostring(text))
    if G_Prompt and G_Prompt.showTip then
        pcall(function() G_Prompt:showTip(text) end)
    end
end

-- kembalikan path & ukuran extra.assets yang dititipkan, atau nil
function GameAssetManager:findOfflineStagedExtra()
    for _, dir in ipairs(GameAssetManager.OFFLINE_STAGE_DIRS) do
        local size = offlineFileSize(dir .. "extra.assets")
        if size and size > 32 then
            return dir .. "extra.assets", size, dir
        end
    end
    return nil
end

-- true = impor berjalan (onDone dipanggil nanti), false = tidak ada yang perlu diimpor
function GameAssetManager:offlineImportExtra(onDone)
    local src, size, dir = self:findOfflineStagedExtra()
    if not src then
        return false
    end
    local writablePath = cc.FileUtils:getInstance():getWritablePath()
    local dst = writablePath .. "extra.assets"
    local tmp = dst .. ".offline_tmp"
    local keep = offlineFileSize(dir .. "keep_staged") ~= nil
    if offlineSameFile(src, dst, size) then
        print("[ GameAssetManager:offlineImport ] extra.assets sudah terpasang (isi sama)")
        if not keep then
            os.remove(src)
        end
        return false
    end
    local freeMB = 0
    pcall(function() freeMB = tonumber(G_NativeAgent:getFreeDiskSize()) or 0 end)
    local needMB = math.ceil(size / 1048576) + 256
    if freeMB > 0 and freeMB < needMB then
        offlineTip(string.format("Ruang kosong kurang: butuh %d MB, tersedia %d MB", needMB, freeMB))
        return false
    end
    local fin, err1 = io.open(src, "rb")
    local fout, err2 = io.open(tmp, "wb")
    if not fin or not fout then
        if fin then fin:close() end
        if fout then fout:close() end
        offlineTip("Gagal membuka extra.assets: " .. tostring(err1 or err2))
        return false
    end
    offlineTip(string.format("Memasang aset offline %.2f GB, mohon tunggu...", size / 1073741824))
    local copied, lastPct, schedId = 0, -1, nil
    local scheduler = cc.Director:getInstance():getScheduler()
    local function stop(ok, msg)
        if schedId then
            scheduler:unscheduleScriptEntry(schedId)
            schedId = nil
        end
        pcall(function() fin:close() end)
        pcall(function() fout:close() end)
        if not ok then
            os.remove(tmp)
            offlineTip("Impor aset offline gagal: " .. tostring(msg))
            onDone()
            return
        end
        os.remove(dst)
        local okRen, renErr = os.rename(tmp, dst)
        if not okRen or offlineFileSize(dst) ~= size then
            os.remove(tmp)
            offlineTip("Impor aset offline gagal (rename): " .. tostring(renErr))
            onDone()
            return
        end
        if not keep then
            os.remove(src)
        end
        pcall(function() self._assetExtrasManager:initDownloadAssets("extra") end)
        offlineTip("Aset offline terpasang. Game dimulai ulang...")
        local okRestart = false
        if cc.Application:getInstance():getTargetPlatform() == cc.PLATFORM_OS_ANDROID then
            okRestart = pcall(function() G_NativeAgent:restartApp() end)
        end
        if not okRestart then
            onDone()
        end
    end
    schedId = scheduler:scheduleScriptFunc(function()
        local ok, err = pcall(function()
            for _ = 1, GameAssetManager.OFFLINE_CHUNKS_PER_TICK do
                local block = fin:read(GameAssetManager.OFFLINE_COPY_CHUNK)
                if not block or #block == 0 then
                    break
                end
                local okW, werr = fout:write(block)
                if not okW then
                    error("tulis gagal: " .. tostring(werr))
                end
                copied = copied + #block
            end
        end)
        if not ok then
            stop(false, err)
            return
        end
        local pct = math.floor(copied * 100 / size)
        if pct >= lastPct + 10 then
            lastPct = pct - pct % 10
            offlineTip(string.format("Memasang aset offline... %d%%", pct))
        end
        if copied >= size then
            stop(true)
        end
    end, 0, false)
    return true
end

--
function GameAssetManager:checkExtra()
    -- [OFFLINE] extra.assets + hotpatch 3.5.70 sudah terpasang lokal -> langsung up-to-date
    if OFFLINE_MODE then
        (release_print or print)("[ GameAssetManager:checkExtra OFFLINE -> ALREADY_UP_TO_DATE ]")
        self._extraVersionData          = nil
        self._extraPackageAssetFinish   = true
        self._extraHotPachFinish        = true
        self._canDownloadExtra          = false
        self._bFinishGetExtraConfig     = true
        self._getExtraConfigSuccess     = true
        local dst = cc.FileUtils:getInstance():getWritablePath() .. "extra.assets"
        local function finish()
            if (offlineFileSize(dst) or 0) > 0 and self._assetExtrasManager then
                pcall(function() self._assetExtrasManager:initDownloadAssets("extra") end)
            end
            self.signal:dispatch("extra", AssetExtrasManager.EventCode.ALREADY_UP_TO_DATE, "")
        end
        -- Batch 8: extra.assets titipan USB -> disalin dulu (async), baru lanjut
        local okImp, running = pcall(self.offlineImportExtra, self, finish)
        if okImp and running then
            return
        end
        if not okImp then
            (release_print or print)("[ GameAssetManager:offlineImportExtra error ] " .. tostring(running))
        end
        finish()
        return
    end

    local platform  = G_NativeAgent:getNativeType()
    if platform == "win32" or platform == "windows" then
		self._bFinishGetExtraConfig = true
        return
    end

    print("[ GameAssetManager:checkExtra 1 ]")
    local state = self._assetExtrasManager:getState()
    self._extraVersionData = nil
    if state == AssetExtrasManager.State.UPDATING then
        -- 正在下载中
        print("[ GameAssetManager:checkExtra 2 UPDATING ]")
        self:_initExtraVersionData()

        self._extraAuto     = true
        self:addEventListenerAssetExtras()

        -- 正在下载的时候，是没有整包版本信息的，从底层获取一部分吧
        local versionData   = require("app.assets.VersionData").new()
        versionData:setVersion(self._assetExtrasManager:getVersion())
        versionData:setSize(self._assetExtrasManager:getTotalByteSize()/1024/1024)
        self._assetExtrasData:setVersionData(versionData)
		
		self._bFinishGetExtraConfig = true
		
		self._getExtraConfigSuccess = true
		G_TopLevelNode:setDownloadBallVisible(true)
    else
		local url = G_ConfigManager:getExtraUrl()
		
		-- todo Jerry 测试用，临时写死
		--local url = "http://ygcdns.sanguosha.com/yoka/extra/0.7.50/config_http"
		--url = "https://cdn-test-ygame.fantasysamgook.com/international_test/extra/0.8.45/config_http"
		--url = "https://cdn-sea.legendsofwukong.com/international/extra/0.9.8/config_https"
		self._extraBaseFailed.url = url
		
		-- 未在下载中，刚启动或下载失败等
        if self._assetExtrasManager:isAssetExtraExist() == false and url ~= "" then
			if G_NativeAgent:getFreeDiskSize() < 1024 then
				local callback = function()
					
					G_TopLevelNode:runAction(cc.Sequence:create(
							cc.DelayTime:create(0.1),
							cc.CallFunc:create(function ()
									self:checkExtra()
								end)))
				end
				local UIPopupHelper = require("app.utils.UIPopupHelper")
				UIPopupHelper.popupOkDialog(nil, Lang.get("lang_game_asset_no_space"), callback, Lang.get("common_retry"))
				return 
			end
            -- 没有完整资源包
            local config = RemoteConfig.new()
			
            print("[ GameAssetManager:checkExtra 3 url "..tostring(url).." ]")
            config.signal:addOnce(
                function(event)
                    print("[ GameAssetManager:checkExtra 4 event "..tostring(event).." ]")
                    if event == "success" then
                        local localVersion = self._assetExtrasManager:getVersion()
                        local newVersion = config:getVersion()
                        print("[ localVersion "..tostring(localVersion)..", newVersion "..tostring(newVersion).." ]")
						if localVersion == "0" then
                            print("[ GameAssetManager:checkExtra localVersion == 0 download new ]")
                            -- 如果本地没有版本号，新装还未下载或版本文件被删除
                            self._assetExtrasManager:removeDownloadFile()
                            localVersion = newVersion
                        else
                            if Version.compare(newVersion, localVersion) == Version.LATEST then
                                print("[ GameAssetManager:checkExtra 当前下载的不是最新 ]")
                                -- 当前下载的不是最新
                                local versionData = config:getVersionData(localVersion)
                                if versionData then
                                    local localFilesize = self._assetExtrasManager:getDownloadFileSize()
                                    local remoteFilesize = versionData:getSize()
                                    if localFilesize < remoteFilesize / 2 then
                                        -- 如果正在下载的文件大小不到50%，删除已下载，重新下载最新版本
                                        --self._assetExtrasManager:removeDownloadFile()
                                        --localVersion = newVersion
                                    end
                                else
                                    -- 当前下载的版本已经不提供下载了
                                    self._assetExtrasManager:removeDownloadFile()
                                    localVersion = newVersion
                                end
                            else
                                print("[ GameAssetManager:checkExtra current is latest, local Version "..tostring(localVersion).." ]")
                            end
                        end
                        -- 需要下载资源包
                        -- 保存正在下载的资源包的基础包的版本号
                        self._assetExtrasManager:writeVersion(localVersion)

                        local data = config:getVersionData(localVersion)
                        data:setSize(data:getSize()/1024/1024)
                        self._assetExtrasData:setVersionData(data)
                        self._assetExtrasData:setVersion(localVersion)
                        self.signal:dispatch("extra", AssetExtrasManager.EventCode.NEED_UPDATE, data)

                        print("[ GameAssetManager:checkExtra 5 localVersion "..localVersion.." ]")
                        dump(data,nil,100)

                        -- 新增Jerry
                        self._extraVersionData = data
                        self:_saveExtraVersionData(data)
						
						self._canDownloadExtra = true
						if self._hasUpdate == false then
							self:downloadExtraAssets()
						end

                        -- 存储下
                        if G_UserData:getBase():getId() ~= 0 then
                            -- 已登录，才有服务器时间，没登录，没有
                            self._history.startTime     = G_ServerTime:getTime()
                        end

                        self._history.localStartTime    = os.time()
                        self._history.version       = newVersion
                        self:_saveHistory()
						
						self._getExtraConfigSuccess = true
						G_TopLevelNode:setDownloadBallVisible(true)
                    else
                        print("[ GameAssetManager:checkExtra 5 event failed ]")
                        local actions   = {}
                        actions[1]      = cc.DelayTime:create(0.02)
                        actions[2]      = cc.CallFunc:create(function()
                            self:checkExtra()
                        end)
                        
                        G_TopLevelNode:runAction(cc.Sequence:create(actions))
                    end
					
					self._bFinishGetExtraConfig = true
					G_SignalManager:dispatch(SignalConst.EVENT_FINISH_GET_EXTRA_CONFIG)
                end
            )
            config:getConfig(url, false, 3, true)
        else
            -- 已有完整资源包
            print("[ GameAssetManager:checkExtra 6 ]")
            self.signal:dispatch("extra", AssetExtrasManager.EventCode.ALREADY_UP_TO_DATE, "")
            self._extraPackageAssetFinish   = true
			self._canDownloadExtra 			= false
			
			self._bFinishGetExtraConfig = true
        end
    end
end

function GameAssetManager:_saveExtraVersionData(data)
    local table     = {}
    table.version   = data:getVersion()
    table.file      = data:getFile()
    table.md5       = data:getMd5()
    table.path      = data:getPath()
    table.size      = data:getSize()

    G_StorageManager:save("asset_extra_version_data",table)
end

function GameAssetManager:_initExtraVersionData()
    if not self._extraVersionData then
        local table         = G_StorageManager:load("asset_extra_version_data")
        if table then
            local versionData   = require("app.assets.VersionData").new()
            versionData:setFile(table.file)
            versionData:setVersion(table.version)
            versionData:setMd5(table.md5)
            versionData:setPath(table.path)
            versionData:setSize(table.size)
            self._extraVersionData  = versionData
        end
    end
end

function GameAssetManager:downloadExtraAssets()
    if OFFLINE_MODE then
        print("[ GameAssetManager:downloadExtraAssets OFFLINE skip ]")
        return
    end
    print("[ GameAssetManager:downloadExtraAssets 1 ]")
	if self._assetExtrasManager:isAssetExtraExist() then
		print("[ GameAssetManager:downloadExtraAssets download finish, no need download. ]")
		return
	end
	
	if not self._canDownloadExtra then
		print("[ GameAssetManager:downloadExtraAssets not download extra ]")
		return
	end
	if self._hasUpdate then
		print("[ GameAssetManager:downloadExtraAssets has update,not download extra ]")
		return
	end
	
    if self._extraVersionData then
        print("[ GameAssetManager:downloadExtraAssets 2 ]")
        if self._extraAuto then
            print("[ GameAssetManager:downloadExtraAssets 3 auto ]")
            self:addEventListenerAssetExtras()
			if self._assetExtrasManager.setSpeedLimit then
				self._assetExtrasManager:setSpeedLimit(self:getSpeedLimit())
			end
			
			local downloadPath = self._extraVersionData:getPath()
			local convertPath = self:_convertDownloadPath(downloadPath)
            self._assetExtrasManager:update(convertPath)

            self.assetExtraSignal:dispatch("assetExtra",self._assetExtrasData)
        else
            print("[ GameAssetManager:downloadExtraAssets 4 need manual ]")
        end
    end
end

--
function GameAssetManager:addEventListenerAssetExtras()
	if self._extraListener == nil then
		self._extraListener = cc.EventListenerAssetExtrasManager:create(self._assetExtrasManager, handler(self, self.onExtraEvent))
		cc.Director:getInstance():getEventDispatcher():addEventListenerWithFixedPriority(self._extraListener, 1)
	end
end

--
function GameAssetManager:removeEventListenerAssetExtras()
	if self._extraListener then
		cc.Director:getInstance():getEventDispatcher():removeEventListener(self._extraListener)
		self._extraListener = nil
	end
end

function GameAssetManager:removeEventListenerAssetHotPatch()
    for key, value in pairs(self._hotpatchListeners) do
        cc.Director:getInstance():getEventDispatcher():removeEventListener(value)
    end

    self._hotpatchListeners     = {}
end

--
function GameAssetManager:onExtraEvent(event)
     --print("[ GameAssetManager:onExtraEvent 111 ]")
    local eventCode = event:getEventCode()
    if eventCode == AssetExtrasManager.EventCode.UPDATE_PROGRESSION then
		print("[ GameAssetManager:onExtraEvent UPDATE_PROGRESSION ]")
        self._extraErrorUpdate  = false
        -- 下载进度
        self._extraPackagePercent   = event:getPercent()
        self._assetExtrasData:setPercent(event:getPercent())
        self.signal:dispatch("extra", eventCode, event:getPercent())

        --print("[ GameAssetManager:onExtraEvent update percent "..tostring(self._extraPackagePercent).." ]")
    elseif eventCode == AssetExtrasManager.EventCode.UPDATE_FINISHED then
        -- 更新完成
		
		local onMD5Calulated = function(md5)
			print("local md5 = " .. md5 .. " remote md5 = " .. self._extraVersionData:getMd5())
			if GameAssetManager.VERIFY_MD5 then
				if self._extraVersionData and md5 == self._extraVersionData:getMd5() then
					print("md5验证通过")
					self:_downloadSuccessProc()
				else
					print("md5验证失败")
				end
			else
				self._history.md5 = md5
				self:_downloadSuccessProc()
			end
		end
		local Version = require("yoka.utils.Version")
		local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
		if appVersionNumber >= 10163 then
			print("[ GameAssetManager:onExtraEvent finish check md5 ]")
			local fileUtils = cc.FileUtils:getInstance()
			local writablePath  = fileUtils:getWritablePath()
			local extraAssets = writablePath .. "extra.assets"
			if fileUtils:isFileExist(extraAssets) then
				cc.utils:getFileMD5HashAsync(onMD5Calulated, extraAssets)
			end
		else
			self:_downloadSuccessProc()
		end
      
    elseif eventCode == AssetExtrasManager.EventCode.ERROR_UPDATING then
        -- 更新出错
		print("[ GameAssetManager:onExtraEvent ERROR_UPDATING ]")
        self._extraErrorUpdate  = true

        local extraError = {
			curlecode = event:getCURLECode(), 
			httpcode = event:getHTTPCode(),
			message = event:getMessage(),
			curlmcode = event:getCURLMCode()}
        
		dump(extraError,nil,100)
		
		self._extraBaseFailed.extraError = extraError
		
		G_SignalManager:dispatch(SignalConst.EVENT_EXTRA_BASE_FAILED)
		
		self._assetExtrasData:setError(extraError)
        self.signal:dispatch("extra", eventCode, extraError)
		
		-- 资源包底包下载失败，出错了
		self:showErrorUpdating()
    end
end

function GameAssetManager:_downloadSuccessProc()
	self._extraErrorUpdate  = false

	if G_UserData:getBase():getId() ~= 0 then
		-- 已登录，才有服务器时间，没登录，没有
		self._history.finishTime    = G_ServerTime:getTime()
		self:_saveHistory()
	end

	self._history.localFinishTime   = os.time()

	G_AssetExtraUploadManager:checkUploadFullExtra()
	self._assetExtrasManager:initDownloadAssets("extra")
	-- local fileUtils = cc.FileUtils:getInstance()
	-- local writablePath = fileUtils:getWritablePath()
	-- local storagePath = writablePath .. "package/"
	-- fileUtils:addSearchPath(storagePath)

	print("[ GameAssetManager:onExtraEvent udpate finish ]")

	self._extraPackagePercent   = 100

	if self._hotpatchVersions and self._hotpatchVersions["base"] then
		-- 有基础包更新，不更新资源包底包
		return
	end
	-- self.signal:dispatch("extra", eventCode, 0)
	-- 做下资源包的更新检查
	self._hotpatchVersions  = {}
	self._hotCheckNum       = 1
	self._hotCheckIndex     = 0

	self:_checkHotPatchVersionExtra(true)
end

function GameAssetManager:showErrorUpdating()
	print("GameAssetManager:showErrorUpdating 111")
	if G_TopLevelNode:isUnderBackground() then
		print("GameAssetManager:showErrorUpdating, under background not show error updating !!!")
		return
	end
	
	print("GameAssetManager:showErrorUpdating 222")
	local UIPopupHelper = require("app.utils.UIPopupHelper")
	local txt = Lang.get("login_download_extra_error")
	local callback = function()
		G_GameAgent:reloadModule()
		return true
	end
	local title     = Lang.get("lang_system_title_tips")
	UIPopupHelper.popupOkDialog(title, txt, callback,nil,true)
end

function GameAssetManager:checkHotPatch()
    self._hotpatchVersions  = {}
    self._hotCheckNum       = 2
    self._hotCheckIndex     = 0

    -- [OFFLINE] tidak ada hotpatch remote: langsung "hotpatch_no_update" -> buka login
    if OFFLINE_MODE then
        print("[ GameAssetManager:checkHotPatch OFFLINE -> hotpatch_no_update ]")
        self._hotCheckIndex         = self._hotCheckNum
        self._hasUpdate             = false
        self._extraHotPachFinish    = true
        G_WaitingMask:showWaiting(false)
        local scheduler = require("cocos.framework.scheduler")
        scheduler.performWithDelayGlobal(function()
            self.noUpdateSignal:dispatch("hotpatch_no_update")
        end, 0.01)
        return
    end

    self:_checkHotPatchVersionBase()
    self:_checkHotPatchVersionExtra()
end

function GameAssetManager:_checkHotPatchVersionBase()
    print("[ GameAssetManager:_checkHotPatchVersionBase 1 ]")
    self:checkHotPatchVersion("base", VERSION_RES, G_ConfigManager:getResVersion(), G_ConfigManager:getResVersionUrl(), function(result)
        if result == HOT_UPDATE_NOT_NEED then
            -- 基础包版本一致，不需要热更
            self._hotCheckIndex = self._hotCheckIndex + 1
            print("[ GameAssetManager:_checkHotPatchVersionBase 1-1 ]")
        elseif result == HOT_UPDATE_NEED then
            -- 基础包版本不一致，需要热更
            self._hotCheckIndex = self._hotCheckIndex + 1
            print("[ GameAssetManager:_checkHotPatchVersionBase 1-2 ]")
        else
            -- 出错了
            print("[ GameAssetManager:_checkHotPatchVersionBase 1-3 error base version "..tostring(VERSION_RES)..", new version "..G_ConfigManager:getResVersion().." ]")
            return
        end

        print("[ GameAssetManager:_checkHotPatchVersionBase 2 ]")			
        self:_checkDownloadHotPatch()
    end)
end

function GameAssetManager:_checkHotPatchVersionExtra(extraPackageFinish)
    print("[ GameAssetManager:_checkHotPatchVersionExtra 1 ]")
	local strExtraCode = self:getExtraPatchVersion()
    --local version   = G_StorageManager:load("patch_extra_version")
    --if version then
        --print("[ GameAssetManager:_checkHotPatchVersionExtra 1-2 ]")
        --extraVersion    = version
    --end
	if not extraPackageFinish and self._assetExtrasManager:isAssetExtraExist() == false then
		self._hotCheckIndex = self._hotCheckIndex + 1
        self:_checkDownloadHotPatch(extraPackageFinish)
		return
	end

    print("[ extraVersion is "..strExtraCode.." ]")
    self:checkHotPatchVersion("extra", strExtraCode, G_ConfigManager:getExtraVersion(), G_ConfigManager:getExtraVersionUrl(), function(result)
        if result == HOT_UPDATE_NOT_NEED then
            -- 资源包版本一致，不需要热更
            self._hotCheckIndex = self._hotCheckIndex + 1

            -- 当前检查版本，是在资源包基础包下完后触发的。
            if extraPackageFinish then
                self._extraPackageAssetFinish   = true
                self.signal:dispatch("popup_download_finish")
            end
        elseif result == HOT_UPDATE_NEED then
            -- 资源包版本不一致，需要热更
            self._hotCheckIndex = self._hotCheckIndex + 1
        else
            -- 出错了
            print("[ GameAssetManager:_checkHotPatchVersionExtra 1-3 error extraVersion "..tostring(strExtraCode)..", remote version "..tostring(G_ConfigManager:getExtraVersion()).." ]")
            return
        end

        print("[ GameAssetManager:_checkHotPatchVersionExtra 2 ]")
        self:_checkDownloadHotPatch(extraPackageFinish)
    end)
end

--
function GameAssetManager:checkHotPatchVersion(name, localVersion, remoteVersion, remoteUrl, callback)
    print("[ GameAssetManager:checkHotPatchVersion 1 ] remoteUrl =  " .. remoteUrl)
    print("[ name "..tostring(name)..", localVersion "..tostring(localVersion)..", remoteVersion "..tostring(remoteVersion).." ]")
    local platform  = G_NativeAgent:getNativeType() 
    if platform == "win32" or platform == "windows" or remoteUrl == "" then
        print("[ windows platform not need update ]")
        callback(HOT_UPDATE_NOT_NEED)
        return
    end

    if name == "extra" then
        local state = self._assetExtrasManager:getState()
        if state == AssetExtrasManager.State.UPDATING or self._assetExtrasManager:isAssetExtraExist() == false then
            -- 检查资源包热更时，发现正在下载资源包的基础包，不做资源包热更检查
			-- 检查资源包热更是，发现资源包的基础包不存在，不做资源包热更检查
            callback(HOT_UPDATE_NOT_NEED)
            print("[ GameAssetManager:checkHotPatchVersion 2 ]")
            return
        end
    end

    if remoteVersion == "check" or Version.compare(remoteVersion, localVersion) == Version.LATEST then
        --检查到有新版本
        local config = RemoteConfig.new()
        config.signal:addOnce(
            function(event)
                if event == "success" then
                    if Version.compare(config:getVersion(), localVersion) == Version.LATEST then
                        --需要更新
                        print("[ GameAssetManager:checkHotPatchVersion 3 ]")
                        local versonData = config:getVersionData(localVersion)
                        if not versonData then
                            print("[ GameAssetManager:checkHotPatchVersion 3-1 no version data ]")
                            callback(HOT_UPDATE_NOT_NEED)
                            return
                        end
                        self._hotpatchVersions[name] = versonData
                        local size  = self._hotpatchVersions[name]:getSize()
                        self._hotpatchVersions[name]:setSize(size / 1024 / 1024)
                        callback(HOT_UPDATE_NEED)
                    else
                        print("[ GameAssetManager:checkHotPatchVersion 4 ]")
                        callback(HOT_UPDATE_NOT_NEED)
                    end
                else
                    print("[ GameAssetManager:checkHotPatchVersion 5 ]")
                    callback(HOT_UPDATE_ERROR)
                end
            end
        )
        config:getConfig(remoteUrl, true, 3)
    else
        print("[ GameAssetManager:checkHotPatchVersion 6 ]")
        callback(HOT_UPDATE_NOT_NEED) 
    end
end

function GameAssetManager:_checkDownloadHotPatch(extraPackageFinish)
    print("[ GameAssetManager:_checkDownloadHotPatch 1 ]")
    if self._hotCheckIndex >= self._hotCheckNum then
		G_WaitingMask:showWaiting(false)
        local sceneName     = G_SceneManager:getRunningSceneName()
        if not self._hotpatchVersions["base"] and not self._hotpatchVersions["extra"] then
            -- 基础包和资源包都不需要更新，走登录的下面过程
            print("[ GameAssetManager:_checkDownloadHotPatch 2 ]")
            if sceneName ~= "login" and extraPackageFinish then
                return
            end
			
			self._hasUpdate = false
			self:downloadExtraAssets()
            self.noUpdateSignal:dispatch("hotpatch_no_update")
            return
        end

        if extraPackageFinish then
            if sceneName ~= "login" then
                -- 整包下完，需要更新，但是不在登录，自动下
                self:downloadHotPatch()
                return
            end

            -- 在登录页，但是有下载弹窗，不处理
            local historyDownload   = G_SceneManager:getRunningScene():getPopupByName("PopupDownload")
            if historyDownload then
                self:downloadHotPatch()
                return
            end
        end

        local versionData   = self._hotpatchVersions["base"]
        print("[ GameAssetManager:_checkDownloadHotPatch ]")
        dump(self._hotpatchVersions["base"],nil,100)
        dump(self._hotpatchVersions["extra"],nil,100)

        local totalSize     = 0
        local versionId     = VERSION_RES
        if versionData then
            totalSize       = versionData:getSize()
            versionId       = versionData:getVersion()
        end

        if self._hotpatchVersions["extra"] then
            totalSize       = totalSize + self._hotpatchVersions["extra"]:getSize()
            versionId       = self._hotpatchVersions["extra"]:getVersion()
        end

        totalSize   = totalSize
        self.hotPathBeginSignal:dispatch("new_version_found",versionId,totalSize,handler(self,self.downloadHotPatch))
	else
		print("-------------show waiting ----------")
		print("-------------show waiting ----------")
		print("-------------show waiting ----------")
		print("-------------show waiting ----------")
		G_WaitingMask:showWaiting(true,99999,nil,true)
    end
end
--
function GameAssetManager:downloadHotPatch()
    print("[ GameAssetManager:downloadHotPatch 1 extraAuto "..tostring(self._extraAudo) .. " ]")
    if not self._extraAuto then
        -- 不是自动下，需要判断是否有基础包更新，如果没有基础包更新，并且只有资源包更新，则不处理，等待玩家手动点击才开始
        if not self._hotpatchVersions["base"] then
            return
        end
    end

    print("[ GameAssetManager:downloadHotPatch 2 ]")

    self._extraAuto     = true
    if self._hotpatchVersions["extra"] then
        self._extraHotPachFinish    = false
        self:_downloadHotPatch("extra")
    elseif self._hotpatchVersions["base"] then
        self:_downloadHotPatch("base")
    else
        assert(false) 
    end

    -- 推送开始检查内更新的事件
    G_NativeAgent:eventCheckversionStart()
end

--
function GameAssetManager:_downloadHotPatch(name)
    local versionData = self._hotpatchVersions[name]
    if versionData then
		self:_initHotPatchMd5(name)
		self:_initHotPatchVerify(name)
        self.signal:dispatch("update_hot_patch_size", "", "", {size = versionData:getSize()})
		local mgr
		local targetPlatform = cc.Application:getInstance():getTargetPlatform()
		local Version = require("yoka.utils.Version")
		local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
		if appVersionNumber > 10219 then
			--大于这个版本才验证
			--mgr = cc.HotPatchManager:create(versionData:getVersion(), versionData:getPath(), "patch_"..name, versionData:getMd5())
			mgr = cc.HotPatchManager:create(versionData:getVersion(), versionData:getPath(), "patch_"..name, "")
		else
			mgr = cc.HotPatchManager:create(versionData:getVersion(), versionData:getPath(), "patch_"..name)
		end
        self._hotpatchManager[name] = mgr
        mgr:retain()
        local listener = cc.EventListenerHotPatchManager:create(mgr, function(event)
            self:onHotpatchEvent(event,name)
        end)
        self._hotpatchListeners[name] = listener
        cc.Director:getInstance():getEventDispatcher():addEventListenerWithFixedPriority(listener, 1)
        mgr:update()
		if name and name == "base" then
			G_TopLevelNode:setDownloadBallVisible(false)
		end
    end
end

--
function GameAssetManager:onHotpatchEvent(event,name)
    local eventCode = event:getEventCode()
    if eventCode == HotPatchManager.EventCode.UPDATE_PROGRESSION then
		self._hotpatchVersions = self._hotpatchVersions or {}
		if not self._hotpatchVersions[name] then
			return
		end
        -- 进度
        -- 进度百分比计算
        local totalSize     = self._hotpatchVersions[name]:getSize() 
        local percent       = event:getPercent()
        local curValue      = percent * totalSize / 100

        --print("[ GameAssetManager:onHotpatchEvent progress 1 totalSize "..totalSize..", curValue "..curValue..", percent "..percent.." ]")
        if name == "extra" then
            self._extraHotPatchPercent  = percent
            if self._hotpatchVersions["base"] then
                totalSize   = totalSize + self._hotpatchVersions["base"]:getSize()
            end
        end

        local newPercent    = 100 * curValue / totalSize

        --print("[ GameAssetManager:onHotpatchEvent progress 2 totalSize "..totalSize..", curValue "..curValue..", percent "..percent.." newPercent "..newPercent.." ]")
        local params        = {message = event:getMessage(),percent = newPercent,name = name}
        self.signal:dispatch("hotpatch", eventCode, event:getAssetId(), params)
    elseif eventCode == HotPatchManager.EventCode.UPDATE_FINISHED then
        -- 推送检查内更新完成事件
        if name == "extra" then
			self._hotpatchVersions = self._hotpatchVersions or {}
            --print("[ GameAssetManager:onHotpatchEvent extra version "..tostring(G_ConfigManager:getExtraVersion()).." ]")
            G_StorageManager:save("patch_extra_version",G_ConfigManager:getExtraVersion())
            self._extraPackageAssetFinish   = true
            self._extraHotPachFinish        = true
            self._extraHotPatchPercent      = 100
            if self._hotpatchVersions["base"] then
                -- 资源包更新完，更新基础包
                self:_downloadHotPatch("base")
            else
                -- 资源包更新完，没有基础包，直接完成更新
                self.signal:dispatch("hotpatch", eventCode, event:getAssetId(),{notReload = true,percent = 100})
				
				G_TopLevelNode:setDownloadBallVisible(false)
            end
            G_SignalManager:dispatch(SignalConst.EVENT_STORY_UPDATE_TOPBAR)
        elseif name == "base" then
            -- 基础包更新完成，直接完成更新
            self.signal:dispatch("hotpatch", eventCode, event:getAssetId())
			G_StorageManager:save("patch_base_version",G_ConfigManager:getResVersion())
        end
        G_NativeAgent:preEvent("70", "更新成功")
		local LangUtils = require("app.utils.LangUtils")
		if LangUtils.isVietnam() then
			--G_NativeAgent:eventCustom("AT_DownloadUpdate_End","完成下载更新资源包")
			G_NativeAgent:eventCustom("AT_DownloadUpdate_End","cdn_update_complete")
		end
    elseif eventCode == HotPatchManager.EventCode.ERROR_UPDATING then
        -- 推送检查内更新失败事件
        local params    = {curlecode = event:getCURLECode(),httpcode = event:getHTTPCode()}
        self.signal:dispatch("hotpatch", eventCode, event:getAssetId(), params)	
	elseif eventCode == HotPatchManager.EventCode.ERROR_DECOMPRESS then
        -- 解压失败
        local params    = {errorCode = event:getCURLECode()}
        self.signal:dispatch("hotpatch", eventCode, event:getCURLECode(), params)
	elseif eventCode == HotPatchManager.EventCode.ERROR_MD5 then
		-- md5校验失败
		local params        = {message = event:getMessage()}
		self.signal:dispatch("hotpatch", eventCode, 0, params)
		self:saveHotPatchMd5(name, event:getMessage(), false)
	elseif eventCode == HotPatchManager.EventCode.CORRECT_MD5 then
		-- md5校验成功
		local params        = {message = event:getMessage()}
		self.signal:dispatch("hotpatch", eventCode, 0, params)
		self:saveHotPatchMd5(name, event:getMessage(), true)
	end
end

function GameAssetManager:_initHotPatchMd5(type)
	self["_hotPatchMd5" .. type]       = {}
	G_StorageManager:save("hot_patch_md5_upload_" .. type, self["_hotPatchMd5" .. type])
end

--是否校验通过
function GameAssetManager:saveHotPatchMd5(type, md5, success)
	self["_hotPatchMd5" .. type].md5  = md5
	self["_hotPatchMd5" .. type].success  = success and 1 or 0
	G_StorageManager:save("hot_patch_md5_upload_" .. type, self["_hotPatchMd5" .. type])
end

--保存版本号 这个版本号需要校验一次
--type:base/extra 
--versionName:1.3.20
function GameAssetManager:_initHotPatchVerify(type)
    local versionName = ""
    if type == "base" then
        versionName = G_ConfigManager:getResVersion()
    else
        versionName = G_ConfigManager:getExtraVersion()
    end
    release_print("GameAssetManager:_initHotPatchVerify")
	local data = {versionName = versionName, isVerified = false}
	G_StorageManager:save("hot_patch_verify_" .. type, data)
end

--校验完成
function GameAssetManager:_saveHotPatchVerify(type, versionName)
    release_print("GameAssetManager:_saveHotPatchVerify")
	local data = {versionName = versionName, isVerified = true}
	G_StorageManager:save("hot_patch_verify_" .. type, data)
end

--当前版本校验过吗
function GameAssetManager:_getIsHotPatchVerify(type, versionName)
    release_print("GameAssetManager:_getIsHotPatchVerify type = " .. versionName)
    release_print("GameAssetManager:_getIsHotPatchVerify versionName = " .. versionName)
	local data = G_StorageManager:load("hot_patch_verify_" .. type)
	if data and data.versionName == versionName then
        release_print("GameAssetManager:_getIsHotPatchVerify data = " .. json.encode(data))
		return data.isVerified
	end
    release_print("GameAssetManager:_getIsHotPatchVerify return false")
	return false
end


--上报md5
function GameAssetManager:uploadHotPatchMd5(type)
	local data = G_StorageManager:load("hot_patch_md5_upload_" .. type)
	--TODO上传
	local uid   = G_UserData:getBase():getId()
	if uid == 0 then
		print("[ GameAssetManager:uploadHotPatchMd5 user not login. ]")
		return
	end
	--local list      = {}
	--list.version    = data.version
	--list.guideId    = history.guideId
	--list.percent    = 100
	--list.finishTime = history.finishTime or G_ServerTime:getTime()
	--list.opGameId   = G_NativeAgent:getOpGameId()           -- 平台（yoka）
	--list.deviceType = G_NativeAgent:getNativeType()         -- ios/android
	--list.deviceId   = G_NativeAgent:getDeviceId()           -- 设备id
	--list.userId     = G_GameAgent:getTopUserId()            -- 账号id
	--list.deviceMode = G_NativeAgent.callStaticFunction("getDeviceModel", nil, "string") or ""         -- 机型
	--list.localStartTime  = history.localStartTime
	--list.localFinishTime = history.localFinishTime
	--list.md5 		= history.md5 or ""
	--G_NativeAgent:eventCustom("AT_Res_Finish","加载资源完成")
	--G_NetworkManager:send(MessageIDConst.ID_C2S_ResDownloadInfoUpload, {res = json.encode(list)})
end

function GameAssetManager:getExtraPatchVersion()
    local extraVersion  = ""
	local extraCode = 0

	local filePath  = cc.FileUtils:getInstance():getWritablePath()
	local codeFile = filePath .. "extra.assets.code"
	print(codeFile)

	local fullPath = self._assetExtrasManager:getStorageFile("extra","extra_code")
	print(fullPath)
    if cc.FileUtils:getInstance():isFileExist(codeFile) then
		print("[ GameAssetManager:getExtraPatchVersion] exist extra.assets.code")
        extraVersion    = cc.FileUtils:getInstance():getStringFromFile(codeFile) or ""
		extraCode = Version.toNumber(extraVersion)
	elseif cc.FileUtils:getInstance():isFileExist(fullPath) then
		print("[ GameAssetManager:getExtraPatchVersion] exist extra_code")
		extraVersion    = cc.FileUtils:getInstance():getStringFromFile(fullPath)
		extraCode = Version.toNumber(extraVersion)
	else
		print("[ GameAssetManager:getExtraPatchVersion] get APP Version")
		local application = cc.Application:getInstance()
		extraCode = Version.toNumber(application:getVersion())
    end
	
	--local basePatchCode = self._assetExtrasManager:getBasePatchVersion()
	--热更版本号和包内版本号 取较大的那个
	local extraPatchCode = self._assetExtrasManager:getExtraPatchVersion()
	extraCode = math.max(extraCode, extraPatchCode)
	
	local strExtraCode = Version.toString(extraCode)

	print("[ GameAssetManager:getExtraPatchVersion] strExtraCode = " .. strExtraCode)
    return strExtraCode
	
	--local extraVersion  = ""

	--local fullPath          = self._assetExtrasManager:getStorageFile("extra","extra_code")
	--print(fullPath)
	--if cc.FileUtils:getInstance():isFileExist(fullPath) then
		--print("[ GameAssetManager:_checkHotPatchVersionExtra 1-1 ]")
		--extraVersion    = cc.FileUtils:getInstance():getStringFromFile(fullPath) or ""
	--end

	--local version   = G_StorageManager:load("patch_extra_version")
	--if version then
		--print("[ GameAssetManager:_checkHotPatchVersionExtra 1-2 ]")
		--extraVersion    = version
	--end
	--return extraVersion
end

-- 获取资源包底包的版本号
function GameAssetManager:getExtraBaseVersion()
	local extraVersion  = ""
	local extraCode = 0

	local filePath  = cc.FileUtils:getInstance():getWritablePath()
	local codeFile = filePath .. "extra.assets.code"
	print(codeFile)
	
	local fullPath = self._assetExtrasManager:getStorageFile("extra","extra_code")
	print(fullPath)
	if cc.FileUtils:getInstance():isFileExist(codeFile) then
		print("[ GameAssetManager:getExtraBaseVersion] exist extra.assets.code")
		extraVersion    = cc.FileUtils:getInstance():getStringFromFile(codeFile) or ""
		extraCode = Version.toNumber(extraVersion)
	elseif cc.FileUtils:getInstance():isFileExist(fullPath) then
		print("[ GameAssetManager:getExtraBaseVersion] exist extra_code")
		extraVersion    = cc.FileUtils:getInstance():getStringFromFile(fullPath)
		extraCode = Version.toNumber(extraVersion)
	else
		print("[ GameAssetManager:getExtraBaseVersion] get APP Version")
		local application = cc.Application:getInstance()
		extraCode = Version.toNumber(application:getVersion())
	end
	
	print("[ GameAssetManager:getExtraBaseVersion] extraCode = " .. extraCode)
	return Version.toString(extraCode)
end

function GameAssetManager:isExtraConfigFinish()
	return self._bFinishGetExtraConfig
end

function GameAssetManager:isGetExtraConfigSuccess()
	return self._getExtraConfigSuccess
end

function GameAssetManager:getSpeedLimit()
	return 8
end

function GameAssetManager:_convertDownloadPath(downloadPath)
	local tempPath = downloadPath
	local firstEightChar = string.sub(downloadPath,1,8)
	if firstEightChar == "https://" then
		local len = string.len(downloadPath)
		tempPath = "http://"..string.sub(downloadPath,9,len)
	end
	
	return tempPath
end

function GameAssetManager:fixResource()
	--移除临时文件
	self._assetExtrasManager:removeDownloadFile()
	--移除热更
	self._assetExtrasManager:removePatches()
	
	local fileUtil = cc.FileUtils:getInstance()
	local writablePath  = fileUtil:getWritablePath()

	local extraCopyResult = writablePath .. "extraCopy"
	if fileUtil:isFileExist(extraCopyResult) then
		fileUtil:removeFile(extraCopyResult)
	end
	local assetsPath = writablePath .. "assets/"
	fileUtil:removeDirectory(assetsPath)
	
	local extraAssets = writablePath .. "extra.assets"
	if fileUtil:isFileExist(extraAssets) then
		fileUtil:removeFile(extraAssets)
	end
	
	local temp1 = writablePath .. "patch_base.dl"
	if fileUtil:isFileExist(temp1) then
		fileUtil:removeFile(temp1)
	end
	
	local temp2 = writablePath .. "patch_extra.dl"
	if fileUtil:isFileExist(temp2) then
		fileUtil:removeFile(temp2)
	end
	
	local temp3 = writablePath .. "extra.assets.dl"
	if fileUtil:isFileExist(temp3) then
		fileUtil:removeFile(temp3)
	end
    
    local temp4 = writablePath .. "userdata/hot_patch_verify_base"
    if fileUtil:isFileExist(temp4) then
        fileUtil:removeFile(temp4)
    end
    
    local temp5 = writablePath .. "userdata/hot_patch_verify_extra"
    if fileUtil:isFileExist(temp5) then
        fileUtil:removeFile(temp5)
    end
	
	local targetPlatform = cc.Application:getInstance():getTargetPlatform()
	local Version = require("yoka.utils.Version")
	local appVersionNumber = Version.toNumber(G_NativeAgent:getAppVersion())
	if appVersionNumber > 10118 then
		if targetPlatform == cc.PLATFORM_OS_ANDROID then
			G_NativeAgent:restartApp()
			return
		end
	end
	
	G_Prompt:showTip(Lang.get("lang_delay_exit"))
	local scheduler = require("cocos.framework.scheduler")
	scheduler.performWithDelayGlobal(function()		
		G_GameAgent:exitGame()
	end, 1)
end

function GameAssetManager:removeTempFile()
    local fileUtil = cc.FileUtils:getInstance()
    local writablePath  = fileUtil:getWritablePath()

    local temp1 = writablePath .. "patch_base.dl"
    if fileUtil:isFileExist(temp1) then
        fileUtil:removeFile(temp1)
    end

    local temp2 = writablePath .. "patch_extra.dl"
    if fileUtil:isFileExist(temp2) then
        fileUtil:removeFile(temp2)
    end

    local temp3 = writablePath .. "patch_base.assets.tmp"
    if fileUtil:isFileExist(temp3) then
        fileUtil:removeFile(temp3)
    end

    local temp4 = writablePath .. "patch_extra.assets.tmp"
    if fileUtil:isFileExist(temp4) then
        fileUtil:removeFile(temp4)
    end
    
    local temp4 = writablePath .. "userdata/hot_patch_verify_base"
    if fileUtil:isFileExist(temp4) then
        fileUtil:removeFile(temp4)
    end

    local temp5 = writablePath .. "userdata/hot_patch_verify_extra"
    if fileUtil:isFileExist(temp5) then
        fileUtil:removeFile(temp5)
    end
end

function GameAssetManager:removePatches()
    print("GameAssetManager:removePatches()")
    --移除临时文件
    self._assetExtrasManager:removeDownloadFile()
    --移除热更
    self._assetExtrasManager:removePatches()

    local fileUtil = cc.FileUtils:getInstance()
    local writablePath  = fileUtil:getWritablePath()

    local temp1 = writablePath .. "patch_base.dl"
    if fileUtil:isFileExist(temp1) then
        fileUtil:removeFile(temp1)
    end

    local temp2 = writablePath .. "patch_extra.dl"
    if fileUtil:isFileExist(temp2) then
        fileUtil:removeFile(temp2)
    end
    
    local temp4 = writablePath .. "userdata/hot_patch_verify_base"
    if fileUtil:isFileExist(temp4) then
        fileUtil:removeFile(temp4)
    end

    local temp5 = writablePath .. "userdata/hot_patch_verify_extra"
    if fileUtil:isFileExist(temp5) then
        fileUtil:removeFile(temp5)
    end
    
    print("G_GameAssetManager:removePatches() VERSION_RES 1111 = " .. VERSION_RES)
    G_GameAgent:reloadModule()
    local application = cc.Application:getInstance()
    VERSION_RES = application:getVersion()
    print("G_GameAssetManager:removePatches() VERSION_RES 2222 = " .. VERSION_RES)
end

function GameAssetManager:verifyPatchBase()
    if OFFLINE_MODE or not G_ConfigManager:isVerifyPatch() then
        return true
    end
    release_print("GameAssetManager:verifyPatchBase()")
	local isVerified = G_GameAssetManager:_getIsHotPatchVerify("base", VERSION_RES)
	if not isVerified then
		local success = self:verifyPatch("base")
		if success then
			self:_saveHotPatchVerify("base", VERSION_RES)
			return true
		else
			return false
		end
	end
	return true
end

function GameAssetManager:verifyPatchExtra()
    if OFFLINE_MODE or not G_ConfigManager:isVerifyPatch() then
        return true
    end
    release_print("GameAssetManager:verifyPatchExtra()")
	local extraPathcVersion = self:getExtraPatchVersion()
	local isVerified = G_GameAssetManager:_getIsHotPatchVerify("extra", extraPathcVersion)
	if not isVerified then
		local success = self:verifyPatch("extra")
		if success then
			self:_saveHotPatchVerify("extra", extraPathcVersion)
			return true
		else
			return false
		end
	end 
	return true
end

function GameAssetManager:verifyPatch(type)
	local fileUtils = cc.FileUtils:getInstance()
	local writablePath = fileUtils:getWritablePath()
	local filePatch = writablePath .. "patch_" .. type .. "/updateMd5_" .. type
	if fileUtils:isFileExist(filePatch) then
		local jsonString = fileUtils:getStringFromFile(filePatch)
		local list = json.decode(jsonString)
        
		for filePath, md5str in pairs(list) do
			local releativePath = self:getRelativePath(filePath)
			local data = fileUtils:getDataFromFile(releativePath)
			if md5.sum(data) ~= md5str then
				return false
			end
		end
		return true
	end
    
    --patch_base_code
    --updateMd5_base
    local codeFile = writablePath .. "patch_" .. type .. "/patch_" .. type .. "_code"
    if fileUtils:isFileExist(codeFile) then
        return false
    end
    
    return true
end

function GameAssetManager:getRelativePath(filePath)
	local i = string.find(filePath, "src/")
	if i == 1 then
		local path = string.sub(filePath, i + 4)
		return path
	end
	local i = string.find(filePath, "res/")
	if i == 1 then
		local path = string.sub(filePath, i + 4)
		return path
	end
	return filePath
end

function GameAssetManager:setDecompressInstall(assetId)
    self._install[assetId] = true
end

function GameAssetManager:getDecompressInstall(assetId)
    return self._install[assetId]
end

function GameAssetManager:setDecompressUpdateState(assetId,percent)
    self._updateState[assetId] = percent
end

function GameAssetManager:getDecompressUpdateState(assetId)
    return self._updateState[assetId]
end

return GameAssetManager
