-- TutorialTipLayer.lua
--引导的提示层
--通常位于场景的最上层，用来屏蔽按钮击穿和提供某一个区域的访问，并提供相应的可能的提示信息

local TutorialTipLayer =
    class(
    "TutorialTipLayer",
    function()
        return cc.LayerColor:create(cc.c4b(100, 0, 0, 0))
    end
)

local function nowSec()
    return (os and os.time and os.time()) or (os and os.clock and os.clock()) or 0
end

function TutorialTipLayer:ctor()
    self:setName("TutorialTipLayer")
    self:setContentSize(G_ResolutionManager:getDesignCCSize())
    self._nodeRoot = cc.Node:create()
    self:addChild(self._nodeRoot)
    -- 可触摸的区域，默认都不可触摸
    self._touchRect = cc.rect(0, 0, 0, 0)
    self._piercethroughRect = cc.rect(0, 0, 0, 0)
    self._emptyRectSince = nowSec()
    -- 授权触摸区域，默认没有
    self._authTouchRect = {}

    -- 注册node事件，不过不使用quick的
    self:registerScriptHandler(
        function(event)
            if event == "enter" then
                self:onEnter()
            elseif event == "exit" then
                self:onExit()
            end
        end
    )

    -- 触摸事件监听
    local listener = cc.EventListenerTouchOneByOne:create()
    listener:setSwallowTouches(true)
    listener:registerScriptHandler(handler(self, self._onTouchEvent), cc.Handler.EVENT_TOUCH_BEGAN)
    listener:registerScriptHandler(handler(self, self._onTouchEvent), cc.Handler.EVENT_TOUCH_MOVED)
    listener:registerScriptHandler(handler(self, self._onTouchEvent), cc.Handler.EVENT_TOUCH_ENDED)

    self._touchListener = listener
    self._swallowEnabled = true

    cc.Director:getInstance():getEventDispatcher():addEventListenerWithSceneGraphPriority(listener, self)
end

function TutorialTipLayer:setSwallowTouches(enabled)
    self._swallowEnabled = (enabled ~= false)
    if self._touchListener then
        self._touchListener:setSwallowTouches(self._swallowEnabled)
    end
end

function TutorialTipLayer:onEnter()
end

function TutorialTipLayer:onExit()
end

function TutorialTipLayer:destroy()
    if self._touchListener then
        cc.Director:getInstance():getEventDispatcher():removeEventListener(self._touchListener)
        self._touchListener = nil
    end
end

--高亮点击区域
function TutorialTipLayer:showHighLightClick(targetPosition, info, configName)
    local function createClipNode(bShowClippingNode)
        local stencil = cc.Node:create()
        if bShowClippingNode then
            if not self._clippingNode then
                self._clippingNode = cc.ClippingNode:create()
                local contentSize = G_ResolutionManager:getDesignCCSize()
                local layerColor = cc.LayerColor:create(cc.c4b(0, 0, 0, 127), display.width + 600, display.height * 2)
                self._clippingNode:addChild(layerColor)
                self._clippingNode:setInverted(true)
                self._clippingNode:setAlphaThreshold(0.8)
                self._clippingNode:setName("clippingNode")
                self:addChild(self._clippingNode, -1)
                self._clippingNode:setPositionX(-300)
            end
            self._clippingNode:setStencil(stencil)
        end

        local imageCircle = nil
        if info and info.light and info.light > 0 then
            local image = display.newSprite(Path.getGuideRes(tostring("mask")))
            image:setAnchorPoint(cc.p(0.5, 0.5))
            stencil:addChild(image)

            imageCircle = display.newSprite(Path.getGuideRes(tostring(info.light)))
            G_EffectGfxMgr:createUIPlayGfx(imageCircle, "effect_chuping_ui")
            imageCircle:setPosition(targetPosition)
            imageCircle:setName("imageCircle")
            self:addChildToRoot(imageCircle)
        end

        stencil:setPosition(cc.p(targetPosition.x + 300, targetPosition.y))
        return stencil, imageCircle
    end

    if configName and configName.hasKey("circle") and info.circle == 1 then
        if info.black == 1 then --1则显示黑屏
            return createClipNode(true)
        else
            return createClipNode(false)
        end
    else
        if info.black == 1 then --1则显示黑屏
            return createClipNode(true)
        end
    end

