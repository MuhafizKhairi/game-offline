--跑马灯数据
--@Author:Conley

local FunctionCheck = require("app.utils.logic.FunctionCheck")
local BaseData = require("app.data.BaseData")
local RollNoticeConst = require("app.const.RollNoticeConst")
local ChatConst = require("app.const.ChatConst")
local PaoMaDeng = require("app.config.paomadeng")
local BulletScene = require("app.config.bullet_screen")
local RollNoticeData = class("RollNoticeData", BaseData)
local schema = {}
RollNoticeData.schema = schema

function RollNoticeData:ctor(properties)
    RollNoticeData.super.ctor(self, properties)

    self._systemMsgList = {}

    -- 不接收 自己 的跑马灯
    self._notRecieveSelfIds = {
        
    }

    --这里协议比较简单，就不做begin end了
    self._s2cRollNoticeListener =
        G_NetworkManager:add(MessageIDConst.ID_S2C_RollNotice, handler(self, self._s2cRollNotice))
    self._signalRecvFlushData =
        G_SignalManager:add(SignalConst.EVENT_RECV_FLUSH_DATA, handler(self, self._onEventRecvFlushData))
end

-- 清除
function RollNoticeData:clear()
    self._s2cRollNoticeListener:remove()
    self._s2cRollNoticeListener = nil

    self._signalRecvFlushData:remove()
    self._signalRecvFlushData = nil
end

-- 重置
function RollNoticeData:reset()
    self._systemMsgList = {}
end

function RollNoticeData:_onEventRecvFlushData()
    self:addFirstRollNotice()
end

function RollNoticeData:addFirstRollNotice()
    --这时候确保了ChatData已经创建
    --local rollMsg = {msg = "恭喜#name#在酒馆中抽中#hero#！",noticeType = 2,param = "727514|1|0,张角|2|5",sendId = 0}
    if #self._systemMsgList > 0 then
        return
    end
    local rollMsg = {msg = Lang.get("system_msg"), noticeType = RollNoticeConst.NOTICE_TYPE_GM, param = "", sendId = 0}
    rollMsg.send_time = 0
    local originalMsg = {noticeId = -1}
    self:_onAddNewMessage(rollMsg,nil,originalMsg)
end

function RollNoticeData:_s2cRollNotice(id, message)
    print("[ RollNoticeData:_s2cRollNotice ]")
    --if self:_checkPaomadengValid() then
        --self:pullMsg(message, true)
    --else
        --print("[ 等级不够，跑马灯不显示 ]")
    --end
	self:pullMsg(message, true)
	
	G_SignalManager:dispatch(SignalConst.EVENT_RECV_PAOMADENG, message)
end

function RollNoticeData:_checkPaomadengValid()
	if OFFLINE_MODE then
		if G_TutorialManager and G_TutorialManager.isDoingStep and G_TutorialManager:isDoingStep() then
			return false
		end
		local base = G_UserData and G_UserData.getBase and G_UserData:getBase()
		local named = base and ((base:getChange_name_count() or 0) >= 1 or (base:getLevel() or 1) >= 3)
		if named then
			return true
		end
	end
	local chatValid = self:_checkChatValid()
	
	-- 判断首章主线是否通关
	local ChapterDataHelper = require("app.data.chapter.ChapterDataHelper")
	local mainFirstFinish = ChapterDataHelper.isMainFirstFinish()
	
	return chatValid and mainFirstFinish
end

function RollNoticeData:_checkChatValid()
	if OFFLINE_MODE then
		return true
	end
	local valid = false
	local platform          = G_NativeAgent:getNativeType()
	if platform == "win32" or platform == "windows" then
		valid = true
	else
		if G_GameAssetManager:isExtraAssetExist() then
			valid = true
		end
	end
	return valid
end

function RollNoticeData:pullMsg(message, notify, isChatCache)
    -- dump(message, "RollNoticeData:pullMsg==>", 100)
    if RollNoticeConst.NOTICE_TYPE_GM ~= message.notice_type and message.notice_id == 0 then
        local msg = rawget(message, "msg")
        local noticeType = rawget(message, "notice_type")
        local noticeId = rawget(message, "notice_id")
        assert(
            nil,
            string.format("RollNoticeData test %s %s %s", tostring(msg), tostring(noticeType), tostring(noticeId))
        )
        return
    end

    local location = rawget(message, "location") or {}
    local rollMsg = {msg = nil, noticeType = message.notice_type, param = "", sendId = message.send_id}
    rollMsg.send_time = message.send_time
    if RollNoticeConst.NOTICE_TYPE_GM == message.notice_type then
        local msg = json.decode(message.msg)
        rollMsg.msg = msg[Lang.lang == "cn" and "zh" or Lang.lang]
        if not rollMsg.msg or rollMsg.msg == "" then
            for _, v in pairs(msg) do
                if v ~= "" then
                    rollMsg.msg = v
                    break
                end
            end
        end
        if not rollMsg.msg or rollMsg.msg == "" then
            return
        end
    else
        local PaoMaDeng = require("app.config.paomadeng")
        local cfg = PaoMaDeng.get(message.notice_id)
        assert(cfg, "paomadeng not find id " .. tostring(message.notice_id))

        rollMsg.msg = cfg.description
        rollMsg.param = message.msg
        rollMsg.noticeId = message.notice_id
    end

    for k, v in ipairs(location) do
        if v == RollNoticeConst.ROLL_POSITION_ROLL_MSG then
            if self:_checkPaomadengValid() then
                if not isChatCache then
                    G_SignalManager:dispatch(SignalConst.EVENT_ROLLNOTICE_RECEIVE, rollMsg)
                end
            end
        end

        if v == RollNoticeConst.ROLL_POSITION_CHAT_MSG then
			if self:_checkChatValid() then
				local originalMsg = {noticeId = rollMsg.noticeId}
				if RollNoticeConst.NOTICE_TYPE_GM == message.notice_type then
					originalMsg.msg = json.decode(message.msg)
				end
				self:_onAddNewMessage(rollMsg, notify, originalMsg)
			end
        end
    end
