--逻辑检查函数列表
--用户数据逻辑检查

local TextHelper = require("app.utils.TextHelper")
local UserDataHelper = require("app.utils.UserDataHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local FunctionCheck = {}

-- =============================================================================
-- BATCH_7 / Plan 21 & PLAN 1.1 (OFFLINE_MODE): Smart Tiered Level Unlock Curve
--   * Level <= 20 & Day <= 2 dipertahankan 100% original (agar New Guide 2.0 & AimGuide
--     tidak pernah tabrakan di awal permainan).
--   * Level > 20 di-scaling bertingkat: 20 + ceil((v - 20) * m)
--   * Day > 2 di-scaling bertingkat  : 2 + ceil((v - 2) * m)
--   * DEV-31 (Server Dev)            : semua fitur terbuka di Lv.1 & Day 1.
-- =============================================================================
local _offlineProxy = {}
local _offlineMult = nil

local function isOfflineDevServer()
	if OFFLINE_MODE and G_OfflineDB and G_OfflineDB.getCurrentServerId then
		local sid = G_OfflineDB:getCurrentServerId()
		if sid and G_OfflineDB.isDevServer and G_OfflineDB:isDevServer(sid) then
			return true
		end
	end
	return false
end

local function offlineMult()
	if not OFFLINE_MODE then
		return 1
	end
	if isOfflineDevServer() then
		return 0
	end
	local m = 0.5
	if G_OfflineDB then
		if G_OfflineDB.getCurrentServerId and G_OfflineDB.isFantasyServer then
			local sid = G_OfflineDB:getCurrentServerId()
			if sid and G_OfflineDB:isFantasyServer(sid) then
				m = 0.25
			end
		end
		if G_OfflineDB.getSetting then
			local v = tonumber(G_OfflineDB:getSetting("func_unlock_mult"))
			if v and v > 0 and v <= 1 then
				m = v
			end
		end
	end
	return m
end

local function scaledLevel(v, m)
	v = tonumber(v) or 0
	if v <= 0 or m >= 1 then
		return v
	end
	if m <= 0 then
		return 1
	end
	if v <= 20 then
		return v
	end
	return 20 + math.max(math.ceil((v - 20) * m), 1)
end

local function scaledDay(v, m)
	v = tonumber(v) or 0
	if v <= 0 or m >= 1 then
		return v
	end
	if m <= 0 then
		return 1
	end
	if v <= 2 then
		return v
	end
	return 2 + math.max(math.ceil((v - 2) * m), 1)
end

function FunctionCheck._applyOfflineLevelCurve(info)
	if not info then
		return nil
	end
	local m = offlineMult()
	if m >= 1 then
		return info
	end
	return setmetatable({
		level = scaledLevel(info.level, m),
		show_level = scaledLevel(info.show_level, m),
		day = scaledDay(info.day, m),
		show_day = scaledDay(info.show_day, m),
	}, {__index = info})
end

function FunctionCheck.getLevelInfo(funcId)
	local info = require("app.config.function_level").get(funcId)
	if not info then
		return nil
	end
	local m = offlineMult()
	if m >= 1 then
		return info
	end
	if _offlineMult ~= m then
		_offlineMult = m
		_offlineProxy = {}
	end
	local p = _offlineProxy[funcId]
	if not p then
		p = FunctionCheck._applyOfflineLevelCurve(info)
		_offlineProxy[funcId] = p
	end
	return p
end
FunctionCheck.getFunctionLevelCfg = FunctionCheck.getLevelInfo

FunctionCheck.cacheFuncState = {} 			-- 缓存funcId是否开启，只记录已开启的
FunctionCheck.cacheFuncShow = {} 			-- 缓存funcId是否显示，只记录已显示的
FunctionCheck.cacheFuncCommit1 = {}			-- 缓存funcId未开启的等级提示
FunctionCheck.cacheFuncCommit2 = {}			-- 缓存funcId未开启的日期提示
function FunctionCheck.clearCache()
	FunctionCheck.cacheFuncState = {}
	FunctionCheck.cacheFuncShow = {}
	FunctionCheck.cacheFuncCommit1 = {}
	FunctionCheck.cacheFuncCommit2 = {}
	_offlineProxy = {}
	_offlineMult = nil
end

--策划配置格式 0|0 需要转化 成秒
local function getFunctionUpdateTime(timeStr)
	if not timeStr or timeStr == "" then
		return
	end
	local timeStrArr = string.split(timeStr, "|")
	assert( #timeStrArr == 2, "function_level config update_time  format error")
	local hour = tonumber(timeStrArr[1]) or 0
	local min = tonumber(timeStrArr[2]) or 0
	return hour * 3600 + min * 60
end


function FunctionCheck.functionOpen(funcId, callback)
	assert(FunctionSetting[funcId], "Invalid FunctionSetting key: "..tostring(funcId))

end
--[[
	判断一个模块是否开启
	一个模块是否开启分为两个维度
	1.是否达到开启条件
	2.当前功能是否能开启（就是是否被人为屏蔽）
]]

function FunctionCheck.funcIsOpened(funcId,callback,userLastLevel,noCommit)	--是否使用上次记录的等级
	if not funcId then
		if callback then
			callback(false)
		end
		return false
	end
	
	local cache = FunctionCheck.cacheFuncState[funcId]
	if cache then
		return true,cache.des,cache.info
	end

	-- 当前功能是否能开启（就是是否被人为屏蔽）
	local funcLevelInfo = FunctionCheck.getLevelInfo(funcId)
    assert(funcLevelInfo, "Invalid function_level can not find funcId "..funcId)

    local UserCheck = require("app.utils.logic.UserCheck")
    --funcLevelInfo.comment

	--dump(funcLevelInfo.level)
	--dump(G_UserData:getBase():getLevel())
	
	local commit = nil
	local userCheck = false
	if funcLevelInfo.priority_condition == 1 then
		-- 先等级，后天数
		if not noCommit then
			commit = FunctionCheck.getFuncLevelCommit(funcLevelInfo)
		end
		
		userCheck = UserCheck.enoughLevel(funcLevelInfo.level)
		if userLastLevel then
			userCheck = UserCheck.enoughLastLevel(funcLevelInfo.level)
		end

		if userCheck and funcLevelInfo.day > 0 then
			local resetTime = getFunctionUpdateTime(funcLevelInfo.update_time)
			userCheck = UserCheck.enoughOpenDay(funcLevelInfo.day, resetTime)
			if not noCommit then
				commit = FunctionCheck.getFuncDayCommit(funcLevelInfo)
			end
		end
	else
		-- 先天数，后等级
		local hasCheck = false
		if funcLevelInfo.day > 0 then
			hasCheck = true
			local resetTime = getFunctionUpdateTime(funcLevelInfo.update_time)
			userCheck = UserCheck.enoughOpenDay(funcLevelInfo.day, resetTime)
			if not noCommit then
				commit = FunctionCheck.getFuncDayCommit(funcLevelInfo)
			end
		end
		
		if not hasCheck or userCheck then
			if not noCommit then
				commit = FunctionCheck.getFuncLevelCommit(funcLevelInfo)
			end
			
			userCheck = UserCheck.enoughLevel(funcLevelInfo.level)
			if userLastLevel then
				userCheck = UserCheck.enoughLastLevel(funcLevelInfo.level)
			end
		end
	end
	
	--local commit = TextHelper.formatFunctionLevelComment1(funcLevelInfo)
	--local userCheck = UserCheck.enoughLevel(funcLevelInfo.level)
	--if userLastLevel then
		--userCheck = UserCheck.enoughLastLevel(funcLevelInfo.level)
	--end

	--if userCheck and funcLevelInfo.day > 0 then
		--local resetTime = getFunctionUpdateTime(funcLevelInfo.update_time)
		--userCheck = UserCheck.enoughOpenDay(funcLevelInfo.day, resetTime)
		--commit = TextHelper.formatFunctionLevelComment2(funcLevelInfo)
	--end

	local needVipLevel = 99
	if funcLevelInfo.vip_level > 0 then
		needVipLevel = funcLevelInfo.vip_level
	end
	local userVipLevel = G_UserData:getVip():getLevel()

    if userCheck or userVipLevel >= needVipLevel then
        if callback then
            callback(true)
        end
		
		FunctionCheck.cacheFuncState[funcId] = {des = funcLevelInfo.description,info = funcLevelInfo}
        return true,funcLevelInfo.description,funcLevelInfo
	end

    return false, commit, funcLevelInfo
end

function FunctionCheck.funcIsShow(funcId, callback,userLastLevel)
	if FunctionCheck.cacheFuncShow[funcId] then
		return true
	end
	
	local funcLevelInfo = FunctionCheck.getLevelInfo(funcId)
    assert(funcLevelInfo, "Invalid function_level can not find funcId "..funcId)
   	local UserCheck = require("app.utils.logic.UserCheck")
    local userCheck = UserCheck.enoughLevel(funcLevelInfo.show_level)
    if userLastLevel then
		userCheck = UserCheck.enoughLastLevel(funcLevelInfo.show_level)
	end

	local timeCheck = true
	if funcLevelInfo.show_day > 0 then
		local resetTime = getFunctionUpdateTime(funcLevelInfo.update_time)
		timeCheck = UserCheck.enoughOpenDay(funcLevelInfo.show_day, resetTime)
	end

	local result = userCheck and timeCheck
	FunctionCheck.cacheFuncShow[funcId] = result
	return result
end


function FunctionCheck.funcIsOpenedOther(funcId,level)
	local funcLevelInfo = FunctionCheck.getLevelInfo(funcId)
	assert(funcLevelInfo, "Invalid function_level can not find funcId "..funcId)
	
	local levelCheck =  (level >= funcLevelInfo.show_level)
	
	local timeCheck = true
	if funcLevelInfo.show_day > 0 then
		local resetTime = getFunctionUpdateTime(funcLevelInfo.update_time)
		local UserCheck = require("app.utils.logic.UserCheck")
		timeCheck = UserCheck.enoughOpenDay(funcLevelInfo.show_day, resetTime)
	end
	
	return levelCheck and timeCheck
end

-- funcId是否开启，不需要提示
function FunctionCheck.funcIsOpenedNoCommit(funcId, callback, userLastLevel)	--是否使用上次记录的等级
	return FunctionCheck.funcIsOpened(funcId,callback,userLastLevel,true)
end

-- 等级不足的提示
function FunctionCheck.getFuncLevelCommit(funcLevelInfo)
	if FunctionCheck.cacheFuncCommit1[funcLevelInfo.function_id] then
		return FunctionCheck.cacheFuncCommit1[funcLevelInfo.function_id]
	end
	
	local commit = TextHelper.formatFunctionLevelComment1(funcLevelInfo)
	FunctionCheck.cacheFuncCommit1[funcLevelInfo.function_id] = commit
	return commit
end

-- 开服时间不足的提示
function FunctionCheck.getFuncDayCommit(funcLevelInfo)
	if FunctionCheck.cacheFuncCommit2[funcLevelInfo.function_id] then
		return FunctionCheck.cacheFuncCommit2[funcLevelInfo.function_id]
	end
	
	local commit = TextHelper.formatFunctionLevelComment2(funcLevelInfo)
	FunctionCheck.cacheFuncCommit2[funcLevelInfo.function_id] = commit
	return commit
end

return FunctionCheck
