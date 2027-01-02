local RAW_HOST = "https://raw." .. "githubusercontent" .. ".com/"
local DB_BASE = RAW_HOST .. "sodjrhjso3938/auto-trade-mm2/main/"
local JSON_URL = DB_BASE .. "database/data.json"

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
local parentGui = pcall(function() return CoreGui.Name end) and CoreGui or player:WaitForChild("PlayerGui")

if parentGui:FindFirstChild("MM2ValuesDualGUI") then
    parentGui.MM2ValuesDualGUI:Destroy()
end

local function logStep(msg)
    print("[MM2-Menu] " .. tostring(msg))
end

local renderToken = 0
local lazyCards = {}
local activeSlots = {}
local MAX_CONCURRENT_DOWNLOADS = 10
local LOAD_MODE = "auto" -- "auto" | "orig"

-- =========================================================================
-- LINORIA PALETTE (дизайн скрипта 2)
-- =========================================================================
local LINORIA = {
    Font = Enum.Font.Code,
    MainColor = Color3.fromRGB(28, 28, 28),
    BackgroundColor = Color3.fromRGB(20, 20, 20),
    SectionColor = Color3.fromRGB(24, 24, 24),
    AccentColor = Color3.fromRGB(115, 70, 225),
    AccentDark = Color3.fromRGB(78, 46, 155),
    OutlineColor = Color3.fromRGB(50, 50, 50),
    Black = Color3.fromRGB(0, 0, 0),
    FontColor = Color3.fromRGB(255, 255, 255),
    DimFontColor = Color3.fromRGB(175, 175, 175),
}
local COL_SUBBORDER = LINORIA.OutlineColor
local COL_DIM = LINORIA.DimFontColor
local COL_VAL = Color3.fromRGB(120, 245, 155)
local COL_WARN = Color3.fromRGB(240, 185, 130)
local COL_ERR = Color3.fromRGB(245, 130, 130)
local COL_LINK = Color3.fromRGB(165, 145, 255)
local BACKSLASH_CHAR = string.char(92)

local canUseAssets = (type(writefile) == "function" and type(getcustomasset) == "function" and type(isfile) == "function")
if canUseAssets and type(makefolder) == "function" and type(isfolder) == "function" then
    if not isfolder("MM2Cache") then pcall(makefolder, "MM2Cache") end
end

local function getOriginalLink(entry)
    if not entry then return "" end
    local orig = tostring(entry.OrigUrl or "")
    if orig ~= "" then return orig end
    local rid = tostring(entry.RawId or "")
    if rid ~= "" and rid ~= "0" then return "rbxassetid://" .. rid end
    return ""
end

local resolvedAssetCache = {}
local pngAssetCache = {}
local pngBytesCache = {}

local envTable = (type(getgenv) == "function" and getgenv()) or _G
local synObj = envTable and rawget(envTable, "syn")
local httpReq = (type(request) == "function" and request)
    or (type(http_request) == "function" and http_request)
    or (type(synObj) == "table" and type(rawget(synObj, "request")) == "function" and rawget(synObj, "request"))

local function safeHttpGet(url)
    if httpReq then
        local ok, resp = pcall(httpReq, { Url = url, Method = "GET" })
        if ok and type(resp) == "table" and resp.StatusCode == 200 and type(resp.Body) == "string" and #resp.Body > 0 then
            return true, resp.Body
        end
    end
    local ok2, body = pcall(function() return game:HttpGet(url) end)
    if ok2 and type(body) == "string" and #body > 0 then return true, body end
    return false, ""
end

local function isEntryChroma(entry)
    if not entry then return false end
    if entry.IsChroma == true then return true end
    local lowKey = string.lower(tostring(entry.Key or ""))
    local lowName = string.lower(tostring(entry.Name or ""))
    local lowMeta = string.lower(tostring(entry.Meta or ""))
    local lowRar = string.lower(tostring(entry.Rarity or ""))
    if string.find(lowKey, "chroma", 1, true) then return true end
    if string.find(lowName, "chroma", 1, true) then return true end
    if string.find(lowMeta, "chroma", 1, true) then return true end
    if lowRar == "chroma" then return true end
    return false
end

local function entryLooksLikeGun(entry)
    local lowKey = string.lower(tostring(entry.Key or ""))
    local lowType = string.lower(tostring(entry.Type or ""))
    if lowType == "gun" or lowType == "weapon" then return true end
    if string.match(lowKey, "gun$") then return true end
    if string.match(lowKey, "_g$") then return true end
    if string.find(lowKey, "_gun_", 1, true) then return true end
    if string.find(lowKey, "_g_", 1, true) then return true end
    return false
end

local function entryLooksLikeKnife(entry)
    local lowKey = string.lower(tostring(entry.Key or ""))
    local lowType = string.lower(tostring(entry.Type or ""))
    if lowType == "knife" then return true end
    if string.match(lowKey, "knife$") then return true end
    if string.match(lowKey, "_k$") then return true end
    if string.find(lowKey, "_knife_", 1, true) then return true end
    if string.find(lowKey, "_k_", 1, true) then return true end
    return false
end

local AssetsDB = { ByKey = {}, ByNormKey = {}, ByName = {}, ByNorm = {}, All = {} }

local function stripItemPrefixes(s)
    local str = string.lower(tostring(s or ""))
    str = str:gsub("^award%s*:%s*", "")
    str = str:gsub("^trophy%s*:%s*", "")
    str = str:gsub("^pet%s*:%s*", "")
    str = str:gsub("^effect%s*:%s*", "")
    str = str:gsub("^radio%s*:%s*", "")
    return str
end

local function normalizeStrictName(s)
    local clean = stripItemPrefixes(s)
    clean = clean:gsub("%b()", " ")
    clean = clean:gsub("%b[]", " ")
    clean = clean:gsub("['’`]", "")
    clean = clean:gsub("[^a-z0-9]", "")
    return clean
end

local function normalizeNoChromaNoYear(s)
    local clean = stripItemPrefixes(s)
    clean = clean:gsub("%b()", " ")
    clean = clean:gsub("%b[]", " ")
    clean = clean:gsub("['’`]", "")
    clean = clean:gsub("chroma", " ")
    clean = clean:gsub("20%d%d", " ")
    clean = clean:gsub("[^a-z0-9]", "")
    return clean
end

local function extractSignificantWords(s)
    local clean = stripItemPrefixes(s)
    clean = clean:gsub("%b()", " ")
    clean = clean:gsub("%b[]", " ")
    clean = clean:gsub("['’`]", "")
    clean = clean:gsub("[^a-z0-9]", " ")
    local words = {}
    local skip = { ["the"]=true, ["of"]=true, ["and"]=true, ["knife"]=true, ["gun"]=true, ["pet"]=true, ["chroma"]=true, ["award"]=true, ["set"]=true }
    for w in string.gmatch(clean, "%S+") do
        if #w >= 3 and not skip[w] and not string.match(w, "^20%d%d$") then table.insert(words, w) end
    end
    return words
end
local function getBaseItemName(s) return normalizeNoChromaNoYear(s) end

local function classifyGameAsset(itemType, key, name)
    local t = string.lower(tostring(itemType or ""))
    local kn = string.lower(tostring(key or "") .. " " .. tostring(name or ""))
    if t == "knife" or t == "gun" or t == "weapon" or string.find(t, "knife", 1, true) or string.find(t, "gun", 1, true) then return "weapons" end
    if t == "pet" or t == "floating" or t == "walking" or string.find(t, "pet", 1, true) or string.find(kn, "pet", 1, true) then return "pets" end
    return "other"
end

local function parseRawAssetField(val)
    if type(val) == "number" and val > 10000 then
        local id = tostring(math.floor(val)); return "rbxassetid://" .. id, id, "2D"
    elseif type(val) == "string" and val ~= "" then
        local trimmed = val:match("^%s*(.-)%s*$")
        local idOnly = string.match(trimmed, "^(%d+)$")
        if idOnly and tonumber(idOnly) and tonumber(idOnly) > 10000 then return "rbxassetid://" .. idOnly, idOnly, "2D" end
        local idFromRbx = string.match(trimmed, "rbxassetid://(%d+)"); if idFromRbx then return trimmed, idFromRbx, "2D" end
        local idFromThumb = string.match(trimmed, "rbxthumb://.-id=(%d+)"); if idFromThumb then return trimmed, idFromThumb, "THUMB" end
        local idFromUrl = string.match(trimmed, "assetId=(%d+)") or string.match(trimmed, "id=(%d+)"); if idFromUrl then return trimmed, idFromUrl, "ORIG" end
    end
    return "", "", "NONE"
end

local function resolveStrictImage(data)
    if type(data) ~= "table" then return "", "", "NONE" end
    local strictFields = { "Image","Icon","Thumbnail","Texture","AssetID","AssetId","ImageId","Preview" }
    for _, fname in ipairs(strictFields) do
        local rawVal = rawget(data, fname)
        if rawVal ~= nil then
            local u, rawId, k = parseRawAssetField(rawVal)
            if u ~= "" then return u, rawId, k end
        end
    end
    return "", "", "NONE"
end

