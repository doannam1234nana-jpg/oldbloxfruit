--[[
    Cross Guild Hub (Fixed Soru • Magma Safe Height • Open Inventory • Fruit Dealer Shop)
    Dữ liệu game lấy từ dump: PlaceId 75616037906915 | GameId 10699717804
]]

-- ==========================================
-- 0. HỆ THỐNG AUTO-UNLOAD (DỌN DẸP SCRIPT CŨ)
-- ==========================================
if getgenv().BloxHubCleanup then
    pcall(getgenv().BloxHubCleanup)
end

local ActiveConnections = {}
local ActiveThreads = {}
local CleanupHooks = {}
local HubRunning = true

local function RegisterConnection(conn)
    table.insert(ActiveConnections, conn)
    return conn
end

local function RegisterThread(fn)
    local co = task.spawn(fn)
    table.insert(ActiveThreads, co)
    return co
end

local WindUI = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()
local Window = nil

-- ==========================================
-- 1. CẤU HÌNH & AUTO LƯU / TẢI CONFIG
-- ==========================================
local HttpService = game:GetService("HttpService")
local CONFIG_FOLDER = "CrossGuildWindUI"
local CONFIG_FILE = CONFIG_FOLDER .. "/Config.json"

local DEFAULT_CONFIG = {
    ConfigVersion = 2,

    -- Auto Farm
    AutoFarm = false,
    MoveMode = "TP Thẳng",
    AutoQuest = true,
    AutoAbandon = true,
    UseSpawnFallback = true,
    BringMob = true,
    BringRadius = 160,
    MobHeight = 16.5,
    SafeDodge = true,
    TweenSpeed = 650,
    SelectedWeapon = "Auto",

    -- Fast Attack
    FastAttack = true,
    AttackMethod = "Auto",
    SwapDelay = 0.08,
    AttackScale = 1.0,
    AttackDelay = 0.18,
    AttackReach = 24,
    ComboResetTime = 1.1,
    FinisherDelay = 0,
    StallResync = 2.0,
    ClaimTimeout = 0.6,
    ClaimRetry = 6,

    -- Auto Boss & Auto Saber
    AutoBoss = false,
    AutoAllBosses = false,
    BossQuest = true,
    SelectedBoss = "The Gorilla King",
    BossHeight = 17.5,
    AutoSaber = false,

    -- Auto Rương & Stats
    AutoChest = false,
    ChestMode = "Không TP (Cách cũ)",
    AutoStats = false,
    StatChoices = {"Melee", "Defense"},
    StatAmount = 1,

    -- Trái Ác Quỷ & ESP
    EspFruit = false,

    -- Shop
    AutoRandomFruit = false,
    AutoCandyRandomFruit = false,

    -- Nhân Vật & Hệ Thống
    AutoBuso = true,
    InfEnergy = true,
    InfGeppo = false,
    NoCdSoru = false,
    AntiAfk = true,
    RemoveFog = false
}

local function CloneDefaultConfig()
    local copy = {}
    for k, v in pairs(DEFAULT_CONFIG) do
        if type(v) == "table" then
            local arr = {}
            for i, item in ipairs(v) do arr[i] = item end
            copy[k] = arr
        else
            copy[k] = v
        end
    end
    return copy
end

getgenv().Config = CloneDefaultConfig()
local Cfg = getgenv().Config

local CanSaveConfig = (writefile ~= nil and readfile ~= nil and isfile ~= nil)
local PendingSaveThread = nil

local function WriteConfigNow()
    if not CanSaveConfig then return end
    pcall(function()
        if isfolder and makefolder and not isfolder(CONFIG_FOLDER) then
            makefolder(CONFIG_FOLDER)
        end
        local payload = {}
        for k in pairs(DEFAULT_CONFIG) do
            if k ~= "AutoSaber" then
                payload[k] = Cfg[k]
            end
        end
        writefile(CONFIG_FILE, HttpService:JSONEncode(payload))
    end)
end

local function SaveConfig()
    if not CanSaveConfig then return end
    if PendingSaveThread then
        pcall(task.cancel, PendingSaveThread)
    end
    PendingSaveThread = task.delay(0.25, function()
        PendingSaveThread = nil
        WriteConfigNow()
    end)
end

local function LoadConfig()
    if not CanSaveConfig then return false end
    local ok, loaded = pcall(function()
        if not isfile(CONFIG_FILE) then return nil end
        return HttpService:JSONDecode(readfile(CONFIG_FILE))
    end)
    if ok and type(loaded) == "table" then
        for k, defVal in pairs(DEFAULT_CONFIG) do
            if k ~= "AutoSaber" then
                local val = loaded[k]
                if val ~= nil and type(val) == type(defVal) then
                    if type(defVal) == "table" then
                        local clean = {}
                        for _, item in ipairs(val) do
                            if type(item) == "string" then
                                table.insert(clean, item)
                            end
                        end
                        Cfg[k] = clean
                    else
                        Cfg[k] = val
                    end
                end
            end
        end
        -- Nâng cấp độ cao mặc định từ bản cũ (<= 13 studs) để tránh quái có Haki ở đảo Magma đánh trúng
        if (tonumber(loaded.ConfigVersion) or 1) < 2 then
            if Cfg.MobHeight <= 13.5 then Cfg.MobHeight = 16.5 end
            if Cfg.BossHeight <= 13.5 then Cfg.BossHeight = 17.5 end
            Cfg.ConfigVersion = 2
            WriteConfigNow()
        end
        return true
    end
    return false
end

local ConfigLoadedFromDisk = LoadConfig()
Cfg.AutoSaber = false

