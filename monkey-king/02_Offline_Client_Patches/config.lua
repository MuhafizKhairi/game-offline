
-- 0 - disable debug info, 1 - less debug info, 2 - verbose debug info
DEBUG = 2

-- use framework, will disable all deprecated API, false - use legacy API
CC_USE_FRAMEWORK = true

-- for module display
CC_DESIGN_RESOLUTION = {
    width = 1136,
    height = 640,
    autoscale = "FIXED_WIDTH", --"FIXED_HEIGHT",
    callback = function(framesize)
        local ratio = framesize.width / framesize.height

        print(framesize.width, framesize.height, ratio)
        -- if framesize.width == 1600 and framesize.height == 720 then
        --     return {width = 1400, height = 640, autoscale = "EXACT_FIT"}
        -- end

        if ratio > 1.8 then
            return {width = 1400, height = 640,autoscale = "FIXED_HEIGHT"}
        else
            return {width = 1136, height = 640,autoscale = "FIXED_WIDTH"}
        end
    end
}

-- [OFFLINE] Mode offline penuh: semua HTTP/socket dialihkan ke app/offline/*
OFFLINE_MODE = true

-- [OFFLINE] PLAN 1.1: Aktifkan New Guide 2.0 (Prolog Chapter 1 -> Pemilihan Faksi/Nama -> Tutorial & AimGuide).
if OFFLINE_MODE then
	CONFIG_TUTORIAL_ENABLE = true
end

-- [OFFLINE] Batas FPS. Nilai default 60; init.lua menimpa nilai ini dengan
-- pengaturan tersimpan di offline_global_meta.json (Gift Code FPS_60 / FPS_120).
OFFLINE_FPS_ALLOWED = {30, 60, 90, 120}
MAIN_FRAME_MAX = 60                     -- 高帧60帧1秒 (ROG Phone: bisa 120)
MAIN_LOW_POWER_FRAME_MAX = 30           -- 低帧45帧1秒

-- 语言版本 默认zh
CONFIG_LANG = "zh"

-- 资源版本号
-- [OFFLINE] BATCH_8: hotpatch base 3.5.70 dilipat ke base.assets (repack_modified_lua.ps1),
-- jadi versi sumber daya = 3.5.70 (nilai dari bit64/config.luac hotpatch resmi)
VERSION_RES = "3.5.70"
BUILD_NUM = "302161"

-- [OFFLINE] Semua URL diarahkan ke loopback agar request yang tersisa (jika ada)
-- langsung gagal (connection refused) tanpa menunggu DNS/timeout internet.
OFFLINE_LOOPBACK_URL = "http://127.0.0.1:1"

-- GM配置文件url
CONFIG_URL_TEMPLATE = "#domain#/api?service=cfg&cmd=get&o=#o#&g=#g#&v=#v#&r=#r#&d=#d#&p=#p#&t=#t#"
CONFIG_URL = OFFLINE_LOOPBACK_URL       -- asli: https://sea-opresty.monkeykingaoh.com

-- 服务器列表url
SERVERLIST_URL_TEMPLATE = "#domain#/scenes?userId=#userId#&gameId=#gameId#&gameOpId=#gameOpId#&opId=#opId#&time=#time#&columns=name%7Cfirst_opentime"
SERVERLIST_URL = OFFLINE_LOOPBACK_URL   -- asli: https://sea-eagle.monkeykingaoh.com

-- 网关列表url
GATEWAYLIST_URL_TEMPLATE = "#domain#/gates"
GATEWAYLIST_URL = OFFLINE_LOOPBACK_URL  -- asli: https://sea-eagle.monkeykingaoh.com

-- 角色列表url
ROLELIST_URL_TEMPLATE = "#domain#/getroleinfo?uuid=#uuid#&opid=#opId#&opgameid=#gameOpId#"
ROLELIST_URL = OFFLINE_LOOPBACK_URL     -- asli: https://sea-roleinfo.monkeykingaoh.com

--语音
VOICE_AGENT_APP_ID = "1400632608"
VOICE_AGENT_APP_KEY = "d6JGxNXQBmDRRPBh"

--实名认证
REALNAME_URL_TEMPLATE = "#domain#/yokaget?"
REALNAME_URL = OFFLINE_LOOPBACK_URL     -- asli: https://realnamezzxy.sanguosha.com
