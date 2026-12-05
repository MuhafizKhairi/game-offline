local RequestService = class("RequestService")
local Request = require("app.network.Request")
local scheduler = require("cocos.framework.scheduler")
local MessageIDConst = MessageIDConst
--
function RequestService:ctor(network)
    self._networkManager = network
    self._requestList = {}
    --这里一般是空,当断线后, 把requestList的东西挪动到_cacheReuqestList里, 登陆成功后, 重新把 self._cacheRequestList发一遍
    self._cacheRequestList = {}  

    self._waitTimer = scheduler.scheduleGlobal(handler(self, self._onTimer), 1)

    self._networkManager:addReceive(handler(self, self._onNetReceiveEvent))
	
	G_SignalManager:beginCache(self.__cname)
	G_SignalManager:add(SignalConst.EVENT_APP_TO_FORGROUND, handler(self, self._onEventForeground))
	G_SignalManager:endCache()
	
	--构建 response msgId - request msgId
	local function buildResponseList()
		local ret = {}
		-- 响应的协议id
		local requestProtoId = nil
		-- 检索消息列表
		for k, v in pairs(MessageIDConst) do
			if string.sub(k, 4, 6) == "S2C" then
				-- 查找s2c有没有对应的c2s
				requestProtoId = string.gsub(k, "S2C", "C2S")
				-- 如果有则认为是成对的，加入列表当中
				if MessageIDConst[requestProtoId] ~= nil then
					ret[v] = MessageIDConst[requestProtoId]
				end
			end
		end
		return ret
	end
	self._responseList = buildResponseList()
end

-- 添加协议请求
-- [OFFLINE] G_NetworkManager:isConnected() selalu true -> request langsung masuk
-- _requestList (bukan cache), lalu NetworkManager:send meneruskannya ke OfflineRouter.
-- Request:send() memanggil G_SocketManager:send() yang no-op karena socket tidak pernah dibuat.
function RequestService:addRequest(id, msg,noWaiting)
    local connected = G_NetworkManager:isConnected()
    if not connected then
        if id == MessageIDConst.ID_C2S_FLUSH or id == MessageIDConst.ID_C2S_Login then
            return
        end
    end

    local request = Request.new(id, msg,noWaiting)
    if not connected then
        crashPrint("[RequestService] addRequest <cache, " .. id .. ">")
        self:_addCacheRequest(request)
    else
        crashPrint("[RequestService] addRequest <request, " .. id .. ">")
		table.insert(self._requestList, request)
    end

    self:sendAll()
end

-- 发送队列协议
function RequestService:sendAll() 
    if not G_NetworkManager:isConnected() then 
        crashPrint("[RequestService] sendAll network is not connected")
        return false
    end

    crashPrint("[RequestService] sendAll")
    for i,request in ipairs(self._requestList) do 
        if not request:isSent() then
            request:send()
        end
    end
	
	--删除没有返回的请求
	for i = #self._requestList, 1, -1 do
		local request = self._requestList[i]
		if request:getResponseMsgId() == 0 then
			table.remove(self._requestList, i)
		end
	end

    self:_checkWaiting()

    return true
end

-- 检查返回协议
function RequestService:_onNetReceiveEvent(msgId, content)
	for i,request in ipairs(self._requestList) do
		if request:isSent() then
			if request:checkResponse(msgId) then
				crashPrint("[RequestService] _onNetReceiveEvent <" .. request:getId() .. " -> " .. msgId .. ">")
				table.remove(self._requestList, i , 1)
				break
			end
		end
	end
	if self._responseList[msgId] ~= nil then
		self:_checkWaiting()
	end
end

-- 检查是否有在等待的协议
function RequestService:_checkWaiting() 
    local waiting = false
    for i,request in ipairs(self._requestList) do 
        if request:isWaiting() and not request:isLoopRequest() then
            waiting = true
            crashPrint("[RequestService] _checkWaiting <" .. request:getId() .. " -> " .. tostring(request:getResponseMsgId()) .. ">")
            break
        end
    end

    self:_showLoading(waiting)
end

--
function RequestService:hasWaiting() 
    local waiting = false
    for i,request in ipairs(self._requestList) do 
        if request:isWaiting() and request:isTimeout(timer:getms()) then
            local id = request:getId()
            waiting = true
            break
        end
    end

    return waiting
end

-- 显示等待界面
function RequestService:_showLoading(b) 
    G_WaitingMask:showWaiting(b)
end

-- 添加协议请求到缓存列表
function RequestService:_addCacheRequest(request) 
    local id = request:getId()
    if id ~= MessageIDConst.ID_C2S_KeepAlive and id ~= MessageIDConst.ID_C2S_Login then
        table.insert(self._cacheRequestList, request)
    end
end

-- 网络断开处理，将发送队列协议添加到缓存队列
function RequestService:onDisconnected() 
    --self._cacheRequestList = {}
    --for i,request in ipairs(self._requestList) do 
    --    if not request:isSent() then
    --        self:_addCacheRequest(request)
    --    end
    --end

    crashPrint("[RequestService] onDisconnected")
    self._requestList = {}
    self._cacheRequestList = {} 
    self:_checkWaiting()
end

-- 重新登陆游戏后发送缓存队列协议
function RequestService:checkLoginedGame() 
    for i,request in ipairs(self._cacheRequestList) do 
        table.insert(self._requestList, request)
    end

    self._cacheRequestList = {}
    self:sendAll()
end

-- 检查协议请求是否超时
function RequestService:_onTimer() 
    if not G_NetworkManager:isConnected() then 
        --self:_checkWaiting()
        return false
    end

    -- [OFFLINE] request yang tidak dibalas router (handler belum ada / error) cukup
    -- dibuang & dicatat ke log, tanpa memicu EVENT_NETWORK_DEAD / popup putus koneksi.
    if OFFLINE_MODE then
        local tick = timer:getms()
        local removed = false
        for i = #self._requestList, 1, -1 do
            local request = self._requestList[i]
            if request:isTimeout(tick) then
                print("[RequestService][OFFLINE] request tanpa balasan, dibuang: C2S " .. tostring(request:getId())
                    .. " -> S2C " .. tostring(request:getResponseMsgId()))
                table.remove(self._requestList, i)
                removed = true
            end
        end
        if removed then
            self:_checkWaiting()
        end
        return
    end

    --check timeout
    local timeout = false
    local tick = timer:getms()
    for i,request in ipairs(self._requestList) do 
        if request:isTimeout(tick) then
            timeout = true
            crashPrint("[RequestService] _onTimer <" .. request:getId() .. ">")
            break
        end
    end

    if timeout then
        G_SignalManager:dispatch(SignalConst.EVENT_NETWORK_DEAD)
    end
end

--
function RequestService:reset()
    crashPrint("[RequestService] reset")
    self._requestList = {}
    self._cacheRequestList = {} 
end

-- 清理队列
function RequestService:clear()
    self:reset()
    if self._waitTimer ~= nil then
        scheduler.unscheduleGlobal(self._waitTimer)
        self._waitTimer = nil
    end
end

function RequestService:_onEventForeground()
	print("RequestService:_onEventForeground()")
	release_print("RequestService:_onEventForeground()")
	-- 进入前台 队列里的请求超时设为25秒
	for i,request in ipairs(self._requestList) do
		request:setTimeOut(25000)
	end
end

return RequestService