end

function TutorialTipLayer:_hasActiveTouchArea()
    if self._callback ~= nil and self._touchRect and (self._touchRect.width > 0 or self._touchRect.height > 0) then
        return true
    end
    if self._piercethroughCallback ~= nil and self._piercethroughRect and (self._piercethroughRect.width > 0 or self._piercethroughRect.height > 0) then
        return true
    end
    if self._touchCallback ~= nil then
        return true
    end
    if self._nodeRoot and self._nodeRoot.getChildrenCount and self._nodeRoot:getChildrenCount() > 0 then
        return true
    end
    return false
end

function TutorialTipLayer:_onTouchEvent(touch, event)
    if self._shield then
        return
    end
    local eventCode = event:getEventCode()

    local location = touch:getLocation()
    local x, y = location.x, location.y
    if self._touchCallback then
        self._touchCallback(touch, event)
    end
    if eventCode == cc.EventCode.BEGAN then
        -- Jika step tutorial (mis. TutorialStoryChat / TutorialTalk pierce) sengaja menonaktifkan swallowTouches,
        -- biarkan sentuhan lewat tanpa memicu escape hatch atau merusak _piercethroughRect.
        if self._swallowEnabled == false then
            return false
        end
        -- Anti-Stuck Touch Escape: jika tutorial tidak lagi aktif atau tip layer kosong > 8s, lepaskan sentuhan
        -- (JANGAN pernah menimpa self._piercethroughRect agar langkah TutorialFinger berikutnya tidak tembus!)
        if G_TutorialManager and G_TutorialManager.isDoingStep and not G_TutorialManager:isDoingStep() then
            if G_TutorialManager.removeTipLayer then
                pcall(function() G_TutorialManager:removeTipLayer() end)
            end
            return false
        end
        if not self:_hasActiveTouchArea() then
            self._emptyRectSince = self._emptyRectSince or nowSec()
            if (nowSec() - self._emptyRectSince) >= 8 then
                return false
            end
        else
            self._emptyRectSince = nil
        end
        logWarn("cc.EventCode.BEGAN 1")
        local nodePos = self:convertToNodeSpace(cc.p(x, y))
        local retValue = cc.rectContainsPoint(self._piercethroughRect, nodePos)
        if retValue then
            if self._piercethroughCallback then
                self._piercethroughCallback()
                self._piercethroughCallback = nil
            end
            logWarn("cc.EventCode.BEGAN 2")
            return false
        end
        logWarn("cc.EventCode.BEGAN 3")
        return true
    end

    if eventCode == cc.EventCode.ENDED then
        local nodePos = self:convertToNodeSpace(cc.p(x, y))
        local rect = self._touchRect
        local retValue = cc.rectContainsPoint(rect, nodePos)
        logNewT("TutorialTipLayer:_onTouchEvent(touch, event)" .. tostring(retValue))
        if retValue then
            logWarn(" cc.EventCode.ENDED 1")
            if self._callback then
                logWarn(" cc.EventCode.ENDED 2")
                logNewT("TutorialTipLayer:callback(touch, event)" .. tostring(retValue))
                local cb = self._callback
                self._callback = nil
                self._touchRect = cc.rect(0, 0, 0, 0)
                self._emptyRectSince = nowSec()
                local ok = xpcall(function() cb(location) end, __G__TRACKBACK__ or function(e) return e end)
                if not ok then
                    -- Jika callback gagal (exception), pulihkan hitbox agar tombol tutorial tidak mati permanen
                    self._callback = cb
                    self._touchRect = rect
                    self._emptyRectSince = nil
                end
            end
        end
    end
end

