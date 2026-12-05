local BaseData = require("app.data.BaseData")
local HandBookHeroData = class("HandBookHeroData", BaseData)
local TypeConvertHelper = require("app.utils.TypeConvertHelper")
local HeroConfigs = require("app.config.hero")
local HeroResConfigs = require("app.config.hero_res")
local HandBookConst = require("app.const.HandBookConst")
local HandBookHeroConst = require("app.const.HandBookHeroConst")
local HeroConst = require("app.const.HeroConst")
local HeroDataHelper = require("app.utils.data.HeroDataHelper")
local HeroUpGold = require("app.config.hero_up_gold")

function HandBookHeroData:ctor()
    self:_initListener()
    self:_initData()

end

function HandBookHeroData:_initListener()
    G_NetworkManager:beginCache(self.__cname)
        G_NetworkManager:add(MessageIDConst.ID_S2C_GetResPhoto, handler(self, self._s2cGetResPhoto))
        G_NetworkManager:add(MessageIDConst.ID_S2C_GetActiveHeroPhoto, handler(self, self._s2cGetActiveHeroPhoto))
        G_NetworkManager:add(MessageIDConst.ID_S2C_ActiveHeroPhoto, handler(self, self._s2cActiveHeroPhoto))
		G_NetworkManager:add(MessageIDConst.ID_S2C_HeroSkillAct, handler(self, self._s2cHeroSkillAct))
    G_NetworkManager:endCache()
end

function HandBookHeroData:clear()
    G_NetworkManager:removeCache(self.__cname)
    G_SignalManager:removeCache(self.__cname)
    self._heroDatas = nil
    self._isRecveNetInfo = false
    self._attrDataMap = {}
	self._attrDataJinMap = {}
	self._heroUpGolds = {}
end

function HandBookHeroData:_initData()

    self._attrDataMap = {}
	self._attrDataJinMap = {}
    self._heroDatas = {}
	self._heroUpGolds = {}
    self._recvNum = 0
    local len = HeroConfigs.length()
    for i = 1, len do
		local herodata
        local cfg = HeroConfigs.indexOf(i)
        if cfg.is_show ~= 0 then
			herodata = self:_createHeroData(cfg)
		elseif cfg.country == HeroConst.COUNTRY_5 and cfg.type == 2 then
			herodata = self:_createHeroData(cfg)
        end
		if herodata then
			table.insert(self._heroDatas, herodata)
		end
    end
	
	for i = 1, HeroUpGold.length() do
		local cfg = HeroUpGold.indexOf(i)
		self._heroUpGolds[cfg.id] = cfg
	end

end
	
function HandBookHeroData:_createHeroData(cfg)
	local data = {}
	data.id = cfg.id
	data.cfg = cfg
	data.attrType = cfg.attr_type
	data.attrValue = cfg.attr_value
	data.attrType2 = cfg.attr_type2
	data.attrValue2 = cfg.attr_value2
	data.color = cfg.color
	data.open = false
	data.canOpen = false
	data.name = cfg.name
	data.camp = cfg.country
	local resInfo = HeroResConfigs.get(cfg.res_id)
	data.resId = resInfo.story_res
	data.icon = resInfo.card_icon
	data.bgName = resInfo.team_map
	data.resMoving = resInfo.team_map_moving			
	return data
end

--英雄是否激活
function HandBookHeroData:isHeroOpenById(id)
	for k,v in ipairs(self._heroDatas) do
		if id == v.id then
			if v.open then
				return true
			else
				return false
			end
		end
	end
	return false
end

--是否拥有英雄
function HandBookHeroData:isHaveHeroById(id)
	for k,v in ipairs(self._heroDatas) do
		if id == v.id then
			if v.open or v.canOpen then
				return true
			else
				return false
			end
		end
	end
	return false
end

