--@ Module: 邮件数据类
--@ Author: Duangx
--@ Date: 2019-07-31 15:54:40

local BaseData = require("app.data.BaseData")
local MailData = class("MailData", BaseData)
local MailUnitData = require("app.data.MailUnitData")
local MailConst = require("app.scene.view.mail.MailConst")
local BlackList = require("app.utils.BlackList")

function MailData:ctor(properties)
    MailData.super.ctor(self, properties)
    self:_initData()
    self:_initListener()
end

function MailData:_initData()
    self._simpleList = {}
    self._mailList = {}
end

function MailData:_initListener()
    G_NetworkManager:beginCache(self.__cname)
    G_NetworkManager:add(MessageIDConst.ID_S2C_SendSimpleMail,handler(self, self._s2cSendSimpleMail)) --推送给前端简单邮件列表
    G_NetworkManager:add(MessageIDConst.ID_S2C_AddSimpleMail,handler(self,self._s2cAddSimpleMail))--玩家获得新邮件后端推送过来
    G_NetworkManager:add(MessageIDConst.ID_S2C_GetMail,handler(self,self._s2cGetMail))--获取邮件详细信息
    G_NetworkManager:add(MessageIDConst.ID_S2C_ProcessMail,handler(self,self._s2cProcessMail))--领取邮件回调
    G_NetworkManager:add(MessageIDConst.ID_S2C_ProcessAllMail,handler(self,self._s2cProcessAllMail))--领取全部邮件回调
    G_NetworkManager:add(MessageIDConst.ID_S2C_DelAllMail,handler(self,self._s2cDeleteReadMail))--删除已读邮件回调
    G_NetworkManager:add(MessageIDConst.ID_S2C_Mail,handler(self, self._s2cMail))--玩家发送邮件
    G_NetworkManager:endCache()
end

function MailData:reset()

end

function MailData:clear()
    G_NetworkManager:removeCache(self.__cname)
end

--清除list
function MailData:clearDetail()
    self._mailList = {}
end

function MailData:_getLang()
    local lang = Lang.lang == "cn" and "zh" or Lang.lang
    local tl = G_ConfigManager:getLang()
    local defaultLang = tl ~= "" and tl or "zh"
    defaultLang = defaultLang == "cn" and "zh" or defaultLang
    return lang, defaultLang
end

--更新简单邮件列表
function MailData:_updateSimpleList(simpleMails)
    self._simpleList = {}
    self:_addSimpleMail(simpleMails)
end

local function safeDecodeJson(val)
    if type(val) ~= "string" or val == "" then
        return nil
    end
    local ok, decoded = pcall(json.decode, val)
    if ok and type(decoded) == "table" then
        return decoded
    end
    return nil
end

--获得新邮件后更新简单邮件列表
function MailData:_addSimpleMail(simpleMails)
    if not simpleMails then
        return
    end
    local lang, defaultLang = self:_getLang()
    for i, simpleMail in pairs(simpleMails) do
        local langTitle = {}
        local langName = simpleMail.sender_name
        if simpleMail.mid == MailConst.MAIL_TYPE_GM_TEXT or simpleMail.mid == MailConst.MAIL_TYPE_AWARD then
            --需要处理多语言
            for _, v in ipairs(simpleMail.mail_title or {}) do
                local str = safeDecodeJson(v.value)
                table.insert(langTitle, {key = v.key, value = str or tostring(v.value or "")})
                if str then
                    v.value = str[lang]
                    if v.value == nil or v.value == "" then
                        v.value = str[defaultLang]
                        if v.value == nil or v.value == "" then
                            for _, s in pairs(str) do
                                if s ~= "" then
                                    v.value = s
                                    break
                                end
                            end
                        end
                    end
                else
                    v.value = tostring(v.value or "")
                end
            end
            if simpleMail.sender_name and simpleMail.sender_name ~= "" then
                langName = safeDecodeJson(simpleMail.sender_name)
                if langName then
                    simpleMail.sender_name = langName[lang]
                    if simpleMail.sender_name == nil or simpleMail.sender_name == "" then
                        simpleMail.sender_name = langName[defaultLang]
                        if simpleMail.sender_name == nil or simpleMail.sender_name == "" then
                            for _, v in pairs(langName) do
                                if v ~= "" then
                                    simpleMail.sender_name = v
                                    break
                                end
                            end
                        end
                    end
                else
                    langName = tostring(simpleMail.sender_name or "")
                end
            end
        end
        local param = {
            id = simpleMail.id,--全局id
            mid = simpleMail.mid,--模板id
            isDeal = simpleMail.is_deal,--是否处理（有附件：已领取/无附件：已读）
			isRead = simpleMail.is_read, --仅仅表示已读
            time = simpleMail.time, --时间
            mail_title = simpleMail.mail_title, --标题
            name = simpleMail.sender_name,
            langTitle = langTitle,
            langSenderName = langName
        }
        self._simpleList["k_"..simpleMail.id] = param
    end
