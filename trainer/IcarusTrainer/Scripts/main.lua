--[[
  IcarusTrainer - trainer mod for ICARUS (UE 4.27, UE4SS 4.0.0 Lua), ModernGUI v1

  Tabs
    Visuals    : ESP for creatures, tames, ores, exotics, caves, points, players, items
    Combat     : weak spots, attack timer, shot path, creature movement
    Info       : stats panel with time left, clock, creature card
    Player     : survival refill and movement (host / solo), interact reach, inventory sort
    Navigation : freecam, teleport (host / solo), waypoints, death marker
    World      : FOV, fullbright, fog and screen effects, time of day (host / solo)
    Keybinds   : any feature on a key, Toggle or Hold
    Settings   : profiles, interface, reset

  Host rules
    Survival stats, movement and time belong to the host. As a client or on a dedicated server
    those entries are greyed out and nothing is written. Teleport also works on the client's
    side, but the server has the last word.

  Keys
    INSERT / F8   open / close menu        UP / DOWN / LEFT / RIGHT / ENTER   keyboard control
    F6            ESP on/off (default keybind, change it in Keybinds)
--]]

local VERSION = "0.20.3"

------------------------------------------------------------------------------
-- User config
------------------------------------------------------------------------------
local KEYS = { menu = "INS", menuAlt = "F8" }

local CFG = {
    ESP_POOL = 150,         -- max ESP labels / dots on screen
    ACTORS_PER_FRAME = 25,  -- actors read per frame in a scan job
    MARK_POOL = 24,         -- max waypoint labels
    FALLBACK_MS = 8,        -- loop interval if the per-frame hook is unavailable
    GRACE_SEC = 5, LEAVE_SEC = 15,   -- wait after a load before touching game objects
    MERGE_SEC = 0.5,        -- ESP list rebuilt from the scan results (pure Lua)
    SEARCH_GAP = 0.15,      -- at least this long between two object searches
    COST_K = 150,           -- a search that took c seconds is repeated after c * COST_K seconds at the earliest
    TAG = "ICT_",           -- prefix of every widget we create
}
local FRAME = { hook = false, handle = nil }
local reloadTrainer          -- defined after the main loop

------------------------------------------------------------------------------
-- Settings (saved to settings.txt next to Scripts/)
------------------------------------------------------------------------------
local S = {
    -- visuals
    esp = true, espCreature = true, espTame = true, espPlayers = true, espOre = true, espDeep = true, espExotic = true,
    espCave = true, espPoint = true, espShip = true, espItem = true, espCorpse = false,
    liveRange = 150, oreRange = 300, deepRange = 1500, poiRange = 800, itemRange = 60,
    espMax = 60, oreMax = 40, espDist = true, espDots = true, espLevel = true, espHealth = 1, hpBar = 1, npcBones = true, plrBones = true, boneRange = 60, boneMax = 6, boneThick = 1.5,
    weakSpots = true, weakRange = 50, atkTimer = true, atkRing = true, atkRange = 40, movePred = true, moveRange = 100, moveSec = 2, shotPath = true, shotAlways = false, npcBox = true, plrBox = true, plrLine = false,
    boxRange = 80, boxFps = 60, textSize = 11, espFps = 0, textOut = 0, textBg = false, textBgA = 60,
    -- info
    infoOn = true, infoX = -1, infoY = -1, infoTemp = true, infoClock = true, infoBiome = true, infoSpeed = true, infoSize = 12, infoBg = 80,
    cardOn = true, cardX = -1, cardY = -1, cardAngle = 6,
    keysOn = true, keysX = -1, keysY = -1, keysSize = 12, keysMenu = true,
    chOn = false, chStyle = 1, chCol = 1, chSize = 8, chGap = 4, chThick = 2, chAlpha = 100, chEdge = true, chSights = true,
    mapOn = true, mapX = -1, mapY = -1, mapRange = 100, mapSize = 220, mapTurn = true, mapMarks = true, mapPlayers = true, mapAnimals = true, mapOres = true, mapOther = true,
    -- player
    keepHealth = false, keepStamina = false, keepOxygen = false, keepFood = false, keepWater = false,
    speed = 1.0, jump = 1.0, gravity = 1.0, timeScale = 1.0, worldSpeed = 1.0, reach = 1.0, holdTime = 1.0, noWait = false, sortBy = 0,
    fxKeep = false, fxClean = false, fxOk = false, fxKick = false,
    repairOn = false, repairAt = 80, itemN = 1, itemFav = "", itemOk = false, itemKick = false,
    ammoOn = false, gunSpeed = 1, gunDmg = 1, wallShot = false, noRecoil = false, noSpread = false, gunSync = true,
    mineOn = false, mineOre = true, mineTree = false, mineCorpse = false, skinMany = true, skinSpeed = 1, chopOk = false, chopKick = false, mineRange = 4.5, mineRate = 1, mineHitOk = false, mineKick = false,      -- ore miner; Ok / Kick = what happened as a client
    -- server stat bonuses (test), overweight, bow draw
    curSel = 1, curAdd = 1000,
    boostHost = false, bWeight = 0, bMelee = 0, bShot = 0, bDraw = 0, noOver = false, overMin = 1.0, nGWalk = 0, nGRun = 0, nVWalk = 0, nVRun = 0, drawSpeed = 1.0,
    -- aim assist (creatures only)
    aimOn = false, aimPart = 1, aimAuto = true, aimSmooth = 80, aimCone = 12, aimRange = 80, aimLead = true, aimExtra = 0, aimWalls = true,
    -- navigation
    freecam = false, fcSpeed = 10, fcLook = 1.0, tpClient = true, tpAsk = false, tpRange = 500, marksOn = true, markRange = 5000, deathMark = true,
    -- world
    hideInMenu = true, fov = 0, fullbright = false, fbBias = 2.5, fbLight = true, fbRadius = 25, fbPower = 50,
    noFog = false, noClouds = false, noScreenFx = false, todScale = 1.0,
    -- interface
    menuSize = 13, menuAnim = true, mouseMenu = true, profiles = "", profile = "", cfgRev = 0,
}

------------------------------------------------------------------------------
-- Keybinds: features that can get a key, toggle (1) or hold (2)
------------------------------------------------------------------------------
local BINDABLE = {
    { id = "esp",         name = "ESP",                 kind = "bool" },
    { id = "espCreature", name = "Creatures",           kind = "bool" },
    { id = "espOre",      name = "Ores",                kind = "bool" },
    { id = "espItem",     name = "Items",               kind = "bool" },
    { id = "infoOn",      name = "Stats panel",         kind = "bool" },
    { id = "mapOn",       name = "Minimap",             kind = "bool" },
    { id = "keysOn",      name = "Keybind panel",       kind = "bool" },
    { id = "chOn",        name = "Crosshair",           kind = "bool" },
    { id = "freecam",     name = "Freecam",             kind = "bool" },
    { id = "fcTeleport",  name = "Teleport to freecam", kind = "action" },
    { id = "tpCross",     name = "Teleport to crosshair", kind = "action" },
    { id = "tpBack",      name = "Teleport back",       kind = "action" },
    { id = "addMark",     name = "Add waypoint",        kind = "action" },
    { id = "fullbright",  name = "Fullbright",          kind = "bool" },
    { id = "noFog",       name = "No fog",              kind = "bool" },
    { id = "keepStamina", name = "Keep stamina full",   kind = "bool", host = true },
    { id = "keepOxygen",  name = "Keep oxygen full",    kind = "bool", host = true },
    { id = "speed",       name = "Move speed",          kind = "num", neutral = 1.0, fmt = "x%.2f", host = true },
    { id = "jump",        name = "Jump height",         kind = "num", neutral = 1.0, fmt = "x%.2f", host = true },
    { id = "timeScale",   name = "Time speed",          kind = "num", neutral = 1.0, fmt = "x%.1f", host = true },
    { id = "worldSpeed",  name = "Whole game speed",    kind = "num", neutral = 1.0, fmt = "x%.1f" },
    { id = "npcBones",    name = "Creature bones",      kind = "bool" },
    { id = "shotPath",    name = "Shot path",           kind = "bool" },
    { id = "aimOn",       name = "Aim assist on / off", kind = "bool" },
    { id = "aim",         name = "Aim at creature",     kind = "held" },
    { id = "reach",       name = "Interact reach",      kind = "num", neutral = 1.0, fmt = "x%.2f" },
    { id = "noOver",      name = "No overweight slowdown", kind = "bool" },
    { id = "noWait",      name = "No wait between pick-ups", kind = "bool" },
    { id = "ammoOn",      name = "Unlimited ammo",      kind = "bool" },
    { id = "wallShot",    name = "Shots through walls", kind = "bool" },
    { id = "mineOn",      name = "Auto miner",          kind = "bool", words = { " enabled", " disabled" } },
    { id = "mineOre",     name = "Mine ores",           kind = "bool" },
    { id = "mineTree",    name = "Mine trees",          kind = "bool" },
    { id = "mineCorpse",  name = "Mine corpses",        kind = "bool" },
    { id = "repairOn",    name = "Keep item repaired",  kind = "bool" },
    { id = "repairNow",   name = "Repair item in hand", kind = "action" },
    { id = "fxKeep",      name = "Keep good effects",   kind = "bool" },
    { id = "fxClean",     name = "Remove bad effects",  kind = "bool" },
    { id = "sortInv",     name = "Sort backpack",       kind = "action" },
}
-- ores by the words in the game's own row names; anything else is "Other"
local ORES = {
    { id = "iron",     label = "Iron",      keys = { "iron", "metal" },         col = "#d6a48c" },
    { id = "copper",   label = "Copper",    keys = { "copper" },                col = "#ff8a4a" },
    { id = "gold",     label = "Gold",      keys = { "gold" },                  col = "#ffd23a" },
    { id = "aluminium",label = "Aluminium", keys = { "alumin", "bauxite" },     col = "#cfd8e6" },
    { id = "platinum", label = "Platinum",  keys = { "platinum" },              col = "#e6e2ff" },
    { id = "titanium", label = "Titanium",  keys = { "titanium" },              col = "#93b8e8" },
    { id = "coal",     label = "Coal",      keys = { "coal" },                  col = "#9a9aa6" },
    { id = "oxite",    label = "Oxite",     keys = { "oxite" },                 col = "#58c8ff" },
    { id = "sulfur",   label = "Sulfur",    keys = { "sulfur", "sulphur" },     col = "#eaff4a" },
    { id = "silica",   label = "Silica",    keys = { "silica" },                col = "#f3e6c2" },
    { id = "lithium",  label = "Lithium",   keys = { "lithium" },               col = "#7af0ff" },
    { id = "salt",     label = "Salt",      keys = { "salt" },                  col = "#ffffff" },
    { id = "ruby",     label = "Ruby",      keys = { "ruby" },                  col = "#ff4468" },
    { id = "lead",     label = "Lead",      keys = { "lead" },                  col = "#8fa0b8" },
    { id = "ice",      label = "Ice",       keys = { "ice" },                   col = "#a8e4ff" },
    { id = "stone",    label = "Stone",     keys = { "stone", "rock" },         col = "#a09888", off = true },
    { id = "other",    label = "Other",     keys = {},                          col = "#ffd45a" },
}
for _, o in ipairs(ORES) do S["ore_" .. o.id] = not o.off end

local BINDABLE_BY_ID = {}
for _, f in ipairs(BINDABLE) do
    BINDABLE_BY_ID[f.id] = f
    S["key_" .. f.id] = ""
    S["kmode_" .. f.id] = 1
    S["kshow_" .. f.id] = true                                  -- in the keybind panel (tab Info)
end
S.key_esp = "F6"
S.key_aim, S.kmode_aim = "XBUTTON_ONE", 2

-- keys that can be bound: UE4SS key name -> { Unreal FKey name (hold polling), label }
local BINDKEYS = {}
do
    local function addKey(ue4ss, fkey, label) BINDKEYS[ue4ss] = { fkey = fkey, label = label or fkey } end
    for c = string.byte("A"), string.byte("Z") do local ch = string.char(c); addKey(ch, ch) end
    local words = { "ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE" }
    local fks = { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }
    for i, w in ipairs(words) do
        addKey(w, fks[i], tostring(i - 1))
        addKey("NUM_" .. w, "NumPad" .. fks[i], "Num " .. (i - 1))
    end
    for i = 1, 12 do if i ~= 8 then addKey("F" .. i, "F" .. i) end end   -- F8 opens the menu
    addKey("XBUTTON_ONE", "ThumbMouseButton", "Mouse 4")
    addKey("XBUTTON_TWO", "ThumbMouseButton2", "Mouse 5")
    addKey("MIDDLE_MOUSE_BUTTON", "MiddleMouseButton", "Mouse 3")
    addKey("CAPS_LOCK", "CapsLock", "Caps Lock")
    addKey("TAB", "Tab", "Tab")
    addKey("HOME", "Home", "Home")
    addKey("END", "End", "End")
    addKey("MULTIPLY", "Multiply", "Num *")
    addKey("ADD", "Add", "Num +")
    addKey("SUBTRACT", "Subtract", "Num -")
    addKey("DIVIDE", "Divide", "Num /")
    addKey("DECIMAL", "Decimal", "Num .")
    for _, d in ipairs({
        { "LEFT_MOUSE_BUTTON", "LeftMouseButton", "Mouse left" }, { "RIGHT_MOUSE_BUTTON", "RightMouseButton", "Mouse right" },
        { "SPACE", "SpaceBar", "Space" }, { "RETURN", "Enter", "Enter" }, { "BACKSPACE", "BackSpace", "Backspace" }, { "DEL", "Delete", "Delete" },
        { "PAGE_UP", "PageUp", "Page up" }, { "PAGE_DOWN", "PageDown", "Page down" },
        { "UP_ARROW", "Up", "Arrow up" }, { "DOWN_ARROW", "Down", "Arrow down" }, { "LEFT_ARROW", "Left", "Arrow left" }, { "RIGHT_ARROW", "Right", "Arrow right" },
        { "PAUSE", "Pause", "Pause" }, { "SCROLL_LOCK", "ScrollLock", "Scroll Lock" }, { "NUM_LOCK", "NumLock", "Num Lock" },
        { "OEM_ONE", "Semicolon", ";" }, { "OEM_PLUS", "Equals", "=" }, { "OEM_COMMA", "Comma", "," }, { "OEM_MINUS", "Hyphen", "-" },
        { "OEM_PERIOD", "Period", "." }, { "OEM_TWO", "Slash", "/" }, { "OEM_THREE", "Tilde", "`" }, { "OEM_FOUR", "LeftBracket", "[" },
        { "OEM_FIVE", "Backslash", "\\" }, { "OEM_SIX", "RightBracket", "]" }, { "OEM_SEVEN", "Apostrophe", "'" },
    }) do addKey(d[1], d[2], d[3]) end
    -- UE4SS has no name for these: the game is asked for them every frame (poll), and in the menu
    -- they are picked from a list. The first two are normal keys that have a job in the menu.
    KEYS.pick = { "LEFT_MOUSE_BUTTON", "BACKSPACE" }
    for _, d in ipairs({
        { "LeftShift", "Shift left" }, { "RightShift", "Shift right" }, { "LeftControl", "Ctrl left" }, { "RightControl", "Ctrl right" },
        { "LeftAlt", "Alt left" }, { "RightAlt", "Alt right" }, { "MouseScrollUp", "Wheel up" }, { "MouseScrollDown", "Wheel down" },
        { "Gamepad_LeftTrigger", "Pad LT" }, { "Gamepad_RightTrigger", "Pad RT" }, { "Gamepad_LeftShoulder", "Pad LB" }, { "Gamepad_RightShoulder", "Pad RB" },
        { "Gamepad_LeftThumbstick", "Pad L3" }, { "Gamepad_RightThumbstick", "Pad R3" },
        { "Gamepad_FaceButton_Bottom", "Pad A" }, { "Gamepad_FaceButton_Right", "Pad B" }, { "Gamepad_FaceButton_Left", "Pad X" }, { "Gamepad_FaceButton_Top", "Pad Y" },
        { "Gamepad_DPad_Up", "Pad up" }, { "Gamepad_DPad_Down", "Pad down" }, { "Gamepad_DPad_Left", "Pad left" }, { "Gamepad_DPad_Right", "Pad right" },
    }) do
        addKey(d[1], d[1], d[2])
        BINDKEYS[d[1]].poll, BINDKEYS[d[1]].wheel = true, d[1]:find("Scroll") ~= nil
        KEYS.pick[#KEYS.pick + 1] = d[1]
    end
end


------------------------------------------------------------------------------
-- Logging / small helpers
------------------------------------------------------------------------------
local function log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    print("[ICT] " .. (ok and msg or tostring(fmt)) .. "\n")
end

local ERRS = { msg = {}, t = {}, once = {} }
local function logErr(tag, err)
    local m = tostring(err)
    local now = os.clock()
    if ERRS.msg[tag] == m and (now - (ERRS.t[tag] or 0)) < 10 then return end
    ERRS.msg[tag], ERRS.t[tag] = m, now
    log("ERROR in %s: %s", tag, m)
end
local function logOnce(tag, fmt, ...)
    if ERRS.once[tag] then return end
    ERRS.once[tag] = true
    log(fmt, ...)
end

local function valid(o)
    if o == nil then return false end
    local ok, r = pcall(function() return o:IsValid() end)
    return ok and r == true
end

local function unwrap(v)
    if type(v) == "userdata" or type(v) == "table" then
        local ok, r = pcall(function() return v:get() end)
        if ok and r ~= nil then return r end
    end
    return v
end

local function toStr(v)
    if v == nil then return nil end
    if type(v) == "string" then return v end
    local ok, s = pcall(function() return v:ToString() end)
    if ok and type(s) == "string" then return s end
    return nil
end

-- An empty object property comes back as an object around null. Only IsValid may be called on it:
-- anything else reads address 0x10 and kills the game, pcall does not help (AstroTrainer, 22 Dec).
local function className(o)
    if not valid(o) then return "?" end
    local ok, s = pcall(function() return o:GetClass():GetFName():ToString() end)
    return ok and s or "?"
end

local function addr(o)
    local ok, a = pcall(function() return o:GetAddress() end)
    return ok and a or tostring(o)
end

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end

-- "BP_NPC_Wolf_Character_C" -> "NPC Wolf Character", "BP_SkeletalItem_Axe_C" -> "Axe"
local function prettyClass(n)
    n = (n or "?"):gsub("_C$", ""):gsub("^BP_", ""):gsub("^SkeletalItem_", ""):gsub("^StaticItem_", "")
    n = n:gsub("^Item_", ""):gsub("^item_", ""):gsub("_?%d+[a-z]?$", ""):gsub("_?%d+$", "")
    n = n:gsub("_", " "):gsub("(%l)(%u)", "%1 %2"):gsub("%s+", " ")
    return n
end

local function vlen(dx, dy, dz) return math.sqrt(dx * dx + dy * dy + dz * dz) end

------------------------------------------------------------------------------
-- Settings persistence
------------------------------------------------------------------------------
local modDir = (function()
    local src = debug.getinfo(1, "S").source or ""
    src = src:gsub("^@", "")
    return src:match("^(.*[/\\])Scripts[/\\][^/\\]+$") or ""
end)()
local SET = { file = modDir .. "settings.txt", defaults = {}, saveDue = nil }

local function loadSettings(path, skip)
    local f = io.open(path or SET.file, "r")
    if not f then return false end
    for line in f:lines() do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k and S[k] ~= nil and not (skip and skip[k]) then
            if type(S[k]) == "boolean" then S[k] = (v == "true")
            elseif type(S[k]) == "number" then S[k] = tonumber(v) or S[k]
            elseif type(S[k]) == "string" then S[k] = v end
        end
    end
    f:close()
    return true
end

local function saveSoon() SET.saveDue = os.clock() + 1.0 end
local function saveSettings(path, skip)
    local f = io.open(path or SET.file, "w")
    if not f then return false end
    local keys = {}
    for k in pairs(S) do if not (skip and skip[k]) then keys[#keys + 1] = k end end
    table.sort(keys)
    for _, k in ipairs(keys) do f:write(k, " = ", tostring(S[k]), "\n") end
    f:close()
    return true
end

for k, v in pairs(S) do SET.defaults[k] = v end
pcall(loadSettings)
if type(S.espHealth) ~= "number" then S.espHealth = 1 end
S.freecam = false            -- live states never come back on by themselves

------------------------------------------------------------------------------
-- Game access
------------------------------------------------------------------------------
local cache = {}

local function getPC()
    if valid(cache.pc) then return cache.pc end
    cache.pc = nil
    for _, pc in ipairs(FindAllOf("PlayerController") or {}) do
        if valid(pc) then
            local ok, isLocal = pcall(function() return pc:IsLocalController() end)
            if ok and isLocal then cache.pc = pc; break end
        end
    end
    return cache.pc
end

local function getPawn(pc)
    pc = pc or getPC()
    if not pc then return nil end
    local p = pc.Pawn
    if valid(p) then return p end
    return nil
end

local function hasAuth(actor)
    if not valid(actor) then return false end
    local ok, r = pcall(function() return actor:HasAuthority() end)
    return ok and r == true
end

local function lib(path)
    local o = cache[path]
    if not valid(o) then o = StaticFindObject(path); cache[path] = o end
    return o
end
local function wll() return lib("/Script/UMG.Default__WidgetLayoutLibrary") end
local function ksl() return lib("/Script/Engine.Default__KismetSystemLibrary") end
local function kml() return lib("/Script/Engine.Default__KismetMathLibrary") end

local function actorLoc(a)
    local ok, l = pcall(function() return a:K2_GetActorLocation() end)
    if ok and l and l.X then return l.X, l.Y, l.Z end
    return nil
end

------------------------------------------------------------------------------
-- Overlay: our own CanvasPanel added to a game widget that lives in the viewport
-- (UMG_UserInterface_C, the survival HUD of the player controller).
------------------------------------------------------------------------------
local Z = { dot = 1, label = 3, mark = 4, hud = 6, guiRect = 10, guiText = 11, toast = 12 }
local UI = { ready = false, failMsg = nil, nextTry = 0, labels = {}, dots = {}, marks = {}, classCache = {}, nameCounter = 0 }
-- follow object properties, every step checked: UI.sub(a, "ItemComponent", "ItemType"); nil if one is empty
function UI.sub(o, ...)
    for _, k in ipairs({ ... }) do
        if not valid(o) then return nil end
        local ok, v = pcall(function() return o[k] end)
        o = ok and v or nil
    end
    return valid(o) and o or nil
end

local function setZ(slot, z) pcall(function() slot:SetZOrder(z) end) end

local function uclass(path)
    local c = UI.classCache[path]
    if not valid(c) then c = StaticFindObject(path); UI.classCache[path] = c end
    if not valid(c) then error("class not found: " .. path) end
    return c
end

local function newWidget(classPath, base)
    UI.nameCounter = UI.nameCounter + 1
    local name = string.format("%s%s_%d_%d", CFG.TAG, base, os.time() % 1000000, UI.nameCounter)
    local obj = StaticConstructObject(uclass(classPath), UI.tree, FName(name), 0)
    if not valid(obj) then error("could not construct " .. classPath) end
    return obj
end

local function setFontSize(tb, size)
    pcall(function() local f = tb.Font; f.Size = size; tb:SetFont(f) end)
end

local function color(r, g, b, a)
    return { SpecifiedColor = { R = r, G = g, B = b, A = a or 1.0 }, ColorUseRule = 0 }
end

local function newText(size)
    local tb = newWidget("/Script/UMG.TextBlock", "Txt")
    setFontSize(tb, size)
    pcall(function()
        tb:SetShadowOffset({ X = 1, Y = 1 })
        tb:SetShadowColorAndOpacity({ R = 0, G = 0, B = 0, A = 0.9 })
    end)
    return tb
end

local function moveSlot(e, x, y, w, h)
    if e.x == nil or math.abs(e.x - x) > 0.4 or math.abs(e.y - y) > 0.4 then
        e.slot:SetPosition({ X = x, Y = y }); e.x, e.y = x, y
    end
    if w and (e.w == nil or math.abs(e.w - w) > 0.4 or math.abs(e.h - h) > 0.4) then
        e.slot:SetSize({ X = w, Y = h }); e.w, e.h = w, h
    end
end
local function showEl(e) if not e.shown then e.widget:SetVisibility(3); e.shown = true end end
local function hideEl(e) if e.shown then e.widget:SetVisibility(1); e.shown = false end end

-- A label sits in a UMG Border: the border takes the size of its text, so the background always fits.
-- noBg = plain text (numbers on a bar, the X). If the border can't be made the text stays plain.
local function newLabel(size, alignY, z, noBg)
    local tb = newText(size)
    local bg = not noBg and UI.textFrame and UI.textFrame() or nil
    local w = bg or tb
    local slot = UI.canvas:AddChildToCanvas(w)
    setZ(slot, z or Z.label)
    pcall(function() slot:SetAutoSize(true); slot:SetAlignment({ X = 0.5, Y = alignY or 1.0 }) end)
    if bg then bg:AddChild(tb); tb:SetVisibility(3) end
    w:SetVisibility(1)
    local l = { widget = w, tb = tb, bg = bg, slot = slot, text = nil, ckey = nil, shown = false }
    UI.allText[#UI.allText + 1] = l
    UI.styleText(l)
    return l
end

local function setLabel(l, text, col, x, y)
    if l.text ~= text then l.tb:SetText(FText(text)); l.text = text end
    local ck = col[1] .. "," .. col[2] .. "," .. col[3]
    if l.ckey ~= ck then l.tb:SetColorAndOpacity(color(col[1], col[2], col[3], 1)); l.ckey = ck end
    moveSlot(l, x, y)
    showEl(l)
end

-- This game's engine has no rounded boxes (ESlateBrushDrawType ends at Image, the brush has no
-- OutlineSettings), so everything is a plain filled rectangle: an Image brush without a texture.
local function styleBrush(img)
    return pcall(function()
        local b = img.Brush
        b.DrawAs = 3
        local t = b.TintColor.SpecifiedColor
        t.R, t.G, t.B, t.A = 1, 1, 1, 1
        img:SetBrush(b)
    end)
end

local function newImage(base, z)
    local img = newWidget("/Script/UMG.Image", base)
    local slot = UI.canvas:AddChildToCanvas(img)
    setZ(slot, z)
    pcall(function() slot:SetAutoSize(false) end)
    img:SetVisibility(1)
    return img, slot
end

local function newDot(z)
    local img, slot = newImage("Dot", z or Z.dot)
    styleBrush(img)
    pcall(function() slot:SetAlignment({ X = 0.5, Y = 0.5 }) end)
    return { widget = img, img = img, slot = slot, shown = false }
end

local function setDot(d, x, y, size, col)
    local ck = col[1] .. "," .. col[2] .. "," .. col[3]
    if d.ckey ~= ck then d.img:SetColorAndOpacity({ R = col[1], G = col[2], B = col[3], A = 1 }); d.ckey = ck end
    moveSlot(d, x, y, size, size)
    showEl(d)
end

-- background and outline of every world / HUD text (not the menu)
UI.allText = {}
function UI.textFrame()
    local ok, b = pcall(function()
        if not UI.bgBrush then                    -- an Image whose brush the frames copy: a filled box
            UI.bgBrush = newImage("BgBrush", Z.dot)
            styleBrush(UI.bgBrush)
        end
        local f = newWidget("/Script/UMG.Border", "Bg")
        f:SetBrush(UI.bgBrush.Brush)
        return f
    end)
    if ok and valid(b) then return b end
    logOnce("textFrame", "text background not available: %s", tostring(b))
    return nil
end
function UI.styleText(l)
    if l.out ~= S.textOut and not (l.out == nil and S.textOut == 0) then
        pcall(function()
            local f = l.tb.Font
            local o = f.OutlineSettings
            o.OutlineSize = math.floor(S.textOut)
            local c = o.OutlineColor
            c.R, c.G, c.B, c.A = 0, 0, 0, 1
            l.tb:SetFont(f)
        end)
        l.out = S.textOut
    end
    local a = S.textBg and S.textBgA / 100 or 0
    if l.bg and l.bgA ~= a then
        local p = a > 0 and 1 or 0
        pcall(function()
            l.bg:SetBrushColor({ R = 0.004, G = 0.005, B = 0.007, A = a })
            l.bg:SetPadding({ Left = 5 * p, Top = p, Right = 5 * p, Bottom = p })
        end)
        l.bgA = a
    end
end

-- ModernGUI drawing layer (immediate mode over pooled widgets)
local G = { built = false, wx = nil, wy = nil, shown = false, hits = {}, focus = {}, focusNew = {}, fps = 0, alpha = 1 }
local GP = { rects = {}, texts = {}, ri = 0, ti = 0 }

local function gBegin() GP.ri, GP.ti = 0, 0; G.hits, G.focusNew = {}, {} end

-- G.clip = { top, bottom }: the scrolled part of a tab. Boxes are cut there, texts that do not fit are left out
local function gRect(x, y, w, h, col, a, radius, pill)
    local c = G.clip
    if c then
        local y2 = math.min(y + h, c[2])
        y = math.max(y, c[1]); h = y2 - y
        if h <= 0 then return end
    end
    GP.ri = GP.ri + 1
    local e = GP.rects[GP.ri]
    if not e then
        local img, slot = newImage("GuiR", Z.guiRect)
        e = { widget = img, img = img, slot = slot, shown = false }
        GP.rects[GP.ri] = e
    end
    if not e.style then styleBrush(e.img); e.style = true end
    a = (a or 1) * G.alpha
    local ck = col[1] .. "," .. col[2] .. "," .. col[3] .. "," .. a
    if e.ckey ~= ck then e.img:SetColorAndOpacity({ R = col[1], G = col[2], B = col[3], A = a }); e.ckey = ck end
    moveSlot(e, x, y, math.max(1, w), math.max(1, h))
    showEl(e)
end

local function setFontStyle(tb, size, bold)
    pcall(function()
        local f = tb.Font
        f.Size = size
        f.TypefaceFontName = FName(bold and "Bold" or "Regular")
        tb:SetFont(f)
    end)
end

-- Text widths. The game draws the menu in Roboto and a font size is in points (x 4/3 = pixels at
-- scale 1): checked against photos of the menu, 25 Dec. Widths of the characters 32 - 126 in 1/1000 em.
UI.TW = { r = "248,257,320,616,562,732,622,174,342,348,431,567,196,276,263,412,562,562,562,562,562,562,562,562,562,562,242,211,508,549,522,472,898,652,623,651,656,568,553,681,713,272,552,627,538,873,713,688,631,688,616,593,597,648,636,887,627,601,599,265,410,265,418,451,309,544,561,523,564,530,347,561,551,243,239,507,243,876,552,570,561,568,338,516,327,551,484,751,496,473,496,338,244,338,680",
          b = "249,272,321,596,574,738,656,162,351,353,453,546,244,388,291,374,574,574,574,574,574,574,574,574,574,574,282,262,509,572,517,498,895,673,638,654,650,562,548,681,707,292,559,635,542,876,706,690,645,690,638,615,619,658,654,875,635,618,606,278,422,278,437,446,331,536,563,521,563,541,358,571,560,265,260,534,265,866,560,565,563,565,365,514,338,560,505,735,509,502,509,330,253,330,648" }
for _, id in ipairs({ "r", "b" }) do
    local t = {}
    for n in UI.TW[id]:gmatch("%d+") do t[#t + 1] = tonumber(n) end
    UI.TW[id] = t
end
function UI.textW(txt, size, bold)
    local t, w = bold and UI.TW.b or UI.TW.r, 0
    for i = 1, #txt do w = w + (t[txt:byte(i) - 31] or 600) end
    return w / 1000 * size * 1.34
end
UI.fits, UI.fitN = {}, 0
function UI.fitMemo(key, make)
    local v = UI.fits[key]
    if not v then
        if UI.fitN > 600 then UI.fits, UI.fitN = {}, 0 end
        v = make()
        UI.fits[key], UI.fitN = v, UI.fitN + 1
    end
    return v
end
-- smaller letters until the text fits, at the end cut it off with dots; returns text, size
function UI.fit(txt, size, bold, maxW)
    if UI.textW(txt, size, bold) <= maxW then return txt, size end
    local v = UI.fitMemo("f" .. size .. (bold and "b" or "r") .. math.floor(maxW) .. "|" .. txt, function()
        local least = math.max(7, math.floor(size * 0.75))
        for s = size - 1, least, -1 do if UI.textW(txt, s, bold) <= maxW then return { txt, s } end end
        local t = txt
        while #t > 1 and UI.textW(t .. "...", least, bold) > maxW do t = t:sub(1, -2) end
        return { t .. "...", least }
    end)
    return v[1], v[2]
end
function UI.wrap(txt, size, maxW)
    return UI.fitMemo("w" .. size .. "|" .. math.floor(maxW) .. "|" .. txt, function()
        local out, line = {}, nil
        for word in txt:gmatch("%S+") do
            local n = line and (line .. " " .. word) or word
            if line and UI.textW(n, size) > maxW then out[#out + 1] = line; line = word else line = n end
        end
        out[#out + 1] = line or ""
        return out
    end)
end
local function gText(txt, x, y, col, size, ax, ay, bold, maxW)
    local c = G.clip
    if c then local top = y - size * 1.5 * (ay or 0.5); if top < c[1] or top + size * 1.5 > c[2] then return end end
    if maxW then txt, size = UI.fit(txt, size, bold, maxW) end
    GP.ti = GP.ti + 1
    local e = GP.texts[GP.ti]
    if not e then
        local tb = newText(13)
        local slot = UI.canvas:AddChildToCanvas(tb)
        setZ(slot, Z.guiText)
        pcall(function() slot:SetAutoSize(true) end)
        tb:SetVisibility(1)
        e = { widget = tb, tb = tb, slot = slot, shown = false }
        GP.texts[GP.ti] = e
    end
    if e.text ~= txt then e.tb:SetText(FText(txt)); e.text = txt end
    local fk = size .. (bold and "b" or "")
    if e.fk ~= fk then setFontStyle(e.tb, size, bold); e.fk = fk end
    ax, ay = ax or 0, ay or 0.5
    local ak = ax .. "," .. ay
    if e.ak ~= ak then pcall(function() e.slot:SetAlignment({ X = ax, Y = ay }) end); e.ak = ak end
    local ck = col[1] .. "," .. col[2] .. "," .. col[3] .. "," .. G.alpha
    if e.ckey ~= ck then e.tb:SetColorAndOpacity(color(col[1], col[2], col[3], G.alpha)); e.ckey = ck end
    moveSlot(e, x, y)
    showEl(e)
end

-- Pictures of the game (item icons). A widget keeps its item, so scrolling only loads what is new. set(img) starts the
-- game's own loading in the background; until the picture is there, the widget stays hidden (it would be a white box).
UI.PIC = { MAX = 260, new = 0, frame = 0 }
function UI.PIC.reset() UI.PIC.all, UI.PIC.by, UI.PIC.new = {}, {}, 0 end
UI.PIC.reset()
function UI.PIC.draw(id, x, y, size, set)                       -- true = picture is on the screen, nil = still loading, false = no picture
    local P = UI.PIC
    local e = P.by[id]
    if not e then
        if P.new >= 8 then return nil end                        -- a few per frame
        if #P.all < P.MAX then
            local img, slot = newImage("GuiI", Z.guiText)
            styleBrush(img)
            e = { widget = img, img = img, slot = slot, shown = false }
            P.all[#P.all + 1] = e
        else
            for _, o in ipairs(P.all) do if o.used < P.frame - 1 and (not e or o.used < e.used) then e = o end end
            if not e then return nil end
            P.by[e.id] = nil
        end
        P.new = P.new + 1
        hideEl(e)
        e.id, e.state, e.t = id, nil, os.clock()
        P.by[id] = e
        local ok, err = pcall(function() e.img:SetBrushFromTexture(nil, false); return set(e.img) end)
        if not ok then
            logOnce("pic", "pictures: not loaded: %s", (tostring(err):gsub("%s*LUA Stack dump.*", ""):gsub("%s+", " ")))
            e.state = false
        elseif err == false then e.state = false end
    end
    e.used = P.frame
    if e.state == nil then
        local ok, tex = pcall(function() return e.img.Brush.ResourceObject end)
        if ok and tex and valid(tex) then e.state = true; logOnce("picok", "pictures: first one loaded after %.2f s", os.clock() - e.t)
        elseif os.clock() - e.t > 5 then e.state = false; logOnce("picslow", "pictures: nothing after 5 s for %s", id) end
    end
    if not e.state then hideEl(e); return e.state end
    if e.a ~= G.alpha then e.img:SetColorAndOpacity({ R = 1, G = 1, B = 1, A = G.alpha }); e.a = G.alpha end
    moveSlot(e, x, y, size, size)
    showEl(e)
    return true
end
function UI.PIC.finish()                                         -- hide what this frame did not draw
    local P = UI.PIC
    for _, e in ipairs(P.all) do if e.used ~= P.frame then hideEl(e) end end
    P.new, P.frame = 0, P.frame + 1
end

local function gEnd()
    UI.PIC.finish()
    for i = GP.ri + 1, #GP.rects do hideEl(GP.rects[i]) end
    for i = GP.ti + 1, #GP.texts do hideEl(GP.texts[i]) end
    G.focus = G.focusNew
end

local function hideGui()
    for _, e in ipairs(GP.rects) do hideEl(e) end
    for _, e in ipairs(GP.texts) do hideEl(e) end
    for _, e in ipairs(UI.PIC.all) do hideEl(e) end
    G.shown = false
end

local function hit(x, y, w, h, fn)
    local c = G.clip
    if c then local y2 = math.min(y + h, c[2]); y = math.max(y, c[1]); h = y2 - y; if h <= 0 then return end end
    G.hits[#G.hits + 1] = { x = x, y = y, w = w, h = h, fn = fn }
end

-- remove canvases left behind by a previous load of this mod (hot reload)
function UI.cleanRoot(root)
    pcall(function()
        for i = root:GetChildrenCount() - 1, 0, -1 do
            local c = root:GetChildAt(i)
            if valid(c) then
                local nm = c:GetFName():ToString()
                if nm:sub(1, #CFG.TAG) == CFG.TAG then root:RemoveChildAt(i); log("removed old overlay %s", nm) end
            end
        end
    end)
end

-- Host = the survival HUD only (station, title and loading screens keep the trainer off).
-- The canvas goes on the first panel from the root down that takes several children.
UI.PANELS = { CanvasPanel = true, Overlay = true }
function UI.findHost()
    local pc = cache.pc
    if not valid(pc) or not className(pc):find("Survival") then return nil end
    local w = UI.sub(pc, "UserInterface")
    if not w then return nil end
    local okV, inv = pcall(function() return w:IsInViewport() end)
    if okV and inv ~= true then return nil end
    local p = UI.sub(w, "WidgetTree", "RootWidget")
    for _ = 1, 6 do
        if not p then return nil end
        local cn = className(p)
        if UI.PANELS[cn] then return w, p end
        logOnce("root" .. cn, "overlay: root is a %s, looking inside", cn)
        local ok, c = pcall(function() return p:GetChildAt(0) end)
        p = ok and valid(c) and c or nil
    end
    return nil
end
-- size of our canvas against the screen: a scaled HUD root would shift everything drawn
function UI.measure(pc)
    local now = os.clock()
    if now < (UI.measAt or 0) then return end
    UI.measAt = now + 1
    local vs, sc = wll():GetViewportSize(pc), wll():GetViewportScale(pc)
    if not vs or (vs.X or 0) <= 0 or not sc or sc <= 0 then return end
    local key = vs.X .. "x" .. vs.Y .. "@" .. sc
    if UI.measKey == key then return end
    local g = lib("/Script/UMG.Default__SlateBlueprintLibrary")
    local ok, sz = pcall(function() return g:GetLocalSize(UI.canvas:GetCachedGeometry()) end)
    if not ok or not sz or type(sz.X) ~= "number" or sz.X < 200 then
        UI.measTry = (UI.measTry or 0) + 1
        if UI.measTry > 20 then UI.measKey, UI.measTry = key, 0; log("overlay: canvas size not readable (%s), using the screen scale", tostring(ok and sz and sz.X or sz)) end
        return
    end
    UI.measKey, UI.measTry = key, 0
    local want = vs.X / sc
    UI.canvasW = math.abs(sz.X - want) > 2 and sz.X or nil
    UI.mk = UI.canvasW and UI.canvasW / want or 1
    log("overlay: canvas %.0f x %.0f, screen %s, factor %.3f", sz.X, sz.Y or 0, key, UI.mk)
end

function UI.build()
    local host, root = UI.findHost()
    if not host then return false, "no HUD widget in the viewport yet" end
    local tree
    pcall(function() tree = host.WidgetTree end)
    if not valid(tree) then return false, "HUD widget has no WidgetTree" end
    UI.host, UI.tree, UI.root = host, tree, root
    UI.labels, UI.dots, UI.marks, UI.mdots, UI.lines = {}, {}, {}, {}, {}
    UI.coordLabel = nil
    UI.hud, UI.canvasW, UI.mk, UI.measKey = nil, nil, nil, nil
    UI.bars, UI.fcYou, UI.fcStart, UI.shotLabel, UI.atkL = nil, nil, nil, nil, nil
    UI.allText, UI.bgBrush, UI.textKey = {}, nil, nil
    UI.cleanRoot(root)
    UI.textSize = nil

    local canvas = newWidget("/Script/UMG.CanvasPanel", "Canvas")
    local slot = root:AddChild(canvas)
    pcall(function()
        slot:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } })
        slot:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 })
        slot:SetZOrder(10000)
    end)
    pcall(function() slot:SetHorizontalAlignment(0); slot:SetVerticalAlignment(0) end)   -- overlay / box roots: fill
    canvas:SetVisibility(3)
    UI.canvas = canvas

    for i = 1, CFG.ESP_POOL do UI.dots[i] = newDot(Z.dot) end
    for i = 1, CFG.ESP_POOL do UI.labels[i] = newLabel(S.textSize, 1.0, Z.label) end
    for i = 1, CFG.MARK_POOL do UI.mdots[i] = newDot(Z.mark); UI.marks[i] = newLabel(S.textSize, 1.0, Z.mark) end
    UI.textSize = S.textSize

    GP.rects, GP.texts, GP.ri, GP.ti = {}, {}, 0, 0
    UI.PIC.reset()
    G.built = true

    local TT = newLabel(14, 0, Z.toast)
    local tslot = TT.slot
    pcall(function()
        tslot:SetAnchors({ Minimum = { X = 0.5, Y = 0 }, Maximum = { X = 0.5, Y = 0 } })
        tslot:SetPosition({ X = 0, Y = 60 })
    end)
    TT.until_ = 0
    UI.toast = TT
    UI.ready = true
    log("overlay attached to %s (root %s)", className(host), className(root))
    return true
end

function UI.alive() return UI.ready and valid(UI.canvas) and valid(UI.host) end

function UI.applyTextSize()
    local key = tostring(S.textBg) .. S.textBgA .. "," .. S.textOut
    if UI.textKey ~= key then
        UI.textKey = key
        for _, l in ipairs(UI.allText) do UI.styleText(l) end
    end
    if UI.textSize == S.textSize then return end
    for _, l in ipairs(UI.labels) do setFontSize(l.tb, S.textSize) end
    for _, l in ipairs(UI.marks) do setFontSize(l.tb, S.textSize) end
    UI.textSize = S.textSize
end

function UI.hideWorld()
    for _, l in ipairs(UI.labels) do pcall(hideEl, l) end
    for _, d in ipairs(UI.dots) do pcall(hideEl, d) end
    for _, l in ipairs(UI.marks) do pcall(hideEl, l) end
    for _, d in ipairs(UI.mdots or {}) do pcall(hideEl, d) end
    for _, d in ipairs(UI.lines or {}) do pcall(hideEl, d) end
    if UI.coordLabel then pcall(hideEl, UI.coordLabel) end
    if UI.hideHud then UI.hideHud() end
    for _, b in ipairs(UI.bars or {}) do pcall(hideEl, b[1]); pcall(hideEl, b[2]) end
    for _, m in ipairs({ UI.fcYou or false, UI.fcStart or false }) do if m then pcall(hideEl, m.l); pcall(hideEl, m.d) end end
    if UI.shotLabel then pcall(hideEl, UI.shotLabel) end
    for _, l in ipairs(UI.atkL or {}) do pcall(hideEl, l) end
end

local pendingToast = nil
local function toast(msg) pendingToast = msg; log("%s", msg) end

------------------------------------------------------------------------------
-- Projection: camera rotation (pitch, yaw, roll) as axes like UE's FRotationMatrix.
------------------------------------------------------------------------------
local Cam = {}

function Cam.update(pc)
    local cm = pc.PlayerCameraManager
    if not valid(cm) then return false end
    local loc = cm:GetCameraLocation()
    local rot = cm:GetCameraRotation()
    local fov = cm:GetFOVAngle()
    local vs = wll():GetViewportSize(pc)
    local scale = wll():GetViewportScale(pc)
    if not vs or (vs.X or 0) <= 0 then return false end
    if not scale or scale <= 0 then scale = 1 end
    local p, y, r = math.rad(rot.Pitch or 0), math.rad(rot.Yaw or 0), math.rad(rot.Roll or 0)
    local sp, cp, sy, cy, sr, cr = math.sin(p), math.cos(p), math.sin(y), math.cos(y), math.sin(r), math.cos(r)
    Cam.x, Cam.y, Cam.z = loc.X, loc.Y, loc.Z
    Cam.fx, Cam.fy, Cam.fz = cp * cy, cp * sy, sp
    Cam.rx, Cam.ry, Cam.rz = sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, -sr * cp
    Cam.ux, Cam.uy, Cam.uz = -(cr * sp * cy + sr * sy), cy * sr - cr * sp * sy, cr * cp
    Cam.w, Cam.h = vs.X, vs.Y
    Cam.f = (vs.X * 0.5) / math.tan(math.rad((fov and fov > 1) and fov or 90) * 0.5)
    Cam.scale = UI.canvasW and vs.X / UI.canvasW or scale
    Cam.ok = true
    return true
end

-- screen x, y (slate units), distance (m); x = nil when off screen
function Cam.project(x, y, z)
    local dx, dy, dz = x - Cam.x, y - Cam.y, z - Cam.z
    local depth = dx * Cam.fx + dy * Cam.fy + dz * Cam.fz
    local dist = vlen(dx, dy, dz) / 100
    if depth < 10 then return nil, nil, dist end
    local sx = Cam.w * 0.5 + (dx * Cam.rx + dy * Cam.ry + dz * Cam.rz) * Cam.f / depth
    local sy = Cam.h * 0.5 - (dx * Cam.ux + dy * Cam.uy + dz * Cam.uz) * Cam.f / depth
    if sx < -100 or sy < -100 or sx > Cam.w + 100 or sy > Cam.h + 100 then return nil, nil, dist end
    return sx / Cam.scale, sy / Cam.scale, dist
end

local function hx(h)
    local function ch(i)
        local c = tonumber(h:sub(i, i + 1), 16) / 255
        return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
    end
    return { ch(2), ch(4), ch(6) }
end

-- work queued by key callbacks for the next game frame
local queue = {}
local function onGameThread(fn) queue[#queue + 1] = fn end
local function withPawn(fn) onGameThread(function() local pc = getPC(); local p = getPawn(pc); if pc and p then fn(pc, p) end end) end
function UI.dropQueue() queue = {} end

------------------------------------------------------------------------------
-- ESP. Every class is a source with its own interval. One step per frame: either one
-- object search (FindAllOf, the expensive call in a world this large, so its cost decides
-- how often it is repeated) or CFG.ACTORS_PER_FRAME actors of the running source.
-- Results are kept as numbers and strings; only moving things keep an actor reference.
------------------------------------------------------------------------------
for _, o in ipairs(ORES) do o.col = hx(o.col) end
function UI.row(o, field)                -- RowName of a data table row handle, nil when empty
    local ok, s = pcall(function() return o[field].RowName:ToString() end)
    if ok and type(s) == "string" and s ~= "" and s ~= "None" then return s end
    return nil
end
function UI.pretty(n)
    n = (n or "?"):gsub("_", " "):gsub("(%l)(%u)", "%1 %2"):gsub("%s+", " ")
    return (n:gsub("^%s+", ""):gsub("%s+$", ""))
end
function UI.yes(v) return v == true or v == 1 end

-- class check, remembered per class name. A property the class does not have comes back as an
-- empty object, and one call on that crashes the game, so check before reading optional ones.
UI.isa = {}
function UI.isA(a, cn, base)
    local k = cn .. "|" .. base
    if UI.isa[k] == nil then
        local c = lib("/Script/Icarus." .. base)
        if not valid(c) then return false end
        local ok, r = pcall(function() return a:IsA(c) end)
        UI.isa[k] = ok and r == true
    end
    return UI.isa[k]
end

local ESP = { depSeen = {}, list = {}, count = 0, names = {}, nextMerge = 0, nextSearch = 0, tames = {}, mem = {}, oreNames = {} }
ESP.KINDS = {
    { id = "creature", label = "Creatures",      setting = "espCreature", range = "liveRange", col = hx("#ff9a5a") },
    { id = "tame",     label = "Tames / mounts", setting = "espTame",     range = "liveRange", col = hx("#4dff6a") },
    { id = "player",   label = "Players",        setting = "espPlayers",  range = "poiRange",  col = hx("#58c8ff") },
    { id = "ore",      label = "Ores",           setting = "espOre",      range = "oreRange",  col = hx("#ffd45a") },
    { id = "deep",     label = "Deep ore",       setting = "espDeep",     range = "deepRange", col = hx("#e0b060") },
    { id = "exotic",   label = "Exotics",        setting = "espExotic",   range = "deepRange", col = hx("#d070ff") },
    { id = "cave",     label = "Caves",          setting = "espCave",     range = "poiRange",  col = hx("#c8b090") },
    { id = "point",    label = "Geysers / clues",setting = "espPoint",    range = "poiRange",  col = hx("#5dffc0") },
    { id = "ship",     label = "Ships / graves", setting = "espShip",     range = "poiRange",  col = hx("#ffffff") },
    { id = "item",     label = "Items",          setting = "espItem",     range = "itemRange", col = hx("#ffe88a") },
    { id = "corpse",   label = "Corpses",        setting = "espCorpse",   range = "itemRange", col = hx("#a08080") },
}
ESP.K = {}
for _, k in ipairs(ESP.KINDS) do ESP.K[k.id] = k end
ESP.HUNT = hx("#ff3838")

function ESP.oreOf(name)
    local n = (name or ""):lower()
    for _, o in ipairs(ORES) do
        for _, w in ipairs(o.keys) do if n:find(w, 1, true) then return o end end
    end
    return ORES[#ORES]
end
function ESP.hidden(a)
    local ok, h = pcall(function() return a.bHidden end)
    return ok and UI.yes(h)
end

function ESP.playerName(a)
    local n
    local ps = UI.sub(a, "PlayerState")
    if ps then pcall(function() n = toStr(ps:GetPlayerName()) end) end
    return (n and n ~= "") and n or "Prospector"
end
function ESP.npcName(a, cn)
    local n
    if UI.isA(a, cn, "IcarusNPCGOAPCharacter") then
        pcall(function() n = toStr(a.EpicCreatureName) end)
        if n and n:find("%S") then return n end
        n = UI.row(a, "AISetup")
    end
    n = n or UI.row(a, "AISetupRow")
    if n then return UI.pretty(n) end
    n = ESP.names[cn]
    if not n then n = prettyClass(cn):gsub("^NPC ", ""):gsub(" Character", ""); ESP.names[cn] = n end
    return n
end
function ESP.capsule(a, e)
    local cap = UI.sub(a, "CapsuleComponent")
    if cap then pcall(function()
        local r, h = cap:GetScaledCapsuleRadius(), cap:GetScaledCapsuleHalfHeight()
        if type(r) == "number" and type(h) == "number" then e.rad, e.hh = r, h end
    end) end
end

ESP.READ = {}
function ESP.READ.player(a, e)
    if e.key == ESP.me or e.key == ESP.me2 then return nil end
    e.kind, e.name, e.actor = ESP.K.player, ESP.playerName(a), a
    local st = UI.sub(a, "ActorState")
    if st then e.hp, e.max = tonumber(st.Health), tonumber(st.MaxHealth) end
    ESP.capsule(a, e)
    return e
end
function ESP.READ.npc(a, e, cn)
    local st = UI.sub(a, "ActorState")
    if st then
        local alive = tonumber(st.CurrentAliveState)
        if alive == 1 then return nil end                       -- EAliveState.Dead
        e.hp, e.max, e.lvl = tonumber(st.Health), tonumber(st.MaxHealth), tonumber(st.Level)
        if e.hp and e.max and e.max > 0 and e.hp <= 0 then return nil end
    end
    local t = ESP.tames[e.key]
    if (t and t.state > 0) or UI.isA(a, cn, "IcarusMountCharacter") then e.kind = ESP.K.tame else e.kind = ESP.K.creature end
    e.name, e.actor, e.npc = ESP.npcName(a, cn), a, true
    e.cn, e.beast = cn, UI.isA(a, cn, "IcarusNPCGOAPCharacter")     -- traders and the like are no beasts
    if t and t.state == 0 and t.prog > 0 then e.note = string.format("taming %.0f%%", t.prog <= 1 and t.prog * 100 or t.prog) end
    if e.kind == ESP.K.tame and UI.isA(a, cn, "IcarusMountCharacter") then
        local mn
        pcall(function() mn = toStr(a.MountName) end)
        if mn and mn:find("%S") then e.name = mn .. " (" .. e.name .. ")" end
    end
    local tg = UI.sub(a, "CurrentTarget")
    e.hunts = tg ~= nil and (addr(tg) == ESP.me or addr(tg) == ESP.me2)
    ESP.capsule(a, e)
    return e
end
-- Cave worms, land sharks and sand worms are no NPC characters but pawns of their own
-- (BP_FactionBoss_*): body in MainMesh, no capsule, level on the pawn, target in TargetActor.
-- Their position is where they stick in the ground, so labels and boxes are lifted to the body.
function ESP.READ.worm(a, e, cn)
    local st = UI.sub(a, "ActorState")
    if not st or tonumber(st.CurrentAliveState) == 1 then return nil end
    e.hp, e.max = tonumber(st.Health), tonumber(st.MaxHealth)
    if e.hp and e.max and e.max > 0 and e.hp <= 0 then return nil end
    e.lvl = tonumber(a.CurrentLevel)
    local n
    pcall(function() n = toStr(a.EpicCreatureName) end)
    if not n or not n:find("%S") then n = UI.row(a, "AISetup"); n = n and UI.pretty(n) end
    e.name = n or (prettyClass(cn):gsub("^CRE ", ""):gsub("^Faction Boss ", ""))
    e.kind, e.actor, e.npc, e.beast, e.cn = ESP.K.creature, a, true, true, cn
    e.mesh, e.target = "MainMesh", "TargetActor"
    e.worm = cn:find("[Ww]orm") ~= nil or cn:find("LandShark") ~= nil      -- only these have HeadBone and CritArea_Mouth
    if e.worm then e.wr = { CritArea_Mouth = 45 } end
    local tg = UI.sub(a, "TargetActor")
    e.hunts = tg ~= nil and (addr(tg) == ESP.me or addr(tg) == ESP.me2)
    local _, _, hz = ESP.wormHead(a, e)
    e.hh, e.rad = clamp(((hz or e.z) - e.z) * 0.5, 80, 500), 90
    e.lift = e.hh
    local cs = e.worm and tonumber(a.CurrentState)               -- 0 = in the ground (head 1.1 m below it), 1 = came out (log 26 Dec)
    e.deep = cs == 0
    if cs then logOnce("wstate" .. cn .. cs, "worm state: %s %d, head %.0f above the ground", cn, cs, (hz or e.z) - e.z) end
    e.z = e.z + e.lift
    logOnce("worm" .. cn, "worm: %s (%s), level %s, health %s / %s, head %.0f above the ground", e.name, cn, tostring(e.lvl), tostring(e.hp), tostring(e.max), (hz or 0) - (e.z - e.lift))
    return e
end
function ESP.wormHead(a, e)                                      -- the mouth, else the head bone
    if not e.worm then return nil end
    local c = UI.sub(a, "CritArea_Mouth")
    local ok, l = pcall(function() return c and c:K2_GetComponentLocation() end)
    if ok and l and l.X then return l.X, l.Y, l.Z end
    local mesh = UI.sub(a, "MainMesh")
    ok, l = pcall(function() return mesh and mesh:GetSocketLocation(a.HeadBone) end)
    if ok and l and l.X then return l.X, l.Y, l.Z end
end
function ESP.READ.voxel(a, e)
    if ESP.hidden(a) then return nil end                          -- waiting in the game's actor pool
    local mined = false
    pcall(function() mined = UI.yes(a.VoxelState.bIsFullyMined) end)
    if mined then return nil end
    -- name and type are read once per rock; the position tells whether the address is still the same rock
    local m = ESP.mem[e.key]
    if not m or m.x ~= e.x or m.y ~= e.y then
        local rn = UI.row(a, "VoxelSetupRow") or UI.row(a, "NonDeterministicVoxelSetup")
        local n = rn and UI.pretty((rn:gsub("_?[Vv]oxel_?", ""):gsub("_Normal$", ""))) or "Ore"
        m = { x = e.x, y = e.y, name = n ~= "" and n or "Ore", kind = ESP.K.ore }
        m.ore = ESP.oreOf(m.name)
        local low = (rn or ""):lower()
        if low:find("exotic", 1, true) or (low:find("meta", 1, true) and not low:find("metal", 1, true)) then m.kind, m.name = ESP.K.exotic, "Exotic rock" end
        if m.name == "Metal" then m.name = "Iron" end            -- the game's row name for iron ore
        if rn and not ESP.oreNames[rn] then ESP.oreNames[rn] = true; log("ore row: %s -> %s", rn, m.ore.label) end
        ESP.mem[e.key] = m
    end
    e.kind, e.name, e.ore, e.rock = m.kind, m.name, m.ore, a      -- rock: for the ore miner, checked before every use
    return e
end
function ESP.READ.deposit(a, e, cn)
    local left = tonumber(a.ResourceRemaining)
    local ty = UI.row(a, "Type")
    local empty, hid = UI.yes(a.IsEmptied), ESP.hidden(a)
    local k = cn .. " " .. tostring(ty) .. (empty and " emptied" or "") .. (hid and " hidden" or "") .. ((left or 0) > 0 and "" or " no amount")
    ESP.depSeen[k] = (ESP.depSeen[k] or 0) + 1
    if empty or hid then return nil end
    if cn:find("MetaDeposit") then e.kind, e.name = ESP.K.exotic, "Exotics"
    else
        e.kind, e.name = ESP.K.deep, "Deep " .. UI.pretty(ty or "ore")
        e.ore = ty and ESP.oreOf(ty) or nil
        if e.ore == ORES[#ORES] then e.ore = nil end
    end
    if left and left > 0 then e.note = left .. " left" end
    return e
end
function ESP.READ.item(a, e, cn)
    if cn:find("Gravestone") or cn:find("_Corpse") then return nil end    -- they have their own source
    local ctx = tonumber(a.SpawnedContext) or 0
    if ctx > 1 then return nil end                                 -- 0 none, 1 world; the rest is worn, built or stored
    if ESP.hidden(a) then return nil end
    local p
    pcall(function() p = a:GetAttachParentActor() end)
    if valid(p) then return nil end
    local rn
    pcall(function() rn = a.ItemData.ItemStaticData.RowName:ToString() end)
    if not rn or rn == "" or rn == "None" then rn = prettyClass(cn) end
    e.kind, e.name = ESP.K.item, UI.pretty((rn:gsub("^Item_", "")))
    return e
end
function ESP.READ.corpse(a, e, cn)
    if cn:find("Gravestone") then return nil end
    local p
    pcall(function() p = a:GetAttachParentActor() end)
    if valid(p) then return nil end
    e.kind, e.name = ESP.K.corpse, UI.pretty(UI.row(a, "AISetupRowHandle") or prettyClass(cn):gsub(" Corpse", "")) .. " corpse"
    return e
end
function ESP.READ.grave(a, e)
    e.kind, e.name = ESP.K.ship, "Grave"
    if ESP.myGrave == e.key then e.name, e.always = "YOUR GRAVE", true end
    return e
end
function ESP.READ.ship(a, e)
    e.kind, e.name = ESP.K.ship, "Dropship"
    if ESP.myShip == e.key then e.name, e.always = "YOUR DROPSHIP", true end
    return e
end
function ESP.READ.fixed(a, e, cn, src)
    e.kind, e.name = ESP.K[src.kind], src.name
    return e
end
function ESP.READ.taming(c)                                      -- component, no location
    local o = UI.sub(c, "OwnerNPC")
    if o then ESP.J.tames[addr(o)] = { state = tonumber(c.TamedState) or 0, prog = tonumber(c.TamingProgress) or 0 } end
    return nil
end

-- every = seconds between two searches of the class; on = settings that need it; range = read further only inside it
ESP.SRC = {
    { cls = "IcarusPawn",            every = 2,  read = "worm",   on = { "espCreature", "cardOn", "aimOn", "wallShot" }, range = "liveRange" },
    { cls = "IcarusTamingComponent", every = 6,  read = "taming", on = { "espCreature", "espTame", "cardOn", "aimOn", "wallShot" }, comp = true },
    { cls = "IcarusNPCCharacter",    every = 2,  read = "npc",    on = { "espCreature", "espTame", "cardOn", "aimOn", "wallShot" }, range = "liveRange" },
    { cls = "IcarusPlayerCharacter", every = 3,  read = "player", on = { "espPlayers" }, range = "poiRange" },
    { cls = "VoxelResource",         every = 8,  read = "voxel",  on = { "espOre", "espExotic", "mineOn" }, range = "oreRange" },
    { cls = "ResourceDeposit",       every = 15, read = "deposit",on = { "espDeep", "espExotic" }, range = "deepRange" },
    { cls = "BP_MetaDeposit_Uranium_C", every = 20, read = "fixed", kind = "exotic", name = "Uranium exotics", on = { "espExotic" }, range = "deepRange" },
    { cls = "BP_Exotic_Plant_C",     every = 20, read = "fixed", kind = "exotic", name = "Exotic plant", on = { "espExotic" }, range = "deepRange" },
    { cls = "CaveEntranceBase",      every = 30, read = "fixed", kind = "cave", name = "Cave", on = { "espCave" }, range = "poiRange" },
    { cls = "InstancedCaveEntrance", every = 30, read = "fixed", kind = "cave", name = "Cave", on = { "espCave" }, range = "poiRange" },
    { cls = "EnzymeGeyser",          every = 30, read = "fixed", kind = "point", name = "Enzyme geyser", on = { "espPoint" }, range = "poiRange" },
    { cls = "BP_OilGeyser_C",        every = 30, read = "fixed", kind = "point", name = "Oil geyser", on = { "espPoint" }, range = "poiRange" },
    { cls = "HuntingClue",           every = 10, read = "fixed", kind = "point", name = "Hunting clue", on = { "espPoint" }, range = "poiRange" },
    { cls = "GravestoneBase",        every = 10, read = "grave", on = { "espShip" } },
    { cls = "IcarusRocket",          every = 15, read = "ship",  on = { "espShip" } },
    { cls = "StaticItem",            every = 5,  read = "item",  on = { "espItem" }, range = "itemRange" },
    { cls = "SkeletalItem",          every = 5,  read = "item",  on = { "espItem" }, range = "itemRange" },
    { cls = "IcarusCorpse",          every = 6,  read = "corpse",on = { "espCorpse" }, range = "itemRange" },
}
-- what the minimap shows. Players, animals and ores have their own switch there, whatever Visuals says; the rest needs both
ESP.MAPKEY = { espPlayers = "mapPlayers", espCreature = "mapAnimals", espTame = "mapAnimals", espOre = "mapOres", espDeep = "mapOres", espExotic = "mapOres" }
function ESP.onMap(setting)
    if not S.mapOn then return false end
    local k = ESP.MAPKEY[setting]
    if k then return S[k] end
    return S.mapOther and S[setting]
end
function ESP.wanted(src)
    for _, k in ipairs(src.on) do
        if k == "mineOn" then if S.mineOn and S.mineOre then return true end
        elseif S[k] and (S.esp or k == "cardOn" or k == "aimOn" or k == "wallShot") then return true
        elseif k:sub(1, 3) == "esp" and ESP.onMap(k) then return true end
    end
    return false
end
function ESP.restart()                                          -- a setting changed: search again soon
    for _, s in ipairs(ESP.SRC) do s.next = 0 end
    ESP.nextMerge = 0
end
function ESP.forget()                                           -- world or pawn change: no game calls in here
    for _, s in ipairs(ESP.SRC) do s.out, s.next, s.n, s.cost = nil, nil, nil, nil end
    ESP.list, ESP.count, ESP.J, ESP.tames, ESP.nextMerge, ESP.nextSearch, ESP.target = {}, 0, nil, {}, 0, 0, nil
    ESP.npcs, ESP.atkList, ESP.map = {}, {}, {}
end

-- Quick look for creatures that just appeared. The normal search comes every 2 s and waits behind the others (2000 ores =
-- about 80 frames), so an animal that spawned close by was at the player before it had a label (user, 27 Dec).
-- Only creatures that are not in the list yet are read, the rest costs one address each.
function ESP.fresh(pawn, now)
    if now < (ESP.freshAt or 0) or now < (ESP.nextSearch or 0) then return false end      -- never two searches in a row
    ESP.freshAt = now + 0.4
    local s
    for _, q in ipairs(ESP.SRC) do if q.read == "npc" then s = q; break end end
    if not s or not s.out or not ESP.wanted(s) or (ESP.J and ESP.J.src == s) then return false end
    local mx, my, mz = actorLoc(pawn)
    if not mx then return false end
    local t0 = UI.wall()
    local all = FindAllOf(s.cls) or {}
    ESP.nextSearch = now + CFG.SEARCH_GAP
    local pause = now + (UI.wall() - t0) * CFG.COST_K            -- slow PC: both searches share the pause
    ESP.freshAt = math.max(now + 0.4, pause)
    if pause > now + s.every then s.next = math.max(s.next or 0, pause) end      -- only then: else the normal one never gets its turn
    local known, n = {}, 0
    for _, e in ipairs(s.out) do known[e.key] = true end
    for _, a in ipairs(all) do
        if n >= 10 then break end                                -- a big pack: the rest at the next look
        if valid(a) and not known[addr(a)] and not UI.dying(a) then
            local x, y, z = actorLoc(a)
            local d = x and vlen(x - mx, y - my, z - mz)
            if d and d <= S[s.range] * 100 * 1.25 then
                local ok, e = pcall(ESP.READ[s.read], a, { x = x, y = y, z = z, key = addr(a) }, className(a), s)
                if not ok then logErr("read new " .. s.cls, e)
                elseif e then
                    s.out[#s.out + 1], n = e, n + 1
                    ESP.freshN = (ESP.freshN or 0) + 1
                    if ESP.freshN <= 60 then log("esp: new creature %s at %.0f m%s", tostring(e.cn), d / 100, e.hunts and ", after you" or "") end
                end
            end
        end
    end
    if n > 0 then ESP.merge(pawn) end                        -- on the screen now, not when the running search is done
    return true
end
function ESP.step(pc, pawn, now)
    if ESP.fresh(pawn, now) then return end
    local J = ESP.J
    if J then
        local src = J.src
        local stop = math.min(#J.all, J.pos + CFG.ACTORS_PER_FRAME)
        local fn = ESP.READ[src.read]
        local range = src.range and S[src.range] * 100 * 1.25 or nil
        for i = J.pos + 1, stop do
            local a = J.all[i]
            if valid(a) and not (not src.comp and UI.dying(a)) then
                if src.comp then pcall(fn, a)
                else
                    local x, y, z = actorLoc(a)
                    if x and (not range or vlen(x - J.x, y - J.y, z - J.z) <= range) then
                        local ok, e = pcall(fn, a, { x = x, y = y, z = z, key = addr(a) }, className(a), src)
                        if not ok then logErr("read " .. src.cls, e) elseif e then J.out[#J.out + 1] = e end
                    end
                end
            end
        end
        J.pos = stop
        if stop >= #J.all then
            src.out = J.out
            if src.comp then ESP.tames = J.tames end
            if src.read == "deposit" then
                local p = {}
                for k, n in pairs(ESP.depSeen) do p[#p + 1] = n .. " x " .. k end
                table.sort(p)
                p = table.concat(p, " | ")
                ESP.depSeen = {}
                if p ~= ESP.depLast and now >= (ESP.depAt or 0) then ESP.depLast, ESP.depAt = p, now + 60; log("deposits in range: %s", p) end
            end
            ESP.J = nil
            if src.first == nil then src.first = true; ESP.nextMerge = 0 end
        end
        return
    end
    if now >= ESP.nextMerge then ESP.nextMerge = now + CFG.MERGE_SEC; ESP.merge(pawn); return end
    if now < ESP.nextSearch then return end
    local best, late
    for _, s in ipairs(ESP.SRC) do
        if ESP.wanted(s) then
            local l = now - (s.next or 0)
            if l >= 0 and (not late or l > late) then best, late = s, l end
        elseif s.out then s.out = nil end
    end
    if not best then return end
    local x, y, z = actorLoc(pawn)
    if not x then return end
    ESP.me = addr(pawn)
    local g, r = UI.sub(pc, "AssignedGravestone"), UI.sub(pc, "AssignedDropship")
    ESP.myGrave, ESP.myShip = g and addr(g) or nil, r and addr(r) or nil
    local t0 = UI.wall()
    local all = FindAllOf(best.cls) or {}
    local cost = UI.wall() - t0
    best.cost = math.max(best.cost or 0, cost)
    best.n = #all
    best.next = now + math.max(best.every, cost * CFG.COST_K)
    if best.read == "npc" then ESP.freshAt = now + math.max(0.4, cost * CFG.COST_K) end
    ESP.nextSearch = now + CFG.SEARCH_GAP
    ESP.J = { src = best, all = all, pos = 0, out = {}, tames = {}, x = x, y = y, z = z }
end
function UI.wall() return os.clock() end

function ESP.statLog(now)
    if now < (ESP.statAt or 0) then return end
    ESP.statAt = now + 60
    local parts = {}
    for _, s in ipairs(ESP.SRC) do
        if s.n then parts[#parts + 1] = string.format("%s %d/%d %.1fms", s.cls, s.out and #s.out or 0, s.n, (s.cost or 0) * 1000) end
        s.cost = nil
    end
    if #parts > 0 then log("esp scan (shown / found, slowest search): %s", table.concat(parts, " | ")) end
end

-- list to draw: distance and chip filters over the stored results, nearest first
function ESP.merge(pawn)
    local mx, my, mz = actorLoc(pawn)
    if not mx or not (S.esp or S.cardOn or S.aimOn or S.mapOn) then ESP.list, ESP.count, ESP.npcs, ESP.map = {}, 0, {}, {}; return end
    local list, npcs, map = {}, {}, {}
    for _, s in ipairs(ESP.SRC) do
        for _, e in ipairs(s.out or {}) do if e.key ~= ESP.me and e.key ~= ESP.me2 then      -- yourself and the animal you ride
            e.d = vlen(e.x - mx, e.y - my, e.z - mz)
            if e.npc and e.d <= S.liveRange * 100 then npcs[#npcs + 1] = e end
            local lab, dot = S.esp and S[e.kind.setting], ESP.onMap(e.kind.setting)
            if (lab or dot) and (e.always or e.d <= S[e.kind.range] * 100)
               and not (e.ore and (e.kind.id == "ore" or e.kind.id == "deep") and not S["ore_" .. e.ore.id]) then
                e.col = e.hunts and ESP.HUNT or (e.ore and e.ore.col) or e.kind.col
                if lab then list[#list + 1] = e end
                if dot then map[#map + 1] = e end
            end
        end end
    end
    ESP.npcs = npcs
    table.sort(map, function(p, q)                               -- players first: they never fall out of the dot limit
        local a, b = p.kind.id == "player", q.kind.id == "player"
        if a ~= b then return a end
        return p.d < q.d
    end)
    ESP.map = map
    table.sort(list, function(p, q)
        local a, b = p.kind.id == "player" or p.always or false, q.kind.id == "player" or q.always or false
        if a ~= b then return a end
        return p.d < q.d
    end)
    local out, ores, others = {}, 0, 0
    for _, e in ipairs(list) do
        if #out >= CFG.ESP_POOL then break end
        if e.kind.id == "ore" then
            if ores < S.oreMax then ores = ores + 1; out[#out + 1] = e end
        elseif others < S.espMax then others = others + 1; out[#out + 1] = e end
    end
    ESP.list, ESP.count = out, #out
end

local function toList(arr)
    local list = {}
    if type(arr) == "table" and not arr.ForEach then
        for _, v in ipairs(arr) do list[#list + 1] = unwrap(v) end
    elseif arr ~= nil then
        pcall(function() arr:ForEach(function(_, v) list[#list + 1] = unwrap(v) end) end)
    end
    return list
end
------------------------------------------------------------------------------
-- 3D boxes and tracer lines: thin Image widgets rotated with SetRenderTransformAngle
-- (the G2 zone-line method).
------------------------------------------------------------------------------
UI.lines, ESP.ln = {}, 0
function ESP.line(x1, y1, x2, y2, col, thick)
    ESP.ln = ESP.ln + 1
    local l = UI.lines[ESP.ln]
    if not l then l = ESP.newLine(); UI.lines[ESP.ln] = l end
    ESP.setLine(l, x1, y1, x2, y2, col, thick)
end
function ESP.newLine()
    local img, slot = newImage("Line", Z.dot)
    styleBrush(img)
    pcall(function() slot:SetAlignment({ X = 0.5, Y = 0.5 }) end)
    return { widget = img, img = img, slot = slot, shown = false }
end
function ESP.setLine(l, x1, y1, x2, y2, col, thick)
    local ck = col[1] .. "," .. col[2] .. "," .. col[3]
    if l.ckey ~= ck then l.img:SetColorAndOpacity({ R = col[1], G = col[2], B = col[3], A = 0.9 }); l.ckey = ck end
    local dx, dy = x2 - x1, y2 - y1
    local cx, cy, len = (x1 + x2) * 0.5, (y1 + y2) * 0.5, math.sqrt(dx * dx + dy * dy) + thick * 0.5
    if l.x == nil or math.abs(l.x - cx) > 1 or math.abs(l.y - cy) > 1 then l.slot:SetPosition({ X = cx, Y = cy }); l.x, l.y = cx, cy end
    if l.w == nil or math.abs(l.w - len) > 1 then l.slot:SetSize({ X = len, Y = thick }); l.w, l.h = len, thick end
    local ang = math.deg(math.atan(dy, dx))
    if l.ang == nil or math.abs(l.ang - ang) > 0.5 then pcall(function() l.img:SetRenderTransformAngle(ang) end); l.ang = ang end
    showEl(l)
end

ESP.EDGES = { { 1, 2 }, { 2, 4 }, { 4, 3 }, { 3, 1 }, { 5, 6 }, { 6, 8 }, { 8, 7 }, { 7, 5 }, { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 } }
-- b = { ux.., ax.., bx.., hu, ha, hb } around centre (x, y, z); returns false when a corner is behind the camera
function ESP.box3d(x, y, z, b, col)
    local pts = {}
    local i = 0
    for su = -1, 1, 2 do
        for sb = -1, 1, 2 do
            for sa = -1, 1, 2 do
                i = i + 1
                local px = x + b.ux * su * b.hu + b.ax * sa * b.ha + b.bx * sb * b.hb
                local py = y + b.uy * su * b.hu + b.ay * sa * b.ha + b.by * sb * b.hb
                local pz = z + b.uz * su * b.hu + b.az * sa * b.ha + b.bz * sb * b.hb
                local sx, sy = Cam.project(px, py, pz)
                if not sx then return false end
                pts[i] = { sx, sy }
            end
        end
    end
    for _, e in ipairs(ESP.EDGES) do
        local p, q = pts[e[1]], pts[e[2]]
        ESP.line(p[1], p[2], q[1], q[2], col, 1.5)
    end
    return true
end

------------------------------------------------------------------------------
-- Bones. The bone list (name + nearest kept parent) is read once per skeletal mesh asset, one
-- asset per frame; helper bones are left out. Drawing: one position call per kept bone.
------------------------------------------------------------------------------
ESP.SKIP_BONE = { "finger", "thumb", "index", "middle", "ring_", "pinky", "twist", "^ik", "_ik", "root", "_end", "nub", "ball", "toe",
                  "corrective", "attach", "socket", "weapon", "prop", "eye", "jaw", "tongue", "hair", "cloth", "brow", "cheek", "teeth",
                  "nose", "camera", "^vb", "dummy", "helper", "slot", "feather", "whisker", "hoof", "claw", "saddle", "fur",
                  "%f[%a]ear", "%f[%a]lip", "%f[%a]lid" }
ESP.boneSets = {}
ESP.MESH_NPC, ESP.MESH_PLR = { "Mesh" }, { "TPMeshFull", "Mesh", "TPMeshSimple" }
function ESP.boneSet(mesh)
    local sk = UI.sub(mesh, "SkeletalMesh")
    if not sk then return nil end
    local ok, key = pcall(function() return sk:GetFName():ToString() end)
    if not ok then return nil end
    local c = ESP.boneSets[key]
    if c then return c end
    if ESP.boneFrame == ESP.frame then return nil end             -- one list per frame
    ESP.boneFrame = ESP.frame
    local n = 0
    pcall(function() n = tonumber(mesh:GetNumBones()) or 0 end)
    local names, parent, keep = {}, {}, {}
    for i = 0, math.min(n, 400) - 1 do
        local nm
        pcall(function() nm = mesh:GetBoneName(i):ToString() end)
        if nm and nm ~= "None" then
            names[#names + 1] = nm
            pcall(function() parent[nm] = mesh:GetParentBone(FName(nm)):ToString() end)
            local l, good = nm:lower(), true
            for _, pat in ipairs(ESP.SKIP_BONE) do if l:find(pat) then good = false; break end end
            keep[nm] = good
        end
    end
    local segs, used, list = {}, {}, {}
    for _, nm in ipairs(names) do
        local p, guard = parent[nm], 0
        while p and p ~= "None" and not keep[p] and guard < 30 do p = parent[p]; guard = guard + 1 end
        if keep[nm] and p and keep[p] and #segs < 45 then
            segs[#segs + 1] = { nm, p }
            for _, b in ipairs({ nm, p }) do if not used[b] then used[b] = true; list[#list + 1] = { name = b, f = FName(b) } end end
        end
    end
    c = { segs = segs, bones = list, names = names, parent = parent }
    ESP.boneSets[key] = c
    log("bones: %s has %d bones, %d drawn in %d lines", key, #names, #list, #segs)
    return c
end
function ESP.bones(e)
    local mesh, c
    for _, f in ipairs(e.mesh and { e.mesh } or e.npc and ESP.MESH_NPC or ESP.MESH_PLR) do         -- players keep their body in another component
        mesh = UI.sub(e.actor, f)
        c = mesh and ESP.boneSet(mesh)
        if c and #c.segs > 0 then break end
    end
    if not c or #c.segs == 0 then return false end
    local pts = {}
    for _, b in ipairs(c.bones) do
        local ok, l = pcall(function() return mesh:GetSocketLocation(b.f) end)
        if ok and l and l.X then
            local sx, sy = Cam.project(l.X, l.Y, l.Z)
            if sx then pts[b.name] = { sx, sy } end
        end
    end
    for _, sg in ipairs(c.segs) do
        local a, b = pts[sg[1]], pts[sg[2]]
        if a and b then ESP.line(a[1], a[2], b[1], b[2], e.col, S.boneThick) end
    end
    return true
end

-- Weak spot: the head only (user, 25 Dec), the game's own CriticalArea_Head component (*Resist* = armour).
-- Their names are read once per class; a component property has the name of its component.
ESP.weakOf = {}
function ESP.weakNames(a, cn)
    local t = ESP.weakOf[cn]
    if t then return t end
    if ESP.weakFrame == ESP.frame then return {} end
    ESP.weakFrame = ESP.frame
    t = {}
    local cls = lib("/Script/Engine.ShapeComponent")
    local ok, arr = pcall(function() return a:K2_GetComponentsByClass(cls) end)
    if not ok then return {} end
    for _, c in ipairs(toList(arr)) do
        if valid(c) then
            local okN, n = pcall(function() return c:GetFName():ToString() end)
            if okN and n:lower():find("^crit") and n:lower():find("head") and not n:lower():find("resist") then t[#t + 1] = n end
        end
    end
    ESP.weakOf[cn] = t
    log("head area: %s -> %s", cn, #t > 0 and table.concat(t, ", ") or "none")
    return t
end
function ESP.weak(e)
    for _, n in ipairs(e.worm and { "CritArea_Mouth" } or ESP.weakNames(e.actor, e.cn)) do
        local c = UI.sub(e.actor, n)
        if c then
            local ok, l = pcall(function() return c:K2_GetComponentLocation() end)
            if ok and l and l.X then
                local sx, sy, d = Cam.project(l.X, l.Y, l.Z)
                if sx then
                    e.wr = e.wr or {}
                    if not e.wr[n] then
                        local r
                        if className(c) ~= "BoxComponent" then pcall(function() r = tonumber(c:GetScaledSphereRadius()) end)
                        end
                        if className(c) == "CapsuleComponent" then pcall(function() r = tonumber(c:GetScaledCapsuleRadius()) end) end
                        e.wr[n] = r and clamp(r, 5, 200) or 20
                    end
                    local r = clamp(e.wr[n] * Cam.f / math.max(d * 100, 50) / Cam.scale, 3, 200)
                    local px, py
                    for i = 0, 10 do
                        local x, y = sx + r * math.cos(i * math.pi / 5), sy + r * math.sin(i * math.pi / 5)
                        if px then ESP.line(px, py, x, y, ESP.HUNT, 1.5) end
                        px, py = x, y
                    end
                end
            end
        end
    end
end

------------------------------------------------------------------------------
-- Attack timer. The creature's running montage tells its position; the hit moments are its
-- damage notifies (on the montage or on the animations in it). Only numbers are kept.
------------------------------------------------------------------------------
ESP.hitsOf = {}
ESP.ATTACK_WORDS = { "attack", "bite", "swipe", "strike", "slam", "claw", "charge", "pounce", "lunge", "spit", "stomp", "kick", "headbutt", "throw", "gore", "sting", "ram" }
function ESP.attackWord(s)
    s = (s or ""):lower()
    for _, w in ipairs(ESP.ATTACK_WORDS) do if s:find(w, 1, true) then return true end end
    return false
end
function ESP.readHits(mont)
    local ok, name = pcall(function() return mont:GetFName():ToString() end)
    if not ok then return nil end
    local H = ESP.hitsOf[name]
    if H then return H end
    local strong, weak, any, seen = {}, {}, {}, {}
    local function scan(asset, map)
        local okL, evs = pcall(function() return toList(asset.Notifies) end)
        for _, ev in ipairs(okL and evs or {}) do
            pcall(function()
                local o, cls = ev.Notify, "?"
                if not valid(o) then o = ev.NotifyStateClass end
                if valid(o) then cls = className(o) end
                local nn = toStr(ev.NotifyName) or ""
                if cls:find("MontageNotify") then nn = toStr(o.NotifyName) or nn end
                seen[cls .. ":" .. nn] = true
                local t = map((tonumber(ev.LinkValue) or 0) + (tonumber(ev.TriggerTimeOffset) or 0))
                if not t then return end
                if cls:find("SetDamageEnabled") then if UI.yes(o.DamageEnabled) then strong[#strong + 1] = t end
                elseif cls:find("ChooseDamageSource") then strong[#strong + 1] = t
                elseif cls:find("MontageNotify") and (ESP.attackWord(nn) or nn:lower():find("hit") or nn:lower():find("damage") or nn:lower():find("fire")) then weak[#weak + 1] = t
                elseif cls:find("MontageNotify") then any[#any + 1] = t end
            end)
        end
    end
    scan(mont, function(t) return t end)
    pcall(function()
        for _, tr in ipairs(toList(mont.SlotAnimTracks)) do
            for _, sg in ipairs(toList(tr.AnimTrack.AnimSegments)) do
                local seq = sg.AnimReference
                if valid(seq) then
                    local sp, a0, a1 = tonumber(sg.StartPos) or 0, tonumber(sg.AnimStartTime) or 0, tonumber(sg.AnimEndTime) or 1e9
                    local rate = math.max(tonumber(sg.AnimPlayRate) or 1, 0.01)
                    scan(seq, function(t) if t < a0 - 0.01 or t > a1 + 0.01 then return nil end return sp + (t - a0) / rate end)
                end
            end
        end
    end)
    local hits = #strong > 0 and strong or #weak > 0 and weak or (ESP.attackWord(name) and any or {})
    table.sort(hits)
    H = { t = {}, attack = #strong > 0 or ESP.attackWord(name), secs = {} }
    for _, t in ipairs(hits) do if #H.t == 0 or t - H.t[#H.t] > 0.15 then H.t[#H.t + 1] = t end end
    pcall(function()
        for _, s in ipairs(toList(mont.CompositeSections)) do H.secs[#H.secs + 1] = { n = s.SectionName:ToString(), t = tonumber(s.LinkValue) or 0 } end
    end)
    table.sort(H.secs, function(a, b) return a.t < b.t end)
    ESP.hitsOf[name] = H
    local l = {}
    for k in pairs(seen) do l[#l + 1] = k end
    table.sort(l)
    local at = {}
    for _, t in ipairs(H.t) do at[#at + 1] = string.format("%.2f", t) end
    log("attack: montage %s, attack %s, hits at [%s] s, %d sections, notifies: %s", name, tostring(H.attack), table.concat(at, " "), #H.secs, table.concat(l, ", "))
    return H
end
-- e.hitAt = clock time of the next hit, e.atk = an attack is running
function ESP.attackTick(e, now)
    if now < (e.atkNext or 0) then return end
    e.atkNext = now + 0.1
    e.atk, e.hitAt = nil, nil
    local an
    local mesh = UI.sub(e.actor, e.mesh or "Mesh")
    if mesh then pcall(function() an = mesh:GetAnimInstance() end) end
    if not valid(an) then return end
    local ok, mont = pcall(function() return an:GetCurrentActiveMontage() end)
    if not ok or not valid(mont) then return end
    local H = ESP.readHits(mont)
    if not H or not H.attack then return end
    e.atk = true
    pcall(function()
        local pos = tonumber(an:Montage_GetPosition(mont))
        local rate = math.max(tonumber(an:Montage_GetPlayRate(mont)) or 1, 0.01)
        if not pos then return end
        local stop = 1e9                                         -- end of the section that is playing
        for _, s in ipairs(H.secs) do if s.t > pos + 0.001 then stop = s.t; break end end
        for _, t in ipairs(H.t) do
            if t >= pos and t < stop then e.hitAt = now + (t - pos) / rate; return end
        end
    end)
end

-- Where a creature is going: its velocity, bent by how fast it was turning just now
function ESP.moveTick(e, now)
    if now < (e.mvNext or 0) then return end
    local dt = now - (e.mvAt or now)
    e.mvNext, e.mvAt = now + 0.1, now
    local ok, v = pcall(function() return e.actor:GetVelocity() end)
    if not ok or not v or not v.X then e.v = nil; return end
    local sp, yaw = vlen(v.X, v.Y, 0), math.atan(v.Y, v.X)
    local turn = 0
    if e.v and e.v.sp > 50 and sp > 50 and dt > 0.02 and dt < 0.5 then
        local d = (yaw - e.v.yaw + math.pi) % (2 * math.pi) - math.pi
        turn = clamp(e.v.turn * 0.6 + d / dt * 0.4, -2.5, 2.5)
    end
    e.v = { sp = sp, yaw = yaw, z = v.Z, turn = turn }
end
function ESP.moveDraw(e)
    local v = e.v
    if not v or v.sp < 50 then return end
    local x, y, z, yaw = e.x, e.y, e.z - (e.hh or 0) * 0.8, v.yaw
    local px, py = Cam.project(x, y, z)
    local n = 8
    local dt = S.moveSec / n
    local turn = v.turn
    for _ = 1, n do
        yaw = yaw + turn * dt
        turn = turn * 0.8                                        -- nobody keeps turning for long
        x, y = x + math.cos(yaw) * v.sp * dt, y + math.sin(yaw) * v.sp * dt
        local sx, sy = Cam.project(x, y, z)
        if sx and px then ESP.line(px, py, sx, sy, ESP.MOVE, 2) end
        px, py = sx, sy
    end
    if px then for _, o in ipairs({ { -5, -5, 5, 5 }, { -5, 5, 5, -5 } }) do ESP.line(px + o[1], py + o[2], px + o[3], py + o[4], ESP.MOVE, 2) end end
end
ESP.MOVE = hx("#ffe640")

-- health: re-read four times a second for what is drawn, the scan itself is slower
function ESP.hpTick(e, now)
    if now < (e.hpNext or 0) then return end
    e.hpNext = now + 0.25
    local st = UI.sub(e.actor, "ActorState")
    if not st then return end
    e.hp, e.max = tonumber(st.Health) or e.hp, tonumber(st.MaxHealth) or e.max
    if tonumber(st.CurrentAliveState) == 1 then e.gone, e.actor = true, nil end
end
function ESP.hpCol(p)
    if p > 0.6 then return { 0.10, 0.75, 0.18 } elseif p > 0.3 then return { 1.0, 0.55, 0.05 } end
    return { 0.95, 0.08, 0.06 }
end
-- one bar = dark frame + fill
function ESP.bar(x, y, w, h, p, col, up)
    ESP.bn = ESP.bn + 1
    UI.bars = UI.bars or {}
    local b = UI.bars[ESP.bn]
    if not b then
        b = {}
        for i = 1, 2 do local img, slot = newImage("Bar", Z.label); styleBrush(img); b[i] = { widget = img, img = img, slot = slot, shown = false } end
        UI.bars[ESP.bn] = b
    end
    local function put(e, x0, y0, w0, h0, c, a)
        if w0 < 0.5 or h0 < 0.5 then hideEl(e); return end
        local ck = c[1] .. "," .. c[2] .. "," .. c[3]
        if e.ckey ~= ck then e.img:SetColorAndOpacity({ R = c[1], G = c[2], B = c[3], A = a }); e.ckey = ck end
        moveSlot(e, x0, y0, w0, h0); showEl(e)
    end
    put(b[1], x - 1, y - 1, w + 2, h + 2, { 0.01, 0.01, 0.015 }, 0.85)
    if up then put(b[2], x, y + h * (1 - p), w, h * p, col, 1) else put(b[2], x, y, w * p, h, col, 1) end
end

function ESP.boxFor(hu, ha, hb)
    return { ux = 0, uy = 0, uz = 1, ax = 1, ay = 0, az = 0, bx = 0, by = 1, bz = 0, hu = hu, ha = ha, hb = hb }
end
function ESP.label(e, dist, now)
    local t = e.name
    if e.npc and S.espLevel and e.lvl and e.lvl > 0 then t = t .. "  Lv " .. e.lvl end
    if e.deep then t = t .. "  in the ground" end
    if e.hp and e.max and e.max > 0 then
        if S.espHealth == 1 then t = t .. string.format("  %d%%", math.floor(e.hp / e.max * 100 + 0.5))
        elseif S.espHealth == 2 then t = t .. string.format("  %d/%d", e.hp, e.max) end
    end
    if e.note then t = t .. "  " .. e.note end
    if S.espDist then t = t .. string.format("  %dm", math.floor(dist + 0.5)) end
    if S.atkTimer and e.atk then t = t .. ((e.hitAt and e.hitAt > now) and string.format("  HIT %.1fs", e.hitAt - now) or "  ATTACK") end
    return t
end
function ESP.draw(now)
    local used = 0
    ESP.frame = (ESP.frame or 0) + 1
    ESP.bn = 0
    local n = { bones = 0, weak = 0, move = 0 }
    ESP.attackScan(now)
    local boxFrame = S.boxFps == 0 or now >= (ESP.nextBox or 0)
    if boxFrame then ESP.nextBox = now + (S.boxFps > 0 and 1 / S.boxFps or 0) - 0.0005; ESP.ln = 0 end
    if S.esp and Cam.ok then
        for _, e in ipairs(ESP.list) do
            if used >= CFG.ESP_POOL then break end
            local ok = true
            if e.actor then
                if valid(e.actor) and not UI.dying(e.actor) then
                    local ax, ay, az = actorLoc(e.actor)
                    if ax then e.x, e.y, e.z = ax, ay, az + (e.lift or 0) end
                else ok, e.actor, e.gone = false, nil, true end
            elseif e.gone then ok = false end
            if ok then
                local x, y, z = e.x, e.y, e.z
                local sx, sy, dist = Cam.project(x, y, z)
                if sx then
                    used = used + 1
                    local isPlr = e.kind.id == "player"
                    if e.actor and (S.espHealth > 0 or S.hpBar > 0) then ESP.hpTick(e, now) end
                    if e.actor and e.npc then
                        if S.movePred and dist <= S.moveRange and n.move < 8 then
                            n.move = n.move + 1; ESP.moveTick(e, now)
                            if boxFrame then ESP.moveDraw(e) end
                        end
                        if boxFrame and S.weakSpots and dist <= S.weakRange and e.kind.id == "creature" and n.weak < 5 then n.weak = n.weak + 1; ESP.weak(e) end
                    end
                    local ly = sy - (e.ldy or 6)
                    local top, tx = nil, sx
                    if e.hh and dist <= S.boxRange then
                        local ax, ay = Cam.project(x, y, z + e.hh)
                        if ax then tx, top = ax, ay end
                    end
                    if boxFrame and e.actor and e.hh and dist <= S.boneRange and ((e.npc and S.npcBones) or (isPlr and S.plrBones)) and n.bones < S.boneMax then
                        n.bones = n.bones + 1; ESP.bones(e)
                    end
                    local boxed = e.hh and dist <= S.boxRange and ((e.npc and S.npcBox) or (isPlr and S.plrBox))
                    if boxed and boxFrame then ESP.box3d(x, y, z, ESP.boxFor(e.hh, e.rad, e.rad), e.col) end
                    if top then ly = math.min(sy - 6, top - 4); e.ldy = sy - ly else e.ldy = nil; ly = sy - 6 end
                    if S.hpBar > 0 and e.hp and e.max and e.max > 0 then
                        local p = clamp(e.hp / e.max, 0, 1)
                        local bx, by
                        if S.hpBar == 2 and top then bx, by = Cam.project(x, y, z - e.hh) end
                        if bx and by - top > 14 then
                            local half = e.rad * Cam.f / math.max(dist * 100, 50) / Cam.scale
                            ESP.bar(math.min(tx, bx) - half - 9, top, 4, by - top, p, ESP.hpCol(p), true)
                        else
                            ESP.bar(sx - 24, ly - 4, 48, 4, p, ESP.hpCol(p))
                            ly = ly - 7
                        end
                    end
                    if boxFrame and S.plrLine and isPlr then ESP.line(Cam.w / Cam.scale * 0.5, Cam.h / Cam.scale - 2, sx, sy, e.col, 1.5) end
                    setLabel(UI.labels[used], ESP.label(e, dist, now), (S.atkTimer and e.atk) and ESP.HUNT or e.col, sx, ly)
                    if S.espDots and not boxed then setDot(UI.dots[used], sx, sy, 6, e.col) else hideEl(UI.dots[used]) end
                end
            end
        end
    end
    for i = used + 1, #UI.labels do hideEl(UI.labels[i]); hideEl(UI.dots[i]) end
    for i = ESP.bn + 1, #(UI.bars or {}) do hideEl(UI.bars[i][1]); hideEl(UI.bars[i][2]) end
    if boxFrame then
        for _, fn in ipairs(ESP.extra) do local ok, err = pcall(fn, now); if not ok then logErr("draw extra", err) end end
        for i = ESP.ln + 1, #UI.lines do hideEl(UI.lines[i]) end
    end
end
ESP.extra = {}                            -- other things made of lines, drawn with every box frame

-- Attacks. Up to 0.5.1 they were read for creatures on the screen only and shown as a few letters
-- at the end of the name, in the red a hunting creature has anyway: nothing to notice in a fight.
-- Now the 6 nearest creatures are read wherever they are, with a mark of their own in the world.
function ESP.attackScan(now)
    local near = {}
    for _, e in ipairs(ESP.npcs or {}) do
        local use = false
        if S.atkTimer and S.esp and S.espCreature and Cam.ok and e.kind == ESP.K.creature and e.actor and e.d <= S.atkRange * 100 + 1000 and valid(e.actor) and not UI.dying(e.actor) then
            local x, y, z = actorLoc(e.actor)
            if x then
                e.x, e.y, e.z = x, y, z + (e.lift or 0)
                e.ad = vlen(e.x - Cam.x, e.y - Cam.y, e.z - Cam.z) / 100
                use = e.ad <= S.atkRange
            end
        end
        if use then near[#near + 1] = e else e.atk, e.hitAt = nil, nil end
    end
    table.sort(near, function(a, b) return a.ad < b.ad end)
    ESP.atkList = {}
    for i, e in ipairs(near) do
        if i <= 6 then
            ESP.attackTick(e, now)
            if e.atk then ESP.atkList[#ESP.atkList + 1] = e end
        else e.atk, e.hitAt = nil, nil end
    end
end
ESP.WARN = hx("#ffa02e")
function ESP.attackDraw(now)
    local used = 0
    UI.atkL = UI.atkL or {}
    if S.esp and S.atkTimer and S.atkRing then
        for _, e in ipairs(ESP.atkList or {}) do
            local left = e.hitAt and e.hitAt > now and e.hitAt - now or nil
            local col = e.hunts and ESP.HUNT or ESP.WARN         -- red = it is after you
            -- ring on the ground, closes in until the hit; its size is time, not reach
            local r = (e.rad or 60) + (left and math.min(left, 1.5) * 160 or 0)
            local gz = e.z - (e.hh or 60) * 0.95
            local px, py
            for i = 0, 20 do
                local x, y = Cam.project(e.x + r * math.cos(i * math.pi / 10), e.y + r * math.sin(i * math.pi / 10), gz)
                if x and px then ESP.line(px, py, x, y, col, 3) end
                px, py = x, y
            end
            local sx, sy, _, off = Cam.pin(e.x, e.y, e.z, 70)
            if not off then                                      -- under the feet, unless they are below the screen
                local gx, gy = Cam.project(e.x, e.y, gz)
                if gx and gy > sy and gy < Cam.h / Cam.scale - 70 then sx, sy = gx, gy + 34 end
            end
            used = used + 1
            local l = UI.atkL[used]
            if not l then l = newLabel(20, 0.5, Z.label); UI.atkL[used] = l end
            local t = left and string.format("HIT %.1f", left) or "ATTACK"
            setLabel(l, off and e.name .. "  " .. t or t, col, sx, sy)
            logOnce("atkShown" .. tostring(off) .. tostring(e.cn), "attack shown: %s at %.0f m, %s, %s", tostring(e.cn), e.ad, off and "at the screen edge" or "on the creature", t)
        end
    end
    for i = used + 1, #UI.atkL do hideEl(UI.atkL[i]) end
end
ESP.extra[1] = ESP.attackDraw

-- screen position; off screen or behind you = pinned to the edge, second value true
function Cam.pin(x, y, z, m)
    local sx, sy, d = Cam.project(x, y, z)
    local W, H = Cam.w / Cam.scale, Cam.h / Cam.scale
    if sx and sx > m and sx < W - m and sy > m and sy < H - m then return sx, sy, d, false end
    local dx, dy, dz = x - Cam.x, y - Cam.y, z - Cam.z
    local r, u = dx * Cam.rx + dy * Cam.ry + dz * Cam.rz, dx * Cam.ux + dy * Cam.uy + dz * Cam.uz
    if math.abs(r) + math.abs(u) < 1 then u = -1 end             -- exactly behind: bottom
    local k = math.min((W * 0.5 - m) / math.max(math.abs(r), 0.001), (H * 0.5 - m) / math.max(math.abs(u), 0.001))
    return W * 0.5 + r * k, H * 0.5 - u * k, vlen(dx, dy, dz) / 100, true
end

local BIND = { on = {}, down = {} }
local function isBound(id) local k = S["key_" .. id]; return k ~= nil and k ~= "" end
local function val(id)       -- numeric boost with a key: neutral while its key is off
    local f = BINDABLE_BY_ID[id]
    if f and f.kind == "num" and isBound(id) and not BIND.on[id] then return f.neutral end
    return S[id]
end

------------------------------------------------------------------------------
-- Player. Survival values are refilled with the game's own setters, movement values are
-- multiplied; both only where this game is the authority (solo / host). Reach is local.
------------------------------------------------------------------------------
local PM = { nextTick = 0, f = {}, note = "" }
UI.gs = nil
function UI.gameState(pc)
    if valid(UI.gs) then return UI.gs end
    UI.gs = nil
    local lb = lib("/Script/Engine.Default__GameplayStatics")
    pcall(function() local g = lb:GetGameState(pc); if valid(g) then UI.gs = g end end)
    return UI.gs
end
function PM.shared(k, v)
    if v ~= nil then pcall(function() ModRef:SetSharedVariable("ICT_" .. k, v) end); return end
    local ok, r = pcall(function() return ModRef:GetSharedVariable("ICT_" .. k) end)
    return ok and type(r) == "number" and r or nil
end
-- obj[field] = the game's value x mult. The game rewrites some of these itself (stats, buffs,
-- weight), so a value we did not write is the new base. Base and last written value are also
-- kept in UE4SS shared variables: they survive a restart of the mod while the game runs.
function PM.mul(id, obj, field, mult)
    local st = PM.f[id]
    if mult == 1 and not st then return end
    local ok, cur = pcall(function() return obj[field] end)
    if not ok or type(cur) ~= "number" then return end
    if not st or st.obj ~= addr(obj) then
        st = { obj = addr(obj), base = cur }
        local w, b = PM.shared("w_" .. id), PM.shared("b_" .. id)
        if w and b and math.abs(w - cur) < 0.01 then st.base = b end
        PM.f[id] = st
        log("%s: base %.2f", id, st.base)
    elseif math.abs(cur - st.wrote) > math.max(0.01, math.abs(st.wrote) * 0.001) then st.base = cur end
    local want = st.base * mult
    if math.abs(cur - want) > 0.01 then pcall(function() obj[field] = want end) end
    st.wrote = want
    PM.shared("w_" .. id, want); PM.shared("b_" .. id, st.base)
    if mult == 1 then PM.f[id] = nil end
end
-- Interact reach. The controller traces once for everybody who registered with a distance; the
-- character registers itself at the start, so changing InteractionTraceDistance alone does nothing.
function PM.reach(pc, pawn, mult)
    local st = PM.f.reach
    PM.mul("reach", pawn, "InteractionTraceDistance", mult)
    st = st or PM.f.reach
    if not st or not pc then return end
    local mine = UI.sub(pc, "Pawn")
    if not mine or addr(mine) ~= addr(pawn) then return end         -- never register an old character again
    if st.reg ~= st.wrote then
        st.reg = st.wrote
        local ok, err = pcall(function() pc:RegisterForViewTraces(pawn, st.wrote) end)
        local list = {}
        pcall(function()
            pc.ViewTraceRegistrations:ForEach(function(_, v) list[#list + 1] = string.format("%.0f", tonumber(unwrap(v).MaxDistance)) end)
        end)
        log("reach: trace distance %.0f %s, all registered: %s", st.wrote, ok and "registered" or ("failed: " .. tostring(err)), #list > 0 and table.concat(list, ", ") or "not readable")
    end
    if mult > 1 and not PM.reachSeen then
        local d
        pcall(function() local h = pawn.CachedActiveInteractableHit; if UI.yes(h.bBlockingHit) then d = tonumber(h.Distance) end end)
        if d and d > st.base * 1.1 then PM.reachSeen = true; log("reach works: usable object at %.0f, the game's own reach is %.0f", d, st.base) end
    end
end
-- The character may not interact again before NextAllowedInteractTime. Cleared on this side every
-- frame; on somebody else's server the server keeps its own copy.
function PM.interact(pawn)
    if not S.noWait then return end
    local t = pawn.NextAllowedInteractTime
    if type(t) == "number" and t > 0 then
        pawn.NextAllowedInteractTime = 0
        logOnce("noWait", "pick-up wait cleared (the game had set it to %.2f)", t)
    end
end
-- Overweight. The game does not touch MaxWalkSpeed for it (log 25 Dec: 420 before and after), so two
-- other speeds are compared with the ones from before: GetMaxSpeed() and the speed really walked.
-- Velocity counts in game time, so the own game speed does not change it; the host's multiplier on
-- MaxWalkSpeed does and is divided out. PM.over = how much faster it takes to walk as before.
-- Normal speeds are kept in the settings (nG* = GetMaxSpeed, nV* = walked), sprinting apart.
PM.over, PM.H = 1, {}
function PM.overSpeeds(pawn, mv)                                 -- max speed, walked speed (only while it is steady)
    local f = PM.f.walk
    local mul = f and f.obj == addr(mv) and f.base > 0 and f.wrote and f.wrote / f.base or 1
    local mode = tonumber(mv.MovementMode)
    PM.moving = false
    if (mode and mode ~= 1) or UI.yes(pawn.bIsCrouched) or UI.yes(pawn.bIsAiming) then PM.lastV = nil; return nil, nil end
    local g, v, inp
    pcall(function() g = tonumber(mv:GetMaxSpeed()) end)
    pcall(function() local a = pawn:GetVelocity(); v = vlen(a.X, a.Y, 0) end)
    pcall(function() local a = pawn:GetLastMovementInputVector(); inp = vlen(a.X, a.Y, 0) end)
    PM.moving = v ~= nil and v > 40 and (inp or 0) > 0.5
    local steady = v and v > 40 and (inp or 0) > 0.9 and PM.lastV and math.abs(v - PM.lastV) < v * 0.03
    PM.lastV = v
    return g and g > 0 and g / mul or nil, steady and v / mul or nil
end
function PM.overTick(pawn, mv, now)
    local bar = not ESP.mount and UI.sub(UI.host, "UMG_EncumbranceBar")
    if not bar then PM.over, PM.moving = 1, false; return end
    local heavy, run = UI.yes(bar.OverEncumbered), UI.yes(mv.bWantsToSprint) and "Run" or "Walk"
    if heavy ~= PM.heavy then
        PM.heavy, PM.H, PM.heavyAt, PM.lastV, PM.over, PM.moving = heavy, {}, now, nil, 1, false
        if S.noOver or heavy then log("overweight: %s, weight %s, normal max %.0f / %.0f, walked %.0f / %.0f (walk / sprint)", tostring(heavy), tostring(tonumber(pawn.CurrentWeight)), S.nGWalk, S.nGRun, S.nVWalk, S.nVRun) end
    end
    if now - PM.heavyAt < 1 then return end                      -- the speed needs a moment to settle
    local g, v = PM.overSpeeds(pawn, mv)
    if not heavy then
        PM.over = 1
        for k, x in pairs({ nG = g, nV = v }) do
            local id, old = k .. run, S[k .. run]
            -- up at once, down slowly: walking along a wall is steady and slow too
            local n = (x >= old or old == 0) and x or old * 0.98 + x * 0.02
            if math.abs(n - old) > 0.5 then S[id] = math.floor(n * 10 + 0.5) / 10; saveSoon() end
        end
        return
    end
    local H = PM.H
    if g then H["g" .. run] = g end
    if v then H["v" .. run] = math.max(v, (H["v" .. run] or 0) * 0.98) end
    local rg = H["g" .. run] and S["nG" .. run] > 0 and S["nG" .. run] / H["g" .. run] or 1
    local rv = H["v" .. run] and S["nV" .. run] > 0 and S["nV" .. run] / H["v" .. run] or 1
    local r = math.max(rg, rv)
    if r < 1.05 then r = 1 end
    H.r = r
    if v and not H["log" .. run] then
        H["log" .. run] = true
        log("overweight measured (%s): max speed %.0f, normal %.0f; walked %.0f, normal %.0f -> x%.2f", run, H["g" .. run] or 0, S["nG" .. run], v, S["nV" .. run], r)
    end
    if not S.noOver then PM.over = 1; return end
    r = clamp(math.max(r, S.overMin), 1, 3)
    if math.abs(r - PM.over) > 0.08 or (r == 1) then PM.over = r end      -- no small jumps
end
function PM.overText()
    if not PM.heavy then return S.nVWalk > 0 and string.format("Normal: walk %.1f, sprint %.1f m/s.", S.nVWalk / 100, S.nVRun / 100) or "Walk and sprint a bit so it learns your speed." end
    if S.noOver and PM.over > 1 then return string.format("Overweight, made up with x%.2f.", PM.over) end
    if S.nVWalk == 0 and S.nGWalk == 0 then return "Normal speed unknown: walk once without overweight." end
    return (PM.H.logWalk or PM.H.logRun) and "Overweight, no slowdown measured." or "Overweight: walk straight on to measure."
end

-- Stat bonuses through the game's own Cheat_AddStat on the network proxy. HOST / SOLO ONLY: sent by a
-- client the server closes the connection 1-3 s later (log 25 Dec, twice). Own character only. The stat is read before and after,
-- so the log says whether it arrived. sent = what the server already got; kept over a mod restart.
PM.BOOST = {
    { k = "bWeight", name = "BaseWeightCapacity_+%", label = "Carry weight" },
    { k = "bMelee",  name = "BaseMeleeDamage_+%", label = "Melee damage" },
    { k = "bShot",   name = "BaseProjectileDamage_+%", label = "Arrow / bullet damage" },
    { k = "bDraw",   find = { "chargespeed", "drawspeed" }, label = "Bow draw speed" },
}
function PM.boostNames()                                         -- all stat names of the game, 30 per frame
    local L = PM.names
    if L and L.done then return true end
    local lb = lib("/Script/Icarus.Default__StatsLibrary")
    if not valid(lb) then return false end
    if not L then
        L = { n = 0, i = 0, list = {}, set = {} }
        PM.names = L
        pcall(function() L.n = math.min(tonumber(lb:NumRows()) or 0, 5000) end)
    end
    for _ = 1, 30 do
        if L.i >= L.n then break end
        local ok, n = pcall(function() return toStr(lb:IntToName(L.i)) end)
        if ok and n and n ~= "None" then L.list[#L.list + 1] = n; L.set[n] = true end
        L.i = L.i + 1
    end
    if L.i < L.n then return false end
    L.done = true
    local f = io.open(modDir .. "stats.txt", "w")
    if f then f:write(table.concat(L.list, "\n"), "\n"); f:close() end
    log("stat names: %d of %d rows, written to stats.txt", #L.list, L.n)
    for _, b in ipairs(PM.BOOST) do
        b.stat = b.name and L.set[b.name] and b.name or nil
        for _, w in ipairs(b.find or {}) do
            for _, n in ipairs(L.list) do
                if not b.stat and n:lower():find(w, 1, true) and n:sub(-3) == "_+%" then b.stat = n end
            end
        end
        log("stat bonus: %s -> %s", b.label, b.stat or "not found")
    end
    return true
end
function PM.boostTick(pc, pawn, now)
    PM.bsAuth = hasAuth(pawn)
    if not PM.bsAuth then return end                             -- never as a client: it kicks you
    local B = PM.bs
    if now < (PM.bsAt or 0) then return end
    if not S.boostHost and not (B and B.any) and (PM.shared("bs_any") or 0) == 0 then PM.bsAt = now + 1; return end
    if not PM.boostNames() then return end
    PM.bsAt = now + 0.2
    local box, px = UI.sub(pawn, "StatContainer"), UI.sub(pc, "BP_NetworkProxyComponent")
    local lb = lib("/Script/Icarus.Default__StatsLibrary")
    if not box or not px then return end
    local function stat(name)
        local v
        local ok, en = pcall(function() return lb:NameToStruct(FName(name)) end)
        if not ok or not en then return nil end
        pcall(function() v = tonumber(box:GetStat(en)) end)
        return v, en
    end
    if not B or B.pawn ~= addr(pawn) then                        -- new character or restart: did the server keep the bonus?
        B = { pawn = addr(pawn), any = false }
        PM.bs = B
        for _, b in ipairs(PM.BOOST) do
            b.sent, b.want, b.wait = 0, nil, nil
            local old, base = PM.shared("bs_" .. b.k) or 0, PM.shared("bb_" .. b.k) or 0
            if b.stat and old > 0 then
                local v = stat(b.stat)
                if v and v >= base + old * 0.9 then b.sent = old end
                log("stat bonus: %s is %s, the server %s", b.stat, tostring(v), b.sent > 0 and "kept it" or "lost it")
            end
        end
    end
    local any = false
    for _, b in ipairs(PM.BOOST) do
        if b.stat then
            local want = S.boostHost and math.floor(S[b.k]) or 0
            if want ~= b.want then b.want, b.at = want, now + 1 end      -- the slider has to rest for a second
            if b.wait then
                if now >= b.wait then
                    local v = stat(b.stat)
                    b.wait = nil
                    b.ok = v ~= nil and b.before ~= nil and math.abs(v - b.before - b.diff) < math.max(1, math.abs(b.diff) * 0.1)
                    log("stat bonus: %s %+d sent, %s -> %s: %s", b.stat, b.diff, tostring(b.before), tostring(v), b.ok and "arrived" or "NOT seen")
                    toast(b.label .. (b.ok and (b.sent > 0 and " +" .. b.sent .. "% active" or " back to normal") or ": the server did not confirm it"))
                end
            elseif want ~= b.sent and now >= b.at then
                local v, en = stat(b.stat)
                if en then
                    b.before, b.diff = v, want - b.sent
                    if b.sent == 0 then PM.shared("bb_" .. b.k, v or 0) end
                    local ok, err = pcall(function() px:Cheat_AddStat(en, b.diff) end)
                    if not ok then log("stat bonus: request failed: %s", tostring(err)) end
                    b.sent, b.wait = want, now + 2
                    PM.shared("bs_" .. b.k, want)
                end
            end
            if b.sent ~= 0 or b.wait then any = true end
        end
    end
    B.any = any
    PM.shared("bs_any", any and 1 or 0)
end
-- Ore miner: hits like the ones a pickaxe makes, so the game pays the ore out. Every second one point on the
-- surface of the ore is looked up with a trace that only knows this one rock (walls and ground don't count)
-- and handed to InvokeHit of the pickaxe in your hand.
-- 0.6.0 used Cheat_MineVoxels instead: accepted from a client, radius in metres, but it DELETES the ore
-- without paying (log and user, 26 Dec). Never use it for mining again.
PM.MINE_P = { { 0, 0, 0 }, { 0.5, 0, 0.3 }, { -0.5, 0, 0.3 }, { 0, 0.5, 0.3 }, { 0, -0.5, 0.3 }, { 0, 0, 0.7 }, { 0.6, 0.6, 0 }, { -0.6, -0.6, 0 },
    { 0.6, -0.6, -0.2 }, { -0.6, 0.6, -0.2 }, { 0.3, 0.1, -0.6 }, { -0.3, -0.1, -0.6 }, { 0.85, 0.2, 0.1 }, { -0.85, 0.2, 0.1 }, { 0.2, 0.85, 0.1 }, { 0.2, -0.85, 0.1 } }
function PM.mineState(a)                                         -- gone / mined, number of mined spheres
    if not valid(a) or UI.dying(a) or ESP.hidden(a) then return true end
    local done, n = false, nil
    pcall(function() done = UI.yes(a.VoxelState.bIsFullyMined) end)
    pcall(function() n = #a.VoxelState.MinedSpheres end)
    return done, n
end
function PM.mineWeight(me)
    local w = 0
    for _, k in ipairs({ "BackpackInventory", "QuickbarInventory" }) do
        local inv = UI.sub(me, k)
        w = w + (inv and tonumber(inv.CurrentWeight) or 0)
    end
    return w
end
-- the part of the held tool that hits things; nil and a reason without a mining tool
function PM.mineTool(me, any)                                    -- any: also an axe (trees, bones)
    local it
    pcall(function() it = me:GetFocusedItemActor() end)
    if not valid(it) then return nil, "Take a pickaxe in your hand." end
    local kind = UI.CHOP.tool(it)
    if not any and (kind == "axe" or kind == "knife") then return nil, "Ores: take a pickaxe." end
    local ok, arr = pcall(function() return it:K2_GetComponentsByClass(lib("/Script/Icarus.ActionableBehaviour")) end)
    for _, c in ipairs(ok and toList(arr) or {}) do
        if valid(c) then
            local cn = className(c)
            if cn:find("Melee") or cn:find("Sledgehammer") then
                local r, e, d
                pcall(function() local t = c.ToolDamage; r, e, d = tonumber(t.Mining_Radius), tonumber(t.Mining_Efficiency), tonumber(t.Melee_Damage) end)
                logOnce("mtool" .. className(it) .. tostring(r) .. tostring(e), "ore miner: tool %s (%s), mining radius %s, efficiency %s, melee damage %s", className(it), cn, tostring(r), tostring(e), tostring(d))
                if not any and (d or 0) > 0 and (r or 0) <= 0 then return nil, "This tool can't mine. Take a pickaxe." end
                return c
            end
        end
    end
    return nil, "Take a pickaxe in your hand."
end
-- a point on the surface of the rock, not further than the range from your chest. A fresh ore is a plain static
-- mesh (BP_VoxelRock.Mesh); the mined mesh (GeneratedMeshComponent) only exists after its first hit. Up to 0.9.0
-- only the second one was searched, so ores nobody had hit yet were skipped (log 26 Dec: never "0 -> 1").
-- One range for ores, trees and corpses (slider, up to 6 m). Known to work: hits up to 4.5 m, skinning and loot up to 3.5 m.
-- Further away it is tried; when the server does not react there, that kind goes back to its known range until the next start.
PM.CAP = { hit = 450, skin = 350 }
PM.far = {}
function PM.mineReach(kind)
    local r = S.mineRange * 100
    if PM.far[kind] == false then r = math.min(r, PM.CAP[kind]) end
    return r
end
function PM.farTry(kind, d, worked)                              -- true = this failure was only the distance
    if d <= PM.CAP[kind] then return false end
    if worked then
        if PM.far[kind] ~= true then PM.far[kind] = true; log("miner: %s works from %.1f m", kind == "hit" and "hitting" or "skinning", d / 100) end
        return false
    end
    if PM.far[kind] == true then return false end
    PM.farBad = PM.farBad or {}
    PM.farBad[kind] = (PM.farBad[kind] or 0) + 1
    if PM.farBad[kind] >= (kind == "hit" and 3 or 1) then
        PM.far[kind] = false
        log("miner: no reaction to %s from %.1f m, range is %.1f m for it now", kind == "hit" and "hits" or "skinning", d / 100, PM.CAP[kind] / 100)
        toast(string.format("Auto miner: %s only works up to %.1f m here", kind == "hit" and "hitting" or "skinning", PM.CAP[kind] / 100))
    end
    return true
end
function PM.minePoint(me, e, MN, n)
    local x, y, z = actorLoc(me)
    if not x then return nil end
    z = z + 40
    local best, bd
    for _, f in ipairs((n or 0) > 0 and { "GeneratedMeshComponent" } or { "Mesh", "GeneratedMeshComponent" }) do
        local mesh = UI.sub(e.rock, f)
        if mesh then
            local o, b = {}, {}
            pcall(function() ksl():GetComponentBounds(mesh, o, b, {}) end)
            if not (o.X and b.X) then o, b = { X = e.x, Y = e.y, Z = e.z }, { X = 120, Y = 120, Z = 120 } end
            local reach = PM.mineReach("hit")
            local far = vlen(math.max(math.abs(x - o.X) - b.X, 0), math.max(math.abs(y - o.Y) - b.Y, 0), math.max(math.abs(z - o.Z) - b.Z, 0)) > reach
            local round = e.mineMiss or 0                        -- 0, 1: both halves of the points, 2, 3: again without the exact triangles
            for i = 1, far and 0 or 8 do
                local p = PM.MINE_P[((MN.hits + round) * 8 + i - 1) % #PM.MINE_P + 1]
                local tx, ty, tz = o.X + p[1] * b.X, o.Y + p[2] * b.Y, o.Z + p[3] * b.Z
                local d = vlen(tx - x, ty - y, tz - z)
                if d > 1 then
                    local k = (d + 300) / d                      -- a bit through the point: the surface may be behind it
                    local from, to = { X = x, Y = y, Z = z }, { X = x + (tx - x) * k, Y = y + (ty - y) * k, Z = z + (tz - z) * k }
                    local hl, hn, out, hit = {}, {}, {}, false
                    -- a static mesh may only have a simple shape: every second round without the exact triangles
                    local ok, err = pcall(function() hit = mesh:K2_LineTraceComponent(from, to, f ~= "Mesh" or round % 4 < 2, false, false, hl, hn, {}, out) end)
                    if not ok then logOnce("mtrace", "ore miner: trace failed: %s", tostring(err)); return nil end
                    if UI.yes(hit) and hl.X then
                        local hd = vlen(hl.X - x, hl.Y - y, hl.Z - z)
                        if hd <= reach and (not bd or hd < bd) then best, bd = { out = out, from = from, to = to, p = hl, n = hn, d = hd, part = f }, hd end
                    end
                end
            end
            if best then return best end
        end
    end
    return nil
end
function PM.mineRock(me, now, MN)
    local x, y, z = actorLoc(me)
    if not x then return nil end
    local best, bd, any
    for _, s in ipairs(ESP.SRC) do if s.read == "voxel" then
        for _, e in ipairs(s.out or {}) do
            local on = e.kind == ESP.K.exotic and S.espExotic or e.kind ~= ESP.K.exotic and e.ore and S["ore_" .. e.ore.id]
            if on and e.rock then
                local d = vlen(e.x - x, e.y - y, e.z - z)
                if not any or d < any.d then any = { d = d, name = e.name } end
                local id = e.key .. ":" .. math.floor(e.x)
                -- big rocks: the surface can be much closer than the centre
                if d <= S.mineRange * 100 + 800 and (MN.skip[id] or 0) <= now and (MN.miss[id] or 0) <= now then
                    local rank = MN.miss[id] and 1e5 + MN.miss[id] or d      -- rocks without a reachable surface: last, in turn
                    if not bd or rank < bd then best, bd = e, rank end
                end
            end
        end
    end end
    MN.near = any and string.format("%s %.1f m", any.name, any.d / 100) or nil
    if not best then return nil end
    return best, best.key .. ":" .. math.floor(best.x)
end
-- the hit of a tool on the mesh that a trace has found.
-- UE4SS 4.0.0 writes actors into a weak pointer, but no plain object such as a mesh (its own type check fails,
-- log 26 Dec). It does take a weak pointer it made itself: the one in the result of the trace.
function PM.mineHit(P, actor)
    local h = P.out.Component ~= nil and P.out or unwrap(P.out[1]) or P.out
    local comp, phys = nil, nil
    pcall(function() comp, phys = h.Component, h.PhysMaterial end)
    local okC, cm = pcall(function() return comp:Get() end)
    if not (okC and valid(cm)) then return nil, "the trace gave no mesh back (" .. tostring(okC and type(comp) or cm) .. ")" end
    return { Time = P.d / math.max(vlen(P.to.X - P.from.X, P.to.Y - P.from.Y, P.to.Z - P.from.Z), 1), Distance = P.d,
        Location = { X = P.p.X, Y = P.p.Y, Z = P.p.Z }, ImpactPoint = { X = P.p.X, Y = P.p.Y, Z = P.p.Z },
        Normal = { X = P.n.X or 0, Y = P.n.Y or 0, Z = P.n.Z or 1 }, ImpactNormal = { X = P.n.X or 0, Y = P.n.Y or 0, Z = P.n.Z or 1 },
        TraceStart = P.from, TraceEnd = P.to, bBlockingHit = true, Actor = actor, Component = comp, PhysMaterial = phys }
end
function PM.mineOff(msg) S.mineOn = false; PM.MN = nil; saveSoon(); toast("Auto miner disabled: " .. msg) end
function PM.mineTick(pc, me, now)
    if not S.mineOn or not S.mineOre then PM.MN = nil; return end
    local MN = PM.MN
    if not MN then MN = { skip = {}, miss = {}, move = now, next = 0, bad = 0, unpaid = 0, hits = 0, paid = 0, count = 0 }; PM.MN = MN; ESP.restart() end
    if now < MN.next then return end
    MN.next = now + (MN.job and 0.04 or 0.2)
    MN.auth = hasAuth(me)
    if not MN.auth and MN.first and not S.mineHitOk and now - MN.first > 15 then
        S.mineHitOk, S.mineKick = true, false
        saveSoon(); log("ore miner as client: still connected 15 s after the first hit")
    end
    local J = MN.job
    if J then                                                    -- what did the last hit do?
        local gone, n = PM.mineState(J.e.rock)
        local w = PM.mineWeight(me)
        local moved = gone or (n and n > (J.n or 0))
        -- the next hit follows as soon as the server has confirmed this one, never faster than the slider;
        -- the ore arrives a moment later, so the bags are compared over all hits, not per hit
        if now < J.min or (now < J.at and not moved) then return end
        MN.job = nil
        logOnce("mhit" .. MN.hits .. "/" .. tostring(MN.first), "ore miner: hit %d on %s at %.1f m: mined spheres %s -> %s, bags %d -> %d g, after %.2f s%s", MN.hits, J.e.name, J.d / 100, tostring(J.n), tostring(n), J.w, w, now - J.t, gone and ", rock finished" or "")
        if w > MN.w then MN.paid, MN.unpaid, MN.payAt = MN.paid + (w - MN.w), 0, now elseif moved then
            if MN.unpaid == 0 then MN.payAt = now end
            MN.unpaid = MN.unpaid + 1
        end
        MN.w = w
        if gone then
            MN.count, MN.bad, MN.move = MN.count + 1, 0, now
            MN.skip[J.key] = now + 60
        elseif moved then MN.bad, J.e.mineBad, MN.move = 0, 0, now
        end
        if moved then PM.farTry("hit", J.d, true)
        elseif not PM.farTry("hit", J.d, false) then
            MN.bad, J.e.mineBad = MN.bad + 1, (J.e.mineBad or 0) + 1
            if J.e.mineBad >= 6 then MN.skip[J.key] = now + 60; J.e.mineBad = 0 end
        end
        if MN.unpaid >= 6 and now - MN.payAt >= 2.5 then PM.mineOff("the ore goes away but nothing arrives in your bags"); return end
        if MN.bad >= 10 and now - MN.move > 20 then PM.mineOff("the game does not react to the hits"); return end
    end
    local tool, why = PM.mineTool(me)
    MN.why = why
    if not tool then return end
    -- a rock without a reachable surface must not hold up the others: 2 rocks per frame, asked again after a
    -- second or as soon as you have moved a metre
    local mx, my, mz = actorLoc(me)
    if not mx then return end
    if not MN.mx or vlen(mx - MN.mx, my - MN.my, mz - MN.mz) > 100 then MN.mx, MN.my, MN.mz, MN.miss = mx, my, mz, {} end
    local e, key, n, P
    for _ = 1, 2 do
        e, key = PM.mineRock(me, now, MN)
        if not e then return end
        local gone
        gone, n = PM.mineState(e.rock)
        local rx, ry = nil, nil
        if not gone then rx, ry = actorLoc(e.rock) end
        if gone or not rx or vlen(rx - e.x, ry - e.y, 0) > 50 then MN.skip[key] = now + 10      -- mined, or another rock by now
        else
            P = PM.minePoint(me, e, MN, n)
            if P then break end
            e.mineMiss = (e.mineMiss or 0) + 1
            if e.mineMiss % 4 == 0 then
                MN.miss[key] = now + 1
                logOnce("mfresh" .. e.name .. tostring((n or 0) > 0), "ore miner: no surface on %s, mined spheres %s, centre %.1f m, parts: Mesh %s, Generated %s", e.name, tostring(n),
                    vlen(e.x - mx, e.y - my, e.z - mz) / 100, tostring(UI.sub(e.rock, "Mesh") ~= nil), tostring(UI.sub(e.rock, "GeneratedMeshComponent") ~= nil))
            end
        end
    end
    if not P then MN.next = now; return end
    e.mineMiss = 0
    if (n or 0) == 0 then logOnce("mfirst" .. e.name, "ore miner: first hit on a fresh ore: %s (%s)", e.name, P.part) end
    local w = PM.mineWeight(me)
    if now < (PM.hitNext or 0) then MN.next = now; return end    -- trees and corpses share the hits per second
    local h, bad = PM.mineHit(P, e.rock)
    if not h then log("ore miner: %s", bad); PM.mineOff("the hit could not be built (see the log)"); return end
    local ok, err = pcall(function() tool:InvokeHit(h) end)
    PM.hitNext = now + 1 / clamp(S.mineRate, 0.5, 5)
    if not ok then log("ore miner: hit failed: %s", (tostring(err):gsub("%s*LUA Stack dump.*", ""):gsub("%s+", " "))); PM.mineOff("the hit could not be sent (see the log)"); return end
    MN.hits, MN.first, MN.sent = MN.hits + 1, MN.first or now, now
    MN.w, MN.payAt = MN.w or w, MN.payAt or now
    MN.job = { e = e, key = key, n = n, w = w, d = P.d, t = now, min = now + 1 / clamp(S.mineRate, 0.5, 5), at = now + math.max(1 / clamp(S.mineRate, 0.5, 5), MN.auth and 0.8 or 1.1) }
end
-- world change right after the first hits as a client = most likely thrown out. No game call in here.
function PM.mineLeave(now)
    local MN = PM.MN
    PM.MN = nil
    if not MN or MN.auth or S.mineHitOk or not MN.sent or now - MN.sent > 10 then return end
    S.mineOn, S.mineKick = false, true
    saveSoon()
    log("ore miner as client: world change %.1f s after a hit, probably kicked -> switched off", now - MN.sent)
end
function PM.mineText()
    local MN = PM.MN
    if S.mineKick and not S.mineOn then return "Off: the server closed the connection right after a hit." end
    if not S.mineOn then return "Off. Works with the tool in your hand, also through walls and ground." end
    if not S.mineOre then return "Ores: off." end
    if not MN then return "Starting..." end
    if MN.why then return MN.why end
    if MN.job then return string.format("Mining %s: %d hits, %.1f kg", MN.job.e.name, MN.hits, MN.paid / 1000) end
    return MN.near and "Nearest: " .. MN.near .. " (to its centre)." or "No ore of these types found."
end
------------------------------------------------------------------------------
-- Trees and corpses for the miner. Trees: hits on the trunk until it falls, then on the lying trunk pieces, then on the
-- logs until they are split into wood. Corpses: skin (knife), take the loot, break the bones. The hits are the same as
-- for ore (InvokeHit). Skinning and looting send what the interact key sends: the hit on the corpse, then OnInteract.
------------------------------------------------------------------------------
UI.CHOP = { CLS = { { "TreeBase", "tree", "mineTree" }, { "BP_StaticItem_TreePrimitive_C", "log", "mineTree" }, { "BP_GOAP_Corpse_C", "corpse", "mineCorpse" } },
    LIMIT = { tree = 30, log = 20, corpse = 20 } }
function UI.CHOP.tool(it)                                        -- pick / axe / knife by the item's row name (the damage values read 0 as a client)
    local n
    pcall(function() n = UI.row(it.ItemData, "ItemStaticData") end)
    n = (n or ""):lower()
    if n:find("pickaxe", 1, true) or n:find("sledgehammer", 1, true) then return "pick" end
    if n:find("axe", 1, true) then return "axe" end
    if n:find("knife", 1, true) then return "knife" end
    return nil
end
function UI.CHOP.yes(a, f)                                       -- a switch of the game; nil when it can't be read
    local ok, v = pcall(function() return a[f] end)
    if not ok or type(v) ~= "boolean" and type(v) ~= "number" then return nil end
    return UI.yes(v)
end
function UI.CHOP.scan(C, me, now)                                -- one class per search, 20 actors per frame, 15 m around you
    local J = C.J
    if J then
        local stop = math.min(#J.all, J.pos + 20)
        for i = J.pos + 1, stop do
            local a = J.all[i]
            if valid(a) and not UI.dying(a) then
                local x, y, z = actorLoc(a)
                if x and vlen(x - J.x, y - J.y, z - J.z) < 1500 and not ESP.hidden(a) then
                    J.out[#J.out + 1] = { a = a, x = x, y = y, z = z, kind = J.c[2], cn = className(a), key = addr(a) .. ":" .. J.c[2] }
                end
            end
        end
        J.pos = stop
        if stop >= #J.all then
            C.near[J.c[2]] = J.out
            C.J = nil
            logOnce("chop" .. J.c[1] .. tostring(#J.out > 0), "miner: %d x %s loaded, %d within 15 m, search %.1f ms", #J.all, J.c[1], #J.out, J.cost * 1000)
        end
        return
    end
    for _, c in ipairs(UI.CHOP.CLS) do
        if not S[c[3]] then C.near[c[2]] = nil
        elseif now >= (C.at[c[2]] or 0) then
            local x, y, z = actorLoc(me)
            if not x then return end
            local t0 = UI.wall()
            local all = FindAllOf(c[1]) or {}
            local cost = UI.wall() - t0
            C.at[c[2]] = now + math.max(1.5, cost * CFG.COST_K)
            C.J = { c = c, all = all, pos = 0, out = {}, x = x, y = y, z = z, cost = cost }
            return
        end
    end
end
-- nearest point on one mesh that a trace from your chest finds; only this mesh counts
function UI.CHOP.trace(me, mesh, pts, reach, e)
    local x, y, z = actorLoc(me)
    if not x or not mesh or not valid(mesh) then return nil end
    z = z + 40
    local o, b = {}, {}
    pcall(function() ksl():GetComponentBounds(mesh, o, b, {}) end)
    if o.X and b.X then
        local nx, ny, nz = clamp(x, o.X - b.X, o.X + b.X), clamp(y, o.Y - b.Y, o.Y + b.Y), clamp(z, o.Z - b.Z, o.Z + b.Z)
        if vlen(nx - x, ny - y, nz - z) > reach then return nil end
        pts = pts or { { o.X, o.Y, o.Z }, { (o.X + nx) / 2, (o.Y + ny) / 2, (o.Z + nz) / 2 }, { nx, ny, nz } }
    elseif e then pts = pts or { { e.x, e.y, e.z } } end         -- no box: the middle of the actor
    local best
    for _, complex in ipairs({ true, false }) do
        for _, p in ipairs(pts or {}) do
            local d = vlen(p[1] - x, p[2] - y, p[3] - z)
            if d > 1 then
                local k = (d + 300) / d
                local from, to = { X = x, Y = y, Z = z }, { X = x + (p[1] - x) * k, Y = y + (p[2] - y) * k, Z = z + (p[3] - z) * k }
                local hl, hn, out, hit = {}, {}, {}, false
                local ok, err = pcall(function() hit = mesh:K2_LineTraceComponent(from, to, complex, false, false, hl, hn, {}, out) end)
                if not ok then logOnce("ctrace", "miner: trace failed: %s", tostring(err)); return nil end
                if UI.yes(hit) and hl.X then
                    local hd = vlen(hl.X - x, hl.Y - y, hl.Z - z)
                    if hd <= reach and (not best or hd < best.d) then best = { out = out, from = from, to = to, p = hl, n = hn, d = hd } end
                end
            end
        end
        if best then return best end
    end
    return nil
end
function UI.CHOP.prims(a)                                        -- trunk and root pieces that are still there
    local L, n = {}, 0
    pcall(function()
        for i, c in ipairs(toList(a.TreePrimitives)) do
            if i > 40 then break end
            c = unwrap(c)
            if valid(c) then
                n = n + 1
                local t = tonumber(c.TreePrimitiveType) or 0
                if t == 1 or t == 2 then L[#L + 1] = { c = c, root = t == 1, key = addr(c) } end
            end
        end
    end)
    return L, n
end
function UI.CHOP.point(me, e, reach)                             -- where to hit; second value: what the target looks like now
    local a = e.a
    if e.kind == "log" then return UI.CHOP.trace(me, UI.sub(a, "StaticMeshRoot"), nil, reach, e), "log" end
    if e.kind == "corpse" then return UI.CHOP.trace(me, UI.sub(a, "SkeletalMeshRoot"), nil, reach, e), "corpse" end
    local L, n = UI.CHOP.prims(a)
    local x, y, z = actorLoc(me)
    local tx, ty, tz = actorLoc(a)
    if not x or not tx then return nil, n end
    local sp = 0
    pcall(function() local v = a:GetVelocity(); sp = vlen(v.X, v.Y, v.Z) end)
    if sp > 100 then UI.CHOP.C.fell = os.clock(); return nil, n end                 -- still falling
    -- a tree nobody has touched is one simple mesh; aim at its axis, the box around it is mostly leaves
    local axis = {}
    for _, h in ipairs({ 20, -30, 70, -70 }) do axis[#axis + 1] = { tx, ty, math.max(z + h, tz + 20) } end
    local P = UI.CHOP.trace(me, UI.sub(a, "ProxyTreeMesh"), axis, reach)
    if P then e.part = "whole tree"; return P, n end
    -- the damage counts per piece: stay on one piece until it is gone, trunk before stump
    table.sort(L, function(p, q) if p.key == e.prim or q.key == e.prim then return p.key == e.prim and q.key ~= e.prim end return not p.root and q.root end)
    local tries, best, bk, bestRoot = 0, nil, nil, nil
    for _, p in ipairs(L) do
        if best and (p.root ~= bestRoot or bk == e.prim) or tries >= 12 then break end
        tries = tries + 1
        local r = UI.CHOP.trace(me, p.c, nil, reach, e)
        if r and (not best or r.d < best.d) then best, bk, bestRoot = r, p.key, p.root end
    end
    e.prim = bk
    if best then e.part = bestRoot and "stump" or "trunk" end
    return best, n
end
function UI.CHOP.gone(e) return not valid(e.a) or UI.dying(e.a) or ESP.hidden(e.a) end
-- the interact parts of a corpse. They are components, but on a client the actor did not list the skinning part (log 27 Dec),
-- so the list the InteractableComponent keeps itself (OwnedBehaviours) is read as well.
UI.CHOP.PART = { Butcher = { "Butcher_Animal", "Harvest_Animal" }, Loot = { "Loot_Skinned_Animal", "Loot_Boss" } }
function UI.CHOP.parts(a)
    local L, seen = {}, {}
    local function add(c)
        c = unwrap(c)
        if not valid(c) or seen[addr(c)] then return end
        seen[addr(c)] = true
        local cn = className(c)
        if cn:find("Interactable", 1, true) and cn ~= "InteractableComponent" then L[#L + 1] = { c = c, cn = cn, ty = tonumber(c.InteractType) or 0 } end
    end
    local function comps(cls)
        local ok, arr = pcall(function() return a:K2_GetComponentsByClass(lib(cls)) end)
        return ok and toList(arr) or {}
    end
    for _, c in ipairs(comps("/Script/Icarus.InteractableBehaviour")) do pcall(add, c) end
    for _, t in ipairs(comps("/Script/Icarus.TraitBehaviours")) do
        t = unwrap(t)
        local ok, own = pcall(function() return valid(t) and toList(t.OwnedBehaviours) or {} end)
        for _, c in ipairs(ok and own or {}) do pcall(add, c) end
    end
    return L
end
function UI.CHOP.interact(me, e, what, P)                        -- like the interact key while you look at the corpse
    local b, names = nil, {}
    local L = UI.CHOP.parts(e.a)
    for _, want in ipairs(UI.CHOP.PART[what]) do for _, p in ipairs(L) do if not b and p.cn:find(want, 1, true) then b = p end end end
    for _, p in ipairs(L) do names[#names + 1] = p.cn .. " (" .. p.ty .. ")" end
    logOnce("cparts" .. e.cn .. what, "miner: parts of %s for %s: %s", e.cn, what, #names > 0 and table.concat(names, ", ") or "none")
    if not b then return false end
    local ty, dur = b.ty, 0
    if ty == 0 then ty = what == "Butcher" and 2 or 1 end        -- not readable: hold / press
    if what == "Butcher" then
        pcall(function() dur = tonumber(b.c.BaseSkinningDuration) or 0 end)
        local C = UI.CHOP.C
        if C and C.auth and dur > 0 then                         -- the timer runs on the host, so only there a shorter time counts
            C.base = C.base or {}
            C.base[e.key] = C.base[e.key] or dur
            local want = C.base[e.key] / clamp(S.skinSpeed, 1, 10)
            if math.abs(want - dur) > 0.001 then pcall(function() b.c.BaseSkinningDuration = want end); dur = want end
        end
    end
    local h, why = PM.mineHit(P, e.a)
    if not h then log("miner: %s", why); return false end
    local okI, err = pcall(function() me:UpdateCachedActiveInteractableHit(h); me:OnInteract(ty) end)
    logOnce("cask" .. what, "miner: %s asked for %s (%s), key type %d, base time %.1f s, distance %.1f m%s", what, e.cn, b.cn, ty, dur, P.d / 100, okI and "" or ", failed: " .. tostring(err))
    return okI, dur
end
-- skinning value of the held knife for the log, from the game's own table (item -> ItemsStaticTable -> ToolDamageTable);
-- the knife itself reads 0 as a client
function UI.CHOP.eff(static)
    local I, v = UI.ITM, nil
    pcall(function()
        local row = I.at(I.table("ItemsStaticTable"), static)
        local dmg = row and I.at(I.table("ToolDamageTable"), UI.row(row, "ToolDamage"))
        v = dmg and tonumber(dmg.Skinning_Efficiency)
    end)
    return v
end
function UI.CHOP.off(k, msg) S.mineOn = false; saveSoon(); toast("Auto miner disabled: " .. (k == "mineTree" and "tree, " or "corpse, ") .. msg) end
function UI.CHOP.name(e)
    if e.kind == "corpse" then return (UI.pretty(prettyClass(e.cn):gsub(" Corpse", ""))) .. " corpse" end
    return e.kind == "log" and "log" or e.part or "tree"
end
function UI.CHOP.hit(C, me, e, P, n, now)
    local U = UI.CHOP
    local tool, why = PM.mineTool(me, true)
    if not tool then C.why = why; return end
    local h, bad = PM.mineHit(P, e.a)
    if not h then log("miner: %s", bad); U.off(e.kind == "corpse" and "mineCorpse" or "mineTree", "the hit could not be built (see the log)"); return end
    local ok, err = pcall(function() tool:InvokeHit(h) end)
    if not ok then log("miner: hit failed: %s", (tostring(err):gsub("%s*LUA Stack dump.*", ""):gsub("%s+", " "))); U.off(e.kind == "corpse" and "mineCorpse" or "mineTree", "the hit could not be sent (see the log)"); return end
    logOnce("cfirst" .. e.kind .. tostring(e.part), "miner: first hit on %s (%s, %s) at %.1f m", e.cn, e.kind, tostring(e.part), P.d / 100)
    C.hits, C.last, C.lastE = C.hits + 1, e.key, U.name(e)
    C.first, C.sent, C.by = C.first or now, now, e.kind == "corpse" and "mineCorpse" or "mineTree"
    PM.hitNext = now + 1 / clamp(S.mineRate, 0.5, 5)
    C.job = { e = e, what = "hit", n = n, t = now, min = PM.hitNext, d = P.d }
end
-- Corpses being skinned. Several can run at the same time (each has its own timer on the host). Whether the game lets one
-- player do that is not known: if one stops while others were asked, it is one at a time until the next start.
function UI.CHOP.skins(C, now)
    local U, n = UI.CHOP, 0
    for key, J in pairs(C.skin or {}) do
        local e = J.e
        local gone = U.gone(e)
        local done = gone or U.yes(e.a, "HasBeenSkinned")
        local busy = not gone and U.yes(e.a, "CurrentlyBeingHarvested")
        if busy then J.began, J.quiet = J.began or now, nil elseif J.began then J.quiet = J.quiet or now end
        local broke = not done and J.quiet and now - J.quiet > 1 or false
        if not done and not broke and now < J.till then n = n + 1
        else
            C.skin[key] = nil
            logOnce("cskin" .. tostring(done) .. tostring(J.mixed) .. tostring(C.knifeId) .. e.cn, "miner: skinning %s %s after %.1f s (base time %.1f s, knife %s %s, several at once: %s, from %.1f m)", e.cn,
                done and "done" or broke and "STOPPED" or "NOT done", now - J.t, J.dur, tostring(C.knifeId), C.knife and string.format("%.2f", C.knife) or "?", J.mixed and "yes" or "no", J.d / 100)
            if done then PM.farTry("skin", J.d, true) end
            if not done and PM.farTry("skin", J.d, false) then       -- too far away, not a sign against several at once
            elseif not done and J.mixed then
                if not U.single then U.single = true; log("miner: skinning several corpses at once does not work here, one at a time now") end
            elseif not done then
                C.bad[key] = (C.bad[key] or 0) + 1
                if C.bad[key] >= 3 then C.skip[key], C.bad[key] = now + 60, 0 end
            end
        end
    end
    return n
end
function UI.CHOP.tick(pc, me, now)
    local U = UI.CHOP
    if not S.mineOn or not S.mineTree and not S.mineCorpse then U.C = nil; return end
    local C = U.C
    if not C then C = { near = {}, at = {}, skip = {}, bad = {}, hits = 0, next = 0, split = 0 }; U.C = C end
    U.scan(C, me, now)
    if now < C.next then return end
    C.next = now + 0.1
    C.auth = hasAuth(me)
    if not C.auth and C.first and not S.chopOk and now - C.first > 15 then
        S.chopOk, S.chopKick = true, false
        saveSoon(); log("miner as client: still connected 15 s after the first tree / corpse request")
    end
    local skins = U.skins(C, now)
    local J = C.job
    if J then
        local e = J.e
        local gone = U.gone(e)
        if J.what == "Loot" then
            local done = gone or U.yes(e.a, "IsSkeleton")
            if not done and now < J.till then return end
            C.job = nil
            logOnce("cdone" .. J.what .. tostring(done), "miner: %s on %s %s after %.1f s", J.what, e.cn, done and "done" or "NOT done", now - J.t)
            if not done and PM.farTry("skin", J.d, false) then return end      -- too far away: again from closer
            if done then PM.farTry("skin", J.d, true) end
            C.looted = C.looted or {}; C.looted[e.key] = true
            return
        end
        if now < J.min then return end
        C.job = nil
        local n = J.n
        if not gone and e.kind == "tree" then local _, m = U.prims(e.a); n = m end
        if gone or n ~= J.n then
            logOnce("chit" .. e.kind .. tostring(gone) .. tostring(e.part), "miner: %s (%s, %s) changed after %d hits: parts %s -> %s", e.cn, e.kind, tostring(e.part), (C.bad[e.key] or 0) + 1, tostring(J.n), gone and "gone" or tostring(n))
            PM.farTry("hit", J.d, true)
            C.bad[e.key] = nil
            C.last, C.fell = nil, now
            C.at.tree, C.at.log = 0, 0                           -- something fell or was split: look again now
        else
            C.bad[e.key] = (C.bad[e.key] or 0) + 1
            if C.bad[e.key] >= U.LIMIT[e.kind] then
                log("miner: %d hits on %s (%s) without a change, left alone for 60 s", C.bad[e.key], e.cn, tostring(e.part or e.kind))
                C.skip[e.key], C.bad[e.key] = now + 60, nil
            end
        end
    end
    if skins > 0 and (skins >= 4 or not S.skinMany or U.single) then return end      -- one at a time
    if now < (PM.hitNext or 0) then return end
    local it
    pcall(function() it = me:GetFocusedItemActor() end)
    local kind = valid(it) and U.tool(it) or nil
    if kind == "knife" and S.mineCorpse then
        local st = UI.row(it.ItemData, "ItemStaticData")
        if st ~= C.knifeId then C.knifeId, C.knife = st, st and U.eff(st) end
    end
    local x, y, z = actorLoc(me)
    if not x then return end
    local L = {}
    for _, k in ipairs({ "tree", "log", "corpse" }) do for _, e in ipairs(C.near[k] or {}) do
        if S[k == "corpse" and "mineCorpse" or "mineTree"] and (C.skip[e.key] or 0) <= now then e.d = vlen(e.x - x, e.y - y, e.z - z); e.raw = kind == "knife" and k == "corpse" and U.yes(e.a, "HasBeenSkinned") == false; L[#L + 1] = e end      -- raw: skin them all before the first loot
    end end
    -- the one you are working on first, then logs, then by distance
    table.sort(L, function(p, q)
        local function ord(e) return e.key == C.last and 0 or (e.kind == "log" or e.raw) and 1 or 2 end
        local a, b = ord(p), ord(q)
        if a ~= b then return a < b end
        return p.d < q.d
    end)
    C.why = nil
    local tries, stump = 0, nil
    for _, e in ipairs(L) do
        if tries >= 3 then break end
        if not U.gone(e) then
            local want, what = nil, "hit"
            if e.kind == "corpse" then
                if e.cn:find("Mount") or e.cn:find("Tame") or e.cn:find("Pet") then want = nil          -- your own animals stay
                elseif C.skin and C.skin[e.key] or U.yes(e.a, "CurrentlyBeingHarvested") then want = nil
                elseif U.yes(e.a, "IsSkeleton") then want = "pick"
                elseif U.yes(e.a, "HasBeenSkinned") then
                    if C.looted and C.looted[e.key] then C.why = C.why or "Take the rest out of the corpse, then it can be broken."
                    else want, what = "any", "Loot" end
                elseif U.yes(e.a, "HasBeenSkinned") == false then want, what = "knife", "Butcher" end
            elseif e.kind == "log" then
                local s = U.yes(e.a, "RequiresSubdivide")
                logOnce("clog" .. tostring(s), "miner: log piece %s, still to split: %s", e.cn, tostring(s))
                if s then want = "axe" end
            else want = "axe" end
            if skins > 0 and what ~= "Butcher" then want = nil end      -- while skinning only ask for more corpses, nothing else
            local fits = want == "any" or want == kind or want == "pick" and kind == "axe"
            if want and not fits and e.d < S.mineRange * 100 + 300 then
                C.why = C.why or (want == "knife" and "Corpse: take a knife to skin it." or want == "axe" and "Tree: take an axe." or "Bones: take a pickaxe.")
            elseif want and fits then
                tries = tries + 1
                local reach = PM.mineReach(what == "hit" and "hit" or "skin")
                local P, n = U.point(me, e, reach)
                if P and what ~= "hit" then
                    local ok, dur = U.interact(me, e, what, P)
                    C.first, C.sent, C.by = C.first or now, now, "mineCorpse"
                    if ok and what == "Butcher" then
                        C.skin = C.skin or {}
                        C.skin[e.key] = { e = e, t = now, dur = dur, d = P.d, till = now + math.max(dur, 1) / clamp(C.knife or 1, 0.2, 1) + (P.d > PM.CAP.skin and PM.far.skin ~= true and 3 or 6) }
                        if skins > 0 then for _, q in pairs(C.skin) do q.mixed = true end end
                        C.next = now + 0.5                       -- let the server take the first one before the next is asked
                    elseif ok then C.job = { e = e, what = what, t = now, till = now + 2, d = P.d }
                    else C.skip[e.key] = now + 60; toast("Corpse: no " .. (what == "Loot" and "loot" or "skinning") .. " part found (see the log)") end
                    return
                elseif P then
                    if e.kind == "tree" and e.part == "stump" and e.key ~= C.last then      -- stumps last, and not while the tree is falling
                        if now - (C.fell or 0) > 4 then stump = stump or { e, P, n } end
                    else U.hit(C, me, e, P, n, now); return end
                end
            end
        end
    end
    if stump then U.hit(C, me, stump[1], stump[2], stump[3], now); return end
    C.next = now + 0.25
end
function UI.CHOP.leave(now)                                      -- world change, no game call
    local C = UI.CHOP.C
    UI.CHOP.C = nil
    if not C or C.auth or S.chopOk or not C.sent or now - C.sent > 10 then return end
    S.mineOn, S.chopKick = false, true
    saveSoon()
    log("miner as client: world change %.1f s after a tree / corpse request, probably kicked -> switched off", now - C.sent)
end
function UI.CHOP.text()
    local C = UI.CHOP.C
    if S.chopKick and not S.mineOn then return "Off: the server closed the connection right after a tree / corpse request." end
    if not S.mineTree and not S.mineCorpse then return "Trees and corpses: off." end
    if not C then return "Trees: axe. Corpses: knife to skin, pickaxe for the bones. Mind the falling tree." end
    local J = C.job
    local sk = 0
    for _ in pairs(C.skin or {}) do sk = sk + 1 end
    if sk > 0 then return sk == 1 and "Skinning, stay here..." or "Skinning " .. sk .. " corpses, stay here..." end
    if J and J.what == "Loot" then return "Taking the loot..." end
    if J then return string.format("Hitting %s, %d hits so far.", C.lastE, C.hits) end
    return C.why or "No tree or corpse in reach. A tree may only count once you look at it."
end

function PM.boostText()
    if not PM.bsAuth then return "Host / solo only: a server kicks clients for this." end
    if not S.boostHost then return "Off. Test: gives your character a bonus." end
    if not (PM.names and PM.names.done) then return "Reading the stat names..." end
    local t = {}
    for _, b in ipairs(PM.BOOST) do
        if not b.stat then t[#t + 1] = b.label .. ": stat not found"
        elseif (b.sent or 0) ~= 0 and not b.wait then t[#t + 1] = b.label .. (b.ok == false and ": not confirmed" or ": active") end
    end
    return #t > 0 and table.concat(t, ", ") or "Move a slider, it is sent after a second."
end
PM.STATS = {
    { k = "keepHealth",  cur = "Health",      max = "GetMaxHealth",  set = "SetHealth" },
    { k = "keepStamina", cur = "Stamina",     max = "GetMaxStamina", set = "SetStamina" },
    { k = "keepOxygen",  cur = "OxygenLevel", max = "GetMaxOxygen",  set = "SetOxygen" },
    { k = "keepFood",    cur = "FoodLevel",   max = "GetMaxFood",    set = "SetFood" },
    { k = "keepWater",   cur = "WaterLevel",  max = "GetMaxWater",   set = "SetWater" },
}
function PM.refill(pawn)
    local st = UI.sub(pawn, "ActorState")
    if not st or tonumber(st.CurrentAliveState) == 1 then return end
    for _, d in ipairs(PM.STATS) do
        if S[d.k] then
            local cur, max = tonumber(st[d.cur]), nil
            pcall(function() max = tonumber(st[d.max](st)) end)
            if cur and max and max > 0 and cur < max then
                local ok, err = pcall(function() st[d.set](st, math.floor(max)) end)
                logOnce("refill" .. d.k, "%s: %d of %d, refill %s", d.set, cur, max, ok and "sent" or ("failed: " .. tostring(err)))
            end
        end
    end
end
-- Overweight as a client: only the own character runs faster (CustomTimeDilation), and only while it
-- walks. The world's clock stays the server's: speeding that up put cooldowns and everything
-- else of this side ahead of the server (user, 25 Dec: "desyncs player from server").
function PM.ownTime(pawn, m)
    if PM.ot == nil then PM.ot = PM.shared("ot") == 1 and addr(pawn) or false end      -- left over from a restart of the mod
    if m == 1 and not PM.ot then return end
    if m == 1 and PM.ot ~= addr(pawn) then PM.ot = false; PM.shared("ot", 0); return end      -- another character by now
    pcall(function() if math.abs(pawn.CustomTimeDilation - m) > 0.01 then pawn.CustomTimeDilation = m end end)
    if m ~= 1 then PM.otAt = os.clock() end
    PM.ot = m ~= 1 and addr(pawn) or false
    PM.shared("ot", m ~= 1 and 1 or 0)
end
function PM.tick(pawn, now, auth, me)
    if now < PM.nextTick then return end
    PM.nextTick = now + 0.2
    local mv = UI.sub(pawn, "CharacterMovement")
    if mv then
        PM.overTick(pawn, mv, now)
        local sp = auth and val("speed") or 1
        PM.mul("walk", mv, "MaxWalkSpeed", auth and sp * PM.over or 1)
        PM.mul("crouch", mv, "MaxWalkSpeedCrouched", sp)
        PM.mul("swim", mv, "MaxSwimSpeed", sp)
        PM.mul("jump", mv, "JumpZVelocity", auth and val("jump") or 1)
        PM.mul("gravity", mv, "GravityScale", auth and S.gravity or 1)
    end
    if auth then PM.ownTime(pawn, 1) end
    PM.mul("time", pawn, "CustomTimeDilation", auth and val("timeScale") or 1)
    if not auth then PM.ownTime(pawn, PM.moving and math.min(PM.over, 5 / math.max(1, val("worldSpeed"))) or 1) end
    PM.reach(getPC(), pawn, val("reach"))
    PM.mul("hold", pawn, "InteractHoldTime", S.holdTime)         -- never 0: a timer of 0 s does not fire
    PM.mul("holdAlt", pawn, "AltInteractHoldTime", S.holdTime)
    if auth then
        PM.refill(pawn)
        if me and me ~= pawn then PM.refill(me) end
    end
end
-- Whole game speed: the engine's world time dilation. Host / solo: the server sends it to everybody.
-- Client: only this game runs faster (own character and animations); the server decides whether it
-- accepts the faster movement, PM.pullCheck counts how often it sets the character back.
-- The game may use the value itself (slow motion), so it is only written again when it stands at 1.
function PM.worldTick(pc, now, auth, off)
    local want = off and 1 or val("worldSpeed")
    if want == 1 and not PM.ws then PM.pull = nil; return end
    if not auth and not off then PM.pullCheck(now, want, "pull", "whole game speed as client") end
    if PM.ws == want and now < (PM.wsAt or 0) then return end
    PM.wsAt = now + 1
    local g = lib("/Script/Engine.Default__GameplayStatics")
    local cur
    pcall(function() cur = tonumber(g:GetGlobalTimeDilation(pc)) end)
    if not cur then return end
    if not PM.ws then                                            -- the server's own value (a host can use this slider too)
        local w = PM.shared("ws")                                -- left over from a restart of the mod: not the server's
        PM.wsBase = (auth or (w and w ~= 1 and math.abs(w - cur) < 0.01)) and 1 or cur
    elseif not auth and math.abs(cur - PM.ws) > 0.01 then PM.wsBase = cur end
    if PM.ws ~= want or math.abs(cur - 1) < 0.001 then
        local set = want == 1 and PM.wsBase or want
        local ok, err = pcall(function() g:SetGlobalTimeDilation(pc, set) end)
        if PM.ws ~= want then log("whole game speed%s: %.2f -> x%.1f %s", auth and "" or " as client (this side only)", cur, set, ok and "" or tostring(err)) end
        PM.shared("ws", want)
    end
    PM.ws = want ~= 1 and want or nil
end
function PM.pullCheck(now, want, key, label)
    if PM[key] and PM[key].done and PM[key].want == want then return end
    local pawn = getPawn()
    local x, y, z
    if pawn and not S.freecam then x, y, z = actorLoc(pawn) end
    if not x then PM[key] = nil; return end
    local p = PM[key]
    if not p or p.want ~= want then p = { want = want, t = 0, n = 0 }; PM[key] = p end
    if p.last and now - p.last > 0.5 then p.x, p.dx = nil, nil elseif p.last then p.t = p.t + now - p.last end      -- a break does not count
    p.last = now
    if p.x then
        local dx, dy = x - p.x, y - p.y
        local d = vlen(dx, dy, 0)
        if d > 60 and p.dx and dx * p.dx + dy * p.dy < 0 then p.n = p.n + 1        -- a jump against the walking direction
        elseif d > 1 then p.dx, p.dy = dx, dy end
    end
    p.x, p.y = x, y
    if not p.done and p.t > 15 then
        p.done = true
        log("%s: x%.1f, set back by the server %d times in 15 s", label, want, p.n)
        if p.n >= 4 then toast("The server pulls you back - try a lower speed") end
    end
end
-- everything back to the game's values (reload, pawn swap)
function PM.restore(pawn)
    if not valid(pawn) then return end
    local mv = UI.sub(pawn, "CharacterMovement")
    if mv then
        for id, f in pairs({ walk = "MaxWalkSpeed", crouch = "MaxWalkSpeedCrouched", swim = "MaxSwimSpeed", jump = "JumpZVelocity", gravity = "GravityScale" }) do PM.mul(id, mv, f, 1) end
    end
    PM.mul("time", pawn, "CustomTimeDilation", 1)
    PM.ownTime(pawn, 1)
    PM.reach(getPC(), pawn, 1)
    PM.mul("hold", pawn, "InteractHoldTime", 1)
    PM.mul("holdAlt", pawn, "AltInteractHoldTime", 1)
end
function PM.speedNow(pawn)
    local v
    pcall(function() local a = pawn:GetVelocity(); v = vlen(a.X, a.Y, 0) / 100 end)
    return v or 0
end
-- the game's own sort request (the button in the inventory), so it works for clients too
PM.SORTS = { [0] = "type", [1] = "weight", [2] = "amount", [3] = "name" }
function PM.sort(pc, pawn)
    local px, inv = UI.sub(pc, "BP_NetworkProxyComponent"), UI.sub(pawn, "BackpackInventory")
    if not (px and inv) then toast("Sort: backpack not found"); return end
    local ok, err = pcall(function() px:Proxy_SortInventory(inv, S.sortBy) end)
    log("sort: request %s", ok and "sent" or tostring(err))
    toast(ok and ("Backpack sorted by " .. PM.SORTS[S.sortBy]) or "Sort failed")
end

------------------------------------------------------------------------------
-- World: FOV, light, fog, screen effects, time of day
------------------------------------------------------------------------------
local VIS = { fovAt = 0, at = 0, off_ = {} }
function VIS.spawn(pc, path, loc, before)
    local tf = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = loc or { X = 0, Y = 0, Z = 0 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local a = gs:BeginDeferredActorSpawnFromClass(pc, StaticFindObject(path), tf, 1, nil)      -- UE 4.27: 5 and 2 parameters
    if not valid(a) then error("could not spawn " .. path) end
    if before then                                               -- an error in here must not leave the actor half spawned
        local ok, err = pcall(before, a)
        if not ok then logOnce("before" .. path, "%s: %s", path, tostring(err)) end
    end
    gs:FinishSpawningActor(a, tf)
    return a
end
-- Fullbright = exposure bias + a little gamma. The engine sorts volumes by priority only at the
-- moment they enter the world, so ours has to have its priority before FinishSpawningActor; set
-- later, every volume of the game with a priority above 0 was still laid over it. The settings of
-- the camera come after all volumes, so the character's camera (and the freecam) gets them as well.
function VIS.bright(st)
    st.bOverride_AutoExposureBias, st.AutoExposureBias = true, S.fbBias
    local ok, err = pcall(function() st.ColorGamma = { X = 1, Y = 1, Z = 1, W = 1 + S.fbBias * 0.08 }; st.bOverride_ColorGamma = true end)
    if not ok then logOnce("fbgamma", "fullbright: gamma not set: %s", tostring(err)) end
end
function VIS.camTick(pawn, now)
    if now < (VIS.camAt or 0) and VIS.camBias == S.fbBias then return end
    VIS.camAt, VIS.camBias = now + 1, S.fbBias
    VIS.cams = VIS.cams or {}
    local c = UI.sub(pawn, "FPCamera")
    local ok, err = pcall(function()
        if not c then return end
        local st, k = c.PostProcessSettings, addr(c)
        if not VIS.cams[k] then
            local g = st.ColorGamma
            VIS.cams[k] = { cam = c, eb = UI.yes(st.bOverride_AutoExposureBias), e = tonumber(st.AutoExposureBias) or 0,
                            gb = UI.yes(st.bOverride_ColorGamma), g = { X = g.X, Y = g.Y, Z = g.Z, W = g.W } }
            log("fullbright: camera had exposure %.2f (used: %s)", VIS.cams[k].e, tostring(VIS.cams[k].eb))
        end
        if not UI.yes(st.bOverride_AutoExposureBias) or math.abs((tonumber(st.AutoExposureBias) or 0) - S.fbBias) > 0.01 then VIS.bright(st) end
    end)
    if not ok then logOnce("fbcamerr", "fullbright: camera not changed: %s", tostring(err)) end
    local f = VIS.fcam and UI.sub(VIS.fcam, "CameraComponent")           -- the freecam's camera is ours, nothing to remember
    if f then pcall(function() VIS.bright(f.PostProcessSettings) end) end
end
function VIS.camOff()
    for _, o in pairs(VIS.cams or {}) do
        if valid(o.cam) then pcall(function()
            local st = o.cam.PostProcessSettings
            st.bOverride_AutoExposureBias, st.AutoExposureBias = o.eb, o.e
            st.bOverride_ColorGamma, st.ColorGamma = o.gb, o.g
        end) end
    end
    local f = VIS.fcam and UI.sub(VIS.fcam, "CameraComponent")
    if f then pcall(function() local st = f.PostProcessSettings; st.bOverride_AutoExposureBias, st.bOverride_ColorGamma = false, false end) end
    VIS.cams, VIS.camAt, VIS.camBias = nil, nil, nil
end
-- the lock is released while you aim, so scopes and aiming still zoom
function VIS.fovTick(pc, pawn, now)
    local aim = false
    pcall(function() aim = UI.yes(pawn.bIsAiming) end)
    local want = (S.fov > 0 and (not aim or S.freecam)) and S.fov or 0
    if want == (VIS.fovSet or 0) and now < VIS.fovAt then return end
    VIS.fovAt = now + 0.5
    if want > 0 or VIS.fovSet then pcall(function() pc:FOV(want) end) end
    VIS.fovSet = want > 0 and want or nil
end
function VIS.lightTick(pc, pawn, now)
    if not S.fullbright then
        if VIS.ppv or VIS.light or VIS.cams then VIS.lightOff() end
        return
    end
    if not valid(VIS.ppv) then
        local ok, a = pcall(VIS.spawn, pc, "/Script/Engine.PostProcessVolume", nil, function(v)
            v.Priority, v.bUnbound, v.BlendWeight, v.bEnabled = 100000, true, 1, true
            VIS.bright(v.Settings)
        end)
        if not ok then logErr("fullbright", a); S.fullbright = false; toast("Fullbright failed"); return end
        VIS.ppv, VIS.bias = a, nil
        local pr, un, bi
        pcall(function() pr, un, bi = tonumber(a.Priority), UI.yes(a.bUnbound), tonumber(a.Settings.AutoExposureBias) end)
        log("fullbright: volume spawned, priority %s, everywhere %s, exposure %s", tostring(pr), tostring(un), tostring(bi))
    end
    if VIS.bias ~= S.fbBias then
        pcall(function() VIS.bright(VIS.ppv.Settings) end)
        VIS.bias = S.fbBias
    end
    VIS.camTick(pawn, now)
    if S.fbLight then
        if not valid(VIS.light) then
            local ok, a = pcall(VIS.spawn, pc, "/Script/Engine.PointLight")
            if not ok then logErr("fullbright light", a); S.fbLight = false; return end
            VIS.light, VIS.lightKey = a, nil
            local lc = UI.sub(a, "PointLightComponent")
            if lc then pcall(function() lc:SetMobility(2) end); pcall(function() lc:SetCastShadows(false) end) end
        end
        local lc = UI.sub(VIS.light, "PointLightComponent")
        if lc then
            local key = S.fbPower .. "|" .. S.fbRadius
            if VIS.lightKey ~= key then
                pcall(function() lc:SetIntensity(S.fbPower * 100) end)          -- 50 = 5000, Unreal's default lamp
                pcall(function() lc:SetAttenuationRadius(S.fbRadius * 100) end)
                VIS.lightKey = key
            end
            if Cam.x then pcall(function() VIS.light:K2_SetActorLocation({ X = Cam.x, Y = Cam.y, Z = Cam.z }, false, {}, true) end) end
        end
    elseif VIS.light then
        pcall(function() if valid(VIS.light) then VIS.light:K2_DestroyActor() end end)
        VIS.light = nil
    end
end
function VIS.lightOff()
    VIS.camOff()
    pcall(function() if valid(VIS.ppv) then VIS.ppv:K2_DestroyActor() end end)
    pcall(function() if valid(VIS.light) then VIS.light:K2_DestroyActor() end end)
    VIS.ppv, VIS.light, VIS.bias, VIS.lightKey = nil, nil, nil, nil
end
-- switch components of the game's sky off, remember which ones, switch exactly those on again
function VIS.comp(on, id, owner, field, pp)
    local o = VIS.off_[id]
    if not on and not o then return end
    local c = UI.sub(owner, field)
    if not c then return end
    if on then
        local ok, vis = pcall(function() if pp then return c.bEnabled end; return c.bVisible end)
        if ok and UI.yes(vis) then
            if pp then pcall(function() c.bEnabled = false end) else pcall(function() c:SetVisibility(false, false) end) end
            VIS.off_[id] = true
        end
    else
        if pp then pcall(function() c.bEnabled = true end) else pcall(function() c:SetVisibility(true, false) end) end
        VIS.off_[id] = nil
    end
end
VIS.FX = { "PostProcess_Cold", "PostProcess_Heat", "PostProcess_DamageIndicator", "PostProcess_Water", "PostProcess_OutOfWater", "PostProcess_Lensflare" }
function VIS.skyTick(pawn, now, off)
    if now < VIS.at and not off then return end
    VIS.at = now + 1
    if not (S.noFog or S.noClouds or S.noScreenFx or next(VIS.off_)) then return end
    if not valid(VIS.sky) and now >= (VIS.skyTry or 0) then
        VIS.skyTry = now + 20
        VIS.sky = FindFirstOf("BP_AtmosphereController_C")
        if not valid(VIS.sky) then VIS.sky = nil; logOnce("sky", "world: BP_AtmosphereController_C not found") end
    end
    if valid(VIS.sky) then
        VIS.comp(S.noFog and not off, "fog", VIS.sky, "ExponentialHeightFog")
        VIS.comp(S.noClouds and not off, "clouds", VIS.sky, "VolumetricCloud")
        VIS.comp(S.noFog and not off, "sand", VIS.sky, "PostProcess_SandStorm", true)
    end
    for _, f in ipairs(VIS.FX) do VIS.comp(S.noScreenFx and not off, f, pawn, f, true) end
end
function VIS.tod(pc)
    if valid(VIS.ts) then return VIS.ts end
    VIS.ts = nil
    pcall(function()
        local t = lib("/Script/Engine.Default__SubsystemBlueprintLibrary"):GetWorldSubsystem(pc, lib("/Script/Icarus.TimeOfDaySubsystem"))
        if valid(t) then VIS.ts = t end
    end)
    if not VIS.ts then logOnce("tod", "world: time subsystem not found") end
    return VIS.ts
end
function VIS.setHour(h)
    onGameThread(function()
        local pc = getPC()
        local pawn = getPawn(pc)
        if not hasAuth(pawn) then toast("Time of day: host / solo only"); return end
        local t = VIS.tod(pc)
        local ok, err = pcall(function() t:SetTimeOfDayHour(h) end)
        toast(ok and string.format("Time set to %02d:00", h) or "Time of day failed")
        if not ok then logErr("time of day", err) end
    end)
end
function VIS.timeTick(pc, now, auth)
    local want = auth and S.todScale or 1
    if want == 1 and not VIS.todBase then return end
    if VIS.todSet == want and now < (VIS.todAt or 0) then return end
    VIS.todAt = now + 5
    local t = VIS.tod(pc)
    if not t then return end
    if not VIS.todBase then
        local ok, v = pcall(function() return t.TimeScale end)
        VIS.todBase = ok and tonumber(v) or 1
        local w, b = PM.shared("w_tod"), PM.shared("b_tod")
        if w and b and math.abs(w - VIS.todBase) < 0.001 then VIS.todBase = b end
        log("time of day: game time scale %.3f", VIS.todBase)
    end
    pcall(function() t:SetTimeScale(VIS.todBase * want) end)
    PM.shared("w_tod", VIS.todBase * want); PM.shared("b_tod", VIS.todBase)
    VIS.todSet = want
    if want == 1 then VIS.todBase, VIS.todSet = nil, nil end
end
function VIS.tick(pc, pawn, now, auth)
    VIS.fovTick(pc, pawn, now)
    VIS.lightTick(pc, pawn, now)
    VIS.skyTick(pawn, now)
    VIS.timeTick(pc, now, auth)
end
function VIS.restore(pc, pawn)
    VIS.lightOff()
    if VIS.fovSet then pcall(function() pc:FOV(0) end); VIS.fovSet = nil end
    VIS.skyTick(pawn, os.clock(), true)
    if VIS.todBase then VIS.timeTick(pc, os.clock() + 100, false) end
end
function VIS.forget()                    -- world change: no game calls
    VIS.ppv, VIS.light, VIS.bias, VIS.lightKey, VIS.sky, VIS.skyTry, VIS.ts, VIS.fovSet, VIS.todBase, VIS.todSet = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    VIS.off_, UI.gs, VIS.cams, VIS.camAt, VIS.camBias, VIS.fcam = {}, nil, nil, nil, nil, nil
end

------------------------------------------------------------------------------
-- Teleport (host / solo) and freecam
------------------------------------------------------------------------------
local FC = { cam = nil, loc = nil, back = nil, tpReq = false, backReq = false }

function FC.keyDown(pc, fkey)
    local ok, d = pcall(function() return pc:IsInputKeyDown({ KeyName = FName(fkey) }) end)
    return ok and d == true
end

function FC.here(pawn)
    local x, y, z = actorLoc(pawn)
    if not x then return nil end
    return { X = x, Y = y, Z = z }
end

function FC.move(pawn, dest)
    local ok = false
    pcall(function() ok = pawn:K2_SetActorLocation(dest, false, {}, true) ~= false end)
    if not ok then
        pcall(function() ok = pawn:K2_TeleportTo(dest, pawn:K2_GetActorRotation()) == true end)
    end
    local mv = UI.sub(pawn, "CharacterMovement")
    if mv then pcall(function() mv:StopMovementImmediately() end) end
    return ok
end

-- Teleport moves only your own character. As a client it is done on this side and the server
-- decides: FC.check looks a moment later whether you are still there.
function FC.teleportTo(pawn, dest, label)
    local auth = hasAuth(pawn)
    if not auth and not S.tpClient then toast("Teleport as a client is switched off (Navigation)"); return false end
    if UI.sub(pawn, "AttachedToSeat") then toast("Leave the seat or mount first"); return false end
    local from = FC.here(pawn)
    local done = false
    if from and not auth and S.tpAsk then                        -- the game's own request; the server moves you, or refuses
        local px = UI.sub(getPC(), "BP_NetworkProxyComponent")
        local ok, err = pcall(function() px:Cheat_SetPlayerLocation(dest, true) end)
        log("teleport as client: request %s", ok and "sent" or tostring(err))
        done = ok
    end
    if not from or not (done or FC.move(pawn, dest)) then toast("Teleport failed"); return false end
    FC.back = from
    if auth then toast("Teleported" .. (label and (" to " .. label) or ""))
    else
        FC.pend = { x = dest.X, y = dest.Y, z = dest.Z, from = from, at = os.clock() + 1, label = label }
        local mv = UI.sub(pawn, "CharacterMovement")
        if mv then pcall(function() log("teleport as client: server trusts positions: %s, no error check: %s",
            tostring(mv.bServerAcceptClientAuthoritativePosition), tostring(mv.bIgnoreClientMovementErrorChecksAndCorrection)) end) end
    end
    return true
end
function FC.check(pawn, now)
    local P = FC.pend
    if not P or now < P.at then return end
    FC.pend = nil
    local x, y, z = actorLoc(pawn)
    if not x then return end
    local miss, home = vlen(x - P.x, y - P.y, 0) / 100, vlen(x - P.from.X, y - P.from.Y, z - P.from.Z) / 100
    log("teleport as client: %.1f m from the target, %.1f m from the start after 1 s", miss, home)
    if miss > 10 and home < miss then FC.back = nil; toast(S.tpAsk and "The server refused the teleport" or "The server put you back - try 'Ask the server' in Navigation")
    else toast("Teleported" .. (P.label and (" to " .. P.label) or "")) end
end
-- first thing hit between two points: { x, y, z, nx, ny, nz } or nil
function FC.trace(pawn, a, b)
    pawn = ESP.mount or pawn                                     -- riding: the trace has to ignore the animal
    local out = {}
    local ok, hitR = pcall(function()
        return ksl():LineTraceSingle(pawn, a, b, 0, false, {}, 0, out, true, { R = 0, G = 0, B = 0, A = 0 }, { R = 0, G = 0, B = 0, A = 0 }, 0)
    end)
    if not (ok and hitR) then return nil end
    local r
    pcall(function()
        local h = out.ImpactPoint and out or unwrap(out[1]) or out
        local p, n = h.ImpactPoint or h.Location, h.ImpactNormal
        if p and p.X then r = { x = p.X, y = p.Y, z = p.Z, nx = n and n.X or 0, ny = n and n.Y or 0, nz = n and n.Z or 1 } end
    end)
    return r
end
-- to the point under the crosshair (of the freecam too); at a wall: in front of it, on the ground
function FC.cross(pc, pawn)
    if not Cam.x then return end
    Cam.update(pc)
    local R = S.tpRange * 100
    local h = FC.trace(pawn, { X = Cam.x + Cam.fx * 60, Y = Cam.y + Cam.fy * 60, Z = Cam.z + Cam.fz * 60 },
                       { X = Cam.x + Cam.fx * R, Y = Cam.y + Cam.fy * R, Z = Cam.z + Cam.fz * R })
    if not h then toast(string.format("Nothing under the crosshair within %d m", S.tpRange)); return end
    local x, y, z = h.x + h.nx * 70, h.y + h.ny * 70, h.z + h.nz * 70
    if h.nz < 0.6 then
        local g = FC.trace(pawn, { X = x, Y = y, Z = z }, { X = x, Y = y, Z = z - 5000 })
        if g then z = g.z end
    else z = h.z end
    S.freecam = false
    FC.teleportTo(pawn, { X = x, Y = y, Z = z + 120 }, "crosshair")
end

function FC.goBack(pawn)
    if not FC.back then toast("Nowhere to go back to yet"); return end
    local b = FC.back
    FC.teleportTo(pawn, b, "previous spot")
end

-- trace down from the freecam, land a little above the hit
function FC.teleport(pc, pawn)
    if not (FC.cam and FC.loc) then toast("Teleport: turn freecam on first"); return end
    local l = FC.loc
    local dest = { X = l.X, Y = l.Y, Z = l.Z }
    local h = FC.trace(pawn, { X = l.X, Y = l.Y, Z = l.Z }, { X = l.X, Y = l.Y, Z = l.Z - 50000 })
    if h then dest.Z = h.z + 150 end
    S.freecam = false
    FC.teleportTo(pawn, dest, "freecam")
end

-- Freecam orientation: our own basis (forward f, right r, up u), turned by the MouseX / MouseY
-- axis keys, because look input is off while flying. Yaw turns around the world's up.
local function axesOf(rot)
    local p, y, r = math.rad(rot.Pitch or 0), math.rad(rot.Yaw or 0), math.rad(rot.Roll or 0)
    local sp, cp, sy, cy, sr, cr = math.sin(p), math.cos(p), math.sin(y), math.cos(y), math.sin(r), math.cos(r)
    return { cp * cy, cp * sy, sp },
           { sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, -sr * cp },
           { -(cr * sp * cy + sr * sy), cy * sr - cr * sp * sy, cr * cp }
end
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function norm(a) local l = vlen(a[1], a[2], a[3]); if l < 1e-9 then return a end return { a[1] / l, a[2] / l, a[3] / l } end
local function spin(v, k, ang)       -- Rodrigues: rotate v around unit axis k
    local c, s = math.cos(ang), math.sin(ang)
    local kv, kd = cross(k, v), dot(k, v) * (1 - c)
    return { v[1] * c + kv[1] * s + k[1] * kd, v[2] * c + kv[2] * s + k[2] * kd, v[3] * c + kv[3] * s + k[3] * kd }
end
-- basis -> FRotator (inverse of axesOf)
function FC.rotOf(f, u)
    local pitch = math.deg(math.atan(f[3], math.sqrt(f[1] * f[1] + f[2] * f[2])))
    local yaw = math.deg(math.atan(f[2], f[1]))
    local p, y = math.rad(pitch), math.rad(yaw)
    local up0 = { -math.sin(p) * math.cos(y), -math.sin(p) * math.sin(y), math.cos(p) }
    local right0 = { -math.sin(y), math.cos(y), 0 }
    local roll = math.deg(math.atan(dot(u, right0), dot(u, up0)))
    return { Pitch = pitch, Yaw = yaw, Roll = roll }
end
FC.axesOf = axesOf

function FC.look(pc)
    local dx, dy = 0, 0
    local okX, x = pcall(function() return pc:GetInputAnalogKeyState({ KeyName = FName("MouseX") }) end)
    local okY, y = pcall(function() return pc:GetInputAnalogKeyState({ KeyName = FName("MouseY") }) end)
    if okX and type(x) == "number" then dx = x end
    if okY and type(y) == "number" then dy = y end
    if (dx ~= 0 or dy ~= 0) and not FC.lookLogged then FC.lookLogged = true; log("freecam look: MouseX %.3f MouseY %.3f", dx, dy) end
    if not (okX and okY) then logOnce("fclook", "freecam: GetInputAnalogKeyState failed (%s), arrow keys only", tostring(x)) end
    local k = 1.5                      -- arrow keys: degrees per frame
    if FC.keyDown(pc, "Left") then dx = dx - k end
    if FC.keyDown(pc, "Right") then dx = dx + k end
    if FC.keyDown(pc, "Up") then dy = dy + k end
    if FC.keyDown(pc, "Down") then dy = dy - k end
    return dx, dy
end

-- The game adds walking input past the engine's "ignore move input" flag, so the character's whole
-- input is taken off the controller while you fly. Keys for flying are read from the controller.
function FC.hold(pc, pawn, on)
    if on then
        local x, y, z = actorLoc(pawn)
        FC.body = x and { x = x, y = y, z = z } or nil
        FC.bodyT, FC.bodyLog = os.clock(), nil
        pcall(function() pawn:SetWantsAutoRun(false) end)
        local ok, err = pcall(function() pawn:DisableInput(pc) end)
        pcall(function() FC.block = UI.yes(pawn.BlockInputActions); pawn.BlockInputActions = true end)
        log("freecam: character input off (%s)", ok and "ok" or tostring(err))
    else
        pcall(function() pawn:EnableInput(pc) end)
        if FC.block == false then pcall(function() pawn.BlockInputActions = false end) end
        FC.block, FC.body = nil, nil
    end
end
-- where your character stands: box, name and distance, at the screen edge when out of view.
-- The start point is drawn too when the character has moved away from it (pushed, vehicle).
function FC.drawBody()
    local a, b = UI.fcYou, UI.fcStart
    local pawn = S.freecam and FC.cam and Cam.ok and getPawn() or nil
    if not pawn or not FC.body then
        if a then hideEl(a.l); hideEl(a.d); hideEl(b.l); hideEl(b.d) end
        return
    end
    if not a then
        a = { l = newLabel(13, 1.0, Z.mark), d = newDot(Z.mark) }
        b = { l = newLabel(12, 1.0, Z.mark), d = newDot(Z.mark) }
        UI.fcYou, UI.fcStart = a, b
    end
    local x, y, z = actorLoc(pawn)
    if not x then return end
    local sx, sy, d, off = Cam.pin(x, y, z, 50)
    setDot(a.d, sx, sy, 10, FC.YOU)
    setLabel(a.l, string.format(off and "> YOU  %dm <" or "YOU  %dm", math.floor(d + 0.5)), FC.YOU, sx, sy - 8)
    if not off then ESP.box3d(x, y, z, ESP.boxFor(90, 40, 40), FC.YOU) end
    local B = FC.body
    local moved = vlen(x - B.x, y - B.y, z - B.z)
    if moved > 200 then
        if not FC.bodyLog then FC.bodyLog = true; log("freecam: character moved %.1f m from the start point after %.1f s", moved / 100, os.clock() - FC.bodyT) end
        local tx, ty, td = Cam.pin(B.x, B.y, B.z, 50)
        setDot(b.d, tx, ty, 8, { 1, 1, 1 })
        setLabel(b.l, string.format("START  %dm", math.floor(td + 0.5)), { 1, 1, 1 }, tx, ty - 8)
    else hideEl(b.l); hideEl(b.d) end
end
FC.YOU = hx("#3ec6e0")
ESP.extra[#ESP.extra + 1] = FC.drawBody

function FC.start(pc, pawn)
    local cm = UI.sub(pc, "PlayerCameraManager")
    if not cm then return end
    local l = cm:GetCameraLocation()
    local f, r, u = axesOf(cm:GetCameraRotation())
    local tf = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = l.X, Y = l.Y, Z = l.Z }, Scale3D = { X = 1, Y = 1, Z = 1 } }
    local gs = StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local a = gs:BeginDeferredActorSpawnFromClass(pc, StaticFindObject("/Script/Engine.CameraActor"), tf, 1, nil)
    if not valid(a) then error("could not spawn camera") end
    gs:FinishSpawningActor(a, tf)
    pc:SetViewTargetWithBlend(a, 0, 0, 0, false)
    pcall(function() pc:SetIgnoreMoveInput(true) end)
    pcall(function() pc:SetIgnoreLookInput(true) end)
    FC.hold(pc, pawn, true)
    FC.on = true
    FC.old = a
    FC.cam, FC.loc = a, { X = l.X, Y = l.Y, Z = l.Z }
    FC.f, FC.r, FC.u = f, r, u
    FC.gameFov, FC.fovSet, FC.fovLog = S.fov > 0 and tonumber(cm.DefaultFOV) or tonumber(cm:GetFOVAngle()) or 90, nil, nil
    pcall(function() UI.sub(a, "CameraComponent"):SetConstraintAspectRatio(false) end)
    toast("Freecam ON  (mouse / arrows look, WASD, Space up, Ctrl down, Shift fast)")
end

function FC.stop(pc, pawn)
    if not FC.cam then return end
    pcall(function() pc:SetViewTargetWithBlend(pawn, 0, 0, 0, false) end)
    pcall(function() pc:SetIgnoreMoveInput(false) end)
    pcall(function() pc:SetIgnoreLookInput(false) end)
    FC.hold(pc, pawn, false)
    FC.on = nil
    pcall(function() if valid(FC.cam) then FC.cam:K2_DestroyActor() end end)
    FC.cam, FC.loc = nil, nil
end

function FC.tick(pc, pawn, now)
    if FC.tpReq then FC.tpReq = false; FC.teleport(pc, pawn) end
    if FC.backReq then FC.backReq = false; FC.goBack(pawn) end
    if FC.crossReq then FC.crossReq = false; FC.cross(pc, pawn) end
    FC.check(pawn, now)
    local dt = FC.last and clamp(now - FC.last, 0, 0.1) or 0
    FC.last = now
    if S.freecam and not FC.cam then
        local ok, err = pcall(FC.start, pc, pawn)
        if not ok then logErr("freecam", err); S.freecam = false; toast("Freecam failed: " .. tostring(err)) end
        return
    end
    if not S.freecam then
        if FC.cam then FC.stop(pc, pawn); toast("Freecam OFF") end
        return
    end
    if not valid(FC.cam) then FC.cam = nil; return end
    local f, u = FC.f, FC.u
    if not FC.menuOpen then
        local dx, dy = FC.look(pc)
        local sens = math.rad(S.fcLook)
        local up = { 0, 0, 1 }
        if dx ~= 0 then f, u = spin(f, up, dx * sens), spin(u, up, dx * sens) end
        if dy ~= 0 then
            local r = norm(cross(u, f))
            local nf, nu = spin(f, r, -dy * sens), spin(u, r, -dy * sens)
            if math.abs(dot(nf, up)) < 0.985 then f, u = nf, nu end     -- no flip over the top
        end
        f = norm(f)
        local r = norm(cross(u, f))
        u = norm(cross(f, r))
        FC.f, FC.u = f, u
    end
    local r = norm(cross(u, f))
    local mx, my, mz = 0, 0, 0
    if not FC.menuOpen then
        if FC.keyDown(pc, "W") then mx, my, mz = mx + f[1], my + f[2], mz + f[3] end
        if FC.keyDown(pc, "S") then mx, my, mz = mx - f[1], my - f[2], mz - f[3] end
        if FC.keyDown(pc, "D") then mx, my, mz = mx + r[1], my + r[2], mz + r[3] end
        if FC.keyDown(pc, "A") then mx, my, mz = mx - r[1], my - r[2], mz - r[3] end
        if FC.keyDown(pc, "SpaceBar") then mx, my, mz = mx + u[1], my + u[2], mz + u[3] end
        if FC.keyDown(pc, "LeftControl") or FC.keyDown(pc, "C") then mx, my, mz = mx - u[1], my - u[2], mz - u[3] end
    end
    local len = vlen(mx, my, mz)
    if len > 0 then
        local m = S.fcSpeed * 100 * (FC.keyDown(pc, "LeftShift") and 3 or 1) * dt / len
        FC.loc.X, FC.loc.Y, FC.loc.Z = FC.loc.X + mx * m, FC.loc.Y + my * m, FC.loc.Z + mz * m
    end
    FC.cam:K2_SetActorLocationAndRotation(FC.loc, FC.rotOf(f, u), false, {}, true)
    FC.fovTick(pc, now)
end
-- The freecam is a camera of its own with its own field of view (90 by default): the slider goes
-- to it directly, 0 = the one the game had when the freecam started.
function FC.fovTick(pc, now)
    local want = S.fov > 0 and S.fov or FC.gameFov or 90
    if want ~= FC.fovSet then
        local c = UI.sub(FC.cam, "CameraComponent")
        if not c then return end
        local ok, err = pcall(function() c:SetFieldOfView(want) end)
        if not ok then logOnce("fcfov", "freecam: field of view not set: %s", tostring(err)) end
        FC.fovSet, FC.fovLog = want, now + 1
    elseif FC.fovLog and now >= FC.fovLog then
        FC.fovLog = nil
        local cm = UI.sub(pc, "PlayerCameraManager")
        local ok, v = pcall(function() return cm:GetFOVAngle() end)
        log("freecam: field of view set %.0f, seen %s", want, ok and string.format("%.0f", tonumber(v) or 0) or "?")
    end
end

------------------------------------------------------------------------------
-- Shot path: flight of the next arrow / bullet from where you aim. The weapon's own launch
-- force gives the strength (also half drawn bows); how fast that makes the projectile and how
-- much it drops is measured from your own first shot and kept per weapon in shots.txt.
------------------------------------------------------------------------------
local SHOT = { file = modDir .. "shots.txt", next = 0, col = hx("#7dff5a") }
function SHOT.forget() SHOT.item, SHOT.ctl, SHOT.pts, SHOT.hit, SHOT.seek, SHOT.last, SHOT.known, SHOT.dr, SHOT.rays = nil, nil, nil, nil, nil, nil, nil, nil, nil end
function SHOT.load()
    if SHOT.db then return SHOT.db end
    SHOT.db = {}
    local f = io.open(SHOT.file, "r")
    if f then
        local good = false
        for l in f:lines() do
            if l == "v2" then good = true end                    -- older files may hold bullets that were measured after a hit
            local w, k, g, m = l:match("^(.-)|([%d%.e%-]+)|([%d%.e%-]+)|([%d%.e%-]+)")
            if good and w and tonumber(k) then SHOT.db[w] = { k = tonumber(k), g = tonumber(g), max = tonumber(m) } end
        end
        f:close()
    end
    return SHOT.db
end
function SHOT.save()
    local f = io.open(SHOT.file, "w")
    if not f then return end
    f:write("v2\n")
    for w, d in pairs(SHOT.db) do f:write(string.format("%s|%.6f|%.4f|%.2f\n", w, d.k, d.g, d.max or 0)) end
    f:close()
end
-- the part of the held weapon that fires: it has GetLaunchForce
function SHOT.weapon(pawn, now)
    if SHOT.item and now < (SHOT.itemAt or 0) then return valid(SHOT.ctl) and SHOT.ctl or nil end
    SHOT.itemAt = now + 0.5
    local it
    pcall(function() it = pawn:GetFocusedItemActor() end)
    if not valid(it) then SHOT.forget(); return nil end
    local k = addr(it)
    if SHOT.item == k then return valid(SHOT.ctl) and SHOT.ctl or nil end
    SHOT.forget()
    SHOT.item, SHOT.name = k, className(it)
    local ok, arr = pcall(function() return it:K2_GetComponentsByClass(lib("/Script/Icarus.ActionableBehaviour")) end)
    local names, best = {}, nil
    for _, c in ipairs(ok and toList(arr) or {}) do
        if valid(c) then
            local cn = className(c)
            names[#names + 1] = cn
            if cn:lower():find("firecontroller") then best = c
            elseif cn == "BP_ActionableBehaviour_Firearm_C" and not best then best = c end
        end
    end
    SHOT.ctl = best
    if best then logOnce("shot" .. SHOT.name, "shot: %s uses %s", SHOT.name, className(best))
    elseif #names > 0 then logOnce("shot" .. SHOT.name, "shot: %s is no firearm (%s)", SHOT.name, table.concat(names, ", ")) end
    return best
end
-- The force the aim counts on. A bow gives a small force while it is being drawn or reloaded: with
-- that the arrow would need seconds and the aim went far above the target. So: the full draw.
function SHOT.aimForce(d)
    local full = math.max(d.max or 0, SHOT.known == SHOT.name and SHOT.maxF or 0)
    if SHOT.charged or SHOT.force < full * 0.5 then return math.max(full, SHOT.force) end
    return SHOT.force
end
-- Faster draw: ChargePower rises by itself while the bow is drawn; what the game added is
-- multiplied. The first write jumps ahead a little to see whether the game adds to our value or
-- calculates its own from the time (then its value is multiplied instead).
function SHOT.draw2(c)
    local mult = S.drawSpeed
    local p = tonumber(c.ChargePower)
    if not p then return end
    local D = SHOT.dr
    if mult <= 1 or p < 0.01 then SHOT.dr = nil; return end
    if not D then D = { raw = p, first = p, at = os.clock() }; SHOT.dr = D
    elseif p == D.w then return                                  -- the game did not touch it this frame
    elseif D.probe then
        D.probe = nil
        SHOT.adds = p >= D.w
        log("bow draw: game power %.3f, set %.3f, next %.3f -> the game %s", D.first, D.w, p, SHOT.adds and "adds to it" or "sets its own value")
        D.raw = SHOT.adds and D.first + (p - D.w) or p
    elseif SHOT.adds then D.raw = D.raw + math.max(0, p - D.w)
    else D.raw = p end
    if D.raw > 1.5 then logOnce("drawScale", "bow draw: power above 1 (%.2f), left alone", D.raw); return end
    if p >= 1 and (D.w == nil or p >= D.w) then D.w = p; return end
    local want
    if SHOT.adds == nil then D.probe = true; want = math.min(1, p + 0.2)
    else want = math.min(1, D.raw * mult) end
    if want > p then c.ChargePower = want; D.w = tonumber(c.ChargePower) else D.w = p end
end
function SHOT.tick(pc, pawn, now)
    if not (S.shotPath or S.aimOn or S.drawSpeed > 1 or S.wallShot) then if SHOT.item then SHOT.forget() end return end
    local c = SHOT.weapon(pawn, now)
    if not c then SHOT.pts = nil; return end
    local charged = className(c):lower():find("charge") ~= nil
    SHOT.charged = charged
    if charged then SHOT.draw2(c) end
    local d = SHOT.load()[SHOT.name]
    if now >= SHOT.next then
        SHOT.next = now + 0.06
        local force, power
        pcall(function() force = tonumber(c:GetLaunchForce()) end)
        if charged then power = tonumber(c.ChargePower) end
        if force and force > 0 then
            SHOT.maxF = math.max(SHOT.known == SHOT.name and SHOT.maxF or 0, force, d and d.max or 0)
            SHOT.known = SHOT.name
            SHOT.force = (charged and (power or 0) < 0.01) and SHOT.maxF or force
        end
        -- a shot: the fire time of the weapon changed; look for the projectile a few times
        local lf
        if className(c):lower():find("firecontroller") then lf = tonumber(c.LastFireTime) else lf = tonumber(c.FireTime) end
        if lf and SHOT.last and lf ~= SHOT.last then SHOT.seek = { n = 0, at = now, force = SHOT.used or SHOT.force }; UI.AIM.fired(now) end
        SHOT.last = lf
        SHOT.used = SHOT.force
        local aim = S.shotAlways
        if not aim then pcall(function() aim = UI.yes(pawn.bIsAiming) end) end
        if charged and (power or 0) > 0.01 then aim = true end
        if S.shotPath and aim and SHOT.force and not S.freecam and Cam.ok then SHOT.calc(pawn, d) else SHOT.pts = nil end
    end
    local q = SHOT.seek
    if q and now >= q.at and now >= ESP.nextSearch and not ESP.J then
        q.n, q.at = q.n + 1, now + 0.1
        ESP.nextSearch = now + CFG.SEARCH_GAP
        if SHOT.learn(q, pawn) or q.n >= 3 then SHOT.seek = nil end
    end
end
-- A rifle bullet is gone after a frame or two, so the search often finds something else: a bullet after its hit, an old
-- one, a friend's. Counted is only a shot of your own that has not hit anything yet; if there is none, launch
-- impulse / weight of your newest shot (both stay readable after the hit).
function SHOT.learn(q, pawn)
    local best, bd, calc, ct
    local mine = addr(pawn)
    for _, p in ipairs(FindAllOf("IcarusProjectileComponent") or {}) do
        if valid(p) then pcall(function()
            local o = p:GetOwner()
            if not valid(o) then return end
            local b
            pcall(function() b = toList(o:K2_GetComponentsByClass(lib("/Script/Icarus.BallisticComponent")))[1] end)
            b = b and valid(b) and b or nil
            local who = b and (UI.sub(b, "FiringPlayer") or UI.sub(b, "FiringActor"))
            local own = who and addr(who) == mine
            if who and not own then return end
            local hitYet = false
            if own then
                pcall(function() hitYet = UI.yes(b.HasValidHit) or UI.yes(b.HasRicocheted) or (tonumber(b.NumBounces) or 0) > 0 end)
                pcall(function()
                    local f, d = b.FireData, b.CachedBallisticData
                    local t, w = tonumber(f.TimeFired) or 0, tonumber(d.Weight) or 0
                    local il = vlen(f.Impulse.X, f.Impulse.Y, f.Impulse.Z)
                    local id = string.format("%d %.3f %.3f %.3f", t, f.Impulse.X, f.Impulse.Y, f.Impulse.Z)
                    SHOT.rays = SHOT.rays or {}
                    if il > 0 and not SHOT.rays[id] then         -- where this shot started and where it went; TimeFired may be whole seconds
                        SHOT.rays[id] = true
                        local l = b.SpawnLocation
                        local far = vlen(l.X - Cam.x, l.Y - Cam.y, l.Z - Cam.z) > 1000            -- not known on this side
                        q.rays = q.rays or {}
                        q.rays[#q.rays + 1] = { t = t, x = far and Cam.x or l.X, y = far and Cam.y or l.Y, z = far and Cam.z or l.Z, cam = far, dx = f.Impulse.X / il, dy = f.Impulse.Y / il, dz = f.Impulse.Z / il }
                    end
                    local sp = w > 0 and il / w or 0
                    if sp > 2000 and sp < 300000 and (not ct or t > ct) then calc, ct = { sp = sp, g = tonumber(d.GravityScale) or 1 }, t end
                end)
            end
            local v = p.Velocity
            local sp = vlen(v.X, v.Y, v.Z)
            if hitYet or sp < 300 or (v.X * Cam.fx + v.Y * Cam.fy + v.Z * Cam.fz) / sp < 0.9 then return end
            local x, y, z = actorLoc(o)
            if not x then return end
            local dx, dy, dz = x - Cam.x, y - Cam.y, z - Cam.z
            local dist = vlen(dx, dy, dz)
            if not own and dist > 500 and (dx * Cam.fx + dy * Cam.fy + dz * Cam.fz) / dist < 0.98 then return end      -- not from here
            if dist < 60000 and (not bd or dist < bd) then best, bd = { sp = sp, g = tonumber(p.ProjectileGravityScale) or 1, own = own }, dist end
        end) end
    end
    local P = UI.AIM.proof
    if q.rays and P and not P.ray and P.p then                   -- several new ones in a burst: the one that fits best
        local bestA
        for _, ray in ipairs(q.rays) do
            local x, y, z = P.p[1] - ray.x, P.p[2] - ray.y, P.p[3] - ray.z
            local a = (x * ray.dx + y * ray.dy + z * ray.dz) / math.max(1, vlen(x, y, z))
            if not bestA or a > bestA then bestA, P.ray = a, ray end
        end
        P.n = #q.rays
    end
    if best and calc then logOnce("shotcmp" .. tostring(SHOT.name), "shot: %s seen at %.0f cm/s, impulse / weight gives %.0f", tostring(SHOT.name), best.sp, calc.sp) end
    local old = SHOT.load()[SHOT.name]
    if best and q.force and old and best.sp < old.k * q.force * 0.7 and not SHOT.charged then      -- a gun does not get slower by itself
        logOnce("shotslow" .. tostring(SHOT.name), "shot: %s seen at %.0f cm/s, %.0f known, ignored", tostring(SHOT.name), best.sp, old.k * q.force)
        best = nil
    end
    if not best and calc and not old then best = calc end
    if not best or not q.force then return false end
    local known = SHOT.load()[SHOT.name]
    if UI.GUN.A and UI.GUN.A.force and (UI.GUN.A.now ~= UI.GUN.A.force or UI.GUN.A.slow or UI.GUN.A.seek) then return true end      -- changed speed: no measurement
    if S.drawSpeed > 1 and known then                            -- the server may have fired it with less power: never a new measurement
        log("bow draw: arrow left with %.0f cm/s, expected %.0f", best.sp, q.force * known.k)
        return true
    end
    SHOT.load()[SHOT.name] = { k = best.sp / q.force, g = best.g, max = SHOT.maxF }
    SHOT.save()
    log("shot: %s force %.1f -> %.0f cm/s, gravity x%.2f", SHOT.name, q.force, best.sp, best.g)
    return true
end
function SHOT.calc(pawn, d)
    local sp = SHOT.force * (d and d.k or 1)
    if not d then sp = clamp(sp, 3000, 40000) end
    local g = -980 * (d and d.g or 1)
    local x, y, z = Cam.x + Cam.fx * 60, Cam.y + Cam.fy * 60, Cam.z + Cam.fz * 60
    local vx, vy, vz = Cam.fx * sp, Cam.fy * sp, Cam.fz * sp
    local dt = clamp(400 / sp, 0.02, 0.08)
    local pts, t = { { x, y, z } }, 0
    SHOT.hit, SHOT.guess = nil, d == nil
    for _ = 1, 45 do
        local nx, ny, nz = x + vx * dt, y + vy * dt, z + vz * dt + 0.5 * g * dt * dt
        vz = vz + g * dt
        t = t + dt
        local h = FC.trace(pawn, { X = x, Y = y, Z = z }, { X = nx, Y = ny, Z = nz })
        if h then pts[#pts + 1] = { h.x, h.y, h.z }; SHOT.hit = { h.x, h.y, h.z, t }; break end
        x, y, z = nx, ny, nz
        pts[#pts + 1] = { x, y, z }
        dt = math.min(dt * 1.06, 0.15)
    end
    SHOT.pts = pts
end
function SHOT.draw()
    local pts = SHOT.pts
    local l = UI.shotLabel
    if not (pts and Cam.ok) then if l then hideEl(l) end return end
    local px, py
    for _, p in ipairs(pts) do
        local sx, sy = Cam.project(p[1], p[2], p[3])
        if sx and px then ESP.line(px, py, sx, sy, SHOT.col, 2) end
        px, py = sx, sy
    end
    local h, sx, sy, dist = SHOT.hit, nil, nil, nil
    if h then sx, sy, dist = Cam.project(h[1], h[2], h[3]) end
    if not sx then if l then hideEl(l) end return end
    ESP.line(sx - 7, sy - 7, sx + 7, sy + 7, ESP.HUNT, 2.5)
    ESP.line(sx - 7, sy + 7, sx + 7, sy - 7, ESP.HUNT, 2.5)
    if not l then l = newLabel(12, 1.0, Z.label); UI.shotLabel = l end
    setLabel(l, string.format("%dm  %.1fs%s", math.floor(dist + 0.5), h[4], SHOT.guess and "  (fire once to measure)" or ""), SHOT.col, sx + 60, sy - 6)
end
ESP.extra[#ESP.extra + 1] = SHOT.draw

------------------------------------------------------------------------------
-- Aim assist: while its key is on, the view turns to the creature nearest to the crosshair.
-- Wild creatures only: no players, no tames, no traders. Only the key of the target is kept,
-- the actor comes from the creature list (dropped on every world change) and is checked each frame.
------------------------------------------------------------------------------
UI.AIM = { next = 0, shots = 0 }
-- Speed of the target. An animal that is moved by its animation can report 0, then the way it really went counts.
function UI.AIM.speed(e, now)
    local A = UI.AIM
    local vx, vy, vz = 0, 0, 0
    pcall(function() local v = e.actor:GetVelocity(); vx, vy, vz = v.X, v.Y, v.Z end)
    local x, y, z = actorLoc(e.actor)
    if not x then return vx, vy, vz end
    local H = A.hist
    if not H or H.key ~= e.key then H = { key = e.key }; A.hist = H end
    H[#H + 1] = { t = now, x = x, y = y, z = z }
    while #H > 2 and now - H[2].t >= 0.2 do table.remove(H, 1) end
    local o = H[1]
    if now - o.t >= 0.1 and now - o.t < 0.5 and vlen(vx, vy, 0) < 50 then
        local d = now - o.t
        local wx, wy = (x - o.x) / d, (y - o.y) / d
        if vlen(wx, wy, 0) > 100 and vlen(wx, wy, 0) < 3000 then return wx, wy, 0 end
    end
    return vx, vy, vz
end
-- As a client the host fires the bullet, and what you see of the animal is older than what the host has:
-- both ways together are one ping. Unreal keeps it in steps of 4 ms.
function UI.AIM.lag(pawn, now)
    local A = UI.AIM
    if now >= (A.pingAt or 0) then
        A.pingAt, A.ping = now + 1, 0
        if not hasAuth(pawn) then
            local ps = UI.sub(pawn, "PlayerState")
            if ps then pcall(function() A.ping = clamp((tonumber(ps.Ping) or 0) * 0.004, 0, 0.4) end) end
        end
    end
    return A.ping + S.aimExtra / 1000
end
-- How far the animal is moved for the lead: t = flight time of the bullet, lag = ping.
-- Towards the player only the flight counts, not the ping, and never closer than 2.5 m: the led point came in front of the
-- animal and, seen from eye height, in the ground; close by it even went past the player (user and test, 27 Dec).
-- Up at most 30 %, down 15 % of the way along the ground: landing from a jump also pointed into the ground.
function UI.AIM.ahead(x, y, vx, vy, vz, t, lag)
    local dx, dy = x - Cam.x, y - Cam.y
    local d = math.max(1, vlen(dx, dy, 0))
    dx, dy = dx / d, dy / d
    local along = vx * dx + vy * dy                              -- < 0 = comes closer
    local sx, sy = vx - along * dx, vy - along * dy              -- sideways: counts in full
    local far = along * (along < 0 and t or t + lag)
    if far < 0 then far = math.max(far, math.min(0, 250 - d)) end
    local mx, my = sx * (t + lag) + dx * far, sy * (t + lag) + dy * far
    local cap = 0.3 * vlen(mx, my, 0)
    return mx, my, clamp(vz * (t + lag), -cap * 0.5, cap)
end
function UI.AIM.health(key)
    for _, e in ipairs(ESP.npcs or {}) do if e.key == key and valid(e.actor) then
        local h
        pcall(function() h = tonumber(UI.sub(e.actor, "ActorState").Health) end)
        return h
    end end
    return nil                                                   -- not "nothing": tostring() needs a value
end
function UI.AIM.fired(now)                                       -- for the log: the first 40 aimed shots and what they did
    local A = UI.AIM
    if not A.key or not A.info or A.proof then return end
    A.shots = A.shots + 1
    local head = S.aimPart >= 2 and not (A.onBody and A.onBody[A.key])
    local ads, hip, aim = false, {}, {}
    pcall(function() ads = UI.yes(getPawn().bIsAiming) end)
    pcall(function() local d = SHOT.ctl.FirearmData; hip, aim = { d.HipAccuracy.X, d.HipAccuracy.Y }, { d.AimAccuracy.X, d.AimAccuracy.Y } end)
    local quick = (A.vel or 0) > 200                              -- running targets have their own 60 lines
    if quick then A.runs = (A.runs or 0) + 1 end
    A.proof = { rad = head and A.rad or nil, cn = A.cn, log = A.shots <= 40 or quick and A.runs <= 60, key = A.key, at = now + 1, hp = A.health(A.key), p = A.goal, txt = string.format("%s, at the %s, lead %s, sights %s, spread hip %s/%s aim %s/%s", A.info,
        head and "head" or "body", S.aimLead and "on" or "OFF", ads and "yes" or "no", tostring(hip[1]), tostring(hip[2]), tostring(aim[1]), tostring(aim[2])) }
end
-- how far the bullet's line passes from the point that was aimed at
function UI.AIM.miss(ray, p)
    if not ray or not p then return "bullet not found" end
    local x, y, z = p[1] - ray.x, p[2] - ray.y, p[3] - ray.z
    local t = x * ray.dx + y * ray.dy + z * ray.dz
    local ox, oy, oz = ray.dx * t - x, ray.dy * t - y, ray.dz * t - z
    return string.format("bullet passes %.0f cm beside and %.0f cm %s the point%s", vlen(ox, oy, 0), math.abs(oz), oz >= 0 and "above" or "below", ray.cam and " (start = camera)" or "")
end
-- Middle of the head. The head bone sits at its back end and the game's crit zone is not in the middle either (user, 27 Dec).
-- 1. the shape bullets hit: the body of the head bone in the mesh's PhysicsAsset  2. between head bone and face bones
function UI.AIM.parts(body)                                      -- the shapes of one bone: { x, y, z, volume }, biggest first
    local parts = {}
    local function add(c, v)
        local x, y, z = tonumber(c.X), tonumber(c.Y), tonumber(c.Z)
        if x and y and z and v and v > 0 then parts[#parts + 1] = { x, y, z, v } end
    end
    local function each(list, fn) pcall(function() for _, s in ipairs(toList(body.AggGeom[list])) do pcall(fn, s) end end) end
    each("SphereElems", function(s) add(s.Center, 4.19 * s.Radius ^ 3) end)
    each("SphylElems", function(s) add(s.Center, 3.14 * s.Radius ^ 2 * (s.Length + 1.33 * s.Radius)) end)
    each("BoxElems", function(s) add(s.Center, s.X * s.Y * s.Z) end)
    each("ConvexElems", function(s)
        local a, b = s.ElemBox.Min, s.ElemBox.Max
        add({ X = (a.X + b.X) / 2, Y = (a.Y + b.Y) / 2, Z = (a.Z + b.Z) / 2 }, (b.X - a.X) * (b.Y - a.Y) * (b.Z - a.Z) * 0.6)
    end)
    table.sort(parts, function(p, q) return p[4] > q[4] end)
    return parts
end
function UI.AIM.ball(v) return (v * 0.239) ^ (1 / 3) end         -- radius of a ball with this volume
function UI.AIM.shape(mesh, set, cn)
    if set.shape ~= nil then return set.shape end
    set.shape = false                                            -- read once per mesh, also when it fails
    local pa = UI.sub(mesh, "PhysicsAssetOverride") or UI.sub(mesh, "SkeletalMesh", "PhysicsAsset")
    local best, bn
    if pa then logOnce("physasset", "head middle: reading the first hit shape list") end      -- a crash right after this line = this read
    for _, b in ipairs(pa and toList(pa.SkeletalBodySetups) or {}) do
        local n
        if valid(b) then pcall(function() n = b.BoneName:ToString() end) end
        if n and n:lower():find("head", 1, true) and (not bn or n == set.head.name or (#n < #bn and bn ~= set.head.name)) then best, bn = b, n end
    end
    if best then
        local parts = UI.AIM.parts(best)
        if #parts > 0 then
            set.shape = { f = FName(bn), parts = parts, x = parts[1][1], y = parts[1][2], z = parts[1][3], rad = UI.AIM.ball(parts[1][4]) }
            log("head middle: %s from the hit shape of bone %s (%d parts), %.0f cm from the bone, about %.0f cm in radius", cn, bn, #parts, vlen(set.shape.x, set.shape.y, set.shape.z), set.shape.rad)
            return set.shape
        end
    end
    local face = {}
    for _, n in ipairs(set.names or {}) do
        local l = n:lower()
        if #face < 6 and (l:find("jaw") or l:find("nose") or l:find("mouth") or l:find("snout") or l:find("muzzle") or l:find("beak") or l:find("eye")) then
            local p, guard = set.parent[n], 0
            while p and p ~= set.head.name and guard < 12 do p = set.parent[p]; guard = guard + 1 end
            if p == set.head.name then face[#face + 1] = FName(n) end
        end
    end
    if #face > 0 then set.shape = { face = face } end
    log("head middle: %s has no hit shape for the head, %s", cn, #face > 0 and "taken from " .. #face .. " face bones" or "the crit zone is used")
    return set.shape
end
-- A head with several parts (large deer: 15) has antlers in it, and they are no head (user, 27 Dec: aim is off there).
-- Only parts whose middle lies in the crit zone count, and of those only the big ones. Done once per mesh.
function UI.AIM.skull(s, place, cn, lc, r)
    s.done = true
    if #s.parts < 2 then return end
    local X, Y, Z, V, n, big, t = 0, 0, 0, 0, 0, nil, {}
    for i, p in ipairs(s.parts) do
        local x, y, z = place(p[1], p[2], p[3])
        local d = vlen(x - lc.X, y - lc.Y, z - lc.Z)
        t[#t + 1] = string.format("%.0f cm3 at %.0f cm", p[4], d)
        if d <= r then
            big = big or p[4]                                    -- sorted by size
            if p[4] >= big * 0.4 then X, Y, Z, V, n = X + p[1] * p[4], Y + p[2] * p[4], Z + p[3] * p[4], V + p[4], n + 1 end
        end
    end
    if V > 0 then s.x, s.y, s.z, s.rad = X / V, Y / V, Z / V, UI.AIM.ball(V) else s.none = true end
    log("head middle: %s skull = %d of %d parts (size and distance to the crit zone: %s)", cn, n, #s.parts, table.concat(t, ", "))
end
function UI.AIM.placer(mesh, bone)                               -- point in the space of a bone -> point in the world
    local l, k = mesh:GetSocketLocation(bone), mesh:K2_GetComponentScale()
    local f, q, u = axesOf(mesh:GetSocketRotation(bone))
    return function(px, py, pz)
        local a, b, c = px * k.X, py * k.Y, pz * k.Z
        return l.X + f[1] * a + q[1] * b + u[1] * c, l.Y + f[2] * a + q[2] * b + u[2] * c, l.Z + f[3] * a + q[3] * b + u[3] * c
    end
end
function UI.AIM.place(mesh, s)
    local ok, x, y, z = pcall(function() return UI.AIM.placer(mesh, s.f)(s.x, s.y, s.z) end)
    if ok and x and x == x then return x, y, z end
end
function UI.AIM.middle(mesh, set, cn, lc, r)
    local s = UI.AIM.shape(mesh, set, cn)
    if not s then return nil end
    local ok, x, y, z = pcall(function()
        if s.face then
            local h = mesh:GetSocketLocation(set.head.f)
            local X, Y, Z = 0, 0, 0
            for _, f in ipairs(s.face) do local l = mesh:GetSocketLocation(f); X, Y, Z = X + l.X, Y + l.Y, Z + l.Z end
            return (h.X + X / #s.face) / 2, (h.Y + Y / #s.face) / 2, (h.Z + Z / #s.face) / 2
        end
        local place = UI.AIM.placer(mesh, s.f)
        if not s.done and lc and r then UI.AIM.skull(s, place, cn, lc, r) end
        if s.none then return nil end
        return place(s.x, s.y, s.z)
    end)
    if ok and x and x == x then return x, y, z end
end
-- Middle of the body: the bone with the biggest hit shape, read once per mesh. Birds with long legs and necks (Moa) have the
-- actor's own point somewhere between them.
function UI.AIM.body(e)
    local mesh = UI.sub(e.actor, e.mesh or "Mesh")
    local set = mesh and ESP.boneSet(mesh)
    if not set then return nil end
    if set.body == nil then
        set.body = false
        local pa = UI.sub(mesh, "PhysicsAssetOverride") or UI.sub(mesh, "SkeletalMesh", "PhysicsAsset")
        local bn, big, V
        for _, b in ipairs(pa and toList(pa.SkeletalBodySetups) or {}) do
            local n
            if valid(b) then pcall(function() n = b.BoneName:ToString() end) end
            local q = n and UI.AIM.parts(b)[1]
            if q and (not V or q[4] > V) then bn, big, V = n, q, q[4] end
        end
        if big then
            set.body = { f = FName(bn), done = true, x = big[1], y = big[2], z = big[3] }
            log("body middle: %s = bone %s, about %.0f cm in radius", e.cn, bn, UI.AIM.ball(V))
        end
    end
    if set.body then return UI.AIM.place(mesh, set.body) end
end
-- A bullet leaves the barrel up to this many degrees beside the view; the host adds it, the aim can't take it out.
function UI.AIM.spread()
    local A, now = UI.AIM, UI.wall()
    if now >= (A.spreadAt or 0) then
        A.spreadAt, A.deg = now + 0.2, 0
        pcall(function()
            if not SHOT.ctl or not valid(SHOT.ctl) then return end
            local d = SHOT.ctl.FirearmData
            local v = UI.yes(getPawn().bIsAiming) and d.AimAccuracy or d.HipAccuracy
            A.deg = math.max(tonumber(v.X) or 0, tonumber(v.Y) or 0)
        end)
    end
    return A.deg or 0
end
-- Is the head too small for the spread at this distance? Below about one hit in four the body is the better target.
-- Animals whose head is somewhere else on the host. Moa (log 27 Dec): bullets 3 cm from the middle of the head at 12 m did nothing;
-- the host plays the animation at another moment, and a long neck moves the head far. Others are learned: two bullets
-- through the head without damage.
UI.AIM.SHY = { "Moa" }
function UI.AIM.shy(cn)
    local A = UI.AIM
    if A.learned and A.learned[cn] then return true end
    for _, n in ipairs(A.SHY) do if cn:find(n, 1, true) then return true end end
    return false
end
function UI.AIM.learn(p, hp)                                     -- p = finished shot, hp = health one second later
    local A = UI.AIM
    if not p.rad or not p.ray or not p.p or not p.hp then return end
    if not hp or hp < p.hp then if A.through then A.through[p.cn] = nil end; return end
    local x, y, z = p.p[1] - p.ray.x, p.p[2] - p.ray.y, p.p[3] - p.ray.z
    local t = x * p.ray.dx + y * p.ray.dy + z * p.ray.dz
    if vlen(p.ray.dx * t - x, p.ray.dy * t - y, p.ray.dz * t - z) > p.rad * 0.7 then return end
    A.through = A.through or {}
    A.through[p.cn] = (A.through[p.cn] or 0) + 1
    if A.through[p.cn] < 2 then return end
    A.learned = A.learned or {}
    A.learned[p.cn] = true
    log("aim: %s: two bullets through the head without damage, the host has the head elsewhere -> body until the next start", p.cn)
end
function UI.AIM.small(e, rad)
    if not S.aimAuto or not rad or rad <= 0 then return false end
    local R = (e.d or 0) * math.tan(math.rad(clamp(UI.AIM.spread(), 0, 20)))
    UI.AIM.onBody = UI.AIM.onBody or {}
    local was = UI.AIM.onBody[e.key]
    local now = rad < R * (was and 0.6 or 0.5)                   -- a bit of play, so it does not jump to and fro
    local elsewhere = UI.AIM.shy(e.cn)
    UI.AIM.onBody[e.key] = (now or elsewhere) and true or nil
    if elsewhere then return true end
    if now then logOnce("aimbody" .. e.cn, "aim: %s at %.0f m: head %.0f cm in radius, bullets spread %.0f cm -> body", e.cn, (e.d or 0) / 100, rad, R) end
    return now
end
function UI.AIM.point(e, part)
    local a = e.actor
    local free = part == nil                                     -- shots through walls ask for the head and get it
    part = part or S.aimPart
    if e.worm then                                               -- head, or the middle between ground and head
        local hx, hy, hz = ESP.wormHead(a, e)
        if hx and part >= 2 then return hx, hy, hz end
        local x, y, z = actorLoc(a)
        if hx and x then return (x + hx) * 0.5, (y + hy) * 0.5, (z + hz) * 0.5 end
        return x, y, z and z + e.lift
    end
    if part >= 2 then                                            -- 3 = "weak spot" of older settings files
        local c = UI.sub(a, ESP.weakNames(a, e.cn)[1] or "")
        local okc, lc = pcall(function() return c and c:K2_GetComponentLocation() end)
        if not (okc and lc and lc.X) then lc = nil end
        local mesh = UI.sub(a, e.mesh or "Mesh")
        local set = mesh and ESP.boneSet(mesh)
        if set and set.head == nil then
            set.head = false
            for _, b in ipairs(set.bones) do
                local n = b.name:lower()
                if n:find("head", 1, true) and (not set.head or #b.name < #set.head.name) then set.head = b end
            end
        end
        if set and set.head then
            local r
            if lc then pcall(function() r = tonumber(c:GetScaledSphereRadius()) end) end
            local mx, my, mz = UI.AIM.middle(mesh, set, e.cn, lc, r)
            if mx and lc then                                    -- stay inside the crit zone, else the hit does not count as a headshot
                local d = vlen(mx - lc.X, my - lc.Y, mz - lc.Z)
                logOnce("headmid" .. e.cn, "head middle: %s is %.0f cm from the middle of the crit zone (radius %s)", e.cn, d, r and string.format("%.0f", r) or "?")
                if r and r > 0 and d > r * 0.8 then
                    local q = r * 0.8 / d
                    mx, my, mz = lc.X + (mx - lc.X) * q, lc.Y + (my - lc.Y) * q, lc.Z + (mz - lc.Z) * q
                end
            end
            e.headRad = set.shape and set.shape.rad or nil
            if mx and free and set.shape and UI.AIM.small(e, set.shape.rad) then
                local bx, by, bz = UI.AIM.body(e)
                if bx then return bx, by, bz end
            end
            if mx then return mx, my, mz end
        end
        if lc then return lc.X, lc.Y, lc.Z end
        if set and set.head then
            local ok, l = pcall(function() return mesh:GetSocketLocation(set.head.f) end)
            if ok and l and l.X then return l.X, l.Y, l.Z end
        end
    end
    local bx, by, bz = UI.AIM.body(e)
    if bx then return bx, by, bz end
    return actorLoc(a)
end
function UI.AIM.ok(e) return e.npc and e.beast and not e.deep and e.kind == ESP.K.creature and e.actor and valid(e.actor) and not UI.dying(e.actor) end
function UI.AIM.pick(pawn, through)                               -- through: walls don't matter
    local c = {}
    for _, e in ipairs(ESP.npcs or {}) do
        if e.beast and e.kind == ESP.K.creature and e.d <= S.aimRange * 100 + 1000 and UI.AIM.ok(e) then
            local x, y, z = UI.AIM.point(e)
            if x then
                local dx, dy, dz = x - Cam.x, y - Cam.y, z - Cam.z
                local l = math.max(1, vlen(dx, dy, dz))
                local ang = math.deg(math.acos(clamp((dx * Cam.fx + dy * Cam.fy + dz * Cam.fz) / l, -1, 1)))
                if l <= S.aimRange * 100 and ang <= S.aimCone then
                    c[#c + 1] = { e = e, x = x, y = y, z = z, l = l, s = ang * (e.key == UI.AIM.key and 0.5 or 1) }
                end
            end
        end
    end
    table.sort(c, function(a, b) return a.s < b.s end)
    for i = 1, math.min(3, #c) do                                -- at most three traces per search
        local t = c[i]
        if through or not S.aimWalls then return t.e end
        local h = FC.trace(pawn, { X = Cam.x + Cam.fx * 60, Y = Cam.y + Cam.fy * 60, Z = Cam.z + Cam.fz * 60 }, { X = t.x, Y = t.y, Z = t.z })
        if not h or vlen(h.x - t.x, h.y - t.y, h.z - t.z) < 200 then return t.e end      -- nothing, or the creature itself
    end
end
function UI.AIM.tick(pc, pawn, now)
    local A = UI.AIM
    if S.aimPart == 3 then S.aimPart = 2 end                     -- "weak spot" of 0.3.x
    local dt = clamp(now - (A.last or now), 0, 0.1)
    A.last = now
    if A.proof and now >= A.proof.at then
        local p = A.proof
        A.proof = nil                                            -- first: a mistake in the log line must not stop the aim
        local hp = A.health(p.key)
        A.learn(p, hp)
        if p.log then log("aim shot: %s; %s; health %s -> %s", p.txt, A.miss(p.ray, p.p) .. ((p.n or 1) > 1 and " (best of " .. p.n .. " bullets)" or ""), tostring(p.hp), hp and tostring(hp) or "gone") end
    end
    if not (S.aimOn and BIND.on.aim) or FC.menuOpen or S.freecam then A.key = nil; return end
    if UI.yes(pc.bShowMouseCursor) then A.key = nil; return end   -- inventory, map
    if not Cam.update(pc) then return end
    if now >= A.next then
        A.next = now + 0.12
        local e = A.pick(pawn)
        if e and e.key ~= A.key then logOnce("aim" .. tostring(e.cn), "aim: %s at %.0f m", tostring(e.cn), e.d / 100) end
        A.key = e and e.key or nil
    end
    if not A.key then return end
    local e
    for _, n in ipairs(ESP.npcs or {}) do if n.key == A.key then e = n; break end end
    if not e or not A.ok(e) then A.key, A.next = nil, 0; return end
    local x, y, z = A.point(e)
    if not x then return end
    local d = SHOT.ctl and SHOT.name and SHOT.load()[SHOT.name]
    local flight, lag, vx, vy, vz = 0, 0, 0, 0, 0
    if SHOT.ctl then vx, vy, vz = A.speed(e, now) end            -- also without lead, for the log and the hint
    A.vel = vlen(vx, vy, vz)
    if A.leadWas ~= S.aimLead then A.leadWas = S.aimLead; log("aim: lead, drop and ping %s", S.aimLead and "on" or "OFF") end
    if not S.aimLead and A.vel > 300 and now >= (A.hintAt or 0) then
        A.hintAt = now + 60
        toast("Lead is OFF: shots land behind running animals (tab Combat)")
    end
    if S.aimLead and SHOT.ctl then                               -- flight time and drop (measured weapon), ping
        lag = A.lag(pawn, now)
        local sp = d and SHOT.force and SHOT.aimForce(d) * d.k or 0
        local mx, my, mz = A.ahead(x, y, vx, vy, vz, 0, lag)
        local px, py, pz, g = x + mx, y + my, z + mz, 0
        if sp > 300 then
            for _ = 1, 3 do
                flight = math.min(vlen(px - Cam.x, py - Cam.y, pz - Cam.z) / sp, 3)
                g = 490 * d.g * flight * flight
                mx, my, mz = A.ahead(x, y, vx, vy, vz, flight, lag)
                px, py, pz = x + mx, y + my, z + mz + g
            end
        end
        x, y, z = px, py, pz
    end
    local dx, dy, dz = x - Cam.x, y - Cam.y, z - Cam.z
    local flat = vlen(dx, dy, 0)
    if flat < 20 then return end
    local r = pc:GetControlRotation()
    local cp, cy = (r.Pitch + 180) % 360 - 180, r.Yaw
    local wp, wy = math.deg(math.atan(dz, flat)), math.deg(math.atan(dy, dx))
    -- the way of the animal itself is followed in full, only the rest is smoothed: else the aim stays behind a running
    -- one. Not the head or the lead: they jump when the animal is hit or stops, and the view would flick with them.
    local W, bx, by, bz = A.want, actorLoc(e.actor)
    if bx then
        bx, by, bz = bx - Cam.x, by - Cam.y, bz - Cam.z
        local bp, bw = math.deg(math.atan(bz, vlen(bx, by, 0))), math.deg(math.atan(by, bx))
        if W and W.key == A.key and now - W.t < 0.2 then
            local mp, my = bp - W.p, (bw - W.y + 180) % 360 - 180
            if math.abs(mp) < 6 and math.abs(my) < 6 then cp, cy = cp + mp, cy + my end
        end
        A.want = { key = A.key, t = now, p = bp, y = bw }
    end
    local ep = wp - cp
    local ey = (wy - cy + 180) % 360 - 180
    local k = 1 - (S.aimSmooth / 100) ^ (dt * 60)                 -- same speed at every frame rate
    A.goal, A.cn, A.rad = { x, y, z }, e.cn, e.headRad
    A.info = string.format("%s with %s at %.0f m, target %.1f m/s, flight %.3f s, ping %.0f ms, off by %.1f deg", tostring(e.cn), tostring(SHOT.name), vlen(dx, dy, dz) / 100,
        vlen(vx, vy, vz) / 100, flight, lag * 1000, vlen(ep, ey, 0) * (1 - k))
    pc:SetControlRotation({ Pitch = clamp(cp + ep * k, -89, 89), Yaw = cy + ey * k, Roll = 0 })
end

------------------------------------------------------------------------------
-- Waypoints: markers.txt (name|prospect|x|y|z). Each prospect has its own list.
------------------------------------------------------------------------------
local WP = { list = nil, file = modDir .. "markers.txt", key = nil, title = "?" }
function WP.world(pc, now)
    if WP.key and now < (WP.keyAt or 0) then return WP.key end
    WP.keyAt = now + 10
    local gs, id, nm = UI.gameState(pc), nil, nil
    if gs then
        pcall(function() id = toStr(gs.ReplicatedActiveProspect.ProspectID) end)
        pcall(function() nm = toStr(gs.ReplicatedActiveProspect.LobbyName) end)
        if not (nm and nm:find("%S")) then pcall(function() nm = toStr(gs.ReplicatedActiveProspect.ProspectDTKey) end) end
    end
    if not (id and id:find("%S")) then
        pcall(function() id = toStr(lib("/Script/Engine.Default__GameplayStatics"):GetCurrentLevelName(pc, true)) end)
    end
    id = (id or "world"):gsub("[|\n]", "")
    if id ~= WP.key then WP.key, WP.title = id, (nm and nm:find("%S")) and nm or id; log("prospect: %s (%s)", WP.title, id) end
    return WP.key
end
function WP.load()
    if WP.list then return WP.list end
    WP.list = {}
    local f = io.open(WP.file, "r")
    if f then
        for line in f:lines() do
            local n, p, x, y, z = line:match("^(.-)|(.-)|([%-%d%.e]+)|([%-%d%.e]+)|([%-%d%.e]+)%s*$")
            if n and tonumber(x) then WP.list[#WP.list + 1] = { name = n, world = p, x = tonumber(x), y = tonumber(y), z = tonumber(z) } end
        end
        f:close()
    end
    return WP.list
end
function WP.save()
    local f = io.open(WP.file, "w")
    if not f then toast("Could not write markers.txt"); return end
    for _, m in ipairs(WP.load()) do f:write(string.format("%s|%s|%.1f|%.1f|%.1f\n", m.name, m.world, m.x, m.y, m.z)) end
    f:close()
end
function WP.here()                       -- list positions of this prospect's waypoints
    local out = {}
    for i, m in ipairs(WP.load()) do if m.world == WP.key then out[#out + 1] = i end end
    return out
end
function WP.put(name, x, y, z)
    WP.load()
    WP.list[#WP.list + 1] = { name = name, world = WP.key or "world", x = x, y = y, z = z }
    WP.save()
end
function WP.add(name)
    local pc = getPC()
    local pawn = getPawn(pc)
    local x, y, z
    if pawn then
        if S.freecam and FC.loc then x, y, z = FC.loc.X, FC.loc.Y, FC.loc.Z else x, y, z = actorLoc(pawn) end
    end
    if not x then return end
    WP.world(pc, os.clock())
    name = (name or ""):gsub("[|\n]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then name = "Mark " .. (#WP.here() + 1) end
    WP.put(name:sub(1, 24), x, y, z)
    toast("Waypoint added: " .. name:sub(1, 24))
end
WP.DEATH = "Last death"
function WP.death(x, y, z)
    if not S.deathMark then return end
    local list = WP.load()
    for i = #list, 1, -1 do if list[i].name == WP.DEATH and list[i].world == WP.key then table.remove(list, i) end end
    WP.put(WP.DEATH, x, y, z)
    toast("Death spot marked")
end
function WP.delete(i)
    local m = table.remove(WP.load(), i)
    WP.save()
    if m then toast("Waypoint deleted: " .. m.name) end
end
function WP.go(i)
    local pawn = getPawn()
    local m = WP.load()[i]
    if pawn and m then FC.teleportTo(pawn, { X = m.x, Y = m.y, Z = m.z + 100 }, m.name) end
end
function WP.draw()
    local used = 0
    if S.marksOn and Cam.ok then
        for _, m in ipairs(WP.load()) do
            if used >= CFG.MARK_POOL then break end
            if m.world == WP.key then
                local sx, sy, dist = Cam.project(m.x, m.y, m.z)
                if sx and dist <= S.markRange then
                    used = used + 1
                    local col = m.name == WP.DEATH and { 1, 0.25, 0.2 } or { 1, 1, 1 }
                    setLabel(UI.marks[used], string.format("[%s]  %dm", m.name, math.floor(dist + 0.5)), col, sx, sy - 7)
                    setDot(UI.mdots[used], sx, sy, 9, col)
                end
            end
        end
    end
    for i = used + 1, #UI.marks do hideEl(UI.marks[i]); hideEl(UI.mdots[i]) end
end

------------------------------------------------------------------------------
-- Menu: ModernGUI v1 (see project doc claude/moderngui.md)
------------------------------------------------------------------------------
local TABS = {
    { id = "esp",      name = "Visuals",    title = "Creatures, ores, exotics, caves, players and items" },
    { id = "style",    name = "ESP Style",  title = "Labels, text and boxes" },
    { id = "combat",   name = "Combat",     title = "Head, aim, attack timer and prediction" },
    { id = "weapon",   name = "Weapons",    title = "Ammo, bullets, recoil, bow, shot path and durability" },
    { id = "info",     name = "Info",       title = "Stats, creature card, keys, crosshair and minimap" },
    { id = "player",   name = "Player",     title = "Survival, movement, reach and backpack" },
    { id = "items",    name = "Item spawn", title = "Give yourself items: search, amount and favourites" },
    { id = "boost",    name = "Bonuses",    title = "Currencies, and stat bonuses for your character (host / solo)" },
    { id = "nav",      name = "Navigation", title = "Freecam, teleport and waypoints" },
    { id = "world",    name = "World",      title = "Camera, light, view and time of day" },
    { id = "keys",     name = "Keybinds",   title = "Keys for features, SHOW = in the keybind panel" },
    { id = "settings", name = "Settings",   title = "Profiles, interface and reset" },
}
local M = { open = false, tab = 1, focus = 0, auth = false, keyQ = {}, anim = {}, dt = 0, openT = 0, closeT = nil,
            tabT = 0, profName = "", markName = "", itemName = "", confirm = nil, confirmT = 0 }
local LH = { LINE = 17, TOGGLE = 31, SLIDER = 48, SEGLABEL = 24, SEGROW = 32, BUTTON = 38, TEXT = 22, LEGEND = 22, CARD_HEAD = 42, CARD_PAD = 14 }
M.LH = LH

-- Theme: sRGB hex converted to linear (UMG colours are linear). Accent: cyan.
local T = {
    winBg = hx("#141518"), winEdge = hx("#2a2c31"), side = hx("#0e0f11"), card = hx("#1b1c20"),
    cardEdge = hx("#26282d"), ctrl = hx("#2b2d33"), ctrlHov = hx("#383b42"),
    green = hx("#3ec6e0"), greenDk = hx("#17525e"), greenBg = hx("#10292f"),
    text = hx("#eceef1"), dim = hx("#8c9098"), off = hx("#585c64"), knobOff = hx("#a3a7ae"),
    warn = hx("#f5d142"), red = hx("#f2555a"), field = hx("#111215"), white = { 1, 1, 1 },
}

function M.tween(key, target, speed)
    if not S.menuAnim then M.anim[key] = target; return target end
    local v = M.anim[key]
    if v == nil then v = target end
    v = v + (target - v) * (1 - math.exp(-(speed or 18) * M.dt))
    if math.abs(target - v) < 0.002 then v = target end
    M.anim[key] = v
    return v
end
function M.ease(t0, dur, now)
    if not S.menuAnim then return 1 end
    local t = clamp((now - t0) / dur, 0, 1)
    return 1 - (1 - t) ^ 3
end

------------------------------------------------------------------------------
-- Settings profiles
------------------------------------------------------------------------------
SET.SKIP = { itemFav = true, itemOk = true, itemKick = true, mineHitOk = true, mineKick = true, chopOk = true, chopKick = true, fxOk = true, fxKick = true, cfgRev = true, profiles = true, profile = true, freecam = true }

function SET.list()
    local out = {}
    for n in (S.profiles or ""):gmatch("[^|]+") do out[#out + 1] = n end
    return out
end
function SET.setList(list) S.profiles = table.concat(list, "|") end
function SET.path(name) return modDir .. "profile_" .. name .. ".txt" end
function SET.clean(name)
    name = (name or ""):gsub("[^%w _%-]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return name:sub(1, 24)
end
function SET.afterChange()
    ESP.restart()
    BIND.on, BIND.down = {}, {}
    M.anim = {}
    saveSoon()
end
function SET.save(name)
    name = SET.clean(name)
    if name == "" then toast("Type a profile name first"); return end
    if not saveSettings(SET.path(name), SET.SKIP) then toast("Could not write profile " .. name); return end
    local list, found = SET.list(), false
    for _, n in ipairs(list) do if n:lower() == name:lower() then found = true end end
    if not found then list[#list + 1] = name; SET.setList(list) end
    S.profile = name
    saveSoon()
    toast((found and "Profile updated: " or "Profile saved: ") .. name)
end
function SET.load(name)
    if not loadSettings(SET.path(name), SET.SKIP) then toast("Profile file missing: " .. name); return end
    S.profile = name
    SET.afterChange()
    toast("Profile loaded: " .. name)
end
function SET.delete(name)
    pcall(os.remove, SET.path(name))
    local list = {}
    for _, n in ipairs(SET.list()) do if n ~= name then list[#list + 1] = n end end
    SET.setList(list)
    if S.profile == name then S.profile = "" end
    saveSoon()
    toast("Profile deleted: " .. name)
end
function SET.reset()
    for k, v in pairs(SET.defaults) do
        if not SET.SKIP[k] and k:sub(1, 4) ~= "key_" and k:sub(1, 6) ~= "kmode_" and k:sub(1, 6) ~= "kshow_" then S[k] = v end
    end
    S.freecam, S.profile = false, ""
    SET.afterChange()
    toast("All settings reset to default (keybinds kept)")
end
function SET.confirm(id, now)
    if M.confirm == id and now - M.confirmT < 3 then M.confirm = nil; return true end
    M.confirm, M.confirmT = id, now
    return false
end
function SET.armed(id) return M.confirm == id and os.clock() - M.confirmT < 3 end

local Mouse = { x = -1, y = -1 }
M.scroll, M.scrollMax = 0, 0                                     -- a tab that is taller than the window, in pixels
function M.scrollTo(v) M.scroll = clamp(v, 0, M.scrollMax) end
local function inRect(x, y, rx, ry, rw, rh) return x >= rx and x <= rx + rw and y >= ry and y <= ry + rh end
local function hov(x, y, w, h) return not (G.clip and (Mouse.y < G.clip[1] or Mouse.y > G.clip[2])) and inRect(Mouse.x, Mouse.y, x, y, w, h) end

local toggleMenu, switchTab

------------------------------------------------------------------------------
-- Weapons: unlimited ammo, faster and stronger shots, shots through walls (UI.GUN).
-- Every firearm part of the held weapon has its own copy of the weapon data (FirearmData). Only plain fields of
-- that copy are changed: bUnlimitedAmmo, LaunchForce, DamageMultiplier. The host counts ammo, spawns the
-- projectile and calculates the damage, so all of it is for host / solo. Tried as a client with the ammo (user and log, 26 Dec):
-- your side shows a full magazine, the host still counts down, and after that the shots do no damage.
------------------------------------------------------------------------------
UI.GUN = { next = 0, SLOW = 10000, mem = {} }
function UI.GUN.parts(me)
    local it
    pcall(function() it = me:GetFocusedItemActor() end)
    if not valid(it) then return nil end
    local ok, arr = pcall(function() return it:K2_GetComponentsByClass(lib("/Script/Icarus.ActionableBehaviour")) end)
    local L = {}
    for _, c in ipairs(ok and toList(arr) or {}) do
        if valid(c) then
            local cn = className(c)
            local low = cn:lower()
            if low:find("behaviour_firearm") and not low:find("cosmetic") then
                L[#L + 1] = c
                if low:find("ammocontroller") then L.ammo = c elseif low:find("firecontroller") then L.fire = c
                elseif cn == "BP_ActionableBehaviour_Firearm_C" then L.ammo, L.fire, L.old = c, c, true end
            end
        end
    end
    if #L == 0 then return nil end
    return L, className(it), addr(it)
end
function UI.GUN.write(L, unl, force, dmg)                        -- nil = leave alone; returns the number of changes
    local n = 0
    for _, c in ipairs(L) do
        pcall(function()
            local d = c.FirearmData
            if unl ~= nil and UI.yes(d.bUnlimitedAmmo) ~= unl then d.bUnlimitedAmmo = unl; n = n + 1 end
            if force and tonumber(d.LaunchForce) ~= force then d.LaunchForce = force; n = n + 1 end
            if dmg and math.abs((tonumber(d.DamageMultiplier) or 0) - dmg) > 0.001 then d.DamageMultiplier = dmg; n = n + 1 end
        end)
    end
    return n
end
-- Recoil and spread: fields of the weapon data that become 0. Recoil moves your own view, so it also works as a
-- client; the host fires the bullet, so spread is for host / solo. Pellets of shotgun ammo have their own spread
-- (table of the ammo types), that one stays.
UI.GUN.ZERO = {
    recoil = { "RecoilAmount.X", "RecoilAmount.Y", "VisualData.VisualRecoil", "VisualData.FireShakeScale", "VisualData.FireShakeAimScale", "VisualData.FireShakeCrouchScale" },
    spread = { "HipAccuracy.X", "HipAccuracy.Y", "AimAccuracy.X", "AimAccuracy.Y", "VisualData.ChargeShakeAccuracyMultiplier" } }
function UI.GUN.field(d, path, v)                                -- read, or write when v is given
    local a, b = path:match("^(.-)%.(.+)$")
    local ok, x = pcall(function()
        local o = d[a]
        if v ~= nil then o[b] = v end
        return tonumber(o[b])
    end)
    return ok and x or nil
end
function UI.GUN.datas(L)                                         -- every copy of the weapon data, with the one for the shaking
    local out = {}
    for _, c in ipairs(L) do local ok, d = pcall(function() return c.FirearmData end); if ok and d then out[#out + 1] = d end end
    local cc = L.fire and UI.sub(L.fire, "CosmeticController")
    if cc then local ok, d = pcall(function() return cc.FirearmData end); if ok and d then out[#out + 1] = d end end
    return out
end
function UI.GUN.zero(L, A, kind, on)
    A.zero = A.zero or {}
    if not on and not A.zero[kind] then return end
    A.own = A.own or {}
    local ds = UI.GUN.datas(L)
    for _, path in ipairs(UI.GUN.ZERO[kind]) do
        for i, d in ipairs(ds) do
            local id = path .. i
            local x = UI.GUN.field(d, path)
            if x then
                if A.own[id] == nil then A.own[id] = x end
                local want = on and 0 or A.own[id]
                if math.abs(x - want) > 1e-6 then UI.GUN.field(d, path, want) end
            end
        end
    end
    if on and not A.zero[kind] then
        local t, left = {}, 0
        for _, path in ipairs(UI.GUN.ZERO[kind]) do
            t[#t + 1] = path:match("([^.]+%.?[XY]?)$") .. " " .. tostring(A.own[path .. 1])
            for _, d in ipairs(ds) do if (UI.GUN.field(d, path) or 0) ~= 0 then left = left + 1 end end
        end
        logOnce("zero" .. kind .. A.name, "weapon: no %s for %s, its own values: %s; %d copies, %d fields not changed", kind, A.name, table.concat(t, ", "), #ds, left)
    end
    A.zero[kind] = on or nil
end
-- the weapon in the hand gets its own values back (switched off, trainer reload). A weapon that was put away
-- while it was changed is in mem (address -> own values, no object) and gets them back when it is in the hand again.
function UI.GUN.restore(me)
    local U = UI.GUN
    local A = U.A
    U.A, U.T = nil, nil
    if not me then return end
    local L, name, key = U.parts(me)
    A = L and U.mem[key]
    if A and A.name == name then
        U.write(L, A.unl, A.force, A.dmg)
        U.zero(L, A, "recoil", false); U.zero(L, A, "spread", false)
        U.mem[key] = nil
        SHOT.known = nil
    end
end
function UI.GUN.tick(me, now)
    local U = UI.GUN
    local auth = hasAuth(me)
    local ammo = S.ammoOn and auth
    local boost = auth and (S.gunSpeed > 1 or S.gunDmg > 1 or S.wallShot)
    local recoil, spread = S.noRecoil, S.noSpread and auth
    U.auth = auth
    if not ammo and not boost and not recoil and not spread then
        if U.A or (next(U.mem) and now >= U.next) then U.next = now + 0.25; U.restore(me) end
        U.why = nil; return
    end
    if auth and S.wallShot then U.catch(me, now) end
    if now < U.next then return end
    U.next = now + 0.1
    local L, name, key = U.parts(me)
    U.why = not L and "Take a firearm or bow in your hand." or nil
    if not L then U.A, U.T = nil, nil; return end
    local A = U.A
    if not A or A.key ~= key then
        A = U.mem[key]
        if A and A.name ~= name then A = nil end                 -- another weapon at the same address
    end
    if A and U.A ~= A then A.n, A.t, A.see, A.check, A.seek, A.lf, A.now = nil, nil, nil, nil, nil, nil, nil; U.A = A end
    if not A then
        A = { key = key, name = name, tries = 0 }
        U.mem[key] = A
        pcall(function()
            local d = L[1].FirearmData
            A.unl, A.force, A.dmg, A.cap = UI.yes(d.bUnlimitedAmmo), tonumber(d.LaunchForce), tonumber(d.DamageMultiplier), tonumber(d.AmmoCapacity)
        end)
        U.A = A
        logOnce("gun" .. name .. tostring(auth), "weapon: %s, %d parts, force %s, damage x%s, magazine %s, %s", name, #L, tostring(A.force), tostring(A.dmg), tostring(A.cap), auth and "host" or "client")
    end
    local force, slow = A.force, false
    if force and auth then
        force = math.floor(force * S.gunSpeed + 0.5)
        U.T = S.wallShot and U.target(me) or nil
        -- a bullet crosses 28 m in one frame: with a target it starts slowly, so that it can be caught
        local d = SHOT.load()[name]
        if U.T and d and d.k * A.force > U.SLOW * 1.2 then force, slow = math.max(1, math.floor(U.SLOW / d.k)), true end
        U.unknown = S.wallShot and not d
    end
    if force ~= A.now then A.now = force; SHOT.known = nil end   -- the shot path starts again with the new force
    A.slow = slow
    U.write(L, ammo or A.unl, auth and force or nil, auth and A.dmg and A.dmg * math.max(1, S.gunDmg) or nil)
    U.zero(L, A, "recoil", recoil); U.zero(L, A, "spread", spread)
    if ammo then U.ammo(L, A, name, auth, now) end
end
-- does the switch work? If the magazine still shrinks, the host puts the round back
function UI.GUN.ammo(L, A, name, auth, now)
    local n, t
    pcall(function() n = tonumber(L.ammo.LocalCurrentAmmo) end)
    pcall(function() t = tonumber(L.old and L.fire.FireTime or L.fire.LastFireTime) end)
    if t and A.t and t ~= A.t then A.see = now + 0.5 end
    A.t = t or A.t
    if A.check and now >= A.check.at then
        if n and n >= A.check.n then A.tries = 0; logOnce("ammoFill" .. name, "ammo: %s refilled to %d", name, n) end
        A.check = nil
    end
    if n and A.n and n < A.n then
        logOnce("ammoDown" .. name .. tostring(auth) .. A.tries, "ammo: %s magazine %d -> %d although unlimited", name, A.n, n)
        A.see = nil
        if auth and not L.old and n >= 1 and A.tries < 3 then
            if A.check then return end
            local want = A.n
            local ok, err = pcall(function() L.ammo:SetCurrentAmmoCount(want) end)
            if not ok then log("ammo: refill failed: %s", tostring(err)); A.tries = 3
            else A.tries, A.check = A.tries + 1, { n = want, at = now + 0.4 }; return end
        end
    elseif A.see and now >= A.see then
        A.see = nil
        logOnce("ammoOk" .. name .. tostring(auth), "ammo: %s fired, magazine still %s", name, tostring(n))
    end
    A.n = n or A.n
end
-- the creature nearest to the crosshair, walls don't matter
function UI.GUN.target(me)
    if S.freecam or not Cam.ok then return nil end
    local e = UI.AIM.pick(me, true)
    return e and { key = e.key, name = e.name } or nil
end
-- a shot was fired: put the projectile right in front of the head and let it fly on from there. The hit, the
-- damage and the headshot are then the game's own.
function UI.GUN.catch(me, now)
    local U = UI.GUN
    local A, T = U.A, U.T
    if not A then return end
    local c = SHOT.weapon(me, now)
    if not c then return end
    local lf = className(c):lower():find("firecontroller") and tonumber(c.LastFireTime) or tonumber(c.FireTime)
    if lf and A.lf and lf ~= A.lf and T and not U.unknown then A.seek, A.seen, A.T = now + 0.5, {}, T end
    A.lf = lf or A.lf
    if U.proof and now >= U.proof.at then
        local p = U.proof
        U.proof = nil
        for _, e in ipairs(ESP.npcs or {}) do if e.key == p.key then
            local h
            if valid(e.actor) then pcall(function() h = tonumber(UI.sub(e.actor, "ActorState").Health) end) end
            log("wall shot: %s at %.0f m, health %s -> %s", p.name, p.d, tostring(p.hp), tostring(h))
        end end
    end
    if not A.seek then return end
    if now > A.seek then
        if not next(A.seen) then logOnce("wallMiss" .. tostring(SHOT.name), "wall shot: %s fired, projectile not found", tostring(SHOT.name)) end
        A.seek = nil; return
    end
    local e
    for _, n in ipairs(ESP.npcs or {}) do if n.key == A.T.key then e = n; break end end
    if not e or not UI.AIM.ok(e) then A.seek = nil; return end
    local mx, my, mz = actorLoc(me)
    local ax, ay = actorLoc(e.actor)
    local hx, hy, hz = UI.AIM.point(e, 2)
    if not mx or not ax or not hx then return end
    for _, p in ipairs(FindAllOf("IcarusProjectileComponent") or {}) do
        local k = valid(p) and addr(p)
        if k and not A.seen[k] then
            local ok, err = pcall(function()
                local v = p.Velocity
                local sp = vlen(v.X, v.Y, v.Z)
                if sp < 300 then return end
                local o = p:GetOwner()
                if not valid(o) then return end
                local x, y, z = actorLoc(o)
                if not x or vlen(x - mx, y - my, z - mz) > 2500 then return end
                local who, _, b = nil, nil, nil
                pcall(function() b = toList(o:K2_GetComponentsByClass(lib("/Script/Icarus.BallisticComponent")))[1]; who = UI.sub(b, "FiringPlayer") end)
                if who and addr(who) ~= addr(me) then return end      -- a friend's shot
                if not who and (v.X * Cam.fx + v.Y * Cam.fy + v.Z * Cam.fz) / sp < 0.9 then return end
                -- in front of the face: from the body to the head and 70 cm on, so no own body part is in between
                local fx, fy = hx - ax, hy - ay
                local fl = vlen(fx, fy, 0)
                if fl < 15 then fx, fy = mx - hx, my - hy; fl = math.max(1, vlen(fx, fy, 0)) end
                fx, fy = fx / fl, fy / fl
                local fast = math.max(sp, 6000)
                p.Velocity = { X = -fx * fast, Y = -fy * fast, Z = 0 }
                o:K2_SetActorLocation({ X = hx + fx * 70, Y = hy + fy * 70, Z = hz }, false, {}, true)
                A.seen[k] = true
                if not U.proof then
                    local hp
                    pcall(function() hp = tonumber(UI.sub(e.actor, "ActorState").Health) end)
                    U.proof = { key = e.key, name = e.name, d = vlen(hx - mx, hy - my, hz - mz) / 100, hp = hp, at = now + 0.6 }
                end
            end)
            if not ok then A.seen[k] = true; logOnce("wallErr", "wall shot: failed: %s", tostring(err)) end
        end
    end
end
function UI.GUN.text()
    local U = UI.GUN
    if not (S.ammoOn or S.gunSpeed > 1 or S.gunDmg > 1 or S.wallShot) then return "Everything is off." end
    if U.auth == false then return "Client: the host decides about ammo, speed and damage." end
    if U.why then return U.why end
    local t = U.A and U.A.n and "Magazine: " .. U.A.n .. ". " or ""
    if S.wallShot then t = t .. (U.unknown and "Fire this weapon once to measure it." or U.T and "Target: " .. U.T.name or "No creature near the crosshair.") end
    return t ~= "" and t or "Active."
end

------------------------------------------------------------------------------
-- Jammed gun as a client (user, 27 Dec): two bullets instead of one, then one round that can't be fired and no reload until
-- the gun is put away. Idea: your side counts the rounds itself (LocalCurrentAmmo) and is one off the host. The host's rounds
-- lie in an inventory linked to the gun (ItemDynamicData 13 = its number in InventoryContainerManager.Inventories); the
-- item's own GunCurrentMagSize is always 0 (log 27 Dec, 0.20.1). When both stay apart while nothing happens, your side
-- takes the host's number: a plain field, no game call. Only after both were seen equal at 3 different numbers.
-- Only numbers are kept.
------------------------------------------------------------------------------
UI.JAM = { next = 0, n = 0, base = {} }
function UI.JAM.dyn(item, what)                                  -- one number of an item, nil when it has none
    local v
    for _, d in ipairs(toList(item.ItemDynamicData)) do
        d = unwrap(d)
        if tonumber(d.PropertyType) == what then v = tonumber(d.Value) end
    end
    return v
end
function UI.JAM.rounds(me)                                       -- what lies in the gun, as the host sent it
    local id = UI.JAM.dyn(me:GetFocusedItemActor().ItemData, 13)
    local gs = UI.gameState(getPC())
    if not id or not gs or not UI.isA(gs, className(gs), "IcarusGameStateSurvival") then return nil, id end
    local mg = UI.sub(gs, "InventoryContainerManager")
    local list = mg and mg.Inventories
    local k = id + 1                                             -- the game counts from 0, Lua from 1 (log 27 Dec, 0.20.2)
    if not list or k < 1 or k > #list then return nil, id, list and #list end
    local inv = unwrap(list[k])
    if not valid(inv) then return nil, id, #list end
    local sum, what = 0, {}
    for i, s in ipairs(toList(inv.Slots.Slots)) do
        local n = UI.row(s.ItemData, "ItemStaticData")
        if n then
            local c = UI.JAM.dyn(s.ItemData, 7)
            what[#what + 1] = i .. ") " .. n .. " x" .. tostring(c)
            -- an attachment lies in there too and made it one round too many (log 27 Dec: 3 against 2, 16 against 15)
            if c and not n:find("Attachment", 1, true) then sum = sum + c end
        end
    end
    return sum, id, #list, table.concat(what, ", ")
end
function UI.JAM.read(me)
    local L, name, key = UI.GUN.parts(me)
    if not L or L.old or not L.ammo or not L.fire then return nil end
    local r = { name = name, key = key }
    r.own = tonumber(L.ammo.LocalCurrentAmmo)
    r.load, r.auto = UI.yes(L.ammo.Reloading), UI.yes(L.ammo.AwaitingAutoReload)
    r.want, r.fire, r.last = UI.yes(L.fire.WantsFire), UI.yes(L.fire.IsFiring), tonumber(L.fire.LastFireTime)
    local ok, a, b, c, e = pcall(UI.JAM.rounds, me)
    if ok then r.host, r.id, r.of, r.what = a, b, c, e; if a then r.host = a - (UI.JAM.base[key] or 0) end else r.err = tostring(a):gsub("%s+", " ") end
    logOnce("jamlink" .. name .. tostring(r.host ~= nil), "gun: %s, magazine is inventory %s of %s, rounds there %s, own side %s%s, slots: %s", name, tostring(r.id), tostring(r.of), tostring(r.host), tostring(r.own), r.err and ", " .. r.err or "", tostring(r.what))
    return r, L
end
function UI.JAM.say(r) return string.format("own side %s, host %s, reloading %s, waits for reload %s, trigger %s, firing %s", tostring(r.own), tostring(r.host), tostring(r.load), tostring(r.auto), tostring(r.want), tostring(r.fire)) end
function UI.JAM.log(...) local J = UI.JAM; J.n = J.n + 1; if J.n <= 60 then log(...) end end
function UI.JAM.tick(me, now)
    local J = UI.JAM
    if not S.gunSync or not me or hasAuth(me) then J.G = nil; return end
    if now < J.next then return end
    J.next = now + 0.2
    local r, L = J.read(me)
    local G = J.G
    if G and (not r or r.key ~= G.key) then                      -- put away: how it stood, putting it away is the user's way out
        if G.ok >= 3 and G.r.own ~= G.r.host or G.r.load or G.r.fire or G.stuck then J.log("gun: %s put away with %s", G.name, J.say(G.r)) end
        G = nil
    end
    if not r then J.G = nil; return end
    if not G then G = { key = r.key, name = r.name, r = r, at = now, same = {}, ok = 0 }; J.G = G end
    local p = G.r
    G.r = r
    if r.own ~= p.own or r.host ~= p.host or r.load ~= p.load or r.last ~= p.last or r.fire ~= p.fire then G.at, G.stuck = now, nil end
    if val("worldSpeed") ~= 1 then G.fast = now end
    if not r.own or not r.host then return end
    -- always the same distance while the number of rounds changes: something else lies in there, not a jam
    if G.ok < 3 and r.own ~= r.host and not r.load and now - G.at > 0.4 then
        local d = r.host - r.own
        if G.d ~= d then G.d, G.dn, G.ds = d, 0, {} end
        if not G.ds[r.own] then G.ds[r.own], G.dn = true, G.dn + 1 end
        if G.dn >= 3 then
            J.base[r.key] = (J.base[r.key] or 0) + d
            J.log("gun: %s, host always %+d, taken into account (slots: %s)", r.name, d, tostring(r.what))
            G.d, G.same, G.ok = nil, {}, 0
            return
        end
    end
    if r.own == r.host then
        if not G.same[r.own] then
            G.same[r.own], G.ok = true, G.ok + 1
            if G.ok == 3 then logOnce("jamok" .. r.name, "gun: %s, both sides count alike", r.name) end
        end
        if G.fix then J.log("gun: back in step at %d", r.own); G.fix = nil end
        G.a = r.own
        if (r.load or r.fire and not r.want) and now - G.at > 8 and not G.stuck then G.stuck = true; J.log("gun: %s hangs for 8 s with %s", r.name, J.say(r)) end
        return
    end
    if now - G.at < 1.2 or r.load or r.want or G.stuck then return end
    G.stuck = true                                               -- once per jam
    J.log("gun: %s out of step for 1.2 s: %s; since they last agreed (%s) own side %s, host %s; game speed changed %s", r.name, J.say(r), tostring(G.a), G.a and tostring(r.own - G.a) or "?", G.a and tostring(r.host - G.a) or "?",
        G.fast and string.format("%.0f s ago", now - G.fast) or "no")
    if G.ok >= 3 and r.host >= 0 and (G.fixes or 0) < 20 then
        G.fixes, G.fix = (G.fixes or 0) + 1, true
        pcall(function() L.ammo.LocalCurrentAmmo = math.floor(r.host) end)
    end
end
function UI.JAM.leave() UI.JAM.G, UI.JAM.base = nil, {} end                       -- world change, no game call
------------------------------------------------------------------------------
-- Durability: the game's own request Cheat_SetDurabilityOnFocusedItem(value) on the network proxy. It is made in
-- Blueprint like the teleport request that a server accepts from a client (0.4.0), and it only knows the item in
-- the hand. Never more than the item's own maximum.
------------------------------------------------------------------------------
UI.FIX = { next = 0 }
function UI.FIX.read(me)
    local it
    pcall(function() it = me:GetFocusedItemActor() end)
    if not valid(it) then return nil end
    local ok, arr = pcall(function() return it:K2_GetComponentsByClass(lib("/Script/Icarus.DurableComponent")) end)
    local c = toList(ok and arr or {})[1]
    if not valid(c) then return nil end
    local r = { key = addr(it), name = UI.pretty((UI.row(it.ItemData, "ItemStaticData") or className(it))) }
    pcall(function() r.comp = tonumber(c.Durability) end)
    pcall(function()                                             -- the value that is saved with the item
        for _, d in ipairs(toList(it.ItemData.ItemDynamicData)) do
            d = unwrap(d)
            if tonumber(d.PropertyType) == 6 then r.data = tonumber(d.Value) end
        end
    end)
    r.now = r.data or r.comp
    local F = UI.FIX
    if F.maxOf ~= r.key then
        F.maxOf, F.max = r.key, nil
        local out = {}
        local okM, err = pcall(function() c:GetDurableData(out) end)
        pcall(function() local o = out.Max_Durability ~= nil and out or unwrap(out[1]) or out; F.max = tonumber(o.Max_Durability) end)
        logOnce("fix" .. r.name, "durability: %s, item %s, part %s, maximum %s%s", r.name, tostring(r.data), tostring(r.comp), tostring(F.max), okM and "" or " " .. tostring(err))
    end
    r.max = F.max
    return r
end
function UI.FIX.tick(pc, me, now)
    local F = UI.FIX
    if not S.repairOn and not F.req and not F.job then F.I = nil; return end
    if now < F.next then return end
    F.next = now + 0.25
    if not hasAuth(me) then                                      -- 0.10.0 log, 26 Dec: a server ignores the request of a client
        if F.req then toast("Repair works only as host or solo") end
        F.I, F.job, F.req = nil, nil, nil
        return
    end
    local I = UI.FIX.read(me)
    if not I or not F.I or F.I.key ~= I.key then F.held, F.bad = now, 0 end
    F.I = I
    local J = F.job
    if J then
        if I and I.key == J.key and I.now and I.now >= J.want * 0.98 then
            F.job, F.bad = nil, 0
            logOnce("fixok" .. J.name, "repair: %s %d -> %d of %d after %.1f s", J.name, J.was, I.now, J.want, now - J.t)
            if J.byKey then toast(J.name .. " repaired") end
        elseif now > J.t + 2.5 then
            F.job = nil
            if I and I.key == J.key then
                F.bad = F.bad + 1
                logOnce("fixbad" .. J.name .. F.bad, "repair: %s NOT repaired, %d -> %s, wanted %d", J.name, J.was, tostring(I.now), J.want)
                if J.byKey then toast("Repair: the game did not change the durability") end
            end
        end
        return
    end
    local req = F.req
    F.req = nil
    if not I then if req then toast("Repair: take the item in your hand") end return end
    if not I.now or not I.max or I.max <= 0 then if req then toast("Repair: this item has no durability") end return end
    -- the server repairs what it sees in your hand: wait until the item has been there for a second
    if now - F.held < 1 then F.req = req; return end
    if I.now >= I.max or not (req or (S.repairOn and F.bad < 3 and I.now < I.max * S.repairAt / 100)) then
        if req then toast(I.name .. " is not damaged") end
        return
    end
    local px = UI.sub(pc, "BP_NetworkProxyComponent")
    if not px then return end
    local ok, err = pcall(function() px:Cheat_SetDurabilityOnFocusedItem(math.floor(I.max)) end)
    if not ok then
        log("repair: request failed: %s", tostring(err))
        S.repairOn = false; saveSoon(); toast("Repair: the game does not know the request, switched off"); return
    end
    F.job = { key = I.key, name = I.name, was = I.now, want = I.max, t = now, byKey = req }
end
function UI.FIX.leave()                                          -- world change, no game call
    local F = UI.FIX
    F.I, F.job, F.req, F.maxOf, F.next = nil, nil, nil, nil, 0
end
function UI.FIX.text()
    if not M.auth then return "Host or solo only: as client the server ignores the repair." end
    if not S.repairOn then return "Repairs the item in your hand for free. Other items: take them in your hand once." end
    local I = UI.FIX.I
    if not I or not I.now or not I.max then return "Nothing with durability in your hand." end
    return string.format("%s: %d of %d", I.name, I.now, I.max) .. ((UI.FIX.bad or 0) >= 3 and ". The game does not repair it." or "")
end

------------------------------------------------------------------------------
-- Currencies of the orbital exchange: a list in the player's own save, Profile.json. The game reads the
-- file again by itself, so it does not have to be closed (user, 26 Dec). Only files here, no game call.
------------------------------------------------------------------------------
UI.CUR = { MAX = 1000000, LIST = { { "Credits", "Ren" }, { "Exotic1", "Exotics" }, { "Exotic_Red", "Stabilized Exotics" }, { "Biomass", "Legendary Biomass" }, { "Exotic_Uranium", "Uranium Rods" } } }
function UI.CUR.slurp(p)
    local f = io.open(p, "rb")
    if not f then return nil end
    local s = f:read("a"); f:close()
    return s
end
function UI.CUR.put(p, s)
    local f = io.open(p, "wb")
    if not f then return false end
    local ok = f:write(s) ~= nil
    ok = f:close() and ok
    return ok and UI.CUR.slurp(p) == s
end
-- the list in the text: entries with the position of each number, and where the list ends. Anything unusual = nil
function UI.CUR.parse(s)
    if not s or not s:match("^\239?\187?\191?%s*{") or not s:match("}%s*$") then return nil, "not a profile" end
    local _, n = s:gsub('"MetaResources"', "")
    local a, b = s:find('"MetaResources"%s*:%s*%b[]')
    if n ~= 1 or not a then return nil, "currency list not found" end
    local p = s:find("[", a, true) + 1
    local L = { stop = b }
    while true do
        local _, e, row, at, num, after = s:find('^%s*{%s*"MetaRow"%s*:%s*"([%w_]+)"%s*,%s*"Count"%s*:%s*()(%-?%d+)()%s*}', p)
        if not e then break end
        L[#L + 1] = { row = row, n = math.tointeger(tonumber(num)), from = at, to = after - 1 }
        L.last, p = e, e + 1
        local _, c = s:find("^%s*,", p)
        if not c then break end
        L.comma, p = true, c + 1
        if not s:find("^%s*{", p) then return nil, "unknown form of the currency list" end
    end
    if not s:find("^%s*%]", p) then return nil, "unknown form of the currency list" end
    return L
end
function UI.CUR.count(L, row) for _, m in ipairs(L) do if m.row == row then return m.n, m end end return 0 end
function UI.CUR.with(s, row, n)
    local L, why = UI.CUR.parse(s)
    if not L then return nil, why end
    local _, m = UI.CUR.count(L, row)
    local out
    if m then out = s:sub(1, m.from - 1) .. string.format("%d", n) .. s:sub(m.to + 1)
    else
        local item = string.format('{ "MetaRow": "%s", "Count": %d }', row, n)
        if L.last then out = s:sub(1, L.last) .. ", " .. item .. s:sub(L.last + 1)
        else out = s:sub(1, L.stop - 1) .. " " .. item .. " " .. s:sub(L.stop) end
    end
    local N = UI.CUR.parse(out)
    if not N or UI.CUR.count(N, row) ~= n or #N ~= #L + (m and 0 or 1) then return nil, "check after the change failed" end
    return out
end
-- your Profile.json: path from the installer, else the Steam accounts of this PC, last used first
function UI.CUR.find()
    local C = UI.CUR
    local base = (os.getenv("LOCALAPPDATA") or "") .. "\\Icarus\\Saved\\"
    if C.sep then base = base:gsub("\\", C.sep) end
    local try = {}
    local p = C.slurp(modDir .. "profile_path.txt")
    p = p and p:match("^%s*(.-)%s*$")
    if p and p ~= "" then try[1] = { path = p, id = p:match("(%d+)[/\\][^/\\]*$") or "?" } end
    for _, root in ipairs({ modDir:match("^(.-[/\\])[Ss]team[Aa]pps[/\\]") or "", "C:\\Program Files (x86)\\Steam\\" }) do
        local v = root ~= "" and C.slurp(root .. "config" .. (C.sep or "\\") .. "loginusers.vdf") or ""
        for pass = 1, 2 do
            for id, blk in v:gmatch('"(%d+)"%s*(%b{})') do
                if (blk:lower():find('"mostrecent"%s*"1"') ~= nil) == (pass == 1) then
                    try[#try + 1] = { path = base .. "PlayerData" .. (C.sep or "\\") .. id .. (C.sep or "\\") .. "Profile.json", id = id }
                end
            end
        end
    end
    for _, t in ipairs(try) do
        if C.parse(C.slurp(t.path)) then C.path, C.id, C.base = t.path, t.id, base; log("currencies: profile of account ..%s found", t.id:sub(-4)); return true end
    end
    logOnce("curfind", "currencies: no Profile.json found (%d places tried)", #try)
    return false
end
function UI.CUR.read(now)                                        -- for the menu, every 2 s
    local C = UI.CUR
    if C.at and now - C.at < 2 then return C.L end
    C.at = now
    if not C.path and not C.find() then C.L, C.why = nil, "Profile.json not found. Run the installer, menu 9, once."; return nil end
    local L, why = C.parse(C.slurp(C.path))
    C.L, C.why = L, why
    return L
end
function UI.CUR.set(row, n)
    local C = UI.CUR
    local s = C.path and C.slurp(C.path)
    local out, why = C.with(s, row, n)
    if not out then toast("Currency not changed: " .. tostring(why)); return false end
    -- two copies outside PlayerData: the first state of the day and the last one
    local b = C.base .. "IcarusTrainer_" .. C.id .. "_"
    local day = b .. os.date("%Y-%m-%d") .. ".json"
    if not ((C.slurp(day) or C.put(day, s)) and C.put(b .. "last.json", s)) then toast("Currency not changed: no backup possible"); return false end
    if not C.put(C.path, out) then
        C.put(C.path, s)
        toast("Currency not changed: the file could not be written"); return false
    end
    C.at = nil
    C.check = { row = row, n = n, at = os.clock() + 6 }
    return true
end
function UI.CUR.add(amount)
    local C = UI.CUR
    local c = C.LIST[S.curSel] or C.LIST[1]
    C.at = nil
    local L = C.read(os.clock())
    if not L then toast("Currency not changed: " .. tostring(C.why)); return end
    local was = C.count(L, c[1])
    local n = math.min(was + amount, math.max(C.MAX, was))
    if n == was then toast(c[2] .. " is at the limit"); return end
    if C.set(c[1], n) then
        C.undo = { row = c[1], name = c[2], n = was }
        toast(string.format("%s: %d -> %d", c[2], was, n))
    end
end
function UI.CUR.back()
    local u = UI.CUR.undo
    if u and UI.CUR.set(u.row, u.n) then UI.CUR.undo = nil; toast(string.format("%s is back to %d", u.name, u.n)) end
end
function UI.CUR.tick(now)                                        -- did the game write its own number over it?
    local C = UI.CUR
    local k = C.check
    if not k or now < k.at then return end
    C.check = nil
    local L = C.parse(C.slurp(C.path))
    local n = L and C.count(L, k.row)
    log("currencies: %s in the file after 6 s: %s, written %d", k.row, tostring(n), k.n)
    if n ~= k.n then toast("The game changed this currency again, now " .. tostring(n)) end
end
function UI.CUR.card()
    local C = UI.CUR
    local L = C.read(os.clock())
    local opts = {}
    for i, c in ipairs(C.LIST) do opts[i] = { i, c[2] } end
    local c = C.LIST[S.curSel] or C.LIST[1]
    local items = { { t = "seg", k = "curSel", label = "Currency", cols = 2, opts = opts } }
    if not L then items[2] = { t = "text", text = C.why or "Profile.json not found." }
    else
        items[2] = { t = "text", text = string.format("You have %d %s.", C.count(L, c[1]), c[2]) }
        items[3] = { t = "seg", k = "curAdd", label = "Amount", cols = 4, opts = { { 100, "100" }, { 1000, "1,000" }, { 10000, "10,000" }, { 100000, "100,000" } } }
        items[4] = { t = "button", label = SET.armed("curadd") and "Sure?" or string.format("Add %d %s", S.curAdd, c[2]), style = "solid",
            fn = function() if SET.confirm("curadd", os.clock()) then C.add(S.curAdd) end end }
        if C.undo then items[5] = { t = "button", label = string.format("Undo: %s back to %d", C.undo.name, C.undo.n), fn = C.back } end
        items[#items + 1] = { t = "text", text = "Changes your own save file (a backup is made). Open the exchange again to see it." }
    end
    return { title = "ORBITAL EXCHANGE", items = items }
end

------------------------------------------------------------------------------
-- Info HUD: a stats panel (value, bar, time left) and a card for the creature you look at.
-- Time left is measured: how fast a value fell during the last minute.
------------------------------------------------------------------------------
local HUD = { V = nil, readAt = 0, tr = {}, pool = {} }
HUD.ROWS = {
    { id = "hp",  name = "Health",  cur = "Health",      max = "MaxHealth",  fn = "GetMaxHealth",  col = { 0.30, 0.85, 0.40 } },
    { id = "sta", name = "Stamina", cur = "Stamina",     max = "MaxStamina", fn = "GetMaxStamina", col = { 0.85, 0.75, 0.20 } },
    { id = "oxy", name = "Oxygen",  cur = "OxygenLevel", max = "MaxOxygen",  fn = "GetMaxOxygen",  col = { 0.10, 0.45, 0.95 }, eta = true },
    { id = "wat", name = "Water",   cur = "WaterLevel",  max = "MaxWater",   fn = "GetMaxWater",   col = { 0.10, 0.75, 0.85 }, eta = true },
    { id = "foo", name = "Food",    cur = "FoodLevel",   max = "MaxFood",    fn = "GetMaxFood",    col = { 0.95, 0.45, 0.10 }, eta = true },
}
function HUD.reset() HUD.V, HUD.tr, HUD.readAt, HUD.drag, HUD.dead, HUD.card, HUD.last = nil, {}, 0, nil, nil, nil, nil end

-- samples once a second; a rise (you ate, refilled) starts again. Seconds left, or nil.
function HUD.eta(id, v, now)
    local q = HUD.tr[id]
    if not q or v > q[#q][2] then q = { { now, v } }; HUD.tr[id] = q; return nil end
    if now - q[#q][1] >= 1 then
        q[#q + 1] = { now, v }
        while now - q[1][1] > 60 do table.remove(q, 1) end
    end
    local a = q[1]
    local dt, dv = now - a[1], a[2] - v
    if dt < 15 or dv <= 0 then return nil end
    return v / (dv / dt)
end
function HUD.time(s)
    if s >= 5400 then return string.format("%.1f h", s / 3600) end
    if s >= 90 then return string.format("%d min", math.floor(s / 60 + 0.5)) end
    return string.format("%d s", math.floor(s + 0.5))
end
function HUD.read(pc, pawn, now)
    if now < HUD.readAt then return end
    HUD.readAt = now + 0.25
    local st = UI.sub(pawn, "ActorState")
    if not st then HUD.V = nil; logOnce("nostate", "info: no ActorState on %s", className(pawn)); return end
    local V = {}
    for _, r in ipairs(HUD.ROWS) do
        local cur, max = tonumber(st[r.cur]), nil
        pcall(function() max = tonumber(st[r.fn](st)) end)
        if not max or max <= 0 then max = tonumber(st[r.max]) end
        if cur and max and max > 0 then
            V[r.id] = { cur = cur, max = max, p = clamp(cur / max, 0, 1), eta = r.eta and HUD.eta(r.id, cur, now) or nil }
        end
    end
    V.tin, V.tout = tonumber(st.InternalTemperature), tonumber(st.ModifiedExternalTemperature) or tonumber(st.ExternalTemperature)
    V.biome = UI.row(st, "CurrentBiome")
    local dead = tonumber(st.CurrentAliveState) == 1
    if dead and not HUD.dead then
        local x, y, z = actorLoc(pawn)
        if x then WP.death(x, y, z) end
    end
    HUD.dead = dead
    if now >= (HUD.clockAt or 0) then
        HUD.clockAt = now + 1
        HUD.clock = nil
        local t = VIS.tod(pc)
        if t then pcall(function()
            local h, m = tonumber(t:GetTimeOfDayHour()), tonumber(t:GetTimeOfDayMinutes())
            if h then HUD.clock = string.format("%02d:%02d", math.floor(h) % 24, math.floor(m or 0) % 60) end
        end) end
    end
    V.clock = HUD.clock
    if not HUD.logged then
        HUD.logged = true
        local p = {}
        for _, r in ipairs(HUD.ROWS) do local v = V[r.id]; p[#p + 1] = r.name .. " " .. (v and (v.cur .. "/" .. v.max) or "-") end
        log("info: %s, temperature in %s out %s, clock %s, biome %s", table.concat(p, ", "), tostring(V.tin), tostring(V.tout), tostring(V.clock), tostring(V.biome))
    end
    HUD.V = V
end

-- widgets in their own pools, reused in drawing order
function HUD.begin(id)
    UI.hud = UI.hud or {}
    local p = UI.hud[id]
    if not p then p = { r = {}, t = {} }; UI.hud[id] = p end
    p.ri, p.ti = 0, 0
    HUD.p = p
end
function HUD.rect(x, y, w, h, col, a)
    local p = HUD.p
    p.ri = p.ri + 1
    local e = p.r[p.ri]
    if not e then
        local img, slot = newImage("Hud", Z.hud)
        styleBrush(img)
        e = { widget = img, img = img, slot = slot, shown = false }
        p.r[p.ri] = e
    end
    if w < 0.5 then hideEl(e); return end
    local ck = col[1] .. "," .. col[2] .. "," .. col[3] .. "," .. a
    if e.ckey ~= ck then e.img:SetColorAndOpacity({ R = col[1], G = col[2], B = col[3], A = a }); e.ckey = ck end
    moveSlot(e, x, y, w, h)
    showEl(e)
end
function HUD.text(txt, x, y, col, size, ax, bold, maxW)
    if maxW then txt, size = UI.fit(txt, size, bold, maxW) end
    local p = HUD.p
    p.ti = p.ti + 1
    local e = p.t[p.ti]
    if not e then e = newLabel(size, 0.5, Z.hud + 1, true); p.t[p.ti] = e end
    local fk = size .. (bold and "b" or "")
    if e.fk ~= fk then setFontStyle(e.tb, size, bold); e.fk = fk end
    if e.ax ~= ax then pcall(function() e.slot:SetAlignment({ X = ax, Y = 0.5 }) end); e.ax = ax end
    setLabel(e, txt, col, x, y)
end
function HUD.finish()
    local p = HUD.p
    for i = p.ri + 1, #p.r do hideEl(p.r[i]) end
    for i = p.ti + 1, #p.t do hideEl(p.t[i]) end
end
function HUD.hide() for _, p in pairs(UI.hud or {}) do for _, e in ipairs(p.r) do pcall(hideEl, e) end; for _, e in ipairs(p.t) do pcall(hideEl, e) end end end

function HUD.place(id, w, h)
    local cw, ch = (Cam.w or 1920) / (Cam.scale or 1), (Cam.h or 1080) / (Cam.scale or 1)
    local x, y = S[id .. "X"], S[id .. "Y"]
    if x < 0 or y < 0 then
        if id == "info" then x, y = 24, ch * 0.32
        elseif id == "map" then x, y = cw - w - 24, 24
        elseif id == "keys" then                                 -- under the stats panel, wherever that is
            local b = HUD.box and HUD.box.info
            x, y = b and b[1] or 24, b and b[2] + b[4] + 14 or ch * 0.32
            if b and y + h > ch then x, y = b[1] + b[3] + 14, b[2] end
        else x, y = cw - w - 24, math.max(ch * 0.32, S.mapOn and S.mapX < 0 and S.mapSize + 60 or 0) end
    end
    x, y = clamp(x, 0, math.max(0, cw - w)), clamp(y, 0, math.max(0, ch - h))
    HUD.box = HUD.box or {}
    HUD.box[id] = { x, y, w, h }
    return x, y
end
function HUD.over(x, y, w, h)            -- mouse on a panel and not on the menu window above it
    return inRect(Mouse.x, Mouse.y, x, y, w, h) and not (G.shown and M.win and inRect(Mouse.x, Mouse.y, M.win[1], M.win[2], M.win[3], M.win[4]))
end
function HUD.frame(id, x, y, w, h, k)
    local hot = M.open and (HUD.drag and HUD.drag.id == id or (not HUD.drag and HUD.over(x, y, w, h)))
    local a = S.infoBg / 100
    local col, ea = hot and T.green or T.winEdge, hot and 1 or a
    HUD.rect(x, y, w, h, T.winBg, a)                             -- the frame is made of lines, so it does not darken the background
    HUD.rect(x - 1, y, 1, h, col, ea)
    HUD.rect(x + w, y, 1, h, col, ea)
    HUD.rect(x - 1, y + h, w + 2, 1, col, ea)
    HUD.rect(x - 1, y, w + 2, 2 * k, T.green, hot and 1 or math.min(1, a * 1.5))
end
function HUD.panel(pawn)
    HUD.begin("info")
    local V = HUD.V
    if S.infoOn and V then
        local fs = S.infoSize
        local k = fs / 12
        local rows = 0
        for _, r in ipairs(HUD.ROWS) do if V[r.id] then rows = rows + 1 end end
        local extra = {}
        if S.infoTemp and V.tin then extra[#extra + 1] = { "Body / outside", string.format("%.1f / %s C", V.tin / 100, V.tout and string.format("%.1f", V.tout / 100) or "?") } end
        if S.infoClock and V.clock then extra[#extra + 1] = { "Time", V.clock } end
        if S.infoBiome and V.biome then extra[#extra + 1] = { "Biome", UI.pretty(V.biome) } end
        if S.infoSpeed then extra[#extra + 1] = { "Speed", string.format("%.1f m/s", PM.speedNow(ESP.mount or pawn)) } end
        local w, rh, eh = 250 * k, 30 * k, 20 * k
        local h = 12 * k + rows * rh + #extra * eh + (#extra > 0 and 4 * k or 0)
        local x, y = HUD.place("info", w, h)
        HUD.frame("info", x, y, w, h, k)
        local cy = y + 8 * k
        for _, r in ipairs(HUD.ROWS) do
            local v = V[r.id]
            if v then
                local low = v.p < 0.2
                HUD.text(r.name, x + 12 * k, cy + 9 * k, low and T.red or T.text, fs, 0)
                if v.eta and v.eta < 36000 then HUD.text(HUD.time(v.eta), x + w * 0.62, cy + 9 * k, v.eta < 300 and T.red or T.dim, fs, 0.5) end
                HUD.text(string.format("%d%%", math.floor(v.p * 100 + 0.5)), x + w - 12 * k, cy + 9 * k, low and T.red or T.text, fs, 1, true)
                HUD.rect(x + 12 * k, cy + 20 * k, w - 24 * k, 4 * k, T.ctrl, 1)
                HUD.rect(x + 12 * k, cy + 20 * k, (w - 24 * k) * v.p, 4 * k, low and T.red or r.col, 1)
                cy = cy + rh
            end
        end
        cy = cy + 2 * k
        for _, e in ipairs(extra) do
            HUD.text(e[1], x + 12 * k, cy + 9 * k, T.dim, fs, 0)
            HUD.text(e[2], x + w - 12 * k, cy + 9 * k, T.text, fs, 1, false, w - 32 * k - UI.textW(e[1], fs))
            cy = cy + eh
        end
    elseif HUD.box then HUD.box.info = nil end
    HUD.finish()
end
-- Keybind panel: every feature that has a key, with its state. As tall as the list, smaller when the screen is too low.
function HUD.keyRows()
    local L = {}
    if S.keysMenu then L[1] = { "INSERT", "Menu", M.open } end
    for _, f in ipairs(BINDABLE) do
        if isBound(f.id) and S["kshow_" .. f.id] and not (f.host and not M.auth) then
            local on
            if f.kind == "bool" then on = S[f.id] and true or false
            elseif f.kind ~= "action" then on = BIND.on[f.id] and true or false end
            L[#L + 1] = { UI.keyLabel(S["key_" .. f.id]), f.name, on, f.kind == "held" or f.kind ~= "action" and S["kmode_" .. f.id] == 2 }
        end
    end
    return L
end
function HUD.keys()
    HUD.begin("keys")
    local L = S.keysOn and HUD.keyRows() or {}
    if #L > 0 then
        local ch = (Cam.h or 1080) / (Cam.scale or 1)
        local fs = math.max(6, math.min(S.keysSize, math.floor((ch - 20) / (#L * 20 + 14) * 12)))
        local k = fs / 12
        local kw, nw = 0, 0
        for _, r in ipairs(L) do
            r[2] = r[2] .. (r[4] and " (hold)" or "")
            kw, nw = math.max(kw, UI.textW(r[1], fs, true)), math.max(nw, UI.textW(r[2], fs))
        end
        local w, h = kw + nw + 62 * k, #L * 20 * k + 14 * k
        local x, y = HUD.place("keys", w, h)
        HUD.frame("keys", x, y, w, h, k)
        for i, r in ipairs(L) do
            local cy = y + 8 * k + (i - 0.5) * 20 * k
            HUD.rect(x + 8 * k, cy - 8 * k, kw + 12 * k, 16 * k, T.ctrl, 1)
            HUD.text(r[1], x + 14 * k + kw * 0.5, cy, r[3] and T.green or T.text, fs, 0.5, true)
            HUD.text(r[2], x + kw + 28 * k, cy, r[3] and T.text or T.dim, fs, 0)
            HUD.rect(x + w - 16 * k, cy - 3 * k, r[3] ~= nil and 6 * k or 0, 6 * k, r[3] and T.green or T.off, 1)      -- no dot: a key that does one thing
        end
    elseif HUD.box then HUD.box.keys = nil end
    HUD.finish()
end
-- Crosshair in the middle of the screen, laid out in whole screen pixels so that it stays sharp and even
HUD.CHCOL = { { 1, 1, 1 }, { 0, 1, 0.1 }, { 1, 0.02, 0.02 }, { 0, 0.9, 1 }, { 1, 0.85, 0 }, { 1, 0.05, 0.7 } }
function HUD.cross(pawn)
    HUD.begin("cross")
    local ads = false
    if S.chOn and S.chSights then pcall(function() ads = UI.yes(pawn.bIsAiming) end) end
    if S.chOn and not ads then
        local sc = Cam.scale or 1
        local function px(v) return math.floor(v * sc + 0.5) end
        local cx, cy = math.floor((Cam.w or 1920) / 2), math.floor((Cam.h or 1080) / 2)
        local t, len, gap = math.max(1, px(S.chThick)), math.max(1, px(S.chSize)), px(S.chGap)
        local x0, y0, R = cx - t // 2, cy - t // 2, {}
        if S.chStyle ~= 2 then
            R[1], R[2] = { x0 - gap - len, y0, len, t }, { x0 + t + gap, y0, len, t }
            R[3], R[4] = { x0, y0 - gap - len, t, len }, { x0, y0 + t + gap, t, len }
        end
        if S.chStyle ~= 1 then
            local d = S.chStyle == 2 and t * 2 or t
            R[#R + 1] = { cx - d // 2, cy - d // 2, d, d }
        end
        local a = S.chAlpha / 100
        if S.chEdge then for _, r in ipairs(R) do HUD.rect((r[1] - 1) / sc, (r[2] - 1) / sc, (r[3] + 2) / sc, (r[4] + 2) / sc, { 0, 0, 0 }, a * 0.75) end end
        for _, r in ipairs(R) do HUD.rect(r[1] / sc, r[2] / sc, r[3] / sc, r[4] / sc, HUD.CHCOL[S.chCol] or HUD.CHCOL[1], a) end
    end
    HUD.finish()
end
-- creature nearest to the crosshair inside S.cardAngle degrees, read directly 5 times a second
function HUD.aim(now)
    if now < (HUD.aimAt or 0) then return end
    HUD.aimAt = now + 0.2
    HUD.card = nil
    if not (S.cardOn and Cam.ok) then return end
    local best, ba = nil, math.cos(math.rad(S.cardAngle))
    for _, e in ipairs(ESP.npcs or {}) do
        local dx, dy, dz = e.x - Cam.x, e.y - Cam.y, e.z - Cam.z
        local l = vlen(dx, dy, dz)
        if l > 1 then
            local c = (dx * Cam.fx + dy * Cam.fy + dz * Cam.fz) / l
            if c > ba then best, ba = e, c end
        end
    end
    if not best or not best.actor or not valid(best.actor) or UI.dying(best.actor) then return end
    local st = UI.sub(best.actor, "ActorState")
    if not st or tonumber(st.CurrentAliveState) == 1 then return end
    local C = { name = best.name, tame = best.kind == ESP.K.tame, note = best.note }
    C.hp, C.max, C.lvl, C.armor = tonumber(st.Health), tonumber(st.MaxHealth), tonumber(st.Level), tonumber(st.Armor)
    if best.lift then C.lvl = best.lvl end
    local tg = UI.sub(best.actor, best.target or "CurrentTarget")
    if tg then
        if addr(tg) == ESP.me or addr(tg) == ESP.me2 then C.target, C.me = "YOU", true
        else C.target = prettyClass(className(tg)):gsub("^NPC ", ""):gsub(" Character", "") end
    end
    local x, y, z = actorLoc(best.actor)
    if x then C.d = vlen(x - Cam.x, y - Cam.y, z - Cam.z) / 100 end
    HUD.card = C
end
function HUD.creature()
    HUD.begin("card")
    local C = HUD.card
    if C then
        local fs = S.infoSize
        local k = fs / 12
        local lines = {}
        lines[#lines + 1] = { "Distance", string.format("%d m", math.floor((C.d or 0) + 0.5)) }
        if C.armor and C.armor > 0 then lines[#lines + 1] = { "Armor", tostring(C.armor) } end
        if C.target then lines[#lines + 1] = { "Target", C.target, C.me and T.red or T.text } end
        if C.note then lines[#lines + 1] = { "Taming", (C.note:gsub("^taming ", "")) } end
        local w, h = 250 * k, 58 * k + #lines * 20 * k
        local x, y = HUD.place("card", w, h)
        HUD.frame("card", x, y, w, h, k)
        HUD.text(C.name, x + 12 * k, y + 18 * k, C.me and T.red or (C.tame and { 0.3, 1, 0.42 } or T.text), fs + 2, 0, true, w - 24 * k - (C.lvl and C.lvl > 0 and UI.textW("Lv " .. C.lvl, fs) + 8 * k or 0))
        if C.lvl and C.lvl > 0 then HUD.text("Lv " .. C.lvl, x + w - 12 * k, y + 18 * k, T.dim, fs, 1) end
        if C.hp and C.max and C.max > 0 then
            local p = clamp(C.hp / C.max, 0, 1)
            HUD.rect(x + 12 * k, y + 32 * k, w - 24 * k, 14 * k, T.ctrl, 1)
            HUD.rect(x + 12 * k, y + 32 * k, (w - 24 * k) * p, 14 * k, C.tame and { 0.1, 0.5, 0.2 } or { 0.65, 0.08, 0.06 }, 1)
            HUD.text(string.format("%d / %d", C.hp, C.max), x + w * 0.5, y + 39 * k, T.white, fs - 1, 0.5, true)
        end
        for i, l in ipairs(lines) do
            local ly = y + 50 * k + (i - 0.5) * 20 * k
            HUD.text(l[1], x + 12 * k, ly, T.dim, fs, 0)
            HUD.text(l[2], x + w - 12 * k, ly, l[3] or T.text, fs, 1, false, w - 32 * k - UI.textW(l[1], fs))
        end
    elseif HUD.box then HUD.box.card = nil end
    HUD.finish()
end
-- Minimap: you in the middle, a dot for everything the ESP knows (ESP.map), waypoints, N at the edge.
-- North = -Y of the world, right = +X. Redrawn 15 times a second, at most 60 dots.
HUD.MAPDOTS = 60
function HUD.mapLive(e, now)                                     -- where a player or creature is now, 5 times a second; false = gone
    if not e.actor then return not e.gone end
    if now < (e.mapAt or 0) then return true end
    e.mapAt = now + 0.2
    if not valid(e.actor) or UI.dying(e.actor) then e.actor, e.gone = nil, true; return false end
    local x, y, z = actorLoc(e.actor)
    if x then e.x, e.y, e.z = x, y, z + (e.lift or 0) end
    return true
end
function HUD.map(pawn, now)
    HUD.begin("map")
    local x0, y0, z0 = nil, nil, nil
    if S.mapOn and Cam.ok then x0, y0, z0 = actorLoc(pawn) end
    if x0 then
        local px, py = x0, y0
        if S.freecam and Cam.x then x0, y0, z0 = Cam.x, Cam.y, Cam.z end
        local w, m = S.mapSize, 5
        local x, y = HUD.place("map", w, w)
        HUD.frame("map", x, y, w, w, 1)
        local cx, cy, R = x + w * 0.5, y + w * 0.5, w * 0.5 - m
        HUD.rect(cx - 0.5, y + 2, 1, w - 2, T.dim, 0.25)
        HUD.rect(x, cy - 0.5, w, 1, T.dim, 0.25)
        local l = math.sqrt(Cam.fx * Cam.fx + Cam.fy * Cam.fy)
        local vx, vy = 0, -1                                     -- direction you look at, on the ground
        if l > 0.01 then vx, vy = Cam.fx / l, Cam.fy / l end
        local ux, uy = 0, -1                                     -- direction that is up on the map
        if S.mapTurn then ux, uy = vx, vy end
        local k = R / (S.mapRange * 100)
        local function put(wx, wy, size, col, a, edge)
            local dx, dy = (wx - x0) * k, (wy - y0) * k
            local sx, sy = dy * ux - dx * uy, -(dx * ux + dy * uy)
            local far = math.max(math.abs(sx), math.abs(sy))
            if far > R then
                if not edge then return false end
                sx, sy = sx * R / far, sy * R / far
            end
            HUD.rect(cx + sx - size * 0.5, cy + sy - size * 0.5, size, size, col, a)
            return true
        end
        local n, plr = 0, {}
        for _, e in ipairs(ESP.map or {}) do
            if n >= HUD.MAPDOTS then break end
            local p = e.kind.id == "player"
            if not (e.npc or p) or HUD.mapLive(e, now) then
                if p then plr[#plr + 1] = e; n = n + 1
                elseif put(e.x, e.y, e.npc and 7 or 5, e.col, math.abs(e.z - z0) > 1000 and 0.45 or 1, e.hunts or e.always) then n = n + 1 end
            end
        end
        if S.mapMarks then for _, p in ipairs(WP.load()) do if p.world == WP.key then put(p.x, p.y, 8, T.green, 1, true) end end end
        for _, e in ipairs(plr) do                               -- players: big, with a dark edge, on top of the rest
            put(e.x, e.y, 15, T.winBg, 1, true)
            put(e.x, e.y, 12, e.col, math.abs(e.z - z0) > 1000 and 0.6 or 1, true)
        end
        if S.freecam then put(px, py, 7, T.white, 1, true) end
        local fx, fy = vy * ux - vx * uy, -(vx * ux + vy * uy)   -- your view: three small dots in front of you
        for i = 1, 3 do HUD.rect(cx + fx * i * 5 - 1, cy + fy * i * 5 - 1, 2, 2, T.white, 1) end
        HUD.rect(cx - 3, cy - 3, 6, 6, T.white, 1)
        local nx, ny = -ux, uy                                   -- north (0, -1) on the map
        local far = math.max(math.abs(nx), math.abs(ny))
        HUD.text("N", cx + nx / far * (R - 6), cy + ny / far * (R - 6), T.text, 11, 0.5, true)
        HUD.text(S.mapRange .. " m", x + 6, y + w - 10, T.dim, 10, 0)
    elseif HUD.box then HUD.box.map = nil end
    HUD.finish()
end
function HUD.tick(pc, pawn, now)
    local d = HUD.drag
    if d then
        if M.open then S[d.id .. "X"], S[d.id .. "Y"] = math.max(0, Mouse.x - d.dx), math.max(0, Mouse.y - d.dy) else HUD.drag = nil; saveSoon() end
    end
    if S.infoOn or S.deathMark then HUD.read(pc, pawn, now) end
    if UI.hidden then return end                                 -- a menu of the game is open
    HUD.aim(now)
    if now >= (HUD.mapAt or 0) or HUD.drag then
        HUD.mapAt = now + 0.066
        if S.mapOn and S.mapMarks then WP.world(pc, now) end
        UI.timed("map", HUD.map, pawn, now)
    end
    if now >= (HUD.drawAt or 0) or HUD.drag or M.open then
        HUD.drawAt = now + 0.1
        HUD.panel(pawn)
        HUD.creature()
        HUD.keys()
        HUD.cross(pawn)
    end
end
-- click while the menu is open: pick a panel up / put it down
function HUD.click()
    if HUD.drag then HUD.drag = nil; saveSoon(); return true end
    for id, b in pairs(HUD.box or {}) do
        if HUD.over(b[1], b[2], b[3], b[4]) then
            HUD.drag = { id = id, dx = Mouse.x - b[1], dy = Mouse.y - b[2] }
            return true
        end
    end
    return false
end
UI.hbClick = HUD.click

UI.hideHud = HUD.hide

local function gCell(x, y, w, h, sel, hv, k, edgeCol)
    gRect(x, y, w, h, sel and (edgeCol or T.green) or (hv and T.ctrlHov or T.cardEdge), 1, 2 * k)
    gRect(x + 1, y + 1, w - 2, h - 2, sel and T.greenBg or (hv and T.ctrl or T.field), 1, 2 * k)
end

------------------------------------------------------------------------------
-- Tab content
------------------------------------------------------------------------------
function M.fieldRow(value, placeholder, btn, fn, style)
    return { t = "draw", h = function() return 44 end, fn = function(x, y, w, k, fs)
        local fh, bw = 32 * k, (btn and 92 or 0) * k
        local fw = w - bw - (btn and 8 or 0) * k
        local v = value()
        local typing = v ~= ""
        gRect(x, y, fw, fh, typing and T.green or T.cardEdge, 1, 2 * k)
        gRect(x + 1, y + 1, fw - 2, fh - 2, T.field, 1, 2 * k)
        local caret = (math.floor(os.clock() * 2) % 2 == 0) and "_" or " "
        gText(typing and (v .. caret) or placeholder, x + 10 * k, y + fh * 0.5, typing and T.text or T.off, fs, nil, nil, nil, fw - 20 * k)
        if btn then M.drawButton({ id = "fr" .. btn, label = btn, style = style or "solid", fn = fn }, x + fw + 8 * k, y, bw, k, fs) end
    end }
end

function M.listRows(getRows, maxRows, empty)
    return { t = "draw", h = function() return math.max(1, math.min(maxRows, #getRows())) * 38 + 4 end,
             fn = function(x, y, w, k, fs)
        local rows = getRows()
        if #rows == 0 then gText(empty or "Nothing here", x, y + 16 * k, T.off, math.max(8, fs - 1), nil, nil, nil, w); return end
        local sfs = math.max(8, fs - 1)
        for i = 1, math.min(maxRows, #rows) do
            local r = rows[i]
            local ry, rh = y + (i - 1) * 38 * k, 32 * k
            gRect(x, ry, w, rh, r.active and T.greenBg or (hov(x, ry, w, rh) and T.ctrl or T.field), 1, 2 * k)
            if r.dot then gRect(x + 10 * k, ry + rh * 0.5 - 4 * k, 8 * k, 8 * k, r.dot, 1, 1 * k) end
            local bx = x + w - 6 * k
            for j = #(r.buttons or {}), 1, -1 do
                local b = r.buttons[j]
                local bw = (b.w or 64) * k
                bx = bx - bw
                M.drawButton({ id = "lr" .. i .. "_" .. j .. b.label, label = b.label, style = b.style, fn = b.fn, host = b.host },
                             bx, ry + (rh - (LH.BUTTON - 6) * k) * 0.5, bw, k, math.max(8, fs - 2))
                bx = bx - 6 * k
            end
            if r.right then gText(r.right, bx - 4 * k, ry + rh * 0.5, r.rcol or T.dim, sfs, 1, 0.5) end
            local lx = x + (r.dot and 26 or 12) * k
            gText(r.label, lx, ry + rh * 0.5, r.col or T.text, sfs, 0, 0.5, r.active, bx - lx - 6 * k - (r.right and UI.textW(r.right, sfs) + 8 * k or 0))
        end
    end }
end

------------------------------------------------------------------------------
-- Item spawner: OnServer_AddItem(item data) on the own player controller, the request that the Rada menu uses too
-- (decompiled with the user's permission, 26 Dec). The item data is the row of the game's own item table, handed over
-- unchanged as a whole. One request = one row; a server may ignore it or throw a client out, hence the test item first.
------------------------------------------------------------------------------
UI.ITM = { next = 0, top = 0, ver = 0, info = {}, paths = {} }
function UI.ITM.table(cls)                                       -- looked up by path each time, only the path is kept
    local P = UI.ITM.paths
    cls = cls or "ItemTemplateTable"
    local t
    if P[cls] then pcall(function() t = StaticFindObject(P[cls]) end)
    else
        pcall(function() t = FindFirstOf(cls) end)
        if t and valid(t) then pcall(function() P[cls] = toStr(t:GetFullName()):match("^%S+%s+(.+)$") end) end
    end
    return t and valid(t) and t or nil
end
-- UE4SS turns a missing name into a null pointer and the game crashes, pcall does not help (crash of 27 Dec, 0.18.0).
-- Never call FindRow anywhere else.
function UI.ITM.at(t, id)
    if t == nil or type(id) ~= "string" or id == "" then return nil end
    return t:FindRow(id)
end
function UI.ITM.tabs()                                           -- template -> static item -> name, picture, weight, stack
    local I = UI.ITM
    local a, b, c = I.table(), I.table("ItemsStaticTable"), I.table("ItemableTable")
    if a and b and c then return { a, b, c } end
    logOnce("itemtabs", "items: tables missing: static %s, itemable %s", tostring(b ~= nil), tostring(c ~= nil))
    return nil
end
function UI.ITM.row(id, t)                                       -- the row with name and picture; use it at once, never keep it
    local ok, row = pcall(function()
        local a = UI.ITM.at(t[1], id)
        local b = a and UI.row(a, "ItemStaticData")
        local d = b and UI.ITM.at(t[2], b)
        local n = d and UI.row(d, "Itemable")
        return n and UI.ITM.at(t[3], n)
    end)
    return ok and row or nil
end
-- Categories: those of the game's own field guide, with its names and order. Items it does not list are "Other".
-- If the game does not answer, they are sorted by what the item data says (weapon, armour, food ...).
UI.ITM.PARTS = { { "Weapons and ammo", "FirearmData", "RangedWeaponData", "AmmoType", "Ballistic" }, { "Armour", "Armour" }, { "Tools", "ToolDamage" },
    { "Food and medicine", "Consumable" }, { "Building", "Buildable" }, { "Deployables", "Deployable" }, { "Resources", "Resource" } }
function UI.ITM.sort1(it, t)                                     -- one item: it.guide = field guide row, it.part = by its data
    local I = UI.ITM
    local a = I.at(t[1], it.id)
    local st = a and UI.row(a, "ItemStaticData")
    if not st then return end
    local d = I.at(t[2], st)
    for _, p in ipairs(d and I.PARTS or {}) do
        for i = 2, #p do if not it.part and UI.row(d, p[i]) then it.part = p[1] end end
    end
    if I.guide == false then return end
    local lb = lib("/Script/Icarus.Default__FieldGuideFunctionLibrary")
    if not I.guide then log("items: asking the field guide for categories, first %s", it.id) end        -- last line if the game does not survive it
    local ok, c = pcall(function() local o = lb:GetCategoryForItem(a.ItemStaticData); return (o.RowName or o.Value):ToString() end)  -- row handle or row enum
    if not ok then I.guide = false; log("items: field guide not usable: %s", (tostring(c):gsub("%s*LUA Stack dump.*", ""):gsub("%s+", " "))); return end
    I.guide = true
    if c ~= "" and c ~= "None" then it.guide = c end
end
function UI.ITM.makeCats()                                       -- all items are read: buttons in the order of the game
    local I = UI.ITM
    local n, by, L = 0, {}, {}
    for _, it in ipairs(I.list) do if it.guide then n = n + 1 end end
    local useGuide = n >= #I.list * 0.1
    local tab = useGuide and I.table("FieldGuideCategoriesTable")
    for _, it in ipairs(I.list) do
        local id = useGuide and it.guide or not useGuide and it.part or "Other"
        it.cat = id
        local c = by[id]
        if not c then
            c = { id = id, name = UI.pretty(id), n = 0, ord = id == "Other" and 1e9 or 1e6 }
            if useGuide and id ~= "Other" and tab then
                pcall(function()
                    local row = I.at(tab, id)
                    c.ord = tonumber(row.DisplayOrder) or c.ord
                    local s = row.DisplayName:ToString()
                    if type(s) == "string" and s ~= "" then c.name = s end
                end)
            elseif not useGuide then for i, p in ipairs(I.PARTS) do if p[1] == id then c.ord = i end end end
            by[id] = c; L[#L + 1] = c
        end
        c.n = c.n + 1
    end
    table.sort(L, function(a, b) if a.ord ~= b.ord then return a.ord < b.ord end return a.name < b.name end)
    I.cats = L
    local out = {}
    for _, c in ipairs(L) do out[#out + 1] = c.name .. " " .. c.n end
    log("items: categories from %s: %s", useGuide and "the field guide" or "the item data", table.concat(out, ", "))
end
function UI.ITM.names()                                          -- the names the game shows, 25 items per frame, once per start
    local I = UI.ITM
    if not I.list or I.named then return end
    local t = I.tabs()
    if not t then I.named = true; return end
    I.nameAt = I.nameAt or 0
    local t0 = os.clock()
    for _ = 1, 25 do
        if os.clock() - t0 > 0.004 then break end                -- not longer than 4 ms per frame
        I.nameAt = I.nameAt + 1
        local it = I.list[I.nameAt]
        if not it then break end
        local okC, errC = pcall(I.sort1, it, t)
        if not okC then logOnce("itemsort", "items: %s not sorted: %s", it.id, tostring(errC)) end
        local row = I.row(it.id, t)
        if row then
            local ok, n = pcall(function() return row.DisplayName:ToString() end)
            if ok and type(n) == "string" and n ~= "" then it.name = n; it.low = n:lower() .. " " .. it.low; I.has[it.id] = n; I.nNames = (I.nNames or 0) + 1 end
            pcall(function() it.weight = tonumber(row.Weight) end)
            pcall(function() it.stack = tonumber(row.MaxStack) end)
        end
    end
    if I.nameAt < #I.list then return end
    I.named = true
    I.makeCats()
    table.sort(I.list, function(a, b) if a.low ~= b.low then return a.low < b.low end return a.id < b.id end)
    I.ver = I.ver + 1
    log("items: %d of %d with the game's own name", I.nNames or 0, #I.list)
end
function UI.ITM.icon(id)                                         -- hands the picture's address from the row to the widget
    return function(img)
        local I = UI.ITM
        local t = I.tabs()
        local row = t and I.row(id, t)
        if not row then return false end
        img:SetBrushFromSoftTexture(row.Icon, false)
        return true
    end
end
function UI.ITM.load()                                           -- all row names, once per start
    local I = UI.ITM
    if I.list then return true end
    local t = I.table()
    if not t then return false end
    local ok, names = pcall(function() return t:GetRowNames() end)
    if not ok or type(names) ~= "table" or #names == 0 then
        logOnce("itemlist", "items: list not readable: %s", tostring(names))
        return false
    end
    I.list, I.has = {}, {}
    for _, n in ipairs(names) do
        n = tostring(n)
        if n ~= "None" and n ~= "" then
            local p = UI.pretty(n)
            local it = { id = n, name = p, low = p:lower() .. " " .. n:lower() }
            I.list[#I.list + 1], I.info[n] = it, it
            I.has[n] = p
        end
    end
    table.sort(I.list, function(a, b) return a.low < b.low end)
    I.ver = I.ver + 1
    log("items: %d names read", #I.list)
    return true
end
function UI.ITM.find()                                           -- every word has to be in the name or id; names that start with it first
    local I = UI.ITM
    local q = M.itemName:lower():gsub("%s+$", "")
    local key = q .. "|" .. I.ver .. "|" .. (I.onlyFav and S.itemFav or "-") .. "|" .. (I.cat or "")
    if I.key == key and I.res then return I.res end
    if I.q ~= q or I.favWas ~= I.onlyFav or I.catWas ~= I.cat then I.top = 0 end
    I.key, I.q, I.favWas, I.catWas = key, q, I.onlyFav, I.cat
    local first, rest, words = {}, {}, {}
    for w in q:gmatch("%S+") do words[#words + 1] = w end
    for _, it in ipairs(I.list or {}) do
        local hit = (not I.cat or it.cat == I.cat) and (not I.onlyFav or I.isFav(it.id))
        for _, w in ipairs(words) do if hit and not it.low:find(w, 1, true) then hit = false end end
        if hit then local t = it.low:sub(1, #q) == q and first or rest; t[#t + 1] = it end
    end
    for _, it in ipairs(rest) do first[#first + 1] = it end
    I.res = first
    return first
end
function UI.ITM.favs()
    local L = {}
    for n in (S.itemFav or ""):gmatch("[^|]+") do L[#L + 1] = n end
    return L
end
function UI.ITM.isFav(id) return ("|" .. (S.itemFav or "") .. "|"):find("|" .. id .. "|", 1, true) ~= nil end
function UI.ITM.fav(id)
    local L, on = {}, not UI.ITM.isFav(id)
    for _, n in ipairs(UI.ITM.favs()) do if n ~= id then L[#L + 1] = n end end
    if on then
        if #L >= 60 then toast("Favourites are full (60)"); return end
        L[#L + 1] = id
    end
    S.itemFav = table.concat(L, "|")
    saveSoon()
end
function UI.ITM.give(id)
    local I = UI.ITM
    if I.job then toast("Wait until the last item is done, or press Stop"); return end
    if S.itemKick and not S.itemOk and not M.auth and not SET.confirm("item:" .. id, os.clock()) then
        toast("The server closed the connection last time. Click again to try it anyway"); return
    end
    I.job = { id = id, name = I.has and I.has[id] or UI.pretty(id), n = S.itemN, sent = 0 }
end
function UI.ITM.done(msg) UI.ITM.job = nil; UI.ITM.last = msg; toast(msg) end
function UI.ITM.tick(pc, me, now)
    local I = UI.ITM
    local open = M.open and TABS[M.tab].id == "items"
    if open then I.names() end
    if M.open and (open or M.scrollMax > 0) then
        for d, k in pairs({ [-1] = "MouseScrollUp", [1] = "MouseScrollDown" }) do
            local ok, on = pcall(function() return pc:WasInputKeyJustPressed({ KeyName = FName(k) }) end)
            if ok and on == true then
                if open then I.scroll(d) else M.scrollTo(M.scroll + d * 60 * S.menuSize / 13) end
                logOnce("itemwheel", "items: the mouse wheel reaches the menu")
            end
        end
    end
    if not open and not I.job then return end
    if now < I.next then return end
    I.next = now + 0.1
    if not I.list then
        if not I.load() then
            I.next = now + 2
            if I.job then I.done("Item list not found") end
            return
        end
    end
    local J = I.job
    if not J then return end
    local auth = hasAuth(me)
    I.auth = auth
    local w = PM.mineWeight(me)
    if J.w and w > J.w and not J.seen then
        J.seen = true
        logOnce("itemok" .. J.id .. tostring(auth), "items: %s arrived as %s, bags %d -> %d g after %.1f s", J.id, auth and "host" or "client", J.w, w, now - J.t)
    end
    if J.sent > 0 and not auth and not S.itemOk then             -- first item on a server: are we still here after 10 s?
        if now - I.sent < 10 then return end
        if J.seen then S.itemOk, S.itemKick = true, false; saveSoon(); log("items as client: still connected 10 s after the first item") end
    end
    if J.sent > 0 and not J.seen and (J.sent >= J.n or not auth and (J.sent >= 5 or not S.itemOk)) then
        if now - I.sent < 2.5 then return end
        log("items: %s, %d requests as %s, no weight gained (%d g)", J.id, J.sent, auth and "host" or "client", w)
        I.done(string.format("%s: %d sent, your bags did not get heavier", J.name, J.sent)); return
    end
    if J.sent >= J.n then I.done(string.format("%s: %d sent", J.name, J.sent)); return end
    local t = I.table()
    local row, err = nil, "table is gone"
    if t then local ok, r = pcall(function() return UI.ITM.at(t, J.id) end); if ok then row = r else err = r end end
    if not row then log("items: row %s not readable: %s", J.id, tostring(err)); I.done(J.name .. ": item data not found"); return end
    if not J.w then J.w, J.t = w, now end
    local ok, e = pcall(function() pc:OnServer_AddItem(row) end)
    if not ok then
        log("items: request failed: %s", (tostring(e):gsub("%s*LUA Stack dump.*", ""):gsub("%s+", " ")))
        I.done("The item could not be sent (see the log)"); return
    end
    J.sent, I.sent = J.sent + 1, now
    I.next = now + 0.25
end
------------------------------------------------------------------------------
-- Effects (food, tonics, wounds, sickness ...): UModifierStateComponent on the character, one per effect; type, name and merge
-- rule in ModifierStatesTable. The host owns the clock. Host: the time left is written back. Client: the game's own request
-- Proxy_AddModifier / Proxy_RemoveModifier on the network proxy (a Blueprint function like the teleport request).
-- Only names and numbers are kept, never a component.
------------------------------------------------------------------------------
UI.FX = { next = 0, info = {}, mem = {}, off = {}, tries = {}, list = {} }
UI.FX.BAD = { [1] = true, [5] = true }                           -- Debuff, Radiation. Biome and auras come from where you stand
function UI.FX.row(rn)                                           -- { type, name, merge, visible }, once per effect
    local F = UI.FX
    if F.info[rn] then return F.info[rn] end
    local row = UI.ITM.at(UI.ITM.table("ModifierStatesTable"), rn)
    if not row then return nil end
    local i = { name = UI.pretty(rn) }
    pcall(function() i.type, i.merge, i.vis = tonumber(row.Type), tonumber(row.MergeType), UI.yes(row.VisibleToPlayer) end)
    pcall(function() local n = row.ModifierName:ToString(); if type(n) == "string" and n:find("%S") then i.name = n end end)
    F.info[rn] = i
    log("effects: %s = %s, type %s, merge %s, visible %s", rn, i.name, tostring(i.type), tostring(i.merge), tostring(i.vis))
    return i
end
function UI.FX.read(me)                                          -- what is on you now
    local L = {}
    local ok, arr = pcall(function() return me:K2_GetComponentsByClass(lib("/Script/Icarus.ModifierStateComponent")) end)
    for _, c in ipairs(ok and toList(arr) or {}) do
        if valid(c) then
            local rn = UI.row(c, "DataRowHandleNew")
            local i = rn and UI.FX.row(rn)
            if i then
                local e = { c = c, rn = rn, i = i, left = tonumber(c.RemainingTime) or 0, life = tonumber(c.ModifierLifetime) or 0, now = tonumber(c.CachedFinalEffectiveness) or 0 }
                pcall(function() e.dt = c.DataRowHandleNew.DataTableName:ToString() end)
                pcall(function() e.ptr = c.DataRowHandleNew.DataTablePtr end)      -- UE4SS hands out its own copy (table index), not the component's memory
                L[#L + 1] = e
            end
        end
    end
    return L
end
function UI.FX.ask(fn, what, now)
    local F = UI.FX
    local px = UI.sub(getPC(), "BP_NetworkProxyComponent")
    if not px then return false end
    F.first, F.sent = F.first or now, now
    local ok, err = pcall(fn, px)
    if not ok then logOnce("fxerr" .. what, "effects: %s failed: %s", what, (tostring(err):gsub("%s+", " "))) end
    return ok
end
function UI.FX.remove(me, e, now)
    local F, k = UI.FX, "r" .. e.rn
    local t = F.tries[k] or { n = 0 }
    F.tries[k] = t
    if now < (t.at or 0) then return end
    if t.n >= 3 then t.n, t.at = 0, now + 60; log("effects: %s comes back or stays, tried again in 60 s", e.rn); return end
    t.n, t.at = t.n + 1, now + 3
    F.ask(function(px) px:Proxy_RemoveModifier(me, e.c.DataRowHandleNew) end, "remove", now)
    logOnce("fxrem" .. e.rn, "effects: asked to remove %s (%s), %.0f s left", e.rn, e.i.name, e.left)
end
function UI.FX.renew(me, m, now, e)                              -- e = the running effect, nil when it has just ended
    -- strength in percent. The value the effect was started with reads 0 on a client, and 0 gives an effect of 0 % (log 27 Dec),
    -- so 100 is sent; what the effect shows afterwards is compared with the first one (UI.FX.tick).
    local F = UI.FX
    m.n, m.at, m.was = (m.n or 0) + 1, now + 4, m.left
    logOnce("fxadd" .. m.rn .. tostring(e ~= nil), "effects: asking to renew %s (%s), %.0f s left, full time %.0f s, strength %d, merge %s", m.rn, m.i.name, m.left, m.life, m.eff, tostring(m.i.merge))
    -- never put the component's own handle in here: a struct inside a table crashes UE4SS (27 Dec, 0.19.0), so it is built from its fields
    local h = { DataTablePtr = m.ptr, RowName = FName(m.rn), DataTableName = FName(m.dt) }
    -- merge 1 (longest duration) ignores a second one of the same length, so the old one goes first, in the same moment
    if e and m.i.merge == 1 then F.ask(function(px) px:Proxy_RemoveModifier(me, e.c.DataRowHandleNew) end, "make room", now) end
    F.ask(function(px) px:Proxy_AddModifier(me, { Modifier = h, ModifierLifetime = m.life, ModifierEffectiveness = m.eff }) end, "renew", now)
end
function UI.FX.tick(pc, me, now)
    local F = UI.FX
    if not S.fxKeep then F.mem = {} end
    if not (S.fxKeep or S.fxClean or F.once or M.open and TABS[M.tab].id == "player") then return end
    if now < F.next or not me or UI.dying(me) then return end
    F.next = now + 1
    F.auth = hasAuth(me)
    if not F.auth and F.first and not S.fxOk and now - F.first > 15 then
        S.fxOk, S.fxKick = true, false
        saveSoon(); log("effects as client: still connected 15 s after the first request")
    end
    local L, seen = F.read(me), {}
    F.list = {}
    logOnce("fxcount" .. tostring(#L > 0), "effects: %d on the character (%s)", #L, F.auth and "host" or "client")
    for _, e in ipairs(L) do
        F.list[#F.list + 1] = { name = e.i.name, left = e.left, type = e.i.type }
        if e.i.vis and F.BAD[e.i.type] and (S.fxClean or F.once) then F.remove(me, e, now)
        elseif e.i.vis and e.i.type == 0 and S.fxKeep and e.dt and e.life >= 60 and e.left > 0 and not e.rn:find("^Wet") then
            local m = F.mem[e.rn]
            if not m or not seen[e.rn] and e.left > m.left + 5 and not m.at then m = { rn = e.rn, i = e.i, life = math.min(e.life, 36000), eff = 100, want = e.now > 0 and e.now or nil, dt = e.dt, ptr = e.ptr }; F.mem[e.rn] = m end
            if F.auth then                                       -- host: the clock itself
                m.top = math.max(m.top or 0, e.left)
                if e.left < m.top - 0.5 then
                    pcall(function() e.c.RemainingTime = m.top end)
                    logOnce("fxhost" .. e.rn, "effects: %s held at %.0f s", e.rn, m.top)
                end
            end
            if not seen[e.rn] or e.left > m.left then m.left, m.e = e.left, e end
            m.want = m.want or (m.n == nil and e.now > 0 and e.now or nil)
            seen[e.rn] = true
        end
    end
    F.once = nil
    for rn, m in pairs(F.mem) do
        local e = m.e
        m.e = nil                                                -- never keep the component
        if m.at and seen[rn] and m.left > m.was + 5 then         -- renewed
            logOnce("fxgot" .. rn, "effects: %s renewed, %.0f s left", rn, m.left)
            m.n, m.at, m.look = 0, nil, now + 3
        end
        if m.look and e and now >= m.look then                   -- as strong as before? the server may add bonuses of its own
            m.look = nil
            if F.auth then logOnce("fxstrong" .. rn .. e.now, "effects: %s is at %d %%, before %s %%", rn, e.now, tostring(m.want)) end  -- a client always reads 0
            if m.want and e.now > 0 and math.abs(e.now - m.want) > 1 then m.eff = clamp(math.floor(m.eff * m.want / e.now + 0.5), 1, 1000) end
        end
        if not F.auth and not (m.at and now < m.at) then
            -- a refreshed effect can be asked for early; one that stacks would stand there twice, so at the last moment
            if e and m.left <= (m.i.merge == 2 and 15 or 3) then
                if (m.n or 0) < 2 then F.renew(me, m, now, e) end
            elseif not e then
                if m.left > 20 or (m.n or 0) >= 4 then           -- taken away by the game, or the server does not do it
                    if m.left <= 20 then log("effects: the server does not renew %s, given up", rn) end
                    F.mem[rn] = nil
                elseif m.dt then F.renew(me, m, now) else F.mem[rn] = nil end
            end
        end
    end
end
function UI.FX.leave(now)                                        -- world change, no game call
    local F = UI.FX
    if F.sent and F.auth == false and not S.fxOk and now - F.sent < 10 then
        S.fxKick, S.fxKeep, S.fxClean = true, false, false
        saveSoon()
        log("effects as client: world change %.1f s after a request, probably kicked -> switched off", now - F.sent)
    end
    F.mem, F.tries, F.list, F.first, F.sent, F.auth, F.once, F.next = {}, {}, {}, nil, nil, nil, nil, 0
end
function UI.FX.text()
    if S.fxKick and not S.fxKeep and not S.fxClean then return "Off: the server closed the connection right after a request." end
    local t, n = {}, 0
    for _, e in ipairs(UI.FX.list) do
        if e.type == 0 or UI.FX.BAD[e.type] then
            n = n + 1
            if n <= 6 then t[#t + 1] = (UI.FX.BAD[e.type] and "- " or "+ ") .. e.name .. (e.left > 0 and string.format(" %d:%02d", math.floor(e.left / 60), math.floor(e.left % 60)) or "") end
        end
    end
    if n == 0 then return "No effect on you." end
    return table.concat(t, ", ") .. (n > 6 and " and " .. n - 6 .. " more" or "")
end

------------------------------------------------------------------------------
-- Rifle list (user, 27 Dec): the host makes the bullet, so only things the host itself counts can help a client's rifle.
-- Reads the game's tables and writes every effect, attachment, ammo ... with a matching stat into rifle_stats.txt.
-- Only reads, sends nothing. A few rows per frame; only names and numbers are kept.
------------------------------------------------------------------------------
UI.LST = { file = modDir .. "rifle_stats.txt" }
UI.LST.WORDS = { "accura", "spread", "assist", "homing", "recoil", "projectile", "firearm", "rifle", "ranged", "crit", "pierc", "penetr", "aim", "gun", "bullet", "ammo", "reload" }
UI.LST.SRC = {
    { cls = "ModifierStatesTable", title = "EFFECTS", map = "GrantedStats", name = "ModifierName",
      more = function(r) return string.format("type %s, merge %s, players %s", tostring(tonumber(r.Type)), tostring(tonumber(r.MergeType)), tostring(UI.yes(r.bEffectsPlayers))) end },
    { cls = "TalentsTable", title = "TALENTS (your rank / all ranks: what each rank gives)", talents = true },
    { cls = "AlterationsTable", title = "ATTACHMENTS (what they do)", map = "Stats", name = "DisplayName" },
    { cls = "EquippableTable", title = "THINGS YOU WEAR OR HOLD", map = "GrantedStats" },
    { cls = "ConsumableTable", title = "FOOD, DRINKS, TONICS", map = "Stats" },
    { cls = "AmmoTypesTable", title = "AMMO", map = "Stats", all = true,
      more = function(r) return string.format("damage %s, accuracy %s/%s", tostring(r.ProjectileDamage), tostring(r.ProjectileAccuracy.X), tostring(r.ProjectileAccuracy.Y)) end },
    { cls = "FirearmDataTable", title = "GUNS", map = "Stats", all = true,
      more = function(r) return string.format("spread hip %s/%s, sights %s/%s", tostring(r.HipAccuracy.X), tostring(r.HipAccuracy.Y), tostring(r.AimAccuracy.X), tostring(r.AimAccuracy.Y)) end },
    { cls = "IcarusAttachmentsTable", link = true },
    { cls = "ItemsStaticTable", title = "ITEMS (id for Item spawn)", items = true },
}
function UI.LST.match(n)
    n = n:lower()
    for _, w in ipairs(UI.LST.WORDS) do if n:find(w, 1, true) then return true end end
    return false
end
function UI.LST.stats(map)                                       -- TMap<FStatsEnum, int32> -> "name value, ..."; second: one of them matches
    local t, hit = {}, false
    map:ForEach(function(k, v)                                   -- must return nothing: UE4SS drops exactly one nil per entry
        local n, x
        pcall(function() n = toStr(unwrap(k).Value) end)
        pcall(function() x = tonumber(unwrap(v)) end)
        if n and n ~= "None" then
            t[#t + 1] = n .. " " .. tostring(x)
            if UI.LST.match(n) then hit = true end
        end
    end)
    table.sort(t)
    return table.concat(t, ", "), hit
end
function UI.LST.start()
    if UI.LST.J then return end
    UI.LST.J = { s = 1, i = 0, out = {}, n = 0, has = {}, link = {}, bad = 0 }
    UI.LST.last = nil
    log("rifle list: started")
end
function UI.LST.ranks()                                          -- your talents: name of the row -> rank, plain data of the character
    local own, n = {}, 0
    pcall(function()
        local ps = UI.sub(getPC(), "PlayerState")
        if not ps then return end
        for _, t in ipairs(toList(ps.ActiveCharacter.Talents)) do
            local rn, r = toStr(t.RowName), tonumber(t.Rank)
            if rn and r then own[rn], n = r, n + 1 end
        end
    end)
    log("rifle list: %d talents of your own read", n)
    return n > 0 and own or nil
end
function UI.LST.talent(J, rn, r)
    if J.own == nil then J.own = UI.LST.ranks() or false end
    logOnce("lsttal", "rifle list: reading the first talent (%s)", rn)
    local t, hit = {}, false
    for i, w in ipairs(toList(r.Rewards)) do
        local s, h = UI.LST.stats(w.GrantedStats)
        t[#t + 1] = i .. ") " .. (s ~= "" and s or "-")
        hit = hit or h
    end
    if not hit then return end
    local nm
    pcall(function() nm = r.DisplayName:ToString() end)
    J.n = J.n + 1
    J.out[#J.out + 1] = string.format("%s (%s) [tree %s] you have %s of %d: %s", rn, tostring(nm), tostring(UI.row(r, "TalentTree")), J.own and tostring(J.own[rn] or 0) or "?", #t, table.concat(t, "  "))
end
function UI.LST.row(J, s, rn, r)
    if s.talents then return UI.LST.talent(J, rn, r) end
    if s.link then J.link[rn] = UI.row(r, "GrantedAlteration"); return end
    if s.items then
        local why = {}
        local at = UI.row(r, "Attachments")
        for _, q in ipairs({ { "AlterationsTable", at and J.link[at] }, { "EquippableTable", UI.row(r, "Equippable") }, { "ConsumableTable", UI.row(r, "Consumable") } }) do
            local x = q[2] and J.has[q[1] .. "|" .. q[2]]
            if x then why[#why + 1] = x end
        end
        if #why > 0 then J.n = J.n + 1; J.out[#J.out + 1] = rn .. ": " .. table.concat(why, " | ") end
        return
    end
    logOnce("lstmap", "rifle list: reading the first list of stats (%s %s)", s.cls, rn)      -- a crash right after this line = this read
    local t, hit = UI.LST.stats(r[s.map])
    if not hit and not s.all then return end
    local nm, more
    if s.name then pcall(function() nm = r[s.name]:ToString() end) end
    if s.more then pcall(function() more = s.more(r) end) end
    J.n = J.n + 1
    if hit then J.has[s.cls .. "|" .. rn] = t end
    J.out[#J.out + 1] = rn .. (type(nm) == "string" and nm:find("%S") and " (" .. nm .. ")" or "") .. (more and " [" .. more .. "]" or "") .. ": " .. (t ~= "" and t or "-")
end
function UI.LST.creatures(J)                                     -- which creatures the bullets' own aim assist could use
    J.out[#J.out + 1] = "\n== CREATURES NEAR YOU (aim assist target)"
    local seen = {}
    for _, e in ipairs(ESP.npcs or {}) do
        if e.beast and not e.worm and not seen[e.cn] and valid(e.actor) then
            seen[e.cn] = true
            local g, r
            pcall(function() g, r = e.actor.GenerateAimAssistTargetComponent, tonumber(e.actor.OverrideAimAssistCollisionRadius) end)
            J.out[#J.out + 1] = string.format("%s: target %s, radius %s", e.cn, type(g) == "boolean" and tostring(g) or type(g) == "number" and tostring(g) or "not readable", tostring(r))
        end
    end
end
function UI.LST.tick()
    local L = UI.LST
    local J = L.J
    if not J then return end
    local s = L.SRC[J.s]
    if not s then                                                -- tables done: creatures, stat names, file
        if not J.cr then J.cr = true; pcall(L.creatures, J) end
        J.wait = (J.wait or 0) + 1
        if not PM.boostNames() and J.wait < 1000 then return end
        J.out[#J.out + 1] = "\n== ALL STATS WITH A MATCHING NAME"
        for _, n in ipairs(PM.names and PM.names.list or {}) do if L.match(n) then J.out[#J.out + 1] = n end end
        L.J = nil
        local f = io.open(L.file, "w")
        if f then f:write("IcarusTrainer " .. VERSION .. ", " .. J.n .. " entries\n", table.concat(J.out, "\n"), "\n"); f:close() end
        L.last = f and string.format("Done: %d entries in rifle_stats.txt, folder IcarusTrainer.", J.n) or "Could not write rifle_stats.txt."
        log("rifle list: %d entries, %d rows not readable, %s", J.n, J.bad, f and L.file or "file not written")
        toast(f and "Rifle list written: rifle_stats.txt" or "Could not write rifle_stats.txt")
        return
    end
    local t = UI.ITM.table(s.cls)
    if not J.names then
        local ok, names = pcall(function() return t:GetRowNames() end)
        J.names, J.i = ok and type(names) == "table" and names or {}, 0
        log("rifle list: %s, %d rows", s.cls, #J.names)
        if s.title then J.out[#J.out + 1] = "\n== " .. s.title .. (#J.names == 0 and " - table not readable" or "") end
    end
    local t0 = UI.wall()
    for _ = 1, 25 do
        J.i = J.i + 1
        local rn = J.names[J.i]
        if rn == nil or not t then J.s, J.names = J.s + 1, nil; return end
        rn = tostring(rn)
        if rn ~= "None" and rn ~= "" then
            local ok, err = pcall(function() local r = UI.ITM.at(t, rn); if r then L.row(J, s, rn, r) end end)
            if not ok then J.bad = J.bad + 1; logOnce("lstbad" .. s.cls, "rifle list: %s %s not readable: %s", s.cls, rn, (tostring(err):gsub("%s+", " "))) end
        end
        if UI.wall() - t0 > 0.003 then return end
    end
end
function UI.LST.text()
    local J = UI.LST.J
    if J then return string.format("Reading... step %d of %d, %d found", math.min(J.s, #UI.LST.SRC), #UI.LST.SRC, J.n) end
    return UI.LST.last or "Writes everything that could help rifles into rifle_stats.txt. Only reads, sends nothing."
end
function UI.LST.leave() UI.LST.J = nil end                       -- world change, no game call

function UI.ITM.leave(now)                                       -- world change, no game call
    local I = UI.ITM
    if I.sent and I.auth == false and not S.itemOk and now - I.sent < 10 then
        S.itemKick = true
        saveSoon()
        log("items as client: world change %.1f s after a request, probably kicked", now - I.sent)
    end
    I.job, I.sent, I.auth, I.next = nil, nil, nil, 0
end
function UI.ITM.text()
    local I = UI.ITM
    local J = I.job
    if J then
        if I.auth == false and not S.itemOk and J.sent > 0 then return "First item sent. Waiting 10 s: does the server keep you?" end
        return string.format("%s: %d of %d", J.name, J.sent, J.n)
    end
    if not I.list then return "Reading the item list..." end
    if S.itemKick and not S.itemOk and not M.auth then return "The server closed the connection after the last item." end
    return I.last or string.format("%d items. One request gives one item or one stack, as in the game's list.", #I.list)
end
function UI.ITM.scroll(d) UI.ITM.top = UI.ITM.top + d end        -- in rows; drawing keeps it inside the list
-- grid like the block picker of MCU: search, favourites only, tiles with the game's pictures, bar on the right, chosen item below
function UI.ITM.draw(cx, cy, cw, ch, k, fs)
    local I = UI.ITM
    local sfs = math.max(8, fs - 2)
    local res = I.find()
    -- top line
    local bh, v = 32 * k, M.itemName
    local fw = 320 * k
    gRect(cx, cy, fw, bh, v ~= "" and T.green or T.cardEdge, 1, 2 * k)
    gRect(cx + 1, cy + 1, fw - 2, bh - 2, T.field, 1, 2 * k)
    gText(v ~= "" and (v .. ((math.floor(os.clock() * 2) % 2 == 0) and "_" or " ")) or "Type a name or id...", cx + 10 * k, cy + bh * 0.5, v ~= "" and T.text or T.off, fs, nil, nil, nil, fw - 20 * k)
    M.drawButton({ id = "itclr", label = "Clear", fn = function() M.itemName = "" end }, cx + fw + 8 * k, cy, 76 * k, k, sfs)
    local x, w = cx + fw + 92 * k, 150 * k
    gCell(x, cy, w, bh, I.onlyFav, hov(x, cy, w, bh), k)
    gText(string.format("Favourites (%d)", #I.favs()), x + w * 0.5, cy + bh * 0.5, I.onlyFav and T.green or T.dim, sfs, 0.5, 0.5, I.onlyFav, w - 10 * k)
    hit(x, cy, w, bh, function() I.onlyFav = not I.onlyFav end)
    gText(#res .. " items", cx + cw, cy + bh * 0.5, T.dim, sfs, 1, 0.5)
    -- categories, as many lines as they need
    local gy = cy + bh + 10 * k
    if I.cats and #I.cats > 1 then
        local px, h = cx, 26 * k
        for i = 0, #I.cats do
            local c = I.cats[i]
            local on = I.cat == (c and c.id)
            local lbl = c and c.name or "All"
            local pw = math.min(UI.textW(lbl, sfs, true) + 20 * k, 220 * k)
            if px > cx and px + pw > cx + cw then px, gy = cx, gy + h + 5 * k end
            gCell(px, gy, pw, h, on, hov(px, gy, pw, h), k)
            gText(lbl, px + pw * 0.5, gy + h * 0.5, on and T.green or T.dim, sfs, 0.5, 0.5, on, pw - 10 * k)
            hit(px, gy, pw, h, function() I.cat = c and c.id or nil end)
            px = px + pw + 5 * k
        end
        gy = gy + h + 10 * k
    end
    -- grid
    local tile, panel = 64 * k, 100 * k
    local cols = math.max(1, math.floor((cw - 18 * k) / tile))
    local rows = math.max(1, math.floor((ch - (gy - cy) - panel - 24 * k) / tile))
    local all = math.ceil(#res / cols)
    local last = math.max(0, all - rows)
    I.top = clamp(math.floor(I.top), 0, last)
    I.rows = rows
    local over
    for i = 1, rows * cols do
        local it = res[I.top * cols + i]
        if not it then break end
        local tx, ty = cx + ((i - 1) % cols) * tile, gy + math.floor((i - 1) / cols) * tile
        local g, h = tile - 4 * k, hov(tx, ty, tile, tile)
        if h then over = it end
        gCell(tx, ty, g, g, I.sel == it.id, h, k)
        if not UI.PIC.draw(it.id, tx + 5 * k, ty + 5 * k, g - 10 * k, I.icon(it.id)) then
            gText(it.name, tx + g * 0.5, ty + g * 0.5, T.dim, math.max(7, fs - 5), 0.5, 0.5, nil, g - 4 * k)
        end
        if I.isFav(it.id) then gRect(tx + 2 * k, ty + g - 4 * k, g - 4 * k, 3 * k, T.warn, 1) end
        hit(tx, ty, tile, tile, function() I.sel = it.id end)
    end
    if #res == 0 then
        gText(not I.list and "Reading the item list..." or v ~= "" and (I.cat and "No item with this name in this category" or "No item with this name") or I.cat and "No favourites in this category" or "No favourites yet: choose an item and press Favourite", cx, gy + 16 * k, T.dim, fs, nil, nil, nil, cw)
    end
    -- bar: a click jumps there
    if last > 0 then
        local gh, bx = rows * tile - 4 * k, cx + cw - 10 * k
        local size = math.max(24 * k, gh * rows / all)
        gRect(bx, gy, 8 * k, gh, T.field, 1, 2 * k)
        gRect(bx, gy + (gh - size) * I.top / last, 8 * k, size, hov(bx - 6 * k, gy, 20 * k, gh) and T.green or T.ctrlHov, 1, 2 * k)
        hit(bx - 6 * k, gy, 20 * k, gh, function() I.top = math.floor(clamp((Mouse.y - gy - size * 0.5) / math.max(1, gh - size), 0, 1) * last + 0.5) end)
    end
    local py = cy + ch - panel
    gText(over and (over.name .. "   (" .. over.id .. ")") or "Click an item to choose it.  Page Up / Page Down or the bar on the right: scroll.  Enter: give.", cx, py - 13 * k, over and T.text or T.dim, sfs, nil, nil, nil, cw)
    -- chosen item
    gRect(cx, py, cw, panel, T.cardEdge, 1, 2 * k)
    gRect(cx + 1, py + 1, cw - 2, panel - 2, T.card, 1, 2 * k)
    local it = I.sel and I.info[I.sel]
    local lx, lw = cx + 90 * k, cw - 90 * k - 330 * k
    if it then
        gCell(cx + 12 * k, py + 18 * k, 64 * k, 64 * k, false, false, k)
        UI.PIC.draw("sel:" .. it.id, cx + 17 * k, py + 23 * k, 54 * k, I.icon(it.id))
        gText(it.name, lx, py + 24 * k, T.text, fs + 1, 0, 0.5, true, lw)
        local d = {}
        if it.weight then d[#d + 1] = it.weight >= 1000 and string.format("%.1f kg", it.weight / 1000) or string.format("%d g", it.weight) end
        if it.stack and it.stack > 1 then d[#d + 1] = string.format("stack of %d", it.stack) end
        gText(table.concat(d, ",  "), lx, py + 43 * k, T.dim, sfs, 0, 0.5, nil, lw)
    else gText("No item chosen", cx + 16 * k, py + 24 * k, T.dim, fs, 0, 0.5) end
    for i, l in ipairs(UI.wrap(I.text(), sfs, it and lw or lw + 74 * k)) do
        if i <= 2 then gText(l, it and lx or cx + 16 * k, py + (62 + (i - 1) * 17) * k, I.job and T.green or T.dim, sfs, 0, 0.5) end
    end
    local bx, bw = cx + cw - 316 * k, 96 * k
    for i, n in ipairs({ 1, 10, 100 }) do
        local ax = bx + (i - 1) * (bw + 8 * k)
        gCell(ax, py + 14 * k, bw, 30 * k, S.itemN == n, hov(ax, py + 14 * k, bw, 30 * k), k)
        gText(tostring(n), ax + bw * 0.5, py + 29 * k, S.itemN == n and T.green or T.dim, fs, 0.5, 0.5, S.itemN == n)
        hit(ax, py + 14 * k, bw, 30 * k, function() S.itemN = n; saveSoon() end)
    end
    if it then
        M.drawButton({ id = "itfav", label = I.isFav(it.id) and "Remove favourite" or "Favourite", fn = function() I.fav(it.id) end }, bx, py + 54 * k, 148 * k, k, sfs)
    end
    if I.job then
        M.drawButton({ id = "itstop", label = "Stop", style = "danger", fn = function() if I.job then I.done(I.job.name .. ": stopped") end end }, bx + 156 * k, py + 54 * k, 148 * k, k, fs)
    elseif it then
        M.drawButton({ id = "itgive", label = "Give", style = "solid", fn = function() I.give(it.id) end }, bx + 156 * k, py + 54 * k, 148 * k, k, fs)
    end
end

local function cardsFor(id)
    if id == "esp" then
        local chips, ores = {}, {}
        for _, kd in ipairs(ESP.KINDS) do chips[#chips + 1] = { k = kd.setting, label = kd.label, col = kd.col } end
        for _, o in ipairs(ORES) do ores[#ores + 1] = { k = "ore_" .. o.id, label = o.label, col = o.col } end
        return {
            { title = "ESP", items = {
                { t = "toggle", k = "esp", label = "Enable ESP" },
                { t = "chips", cols = 2, items = chips },
                { t = "text", text = function() return string.format("%d things shown. Red creature = it is after you.", ESP.count) end },
            } },
            { title = "ORE TYPES", items = { { t = "chips", cols = 3, items = ores } } },
            { title = "RANGE", items = {
                { t = "slider", k = "liveRange", label = "Creatures / tames", min = 20, max = 500, step = 10, fmt = "%d m" },
                { t = "slider", k = "oreRange", label = "Ores", min = 50, max = 3000, step = 50, fmt = "%d m" },
                { t = "slider", k = "deepRange", label = "Deep ore / exotics", min = 100, max = 5000, step = 100, fmt = "%d m" },
                { t = "slider", k = "poiRange", label = "Caves, points, players", min = 50, max = 5000, step = 50, fmt = "%d m" },
                { t = "slider", k = "itemRange", label = "Items / corpses", min = 10, max = 200, step = 10, fmt = "%d m" },
            } },
        }
    elseif id == "style" then
        return {
            { title = "LABELS", items = {
                { t = "toggle", k = "hideInMenu", label = "Hide while a game menu is open" },
                { t = "toggle", k = "espDist", label = "Distance" },
                { t = "toggle", k = "espLevel", label = "Creature level" },
                { t = "seg", k = "espHealth", label = "Health number", cols = 3, opts = { { 0, "Off" }, { 1, "Percent" }, { 2, "Points" } } },
                { t = "seg", k = "hpBar", label = "Health bar", cols = 3, opts = { { 0, "Off" }, { 1, "Top" }, { 2, "Side" } } },
                { t = "toggle", k = "espDots", label = "Dots" },
                { t = "slider", k = "espMax", label = "Max labels (not ores)", min = 10, max = 100, step = 5, fmt = "%d" },
                { t = "slider", k = "oreMax", label = "Max ore labels", min = 5, max = 100, step = 5, fmt = "%d" },
                { t = "seg", k = "espFps", label = "Update rate", cols = 4, opts = { { 0, "Max" }, { 120, "120" }, { 60, "60" }, { 30, "30" } } },
            } },
            { title = "TEXT", items = {
                { t = "slider", k = "textSize", label = "Text size", min = 7, max = 24, step = 1, fmt = "%d" },
                { t = "seg", k = "textOut", label = "Text outline", cols = 4, opts = { { 0, "Off" }, { 1, "Thin" }, { 2, "Medium" }, { 3, "Thick" } } },
                { t = "toggle", k = "textBg", label = "Text background" },
                { t = "slider", k = "textBgA", label = "Background strength", min = 10, max = 100, step = 5, fmt = "%d%%" },
            } },
            { title = "BOXES", items = {
                { t = "toggle", k = "npcBox", label = "Creature boxes" },
                { t = "toggle", k = "plrBox", label = "Player boxes" },
                { t = "toggle", k = "plrLine", label = "Player lines" },
                { t = "slider", k = "boxRange", label = "Box range", min = 10, max = 300, step = 10, fmt = "%d m" },
                { t = "seg", k = "boxFps", label = "Box update rate", cols = 4, opts = { { 0, "Max" }, { 60, "60" }, { 30, "30" }, { 20, "20" } } },
            } },
            { title = "BONES", items = {
                { t = "toggle", k = "npcBones", label = "Creature bones" },
                { t = "toggle", k = "plrBones", label = "Player bones" },
                { t = "slider", k = "boneRange", label = "Bone range", min = 10, max = 150, step = 5, fmt = "%d m" },
                { t = "slider", k = "boneMax", label = "Max with bones", min = 1, max = 15, step = 1, fmt = "%d" },
            } },
        }
    elseif id == "combat" then
        return {
            { title = "AIM ASSIST", items = {
                { t = "toggle", k = "aimOn", label = "Aim at creatures while the key is held" },
                { t = "seg", k = "aimPart", label = "Aim at", cols = 2, opts = { { 1, "Body" }, { 2, "Head" } } },
                { t = "toggle", k = "aimAuto", label = "Body when the head is hard to hit" },
                { t = "slider", k = "aimSmooth", label = "Smoothing", min = 0, max = 97, step = 1, fmt = "%d%%" },
                { t = "slider", k = "aimCone", label = "Max angle from crosshair", min = 2, max = 60, step = 1, fmt = "%d deg" },
                { t = "slider", k = "aimRange", label = "Range", min = 10, max = 300, step = 10, fmt = "%d m" },
                { t = "toggle", k = "aimWalls", label = "Only creatures in sight" },
                { t = "toggle", k = "aimLead", label = "Lead, drop and ping" },
                { t = "slider", k = "aimExtra", label = "Extra lead", min = 0, max = 250, step = 10, fmt = "%d ms" },
                { t = "text", text = function() return S.aimLead and "Running animals: raise Extra lead when shots land behind them." or "Lead is OFF: shots land behind running animals." end },
                { t = "text", text = function() return "Key: " .. M.keyLabel(S.key_aim) .. " (change it in Keybinds). 0% = instant." end },
            } },
            { title = "HEAD", items = {
                { t = "toggle", k = "weakSpots", label = "Red circle on the head (weak spot)" },
                { t = "slider", k = "weakRange", label = "Range", min = 10, max = 150, step = 5, fmt = "%d m" },
            } },
            { title = "ATTACK TIMER", items = {
                { t = "toggle", k = "atkTimer", label = "Time until the attack hits" },
                { t = "toggle", k = "atkRing", label = "Ring and countdown on the creature" },
                { t = "slider", k = "atkRange", label = "Range", min = 10, max = 100, step = 5, fmt = "%d m" },
                { t = "text", text = "The ring closes in until the hit. Red = after you, orange = not. Its size is not the reach. ATTACK = no time known." },
            } },
            { title = "RIFLE LIST", items = {
                { t = "button", label = "Write the list", fn = UI.LST.start },
                { t = "text", text = UI.LST.text },
            } },
            { title = "CREATURE MOVEMENT", items = {
                { t = "toggle", k = "movePred", label = "Line to where it will be" },
                { t = "slider", k = "moveSec", label = "Look ahead", min = 0.5, max = 5, step = 0.5, fmt = "%.1f s" },
                { t = "slider", k = "moveRange", label = "Range", min = 10, max = 300, step = 10, fmt = "%d m" },
            } },
        }
    elseif id == "info" then
        return {
            { title = "STATS PANEL", items = {
                { t = "toggle", k = "infoOn", label = "Show stats panel" },
                { t = "toggle", k = "infoTemp", label = "Temperature" },
                { t = "toggle", k = "infoClock", label = "Clock" },
                { t = "toggle", k = "infoBiome", label = "Biome" },
                { t = "toggle", k = "infoSpeed", label = "Speed" },
                { t = "slider", k = "infoSize", label = "Panel size", min = 8, max = 22, step = 1, fmt = "%d" },
                { t = "slider", k = "infoBg", label = "Background (all panels)", min = 0, max = 100, step = 5, fmt = "%d%%" },
                { t = "text", text = "Time left needs 15 s of measuring." },
            } },
            { title = "CREATURE CARD", items = {
                { t = "toggle", k = "cardOn", label = "Show card for the creature you look at" },
                { t = "slider", k = "cardAngle", label = "Aim tolerance", min = 1, max = 20, step = 1, fmt = "%d deg" },
            } },
            { title = "KEYBIND PANEL", items = {
                { t = "toggle", k = "keysOn", label = "Show the keys in use" },
                { t = "toggle", k = "keysMenu", label = "Also show the menu key" },
                { t = "slider", k = "keysSize", label = "Size", min = 7, max = 26, step = 1, fmt = "%d" },
                { t = "text", text = "Choose what it lists in tab Keybinds, column SHOW." },
            } },
            { title = "CROSSHAIR", items = {
                { t = "toggle", k = "chOn", label = "Show crosshair" },
                { t = "seg", k = "chStyle", cols = 3, opts = { { 1, "Cross" }, { 2, "Dot" }, { 3, "Both" } } },
                { t = "seg", k = "chCol", label = "Colour", cols = 3, opts = { { 1, "White" }, { 2, "Green" }, { 3, "Red" }, { 4, "Cyan" }, { 5, "Yellow" }, { 6, "Pink" } } },
                { t = "slider", k = "chSize", label = "Length", min = 2, max = 40, step = 1, fmt = "%d" },
                { t = "slider", k = "chGap", label = "Gap", min = 0, max = 30, step = 1, fmt = "%d" },
                { t = "slider", k = "chThick", label = "Thickness", min = 1, max = 8, step = 1, fmt = "%d" },
                { t = "slider", k = "chAlpha", label = "Strength", min = 10, max = 100, step = 5, fmt = "%d%%" },
                { t = "toggle", k = "chEdge", label = "Dark edge" },
                { t = "toggle", k = "chSights", label = "Hide while aiming with the sights" },
            } },
            { title = "MINIMAP", items = {
                { t = "toggle", k = "mapOn", label = "Show minimap" },
                { t = "toggle", k = "mapPlayers", label = "Players (big dots)" },
                { t = "toggle", k = "mapAnimals", label = "Animals" },
                { t = "toggle", k = "mapOres", label = "Ores" },
                { t = "toggle", k = "mapOther", label = "Other things switched on in Visuals" },
                { t = "toggle", k = "mapTurn", label = "Turn with your view (off = north up)" },
                { t = "toggle", k = "mapMarks", label = "Waypoints" },
                { t = "slider", k = "mapRange", label = "Range", min = 25, max = 1000, step = 25, fmt = "%d m" },
                { t = "slider", k = "mapSize", label = "Size", min = 140, max = 500, step = 10, fmt = "%d" },
                { t = "text", text = "Ore types and ranges: tab Visuals. Faint = more than 10 m above or below you." },
            } },
            { title = "POSITION", items = {
                { t = "text", text = "Menu open: click a panel, move, click to place." },
                { t = "button", label = "Reset positions", fn = function()
                    S.infoX, S.infoY, S.cardX, S.cardY, S.mapX, S.mapY, S.keysX, S.keysY = -1, -1, -1, -1, -1, -1, -1, -1; saveSoon(); toast("Panels back in place") end },
            } },
        }
    elseif id == "player" then
        return {
            { title = "SURVIVAL", items = {
                { t = "toggle", k = "keepHealth", label = "Keep health full", host = true },
                { t = "toggle", k = "keepStamina", label = "Keep stamina full", host = true },
                { t = "toggle", k = "keepOxygen", label = "Keep oxygen full", host = true },
                { t = "toggle", k = "keepFood", label = "Keep food full", host = true },
                { t = "toggle", k = "keepWater", label = "Keep water full", host = true },
                { t = "text", text = "Refilled 5 times a second. One big hit still kills." },
            } },
            { title = "MOVEMENT", items = {
                { t = "slider", k = "speed", label = "Move speed", min = 0.5, max = 4, step = 0.05, fmt = "x%.2f", host = true },
                { t = "slider", k = "jump", label = "Jump height", min = 0.5, max = 4, step = 0.05, fmt = "x%.2f", host = true },
                { t = "slider", k = "gravity", label = "Gravity", min = 0.1, max = 2, step = 0.05, fmt = "x%.2f", host = true },
                { t = "slider", k = "timeScale", label = "Time speed (you only)", min = 1, max = 3, step = 0.1, fmt = "x%.1f", host = true },
                { t = "slider", k = "worldSpeed", label = "Whole game speed", min = 0.1, max = 5, step = 0.1, fmt = "x%.1f" },
                { t = "text", text = function() return M.auth and "Host: whole game speed is for everyone." or "Client: whole game speed is only on your side." end },
                { t = "button", label = "Reset movement", fn = function()
                    S.speed, S.jump, S.gravity, S.timeScale, S.worldSpeed = 1, 1, 1, 1, 1; saveSoon(); toast("Movement back to normal") end },
                { t = "text", text = function() return string.format("Speed now: %.1f m/s", PM.speedNow(getPawn())) end },
            } },
            { title = "INTERACT", items = {
                { t = "slider", k = "reach", label = "Interact reach", min = 1, max = 5, step = 0.25, fmt = "x%.2f" },
                { t = "slider", k = "holdTime", label = "Hold time of the interact key", min = 0.1, max = 1, step = 0.05, fmt = "x%.2f" },
                { t = "text", text = function()
                    local st = PM.f.hold
                    return st and string.format("Hold now: %.2f s. Too short = a tap counts as a hold.", st.wrote) or "x1.00 = the game's own hold time."
                end },
                { t = "toggle", k = "noWait", label = "No wait between pick-ups" },
                { t = "text", text = "As a client the host may refuse far or fast actions." },
            } },
            { title = "EFFECTS", items = {
                { t = "toggle", k = "fxKeep", label = "Keep good effects running" },
                { t = "toggle", k = "fxClean", label = "Remove bad effects" },
                { t = "button", label = "Remove bad effects now", fn = function() UI.FX.once, UI.FX.next, UI.FX.tries = true, 0, {} end },
                { t = "text", text = UI.FX.text },
            } },
            { title = "WEIGHT", items = {
                { t = "toggle", k = "noOver", label = "No slowdown when overweight" },
                { t = "slider", k = "overMin", label = "At least, while overweight", min = 1, max = 3, step = 0.1, fmt = "x%.1f" },
                { t = "text", text = PM.overText },
            } },
            { title = "AUTO MINER", items = {
                { t = "toggle", k = "mineOn", label = "Auto miner" },
                { t = "toggle", k = "mineOre", label = "Mine ores" },
                { t = "toggle", k = "mineTree", label = "Mine trees" },
                { t = "toggle", k = "mineCorpse", label = "Mine corpses" },
                { t = "slider", k = "mineRange", label = "Range", min = 1, max = 6, step = 0.5, fmt = "%.1f m" },
                { t = "slider", k = "mineRate", label = "Hits per second", min = 0.5, max = 5, step = 0.5, fmt = "%.1f" },
                { t = "toggle", k = "skinMany", label = "Skin several corpses at once" },
                { t = "slider", k = "skinSpeed", label = "Skinning speed", min = 1, max = 10, step = 0.5, fmt = "x%.1f", host = true },
                { t = "text", text = PM.mineText },
                { t = "text", text = UI.CHOP.text },
            } },
            { title = "BACKPACK", items = {
                { t = "seg", k = "sortBy", label = "Sort by", cols = 4, opts = { { 0, "Type" }, { 1, "Weight" }, { 2, "Amount" }, { 3, "Name" } } },
                { t = "button", label = "Sort backpack", fn = function() withPawn(PM.sort) end },
            } },
        }
    elseif id == "weapon" then
        return {
            { title = "AMMO AND BULLETS (HOST / SOLO)", items = {
                { t = "toggle", k = "ammoOn", label = "Unlimited ammo", host = true },
                { t = "slider", k = "gunSpeed", label = "Bullet / arrow speed", min = 1, max = 5, step = 0.5, fmt = "x%.1f", host = true },
                { t = "slider", k = "gunDmg", label = "Bullet / arrow damage", min = 1, max = 20, step = 1, fmt = "x%d", host = true },
                { t = "text", text = UI.GUN.text },
            } },
            { title = "THROUGH WALLS (HOST / SOLO)", items = {
                { t = "toggle", k = "wallShot", label = "Shots go to the head, through walls", host = true },
                { t = "slider", k = "aimCone", label = "Max angle from crosshair", min = 2, max = 60, step = 1, fmt = "%d deg" },
                { t = "slider", k = "aimRange", label = "Range", min = 10, max = 300, step = 10, fmt = "%d m" },
                { t = "text", text = "Takes the creature nearest to the crosshair. Never players, tames or mounts. Angle and range are the same as for the aim assist." },
            } },
            { title = "RECOIL AND SPREAD", items = {
                { t = "toggle", k = "noRecoil", label = "No recoil" },
                { t = "toggle", k = "noSpread", label = "No spread", host = true },
                { t = "toggle", k = "gunSync", label = "Unjam: keep the magazine in step (client)" },
                { t = "text", text = "Recoil: also as client. Spread: the host fires the bullet. Shotgun pellets still spread." },
            } },
            { title = "BOW", items = {
                { t = "slider", k = "drawSpeed", label = "Draw faster (your side)", min = 1, max = 5, step = 0.5, fmt = "x%.1f" },
                { t = "text", text = "As a client the server may fire a weaker arrow." },
            } },
            { title = "SHOT PATH", items = {
                { t = "toggle", k = "shotPath", label = "Arrow / bullet path" },
                { t = "seg", k = "shotAlways", label = "Show", cols = 2, opts = { { false, "While aiming" }, { true, "Weapon in hand" } } },
                { t = "text", text = function() return SHOT.name and SHOT.ctl and (SHOT.load()[SHOT.name] and "This weapon is measured." or "Fire this weapon once to measure it.") or "No firearm or bow in hand." end },
            } },
            { title = "DURABILITY (ITEM IN HAND)", items = {
                { t = "toggle", k = "repairOn", label = "Keep it repaired", host = true },
                { t = "slider", k = "repairAt", label = "Repair below", min = 20, max = 95, step = 5, fmt = "%d%%", host = true },
                { t = "button", label = "Repair now", host = true, fn = function() UI.FIX.req = true end },
                { t = "text", text = UI.FIX.text },
            } },
        }
    elseif id == "boost" then
        return {
            { title = "BONUSES (HOST / SOLO, TEST)", items = {
                { t = "toggle", k = "boostHost", label = "Bonuses on", host = true },
                { t = "slider", k = "bWeight", label = "Carry weight", min = 0, max = 500, step = 25, fmt = "+%d%%", host = true },
                { t = "slider", k = "bMelee", label = "Melee damage", min = 0, max = 500, step = 25, fmt = "+%d%%", host = true },
                { t = "slider", k = "bShot", label = "Arrow / bullet damage", min = 0, max = 500, step = 25, fmt = "+%d%%", host = true },
                { t = "slider", k = "bDraw", label = "Bow draw speed", min = 0, max = 300, step = 25, fmt = "+%d%%", host = true },
                { t = "text", text = PM.boostText },
            } },
            UI.CUR.card(),
            { title = "HOW THE BONUSES WORK", items = {
                { t = "text", text = "Uses the game's own cheat function." },
                { t = "text", text = "Only your character. Switch off = bonus taken back." },
                { t = "text", text = "UE4SS.log says 'arrived' or 'NOT seen' per bonus." },
            } },
        }
    elseif id == "nav" then
        return {
            { title = "FREECAM", items = {
                { t = "toggle", k = "freecam", label = "Freecam" },
                { t = "slider", k = "fcSpeed", label = "Freecam speed", min = 2, max = 100, step = 1, fmt = "%d m/s" },
                { t = "slider", k = "fcLook", label = "Look speed", min = 0.1, max = 5, step = 0.1, fmt = "%.1f" },
                { t = "text", text = "Mouse / arrows look, WASD, Space, Ctrl, Shift." },
                { t = "text", text = "Your character stays put, YOU marks it." },
            } },
            { title = "TELEPORT", items = {
                { t = "button", label = "Teleport to crosshair", fn = function() FC.crossReq = true end },
                { t = "slider", k = "tpRange", label = "Crosshair range", min = 50, max = 2000, step = 50, fmt = "%d m" },
                { t = "button", label = "Teleport to freecam", fn = function() FC.tpReq = true end },
                { t = "button", label = "Teleport back", fn = function() FC.backReq = true end },
                { t = "toggle", k = "tpClient", label = "Also as a client (server decides)" },
                { t = "toggle", k = "tpAsk", label = "Client: ask the server instead" },
            } },
            { title = "WAYPOINTS", items = {
                { t = "toggle", k = "marksOn", label = "Show waypoints" },
                { t = "toggle", k = "deathMark", label = "Mark where I die" },
                { t = "slider", k = "markRange", label = "Show up to", min = 100, max = 10000, step = 100, fmt = "%d m" },
                M.fieldRow(function() return M.markName end, "Name (optional), Enter adds", "Add here",
                           function() local n = M.markName; M.markName = ""; onGameThread(function() WP.add(n) end) end),
                { t = "text", text = function() return "Prospect: " .. WP.title end },
                M.listRows(function()
                    local rows = {}
                    for _, i in ipairs(WP.here()) do
                        local del = "wdel" .. i
                        rows[#rows + 1] = { label = WP.load()[i].name, buttons = {
                            { label = "Go", fn = function() onGameThread(function() WP.go(i) end) end },
                            { label = SET.armed(del) and "Sure?" or "Del", style = "danger",
                              fn = function() if SET.confirm(del, os.clock()) then WP.delete(i) end end } } }
                    end
                    return rows
                end, 9, "No waypoints on this prospect yet"),
            } },
        }
    elseif id == "world" then
        return {
            { title = "CAMERA", items = {
                { t = "slider", k = "fov", label = "FOV, freecam too (0 = game)", min = 0, max = 150, step = 5, fmt = "%d" },
                { t = "text", text = "Aiming still zooms." },
            } },
            { title = "LIGHT", items = {
                { t = "toggle", k = "fullbright", label = "Fullbright" },
                { t = "slider", k = "fbBias", label = "Brightness", min = 0.5, max = 8, step = 0.5, fmt = "+%.1f" },
                { t = "toggle", k = "fbLight", label = "Lamp at the camera (caves)" },
                { t = "slider", k = "fbPower", label = "Lamp strength", min = 5, max = 300, step = 5, fmt = "%d" },
                { t = "slider", k = "fbRadius", label = "Lamp radius", min = 5, max = 100, step = 5, fmt = "%d m" },
            } },
            { title = "VIEW", items = {
                { t = "toggle", k = "noFog", label = "No fog / sandstorm haze" },
                { t = "toggle", k = "noClouds", label = "No clouds" },
                { t = "toggle", k = "noScreenFx", label = "No cold, heat, damage and water effects" },
            } },
            { title = "TIME OF DAY", items = {
                { t = "draw", h = function() return LH.BUTTON end, fn = function(x, y, w, k, fs)
                    local bw = (w - 3 * 6 * k) / 4
                    for i, b in ipairs({ { 7, "Morning" }, { 12, "Noon" }, { 18, "Evening" }, { 0, "Night" } }) do
                        M.drawButton({ id = "tod" .. b[1], label = b[2], host = true, fn = function() VIS.setHour(b[1]) end }, x + (i - 1) * (bw + 6 * k), y, bw, k, math.max(8, fs - 2))
                    end
                end },
                { t = "slider", k = "todScale", label = "Day length speed", min = 0.1, max = 10, step = 0.1, fmt = "x%.1f", host = true },
                { t = "text", text = function() return "Game time: " .. (HUD.clock or "-") end },
            } },
        }

    elseif id == "settings" then
        return {
            { title = "PROFILES", items = {
                { t = "text", text = "New: type a name. Save in a row writes the current options into that profile." },
                M.fieldRow(function() return M.profName end, "Type a name (letters, numbers)...", "Save",
                           function() SET.save(M.profName); M.profName = "" end),
                M.listRows(function()
                    local rows = {}
                    for i, n in ipairs(SET.list()) do
                        local delId, savId, act = "del:" .. n, "sav:" .. n, S.profile == n
                        -- the active profile is marked by its colour; saving over another one needs a second click
                        rows[#rows + 1] = { label = n, active = act,
                            buttons = { { label = SET.armed(savId) and "Sure?" or "Save", w = 54,
                                          fn = function() if act or SET.confirm(savId, os.clock()) then SET.save(n) end end },
                                        { label = "Load", w = 54, fn = function() SET.load(n) end },
                                        { label = SET.armed(delId) and "Sure?" or "Delete", w = 60, style = "danger",
                                          fn = function() if SET.confirm(delId, os.clock()) then SET.delete(n) end end } } }
                    end
                    return rows
                end, 8, "No profiles yet"),
            } },
            { title = "INTERFACE", items = {
                { t = "slider", k = "menuSize", label = "Menu Scale", min = 9, max = 20, step = 1, fmt = "%d" },
                { t = "toggle", k = "menuAnim", label = "Menu animations" },
                { t = "toggle", k = "mouseMenu", label = "Mouse cursor in menu" },
            } },
            { title = "RESET", items = {
                { t = "text", text = "Sets every option back to default." },
                { t = "text", text = "Keybinds and saved profiles are kept." },
                { t = "draw", h = function() return LH.BUTTON end, fn = function(x, y, w, k, fs)
                    M.drawButton({ id = "reset", label = SET.armed("reset") and "Click again to reset" or "Reset to defaults",
                                   style = "danger", fn = function() if SET.confirm("reset", os.clock()) then SET.reset() end end }, x, y, w, k, fs)
                end },
            } },
        }
    end
    return {}
end


-- lines of a text row: 323 = inner width of a card (see renderMenu: two columns, 18 on each side)
function M.textLines(it)
    local txt = type(it.text) == "function" and it.text() or it.text
    return UI.wrap(txt, math.max(8, S.menuSize - 1), 323 * S.menuSize / 13)
end
local function itemHeight(it)
    if it.t == "toggle" then return LH.TOGGLE
    elseif it.t == "slider" then return LH.SLIDER
    elseif it.t == "seg" then
        local opts = type(it.opts) == "function" and it.opts() or it.opts
        return (it.label and LH.SEGLABEL or 0) + math.ceil(math.max(1, #opts) / it.cols) * LH.SEGROW + 4
    elseif it.t == "chips" then return (it.label and LH.SEGLABEL or 0) + math.ceil(#it.items / it.cols) * LH.SEGROW + 4
    elseif it.t == "button" then return LH.BUTTON
    elseif it.t == "draw" then return it.h()
    else return LH.TEXT + (#M.textLines(it) - 1) * LH.LINE end
end

local function cardHeight(c)
    local h = LH.CARD_HEAD + LH.CARD_PAD
    for _, it in ipairs(c.items) do h = h + itemHeight(it) end
    return h
end

local function setValue(k, v)
    S[k] = v
    if k:sub(1, 3) == "esp" or k:find("Range$") or k == "mineOre" or k == "mapOn" or k == "mapPlayers" or k == "mapAnimals" or k == "mapOres" or k == "mapOther" then ESP.restart() elseif k:sub(1, 4) == "ore_" or k == "oreMax" then ESP.nextMerge = 0 end
    saveSoon()
end

local function hostBlocked(it)
    if it.host and not M.auth then toast("Host / solo only"); return true end
    return false
end

local function focusable(x, y, w, h, adjust)
    local list = G.focusNew
    list[#list + 1] = { x = x, y = y, w = w, h = h, adjust = adjust }
    local c = G.clip
    if c and #list == M.focus and M.focusMove then               -- arrow keys: bring the row into view
        if y < c[1] + 8 then M.scrollTo(M.scroll + y - c[1] - 8) elseif y + h > c[2] - 8 then M.scrollTo(M.scroll + y + h - c[2] + 8) end
    end
    return #list == M.focus
end

------------------------------------------------------------------------------
-- Controls
------------------------------------------------------------------------------
local function drawFocus(x, y, w, h, k)
    gRect(x - 4 * k, y - 2 * k, w + 8 * k, h + 4 * k, T.green, 0.09, 2 * k)
    gRect(x - 4 * k, y - 2 * k, 2 * k, h + 4 * k, T.green, 1)
end

local function drawToggle(it, x, y, w, k, fs)
    local h = LH.TOGGLE * k
    local dis = it.host and not M.auth
    local on = S[it.k] and true or false
    local adjust = function() if not hostBlocked(it) then setValue(it.k, not S[it.k]) end end
    if focusable(x, y, w, h, adjust) then drawFocus(x, y, w, h, k) end
    local hv = hov(x, y, w, h)
    gText(it.label, x, y + h * 0.5, dis and T.off or (hv and T.white or T.text), fs, nil, nil, nil, w - (dis and 96 or 46) * k)
    if dis then gText("HOST", x + w - 50 * k, y + h * 0.5, T.off, math.max(8, fs - 3), 1, 0.5, true) end
    local tw, th = 36 * k, 18 * k
    local tx, ty = x + w - tw, y + (h - th) * 0.5
    local p = M.tween("tg" .. it.k, on and 1 or 0, 22)
    gRect(tx, ty, tw, th, on and (dis and T.greenDk or T.green) or (hv and T.ctrlHov or T.ctrl), 1, 3 * k)
    local kn = th - 6 * k
    gRect(tx + 3 * k + p * (tw - kn - 6 * k), ty + 3 * k, kn, kn, on and T.field or T.knobOff, 1, 2 * k)
    hit(x, y, w, h, adjust)
end

local function drawSlider(it, x, y, w, k, fs)
    local h = LH.SLIDER * k
    local dis = it.host and not M.auth
    local v = S[it.k]
    local adjust = function(dir)
        if hostBlocked(it) or dir == 0 then return end
        setValue(it.k, clamp(math.floor((v + dir * it.step) / it.step + 0.5) * it.step, it.min, it.max))
    end
    if focusable(x, y, w, h, adjust) then drawFocus(x, y, w, h, k) end
    local hv = hov(x, y, w, h)
    local vt = string.format(it.fmt, it.scale100 and v * 100 or v)
    gText(it.label, x, y + 12 * k, dis and T.off or (hv and T.white or T.text), fs, nil, nil, nil, w - UI.textW(vt, fs, true) - 10 * k)
    gText(vt, x + w, y + 12 * k, dis and T.off or T.green, fs, 1, 0.5, true)
    local ty, th = y + 32 * k, (hv and 5 or 4) * k
    local frac = M.tween("sl" .. it.k, clamp((v - it.min) / (it.max - it.min), 0, 1), 20)
    gRect(x, ty, w, th, T.ctrl, 1)
    gRect(x, ty, math.max(1, w * frac), th, dis and T.greenDk or T.green, 1)
    local kw, kh = 6 * k, 14 * k
    gRect(x + w * frac - kw * 0.5, ty + th * 0.5 - kh * 0.5, kw, kh, dis and T.off or T.white, 1, 1 * k)
    hit(x - 6 * k, ty - 10 * k, w + 12 * k, th + 20 * k, function()
        if hostBlocked(it) then return end
        local f = clamp((Mouse.x - x) / w, 0, 1)
        setValue(it.k, clamp(math.floor((it.min + f * (it.max - it.min)) / it.step + 0.5) * it.step, it.min, it.max))
    end)
end


local function drawSeg(it, x, y, w, k, fs)
    local opts = type(it.opts) == "function" and it.opts() or it.opts
    local dis = it.host and not M.auth
    local yy = y
    if it.label then gText(it.label, x, yy + 11 * k, dis and T.off or T.text, fs); yy = yy + LH.SEGLABEL * k end
    local cols, gap = it.cols, 6 * k
    local bw = (w - gap * (cols - 1)) / cols
    local bh = LH.SEGROW * k - 6 * k
    local cur = 1
    for i, o in ipairs(opts) do if o[1] == S[it.k] then cur = i end end
    local adjust = function(dir)
        if hostBlocked(it) then return end
        local i = ((cur - 1 + (dir == 0 and 1 or dir)) % #opts) + 1
        setValue(it.k, opts[i][1])
    end
    local totalH = math.ceil(#opts / cols) * LH.SEGROW * k
    if focusable(x, yy, w, totalH, adjust) then drawFocus(x, yy, w, totalH - 6 * k, k) end
    for i, o in ipairs(opts) do
        local bx, by = x + ((i - 1) % cols) * (bw + gap), yy + math.floor((i - 1) / cols) * LH.SEGROW * k
        local sel, hv = (i == cur), hov(bx, by, bw, bh)
        gCell(bx, by, bw, bh, sel, hv, k)
        gText(o[2], bx + bw * 0.5, by + bh * 0.5, o[3] or sel and T.green or (hv and T.text or T.dim), math.max(8, fs - 2), 0.5, 0.5, sel, bw - 8 * k)
        hit(bx, by, bw, bh, function() if not hostBlocked(it) then setValue(it.k, o[1]) end end)
    end
end

local function drawChips(it, x, y, w, k, fs)
    local yy = y
    if it.label then gText(it.label, x, yy + 11 * k, T.text, fs); yy = yy + LH.SEGLABEL * k end
    local cols, gap = it.cols, 6 * k
    local bw = (w - gap * (cols - 1)) / cols
    local bh = LH.SEGROW * k - 6 * k
    for i, c in ipairs(it.items) do
        local cx = x + ((i - 1) % cols) * (bw + gap)
        local cy = yy + math.floor((i - 1) / cols) * LH.SEGROW * k
        local on = S[c.k] and true or false
        local hv = hov(cx, cy, bw, bh)
        gRect(cx, cy, bw, bh, on and (c.col or T.green) or (hv and T.ctrlHov or T.cardEdge), 1, 2 * k)
        gRect(cx + 1, cy + 1, bw - 2, bh - 2, hv and T.ctrl or T.field, 1, 2 * k)
        gText(c.label, cx + bw * 0.5, cy + bh * 0.5, on and (c.col or T.green) or T.dim, math.max(8, fs - 2), 0.5, 0.5, nil, bw - 8 * k)
        local flip = function() setValue(c.k, not S[c.k]) end
        if focusable(cx, cy, bw, bh, flip) then drawFocus(cx, cy, bw, bh, k) end
        hit(cx, cy, bw, bh, flip)
    end
end

local function drawButton(it, x, y, w, k, fs)
    local h = LH.BUTTON * k - 6 * k
    local dis = (it.host and not M.auth) or it.disabled
    local adjust = function(dir) if not hostBlocked(it) and not it.disabled and dir ~= -1 then it.fn() end end
    if focusable(x, y, w, h, adjust) then drawFocus(x, y, w, h, k) end
    local hv = hov(x, y, w, h) and not dis
    local acc = dis and T.off or (it.style == "danger" and T.red or T.green)
    local p = M.tween("bt" .. (it.id or it.label), hv and 1 or 0, 24)
    if it.style == "solid" and not dis then
        gRect(x, y, w, h, acc, 1, 2 * k)
        gRect(x, y, w, h, T.white, 0.18 * p, 2 * k)
        gText(it.label, x + w * 0.5, y + h * 0.5, T.field, fs, 0.5, 0.5, true, w - 10 * k)
    else
        gRect(x, y, w, h, acc, 1, 2 * k)
        gRect(x + 1, y + 1, w - 2, h - 2, T.field, 1, 2 * k)
        if p > 0.01 then gRect(x + 1, y + 1, w - 2, h - 2, acc, 0.16 * p, 2 * k) end
        gText(it.label, x + w * 0.5, y + h * 0.5, acc, fs, 0.5, 0.5, true, w - 10 * k)
    end
    hit(x, y, w, h, function() adjust(0) end)
end
M.drawButton = drawButton

local function drawItem(it, x, y, w, k, fs)
    if it.t == "toggle" then drawToggle(it, x, y, w, k, fs)
    elseif it.t == "slider" then drawSlider(it, x, y, w, k, fs)
    elseif it.t == "seg" then drawSeg(it, x, y, w, k, fs)
    elseif it.t == "chips" then drawChips(it, x, y, w, k, fs)
    elseif it.t == "button" then drawButton(it, x, y, w, k, fs)
    elseif it.t == "draw" then it.fn(x, y, w, k, fs)
    else
        for i, l in ipairs(M.textLines(it)) do gText(l, x, y + (LH.TEXT * 0.5 + (i - 1) * LH.LINE) * k, T.dim, math.max(8, fs - 1)) end
    end
end

local function drawCard(c, x, y, w, h, k, fs)
    gRect(x, y, w, h, T.cardEdge, 1, 3 * k)
    gRect(x + 1, y + 1, w - 2, h - 2, T.card, 1, 3 * k)
    gRect(x + 1, y + 1, w - 2, 2 * k, T.green, 0.85)
    gText(c.title, x + 18 * k, y + 22 * k, T.text, math.max(8, fs - 1), 0, 0.5, true)
    gRect(x + 18 * k, y + 36 * k, w - 36 * k, 1, T.cardEdge, 1)
    local yy = y + LH.CARD_HEAD * k
    for _, it in ipairs(c.items) do
        drawItem(it, x + 18 * k, yy, w - 36 * k, k, fs)
        yy = yy + itemHeight(it) * k
    end
end

------------------------------------------------------------------------------
-- Keybinds tab
------------------------------------------------------------------------------
local function keyLabel(name)
    if name == nil or name == "" then return "None" end
    local b = BINDKEYS[name]
    return b and b.label or name
end
M.keyLabel = keyLabel

UI.keyLabel = keyLabel
local function bindStateText(f)
    if f.kind == "bool" then return S[f.id] and "ON" or "OFF", S[f.id] end
    if f.kind == "action" then return "press", false end
    if f.kind == "held" then
        if not isBound(f.id) then return "no key", false end
        return S.aimOn and (BIND.on[f.id] and "ON" or "ready") or "off in Combat", S.aimOn and BIND.on[f.id] or false
    end
    if not isBound(f.id) then return "always", true end
    local on = BIND.on[f.id] and true or false
    return on and ("ON " .. string.format(f.fmt, S[f.id])) or "OFF", on
end

function M.bar(x, y, h, k)                                       -- scroll bar of M.scroll: a click jumps there
    local size = math.max(24 * k, h * h / (h + M.scrollMax))
    local hv = hov(x - 6 * k, y, 20 * k, h)
    gRect(x, y, 8 * k, h, T.field, 1, 2 * k)
    gRect(x, y + (h - size) * M.scroll / M.scrollMax, 8 * k, size, hv and T.green or T.ctrlHov, 1, 2 * k)
    hit(x - 6 * k, y, 20 * k, h, function() M.scrollTo(clamp((Mouse.y - y - size * 0.5) / math.max(1, h - size), 0, 1) * M.scrollMax) end)
end
-- fixed head and help, the rows between them scroll
local function drawKeysTab(cx, cy, cw, ch, k, fs)
    drawCard({ title = "KEYBINDS", items = {} }, cx, cy, cw, ch, k, fs)
    local x, right = cx + 18 * k, cx + cw - 32 * k
    local colKey, colMode, colShow, colState = x + 216 * k, x + 348 * k, x + 508 * k, right
    local sfs = math.max(8, fs - 2)
    local cfs = math.max(8, fs - 1)
    gText("KEY", colKey, cy + 21 * k, T.dim, sfs, 0, 0.5, true)
    gText("MODE", colMode, cy + 21 * k, T.dim, sfs, 0, 0.5, true)
    gText("SHOW", colShow, cy + 21 * k, T.dim, sfs, 0, 0.5, true)
    gText("STATE", colState, cy + 21 * k, T.dim, sfs, 1, 0.5, true)
    local rh, kh = 36 * k, 26 * k
    local top, bottom = cy + 40 * k, cy + ch - 86 * k
    M.scrollMax = math.max(0, #BINDABLE * rh + 8 * k - (bottom - top))
    M.scrollTo(M.scroll)
    G.clip = { top, bottom }
    local y = top + 4 * k - M.scroll
    for i, f in ipairs(BINDABLE) do
        local cyy, ky = y + rh * 0.5, y + (rh - kh) * 0.5
        local dis, bound = f.host and not M.auth, isBound(f.id)
        local hv = hov(cx, y, cw - 26 * k, rh)
        if hv then gRect(cx + 8 * k, y + 1, cw - 34 * k, rh - 2, T.ctrl, 0.35, 2 * k) end
        if i > 1 then gRect(x, y, right - x, 1, T.cardEdge, 1) end
        gText(f.name .. (dis and "  (host)" or ""), x, cyy, dis and T.off or (hv and T.white or T.text), fs, nil, nil, nil, colKey - x - 10 * k)
        local kw = 116 * k
        local capturing = (M.capture == f.id)
        local startCapture = function() if M.capture == f.id then M.capture = nil else M.capture = f.id end end
        local foc = focusable(colKey, ky, kw, kh, function(dir) if dir ~= -1 then startCapture() end end)
        gCell(colKey, ky, kw, kh, capturing or foc, hov(colKey, ky, kw, kh), k)
        local blink = (math.floor(os.clock() * 2) % 2 == 0)
        local klbl = capturing and (blink and "Press a key..." or "") or keyLabel(S["key_" .. f.id])
        gText(klbl, colKey + kw * 0.5, cyy, capturing and T.green or (bound and T.text or T.off), cfs, 0.5, 0.5, bound, kw - 8 * k)
        hit(colKey, ky, kw, kh, startCapture)
        local mw = 68 * k
        for m, lbl in ipairs({ "Toggle", "Hold" }) do
            local bx = colMode + (m - 1) * (mw + 6 * k)
            local sel = (S["kmode_" .. f.id] == m)
            gCell(bx, ky, mw, kh, sel, hov(bx, ky, mw, kh), k)
            gText(lbl, bx + mw * 0.5, cyy, sel and T.green or T.dim, cfs, 0.5, 0.5, nil, mw - 6 * k)
            hit(bx, ky, mw, kh, function() S["kmode_" .. f.id] = m; saveSoon() end)
        end
        focusable(colMode, ky, mw * 2 + 6 * k, kh, function() S["kmode_" .. f.id] = (S["kmode_" .. f.id] == 1) and 2 or 1; saveSoon() end)
        -- in the keybind panel or not; pale while the feature has no key
        local show, tw, th = S["kshow_" .. f.id], 36 * k, 18 * k
        local flip = function() S["kshow_" .. f.id] = not S["kshow_" .. f.id]; saveSoon() end
        local fs2 = focusable(colShow, ky, tw, kh, flip)
        local p, kn = M.tween("ks" .. f.id, show and 1 or 0, 22), th - 6 * k
        gRect(colShow, cyy - th * 0.5, tw, th, show and (bound and T.green or T.greenDk) or ((fs2 or hov(colShow, ky, tw, kh)) and T.ctrlHov or T.ctrl), 1, 3 * k)
        gRect(colShow + 3 * k + p * (tw - kn - 6 * k), cyy - kn * 0.5, kn, kn, show and T.field or T.knobOff, 1, 2 * k)
        if fs2 then gRect(colShow, cyy + th * 0.5 + 2 * k, tw, 2 * k, T.green, 1) end
        hit(colShow - 4 * k, ky, tw + 8 * k, kh, flip)
        local st, on = bindStateText(f)
        gRect(colShow + tw + 18 * k, cyy - 3 * k, 6 * k, 6 * k, on and T.green or T.off, 1, 1 * k)
        gText(st, colState, cyy, on and T.green or T.dim, cfs, 1, 0.5, true, colState - colShow - tw - 32 * k)
        y = y + rh
    end
    G.clip, M.focusMove = nil, nil
    gRect(x, bottom, cw - 36 * k, 1, T.cardEdge, 1)
    if M.scrollMax > 0 then M.bar(cx + cw - 18 * k, top + 6 * k, bottom - top - 12 * k, k) end
    y = bottom + 6 * k
    if M.capture then                                            -- keys that can't be pressed here: click them
        local cols, gap = 8, 4 * k
        local bw, bh = (cw - 36 * k - gap * 7) / cols, 20 * k
        for i, name in ipairs(KEYS.pick) do
            local bx = x + ((i - 1) % cols) * (bw + gap)
            local by = y + 4 * k + math.floor((i - 1) / cols) * (bh + gap)
            local fn = function() M.captureKey(name, true) end
            gCell(bx, by, bw, bh, false, hov(bx, by, bw, bh), k)
            gText(keyLabel(name), bx + bw * 0.5, by + bh * 0.5, T.text, math.max(8, fs - 3), 0.5, 0.5, nil, bw - 6 * k)
            hit(bx, by, bw, bh, fn)
        end
        return
    end
    gText("Click a KEY box, then press any key or click one of the list.  Backspace = clear,  Esc = cancel.",
          x, y + 12 * k, T.dim, math.max(8, fs - 2), nil, nil, nil, cw - 36 * k)
    gText("Keys work while the menu is closed.", x, y + 48 * k, T.dim, math.max(8, fs - 2), nil, nil, nil, cw - 36 * k)
    gText("Sliders with a key are only active while their key is ON; the slider sets the strength.",
          x, y + 30 * k, T.dim, math.max(8, fs - 2), nil, nil, nil, cw - 36 * k)
end


------------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------------
local function renderMenu(now)
    if not G.built then return end
    now = now or os.clock()
    M.dt = clamp(now - (M.lastNow or now), 0, 0.1)
    M.lastNow = now
    local vis
    if M.open then
        vis = M.ease(M.openT, 0.18, now)
    elseif M.closeT and S.menuAnim and now - M.closeT < 0.10 then
        vis = 1 - clamp((now - M.closeT) / 0.10, 0, 1)
    else
        if G.shown then hideGui() end
        M.closeT = nil
        return
    end
    if G.drag then G.wx, G.wy = Mouse.x - G.drag.dx, Mouse.y - G.drag.dy end
    local k = S.menuSize / 13
    local W, Hmax, side, head, foot = 960 * k, 850 * k, 184 * k, 74 * k, 34 * k
    if not G.wx then G.wx, G.wy = 80, 80 end
    local tabId = TABS[M.tab].id
    local least = (92 + #TABS * 46 + 70) * k                     -- the tab names must fit
    local most = math.max(least, math.min(Hmax, (Cam.h or 1080) / (Cam.scale or 1) - 40))      -- never taller than the screen
    local cards, wantH = nil, tabId == "keys" and most or Hmax
    M.scrollMax = 0
    if tabId ~= "keys" and tabId ~= "items" then
        cards = cardsFor(tabId)
        local col = { 0, 0 }
        for _, c in ipairs(cards) do
            local i = (col[1] <= col[2]) and 1 or 2
            col[i] = col[i] + cardHeight(c) * k + 14 * k
        end
        M.fullH = (head + math.max(col[1], col[2]) + foot) / k + 32
        local full = head + 32 * k + math.max(col[1], col[2]) + foot
        wantH = clamp(full, least, most)
        M.scrollMax = math.max(0, full - wantH)
        M.scrollTo(M.scroll)
    end
    local H = M.tween("winH", wantH, 16)
    local x0, y0 = G.wx, G.wy + (1 - vis) * 14 * k
    local fs = S.menuSize
    local sfs = math.max(8, fs - 3)

    M.win = { x0, y0, W, H }
    gBegin()
    G.alpha = vis
    gRect(x0, y0, W, H, T.winEdge, 1, 3 * k)
    gRect(x0 + 1, y0 + 1, W - 2, H - 2, T.winBg, 0.98, 3 * k)
    gRect(x0 + 1, y0 + 1, side, H - 2, T.side, 1, 3 * k)
    gRect(x0 + side, y0 + 1, 1, H - 2, T.cardEdge, 1)
    gRect(x0 + 1, y0 + 1, W - 2, 2 * k, T.green, 1)

    local lg = 34 * k
    local lx, ly = x0 + 20 * k, y0 + 22 * k
    gRect(lx, ly, lg, lg, T.green, 1, 2 * k)
    gText("IC", lx + lg * 0.5, ly + lg * 0.5, T.field, fs, 0.5, 0.5, true)
    gText("TRAINER", lx + lg + 12 * k, ly + 11 * k, T.text, fs, 0, 0.5, true)
    gText("v" .. VERSION, lx + lg + 12 * k, ly + 26 * k, T.dim, sfs)

    local ty0, tstep, th = y0 + 92 * k, 46 * k, 38 * k
    local indY = M.tween("tabInd", ty0 + (M.tab - 1) * tstep, 20)
    gRect(x0 + 12 * k, indY, side - 24 * k, th, T.greenBg, 1, 2 * k)
    gRect(x0 + 12 * k, indY, 3 * k, th, T.green, 1)
    for i, tab in ipairs(TABS) do
        local ty = ty0 + (i - 1) * tstep
        local active = (i == M.tab)
        local hv = hov(x0, ty, side, th)
        local hp = M.tween("tabHov" .. i, (hv and not active) and 1 or 0, 24)
        if hp > 0.01 then gRect(x0 + 12 * k, ty, side - 24 * k, th, T.ctrl, 0.7 * hp, 2 * k) end
        gText(tab.name, x0 + 30 * k + hp * 3 * k, ty + th * 0.5, active and T.green or (hv and T.text or T.dim), fs, 0, 0.5, active)
        if focusable(x0, ty, side, th, function(dir) if dir == 0 then switchTab(i - M.tab) else switchTab(dir) end end) then
            gRect(x0 + 12 * k, ty, side - 24 * k, th, T.green, 0.10, 2 * k)
        end
        hit(x0, ty, side, th, function() switchTab(i - M.tab) end)
    end

    local my = y0 + H - 58 * k
    gRect(x0 + 12 * k, my, side - 24 * k, 40 * k, T.card, 1, 2 * k)
    gRect(x0 + 24 * k, my + 17 * k, 6 * k, 6 * k, M.auth and T.green or T.warn, 1, 1 * k)
    gText(M.auth and "Host / Solo" or "Client", x0 + 38 * k, my + 13 * k, M.auth and T.green or T.warn, sfs + 1, 0, 0.5, true)
    gText(M.auth and "all features" or "host-only features off", x0 + 38 * k, my + 28 * k, T.dim, math.max(7, sfs - 1), nil, nil, nil, side - 54 * k)

    local hx0 = x0 + side + 26 * k
    gText(TABS[M.tab].name, hx0, y0 + 32 * k, T.text, fs + 8, 0, 0.5, true)
    gText(TABS[M.tab].title, hx0, y0 + 56 * k, T.dim, sfs + 1)
    if S.profile ~= "" then
        local pw, ph = 190 * k, 26 * k
        local px, py = x0 + W - pw - 24 * k, y0 + 24 * k
        local phv = hov(px, py, pw, ph)
        gCell(px, py, pw, ph, false, phv, k)
        gText("Profile: " .. S.profile, px + pw * 0.5, py + ph * 0.5, phv and T.text or T.dim, sfs + 1, 0.5, 0.5, nil, pw - 12 * k)
        hit(px, py, pw, ph, function() switchTab(#TABS - M.tab) end)
    end
    gRect(x0 + side + 1, y0 + head, W - side - 2, 1, T.cardEdge, 1)
    hit(x0 + side, y0, W - side - 240 * k, head, function() G.drag = { dx = Mouse.x - G.wx, dy = Mouse.y - G.wy } end)

    local tv = M.ease(M.tabT, 0.20, now)
    G.alpha = vis * tv
    local cx, cy = x0 + side + 22 * k + (1 - tv) * 12 * k, y0 + head + 16 * k
    local cw, ch = W - side - 44 * k, H - head - foot - 30 * k
    if tabId == "keys" then
        drawKeysTab(cx, cy, cw, ch, k, fs)
    elseif tabId == "items" then
        UI.ITM.draw(cx, cy, cw, ch, k, fs)
    else
        local gap = 14 * k
        local bar = M.scrollMax > 0
        local colW = (cw - gap - (bar and 8 * k or 0)) / 2
        local top, bottom = y0 + head + 2, y0 + H - foot - 1
        if bar then G.clip = { top, bottom } end
        local colY = { cy - M.scroll, cy - M.scroll }
        if not bar then colY = { cy, cy } end
        for _, c in ipairs(cards) do
            local h = cardHeight(c) * k
            local i = (colY[1] <= colY[2]) and 1 or 2
            drawCard(c, cx + (i - 1) * (colW + gap), colY[i], colW, h, k, fs)
            colY[i] = colY[i] + h + gap
        end
        G.clip, M.focusMove = nil, nil
        if bar then M.bar(x0 + W - 18 * k, top + 8 * k, bottom - top - 16 * k, k) end
    end
    G.alpha = vis

    local fy = y0 + H - foot
    gRect(x0 + side + 1, fy, W - side - 2, 1, T.cardEdge, 1)
    local fmid = fy + foot * 0.5
    local rx, rw = x0 + side + 22 * k, 130 * k
    local rhv = hov(rx, fy + 4 * k, rw, foot - 8 * k)
    gText("Reload trainer", rx, fmid, rhv and T.green or T.dim, sfs, 0, 0.5, true)
    hit(rx, fy + 4 * k, rw, foot - 8 * k, function() reloadTrainer() end)
    local right = G.drag and "Click to place the window" or
        string.format("FPS %d   |   trainer %.1f ms   |   INSERT to hide   |   drag the header to move", math.floor(G.fps + 0.5), UI.profMs or 0)
    gText(right, x0 + W - 22 * k, fmid, T.dim, sfs, 1, 0.5, nil, W - side - 190 * k)

    gEnd()
    G.alpha = 1
    G.shown = true
end

local function onMenuClick()
    if not M.open then return end
    if G.drag then G.drag = nil; saveSoon(); return end
    if UI.hbClick and UI.hbClick() then return end
    for i = #G.hits, 1, -1 do
        local h = G.hits[i]
        if inRect(Mouse.x, Mouse.y, h.x, h.y, h.w, h.h) then
            local ok, err = pcall(h.fn, 0)
            if not ok then logErr("click", err) end
            return
        end
    end
end


------------------------------------------------------------------------------
-- Input (key callbacks only change Lua state or queue game-thread work)
------------------------------------------------------------------------------
local function restoreGameInput(pc)
    local wbl = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    if M.prevCursor then
        pcall(function() wbl:SetInputMode_GameAndUIEx(pc, nil, 0, false, false) end)
        pcall(function() pc.bShowMouseCursor = true end)
    else
        pcall(function() wbl:SetInputMode_GameOnly(pc, false) end)
        pcall(function() pc.bShowMouseCursor = false end)
    end
    M.prevCursor = false
end

local function applyMenuInput(open)
    onGameThread(function()
        local pc = getPC()
        if not pc then return end
        pcall(function() pc:SetIgnoreMoveInput(open) end)
        pcall(function() pc:SetIgnoreLookInput(open) end)
        if open then
            local ok, cur = pcall(function() return pc.bShowMouseCursor end)
            M.prevCursor = ok and cur == true
            if S.mouseMenu then
                pcall(function() StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):SetInputMode_UIOnlyEx(pc, nil, 0, false) end)
                pcall(function() pc.bShowMouseCursor = true end)
            end
        else
            restoreGameInput(pc)
        end
    end)
end

function toggleMenu()
    M.open = not M.open
    if M.open then M.openT, M.closeT = os.clock(), nil else M.closeT = os.clock() end
    FC.menuOpen = M.open
    M.capture, G.drag = nil, nil
    applyMenuInput(M.open)
end

function switchTab(d)
    M.capture = nil
    if d ~= 0 then M.tabT = os.clock() end
    M.tab = ((M.tab - 1 + d) % #TABS) + 1
    M.focus, M.scroll = 0, 0
end

local function keyMove(d) if M.open then M.keyQ[#M.keyQ + 1] = { move = d } end end
local function keyAdjust(dir) if M.open then M.keyQ[#M.keyQ + 1] = { adjust = dir } end end

local function processKeys()
    if #M.keyQ == 0 then return end
    local q = M.keyQ
    M.keyQ = {}
    for _, a in ipairs(q) do
        local n = #G.focus
        if a.move then
            if n > 0 then M.focus = clamp(M.focus + a.move, 1, n); M.focusMove = true end
        elseif a.adjust then
            local f = G.focus[M.focus]
            if f then
                local ok, err = pcall(f.adjust, a.adjust)
                if not ok then logErr("key adjust", err) end
            end
        end
    end
end

-- text fields: profile name (Settings), waypoint name (Navigation)
local function typeChar(ch)
    if not M.open then return end
    local tid = TABS[M.tab].id
    local field = (tid == "settings" and "profName") or (tid == "nav" and "markName") or (tid == "items" and "itemName") or nil
    if not field then return end
    local v = M[field]
    if ch == "\b" then v = v:sub(1, -2)
    elseif ch == "\127" then v = ""
    elseif ch == "\n" then
        if field == "itemName" then return end                       -- the search runs while typing
        if field == "profName" then if v ~= "" then SET.save(v) end
        else local n = v; onGameThread(function() WP.add(n) end) end
        v = ""
    elseif #v < 24 and not (ch == " " and v == "") then v = v .. (#v == 0 and ch:upper() or ch) end
    M[field] = v
end

local keyHandlers = {}

function M.unhold(id)
    BIND.on[id], BIND.down[id] = nil, nil
end
local function captureKey(name, picked)
    local id = M.capture
    M.capture = nil
    if name == "ESCAPE" then return end
    if name == "BACKSPACE" and not picked then
        S["key_" .. id] = ""; M.unhold(id)
        toast(BINDABLE_BY_ID[id].name .. ": key cleared")
    elseif BINDKEYS[name] then
        S["key_" .. id] = name; M.unhold(id)
        toast(BINDABLE_BY_ID[id].name .. " -> " .. BINDKEYS[name].label)
    else
        toast("That key opens the menu"); return
    end
    saveSoon()
end
M.captureKey = captureKey

local function fireToggles(name)
    local msgs = {}
    for _, f in ipairs(BINDABLE) do
        if S["key_" .. f.id] == name and (S["kmode_" .. f.id] == 1 or f.kind == "action") then
            local on
            if f.kind == "action" then
                if f.id == "fcTeleport" then FC.tpReq = true end
                if f.id == "tpBack" then FC.backReq = true end
                if f.id == "tpCross" then FC.crossReq = true end
                if f.id == "addMark" then onGameThread(function() WP.add("") end) end
                if f.id == "sortInv" then withPawn(PM.sort) end
                if f.id == "repairNow" then UI.FIX.req = true end
            elseif f.kind == "bool" then
                setValue(f.id, not S[f.id]); on = S[f.id]
            else
                BIND.on[f.id] = not BIND.on[f.id]; on = BIND.on[f.id]
            end
            if f.kind ~= "action" and (f.kind ~= "held" or S.aimOn) then
                msgs[#msgs + 1] = f.name .. (f.words or { " ON", " OFF" })[on and 1 or 2] .. ((f.host and not M.auth) and " (host only)" or "")
            end
        end
    end
    if #msgs > 0 then toast(table.concat(msgs, "   ")) end
end

local function dispatchKey(name)
    if M.capture and name ~= "LEFT_MOUSE_BUTTON" then captureKey(name); return end
    if not M.open and BINDKEYS[name] then fireToggles(name) end
    for _, fn in ipairs(keyHandlers[name] or {}) do
        local ok, err = pcall(fn)
        if not ok then logErr("key " .. name, err) end
    end
end

local function bind(keyName, fn)
    if keyHandlers[keyName] == nil then
        local kk = Key and Key[keyName]
        if kk == nil then log("key %s not available, binding skipped", tostring(keyName)); return end
        keyHandlers[keyName] = {}
        RegisterKeyBind(kk, function()
            local ok, err = pcall(dispatchKey, keyName)
            if not ok then logErr("dispatch " .. keyName, err) end
        end)
    end
    if fn then table.insert(keyHandlers[keyName], fn) end
end

bind(KEYS.menu, function() if not M.capture then toggleMenu() end end)
bind(KEYS.menuAlt, function() if not M.capture then toggleMenu() end end)
bind("UP_ARROW", function() keyMove(-1) end)
bind("DOWN_ARROW", function() keyMove(1) end)
bind("PAGE_UP", function() if M.open and TABS[M.tab].id == "items" then UI.ITM.scroll(-(UI.ITM.rows or 1)) else keyMove(-5) end end)
bind("PAGE_DOWN", function() if M.open and TABS[M.tab].id == "items" then UI.ITM.scroll(UI.ITM.rows or 1) else keyMove(5) end end)
bind("LEFT_ARROW", function() keyAdjust(-1) end)
bind("RIGHT_ARROW", function() keyAdjust(1) end)
bind("RETURN", function()
    local tid = M.open and TABS[M.tab].id
    if tid == "items" and M.focus == 0 then if UI.ITM.sel then UI.ITM.give(UI.ITM.sel) end return end
    if (tid == "settings" and M.profName ~= "") or (tid == "nav" and M.markName ~= "") then typeChar("\n") else keyAdjust(0) end
end)
bind("LEFT_MOUSE_BUTTON", function() if M.open then M.click = true end end)
bind("BACKSPACE", function() typeChar("\b") end)
bind("DEL", function() typeChar("\127") end)
bind("ESCAPE")
for c = string.byte("A"), string.byte("Z") do local ch = string.char(c); bind(ch, function() typeChar(ch:lower()) end) end
for i, w in ipairs({ "ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE" }) do
    bind(w, function() typeChar(tostring(i - 1)) end)
end
bind("SPACE", function() typeChar(" ") end)
for name, b in pairs(BINDKEYS) do if not b.poll then bind(name) end end

-- Hold mode: ask the game every frame whether the key is held
local function pollHoldKeys(pc)
    if M.open or not pc then return end
    local seen = nil
    for _, f in ipairs(BINDABLE) do
        local kn = S["key_" .. f.id]
        local pk = BINDKEYS[kn]
        if pk and pk.poll and (S["kmode_" .. f.id] == 1 or f.kind == "action") and not (seen and seen[kn]) then     -- press of a key UE4SS has no name for
            seen = seen or {}
            seen[kn] = true
            local fk = { KeyName = FName(pk.fkey) }
            local ok, d = pcall(function() if pk.wheel then return pc:WasInputKeyJustPressed(fk) end return pc:IsInputKeyDown(fk) end)
            d = ok and d == true
            if d and not pk.was then fireToggles(kn) end
            pk.was = d
        end
        if kn ~= "" and S["kmode_" .. f.id] == 2 and f.kind ~= "action" and BINDKEYS[kn] then
            local ok, down = pcall(function() return pc:IsInputKeyDown({ KeyName = FName(BINDKEYS[kn].fkey) }) end)
            down = ok and down == true
            if BIND.down[f.id] ~= down then
                BIND.down[f.id] = down
                if f.kind == "bool" then setValue(f.id, down) else BIND.on[f.id] = down end
            end
        end
    end
end

------------------------------------------------------------------------------
-- Main loop
------------------------------------------------------------------------------
local session = { pawnAddr = nil, since = 0, lastEsp = 0, lastFrameT = nil }

-- pawn swap inside one world (respawn). oldPawn = the previous pawn, only when it is still alive.
local function resetWorldState(oldPawn)
    ESP.forget()
    session.char, session.charAddr, session.oldMount, session.gapAt, ESP.mount, ESP.me2 = nil, nil, false, nil, nil, nil
    if FC.on then                                                -- died or swapped while flying: the controller still ignores input
        FC.on = nil
        local pc = getPC()
        if pc then
            pcall(function() pc:SetIgnoreMoveInput(false) end)
            pcall(function() pc:SetIgnoreLookInput(false) end)
            pcall(function() if valid(FC.old) then FC.old:K2_DestroyActor() end end)
        end
        FC.old = nil
    end
    if oldPawn then pcall(PM.restore, oldPawn) end
    PM.f = {}
    HUD.reset()
    VIS.cams, VIS.camAt, VIS.fcam = nil, nil, nil                               -- the camera of the old character
    for _, f in ipairs(VIS.FX) do VIS.off_[f] = nil end          -- parts of the old pawn; fog and clouds stay remembered
    FC.cam, FC.loc, FC.body, FC.pend, FC.block = nil, nil, nil, nil, nil
    SHOT.forget()
    S.freecam = false
    if UI.alive() then UI.hideWorld() end
end

-- Riding: the controller takes over the animal, so the pawn changes twice (getting on and off). Both
-- actors were in the world long before, so there is no wait and the ESP lists stay. The character
-- itself (session.char) keeps being used for stats, weapon, bonuses and screen effects.
-- returns the pawn to work with, and the character
function session.isMount(a) return a ~= nil and UI.isA(a, className(a), "IcarusMountCharacter") end
function session.charOk()
    local c = session.char
    if not c or not valid(c) or UI.dying(c) then return false end
    local st = UI.sub(c, "ActorState")
    return st ~= nil and tonumber(st.CurrentAliveState) == 0
end
function session.ride(pawn, now)
    if pawn then
        session.gapAt = nil
        if session.isMount(pawn) then return pawn, session.charOk() and session.char or nil end
        return pawn, nil
    end
    -- no pawn although the character lives: the moment of getting on or off. Go on with the
    -- character for 2 s, or as long as it sits on an animal.
    if not session.ready or not session.charOk() then session.gapAt = nil; return nil end
    if not session.gapAt then session.gapAt, session.gapNext, session.gapSit = now, 0, false end
    if now >= session.gapNext then
        session.gapNext = now + 0.5
        local ok, par = pcall(function() return session.char:GetAttachParentActor() end)
        session.gapSit = ok and valid(par) and session.isMount(par) or false
        if session.gapSit then logOnce("rideNoPawn", "mount: riding without an own pawn, trainer goes on with the character") end
    end
    if session.gapSit or now - session.gapAt < 2 then return session.char, nil end
    return nil
end
-- the pawn changed to or from an animal: everything stays, only the values of the old pawn go back
function session.rideSwap(old, pawn, on)
    if valid(old) and not UI.dying(old) then pcall(PM.restore, old) end
    PM.f = {}
    FC.pend = nil
    log("mount: %s (%s), ESP stays on", on and "riding" or "got off", className(on and pawn or old))
end

-- A menu of the game (inventory, map, talents, Esc) is open: the game shows the mouse cursor. The
-- trainer's own menu shows it too and does not count, so the ESP stays visible while you set it up.
function session.gameMenu(pc, now)
    if M.open then session.cursor = nil; return false end
    local cur = UI.yes(pc.bShowMouseCursor)
    if cur ~= session.cursor then
        local first = session.cursor == nil and not cur          -- the trainer's own menu was just closed
        session.cursor = cur
        if not first then session.menuLogs = (session.menuLogs or 0) + 1 end
        if not first and session.menuLogs <= 12 then
            local w = UI.sub(UI.host, "UMG_MainMenu")
            local ok, vis = pcall(function() return w and w:IsVisible() end)
            log("game menu: cursor %s, main menu widget visible %s", tostring(cur), ok and tostring(vis) or "?")
        end
    end
    return S.hideInMenu and cur
end

local function menuFrame(pc, now)
    if M.open and pc then
        local ok, p = pcall(function() return wll():GetMousePositionOnViewport(pc) end)
        if ok and p and p.X then Mouse.x, Mouse.y = p.X * (UI.mk or 1), p.Y * (UI.mk or 1) end
    end
    if M.click then M.click = false; onMenuClick() end
    processKeys()
    renderMenu(now)
end

function UI.coordDraw()
    if not (S.freecam and FC.loc and Cam.w) then
        if UI.coordLabel then hideEl(UI.coordLabel) end
        return
    end
    if not UI.coordLabel then UI.coordLabel = newLabel(13, 0, Z.hud) end
    setLabel(UI.coordLabel, string.format("FREECAM  %.0f, %.0f, %.0f m", FC.loc.X / 100, FC.loc.Y / 100, FC.loc.Z / 100), T.green, Cam.w * 0.5 / (Cam.scale or 1), 24)
end

UI.prof, UI.profFrames, UI.profAt, UI.profMs = {}, 0, nil, 0
function UI.timed(name, fn, ...)
    local t0 = os.clock()
    local ok, err = pcall(fn, ...)
    local dt = os.clock() - t0
    UI.prof[name] = (UI.prof[name] or 0) + dt
    UI.profWorst = UI.profWorst or {}
    if dt > (UI.profWorst[name] or 0) then UI.profWorst[name] = dt end
    UI.frameMs = (UI.frameMs or 0) + dt
    if not ok then logErr(name, err) end
end
function UI.profFrame(now)
    UI.profFrames = UI.profFrames + 1
    if (UI.frameMs or 0) > (UI.worstMs or 0) then UI.worstMs = UI.frameMs end
    UI.frameMs = 0
    UI.profAt = UI.profAt or now
    if now - UI.profAt < 10 then return end
    local list, total = {}, 0
    for k, v in pairs(UI.prof) do
        local ms = v * 1000 / UI.profFrames
        total = total + ms
        list[#list + 1] = { k, ms }
    end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    local parts = {}
    for i = 1, math.min(6, #list) do parts[#parts + 1] = string.format("%s %.2f", list[i][1], list[i][2]) end
    local wl = {}
    for k, v in pairs(UI.profWorst or {}) do wl[#wl + 1] = { k, v * 1000 } end
    table.sort(wl, function(a, b) return a[2] > b[2] end)
    local wp = {}
    for i = 1, math.min(3, #wl) do wp[#wp + 1] = string.format("%s %.1f", wl[i][1], wl[i][2]) end
    log("perf: trainer %.2f ms/frame (worst frame %.2f ms: %s) over %d frames | %s", total, (UI.worstMs or 0) * 1000,
        table.concat(wp, ", "), UI.profFrames, table.concat(parts, ", "))
    UI.profWorst = {}
    UI.worstMs = 0
    UI.profMs = total
    UI.prof, UI.profFrames, UI.profAt = {}, 0, now
end

-- World change. Runs inside the engine's LoadMap, where the old world's objects may already be
-- half destroyed, and pcall can't catch a native crash. So: NO game call in here, not even
-- IsValid. Only drop every reference to an object of the old world.
function UI.onMapChange(why)
    log("world change (%s): old references dropped, trainer paused", tostring(why or "?"))
    UI.mapLoadAt, UI.mapArm, UI.leaving = os.clock(), true, nil
    PM.mineLeave(os.clock())
    UI.CHOP.leave(os.clock())
    UI.FIX.leave()
    UI.ITM.leave(os.clock())
    UI.FX.leave(os.clock())
    UI.LST.leave()
    UI.JAM.leave()
    cache.pc = nil
    UI.dropQueue()
    session.oldPawn, session.pawnAddr, session.level, session.hideAt = nil, "map-change", nil, nil
    session.char, session.charAddr, session.ready, session.oldMount, session.gapAt = nil, nil, false, false, nil
    ESP.mount, ESP.me2, UI.hidden, session.cursor = nil, nil, nil, nil
    ESP.forget()
    ESP.pnames, ESP.mem = {}, {}
    FC.cam, FC.loc, FC.back, FC.menuOpen, FC.tpReq, FC.backReq = nil, nil, nil, false, false, false
    S.freecam = false
    PM.f, PM.ws, PM.pull, PM.wsBase = {}, nil, nil, nil
    PM.bs, PM.over, PM.heavy, PM.H, PM.moving, PM.ot, PM.otAt, PM.pullOwn = nil, 1, nil, {}, false, false, nil, nil
    UI.AIM.key, UI.AIM.next = nil, 0
    UI.AIM.onBody, UI.AIM.through = nil, nil
    UI.AIM.proof, UI.AIM.want, UI.AIM.hist, UI.AIM.pingAt = nil, nil, nil, nil
    FC.body, FC.pend, FC.block, FC.crossReq, FC.on, FC.old = nil, nil, nil, false, nil, nil
    SHOT.forget()
    UI.GUN.A, UI.GUN.T, UI.GUN.proof, UI.GUN.next, UI.GUN.mem = nil, nil, nil, 0, {}
    VIS.forget()
    HUD.reset()
    HUD.logged, HUD.clock, HUD.box = nil, nil, nil
    WP.key, WP.keyAt, WP.title = nil, 0, "?"
    M.open, M.closeT, M.click, M.capture, M.prevCursor = false, nil, false, nil, false
    UI.ready = false
    UI.host, UI.tree, UI.root, UI.canvas, UI.toast, UI.coordLabel, UI.hud = nil, nil, nil, nil, nil, nil, nil
    UI.bars, UI.fcYou, UI.fcStart, UI.shotLabel, UI.atkL = nil, nil, nil, nil, nil
    UI.allText, UI.bgBrush, UI.textKey, UI.canvasW, UI.mk, UI.measKey = {}, nil, nil, nil, nil, nil
    UI.labels, UI.dots, UI.marks, UI.mdots, UI.lines = {}, {}, {}, {}, {}
    GP.rects, GP.texts, GP.ri, GP.ti = {}, {}, 0, 0
    UI.PIC.reset()
    G.built, G.shown, G.drag, G.hits = false, false, nil, {}
end
pcall(function()
    if type(RegisterLoadMapPreHook) == "function" then RegisterLoadMapPreHook(function() pcall(UI.onMapChange, "LoadMap") end) end
end)

-- The game's own "back to the station" call: pause before the world is taken down. If the world
-- is still the same after CFG.LEAVE_SEC (leaving failed), the trainer carries on.
function UI.hookLeave()
    if type(RegisterHook) ~= "function" then return end
    for _, path in ipairs({ "/Script/Icarus.IcarusPlayerControllerSurvival:MapTravelBackToHab" }) do
        local ok, err = pcall(RegisterHook, path, function()
            if not UI.leaving then log("leaving the world (%s): trainer paused", path:match(":(.+)$")) end
            UI.leaving = os.clock()
        end)
        if not ok then log("hook %s failed: %s", path, tostring(err)) end
    end
end
UI.hookLeave()


-- actor already marked for destruction (still "valid", but game calls on it are not safe)
function UI.dying(a)
    local ok, d = pcall(function() return a.bActorIsBeingDestroyed end)
    return ok and (d == true or d == 1)
end

local function gameTick()
    local now = os.clock()
    -- a blocking load can take longer than the pause itself: count from the first frame after it
    if UI.mapArm then UI.mapArm, UI.mapLoadAt = false, now end
    if UI.mapLoadAt then
        if now - UI.mapLoadAt < 3 then return end
        UI.mapLoadAt = nil
        log("trainer resumed after the world change")
    end
    if UI.leaving then
        if now - UI.leaving < CFG.LEAVE_SEC then return end
        UI.leaving = nil
        log("still in the same world, trainer resumed")
    end

    local pc = getPC()
    if pc and UI.dying(pc) then pc = nil end
    if pc then                                   -- the controller's level: a new one = a new world, even without the LoadMap hook
        local okL, lv = pcall(function() return addr(pc:GetOuter()) end)
        if okL and lv then
            if session.level and session.level ~= lv then UI.onMapChange("new level"); return end
            session.level = lv
        end
    end
    if session.lastFrameT and now > session.lastFrameT then G.fps = G.fps * 0.95 + (1 / (now - session.lastFrameT)) * 0.05 end
    session.lastFrameT = now

    if #queue > 0 then
        local q = queue
        queue = {}
        for _, fn in ipairs(q) do
            local ok, err = pcall(fn)
            if not ok then logErr("queued", err) end
        end
    end
    if SET.saveDue and now >= SET.saveDue then SET.saveDue = nil; pcall(saveSettings) end

    local pawn = pc and getPawn(pc) or nil
    if pawn and UI.dying(pawn) then pawn = nil end
    local rider
    if pc then pawn, rider = session.ride(pawn, now) end
    local pa = pawn and addr(pawn) or nil
    if pa ~= session.pawnAddr then
        local old = session.oldPawn
        local quick = pa and session.ready and old and pa ~= session.oldAddr and not S.freecam and not FC.on
            and (rider ~= nil or (session.oldMount and session.char ~= nil and pa == session.charAddr))
        session.pawnAddr = pa
        if quick then
            session.rideSwap(old, pawn, rider ~= nil)
            session.oldPawn, session.oldAddr, session.lostAt, session.hideAt = pawn, pa, nil, nil
        elseif pa then
            session.since, session.ready = now, false
            -- give the old pawn its values back only if it was just swapped out and is alive
            local old = session.oldPawn
            local swapped = old and pa ~= session.oldAddr and now - (session.lostAt or now) < 2
            if pa ~= session.oldAddr or not old then
                resetWorldState(swapped and valid(old) and not UI.dying(old) and old or nil)
            end
            session.oldPawn, session.oldAddr, session.lostAt, session.hideAt = pawn, pa, nil, nil
            log("new player pawn, waiting %ds before starting", CFG.GRACE_SEC)
        else                                     -- dead, loading or leaving: only stop, no calls on the old pawn
            session.since, session.ready = now, false
            HUD.reset()
            ESP.forget()
            FC.cam, FC.loc, S.freecam = nil, nil, false
            session.lostAt, session.hideAt = now, now + 0.5
            log("no player pawn (menu / loading)")
        end
    end
    if not pawn or (now - session.since) < CFG.GRACE_SEC then
        if session.hideAt and pc and now >= session.hideAt then
            session.hideAt = nil
            if UI.alive() then UI.hideWorld() end
        end
        if pc and UI.alive() and (M.open or G.shown) then pcall(menuFrame, pc, now) end
        return
    end

    -- the in-game HUD is the "really playing" signal: nothing is changed before it exists
    if not UI.alive() then
        UI.ready = false
        if now >= UI.nextTry then
            UI.nextTry = now + 3
            local ok, res, msg = pcall(UI.build)
            if not ok then logErr("overlay", res)
            elseif not res and msg ~= UI.failMsg then UI.failMsg = msg; log("overlay: %s", msg) end
        end
        if not UI.ready then return end
    end

    local me = rider or pawn
    session.ready, session.oldMount = true, rider ~= nil
    if not rider and not session.isMount(pawn) then session.char, session.charAddr = pawn, pa end
    ESP.mount, ESP.me, ESP.me2 = rider and pawn or nil, pa, rider and session.charAddr or nil

    M.auth = hasAuth(pawn)
    UI.timed("holdKeys", pollHoldKeys, pc)
    UI.timed("player", PM.tick, pawn, now, M.auth, me)
    UI.timed("interact", PM.interact, me)
    if PM.otAt and now - PM.otAt < 2 and not M.auth then PM.pullCheck(now, PM.over, "pullOwn", "overweight as client") end
    UI.timed("boost", PM.boostTick, pc, me, now)
    if UI.CUR.check then UI.timed("currency", UI.CUR.tick, now) end
    UI.timed("chop", UI.CHOP.tick, pc, me, now)
    UI.timed("miner", PM.mineTick, pc, me, now)
    VIS.fcam = FC.cam
    UI.timed("world", VIS.tick, pc, me, now, M.auth)
    UI.timed("gameSpeed", PM.worldTick, pc, now, M.auth)
    UI.timed("shot", SHOT.tick, pc, me, now)
    UI.timed("prospect", WP.world, pc, now)
    UI.timed("measure", UI.measure, pc)
    UI.timed("freecam", FC.tick, pc, pawn, now)
    UI.timed("aim", UI.AIM.tick, pc, pawn, now)
    UI.timed("weapon", UI.GUN.tick, me, now)
    UI.timed("jam", UI.JAM.tick, me, now)
    UI.timed("repair", UI.FIX.tick, pc, me, now)
    UI.timed("items", UI.ITM.tick, pc, me, now)
    UI.timed("list", UI.LST.tick)
    UI.timed("effects", UI.FX.tick, pc, me, now)
    UI.applyTextSize()

    UI.timed("esp.scan", ESP.step, pc, pawn, now)
    ESP.statLog(now)
    if S.espFps == 0 or now - session.lastEsp >= (1 / S.espFps) - 0.0005 then
        session.lastEsp = now
        Cam.ok = false
        pcall(Cam.update, pc)
        local hidden = session.gameMenu(pc, now)
        if hidden ~= UI.hidden then
            UI.hidden = hidden
            if hidden then UI.hideWorld(); ESP.nextBox, HUD.box = 0, nil end
        end
        if not hidden then
            UI.timed("esp.draw", ESP.draw, now)
            UI.timed("marks", WP.draw)
            UI.timed("coords", UI.coordDraw)
        end
    end
    UI.timed("info", HUD.tick, pc, me, now)

    if M.open or G.shown then
        local ok, err = pcall(menuFrame, pc, now)
        if not ok then logErr("menu", err) end
    end
    UI.profFrame(now)

    local TT = UI.toast
    if pendingToast then
        TT.tb:SetText(FText(pendingToast))
        TT.tb:SetColorAndOpacity(color(1, 0.75, 0.35, 1))
        TT.until_ = now + 3
        pendingToast = nil
        showEl(TT)
    elseif TT.shown and now > TT.until_ then
        hideEl(TT)
    end
end

local function safeTick()
    local ok, err = pcall(gameTick)
    if not ok then logErr("tick", err) end
end

if type(LoopInGameThreadAfterFrames) == "function" and EngineTickAvailable ~= false then
    local ok, err = pcall(function() FRAME.handle = LoopInGameThreadAfterFrames(1, safeTick) end)
    FRAME.hook = ok
    if not ok then log("LoopInGameThreadAfterFrames failed: %s", tostring(err)) end
end
if not FRAME.hook then
    local busy, busySince = false, 0
    LoopAsync(CFG.FALLBACK_MS, function()
        local now = os.clock()
        if busy and now - busySince > 2 then busy = false end
        if not busy then
            busy, busySince = true, now
            ExecuteInGameThread(function() safeTick(); busy = false end)
        end
        return false
    end)
end

-- Safe self-reload: undo our changes, stop our loop first, then restart only this mod
reloadTrainer = function()
    log("reloading trainer...")
    saveSettings()
    local pc = getPC()
    if M.open and pc then
        pcall(function() pc:SetIgnoreMoveInput(false) end)
        pcall(function() pc:SetIgnoreLookInput(false) end)
        restoreGameInput(pc)
    end
    M.open = false
    local pawn = getPawn(pc)
    S.freecam = false
    if pc and pawn then pcall(FC.stop, pc, pawn) end
    if pawn then pcall(PM.restore, pawn) end
    local me = ESP.mount and session.charOk() and session.char or pawn
    if me then pcall(UI.GUN.restore, me) end
    if me and me ~= pawn then pcall(PM.restore, me) end
    VIS.fcam = nil                                               -- destroyed with the freecam above
    if pc and me then pcall(VIS.restore, pc, me) end
    if pc and PM.ws then pcall(PM.worldTick, pc, os.clock() + 100, false, true) end
    pcall(UI.hideWorld)
    pcall(hideGui)
    pcall(function() UI.root:RemoveChild(UI.canvas) end)
    UI.ready = false
    if FRAME.handle and type(CancelDelayedAction) == "function" then pcall(CancelDelayedAction, FRAME.handle) end
    if type(ClearAllDelayedActions) == "function" then pcall(ClearAllDelayedActions) end
    FRAME.handle = nil
    if type(RestartCurrentMod) == "function" then RestartCurrentMod()
    else log("RestartCurrentMod not available in this UE4SS build - restart the game to reload") end
end

if type(ICT_TEST) == "table" then ICT_TEST.ESP, ICT_TEST.S, ICT_TEST.HUD, ICT_TEST.FC, ICT_TEST.SHOT, ICT_TEST.M, ICT_TEST.BIND, ICT_TEST.UI, ICT_TEST.PM = ESP, S, HUD, FC, SHOT, M, BIND, UI, PM end   -- mock tests only
log("IcarusTrainer %s loaded (%s). Press %s (or %s) for the menu.", VERSION, FRAME.hook and "per-frame" or "timer", KEYS.menu, KEYS.menuAlt)