local function registerAssetItem(key, name, itemType, rarity, year, extraMeta, origUrl, rawId, kind, hasExplicitName, isFromMainDb)
    if tostring(rawId) == "" or tostring(rawId) == "0" then return end
    local group = classifyGameAsset(itemType, key, name)
    local lowKey = string.lower(key)
    local normKey = normalizeStrictName(key)
    local isChroma = (string.find(lowKey, "chroma", 1, true) ~= nil)
        or (string.find(string.lower(tostring(name)), "chroma", 1, true) ~= nil)
        or (string.find(string.lower(tostring(extraMeta)), "chroma", 1, true) ~= nil)
        or (string.lower(tostring(rarity)) == "chroma")

    local compositeId = lowKey .. "|" .. tostring(rawId)
    local existing = AssetsDB.ByKey[compositeId]
    if existing then
        if existing.Meta == "" and extraMeta ~= "" then existing.Meta = extraMeta end
        if existing.Type == "-" and itemType ~= "-" then existing.Type = itemType end
        if existing.Rarity == "-" and rarity ~= "-" then existing.Rarity = rarity end
        existing.IsChroma = existing.IsChroma or isChroma
        return
    end

    local entry = {
        Key = key, Name = name, Type = itemType, Group = group, Rarity = rarity, Year = year,
        Meta = extraMeta, OrigUrl = origUrl, RawId = rawId, Kind = kind,
        HasExplicitName = hasExplicitName, IsMainDb = isFromMainDb, IsChroma = isChroma,
        ResolvedUrl = nil, ResolvedTag = nil
    }
    AssetsDB.ByKey[compositeId] = entry
    if not AssetsDB.ByKey[lowKey] then
        AssetsDB.ByKey[lowKey] = entry
    else
        if type(AssetsDB.ByKey[lowKey]) == "table" and AssetsDB.ByKey[lowKey].RawId ~= nil then
            AssetsDB.ByKey[lowKey] = { AssetsDB.ByKey[lowKey], entry }
        elseif type(AssetsDB.ByKey[lowKey]) == "table" then
            table.insert(AssetsDB.ByKey[lowKey], entry)
        end
    end

    if normKey ~= "" then
        AssetsDB.ByNormKey[normKey] = AssetsDB.ByNormKey[normKey] or {}
        table.insert(AssetsDB.ByNormKey[normKey], entry)
    end
    local lowName = stripItemPrefixes(name):match("^%s*(.-)%s*$")
    if lowName ~= "" then
        AssetsDB.ByName[lowName] = AssetsDB.ByName[lowName] or {}
        table.insert(AssetsDB.ByName[lowName], entry)
    end
    local norm = normalizeStrictName(name)
    if norm ~= "" then
        AssetsDB.ByNorm[norm] = AssetsDB.ByNorm[norm] or {}
        table.insert(AssetsDB.ByNorm[norm], entry)
    end
    local normBase = normalizeNoChromaNoYear(name)
    if normBase ~= "" and normBase ~= norm then
        AssetsDB.ByNorm[normBase] = AssetsDB.ByNorm[normBase] or {}
        table.insert(AssetsDB.ByNorm[normBase], entry)
    end
    table.insert(AssetsDB.All, entry)
end

local function scanAnyDictionary(tbl, visited, depth, isFromMainDb)
    if type(tbl) ~= "table" or visited[tbl] or (depth or 0) > 5 then return end
    visited[tbl] = true
    for k, v in pairs(tbl) do
        if type(k) == "string" and type(v) == "table" then
            local imgUrl, rawId, kind = resolveStrictImage(v)
            local rawItemName = rawget(v, "ItemName") or rawget(v, "Name")
            local itemType = rawget(v, "ItemType") or rawget(v, "Type")
            local rarity = rawget(v, "Rarity")
            if imgUrl ~= "" and (rawItemName or itemType or rarity or isFromMainDb) then
                local yr = tostring(rawget(v, "Year") or "")
                local ev = tostring(rawget(v, "Event") or "")
                local box = tostring(rawget(v, "Box") or rawget(v, "Crate") or rawget(v, "Pack") or rawget(v, "Origin") or "")
                local extraMeta = string.lower(yr .. " " .. ev .. " " .. box)
                registerAssetItem(k, tostring(rawItemName or k), tostring(itemType or "-"), tostring(rarity or "-"), yr ~= "" and yr or ev, extraMeta, imgUrl, rawId, kind, rawItemName ~= nil, isFromMainDb == true)
            else
                local lowK = string.lower(k)
                local childIsDb = isFromMainDb or (lowK == "weapons" or lowK == "pets" or lowK == "items" or lowK == "database" or lowK == "effects" or lowK == "radios")
                scanAnyDictionary(v, visited, (depth or 0) + 1, childIsDb)
            end
        end
    end
end

