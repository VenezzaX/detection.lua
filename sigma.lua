if _G.ChatHub_Reloading then return end

if _G.ChatHub_Loaded or _G.ChatHub_Running or _G.ChatHub_Cleanup then
    _G.ChatHub_Reloading = true
    pcall(function()
        if _G.ChatHub_Cleanup then
            _G.ChatHub_Cleanup()
        end
    end)
    pcall(function()
        local CoreGui = game:GetService("CoreGui")
        local Players = game:GetService("Players")
        local lp = Players.LocalPlayer
        local old = CoreGui:FindFirstChild("ChatRoom") or (lp and lp:FindFirstChild("PlayerGui") and lp.PlayerGui:FindFirstChild("ChatRoom"))
        if old then old:Destroy() end
        local oldHud = CoreGui:FindFirstChild("SpectateHud") or (lp and lp:FindFirstChild("PlayerGui") and lp.PlayerGui:FindFirstChild("SpectateHud"))
        if oldHud then oldHud:Destroy() end
    end)
    _G.ChatHub_Loaded = nil
    _G.ChatHub_Running = nil
    _G.ChatHub_Reloading = nil
    print("[ChatHub] Existing session detected. Cleaned up and reloading...")
end

_G.ChatHub_Running = true

local request = (http and http.request) or http_request or (syn and (syn.request or syn.request))
if not request then
    warn("Your executor does not support HTTP requests.")
    return
end

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local TeleportService = game:GetService("TeleportService")
local MarketplaceService = game:GetService("MarketplaceService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local LocalPlayer = Players.LocalPlayer

local HubTheme = nil

local SUPABASE_URL = "https://nlavwcbdqcmoqmojraeu.supabase.co"
local SUPABASE_KEY = "sb_publishable__HC4Z5_wV2Daf8o-mgt89Q_z_JH2cif"

--------------------------------------------------------------------------------
-- BETTER FILTER CONFIGURATION
-- You can set _G.BETTER_FILTER_URL or edit this URL to host Betterfilter.lua
-- in ANY separate repository (e.g. secondary GitHub repo, Gist, Pastebin).
--------------------------------------------------------------------------------
local BETTER_FILTER_URL = _G.BETTER_FILTER_URL or "https://raw.githubusercontent.com/MizunoSync/WASOR/main/Betterfilter.lua"
local BETTER_FILTER_CACHE_FILE = "Betterfilter.lua"

local KEY_FILENAME = "admin_key.txt"
local function loadLocalAdminKey()
    if isfile and readfile and isfile(KEY_FILENAME) then
        local raw = readfile(KEY_FILENAME)
        if raw then return string.match(raw, "^%s*(.-)%s*$") or "" end
    end
    return ""
end
local ADMIN_KEY = loadLocalAdminKey()

local JobId = game.JobId
local PlaceId = game.PlaceId
local Username = LocalPlayer.Name
local UserId = LocalPlayer.UserId
local IsAdmin = false
local IsSubAdmin = false
local SelectedTarget = "none"

local handledCommands = {}
local lastChatTime = 0
local lastTeleportTime = 0
local running = true
local currentTab = "users"
local soundEnabled = true
local searchQuery = ""
local historyFilter = "ALL"
local currentHistorySubTab = "log"
local cachedUsersData = {}
local cachedAdminPool = {}
local cachedUserIds = {}
local cachedUserExecutors = {}
local cachedHistoryData = {}
local userExecutorsHistory = {}
local lastRenderedChatSignature = ""
local pendingChatRedraw = false
local cachedLastMessages = {}
local lastUsersSignature = ""
local pendingUsersRedraw = false
local pendingHistoryRedraw = false
local pendingOfflineUsers = {}
local renderedOfflineIndex = 0
local isRenderingOfflineBatch = false
local OFFLINE_CHUNK_SIZE = 25

local spectatingPlayer = nil
local originalCameraSubject = nil
local lastChatCount = 0
local lastLoggedExecutor = ""
local lastLoggedGame = ""
local lastHistoryFetch = 0

_G.CurrentTpTarget = "none"
_G.CurrentActiveEffect = "none"

local gameName = "Roblox Game"
task.spawn(function()
    pcall(function()
        local info = MarketplaceService:GetProductInfo(PlaceId)
        if info and info.Name then gameName = info.Name end
    end)
end)

local CUI = {
    BAO_URL = "https://media.discordapp.net/stickers/1499067663496777729.png",
    BAO_PATHS = { "WASOR_Assets/bao_sticker.png", "WASOR-main/WASOR_Assets/bao_sticker.png", "WASOR/WASOR_Assets/bao_sticker.png" },
    CARBON_URL = "https://i.imgur.com/y7SdbnI.png",
    CARBON_PATHS = { "WASOR/WASOR_Assets/carbon_bg.png", "WASOR-main/WASOR_Assets/carbon_bg.png", "WASOR_Assets/carbon_bg.png" },
    ICONS = {
        chat = "rbxassetid://7733993369",
        users = "rbxassetid://7743876054",
        globe = "rbxassetid://7733954760",
        clock = "rbxassetid://7733734848",
        sliders = "rbxassetid://7734058803",
        search = "rbxassetid://7734052925",
        trash = "rbxassetid://7743873772",
    },
    cache = {},
    scrollBars = {},
    carbonTargets = {},
    KNOWN_EXECUTORS = {
        { pattern = "potassium", official = "Potassium" },
        { pattern = "volt", official = "Volt" },
        { pattern = "wave", official = "Wave" },
        { pattern = "synapse", official = "SynapseZ" },
        { pattern = "solara", official = "Solara" },
        { pattern = "lucid", official = "Lucid" },
        { pattern = "lynx", official = "Lynx" },
        { pattern = "real", official = "Real" },
        { pattern = "madium", official = "Madium" },
        { pattern = "atomic", official = "Atomic" },
        { pattern = "isaeva", official = "Isaeva" },
        { pattern = "volcano", official = "Volcano" },
        { pattern = "athena", official = "Athena" },
        { pattern = "velocity", official = "Velocity" },
        { pattern = "sirhurt", official = "SirHurt" },
        { pattern = "xeno", official = "Xeno" },
        { pattern = "delta", official = "Delta" },
        { pattern = "codex", official = "Codex" },
        { pattern = "celery", official = "Celery" },
        { pattern = "fluxus", official = "Fluxus" },
        { pattern = "krnl", official = "KRNL" },
        { pattern = "electron", official = "Electron" },
        { pattern = "wearedevs", official = "WeAreDevs" },
        { pattern = "wrd", official = "WeAreDevs" }
    }
}

local function sanitizeExecutor(rawName, fallback)
    fallback = fallback or "Exec"
    if not rawName or type(rawName) ~= "string" or rawName == "" then
        return fallback
    end

    local low = string.lower(rawName)
    for _, item in ipairs(CUI.KNOWN_EXECUTORS) do
        if string.find(low, item.pattern, 1, true) then
            return item.official
        end
    end

    return fallback
end

local function trackUserExecutor(uname, execName)
    execName = sanitizeExecutor(execName)
    if not uname or uname == "" or not execName or execName == "" then return end
    if not userExecutorsHistory[uname] then
        userExecutorsHistory[uname] = {}
    end
    userExecutorsHistory[uname][execName] = (userExecutorsHistory[uname][execName] or 0) + 1
end

local function getUserExecutorsList(uname)
    local list = {}
    if userExecutorsHistory[uname] then
        for ex, cnt in pairs(userExecutorsHistory[uname]) do
            table.insert(list, { name = ex, count = cnt })
        end
        table.sort(list, function(a, b) return a.count > b.count end)
    end
    return list
end

local historySaveFile = "chatroom_exec_history.json"
local function loadLocalExecHistory()
    pcall(function()
        if isfile and readfile and isfile(historySaveFile) then
            local data = HttpService:JSONDecode(readfile(historySaveFile))
            if type(data) == "table" then
                for u, map in pairs(data) do
                    if type(map) == "table" then
                        userExecutorsHistory[u] = userExecutorsHistory[u] or {}
                        for ex, cnt in pairs(map) do
                            userExecutorsHistory[u][ex] = tonumber(cnt) or 1
                        end
                    end
                end
            end
        end
    end)
end

local function saveLocalExecHistory()
    pcall(function()
        if writefile then
            writefile(historySaveFile, HttpService:JSONEncode(userExecutorsHistory))
        end
    end)
end

local function getExecutor()
    local raw = nil
    if type(identifyexecutor) == "function" then
        local ok, res = pcall(identifyexecutor)
        if ok and res and type(res) == "string" and res ~= "" then
            raw = res
        end
    end
    if not raw and type(getexecutorname) == "function" then
        local ok, res = pcall(getexecutorname)
        if ok and res and type(res) == "string" and res ~= "" then
            raw = res
        end
    end
    if not raw and type(whoname) == "function" then
        local ok, res = pcall(whoname)
        if ok and res and type(res) == "string" and res ~= "" then
            raw = res
        end
    end

    -- 1. If raw identity contains a known official executor, extract ONLY the real official name
    -- (stripping any custom hub tampering like "ToxHub | Potassium" -> "Potassium")
    if raw and type(raw) == "string" then
        local low = string.lower(raw)
        for _, item in ipairs(CUI.KNOWN_EXECUTORS) do
            if string.find(low, item.pattern, 1, true) then
                return item.official
            end
        end
    end

    -- 2. Fallback to direct environment global verification
    local genv = (type(getgenv) == "function" and getgenv()) or _G
    if genv.volt or genv.VOLT or genv.Volt then return "Volt"
    elseif genv.potassium or genv.POTASSIUM or genv.Potassium then return "Potassium"
    elseif genv.wave or genv.WAVE or genv.Wave then return "Wave"
    elseif genv.SynapseZ or genv.synapsez or genv.Synapse_Z or genv.syn_z then return "SynapseZ"
    elseif genv.lucid or genv.LUCID or genv.Lucid then return "Lucid"
    elseif genv.lynx or genv.LYNX or genv.Lynx then return "Lynx"
    elseif genv.real or genv.REAL or genv.Real then return "Real"
    elseif genv.madium or genv.MADIUM or genv.Madium then return "Madium"
    elseif genv.atomic or genv.ATOMIC or genv.Atomic then return "Atomic"
    elseif genv.isaeva or genv.ISAEVA or genv.Isaeva then return "Isaeva"
    elseif genv.volcano or genv.VOLCANO or genv.Volcano then return "Volcano"
    elseif genv.athena or genv.ATHENA or genv.Athena then return "Athena"
    elseif genv.velocity or genv.VELOCITY or genv.Velocity then return "Velocity"
    elseif genv.SIRHURT_V4 or genv.sirhurt or genv.SirHurt then return "SirHurt"
    elseif genv.xeno or genv.XENO or genv.Xeno then return "Xeno"
    elseif genv.solara or genv.SOLARA or genv.Solara then return "Solara"
    elseif genv.delta or genv.DELTA then return "Delta"
    elseif genv.codex or genv.CODEX then return "Codex"
    elseif genv.celery or genv.CELERY then return "Celery"
    elseif genv.fluxus or genv.FLUXUS then return "Fluxus"
    end

    return "Potassium"
end
local myExecutor = getExecutor()
loadLocalExecHistory()
trackUserExecutor(Username, myExecutor)
saveLocalExecHistory()

local function getExecutorBadgeColor(execName)
    local low = string.lower(tostring(execName or ""))
    local greenCol = (HubTheme and HubTheme.green) or Color3.fromRGB(46, 204, 113)
    local accentCol = (HubTheme and HubTheme.accent) or Color3.fromRGB(218, 38, 38)

    if string.find(low, "potassium") then
        return greenCol
    elseif string.find(low, "volt") then
        return Color3.fromRGB(250, 204, 21)
    elseif string.find(low, "wave") then
        return Color3.fromRGB(14, 165, 233)
    elseif string.find(low, "synapse") then
        return Color3.fromRGB(249, 115, 22)
    elseif string.find(low, "solara") then
        return Color3.fromRGB(251, 191, 36)
    elseif string.find(low, "lucid") then
        return Color3.fromRGB(168, 85, 247)
    elseif string.find(low, "lynx") then
        return Color3.fromRGB(59, 130, 246)
    elseif string.find(low, "real") then
        return Color3.fromRGB(16, 185, 129)
    elseif string.find(low, "madium") then
        return Color3.fromRGB(236, 72, 153)
    elseif string.find(low, "atomic") then
        return Color3.fromRGB(132, 204, 22)
    elseif string.find(low, "isaeva") then
        return Color3.fromRGB(217, 70, 239)
    elseif string.find(low, "volcano") then
        return Color3.fromRGB(239, 68, 68)
    elseif string.find(low, "athena") then
        return Color3.fromRGB(6, 182, 212)
    elseif string.find(low, "velocity") then
        return Color3.fromRGB(245, 158, 11)
    elseif string.find(low, "sirhurt") then
        return Color3.fromRGB(190, 18, 60)
    elseif string.find(low, "xeno") then
        return Color3.fromRGB(147, 51, 234)
    elseif string.find(low, "delta") then
        return Color3.fromRGB(168, 85, 247)
    elseif string.find(low, "codex") then
        return Color3.fromRGB(236, 72, 153)
    elseif string.find(low, "celery") then
        return Color3.fromRGB(16, 185, 129)
    elseif string.find(low, "fluxus") then
        return Color3.fromRGB(6, 182, 212)
    elseif string.find(low, "wrd") or string.find(low, "wearedevs") then
        return Color3.fromRGB(239, 68, 68)
    end
    return Color3.fromRGB(110, 115, 125)
end


function CUI.getAsset(cacheKey, url, localPaths)
    if CUI.cache[cacheKey] then return CUI.cache[cacheKey] end
    local customAssetFn = getcustomasset or getsynasset or (syn and syn.cache_replace)
    if not customAssetFn then return nil end

    pcall(function()
        if makefolder and isfolder and not isfolder("WASOR_Assets") then
            makefolder("WASOR_Assets")
        end
    end)

    if isfile and type(localPaths) == "table" then
        for _, p in ipairs(localPaths) do
            if isfile(p) then
                local ok, asset = pcall(customAssetFn, p)
                if ok and asset then
                    CUI.cache[cacheKey] = asset
                    return asset
                end
            end
        end
    end

    local req = (syn and syn.request) or (http and http.request) or http_request or request
    local data = nil
    if req then
        local ok, res = pcall(req, { Url = url, Method = "GET", Headers = { ["User-Agent"] = "Mozilla/5.0" } })
        if ok and res and (res.StatusCode == 200 or res.Status == 200) and res.Body then
            data = res.Body
        end
    end
    if (not data or #data < 100) and game.HttpGet then
        local ok, res = pcall(function() return game:HttpGet(url) end)
        if ok and type(res) == "string" and #res > 100 then
            data = res
        end
    end

    if data and #data > 100 and writefile and type(localPaths) == "table" then
        local savePath = localPaths[#localPaths]
        pcall(writefile, savePath, data)
        if not isfile or isfile(savePath) then
            local ok, asset = pcall(customAssetFn, savePath)
            if ok and asset then
                CUI.cache[cacheKey] = asset
                return asset
            end
        end
    end

    return nil
end

local function getBaoStickerAsset()
    return CUI.getAsset("bao", CUI.BAO_URL, CUI.BAO_PATHS)
end

task.spawn(function()
    pcall(getBaoStickerAsset)
    pcall(CUI.getAsset, "carbon_bg", CUI.CARBON_URL, CUI.CARBON_PATHS)
end)

local function cleanUrlDecode(str)
    str = string.gsub(str, "+", " ")
    str = string.gsub(str, "%%(%x%x)", function(hex)
        local n = tonumber(hex, 16)
        if n then
            return string.char(n)
        end
        return hex
    end)
    return str
end

local function parseIsoToUnix(isoStr)
    if not isoStr or type(isoStr) ~= "string" then return 0 end
    local year, month, day, hour, min, sec = isoStr:match("(%d+)-(%d+)-(%d+)[T ](%d+):(%d+):(%d+)")
    if year then
        return os.time({
            year = tonumber(year),
            month = tonumber(month),
            day = tonumber(day),
            hour = tonumber(hour),
            min = tonumber(min),
            sec = tonumber(sec)
        })
    end
    return 0
end

local function formatIsoToTime(isoStr)
    if not isoStr or type(isoStr) ~= "string" then return "" end
    local unix = parseIsoToUnix(isoStr)
    if unix > 0 then
        local d = os.date("*t", unix)
        return string.format("%02d:%02d", d.hour, d.min)
    end
    local hour, min = isoStr:match("[T ](%d+):(%d+)")
    if hour and min then return hour .. ":" .. min end
    return ""
end

local function isUserOnline(isoStr)
    local userTime = parseIsoToUnix(isoStr)
    if userTime == 0 then return false end
    local nowUtc = os.time(os.date("!*t"))
    return math.abs(nowUtc - userTime) <= 45
end

local deletedMessageIds = {}

local FilterWords = {
    "preto imundo", "preto fedorento", "negro imundo", "filho de macaco", "volta pra senzala", "macaco imundo",
    "filho da puta", "filha da puta", "filhos da puta", "filhas da puta", "filhodaputa", "filhadaputa",
    "vai tomar no seu cu", "vai tomar no cu", "tomar no seu cu", "tomar no cu", "vai se foder", "vai se fuder", "pau no cu",
    "motherfucker", "dickhead",
    "nigger", "niggers", "nigga", "niggas", "n1gger", "n1gga",
    "macaco", "macacos", "macaca", "macacas", "crioulo", "crioula", "crioulos",
    "chink", "gook", "kike", "wetback", "faggot", "faggots", "fag",
    "arrombado", "arrombada", "arrombados", "arrombadas",
    "desgraçado", "desgracado", "desgraçada", "desgracada",
    "vagabundo", "vagabunda", "vagabundos", "vagabundas",
    "vadia", "vadias", "piranha", "piranhas",
    "retardado", "retardada", "retarded", "retard",
    "buceta", "bucetas", "boceta",
    "caralho", "caralhos", "cacete",
    "viadinho", "viadão", "viadao", "traveco", "boiola", "viado", "bicha",
    "puta", "putas", "putaria",
    "merda", "merdas", "bosta", "bostas",
    "cuzão", "cuzao",
    "asshole", "bitch", "bitches", "fucking", "fucker", "fuck", "cunt", "stfu",
    "fdp", "vtnc", "vsf", "tmnc"
}

table.sort(FilterWords, function(a, b)
    return #a > #b
end)

--------------------------------------------------------------------------------
-- BETTER FILTER INTEGRATION (MODULAR / SEPARATE REPO SUPPORT)
--------------------------------------------------------------------------------
local BetterFilter = nil

local function loadBetterFilter()
    if BetterFilter and type(BetterFilter.Censor) == "function" then
        return BetterFilter
    end
    if _G.BetterFilter and type(_G.BetterFilter.Censor) == "function" then
        BetterFilter = _G.BetterFilter
        return BetterFilter
    end

    local function runFilterScript(src)
        if not src or type(src) ~= "string" or #src < 10 then return nil end
        local fn = loadstring(src)
        if fn then
            local ok, res = pcall(fn)
            if ok and type(res) == "table" and type(res.Censor) == "function" then
                return res
            elseif ok and _G.BetterFilter and type(_G.BetterFilter.Censor) == "function" then
                return _G.BetterFilter
            end
        end
        return nil
    end

    -- 1. Check local files in executor workspace
    local localCandidates = {
        BETTER_FILTER_CACHE_FILE,
        "WASOR/Betterfilter.lua",
        "CompatibleScripts/Betterfilter.lua"
    }
    for _, path in ipairs(localCandidates) do
        if isfile and readfile and isfile(path) then
            local fileContent = nil
            pcall(function() fileContent = readfile(path) end)
            local filterObj = runFilterScript(fileContent)
            if filterObj then
                BetterFilter = filterObj
                _G.BetterFilter = filterObj
                return BetterFilter
            end
        end
    end

    -- 2. Fetch from remote repository URL (GitHub raw, Gist, etc.)
    local fetchedCode = nil
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if req and type(BETTER_FILTER_URL) == "string" and BETTER_FILTER_URL ~= "" then
        pcall(function()
            local resp = req({
                Url = BETTER_FILTER_URL,
                Method = "GET",
                Headers = { ["Cache-Control"] = "no-cache" }
            })
            if resp and (resp.StatusCode == 200 or resp.Status == 200) and resp.Body then
                fetchedCode = resp.Body
            end
        end)
    end

    if not fetchedCode and game and game.HttpGet and type(BETTER_FILTER_URL) == "string" and BETTER_FILTER_URL ~= "" then
        pcall(function()
            fetchedCode = game:HttpGet(BETTER_FILTER_URL)
        end)
    end

    if fetchedCode then
        local filterObj = runFilterScript(fetchedCode)
        if filterObj then
            BetterFilter = filterObj
            _G.BetterFilter = filterObj
            if writefile then
                pcall(writefile, BETTER_FILTER_CACHE_FILE, fetchedCode)
            end
            return BetterFilter
        end
    end

    return nil
end

task.spawn(function()
    loadBetterFilter()
end)

local function filterProfanityAndSlurs(text)
    if not text or type(text) ~= "string" then return "" end

    if BetterFilter and type(BetterFilter.Censor) == "function" then
        local ok, censored = pcall(BetterFilter.Censor, text)
        if ok and censored then
            return censored
        end
    elseif _G.BetterFilter and type(_G.BetterFilter.Censor) == "function" then
        BetterFilter = _G.BetterFilter
        local ok, censored = pcall(BetterFilter.Censor, text)
        if ok and censored then
            return censored
        end
    end

    local filtered = text
    for _, pattern in ipairs(FilterWords) do
        local pLen = #pattern
        local low = string.lower(filtered)
        local sIdx, eIdx = string.find(low, pattern, 1, true)
        local safety = 0
        while sIdx and safety < 25 do
            safety = safety + 1
            local stars = string.rep("*", pLen)
            filtered = string.sub(filtered, 1, sIdx - 1) .. stars .. string.sub(filtered, eIdx + 1)
            low = string.lower(filtered)
            sIdx, eIdx = string.find(low, pattern, 1, true)
        end
    end
    return filtered
end

local function sanitizeText(text)
    local clean = string.gsub(tostring(text or ""), "<[^>]*>", "")
    clean = filterProfanityAndSlurs(clean)
    if #clean > 1000 then clean = string.sub(clean, 1, 1000) end
    return clean
end

local function copyToClipboard(str)
    local fn = setclipboard or toclipboard or (Clipboard and Clipboard.set) or (syn and syn.write_clipboard)
    if fn then
        pcall(fn, tostring(str))
        return true
    end
    return false
end

local function playSound(soundId, volume)
    if not soundEnabled then return end
    task.spawn(function()
        pcall(function()
            local s = Instance.new("Sound")
            s.SoundId = soundId
            s.Volume = volume or 0.4
            s.Parent = SoundService
            s:Play()
            s.Ended:Connect(function() s:Destroy() end)
            task.delay(3, function() if s and s.Parent then s:Destroy() end end)
        end)
    end)
end

local function getAvatarThumb(uid, uname)
    local numId = tonumber(uid)
    if numId and numId > 0 then
        return "rbxthumb://type=AvatarHeadShot&id=" .. numId .. "&w=150&h=150"
    end
    if uname then
        if cachedUserIds[uname] and tonumber(cachedUserIds[uname]) and tonumber(cachedUserIds[uname]) > 0 then
            return "rbxthumb://type=AvatarHeadShot&id=" .. cachedUserIds[uname] .. "&w=150&h=150"
        end
        local p = Players:FindFirstChild(uname)
        if p and p.UserId > 0 then
            cachedUserIds[uname] = p.UserId
            return "rbxthumb://type=AvatarHeadShot&id=" .. p.UserId .. "&w=150&h=150"
        end
    end
    return "rbxthumb://type=AvatarHeadShot&id=1&w=150&h=150"
end

local function runLocalExplosionEffect(targetName)
    local targetPlayer = Players:FindFirstChild(targetName)
    if targetPlayer and targetPlayer.Character and targetPlayer.Character:FindFirstChild("HumanoidRootPart") then
        local char = targetPlayer.Character
        local exp = Instance.new("Explosion")
        exp.Position = char.HumanoidRootPart.Position
        exp.BlastRadius = 0
        exp.BlastPressure = 0
        exp.Parent = workspace
        if char:FindFirstChild("Humanoid") then char.Humanoid.Health = 0 end
        char:BreakJoints()
        for _, part in ipairs(char:GetChildren()) do
            if part:IsA("BasePart") then
                part.Velocity = Vector3.new(math.random(-100, 100), math.random(80, 150), math.random(-100, 100))
            end
        end
    end
end

local function teleportToPlayerInServer(targetPlayer)
    if not targetPlayer or not targetPlayer.Character then return false end
    local targetHrp = targetPlayer.Character:FindFirstChild("HumanoidRootPart")
    local myChar = LocalPlayer.Character
    local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
    if targetHrp and myHrp then
        if myHum then myHum.Sit = false end
        myHrp.CFrame = targetHrp.CFrame + Vector3.new(0, 3, 2)
        myHrp.AssemblyLinearVelocity = Vector3.zero
        return true
    end
    return false
end

local Camera = workspace.CurrentCamera
local function spectatePlayer(targetPlayer)
    if not targetPlayer or not targetPlayer.Character then return false end
    local hum = targetPlayer.Character:FindFirstChildOfClass("Humanoid")
    if hum then
        if not spectatingPlayer then
            originalCameraSubject = Camera.CameraSubject
        end
        spectatingPlayer = targetPlayer
        Camera.CameraSubject = hum
        return true
    end
    return false
end

local function stopSpectate()
    if spectatingPlayer then
        spectatingPlayer = nil
        local myChar = LocalPlayer.Character
        local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
        Camera.CameraSubject = myHum or originalCameraSubject or Camera.CameraSubject
    end
end


do
    local VH = _G.VoidHub or (getgenv and getgenv().VoidHub) or (shared and shared.VoidHub)
    local isClassic = false
    if VH and VH.UI then
        if (VH.UI.themeColors and VH.UI.themeColors["Studio Classic"]) or (_G.WASOR_ScreenGui and _G.WASOR_ScreenGui:FindFirstChild("StudioTopRibbon")) then
            isClassic = true
        end
    end

    local wasorAccent1 = (VH and VH.State and VH.State.currentThemeColor)
        or (VH and VH.UI and VH.UI.themeColors and (VH.UI.themeColors["Red"] or VH.UI.themeColors["Galaxy"]))
        or Color3.fromRGB(218, 38, 38)
    local wasorAccent2 = (VH and VH.State and VH.State.currentThemeGradientColor) or wasorAccent1

    if isClassic then
        HubTheme = {
            isModern       = false,
            windowBg       = Color3.fromRGB(37, 37, 38),
            titleBg        = Color3.fromRGB(45, 45, 48),
            sidebarBg      = Color3.fromRGB(32, 32, 34),
            panelBg        = Color3.fromRGB(42, 42, 45),
            cardBg         = Color3.fromRGB(44, 44, 48),
            cardHover      = Color3.fromRGB(56, 56, 62),
            inputBg        = Color3.fromRGB(26, 26, 28),
            border         = Color3.fromRGB(20, 20, 22),
            borderSubtle   = Color3.fromRGB(55, 55, 58),
            text           = Color3.fromRGB(225, 225, 228),
            textMuted      = Color3.fromRGB(160, 160, 165),
            textDim        = Color3.fromRGB(115, 115, 120),
            accent         = wasorAccent1,
            accentGradient = wasorAccent2,
            accentHover    = Color3.fromRGB(28, 140, 224),
            green          = Color3.fromRGB(76, 175, 80),
            red            = Color3.fromRGB(215, 60, 60),
            yellow         = Color3.fromRGB(220, 170, 50),
            purple         = Color3.fromRGB(160, 120, 220),
            btnBg          = Color3.fromRGB(50, 50, 54),
            font           = Enum.Font.SourceSans,
            fontBold       = Enum.Font.SourceSansBold,
            fontSemibold   = Enum.Font.SourceSansSemibold,
            cornerRadius   = 0,
        }
    else
        HubTheme = {
            isModern       = true,
            windowBg       = Color3.fromRGB(7, 7, 10),
            titleBg        = Color3.fromRGB(10, 10, 14),
            sidebarBg      = Color3.fromRGB(7, 8, 12),
            panelBg        = Color3.fromRGB(10, 11, 16),
            cardBg         = Color3.fromRGB(15, 16, 22),
            cardHover      = Color3.fromRGB(24, 26, 36),
            inputBg        = Color3.fromRGB(9, 10, 14),
            border         = Color3.fromRGB(30, 32, 42),
            borderSubtle   = Color3.fromRGB(40, 42, 54),
            text           = Color3.fromRGB(240, 242, 248),
            textMuted      = Color3.fromRGB(160, 165, 178),
            textDim        = Color3.fromRGB(115, 120, 132),
            accent         = wasorAccent1,
            accentGradient = wasorAccent2,
            accentHover    = Color3.fromRGB(math.clamp(math.floor(wasorAccent1.R * 255 + 25), 0, 255), math.clamp(math.floor(wasorAccent1.G * 255 + 25), 0, 255), math.clamp(math.floor(wasorAccent1.B * 255 + 25), 0, 255)),
            green          = Color3.fromRGB(46, 204, 113),
            red            = Color3.fromRGB(218, 38, 38),
            yellow         = Color3.fromRGB(241, 196, 15),
            purple         = Color3.fromRGB(141, 47, 196),
            btnBg          = Color3.fromRGB(22, 24, 33),
            font           = Enum.Font.Gotham,
            fontBold       = Enum.Font.GothamBold,
            fontSemibold   = Enum.Font.GothamMedium,
            cornerRadius   = 6,
        }
    end
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "ChatRoom"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.DisplayOrder = 999
pcall(function()
    ScreenGui.Parent = CoreGui
end)
if not ScreenGui.Parent then
    ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

function CUI.applyOutline(obj)
    if not obj or (not obj:IsA("TextLabel") and not obj:IsA("TextButton")) then return end
    local S = _G.VoidHub and _G.VoidHub.State and _G.VoidHub.State.S
    local mode = (S and S.UITextOutlineMode) or "Black Outline"
    pcall(function()
        if mode == "None" or mode == "None (No Outline)" then
            obj.TextStrokeTransparency = 1
        elseif mode == "Match Theme" or mode == "Match Menu Theme" then
            obj.TextStrokeColor3 = (HubTheme and HubTheme.accent) or Color3.fromRGB(141, 47, 196)
            obj.TextStrokeTransparency = 0.42
        else
            obj.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            obj.TextStrokeTransparency = 0.28
        end
    end)
end

for _, d in ipairs(ScreenGui:GetDescendants()) do CUI.applyOutline(d) end
ScreenGui.DescendantAdded:Connect(CUI.applyOutline)

function CUI.styleScrollBar(sf, thickness)
    if not sf then return end
    local baseT = thickness or 4
    sf.ScrollBarThickness = 0
    sf.TopImage = "rbxasset://textures/ui/Scroll/scroll-top.png"
    sf.MidImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
    sf.BottomImage = "rbxasset://textures/ui/Scroll/scroll-bottom.png"
    sf.ScrollBarImageColor3 = (HubTheme and HubTheme.accent) or Color3.fromRGB(141, 47, 196)
    sf.ScrollBarImageTransparency = 1
    sf.ScrollingEnabled = false
    pcall(function() sf.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable end)

    local hovering = false
    local function syncBar()
        if not sf or not sf.Parent then return end
        local need = sf.AbsoluteCanvasSize.Y > (sf.AbsoluteWindowSize.Y + 4)
        sf.ScrollingEnabled = need
        sf.ScrollBarThickness = need and baseT or 0
        sf.ScrollBarImageTransparency = need and (hovering and 0.1 or 0.32) or 1
    end
    sf:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(syncBar)
    sf:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(syncBar)
    sf.MouseEnter:Connect(function() hovering = true; syncBar() end)
    sf.MouseLeave:Connect(function() hovering = false; syncBar() end)
    table.insert(CUI.scrollBars, sf)
    task.defer(syncBar)
end

function CUI.attachCarbon(parent, yOffset, zIndex, imgTrans)
    if not parent then return nil end
    local img = Instance.new("ImageLabel")
    img.Name = "CarbonBg"
    img.Size = UDim2.new(1, 0, 1, -(yOffset or 0))
    img.Position = UDim2.new(0, 0, 0, yOffset or 0)
    img.BackgroundTransparency = 1
    img.BorderSizePixel = 0
    img.ScaleType = Enum.ScaleType.Crop
    img.ImageColor3 = Color3.fromRGB(255, 255, 255)
    img.ImageTransparency = imgTrans or 0.04
    img.ZIndex = zIndex or 1
    img.Visible = false
    img.Parent = parent
    table.insert(CUI.carbonTargets, img)
    task.spawn(function()
        local asset = CUI.getAsset("carbon_bg", CUI.CARBON_URL, CUI.CARBON_PATHS)
        if asset and img and img.Parent then
            img.Image = asset
            local S = _G.VoidHub and _G.VoidHub.State and _G.VoidHub.State.S
            local isGlass = S and S.UITransparencyMode == "See-Through"
            img.Visible = (not S) or (S.PanelCarbonBg ~= false)
            img.ImageTransparency = isGlass and 0.24 or 0.03
        end
    end)
    return img
end

local SpectateHud = Instance.new("Frame")
SpectateHud.Name = "ChatRoomSpectateHud"
SpectateHud.Size = UDim2.new(0, 270, 0, 36)
SpectateHud.Position = UDim2.new(0.5, -135, 0, 15)
SpectateHud.BackgroundColor3 = HubTheme.titleBg
SpectateHud.BorderSizePixel = 0
SpectateHud.Visible = false
SpectateHud.Parent = ScreenGui
Instance.new("UICorner", SpectateHud).CornerRadius = UDim.new(0, 8)
do
    local s = Instance.new("UIStroke", SpectateHud)
    s.Color = HubTheme.accent
    s.Thickness = 1.5
end

local SpectateText = Instance.new("TextLabel")
SpectateText.Size = UDim2.new(1, -75, 1, 0)
SpectateText.Position = UDim2.new(0, 10, 0, 0)
SpectateText.BackgroundTransparency = 1
SpectateText.Text = "👁️ Spectating..."
SpectateText.TextColor3 = Color3.fromRGB(242, 243, 245)
SpectateText.Font = HubTheme.fontBold
SpectateText.TextSize = 12
SpectateText.TextXAlignment = Enum.TextXAlignment.Left
SpectateText.TextTruncate = Enum.TextTruncate.AtEnd
SpectateText.Parent = SpectateHud

local SpectateStopBtn = Instance.new("TextButton")
SpectateStopBtn.Size = UDim2.new(0, 60, 0, 24)
SpectateStopBtn.Position = UDim2.new(1, -68, 0, 6)
SpectateStopBtn.BackgroundColor3 = HubTheme.red
SpectateStopBtn.Text = "Stop X"
SpectateStopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
SpectateStopBtn.Font = HubTheme.fontBold
SpectateStopBtn.TextSize = 11
SpectateStopBtn.Parent = SpectateHud
Instance.new("UICorner", SpectateStopBtn).CornerRadius = UDim.new(0, 4)

local WindowFrame = Instance.new("Frame")
WindowFrame.Name = "MainWindow"
WindowFrame.Size = UDim2.new(0, 780, 0, 500)
WindowFrame.Position = UDim2.new(0.5, -390, 0.5, -250)
WindowFrame.BackgroundColor3 = HubTheme.windowBg
WindowFrame.BorderSizePixel = 0
WindowFrame.ClipsDescendants = true
WindowFrame.Active = true
WindowFrame.Parent = ScreenGui
Instance.new("UICorner", WindowFrame).CornerRadius = UDim.new(0, 6)
do
    local s = Instance.new("UIStroke", WindowFrame)
    s.Color = HubTheme.border
    s.Thickness = 1.2
end
CUI.attachCarbon(WindowFrame, 28, 1, 0.03)

do
    local animScale = Instance.new("UIScale")
    animScale.Name = "AnimScale"
    animScale.Scale = 0.88
    animScale.Parent = WindowFrame
    TweenService:Create(animScale, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {Scale = 1}):Play()
end

local ResizeHandle = Instance.new("TextButton")
ResizeHandle.Name = "ResizeHandle"
ResizeHandle.Size = UDim2.new(0, 14, 0, 14)
ResizeHandle.Position = UDim2.new(1, -15, 1, -15)
ResizeHandle.BackgroundTransparency = 1
ResizeHandle.AutoButtonColor = false
ResizeHandle.Text = ""
ResizeHandle.ZIndex = 60
ResizeHandle.Parent = WindowFrame
for _, pt in ipairs({ {3,3},{5,5},{7,7}, {10,4},{10,7},{10,10}, {7,10},{4,10} }) do
    local sq = Instance.new("Frame")
    sq.Name = "ResizeDot"
    sq.Size = UDim2.new(0, 2, 0, 2)
    sq.Position = UDim2.new(0, pt[1], 0, pt[2])
    sq.BackgroundColor3 = Color3.fromRGB(120, 125, 134)
    sq.BackgroundTransparency = 0.2
    sq.BorderSizePixel = 0
    sq.ZIndex = 61
    sq.Parent = ResizeHandle
end

local TitleBar = Instance.new("Frame")
TitleBar.Name = "TitleBar"
TitleBar.Size = UDim2.new(1, 0, 0, 28)
TitleBar.BackgroundColor3 = HubTheme.titleBg
TitleBar.BorderSizePixel = 0
TitleBar.ZIndex = 3
TitleBar.ClipsDescendants = false
TitleBar.Parent = WindowFrame
do
    local titleCorner = Instance.new("UICorner", TitleBar)
    titleCorner.CornerRadius = UDim.new(0, 6)
    local tg = Instance.new("UIGradient", TitleBar)
    tg.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(185, 190, 208))
    })
    tg.Rotation = 90

    local fillL = Instance.new("Frame")
    fillL.Name = "FillL"; fillL.Size = UDim2.new(0, 6, 0, 6); fillL.Position = UDim2.new(0, 0, 1, -6)
    fillL.BackgroundColor3 = HubTheme.titleBg; fillL.BorderSizePixel = 0; fillL.ZIndex = 1; fillL.Parent = TitleBar

    local fillR = Instance.new("Frame")
    fillR.Name = "FillR"; fillR.Size = UDim2.new(0, 6, 0, 6); fillR.Position = UDim2.new(1, -6, 1, -6)
    fillR.BackgroundColor3 = HubTheme.titleBg; fillR.BorderSizePixel = 0; fillR.ZIndex = 1; fillR.Parent = TitleBar
