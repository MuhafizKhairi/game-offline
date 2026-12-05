--- author:liushiyin
--- date: 2019-12-20 14:27:05
--- des: #des#
local BaseData = require("app.data.BaseData")
local ArtifactData = class("ArtifactData", BaseData)
local ArtifactUnitData = require("app.data.ArtifactUnitData")
local ArtifactConst = require("app.const.ArtifactConst")

local schema = {}
schema["needAnimation"] = {"boolean", false} -- 章节跳转过渡动画是否需要
schema["lastOpt"] = {"number", 1} -- 上次操作
schema["autoMode"] = {"number", 0} --自动探宝模式
ArtifactData.schema = schema

function ArtifactData:ctor(properties)
     ArtifactData.super.ctor(self, properties)

	self._eventIdInfo = {}
     	self:_initStageList()
    	self._eventList = {}

    G_NetworkManager:beginCache(self.__cname)
		G_NetworkManager:add(MessageIDConst.ID_S2C_GetArtifact, handler(self, self._s2cGetArtifact))
	    G_NetworkManager:add(MessageIDConst.ID_S2C_ArtifactCall, handler(self, self._s2cArtifactCall))
	    G_NetworkManager:add(MessageIDConst.ID_S2C_ArtifactCompose, handler(self, self._s2cArtifactCompose))
	    G_NetworkManager:add(MessageIDConst.ID_S2C_ArtifactComplete, handler(self, self._s2cArtifactComplete))
	    G_NetworkManager:add(MessageIDConst.ID_S2C_ArtifactNotify, handler(self, self._s2cArtifactNotify))
	    G_NetworkManager:add(MessageIDConst.ID_S2C_ArtifactEventOp, handler(self, self._s2cArtifactEventOp))
	    G_NetworkManager:add(MessageIDConst.ID_S2C_ArtifactEventNotify, handler(self, self._s2cArtifactEventNotify))
	    G_NetworkManager:add(MessageIDConst.ID_S2C_ArtifactClear, handler(self, self._s2cArtifactClear))
	    G_NetworkManager:add(MessageIDConst.ID_S2C_ArtifactMove, handler(self, self._s2cArtifactMove))
	    G_NetworkManager:add(MessageIDConst.ID_S2C_ArtifactEventOpBegin, handler(self, self._s2cArtifactEventOpBegin))
	G_NetworkManager:endCache()

     self:_initRebelRewards()
     self:_initResData()
end

function ArtifactData:_initRebelRewards()
     local artifact_rebel_random = require("app.config.artifact_rebel_random")
     local artifact_rebel_reward = require("app.config.artifact_rebel_reward")
     self._rebelRandom = {}
     self._rebelReward = {}
     local len = artifact_rebel_random.length()
     for i = 1, len do
          local config = artifact_rebel_random.indexOf(i)
          local list = self._rebelRandom[config.id] or {}
          table.insert(list, config)
          self._rebelRandom[config.id] = list
     end

     local len2 = artifact_rebel_reward.length()
     for j = 1, len2 do
          local config = artifact_rebel_reward.indexOf(j)
          local list = self._rebelReward[config.drop_id] or {}
          table.insert(list, config)
          self._rebelReward[config.drop_id] = list
     end
end

function ArtifactData:_initResData()
     self._resBg = {}
     local artifact_stage_bg = require("app.config.artifact_stage_bg")
     local len = artifact_stage_bg.length()
     for i = 1, len do
          local config = artifact_stage_bg.indexOf(i)
          if not self._resBg[config.id] then
               self._resBg[config.id] = {}
          end
          table.insert(self._resBg[config.id], config)
     end
end

function ArtifactData:getBgResList(id)
     return self._resBg[id] or {}
end

function ArtifactData:geRebelRandom()
     return self._rebelRandom
end

function ArtifactData:getRebelReward()
     return self._rebelReward
end

function ArtifactData:clear()
     G_NetworkManager:removeCache(self.__cname)
end

function ArtifactData:reset()
end

function ArtifactData:getStageList()
     return self._listStage
end