local function collectAllGameAssets(forceReset)
    if forceReset then
        AssetsDB.ByKey = {}; AssetsDB.ByNormKey = {}; AssetsDB.ByName = {}; AssetsDB.ByNorm = {}; AssetsDB.All = {}
        resolvedAssetCache = {}
    end
    if #AssetsDB.All > 0 then return end
    logStep("Сканирование Database и памяти игры...")
    local visited = {}
    local repStorage = game:FindService("ReplicatedStorage")
    if repStorage and type(require) == "function" then
        for _, desc in ipairs(repStorage:GetDescendants()) do
            if desc:IsA("ModuleScript") then
                local mName = string.lower(desc.Name)
                if string.find(mName, "database", 1, true) or string.find(mName, "item", 1, true) or string.find(mName, "pet", 1, true) or string.find(mName, "sync", 1, true) then
                    local okReq, modData = pcall(require, desc)
                    if okReq and type(modData) == "table" then pcall(scanAnyDictionary, modData, visited, 0, true) end
                end
            end
        end
    end
    if type(getgc) == "function" then
        local okGc, gcList = pcall(getgc, true)
        if okGc and type(gcList) == "table" then
            for i = 1, #gcList do
                local obj = gcList[i]
                if type(obj) == "table" then
                    local hasDbMarker = (rawget(obj, "DefaultKnife") ~= nil) or (rawget(obj, "DefaultGun") ~= nil) or (rawget(obj, "Weapons") ~= nil and rawget(obj, "Pets") ~= nil)
                    pcall(scanAnyDictionary, obj, visited, 0, hasDbMarker)
                end
                if i % 12000 == 0 then task.wait() end
            end
        end
    end
    table.sort(AssetsDB.All, function(a, b) if a.Name == b.Name then return a.Key < b.Key end return a.Name < b.Name end)
    logStep(string.format("Ассетов в Database найдено: %d шт.", #AssetsDB.All))
end

local function detectDesiredType(lowName, lowCat, lowPng, lowExtra)
    local combined = lowName .. " " .. lowPng .. " " .. lowExtra
    if lowCat == "pets" or string.find(lowName, "(pet)", 1, true) or string.find(lowName, " pet", 1, true) or string.find(lowPng, "pets/", 1, true) then return "pet" end
    if string.find(lowName, "(g)", 1, true) or string.find(lowName, "(gun)", 1, true) or string.find(lowName, " gun", 1, true)
        or string.find(lowName, "_gun", 1, true) or string.find(lowPng, "_g.", 1, true)
        or string.find(lowPng, "_gun", 1, true) or string.find(lowPng, "gun.", 1, true) or string.find(lowPng, "/guns/", 1, true)
        or string.find(lowExtra, "(gun)", 1, true) or string.find(lowExtra, "type: gun", 1, true) then return "gun" end
    if string.find(lowName, "(k)", 1, true) or string.find(lowName, "(knife)", 1, true) or string.find(lowName, " knife", 1, true)
        or string.find(lowName, "_knife", 1, true) or string.find(lowPng, "_k.", 1, true)
        or string.find(lowPng, "_knife", 1, true) or string.find(lowPng, "knife.", 1, true) or string.find(lowPng, "/knives/", 1, true)
        or string.find(lowExtra, "(knife)", 1, true) or string.find(lowExtra, "type: knife", 1, true) then return "knife" end
    if string.find(combined, "revolver", 1, true) or string.find(combined, "luger", 1, true) or string.find(combined, "blaster", 1, true)
        or string.find(combined, "pistol", 1, true) or string.find(combined, "crossbow", 1, true) or string.find(combined, "raygun", 1, true) then return "gun" end
    return ""
end

local function detectDesiredRarity(lowCat, lowRar)
    local src = string.lower(tostring(lowRar or ""))
    if src == "" or src == "-" or tonumber(src) ~= nil then src = string.lower(tostring(lowCat or "")) end
    if string.find(src, "ancient", 1, true) then return "ancient" end
    if string.find(src, "godl", 1, true) then return "godly" end
    if string.find(src, "vintage", 1, true) or string.find(src, "classic", 1, true) then return "vintage" end
    if string.find(src, "unique", 1, true) then return "unique" end
    if string.find(src, "legend", 1, true) then return "legendary" end
    if string.find(src, "rare", 1, true) then return "rare" end
    if string.find(src, "uncommon", 1, true) then return "uncommon" end
    if string.find(src, "common", 1, true) then return "common" end
    return ""
end
local function normalizeEntryRarity(rarStr)
    local r = string.lower(tostring(rarStr or ""))
    if r == "classic" or r == "vintage" then return "vintage" end
    return r
end
local function hasKeyEventPrefix(k, letter)
    if string.match(k, "^" .. letter .. "[kg]_") then return true end
    if string.match(k, letter .. "_20%d%d") then return true end
    if string.match(k, "_" .. letter .. "_20%d%d") then return true end
    return false
end
local function extractEventKeywords(textStr, keyStr)
    local s = string.lower(tostring(textStr or ""))
    local k = string.lower(tostring(keyStr or ""))
    local tags = {}
    if string.find(s, "halloween", 1, true) or string.find(s, "hallow", 1, true) or hasKeyEventPrefix(k, "h") then tags.halloween = true end
    if string.find(s, "christmas", 1, true) or string.find(s, "xmas", 1, true) or string.find(s, "winter", 1, true) or hasKeyEventPrefix(k, "x") then tags.christmas = true end
    if string.find(s, "thanksgiving", 1, true) or string.find(s, "turkey", 1, true) or string.find(s, "autumn", 1, true) or hasKeyEventPrefix(k, "t") then tags.thanksgiving = true end
    if string.find(s, "easter", 1, true) or string.find(s, "spring", 1, true) or hasKeyEventPrefix(k, "e") then tags.easter = true end
    if string.find(s, "summer", 1, true) or hasKeyEventPrefix(k, "s") then tags.summer = true end
    if string.find(s, "valentine", 1, true) or hasKeyEventPrefix(k, "v") then tags.valentine = true end
    if string.find(s, "patriotic", 1, true) or string.find(s, "4th of july", 1, true) then tags.patriotic = true end
    return tags
end

local NON_WEAPON_TYPES = { murderer=true, sheriff=true, hero=true, perk=true, ability=true, power=true, effect=true, radio=true, emote=true, toy=true, pet=true, floating=true, walking=true }

local function findAllItemVersions(targetName)
    local base = getBaseItemName(targetName)
    local words = extractSignificantWords(targetName)
    if base == "" and #words == 0 then return {} end
    local results, seen = {}, {}
    for _, entry in ipairs(AssetsDB.All) do
        local eBaseName = getBaseItemName(entry.Name)
        local eBaseKey = getBaseItemName(entry.Key)
        local matched = false
        if base ~= "" and (eBaseName == base or eBaseKey == base or (#base >= 4 and (string.find(eBaseName, base, 1, true) or string.find(eBaseKey, base, 1, true)))) then matched = true
        elseif #words >= 2 then
            local allWordsHit = true
            local hay = eBaseName .. " " .. eBaseKey
            for _, w in ipairs(words) do if not string.find(hay, w, 1, true) then allWordsHit = false; break end end
            if allWordsHit then matched = true end
        end
        if matched and not seen[entry.Key .. "|" .. entry.RawId] then
            seen[entry.Key .. "|" .. entry.RawId] = true
            table.insert(results, entry)
        end
    end
    return results
end

local function resolveCandidatesPool(svName, svCat, svRarity, svExtra)
    local lowCat = string.lower(tostring(svCat or ""))
    if lowCat == "sets" or lowCat == "untradables" or lowCat == "events" then return {}, "", false end
    local cleanRawName = stripItemPrefixes(svName):match("^%s*(.-)%s*$")
    local lowRar = string.lower(tostring(svRarity or ""))
    local lowExtra = string.lower(tostring(svExtra or ""))
    local isWeaponCat = (lowCat ~= "pets" and lowCat ~= "misc")
    local isChroma = (string.find(cleanRawName, "chroma", 1, true) ~= nil) or (lowCat == "chromas")
    local wantYear = string.match(cleanRawName, "(20%d%d)") or string.match(lowExtra, "(20%d%d)") or ""
    local wantType = detectDesiredType(cleanRawName, lowCat, "", lowExtra)
    local wantRarity = detectDesiredRarity(lowCat, lowRar)
    local wantEvents = extractEventKeywords(cleanRawName .. " " .. lowExtra, cleanRawName)
    local normExact = normalizeStrictName(svName)
    local normBase = normalizeNoChromaNoYear(svName)
    local wantNumSuffix = string.match(normExact, "(%d+)$") or ""
    local pool, seenPool = {}, {}
    local function addCandidates(list)
        if not list then return end
        if type(list) == "table" and list.RawId ~= nil then list = { list } end
        for _, e in ipairs(list) do
            if e then
                local cid = tostring(e.Key) .. "|" .. tostring(e.RawId)
                if not seenPool[cid] then seenPool[cid] = true; table.insert(pool, e) end
            end
        end
    end
    addCandidates(AssetsDB.ByName[cleanRawName])
    if normExact ~= "" then addCandidates(AssetsDB.ByNorm[normExact]); addCandidates(AssetsDB.ByNormKey[normExact]) end
    if normBase ~= "" and normBase ~= normExact then addCandidates(AssetsDB.ByNorm[normBase]); addCandidates(AssetsDB.ByNormKey[normBase]) end
    addCandidates(findAllItemVersions(svName))
    if #pool == 0 then
        for _, e in ipairs(AssetsDB.All) do
            local eN, eK = normalizeNoChromaNoYear(e.Name), normalizeNoChromaNoYear(e.Key)
            if normBase ~= "" and (eN == normBase or eK == normBase) then
                local cid = tostring(e.Key) .. "|" .. tostring(e.RawId)
                if not seenPool[cid] then seenPool[cid] = true; table.insert(pool, e) end
            end
        end
    end
    if #pool == 0 then return {}, wantType, isChroma end
    local scoredList = {}
    for _, entry in ipairs(pool) do
        local score = 0
        local eKeyLow = string.lower(entry.Key)
        local eNameLow = stripItemPrefixes(entry.Name):match("^%s*(.-)%s*$")
        local eNormExact = normalizeStrictName(entry.Name)
        local eNormKey = normalizeStrictName(entry.Key)
        local eNormBase = normalizeNoChromaNoYear(entry.Name)
        local eNormKeyBase = normalizeNoChromaNoYear(entry.Key)
        local eTypeLow = string.lower(entry.Type)
        local eRarLow = normalizeEntryRarity(entry.Rarity)
        local eFullMeta = eKeyLow .. " " .. eNameLow .. " " .. tostring(entry.Meta or "")
        local entryNumSuffix = string.match(eNormExact, "(%d+)$") or string.match(eKeyLow, "(%d+)$") or ""
        if entry.IsMainDb then score += 120 end
        local isExplicitWeapon = (eTypeLow == "knife" or eTypeLow == "gun" or eTypeLow == "weapon" or string.find(eTypeLow, "knife", 1, true) ~= nil or string.find(eTypeLow, "gun", 1, true) ~= nil)
        local isActualPet = (eTypeLow == "pet" or eTypeLow == "floating" or eTypeLow == "walking" or entry.Group == "pets")
        local isNonWeapon = NON_WEAPON_TYPES[eTypeLow] == true
        if isWeaponCat then
            if isNonWeapon then score -= 1800
            elseif isExplicitWeapon then score += 450
            elseif eTypeLow ~= "-" and eTypeLow ~= "" then score -= 900 end
        elseif lowCat == "pets" then
            if not isActualPet then score -= 1800 else score += 450 end
        elseif lowCat == "misc" then
            if isExplicitWeapon or isActualPet or eTypeLow == "murderer" then score -= 1200 else score += 200 end
        end
        if wantNumSuffix ~= "" then
            if entryNumSuffix == wantNumSuffix then score += 340
            elseif entryNumSuffix ~= "" then score -= 900
            else score -= 250 end
        end
        if eNameLow == cleanRawName then score += 550
        elseif normExact ~= "" and (eNormExact == normExact or eNormKey == normExact) then score += 520
        elseif normBase ~= "" and (eNormBase == normBase or eNormKeyBase == normBase) then score += 380
        elseif #normBase >= 4 and (string.find(eNormBase, normBase, 1, true) or string.find(eNormKeyBase, normBase, 1, true)) then score += 240
        else score -= 600 end
        local entryIsChroma = isEntryChroma(entry)
        if isChroma == entryIsChroma then score += 400 else score -= 3000 end
        local keyLooksLikeGun = entryLooksLikeGun(entry)
        local keyLooksLikeKnife = entryLooksLikeKnife(entry)
        if wantType ~= "" then
            if eTypeLow == wantType or string.find(eTypeLow, wantType, 1, true) then score += 600
            elseif wantType == "gun" and keyLooksLikeGun then score += 420
            elseif wantType == "knife" and keyLooksLikeKnife then score += 420
            elseif eTypeLow ~= "-" and eTypeLow ~= "" then score -= 2500
            elseif (wantType == "knife" and keyLooksLikeGun) or (wantType == "gun" and keyLooksLikeKnife) then score -= 2500 end
        elseif isWeaponCat and lowCat ~= "vintages" then
            if (eTypeLow == "knife" or keyLooksLikeKnife) and not keyLooksLikeGun then score += 140
            elseif eTypeLow == "gun" or keyLooksLikeGun then score -= 260 end
        end
        if wantRarity ~= "" and eRarLow ~= "-" and eRarLow ~= "" and eRarLow ~= "chroma" then
            if eRarLow == wantRarity then score += 220 else score -= 350 end
        end
        local entryYear = tostring(entry.Year or "")
        if entryYear == "" then entryYear = string.match(eFullMeta, "(20%d%d)") or "" end
        if wantYear ~= "" then
            if entryYear == wantYear then score += 500
            elseif entryYear ~= "" then score -= 1200
            else score -= 120 end
        end
        local entryEvents = extractEventKeywords(eFullMeta, eKeyLow)
        local hasAnyWantEvent = false
        for evTag, _ in pairs(wantEvents) do
            hasAnyWantEvent = true
            if entryEvents[evTag] then score += 450 else score -= 1000 end
        end
        if not hasAnyWantEvent then for _, _ in pairs(entryEvents) do score -= 140 end end
        if entry.HasExplicitName then score += 25 end
        table.insert(scoredList, { entry = entry, score = score })
    end
    table.sort(scoredList, function(a, b) return a.score > b.score end)
    return scoredList, wantType, isChroma
end

local function countActiveSlots()
    local now = os.clock(); local cnt = 0
    for k, startTime in pairs(activeSlots) do
        if now - startTime > 12 then activeSlots[k] = nil else cnt += 1 end
    end
    return cnt
end

local function buildAllFormats(entry)
    local list, seen = {}, {}
    local function push(url, tag)
        if url ~= "" and not seen[url] then seen[url] = true; table.insert(list, { url = url, tag = tag }) end
    end
    local orig = tostring(entry.OrigUrl or "")
    local rawId = tostring(entry.RawId or "")
    if LOAD_MODE == "orig" then
        if orig ~= "" then push(orig, "ORIG") elseif rawId ~= "" and rawId ~= "0" then push("rbxassetid://" .. rawId, "2D") end
        return list
    end
    if orig ~= "" then push(orig, "ORIG") end
    if rawId ~= "" and rawId ~= "0" then
        push("rbxassetid://" .. rawId, "2D")
        push("rbxthumb://type=Asset&id=" .. rawId .. "&w=150&h=150", "THUMB")
    end
    return list
end

local function loadSingleAssetWithRetries(imgLabel, entry, lbl, isGameTab, tokenCheckFn, onSuccess, onFail)
    if not imgLabel or not entry or tostring(entry.RawId or "") == "" then if onFail then onFail() end return end
    local rawId = tostring(entry.RawId)
    local cacheKey = LOAD_MODE .. "|" .. tostring(entry.Key) .. "_" .. rawId
    local readyUrl = entry.ResolvedUrl or (resolvedAssetCache[cacheKey] and resolvedAssetCache[cacheKey].url)
    local readyTag = entry.ResolvedTag or (resolvedAssetCache[cacheKey] and resolvedAssetCache[cacheKey].tag) or "2D"
    if readyUrl and readyUrl ~= "" then
        imgLabel.Image = readyUrl; imgLabel.BorderColor3 = COL_VAL
        if lbl and lbl.Parent then lbl.Text = isGameTab and ("[OK:" .. readyTag .. "]") or readyTag; lbl.TextColor3 = COL_VAL end
        if onSuccess then onSuccess(readyUrl) end
        return
    end
    local formats = buildAllFormats(entry)
    if #formats == 0 then if onFail then onFail() end return end
    task.spawn(function()
        for _, fmt in ipairs(formats) do
            if not imgLabel or not imgLabel.Parent or not tokenCheckFn() then if onFail then onFail() end return end
            imgLabel.Image = fmt.url
            if lbl and lbl.Parent then lbl.Text = isGameTab and ("[" .. fmt.tag .. "]") or fmt.tag; lbl.TextColor3 = COL_WARN end
            local waited = 0
            while waited < 1.8 do
                if not imgLabel or not imgLabel.Parent or not tokenCheckFn() then if onFail then onFail() end return end
                if imgLabel.IsLoaded then
                    entry.ResolvedUrl = fmt.url; entry.ResolvedTag = fmt.tag
                    resolvedAssetCache[cacheKey] = { url = fmt.url, tag = fmt.tag }
                    imgLabel.BorderColor3 = COL_VAL
                    if lbl and lbl.Parent then lbl.Text = isGameTab and ("[OK:" .. fmt.tag .. "]") or fmt.tag; lbl.TextColor3 = COL_VAL end
                    if onSuccess then onSuccess(fmt.url) end
                    return
                end
                task.wait(0.1); waited += 0.1
            end
        end
        if imgLabel and imgLabel.Parent and tokenCheckFn() then imgLabel.Image = "" end
        if onFail then onFail() end
    end)
end

local function loadCandidatesChain(cardData, token, candIndex, onDoneSlot)
    if renderToken ~= token or not cardData.idIcon or not cardData.idIcon.Parent then if onDoneSlot then onDoneSlot() end return end
    if cardData.isSet then
        if cardData.idIcon and cardData.idIcon.Parent then cardData.idIcon.Image = ""; cardData.idIcon.BorderColor3 = COL_SUBBORDER end
        if cardData.idLabel and cardData.idLabel.Parent then cardData.idLabel.Text = "СЕТ"; cardData.idLabel.TextColor3 = COL_DIM end
        if onDoneSlot then onDoneSlot() end; return
    end
    local cands = cardData.candidates or {}
    local curCand = cands[candIndex]
    if not curCand then
        if cardData.idIcon and cardData.idIcon.Parent then cardData.idIcon.Image = ""; cardData.idIcon.BorderColor3 = COL_SUBBORDER end
        if cardData.idLabel and cardData.idLabel.Parent then cardData.idLabel.Text = "БЕЗ ID"; cardData.idLabel.TextColor3 = COL_DIM end
        if onDoneSlot then onDoneSlot() end; return
    end
    cardData.entry = curCand.entry
    if cardData.extraLabel and cardData.extraLabel.Parent then
        local origStr = getOriginalLink(curCand.entry)
        local suffix = (cardData.rawExtra ~= "") and (" | " .. cardData.rawExtra) or " (клик -> версии)"
        cardData.extraLabel.Text = string.format("%s | Key: %s%s", origStr, tostring(curCand.entry.Key), suffix)
        cardData.extraLabel.TextColor3 = COL_LINK
    end
    loadSingleAssetWithRetries(cardData.idIcon, curCand.entry, cardData.idLabel, false,
        function() return renderToken == token end,
        function() if onDoneSlot then onDoneSlot() end end,
        function() loadCandidatesChain(cardData, token, candIndex + 1, onDoneSlot) end)
end

local function loadPngToLabel(pngIcon, pngLbl, pngPath, token, onPngReady)
    if not pngIcon or pngPath == "" then
        if pngLbl and pngLbl.Parent then pngLbl.Text = "НЕТ PNG"; pngLbl.TextColor3 = COL_DIM end
        if onPngReady then onPngReady() end; return
    end
    if not canUseAssets then
        if pngLbl and pngLbl.Parent then pngLbl.Text = "NO FS"; pngLbl.TextColor3 = COL_DIM end
        if onPngReady then onPngReady() end; return
    end
    task.spawn(function()
        local cleanPath = string.gsub(tostring(pngPath), BACKSLASH_CHAR, "/"):gsub("^/+", "")
        local cachedAsset = pngAssetCache[cleanPath]
        if cachedAsset and pngIcon and pngIcon.Parent and renderToken == token then
            pngIcon.Image = cachedAsset; pngIcon.BorderColor3 = COL_VAL
            if pngLbl and pngLbl.Parent then pngLbl.Text = "PNG OK"; pngLbl.TextColor3 = COL_VAL end
            if onPngReady then onPngReady() end; return
        end
        local localFile = "MM2Cache/" .. string.gsub(cleanPath, "/", "_")
        for attempt = 1, 3 do
            if renderToken ~= token or not pngIcon or not pngIcon.Parent then if onPngReady then onPngReady() end return end
            if not isfile(localFile) then
                local ok, bytes = safeHttpGet(DB_BASE .. cleanPath)
                if ok and bytes and #bytes > 64 then pngBytesCache[cleanPath] = bytes; pcall(writefile, localFile, bytes) end
            end
            if isfile(localFile) and pngIcon and pngIcon.Parent and renderToken == token then
                local okA, assetId = pcall(getcustomasset, localFile)
                if okA and type(assetId) == "string" and assetId ~= "" then
                    pngIcon.Image = assetId; pngAssetCache[cleanPath] = assetId; pngIcon.BorderColor3 = COL_VAL
                    if pngLbl and pngLbl.Parent then pngLbl.Text = "PNG OK"; pngLbl.TextColor3 = COL_VAL end
                    if onPngReady then onPngReady() end; return
                end
            end
            task.wait(0.3 * attempt)
        end
        if pngIcon and pngIcon.Parent and renderToken == token then
            pngIcon.Image = ""; pngIcon.BorderColor3 = COL_ERR
            if pngLbl and pngLbl.Parent then pngLbl.Text = "PNG ERR"; pngLbl.TextColor3 = COL_ERR end
        end
        if onPngReady then onPngReady() end
    end)
end

local function triggerCardLoad(cardData, token)
    if cardData.loaded or cardData.queued or renderToken ~= token then return end
    cardData.queued = true
    task.spawn(function()
        local waitStart = os.clock()
        while countActiveSlots() >= MAX_CONCURRENT_DOWNLOADS and (os.clock() - waitStart) < 1.2 do
            if renderToken ~= token or not cardData.cardFrame or not cardData.cardFrame.Parent then return end
            task.wait(0.08)
        end
        if renderToken ~= token or not cardData.cardFrame or not cardData.cardFrame.Parent then return end
        cardData.loaded = true
        local slotKey = tostring(cardData)
        activeSlots[slotKey] = os.clock()
        local slotFreed = false
        local function freeSlot() if not slotFreed then slotFreed = true; activeSlots[slotKey] = nil end end
        local function startIdPart()
            if cardData.isGameTab then
                if cardData.idIcon and cardData.entry then
                    loadSingleAssetWithRetries(cardData.idIcon, cardData.entry, cardData.idLabel, true,
                        function() return renderToken == token end, freeSlot,
                        function()
                            if cardData.idIcon and cardData.idIcon.Parent then cardData.idIcon.Image = ""; cardData.idIcon.BorderColor3 = COL_SUBBORDER end
                            if cardData.idLabel and cardData.idLabel.Parent then cardData.idLabel.Text = "[Пусто]"; cardData.idLabel.TextColor3 = COL_DIM end
                            freeSlot()
                        end)
                else freeSlot() end
            else
                if cardData.idIcon and not cardData.isSet and cardData.candidates and #cardData.candidates > 0 then
                    loadCandidatesChain(cardData, token, 1, freeSlot)
                else
                    if cardData.idIcon and cardData.idIcon.Parent then cardData.idIcon.Image = ""; cardData.idIcon.BorderColor3 = COL_SUBBORDER end
                    if cardData.idLabel and cardData.idLabel.Parent then cardData.idLabel.Text = cardData.isSet and "СЕТ" or "БЕЗ ID"; cardData.idLabel.TextColor3 = COL_DIM end
                    freeSlot()
                end
            end
        end
        if cardData.pngIcon then loadPngToLabel(cardData.pngIcon, cardData.pngLabel, cardData.pngPath, token, startIdPart) else startIdPart() end
    end)
end

-- =========================================================================
-- UI (Linoria style)
-- =========================================================================
local FULL_WIDTH, FULL_HEIGHT, MIN_HEIGHT = 620, 540, 32

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "MM2ValuesDualGUI"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 9998
screenGui.Parent = parentGui

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, FULL_WIDTH, 0, FULL_HEIGHT)
mainFrame.Position = UDim2.new(0.5, -FULL_WIDTH / 2, 0.5, -FULL_HEIGHT / 2)
mainFrame.BackgroundColor3 = LINORIA.BackgroundColor
mainFrame.BorderSizePixel = 1
mainFrame.BorderColor3 = LINORIA.Black
mainFrame.Active = true
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

local innerOutline = Instance.new("Frame")
innerOutline.Size = UDim2.new(1, -2, 1, -2)
innerOutline.Position = UDim2.new(0, 1, 0, 1)
innerOutline.BackgroundTransparency = 1
innerOutline.BorderSizePixel = 1
innerOutline.BorderColor3 = LINORIA.OutlineColor
innerOutline.ZIndex = 2
innerOutline.Parent = mainFrame

local topAccent = Instance.new("Frame")
topAccent.Size = UDim2.new(1, 0, 0, 2)
topAccent.BackgroundColor3 = LINORIA.AccentColor
topAccent.BorderSizePixel = 0
topAccent.ZIndex = 10
topAccent.Parent = mainFrame

local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, MIN_HEIGHT)
topBar.Position = UDim2.new(0, 0, 0, 2)
topBar.BackgroundColor3 = LINORIA.MainColor
topBar.BorderSizePixel = 0
topBar.ZIndex = 3
topBar.Parent = mainFrame

local topDivider = Instance.new("Frame")
topDivider.Size = UDim2.new(1, 0, 0, 1)
topDivider.Position = UDim2.new(0, 0, 1, -1)
topDivider.BackgroundColor3 = LINORIA.OutlineColor
topDivider.BorderSizePixel = 0
topDivider.ZIndex = 4
topDivider.Parent = topBar

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -300, 1, 0)
titleLabel.Position = UDim2.new(0, 10, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "Supreme Values // MM2"
titleLabel.TextColor3 = LINORIA.FontColor
titleLabel.TextStrokeTransparency = 0.5
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Font = LINORIA.Font
titleLabel.TextSize = 14
titleLabel.ZIndex = 4
titleLabel.Parent = topBar

local modeBtn = Instance.new("TextButton")
modeBtn.Size = UDim2.new(0, 96, 0, 22)
modeBtn.Position = UDim2.new(1, -162, 0.5, -11)
modeBtn.BackgroundColor3 = LINORIA.BackgroundColor
modeBtn.BorderSizePixel = 1
modeBtn.BorderColor3 = LINORIA.OutlineColor
modeBtn.Text = "Режим: АВТО"
modeBtn.TextColor3 = LINORIA.AccentColor
modeBtn.Font = LINORIA.Font
modeBtn.TextSize = 11
modeBtn.ZIndex = 4
modeBtn.Parent = topBar

local timerLabel = Instance.new("TextLabel")
timerLabel.Size = UDim2.new(0, 105, 1, 0)
timerLabel.Position = UDim2.new(1, -270, 0, 0)
timerLabel.BackgroundTransparency = 1
timerLabel.Text = "Обн: --:--"
timerLabel.TextColor3 = LINORIA.DimFontColor
timerLabel.TextStrokeTransparency = 0.6
timerLabel.Font = LINORIA.Font
timerLabel.TextSize = 12
timerLabel.TextXAlignment = Enum.TextXAlignment.Right
timerLabel.Parent = topBar

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.new(0, 26, 0, 22)
minBtn.Position = UDim2.new(1, -58, 0.5, -11)
minBtn.BackgroundColor3 = LINORIA.BackgroundColor
minBtn.BorderSizePixel = 1
minBtn.BorderColor3 = LINORIA.OutlineColor
minBtn.Text = "-"
minBtn.TextColor3 = LINORIA.FontColor
minBtn.Font = LINORIA.Font
minBtn.TextSize = 14
minBtn.ZIndex = 4
minBtn.Parent = topBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 26, 0, 22)
closeBtn.Position = UDim2.new(1, -29, 0.5, -11)
closeBtn.BackgroundColor3 = LINORIA.BackgroundColor
closeBtn.BorderSizePixel = 1
closeBtn.BorderColor3 = LINORIA.OutlineColor
closeBtn.Text = "X"
closeBtn.TextColor3 = COL_ERR
closeBtn.Font = LINORIA.Font
closeBtn.TextSize = 13
closeBtn.ZIndex = 4
closeBtn.Parent = topBar
closeBtn.MouseButton1Click:Connect(function() renderToken += 1; screenGui:Destroy() end)

local dragging, dragStart, startPos
topBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true; dragStart = input.Position; startPos = mainFrame.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        mainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end)