end

local OnlineCounterText = Instance.new("TextLabel")
do
    local icon = Instance.new("ImageLabel")
    icon.Size = UDim2.new(0, 14, 0, 14)
    icon.Position = UDim2.new(0, 10, 0.5, -7)
    icon.BackgroundTransparency = 1
    icon.Image = CUI.ICONS.chat
    icon.ScaleType = Enum.ScaleType.Fit
    icon.ImageColor3 = HubTheme.accent
    icon.ZIndex = 4
    icon.Parent = TitleBar

    local tt = Instance.new("TextLabel")
    tt.Size = UDim2.new(0, 210, 1, 0)
    tt.Position = UDim2.new(0, 30, 0, 0)
    tt.BackgroundTransparency = 1
    tt.Text = "WASOR Network Chat Hub v5.0"
    tt.TextColor3 = Color3.fromRGB(255, 255, 255)
    tt.Font = HubTheme.fontBold
    tt.TextSize = 11
    tt.TextXAlignment = Enum.TextXAlignment.Left
    tt.ZIndex = 4
    tt.Parent = TitleBar

    local pill = Instance.new("Frame")
    pill.Size = UDim2.new(0, 118, 0, 19)
    pill.Position = UDim2.new(0, 240, 0.5, -9.5)
    pill.BackgroundColor3 = Color3.fromRGB(16, 17, 24)
    pill.BackgroundTransparency = 0.2
    pill.BorderSizePixel = 0
    pill.ZIndex = 4
    pill.Parent = TitleBar
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)
    local ps = Instance.new("UIStroke", pill)
    ps.Color = Color3.fromRGB(36, 38, 48)
    ps.Thickness = 1

    OnlineCounterText.Size = UDim2.new(1, 0, 1, 0)
    OnlineCounterText.BackgroundTransparency = 1
    OnlineCounterText.Text = "● 0 Online"
    OnlineCounterText.TextColor3 = Color3.fromRGB(140, 245, 170)
    OnlineCounterText.Font = HubTheme.fontBold
    OnlineCounterText.TextSize = 10
    OnlineCounterText.ZIndex = 5
    OnlineCounterText.Parent = pill
end

local SoundBtn = Instance.new("TextButton")
local MinBtn = Instance.new("TextButton")
local CloseBtn = Instance.new("TextButton")
do
    local c = Instance.new("Frame")
    c.Size = UDim2.new(0, 85, 1, 0)
    c.Position = UDim2.new(1, -90, 0, 0)
    c.BackgroundTransparency = 1
    c.ZIndex = 3
    c.Parent = TitleBar

    SoundBtn.Size = UDim2.new(0, 22, 0, 22)
    SoundBtn.Position = UDim2.new(0, 0, 0.5, -11)
    SoundBtn.BackgroundTransparency = 1
    SoundBtn.Text = "🔊"
    SoundBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    SoundBtn.Font = HubTheme.fontBold
    SoundBtn.TextSize = 12
    SoundBtn.ZIndex = 4
    SoundBtn.Parent = c

    MinBtn.Size = UDim2.new(0, 22, 0, 22)
    MinBtn.Position = UDim2.new(0, 28, 0.5, -11)
    MinBtn.BackgroundTransparency = 1
    MinBtn.Text = "-"
    MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    MinBtn.Font = HubTheme.fontBold
    MinBtn.TextSize = 13
    MinBtn.ZIndex = 4
    MinBtn.Parent = c
    Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 4)

    MinBtn.MouseEnter:Connect(function()
        MinBtn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        MinBtn.BackgroundTransparency = 0.6
    end)
    MinBtn.MouseLeave:Connect(function()
        MinBtn.BackgroundTransparency = 1
    end)

    CloseBtn.Size = UDim2.new(0, 22, 0, 22)
    CloseBtn.Position = UDim2.new(0, 56, 0.5, -11)
    CloseBtn.BackgroundTransparency = 1
    CloseBtn.Text = "X"
    CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    CloseBtn.Font = HubTheme.fontBold
    CloseBtn.TextSize = 11
    CloseBtn.ZIndex = 4
    CloseBtn.Parent = c
    Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 4)

    CloseBtn.MouseEnter:Connect(function()
        CloseBtn.BackgroundColor3 = HubTheme.red
        CloseBtn.BackgroundTransparency = 0
    end)
    CloseBtn.MouseLeave:Connect(function()
        CloseBtn.BackgroundTransparency = 1
    end)
end

local BodyFrame = Instance.new("Frame")
BodyFrame.Name = "BodyFrame"
BodyFrame.Size = UDim2.new(1, 0, 1, -28)
BodyFrame.Position = UDim2.new(0, 0, 0, 28)
BodyFrame.BackgroundTransparency = 1
BodyFrame.ZIndex = 2
BodyFrame.Parent = WindowFrame

local ToastLabel = Instance.new("TextLabel")
ToastLabel.Name = "ToastLabel"
ToastLabel.Size = UDim2.new(0, 340, 0, 32)
ToastLabel.Position = UDim2.new(0.5, -170, 1, -44)
ToastLabel.BackgroundColor3 = HubTheme.windowBg
ToastLabel.BorderSizePixel = 0
ToastLabel.Text = ""
ToastLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
ToastLabel.Font = HubTheme.fontBold
ToastLabel.TextSize = 12
ToastLabel.Visible = false
ToastLabel.ZIndex = 100
ToastLabel.Parent = WindowFrame
Instance.new("UICorner", ToastLabel).CornerRadius = UDim.new(0, 6)
do
    local s = Instance.new("UIStroke", ToastLabel)
    s.Color = Color3.fromRGB(60, 63, 72)
    s.Thickness = 1
end

local function showToast(message, color)
    task.spawn(function()
        ToastLabel.Text = message
        ToastLabel.TextColor3 = color or Color3.fromRGB(255, 255, 255)
        ToastLabel.Visible = true
        ToastLabel.BackgroundTransparency = 0.15
        ToastLabel.TextTransparency = 0
        task.wait(2.2)
        for i = 0, 1, 0.2 do
            ToastLabel.BackgroundTransparency = 0.15 + (i * 0.85)
            ToastLabel.TextTransparency = i
            task.wait(0.03)
        end
        ToastLabel.Visible = false
    end)
end

local Sidebar = Instance.new("Frame")
Sidebar.Name = "Sidebar"
Sidebar.Size = UDim2.new(0, 205, 1, 0)
Sidebar.BackgroundColor3 = HubTheme.sidebarBg
Sidebar.BackgroundTransparency = 0.36
Sidebar.BorderSizePixel = 0
Sidebar.Parent = BodyFrame

do
    local sdiv = Instance.new("Frame")
    sdiv.Size = UDim2.new(0, 1, 1, 0)
    sdiv.Position = UDim2.new(1, -1, 0, 0)
    sdiv.BackgroundColor3 = HubTheme.border
    sdiv.BackgroundTransparency = 0.25
    sdiv.BorderSizePixel = 0
    sdiv.Parent = Sidebar

    local c = Instance.new("TextLabel")
    c.Size = UDim2.new(1, -24, 0, 18)
    c.Position = UDim2.new(0, 12, 0, 10)
    c.BackgroundTransparency = 1
    c.Text = "COMMUNITY"
    c.TextColor3 = Color3.fromRGB(130, 136, 150)
    c.Font = HubTheme.fontBold
    c.TextSize = 10
    c.TextXAlignment = Enum.TextXAlignment.Left
    c.Parent = Sidebar
end