function ArtifactData:_createTemplateUnitData(id)
     local unitData = ArtifactUnitData.new()
     local param = {}
     param.id = id
     unitData:updateData(param)
     return unitData
end

function ArtifactData:_initStageList()
     self._stageList = {}
     self._listStage = {}
     local result = {}
     local artifact = require("app.config.artifact")
     local len = artifact.length()
     for i = 1, len do
          local config = artifact.indexOf(i)
          local data = self:_createTemplateUnitData(config.id)
          table.insert(self._listStage, data)
          self._stageList["k_" .. config.id] = data
     end
end

function ArtifactData:getArtifactUnitData(id)
     return self._stageList["k_" .. id]
end

function ArtifactData:_setArtifactUnitData(data)
     local id = data.id
     local unitData = self._stageList["k_" .. id]
     if not unitData then
          unitData = ArtifactUnitData.new()
     end
     unitData:updateData(data)
     self._stageList["k_" .. id] = unitData
end

function ArtifactData:_setArtifactList(list)
     for _, data in pairs(list) do
          -- PLAN FIX 21: Pertahankan flag first=true yang baru saja di-set S2C_ArtifactNotify bila S2C_GetArtifact menyusul pada frame yang sama
          local prev = data and data.id and self._stageList["k_" .. data.id] or nil
          local keepFirst = prev ~= nil and prev:isFirst() and data.passed == true and (tonumber(data.process) or 0) == 0
          self:_setArtifactUnitData(data)
          if keepFirst then
               local unitData = self._stageList["k_" .. data.id]
               if unitData then
                    unitData:setFirst(true)
               end
          end
     end
end

function ArtifactData:_setEventdata(data)
     local id = data.event_id
     local unitData = self._eventList["k_" .. id]
     if not unitData then
          unitData = require("app.data.ArtifactEventData").new()
     end
     unitData:updateData(data)
     self._eventList["k_" .. id] = unitData
end

-- 获取未完成事件个数
function ArtifactData:getUnFinishEventCount()
     local ArtifactConst = require("app.const.ArtifactConst")
     local events = self:getEvents()
     local count = 0
     local curTime = G_ServerTime:getTime()
     for i, v in pairs(events) do
          if v:getParam() == 0 then
               local curType = v:getEvent_type()
               local endTime = v:getEndTime()
               if curType == ArtifactConst.EVENT_TYPE_GUESS_HERO then
                    local guessTime = v:getValue2()
                    endTime = guessTime > 0 and guessTime or endTime
               end
               local leftTime = endTime - curTime
               if endTime ~= 0 then
                    if leftTime > 0 then
                         count = count + 1
                    end
               else
                    count = count + 1
               end
          end
     end
     return count
end

function ArtifactData:getUnFinishEvents()
     local ArtifactConst = require("app.const.ArtifactConst")
     local events = self:getEvents()
     -- dump(events)
     local eventList = {}
     local curTime = G_ServerTime:getTime()
     for i, v in pairs(events) do
          if v:getParam() == 0 then
               local curType = v:getEvent_type()
               local endTime = v:getEndTime()
               if curType == ArtifactConst.EVENT_TYPE_GUESS_HERO then
                    local guessTime = v:getValue2()
                    endTime = guessTime > 0 and guessTime or endTime
               end
               local leftTime = endTime - curTime
               if endTime ~= 0 then
                    if leftTime > 0 then
                         table.insert(eventList, v)
                    end
               else
                    table.insert(eventList, v)
               end
          end
     end
     return eventList
end

function ArtifactData:getEvents()
     return self._eventList
end

--解决当停留在 游历事件弹框界面 发生了重连 导致 事件没设置答案bug
function ArtifactData:setEventParamById(eventId, param)
     local events = self:getEvents()
     for i, v in pairs(events) do
          if v:getEvent_id() == eventId then
               v:setParam(param)
               break
          end
     end
end

function ArtifactData:getEventById(id)
     return self._eventList["k_" .. id]
end

function ArtifactData:c2sGetArtifact()
     G_NetworkManager:send(MessageIDConst.ID_C2S_GetArtifact, {})
end