end

function RollNoticeData:_isMsgInNotRecieveSelfIdsList(rollMsg)
    local isSelf = rollMsg.sendId and G_UserData:getBase():getId() == rollMsg.sendId --自己不用显示
    print("___________________RollNoticeService:_isMsgInNotRecieveSelfIdsList", isSelf, rollMsg.noticeId)
    if isSelf and rollMsg.noticeId and table.indexof(self._notRecieveSelfIds, rollMsg.noticeId) ~= false then
        return true
    end
    return false
end

function RollNoticeData:_onAddNewMessage(newMsg, notify,originalMsg)
    if self:_isMsgInNotRecieveSelfIdsList(newMsg) then --不接受
        return
    end
    local chatMsgData = G_UserData:getChat():createChatMsgDataBySysMsg(newMsg,originalMsg)
    self._systemMsgList[#self._systemMsgList + 1] = chatMsgData
    if #self._systemMsgList > ChatConst.MAX_MSG_CACHE_NUM[ChatConst.CHANNEL_SYSTEM] then
        table.remove(self._systemMsgList, 1)
    end
    if newMsg and notify then
        G_SignalManager:dispatch(SignalConst.EVENT_SYSTEM_MSG_RECEIVE, chatMsgData)
    end

    return newMsg
end

--添加刚登录时服务器下发的之前的系统消息
function RollNoticeData:addInitMessage(newMsg)
	self._systemMsgList[#self._systemMsgList + 1] = newMsg
	if #self._systemMsgList > ChatConst.MAX_MSG_CACHE_NUM[ChatConst.CHANNEL_SYSTEM] then
		table.remove(self._systemMsgList, 1)
	end
end

function RollNoticeData:getSystemMsgList()
    return self._systemMsgList
end

function RollNoticeData:changeLanguage()
    for index, chatMsgData in ipairs(self._systemMsgList) do
        local originalSysMsg = chatMsgData:getOriginalSysMsg()
        if originalSysMsg.noticeId then
            if originalSysMsg.noticeId == -1 then
                local rollMsg = {msg = Lang.get("system_msg"), noticeType = RollNoticeConst.NOTICE_TYPE_GM, param = "", sendId = 0}
                rollMsg.send_time = 0
                chatMsgData:setSysMagEx(rollMsg)
            else
                local sysMsg = chatMsgData:getSysMsg()
                local PaoMaDeng = require("app.config.paomadeng")
                local cfg = PaoMaDeng.get(originalSysMsg.noticeId)
                assert(cfg, "paomadeng not find id " .. tostring(originalSysMsg.noticeId))

                sysMsg.msg = cfg.description
                chatMsgData:setSysMagEx(sysMsg)
            end
        elseif originalSysMsg.msg then
            local msg = originalSysMsg.msg[Lang.lang == "cn" and "zh" or Lang.lang]
            if msg and msg ~= "" then
                local sysMsg = chatMsgData:getSysMsg()
                sysMsg.msg = msg
                chatMsgData:setSysMagEx(sysMsg)
            end
		elseif originalSysMsg.content then
			
			if chatMsgData:getSysMsg().isNotice then
				
				local sysMsg = chatMsgData:getSysMsg()
				
				local constr = string.split(originalSysMsg.content,"|")
				if constr[1] == ChatConst.CHAT_FROM_NOTICE then
					local cfg = PaoMaDeng.get(tonumber(constr[2]))
					sysMsg.msg = cfg.description
					chatMsgData:setSysMagEx(sysMsg)
				end

				if constr[1] == ChatConst.CHAT_FROM_BULLLET then
					local cfg = BulletScene.get(tonumber(constr[2]))
					sysMsg.msg = cfg.text
					chatMsgData:setSysMagEx(sysMsg)
				end
				
			end

        end
    end
end

return RollNoticeData