end

--更新详细邮件列表
function MailData:_addMail(mails)
    if not mails then
        return
    end
    local lang, defaultLang = self:_getLang()
    local cl = function (it, ot)
        for _, v in ipairs(it or {}) do
            local str = safeDecodeJson(v.value)
            table.insert(ot, {key = v.key, value = str or tostring(v.value or "")})
            if str then
                v.value = str[lang]
                if v.value == nil or v.value == "" then
                    v.value = str[defaultLang]
                    if v.value == nil or v.value == "" then
                        for _, s in pairs(str) do
                            if s ~= "" then
                                v.value = s
                                break
                            end
                        end
                    end
                end
            else
                v.value = tostring(v.value or "")
            end
        end
    end
    for i, mail in pairs(mails) do
        if mail.mid == MailConst.MAIL_TYPE_GM_TEXT or mail.mid == MailConst.MAIL_TYPE_AWARD then
            --需要处理多语言
            mail.langTitle = {}
            cl(mail.mail_title, mail.langTitle)
            if mail.sender_name then
                mail.langName = {}
                cl(mail.sender_name, mail.langName)
            end
            mail.langContents = {}
            cl(mail.mail_contents, mail.langContents)
        elseif mail.mid == MailConst.MAIL_TYPE_GUILD then
            -- 门派邮件需要过滤屏蔽字
            for _, content in ipairs(mail.mail_contents) do
                content.value = BlackList.filterBlack(content.value)
            end
        end
        local unitData = MailUnitData.new()
        unitData:updateData(mail)
        local id = unitData:getId()
        self._mailList["k_"..id] = unitData
    end
end

--获取简单列表
function MailData:getSimpleList()
    return self._simpleList
end

--通过id获取具体mail信息
function MailData:getMailById(id)
    return self._mailList["k_"..id]
end

--根据简单id获取详细数据
function MailData:updateDetailBySimple()
    local ids = {}
    for k, v in pairs(self._simpleList) do
        if not self._mailList["k_"..v.id] then
            table.insert(ids, v.id)
        end
    end
    if #ids ~= 0 then
        self:c2sGetMail(ids)
    else
        G_SignalManager:dispatch(SignalConst.EVENT_MAIL_UPDATE)
    end
end

--或许详细列表
function MailData:getMailList()
    local list = {}
    for k, v in pairs(self._mailList) do
        table.insert(list, v)
    end
    return list
end


function MailData:getUnitDataById(id)
    if self._mailList["k_"..id] then
        return self._mailList["k_"..id]
    else
        self:c2sGetMail({id})
        return
    end
end

--通过id 获取simpleData
function MailData:getSimpleDataById(id)
    if self._simpleList["k_"..id] then
        return self._simpleList["k_"..id]
    else
		return nil
        --error("wrong id!")
    end
end