function ArtifactData:c2sArtifactCall(id)
     G_NetworkManager:send(MessageIDConst.ID_C2S_ArtifactCall, {id = id})
     self:setLastOpt(ArtifactConst.OPT_CALL)
end

function ArtifactData:c2sArtifactCompose(to_pos, from_pos, id)
     logWarn("to_pos=" .. to_pos .. " from_pos=" .. from_pos .. " id=" .. id)
     G_NetworkManager:send(
          MessageIDConst.ID_C2S_ArtifactCompose,
          {
               id = id,
               from_pos = from_pos,
               to_pos = to_pos
          }
     )
     self:setLastOpt(ArtifactConst.OPT_COMPOSE)
end

function ArtifactData:c2sArtifactComplete(id)
     G_NetworkManager:send(MessageIDConst.ID_C2S_ArtifactComplete, {id = id})
end

function ArtifactData:c2sArtifactEventOp(event_id, value1)
     G_NetworkManager:send(
          MessageIDConst.ID_C2S_ArtifactEventOp,
          {
               event_id = event_id,
               value1 = value1
          }
     )
end

function ArtifactData:c2sArtifactEventOpBegin(event_id)
     G_NetworkManager:send(
          MessageIDConst.ID_C2S_ArtifactEventOpBegin,
          {
               eventId = event_id
          }
     )
end

function ArtifactData:_s2cGetArtifact(id, message)
     if message.ret ~= 1 then
          return
     end
     local artifact_evts = rawget(message, "artifact_evts")
     local artifacts = rawget(message, "artifacts") or {}
     self:_setArtifactList(artifacts)
     self._eventList = {}
     if artifact_evts then
          for _, data in pairs(artifact_evts) do
               local artifactEventData = require("app.data.ArtifactEventData").new()
               artifactEventData:updateData(data)
               self._eventList["k_" .. artifactEventData:getEvent_id()] = artifactEventData
          end
     end
     G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_GET_INFO, message)
end

function ArtifactData:_s2cArtifactCall(id, message)
     if message.ret ~= 1 then
          G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_JUST_UPDATE)
          return
     end

     local role = rawget(message, "role")
     local pos = rawget(message, "pos")
     local id = rawget(message, "id")
     local awards = rawget(message, "awards") or {}
     local crit = rawget(message, "crit")
     local unit = self:getArtifactUnitData(id)
     if role >= unit:getConfig().remix_max then
          local roles = unit:getRoles()
          roles[pos] = 0
          unit:setRoles(roles)
     end
     G_SignalManager:dispatch(
          SignalConst.EVENT_ARTIFACT_CALL,
          {role = role, pos = pos, id = id, awards = awards, crit = crit}
     )
end

function ArtifactData:_s2cArtifactCompose(id, message)
     if message.ret ~= 1 then
          G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_JUST_UPDATE)
          return
     end

     local new_role = rawget(message, "new_role")
     local to_pos = rawget(message, "to_pos")
     local from_pos = rawget(message, "from_pos")
     local id = rawget(message, "id")
     local awards = rawget(message, "awards") or {}
     local crit = rawget(message, "crit")
     local unit = self:getArtifactUnitData(id)
     if new_role >= unit:getConfig().remix_max then
          local roles = unit:getRoles()
          roles[to_pos] = 0
          roles[from_pos] = 0
          unit:setRoles(roles)
     end
     G_SignalManager:dispatch(
          SignalConst.EVENT_ARTIFACT_COMPOSE,
          {new_role = new_role, to_pos = to_pos, from_pos = from_pos, id = id, awards = awards, crit = crit}
     )
end

function ArtifactData:addTreasereExpReward(artifactId, awards)
     for _, award in pairs(awards) do
          if award.type == 6 and award.value == 71 then -- 玲珑云华
               logError("ArtifactData:addTreasereExpReward")
               G_UserData:getUserSetting():addArtifactRewards(artifactId, award)
          end
     end
end

function ArtifactData:_s2cArtifactComplete(id, message)
     if message.ret ~= 1 then
          return
     end
     local awards = rawget(message, "awards")
     local id = rawget(message, "id")

     G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_COMPLETE, {awards = awards, id = id})
     G_UserData:getUserSetting():clearArtifactRewards(id)
