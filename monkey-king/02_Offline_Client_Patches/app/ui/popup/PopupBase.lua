local UIHelper = require("yoka.utils.UIHelper")
local UIConst = require("app.const.UIConst")
local ViewBase = require("app.ui.ViewBase")
local PopupBase = class("PopupBase", ViewBase)

local PrioritySignal = require("yoka.event.PrioritySignal")

local LAYER_COLOR_PERCENT = UIConst.COMMON_POP_BASE_COVER_OPACITY

PopupBase.BG_TYPE_ALL = 1 -- 背景类型1，显示高斯模糊图+遮罩
PopupBase.BG_TYPE_SHADER = 2 -- 背景类型2，显示遮罩
PopupBase.BG_TYPE_BLUR = 3 -- 背景类型3，显示高斯模糊
PopupBase.BG_TYPE_NONE = 4 -- 背景类型4，什么都不创建

local function validateModalLayerVisible()
	crashPrint("validateModalLayerVisible 1")
	local runningScene = G_SceneManager:getRunningScene()
	local rootPopupNode = runningScene:getPopupNode()
	if rootPopupNode ~= nil then
		local childrens = rootPopupNode:getChildren()
		local numChild = #childrens
		local list = {}
		if numChild > 0 then
			for i = 1, numChild do
				local modalLayer = childrens[i]
				if modalLayer:getChildByName("popModalLayer") ~= nil and modalLayer:isAllowHide() then
					list[#list + 1] = modalLayer
					modalLayer:setVisible(false)
					logWarn("validateModalLayerVisible not visibled")
				end
			end

			if #list > 0 then
				local topModalLayer = list[#list]
				if topModalLayer ~= nil then
					topModalLayer:setVisible(true)
					logWarn("validateModalLayerVisible visibled")
				end
			end
		end
	end
	crashPrint("validateModalLayerVisible 2")
end

function PopupBase:ctor(resource, isClickOtherClose, isNotCreateShade, noShadow)
    self._randomKey = self.__cname..math.random(1,10000)

	self._isShowFinish = true
	self._openWithTarget = false
	self._noShadow = noShadow or false
	self._isClickOtherClose = isClickOtherClose == nil and true or isClickOtherClose
	self._isAllowHide = false

	self.isNotCreateShade = isNotCreateShade

    self._noGaussar     = false
	self._hasAddedGaussianRef = false

	PopupBase._seq = (PopupBase._seq or 0) + 1
	self._popupName = "popup_" .. os.time() .. "_" .. PopupBase._seq .. "_" .. math.random(1000, 9999)
	
	self._bCloseWithAction = true

	local scene = G_SceneManager:getRunningScene()

	PopupBase.super.ctor(self, resource)
	
	self:_initButtonCloseSound(resource)
	
	self:_showColorShader()

	self.signal = PrioritySignal.new("string")
end

function PopupBase:_initButtonCloseSound(resource)
	if resource and resource.binding then
		for btnName, v in pairs(resource.binding) do
			for i, info in ipairs(v.events) do
				if info.method == "close" then
					if self[btnName]["setCloseSound"] then
						self[btnName]:setCloseSound()
					end
				end
			end
		end
	end
end

function PopupBase:_isGaussionBlur()
	if self.isNotCreateShade then
		return false
	end

	--暂时保留
	if G_SceneManager:getRunningScene():isGaussianEnabled() == false then
		return false
	end

	return true
end
function PopupBase:_closeGaussianBlur()
	if not self._hasAddedGaussianRef then
		return
	end
	self._hasAddedGaussianRef = false
	if self:_isGaussionBlur() == false then
		return
	end

	G_SceneManager:removeGaussianRef()
	cc.Director:getInstance():getTextureCache():removeTextureForKey("capriteadu"..self._randomKey)
end
function PopupBase:_showGaussianBlur()
	crashPrint("PopupBase:_showGaussianBlur 1")
	if self:_isGaussionBlur() == false then
		return
	end

    if self._noGaussar then
        return
    end
	
	if self._spriteBlur then
		return
	end

	local hidForBlur = false
	if G_SceneManager:getGaussianRef() == 0 then
		crashPrint("PopupBase:_showGaussianBlur 2")
		self:setVisible(false)
		hidForBlur = true
	end
	if not self._hasAddedGaussianRef then
		self._hasAddedGaussianRef = true
		G_SceneManager:addGaussianRef()
	end
	
	crashPrint("PopupBase:_showGaussianBlur 3")
	cc.utils:gaussianBlur(handler(self, self._addCaptureBlurImage), 2) --重度模糊
	if hidForBlur then
		local okSched, scheduler = pcall(require, "cocos.framework.scheduler")
		if okSched and scheduler and scheduler.performWithDelayGlobal then
			scheduler.performWithDelayGlobal(function()
				if not tolua.isnull(self) and not self:isVisible() then
					self:setVisible(true)
				end
			end, 0.15)
		end
	end
end

function PopupBase:_addCaptureBlurImage(ret, image)
	crashPrint("PopupBase:_addCaptureBlurImage 1")
	if tolua.isnull(self) then
		crashPrint("PopupBase:_addCaptureBlurImage after callback, pop is nil.")
		return
	end
	self:setVisible(true)
	crashPrint("PopupBase:_addCaptureBlurImage 2")
	if self._spriteBlur then
		return
	end
	if image == nil then
		return
	end
	if ret == false then
		return
	end

	if self:getChildByName("blueImage") then
		self:removeChildByName("blueImage")
	end
	if self:getChildByName("blueLayerColor") then
		self:removeChildByName("blueLayerColor")
	end
	cc.Director:getInstance():getTextureCache():removeTextureForKey("capriteadu"..self._randomKey)

	local texture = cc.Director:getInstance():getTextureCache():addImage(image, "capriteadu"..self._randomKey)
	local spriteBlur = cc.Sprite:createWithTexture(texture)
	local wSize = cc.Director:getInstance():getWinSize()
	local screenSize = wSize --G_ResolutionManager:getDesignCCSize()

	local layerPercent = LAYER_COLOR_PERCENT
	local layerColor = cc.LayerColor:create(cc.c4b(0, 0, 0, 255 * layerPercent))
	if layerColor then
		layerColor:setAnchorPoint(0.5, 0.5)
		layerColor:setIgnoreAnchorPointForPosition(false)
		layerColor:setTouchEnabled(false)
		layerColor:setName("blueLayerColor")
		self:addChild(layerColor, -2)
	end
	if spriteBlur then
		spriteBlur:setName("blueImage")
		spriteBlur:setContentSize(screenSize)
		spriteBlur:setAnchorPoint(cc.p(0.5, 0.5))
		spriteBlur:setPosition(0, 0)
		self:addChild(spriteBlur, -3)
		self._spriteBlur = spriteBlur
	end

	crashPrint("PopupBase:_addCaptureBlurImage 3")
	
	if not self.onEnterFinish_ then
		return
	end

	self:onEnterFinish_()
end

function PopupBase:_showColorShader(layerPercent)
	if self._noShadow then
		return
	end
	logWarn("xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx1111111111111111111111")
	layerPercent = layerPercent or LAYER_COLOR_PERCENT
	self._layerColor = cc.LayerColor:create(cc.c4b(0, 0, 0, 255 * layerPercent))
	self._layerColor:setAnchorPoint(0.5, 0.5)
	self._layerColor:setIgnoreAnchorPointForPosition(false)
	self:addChild(self._layerColor, -5)
	self._layerColor:setTouchEnabled(true)
	self._layerColor:setTouchMode(cc.TOUCHES_ONE_BY_ONE)
	self._layerColor:registerScriptTouchHandler(handler(self, self.onTouchHandler))
	self._layerColor:setName("popModalLayer")
	self._layerColor:setVisible(false)
end

function PopupBase:setColorLayerVisible(visible)
	crashPrint("PopupBase:setColorLayerVisible visible "..tostring(visible))
	if self._layerColor then
		self._layerColor:setVisible(visible)
	end
	crashPrint("PopupBase:setColorLayerVisible 2")
end

-- Cek apakah titik sentuh dunia (x, y) berada di luar area dialog utama popup
function PopupBase:_isTouchOutsideResource(x, y)
	if not self._resourceNode then
		return true
	end
	local worldPt = cc.p(x, y)
	local localPt = self.convertToNodeSpace and self:convertToNodeSpace(worldPt) or worldPt
	local rect = self._resourceNode:getBoundingBox()
	-- Jika _resourceNode berukuran layar penuh (>= 1000x580, misal PopupPassRewards / CommonContinueNode),
	-- cek panel dialog di dalamnya bila ada; jika tidak ada panel dialog kecil atau ada teks "Tap di tempat kosong",
	-- izinkan tap pada layer belakang menutup popup.
	if rect and rect.width >= 1000 and rect.height >= 580 then
		if self._imageDianjiguanbi or self._commonContinueNode then
			return true
		end
		local inner = self._panelBg or self._imageBg or self._commonNodeBk
			or (self._resourceNode.getChildByName and (
				self._resourceNode:getChildByName("Panel_bg")
				or self._resourceNode:getChildByName("Image_bg")
				or self._resourceNode:getChildByName("Image_bg_all")
			))
		if inner and inner.getBoundingBox then
			local ir = inner:getBoundingBox()
			if ir and (ir.width < 1000 or ir.height < 580) and ir.width > 0 and ir.height > 0 then
				local parent = inner.getParent and inner:getParent() or self._resourceNode
				local innerPt = (parent and parent.convertToNodeSpace) and parent:convertToNodeSpace(worldPt) or localPt
				return not cc.rectContainsPoint(ir, innerPt)
			end
		end
		return true
	end
	return not cc.rectContainsPoint(rect, localPt)
end

--
function PopupBase:onTouchHandler(event, x, y)
	if event == "began" then
		return true
	elseif event == "ended" then
		-- Gunakan _isShowFinish (bukan self:getNumberOfRunningActions() == 0, karena aksi blink/timer
		-- yang berjalan di self akan membuat getNumberOfRunningActions() > 0 selamanya)
		if self._isClickOtherClose and self._resourceNode then
			if self._isShowFinish == true then
				if self:_isTouchOutsideResource(x, y) then
					self:closeUnderTouch()
				end
			end
		end
	end
end

function PopupBase:closeUnderTouch()
	if self._otherCloseCallback then
		self._otherCloseCallback()
	end
	self:closeWithAction()
end

--hark code 重载了NodeExOnEnter函数。
--因为每次进入enter界面需要重新高斯模糊执行一下
--如果觉得有问题或者不理解，请找hedili
function PopupBase:onEnter_()
	G_SignalManager:dispatch(SignalConst.EVENT_POPUP_TO_REMOVE_AIM)
	self:onEnter()
	crashPrint("PopupBase:onEnter_()"..tostring(self.__cname))

	if tolua.isnull(self) then
		-- 这里弹窗监听了NodeEx的onEnter_方法，调用onEnter，在某些子类中，比如PopupMineUser，可能存在onEnter时，移除弹窗的情况，这时走到这里会发现self是野指针，造成下面的调用通通异常
		return
	end
	
	self:_showGaussianBlur()

	if not self.onEnterCallback_ then
		return
	end

	self:onEnterCallback_()
end

function PopupBase:onExit_()
	local ResourceExManager = require("app.manager.ResouceExManager")
	ResourceExManager.getInstance():updateTextureInfo()
	self:onExit()
	logWarn("PopupBase:onExit_()")

	self:_closeGaussianBlur()

	if not self.onExitCallback_ then
		return
	end
	self:onExitCallback_()
end

function PopupBase:onCleanup()
	self:_closeGaussianBlur()
end

--
function PopupBase:open(zorder)
	validateModalLayerVisible()
	self._spriteBlur = nil
	local scene = G_SceneManager:getRunningScene()
	scene:addChildToPopup(self,zorder)
	
	G_AudioManager:playPopupOpenSound()
end

--弹窗放到断线层
function PopupBase:openToOfflineLevel()
	self:setPosition(G_ResolutionManager:getDesignCCPoint())
	G_TopLevelNode:addToOfflineLevel(self)
end

-- 弹窗放到菊花层
function PopupBase:addToWaitingLevel()
	self:setPosition(G_ResolutionManager:getDesignCCPoint())
	G_TopLevelNode:addToWaitingLevel(self)
end

function PopupBase:openToExitGameLevel()
	self:setPosition(G_ResolutionManager:getDesignCCPoint())
	G_TopLevelNode:addExitGameLevel(self)
end

function PopupBase:onClose()
end

--
function PopupBase:close()
	pcall(function() self:onClose() end)
	if self.signal then
		pcall(function() self.signal:dispatch("close") end)
	end
	if self._closeCallback then
		pcall(self._closeCallback)
	end
	self:removeFromParent()
	validateModalLayerVisible()
end

function PopupBase:_validateModalLayerVisible()
    validateModalLayerVisible()
end

--普通弹窗
local openInitScale = 0.7 --打开弹窗初始大小
local openInitScaleMAX = 1.1 --打开弹窗最大大小
local openInitOpacity = 1 --1为直接出现，0~0.99为渐隐出现
local openScaleTime1 = 0.1 --打开弹窗大小变化时间1
local openScaleTime2 = 0.1 --打开弹窗大小变化时间2
local openOpacityTime = 0 --打开弹窗透明度变化时间

local closeTime = 0.1 --关闭用时
local closeScale = 0.2 --关闭最终大小
local closeOpacity = 1 --1为直接消失，0~0.99为渐隐消失

--拉条
local sp_openInitScale = 1 --打开弹窗初始大小
local sp_openInitScaleMAX = 1 --打开弹窗最大大小
local sp_openInitOpacity = 1 --1为直接出现，0~0.99为渐隐出现
local sp_openScaleTime = 0.4 --打开弹窗大小变化时间
local sp_openScaleTime1 = 0.3 --打开弹窗大小变化时间1
local sp_openScaleTime2 = 0.1 --打开弹窗大小变化时间2
local sp_openOpacityTime = 0 --打开弹窗透明度变化时间

local sp_closeTime = 0 --关闭用时
local sp_closeScale = 1 --关闭最终大小
local sp_closeOpacity = 1 --1为直接消失，0~0.99为渐隐消失

--立绘
local sp_heroX = -40 --立绘偏移
local sp_heroOpacity = 1 --1为直接出现，0~0.99为渐隐出现
local sp_heroXTime = 0.8 --移动时间
local sp_heroOpacityTime = 0.6 --透明度变化时间

--右侧内容偏移
local sp_rightX = 20 --右侧内容偏移
local sp_rightOpacity = 1 --1为直接出现，0~0.99为渐隐出现
local sp_rightXTime = 0.8 --移动时间
local sp_rightOpacityTime = 0.6 --透明度变化时间

--
function PopupBase:getOpenAction()
	local bounce =
		cc.Sequence:create(cc.ScaleTo:create(openScaleTime1, openInitScaleMAX), cc.ScaleTo:create(openScaleTime2, 1))

	if openInitOpacity ~= 1 then
		return cc.Spawn:create(bounce, cc.FadeIn:create(openOpacityTime))
	else
		return cc.Spawn:create(bounce)
	end
end

function PopupBase:getOpenAction2()
	local bounce =
		cc.Sequence:create(cc.ScaleTo:create(sp_openScaleTime1, sp_openInitScaleMAX), cc.ScaleTo:create(sp_openScaleTime2, 1))
	if sp_openInitOpacity ~= 1 then
		return cc.Spawn:create(bounce, cc.FadeIn:create(sp_openOpacityTime))
	else
		return cc.Spawn:create(bounce)
	end
end

--
function PopupBase:getCloseAction()
	if openInitOpacity ~= 1 then
		return cc.Spawn:create(cc.ScaleTo:create(closeTime, closeScale), cc.FadeOut:create(closeTime))
	else
		return cc.Spawn:create(cc.ScaleTo:create(closeTime, closeScale))
	end
end

function PopupBase:getCloseAction2()
	if sp_openInitOpacity ~= 1 then
		return cc.Spawn:create(cc.ScaleTo:create(sp_closeTime, sp_closeScale), cc.FadeOut:create(sp_closeTime))
	else
		return cc.Spawn:create(cc.ScaleTo:create(sp_closeTime, sp_closeScale))
	end
end

--
function PopupBase:openWithAction(zorder)
	self:open(zorder)

	if self._noAction then
		return
	end

	self._resourceNode:setCascadeOpacityEnabled(true)
	if openInitOpacity ~= 1 then
		self._resourceNode:setOpacity(openInitOpacity * 255)
	end
	self._resourceNode:setScale(openInitScale)
	self._isShowFinish = false
	self._resourceNode:runAction(
		cc.Sequence:create(
			cc.DelayTime:create(0.05),
			self:getOpenAction(),
			cc.CallFunc:create(
				function()
					self.signal:dispatch("open")
					self._isShowFinish = true
					G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_POPUP_FINISH)
					self:onShowFinish()
				end
			)
		)
	)
end

function PopupBase:openWithAction2(nodeLeft, nodeRight,zorder)
	self._popUpType = 1
	self:open(zorder)

	if self._noAction then
		return
	end

	self:nodeLeftMove(nodeLeft)
	self:nodeRightMove(nodeRight)

	self._resourceNode:setCascadeOpacityEnabled(true)
	if sp_openInitOpacity ~= 1 then
		self._resourceNode:setOpacity(sp_openInitOpacity * 255)
	end
	self._resourceNode:setScale(sp_openInitScale)
	self._isShowFinish = false
	self._resourceNode:runAction(
		cc.Sequence:create(
			cc.DelayTime:create(0.05),
			self:getOpenAction2(),
			cc.CallFunc:create(
				function()
					self.signal:dispatch("open")
					self._isShowFinish = true
					G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_POPUP_FINISH)
					self:onShowFinish()
				end
			)
		)
	)
