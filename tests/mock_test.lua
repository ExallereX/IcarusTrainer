-- IcarusTrainer mock test: lua5.4 tests/mock_test.lua   (runs on a copy in tests/out/run/)
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local E = dofile(HERE .. "/mock.lua")
E.src = HERE .. "/../trainer/IcarusTrainer/"
local RUN = HERE .. "/out/run/IcarusTrainer/"
E.echo = os.getenv("VERBOSE") ~= nil
E.setup()
local passed = 0
local function check(cond, msg)
    if not cond then
        io.write("\n--- visible texts ---\n" .. E.shown():gsub("|", "\n") .. "\n--- log tail ---\n")
        for i = math.max(1, #E.logs - 25), #E.logs do io.write(E.logs[i]) end
        error("FAIL: " .. msg, 2)
    end
    passed = passed + 1
end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 0.01) end
local function errors() for _, l in ipairs(E.logs) do if l:find("ERROR") then return l end end return nil end
-- any global the trainer creates or reads by mistake
ICT_TEST = {}
local allowed = { AST_TEST = true }
setmetatable(_G, { __newindex = function(_, k) error("new global " .. tostring(k), 2) end, __index = function(_, k) error("unknown global " .. tostring(k), 2) end })

E.load(RUN, "menuAnim = false\n")
E.tick(130)
check(not errors(), tostring(errors()))
check(E.root.children[1]:GetFName():ToString() == "MainScaleBox", "game widget removed")
for _, c in ipairs(E.root.children) do check(c:GetFName():ToString() ~= "ICT_Canvas_1_1", "old overlay not removed") end
check(E.logHas("overlay attached to UMG_UserInterface_C"), "overlay not attached")
E.tick(200)
local T = ICT_TEST
local function menu(tab) E.press("INS"); E.tick(3); if tab then E.clickText("^" .. tab .. "$"); E.tick(3) end end
local function close() E.press("INS"); E.tick(3) end
local function toggle(label) local w = assert(E.find("^" .. label .. "$"), "no toggle " .. label); E.click(w.slotRef.pos.X + 2, w.slotRef.pos.Y); E.tick(3) end