getgenv().BloxHubCleanup = function()
    if PendingSaveThread then
        pcall(task.cancel, PendingSaveThread)
        PendingSaveThread = nil
    end
    WriteConfigNow()

    HubRunning = false
    if getgenv().Config then
        getgenv().Config.AutoFarm = false
        getgenv().Config.AutoBoss = false
        getgenv().Config.AutoAllBosses = false
        getgenv().Config.AutoSaber = false
        getgenv().Config.BringMob = false
        getgenv().Config.AutoChest = false
        getgenv().Config.AutoStats = false
        getgenv().Config.AutoRandomFruit = false
        getgenv().Config.AutoCandyRandomFruit = false
        getgenv().Config.InfGeppo = false
        getgenv().Config.NoCdSoru = false
        getgenv().Config.EspFruit = false
    end

    for _, hook in ipairs(CleanupHooks) do
        pcall(hook)
    end
    table.clear(CleanupHooks)

    for _, conn in ipairs(ActiveConnections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(ActiveConnections)

    for _, co in ipairs(ActiveThreads) do
        pcall(function() task.cancel(co) end)
    end
    table.clear(ActiveThreads)

    local lp = game:GetService("Players").LocalPlayer
    local char = lp and lp.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp and hrp:FindFirstChild("FarmStabilizer") then
        hrp.FarmStabilizer:Destroy()
    end

    if Window then
        pcall(function() Window:Destroy() end)
    end
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local VirtualUser = nil
pcall(function() VirtualUser = game:GetService("VirtualUser") end)

local LocalPlayer = Players.LocalPlayer
local Mouse = LocalPlayer:GetMouse()

-- ==========================================
-- 2. DỮ LIỆU GAME (có nguồn trong dump)
-- ==========================================
local GAME = {
    PlaceId = 75616037906915,
    StatNames = {"Melee", "Defense", "Sword", "Gun", "Blox Fruit"},
    IslandNames = {
        "Windmill", "Jungle", "Pirate", "Desert", "Ice",
        "MarineStart", "MarineBase", "Prison", "Colosseum",
        "Magma", "Fishmen", "Sky", "SkyArea1", "SkyArea2",
        "Fountain", "Town", "MobBoss", "TeleportSpawn"
    }
}

if game.PlaceId ~= GAME.PlaceId then
    warn(("[CrossGuild] PlaceId %d khác bản dump (%d): dữ liệu quest/spawn có thể không khớp."):format(game.PlaceId, GAME.PlaceId))
end

local FALLBACK_QUESTS = {
    {"BanditQuest1", 1, 0, "Bandits", "Bandit", 5},
    {"MarineQuest", 1, 0, "Trainees", "Trainee", 5},
    {"JungleQuest", 1, 10, "Monkeys", "Monkey", 6},
    {"JungleQuest", 2, 15, "Gorillas", "Gorilla", 8},
    {"JungleQuest", 3, 20, "Gorilla King", "The Gorilla King", 1},
    {"BuggyQuest1", 1, 30, "Pirates", "Pirate", 8},
    {"BuggyQuest1", 2, 40, "Brute", "Brute", 8},
    {"BuggyQuest1", 3, 55, "Bobby", "Bobby", 1},
    {"DesertQuest", 1, 60, "Desert Bandit", "Desert Bandit", 8},
    {"DesertQuest", 2, 75, "Desert Officer", "Desert Officer", 6},
    {"SnowQuest", 1, 90, "Snow Bandit", "Snow Bandit", 7},
    {"SnowQuest", 2, 100, "Snowman", "Snowman", 8},
    {"SnowQuest", 3, 105, "Yeti", "Yeti", 1},
    {"MarineQuest2", 1, 120, "Chief Petty Officer", "Chief Petty Officer", 8},
    {"MarineQuest2", 2, 130, "Vice Admiral", "Vice Admiral", 1},
    {"SkyQuest", 1, 150, "Sky Bandit", "Sky Bandit", 7},
    {"SkyQuest", 2, 175, "Dark Master", "Dark Master", 8},
    {"ImpelQuest", 1, 200, "Warden", "Warden", 1},
    {"ImpelQuest", 2, 225, "Chief Warden", "Chief Warden", 1},
    {"ImpelQuest", 3, 250, "Flamingo", "Flamingo", 1},
    {"ColosseumQuest", 1, 250, "Toga Warrior", "Toga Warrior", 7},
    {"ColosseumQuest", 2, 275, "Gladiator", "Gladiator", 8},
    {"MagmaQuest", 1, 300, "Mil. Soldier", "Military Soldier", 7},
    {"MagmaQuest", 2, 325, "Mil. Spy", "Military Spy", 8},
    {"MagmaQuest", 3, 350, "Magma Admiral", "Magma Admiral", 1},
    {"FishmanQuest", 1, 375, "Fishman Warrior", "Fishman Warrior", 8},
    {"FishmanQuest", 2, 400, "Fishman Commando", "Fishman Commando", 7},
    {"FishmanQuest", 3, 425, "Fishman Lord", "Fishman Lord", 1},
    {"SkyExp1Quest", 1, 450, "God's Guard", "God's Guard", 7},
    {"SkyExp1Quest", 2, 475, "Shanda", "Shanda", 9},
    {"SkyExp1Quest", 3, 500, "Wysper", "Wysper", 1},
    {"SkyExp2Quest", 1, 525, "Royal Squad", "Royal Squad", 8},
    {"SkyExp2Quest", 2, 550, "Royal Soldier", "Royal Soldier", 8},
    {"SkyExp2Quest", 3, 575, "Thunder God", "Thunder God", 1},
    {"FountainQuest", 1, 625, "Galley Pirate", "Galley Pirate", 8},
    {"FountainQuest", 2, 650, "Galley Captain", "Galley Captain", 9},
    {"FountainQuest", 3, 675, "Cyborg", "Cyborg", 1}
}

local EXCLUDED_QUEST_TABLES = { PlayerHunterQuest = true, BartiloQuest = true, CitizenQuest = true }

-- ==========================================
-- 3. TIỆN ÍCH CHUNG & REMOTES
-- ==========================================
local LastWarn = {}
local function SafeRun(label, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and tick() - (LastWarn[label] or 0) > 3 then
        LastWarn[label] = tick()
        warn("[CrossGuild] " .. label .. ": " .. tostring(err))
    end
end

local function IsSane(v)
    return v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

local MissingRemotes = {}
local RemotesFolder = ReplicatedStorage:WaitForChild("Remotes", 15)

local function GetRemote(name, className)
    local r = RemotesFolder and RemotesFolder:WaitForChild(name, 5)
    if r and r:IsA(className) then return r end
    table.insert(MissingRemotes, name)
    warn("[CrossGuild] Không tìm thấy remote " .. name .. " (" .. className .. ")")
    return nil
end

local QuestRemote          = GetRemote("QuestRequest", "RemoteFunction")
local CommF                = GetRemote("CommF_", "RemoteFunction")
local CommE                = GetRemote("CommE", "RemoteEvent")
local QuestUpdateRemote    = GetRemote("QuestUpdate", "RemoteEvent")
local EquipBusoRemote      = GetRemote("EquipBuso", "RemoteEvent")
local AddStatRemote        = GetRemote("RequestAddStat", "RemoteEvent")
local AddStatAltRemote     = GetRemote("AddStat", "RemoteEvent")
local BFRandomRemote       = GetRemote("BFRandom", "RemoteFunction")
local FruitStockRemote     = GetRemote("FruitStockRequest", "RemoteFunction")
local InventoryRemote      = GetRemote("InventoryRequest", "RemoteFunction")
local InventoryRemote1     = GetRemote("InventoryRequest1", "RemoteFunction")
local TestingEventRemote   = GetRemote("TestingEvent", "RemoteFunction")
local AbilityTeacherRemote = GetRemote("AbilityTeacherRequest", "RemoteFunction")
local FightStyleRemote     = GetRemote("FightStyleRequest", "RemoteFunction")
local AccessoryRemote1     = GetRemote("AccessoryRequest1", "RemoteFunction")

local function GetPlayerLevel()
    local lvObj = LocalPlayer:FindFirstChild("Level")
    if lvObj and lvObj:IsA("ValueBase") then
        return tonumber(lvObj.Value) or 1
    end
    return 1
end

-- ==========================================
-- 4. DANH MỤC SPAWN & QUEST (đọc từ game)
-- ==========================================
local SpawnIndex = {}

local function RebuildSpawnIndex()
    table.clear(SpawnIndex)
    local origin = workspace:WaitForChild("_WorldOrigin", 10)
    local spawns = origin and origin:WaitForChild("EnemySpawns", 10)
    if not spawns then return 0 end

    local count = 0
    for _, part in ipairs(spawns:GetChildren()) do
        if part:IsA("BasePart") then
            local display = part:GetAttribute("DisplayName")
            if type(display) == "string" then
                local name, lv, tail = string.match(display, "^(.-)%s*%[Lv%. (%d+)%](.*)$")
                if name and name ~= "" then
                    local info = SpawnIndex[name]
                    if not info then
                        info = { level = tonumber(lv) or 0, boss = string.find(tail or "", "Boss", 1, true) ~= nil, parts = {} }
                        SpawnIndex[name] = info
                    end
                    table.insert(info.parts, part)
                    count = count + 1
                end
            end
        end
    end
    return count
end

local function NearestSpawnPos(name, from)
    local info = SpawnIndex[name]
    if not info then return nil end
    local best, bestDist = nil, math.huge
    for _, part in ipairs(info.parts) do
        if part.Parent and part:GetAttribute("Active") ~= false then
            local pos = part.Position
            if IsSane(pos) then
                local d = (pos - from).Magnitude
                if d < bestDist then best, bestDist = pos, d end
            end
        end
    end
    return best
end

local QuestCatalog = { farm = {}, boss = {}, byBoss = {}, source = "chưa tải", total = 0 }

local function AddCatalogEntry(tbl, num, lvl, name, enemy, count)
    local entry = { Table = tbl, Number = num, LevelReq = lvl, Name = name, Enemy = enemy, Count = count, Boss = (count == 1) }
    if entry.Boss then
        table.insert(QuestCatalog.boss, entry)
        QuestCatalog.byBoss[enemy] = entry
    else
        table.insert(QuestCatalog.farm, entry)
    end
    QuestCatalog.total = QuestCatalog.total + 1
end

local function BuildQuestCatalog()
    table.clear(QuestCatalog.farm)
    table.clear(QuestCatalog.boss)
    table.clear(QuestCatalog.byBoss)
    QuestCatalog.total = 0

    local ok, data = pcall(function()
        local modules = ReplicatedStorage:WaitForChild("Modules", 10)
        local questModule = modules and modules:WaitForChild("Quests", 10)
        return questModule and require(questModule)
    end)

    if ok and type(data) == "table" then
        for tbl, list in pairs(data) do
            if type(tbl) == "string" and type(list) == "table" and not EXCLUDED_QUEST_TABLES[tbl] then
                for num, q in pairs(list) do
                    if type(num) == "number" and type(q) == "table" and type(q.Task) == "table" and type(q.LevelReq) == "number" then
                        local enemy, count = next(q.Task)
                        if type(enemy) == "string" and type(count) == "number" and next(q.Task, enemy) == nil then
                            AddCatalogEntry(tbl, num, q.LevelReq, tostring(q.Name or enemy), enemy, count)
                        end
                    end
                end
            end
        end
        if QuestCatalog.total > 0 then
            QuestCatalog.source = "ReplicatedStorage.Modules.Quests (từ game)"
        end
    end

    if QuestCatalog.total == 0 then
        for _, row in ipairs(FALLBACK_QUESTS) do
            AddCatalogEntry(row[1], row[2], row[3], row[4], row[5], row[6])
        end
        QuestCatalog.source = "bảng dự phòng trong script (không require được Quests)"
    end

    table.sort(QuestCatalog.farm, function(a, b)
        if a.LevelReq ~= b.LevelReq then return a.LevelReq < b.LevelReq end
        if a.Table ~= b.Table then return a.Table < b.Table end
        return a.Number < b.Number
    end)
    table.sort(QuestCatalog.boss, function(a, b) return a.LevelReq < b.LevelReq end)
end

local SpawnCount = RebuildSpawnIndex()
BuildQuestCatalog()

local QuestRuntime = {
    lastClaim = 0, backoffUntil = 0, fails = 0,
    accepted = 0, rejected = 0, lastResult = "-",
    skip = {}, version = 0
}
local QuestCache = { level = -1, version = -1, entry = nil, at = 0 }

local function QuestKey(q) return q.Table .. "#" .. tostring(q.Number) end

local function SkipQuest(q, seconds)
    QuestRuntime.skip[QuestKey(q)] = tick() + seconds
    QuestRuntime.version = QuestRuntime.version + 1
end

local function QuestAvailable(q)
    if (QuestRuntime.skip[QuestKey(q)] or 0) > tick() then return false end
    if next(SpawnIndex) ~= nil then return SpawnIndex[q.Enemy] ~= nil end
    return true
end

local function PreferredStarterTable()
    local team = LocalPlayer.Team
    if team and team.Name == "Marines" then return "MarineQuest" end
    return "BanditQuest1"
end

local function GetCurrentQuestInfo()
    local lv = GetPlayerLevel()
    local now = tick()
    if QuestCache.entry and QuestCache.level == lv and QuestCache.version == QuestRuntime.version and now - QuestCache.at < 2 then
        return QuestCache.entry
    end

    local best = nil
    local starter = PreferredStarterTable()
    for _, q in ipairs(QuestCatalog.farm) do
        if q.LevelReq <= lv and QuestAvailable(q) then
            if not best or q.LevelReq > best.LevelReq
                or (q.LevelReq == best.LevelReq and q.Table == starter and best.Table ~= starter) then
                best = q
            end
        end
    end

    QuestCache.level, QuestCache.version, QuestCache.entry, QuestCache.at = lv, QuestRuntime.version, best, now
    return best
end

local QuestState = { known = false, payload = nil }
if QuestUpdateRemote then
    RegisterConnection(QuestUpdateRemote.OnClientEvent:Connect(function(payload)
        QuestState.known = true
        QuestState.payload = (type(payload) == "table") and payload or nil
    end))
end

local function QuestFromGui(entry)
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local main = pg and pg:FindFirstChild("Main")
    local frame = main and main:FindFirstChild("Quest")
    if not (frame and frame:IsA("GuiObject") and frame.Visible) then return "none" end

    local container = frame:FindFirstChild("Container")
    local titleFrame = container and container:FindFirstChild("QuestTitle")
    local label = titleFrame and titleFrame:FindFirstChild("Title")
    local text = (label and label:IsA("TextLabel")) and label.Text or ""

    if string.find(text, entry.Enemy, 1, true) then
        local cur, max = string.match(text, "(%d+)%s*/%s*(%d+)")
        if cur and max and tonumber(cur) >= tonumber(max) then return "done" end
        return "active"
    end
    return "other"
end

local function QuestStatus(entry)
    if QuestState.known then
        local p = QuestState.payload
        if type(p) ~= "table" or type(p.Info) ~= "table" or type(p.Info.Task) ~= "table" then return "none" end
        local need = p.Info.Task[entry.Enemy]
        if not need then return "other" end
        local have = (type(p.Progress) == "table" and tonumber(p.Progress[entry.Enemy])) or 0
        return (have >= need) and "done" or "active"
    end
    return QuestFromGui(entry)
end

local function ClaimQuest(entry, status)
    if not (QuestRemote and entry) then return end
    local now = tick()
    if now < QuestRuntime.backoffUntil or now - QuestRuntime.lastClaim < 1.2 then return end
    QuestRuntime.lastClaim = now

    task.spawn(function()
        SafeRun("quest", function()
            local function start()
                return QuestRemote:InvokeServer("StartQuest", { Table = entry.Table, Number = entry.Number })
            end

            local res
            if status == "other" and Cfg.AutoAbandon and CommF then
                CommF:InvokeServer("AbandonQuest")
                res = start()
            else
                res = start()
                if res ~= "Accepted" and res ~= "LevelTooLow" and status == "done" and Cfg.AutoAbandon and CommF then
                    CommF:InvokeServer("AbandonQuest")
                    res = start()
                end
            end

            QuestRuntime.lastResult = tostring(res)
            if res == "Accepted" then
                QuestRuntime.accepted = QuestRuntime.accepted + 1
                QuestRuntime.fails = 0
            else
                QuestRuntime.rejected = QuestRuntime.rejected + 1
                QuestRuntime.fails = QuestRuntime.fails + 1
                QuestRuntime.backoffUntil = tick() + (status == "done" and 5 or 2)
                if res == "LevelTooLow" or (QuestRuntime.fails >= 3 and status ~= "done") then
                    SkipQuest(entry, 60)
                    QuestRuntime.fails = 0
                end
            end
        end)
    end)
end

local function BossLevel(name)
    local q = QuestCatalog.byBoss[name]
    if q then return q.LevelReq end
    local s = SpawnIndex[name]
    if s then return s.level end
    return 9999
end

local function GetBossList()
    local set, list = {}, {}
    local function add(n)
        if type(n) == "string" and not set[n] then
            set[n] = true
            table.insert(list, n)
        end
    end

    for name, info in pairs(SpawnIndex) do
        if info.boss then add(name) end
    end
    for name in pairs(QuestCatalog.byBoss) do
        if next(SpawnIndex) == nil or SpawnIndex[name] or workspace:FindFirstChild("Enemies") and workspace.Enemies:FindFirstChild(name) then
            add(name)
        end
    end
    local enemies = workspace:FindFirstChild("Enemies")
    if enemies then
        for _, mob in ipairs(enemies:GetChildren()) do
            if mob:GetAttribute("IsBoss") == true then add(mob.Name) end
        end
    end

    table.sort(list, function(a, b)
        local la, lb = BossLevel(a), BossLevel(b)
        if la ~= lb then return la < lb end
        return a < b
    end)
    if #list == 0 then list = {"The Gorilla King"} end
    return list
end

-- ==========================================
-- 4b. VŨ KHÍ: PROFILE ĐÁNH THƯỜNG (M1) THEO TỪNG TOOL
-- ==========================================
local M1_PROFILES = {
    ["Combat"]        = { remote = "Remote",      combo = 5, after = {0.30, 0.30, 0.30, 0.30, 0.20}, m1Tag = false },
    ["Water Kung Fu"] = { remote = "Remote",      combo = 3, after = {0.35, 0.35, 0.60},             m1Tag = false },
    ["Black Leg"]     = { remote = "RemoteEvent", combo = 3, after = {0.50, 0.50, 1.00},             m1Tag = true  },
    ["Saber"]         = { remote = "Remote",      combo = 4, after = {0.45, 0.45, 0.45, 0.75},       m1Tag = false },
    ["Katana"]        = { remote = "Remote",      combo = 4, after = {0.45, 0.55, 0.55, 0.45},       m1Tag = false },
    ["Bisento"]       = { remote = "Remote",      combo = 4, after = {0.45, 0.45, 0.60, 0.75},       m1Tag = false },
    ["Soul Cane"]     = { remote = "Remote",      combo = 4, after = {0.45, 0.45, 0.45, 0.75},       m1Tag = false },
    ["Dark Blade"]    = { remote = "Remote",      combo = 4, after = {0.35, 0.35, 0.35, 0.35},       m1Tag = false }
}

local QUEST_ITEM_NAMES = {
    ["Torch"] = true,
    ["Cup"] = true,
    ["Relic"] = true
}

local function IsFruitTool(tool)
    return tool:GetAttribute("FruitName") ~= nil
end

local function IsAccessoryTool(tool)
    return tool:FindFirstChild("AccessoryClient") ~= nil
end

local function IsQuestItemTool(tool)
    return QUEST_ITEM_NAMES[tool.Name] == true
end

local function IsCombatWeapon(tool)
    if not (tool and tool:IsA("Tool")) then return false end
    if IsFruitTool(tool) or IsAccessoryTool(tool) or IsQuestItemTool(tool) then return false end
    return true
end

local function ResolveProfile(tool)
    if not IsCombatWeapon(tool) then return nil end
    local profile = M1_PROFILES[tool.Name]
    if not profile then return nil end
    local remote = tool:FindFirstChild(profile.remote)
    if remote and remote:IsA("RemoteEvent") then return profile, remote end
    return nil
end

local function GetCombatSwapTools()
    local list, seen = {}, {}
    local function scan(container)
        if not container then return end
        for _, v in ipairs(container:GetChildren()) do
            if IsCombatWeapon(v) and not seen[v] then
                seen[v] = true
                table.insert(list, v)
            end
        end
    end
    scan(LocalPlayer.Character)
    scan(LocalPlayer:FindFirstChild("Backpack"))
    table.sort(list, function(a, b) return a.Name < b.Name end)
    return list
end

-- ==========================================
-- 4c. HỆ THỐNG TRÁI ÁC QUỶ (ESP + LỤM HẾT)
-- ==========================================
local function GetFruitPart(obj)
    if not obj then return nil end
    if obj:IsA("BasePart") then return obj end
    local handle = obj:FindFirstChild("Handle")
    if handle and handle:IsA("BasePart") then return handle end
    if obj:IsA("Model") and obj.PrimaryPart then return obj.PrimaryPart end
    return obj:FindFirstChildWhichIsA("BasePart", true)
end

local function IsDevilFruit(obj)
    if not obj or obj.Parent ~= workspace then return false end
    if Players:GetPlayerFromCharacter(obj) then return false end
    if obj:FindFirstChildOfClass("Humanoid") then return false end

    if obj:IsA("Tool") or obj:IsA("Model") or obj:IsA("BasePart") then
        if obj:GetAttribute("FruitName") ~= nil then
            return true
        end
        if string.match(obj.Name, "Fruit$") or string.find(obj.Name, "Fruit", 1, true) then
            return GetFruitPart(obj) ~= nil
        end
    end
    return false
end

local function GetWorkspaceFruits()
    local list = {}
    for _, obj in ipairs(workspace:GetChildren()) do
        if IsDevilFruit(obj) then
            table.insert(list, obj)
        end
    end
    return list
end

local EspContainer = nil
local FruitEspMap = {}

local function EnsureEspContainer()
    if EspContainer and EspContainer.Parent then return EspContainer end
    local folder = Instance.new("Folder")
    folder.Name = "CrossGuild_FruitESP"
    local ok = pcall(function()
        folder.Parent = game:GetService("CoreGui")
    end)
    if not ok or not folder.Parent then
        folder.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end
    EspContainer = folder
    return folder
end

local function ClearFruitEsp(fruit)
    if fruit then
        local rec = FruitEspMap[fruit]
        if rec then
            FruitEspMap[fruit] = nil
            pcall(function() if rec.bb then rec.bb:Destroy() end end)
            pcall(function() if rec.hl then rec.hl:Destroy() end end)
        end
        return
    end
    for obj, rec in pairs(FruitEspMap) do
        FruitEspMap[obj] = nil
        pcall(function() if rec.bb then rec.bb:Destroy() end end)
        pcall(function() if rec.hl then rec.hl:Destroy() end end)
    end
    if EspContainer then
        pcall(function() EspContainer:Destroy() end)
        EspContainer = nil
    end
end

table.insert(CleanupHooks, function()
    ClearFruitEsp(nil)
end)

local function UpdateFruitEsp()
    if not (HubRunning and Cfg.EspFruit) then
        if next(FruitEspMap) ~= nil or EspContainer ~= nil then
            ClearFruitEsp(nil)
        end
        return
    end

    local container = EnsureEspContainer()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local aliveFruits = {}

    for _, fruit in ipairs(GetWorkspaceFruits()) do
        local part = GetFruitPart(fruit)
        if part and part.Parent then
            aliveFruits[fruit] = true
            local rec = FruitEspMap[fruit]
            if not rec or not rec.bb or not rec.bb.Parent then
                if rec then ClearFruitEsp(fruit) end

                local bb = Instance.new("BillboardGui")
                bb.Name = "FruitTag"
                bb.Adornee = part
                bb.AlwaysOnTop = true
                bb.Size = UDim2.fromOffset(230, 44)
                bb.StudsOffset = Vector3.new(0, 2.5, 0)
                bb.Parent = container

                local lbl = Instance.new("TextLabel")
                lbl.Size = UDim2.fromScale(1, 1)
                lbl.BackgroundTransparency = 1
                lbl.Font = Enum.Font.GothamBold
                lbl.TextSize = 14
                lbl.TextColor3 = Color3.fromRGB(255, 220, 60)
                lbl.Text = fruit.Name
                lbl.Parent = bb

                local stroke = Instance.new("UIStroke")
                stroke.Color = Color3.fromRGB(0, 0, 0)
                stroke.Thickness = 1.6
                stroke.Parent = lbl

                local hl = Instance.new("Highlight")
                hl.Name = "FruitHighlight"
                hl.Adornee = fruit
                hl.FillColor = Color3.fromRGB(255, 200, 0)
                hl.OutlineColor = Color3.fromRGB(255, 70, 0)
                hl.FillTransparency = 0.45
                hl.OutlineTransparency = 0
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                hl.Parent = container

                rec = { bb = bb, lbl = lbl, hl = hl, part = part }
                FruitEspMap[fruit] = rec
            end

            local distStr = ""
            if hrp and rec.part and rec.part.Parent then
                local dist = math.floor((hrp.Position - rec.part.Position).Magnitude)
                distStr = string.format(" [%dm]", dist)
            end
            rec.lbl.Text = "🍎 " .. fruit.Name .. distStr
        end
    end

    for fruit in pairs(FruitEspMap) do
        if not aliveFruits[fruit] then
            ClearFruitEsp(fruit)
        end
    end
end

local CollectingFruits = false

local function CollectAllWorkspaceFruits()
    if CollectingFruits then return end
    local fruits = GetWorkspaceFruits()
    if #fruits == 0 then
        WindUI:Notify({
            Title = "Lụm Trái Ác Quỷ",
            Content = "Hiện không có trái ác quỷ nào trong Workspace!",
            Duration = 3
        })
        return
    end

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        WindUI:Notify({
            Title = "Lụm Trái Ác Quỷ",
            Content = "Nhân vật chưa sẵn sàng!",
            Duration = 3
        })
        return
    end

    CollectingFruits = true
    task.spawn(function()
        local savedCFrame = hrp.CFrame
        local pickedList = {}

        for _, fruit in ipairs(fruits) do
            if not HubRunning then break end
            if fruit and fruit.Parent == workspace then
                local part = GetFruitPart(fruit)
                if part and part.Parent then
                    table.insert(pickedList, fruit.Name)
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    hrp.CFrame = part.CFrame + Vector3.new(0, 1.5, 0)

                    if firetouchinterest then
                        pcall(function()
                            firetouchinterest(hrp, part, 0)
                            task.wait(0.05)
                            firetouchinterest(hrp, part, 1)
                        end)
                    end

                    local prompt = fruit:FindFirstChildWhichIsA("ProximityPrompt", true)
                    if prompt and fireproximityprompt then
                        pcall(fireproximityprompt, prompt)
                    end

                    task.wait(0.22)
                end
            end
        end

        if hrp and hrp.Parent then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.CFrame = savedCFrame
        end

        CollectingFruits = false
        WindUI:Notify({
            Title = "Lụm Trái Ác Quỷ",
            Content = string.format("Đã lụm %d trái: %s", #pickedList, table.concat(pickedList, ", ")),
            Duration = 4
        })
    end)
end

-- ==========================================
-- 5. KHỞI TẠO CỬA SỔ WINDUI (PHÂN TAB ĐÚNG CHỨC NĂNG)
-- ==========================================
Window = WindUI:CreateWindow({
    Title = "Cross Guild Hub",
    Icon = "swords",
    Author = "Farm • Boss • Saber • Fruit • Shop",
    Folder = "CrossGuildWindUI",
    Size = UDim2.fromOffset(600, 460),
    Transparent = true,
    Theme = "Dark",
    SideBarWidth = 180,
    OpenButton = {
        Title = "Cross Guild",
        Icon = "swords",
        CornerRadius = UDim.new(0, 14),
        StrokeThickness = 2,
        Enabled = true,
        Draggable = true,
        OnlyMobile = false
    }
})

local FarmTab   = Window:Tab({ Title = "Auto Farm", Icon = "sword" })
local BossTab   = Window:Tab({ Title = "Auto Boss", Icon = "skull" })
local SaberTab  = Window:Tab({ Title = "Auto Saber", Icon = "sparkles" })
local StatsTab  = Window:Tab({ Title = "Stats & Rương", Icon = "bar-chart-2" })
local TpTab     = Window:Tab({ Title = "Dịch Chuyển & Fruit", Icon = "map-pin" })
local ShopTab   = Window:Tab({ Title = "Shop", Icon = "shopping-bag" })
local PlayerTab = Window:Tab({ Title = "Nhân Vật & Hệ Thống", Icon = "user" })

-- ==========================================
-- TAB 1: AUTO FARM (CHUYÊN FARM QUÁI & FAST ATTACK)
-- ==========================================
local FarmStatusParagraph = FarmTab:Paragraph({
    Title = "Trạng Thái Farm Hiện Tại",
    Desc = "Đang kiểm tra Level..."
})

local CombatStatus = FarmTab:Paragraph({
    Title = "Bring / Fast Attack / Quest",
    Desc = "Chưa chạy"
})

RegisterThread(function()
    while HubRunning and task.wait(0.6) do
        pcall(function()
            local lv = GetPlayerLevel()
            local q = GetCurrentQuestInfo()
            if q then
                local info = SpawnIndex[q.Enemy]
                FarmStatusParagraph:SetDesc(
                    "Level: " .. tostring(lv) .. " / " .. tostring((LocalPlayer:FindFirstChild("MaxLevel") and LocalPlayer.MaxLevel.Value) or "?") ..
                    "\nQuái mục tiêu: " .. q.Enemy .. " (cần Lv." .. q.LevelReq .. ", " .. q.Count .. " con)" ..
                    "\nNhiệm vụ: " .. q.Table .. " (Số " .. q.Number .. ")" ..
                    "\nĐiểm spawn: " .. tostring(info and #info.parts or 0) ..
                    (lv - q.LevelReq >= 25 and "\nGợi ý: chênh lệch level lớn, thử tab Auto Boss để lên nhanh hơn" or "")
                )
            else
                FarmStatusParagraph:SetDesc("Level: " .. tostring(lv) .. "\nKhông có quest quái phù hợp trong map này")
            end
        end)
    end
end)

FarmTab:Section({ Title = "Farm Quái & Gom Quái (Bring Mob)" })

FarmTab:Toggle({
    Title = "Bật Auto Farm Quái",
    Desc = "Gom quái cùng loại vào 1 điểm và đánh liên tục",
    Value = Cfg.AutoFarm,
    Callback = function(Value)
        Cfg.AutoFarm = Value
        SaveConfig()
        if not Value and not Cfg.AutoBoss and not Cfg.AutoAllBosses and not Cfg.AutoSaber then
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp and hrp:FindFirstChild("FarmStabilizer") then hrp.FarmStabilizer:Destroy() end
        end
    end
})

FarmTab:Toggle({
    Title = "Bring Mob (Gom Quái Về 1 Chỗ)",
    Desc = "Gom quái cùng loại lại 1 điểm để đánh lan cùng lúc",
    Value = Cfg.BringMob,
    Callback = function(Value)
        Cfg.BringMob = Value
        SaveConfig()
    end
})

FarmTab:Slider({
    Title = "Bán Kính Gom Quái (Studs)",
    Step = 10,
    Value = { Min = 60, Max = 400, Default = Cfg.BringRadius },
    Callback = function(Value)
        Cfg.BringRadius = Value
        SaveConfig()
    end
})

FarmTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Quái (Chuẩn 16.5 - Né Quái Haki)",
    Desc = "Để từ 16 - 20 studs giúp né hoàn toàn đòn đánh của quái có Haki ở đảo Magma.",
    Step = 0.5,
    Value = { Min = 8, Max = 28, Default = Cfg.MobHeight },
    Callback = function(Value)
        Cfg.MobHeight = Value
        SaveConfig()
    end
})

FarmTab:Toggle({
    Title = "Auto Bay Cao Hồi Máu Khi HP < 35%",
    Value = Cfg.SafeDodge,
    Callback = function(Value)
        Cfg.SafeDodge = Value
        SaveConfig()
    end
})

FarmTab:Section({ Title = "Nhiệm Vụ & Di Chuyển Farm" })

FarmTab:Toggle({
    Title = "Auto Nhận Nhiệm Vụ Từ Xa",
    Value = Cfg.AutoQuest,
    Callback = function(Value)
        Cfg.AutoQuest = Value
        SaveConfig()
    end
})

FarmTab:Toggle({
    Title = "Tự Huỷ Quest Khác Khi Cần Đổi Quest",
    Value = Cfg.AutoAbandon,
    Callback = function(Value)
        Cfg.AutoAbandon = Value
        SaveConfig()
    end
})

FarmTab:Toggle({
    Title = "Bay Tới Điểm Spawn Chờ Quái Hồi Sinh",
    Value = Cfg.UseSpawnFallback,
    Callback = function(Value)
        Cfg.UseSpawnFallback = Value
        SaveConfig()
    end
})

FarmTab:Dropdown({
    Title = "Kiểu Di Chuyển",
    Values = {"TP Thẳng", "Tween"},
    Value = Cfg.MoveMode,
    Callback = function(Option)
        Cfg.MoveMode = Option
        SaveConfig()
    end
})

FarmTab:Slider({
    Title = "Tốc Độ Tween (Khi chọn Tween)",
    Step = 50,
    Value = { Min = 200, Max = 1500, Default = Cfg.TweenSpeed },
    Callback = function(Value)
        Cfg.TweenSpeed = Value
        SaveConfig()
    end
})

FarmTab:Button({
    Title = "Nạp Lại Quest/Spawn Từ Game",
    Callback = function()
        SpawnCount = RebuildSpawnIndex()
        BuildQuestCatalog()
        QuestRuntime.version = QuestRuntime.version + 1
        WindUI:Notify({
            Title = "Đã Nạp Lại",
            Content = QuestCatalog.total .. " quest • " .. SpawnCount .. " điểm spawn",
            Duration = 3
        })
    end
})

FarmTab:Section({ Title = "Vũ Khí & Fast Attack" })

local function GetWeaponList()
    local list = {"Auto"}
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local char = LocalPlayer.Character
    if backpack then
        for _, v in ipairs(backpack:GetChildren()) do
            if IsCombatWeapon(v) and not table.find(list, v.Name) then
                table.insert(list, v.Name)
            end
        end
    end
    if char then
        for _, v in ipairs(char:GetChildren()) do
            if IsCombatWeapon(v) and not table.find(list, v.Name) then
                table.insert(list, v.Name)
            end
        end
    end
    if Cfg.SelectedWeapon ~= "Auto" and not table.find(list, Cfg.SelectedWeapon) then
        table.insert(list, Cfg.SelectedWeapon)
    end
    return list
end

local WeaponDropdown = FarmTab:Dropdown({
    Title = "Chọn Vũ Khí (Auto = võ/kiếm, bỏ qua Trái Ác Quỷ và phụ kiện)",
    Values = GetWeaponList(),
    Value = Cfg.SelectedWeapon,
    Callback = function(Option)
        Cfg.SelectedWeapon = Option
        SaveConfig()
    end
})

FarmTab:Button({
    Title = "Làm Mới Danh Sách Vũ Khí",
    Callback = function()
        WeaponDropdown:Refresh(GetWeaponList(), Cfg.SelectedWeapon)
    end
})

FarmTab:Toggle({
    Title = "Đánh Nhanh Liên Tục (Fast Attack)",
    Value = Cfg.FastAttack,
    Callback = function(Value)
        Cfg.FastAttack = Value
        SaveConfig()
    end
})

FarmTab:Dropdown({
    Title = "Kiểu Gửi Đòn",
    Desc = "Swap Weapon: đổi qua lại 2+ vũ khí (Võ <-> Kiếm) liên tục để đánh siêu nhanh.",
    Values = {"Auto", "Swap Weapon", "Remote", "Activate", "Click"},
    Value = Cfg.AttackMethod,
    Callback = function(Option)
        Cfg.AttackMethod = Option
        SaveConfig()
    end
})

FarmTab:Slider({
    Title = "Tốc Độ Đổi Vũ Khí (Swap Weapon - giây)",
    Desc = "Thời gian giữa mỗi lần đảo vũ khí (0.04s - 0.30s).",
    Step = 0.01,
    Value = { Min = 0.04, Max = 0.30, Default = Cfg.SwapDelay },
    Callback = function(Value)
        Cfg.SwapDelay = tonumber(Value) or 0.08
        SaveConfig()
    end
})

FarmTab:Slider({
    Title = "Hệ Số Nhịp Đánh Kiểu Remote (1.0 = nhịp gốc của client)",
    Desc = "Nhỏ hơn 1.0 là đánh nhanh hơn client gốc.",
    Step = 0.05,
    Value = { Min = 0.4, Max = 1.5, Default = Cfg.AttackScale },
    Callback = function(Value)
        Cfg.AttackScale = tonumber(Value) or 1.0
        SaveConfig()
    end
})

FarmTab:Slider({
    Title = "Nhịp Khi Dùng Activate / Click (giây giữa 2 lần bấm)",
    Step = 0.01,
    Value = { Min = 0.08, Max = 0.6, Default = Cfg.AttackDelay },
    Callback = function(Value)
        Cfg.AttackDelay = Value
        SaveConfig()
    end
})

FarmTab:Slider({
    Title = "Nghỉ Thêm Sau Đòn Cuối Combo (giây)",
    Step = 0.05,
    Value = { Min = 0, Max = 1, Default = Cfg.FinisherDelay },
    Callback = function(Value)
        Cfg.FinisherDelay = tonumber(Value) or 0
        SaveConfig()
    end
})

-- ==========================================
-- TAB 2: AUTO BOSS
-- ==========================================
local BossStatusParagraph = BossTab:Paragraph({
    Title = "Trạng Thái Boss Trên Server",
    Desc = "Đang quét Boss..."
})

local BossValues = GetBossList()
if not table.find(BossValues, Cfg.SelectedBoss) then
    table.insert(BossValues, Cfg.SelectedBoss)
end

local BossDropdown = BossTab:Dropdown({
    Title = "Chọn Boss Mục Tiêu",
    Values = BossValues,
    Value = Cfg.SelectedBoss,
    Callback = function(Option)
        Cfg.SelectedBoss = Option
        SaveConfig()
    end
})

BossTab:Button({
    Title = "Quét Lại Danh Sách Boss",
    Callback = function() BossDropdown:Refresh(GetBossList(), Cfg.SelectedBoss) end
})

BossTab:Toggle({
    Title = "Auto Farm Boss Đã Chọn",
    Value = Cfg.AutoBoss,
    Callback = function(Value)
        Cfg.AutoBoss = Value
        SaveConfig()
    end
})

BossTab:Toggle({
    Title = "Auto Săn Tất Cả Boss Đang Spawn",
    Value = Cfg.AutoAllBosses,
    Callback = function(Value)
        Cfg.AutoAllBosses = Value
        SaveConfig()
    end
})

BossTab:Toggle({
    Title = "Tự Nhận Quest Boss (Nếu Đủ Level)",
    Value = Cfg.BossQuest,
    Callback = function(Value)
        Cfg.BossQuest = Value
        SaveConfig()
    end
})

BossTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Boss (Chuẩn 17.5)",
    Step = 0.5,
    Value = { Min = 8, Max = 30, Default = Cfg.BossHeight },
    Callback = function(Value)
        Cfg.BossHeight = Value
        SaveConfig()
    end
})

