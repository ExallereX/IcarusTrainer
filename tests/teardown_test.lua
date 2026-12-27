-- Leaving a world: lua5.4 tests/teardown_test.lua
-- After a world is freed the trainer must not read, write or call any of its objects.
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ON = "menuAnim = false\nkeepOxygen = true\naimOn = true\nkmode_aim = 2\naimPart = 3\nholdTime = 0.2\nnoWait = true\nnoOver = true\nboostHost = true\nbWeight = 100\ndrawSpeed = 3\nreach = 3\ntimeScale = 2\nspeed = 1.5\nnoFog = true\nnoClouds = true\nnoScreenFx = true\nfullbright = true\ntodScale = 3\nfov = 100\nworldSpeed = 1.5\nshotAlways = true\nboneRange = 150\nboxRange = 150\nespCorpse = true\nplrLine = true\n"
ICT_TEST = {}
local passed = 0
local E
local function check(c, msg)
    if not c then
        for i = math.max(1, #E.logs - 12), #E.logs do io.write(E.logs[i]) end
        error("FAIL: " .. msg, 2)
    end
    passed = passed + 1
end
local function start(noHook, ticks)
    E = dofile(HERE .. "/mock.lua")
    E.src = HERE .. "/../trainer/IcarusTrainer/"
    if noHook then RegisterLoadMapPreHook = nil end
    E.withWorm = true; E.setup()
    E.inHand, E.ground = E.bow, -200
    E.wolf.Mesh.montage = E.montage("AM_Wolf_Bite", { 1.0 }, true); E.wolf.vel = E.vec(0, 500, 0)
    E.held.ThumbMouseButton = true
    E.load(HERE .. "/out/run_td/IcarusTrainer/", ON)
    E.tick(ticks or 400)
end
local function active(msg)
    check(E.mv.MaxWalkSpeed == 600 and E.me.InteractionTraceDistance == 900 and E.me.CustomTimeDilation == 2
        and not E.sky.ExponentialHeightFog.bVisible and E.world == 1.5 and E.tod.TimeScale == 3 and E.pc.fov == 100 and E.st.OxygenLevel == 1000, msg)
end
local function count(pat) local n = 0; for _, l in ipairs(E.logs) do if l:find(pat) then n = n + 1 end end return n end
local function untouched(msg) check(#E.touched == 0, msg .. ": " .. #E.touched .. " touches, first: " .. tostring(E.touched[1])) end
local function station() E.withWorm = true; E.setup(); E.pc.__class = "BP_IcarusPlayerControllerSpace_C" end

-- 1. LoadMap hook, everything already freed when it runs, at many points of the scans, menu open or not
for _, ticks in ipairs({ 400, 131, 134, 137, 140, 143, 146, 149, 152, 155, 158, 163, 171, 183, 199, 211 }) do
    start(false, ticks)
    if ticks == 400 then active("features not active before leaving") end
    if ticks > 150 and ticks % 2 == 1 then ICT_TEST.S.freecam = true; E.tick(2) end
    if ticks % 2 == 0 then E.press("INS"); E.tick(1) end
    E.freeWorld(); E.hooks.loadmap()
    untouched("inside LoadMap after " .. ticks)
    station(); E.t = E.t + 12; E.tick(200)
    untouched("station after " .. ticks)
    check(count("overlay attached") == 1, "overlay attached on the station")
    check(E.mv.MaxWalkSpeed == 400 and E.sky.ExponentialHeightFog.bVisible and E.pc.fov == nil, "values changed on the station")
end
E.freeWorld(); E.hooks.loadmap(); E.withWorm = true; E.setup(); E.t = E.t + 12; E.tick(500)
untouched("second world")
check(count("overlay attached") == 2, "overlay not back in the next world")
active("features not back in the next world")

-- 2. no LoadMap hook: the controller's level tells
start(true)
E.byClass.PlayerController = {}; E.pc.IsValid = function() return false end
E.tick(5); E.withWorm = true; E.setup(); E.tick(3)
check(E.logHas("no player pawn"), "pawn loss not noticed")
check(E.logHas("world change %(new level%)"), "new level not noticed")
E.tick(500)
check(count("overlay attached") == 2, "overlay not back (no hook)")
active("features not back (no hook)")

-- 3. pawn marked for destruction: nothing written to it
start()
E.me.bActorIsBeingDestroyed = true
E.mv.MaxWalkSpeed = 111; E.st.OxygenLevel = 5; E.tick(60)
check(E.mv.MaxWalkSpeed == 111 and E.st.OxygenLevel == 5, "writes on a dying pawn")

-- 4. the game's leave call pauses at once; same world after 15 s = carry on
start()
E.hooks["/Script/Icarus.IcarusPlayerControllerSurvival:MapTravelBackToHab"]()
E.st.OxygenLevel = 5; E.tick(100); check(E.st.OxygenLevel == 5, "not paused while leaving")
E.tick(250); check(E.st.OxygenLevel == 1000, "did not carry on")

-- 5. respawn: new pawn in the same world, the old one is alive and gets its values back
start()
do
    local old, oldMv, first = E.me, E.mv, E
    local function clone(o, over) local f = {}; for k, v in pairs(o) do if k ~= "__calls" and k ~= "IsValid" and k ~= "GetAddress" and k ~= "GetClass" then f[k] = v end end
        for k, v in pairs(over) do f[k] = v end; return E.U(f, o.__class) end
    local mv2 = clone(oldMv, { MaxWalkSpeed = 400, JumpZVelocity = 420 })
    local me2 = clone(old, { CharacterMovement = mv2, CustomTimeDilation = 1.0, InteractionTraceDistance = 300 })
    E.pc.Pawn, E.byClass.IcarusPlayerCharacter = me2, { me2, E.friend }
    E.tick(1)
    check(oldMv.MaxWalkSpeed == 400 and old.InteractionTraceDistance == 300 and old.CustomTimeDilation == 1, "old pawn keeps multiplied values")
    E.tick(200)
    check(mv2.MaxWalkSpeed == 600 and me2.InteractionTraceDistance == 900, "new pawn: " .. mv2.MaxWalkSpeed .. " " .. me2.InteractionTraceDistance)
    E.press("INS"); E.tick(3); E.clickText("^World$"); E.tick(3)
    local w = E.find("^No fog"); E.click(w.slotRef.pos.X + 2, w.slotRef.pos.Y); E.tick(30)
    check(E.sky.ExponentialHeightFog.bVisible, "fog lost after a respawn")
end

-- 6. mod restarted without a clean-up (UE4SS hot reload): multiplied values must not be multiplied again
start()
do
    local shared, me, mv = E.shared, E.me, E.mv
    ModRef = { GetSharedVariable = function(_, n) return shared[n] end, SetSharedVariable = function(_, n, v) shared[n] = v end }
    dofile(HERE .. "/out/run_td/IcarusTrainer/Scripts/main.lua"); E.tick(200)
    check(mv.MaxWalkSpeed == 600 and me.InteractionTraceDistance == 900 and E.tod.TimeScale == 3, "multiplied twice: " .. mv.MaxWalkSpeed .. " " .. me.InteractionTraceDistance .. " " .. E.tod.TimeScale)
end

-- 7. HUD root is a scale box: canvas goes inside, positions follow the canvas size
E = dofile(HERE .. "/mock.lua"); E.src = HERE .. "/../trainer/IcarusTrainer/"
E.rootClass, E.canvasSize = "ScaleBox", { X = 1280, Y = 720 }
E.withWorm = true; E.setup(); E.load(HERE .. "/out/run_td/IcarusTrainer/", "menuAnim = false\n"); E.tick(400)
check(E.logHas("overlay attached to UMG_UserInterface_C %(root Overlay%)") and E.logHas("factor 0.667"), "scaled root")
do
    local w = E.find("Exotics")       -- 300 m ahead, 30 m left: centre - 0.1 * half width
    check(math.abs(w.slotRef.pos.X - (640 - 64)) < 2, "label not on the scaled canvas: " .. w.slotRef.pos.X)
end
-- world change while riding
start()
E.moa.HasAuthority = E.me.HasAuthority; E.pc.Pawn = E.moa; E.tick(60); check(E.logHas("mount: riding"), "not riding")
E.freeWorld(); E.hooks.loadmap(); E.withWorm = true; E.setup(); E.t = E.t + 12; E.tick(500)
untouched("world change while riding")

-- repair as host while the world goes away
start()
E.AUTH = true; E.inHand = E.pick; E.pickDur.Value = 100; ICT_TEST.S.repairOn = true
E.tick(60); check((E.proxy.fix or 0) > 0, "no repair request")
E.freeWorld(); E.hooks.loadmap(); untouched("world change while repairing")

-- item spawner as a client: thrown out right after a request -> remembered, the job is gone
for _, known in ipairs({ false, true }) do
    start()
    local S = ICT_TEST.S
    E.AUTH = false; S.itemOk, S.itemKick, S.itemN = known, false, 100
    E.press("INS"); E.tick(5); E.clickText("^Item spawn$"); E.tick(20); E.type("iron"); E.tick(5); ICT_TEST.UI.ITM.sel = "Iron_Pickaxe"; E.tick(20); E.clickText("^Give$"); E.tick(60)
    check(#E.given > 0, "no item request")
    E.freeWorld(); E.hooks.loadmap(); untouched("world change while giving items")
    check(S.itemKick == not known, "items after a kick")
    E.setup(); E.t = E.t + 12; E.tick(300); check(#E.given == 0, "job goes on in the new world")
end

-- trees and corpses as a client: thrown out right after a request -> that switch goes off
for _, c in ipairs({ { "mineTree", "axe", false }, { "mineCorpse", "knife", false }, { "mineTree", "axe", true } }) do
    start()
    local S = ICT_TEST.S
    E.AUTH = false; E.me.loc = E.vec(3700, 1000, 0); E.inHand = E[c[2]]; S.chopOk, S.chopKick, S.mineOre, S.mineOn, S[c[1]] = c[3], false, false, true, true
    E.tick(60); check(E.chopAsk > 0, c[1] .. " did not ask")
    E.freeWorld(); E.hooks.loadmap(); untouched("world change with " .. c[1])
    check(S.mineOn == c[3] and S.chopKick == not c[3], c[1] .. " after a kick: " .. tostring(S[c[1]]))
end

-- effects as a client: thrown out right after a request -> both switches go off
for _, known in ipairs({ false, true }) do
    start()
    local S = ICT_TEST.S
    E.AUTH = false; S.fxOk, S.fxKick, S.fxClean, S.fxKeep = known, false, true, true; E.addFx("Bleeding", 100); E.addFx("Food_Stew", 100)
    E.tick(60); check(#E.fxAsk > 0, "effects did not ask")
    E.freeWorld(); E.hooks.loadmap(); untouched("world change with effects")
    check(S.fxClean == known and S.fxKeep == known and S.fxKick == not known, "effects after a kick")
end

-- ore miner as a client: thrown out right after a request -> off, and it stays off
for _, known in ipairs({ false, true }) do
    start()
    local S = ICT_TEST.S
    E.AUTH = false; E.me.loc = E.vec(3800, 1000, 0); E.inHand = E.pick; S.mineHitOk, S.mineOn = known, true
    E.tick(60); check(#E.mineAsk > 0, "miner did not ask")
    E.freeWorld(); E.hooks.loadmap(); untouched("world change while mining")
    check(S.mineOn == known and S.mineKick == not known, "after a kick: on " .. tostring(S.mineOn) .. ", known " .. tostring(known))
end

io.write(string.format("ALL %d TEARDOWN CHECKS PASSED\n", passed))