end

function ArtifactData:_s2cArtifactNotify(id, message)
     local update = rawget(message, "update")
     if update then
          self:_setArtifactUnitData(update)
     end
     G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_NOTIFY)
end

function ArtifactData:_s2cArtifactEventOp(id, message)
	if message.ret ~= 1 then
	     return
	end
	local awards = rawget(message, "awards") or {}
	local param = rawget(message, "param") or 0
	local event_id = rawget(message, "event_id") or 0
	local value1 = rawget(message, "value1") or 0
	local value2 = rawget(message, "value2") or 0
	local battle_report_id = rawget(message,"battle_report_id")
	
	self._eventIdInfo[event_id] = value1
	
    G_SignalManager:dispatch(
         SignalConst.EVENT_ARTIFACT_EVENT_OP,
         {
              awards = awards,
              param = param,
              event_id = event_id,
              value1 = value1,
              value2 = value2,
              battle_report = battle_report_id
         }
    )
end

function ArtifactData:getEventIdInfo(eventId)
	return self._eventIdInfo[eventId]
end

function ArtifactData:_delEvents(dels)
    for _, id in pairs(dels) do
    	local unitData = self._eventList["k_" .. id]
        self._eventList["k_" .. id] = nil
		crashPrint("ArtifactData:_delEvents(dels)")
		if unitData then
			G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_EVENT_NOTIFY, 3, unitData:getEvent_type())
		end
    end
end

function ArtifactData:_s2cArtifactEventNotify(id, message)
     local delete = rawget(message, "delete")
     local update = rawget(message, "update")
     local insert = rawget(message, "insert")
     local awards = rawget(message, "awards")

     if delete then
          self:_delEvents(delete)
     end
     if update then
          self:_setEventdata(update)
          G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_EVENT_NOTIFY, 2, update.event_type)
     end
     if insert then
          self:_setEventdata(insert)
          G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_EVENT_NOTIFY, 1, insert.event_type)
     end
     if awards then
          G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_EVENT_NOTIFY_AWARD, awards)
     end
end

function ArtifactData:c2sArtifactMove(id, from_pos, to_pos)
     logWarn("id=" .. id .. " from_pos=" .. from_pos .. " to_pos=" .. to_pos)
     G_NetworkManager:send(
          MessageIDConst.ID_C2S_ArtifactMove,
          {
               id = id,
               from_pos = from_pos,
               to_pos = to_pos
          }
     )
end

function ArtifactData:_s2cArtifactMove(id, message)
	if message.ret ~= 1 then
		G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_MOVE_POS)
	    return
	end
	local id = rawget(message, "id")
	local from_pos = rawget(message, "from_pos")
	local to_pos = rawget(message, "to_pos")
	local role_lv = rawget(message, "role_lv")
	local unitData = self._stageList["k_" .. id]
	local roles = unitData:getRoles()
	roles[from_pos] = 0
	roles[to_pos] = role_lv
	unitData:setRoles(roles)
	G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_MOVE_POS)
end

function ArtifactData:_s2cArtifactEventOpBegin(id, message)
     if message.ret ~= 1 then
          return
     end
     local eventId = rawget(message, "eventId")
     local endTime = rawget(message, "endTime")
     local unitData = self._eventList["k_" .. eventId]
     if unitData then
          unitData:setValue2(endTime)
     end
     G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_START_GUESS_HERO, eventId, endTime)
end

-- 回收
function ArtifactData:c2sArtifactClear(id)
	G_NetworkManager:send(MessageIDConst.ID_C2S_ArtifactClear,{id = id})
end

function ArtifactData:_s2cArtifactClear(id,message)
	if message.ret ~= MessageErrorConst.RET_OK then
		return
	end
	
	local id = rawget(message,"id")
	if id then
		local unitData = self._stageList["k_" .. id]
		if unitData then
			unitData:clearRoles()
		end
	end
	
	local awards = rawget(message,"awards") or {}
	G_SignalManager:dispatch(SignalConst.EVENT_CLEAR_LEFT_ROLES,awards)
end

return ArtifactData
