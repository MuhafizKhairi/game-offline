--
-- Author: Liangxu
-- Date: 2017-02-20 17:35:20
--
local TeamEquipIcon = class("TeamEquipIcon")
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local DataConst = require("app.const.DataConst")
local EquipConst = require("app.const.EquipConst")
local FunctionCheck = require("app.utils.logic.FunctionCheck")
local EffectGfxNode = require("app.effect.EffectGfxNode")
local UIHelper = require("yoka.utils.UIHelper")
local SKETCH_RES = {
	[1] = "img_frame_icon01",
	[2] = "img_frame_icon04",
	[3] = "img_frame_icon02",
	[4] = "img_frame_icon03"
}

function TeamEquipIcon:ctor(target,runesTouch)
	self._target = target
	self._pos = nil --阵位
	self._slot = nil --装备位
	self._equipId = nil
	self._totalList = {} --总的更换列表
	self._noWearList = {} --未穿戴的更换列表
	self._effect1 = nil
	self._effect2 = nil
	self._otherCall = nil

	self._imageSketch = ccui.Helper:seekNodeByName(self._target, "ImageSketch")
	self._imageEmpty = ccui.Helper:seekNodeByName(self._target, "ImageEmpty")
	self._spriteAdd = ccui.Helper:seekNodeByName(self._target, "SpriteAdd")
	self._fileNodeName = ccui.Helper:seekNodeByName(self._target, "FileNodeName")
	cc.bind(self._fileNodeName, "CommonEquipName")
	self._fileNodeCommon = ccui.Helper:seekNodeByName(self._target, "FileNodeCommon")
	cc.bind(self._fileNodeCommon, "CommonEquipIcon")
	self._imageRedPoint = ccui.Helper:seekNodeByName(self._target, "ImageRedPoint")
	self._imageArrow = ccui.Helper:seekNodeByName(self._target, "ImageArrow")
	self._panelTouch = ccui.Helper:seekNodeByName(self._target, "PanelTouch")
	self._panelTouch:addClickEventListenerEx(handler(self, self._onPanelTouch))
	self._nodeImprint = ccui.Helper:seekNodeByName(self._target, "NodeImprint")
	cc.bind(self._nodeImprint,"CommonEquipImprint")
	local runesColumn = ccui.Helper:seekNodeByName(self._target, "RunesColumn")
	local EquipRunesColumn = require("app.scene.view.equipRunes.EquipRunesColumn")
	self._runesColumnIcon = EquipRunesColumn.new(runesColumn)
	if runesTouch then
		self._runesColumnIcon:setTouchCall(function ()
			G_SceneManager:showScene("equipTrain", self._equipId,EquipConst.EQUIP_TRAIN_RUNES,EquipConst.EQUIP_RANGE_TYPE_2)
		end)
	end
	
	self._nodeEffectDown = ccui.Helper:seekNodeByName(self._target, "NodeEffectDown")
	self._nodeEffectUp = ccui.Helper:seekNodeByName(self._target, "NodeEffectUp")
	self._fileNodeCommon:setTouchEnabled(false)
	local UIActionHelper = require("app.utils.UIActionHelper")
	UIActionHelper.playFloatEffect2(self._imageArrow)
	UIActionHelper.playBlinkEffect(self._spriteAdd)
end

function TeamEquipIcon:_initUI()
	self._imageSketch:setVisible(false)
	self._spriteAdd:setVisible(false)
	self._fileNodeCommon:setVisible(false)
	self._fileNodeName:setVisible(false)
	self._imageRedPoint:setVisible(false)
	self._imageArrow:setVisible(false)
	self._imageEmpty:setVisible(false)
	self._runesColumnIcon:setVisible(false)
end

function TeamEquipIcon:getEquipId()
	return self._equipId
end

function TeamEquipIcon:updateIcon(pos, slot)
	self._pos = pos
	self._slot = slot
	self._equipId = G_UserData:getBattleResource():getResourceId(pos, 1, slot)

	self:_initUI()

	if self._equipId then
		local equipData = G_UserData:getEquipment():getEquipmentDataWithId(self._equipId)
		local equipBaseId = equipData:getBase_id()
		self._fileNodeCommon:setVisible(true)
		self._fileNodeCommon:updateUI(equipBaseId)
		self._fileNodeCommon:setLevel(equipData:getLevel())
		self._fileNodeCommon:setRlevel(equipData:getR_level())
		
		local equipParams = self._fileNodeCommon:getItemParams()
		--self._fileNodeName:setName(equipBaseId)
		self._fileNodeName:setName2(equipParams)
		self._fileNodeName:setVisible(true)
		
		local equipCfg = equipData:getConfig()
		if equipCfg.Runes_type and 
			not (equipCfg.Runes_type == "") then
			
			local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_RUNES)
			if isOpen then 
				self._runesColumnIcon:setVisible(true)
				self._runesColumnIcon:updateUI(equipData,true)
			end
		end
		self._nodeImprint:updateUI(equipData)
		
	else
		self._fileNodeName:setVisible(false)
		--是否有可以穿戴装备的逻辑
		self._totalList, self._noWearList = G_UserData:getEquipment():getReplaceEquipmentListWithSlot(pos, slot, true)
		local isOpen = FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_EQUIP)
		if #self._noWearList > 0 and isOpen and self._isCanTouch then
			self._spriteAdd:setVisible(true)
			self._imageEmpty:setVisible(false)
		else
			self._imageEmpty:setVisible(true)
			self._spriteAdd:setVisible(false)
		end 
		self._runesColumnIcon:setVisible(false)
		self._nodeImprint:setVisible(false)
	end
end

