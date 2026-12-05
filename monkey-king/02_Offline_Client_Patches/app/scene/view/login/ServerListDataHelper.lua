local ServerListDataHelper = {}

local SPLIT_DATA = {
    title = 1,
    text = Lang.get("login_select_server_first_page_title")
}
local SPLIT_DATA2 = {
    title = 1,
    text = Lang.get("login_select_server_default_page_title")
}

function ServerListDataHelper.sortFunc(a, b)
    if a.subNum ~= b.subNum then
        return a.subNum > b.subNum
    end
    return a.server:getServer() > b.server:getServer()
end

function ServerListDataHelper.sortAreaList(a,b)
	if a and b then
		return a.order < b.order
	end
	return false
end

function ServerListDataHelper.sortMyServerListFunc(a, b)
    local aTime = checkint(a.server:getOpentime())
    local bTime = checkint(b.server:getOpentime())
    if aTime ~= bTime then
        return aTime > bTime
    end
    return a.server:getServer() > b.server:getServer()
end

function ServerListDataHelper.sortRegionListFunc(a, b)
    if a.minTime ~= b.minTime then
        return a.minTime > b.minTime
    end
    if a.regionName ~= b.regionName then
        return a.regionName > b.regionName
    end

    return a.minNo > a.minNo
end

function ServerListDataHelper.removeEmptyRegion(regionList)
    for k = #regionList, 1, -1 do
        local v = regionList[k]
        if not v.list or #v.list <= 0 then
            table.remove(regionList, k)
        end
    end
end

