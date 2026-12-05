--- author:liushiyin
--- date: 2020-03-05 11:01:00
--- des: 等待事件（执行单次动作） - Offline patch: catch buffered signals fired before TutorialWait ticks
local TutorialBehavior = import(".TutorialBehavior")
local TutorialWait = class("TutorialWait", TutorialBehavior)

function TutorialWait:ctor(content)
    TutorialWait.super.ctor(self, content)
    self._registeredActiveWait = nil
end

function TutorialWait:update()
    if not self._signal and not self._isDone then
        self:_addSignal()
    end
end

function TutorialWait:_unregisterActiveWait()
    if self._registeredActiveWait then
        local mgr = self:getManager()
        if mgr and mgr.unregisterActiveWait then
            mgr:unregisterActiveWait(self._registeredActiveWait)
        end
        self._registeredActiveWait = nil
    end
end

function TutorialWait:_addSignal()
    local eventId = self._content.eventId
    if eventId then
        local mgr = self:getManager()
        if mgr and mgr.consumePendingWaitEvent and mgr:consumePendingWaitEvent(eventId, 3) then
            self:log("TutorialWait:tick caught buffered event Done")
            self:_onEvent()
            return
        end
        self:log("TutorialWait:tick add event")
        if mgr and mgr.registerActiveWait then
            mgr:registerActiveWait(eventId)
            self._registeredActiveWait = eventId
        end
        self._signal = G_SignalManager:add(eventId, handler(self, self._onEvent))
    else
        self:log("TutorialWait no eventId Done")
        self._isDone = true
    end
end

function TutorialWait:_onEvent(id, message)
    if self._isDone then
        return
    end
    self._isDone = true
    self:_unregisterActiveWait()
    for _, node in ipairs(self._children) do
        node:tick()
    end
    self:log("TutorialWait eventId Done")
end

function TutorialWait:destroy()
    TutorialWait.super.destroy(self)
    self:_unregisterActiveWait()
    if self._signal then
        self._signal:remove()
        self._signal = nil
    end
end

return TutorialWait
