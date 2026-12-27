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

check(not s:find("Normal") and not s:find("77 left"), "row suffix or hidden deposit shown")
check(E.logHas("deposits in range: .*1 x BP_MetaDeposit_C Exotic hidden"), "deposit overview")
-- names are read once per rock; a mined rock disappears, another rock at the same address is read again
do
    local n, row = 0, E.gold.VoxelSetupRow
    E.gold.VoxelSetupRow = setmetatable({}, { __index = function(_, k) n = n + 1; return row[k] end })
    E.tick(400); check(n == 0, "ore name read again: " .. n); E.gold.VoxelSetupRow = row
    E.iron.VoxelState.bIsFullyMined = 1; E.tick(250); check(not E.shown():find("|Iron"), "mined rock stays")
    E.iron.VoxelState.bIsFullyMined = 0; E.iron.VoxelSetupRow = E.row("Lithium_Normal"); E.iron.loc = E.vec(4100, 1000, 0); E.tick(250)
    check(E.shown():find("|Lithium  42m"), "new rock keeps the old name")
    E.iron.VoxelSetupRow = E.row("Metal_Normal"); E.iron.loc = E.vec(4000, 1000, 0); E.tick(250)
end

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
check(s:find("26%.8 / 25%.4 C"), "temperature")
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
T.M.scrollTo(9999); E.tick(3); E.clickText("^Weight$"); E.clickText("^Sort backpack$"); E.tick(3)
check(E.proxy.sorted and E.proxy.sorted[1] == E.me.BackpackInventory and E.proxy.sorted[2] == 1, "sort request")
-- client: back to the game's values, nothing written, reach stays
E.AUTH = false; E.tick(10)
check(E.mv.MaxWalkSpeed == 300 and E.mv.JumpZVelocity == 420 and E.me.CustomTimeDilation == 1, "client keeps multiplied movement")
check(E.me.InteractionTraceDistance == 900, "reach is local")
check(E.regs[E.me] == 900 and E.regs[E.bow] == 800 and E.pc.regCalls == 1, "reach not registered (or more than once)")
check(E.logHas("reach: trace distance 900 registered"), "reach not in the log")
E.me.CachedActiveInteractableHit = { bBlockingHit = 1, Distance = 610 }; E.tick(10)
check(E.logHas("reach works: usable object at 610"), "far object not reported")
-- hold time and wait between pick-ups: own side, so as a client too
T.S.holdTime = 0.2; E.me.NextAllowedInteractTime = 77.5; E.tick(10)
check(near(E.me.InteractHoldTime, 0.1) and near(E.me.AltInteractHoldTime, 0.16), "hold time: " .. E.me.InteractHoldTime)
check(E.me.NextAllowedInteractTime == 77.5, "wait cleared although it is off")
T.S.noWait = true; E.tick(1); check(E.me.NextAllowedInteractTime == 0 and E.logHas("pick%-up wait cleared"), "wait not cleared")
E.me.NextAllowedInteractTime = 90; E.tick(1); check(E.me.NextAllowedInteractTime == 0, "second wait not cleared")
T.S.holdTime, T.S.noWait = 1, false; E.tick(10); check(near(E.me.InteractHoldTime, 0.5) and near(E.me.AltInteractHoldTime, 0.8), "hold time not back")
E.st.OxygenLevel = 10; E.tick(20)
check(E.st.OxygenLevel == 10, "client refilled oxygen")
E.AUTH = true; E.tick(10)
T.S.speed, T.S.jump, T.S.reach, T.S.timeScale, T.S.keepOxygen, T.S.keepWater, T.S.keepStamina = 1, 1, 1, 1, false, false, false
E.tick(10)
check(E.mv.MaxWalkSpeed == 300 and E.me.InteractionTraceDistance == 300, "values not back at x1")
check(E.regs[E.me] == 300, "registered reach not back at x1")
close()

-- world -------------------------------------------------------------------
menu("World")
T.S.fov = 110; E.tick(15); check(E.pc.fov == 110, "fov")
E.me.bIsAiming = true; E.tick(3); check(E.pc.fov == 0, "fov lock while aiming")
E.me.bIsAiming = false; E.tick(3); check(E.pc.fov == 110, "fov after aiming")
T.S.fov = 0; E.tick(15); check(E.pc.fov == 0, "fov released")
toggle("Fullbright")
check(E.spawns[1].__class == "PostProcessVolume" and E.spawns[1].bUnbound and E.spawns[1].Settings.AutoExposureBias == 2.5 and E.spawns[2].__class == "PointLight", "fullbright")
check(E.spawns[1].prioAtSpawn >= 10000 and E.spawns[1].Settings.bOverride_AutoExposureBias, "volume enters the world without its priority")
do local st = E.me.FPCamera.PostProcessSettings
    check(st.AutoExposureBias == 2.5 and st.ColorGamma.W > 1.1, "camera not brightened: " .. st.AutoExposureBias)
    st.AutoExposureBias = 0.3; E.tick(30); check(st.AutoExposureBias == 2.5, "the game's own exposure wins")
    toggle("Fullbright"); check(st.AutoExposureBias == 0.3 and st.bOverride_AutoExposureBias and not st.bOverride_ColorGamma and st.ColorGamma.W == 1, "camera not back")
end
check(E.spawns[1].destroyed and E.spawns[2].destroyed, "fullbright off")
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

