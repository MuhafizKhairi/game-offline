--@ Module: 创建军团
--@ Author: Duangx
--@ Date: 2019-12-24 17:07:33

local BlackList     = require("app.utils.BlackList")
local PopupBase = require("app.ui.popup.PopupBase")
local PopupGuildCreate = class("PopupGuildCreate", PopupBase)
local GuildFlagCell = require("app.scene.view.guild.GuildFlagCell")
-- local LogicCheckHelper = require("app.utils.LogicCheckHelper")
local UserDataHelper = require("app.utils.UserDataHelper")
local UIHelper = require("yoka.utils.UIHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local FLAG_NUM = 5
local TextHelper = require("app.utils.TextHelper")
local GuildConst = require("app.scene.view.guild.GuildConst")
local LangUtils = require("app.utils.LangUtils")
local UTF8 = require("app.utils.UTF8")

local NAME_LENGTH = 12
local CHECK_LEN_TYPE = 1

PopupGuildCreate.inputName = ""
PopupGuildCreate.isNo = false

function PopupGuildCreate:ctor()
    local resource = {
        file = Path.getCSB("PopupGuildCreate", "guild"),
        binding = {
            _panelCondition0 = {
                events = {{event = "touch", method = "_onCheckBoxClicked0"}}
            },
            _panelCondition1 = {
                events = {{event = "touch", method = "_onCheckBoxClicked1"}}
            },
            _panelCondition2 = {
                events = {{event = "touch", method = "_onCheckBoxClicked2"}}
            },
            _btnOk = {
                events = {{event = "touch", method = "_onOkClick"}}
            }
        }
    }
	self:setName("PopupGuildCreate")
    PopupGuildCreate.super.ctor(self, resource)
end

function PopupGuildCreate:onCreate()
	NAME_LENGTH = LangUtils.isInternational() and 12 or 6
	CHECK_LEN_TYPE = LangUtils.isInternational() and 1 or 2
	
    self:_initUI()
    self:_updateConditionSelect(0)
    --self._commonTop:updateUI(require("app.const.TopBarStyleConst").CREATE_GUILD)
    self._commonTop:setVisible(false)
end

function PopupGuildCreate:onEnter()
    self:setVisible(PopupGuildCreate.isNo == false)
    self:scheduleUpdateWithPriorityLua(handler(self, self._update), 0)

    self:_initListener()
end

function PopupGuildCreate:_update(dt)
    local myGuild = G_UserData:getGuild():getMyGuild()
    self:setVisible(not myGuild.id or myGuild.id == 0)
    if myGuild.id and myGuild.id > 0 then
        self:unscheduleUpdate()
        local actions   = {}
        actions[1]      = cc.DelayTime:create(0.02)
        actions[2]      = cc.CallFunc:create(function()
            self:close()
        end)
        self:runAction(cc.Sequence:create(actions))
    end
end

function PopupGuildCreate:_initListener()
    G_SignalManager:beginCache(self)
    G_SignalManager:add(SignalConst.EVENT_GUILD_SELECT_FLAG, handler(self, self._onFlagSelect))
	G_SignalManager:add(SignalConst.EVENT_GUILD_CREATE_FAILED, handler(self,self._onEventGuildCreateFailed))
    G_SignalManager:endCache()
end

function PopupGuildCreate:onExit()
    self:unscheduleUpdate()
    G_SignalManager:removeCache(self)
end

function PopupGuildCreate:_onFlagSelect(state, index)
    self._icon = index
    for i = 1, FLAG_NUM do
        self._itemList[i]:setSelect(index == i)
    end
    local icon = Path.getGuildFlagRes("flagBig"..index)
    self._imageFlag:loadTexture(icon)
    self._imageFlag:setVisible(true)
end

function PopupGuildCreate:_initUI()
    self._textTip:setString(Lang.get("lang_guild_need_res_tip"))
    -- self._commonBg:setImageTitleVisible(false)
    self._inputTxt:setString(Lang.get("guild_create_input_holder"))
    UIHelper.adaptLabelContent3(self._inputTxt, 225, 20)
    self._inputTxt:setColor(Colors.getConfigColor("a10"))
    -- self:_adaptEditButton()
    self._textBigName:setString("")
    self._cost = G_Parameter:get("guild_found")
    self._commonBg:setTitle(Lang.get("guild_btn_create"))
    -- self._commonBg:setCloseButtonLocalZOrder(1)
    self._commonBg:addCloseEventListener(handler(self, self._onCancelClick))
    self._btnOk:setString(Lang.get("lang_btn_create"))
    local num = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, 7002)
    self._nodeCost:updateUI(TypeConvertHelper.TYPE_ITEM, 7002, self._cost,22)
    self._nodeCost:setCount(num, tonumber(self._cost))
    self._nodeCost:setFontColor(Colors.getConfigColor("a1"))
    local width = self._nodeCost:getContentWidth()
    local x = self._btnOk:getPositionX() - width
    self._nodeCost:setPositionX(x)
    local InputUtils = require("app.utils.InputUtils")
    self._editBox =
        InputUtils.createInputView(
        {
            bgPanel = self._panelInput,
            fontSize = 22,
            fontColor = Colors.getConfigColor("a4"),
            placeholderFontColor = Colors.getConfigColor("a14"),
            placeholder = Lang.get("guild_input_holder"),
            maxLength = NAME_LENGTH,
            inputEvent = handler(self, self._inputEvent),
			checkLenType = CHECK_LEN_TYPE,
			maxLenTip = Lang.get("lang_max_len_tip_input",{len = NAME_LENGTH}),
        }
    )
    self._editBox:setOpacity(0)
    --falgList
    self._imageFlag:setVisible(false)
    self._itemList = {}
    for i = 1, FLAG_NUM do
        local item = GuildFlagCell.new(i)
        self._itemList[i] = item
        self._listView:pushBackCustomItem(item)
    end
    self:_onFlagSelect(nil, 1)
    self._panelInput:setVisible(true)

    UIHelper.adaptLabelContent(self._TextName, 100, 64, nil, cc.TEXT_ALIGNMENT_LEFT)
    UIHelper.adaptLabelContent(self._TextLevel, 100, 64, nil, cc.TEXT_ALIGNMENT_LEFT)
    UIHelper.adaptLabelContent(self._TextRule, 100, 64, nil, cc.TEXT_ALIGNMENT_LEFT)
    UIHelper.adaptLabelContent(self._TextFlag, 100, 64, nil, cc.TEXT_ALIGNMENT_LEFT)
    UIHelper.adaptLabelContentNoSplit(self._TextCondition1, 100, 64, nil, cc.TEXT_ALIGNMENT_LEFT)
    UIHelper.adaptLabelContentNoSplit(self._TextCondition2, 100, 64, nil, cc.TEXT_ALIGNMENT_LEFT)
    UIHelper.adaptLabelContentNoSplit(self._TextCondition3, 100, 64, nil, cc.TEXT_ALIGNMENT_LEFT)

    if PopupGuildCreate.inputName ~= "" then
        self._editBox:setText(PopupGuildCreate.inputName)
        self._inputTxt:setString(PopupGuildCreate.inputName)
        self._inputTxt:setColor(Colors.getConfigColor("a2"))
        UIHelper.adaptLabelContent3(self._inputTxt, 225, 20)
    end

    if require("app.utils.LangUtils").isChinese() then
		self._nodeLanguage:setVisible(false)
		self._nodeLevel:setPositionY(0)
        self._selectLang = Lang.CN
    else
        self:_initNodeLanguage()
	end
