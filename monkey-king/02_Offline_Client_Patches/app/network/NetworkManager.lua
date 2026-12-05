local NetworkManager = class("NetworkManager")

local PrioritySignal = require("yoka.event.PrioritySignal")
local Timeout = require("yoka.utils.Timeout")
local MessageConst = MessageConst
local MessageErrorConst = MessageErrorConst
local MessageError = require("app.config.net_msg_error")
local UIPopupHelper = require("app.utils.UIPopupHelper")
local TextHelper = require("app.utils.TextHelper")

local FILTER_LIST = {}
FILTER_LIST[MessageIDConst.ID_S2C_KeepAlive] = true
FILTER_LIST[MessageIDConst.ID_S2C_BulletNotice] = true
FILTER_LIST[MessageIDConst.ID_S2C_MineRespond] = true
FILTER_LIST[MessageIDConst.ID_S2C_GetMineWorld] = true
FILTER_LIST[MessageIDConst.ID_C2S_GetServerTime] = true
FILTER_LIST[MessageIDConst.ID_S2C_MultiDungeonUserDiffSync] = true
FILTER_LIST[MessageIDConst.ID_S2C_GetServerTime] = true
FILTER_LIST[MessageIDConst.ID_C2S_MultiDungeonUserMove] = true
FILTER_LIST[MessageIDConst.ID_C2S_KeepAlive] = true
FILTER_LIST[MessageIDConst.ID_S2C_MMOMapCasePosSync] = true
FILTER_LIST[MessageIDConst.ID_C2S_MMOMapMove] = true
--FILTER_LIST[MessageIDConst.ID_S2C_ExecuteStage] = true
local FILTER_LIST_RET = {
    [MessageIDConst.ID_S2C_Login] = true,
    [MessageIDConst.ID_S2C_ActivateAccount] = true,
    [MessageIDConst.ID_S2C_GetChapterList] = true,
    [MessageIDConst.ID_S2C_GetBattleResource] = true,
    [MessageIDConst.ID_S2C_GetResPhoto] = true,
    [MessageIDConst.ID_S2C_GetCampRaceRank] = true,
    [MessageIDConst.ID_S2C_GetServerTime] = true,
    [MessageIDConst.ID_S2C_MultiDungeonUserDiffSync] = true,
    [MessageIDConst.ID_S2C_GetServerTime] = true,
    [MessageIDConst.ID_C2S_MultiDungeonUserMove] = true
}

local FILTER_NET_ERROR_RET = {
    [MessageErrorConst.RET_ARTIFACT_TO_FAST] = true,
    [MessageErrorConst.RET_FIGHTS_FIREND_INVITE_CD] = true,
    [MessageErrorConst.RET_CLIENT_NEED_VERIFY] = true,
    [MessageErrorConst.RET_FUND_TREASUSRE_TREE_ALREADY_ACTIVE] = true,
    [MessageErrorConst.RET_WEST_LAKE_CHESS_END] = true,
    [MessageErrorConst.RET_LABYRINTH_ERROR1] = true,
    [MessageErrorConst.RET_LABYRINTH_ERROR2] = true,
    [MessageErrorConst.RET_LABYRINTH_ERROR3] = true,
}

--
function NetworkManager:ctor()
    self._connectingTimeout = nil
    self._dead = false
    self._connecting = false
    self._signalsMap = {}
    self._cacheState = false
    self._cacheName = nil
    self._signals = {}
    self._sendSignal = PrioritySignal.new("number", "table")
    self._receiveSignal = PrioritySignal.new("number", "table")

    self._hearBeartService = require("app.network.services.HeartBeatService").new(self)
    self._requestService = require("app.network.services.RequestService").new(self)
    self._serverTimeService = require("app.network.services.ServerTimeService").new(self)

    self._signalDeadNetwork = G_SignalManager:add(SignalConst.EVENT_NETWORK_DEAD, handler(self, self._onDeadNetwork))
    --
    self._signalConnect = G_SocketManager.connectSignal:add(handler(self, self._onConnectServer))
    self._signalMessage = G_SocketManager.messageSignal:add(handler(self, self._onRecvMessage))
end

