
local ServerConst = require("app.const.ServerConst")
local ServerListManager = class("ServerListManager")
local scheduler = require("cocos.framework.scheduler")
local PrioritySignal = require("yoka.event.PrioritySignal")
local ServerData = require("app.data.ServerData")
local ServerGroupData = require("app.data.ServerGroupData")
local LangUtils = require("app.utils.LangUtils")


-- https://zh.wikipedia.org/wiki/ISO_4217
-- 国际版，商店货币地区，对应的服务器地区
local MONEY_AREA = {
	["CN"] 	= "HMT",			-- 中国，国际版归属港澳台地区
	["CNY"] = "HMT",			-- 中国，国际版归属港澳台地区
	["TWD"] = "HMT",			-- 中国台湾，归属港澳台地区
	["HKD"] = "HMT",			-- 中国香港，归属港澳台地区
	["MOP"] = "HMT",			-- 中国澳门，归属港澳台地区
	["MYR"] = "SEA",			-- 马来西亚，归属东南亚地区
	["VND"] = "VIE",			-- 越南，归属越南地区
	["JPY"] = "JPN",			-- 日本，归属日本地区
	["SGD"] = "SEA",			-- 新加坡，归属东南亚地区
	["KRW"] = "KOR",			-- 韩国，归属韩国地区
	["IDR"] = "SEA",			-- 印尼，归属东南亚地区
	["THB"] = "SEA",			-- 泰国，归属东南亚地区
	["PHP"] = "SEA",			-- 菲律宾，归属东南亚地区
}

-- 国际版语言对应的服务器地区
local LANG_AREA = {
	["zh"] 	= "HMT",			-- 简体中文，国际版归属港澳台地区
	["tw"] 	= "HMT",			-- 繁体中文，归属港澳台地区	
	["vi"] 	= "VIE",			-- 越南语，归属越南地区
	["ja"]  = "JPN",			-- 日语，归属日本地区
	["ko"] 	= "KOR",			-- 韩语，归属韩国地区
	["th"] 	= "SEA",			-- 泰语，归属东南亚地区
	["id"] = "SEA",				-- 印尼语，归属东南亚地区
	["in"] = "SEA",				-- 印尼语，归属东南亚地区
	["tl"] 	= "SEA",			-- 菲律宾语，归属东南亚地区
	["ms"] 	= "SEA",			-- 马来西亚语，归属东南亚地区
}

local DEFAULT_AREA = "G" 		-- 全球服地区

local AREA_ORDER = {
	["G"] 		= 1,
	["HMT"] 	= 2,
	["JPN"] 	= 3,
	["KOR"] 	= 4,
	["SEA"] 	= 5,
	["VIE"] 	= 6,
}

-- =============================================================================
-- [OFFLINE] BATCH_2 / Plan 4 : daftar 31 server lokal dari G_OfflineDB
--   SEA-1..15  -> "SEA-x"                      (area "SEA")
--   SEA-16..30 -> "SEA-x [Fantasy]"            (area "FANTASY", fantasyserver = 1)
--   DEV-31     -> "DEV-31 [God/Observatory]"   (area "DEV")
-- Server dormant (belum ada akun) tampil status "Baru" (SERVER_STATUS_NEW),
-- server aktif tampil "Normal". Tidak ada HTTP ke sea-eagle.monkeykingaoh.com.
-- =============================================================================
ServerListManager.OFFLINE_AREA_SEA = "SEA"
ServerListManager.OFFLINE_AREA_FANTASY = "FANTASY"
ServerListManager.OFFLINE_AREA_DEV = "DEV"

local OFFLINE_AREA_BY_GROUP = {
	normal = ServerListManager.OFFLINE_AREA_SEA,
	fantasy = ServerListManager.OFFLINE_AREA_FANTASY,
	dev = ServerListManager.OFFLINE_AREA_DEV,
	test_normal = ServerListManager.OFFLINE_AREA_DEV,
	test_fantasy = ServerListManager.OFFLINE_AREA_DEV,
}

local OFFLINE_AREA_ORDER = {
	SEA = 1,
	FANTASY = 2,
	DEV = 3,
}