end

-- 初始化语言设置项
function PopupGuildCreate:_initNodeLanguage()
    self._btnLanguage:addClickEventListener(handler(self, self._onClickLanguageChoose))
    self._panelLanguage:addClickEventListener(handler(self, self._onClickLanguagePanel))

    -- 这里默认写死就行，不存在多语言翻译问题
    self._selectLang = Lang.lang
    self._textLanguage2:setString(Lang.langName[Lang.lang])
    self._textLanguage:setString(Lang.get("lang_common_guild_language"))
	UIHelper.adaptLabelContent(self._textLanguage, 100, 64)

    local GuildLanguageCell = require("app.scene.view.guild.GuildLanguageCell")
    -- 首次才初始化
    self._chooseList = {}
    self._imgLanguageChoose:setVisible(false)
    self._panelLanguage:setVisible(false)
    local node = display.newNode()
    local height = 0
    local langs = string.split(G_ConfigManager:getLangs(), "|")
    for index, lang in ipairs(langs) do
        local cell = GuildLanguageCell.new({name = Lang.langName[lang], type = lang, isSelect = self._selectLang == lang}, handler(self, self._refreshLanguage))
        node:addChild(cell)

        height = height + cell:getContentSize().height
        cell:setPositionY(-height)

        table.insert(self._chooseList, cell)
    end

    self._imgLanguageChoose:setContentSize(cc.size(self._imgLanguageChoose:getContentSize().width,height + 6))
    self._imgLanguageChoose:addChild(node)
    node:setPositionY(height + 3)