-- 清除连接和定时器
function NetworkManager:clear()
    crashPrint("[NetworkManager] clear")
    self._signalDeadNetwork:remove()
    self._signalConnect:remove()
    self._signalMessage:remove()
    self:disconnect()
    self._hearBeartService:clear()
    self._serverTimeService:clear()
    self._requestService:clear()

    self._signals = {}
    for key, value in pairs(self._signalsMap) do
        local cacheList = value
        if cacheList then
            for i, value in ipairs(cacheList) do
                value:remove()
            end
        end
        assert(fasle, key .. " in NetworkManager have not removed , please check !!! ")
    end
    self._signalsMap = {}

    self._cacheState = false
    self._cacheName = nil
end

-- 发送协议
function NetworkManager:send(id,buff,noWaiting)
    crashPrint("[NetworkManager] send <" .. id .. ">")
    if CONFIG_OPEN_DUMP_MESSAGE then
		if FILTER_LIST[id] == nil then
        	dump(buff)
		end
    end
    self._sendSignal:dispatch(id,buff)
    self._requestService:addRequest(id, buff,noWaiting)

    -- [OFFLINE] tidak ada socket: protokol langsung ditangani router lokal.
    -- RequestService tetap mencatat request agar status "waiting" UI asli tetap benar
    -- dan otomatis selesai saat router membalas S2C pasangannya.
    if OFFLINE_MODE then
        if G_OfflineRouter then
            G_OfflineRouter:handle(id, buff or {})
        end
        return
    end
    self:checkConnection()
end

-- [OFFLINE] cloudwu pbc.encode tidak menulis field optional bernilai default (0/false/"")
-- ke wire format sehingga rawget(decoded, k) bernilai nil setelah pbc.decode, berbeda dari
-- libprotobuf C++ server asli yang mengirim field yang di-set eksplisit (mis. recycle_state=0
-- pada S2C_RecruitGoldTen, old_hero_pos=0 pada S2C_ChangeHeroFormation, id=0 pada
-- S2C_SevenDaysSignNotify). Salin ulang skalar eksplisit dari tabel sumber bila valid di skema.
local function restoreOfflineExplicitFields(decoded, orig)
    if type(decoded) ~= "table" or type(orig) ~= "table" then
        return
    end
    for k, v in pairs(orig) do
        local vt = type(v)
        if vt == "number" or vt == "boolean" or vt == "string" then
            if rawget(decoded, k) == nil then
                local ok, defVal = pcall(function() return decoded[k] end)
                if ok and defVal ~= nil then
                    rawset(decoded, k, v)
                end
            end
        elseif vt == "table" then
            local sub = rawget(decoded, k)
            if type(sub) == "table" then
                restoreOfflineExplicitFields(sub, v)
            elseif sub == nil and next(v) ~= nil then
                local ok, defVal = pcall(function() return decoded[k] end)
                if ok and type(defVal) == "table" then
                    rawset(decoded, k, defVal)
                    restoreOfflineExplicitFields(defVal, v)
                end
            end
        end
    end
end

-- [OFFLINE] Mengirim pesan S2C hasil router ke jalur penerimaan asli.
-- msgBuf = hasil pbc.encode -> diproses _onRecvMessage persis seperti dari socket
-- (pbc.decode, cek ret, _receiveSignal, signal per msgId).
function NetworkManager:receiveOfflineBuffer(msgId, msgBuf, origMsg)
    self:_onRecvMessage(msgId, msgBuf, string.len(msgBuf), origMsg)
end

-- [OFFLINE] Fallback bila encode pbc tidak bisa dipakai: dispatch tabel Lua langsung.
-- silent = true -> tidak memunculkan tip error ret (dipakai untuk C2S yang belum di-handle).
function NetworkManager:receiveOfflineTable(msgId, message, silent)
    if not silent and rawget(message, "ret") and FILTER_LIST_RET[msgId] == nil then
        self:_onMessageError(message.ret)
    end
    self._receiveSignal:dispatch(msgId, message)
    local signal = self._signals["signal_" .. msgId]
    if signal then
        signal:dispatch(msgId, message)
    end
end

-- [OFFLINE] Pengganti event "connect_success" socket (dipakai alur login Batch 2).
function NetworkManager:offlineConnect()
    crashPrint("[NetworkManager] offlineConnect")
    self._dead = false
    self._connecting = false
    self:_showLoading(false)
    if self._connectingTimeout ~= nil then
        self._connectingTimeout:stop()
        self._connectingTimeout = nil
    end
    G_GameAgent:loginGame()