function CUI.decorateTab(btn, yPos, iconId, text, isVisible)
    btn.Size = UDim2.new(1, -16, 0, 32)
    btn.Position = UDim2.new(0, 8, 0, yPos)
    btn.BackgroundColor3 = HubTheme.cardHover
    btn.BackgroundTransparency = 1
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Text = ""
    btn.Visible = (isVisible ~= false)
    btn.Parent = Sidebar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)

    local acc = Instance.new("Frame")
    acc.Name = "TabAccent"
    acc.Size = UDim2.new(0, 3, 0, 18)
    acc.Position = UDim2.new(0, 0, 0.5, -9)
    acc.BackgroundColor3 = HubTheme.accent
    acc.BorderSizePixel = 0
    acc.Visible = false
    acc.Parent = btn
    Instance.new("UICorner", acc).CornerRadius = UDim.new(1, 0)

    local ico = Instance.new("ImageLabel")
    ico.Name = "TabIcon"
    ico.Size = UDim2.new(0, 13, 0, 13)
    ico.Position = UDim2.new(0, 11, 0.5, -6.5)
    ico.BackgroundTransparency = 1
    ico.Image = iconId
    ico.ScaleType = Enum.ScaleType.Fit
    ico.ImageColor3 = Color3.fromRGB(148, 155, 168)
    ico.Parent = btn

    local lbl = Instance.new("TextLabel")
    lbl.Name = "TabLabel"
    lbl.Size = UDim2.new(1, -34, 1, 0)
    lbl.Position = UDim2.new(0, 30, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = Color3.fromRGB(148, 155, 168)
    lbl.Font = HubTheme.fontSemibold
    lbl.TextSize = 11.5
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextTruncate = Enum.TextTruncate.AtEnd
    lbl.Parent = btn
end

local ChannelUsers = Instance.new("TextButton")
CUI.decorateTab(ChannelUsers, 28, CUI.ICONS.users, "users-network", true)

local ChannelGlobalChat = Instance.new("TextButton")
CUI.decorateTab(ChannelGlobalChat, 64, CUI.ICONS.chat, "global-cross-chat", true)

local ChannelServerChat = Instance.new("TextButton")
CUI.decorateTab(ChannelServerChat, 100, CUI.ICONS.globe, "server-chat", true)

local ChannelHistory = Instance.new("TextButton")
CUI.decorateTab(ChannelHistory, 136, CUI.ICONS.clock, "executor-history", true)

local CatAdmin = Instance.new("TextLabel")
CatAdmin.Size = UDim2.new(1, -24, 0, 18)
CatAdmin.Position = UDim2.new(0, 12, 0, 176)
CatAdmin.BackgroundTransparency = 1
CatAdmin.Text = "ADMINISTRATION"
CatAdmin.TextColor3 = Color3.fromRGB(130, 136, 150)
CatAdmin.Font = HubTheme.fontBold
CatAdmin.TextSize = 10
CatAdmin.TextXAlignment = Enum.TextXAlignment.Left
CatAdmin.Visible = false
CatAdmin.Parent = Sidebar

local ChannelExecPanel = Instance.new("TextButton")
CUI.decorateTab(ChannelExecPanel, 196, CUI.ICONS.sliders, "executor-panel", false)

do
    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, 0, 0, 52)
    bar.Position = UDim2.new(0, 0, 1, -52)
    bar.BackgroundColor3 = HubTheme.inputBg
    bar.BackgroundTransparency = 0.30
    bar.BorderSizePixel = 0
    bar.Parent = Sidebar
    local barTop = Instance.new("Frame")
    barTop.Size = UDim2.new(1, 0, 0, 1); barTop.BackgroundColor3 = HubTheme.border
    barTop.BackgroundTransparency = 0.2; barTop.BorderSizePixel = 0; barTop.Parent = bar

    local av = Instance.new("ImageLabel")
    av.Size = UDim2.new(0, 34, 0, 34)
    av.Position = UDim2.new(0, 10, 0, 9)
    av.BackgroundColor3 = HubTheme.cardBg
    av.BorderSizePixel = 0
    av.Image = getAvatarThumb(UserId, Username)
    av.Parent = bar
    Instance.new("UICorner", av).CornerRadius = UDim.new(1, 0)

    local dot = Instance.new("Frame")
    dot.Size = UDim2.new(0, 10, 0, 10)
    dot.Position = UDim2.new(1, -9, 1, -9)
    dot.BackgroundColor3 = HubTheme.green
    dot.BorderSizePixel = 0
    dot.Parent = av
    Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

    local nameBox = Instance.new("Frame")
    nameBox.Size = UDim2.new(1, -56, 0, 18)
    nameBox.Position = UDim2.new(0, 50, 0, 8)
    nameBox.BackgroundTransparency = 1
    nameBox.Parent = bar

    local layout = Instance.new("UIListLayout", nameBox)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.Padding = UDim.new(0, 5)

    local nl = Instance.new("TextLabel")
    nl.Size = UDim2.new(0, 0, 1, 0)
    nl.AutomaticSize = Enum.AutomaticSize.X
    nl.BackgroundTransparency = 1
    nl.Text = Username
    nl.TextColor3 = Color3.fromRGB(242, 243, 245)
    nl.Font = HubTheme.fontBold
    nl.TextSize = 12
    nl.TextXAlignment = Enum.TextXAlignment.Left
    nl.Parent = nameBox

    local badge = Instance.new("Frame")
    badge.Size = UDim2.new(0, 0, 0, 16)
    badge.AutomaticSize = Enum.AutomaticSize.X
    badge.BackgroundColor3 = getExecutorBadgeColor(myExecutor)
    badge.BorderSizePixel = 0
    badge.Parent = nameBox
    Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 4)

    local badgeTxt = Instance.new("TextLabel")
    badgeTxt.Size = UDim2.new(0, 0, 1, 0)
    badgeTxt.AutomaticSize = Enum.AutomaticSize.X
    badgeTxt.BackgroundTransparency = 1
    badgeTxt.Font = HubTheme.fontBold
    badgeTxt.TextSize = 9
    badgeTxt.TextColor3 = Color3.fromRGB(255, 255, 255)
    badgeTxt.Text = " ⚙️ " .. myExecutor .. " "
    badgeTxt.Parent = badge

    local sub = Instance.new("TextLabel")
    sub.Size = UDim2.new(1, -56, 0, 16)
    sub.Position = UDim2.new(0, 50, 0, 27)
    sub.BackgroundTransparency = 1
    sub.Text = "🟢 Online • Roblox Game"
    sub.TextColor3 = Color3.fromRGB(148, 155, 164)
    sub.Font = HubTheme.font
    sub.TextSize = 10
    sub.TextXAlignment = Enum.TextXAlignment.Left
    sub.TextTruncate = Enum.TextTruncate.AtEnd
    sub.Parent = bar
end

local ViewContainer = Instance.new("Frame")
ViewContainer.Size = UDim2.new(1, -205, 1, 0)
ViewContainer.Position = UDim2.new(0, 205, 0, 0)
ViewContainer.BackgroundTransparency = 1
ViewContainer.Parent = BodyFrame

local UsersView = Instance.new("Frame")
UsersView.Size = UDim2.new(1, -20, 1, -16)
UsersView.Position = UDim2.new(0, 10, 0, 8)
UsersView.BackgroundTransparency = 1
UsersView.Parent = ViewContainer

local SearchBox = Instance.new("TextBox")
local SearchClearBtn = Instance.new("TextButton")
do
    local c = Instance.new("Frame")
    c.Size = UDim2.new(1, 0, 0, 32)
    c.BackgroundColor3 = Color3.fromRGB(13, 14, 20)
    c.BackgroundTransparency = 0.22
    c.BorderSizePixel = 0
    c.Parent = UsersView
    Instance.new("UICorner", c).CornerRadius = UDim.new(0, 6)
    local s = Instance.new("UIStroke", c)
    s.Color = Color3.fromRGB(36, 38, 50)
    s.Thickness = 1

    local icon = Instance.new("ImageLabel")
    icon.Size = UDim2.new(0, 13, 0, 13)
    icon.Position = UDim2.new(0, 9, 0.5, -6.5)
    icon.BackgroundTransparency = 1
    icon.Image = CUI.ICONS.search
    icon.ScaleType = Enum.ScaleType.Fit
    icon.ImageColor3 = Color3.fromRGB(145, 152, 168)
    icon.Parent = c

    SearchBox.Size = UDim2.new(1, -62, 1, 0)
    SearchBox.Position = UDim2.new(0, 30, 0, 0)
    SearchBox.BackgroundTransparency = 1
    SearchBox.PlaceholderText = "Search network users or games in real-time..."
    SearchBox.PlaceholderColor3 = Color3.fromRGB(120, 125, 134)
    SearchBox.TextColor3 = Color3.fromRGB(242, 243, 245)
    SearchBox.Font = HubTheme.font
    SearchBox.TextSize = 12
    SearchBox.TextXAlignment = Enum.TextXAlignment.Left
    SearchBox.ClearTextOnFocus = true
    SearchBox.Text = ""
    SearchBox.Parent = c

    SearchClearBtn.Size = UDim2.new(0, 24, 0, 24)
    SearchClearBtn.Position = UDim2.new(1, -28, 0.5, -12)
    SearchClearBtn.BackgroundTransparency = 1
    SearchClearBtn.Text = "X"
    SearchClearBtn.TextColor3 = Color3.fromRGB(148, 155, 164)
    SearchClearBtn.Font = HubTheme.fontBold
    SearchClearBtn.TextSize = 12
    SearchClearBtn.Parent = c
end

local UsersScroller = Instance.new("ScrollingFrame")
UsersScroller.Size = UDim2.new(1, 0, 1, -40)
UsersScroller.Position = UDim2.new(0, 0, 0, 40)
UsersScroller.BackgroundTransparency = 1
UsersScroller.BorderSizePixel = 0
UsersScroller.Parent = UsersView
CUI.styleScrollBar(UsersScroller, 4)

do
    local layout = Instance.new("UIListLayout", UsersScroller)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        UsersScroller.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 14)
    end)
end

local ChatView = Instance.new("Frame")
ChatView.Size = UDim2.new(1, -20, 1, -16)
ChatView.Position = UDim2.new(0, 10, 0, 8)
ChatView.BackgroundTransparency = 1
ChatView.Visible = false
ChatView.Parent = ViewContainer

local ChatChannelTitle = Instance.new("TextLabel")
local ChatChannelDesc = Instance.new("TextLabel")
do
    local h = Instance.new("Frame")
    h.Size = UDim2.new(1, 0, 0, 28)
    h.BackgroundTransparency = 1
    h.Parent = ChatView

    ChatChannelTitle.Size = UDim2.new(0.5, 0, 1, 0)
    ChatChannelTitle.BackgroundTransparency = 1
    ChatChannelTitle.Text = "💬 # global-cross-chat"
    ChatChannelTitle.TextColor3 = Color3.fromRGB(242, 243, 245)
    ChatChannelTitle.Font = HubTheme.fontBold
    ChatChannelTitle.TextSize = 13
    ChatChannelTitle.TextXAlignment = Enum.TextXAlignment.Left
    ChatChannelTitle.Parent = h

    ChatChannelDesc.Size = UDim2.new(0.5, -90, 1, 0)
    ChatChannelDesc.Position = UDim2.new(0.5, 0, 0, 0)
    ChatChannelDesc.BackgroundTransparency = 1
    ChatChannelDesc.Text = "Cross-game network communication"
    ChatChannelDesc.TextColor3 = Color3.fromRGB(120, 125, 134)
    ChatChannelDesc.Font = HubTheme.font
    ChatChannelDesc.TextSize = 11
    ChatChannelDesc.TextXAlignment = Enum.TextXAlignment.Right
    ChatChannelDesc.Parent = h

    local ClearAllBtn = Instance.new("TextButton")
    ClearAllBtn.Size = UDim2.new(0, 80, 0, 20)
    ClearAllBtn.Position = UDim2.new(1, -80, 0, 4)
    ClearAllBtn.BackgroundColor3 = Color3.fromRGB(36, 20, 26)
    ClearAllBtn.BackgroundTransparency = 0.16
    ClearAllBtn.BorderSizePixel = 0
    ClearAllBtn.Font = HubTheme.fontBold
    ClearAllBtn.Text = "    Clear"
    ClearAllBtn.TextColor3 = Color3.fromRGB(240, 108, 118)
    ClearAllBtn.TextSize = 10.5
    ClearAllBtn.Parent = h
    local clrIcon = Instance.new("ImageLabel")
    clrIcon.Size = UDim2.new(0, 11, 0, 11); clrIcon.Position = UDim2.new(0, 10, 0.5, -5.5)
    clrIcon.BackgroundTransparency = 1; clrIcon.Image = CUI.ICONS.trash
    clrIcon.ScaleType = Enum.ScaleType.Fit; clrIcon.ImageColor3 = Color3.fromRGB(240, 108, 118)
    clrIcon.Parent = ClearAllBtn
    Instance.new("UICorner", ClearAllBtn).CornerRadius = UDim.new(0, 4)
    local cStroke = Instance.new("UIStroke", ClearAllBtn)
    cStroke.Color = Color3.fromRGB(70, 32, 40)
    cStroke.Thickness = 1

    ClearAllBtn.MouseEnter:Connect(function()
        ClearAllBtn.BackgroundColor3 = Color3.fromRGB(205, 42, 48)
        ClearAllBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        clrIcon.ImageColor3 = Color3.fromRGB(255, 255, 255)
    end)
    ClearAllBtn.MouseLeave:Connect(function()
        ClearAllBtn.BackgroundColor3 = Color3.fromRGB(36, 20, 26)
        ClearAllBtn.TextColor3 = Color3.fromRGB(240, 108, 118)
        clrIcon.ImageColor3 = Color3.fromRGB(240, 108, 118)
    end)

    ClearAllBtn.MouseButton1Click:Connect(function()
        for _, child in ipairs(ChatScrolling:GetChildren()) do
            if child:IsA("Frame") then
                child:Destroy()
            end
        end
        ChatScrolling.CanvasSize = UDim2.new(0, 0, 0, 0)
        showToast("Chat cleared!", HubTheme.accent)
    end)
end

local ChatScrolling = Instance.new("ScrollingFrame")
ChatScrolling.Size = UDim2.new(1, 0, 1, -96)
ChatScrolling.Position = UDim2.new(0, 0, 0, 30)
ChatScrolling.BackgroundTransparency = 1
ChatScrolling.BorderSizePixel = 0
ChatScrolling.ClipsDescendants = true
ChatScrolling.Parent = ChatView
CUI.styleScrollBar(ChatScrolling, 4)

do
    local layout = Instance.new("UIListLayout", ChatScrolling)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        ChatScrolling.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 8)
        ChatScrolling.CanvasPosition = Vector2.new(0, math.max(0, ChatScrolling.CanvasSize.Y.Offset - ChatScrolling.AbsoluteSize.Y))
    end)
end

local TextBox = Instance.new("TextBox")
local SendBtn = Instance.new("TextButton")
local sendChatMessage
local handleSendMessage

--------------------------------------------------------------------------------
-- REPLY SYSTEM STATE & HELPERS
--------------------------------------------------------------------------------
local activeReply = nil
local ReplyPreviewBar = nil
local ReplyPreviewText = nil
local CancelReplyBtn = nil
local replyAccentBar = nil

local function cancelReplying()
    activeReply = nil
    if ReplyPreviewBar then
        ReplyPreviewBar.Visible = false
    end
    if ChatScrolling then
        ChatScrolling.Size = UDim2.new(1, 0, 1, -96)
    end
end

local function setReplyingTo(targetUser, originalMsg)
    local cleanSnippet = string.gsub(tostring(originalMsg or ""), "<[^>]*>", "")
    cleanSnippet = string.gsub(cleanSnippet, "%[reply:@[^:]+:.-%]", "")
    cleanSnippet = string.gsub(cleanSnippet, "%[sticker:bao%]", "🥟 [Bao Sticker]")
    cleanSnippet = string.gsub(cleanSnippet, "[\r\n%c]", " ")
    cleanSnippet = string.gsub(cleanSnippet, "%]", "")
    cleanSnippet = string.gsub(cleanSnippet, "%[", "")
    cleanSnippet = string.match(cleanSnippet, "^%s*(.-)%s*$") or cleanSnippet
    if #cleanSnippet > 38 then
        cleanSnippet = string.sub(cleanSnippet, 1, 35) .. "..."
    end
    if cleanSnippet == "" then
        cleanSnippet = "Message"
    end

    activeReply = {
        username = targetUser,
        snippet = cleanSnippet
    }

    if ReplyPreviewBar and ReplyPreviewText then
        local accentCol = (HubTheme and HubTheme.accent) or Color3.fromRGB(0, 168, 255)
        local accentHex = string.format("#%02X%02X%02X",
            math.floor(accentCol.R * 255),
            math.floor(accentCol.G * 255),
            math.floor(accentCol.B * 255)
        )
        ReplyPreviewText.Text = string.format('Replying to <b><font color="%s">@%s</font></b>: <font color="#9aa0a6">"%s"</font>', accentHex, targetUser, cleanSnippet)
        ReplyPreviewBar.Visible = true
        if replyAccentBar then
            replyAccentBar.BackgroundColor3 = accentCol
        end
        if ChatScrolling then
            ChatScrolling.Size = UDim2.new(1, 0, 1, -122)
            ChatScrolling.CanvasPosition = Vector2.new(0, math.max(0, ChatScrolling.CanvasSize.Y.Offset - ChatScrolling.AbsoluteSize.Y))
        end
    end

    TextBox:CaptureFocus()
    pcall(function()
        TextBox.CursorPosition = #TextBox.Text + 1
    end)
    showToast("Replying to @" .. targetUser, HubTheme.accent)
end
do
    local bar = Instance.new("ScrollingFrame")
    bar.Size = UDim2.new(1, 0, 0, 24)
    bar.Position = UDim2.new(0, 0, 1, -62)
    bar.BackgroundTransparency = 1
    bar.BorderSizePixel = 0
    bar.ScrollBarThickness = 0
    bar.CanvasSize = UDim2.new(0, 480, 0, 0)
    bar.ScrollingDirection = Enum.ScrollingDirection.X
    bar.Parent = ChatView

    local layout = Instance.new("UIListLayout", bar)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)

    -- Bao sticker exclusively in the picker bar
    local baoBarBtn = Instance.new("ImageButton")
    baoBarBtn.Size = UDim2.new(0, 28, 0, 22)
    baoBarBtn.BackgroundColor3 = HubTheme.cardBg
    baoBarBtn.BorderSizePixel = 0
    baoBarBtn.AutoButtonColor = true
    baoBarBtn.Parent = bar
    Instance.new("UICorner", baoBarBtn).CornerRadius = UDim.new(0, 4)
    local baoBStroke = Instance.new("UIStroke", baoBarBtn)
    baoBStroke.Color = Color3.fromRGB(50, 50, 60)
    baoBStroke.Thickness = 1

    local baoBarAsset = getBaoStickerAsset()
    if baoBarAsset then
        baoBarBtn.Image = baoBarAsset
    else
        local baoBarLbl = Instance.new("TextLabel", baoBarBtn)
        baoBarLbl.Size = UDim2.new(1, 0, 1, 0)
        baoBarLbl.BackgroundTransparency = 1
        baoBarLbl.Text = "🥟"
        baoBarLbl.TextSize = 14
    end

    baoBarBtn.MouseEnter:Connect(function()
        baoBStroke.Color = HubTheme.accent
        baoBarBtn.BackgroundColor3 = HubTheme.cardHover or Color3.fromRGB(40, 40, 50)
    end)
    baoBarBtn.MouseLeave:Connect(function()
        baoBStroke.Color = Color3.fromRGB(50, 50, 60)
        baoBarBtn.BackgroundColor3 = HubTheme.cardBg
    end)

    baoBarBtn.MouseButton1Click:Connect(function()
        if TextBox.Text == "" then
            sendChatMessage("[sticker:bao]")
        else
            TextBox.Text = TextBox.Text .. "[sticker:bao] "
            TextBox:CaptureFocus()
            pcall(function() TextBox.CursorPosition = #TextBox.Text + 1 end)
        end
    end)

    local emojis = {"😀", "😂", "🔥", "❤️", "💀", "👑", "🚀", "👍", "🎮", "⚡", "👋", "🎉", "✨", "👀", "💯"}
    for _, em in ipairs(emojis) do
        local emBtn = Instance.new("TextButton")
        emBtn.Size = UDim2.new(0, 26, 0, 22)
        emBtn.BackgroundColor3 = HubTheme.cardBg
        emBtn.Text = em
        emBtn.TextSize = 12
        emBtn.Parent = bar
        Instance.new("UICorner", emBtn).CornerRadius = UDim.new(0, 4)
        emBtn.MouseButton1Click:Connect(function()
            TextBox.Text = TextBox.Text .. em .. " "
            TextBox:CaptureFocus()
        end)
    end

    local inputC = Instance.new("Frame")
    inputC.Size = UDim2.new(1, 0, 0, 34)
    inputC.Position = UDim2.new(0, 0, 1, -34)
    inputC.BackgroundTransparency = 1
    inputC.Parent = ChatView

    -- TextBox takes clean full width up to the Send button
    TextBox.Size = UDim2.new(1, -86, 1, 0)
    TextBox.Position = UDim2.new(0, 0, 0, 0)
    TextBox.BackgroundColor3 = Color3.fromRGB(11, 12, 18)
    TextBox.BackgroundTransparency = 0.16
    TextBox.TextColor3 = Color3.fromRGB(242, 243, 245)
    TextBox.PlaceholderColor3 = Color3.fromRGB(120, 125, 134)
    TextBox.PlaceholderText = "Message #global-cross-chat... (Press Enter)"
    TextBox.Font = HubTheme.font
    TextBox.TextSize = 11
    TextBox.TextXAlignment = Enum.TextXAlignment.Left
    TextBox.ClearTextOnFocus = false
    TextBox.Text = ""
    TextBox.Parent = inputC
    Instance.new("UIPadding", TextBox).PaddingLeft = UDim.new(0, 10)
    Instance.new("UICorner", TextBox).CornerRadius = UDim.new(0, 4)
    local tbStroke = Instance.new("UIStroke", TextBox)
    tbStroke.Color = Color3.fromRGB(42, 42, 50)
    tbStroke.Thickness = 1

    TextBox.Focused:Connect(function()
        tbStroke.Color = HubTheme.accent
    end)
    TextBox.FocusLost:Connect(function(enterPressed)
        tbStroke.Color = Color3.fromRGB(42, 42, 50)
        if enterPressed then
            handleSendMessage()
        end
    end)

    -- Vibrant green Send button with crisp gradient & contrast
    SendBtn.Size = UDim2.new(0, 80, 1, 0)
    SendBtn.Position = UDim2.new(1, -80, 0, 0)
    SendBtn.BackgroundColor3 = Color3.fromRGB(46, 204, 113)
    SendBtn.BorderSizePixel = 0
    SendBtn.Text = "Send ⏎"
    SendBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    SendBtn.Font = HubTheme.fontBold
    SendBtn.TextSize = 12
    SendBtn.AutoButtonColor = false
    SendBtn.ZIndex = 5
    SendBtn.Visible = true
    SendBtn.Parent = inputC
    Instance.new("UICorner", SendBtn).CornerRadius = UDim.new(0, 4)

    local sendBorder = Instance.new("UIStroke", SendBtn)
    sendBorder.Color = Color3.fromRGB(130, 245, 175)
    sendBorder.Transparency = 0.65
    sendBorder.Thickness = 1

    local sendGrad = Instance.new("UIGradient", SendBtn)
    sendGrad.Name = "SendGradient"
    sendGrad.Color = ColorSequence.new(Color3.fromRGB(46, 204, 113), Color3.fromRGB(28, 155, 86))
    sendGrad.Rotation = 90

    SendBtn.MouseEnter:Connect(function()
        SendBtn.BackgroundColor3 = Color3.fromRGB(58, 218, 126)
        SendBtn.BackgroundTransparency = 0.08
    end)
    SendBtn.MouseLeave:Connect(function()
        SendBtn.BackgroundColor3 = Color3.fromRGB(46, 204, 113)
        SendBtn.BackgroundTransparency = 0
    end)
end

local HistoryView = Instance.new("Frame")
HistoryView.Name = "HistoryView"
HistoryView.Size = UDim2.new(1, -20, 1, -16)
HistoryView.Position = UDim2.new(0, 10, 0, 8)
HistoryView.BackgroundTransparency = 1
HistoryView.Visible = false
HistoryView.Parent = ViewContainer

local TabLogBtn = Instance.new("TextButton")
local TabChartBtn = Instance.new("TextButton")
do
    local h = Instance.new("Frame")
    h.Size = UDim2.new(1, 0, 0, 26)
    h.BackgroundTransparency = 1
    h.Parent = HistoryView

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0.4, 0, 1, 0)
    title.BackgroundTransparency = 1
    title.Text = "📊 # executor-history"
    title.TextColor3 = Color3.fromRGB(242, 243, 245)
    title.Font = HubTheme.fontBold
    title.TextSize = 13
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = h

    local subTabs = Instance.new("Frame")
    subTabs.Size = UDim2.new(0, 230, 0, 24)
    subTabs.Position = UDim2.new(1, -230, 0, 1)
    subTabs.BackgroundColor3 = HubTheme.sidebarBg
    subTabs.BorderSizePixel = 0
    subTabs.Parent = h
    Instance.new("UICorner", subTabs).CornerRadius = UDim.new(0, 6)

    TabLogBtn.Size = UDim2.new(0.5, -2, 1, -4)
    TabLogBtn.Position = UDim2.new(0, 2, 0, 2)
    TabLogBtn.BackgroundColor3 = HubTheme.accent
    TabLogBtn.Text = "📜 Audit Log"
    TabLogBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    TabLogBtn.Font = HubTheme.fontBold
    TabLogBtn.TextSize = 10
    TabLogBtn.Parent = subTabs
    Instance.new("UICorner", TabLogBtn).CornerRadius = UDim.new(0, 4)

    TabChartBtn.Size = UDim2.new(0.5, -2, 1, -4)
    TabChartBtn.Position = UDim2.new(0.5, 0, 0, 2)
    TabChartBtn.BackgroundTransparency = 1
    TabChartBtn.Text = "📊 Analytics Chart"
    TabChartBtn.TextColor3 = Color3.fromRGB(148, 155, 164)
    TabChartBtn.Font = HubTheme.fontBold
    TabChartBtn.TextSize = 10
    TabChartBtn.Parent = subTabs
    Instance.new("UICorner", TabChartBtn).CornerRadius = UDim.new(0, 4)
