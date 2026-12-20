-------------------------------------------------- FNTD LEGACY MACRO
-- Macro recorder + playback, mode picking, auto speed, auto sell at a wave, auto replay.
-- Save this file as  fntd_macro.lua  in your executor's workspace folder. Put it in the
-- autoexec folder too if you want it to start by itself when the game opens.
-- Untested in game. Using macros or executors can get an account banned.

local CONFIG = {
    GameName    = "FNTD Legacy",      -- shown under the title
    Version     = "1.0.5",
    GameId      = 10787596341,        -- only runs in this game (an Auto Execute can follow you into another game)
    -- hosted mode: put the raw link of this file here, then Auto Execute reloads it from the link after a teleport.
    -- Leave empty to use the local file below instead.
    LoaderURL   = "https://raw.githubusercontent.com/bijilontong24-sudo/fntd-hub/refs/heads/main/fntd_hosted.lua",
    ScriptFile  = "fntd_macro.lua",   -- this file's name, so it can restart itself after a teleport
    Folder      = "FNTD_Macros",

    -- pick mode (Game "1" / "2" / "99" = endless, Difficulty 1 Easy .. 5 Nightmare)
    AutoVote    = true,
    Game        = "1",
    Night       = 1,
    Difficulty  = 1,

    -- macro
    AutoPlay    = true,
    MacroName   = "",                 -- empty = "Default"
    PlaybackMode = "Hybrid",          -- Hybrid (wave, time, cash) / Time (skips what you cannot afford) / Money (wave, then cash)
    RetryTimeout = 45,                -- seconds to keep trying one step before skipping it

    -- speed (needs the in-game 1.5x unlock)
    AutoSpeed   = true,
    Speed       = 1.5,

    -- sell everything on these waves, for example "10, 15, 20"
    AutoSell    = false,
    SellWaves   = "",

    AutoReplay  = true,
    AutoExecute = true,
    AutoMinimize = true,              -- start minimized after a rejoin / teleport
    AutoGifts   = false,              -- claim playtime gifts when they are ready
    AutoPass    = false,              -- claim battlepass rewards (free track)
    PassMaxLevel = 100,               -- tries levels 1 up to this one, so future seasons with more levels still work
    FPSBoost    = true,
    AntiAFK     = true,
    MoveAround  = true,               -- walks a few steps and jumps now and then, so the game does not send you to the lobby for being idle
    MoveEvery   = 60,                 -- seconds between moves

    Window      = true,
    Log         = true,
}


if not game:IsLoaded() then game.Loaded:Wait() end

-- Only run in the right game
if CONFIG.GameId and game.GameId ~= CONFIG.GameId then
    if type(clear_teleport_queue) == "function" then pcall(clear_teleport_queue) end
    return
end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
while not player do task.wait(0.5) player = Players.LocalPlayer end

local env = (type(getgenv) == "function" and getgenv()) or _G
env.FNTD_RUN = (env.FNTD_RUN or 0) + 1
local myRun = env.FNTD_RUN
local function alive() return env.FNTD_RUN == myRun end

local statusText = "starting"
local lastLog = ""
local logLines = {}
local function note(text)
    statusText = text
    if text ~= lastLog then
        table.insert(logLines, string.format("[%d] %s", os.clock() % 100000, text))
        if #logLines > 80 then table.remove(logLines, 1) end
    end
    if CONFIG.Log and text ~= lastLog then
        lastLog = text
        print("[Lontong] " .. text)
    end
end

local function loop(label, delay, body)
    task.spawn(function()
        while alive() do
            local ok, err = pcall(body)
            if not ok then note(label .. " error: " .. tostring(err)) end
            task.wait(delay)
        end
    end)
end

-- the window is built first; the game logic below plugs into B once it has loaded
local canFiles = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
local B = {
    isRecording = function() return false end,
    steps = function() return 0 end,
    loadMacro = function() return nil end,
    toggleRecord = function() end,
    wave = function() return 0 end,
    money = function() return 0 end,
    speed = function() return 1 end,
    running = function() return false end,
    state = function() return "Loading" end,
    playNow = function() end,
    restartReady = function() return false end,
}
local function currentMacro()
    if CONFIG.MacroName ~= "" then return CONFIG.MacroName end
    return "Default"
end
note("loading game data...")

-- settings are remembered between sessions
local SETTINGS_FILE = CONFIG.Folder .. "/settings.json"
local SAVED_KEYS = { "AutoVote", "Game", "Night", "Difficulty", "AutoPlay", "MacroName", "PlaybackMode",
    "AutoSpeed", "Speed", "AutoSell", "SellWaves", "AutoReplay", "AutoExecute", "AutoMinimize", "AutoGifts", "AutoPass", "FPSBoost", "AntiAFK", "MoveAround", "MoveEvery" }
local function ensureFolder()
    pcall(function() if type(makefolder) == "function" and not isfolder(CONFIG.Folder) then makefolder(CONFIG.Folder) end end)
end
local function saveSettings()
    if not canFiles then return end
    pcall(function()
        ensureFolder()
        local data = {}
        for _, k in ipairs(SAVED_KEYS) do data[k] = CONFIG[k] end
        writefile(SETTINGS_FILE, HttpService:JSONEncode(data))
    end)
end
if canFiles and isfile(SETTINGS_FILE) then
    pcall(function()
        local data = HttpService:JSONDecode(readfile(SETTINGS_FILE))
        for _, k in ipairs(SAVED_KEYS) do
            if data[k] ~= nil then CONFIG[k] = data[k] end
        end
    end)
end

local function macroFiles()
    local names, seen = {}, {}
    if type(listfiles) == "function" then
        pcall(function()
            for _, path in ipairs(listfiles(CONFIG.Folder)) do
                local n = tostring(path):match("([^/\\]+)%.json$")
                if n and n ~= "settings" and not seen[n] then seen[n] = true table.insert(names, n) end
            end
        end)
    end
    if not seen[currentMacro()] then table.insert(names, currentMacro()) end
    table.sort(names)
    return names
end