end

function PopupBase:nodeLeftMove(node)
	if not node then
		return
	end
	local move = cc.MoveBy:create(sp_heroXTime, cc.p(-sp_heroX, 0))
	local easeMove = cc.EaseExponentialOut:create(move)
	node:setCascadeOpacityEnabled(true)
	node:setPositionX(sp_heroX)
	node:setOpacity(sp_heroOpacity * 255)
	node:runAction(
		cc.Sequence:create(
			cc.DelayTime:create(0.05),
			cc.Spawn:create(easeMove, cc.FadeIn:create(sp_heroOpacityTime))
		)
	)
end

function PopupBase:nodeRightMove(node)
	if not node then
		return
	end
	local move = cc.MoveBy:create(sp_rightXTime, cc.p(-sp_rightX, 0))
	local easeMove = cc.EaseExponentialOut:create(move)
	node:setCascadeOpacityEnabled(true)
	node:setPositionX(sp_rightX)
	node:setOpacity(sp_rightOpacity * 255)
	node:runAction(
		cc.Sequence:create(
			cc.DelayTime:create(0.05),
			cc.Spawn:create(easeMove, cc.FadeIn:create(sp_rightOpacityTime))
		)
	)
end

function PopupBase:openWithTarget(target, hideColor)
	local function onClickShader(x, y)
		if self._isShowFinish == true then
			if self:_isTouchOutsideResource(x, y) then
				if self._layerColor then
					self._layerColor:removeFromParent()
				end
			end
		end
	end
	local function onTouch(event, x, y)
		if event == "began" then
			return true
		elseif event == "ended" then
			onClickShader(x, y)
		end
	end

	local alpha = 255 * LAYER_COLOR_PERCENT
	if hideColor then
		alpha = 0
	end

	local layerColor = cc.LayerColor:create(cc.c4b(0, 0, 0, alpha))
	layerColor:setAnchorPoint(0.5, 0.5)
	layerColor:setIgnoreAnchorPointForPosition(false)
	layerColor:setTouchEnabled(true)
	layerColor:setTouchMode(cc.TOUCHES_ONE_BY_ONE)
	layerColor:registerScriptTouchHandler(onTouch)
	layerColor:addChild(self)
	self._layerColor = layerColor
	local scene = G_SceneManager:getRunningScene()
	scene:addChildToPopup(layerColor)

	--self._resourceNode:setAnchorPoint(cc.p(0,0))
	self._resourceNode:setCascadeOpacityEnabled(true)
	self._resourceNode:setOpacity(0)
	self._resourceNode:setScale(0.2)
	local UIActionHelper = require("app.utils.UIActionHelper")
	-- 目标位置
	local width = G_ResolutionManager:getDesignWidth()
	local height = G_ResolutionManager:getDesignHeight()
	local position = target and cc.p(target:convertToWorldSpaceAR(cc.p(0, 0))) or cc.p(width * 0.5, height * 0.5)
	self:setPosition(position)
	-- 弹框动画，要控制获取一下弹框动画
	local action = UIActionHelper.popupAction(position)
	self._resourceNode:runAction(
		cc.Sequence:create(
			action,
			cc.CallFunc:create(
				function()
					self.signal:dispatch("open")
					self._isShowFinish = true
					G_SignalManager:dispatch(SignalConst.EVENT_TUTORIAL_POPUP_FINISH)
					self:onShowFinish()
				end
			)
		)
	)

	self.close = function()
		self.signal:dispatch("close")
		self._layerColor:removeFromParent()
	end