end

local StatUsersVal, StatTopExecVal, StatGamesVal
do
    local statFrame = Instance.new("Frame")
    statFrame.Size = UDim2.new(1, 0, 0, 52)
    statFrame.Position = UDim2.new(0, 0, 0, 28)
    statFrame.BackgroundTransparency = 1
    statFrame.Parent = HistoryView

    local function createStatCard(title, posScale, sizeScale)
        local card = Instance.new("Frame")
        card.Size = UDim2.new(sizeScale, -6, 1, 0)
        card.Position = UDim2.new(posScale, 0, 0, 0)
        card.BackgroundColor3 = HubTheme.cardBg
        card.BackgroundTransparency = 0.28
        card.BorderSizePixel = 0
        card.Parent = statFrame
        Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)
        local cg = Instance.new("UIGradient", card)
        cg.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(185, 190, 206))
        cg.Rotation = 90
        local cStroke = Instance.new("UIStroke", card)
        cStroke.Color = Color3.fromRGB(36, 38, 50)
        cStroke.Thickness = 1

        local tLabel = Instance.new("TextLabel")
        tLabel.Size = UDim2.new(1, -12, 0, 16)
        tLabel.Position = UDim2.new(0, 8, 0, 6)
        tLabel.BackgroundTransparency = 1
        tLabel.Text = title
        tLabel.TextColor3 = Color3.fromRGB(148, 155, 164)
        tLabel.Font = HubTheme.fontBold
        tLabel.TextSize = 9
        tLabel.TextXAlignment = Enum.TextXAlignment.Left
        tLabel.Parent = card

        local vLabel = Instance.new("TextLabel")
        vLabel.Size = UDim2.new(1, -12, 0, 22)
        vLabel.Position = UDim2.new(0, 8, 0, 22)
        vLabel.BackgroundTransparency = 1
        vLabel.Text = "0"
        vLabel.TextColor3 = Color3.fromRGB(242, 243, 245)
        vLabel.Font = HubTheme.fontBold
        vLabel.TextSize = 13
        vLabel.TextXAlignment = Enum.TextXAlignment.Left
        vLabel.TextTruncate = Enum.TextTruncate.AtEnd
        vLabel.Parent = card

        return vLabel
    end

    StatUsersVal = createStatCard("👥 UNIQUE USERS", 0, 0.33)
    StatTopExecVal = createStatCard("⚡ TOP EXECUTOR", 0.335, 0.33)
    StatGamesVal = createStatCard("🎮 ACTIVE GAMES", 0.67, 0.33)
end

local FilterContainer = Instance.new("Frame")
FilterContainer.Size = UDim2.new(1, 0, 0, 28)
FilterContainer.Position = UDim2.new(0, 0, 0, 86)
FilterContainer.BackgroundTransparency = 1
FilterContainer.Parent = HistoryView

local HistoryFilterBar = Instance.new("ScrollingFrame")
do
    local leftBtn = Instance.new("TextButton")
    leftBtn.Size = UDim2.new(0, 22, 1, 0)
    leftBtn.Position = UDim2.new(0, 0, 0, 0)
    leftBtn.BackgroundColor3 = HubTheme.cardBg
    leftBtn.Text = "<"
    leftBtn.TextColor3 = Color3.fromRGB(220, 222, 226)
    leftBtn.Font = HubTheme.fontBold
    leftBtn.TextSize = 13
    leftBtn.Parent = FilterContainer
    Instance.new("UICorner", leftBtn).CornerRadius = UDim.new(0, 4)

    leftBtn.MouseEnter:Connect(function()
        leftBtn.BackgroundColor3 = HubTheme.cardHover
    end)
    leftBtn.MouseLeave:Connect(function()
        leftBtn.BackgroundColor3 = HubTheme.cardBg
    end)

    HistoryFilterBar.Size = UDim2.new(1, -52, 1, 0)
    HistoryFilterBar.Position = UDim2.new(0, 26, 0, 0)
    HistoryFilterBar.BackgroundTransparency = 1
    HistoryFilterBar.BorderSizePixel = 0
    HistoryFilterBar.ScrollBarThickness = 4
    HistoryFilterBar.ScrollBarImageColor3 = HubTheme.accent
    HistoryFilterBar.AutomaticCanvasSize = Enum.AutomaticSize.X
    HistoryFilterBar.CanvasSize = UDim2.new(0, 0, 0, 0)
    HistoryFilterBar.ScrollingDirection = Enum.ScrollingDirection.X
    HistoryFilterBar.Parent = FilterContainer

    local layout = Instance.new("UIListLayout", HistoryFilterBar)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)

    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        HistoryFilterBar.CanvasSize = UDim2.new(0, layout.AbsoluteContentSize.X + 20, 0, 0)
    end)

    local rightBtn = Instance.new("TextButton")
    rightBtn.Size = UDim2.new(0, 22, 1, 0)
    rightBtn.Position = UDim2.new(1, -22, 0, 0)
    rightBtn.BackgroundColor3 = HubTheme.cardBg
    rightBtn.Text = ">"
    rightBtn.TextColor3 = Color3.fromRGB(220, 222, 226)
    rightBtn.Font = HubTheme.fontBold
    rightBtn.TextSize = 13
    rightBtn.Parent = FilterContainer
    Instance.new("UICorner", rightBtn).CornerRadius = UDim.new(0, 4)

    rightBtn.MouseEnter:Connect(function()
        rightBtn.BackgroundColor3 = HubTheme.cardHover
    end)
    rightBtn.MouseLeave:Connect(function()
        rightBtn.BackgroundColor3 = HubTheme.cardBg
    end)

    leftBtn.MouseButton1Click:Connect(function()
        HistoryFilterBar.CanvasPosition = Vector2.new(math.max(0, HistoryFilterBar.CanvasPosition.X - 140), 0)
    end)

    rightBtn.MouseButton1Click:Connect(function()
        HistoryFilterBar.CanvasPosition = Vector2.new(HistoryFilterBar.CanvasPosition.X + 140, 0)
    end)
end

local HistoryScroller = Instance.new("ScrollingFrame")
HistoryScroller.Size = UDim2.new(1, 0, 1, -120)
HistoryScroller.Position = UDim2.new(0, 0, 0, 120)
HistoryScroller.BackgroundTransparency = 1
HistoryScroller.BorderSizePixel = 0
HistoryScroller.Parent = HistoryView
CUI.styleScrollBar(HistoryScroller, 4)

do
    local layout = Instance.new("UIListLayout", HistoryScroller)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 4)

    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        HistoryScroller.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 10)
    end)
end

local ChartScroller = Instance.new("ScrollingFrame")
ChartScroller.Size = UDim2.new(1, 0, 1, -88)
ChartScroller.Position = UDim2.new(0, 0, 0, 88)
ChartScroller.BackgroundTransparency = 1
ChartScroller.BorderSizePixel = 0
ChartScroller.Visible = false
ChartScroller.Parent = HistoryView
CUI.styleScrollBar(ChartScroller, 4)

do
    local layout = Instance.new("UIListLayout", ChartScroller)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 8)
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        ChartScroller.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 20)
    end)
end

local openUserProfile

local function refreshHistoryUI(historyData, usersData)
    if not WindowFrame.Visible or currentTab ~= "history" then
        pendingHistoryRedraw = true
        return
    end
    pendingHistoryRedraw = false
    for _, child in ipairs(HistoryScroller:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    for _, child in ipairs(ChartScroller:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    for _, child in ipairs(HistoryFilterBar:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end

    local entries = {}
    if historyData and type(historyData) == "table" and #historyData > 0 then
        entries = historyData
    else
        for _, u in ipairs(usersData or {}) do
            table.insert(entries, {
                username = u.username,
                user_id = u.user_id,
                executor = u.executor,
                current_game = u.current_game,
                logged_at = u.updated_at
            })
        end
    end

    local execCounts = {}
    local userSeen = {}
    local gamesSeen = {}
    local gameCounts = {}
    local totalEntries = #entries

    for _, e in ipairs(entries) do
        local exec = tostring(e.executor or "Unknown")
        execCounts[exec] = (execCounts[exec] or 0) + 1
        if e.username then userSeen[e.username] = true end
        if e.current_game then
            gamesSeen[e.current_game] = true
            gameCounts[e.current_game] = (gameCounts[e.current_game] or 0) + 1
        end
    end

    local topExecName = "None"
    local topExecCount = 0
    local sortedExecs = {}
    for name, count in pairs(execCounts) do
        table.insert(sortedExecs, { name = name, count = count })
        if count > topExecCount then
            topExecCount = count
            topExecName = name
        end
    end
    table.sort(sortedExecs, function(a, b) return a.count > b.count end)

    local sortedGames = {}
    for gName, gCount in pairs(gameCounts) do
        table.insert(sortedGames, { name = gName, count = gCount })
    end
    table.sort(sortedGames, function(a, b) return a.count > b.count end)

    local topPercent = totalEntries > 0 and math.floor((topExecCount / totalEntries) * 100) or 0
    local uniqueUsersCount = 0
    for _ in pairs(userSeen) do uniqueUsersCount = uniqueUsersCount + 1 end
    local uniqueGamesCount = 0
    for _ in pairs(gamesSeen) do uniqueGamesCount = uniqueGamesCount + 1 end

    StatUsersVal.Text = tostring(uniqueUsersCount > 0 and uniqueUsersCount or totalEntries)
    StatTopExecVal.Text = topExecName .. " (" .. topPercent .. "%)"
    StatGamesVal.Text = tostring(uniqueGamesCount)

    local function createFilterPill(label, targetFilter)
        local pill = Instance.new("TextButton")
        pill.Size = UDim2.new(0, 0, 1, 0)
        pill.AutomaticSize = Enum.AutomaticSize.X
        pill.BackgroundColor3 = (historyFilter == targetFilter) and HubTheme.accent or HubTheme.cardBg
        pill.Text = "  " .. label .. "  "
        pill.TextColor3 = Color3.fromRGB(242, 243, 245)
        pill.Font = HubTheme.fontBold
        pill.TextSize = 10
        pill.Parent = HistoryFilterBar
        Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 4)
        pill.MouseButton1Click:Connect(function()
            historyFilter = targetFilter
            refreshHistoryUI(historyData, usersData)
        end)
    end

    createFilterPill("ALL (" .. totalEntries .. ")", "ALL")
    for _, item in ipairs(sortedExecs) do
        createFilterPill(item.name .. " (" .. item.count .. ")", item.name)
    end

    for _, item in ipairs(entries) do
        local uName = tostring(item.username or "Unknown")
        local uExec = sanitizeExecutor(tostring(item.executor or "Unknown"))
        local uGame = tostring(item.current_game or "Roblox")
        local uTime = formatIsoToTime(item.logged_at)

        if historyFilter == "ALL" or historyFilter == uExec then
            local Row = Instance.new("Frame")
            Row.Size = UDim2.new(1, -6, 0, 44)
            Row.BackgroundColor3 = HubTheme.cardBg
            Row.BackgroundTransparency = 0.28
            Row.BorderSizePixel = 0
            Row.Parent = HistoryScroller
            Instance.new("UICorner", Row).CornerRadius = UDim.new(0, 6)
            local rStroke = Instance.new("UIStroke", Row)
            rStroke.Color = Color3.fromRGB(32, 34, 46); rStroke.Transparency = 0.35; rStroke.Thickness = 1

            local Av = Instance.new("ImageButton")
            Av.Size = UDim2.new(0, 32, 0, 32)
            Av.Position = UDim2.new(0, 8, 0.5, -16)
            Av.BackgroundColor3 = HubTheme.sidebarBg
            Av.BorderSizePixel = 0
            Av.Image = getAvatarThumb(item.user_id, uName)
            Av.Parent = Row
            Instance.new("UICorner", Av).CornerRadius = UDim.new(1, 0)

            Av.MouseButton1Click:Connect(function()
                local found = nil
                for _, u in ipairs(cachedUsersData) do
                    if u.username == uName then
                        found = u
                        break
                    end
                end
                if not found then
                    found = {
                        username = uName,
                        user_id = item.user_id or 0,
                        is_admin = cachedAdminPool[uName] or false,
                        updated_at = item.logged_at,
                        current_game = uGame,
                        executor = uExec,
                        job_id = item.job_id or "none",
                        place_id = item.place_id or PlaceId
                    }
                end
                openUserProfile(found)
            end)

            local UserTagFrame = Instance.new("Frame")
            UserTagFrame.Size = UDim2.new(0.48, -48, 1, 0)
            UserTagFrame.Position = UDim2.new(0, 46, 0, 0)
            UserTagFrame.BackgroundTransparency = 1
            UserTagFrame.Parent = Row

            local UserTagLayout = Instance.new("UIListLayout", UserTagFrame)
            UserTagLayout.FillDirection = Enum.FillDirection.Horizontal
            UserTagLayout.VerticalAlignment = Enum.VerticalAlignment.Center
            UserTagLayout.Padding = UDim.new(0, 6)

            local NameLbl = Instance.new("TextLabel")
            NameLbl.Size = UDim2.new(0, 0, 1, 0)
            NameLbl.AutomaticSize = Enum.AutomaticSize.X
            NameLbl.BackgroundTransparency = 1
            NameLbl.Font = HubTheme.fontBold
            NameLbl.TextSize = 12
            NameLbl.TextColor3 = cachedAdminPool[uName] and Color3.fromRGB(255, 235, 59) or Color3.fromRGB(242, 243, 245)
            NameLbl.Text = (cachedAdminPool[uName] and "👑 " or "") .. uName
            NameLbl.TextXAlignment = Enum.TextXAlignment.Left
            NameLbl.Parent = UserTagFrame

            local ExecPill = Instance.new("Frame")
            ExecPill.Size = UDim2.new(0, 0, 0, 18)
            ExecPill.AutomaticSize = Enum.AutomaticSize.X
            ExecPill.BackgroundColor3 = getExecutorBadgeColor(uExec)
            ExecPill.BorderSizePixel = 0
            ExecPill.Parent = UserTagFrame
            Instance.new("UICorner", ExecPill).CornerRadius = UDim.new(0, 4)

            local ExecLbl = Instance.new("TextLabel")
            ExecLbl.Size = UDim2.new(0, 0, 1, 0)
            ExecLbl.AutomaticSize = Enum.AutomaticSize.X
            ExecLbl.BackgroundTransparency = 1
            ExecLbl.Font = HubTheme.fontBold
            ExecLbl.TextSize = 9
            ExecLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
            ExecLbl.Text = " ⚙️ " .. uExec .. " "
            ExecLbl.Parent = ExecPill

            local GameLbl = Instance.new("TextLabel")
            GameLbl.Size = UDim2.new(0.32, -10, 1, 0)
            GameLbl.Position = UDim2.new(0.52, 0, 0, 0)
            GameLbl.BackgroundTransparency = 1
            GameLbl.Font = HubTheme.font
            GameLbl.TextSize = 11
            GameLbl.TextColor3 = Color3.fromRGB(148, 155, 164)
            GameLbl.Text = "🎮 " .. uGame
            GameLbl.TextXAlignment = Enum.TextXAlignment.Left
            GameLbl.TextTruncate = Enum.TextTruncate.AtEnd
            GameLbl.Parent = Row

            local TimeLbl = Instance.new("TextLabel")
            TimeLbl.Size = UDim2.new(0, 60, 1, 0)
            TimeLbl.Position = UDim2.new(1, -68, 0, 0)
            TimeLbl.BackgroundTransparency = 1
            TimeLbl.Font = HubTheme.font
            TimeLbl.TextSize = 10
            TimeLbl.TextColor3 = Color3.fromRGB(120, 125, 134)
            TimeLbl.Text = uTime ~= "" and uTime or "Recent"
            TimeLbl.TextXAlignment = Enum.TextXAlignment.Right
            TimeLbl.Parent = Row
        end
    end

    local SectionHeader1 = Instance.new("Frame")
    SectionHeader1.Size = UDim2.new(1, 0, 0, 24)
    SectionHeader1.BackgroundTransparency = 1
    SectionHeader1.Parent = ChartScroller

    local SecTitle1 = Instance.new("TextLabel")
    SecTitle1.Size = UDim2.new(1, 0, 1, 0)
    SecTitle1.BackgroundTransparency = 1
    SecTitle1.Text = "📈 EXECUTOR MARKET SHARE & DISTRIBUTION"
    SecTitle1.TextColor3 = Color3.fromRGB(148, 155, 164)
    SecTitle1.Font = HubTheme.fontBold
    SecTitle1.TextSize = 10
    SecTitle1.TextXAlignment = Enum.TextXAlignment.Left
    SecTitle1.Parent = SectionHeader1

    local medals = {"🥇 #1", "🥈 #2", "🥉 #3"}
    for idx, item in ipairs(sortedExecs) do
        local sharePct = totalEntries > 0 and (item.count / totalEntries) or 0
        local sharePctText = string.format("%.1f%%", sharePct * 100)

        local BarCard = Instance.new("Frame")
        BarCard.Size = UDim2.new(1, -6, 0, 48)
        BarCard.BackgroundColor3 = HubTheme.inputBg
        BarCard.BorderSizePixel = 0
        BarCard.Parent = ChartScroller
        Instance.new("UICorner", BarCard).CornerRadius = UDim.new(0, 6)

        local InfoRow = Instance.new("Frame")
        InfoRow.Size = UDim2.new(1, -16, 0, 20)
        InfoRow.Position = UDim2.new(0, 8, 0, 6)
        InfoRow.BackgroundTransparency = 1
        InfoRow.Parent = BarCard

        local RankLbl = Instance.new("TextLabel")
        RankLbl.Size = UDim2.new(0, 36, 1, 0)
        RankLbl.BackgroundTransparency = 1
        RankLbl.Text = medals[idx] or ("#" .. idx)
        RankLbl.TextColor3 = (idx == 1 and Color3.fromRGB(255, 215, 0)) or (idx == 2 and Color3.fromRGB(192, 192, 192)) or (idx == 3 and Color3.fromRGB(205, 127, 50)) or Color3.fromRGB(148, 155, 164)
        RankLbl.Font = HubTheme.fontBold
        RankLbl.TextSize = 11
        RankLbl.TextXAlignment = Enum.TextXAlignment.Left
        RankLbl.Parent = InfoRow

        local ExecNameLbl = Instance.new("TextLabel")
        ExecNameLbl.Size = UDim2.new(0.5, 0, 1, 0)
        ExecNameLbl.Position = UDim2.new(0, 40, 0, 0)
        ExecNameLbl.BackgroundTransparency = 1
        ExecNameLbl.Text = "⚙️ " .. item.name
        ExecNameLbl.TextColor3 = Color3.fromRGB(242, 243, 245)
        ExecNameLbl.Font = HubTheme.fontBold
        ExecNameLbl.TextSize = 12
        ExecNameLbl.TextXAlignment = Enum.TextXAlignment.Left
        ExecNameLbl.Parent = InfoRow

        local ShareLbl = Instance.new("TextLabel")
        ShareLbl.Size = UDim2.new(0.4, 0, 1, 0)
        ShareLbl.Position = UDim2.new(0.6, 0, 0, 0)
        ShareLbl.BackgroundTransparency = 1
        ShareLbl.Text = string.format("%d users  •  %s", item.count, sharePctText)
        ShareLbl.TextColor3 = Color3.fromRGB(219, 222, 225)
        ShareLbl.Font = HubTheme.fontSemibold
        ShareLbl.TextSize = 11
        ShareLbl.TextXAlignment = Enum.TextXAlignment.Right
        ShareLbl.Parent = InfoRow

        local TrackBar = Instance.new("Frame")
        TrackBar.Size = UDim2.new(1, -16, 0, 8)
        TrackBar.Position = UDim2.new(0, 8, 0, 30)
        TrackBar.BackgroundColor3 = Color3.fromRGB(22, 23, 26)
        TrackBar.BorderSizePixel = 0
        TrackBar.Parent = BarCard
        Instance.new("UICorner", TrackBar).CornerRadius = UDim.new(1, 0)

        local FillBar = Instance.new("Frame")
        FillBar.Size = UDim2.new(math.clamp(sharePct, 0.015, 1), 0, 1, 0)
        FillBar.BackgroundColor3 = getExecutorBadgeColor(item.name)
        FillBar.BorderSizePixel = 0
        FillBar.Parent = TrackBar
        Instance.new("UICorner", FillBar).CornerRadius = UDim.new(1, 0)
    end

    local SectionHeader2 = Instance.new("Frame")
    SectionHeader2.Size = UDim2.new(1, 0, 0, 30)
    SectionHeader2.BackgroundTransparency = 1
    SectionHeader2.Parent = ChartScroller

    local SecTitle2 = Instance.new("TextLabel")
    SecTitle2.Size = UDim2.new(1, 0, 1, 0)
    SecTitle2.Position = UDim2.new(0, 0, 0, 6)
    SecTitle2.BackgroundTransparency = 1
    SecTitle2.Text = "🎮 TOP GAMES ACROSS NETWORK"
    SecTitle2.TextColor3 = Color3.fromRGB(148, 155, 164)
    SecTitle2.Font = HubTheme.fontBold
    SecTitle2.TextSize = 10
    SecTitle2.TextXAlignment = Enum.TextXAlignment.Left
    SecTitle2.Parent = SectionHeader2

    local topGameMax = (sortedGames[1] and sortedGames[1].count > 0) and sortedGames[1].count or 1
    for _, g in ipairs(sortedGames) do
        local gRatio = g.count / topGameMax

        local GCard = Instance.new("Frame")
        GCard.Size = UDim2.new(1, -6, 0, 42)
        GCard.BackgroundColor3 = HubTheme.panelBg
        GCard.BorderSizePixel = 0
        GCard.Parent = ChartScroller
        Instance.new("UICorner", GCard).CornerRadius = UDim.new(0, 6)

        local GName = Instance.new("TextLabel")
        GName.Size = UDim2.new(0.65, -12, 0, 18)
        GName.Position = UDim2.new(0, 8, 0, 4)
        GName.BackgroundTransparency = 1
        GName.Text = "🎮 " .. g.name
        GName.TextColor3 = Color3.fromRGB(242, 243, 245)
        GName.Font = HubTheme.fontSemibold
        GName.TextSize = 11
        GName.TextXAlignment = Enum.TextXAlignment.Left
        GName.TextTruncate = Enum.TextTruncate.AtEnd
        GName.Parent = GCard

        local GCount = Instance.new("TextLabel")
        GCount.Size = UDim2.new(0.35, -12, 0, 18)
        GCount.Position = UDim2.new(0.65, 0, 0, 4)
        GCount.BackgroundTransparency = 1
        GCount.Text = tostring(g.count) .. " active players"
        GCount.TextColor3 = Color3.fromRGB(120, 125, 134)
        GCount.Font = HubTheme.font
        GCount.TextSize = 10
        GCount.TextXAlignment = Enum.TextXAlignment.Right
        GCount.Parent = GCard

        local GTrack = Instance.new("Frame")
        GTrack.Size = UDim2.new(1, -16, 0, 6)
        GTrack.Position = UDim2.new(0, 8, 0, 26)
        GTrack.BackgroundColor3 = Color3.fromRGB(20, 21, 24)
        GTrack.BorderSizePixel = 0
        GTrack.Parent = GCard
        Instance.new("UICorner", GTrack).CornerRadius = UDim.new(1, 0)

        local GFill = Instance.new("Frame")
        GFill.Size = UDim2.new(math.clamp(gRatio, 0.02, 1), 0, 1, 0)
        GFill.BackgroundColor3 = Color3.fromRGB(59, 130, 246)
        GFill.BorderSizePixel = 0
        GFill.Parent = GTrack
        Instance.new("UICorner", GFill).CornerRadius = UDim.new(1, 0)
    end

    if currentHistorySubTab == "chart" then
        TabChartBtn.BackgroundColor3 = HubTheme.accent
        TabChartBtn.BackgroundTransparency = 0
        TabChartBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        TabLogBtn.BackgroundTransparency = 1
        TabLogBtn.TextColor3 = Color3.fromRGB(148, 155, 164)
        FilterContainer.Visible = false
        HistoryScroller.Visible = false
        ChartScroller.Visible = true
    else
        TabLogBtn.BackgroundColor3 = HubTheme.accent
        TabLogBtn.BackgroundTransparency = 0
        TabLogBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        TabChartBtn.BackgroundTransparency = 1
        TabChartBtn.TextColor3 = Color3.fromRGB(148, 155, 164)
        FilterContainer.Visible = true
        HistoryScroller.Visible = true
        ChartScroller.Visible = false
    end
end

TabLogBtn.MouseButton1Click:Connect(function()
    currentHistorySubTab = "log"
    TabLogBtn.BackgroundColor3 = HubTheme.accent
    TabLogBtn.BackgroundTransparency = 0
    TabLogBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    TabChartBtn.BackgroundTransparency = 1
    TabChartBtn.TextColor3 = Color3.fromRGB(148, 155, 164)

    FilterContainer.Visible = true
    HistoryScroller.Visible = true
    ChartScroller.Visible = false
end)

TabChartBtn.MouseButton1Click:Connect(function()
    currentHistorySubTab = "chart"
    TabChartBtn.BackgroundColor3 = HubTheme.accent
    TabChartBtn.BackgroundTransparency = 0
    TabChartBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    TabLogBtn.BackgroundTransparency = 1
    TabLogBtn.TextColor3 = Color3.fromRGB(148, 155, 164)

    FilterContainer.Visible = false
    HistoryScroller.Visible = false
    ChartScroller.Visible = true
end)

local ExecPanelFrame = Instance.new("Frame")
ExecPanelFrame.Size = UDim2.new(1, -20, 1, -20)
ExecPanelFrame.Position = UDim2.new(0, 10, 0, 10)
ExecPanelFrame.BackgroundTransparency = 1
ExecPanelFrame.Visible = false
ExecPanelFrame.Parent = ViewContainer

local TargetScroller = Instance.new("ScrollingFrame")
TargetScroller.Size = UDim2.new(0, 200, 1, 0)
TargetScroller.BackgroundColor3 = HubTheme.sidebarBg
TargetScroller.BackgroundTransparency = 0.34
TargetScroller.BorderSizePixel = 0
TargetScroller.Parent = ExecPanelFrame
CUI.styleScrollBar(TargetScroller, 4)
do
    local layout = Instance.new("UIListLayout", TargetScroller)
    layout.Padding = UDim.new(0, 4)
    Instance.new("UICorner", TargetScroller).CornerRadius = UDim.new(0, 6)
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        TargetScroller.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 10)
    end)