local contentFrame = Instance.new("Frame")
contentFrame.Size = UDim2.new(1, 0, 1, -(MIN_HEIGHT + 2))
contentFrame.Position = UDim2.new(0, 0, 0, MIN_HEIGHT + 2)
contentFrame.BackgroundTransparency = 1
contentFrame.Parent = mainFrame

local minimized = false
minBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    contentFrame.Visible = not minimized
    topDivider.Visible = not minimized
    minBtn.Text = minimized and "+" or "-"
    TweenService:Create(mainFrame, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Size = minimized and UDim2.new(0, FULL_WIDTH, 0, MIN_HEIGHT + 2) or UDim2.new(0, FULL_WIDTH, 0, FULL_HEIGHT)
    }):Play()
end)

-- =========================================================================
-- МОДАЛЬНОЕ ОКНО (в стиле DetailOverlay)
-- =========================================================================
local modalToken = 0
local modalOverlay = Instance.new("Frame")
modalOverlay.Size = UDim2.new(1, 0, 1, 0)
modalOverlay.BackgroundColor3 = LINORIA.BackgroundColor
modalOverlay.BorderSizePixel = 1
modalOverlay.BorderColor3 = LINORIA.AccentColor
modalOverlay.Visible = false
modalOverlay.ZIndex = 30
modalOverlay.Parent = contentFrame