end

-- 回到登陆界面时需要重置
function NetworkManager:reset()
    crashPrint("[NetworkManager] reset")
    self:disconnect()
    self._requestService:reset()
end

--
function NetworkManager:checkLoginedGame()
    crashPrint("[NetworkManager] checkLoginedGame")
    self._requestService:checkLoginedGame()
end

-- 开启同步服务器时间服务
function NetworkManager:startServerTimeService()
    crashPrint("[NetworkManager] startServerTimeService")
    self._serverTimeService:start()
end

-- 关闭同步服务器时间服务（切换账号时调用）
function NetworkManager:stopServerTimeService()
    crashPrint("[NetworkManager] stopServerTimeService")
    self._serverTimeService:stop()
end

-- 开启心跳
function NetworkManager:startHeartBeatService()
    self._hearBeartService:start()
end

function NetworkManager:stopHeartBeatService()
    self._hearBeartService:clear()
end

function NetworkManager:setAssistantSpeed(speed)
	self._hearBeartService:setAssistantSpeed(speed)
	self._serverTimeService:setAssistantSpeed(speed)
end
--------------------------------------------------------------------------------------------------------------------
--
function NetworkManager:setSession(uid, sid)
    if OFFLINE_MODE then
        self._offlineUid = uid
        self._offlineSid = sid
        return
    end
    G_SocketManager:setSession(uid, sid)
end

--
function NetworkManager:isConnected()
    -- [OFFLINE] "server" lokal selalu tersambung
    if OFFLINE_MODE then
        return true
    end
    return G_SocketManager:isConnected()
end

-- 如果现在网络没有联通, 进行连接
function NetworkManager:checkConnection()
    crashPrint("[NetworkManager] checkConnection")
    -- [OFFLINE] tidak pernah membuka socket / mengambil gateway list
    if OFFLINE_MODE then
        return
    end
    if not self:isConnected() then
        crashPrint("[NetworkManager] checkConnection <not connected>")
        --没有连接过服务器, 先开始连接服务器
        if self._connectingTimeout == nil then
            --
            local startJob = function()
                -- 开始连接
                crashPrint("[NetworkManager] checkConnection <Timeout start connect>")
                self:_showLoading(true)
                self:_connectToServer()
            end

            --
            local timeoutJob = function(finish)
                --超时了
                crashPrint("[NetworkManager] checkConnection <Timeout stop connect timeout>")
                UIPopupHelper.showOfflineDialog(Lang.get("lang_network_connect_time_out"))
                self:_showLoading(false)
                self:disconnect()
                self._connectingTimeout = nil
            end

            --
            crashPrint("[NetworkManager] checkConnection <new Timeout>")
            self._connectingTimeout = Timeout.new(startJob, timeoutJob, 30)
            self._connectingTimeout:start()
        end
    end
end

--连接服务器
function NetworkManager:_connectToServer(gateway, port)
    if not gateway or not port then
        crashPrint("[NetworkManager] _connectToServer <update gateway list>")
        G_GatewayListManager.signal:addOnce(handler(self, self._onGateway))
        G_GatewayListManager:checkUpdateList()
    else
        G_NativeAgent:preEvent("190", "连接服务器开始")
        crashPrint("[NetworkManager] _connectToServer <" .. gateway .. ":" .. port .. ">")
        self._connecting = true
        self._connectTime = timer:getms()

        self._dead = false
        self._gateway = gateway
        self._port = port
        G_SocketManager:connectToServer(gateway, port)
    end
end

--
function NetworkManager:_onGateway(ret)
    crashPrint("[NetworkManager] _onGateway <update gateway list: " .. ret .. ">")
    if ret == "success" then
        local gateway = G_GatewayListManager:getGateway()
        if gateway then
            self:_connectToServer(gateway:getIp(), gateway:getPort())
        end
    else
        self:_showLoading(false)
        if self._connectingTimeout ~= nil then
            self._connectingTimeout:stop()
            self._connectingTimeout = nil
        end
        UIPopupHelper.showOfflineDialog(Lang.get("lang_get_gateway_failed"))
    end
end