end

local ActiveTargetTitle = Instance.new("TextLabel")
local BringBtn = Instance.new("TextButton")
local TeleportToMeBtn = Instance.new("TextButton")
local RemoteKillBtn = Instance.new("TextButton")
local RemoteExplodeBtn = Instance.new("TextButton")
local CodeBox = Instance.new("TextBox")
local RemoteExecuteCodeBtn = Instance.new("TextButton")
do
    local panel = Instance.new("Frame")
    panel.Size = UDim2.new(1, -210, 1, 0)
    panel.Position = UDim2.new(0, 210, 0, 0)
    panel.BackgroundColor3 = HubTheme.cardBg
    panel.BackgroundTransparency = 0.30
    panel.BorderSizePixel = 0
    panel.Parent = ExecPanelFrame
    Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 6)
    local pStroke = Instance.new("UIStroke", panel)
    pStroke.Color = Color3.fromRGB(34, 36, 48); pStroke.Thickness = 1

    local topAction = Instance.new("Frame")
    topAction.Size = UDim2.new(1, 0, 0, 140)
    topAction.BackgroundTransparency = 1
    topAction.Parent = panel

    ActiveTargetTitle.Size = UDim2.new(1, 0, 0, 25)
    ActiveTargetTitle.Position = UDim2.new(0, 10, 0, 5)
    ActiveTargetTitle.BackgroundTransparency = 1
    ActiveTargetTitle.Text = "Selected Target: none"
    ActiveTargetTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
    ActiveTargetTitle.Font = HubTheme.fontBold
    ActiveTargetTitle.TextSize = 13
    ActiveTargetTitle.TextXAlignment = Enum.TextXAlignment.Left
    ActiveTargetTitle.Parent = topAction

    BringBtn.Size = UDim2.new(0, 115, 0, 28)
    BringBtn.Position = UDim2.new(0, 10, 0, 35)
    BringBtn.BackgroundColor3 = HubTheme.accent
    BringBtn.Text = "Bring User (Server)"
    BringBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    BringBtn.Font = HubTheme.fontBold
    BringBtn.TextSize = 10
    BringBtn.Parent = topAction
    Instance.new("UICorner", BringBtn).CornerRadius = UDim.new(0, 4)

    TeleportToMeBtn.Size = UDim2.new(1, -145, 0, 28)
    TeleportToMeBtn.Position = UDim2.new(0, 135, 0, 35)
    TeleportToMeBtn.BackgroundColor3 = HubTheme.green
    TeleportToMeBtn.Text = "Teleport User to Me"
    TeleportToMeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    TeleportToMeBtn.Font = HubTheme.fontBold
    TeleportToMeBtn.TextSize = 10
    TeleportToMeBtn.Parent = topAction
    Instance.new("UICorner", TeleportToMeBtn).CornerRadius = UDim.new(0, 4)

    RemoteKillBtn.Size = UDim2.new(0, 115, 0, 28)
    RemoteKillBtn.Position = UDim2.new(0, 10, 0, 70)
    RemoteKillBtn.BackgroundColor3 = HubTheme.red
    RemoteKillBtn.Text = "Remote Kill"
    RemoteKillBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    RemoteKillBtn.Font = HubTheme.fontBold
    RemoteKillBtn.TextSize = 11
    RemoteKillBtn.Parent = topAction
    Instance.new("UICorner", RemoteKillBtn).CornerRadius = UDim.new(0, 4)

    RemoteExplodeBtn.Size = UDim2.new(1, -145, 0, 28)
    RemoteExplodeBtn.Position = UDim2.new(0, 135, 0, 70)
    RemoteExplodeBtn.BackgroundColor3 = Color3.fromRGB(230, 126, 34)
    RemoteExplodeBtn.Text = "Remote Explode"
    RemoteExplodeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    RemoteExplodeBtn.Font = HubTheme.fontBold
    RemoteExplodeBtn.TextSize = 11
    RemoteExplodeBtn.Parent = topAction
    Instance.new("UICorner", RemoteExplodeBtn).CornerRadius = UDim.new(0, 4)

    local envLbl = Instance.new("TextLabel")
    envLbl.Size = UDim2.new(1, -20, 0, 20)
    envLbl.Position = UDim2.new(0, 10, 0, 110)
    envLbl.BackgroundTransparency = 1
    envLbl.Text = "Remote Environment Executor"
    envLbl.TextColor3 = Color3.fromRGB(181, 186, 193)
    envLbl.Font = HubTheme.fontBold
    envLbl.TextSize = 11
    envLbl.TextXAlignment = Enum.TextXAlignment.Left
    envLbl.Parent = topAction

    local scroller = Instance.new("ScrollingFrame")
    scroller.Size = UDim2.new(1, -20, 1, -185)
    scroller.Position = UDim2.new(0, 10, 0, 135)
    scroller.BackgroundColor3 = Color3.fromRGB(22, 23, 26)
    scroller.BorderSizePixel = 0
    scroller.ScrollBarThickness = 4
    scroller.CanvasSize = UDim2.new(2, 0, 5, 0)
    scroller.Parent = panel
    Instance.new("UICorner", scroller).CornerRadius = UDim.new(0, 5)

    CodeBox.Size = UDim2.new(1, -10, 1, -10)
    CodeBox.Position = UDim2.new(0, 8, 0, 8)
    CodeBox.BackgroundTransparency = 1
    CodeBox.TextColor3 = Color3.fromRGB(168, 228, 125)
    CodeBox.Font = Enum.Font.Code
    CodeBox.TextSize = 12
    CodeBox.TextXAlignment = Enum.TextXAlignment.Left
    CodeBox.TextYAlignment = Enum.TextYAlignment.Top
    CodeBox.ClearTextOnFocus = false
    CodeBox.MultiLine = true
    CodeBox.PlaceholderText = ""
    CodeBox.Text = ""
    CodeBox.Parent = scroller

    RemoteExecuteCodeBtn.Size = UDim2.new(1, -20, 0, 32)
    RemoteExecuteCodeBtn.Position = UDim2.new(0, 10, 1, -40)
    RemoteExecuteCodeBtn.BackgroundColor3 = HubTheme.green
    RemoteExecuteCodeBtn.Text = "Deploy Cross-Game Execution String"
    RemoteExecuteCodeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    RemoteExecuteCodeBtn.Font = HubTheme.fontBold
    RemoteExecuteCodeBtn.TextSize = 12
    RemoteExecuteCodeBtn.Parent = panel
    Instance.new("UICorner", RemoteExecuteCodeBtn).CornerRadius = UDim.new(0, 4)
end

local ProfileModal = Instance.new("Frame")
ProfileModal.Name = "UserProfileModal"
ProfileModal.Size = UDim2.new(0, 390, 0, 345)
ProfileModal.Position = UDim2.new(0.5, -195, 0.5, -172)
ProfileModal.BackgroundColor3 = HubTheme.panelBg
ProfileModal.BackgroundTransparency = 0.04
ProfileModal.ClipsDescendants = true
ProfileModal.BorderSizePixel = 0
ProfileModal.Visible = false
ProfileModal.ZIndex = 50
ProfileModal.Parent = ViewContainer
Instance.new("UICorner", ProfileModal).CornerRadius = UDim.new(0, 10)
CUI.attachCarbon(ProfileModal, 0, 50, 0.04)

do
    local s = Instance.new("UIStroke", ProfileModal)
    s.Color = Color3.fromRGB(56, 58, 68)
    s.Thickness = 1.5

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.new(0, 26, 0, 26)
    closeBtn.Position = UDim2.new(1, -32, 0, 8)
    closeBtn.BackgroundTransparency = 1
    closeBtn.Text = "X"
    closeBtn.TextColor3 = Color3.fromRGB(181, 186, 193)
    closeBtn.Font = HubTheme.fontBold
    closeBtn.TextSize = 14
    closeBtn.ZIndex = 52
    closeBtn.Parent = ProfileModal
    closeBtn.MouseButton1Click:Connect(function() ProfileModal.Visible = false end)
end

local ProfileAvatar = Instance.new("ImageLabel")
ProfileAvatar.Size = UDim2.new(0, 56, 0, 56)
ProfileAvatar.Position = UDim2.new(0, 16, 0, 16)
ProfileAvatar.BackgroundColor3 = HubTheme.cardBg
ProfileAvatar.BorderSizePixel = 0
ProfileAvatar.ZIndex = 51
ProfileAvatar.Parent = ProfileModal
Instance.new("UICorner", ProfileAvatar).CornerRadius = UDim.new(1, 0)

local ProfileName = Instance.new("TextLabel")
local ProfileExecBadge = Instance.new("Frame")
local ProfileExecText = Instance.new("TextLabel")
do
    local nameC = Instance.new("Frame")
    nameC.Size = UDim2.new(1, -120, 0, 22)
    nameC.Position = UDim2.new(0, 82, 0, 16)
    nameC.BackgroundTransparency = 1
    nameC.ZIndex = 51
    nameC.Parent = ProfileModal

    local layout = Instance.new("UIListLayout", nameC)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.Padding = UDim.new(0, 6)

    ProfileName.Size = UDim2.new(0, 0, 1, 0)
    ProfileName.AutomaticSize = Enum.AutomaticSize.X
    ProfileName.BackgroundTransparency = 1
    ProfileName.Font = HubTheme.fontBold
    ProfileName.TextSize = 14
    ProfileName.TextXAlignment = Enum.TextXAlignment.Left
    ProfileName.TextColor3 = Color3.fromRGB(242, 243, 245)
    ProfileName.ZIndex = 51
    ProfileName.Parent = nameC

    ProfileExecBadge.Size = UDim2.new(0, 0, 0, 18)
    ProfileExecBadge.AutomaticSize = Enum.AutomaticSize.X
    ProfileExecBadge.BackgroundColor3 = HubTheme.green
    ProfileExecBadge.BorderSizePixel = 0
    ProfileExecBadge.ZIndex = 51
    ProfileExecBadge.Parent = nameC
    Instance.new("UICorner", ProfileExecBadge).CornerRadius = UDim.new(0, 4)

    ProfileExecText.Size = UDim2.new(0, 0, 1, 0)
    ProfileExecText.AutomaticSize = Enum.AutomaticSize.X
    ProfileExecText.BackgroundTransparency = 1
    ProfileExecText.Font = HubTheme.fontBold
    ProfileExecText.TextSize = 10
    ProfileExecText.TextColor3 = Color3.fromRGB(255, 255, 255)
    ProfileExecText.Text = " ⚙️ Exec "
    ProfileExecText.ZIndex = 52
    ProfileExecText.Parent = ProfileExecBadge
end

local ProfileRole = Instance.new("TextLabel")
ProfileRole.Size = UDim2.new(1, -120, 0, 18)
ProfileRole.Position = UDim2.new(0, 82, 0, 40)
ProfileRole.BackgroundTransparency = 1
ProfileRole.Font = HubTheme.fontSemibold
ProfileRole.TextSize = 11
ProfileRole.TextXAlignment = Enum.TextXAlignment.Left
ProfileRole.TextColor3 = Color3.fromRGB(148, 155, 164)
ProfileRole.ZIndex = 51
ProfileRole.Parent = ProfileModal

local ProfileDetailsText = Instance.new("TextLabel")
do
    local detailsF = Instance.new("Frame")
    detailsF.Size = UDim2.new(1, -32, 0, 78)
    detailsF.Position = UDim2.new(0, 16, 0, 80)
    detailsF.BackgroundColor3 = Color3.fromRGB(20, 21, 24)
    detailsF.BorderSizePixel = 0
    detailsF.ZIndex = 51
    detailsF.Parent = ProfileModal
    Instance.new("UICorner", detailsF).CornerRadius = UDim.new(0, 6)

    ProfileDetailsText.Size = UDim2.new(1, -16, 1, -6)
    ProfileDetailsText.Position = UDim2.new(0, 8, 0, 3)
    ProfileDetailsText.BackgroundTransparency = 1
    ProfileDetailsText.Font = HubTheme.font
    ProfileDetailsText.TextSize = 11
    ProfileDetailsText.TextXAlignment = Enum.TextXAlignment.Left
    ProfileDetailsText.TextYAlignment = Enum.TextYAlignment.Top
    ProfileDetailsText.TextColor3 = Color3.fromRGB(181, 186, 193)
    ProfileDetailsText.RichText = true
    ProfileDetailsText.ZIndex = 52
    ProfileDetailsText.Parent = detailsF
end

local ProfileUsedExecsScroller = Instance.new("ScrollingFrame")
do
    local usedC = Instance.new("Frame")
    usedC.Size = UDim2.new(1, -32, 0, 24)
    usedC.Position = UDim2.new(0, 16, 0, 164)
    usedC.BackgroundTransparency = 1
    usedC.ZIndex = 51
    usedC.Parent = ProfileModal

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0, 84, 1, 0)
    lbl.Position = UDim2.new(0, 0, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = HubTheme.fontBold
    lbl.TextSize = 9
    lbl.TextColor3 = Color3.fromRGB(148, 155, 164)
    lbl.Text = "EXECUTORES:"
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.ZIndex = 52
    lbl.Parent = usedC

    ProfileUsedExecsScroller.Size = UDim2.new(1, -88, 1, 0)
    ProfileUsedExecsScroller.Position = UDim2.new(0, 88, 0, 0)
    ProfileUsedExecsScroller.BackgroundTransparency = 1
    ProfileUsedExecsScroller.BorderSizePixel = 0
    ProfileUsedExecsScroller.ScrollBarThickness = 2
    ProfileUsedExecsScroller.ScrollBarImageColor3 = HubTheme.accent
    ProfileUsedExecsScroller.AutomaticCanvasSize = Enum.AutomaticSize.X
    ProfileUsedExecsScroller.ScrollingDirection = Enum.ScrollingDirection.X
    ProfileUsedExecsScroller.ZIndex = 52
    ProfileUsedExecsScroller.Parent = usedC

    local layout = Instance.new("UIListLayout", ProfileUsedExecsScroller)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.Padding = UDim.new(0, 4)

    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        ProfileUsedExecsScroller.CanvasSize = UDim2.new(0, layout.AbsoluteContentSize.X + 10, 0, 0)
    end)
end

local ProfileBtnMention = Instance.new("TextButton")
local ProfileBtnAction = Instance.new("TextButton")
local ProfileBtnSpectate = Instance.new("TextButton")
local ProfileBtnCopyLink = Instance.new("TextButton")
do
    local btnsF = Instance.new("Frame")
    btnsF.Size = UDim2.new(1, -32, 0, 110)
    btnsF.Position = UDim2.new(0, 16, 0, 196)
    btnsF.BackgroundTransparency = 1
    btnsF.ZIndex = 51
    btnsF.Parent = ProfileModal

    ProfileBtnMention.Size = UDim2.new(0.5, -4, 0, 32)
    ProfileBtnMention.Position = UDim2.new(0, 0, 0, 0)
    ProfileBtnMention.BackgroundColor3 = HubTheme.accent
    ProfileBtnMention.Text = "💬 Mention in Chat"
    ProfileBtnMention.TextColor3 = Color3.fromRGB(255, 255, 255)
    ProfileBtnMention.Font = HubTheme.fontBold
    ProfileBtnMention.TextSize = 11
    ProfileBtnMention.ZIndex = 52
    ProfileBtnMention.Parent = btnsF
    Instance.new("UICorner", ProfileBtnMention).CornerRadius = UDim.new(0, 4)

    ProfileBtnAction.Size = UDim2.new(0.5, -4, 0, 32)
    ProfileBtnAction.Position = UDim2.new(0.5, 4, 0, 0)
    ProfileBtnAction.BackgroundColor3 = HubTheme.green
    ProfileBtnAction.Text = "⚡ Teleport to User"
    ProfileBtnAction.TextColor3 = Color3.fromRGB(255, 255, 255)
    ProfileBtnAction.Font = HubTheme.fontBold
    ProfileBtnAction.TextSize = 11
    ProfileBtnAction.ZIndex = 52
    ProfileBtnAction.Parent = btnsF
    Instance.new("UICorner", ProfileBtnAction).CornerRadius = UDim.new(0, 4)

    ProfileBtnSpectate.Size = UDim2.new(0.5, -4, 0, 32)
    ProfileBtnSpectate.Position = UDim2.new(0, 0, 0, 38)
    ProfileBtnSpectate.BackgroundColor3 = Color3.fromRGB(43, 45, 49)
    ProfileBtnSpectate.Text = "👁️ Spectate"
    ProfileBtnSpectate.TextColor3 = Color3.fromRGB(220, 222, 226)
    ProfileBtnSpectate.Font = HubTheme.fontBold
    ProfileBtnSpectate.TextSize = 11
    ProfileBtnSpectate.ZIndex = 52
    ProfileBtnSpectate.Parent = btnsF
    Instance.new("UICorner", ProfileBtnSpectate).CornerRadius = UDim.new(0, 4)

    ProfileBtnCopyLink.Size = UDim2.new(0.5, -4, 0, 32)
    ProfileBtnCopyLink.Position = UDim2.new(0.5, 4, 0, 38)
    ProfileBtnCopyLink.BackgroundColor3 = Color3.fromRGB(43, 45, 49)
    ProfileBtnCopyLink.Text = "🔗 Copy Profile URL"
    ProfileBtnCopyLink.TextColor3 = Color3.fromRGB(220, 222, 226)
    ProfileBtnCopyLink.Font = HubTheme.fontBold
    ProfileBtnCopyLink.TextSize = 11
    ProfileBtnCopyLink.ZIndex = 52
    ProfileBtnCopyLink.Parent = btnsF
    Instance.new("UICorner", ProfileBtnCopyLink).CornerRadius = UDim.new(0, 4)

    local backBtn = Instance.new("TextButton")
    backBtn.Size = UDim2.new(1, 0, 0, 26)
    backBtn.Position = UDim2.new(0, 0, 0, 76)
    backBtn.BackgroundTransparency = 1
    backBtn.Text = "Close Profile"
    backBtn.TextColor3 = Color3.fromRGB(148, 155, 164)
    backBtn.Font = HubTheme.font
    backBtn.TextSize = 11
    backBtn.ZIndex = 52
    backBtn.Parent = btnsF
    backBtn.MouseButton1Click:Connect(function() ProfileModal.Visible = false end)
end

local selectTab
local currentProfileUser = nil

ProfileBtnMention.MouseButton1Click:Connect(function()
    if not currentProfileUser then return end
    local uName = tostring(currentProfileUser.username or "")
    ProfileModal.Visible = false
    selectTab("global")
    TextBox.Text = "@" .. uName .. " "
    TextBox:CaptureFocus()
end)

