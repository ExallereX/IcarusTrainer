# IcarusTrainer

UE4SS 4.0.0 Lua mod for ICARUS (Steam, UE 4.27). Framework from AstroTrainer 0.7.0; its engine rules apply here too.

## Rules
- `main` on GitHub is the only source. Never push to `main`: branch from the latest `origin/main`, pull request, the user merges.
- Ask before running the game, decompiling anything or deleting data. User-facing replies start with "!".
- State only what a test, a log or the header dump shows. The mock can't prove in-game behaviour.

## Engine rules of this game
- FSlateBrush has no OutlineSettings and no RoundedBox: `DrawAs` is at most 3. 4 makes every rectangle invisible.
- A property the class does not have comes back as an empty object; any call on it except `IsValid` crashes. Check with `UI.isA` first, follow objects with `UI.sub`.
- No game call in `UI.onMapChange`. Every new cached object must be dropped there.
- The world is huge: never add a FindAllOf outside `ESP.SRC` / `ESP.fresh` / `SHOT.learn`. `ESP.fresh` looks for new creatures every 0.4 s past the running search, reads only the new ones and shares `nextSearch` and the pause after an expensive search.
- Survival, movement values and time of day only with authority. Whole game speed also as a client, on the own side only (user, 25 Dec); `Cheat_SetServerTimeDilation` changes it for everybody and is not used. Teleport as a client is allowed (user, 25 Dec), moves only the own character and must report when the server refuses.
- Pictures (`UI.PIC`): `Image:SetBrushFromSoftTexture(row.Icon, false)` loads in the background; empty the brush first and keep the widget hidden until `Brush.ResourceObject` is valid. Never keep table rows or soft pointers, read them again.
- Bullet speed (`SHOT.learn`): only own shots without a hit count; a rifle bullet lives a frame or two, `FindAllOf` then finds stopped or foreign ones. Fallback `FireData.Impulse / CachedBallisticData.Weight`. shots.txt starts with `v2`.
- Changed weapon data: own values are kept in `UI.GUN.mem` per weapon address (numbers only, dropped on a world change), so a weapon that was put away can be restored. Every part and the `CosmeticController` has its own copy of `FirearmData`.
- A function that ends without `return` gives no value, and `tostring(f())` then throws. In code that runs every frame clear the pending job before the log line, else one error stops the feature for good (0.13.1).
- Aim: only the way of the animal (actor location) is followed in full; head, lead and drop go through the smoothing, because they jump on a hit.
- Lead (`UI.AIM.ahead`): sideways flight + ping; towards the player only the flight and never closer than 2.5 m; down at most 15 % of the way. Else the aim goes into the ground in front of a charging animal (user, 27 Dec).
- What a client sends when it shoots (dump): fire controllers (rifle, pistol, bow) only `Server_BeginFire()` / `Server_OnReleasedShot(fired, charge)`, no place, direction or hit. `Server_RequestFireProjectile(SpawnTransform, ..)` (`BP_ActionableBehaviour_Firearm_C`, crossbows) and `Server_RequestThrow(SpawnTransform, Power)` (spears) carry the start of the projectile: untested.
- Jammed gun as a client (`UI.JAM`, 27 Dec): own count `LocalCurrentAmmo` against the rounds in the linked inventory (`ItemDynamicData` 13 = number in `GameState.InventoryContainerManager.Inventories`, rounds = `ItemDynamicData` 7 of its slots, attachments lie in there too). `GunCurrentMagSize` (3) is always 0. Written only after both were seen equal at 3 numbers. That this is the cause is inferred, wait for the `gun:` lines.
- Rifle list (`UI.LST`, 27 Dec): reads `TMap<FStatsEnum, int32>` of table rows with `ForEach`; the callback must return nothing (UE4SS drops exactly one nil per entry). Only reads. Own talents: `PlayerState.ActiveCharacter.Talents` (RowName, Rank).
- Head aim (`UI.AIM.point`, part 2): the head bone is the back end of the head. Middle = body of the head bone in `SkeletalMesh.PhysicsAsset` (offset in bone space, read once per mesh), a head with several parts = only big parts inside the crit zone, the rest is antlers; else half way to the face bones, else the middle of `CriticalArea_Head`; always inside that sphere.
- The host plays animations at another moment: a head on a long neck is elsewhere there (Moa, log 27 Dec). `UI.AIM.SHY`, `UI.AIM.learn`.
- The spread of a gun is added by the host. `UI.AIM.small`: head radius < half of the spread at this distance = aim at the body (`UI.AIM.body`, biggest hit shape).
- Trees / corpses (`UI.CHOP`): `TreeBase` (untouched = `ProxyTreeMesh`, later `TreePrimitives`), `BP_StaticItem_TreePrimitive_C` while `RequiresSubdivide`, `BP_GOAP_Corpse_C` (`HasBeenSkinned` -> loot -> `IsSkeleton` -> bones). Never hit a corpse before `IsSkeleton`. Skin / loot = `UpdateCachedActiveInteractableHit(hit)` + `OnInteract(type of the behaviour)`. `ToolDamage` reads 0 as a client, so the tool is told by its row name.
- Skinning time: `BaseSkinningDuration` and the timer of the corpse's part run on the host. A client can't shorten them (time speed does nothing, user 27 Dec): it only has a better knife and several corpses at once (`UI.CHOP.skins`).
- Effects (`UI.FX`): `ModifierStateComponent` on the character, data in `ModifierStatesTable` by row name. The host owns the clock. Client requests `Proxy_AddModifier(me, FModifier)` / `Proxy_RemoveModifier(me, row handle)` on the network proxy (both work as a client, 27 Dec); own kick guard `fxOk` / `fxKick`. Always send the first full time, else the server's bonus would add up. `InitialEffectivenessModifier` reads 0 on a client and sending 0 gives an effect of 0 %: send 100, check `CachedFinalEffectiveness`. Merge 1 ignores a second one of the same length (remove first), merge 2 replaces.
- A struct userdata (e.g. `c.DataRowHandleNew`) may be a parameter on its own, but never a field inside a table parameter: UE4SS 4.0.0 (`push_structproperty`) then reads stack slot 1 and the game crashes (27 Dec, 0.19.0). Build the inner struct as a table from its fields. The mock ends the run on it.
- Range of the miner: `PM.mineReach(kind)`, `PM.farTry`. `PM.reach` is something else (interact reach).
- `FindRow(nil)` crashes the game (UE4SS turns a missing name into a null pointer, crash of 27 Dec). Only call it through `UI.ITM.at(table, name)`. The mock ends the test run on it.
- Interact parts of an actor (`UI.CHOP.parts`): ask for `InteractableBehaviour` components and read `OwnedBehaviours` of the `TraitBehaviours` components; on a client the first list missed the skinning part (log 27 Dec).
- Miner switches: `mineOn` = main switch (key, every automatic stop), `mineOre` / `mineTree` / `mineCorpse` = what. How it is built, for other games: project doc `claude/ue-auto-miner.md`.
- Tall tabs scroll: while cards are drawn `G.clip` cuts `gRect`, `gText`, `hit` and `hov`. Draw card content only through these. Tab Keybinds scrolls its rows the same way; the bar is `M.bar`.
- Item categories: `FieldGuideFunctionLibrary:GetCategoryForItem(row.ItemStaticData)`, fallback `UI.ITM.PARTS`.
- Items (`UI.ITM`): `pc:OnServer_AddItem(row)` with the userdata of `ItemTemplateTable:FindRow(name)`, never a self-made table (the struct holds arrays and a GUID). As a client: one item, 10 s wait, then the rest.
- Of the game's `Cheat_*` functions only `Cheat_SetPlayerLocation` ("Client: ask the server instead") `Cheat_AddStat` (tab Bonuses) and `Cheat_SetDurabilityOnFocusedItem` (`UI.FIX`, host / solo only: a server ignores it from a client) are used, all off by default. `Cheat_AddStat` only with authority: a client gets disconnected 1-3 s after sending it (log 25 Dec). Treat the other native `Cheat_*` of `UNetworkProxyComponent` the same way. Account currency and talents are not touched.
- `SetIgnoreMoveInput` does not stop walking here: freecam uses `DisableInput` on the pawn (`FC.hold`).
- Interaction, melee and tools use one trace of the controller: distances live in `ViewTraceRegistrations` (`RegisterForViewTraces`). Only re-register the current pawn.
- Hits: a client only reports what it hit (`Server_OwningClientActionableHit`), no damage number. Never set `InteractHoldTime` to 0, a 0 s timer does not fire.
- A bow reports a small `GetLaunchForce` while it is drawn or reloaded: aim with `SHOT.aimForce` (full draw), never with `SHOT.force`.
- Getting on / off a mount changes the pawn (`session.ride`). `pawn` = what the controller moves, `me` = the character (stats, weapon, bonuses, screen effects).
- Overweight does not change `MaxWalkSpeed` (log 25 Dec). Compare `GetMaxSpeed()` and the walked speed.
- Volumes are sorted by priority when they enter the world: set `Priority` before `FinishSpawningActor`. Camera post process settings come after all volumes.
- As a client never speed up the world clock for something that runs for long (desync). Own character: `PM.ownTime`, only while it moves.
- Menu text: give `gText` a `maxW` or use `M.textLines`; widths come from `UI.textW` (Roboto, points x 4/3). `tests/mock_test.lua` fails when texts overlap or leave the window. `tests/preview.lua` needs the Roboto font installed for true pictures.
- The freecam is its own camera: `pc:FOV` alone is not enough, set its `CameraComponent`.
- Aim assist targets `IcarusNPCGOAPCharacter` and worms (`IcarusPawn`, read by `ESP.READ.worm`), never players, tames or mounts (`IcarusMountCharacter`).
- Ore miner (`PM.mineTick`): `InvokeHit(hit)` on the melee behaviour of the held pickaxe, surface point from `K2_LineTraceComponent` of the rock's own mesh. `Cheat_MineVoxels` works as a client (radius in metres) but deletes the ore without paying: never use it. Keep the stops (`unpaid`, `bad`) and `PM.mineLeave`.
- UE4SS 4.0.0: a weak pointer field in a struct table (`FHitResult.Component`) accepts actors and its own FWeakObjectPtr values, but no other object. Take the weak pointer from a trace result.
- Currencies are in the player's own save (`%LocalAppData%\Icarus\Saved\PlayerData\<SteamID>\Profile.json`, `MetaResources`). `installer/currency.go` and `UI.CUR` edit only that list, always after a backup. The game reads the file again while it runs (user, 26 Dec), so it can stay open. Read, change and write in one go, never from an old copy.
- Weapons (`UI.GUN`): each firearm component has its own `FirearmData` copy; change plain fields there (`bUnlimitedAmmo`, `LaunchForce`, `DamageMultiplier`), own values back in `UI.GUN.restore`. The server counts ammo, spawns projectiles and calculates damage. Never measure a shot (`SHOT.learn`) while they are changed.
- A fresh ore is `BP_VoxelRock.Mesh` (static mesh), `GeneratedMeshComponent` only has a surface after the first hit. Worm `CurrentState` 0 = in the ground, 1 = out.
- Attacks are read for the nearest creatures in `ESP.attackScan`, on the screen or not; never tie it to the label loop. The ring shows time, the reach is not known.
- Cards of a tab may need at most 850 units of height (`M.fullH`, tested). Reorder cards when one column gets too long.
- Worms have no `Mesh`, capsule or `CurrentTarget`: body in `MainMesh`, target in `TargetActor`, level in `CurrentLevel`, mouth in `CritArea_Mouth`.
- main.lua is close to Lua's 200-local limit: put new functions in the tables.

## Check and ship
All three tests must end in PASSED, look at every changed tab in tests/out, then `sh installer/build.sh`.
A release = VERSION, trainer README.txt, changelog, FEATURES.md, zip with the trainer folder + installer.
