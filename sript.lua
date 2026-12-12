--[[
    Cross Guild Hub v3.1
    Dữ liệu game lấy từ dump: PlaceId 75616037906915 | GameId 10699717804 | 2026-12-12 13:13
    (Tree.txt, Remotes.txt, Scripts_All.txt). Mỗi giá trị phụ thuộc game có ghi nguồn bên cạnh.
    "UNVERIFIED" = dump không có đủ dữ liệu để xác nhận, script sẽ tự kiểm tra lúc chạy.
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

getgenv().BloxHubCleanup = function()
    HubRunning = false
    if getgenv().Config then
        getgenv().Config.AutoFarm = false
        getgenv().Config.AutoBoss = false
        getgenv().Config.AutoAllBosses = false
        getgenv().Config.BringMob = false
        getgenv().Config.AutoChest = false
        getgenv().Config.AutoStats = false
        getgenv().Config.AutoRandomFruit = false
        getgenv().Config.AutoCandyRandomFruit = false
        getgenv().Config.InfGeppo = false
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

-- ==========================================
-- 1. CẤU HÌNH
-- ==========================================
getgenv().Config = {
    AutoFarm = false,
    MoveMode = "TP Thẳng",
    AutoQuest = true,
    AutoAbandon = true,       -- huỷ quest đang giữ nếu khác quest cần làm (CommF_ "AbandonQuest")
    UseSpawnFallback = true,  -- hết quái sống thì bay tới điểm spawn (_WorldOrigin.EnemySpawns) chờ hồi sinh
    AutoBuso = true,
    InfEnergy = true,
    InfGeppo = false,         -- nhảy không trung vô hạn (No CD) qua CommE

    -- Fast Attack
    FastAttack = true,
    AttackMethod = "Auto",    -- "Auto" | "Remote" | "Activate" | "Click"
    AttackScale = 1.0,        -- nhân vào nhịp gốc của client (1.0 = đúng nhịp client, nhỏ hơn = nhanh hơn)
    AttackDelay = 0.18,       -- chỉ dùng cho Activate/Click và vũ khí chưa có profile

    -- Bring Mob
    BringMob = true,
    BringRadius = 160,

    -- Độ cao đứng trên đầu quái
    MobHeight = 9.5,
    BossHeight = 11.5,
    SafeDodge = true,

    -- Auto Boss
    AutoBoss = false,
    AutoAllBosses = false,
    BossQuest = true,
    SelectedBoss = "The Gorilla King",

    -- Auto Rương & Stats
    AutoChest = false,
    ChestMode = "Không TP (Cách cũ)",
    AutoStats = false,
    StatChoices = {"Melee", "Defense"},
    StatAmount = 1,

    -- Shop & Hiển thị
    AutoRandomFruit = false,
    AutoCandyRandomFruit = false,
    RemoveFog = false,

    -- Tốc độ & Vũ khí
    TweenSpeed = 650,
    SelectedWeapon = "Auto",

    -- Tinh chỉnh combo
    AttackReach = 18,
    ComboResetTime = 1.1,
    FinisherDelay = 0,
    StallResync = 2.0,
    ClaimTimeout = 0.6,
    ClaimRetry = 6
}
local Cfg = getgenv().Config

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local LocalPlayer = Players.LocalPlayer

-- ==========================================
-- 2. DỮ LIỆU GAME (có nguồn trong dump)
-- ==========================================
local GAME = {
    PlaceId = 75616037906915, -- Remotes.txt / Tree.txt header
    -- Player.<IntValue>: Level, AvailablePoints, Melee, Defense, Sword, Gun, "Blox Fruit", Energy, MaxEnergy (Tree.txt, khối [Players.*])
    StatNames = {"Melee", "Defense", "Sword", "Gun", "Blox Fruit"},
    -- ShopSystem LocalScript (Scripts_All.txt dòng ~9531-9760)
    GamePassIDs = {
        ["2x Money"]       = 1987196257,
        ["2x Mastery"]     = 1985306697,
        ["2x Boss Drop"]   = 1986098463,
        ["Fast Boats"]     = 1982528907,
        ["Fruit Notifier"] = 1985114675,
        ["Dark Blade"]     = 1986008460
    },
    ProductIDs = {
        ["Refund Stats"]       = 3716929606,
        ["Change Race"]        = 3717769909,
        ["Respawn All Bosses"] = 3716937586
    },
    -- Workspace.Map có đúng các model này (Tree.txt)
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

-- Quest dự phòng: chép từ ReplicatedStorage.Modules.Quests trong dump (chỉ các quest có quái trong map này).
-- {QuestTable, Number, LevelReq, Name, Enemy, Count}; Count == 1 là quest Boss.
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

-- Quest đặc biệt (săn người / raid) không dùng cho auto farm
local EXCLUDED_QUEST_TABLES = { PlayerHunterQuest = true, BartiloQuest = true, CitizenQuest = true }

-- ==========================================
-- 3. TIỆN ÍCH CHUNG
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

local QuestRemote          = GetRemote("QuestRequest", "RemoteFunction")        -- InvokeServer("StartQuest", {Table, Number}) -> "Accepted" | "LevelTooLow" | ...
local CommF                = GetRemote("CommF_", "RemoteFunction")              -- InvokeServer("AbandonQuest")
local CommE                = GetRemote("CommE", "RemoteEvent")                  -- FireServer("Dodge", "Geppo", 35..80)
local QuestUpdateRemote    = GetRemote("QuestUpdate", "RemoteEvent")            -- OnClientEvent(payload{Info, Progress} | nil)
local EquipBusoRemote      = GetRemote("EquipBuso", "RemoteEvent")              -- FireServer()
local AddStatRemote        = GetRemote("RequestAddStat", "RemoteEvent")         -- UNVERIFIED: remote có trong Remotes.txt nhưng script gọi nó không decompile được
local AddStatAltRemote     = GetRemote("AddStat", "RemoteEvent")                -- UNVERIFIED: như trên
local BFRandomRemote       = GetRemote("BFRandom", "RemoteFunction")            -- InvokeServer("Info" | "Buy")
local TestingEventRemote   = GetRemote("TestingEvent", "RemoteFunction")        -- Shop Kẹo: ("CandyFruit"|"Candy", "Buy", 1, 1..3)
local AbilityTeacherRemote = GetRemote("AbilityTeacherRequest", "RemoteFunction") -- InvokeServer("Buy", "Geppo" | "Buso" | "FlashStep")
local CheckGamePassRemote  = GetRemote("CheckGamePass", "RemoteFunction")       -- InvokeServer(gamePassId) -> bool
local CheckDarkBladeRemote = GetRemote("CheckDarkBlade", "RemoteFunction")      -- InvokeServer() -> bool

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
local SpawnIndex = {} -- [tên quái] = { level = n, boss = bool, parts = {BasePart} }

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

local function IsFruitTool(tool)
    return tool:GetAttribute("FruitName") ~= nil
end

local function IsAccessoryTool(tool)
    return tool:FindFirstChild("AccessoryClient") ~= nil
end

local function ResolveProfile(tool)
    if IsFruitTool(tool) then return nil end
    local profile = M1_PROFILES[tool.Name]
    if not profile then return nil end
    local remote = tool:FindFirstChild(profile.remote)
    if remote and remote:IsA("RemoteEvent") then return profile, remote end
    return nil
end

-- ==========================================
-- 5. KHỞI TẠO CỬA SỔ WINDUI (CÓ ICON KHI THU NHỎ)
-- ==========================================
Window = WindUI:CreateWindow({
    Title = "Cross Guild Hub",
    Icon = "swords",
    Author = "v3.1 • Quest/Spawn thật từ dump • Profile đánh theo style",
    Folder = "CrossGuildWindUI",
    Size = UDim2.fromOffset(580, 450),
    Transparent = true,
    Theme = "Dark",
    SideBarWidth = 175,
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

local FarmTab  = Window:Tab({ Title = "Auto Farm", Icon = "sword" })
local BossTab  = Window:Tab({ Title = "Auto Boss", Icon = "skull" })
local StatsTab = Window:Tab({ Title = "Stats & Rương", Icon = "bar-chart-2" })
local TpTab    = Window:Tab({ Title = "Dịch Chuyển", Icon = "map-pin" })
local ShopTab  = Window:Tab({ Title = "Shop & Gamepass", Icon = "shopping-bag" })

-- ==========================================
-- TAB 1: AUTO FARM & BRING MOB
-- ==========================================
local FarmStatusParagraph = FarmTab:Paragraph({
    Title = "Trạng Thái Hiện Tại",
    Desc = "Đang kiểm tra Level..."
})

local DataParagraph = FarmTab:Paragraph({
    Title = "Dữ Liệu Game Đã Nạp",
    Desc = "..."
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

RegisterThread(function()
    while HubRunning do
        pcall(function()
            DataParagraph:SetDesc(
                "Quest: " .. QuestCatalog.source .. " (" .. QuestCatalog.total .. " mục)" ..
                "\nĐiểm spawn quái: " .. SpawnCount .. " part / " .. (function() local n = 0 for _ in pairs(SpawnIndex) do n = n + 1 end return n end)() .. " loại" ..
                (#MissingRemotes > 0 and ("\nThiếu remote: " .. table.concat(MissingRemotes, ", ")) or "\nRemote: đủ")
            )
        end)
        task.wait(5)
    end
end)

FarmTab:Toggle({
    Title = "Bật Auto Farm Quái",
    Desc = "Gom quái cùng loại vào 1 điểm và đánh liên tục",
    Value = false,
    Callback = function(Value)
        Cfg.AutoFarm = Value
        if not Value and not Cfg.AutoBoss and not Cfg.AutoAllBosses then
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp and hrp:FindFirstChild("FarmStabilizer") then hrp.FarmStabilizer:Destroy() end
        end
    end
})

FarmTab:Toggle({
    Title = "Bring Mob (Gom Quái + Tự Nhận Quyền Vật Lý)",
    Desc = "Kéo toàn bộ quái cùng loại lại một chỗ để đánh lan cùng lúc",
    Value = true,
    Callback = function(Value) Cfg.BringMob = Value end
})

FarmTab:Slider({
    Title = "Bán Kính Gom Quái (Studs)",
    Step = 10,
    Value = { Min = 60, Max = 250, Default = 160 },
    Callback = function(Value) Cfg.BringRadius = Value end
})

FarmTab:Toggle({
    Title = "Đánh Nhanh Liên Tục (Fast Attack)",
    Value = true,
    Callback = function(Value) Cfg.FastAttack = Value end
})

FarmTab:Dropdown({
    Title = "Kiểu Gửi Đòn",
    Desc = "Auto: dùng remote theo style, nếu quái không mất máu thì tự đổi sang Activate rồi Click. Remote/Activate/Click: ép 1 kiểu",
    Values = {"Auto", "Remote", "Activate", "Click"},
    Value = "Auto",
    Callback = function(Option) Cfg.AttackMethod = Option end
})

FarmTab:Slider({
    Title = "Hệ Số Nhịp Đánh Kiểu Remote (1.0 = nhịp gốc của client)",
    Desc = "Nhỏ hơn 1.0 là đánh nhanh hơn client gốc. Xem 'Quái mất máu/s' bên dưới để chỉnh",
    Step = 0.05,
    Value = { Min = 0.4, Max = 1.5, Default = 1.0 },
    Callback = function(Value) Cfg.AttackScale = tonumber(Value) or 1.0 end
})

FarmTab:Slider({
    Title = "Nhịp Khi Dùng Activate / Click (giây giữa 2 lần bấm)",
    Desc = "Script đánh của style tự chặn nếu bấm quá nhanh, nên không cần chỉnh thấp quá",
    Step = 0.01,
    Value = { Min = 0.08, Max = 0.6, Default = 0.18 },
    Callback = function(Value) Cfg.AttackDelay = Value end
})

FarmTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Quái (Chuẩn 9.5)",
    Step = 0.5,
    Value = { Min = 6, Max = 13, Default = 9.5 },
    Callback = function(Value) Cfg.MobHeight = Value end
})

FarmTab:Toggle({
    Title = "Auto Bay Cao Hồi Máu Khi HP < 35%",
    Value = true,
    Callback = function(Value) Cfg.SafeDodge = Value end
})

FarmTab:Toggle({
    Title = "Auto Nhận Nhiệm Vụ Từ Xa",
    Value = true,
    Callback = function(Value) Cfg.AutoQuest = Value end
})

FarmTab:Toggle({
    Title = "Tự Huỷ Quest Khác Khi Cần Đổi Quest",
    Value = true,
    Callback = function(Value) Cfg.AutoAbandon = Value end
})

FarmTab:Toggle({
    Title = "Bay Tới Điểm Spawn Chờ Quái Hồi Sinh",
    Value = true,
    Callback = function(Value) Cfg.UseSpawnFallback = Value end
})

FarmTab:Dropdown({
    Title = "Kiểu Di Chuyển",
    Values = {"TP Thẳng", "Tween"},
    Value = "TP Thẳng",
    Callback = function(Option) Cfg.MoveMode = Option end
})

local function GetWeaponList()
    local list = {"Auto"}
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local char = LocalPlayer.Character
    if backpack then
        for _, v in ipairs(backpack:GetChildren()) do
            if v:IsA("Tool") and not IsAccessoryTool(v) and not table.find(list, v.Name) then
                table.insert(list, v.Name)
            end
        end
    end
    if char then
        for _, v in ipairs(char:GetChildren()) do
            if v:IsA("Tool") and not IsAccessoryTool(v) and not table.find(list, v.Name) then
                table.insert(list, v.Name)
            end
        end
    end
    return list
end

local WeaponDropdown = FarmTab:Dropdown({
    Title = "Chọn Vũ Khí (Auto = võ/kiếm, bỏ qua Trái Ác Quỷ và phụ kiện)",
    Values = GetWeaponList(),
    Value = "Auto",
    Callback = function(Option) Cfg.SelectedWeapon = Option end
})

FarmTab:Button({
    Title = "Làm Mới Danh Sách Vũ Khí",
    Callback = function() WeaponDropdown:Refresh(GetWeaponList(), "Auto") end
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

FarmTab:Slider({
    Title = "Tốc Độ Tween (Khi chọn Tween)",
    Step = 50,
    Value = { Min = 200, Max = 1500, Default = 650 },
    Callback = function(Value) Cfg.TweenSpeed = Value end
})

FarmTab:Toggle({
    Title = "Auto Bật Haki Buso",
    Value = true,
    Callback = function(Value) Cfg.AutoBuso = Value end
})

FarmTab:Toggle({
    Title = "Vô Hạn Năng Lượng (Inf Energy, phía client)",
    Value = true,
    Callback = function(Value) Cfg.InfEnergy = Value end
})

FarmTab:Toggle({
    Title = "Geppo Vô Hạn (No CD / Nhảy Không Trung Liên Tục)",
    Desc = "Nhảy trên không không giới hạn số lần & không cooldown (kết hợp CommE)",
    Value = false,
    Callback = function(Value) Cfg.InfGeppo = Value end
})

-- ==========================================
-- TAB 2: AUTO BOSS
-- ==========================================
local BossStatusParagraph = BossTab:Paragraph({
    Title = "Trạng Thái Boss Trên Server",
    Desc = "Đang quét Boss..."
})

local BossDropdown = BossTab:Dropdown({
    Title = "Chọn Boss Mục Tiêu",
    Values = GetBossList(),
    Value = "The Gorilla King",
    Callback = function(Option) Cfg.SelectedBoss = Option end
})

BossTab:Button({
    Title = "Quét Lại Danh Sách Boss",
    Callback = function() BossDropdown:Refresh(GetBossList(), Cfg.SelectedBoss) end
})

BossTab:Toggle({
    Title = "Auto Farm Boss Đã Chọn",
    Value = false,
    Callback = function(Value) Cfg.AutoBoss = Value end
})

BossTab:Toggle({
    Title = "Auto Săn Tất Cả Boss Đang Spawn",
    Value = false,
    Callback = function(Value) Cfg.AutoAllBosses = Value end
})

BossTab:Toggle({
    Title = "Tự Nhận Quest Boss (Nếu Đủ Level)",
    Value = true,
    Callback = function(Value) Cfg.BossQuest = Value end
})

BossTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Boss (Chuẩn 11.5)",
    Step = 0.5,
    Value = { Min = 7, Max = 14, Default = 11.5 },
    Callback = function(Value) Cfg.BossHeight = Value end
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
-- TAB 3: STATS & RƯƠNG
-- ==========================================
StatsTab:Section({ Title = "Auto Cộng Điểm Luân Phiên" })

StatsTab:Dropdown({
    Title = "Chọn Nhiều Chỉ Số (Luân Phiên)",
    Values = GAME.StatNames,
    Value = {"Melee", "Defense"},
    Multi = true,
    AllowNone = true,
    Callback = function(Options)
        Cfg.StatChoices = (Options and #Options > 0) and Options or {}
    end
})

StatsTab:Slider({
    Title = "Số Điểm Mỗi Lần Cộng",
    Step = 1,
    Value = { Min = 1, Max = 50, Default = 1 },
    Callback = function(Value) Cfg.StatAmount = Value end
})

local StatStatusParagraph = StatsTab:Paragraph({
    Title = "Trạng Thái Cộng Điểm",
    Desc = "Chưa chạy"
})

StatsTab:Toggle({
    Title = "Bật Auto Cộng Điểm Luân Phiên",
    Value = false,
    Callback = function(Value) Cfg.AutoStats = Value end
})

StatsTab:Section({ Title = "Auto Nhặt Rương" })

StatsTab:Dropdown({
    Title = "Kiểu Nhặt Rương",
    Values = {"Không TP (Cách cũ)", "TP Thẳng"},
    Value = "Không TP (Cách cũ)",
    Callback = function(Option) Cfg.ChestMode = Option end
})

StatsTab:Toggle({
    Title = "Bật Auto Nhặt Rương",
    Value = false,
    Callback = function(Value) Cfg.AutoChest = Value end
})

-- ==========================================
-- TAB 4: DỊCH CHUYỂN
-- ==========================================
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

-- ==========================================
-- TAB 5: SHOP, GAMEPASS & DEV TOOLS
-- ==========================================
ShopTab:Section({ Title = "Gamepass & Developer Products (Mở Nhanh Từ Xa)" })

local SelectedGamepass = "2x Money"
ShopTab:Dropdown({
    Title = "Chọn Gamepass",
    Values = {"2x Money", "2x Mastery", "2x Boss Drop", "Fast Boats", "Fruit Notifier", "Dark Blade"},
    Value = "2x Money",
    Callback = function(Option) SelectedGamepass = Option end
})

ShopTab:Button({
    Title = "Kiểm Tra Sở Hữu / Mua Gamepass Đã Chọn",
    Callback = function()
        task.spawn(function()
            local gpId = GAME.GamePassIDs[SelectedGamepass]
            if not gpId then return end

            local owned = false
            if SelectedGamepass == "Dark Blade" then
                if CheckDarkBladeRemote then
                    local ok, res = pcall(function() return CheckDarkBladeRemote:InvokeServer() end)
                    owned = ok and res == true
                end
            elseif CheckGamePassRemote then
                local ok, res = pcall(function() return CheckGamePassRemote:InvokeServer(gpId) end)
                owned = ok and res == true
            end

            if owned then
                WindUI:Notify({ Title = "Đã Sở Hữu", Content = "Tài khoản bạn đã có sẵn <" .. SelectedGamepass .. ">!", Duration = 3 })
            else
                MarketplaceService:PromptGamePassPurchase(LocalPlayer, gpId)
            end
        end)
    end
})

local SelectedProduct = "Refund Stats"
ShopTab:Dropdown({
    Title = "Chọn Gói Tiện Ích (Products)",
    Values = {"Refund Stats", "Change Race", "Respawn All Bosses"},
    Value = "Refund Stats",
    Callback = function(Option) SelectedProduct = Option end
})

ShopTab:Button({
    Title = "Mua Gói Tiện Ích Đã Chọn",
    Callback = function()
        local prodId = GAME.ProductIDs[SelectedProduct]
        if prodId then
            MarketplaceService:PromptProductPurchase(LocalPlayer, prodId)
        end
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

ShopTab:Section({ Title = "Shop Trái Ác Quỷ (Money)" })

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
    Value = false,
    Callback = function(Value) Cfg.AutoRandomFruit = Value end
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
    Value = false,
    Callback = function(Value) Cfg.AutoCandyRandomFruit = Value end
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

ShopTab:Section({ Title = "Hiển Thị & Dev Tools" })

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

ShopTab:Toggle({
    Title = "Remove Fog (Xóa Sương Mù)",
    Value = false,
    Callback = function(Value)
        Cfg.RemoveFog = Value
        ApplyFog(Value)
    end
})

table.insert(CleanupHooks, function()
    if Cfg.RemoveFog then
        Cfg.RemoveFog = false
        ApplyFog(false)
    end
end)

ShopTab:Button({
    Title = "Chạy RemoteSpy v3",
    Callback = function()
        task.spawn(function()
            loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-RemoteSpy-v3-33731"))()
        end)
    end
})

ShopTab:Button({
    Title = "Chạy Dex++",
    Callback = function()
        task.spawn(function()
            loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-opensource-Dex-but-with-internal-script-search-239254"))()
        end)
    end
})

ShopTab:Button({
    Title = "Unload & Đóng Hub Hoàn Toàn",
    Callback = function()
        if getgenv().BloxHubCleanup then getgenv().BloxHubCleanup() end
    end
})

-- ==========================================
-- 6. CÁC LUỒNG CHẠY NỀN
-- ==========================================
RegisterConnection(Lighting:GetPropertyChangedSignal("FogEnd"):Connect(function()
    if HubRunning and Cfg.RemoveFog and Lighting.FogEnd < 1e8 then
        Lighting.FogEnd = 1e9
        Lighting.FogStart = 1e9
    end
end))

-- Auto Random Fruit bằng Money
RegisterThread(function()
    while HubRunning and task.wait(1.5) do
        if Cfg.AutoRandomFruit and BFRandomRemote then
            pcall(function() BFRandomRemote:InvokeServer("Buy") end)
        end
    end
end)

-- Auto Random Fruit bằng Kẹo (100 Kẹo)
RegisterThread(function()
    while HubRunning and task.wait(1.5) do
        if Cfg.AutoCandyRandomFruit and TestingEventRemote then
            pcall(function() TestingEventRemote:InvokeServer("CandyFruit", "Buy", 1, 1) end)
        end
    end
end)

-- Geppo No CD (nhảy không trung vô hạn + gửi CommE("Dodge", "Geppo", 50))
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

-- Auto Stats luân phiên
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

-- Inf Energy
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

-- Auto Buso Haki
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
    task.wait(1.2)
    EnsureBusoActive()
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
-- 7. BRING MOB + FAST ATTACK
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
    step = 1, tool = nil, last = 0, lastDelay = 0, nextAt = 0, burstStart = nil, lastDamageAt = 0,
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

    local targetName = Cfg.SelectedWeapon
    local equipped = char:FindFirstChildOfClass("Tool")
    if equipped then
        if targetName == "Auto" and not IsFruitTool(equipped) and not IsAccessoryTool(equipped) then return equipped end
        if targetName ~= "Auto" and equipped.Name == targetName then return equipped end
    end

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not backpack then return equipped end

    local pick, profiled, fallbackPick = nil, nil, nil
    for _, tool in ipairs(backpack:GetChildren()) do
        if tool:IsA("Tool") then
            if targetName ~= "Auto" then
                if tool.Name == targetName then pick = tool break end
            elseif not IsFruitTool(tool) and not IsAccessoryTool(tool) then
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
        for _, part in ipairs(rec.parts) do part.CanCollide = true end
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

local function Pin(mob, hum, root)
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
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    root.CFrame = CFrame.new(Bring.anchor)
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

    if not (HubRunning and Cfg.AutoFarm and Cfg.BringMob and not IsTargetingBoss
        and hrp and hum and hum.Health > 0 and folder) then
        if Bring.anchor or next(Bring.pinned) then ReleaseAll() end
        return
    end

    pcall(function()
        if sethiddenproperty then
            sethiddenproperty(LocalPlayer, "SimulationRadius", math.huge)
        end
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
    if not anchorInUse then Bring.anchor = PickAnchor(mobs, radius) end

    local now = tick()
    local total, held = 0, 0
    local candidate, candidateDist = nil, math.huge

    for _, m in ipairs(mobs) do
        if Bring.anchor and (m.root.Position - Bring.anchor).Magnitude <= radius then
            total = total + 1
            local owned = OwnsPart(m.root)
            Bring.ownershipKnown = owned ~= nil

            if owned ~= false then
                Bring.lostAt[m.mob], Bring.fails[m.mob] = nil, nil
                Pin(m.mob, m.hum, m.root)
                held = held + 1
            else
                if Bring.pinned[m.mob] then
                    Bring.lostAt[m.mob] = Bring.lostAt[m.mob] or now
                    if now - Bring.lostAt[m.mob] > 0.3 then Release(m.mob) end
                end
                local dist = (hrp.Position - m.root.Position).Magnitude
                if now >= (Bring.retryAt[m.mob] or 0) and dist < candidateDist then
                    candidate, candidateDist = m, dist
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
            or (not claim.arrivedAt and now - claim.startedAt > 6) then
            local fails = (Bring.fails[claim.mob] or 0) + 1
            Bring.fails[claim.mob] = fails
            Bring.retryAt[claim.mob] = now + Cfg.ClaimRetry * fails
            Bring.claim = nil
        end
    end

    local chestTp = Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng"
    if IsDodgingLowHP or chestTp then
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
        for _, part in ipairs(rec.parts) do part.CanCollide = false end
    end

    local combatActive = HubRunning and (Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses)
    if combatActive and not (Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng") then
        local char = LocalPlayer.Character
        if char then
            if CharPartsFor ~= char or tick() - CharPartsAt > 2 then RefreshCharParts(char) end
            for _, part in ipairs(CharParts) do part.CanCollide = false end
        end
    end
end))

-- ==========================================
-- FAST ATTACK
-- ==========================================
local function WantedName()
    if IsTargetingBoss then return CurrentTarget and CurrentTarget.Name end
    if Cfg.AutoFarm then
        local q = GetCurrentQuestInfo()
        return q and q.Enemy
    end
    return nil
end

local function ScanReach(origin, name)
    local folder = workspace:FindFirstChild("Enemies")
    if not folder then return false, false end

    local inReach, damaged = false, false
    for _, mob in ipairs(folder:GetChildren()) do
        local hum = mob:FindFirstChildOfClass("Humanoid")
        local root = mob:FindFirstChild("HumanoidRootPart")
        if hum and root and (root.Position - origin).Magnitude <= Cfg.AttackReach then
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

local function UpdateAttack()
    local combat = Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local tool = char and char:FindFirstChildOfClass("Tool")
    local name = combat and WantedName() or nil

    if not (HubRunning and Cfg.FastAttack and hrp and hum and hum.Health > 0 and tool and name) then
        Attack.burstStart = nil
        return
    end

    local now = tick()
    local inReach, damaged = ScanReach(hrp.Position, name)

    local profile, remote = ResolveProfile(tool)
    local method, ladder = PickMethod(tool, profile)
    Attack.weapon, Attack.method, Attack.known = tool.Name, method, profile ~= nil

    if damaged then
        Attack.confirmed = Attack.confirmed + 1
        Attack.lastDamageAt = now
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
-- LUỒNG DI CHUYỂN TRÊN ĐẦU & XIN QUYỀN VẬT LÝ
-- ==========================================
local function UpdateMovement(dt)
    local isCombatActive = Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses
    if not (HubRunning and isCombatActive) then
        DropStabilizer()
        return
    end
    if Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng" then return end

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (hrp and hum and hum.Health > 0) then return end

    StabilizeCharacter(hrp)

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
        local goal = claim.root.Position + Vector3.new(0, Cfg.MobHeight, 0)
        MoveToTarget(hrp, CFrame.new(goal) * LookDown, dt)
        if not claim.arrivedAt and (hrp.Position - goal).Magnitude <= 6 then
            claim.arrivedAt = tick()
        end
        return
    end

    local eHum, eRoot = GetAlive(CurrentTarget)
    if CurrentTarget and not eHum then
        CurrentTarget = nil
        IsTargetingBoss = false
    end

    local basePos = nil
    if not IsTargetingBoss and Bring.anchor and Bring.held > 0 then
        basePos = Bring.anchor
    elseif eRoot then
        basePos = eRoot.Position
    elseif HoverPos then
        basePos = HoverPos
    end
    if not basePos then return end

    local distAbove = IsDodgingLowHP and 28 or (IsTargetingBoss and Cfg.BossHeight or Cfg.MobHeight)
    MoveToTarget(hrp, CFrame.new(basePos + Vector3.new(0, distAbove, 0)) * LookDown, dt)
end

RegisterConnection(RunService.Heartbeat:Connect(function(dt)
    SafeRun("move", UpdateMovement, dt)
end))

-- ==========================================
-- LUỒNG ĐIỀU PHỐI AUTO BOSS & AUTO FARM
-- ==========================================
RegisterThread(function()
    while HubRunning and task.wait(0.2) do
        local isBossMode = Cfg.AutoBoss or Cfg.AutoAllBosses
        local isFarmMode = Cfg.AutoFarm

        if isBossMode or isFarmMode then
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
-- UI THEO DÕI (cuối tab Auto Farm)
-- ==========================================
local CombatStatus = FarmTab:Paragraph({ Title = "Bring / Fast Attack / Quest", Desc = "Chưa chạy" })

FarmTab:Slider({
    Title = "Nghỉ Thêm Sau Đòn Cuối Combo (giây)",
    Step = 0.05,
    Value = { Min = 0, Max = 1, Default = 0 },
    Callback = function(Value) Cfg.FinisherDelay = tonumber(Value) or 0 end
})

RegisterThread(function()
    local sent, confirmed, at = 0, 0, tick()
    while HubRunning and task.wait(1) do
        local span = math.max(tick() - at, 0.001)
        SafeRun("status", function()
            CombatStatus:SetDesc(string.format(
                "Đang giữ: %d/%d quái%s\nVũ khí: %s | Gửi đòn: %s (%s) | Tự đổi phương thức: %d lần\nGửi: %.1f đòn/s | Quái mất máu: %.1f lần/s | Đồng bộ lại: %d\nQuest: nhận %d | từ chối %d | phản hồi cuối: %s%s",
                Bring.held, Bring.total,
                Bring.ownershipKnown and "" or " (không kiểm tra được quyền)",
                tostring(Attack.weapon or "-"), tostring(Attack.method or "-"),
                Attack.known and "profile từ dump" or "không có profile",
                Attack.switches,
                (Attack.sent - sent) / span, (Attack.confirmed - confirmed) / span, Attack.resyncs,
                QuestRuntime.accepted, QuestRuntime.rejected, QuestRuntime.lastResult,
                QuestState.known and "" or " | chưa nhận QuestUpdate (đang đọc GUI)"))
        end)
        sent, confirmed, at = Attack.sent, Attack.confirmed, tick()
    end
end)

-- ==========================================
-- LUỒNG AUTO CHEST (Workspace.Chests: Part, chỉ rương còn TouchInterest là nhặt được)
-- ==========================================
RegisterThread(function()
    while HubRunning and task.wait(0.25) do
        if Cfg.AutoChest then
            pcall(function()
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local chestsFolder = workspace:FindFirstChild("Chests")
                if not (hrp and chestsFolder) then return end

                for _, chest in ipairs(chestsFolder:GetChildren()) do
                    if not (HubRunning and Cfg.AutoChest) then break end

                    local part = chest:IsA("BasePart") and chest or chest:FindFirstChildWhichIsA("BasePart", true)
                    if part and part.Transparency < 0.95 and (part:FindFirstChildOfClass("TouchTransmitter") or chest:FindFirstChildWhichIsA("To--[[
    Cross Guild Hub v3.1
    Dữ liệu game lấy từ dump: PlaceId 75616037906915 | GameId 10699717804 | 2026-12-12 13:13
    (Tree.txt, Remotes.txt, Scripts_All.txt). Mỗi giá trị phụ thuộc game có ghi nguồn bên cạnh.
    "UNVERIFIED" = dump không có đủ dữ liệu để xác nhận, script sẽ tự kiểm tra lúc chạy.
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

getgenv().BloxHubCleanup = function()
    HubRunning = false
    if getgenv().Config then
        getgenv().Config.AutoFarm = false
        getgenv().Config.AutoBoss = false
        getgenv().Config.AutoAllBosses = false
        getgenv().Config.BringMob = false
        getgenv().Config.AutoChest = false
        getgenv().Config.AutoStats = false
        getgenv().Config.AutoRandomFruit = false
        getgenv().Config.AutoCandyRandomFruit = false
        getgenv().Config.InfGeppo = false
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

-- ==========================================
-- 1. CẤU HÌNH
-- ==========================================
getgenv().Config = {
    AutoFarm = false,
    MoveMode = "TP Thẳng",
    AutoQuest = true,
    AutoAbandon = true,       -- huỷ quest đang giữ nếu khác quest cần làm (CommF_ "AbandonQuest")
    UseSpawnFallback = true,  -- hết quái sống thì bay tới điểm spawn (_WorldOrigin.EnemySpawns) chờ hồi sinh
    AutoBuso = true,
    InfEnergy = true,
    InfGeppo = false,         -- nhảy không trung vô hạn (No CD) qua CommE

    -- Fast Attack
    FastAttack = true,
    AttackMethod = "Auto",    -- "Auto" | "Remote" | "Activate" | "Click"
    AttackScale = 1.0,        -- nhân vào nhịp gốc của client (1.0 = đúng nhịp client, nhỏ hơn = nhanh hơn)
    AttackDelay = 0.18,       -- chỉ dùng cho Activate/Click và vũ khí chưa có profile

    -- Bring Mob
    BringMob = true,
    BringRadius = 160,

    -- Độ cao đứng trên đầu quái
    MobHeight = 9.5,
    BossHeight = 11.5,
    SafeDodge = true,

    -- Auto Boss
    AutoBoss = false,
    AutoAllBosses = false,
    BossQuest = true,
    SelectedBoss = "The Gorilla King",

    -- Auto Rương & Stats
    AutoChest = false,
    ChestMode = "Không TP (Cách cũ)",
    AutoStats = false,
    StatChoices = {"Melee", "Defense"},
    StatAmount = 1,

    -- Shop & Hiển thị
    AutoRandomFruit = false,
    AutoCandyRandomFruit = false,
    RemoveFog = false,

    -- Tốc độ & Vũ khí
    TweenSpeed = 650,
    SelectedWeapon = "Auto",

    -- Tinh chỉnh combo
    AttackReach = 18,
    ComboResetTime = 1.1,
    FinisherDelay = 0,
    StallResync = 2.0,
    ClaimTimeout = 0.6,
    ClaimRetry = 6
}
local Cfg = getgenv().Config

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local LocalPlayer = Players.LocalPlayer

-- ==========================================
-- 2. DỮ LIỆU GAME (có nguồn trong dump)
-- ==========================================
local GAME = {
    PlaceId = 75616037906915, -- Remotes.txt / Tree.txt header
    -- Player.<IntValue>: Level, AvailablePoints, Melee, Defense, Sword, Gun, "Blox Fruit", Energy, MaxEnergy (Tree.txt, khối [Players.*])
    StatNames = {"Melee", "Defense", "Sword", "Gun", "Blox Fruit"},
    -- ShopSystem LocalScript (Scripts_All.txt dòng ~9531-9760)
    GamePassIDs = {
        ["2x Money"]       = 1987196257,
        ["2x Mastery"]     = 1985306697,
        ["2x Boss Drop"]   = 1986098463,
        ["Fast Boats"]     = 1982528907,
        ["Fruit Notifier"] = 1985114675,
        ["Dark Blade"]     = 1986008460
    },
    ProductIDs = {
        ["Refund Stats"]       = 3716929606,
        ["Change Race"]        = 3717769909,
        ["Respawn All Bosses"] = 3716937586
    },
    -- Workspace.Map có đúng các model này (Tree.txt)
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

-- Quest dự phòng: chép từ ReplicatedStorage.Modules.Quests trong dump (chỉ các quest có quái trong map này).
-- {QuestTable, Number, LevelReq, Name, Enemy, Count}; Count == 1 là quest Boss.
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

-- Quest đặc biệt (săn người / raid) không dùng cho auto farm
local EXCLUDED_QUEST_TABLES = { PlayerHunterQuest = true, BartiloQuest = true, CitizenQuest = true }

-- ==========================================
-- 3. TIỆN ÍCH CHUNG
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

local QuestRemote          = GetRemote("QuestRequest", "RemoteFunction")        -- InvokeServer("StartQuest", {Table, Number}) -> "Accepted" | "LevelTooLow" | ...
local CommF                = GetRemote("CommF_", "RemoteFunction")              -- InvokeServer("AbandonQuest")
local CommE                = GetRemote("CommE", "RemoteEvent")                  -- FireServer("Dodge", "Geppo", 35..80)
local QuestUpdateRemote    = GetRemote("QuestUpdate", "RemoteEvent")            -- OnClientEvent(payload{Info, Progress} | nil)
local EquipBusoRemote      = GetRemote("EquipBuso", "RemoteEvent")              -- FireServer()
local AddStatRemote        = GetRemote("RequestAddStat", "RemoteEvent")         -- UNVERIFIED: remote có trong Remotes.txt nhưng script gọi nó không decompile được
local AddStatAltRemote     = GetRemote("AddStat", "RemoteEvent")                -- UNVERIFIED: như trên
local BFRandomRemote       = GetRemote("BFRandom", "RemoteFunction")            -- InvokeServer("Info" | "Buy")
local TestingEventRemote   = GetRemote("TestingEvent", "RemoteFunction")        -- Shop Kẹo: ("CandyFruit"|"Candy", "Buy", 1, 1..3)
local AbilityTeacherRemote = GetRemote("AbilityTeacherRequest", "RemoteFunction") -- InvokeServer("Buy", "Geppo" | "Buso" | "FlashStep")
local CheckGamePassRemote  = GetRemote("CheckGamePass", "RemoteFunction")       -- InvokeServer(gamePassId) -> bool
local CheckDarkBladeRemote = GetRemote("CheckDarkBlade", "RemoteFunction")      -- InvokeServer() -> bool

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
local SpawnIndex = {} -- [tên quái] = { level = n, boss = bool, parts = {BasePart} }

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

local function IsFruitTool(tool)
    return tool:GetAttribute("FruitName") ~= nil
end

local function IsAccessoryTool(tool)
    return tool:FindFirstChild("AccessoryClient") ~= nil
end

local function ResolveProfile(tool)
    if IsFruitTool(tool) then return nil end
    local profile = M1_PROFILES[tool.Name]
    if not profile then return nil end
    local remote = tool:FindFirstChild(profile.remote)
    if remote and remote:IsA("RemoteEvent") then return profile, remote end
    return nil
end

-- ==========================================
-- 5. KHỞI TẠO CỬA SỔ WINDUI (CÓ ICON KHI THU NHỎ)
-- ==========================================
Window = WindUI:CreateWindow({
    Title = "Cross Guild Hub",
    Icon = "swords",
    Author = "v3.1 • Quest/Spawn thật từ dump • Profile đánh theo style",
    Folder = "CrossGuildWindUI",
    Size = UDim2.fromOffset(580, 450),
    Transparent = true,
    Theme = "Dark",
    SideBarWidth = 175,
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

local FarmTab  = Window:Tab({ Title = "Auto Farm", Icon = "sword" })
local BossTab  = Window:Tab({ Title = "Auto Boss", Icon = "skull" })
local StatsTab = Window:Tab({ Title = "Stats & Rương", Icon = "bar-chart-2" })
local TpTab    = Window:Tab({ Title = "Dịch Chuyển", Icon = "map-pin" })
local ShopTab  = Window:Tab({ Title = "Shop & Gamepass", Icon = "shopping-bag" })

-- ==========================================
-- TAB 1: AUTO FARM & BRING MOB
-- ==========================================
local FarmStatusParagraph = FarmTab:Paragraph({
    Title = "Trạng Thái Hiện Tại",
    Desc = "Đang kiểm tra Level..."
})

local DataParagraph = FarmTab:Paragraph({
    Title = "Dữ Liệu Game Đã Nạp",
    Desc = "..."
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

RegisterThread(function()
    while HubRunning do
        pcall(function()
            DataParagraph:SetDesc(
                "Quest: " .. QuestCatalog.source .. " (" .. QuestCatalog.total .. " mục)" ..
                "\nĐiểm spawn quái: " .. SpawnCount .. " part / " .. (function() local n = 0 for _ in pairs(SpawnIndex) do n = n + 1 end return n end)() .. " loại" ..
                (#MissingRemotes > 0 and ("\nThiếu remote: " .. table.concat(MissingRemotes, ", ")) or "\nRemote: đủ")
            )
        end)
        task.wait(5)
    end
end)

FarmTab:Toggle({
    Title = "Bật Auto Farm Quái",
    Desc = "Gom quái cùng loại vào 1 điểm và đánh liên tục",
    Value = false,
    Callback = function(Value)
        Cfg.AutoFarm = Value
        if not Value and not Cfg.AutoBoss and not Cfg.AutoAllBosses then
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp and hrp:FindFirstChild("FarmStabilizer") then hrp.FarmStabilizer:Destroy() end
        end
    end
})

FarmTab:Toggle({
    Title = "Bring Mob (Gom Quái + Tự Nhận Quyền Vật Lý)",
    Desc = "Kéo toàn bộ quái cùng loại lại một chỗ để đánh lan cùng lúc",
    Value = true,
    Callback = function(Value) Cfg.BringMob = Value end
})

FarmTab:Slider({
    Title = "Bán Kính Gom Quái (Studs)",
    Step = 10,
    Value = { Min = 60, Max = 250, Default = 160 },
    Callback = function(Value) Cfg.BringRadius = Value end
})

FarmTab:Toggle({
    Title = "Đánh Nhanh Liên Tục (Fast Attack)",
    Value = true,
    Callback = function(Value) Cfg.FastAttack = Value end
})

FarmTab:Dropdown({
    Title = "Kiểu Gửi Đòn",
    Desc = "Auto: dùng remote theo style, nếu quái không mất máu thì tự đổi sang Activate rồi Click. Remote/Activate/Click: ép 1 kiểu",
    Values = {"Auto", "Remote", "Activate", "Click"},
    Value = "Auto",
    Callback = function(Option) Cfg.AttackMethod = Option end
})

FarmTab:Slider({
    Title = "Hệ Số Nhịp Đánh Kiểu Remote (1.0 = nhịp gốc của client)",
    Desc = "Nhỏ hơn 1.0 là đánh nhanh hơn client gốc. Xem 'Quái mất máu/s' bên dưới để chỉnh",
    Step = 0.05,
    Value = { Min = 0.4, Max = 1.5, Default = 1.0 },
    Callback = function(Value) Cfg.AttackScale = tonumber(Value) or 1.0 end
})

FarmTab:Slider({
    Title = "Nhịp Khi Dùng Activate / Click (giây giữa 2 lần bấm)",
    Desc = "Script đánh của style tự chặn nếu bấm quá nhanh, nên không cần chỉnh thấp quá",
    Step = 0.01,
    Value = { Min = 0.08, Max = 0.6, Default = 0.18 },
    Callback = function(Value) Cfg.AttackDelay = Value end
})

FarmTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Quái (Chuẩn 9.5)",
    Step = 0.5,
    Value = { Min = 6, Max = 13, Default = 9.5 },
    Callback = function(Value) Cfg.MobHeight = Value end
})

FarmTab:Toggle({
    Title = "Auto Bay Cao Hồi Máu Khi HP < 35%",
    Value = true,
    Callback = function(Value) Cfg.SafeDodge = Value end
})

FarmTab:Toggle({
    Title = "Auto Nhận Nhiệm Vụ Từ Xa",
    Value = true,
    Callback = function(Value) Cfg.AutoQuest = Value end
})

FarmTab:Toggle({
    Title = "Tự Huỷ Quest Khác Khi Cần Đổi Quest",
    Value = true,
    Callback = function(Value) Cfg.AutoAbandon = Value end
})

FarmTab:Toggle({
    Title = "Bay Tới Điểm Spawn Chờ Quái Hồi Sinh",
    Value = true,
    Callback = function(Value) Cfg.UseSpawnFallback = Value end
})

FarmTab:Dropdown({
    Title = "Kiểu Di Chuyển",
    Values = {"TP Thẳng", "Tween"},
    Value = "TP Thẳng",
    Callback = function(Option) Cfg.MoveMode = Option end
})

local function GetWeaponList()
    local list = {"Auto"}
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local char = LocalPlayer.Character
    if backpack then
        for _, v in ipairs(backpack:GetChildren()) do
            if v:IsA("Tool") and not IsAccessoryTool(v) and not table.find(list, v.Name) then
                table.insert(list, v.Name)
            end
        end
    end
    if char then
        for _, v in ipairs(char:GetChildren()) do
            if v:IsA("Tool") and not IsAccessoryTool(v) and not table.find(list, v.Name) then
                table.insert(list, v.Name)
            end
        end
    end
    return list
end

local WeaponDropdown = FarmTab:Dropdown({
    Title = "Chọn Vũ Khí (Auto = võ/kiếm, bỏ qua Trái Ác Quỷ và phụ kiện)",
    Values = GetWeaponList(),
    Value = "Auto",
    Callback = function(Option) Cfg.SelectedWeapon = Option end
})

FarmTab:Button({
    Title = "Làm Mới Danh Sách Vũ Khí",
    Callback = function() WeaponDropdown:Refresh(GetWeaponList(), "Auto") end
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

FarmTab:Slider({
    Title = "Tốc Độ Tween (Khi chọn Tween)",
    Step = 50,
    Value = { Min = 200, Max = 1500, Default = 650 },
    Callback = function(Value) Cfg.TweenSpeed = Value end
})

FarmTab:Toggle({
    Title = "Auto Bật Haki Buso",
    Value = true,
    Callback = function(Value) Cfg.AutoBuso = Value end
})

FarmTab:Toggle({
    Title = "Vô Hạn Năng Lượng (Inf Energy, phía client)",
    Value = true,
    Callback = function(Value) Cfg.InfEnergy = Value end
})

FarmTab:Toggle({
    Title = "Geppo Vô Hạn (No CD / Nhảy Không Trung Liên Tục)",
    Desc = "Nhảy trên không không giới hạn số lần & không cooldown (kết hợp CommE)",
    Value = false,
    Callback = function(Value) Cfg.InfGeppo = Value end
})

-- ==========================================
-- TAB 2: AUTO BOSS
-- ==========================================
local BossStatusParagraph = BossTab:Paragraph({
    Title = "Trạng Thái Boss Trên Server",
    Desc = "Đang quét Boss..."
})

local BossDropdown = BossTab:Dropdown({
    Title = "Chọn Boss Mục Tiêu",
    Values = GetBossList(),
    Value = "The Gorilla King",
    Callback = function(Option) Cfg.SelectedBoss = Option end
})

BossTab:Button({
    Title = "Quét Lại Danh Sách Boss",
    Callback = function() BossDropdown:Refresh(GetBossList(), Cfg.SelectedBoss) end
})

BossTab:Toggle({
    Title = "Auto Farm Boss Đã Chọn",
    Value = false,
    Callback = function(Value) Cfg.AutoBoss = Value end
})

BossTab:Toggle({
    Title = "Auto Săn Tất Cả Boss Đang Spawn",
    Value = false,
    Callback = function(Value) Cfg.AutoAllBosses = Value end
})

BossTab:Toggle({
    Title = "Tự Nhận Quest Boss (Nếu Đủ Level)",
    Value = true,
    Callback = function(Value) Cfg.BossQuest = Value end
})

BossTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Boss (Chuẩn 11.5)",
    Step = 0.5,
    Value = { Min = 7, Max = 14, Default = 11.5 },
    Callback = function(Value) Cfg.BossHeight = Value end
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
-- TAB 3: STATS & RƯƠNG
-- ==========================================
StatsTab:Section({ Title = "Auto Cộng Điểm Luân Phiên" })

StatsTab:Dropdown({
    Title = "Chọn Nhiều Chỉ Số (Luân Phiên)",
    Values = GAME.StatNames,
    Value = {"Melee", "Defense"},
    Multi = true,
    AllowNone = true,
    Callback = function(Options)
        Cfg.StatChoices = (Options and #Options > 0) and Options or {}
    end
})

StatsTab:Slider({
    Title = "Số Điểm Mỗi Lần Cộng",
    Step = 1,
    Value = { Min = 1, Max = 50, Default = 1 },
    Callback = function(Value) Cfg.StatAmount = Value end
})

local StatStatusParagraph = StatsTab:Paragraph({
    Title = "Trạng Thái Cộng Điểm",
    Desc = "Chưa chạy"
})

StatsTab:Toggle({
    Title = "Bật Auto Cộng Điểm Luân Phiên",
    Value = false,
    Callback = function(Value) Cfg.AutoStats = Value end
})

StatsTab:Section({ Title = "Auto Nhặt Rương" })

StatsTab:Dropdown({
    Title = "Kiểu Nhặt Rương",
    Values = {"Không TP (Cách cũ)", "TP Thẳng"},
    Value = "Không TP (Cách cũ)",
    Callback = function(Option) Cfg.ChestMode = Option end
})

StatsTab:Toggle({
    Title = "Bật Auto Nhặt Rương",
    Value = false,
    Callback = function(Value) Cfg.AutoChest = Value end
})

-- ==========================================
-- TAB 4: DỊCH CHUYỂN
-- ==========================================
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

-- ==========================================
-- TAB 5: SHOP, GAMEPASS & DEV TOOLS
-- ==========================================
ShopTab:Section({ Title = "Gamepass & Developer Products (Mở Nhanh Từ Xa)" })

local SelectedGamepass = "2x Money"
ShopTab:Dropdown({
    Title = "Chọn Gamepass",
    Values = {"2x Money", "2x Mastery", "2x Boss Drop", "Fast Boats", "Fruit Notifier", "Dark Blade"},
    Value = "2x Money",
    Callback = function(Option) SelectedGamepass = Option end
})

ShopTab:Button({
    Title = "Kiểm Tra Sở Hữu / Mua Gamepass Đã Chọn",
    Callback = function()
        task.spawn(function()
            local gpId = GAME.GamePassIDs[SelectedGamepass]
            if not gpId then return end

            local owned = false
            if SelectedGamepass == "Dark Blade" then
                if CheckDarkBladeRemote then
                    local ok, res = pcall(function() return CheckDarkBladeRemote:InvokeServer() end)
                    owned = ok and res == true
                end
            elseif CheckGamePassRemote then
                local ok, res = pcall(function() return CheckGamePassRemote:InvokeServer(gpId) end)
                owned = ok and res == true
            end

            if owned then
                WindUI:Notify({ Title = "Đã Sở Hữu", Content = "Tài khoản bạn đã có sẵn <" .. SelectedGamepass .. ">!", Duration = 3 })
            else
                MarketplaceService:PromptGamePassPurchase(LocalPlayer, gpId)
            end
        end)
    end
})

local SelectedProduct = "Refund Stats"
ShopTab:Dropdown({
    Title = "Chọn Gói Tiện Ích (Products)",
    Values = {"Refund Stats", "Change Race", "Respawn All Bosses"},
    Value = "Refund Stats",
    Callback = function(Option) SelectedProduct = Option end
})

ShopTab:Button({
    Title = "Mua Gói Tiện Ích Đã Chọn",
    Callback = function()
        local prodId = GAME.ProductIDs[SelectedProduct]
        if prodId then
            MarketplaceService:PromptProductPurchase(LocalPlayer, prodId)
        end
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

ShopTab:Section({ Title = "Shop Trái Ác Quỷ (Money)" })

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
    Value = false,
    Callback = function(Value) Cfg.AutoRandomFruit = Value end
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
    Value = false,
    Callback = function(Value) Cfg.AutoCandyRandomFruit = Value end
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

ShopTab:Section({ Title = "Hiển Thị & Dev Tools" })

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

ShopTab:Toggle({
    Title = "Remove Fog (Xóa Sương Mù)",
    Value = false,
    Callback = function(Value)
        Cfg.RemoveFog = Value
        ApplyFog(Value)
    end
})

table.insert(CleanupHooks, function()
    if Cfg.RemoveFog then
        Cfg.RemoveFog = false
        ApplyFog(false)
    end
end)

ShopTab:Button({
    Title = "Chạy RemoteSpy v3",
    Callback = function()
        task.spawn(function()
            loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-RemoteSpy-v3-33731"))()
        end)
    end
})

ShopTab:Button({
    Title = "Chạy Dex++",
    Callback = function()
        task.spawn(function()
            loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-opensource-Dex-but-with-internal-script-search-239254"))()
        end)
    end
})

ShopTab:Button({
    Title = "Unload & Đóng Hub Hoàn Toàn",
    Callback = function()
        if getgenv().BloxHubCleanup then getgenv().BloxHubCleanup() end
    end
})

-- ==========================================
-- 6. CÁC LUỒNG CHẠY NỀN
-- ==========================================
RegisterConnection(Lighting:GetPropertyChangedSignal("FogEnd"):Connect(function()
    if HubRunning and Cfg.RemoveFog and Lighting.FogEnd < 1e8 then
        Lighting.FogEnd = 1e9
        Lighting.FogStart = 1e9
    end
end))

-- Auto Random Fruit bằng Money
RegisterThread(function()
    while HubRunning and task.wait(1.5) do
        if Cfg.AutoRandomFruit and BFRandomRemote then
            pcall(function() BFRandomRemote:InvokeServer("Buy") end)
        end
    end
end)

-- Auto Random Fruit bằng Kẹo (100 Kẹo)
RegisterThread(function()
    while HubRunning and task.wait(1.5) do
        if Cfg.AutoCandyRandomFruit and TestingEventRemote then
            pcall(function() TestingEventRemote:InvokeServer("CandyFruit", "Buy", 1, 1) end)
        end
    end
end)

-- Geppo No CD (nhảy không trung vô hạn + gửi CommE("Dodge", "Geppo", 50))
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

-- Auto Stats luân phiên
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

-- Inf Energy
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

-- Auto Buso Haki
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
    task.wait(1.2)
    EnsureBusoActive()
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
-- 7. BRING MOB + FAST ATTACK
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
    step = 1, tool = nil, last = 0, lastDelay = 0, nextAt = 0, burstStart = nil, lastDamageAt = 0,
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

    local targetName = Cfg.SelectedWeapon
    local equipped = char:FindFirstChildOfClass("Tool")
    if equipped then
        if targetName == "Auto" and not IsFruitTool(equipped) and not IsAccessoryTool(equipped) then return equipped end
        if targetName ~= "Auto" and equipped.Name == targetName then return equipped end
    end

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not backpack then return equipped end

    local pick, profiled, fallbackPick = nil, nil, nil
    for _, tool in ipairs(backpack:GetChildren()) do
        if tool:IsA("Tool") then
            if targetName ~= "Auto" then
                if tool.Name == targetName then pick = tool break end
            elseif not IsFruitTool(tool) and not IsAccessoryTool(tool) then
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
        for _, part in ipairs(rec.parts) do part.CanCollide = true end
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

local function Pin(mob, hum, root)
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
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    root.CFrame = CFrame.new(Bring.anchor)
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

    if not (HubRunning and Cfg.AutoFarm and Cfg.BringMob and not IsTargetingBoss
        and hrp and hum and hum.Health > 0 and folder) then
        if Bring.anchor or next(Bring.pinned) then ReleaseAll() end
        return
    end

    pcall(function()
        if sethiddenproperty then
            sethiddenproperty(LocalPlayer, "SimulationRadius", math.huge)
        end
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
    if not anchorInUse then Bring.anchor = PickAnchor(mobs, radius) end

    local now = tick()
    local total, held = 0, 0
    local candidate, candidateDist = nil, math.huge

    for _, m in ipairs(mobs) do
        if Bring.anchor and (m.root.Position - Bring.anchor).Magnitude <= radius then
            total = total + 1
            local owned = OwnsPart(m.root)
            Bring.ownershipKnown = owned ~= nil

            if owned ~= false then
                Bring.lostAt[m.mob], Bring.fails[m.mob] = nil, nil
                Pin(m.mob, m.hum, m.root)
                held = held + 1
            else
                if Bring.pinned[m.mob] then
                    Bring.lostAt[m.mob] = Bring.lostAt[m.mob] or now
                    if now - Bring.lostAt[m.mob] > 0.3 then Release(m.mob) end
                end
                local dist = (hrp.Position - m.root.Position).Magnitude
                if now >= (Bring.retryAt[m.mob] or 0) and dist < candidateDist then
                    candidate, candidateDist = m, dist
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
            or (not claim.arrivedAt and now - claim.startedAt > 6) then
            local fails = (Bring.fails[claim.mob] or 0) + 1
            Bring.fails[claim.mob] = fails
            Bring.retryAt[claim.mob] = now + Cfg.ClaimRetry * fails
            Bring.claim = nil
        end
    end

    local chestTp = Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng"
    if IsDodgingLowHP or chestTp then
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
        for _, part in ipairs(rec.parts) do part.CanCollide = false end
    end

    local combatActive = HubRunning and (Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses)
    if combatActive and not (Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng") then
        local char = LocalPlayer.Character
        if char then
            if CharPartsFor ~= char or tick() - CharPartsAt > 2 then RefreshCharParts(char) end
            for _, part in ipairs(CharParts) do part.CanCollide = false end
        end
    end
end))

-- ==========================================
-- FAST ATTACK
-- ==========================================
local function WantedName()
    if IsTargetingBoss then return CurrentTarget and CurrentTarget.Name end
    if Cfg.AutoFarm then
        local q = GetCurrentQuestInfo()
        return q and q.Enemy
    end
    return nil
end

local function ScanReach(origin, name)
    local folder = workspace:FindFirstChild("Enemies")
    if not folder then return false, false end

    local inReach, damaged = false, false
    for _, mob in ipairs(folder:GetChildren()) do
        local hum = mob:FindFirstChildOfClass("Humanoid")
        local root = mob:FindFirstChild("HumanoidRootPart")
        if hum and root and (root.Position - origin).Magnitude <= Cfg.AttackReach then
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

local function UpdateAttack()
    local combat = Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local tool = char and char:FindFirstChildOfClass("Tool")
    local name = combat and WantedName() or nil

    if not (HubRunning and Cfg.FastAttack and hrp and hum and hum.Health > 0 and tool and name) then
        Attack.burstStart = nil
        return
    end

    local now = tick()
    local inReach, damaged = ScanReach(hrp.Position, name)

    local profile, remote = ResolveProfile(tool)
    local method, ladder = PickMethod(tool, profile)
    Attack.weapon, Attack.method, Attack.known = tool.Name, method, profile ~= nil

    if damaged then
        Attack.confirmed = Attack.confirmed + 1
        Attack.lastDamageAt = now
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
-- LUỒNG DI CHUYỂN TRÊN ĐẦU & XIN QUYỀN VẬT LÝ
-- ==========================================
local function UpdateMovement(dt)
    local isCombatActive = Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses
    if not (HubRunning and isCombatActive) then
        DropStabilizer()
        return
    end
    if Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng" then return end

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (hrp and hum and hum.Health > 0) then return end

    StabilizeCharacter(hrp)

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
        local goal = claim.root.Position + Vector3.new(0, Cfg.MobHeight, 0)
        MoveToTarget(hrp, CFrame.new(goal) * LookDown, dt)
        if not claim.arrivedAt and (hrp.Position - goal).Magnitude <= 6 then
            claim.arrivedAt = tick()
        end
        return
    end

    local eHum, eRoot = GetAlive(CurrentTarget)
    if CurrentTarget and not eHum then
        CurrentTarget = nil
        IsTargetingBoss = false
    end

    local basePos = nil
    if not IsTargetingBoss and Bring.anchor and Bring.held > 0 then
        basePos = Bring.anchor
    elseif eRoot then
        basePos = eRoot.Position
    elseif HoverPos then
        basePos = HoverPos
    end
    if not basePos then return end

    local distAbove = IsDodgingLowHP and 28 or (IsTargetingBoss and Cfg.BossHeight or Cfg.MobHeight)
    MoveToTarget(hrp, CFrame.new(basePos + Vector3.new(0, distAbove, 0)) * LookDown, dt)
end

RegisterConnection(RunService.Heartbeat:Connect(function(dt)
    SafeRun("move", UpdateMovement, dt)
end))

-- ==========================================
-- LUỒNG ĐIỀU PHỐI AUTO BOSS & AUTO FARM
-- ==========================================
RegisterThread(function()
    while HubRunning and task.wait(0.2) do
        local isBossMode = Cfg.AutoBoss or Cfg.AutoAllBosses
        local isFarmMode = Cfg.AutoFarm

        if isBossMode or isFarmMode then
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
-- UI THEO DÕI (cuối tab Auto Farm)
-- ==========================================
local CombatStatus = FarmTab:Paragraph({ Title = "Bring / Fast Attack / Quest", Desc = "Chưa chạy" })

FarmTab:Slider({
    Title = "Nghỉ Thêm Sau Đòn Cuối Combo (giây)",
    Step = 0.05,
    Value = { Min = 0, Max = 1, Default = 0 },
    Callback = function(Value) Cfg.FinisherDelay = tonumber(Value) or 0 end
})

RegisterThread(function()
    local sent, confirmed, at = 0, 0, tick()
    while HubRunning and task.wait(1) do
        local span = math.max(tick() - at, 0.001)
        SafeRun("status", function()
            CombatStatus:SetDesc(string.format(
                "Đang giữ: %d/%d quái%s\nVũ khí: %s | Gửi đòn: %s (%s) | Tự đổi phương thức: %d lần\nGửi: %.1f đòn/s | Quái mất máu: %.1f lần/s | Đồng bộ lại: %d\nQuest: nhận %d | từ chối %d | phản hồi cuối: %s%s",
                Bring.held, Bring.total,
                Bring.ownershipKnown and "" or " (không kiểm tra được quyền)",
                tostring(Attack.weapon or "-"), tostring(Attack.method or "-"),
                Attack.known and "profile từ dump" or "không có profile",
                Attack.switches,
                (Attack.sent - sent) / span, (Attack.confirmed - confirmed) / span, Attack.resyncs,
                QuestRuntime.accepted, QuestRuntime.rejected, QuestRuntime.lastResult,
                QuestState.known and "" or " | chưa nhận QuestUpdate (đang đọc GUI)"))
        end)
        sent, confirmed, at = Attack.sent, Attack.confirmed, tick()
    end
end)

-- ==========================================
-- LUỒNG AUTO CHEST (Workspace.Chests: Part, chỉ rương còn TouchInterest là nhặt được)
-- ==========================================
RegisterThread(function()
    while HubRunning and task.wait(0.25) do
        if Cfg.AutoChest then
            pcall(function()
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local chestsFolder = workspace:FindFirstChild("Chests")
                if not (hrp and chestsFolder) then return end

                for _, chest in ipairs(chestsFolder:GetChildren()) do
                    if not (HubRunning and Cfg.AutoChest) then break end

                    local part = chest:IsA("BasePart") and chest or chest:FindFirstChildWhichIsA("BasePart", true)
                    if part and part.Transparency < 0.95 and (part:FindFirstChildOfClass("TouchTransmitter") or chest:FindFirstChildWhichIsA("To--[[
    Cross Guild Hub v3.1
    Dữ liệu game lấy từ dump: PlaceId 75616037906915 | GameId 10699717804 | 2026-12-12 13:13
    (Tree.txt, Remotes.txt, Scripts_All.txt). Mỗi giá trị phụ thuộc game có ghi nguồn bên cạnh.
    "UNVERIFIED" = dump không có đủ dữ liệu để xác nhận, script sẽ tự kiểm tra lúc chạy.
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

getgenv().BloxHubCleanup = function()
    HubRunning = false
    if getgenv().Config then
        getgenv().Config.AutoFarm = false
        getgenv().Config.AutoBoss = false
        getgenv().Config.AutoAllBosses = false
        getgenv().Config.BringMob = false
        getgenv().Config.AutoChest = false
        getgenv().Config.AutoStats = false
        getgenv().Config.AutoRandomFruit = false
        getgenv().Config.AutoCandyRandomFruit = false
        getgenv().Config.InfGeppo = false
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

-- ==========================================
-- 1. CẤU HÌNH
-- ==========================================
getgenv().Config = {
    AutoFarm = false,
    MoveMode = "TP Thẳng",
    AutoQuest = true,
    AutoAbandon = true,       -- huỷ quest đang giữ nếu khác quest cần làm (CommF_ "AbandonQuest")
    UseSpawnFallback = true,  -- hết quái sống thì bay tới điểm spawn (_WorldOrigin.EnemySpawns) chờ hồi sinh
    AutoBuso = true,
    InfEnergy = true,
    InfGeppo = false,         -- nhảy không trung vô hạn (No CD) qua CommE

    -- Fast Attack
    FastAttack = true,
    AttackMethod = "Auto",    -- "Auto" | "Remote" | "Activate" | "Click"
    AttackScale = 1.0,        -- nhân vào nhịp gốc của client (1.0 = đúng nhịp client, nhỏ hơn = nhanh hơn)
    AttackDelay = 0.18,       -- chỉ dùng cho Activate/Click và vũ khí chưa có profile

    -- Bring Mob
    BringMob = true,
    BringRadius = 160,

    -- Độ cao đứng trên đầu quái
    MobHeight = 9.5,
    BossHeight = 11.5,
    SafeDodge = true,

    -- Auto Boss
    AutoBoss = false,
    AutoAllBosses = false,
    BossQuest = true,
    SelectedBoss = "The Gorilla King",

    -- Auto Rương & Stats
    AutoChest = false,
    ChestMode = "Không TP (Cách cũ)",
    AutoStats = false,
    StatChoices = {"Melee", "Defense"},
    StatAmount = 1,

    -- Shop & Hiển thị
    AutoRandomFruit = false,
    AutoCandyRandomFruit = false,
    RemoveFog = false,

    -- Tốc độ & Vũ khí
    TweenSpeed = 650,
    SelectedWeapon = "Auto",

    -- Tinh chỉnh combo
    AttackReach = 18,
    ComboResetTime = 1.1,
    FinisherDelay = 0,
    StallResync = 2.0,
    ClaimTimeout = 0.6,
    ClaimRetry = 6
}
local Cfg = getgenv().Config

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local LocalPlayer = Players.LocalPlayer

-- ==========================================
-- 2. DỮ LIỆU GAME (có nguồn trong dump)
-- ==========================================
local GAME = {
    PlaceId = 75616037906915, -- Remotes.txt / Tree.txt header
    -- Player.<IntValue>: Level, AvailablePoints, Melee, Defense, Sword, Gun, "Blox Fruit", Energy, MaxEnergy (Tree.txt, khối [Players.*])
    StatNames = {"Melee", "Defense", "Sword", "Gun", "Blox Fruit"},
    -- ShopSystem LocalScript (Scripts_All.txt dòng ~9531-9760)
    GamePassIDs = {
        ["2x Money"]       = 1987196257,
        ["2x Mastery"]     = 1985306697,
        ["2x Boss Drop"]   = 1986098463,
        ["Fast Boats"]     = 1982528907,
        ["Fruit Notifier"] = 1985114675,
        ["Dark Blade"]     = 1986008460
    },
    ProductIDs = {
        ["Refund Stats"]       = 3716929606,
        ["Change Race"]        = 3717769909,
        ["Respawn All Bosses"] = 3716937586
    },
    -- Workspace.Map có đúng các model này (Tree.txt)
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

-- Quest dự phòng: chép từ ReplicatedStorage.Modules.Quests trong dump (chỉ các quest có quái trong map này).
-- {QuestTable, Number, LevelReq, Name, Enemy, Count}; Count == 1 là quest Boss.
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

-- Quest đặc biệt (săn người / raid) không dùng cho auto farm
local EXCLUDED_QUEST_TABLES = { PlayerHunterQuest = true, BartiloQuest = true, CitizenQuest = true }

-- ==========================================
-- 3. TIỆN ÍCH CHUNG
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

local QuestRemote          = GetRemote("QuestRequest", "RemoteFunction")        -- InvokeServer("StartQuest", {Table, Number}) -> "Accepted" | "LevelTooLow" | ...
local CommF                = GetRemote("CommF_", "RemoteFunction")              -- InvokeServer("AbandonQuest")
local CommE                = GetRemote("CommE", "RemoteEvent")                  -- FireServer("Dodge", "Geppo", 35..80)
local QuestUpdateRemote    = GetRemote("QuestUpdate", "RemoteEvent")            -- OnClientEvent(payload{Info, Progress} | nil)
local EquipBusoRemote      = GetRemote("EquipBuso", "RemoteEvent")              -- FireServer()
local AddStatRemote        = GetRemote("RequestAddStat", "RemoteEvent")         -- UNVERIFIED: remote có trong Remotes.txt nhưng script gọi nó không decompile được
local AddStatAltRemote     = GetRemote("AddStat", "RemoteEvent")                -- UNVERIFIED: như trên
local BFRandomRemote       = GetRemote("BFRandom", "RemoteFunction")            -- InvokeServer("Info" | "Buy")
local TestingEventRemote   = GetRemote("TestingEvent", "RemoteFunction")        -- Shop Kẹo: ("CandyFruit"|"Candy", "Buy", 1, 1..3)
local AbilityTeacherRemote = GetRemote("AbilityTeacherRequest", "RemoteFunction") -- InvokeServer("Buy", "Geppo" | "Buso" | "FlashStep")
local CheckGamePassRemote  = GetRemote("CheckGamePass", "RemoteFunction")       -- InvokeServer(gamePassId) -> bool
local CheckDarkBladeRemote = GetRemote("CheckDarkBlade", "RemoteFunction")      -- InvokeServer() -> bool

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
local SpawnIndex = {} -- [tên quái] = { level = n, boss = bool, parts = {BasePart} }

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

local function IsFruitTool(tool)
    return tool:GetAttribute("FruitName") ~= nil
end

local function IsAccessoryTool(tool)
    return tool:FindFirstChild("AccessoryClient") ~= nil
end

local function ResolveProfile(tool)
    if IsFruitTool(tool) then return nil end
    local profile = M1_PROFILES[tool.Name]
    if not profile then return nil end
    local remote = tool:FindFirstChild(profile.remote)
    if remote and remote:IsA("RemoteEvent") then return profile, remote end
    return nil
end

-- ==========================================
-- 5. KHỞI TẠO CỬA SỔ WINDUI (CÓ ICON KHI THU NHỎ)
-- ==========================================
Window = WindUI:CreateWindow({
    Title = "Cross Guild Hub",
    Icon = "swords",
    Author = "v3.1 • Quest/Spawn thật từ dump • Profile đánh theo style",
    Folder = "CrossGuildWindUI",
    Size = UDim2.fromOffset(580, 450),
    Transparent = true,
    Theme = "Dark",
    SideBarWidth = 175,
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

local FarmTab  = Window:Tab({ Title = "Auto Farm", Icon = "sword" })
local BossTab  = Window:Tab({ Title = "Auto Boss", Icon = "skull" })
local StatsTab = Window:Tab({ Title = "Stats & Rương", Icon = "bar-chart-2" })
local TpTab    = Window:Tab({ Title = "Dịch Chuyển", Icon = "map-pin" })
local ShopTab  = Window:Tab({ Title = "Shop & Gamepass", Icon = "shopping-bag" })

-- ==========================================
-- TAB 1: AUTO FARM & BRING MOB
-- ==========================================
local FarmStatusParagraph = FarmTab:Paragraph({
    Title = "Trạng Thái Hiện Tại",
    Desc = "Đang kiểm tra Level..."
})

local DataParagraph = FarmTab:Paragraph({
    Title = "Dữ Liệu Game Đã Nạp",
    Desc = "..."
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

RegisterThread(function()
    while HubRunning do
        pcall(function()
            DataParagraph:SetDesc(
                "Quest: " .. QuestCatalog.source .. " (" .. QuestCatalog.total .. " mục)" ..
                "\nĐiểm spawn quái: " .. SpawnCount .. " part / " .. (function() local n = 0 for _ in pairs(SpawnIndex) do n = n + 1 end return n end)() .. " loại" ..
                (#MissingRemotes > 0 and ("\nThiếu remote: " .. table.concat(MissingRemotes, ", ")) or "\nRemote: đủ")
            )
        end)
        task.wait(5)
    end
end)

FarmTab:Toggle({
    Title = "Bật Auto Farm Quái",
    Desc = "Gom quái cùng loại vào 1 điểm và đánh liên tục",
    Value = false,
    Callback = function(Value)
        Cfg.AutoFarm = Value
        if not Value and not Cfg.AutoBoss and not Cfg.AutoAllBosses then
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp and hrp:FindFirstChild("FarmStabilizer") then hrp.FarmStabilizer:Destroy() end
        end
    end
})

FarmTab:Toggle({
    Title = "Bring Mob (Gom Quái + Tự Nhận Quyền Vật Lý)",
    Desc = "Kéo toàn bộ quái cùng loại lại một chỗ để đánh lan cùng lúc",
    Value = true,
    Callback = function(Value) Cfg.BringMob = Value end
})

FarmTab:Slider({
    Title = "Bán Kính Gom Quái (Studs)",
    Step = 10,
    Value = { Min = 60, Max = 250, Default = 160 },
    Callback = function(Value) Cfg.BringRadius = Value end
})

FarmTab:Toggle({
    Title = "Đánh Nhanh Liên Tục (Fast Attack)",
    Value = true,
    Callback = function(Value) Cfg.FastAttack = Value end
})

FarmTab:Dropdown({
    Title = "Kiểu Gửi Đòn",
    Desc = "Auto: dùng remote theo style, nếu quái không mất máu thì tự đổi sang Activate rồi Click. Remote/Activate/Click: ép 1 kiểu",
    Values = {"Auto", "Remote", "Activate", "Click"},
    Value = "Auto",
    Callback = function(Option) Cfg.AttackMethod = Option end
})

FarmTab:Slider({
    Title = "Hệ Số Nhịp Đánh Kiểu Remote (1.0 = nhịp gốc của client)",
    Desc = "Nhỏ hơn 1.0 là đánh nhanh hơn client gốc. Xem 'Quái mất máu/s' bên dưới để chỉnh",
    Step = 0.05,
    Value = { Min = 0.4, Max = 1.5, Default = 1.0 },
    Callback = function(Value) Cfg.AttackScale = tonumber(Value) or 1.0 end
})

FarmTab:Slider({
    Title = "Nhịp Khi Dùng Activate / Click (giây giữa 2 lần bấm)",
    Desc = "Script đánh của style tự chặn nếu bấm quá nhanh, nên không cần chỉnh thấp quá",
    Step = 0.01,
    Value = { Min = 0.08, Max = 0.6, Default = 0.18 },
    Callback = function(Value) Cfg.AttackDelay = Value end
})

FarmTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Quái (Chuẩn 9.5)",
    Step = 0.5,
    Value = { Min = 6, Max = 13, Default = 9.5 },
    Callback = function(Value) Cfg.MobHeight = Value end
})

FarmTab:Toggle({
    Title = "Auto Bay Cao Hồi Máu Khi HP < 35%",
    Value = true,
    Callback = function(Value) Cfg.SafeDodge = Value end
})

FarmTab:Toggle({
    Title = "Auto Nhận Nhiệm Vụ Từ Xa",
    Value = true,
    Callback = function(Value) Cfg.AutoQuest = Value end
})

FarmTab:Toggle({
    Title = "Tự Huỷ Quest Khác Khi Cần Đổi Quest",
    Value = true,
    Callback = function(Value) Cfg.AutoAbandon = Value end
})

FarmTab:Toggle({
    Title = "Bay Tới Điểm Spawn Chờ Quái Hồi Sinh",
    Value = true,
    Callback = function(Value) Cfg.UseSpawnFallback = Value end
})

FarmTab:Dropdown({
    Title = "Kiểu Di Chuyển",
    Values = {"TP Thẳng", "Tween"},
    Value = "TP Thẳng",
    Callback = function(Option) Cfg.MoveMode = Option end
})

local function GetWeaponList()
    local list = {"Auto"}
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local char = LocalPlayer.Character
    if backpack then
        for _, v in ipairs(backpack:GetChildren()) do
            if v:IsA("Tool") and not IsAccessoryTool(v) and not table.find(list, v.Name) then
                table.insert(list, v.Name)
            end
        end
    end
    if char then
        for _, v in ipairs(char:GetChildren()) do
            if v:IsA("Tool") and not IsAccessoryTool(v) and not table.find(list, v.Name) then
                table.insert(list, v.Name)
            end
        end
    end
    return list
end

local WeaponDropdown = FarmTab:Dropdown({
    Title = "Chọn Vũ Khí (Auto = võ/kiếm, bỏ qua Trái Ác Quỷ và phụ kiện)",
    Values = GetWeaponList(),
    Value = "Auto",
    Callback = function(Option) Cfg.SelectedWeapon = Option end
})

FarmTab:Button({
    Title = "Làm Mới Danh Sách Vũ Khí",
    Callback = function() WeaponDropdown:Refresh(GetWeaponList(), "Auto") end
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

FarmTab:Slider({
    Title = "Tốc Độ Tween (Khi chọn Tween)",
    Step = 50,
    Value = { Min = 200, Max = 1500, Default = 650 },
    Callback = function(Value) Cfg.TweenSpeed = Value end
})

FarmTab:Toggle({
    Title = "Auto Bật Haki Buso",
    Value = true,
    Callback = function(Value) Cfg.AutoBuso = Value end
})

FarmTab:Toggle({
    Title = "Vô Hạn Năng Lượng (Inf Energy, phía client)",
    Value = true,
    Callback = function(Value) Cfg.InfEnergy = Value end
})

FarmTab:Toggle({
    Title = "Geppo Vô Hạn (No CD / Nhảy Không Trung Liên Tục)",
    Desc = "Nhảy trên không không giới hạn số lần & không cooldown (kết hợp CommE)",
    Value = false,
    Callback = function(Value) Cfg.InfGeppo = Value end
})

-- ==========================================
-- TAB 2: AUTO BOSS
-- ==========================================
local BossStatusParagraph = BossTab:Paragraph({
    Title = "Trạng Thái Boss Trên Server",
    Desc = "Đang quét Boss..."
})

local BossDropdown = BossTab:Dropdown({
    Title = "Chọn Boss Mục Tiêu",
    Values = GetBossList(),
    Value = "The Gorilla King",
    Callback = function(Option) Cfg.SelectedBoss = Option end
})

BossTab:Button({
    Title = "Quét Lại Danh Sách Boss",
    Callback = function() BossDropdown:Refresh(GetBossList(), Cfg.SelectedBoss) end
})

BossTab:Toggle({
    Title = "Auto Farm Boss Đã Chọn",
    Value = false,
    Callback = function(Value) Cfg.AutoBoss = Value end
})

BossTab:Toggle({
    Title = "Auto Săn Tất Cả Boss Đang Spawn",
    Value = false,
    Callback = function(Value) Cfg.AutoAllBosses = Value end
})

BossTab:Toggle({
    Title = "Tự Nhận Quest Boss (Nếu Đủ Level)",
    Value = true,
    Callback = function(Value) Cfg.BossQuest = Value end
})

BossTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Boss (Chuẩn 11.5)",
    Step = 0.5,
    Value = { Min = 7, Max = 14, Default = 11.5 },
    Callback = function(Value) Cfg.BossHeight = Value end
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
-- TAB 3: STATS & RƯƠNG
-- ==========================================
StatsTab:Section({ Title = "Auto Cộng Điểm Luân Phiên" })

StatsTab:Dropdown({
    Title = "Chọn Nhiều Chỉ Số (Luân Phiên)",
    Values = GAME.StatNames,
    Value = {"Melee", "Defense"},
    Multi = true,
    AllowNone = true,
    Callback = function(Options)
        Cfg.StatChoices = (Options and #Options > 0) and Options or {}
    end
})

StatsTab:Slider({
    Title = "Số Điểm Mỗi Lần Cộng",
    Step = 1,
    Value = { Min = 1, Max = 50, Default = 1 },
    Callback = function(Value) Cfg.StatAmount = Value end
})

local StatStatusParagraph = StatsTab:Paragraph({
    Title = "Trạng Thái Cộng Điểm",
    Desc = "Chưa chạy"
})

StatsTab:Toggle({
    Title = "Bật Auto Cộng Điểm Luân Phiên",
    Value = false,
    Callback = function(Value) Cfg.AutoStats = Value end
})

StatsTab:Section({ Title = "Auto Nhặt Rương" })

StatsTab:Dropdown({
    Title = "Kiểu Nhặt Rương",
    Values = {"Không TP (Cách cũ)", "TP Thẳng"},
    Value = "Không TP (Cách cũ)",
    Callback = function(Option) Cfg.ChestMode = Option end
})

StatsTab:Toggle({
    Title = "Bật Auto Nhặt Rương",
    Value = false,
    Callback = function(Value) Cfg.AutoChest = Value end
})

-- ==========================================
-- TAB 4: DỊCH CHUYỂN
-- ==========================================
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

-- ==========================================
-- TAB 5: SHOP, GAMEPASS & DEV TOOLS
-- ==========================================
ShopTab:Section({ Title = "Gamepass & Developer Products (Mở Nhanh Từ Xa)" })

local SelectedGamepass = "2x Money"
ShopTab:Dropdown({
    Title = "Chọn Gamepass",
    Values = {"2x Money", "2x Mastery", "2x Boss Drop", "Fast Boats", "Fruit Notifier", "Dark Blade"},
    Value = "2x Money",
    Callback = function(Option) SelectedGamepass = Option end
})

ShopTab:Button({
    Title = "Kiểm Tra Sở Hữu / Mua Gamepass Đã Chọn",
    Callback = function()
        task.spawn(function()
            local gpId = GAME.GamePassIDs[SelectedGamepass]
            if not gpId then return end

            local owned = false
            if SelectedGamepass == "Dark Blade" then
                if CheckDarkBladeRemote then
                    local ok, res = pcall(function() return CheckDarkBladeRemote:InvokeServer() end)
                    owned = ok and res == true
                end
            elseif CheckGamePassRemote then
                local ok, res = pcall(function() return CheckGamePassRemote:InvokeServer(gpId) end)
                owned = ok and res == true
            end

            if owned then
                WindUI:Notify({ Title = "Đã Sở Hữu", Content = "Tài khoản bạn đã có sẵn <" .. SelectedGamepass .. ">!", Duration = 3 })
            else
                MarketplaceService:PromptGamePassPurchase(LocalPlayer, gpId)
            end
        end)
    end
})

local SelectedProduct = "Refund Stats"
ShopTab:Dropdown({
    Title = "Chọn Gói Tiện Ích (Products)",
    Values = {"Refund Stats", "Change Race", "Respawn All Bosses"},
    Value = "Refund Stats",
    Callback = function(Option) SelectedProduct = Option end
})

ShopTab:Button({
    Title = "Mua Gói Tiện Ích Đã Chọn",
    Callback = function()
        local prodId = GAME.ProductIDs[SelectedProduct]
        if prodId then
            MarketplaceService:PromptProductPurchase(LocalPlayer, prodId)
        end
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

ShopTab:Section({ Title = "Shop Trái Ác Quỷ (Money)" })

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
    Value = false,
    Callback = function(Value) Cfg.AutoRandomFruit = Value end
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
    Value = false,
    Callback = function(Value) Cfg.AutoCandyRandomFruit = Value end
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

ShopTab:Section({ Title = "Hiển Thị & Dev Tools" })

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

ShopTab:Toggle({
    Title = "Remove Fog (Xóa Sương Mù)",
    Value = false,
    Callback = function(Value)
        Cfg.RemoveFog = Value
        ApplyFog(Value)
    end
})

table.insert(CleanupHooks, function()
    if Cfg.RemoveFog then
        Cfg.RemoveFog = false
        ApplyFog(false)
    end
end)

ShopTab:Button({
    Title = "Chạy RemoteSpy v3",
    Callback = function()
        task.spawn(function()
            loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-RemoteSpy-v3-33731"))()
        end)
    end
})

ShopTab:Button({
    Title = "Chạy Dex++",
    Callback = function()
        task.spawn(function()
            loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-opensource-Dex-but-with-internal-script-search-239254"))()
        end)
    end
})

ShopTab:Button({
    Title = "Unload & Đóng Hub Hoàn Toàn",
    Callback = function()
        if getgenv().BloxHubCleanup then getgenv().BloxHubCleanup() end
    end
})

-- ==========================================
-- 6. CÁC LUỒNG CHẠY NỀN
-- ==========================================
RegisterConnection(Lighting:GetPropertyChangedSignal("FogEnd"):Connect(function()
    if HubRunning and Cfg.RemoveFog and Lighting.FogEnd < 1e8 then
        Lighting.FogEnd = 1e9
        Lighting.FogStart = 1e9
    end
end))

-- Auto Random Fruit bằng Money
RegisterThread(function()
    while HubRunning and task.wait(1.5) do
        if Cfg.AutoRandomFruit and BFRandomRemote then
            pcall(function() BFRandomRemote:InvokeServer("Buy") end)
        end
    end
end)

-- Auto Random Fruit bằng Kẹo (100 Kẹo)
RegisterThread(function()
    while HubRunning and task.wait(1.5) do
        if Cfg.AutoCandyRandomFruit and TestingEventRemote then
            pcall(function() TestingEventRemote:InvokeServer("CandyFruit", "Buy", 1, 1) end)
        end
    end
end)

-- Geppo No CD (nhảy không trung vô hạn + gửi CommE("Dodge", "Geppo", 50))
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

-- Auto Stats luân phiên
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

-- Inf Energy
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

-- Auto Buso Haki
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
    task.wait(1.2)
    EnsureBusoActive()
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
-- 7. BRING MOB + FAST ATTACK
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
    step = 1, tool = nil, last = 0, lastDelay = 0, nextAt = 0, burstStart = nil, lastDamageAt = 0,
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

    local targetName = Cfg.SelectedWeapon
    local equipped = char:FindFirstChildOfClass("Tool")
    if equipped then
        if targetName == "Auto" and not IsFruitTool(equipped) and not IsAccessoryTool(equipped) then return equipped end
        if targetName ~= "Auto" and equipped.Name == targetName then return equipped end
    end

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not backpack then return equipped end

    local pick, profiled, fallbackPick = nil, nil, nil
    for _, tool in ipairs(backpack:GetChildren()) do
        if tool:IsA("Tool") then
            if targetName ~= "Auto" then
                if tool.Name == targetName then pick = tool break end
            elseif not IsFruitTool(tool) and not IsAccessoryTool(tool) then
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
        for _, part in ipairs(rec.parts) do part.CanCollide = true end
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

local function Pin(mob, hum, root)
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
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    root.CFrame = CFrame.new(Bring.anchor)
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

    if not (HubRunning and Cfg.AutoFarm and Cfg.BringMob and not IsTargetingBoss
        and hrp and hum and hum.Health > 0 and folder) then
        if Bring.anchor or next(Bring.pinned) then ReleaseAll() end
        return
    end

    pcall(function()
        if sethiddenproperty then
            sethiddenproperty(LocalPlayer, "SimulationRadius", math.huge)
        end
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
    if not anchorInUse then Bring.anchor = PickAnchor(mobs, radius) end

    local now = tick()
    local total, held = 0, 0
    local candidate, candidateDist = nil, math.huge

    for _, m in ipairs(mobs) do
        if Bring.anchor and (m.root.Position - Bring.anchor).Magnitude <= radius then
            total = total + 1
            local owned = OwnsPart(m.root)
            Bring.ownershipKnown = owned ~= nil

            if owned ~= false then
                Bring.lostAt[m.mob], Bring.fails[m.mob] = nil, nil
                Pin(m.mob, m.hum, m.root)
                held = held + 1
            else
                if Bring.pinned[m.mob] then
                    Bring.lostAt[m.mob] = Bring.lostAt[m.mob] or now
                    if now - Bring.lostAt[m.mob] > 0.3 then Release(m.mob) end
                end
                local dist = (hrp.Position - m.root.Position).Magnitude
                if now >= (Bring.retryAt[m.mob] or 0) and dist < candidateDist then
                    candidate, candidateDist = m, dist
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
            or (not claim.arrivedAt and now - claim.startedAt > 6) then
            local fails = (Bring.fails[claim.mob] or 0) + 1
            Bring.fails[claim.mob] = fails
            Bring.retryAt[claim.mob] = now + Cfg.ClaimRetry * fails
            Bring.claim = nil
        end
    end

    local chestTp = Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng"
    if IsDodgingLowHP or chestTp then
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
        for _, part in ipairs(rec.parts) do part.CanCollide = false end
    end

    local combatActive = HubRunning and (Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses)
    if combatActive and not (Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng") then
        local char = LocalPlayer.Character
        if char then
            if CharPartsFor ~= char or tick() - CharPartsAt > 2 then RefreshCharParts(char) end
            for _, part in ipairs(CharParts) do part.CanCollide = false end
        end
    end
end))

-- ==========================================
-- FAST ATTACK
-- ==========================================
local function WantedName()
    if IsTargetingBoss then return CurrentTarget and CurrentTarget.Name end
    if Cfg.AutoFarm then
        local q = GetCurrentQuestInfo()
        return q and q.Enemy
    end
    return nil
end

local function ScanReach(origin, name)
    local folder = workspace:FindFirstChild("Enemies")
    if not folder then return false, false end

    local inReach, damaged = false, false
    for _, mob in ipairs(folder:GetChildren()) do
        local hum = mob:FindFirstChildOfClass("Humanoid")
        local root = mob:FindFirstChild("HumanoidRootPart")
        if hum and root and (root.Position - origin).Magnitude <= Cfg.AttackReach then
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

local function UpdateAttack()
    local combat = Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local tool = char and char:FindFirstChildOfClass("Tool")
    local name = combat and WantedName() or nil

    if not (HubRunning and Cfg.FastAttack and hrp and hum and hum.Health > 0 and tool and name) then
        Attack.burstStart = nil
        return
    end

    local now = tick()
    local inReach, damaged = ScanReach(hrp.Position, name)

    local profile, remote = ResolveProfile(tool)
    local method, ladder = PickMethod(tool, profile)
    Attack.weapon, Attack.method, Attack.known = tool.Name, method, profile ~= nil

    if damaged then
        Attack.confirmed = Attack.confirmed + 1
        Attack.lastDamageAt = now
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
-- LUỒNG DI CHUYỂN TRÊN ĐẦU & XIN QUYỀN VẬT LÝ
-- ==========================================
local function UpdateMovement(dt)
    local isCombatActive = Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses
    if not (HubRunning and isCombatActive) then
        DropStabilizer()
        return
    end
    if Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng" then return end

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (hrp and hum and hum.Health > 0) then return end

    StabilizeCharacter(hrp)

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
        local goal = claim.root.Position + Vector3.new(0, Cfg.MobHeight, 0)
        MoveToTarget(hrp, CFrame.new(goal) * LookDown, dt)
        if not claim.arrivedAt and (hrp.Position - goal).Magnitude <= 6 then
            claim.arrivedAt = tick()
        end
        return
    end

    local eHum, eRoot = GetAlive(CurrentTarget)
    if CurrentTarget and not eHum then
        CurrentTarget = nil
        IsTargetingBoss = false
    end

    local basePos = nil
    if not IsTargetingBoss and Bring.anchor and Bring.held > 0 then
        basePos = Bring.anchor
    elseif eRoot then
        basePos = eRoot.Position
    elseif HoverPos then
        basePos = HoverPos
    end
    if not basePos then return end

    local distAbove = IsDodgingLowHP and 28 or (IsTargetingBoss and Cfg.BossHeight or Cfg.MobHeight)
    MoveToTarget(hrp, CFrame.new(basePos + Vector3.new(0, distAbove, 0)) * LookDown, dt)
end

RegisterConnection(RunService.Heartbeat:Connect(function(dt)
    SafeRun("move", UpdateMovement, dt)
end))

-- ==========================================
-- LUỒNG ĐIỀU PHỐI AUTO BOSS & AUTO FARM
-- ==========================================
RegisterThread(function()
    while HubRunning and task.wait(0.2) do
        local isBossMode = Cfg.AutoBoss or Cfg.AutoAllBosses
        local isFarmMode = Cfg.AutoFarm

        if isBossMode or isFarmMode then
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
-- UI THEO DÕI (cuối tab Auto Farm)
-- ==========================================
local CombatStatus = FarmTab:Paragraph({ Title = "Bring / Fast Attack / Quest", Desc = "Chưa chạy" })

FarmTab:Slider({
    Title = "Nghỉ Thêm Sau Đòn Cuối Combo (giây)",
    Step = 0.05,
    Value = { Min = 0, Max = 1, Default = 0 },
    Callback = function(Value) Cfg.FinisherDelay = tonumber(Value) or 0 end
})

RegisterThread(function()
    local sent, confirmed, at = 0, 0, tick()
    while HubRunning and task.wait(1) do
        local span = math.max(tick() - at, 0.001)
        SafeRun("status", function()
            CombatStatus:SetDesc(string.format(
                "Đang giữ: %d/%d quái%s\nVũ khí: %s | Gửi đòn: %s (%s) | Tự đổi phương thức: %d lần\nGửi: %.1f đòn/s | Quái mất máu: %.1f lần/s | Đồng bộ lại: %d\nQuest: nhận %d | từ chối %d | phản hồi cuối: %s%s",
                Bring.held, Bring.total,
                Bring.ownershipKnown and "" or " (không kiểm tra được quyền)",
                tostring(Attack.weapon or "-"), tostring(Attack.method or "-"),
                Attack.known and "profile từ dump" or "không có profile",
                Attack.switches,
                (Attack.sent - sent) / span, (Attack.confirmed - confirmed) / span, Attack.resyncs,
                QuestRuntime.accepted, QuestRuntime.rejected, QuestRuntime.lastResult,
                QuestState.known and "" or " | chưa nhận QuestUpdate (đang đọc GUI)"))
        end)
        sent, confirmed, at = Attack.sent, Attack.confirmed, tick()
    end
end)

-- ==========================================
-- LUỒNG AUTO CHEST (Workspace.Chests: Part, chỉ rương còn TouchInterest là nhặt được)
-- ==========================================
RegisterThread(function()
    while HubRunning and task.wait(0.25) do
        if Cfg.AutoChest then
            pcall(function()
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local chestsFolder = workspace:FindFirstChild("Chests")
                if not (hrp and chestsFolder) then return end

                for _, chest in ipairs(chestsFolder:GetChildren()) do
                    if not (HubRunning and Cfg.AutoChest) then break end

                    local part = chest:IsA("BasePart") and chest or chest:FindFirstChildWhichIsA("BasePart", true)
                    if part and part.Transparency < 0.95 and (part:FindFirstChildOfClass("TouchTransmitter") or chest:FindFirstChildWhichIsA("To--[[
    Cross Guild Hub v3.1
    Dữ liệu game lấy từ dump: PlaceId 75616037906915 | GameId 10699717804 | 2026-12-12 13:13
    (Tree.txt, Remotes.txt, Scripts_All.txt). Mỗi giá trị phụ thuộc game có ghi nguồn bên cạnh.
    "UNVERIFIED" = dump không có đủ dữ liệu để xác nhận, script sẽ tự kiểm tra lúc chạy.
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

getgenv().BloxHubCleanup = function()
    HubRunning = false
    if getgenv().Config then
        getgenv().Config.AutoFarm = false
        getgenv().Config.AutoBoss = false
        getgenv().Config.AutoAllBosses = false
        getgenv().Config.BringMob = false
        getgenv().Config.AutoChest = false
        getgenv().Config.AutoStats = false
        getgenv().Config.AutoRandomFruit = false
        getgenv().Config.AutoCandyRandomFruit = false
        getgenv().Config.InfGeppo = false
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

-- ==========================================
-- 1. CẤU HÌNH
-- ==========================================
getgenv().Config = {
    AutoFarm = false,
    MoveMode = "TP Thẳng",
    AutoQuest = true,
    AutoAbandon = true,       -- huỷ quest đang giữ nếu khác quest cần làm (CommF_ "AbandonQuest")
    UseSpawnFallback = true,  -- hết quái sống thì bay tới điểm spawn (_WorldOrigin.EnemySpawns) chờ hồi sinh
    AutoBuso = true,
    InfEnergy = true,
    InfGeppo = false,         -- nhảy không trung vô hạn (No CD) qua CommE

    -- Fast Attack
    FastAttack = true,
    AttackMethod = "Auto",    -- "Auto" | "Remote" | "Activate" | "Click"
    AttackScale = 1.0,        -- nhân vào nhịp gốc của client (1.0 = đúng nhịp client, nhỏ hơn = nhanh hơn)
    AttackDelay = 0.18,       -- chỉ dùng cho Activate/Click và vũ khí chưa có profile

    -- Bring Mob
    BringMob = true,
    BringRadius = 160,

    -- Độ cao đứng trên đầu quái
    MobHeight = 9.5,
    BossHeight = 11.5,
    SafeDodge = true,

    -- Auto Boss
    AutoBoss = false,
    AutoAllBosses = false,
    BossQuest = true,
    SelectedBoss = "The Gorilla King",

    -- Auto Rương & Stats
    AutoChest = false,
    ChestMode = "Không TP (Cách cũ)",
    AutoStats = false,
    StatChoices = {"Melee", "Defense"},
    StatAmount = 1,

    -- Shop & Hiển thị
    AutoRandomFruit = false,
    AutoCandyRandomFruit = false,
    RemoveFog = false,

    -- Tốc độ & Vũ khí
    TweenSpeed = 650,
    SelectedWeapon = "Auto",

    -- Tinh chỉnh combo
    AttackReach = 18,
    ComboResetTime = 1.1,
    FinisherDelay = 0,
    StallResync = 2.0,
    ClaimTimeout = 0.6,
    ClaimRetry = 6
}
local Cfg = getgenv().Config

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local LocalPlayer = Players.LocalPlayer

-- ==========================================
-- 2. DỮ LIỆU GAME (có nguồn trong dump)
-- ==========================================
local GAME = {
    PlaceId = 75616037906915, -- Remotes.txt / Tree.txt header
    -- Player.<IntValue>: Level, AvailablePoints, Melee, Defense, Sword, Gun, "Blox Fruit", Energy, MaxEnergy (Tree.txt, khối [Players.*])
    StatNames = {"Melee", "Defense", "Sword", "Gun", "Blox Fruit"},
    -- ShopSystem LocalScript (Scripts_All.txt dòng ~9531-9760)
    GamePassIDs = {
        ["2x Money"]       = 1987196257,
        ["2x Mastery"]     = 1985306697,
        ["2x Boss Drop"]   = 1986098463,
        ["Fast Boats"]     = 1982528907,
        ["Fruit Notifier"] = 1985114675,
        ["Dark Blade"]     = 1986008460
    },
    ProductIDs = {
        ["Refund Stats"]       = 3716929606,
        ["Change Race"]        = 3717769909,
        ["Respawn All Bosses"] = 3716937586
    },
    -- Workspace.Map có đúng các model này (Tree.txt)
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

-- Quest dự phòng: chép từ ReplicatedStorage.Modules.Quests trong dump (chỉ các quest có quái trong map này).
-- {QuestTable, Number, LevelReq, Name, Enemy, Count}; Count == 1 là quest Boss.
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

-- Quest đặc biệt (săn người / raid) không dùng cho auto farm
local EXCLUDED_QUEST_TABLES = { PlayerHunterQuest = true, BartiloQuest = true, CitizenQuest = true }

-- ==========================================
-- 3. TIỆN ÍCH CHUNG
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

local QuestRemote          = GetRemote("QuestRequest", "RemoteFunction")        -- InvokeServer("StartQuest", {Table, Number}) -> "Accepted" | "LevelTooLow" | ...
local CommF                = GetRemote("CommF_", "RemoteFunction")              -- InvokeServer("AbandonQuest")
local CommE                = GetRemote("CommE", "RemoteEvent")                  -- FireServer("Dodge", "Geppo", 35..80)
local QuestUpdateRemote    = GetRemote("QuestUpdate", "RemoteEvent")            -- OnClientEvent(payload{Info, Progress} | nil)
local EquipBusoRemote      = GetRemote("EquipBuso", "RemoteEvent")              -- FireServer()
local AddStatRemote        = GetRemote("RequestAddStat", "RemoteEvent")         -- UNVERIFIED: remote có trong Remotes.txt nhưng script gọi nó không decompile được
local AddStatAltRemote     = GetRemote("AddStat", "RemoteEvent")                -- UNVERIFIED: như trên
local BFRandomRemote       = GetRemote("BFRandom", "RemoteFunction")            -- InvokeServer("Info" | "Buy")
local TestingEventRemote   = GetRemote("TestingEvent", "RemoteFunction")        -- Shop Kẹo: ("CandyFruit"|"Candy", "Buy", 1, 1..3)
local AbilityTeacherRemote = GetRemote("AbilityTeacherRequest", "RemoteFunction") -- InvokeServer("Buy", "Geppo" | "Buso" | "FlashStep")
local CheckGamePassRemote  = GetRemote("CheckGamePass", "RemoteFunction")       -- InvokeServer(gamePassId) -> bool
local CheckDarkBladeRemote = GetRemote("CheckDarkBlade", "RemoteFunction")      -- InvokeServer() -> bool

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
local SpawnIndex = {} -- [tên quái] = { level = n, boss = bool, parts = {BasePart} }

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

local function IsFruitTool(tool)
    return tool:GetAttribute("FruitName") ~= nil
end

local function IsAccessoryTool(tool)
    return tool:FindFirstChild("AccessoryClient") ~= nil
end

local function ResolveProfile(tool)
    if IsFruitTool(tool) then return nil end
    local profile = M1_PROFILES[tool.Name]
    if not profile then return nil end
    local remote = tool:FindFirstChild(profile.remote)
    if remote and remote:IsA("RemoteEvent") then return profile, remote end
    return nil
end

-- ==========================================
-- 5. KHỞI TẠO CỬA SỔ WINDUI (CÓ ICON KHI THU NHỎ)
-- ==========================================
Window = WindUI:CreateWindow({
    Title = "Cross Guild Hub",
    Icon = "swords",
    Author = "v3.1 • Quest/Spawn thật từ dump • Profile đánh theo style",
    Folder = "CrossGuildWindUI",
    Size = UDim2.fromOffset(580, 450),
    Transparent = true,
    Theme = "Dark",
    SideBarWidth = 175,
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

local FarmTab  = Window:Tab({ Title = "Auto Farm", Icon = "sword" })
local BossTab  = Window:Tab({ Title = "Auto Boss", Icon = "skull" })
local StatsTab = Window:Tab({ Title = "Stats & Rương", Icon = "bar-chart-2" })
local TpTab    = Window:Tab({ Title = "Dịch Chuyển", Icon = "map-pin" })
local ShopTab  = Window:Tab({ Title = "Shop & Gamepass", Icon = "shopping-bag" })

-- ==========================================
-- TAB 1: AUTO FARM & BRING MOB
-- ==========================================
local FarmStatusParagraph = FarmTab:Paragraph({
    Title = "Trạng Thái Hiện Tại",
    Desc = "Đang kiểm tra Level..."
})

local DataParagraph = FarmTab:Paragraph({
    Title = "Dữ Liệu Game Đã Nạp",
    Desc = "..."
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

RegisterThread(function()
    while HubRunning do
        pcall(function()
            DataParagraph:SetDesc(
                "Quest: " .. QuestCatalog.source .. " (" .. QuestCatalog.total .. " mục)" ..
                "\nĐiểm spawn quái: " .. SpawnCount .. " part / " .. (function() local n = 0 for _ in pairs(SpawnIndex) do n = n + 1 end return n end)() .. " loại" ..
                (#MissingRemotes > 0 and ("\nThiếu remote: " .. table.concat(MissingRemotes, ", ")) or "\nRemote: đủ")
            )
        end)
        task.wait(5)
    end
end)

FarmTab:Toggle({
    Title = "Bật Auto Farm Quái",
    Desc = "Gom quái cùng loại vào 1 điểm và đánh liên tục",
    Value = false,
    Callback = function(Value)
        Cfg.AutoFarm = Value
        if not Value and not Cfg.AutoBoss and not Cfg.AutoAllBosses then
            local char = LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp and hrp:FindFirstChild("FarmStabilizer") then hrp.FarmStabilizer:Destroy() end
        end
    end
})

FarmTab:Toggle({
    Title = "Bring Mob (Gom Quái + Tự Nhận Quyền Vật Lý)",
    Desc = "Kéo toàn bộ quái cùng loại lại một chỗ để đánh lan cùng lúc",
    Value = true,
    Callback = function(Value) Cfg.BringMob = Value end
})

FarmTab:Slider({
    Title = "Bán Kính Gom Quái (Studs)",
    Step = 10,
    Value = { Min = 60, Max = 250, Default = 160 },
    Callback = function(Value) Cfg.BringRadius = Value end
})

FarmTab:Toggle({
    Title = "Đánh Nhanh Liên Tục (Fast Attack)",
    Value = true,
    Callback = function(Value) Cfg.FastAttack = Value end
})

FarmTab:Dropdown({
    Title = "Kiểu Gửi Đòn",
    Desc = "Auto: dùng remote theo style, nếu quái không mất máu thì tự đổi sang Activate rồi Click. Remote/Activate/Click: ép 1 kiểu",
    Values = {"Auto", "Remote", "Activate", "Click"},
    Value = "Auto",
    Callback = function(Option) Cfg.AttackMethod = Option end
})

FarmTab:Slider({
    Title = "Hệ Số Nhịp Đánh Kiểu Remote (1.0 = nhịp gốc của client)",
    Desc = "Nhỏ hơn 1.0 là đánh nhanh hơn client gốc. Xem 'Quái mất máu/s' bên dưới để chỉnh",
    Step = 0.05,
    Value = { Min = 0.4, Max = 1.5, Default = 1.0 },
    Callback = function(Value) Cfg.AttackScale = tonumber(Value) or 1.0 end
})

FarmTab:Slider({
    Title = "Nhịp Khi Dùng Activate / Click (giây giữa 2 lần bấm)",
    Desc = "Script đánh của style tự chặn nếu bấm quá nhanh, nên không cần chỉnh thấp quá",
    Step = 0.01,
    Value = { Min = 0.08, Max = 0.6, Default = 0.18 },
    Callback = function(Value) Cfg.AttackDelay = Value end
})

FarmTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Quái (Chuẩn 9.5)",
    Step = 0.5,
    Value = { Min = 6, Max = 13, Default = 9.5 },
    Callback = function(Value) Cfg.MobHeight = Value end
})

FarmTab:Toggle({
    Title = "Auto Bay Cao Hồi Máu Khi HP < 35%",
    Value = true,
    Callback = function(Value) Cfg.SafeDodge = Value end
})

FarmTab:Toggle({
    Title = "Auto Nhận Nhiệm Vụ Từ Xa",
    Value = true,
    Callback = function(Value) Cfg.AutoQuest = Value end
})

FarmTab:Toggle({
    Title = "Tự Huỷ Quest Khác Khi Cần Đổi Quest",
    Value = true,
    Callback = function(Value) Cfg.AutoAbandon = Value end
})

FarmTab:Toggle({
    Title = "Bay Tới Điểm Spawn Chờ Quái Hồi Sinh",
    Value = true,
    Callback = function(Value) Cfg.UseSpawnFallback = Value end
})

FarmTab:Dropdown({
    Title = "Kiểu Di Chuyển",
    Values = {"TP Thẳng", "Tween"},
    Value = "TP Thẳng",
    Callback = function(Option) Cfg.MoveMode = Option end
})

local function GetWeaponList()
    local list = {"Auto"}
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local char = LocalPlayer.Character
    if backpack then
        for _, v in ipairs(backpack:GetChildren()) do
            if v:IsA("Tool") and not IsAccessoryTool(v) and not table.find(list, v.Name) then
                table.insert(list, v.Name)
            end
        end
    end
    if char then
        for _, v in ipairs(char:GetChildren()) do
            if v:IsA("Tool") and not IsAccessoryTool(v) and not table.find(list, v.Name) then
                table.insert(list, v.Name)
            end
        end
    end
    return list
end

local WeaponDropdown = FarmTab:Dropdown({
    Title = "Chọn Vũ Khí (Auto = võ/kiếm, bỏ qua Trái Ác Quỷ và phụ kiện)",
    Values = GetWeaponList(),
    Value = "Auto",
    Callback = function(Option) Cfg.SelectedWeapon = Option end
})

FarmTab:Button({
    Title = "Làm Mới Danh Sách Vũ Khí",
    Callback = function() WeaponDropdown:Refresh(GetWeaponList(), "Auto") end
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

FarmTab:Slider({
    Title = "Tốc Độ Tween (Khi chọn Tween)",
    Step = 50,
    Value = { Min = 200, Max = 1500, Default = 650 },
    Callback = function(Value) Cfg.TweenSpeed = Value end
})

FarmTab:Toggle({
    Title = "Auto Bật Haki Buso",
    Value = true,
    Callback = function(Value) Cfg.AutoBuso = Value end
})

FarmTab:Toggle({
    Title = "Vô Hạn Năng Lượng (Inf Energy, phía client)",
    Value = true,
    Callback = function(Value) Cfg.InfEnergy = Value end
})

FarmTab:Toggle({
    Title = "Geppo Vô Hạn (No CD / Nhảy Không Trung Liên Tục)",
    Desc = "Nhảy trên không không giới hạn số lần & không cooldown (kết hợp CommE)",
    Value = false,
    Callback = function(Value) Cfg.InfGeppo = Value end
})

-- ==========================================
-- TAB 2: AUTO BOSS
-- ==========================================
local BossStatusParagraph = BossTab:Paragraph({
    Title = "Trạng Thái Boss Trên Server",
    Desc = "Đang quét Boss..."
})

local BossDropdown = BossTab:Dropdown({
    Title = "Chọn Boss Mục Tiêu",
    Values = GetBossList(),
    Value = "The Gorilla King",
    Callback = function(Option) Cfg.SelectedBoss = Option end
})

BossTab:Button({
    Title = "Quét Lại Danh Sách Boss",
    Callback = function() BossDropdown:Refresh(GetBossList(), Cfg.SelectedBoss) end
})

BossTab:Toggle({
    Title = "Auto Farm Boss Đã Chọn",
    Value = false,
    Callback = function(Value) Cfg.AutoBoss = Value end
})

BossTab:Toggle({
    Title = "Auto Săn Tất Cả Boss Đang Spawn",
    Value = false,
    Callback = function(Value) Cfg.AutoAllBosses = Value end
})

BossTab:Toggle({
    Title = "Tự Nhận Quest Boss (Nếu Đủ Level)",
    Value = true,
    Callback = function(Value) Cfg.BossQuest = Value end
})

BossTab:Slider({
    Title = "Độ Cao Đứng Trên Đầu Boss (Chuẩn 11.5)",
    Step = 0.5,
    Value = { Min = 7, Max = 14, Default = 11.5 },
    Callback = function(Value) Cfg.BossHeight = Value end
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
-- TAB 3: STATS & RƯƠNG
-- ==========================================
StatsTab:Section({ Title = "Auto Cộng Điểm Luân Phiên" })

StatsTab:Dropdown({
    Title = "Chọn Nhiều Chỉ Số (Luân Phiên)",
    Values = GAME.StatNames,
    Value = {"Melee", "Defense"},
    Multi = true,
    AllowNone = true,
    Callback = function(Options)
        Cfg.StatChoices = (Options and #Options > 0) and Options or {}
    end
})

StatsTab:Slider({
    Title = "Số Điểm Mỗi Lần Cộng",
    Step = 1,
    Value = { Min = 1, Max = 50, Default = 1 },
    Callback = function(Value) Cfg.StatAmount = Value end
})

local StatStatusParagraph = StatsTab:Paragraph({
    Title = "Trạng Thái Cộng Điểm",
    Desc = "Chưa chạy"
})

StatsTab:Toggle({
    Title = "Bật Auto Cộng Điểm Luân Phiên",
    Value = false,
    Callback = function(Value) Cfg.AutoStats = Value end
})

StatsTab:Section({ Title = "Auto Nhặt Rương" })

StatsTab:Dropdown({
    Title = "Kiểu Nhặt Rương",
    Values = {"Không TP (Cách cũ)", "TP Thẳng"},
    Value = "Không TP (Cách cũ)",
    Callback = function(Option) Cfg.ChestMode = Option end
})

StatsTab:Toggle({
    Title = "Bật Auto Nhặt Rương",
    Value = false,
    Callback = function(Value) Cfg.AutoChest = Value end
})

-- ==========================================
-- TAB 4: DỊCH CHUYỂN
-- ==========================================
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

-- ==========================================
-- TAB 5: SHOP, GAMEPASS & DEV TOOLS
-- ==========================================
ShopTab:Section({ Title = "Gamepass & Developer Products (Mở Nhanh Từ Xa)" })

local SelectedGamepass = "2x Money"
ShopTab:Dropdown({
    Title = "Chọn Gamepass",
    Values = {"2x Money", "2x Mastery", "2x Boss Drop", "Fast Boats", "Fruit Notifier", "Dark Blade"},
    Value = "2x Money",
    Callback = function(Option) SelectedGamepass = Option end
})

ShopTab:Button({
    Title = "Kiểm Tra Sở Hữu / Mua Gamepass Đã Chọn",
    Callback = function()
        task.spawn(function()
            local gpId = GAME.GamePassIDs[SelectedGamepass]
            if not gpId then return end

            local owned = false
            if SelectedGamepass == "Dark Blade" then
                if CheckDarkBladeRemote then
                    local ok, res = pcall(function() return CheckDarkBladeRemote:InvokeServer() end)
                    owned = ok and res == true
                end
            elseif CheckGamePassRemote then
                local ok, res = pcall(function() return CheckGamePassRemote:InvokeServer(gpId) end)
                owned = ok and res == true
            end

            if owned then
                WindUI:Notify({ Title = "Đã Sở Hữu", Content = "Tài khoản bạn đã có sẵn <" .. SelectedGamepass .. ">!", Duration = 3 })
            else
                MarketplaceService:PromptGamePassPurchase(LocalPlayer, gpId)
            end
        end)
    end
})

local SelectedProduct = "Refund Stats"
ShopTab:Dropdown({
    Title = "Chọn Gói Tiện Ích (Products)",
    Values = {"Refund Stats", "Change Race", "Respawn All Bosses"},
    Value = "Refund Stats",
    Callback = function(Option) SelectedProduct = Option end
})

ShopTab:Button({
    Title = "Mua Gói Tiện Ích Đã Chọn",
    Callback = function()
        local prodId = GAME.ProductIDs[SelectedProduct]
        if prodId then
            MarketplaceService:PromptProductPurchase(LocalPlayer, prodId)
        end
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

ShopTab:Section({ Title = "Shop Trái Ác Quỷ (Money)" })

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
    Value = false,
    Callback = function(Value) Cfg.AutoRandomFruit = Value end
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
    Value = false,
    Callback = function(Value) Cfg.AutoCandyRandomFruit = Value end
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

ShopTab:Section({ Title = "Hiển Thị & Dev Tools" })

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

ShopTab:Toggle({
    Title = "Remove Fog (Xóa Sương Mù)",
    Value = false,
    Callback = function(Value)
        Cfg.RemoveFog = Value
        ApplyFog(Value)
    end
})

table.insert(CleanupHooks, function()
    if Cfg.RemoveFog then
        Cfg.RemoveFog = false
        ApplyFog(false)
    end
end)

ShopTab:Button({
    Title = "Chạy RemoteSpy v3",
    Callback = function()
        task.spawn(function()
            loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-RemoteSpy-v3-33731"))()
        end)
    end
})

ShopTab:Button({
    Title = "Chạy Dex++",
    Callback = function()
        task.spawn(function()
            loadstring(game:HttpGet("https://scriptblox.com/raw/Universal-Script-opensource-Dex-but-with-internal-script-search-239254"))()
        end)
    end
})

ShopTab:Button({
    Title = "Unload & Đóng Hub Hoàn Toàn",
    Callback = function()
        if getgenv().BloxHubCleanup then getgenv().BloxHubCleanup() end
    end
})

-- ==========================================
-- 6. CÁC LUỒNG CHẠY NỀN
-- ==========================================
RegisterConnection(Lighting:GetPropertyChangedSignal("FogEnd"):Connect(function()
    if HubRunning and Cfg.RemoveFog and Lighting.FogEnd < 1e8 then
        Lighting.FogEnd = 1e9
        Lighting.FogStart = 1e9
    end
end))

-- Auto Random Fruit bằng Money
RegisterThread(function()
    while HubRunning and task.wait(1.5) do
        if Cfg.AutoRandomFruit and BFRandomRemote then
            pcall(function() BFRandomRemote:InvokeServer("Buy") end)
        end
    end
end)

-- Auto Random Fruit bằng Kẹo (100 Kẹo)
RegisterThread(function()
    while HubRunning and task.wait(1.5) do
        if Cfg.AutoCandyRandomFruit and TestingEventRemote then
            pcall(function() TestingEventRemote:InvokeServer("CandyFruit", "Buy", 1, 1) end)
        end
    end
end)

-- Geppo No CD (nhảy không trung vô hạn + gửi CommE("Dodge", "Geppo", 50))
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

-- Auto Stats luân phiên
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

-- Inf Energy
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

-- Auto Buso Haki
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
    task.wait(1.2)
    EnsureBusoActive()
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
-- 7. BRING MOB + FAST ATTACK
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
    step = 1, tool = nil, last = 0, lastDelay = 0, nextAt = 0, burstStart = nil, lastDamageAt = 0,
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

    local targetName = Cfg.SelectedWeapon
    local equipped = char:FindFirstChildOfClass("Tool")
    if equipped then
        if targetName == "Auto" and not IsFruitTool(equipped) and not IsAccessoryTool(equipped) then return equipped end
        if targetName ~= "Auto" and equipped.Name == targetName then return equipped end
    end

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not backpack then return equipped end

    local pick, profiled, fallbackPick = nil, nil, nil
    for _, tool in ipairs(backpack:GetChildren()) do
        if tool:IsA("Tool") then
            if targetName ~= "Auto" then
                if tool.Name == targetName then pick = tool break end
            elseif not IsFruitTool(tool) and not IsAccessoryTool(tool) then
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
        for _, part in ipairs(rec.parts) do part.CanCollide = true end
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

local function Pin(mob, hum, root)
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
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    root.CFrame = CFrame.new(Bring.anchor)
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

    if not (HubRunning and Cfg.AutoFarm and Cfg.BringMob and not IsTargetingBoss
        and hrp and hum and hum.Health > 0 and folder) then
        if Bring.anchor or next(Bring.pinned) then ReleaseAll() end
        return
    end

    pcall(function()
        if sethiddenproperty then
            sethiddenproperty(LocalPlayer, "SimulationRadius", math.huge)
        end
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
    if not anchorInUse then Bring.anchor = PickAnchor(mobs, radius) end

    local now = tick()
    local total, held = 0, 0
    local candidate, candidateDist = nil, math.huge

    for _, m in ipairs(mobs) do
        if Bring.anchor and (m.root.Position - Bring.anchor).Magnitude <= radius then
            total = total + 1
            local owned = OwnsPart(m.root)
            Bring.ownershipKnown = owned ~= nil

            if owned ~= false then
                Bring.lostAt[m.mob], Bring.fails[m.mob] = nil, nil
                Pin(m.mob, m.hum, m.root)
                held = held + 1
            else
                if Bring.pinned[m.mob] then
                    Bring.lostAt[m.mob] = Bring.lostAt[m.mob] or now
                    if now - Bring.lostAt[m.mob] > 0.3 then Release(m.mob) end
                end
                local dist = (hrp.Position - m.root.Position).Magnitude
                if now >= (Bring.retryAt[m.mob] or 0) and dist < candidateDist then
                    candidate, candidateDist = m, dist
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
            or (not claim.arrivedAt and now - claim.startedAt > 6) then
            local fails = (Bring.fails[claim.mob] or 0) + 1
            Bring.fails[claim.mob] = fails
            Bring.retryAt[claim.mob] = now + Cfg.ClaimRetry * fails
            Bring.claim = nil
        end
    end

    local chestTp = Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng"
    if IsDodgingLowHP or chestTp then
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
        for _, part in ipairs(rec.parts) do part.CanCollide = false end
    end

    local combatActive = HubRunning and (Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses)
    if combatActive and not (Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng") then
        local char = LocalPlayer.Character
        if char then
            if CharPartsFor ~= char or tick() - CharPartsAt > 2 then RefreshCharParts(char) end
            for _, part in ipairs(CharParts) do part.CanCollide = false end
        end
    end
end))

-- ==========================================
-- FAST ATTACK
-- ==========================================
local function WantedName()
    if IsTargetingBoss then return CurrentTarget and CurrentTarget.Name end
    if Cfg.AutoFarm then
        local q = GetCurrentQuestInfo()
        return q and q.Enemy
    end
    return nil
end

local function ScanReach(origin, name)
    local folder = workspace:FindFirstChild("Enemies")
    if not folder then return false, false end

    local inReach, damaged = false, false
    for _, mob in ipairs(folder:GetChildren()) do
        local hum = mob:FindFirstChildOfClass("Humanoid")
        local root = mob:FindFirstChild("HumanoidRootPart")
        if hum and root and (root.Position - origin).Magnitude <= Cfg.AttackReach then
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

local function UpdateAttack()
    local combat = Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local tool = char and char:FindFirstChildOfClass("Tool")
    local name = combat and WantedName() or nil

    if not (HubRunning and Cfg.FastAttack and hrp and hum and hum.Health > 0 and tool and name) then
        Attack.burstStart = nil
        return
    end

    local now = tick()
    local inReach, damaged = ScanReach(hrp.Position, name)

    local profile, remote = ResolveProfile(tool)
    local method, ladder = PickMethod(tool, profile)
    Attack.weapon, Attack.method, Attack.known = tool.Name, method, profile ~= nil

    if damaged then
        Attack.confirmed = Attack.confirmed + 1
        Attack.lastDamageAt = now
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
-- LUỒNG DI CHUYỂN TRÊN ĐẦU & XIN QUYỀN VẬT LÝ
-- ==========================================
local function UpdateMovement(dt)
    local isCombatActive = Cfg.AutoFarm or Cfg.AutoBoss or Cfg.AutoAllBosses
    if not (HubRunning and isCombatActive) then
        DropStabilizer()
        return
    end
    if Cfg.AutoChest and Cfg.ChestMode == "TP Thẳng" then return end

    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (hrp and hum and hum.Health > 0) then return end

    StabilizeCharacter(hrp)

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
        local goal = claim.root.Position + Vector3.new(0, Cfg.MobHeight, 0)
        MoveToTarget(hrp, CFrame.new(goal) * LookDown, dt)
        if not claim.arrivedAt and (hrp.Position - goal).Magnitude <= 6 then
            claim.arrivedAt = tick()
        end
        return
    end

    local eHum, eRoot = GetAlive(CurrentTarget)
    if CurrentTarget and not eHum then
        CurrentTarget = nil
        IsTargetingBoss = false
    end

    local basePos = nil
    if not IsTargetingBoss and Bring.anchor and Bring.held > 0 then
        basePos = Bring.anchor
    elseif eRoot then
        basePos = eRoot.Position
    elseif HoverPos then
        basePos = HoverPos
    end
    if not basePos then return end

    local distAbove = IsDodgingLowHP and 28 or (IsTargetingBoss and Cfg.BossHeight or Cfg.MobHeight)
    MoveToTarget(hrp, CFrame.new(basePos + Vector3.new(0, distAbove, 0)) * LookDown, dt)
end

RegisterConnection(RunService.Heartbeat:Connect(function(dt)
    SafeRun("move", UpdateMovement, dt)
end))

-- ==========================================
-- LUỒNG ĐIỀU PHỐI AUTO BOSS & AUTO FARM
-- ==========================================
RegisterThread(function()
    while HubRunning and task.wait(0.2) do
        local isBossMode = Cfg.AutoBoss or Cfg.AutoAllBosses
        local isFarmMode = Cfg.AutoFarm

        if isBossMode or isFarmMode then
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
-- UI THEO DÕI (cuối tab Auto Farm)
-- ==========================================
local CombatStatus = FarmTab:Paragraph({ Title = "Bring / Fast Attack / Quest", Desc = "Chưa chạy" })

FarmTab:Slider({
    Title = "Nghỉ Thêm Sau Đòn Cuối Combo (giây)",
    Step = 0.05,
    Value = { Min = 0, Max = 1, Default = 0 },
    Callback = function(Value) Cfg.FinisherDelay = tonumber(Value) or 0 end
})

RegisterThread(function()
    local sent, confirmed, at = 0, 0, tick()
    while HubRunning and task.wait(1) do
        local span = math.max(tick() - at, 0.001)
        SafeRun("status", function()
            CombatStatus:SetDesc(string.format(
                "Đang giữ: %d/%d quái%s\nVũ khí: %s | Gửi đòn: %s (%s) | Tự đổi phương thức: %d lần\nGửi: %.1f đòn/s | Quái mất máu: %.1f lần/s | Đồng bộ lại: %d\nQuest: nhận %d | từ chối %d | phản hồi cuối: %s%s",
                Bring.held, Bring.total,
                Bring.ownershipKnown and "" or " (không kiểm tra được quyền)",
                tostring(Attack.weapon or "-"), tostring(Attack.method or "-"),
                Attack.known and "profile từ dump" or "không có profile",
                Attack.switches,
                (Attack.sent - sent) / span, (Attack.confirmed - confirmed) / span, Attack.resyncs,
                QuestRuntime.accepted, QuestRuntime.rejected, QuestRuntime.lastResult,
                QuestState.known and "" or " | chưa nhận QuestUpdate (đang đọc GUI)"))
        end)
        sent, confirmed, at = Attack.sent, Attack.confirmed, tick()
    end
end)

-- ==========================================
-- LUỒNG AUTO CHEST (Workspace.Chests: Part, chỉ rương còn TouchInterest là nhặt được)
-- ==========================================
RegisterThread(function()
    while HubRunning and task.wait(0.25) do
        if Cfg.AutoChest then
            pcall(function()
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local chestsFolder = workspace:FindFirstChild("Chests")
                if not (hrp and chestsFolder) then return end

                for _, chest in ipairs(chestsFolder:GetChildren()) do
                    if not (HubRunning and Cfg.AutoChest) then break end

                    local part = chest:IsA("BasePart") and chest or chest:FindFirstChildWhichIsA("BasePart", true)
                    if part and part.Transparency < 0.95 and (part:FindFirstChildOfClass("TouchTransmitter") or chest:FindFirstChildWhichIsA("To