-- ESP ----------------------------------------------------------------------
local s = E.shown()
check(s:find("Conifer Wolf  Lv 14  50%%  30m"), "wolf label")
check(s:find("Old Grumpy  Lv 22  100%%  taming 25%%"), "epic name / taming progress")
check(not s:find("Dead Wolf"), "dead creature shown")
check(s:find("Speedy %(Moa%)"), "tame name")
check(s:find("Trader  Lv 1"), "plain NPC")
check(s:find("Buddy"), "friend"); check(not s:find("Me  "), "own character shown")
check(s:find("|Iron  41m"), "iron ore"); check(s:find("|Gold  46m"), "gold ore")
check(not s:find("Stone  4"), "stone is off by default")
check(not s:find("Copper"), "mined rock shown"); check(not s:find("Titanium"), "pooled actor shown")
check(s:find("Deep Platinum  840 left  201m"), "deep ore")
check(s:find("Exotics  150 left"), "exotics")
check(s:find("Cave  150m"), "cave"); check(s:find("Enzyme geyser"), "geyser")
check(s:find("YOUR DROPSHIP  4001m"), "own dropship at any range"); check(s:find("YOUR GRAVE"), "own grave")
check(s:find("Stick  15m"), "dropped item"); check(not s:find("Axe") and not s:find("Bow"), "worn or carried item shown")
check(not s:find("Deer"), "corpses are off by default")
check(#E.touched == 0, "optional property of another class used: " .. tostring(E.touched[1]))
-- colours: hunting creature red, tame green
local function colOf(p) return E.find(p).col end
check(colOf("Conifer Wolf  Lv")[2] < 0.1 and colOf("Speedy")[2] > 0.9, "creature colours")

-- far rocks: known ore at a mined / live position is not doubled, unknown ones are "Ore rock"
local _, rocks = E.shown():gsub("Ore rock", "")
check(rocks == 3, "far rocks: " .. rocks .. " of 3")
check(E.logHas("far ores: 2 foliage descriptions, 1 turn into voxel ores: ft_rock_metal_01"), "foliage types")
check(E.trees.reads == 0, "tree instances read")
-- walking away: the iron actor is gone, its rock is remembered by name; the mined one stays away
E.byClass.VoxelResource = {}
E.tick(200)
s = E.shown()
check(s:find("Iron  41m"), "remembered ore type"); check(not s:find("Copper"), "mined rock came back")
E.byClass.VoxelResource = { E.iron, E.gold, E.stone, E.minedV, E.pooled }
E.tick(200)

-- searches are spaced, one per frame, and an expensive one is repeated less often
do
    local last, seen = nil, {}
    for _, q in ipairs(E.searches) do
        if q[1] ~= "PlayerController" then
            check(not (last and q[2] - last < 0.149), "two searches within " .. (last and q[2] - last or 0))
            last = q[2]
        end
    end
    local old = FindAllOf
    local n = 0
    rawset(_G, "FindAllOf", function(c) if c == "IcarusNPCCharacter" then n = n + 1; E.t = E.t + 0.1 end; return old(c) end)
    E.tick(620)                                       -- 31 s: 0.1 s x 150 = one search per 15 s
    rawset(_G, "FindAllOf", old)
    check(n <= 4, "expensive search repeated " .. n .. " times in 31 s")
    E.tick(700)
end

-- menu: every tab, ore chip, ranges
menu()
for _, t in ipairs({ "ESP Style", "Info", "Player", "Navigation", "World", "Keybinds", "Settings", "Visuals" }) do E.clickText("^" .. t .. "$"); E.tick(3) end
check(not errors(), tostring(errors()))
E.clickText("^Gold$"); close(); E.tick(30)
check(not E.shown():find("Gold  46m") and E.shown():find("Iron  41m"), "gold chip")
menu(); E.clickText("^Gold$"); E.clickText("^Stone$"); close(); E.tick(30)
check(E.shown():find("Gold  46m") and E.shown():find("Stone  42m"), "chips back on")
menu(); E.clickText("^Corpses$"); close(); E.tick(150)
check(E.shown():find("Deer corpse  18m"), "corpse chip")

-- info panel ---------------------------------------------------------------
s = E.shown()
check(s:find("Oxygen") and s:find("50%%") and s:find("13:05") and s:find("Conifer"), "stats panel")
check(s:find("21 / 7"), "temperature")
for i = 1, 70 do E.st.OxygenLevel = E.st.OxygenLevel - 2; E.tick(20) end          -- 2 per second, 360 left
s = E.shown()
check(s:find("|3 min|"), "time left (360 / 2 per s = 3 min)")
E.st.OxygenLevel = 1000; E.tick(20)
check(not E.shown():find("|3 min|"), "refill must restart the measurement")
-- creature card
check(s:find("60 / 120") and s:find("|YOU|") and s:find("|Lv 14|"), "creature card")
E.camRot.Yaw = 90; E.tick(10)
check(not E.shown():find("60 / 120"), "card stays when looking away")
E.camRot.Yaw = 0; E.tick(10)
-- move the panel with the menu open
menu("World")
do
    local x, y = 30, 1080 * 0.32 + 40
    T.S.infoX, T.S.infoY = 1200, 700; E.tick(5)
    E.click(1210, 720); E.click(1310, 820)
    check(near(T.S.infoX, 1300, 1) and near(T.S.infoY, 800, 1), "panel not moved: " .. T.S.infoX .. "," .. T.S.infoY)
    T.S.infoX, T.S.infoY = -1, -1
end
close()

-- player: host ------------------------------------------------------------
menu("Player")
toggle("Keep oxygen full"); toggle("Keep water full"); toggle("Keep stamina full")
E.st.OxygenLevel, E.st.WaterLevel, E.st.Stamina = 10, 20, 5
E.tick(10)
check(E.st.OxygenLevel == 1000 and E.st.WaterLevel == 300 and E.st.Stamina == 100, "refill")
check(E.st.Health == 150, "health touched while off")
T.S.speed, T.S.jump, T.S.reach, T.S.timeScale = 2, 1.5, 3, 2
E.tick(10)
check(E.mv.MaxWalkSpeed == 800 and E.mv.JumpZVelocity == 630 and E.me.InteractionTraceDistance == 900 and E.me.CustomTimeDilation == 2, "multipliers")
E.mv.MaxWalkSpeed = 300; E.tick(10)                      -- the game sets a new base (weight)
check(E.mv.MaxWalkSpeed == 600, "game change not taken as the new base: " .. E.mv.MaxWalkSpeed)
E.clickText("^Weight$"); E.clickText("^Sort backpack$"); E.tick(3)
check(E.proxy.sorted and E.proxy.sorted[1] == E.me.BackpackInventory and E.proxy.sorted[2] == 1, "sort request")
-- client: back to the game's values, nothing written, reach stays
E.AUTH = false; E.tick(10)
check(E.mv.MaxWalkSpeed == 300 and E.mv.JumpZVelocity == 420 and E.me.CustomTimeDilation == 1, "client keeps multiplied movement")
check(E.me.InteractionTraceDistance == 900, "reach is local")
E.st.OxygenLevel = 10; E.tick(20)
check(E.st.OxygenLevel == 10, "client refilled oxygen")
E.AUTH = true; E.tick(10)
T.S.speed, T.S.jump, T.S.reach, T.S.timeScale, T.S.keepOxygen, T.S.keepWater, T.S.keepStamina = 1, 1, 1, 1, false, false, false
E.tick(10)
check(E.mv.MaxWalkSpeed == 300 and E.me.InteractionTraceDistance == 300, "values not back at x1")
close()

-- world -------------------------------------------------------------------
menu("World")
T.S.fov = 110; E.tick(15); check(E.pc.fov == 110, "fov")
E.me.bIsAiming = true; E.tick(3); check(E.pc.fov == 0, "fov lock while aiming")
E.me.bIsAiming = false; E.tick(3); check(E.pc.fov == 110, "fov after aiming")
T.S.fov = 0; E.tick(15); check(E.pc.fov == 0, "fov released")
toggle("Fullbright")
check(E.spawns[1].__class == "PostProcessVolume" and E.spawns[1].bUnbound and E.spawns[1].Settings.AutoExposureBias == 2.5 and E.spawns[2].__class == "PointLight", "fullbright")
toggle("Fullbright"); check(E.spawns[1].destroyed and E.spawns[2].destroyed, "fullbright off")
E.sky.VolumetricCloud.bVisible = false                      -- the game's own setting: must stay off
toggle("No fog / sandstorm haze"); toggle("No clouds"); toggle("No cold, heat, damage and water effects"); E.tick(30)
check(not E.sky.ExponentialHeightFog.bVisible and not E.sky.PostProcess_SandStorm.bEnabled and not E.me.PostProcess_Cold.bEnabled, "view effects")
toggle("No fog / sandstorm haze"); toggle("No clouds"); toggle("No cold, heat, damage and water effects"); E.tick(30)
check(E.sky.ExponentialHeightFog.bVisible and E.sky.PostProcess_SandStorm.bEnabled and E.me.PostProcess_Cold.bEnabled, "view effects back")
check(not E.sky.VolumetricCloud.bVisible, "clouds switched on although the game had them off")
E.clickText("^Noon$", 0); E.tick(3); check(E.tod.hour == 12, "noon")
T.S.todScale = 4; E.tick(5); check(near(E.tod.TimeScale, 4), "day speed")
T.S.todScale = 1; E.tick(5); check(near(E.tod.TimeScale, 1), "day speed back")
E.AUTH = false; E.tick(3); E.clickText("^Night$", 0); E.tick(3); check(E.tod.hour == 12, "client changed the time")
E.AUTH = true; close()

-- navigation --------------------------------------------------------------
menu("Navigation")
E.type("ore spot"); E.press("RETURN"); E.tick(5)
check(E.logHas("Waypoint added: Ore spot"), "waypoint")
E.me.loc = E.vec(-5000, 0, 0); E.tick(5)
E.clickText("^Go$", 0); E.tick(5)
check(near(E.me.loc.X, 0) and near(E.me.loc.Z, 100), "teleport to waypoint")
E.me.loc = E.vec(0, 0, 0)
toggle("Freecam"); close(); E.tick(3)
check(E.viewTarget == E.spawned and E.pc.ignoreMove == 1, "freecam on")
E.held.W = true; E.tick(20); E.held.W = false
check(E.spawned.loc.X > 900, "freecam flies"); check(E.shown():find("FREECAM"), "freecam line")
E.traceHit = E.vec(1000, 0, -200)
menu(); E.clickText("^Teleport to freecam$", 0); E.tick(5); close()
check(near(E.me.loc.Z, -50) and E.viewTarget == E.me and E.pc.ignoreMove == 0, "teleport to freecam")
menu(); E.clickText("^Teleport back$", 0); E.tick(5); close(); check(near(E.me.loc.Z, 0), "teleport back")
-- death marker, once
E.me.loc = E.vec(1000, 200, 0); E.st.CurrentAliveState = 1; E.tick(20); E.tick(20)
E.st.CurrentAliveState = 0; E.tick(20)
E.me.loc = E.vec(0, 0, 0); E.tick(5)
check(E.shown():find("%[Last death%]  10m"), "death marker")
local f = io.open(RUN .. "markers.txt"); local mk = f:read("a"); f:close()
check(mk:find("Last death|PID%-1|1000") and select(2, mk:gsub("Last death", "")) == 1, "death marker file")
-- another prospect has its own list
E.gameState.ReplicatedActiveProspect = { ProspectID = E.str("PID-2"), LobbyName = E.str(""), ProspectDTKey = E.str("Olympus") }
E.tick(220); check(not E.shown():find("Last death") and E.logHas("prospect: Olympus"), "waypoints of another prospect")

-- keybinds, profiles, reload ------------------------------------------------
E.press("F6"); E.tick(30); check(not E.shown():find("Conifer Wolf  Lv"), "F6 off"); E.press("F6"); E.tick(150)
check(E.shown():find("Conifer Wolf  Lv"), "F6 on")
menu("Settings"); E.type("mine"); E.press("RETURN"); E.tick(5); check(E.find("^ACTIVE$"), "profile"); close()
T.S.speed, T.S.noFog, T.S.todScale, T.S.fullbright = 2, true, 3, true; E.tick(40)
check(E.mv.MaxWalkSpeed == 600 and not E.sky.ExponentialHeightFog.bVisible, "before reload")
menu(); E.clickText("^Reload trainer$"); E.tick(1)
check(E.restarted and E.mv.MaxWalkSpeed == 300 and E.sky.ExponentialHeightFog.bVisible and near(E.tod.TimeScale, 1) and E.spawns[#E.spawns].destroyed, "reload leaves changes behind")
check(not errors(), tostring(errors()))
check(#E.touched == 0, tostring(E.touched[1]))
io.write(string.format("ALL %d CHECKS PASSED\n", passed))