--[[
    网络相关
]]
--可激活的信息
function HandBookHeroData:_s2cGetResPhoto(id, message)
    if message.ret ~= 1 then
        return
    end
	
    local datas = message.res_photo
    local tempEquip = {}
	local tempRune = {}
	local tempPetEquip = {}
	local tempWizardEquip = {}
	local tempMountAlchemy = {}
    for i, data in ipairs(datas) do
        if data.res_type == HandBookConst.TYPES.HERO then
			
            local id = data.res_id
            local localData = self:getHeroDataById(id)
            if localData and not localData.open then
                localData.canOpen = true
            end
        elseif data.res_type == HandBookConst.TYPES.EQUIP then
            local id = data.res_id
            tempEquip[id] = data
		elseif data.res_type == HandBookConst.TYPES.RUNE then
			local id = data.res_id
			tempRune[id] = data
		elseif data.res_type == HandBookConst.TYPES.PET_EQUIP then
			local id = data.res_id
			tempPetEquip[id] = data
		elseif data.res_type == HandBookConst.TYPES.WIZARD_EQUIPMENT then
			local id = data.res_id
			tempWizardEquip[id] = data
		elseif data.res_type == HandBookConst.TYPES.MOUNT_ALCHEMY then
			local id = data.res_id
			tempMountAlchemy[id] = data
		end
    end
    if next(tempEquip) then
		self._equipData = tempEquip
    else
        if self._equipData and not next(self._equipData) then
            self._equipData = {}
        end
    end
	
	if next(tempRune) then
		self._runeData = tempRune
	else
		if self._runeData and not next(self._runeData) then
			self._runeData = {}
		end
	end
	
	if next(tempPetEquip) then
		self._petEquipData = tempPetEquip
	else
		if self._petEquipData and not next(self._petEquipData) then
			self._petEquipData = {}
		end
	end

	if next(tempWizardEquip) then
		self._wizardEquipData = tempWizardEquip
	else
		if self._wizardEquipData and not next(self._wizardEquipData) then
			self._wizardEquipData = {}
		end
	end

	if next(tempMountAlchemy) then
		self._mountAlchemyData = tempMountAlchemy
	else
		if self._mountAlchemyData and not next(self._mountAlchemyData) then
			self._mountAlchemyData = {}
		end
	end
end

-- function HandBookHeroData:c2sGetActiveHeroPhoto()
--     self._isRecveNetInfo = false
--     G_UserData:getAttr():recordPower()c2sActiveAvatarPhoto
--     G_NetworkManager:send(MessageIDConst.ID_C2S_GetActiveHeroPhoto, {})
-- end

function HandBookHeroData:_s2cGetActiveHeroPhoto(id, message)
    self:_updateHeroDatas(message.hero_photo or {})
    -- local datas = self:getHeroInfoArr()
    -- G_SignalManager:dispatch(SignalConst.EVENT_HANDBOOK_HERO_VIEW_UPDATE,datas)
end

--神将技能演示
function HandBookHeroData:_s2cHeroSkillAct(id,message)
	if message.ret ~= 1 then
		return
	end
	--local her_act_id = message.her_act_id
	--local is_win = message.is_win
	local battle_report_id = message.battle_report_id
	if not battle_report_id then
		return
	end
	G_SignalManager:dispatch(SignalConst.EVENT_HERO_SKILL_ACT,message)
end

function HandBookHeroData:c2sHeroSkillAct(heroActId)
	G_NetworkManager:send(MessageIDConst.ID_C2S_HeroSkillAct, {hero_act_id = heroActId})
end

function HandBookHeroData:_updateHeroDatas( netInfos )
    for i, id in ipairs(netInfos) do
        local localData = self:getHeroDataById(id)
        if localData and not localData.open then
            localData.canOpen = false
            localData.open = true
			
			local isHeroJin = HeroDataHelper.isHeroJin(id)
			if isHeroJin then
				self:_addNewAttrJin(localData)
			else
				self._recvNum = self._recvNum + 1
				self:_addNewAttr(localData)
			end

        end
    end
end

function HandBookHeroData:_sortHeroDatas(datas)
    --[[
        可激活--->已激活-->高品质-->id大小么？
    ]]
    table.sort(datas,function (a,b)
        -- if a.canOpen and not b.canOpen then
        --     return true
        -- elseif b.canOpen and not a.canOpen then
        --     return false
        -- end

        --通用判断
        if a.color ~= b.color then
            return a.color > b.color
        end

        --id 比较
        return a.id > b.id
    end)
end

--图鉴养成总属性变化
function HandBookHeroData:_addNewAttr( attrMap,attrDataMap )
    attrDataMap = attrDataMap or self._attrDataMap
    local type = attrMap.attrType
    local value = attrMap.attrValue
    local mapItem = attrDataMap[type] or 0
    mapItem = mapItem + value
    attrDataMap[type] = mapItem
end

function HandBookHeroData:getTotalAttrs()
    return self._attrDataMap
end