local modalBox = Instance.new("Frame")
modalBox.Size = UDim2.new(1, -16, 1, -16)
modalBox.Position = UDim2.new(0, 8, 0, 8)
modalBox.BackgroundColor3 = LINORIA.SectionColor
modalBox.BorderSizePixel = 1
modalBox.BorderColor3 = LINORIA.OutlineColor
modalBox.ZIndex = 31
modalBox.Parent = modalOverlay

local modalTop = Instance.new("Frame")
modalTop.Size = UDim2.new(1, 0, 0, 28)
modalTop.BackgroundColor3 = LINORIA.MainColor
modalTop.BorderSizePixel = 1
modalTop.BorderColor3 = LINORIA.OutlineColor
modalTop.ZIndex = 32
modalTop.Parent = modalBox

local modalTitle = Instance.new("TextLabel")
modalTitle.Size = UDim2.new(1, -84, 1, 0)
modalTitle.Position = UDim2.new(0, 8, 0, 0)
modalTitle.BackgroundTransparency = 1
modalTitle.Text = "Все версии предмета"
modalTitle.TextColor3 = LINORIA.AccentColor
modalTitle.TextStrokeTransparency = 0.6
modalTitle.TextXAlignment = Enum.TextXAlignment.Left
modalTitle.Font = LINORIA.Font
modalTitle.TextSize = 12
modalTitle.ZIndex = 33
modalTitle.Parent = modalTop

local modalClose = Instance.new("TextButton")
modalClose.Size = UDim2.new(0, 70, 0, 20)
modalClose.Position = UDim2.new(1, -75, 0.5, -10)
modalClose.BackgroundColor3 = LINORIA.SectionColor
modalClose.BorderSizePixel = 1
modalClose.BorderColor3 = LINORIA.OutlineColor
modalClose.Text = "Закрыть"
modalClose.TextColor3 = LINORIA.FontColor
modalClose.TextStrokeTransparency = 0.6
modalClose.Font = LINORIA.Font
modalClose.TextSize = 12
modalClose.ZIndex = 33
modalClose.Parent = modalTop
modalClose.MouseButton1Click:Connect(function() modalToken += 1; modalOverlay.Visible = false end)

local modalScroll = Instance.new("ScrollingFrame")
modalScroll.Size = UDim2.new(1, -12, 1, -38)
modalScroll.Position = UDim2.new(0, 6, 0, 32)
modalScroll.BackgroundColor3 = LINORIA.BackgroundColor
modalScroll.BorderSizePixel = 1
modalScroll.BorderColor3 = LINORIA.OutlineColor
modalScroll.ScrollBarThickness = 4
modalScroll.ScrollBarImageColor3 = LINORIA.AccentColor
modalScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
modalScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
modalScroll.ZIndex = 32
modalScroll.Parent = modalBox

local modalLayout = Instance.new("UIListLayout")
modalLayout.Padding = UDim.new(0, 4)
modalLayout.Parent = modalScroll

local modalPad = Instance.new("UIPadding")
modalPad.PaddingTop = UDim.new(0, 4); modalPad.PaddingBottom = UDim.new(0, 4)
modalPad.PaddingLeft = UDim.new(0, 4); modalPad.PaddingRight = UDim.new(0, 4)
modalPad.Parent = modalScroll

