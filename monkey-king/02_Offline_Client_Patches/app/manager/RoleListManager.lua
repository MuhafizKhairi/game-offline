local RoleListManager = class("RoleListManager")
local scheduler = require("cocos.framework.scheduler")
local PrioritySignal = require("yoka.event.PrioritySignal")
local ServerListRoleUnitData = require("app.data.ServerListRoleUnitData")
local LangUtils = require("app.utils.LangUtils")

--
function RoleListManager:ctor()
    self._lastRemoteTime = 0
    self._lastRequestTime = 0
    self._list = {}
    self._uuid = nil
	
	self._fantasyData = nil
	
	self._playerBackUnvalid = false
    self.signal = PrioritySignal.new("RoleListManager")
end

-- =============================================================================
-- [OFFLINE] BATCH_2 / Plan 4 : daftar karakter dari G_OfflineDB (tanpa HTTP ROLELIST_URL)
--   * getList()                -> SEMUA akun (1 unit per slot) di semua server aktif
--   * getServerSummary(sid)    -> 1 unit ringkasan per server: nama = "Nama [n/60]"
--                                 (dipakai tab "Server yang Memiliki Karakter")
--   * getOfflineAccountCount() -> jumlah akun user di server
-- =============================================================================
local function offlineDisplayName(acc)
	if acc.name and acc.name ~= "" then
		return acc.name
	end
	return "Slot #" .. tostring(acc.slot)
end

function RoleListManager.makeOfflineRoleProps(acc)
	local role = acc.role or {}
	local updateTime = math.max(acc.last_login_time or 0, acc.create_time or 0)
	return {
		uid = acc.uid,
		uuid = tostring(acc.uid),
		server_id = acc.server_id,
		role_name = offlineDisplayName(acc),
		role_lv = role.level or 1,
		create_time = acc.create_time or 0,
		update_time = updateTime,
		base_id = role.base_id or 0,
		avatar_base_id = 0,
		guide_id = role.guide_id or 0,
		recharge_month_money = 0,
		today_online_time = 0,
		official_level = role.officer_level or 0,
		offline_time = acc.last_logout_time or 0,
	}
end

