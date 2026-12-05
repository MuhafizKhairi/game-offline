local ViewBase = require("app.ui.ViewBase")
local GuildApplicationView = class("GuildApplicationView", ViewBase)
local GuildApplicationCell = require("app.scene.view.guildRoutine.GuildApplicationCell")
local UIHelper      = require("yoka.utils.UIHelper")

-- [OFFLINE Batch 5 / Plan 14] tombol "Join Semua (Auto-Fill)":
--   C2S_GuildCheckApplication{application_id = 0, op = 3} -> GuildHandler.autoFill
--   (semua akun User tanpa guild masuk + sisa kursi diisi bot loyal sampai penuh)
local OFFLINE_AUTO_FILL_OP = 3

function GuildApplicationView:ctor(pos)
    self._selectIndex = 1
    self._isFirstEntered = true
    self._pos = pos or 1
    local resource = {
        file = Path.getCSB("GuildApplicationView", "guild"),
        size = G_ResolutionManager:getDesignSize(),
        binding = {
            -- _btnRoutine  = {
			-- 	events  = {{event = "touch", method = "_onBtnRoutineClick"}}
            -- },
        }
    }
    self:setName("GuildApplicationView")
    GuildApplicationView.super.ctor(self, resource)
end

function GuildApplicationView:onCreate()
    -- self._textEmpty:setString(Lang.get("guild_empty_application"))
    self._emptyNode:updateView(32)
    self._emptyNode:setButtonGetVisible(false)
    if OFFLINE_MODE then
        local ok, err = pcall(self._createOfflineAutoFillButton, self)
        if not ok then
            print("[GuildApplicationView] tombol Auto-Fill gagal dibuat: " .. tostring(err))
        end
    end
end

-- [OFFLINE] tombol dibuat dari widget ccui (tanpa .csb baru)
function GuildApplicationView:_createOfflineAutoFillButton()
    local W, H = 210, 46
    local btn = ccui.Layout:create()
    btn:setContentSize(cc.size(W, H))
    btn:setBackGroundColorType(ccui.LayoutBackGroundColorType.solid)
    btn:setBackGroundColor(cc.c3b(40, 120, 60))
    btn:setBackGroundColorOpacity(235)
    btn:setAnchorPoint(cc.p(1, 0))
    btn:setTouchEnabled(true)
    btn:addClickEventListener(function()
        self:_onOfflineAutoFillClick()
    end)
    local font = (Path and Path.getCommonFont) and Path.getCommonFont() or ""
    local text = ccui.Text:create("Join Semua (Auto-Fill)", font, 20)
    text:setColor(cc.c3b(255, 245, 215))
    text:setPosition(cc.p(W * 0.5, H * 0.5))
    btn:addChild(text)
    local top = self._imageTop
    local parent = top and top:getParent() or self
    if top then
        local size = top:getContentSize()
        local ax = top:getAnchorPoint()
        local x = top:getPositionX() + size.width * (1 - ax.x) * top:getScaleX()
        local y = top:getPositionY() + size.height * (1 - ax.y) * top:getScaleY() + 6
        btn:setPosition(cc.p(x, y))
    else
        local ds = G_ResolutionManager:getDesignCCSize()
        btn:setPosition(cc.p(ds.width - 20, ds.height - 160))
    end
    parent:addChild(btn, 100)
    self._offlineAutoFillBtn = btn
end

function GuildApplicationView:_onOfflineAutoFillClick()
    G_UserData:getGuild():c2sGuildCheckApplication({application_id = 0, op = OFFLINE_AUTO_FILL_OP})
end

function GuildApplicationView:adaptWidth(adaptInfo)
    local layoutParam = {nodes = {self._textCondition,self._textActive,self._textLevel,self._textGuild,self._textOption,self._emptyNode}}
	layoutParam.offsetS = 20
	layoutParam.offsetE = 30
    local disWidth,disPosX = UIHelper.adaptAndFixSize(self._imageTop,adaptInfo.startNode,adaptInfo.endNode,adaptInfo.startRelaxNode,layoutParam)
    for i, node in ipairs(layoutParam.nodes) do
        node:setPositionX(node:getPositionX() + disPosX)
    end
    local size = self._listView:getContentSize()
    size.width = size.width + disWidth
    UIHelper.fixSizeAndPosition(self._listView,{},size,disWidth,disPosX)
    local info = {["disWidth"] = disWidth,["disPosX"] = disPosX}
    GuildApplicationCell.setAdaptInfo(info)

	UIHelper.adaptLabelContent(self._textLevel,100,32,24)
	UIHelper.adaptLabelContent(self._textActive,100,32,24)
	UIHelper.adaptLabelContent(self._textCondition,100,32,24)

    self._emptyNode:setPositionX(self._imageTop:getPositionX() + self._imageTop:getContentSize().width * 0.5)
    if self._offlineAutoFillBtn then
        self._offlineAutoFillBtn:setPositionX(self._offlineAutoFillBtn:getPositionX() + disPosX + disWidth)
    end
end

function GuildApplicationView:_initListener()
    local runningScene = G_SceneManager:getRunningScene()
	runningScene:addGetUserBaseInfoEvent()
    G_SignalManager:beginCache(self.__cname)
    G_SignalManager:add(SignalConst.EVENT_GUILD_GET_APPLICATION_LIST, handler(self, self._onEventGetApplicationListSuccess))--获得申请列表
    G_SignalManager:add(SignalConst.EVENT_GUILD_HANDLE_APPLICATION_LIST, handler(self, self._onEventHandleApplicationSuccess))--处理申请成功

    G_SignalManager:endCache()
end

function GuildApplicationView:onEnter()
    self:_initListener()
end

function GuildApplicationView:onExit()
    G_SignalManager:removeCache(self.__cname)
end

function GuildApplicationView:updateView()
    self:_initData()
end

function GuildApplicationView:_onEventGetApplicationListSuccess(event, message)
    self._heroList = G_UserData:getGuild():getGuildApplicationList()
    -- dump(self._heroList, "_onEventGetApplicationListSuccess", 100)
    self:_initView()
end

function GuildApplicationView:_initData()
    G_UserData:getGuild():c2sGetGuildApplication()
end

function GuildApplicationView:_initView()

    self._listView:removeAllItems()
    if not self._heroList then
        self._emptyNode:setVisible(true)
        return
    end
    self._emptyNode:setVisible(#self._heroList == 0)
    for i, v in ipairs(self._heroList) do
        local item = GuildApplicationCell.new(v)
        self._listView:pushBackCustomItem(item)
    end
end

function GuildApplicationView:_onEventHandleApplicationSuccess(e, message)
    if OFFLINE_MODE and rawget(message, "op") == OFFLINE_AUTO_FILL_OP then
        -- [OFFLINE] Auto-Fill: muat ulang pelamar & anggota (tip jumlah dari GuildHandler)
        self:_initData()
        G_UserData:getGuild():c2sGetGuildMember()
        return
    end
    if message.ret == 1 then
        G_Prompt:showTip(Lang.get("guild_txt_opt_success"))
    end
    self._heroList = G_UserData:getGuild():getGuildApplicationList()
    self:_initView()
end


return GuildApplicationView