function MailData:changeLanguage()
    local lang, defaultLang = self:_getLang()
    -- print("defaultLang==>".. defaultLang)

    local cl = function (it, ot)
        if it then
            for _, v in ipairs(it) do
                if v.value then
                    local str = v.value[lang]
                    if str == nil or str == "" then
                        str = v.value[defaultLang]
                        -- print("str==>"..str)
                        if str == nil or str == "" then
                            for _, s in pairs(v.value) do
                                if s ~= "" then
                                    str = s
                                    break
                                end
                            end
                        end
                    end
                     -- print("str==>"..str)
                    table.insert(ot, {key = v.key, value = str})
                end
            end
        end
    end

    for i, simpleMail in pairs(self._simpleList) do
        if simpleMail.mid == MailConst.MAIL_TYPE_GM_TEXT or simpleMail.mid == MailConst.MAIL_TYPE_AWARD then
            local title = {}
            local name = simpleMail.sender_name
            -- dump(simpleMail, "simpleMail==>", 100)
            --需要处理多语言
            cl(simpleMail.langTitle, title)

            if simpleMail.langSenderName and simpleMail.langSenderName ~= "" then
                local str = simpleMail.langSenderName[lang]
                if str == nil or str == "" then
                    str = simpleMail.langSenderName[defaultLang]
                    -- print("str==>"..str)
                    if str == nil or str == "" then
                        for _, s in pairs(simpleMail.langSenderName) do
                            if s ~= "" then
                                str = s
                                break
                            end
                        end
                    end
                end
                -- print("str==>"..str)
                name = str
            end
            self._simpleList["k_"..simpleMail.id].mail_title = title
            self._simpleList["k_"..simpleMail.id].name = name
        end
    end

    -- dump(self._mailList, "self._mailList==>", 100)
    for k, mail in pairs(self._mailList) do
        if mail:getMid() == MailConst.MAIL_TYPE_GM_TEXT or mail:getMid() == MailConst.MAIL_TYPE_AWARD then
            -- dump(mail, "mail==>", 100)
            local ct = {}
            cl(mail:getLangContents(), ct)
            if #ct > 0 then
                mail:setMail_contents(ct)
            end

            local name = {}
            cl(mail:getLangName(), name)
            if #name > 0 then
                mail:setSender_name(name)
            end

            local title = {}
            cl(mail:getLangTitle(), title)
            if #title > 0 then
                mail:setMail_title(title)
            end
        end
    end
end

--因为简单列表是由后端推送，已读状态并不会更新，所以需要自己修改已读状态
-- message Mail {
-- 	required uint64 id = 1;//邮件全局id
-- 	required uint64 sender_id = 2;//发送方
-- 	required uint32 mid = 3;//邮件模板id
-- 	required uint32 time = 4;//邮件时间戳
-- 	repeated KvPair mail_contents = 5;//邮件内容
-- 	repeated KvPair mail_title = 6;//邮件标题
-- 	repeated KvPair sender_name = 7;//邮件发送者
-- 	repeated Award awards = 8;//邮件奖励
-- 	optional bool is_deal = 9;//是否处理
-- 	optional bool is_read = 10;// 是否已读
-- }
function MailData:_updateSimpleReadStatus(mails)
	if not mails then
		return 
	end
    for i, mail in pairs(mails) do
        local id = mail.id
        self._simpleList["k_"..id].isRead = mail.is_read
        self._simpleList["k_"..id].isDeal = mail.is_deal
    end
end




------------------协议部分------------------

--推送给前端简单邮件列表
function MailData:_s2cSendSimpleMail(id, message)
    logWarn("******* _s2cSendSimpleMail")
    local simpleMails = rawget(message, "mails")
    local lastReadMailId = rawget(message, "last_mail_id")
    self:_updateSimpleList(simpleMails)

    G_SignalManager:dispatch(SignalConst.EVENT_REFRESH_MORE_BUTTON_RED_POINT)
    G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
end

--玩家获得新邮件后端推送过来
function MailData:_s2cAddSimpleMail(id, message)
    local simpleMails = rawget(message, "mails")
    self:_addSimpleMail(simpleMails)
    for i, simpleMail in pairs(simpleMails) do
        -- local param = {
        --     id = simpleMail.id,--全局id
        --     mid = simpleMail.mid,--模板id
        --     isDeal = simpleMail.is_deal,--是否处理（有附件：已领取/无附件：已读）
        --     time = simpleMail.time, --时间
        --     mail_title = simpleMail.mail_title, --标题
        --     name = simpleMail.sender_name
        -- }
        local MAIL_TYPE_GUILD_KICK = 107 --门派被踢
        if simpleMail.mid == MAIL_TYPE_GUILD_KICK then
            G_SignalManager:dispatch(SignalConst.EVENT_MAIL_GUILD_KICK_ADD)
        end
    end
    --发送事件告知ui层
    G_SignalManager:dispatch(SignalConst.EVENT_MAIL_ADD)

    G_SignalManager:dispatch(SignalConst.EVENT_REFRESH_MORE_BUTTON_RED_POINT)
    G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
