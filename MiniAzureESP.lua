-- MINI AZURE ESP (prueba aparte)
-- ESP para las plantas del killer Azure:
--   Seeker Bulb     (GroundBulb)  radio real: 30 studs
--   Stigmatize Vine (Vine)        radio real: 20 studs
-- Las plantas aparecen directamente dentro de Workspace.Map.Ingame como
-- "<Jugador>'s GroundBulb" / "GroundBulbModel" y "<Jugador>'s Vine" /
-- "VineModel" (nombres sacados de una partida real).
--   * se indexa una vez y despues solo los objetos nuevos
--   * si la planta desaparece, el ESP se quita
--   * si el juego borra el resaltado, se vuelve a crear
--   * el circulo del piso usa el radio real de cada planta

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

local repo = "https://raw.githubusercontent.com/deividcomsono/Obsidian/refs/heads/main/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()

--==================================================
-- AJUSTES
--==================================================

local Kinds = {
    {key = "groundbulb", label = "Seeker Bulb", radius = 30},
    {key = "vine", label = "Stigmatize Vine", radius = 20},
}

local Settings = {
    Enabled = false,
    Highlight = true,
    ShowDistance = true,
    ShowRange = true,
    TextSize = 13,
    Color = Color3.fromRGB(180, 80, 255),
}

-- cada planta aparece dos veces (el objeto del jugador y su "Model"):
-- si estan a menos de esta distancia se marca solo una
local SAME_PLANT_DISTANCE = 4

--==================================================
-- DETECCION (indexada una vez + objetos nuevos)
--==================================================

local tracked = {}   -- objeto -> tipo
local objects = {}   -- objeto -> adornos
local kindCache = {}
local connection
local generation = 0

local function kindOf(name)
    local cached = kindCache[name]

    if cached == nil then
        local lower = string.lower(name)
        cached = false

        for _, kind in ipairs(Kinds) do
            if string.find(lower, kind.key, 1, true) then
                cached = kind
                break
            end
        end

        kindCache[name] = cached
    end

    return cached
end

local function ingameFolder()
    local map = Workspace:FindFirstChild("Map")

    return map and map:FindFirstChild("Ingame")
end

local function consider(object)
    if tracked[object] then
        return
    end

    local kind = kindOf(object.Name)

    if not kind or not (object:IsA("Model") or object:IsA("BasePart")) then
        return
    end

    -- las plantas estan directamente dentro de Map.Ingame
    local ingame = ingameFolder()

    if ingame and object.Parent == ingame then
        tracked[object] = kind
    end
end

local function index()
    local ingame = ingameFolder()

    for _, object in ipairs(ingame and ingame:GetChildren() or {}) do
        consider(object)
    end
end

--==================================================
-- ADORNOS
--==================================================

local function remove(object)
    local data = objects[object]

    if data then
        for _, key in ipairs({"Highlight", "Billboard", "Ring"}) do
            if data[key] then
                pcall(function() data[key]:Destroy() end)
            end
        end

        objects[object] = nil
    end
end

local function stop()
    if connection then
        connection:Disconnect()
        connection = nil
    end

    for object in pairs(objects) do
        remove(object)
    end

    table.clear(tracked)
end

local function rootOf(object)
    if object:IsA("BasePart") then
        return object
    end

    return object.PrimaryPart or object:FindFirstChildWhichIsA("BasePart", true)
end

local function build(object)
    local root = rootOf(object)

    if not root then
        return nil
    end

    remove(object)

    local highlight = Instance.new("Highlight")
    highlight.Name = "AzureESPHighlight"
    highlight.FillTransparency = 0.75
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.Adornee = object
    highlight.Archivable = false
    highlight.Parent = object

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "AzureESPLabel"
    billboard.Adornee = root
    billboard.AlwaysOnTop = true
    billboard.Size = UDim2.fromOffset(200, 50)
    billboard.StudsOffset = Vector3.new(0, 3, 0)
    billboard.MaxDistance = math.huge
    billboard.Archivable = false
    billboard.Parent = root

    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.GothamBold
    label.TextStrokeTransparency = 0.4
    label.Archivable = false
    label.Parent = billboard

    local data = {
        Highlight = highlight,
        Billboard = billboard,
        Label = label,
        Root = root,
        LastText = "",
    }

    objects[object] = data

    return data
end

local function updateRing(data, kind)
    if not Settings.ShowRange then
        if data.Ring then
            data.Ring:Destroy()
            data.Ring = nil
        end

        return
    end

    if not (data.Ring and data.Ring.Parent) then
        local ring = Instance.new("CylinderHandleAdornment")
        ring.Name = "AzureESPRange"
        ring.Adornee = data.Root
        ring.AlwaysOnTop = true
        ring.ZIndex = 1
        ring.Height = 0.15
        ring.InnerRadius = 0
        ring.Radius = kind.radius
        ring.Transparency = 0.6
        ring.Archivable = false
        ring.CFrame = CFrame.new(0, -data.Root.Size.Y / 2 + 0.1, 0)
            * CFrame.Angles(math.pi / 2, 0, 0)
        ring.Parent = data.Root
        data.Ring = ring
        data.RingColor = nil
    end

    if data.RingColor ~= Settings.Color then
        data.RingColor = Settings.Color
        data.Ring.Color3 = Settings.Color
    end
