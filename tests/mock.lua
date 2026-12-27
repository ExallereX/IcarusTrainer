-- Mock UE4SS + Icarus environment for IcarusTrainer tests (tests/mock_test.lua, tests/preview.lua).
-- Usage: local E = dofile(HERE .. "/mock.lua"); E.load(modDirCopy)
local E = {}
local nextAddr = 1000
E.all = {}                    -- every mock game object, for E.freeWorld

local function U(fields, className)
    local o = fields or {}
    nextAddr = nextAddr + 1
    local a = nextAddr
    o.__class = className or "Object"
    o.__calls = {}
    o.IsValid = function() return not o.__dead end
    o.GetAddress = function() return a end
    o.GetClass = function() return { GetFName = function() return { ToString = function() return o.__class end } end } end
    if rawget(o, "GetFName") == nil then o.GetFName = function() return { ToString = function() return o.__class .. "_" .. a end } end end
    E.all[#E.all + 1] = o
    return setmetatable(o, { __index = function(t, k)
        if type(k) == "string" and k:match("^[A-Z]") then
            return function(self, ...)          -- unknown method: record the call
                local c = rawget(t, "__calls")
                c[#c + 1] = { k, ... }
                rawset(t, "__last_" .. k, { ... })
                return nil
            end
        end
        return nil
    end })
end
E.U = U

local function str(s) return { ToString = function() return s end } end
E.str = str
-- UE4SS: FindRow without a name = null pointer = the game is gone. No pcall may hide that.
function E.rowName(n) if type(n) ~= "string" or n == "" then io.write("FAIL: NATIVE CRASH: FindRow(" .. tostring(n) .. ")\n", debug.traceback(), "\n"); os.exit(1) end end
function FName(s) return str(s) end
function FText(s) return { __text = s, ToString = function() return s end } end

E.logs = {}
function print(s) E.logs[#E.logs + 1] = s; if E.echo then io.write(s) end end
function E.logHas(pat) for _, l in ipairs(E.logs) do if l:find(pat) then return true end end return false end

-- widgets ------------------------------------------------------------------
E.widgets = {}
local function widget(cls)
    local w = U({}, cls)
    w.vis = nil
    w.SetVisibility = function(self, v) self.vis = v end
    w.SetText = function(self, t) self.text = t.__text end
    w.SetColorAndOpacity = function(self, c) local cc = c.SpecifiedColor or c; assert(cc.R); self.col = { cc.R, cc.G, cc.B, cc.A or 1 } end
    w.SetFont = function(self, f) self.fontSize = f.Size; self.outline = f.OutlineSettings.OutlineSize; self.bold = f.TypefaceFontName and f.TypefaceFontName:ToString() == "Bold" end
    w.Font = { Size = 24, TypefaceFontName = nil, OutlineSettings = { OutlineSize = 0, OutlineColor = { R = 0, G = 0, B = 0, A = 0 } } }
    w.children = {}
    -- UE 4.27 of this game: no OutlineSettings in the brush, draw types end at 3 (Image)
    w.Brush = setmetatable({ DrawAs = 3, TintColor = { SpecifiedColor = { R = 1, G = 1, B = 1, A = 1 } } },
        { __index = function(_, k)
            if k == "ResourceObject" then                          -- null object until the picture has been loaded (0.3 s)
                if w.soft and E.t >= w.softAt + 0.3 and not E.noPics then return E.texture end
                return E.null("Brush.ResourceObject")
            end
            error("FSlateBrush has no " .. tostring(k)) end })
    w.SetBrushFromTexture = function(self, t, m) assert(t == nil and m == false); self.soft = nil end
    w.SetBrushFromSoftTexture = function(self, t, m) assert(t.__soft, "no soft pointer"); assert(m == false); if E.picErr then error("no struct") end; E.picLoads = (E.picLoads or 0) + 1; self.soft, self.softAt = t.__soft, E.t end
    w.SetRenderTransformAngle = function(self, a) self.angle = a end
    w.SetBrush = function(self) assert(self.Brush.DrawAs == 3, "brush draw type " .. tostring(self.Brush.DrawAs)); self.brushSet = (self.brushSet or 0) + 1 end
    local function slot()
        local s = U({}, "Slot")
        s.SetPosition = function(self, p) assert(p.X and p.Y); self.pos = { X = p.X, Y = p.Y } end
        s.SetAlignment = function(self, a) self.align = a end
        s.SetAnchors = function(self, a) assert(a.Minimum and a.Maximum) end
        s.SetZOrder = function(self, z) self.z = z end
        s.SetSize = function(self, sz) assert(sz.X and sz.Y); self.size = { X = sz.X, Y = sz.Y } end
        return s
    end
    w.AddChild = function(self, c) table.insert(self.children, c); local s = slot(); c.slotRef = s; return s end
    w.RemoveChild = function(self, c) c.removed = true end
    w.AddChildToCanvas = w.AddChild
    if cls == "/Script/UMG.Border" then          -- one child; it is where the border is
        w.SetBrush = function(self, b) assert(b.DrawAs == 3, "border needs a filled brush") end
        w.SetBrushColor = function(self, c) self.col = { c.R, c.G, c.B, c.A } end
        w.SetPadding = function(self, p) self.pad = { p.Left, p.Top, p.Right, p.Bottom } end
        w.AddChild = function(self, c) assert(#self.children == 0); self.children[1] = c; c.frame = self; c.slotRef = self.slotRef; return slot() end
    end
    w.GetChildrenCount = function(self) return #self.children end
    w.GetChildAt = function(self, i) return self.children[i + 1] end
    w.RemoveChildAt = function(self, i)
        local function kill(c) c.vis = nil; c.removed = true; for _, g in ipairs(c.children or {}) do kill(g) end end
        local c = table.remove(self.children, i + 1)
        if c then kill(c) end
    end
    E.widgets[#E.widgets + 1] = w
    return w
end
E.widget = widget

function StaticConstructObject(cls, outer, name, flags)
    assert(cls and cls.__path, "bad class")
    assert(outer, "no outer")
    local w = widget(cls.__path)
    local n = name:ToString()
    w.GetFName = function() return str(n) end
    return w
end

-- world --------------------------------------------------------------------
local function vec(x, y, z) return { X = x, Y = y, Z = z } end
E.vec = vec
local function named(n, cls) return U({ GetFName = function() return str(n) end }, cls) end
local function row(n) return { RowName = str(n), DataTableName = str("D_Test") } end
E.row = row
local function arr(t)                                           -- like UE4SS: ForEach, #, [1..n]; an index outside is a mistake
    return setmetatable({ ForEach = function(self, fn) for i, v in ipairs(t) do fn(i, { get = function() return v end }) end end },
        { __len = function() return #t end, __index = function(_, k) if math.type(k) == "integer" then assert(k >= 1 and k <= #t, "index outside the array"); return t[k] end end })
end
E.arr = arr
-- class chain for IsA: only what the trainer asks for
local ISA = {
    IcarusNPCGOAPCharacter = { "BP_NPC_Wolf_Character_C", "BP_Mount_Moa_C", "BP_NPC_Bear_Character_C" },
    IcarusMountCharacter = { "BP_Mount_Moa_C" },
}

function E.setup()
    E.AUTH = true
    E.inHand = nil                       -- an old bow belongs to the old world
    local tree = U({}, "WidgetTree")
    tree.RootWidget = widget(E.rootClass or "CanvasPanel")
    local root = tree.RootWidget
    local old = widget("CanvasPanel"); old.GetFName = function() return str("ICT_Canvas_1_1") end
    local game = widget("CanvasPanel"); game.GetFName = function() return str("MainScaleBox") end
    if E.rootClass == "ScaleBox" then
        local ov = widget("Overlay"); root.children = { ov }; ov.children = { game, old }; root = ov
    else root.children = { game, old } end
    E.root = root
    E.hud = U({ WidgetTree = tree, IsInViewport = function() return true end }, "UMG_UserInterface_C")

    local function actor(cls, x, y, z, fields)
        local a = U(fields or {}, cls)
        a.loc = vec(x, y, z)
        a.K2_GetActorLocation = function(self) return self.loc end
        a.bHidden = a.bHidden or false
        a.IsA = function(self, c)
            for _, n in ipairs(ISA[c.__cls or "?"] or {}) do if n == cls then return true end end
            return false
        end
        return a
    end
    E.actor = actor
    local function capsule(r, h) return U({ GetScaledCapsuleRadius = function() return r end, GetScaledCapsuleHalfHeight = function() return h end }, "CapsuleComponent") end

    -- me
    local st = U({ Health = 150, MaxHealth = 200, Stamina = 80, MaxStamina = 100, OxygenLevel = 500, MaxOxygen = 1000, FoodLevel = 300, MaxFood = 300,
                   WaterLevel = 30, MaxWater = 300, InternalTemperature = 2675, ExternalTemperature = 500, ModifiedExternalTemperature = 2541,
                   CurrentAliveState = 0, Level = 12, CurrentBiome = row("Conifer") }, "PlayerCharacterState")
    for _, d in ipairs({ { "Health", "Health" }, { "Stamina", "Stamina" }, { "Oxygen", "OxygenLevel" }, { "Food", "FoodLevel" }, { "Water", "WaterLevel" } }) do
        st["GetMax" .. d[1]] = function(self) return self["Max" .. d[1]] end
        st["Set" .. d[1]] = function(self, v) assert(math.type(v) == "integer"); self[d[2]] = v; self.sets = (self.sets or 0) + 1 end
    end
    E.st = st
    local mv = U({ MaxWalkSpeed = 400, MaxWalkSpeedCrouched = 200, MaxSwimSpeed = 300, JumpZVelocity = 420, GravityScale = 1.0 }, "IcarusPlayerMovementComponent")
    local function pp() return U({ bEnabled = true }, "PostProcessComponent") end
    local me = actor("BP_IcarusPlayerCharacterSurvival_C", 0, 0, 0, { CharacterMovement = mv, ActorState = st, CustomTimeDilation = 1.0,
        InteractionTraceDistance = 300, InteractHoldTime = 0.5, AltInteractHoldTime = 0.8, NextAllowedInteractTime = 0, bIsAiming = false, BackpackInventory = U({}, "Inventory"), PostProcess_Cold = pp(), PostProcess_Heat = pp(),
        PostProcess_DamageIndicator = pp(), PostProcess_Water = pp(), PostProcess_OutOfWater = pp(), PostProcess_Lensflare = pp() })
    me.HasAuthority = function() return E.AUTH end
    me.GetVelocity = function() return vec(300, 400, 0) end
    me.inputOn = true
    me.DisableInput = function(self, c) assert(c == E.pc); self.inputOn = false end
    me.EnableInput = function(self, c) self.inputOn = true end
    me.BlockInputActions = false
    E.stats = { ["BaseWeightCapacity_+%"] = 20, ["BaseMeleeDamage_+%"] = 0, ["BaseProjectileDamage_+%"] = 5, ["BaseBowChargeSpeed_+%"] = 0, ["BaseSwimSpeed_+%"] = 0 }
    me.StatContainer = U({ GetStat = function(_, en) return E.stats[en.Value:ToString()] end }, "IcarusStatContainer")
    me.CurrentWeight = 40
    me.FPCamera = U({ PostProcessSettings = { bOverride_AutoExposureBias = true, AutoExposureBias = 0.3, bOverride_ColorGamma = false, ColorGamma = { X = 1, Y = 1, Z = 1, W = 1 } } }, "CameraComponent")
    E.mv = mv
    E.fcCam = nil
    E.hud.UMG_MainMenu = U({ IsVisible = function() return E.pc.bShowMouseCursor end }, "UMG_MainMenu_C")
    E.bar = U({ OverEncumbered = false }, "UMG_EncumbranceBar_C")
    E.hud.UMG_EncumbranceBar = E.bar
    -- bow in the hand
    E.bow = actor("BP_SkeletalItem_Longbow_C", 0, 0, 0)
    E.fire = U({ LastFireTime = 0, ChargePower = 0, GetLaunchForce = function(self) return 50 + 50 * self.ChargePower end }, "BP_ActionableBehaviour_FireArm_FireController_Charge_C")
    -- rifle: fire and ammo controller, each with its own copy of the weapon data
    local function data() return { bUnlimitedAmmo = false, LaunchForce = 600, DamageMultiplier = 1.5, AmmoCapacity = 5,
        HipAccuracy = { X = 3, Y = 2 }, AimAccuracy = { X = 0.5, Y = 0.25 }, RecoilAmount = { X = 1.5, Y = -0.5 },
        VisualData = { VisualRecoil = 2, FireShakeScale = 1, FireShakeAimScale = 0.75, FireShakeCrouchScale = 0.5, ChargeShakeAccuracyMultiplier = 1 } } end
    E.gunData = data
    E.gunLook = U({ FirearmData = data() }, "BP_FirearmCosmeticController_C")
    E.gunFire = U({ LastFireTime = 0, FirearmData = data() }, "BP_ActionableBehaviour_FireArm_FireController_SemiAuto_C")
    E.gunFire.CosmeticController = E.gunLook
    E.gunFire.GetLaunchForce = function(self) return self.FirearmData.LaunchForce end
    E.gunAmmo = U({ LocalCurrentAmmo = 5, FirearmData = data(), SetCurrentAmmoCount = function(self, n) self.fills = (self.fills or 0) + 1; self.LocalCurrentAmmo = n end }, "BP_ActionableBehaviour_Firearm_AmmoController_Base_C")
    E.gun = actor("BP_SkeletalItem_Rifle_C", 0, 0, 0)
    E.gunMag = { PropertyType = 7, Value = 5 }; E.gun.ItemData = { ItemDynamicData = arr({ { PropertyType = 3, Value = 0 }, { PropertyType = 6, Value = 100 }, { PropertyType = 13, Value = 2 } }), ItemStaticData = { RowName = str("Rifle") } }
    do  -- the rounds lie in inventory 2 (counted from 0); 1 is empty, 3 belongs to somebody else
        local function slot(n, d) return { ItemData = { ItemStaticData = { RowName = str(n) }, ItemDynamicData = arr({ d }) } } end
        local function inv(n, d, more) return U({ Slots = { Slots = arr({ slot(n, d), more }) } }, "Inventory") end
        E.magMore = slot("Rifle_Attachment_Accuracy_2", { PropertyType = 7, Value = 1 })
        E.magInv = inv("AssaultRifle_Round", E.gunMag, E.magMore)
        E.containers = { inv("Wood", { PropertyType = 7, Value = 50 }), U({ Slots = { Slots = arr({}) } }, "Inventory"), E.magInv, inv("Stone", { PropertyType = 7, Value = 9 }) }
    end
    E.gunAmmo.Reloading, E.gunAmmo.AwaitingAutoReload, E.gunFire.WantsFire, E.gunFire.IsFiring = false, false, false, false
    E.gun.K2_GetComponentsByClass = function() return arr({ E.gunAmmo, E.gunFire }) end
    E.bow.K2_GetComponentsByClass = function() return arr({ U({}, "BP_ActionableBehaviour_Bow_Block_C"), E.fire }) end
    me.GetFocusedItemActor = function() return E.inHand end
    me.K2_SetActorLocation = function(self, l) self.loc = vec(l.X, l.Y, l.Z); self.tps = (self.tps or 0) + 1; return true end
    me.PlayerState = U({ GetPlayerName = function() return str("Me") end }, "BP_IcarusPlayerState_C")
    E.me, E.mv = me, mv

    local friend = actor("BP_IcarusPlayerCharacterSurvival_C", 6000, 3000, 0, { CapsuleComponent = capsule(40, 90) })
    friend.TPMeshFull = nil
    friend.ActorState = U({ Health = 50, MaxHealth = 200, CurrentAliveState = 0 }, "PlayerCharacterState")
    friend.PlayerState = U({ GetPlayerName = function() return str("Buddy") end }, "BP_IcarusPlayerState_C")
    E.friend = friend

    -- skeletal mesh: root > pelvis > spine > neck > head, forearms, a twist and an ear bone; optional montage
    function E.mesh(asset, x, y, z)
        local B = { { "root" }, { "pelvis", "root" }, { "spine_01", "pelvis" }, { "neck", "spine_01" }, { "head", "neck" }, { "ear_l", "head" },
                    { "forearm_l", "spine_01" }, { "forearm_twist_l", "forearm_l" }, { "hand_l", "forearm_twist_l" } }
        local m = U({ SkeletalMesh = named(asset, "SkeletalMesh") }, "SkeletalMeshComponent")
        m.GetNumBones = function(self) self.numCalls = (self.numCalls or 0) + 1; return #B end
        m.GetBoneName = function(_, i) return str(B[i + 1][1]) end
        m.GetParentBone = function(_, n) for _, b in ipairs(B) do if b[1] == n:ToString() then return str(b[2] or "None") end end end
        m.GetSocketLocation = function(_, n) for i, b in ipairs(B) do if b[1] == n:ToString() then return vec(x, y + i * 5, z + i * 12) end end end
        m.anim = U({}, "AnimInstance")
        m.anim.GetCurrentActiveMontage = function() return m.montage end
        m.anim.Montage_GetPosition = function() return m.pos or 0 end
        m.anim.Montage_GetPlayRate = function() return 1 end
        m.GetAnimInstance = function() return m.anim end
        return m
    end
    -- as in the log of 25 Dec: the event is called PlayMontageNotify, the real name sits in the object
    function E.horseMontage(name, inner, t)
        return U({ GetFName = function() return str(name) end, SlotAnimTracks = arr({}), CompositeSections = arr({}),
            Notifies = arr({ { Notify = U({ NotifyName = str(inner) }, "AnimNotify_PlayMontageNotify"), NotifyName = str("PlayMontageNotify"), LinkValue = t, TriggerTimeOffset = 0 } }) }, "AnimMontage")
    end
    function E.montage(name, hits, inSeq)
        local ev = {}
        for _, t in ipairs(hits) do
            ev[#ev + 1] = { Notify = U({ DamageEnabled = true }, "AnimNotify_SetDamageEnabled_C"), NotifyName = str("SetDamageEnabled"), LinkValue = t, TriggerTimeOffset = 0 }
            ev[#ev + 1] = { Notify = U({ DamageEnabled = false }, "AnimNotify_SetDamageEnabled_C"), NotifyName = str("SetDamageEnabled"), LinkValue = t + 0.3, TriggerTimeOffset = 0 }
        end
        ev[#ev + 1] = { Notify = E.null("Notify"), NotifyStateClass = E.null("NotifyStateClass"), NotifyName = str("Footstep"), LinkValue = 0.1, TriggerTimeOffset = 0 }
        local seq = U({ Notifies = arr(ev) }, "AnimSequence")
        return U({ GetFName = function() return str(name) end, Notifies = arr(inSeq and {} or ev),
            SlotAnimTracks = arr(inSeq and { { AnimTrack = { AnimSegments = arr({ { AnimReference = seq, StartPos = 0.5, AnimStartTime = 0, AnimEndTime = 9, AnimPlayRate = 1 } }) } } } or {}),
            CompositeSections = arr({ { SectionName = str("Default"), LinkValue = 0 }, { SectionName = str("Loop"), LinkValue = 3 } }) }, "AnimMontage")
    end

    -- creatures
    local function npc(cls, x, y, z, rn, hp, max, lvl, f)
        f = f or {}
        f.ActorState = U({ Health = hp, MaxHealth = max, Level = lvl, Armor = 5, CurrentAliveState = f.dead and 1 or 0 }, "CharacterState")
        f.Mesh = E.mesh("SK_" .. cls, x, y, z)
        f.AISetupRow, f.CapsuleComponent = row(rn), capsule(60, 70)
        if ISA.IcarusNPCGOAPCharacter[1] == cls or cls ~= "BP_Mission_Trader_C" then f.AISetup, f.EpicCreatureName = row(rn), FText(f.epic or "") end
        if cls == "BP_Mount_Moa_C" then f.MountName = FText("Speedy") end
        return actor(cls, x, y, z, f)
    end
    E.npc = npc
    friend.TPMeshFull = E.mesh("SK_Player", 6000, 3000, 0)
    E.wolf = npc("BP_NPC_Wolf_Character_C", 3000, 0, 0, "Conifer_Wolf", 60, 120, 14)
    E.wolf.CurrentTarget = me
    E.wolf.GetVelocity = function() return E.wolf.vel or vec(0, 0, 0) end
    E.wolf.CriticalArea_Head = U({ GetFName = function() return str("CriticalArea_Head") end, GetScaledSphereRadius = function() return 25 end,
        K2_GetComponentLocation = function() return vec(3000, 40, 60) end }, "SphereComponent")
    E.wolf.CriticalArea_HeadResist = U({ GetFName = function() return str("CriticalArea_HeadResist") end, K2_GetComponentLocation = function() error("resist area used") end }, "SphereComponent")
    E.wolf.K2_GetComponentsByClass = function(self) self.compCalls = (self.compCalls or 0) + 1; return arr({ self.CapsuleComponent, self.CriticalArea_Head, self.CriticalArea_HeadResist }) end
    E.bear = npc("BP_NPC_Bear_Character_C", 5000, 2500, 0, "Bear", 900, 900, 22, { epic = "Old Grumpy" })
    -- a cave worm: a pawn of its own, no Mesh, no capsule
    E.worm = actor("BP_CRE_CaveWorm_C", 4000, 1000, -100, { ActorState = U({ Health = 700, MaxHealth = 800, Armor = 0, CurrentAliveState = 0 }, "ActorState"),
        CurrentLevel = 17, AISetup = row("Cave_Worm"), EpicCreatureName = FText(""), HeadBone = str("Head"), MainMesh = E.mesh("SK_CRE_CaveWorm", 4000, 1000, -100),
        TargetActor = me, Mesh = E.null("Worm.Mesh"), CapsuleComponent = E.null("Worm.Capsule"), CurrentTarget = E.null("Worm.CurrentTarget"),
        CritArea_Mouth = U({ K2_GetComponentLocation = function() return vec(3900, 1000, 300) end }, "StaticMeshComponent") })
    E.dead = npc("BP_NPC_Wolf_Character_C", 2000, 500, 0, "Dead_Wolf", 0, 120, 3, { dead = true })
    E.moa = npc("BP_Mount_Moa_C", 2500, -1500, 0, "Moa", 200, 250, 9)
    E.trader = npc("BP_Mission_Trader_C", 4000, -2500, 0, "Trader", 100, 100, 1)       -- not a GOAP creature: has no AISetup, no EpicCreatureName
    E.trader.EpicCreatureName, E.trader.AISetup, E.trader.MountName = E.null("Trader.EpicCreatureName"), E.null("Trader.AISetup"), E.null("Trader.MountName")
    E.tameC = U({ OwnerNPC = E.moa, TamedState = 1, TamingProgress = 1.0 }, "IcarusTamingComponent")
    E.tameW = U({ OwnerNPC = E.bear, TamedState = 0, TamingProgress = 0.25 }, "IcarusTamingComponent")

    -- ores
    function E.weakTo(o) return { weak = true, Get = function() return o end } end
    local function voxel(rn, x, y, z, f)
        f = f or {}
        f.VoxelSetupRow, f.VoxelState = row(rn), { bIsFullyMined = f.mined and 1 or 0, MinedSpheres = {} }
        local v
        -- the ore mesh: a ball of 100 cm around the rock
        f.GeneratedMeshComponent = U({ K2_LineTraceComponent = function(self, ...)
            assert(select("#", ...) == 9, "K2_LineTraceComponent: 9 parameters")
            local a, b, cx, _, _, hl, hn, _, out = ...
            assert(cx == true and type(a.X) == "number")
            if v.solid == false then return false end
            local dx, dy, dz = b.X - a.X, b.Y - a.Y, b.Z - a.Z; local L = math.sqrt(dx * dx + dy * dy + dz * dz); dx, dy, dz = dx / L, dy / L, dz / L
            local ox, oy, oz = a.X - v.loc.X, a.Y - v.loc.Y, a.Z - v.loc.Z
            local B, C = ox * dx + oy * dy + oz * dz, ox * ox + oy * oy + oz * oz - 1e4
            local D = B * B - C; if D < 0 then return false end
            local t = -B - math.sqrt(D); if t < 0 or t > L then return false end
            hl.X, hl.Y, hl.Z = a.X + dx * t, a.Y + dy * t, a.Z + dz * t
            hn.X, hn.Y, hn.Z = (hl.X - v.loc.X) / 100, (hl.Y - v.loc.Y) / 100, (hl.Z - v.loc.Z) / 100
            out.Component, out.PhysMaterial = E.weakTo(f.GeneratedMeshComponent), E.weakTo(nil)
            return true
        end }, "ProceduralMeshComponent")
        -- fresh ore: a static mesh, here with a simple shape only; the mined mesh has no surface before the first hit
        local gen = f.GeneratedMeshComponent.K2_LineTraceComponent
        f.Mesh = U({}, "StaticMeshComponent")
        f.Mesh.K2_LineTraceComponent = function(self, a, b, cx, ...)
            E.traces = (E.traces or 0) + 1
            if #v.VoxelState.MinedSpheres > 0 or cx then return false end
            local r = gen(self, a, b, true, ...); local out = select(6, ...); if r then out.Component = E.weakTo(f.Mesh) end; return r
        end
        f.GeneratedMeshComponent.K2_LineTraceComponent = function(self, ...) E.traces = (E.traces or 0) + 1; return #v.VoxelState.MinedSpheres > 0 and gen(self, ...) or false end
        v = actor("BP_VoxelRock_C", x, y, z, f)
        f.GeneratedMeshComponent.rock, f.Mesh.rock = v, v
        return v
    end
    E.voxel = voxel
    -- a tree, a log and a corpse next to the iron; every trace on them hits 1 m in front of you
    local function plain(cls, f)
        local m = U(f or {}, cls)
        m.K2_LineTraceComponent = function(self, a, b, _, _, _, hl, hn, _, out)
            hl.X, hl.Y, hl.Z, hn.X, hn.Y, hn.Z = a.X + (b.X - a.X) * 0.1, a.Y + (b.Y - a.Y) * 0.1, a.Z + (b.Z - a.Z) * 0.1, 0, 0, 1
            out.Component, out.PhysMaterial = E.weakTo(self), E.weakTo(nil); return true
        end
        return m
    end
    E.tree = actor("BP_TreeBase_C", 3900, 1200, 0, { ProxyTreeMesh = plain("StaticMeshComponent"), TreePrimitives = E.arr({ plain("BP_TreePrimitive_C", { TreePrimitiveType = 2 }) }) })
    E.log = actor("BP_StaticItem_TreePrimitive_C", 3900, 900, 0, { StaticMeshRoot = plain("StaticMeshComponent"), RequiresSubdivide = 1 })
    E.carcass = actor("BP_Wolf_Corpse_C", 3800, 1100, 0, { SkeletalMeshRoot = plain("SkeletalMeshComponent"), HasBeenSkinned = 0, IsSkeleton = 0, CurrentlyBeingHarvested = 0 })
    E.butcher = U({ InteractType = 2, BaseSkinningDuration = 2 }, "BP_Interactable_Butcher_Animal_C")
    E.carcass.K2_GetComponentsByClass = function() return E.arr({ E.butcher }) end

    E.iron = voxel("Metal_Normal", 4000, 1000, 0)
    E.gold = voxel("Gold_Voxel", 4500, -800, 0)
    E.stone = voxel("Stone", 4200, 300, 0)
    E.minedV = voxel("Copper", 4300, -300, 0, { mined = true })
    E.pooled = voxel("Titanium", 4100, 100, 0, { bHidden = true })
    E.deep = actor("BP_Deep_Mining_Ore_Deposit_C", 20000, 2000, 0, { Type = row("Platinum"), ResourceRemaining = 840 })
    E.meta = actor("BP_MetaDeposit_C", 30000, -3000, 0, { Type = row("Exotic"), ResourceRemaining = 150, IsEmptied = false })
    E.metaH = actor("BP_MetaDeposit_C", 30000, 1000, 0, { Type = row("Exotic"), ResourceRemaining = 77, IsEmptied = false, bHidden = true })
    E.metaE = actor("BP_MetaDeposit_C", 30000, 3000, 0, { Type = row("Exotic"), ResourceRemaining = 0, IsEmptied = true })
    E.cave = actor("BP_InstancedCaveEntrance_C", 15000, 500, 0)
    E.geyser = actor("BP_EnzymeGeyser_C", 16000, -500, 0)
    E.ship = actor("BP_DropShip_C", 400000, 9000, 0)
    E.grave = actor("BP_Gravestone_C", 7000, 700, 0)

    -- items
    local function item(cls, rn, x, y, f)
        f = f or {}
        f.SpawnedContext = f.SpawnedContext or 1
        f.ItemData = { ItemStaticData = row(rn) }
        local a = actor(cls, x, y, 0, f)
        a.GetAttachParentActor = function() return f.parent end
        return a
    end
    E.itemOf = item
    E.stick = item("BP_StaticItem_C", "Item_Stick", 1500, 300)
    E.worn = item("BP_SkeletalItem_Axe_C", "Stone_Axe", 100, 0, { SpawnedContext = 2 })
    E.carried = item("BP_SkeletalItem_Bow_C", "Wood_Bow", 100, 50, { parent = friend })
    E.corpse = item("BP_Deer_Corpse_C", "Deer_Corpse", 1800, -300, { AISetupRowHandle = row("Deer") })

    E.gameState = U({ ReplicatedActiveProspect = { ProspectID = str("PID-1"), LobbyName = str("My base"), ProspectDTKey = str("OpenWorld_Styx") } }, "BP_IcarusGameState_C")
    E.gameState.IsA = function(_, c) return c == E.objects["/Script/Icarus.IcarusGameStateSurvival"] end
    E.gameState.InventoryContainerManager = U({ Inventories = E.containers }, "InventoryContainerManager")
    local function comp() local c = U({ bVisible = true }, "SceneComponent"); c.SetVisibility = function(self, v) self.bVisible = v end; return c end
    E.sky = U({ ExponentialHeightFog = comp(), VolumetricCloud = comp(), PostProcess_SandStorm = pp() }, "BP_AtmosphereController_C")
    E.tod = U({ TimeScale = 1.0, hour = 13, min = 5 }, "TimeOfDaySubsystem")
    E.tod.GetTimeOfDayHour = function(self) return self.hour end
    E.tod.GetTimeOfDayMinutes = function(self) return self.min end
    E.tod.SetTimeOfDayHour = function(self, h) self.hour, self.min = h, 0 end
    E.tod.SetTimeScale = function(self, v) self.TimeScale = v end

    local cam = U({}, "BP_IcarusPlayerCameraManager_C")
    E.camRot = { Pitch = 0, Yaw = 0, Roll = 0 }
    cam.GetCameraLocation = function() return E.camAt or vec(0, 0, 0) end
    cam.GetCameraRotation = function() return { Pitch = E.camRot.Pitch, Yaw = E.camRot.Yaw, Roll = E.camRot.Roll } end
    cam.GetFOVAngle = function() return 90 end

    local pc = U({ Pawn = me, PlayerCameraManager = cam, UserInterface = E.hud, AssignedDropship = E.ship, AssignedGravestone = E.grave }, "BP_IcarusPlayerControllerSurvival_C")
    E.level = U({}, "Level")
    pc.GetOuter = function() return E.level end
    pc.IsLocalController = function() return true end
    pc.ignoreMove, pc.ignoreLook = 0, 0
    pc.SetIgnoreMoveInput = function(self, b) self.ignoreMove = math.max(0, self.ignoreMove + (b and 1 or -1)) end
    pc.SetIgnoreLookInput = function(self, b) self.ignoreLook = math.max(0, self.ignoreLook + (b and 1 or -1)) end
    pc.SetViewTargetWithBlend = function(self, t) E.viewTarget = t end
    pc.FOV = function(self, v) self.fov = v end
    E.held = {}
    pc.IsInputKeyDown = function(self, key) return E.held[key.KeyName:ToString()] == true end
    E.wheel = {}
    pc.WasInputKeyJustPressed = function(self, key) return E.wheel[key.KeyName:ToString()] == true end
    pc.bShowMouseCursor = false
    -- the game traces with the registered distance, not with the field of the character
    E.regs = { [me] = 300, [E.bow] = 800 }
    pc.RegisterForViewTraces = function(self, o, d) assert(E.regs[o], "unknown registrant"); E.regs[o] = d; self.regCalls = (self.regCalls or 0) + 1 end
    pc.ViewTraceRegistrations = { ForEach = function(_, fn) for o, d in pairs(E.regs) do fn({ get = function() return o end }, { get = function() return { MaxDistance = d } end }) end end }
    E.ctrl = { Pitch = 0, Yaw = 0, Roll = 0 }
    pc.GetControlRotation = function() return { Pitch = E.ctrl.Pitch, Yaw = E.ctrl.Yaw, Roll = 0 } end
    pc.SetControlRotation = function(self, r) assert(r.Pitch and r.Yaw and r.Roll == 0); E.ctrl = r; self.turns = (self.turns or 0) + 1 end
    E.axis = {}
    pc.GetInputAnalogKeyState = function(self, key) return E.axis[key.KeyName:ToString()] or 0 end
    E.mineAsk = {}
    me.QuickbarInventory = U({ CurrentWeight = 0 }, "Inventory")
    E.pickHit = U({ ToolDamage = { Mining_Radius = 60, Mining_Efficiency = 1.0, Melee_Damage = 20 }, InvokeHit = function(self, h)
        assert(rawget(h.Component, "weak") and rawget(h.PhysMaterial, "weak"), "Value must be UObject, FWeakObjectPtr, or nil")     -- like UE4SS 4.0.0 with a mesh
        assert(h.bBlockingHit and h.Actor and h.Component:Get().rock == h.Actor and h.ImpactPoint.X and h.ImpactNormal.Z, "hit incomplete")
        E.mineAsk[#E.mineAsk + 1] = { t = E.t, rock = h.Actor, p = h.ImpactPoint }
        if E.mine then E.mine(h.Actor, #E.mineAsk) end
    end }, "BP_ActionableBehaviour_Generic_Melee_C")
    E.dur = U({ Durability = 900, GetDurableData = function(self, out) out.Max_Durability = 1000 end }, "DurableComponent")
    E.pickDur = { PropertyType = 6, Value = 900 }
    E.pick = actor("SkeletalItem", 0, 0, 0, { K2_GetComponentsByClass = function(_, cls) return arr(cls == E.objects["/Script/Icarus.DurableComponent"] and { E.dur } or { E.pickHit }) end,
        ItemData = { ItemStaticData = row("Iron_Pickaxe"), ItemDynamicData = arr({ { PropertyType = 7, Value = 1 }, E.pickDur }) } })       -- a struct, never empty
    E.chopAsk = 0
    E.chopHit = U({ ToolDamage = { Mining_Radius = 0, Mining_Efficiency = 0, Melee_Damage = 0 }, InvokeHit = function(_, h) assert(rawget(h.Component, "weak") and h.Actor); E.chopAsk = E.chopAsk + 1 end }, "BP_ActionableBehaviour_Generic_Melee_C")
    local function tool(n) return actor("SkeletalItem", 0, 0, 0, { K2_GetComponentsByClass = function() return arr({ E.chopHit }) end, ItemData = { ItemStaticData = row(n), ItemDynamicData = arr({ { PropertyType = 7, Value = 1 } }) } }) end
    E.axe, E.knife = tool("Platinum_Axe"), tool("Metal_Knife")
    me.UpdateCachedActiveInteractableHit = function(self, h) assert(rawget(h.Component, "weak") and h.Actor) end
    me.OnInteract = function(self, ty) assert(ty == 2); E.chopAsk = E.chopAsk + 1 end
    E.proxy = U({ Cheat_SetDurabilityOnFocusedItem = function(self, n) assert(math.type(n) == "integer"); self.fix = (self.fix or 0) + 1; self.fixTo = n; if E.noFix ~= true then E.pickDur.Value, E.dur.Durability = n, n end end,
        Cheat_AddStat = function(self, en, v) assert(math.type(v) == "integer"); self.stat = (self.stat or 0) + 1; local n = en.Value:ToString(); assert(E.stats[n], n); if E.serverOk then E.stats[n] = E.stats[n] + v end end, Cheat_SetPlayerLocation = function(self, l, nav) assert(nav == true, "second value must be true"); self.asked = (self.asked or 0) + 1; if E.serverOk then E.me.loc = vec(l.X, l.Y, l.Z) end end, Proxy_SortInventory = function(self, inv, ty) self.sorted = { inv, ty } end }, "BP_NetworkProxyComponentSurvival_C")
    pc.BP_NetworkProxyComponent = E.proxy
    -- effects: { type, merge, visible }; the clock runs on the host. E.fxServer = false: the server ignores the requests
    E.fxDef = { Food_Stew = { 0, 1, true }, Meat = { 0, 2, true }, Stackfood = { 0, 0, true }, Bleeding = { 1, 0, true }, Sheltered = { 0, 1, true }, Hidden_Debuff = { 1, 0, false }, Rain = { 2, 0, true } }
    E.fx, E.fxAsk, E.fxServer = {}, {}, true
    function E.addFx(rn, left, life, pct)
        local c = U({ DataRowHandleNew = { userdata = true, RowName = str(rn), DataTableName = str("D_ModifierStates"), DataTablePtr = { weak = true } }, RemainingTime = left, ModifierLifetime = life or left, InitialEffectivenessModifier = 0, CachedFinalEffectiveness = pct or 100 }, "ModifierStateComponent")      -- the first value is not sent to a client
        c.rn = rn; E.fx[#E.fx + 1] = c; return c
    end
    function E.fxTick(dt) for i = #E.fx, 1, -1 do local c = E.fx[i]; if c.RemainingTime > 0 then c.RemainingTime = c.RemainingTime - dt; if c.RemainingTime <= 0 then table.remove(E.fx, i) end end end end
    E.proxy.Proxy_RemoveModifier = function(_, who, h) assert(who == me); local rn = h.RowName:ToString(); E.fxAsk[#E.fxAsk + 1] = "-" .. rn; if E.fxServer then for i = #E.fx, 1, -1 do if E.fx[i].rn == rn then table.remove(E.fx, i) end end end end
    E.proxy.Proxy_AddModifier = function(_, who, m)
        -- UE4SS reads the wrong stack slot for a struct (userdata) inside a table: the game is gone
        if m.Modifier.userdata then io.write("FAIL: NATIVE CRASH: struct userdata inside a table\n", debug.traceback(), "\n"); os.exit(1) end
        assert(rawget(m.Modifier.DataTablePtr, "weak"))
        assert(who == me and m.ModifierLifetime > 0 and math.type(m.ModifierEffectiveness) == "integer")
        local rn = m.Modifier.RowName:ToString(); assert(m.Modifier.DataTableName:ToString() == "D_ModifierStates"); E.fxAsk[#E.fxAsk + 1] = "+" .. rn
        if not E.fxServer then return end
        if E.fxDef[rn][2] == 1 then for _, c in ipairs(E.fx) do if c.rn == rn then return end end end      -- longest duration: the second one is ignored (log 27 Dec)
        if E.fxDef[rn][2] == 2 then for i = #E.fx, 1, -1 do if E.fx[i].rn == rn then table.remove(E.fx, i) end end end
        E.addFx(rn, m.ModifierLifetime, nil, math.floor(m.ModifierEffectiveness * (E.fxBonus or 1) + 0.5))
    end
    local oldComps = me.K2_GetComponentsByClass
    me.K2_GetComponentsByClass = function(self, cls) if cls == E.objects["/Script/Icarus.ModifierStateComponent"] then return arr(E.fx) end if oldComps then return oldComps(self, cls) end return arr({}) end
    E.pc = pc
    -- item table (asset): 30 metals and some others; the request takes a row as a whole
    local tbl, names = "/Game/Mock/D_ItemTemplate.D_ItemTemplate", { "None", "Wood", "Stone_Pickaxe", "Iron_Pickaxe", "Pickaxe_Rack" }
    for i = 1, 30 do names[#names + 1] = "Metal_Part_" .. i end
    local rows = {}
    local stat, able = {}, {}
    for i, n in ipairs(names) do
        rows[n] = { __row = n, ItemStaticData = row(n .. "_S") }
        rows[n].ItemStaticData.__static = n
        stat[n .. "_S"] = { Resource = row(n:find("Metal") and n or "None"), ToolDamage = row(n:find("_Pickaxe") and n or "None"), FirearmData = row("None"), Itemable = row(n ~= "Pickaxe_Rack" and n .. "_I" or "None") }      -- one without name and picture
        able[n .. "_I"] = { DisplayName = FText(n == "Wood" and "Oak Log" or (n:gsub("_", " "))), Icon = { __soft = n }, Weight = n == "Wood" and 1500 or 50, MaxStack = n == "Wood" and 100 or 1 }
    end
    E.texture = E.texture or U({}, "Texture2D")
    local function asset(cls, path, data) return U({ GetFullName = function() return cls .. " " .. path end, FindRow = function(_, n) E.rowName(n); return data[n] end }, cls) end
    E.tables = E.tables or { ItemsStaticTable = asset("ItemsStaticTable", "/Game/Mock/D_ItemsStatic.D_ItemsStatic", stat), ItemableTable = asset("ItemableTable", "/Game/Mock/D_Itemable.D_Itemable", able),
        ModifierStatesTable = asset("ModifierStatesTable", "/Game/Mock/D_ModifierStates.D_ModifierStates", setmetatable({}, { __index = function(_, n) local d = E.fxDef[n]; return d and { Type = d[1], MergeType = d[2], VisibleToPlayer = d[3], ModifierName = FText((n:gsub("_", " "))) } end })),
        FieldGuideCategoriesTable = asset("FieldGuideCategoriesTable", "/Game/Mock/D_FG.D_FG", { Tools = { DisplayOrder = 2, DisplayName = FText("Tools & Gear") }, Raw = { DisplayOrder = 1, DisplayName = FText("Raw Materials") } }) }
    -- tables with lists of stats. ForEach like UE4SS: key and value are wrapped, the callback must return nothing
    if not E.tables.AlterationsTable then
        local function stats(t)
            local L = {}; for k, v in pairs(t) do L[#L + 1] = { k, v } end
            return { userdata = true, ForEach = function(_, fn) for _, q in ipairs(L) do
                E.mapReads = (E.mapReads or 0) + 1
                assert(select("#", fn({ get = function() return { Value = str(q[1]) } end }, { get = function() return q[2] end })) == 0, "callback returned something") end end }
        end
        local function tab(cls, rows)
            local names = {}; for k in pairs(rows) do names[#names + 1] = k end; table.sort(names); table.insert(names, 1, "None")
            local t = asset(cls, "/Game/Mock/D_" .. cls .. ".D_" .. cls, rows); t.GetRowNames = function() return names end; E.tables[cls] = t
        end
        tab("AlterationsTable", { Barrel = { DisplayName = FText("Match Barrel"), Stats = stats({ ["BaseRangedAccuracy_+%"] = 60 }) }, Grip = { DisplayName = FText("Grip"), Stats = stats({ BaseSpeed = 5 }) } })
        tab("TalentsTable", { Focus = { DisplayName = FText("Focus Fire"), TalentTree = row("Combat_Firearms"), Rewards = arr({ { GrantedStats = stats({ ["BaseRangedAccuracy_+%"] = 10 }) }, { GrantedStats = stats({ ["BaseRangedAccuracy_+%"] = 25 }) } }) },
            Rifles = { DisplayName = FText("Rifle Redress"), TalentTree = row("Combat_Firearms"), Rewards = arr({ { GrantedStats = stats({ ["BaseRifleDamage_+%"] = 3 }) } }) },
            Cook = { DisplayName = FText("Cook"), TalentTree = row("Survival"), Rewards = arr({ { GrantedStats = stats({ FoodRecovery = 5 }) } }) } })
        pc.PlayerState = me.PlayerState
        pc.PlayerState.ActiveCharacter = { Talents = arr({ { RowName = str("Focus"), Rank = 1 }, { RowName = str("Cook"), Rank = 1 } }) }
        tab("EquippableTable", { Boots = { GrantedStats = stats({ BaseSpeed = 5 }) } })
        tab("ConsumableTable", { Tea = { Stats = stats({ FoodRecovery = 5 }) } })
        tab("AmmoTypesTable", { Round = { Stats = stats({}), ProjectileDamage = 70, ProjectileAccuracy = { X = 0, Y = 0 } } })
        tab("FirearmDataTable", { Rifle = { Stats = stats({}), HipAccuracy = { X = 1.8, Y = 1.8 }, AimAccuracy = { X = 0.5, Y = 0.55 } } })
        tab("IcarusAttachmentsTable", { Barrel_A = { GrantedAlteration = row("Barrel") }, Grip_A = { GrantedAlteration = row("Grip") } })
        stat.Metal_Part_1_S.Attachments, stat.Metal_Part_2_S.Attachments = row("Barrel_A"), row("Grip_A")
        local sn = {}; for k in pairs(stat) do sn[#sn + 1] = k end; table.sort(sn); E.tables.ItemsStaticTable.GetRowNames = function() return sn end
        E.tables.ModifierStatesTable.GetRowNames = function() local l = {}; for k in pairs(E.fxDef) do l[#l + 1] = k end; table.sort(l); return l end
        E.tables.ModifierStatesTable.FindRow = function(_, n)
            E.rowName(n); local d = E.fxDef[n]
            return d and { Type = d[1], MergeType = d[2], VisibleToPlayer = d[3], bEffectsPlayers = true, ModifierName = FText((n:gsub("_", " "))), GrantedStats = stats(n == "Food_Stew" and { BaseMaxHealth = 75, ["BaseFirearmDamage_+%"] = 10 } or { BaseMaxHealth = 5 }) }
        end
    end
    E.guide = E.guide or U({ GetCategoryForItem = function(_, h)
        local n = assert(h.__static, "not the handle of the row"); E.guideAsks = (E.guideAsks or 0) + 1
        if E.guideErr then error("no such function") end
        return row(E.guideEmpty and "None" or n:find("_Pickaxe") and "Tools" or (n:find("Metal") or n == "Wood") and "Raw" or "None") end }, "FieldGuideFunctionLibrary")
    E.items = E.items or U({ GetFullName = function() return "ItemTemplateTable " .. tbl end, GetRowNames = function() E.itemReads = (E.itemReads or 0) + 1; return names end,
        FindRow = function(_, n) E.rowName(n); return rows[n] end }, "ItemTemplateTable")
    E.given = {}
    pc.OnServer_AddItem = function(_, r)
        E.given[#E.given + 1] = assert(r.__row, "not a table row")
        if E.itemErr then error("cannot pass struct") end
        if not E.noItem then local b = me.BackpackInventory; b.CurrentWeight = (tonumber(b.CurrentWeight) or 0) + 500 end
    end

    -- libraries
    local wll = U({}, "WidgetLayoutLibrary")
    wll.GetViewportSize = function() return { X = 1920, Y = 1080 } end
    wll.GetViewportScale = function() return 1.0 end
    E.mouse = { X = -1, Y = -1 }
    wll.GetMousePositionOnViewport = function() return { X = E.mouse.X, Y = E.mouse.Y } end
    local sbl = U({}, "SlateBlueprintLibrary")
    sbl.GetLocalSize = function() return E.canvasSize or { X = 1920, Y = 1080 } end
    local wbl = U({}, "WidgetBlueprintLibrary")
    E.inputMode = "game"
    wbl.SetInputMode_UIOnlyEx = function() E.inputMode = "ui" end
    wbl.SetInputMode_GameOnly = function() E.inputMode = "game" end
    wbl.SetInputMode_GameAndUIEx = function() E.inputMode = "gameui" end
    local ksl = U({}, "KismetSystemLibrary")
    ksl.Conv_SoftObjectReferenceToString = function(self, sp) return sp and sp.__path and str(sp.__path) or nil end
    E.traceHit = nil
    ksl.GetComponentBounds = function(self, ...)
        assert(select("#", ...) == 4, "GetComponentBounds: 4 parameters")
        local c, o, b = ...
        if not c.rock then return end
        o.X, o.Y, o.Z, b.X, b.Y, b.Z = c.rock.loc.X, c.rock.loc.Y, c.rock.loc.Z, 100, 100, 100
    end
    ksl.LineTraceSingle = function(self, ...)
        assert(select("#", ...) == 12, "LineTraceSingle: 12 parameters")
        local _, _, _, _, _, _, _, out = ...
        local _, a, b = ...
        if E.ground and a.Z > E.ground and b.Z <= E.ground then           -- flat ground
            local k = (a.Z - E.ground) / (a.Z - b.Z)
            out.ImpactPoint, out.ImpactNormal = vec(a.X + (b.X - a.X) * k, a.Y + (b.Y - a.Y) * k, E.ground), vec(0, 0, 1)
            return true
        end
        if E.wall and a.X < E.wall and b.X >= E.wall then
            local k = (E.wall - a.X) / (b.X - a.X)
            out.ImpactPoint, out.ImpactNormal = vec(E.wall, a.Y + (b.Y - a.Y) * k, a.Z + (b.Z - a.Z) * k), vec(-1, 0, 0)
            return true
        end
        if not E.traceHit then return false end
        out.ImpactPoint, out.ImpactNormal = E.traceHit, vec(0, 0, 1)
        return true
    end
    local gs = U({}, "GameplayStatics")
    E.world = 1
    gs.GetGlobalTimeDilation = function() return E.world end
    gs.SetGlobalTimeDilation = function(_, _, v) E.world = v end
    gs.GetGameState = function() return E.gameState end
    gs.GetCurrentLevelName = function() return str("Terrain_016") end
    E.spawns = {}
    gs.BeginDeferredActorSpawnFromClass = function(self, ...)       -- UE 4.27: 5 parameters
        local n = select("#", ...)
        if n ~= 5 then error("UFunction expected 5 parameters, received " .. n) end
        local wc, cls, tf = ...
        local a = U({ loc = tf.Translation, Settings = {} }, cls.__name or "CameraActor")
        a.PointLightComponent = U({}, "PointLightComponent")
        a.CameraComponent = U({ FieldOfView = 90, PostProcessSettings = {}, SetFieldOfView = function(self, v) self.FieldOfView = v end,
            SetConstraintAspectRatio = function(self, v) self.bConstrainAspectRatio = v end }, "CameraComponent")
        a.K2_SetActorLocationAndRotation = function(self, l, r) self.loc = vec(l.X, l.Y, l.Z); self.rot = r end
        a.K2_DestroyActor = function(self) self.destroyed = true; self.__dead = true end
        E.spawned = a; E.spawns[#E.spawns + 1] = a
        return a
    end
    gs.FinishSpawningActor = function(self, ...)                     -- UE 4.27: 2 parameters
        local act = ...
        act.prioAtSpawn = act.Priority or 0                          -- volumes are sorted here and never again
        local n = select("#", ...)
        if n ~= 2 then error("UFunction expected 2 parameters, received " .. n) end
    end
    local sub = U({}, "SubsystemBlueprintLibrary")
    sub.GetWorldSubsystem = function(self, ctx, cls) assert(cls); return E.tod end
    local function cls(n) return U({ __cls = n, __name = n }, "Class") end
    E.objects = {
        ["/Script/UMG.Default__WidgetLayoutLibrary"] = wll,
        ["/Script/UMG.Default__WidgetBlueprintLibrary"] = wbl,
        ["/Script/UMG.Default__SlateBlueprintLibrary"] = sbl,
        ["/Script/Engine.Default__KismetSystemLibrary"] = ksl,
        ["/Script/Engine.Default__GameplayStatics"] = gs,
        ["/Script/Engine.Default__SubsystemBlueprintLibrary"] = sub,
        ["/Script/Icarus.Default__StatsLibrary"] = U({ NumRows = function() return 5 end,
            IntToName = function(_, i) return str(({ [0] = "BaseSwimSpeed_+%", "BaseWeightCapacity_+%", "BaseMeleeDamage_+%", "BaseProjectileDamage_+%", "BaseBowChargeSpeed_+%" })[i]) end,
            NameToStruct = function(_, n) return { Value = n } end }, "StatsLibrary"),
        ["/Script/Engine.CameraActor"] = cls("CameraActor"),
        ["/Script/Engine.PostProcessVolume"] = cls("PostProcessVolume"),
        ["/Script/Engine.ShapeComponent"] = cls("ShapeComponent"),
        ["/Script/Icarus.ActionableBehaviour"] = cls("ActionableBehaviour"),
        ["/Script/Icarus.DurableComponent"] = cls("DurableComponent"),
        ["/Script/Engine.PointLight"] = cls("PointLight"),
        ["/Script/Icarus.TimeOfDaySubsystem"] = cls("TimeOfDaySubsystem"),
        ["/Script/Icarus.IcarusNPCGOAPCharacter"] = cls("IcarusNPCGOAPCharacter"),
        ["/Script/Icarus.IcarusMountCharacter"] = cls("IcarusMountCharacter"),
        ["/Script/Icarus.IcarusGameStateSurvival"] = cls("IcarusGameStateSurvival"),
    }
    E.byClass = { TreeBase = { E.tree }, BP_StaticItem_TreePrimitive_C = { E.log }, BP_GOAP_Corpse_C = { E.carcass },
        PlayerController = { pc },
        IcarusPlayerCharacter = { me, friend },
        IcarusNPCCharacter = { E.wolf, E.bear, E.dead, E.moa, E.trader },
        IcarusPawn = E.withWorm and { E.worm } or nil,        -- off in the older checks, they count creatures
        IcarusTamingComponent = { E.tameC, E.tameW },
        VoxelResource = { E.iron, E.gold, E.stone, E.minedV, E.pooled },
        ResourceDeposit = { E.deep, E.meta, E.metaE, E.metaH },
        InstancedCaveEntrance = { E.cave },
        EnzymeGeyser = { E.geyser },
        IcarusRocket = { E.ship },
        GravestoneBase = { E.grave },
        StaticItem = { E.stick },
        SkeletalItem = { E.worn, E.carried, E.corpse, E.grave },
        IcarusCorpse = { E.corpse, E.grave },
        BP_AtmosphereController_C = { E.sky },
    }
end

function StaticFindObject(p)
    if E.objects[p] then return E.objects[p] end
    if E.guide and p == "/Script/Icarus.Default__FieldGuideFunctionLibrary" then return E.guide end
    if E.items and p == E.items:GetFullName():match("%s(.+)$") then return E.items end
    for _, t in pairs(E.tables or {}) do if p == t:GetFullName():match("%s(.+)$") then return t end end
    if p:match("^/Script/UMG%.") then return U({ __path = p }, "Class") end
    return nil
end
E.searches = {}
function FindAllOf(c) E.searches[#E.searches + 1] = { c, E.t }; return E.byClass[c] end
function FindFirstOf(c) if c == "ItemTemplateTable" then return E.items end if E.tables[c] then return E.tables[c] end return E.byClass[c] and E.byClass[c][1] or nil end

Key = {}
for _, k in ipairs({ "LEFT_MOUSE_BUTTON", "INS", "F8", "UP_ARROW", "DOWN_ARROW", "PAGE_UP", "PAGE_DOWN", "LEFT_ARROW",
    "RIGHT_ARROW", "RETURN", "BACKSPACE", "DEL", "ESCAPE", "SPACE", "ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX",
    "SEVEN", "EIGHT", "NINE", "NUM_ZERO", "NUM_ONE", "NUM_TWO", "NUM_THREE", "NUM_FOUR", "NUM_FIVE", "NUM_SIX", "NUM_SEVEN",
    "NUM_EIGHT", "NUM_NINE", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F9", "F10", "F11", "F12", "XBUTTON_ONE", "XBUTTON_TWO",
    "MIDDLE_MOUSE_BUTTON", "CAPS_LOCK", "TAB", "HOME", "END", "RIGHT_MOUSE_BUTTON", "PAUSE", "SCROLL_LOCK", "NUM_LOCK",
    "OEM_ONE", "OEM_TWO", "OEM_THREE", "OEM_FOUR", "OEM_FIVE", "OEM_SIX", "OEM_SEVEN", "OEM_PLUS", "OEM_COMMA", "OEM_MINUS", "OEM_PERIOD", "MULTIPLY", "ADD", "SUBTRACT", "DIVIDE", "DECIMAL" }) do Key[k] = k end
for c = 65, 90 do Key[string.char(c)] = string.char(c) end
E.binds = {}
function RegisterKeyBind(k, fn) E.binds[k] = fn end
function LoopAsync(ms, fn) E.loopFn = fn end
function ExecuteInGameThread(fn) fn() end
E.hooks = {}
function RegisterHook(name, fn) E.hooks[name] = fn; return 1, 2 end
function RegisterLoadMapPreHook(fn) E.hooks.loadmap = fn end
EngineTickAvailable = true
E.shared = {}                              -- UE4SS shared variables: survive a mod restart
ModRef = { GetSharedVariable = function(_, n) return E.shared[n] end, SetSharedVariable = function(_, n, v) E.shared[n] = v end }
function LoopInGameThreadAfterFrames(n, fn) E.frameFn = fn; return 77 end
function CancelDelayedAction(h) E.cancelled = h; E.frameFn = function() end; return true end
function ClearAllDelayedActions() return 0 end
function RestartCurrentMod() E.restarted = true end

-- Free every object of the current world: any later read, write or call on one is counted in
-- E.touched (in the game that is freed memory). Class objects, libraries and assets survive.
E.touched = {}
-- what UE4SS returns for an empty object property: only IsValid is safe, anything else crashes the game
function E.null(label)
    local function touch(_, k) E.touched[#E.touched + 1] = label .. " (empty)." .. tostring(k) .. "\n" .. debug.traceback("", 2) end
    return setmetatable({ IsValid = function() return false end }, { __index = touch, __newindex = touch })
end
function E.freeWorld()
    for _, o in ipairs(E.all) do
        local cls = o.__class
        if not (cls == "Class" or cls:find("Library$") or cls:find("Statics$")) then
            for k in pairs(o) do rawset(o, k, nil) end
            local function touch(_, k) E.touched[#E.touched + 1] = cls .. "." .. tostring(k) .. "\n" .. debug.traceback("", 2) end
            setmetatable(o, { __index = touch, __newindex = touch })
        end
    end
    E.all, E.widgets, E.byClass = {}, {}, {}
end

E.t = 0
os.clock = function() return E.t end

function E.load(dir, settings)
    os.execute('mkdir -p "' .. dir .. 'Scripts"')
    os.execute('cp "' .. E.src .. 'Scripts/main.lua" "' .. dir .. 'Scripts/main.lua"')
    for _, f in ipairs({ "settings.txt", "markers.txt", "shots.txt" }) do os.remove(dir .. f) end
    os.execute('rm -f "' .. dir .. '"profile_*.txt')
    local f = io.open(dir .. "settings.txt", "w"); f:write(settings or ""); f:close()
    dofile(dir .. "Scripts/main.lua")
end

function E.tick(n) for _ = 1, (n or 1) do E.t = E.t + 0.05; (E.frameFn or E.loopFn)() end end
function E.press(k) assert(E.binds[k], "no bind " .. k); E.binds[k](); E.tick() end

function E.texts()
    local out = {}
    for _, w in ipairs(E.widgets) do
        if w.vis == 3 and (not w.frame or w.frame.vis == 3) and w.text and w.__class == "/Script/UMG.TextBlock" then out[#out + 1] = w end
    end
    return out
end
function E.shown() local s = {}; for _, w in ipairs(E.texts()) do s[#s + 1] = w.text end; return table.concat(s, "|") end
function E.find(pat)
    for _, w in ipairs(E.texts()) do if w.text:find(pat) then return w end end
    return nil
end
function E.click(x, y) E.mouse.X, E.mouse.Y = x, y; E.tick(); E.press("LEFT_MOUSE_BUTTON"); E.tick() end
function E.clickText(pat, dx, dy)
    local w = assert(E.find(pat), "text not on screen: " .. pat)
    E.click(w.slotRef.pos.X + (dx or 2), w.slotRef.pos.Y + (dy or 0))
end
function E.type(s)
    for ch in s:gmatch(".") do
        if ch == " " then E.press("SPACE") else E.press(ch:upper()) end
    end
end

return E