-- 连接成功失败socket相关消息
function NetworkManager:_onConnectServer(ret)
    crashPrint("[NetworkManager] _onConnectServer <ret=" .. ret .. ">")
    if ret == "connect_success" then -- socket连接成功 发送心跳包 绑定消息
        --G_NativeAgent:eventCustom("AT_connect_success", "connect_success_" .. self._gateway .. "_" .. self._port) --连接成功回调
        G_NativeAgent:preEvent("200", "连接服务器成功_" .. self._gateway .. "_" .. self._port)
        crashPrint("connect_success_" .. self._gateway .. "_" .. self._port)
        
        self:_showLoading(false)
        if self._connectingTimeout ~= nil then
            self._connectingTimeout:stop()
            self._connectingTimeout = nil
        else
            crashPrint("[NetworkManager] _onConnectServer <connecting Timeout is nil>")
        end

        if self._connecting then
            self._dead = false
            G_SocketManager:setSession(0, 0)
            -- self._hearBeartService:start()
            G_GameAgent:loginGame()
        else
            crashPrint("[NetworkManager] _onConnectServer <not connecting>")
        end
    else -- socket 断开
        --self._dead = true
        if self._connectingTimeout ~= nil then
            -- 连接服务器时socket断开
            crashPrint("[NetworkManager] _onConnectServer <connecting fail>")
            self._connectingTimeout:timeout()
        else
            crashPrint("[NetworkManager] _onConnectServer <connecting close>")
            self:_checkRequestServiceHasWaiting()
            self:disconnect()
        end
    end
end

--
function NetworkManager:disconnect()
    crashPrint("[NetworkManager] disconnect")

    self._connecting = false
    if self._dead then
        crashPrint("[NetworkManager] disconnect <dead>")
        return
    end

    crashPrint("[NetworkManager] disconnect <remove connect>")
    G_SocketManager:removeConnect()

    -- self._hearBeartService:clear()
    self._requestService:onDisconnected()
    self._dead = true

    G_SignalManager:dispatch(SignalConst.EVENT_NETWORK_DISCONNECT_NOTICE)
end

--
function NetworkManager:_onDeadNetwork(event, heartTimeOut)
    crashPrint("[NetworkManager] _onDeadNetwork")
    -- [OFFLINE] tidak ada jaringan yang bisa "mati": jangan munculkan popup putus koneksi
    if OFFLINE_MODE then
        self._requestService:reset()
        self:_showLoading(false)
        return
    end

    -- --如果现在有协议在等待返回， 断开后弹框提示
    -- local isWaiting = self._requestService:hasWaiting()
    -- if isWaiting then
    --     crashPrint("[NetworkManager] _onDeadNetwork <show PopupOffline>")
    --     UIPopupHelper.showOfflineDialog(Lang.get("login_network_disconnect"))
    -- end
    self:_checkRequestServiceHasWaiting(heartTimeOut)
    self:disconnect()
end

function NetworkManager:_checkRequestServiceHasWaiting(heartTimeOut)
    crashPrint("[NetworkManager] _checkRequestServiceHasWaiting")
    --如果现在有协议在等待返回， 断开后弹框提示
    local isWaiting = self._requestService:hasWaiting()
    if isWaiting then
        crashPrint("[NetworkManager] _checkRequestServiceHasWaiting <show PopupOffline>")
        UIPopupHelper.showOfflineDialog(Lang.get("login_network_disconnect"))
    else
        crashPrint("[NetworkManager] _checkRequestServiceHasWaiting <no waiting>")
        if heartTimeOut then
            -- 心跳超时，也弹窗（当前没有断线弹窗，则清除心跳定时器，清除超时定时器）
            UIPopupHelper.showOfflineDialog(Lang.get("login_network_disconnect"))
            self._hearBeartService:clear()

            if self._connectingTimeout ~= nil then
                self._connectingTimeout:stop()
                self._connectingTimeout = nil
            end

            self:_showLoading(false)
        end
    end
end

-- 显示等待菊花
function NetworkManager:_showLoading(b)
    G_WaitingMask:showWaiting(b)
end

--------------------------------------------------------------------------------------------------------------------
--
function NetworkManager:addSend(listener, priority)
    return self._sendSignal:registerListenerWithPriority(listener, false, priority or 0)
end

--
function NetworkManager:addReceive(listener, priority)
    return self._receiveSignal:registerListenerWithPriority(listener, false, priority or 0)