function TeamEquipIcon:_onPanelTouch(sender, state)
	if not self._isCanTouch then
		return
	end

	local isOpen, des, info = FunctionCheck.funcIsOpened(FunctionConst.FUNC_EQUIP)
	if not isOpen then
		G_Prompt:showTip(des)
		return
	end
	
	if self._otherCall then
		self._otherCall(sender)
		return
	end

	if self._equipId then
		local callBack = handler(self, self._changeEquipCallBack)
		G_SceneManager:showScene("equipTrain", self._equipId, EquipConst.EQUIP_TRAIN_DETAIL, EquipConst.EQUIP_RANGE_TYPE_2)
	else
		if #self._noWearList == 0 then
            local TutorialBehaviorHelper = require("app.scene.view.tutorial.TutorialBehaviorHelper")
            if G_UserData:getBase():isNewGuide2() and not TutorialBehaviorHelper.isExtraPackageAssetFinish() then
                TutorialBehaviorHelper.showPopupDownload()
                return
            end
			local equipId = require("app.scene.view.team.TeamViewHelper").getSlotRecommendEquip(self._slot)
			local PopupItemGuider = require("app.ui.popup.PopupItemGuider").new(Lang.get("way_type_get"))
			PopupItemGuider:updateUI(TypeConvertHelper.TYPE_EQUIPMENT, equipId)
			PopupItemGuider:openWithAction()
		else
			local PopupChooseEquipHelper = require("app.ui.popup.PopupChooseEquipHelper")
			-- local popup = require("app.ui.popup.PopupChooseEquip2").new()
			-- local callBack = handler(self, self._onChooseEquip)
			-- popup:setTitle(Lang.get("equipment_wear_title"))
			-- popup:updateUI(PopupChooseEquipHelper.FROM_TYPE1, callBack, self._totalList, nil, nil, self._noWearList, self._pos)
			-- popup:openWithAction()
			local callBack = handler(self, self._changeEquipCallBack)
			local PopupChooseEquipHelper = require("app.ui.popup.PopupChooseEquipHelper")
			local popup =
				require("app.scene.view.equipChoose.PopupEquipChoose").new(
				self._pos,
				self._slot,
				callBack,
				PopupChooseEquipHelper.FROM_TYPE1
			)
			popup:openWithAction()
			--记录属性
			G_SignalManager:dispatch(SignalConst.EVENT_MAY_CHANGE_ATTR)
		end
	end
end

function TeamEquipIcon:_changeEquipCallBack(pos, slot, equipId)
	G_UserData:getEquipment():c2sAddFightEquipment(pos, slot, equipId)
end

function TeamEquipIcon:_onChooseEquip(equipId)
	G_UserData:getEquipment():c2sAddFightEquipment(self._pos, self._slot, equipId)
end

function TeamEquipIcon:showRedPoint(visible)
	self._imageRedPoint:setVisible(visible)
end

function TeamEquipIcon:showUpArrow(visible)
	self._imageArrow:setVisible(visible)
	if visible then
	end
end

--只显示
function TeamEquipIcon:onlyShow(slot, data, isShow,otherCall,level,isSelf)
	self:_initUI()
	self._panelTouch:setEnabled(false)
	self._nodeImprint:updateUI(data)
	if data then

		local baseId = data:getBase_id()
		self._fileNodeCommon:setVisible(true)
		self._fileNodeCommon:updateUI(baseId)
		self._fileNodeCommon:setLevel(data:getLevel())
		self._fileNodeCommon:setRlevel(data:getR_level())
		local cfg = data:getConfig()
		local runesType = cfg.Runes_type

		if runesType and
			not (runesType == "") and level then

			local isOpen = FunctionCheck.funcIsOpenedOther(FunctionConst.FUNC_RUNES,level)
			if isOpen then
				self._panelTouch:setEnabled(true)
				self._otherCall = otherCall
				self._runesColumnIcon:setVisible(true)
				if isSelf then
					self._runesColumnIcon:updateUI(data,true)
				else
					self._runesColumnIcon:updateOtherUI(data,true)
				end
			end
		end

		if isShow then
			self._fileNodeCommon:updateJadeSlot(data:getUserDetailJades() or {})
		end
		-- self._fileNodeName:setVisible(true)
		self._fileNodeName:setName(baseId)
	else
		-- self._imageSketch:loadTexture(Path.getUICommonFrame(SKETCH_RES[slot]))
		-- self._imageSketch:setVisible(true)
	end
end

function TeamEquipIcon:showEffect()
	self:_clearEffect()
	self._fileNodeCommon:showIconEffect()
end

function TeamEquipIcon:_clearEffect()
	self._fileNodeCommon:removeLightEffect()
end

function TeamEquipIcon:setNameWidth(width)
	self._fileNodeName:setNameWidth(width)
end

-- function TeamEquipIcon:convertToWorldSpace(pos)
-- 	self._target:convertToWorldSpace(pos)
-- end

function TeamEquipIcon:getSubNodeByName(name)
	self._target:getSubNodeByName(name)
end

function TeamEquipIcon:setTouchEnabled(isCanTouch)
	self._isCanTouch = isCanTouch
	self._spriteAdd:setVisible(isCanTouch)
end

-- 偏将无链接时：点击任意位置弹提示
function TeamEquipIcon:setViceTipMode()
	self._panelTouch:setEnabled(true)
	self._isCanTouch = true
	self._otherCall = function()
		G_Prompt:showTip(Lang.get("lang_hero_vice13"))
	end
end

-- 偏将有链接时：点击进入神装养成页面
function TeamEquipIcon:setViceEquipTouchMode(touchCall)
	self._panelTouch:setEnabled(true)
	self._isCanTouch = true
	self._otherCall = touchCall
end

return TeamEquipIcon