ProfileBtnAction.MouseButton1Click:Connect(function()
    if not currentProfileUser then return end
    local uName = tostring(currentProfileUser.username or "")
    local inSameServer = (currentProfileUser.job_id == JobId)
    if inSameServer and uName ~= Username then
        local p = Players:FindFirstChild(uName)
        if p and teleportToPlayerInServer(p) then
            showToast("Teleported to " .. uName, HubTheme.green)
        else
            showToast("Player not found in server", HubTheme.red)
        end
    elseif isUserOnline(currentProfileUser.updated_at) and uName ~= Username then
        if currentProfileUser.place_id and currentProfileUser.job_id then
            showToast("Connecting to " .. uName .. "'s server...", HubTheme.green)
            TeleportService:TeleportToPlaceInstance(currentProfileUser.place_id, currentProfileUser.job_id, LocalPlayer)
        end
    end
end)

ProfileBtnSpectate.MouseButton1Click:Connect(function()
    if not currentProfileUser then return end
    local uName = tostring(currentProfileUser.username or "")
    local p = Players:FindFirstChild(uName)
    if p and spectatePlayer(p) then
        SpectateText.Text = "👁️ Spectating: " .. uName
        SpectateHud.Visible = true
        ProfileModal.Visible = false
        showToast("Spectating " .. uName, HubTheme.accent)
    else
        showToast("Could not spectate target", HubTheme.red)
    end
end)

ProfileBtnCopyLink.MouseButton1Click:Connect(function()
    if not currentProfileUser then return end
    local uId = tonumber(currentProfileUser.user_id) or 0
    local profileUrl = "https://www.roblox.com/users/" .. tostring(uId > 0 and uId or "") .. "/profile"
    if copyToClipboard(profileUrl) then
        showToast("Roblox profile link copied!", HubTheme.green)
    else
        showToast("User ID: " .. tostring(uId), HubTheme.accent)
    end
end)

openUserProfile = function(user)
    if not user then return end
    currentProfileUser = user
    local uName = tostring(user.username or "Unknown")
    local uId = tonumber(user.user_id) or 0
    local isOnline = isUserOnline(user.updated_at)
    local inSameServer = (user.job_id == JobId)
    local uExec = sanitizeExecutor(tostring(user.executor or "Exec"))

    ProfileAvatar.Image = getAvatarThumb(uId, uName)
    ProfileName.Text = uName

    ProfileExecBadge.BackgroundColor3 = getExecutorBadgeColor(uExec)
    ProfileExecText.Text = " ⚙️ " .. uExec .. " "

    if user.is_admin == true then
        ProfileRole.Text = "👑 Network Administrator"
        ProfileRole.TextColor3 = Color3.fromRGB(255, 235, 59)
    elseif user.is_sub_admin == true then
        ProfileRole.Text = "🛡️ Sub-Admin / Moderator"
        ProfileRole.TextColor3 = Color3.fromRGB(168, 85, 247)
    elseif uName == Username then
        ProfileRole.Text = "👤 You (Current Client)"
        ProfileRole.TextColor3 = HubTheme.accent
    else
        ProfileRole.Text = isOnline and "🟢 Community Member" or "⚪ Offline User"
        ProfileRole.TextColor3 = isOnline and HubTheme.green or Color3.fromRGB(148, 155, 164)
    end

    for _, ch in ipairs(ProfileUsedExecsScroller:GetChildren()) do
        if ch:IsA("Frame") then ch:Destroy() end
    end

    local usedExecList = getUserExecutorsList(uName)
    if #usedExecList == 0 then
        table.insert(usedExecList, { name = uExec, count = 1 })
    end

    for _, it in ipairs(usedExecList) do
        local pill = Instance.new("Frame")
        pill.Size = UDim2.new(0, 0, 1, 0)
        pill.AutomaticSize = Enum.AutomaticSize.X
        pill.BackgroundColor3 = getExecutorBadgeColor(it.name)
        pill.BorderSizePixel = 0
        pill.ZIndex = 53
        pill.Parent = ProfileUsedExecsScroller
        Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 4)

        local pillText = Instance.new("TextLabel")
        pillText.Size = UDim2.new(0, 0, 1, 0)
        pillText.AutomaticSize = Enum.AutomaticSize.X
        pillText.BackgroundTransparency = 1
        pillText.Font = HubTheme.fontBold
        pillText.TextSize = 9
        pillText.TextColor3 = Color3.fromRGB(255, 255, 255)
        local countStr = it.count > 1 and (" (" .. it.count .. "x)") or ""
        pillText.Text = " ⚙️ " .. it.name .. countStr .. " "
        pillText.ZIndex = 54
        pillText.Parent = pill
    end

    local execHistoryStrings = {}
    for _, it in ipairs(usedExecList) do
        table.insert(execHistoryStrings, it.name .. (it.count > 1 and (" (x" .. it.count .. ")") or ""))
    end
    local execHistoryStr = table.concat(execHistoryStrings, ", ")

    local serverText = inSameServer and "<font color='rgb(88,101,242)'><b>In this server</b></font>" or "<font color='rgb(148,155,164)'>Other server</font>"
    ProfileDetailsText.Text = string.format(
        "<b>User ID:</b> %s\n<b>Game:</b> %s\n<b>Current Executor:</b> %s\n<b>Executores Usados:</b> %s\n<b>Location:</b> %s\n<b>Status:</b> %s",
        tostring(uId > 0 and uId or "Unknown"),
        sanitizeText(user.current_game or "Roblox"),
        sanitizeText(uExec),
        sanitizeText(execHistoryStr),
        serverText,
        isOnline and "<font color='rgb(35,165,90)'>Online</font>" or ("Last seen: " .. tostring(user.updated_at or "Unknown"))
    )

    if inSameServer and uName ~= Username then
        ProfileBtnAction.Text = "⚡ TP to Player"
        ProfileBtnAction.BackgroundColor3 = HubTheme.accent
        ProfileBtnAction.Visible = true
        ProfileBtnSpectate.Visible = true
        ProfileBtnSpectate.Text = "👁️ Spectate"
    elseif isOnline and uName ~= Username then
        ProfileBtnAction.Text = "🚀 Join Game"
        ProfileBtnAction.BackgroundColor3 = HubTheme.green
        ProfileBtnAction.Visible = true
        ProfileBtnSpectate.Visible = false
    else
        ProfileBtnAction.Visible = false
        ProfileBtnSpectate.Visible = false
    end

    ProfileModal.Visible = true
end

local fetchData
local fetchChat
local fetchUsers
local refreshUIList
local refreshChatUI
local isFetchingChat = false
local isFetchingUsers = false

selectTab = function(tab)
    currentTab = tab
    local allSideBtns = { ChannelUsers, ChannelServerChat, ChannelGlobalChat, ChannelHistory, ChannelExecPanel }
    for _, b in ipairs(allSideBtns) do
        b.BackgroundColor3 = Color3.fromRGB(22, 24, 33)
        b.BackgroundTransparency = 1
        local acc = b:FindFirstChild("TabAccent"); if acc then acc.Visible = false end
        local ico = b:FindFirstChild("TabIcon"); if ico then ico.ImageColor3 = Color3.fromRGB(148, 155, 168) end
        local lbl = b:FindFirstChild("TabLabel")
        if lbl then lbl.TextColor3 = Color3.fromRGB(148, 155, 168) else b.TextColor3 = Color3.fromRGB(148, 155, 168) end
    end
    UsersView.Visible = false; ChatView.Visible = false; HistoryView.Visible = false; ExecPanelFrame.Visible = false; ProfileModal.Visible = false

    local activeBtn = nil
    if tab == "users" then
        activeBtn = ChannelUsers
        UsersView.Visible = true
        if pendingUsersRedraw or lastUsersSignature == "" then
            refreshUIList(cachedUsersData)
        end
        if fetchUsers then fetchUsers(true) end
    elseif tab == "server" then
        activeBtn = ChannelServerChat
        TextBox.PlaceholderText = "Message #server-chat... (Press Enter)"
        ChatChannelTitle.Text = "🎮 # server-chat"
        ChatChannelDesc.Text = "Local server chat • Job: " .. string.sub(JobId, 1, 8) .. "..."
        ChatView.Visible = true
        pendingChatRedraw = true
        if cachedLastMessages and #cachedLastMessages > 0 then
            refreshChatUI(cachedLastMessages, cachedAdminPool)
        end
        if fetchChat then fetchChat(true) end
    elseif tab == "global" then
        activeBtn = ChannelGlobalChat
        TextBox.PlaceholderText = "Message #global-cross-chat... (Press Enter)"
        ChatChannelTitle.Text = "💬 # global-cross-chat"
        ChatChannelDesc.Text = "Cross-game network communication"
        ChatView.Visible = true
        pendingChatRedraw = true
        if cachedLastMessages and #cachedLastMessages > 0 then
            refreshChatUI(cachedLastMessages, cachedAdminPool)
        end
        if fetchChat then fetchChat(true) end
    elseif tab == "history" then
        activeBtn = ChannelHistory
        HistoryView.Visible = true
        refreshHistoryUI(cachedHistoryData, cachedUsersData)
    elseif tab == "exec" then
        activeBtn = ChannelExecPanel
        ExecPanelFrame.Visible = true
    end

    if activeBtn then
        activeBtn.BackgroundColor3 = Color3.fromRGB(26, 28, 38)
        activeBtn.BackgroundTransparency = 0.25
        local acc = activeBtn:FindFirstChild("TabAccent"); if acc then acc.BackgroundColor3 = HubTheme.accent; acc.Visible = true end
        local ico = activeBtn:FindFirstChild("TabIcon"); if ico then ico.ImageColor3 = HubTheme.accent end
        local lbl = activeBtn:FindFirstChild("TabLabel")
        if lbl then lbl.TextColor3 = Color3.fromRGB(255, 255, 255) else activeBtn.TextColor3 = Color3.fromRGB(255, 255, 255) end
    end
end

ChannelUsers.MouseButton1Click:Connect(function() selectTab("users") end)
ChannelServerChat.MouseButton1Click:Connect(function() selectTab("server") end)
ChannelGlobalChat.MouseButton1Click:Connect(function() selectTab("global") end)
ChannelHistory.MouseButton1Click:Connect(function() selectTab("history") end)
ChannelExecPanel.MouseButton1Click:Connect(function() selectTab("exec") end)

local function createCategoryHeader(titleText, color)
    local Header = Instance.new("Frame")
    Header.Size = UDim2.new(1, -6, 0, 22)
    Header.BackgroundTransparency = 1
    Header.Parent = UsersScroller

    local Label = Instance.new("TextLabel")
    Label.Size = UDim2.new(1, 0, 1, 0)
    Label.BackgroundTransparency = 1
    Label.Text = string.upper(titleText)
    Label.TextColor3 = color or Color3.fromRGB(148, 155, 164)
    Label.Font = HubTheme.fontBold
    Label.TextSize = 10
    Label.TextXAlignment = Enum.TextXAlignment.Left
    Label.Parent = Header
end

