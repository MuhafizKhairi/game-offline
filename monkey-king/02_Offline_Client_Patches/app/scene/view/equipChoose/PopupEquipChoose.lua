--@ Module: 装备更换弹窗
--@ Author: Duangx
--@ Date: 2020-05-15 14:51:12

local UIHelper = require("yoka.utils.UIHelper")
local PopupBase = require("app.ui.popup.PopupBase")
local PopupEquipChoose = class("PopupEquipChoose", PopupBase)
local PopupEquipChooseCell = require("app.scene.view.equipChoose.PopupEquipChooseCell")
local PopupChooseEquipHelper = require("app.ui.popup.PopupChooseEquipHelper")
local EquipCard = require("app.scene.view.equipTrain.EquipCard")
local CommonScrollBar = require("app.scene.view.package.CommonScrollBar")

function PopupEquipChoose:ctor(pos, slot, callBack, fromType)
    local totalList, noWearList = G_UserData:getEquipment():getReplaceEquipmentListWithSlot(pos, slot)
    local PopupChooseEquipHelper = require("app.ui.popup.PopupChooseEquipHelper")

    self._fromType = fromType or 1
    self._callback = callBack
    self._totalDatas = totalList

    self._noWearDatas = noWearList
    self._pos = pos
    self._slot = slot
    self._selectedIndexs = {}

    local resource = {
        file = Path.getCSB("PopupEquipChoose", "equipment"),
        binding = {
            _btnConfirm = {events = {{event = "touch", method = "_onBtnOkClick"}}}
        }
    }

    PopupEquipChoose.super.ctor(self, resource)
end

function PopupEquipChoose:onCreate()
    self._commonBg:setTitle(Lang.get("lang_txt_choose_equip_title"))
    self._commonBg:addCloseEventListener(
        function()
            self:close()
        end
    )

    self._hideWear = G_UserData:getUserSetting():getHideWearEquip()
    self._checkBox:addEventListener(handler(self, self._onCheckBoxClicked))
    self._checkBox:setSelected(self._hideWear)

    self._btnConfirm:setString(Lang.get("avoid_hour_ok"))
    self._btnConfirm:setVisible(false)

    self._listView:setTemplate(PopupEquipChooseCell)
    self._listView:setCallback(handler(self, self._onItemUpdate), handler(self, self._onItemSelected))
    self._listView:setCustomCallback(handler(self, self._onItemTouch))
    self:setName("PopupEquipChoose")

    UIHelper.adaptLabelContent(self._textTips,170,70,20,cc.TEXT_ALIGNMENT_LEFT)
end

function PopupEquipChoose:onShowFinish()
end

function PopupEquipChoose:onEnter()
    self._selectedPos = nil
    G_SignalManager:beginCache(self.__cname)
    G_SignalManager:add(SignalConst.EVENT_EQUIP_ADD_SUCCESS, handler(self, self._onEventEquipPopScene2))
    -- G_SignalManager:add(SignalConst.EVENT_EQUIP_CLEAR_SUCCESS, handler(self, self._onEventEquipPopScene2))
    G_SignalManager:endCache()
    self:_refreshList()
end

function PopupEquipChoose:onExit()
    G_SignalManager:removeCache(self.__cname)
end

function PopupEquipChoose:setTitle(title)
end

function PopupEquipChoose:_refreshList()
    local helpFunc = PopupChooseEquipHelper["_FROM_TYPE" .. self._fromType]
    if helpFunc and type(helpFunc) == "function" then
        if self._hideWear then
            self._equipDatas = helpFunc(self._noWearDatas)
        else
            self._equipDatas = self._totalDatas
        end
    end
    assert(self._equipDatas, "self._equipDatas can not be null")

    self._count = math.ceil(#self._equipDatas / 5)

    self._listView:resize(self._count)

    local equipData = self._equipDatas[self._selectedPos]
    if not equipData then
        self._selectedPos = nil
        self._selectedIndexs = {}
        self._btnConfirm:setVisible(false)
    end
end

function PopupEquipChoose:_onItemUpdate(item, index)
    local startIndex = index * 5
    local itemLine = {}
    for i = 1, 5 do
        local equipData = self._equipDatas[startIndex + i]
        local selected = self._selectedIndexs[startIndex + i] or false
        if equipData then
            equipData.isSelected = selected
            table.insert(itemLine, equipData)
        end
    end
    item:update(itemLine, nil, startIndex)
end

function PopupEquipChoose:_onItemSelected(item, index)
end

function PopupEquipChoose:onSelectedFirst()
    self:_onItemTouch(0, 1, nil, true)
end

function PopupEquipChoose:_onItemTouch(index, t, item, isSelect)
    local unitData = self._equipDatas[index * 5 + t]
    logWarn("PopupEquipChoose:_onItemTouch")

    self._selectedPos = isSelect and index * 5 + t or 0
    self._selectedIndexs = {}
    self._selectedIndexs[self._selectedPos] = true
    self._listView:updateUsedCell()
    self._btnConfirm:setVisible(isSelect)
end

function PopupEquipChoose:_onCheckBoxClicked(sender)
    self._hideWear = self._checkBox:isSelected()
    G_UserData:getUserSetting():setHideWearEquip(self._hideWear)
    self:_refreshList()
end

function PopupEquipChoose:_onBtnOkClick()
    if self._fromType ~= PopupChooseEquipHelper.FROM_TYPE2 and self._fromType ~= PopupChooseEquipHelper.FROM_TYPE3 then
        G_SignalManager:removeCache(self.__cname)
    end
    if self._callback and self._selectedPos then
        local equipData = self._equipDatas[self._selectedPos]
        if equipData then
            self._callback(self._pos, self._slot, equipData:getId())
        end
    end
    if self._fromType == PopupChooseEquipHelper.FROM_TYPE2 then
        -- G_SceneManager:popScene()
    else
        self:close()
    end
end

function PopupEquipChoose:forceEquip()
    local equipData = self._equipDatas[self._selectedPos]
    G_UserData:getEquipment():c2sAddFightEquipment(self._pos, self._slot, equipData:getId())
end

function PopupEquipChoose:_onEventEquipPopScene2(message, pos, slot)
    if self._fromType == PopupChooseEquipHelper.FROM_TYPE2 or self._fromType == PopupChooseEquipHelper.FROM_TYPE3 then
        G_SceneManager:popScene()
    end
end

function PopupEquipChoose:openWithAction()
    self:openWithAction2()
end

return PopupEquipChoose