end

function PopupGuildCreate:_onClickLanguageChoose()
    self._imgLanguageChoose:setVisible(true)
    self._panelLanguage:setVisible(true)
end

function PopupGuildCreate:_onClickLanguagePanel()
    self._imgLanguageChoose:setVisible(false)
    self._panelLanguage:setVisible(false)
end

function PopupGuildCreate:_refreshLanguage(lang)
    self._imgLanguageChoose:setVisible(false)
    self._panelLanguage:setVisible(false)
    self._textLanguage2:setString(Lang.langName[lang])
    self._selectLang = lang
    for index, cell in ipairs(self._chooseList) do
        cell:updateChooseState(lang)
    end
end

function PopupGuildCreate:_inputEvent(event, edit)
    if event == "changed" then
        -- self:_clearTempData()
    elseif event == "ended" then
        local content = self._editBox:getText() --:getString()
        print("contetnt " .. content)
        local shortName = UIHelper.shortForString(content, 2)
        print("shortName " .. shortName)
        self._textBigName:setString(shortName)
        if content == "" then
            self._inputTxt:setString(Lang.get("guild_create_input_holder"))
            self._inputTxt:setColor(Colors.getConfigColor("a10"))
            -- self._textName:setColor(Colors.getConfigColor("a14"))
        else
			--local check,text = TextHelper.checkNameTextLen(edit:getText(),12)
			--if not check then
			--	edit:setText(text)
			--	G_Prompt:showTip(Lang.get("lang_max_len_tip_input",{len = 12}))
			--end
            self._inputTxt:setString(edit:getText())
            self._inputTxt:setColor(Colors.getConfigColor("a2"))
        end
    -- local len = UTF8.utf8len(content)
    -- self._textInput:setString(content)
    end
    UIHelper.adaptLabelContent3(self._inputTxt, 225, 20)
end

function PopupGuildCreate:_onCheckBoxClicked0(sender)
    if self._selectConDition == 0 then
        return
    end
    self:_updateConditionSelect(0)
end

function PopupGuildCreate:_onCheckBoxClicked1(sender)
    if self._selectConDition == 1 then
        return
    end

    self:_updateConditionSelect(1)
end

function PopupGuildCreate:_onCheckBoxClicked2(sender)
    if self._selectConDition == 2 then
        return
    end

    self:_updateConditionSelect(2)
end

function PopupGuildCreate:_updateConditionSelect(index)
    self._selectConDition = index
    for i = 0, 2 do
        self["_imageArrow" .. i]:setVisible(false)
    end
    self["_imageArrow" .. self._selectConDition]:setVisible(true)
    if self._selectConDition == 2 then
        self._selectNode:setEnabled(false)
    else
        self._selectNode:setEnabled(true)
    end
end