end

--
function PopupBase:closeWithAction(type)
	if not self._bCloseWithAction then
		self:close()
		return
	end
	local closeAction
	if self._popUpType then
		closeAction = self:getCloseAction2()
	else
		closeAction = self:getCloseAction()
	end
	if not self._resourceNode then
		self:close()
		return
	end
	self._resourceNode:stopAllActions()
	self._resourceNode:setCascadeOpacityEnabled(true)
	self._resourceNode:runAction(
		cc.Sequence:create(
			closeAction,
			cc.CallFunc:create(
				function()
					self:close()
				end
			)
		)
	)
end

function PopupBase:onShowFinish()
	-- assert(false,"PopupBase:onShowFinish() PopupBase:onShowFinish()")
end

function PopupBase:setShowFinish(showFinish)
	self._isShowFinish = showFinish
end

function PopupBase:isShowFinish()
	return self._isShowFinish
end

function PopupBase:setClickOtherClose(isClickOtherClose)
	self._isClickOtherClose = isClickOtherClose
end

function PopupBase:setClickOtherCloseCallback(otherCloseCallback)
	self._otherCloseCallback = otherCloseCallback
end

function PopupBase:setAllowHide(allowHide)
	self._isAllowHide = allowHide
end

function PopupBase:isAllowHide()
	return self._isAllowHide
end

function PopupBase:setCloseCallback(callback)
	self._closeCallback = callback
end

function PopupBase:setCloseWithAction(bCloseWithAction)
	self._bCloseWithAction = bCloseWithAction
end

function PopupBase:setGaussianEnabled(bEnable)
    self._noGaussar = not bEnable
end
return PopupBase