end

--请求邮件的详细信息
function MailData:c2sGetMail(ids)
    assert(type(ids) == "table","expected table in getMail get "..type(ids)) 
    G_NetworkManager:send(MessageIDConst.ID_C2S_GetMail, {
		ids = ids,
	})
end

-- message S2C_GetMail {
-- 	required uint32 ret = 1;
-- 	repeated Mail mails = 2;
-- }
--获得邮件的详细信息
function MailData:_s2cGetMail(id, message)
    local ret = rawget(message, "ret") 
    if ret ~= 1 then
        error("error in getMail")
    end
    local mails = rawget(message, "mails")
    self:_addMail(mails)
    self:_updateSimpleReadStatus(mails)
    G_SignalManager:dispatch(SignalConst.EVENT_MAIL_UPDATE)

    G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
end

-- //领取领奖邮件 或者查看普通邮件
-- message C2S_ProcessMail {
-- 	required uint64 id = 1;//邮件全局id
-- }
--领取邮件奖励/无奖励邮件阅读
function MailData:c2sProcessMail(id)
    if not id then
        return
    end
    G_UserData:getAttr():recordPower()
    G_NetworkManager:send(MessageIDConst.ID_C2S_ProcessMail, {
		id = id,
	})
end

-- message S2C_ProcessMail {
-- 	required uint32 ret = 1;
-- 	required uint64 id = 2;//邮件全局id
-- 	optional bool del = 3;//是否删除掉--暂时不存在阅后即焚，所以忽略这个字段
-- }
--阅读邮件/领取奖励 后回调
function MailData:_s2cProcessMail(id, message)
    local ret = rawget(message, "ret")
    if ret ~= 1 then
        return
    end
    local id = rawget(message, "id")
	local awards = rawget(message, "awards") or {}
    if self._simpleList["k_"..id] then
        self._simpleList["k_"..id].isDeal = true
        self._simpleList["k_"..id].isRead = true
    end
    if self._mailList["k_"..id] then
        self._mailList["k_"..id]:setIs_deal(true)
        if awards and #awards > 0 then
            self._mailList["k_"..id]:setAwards(awards)
        end
		
        -- self:c2sGetMail({id})
    end
    --发送事件告知ui层
    G_SignalManager:dispatch(SignalConst.EVENT_MAIN_CITY_CHECK_BTNS)
    G_SignalManager:dispatch(SignalConst.EVENT_MAIL_PROCESS, id)
    G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE)
    G_SignalManager:dispatch(SignalConst.EVENT_REFRESH_MORE_BUTTON_RED_POINT)
    G_SignalManager:dispatch(SignalConst.EVENT_CHANGE_HERO_FORMATION_SUCCESS)
end

-- //一键领取
-- message C2S_ProcessAllMail {
-- 	repeated uint64 ids = 1;//一键领取的所有邮件的ID

-- }
--领取全部未领取奖励
function MailData:c2sProcessAllMail(ids)
    if #ids == 0 then
        return
    end
    
    G_UserData:getAttr():recordPower()
    G_NetworkManager:send(MessageIDConst.ID_C2S_ProcessAllMail, {
		ids = ids,
	})
end

