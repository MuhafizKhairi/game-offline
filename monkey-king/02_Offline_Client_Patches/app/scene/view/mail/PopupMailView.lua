--@ Module: 邮件弹窗
--@ Author: Duangx
--@ Date: 2020-05-22 14:19:15



local PopupBase = require("app.ui.popup.PopupBase")
local PopupMailView = class("PopupMailView", PopupBase)
local MailHelper = require("app.scene.view.mail.MailHelper")
local MailListCell = require("app.scene.view.mail.MailListCell")
local TextHelper = require("app.utils.TextHelper")
local MailConst = require("app.scene.view.mail.MailConst")
local UIHelper  = require("yoka.utils.UIHelper")
local MailFormNode = require("app.scene.view.mail.MailFormNode")
local ChatConst = require("app.const.ChatConst")
local CSHelper = require("yoka.utils.CSHelper")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")

local DIFFY_DEADLINE = -100
local DEFAULT_TITLE_WIDTH = 180

function PopupMailView:ctor(callback)
	self._selectIndex = 0 --scrollView从0开始
    self._selectId = 0 --所选邮件对应id，方便列表改变时找到所读的邮件重新设置id
    self._readList = {}
	self._firstEntered = true
	self._isTranslateContent = false
	self._callback = callback
    local resource = {
        file = Path.getCSB("PopupMailView", "mail"),

        binding = {
			_btnProcessAll  = {
				events  = {{event = "touch", method = "_onBtnProcesssAll"}}
			},
			_btnDeleteRead  = {
				events  = {{event = "touch", method = "_onBtnDeleteRead"}}
			},
			_btnProcess = {
				events = {{event = "touch", method = "_onBtnProcess"}}
            },
            _btnDelete = {
				events = {{event = "touch", method = "_onBtnDelete"}}
            },
            _btnClose = {
                events = {{event = "touch", method = "_onBtnClose"}}
            },
			_btnTranslate = {
				events  = {{event = "touch", method = "_onBtnTranslateClick"}}
			},
        }
	}

	PopupMailView.super.ctor(self,resource)
end

function PopupMailView:onCreate()
	self._textTitle:setVisible(false)
	self._imageFlag1:setVisible(false)
	self._imageFlag2:setVisible(false)
	self._textDeadLine:setVisible(false)
	self:_initRegularUI()
	self:_initListView()

    UIHelper.adaptCommonImageAndWord(self._imageEmpty)
end