-- 0.2.0 -------------------------------------------------------------------
E.gameState.ReplicatedActiveProspect = { ProspectID = E.str("PID-3"), LobbyName = E.str("x"), ProspectDTKey = E.str("x") }
E.tick(220)
local function lines() local n = 0; for _, w in ipairs(E.widgets) do if w.vis == 3 and w:GetFName():ToString():find("^ICT_Line") then n = n + 1 end end return n end
local function bars() local o = {}; for _, w in ipairs(E.widgets) do if w.vis == 3 and w:GetFName():ToString():find("^ICT_Bar") then o[#o + 1] = w end end return o end
local function only(t)          -- everything that draws lines off, then the wanted ones on
    for _, k in ipairs({ "npcBox", "plrBox", "npcBones", "plrBones", "weakSpots", "atkTimer", "movePred", "shotPath" }) do T.S[k] = false end
    for k, v in pairs(t or {}) do T.S[k] = v end
    E.tick(5)
end
local function off() E.camRot.Pitch = 0; E.ground, E.wall, E.traceHit = nil, nil, nil end
off(); E.me.loc = E.vec(0, 0, 0)

-- health bars: wolf 50 %, friend 25 %, live values between two scans, side style, off
only()
check(lines() == 0, "lines left: " .. lines())
check(#bars() == 2 * 5, "health bars: " .. #bars() .. " widgets (4 creatures + friend, 2 each)")
do
    local fill = {}
    for _, w in ipairs(bars()) do fill[#fill + 1] = w.slotRef.size.X end
    table.sort(fill); check(near(fill[1], 12) and near(fill[2], 24), "bar lengths")
    E.wolf.ActorState.Health = 30; E.tick(7)
    check(E.shown():find("Conifer Wolf  Lv 14  25%%"), "health is not live")
    E.wolf.ActorState.Health = 60; T.S.hpBar = 2; T.S.espHealth = 2; E.tick(7)
    check(E.shown():find("60/120"), "health points")
    local tall = 0
    for _, w in ipairs(bars()) do if w.slotRef.size.Y > 14 then tall = tall + 1 end end
    check(tall >= 6, "side bars: " .. tall)
    T.S.hpBar = 0; E.tick(5); check(#bars() == 0, "bars off"); T.S.hpBar, T.S.espHealth = 1, 1
end
-- bones: forearm stays, ear / twist / root go, hand hangs on the forearm; one list per mesh asset
only({ npcBones = true }); E.tick(200)
check(E.logHas("bones: SK_BP_NPC_Wolf_Character_C has 9 bones, 6 drawn in 5 lines") or E.logHas("bones: SK_BP_NPC_Wolf_Character_C has 9 bones, 7 drawn in 5 lines") , "bone list")
check(lines() == 5 * 4, "bone lines: " .. lines())
local calls = E.wolf.Mesh.numCalls; E.tick(300); check(E.wolf.Mesh.numCalls == calls, "bone list read again")
T.S.boneRange = 100; only({ plrBones = true }); E.tick(5); check(lines() == 5, "player bones: " .. lines())
T.S.boneRange = 20; E.tick(5); check(lines() == 0, "bone range"); T.S.boneRange = 60
-- weak spots
only({ weakSpots = true }); E.tick(10)
check(lines() == 10, "weak spot circle: " .. lines()); check(E.logHas("head area: BP_NPC_Wolf_Character_C %-> CriticalArea_Head\n"), "weak spot names")
-- attack timer: notify in an animation inside the montage (starts at 0.5 s), section ends at 3 s
only({ atkTimer = true })
E.wolf.Mesh.montage, E.wolf.Mesh.pos = E.montage("AM_Wolf_Bite", { 1.0 }, true), 0.3; E.tick(3)
check(E.shown():find("HIT 1%.[12]s"), "time to the hit"); check(E.find("HIT 1").col[2] < 0.1, "attack label not red")
E.wolf.Mesh.pos = 2.0; E.tick(3); check(E.shown():find("  ATTACK"), "after the hit")
E.wolf.Mesh.montage, E.wolf.Mesh.pos = E.horseMontage("zebra_Attack_Montage", "Impact", 0.9), 0.2; E.tick(3)
check(E.shown():find("HIT 0%.[67]s") and E.logHas("AnimNotify_PlayMontageNotify:Impact"), "hit moment of the horse")
E.wolf.Mesh.montage = E.horseMontage("zebra_Sleep_Montage", "Impact", 0.9); E.tick(3); check(not E.shown():find("HIT"), "sleeping horse attacks")
E.wolf.Mesh.montage = E.montage("AM_Wolf_Howl", {}, false); E.tick(3); check(not E.shown():find("ATTACK"), "howl shown as an attack")
E.wolf.Mesh.montage = nil; E.tick(3)
do -- the attack in the world: ring that closes in, countdown, also beside / behind you
    local function ring() local a, b = 1e9, -1e9; for _, w in ipairs(E.widgets) do if w.vis == 3 and w:GetFName():ToString():find("^ICT_Line") then a, b = math.min(a, w.slotRef.pos.X), math.max(b, w.slotRef.pos.X) end end return b - a end
    only({ atkTimer = true, atkRing = true }); E.camRot.Pitch = -10
    E.wolf.Mesh.montage, E.wolf.Mesh.pos = E.montage("AM_Wolf_Snap", { 1.0 }, true), 0.3; E.tick(5)
    check(E.find("^HIT 1%.%d$"), "no countdown on the creature"); check(lines() == 20, "ring: " .. lines())
    local far = ring(); E.wolf.Mesh.pos = 1.3; E.tick(5); check(ring() < far * 0.6, "ring does not close in: " .. far .. " " .. ring())
    check(E.logHas("attack shown: BP_NPC_Wolf_Character_C at %d+ m, on the creature"), "log")
    local wl = E.wolf.loc; E.wolf.loc = E.vec(-300, 50, 0); E.wolf.Mesh.pos = 0.9; E.tick(5)
    check(E.find("^Conifer Wolf  HIT 0%.%d$"), "attack from behind is not shown: " .. E.shown():sub(1, 300)); check(lines() == 0, "ring behind you")
    T.S.atkRing = false; E.tick(5); check(not E.find("^Conifer Wolf  HIT"), "switch off")
    T.S.atkRing = true; T.S.esp = false; E.tick(5); check(not E.find("HIT %d"), "shown although the ESP is off"); T.S.esp = true
    E.wolf.loc = wl; E.wolf.Mesh.montage = nil; E.tick(5); check(lines() == 0 and not E.find("HIT %d") and not E.find("^ATTACK$"), "attack over, mark still there"); E.camRot.Pitch = 0
end
-- movement: 5 m/s to the right for 2 s = 10 m; turning bends it
only({ movePred = true, moveSec = 2 })
check(lines() == 0, "standing creature has a line")
E.wolf.vel = E.vec(0, 500, 0); E.tick(5)
check(lines() == 8 + 2, "movement line: " .. lines())
do
    local far = 0
    for _, w in ipairs(E.widgets) do if w.vis == 3 and w:GetFName():ToString():find("^ICT_Line") then far = math.max(far, w.slotRef.pos.X) end end
    check(near(far, 960 + 960 / 3, 3), "end of the line: " .. far)            -- 10 m at 30 m distance, 90 deg view
end
E.wolf.vel = nil
-- shot path: nothing in the hand, bow idle, drawn, measured by the first shot
only({ shotPath = true }); E.ground = -160; E.camRot.Pitch = 5
check(lines() == 0, "path without a weapon")
E.inHand = E.bow; E.tick(20); check(lines() == 0, "path while not aiming")
E.fire.ChargePower = 0.5; E.tick(5)
check(lines() > 5 and E.shown():find("fire once to measure"), "unmeasured path")
E.tick(3)
do
    local arrow = E.actor("BP_Arrow_C", 500, 0, 40)
    local v = 75 * 60
    E.byClass.IcarusProjectileComponent = { E.U({ Velocity = E.vec(v * math.cos(math.rad(5)), 0, v * math.sin(math.rad(5))), ProjectileGravityScale = 0.5, GetOwner = function() return arrow end }, "IcarusProjectileComponent") }
    E.fire.LastFireTime = 5; E.fire.ChargePower = 0; E.tick(30)
    check(E.logHas("shot: BP_SkeletalItem_Longbow_C force 75%.0 %-> 4500 cm/s, gravity x0%.50"), "shot not measured")
    E.fire.ChargePower = 1; E.tick(5)
    local w = E.find("m  %d%.%ds"); check(w and not w.text:find("fire once"), "measured path")
    -- full draw 6000 cm/s, 5 deg up, g 490, from 0 down to -160: t = 2.38 s, 142 m
    local d, t = w.text:match("(%d+)m  ([%d%.]+)s"); check(near(tonumber(d), 142, 3) and near(tonumber(t), 2.4, 0.11), "landing point " .. w.text)
    E.byClass.IcarusProjectileComponent = nil
end
E.fire.ChargePower = 0; E.inHand = nil; off(); E.tick(20); check(lines() == 0 and not E.shown():find("fire once"), "path stays without a weapon")

-- whole game speed: host only, back to 1
T.S.worldSpeed = 2; E.tick(5); check(E.world == 2, "whole game speed")
E.world = 0.2; E.tick(30); check(E.world == 0.2, "the game's slow motion overwritten"); E.world = 1; E.tick(30); check(E.world == 2, "speed not set again")
T.S.worldSpeed = 1; E.tick(5); check(E.world == 1, "speed not back")
-- client: own side only; the server's value comes back afterwards
E.AUTH, E.world = false, 1; E.tick(5); T.S.worldSpeed = 1.5; E.tick(5)
check(E.world == 1.5 and E.logHas("whole game speed as client %(this side only%)"), "client game speed")
check(E.mv.MaxWalkSpeed == 300 and E.me.CustomTimeDilation == 1, "client movement values changed")
for i = 1, 330 do E.me.loc = E.vec(i * 10, 0, 0); E.tick(1) end
check(E.logHas("x1.5, set back by the server 0 times"), "pull-back counted while walking normally")
T.S.worldSpeed = 2; E.tick(1)
do local x = 0; for i = 1, 330 do x = x + 20; if i % 40 == 0 then x = x - 300 end; E.me.loc = E.vec(x, 0, 0); E.tick(1) end end
check(E.logHas("x2.0, set back by the server [5-9] times") and E.logHas("The server pulls you back"), "pull-back not reported")
E.me.loc = E.vec(0, 0, 0); T.S.worldSpeed = 1; E.tick(5); check(E.world == 1, "client speed not back")
E.world = 2; T.S.worldSpeed = 3; E.tick(5); check(E.world == 3, "over the host's value"); T.S.worldSpeed = 1; E.tick(5); check(E.world == 2, "host's speed not back: " .. E.world)
E.world = 1; E.AUTH = true; E.tick(5)

-- freecam: character input off, marker, start point, input back
T.S.freecam = true; E.tick(3)
check(not E.me.inputOn and E.me.BlockInputActions == true, "character input stays on")
check(E.shown():find("YOU  0m") or E.shown():find("YOU"), "body marker missing")
E.held.W = true; E.tick(60); E.held.W = false                       -- flies ahead: the body is behind the camera now
E.pc.PlayerCameraManager.GetCameraLocation = function() return E.vec(3000, 0, 0) end; E.tick(3)
check(E.find("^> YOU  30m <$"), "marker not at the screen edge")
do local w = E.find("^> YOU"); check(w.slotRef.pos.Y > 1000 or w.slotRef.pos.X < 60 or w.slotRef.pos.X > 1860, "marker position") end
check(not E.shown():find("START"), "start point although nothing moved")
E.me.loc = E.vec(0, 900, 0); E.tick(3); check(E.shown():find("START"), "start point missing"); E.me.loc = E.vec(0, 0, 0)
T.S.freecam = false; E.tick(3)
check(E.me.inputOn and E.me.BlockInputActions == false and E.pc.ignoreMove == 0, "input not back"); check(not E.shown():find("YOU  "), "marker stays")
E.pc.PlayerCameraManager.GetCameraLocation = function() return E.camAt or E.vec(0, 0, 0) end
-- dead while flying: the controller must not keep ignoring input
T.S.freecam = true; E.tick(3); E.pc.Pawn = nil; E.tick(5)
do
    local n = E.actor("BP_IcarusPlayerCharacterSurvival_C", 0, 0, 0, { ActorState = E.st, CharacterMovement = E.mv, CustomTimeDilation = 1.0, InteractionTraceDistance = 300 })
    n.HasAuthority = E.me.HasAuthority; E.pc.Pawn = n; E.tick(5)
    check(E.pc.ignoreMove == 0 and E.pc.ignoreLook == 0, "controller still ignores input after a death in freecam")
    E.pc.Pawn = E.me; E.me.inputOn = true; E.me.BlockInputActions = false; E.tick(330)
end

-- teleport to the crosshair: ground, wall, nothing, client accepted / refused / switched off
menu("Navigation")
E.ground = -200; E.camRot.Pitch = -10; E.tick(3); E.clickText("^Teleport to crosshair$", 0); E.tick(5)
check(near(E.me.loc.X, 200 / math.tan(math.rad(10)), 5) and near(E.me.loc.Z, -80, 1), "crosshair on the ground: " .. E.me.loc.X .. " " .. E.me.loc.Z)
E.me.loc = E.vec(0, 0, 0); E.camRot.Pitch = 0; E.wall = 2000; E.tick(3); E.clickText("^Teleport to crosshair$", 0); E.tick(5)
check(near(E.me.loc.X, 1930, 1) and near(E.me.loc.Z, -80, 1), "crosshair on a wall: " .. E.me.loc.X .. " " .. E.me.loc.Z)
E.me.loc = E.vec(0, 0, 0); E.wall, E.ground = nil, nil; local tps = E.me.tps
E.clickText("^Teleport to crosshair$", 0); E.tick(5); check(E.me.tps == tps and E.logHas("Nothing under the crosshair within 500 m"), "teleport into the sky")
E.AUTH = false; E.wall, E.ground = 2000, -200; E.tick(3)
E.clickText("^Teleport to crosshair$", 0); E.tick(30); check(near(E.me.loc.X, 1930, 1) and E.logHas("teleport as client: 0%.0 m from the target"), "client teleport")
E.me.loc = E.vec(0, 0, 0); E.clickText("^Teleport to crosshair$", 0); E.tick(5); E.me.loc = E.vec(0, 0, 0); E.tick(30)
check(E.logHas("The server put you back"), "refused teleport not reported")
T.S.tpAsk, E.serverOk, tps = true, true, E.me.tps; E.clickText("^Teleport to crosshair$", 0); E.tick(30)
check(near(E.me.loc.X, 1930, 1) and E.proxy.asked == 1 and E.me.tps == tps, "server request")
E.me.loc = E.vec(0, 0, 0); E.serverOk = false; E.clickText("^Teleport to crosshair$", 0); E.tick(30)
check(E.me.loc.X == 0 and E.logHas("The server refused the teleport"), "refused request not reported")
E.AUTH = true; E.clickText("^Teleport to crosshair$", 0); E.tick(5); check(E.proxy.asked == 2, "host sent a request"); E.AUTH = false; E.me.loc = E.vec(0, 0, 0)
T.S.tpAsk = false
T.S.tpClient = false; tps = E.me.tps; E.clickText("^Teleport to crosshair$", 0); E.tick(30); check(E.me.tps == tps, "switched off as a client")
T.S.tpClient = true; E.AUTH = true; off(); close(); E.me.loc = E.vec(0, 0, 0)
menu("Combat"); check(E.find("^ATTACK TIMER$"), "combat tab"); close()
only({ npcBox = true, plrBox = true, npcBones = true, plrBones = true, weakSpots = true, atkTimer = true, movePred = true, shotPath = true })
check(not errors(), tostring(errors()))


-- aim assist -----------------------------------------------------------------
do
    local S = T.S
    local function yawTo(x, y) return math.deg(math.atan(y, x)) end
    local function reset() E.ctrl = { Pitch = 0, Yaw = 0, Roll = 0 }; E.held.ThumbMouseButton = nil; E.tick(20); E.pc.turns = 0 end
    local w = E.wolf
    local old = w.loc
    w.loc = E.vec(3000, 300, 0)
    S.espCreature, S.esp, S.cardOn, S.shotPath = false, false, false, false
    S.aimPart, S.aimSmooth, S.aimCone, S.aimRange = 1, 0, 12, 80
    reset(); E.held.ThumbMouseButton = true; E.tick(200); check(E.pc.turns == 0, "aims although it is off")
    S.aimOn = true; reset(); E.tick(300); check(E.pc.turns == 0, "aims without its key")
    E.held.ThumbMouseButton = true; E.tick(20)
    check(near(E.ctrl.Yaw, yawTo(3000, 300), 0.2), "aim yaw with ESP off: " .. E.ctrl.Yaw)
    S.aimSmooth = 90; reset(); E.held.ThumbMouseButton = true; E.tick(3)
    check(E.ctrl.Yaw > 0 and E.ctrl.Yaw < 4, "smoothing: " .. E.ctrl.Yaw); E.tick(400)
    check(near(E.ctrl.Yaw, yawTo(3000, 300), 0.2), "smoothing never arrives: " .. E.ctrl.Yaw)
    S.aimSmooth = 0
    reset(); E.ctrl.Yaw = 725; E.held.ThumbMouseButton = true; E.tick(20); check(near(E.ctrl.Yaw, 720 + yawTo(3000, 300), 0.2), "long way round: " .. E.ctrl.Yaw)
    S.aimCone = 3; reset(); E.held.ThumbMouseButton = true; E.tick(20); check(E.pc.turns == 0, "outside the angle"); S.aimCone = 12
    S.aimRange = 20; reset(); E.held.ThumbMouseButton = true; E.tick(20); check(E.pc.turns == 0, "outside the range"); S.aimRange = 80
    E.wall = 1500; reset(); E.held.ThumbMouseButton = true; E.tick(20); check(E.pc.turns == 0, "through a wall")
    S.aimWalls = false; reset(); E.held.ThumbMouseButton = true; E.tick(20); check(E.pc.turns > 0, "wall check off"); S.aimWalls = true; E.wall = nil
    E.pc.bShowMouseCursor = true; reset(); E.held.ThumbMouseButton = true; E.tick(20); check(E.pc.turns == 0, "turns in the inventory"); E.pc.bShowMouseCursor = false
    S.freecam = true; reset(); E.held.ThumbMouseButton = true; E.tick(20); check(E.pc.turns == 0, "turns in freecam"); S.freecam = false; E.tick(5)
    S.aimPart = 2; reset(); E.held.ThumbMouseButton = true; E.tick(20); check(near(E.ctrl.Yaw, yawTo(3000, 40), 0.2), "head area: " .. E.ctrl.Yaw)
    do -- no head area: the head bone
        local keep = T.ESP.weakOf[w.__class]; T.ESP.weakOf[w.__class] = {}
        reset(); E.held.ThumbMouseButton = true; E.tick(20); check(near(E.ctrl.Yaw, yawTo(3000, 25), 0.2) and near(E.ctrl.Pitch, yawTo(3000, 60), 0.2), "head bone: " .. E.ctrl.Yaw .. " " .. E.ctrl.Pitch)
        T.ESP.weakOf[w.__class] = keep
    end
    S.aimPart = 3; reset(); E.held.ThumbMouseButton = true; E.tick(20); check(near(E.ctrl.Yaw, yawTo(3000, 40), 0.2), "weak spot: " .. E.ctrl.Yaw)
    S.aimPart = 1
    -- players, tames and traders are never a target
    w.loc = E.vec(3000, 90000, 0); S.aimCone, S.aimRange = 40, 300
    for _, o in ipairs({ E.friend, E.moa, E.trader }) do
        local l = o.loc; o.loc = E.vec(3000, 300, 0); reset(); E.tick(300); E.held.ThumbMouseButton = true; E.tick(20)
        local b = E.ctrl.Yaw; check(near(b, yawTo(5000, 2500), 0.3), "aims at " .. tostring(o.__class)); o.loc = l
    end
    -- measured weapon: lead and drop
    w.loc = E.vec(3000, 0, 0); S.aimCone, S.aimRange = 12, 80; E.inHand = E.bow; reset(); E.tick(300)
    w.vel = E.vec(0, 500, 0)
    local shot = T.SHOT
    E.held.ThumbMouseButton = true; E.tick(40)
    local d = shot.load()[shot.name]
    check(d and shot.force and E.ctrl.Yaw > 0.5 and E.ctrl.Pitch > 0.1, "no lead: " .. E.ctrl.Yaw .. " " .. E.ctrl.Pitch)
    S.aimLead = false; reset(); E.held.ThumbMouseButton = true; E.tick(20); check(near(E.ctrl.Yaw, 0, 0.1) and near(E.ctrl.Pitch, 0, 0.1), "lead switched off")
    S.aimLead = true; w.vel = nil
    -- target dies: let go
    w.loc = E.vec(3000, 300, 0); w.ActorState.CurrentAliveState = 1; E.tick(300); reset(); E.held.ThumbMouseButton = true; E.tick(20); check(E.pc.turns == 0, "aims at a dead creature")
    w.ActorState.CurrentAliveState = 0; w.loc = old; reset(); E.inHand = nil
    S.aimOn, S.esp, S.espCreature, S.cardOn = false, true, true, true; E.tick(300)
end

-- a bow that is being reloaded gives a small force: the aim must not go up
do
    local S, w = T.S, E.wolf
    local old = w.loc; w.loc = E.vec(3000, 0, 0); w.vel = nil
    S.aimOn, S.aimPart, S.aimSmooth, S.aimCone, S.aimRange, S.aimLead, S.shotPath = true, 1, 0, 12, 80, true, false
    E.inHand = E.bow
    for _, pw in ipairs({ 0, 0.02, 0.1, 1 }) do
        E.fire.ChargePower = pw; E.ctrl = { Pitch = 0, Yaw = 0, Roll = 0 }; E.held.ThumbMouseButton = true; E.tick(40)
        check(E.ctrl.Pitch > 0.5 and E.ctrl.Pitch < 4, "aim height at draw " .. pw .. ": " .. E.ctrl.Pitch)
    end
    E.fire.ChargePower = 0; E.held.ThumbMouseButton = nil; w.loc = old; S.aimOn = false; E.tick(5)

    -- faster draw, both ways the game may calculate it
    for _, adds in ipairs({ true, false }) do
        T.SHOT.adds = nil; S.drawSpeed = 1; E.fire.ChargePower = 0; E.tick(20); S.drawSpeed = 3; E.tick(5)
        local n, g = 0, 0
        while E.fire.ChargePower < 1 and n < 100 do
            n = n + 1; g = g + 0.02
            E.fire.ChargePower = math.min(1, adds and E.fire.ChargePower + 0.02 or g); E.tick(1)
        end
        check(n >= 14 and n <= 20, "x3 draw took " .. n .. " of 50 steps"); check(T.SHOT.adds == adds, "way of drawing")
        E.tick(5); check(E.fire.ChargePower <= 1, "draw above full")
        E.fire.ChargePower = 0; E.tick(3); check(E.fire.ChargePower == 0, "bow draws by itself")
    end
    -- a weaker arrow does not spoil the measurement
    local k = T.SHOT.load()[T.SHOT.name].k
    E.fire.ChargePower = 1; E.tick(10)
    local arrow = E.actor("BP_Arrow_C", 500, 0, 40)
    E.byClass.IcarusProjectileComponent = { E.U({ Velocity = E.vec(3000, 0, 0), ProjectileGravityScale = 0.5, GetOwner = function() return arrow end }, "IcarusProjectileComponent") }
    E.camRot.Pitch = 0; E.fire.LastFireTime = 99; E.tick(30)
    check(E.logHas("bow draw: arrow left with 3000") and T.SHOT.load()[T.SHOT.name].k == k, "measurement changed")
    E.byClass.IcarusProjectileComponent = nil; S.drawSpeed = 1; E.fire.ChargePower = 0; E.inHand = nil; E.tick(20)
end

-- overweight and server bonuses ------------------------------------------------
do
    local S = T.S
    local gv = E.me.GetVelocity
    local load, seeMax, going = 1, true, true
    E.mv.GetMaxSpeed = function(self) return self.MaxWalkSpeed * (seeMax and load or 1) end
    E.me.GetVelocity = function() return E.vec(going and E.mv.MaxWalkSpeed * load or 0, 0, 0) end
    E.me.GetLastMovementInputVector = function() return E.vec(going and 1 or 0, 0, 0) end
    S.speed = 1; S.worldSpeed = 1; E.mv.MaxWalkSpeed = 400; E.world = 1; S.nGWalk, S.nVWalk = 0, 0
    for _, how in ipairs({ true, false }) do                      -- visible in GetMaxSpeed / only in the walked speed
        seeMax = how
        local tag = how and " (max speed)" or " (walked speed)"
        E.AUTH = false; S.noOver = false; load = 1; E.bar.OverEncumbered = false; E.tick(80)
        check(near(S.nVWalk, 400, 1), "normal speed not learned: " .. S.nVWalk)
        load = 0.5; E.bar.OverEncumbered = true; E.tick(80); check(E.world == 1 and E.me.CustomTimeDilation == 1, "speeds up although it is off")
        S.noOver = true; E.tick(60)
        check(E.world == 1 and E.me.CustomTimeDilation == 2 and E.mv.MaxWalkSpeed == 400, "client overweight" .. tag .. ": " .. E.world .. " " .. E.me.CustomTimeDilation)
        going = false; E.tick(5); check(E.me.CustomTimeDilation == 1, "runs ahead of the server while standing"); E.tick(60)
        going = true; E.tick(10); check(E.me.CustomTimeDilation == 2, "forgotten while standing")
        E.me.bIsAiming = true; E.tick(5); check(E.me.CustomTimeDilation == 1, "faster while aiming"); E.me.bIsAiming = false; E.tick(10)
        load = 1; E.bar.OverEncumbered = false; E.tick(5); check(E.me.CustomTimeDilation == 1, "client speed stays" .. tag); E.tick(60)
        E.AUTH = true; S.speed = 1.5; E.tick(80); check(near(S.nVWalk, 400, 1), "own speed setting learned as normal: " .. S.nVWalk)
        load = 0.5; E.bar.OverEncumbered = true; E.tick(120)
        check(near(E.mv.MaxWalkSpeed, 1200, 1) and E.world == 1, "host overweight" .. tag .. ": " .. E.mv.MaxWalkSpeed)
        load = 1; E.bar.OverEncumbered = false; E.tick(60); check(near(E.mv.MaxWalkSpeed, 600, 1), "host speed after overweight: " .. E.mv.MaxWalkSpeed); S.speed = 1; E.tick(10)
    end
    check(E.logHas("overweight: true, weight 40") and E.logHas("overweight measured %(Walk%): max speed 400, normal 400; walked 200, normal 400 %-> x2.00"), "overweight log")
    -- nothing measurable: the slider still helps
    E.AUTH = false; E.tick(5); E.bar.OverEncumbered = true; E.tick(60); check(E.me.CustomTimeDilation == 1, "speeds up without a slowdown")
    S.overMin = 1.8; E.tick(400); check(E.world == 1 and E.me.CustomTimeDilation == 1.8, "minimum: " .. E.me.CustomTimeDilation)
    check(E.logHas("overweight as client: x1.8, set back by the server %d+ times"), "no check against the server"); S.overMin = 1
    E.bar.OverEncumbered = false; E.tick(60); check(E.me.CustomTimeDilation == 1, "minimum stays"); S.noOver = false
    E.me.GetVelocity = gv; E.me.GetLastMovementInputVector = nil; E.mv.GetMaxSpeed = nil

    E.serverOk = true; S.bWeight, S.bMelee = 100, 50; S.boostHost = true; E.tick(400); check(not E.proxy.stat, "a client sent Cheat_AddStat (kicks)")
    menu("Bonuses"); check(E.shown():find("a server kicks clients"), "no note for clients"); close()
    S.boostHost = false; E.AUTH = true; E.tick(100); check(not E.proxy.stat, "asked although it is off")
    S.boostHost = true; E.tick(120)
    check(E.stats["BaseWeightCapacity_+%"] == 120 and E.stats["BaseMeleeDamage_+%"] == 50 and E.proxy.stat == 2, "bonuses: " .. tostring(E.proxy.stat))
    check(E.logHas("stat bonus: BaseWeightCapacity_%+%% %+100 sent, 20 %-> 120: arrived"), "bonus log"); check(E.logHas("stat bonus: Bow draw speed %-> BaseBowChargeSpeed"), "draw stat")
    for v = 125, 200, 25 do S.bWeight = v; E.tick(5) end; E.tick(100); check(E.stats["BaseWeightCapacity_+%"] == 220 and E.proxy.stat == 3, "slider sent every step")
    S.boostHost = false; E.tick(120); check(E.stats["BaseWeightCapacity_+%"] == 20 and E.stats["BaseMeleeDamage_+%"] == 0, "bonuses not taken back")
    E.serverOk = false; S.boostHost = true; E.tick(200); check(E.logHas("20 %-> 20: NOT seen") and E.proxy.stat == 7, "refusal not reported / repeated: " .. E.proxy.stat)
    -- became a client with bonuses still on: nothing is sent any more, not even to take them back
    do local n = E.proxy.stat; E.AUTH = false; S.boostHost = false; E.tick(200); check(E.proxy.stat == n, "client sent the bonus back"); E.AUTH = true end
    E.tick(120); S.bWeight, S.bMelee = 0, 0; E.AUTH = true; E.mv.MaxWalkSpeed = 300; E.tick(5)
end

-- riding: the pawn becomes the animal and back; the ESP must not disappear -----
do
    local S = T.S
    S.keepOxygen = true; S.esp, S.espCreature, S.speed = true, true, 1.5; E.tick(200)
    local function seen(msg) check(E.shown():find("Conifer Wolf  Lv"), msg) end
    seen("ESP before riding"); check(near(E.mv.MaxWalkSpeed, 450), "walk speed before riding")
    E.moa.HasAuthority = E.me.HasAuthority; E.moa.CharacterMovement = E.U({ MaxWalkSpeed = 800 }, "CharacterMovementComponent")
    local searches = #E.searches
    E.pc.Pawn = E.moa
    for i = 1, 8 do E.tick(1); seen("ESP gone " .. i .. " frames after getting on") end
    check(near(E.mv.MaxWalkSpeed, 300) and near(E.moa.CharacterMovement.MaxWalkSpeed, 1200), "speed values while riding: " .. E.mv.MaxWalkSpeed .. " " .. E.moa.CharacterMovement.MaxWalkSpeed)
    E.tick(150); seen("ESP while riding"); check(E.st.OxygenLevel == 1000, "rider's oxygen not refilled")
    check(not E.shown():find("Speedy"), "own animal shown while riding"); check(T.ESP.me2, "rider not known as yourself")
    -- getting off, with a moment without a pawn
    E.st.OxygenLevel = 1000; E.pc.Pawn = nil
    for i = 1, 20 do E.tick(1); seen("ESP gone " .. i .. " frames without a pawn") end
    E.pc.Pawn = E.me
    for i = 1, 8 do E.tick(1); seen("ESP gone " .. i .. " frames after getting off") end
    check(near(E.mv.MaxWalkSpeed, 450) and near(E.moa.CharacterMovement.MaxWalkSpeed, 800), "speed values after riding")
    check(E.logHas("mount: riding %(BP_Mount_Moa_C%)") and E.logHas("mount: got off"), "mount log")
    -- riding without an own pawn at all
    E.me.GetAttachParentActor = function() return E.moa end; E.pc.Pawn = nil; E.tick(200); seen("ESP gone while riding without a pawn")
    -- not on an animal: stops after 2 s; dead: at once
    E.me.GetAttachParentActor = function() return nil end; E.pc.Pawn = E.me; E.tick(5); E.pc.Pawn = nil; E.tick(60); check(not E.shown():find("Conifer Wolf"), "ESP stays without a pawn")
    E.pc.Pawn = E.me; E.tick(300); seen("ESP back"); E.st.CurrentAliveState = 1; E.pc.Pawn = nil; E.tick(15); check(not E.shown():find("Conifer Wolf"), "ESP stays when dead")
    E.st.CurrentAliveState = 0; E.pc.Pawn = E.me; E.tick(300); S.speed = 1; S.keepOxygen = false; E.tick(10)
end

-- cave worm -----------------------------------------------------------------------
do
    local S = T.S
    S.esp, S.espCreature, S.npcBones, S.npcBox, S.weakSpots, S.cardOn = true, true, true, true, true, true; E.byClass.IcarusPawn = { E.worm }; E.tick(200)
    check(E.shown():find("Cave Worm  Lv 17"), "worm has no label"); check(E.logHas("worm: Cave Worm %(BP_CRE_CaveWorm_C%), level 17, health 700 / 800, head 400"), "worm log")
    E.worm.CurrentState = 0; E.tick(200); check(E.logHas("worm state: BP_CRE_CaveWorm_C 0") and E.shown():find("in the ground"), "worm in the ground"); check(not T.UI.AIM.ok({ npc = true, beast = true, kind = T.ESP.K.creature, actor = E.worm, deep = true }), "aims at a worm in the ground")
    E.worm.CurrentState = 1; E.tick(200); check(not E.shown():find("in the ground"), "worm came out")
    check(E.logHas("bones: SK_CRE_CaveWorm"), "worm has no bones")
    check(#E.touched == 0, "empty property of the worm used: " .. tostring(E.touched[1]))
    -- aim: body = middle between ground and mouth, head = mouth
    local all = E.byClass.IcarusNPCCharacter; E.byClass.IcarusNPCCharacter = { E.moa }
    S.aimOn, S.aimSmooth, S.aimCone, S.aimRange, S.aimLead = true, 0, 40, 100, false; E.tick(300)
    local function aim(part) S.aimPart = part; E.ctrl = { Pitch = 0, Yaw = 0, Roll = 0 }; E.held.ThumbMouseButton = nil; E.tick(5); E.held.ThumbMouseButton = true; E.tick(20); return E.ctrl end
    local c = aim(1); check(near(c.Yaw, math.deg(math.atan(1000, 3950)), 0.2) and near(c.Pitch, math.deg(math.atan(100, 4074.6)), 0.2), "worm body: " .. c.Yaw .. " " .. c.Pitch)
    c = aim(2); check(near(c.Yaw, math.deg(math.atan(1000, 3900)), 0.2) and c.Pitch > 4, "worm head: " .. c.Yaw .. " " .. c.Pitch)
    E.worm.ActorState.CurrentAliveState = 1; E.tick(100); c = aim(2); check(c.Yaw == 0 and not E.shown():find("Cave Worm"), "dead worm is still a target")
    E.worm.ActorState.CurrentAliveState = 0
    -- somebody else's mount as a client: no taming component there, still never a target
    E.byClass.IcarusTamingComponent = {}; E.byClass.IcarusPawn = nil; local ml = E.moa.loc; E.moa.loc = E.vec(3000, 300, 0); E.tick(300)
    c = aim(1); check(c.Yaw == 0, "aims at a mount: " .. c.Yaw)
    E.byClass.IcarusTamingComponent = { E.tameC, E.tameW }; E.moa.loc = ml
    E.held.ThumbMouseButton = nil; S.aimOn, S.aimPart, S.aimSmooth, S.aimLead = false, 1, 80, true; E.byClass.IcarusNPCCharacter, E.byClass.IcarusPawn = all, nil; E.tick(200)
end

-- ore miner -----------------------------------------------------------------------
do
    local S, me, hand = T.S, E.me.loc, E.inHand
    local bag = E.me.BackpackInventory; local w0 = bag.CurrentWeight
    local function reset(auth, x, item) E.AUTH = auth; S.mineOn = false; E.tick(5); E.mineAsk = {}; E.me.loc = E.vec(x or 3700, 1000, 0); E.inHand = item or E.pick; bag.CurrentWeight = 1000
        for _, v in ipairs({ E.iron, E.gold, E.stone }) do v.VoxelState.bIsFullyMined, v.VoxelState.MinedSpheres, v.solid = 0, {}, nil end; S.mineOn = true end
    local function pay(g, last) return function(v, n) local m = v.VoxelState.MinedSpheres; m[#m + 1] = { Radius = 60 }; bag.CurrentWeight = bag.CurrentWeight + g; if n >= last then v.VoxelState.bIsFullyMined = 1 end end end
    S.esp, S.cardOn, S.aimOn = false, false, false                    -- works without the ESP
    E.mine = pay(200, 5); reset(true); E.wall = 3750; E.tick(400); E.wall = nil
    check(#E.mineAsk == 5, "hits until the rock is finished, wall between: " .. #E.mineAsk); check(bag.CurrentWeight == 2000 and E.logHas("rock finished"), "ore not paid")
    for i, h in ipairs(E.mineAsk) do
        check(h.rock == E.iron and near(math.sqrt((h.p.X - 4000) ^ 2 + (h.p.Y - 1000) ^ 2 + h.p.Z ^ 2), 100, 1), "hit is not on the surface")
        check(i == 1 or h.t - E.mineAsk[i - 1].t >= 1, "faster than a pickaxe")
    end
    check(E.mineAsk[1].p.Z ~= E.mineAsk[4].p.Z or E.mineAsk[1].p.Y ~= E.mineAsk[4].p.Y, "always the same point")
    check(E.logHas("ore miner: first hit on a fresh ore: Iron %(Mesh%)"), "fresh ore not hit")
    -- unreachable rocks close by must not hold up the one that can be mined
    do
        local src = E.byClass.VoxelResource; local L = {}
        for i = 1, 12 do local r = E.voxel("Metal_Normal", 3950 + i, 1000 + i, 0); r.solid = false; L[i] = r end
        L[13] = E.iron; E.byClass.VoxelResource = L; E.mine = pay(200, 99); reset(true); E.tick(10)
        E.mineAsk = {}; E.tick(200); check(#E.mineAsk >= 8, "held up by unreachable rocks: " .. #E.mineAsk)
        local gap = 0; for i = 2, #E.mineAsk do gap = math.max(gap, E.mineAsk[i].t - E.mineAsk[i - 1].t) end; check(gap <= 1.6, "pause of " .. gap .. " s")
        -- a rock that becomes reachable without you moving, with other ores further away
        L[13].VoxelState.bIsFullyMined = 1; L[14] = E.voxel("Metal_Normal", 3700, 9000, 0); reset(true); E.iron.VoxelState.bIsFullyMined = 1; E.tick(100); E.mineAsk = {}; L[3].solid = nil; E.tick(80); check(#E.mineAsk > 0, "missed rock is never asked again")
        E.byClass.VoxelResource = src; S.mineOn = false; E.tick(5)
    end
    -- slider: 4 hits a second, the ore arrives in the bags with a delay
    do
        local late = {}
        E.mine = function(v) local m = v.VoxelState.MinedSpheres; m[#m + 1] = { Radius = 60 }; late[#late + 1] = E.t + 0.6 end
        reset(true); S.mineRate = 4
        for _ = 1, 200 do E.tick(1); while late[1] and E.t >= late[1] do table.remove(late, 1); bag.CurrentWeight = bag.CurrentWeight + 50 end end
        check(S.mineOn and #E.mineAsk >= 25 and #E.mineAsk <= 41, "4 hits per second in 10 s: " .. #E.mineAsk)
        for i = 2, #E.mineAsk do check(E.mineAsk[i].t - E.mineAsk[i - 1].t >= 0.249, "faster than the slider") end
        E.mine = pay(0, 999); reset(true); E.tick(400); check(#E.mineAsk <= 13 and not S.mineOn, "fast and unpaid: " .. #E.mineAsk)
        S.mineRate = 1
    end
    -- surface further than 4.5 m, type off, mined already, no surface left
    E.mine = pay(200, 5); reset(true, 3400); E.tick(400); check(#E.mineAsk == 0, "too far away: " .. #E.mineAsk)
    S.ore_iron = false; reset(true); E.tick(400); check(#E.mineAsk == 0, "type is off"); S.ore_iron = true
    reset(true); E.iron.VoxelState.bIsFullyMined = 1; E.tick(400); check(#E.mineAsk == 0, "mined rock hit again")
    reset(true); E.iron.solid = false; E.tick(400); check(#E.mineAsk == 0 and S.mineOn, "hit without a surface")
    -- tool: bow, tool without mining power, nothing
    reset(true, nil, E.bow); E.tick(200); check(#E.mineAsk == 0, "mines with a bow")
    E.pickHit.ToolDamage.Mining_Radius = 0; reset(true); E.tick(200); check(#E.mineAsk == 0, "mines with a knife"); E.pickHit.ToolDamage.Mining_Radius = 60
    -- ore disappears without pay: stops before the rock is wasted
    E.mine = pay(0, 99); reset(true); E.tick(600); check(#E.mineAsk == 6 and not S.mineOn, "unpaid: " .. #E.mineAsk)
    -- no reaction at all
    E.mine = nil; reset(true); E.tick(3000); check(#E.mineAsk == 10 and not S.mineOn, "no reaction: " .. #E.mineAsk)
    -- hit can't be sent
    local inv = E.pickHit.InvokeHit; E.pickHit.InvokeHit = function() error("no") end; reset(true); E.tick(200); check(not S.mineOn and E.logHas("ore miner: hit failed"), "failed hit repeated"); E.pickHit.InvokeHit = inv
    -- as a client: works, and counts as safe after 15 s
    E.mine = pay(200, 99); S.mineHitOk = false; reset(false); E.tick(150); check(#E.mineAsk > 3, "client: " .. #E.mineAsk); check(not S.mineHitOk, "safe too early"); E.tick(300); check(S.mineHitOk, "client not marked as safe")
    S.mineOn, S.mineHitOk = false, false; E.mine = nil; E.AUTH = true; E.me.loc = me; E.inHand = hand; bag.CurrentWeight = w0; S.esp, S.cardOn = true, true; E.iron.VoxelState.bIsFullyMined, E.iron.VoxelState.MinedSpheres = 0, {}; E.tick(200)
end

-- jammed gun as a client: both counts apart -> own side takes the host's number (user, 27 Dec)
do
    local S, A, F, M = T.S, E.gunAmmo, E.gunFire, E.gunMag
    local function both(n) A.LocalCurrentAmmo, M.Value = n, n; F.LastFireTime = F.LastFireTime + 1; E.tick(6) end
    E.AUTH = false; E.inHand = E.gun; E.tick(10); check(S.gunSync, "off by default")
    check(E.logHas("magazine is inventory 2 of 4, rounds there 5, own side 5"), "link not in the log")
    M.Value = 0; E.tick(60); check(A.LocalCurrentAmmo == 5, "changed before both were seen equal at 3 numbers"); check(E.logHas("out of step for 1.2 s: own side 5, host 0"), "jam not in the log")
    both(5); both(4); both(3)
    F.LastFireTime = F.LastFireTime + 1; A.LocalCurrentAmmo = 2; E.tick(10); check(A.LocalCurrentAmmo == 2, "too early: the host needs a moment"); M.Value = 2; E.tick(10)
    A.LocalCurrentAmmo, M.Value = 1, 0; F.WantsFire = true; E.tick(60); check(A.LocalCurrentAmmo == 1, "changed while the trigger is held")
    F.WantsFire = false; A.Reloading = true; E.tick(60); check(A.LocalCurrentAmmo == 1, "changed during a reload")
    A.Reloading = false; E.tick(40); check(A.LocalCurrentAmmo == 0, "still jammed: " .. A.LocalCurrentAmmo); check(E.logHas("since they last agreed %(2%) own side %-1, host %-2"), "who fired what is missing"); check(E.logHas("back in step at 0"), "no result")
    M.Value = 1; E.tick(3); E.inHand = nil; E.tick(5); check(E.logHas("put away with own side 0, host 1"), "state when put away"); E.inHand = E.gun
    -- something unknown in the gun that is no round: always one more, that is no jam
    T.UI.JAM.leave(); E.magMore.ItemData.ItemStaticData.RowName = E.str and E.str("Rifle_Module") or { ToString = function() return "Rifle_Module" end }
    E.tick(40)                                                  -- the gun is in the hand again
    for _, n in ipairs({ 10, 9, 8, 7 }) do both(n); E.tick(12) end
    check(A.LocalCurrentAmmo == 7, "one more in the gun taken for a jam: " .. A.LocalCurrentAmmo); check(E.logHas("host always %+1, taken into account"), "distance not learned")
    both(6); both(5); both(4); A.LocalCurrentAmmo, M.Value = 1, 0; E.tick(60); check(A.LocalCurrentAmmo == 0, "real jam not cleared after that: " .. A.LocalCurrentAmmo)
    S.gunSync = false; A.LocalCurrentAmmo = 3; E.tick(60); check(A.LocalCurrentAmmo == 3, "works although switched off"); S.gunSync = true
    E.AUTH = true; E.tick(60); check(A.LocalCurrentAmmo == 3, "works as host"); check(not errors(), tostring(errors()))
    A.LocalCurrentAmmo, M.Value = 5, 5; E.inHand = nil; E.tick(10)
end

-- weapons ---------------------------------------------------------------------------
do
    local S, F, A = T.S, E.gunFire, E.gunAmmo
    local fd, ad = F.FirearmData, A.FirearmData
    local function shoot(keep) F.LastFireTime = F.LastFireTime + 1; if not (keep and ad.bUnlimitedAmmo) then A.LocalCurrentAmmo = A.LocalCurrentAmmo - 1 end end
    E.AUTH = true; E.inHand = E.gun; S.ammoOn = true; E.tick(10)
    check(fd.bUnlimitedAmmo and ad.bUnlimitedAmmo and fd.LaunchForce == 600 and fd.DamageMultiplier == 1.5, "ammo switch")
    shoot(true); E.tick(20); check(E.logHas("ammo: BP_SkeletalItem_Rifle_C fired, magazine still 5"), "no proof in the log"); check(not A.fills, "refilled for nothing")
    shoot(); E.tick(20); check(A.LocalCurrentAmmo == 5 and A.fills == 1, "magazine not refilled as host")
    S.gunSpeed, S.gunDmg = 2, 10; E.tick(5); check(fd.LaunchForce == 1200 and math.abs(fd.DamageMultiplier - 15) < 0.01, "speed / damage: " .. fd.LaunchForce)
    E.tick(50); check(fd.LaunchForce == 1200 and math.abs(fd.DamageMultiplier - 15) < 0.01, "multiplied twice")
    S.ammoOn, S.gunSpeed, S.gunDmg = false, 1, 1; E.tick(5); check(not fd.bUnlimitedAmmo and not ad.bUnlimitedAmmo and fd.LaunchForce == 600 and fd.DamageMultiplier == 1.5, "not given back")
    -- as a client: nothing, only the ammo test switch
    E.AUTH = false; S.ammoOn, S.gunSpeed, S.gunDmg, S.wallShot = true, 3, 5, true; E.tick(10); check(not fd.bUnlimitedAmmo and fd.LaunchForce == 600 and fd.DamageMultiplier == 1.5, "changed as a client")
    -- becomes a client with the switch still on: the own values come back
    E.AUTH = true; S.wallShot = false; E.tick(10); check(fd.bUnlimitedAmmo and fd.LaunchForce == 1800, "host again"); E.AUTH = false; E.tick(10); check(not fd.bUnlimitedAmmo and not ad.bUnlimitedAmmo and fd.LaunchForce == 600, "client keeps the host's values")
    S.ammoOn, S.gunSpeed, S.gunDmg, S.wallShot = false, 1, 1, false; E.tick(10)
    -- through walls
    E.AUTH = true; A.LocalCurrentAmmo = 5; E.wall = 1000; S.wallShot, S.aimCone, S.aimRange = true, 40, 100; E.tick(60)
    local all = E.byClass.IcarusNPCCharacter; E.byClass.IcarusNPCCharacter = { E.wolf }; E.tick(100)
    check(fd.LaunchForce == 600, "unknown weapon slowed down")
    local shot
    local function fire(x, who)
        shot = E.actor("BP_Bullet_C", x, 0, 40); shot.K2_SetActorLocation = function(self, l) self.loc = E.vec(l.X, l.Y, l.Z); return true end
        shot.K2_GetComponentsByClass = function() return E.arr({ E.U({ FiringPlayer = who }, "BP_BallisticBehaviour_Base_C") }) end
        shot.mv = E.U({ Velocity = E.vec(fd.LaunchForce * 285, 0, 0), ProjectileGravityScale = 1, GetOwner = function() return shot end }, "IcarusProjectileComponent")
        E.byClass.IcarusProjectileComponent = { shot.mv }; F.LastFireTime = F.LastFireTime + 1
    end
    fire(300, E.me); E.tick(20); check(shot.loc.X == 300 and E.logHas("Rifle_C force 600%.0 %-> 171000"), "first shot has to be a measurement")
    E.byClass.IcarusProjectileComponent = nil; E.tick(10); check(fd.LaunchForce == 35, "bullet not slowed for the catch: " .. fd.LaunchForce)
    fire(300, E.friend); E.tick(5); check(shot.loc.X == 300, "a friend's bullet was moved")
    E.tick(20); fire(300, E.me); E.tick(3)
    local h = E.wolf.CriticalArea_Head:K2_GetComponentLocation(); local d = math.sqrt((shot.loc.X - h.X) ^ 2 + (shot.loc.Y - h.Y) ^ 2 + (shot.loc.Z - h.Z) ^ 2); local v = shot.mv.Velocity
    check(near(d, 70, 1), "not in front of the head: " .. d); check(v.X * (h.X - shot.loc.X) + v.Y * (h.Y - shot.loc.Y) > 0 and near(math.sqrt(v.X ^ 2 + v.Y ^ 2), 9975, 50), "does not fly to the head")
    local at = shot.loc; E.tick(20); check(shot.loc == at, "moved more than once"); check(E.logHas("wall shot: Conifer Wolf at %d+ m, health"), "no proof in the log")
    E.byClass.IcarusProjectileComponent = nil
    E.byClass.IcarusNPCCharacter = { E.moa }; E.tick(100); check(fd.LaunchForce == 600, "slow without a target, or a mount is a target")
    S.wallShot = false; E.tick(10); check(fd.LaunchForce == 600, "force not given back")
    E.byClass.IcarusNPCCharacter = all; E.wall = nil; E.inHand = nil; S.aimCone, S.aimRange = 12, 80; E.tick(100)
end

-- durability ------------------------------------------------------------------------
do
    local S, px, D = T.S, E.proxy, E.pickDur
    px.fix = 0; E.AUTH = true; E.inHand = E.pick; S.repairOn = true; E.tick(60); check(px.fix == 0, "repaired at 90 %")
    D.Value = 790; E.tick(60); check(px.fix == 1 and px.fixTo == 1000 and D.Value == 1000, "not repaired at 79 %: " .. px.fix); check(E.logHas("repair: Iron Pickaxe 790 %-> 1000 of 1000"), "repair log")
    menu("Weapons"); E.tick(5); check(E.shown():find("Iron Pickaxe: 1000 of 1000"), "durability text")
    S.repairOn = false; D.Value = 950; E.tick(60); check(px.fix == 1, "repairs although off"); E.clickText("^Repair now$"); E.tick(60); check(px.fix == 2 and D.Value == 1000, "button"); close()
    -- just taken into the hand: wait a second, the server could still see the old item
    S.repairOn = true; E.inHand = nil; E.tick(20); D.Value = 100; E.inHand = E.pick; E.tick(12); check(px.fix == 2, "too early after the change"); E.tick(30); check(px.fix == 3, "not repaired after a second")
    -- the server ignores it: three tries, then quiet
    E.noFix = true; D.Value = 100; E.tick(1000); check(px.fix == 6 and E.logHas("NOT repaired"), "tries: " .. px.fix); E.noFix = nil
    -- an item without durability
    E.inHand = E.bow; E.tick(100); check(px.fix == 6, "asked for a bow without durability")
    -- as a client: the server ignores it (log of 26 Dec), so nothing is sent
    E.AUTH, E.inHand = false, E.pick; D.Value = 100; E.tick(200); check(px.fix == 6, "client sends a repair")
    menu("Weapons"); E.tick(5); check(E.shown():find("Host or solo only: as client"), "client text"); E.clickText("^Repair now$"); E.tick(60); check(px.fix == 6, "client button"); close()
    S.repairOn = false; E.AUTH = true; E.inHand = nil; D.Value = 900; E.tick(20)
end

-- trees and corpses ------------------------------------------------------------------
do
    local S, me0, hand, auth = T.S, E.me.loc, E.inHand, E.AUTH
    -- a mesh: ball of r cm; "simple" = only without the exact triangles
    local function ball(owner, x, y, z, r, f)
        f = f or {}
        local m; m = E.U(f, f.cls or "StaticMeshComponent"); m.rock, m.ball = owner, { x, y, z, r }
        m.K2_LineTraceComponent = function(self, ...)
            assert(select("#", ...) == 9, "K2_LineTraceComponent: 9 parameters")
            local a, b, cx, _, _, hl, hn, _, out = ...
            if self.off or (self.simple and cx) then return false end
            local dx, dy, dz = b.X - a.X, b.Y - a.Y, b.Z - a.Z; local L = math.sqrt(dx * dx + dy * dy + dz * dz); dx, dy, dz = dx / L, dy / L, dz / L
            local ox, oy, oz = a.X - x, a.Y - y, a.Z - z
            local B, C = ox * dx + oy * dy + oz * dz, ox * ox + oy * oy + oz * oz - r * r
            local D = B * B - C; if D < 0 then return false end
            local t = -B - math.sqrt(D); if t < 0 or t > L then return false end
            hl.X, hl.Y, hl.Z = a.X + dx * t, a.Y + dy * t, a.Z + dz * t; hn.X, hn.Y, hn.Z = -dx, -dy, -dz
            out.Component, out.PhysMaterial = E.weakTo(m), E.weakTo(nil)
            return true
        end
        return m
    end
    local kslo = E.objects["/Script/Engine.Default__KismetSystemLibrary"]
    local gcb = kslo.GetComponentBounds
    kslo.GetComponentBounds = function(self, c, o, b, sp) local q = rawget(c, "ball"); if q then o.X, o.Y, o.Z = q[1], q[2], q[3]; b.X, b.Y, b.Z = q[4], q[4], q[4] elseif gcb then return gcb(self, c, o, b, sp) end end
    local log = {}
    local function tool(name) return E.actor("SkeletalItem", 0, 0, 0, { K2_GetComponentsByClass = function() return E.arr({ E.chopHit }) end, ItemData = { ItemStaticData = { RowName = { ToString = function() return name end } }, ItemDynamicData = E.arr({ { PropertyType = 7, Value = 1 } }) } }) end
    E.chopHit = E.U({ ToolDamage = { Mining_Radius = 0, Mining_Efficiency = 0, Melee_Damage = 0 }, InvokeHit = function(_, h)
        assert(rawget(h.Component, "weak") and h.bBlockingHit and h.Component:Get().rock == h.Actor, "hit incomplete")
        log[#log + 1] = { t = E.t, a = h.Actor, c = h.Component:Get() }; if E.chop then E.chop(h.Actor, h.Component:Get(), #log) end end }, "BP_ActionableBehaviour_Generic_Melee_C")
    local axe, pick, knife = tool("Platinum_Axe"), tool("Iron_Pickaxe"), tool("Metal_Knife")
    local function off() S.mineOn, S.mineTree, S.mineCorpse = false, false, false; E.tick(5); log = {}; S.mineOn = true end
    off(); S.esp, S.cardOn, S.aimOn = false, false, false; E.AUTH = true; E.me.loc = E.vec(3700, 5000, 0)
    -- one tree: 4 hits fell it, the lying trunk (2 hits) becomes a log, the log (3 hits) becomes wood; the stump goes last
    local tree = E.actor("BP_TreeBase_C", 4000, 5000, -90, {}); tree.TreePrimitives = E.arr({})
    tree.ProxyTreeMesh = ball(tree, 4000, 5000, 0, 60)
    local stump = ball(tree, 4000, 5000, -80, 40, { TreePrimitiveType = 1 })
    local far = E.actor("BP_TreeBase_C", 9000, 5000, 0, {}); far.TreePrimitives, far.ProxyTreeMesh = E.arr({}), ball(far, 9000, 5000, 0, 60)
    local pooled = E.actor("BP_TreeBase_C", 3800, 5000, 0, { bHidden = 1 }); pooled.TreePrimitives, pooled.ProxyTreeMesh = E.arr({}), ball(pooled, 3800, 5000, 0, 60)
    E.byClass.TreeBase, E.byClass.BP_StaticItem_TreePrimitive_C = { far, pooled, tree }, {}
    local fallen, piece; local n1, n2, n3, n4 = 0, 0, 0, 0
    E.chop = function(a, c)
        if a == tree and c == tree.ProxyTreeMesh then n1 = n1 + 1
            if n1 == 4 then tree.ProxyTreeMesh.off = true; tree.TreePrimitives = E.arr({ stump }); fallen = E.actor("BP_TreeBase_C", 3800, 5300, -60, {})
                local t1, br = ball(fallen, 3800, 5250, -60, 40, { TreePrimitiveType = 2 }), ball(fallen, 3750, 5050, -60, 40, { TreePrimitiveType = 3 }); fallen.TreePrimitives = E.arr({ br, t1 }); fallen.ProxyTreeMesh = E.null("Tree.ProxyTreeMesh"); fallen.trunk = t1
                E.byClass.TreeBase = { far, pooled, tree, fallen } end
        elseif a == fallen then check(c == fallen.trunk, "hits a branch"); n2 = n2 + 1
            if n2 == 2 then fallen.bActorIsBeingDestroyed = true; E.byClass.TreeBase = { far, pooled, tree }; piece = E.actor("BP_StaticItem_TreePrimitive_C", 3800, 5250, -60, { RequiresSubdivide = 1 }); piece.StaticMeshRoot = ball(piece, 3800, 5250, -60, 40); piece.StaticMeshRoot.simple = true
                local small = E.actor("BP_StaticItem_TreePrimitive_C", 3750, 5000, -60, { RequiresSubdivide = 0 }); small.StaticMeshRoot = ball(small, 3750, 5000, -60, 20); E.byClass.BP_StaticItem_TreePrimitive_C = { piece, small } end
        elseif a == piece then n3 = n3 + 1; if n3 == 3 then piece.bActorIsBeingDestroyed = true; E.byClass.BP_StaticItem_TreePrimitive_C = {} end
        elseif c == stump then n4 = n4 + 1 else error("hits something else: " .. tostring(a)) end
    end
    E.inHand = pick; S.mineTree = true; E.tick(200); check(#log == 0, "tree hit with a pickaxe");
    check(T.UI.CHOP.text():find("take an axe"), "text without axe: " .. T.UI.CHOP.text())
    E.inHand = axe; E.tick(400); check(n1 == 4 and n2 == 2 and n3 == 3, "tree " .. n1 .. " trunk " .. n2 .. " log " .. n3); check(E.logHas("miner: log piece .* still to split: true"), "log piece not in the log")
    for i = 2, #log do check(log[i].t - log[i - 1].t >= 0.99, "faster than the slider") end
    E.tick(1000); check(n4 >= 20 and n4 <= 31 and E.logHas("30 hits on BP_TreeBase_C %(stump%) without a change"), "stump is hit for ever: " .. n4)
    local k = #log; E.tick(400); check(#log == k, "hits after giving up"); check(E.shown() ~= nil and not E.logHas("ERROR in chop"), "error")
    -- switch off: nothing; ores are not touched with an axe in the hand
    off(); tree.bActorIsBeingDestroyed = true; E.byClass.TreeBase = { far }
    -- corpse: knife -> skin, loot, then the bones with a pickaxe; a corpse with loot left in it is never hit
    local asked = {}
    local function corpse(cn, x, y) local c = E.actor(cn, x, y, 0, { HasBeenSkinned = 0, IsSkeleton = 0, CurrentlyBeingHarvested = 0 }); c.SkeletalMeshRoot = ball(c, x, y, 0, 50, { cls = "SkeletalMeshComponent" })
        local but, loot = E.U({ InteractType = 2, BaseSkinningDuration = 2 }, "BP_Interactable_Butcher_Animal_C"), E.U({ InteractType = 1 }, "BP_Interactable_Loot_Skinned_Animal_C")
        if cn:find("Wolf") then but = E.U({ InteractType = 2, BaseSkinningDuration = 2 }, "BP_Interactable_Harvest_Animal_C") end
        local saw, comp = E.U({ InteractType = 2 }, "BP_Interactable_Chainsaw_Skin_C"), nil
        comp = E.U({ OwnedBehaviours = E.arr({ saw, loot, but }) }, "InteractableComponent")
        c.K2_GetComponentsByClass = function(_, cls) return E.arr(cls == E.objects["/Script/Icarus.TraitBehaviours"] and { comp } or {}) end; return c end
    local wolf, pet = corpse("BP_Wolf_Corpse_C", 3900, 5000), corpse("BP_Buffalo_Mount_Corpse_C", 3750, 5000)
    E.byClass.BP_GOAP_Corpse_C = { pet, wolf }
    E.me.UpdateCachedActiveInteractableHit = function(self, h) assert(h.Component:Get().rock == h.Actor); self.look = h.Actor end
    E.me.OnInteract = function(self, ty) asked[#asked + 1] = { self.look, ty }; if ty == 2 then self.look.CurrentlyBeingHarvested = 1; self.look.due = E.t + 3 elseif self.look.lootAll ~= false then self.look.IsSkeleton = 1 end end
    E.chop = function(a) check(a == wolf and wolf.IsSkeleton == 1, "corpse hit too early"); wolf.n = (wolf.n or 0) + 1; if wolf.n == 5 then wolf.bActorIsBeingDestroyed = true end end
    E.inHand = pick; S.mineCorpse = true; E.tick(100); check(#asked == 0 and #log == 0, "skinned without a knife"); check(T.UI.CHOP.text():find("take a knife"), "text without knife")
    E.inHand = knife; E.tick(40); check(#asked == 1 and asked[1][1] == wolf and asked[1][2] == 2, "not skinned"); E.tick(20); check(#asked == 1, "asked again while skinning")
    wolf.HasBeenSkinned, wolf.CurrentlyBeingHarvested, wolf.lootAll = 1, 0, false; E.tick(100); check(#asked == 2 and asked[2][2] == 1, "loot not taken: " .. #asked); check(#log == 0 and T.UI.CHOP.text():find("Take the rest"), "text with loot left")
    E.inHand = pick; E.tick(100); check(#log == 0 and #asked == 2, "loot destroyed"); wolf.IsSkeleton = 1; E.inHand = knife; E.tick(40); check(#log == 0, "bones with a knife"); E.inHand = pick; E.tick(300); check(wolf.n == 5, "bones: " .. tostring(wolf.n))
    check(pet.HasBeenSkinned == 0 and not asked[3], "own animal skinned")
    -- skinning that never happens: three tries, then left alone
    local w2 = corpse("BP_Wolf_Corpse_C", 3900, 5000); E.byClass.BP_GOAP_Corpse_C = { w2 }; asked = {}; E.me.OnInteract = function(self, ty) asked[#asked + 1] = { self.look, ty } end; E.inHand = knife; E.tick(900); check(#asked == 3, "tries: " .. #asked)
    -- several corpses at once; the host's timer can be shortened by the host only; knives from the game's table
    do
        local U, I = T.UI.CHOP, T.UI.ITM
        local function fresh(n) off(); local L = {}; for i = 1, n do L[i] = corpse("BP_Deer_Corpse_C", 3800 + i * 30, 5000); L[i].but = nil end; E.byClass.BP_GOAP_Corpse_C = L; asked = {}; U.single = nil; S.mineOn, S.mineCorpse = true, true; E.inHand = knife; return L end
        local lim = 1e9
        E.me.OnInteract = function(self, ty)
            asked[#asked + 1] = { self.look, ty, E.t }
            if ty == 1 then self.look.IsSkeleton = 1; return end
            local n = 0; for _, c in ipairs(E.byClass.BP_GOAP_Corpse_C) do if c.CurrentlyBeingHarvested == 1 then n = n + 1; if n >= lim then c.CurrentlyBeingHarvested, c.due = 0, nil end end end
            self.look.CurrentlyBeingHarvested, self.look.due = 1, E.t + 3
        end
        local function run(n) for _ = 1, n do E.tick(1); for _, c in ipairs(E.byClass.BP_GOAP_Corpse_C) do if c.due and E.t >= c.due then c.HasBeenSkinned, c.CurrentlyBeingHarvested, c.due = 1, 0, nil end end end end
        local L = fresh(3); run(45); local but = 0; for _, a in ipairs(asked) do if a[2] == 2 then but = but + 1 end end
        check(but == 3, "not all at once: " .. but); check(U.text():find("Skinning 3 corpses"), U.text()); for _, a in ipairs(asked) do check(a[2] == 2, "loot while skinning") end
        run(300); for i, c in ipairs(L) do check(c.HasBeenSkinned == 1 and c.IsSkeleton == 1, "corpse " .. i .. " not finished") end; check(not U.single, "single although it works")
        -- the game stops the first one when a second is asked: back to one at a time, all get done
        lim = 1; L = fresh(3); run(900); for i, c in ipairs(L) do check(c.HasBeenSkinned == 1, "one at a time: corpse " .. i) end
        check(U.single and E.logHas("one at a time now"), "fallback"); lim = 1e9
        S.skinMany = false; L = fresh(2); run(30); check(#asked == 1, "switch: " .. #asked); S.skinMany = true
        -- speed: host changes the time once, a client never
        local function dur(c) return U.parts(c)[3].c end
        S.skinSpeed = 4; L = fresh(1); run(30); check(near(dur(L[1]).BaseSkinningDuration, 0.5, 0.001), "host speed " .. dur(L[1]).BaseSkinningDuration)
        L = fresh(1); E.me.OnInteract = function(self, ty) asked[#asked + 1] = {} end; run(500); check(#asked >= 2 and near(dur(L[1]).BaseSkinningDuration, 0.5, 0.001), "divided again: " .. dur(L[1]).BaseSkinningDuration)
        E.AUTH = false; L = fresh(1); run(30); check(#asked == 1 and dur(L[1]).BaseSkinningDuration == 2, "client changed the time"); E.AUTH = true; S.skinSpeed = 1
        -- skinning value of the knife in the hand; an item without tool data must not crash the game (0.18.0 did)
        local tb = I.table
        local tool = { Metal_Knife = "Metal_Knife_D" }
        I.table = function(cls) return { FindRow = function(_, n)
            E.rowName(n)
            if cls == "ItemsStaticTable" then return n ~= "No_Row" and { ToolDamage = { RowName = E.str(tool[n] or "None") } } or nil end
            return { Skinning_Efficiency = 1.5 } end } end
        L = fresh(1); run(20); check(U.C.knife == 1.5, "knife in hand: " .. tostring(U.C.knife))
        check(U.eff("Knife_Rack") == nil and U.eff("No_Row") == nil and U.eff(nil) == nil and U.eff("") == nil, "item without tool data")
        I.table = function() return nil end; check(U.eff("Metal_Knife") == nil, "no table"); I.table = tb
        menu("Player"); T.M.scrollTo(9999); E.tick(5); check(not E.shown():find("best knife") and not E.shown():find("Best knife"), "knife button still there"); close()
        off(); S.mineCorpse = false; E.inHand = nil
    end
    -- one range for all: corpses beyond 3.5 m are tried; when the server does not react, back to 3.5 m
    do
        local PM, U = T.PM, T.UI.CHOP
        S.mineOn, S.mineCorpse, S.mineRange, E.inHand = true, true, 6, knife; U.single = nil; PM.far, PM.farBad = {}, nil
        local function setup(x) local c = corpse("BP_Deer_Corpse_C", E.me.loc.X + x, 5000); E.byClass.BP_GOAP_Corpse_C = { c }; asked = {}; E.me.OnInteract = function(self, ty) asked[#asked + 1] = { self.look, ty }; if self.look.far then return end; if ty == 2 then self.look.HasBeenSkinned = 1 else self.look.IsSkeleton = 1 end end; return c end
        local c = setup(560); E.tick(60); check(c.HasBeenSkinned == 1, "not skinned from 5 m"); check(PM.far.skin == true, "works from far")
        PM.far = {}; c = setup(560); c.far = true; E.tick(300); check(#asked == 1 and PM.far.skin == false, "far try: " .. #asked); check(not U.single, "distance taken for something else")
        E.tick(200); check(#asked == 1, "goes on from too far"); c.far = nil; local l = E.me.loc; E.me.loc = E.vec(l.X + 300, l.Y, l.Z); E.tick(80); check(c.HasBeenSkinned == 1, "not skinned from close up"); E.me.loc = l
        PM.far, PM.farBad = {}, nil; S.mineRange = 4.5; off(); S.mineCorpse = false; E.byClass.BP_GOAP_Corpse_C = {}
    end
    -- an axe does not mine ore, and the three switches are in the menu
    off(); E.byClass.BP_GOAP_Corpse_C = {}; E.me.loc = E.vec(3700, 1000, 0); E.inHand = axe; E.iron.VoxelState.bIsFullyMined = 0; S.mineOn = true; E.tick(200); check(#log == 0, "ore hit with an axe"); off()
    menu("Visuals"); E.tick(5); check(not E.shown():find("Mine ores"), "miner still in Visuals"); close(); menu("Player"); E.tick(5); T.M.scrollTo(400); E.tick(5); local sh = E.shown(); check(sh:find("Auto miner") and sh:find("Mine ores") and sh:find("Mine trees") and sh:find("Mine corpses"), "switches"); close()
    kslo.GetComponentBounds = gcb; E.chop = nil; 
    E.byClass.TreeBase, E.byClass.BP_StaticItem_TreePrimitive_C, E.byClass.BP_GOAP_Corpse_C = nil, nil, nil; E.me.loc, E.inHand, E.AUTH = me0, hand, auth; E.tick(20)
end

-- item spawner ----------------------------------------------------------------------
do
    local S, bag = T.S, E.me.BackpackInventory
    local w0 = bag.CurrentWeight
    local I = T.UI.ITM
    local function ids() local t = {}; for _, it in ipairs(I.find()) do t[#t + 1] = it.id end return t end
    local function pics() local n = 0; for _, w in ipairs(E.widgets) do if w.soft and w.vis == 3 then n = n + 1 end end return n end
    local function btn(label) E.clickText("^" .. label .. "$") end
    menu("Item spawn"); E.tick(1); check(pics() == 0, "white boxes while loading"); E.tick(60)
    check(E.logHas("items: 34 names read"), "list"); check(E.itemReads == 1, "list read " .. E.itemReads .. " times"); check(E.logHas("items: 33 of 34 with the game's own name"), "names")
    check(pics() == 33, "pictures: " .. pics()); check(E.shown():find("Pickaxe Rack"), "item without a picture has no name"); check(E.shown():find("34 items"), "count")
    local loads = E.picLoads; E.tick(100); check(E.picLoads == loads, "pictures loaded again and again")
    E.type("pick"); E.tick(5); check(#ids() == 3 and ids()[1] == "Pickaxe_Rack", "search " .. table.concat(ids(), ",")); check(E.picLoads == loads, "search loads known pictures again")
    E.type(" iron"); E.tick(5); check(#ids() == 1 and ids()[1] == "Iron_Pickaxe", "two words"); E.press("DEL"); E.type("oak"); E.tick(5); check(ids()[1] == "Wood", "the game's name"); E.press("DEL"); E.type("wood"); E.tick(5); check(ids()[1] == "Wood", "id")
    E.press("DEL"); E.type("zzz"); E.tick(5); check(E.shown():find("No item with this name") and pics() == 0, "no hit"); btn("Clear"); E.tick(5); check(#ids() == 34, "clear")
    -- categories: field guide with its names and order, together with search and favourites
    local function cats() local t = {}; for _, c in ipairs(I.cats) do t[#t + 1] = c.name .. "=" .. c.n end return table.concat(t, ",") end
    check(cats() == "Raw Materials=31,Tools & Gear=2,Other=1", "categories " .. cats()); check(E.guideAsks == 34, "asked " .. E.guideAsks)
    btn("Tools & Gear"); E.tick(5); check(#ids() == 2 and E.shown():find("2 items"), "category"); E.type("iron"); E.tick(3); check(#ids() == 1, "category and search")
    btn("Raw Materials"); E.tick(3); check(#ids() == 0 and E.shown():find("in this category"), "empty category"); E.press("DEL"); btn("Other"); E.tick(3); check(#ids() == 1 and ids()[1] == "Pickaxe_Rack", "other")
    btn("All"); E.tick(5); check(#ids() == 34, "all")
    local function again() I.named, I.nameAt, I.guide, I.cats = nil, nil, nil, nil; for _, it in ipairs(I.list) do it.guide, it.part, it.cat = nil, nil, nil end; E.tick(20) end
    E.guideErr, E.guideAsks = true, 0; again(); check(cats() == "Tools=2,Resources=30,Other=2" and E.guideAsks == 1 and E.logHas("field guide not usable"), "without field guide " .. cats())
    E.guideErr, E.guideEmpty = nil, true; again(); check(cats() == "Tools=2,Resources=30,Other=2", "empty field guide " .. cats()); E.guideEmpty = nil; again(); check(#I.cats == 3 and I.cats[1].name == "Raw Materials", "field guide again")
    -- pictures that never arrive, and a UE4SS that refuses the call: names instead, nothing white, no error
    local P = T.UI.PIC
    local function fresh() for _, e in ipairs(P.all) do e.widget:SetVisibility(1) end; P.reset() end
    E.noPics = true; fresh(); E.tick(150); check(pics() == 0 and E.shown():find("Metal Part 7"), "names when pictures never come"); E.noPics = nil
    E.picErr = true; fresh(); E.tick(30); check(pics() == 0 and E.logHas("pictures: not loaded") and E.shown():find("Iron Pickaxe"), "names when the call fails"); E.picErr = nil; fresh(); E.tick(60); check(pics() == 33, "pictures are back")
    -- scrolling: list made longer than the window
    local keep = I.list; I.list = {}; for i = 1, 400 do I.list[i] = keep[(i - 1) % #keep + 1] end; I.ver = I.ver + 1; E.tick(3)
    check(I.top == 0, "top"); E.press("PAGE_DOWN"); E.tick(3); local r1 = I.top; check(r1 == I.rows, "page down"); E.wheel.MouseScrollDown = true; E.tick(1); E.wheel.MouseScrollDown = nil; E.tick(2); check(I.top == r1 + 1, "wheel " .. I.top)
    for _ = 1, 20 do E.press("PAGE_DOWN") end; E.tick(3); check(I.top == math.ceil(400 / 11) - I.rows, "end of the list " .. I.top); for _ = 1, 20 do E.press("PAGE_UP") end; E.tick(3); check(I.top == 0, "start of the list")
    I.list = keep; I.ver = I.ver + 1; E.type("iron p"); E.tick(5)
    -- choose with a click on the tile
    check(not E.find("^Give$"), "Give without an item"); E.press("RETURN"); E.tick(30); check(#E.given == 0, "enter without an item")
    do local w; for _, e in ipairs(E.widgets) do if e.soft == "Iron_Pickaxe" and e.vis == 3 then w = e end end; E.click(w.slotRef.pos.X + 5, w.slotRef.pos.Y + 5); E.tick(5); check(I.sel == "Iron_Pickaxe" and E.shown():find("50 g"), "tile click") end
    -- host: one, then ten, each row handed over whole
    E.AUTH = true; E.tick(5); btn("Give"); E.tick(60); check(#E.given == 1 and E.given[1] == "Iron_Pickaxe" and E.logHas("items: Iron_Pickaxe arrived as host, bags"), "one item: " .. #E.given)
    E.clickText("^10$"); E.tick(3); btn("Give"); E.tick(400); check(#E.given == 11, "ten items: " .. #E.given); check(E.shown():find("Iron Pickaxe: 10 sent"), "text")
    -- favourites stay after a search is cleared, and are not part of a profile
    btn("Favourite"); E.tick(5); check(S.itemFav == "Iron_Pickaxe" and E.shown():find("Remove favourite"), "favourite"); E.press("DEL"); btn("Favourites %(1%)"); E.tick(5); check(#ids() == 1 and ids()[1] == "Iron_Pickaxe", "only favourites"); btn("Favourites %(1%)"); E.tick(5); check(#ids() == 34, "all again")
    btn("Remove favourite"); E.tick(5); check(S.itemFav == "", "favourite not removed"); E.press("DEL"); E.type("iron p")
    -- stop
    E.clickText("^100$"); E.tick(3); btn("Give"); E.tick(60); local n = #E.given; E.clickText("^Stop$"); E.tick(100); check(n > 11 and #E.given <= n + 1, "stop: " .. n .. " " .. #E.given)
    -- client: one item, ten seconds, then the rest; the next job does not wait
    S.itemN = 10; E.AUTH, S.itemOk = false, false; E.given = {}; E.tick(5); btn("Give"); E.tick(100); check(#E.given == 1, "client: not only a test item " .. #E.given)
    check(E.shown():find("First item sent"), "waiting text"); E.tick(1100); check(#E.given == 10 and S.itemOk and E.logHas("arrived as client"), "client: " .. #E.given)
    -- a server that ignores it: stop, and it does not count as safe
    E.noItem = true; S.itemOk = false; E.given = {}; btn("Give"); E.tick(900); check(#E.given == 1 and not S.itemOk and E.logHas("no weight gained"), "ignored: " .. #E.given)
    S.itemOk = true; E.given = {}; btn("Give"); E.tick(900); check(#E.given == 5, "ignored, known server: " .. #E.given); E.noItem = nil
    -- UE4SS cannot hand the data over
    E.itemErr = true; E.given = {}; btn("Give"); E.tick(100); check(#E.given == 1 and E.logHas("items: request failed"), "error: " .. #E.given); E.itemErr = nil
    -- after a kick the first click only asks
    S.itemOk, S.itemKick, S.itemN = false, true, 1; E.given = {}; btn("Give"); E.tick(30); check(#E.given == 0, "no question after a kick"); E.press("RETURN"); E.tick(30); check(#E.given == 1, "second click, with enter")
    E.tick(700); S.itemOk, S.itemKick = false, false; E.press("DEL"); E.AUTH = true; bag.CurrentWeight = w0; close(); E.tick(10)
end

-- no recoil, no spread --------------------------------------------------------------
do
    local S = T.S
    local ds = { E.gunFire.FirearmData, E.gunAmmo.FirearmData, E.gunLook.FirearmData }
    local function rec(d) local v = d.VisualData; return table.concat({ d.RecoilAmount.X, d.RecoilAmount.Y, v.VisualRecoil, v.FireShakeScale, v.FireShakeAimScale, v.FireShakeCrouchScale }, " ") end
    local function spr(d) return table.concat({ d.HipAccuracy.X, d.HipAccuracy.Y, d.AimAccuracy.X, d.AimAccuracy.Y, d.VisualData.ChargeShakeAccuracyMultiplier }, " ") end
    local R, P = "1.5 -0.5 2 1 0.75 0.5", "3 2 0.5 0.25 1"
    local function all(f, want, msg) for i, d in ipairs(ds) do local g = f(d); check((want == 0 and not g:find("[1-9]")) or g == want, msg .. " copy " .. i .. ": " .. g) end end
    S.ammoOn, S.gunSpeed, S.gunDmg, S.wallShot = false, 1, 1, false
    E.AUTH = true; E.inHand = E.gun; E.tick(20); all(rec, R, "changed while off")
    S.noRecoil = true; E.tick(10); all(rec, 0, "recoil"); all(spr, P, "spread changed by the recoil switch"); check(ds[1].DamageMultiplier == 1.5 and ds[1].LaunchForce == 600, "damage changed")
    S.noSpread = true; E.tick(10); all(spr, 0, "spread"); check(E.logHas("no recoil for BP_SkeletalItem_Rifle_C, its own values: RecoilAmount.X 1.5") or E.logHas("no recoil for BP_SkeletalItem_Rifle_C"), "own values not in the log")
    S.noRecoil = false; E.tick(10); all(rec, R, "recoil not given back"); all(spr, 0, "spread lost"); S.noSpread = false; E.tick(10); all(spr, P, "spread not given back")
    -- client: only the recoil; host turns into client: spread comes back
    E.AUTH = false; S.noRecoil, S.noSpread = true, true; E.tick(10); all(rec, 0, "recoil as client"); all(spr, P, "spread as client")
    E.AUTH = true; E.tick(10); all(spr, 0, "spread as host"); E.AUTH = false; E.tick(10); all(spr, P, "spread stays as client"); E.AUTH = true
    -- put away while changed, switched off, taken out again; and the same with the switch still on
    S.gunDmg = 4; E.tick(10); check(ds[1].DamageMultiplier == 6, "damage"); E.inHand = nil; E.tick(20); S.noRecoil, S.noSpread, S.gunDmg = false, false, 1; E.tick(20); E.inHand = E.gun; E.tick(20)
    all(rec, R, "put away: recoil"); all(spr, P, "put away: spread"); check(ds[1].DamageMultiplier == 1.5, "put away: damage " .. ds[1].DamageMultiplier)
    S.gunDmg, S.noRecoil = 4, true; E.tick(10); E.inHand = E.bow; E.tick(20); E.inHand = E.gun; E.tick(20); check(ds[1].DamageMultiplier == 6, "multiplied twice after a weapon change: " .. ds[1].DamageMultiplier)
    S.gunDmg, S.noRecoil = 1, false; E.tick(20); all(rec, R, "after a weapon change"); check(ds[1].DamageMultiplier == 1.5, "after a weapon change: damage")
    E.inHand = nil; E.tick(10)
end

-- rifle list: only reads, finds effects, attachments and the item that carries one -----
do
    local asked, given = #E.fxAsk, #E.given
    menu("Combat"); E.clickText("^Write the list$"); E.tick(2); check(E.shown():find("Reading"), "no progress"); E.tick(900)
    check(E.shown():find("rifle_stats.txt"), "no result in the menu"); close()
    local f = assert(io.open(T.UI.LST.file)); local x = f:read("a"); f:close()
    for _, w in ipairs({ "Food_Stew (Food Stew) [type 0, merge 1, players true]: BaseFirearmDamage_+% 10, BaseMaxHealth 75", "Barrel (Match Barrel): BaseRangedAccuracy_+% 60", "Metal_Part_1_S: BaseRangedAccuracy_+% 60", "Rifle [spread hip 1.8/1.8, sights 0.5/0.55]: -", "Round [damage 70",
        "Focus (Focus Fire) [tree Combat_Firearms] you have 1 of 2: 1) BaseRangedAccuracy_+% 10  2) BaseRangedAccuracy_+% 25", "Rifles (Rifle Redress) [tree Combat_Firearms] you have 0 of 1" }) do
        check(x:find(w, 1, true), "missing in the list: " .. w) end
    for _, w in ipairs({ "Grip", "Boots", "Tea", "Metal_Part_2_S", "Stackfood", "Cook", "table not readable" }) do check(not x:find(w, 1, true), "should not be in the list: " .. w) end
    check(#E.fxAsk == asked and #E.given == given, "sent something"); check(not errors(), tostring(errors()))
    T.UI.LST.start(); E.tick(2); T.UI.LST.leave(); check(not T.UI.LST.J, "goes on after a world change")
    os.remove(T.UI.LST.file)
end

-- creatures that appear while a long ore search runs (user, 27 Dec) ---------------
do
    local S, w = T.S, E.wolf
    local keep, all, ores = {}, E.byClass.IcarusNPCCharacter, E.byClass.VoxelResource
    for _, k in ipairs({ "esp", "espCreature", "espOre", "aimOn" }) do keep[k] = S[k] end
    S.esp, S.espCreature, S.espOre = true, true, true
    E.byClass.IcarusNPCCharacter = { E.bear }
    local many = {}; for i = 1, 3000 do many[i] = ores[1] end
    E.byClass.VoxelResource = many
    E.tick(600)
    local old, late = w.loc, 0
    w.loc = E.vec(3000, 0, 0)
    for r = 1, 12 do                                             -- at 12 moments of the search
        E.byClass.IcarusNPCCharacter = { E.bear }; E.tick(400 + r * 17)
        local function shown() for _, e in ipairs(T.ESP.list) do if e.actor == w then return true end end end
        local w8 = 0; while shown() and w8 < 600 do E.tick(1); w8 = w8 + 1 end; check(not shown(), "wolf stays in the list")
        E.byClass.IcarusNPCCharacter = { E.bear, w }
        local n = 0; while not shown() and n < 600 do E.tick(1); n = n + 1 end
        late = math.max(late, n)
        local c = 0; for _, e in ipairs(T.ESP.npcs) do if e.actor == w then c = c + 1 end end; check(c == 1, "wolf " .. c .. " times in the list")
        E.tick(200); c = 0; for _, e in ipairs(T.ESP.npcs) do if e.actor == w then c = c + 1 end end; check(c == 1, "wolf " .. c .. " times after the next search")
    end
    check(late <= 14, "new creature shown after " .. late .. " frames")
    print("  new creature shown after at most " .. late .. " frames")
    w.loc = old; E.byClass.IcarusNPCCharacter, E.byClass.VoxelResource = all, ores
    for k, v in pairs(keep) do S[k] = v end
    E.tick(300)
end

-- aim with a gun: measuring, running target, ping ---------------------------------
do
    local S, SH, w = T.S, T.SHOT, E.wolf
    local all, old, auth, oldP = E.byClass.IcarusNPCCharacter, w.loc, E.AUTH, S.aimPart
    E.byClass.IcarusNPCCharacter = { w }
    S.wallShot, S.gunSpeed, S.gunDmg, S.drawSpeed, S.shotPath = false, 1, 1, 1, false
    E.inHand = E.rifle or E.inHand
    local gun = E.gun or E.rifle or E.bow
    E.inHand = gun; E.camRot = { Pitch = 0, Yaw = 0, Roll = 0 }
    S.aimOn, S.aimLead, S.aimPart, S.aimSmooth, S.aimCone, S.aimRange, S.aimExtra = true, true, 1, 0, 40, 100, 0
    w.loc = E.vec(3000, 0, 0); E.tick(100)
    local name = SH.name
    SH.load()[name] = nil
    local fc = SH.ctl
    local n = 0
    local function shot(v, who, hit, impulse)
        n = n + 1
        local o = E.actor("BP_Bullet_C", 900, 0, 0)
        local b = E.U({ FiringPlayer = who, HasValidHit = hit or false, HasRicocheted = false, NumBounces = 0, SpawnLocation = E.vec(0, 20, -10), FireData = { Impulse = E.vec(impulse or 600, 0, 0), TimeFired = n }, CachedBallisticData = { Weight = 0.0035, GravityScale = 1 } }, "BP_BallisticBehaviour_Base_C")
        o.K2_GetComponentsByClass = function() return E.arr({ b }) end
        E.byClass.IcarusProjectileComponent = { E.U({ Velocity = E.vec(v, 0, 0), ProjectileGravityScale = 1, GetOwner = function() return o end }, "IcarusProjectileComponent") }
        fc.LastFireTime = (fc.LastFireTime or 0) + 1; E.tick(30); E.byClass.IcarusProjectileComponent = nil; E.tick(5)
    end
    local function speed() local d = SH.load()[name]; return d and d.k * SH.force end
    shot(4005, E.friend); check(not speed(), "a friend's bullet was measured")
    shot(4005, E.me, true); check(near(speed() or 0, 600 / 0.0035, 200), "own bullet after its hit: " .. tostring(speed()))
    shot(4005, E.me); check(near(speed(), 600 / 0.0035, 200) and E.logHas("known, ignored"), "slow bullet replaced the measurement (log of 25 Dec): " .. speed())
    shot(150000, E.me); check(near(speed(), 150000, 200), "real shot not taken over")
    -- old file: thrown away
    local f = io.open(SH.file, "w"); f:write(name .. "|6.675000|1.0000|600.00\n"); f:close(); SH.db = nil; check(not SH.load()[name], "old measurement still used"); SH.db = nil
    shot(150000, E.me); SH.db = nil; check(near(speed(), 150000, 200), "new file not read back")
    -- running target, 6 m/s across, smoothing 80 and 95: the view stays on it
    local function run(steps, before)
        local y = -900
        E.ctrl = { Pitch = 0, Yaw = 0, Roll = 0 }; w.vel = E.vec(0, 600, 0); w.loc = E.vec(3000, y, 0); E.held.ThumbMouseButton = nil; E.tick(20); E.held.ThumbMouseButton = true
        for _ = 1, steps do y = y + 30; w.loc = E.vec(3000, y, 0); E.tick(1) end
        return E.ctrl.Yaw, y
    end
    E.AUTH = true
    for _, sm in ipairs({ 0, 80, 95 }) do
        S.aimSmooth = sm
        local yaw, y = run(sm == 95 and 100 or 60)
        local want = math.deg(math.atan(y + 600 * 0.02, 3000))
        check(near(yaw, want, sm == 95 and 0.5 or 0.35), "behind a running animal, smoothing " .. sm .. ": " .. yaw .. " wanted " .. want)
    end
    -- client: one ping ahead; extra lead on top; host: no ping
    S.aimSmooth = 0; E.me.PlayerState.Ping = 25; E.AUTH = false; E.tick(40)
    local yaw, y = run(60); check(near(yaw, math.deg(math.atan(y + 600 * 0.12, 3000)), 0.35), "ping not counted: " .. yaw)
    S.aimExtra = 100; yaw, y = run(60); check(near(yaw, math.deg(math.atan(y + 600 * 0.22, 3000)), 0.35), "extra lead: " .. yaw); S.aimExtra = 0
    E.AUTH = true; E.tick(40); yaw, y = run(60); check(near(yaw, math.deg(math.atan(y + 600 * 0.02, 3000)), 0.35), "ping as host: " .. yaw)
    -- it comes straight at you, or lands from a jump: the line must still go through the animal, not into the ground (user, 27 Dec)
    E.AUTH = false; E.camAt = E.vec(0, 0, 110)                       -- eyes 110 cm above the middle of the animal
    for _, c in ipairs({ { 25, 500, -1200, 0, 0 }, { 40, 500, -1200, 0, 0 }, { 40, 250, -1200, 0, 0 }, { 40, 150, -1200, 0, 0 }, { 40, 800, -900, 0, -900 }, { 40, 500, -900, 500, -700 } }) do
        local ping, d, vx, vy, vz = table.unpack(c)
        E.me.PlayerState.Ping = ping; w.loc, w.vel = E.vec(d, 0, 0), E.vec(0, 0, 0); E.ctrl = { Pitch = 0, Yaw = 0, Roll = 0 }; E.tick(60)
        local flat, cam = E.ctrl.Pitch, T.Cam
        w.vel = E.vec(vx, vy, vz); E.tick(6)
        local low = (math.tan(math.rad(flat)) - math.tan(math.rad(E.ctrl.Pitch))) * d      -- how much lower the line is at the animal
        check(low < 15, string.format("aims into the ground: %.0f cm too low at %d cm, ping %d ms", low, d, ping * 4))
        if vy > 0 then check(E.ctrl.Yaw > 3, "sideways lead lost: " .. E.ctrl.Yaw) else check(math.abs(E.ctrl.Yaw) < 2, "turned round: " .. E.ctrl.Yaw) end
    end
    E.camAt = nil; E.me.PlayerState.Ping = 25; w.vel = nil; E.tick(40)
    -- moved by its animation: the velocity reads 0
    y = -900; w.vel = E.vec(0, 0, 0); E.held.ThumbMouseButton = nil; E.tick(20); E.AUTH = false; E.tick(40); E.held.ThumbMouseButton = true
    for _ = 1, 60 do y = y + 30; w.loc = E.vec(3000, y, 0); E.tick(1) end
    check(near(E.ctrl.Yaw, math.deg(math.atan(y + 600 * 0.12, 3000)), 0.4), "way of the animal not used: " .. E.ctrl.Yaw)
    fc.LastFireTime = fc.LastFireTime + 1; E.tick(40); check(E.logHas("aim shot: .* target %d%.%d m/s, .* ping 100 ms, .*health"), "no log of the shot")
    -- where the bullet went; and it is logged with the lead switched off, too
    check(E.logHas("bullet not found"), "bullet found although there is none")
    w.loc = E.vec(3000, 0, 0); S.aimLead = false; T.UI.AIM.shots = 0; E.tick(60); shot(150000, E.me); E.tick(40)
    check(E.logHas("at the body, lead OFF, sights no, spread hip 3/2 aim 0.5/0.25; bullet passes 20 cm beside and 10 cm below the point; health"), "way of the bullet not in the log"); S.aimLead = true
    -- lead off and the target runs: said on the screen, and the speed is in the log, also after the first 40 shots
    T.UI.AIM.shots, S.aimLead, w.vel = 100, false, E.vec(0, 900, 0); E.tick(5); fc.LastFireTime = fc.LastFireTime + 1; E.tick(40)
    check(E.logHas("target 9.0 m/s, .* lead OFF"), "running target not logged"); check(E.logHas("Lead is OFF: shots land behind"), "no hint")
    S.aimLead, w.vel = true, nil
    -- a hit makes the head jerk: the view must not flick with it, but still get there (user, 26 Dec)
    do
        w.loc, w.vel = E.vec(3000, 0, 0), E.vec(0, 0, 0); S.aimPart, S.aimSmooth = 2, 80
        local head, off = w.CriticalArea_Head, 0
        local get = head.K2_GetComponentLocation; head.K2_GetComponentLocation = function(self) local l = get(self); return E.vec(l.X, l.Y + off, l.Z) end
        E.ctrl = { Pitch = 0, Yaw = 0, Roll = 0 }; E.tick(100); local y0 = E.ctrl.Yaw
        off = 60; E.tick(1); local step = E.ctrl.Yaw - y0; local want = math.deg(math.atan(60, 3000))
        check(step < want * 0.6, "view flicks with the head: " .. step .. " of " .. want); E.tick(40); check(near(E.ctrl.Yaw - y0, want, 0.15), "view does not follow the head: " .. E.ctrl.Yaw - y0)
        head.K2_GetComponentLocation = get; S.aimPart, S.aimSmooth = 1, 0; E.tick(20)
    end
    -- the target is gone after the shot (killed, corpse): the aim goes on with the next one (log of 26 Dec, 22:10)
    w.loc = E.vec(3000, 0, 0); T.UI.AIM.shots = 0; E.tick(60); fc.LastFireTime = fc.LastFireTime + 1; E.tick(3); check(T.UI.AIM.proof, "shot not noted")
    local iv = rawget(w, "IsValid"); w.IsValid = function() return false end; E.byClass.IcarusNPCCharacter = {}; E.tick(200); check(not E.logHas("ERROR in aim"), "error when the target is gone"); check(E.logHas("aim shot: .*health 60 %-> gone"), "target gone is not in the log"); check(not T.UI.AIM.proof, "shot stays open")
    w.IsValid = iv; E.byClass.IcarusNPCCharacter = { w }; w.loc = E.vec(3000, 900, 0); E.tick(300); check(near(E.ctrl.Yaw, math.deg(math.atan(900, 3000)), 1), "aim is dead after a kill: " .. E.ctrl.Yaw)
    menu("Combat"); S.aimLead = false; E.tick(5); check(E.shown():find("Lead is OFF"), "no warning"); S.aimLead = true; close()
    -- a burst: the bullet that fits is taken, not one that flew elsewhere
    do
        T.UI.AIM.shots = 0; w.loc = E.vec(3000, 0, 0); E.tick(100)
        local function bullet(iy, t) local o = E.actor("BP_Bullet_C", 900, 0, 0); local b = E.U({ FiringPlayer = E.me, HasValidHit = true, HasRicocheted = false, NumBounces = 0, SpawnLocation = E.vec(0, 0, 0), FireData = { Impulse = E.vec(590, iy, 0), TimeFired = t }, CachedBallisticData = { Weight = 0.0035, GravityScale = 1 } }, "BP_BallisticBehaviour_Base_C")
            o.K2_GetComponentsByClass = function() return E.arr({ b }) end; return E.U({ Velocity = E.vec(0, 0, 0), ProjectileGravityScale = 1, GetOwner = function() return o end }, "IcarusProjectileComponent") end
        E.byClass.IcarusProjectileComponent = { bullet(200, 900), bullet(2, 900), bullet(-150, 900) }; fc.LastFireTime = fc.LastFireTime + 1; E.tick(60)
        check(E.logHas("bullet passes 10 cm beside and 0 cm %a+ the point %(best of 3 bullets%)"), "wrong bullet of the burst"); E.byClass.IcarusProjectileComponent = nil
    end
    E.held.ThumbMouseButton = nil; w.vel, w.loc = nil, old; E.byClass.IcarusNPCCharacter = all; E.AUTH = auth; E.me.PlayerState.Ping = nil; E.inHand = nil
    S.aimOn, S.aimPart, S.aimSmooth, S.aimCone, S.aimRange = false, oldP, 80, 12, 80; E.tick(60)
end

-- currencies ------------------------------------------------------------------------
do
    local C, S = T.UI.CUR, T.S
    local a = '{\r\n\t"UserID": "7656",\r\n\t"MetaResources": [\r\n\t\t{\r\n\t\t\t"MetaRow": "Refund",\r\n\t\t\t"Count": 30\r\n\t\t},\r\n\t\t{\r\n\t\t\t"MetaRow": "Credits",\r\n\t\t\t"Count": 1250\r\n\t\t}\r\n\t],\r\n\t"Talents": [ { "RowName": "A", "Rank": 1 } ]\r\n}'
    check(C.with(a, "Credits", 77) == a:gsub("1250", "77"), "more than the number changed")
    local b = C.with(a, "Biomass", 5); local L = C.parse(b); check(#L == 3 and C.count(L, "Biomass") == 5 and C.count(L, "Credits") == 1250 and b:gsub(', { "MetaRow": "Biomass", "Count": 5 }', "") == a, "new currency")
    check(C.with('{"MetaResources":[],"A":1}', "Credits", 1) == '{"MetaResources":[ { "MetaRow": "Credits", "Count": 1 } ],"A":1}', "empty list")
    for _, bad in ipairs({ "", "[]", '{"A":1}', '{"MetaResources":null}', '{"MetaResources":[{"MetaRow":"Credits","Count":1,"X":2}]}', '{"MetaResources":[{"MetaRow":"Credits","Count":1},]}',
        '{"MetaResources":[{"MetaRow":"Credits","Count":1.5}]}', '{"MetaResources":[],"MetaResources":[]}', "\255\254{", '{"MetaResources":[' }) do check(C.with(bad, "Credits", 1) == nil, "accepted: " .. bad) end
    -- in the menu: found through the installer's path, two clicks, undo, the game writing over it
    local dir = HERE .. "/out/save"; os.execute('rm -rf "' .. dir .. '"; mkdir -p "' .. dir .. '/Icarus/Saved/PlayerData/7656"')
    local p = dir .. "/Icarus/Saved/PlayerData/7656/Profile.json"
    local function get() return C.slurp(p) end
    menu("Bonuses"); check(E.shown():find("Profile.json not found"), "no note without a file"); close()
    C.put(p, a); C.put(HERE .. "/out/run/IcarusTrainer/profile_path.txt", p .. "\r\n")
    local env = os.getenv; os.getenv = function(k) return k == "LOCALAPPDATA" and dir or env(k) end; C.sep, C.at = "/", nil
    menu("Bonuses"); E.tick(5); check(E.shown():find("You have 1250 Ren"), "amount not shown: " .. tostring(C.why))
    E.clickText("^Add 1000 Ren$", 0); E.tick(3); check(get() == a, "changed with one click")
    E.clickText("^Sure%?$", 0); E.tick(3); check(get() == a:gsub("1250", "2250"), "not added"); check(E.shown():find("You have 2250 Ren"), "new amount not shown")
    check(C.slurp(dir .. "/Icarus/Saved/IcarusTrainer_7656_last.json") == a and C.slurp(dir .. "/Icarus/Saved/IcarusTrainer_7656_" .. os.date("%Y-%m-%d") .. ".json") == a, "backups")
    E.tick(150); check(E.logHas("Credits in the file after 6 s: 2250, written 2250"), "check after 6 s")
    E.clickText("^Undo: Ren back to 1250$", 0); E.tick(3); check(get() == a, "undo")
    C.put(p, a); E.tick(150); S.curSel, S.curAdd = 5, 100; E.tick(3); E.clickText("^Add 100 Uranium Rods$", 0); E.tick(3); E.clickText("^Sure%?$", 0); E.tick(3)
    check(C.count(C.parse(get()), "Exotic_Uranium") == 100, "uranium"); C.put(p, a); E.tick(150); check(E.logHas("The game changed this currency again, now 0"), "game wrote over it")
    C.put(p, (a:gsub("1250", "999990"))); S.curSel, S.curAdd = 1, 1000; C.add(1000); check(C.count(C.parse(get()), "Credits") == 1000000, "limit")
    close(); os.getenv = env; os.remove(HERE .. "/out/run/IcarusTrainer/profile_path.txt"); C.path, C.at, C.undo, C.check, C.sep = nil, nil, nil, nil, nil; S.curSel = 1
end

-- the overlay goes away while a menu of the game is open ------------------------
do
    local S = T.S
    S.esp, S.espCreature, S.infoOn = true, true, true; E.tick(200)
    check(E.shown():find("Conifer Wolf  Lv") and E.shown():find("Oxygen"), "ESP before the menu")
    E.pc.bShowMouseCursor = true; E.tick(3)
    check(not E.shown():find("Conifer Wolf") and not E.shown():find("Oxygen") and lines() == 0, "overlay over the game's menu: " .. E.shown():sub(1, 200))
    E.tick(60); check(not E.shown():find("Conifer Wolf"), "comes back while the menu is open")
    check(E.logHas("game menu: cursor true, main menu widget visible true"), "menu log")
    E.pc.bShowMouseCursor = false; E.tick(5); check(E.shown():find("Conifer Wolf  Lv") and E.shown():find("Oxygen"), "ESP not back after the menu")
    S.hideInMenu = false; E.pc.bShowMouseCursor = true; E.tick(5); check(E.shown():find("Conifer Wolf  Lv"), "hidden although it is off")
    E.pc.bShowMouseCursor = false; S.hideInMenu = true; E.tick(5)
    menu("Visuals"); E.tick(5); check(E.shown():find("Conifer Wolf  Lv"), "ESP hidden in the trainer's own menu"); close(); E.tick(5)
end

-- the freecam has its own field of view --------------------------------------------
do
    local S = T.S
    S.fov = 0; S.freecam = true; E.tick(5)
    local c = E.spawned.CameraComponent
    check(c.FieldOfView == 90 and c.bConstrainAspectRatio == false, "freecam starts with the game's view")
    S.fov = 120; E.tick(3); check(c.FieldOfView == 120, "FOV slider in freecam: " .. c.FieldOfView)
    S.fov = 60; E.tick(30); check(c.FieldOfView == 60 and E.logHas("freecam: field of view set 60"), "second FOV")
    S.fov = 0; E.tick(3); check(c.FieldOfView == 90, "FOV back to the game's"); S.freecam = false; E.tick(5)
end

-- no text of the menu over another one, over a switch or outside the window ------------
do
    local S = T.S
    local function boxes()
        local t = {}
        for _, w in ipairs(E.widgets) do
            local s = w.slotRef
            if w.vis == 3 and w.text and w.text ~= "" and s and s.z and s.pos and w.fontSize and s.align and s.align.Y == 0.5 and not w.frame then
                local tw = T.UI.textW(w.text, w.fontSize, w.bold)
                t[#t + 1] = { x = s.pos.X - tw * s.align.X, y = s.pos.Y, w = tw, h = w.fontSize * 0.8, z = s.z, text = w.text }
            end
        end
        return t
    end
    local seen = 0
    for _, auth in ipairs({ true, false }) do for _, size in ipairs({ 10, 13, 18 }) do
        E.AUTH = auth; S.menuSize = size; S.profile, S.profiles = "Default", "Default|Cave run with bow 1234|WWWWWWWWWWWWWWWWWWWWWWWW"; S.holdTime = 0.8; E.tick(5)
        for _, tab in ipairs({ "Visuals", "ESP Style", "Combat", "Weapons", "Info", "Player", "Item spawn", "Bonuses", "Navigation", "World", "Keybinds", "Settings" }) do
            menu(tab); T.M.fullH = 0; E.tick(60); check(T.M.fullH <= 850 or T.M.scrollMax > 0, tab .. ": too tall without a scroll bar, " .. T.M.fullH); check(T.M.win[4] <= 1080 or tab == "Item spawn", tab .. " taller than the screen")
            local b, win, z = boxes(), T.M.win, nil
            for _, a in ipairs(b) do if a.text == "TRAINER" then z = a.z end end
            local m = {}
            for _, a in ipairs(b) do if a.z == z and a.x >= win[1] - 5 then m[#m + 1] = a end end
            check(#m > 15, "menu texts not found on " .. tab)
            for i, a in ipairs(m) do
                seen = seen + 1
                check(a.x + a.w <= win[1] + win[3] - 8, string.format("%s (size %d, host %s): '%s' leaves the window", tab, size, tostring(auth), a.text))
                for j = i + 1, #m do
                    local c = m[j]
                    if math.abs(a.y - c.y) < (a.h + c.h) * 0.5 and a.x < c.x + c.w and c.x < a.x + a.w then
                        check(false, string.format("%s (size %d, host %s): '%s' over '%s'", tab, size, tostring(auth), a.text, c.text))
                    end
                end
            end
            close(); E.tick(3)
        end
    end end
    check(seen > 1000, "too few texts checked: " .. seen)
    E.AUTH = true; S.menuSize = 13; S.holdTime = 1; S.profile, S.profiles = "", ""; E.tick(10)
end

-- any key -------------------------------------------------------------------
do
    local S = T.S
    local function cell(row) T.M.scrollTo(300); E.tick(2); local w = assert(E.find("^" .. row .. "$"), row); E.click(w.slotRef.pos.X + 226 * S.menuSize / 13, w.slotRef.pos.Y); E.tick(3) end
    S.keysOn = false; E.tick(5)                                  -- its rows have the same names as the table
    menu("Keybinds")
    cell("No fog"); check(E.find("^Wheel up$") and E.find("^Shift left$"), "key list missing")
    E.press("OEM_FIVE"); E.tick(3); check(S.key_noFog == "OEM_FIVE", "symbol key: " .. S.key_noFog)
    for _, n in ipairs({ "RIGHT_MOUSE_BUTTON", "SPACE", "DEL", "UP_ARROW", "PAUSE", "RETURN" }) do cell("No fog"); E.press(n); E.tick(3); check(S.key_noFog == n, n .. " not bound: " .. S.key_noFog) end
    cell("No fog"); E.press("ESCAPE"); E.tick(3); check(S.key_noFog == "RETURN", "Esc changed the key")
    cell("No fog"); E.press("BACKSPACE"); E.tick(3); check(S.key_noFog == "", "Backspace does not clear")
    cell("No fog"); E.clickText("^Mouse left$"); E.tick(3); check(S.key_noFog == "LEFT_MOUSE_BUTTON", "left mouse: " .. S.key_noFog)
    cell("No fog"); E.press("F8"); E.tick(3); check(S.key_noFog == "LEFT_MOUSE_BUTTON" and T.M.open, "menu key bound")
    cell("No fog"); E.clickText("^Shift left$"); E.tick(3); check(S.key_noFog == "LeftShift", "shift: " .. S.key_noFog)
    close()
    S.noFog = false; E.tick(3); E.held.LeftShift = true; E.tick(10); check(S.noFog == true, "shift toggles once"); E.held.LeftShift = nil; E.tick(3)
    E.held.LeftShift = true; E.tick(3); check(S.noFog == false, "second press"); E.held.LeftShift = nil; E.tick(3)
    S.kmode_noFog = 2; E.held.LeftShift = true; E.tick(3); check(S.noFog == true, "hold on"); E.held.LeftShift = nil; E.tick(3); check(S.noFog == false, "hold off"); S.kmode_noFog = 1
    S.key_noFog = "MouseScrollUp"; E.wheel.MouseScrollUp = true; E.tick(1); E.wheel.MouseScrollUp = nil; E.tick(2); check(S.noFog == true, "wheel"); S.noFog = false
    S.key_noFog = "SPACE"; E.press("SPACE"); check(S.noFog == true, "space"); S.noFog, S.key_noFog = false, ""
    E.tick(5)
end

-- minimap, speed row, scroll bar, miner toast ------------------------------------
do
    local S, HUD, ESP = T.S, T.HUD, T.ESP
    S.freecam = false; E.tick(120)
    check(E.shown():find("|Speed|") and E.shown():find("|5.0 m/s"), "speed row")
    S.infoSpeed = false; E.tick(10); check(not E.shown():find("|5.0 m/s"), "speed row stays"); S.infoSpeed = true
    check(HUD.box.map and #ESP.map > 0, "no minimap"); check(E.shown():find("|N|") and E.shown():find("|100 m|"), "map texts")
    local keep, L, tick = ESP.map, E.me.loc, ESP.merge
    ESP.merge = function() end
    local col = { 0.123, 0.5, 0.5 }
    local function dot(dx, dy, kind, hunts)
        ESP.map = { { x = L.X + dx, y = L.Y + dy, z = L.Z, d = 1, col = col, kind = ESP.K[kind], hunts = hunts } }; E.tick(8)
        local b = HUD.box.map
        for _, w in ipairs(E.widgets) do
            local c, s = w.col, w.slotRef
            if w.vis == 3 and c and (c.R or c[1]) == 0.123 then return s.pos.X + s.size.X / 2 - b[1] - b[3] / 2, s.pos.Y + s.size.Y / 2 - b[2] - b[4] / 2 end
        end
    end
    local R = S.mapSize / 2 - 5
    local yaw = E.camRot.Yaw
    local function at(what, x, y, wx, wy) check(x and near(x, wx, 1) and near(y, wy, 1), what .. ": " .. tostring(x) .. "," .. tostring(y)) end
    E.camRot.Yaw = 0; S.mapTurn = true
    local x, y = dot(5000, 0, "ore"); at("in front is up", x, y, 0, -R / 2)
    x, y = dot(0, 5000, "ore"); at("right is right", x, y, R / 2, 0)
    E.camRot.Yaw = 90; x, y = dot(0, 5000, "ore"); at("turned: in front is up", x, y, 0, -R / 2)
    x, y = dot(5000, 0, "ore"); at("turned: left", x, y, -R / 2, 0)
    S.mapTurn = false; x, y = dot(5000, 0, "ore"); at("north up: +X is right", x, y, R / 2, 0)
    x, y = dot(0, -5000, "ore"); at("north up: -Y is up", x, y, 0, -R / 2)
    check(dot(20000, 0, "ore") == nil, "ore outside the range drawn"); x, y = dot(20000, 0, "creature", true); at("hunter at the edge", x, y, R, 0)
    -- players are bigger than the rest, never dropped by the dot limit, and held at the edge
    local function size() for _, w in ipairs(E.widgets) do local c = w.col; if w.vis == 3 and c and (c.R or c[1]) == 0.123 then return w.slotRef.size.X end end end
    dot(5000, 0, "ore"); local so = size(); dot(5000, 0, "creature"); local sc = size(); x, y = dot(20000, 0, "player"); local sp = size()
    check(sp >= 1.5 * so and sp >= 1.5 * sc, "player dot " .. sp .. ", ore " .. so .. ", creature " .. sc); at("player at the edge", x, y, R, 0)
    ESP.merge, ESP.map, S.mapTurn, E.camRot.Yaw = tick, keep, true, yaw
    -- the switches work alone, whatever Visuals says
    local function kinds() E.tick(300); local t = {}; for _, e in ipairs(ESP.map) do t[e.kind.id] = true end return t end
    local vis = { "espPlayers", "espCreature", "espTame", "espOre", "espDeep", "espExotic" }
    for _, k in ipairs(vis) do S[k] = false end
    local t = kinds(); check(t.player and t.creature and t.ore, "map needs the switches of Visuals"); check(ESP.map[1].kind.id == "player", "players not first")
    for _, e in ipairs(ESP.list) do check(not (e.kind.id == "player" or e.kind.id == "creature" or e.kind.id == "ore"), "label although switched off in Visuals") end
    S.mapPlayers = false; t = kinds(); check(not t.player and t.creature and t.ore, "players off")
    S.mapPlayers, S.mapAnimals = true, false; t = kinds(); check(t.player and not t.creature and not t.tame and t.ore, "animals off")
    S.mapAnimals, S.mapOres = true, false; t = kinds(); check(t.creature and not t.ore and not t.deep and not t.exotic and t.cave, "ores off")
    S.mapOres, S.mapOther = true, false; t = kinds(); check(t.ore and not t.cave and not t.ship, "other off"); S.mapOther = true
    for _, k in ipairs(vis) do S[k] = true end
    -- moves with the labels off
    S.esp = false; E.tick(100); local b0 = E.wolf.loc; local w; for _, e in ipairs(ESP.map) do if e.name:find("Wolf") then w = e end end
    ESP.merge = function() end; E.wolf.loc = E.vec(b0.X + 777, b0.Y, b0.Z); E.tick(6); check(w and near(w.x, b0.X + 777, 1), "creature stands still on the map"); E.wolf.loc = b0; ESP.merge = tick; S.esp = true; E.tick(100)
    S.mapOn = false; E.tick(8); check(not HUD.box.map and not E.shown():find("|N|"), "map stays"); S.mapOn = true
    -- labels off: the map goes on
    S.esp = false; E.tick(300); check(#ESP.map > 0 and #ESP.list == 0, "map needs the labels"); S.esp = true; E.tick(100)
    -- scroll
    menu("Player"); E.tick(60); local M = T.M
    check(M.scrollMax > 0, "Player does not scroll"); check(E.shown():find("SURVIVAL"), "top")
    local function inside() local b, z = M.win[2] + M.win[4], E.find("^TRAINER$").slotRef.z; for _, w in ipairs(E.widgets) do local s = w.slotRef; if w.vis == 3 and w.text and s and s.pos and s.z == z and s.pos.X > M.win[1] + 200 and s.pos.X < M.win[1] + M.win[3] and s.pos.Y > b then return w.text end end end
    check(not inside(), "text below the window")
    E.wheel.MouseScrollDown = true; E.tick(60); E.wheel.MouseScrollDown = nil; E.tick(3)
    check(M.scroll == M.scrollMax, "wheel: " .. M.scroll .. " of " .. M.scrollMax); check(E.shown():find("Sort backpack") and not E.shown():find("SURVIVAL"), "bottom not shown"); check(not inside(), "text below the window after scrolling")
    E.wheel.MouseScrollUp = true; E.tick(60); E.wheel.MouseScrollUp = nil; E.tick(3); check(M.scroll == 0, "wheel up")
    E.click(M.win[1] + M.win[3] - 14, M.win[2] + M.win[4] - 50); E.tick(3); check(M.scroll == M.scrollMax, "click on the bar"); M.scrollTo(0)
    for _ = 1, 60 do E.press("DOWN_ARROW") end; E.tick(5); check(M.scroll > 0, "arrow keys do not scroll"); close()
    menu("Info"); check(M.scroll == 0, "scroll kept on another tab"); close()
    -- toast of the miner
    S.key_mineOn, S.kmode_mineOn, S.mineOn = "F6", 1, false
    E.press("F6"); E.tick(2); check(E.shown():find("Auto miner enabled"), "toast on"); E.press("F6"); E.tick(2); check(E.shown():find("Auto miner disabled"), "toast off"); S.key_mineOn = ""
end

-- middle of the head, keybind panel, crosshair ----------------------------------
do
    local S, HUD, ESP, AIM = T.S, T.HUD, T.ESP, T.UI.AIM
    S.keysOn = true; E.tick(120)
    local w, e = E.wolf, nil
    for _, n in ipairs(ESP.npcs) do if n.actor == w or n.key == w:GetAddress() then e = n end end
    check(e, "no wolf in the list")
    local mesh, lc = w.Mesh, w.CriticalArea_Head:K2_GetComponentLocation()
    local function at(what, X, Y, Z) local x, y, z = AIM.point(e, 2); check(near(x, X, 0.5) and near(y, Y, 0.5) and near(z, Z, 0.5), string.format("%s: %.1f %.1f %.1f, expected %.1f %.1f %.1f", what, x, y, z, X, Y, Z)) end
    local function again() ESP.boneSets = {}; for _ = 1, 3 do E.tick(1); AIM.point(e, 2) end end
    again(); at("no hit shape: middle of the crit zone", lc.X, lc.Y, lc.Z)
    -- the head bone sits 10 cm behind the middle of the crit zone, the hit shape 16 cm in front of the bone, bone turned by 90 degrees
    local sock = mesh.GetSocketLocation
    mesh.GetSocketLocation = function(m, n) if n:ToString() == "head" then return E.vec(lc.X, lc.Y - 10, lc.Z) end return sock(m, n) end
    mesh.GetSocketRotation = function() return { Pitch = 0, Yaw = 90, Roll = 0 } end
    mesh.K2_GetComponentScale = function() return E.vec(2, 2, 2) end
    local function body(bone, geom) return E.U({ BoneName = E.str(bone), AggGeom = setmetatable(geom, { __index = function() return E.arr({}) end }) }, "SkeletalBodySetup") end
    local neck = body("neck", { SphereElems = E.arr({ { Center = E.vec(99, 99, 99), Radius = 50 } }) })
    mesh.SkeletalMesh.PhysicsAsset = E.U({ SkeletalBodySetups = E.arr({ neck, body("head", { SphylElems = E.arr({ { Center = E.vec(8, 0, 3), Radius = 10, Length = 12 } }) }) }) }, "PhysicsAsset")
    again(); at("middle of the hit shape", lc.X, lc.Y + 6, lc.Z + 6)
    check(E.logHas("head middle: BP_NPC_Wolf_Character_C from the hit shape of bone head"), "log")
    -- two parts: the bigger one counts more; a far shape stays inside the crit zone (radius 25)
    mesh.SkeletalMesh.PhysicsAsset = E.U({ SkeletalBodySetups = E.arr({ body("head", { BoxElems = E.arr({ { Center = E.vec(4, 0, 0), X = 10, Y = 10, Z = 30 }, { Center = E.vec(8, 0, 0), X = 10, Y = 10, Z = 10 } }) }) }) }, "PhysicsAsset")
    again(); at("two boxes: the small one does not count", lc.X, lc.Y - 2, lc.Z)
    -- large deer: skull, a jaw of the same size class, and big antlers outside of the crit zone
    local function box(x, y, z, a) return { Center = E.vec(x, y, z), X = a, Y = a, Z = a } end
    mesh.SkeletalMesh.PhysicsAsset = E.U({ SkeletalBodySetups = E.arr({ body("head", { BoxElems = E.arr({ box(5, 0, 40, 30), box(6, 0, 1, 10), box(4, 0, -1, 10), box(0, 20, 35, 25), box(9, 0, 0, 3) }) }) }) }, "PhysicsAsset")
    again(); at("skull without antlers", lc.X, lc.Y, lc.Z); check(E.logHas("skull = 2 of 5 parts"), "log of the parts")
    mesh.SkeletalMesh.PhysicsAsset = E.U({ SkeletalBodySetups = E.arr({ body("head", { BoxElems = E.arr({ box(5, 0, 40, 30), box(0, 20, 35, 25) }) }) }) }, "PhysicsAsset")
    again(); at("only antlers: middle of the crit zone", lc.X, lc.Y, lc.Z)
    mesh.SkeletalMesh.PhysicsAsset = E.U({ SkeletalBodySetups = E.arr({ body("head", { ConvexElems = E.arr({ { ElemBox = { Min = E.vec(50, -5, -5), Max = E.vec(60, 5, 5) } } }) }) }) }, "PhysicsAsset")
    again(); at("kept in the crit zone", lc.X, lc.Y + 20, lc.Z)
    -- aim with the smoothing off ends exactly there
    mesh.SkeletalMesh.PhysicsAsset = E.null("PhysicsAsset"); mesh.GetSocketLocation = sock; again(); at("empty physics asset", lc.X, lc.Y, lc.Z)

    -- head too small for the spread: body, but only then; the body is the biggest hit shape
    do
        local SH, d0 = T.SHOT, e.d
        mesh.GetSocketLocation = function(m, n) if n:ToString() == "head" then return E.vec(lc.X, lc.Y - 10, lc.Z) end return sock(m, n) end
        mesh.SkeletalMesh.PhysicsAsset = E.U({ SkeletalBodySetups = E.arr({ body("neck", { SphereElems = E.arr({ { Center = E.vec(0, 0, 0), Radius = 9 } }) }), body("head", { SphereElems = E.arr({ { Center = E.vec(5, 0, 0), Radius = 10 } }) }),
            body("spine_01", { SphylElems = E.arr({ { Center = E.vec(3, 0, 0), Radius = 30, Length = 60 } }) }) }) }, "PhysicsAsset")
        local ctl, merge = SH.ctl, ESP.merge; ESP.merge = function() end; SH.tick = SH.tick
        local deg = 0; AIM.spread = function() return deg end
        local sp = sock(mesh, E.str("spine_01")); ESP.boneSets = {}
        local function near2(what, X, Y, Z) local x, y, z = AIM.point(e); check(near(x, X, 0.5) and near(y, Y, 0.5) and near(z, Z, 0.5), string.format("%s: %.1f %.1f %.1f, expected %.1f %.1f %.1f", what, x, y, z, X, Y, Z)) end
        local part = S.aimPart; S.aimPart = 2; AIM.onBody = nil
        for _ = 1, 3 do E.tick(1); AIM.point(e, 2) end
        e.d = 3300; near2("no spread: head", lc.X, lc.Y, lc.Z)
        deg = 0.55; near2("33 m with sights: body", sp.X, sp.Y + 6, sp.Z); local x = AIM.point(e, 2); check(near(x, lc.X, 0.5), "asked for the head")
        e.d = 1900; near2("a bit closer: stays on the body", sp.X, sp.Y + 6, sp.Z); e.d = 1500; near2("15 m: head", lc.X, lc.Y, lc.Z); e.d = 1900; near2("19 m from the head: stays", lc.X, lc.Y, lc.Z)
        e.d = 3300; S.aimAuto = false; near2("switch off", lc.X, lc.Y, lc.Z); S.aimAuto = true
        S.aimPart = 1; near2("body", sp.X, sp.Y + 6, sp.Z)
        -- a Moa: body at once; another animal after two bullets through the head without damage
        S.aimPart, AIM.onBody, deg, e.d = 2, nil, 0, 1200; near2("head again", lc.X, lc.Y, lc.Z)
        local cn = e.cn; e.cn = "BP_NPC_Moa_Character_C"; near2("Moa: body", sp.X, sp.Y + 6, sp.Z); e.cn = cn
        local shot = { cn = cn, rad = 17, hp = 440, p = { 1000, 0, 0 }, ray = { x = 0, y = 0, z = 0, dx = 1, dy = 0, dz = 0 } }
        AIM.learn(shot, 440); AIM.learn(shot, 300); AIM.learn(shot, 440); check(not AIM.shy(cn), "learned too early")
        shot.p = { 1000, 0, 15 }; AIM.learn(shot, 440); AIM.learn(shot, 440); check(not AIM.shy(cn), "bullets beside the head count"); shot.p = { 1000, 0, 5 }
        AIM.learn(shot, 440); check(AIM.shy(cn), "not learned"); near2("learned: body", sp.X, sp.Y + 6, sp.Z); AIM.learned, AIM.through = nil, nil
        S.aimPart, AIM.onBody, e.d, ESP.merge = part, nil, d0, merge; mesh.GetSocketLocation = sock; mesh.SkeletalMesh.PhysicsAsset = E.null("PhysicsAsset"); ESP.boneSets = {}; E.tick(3)
    end
    -- keybind panel
    for k in pairs(S) do if k:sub(1, 4) == "key_" then S[k] = "" end end
    S.keysMenu = false; E.tick(5); check(not HUD.box.keys, "panel without keys"); S.keysMenu = true
    S.key_esp, S.key_noFog, S.kmode_noFog, S.noFog, S.key_tpCross = "F6", "F7", 2, false, "F9"
    E.tick(5); local sh = E.shown(); check(sh:find("INSERT") and sh:find("F6|ESP") and sh:find("F7|No fog %(hold%)") and sh:find("F9|Teleport to crosshair"), "rows: " .. sh)
    check(not sh:find("Fullbright"), "feature without a key listed")
    local b4 = HUD.box.keys; S.key_fullbright = "F10"; E.tick(5); local b5 = HUD.box.keys; check(near(b5[4] - b4[4], 20, 0.1), "height does not follow the list")
    S.keysSize = 24; E.tick(5); local big = HUD.box.keys; check(big[3] > b5[3] * 1.8 and near(big[4], b5[4] * 2, 1), "size slider")
    check(big[1] >= 0 and big[1] + big[3] <= 1920 and big[2] >= 0 and big[2] + big[4] <= 1080, "panel off the screen")
    local n = 0; for _, id in ipairs({ "espCreature", "espOre", "espItem", "infoOn", "mapOn", "keysOn", "chOn", "freecam", "fcTeleport", "tpBack", "addMark", "keepStamina", "keepOxygen", "speed", "jump", "timeScale", "worldSpeed", "npcBones", "shotPath", "aimOn", "aim", "reach", "noOver", "noWait", "ammoOn", "wallShot", "mineOn", "mineOre", "mineTree", "mineCorpse", "repairOn", "repairNow", "sortInv" }) do S["key_" .. id] = "OEM_FIVE"; n = n + 1 end
    S.keysSize = 26; E.tick(5); local all = HUD.box.keys; check(all[4] <= 1080 and all[2] >= 0 and all[2] + all[4] <= 1080.5, "long list leaves the screen: " .. all[4])
    S.keysOn = false; E.tick(5); check(not HUD.box.keys and not E.shown():find("INSERT"), "panel stays")
    for k in pairs(S) do if k:sub(1, 4) == "key_" then S[k] = "" end end
    S.key_esp, S.key_aim, S.kmode_noFog, S.keysSize = "F6", "XBUTTON_ONE", 1, 12

    -- column SHOW in tab Keybinds: what the panel lists; the table scrolls and has normal letters
    S.keysOn, S.key_noFog, S.key_tpCross = true, "F7", "F9"; E.tick(5); check(E.shown():find("F7") and E.shown():find("F9"), "both listed at first")
    S.keysOn = false; menu("Keybinds"); local M = T.M; M.scrollTo(0); E.tick(5)
    check(M.scrollMax > 0 and M.win[4] <= 1080, "Keybinds does not scroll"); check(E.find("^ESP$") and not E.find("^Sort backpack$"), "top of the list")
    for _, q in ipairs(E.texts()) do if q.text == "Creatures" or q.text == "Toggle" then check(q.fontSize >= 12, q.text .. " too small: " .. q.fontSize) end end
    M.scrollTo(300); E.tick(5); local q = assert(E.find("^No fog$")); E.click(q.slotRef.pos.X + 526, q.slotRef.pos.Y); E.tick(5)
    check(S.kshow_noFog == false and S.kshow_tpCross == true, "switch SHOW")
    E.wheel.MouseScrollDown = true; E.tick(80); E.wheel.MouseScrollDown = nil; E.tick(3); check(M.scroll == M.scrollMax and E.find("^Sort backpack$") and not E.find("^ESP$"), "wheel to the end")
    M.scrollTo(0); E.tick(2); M.focus = 0; for _ = 1, 80 do E.press("DOWN_ARROW") end; E.tick(5); check(M.scroll > 0, "arrow keys")
    close(); S.keysOn = true; E.tick(5); sh = E.shown(); check(not sh:find("F7") and sh:find("F9|Teleport to crosshair"), "hidden row still in the panel")
    S.kshow_noFog, S.key_noFog, S.key_tpCross = true, "", ""

    -- crosshair: even around the middle of the screen, in whole pixels
    local function parts() local r = {}; for _, q in ipairs(T.UI.hud.cross.r) do if q.shown then local s = q.slot; r[#r + 1] = { s.pos.X, s.pos.Y, s.size.X, s.size.Y } end end return r end
    S.chOn = false; E.tick(5); check(#parts() == 0, "crosshair although off")
    S.chOn, S.chEdge = true, false
    for _, c in ipairs({ { 1, 4 }, { 2, 1 }, { 3, 5 } }) do for t = 1, 4 do
        S.chStyle, S.chThick = c[1], t; E.tick(5); local r = parts(); check(#r == c[2], "style " .. c[1] .. ": " .. #r .. " parts")
        local x1, y1, x2, y2 = 1e9, 1e9, -1e9, -1e9
        for _, q in ipairs(r) do x1, y1, x2, y2 = math.min(x1, q[1]), math.min(y1, q[2]), math.max(x2, q[1] + q[3]), math.max(y2, q[2] + q[4]); check(q[1] % 1 == 0 and q[2] % 1 == 0, "half pixels") end
        check(math.abs((x1 + x2) / 2 - 960) <= 0.5 and math.abs((y1 + y2) / 2 - 540) <= 0.5, "not in the middle: " .. (x1 + x2) / 2 .. "," .. (y1 + y2) / 2)
    end end
    S.chEdge = true; E.tick(5); check(#parts() == 10, "dark edge")
    E.me.bIsAiming = true; E.tick(5); check(#parts() == 0, "stays with the sights"); S.chSights = false; E.tick(5); check(#parts() == 10, "switch for the sights")
    E.me.bIsAiming = false; S.chSights, S.chOn, S.chStyle, S.chThick, S.keysOn = true, false, 1, 2, true; E.tick(5)
end

-- effects: keep the good ones, take off the bad ones -----------------------------
do
    local S, FX = T.S, T.UI.FX
    local function run(sec) for _ = 1, sec * 20 do E.tick(1); E.fxTick(0.05) end end
    local function has(rn) for _, c in ipairs(E.fx) do if c.rn == rn then return c end end end
    local function clean() for i = #E.fx, 1, -1 do E.fx[i] = nil end; for i = #E.fxAsk, 1, -1 do E.fxAsk[i] = nil end; FX.mem, FX.tries = {}, {} end
    -- off: nothing is asked
    E.addFx("Food_Stew", 65); E.addFx("Bleeding", 100); run(10); check(#E.fxAsk == 0, "asked although off")
    -- host: the clock stands still
    S.fxKeep = true; run(30); local st = has("Food_Stew"); check(st and st.RemainingTime > 52 and #E.fxAsk == 0, "host clock"); S.fxKeep = false; run(5); check(st.RemainingTime < 50.5, "clock does not go on after switching off")
    -- client: renewed near the end, once per run, for ever
    E.AUTH = false; clean(); S.fxOk = false; S.fxKeep = true; E.addFx("Food_Stew", 100); E.addFx("Stackfood", 90); E.addFx("Sheltered", 20); E.addFx("Hidden_Debuff", 500); E.fxDef.Wet = { 0, 1, true }; E.addFx("Wet", 120)
    run(300); check(has("Food_Stew") and has("Stackfood"), "effect ran out"); check(not has("Sheltered") and not has("Wet"), "short effect or wetness kept")
    local a, b = 0, 0; for _, q in ipairs(E.fxAsk) do if q == "+Food_Stew" then a = a + 1 elseif q == "+Stackfood" then b = b + 1 elseif q ~= "-Food_Stew" then check(false, "asked for " .. q) end end
    check(has("Food_Stew").CachedFinalEffectiveness == 100 and has("Stackfood").CachedFinalEffectiveness == 100, "renewed too weak: " .. has("Food_Stew").CachedFinalEffectiveness)
    check(a >= 3 and a <= 5 and b >= 3 and b <= 5, "requests: " .. a .. ", " .. b); check(S.fxOk, "client not counted as safe")
    local n = 0; for _, c in ipairs(E.fx) do if c.rn == "Stackfood" then n = n + 1 end end; check(n <= 2, "stacked up: " .. n)
    -- switched off: they end by themselves
    S.fxKeep = false; run(110); check(not has("Food_Stew") and not has("Stackfood"), "still there after switching off")
    -- never gone in between, and as strong as before although the server adds 20 % itself
    clean(); S.fxKeep = true; E.fxBonus = 1.2; E.addFx("Food_Stew", 70, 70, 120); E.addFx("Meat", 70, 70, 90); local gap = 0
    for _ = 1, 300 * 20 do E.tick(1); E.fxTick(0.05); if not has("Food_Stew") or not has("Meat") then gap = gap + 1 end end
    check(gap == 0, "effect gone for " .. gap .. " frames"); check(has("Food_Stew").CachedFinalEffectiveness == 120 and math.abs(has("Meat").CachedFinalEffectiveness - 90) <= 1, "strength " .. has("Food_Stew").CachedFinalEffectiveness .. ", " .. has("Meat").CachedFinalEffectiveness)
    S.fxKeep, E.fxBonus = false, nil
    -- the server ignores it: a few tries, then quiet
    clean(); E.fxServer = false; S.fxKeep = true; E.addFx("Food_Stew", 70); run(200); check(#E.fxAsk >= 1 and #E.fxAsk <= 7, "tries: " .. #E.fxAsk); check(E.logHas("does not renew Food_Stew"), "log"); S.fxKeep = false; E.fxServer = true
    -- eaten again or removed by the game: not brought back
    clean(); S.fxKeep = true; E.addFx("Food_Stew", 500); run(5); table.remove(E.fx); run(20); check(#E.fxAsk == 0, "brought back an effect the game took away"); S.fxKeep = false
    -- bad ones: visible debuffs only
    clean(); E.addFx("Bleeding", 100); E.addFx("Hidden_Debuff", 100); E.addFx("Rain", 100); E.addFx("Food_Stew", 100)
    menu("Player"); T.M.scrollTo(300); E.tick(25); check(FX.text():find("%- Bleeding") and FX.text():find("%+ Food Stew"), FX.text()); FX.once, FX.next = true, 0; run(2); close()
    check(not has("Bleeding") and has("Hidden_Debuff") and has("Rain") and has("Food_Stew") and #E.fxAsk == 1, "button")
    S.fxClean = true; E.addFx("Bleeding", 100); run(3); check(not has("Bleeding"), "switch"); E.fxServer = false; clean(); E.addFx("Bleeding", 1000); run(30); check(#E.fxAsk == 3, "hammering the server: " .. #E.fxAsk)
    E.fxServer, S.fxClean, E.AUTH = true, false, true; clean(); check(not E.logHas("ERROR in effects"), "error")
end

-- panel background ------------------------------------------------------------
do
    menu("Info"); check(E.find("^Background %(all panels%)$"), "no background slider"); close()
    local function big() local n = 0; for _, w in ipairs(E.widgets) do local c = w.col; if w.vis == 3 and w.slotRef and w.slotRef.size and w.slotRef.size.X > 200 and w.slotRef.size.Y > 80 and c and c[4] and c[4] > 0.01 then n = math.max(n, c[4]) end end return n end
    T.S.infoBg = 100; E.tick(5); local a = big(); T.S.infoBg = 0; E.tick(5); local b = big(); T.S.infoBg = 80
    check(near(a, 1, 0.01) and b == 0, "background strength: " .. a .. " " .. b)
end

-- keybinds, profiles, reload ------------------------------------------------
E.press("F6"); E.tick(30); check(not E.shown():find("Conifer Wolf  Lv"), "F6 off"); E.press("F6"); E.tick(150)
check(E.shown():find("Conifer Wolf  Lv"), "F6 on")
menu("Settings"); E.type("mine"); E.press("RETURN"); E.tick(5); check(T.S.profile == "Mine", "profile: " .. tostring(T.S.profile) .. " / " .. tostring(T.S.profiles))
do -- Save button in the row
    local f = function(n) local h = io.open(HERE .. "/out/run/IcarusTrainer/profile_" .. n .. ".txt"); local s = h and h:read("a") or ""; if h then h:close() end; return s end
    local function btn(row, label)                                 -- the button of that label in the row of that profile
        local r = assert(E.find("^" .. row .. "$"), row)
        for _, w in ipairs(E.widgets) do
            if w.vis == 3 and w.text == label and w.slotRef and w.slotRef.pos and math.abs(w.slotRef.pos.Y - r.slotRef.pos.Y) < 3 then E.click(w.slotRef.pos.X, w.slotRef.pos.Y); E.tick(3); return true end
        end
        return false
    end
    T.S.espMax = 45; check(btn("Mine", "Save"), "no Save button"); check(f("Mine"):find("espMax = 45"), "Save does not write the profile")
    E.type("other"); E.press("RETURN"); E.tick(5); check(T.S.profile == "Other", "second profile")
    T.S.espMax = 70; check(btn("Mine", "Save") and f("Mine"):find("espMax = 45") and btn("Mine", "Sure?"), "another profile is overwritten without asking")
    check(f("Mine"):find("espMax = 70") and T.S.profile == "Mine", "second click does not save")
    T.S.espMax = 20; check(btn("Mine", "Load") and T.S.espMax == 70, "Load after Save"); T.S.espMax = 60
end
close()
T.S.speed, T.S.noFog, T.S.todScale, T.S.fullbright, T.S.worldSpeed = 2, true, 3, true, 1.5; E.tick(40)
check(E.mv.MaxWalkSpeed == 600 and not E.sky.ExponentialHeightFog.bVisible, "before reload")
menu(); E.clickText("^Reload trainer$"); E.tick(1)
check(E.world == 1, "game speed stays after a reload")
check(E.restarted and E.mv.MaxWalkSpeed == 300 and E.sky.ExponentialHeightFog.bVisible and near(E.tod.TimeScale, 1) and E.spawns[#E.spawns].destroyed, "reload leaves changes behind")
check(not errors(), tostring(errors()))
check(#E.touched == 0, tostring(E.touched[1]))
io.write(string.format("ALL %d CHECKS PASSED\n", passed))