function HandBookHeroData:_addNewAttrJin( attrMap,attrDataMap )
	attrDataMap = attrDataMap or self._attrDataJinMap
	
	local type = attrMap.attrType
	local value = attrMap.attrValue
	local mapItem = attrDataMap[type] or 0
	mapItem = mapItem + value
	attrDataMap[type] = mapItem
	
	local type2 = attrMap.attrType2
	local value2 = attrMap.attrValue2
	local mapItem2 = attrDataMap[type2] or 0
	mapItem2 = mapItem2 + value2
	attrDataMap[type2] = mapItem2
end

function HandBookHeroData:getTotalJinAttrs()
	return self._attrDataJinMap
end

function HandBookHeroData:getTotalAttrsByServerList(list)
    local attrMap = {}
    for i, info in ipairs(list) do
        local data = self:getHeroDataById(info.active_id)
        if data then
            self:_addNewAttr(data,attrMap)
        end
    end
    return attrMap
end

--激活
function HandBookHeroData:c2sActiveHeroPhoto( id )
    print("c2sActiveHeroPhoto")
    G_NetworkManager:send(MessageIDConst.ID_C2S_ActiveHeroPhoto, {["id"] = id})
end

function HandBookHeroData:_s2cActiveHeroPhoto( id, message)
    -- PLAN FIX 11: Guard ret/data & cegah double-count _recvNum saat S2C_GetActiveHeroPhoto di-push sebelum reply
    if message.ret ~= nil and message.ret ~= 1 then
        return
    end
    local hid = message.id
    local data = self:getHeroDataById(hid)
    if not data then
        return
    end
    if not data.open then
        data.canOpen = false
        data.open = true
        local isHeroJin = HeroDataHelper.isHeroJin(hid)
        if isHeroJin then
            self:_addNewAttrJin(data)
        else
            self._recvNum = self._recvNum + 1
            self:_addNewAttr(data)
        end
    else
        data.canOpen = false
    end
    G_SignalManager:dispatch(SignalConst.EVENT_HANDBOOK_HERO_ACTIVE,hid)
    -- PLAN FIX 24: Segera padamkan red dot Item Log di Kota Utama, faksi, & layar Rekrut (DrawCardView) secara real-time
    if FunctionConst and FunctionConst.FUNC_HAND_BOOK and SignalConst and SignalConst.EVENT_RED_POINT_UPDATE then
        G_SignalManager:dispatch(SignalConst.EVENT_RED_POINT_UPDATE, FunctionConst.FUNC_HAND_BOOK)
    end
end

function HandBookHeroData:updateData( datas )
    local isChange = false
    local isUpdateUI = true
    for i, data in ipairs(datas) do
        local id = self:_getOptionalValue(data,"id") or self._trainId
        local info = self:getArtifactSoulInfo(id)
        local isMax = info.attr.isMax
        local star = self:_getOptionalValue(data,"star")
        if star then
            self:_updateStar(info,star)
        end
        local cul_val = self:_getOptionalValue(data,"cul_val")
        if info.net and info.net.cul_val ~= cul_val then--说明是培养属性变化
            local cul_vals = data.cul_vals
            self:_updateTrainInfo(info,cul_vals)
            isUpdateUI = false
            info.net.cul_val = cul_val
            info.net.cul_vals = cul_vals
        end
        local attrs = data.attrs
        local base_attrs = data.base_attrs
        if info.attr.isMax ~= isMax then --达到顶级
            isChange = true
        end
        self:_changeOneAttr(info)
    end
    if isChange then
        self:sortArtifactSoulInfo()
    end
    if isUpdateUI then
        G_SignalManager:dispatch(SignalConst.EVENT_ARTIFACT_SOUL_INFO_CHANGE_NTF,self._artifactSoulInfo,isChange)
    end
end

--[[
    数据get方法
]]
function HandBookHeroData:getHeroDataById(id)
    if not id then
        return self._heroDatas
    end
    for i, data in ipairs(self._heroDatas) do
        if id == data.id then
            return data
        end
    end
end

function HandBookHeroData:isHeroJinCanOpen(country)

	for i, info in ipairs(self._heroDatas) do

		if country then
			if info.camp == country and info.canOpen then
				return true
			end
		else

			if ( info.camp == HeroConst.COUNTRY_6 or info.camp == HeroConst.COUNTRY_5 ) and info.canOpen then
				return true
			end
		end

	end

	return false

end

function HandBookHeroData:isSubstituteCanOpen()
	for i, info in ipairs(self._heroDatas) do
		if info.camp == HeroConst.COUNTRY_5 and info.cfg.hero_type == 1 and info.canOpen then
			return true
		end
	end
	return false
end