end
--

function NetworkManager:beginCache(cacheName)
    local cacheObj = self._signalsMap[cacheName]
    if cacheObj then
        assert(false, "NetworkManager has same cache obj name :" .. cacheName)
    end

    self._signalsMap[cacheName] = {}
    self._cacheName = cacheName
    self._cacheState = true
end

function NetworkManager:endCache()
    self._cacheState = false
    self._cacheName = nil
end

function NetworkManager:removeCache(cacheName)
    assert(self._cacheState == false, "please call endCache when you used beginCache function")
    local cacheList = self._signalsMap[cacheName]

    if cacheList then
        for i, value in ipairs(cacheList) do
            value:remove()
        end
    end
    self._signalsMap[cacheName] = nil
end

function NetworkManager:add(messageID, listener, priority)
    local retValue = self:_registerListener(messageID, listener, false, priority or 0)
    if self._cacheState == true then
        assert(self._cacheName, "please put cacheName")
        local cacheList = self._signalsMap[self._cacheName]
        if cacheList ~= nil then
            table.insert(cacheList, retValue)
            self._signalsMap[self._cacheName] = cacheList
        end
    end
    return retValue
end

--
function NetworkManager:addOnce(messageID, listener, priority)
    return self:_registerListener(messageID, listener, true, priority or 0)
end

--
function NetworkManager:_registerListener(messageID, listener, once, priority)
    local key = "signal_" .. messageID
    local signal = self._signals[key]
    if not signal then
        signal = PrioritySignal.new("number", "table")
        self._signals[key] = signal
    end

    return signal:registerListenerWithPriority(listener, once or false, priority or 0)
end

--用于pbc的协议copy
function NetworkManager:_metatableTransToTable(data)
    if data == nil then
        return nil
    end

    if "table" ~= type(data) then
        return data
    end
    local rTable = {}
    for k, v in pairs(data) do
        local type_name = type(v)
        rTable[k] = NetworkManager:_metatableTransToTable(v)
    end
    return rTable
end

--
function NetworkManager:_onRecvMessage(msgId, msgBuf, msgLen, origMsg)
    local function parseMsg(msgId,msgBuf,msgLen,srcMsg)
        local cs = MessageConst["cs" .. msgId]
        assert(cs, string.format("can not find MessageConst, msgId = %d", msgId))
        crashPrint("[NetworkManager] _onRecvMessage < id: " .. msgId .. ",len: " .. msgLen .." >")
        local buff = pbc.decode(cs, msgBuf, msgLen)
        if buff then
            local convtbuff = buff --self:_metatableTransToTable(buff)
            if srcMsg then
                restoreOfflineExplicitFields(convtbuff, srcMsg)
            end
            if CONFIG_OPEN_DUMP_MESSAGE then
                if FILTER_LIST[msgId] == nil then
                    dump(convtbuff, cs, 10)
                end
            end

            if rawget(convtbuff, "ret") then
                crashPrint("[NetworkManager] _onRecvMessage <id:" .. msgId .. ",ret:" .. convtbuff.ret .. ">")
                if FILTER_LIST_RET[msgId] == nil then
                    self:_onMessageError(convtbuff.ret)
                end
            end

            --
            self._receiveSignal:dispatch(msgId, convtbuff)

            --
            local key = "signal_" .. msgId
            local signal = self._signals[key]
            if signal then
                signal:dispatch(msgId, convtbuff)
            end
        end
    end
    if msgId == MessageIDConst.ID_S2C_BASE_TOOLS_HUGE_MSG_PACK then
        print("NetworkManager:_onRecvMessage ID_S2C_BASE_TOOLS_HUGE_MSG_PACK")

        self._hugeMsgCache = self._hugeMsgCache or {}

        local cs = MessageConst["cs" .. msgId]
        local buff = pbc.decode(cs,msgBuf,msgLen)
        if buff then
            local convtbuff = buff 

            local keyMap = {}
            for index, value in ipairs(convtbuff.sub_id_list) do
                keyMap[value] = index
            end

            self._hugeMsgCache[convtbuff.pack_id] = {
                msg_id = convtbuff.msg_id,
                total_size = convtbuff.total_size,
                keyMap = keyMap,
                caches = {},
                exists = {}
            }
        end

        -- dump(self._hugeMsgCache,nil,1000)

        return
    elseif msgId == MessageIDConst.ID_S2C_BASE_TOOLS_HUGE_MSG_SUB_PACK then
        print("NetworkManager:_onRecvMessage ID_S2C_BASE_TOOLS_HUGE_MSG_SUB_PACK")

        local cs = MessageConst["cs" .. msgId]
        local buff = pbc.decode(cs,msgBuf,msgLen)
        if buff then
            local convtbuff = buff 
            if not self._hugeMsgCache then
                assert(false,"no huge msg cache exist")
                return
            elseif not self._hugeMsgCache[convtbuff.pack_id] then
                assert(false,"sub package id "..convtbuff.pack_id..", no huge msg cache exist")
                return
            end

            if self._hugeMsgCache[convtbuff.pack_id].exists[convtbuff.sub_pack_id] then
                assert(false)
            end
            self._hugeMsgCache[convtbuff.pack_id].exists[convtbuff.sub_pack_id] = true
            local index = self._hugeMsgCache[convtbuff.pack_id].keyMap[convtbuff.sub_pack_id]
            self._hugeMsgCache[convtbuff.pack_id].caches[index] = convtbuff.msg_bytes

            local allExist = true
            for key, value in pairs(self._hugeMsgCache[convtbuff.pack_id].keyMap) do
                if not self._hugeMsgCache[convtbuff.pack_id].exists[key] then
                    allExist = false
                    break
                end
            end

            -- dump(convtbuff,nil,100)
            -- dump(self._hugeMsgCache,nil,100)

            if allExist then
                local parseMsgId = self._hugeMsgCache[convtbuff.pack_id].msg_id
                local msgBuff = ""
                local length = 0
                for index, bytes in ipairs(self._hugeMsgCache[convtbuff.pack_id].caches) do
                    msgBuff = msgBuff..bytes

                    length = length + string.len(bytes)
                end

                print("[ --------- allExist ----------- length is "..length.." ]")
                parseMsg(parseMsgId,msgBuff,length)

                self._hugeMsgCache[convtbuff.pack_id] = {}
            end
        end

        return
    end
	
    parseMsg(msgId,msgBuf,msgLen,origMsg)
