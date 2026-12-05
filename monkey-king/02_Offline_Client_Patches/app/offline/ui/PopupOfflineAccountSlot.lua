-- =============================================================================
-- PopupOfflineAccountSlot.lua  (Monkey King: Arena of Heroes - Full Offline Edition)
-- BATCH_2 / Plan 5 : Popup "Ganti Akun" (60 slot per server, 1 slot di DEV-31)
--
-- Dibuka dari tombol Switch Account (_buttonSwitch) / tombol akun di StartView.
-- Dibangun murni dengan widget ccui (tanpa file .csb baru) supaya tidak bergantung
-- pada aset tambahan: latar gelap + panel + ListView berisi baris slot.
--
--   [Slot #X] NamaKarakter (Lv.XX | CP: XX.XM)
--   [Slot #X] -- Kosong (Buat Akun Baru) --
--
-- Tombol "Clone": aktifkan saat slot terpilih punya karakter, lalu ketuk slot
-- KOSONG -> akun baru di slot itu otomatis menyalin progres slot sumber
-- (G_OfflineDB:setPendingClone, dieksekusi LoginHandler saat C2S_Create).
--
-- Pemakaian:
--   require("app.offline.ui.PopupOfflineAccountSlot").show(serverId, function(slot) ... end)
-- =============================================================================

local PopupOfflineAccountSlot = class("PopupOfflineAccountSlot", function()
    return ccui.Layout:create()
end)

local PANEL_W = 760
local PANEL_H = 540
local ROW_W = 700
local ROW_H = 50
local Z_ORDER = 9000

local COLOR_DIM = cc.c3b(0, 0, 0)
local COLOR_PANEL = cc.c3b(38, 28, 20)
local COLOR_ROW_A = cc.c3b(62, 46, 32)
local COLOR_ROW_B = cc.c3b(52, 38, 27)
local COLOR_ROW_SEL = cc.c3b(120, 84, 30)
local COLOR_ROW_ACTIVE = cc.c3b(42, 108, 62)
local COLOR_BTN = cc.c3b(96, 66, 30)
local COLOR_BTN_ON = cc.c3b(40, 120, 60)
local COLOR_BTN_CREATE = cc.c3b(38, 128, 82)
local COLOR_BTN_LOGIN = cc.c3b(82, 72, 118)
local COLOR_TEXT = cc.c3b(255, 240, 210)
local COLOR_TEXT_EMPTY = cc.c3b(170, 160, 140)
local COLOR_TITLE = cc.c3b(255, 210, 90)

local function getFont()
    if Path and Path.getCommonFont then
        return Path.getCommonFont()
    end
    return ""
end

local function makeText(str, size, color)
    local text = ccui.Text:create(str or "", getFont(), size or 20)
    -- setColor (c3b) = tint node; aman di semua versi binding (setTextColor butuh c4b)
    text:setColor(color or COLOR_TEXT)
    return text
end

local function makeBox(w, h, color, opacity)
    local box = ccui.Layout:create()
    box:setContentSize(cc.size(w, h))
    box:setBackGroundColorType(ccui.LayoutBackGroundColorType.solid)
    box:setBackGroundColor(color)
    box:setBackGroundColorOpacity(opacity or 255)
    return box
end

local function showTip(str)
    if G_Prompt and G_Prompt.showTip then
        G_Prompt:showTip(str)
    else
        print("[PopupOfflineAccountSlot] " .. tostring(str))
    end
end

-- 1234 -> "1234", 12345 -> "12.3K", 12345678 -> "12.3M"
function PopupOfflineAccountSlot.formatPower(power)
    power = tonumber(power) or 0
    if power >= 1000000000 then
        return string.format("%.1fB", power / 1000000000)
    elseif power >= 1000000 then
        return string.format("%.1fM", power / 1000000)
    elseif power >= 10000 then
        return string.format("%.1fK", power / 1000)
    end
    return tostring(math.floor(power))
end

function PopupOfflineAccountSlot.formatSlotLine(slot, acc, isActive)
    if not acc then
        return string.format("[Slot #%d] -- Kosong (Buat Akun Baru) --", slot)
    end
    local role = acc.role or {}
    local name = (acc.name and acc.name ~= "") and acc.name or "(Belum Bernama)"
    local suffix = isActive and "  [AKTIF]" or ""
    return string.format("[Slot #%d] %s (Lv.%d | CP: %s)%s", slot, name, role.level or 1,
        PopupOfflineAccountSlot.formatPower(role.power), suffix)
end

function PopupOfflineAccountSlot.getServerName(sid)
    local SLM = require("app.manager.ServerListManager")
    if SLM.getOfflineServerName then
        return SLM.getOfflineServerName(sid)
    end
    return G_OfflineDB.getServerName(sid)
end

-- -----------------------------------------------------------------------------
function PopupOfflineAccountSlot:ctor(serverId, callback, opts)
    self._serverId = serverId
    self._callback = callback
    self._opts = type(opts) == "table" and opts or {}
    self._inGame = (self._opts.inGame == true)
    self._curSlot = tonumber(self._opts.curSlot) or (self._inGame and G_OfflineDB and G_OfflineDB:getCurrentSlot()) or nil
    self._onBackToLogin = self._opts.onBackToLogin
    self._cloneMode = false
    self._selectedSlot = self._curSlot or G_OfflineDB:getSelectedSlot(serverId)

    -- PLAN FIX 20 (Bug 3B): WAJIB pakai getDesignCCSize() (bukan getDesignSize() yang return array {w, h})
    local size = (G_ResolutionManager and G_ResolutionManager.getDesignCCSize and G_ResolutionManager:getDesignCCSize())
        or cc.size(1136, 640)
    if type(size) ~= "table" or not size.width or not size.height then
        size = cc.size(1136, 640)
    end
    self._designSize = size
    self:setContentSize(size)
    self:setBackGroundColorType(ccui.LayoutBackGroundColorType.solid)
    self:setBackGroundColor(COLOR_DIM)
    self:setBackGroundColorOpacity(170)
    self:setTouchEnabled(true)      -- telan sentuhan ke layar di belakang
    self:setSwallowTouches(true)

    self:_createPanel(size)
    self:_refreshList()
end

function PopupOfflineAccountSlot:_createPanel(size)
    local panel = makeBox(PANEL_W, PANEL_H, COLOR_PANEL, 240)
    panel:setAnchorPoint(cc.p(0.5, 0.5))
    panel:setPosition(cc.p(size.width * 0.5, size.height * 0.5))
    panel:setTouchEnabled(true)
    panel:setSwallowTouches(true)
    self:addChild(panel)
    self._panel = panel

    local title = makeText("Ganti Akun - " .. PopupOfflineAccountSlot.getServerName(self._serverId), 26, COLOR_TITLE)
    title:setPosition(cc.p(PANEL_W * 0.5, PANEL_H - 30))
    panel:addChild(title)

    self._textInfo = makeText("", 18, COLOR_TEXT)
    self._textInfo:setPosition(cc.p(PANEL_W * 0.5, PANEL_H - 64))
    panel:addChild(self._textInfo)

    local listView = ccui.ListView:create()
    listView:setDirection(ccui.ScrollViewDir.vertical)
    listView:setBounceEnabled(true)
    listView:setItemsMargin(4)
    listView:setContentSize(cc.size(ROW_W, PANEL_H - 160))
    listView:setAnchorPoint(cc.p(0.5, 0))
    listView:setPosition(cc.p(PANEL_W * 0.5, 72))
    pcall(function() listView:setScrollBarEnabled(true) end)  -- cocos2d-x >= 3.8
    panel:addChild(listView)
    self._listView = listView

    if self._inGame then
        self._btnCreate = self:_createButton("+ Buat Akun", 168, cc.p(106, 36), handler(self, self._onCreateNewClick), COLOR_BTN_CREATE)
        self._btnClone = self:_createButton("Clone: OFF", 168, cc.p(288, 36), handler(self, self._onCloneClick))
        self._btnLogin = self:_createButton("Ke Layar Login", 168, cc.p(470, 36), handler(self, self._onBackToLoginClick), COLOR_BTN_LOGIN)
        self:_createButton("Tutup", 168, cc.p(652, 36), handler(self, self.close))
    else
        self._btnCreate = self:_createButton("+ Buat Akun Baru", 220, cc.p(140, 36), handler(self, self._onCreateNewClick), COLOR_BTN_CREATE)
        self._btnClone = self:_createButton("Clone: OFF", 210, cc.p(380, 36), handler(self, self._onCloneClick))
        self:_createButton("Tutup", 210, cc.p(620, 36), handler(self, self.close))
    end
end

function PopupOfflineAccountSlot:_createButton(label, width, pos, onClick, bgColor)
    local btn = makeBox(width, 44, bgColor or COLOR_BTN, 255)
    btn:setAnchorPoint(cc.p(0.5, 0.5))
    btn:setPosition(pos)
    btn:setTouchEnabled(true)
    btn:addClickEventListener(function()
        onClick()
    end)
    local text = makeText(label, 19, COLOR_TEXT)
    text:setPosition(cc.p(width * 0.5, 22))
    btn:addChild(text)
    btn._label = text
    self._panel:addChild(btn)
    return btn
end

function PopupOfflineAccountSlot:_refreshInfo()
    local db = G_OfflineDB
    local sid = self._serverId
    local maxSlot = db:getMaxAccounts(sid)
    local count = db:getAccountCount(sid)
    local str = string.format("Akun: %d/%d  |  Slot dipilih: #%d", count, maxSlot, self._selectedSlot)
    local pending = db:getPendingClone(sid)
    if pending then
        str = str .. string.format("  |  Clone dari #%d", pending)
    end
    if not db:isServerInitialized(sid) then
        str = str .. "  |  Server baru (Day 1 saat akun pertama dibuat)"
    end
    self._textInfo:setString(str)

    local on = self._cloneMode
    self._btnClone:setBackGroundColor(on and COLOR_BTN_ON or COLOR_BTN)
    self._btnClone._label:setString(on and ("Clone #" .. self._selectedSlot .. ": ON") or "Clone: OFF")
end

function PopupOfflineAccountSlot:_refreshList()
    local db = G_OfflineDB
    local sid = self._serverId
    self._listView:removeAllItems()
    -- PLAN FIX 14: Tampilkan seluruh slot yang sudah berisi karakter di bagian atas agar mudah dipilih
    local orderedSlots = {}
    local emptySlots = {}
    for slot = 1, db:getMaxAccounts(sid) do
        if db:getAccount(sid, slot) then
            table.insert(orderedSlots, slot)
        else
            table.insert(emptySlots, slot)
        end
    end
    for _, slot in ipairs(emptySlots) do
        table.insert(orderedSlots, slot)
    end

    local selectedIndex = 0
    for idx, slot in ipairs(orderedSlots) do
        local acc = db:getAccount(sid, slot)
        local isActive = (self._curSlot ~= nil and slot == self._curSlot and acc ~= nil)
        local isSel = (slot == self._selectedSlot)
        local color = isActive and COLOR_ROW_ACTIVE or (isSel and COLOR_ROW_SEL or ((idx % 2 == 0) and COLOR_ROW_B or COLOR_ROW_A))
        local row = makeBox(ROW_W, ROW_H, color, 255)
        row:setTouchEnabled(true)
        row:setSwallowTouches(false)  -- biar ListView tetap bisa di-scroll
        row:addClickEventListener(function()
            self:_onSlotClick(slot)
        end)
        local text = makeText(PopupOfflineAccountSlot.formatSlotLine(slot, acc, isActive), 20,
            acc and COLOR_TEXT or COLOR_TEXT_EMPTY)
        text:setAnchorPoint(cc.p(0, 0.5))
        text:setPosition(cc.p(16, ROW_H * 0.5))
        row:addChild(text)
        self._listView:pushBackCustomItem(row)
        if isSel then
            selectedIndex = idx - 1
        end
    end
    self:_refreshInfo()
    if selectedIndex > 3 then
        -- jumpToItem baru ada di cocos2d-x 3.10+; abaikan jika binding tidak punya
        pcall(function()
            self._listView:forceDoLayout()
            self._listView:jumpToItem(selectedIndex, cc.p(0, 1), cc.p(0, 1))
        end)
    end
end

function PopupOfflineAccountSlot:_onCreateNewClick()
    local db = G_OfflineDB
    local sid = self._serverId
    if db:isDevServer(sid) then
        showTip("DEV-31 hanya memiliki 1 slot akun")
        return
    end
    local emptySlot = db:getFreeSlot(sid)
    if not emptySlot then
        showTip("Semua slot akun di server ini sudah penuh (" .. tostring(db:getMaxAccounts(sid)) .. ")")
        return
    end
    self._cloneMode = false
    db:setPendingClone(sid, nil)
    self._selectedSlot = emptySlot
    db:setSelectedSlot(sid, emptySlot)
    showTip("Membuat akun baru di Slot #" .. tostring(emptySlot))
    if self._callback then
        self._callback(emptySlot)
    end
    self:close()
end

function PopupOfflineAccountSlot:_onBackToLoginClick()
    self:close()
    if self._onBackToLogin then
        self._onBackToLogin()
    elseif G_GameAgent and G_GameAgent.offlineSwitchAccount then
        G_GameAgent:offlineSwitchAccount(false)
    end
end

function PopupOfflineAccountSlot:_onCloneClick()
    local db = G_OfflineDB
    local sid = self._serverId
    if self._cloneMode then
        self._cloneMode = false
        db:setPendingClone(sid, nil)
        self:_refreshInfo()
        return
    end
    if db:isDevServer(sid) then
        showTip("DEV-31 hanya punya 1 slot, clone tidak tersedia")
        return
    end
    if not db:getAccount(sid, self._selectedSlot) then
        showTip("Pilih slot yang sudah punya karakter sebagai sumber clone")
        return
    end
    self._cloneMode = true
    showTip("Ketuk slot KOSONG untuk membuat akun clone dari Slot #" .. self._selectedSlot)
    self:_refreshInfo()
end

function PopupOfflineAccountSlot:_onSlotClick(slot)
    local db = G_OfflineDB
    local sid = self._serverId
    local acc = db:getAccount(sid, slot)

    if self._cloneMode then
        if acc then
            showTip("Slot #" .. slot .. " sudah terisi. Pilih slot kosong untuk clone")
            return
        end
        db:setPendingClone(sid, self._selectedSlot)
        showTip(string.format("Slot #%d akan dibuat sebagai clone Slot #%d", slot, self._selectedSlot))
    else
        db:setPendingClone(sid, nil)
    end

    self._selectedSlot = slot
    db:setSelectedSlot(sid, slot)
    if self._callback then
        self._callback(slot)
    end
    self:close()
end

function PopupOfflineAccountSlot:close()
    if not tolua.isnull(self) then
        self:removeFromParent()
    end
end

-- -----------------------------------------------------------------------------
function PopupOfflineAccountSlot.show(serverId, callback, opts)
    if not G_OfflineDB or not G_OfflineDB:isValidServerId(serverId) then
        showTip("Server tidak valid")
        return nil
    end
    local scene = G_SceneManager and G_SceneManager:getRunningScene()
    if not scene then
        return nil
    end
    local popupNode = scene.getPopupNode and scene:getPopupNode() or nil
    local parent = popupNode or scene
    local ok, popupOrErr = pcall(function()
        local old = parent:getChildByName("PopupOfflineAccountSlot")
        if old then
            old:removeFromParent()
        end
        local popup = PopupOfflineAccountSlot.new(serverId, callback, opts)
        popup:setName("PopupOfflineAccountSlot")
        if popupNode then
            -- GameScene._popup sudah berukuran designCCSize di display.center (anchor 0.5, 0.5)
            popup:setAnchorPoint(cc.p(0, 0))
            popup:setPosition(cc.p(0, 0))
        else
            local sz = popup._designSize or cc.size(1136, 640)
            local center = (display and display.center) or cc.p(sz.width * 0.5, sz.height * 0.5)
            popup:setAnchorPoint(cc.p(0.5, 0.5))
            popup:setPosition(center)
        end
        parent:addChild(popup, Z_ORDER)
        return popup
    end)
    if not ok then
        local logFn = release_print or print
        logFn("[PopupOfflineAccountSlot] ERROR show: " .. tostring(popupOrErr))
        showTip("Gagal membuka daftar akun: " .. tostring(popupOrErr))
        return nil
    end
    return popupOrErr
end

return PopupOfflineAccountSlot