RegisterThread(function()
    while HubRunning and task.wait(0.8) do
        pcall(function()
            local enemies = workspace:FindFirstChild("Enemies")
            local spawned = {}
            if enemies then
                for _, mob in ipairs(enemies:GetChildren()) do
                    local hum = mob:FindFirstChildOfClass("Humanoid")
                    if hum and hum.Health > 0 and mob:GetAttribute("IsBoss") == true then
                        table.insert(spawned, mob.Name)
                    end
                end
            end
            BossStatusParagraph:SetDesc(#spawned > 0 and ("Đang sống: " .. table.concat(spawned, ", ")) or "Không có Boss nào đang sống")
        end)
    end
end)

-- ==========================================
-- TAB 3: AUTO SABER (FULL PUZZLE + BOSS)
-- ==========================================
local SaberStatusText = "Chưa chạy"
local AutoSaberCombat = false
local AutoSaberThread = nil

local SaberStatusParagraph = SaberTab:Paragraph({
    Title = "Trạng Thái Auto Saber",
    Desc = SaberStatusText
})

RegisterThread(function()
    while HubRunning and task.wait(0.35) do
        pcall(function()
            SaberStatusParagraph:SetDesc(SaberStatusText)
        end)
    end
end)

local SaberToggle = nil

local function StopAutoSaber(reasonText)
    Cfg.AutoSaber = false
    AutoSaberCombat = false
    if AutoSaberThread then
        pcall(task.cancel, AutoSaberThread)
        AutoSaberThread = nil
    end
    if reasonText then
        SaberStatusText = reasonText
    end
    if SaberToggle then
        pcall(function() SaberToggle:Set(false) end)
    end
end

SaberToggle = SaberTab:Toggle({
    Title = "Bật Auto Saber (Full Puzzle -> Kill Saber Expert)",
    Desc = "Jungle 5 nút -> Đuốc Desert -> Cốc Ice -> Rich Man -> Mob Leader -> Relic -> Saber Expert",
    Value = false,
    Callback = function(Value)
        Cfg.AutoSaber = Value
        if Value then
            StartAutoSaber()
        else
            StopAutoSaber("Đã dừng Auto Saber")
        end
    end
})

-- ==========================================
-- TAB 4: STATS & RƯƠNG
-- ==========================================
StatsTab:Section({ Title = "Auto Cộng Điểm Luân Phiên" })

StatsTab:Dropdown({
    Title = "Chọn Nhiều Chỉ Số (Luân Phiên)",
    Values = GAME.StatNames,
    Value = Cfg.StatChoices,
    Multi = true,
    AllowNone = true,
    Callback = function(Options)
        Cfg.StatChoices = (Options and #Options > 0) and Options or {}
        SaveConfig()
    end
})

StatsTab:Slider({
    Title = "Số Điểm Mỗi Lần Cộng",
    Step = 1,
    Value = { Min = 1, Max = 50, Default = Cfg.StatAmount },
    Callback = function(Value)
        Cfg.StatAmount = Value
        SaveConfig()
    end
})

local StatStatusParagraph = StatsTab:Paragraph({
    Title = "Trạng Thái Cộng Điểm",
    Desc = "Chưa chạy"
})

StatsTab:Toggle({
    Title = "Bật Auto Cộng Điểm Luân Phiên",
    Value = Cfg.AutoStats,
    Callback = function(Value)
        Cfg.AutoStats = Value
        SaveConfig()
    end
})

StatsTab:Section({ Title = "Auto Nhặt Rương" })

StatsTab:Dropdown({
    Title = "Kiểu Nhặt Rương",
    Values = {"Không TP (Cách cũ)", "TP Thẳng"},
    Value = Cfg.ChestMode,
    Callback = function(Option)
        Cfg.ChestMode = Option
        SaveConfig()
    end
})

StatsTab:Toggle({
    Title = "Bật Auto Nhặt Rương",
    Value = Cfg.AutoChest,
    Callback = function(Value)
        Cfg.AutoChest = Value
        SaveConfig()
    end
})

-- ==========================================
-- TAB 5: DỊCH CHUYỂN & TRÁI ÁC QUỶ
-- ==========================================
TpTab:Section({ Title = "Dịch Chuyển Đảo & Bãi Quái" })

local SelectedIsland = "Jungle"

TpTab:Dropdown({
    Title = "Chọn Đảo Muốn Đến",
    Values = GAME.IslandNames,
    Value = "Jungle",
    Callback = function(Option) SelectedIsland = Option end
})

TpTab:Button({
    Title = "TP Tới Đảo Đã Chọn",
    Callback = function()
        pcall(function()
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local mapFolder = workspace:FindFirstChild("Map")
            local island = mapFolder and mapFolder:FindFirstChild(SelectedIsland)
            if not (hrp and island) then return end

            local targetPart = island:FindFirstChildWhichIsA("SpawnLocation", true)
                or (island:IsA("Model") and island.PrimaryPart)
                or island:FindFirstChild("Part")
                or island:FindFirstChildWhichIsA("BasePart", true)

            if targetPart then
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.CFrame = targetPart.CFrame + Vector3.new(0, 15, 0)
            end
        end)
    end
})

TpTab:Button({
    Title = "TP Tới Vùng Quái Của Quest Hiện Tại",
    Callback = function()
        pcall(function()
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local q = GetCurrentQuestInfo()
            if not (hrp and q) then return end
            local pos = NearestSpawnPos(q.Enemy, hrp.Position)
            if pos then
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.CFrame = CFrame.new(pos + Vector3.new(0, 15, 0))
            end
        end)
    end
})

TpTab:Section({ Title = "Dịch Chuyển Tới Người Chơi (TP To Player)" })

local SelectedPlayerName = nil

local function GetPlayerList()
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            table.insert(list, plr.Name)
        end
    end
    table.sort(list)
    if #list == 0 then
        list = {"Không có người chơi khác"}
    end
    return list
end

local InitialPlayers = GetPlayerList()
SelectedPlayerName = InitialPlayers[1]

local PlayerDropdown = TpTab:Dropdown({
    Title = "Chọn Người Chơi",
    Values = InitialPlayers,
    Value = SelectedPlayerName,
    Callback = function(Option)
        SelectedPlayerName = Option
    end
})

local function RefreshPlayerDropdown()
    local list = GetPlayerList()
    if not SelectedPlayerName or not table.find(list, SelectedPlayerName) then
        SelectedPlayerName = list[1]
    end
    pcall(function()
        PlayerDropdown:Refresh(list, SelectedPlayerName)
    end)
end

RegisterConnection(Players.PlayerAdded:Connect(function()
    if HubRunning then RefreshPlayerDropdown() end
end))

RegisterConnection(Players.PlayerRemoving:Connect(function()
    if HubRunning then
        task.defer(RefreshPlayerDropdown)
    end
end))

TpTab:Button({
    Title = "Làm Mới Danh Sách Người Chơi",
    Callback = RefreshPlayerDropdown
})

TpTab:Button({
    Title = "TP Tới Người Chơi Đã Chọn",
    Callback = function()
        if not SelectedPlayerName or SelectedPlayerName == "Không có người chơi khác" then
            WindUI:Notify({ Title = "TP To Player", Content = "Chưa có người chơi mục tiêu!", Duration = 3 })
            return
        end
        local targetPlr = Players:FindFirstChild(SelectedPlayerName)
        local targetChar = targetPlr and targetPlr.Character
        local targetHrp = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
        local myChar = LocalPlayer.Character
        local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")

        if myHrp and targetHrp then
            myHrp.AssemblyLinearVelocity = Vector3.zero
            myHrp.CFrame = targetHrp.CFrame + Vector3.new(0, 5, 0)
            WindUI:Notify({ Title = "TP To Player", Content = "Đã dịch chuyển tới " .. targetPlr.Name, Duration = 2 })
        else
            WindUI:Notify({ Title = "TP To Player", Content = "Không tìm thấy nhân vật của " .. tostring(SelectedPlayerName), Duration = 3 })
        end
    end
})

TpTab:Section({ Title = "Trái Ác Quỷ Trong Workspace (ESP & Lụm Nhanh)" })

TpTab:Toggle({
    Title = "ESP Devil Fruit (Định Vị Trái Ác Quỷ)",
    Desc = "Hiển thị tên trái + khoảng cách (m) xuyên tường cho mọi trái trong Workspace",
    Value = Cfg.EspFruit,
    Callback = function(Value)
        Cfg.EspFruit = Value
        SaveConfig()
        if not Value then
            ClearFruitEsp(nil)
        end
    end
})

TpTab:Button({
    Title = "Lụm Hết Trái Ác Quỷ Trong Workspace",
    Desc = "Tự động bay qua nhặt toàn bộ trái ác quỷ đang rơi rồi quay về chỗ cũ",
    Callback = CollectAllWorkspaceFruits
})

-- ==========================================
-- TAB 6: SHOP (VÕ THUẬT, PHỤ KIỆN, KỸ NĂNG, TRÁI & KẸO)
-- ==========================================
ShopTab:Section({ Title = "Mua Võ Thuật Từ Xa (Fighting Styles)" })

local function BuyOrEquipFightStyle(displayName, actionFirst, styleName, fallbackAction, fallbackName)
    if not FightStyleRemote then
        WindUI:Notify({ Title = "Võ Thuật", Content = "Không tìm thấy remote FightStyleRequest", Duration = 3 })
        return
    end
    task.spawn(function()
        local ok, res = pcall(function()
            return FightStyleRemote:InvokeServer(actionFirst, styleName)
        end)

        if fallbackAction then
            local low = string.lower(tostring(res or ""))
            if not ok or res == nil or res == false or string.find(low, "invalid", 1, true) or string.find(low, "not", 1, true) or string.find(low, "own", 1, true) then
                local ok2, res2 = pcall(function()
                    return FightStyleRemote:InvokeServer(fallbackAction, fallbackName or styleName)
                end)
                if ok2 and res2 ~= nil then
                    ok, res = true, res2
                end
            end
        end

        WindUI:Notify({
            Title = "Võ Thuật",
            Content = displayName .. ": " .. (ok and tostring(res or "Đã gửi") or "lỗi gọi remote"),
            Duration = 3
        })
    end)
end

ShopTab:Button({
    Title = "Mua / Trang Bị Black Leg (Dark Step - $150,000)",
    Callback = function()
        BuyOrEquipFightStyle("Black Leg", "Equip", "Black Leg", "Buy", "Black Leg")
    end
})

ShopTab:Button({
    Title = "Mua Electric ($500,000 - Skylands)",
    Callback = function()
        BuyOrEquipFightStyle("Electric", "Buy", "Electric", "Equip", "Electric")
    end
})

ShopTab:Button({
    Title = "Mua Water Kung Fu ($750,000 - Underwater City)",
    Callback = function()
        BuyOrEquipFightStyle("Water Kung Fu", "Buy", "Water Kung Fu", "Equip", "Water Kung Fu")
    end
})

ShopTab:Section({ Title = "Mua Phụ Kiện Từ Xa (Accessories)" })

ShopTab:Button({
    Title = "Mua Black Cape ($50,000)",
    Callback = function()
        if not AccessoryRemote1 then
            WindUI:Notify({ Title = "Mua Phụ Kiện", Content = "Không tìm thấy remote AccessoryRequest1", Duration = 3 })
            return
        end
        task.spawn(function()
            local ok, res = pcall(function()
                return AccessoryRemote1:InvokeServer("Buy", "Black Cape")
            end)
            WindUI:Notify({
                Title = "Mua Phụ Kiện",
                Content = "Black Cape: " .. (ok and tostring(res or "Đã gửi") or "lỗi gọi remote"),
                Duration = 3
            })
        end)
    end
})

ShopTab:Section({ Title = "Mua Kỹ Năng Từ Xa (Ability Teacher)" })

local function BuyAbility(skill)
    if not AbilityTeacherRemote then return end
    task.spawn(function()
        local ok, res = pcall(function() return AbilityTeacherRemote:InvokeServer("Buy", skill) end)
        WindUI:Notify({
            Title = "Ability Teacher",
            Content = skill .. ": " .. (ok and tostring(res) or "lỗi gọi remote"),
            Duration = 3
        })
    end)
end

ShopTab:Button({ Title = "Mua Geppo (Nhảy Không Trung)", Callback = function() BuyAbility("Geppo") end })
ShopTab:Button({ Title = "Mua FlashStep (Soru / Tốc Biến)", Callback = function() BuyAbility("FlashStep") end })
ShopTab:Button({ Title = "Mua Buso Haki (Enhancement)", Callback = function() BuyAbility("Buso") end })

ShopTab:Section({ Title = "Shop Trái Ác Quỷ (Devil Fruit Dealer & Random)" })

local function FormatFruitStock(data)
    if type(data) ~= "table" then
        return tostring(data or "Đã gửi yêu cầu mở shop")
    end
    local items = {}
    for k, v in pairs(data) do
        if type(v) == "table" then
            local name = tostring(v.Name or v.Fruit or k)
            local price = v.Price or v.Cost or v.Value
            if price then
                table.insert(items, string.format("%s ($%s)", name, tostring(price)))
            else
                table.insert(items, name)
            end
        elseif v == true or type(v) == "number" then
            table.insert(items, type(v) == "number" and string.format("%s ($%s)", tostring(k), tostring(v)) or tostring(k))
        elseif type(v) == "string" then
            table.insert(items, v)
        end
    end
    if #items == 0 then
        return "Không có trái nào hoặc đã mở giao diện Shop"
    end
    table.sort(items)
    return table.concat(items, ", ")
end

ShopTab:Button({
    Title = "Mở Devil Fruit Dealer Shop (FruitStockRequest)",
    Desc = "Gửi FruitStockRequest(\"Info\") để mở shop & xem kho trái ác quỷ đang bán",
    Callback = function()
        if not FruitStockRemote then
            WindUI:Notify({ Title = "Devil Fruit Dealer", Content = "Không tìm thấy remote FruitStockRequest", Duration = 3 })
            return
        end
        task.spawn(function()
            local ok, res = pcall(function()
                return FruitStockRemote:InvokeServer("Info")
            end)

            -- Tìm và hiển thị khung GUI Fruit Dealer nếu game có khung ẩn trong PlayerGui
            pcall(function()
                local pg = LocalPlayer:FindFirstChild("PlayerGui")
                local main = pg and pg:FindFirstChild("Main")
                if main then
                    for _, child in ipairs(main:GetChildren()) do
                        if child:IsA("GuiObject") then
                            local n = string.lower(child.Name)
                            if string.find(n, "fruitshop", 1, true) or string.find(n, "fruitdealer", 1, true) or string.find(n, "fruitstock", 1, true) then
                                child.Visible = true
                            end
                        end
                    end
                end
            end)

            WindUI:Notify({
                Title = "Devil Fruit Dealer Shop",
                Content = ok and FormatFruitStock(res) or "Lỗi gọi FruitStockRequest",
                Duration = 5
            })
        end)
    end
})

ShopTab:Button({
    Title = "Mua Random Fruit (1 Lần - Money)",
    Callback = function()
        if not BFRandomRemote then return end
        task.spawn(function()
            local ok, res = pcall(function() return BFRandomRemote:InvokeServer("Buy") end)
            WindUI:Notify({ Title = "Random Fruit (Money)", Content = ok and tostring(res) or "lỗi gọi remote", Duration = 3 })
        end)
    end
})

ShopTab:Toggle({
    Title = "Auto Mua Random Fruit (Money)",
    Value = Cfg.AutoRandomFruit,
    Callback = function(Value)
        Cfg.AutoRandomFruit = Value
        SaveConfig()
    end
})

ShopTab:Section({ Title = "Shop Kẹo (Candy Event)" })

local function BuyCandyShop(label, ...)
    if not TestingEventRemote then
        WindUI:Notify({ Title = "Shop Kẹo", Content = "Không tìm thấy remote TestingEvent", Duration = 3 })
        return
    end
    local args = { ... }
    task.spawn(function()
        local ok, res = pcall(function()
            return TestingEventRemote:InvokeServer(unpack(args))
        end)
        WindUI:Notify({
            Title = "Shop Kẹo",
            Content = label .. ": " .. (ok and tostring(res or "Đã gửi") or "lỗi gọi remote"),
            Duration = 3
        })
    end)
end

ShopTab:Button({
    Title = "Random Fruit (100 Kẹo)",
    Callback = function() BuyCandyShop("Random Fruit", "CandyFruit", "Buy", 1, 1) end
})

ShopTab:Toggle({
    Title = "Auto Random Fruit (100 Kẹo)",
    Value = Cfg.AutoCandyRandomFruit,
    Callback = function(Value)
        Cfg.AutoCandyRandomFruit = Value
        SaveConfig()
    end
})

ShopTab:Button({
    Title = "20 Phút X2 EXP (50 Kẹo)",
    Callback = function() BuyCandyShop("20 Phút X2 EXP", "Candy", "Buy", 1, 1) end
})

ShopTab:Button({
    Title = "Refund Stat (75 Kẹo)",
    Callback = function() BuyCandyShop("Refund Stat", "Candy", "Buy", 1, 2) end
})

ShopTab:Button({
    Title = "Reroll Race (100 Kẹo)",
    Callback = function() BuyCandyShop("Reroll Race", "Candy", "Buy", 1, 3) end
})

-- ==========================================
-- TAB 7: NHÂN VẬT & HỆ THỐNG (INVENTORY, SORU, GEPPO, BUSO, ANTI-AFK)
-- ==========================================
PlayerTab:Section({ Title = "Túi Đồ & Tiện Ích Nhanh" })

local function OpenPlayerInventory()
    task.spawn(function()
        local ok1, res1 = false, nil
        local ok2, res2 = false, nil

        if InventoryRemote then
            ok1, res1 = pcall(function()
                return InventoryRemote:InvokeServer("Open")
            end)
        end
        if InventoryRemote1 then
            ok2, res2 = pcall(function()
                return InventoryRemote1:InvokeServer("Open")
            end)
        end

        -- Bật hiển thị khung Inventory trong PlayerGui nếu đang ẩn
        pcall(function()
            local pg = LocalPlayer:FindFirstChild("PlayerGui")
            local main = pg and pg:FindFirstChild("Main")
            if main then
                for _, child in ipairs(main:GetChildren()) do
                    if child:IsA("GuiObject") and string.find(string.lower(child.Name), "inventory", 1, true) then
                        child.Visible = true
                    end
                end
            end
        end)

        if not (InventoryRemote or InventoryRemote1) then
            WindUI:Notify({ Title = "Mở Túi Đồ", Content = "Không tìm thấy InventoryRequest / InventoryRequest1", Duration = 3 })
        else
            local infoText = (ok1 and res1 ~= nil and tostring(res1)) or (ok2 and res2 ~= nil and tostring(res2)) or "Đã gửi lệnh mở Túi Đồ"
            WindUI:Notify({ Title = "Túi Đồ (Inventory)", Content = infoText, Duration = 2.5 })
        end
    end)
end

PlayerTab:Button({
    Title = "Mở Túi Đồ (Open Inventory)",
    Desc = "Gửi InventoryRequest(\"Open\") & InventoryRequest1(\"Open\")",
    Callback = OpenPlayerInventory
})

PlayerTab:Section({ Title = "Hỗ Trợ Nhân Vật & Di Chuyển" })

PlayerTab:Toggle({
    Title = "Auto Bật Haki Buso",
    Value = Cfg.AutoBuso,
    Callback = function(Value)
        Cfg.AutoBuso = Value
        SaveConfig()
    end
})

PlayerTab:Toggle({
    Title = "Vô Hạn Năng Lượng (Inf Energy, phía client)",
    Value = Cfg.InfEnergy,
    Callback = function(Value)
        Cfg.InfEnergy = Value
        SaveConfig()
    end
})

PlayerTab:Toggle({
    Title = "Geppo Vô Hạn (No CD / Nhảy Không Trung Liên Tục)",
    Desc = "Nhảy trên không không giới hạn số lần & không cooldown (kết hợp CommE)",
    Value = Cfg.InfGeppo,
    Callback = function(Value)
        Cfg.InfGeppo = Value
        SaveConfig()
    end
})

-- ==========================================
-- HỆ THỐNG NO-CD SORU (GHI ĐÈ TRỰC TIẾP BOUNDACTIONSORU CỦA GAME)
-- ==========================================
local SharedSoruEffect = nil
pcall(function()
    local effMod = ReplicatedStorage:FindFirstChild("Effect")
    if effMod and effMod:IsA("ModuleScript") then
        SharedSoruEffect = require(effMod).new("Shared.Soru")
    end
end)

local function GetMaxSoruDistance()
    local data = LocalPlayer:FindFirstChild("Data")
    local race = data and data:FindFirstChild("Race")
    if race and race:IsA("ValueBase") and race.Value == "Human" and race:FindFirstChild("Evolved") then
        return 350
    end
    return 200
end

local function ExecuteNoCdSoru()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (hrp and hum and hum.Health > 0) then return end
    if hum.Sit or hrp.Anchored then return end

    if not CollectionService:HasTag(char, "Soru") then
        WindUI:Notify({
            Title = "No-CD Soru",
            Content = "Nhân vật chưa có kỹ năng Soru (FlashStep)!",
            Duration = 2.5
        })
        return
    end

    local maxRange = GetMaxSoruDistance()
    local startCFrame = hrp.CFrame
    local startPos = startCFrame.Position
    local targetPos = nil

    if Mouse and Mouse.Hit then
        local hitPos = Mouse.Hit.Position
        if IsSane(hitPos) then
            local diff = hitPos - startPos
            if diff.Magnitude > 0.5 then
                local dist = math.min(diff.Magnitude, maxRange)
                targetPos = startPos + diff.Unit * dist
            end
        end
    end

    if not targetPos then
        targetPos = startPos + startCFrame.LookVector * math.min(120, maxRange)
    end

    -- Giữ nguyên hướng xoay của nhân vật + cộng đúng offset Size.Y * 1.5 như LocalScript gốc
    local endCFrame = (startCFrame - startPos) + targetPos + Vector3.new(0, hrp.Size.Y * 1.5, 0)

    if CommE then
        pcall(function()
            CommE:FireServer("Soru", startCFrame, endCFrame)
        end)
    end
    if SharedSoruEffect then
        pcall(function()
            SharedSoruEffect:replicate({ CFrame = startCFrame })
        end)
    end

    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.CFrame = endCFrame

    if SharedSoruEffect then
        pcall(function()
            SharedSoruEffect:replicate({ CFrame = hrp.CFrame })
        end)
    end
end

local LastSoruActionTick = 0
local function OnSoruContextAction(_, inputState)
    if not (HubRunning and Cfg.NoCdSoru) then
        return Enum.ContextActionResult.Pass
    end
    if inputState ~= Enum.UserInputState.Begin then
        return Enum.ContextActionResult.Sink
    end
    if tick() - LastSoruActionTick < 0.05 then
        return Enum.ContextActionResult.Sink
    end
    LastSoruActionTick = tick()
    ExecuteNoCdSoru()
    return Enum.ContextActionResult.Sink
end

local function ApplyNoCdSoruBinding(enable)
    pcall(function()
        ContextActionService:UnbindAction("BoundActionSoru")
    end)
    if enable and HubRunning then
        pcall(function()
            ContextActionService:BindActionAtPriority(
                "BoundActionSoru",
                OnSoruContextAction,
                true,
                3000,
                Enum.KeyCode.R,
                Enum.KeyCode.ButtonR3
            )
            ContextActionService:SetTitle("BoundActionSoru", "FlashStep")
            ContextActionService:SetPosition("BoundActionSoru", UDim2.new(0.75, 0, -0.25, 0))
        end)
    end
end

table.insert(CleanupHooks, function()
    ApplyNoCdSoruBinding(false)
end)

if Cfg.NoCdSoru then
    ApplyNoCdSoruBinding(true)
end

-- Giữ bind ưu tiên cao sau khi LocalScript Soru của game vừa bind xong khi nhân vật spawn
RegisterThread(function()
    while HubRunning and task.wait(1.0) do
        if Cfg.NoCdSoru then
            local info = ContextActionService:GetBoundActionInfo("BoundActionSoru")
            if not info or info.priorityLevel ~= 3000 then
                ApplyNoCdSoruBinding(true)
            end
        end
    end
end)

PlayerTab:Toggle({
    Title = "Soru Không Hồi Chiêu (No CD Soru - Phím R / FlashStep)",
    Desc = "Ghi đè BoundActionSoru của game: bấm R hoặc nút FlashStep trên Mobile để dịch chuyển không cooldown.",
    Value = Cfg.NoCdSoru,
    Callback = function(Value)
        Cfg.NoCdSoru = Value
        SaveConfig()
        ApplyNoCdSoruBinding(Value)
    end
})

PlayerTab:Button({
    Title = "Dùng Soru Ngay (Dịch Chuyển Về Hướng Chuột)",
    Callback = ExecuteNoCdSoru
})

PlayerTab:Section({ Title = "Hiển Thị & Anti-AFK" })

PlayerTab:Toggle({
    Title = "Anti-AFK (Chống Kick Treo Máy 20 Phút)",
    Desc = "Tự động giả lập thao tác ngầm để không bị Roblox ngắt kết nối khi treo",
    Value = Cfg.AntiAfk,
    Callback = function(Value)
        Cfg.AntiAfk = Value
        SaveConfig()
    end
})

local OriginalFogEnd = Lighting.FogEnd
local OriginalFogStart = Lighting.FogStart

local function ApplyFog(remove)
    if remove then
        Lighting.FogEnd = 1e9
        Lighting.FogStart = 1e9
        for _, v in ipairs(Lighting:GetChildren()) do
            if v:IsA("Atmosphere") and v:GetAttribute("OrigDensity") == nil then
                v:SetAttribute("OrigDensity", v.Density)
                v.Density = 0
            end
        end
    else
        Lighting.FogEnd = OriginalFogEnd
        Lighting.FogStart = OriginalFogStart
        for _, v in ipairs(Lighting:GetChildren()) do
            if v:IsA("Atmosphere") and v:GetAttribute("OrigDensity") ~= nil then
                v.Density = v:GetAttribute("OrigDensity")
                v:SetAttribute("OrigDensity", nil)
            end
        end
    end
end

if Cfg.RemoveFog then
    ApplyFog(true)
end

PlayerTab:Toggle({
    Title = "Remove Fog (Xóa Sương Mù)",
    Value = Cfg.RemoveFog,
    Callback = function(Value)
        Cfg.RemoveFog = Value
        SaveConfig()
        ApplyFog(Value)
    end
})

table.insert(CleanupHooks, function()
    if Cfg.RemoveFog then
        Cfg.RemoveFog = false
        ApplyFog(false)
    end
end)

PlayerTab:Section({ Title = "Cấu Hình & Công Cụ" })

local DataParagraph = PlayerTab:Paragraph({
    Title = "Dữ Liệu Game & Config",
    Desc = "..."
})

RegisterThread(function()
    while HubRunning do
        pcall(function()
            DataParagraph:SetDesc(
                "Quest: " .. QuestCatalog.source .. " (" .. QuestCatalog.total .. " mục)" ..
                "\nĐiểm spawn quái: " .. SpawnCount .. " part / " .. (function() local n = 0 for _ in pairs(SpawnIndex) do n = n + 1 end return n end)() .. " loại" ..
                (#MissingRemotes > 0 and ("\nThiếu remote: " .. table.concat(MissingRemotes, ", ")) or "\nRemote: đủ") ..
                "\nAuto Save Config: " .. (CanSaveConfig and (ConfigLoadedFromDisk and "Đang bật (đã tải config cũ)" or "Đang bật") or "Executor không hỗ trợ writefile")
            )
        end)
        task.wait(5)
    end
end)

PlayerTab:Button({
    Title = "Reset Config Đã Lưu Về Mặc Định",
    Callback = function()
        local fresh = CloneDefaultConfig()
        for k, v in pairs(fresh) do
            Cfg[k] = v
        end
        WriteConfigNow()
        WindUI:Notify({
            Title = "Config Đã Reset",
            Content = "Đã đặt lại cấu hình mặc định. Chạy lại script để cập nhật toàn bộ nút bấm.",
            Duration = 4
        })
    end
})

PlayerTab:Button({
    Title = "Chạy RemoteSpy v3",
    Callback = function()
        task.spawn(function()
            loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-RemoteSpy-v3-33731"))()
        end)
    end
})

PlayerTab:Button({
    Title = "Chạy Dex++",
    Callback = function()
        task.spawn(function()
            loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-opensource-Dex-but-with-internal-script-search-239254"))()
        end)
    end
})

PlayerTab:Button({
    Title = "Unload & Đóng Hub Hoàn Toàn",
    Callback = function()
        if getgenv().BloxHubCleanup then getgenv().BloxHubCleanup() end
    end
})

-- ==========================================
-- 6. CÁC LUỒNG CHẠY NỀN (ANTI-AFK, GEPPO, ESP, STATS, SHOP)
-- ==========================================
local function TriggerAntiAfkPulse()
    if not (HubRunning and Cfg.AntiAfk and VirtualUser) then return end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end

RegisterConnection(LocalPlayer.Idled:Connect(function()
    TriggerAntiAfkPulse()
end))

RegisterThread(function()
    while HubRunning and task.wait(110) do
        TriggerAntiAfkPulse()
    end
end)

RegisterThread(function()
    while HubRunning and task.wait(0.25) do
        SafeRun("esp_fruit", UpdateFruitEsp)
    end
end)

RegisterConnection(Lighting:GetPropertyChangedSignal("FogEnd"):Connect(function()
    if HubRunning and Cfg.RemoveFog and Lighting.FogEnd < 1e8 then
        Lighting.FogEnd = 1e9
        Lighting.FogStart = 1e9
    end
end))

RegisterThread(function()
    while HubRunning and task.wait(1.5) do
        if Cfg.AutoRandomFruit and BFRandomRemote then
            pcall(function() BFRandomRemote:InvokeServer("Buy") end)
        end
    end
end)

RegisterThread(function()
    while HubRunning and task.wait(1.5) do
        if Cfg.AutoCandyRandomFruit and TestingEventRemote then
            pcall(function() TestingEventRemote:InvokeServer("CandyFruit", "Buy", 1, 1) end)
        end
    end
end)

local LastGeppoTick = 0
RegisterConnection(UserInputService.JumpRequest:Connect(function()
    if not (HubRunning and Cfg.InfGeppo) then return end
    if tick() - LastGeppoTick < 0.08 then return end

    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not (hum and hrp and hum.Health > 0) then return end

    if hum.FloorMaterial == Enum.Material.Air then
        LastGeppoTick = tick()
        local vel = hrp.AssemblyLinearVelocity
        hrp.AssemblyLinearVelocity = Vector3.new(vel.X, 75, vel.Z)
        if CommE then
            pcall(function()
                CommE:FireServer("Dodge", "Geppo", 50)
            end)
        end
    end
end))

local StatCandidates = {}
if AddStatRemote then
    table.insert(StatCandidates, { remote = AddStatRemote, label = "RequestAddStat(stat, n)", withAmount = true })
    table.insert(StatCandidates, { remote = AddStatRemote, label = "RequestAddStat(stat)", withAmount = false })
end
if AddStatAltRemote then
    table.insert(StatCandidates, { remote = AddStatAltRemote, label = "AddStat(stat, n)", withAmount = true })
    table.insert(StatCandidates, { remote = AddStatAltRemote, label = "AddStat(stat)", withAmount = false })
end

local StatWorking = nil
local StatCycleIndex = 1

local function FireStat(candidate, stat, amount)
    if candidate.withAmount then
        candidate.remote:FireServer(stat, amount)
    else
        candidate.remote:FireServer(stat)
    end
end

RegisterThread(function()
    while HubRunning and task.wait(0.2) do
        if Cfg.AutoStats and #Cfg.StatChoices > 0 then
            SafeRun("stats", function()
                local pointsObj = LocalPlayer:FindFirstChild("AvailablePoints")
                if not (pointsO