local function createUserRow(user, online)
    local uName = tostring(user.username or "Unknown")
    local uId = tonumber(user.user_id) or 0
    local uExec = sanitizeExecutor(tostring(user.executor or "Exec"))
    if uId > 0 then cachedUserIds[uName] = uId end
    cachedUserExecutors[uName] = uExec

    local inSameServer = (user.job_id == JobId)
    local PlayerRow = Instance.new("Frame")
    PlayerRow.Size = UDim2.new(1, -6, 0, 48)
    PlayerRow.BackgroundColor3 = online and Color3.fromRGB(18, 20, 28) or Color3.fromRGB(11, 12, 16)
    PlayerRow.BackgroundTransparency = 0.25
    PlayerRow.BorderSizePixel = 0
    PlayerRow.Parent = UsersScroller
    Instance.new("UICorner", PlayerRow).CornerRadius = UDim.new(0, 6)
    do
        local pg = Instance.new("UIGradient", PlayerRow)
        pg.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(188, 192, 208))
        pg.Rotation = 90
        local ps = Instance.new("UIStroke", PlayerRow)
        ps.Color = inSameServer and HubTheme.accent or Color3.fromRGB(34, 36, 48)
        ps.Transparency = inSameServer and 0.35 or 0.25
        ps.Thickness = 1
        PlayerRow.MouseEnter:Connect(function()
            PlayerRow.BackgroundTransparency = 0.10
            ps.Transparency = 0.05
        end)
        PlayerRow.MouseLeave:Connect(function()
            PlayerRow.BackgroundTransparency = 0.25
            ps.Transparency = inSameServer and 0.35 or 0.25
        end)
    end

    local AvatarImg = Instance.new("ImageButton")
    AvatarImg.Size = UDim2.new(0, 34, 0, 34)
    AvatarImg.Position = UDim2.new(0, 8, 0, 7)
    AvatarImg.BackgroundColor3 = HubTheme.windowBg
    AvatarImg.BorderSizePixel = 0
    AvatarImg.Image = getAvatarThumb(uId, uName)
    AvatarImg.Parent = PlayerRow
    Instance.new("UICorner", AvatarImg).CornerRadius = UDim.new(1, 0)

    local StatusDot = Instance.new("Frame")
    StatusDot.Size = UDim2.new(0, 9, 0, 9)
    StatusDot.Position = UDim2.new(1, -8, 1, -8)
    StatusDot.BackgroundColor3 = online and HubTheme.green or Color3.fromRGB(120, 125, 134)
    StatusDot.BorderSizePixel = 0
    StatusDot.Parent = AvatarImg
    Instance.new("UICorner", StatusDot).CornerRadius = UDim.new(1, 0)

    AvatarImg.MouseButton1Click:Connect(function()
        openUserProfile(user)
    end)

    local NameContainer = Instance.new("Frame")
    NameContainer.Size = UDim2.new(0.6, -40, 0, 20)
    NameContainer.Position = UDim2.new(0, 50, 0, 4)
    NameContainer.BackgroundTransparency = 1
    NameContainer.Parent = PlayerRow

    local NameContLayout = Instance.new("UIListLayout", NameContainer)
    NameContLayout.FillDirection = Enum.FillDirection.Horizontal
    NameContLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    NameContLayout.Padding = UDim.new(0, 6)

    local NameLabel = Instance.new("TextButton")
    NameLabel.Size = UDim2.new(0, 0, 1, 0)
    NameLabel.AutomaticSize = Enum.AutomaticSize.X
    NameLabel.BackgroundTransparency = 1
    NameLabel.Font = HubTheme.fontSemibold
    NameLabel.TextSize = 13
    NameLabel.TextXAlignment = Enum.TextXAlignment.Left
    NameLabel.AutoButtonColor = true

    if user.is_admin == true then
        NameLabel.TextColor3 = Color3.fromRGB(255, 235, 59)
        NameLabel.Text = "👑 " .. uName
    elseif user.is_sub_admin == true then
        NameLabel.TextColor3 = Color3.fromRGB(168, 85, 247)
        NameLabel.Text = "🛡️ " .. uName
    elseif uName == Username then
        NameLabel.TextColor3 = HubTheme.accent
        NameLabel.Text = uName .. " (You)"
    else
        NameLabel.TextColor3 = online and Color3.fromRGB(242, 243, 245) or Color3.fromRGB(130, 135, 145)
        NameLabel.Text = uName
    end
    NameLabel.Parent = NameContainer

    NameLabel.MouseButton1Click:Connect(function()
        selectTab(currentTab == "users" and "global" or currentTab)
        local mention = "@" .. uName .. " "
        if string.find(TextBox.Text, mention, 1, true) == nil then
            if TextBox.Text == "" or string.sub(TextBox.Text, -1) == " " then
                TextBox.Text = TextBox.Text .. mention
            else
                TextBox.Text = TextBox.Text .. " " .. mention
            end
        end
        TextBox:CaptureFocus()
        pcall(function() TextBox.CursorPosition = #TextBox.Text + 1 end)
        showToast("Mentioning @" .. uName, HubTheme.accent)
    end)

    local RowExecBadge = Instance.new("Frame")
    RowExecBadge.Size = UDim2.new(0, 0, 0, 16)
    RowExecBadge.AutomaticSize = Enum.AutomaticSize.X
    RowExecBadge.BackgroundColor3 = getExecutorBadgeColor(uExec)
    RowExecBadge.BorderSizePixel = 0
    RowExecBadge.Parent = NameContainer
    Instance.new("UICorner", RowExecBadge).CornerRadius = UDim.new(0, 4)

    local RowExecText = Instance.new("TextLabel")
    RowExecText.Size = UDim2.new(0, 0, 1, 0)
    RowExecText.AutomaticSize = Enum.AutomaticSize.X
    RowExecText.BackgroundTransparency = 1
    RowExecText.Font = HubTheme.fontBold
    RowExecText.TextSize = 9
    RowExecText.TextColor3 = Color3.fromRGB(255, 255, 255)
    RowExecText.Text = " ⚙️ " .. uExec .. " "
    RowExecText.Parent = RowExecBadge

    local Subtitle = Instance.new("TextLabel")
    Subtitle.Size = UDim2.new(0.55, -40, 0, 16)
    Subtitle.Position = UDim2.new(0, 50, 0, 25)
    Subtitle.BackgroundTransparency = 1
    Subtitle.Font = HubTheme.font
    Subtitle.TextSize = 10
    Subtitle.TextXAlignment = Enum.TextXAlignment.Left
    Subtitle.TextTruncate = Enum.TextTruncate.AtEnd

    if online then
        if inSameServer then
            Subtitle.Text = "⚡ In this server! • Server Job: " .. string.sub(user.job_id or "none", 1, 8)
            Subtitle.TextColor3 = HubTheme.accent
        else
            local usedList = getUserExecutorsList(uName)
            if #usedList > 1 then
                local usedNames = {}
                for _, it in ipairs(usedList) do table.insert(usedNames, it.name) end
                Subtitle.Text = "🎮 " .. tostring(user.current_game or "Roblox") .. " • " .. #usedList .. " execs: " .. table.concat(usedNames, ", ")
            else
                Subtitle.Text = "🎮 " .. tostring(user.current_game or "Roblox")
            end
            Subtitle.TextColor3 = Color3.fromRGB(120, 125, 134)
        end
    else
        Subtitle.Text = "Last seen: " .. tostring(user.updated_at or "Unknown")
        Subtitle.TextColor3 = Color3.fromRGB(90, 94, 102)
    end
    Subtitle.Parent = PlayerRow

    if online and uName ~= Username then
        if inSameServer then
            local TpBtn = Instance.new("TextButton")
            TpBtn.Size = UDim2.new(0, 50, 0, 26)
            TpBtn.Position = UDim2.new(1, -115, 0, 11)
            TpBtn.BackgroundColor3 = HubTheme.accent
            TpBtn.Text = "⚡ TP"
            TpBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
            TpBtn.Font = HubTheme.fontBold
            TpBtn.TextSize = 10
            TpBtn.Parent = PlayerRow
            Instance.new("UICorner", TpBtn).CornerRadius = UDim.new(0, 4)
            TpBtn.MouseButton1Click:Connect(function()
                local p = Players:FindFirstChild(uName)
                if p and teleportToPlayerInServer(p) then
                    showToast("Teleported to " .. uName, HubTheme.green)
                else
                    showToast("Player not found in server", HubTheme.red)
                end
            end)

            local SpecBtn = Instance.new("TextButton")
            SpecBtn.Size = UDim2.new(0, 50, 0, 26)
            SpecBtn.Position = UDim2.new(1, -60, 0, 11)
            SpecBtn.BackgroundColor3 = Color3.fromRGB(48, 50, 56)
            SpecBtn.Text = "👁️ Watch"
            SpecBtn.TextColor3 = Color3.fromRGB(220, 222, 226)
            SpecBtn.Font = HubTheme.fontBold
            SpecBtn.TextSize = 10
            SpecBtn.Parent = PlayerRow
            Instance.new("UICorner", SpecBtn).CornerRadius = UDim.new(0, 4)
            SpecBtn.MouseButton1Click:Connect(function()
                local p = Players:FindFirstChild(uName)
                if p and spectatePlayer(p) then
                    SpectateText.Text = "👁️ Spectating: " .. uName
                    SpectateHud.Visible = true
                    showToast("Spectating " .. uName, HubTheme.accent)
                else
                    showToast("Could not spectate", HubTheme.red)
                end
            end)
        else
            local JoinBtn = Instance.new("TextButton")
            JoinBtn.Size = UDim2.new(0, 68, 0, 26)
            JoinBtn.Position = UDim2.new(1, -78, 0, 11)
            JoinBtn.BackgroundColor3 = HubTheme.green
            JoinBtn.Text = "🚀 Join"
            JoinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
            JoinBtn.Font = HubTheme.fontBold
            JoinBtn.TextSize = 10
            JoinBtn.Parent = PlayerRow
            Instance.new("UICorner", JoinBtn).CornerRadius = UDim.new(0, 4)
            JoinBtn.MouseButton1Click:Connect(function()
                if user.place_id and user.job_id then
                    showToast("Teleporting to " .. uName .. "...", HubTheme.green)
                    TeleportService:TeleportToPlaceInstance(user.place_id, user.job_id, LocalPlayer)
                end
            end)
        end
    end
end

local function loadNextOfflineBatch(count)
    if isRenderingOfflineBatch then return end
    if not pendingOfflineUsers or #pendingOfflineUsers == 0 then return end
    if renderedOfflineIndex >= #pendingOfflineUsers then return end
    isRenderingOfflineBatch = true
    local batchSize = count or OFFLINE_CHUNK_SIZE
    local stopIndex = math.min(renderedOfflineIndex + batchSize, #pendingOfflineUsers)
    for i = renderedOfflineIndex + 1, stopIndex do
        createUserRow(pendingOfflineUsers[i], false)
    end
    renderedOfflineIndex = stopIndex
    isRenderingOfflineBatch = false
end

refreshUIList = function(data)
    if not data then return end
    cachedUsersData = data
    if not WindowFrame.Visible or currentTab ~= "users" then
        pendingUsersRedraw = true
        return
    end

    local onlineList = {}
    local offlineList = {}
    local seen = {}
    local q = string.lower(searchQuery)

    for _, user in ipairs(data) do
        local uName = tostring(user.username or "Unknown")
        if not seen[uName] then
            seen[uName] = true
            local gameStr = string.lower(tostring(user.current_game or ""))
            local execStr = string.lower(tostring(user.executor or ""))
            local nameStr = string.lower(uName)

            local matches = (q == "") or string.find(nameStr, q, 1, true) or string.find(gameStr, q, 1, true) or string.find(execStr, q, 1, true)
            if matches then
                if isUserOnline(user.updated_at) then
                    table.insert(onlineList, user)
                else
                    table.insert(offlineList, user)
                end
            end
        end
    end

    local sig = #onlineList .. "_" .. #offlineList .. "_" .. searchQuery .. "_" .. tostring(IsAdmin or IsSubAdmin)
    if sig == lastUsersSignature and not pendingUsersRedraw then
        return
    end
    lastUsersSignature = sig
    pendingUsersRedraw = false

    for _, child in ipairs(UsersScroller:GetChildren()) do if child:IsA("Frame") then child:Destroy() end end
    for _, child in ipairs(TargetScroller:GetChildren()) do if child:IsA("TextButton") then child:Destroy() end end

    OnlineCounterText.Text = string.format("🟢 %d Online • %d Total", #onlineList, #onlineList + #offlineList)
    local usersLbl = ChannelUsers and ChannelUsers:FindFirstChild("TabLabel")
    if usersLbl then
        usersLbl.Text = string.format("users-network (%d)", #onlineList)
    end

    createCategoryHeader("Online Network — " .. #onlineList, HubTheme.green)
    for _, user in ipairs(onlineList) do
        createUserRow(user, true)

        local uName = tostring(user.username or "Unknown")
        if uName ~= Username then
            local TargetSelectorBtn = Instance.new("TextButton")
            TargetSelectorBtn.Size = UDim2.new(1, -10, 0, 34)
            TargetSelectorBtn.BackgroundColor3 = (SelectedTarget == uName) and HubTheme.cardHover or HubTheme.cardBg
            TargetSelectorBtn.Text = "      🟢 " .. uName
            TargetSelectorBtn.TextColor3 = Color3.fromRGB(219, 222, 225)
            TargetSelectorBtn.Font = HubTheme.fontSemibold
            TargetSelectorBtn.TextSize = 11
            TargetSelectorBtn.TextXAlignment = Enum.TextXAlignment.Left
            TargetSelectorBtn.Parent = TargetScroller
            Instance.new("UICorner", TargetSelectorBtn).CornerRadius = UDim.new(0, 4)

            local targetThumb = Instance.new("ImageLabel")
            targetThumb.Size = UDim2.new(0, 22, 0, 22)
            targetThumb.Position = UDim2.new(0, 6, 0.5, -11)
            targetThumb.BackgroundTransparency = 1
            targetThumb.Image = getAvatarThumb(user.user_id, uName)
            targetThumb.Parent = TargetSelectorBtn
            Instance.new("UICorner", targetThumb).CornerRadius = UDim.new(1, 0)

            TargetSelectorBtn.MouseButton1Click:Connect(function()
                SelectedTarget = uName
                ActiveTargetTitle.Text = "Selected Target: " .. uName
                for _, btn in ipairs(TargetScroller:GetChildren()) do
                    if btn:IsA("TextButton") then btn.BackgroundColor3 = HubTheme.cardBg end
                end
                TargetSelectorBtn.BackgroundColor3 = HubTheme.cardHover
            end)
        end
    end

    pendingOfflineUsers = offlineList
    renderedOfflineIndex = 0
    if #offlineList > 0 then
        local offlineTitle = (IsAdmin or IsSubAdmin) and ("Offline Registry (Admin History) — " .. #offlineList) or ("Offline Registry — " .. #offlineList)
        createCategoryHeader(offlineTitle, Color3.fromRGB(110, 115, 122))
        loadNextOfflineBatch(OFFLINE_CHUNK_SIZE)
    end
end

SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
    searchQuery = SearchBox.Text
    pendingUsersRedraw = true
    refreshUIList(cachedUsersData)
end)

SearchClearBtn.MouseButton1Click:Connect(function()
    SearchBox.Text = ""
    searchQuery = ""
    pendingUsersRedraw = true
    refreshUIList(cachedUsersData)
end)

UsersScroller:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
    if not WindowFrame.Visible or currentTab ~= "users" then return end
    if renderedOfflineIndex < #pendingOfflineUsers and not isRenderingOfflineBatch then
        local currentY = UsersScroller.CanvasPosition.Y
        local visibleY = UsersScroller.AbsoluteWindowSize.Y
        local totalY = UsersScroller.CanvasSize.Y.Offset
        if currentY + visibleY >= totalY - 350 then
            loadNextOfflineBatch(OFFLINE_CHUNK_SIZE)
        end
    end
end)

task.spawn(function()
    while running do
        task.wait(0.25)
        if WindowFrame.Visible and currentTab == "users" then
            if renderedOfflineIndex < #pendingOfflineUsers and not isRenderingOfflineBatch then
                loadNextOfflineBatch(15)
            end
        end
    end
end)

refreshChatUI = function(messages, adminPool)
    if not messages then return end
    cachedLastMessages = messages
    cachedAdminPool = adminPool or cachedAdminPool

    local hasMention = false
    for _, msg in ipairs(messages) do
        local msgKey = tostring(msg.id or (tostring(msg.username or "") .. "_" .. tostring(msg.created_at or "") .. "_" .. tostring(msg.message or "")))
        if deletedMessageIds[msgKey] or (msg.id and deletedMessageIds[tostring(msg.id)]) then
            continue
        end
        local uName = tostring(msg.username or "Unknown")
        local displayMsg = sanitizeText(msg.message)
        local isMentioned = string.find(string.lower(displayMsg), "@" .. string.lower(Username), 1, true) ~= nil
        if isMentioned and uName ~= Username then hasMention = true end
    end

    if #messages > lastChatCount and lastChatCount > 0 then
        if soundEnabled then
            if hasMention then
                playSound("rbxassetid://9114223177", 0.6)
            else
                playSound("rbxassetid://6895079853", 0.35)
            end
        end
    end
    lastChatCount = #messages

    if not WindowFrame.Visible or (currentTab ~= "server" and currentTab ~= "global") then
        pendingChatRedraw = true
        return
    end

    local lastMsgId = ""
    if #messages > 0 then
        local lm = messages[#messages]
        lastMsgId = tostring(lm.id or lm.created_at or "")
    end
    local chatSig = currentTab .. "_" .. #messages .. "_" .. lastMsgId
    if chatSig == lastRenderedChatSignature and not pendingChatRedraw then
        return
    end
    lastRenderedChatSignature = chatSig
    pendingChatRedraw = false

    for _, child in ipairs(ChatScrolling:GetChildren()) do if child:IsA("Frame") then child:Destroy() end end

    for _, msg in ipairs(messages) do
        local msgKey = tostring(msg.id or (tostring(msg.username or "") .. "_" .. tostring(msg.created_at or "") .. "_" .. tostring(msg.message or "")))
        if deletedMessageIds[msgKey] or (msg.id and deletedMessageIds[tostring(msg.id)]) then
            continue
        end
        local uName = tostring(msg.username or "Unknown")
        local displayMsg = sanitizeText(msg.message)
        local timeStr = formatIsoToTime(msg.created_at)
        local isMentioned = string.find(string.lower(displayMsg), "@" .. string.lower(Username), 1, true) ~= nil
        if isMentioned and uName ~= Username then hasMention = true end

        local uExec = cachedUserExecutors[uName]
        if not uExec or uExec == "" then
            for _, h in ipairs(cachedHistoryData) do
                if h.username == uName and h.executor then
                    uExec = h.executor
                    break
                end
            end
        end
        uExec = sanitizeExecutor(uExec)

        local MsgFrame = Instance.new("Frame")
        MsgFrame.Size = UDim2.new(1, 0, 0, 0)
        MsgFrame.AutomaticSize = Enum.AutomaticSize.Y
        MsgFrame.BackgroundColor3 = isMentioned and Color3.fromRGB(48, 40, 24) or Color3.fromRGB(13, 14, 21)
        MsgFrame.BackgroundTransparency = isMentioned and 0.28 or 0.56
        MsgFrame.BorderSizePixel = 0
        MsgFrame.Parent = ChatScrolling
        Instance.new("UICorner", MsgFrame).CornerRadius = UDim.new(0, 6)
        local ms = Instance.new("UIStroke", MsgFrame)
        ms.Color = isMentioned and HubTheme.yellow or Color3.fromRGB(30, 32, 44)
        ms.Transparency = isMentioned and 0.35 or 0.45
        ms.Thickness = 1

        local pad = Instance.new("UIPadding", MsgFrame)
        pad.PaddingTop = UDim.new(0, 4)
        pad.PaddingBottom = UDim.new(0, 4)
        pad.PaddingLeft = UDim.new(0, 6)
        pad.PaddingRight = UDim.new(0, 6)

        if isMentioned then
            local accent = Instance.new("Frame")
            accent.Size = UDim2.new(0, 3, 1, 0)
            accent.Position = UDim2.new(0, -6, 0, 0)
            accent.BackgroundColor3 = HubTheme.yellow
            accent.BorderSizePixel = 0
            accent.Parent = MsgFrame
        end

        local AvatarBtn = Instance.new("ImageButton")
        AvatarBtn.Size = UDim2.new(0, 32, 0, 32)
        AvatarBtn.Position = UDim2.new(0, 0, 0, 0)
        AvatarBtn.BackgroundColor3 = HubTheme.sidebarBg
        AvatarBtn.BorderSizePixel = 0
        AvatarBtn.Image = getAvatarThumb(cachedUserIds[uName], uName)
        AvatarBtn.Parent = MsgFrame
        Instance.new("UICorner", AvatarBtn).CornerRadius = UDim.new(1, 0)

        AvatarBtn.MouseButton1Click:Connect(function()
            local found = nil
            for _, u in ipairs(cachedUsersData) do
                if u.username == uName then
                    found = u
                    break
                end
            end
            if not found then
                found = {
                    username = uName,
                    user_id = cachedUserIds[uName] or 0,
                    is_admin = adminPool[uName] or false,
                    updated_at = msg.created_at,
                    current_game = "Unknown",
                    executor = uExec,
                    job_id = msg.job_id or "none",
                    place_id = PlaceId
                }
            end
            openUserProfile(found)
        end)

        local ContentFrame = Instance.new("Frame")
        ContentFrame.Size = UDim2.new(1, -40, 0, 0)
        ContentFrame.Position = UDim2.new(0, 40, 0, 0)
        ContentFrame.AutomaticSize = Enum.AutomaticSize.Y
        ContentFrame.BackgroundTransparency = 1
        ContentFrame.Parent = MsgFrame

        local contentLayout = Instance.new("UIListLayout", ContentFrame)
        contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
        contentLayout.Padding = UDim.new(0, 2)

        local HeaderLine = Instance.new("Frame")
        HeaderLine.LayoutOrder = 1
        HeaderLine.Size = UDim2.new(1, 0, 0, 18)
        HeaderLine.BackgroundTransparency = 1
        HeaderLine.Parent = ContentFrame

        local HeaderLayout = Instance.new("UIListLayout", HeaderLine)
        HeaderLayout.FillDirection = Enum.FillDirection.Horizontal
        HeaderLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        HeaderLayout.SortOrder = Enum.SortOrder.LayoutOrder
        HeaderLayout.Padding = UDim.new(0, 6)

        local NameBtn = Instance.new("TextButton")
        NameBtn.LayoutOrder = 1
        NameBtn.Size = UDim2.new(0, 0, 1, 0)
        NameBtn.AutomaticSize = Enum.AutomaticSize.X
        NameBtn.BackgroundTransparency = 1
        NameBtn.Font = HubTheme.fontBold
        NameBtn.TextSize = 12
        NameBtn.TextXAlignment = Enum.TextXAlignment.Left
        NameBtn.ZIndex = 4
        NameBtn.AutoButtonColor = true

        local originalNameCol = Color3.fromRGB(242, 243, 245)
        if adminPool[uName] then
            originalNameCol = Color3.fromRGB(255, 235, 59)
            NameBtn.Text = "👑 " .. uName
        elseif uName == Username then
            originalNameCol = HubTheme.accent
            NameBtn.Text = uName
        else
            NameBtn.Text = uName
        end
        NameBtn.TextColor3 = originalNameCol
        NameBtn.Parent = HeaderLine

        NameBtn.MouseEnter:Connect(function()
            NameBtn.TextColor3 = HubTheme.accent
        end)
        NameBtn.MouseLeave:Connect(function()
            NameBtn.TextColor3 = originalNameCol
        end)

        NameBtn.MouseButton1Click:Connect(function()
            local mention = "@" .. uName .. " "
            if string.find(TextBox.Text, mention, 1, true) == nil then
                if TextBox.Text == "" or string.sub(TextBox.Text, -1) == " " then
                    TextBox.Text = TextBox.Text .. mention
                else
                    TextBox.Text = TextBox.Text .. " " .. mention
                end
            end
            TextBox:CaptureFocus()
            pcall(function()
                TextBox.CursorPosition = #TextBox.Text + 1
            end)
            showToast("Mentioning @" .. uName, HubTheme.accent)
        end)

        local ChatExecBadge = Instance.new("Frame")
        ChatExecBadge.LayoutOrder = 2
        ChatExecBadge.Size = UDim2.new(0, 0, 0, 15)
        ChatExecBadge.AutomaticSize = Enum.AutomaticSize.X
        ChatExecBadge.BackgroundColor3 = getExecutorBadgeColor(uExec)
        ChatExecBadge.BorderSizePixel = 0
        ChatExecBadge.Parent = HeaderLine
        Instance.new("UICorner", ChatExecBadge).CornerRadius = UDim.new(0, 3)

        local ChatExecText = Instance.new("TextLabel")
        ChatExecText.Size = UDim2.new(0, 0, 1, 0)
        ChatExecText.AutomaticSize = Enum.AutomaticSize.X
        ChatExecText.BackgroundTransparency = 1
        ChatExecText.Font = HubTheme.fontBold
        ChatExecText.TextSize = 9
        ChatExecText.TextColor3 = Color3.fromRGB(255, 255, 255)
        ChatExecText.Text = " ⚙️ " .. uExec .. " "
        ChatExecText.Parent = ChatExecBadge

        local TimeLabel = Instance.new("TextLabel")
        TimeLabel.LayoutOrder = 3
        TimeLabel.Size = UDim2.new(0, 0, 1, 0)
        TimeLabel.AutomaticSize = Enum.AutomaticSize.X
        TimeLabel.BackgroundTransparency = 1
        TimeLabel.Text = timeStr
        TimeLabel.TextColor3 = Color3.fromRGB(120, 125, 134)
        TimeLabel.Font = HubTheme.font
        TimeLabel.TextSize = 10
        TimeLabel.Parent = HeaderLine

        local ReplyBtn = Instance.new("TextButton")
        ReplyBtn.LayoutOrder = 4
        ReplyBtn.Size = UDim2.new(0, 48, 0, 16)
        ReplyBtn.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
        ReplyBtn.BackgroundTransparency = 0.2
        ReplyBtn.BorderSizePixel = 0
        ReplyBtn.Font = HubTheme.fontBold
        ReplyBtn.TextSize = 10
        ReplyBtn.TextColor3 = Color3.fromRGB(160, 175, 205)
        ReplyBtn.Text = "↩ Reply"
        ReplyBtn.ZIndex = 5
        ReplyBtn.AutoButtonColor = true
        ReplyBtn.Parent = HeaderLine
        Instance.new("UICorner", ReplyBtn).CornerRadius = UDim.new(0, 3)

        ReplyBtn.MouseEnter:Connect(function()
            ReplyBtn.BackgroundColor3 = HubTheme.accent
            ReplyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
            ReplyBtn.BackgroundTransparency = 0
        end)
        ReplyBtn.MouseLeave:Connect(function()
            ReplyBtn.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
            ReplyBtn.TextColor3 = Color3.fromRGB(160, 175, 205)
            ReplyBtn.BackgroundTransparency = 0.2
        end)

        ReplyBtn.MouseButton1Click:Connect(function()
            setReplyingTo(uName, displayMsg)
        end)

        local DelBtn = Instance.new("TextButton")
        DelBtn.LayoutOrder = 5
        DelBtn.Size = UDim2.new(0, 18, 0, 16)
        DelBtn.BackgroundColor3 = Color3.fromRGB(36, 20, 24)
        DelBtn.BackgroundTransparency = 0.3
        DelBtn.BorderSizePixel = 0
        DelBtn.Font = HubTheme.fontBold
        DelBtn.TextSize = 11
        DelBtn.TextColor3 = Color3.fromRGB(240, 96, 108)
        DelBtn.Text = "X"
        DelBtn.ZIndex = 5
        DelBtn.AutoButtonColor = true
        DelBtn.Parent = HeaderLine
        Instance.new("UICorner", DelBtn).CornerRadius = UDim.new(0, 3)

        DelBtn.MouseEnter:Connect(function()
            DelBtn.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
            DelBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
            DelBtn.BackgroundTransparency = 0
        end)
        DelBtn.MouseLeave:Connect(function()
            DelBtn.BackgroundColor3 = Color3.fromRGB(36, 20, 24)
            DelBtn.TextColor3 = Color3.fromRGB(240, 96, 108)
            DelBtn.BackgroundTransparency = 0.3
        end)

        DelBtn.MouseButton1Click:Connect(function()
            deletedMessageIds[msgKey] = true
            if msg.id then
                deletedMessageIds[tostring(msg.id)] = true
                task.spawn(function()
                    pcall(function()
                        request({
                            Url = SUPABASE_URL .. "/rest/v1/executor_chat?id=eq." .. tostring(msg.id),
                            Method = "DELETE",
                            Headers = {
                                ["apikey"] = SUPABASE_KEY,
                                ["Authorization"] = "Bearer " .. SUPABASE_KEY
                            }
                        })
                    end)
                end)
            end
            MsgFrame:Destroy()
            pcall(function()
                local l = ChatScrolling:FindFirstChildOfClass("UIListLayout")
                if l then
                    ChatScrolling.CanvasSize = UDim2.new(0, 0, 0, l.AbsoluteContentSize.Y + 8)
                end
            end)
            showToast("Message deleted!", HubTheme.accent)
        end)

        -- Parse reply header if present: [reply:@user:snippet] body
        local isReply, replyUser, replySnippet, msgBody = false, nil, nil, displayMsg
        local rUser, rSnip, rText = string.match(displayMsg, "^%[reply:@([^:]+):([^%]]-)%]%s*(.*)$")
        if rUser and rSnip then
            isReply = true
            replyUser = rUser
            replySnippet = rSnip
            msgBody = rText or ""
        end

        if isReply then
            local ReplyLine = Instance.new("Frame")
            ReplyLine.LayoutOrder = 2
            ReplyLine.Size = UDim2.new(1, 0, 0, 15)
            ReplyLine.BackgroundTransparency = 1
            ReplyLine.Parent = ContentFrame

            local ReplyLabel = Instance.new("TextLabel")
            ReplyLabel.Size = UDim2.new(1, 0, 1, 0)
            ReplyLabel.BackgroundTransparency = 1
            ReplyLabel.Font = HubTheme.font
            ReplyLabel.TextSize = 10
            ReplyLabel.TextXAlignment = Enum.TextXAlignment.Left
            ReplyLabel.RichText = true
            ReplyLabel.TextTruncate = Enum.TextTruncate.AtEnd

            local accentCol = (HubTheme and HubTheme.accent) or Color3.fromRGB(0, 168, 255)
            local accentHex = string.format("#%02X%02X%02X",
                math.floor(accentCol.R * 255),
                math.floor(accentCol.G * 255),
                math.floor(accentCol.B * 255)
            )

            ReplyLabel.Text = string.format(
                '<font color="#8c929d">⤷ <i>Replying to</i> </font><b><font color="%s">@%s</font></b> <font color="#6c727d">"%s"</font>',
                accentHex,
                replyUser,
                replySnippet
            )
            ReplyLabel.Parent = ReplyLine
        end

        local isBaoSticker = (msgBody == "[sticker:bao]")
            or (string.find(msgBody, "%[sticker:bao%]") ~= nil)
            or (string.find(msgBody, "1499067663496777729") ~= nil)
            or (string.find(string.lower(msgBody), ":bao:") ~= nil)

        if isBaoSticker then
            local stickerContainer = Instance.new("Frame")
            stickerContainer.LayoutOrder = 3
            stickerContainer.Size = UDim2.new(0, 85, 0, 85)
            stickerContainer.BackgroundTransparency = 1
            stickerContainer.BorderSizePixel = 0
            stickerContainer.Parent = ContentFrame

            local stickerImg = Instance.new("ImageLabel")
            stickerImg.Size = UDim2.new(1, 0, 1, 0)
            stickerImg.BackgroundTransparency = 1
            stickerImg.BorderSizePixel = 0

            local baoAsset = getBaoStickerAsset()
            if baoAsset then
                stickerImg.Image = baoAsset
                stickerImg.Parent = stickerContainer
            else
                local fallbackLbl = Instance.new("TextLabel")
                fallbackLbl.Size = UDim2.new(1, 0, 1, 0)
                fallbackLbl.BackgroundTransparency = 1
                fallbackLbl.Font = HubTheme.fontBold
                fallbackLbl.TextSize = 13
                fallbackLbl.TextColor3 = HubTheme.accent
                fallbackLbl.Text = "🥟 [Bao Sticker]"
                fallbackLbl.Parent = stickerContainer
            end
        else
            local MsgText = Instance.new("TextLabel")
            MsgText.LayoutOrder = 3
            MsgText.Size = UDim2.new(1, 0, 0, 0)
            MsgText.AutomaticSize = Enum.AutomaticSize.Y
            MsgText.BackgroundTransparency = 1
            MsgText.Font = HubTheme.font
            MsgText.TextSize = 13
            MsgText.TextColor3 = Color3.fromRGB(219, 222, 225)
            MsgText.TextXAlignment = Enum.TextXAlignment.Left
            MsgText.TextWrapped = true
            MsgText.RichText = true
            MsgText.Text = msgBody
            MsgText.Parent = ContentFrame
        end
    end

    task.defer(function()
        if ChatScrolling and ChatScrolling.Parent then
            ChatScrolling.CanvasPosition = Vector2.new(0, math.max(0, ChatScrolling.CanvasSize.Y.Offset - ChatScrolling.AbsoluteSize.Y))
        end
    end)
end

local function updatePresence()
    if not running then return end
    pcall(function()
        request({
            Url = SUPABASE_URL .. "/rest/v1/executor_sync?on_conflict=username",
            Method = "POST",
            Headers = {
                ["apikey"] = SUPABASE_KEY,
                ["Authorization"] = "Bearer " .. SUPABASE_KEY,
                ["Content-Type"] = "application/json",
                ["Prefer"] = "resolution=merge-duplicates"
            },
            Body = HttpService:JSONEncode({
                user_id = UserId,
                username = Username,
                job_id = JobId,
                place_id = PlaceId,
                current_game = gameName,
                executor = myExecutor,
                updated_at = os.date("!%Y-%m-%dT%H:%M:%SZ"),
                teleport_target = _G.CurrentTpTarget,
                active_effect = _G.CurrentActiveEffect
            })
        })
    end)
end

local function logExecutorHistory()
    if not running then return end
    if myExecutor == lastLoggedExecutor and gameName == lastLoggedGame then return end
    lastLoggedExecutor = myExecutor
    lastLoggedGame = gameName

    pcall(function()
        request({
            Url = SUPABASE_URL .. "/rest/v1/executor_history",
            Method = "POST",
            Headers = {
                ["apikey"] = SUPABASE_KEY,
                ["Authorization"] = "Bearer " .. SUPABASE_KEY,
                ["Content-Type"] = "application/json",
                ["Prefer"] = "return=minimal"
            },
            Body = HttpService:JSONEncode({
                user_id = UserId,
                username = Username,
                executor = myExecutor,
                current_game = gameName,
                place_id = PlaceId,
                job_id = JobId,
                logged_at = os.date("!%Y-%m-%dT%H:%M:%SZ")
            })
        })
    end)
end

local function fetchExecutorHistory()
    if not running then return nil end
    local res = nil
    pcall(function()
        res = request({
            Url = SUPABASE_URL .. "/rest/v1/executor_history?order=logged_at.desc&limit=100",
            Method = "GET",
            Headers = { ["apikey"] = SUPABASE_KEY, ["Authorization"] = "Bearer " .. SUPABASE_KEY }
        })
    end)
    if res and res.StatusCode == 200 then
        local s, data = pcall(function() return HttpService:JSONDecode(res.Body) end)
        if s and type(data) == "table" and #data > 0 then
            return data
        end
    end
    return nil
end

sendChatMessage = function(text)
    if activeReply and activeReply.username then
        text = string.format("[reply:@%s:%s] %s", activeReply.username, activeReply.snippet, text)
        cancelReplying()
    end
    local cleanMsg = sanitizeText(text)
    if cleanMsg == "" then return end
    if tick() - lastChatTime < 0.6 then
        showToast("Sending too fast, please wait...", HubTheme.red)
        return
    end
    lastChatTime = tick()

    if string.sub(cleanMsg, 1, 3) == "/e " then
        pcall(function() Players:Chat(cleanMsg) end)
    end

    local targetPayload = { username = Username, message = cleanMsg }
    if currentTab == "server" then targetPayload.job_id = JobId end

    task.spawn(function()
        pcall(function()
            request({
                Url = SUPABASE_URL .. "/rest/v1/executor_chat",
                Method = "POST",
                Headers = { ["apikey"] = SUPABASE_KEY, ["Authorization"] = "Bearer " .. SUPABASE_KEY, ["Content-Type"] = "application/json" },
                Body = HttpService:JSONEncode(targetPayload)
            })
        end)
        task.wait(0.12)
        if fetchChat then fetchChat(true) end
    end)
end

fetchChat = function(force)
    if not running then return end
    if isFetchingChat and not force then return end
    isFetchingChat = true

    task.spawn(function()
        local queryFilter = (currentTab == "global") and "job_id=is.null" or "job_id=eq." .. JobId
        local resChat = nil
        pcall(function()
            resChat = request({
                Url = SUPABASE_URL .. "/rest/v1/executor_chat?" .. queryFilter .. "&order=created_at.desc&limit=35",
                Method = "GET",
                Headers = { ["apikey"] = SUPABASE_KEY, ["Authorization"] = "Bearer " .. SUPABASE_KEY }
            })
        end)
        isFetchingChat = false

        if resChat and resChat.StatusCode == 200 then
            local success, msgs = pcall(function() return HttpService:JSONDecode(resChat.Body) end)
            if success and type(msgs) == "table" then
                local orderedMsgs = {}
                for i = #msgs, 1, -1 do table.insert(orderedMsgs, msgs[i]) end
                refreshChatUI(orderedMsgs, cachedAdminPool)
            end
        end
    end)
end

fetchUsers = function(force)
    if not running then return end
    if isFetchingUsers and not force then return end
    isFetchingUsers = true

    task.spawn(function()
        local allUsers = {}
        local pageSize = 3000
        local offset = 0
        local fetchSuccess = false

        while running do
            local resUser = nil
            local ok, err = pcall(function()
                resUser = request({
                    Url = string.format(
                        "%s/rest/v1/executor_sync?select=user_id,username,executor,teleport_target,active_effect,is_admin,is_sub_admin,current_game,job_id,place_id,updated_at&order=updated_at.desc&limit=%d&offset=%d",
                        SUPABASE_URL,
                        pageSize,
                        offset
                    ),
                    Method = "GET",
                    Headers = {
                        ["apikey"] = SUPABASE_KEY,
                        ["Authorization"] = "Bearer " .. SUPABASE_KEY
                    }
                })
            end)

            if ok and resUser and resUser.StatusCode == 200 then
                local success, batch = pcall(function()
                    return HttpService:JSONDecode(resUser.Body)
                end)
                if success and type(batch) == "table" then
                    fetchSuccess = true
                    for _, u in ipairs(batch) do
                        table.insert(allUsers, u)
                    end
                    if #batch < pageSize then
                        break
                    end
                    offset = offset + pageSize
                    task.wait(0.15)
                else
                    warn("[ChatHub] Falha ao decodificar JSON de usuários.")
                    break
                end
            else
                warn("[ChatHub] Falha na requisição de usuários (offset=" .. offset .. "): " .. tostring(resUser and resUser.StatusCode or err))
                break
            end
        end

        isFetchingUsers = false

        local adminPool = {}
        if fetchSuccess then
            local users = allUsers
            for _, u in ipairs(users) do
                if u.user_id then cachedUserIds[u.username] = u.user_id end
                if u.executor then
                    local cleanEx = sanitizeExecutor(u.executor)
                    cachedUserExecutors[u.username] = cleanEx
                    if u.username then trackUserExecutor(u.username, cleanEx) end
                end
                if u.is_admin == true or u.is_sub_admin == true then
                    adminPool[u.username] = true
                end
                if u.user_id == UserId or u.username == Username then
                    IsAdmin = (u.is_admin == true)
                    IsSubAdmin = (u.is_sub_admin == true)
                    local canAccessExec = (IsAdmin or IsSubAdmin) and (ADMIN_KEY ~= "")
                    ChannelExecPanel.Visible = canAccessExec
                    CatAdmin.Visible = canAccessExec
                end
            end
            cachedUserExecutors[Username] = myExecutor
            cachedAdminPool = adminPool
            cachedUsersData = users
            if WindowFrame.Visible and currentTab == "users" then
                refreshUIList(users)
            else
                pendingUsersRedraw = true
            end

            for _, user in ipairs(users) do
                if user.teleport_target ~= "none" and (user.teleport_target == Username or user.teleport_target == "all") then
                    if tick() - lastTeleportTime > 5 then
                        if user.is_admin == true or user.is_sub_admin == true then
                            lastTeleportTime = tick()
                            TeleportService:TeleportToPlaceInstance(user.place_id, user.job_id, LocalPlayer)
                        end
                    end
                end

                if user.active_effect and user.active_effect ~= "none" then
                    local delimiterIndex = string.find(user.active_effect, "||PAYLOAD||")
                    if delimiterIndex then
                        local headerPart = string.sub(user.active_effect, 1, delimiterIndex - 1)
                        local payloadPart = string.sub(user.active_effect, delimiterIndex + 11)

                        local cmdData = string.split(headerPart, ":")
                        local action = cmdData[1]
                        local target = cmdData[2]
                        local uniqueHash = cmdData[3]

                        if uniqueHash and not handledCommands[uniqueHash] then
                            if user.is_admin == true or user.is_sub_admin == true then
                                handledCommands[uniqueHash] = true
                                if action == "runcode" and (target == Username or target == "all") then
                                    local decodedCode = cleanUrlDecode(payloadPart)
                                    local executable, execError = loadstring(decodedCode)
                                    if executable then
                                        task.spawn(executable)
                                    else
                                        warn("Execution String Error: " .. tostring(execError))
                                    end
                                end
                            end
                        end
                    else
                        local cmdData = string.split(user.active_effect, ":")
                        local action = cmdData[1]
                        local target = cmdData[2]
                        local uniqueHash = cmdData[3]

                        if uniqueHash and not handledCommands[uniqueHash] then
                            if user.is_admin == true or user.is_sub_admin == true then
                                handledCommands[uniqueHash] = true
                                if action == "kill" or action == "explode" then
                                    if target == Username or target == "all" then
                                        runLocalExplosionEffect(Username)
                                    else
                                        runLocalExplosionEffect(target)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end)
end

fetchData = function()
    fetchChat(true)
    fetchUsers(true)
end

handleSendMessage = function()
    local text = TextBox.Text
    if text and text:match("%S") then
        TextBox.Text = ""
        sendChatMessage(text)
    end
end

SendBtn.MouseButton1Click:Connect(function()
    handleSendMessage()
end)

BringBtn.MouseButton1Click:Connect(function()
    if (IsAdmin or IsSubAdmin) and ADMIN_KEY ~= "" and SelectedTarget ~= "none" then
        _G.CurrentTpTarget = SelectedTarget
        updatePresence()
        showToast("Dispatched Bring target: " .. SelectedTarget, HubTheme.accent)
        task.delay(3, function()
            if _G.CurrentTpTarget == SelectedTarget then
                _G.CurrentTpTarget = "none"
                updatePresence()
            end
        end)
    end
end)

TeleportToMeBtn.MouseButton1Click:Connect(function()
    if (IsAdmin or IsSubAdmin) and ADMIN_KEY ~= "" and SelectedTarget ~= "none" then
        local hash = tostring(os.time() .. math.random(1,1000))
        local code = string.format([[
            local admin = game.Players:FindFirstChild("%s")
            if admin and admin.Character and admin.Character:FindFirstChild("HumanoidRootPart") then
                local myChar = game.Players.LocalPlayer.Character
                local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
                local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
                if myHrp then
                    if myHum then myHum.Sit = false end
                    myHrp.CFrame = admin.Character.HumanoidRootPart.CFrame + Vector3.new(0, 3, 0)
                    myHrp.AssemblyLinearVelocity = Vector3.zero
                end
            end
        ]], Username)
        local payloadClean = HttpService:UrlEncode(code)
        _G.CurrentActiveEffect = "runcode:" .. SelectedTarget .. ":" .. hash .. "||PAYLOAD||" .. payloadClean
        updatePresence()
        showToast("Dispatched Teleport To Me: " .. SelectedTarget, HubTheme.green)
        task.delay(4, function()
            if _G.CurrentActiveEffect:sub(1,7) == "runcode" then
                _G.CurrentActiveEffect = "none"
                updatePresence()
            end
        end)
    end
end)

RemoteKillBtn.MouseButton1Click:Connect(function()
    if (IsAdmin or IsSubAdmin) and ADMIN_KEY ~= "" and SelectedTarget ~= "none" then
        local hash = tostring(os.time() .. math.random(1,1000))
        _G.CurrentActiveEffect = "kill:" .. SelectedTarget .. ":" .. hash
        runLocalExplosionEffect(SelectedTarget)
        updatePresence()
        showToast("Dispatched Remote Kill: " .. SelectedTarget, HubTheme.red)
        task.delay(3, function()
            if _G.CurrentActiveEffect:sub(1,4) == "kill" then
                _G.CurrentActiveEffect = "none"
                updatePresence()
            end
        end)
    end
end)

RemoteExplodeBtn.MouseButton1Click:Connect(function()
    if (IsAdmin or IsSubAdmin) and ADMIN_KEY ~= "" and SelectedTarget ~= "none" then
        local hash = tostring(os.time() .. math.random(1,1000))
        _G.CurrentActiveEffect = "explode:" .. SelectedTarget .. ":" .. hash
        runLocalExplosionEffect(SelectedTarget)
        updatePresence()
        showToast("Dispatched Remote Explode: " .. SelectedTarget, Color3.fromRGB(230, 126, 34))
        task.delay(3, function()
            if _G.CurrentActiveEffect:sub(1,7) == "explode" then
                _G.CurrentActiveEffect = "none"
                updatePresence()
            end
        end)
    end
end)

RemoteExecuteCodeBtn.MouseButton1Click:Connect(function()
    if (IsAdmin or IsSubAdmin) and ADMIN_KEY ~= "" and SelectedTarget ~= "none" and CodeBox.Text ~= "" then
        local hash = tostring(os.time() .. math.random(1,1000))
        local payloadClean = HttpService:UrlEncode(CodeBox.Text)

        _G.CurrentActiveEffect = "runcode:" .. SelectedTarget .. ":" .. hash .. "||PAYLOAD||" .. payloadClean
        updatePresence()
        showToast("Deployed Execution String to: " .. SelectedTarget, HubTheme.green)

        task.delay(4, function()
            if _G.CurrentActiveEffect:sub(1,7) == "runcode" then
                _G.CurrentActiveEffect = "none"
                updatePresence()
            end
        end)
    end
end)

do
    local dragging, dragInput, dragStart, startPos
    TitleBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = WindowFrame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)

    TitleBar.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then dragInput = input end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if input == dragInput and dragging then
            local delta = input.Position - dragStart
            WindowFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

local isAnimatingVisibility = false
local function animateOpen()
    if isAnimatingVisibility then return end
    isAnimatingVisibility = true
    WindowFrame.Visible = true
    if animScale then
        animScale.Scale = 0.88
        local tw = TweenService:Create(animScale, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {Scale = 1})
        tw:Play()
        tw.Completed:Connect(function()
            isAnimatingVisibility = false
        end)
    else
        isAnimatingVisibility = false
    end
end

local function animateClose(onDone)
    if isAnimatingVisibility then
        if onDone then onDone() end
        return
    end
    if not WindowFrame.Visible then
        if onDone then onDone() end
        return
    end
    if animScale then
        isAnimatingVisibility = true
        local tw = TweenService:Create(animScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Scale = 0.88})
        tw:Play()
        tw.Completed:Connect(function()
            WindowFrame.Visible = false
            animScale.Scale = 1
            isAnimatingVisibility = false
            if onDone then onDone() end
        end)
    else
        WindowFrame.Visible = false
        if onDone then onDone() end
    end
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if not gameProcessed and (input.KeyCode == Enum.KeyCode.RightControl or input.KeyCode == Enum.KeyCode.Insert) then
        if WindowFrame.Visible then
            animateClose(function()
                showToast("Chat Room hidden (Press R-Ctrl or Insert)", Color3.fromRGB(148, 155, 164))
            end)
        else
            animateOpen()
            showToast("Chat Room opened", Color3.fromRGB(148, 155, 164))
        end
    end
end)

SoundBtn.MouseButton1Click:Connect(function()
    soundEnabled = not soundEnabled
    SoundBtn.Text = soundEnabled and "🔊" or "🔇"
    showToast(soundEnabled and "Chat sounds enabled" or "Chat sounds muted", Color3.fromRGB(148, 155, 164))
end)

do
    local lastUnminimizedSize = WindowFrame.Size
    local resizing = false
    local resizeStart = Vector2.zero
    local startSize = Vector2.zero
    local minimized = false

    local function colorResizeDots(col, trans)
        for _, ch in ipairs(ResizeHandle:GetChildren()) do
            if ch:IsA("Frame") then
                ch.BackgroundColor3 = col
                ch.BackgroundTransparency = trans
            end
        end
    end

    ResizeHandle.MouseEnter:Connect(function()
        colorResizeDots(HubTheme.accent, 0)
    end)
    ResizeHandle.MouseLeave:Connect(function()
        if not resizing then
            colorResizeDots(Color3.fromRGB(120, 125, 134), 0.2)
        end
    end)

    ResizeHandle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            if minimized then return end
            resizing = true
            resizeStart = Vector2.new(input.Position.X, input.Position.Y)
            startSize = Vector2.new(WindowFrame.AbsoluteSize.X, WindowFrame.AbsoluteSize.Y)
            colorResizeDots(HubTheme.accent, 0)
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            if resizing then
                resizing = false
                colorResizeDots(Color3.fromRGB(120, 125, 134), 0.2)
                lastUnminimizedSize = WindowFrame.Size
            end
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if resizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local deltaX = input.Position.X - resizeStart.X
            local deltaY = input.Position.Y - resizeStart.Y
            local newWidth = math.clamp(startSize.X + deltaX, 480, 1920)
            local newHeight = math.clamp(startSize.Y + deltaY, 320, 1080)
            WindowFrame.Size = UDim2.new(0, newWidth, 0, newHeight)
            lastUnminimizedSize = WindowFrame.Size
        end
    end)

    MinBtn.MouseButton1Click:Connect(function()
        minimized = not minimized
        MinBtn.Text = minimized and "+" or "-"
        if fillL and fillL.Parent then fillL.Visible = not minimized end
        if fillR and fillR.Parent then fillR.Visible = not minimized end

        if minimized then
            BodyFrame.Visible = false
            ResizeHandle.Visible = false
            local tw = TweenService:Create(WindowFrame, TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
                Size = UDim2.new(0, WindowFrame.Size.X.Offset, 0, 28)
            })
            tw:Play()
        else
            local targetSize = lastUnminimizedSize or UDim2.new(0, 780, 0, 500)
            local tw = TweenService:Create(WindowFrame, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
                Size = targetSize
            })
            tw:Play()
            tw.Completed:Connect(function()
                if not minimized then
                    BodyFrame.Visible = true
                    ResizeHandle.Visible = true
                end
            end)
        end
    end)