function ServerListDataHelper._getServerDataListInternational(serverlist,roleList)
	local rebateRegionName = ""
	local rebateServers = {} -- 自在返利服
	--分区
	local newMap = {}				-- 按服务器名称划分，比如JPN开头的，全部划分到JPN；
	local myServerList = {}
	for k, v in ipairs(serverlist) do
		local data = {server = v, role = nil, subNum = 0, regionName = v:getArea(), regionNameHead = nil, regionNameTail = nil}
		local serverName = data.server:getName()

		local group1, group2 = string.match(serverName, "^([%a]*)([%d]+).*")
		if not group1 or not group2 then --H(0-1)  先锋服
			local a, b, c = string.match(serverName, "([^%d]*)([%d]*)([^%d]*)")
			--logWarn(tostring(a) .. "-------" .. tostring(b) .. "------ " .. tostring(c))
			data.subNum = b == "" and 1 or tonumber(b)
			data.regionNameHead = a
			data.regionNameTail = c
		else --S12暗渡陈仓
			--logWarn(tostring(group1) .. "------------- " .. tostring(group2))
			data.subNum = tonumber(group2)
		end

		if not newMap[data.regionName] then
			newMap[data.regionName] = {order = G_ServerListManager:getAreaOrder(v:getArea()),list = {}}
		end

		if data.server:getFantasyserver() == 101 then --自在返利服
			rebateRegionName = data.regionName
			table.insert(rebateServers, data)
		else
			table.insert(newMap[data.regionName].list, data)
		end

		for k2, v2 in ipairs(roleList) do
			if v:getServer() == v2:getServer_id() then
				if not data.role then
					data.role = v2
				elseif v2:getRole_lv() > data.role:getRole_lv() then
					data.role = v2
				end
			end
		end
		if data.role then
			table.insert(myServerList, data)
		end
	end

	table.sort(myServerList, ServerListDataHelper.sortMyServerListFunc)

	local tempList = {}
	for k, v in pairs(newMap) do
		table.insert(tempList,{data = v.list,order = v.order,key = k})
	end

	table.sort(tempList,ServerListDataHelper.sortAreaList)

	newMap = {}
	for i, v in ipairs(tempList) do
		table.sort(v.data, ServerListDataHelper.sortFunc)
		newMap[v.key] = v.data
	end


	local regionList = {}
	for k, info in ipairs(tempList) do --遍历所有区
		local v = info.data

		local startServerData = v[#v]
		local endServerData = v[1]

		local count = #v
		--区里服务器数量
		local endSubNum = endServerData.subNum
		endSubNum = math.floor(endSubNum / 10) * 10 + 10
		--最大的编号
		local startSubNum = startServerData.subNum
		--最小的编号

		local regionData = {
			minTime = 0,
			minNo = startSubNum,
			maxNo = endSubNum,
			regionName = endServerData.regionName,
			list = {},
			regionNameHead = endServerData.regionNameHead,
			regionNameTail = endServerData.regionNameTail,
			showNo = true
		}

		table.insert(regionList,regionData)

		for i = 1, #v, 1 do --遍历区里服务器
			local data = v[i]

			if data.server:getServer() == 10060000 then --大蓝运营平台
				regionData.showNo = false
			end

			if regionData.minTime and regionData.minTime ~= 0 then
				regionData.minTime = math.min(regionData.minTime, checkint(data.server:getOpentime()))
			else
				regionData.minTime = checkint(data.server:getOpentime())
			end
			table.insert(regionData.list, data)
		end

		table.sort(regionData.list, ServerListDataHelper.sortMyServerListFunc)
	end

	local newRegionList = {}
	for k, v in pairs(regionList) do
		table.insert(newRegionList, v)
	end
	--table.sort(newRegionList, ServerListDataHelper.sortRegionListFunc)

	-- if #myServerList > 0 then
	local regionData = {minTime = -1, minNo = 0, regionName = "", list = myServerList}
	table.insert(newRegionList, 1, regionData)
	-- end

	-- 加入自在返利服
	local rebateIndex = 0
	if #rebateServers > 0 then
		for i, v in ipairs(newRegionList) do
			if v.regionName == rebateRegionName and v.list[1].server:getOpentime() < rebateServers[#rebateServers].server:getOpentime() then
				rebateIndex = i + 1
				break
			end
		end
		if rebateIndex == 0 then
			rebateIndex = 2
		end
		local endSubNum = rebateServers[1].subNum -- 最大的编号
		local startSubNum = rebateServers[#rebateServers].subNum -- 最小的编号
		local regionData = {
			minTime = 0,
			minNo = startSubNum,
			maxNo = endSubNum,
			regionName = rebateRegionName,
			list = rebateServers,
			regionNameHead = rebateServers[1].regionNameHead,
			regionNameTail = rebateServers[1].regionNameTail,
			showNo = true
		}
		if regionData.minTime and regionData.minTime ~= 0 then
			regionData.minTime = math.min(regionData.minTime, checkint(rebateServers[1].server:getOpentime()))
		else
			regionData.minTime = checkint(rebateServers[1].server:getOpentime())
		end

		newRegionList[rebateIndex - 1].maxNo = startSubNum - 1
		if newRegionList[rebateIndex] then
			newRegionList[rebateIndex].minNo = endSubNum + 1
		end

		table.insert(newRegionList, rebateIndex, regionData)
	end

	local pageDataList = {}
	local titles = {}
	for k, v in ipairs(newRegionList) do
		if v.minTime == -1 then
			table.insert(titles, Lang.get("login_select_server_default_page_title"))
		else
			-- logWarn(string.format("^^^^^^%s %d  %d",v.regionName,v.minNo,v.minTime))
			if v.showNo == false then
				if v.regionNameHead then
					table.insert(titles, tostring(v.regionNameHead) .. tostring(v.regionNameTail))
				else
					table.insert(titles, v.regionName)
				end
			elseif v.regionNameHead then
				logWarn("login_select_server_page_title2 " .. 1)
				table.insert(
					titles,
					Lang.get(
						"login_select_server_page_title2",
						{
							name1 = v.regionNameHead,
							name2 = v.regionNameTail,
							min = v.minNo,
							max = v.maxNo
						}
					)
				)
			else
				logWarn("login_select_server_page_title " .. 1)
				local txt = nil
				if Lang.lang == Lang.EN or Lang.lang == Lang.IDS then
					txt = Lang.get("login_select_server_page_title3",
						{region = v.regionName, min = v.minNo, max = v.maxNo}
					)
				else
					txt = Lang.get("login_select_server_page_title",
						{region = v.regionName, min = v.minNo, max = v.maxNo}
					)
				end
				table.insert(titles,txt)
			end
		end

		table.insert(pageDataList, v.list)
	end

	return pageDataList, titles, myServerList, rebateIndex
end

function ServerListDataHelper._getServerDataListChinese(serverlist,roleList)
	local rebateRegionName = ""
	local rebateServers = {} -- 自在返利服
	local newMap = {}
	local myServerList = {}
	for k, v in ipairs(serverlist) do
		local data = {server = v, role = nil, subNum = 0, regionName = nil, regionNameHead = nil, regionNameTail = nil}
		local serverName = data.server:getName()

		local group1, group2 = string.match(serverName, "^([%a]*)([%d]+).*")
		if not group1 or not group2 then --H(0-1)  先锋服
			local a, b, c = string.match(serverName, "([^%d]*)([%d]*)([^%d]*)")
			logWarn(tostring(a) .. "-------" .. tostring(b) .. "------ " .. tostring(c))
			data.regionName = a .. c
			data.subNum = b == "" and 1 or tonumber(b)
			data.regionNameHead = a
			data.regionNameTail = c
		else --S12暗渡陈仓
			logWarn(tostring(group1) .. "------------- " .. tostring(group2))
			data.regionName = group1
			data.subNum = tonumber(group2)
		end

		if not newMap[data.regionName] then
			newMap[data.regionName] = {}
		end

		if data.server:getFantasyserver() == 101 then --自在返利服
			rebateRegionName = data.regionName
			table.insert(rebateServers, data)
		else
			table.insert(newMap[data.regionName], data)
		end

		for k2, v2 in ipairs(roleList) do
			if v:getServer() == v2:getServer_id() then
				if not data.role then
					data.role = v2
				elseif v2:getRole_lv() > data.role:getRole_lv() then
					data.role = v2
				end
			end
		end
		if data.role then
			table.insert(myServerList, data)
		end
	end

	table.sort(myServerList, ServerListDataHelper.sortMyServerListFunc)

	for k, v in pairs(newMap) do
		table.sort(v, ServerListDataHelper.sortFunc)
	end

	--10个服一个区,服务器首字母不同则不同区
	local maxCount = 10
	local regionList = {}
	local currLen = 0
	for k, v in pairs(newMap) do --遍历所有区
		local count = #v
		--区里服务器数量
		local endSubNum = v[1].subNum
		--最大的编号
		local startSubNum = v[#v].subNum
		--最小的编号

		local subRegionNum = math.ceil((endSubNum - startSubNum + 1) / maxCount)
		for i = 1, #v, 1 do --遍历区里服务器
			local data = v[i]
			local index = math.floor((data.subNum - startSubNum) / maxCount) + 1
			local regionData = regionList[currLen + index]
			if not regionData then
				regionData = {
					minTime = 0,
					minNo = startSubNum + (index - 1) * maxCount,
					regionName = v[1].regionName,
					list = {},
					regionNameHead = v[1].regionNameHead,
					regionNameTail = v[1].regionNameTail,
					showNo = true
				}
				regionList[currLen + index] = regionData
			end

			if data.server:getServer() == 10060000 then --大蓝运营平台
				regionData.showNo = false
			end

			if regionData.minTime and regionData.minTime ~= 0 then
				regionData.minTime = math.min(regionData.minTime, checkint(data.server:getOpentime()))
			else
				regionData.minTime = checkint(data.server:getOpentime())
			end
			table.insert(regionData.list, data)
		end

		currLen = currLen + subRegionNum
	end

	local newRegionList = {}
	for k, v in pairs(regionList) do
		table.insert(newRegionList, v)
	end
	table.sort(newRegionList, ServerListDataHelper.sortRegionListFunc)

	local regionData = {minTime = -1, minNo = 0, regionName = "", list = myServerList}
	table.insert(newRegionList, 1, regionData)

	-- 加入自在返利服
	local rebateIndex = 0
	if #rebateServers > 0 then
		for i, v in ipairs(newRegionList) do
			if v.regionName == rebateRegionName and v.list[1].server:getOpentime() < rebateServers[#rebateServers].server:getOpentime() then
				rebateIndex = i + 1
				break
			end
		end
		if rebateIndex == 0 then
			rebateIndex = 2
		end
		local endSubNum = rebateServers[1].subNum -- 最大的编号
		local startSubNum = rebateServers[#rebateServers].subNum -- 最小的编号
		local regionData = {
			minTime = 0,
			minNo = startSubNum,
			maxNo = endSubNum,
			regionName = rebateRegionName,
			list = rebateServers,
			regionNameHead = rebateServers[1].regionNameHead,
			regionNameTail = rebateServers[1].regionNameTail,
			showNo = true
		}
		if regionData.minTime and regionData.minTime ~= 0 then
			regionData.minTime = math.min(regionData.minTime, checkint(rebateServers[1].server:getOpentime()))
		else
			regionData.minTime = checkint(rebateServers[1].server:getOpentime())
		end

		newRegionList[rebateIndex - 1].maxNo = startSubNum - 1
		if newRegionList[rebateIndex] then
			newRegionList[rebateIndex].minNo = endSubNum + 1
		end

		table.insert(newRegionList, rebateIndex, regionData)
	end

	local pageDataList = {}
	local titles = {}
	for k, v in ipairs(newRegionList) do
		if v.minTime == -1 then
			table.insert(titles, Lang.get("login_select_server_default_page_title"))
		else
			if v.showNo == false then
				if v.regionNameHead then
					table.insert(titles, tostring(v.regionNameHead) .. tostring(v.regionNameTail))
				else
					table.insert(titles, v.regionName)
				end
			elseif v.regionNameHead then
				logWarn("login_select_server_page_title2 " .. 1)
				table.insert(
					titles,
					Lang.get(
						"login_select_server_page_title2",
						{
							name1 = v.regionNameHead,
							name2 = v.regionNameTail,
							min = v.minNo,
							max = v.maxNo or v.minNo + maxCount - 1
						}
					)
				)
			else
				logWarn("login_select_server_page_title " .. 1)
				local txt = nil
				if Lang.lang == Lang.EN or Lang.lang == Lang.IDS then
					txt = Lang.get("login_select_server_page_title3",
						{region = v.regionName, min = v.minNo, max = v.maxNo or v.minNo + maxCount - 1}
					)
				else
					txt = Lang.get("login_select_server_page_title",
						{region = v.regionName, min = v.minNo, max = v.maxNo or v.minNo + maxCount - 1}
					)
				end
				table.insert(titles,txt)
			end
		end
		table.insert(pageDataList, v.list)
	end

	return pageDataList, titles, myServerList, rebateIndex
end

-- =============================================================================
-- [OFFLINE] BATCH_2 / Plan 4 : 4 tab tetap untuk 31 server lokal
--   Tab 1 : "Server Saya" (server yang sudah punya karakter, nama "Nama [n/60]")
--   Tab 2 : SEA 1-15      Tab 3 : SEA 16-30 [Fantasy]      Tab 4 : DEV-31
-- Bentuk data sama dengan versi asli: {server = ServerData, role = ServerListRoleUnitData|nil, ...}
-- =============================================================================
function ServerListDataHelper._getServerDataListOffline(serverlist)
	local mine, sea, fantasy, dev = {}, {}, {}, {}
	for _, v in ipairs(serverlist) do
		local sid = v:getServer()
		local data = {
			server = v,
			role = G_RoleListManager:getServerSummary(sid),
			subNum = sid,
			regionName = v:getArea(),
			regionNameHead = nil,
			regionNameTail = nil,
		}
		if data.role then
			table.insert(mine, data)
		end
		local area = v:getArea()
		if area == "DEV" then
			table.insert(dev, data)
		elseif area == "FANTASY" then
			table.insert(fantasy, data)
		else
			table.insert(sea, data)
		end
	end
	table.sort(mine, ServerListDataHelper.sortMyServerListFunc)

	local pageDataList = {mine, sea, fantasy, dev}
	local titles = {
		Lang.get("login_select_server_default_page_title"),
		"SEA 1-15",
		"SEA 16-30 Fantasy",
		"DEV & TEST",
	}
	return pageDataList, titles, mine, 0
end

function ServerListDataHelper.getServerDataList()
    local serverlist = G_ServerListManager:getList(false,true,true)
    local roleList = G_RoleListManager:getList()

	if OFFLINE_MODE then
		return ServerListDataHelper._getServerDataListOffline(serverlist)
	end

	local LangUtils = require("app.utils.LangUtils")
	if LangUtils.isChinese() then
		return ServerListDataHelper._getServerDataListChinese(serverlist,roleList)
	else
		return ServerListDataHelper._getServerDataListInternational(serverlist,roleList)
	end
end

function ServerListDataHelper.getRecommendServerList()
    local serverList = G_ServerListManager:getRecommendServerList()

    if not serverList then
        return {}
    end
	
	-- 推荐服，只显示4个
	local temp = {}
	for i = 1, 4 do
		if serverList[i] then
			temp[i] = serverList[i]
		end
	end
	serverList = temp

	local roleList = G_RoleListManager:getList()
    local list = {}

    local hasOpenServer = false
    local openMinOffset = nil
    local willOpenMinOffset = nil

    local serverTime = G_ServerTime:getTime()
    for i, v in ipairs(serverList) do
		local data = {server = v, role = nil, subNum = v:getPriority(), regionName = nil, regionNameHead = nil, regionNameTail = nil,showOpenTime = false}
		local serverName = data.server:getName()


        if v:isServerOpen() then
            hasOpenServer = true
            local openOffset = v:getOpenTimeOffset(serverTime)
			if not openMinOffset then
				openMinOffset = openOffset
			else
				if openMinOffset > openOffset then
					openMinOffset = openOffset
				end
			end
            data.showOpenTime = true
        end
		
		if v:isServerWillOpen() then
            local willOpenOffset = v:getWillOpenTimeOffset(serverTime)
			if not willOpenMinOffset then
				willOpenMinOffset = willOpenOffset
			else
				if willOpenMinOffset > willOpenOffset then
					willOpenMinOffset = willOpenOffset
				end
			end
			data.showOpenTime = true
		end

		for k2, v2 in ipairs(roleList) do
			if v:getServer() == v2:getServer_id() then
				if not data.role then
					data.role = v2
				elseif v2:getRole_lv() > data.role:getRole_lv() then
					data.role = v2
				end
			end
		end
		if OFFLINE_MODE then
			-- [OFFLINE] ringkasan "Nama [n/60]" per server
			data.role = G_RoleListManager:getServerSummary(v:getServer())
		end

		table.insert(list,data)
	end

    -- 只显示当天开服且开服时间最近的1批服务器的开服时间
    -- 若没有当天开启的服务器，则显示开服时间最近的1批服务器的开服时间
    -- print("[ ------- curTime "..serverTime..", openMinOffset "..tostring(openMinOffset)..", willOpenMinOffset "..tostring(willOpenMinOffset))
	if hasOpenServer then
		for i, v in ipairs(list) do
			if v.server:isServerWillOpen() then
				v.showOpenTime = false
			elseif v.server:isServerOpen() then
				if v.server:getOpenTimeOffset(serverTime) ~= openMinOffset then
					v.showOpenTime = false
				end
			end
		end
	else
		for i, v in ipairs(list) do
			if v.server:isServerWillOpen() then
				if v.server:getWillOpenTimeOffset(serverTime) ~= willOpenMinOffset then
					v.showOpenTime = false
				end
			end
		end
	end
	
	table.sort(list,ServerListDataHelper.sortMyServerListFunc)
	
	return list
    
end

function ServerListDataHelper:getRoleWithServerId(serverId)
	local serverlist = G_ServerListManager:getList()
	local roleList = G_RoleListManager:getList()
	for k, v in ipairs(serverlist) do
		for k2, v2 in ipairs(roleList) do
			if v:getServer() == v2:getServer_id() and 
				v:getServer() == serverId then
				return v2:getRole_name()
			end
		end
	end
	return ""
end

return ServerListDataHelper