end

local function update(object, kind, myRoot)
    local data = objects[object]

    if not (data and data.Highlight.Parent and data.Billboard.Parent
        and data.Root.Parent) then
        data = build(object)

        if not data then
            return
        end
    end

    local text = kind.label

    if Settings.ShowDistance and myRoot then
        text = text .. "\n[" .. math.floor(
            (data.Root.Position - myRoot.Position).Magnitude) .. "m]"
    end

    if text ~= data.LastText then
        data.LastText = text
        data.Label.Text = text
    end

    if data.Color ~= Settings.Color then
        data.Color = Settings.Color
        data.Highlight.FillColor = Settings.Color
        data.Highlight.OutlineColor = Settings.Color
        data.Label.TextColor3 = Settings.Color
    end

    if data.Highlight.Enabled ~= Settings.Highlight then
        data.Highlight.Enabled = Settings.Highlight
    end

    if data.Label.TextSize ~= Settings.TextSize then
        data.Label.TextSize = Settings.TextSize
    end

    updateRing(data, kind)
end

-- la misma planta viene como objeto del jugador y como "...Model":
-- se deja solo el "Model" (o el primero si no hay)
local function duplicates()
    local skip = {}
    local list = {}

    for object, kind in pairs(tracked) do
        local root = rootOf(object)

        if root then
            list[#list + 1] = {
                object = object, kind = kind, position = root.Position,
                isModel = string.find(string.lower(object.Name), "model", 1, true) ~= nil,
            }
        end
    end

    for i = 1, #list do
        for j = i + 1, #list do
            local a, b = list[i], list[j]

            if a.kind == b.kind
                and (a.position - b.position).Magnitude <= SAME_PLANT_DISTANCE then
                if a.isModel and not b.isModel then
                    skip[b.object] = true
                elseif b.isModel and not a.isModel then
                    skip[a.object] = true
                elseif not skip[a.object] then
                    skip[b.object] = true
                end
            end
        end
    end

    return skip
end

local function tick()
    local character = LocalPlayer.Character
    local myRoot = character and character:FindFirstChild("HumanoidRootPart")

    for object in pairs(tracked) do
        if not object:IsDescendantOf(Workspace) then
            tracked[object] = nil
        end
    end

    local skip = duplicates()

    for object, kind in pairs(tracked) do
        if skip[object] then
            remove(object)
        else
            update(object, kind, myRoot)
        end
    end

    for object in pairs(objects) do
        if not tracked[object] then
            remove(object)
        end
    end
end

local function setEnabled(value)
    Settings.Enabled = value
    generation = generation + 1
    stop()

    if not value then
        return
    end

    local mine = generation

    index()
    connection = Workspace.DescendantAdded:Connect(consider)

    task.spawn(function()
        while Settings.Enabled and generation == mine do
            pcall(tick)
            task.wait(0.4)
        end
    end)
end

--==================================================
-- INTERFAZ
--==================================================

local Window = Library:CreateWindow({Title = "Mini Azure ESP", Footer = "Forsaken test"})
local Tab = Window:AddTab("Azure", "flower-2")
local Box = Tab:AddLeftGroupbox("Azure Plants")
local Style = Tab:AddRightGroupbox("Style")

Box:AddToggle("AzureESP", {
    Text = "ESP [Azure Plants]",
    Tooltip = "Marks Azure's plants: Seeker Bulb (30 studs) and Stigmatize Vine (20 studs).",
    Default = false,
    Callback = setEnabled,
})

Box:AddToggle("AzureShowRange", {
    Text = "Show Range",
    Default = true,
    Tooltip = "Draws the real activation circle on the floor: Seeker Bulb 30 studs, Stigmatize Vine 20 studs.",
    Callback = function(Value) Settings.ShowRange = Value end,
})

Style:AddToggle("AzureHighlight", {
    Text = "Body Highlight", Default = true,
    Callback = function(Value) Settings.Highlight = Value end,
})

Style:AddToggle("AzureDistance", {
    Text = "Show Distance", Default = true,
    Callback = function(Value) Settings.ShowDistance = Value end,
})

Style:AddSlider("AzureTextSize", {
    Text = "Text Size", Default = Settings.TextSize, Min = 8, Max = 24,
    Rounding = 0,
    Callback = function(Value) Settings.TextSize = Value end,
})

Style:AddLabel("Plant Color"):AddColorPicker("AzureColor", {
    Default = Settings.Color,
    Title = "Plant Color",
    Callback = function(Value) Settings.Color = Value end,
})

pcall(function()
    Library:OnUnload(function()
        Settings.Enabled = false
        generation = generation + 1
        stop()
    end)
end)