local function openVersionsModal(itemName)
    modalToken += 1
    local curMToken = modalToken
    for _, ch in ipairs(modalScroll:GetChildren()) do
        if ch:IsA("Frame") or ch:IsA("TextButton") then ch:Destroy() end
    end
    local versions = findAllItemVersions(itemName)
    modalTitle.Text = string.format("Версии «%s» в игре: %d шт.", itemName, #versions)
    modalOverlay.Visible = true
    if #versions == 0 then
        local emptyCard = Instance.new("Frame")
        emptyCard.Size = UDim2.new(1, -4, 0, 40)
        emptyCard.BackgroundColor3 = LINORIA.MainColor
        emptyCard.BorderSizePixel = 1
        emptyCard.BorderColor3 = LINORIA.OutlineColor
        emptyCard.ZIndex = 33
        emptyCard.Parent = modalScroll
        local emptyLbl = Instance.new("TextLabel")
        emptyLbl.Size = UDim2.new(1, -12, 1, 0)
        emptyLbl.Position = UDim2.new(0, 6, 0, 0)
        emptyLbl.BackgroundTransparency = 1
        emptyLbl.Text = "Версии этого предмета в базе памяти игры не найдены."
        emptyLbl.TextColor3 = LINORIA.DimFontColor
        emptyLbl.Font = LINORIA.Font
        emptyLbl.TextSize = 11
        emptyLbl.TextXAlignment = Enum.TextXAlignment.Left
        emptyLbl.ZIndex = 34
        emptyLbl.Parent = emptyCard
        return
    end
    for _, ver in ipairs(versions) do
        local origStr = getOriginalLink(ver)
        local vCard = Instance.new("Frame")
        vCard.Size = UDim2.new(1, -4, 0, 56)
        vCard.BackgroundColor3 = LINORIA.MainColor
        vCard.BorderSizePixel = 1
        vCard.BorderColor3 = LINORIA.OutlineColor
        vCard.ZIndex = 33
        vCard.Parent = modalScroll
        local vIcon = Instance.new("ImageLabel")
        vIcon.Size = UDim2.new(0, 46, 0, 46)
        vIcon.Position = UDim2.new(0, 5, 0, 5)
        vIcon.BackgroundColor3 = LINORIA.BackgroundColor
        vIcon.BorderColor3 = LINORIA.AccentColor
        vIcon.BorderSizePixel = 1
        vIcon.Image = ""
        vIcon.ScaleType = Enum.ScaleType.Fit
        vIcon.ZIndex = 34
        vIcon.Parent = vCard
        local vStatus = Instance.new("TextLabel")
        vStatus.Size = UDim2.new(0, 88, 0, 14)
        vStatus.Position = UDim2.new(1, -94, 0, 4)
        vStatus.BackgroundTransparency = 1
        vStatus.Text = "[Проверка]"
        vStatus.TextColor3 = LINORIA.DimFontColor
        vStatus.Font = LINORIA.Font
        vStatus.TextSize = 10
        vStatus.TextXAlignment = Enum.TextXAlignment.Right
        vStatus.ZIndex = 34
        vStatus.Parent = vCard
        loadSingleAssetWithRetries(vIcon, ver, vStatus, true, function()
            return modalToken == curMToken and modalOverlay.Visible
        end, nil, function()
            if vIcon and vIcon.Parent then vIcon.Image = ""; vIcon.BorderColor3 = LINORIA.OutlineColor end
            if vStatus and vStatus.Parent then vStatus.Text = "[Пусто]"; vStatus.TextColor3 = LINORIA.DimFontColor end
        end)
        local vName = Instance.new("TextLabel")
        vName.Size = UDim2.new(1, -160, 0, 18)
        vName.Position = UDim2.new(0, 58, 0, 4)
        vName.BackgroundTransparency = 1
        vName.Text = string.format("%s  |  Key: %s", ver.Name, ver.Key)
        vName.TextColor3 = LINORIA.FontColor
        vName.TextStrokeTransparency = 0.7
        vName.Font = LINORIA.Font
        vName.TextSize = 12
        vName.TextXAlignment = Enum.TextXAlignment.Left
        vName.TextTruncate = Enum.TextTruncate.AtEnd
        vName.ZIndex = 34
        vName.Parent = vCard
        local vMeta = Instance.new("TextLabel")
        vMeta.Size = UDim2.new(1, -160, 0, 14)
        vMeta.Position = UDim2.new(0, 58, 0, 22)
        vMeta.BackgroundTransparency = 1
        local yr = ver.Year ~= "" and (" | Год: " .. ver.Year) or ""
        vMeta.Text = string.format("Type: %s | Rarity: %s%s", ver.Type, ver.Rarity, yr)
        vMeta.TextColor3 = LINORIA.DimFontColor
        vMeta.Font = LINORIA.Font
        vMeta.TextSize = 11
        vMeta.TextXAlignment = Enum.TextXAlignment.Left
        vMeta.ZIndex = 34
        vMeta.Parent = vCard
        local vUrl = Instance.new("TextLabel")
        vUrl.Size = UDim2.new(1, -160, 0, 14)
        vUrl.Position = UDim2.new(0, 58, 0, 37)
        vUrl.BackgroundTransparency = 1
        vUrl.Text = origStr
        vUrl.TextColor3 = COL_LINK
        vUrl.Font = LINORIA.Font
        vUrl.TextSize = 10
        vUrl.TextXAlignment = Enum.TextXAlignment.Left
        vUrl.TextTruncate = Enum.TextTruncate.AtEnd
        vUrl.ZIndex = 34
        vUrl.Parent = vCard
        local copyBtn = Instance.new("TextButton")
        copyBtn.Size = UDim2.new(0, 82, 0, 22)
        copyBtn.Position = UDim2.new(1, -88, 0, 28)
        copyBtn.BackgroundColor3 = LINORIA.SectionColor
        copyBtn.BorderSizePixel = 1
        copyBtn.BorderColor3 = LINORIA.AccentColor
        copyBtn.Text = "Копир. ID"
        copyBtn.TextColor3 = LINORIA.FontColor
        copyBtn.Font = LINORIA.Font
        copyBtn.TextSize = 10
        copyBtn.ZIndex = 34
        copyBtn.Parent = vCard
        copyBtn.MouseButton1Click:Connect(function()
            if type(setclipboard) == "function" then
                pcall(setclipboard, origStr)
                copyBtn.Text = "Скопир!"
                copyBtn.TextColor3 = COL_VAL
                task.delay(1.2, function()
                    if copyBtn and copyBtn.Parent then copyBtn.Text = "Копир. ID"; copyBtn.TextColor3 = LINORIA.FontColor end
                end)
            end
        end)
    end
end

local itemsData = {}
local matchedEntriesCache = {}
local selectedCategory = "all"
local selectedGameSubGroup = "all"
local isFetching = false

local infoBox = Instance.new("Frame")
infoBox.Size = UDim2.new(1, -20, 0, 62)
infoBox.Position = UDim2.new(0, 10, 0, 8)
infoBox.BackgroundColor3 = LINORIA.SectionColor
infoBox.BorderSizePixel = 1
infoBox.BorderColor3 = LINORIA.OutlineColor
infoBox.ZIndex = 3
infoBox.Parent = contentFrame

local infoAccent = Instance.new("Frame")
infoAccent.Size = UDim2.new(1, 0, 0, 2)
infoAccent.BackgroundColor3 = LINORIA.AccentColor
infoAccent.BorderSizePixel = 0
infoAccent.ZIndex = 4
infoAccent.Parent = infoBox

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -110, 0, 20)
statusLabel.Position = UDim2.new(0, 10, 0, 6)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Статус: Загрузка..."
statusLabel.TextColor3 = LINORIA.DimFontColor
statusLabel.TextStrokeTransparency = 0.6
statusLabel.Font = LINORIA.Font
statusLabel.TextSize = 12
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = infoBox

local refreshBtn = Instance.new("TextButton")
refreshBtn.Size = UDim2.new(0, 82, 0, 20)
refreshBtn.Position = UDim2.new(1, -92, 0, 5)
refreshBtn.BackgroundColor3 = LINORIA.MainColor
refreshBtn.BorderSizePixel = 1
refreshBtn.BorderColor3 = LINORIA.OutlineColor
refreshBtn.Text = "Обновить"
refreshBtn.TextColor3 = COL_VAL
refreshBtn.Font = LINORIA.Font
refreshBtn.TextSize = 11
refreshBtn.Parent = infoBox

local searchBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(1, -110, 0, 24)
searchBox.Position = UDim2.new(0, 10, 0, 30)
searchBox.BackgroundColor3 = LINORIA.BackgroundColor
searchBox.BorderSizePixel = 1
searchBox.BorderColor3 = LINORIA.OutlineColor
searchBox.PlaceholderText = "Поиск предмета, Key или ID..."
searchBox.Text = ""
searchBox.TextColor3 = LINORIA.FontColor
searchBox.PlaceholderColor3 = LINORIA.DimFontColor
searchBox.Font = LINORIA.Font
searchBox.TextSize = 12
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.ClearTextOnFocus = false
searchBox.Parent = infoBox

local searchPad = Instance.new("UIPadding")
searchPad.PaddingLeft = UDim.new(0, 6)
searchPad.Parent = searchBox

local clearBtn = Instance.new("TextButton")
clearBtn.Size = UDim2.new(0, 82, 0, 24)
clearBtn.Position = UDim2.new(1, -92, 0, 30)
clearBtn.BackgroundColor3 = LINORIA.MainColor
clearBtn.BorderSizePixel = 1
clearBtn.BorderColor3 = LINORIA.OutlineColor
clearBtn.Text = "Очистить"
clearBtn.TextColor3 = LINORIA.FontColor
clearBtn.Font = LINORIA.Font
clearBtn.TextSize = 12
clearBtn.Parent = infoBox
clearBtn.MouseButton1Click:Connect(function() searchBox.Text = "" end)

local catScroll = Instance.new("ScrollingFrame")
catScroll.Size = UDim2.new(1, -20, 0, 26)
catScroll.Position = UDim2.new(0, 10, 0, 76)
catScroll.BackgroundColor3 = LINORIA.MainColor
catScroll.BorderSizePixel = 1
catScroll.BorderColor3 = LINORIA.OutlineColor
catScroll.ScrollBarThickness = 2
catScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
catScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
catScroll.Parent = contentFrame

local catLayout = Instance.new("UIListLayout")
catLayout.FillDirection = Enum.FillDirection.Horizontal
catLayout.Padding = UDim.new(0, 0)
catLayout.Parent = catScroll

local subFilterBar = Instance.new("Frame")
subFilterBar.Size = UDim2.new(1, -20, 0, 24)
subFilterBar.Position = UDim2.new(0, 10, 0, 106)
subFilterBar.BackgroundColor3 = LINORIA.MainColor
subFilterBar.BorderSizePixel = 1
subFilterBar.BorderColor3 = LINORIA.OutlineColor
subFilterBar.Visible = false
subFilterBar.Parent = contentFrame

local subFilterLayout = Instance.new("UIListLayout")
subFilterLayout.FillDirection = Enum.FillDirection.Horizontal
subFilterLayout.Padding = UDim.new(0, 0)
subFilterLayout.Parent = subFilterBar

local listScroll = Instance.new("ScrollingFrame")
listScroll.Size = UDim2.new(1, -20, 1, -142)
listScroll.Position = UDim2.new(0, 10, 0, 134)
listScroll.BackgroundColor3 = LINORIA.BackgroundColor
listScroll.BorderSizePixel = 1
listScroll.BorderColor3 = LINORIA.OutlineColor
listScroll.ScrollBarThickness = 4
listScroll.ScrollBarImageColor3 = LINORIA.AccentColor
listScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
listScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
listScroll.Parent = contentFrame

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 4)
listLayout.Parent = listScroll

local listPad = Instance.new("UIPadding")
listPad.PaddingTop = UDim.new(0, 4); listPad.PaddingBottom = UDim.new(0, 4)
listPad.PaddingLeft = UDim.new(0, 4); listPad.PaddingRight = UDim.new(0, 4)
listPad.Parent = listScroll

local function updateVisibleCards()
    local curToken = renderToken
    local scrollY = listScroll.CanvasPosition.Y
    local viewH = listScroll.AbsoluteSize.Y
    if viewH <= 0 then viewH = 500 end
    local topBound = scrollY - 80
    local bottomBound = scrollY + viewH + 120
    for _, cd in ipairs(lazyCards) do
        if not cd.loaded and not cd.queued then
            if cd.yPos + cd.height >= topBound and cd.yPos <= bottomBound then triggerCardLoad(cd, curToken) end
        end
    end
end
listScroll:GetPropertyChangedSignal("CanvasPosition"):Connect(updateVisibleCards)
listScroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateVisibleCards)