-- Nama tampil server offline (dipakai juga oleh popup Ganti Akun)
function ServerListManager.getOfflineServerName(sid)
	if not G_OfflineDB then
		return "S" .. tostring(sid)
	end
	if G_OfflineDB:isDevServer(sid) then
		return "DEV-" .. sid .. " [God/Observatory]"
	elseif sid == G_OfflineDB.TEST_NORMAL_SERVER_ID then
		return "TEST-" .. sid .. " [Endgame Normal]"
	elseif sid == G_OfflineDB.TEST_FANTASY_SERVER_ID then
		return "TEST-" .. sid .. " [Endgame Fantasy]"
	elseif sid >= G_OfflineDB.FANTASY_FIRST and sid <= G_OfflineDB.FANTASY_LAST then
		return "SEA-" .. sid .. " [Fantasy]"
	end
	return "SEA-" .. sid
end

-- info = entri meta OfflineDB:getServerInfo(sid)
function ServerListManager.makeOfflineServerProps(info)
	local sid = info.id
	local active = info.is_initialized == true
	local openTime = active and (info.open_time or 0) or 0
	return {
		name = ServerListManager.getOfflineServerName(sid),
		status = active and ServerConst.SERVER_STATUS_NORMAL or ServerConst.SERVER_STATUS_NEW,
		server = sid,
		opentime = tostring(openTime),
		hide = false,
		new = not active,
		closeregist = ServerConst.SERVER_OPEN_REGIST,
		priority = sid,
		showTime = false,
		showNew = not active,
		area = OFFLINE_AREA_BY_GROUP[info.group] or ServerListManager.OFFLINE_AREA_SEA,
		fantasyserver = info.is_fantasy and 1 or 0,
	}
end

