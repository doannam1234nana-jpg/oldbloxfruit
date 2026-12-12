--[[
    Cross Guild Hub (Beginner Preset • Default Swap Weapon • Height 9.5 • Fixed Shop & Inventory UI)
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
    ConfigVersion = 3,

    -- Auto Farm (Chuẩn người mới)
    AutoFarm = false,
    MoveMode = "TP Thẳng",
    AutoQuest = true,
    AutoAbandon = true,
    UseSpawnFallback = true,
    BringMob = true,
    BringRadius = 160,
    MobHeight = 9.5,
    SafeDodge = true,
    TweenSpeed = 650,
    SelectedWeapon = "Auto",

    -- Fast Attack (Mặc định Swap Weapon)
    FastAttack = true,
    AttackMethod = "Swap Weapon",
    SwapDelay = 0.08,
    AttackScale = 1.0,
    AttackDelay = 0.18,
    AttackReach = 20,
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
    BossHeight = 10.5,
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
        -- Cập nhật config cũ sang bản v3: độ cao chuẩn 9.5 và mặc định Swap Weapon
        if (tonumber(loaded.ConfigVersion) or 1) < 3 then
            Cfg.MobHeight = 9.5
            Cfg.BossHeight = 10.5
            Cfg.AttackMethod = "Swap Weapon"
            Cfg.ConfigVersion = 3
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
-- 4b. VŨ KHÍ: PROFILE ĐÁNH THƯỜNG & NHÓM VŨ KHÍ SWAP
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

-- Lấy danh sách vũ khí để Swap:
-- + Nếu người dùng chọn 1 vũ khí cụ thể -> ghép nó với 1 vũ khí chiến đấu bất kỳ khác (nếu có) để swap qua lại.
-- + Nếu người dùng để "Auto" (không chọn) -> lấy toàn bộ vũ khí chiến đấu đang có (tự chọn đại vũ khí có sẵn).
-- + Nếu chỉ có 1 vũ khí duy nhất -> trả về bảng 1 phần tử để luồng đánh thực hiện Unequip -> Equip liên tục.
local function GetSwapWeaponPool()
    local all, seen = {}, {}
    local function scan(container)
        if not container then return end
        for _, v in ipairs(container:GetChildren()) do
            if IsCombatWeapon(v) and not seen[v] then
                seen[v] = true
                table.insert(all, v)
            end
        end
    end
    scan(LocalPlayer.Character)
    scan(LocalPlayer:FindFirstChild("Backpack"))

    table.sort(all, function(a, b)
        local pa = ResolveProfile(a) ~= nil and 0 or 1
        local pb = ResolveProfile(b) ~= nil and 0 or 1
        if pa ~= pb then return pa < pb end
        return a.Name < b.Name
    end)

    if #all == 0 then return all end

    local wanted = Cfg.SelectedWeapon
    if wanted and wanted ~= "Auto" then
        local primary, secondary = nil, nil
        for _, tool in ipairs(all) do
            if tool.Name == wanted and not primary then
                primary = tool
            elseif not secondary then
                secondary = tool
            end
        end
        if primary then
            if secondary then
                return { primary, secondary }
            end
            return { primary }
        end
    end

    return all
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
-- 5. KHỞI TẠO CỬA SỔ WINDUI (GỌN CHO NGƯỜI MỚI)
-- ==========================================
Window = WindUI:CreateWindow({
    Title = "Cross Guild Hub",
    Icon = "swords",
    Author = "Auto Farm • Boss • Saber • Fruit • Shop",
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
-- TAB 1: AUTO FARM (CHỈ CẦN BẬT LÀ CHẠY)
-- ==========================================
local FarmStatusParagraph = FarmTab:Paragraph({
    Title = "Trạng Thái Farm Hiện Tại",
    Desc = "Đang kiểm tra Level..."
})

local CombatStatus = FarmTab:Paragraph({
    Title = "Gom Quái / Đánh Nhanh / Quest",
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
                    "\nNhiệm vụ: " .. q.Table .. " (Số " .. q.Number .. ") • Điểm spawn: " .. tostring(info and #info.parts or 0)
                )
            else
                FarmStatusParagraph:SetDesc("Level: " .. tostring(lv) .. "\nKhông có quest quái phù hợp trong map này")
            end
        end)
    end
end)

FarmTab:Section({ Title = "Bắt Đầu Nhanh (Đã Tối Ưu Sẵn)" })

local AutoFarmToggle = FarmTab:Toggle({
    Title = "Bật Auto Farm Quái",
    Desc = "Tự nhận nhiệm vụ, gom quái (độ cao 9.5) và đánh nhanh Swap Weapon",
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
    Title = "Chọn Vũ Khí (Auto = tự chọn đại vũ khí có sẵn)",
    Values = GetWeaponList(),
    Value = Cfg.SelectedWeapon,
    Callback = function(Option)
        Cfg.SelectedWeapon = Option
        SaveConfig()
    end
})

local AttackMethodDropdown = FarmTab:Dropdown({
    Title = "Kiểu Đánh Nhanh (Mặc định: Swap Weapon)",
    Desc = "Swap Weapon: tự đảo vũ khí liên tục (nếu chỉ có 1 vũ khí sẽ tự tháo-cầm lại).",
    Values = {"Swap Weapon", "Auto", "Remote", "Activate", "Click"},
    Value = Cfg.AttackMethod,
    Callback = function(Option)
        Cfg.AttackMethod = Option
        SaveConfig()
    end
})

local BringMobToggle = FarmTab:Toggle({
    Title = "Gom Quái Về 1 Chỗ (Bring Mob)",
    Value = Cfg.BringMob,
    Callback = function(Value)
        Cfg.BringMob = Value
        SaveConfig()
    end
})

local AutoQuestToggle = FarmTab:Toggle({
    Title = "Tự Nhận Nhiệm Vụ (Auto Quest)",
    Value = Cfg.AutoQuest,
    Callback = function(Value)
        Cfg.AutoQuest = Value
        SaveConfig()
    end
})

FarmTab:Button({
    Title = "Làm Mới Danh Sách Vũ Khí",
    Callback = function()
        WeaponDropdown:Refresh(GetWeaponList(), Cfg.SelectedWeapon)
    end
})

FarmTab:Button({
    Title = "Khôi Phục Cài Đặt Chuẩn Người Mới (1-Click)",
    Desc = "Đặt lại độ cao 9.5, Swap Weapon, Auto vũ khí, Bring Mob & Auto Quest",
    Callback = function()
        Cfg.SelectedWeapon = "Auto"
        Cfg.AttackMethod = "Swap Weapon"
        Cfg.FastAttack = true
        Cfg.SwapDelay = 0.08
        Cfg.MobHeight = 9.5
        Cfg.BossHeight = 10.5
        Cfg.BringMob = true
        Cfg.BringRadius = 160
        Cfg.AutoQuest = true
        Cfg.AutoAbandon = true
        Cfg.UseSpawnFallback = true
        Cfg.SafeDodge = true
        Cfg.MoveMode = "TP Thẳng"
        SaveConfig()

        pcall(function() WeaponDropdown:Refresh(GetWeaponList(), "Auto") end)
        pcall(function() AttackMethodDropdown:Set("Swap Weapon") end)
        pcall(function() BringMobToggle:Set(true) end)
        pcall(function() AutoQuestToggle:Set(true) end)

        WindUI:Notify({
            Title = "Cài Đặt Chuẩn Người Mới",
            Content = "Đã đặt độ cao 9.5, Swap Weapon & tự động chọn vũ khí!",
            Duration = 3
        })
    end
})

FarmTab:Section({ Title = "Cài Đặt Nâng Cao (Không Cần Chỉnh Nếu Đã Ổn)" })

FarmTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Quái (Chuẩn 9.5)",
    Desc = "9.5 là mức chuẩn vừa đánh trúng quái vừa không bị quái đánh.",
    Step = 0.5,
    Value = { Min = 6, Max = 15, Default = Cfg.MobHeight },
    Callback = function(Value)
        Cfg.MobHeight = Value
        SaveConfig()
    end
})

FarmTab:Slider({
    Title = "Tốc Độ Đổi / Tháo-Cầm Vũ Khí (Swap Delay - giây)",
    Step = 0.01,
    Value = { Min = 0.04, Max = 0.30, Default = Cfg.SwapDelay },
    Callback = function(Value)
        Cfg.SwapDelay = tonumber(Value) or 0.08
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

FarmTab:Toggle({
    Title = "Auto Bay Cao Hồi Máu Khi HP < 35%",
    Value = Cfg.SafeDodge,
    Callback = function(Value)
        Cfg.SafeDodge = Value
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

FarmTab:Toggle({
    Title = "Bật Đánh Nhanh (Fast Attack)",
    Value = Cfg.FastAttack,
    Callback = function(Value)
        Cfg.FastAttack = Value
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
    Title = "Độ Cao Đứng Trên Đầu Boss (Chuẩn 10.5)",
    Step = 0.5,
    Value = { Min = 7, Max = 16, Default = Cfg.BossHeight },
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
ShopTab:Section({ Title = "Shop Trái Ác Quỷ (Devil Fruit Dealer & Random)" })

local FruitStockParagraph = ShopTab:Paragraph({
    Title = "Kho Trái Ác Quỷ Đang Bán (Fruit Dealer Stock)",
    Desc = "Bấm nút bên dưới để kiểm tra trái đang bán (không làm kẹt màn hình)."
})

local function FormatFruitStock(data)
    if type(data) ~= "table" then
        return tostring(data or "Không có dữ liệu từ server")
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
        return "Hiện không có trái nào trong stock"
    end
    table.sort(items)
    return table.concat(items, "\n• ")
end

local function CloseStuckShopUIs()
    pcall(function()
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        if pg then
            for _, gui in ipairs(pg:GetDescendants()) do
                if gui:IsA("GuiObject") then
                    local n = string.lower(gui.Name)
                    if string.find(n, "fruitshop", 1, true)
                        or string.find(n, "fruitdealer", 1, true)
                        or string.find(n, "fruitstock", 1, true)
                        or n == "shop" then
                        gui.Visible = false
                    end
                end
            end
        end
        if workspace.CurrentCamera then
            workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
        end
    end)
    WindUI:Notify({
        Title = "Thoát Giao Diện",
        Content = "Đã đóng toàn bộ khung Shop bị kẹt trên màn hình!",
        Duration = 2.5
    })
end

ShopTab:Button({
    Title = "Xem Kho Trái Ác Quỷ (FruitStockRequest)",
    Desc = "Gửi FruitStockRequest(\"Info\") và hiển thị danh sách trái ngay trên Hub",
    Callback = function()
        if not FruitStockRemote then
            WindUI:Notify({ Title = "Devil Fruit Dealer", Content = "Không tìm thấy remote FruitStockRequest", Duration = 3 })
            return
        end
        task.spawn(function()
            local ok, res = pcall(function()
                return FruitStockRemote:InvokeServer("Info")
            end)
            local text = ok and FormatFruitStock(res) or "Lỗi gọi FruitStockRequest"
            pcall(function()
                FruitStockParagraph:SetDesc("• " .. text)
            end)
            WindUI:Notify({
                Title = "Devil Fruit Dealer Stock",
                Content = text,
                Duration = 5
            })
        end)
    end
})

ShopTab:Button({
    Title = "Đóng Shop / Thoát Giao Diện Bị Kẹt",
    Desc = "Bấm nếu lỡ mở Shop của game bị kẹt không bấm X thoát được",
    Callback = CloseStuckShopUIs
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

ShopTab:Section({ Title = "Mua Phụ Kiện & Kỹ Năng Từ Xa" })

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
PlayerTab:Section({ Title = "Túi Đồ (Inventory - Tự Dọn GUI Dư Khi Đóng)" })

local function HideAllInventoryGuis()
    pcall(function()
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        if not pg then return end
        for _, obj in ipairs(pg:GetDescendants()) do
            if obj:IsA("GuiObject") and string.find(string.lower(obj.Name), "inventory", 1, true) then
                obj.Visible = false
            end
        end
    end)
end

local function BindInventoryCloseCleanup()
    pcall(function()
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        if not pg then return end
        for _, obj in ipairs(pg:GetDescendants()) do
            if obj:IsA("GuiObject") and string.find(string.lower(obj.Name), "inventory", 1, true) then
                for _, btn in ipairs(obj:GetDescendants()) do
                    if (btn:IsA("TextButton") or btn:IsA("ImageButton")) and not btn:GetAttribute("CrossGuildCloseHooked") then
                        local bn = string.lower(btn.Name)
                        local bt = btn:IsA("TextButton") and string.lower(btn.Text or "") or ""
                        if string.find(bn, "close", 1, true)
                            or string.find(bn, "exit", 1, true)
                            or bn == "x"
                            or bt == "x"
                            or string.find(bt, "close", 1, true) then
                            btn:SetAttribute("CrossGuildCloseHooked", true)
                            RegisterConnection(btn.MouseButton1Click:Connect(function()
                                task.defer(HideAllInventoryGuis)
                            end))
                        end
                    end
                end
            end
        end
    end)
end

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

        task.wait(0.2)
        BindInventoryCloseCleanup()

        if not (InventoryRemote or InventoryRemote1) then
            WindUI:Notify({ Title = "Mở Túi Đồ", Content = "Không tìm thấy InventoryRequest / InventoryRequest1", Duration = 3 })
        else
            local infoText = (ok1 and res1 ~= nil and tostring(res1)) or (ok2 and res2 ~= nil and tostring(res2)) or "Đã gửi lệnh mở Túi Đồ"
            WindUI:Notify({ Title = "Túi Đồ (Inventory)", Content = infoText, Duration = 2.5 })
        end
    end)
end

local function ClosePlayerInventory()
    task.spawn(function()
        if InventoryRemote then
            pcall(function() InventoryRemote:InvokeServer("Close") end)
        end
        if InventoryRemote1 then
            pcall(function() InventoryRemote1:InvokeServer("Close") end)
        end
        HideAllInventoryGuis()
        WindUI:Notify({ Title = "Túi Đồ (Inventory)", Content = "Đã đóng Túi Đồ và xóa GUI dư trên màn hình!", Duration = 2.5 })
    end)
end

PlayerTab:Button({
    Title = "Mở Túi Đồ (Open Inventory)",
    Desc = "Gửi InventoryRequest(\"Open\") & InventoryRequest1(\"Open\")",
    Callback = OpenPlayerInventory
})

PlayerTab:Button({
    Title = "Đóng Túi Đồ / Xóa GUI Dư (Close Inventory)",
    Desc = "Dọn sạch toàn bộ khung Inventory còn sót trên màn hình",
    Callback = ClosePlayerInventory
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
    Desc = "Bấm R hoặc nút FlashStep trên Mobile để dịch chuyển không cooldown.",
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
                if not (pointsObj and pointsObj:IsA("ValueBase")) then
                    StatStatusParagraph:SetDesc("Không thấy Player.AvailablePoints")
                    return
                end
                local points = tonumber(pointsObj.Value) or 0
                if points <= 0 then return end

                local list = Cfg.StatChoices
                if StatCycleIndex > #list then StatCycleIndex = 1 end
                local stat = list[StatCycleIndex]
                StatCycleIndex = StatCycleIndex + 1

                local statObj = LocalPlayer:FindFirstChild(stat)
                if not (statObj and statObj:IsA("ValueBase") and table.find(GAME.StatNames, stat)) then
                    StatStatusParagraph:SetDesc("Chỉ số '" .. tostring(stat) .. "' không tồn tại trên Player")
                    return
                end

                local amount = math.max(1, math.min(tonumber(Cfg.StatAmount) or 1, points))

                if StatWorking then
                    FireStat(StatWorking, stat, amount)
                    StatStatusParagraph:SetDesc("Đang dùng: " .. StatWorking.label .. " | điểm còn: " .. tostring(points))
                    return
                end

                for _, cand in ipairs(StatCandidates) do
                    if (cand.deadUntil or 0) <= tick() then
                        local before = statObj.Value
                        FireStat(cand, stat, amount)
                        task.wait(0.7)
                        if statObj.Value > before then
                            StatWorking = cand
                            StatStatusParagraph:SetDesc("Đã xác định chữ ký: " .. cand.label)
                            return
                        end
                        cand.deadUntil = tick() + 60
                    end
                end

                StatStatusParagraph:SetDesc("Chưa chữ ký nào làm chỉ số tăng. Dùng RemoteSpy bấm cộng điểm tay để lấy chữ ký thật.")
            end)
        end
    end
end)

RegisterThread(function()
    local Energy = LocalPlayer:WaitForChild("Energy", 10)
    local MaxEnergy = LocalPlayer:WaitForChild("MaxEnergy", 10)

    if Energy and MaxEnergy then
        RegisterConnection(Energy:GetPropertyChangedSignal("Value"):Connect(function()
            if HubRunning and Cfg.InfEnergy and Energy.Value < MaxEnergy.Value then
                Energy.Value = MaxEnergy.Value
            end
        end))

        RegisterConnection(RunService.Heartbeat:Connect(function()
            if HubRunning and Cfg.InfEnergy and Energy.Value < MaxEnergy.Value then
                Energy.Value = MaxEnergy.Value
            end
        end))
    end
end)

local LastBusoFire = 0
local function EnsureBusoActive()
    if not (Cfg.AutoBuso and EquipBusoRemote) then return end
    local hasBuso = LocalPlayer:FindFirstChild("HasBuso")
    if not (hasBuso and hasBuso:IsA("BoolValue") and hasBuso.Value == true) then return end

    local char = LocalPlayer.Character
    if not char then return end
    if char:GetAttribute("BusoVisualActive") == true then return end

    if tick() - LastBusoFire < 3 then return end
    LastBusoFire = tick()
    pcall(function() EquipBusoRemote:FireServer() end)
end

RegisterConnection(LocalPlayer.CharacterAdded:Connect(function()
    if not HubRunning then return end
    task.wait(1.6)
    EnsureBusoActive()
    if Cfg.NoCdSoru then
        ApplyNoCdSoruBinding(true)
    end
end))

local function MoveToTarget(hrp, targetCFrame, dt)
    if Cfg.MoveMode == "TP Thẳng" then
        hrp.CFrame = targetCFrame
    else
        local currentPos = hrp.Position
        local targetPos = targetCFrame.Position
        local diff = targetPos - currentPos
        local dist = diff.Magnitude

        if dist <= 4 then
            hrp.CFrame = targetCFrame
        else
            local step = math.min(dist, Cfg.TweenSpeed * dt)
            local nextPos = currentPos + (diff.Unit * step)
            hrp.CFrame = CFrame.new(nextPos) * CFrame.Angles(math.rad(-90), 0, 0)
        end
    end
end

-- ==========================================
-- 7. BRING MOB (BẢN GỐC) + FAST ATTACK (SWAP WEAPON & UNEQUIP-EQUIP)
-- ==========================================
local CurrentTarget = nil
local IsTargetingBoss = false
local IsDodgingLowHP = false
local HoverPos = nil
local LookDown = CFrame.Angles(math.rad(-90), 0, 0)

local Bring = {
    anchor = nil, name = nil, claim = nil,
    pinned = {}, retryAt = {}, fails = {}, lostAt = {},
    total = 0, held = 0, ownershipKnown = true
}

local Attack = {
    step = 1, swapIdx = 0, tool = nil, last = 0, lastDelay = 0, nextAt = 0, burstStart = nil, lastDamageAt = 0,
    health = setmetatable({}, { __mode = "k" }),
    sent = 0, confirmed = 0, resyncs = 0,
    rung = {},
    worked = {},
    switches = 0,
    weapon = nil, method = nil, known = false
}

local function GetAlive(mob)
    if not (mob and mob.Parent) then return nil end
    local hum = mob:FindFirstChildOfClass("Humanoid")
    local root = mob:FindFirstChild("HumanoidRootPart")
    if hum and root and hum.Health > 0 and IsSane(root.Position) then
        return hum, root
    end
    return nil
end

local function EquipWeapon()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end

    if Cfg.FastAttack and Cfg.AttackMethod == "Swap Weapon" then
        local swapPool = GetSwapWeaponPool()
        if #swapPool >= 1 then
            local equipped = char:FindFirstChildOfClass("Tool")
            if equipped and IsCombatWeapon(equipped) then
                return equipped
            end
            hum:EquipTool(swapPool[1])
            return swapPool[1]
        end
    end

    local targetName = Cfg.SelectedWeapon
    local equipped = char:FindFirstChildOfClass("Tool")
    if equipped then
        if targetName == "Auto" and IsCombatWeapon(equipped) then
            return equipped
        end
        if targetName ~= "Auto" and equipped.Name == targetName then return equipped end
    end

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not backpack then return equipped end

    local pick, profiled, fallbackPick = nil, nil, nil
    for _, tool in ipairs(backpack:GetChildren()) do
        if tool:IsA("Tool") then
            if targetName ~= "Auto" then
                if tool.Name == targetName then pick = tool break end
            elseif IsCombatWeapon(tool) then
                if ResolveProfile(tool) then
                    profiled = profiled or tool
                else
                    fallbackPick = fallbackPick or tool
                end
            end
        end
    end
    pick = pick or profiled or fallbackPick

    if pick then
        hum:EquipTool(pick)
        return pick
    end
    return equipped
end

local StabilizerOn = false

local function StabilizeCharacter(hrp)
    local bv = hrp:FindFirstChild("FarmStabilizer")
    if not bv then
        bv = Instance.new("BodyVelocity")
        bv.Name = "FarmStabilizer"
        bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        bv.Velocity = Vector3.zero
        bv.Parent = hrp
    end
    bv.Velocity = Vector3.zero
    StabilizerOn = true
end

local function DropStabilizer()
    if not StabilizerOn then return end
    StabilizerOn = false
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local bv = hrp and hrp:FindFirstChild("FarmStabilizer")
    if bv then bv:Destroy() end
end

local function OwnsPart(part)
    if isnetworkowner then
        local ok, owned = pcall(isnetworkowner, part)
        if ok then return owned == true end
    end
    local ok, age = pcall(function() return part.ReceiveAge end)
    if ok and type(age) == "number" then return age == 0 end
    return nil
end

local function Release(mob)
    local rec = Bring.pinned[mob]
    if not rec then return end
    Bring.pinned[mob] = nil
    pcall(function()
        rec.hum.WalkSpeed = rec.walkSpeed
        rec.hum.JumpPower = rec.jumpPower
        for _, part in ipairs(rec.parts) do
            if part.Parent then part.CanCollide = true end
        end
    end)
end

local function ReleaseAll()
    local mobs = {}
    for mob in pairs(Bring.pinned) do table.insert(mobs, mob) end
    for _, mob in ipairs(mobs) do Release(mob) end
    table.clear(Bring.retryAt)
    table.clear(Bring.fails)
    table.clear(Bring.lostAt)
    Bring.anchor, Bring.name, Bring.claim = nil, nil, nil
    Bring.total, Bring.held = 0, 0
end

local function Pin(mob, hum, root, anchorPos)
    local rec = Bring.pinned[mob]
    if not rec then
        rec = { hum = hum, walkSpeed = hum.WalkSpeed, jumpPower = hum.JumpPower, parts = {} }
        for _, part in ipairs(mob:GetDescendants()) do
            if part:IsA("BasePart") and part.CanCollide then
                table.insert(rec.parts, part)
            end
        end
        Bring.pinned[mob] = rec
    end

    hum.WalkSpeed = 0
    hum.JumpPower = 0
    for _, part in ipairs(rec.parts) do
        part.CanCollide = false
    end
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    root.CFrame = CFrame.new(anchorPos)
end

local function PickAnchor(mobs, radius)
    local best, bestCount = nil, 0
    for _, a in ipairs(mobs) do
        local count = 0
        for _, b in ipairs(mobs) do
            if (a.root.Position - b.root.Position).Magnitude <= radius then count = count + 1 end
        end
        if count > bestCount then best, bestCount = a, count end
    end
    return best and best.root.Position or nil
end

local function UpdateBring()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local folder = workspace:FindFirstChild("Enemies")

    if not (HubRunning and Cfg.AutoFarm and Cfg.BringMob and not IsTargetingBoss and not Cfg.AutoSaber
        and hrp and hum and hum.Health > 0 and folder) then
        if Bring.anchor or next(Bring.pinned) then ReleaseAll() end
        return
    end

    pcall(function()
        if sethiddenproperty then
            sethiddenproperty(LocalPlayer, "SimulationRadius", math.huge)
            sethiddenproperty(LocalPlayer, "MaximumSimulationRadius", math.huge)
        end
        LocalPlayer.SimulationRadius = math.huge
    end)

    local questInfo = GetCurrentQuestInfo()
    if not questInfo then
        if Bring.anchor or next(Bring.pinned) then ReleaseAll() end
        return
    end

    local name = questInfo.Enemy
    if Bring.name ~= name then
        ReleaseAll()
        Bring.name = name
    end

    local mobs, seen = {}, {}
    for _, mob in ipairs(folder:GetChildren()) do
        if mob.Name == name then
            local mHum, root = GetAlive(mob)
            if mHum then
                table.insert(mobs, { mob = mob, hum = mHum, root = root })
                seen[mob] = true
            end
        end
    end
    for mob in pairs(Bring.pinned) do
        if not seen[mob] then Release(mob) end
    end
    for _, map in ipairs({ Bring.retryAt, Bring.fails, Bring.lostAt }) do
        for mob in pairs(map) do
            if not seen[mob] then map[mob] = nil end
        end
    end

    local radius = Cfg.BringRadius
    local anchorInUse = false
    if Bring.anchor then
        for _, m in ipairs(mobs) do
            if (m.root.Position - Bring.anchor).Magnitude <= radius then
                anchorInUse = true
                break
            end
        end
    end
    if not anchorInUse then
        Bring.anchor = PickAnchor(mobs, radius)
    end

    local now = tick()
    local total, held = 0, 0
    local candidate, candidateDist = nil, math.huge

    for _, m in ipairs(mobs) do
        if Bring.anchor and (m.root.Position - Bring.anchor).Magnitude <= radius then
            total = total + 1
            local owned = OwnsPart(m.root)
            Bring.ownershipKnown = owned ~= nil

            if owned ~= false then
                Bring.lostAt[m.mob] = nil
                Bring.fails[m.mob] = nil
                Pin(m.mob, m.hum, m.root, Bring.anchor)
                held = held + 1
            else
                if Bring.pinned[m.mob] then
                    local lostAt = Bring.lostAt[m.mob] or now
                    Bring.lostAt[m.mob] = lostAt
                    if now - lostAt < 0.25 then
                        Pin(m.mob, m.hum, m.root, Bring.anchor)
                    else
                        Release(m.mob)
                    end
                end
                if not m.root.Anchored and now >= (Bring.retryAt[m.mob] or 0) then
                    local dist = (hrp.Position - m.root.Position).Magnitude
                    if dist < candidateDist then
                        candidate, candidateDist = m, dist
                    end
                end
            end
        else
            Release(m.mob)
        end
    end
    Bring.total, Bring.held = total, held

    local claim = Bring.claim
    if claim then
        local _, root = GetAlive(claim.mob)
        if not root or OwnsPart(root) ~= false then
            Bring.claim = nil
        elseif (claim.arrivedAt and now - claim.arrivedAt > Cfg.ClaimTimeout)
            or (not claim.arrivedAt and now - claim.startedAt > 3) then
            local fails = (Bring.fails[claim.mob] or 0) + 1
            Bring.fails[claim.mob] = fails
            Bring.retryAt[claim.mob] = now + Cfg.ClaimRetry * fails
            Bring.claim = nil
        end
    end

    local chestTp = Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng"
    if IsDodgingLowHP or chestTp or CollectingFruits or Cfg.AutoSaber then
        Bring.claim = nil
    elseif not Bring.claim and candidate and now >= (Bring.retryAt[candidate.mob] or 0) then
        Bring.claim = { mob = candidate.mob, root = candidate.root, startedAt = now }
    end
end

RegisterConnection({ Disconnect = ReleaseAll })

RegisterConnection(RunService.Heartbeat:Connect(function()
    SafeRun("bring", UpdateBring)
end))

local CharParts, CharPartsFor, CharPartsAt = {}, nil, 0

local function RefreshCharParts(char)
    table.clear(CharParts)
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then table.insert(CharParts, part) end
    end
    CharPartsFor, CharPartsAt = char, tick()
end

RegisterConnection(RunService.Stepped:Connect(function()
    for _, rec in pairs(Bring.pinned) do
        for _, part in ipairs(rec.parts) do
            if part.Parent then part.CanCollide = false end
        end
    end

    local combatActive = HubRunning and (Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses or Cfg.AutoSaber)
    if combatActive and not (Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng") and not CollectingFruits then
        local char = LocalPlayer.Character
        if char then
            if CharPartsFor ~= char or tick() - CharPartsAt > 2 then RefreshCharParts(char) end
            for _, part in ipairs(CharParts) do part.CanCollide = false end
        end
    end
end))

-- ==========================================
-- FAST ATTACK (SWAP WEAPON / UNEQUIP-EQUIP / REMOTE / ACTIVATE / CLICK)
-- ==========================================
local function WantedName()
    if AutoSaberCombat or IsTargetingBoss then
        return CurrentTarget and CurrentTarget.Name
    end
    if Cfg.AutoFarm then
        local q = GetCurrentQuestInfo()
        return q and q.Enemy
    end
    return nil
end

local function ScanReach(origin, name)
    local folder = workspace:FindFirstChild("Enemies")
    if not folder then return false, false end

    local reach = (AutoSaberCombat or IsTargetingBoss) and math.max(Cfg.AttackReach, 26) or Cfg.AttackReach
    local inReach, damaged = false, false
    for _, mob in ipairs(folder:GetChildren()) do
        local hum = mob:FindFirstChildOfClass("Humanoid")
        local root = mob:FindFirstChild("HumanoidRootPart")
        if hum and root and (root.Position - origin).Magnitude <= reach then
            local before = Attack.health[hum]
            if before and hum.Health < before then damaged = true end
            Attack.health[hum] = hum.Health
            if mob.Name == name and hum.Health > 0 then inReach = true end
        end
    end
    return inReach, damaged
end

local VirtualInputManager = nil
pcall(function() VirtualInputManager = game:GetService("VirtualInputManager") end)

local function ClickScreen()
    local cam = workspace.CurrentCamera
    if not cam then return false end
    local size = cam.ViewportSize
    local x, y = size.X * 0.5, size.Y * 0.62

    if VirtualInputManager then
        local ok = pcall(function()
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 0)
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 0)
        end)
        if ok then return true end
    end
    if mouse1click then
        local ok = pcall(mouse1click)
        return ok
    end
    return false
end

local LADDER_WITH_PROFILE = { "remote", "activate", "click" }
local LADDER_NO_PROFILE = { "activate", "click" }

local function PickMethod(tool, profile)
    local mode = Cfg.AttackMethod
    if mode == "Swap Weapon" then return "swap", nil end
    if mode == "Remote" then return (profile and "remote" or "activate"), nil end
    if mode == "Activate" then return "activate", nil end
    if mode == "Click" then return "click", nil end

    local ladder = profile and LADDER_WITH_PROFILE or LADDER_NO_PROFILE
    local rung = Attack.rung[tool.Name] or 1
    if rung > #ladder then
        rung = 1
        Attack.rung[tool.Name] = 1
    end
    return ladder[rung], ladder
end

local function FireToolInstantHit(tool)
    if not tool then return end
    local profile, remote = ResolveProfile(tool)
    if profile and remote then
        if profile.m1Tag then
            remote:FireServer("M1", 1)
        else
            remote:FireServer(1)
        end
    end
    pcall(function() tool:Activate() end)
end

local function UpdateAttack()
    local combat = Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses or AutoSaberCombat
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local name = combat and WantedName() or nil

    local attackAllowed = Cfg.FastAttack or AutoSaberCombat
    if not (HubRunning and attackAllowed and hrp and hum and hum.Health > 0 and name and not CollectingFruits) then
        Attack.burstStart = nil
        return
    end

    local now = tick()
    local inReach, damaged = ScanReach(hrp.Position, name)

    if damaged then
        Attack.confirmed = Attack.confirmed + 1
        Attack.lastDamageAt = now
    end

    -- CHẾ ĐỘ MẶC ĐỊNH: SWAP WEAPON (ĐẢO VŨ KHÍ HOẶC UNEQUIP -> EQUIP NẾU CHỈ CÓ 1 VŨ KHÍ)
    if Cfg.AttackMethod == "Swap Weapon" then
        if not inReach then
            Attack.burstStart = nil
            return
        end
        if now < Attack.nextAt then return end

        local swapPool = GetSwapWeaponPool()
        local delay = math.max(0.04, tonumber(Cfg.SwapDelay) or 0.08)

        if #swapPool >= 2 then
            Attack.swapIdx = (Attack.swapIdx % #swapPool) + 1
            local nextTool = swapPool[Attack.swapIdx]
            if nextTool and nextTool.Parent then
                if nextTool.Parent ~= char then
                    hum:EquipTool(nextTool)
                end
                FireToolInstantHit(nextTool)
                Attack.weapon = nextTool.Name .. " (Swap x" .. #swapPool .. ")"
                Attack.method = "swap"
                Attack.known = true
                Attack.sent = Attack.sent + 1
                Attack.last = now
                Attack.lastDelay = delay
                Attack.nextAt = now + delay
                return
            end
        elseif #swapPool == 1 then
            local singleTool = swapPool[1]
            if singleTool and singleTool.Parent then
                pcall(function() hum:UnequipTools() end)
                pcall(function() hum:EquipTool(singleTool) end)
                FireToolInstantHit(singleTool)
                Attack.weapon = singleTool.Name .. " (Unequip-Equip)"
                Attack.method = "swap"
                Attack.known = true
                Attack.sent = Attack.sent + 1
                Attack.last = now
                Attack.lastDelay = delay
                Attack.nextAt = now + delay
                return
            end
        end
    end

    local tool = char:FindFirstChildOfClass("Tool")
    if not tool then
        Attack.burstStart = nil
        return
    end

    local profile, remote = ResolveProfile(tool)
    local method, ladder = PickMethod(tool, profile)
    if method == "swap" then
        method = profile and "remote" or "activate"
    end
    Attack.weapon, Attack.method, Attack.known = tool.Name, method, profile ~= nil

    if damaged then
        local worked = Attack.worked[tool.Name]
        if not worked then
            worked = {}
            Attack.worked[tool.Name] = worked
        end
        worked[method] = true
    end
    if not inReach then
        Attack.burstStart = nil
        return
    end
    Attack.burstStart = Attack.burstStart or now

    local stall = Cfg.StallResync
    if stall > 0 and now - math.max(Attack.burstStart, Attack.lastDamageAt) > stall then
        local worked = Attack.worked[tool.Name]
        if ladder and not (worked and worked[method]) then
            Attack.rung[tool.Name] = (Attack.rung[tool.Name] or 1) + 1
            Attack.switches = Attack.switches + 1
        end
        Attack.step = 1
        Attack.nextAt = now + Cfg.ComboResetTime + 0.1
        Attack.burstStart = Attack.nextAt
        Attack.resyncs = Attack.resyncs + 1
        return
    end

    if now < Attack.nextAt then return end

    local resetAfter = math.max(Cfg.ComboResetTime, Attack.lastDelay + 0.6)
    if tool ~= Attack.tool or now - Attack.last > resetAfter then
        Attack.step = 1
        Attack.tool = tool
    end

    local delay
    if method == "remote" and profile then
        if Attack.step > profile.combo then Attack.step = 1 end
        local sentStep = Attack.step
        if profile.m1Tag then
            remote:FireServer("M1", sentStep)
        else
            remote:FireServer(sentStep)
        end
        delay = (profile.after[sentStep] or 0.3) * (tonumber(Cfg.AttackScale) or 1)
        if sentStep >= profile.combo then delay = delay + (tonumber(Cfg.FinisherDelay) or 0) end
        Attack.step = sentStep % profile.combo + 1
    elseif method == "activate" then
        tool:Activate()
        delay = tonumber(Cfg.AttackDelay) or 0.18
    else
        ClickScreen()
        delay = tonumber(Cfg.AttackDelay) or 0.18
    end
    delay = math.max(delay, 0.05)

    Attack.sent = Attack.sent + 1
    Attack.last = now
    Attack.lastDelay = delay
    Attack.nextAt = now + delay
end

RegisterConnection(RunService.Heartbeat:Connect(function()
    SafeRun("attack", UpdateAttack)
end))

-- ==========================================
-- LUỒNG DI CHUYỂN TRÊN ĐẦU (ĐỘ CAO CHUẨN 9.5)
-- ==========================================
local function UpdateMovement(dt)
    local isCombatActive = Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses or Cfg.AutoSaber
    if not (HubRunning and isCombatActive) then
        DropStabilizer()
        return
    end
    if CollectingFruits or (Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng") then return end

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (hrp and hum and hum.Health > 0) then return end

    StabilizeCharacter(hrp)

    if Cfg.AutoSaber and not AutoSaberCombat then
        return
    end

    if Cfg.SafeDodge then
        local hpRatio = hum.Health / math.max(hum.MaxHealth, 1)
        if hpRatio < 0.35 then
            IsDodgingLowHP = true
        elseif hpRatio > 0.75 then
            IsDodgingLowHP = false
        end
    else
        IsDodgingLowHP = false
    end

    local claim = Bring.claim
    if claim and not IsDodgingLowHP and claim.root.Parent then
        local goal = claim.root.Position + Vector3.new(0, 6, 0)
        MoveToTarget(hrp, CFrame.new(goal) * LookDown, dt)
        if not claim.arrivedAt and (hrp.Position - goal).Magnitude <= 8 then
            claim.arrivedAt = tick()
        end
        return
    end

    local eHum, eRoot = GetAlive(CurrentTarget)
    if CurrentTarget and not eHum then
        CurrentTarget = nil
        if not AutoSaberCombat then
            IsTargetingBoss = false
        end
    end

    local basePos = nil
    if not IsTargetingBoss and not AutoSaberCombat and Bring.anchor and Bring.held > 0 then
        basePos = Bring.anchor
    elseif eRoot then
        basePos = eRoot.Position
    elseif HoverPos then
        basePos = HoverPos
    end
    if not basePos then return end

    local bossModeActive = IsTargetingBoss or AutoSaberCombat
    local distAbove = IsDodgingLowHP and 28 or (bossModeActive and Cfg.BossHeight or Cfg.MobHeight)
    MoveToTarget(hrp, CFrame.new(basePos + Vector3.new(0, distAbove, 0)) * LookDown, dt)
end

RegisterConnection(RunService.Heartbeat:Connect(function(dt)
    SafeRun("move", UpdateMovement, dt)
end))

-- ==========================================
-- 8. LOGIC AUTO SABER (FULL PUZZLE + BOSS)
-- ==========================================
local function IsPlateLimeGreen(btn)
    if not (btn and btn:IsA("BasePart")) then return false end
    if btn.BrickColor == BrickColor.new("Lime green") or btn.BrickColor.Name == "Lime green" then
        return true
    end
    local c = btn.Color
    return (c.G > 0.75 and c.R < 0.35 and c.B < 0.35)
end

local function FindToolOwned(toolName)
    local char = LocalPlayer.Character
    if char then
        for _, v in ipairs(char:GetChildren()) do
            if v:IsA("Tool") and (v.Name == toolName or string.find(v.Name, toolName, 1, true)) then
                return v
            end
        end
    end
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if bp then
        for _, v in ipairs(bp:GetChildren()) do
            if v:IsA("Tool") and (v.Name == toolName or string.find(v.Name, toolName, 1, true)) then
                return v
            end
        end
    end
    return nil
end

local function EquipSpecificTool(toolName)
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end

    local tool = FindToolOwned(toolName)
    if tool then
        if tool.Parent ~= char then
            hum:EquipTool(tool)
        end
        return tool
    end
    return nil
end

local function TweenSaberTo(targetPos)
    while HubRunning and Cfg.AutoSaber do
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hrp and hum and hum.Health > 0 then
            local diff = targetPos - hrp.Position
            local dist = diff.Magnitude
            if dist <= 3.5 then
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.CFrame = CFrame.new(targetPos)
                return true
            end
            local dt = task.wait()
            local speed = math.max(250, tonumber(Cfg.TweenSpeed) or 450)
            local step = math.min(dist, speed * dt)
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.CFrame = CFrame.new(hrp.Position + diff.Unit * step)
        else
            task.wait(0.2)
        end
    end
    return false
end

local function PickupWorldItem(worldObj, toolName, label)
    if FindToolOwned(toolName) then
        return true
    end
    if not worldObj then
        SaberStatusText = "Không tìm thấy " .. label .. " trong Map!"
        return false
    end

    local part = worldObj:IsA("BasePart") and worldObj or worldObj:FindFirstChildWhichIsA("BasePart", true)
    if not part then
        SaberStatusText = label .. " không có BasePart!"
        return false
    end

    local t0 = tick()
    while HubRunning and Cfg.AutoSaber and not FindToolOwned(toolName) and tick() - t0 < 4 do
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp and part.Parent then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.CFrame = part.CFrame + Vector3.new(0, 1.5, 0)
            if firetouchinterest then
                pcall(function()
                    firetouchinterest(hrp, part, 0)
                    firetouchinterest(hrp, part, 1)
                end)
            end
            local prompt = worldObj:FindFirstChildWhichIsA("ProximityPrompt", true)
            if prompt and fireproximityprompt then
                pcall(fireproximityprompt, prompt)
            end
        end
        task.wait(0.15)
    end
    return FindToolOwned(toolName) ~= nil
end

local function FindBossInEnemies(bossName)
    local enemies = workspace:FindFirstChild("Enemies")
    if not enemies then return nil end
    local exact = enemies:FindFirstChild(bossName)
    if exact and GetAlive(exact) then return exact end
    for _, mob in ipairs(enemies:GetChildren()) do
        if (mob.Name == bossName or string.find(mob.Name, bossName, 1, true)) and GetAlive(mob) then
            return mob
        end
    end
    return nil
end

local function KillSaberBoss(bossName, fallbackPos)
    AutoSaberCombat = true
    IsTargetingBoss = true
    CurrentTarget = nil
    HoverPos = fallbackPos

    local hasEngagedBoss = false
    local deadConfirmTicks = 0

    while HubRunning and Cfg.AutoSaber do
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")

        if hrp and hum and hum.Health > 0 then
            EnsureBusoActive()
            EquipWeapon()

            local boss = FindBossInEnemies(bossName)
            if boss then
                hasEngagedBoss = true
                deadConfirmTicks = 0
                CurrentTarget = boss
                IsTargetingBoss = true
                HoverPos = nil

                local bHum = boss:FindFirstChildOfClass("Humanoid")
                local hpStr = bHum and string.format(" (HP: %d/%d)", math.floor(bHum.Health), math.floor(bHum.MaxHealth)) or ""
                SaberStatusText = "Đang đánh boss: " .. bossName .. hpStr
            else
                CurrentTarget = nil
                IsTargetingBoss = true

                if hasEngagedBoss then
                    deadConfirmTicks = deadConfirmTicks + 1
                    SaberStatusText = "Đang xác nhận hạ gục " .. bossName .. "..."
                    if deadConfirmTicks >= 4 then
                        break
                    end
                else
                    local spawnPos = NearestSpawnPos(bossName, hrp.Position) or fallbackPos
                    HoverPos = spawnPos
                    SaberStatusText = "Đang tới vị trí / chờ boss " .. bossName .. " spawn..."
                end
            end
        end
        task.wait(0.15)
    end

    AutoSaberCombat = false
    CurrentTarget = nil
    IsTargetingBoss = false
    HoverPos = nil
end

function StartAutoSaber()
    if AutoSaberThread then
        pcall(task.cancel, AutoSaberThread)
        AutoSaberThread = nil
    end

    AutoSaberThread = RegisterThread(function()
        SafeRun("autosaber", function()
            local map = workspace:WaitForChild("Map", 10)
            local jungle = map and map:FindFirstChild("Jungle")
            local desert = map and map:FindFirstChild("Desert")

            -- BƯỚC 1: 5 NÚT QUESTPLATES Ở JUNGLE
            local plates = jungle and jungle:FindFirstChild("QuestPlates")
            if plates then
                for i = 1, 5 do
                    if not (HubRunning and Cfg.AutoSaber) then return end
                    local plate = plates:FindFirstChild("Plate" .. i)
                    local btn = plate and plate:FindFirstChild("Button")
                    if btn and btn:IsA("BasePart") then
                        if IsPlateLimeGreen(btn) then
                            SaberStatusText = string.format("Bước 1/9: Plate%d đã Lime green -> Next", i)
                            task.wait(0.1)
                        else
                            SaberStatusText = string.format("Bước 1/9: Đang tween tới Plate%d...", i)
                            TweenSaberTo(btn.Position + Vector3.new(0, 2.5, 0))
                            local t0 = tick()
                            while HubRunning and Cfg.AutoSaber and not IsPlateLimeGreen(btn) and tick() - t0 < 2.5 do
                                local char = LocalPlayer.Character
                                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                                if hrp then
                                    hrp.AssemblyLinearVelocity = Vector3.zero
                                    hrp.CFrame = CFrame.new(btn.Position + Vector3.new(0, 1.5, 0))
                                    if firetouchinterest then
                                        pcall(function()
                                            firetouchinterest(hrp, btn, 0)
                                            firetouchinterest(hrp, btn, 1)
                                        end)
                                    end
                                end
                                task.wait(0.15)
                            end
                        end
                    end
                end
            end

            if not (HubRunning and Cfg.AutoSaber) then return end

            -- BƯỚC 2: NHẶT TORCH Ở JUNGLE
            SaberStatusText = "Bước 2/9: TP tới Jungle.Torch và nhặt đuốc..."
            local torchWorld = jungle and jungle:FindFirstChild("Torch")
            PickupWorldItem(torchWorld, "Torch", "Jungle.Torch")
            task.wait(0.25)

            if not (HubRunning and Cfg.AutoSaber) then return end

            -- BƯỚC 3: ĐỐT LỬA Ở DESERT.BURN.FIRE
            SaberStatusText = "Bước 3/9: TP tới Desert.Burn.Fire & cầm Torch đốt cửa..."
            local burn = desert and desert:FindFirstChild("Burn")
            local fireObj = burn and burn:FindFirstChild("Fire")
            local firePart = fireObj and (fireObj:IsA("BasePart") and fireObj or fireObj:FindFirstChildWhichIsA("BasePart", true))
            if firePart then
                local t0 = tick()
                while HubRunning and Cfg.AutoSaber and tick() - t0 < 2.0 do
                    local char = LocalPlayer.Character
                    local hrp = char and char:FindFirstChild("HumanoidRootPart")
                    if hrp then
                        hrp.AssemblyLinearVelocity = Vector3.zero
                        hrp.CFrame = firePart.CFrame + Vector3.new(0, 2, 0)
                    end
                    local equippedTorch = EquipSpecificTool("Torch")
                    if firetouchinterest then
                        pcall(function()
                            if hrp then
                                firetouchinterest(hrp, firePart, 0)
                                firetouchinterest(hrp, firePart, 1)
                            end
                            local handle = equippedTorch and equippedTorch:FindFirstChild("Handle")
                            if handle then
                                firetouchinterest(handle, firePart, 0)
                                firetouchinterest(handle, firePart, 1)
                            end
                        end)
                    end
                    task.wait(0.15)
                end
            end

            if not (HubRunning and Cfg.AutoSaber) then return end

            -- BƯỚC 4: NHẶT CUP Ở DESERT
            SaberStatusText = "Bước 4/9: TP tới Desert.Cup và nhặt cốc..."
            local cupWorld = desert and desert:FindFirstChild("Cup")
            PickupWorldItem(cupWorld, "Cup", "Desert.Cup")
            task.wait(0.25)

            if not (HubRunning and Cfg.AutoSaber) then return end

            -- BƯỚC 5: CẦM CUP + TP ĐÚNG TỌA ĐỘ HỨNG NƯỚC ĐỢI 3S + SHANKPUZZLEREQUEST
            SaberStatusText = "Bước 5/9: Cầm Cup & TP tới điểm hứng nước (đợi 3s)..."
            local iceCupCFrame = CFrame.lookAt(
                Vector3.new(1397.58, 38.05, -1320.27),
                Vector3.new(1396.59, 38.05, -1320.40)
            )
            local tCup = tick()
            while HubRunning and Cfg.AutoSaber and tick() - tCup < 3.0 do
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                if hrp then
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    hrp.CFrame = iceCupCFrame
                end
                EquipSpecificTool("Cup")
                task.wait(0.1)
            end

            if not (HubRunning and Cfg.AutoSaber) then return end

            SaberStatusText = "Bước 5/9: Gọi remote ShankPuzzleRequest..."
            local remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
            local shankRemote = remotes and remotes:FindFirstChild("ShankPuzzleRequest")
            if shankRemote and shankRemote:IsA("RemoteFunction") then
                pcall(function() shankRemote:InvokeServer() end)
            end
            task.wait(0.5)

            if not (HubRunning and Cfg.AutoSaber) then return end

            -- BƯỚC 6: GỌI REMOTE RICHMANREQUEST("Talk") LẦN 1
            SaberStatusText = "Bước 6/9: Nói chuyện với Rich Man (Talk)..."
            local richManRemote = remotes and remotes:FindFirstChild("RichManRequest")
            if richManRemote and richManRemote:IsA("RemoteFunction") then
                pcall(function() richManRemote:InvokeServer("Talk") end)
            end
            task.wait(0.6)

            if not (HubRunning and Cfg.AutoSaber) then return end

            -- BƯỚC 7: ĐÁNH BOSS MOB LEADER + GỌI LẠI RICHMANREQUEST("Talk")
            SaberStatusText = "Bước 7/9: Tìm và hạ gục Boss Mob Leader..."
            local mobIslandPos = NearestSpawnPos("Mob Leader", Vector3.zero) or Vector3.new(-2850, 25, 5350)
            KillSaberBoss("Mob Leader", mobIslandPos)

            if not (HubRunning and Cfg.AutoSaber) then return end

            SaberStatusText = "Bước 7/9: Đã hạ Mob Leader -> Gọi RichManRequest(Talk) nhận Relic..."
            for _ = 1, 3 do
                if FindToolOwned("Relic") then break end
                if richManRemote and richManRemote:IsA("RemoteFunction") then
                    pcall(function() richManRemote:InvokeServer("Talk") end)
                end
                task.wait(0.5)
            end

            if not (HubRunning and Cfg.AutoSaber) then return end

            -- BƯỚC 8: CẦM RELIC & TP TỚI CỬA SABER EXPERT Ở JUNGLE
            SaberStatusText = "Bước 8/9: Cầm Relic & TP tới cửa Saber Expert..."
            local relicDoorCFrame = CFrame.lookAt(
                Vector3.new(-1406.57, 30.55, 4.56),
                Vector3.new(-1407.07, 30.55, 3.69)
            )
            local tRelic = tick()
            while HubRunning and Cfg.AutoSaber and tick() - tRelic < 2.2 do
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                if hrp then
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    hrp.CFrame = relicDoorCFrame
                end
                EquipSpecificTool("Relic")
                if FindBossInEnemies("Saber Expert") and tick() - tRelic > 0.8 then
                    break
                end
                task.wait(0.1)
            end

            if not (HubRunning and Cfg.AutoSaber) then return end

            -- BƯỚC 9: KILL BOSS SABER EXPERT
            SaberStatusText = "Bước 9/9: Đang hạ gục Saber Expert..."
            local saberFallbackPos = NearestSpawnPos("Saber Expert", Vector3.new(-1406.57, 30.55, 4.56))
                or Vector3.new(-1407.07, 30.55, -20)
            KillSaberBoss("Saber Expert", saberFallbackPos)

            if HubRunning and Cfg.AutoSaber then
                StopAutoSaber("Hoàn thành Auto Saber! Đã hạ gục Saber Expert.")
                WindUI:Notify({
                    Title = "Auto Saber",
                    Content = "Đã hoàn thành toàn bộ chuỗi nhiệm vụ và hạ gục Saber Expert!",
                    Duration = 5
                })
            end
        end)
    end)
end

-- ==========================================
-- LUỒNG ĐIỀU PHỐI AUTO BOSS & AUTO FARM
-- ==========================================
RegisterThread(function()
    while HubRunning and task.wait(0.2) do
        local isBossMode = Cfg.AutoBoss or Cfg.AutoAllBosses
        local isFarmMode = Cfg.AutoFarm

        if (isBossMode or isFarmMode) and not CollectingFruits and not Cfg.AutoSaber then
            SafeRun("coordinator", function()
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                local enemiesFolder = workspace:FindFirstChild("Enemies")
                if not (hrp and hum and hum.Health > 0 and enemiesFolder) then return end

                EnsureBusoActive()
                EquipWeapon()

                -- 1. ƯU TIÊN BOSS
                if isBossMode then
                    local foundBoss = nil

                    for _, enemy in ipairs(enemiesFolder:GetChildren()) do
                        if GetAlive(enemy) then
                            if Cfg.AutoAllBosses then
                                if enemy:GetAttribute("IsBoss") == true then
                                    foundBoss = enemy
                                    break
                                end
                            elseif enemy.Name == Cfg.SelectedBoss then
                                foundBoss = enemy
                                break
                            end
                        end
                    end

                    if foundBoss then
                        CurrentTarget = foundBoss
                        IsTargetingBoss = true
                        HoverPos = nil
                        local bq = QuestCatalog.byBoss[foundBoss.Name]
                        if Cfg.BossQuest and Cfg.AutoQuest and bq and GetPlayerLevel() >= bq.LevelReq then
                            local status = QuestStatus(bq)
                            if status ~= "active" then ClaimQuest(bq, status) end
                        end
                        return
                    end

                    if not isFarmMode then
                        CurrentTarget = nil
                        IsTargetingBoss = false
                        HoverPos = (Cfg.UseSpawnFallback and Cfg.AutoBoss) and NearestSpawnPos(Cfg.SelectedBoss, hrp.Position) or nil
                        return
                    end
                end

                -- 2. FARM QUÁI THƯỜNG
                if isFarmMode then
                    IsTargetingBoss = false
                    local questInfo = GetCurrentQuestInfo()
                    if not questInfo then
                        CurrentTarget = nil
                        HoverPos = nil
                        return
                    end

                    if CurrentTarget and CurrentTarget.Name ~= questInfo.Enemy then
                        CurrentTarget = nil
                    end

                    if Cfg.AutoQuest then
                        local status = QuestStatus(questInfo)
                        if status ~= "active" then ClaimQuest(questInfo, status) end
                    end

                    if not GetAlive(CurrentTarget) then
                        CurrentTarget = nil
                        local shortestDist = math.huge
                        for _, enemy in ipairs(enemiesFolder:GetChildren()) do
                            if enemy.Name == questInfo.Enemy then
                                local eHum, eRoot = GetAlive(enemy)
                                if eHum then
                                    local dist = (hrp.Position - eRoot.Position).Magnitude
                                    if dist < shortestDist then
                                        shortestDist = dist
                                        CurrentTarget = enemy
                                    end
                                end
                            end
                        end
                    end

                    if CurrentTarget then
                        HoverPos = nil
                    elseif Cfg.UseSpawnFallback then
                        HoverPos = NearestSpawnPos(questInfo.Enemy, hrp.Position)
                    else
                        HoverPos = nil
                    end
                end
            end)
        end
    end
end)

-- ==========================================
-- CẬP NHẬT TRẠNG THÁI BRING / FAST ATTACK / QUEST
-- ==========================================
RegisterThread(function()
    local sent, confirmed, at = 0, 0, tick()
    while HubRunning and task.wait(1) do
        local span = math.max(tick() - at, 0.001)
        SafeRun("status", function()
            CombatStatus:SetDesc(string.format(
                "Đang giữ quyền: %d/%d quái%s | Độ cao: %.1f\nVũ khí: %s | Kiểu đánh: %s\nGửi: %.1f đòn/s | Quái mất máu: %.1f lần/s\nQuest: nhận %d | từ chối %d | phản hồi cuối: %s",
                Bring.held, Bring.total,
                Bring.ownershipKnown and "" or " (không rõ quyền)",
                tonumber(Cfg.MobHeight) or 9.5,
                tostring(Attack.weapon or "-"), tostring(Attack.method or "-"),
                (Attack.sent - sent) / span, (Attack.confirmed - confirmed) / span,
                QuestRuntime.accepted, QuestRuntime.rejected, QuestRuntime.lastResult))
        end)
        sent, confirmed, at = Attack.sent, Attack.confirmed, tick()
    end
end)

-- ==========================================
-- LUỒNG AUTO CHEST
-- ==========================================
RegisterThread(function()
    while HubRunning and task.wait(0.25) do
        if Cfg.AutoChest and not CollectingFruits and not Cfg.AutoSaber then
            pcall(function()
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local chestsFolder = workspace:FindFirstChild("Chests")
                if not (hrp and chestsFolder) then return end

                for _, chest in ipairs(chestsFolder:GetChildren()) do
                    if not (HubRunning and Cfg.AutoChest) or CollectingFruits or Cfg.AutoSaber then break end

                    local part = chest:IsA("BasePart") and chest or chest:FindFirstChildWhichIsA("BasePart", true)
                    if part and part.Transparency < 0.95 and (part:FindFirstChildOfClass("TouchTransmitter") or chest:FindFirstChildWhichIsA("TouchTransmitter", true)) then
                        if Cfg.ChestMode == "TP Thẳng" then
                            hrp.CFrame = part.CFrame
                            if firetouchinterest then
                                firetouchinterest(hrp, part, 0)
                                firetouchinterest(hrp, part, 1)
                            end
                            task.wait(0.12)
                        else
                            if firetouchinterest then
                                firetouchinterest(hrp, part, 0)
                                task.wait()
                                firetouchinterest(hrp, part, 1)
                            end
                        end
                    end
                end
            end)
        end
    end
end)

WindUI:Notify({
    Title = "Cross Guild Hub",
    Content = QuestCatalog.total .. " quest • " .. SpawnCount .. " điểm spawn" .. (ConfigLoadedFromDisk and " • đã tải config" or ""),
    Duration = 5
})