function PopupMailView:onEnter()
	
	self:_initListener()
	self:_initData()
	
	self:_updateListView()
	if #self._ids ~= 0 then
		self:_updateContentUI()
	end	
	self:_updateCount()
	
	UIHelper.adaptLabelContent3(self._txtMainNull,600)
	UIHelper.adaptLabelContent(self._textOneKeyGet,100,42,20,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
	UIHelper.adaptLabelContent(self._textOneKeyClear,100,42,20,cc.TEXT_ALIGNMENT_CENTER,cc.VERTICAL_TEXT_ALIGNMENT_BOTTOM)
end


function PopupMailView:onExit()
	G_SignalManager:removeCache(self.__cname)
end

--初始化一些固定ui
function PopupMailView:_initRegularUI()
	
    self._btnProcess:setString(Lang.get("mail_get_award"))
    self._btnDelete:setString(Lang.get("mail_btn_delete"))

    self._originDeadlinePosY = self._textDeadLine:getPositionY()
    self._originTitlePosX = self._textTitle:getPositionX()
end

function PopupMailView:_onBtnClose()
    self:close()
end

--初始化事件监听
function PopupMailView:_initListener()
	G_SignalManager:beginCache(self.__cname)
	G_SignalManager:add(SignalConst.EVENT_MAIL_UPDATE, handler(self, self._getMailSuccess))--邮件信息补全的回调
	G_SignalManager:add(SignalConst.EVENT_MAIL_PROCESS, handler(self, self._mailProcessSuccess))--处理邮件成功后的回调
	G_SignalManager:add(SignalConst.EVENT_MAIL_DELETE, handler(self, self._mailDeleteSuccess))--处理邮件成功后的回调
	G_SignalManager:add(SignalConst.EVENT_MAIL_PROCESS_ALL_REWARD, handler(self, self._mailProcessAllRewardSucess))--处理邮件成功后的回调
	G_SignalManager:add(SignalConst.EVENT_MAIL_ADD, handler(self, self._mailAdd))--新邮件发送过来后的回调
	G_SignalManager:add(SignalConst.EVENT_CHAT_TRANSLATE, handler(self, self._onEventChatTranslate))--邮件内容翻译
	G_SignalManager:endCache()
end

--初始化数据
function PopupMailView:_initData()
	self._ids = MailHelper.getMailIdList()
	if #self._ids ~= 0 then
		self._selectId = self._ids[1]
	end
end

--创建左侧邮件列表
function PopupMailView:_initListView()
	self._listView:setCallback(handler(self, self._onItemUpdate), handler(self, self._onItemSelected))
	self._listView:setTemplate(MailListCell)
	self._listView:setCustomCallback(handler(self, self._onItemTouch))
	self._listView:setFadeRange(30)
end

function PopupMailView:_onBtnTranslateClick(sender)
	if self._isTranslateContent then
		self._isTranslateContent = false
		self:_updateTranslate(self._isTranslateContent,nil)
		return
	end
	
	if G_UserData:getChat():isUpperLimit() then
		G_Prompt:showTip(Lang.get("lang_chat_translate_upper_limit"))
		return
	end
	
	local unitData = G_UserData:getMails():getUnitDataById(self._ids[self._selectIndex+1])
	if not unitData then
		return
	end

	--内容
	self._listContent:removeAllChildren()
	local contentList = unitData:getMail_contents()
	local contents = MailHelper.getContents(contentList)
	
	local content = TextHelper.convertKeyValuePairs(unitData:getConfig().mail_text,contents)
	G_UserData:getChat():c2sTranslate(content,ChatConst.TRANSLATE_TYPE_MAIL)
end

--收到新的文本翻译消息事件
function PopupMailView:_onEventChatTranslate(event,text,type,id)
	if type ~= ChatConst.TRANSLATE_TYPE_MAIL then
		return
	end
	self._isTranslateContent = true
	self:_updateTranslate(self._isTranslateContent,text)
end

--更新list
function PopupMailView:_updateListView()
	if #self._ids == 0 then
		self:_showEmpty(true)
	else
		self:_showEmpty(false)
		self._listView:clearAll()
		self._listView:resize(#self._ids)
	end
end

--更新当前某个
function PopupMailView:_updateListItem(id)
	if #self._ids == 0 then
		self:_showEmpty(true)
	else
		local simpleData = G_UserData:getMails():getSimpleDataById(id)
		if not simpleData then
			return
		end
		local items = self._listView:getItems()
		if items then
			for k, item in pairs(items) do
				if item:getId() == id then
					item:update(simpleData, self._readList)
					break
				end
			end
		end
	end
end

--邮箱为空时的显示
function PopupMailView:_showEmpty(isEmpty)
	self._nodeEmpty:setVisible(isEmpty)
	self._nodeContent:setVisible(not isEmpty)
end

--更新未读邮件数
function PopupMailView:_updateCount()
	local unReadCount = MailHelper.getUnReadCount(self._ids, self._readList)
	local totalCount = #self._ids
    
    local hasRewardList = MailHelper.getUnProcessRewardIds(self._ids)

    self._mailCount:setString(unReadCount)
    self._btnProcessAll:setVisible(#hasRewardList ~= 0)
    self._btnDeleteRead:setVisible(#hasRewardList == 0)

end

function PopupMailView:_updateTranslate(isTranslate,text)
	local unitData = G_UserData:getMails():getUnitDataById(self._ids[self._selectIndex+1])
	if not unitData then
		return
	end
	
	local listSize = self._listContent:getContentSize()
	local mailWidth = listSize.width - 60
	local lineHeight = 0
	local content = ""
	local fontSize = 22
	local YGrap = 0
	--内容
	self._listContent:removeAllChildren()
	if not isTranslate or text == nil then
		local contentList = unitData:getMail_contents()
		local contents = MailHelper.getContents(contentList)
		content = TextHelper.convertKeyValuePairs(unitData:getConfig().mail_text,contents)
	else
		content = text
	end
	
	local richtext,size = self:_createRichTextWithUrl(content, mailWidth)

	if size.height > listSize.height - 45 then
		local node = MailFormNode.new(unitData)
		node:setWidth(listSize.width - (listSize.width - mailWidth) / 2)
		local widget = ccui.Widget:create()
		widget:setContentSize(node:getContentSize())
		widget:addChild(node)
		self._listContent:pushBackCustomItem(widget)
	end
	
	if self:_isShowTranslateBtn() then
		if size.height > listSize.height - 45 then
			self._btnTranslate:setVisible(true)
		else
			self._btnTranslate:setVisible(false)

			local widget = ccui.Widget:create()
			widget:setContentSize(cc.size(28,28))
			self._listContent:pushBackCustomItem(widget)
			local btn    = CSHelper.loadResourceNode(Path.getCSB("TranslateBtnNode", "mail"))
			local touchPabel  = ccui.Helper:seekNodeByName(btn,"_touchPanel")
			touchPabel:addClickEventListenerEx(handler(self, self._onBtnTranslateClick))
			widget:addChild(btn)
			btn:setPositionX((listSize.width - mailWidth) / 2)
		end
	else
		self._btnTranslate:setVisible(false)
	end
end

--更新邮件内容
function PopupMailView:_updateContentUI()

	local unitData = G_UserData:getMails():getUnitDataById(self._ids[self._selectIndex+1])
	if not unitData then
		return
	end
	
	self._textTitle:setVisible(true)
	self._imageFlag1:setVisible(true)
	self._imageFlag2:setVisible(true)
	self._textDeadLine:setVisible(true)
	
	--标题
	local title = unitData:getMail_title()
	title  = MailHelper.getContents(title)
	
	local template = unitData:getConfig().mail_title
	local pos = template:find("|")
	if pos then
		local tempArr = string.split(template,"|")
		local camp = G_UserData:getBase():getCamp()
		template = tempArr[camp]
	end
    local str = TextHelper.convertKeyValuePairs(template, title)
    self._textTitle:setString(str)
	UIHelper.adaptLabelContent3(self._textTitle,250,24)
	local width = self._textTitle:getContentSize().width
	local offset = 18
    if width > DEFAULT_TITLE_WIDTH then
        self._imageFlag2:setPositionX(self._originTitlePosX + (width ) + offset)
    else
        self._textTitle:setPositionX(self._originTitlePosX )
        self._imageFlag2:setPositionX(self._originTitlePosX + (width ) + offset)
    end
	--有效期
	self._textDeadLine:setString(Lang.get("mail_expired_time_rich_text",{
		value = MailHelper.getMailExpiredTime(unitData)
	}))
	
	local str1 = MailHelper.getMailExpiredTime(unitData)
	local str = Lang.get("mail_expired_time_rich_text",{
			value = MailHelper.getMailExpiredTime(unitData)
		})
	
	local mail_type = unitData:getConfig().mail_type
	
	--内容 
	self._listContent:removeAllChildren()
	local contentList = unitData:getMail_contents() 
	local contents = MailHelper.getContents(contentList)
	local content = TextHelper.convertKeyValuePairs(unitData:getConfig().mail_text,contents)
	content = TextHelper.fomatZoneTime(content,true)
	local fontSize = 22 
	local YGrap = 0
	
	local listSize = self._listContent:getContentSize()
	local mailWidth = listSize.width - 60
	local lineHeight = 0

	local richtext,size = self:_createRichTextWithUrl(content,mailWidth)
	
	--发件人
	self._fromNode:removeAllChildren()
	if size.height > listSize.height - 45 then
		local node = MailFormNode.new(unitData)
		node:setWidth(listSize.width - (listSize.width - mailWidth) / 2)
		local widget = ccui.Widget:create()
		widget:setContentSize(node:getContentSize())
		widget:addChild(node)
		self._listContent:pushBackCustomItem(widget)
	else
		local node = MailFormNode.new(unitData)
		node:setAnchorPoint(cc.p(1,0))
		self._fromNode:addChild(node)
	end
	
	if self:_isShowTranslateBtn() then
		if size.height > listSize.height - 45 then
			self._btnTranslate:setVisible(true)
		else
			self._btnTranslate:setVisible(false)

			local widget = ccui.Widget:create()
			widget:setContentSize(cc.size(28,28))
			self._listContent:pushBackCustomItem(widget)
			local btn    = CSHelper.loadResourceNode(Path.getCSB("TranslateBtnNode", "mail"))
			local touchPabel  = ccui.Helper:seekNodeByName(btn,"_touchPanel")
			touchPabel:addClickEventListenerEx(handler(self, self._onBtnTranslateClick))
			widget:addChild(btn)
			btn:setPositionX((listSize.width - mailWidth) / 2)
		end
	else
		self._btnTranslate:setVisible(false)
	end

	--是否有奖励（如有则显示奖励）
	if  mail_type == MailConst.MAIL_WITH_REWARD then
		self._nodeHaveAward:setVisible(true)
		self._commonItemList:updateUI(unitData:getAwards(), 1)
		self._commonItemList:setIconMask(unitData:isIs_deal())
        self._btnProcess:setVisible(not unitData:isIs_deal())
        self._btnDelete:setVisible(unitData:isIs_deal())
		self._commonItemList:setListViewSize(420)
		self._btnTranslate:setPositionY(-121)
	elseif mail_type == MailConst.MAIL_WITHOUT_REWARD then
        self._nodeHaveAward:setVisible(false)
        self._btnDelete:setVisible(true)
		self._btnTranslate:setPositionY(-180)
	end
	
	UIHelper.adaptLabelContent3(self._textDeadLine,250,22)
end

--邮件信息补全的回调
function PopupMailView:_getMailSuccess()
	self:_updateContentUI()
	self:_updateCount()
end

function PopupMailView:_onItemUpdate(item, index)
	local id = self._ids[index+1]
	if not id then
		return
	end
	local simpleData = G_UserData:getMails():getSimpleDataById(id)
	if not simpleData then 
		return 
	end
	if not self._firstEntered then
		if simpleData.id ~= self._selectId then
			item:setSelect(false)
		else
			item:setSelect(true)
			self._selectIndex = index
		end
	end

	item:update(simpleData, self._readList)

	if self._firstEntered then
		self._firstEntered = false
		item:setSelect(true)
		local mail_type = require("app.config.mail").get(simpleData.mid).mail_type
		self._selectId = simpleData.id
		if mail_type == MailConst.MAIL_WITHOUT_REWARD then
			self:_onBtnProcess()
		end
	end
end

function PopupMailView:_onItemSelected()

end

function PopupMailView:_onItemTouch(index, item)
	if index == self._selectIndex  then
		return
	end

	local oldItem = self._listView:getItemByTag(self._selectIndex)
	if oldItem then
		oldItem:setSelect(false)
	end

	self._selectIndex = index
    self._selectId = self._ids[index+1]
    table.insert(self._readList, self._selectId)
	local nowItem = self._listView:getItemByTag(self._selectIndex)
	nowItem:setSelect(true)
	local simpleData = G_UserData:getMails():getSimpleDataById(self._ids[index+1])
	if simpleData then
		self._selectId = simpleData.id
	end
	self:_updateContentUI()
	
	self._isTranslateContent = false
	
	if MailHelper.isUnProcessWithoutReward(simpleData) then --无奖励邮件阅读过即视为已处理
		self:_onBtnProcess()
	end
end

function PopupMailView:_isShowTranslateBtn()
	local LangUtils = require("app.utils.LangUtils")
	if not LangUtils.isInternational() then
		return false
	end
	local simpleData = G_UserData:getMails():getSimpleDataById(self._ids[self._selectIndex + 1])
	if not simpleData then 
		return false
	end
	
	local config = require("app.config.mail").get(simpleData.mid)
	if config and config.label_type == MailConst.MAIL_TYPE_GM_TYPE_2 then
		return false
	end
	
	return simpleData.mid == MailConst.MAIL_TYPE_GUILD or simpleData.mid == MailConst.MAIL_TYPE_GM_1
		or simpleData.mid == MailConst.MAIL_TYPE_GM_2
end

--领取指定邮件奖励/阅读无奖励邮件
function PopupMailView:_onBtnProcess()
	local id = self._selectId
	
	self:_initHeroBefore()
	
	G_UserData:getMails():c2sProcessMail(id)
end

--领取成功/阅读完毕
function PopupMailView:_mailProcessSuccess(event, id)
	--播放恭喜获得（如果有）
	local unitData = G_UserData:getMails():getUnitDataById(id)
	if unitData then
		local awards = unitData:getAwards()
		self:_showMailRewards(awards)
	end
	self:_updateListItem(id)
	--self:_updateListView()
	self:_updateCount()
	self:_updateContentUI()
end

--领取所有奖励
function PopupMailView:_onBtnProcesssAll()
	if #self._ids == 0 then
		return
	end
	
	self:_initHeroBefore()
	
	local ids = MailHelper.getUnProcessRewardIds(self._ids,true)
	G_UserData:getMails():c2sProcessAllMail(ids)
end

--领取所有奖励成功
function PopupMailView:_mailProcessAllRewardSucess(event, awards)
	--播放恭喜获得（如有必要）	
	self:_showMailRewards(awards)

	self:_updateListView()
	self:_updateCount()
	self:_updateContentUI()
end

function PopupMailView:_showMailRewards(awards)
	local showHeros,newRewards = self:_initNeedShowHeros(awards)
	if #showHeros > 0 then
		local HeroShow = require("app.scene.view.heroShow.HeroShow")

		local showIndex = 1
		local function callback()
			showIndex = showIndex + 1
			if showIndex <= #showHeros then
				local cfg = showHeros[showIndex]
				local showPop = HeroShow.create(cfg.heroId,callback,nil,cfg.param)
			else
				if newRewards and #newRewards > 0 then
					local popup = require("app.ui.popup.PopupGetRewards").new()
					popup:show(newRewards)
				end
			end
		end

		local cfg = showHeros[showIndex]
		local showPop = HeroShow.create(cfg.heroId,callback,nil,cfg.param)
	else
		if awards and #awards > 0 then
			local tempList = {}
			for k,v in ipairs(awards) do
				local type = v.type
				local TypeConvertHelper = require("app.utils.TypeConvertHelper")
				if type == TypeConvertHelper.TYPE_WIZARD_EQUIPMENT then     --五行装备特殊处理，要拆开显示
	                local size = v.size
	                for i=1,size do
	                    local info = clone(v)
	                    info.size = 1
	                    table.insert(tempList,info)
	                end
	            else
	            	table.insert(tempList,v)
	            end
			end
            local popup = require("app.ui.popup.PopupGetRewards").new()
			popup:show(tempList)
		end
	end
end

--删除已读
function PopupMailView:_onBtnDeleteRead()
	if #self._ids == 0 then
		return
	end
	local popupAlert = require("app.ui.popup.PopupAlert2").new(Lang.get("lang_popup_mini_alert_title"), Lang.get("mail_delete_all"), 
		function ()
			G_UserData:getMails():deleteReadMail()
		end,
		nil,nil,nil,nil,"PopupAlert3")

	popupAlert:showCancelBtn()
	popupAlert:openWithAction()
end

--删除当前邮件
function PopupMailView:_onBtnDelete()
	if not self._selectId then
        return
    end
    G_UserData:getMails():c2sDelAllMail(self._selectId)
end

--删除成功
function PopupMailView:_mailDeleteSuccess()
	--最好刷新后还是显示之前看的邮件
	--如果现在看的邮件被删，则默认第一封
	--如果全删了，就置空
	self._firstEntered = true
	self._ids = MailHelper.getMailIdList()

	local count = 0
	for i, id in ipairs(self._ids) do
		if id ~= self._selectId then
			count = count + 1
		end	
	end
	if count == #self._ids then
		self._selectId = self._ids[1]
		self._selectIndex = 0
	end
	if #self._ids == 0 then
		self._selectId = 0
		self:_updateListView()
		self:_updateCount()
	else
		self:_updateListView()
		self:_updateCount()
		self:_updateContentUI()
	end
end

function PopupMailView:_updateView()
	self:_updateListView()
	self:_updateCount()
end

function PopupMailView:_mailAdd()
	self._ids = MailHelper.getMailIdList()
	if self._selectId == 0 then --新增邮件之前邮箱为空
		self._selectId = self._ids[1]
	end
	self:_updateListView()
	self:_updateCount()
	self:_updateContentUI()
end

function PopupMailView:open()
    PopupMailView.super.open(self)
end

function PopupMailView:close()
	if self._callback then
		self._callback()
	end
	PopupMailView.super.close(self)
end

-- 领奖之前，先处理当前武将
function PopupMailView:_initHeroBefore()
	self._heroBefore = {}
	local heroList = G_UserData:getHero():getAllHeros()
	for i, heroUnitData in pairs(heroList) do
		local cfgId = heroUnitData:getConfig().id
		self._heroBefore[cfgId] = true
	end
end

function PopupMailView:_initNeedShowHeros(awards)
	-- 剔除秀将
	local newRewards = {}
	local showHeros = {}
	local map = {}
	if awards and #awards > 0 then
		for i, v in ipairs(awards) do
			if v.type == TypeConvertHelper.TYPE_HERO then
				if self._heroBefore[v.value] then
					newRewards[#newRewards + 1] = v
				else
					if not map[v.value] then
						map[v.value] = true
						local param = {isNew = true,heroId = v.value}
						showHeros[#showHeros + 1] = {heroId = v.value,param = param}
					else
						newRewards[#newRewards + 1] = v
					end
				end
			else
				newRewards[#newRewards + 1] = v
			end
		end
	end
	
	return showHeros,newRewards
end

function PopupMailView:_createRichTextWithUrl(content,mailWidth)
	local listSize = self._listContent:getContentSize()
	
	local str,url = MailHelper.getSuperUrl(content)
	content = str
	
	local fontSize = 22
	local YGrap = 0
	local lineHeight = 0
	local color = Colors.getConfigColor("a1")
	
	local richtext = nil
	local hasUrlBefore = false
	if url then
		local urlContent = MailHelper.parseUrlContent(content)
		richtext = ccui.Layout:create()
		local fontName = Path.getCommonFont()

		local labels = {}
		local totalWidth = 4
		local totalHeight = 0
		for i, v in ipairs(urlContent) do
			local msg = v.msg
			if v.url or v.sameAsUrl then
				hasUrlBefore = true
				local chars = string.split(msg," ")
				for charIndex = 1, #chars do
					local txt = chars[charIndex]

					if txt == "\n" then
						totalWidth = 0
						totalHeight = totalHeight - 24
					else
						local suffix = ""
						if charIndex ~= 1 then
							suffix = " "
						end
						local label = cc.Label:createWithTTF(suffix..txt,fontName,22)
						label:setColor(v.color)
						label:setAnchorPoint(0,1)

						local labelSize = label:getContentSize()
						if totalWidth + labelSize.width > mailWidth then
							totalWidth = labelSize.width
							totalHeight = totalHeight - labelSize.height - 2
							label:setPosition(0,totalHeight)
						else
							label:setPosition(totalWidth,totalHeight)
							totalWidth = totalWidth + labelSize.width
						end

						richtext:addChild(label)
						table.insert(labels,label)

						if v.url then
							label:enableUnderline()
							local panel = ccui.Layout:create()
							label:addChild(panel)
							panel:setTouchEnabled(true)
							panel:setContentSize(label:getContentSize())
							panel:addClickEventListener(function()
									G_NativeAgent:openURL(v.url)
								end)
						end
					end
				end
			else
				local ParseRichTextStringHelp = require("app.utils.ParseRichTextStringHelp")
				local richTexts = ParseRichTextStringHelp.parse(v.msg,{defaultSize = 22,defaultColor = Colors.getConfigColor("a1")})
				if hasUrlBefore then
					hasUrlBefore = false
					totalHeight = totalHeight - 28
				end
				totalWidth = 4

				local labelContent = ccui.RichText:create()
				labelContent:setRichText(richTexts)
				labelContent:setAnchorPoint(cc.p(0.5, 0.5))

				labelContent:setCascadeOpacityEnabled(true)
				labelContent:ignoreContentAdaptWithSize(false)
				labelContent:setContentSize(cc.size(mailWidth,0))
				labelContent:setVerticalSpace(-3)
				labelContent:formatText()
				labelContent:setAnchorPoint(0,1)
				labelContent:setPosition(4,totalHeight)

				table.insert(labels,labelContent)

				richtext:addChild(labelContent)

				totalHeight = totalHeight - labelContent:getContentSize().height - 2
			end
		end

		totalHeight = -totalHeight + 24
		richtext:setContentSize(cc.size(mailWidth,totalHeight))
		for i, v in ipairs(labels) do
			v:setPositionY(v:getPositionY() + totalHeight)
		end
	else
		richtext = UIHelper.createMultiAutoCenterRichText(content,color,fontSize,YGrap,1,mailWidth,lineHeight)
	end
	
	local size = richtext:getContentSize()
	if Lang.lang == Lang.TH then
		size = cc.size(size.width,size.height + 5)
	end

	local widget = ccui.Widget:create()
	if not url then
		if Lang.lang == Lang.TH then
			richtext:setPosition( cc.p( mailWidth / 2 + (listSize.width - mailWidth) / 2, size.height / 2 - 5) )
		else
			richtext:setPosition( cc.p( mailWidth / 2 + (listSize.width - mailWidth) / 2, size.height / 2 ) )
		end
	end
	
	size.width = listSize.width
	widget:addChild(richtext)
	widget:setContentSize(size)
	self._listContent:pushBackCustomItem(widget)
	
	return richtext,size
end

return PopupMailView