function HandBookHeroData:getHeroInfoArr()
    local datas = {}
	local actHeroIds = G_UserData:getSpells():getActHeros()
    --阵营区分
	local HandBookHeroConst = require("app.const.HandBookHeroConst")

	local function pushData(data)
		local camp = data.camp
		if camp == HeroConst.COUNTRY_5 and data.cfg.hero_type == 1 then
			camp = HandBookHeroConst.SUBSTITUTE_CAMP
		end
		datas[camp] = datas[camp] or {}
		data.select = false
		table.insert(datas[camp], data)
	end
	
    for i, data in ipairs(self._heroDatas) do
		
		if self._heroUpGolds[data.id] then
			
			local newData = clone(data)
			newData.resId = self._heroUpGolds[data.id].hero_skin_id
			newData.camp = HeroConst.RED_UP_GOLD
			newData.isRedUpGold = true
			newData.open = true
			newData.sort = self._heroUpGolds[data.id].sort
			pushData(newData)
		end

		--活动武将是否显示
		if data.cfg.is_show == HandBookHeroConst.SHOW_TYPE_ACT then
			local valid = false
			for _,id in ipairs(actHeroIds) do
				if id == data.cfg.id then
					pushData(data)
					
					valid = true
					break
				end
			end
			
			if not valid then
				if G_UserData:getHero():getUnitDataWithBaseId(data.cfg.id) then
					pushData(data)
				else
					local fragNum = G_UserData:getFragments():getFragNumByID(data.cfg.fragment_id)
					if fragNum > 0 then
						pushData(data)
					end
				end
			end
		else
			pushData(data)
		end
    end
    --排序
    for k, arr in pairs(datas) do
        self:_sortHeroDatas(arr)
    end
    return datas
end

--觉醒神将图鉴列表
function HandBookHeroData:getAwakenHeroDataList()
	local datas = {}
	local actHeroIds = G_UserData:getSpells():getActHeros()
	--阵营区分
	for i, data in ipairs(self._heroDatas) do
		if data.cfg.awaken_open == 1 then
			--活动武将是否显示
			if data.cfg.is_show == HandBookHeroConst.SHOW_TYPE_ACT then
				for _,id in ipairs(actHeroIds) do
					if id == data.cfg.id then
						data.select = false
						table.insert(datas, data)
						break
					end
				end
			else
				data.select = false
				table.insert(datas, data)
			end
		end
	end
	
	table.sort(datas,function(a,b)
			--通用判断
			if a.color ~= b.color then
				return a.color > b.color
			end
			
			--阵营
			if a.camp ~= b.camp then
				return a.camp < b.camp
			end

			--id 比较
			return a.id > b.id
		end)
	return datas
end

function HandBookHeroData:getEquipmentData()
    return self._equipData or {}
end

function HandBookHeroData:getRuneData()
	return self._runeData or {}
end

function HandBookHeroData:getPetEquipData()
	return self._petEquipData or {}
end

function HandBookHeroData:getWizardEquipData()
	return self._wizardEquipData or {}
end

function HandBookHeroData:getMountAlchemyData()
	return self._mountAlchemyData or {}
end

function HandBookHeroData:isRecvNetInfo()
    return self._isRecveNetInfo
end


function HandBookHeroData:_getPassDay()
	local TimeConst = require("app.const.TimeConst")
    self._day =  G_UserData:getBase():getOpenServerDayNum()
end

function HandBookHeroData:getRecvAndMaxNum()
    return self._recvNum,#self._heroDatas
end