if CONFIG.Window then
    local parent
    pcall(function() if type(gethui) == "function" then parent = gethui() end end)
    if not parent then pcall(function() parent = game:GetService("CoreGui") end) end
    if not parent then parent = player:WaitForChild("PlayerGui") end
    local old = parent:FindFirstChild("FNTDMacro")
    if old then old:Destroy() end

    local C = {
        bg = Color3.fromRGB(22, 22, 26), side = Color3.fromRGB(26, 26, 31), card = Color3.fromRGB(34, 34, 40),
        line = Color3.fromRGB(52, 52, 60), text = Color3.fromRGB(240, 240, 245), dim = Color3.fromRGB(150, 150, 160),
        field = Color3.fromRGB(46, 46, 54), accent = Color3.fromRGB(52, 199, 89), off = Color3.fromRGB(70, 70, 80),
        sel = Color3.fromRGB(48, 48, 56),
    }
    local function round(o, r) local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, r or 8) c.Parent = o end
    local function pad(o, l, t, r, b)
        local p = Instance.new("UIPadding")
        p.PaddingLeft, p.PaddingTop, p.PaddingRight, p.PaddingBottom = UDim.new(0, l), UDim.new(0, t), UDim.new(0, r), UDim.new(0, b)
        p.Parent = o
    end
    local function label(p, text, size, color, font)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Text, l.TextSize = text, size or 13
        l.TextColor3 = color or C.text
        l.Font = font or Enum.Font.Gotham
        l.TextXAlignment = Enum.TextXAlignment.Left
        l.TextWrapped = true
        l.Parent = p
        return l
    end

    local gui = Instance.new("ScreenGui")
    gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "FNTDMacro", false, 900
    gui.Parent = parent

    local win = Instance.new("Frame")
    -- fit the screen: never bigger than the viewport (small screens and phones)
    local viewport = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
    local WIN_W = math.max(300, math.min(580, viewport.X - 30))
    local WIN_H = math.max(200, math.min(400, viewport.Y - 30))
    win.Size = UDim2.fromOffset(WIN_W, WIN_H)
    win.Position = UDim2.new(0.5, -WIN_W / 2, 0.5, -WIN_H / 2)
    win.BackgroundColor3 = C.bg
    win.BackgroundTransparency = 0.04
    win.BorderSizePixel = 0
    win.Active = true
    win.ClipsDescendants = false
    win.Parent = gui
    round(win, 12)

    -- title bar
    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, 0, 0, 52)
    bar.BackgroundTransparency = 1
    bar.Parent = win
    local t1 = label(bar, "Lontong Hub", 15, C.text, Enum.Font.GothamBold)
    t1.Position, t1.Size = UDim2.fromOffset(18, 8), UDim2.new(1, -120, 0, 20)
    local t2 = label(bar, CONFIG.GameName .. "  v" .. CONFIG.Version, 12, C.dim)
    t2.Position, t2.Size = UDim2.fromOffset(18, 28), UDim2.new(1, -120, 0, 16)

    local body = Instance.new("Frame")
    body.Position, body.Size = UDim2.fromOffset(0, 52), UDim2.new(1, 0, 1, -52)
    body.BackgroundTransparency = 1
    body.Parent = win

    local function barButton(text, x, fn)
        local b = Instance.new("TextButton")
        b.Size, b.Position = UDim2.fromOffset(28, 28), UDim2.new(1, x, 0, 12)
        b.BackgroundTransparency = 1
        b.Text, b.TextColor3, b.TextSize, b.Font = text, C.dim, 16, Enum.Font.GothamBold
        b.Parent = bar
        b.MouseButton1Click:Connect(fn)
    end
    barButton("-", -70, function()
        body.Visible = not body.Visible
        win.Size = body.Visible and UDim2.fromOffset(WIN_W, WIN_H) or UDim2.fromOffset(WIN_W, 52)
    end)
    barButton("x", -36, function() gui:Destroy() end)

    local dragging, startPos, startMouse
    bar.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, startPos, startMouse = true, win.Position, i.Position
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - startMouse
            win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end)

    -- dropdown list sits on top of everything
    local overlay = Instance.new("TextButton")
    overlay.Size = UDim2.fromScale(1, 1)
    overlay.BackgroundTransparency = 1
    overlay.Text = ""
    overlay.Visible = false
    overlay.ZIndex = 50
    overlay.Parent = win
    local listFrame = Instance.new("ScrollingFrame")
    listFrame.BackgroundColor3 = C.card
    listFrame.BorderSizePixel = 0
    listFrame.ScrollBarThickness = 3
    listFrame.CanvasSize = UDim2.new()
    listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
    listFrame.ZIndex = 51
    listFrame.Parent = overlay
    round(listFrame, 8)
    local ls = Instance.new("UIStroke")
    ls.Color, ls.Thickness = C.line, 1
    ls.Parent = listFrame
    local ll = Instance.new("UIListLayout")
    ll.Padding = UDim.new(0, 2)
    ll.Parent = listFrame
    pad(listFrame, 4, 4, 4, 4)
    overlay.MouseButton1Click:Connect(function() overlay.Visible = false end)

    local function openList(anchor, options, current, pick)
        for _, c in ipairs(listFrame:GetChildren()) do
            if c:IsA("TextButton") then c:Destroy() end
        end
        for _, o in ipairs(options) do
            local b = Instance.new("TextButton")
            b.Size = UDim2.new(1, 0, 0, 26)
            b.BackgroundColor3 = (o.value == current) and C.sel or C.card
            b.BorderSizePixel = 0
            b.Text, b.TextColor3, b.TextSize, b.Font = o.label, C.text, 13, Enum.Font.Gotham
            b.ZIndex = 52
            b.Parent = listFrame
            round(b, 6)
            b.MouseButton1Click:Connect(function()
                overlay.Visible = false
                pick(o.value)
            end)
        end
        local winPos = win.AbsolutePosition
        local ap, asz = anchor.AbsolutePosition, anchor.AbsoluteSize
        local h = math.min(#options * 28 + 8, 170)
        local y = ap.Y - winPos.Y + asz.Y + 4
        if y + h > win.AbsoluteSize.Y - 6 then y = ap.Y - winPos.Y - h - 4 end
        listFrame.Position = UDim2.fromOffset(ap.X - winPos.X, y)
        listFrame.Size = UDim2.fromOffset(math.max(asz.X, 120), h)
        overlay.Visible = true
    end

    -- sidebar + pages
    local side = Instance.new("Frame")
    side.Size = UDim2.new(0, 150, 1, -12)
    side.Position = UDim2.fromOffset(8, 0)
    side.BackgroundTransparency = 1
    side.Parent = body
    local sl = Instance.new("UIListLayout")
    sl.Padding = UDim.new(0, 4)
    sl.Parent = side

    local pages, tabButtons = {}, {}
    local function showTab(name)
        for n, p in pairs(pages) do p.Visible = (n == name) end
        for n, b in pairs(tabButtons) do
            b.BackgroundTransparency = (n == name) and 0 or 1
            b.TextColor3 = (n == name) and C.text or C.dim
        end
    end
    local function addTab(name)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(1, 0, 0, 34)
        b.BackgroundColor3 = C.sel
        b.BackgroundTransparency = 1
        b.Text, b.TextSize, b.Font = "   " .. name, 14, Enum.Font.GothamMedium
        b.TextColor3 = C.dim
        b.TextXAlignment = Enum.TextXAlignment.Left
        b.BorderSizePixel = 0
        b.Parent = side
        round(b, 8)
        tabButtons[name] = b
        local page = Instance.new("ScrollingFrame")
        page.Position, page.Size = UDim2.fromOffset(166, 0), UDim2.new(1, -176, 1, -12)
        page.BackgroundTransparency = 1
        page.BorderSizePixel = 0
        page.ScrollBarThickness = 3
        page.CanvasSize = UDim2.new()
        page.AutomaticCanvasSize = Enum.AutomaticSize.Y
        page.Visible = false
        page.Parent = body
        local l = Instance.new("UIListLayout")
        l.Padding = UDim.new(0, 8)
        l.Parent = page
        pad(page, 0, 0, 8, 6)
        pages[name] = page
        b.MouseButton1Click:Connect(function() showTab(name) end)
        return page
    end

    -- building blocks (same look as the hub this is modelled on)
    local function section(page, text)
        local l = label(page, text, 20, C.text, Enum.Font.GothamBold)
        l.Size = UDim2.new(1, 0, 0, 30)
    end
    local function card(page)
        local f = Instance.new("Frame")
        f.Size = UDim2.new(1, 0, 0, 0)
        f.AutomaticSize = Enum.AutomaticSize.Y
        f.BackgroundColor3 = C.card
        f.BorderSizePixel = 0
        f.Parent = page
        round(f, 10)
        local l = Instance.new("UIListLayout")
        l.SortOrder = Enum.SortOrder.LayoutOrder
        l.Parent = f
        return f
    end
    local order = 0
    local function row(cardF, title, desc)
        order = order + 1
        local n = #cardF:GetChildren() - 1
        if n > 0 then
            local d = Instance.new("Frame")
            d.Size = UDim2.new(1, -24, 0, 1)
            d.Position = UDim2.fromOffset(12, 0)
            d.BackgroundColor3 = C.line
            d.BorderSizePixel = 0
            d.LayoutOrder = order * 2 - 1
            d.Parent = cardF
        end
        local f = Instance.new("Frame")
        f.Size = UDim2.new(1, 0, 0, (desc and desc ~= "") and 58 or 44)
        f.BackgroundTransparency = 1
        f.LayoutOrder = order * 2
        f.Parent = cardF
        local tl = label(f, title, 14, C.text, Enum.Font.GothamMedium)
        tl.Position, tl.Size = UDim2.fromOffset(14, (desc and desc ~= "") and 8 or 0), UDim2.new(0.58, -14, 0, (desc and desc ~= "") and 20 or 44)
        tl.TextWrapped = false
        tl.TextYAlignment = Enum.TextYAlignment.Center
        local dl
        if desc and desc ~= "" then
            dl = label(f, desc, 12, C.dim)
            dl.Position, dl.Size = UDim2.fromOffset(14, 28), UDim2.new(0.58, -14, 0, 26)
            dl.TextYAlignment = Enum.TextYAlignment.Top
        end
        return f, tl, dl
    end
    local function toggle(cardF, title, desc, get, set)
        local f = row(cardF, title, desc)
        local sw = Instance.new("TextButton")
        sw.Size, sw.Position = UDim2.fromOffset(46, 24), UDim2.new(1, -60, 0.5, -12)
        sw.Text, sw.BorderSizePixel = "", 0
        sw.Parent = f
        round(sw, 12)
        local dot = Instance.new("Frame")
        dot.Size = UDim2.fromOffset(18, 18)
        dot.BackgroundColor3 = Color3.new(1, 1, 1)
        dot.BorderSizePixel = 0
        dot.Parent = sw
        round(dot, 9)
        local function paint()
            local on = get() and true or false
            sw.BackgroundColor3 = on and C.accent or C.off
            dot.Position = UDim2.fromOffset(on and 25 or 3, 3)
        end
        sw.MouseButton1Click:Connect(function() set(not get()) paint() end)
        paint()
        loop("toggle", 0.5, paint)
    end
    local function configToggle(cardF, title, desc, key)
        toggle(cardF, title, desc, function() return CONFIG[key] end, function(v) CONFIG[key] = v saveSettings() end)
    end
    local function field(f, width)
        local box = Instance.new("TextBox")
        box.Size, box.Position = UDim2.fromOffset(width or 150, 28), UDim2.new(1, -(width or 150) - 14, 0.5, -14)
        box.BackgroundColor3 = C.field
        box.TextColor3, box.PlaceholderColor3 = C.text, C.dim
        box.Font, box.TextSize = Enum.Font.Gotham, 13
        box.ClearTextOnFocus = false
        box.BorderSizePixel = 0
        box.Parent = f
        round(box, 8)
        return box
    end
    local function input(cardF, title, desc, placeholder, get, set)
        local f = row(cardF, title, desc)
        local box = field(f)
        box.PlaceholderText = placeholder or ""
        box.Text = get()
        box.FocusLost:Connect(function() set(box.Text) box.Text = get() end)
        return box
    end
    local function dropdown(cardF, title, desc, options, get, set)
        local f = row(cardF, title, desc)
        local b = Instance.new("TextButton")
        b.Size, b.Position = UDim2.fromOffset(150, 28), UDim2.new(1, -164, 0.5, -14)
        b.BackgroundColor3 = C.field
        b.TextColor3, b.Font, b.TextSize = C.text, Enum.Font.Gotham, 13
        b.TextXAlignment = Enum.TextXAlignment.Left
        b.BorderSizePixel = 0
        b.Parent = f
        round(b, 8)
        pad(b, 10, 0, 22, 0)
        local arrow = label(b, "v", 12, C.dim)
        arrow.Position, arrow.Size = UDim2.new(1, -2, 0, 0), UDim2.new(0, 14, 1, 0)
        local function list() return type(options) == "function" and options() or options end
        local function paint()
            local cur = get()
            b.Text = tostring(cur)
            for _, o in ipairs(list()) do if o.value == cur then b.Text = o.label end end
        end
        b.MouseButton1Click:Connect(function()
            openList(b, list(), get(), function(v) set(v) paint() end)
        end)
        paint()
        loop("dropdown", 1, paint)
    end
    local function actionRow(cardF, title, desc, text, fn)
        local f = row(cardF, title, desc)
        local b = Instance.new("TextButton")
        b.Size, b.Position = UDim2.fromOffset(110, 28), UDim2.new(1, -124, 0.5, -14)
        b.BackgroundColor3 = C.field
        b.Text, b.TextColor3, b.TextSize, b.Font = text, C.text, 13, Enum.Font.GothamMedium
        b.BorderSizePixel = 0
        b.Parent = f
        round(b, 8)
        b.MouseButton1Click:Connect(function() fn(b) end)
        return b
    end
    -- a row whose title and description are filled in live
    local function liveRow(cardF, getTitle, getDesc)
        local f, tl, dl = row(cardF, "-", getDesc and "-" or nil)
        tl.Size = UDim2.new(1, -28, 0, getDesc and 20 or 44)
        if dl then dl.Size = UDim2.new(1, -28, 0, 26) end
        loop("liveRow", 0.5, function()
            tl.Text = getTitle()
            if dl then dl.Text = getDesc() end
        end)
    end

    local function numList(n, prefix)
        local out = {}
        for i = 1, n do table.insert(out, { label = prefix .. i, value = i }) end
        return out
    end

    ---------------- Lobby
    local lobby = addTab("Lobby")
    section(lobby, "Play")
    local c = card(lobby)
    dropdown(c, "Mode", nil, { { label = "Game 1", value = "1" }, { label = "Game 2", value = "2" }, { label = "Endless", value = "99" } },
        function() return tostring(CONFIG.Game) end, function(v) CONFIG.Game = v saveSettings() end)
    dropdown(c, "Night", nil, numList(6, "Night "),
        function() return CONFIG.Night end, function(v) CONFIG.Night = v saveSettings() end)
    dropdown(c, "Difficulty", nil, { { label = "Easy", value = 1 }, { label = "Medium", value = 2 }, { label = "Hard", value = 3 },
        { label = "Impossible", value = 4 }, { label = "Nightmare", value = 5 } },
        function() return CONFIG.Difficulty end, function(v) CONFIG.Difficulty = v saveSettings() end)
    configToggle(c, "Auto Pick Mode", "Votes for the night above when the select screen is open.", "AutoVote")

    ---------------- Match
    local match = addTab("Match")
    section(match, "Speed")
    c = card(match)
    configToggle(c, "Auto Set Speed", "Needs the in-game 1.5x unlock.", "AutoSpeed")
    dropdown(c, "Speed", nil, { { label = "1x", value = 1 }, { label = "1.5x", value = 1.5 } },
        function() return CONFIG.Speed end, function(v) CONFIG.Speed = v saveSettings() end)
    section(match, "Auto Sell")
    c = card(match)
    configToggle(c, "Auto Sell All Units On Wave", "Sells all your towers on the waves below.", "AutoSell")
    input(c, "Sell All Waves", nil, "10, 15, 20", function() return CONFIG.SellWaves end,
        function(v) CONFIG.SellWaves = v saveSettings() end)
    section(match, "Match End")
    c = card(match)
    configToggle(c, "Auto Replay", "Presses Play Again on the end screen.", "AutoReplay")

    ---------------- Macros
    local macros = addTab("Macros")
    section(macros, "Macro State")
    c = card(macros)
    liveRow(c, function() return "State: " .. B.state() end, function() return statusText end)
    liveRow(c, function() return "Live match" end,
        function() return "Wave " .. B.wave() .. " | " .. tostring(CONFIG.PlaybackMode) .. " | Cash: " .. B.money() end)
    liveRow(c, function()
        local n = B.isRecording() and B.steps() or (function() local m = B.loadMacro() return m and #m or 0 end)()
        return "Recorded actions: " .. n
    end, function() return "Macro: " .. currentMacro() end)
    local newName = ""
    input(c, "Create Macro", nil, "Macro name", function() return newName end, function(v) newName = v end)
    actionRow(c, "Create New Macro", nil, "Create", function(b)
        local name = newName:match("^%s*(.-)%s*$")
        name = name:gsub("[^%w%s_%-]", "")
        if name == "" then b.Text = "Enter a name" task.delay(1.5, function() b.Text = "Create" end) return end
        CONFIG.MacroName = name
        if canFiles then
            ensureFolder()
            pcall(writefile, CONFIG.Folder .. "/" .. name .. ".json", HttpService:JSONEncode({ name = name, actions = {} }))
        end
        newName = ""
        saveSettings()
        b.Text = "Created"
        task.delay(1.5, function() b.Text = "Create" end)
    end)
    dropdown(c, "Select Macro", nil, function()
        local out = {}
        for _, n in ipairs(macroFiles()) do table.insert(out, { label = n, value = n }) end
        return out
    end, currentMacro, function(v) CONFIG.MacroName = v saveSettings() end)
    actionRow(c, "Delete Selected Macro", nil, "Delete", function(b)
        if type(delfile) == "function" and canFiles and isfile(CONFIG.Folder .. "/" .. currentMacro() .. ".json") then
            pcall(delfile, CONFIG.Folder .. "/" .. currentMacro() .. ".json")
        end
        CONFIG.MacroName = ""
        saveSettings()
    end)
    dropdown(c, "Playback Mode", nil, { { label = "Hybrid", value = "Hybrid" }, { label = "Time", value = "Time" }, { label = "Money", value = "Money" } },
        function() return CONFIG.PlaybackMode end, function(v) CONFIG.PlaybackMode = v saveSettings() end)
    toggle(c, "Record", "Saves over the selected macro when you turn it off.", function() return B.isRecording() end,
        function(v) if v ~= B.isRecording() then B.toggleRecord() end end)
    configToggle(c, "Auto Playback Every Match", nil, "AutoPlay")
    actionRow(c, "Play Macro Now", "Starts the selected macro in the current match.", "Play", function() B.playNow() end)

    ---------------- Macro sharing
    section(macros, "Share Macros")
    c = card(macros)

    local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local B64LOOK = {}
    for i = 1, 64 do B64LOOK[B64:byte(i)] = i - 1 end
    local function b64encode(data)
        local out = {}
        for i = 1, #data, 3 do
            local a, b, c3 = data:byte(i, i + 2)
            local n = a * 65536 + (b or 0) * 256 + (c3 or 0)
            local x1, x2, x3, x4 = math.floor(n / 262144) % 64, math.floor(n / 4096) % 64, math.floor(n / 64) % 64, n % 64
            out[#out + 1] = B64:sub(x1 + 1, x1 + 1) .. B64:sub(x2 + 1, x2 + 1)
                .. (b and B64:sub(x3 + 1, x3 + 1) or "=") .. (c3 and B64:sub(x4 + 1, x4 + 1) or "=")
        end
        return table.concat(out)
    end
    local function b64decode(text)
        text = (text:gsub("[^%w%+/=]", ""))
        local out = {}
        for i = 1, #text, 4 do
            local a, b, c3, d = text:byte(i, i + 3)
            local n1, n2 = B64LOOK[a], B64LOOK[b or 0]
            if not n1 or not n2 then return nil end
            local n3 = (c3 and c3 ~= 61) and B64LOOK[c3] or nil
            local n4 = (d and d ~= 61) and B64LOOK[d] or nil
            local n = n1 * 262144 + n2 * 4096 + (n3 or 0) * 64 + (n4 or 0)
            out[#out + 1] = string.char(math.floor(n / 65536) % 256)
            if n3 then out[#out + 1] = string.char(math.floor(n / 256) % 256) end
            if n4 then out[#out + 1] = string.char(n % 256) end
        end
        return table.concat(out)
    end

    local KINDS = { Place = true, Upgrade = true, Sell = true, Target = true }
    local function validAction(a)
        if type(a) ~= "table" or not KINDS[a.k] or type(a.n) ~= "string" then return false end
        if a.p ~= nil then
            if type(a.p) ~= "table" then return false end
            for i = 1, 3 do if type(a.p[i]) ~= "number" then return false end end
        end
        if a.raw ~= nil then
            if type(a.raw) ~= "table" or #a.raw > 12 then return false end
            for _, v in ipairs(a.raw) do if type(v) ~= "number" then return false end end
        end
        return true
    end

    -- turns a share code (or plain macro text) into a saved macro; returns ok, name or message, step count
    local function importMacroText(text, fallbackName)
        if not canFiles then return false, "Executor cannot save files" end
        text = tostring(text or ""):match("^%s*(.-)%s*$")
        local json
        local body = text:match("^LONTONG1:(.+)$")
        if body then json = b64decode(body) elseif text:sub(1, 1) == "{" then json = text end
        if not json then return false, "Not a share code" end
        local ok, data = pcall(function() return HttpService:JSONDecode(json) end)
        if not ok or type(data) ~= "table" or type(data.actions) ~= "table" then return false, "Not a macro" end
        local count = #data.actions
        if count == 0 then return false, "Macro is empty" end
        if count > 5000 then return false, "Macro too big" end
        for _, a in ipairs(data.actions) do
            if not validAction(a) then return false, "Unknown action" end
        end
        local name = tostring(data.name or fallbackName or "Imported"):gsub("[^%w%s_%-]", ""):match("^%s*(.-)%s*$")
        if name == "" then name = "Imported" end
        ensureFolder()
        local base, n = name, 2
        while isfile(CONFIG.Folder .. "/" .. name .. ".json") do
            name = base .. " " .. n
            n = n + 1
        end
        data.name = name
        local wrote = pcall(writefile, CONFIG.Folder .. "/" .. name .. ".json", HttpService:JSONEncode(data))
        if not wrote then return false, "Could not save" end
        CONFIG.MacroName = name
        saveSettings()
        return true, name, count
    end

    local function flash(b, text, back)
        b.Text = text
        task.delay(2, function() b.Text = back end)
    end
    local function importResult(b, back, ok, a, count)
        flash(b, ok and ("Imported " .. count) or tostring(a), back)
        if ok then note("imported macro '" .. a .. "' (" .. count .. " steps)") end
    end

    actionRow(c, "Copy Share Code", "Copies the selected macro as one text code you can send to anyone.", "Copy", function(b)
        local path = CONFIG.Folder .. "/" .. currentMacro() .. ".json"
        if not canFiles or not isfile(path) then flash(b, "No macro", "Copy") return end
        local ok, text = pcall(readfile, path)
        if not ok or text == "" then flash(b, "Failed", "Copy") return end
        local code = "LONTONG1:" .. b64encode(text)
        if type(setclipboard) == "function" then
            pcall(setclipboard, code)
            flash(b, "Copied", "Copy")
        else
            pcall(writefile, CONFIG.Folder .. "/share_code.txt", code)
            flash(b, "Saved file", "Copy")
        end
        note("share code made (" .. #code .. " characters)")
    end)
    actionRow(c, "Save Share Code To File", "Writes the code to " .. CONFIG.Folder .. "/share_code.txt (for very long macros).", "Save", function(b)
        local path = CONFIG.Folder .. "/" .. currentMacro() .. ".json"
        if not canFiles or not isfile(path) then flash(b, "No macro", "Save") return end
        local ok, text = pcall(readfile, path)
        if ok and pcall(writefile, CONFIG.Folder .. "/share_code.txt", "LONTONG1:" .. b64encode(text)) then
            flash(b, "Saved", "Save")
        else
            flash(b, "Failed", "Save")
        end
    end)

    local pasted = ""
    input(c, "Import Share Code", "Paste a code here, then press Import.", "Paste code", function() return pasted end, function(v) pasted = v end)
    actionRow(c, "Import From Pasted Code", nil, "Import", function(b)
        local ok, a, count = importMacroText(pasted)
        if ok then pasted = "" end
        importResult(b, "Import", ok, a, count)
    end)

    local linkText = ""
    input(c, "Import From Link", "A raw link (GitHub, Pastebin raw) to a share code.", "https://...", function() return linkText end, function(v) linkText = v end)
    actionRow(c, "Import From Link", nil, "Import", function(b)
        local url = linkText:match("^%s*(.-)%s*$")
        if not url:match("^https?://") then flash(b, "Enter a link", "Import") return end
        b.Text = "Loading..."
        local okGet, body = pcall(function() return game:HttpGet(url) end)
        if not okGet then flash(b, "Download failed", "Import") return end
        local ok, a, count = importMacroText(body)
        if ok then linkText = "" end
        importResult(b, "Import", ok, a, count)
    end)

    actionRow(c, "Import From File", "Put a share code in " .. CONFIG.Folder .. "/import.txt, then press Import.", "Import", function(b)
        local path = CONFIG.Folder .. "/import.txt"
        if not canFiles or not isfile(path) then flash(b, "No import.txt", "Import") return end
        local okRead, body = pcall(readfile, path)
        if not okRead then flash(b, "Read failed", "Import") return end
        local ok, a, count = importMacroText(body)
        importResult(b, "Import", ok, a, count)
    end)

    ---------------- Misc
    local misc = addTab("Misc")
    section(misc, "Automation")
    c = card(misc)
    toggle(c, "Auto Execute", "Automatically reload the hub after teleporting.", function() return CONFIG.AutoExecute end,
        function(v)
            CONFIG.AutoExecute = v
            saveSettings()
            if not v and type(clear_teleport_queue) == "function" then pcall(clear_teleport_queue) end
        end)
    configToggle(c, "Minimize On Rejoin", "Starts the window minimized at the top after a teleport or rejoin.", "AutoMinimize")
    configToggle(c, "Auto Claim Playtime Gifts", "Claims each playtime gift as soon as its timer is done.", "AutoGifts")
    configToggle(c, "Auto Claim Battlepass", "Claims every free reward you have reached.", "AutoPass")
    liveRow(c, function() return "Auto execute file: " .. (B.restartReady() and "found" or "missing") end,
        function() return B.restartReady() and (CONFIG.LoaderURL ~= "" and "Reloads from the hosted link" or CONFIG.ScriptFile) or ("Save this script as " .. CONFIG.ScriptFile .. " in your workspace") end)
    section(misc, "Performance")
    c = card(misc)
    configToggle(c, "FPS Boost", "Removes effects, textures and shadows. Applies the next time the hub loads.", "FPSBoost")
    section(misc, "Anti-AFK")
    c = card(misc)
    configToggle(c, "Anti-AFK", "Applies the next time the hub loads.", "AntiAFK")
    configToggle(c, "Move Around", "Walks a few steps and jumps so the game's idle check does not send you to the lobby.", "MoveAround")
    dropdown(c, "Move Every", nil, { { label = "30 seconds", value = 30 }, { label = "1 minute", value = 60 },
        { label = "2 minutes", value = 120 }, { label = "5 minutes", value = 300 } },
        function() return CONFIG.MoveEvery end, function(v) CONFIG.MoveEvery = v saveSettings() end)
    local function stats()
        local fc = env.FarmCore
        if not fc then return nil end
        local ok, time, games, rejoins = pcall(fc.Stats)
        if not ok then return nil end
        return time, games, rejoins
    end
    liveRow(c, function()
        local time = stats()
        if not time then return "Farming time: --" end
        local s = math.floor(time)
        return string.format("Farming time: %02d:%02d:%02d", math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60)
    end, function()
        local time, games, rejoins = stats()
        if not time then return "FarmCore is still loading" end
        local avg = games > 0 and string.format("%d min", math.floor(time / games / 60)) or "--"
        return "Games: " .. games .. " (avg " .. avg .. ") | Rejoins: " .. rejoins
    end)
    local armedAt = 0
    actionRow(c, "Reset Session", "Click twice to confirm.", "Reset", function(b)
        if os.clock() - armedAt < 3 then
            armedAt = 0
            if env.FarmCore then env.FarmCore.Reset() end
            b.Text = "Reset"
        else
            armedAt = os.clock()
            b.Text = "Click again"
            task.delay(3, function() if os.clock() - armedAt >= 3 then b.Text = "Reset" end end)
        end
    end)
    section(misc, "Debug")
    c = card(misc)
    liveRow(c, function() return "Last events" end, function()
        return logLines[#logLines - 1] and (logLines[#logLines - 1] .. "  |  " .. logLines[#logLines]) or (logLines[#logLines] or "")
    end)
    actionRow(c, "Copy Debug Log", "Copies the recent log to your clipboard.", "Copy", function(b)
        local text = table.concat(logLines, "\n")
        if type(setclipboard) == "function" then pcall(setclipboard, text) end
        if canFiles then ensureFolder() pcall(writefile, CONFIG.Folder .. "/debug_log.txt", text) end
        b.Text = "Copied"
        task.delay(1.5, function() b.Text = "Copy" end)
    end)

    ---------------- Info
    local infoPage = addTab("Info")
    section(infoPage, "How to use")
    c = card(infoPage)
    liveRow(c, function() return "1. Create a macro" end, function() return "Macros tab: type a name, press Create." end)
    liveRow(c, function() return "2. Record" end, function() return "Turn Record on at the start of a match, play normally, turn it off." end)
    liveRow(c, function() return "3. Play" end, function() return "Turn on Auto Playback Every Match, or press Play Macro Now." end)
    liveRow(c, function() return "Note" end, function() return "Untested software. Macros and executors can get an account banned." end)

    showTab("Lobby")
    -- after a rejoin the window starts minimized, tucked at the top, so it does not cover the game
    if env.FNTD_REJOINED and CONFIG.AutoMinimize then
        body.Visible = false
        win.Size = UDim2.fromOffset(WIN_W, 52)
        win.Position = UDim2.new(0.5, -WIN_W / 2, 0, 8)
    end
    loop("windowAlive", 1, function() if not gui.Parent then env.FNTD_RUN = -1 end end)
end

-------------------------------------------------- FARM CORE (anti-AFK, farming time + games counter, optimizer)
task.spawn(function()
 local okFarm, errFarm = pcall(function()
local FARM = {
    -- anti-AFK
    AntiAFK      = CONFIG.AntiAFK ~= false,
    NudgeEvery   = 600,        -- seconds between scheduled nudges (Roblox kicks at 20 min)

    -- session tracker
    Session      = true,
    ResumeWithin = 30 * 60,    -- rejoin within this many seconds and the session continues
    HUD          = false,      -- stats are in the window (Misc tab)       -- small stats box in the corner

    -- auto optimizer
    Optimize     = CONFIG.FPSBoost ~= false,
    LowQuality   = true,       -- lowest render quality and mesh detail
    NoEffects    = true,       -- particles, trails, beams, fire, smoke, sparkles, lights
    NoTextures   = true,       -- decals, textures, surface maps, plain materials
    NoShadows    = true,       -- no shadows anywhere
    NoPostFX     = true,       -- bloom, blur, color, sun rays, depth of field, atmosphere, clouds
    MuteSound    = true,       -- sounds in the game world set to silent
    HideCoreGui  = true,       -- hides Roblox's chat, player list and backpack
    FPSCap       = 30,         -- 0 = leave alone
    Disable3D    = false,      -- true = stop drawing the 3D world (saves the most)
    CleanMemory  = true,       -- clears script memory every 5 minutes

    -- scripts to start again automatically after a teleport or rejoin
    -- (only files that exist in your executor's workspace folder are used)
    ReloadFiles  = {},   -- this script restarts itself already

    Log          = true,
}

-- How a finished game is detected (Ultimate Toilet Defense: the end screen appears).
-- For another game, change this function. It must return true while the game is over.
local function gameIsOver(player)
    local playerGui = player:FindFirstChild("PlayerGui")
    local completed = playerGui and playerGui:FindFirstChild("Completed")
    local again = completed and completed:FindFirstChild("PlayAgain")
    return again ~= nil and again.Visible == true
end

-------------------------------------------------- START UP

if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer
while not player do
    task.wait(0.5)
    player = Players.LocalPlayer
end

-- Only the newest copy of this script keeps running
local env = (type(getgenv) == "function" and getgenv()) or _G
env.FNTD_FARM_RUN = (env.FNTD_FARM_RUN or 0) + 1
local myRun = env.FNTD_FARM_RUN
local function alive() return env.FNTD_FARM_RUN == myRun end

local lastNote = ""
local function note(text)
    if FARM.Log and text ~= lastNote then
        lastNote = text
        print("[FarmCore] " .. text)
    end
end

-- Runs a loop body forever, and keeps going if it errors
local function loop(label, delay, body)
    task.spawn(function()
        local failed = false
        while alive() do
            local ok, err = pcall(body)
            if not ok and not failed then
                failed = true
                warn("[FarmCore] " .. label .. " error: " .. tostring(err))
            elseif ok then
                failed = false
            end
            task.wait(delay)
        end
    end)
end

local function hms(seconds)
    seconds = math.max(0, math.floor(seconds))
    return string.format("%02d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
end

-------------------------------------------------- start again after a rejoin

if type(queue_on_teleport) == "function" and type(isfile) == "function" then
    local lines = {}
    for _, file in ipairs(FARM.ReloadFiles) do
        if isfile(file) then
            table.insert(lines, 'loadstring(readfile("' .. file .. '"))()')
        end
    end
    if #lines > 0 then pcall(queue_on_teleport, table.concat(lines, "\n")) end
end

-------------------------------------------------- session tracker

local FILE = "farm_session_" .. player.UserId .. ".json"
local canSave = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"

local session = { elapsed = 0, games = 0, rejoins = 0, started = os.time() }
local loadedAt = os.clock()
local nudges = 0

local function farmingTime() return session.elapsed + (os.clock() - loadedAt) end

local function save()
    if not (FARM.Session and canSave) then return end
    pcall(writefile, FILE, HttpService:JSONEncode({
        elapsed = farmingTime(), games = session.games, rejoins = session.rejoins,
        started = session.started, lastSeen = os.time(),
    }))
end

if FARM.Session then
    if not canSave then
        warn("[FarmCore] Your executor can't save files, so the session restarts on every rejoin")
    elseif isfile(FILE) then
        local ok, data = pcall(function() return HttpService:JSONDecode(readfile(FILE)) end)
        if ok and type(data) == "table" and type(data.lastSeen) == "number"
            and os.time() - data.lastSeen <= FARM.ResumeWithin then
            session.elapsed = tonumber(data.elapsed) or 0
            session.games = tonumber(data.games) or 0
            session.rejoins = (tonumber(data.rejoins) or 0) + 1
            session.started = tonumber(data.started) or session.started
            note("Resumed session: " .. hms(session.elapsed) .. ", " .. session.games .. " games, rejoin #" .. session.rejoins)
        else
            note("Started a new session")
        end
    else
        note("Started a new session")
    end
    save()

    loop("Save", 5, save)
    pcall(function() player.OnTeleport:Connect(function() if alive() then save() end end) end)

    local lastGameClock = -1000
    local wasOver = false
    loop("Game counter", 0.5, function()
        local over = gameIsOver(player)
        -- counted once when the game ends, not while the end screen stays up
        if over and not wasOver and os.clock() - lastGameClock > 10 then
            lastGameClock = os.clock()
            session.games = session.games + 1
            save()
            note("Game finished. Total games: " .. session.games)
        end
        wasOver = over
    end)
end

-- Other scripts can use these
env.FarmCore = {
    GameDone = function() session.games = session.games + 1 save() end,
    Stats = function() return farmingTime(), session.games, session.rejoins end,
    Reset = function()
        session.elapsed, session.games, session.rejoins, session.started = 0, 0, 0, os.time()
        loadedAt = os.clock()
        save()
    end,
}

-------------------------------------------------- stats box

if FARM.HUD then
    local parent
    if type(gethui) == "function" then parent = gethui() else parent = player:WaitForChild("PlayerGui") end
    local old = parent:FindFirstChild("FarmCoreHUD")
    if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "FarmCoreHUD"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 998
    gui.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.fromOffset(210, 84)
    label.Position = UDim2.fromOffset(10, 10)
    label.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
    label.BackgroundTransparency = 0.15
    label.BorderSizePixel = 0
    label.TextColor3 = Color3.new(1, 1, 1)
    label.Font = Enum.Font.Code
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextYAlignment = Enum.TextYAlignment.Top
    label.Active = true
    label.Draggable = true
    label.Parent = gui

    local resetBtn = Instance.new("TextButton")
    resetBtn.Size = UDim2.fromOffset(70, 18)
    resetBtn.Position = UDim2.new(1, -76, 1, -22)
    resetBtn.BackgroundColor3 = Color3.fromRGB(70, 40, 40)
    resetBtn.TextColor3 = Color3.new(1, 1, 1)
    resetBtn.Font = Enum.Font.Code
    resetBtn.TextSize = 12
    resetBtn.Text = "Reset session"
    resetBtn.BorderSizePixel = 0
    resetBtn.Parent = label
    local armed = 0
    resetBtn.MouseButton1Click:Connect(function()
        if os.clock() - armed < 3 then
            armed = 0
            resetBtn.Text = "Reset session"
            nudges = 0
            if env.FarmCore then env.FarmCore.Reset() end
        else
            armed = os.clock()
            resetBtn.Text = "Click again"
            task.delay(3, function() if armed ~= 0 and os.clock() - armed >= 3 then resetBtn.Text = "Reset session" end end)
        end
    end)

    loop("Stats box", 1, function()
        local time, games = farmingTime(), session.games
        local average = games > 0 and (hms(time / games):sub(4)) or "--:--"
        label.Text = string.format(" Farming  %s\n Games    %d  (avg %s)\n Rejoins  %d  Nudges %d",
            hms(time), games, average, session.rejoins, nudges)
        if not alive() then gui:Destroy() end
    end)
end

-------------------------------------------------- anti-AFK

if FARM.AntiAFK then
    local ok, VirtualUser = pcall(game.GetService, game, "VirtualUser")
    if not ok then VirtualUser = nil end
    local lastNudge = os.clock()

    local function nudge(reason)
        local done = false
        if VirtualUser then
            done = pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end)
        end
        -- only if VirtualUser is blocked: a tiny mouse move
        if not done and type(mousemoverel) == "function" then
            pcall(mousemoverel, 3, 0)
            pcall(mousemoverel, -3, 0)
            done = true
        end
        nudges = nudges + 1
        lastNudge = os.clock()
        note("Anti-AFK nudge #" .. nudges .. " (" .. reason .. ")" .. (done and "" or ", no way to nudge"))
    end

    pcall(function()
        player.Idled:Connect(function()
            if alive() then nudge("idle warning") end
        end)
    end)

    loop("Anti-AFK", 5, function()
        if os.clock() - lastNudge >= FARM.NudgeEvery then nudge("scheduled") end
    end)
end

-------------------------------------------------- move around
-- The game sends idle players back to the lobby, and a mouse nudge is not always enough.
-- A short walk and a jump counts as real activity. It stays within a few studs of where you stand.

do
    local lastMove = os.clock()

    local function moveAround()
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not (humanoid and root) or humanoid.Health <= 0 or humanoid.Sit then return false end
        local home = root.Position
        local angle = math.random() * math.pi * 2
        humanoid:MoveTo(home + Vector3.new(math.cos(angle) * 4, 0, math.sin(angle) * 4))
        humanoid.Jump = true
        task.wait(1.5)
        humanoid:MoveTo(home)
        task.wait(1.5)
        return true
    end

    loop("Move around", 5, function()
        if CONFIG.MoveAround == false then return end
        if os.clock() - lastMove >= (tonumber(CONFIG.MoveEvery) or 60) then
            lastMove = os.clock()
            if moveAround() then
                nudges = nudges + 1
                note("Moved around (activity #" .. nudges .. ")")
            end
        end
    end)
end

-------------------------------------------------- auto optimizer

if FARM.Optimize then
    local EFFECTS = { ParticleEmitter = true, Trail = true, Beam = true, Smoke = true, Fire = true, Sparkles = true,
        PointLight = true, SpotLight = true, SurfaceLight = true }
    local POST = { BloomEffect = true, BlurEffect = true, ColorCorrectionEffect = true,
        DepthOfFieldEffect = true, SunRaysEffect = true }

    -- things in the 3D world
    local function optimizeWorld(item)
        pcall(function()
            local class = item.ClassName
            if FARM.NoEffects and EFFECTS[class] then
                item.Enabled = false
            elseif FARM.NoTextures and (class == "Decal" or class == "Texture") then
                item.Transparency = 1
            elseif FARM.NoTextures and class == "SurfaceAppearance" then
                item.ColorMap, item.NormalMap, item.MetalnessMap, item.RoughnessMap = "", "", "", ""
            elseif FARM.MuteSound and class == "Sound" then
                item.Volume = 0
            elseif (FARM.NoTextures or FARM.NoShadows) and class ~= "Terrain" and item:IsA("BasePart") then
                if FARM.NoTextures then
                    item.Material = Enum.Material.SmoothPlastic
                    item.Reflectance = 0
                    if class == "MeshPart" then item.TextureID = "" end
                end
                if FARM.NoShadows then item.CastShadow = false end
            end
        end)
    end

    -- lighting and camera effects
    local function optimizePost(item)
        pcall(function()
            local class = item.ClassName
            if not FARM.NoPostFX then return end
            if POST[class] or class == "Clouds" then
                item.Enabled = false
            elseif class == "Atmosphere" then
                item.Density = 0
                item.Haze = 0
            end
        end)
    end

    if FARM.LowQuality then
        pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
        pcall(function() settings().Rendering.MeshPartDetailLevel = Enum.MeshPartDetailLevel.Level01 end)
    end

    if FARM.NoShadows then
        pcall(function() Lighting.GlobalShadows = false end)
        pcall(function() Lighting.ShadowSoftness = 0 end)
    end
    if FARM.NoPostFX then
        pcall(function() Lighting.FogEnd = 9e9 end)
        pcall(function() Lighting.EnvironmentDiffuseScale = 0 end)
        pcall(function() Lighting.EnvironmentSpecularScale = 0 end)
        pcall(function()
            local terrain = workspace.Terrain
            terrain.WaterWaveSize, terrain.WaterWaveSpeed, terrain.WaterReflectance = 0, 0, 0
        end)
    end

    if type(setfpscap) == "function" and FARM.FPSCap > 0 then
        pcall(setfpscap, FARM.FPSCap)
    end

    -- new things that appear later (enemies, attacks, waves) get the same treatment
    workspace.DescendantAdded:Connect(function(item)
        if alive() then optimizeWorld(item) end
    end)
    Lighting.DescendantAdded:Connect(function(item)
        if alive() then optimizePost(item) end
    end)

    -- everything that already exists, in small steps so the game doesn't freeze
    task.spawn(function()
        local count = 0
        local function step() count = count + 1 if count % 300 == 0 then task.wait() end end

        for _, item in ipairs(Lighting:GetDescendants()) do optimizePost(item) step() end
        if workspace.CurrentCamera then
            for _, item in ipairs(workspace.CurrentCamera:GetDescendants()) do optimizePost(item) step() end
        end
        pcall(function()
            for _, item in ipairs(workspace.Terrain:GetChildren()) do optimizePost(item) end
        end)
        if FARM.MuteSound then
            for _, item in ipairs(SoundService:GetDescendants()) do optimizeWorld(item) step() end
        end
        for _, item in ipairs(workspace:GetDescendants()) do
            if not alive() then return end
            optimizeWorld(item)
            step()
        end
        note("Optimizer finished the first pass")
    end)

    if FARM.HideCoreGui then
        loop("Hide core gui", 30, function()
            StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
        end)
    end

    if FARM.Disable3D then
        pcall(function() RunService:Set3dRenderingEnabled(false) end)
    end

    if FARM.CleanMemory then
        loop("Clean memory", 300, function() collectgarbage("collect") end)
    end
end

note("FarmCore running")

 end)
 if not okFarm then note("FarmCore error: " .. tostring(errFarm)) end
end)

-------------------------------------------------- lobby claims (gifts, battlepass): independent of the match logic
task.spawn(function()
    local ok, err = pcall(function()
        local Remotes = RS:WaitForChild("Remotes", 60)
        local function playerGui() return player:FindFirstChild("PlayerGui") end
-------------------------------------------------- auto claim playtime gifts
-- the server decides which gift is ready; gifts that are not ready yet or are already claimed are simply refused

local giftRemote = Remotes:WaitForChild("Misc", 30) and Remotes.Misc:FindFirstChild("FreeGift")
if not giftRemote then note("playtime gifts: the FreeGift remote was not found") end
-- the gift window's own "Claim" buttons are pressed too, so the game sends the right request itself
local function pressButton(b)
    pcall(function() if type(firesignal) == "function" then firesignal(b.MouseButton1Click) end end)
    pcall(function() if type(firesignal) == "function" then firesignal(b.Activated) end end)
    pcall(function()
        if type(getconnections) == "function" then
            for _, c in ipairs(getconnections(b.MouseButton1Click)) do c:Fire() end
            for _, c in ipairs(getconnections(b.Activated)) do c:Fire() end
        end
    end)
end
local function giftGuis()
    local out = {}
    local pg = playerGui()
    if not pg then return out end
    for _, g in ipairs(pg:GetChildren()) do
        if g:IsA("ScreenGui") then
            local n = string.lower(g.Name)
            local isGift = n:find("gift") ~= nil or n:find("playtime") ~= nil
            if not isGift then
                for _, d in ipairs(g:GetDescendants()) do
                    if d:IsA("TextLabel") and string.lower(d.Text or ""):find("playtime gifts", 1, true) then isGift = true break end
                end
            end
            if isGift then table.insert(out, g) end
        end
    end
    return out
end
local function claimGiftButtons()
    local pressed = 0
    for _, g in ipairs(giftGuis()) do
        for _, d in ipairs(g:GetDescendants()) do
            if d:IsA("TextLabel") or d:IsA("TextButton") then
                local text = string.lower((string.gsub(d.Text or "", "%s+", "")))
                if text == "claim" or text == "claim!" then
                    local btn = d:IsA("GuiButton") and d or d:FindFirstAncestorWhichIsA("GuiButton")
                        or (d.Parent and d.Parent:FindFirstChildWhichIsA("GuiButton"))
                    if btn then pressButton(btn) pressed = pressed + 1 end
                end
            end
        end
    end
    return pressed
end
local giftDebugged = false
local function describeGiftGui()
    for _, g in ipairs(giftGuis()) do
        local parts = {}
        for _, d in ipairs(g:GetDescendants()) do
            if (d:IsA("TextLabel") or d:IsA("TextButton")) and (d.Text or "") ~= "" and #parts < 14 then
                parts[#parts + 1] = d.Name .. "=" .. d.Text
            end
        end
        note("gift gui " .. g.Name .. ": " .. table.concat(parts, " | "))
    end
end
local giftWasOn, giftLast = false, 0
loop("gifts", 3, function()
    if not CONFIG.AutoGifts or not giftRemote then giftWasOn = false return end
    -- runs right away when switched on, then every 30 seconds
    if giftWasOn and os.clock() - giftLast < 30 then return end
    giftWasOn, giftLast = true, os.clock()
    if not giftDebugged then giftDebugged = true describeGiftGui() end
    local pressed = claimGiftButtons()
    for i = 1, 12 do
        giftRemote:FireServer(i)
        task.wait(0.3)
    end
    note("playtime gifts: pressed " .. pressed .. " claim buttons and tried gifts 1-12")
end)

-------------------------------------------------- auto claim battlepass (free "Normal" track)
-- levels you have not reached, or already claimed, are refused by the server

local passRemote = Remotes:FindFirstChild("SeasonPass") and Remotes.SeasonPass:FindFirstChild("Claim")
if not passRemote then note("battlepass: the Claim remote was not found") end
local passWasOn, passLast = false, 0
loop("pass", 3, function()
    if not CONFIG.AutoPass or not passRemote then passWasOn = false return end
    if passWasOn and os.clock() - passLast < 180 then return end
    passWasOn, passLast = true, os.clock()
    note("battlepass: trying to claim levels 1-" .. tostring(CONFIG.PassMaxLevel))
    for level = 1, math.max(1, math.floor(tonumber(CONFIG.PassMaxLevel) or 100)) do
        if not alive() or not CONFIG.AutoPass then return end
        passRemote:FireServer(tostring(level), "Normal")
        task.wait(0.12)
    end
end)

    end)
    if not ok then note("gift/battlepass error: " .. tostring(err)) end
end)

-------------------------------------------------- GAME LOGIC (starts after the window is up)
task.spawn(function()
 local okMain, errMain = pcall(function()
-------------------------------------------------- start again after a teleport

local function queueRestart()
    if type(queue_on_teleport) ~= "function" then return end
    if not CONFIG.AutoExecute then return end
    local check = 'if game.GameId ~= ' .. CONFIG.GameId .. ' then return end local ok, d = pcall(function() return game:GetService("HttpService"):JSONDecode(readfile("'
        .. CONFIG.Folder .. '/settings.json")) end) if ok and type(d) == "table" and d.AutoExecute == false then return end '
    if CONFIG.LoaderURL ~= "" then
        pcall(queue_on_teleport, check .. 'getgenv().FNTD_REJOINED = true loadstring(game:HttpGet("' .. CONFIG.LoaderURL .. '"))()')
        return
    end
    if type(isfile) ~= "function" or type(readfile) ~= "function" or not isfile(CONFIG.ScriptFile) then return end
    -- the queued code checks the saved setting again after the teleport, so switching Auto Execute off
    -- really stops the restart even if something was queued earlier
    pcall(queue_on_teleport, check .. 'getgenv().FNTD_REJOINED = true loadstring(readfile("' .. CONFIG.ScriptFile .. '"))()')
end
queueRestart()
player.OnTeleport:Connect(function() if alive() then queueRestart() end end)

-------------------------------------------------- game objects

local Remotes = RS:WaitForChild("Remotes", 30)
local R = {
    Summon = Remotes.Towers:WaitForChild("SummonTower", 10),
    Upgrade = Remotes.Towers:WaitForChild("Upgrade", 10),
    Sell = Remotes.Towers:WaitForChild("Sell", 10),
    Target = Remotes.Towers:WaitForChild("Target", 10),
    Vote = Remotes.Main:WaitForChild("Vote", 10),
    Speed = Remotes.Main:WaitForChild("Speed", 10),
    PlayAgain = Remotes.Main:WaitForChild("PlayAgain", 10),
    MapReady = Remotes.Misc:WaitForChild("MapReady", 10),
}
local Values = RS:WaitForChild("Values", 30)
local TowerConfig = require(RS:WaitForChild("Configs"):WaitForChild("Towers"))
local TowersFolder = workspace:WaitForChild("Towers", 30)

local function number(v) return tonumber(v) or 0 end
local function wave() return number(Values:FindFirstChild("Wave") and Values.Wave.Value) end
local function money()
    local m = player:FindFirstChild("Money")
    return m and number(m.Value) or 0
end

-- the game's own clock (it runs faster at 1.5x)
local function clockParts()
    local a = Values:GetAttribute("GameClock")
    if typeof(a) == "string" then
        local x, y, z = a:match("^([%d%.%-]+)|([%d%.%-]+)|([%d%.]+)$")
        x, y, z = tonumber(x), tonumber(y), tonumber(z)
        if x and y and z then return x, y, z end
    end
    return nil, nil, 1
end
local function gameNow()
    local x, y, z = clockParts()
    if not x then return workspace:GetServerTimeNow() end
    return y + (workspace:GetServerTimeNow() - x) * z
end
local function currentSpeed() local _, _, z = clockParts() return z end

local function playerGui() return player:FindFirstChild("PlayerGui") end
local function endScreenUp()
    local pg = playerGui()
    local completed = pg and pg:FindFirstChild("Completed")
    local again = completed and completed:FindFirstChild("PlayAgain")
    return again ~= nil and again.Visible == true
end

-------------------------------------------------- towers

local function isMine(model)
    local owner = model:GetAttribute("Owner")
    return owner == nil or owner == player.UserId
end

local function posOf(model)
    local ok, cf = pcall(function() return model:GetPivot() end)
    return ok and cf.Position or nil
end

local function myTowers()
    local list = {}
    for _, m in ipairs(TowersFolder:GetChildren()) do
        if m:IsA("Model") and isMine(m) then table.insert(list, m) end
    end
    return list
end

local function findTower(name, p, tol)
    local best, bestDist = nil, tol or 3
    for _, m in ipairs(myTowers()) do
        if m.Name == name then
            local mp = posOf(m)
            if mp then
                local d = (mp - Vector3.new(p[1], p[2], p[3])).Magnitude
                -- tower pivots sit a little above the placed point, so compare flat too
                local flat = (Vector3.new(mp.X, 0, mp.Z) - Vector3.new(p[1], 0, p[3])).Magnitude
                d = math.min(d, flat)
                if d < bestDist then best, bestDist = m, d end
            end
        end
    end
    return best
end

local function level(m) return number(m:GetAttribute("Upgrade")) end

local function placePrice(name)
    local c = TowerConfig[name]
    return c and tonumber(c.PlacePrice) or 0
end

local function upgradeCost(m)
    local c = TowerConfig[m.Name]
    local step = c and c.Upgrades and c.Upgrades[level(m) + 2]
    return step and tonumber(step.Price) or nil   -- nil = already at max level
end

local function waitFor(test, seconds)
    local untilT = os.clock() + seconds
    while os.clock() < untilT do
        if test() then return true end
        task.wait(0.1)
    end
    return test() and true or false
end

-------------------------------------------------- match state

local matchToken = 0
local matchRunning = false
local waveStart = gameNow()
local sellFired = false
local soldWaves = {}
local playing = false
local voted, votedAt = false, 0

Values:WaitForChild("Wave").Changed:Connect(function() waveStart = gameNow() end)

local function newMatch(reason)
    if matchRunning then return end
    matchRunning = true
    matchToken = matchToken + 1
    waveStart = gameNow()
    sellFired = false
    soldWaves = {}
    note("match started (" .. reason .. ")")
    env.FNTD_START(matchToken)
end

-------------------------------------------------- macro storage

local macro = { actions = {} }

-- a fixed point on the map, used to notice if the map sits somewhere else in a later match
local function mapAnchor()
    local map = workspace:FindFirstChild("Map")
    if not map then return nil end
    local spawn = map:FindFirstChild("Spawn")
    if spawn then
        local ok, cf = pcall(function() return spawn:GetPivot() end)
        if ok then return cf.Position end
    end
    local ok, cf = pcall(function() return map:GetPivot() end)
    return ok and cf.Position or nil
end
local recording = false

local function macroName()
    return currentMacro()
end
local function macroPath() return CONFIG.Folder .. "/" .. macroName() .. ".json" end


local function saveMacro()
    if not canFiles then note("this executor cannot save files") return end
    pcall(function() if type(makefolder) == "function" and not isfolder(CONFIG.Folder) then makefolder(CONFIG.Folder) end end)
    local ok, err = pcall(writefile, macroPath(), HttpService:JSONEncode({ name = macroName(), actions = macro.actions,
        mode = { game = tostring(CONFIG.Game), night = CONFIG.Night, difficulty = CONFIG.Difficulty },
        anchor = macro.anchor and { macro.anchor.X, macro.anchor.Y, macro.anchor.Z } or nil }))
    note(ok and ("saved " .. #macro.actions .. " steps to " .. macroPath()) or ("save failed: " .. tostring(err)))
end

local function loadMacro()
    if not canFiles or not isfile(macroPath()) then return nil end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(macroPath())) end)
    if ok and type(data) == "table" and type(data.actions) == "table" then return data.actions end
    return nil
end

-------------------------------------------------- recorder (only steps the server accepted are kept)

local claimed = {}
local function addAction(a)
    table.insert(macro.actions, a)
    return a
end
local function dropAction(a)
    for i, x in ipairs(macro.actions) do
        if x == a then table.remove(macro.actions, i) return end
    end
end

local function stamp()
    return wave(), math.max(0, math.floor((gameNow() - waveStart) * 10) / 10)
end

local function onCall(remote, args)
    if not recording then return end
    if remote == R.Summon then
        local name = args[1]
        if type(name) ~= "string" then return end
        local x, y, z
        if typeof(args[2]) == "CFrame" then
            x, y, z = args[2].X, args[2].Y, args[2].Z
        else
            x, y, z = args[2], args[3], args[4]
        end
        if type(x) ~= "number" then return end
        local w, t = stamp()
        local a = addAction({ k = "Place", n = name, p = { x, y, z }, w = w, t = t })
        -- keep the exact arguments the game sent, so playback can send the same thing
        local sig, raw = {}, {}
        for i = 2, #args do
            sig[#sig + 1] = typeof(args[i])
            if typeof(args[i]) == "CFrame" then
                for _, v in ipairs({ args[i]:GetComponents() }) do raw[#raw + 1] = v end
            elseif type(args[i]) == "number" then
                raw[#raw + 1] = args[i]
            end
        end
        a.sig, a.raw = sig, raw
        local cashAtCall = money()
        note("recorded " .. name .. " args: " .. table.concat(sig, ",") .. " (" .. #raw .. " numbers), cash " .. cashAtCall
            .. ", price " .. placePrice(name) .. ", wave " .. w)
        task.delay(2.5, function()
            -- remember where the tower really ended up (its model is not always centred on the click)
            local best, bestDist
            for _, m in ipairs(myTowers()) do
                if m.Name == name and not claimed[m] then
                    local mp = posOf(m)
                    if mp then
                        local d = (Vector3.new(mp.X, 0, mp.Z) - Vector3.new(x, 0, z)).Magnitude
                        if not bestDist or d < bestDist then best, bestDist = m, d end
                    end
                end
            end
            if best and bestDist < 12 then
                claimed[best] = true
                local mp = posOf(best)
                a.q = { mp.X, mp.Y, mp.Z }
                note(name .. " was placed (accepted by the server)")
            else
                dropAction(a)
                note(name .. " was NOT placed by the server, so it was not recorded (cash now " .. money() .. ")")
            end
        end)
    elseif remote == R.Upgrade or remote == R.Sell or remote == R.Target then
        local m = args[1]
        if typeof(m) ~= "Instance" or not m:IsDescendantOf(TowersFolder) or not isMine(m) then return end
        local mp = posOf(m)
        if not mp then return end
        local before = level(m)
        local w, t = stamp()
        local p = { mp.X, mp.Y, mp.Z }
        if remote == R.Upgrade then
            local a = addAction({ k = "Upgrade", n = m.Name, p = p, w = w, t = t, l = before + 1 })
            task.delay(2.5, function() if m.Parent == nil or level(m) <= before then dropAction(a) end end)
        elseif remote == R.Sell then
            local a = addAction({ k = "Sell", n = m.Name, p = p, w = w, t = t })
            task.delay(2.5, function() if m.Parent ~= nil then dropAction(a) end end)
        else
            addAction({ k = "Target", n = m.Name, p = p, w = w, t = t })
        end
    end
end

local hooked = false
if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
    local old
    old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        local method = getnamecallmethod()
        if method == "FireServer" and recording and alive() and not checkcaller() then
            local args = { ... }
            -- read everything later, outside this hook: calling game methods in here would
            -- overwrite the pending call and stop the game's own placement from being sent
            task.defer(onCall, self, args)
        end
        if type(setnamecallmethod) == "function" then setnamecallmethod(method) end
        return old(self, ...)
    end))
    hooked = true
else
    note("recording needs hookmetamethod, which this executor lacks")
end

local function startRecording()
    if not hooked then return end
    macro.actions = {}
    claimed = {}
    macro.anchor = mapAnchor()
    recording = true
    local an = macro.anchor
    if an then note(string.format("map anchor at %.0f, %.0f, %.0f", an.X, an.Y, an.Z)) end
    note("recording: place and upgrade your towers now")
end
local function stopRecording()
    if not recording then return end
    recording = false
    saveMacro()
end

-------------------------------------------------- playback (wave, then time in the wave, then cash)

local why = ""
local function towerReport(name)
    local all, named, mine, owner = 0, 0, #myTowers(), "none"
    for _, m in ipairs(TowersFolder:GetChildren()) do
        all = all + 1
        if m.Name == name then
            named = named + 1
            owner = tostring(m:GetAttribute("Owner"))
        end
    end
    local char = player.Character
    local hot = {}
    pcall(function()
        for _, b in ipairs(player.PlayerGui.Placement.Hotbar.Main:GetChildren()) do
            local tn = b:FindFirstChild("TowerName")
            if tn and tn.Value ~= "" then hot[#hot + 1] = tn.Value end
        end
    end)
    note("equipped: " .. (#hot > 0 and table.concat(hot, ", ") or "none found"))
    return string.format("towers all=%d mine=%d %s=%d owner=%s userId=%d char=%s", all, mine, name, named, owner, player.UserId,
        tostring(char ~= nil and char:FindFirstChild("HumanoidRootPart") ~= nil))
end
local function perform(a)
    if a.k == "Place" then
        if a.q and findTower(a.n, a.q, 2.5) then return true end
        if money() < placePrice(a.n) then why = "need $" .. placePrice(a.n) .. " for " .. a.n return false end
        local before = {}
        for _, m in ipairs(myTowers()) do before[m] = true end
        local fired, ferr = pcall(function()
            if a.sig and a.raw and a.sig[1] == "CFrame" and #a.raw == 12 then
                R.Summon:FireServer(a.n, CFrame.new(table.unpack(a.raw)))
            elseif a.sig and a.raw and a.sig[1] == "number" then
                R.Summon:FireServer(a.n, table.unpack(a.raw))
            else
                R.Summon:FireServer(a.n, CFrame.new(a.p[1], a.p[2], a.p[3]))
            end
        end)
        why = a.n .. " placement not accepted (cash " .. money() .. ", wave " .. wave() .. ", fired=" .. tostring(fired)
            .. ", pos " .. math.floor(a.p[1]) .. "," .. math.floor(a.p[3]) .. ") " .. towerReport(a.n)
        -- success = a new tower of that name shows up
        return waitFor(function()
            for _, m in ipairs(myTowers()) do
                if m.Name == a.n and not before[m] then return true end
            end
            return false
        end, 3)
    end
    local m = findTower(a.n, a.p)
    if a.k == "Upgrade" then
        if not m then why = a.n .. " not found at its spot" return false end
        if a.l and level(m) >= a.l then return true end
        local cost = upgradeCost(m)
        if not cost then return true end
        if money() < cost then why = "need $" .. cost .. " to upgrade " .. a.n return false end
        local before = level(m)
        R.Upgrade:FireServer(m)
        return waitFor(function() return level(m) > before end, 1.5)
    elseif a.k == "Sell" then
        if not m then return true end
        R.Sell:FireServer(m)
        return waitFor(function() return m.Parent == nil end, 1.5)
    elseif a.k == "Target" then
        if not m then return false end
        R.Target:FireServer(m)
        return true
    end
    return true
end

-- is this spot a real tower spot on the current map? (the game only allows towers on "TowerArea" parts)
local function onTowerArea(p)
    local map = workspace:FindFirstChild("Map")
    if not map then return nil end
    local point, found = Vector3.new(p[1], p[2], p[3]), false
    for _, area in ipairs(map:GetDescendants()) do
        if area.Name == "TowerArea" then
            local parts = area:IsA("BasePart") and { area } or area:GetChildren()
            for _, part in ipairs(parts) do
                if part:IsA("BasePart") then
                    found = true
                    local l = part.CFrame:PointToObjectSpace(point)
                    if math.abs(l.X) <= part.Size.X / 2 + 3 and math.abs(l.Z) <= part.Size.Z / 2 + 3 then return true end
                end
            end
        end
    end
    if not found then return nil end   -- cannot tell
    return false
end
local function recordedMode()
    if not canFiles or not isfile(macroPath()) then return nil end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(macroPath())) end)
    local m = ok and type(data) == "table" and data.mode
    if type(m) ~= "table" then return nil end
    return "Game " .. tostring(m.game) .. " night " .. tostring(m.night) .. " difficulty " .. tostring(m.difficulty)
end

local function runMacro(token)
    if not CONFIG.AutoPlay then note("play macro is OFF") return end
    if recording then note("not playing while recording") return end
    local actions = loadMacro()
    if not actions or #actions == 0 then note("no saved macro called " .. macroName() .. " - record one first") return end
    waitFor(function() return workspace:FindFirstChild("Map") ~= nil end, 15)
    task.wait(1)
    -- if the map sits somewhere else than when it was recorded, move every spot by the same amount
    local recAnchor
    pcall(function()
        local data = HttpService:JSONDecode(readfile(macroPath()))
        if type(data.anchor) == "table" then recAnchor = Vector3.new(data.anchor[1], data.anchor[2], data.anchor[3]) end
    end)
    local nowAnchor = mapAnchor()
    if nowAnchor then note(string.format("map anchor now %.0f, %.0f, %.0f", nowAnchor.X, nowAnchor.Y, nowAnchor.Z)) end
    if recAnchor and nowAnchor and (nowAnchor - recAnchor).Magnitude > 1 then
        local d = nowAnchor - recAnchor
        note(string.format("map is offset by %.1f, %.1f, %.1f from the recording; shifting the macro", d.X, d.Y, d.Z))
        for _, a in ipairs(actions) do
            a.p = { a.p[1] + d.X, a.p[2] + d.Y, a.p[3] + d.Z }
            if a.q then a.q = { a.q[1] + d.X, a.q[2] + d.Y, a.q[3] + d.Z } end
            if a.raw and #a.raw >= 3 then
                a.raw[1], a.raw[2], a.raw[3] = a.raw[1] + d.X, a.raw[2] + d.Y, a.raw[3] + d.Z
            end
        end
    elseif not recAnchor then
        note("this macro has no map anchor saved (recorded before this version)")
    end
    note("playing " .. macroName() .. " (" .. #actions .. " steps, " .. tostring(CONFIG.PlaybackMode) .. ")")
    playing = true
    -- let the map finish loading
    waitFor(function() return workspace:FindFirstChild("Map") ~= nil end, 15)
    task.wait(1)
    for _, a in ipairs(actions) do
        if a.k == "Place" then
            if onTowerArea(a.p) == false then
                -- only a warning: the check can be wrong, the placement attempts decide
                local near, nearD = nil, math.huge
                local map = workspace:FindFirstChild("Map")
                for _, area in ipairs(map and map:GetDescendants() or {}) do
                    if area.Name == "TowerArea" then
                        for _, part in ipairs(area:IsA("BasePart") and { area } or area:GetChildren()) do
                            if part:IsA("BasePart") then
                                local d = (part.Position - Vector3.new(a.p[1], a.p[2], a.p[3])).Magnitude
                                if d < nearD then near, nearD = part, d end
                            end
                        end
                    end
                end
                note(string.format("warning: first spot %.0f, %.0f, %.0f is not on a tower area; nearest area is %s", a.p[1], a.p[2], a.p[3],
                    near and string.format("%.0f studs away at %.0f, %.0f, %.0f", nearD, near.Position.X, near.Position.Y, near.Position.Z) or "not found"))
            end
            break
        end
    end
    for i, a in ipairs(actions) do
        if token ~= matchToken or not alive() or recording or sellFired then playing = false return end
        while token == matchToken and alive() do
            local w = wave()
            if w > a.w then break end
            if w == a.w and (CONFIG.PlaybackMode == "Money" or gameNow() - waveStart >= a.t) then break end
            task.wait(0.25)
        end
        local deadline = os.clock() + (CONFIG.PlaybackMode == "Time" and 4 or CONFIG.RetryTimeout)
        while token == matchToken and alive() and not sellFired and os.clock() < deadline do
            local ok, done = pcall(perform, a)
            if ok and done then break end
            if not ok then why = tostring(done) end
            note("step " .. i .. "/" .. #actions .. " waiting: " .. why)
            task.wait(0.4)
        end
        note("macro step " .. i .. "/" .. #actions)
    end
    playing = false
    if token == matchToken then note("macro finished") end
end
env.FNTD_START = function(token) task.spawn(runMacro, token) end

-------------------------------------------------- match start / end detection

R.MapReady.OnClientEvent:Connect(function(a)
    if typeof(a) == "Vector3" and alive() then
        voted = false
        task.delay(1, function() if alive() then newMatch("map ready") end end)
    end
end)

loop("match", 1, function()
    if endScreenUp() then
        if matchRunning then note("match over") end
        matchRunning = false
        voted = false
    elseif not matchRunning and wave() >= 1 then
        newMatch("already running")
    elseif not matchRunning and not recording and workspace:FindFirstChild("Map") then
        -- loaded after the map was ready: start once the night-select screen is gone
        local pg = playerGui()
        local gs = pg and pg:FindFirstChild("GameSelection")
        local frame = gs and gs:FindFirstChild("GameSelectionFrame")
        local main = frame and frame:FindFirstChild("Main")
        local votes = gs and gs:FindFirstChild("VotesFrame")
        if main and (not main.Visible or gs.Enabled == false) and not (votes and votes.Visible) and #myTowers() == 0 then
            newMatch("map loaded")
        end
    end
end)

-------------------------------------------------- pick mode

loop("vote", 2, function()
    if not CONFIG.AutoVote or matchRunning or recording or endScreenUp() then return end
    if wave() ~= 0 then return end
    local pg = playerGui()
    local gs = pg and pg:FindFirstChild("GameSelection")
    local frame = gs and gs:FindFirstChild("GameSelectionFrame")
    local main = frame and frame:FindFirstChild("Main")
    if not (main and main.Visible and gs.Enabled ~= false) then return end
    if voted and os.clock() - votedAt < 20 then return end
    voted, votedAt = true, os.clock()
    R.Vote:FireServer(tostring(CONFIG.Game), CONFIG.Night, CONFIG.Difficulty)
    note("voted game " .. CONFIG.Game .. " night " .. CONFIG.Night .. " difficulty " .. CONFIG.Difficulty)
end)

-------------------------------------------------- auto speed (only the 1x / 1.5x switch the game itself offers)

local speedBlocked = false
local lastToggle = 0
R.Speed.OnClientEvent:Connect(function(kind)
    if kind == "NeedWin" or kind == "NeedGroup" then
        speedBlocked = true
        note("speed locked: " .. kind .. " (the game requires it)")
    end
end)
loop("speed", 1, function()
    if not CONFIG.AutoSpeed or speedBlocked or not matchRunning then return end
    if Values:GetAttribute("SpeedUnlocked") ~= true then return end
    if math.abs(currentSpeed() - CONFIG.Speed) < 0.01 then return end
    if os.clock() - lastToggle < 3 then return end
    lastToggle = os.clock()
    R.Speed:FireServer("Toggle")
end)

-------------------------------------------------- auto sell at a wave

loop("sell", 1, function()
    if not CONFIG.AutoSell or not matchRunning or recording then return end
    local w = wave()
    for item in tostring(CONFIG.SellWaves):gmatch("%d+") do
        local target = tonumber(item)
        if target and w >= target and not soldWaves[target] then
            soldWaves[target] = true
            sellFired = true   -- stops the macro from placing things again
            note("selling everything on wave " .. target)
            for _, m in ipairs(myTowers()) do
                R.Sell:FireServer(m)
                task.wait(0.15)
            end
        end
    end
end)

-------------------------------------------------- auto replay

local pressedAt = 0
loop("replay", 1, function()
    if not CONFIG.AutoReplay then return end
    if endScreenUp() then
        if os.clock() - pressedAt > 15 then
            task.wait(1.5)
            if endScreenUp() then
                pressedAt = os.clock()
                local ev = R.PlayAgain:FindFirstChild("Event") or R.PlayAgain
                queueRestart()
                ev:FireServer(true)
                note("play again")
            end
        end
    end
end)


B.isRecording = function() return recording end
B.steps = function() return #macro.actions end
B.loadMacro = loadMacro
B.toggleRecord = function() if recording then stopRecording() else startRecording() end end
B.wave = wave
B.money = money
B.speed = currentSpeed
B.running = function() return matchRunning end
B.macroName = macroName
B.playNow = function()
    matchToken = matchToken + 1
    matchRunning = true
    sellFired = false
    waveStart = gameNow()
    soldWaves = {}
    env.FNTD_START(matchToken)
end
B.state = function()
    if recording then return "Recording" end
    if playing then return "Playing" end
    if matchRunning then return "In match" end
    return "Ready"
end
B.restartReady = function()
    if not CONFIG.AutoExecute or type(queue_on_teleport) ~= "function" then return false end
    if CONFIG.LoaderURL ~= "" then return true end
    return type(isfile) == "function" and isfile(CONFIG.ScriptFile)
end

 note("ready - macro: " .. macroName())
 end)
 if not okMain then note("startup error: " .. tostring(errMain)) end
end)