function TutorialTipLayer:showFinger(targetPosition, offset)
    local finger = self._nodeRoot:getChildByName("Finger")
    if not finger then
        finger = G_EffectGfxMgr:createUIPlayGfx(self._nodeRoot, "effect_chuping_shou")
        finger:setName("Finger")
    end
    finger:setPosition(targetPosition)
    return finger
end

function TutorialTipLayer:showTouchFinger(targetPosition, cirPos)
    local finger = self._nodeRoot:getChildByName("Finger")
    if not finger then
        finger =
            G_EffectGfxMgr:createUIPlayGfx(
            self._nodeRoot,
            "effect_chuping_anzhu",
            function(event)
                -- if event == "1" then
                --     local finger2 = self._nodeRoot:getChildByName("Finger2")
                --     if not finger2 then
                --         finger2 = G_EffectGfxMgr:createUIPlayGfx(self._nodeRoot, "effect_chuping_manman")
                --         finger2:setName("Finger2")
                --         finger2:setPosition(cirPos)
                --     end
                -- end
            end,
            function(event)
            end
        )
        finger:setName("Finger")
    end
    finger:setPosition(targetPosition)
    return finger
end

function TutorialTipLayer:showDarkMask()
    local contentSize = G_ResolutionManager:getDesignCCSize()
    local layerColor = cc.LayerColor:create(cc.c4b(0, 0, 0, 127), contentSize.width, contentSize.height)
    layerColor:setName("DarkMask")
    self:addChildToRoot(layerColor)
end

-- 设置触摸区域
-- 触发点击事件
function TutorialTipLayer:setTouchRect(rect, callback)
    self._touchRect = rect or cc.rect(0, 0, 0, 0)
    self._callback = callback
    -- Pastikan _piercethroughRect bersih & swallowTouches aktif saat langkah jari baru dimulai
    self._piercethroughRect = cc.rect(0, 0, 0, 0)
    self._piercethroughCallback = nil
    if callback ~= nil and self._touchRect.width > 0 and self._touchRect.height > 0 then
        self:setSwallowTouches(true)
    end
    if self:_hasActiveTouchArea() then
        self._emptyRectSince = nil
    else
        self._emptyRectSince = nowSec()
    end
end

--主要是针对在新手引导当中，哪些位置是可以放过点击的，除此之外的位置则不可以放过
function TutorialTipLayer:setPiercethroughTouhRect(rect, callback)
    self._piercethroughRect = rect or cc.rect(0, 0, 0, 0)
    self._piercethroughCallback = callback
    self._touchRect = cc.rect(0, 0, 0, 0)
    self._callback = nil
    if callback ~= nil and self._piercethroughRect.width > 0 and self._piercethroughRect.height > 0 then
        self:setSwallowTouches(true)
    end
    if self:_hasActiveTouchArea() then
        self._emptyRectSince = nil
    else
        self._emptyRectSince = nowSec()
    end
end

--清理所有的提示，主要是手之类的
function TutorialTipLayer:clearTip(clearAll)
    -- 现在先简单粗暴移除所有添加的对象，因为其本身没有其他对象要显示
    if self._clippingNode then
        if clearAll then
            self._clippingNode:removeFromParent()
            self._clippingNode = nil
        else
            self._clippingNode:getStencil():removeAllChildren()
        end
    end
    self._nodeRoot:removeAllChildren()
    if clearAll then
        self._touchRect = cc.rect(0, 0, 0, 0)
        self._callback = nil
        self._piercethroughRect = cc.rect(0, 0, 0, 0)
        self._piercethroughCallback = nil
        self._touchCallback = nil
        self._emptyRectSince = nowSec()
    end
end

function TutorialTipLayer:setTouchCallback(callback)
    self._touchCallback = callback
end

function TutorialTipLayer:addChildToRoot(node)
    self._nodeRoot:addChild(node)
end

-- 屏蔽点击
function TutorialTipLayer:shieldTouched(enabled)
    self._shield = enabled
end

return TutorialTipLayer
