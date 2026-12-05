-- JSON mini yang meniru perilaku cjson (cukup untuk uji OfflineDB):
--  * tabel dengan key 1..n berurutan -> array; tabel kosong -> {}
--  * key campuran / sparse -> ERROR (cjson: "excessively sparse array" / tipe key tidak valid)
local M = {}

local function isArray(t)
    local n, maxk, hasStr = 0, 0, false
    for k in pairs(t) do
        if type(k) == "number" and k >= 1 and math.floor(k) == k then
            n = n + 1
            if k > maxk then maxk = k end
        elseif type(k) == "string" then
            hasStr = true
        else
            error("minijson: key tipe " .. type(k) .. " tidak didukung cjson")
        end
    end
    if n == 0 then return false end
    if hasStr then error("minijson: tabel campuran key angka+string (cjson akan mengubah/menolak)") end
    if maxk > n * 2 and maxk > 10 then error("minijson: excessively sparse array") end
    if maxk ~= n then error("minijson: array berlubang (maxk=" .. maxk .. ", n=" .. n .. ")") end
    return true
end

local function esc(s)
    return '"' .. s:gsub('[%c"\\]', function(c)
        local map = {['"'] = '\\"', ['\\'] = '\\\\', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t'}
        return map[c] or string.format("\\u%04x", c:byte())
    end) .. '"'
end

local function enc(v, depth)
    depth = depth or 0
    if depth > 100 then error("minijson: terlalu dalam / siklik") end
    local t = type(v)
    if t == "nil" then return "null"
    elseif t == "boolean" then return tostring(v)
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then error("minijson: angka tidak valid") end
        if math.type and math.type(v) == "float" and v == math.floor(v) and math.abs(v) < 1e15 then
            return string.format("%d", v)
        end
        return string.format("%.14g", v)
    elseif t == "string" then return esc(v)
    elseif t == "table" then
        local parts = {}
        if isArray(v) then
            for i = 1, #v do parts[i] = enc(v[i], depth + 1) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys)
        for _, k in ipairs(keys) do parts[#parts + 1] = esc(k) .. ":" .. enc(v[k], depth + 1) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    error("minijson: tipe " .. t .. " tidak bisa di-encode")
end
M.encode = function(v) return enc(v) end

function M.decode(s)
    local pos = 1
    local function ws() pos = s:find("[^ \t\r\n]", pos) or #s + 1 end
    local val
    local function str()
        local out = {}
        pos = pos + 1
        while true do
            local c = s:sub(pos, pos)
            if c == '"' then pos = pos + 1; break end
            if c == "" then error("json: string tidak tertutup") end
            if c == "\\" then
                local n = s:sub(pos + 1, pos + 1)
                local map = {n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/"}
                if n == "u" then
                    out[#out + 1] = utf8.char(tonumber(s:sub(pos + 2, pos + 5), 16)); pos = pos + 6
                else
                    out[#out + 1] = map[n]; pos = pos + 2
                end
            else
                out[#out + 1] = c; pos = pos + 1
            end
        end
        return table.concat(out)
    end
    val = function()
        ws()
        local c = s:sub(pos, pos)
        if c == "{" then
            local t = {}; pos = pos + 1; ws()
            if s:sub(pos, pos) == "}" then pos = pos + 1; return t end
            while true do
                ws()
                if s:sub(pos, pos) ~= '"' then error("json: kunci objek tidak valid di posisi " .. pos) end
                local k = str(); ws(); pos = pos + 1
                t[k] = val(); ws()
                local d = s:sub(pos, pos); pos = pos + 1
                if d == "}" then return t end
                if d ~= "," then error("json: objek tidak tertutup") end
            end
        elseif c == "[" then
            local t = {}; pos = pos + 1; ws()
            if s:sub(pos, pos) == "]" then pos = pos + 1; return t end
            while true do
                t[#t + 1] = val(); ws()
                local d = s:sub(pos, pos); pos = pos + 1
                if d == "]" then return t end
                if d ~= "," then error("json: array tidak tertutup") end
            end
        elseif c == '"' then return str()
        elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
        elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
        elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
        else
            local num = s:match("^-?[%d%.eE+-]+", pos)
            if not num then error("json: nilai tidak valid di posisi " .. pos) end
            pos = pos + #num
            -- cjson (Lua 5.1) mengembalikan double; untuk harness pakai integer bila bulat
            local n = tonumber(num)
            if math.tointeger and math.tointeger(n) then n = math.tointeger(n) end
            return n
        end
    end
    return val()
end

return M