function RoleListManager:_buildOfflineRoleList()
	local list = {}
	local counts = {}
	local summaries = {}
	if G_OfflineDB then
		for _, info in ipairs(G_OfflineDB:getServerList()) do
			if info.is_initialized then
				local sid = info.id
				local accounts = G_OfflineDB:listAccounts(sid)
				counts[sid] = #accounts
				local bestAcc = nil
				local bestTs = -1
				for _, acc in ipairs(accounts) do
					table.insert(list, ServerListRoleUnitData.new(RoleListManager.makeOfflineRoleProps(acc)))
					local ts = math.max(acc.last_logout_time or 0, acc.last_login_time or 0, acc.create_time or 0)
					local lv = acc.role and acc.role.level or 1
					local bestLv = bestAcc and (bestAcc.role and bestAcc.role.level or 1) or 0
					if bestAcc == nil or ts > bestTs or (ts == bestTs and lv > bestLv) then
						bestAcc = acc
						bestTs = ts
					end
				end
				-- PLAN FIX 14: Prioritaskan akun terakhir yang login/logout di server ini (info.last_slot)
				local lastSlot = tonumber(info.last_slot) or 0
				local displayAcc = (lastSlot > 0 and G_OfflineDB:getAccount(sid, lastSlot)) or bestAcc
				if displayAcc then
					local props = RoleListManager.makeOfflineRoleProps(displayAcc)
					props.role_name = string.format("%s [%d/%d]", props.role_name, #accounts, G_OfflineDB:getMaxAccounts(sid))
					summaries[sid] = ServerListRoleUnitData.new(props)
				end
			end
		end
	end
	self._offlineCounts = counts
	self._offlineSummaries = summaries
	self:setList(list)
end

function RoleListManager:getOfflineAccountCount(sid)
	return self._offlineCounts and self._offlineCounts[tonumber(sid)] or 0
end

function RoleListManager:getServerSummary(sid)
	return self._offlineSummaries and self._offlineSummaries[tonumber(sid)] or nil
end

function RoleListManager:_checkUpdateListOffline()
	local now = os.time()
	self:_buildOfflineRoleList()
	self._uuid = G_GameAgent and G_GameAgent:getTopUserId() or nil
	self._lastRemoteTime = timer:gets()
	self._roleServerTime = now
	self._playerBackTime = 0
	self._returnData = nil
	self._fantasyData = nil
	if G_ServerTime and G_ServerTime.setTimeWithRoleList then
		G_ServerTime:setTimeWithRoleList(now)
	end
	-- dispatch di frame berikutnya (seperti HTTP asli) supaya pemanggil yang
	-- menyalakan waiting mask SETELAH checkUpdateList() tidak tertinggal mask-nya.
	scheduler.performWithDelayGlobal(function()
		G_SignalManager:dispatch(SignalConst.EVENT_GET_ROLE_LIST_SUCCESS)
		self.signal:dispatch("success")
	end, 0)
end

--
function RoleListManager:clear()
end

--
function RoleListManager:reset()
end

--
function RoleListManager:isCheckUpdate()
	if OFFLINE_MODE then
		return true
	end
    if not G_ConfigManager:isGetRoleList() then
        return false
    end
    local uuid = G_GameAgent:getTopUserId()
    if self._uuid ~= uuid then
        return true
    end

    local time = 60
     --G_ConfigManager:getServerCacheTime() or 60

    if self._lastRemoteTime == 0 or (timer:gets() - self._lastRemoteTime) > time or #self._list == 0 then
        return true
    end

    return false
end

function RoleListManager:clearLastRemoteTime()
	self._lastRemoteTime = 0
end

--
function RoleListManager:checkUpdateList()
	if OFFLINE_MODE then
		self:_checkUpdateListOffline()
		return
	end
    self:_getRemoteServerList()
end

--
function RoleListManager:setList(list)
    self._list = list
end

function RoleListManager:_getRemoteServerList()
    print("RoleListManager:_getRemoteServerList 1")
    local send = function(ip, domain)
		print("RoleListManager:_getRemoteServerList send 111")
        local uuid = G_GameAgent:getTopUserId()
        if not uuid then
			print("RoleListManager:_getRemoteServerList send not uuid 222")
            self._lastRemoteTime = timer:gets()
            self._uuid = uuid
            self:setList({})
             --清空

            self.signal:dispatch("success")
            return
        end
		
		print("RoleListManager:_getRemoteServerList send 333 time "..os.clock())
        local url = ROLELIST_URL_TEMPLATE
        url = string.gsub(url, "#domain#", ip)
        url = string.gsub(url, "#uuid#", tostring(uuid))
		
		local platform = G_NativeAgent:getNativeType()
		if platform == "ios" or not LangUtils.isChinese() then
			url = string.gsub(url, "#gameOpId#", tostring(G_NativeAgent:getOpGameId()))
			url = string.gsub(url, "#opId#", tostring(G_NativeAgent:getOpId()))
		end

        print("get role list: " .. tostring(url))

        local xhr = cc.XMLHttpRequest:new()
        xhr.responseType = cc.XMLHTTPREQUEST_RESPONSE_STRING
        --xhr:setRequestHeader("Accept-Encoding", "gzip")
        --xhr:setRequestHeader("Host", domain)
        xhr:open("POST", url)
        
        G_NativeAgent:preEvent("140", "获取区服列表开始")
        local function onReadyStateChange()
            print("RoleListManager:_getRemoteServerList 2 time "..os.clock())
            local e = "fail"
            if xhr.readyState == 4 and (xhr.status >= 200 and xhr.status < 207) then
				print("RoleListManager:_getRemoteServerList 3")
                local ret = json.decode(xhr.response)
                print(xhr.response)
                if ret then --ret and ret.status == 1
                    local list = {}
                    if ret.info and #ret.info > 0 then
                        logWarn("RoleListManager:_getRemoteServerList 5")
                        for i = 1, #ret.info do
                            local info = ret.info[i]
                            local unitData = ServerListRoleUnitData.new(info)
							unitData:convertAvatar()
                            table.insert(list, unitData)
                        end
                    end
					
					G_ServerTime:setTimeWithRoleList(ret.time)
					self._roleServerTime = ret.time
					self._playerBackTime = ret.endtime
                    self._lastRemoteTime = timer:gets()
					self._returnData = ret.ReturnData
					
                    self._uuid = uuid
                    self:setList(list)
					
					self._fantasyData = ret.fantasy
					
                    e = "success"
                    
                    G_NativeAgent:preEvent("150", "获取区服列表成功")
					G_SignalManager:dispatch(SignalConst.EVENT_GET_ROLE_LIST_SUCCESS)
                else
                    G_NativeAgent:preEvent("151", "获取区服列表失败")
                end
            else
                G_NativeAgent:preEvent("151", "获取区服列表失败")
            end
            xhr:unregisterScriptHandler()
            self.signal:dispatch(e)
        end

        xhr:registerScriptHandler(onReadyStateChange)
        xhr:send()
        self._lastRequestTime = timer:gets()
    end

    -- 延迟请求
    local t = 0
    if (timer:gets() - self._lastRequestTime) > 10 then
        t = 0
    end
	
	print("RoleListManager:_getRemoteServerList delayTime "..t)
    scheduler.performWithDelayGlobal(
        function()
            -- 获取服务器列表
            send(ROLELIST_URL)
        end,
        t
    )
end

function RoleListManager:getList()
    local ret = {}

    for i, v in ipairs(self._list) do
        --if v:isValid() then
        ret[#ret + 1] = v
        --end
    end

    return ret
end

function RoleListManager:getFantasyData()
	return self._fantasyData
end

function RoleListManager:setFantasyReserveState(state)
	self._fantasyData.is_reserve = state
end

--获取所有服务器累积月充值额
function RoleListManager:getTotalMonthRecharge()
	local totalRecharge = 0
	if #self._list == 0 then
		return -1
	end
	for i, serverListRoleUnitData in ipairs(self._list) do
		totalRecharge = totalRecharge + serverListRoleUnitData:getRecharge_month_money()
	end
	return totalRecharge
end

--获取所有服务器今天累积在线时间(不用了)
function RoleListManager:getTotalTodayOnlineTime()
	local totalOnlineTime = 0
	for i, serverListRoleUnitData in ipairs(self._list) do
		totalOnlineTime = totalOnlineTime + serverListRoleUnitData:getToday_online_time()
	end
	return totalOnlineTime
end


--获取某个serverId服务器下最大等级的角色
function RoleListManager:getMaxLevelRoleInServer(serverId)
    local retData = nil
    local roleList = self:getList()
    for m, roleData in ipairs(roleList) do
        if roleData:getServer_id() == tonumber(serverId) then
            if retData == nil then
                retData = roleData
            elseif roleData:getRole_lv() > retData:getRole_lv() then
                retData = roleData
            end
        end
    end
    return retData
end

--是否是新玩家（没有过角色）
function RoleListManager:isNewPlayer()
    local list = self:getList()
    return #list == 0
end

--获取创建最早的角色所在服务器
function RoleListManager:getEarliestServerId()
    local role = nil
    local roleList = self:getList()
    for m, roleData in ipairs(roleList) do
        if role == nil then
            role = roleData
        elseif roleData:getCreate_time() < role:getCreate_time() then
            role = roleData
        end
    end
    if role then
        return role:getServer_id()
    else
        return nil
    end
end

function RoleListManager:setPlayerBackUnvalid(state)
	self._playerBackUnvalid = state
end

-- 是否满足老玩家回归的等级要求
function RoleListManager:isPlayerBackValid()
	-- [OFFLINE] tidak ada event "Pemain Kembali" (butuh data server operator)
	if OFFLINE_MODE then
		return false
	end

	if 1 then
		return self:isPlayerBackValidNew()
	end
	
	print("--------- 是否满足老玩家回归状态 --------")
	local ServerListDataHelper = require("app.scene.view.login.ServerListDataHelper")

	--local pageDataList, titles = ServerListDataHelper.getServerDataList()
	
	if self._playerBackUnvalid then
		print("已经进入过游戏了，不符合老玩家回归")
		return false
	end	
	
	if not self._roleServerTime then
		print("尚未获取到服务角色数据，不符合老玩家回归")
		return false
	end
	
	local user_regression_parameter = require("app.config.user_regression_parameter")
	local timeCfg = user_regression_parameter.get("UNLOCK_DAY")
	local timeNeed = tonumber(timeCfg.content) * 86400
	
	if self._playerBackTime and self._playerBackTime ~= 0 and self._roleServerTime < self._playerBackTime then
		print("老玩家回归的结束时间不是0，当前时间比结束时间小")
		return true
	end
	
	--if self._roleServerTime < self._playerBackTime then
		--print("当前时间，符合老玩家回归的时间了")
		--return true
	--end
	
	print("当前角色列表个数 "..#self._list)
	for i, roleData in ipairs(self._list) do
		print("角色 "..roleData:getRole_name()..", 上次登录时间 "..roleData:getUpdate_time()..", 当前时间 "..self._roleServerTime..", 时间需要 "..timeNeed)
		if self._roleServerTime - roleData:getUpdate_time() < timeNeed then
			print("某一角色 "..roleData:getRole_name()..", server id "..roleData:getServer_id()..", 上一次登录的时间不满足回归时间要求")
			return false
		end
	end
	
	print("全部角色所在服，都满足离开的时间需求，接着判断等级需求")
	local levelCfg = user_regression_parameter.get("UNLOCK_LEVEL")
	local levelNeed = tonumber(levelCfg.content)
	for i, roleData in ipairs(self._list) do
		if roleData:getRole_lv() >= levelNeed then
			print("某一角色 "..roleData:getRole_name()..", server id "..roleData:getServer_id()..", 符合老玩家回顾的等级需求")
			return true
		end
	end
	
	print("离开天数和角色等级，不符合老玩家回归")
	return false
end


function RoleListManager:getDays(lastTime,resetTime)
	if not resetTime then
		local TimeConst = require("app.const.TimeConst")
		resetTime = TimeConst.RESET_TIME_SECOND
	end
	local currTime = 	 self:getRoleServerTime()
	local openZeroTime = G_ServerTime:secondsFromZero(lastTime, resetTime)
	local currZeroTime = G_ServerTime:secondsFromZero(currTime, resetTime, true)

	local day = math.ceil((currZeroTime - openZeroTime) / (3600 * 24))
	--day = day + 1
	day = math.max(day, 1)
	return day 
end


--new回归
function RoleListManager:isPlayerBackValidNew()

	local ServerListDataHelper = require("app.scene.view.login.ServerListDataHelper")
	local ReturnParameter = require("app.config.return_parameter")

	local pageDataList = ServerListDataHelper.getServerDataList()
	local ownerSers = pageDataList[1] or {}
	
	local hasReturn = false
	local noEnterAll = true

	
	for k, data in pairs(ownerSers) do
		if data.role then
			if self:isServerReturn(data) then
				hasReturn = true
				break
			end
		end
	end
	
	for k, data in pairs(ownerSers) do
		if data.role then
			local lastTime = data.role:getOffline_time() 
			if lastTime <= 0 then
				lastTime = data.role:getUpdate_time()
			end
			local offlineDay = self:getDays(lastTime)-- data.role:getOffline_day()
			if offlineDay <= tonumber(ReturnParameter.get("offline_days").content) then
				noEnterAll = false
				break
			end
		end
	end
	
	return hasReturn and noEnterAll

end

function RoleListManager:isServerReturn(data)
	
	local ReturnConfig = require("app.config.return_config")
	
	local returnData = G_RoleListManager:getReturnData()
	if not returnData then
		return false
	end
	local returnSer = returnData.last_return_server or 0
	local retrunDay = returnData.last_return_day or 0
	local tempId    = returnData.temp_id or 0
	
	local openDay 	 = self:getDays(data.server:getOpentime())
	local level 	 = data.role:getRole_lv()
	local offlineDay = data.role:getOffline_day()

	local isReturn = false

	local function checkReturn()

		for i = 1, ReturnConfig.length() do
			local cfg = ReturnConfig.indexOf(i)
			local openDayStr = string.split(cfg.day,"|")
			local levelStr 	 = string.split(cfg.level,"|")
			local offLine 	 = string.split(cfg.offline,"|")

			if openDay >= tonumber(openDayStr[1]) and openDay <= tonumber(openDayStr[2]) and
				level >= tonumber(levelStr[1]) and level <= tonumber(levelStr[2]) and
				offlineDay >= tonumber(offLine[1]) and offlineDay <= tonumber(offLine[2]) then
				return true
			end
		end
		return false
	end

	if returnSer > 0 and tempId > 0 then
		
		local cfg = ReturnConfig.indexOf(tempId)
		if cfg then
			if retrunDay > cfg.cd then
				isReturn = checkReturn()
			end
		end			
		
	else
		isReturn = checkReturn()
	end
	return isReturn
end

-- 是否符合起航加速条件
function RoleListManager:isPlayerNewFightValid()
	-- [OFFLINE] tanpa popup "Mulai Cepat" untuk pemain lama di layar Create
	if OFFLINE_MODE then
		return false
	end
	local user_regression_parameter = require("app.config.user_regression_parameter")
	local levelCfg = user_regression_parameter.get("UNLOCK_LEVEL")
	local levelNeed = tonumber(levelCfg.content)
	for i, roleData in ipairs(self._list) do
		if roleData:getRole_lv() >= levelNeed then
			print("某一角色 "..roleData:getRole_name()..", server id "..roleData:getServer_id()..", 符合起航加速")
			return true
		end
	end

	print("不符合起航加速调节")
	return false
end

function RoleListManager:getPlayerBackLeftTime()
	if not self._playerBackTime or self._playerBackTime == 0 then
		return 0
	end
	
	if self._playerBackTime <= self._roleServerTime then
		return 0
	end
	return self._playerBackTime - self._roleServerTime
end

function RoleListManager:getRoleServerTime()
	return self._roleServerTime
end

function RoleListManager:getReturnData()
	return self._returnData or nil
end

function RoleListManager:setReturnRole(k)
	self._returnRole = k
end

function RoleListManager:getReturnRole()
	return self._returnRole
end

return RoleListManager
