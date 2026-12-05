-- Lingkungan stub cocos2d-x minimal untuk menjalankan modul offline di Lua 5.5 (PC).
local HARNESS = arg and arg[0] and arg[0]:match("^(.*)[/\\]") or "."
local PATCH = HARNESS .. "/../../02_Offline_Client_Patches/"
local ORIG = HARNESS .. "/../../../MonkeyKing_Project/02_Lua_Source_Code/"
PATCH_DIR = PATCH
ORIG_DIR = ORIG
WRITABLE = os.getenv("HARNESS_WRITABLE") or (HARNESS .. "/writable/")

package.path = PATCH .. "?.lua;" .. ORIG .. "?.lua;" .. HARNESS .. "/?.lua;" .. package.path

-- Lua 5.1 compat
unpack = unpack or table.unpack
loadstring = loadstring or load

cc = {exports = _G}
cc.c3b = function(r, g, b) return {r = r, g = g, b = b} end
cc.p = function(x, y) return {x = x, y = y} end
cc.size = function(w, h) return {width = w, height = h} end
require("cocos.cocos2d.functions")      -- class, handler, string.split/trim, checkint ...
readOnly = readOnly or function(t) return t end
json = require("minijson")
crashPrint = function() end
logWarn = function() end
release_print = print
dump = function() end
tolua = {isnull = function(o) return o == nil end}

-- ---------------------------------------------------------------- FileUtils
local function exists(p)
    local f = io.open(p, "rb")
    if f then f:close() return true end
    return false
end
local FU = {}
function FU:getWritablePath() return WRITABLE end
function FU:isDirectoryExist(d) return exists(d .. "/.keep") end
function FU:createDirectory(d)
    os.execute('mkdir "' .. d:gsub("/", "\\") .. '" 2>nul')
    local f = io.open(d .. "/.keep", "wb"); if f then f:close() end
    return true
end
function FU:isFileExist(p) return exists(p) end
function FU:getStringFromFile(p)
    local f = io.open(p, "rb"); if not f then return "" end
    local s = f:read("a"); f:close(); return s
end
function FU:writeStringToFile(s, p)
    local f = io.open(p, "wb"); if not f then return false end
    f:write(s); f:close(); return true
end
function FU:removeFile(p) return os.remove(p) ~= nil end
function FU:renameFile(dir, old, new) return os.rename(dir .. old, dir .. new) ~= nil end
cc.FileUtils = {getInstance = function() return FU end}

-- ---------------------------------------------------------------- scheduler (antre manual)
SCHED_QUEUE = {}
package.preload["cocos.framework.scheduler"] = function()
    return {
        performWithDelayGlobal = function(fn, delay) table.insert(SCHED_QUEUE, fn) return #SCHED_QUEUE end,
        scheduleGlobal = function() return 0 end,
        unscheduleGlobal = function() end,
    }
end
function runScheduler()
    local guard = 0
    while #SCHED_QUEUE > 0 do
        local q = SCHED_QUEUE; SCHED_QUEUE = {}
        for _, fn in ipairs(q) do fn() end
        guard = guard + 1
        assert(guard < 100, "scheduler loop")
    end
end

-- ---------------------------------------------------------------- signal
local Signal = {}
Signal.__index = Signal
function Signal.new() return setmetatable({l = {}}, Signal) end
function Signal:add(fn) local h = {fn = fn}; table.insert(self.l, h); h.remove = function() h.dead = true end; return h end
function Signal:addOnce(fn) local h; h = self:add(function(...) h.dead = true; fn(...) end); return h end
function Signal:dispatch(...) for _, h in ipairs(self.l) do if not h.dead then h.fn(...) end end end
package.preload["yoka.event.PrioritySignal"] = function() return Signal end

-- ---------------------------------------------------------------- BaseData stub (asli butuh ffi/LuaJIT)
package.preload["app.data.BaseData"] = function()
    local BaseData = class("BaseData")
    local function uc(s) return s:sub(1, 1):upper() .. s:sub(2) end
    function BaseData:ctor(props)
        local cls = self.class
        for k, def in pairs(self.schema or {}) do
            local key = k .. "_"
            local v = props and props[k]
            if v == nil then v = def[2] end
            self[key] = v
            local U = uc(k)
            if not cls["get" .. U] then cls["get" .. U] = function(o) return o[key] end end
            if not cls["set" .. U] then cls["set" .. U] = function(o, val) o[key] = val end end
            if not cls["is" .. U] then cls["is" .. U] = function(o) return o[key] end end
        end
    end
    return BaseData
end
package.preload["app.utils.data.AvatarDataHelper"] = function()
    return {isAwakenAvatar = function() return false end, getAvatarBaseId = function(id) return id end}
end
package.preload["app.data.ServerGroupData"] = function() return class("ServerGroupData") end
package.preload["app.utils.LangUtils"] = function()
    return {isChinese = function() return false end, isEastAsian = function() return false end,
            isInternational = function() return true end, isVietnam = function() return false end}
end

-- ---------------------------------------------------------------- global game stubs
OFFLINE_MODE = true   -- di game di-set oleh config.lua
Lang ={lang = "ids", get = function(k) return "<" .. k .. ">" end}
timer = {gets = function() return os.time() end}
MessageIDConst = require("app.const.MessageIDConst")
MessageErrorConst = require("app.const.MessageErrorConst")
SignalConst = setmetatable({}, {__index = function(_, k) return k end})
G_SignalManager = {dispatch = function() end}
G_ServerTime = {setTimeWithRoleList = function() end, getTime = function() return os.time() end,
    getDateObject = function(_, t) return os.date("*t", tonumber(t)) end}
-- PLAN FIX 20: getDesignSize() di game asli mengembalikan array {w, h} (BUKAN cc.size),
-- sedangkan getDesignCCSize() mengembalikan cc.size(w, h) -> cegah regresi Bug 3B di test harness!
G_ResolutionManager = {
    getDesignSize = function() return {1136, 640} end,
    getDesignCCSize = function() return cc.size(1136, 640) end,
    getDesignWidth = function() return 1136 end,
    getDesignHeight = function() return 640 end,
}
G_GameAgent = {getTopUserId = function() return "offline_player" end}

-- nama pesan dari id: 30008 -> "S2C_GetUser"
ID_NAME = {}
for name, id in pairs(MessageIDConst) do ID_NAME[id] = name:gsub("^ID_", "") end
MessageConst = setmetatable({}, {__index = function(_, k)
    local id = tonumber(k:match("^cs(%d+)$"))
    return id and ID_NAME[id] and ("cs." .. ID_NAME[id]) or nil
end})
-- pbc.encode -> "" agar router memakai jalur tabel (receiveOfflineTable) yang bisa kita tangkap
pbc = {encode = function() return "" end}