end

function NetworkManager:_procMessageError(errorId)
    local UserCheck = require("app.utils.logic.UserCheck")

    if errorId == MessageErrorConst.RET_HERO_BAG_FULL then
        local isFull, left, popupDlg = UserCheck.isHeroFull()
        popupDlg()
        return true
    end
    if errorId == MessageErrorConst.RET_EQUIP_BAG_FULL then
        local isFull, left, popupDlg = UserCheck.isEquipmentFull()
        popupDlg()
        return true
    end
    if errorId == MessageErrorConst.RET_TREASURE_BAG_FULL then
        local isFull, left, popupDlg = UserCheck.isTreasureFull()
        popupDlg()
        return true
    end
    if errorId == MessageErrorConst.RET_TINSTRUMENT_BAG_FULL then
        local isFull, left, popupDlg = UserCheck.isInstrumentFull()
        popupDlg()
        return true
    end
    return false
end

--
function NetworkManager:_onMessageError(ret)
    if ret ~= MessageErrorConst.RET_OK then
        --服务器返回错误消息时，清理回调信号

        G_SceneManager:clearWaitEnterSignal()

        --处理过背包已满，则不用弹提示信息了
        if self:_procMessageError(ret) == true then
            return
        end
        
        if FILTER_NET_ERROR_RET[ret] then
            return
        end
		
		if ret == 10966 and G_AssistantManager.underMultiAssistant then
			-- 如果是处于小助手逻辑中，不飘战斗冷却中的错误码
			return
		end

        local errMsg = MessageError.get(ret)
        local txt = errMsg and errMsg.error_msg or ""
        if ret == MessageErrorConst.RET_ERROR then
            --local tip = G_ConfigManager:getServerUnknownErrorTip()
            --if tip ~= nil and tip ~= "" then
                --txt = tip
            --end
			txt = Lang.get("lang_unknow_error")
        end

        if txt ~= nil and txt ~= "" then
            G_Prompt:showTip(TextHelper.fomatZoneTime(txt))
        else
            G_Prompt:showTip("Unknown ret: " .. tostring(ret))
        end
    end
end

return NetworkManager