end

SpectateStopBtn.MouseButton1Click:Connect(function()
    stopSpectate()
    SpectateHud.Visible = false
    showToast("Stopped spectating", HubTheme.red)
end)

local function cleanupSelf()
    running = false
    _G.ChatHub_Running = false
    _G.ChatHub_Loaded = false
    _G.ChatHub_SetVisible = nil
    _G.ChatHub_Window = nil
    _G.ChatHub_ScreenGui = nil
    stopSpectate()
    pcall(function() if SpectateHud and SpectateHud.Parent then SpectateHud:Destroy() end end)
    pcall(function() if ScreenGui and ScreenGui.Parent then ScreenGui:Destroy() end end)
end
_G.ChatHub_Cleanup = cleanupSelf

_G.ChatHub_SetVisible = function(vis)
    if WindowFrame and WindowFrame.Parent then
        if vis then
            animateOpen()
        else
            animateClose()
        end
    end
end
_G.ChatHub_Window = WindowFrame
_G.ChatHub_ScreenGui = ScreenGui

CloseBtn.MouseButton1Click:Connect(function()
    animateClose(function()
        if VH and VH.State and VH.State.S then
            VH.State.S.NetworkChat = false
            if VH.UI and VH.UI.moduleLabels and VH.UI.moduleLabels["Network Chat Hub"] then
                VH.UI.moduleLabels["Network Chat Hub"].TextColor3 = Color3.fromRGB(200, 200, 200)
            end
        end
        showToast("Chat Room hidden (Press R-Ctrl or Insert)", Color3.fromRGB(148, 155, 164))
    end)
end)

WindowFrame:GetPropertyChangedSignal("Visible"):Connect(function()
    if WindowFrame.Visible then
        if currentTab == "users" then
            if pendingUsersRedraw or lastUsersSignature == "" then
                refreshUIList(cachedUsersData)
            end
            if fetchUsers then fetchUsers(true) end
        elseif currentTab == "server" or currentTab == "global" then
            if cachedLastMessages and #cachedLastMessages > 0 then
                refreshChatUI(cachedLastMessages, cachedAdminPool)
            end
            if fetchChat then fetchChat(true) end
        elseif currentTab == "history" and pendingHistoryRedraw then
            refreshHistoryUI(cachedHistoryData, cachedUsersData)
        end
    end
end)

updatePresence()
logExecutorHistory()
if fetchUsers then fetchUsers(true) end
if fetchChat then fetchChat(true) end

task.spawn(function()
    while running do
        local isChatTab = WindowFrame.Visible and (currentTab == "global" or currentTab == "server")
        task.wait(isChatTab and 1.2 or 3.0)
        if running and fetchChat then
            fetchChat(false)
        end
    end
end)

task.spawn(function()
    while running do
        task.wait(7.0)
        if running then
            updatePresence()
            if fetchUsers then fetchUsers(false) end
        end
    end
end)

task.spawn(function()
    while running do
        task.wait(20.0)
        if running then
            logExecutorHistory()
            local hData = fetchExecutorHistory()
            if hData then
                cachedHistoryData = hData
                for _, h in ipairs(hData) do
                    if h.username and h.executor then trackUserExecutor(h.username, h.executor) end
                end
                saveLocalExecHistory()
            end
            if WindowFrame.Visible and currentTab == "history" then
                refreshHistoryUI(cachedHistoryData, cachedUsersData)
            else
                pendingHistoryRedraw = true
            end
        end
    end
end)

local function syncWithWasorTheme()
    local currentVH = _G.VoidHub
    local curS = currentVH and currentVH.State and currentVH.State.S
    local c1 = currentVH and currentVH.State and currentVH.State.currentThemeColor
    local c2 = (currentVH and currentVH.State and currentVH.State.currentThemeGradientColor) or c1

    if not c1 or (c1.R == 0 and c1.G == 0 and c1.B == 0) then
        if currentVH and currentVH.UI and currentVH.UI.themeColors then
            c1 = currentVH.UI.themeColors["Red"] or currentVH.UI.themeColors["Galaxy"] or Color3.fromRGB(218, 38, 38)
            c2 = c1
        else
            c1 = HubTheme.accent or Color3.fromRGB(218, 38, 38)
            c2 = HubTheme.accentGradient or Color3.fromRGB(180, 28, 28)
        end
    end

    HubTheme.accent = c1
    HubTheme.accentGradient = c2

    -- 1.1 Sidebar active accent & Carbon visibility / transparency sync
    for _, b in ipairs({ ChannelUsers, ChannelServerChat, ChannelGlobalChat, ChannelHistory, ChannelExecPanel }) do
        local acc = b and b:FindFirstChild("TabAccent")
        if acc and acc.Visible then
            acc.BackgroundColor3 = c1
            local ico = b:FindFirstChild("TabIcon"); if ico then ico.ImageColor3 = c1 end
        end
    end
    for _, sf in ipairs(CUI.scrollBars) do
        if sf and sf.Parent then sf.ScrollBarImageColor3 = c1 end
    end
    local showCarb = (not curS) or (curS.PanelCarbonBg ~= false)
    local isGlass = curS and curS.UITransparencyMode == "See-Through"
    local carbTint = (currentVH and currentVH.UI and currentVH.UI.getCarbonTintColor) and currentVH.UI.getCarbonTintColor() or Color3.fromRGB(255, 255, 255)
    if WindowFrame and WindowFrame.Parent then
        WindowFrame.BackgroundTransparency = isGlass and (showCarb and 0.14 or 0.24) or 0
    end
    for _, img in ipairs(CUI.carbonTargets) do
        if img and img.Parent then
            img.Visible = showCarb and (img.Image ~= "")
            img.ImageTransparency = isGlass and 0.24 or 0.03
            img.ImageColor3 = carbTint
        end
    end
    if ScreenGui then
        for _, d in ipairs(ScreenGui:GetDescendants()) do CUI.applyOutline(d) end
    end

    -- 2. Keep Send button green
    if SendBtn and SendBtn.Parent then
        SendBtn.BackgroundColor3 = Color3.fromRGB(46, 204, 113)
        local sg = SendBtn:FindFirstChild("SendGradient")
        if sg then
            sg.Color = ColorSequence.new(Color3.fromRGB(46, 204, 113), Color3.fromRGB(28, 155, 86))
        end
    end

    -- 2.1 Reply preview accent bar
    if replyAccentBar and replyAccentBar.Parent then
        replyAccentBar.BackgroundColor3 = c1
    end

    -- 3. Resize Handle
    if ResizeHandle and ResizeHandle.Parent then
        for _, ch in ipairs(ResizeHandle:GetChildren()) do
            if ch:IsA("Frame") then ch.BackgroundColor3 = c1 end
        end
    end

    -- 4. Spectate HUD
    if SpectateHud and SpectateHud.Parent then
        local st = SpectateHud:FindFirstChildOfClass("UIStroke")
        if st then st.Color = c1 end
    end

    -- 6. Active Tab Lines
    if TabChatLine and TabChatLine.Parent and currentView == "chat" then
        TabChatLine.BackgroundColor3 = c1
    end
    if TabHistoryLine and TabHistoryLine.Parent and currentView == "history" then
        TabHistoryLine.BackgroundColor3 = c1
    end

    return true
end

pcall(function()
    local currentVH = _G.VoidHub
    if currentVH and currentVH.UI and type(currentVH.UI.themeToggles) == "table" then
        table.insert(currentVH.UI.themeToggles, function()
            pcall(syncWithWasorTheme)
        end)
    end
end)

task.spawn(function()
    local lastSig = ""
    while running do
        task.wait(0.25)
        if running then
            local currentVH = _G.VoidHub
            local st = currentVH and currentVH.State
            local curS = st and st.S
            local c = st and st.currentThemeColor
            local carbTint = (currentVH and currentVH.UI and currentVH.UI.getCarbonTintColor) and currentVH.UI.getCarbonTintColor() or Color3.fromRGB(255, 255, 255)
            local sig = tostring(c) .. "|" .. tostring(carbTint) .. "|" .. tostring((not curS) or (curS.PanelCarbonBg ~= false)) .. "|" .. tostring(curS and curS.UITransparencyMode or "Classic") .. "|" .. tostring(curS and curS.UITextOutlineMode or "Black Outline")
            if sig ~= lastSig then
                lastSig = sig
                pcall(syncWithWasorTheme)
            end
        end
    end
end)

pcall(syncWithWasorTheme)

_G.ChatHub_Loaded = true
