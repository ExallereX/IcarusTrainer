-- Empty object properties: lua5.4 tests/null_test.lua
-- UE4SS returns an object around null for them. One call on it (other than IsValid) crashes the game.
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local passed, E = 0, nil
local function check(c, msg)
    if not c then
        for i = math.max(1, #E.logs - 8), #E.logs do io.write(E.logs[i]) end
        error("FAIL: " .. msg, 2)
    end
    passed = passed + 1
end
ICT_TEST = {}
local ON = "menuAnim = false\nkeepOxygen = true\naimOn = true\nkmode_aim = 2\naimPart = 3\nholdTime = 0.2\nnoWait = true\nnoOver = true\nboostHost = true\nbWeight = 100\ndrawSpeed = 3\nreach = 3\ntimeScale = 2\nspeed = 1.5\nnoFog = true\nnoClouds = true\nnoScreenFx = true\nfullbright = true\ntodScale = 3\nfov = 100\nworldSpeed = 1.5\nshotAlways = true\nboneRange = 150\nboxRange = 150\n"
    .. "espCorpse = true\nplrLine = true\nkey_sortInv = F9\nkey_addMark = F10\nkey_freecam = F11\nkey_fcTeleport = F12\nkey_tpCross = F5\n"
local function world() E = dofile(HERE .. "/mock.lua"); E.src = HERE .. "/../trainer/IcarusTrainer/"; E.withWorm = true; E.setup(); E.inHand, E.ground = E.bow, -200; E.wolf.Mesh.montage = E.montage("AM_Wolf_Bite", { 1.0 }, true) end
local function run()
    E.held.ThumbMouseButton = true
    E.load(HERE .. "/out/run_null/IcarusTrainer/", ON); E.tick(330)
    do local at, it = E.me.loc, E.inHand; E.me.loc, E.inHand = E.vec(3700, 1000, 0), E.pick; ICT_TEST.S.mineOn = true; E.tick(80); ICT_TEST.S.mineOn = false; E.me.loc, E.inHand = at, it; E.tick(5) end
    do local S, at, it = ICT_TEST.S, E.me.loc, E.inHand; E.me.loc = E.vec(3700, 1000, 0); S.mineTree, S.mineCorpse = true, true; E.inHand = E.axe; E.tick(80); E.inHand = E.knife; E.tick(60)
        E.carcass.IsSkeleton = 1; E.inHand = E.pick; E.tick(260); S.mineTree, S.mineCorpse = false, false; E.me.loc, E.inHand = at, it; E.tick(5) end
    do local S, it = ICT_TEST.S, E.inHand; E.inHand = E.gun; S.ammoOn, S.gunSpeed, S.wallShot = true, 2, true; E.tick(10); E.gunFire.LastFireTime = E.gunFire.LastFireTime + 1; E.tick(15); S.ammoOn, S.gunSpeed, S.wallShot = false, 1, false; E.inHand = E.pick; S.repairOn = true; E.pickDur.Value = 100; E.tick(40); S.repairOn = false; E.tick(5); E.inHand = it end
    for _, k in ipairs({ "F9", "F10", "F5", "F11", "F12" }) do E.press(k); E.tick(15) end
    E.press("INS"); E.tick(5); E.press("INS"); E.tick(5)
end
local props, seen = {}, {}
local function each(fn)
    for _, o in ipairs(E.all) do
        local cls = o.__class
        for k, v in pairs(o) do
            if type(k) == "string" and k:match("^[A-Z]") and type(v) == "table" and rawget(v, "__class") then fn(o, k, cls .. "." .. k) end
        end
    end
end
world()
each(function(_, _, id) if not seen[id] then seen[id] = true; props[#props + 1] = id end end)
table.sort(props)
check(#props >= 25, "only " .. #props .. " object properties found")
for _, id in ipairs(props) do
    world()
    local todo = {}
    each(function(o, k, i) if i == id then todo[#todo + 1] = { o, k } end end)
    for _, t in ipairs(todo) do t[1][t[2]] = E.null(id) end
    run()
    check(#E.touched == 0, id .. ": " .. #E.touched .. " uses of an empty object, first: " .. tostring(E.touched[1]))
end
io.write(string.format("ALL %d EMPTY-OBJECT CHECKS PASSED (%d properties)\n", passed, #props))