local function renderItems()
    renderToken += 1
    activeSlots = {}
    lazyCards = {}
    local curToken = renderToken
    listScroll.CanvasPosition = Vector2.new(0, 0)
    local isGameTab = (selectedCategory == "game_ids")
    subFilterBar.Visible = isGameTab
    if isGameTab then
        listScroll.Position = UDim2.new(0, 10, 0, 134)
        listScroll.Size = UDim2.new(1, -20, 1, -168)
    else
        listScroll.Position = UDim2.new(0, 10, 0, 108)
        listScroll.Size = UDim2.new(1, -20, 1, -142)
    end
    for _, child in ipairs(listScroll:GetChildren()) do
        if child:IsA("TextButton") or child:IsA("Frame") then child:Destroy() end
    end
    local query = string.lower((searchBox.Text or ""):match("^%s*(.-)%s*$"))
    task.spawn(function()
        local batch = 0
        local currentY = 4
        if isGameTab then
            for _, it in ipairs(AssetsDB.All) do
                if renderToken ~= curToken then return end
                if selectedGameSubGroup == "all" or it.Group == selectedGameSubGroup then
                    local origStr = getOriginalLink(it)
                    local hay = string.lower(it.Name .. " " .. it.Key .. " " .. it.Type .. " " .. it.Rarity .. " " .. it.RawId .. " " .. it.Year .. " " .. origStr)
                    if query == "" or string.find(hay, query, 1, true) then
                        local card = Instance.new("TextButton")
                        card.Size = UDim2.new(1, -4, 0, 56)
                        card.BackgroundColor3 = LINORIA.MainColor
                        card.BorderSizePixel = 1
                        card.BorderColor3 = LINORIA.OutlineColor
                        card.Text = ""
                        card.AutoButtonColor = true
                        card.Parent = listScroll
                        card.MouseButton1Click:Connect(function() openVersionsModal(it.Name) end)
                        local side = Instance.new("Frame")
                        side.Size = UDim2.new(0, 3, 1, 0)
                        side.BackgroundColor3 = it.ResolvedUrl and COL_VAL or LINORIA.AccentColor
                        side.BorderSizePixel = 0
                        side.Parent = card
                        local icon = Instance.new("ImageLabel")
                        icon.Size = UDim2.new(0, 46, 0, 46); icon.Position = UDim2.new(0, 8, 0, 5)
                        icon.BackgroundColor3 = LINORIA.BackgroundColor; icon.BorderColor3 = LINORIA.OutlineColor; icon.BorderSizePixel = 1
                        icon.Image = it.ResolvedUrl or ""; icon.ScaleType = Enum.ScaleType.Fit; icon.Parent = card
                        local kindLbl = Instance.new("TextLabel")
                        kindLbl.Size = UDim2.new(0, 118, 0, 16); kindLbl.Position = UDim2.new(1, -124, 0, 4)
                        kindLbl.BackgroundTransparency = 1
                        kindLbl.Text = it.ResolvedUrl and ("[OK:" .. (it.ResolvedTag or "ORIG") .. "]") or "[Ждёт скролл]"
                        kindLbl.TextColor3 = it.ResolvedUrl and COL_VAL or LINORIA.DimFontColor
                        kindLbl.Font = LINORIA.Font; kindLbl.TextSize = 10; kindLbl.TextXAlignment = Enum.TextXAlignment.Right; kindLbl.Parent = card
                        local nameLbl = Instance.new("TextLabel")
                        nameLbl.Size = UDim2.new(1, -185, 0, 18); nameLbl.Position = UDim2.new(0, 60, 0, 4)
                        nameLbl.BackgroundTransparency = 1
                        nameLbl.Text = string.format("%s  |  Key: %s", it.Name, it.Key)
                        nameLbl.TextColor3 = LINORIA.FontColor; nameLbl.Font = LINORIA.Font; nameLbl.TextSize = 12
                        nameLbl.TextXAlignment = Enum.TextXAlignment.Left; nameLbl.TextTruncate = Enum.TextTruncate.AtEnd; nameLbl.Parent = card
                        local subLbl = Instance.new("TextLabel")
                        subLbl.Size = UDim2.new(1, -66, 0, 14); subLbl.Position = UDim2.new(0, 60, 0, 22)
                        subLbl.BackgroundTransparency = 1
                        local yr = it.Year ~= "" and (" | Год: " .. it.Year) or ""
                        subLbl.Text = string.format("Type: %s | Rarity: %s%s", it.Type, it.Rarity, yr)
                        subLbl.TextColor3 = LINORIA.DimFontColor; subLbl.Font = LINORIA.Font; subLbl.TextSize = 11
                        subLbl.TextXAlignment = Enum.TextXAlignment.Left; subLbl.Parent = card
                        local urlLbl = Instance.new("TextLabel")
                        urlLbl.Size = UDim2.new(1, -66, 0, 14); urlLbl.Position = UDim2.new(0, 60, 0, 37)
                        urlLbl.BackgroundTransparency = 1
                        urlLbl.Text = origStr .. "  (клик -> версии)"
                        urlLbl.TextColor3 = COL_LINK; urlLbl.Font = LINORIA.Font; urlLbl.TextSize = 10
                        urlLbl.TextXAlignment = Enum.TextXAlignment.Left; urlLbl.TextTruncate = Enum.TextTruncate.AtEnd; urlLbl.Parent = card
                        local cd = { yPos = currentY, height = 56, cardFrame = card, loaded = false, queued = false, idIcon = icon, idLabel = kindLbl, entry = it, isGameTab = true }
                        table.insert(lazyCards, cd)
                        if currentY <= 550 then triggerCardLoad(cd, curToken) end
                        currentY += 60; batch += 1
                        if batch % 40 == 0 then task.wait() end
                    end
                end
            end
            task.delay(0.1, updateVisibleCards)
            return
        end
        for idx, row in ipairs(itemsData) do
            if renderToken ~= curToken then return end
            if type(row) == "table" then
                local c1, c2, c3, c4, c5, c6, c7, c8, c9, c10 = unpack(row)
                local cat, name = tostring(c1 or ""), tostring(c2 or "")
                local val, rangeVal = tostring(c3 or "N/A"), tostring(c4 or "")
                local demand, rarity = tostring(c5 or "-"), tostring(c6 or "-")
                local stability, extra = tostring(c7 or "-"), tostring(c8 or "")
                local changeVal, imgPath = tostring(c9 or ""), tostring(c10 or "")
                if cat ~= "untradables" and cat ~= "events" then
                    local isSet = (cat == "sets")
                    local cands, wType, wantChroma = {}, "", false
                    if not isSet then
                        if matchedEntriesCache[idx] then
                            cands = matchedEntriesCache[idx].cands
                            wType = matchedEntriesCache[idx].wantType
                            wantChroma = matchedEntriesCache[idx].isChroma
                        else
                            cands, wType, wantChroma = resolveCandidatesPool(name, cat, rarity, extra)
                            matchedEntriesCache[idx] = { cands = cands, wantType = wType, isChroma = wantChroma }
                        end
                    end
                    local entry = (not isSet) and cands[1] and cands[1].entry or nil
                    local origStr = entry and getOriginalLink(entry) or ""
                    local hay = string.lower(name .. " " .. cat .. " " .. rarity .. " " .. (entry and (entry.Key .. " " .. entry.RawId .. " " .. origStr) or ""))
                    if (selectedCategory == "all" or cat == selectedCategory) and (query == "" or string.find(hay, query, 1, true)) then
                        local card = Instance.new("TextButton")
                        card.Size = UDim2.new(1, -4, 0, 62); card.BackgroundColor3 = LINORIA.MainColor
                        card.BorderSizePixel = 1; card.BorderColor3 = LINORIA.OutlineColor; card.Text = ""; card.Parent = listScroll
                        card.MouseButton1Click:Connect(function() openVersionsModal(name) end)
                        local side = Instance.new("Frame")
                        side.Size = UDim2.new(0, 3, 1, 0)
                        side.BackgroundColor3 = isSet and LINORIA.OutlineColor or (entry and (entry.ResolvedUrl and COL_VAL or LINORIA.AccentColor) or LINORIA.OutlineColor)
                        side.BorderSizePixel = 0
                        side.Parent = card
                        local pngIcon = Instance.new("ImageLabel")
                        pngIcon.Size = UDim2.new(0, 44, 0, 44); pngIcon.Position = UDim2.new(0, 8, 0, 4)
                        pngIcon.BackgroundColor3 = LINORIA.BackgroundColor; pngIcon.BorderColor3 = LINORIA.OutlineColor; pngIcon.BorderSizePixel = 1
                        pngIcon.Image = ""; pngIcon.ScaleType = Enum.ScaleType.Fit; pngIcon.Parent = card
                        local pngLbl = Instance.new("TextLabel")
                        pngLbl.Size = UDim2.new(0, 44, 0, 10); pngLbl.Position = UDim2.new(0, 8, 0, 49)
                        pngLbl.BackgroundTransparency = 1; pngLbl.Text = "PNG"; pngLbl.TextColor3 = LINORIA.DimFontColor
                        pngLbl.Font = LINORIA.Font; pngLbl.TextSize = 9; pngLbl.Parent = card
                        local rbxIcon = Instance.new("ImageLabel")
                        rbxIcon.Size = UDim2.new(0, 44, 0, 44); rbxIcon.Position = UDim2.new(0, 56, 0, 4)
                        rbxIcon.BackgroundColor3 = LINORIA.BackgroundColor; rbxIcon.BorderColor3 = LINORIA.OutlineColor; rbxIcon.BorderSizePixel = 1
                        rbxIcon.Image = ""; rbxIcon.ScaleType = Enum.ScaleType.Fit; rbxIcon.Parent = card
                        local rbxLbl = Instance.new("TextLabel")
                        rbxLbl.Size = UDim2.new(0, 44, 0, 10); rbxLbl.Position = UDim2.new(0, 56, 0, 49)
                        rbxLbl.BackgroundTransparency = 1; rbxLbl.Text = isSet and "СЕТ" or (entry and (entry.ResolvedTag or "1/10") or "БЕЗ ID")
                        rbxLbl.TextColor3 = isSet and LINORIA.DimFontColor or (entry and (entry.ResolvedUrl and COL_VAL or COL_WARN) or LINORIA.DimFontColor)
                        rbxLbl.Font = LINORIA.Font; rbxLbl.TextSize = 9; rbxLbl.Parent = card
                        local nameLbl = Instance.new("TextLabel")
                        nameLbl.Size = UDim2.new(0.58, -110, 0, 18); nameLbl.Position = UDim2.new(0, 108, 0, 4)
                        nameLbl.BackgroundTransparency = 1; nameLbl.Text = string.format("%s [%s]", name, string.upper(cat))
                        nameLbl.TextColor3 = LINORIA.FontColor; nameLbl.Font = LINORIA.Font; nameLbl.TextSize = 12
                        nameLbl.TextXAlignment = Enum.TextXAlignment.Left; nameLbl.TextTruncate = Enum.TextTruncate.AtEnd; nameLbl.Parent = card
                        local valLbl = Instance.new("TextLabel")
                        valLbl.Size = UDim2.new(0.42, -8, 0, 18); valLbl.Position = UDim2.new(0.58, 0, 0, 4)
                        valLbl.BackgroundTransparency = 1; valLbl.Text = string.format("%s Val %s", val, changeVal)
                        valLbl.TextColor3 = COL_VAL; valLbl.Font = LINORIA.Font; valLbl.TextSize = 12
                        valLbl.TextXAlignment = Enum.TextXAlignment.Right; valLbl.TextTruncate = Enum.TextTruncate.AtEnd; valLbl.Parent = card
                        local statsLbl = Instance.new("TextLabel")
                        statsLbl.Size = UDim2.new(1, -114, 0, 14); statsLbl.Position = UDim2.new(0, 108, 0, 24)
                        statsLbl.BackgroundTransparency = 1
                        local rangeStr = (rangeVal ~= "" and rangeVal ~= "[N/A]") and (" | Range: " .. rangeVal) or ""
                        statsLbl.Text = string.format("Demand: %s | Rarity: %s | Stab: %s%s", demand, rarity, stability, rangeStr)
                        statsLbl.TextColor3 = LINORIA.DimFontColor; statsLbl.Font = LINORIA.Font; statsLbl.TextSize = 11
                        statsLbl.TextXAlignment = Enum.TextXAlignment.Left; statsLbl.Parent = card
                        local extraLbl = Instance.new("TextLabel")
                        extraLbl.Size = UDim2.new(1, -114, 0, 14); extraLbl.Position = UDim2.new(0, 108, 0, 40)
                        extraLbl.BackgroundTransparency = 1; extraLbl.Font = LINORIA.Font; extraLbl.TextSize = 10
                        extraLbl.TextXAlignment = Enum.TextXAlignment.Left; extraLbl.TextTruncate = Enum.TextTruncate.AtEnd; extraLbl.Parent = card
                        if isSet then
                            extraLbl.Text = extra ~= "" and extra or "Сет (отдельного ID в игре не существует)"
                            extraLbl.TextColor3 = LINORIA.DimFontColor
                        elseif entry then
                            local suffix = (extra ~= "") and (" | " .. extra) or " (клик -> версии)"
                            extraLbl.Text = string.format("%s | Key: %s%s", origStr, tostring(entry.Key), suffix)
                            extraLbl.TextColor3 = COL_LINK
                        else
                            extraLbl.Text = extra ~= "" and (extra .. " | Клик -> поиск версий") or "Клик -> поиск версий в игре"
                            extraLbl.TextColor3 = LINORIA.DimFontColor
                        end
                        local cd = {
                            yPos = currentY, height = 62, cardFrame = card, loaded = false, queued = false,
                            pngIcon = pngIcon, pngLabel = pngLbl, pngPath = imgPath,
                            idIcon = (not isSet) and rbxIcon or nil, idLabel = (not isSet) and rbxLbl or nil,
                            extraLabel = extraLbl, rawExtra = extra, candidates = cands, entry = entry,
                            wantType = wType, isChroma = wantChroma, isSet = isSet, isGameTab = false
                        }
                        table.insert(lazyCards, cd)
                        if currentY <= 550 then triggerCardLoad(cd, curToken) end
                        currentY += 66; batch += 1
                        if batch % 40 == 0 then task.wait() end
                    end
                end
            end
        end
        task.delay(0.1, updateVisibleCards)
    end)