-- 获得神将图鉴（已激活和可激活的）、已激活的装备
function HandBookHeroData:getValidDatas()
    local heros     = {}
    local openNum   = 0
    local canOpenNum= 0
    local equipNum  = 0
    local temp      = {}
    for i, data in ipairs(self._heroDatas) do
        if data.open then
            heros[data.color]   = heros[data.color] or 0
            heros[data.color]   = heros[data.color] + 1
            openNum     = openNum + 1

            temp[#temp + 1]     = {attrId = data.attrType,attrValue = data.attrValue}
            temp[#temp + 1]     = {attrId = data.attrType2,attrValue = data.attrValue2}
        elseif data.canOpen then
            canOpenNum  = canOpenNum + 1
        end

    end

    print("[ ---------- 已激活神将个数 "..openNum..", canOpenNum "..canOpenNum..", total num "..#self._heroDatas.." ]")

    for key, value in pairs(self._equipData or {}) do
        equipNum        = equipNum + 1
    end

    print("[ --------- 已激活装备个数 "..equipNum.." ]")
    local info      = {}
    info.heros      = heros
    info.openNum    = openNum
    info.canOpenNum = canOpenNum
    info.totalNum   = #self._heroDatas
    info.equipNum   = equipNum
    info.info       = temp
    info.activeNum  = openNum
    return info
end

function HandBookHeroData:getMaxPhotoHeroNum()
    return #self._heroDatas
end

function HandBookHeroData:saveActHeros(baseId)
	
	local heros = G_StorageManager:loadUser("actHeroJin") or {}
	
	local has = false
	for k, v in pairs(heros) do
		if v == baseId then
			has = true
		end
	end
	
	if not has then
		table.insert(heros,baseId)
		if self._newHeroJins then
			self._newHeroJins[baseId] = nil
		end
		G_StorageManager:saveWithUser("actHeroJin",heros)
	end
	
end

function HandBookHeroData:_initNewActHeroJin()
	if self._newHeroJins then
		return
	end
	self._newHeroJins = {}
	-- PLAN FIX 24: Jangan tandai katalog default 14 Jenderal Emas (7102..7115) dari S2C_GetActHero sebagai red dot permanen;
	-- hanya tandai jika pemain benar-benar memiliki hero emas yang bisa diaktivasi (canOpen) dan belum dilihat.
	local heros = G_StorageManager:loadUser("actHeroJin") or {}
	local seen = {}
	for _, v1 in pairs(heros) do
		seen[v1] = true
	end
	for _, info in ipairs(self._heroDatas or {}) do
		if info.color == 7 and info.canOpen and not info.open and not seen[info.id] then
			self._newHeroJins[info.id] = info.id
		end
	end
end

function HandBookHeroData:hasNewActJinHero()
	-- PLAN FIX 24: Jika fitur Jenderal Emas belum terbuka untuk level/hari server pemain, jangan nyalakan red dot
	local okFC, FunctionCheck = pcall(require, "app.utils.logic.FunctionCheck")
	if okFC and FunctionCheck and FunctionConst and FunctionConst.FUNC_GOLDEN_HERO_GOLDEN then
		if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_GOLDEN_HERO_GOLDEN) then
			return nil, false
		end
	end
	if not self:isHeroJinCanOpen() then
		return nil, false
	end
	self._newHeroJins = nil
	self:_initNewActHeroJin()
	local hasNew = false
	if self._newHeroJins then
		for _ in pairs(self._newHeroJins) do
			hasNew = true
			break
		end
	end
	return self._newHeroJins, hasNew
end



--redjin

function HandBookHeroData:saveRedJinHeros(baseId)

	local heros = G_StorageManager:loadUser("redUpHeroJin") or {}
	local has = false
	for k, v in pairs(heros) do
		if v == baseId then
			has = true
		end
	end
	if not has then
		table.insert(heros,baseId)
		if self._newRedHeroJins then
			self._newRedHeroJins[baseId] = nil
		end
		G_StorageManager:saveWithUser("redUpHeroJin",heros)
	end

end

function HandBookHeroData:_initNewRedHeroJin()

	if self._newRedHeroJins then
		return
	end
	local heros = G_StorageManager:loadUser("redUpHeroJin") or {}
	for k, v in pairs(self._heroUpGolds) do
		local has = false
		for k1, v1 in pairs(heros) do
			if v1 == v.id then
				has = true
			end
		end
		if not has then
			if not self._newRedHeroJins then
				self._newRedHeroJins = {}
			end
			self._newRedHeroJins[v.id] = v.id
		end
	end

end

function HandBookHeroData:hasNewRedJinHero()
	local okFC, FunctionCheck = pcall(require, "app.utils.logic.FunctionCheck")
	if okFC and FunctionCheck and FunctionConst and FunctionConst.FUNC_HERO_RED_TO_GOLD then
		if not FunctionCheck.funcIsOpenedNoCommit(FunctionConst.FUNC_HERO_RED_TO_GOLD) then
			return nil, false
		end
	end
	-- PLAN FIX 24: Hanya tampilkan tanda baru jika pemain memiliki hero terkait yang belum diaktifkan
	self:_initNewRedHeroJin()
	local hasNew = false
	if self._newRedHeroJins then
		for hid in pairs(self._newRedHeroJins) do
			local d = self:getHeroDataById(hid)
			if d and d.canOpen and not d.open then
				hasNew = true
				break
			end
		end
	end
	if not hasNew then
		return nil, false
	end
	return self._newRedHeroJins, hasNew
end



return HandBookHeroData