function ServerListManager:_buildOfflineServerList()
	local list = {}
	if G_OfflineDB then
		for _, info in ipairs(G_OfflineDB:getServerList()) do
			table.insert(list, ServerData.new(ServerListManager.makeOfflineServerProps(info)))
		end
	end
	self._serverTime = os.time()
	self._list = list
	self._group = {}
	self._lastRemoteTime = timer:gets()
	print("[OFFLINE] ServerListManager: " .. #list .. " server lokal")
end

-- Rekomendasi (maks. 4 ditampilkan oleh ServerListDataHelper):
-- server terakhir -> server aktif -> SEA-1, SEA-16, DEV-31
function ServerListManager:_getOfflineRecommendList()
	local ret, seen = {}, {}
	local function add(sid)
		local server = self:getServerById(sid)
		if server and not seen[sid] then
			seen[sid] = true
			table.insert(ret, server)
		end
	end
	if G_OfflineDB then
		add(G_OfflineDB:getLastServerId())
		for _, info in ipairs(G_OfflineDB:getServerList()) do
			if info.is_initialized then
				add(info.id)
			end
		end
		add(G_OfflineDB.NORMAL_FIRST)
		add(G_OfflineDB.FANTASY_FIRST)
		add(G_OfflineDB.DEV_SERVER_ID)
	end
	return ret
end

--
function ServerListManager:ctor()
    self._inited = false
    self._useTestList = false
    self._lastRemoteTime = 0
    self._lastRequestTime = 0
    self._lastRandServer = nil
    self._list = {}
    self._group = {}
    self.signal = PrioritySignal.new("string")
	
	self._serverTime = os.time()
end

--
function ServerListManager:clear()
    self:stopAutoRequest()
end

--
function ServerListManager:reset()
end

function ServerListManager:clearLastRemoteTime()
    self._lastRemoteTime    = 0
    self._lastRequestTime   = 0
end

function ServerListManager:getServerTime()
	if OFFLINE_MODE then
		return os.time()
	end
	return self._serverTime
end

--
function ServerListManager:isCheckUpdate()
	-- [OFFLINE] daftar lokal murah dibangun ulang -> selalu segar (status dormant/aktif terbaru)
	if OFFLINE_MODE then
		return true
	end
	print("ServerListManager:isCheckUpdate 111")
    local time = G_ConfigManager:getServerCacheTime() or 60
    if self._lastRemoteTime == 0 or (timer:gets() - self._lastRemoteTime) > time or #self._list == 0 then
        print("ServerListManager:isCheckUpdate 222")
		return true
    end
	
	print("ServerListManager:isCheckUpdate 333")
    return false
end

--
function ServerListManager:checkUpdateList()
	-- [OFFLINE] tanpa HTTP: bangun 31 server dari G_OfflineDB lalu "success"
	-- (sinkron, sama seperti cabang non-remote asli di bawah)
	if OFFLINE_MODE then
		self:_buildOfflineServerList()
		self.signal:dispatch("success")
		return
	end
	print("ServerListManager:checkUpdateList 111")
    local remoteServer = G_ConfigManager:isRemoteServer()
    if remoteServer then
		if self._lastRemoteTime == 0 then
			self._lastRemoteTime = timer:gets()
		end
		print("ServerListManager:checkUpdateList 222")
        self:_getRemoteServerList()
    else
		print("ServerListManager:checkUpdateList 333")
        local ret = {}
        local list_servers = G_ConfigManager:getListServer()
        if list_servers ~= nil and list_servers ~= "" then
            local list = json.decode(list_servers)
            for k, v in pairs(list) do
                local server = ServerData.new(v)
                table.insert(ret, server)
            end
        end
        self:setServerList(ret)
        self.signal:dispatch("success")
    end
end

--
function ServerListManager:setServerList(list)
    --[[local list_servers = G_ConfigManager:getListServer()
    if list_servers ~= nil and list_servers ~= "" then
        local list = json.decode(list_servers)
        for k,v in pairs(list) do
            ret[v.id] = v
        end
    end]]
	
	local temp = {}
	for i, v in ipairs(list) do
		if v:getStatus() ~= ServerConst.SERVER_STATUS_CONFIGURED then
			table.insert(temp,v)
		end
	end
	list = temp
	
    local openTime = 0
    local recordIndex = 0
    for i = 1, #list do
        local localOpenTime = tonumber(list[i]:getOpentime())
        if localOpenTime > openTime then
            openTime = localOpenTime
            recordIndex = i
        end
    end
    if list[recordIndex] then
        list[recordIndex]:setNew(true)
    end
    self._list = list
end

function ServerListManager:getServerGroup()
    return self._group
end

--
function ServerListManager:_setOpenTimeRankForList(list)
    local sortFunc = function(a, b)
        return checkint(a:getOpentime()) > checkint(b:getOpentime())
    end
    table.sort(list, sortFunc)
end

--
function ServerListManager:_getAddServerList()
    local ret = {}

    local addServerList = G_ConfigManager:getAddServer()
    if addServerList ~= nil and addServerList ~= "" then
        local list = json.decode(addServerList)
        for k, v in pairs(list) do
            local server = ServerData.new(v)
            ret[v.server] = server
        end
    end

    return ret
end

--
function ServerListManager:_getRemoteServerList(autoRequest)
    local send = function(ip, domain)
        local url = SERVERLIST_URL_TEMPLATE
        url = string.gsub(url, "#domain#", ip)
        url = string.gsub(url, "#userId#", tostring(G_NativeAgent:getDeviceId()))
        url = string.gsub(url, "#gameId#", tostring(G_NativeAgent:getGameId()))
        if G_NativeAgent:isHarmonyNext() then
            url = string.gsub(url, "#gameOpId#", "1002")
        else
            url = string.gsub(url, "#gameOpId#", tostring(G_NativeAgent:getOpGameId()))
        end
        url = string.gsub(url, "#opId#", tostring(G_NativeAgent:getOpId()))
        url = string.gsub(url, "#time#", os.time())

        crashPrint("get server list: " .. tostring(url))

        local xhr = cc.XMLHttpRequest:new()
        xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
        --xhr:setRequestHeader("Accept-Encoding", "gzip")
        --xhr:setRequestHeader("Host", domain)
        xhr:open("POST", url)

        local function onReadyStateChange()
            local e = "fail"
			print("xhr.readyState "..tostring(xhr.readyState)..", xhr.status "..tostring(xhr.status))
            if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
                local ret = json.decode(xhr.response)
				--print("xhr.response is "..tostring(xhr.response))
				--dump(ret,nil,100)
                if ret and ret.status == 1 then
                    local list = {}
                    local group = {}
					
					self._serverTime = ret.tm

                    local addServerList = self:_getAddServerList()
                    for k, v in pairs(addServerList) do
                        if v:isHide() == false then
                            table.insert(list, v)
                        end
                    end

                    if ret.data and #ret.data > 0 then
                        for i = 1, #ret.data do
                            local info = ret.data[i]
							if CONFIG_SERVER_FILTER and CONFIG_SERVER_FILTER ~= {} then
								if CONFIG_SERVER_FILTER["s" .. info.server] == 1 then
									if addServerList[info.server] == nil then
										local server = ServerData.new(info)
										table.insert(list, server)
									end
								end
							else
								if addServerList[info.server] == nil then
									local server = ServerData.new(info)
									table.insert(list, server)
								end
							end
                        end
                    end
                    if ret.group and #ret.group > 0 then
                        for i = 1, #ret.group do
                            local info = ret.group[i]
                            local serverGroup = ServerGroupData.new(info)
                            table.insert(group, serverGroup)
                        end
                    end

                    --对没有lock的服务器列表进行开服时间排序， 赋值给openTimeRank
                    self:_setOpenTimeRankForList(list)
                    self:setServerList(list)
                    self._group = group
                    e = "success"
                end
            end
            xhr:unregisterScriptHandler()

            self.signal:dispatch(e)
            if not self._needNotifyRefresh then
                -- 没启动刷新定时器，开启定时器
                self:startAutoRequest()
            else
                G_SignalManager:dispatch(SignalConst.EVENT_REFRESH_SERVER_LIST)
            end
        end

        xhr:registerScriptHandler(onReadyStateChange)
        xhr:send()
		
		if not autoRequest then
			self._lastRequestTime = timer:gets()
		end
    end

    -- 延迟请求
    local t = 0.5
    if (timer:gets() - self._lastRequestTime) > 0.5 then
        t = 0
    end
	
    scheduler.performWithDelayGlobal(
        function()
            -- 获取服务器列表
            send(SERVERLIST_URL)
        end,
        t
    )
end

--
function ServerListManager:getList(showAll,showState4,showAllWill)
	local ret = {}

	for i, v in ipairs(self._list) do
		if showAll then
			ret[#ret + 1] = v
		else
			if v:isServerOpen() then
				ret[#ret + 1] = v
			elseif v:isTodayWillOpen() then
				-- 今天即将开服
				ret[#ret + 1] = v
			elseif showState4 and v:isServerState4() then
				-- 维护
				ret[#ret + 1] = v
			elseif v:isServerConfiged() then
				-- 已配服
				ret[#ret + 1] = v
			elseif v:isServerGreyTest() then
				-- 灰度测试
				ret[#ret + 1] = v
			end
		end

	end

	if showAllWill and #ret <= 0 then
		-- 如果没有已开服，也没有当天即将开启的服务器，显示全部即将开启的（可能是2天，3天以后）
		for i, v in ipairs(self._list) do
			if v:isServerWillOpen() then
				ret[#ret + 1] = v
			end
		end
	end

	return ret
end

--
function ServerListManager:getServerById(serverId)
    for i, server in ipairs(self._list) do
        if tostring(server:getServer()) == tostring(serverId) then
            return server
        end
    end

    return nil
end

--
function ServerListManager:getFirstServer()
	if OFFLINE_MODE then
		if #self._list == 0 then
			self:_buildOfflineServerList()
		end
		local lastId = G_OfflineDB and G_OfflineDB:getLastServerId() or 1
		return self:getServerById(lastId) or self._list[1]
	end
	local recommendList = self:getRecommendServerList()
	if not recommendList then
        local latestOpenServer = self:getLatestOpenServer()
		return latestOpenServer
	end
	
	return recommendList[1]
end

-- 排序：（今日开服的）
-- 1.优先级，2.id
function ServerListManager:sortTodayOpenList(a,b)
	if a and b then
		local priorityA = a:getPriority()
		local priorityB = b:getPriority()
		if priorityA ~= priorityB then
			return priorityA < priorityB
		end

		return a:getServer() > b:getServer()
	end

	return false
end

-- 排序：（非今日开服的）
-- 1.按时间，2.按优先级，2按id
function ServerListManager:sortOpenList(a,b)
	if a and b then
		local openTimeA = a:getOpentime()
		local openTimeB = b:getOpentime()
		if openTimeA ~= openTimeB then
			return openTimeA > openTimeB
		end
		
		local priorityA = a:getPriority()
		local priorityB = b:getPriority()
		if priorityA ~= priorityB then
			return priorityA < priorityB
		end
		
		return a:getServer() > b:getServer()
	end
	
	return false
end

-- 排序
-- 1.按时间从大到小，2.按id
function ServerListManager:sortList1(a,b)
	if a and b then
		local openTimeA = a:getOpentime()
		local openTimeB = b:getOpentime()
		if openTimeA ~= openTimeB then
			return openTimeA > openTimeB
		end

		return a:getServer() > b:getServer()
	end

	return false
end

-- 排序
-- 1.按时间从小到大，2.按id
function ServerListManager:sortList2(a,b)
	if a and b then
		local openTimeA = a:getOpentime()
		local openTimeB = b:getOpentime()
		if openTimeA ~= openTimeB then
			return openTimeA < openTimeB
		end

		return a:getServer() < b:getServer()
	end

	return false
end

--推荐幻想服
function ServerListManager:getFantasyServer()
	--local list = self:getList(false,true,true)
	print("ServerListManager:getRecommendServerList")
	local list = self:getAreaServerList(self._list)
	--dump(list,nil,100)
	local recommendList = {}
	if list and #list > 0 then
		local openList = {}         -- 已经开启列表
		local todayOpenList = {} 	-- 今日开启列表
		local willOpenList = {}     -- 即将开启列表
		local closeList = {}        -- 已关闭注册列表
		local state4List = {} 		-- 维护列表

		for i, server in ipairs(list) do
			
			if server:getFantasyserver() > 0 then
				
				local willOpen = server:isServerWillOpen()
				local isCloseRegist = server:isServerCloseRegist()
				if isCloseRegist then

				else
					if willOpen then
						table.insert(willOpenList,server)
					elseif server:isTodayOpen() then
						table.insert(todayOpenList,server)
					elseif server:isServerOpen() then
						table.insert(openList,server)
					end
				end
			end
		end

		if #todayOpenList > 0 then
			-- 有今日开服的
			table.sort(todayOpenList,handler(self,self.sortTodayOpenList))
			recommendList = todayOpenList
			--return todayOpenList
		elseif #openList > 0 then
			-- 有开服的，但是不是今日开服的
			table.sort(openList,handler(self,self.sortOpenList))
			--return openList
			recommendList = openList
		elseif #willOpenList > 0 then
			-- 没有注册和关闭注册的
			table.sort(willOpenList,handler(self,self.sortList2))
			local temps = {}
			while true do
				if #willOpenList > 0 then
					local randomIndex = math.random(1,#willOpenList)
					local server = willOpenList[randomIndex]
					table.insert(temps,server)
					table.remove(willOpenList,randomIndex)
				else
					break
				end
			end

			--return temps
			recommendList = temps
		end
	end

	if #recommendList > 0 then
		local LangUtils = require("app.utils.LangUtils")
		if LangUtils.isEastAsian() then
			local ServerListDataHelper = require("app.scene.view.login.ServerListDataHelper")
			local myArea = G_ServerListManager:getArea() 		-- 我的地区
			local formatServerList = ServerListDataHelper.formatServerList(recommendList,myArea)
			return formatServerList
		end

		return recommendList[1]
	end

	return nil
end



-- 获得推荐列表
function ServerListManager:getRecommendServerList()
	if OFFLINE_MODE then
		local list = self:_getOfflineRecommendList()
		return #list > 0 and list or nil
	end
    --local list = self:getList(false,true,true)
	print("ServerListManager:getRecommendServerList")
	local list = self:getAreaServerList(self._list)
	--dump(list,nil,100)
    if list and #list > 0 then
        local openList = {}         -- 已经开启列表
		local todayOpenList = {} 	-- 今日开启列表
        local willOpenList = {}     -- 即将开启列表
        local closeList = {}        -- 已关闭注册列表
		local state4List = {} 		-- 维护列表

        for i, server in ipairs(list) do
			local willOpen = server:isServerWillOpen() 
			local isCloseRegist = server:isServerCloseRegist()
			
			--print("Server:"..i..", willOpen "..tostring(willOpen)..", isCloseRegist "..tostring(isCloseRegist)..", state4 "..tostring(state4)..", isOpen "..tostring(server:isServerOpen()))

            if isCloseRegist then

            else
                if willOpen then
                    table.insert(willOpenList,server)
				elseif server:isTodayOpen() then
					table.insert(todayOpenList,server)
                elseif server:isServerOpen() then
                    table.insert(openList,server)
                end
            end
		end
		
		if #todayOpenList > 0 then
			-- 有今日开服的
			table.sort(todayOpenList,handler(self,self.sortTodayOpenList))
			return todayOpenList
		elseif #openList > 0 then
			-- 有开服的，但是不是今日开服的	
			table.sort(openList,handler(self,self.sortOpenList))
			return openList
		elseif #willOpenList > 0 then
			-- 没有注册和关闭注册的
			table.sort(willOpenList,handler(self,self.sortList2))
			local temps = {}
			while true do
				if #willOpenList > 0 then
					local randomIndex = math.random(1,#willOpenList)
					local server = willOpenList[randomIndex]
					table.insert(temps,server)
					table.remove(willOpenList,randomIndex)
				else
					break
				end
			end

			return temps
		end
    end

    return nil
end

-- 获取最近开服的服务器（推荐服是空的情况，才使用，用于没有推荐服，并且有开服的情况，登录页显示）
function ServerListManager:getLatestOpenServer()
    local list = self:getList()
    if list and #list > 0 then
        local openList = {}
        for index, server in ipairs(list) do
            if server:isServerOpen() then
                table.insert(openList,server)
            end
        end

        if #openList > 0 then
            table.sort(openList,handler(self,self.sortOpenList))
            return openList[1]
        end
    end

    return nil
end

--
function ServerListManager:getLastServer()
	if OFFLINE_MODE and G_OfflineDB then
		if #self._list == 0 then
			self:_buildOfflineServerList()
		end
		return self:getServerById(G_OfflineDB:getLastServerId())
	end
    local serverInfo = G_StorageManager:load("server")
    if serverInfo then
        return self:getServerById(serverInfo.lastServerId)
    else
        return nil
    end
end

function ServerListManager:setLastServerId(sid)
	if OFFLINE_MODE and G_OfflineDB then
		local id = tonumber(sid)
		if id and G_OfflineDB:isValidServerId(id) then
			G_OfflineDB:setLastServerId(id)
		end
	end
    G_StorageManager:save("server", {lastServerId = sid})
end

function ServerListManager:stopAutoRequest()
	if self._autoRequest then
		scheduler.unscheduleGlobal(self._autoRequest)
		self._autoRequest = nil
	end
	
	self._needNotifyRefresh = false
end

function ServerListManager:startAutoRequest()
	print("[ ServerListManager:startAutoRequest ]")
    self:stopAutoRequest()

	self._autoRequest = scheduler.scheduleGlobal(handler(self,self._updateAutoRequest),ServerConst.REFRESH_INTERVAL)
end

function ServerListManager:_updateAutoRequest(dt)
    --print("[ ServerListManager:_updateAutoRequest dt "..dt.." ]")
	--self._lastRequestTime = 0
	--self._needNotifyRefresh = true
	
    --local runningSceneName = G_SceneManager:getRunningSceneName()
    --if runningSceneName == "login" then
        --print("[ under login request server list ]")
        ---- 处于登录页，每30秒，自动刷新下服务器列表
        --self:_getRemoteServerList(true)
    --else
        --print("[ not under login, not request server list ]")
    --end
end

--

-- 检查是否有开启的服务器，（状态1，2，3，4都算）
function ServerListManager:_checkAllServerOpen(serverList)
	for i, v in ipairs(serverList) do
		if v:getStatus() <= ServerConst.SERVER_STATUS_MAINTENANCE then
			return true
		end
	end
	
	return false
end

-- 获取尚未关闭注册的服务器
function ServerListManager:_getAllRegistServerList(serverList)
	local list = {}
	
	for i, v in ipairs(serverList) do
		local isCloseRegist = v:isServerCloseRegist()		
		if not isCloseRegist then
			table.insert(list,v)
		end
	end
	
	return list
end

-- 获取今天尚未关闭注册的服务器
function ServerListManager:_getTodayRegistServerList(serverList)
	local list = {}
	
	for i, v in ipairs(serverList) do
		local isCloseRegist = v:isServerCloseRegist()
		if not isCloseRegist then
			if v:isTodayOpen() then
				table.insert(list,v)
			end
		end
	end
	
	return list
end

-- 获得地区服务器列表
-- 国内服，直接返回
-- 国际服，优先返回地区所在服务器列表，如果没有地区服务器列表，返回全球服列表
function ServerListManager:getAreaServerList(serverList)
	if LangUtils.isChinese() then
		return serverList
	end
	
	-- 判断是否有开启的服务器，如果没有返回即将开启的服务器
	if not self:_checkAllServerOpen(serverList) then
		-- 没有已开启的服务器，返回即将开启的
		return serverList
	end
	
	-- 判断是否全部服务器都关闭注册，如果有尚未关闭注册的，返回这部分
	local registList = self:_getAllRegistServerList(serverList)
	if #registList <= 0 then
		return serverList
	end
	
	local area = self:getArea()
	
	print("ServerListManager:getAreaServerList area "..area)
	
	-- 获取今天开启的服务器列表（尚未关闭注册）
	local todayOpenList = self:_getTodayRegistServerList(serverList)
	if #todayOpenList > 0 then
		local areaList = {} 			-- 地区列表
		for i, v in ipairs(todayOpenList or {}) do
			local area = v:getArea()
			areaList[area] = areaList[area] or {}
			table.insert(areaList[area],v)
		end

		-- 先判断是否有当前地区服
		if areaList[area] and #areaList[area] > 0 then
			return areaList[area]
		else
			-- 判断是否有全球服
			if areaList[DEFAULT_AREA] and #areaList[DEFAULT_AREA] > 0 then
				return areaList[DEFAULT_AREA]
			end
		end
	end
	
	return serverList
end

function ServerListManager:_formatServerList(checkList)
	local ret = {}

	for i, v in ipairs(checkList) do
		if v:isServerOpen() then
			ret[#ret + 1] = v
		elseif v:isTodayWillOpen() then
			-- 今天即将开服
			ret[#ret + 1] = v
		elseif v:isServerState4() then
			-- 维护
			ret[#ret + 1] = v
		elseif v:isServerConfiged() then
			-- 已配服
			ret[#ret + 1] = v
		elseif v:isServerGreyTest() then
			-- 灰度测试
			ret[#ret + 1] = v
		end

	end

	if #ret <= 0 then
		-- 如果没有已开服，也没有当天即将开启的服务器，显示全部即将开启的（可能是2天，3天以后）
		for i, v in ipairs(checkList) do
			if v:isServerWillOpen() then
				ret[#ret + 1] = v
			end
		end
	end
	
	return ret
end

-- 获取玩家所在地区
-- 1. 优先获取google商店的地区，2.去语言所在地区
function ServerListManager:getArea()
	if OFFLINE_MODE then
		return ServerListManager.OFFLINE_AREA_SEA
	end
	print("ServerListManager:getArea 111")
	local shopDetail = G_GameAgent:getShopDetail()
	
	-- 有google商店配置的，取商店配置作为地区的判断条件
	if shopDetail and shopDetail[1] then
		local currency = shopDetail[1].currencyCode
		if MONEY_AREA[currency] then
			print("ServerListManager:getArea 222 "..MONEY_AREA[currency])
			return MONEY_AREA[currency]
		end
		
		print("ServerListManager:getArea 333 "..DEFAULT_AREA)
		return DEFAULT_AREA
	end
	
	-- 没有取到商店配置的
	local app = cc.Application:getInstance()
	if app["getCurrentLanguageScript"] then
		local languageScript_ = app:getCurrentLanguageScript() --zh-Hans
		local array = string.split(languageScript_, "-")
		local language = array[1]
		if LANG_AREA[language] then
			print("ServerListManager:getArea 444 "..LANG_AREA[language])
			return LANG_AREA[language]
		end
	end
	
	print("ServerListManager:getArea 555 "..DEFAULT_AREA)
	-- 默认全球服
	return DEFAULT_AREA
end

function ServerListManager:getAreaOrder(area)
	if OFFLINE_MODE and OFFLINE_AREA_ORDER[area] then
		return OFFLINE_AREA_ORDER[area]
	end
	if AREA_ORDER[area] then
		return AREA_ORDER[area]
	end
	
	return 0
end

return ServerListManager