-- message S2C_ProcessAllMail {
-- 	required uint32 ret = 1;
-- 	repeated uint64 ids = 2; //返回信息
-- 	repeated Award awards = 3;//邮件奖励
-- }
--一键领取回调
function MailData:_s2cProcessAllMail(id, message)
    local ret = rawget(message, "ret")
    if ret ~= 1 then
        return
    end

    local ids = rawget(message, "ids")
    if ids and type(ids) == "table" then
        for i, id in pairs(ids) do
            self._simpleList["k_"..id].isDeal = true
            self._simpleList["k_"..id].isRead = true
            if self._mailList["k_"..id] then
                self._mailList["k_"..id]:setIs_deal(true)
				self._mailList["k_"..id]:setIs_read(true)
            end
        end
    end
    local awards = rawget(message, "awards")
    --发送事件告知ui层
    G_SignalManager:dispatch(SignalConst.EVENT_MAIN_CITY_CHECK_BTNS)
    G_SignalManager:dispatch(SignalConst.EVENT_MAIL_PROCESS_ALL_REWARD, awards)
    G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE)
    G_SignalManager:dispatch(SignalConst.EVENT_REFRESH_MORE_BUTTON_RED_POINT)
    G_SignalManager:dispatch(SignalConst.EVENT_CHANGE_HERO_FORMATION_SUCCESS)
end


-- //批量删除邮件
-- message C2S_DelAllMail {
-- 	repeated uint64 ids = 1;//批量删除邮件D
-- }
--删除已读邮件
function MailData:deleteReadMail()
    local ids = {}
    for i, simpleMail in pairs(self._simpleList) do
        if simpleMail.isDeal then
            table.insert(ids, simpleMail.id)
        end
    end
    

    G_NetworkManager:send(MessageIDConst.ID_C2S_DelAllMail, {
		ids = ids,
	})
end

function MailData:c2sDelAllMail(id)
    local ids = {id}
    G_NetworkManager:send(MessageIDConst.ID_C2S_DelAllMail, {
		ids = ids,
	})
end

-- message S2C_DelAllMail {
-- 	required uint32 ret = 1;
-- 	repeated uint64 ids = 2; //返回信息
-- }
--删除已读邮件回调
function MailData:_s2cDeleteReadMail(id, message)
	--print("[ MailData:_s2cDeleteReadMail ]")
	--dump(message,nil,100)
    local ret = rawget(message, "ret")
    if ret ~= 1 then
        return
    end
	
	--print("[ MailData:_s2cDeleteReadMail 111 ]")
	--dump(self._simpleList,nil,100)

    local ids = rawget(message, "ids")
    if ids and type(ids) == "table" then
        for i, id in pairs(ids) do
            self._simpleList["k_"..id] = nil
            self._mailList["k_"..id] = nil
        end
    end
	
	--print("[ MailData:_s2cDeleteReadMail 222 ]")
	--dump(self._simpleList,nil,100)
    --发送事件告知ui层
    G_SignalManager:dispatch(SignalConst.EVENT_MAIL_DELETE, id)

    -- 删除邮件后，派发消息，刷新邮件红点
    G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE)
	G_SignalManager:dispatch(SignalConst.EVENT_MAIN_CITY_CHECK_BTNS)
	G_SignalManager:dispatch(SignalConst.EVENT_REFRESH_MORE_BUTTON_RED_POINT)
end

--给玩家发送邮件
--<uid 收件方的uid(0为发给本军团),content 邮件内容>
function MailData:c2sMail(uid,title,content)
    G_NetworkManager:send(MessageIDConst.ID_C2S_Mail, {uid = uid,title = title,content = content})
end

function MailData:_s2cMail(id, message)
    if message.ret ~= MessageErrorConst.RET_OK then
         return
     end
     G_SignalManager:dispatch(SignalConst.EVENT_MAIL_ON_SEND_MAIL,message)

     G_SignalManager:dispatch(SignalConst.EVENT_REFRESH_MORE_BUTTON_RED_POINT)
     G_SignalManager:dispatch(SignalConst.EVENT_MAIN_MENU_LEFT_BOTTOM_ICON)
 end

--------------------------------------------

function MailData:hasRedPoint()
    --print("[ MailData:hasRedPoint ]")
	--dump(self._simpleList,nil,100)
    for i, simpleMail in pairs(self._simpleList) do
        --print("[ mail i"..i..", isDeal "..tostring(simpleMail.isDeal)..", isRead "..tostring(simpleMail.isRead).." ]")
        if not simpleMail.isDeal or not simpleMail.isRead then
            return true
        end
    end

    return false
end

return MailData