-- function PopupGuildCreate:_adaptEditButton()
--     local width = self._btnEdit:getContentSize().width
--     local size = self._textName:getContentSize()
--     local x = self._textName:getPositionX()
--     x = x + size.width + 17 + width / 2 
--     self._btnEdit:setPositionX(x)
--     self._btnEdit:setVisible(true)
-- end

function PopupGuildCreate:_onCancelClick()
    self:close()
end

-- function PopupGuildCreate:_onEditClick()
--     self._panelInput:setVisible(true)
--     self._btnEdit:setVisible(false)
--     self._textName:setString("")
-- end

function PopupGuildCreate:_onOkClick()
    -- --先判断有没有足够资源
    -- local UserDataHelper = require("app.utils.UserDataHelper")
    -- local TypeConvertHelper = require("app.utils.TypeConvertHelper")
    -- local DataConst = require("app.const.DataConst")
    -- local myValue = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_RESOURCE, DataConst.RES_DIAMOND)
    -- if myValue < tonumber(self._cost) then
    --     G_Prompt:showTip(Lang.get("guild_not_enough_to_create"))
    --     return
    -- end
    local guild_name = self._editBox:getText()
    if type(guild_name) == "string" then
        guild_name = guild_name:gsub("^%s+", ""):gsub("%s+$", "")
    end
    --不取名不能创建
    if guild_name == "" or guild_name == nil then
        G_Prompt:showTip(Lang.get("guild_name_can_not_be_empty"))
        return
    end

    if BlackList.isMatchText(guild_name) then
        G_Prompt:showTip(Lang.get("txt_check_error_black_word"))
        return
    end
	
	UTF8.loadFont()
	local valid = UTF8.isValidStringWithFont(guild_name)
	if not valid then
		G_Prompt:showTip(Lang.get("lang_utf8_invalid"))
		return
	end

    if string.find(guild_name, " ") then
        G_Prompt:showTip(Lang.get("lang_guild_create_no_blank_tip"))
        return
    end

	if LangUtils.isInternational() then
		--取名超过12个字符不能创建
		local check = TextHelper.checkNameTextLen(guild_name,NAME_LENGTH)
		if not check then
			G_Prompt:showTip(Lang.get("guild_name_can_not_more_than_six"))
			--G_Prompt:showTip(Lang.get("lang_max_len_tip_input",{len = 12}))
			return
		end
	else
		local check = TextHelper.checkNameTextLen2(guild_name,NAME_LENGTH)
		if not check then
			G_Prompt:showTip(Lang.get("lang_max_len_tip_input",{len = NAME_LENGTH}))
			return
		end
	end

    -- local BlackList = require("app.utils.BlackList")
    -- if BlackList.isMatchText(guild_name) then
    --     G_Prompt:showTip(Lang.get("lang_name_have_mingan"))
    --     return
    -- end
    local costFunc = function (autoBuys)
        local icon = self._icon
        local limit_lv = self._selectNode:getAmount()
        local limit_st = self._selectConDition
        local language = GuildConst.severLangConst1[self._selectLang] or 0
        G_UserData:getGuild():c2sCreateGuild(guild_name, icon, limit_lv, limit_st, autoBuys, language)
    end
    local num = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, 7002)
    if num > 0 then
        costFunc()
    else
        local popup = require("app.ui.popup.PopupItemGuider").new()
	    popup:updateUI(TypeConvertHelper.TYPE_ITEM, 7002)
	    popup:openWithAction()
        popup:setCloseCallback(function ()
            --此时可能会获得掌门令，刷新一下数量
            local num = UserDataHelper.getNumByTypeAndValue(TypeConvertHelper.TYPE_ITEM, 7002)
            self._nodeCost:setCount(num, tonumber(self._cost))
        end)
        PopupGuildCreate.inputName = guild_name
    end
end

function PopupGuildCreate:_onEventGuildCreateFailed(event,msgResult)
	self._editBox:setText(msgResult)
	self._inputTxt:setString(msgResult)
end

return PopupGuildCreate