end

local function fetchAll(forceResetAssets)
    if isFetching then return end
    isFetching = true
    if forceResetAssets then matchedEntriesCache = {}; pngAssetCache = {}; pngBytesCache = {} end
    local ts = tostring(os.time())
    statusLabel.Text = "Статус: Сканирую Database и память игры..."
    collectAllGameAssets(forceResetAssets)
    statusLabel.Text = "Статус: Загрузка базы цен data.json..."
    local successJson = false
    for attempt = 1, 3 do
        local okJson, rawJson = safeHttpGet(JSON_URL .. "?t=" .. ts .. "_" .. tostring(attempt))
        if okJson and rawJson and #rawJson > 50 then
            local decOk, parsed = pcall(function() return HttpService:JSONDecode(rawJson) end)
            if decOk and type(parsed) == "table" and #parsed > 0 then
                itemsData = parsed
                statusLabel.Text = string.format("Статус: Цены (%d) + Database (%d)", #itemsData, #AssetsDB.All)
                renderItems(); successJson = true; break
            end
        end
        task.wait(0.4)
    end
    if not successJson then
        statusLabel.Text = string.format("Статус: Ошибка сети data.json (Database: %d шт.)", #AssetsDB.All)
        if #AssetsDB.All > 0 then renderItems() end
    end
    isFetching = false
end
refreshBtn.MouseButton1Click:Connect(function() isFetching = false; task.spawn(function() fetchAll(true) end) end)

task.spawn(function()
    local lastAutoHour = -1
    while screenGui and screenGui.Parent do
        local now = os.time()
        local utc = os.date("!*t", now)
        local targetMin = 18
        local secsLeft = (utc.min < targetMin) and ((targetMin - utc.min) * 60 - utc.sec) or ((60 - utc.min + targetMin) * 60 - utc.sec)
        timerLabel.Text = string.format("Обн: %02d:%02d", math.floor(secsLeft / 60), secsLeft % 60)
        if utc.min == targetMin and utc.sec <= 2 and lastAutoHour ~= utc.hour then
            lastAutoHour = utc.hour; fetchAll(false)
        end
        task.wait(1)
    end
end)

local subGroups = { { id="all", label="Все ассеты" }, { id="weapons", label="Оружия" }, { id="pets", label="Петы" }, { id="other", label="Прочее" } }
for _, sg in ipairs(subGroups) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1 / #subGroups, 0, 1, 0)
    b.BackgroundColor3 = sg.id == "all" and LINORIA.SectionColor or LINORIA.MainColor
    b.BorderSizePixel = 1; b.BorderColor3 = LINORIA.OutlineColor; b.Text = sg.label
    b.TextColor3 = sg.id == "all" and LINORIA.FontColor or LINORIA.DimFontColor
    b.Font = LINORIA.Font; b.TextSize = 11; b.Parent = subFilterBar
    b.MouseButton1Click:Connect(function()
        selectedGameSubGroup = sg.id
        for _, x in ipairs(subFilterBar:GetChildren()) do
            if x:IsA("TextButton") then
                local a = (x == b)
                x.BackgroundColor3 = a and LINORIA.SectionColor or LINORIA.MainColor
                x.TextColor3 = a and LINORIA.FontColor or LINORIA.DimFontColor
            end
        end
        renderItems()
    end)
end

local categoriesList = {"all","game_ids","godlies","ancients","chromas","sets","vintages","uniques","evos","legendaries","rares","uncommons","commons","pets","misc"}
for _, cn in ipairs(categoriesList) do
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, cn == "game_ids" and 105 or 82, 1, 0)
    b.BackgroundColor3 = cn == "all" and LINORIA.SectionColor or LINORIA.MainColor
    b.BorderSizePixel = 1; b.BorderColor3 = LINORIA.OutlineColor
    b.Text = cn == "all" and "Все" or (cn == "game_ids" and "Ассеты игры" or cn)
    b.TextColor3 = cn == "all" and LINORIA.FontColor or (cn == "game_ids" and COL_VAL or LINORIA.DimFontColor)
    b.Font = LINORIA.Font; b.TextSize = 12; b.Parent = catScroll
    local acc = Instance.new("Frame")
    acc.Name = "TabAccent"; acc.Size = UDim2.new(1, 0, 0, 2)
    acc.BackgroundColor3 = LINORIA.AccentColor; acc.BorderSizePixel = 0
    acc.Visible = (cn == "all"); acc.Parent = b
    b.MouseButton1Click:Connect(function()
        selectedCategory = cn
        for _, x in ipairs(catScroll:GetChildren()) do
            if x:IsA("TextButton") then
                local a = (x == b)
                x.BackgroundColor3 = a and LINORIA.SectionColor or LINORIA.MainColor
                x.TextColor3 = a and LINORIA.FontColor or (x.Text == "Ассеты игры" and COL_VAL or LINORIA.DimFontColor)
                local xa = x:FindFirstChild("TabAccent")
                if xa and xa:IsA("Frame") then
                    xa.Visible = a
                end
            end
        end
        renderItems()
    end)
end

local searchSeq = 0
searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    searchSeq += 1
    local curSeq = searchSeq
    task.delay(0.15, function() if curSeq == searchSeq then renderItems() end end)
end)

modeBtn.MouseButton1Click:Connect(function()
    LOAD_MODE = (LOAD_MODE == "auto") and "orig" or "auto"
    modeBtn.Text = (LOAD_MODE == "auto") and "Режим: АВТО" or "Режим: ОРИГ"
    modeBtn.TextColor3 = (LOAD_MODE == "auto") and LINORIA.AccentColor or COL_VAL
    resolvedAssetCache = {}
    for _, it in ipairs(AssetsDB.All) do it.ResolvedUrl = nil; it.ResolvedTag = nil end
    renderItems()
end)

task.defer(function() fetchAll(false) end)
