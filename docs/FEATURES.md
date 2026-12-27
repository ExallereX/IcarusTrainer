# IcarusTrainer - features (0.20.2)

Seen working in the log of 25 Dec (solo / host): overlay, ore names, stats, freecam hold, bones, weak spot names, crosshair teleport. Open: teleport as a client, hit times, shot path. "Check" = the log line that shows whether it works.

| Tab | Feature | Who | Check in UE4SS.log |
|---|---|---|---|
| Visuals | Creatures incl. cave worms, land sharks, sand worms (name, level, health, red = after you), tames, players | all | `esp scan` |
| Visuals | Ores by type, deep ore, exotics | all | `ore row:`, `deposits in range:` |
| Visuals | Caves, geysers, hunting clues, dropship, grave, dropped items, corpses | all | `esp scan` |
| ESP Style | Labels, text, boxes, update rates | all | |
| ESP Style | Health bar (top / side) and number, bones | all | `bones:` |
| Combat | Circle on the head (`CriticalArea_Head`), the only weak spot shown | all | `head area:` |
| Combat | Draw the bow faster (`drawSpeed`), own side | all; accepted by the server in the log of 25 Dec | `bow draw:` |
| Player | No slowdown when overweight (`noOver`, minimum `overMin`; measured speeds `nG*`, `nV*`): host walking speed, client: own character (`CustomTimeDilation`), only while walking | all | `overweight:`, `overweight measured` |
| Bonuses | `Cheat_AddStat` for `BaseWeightCapacity_+%`, `BaseMeleeDamage_+%`, `BaseProjectileDamage_+%`, bow draw speed; `boostHost` off by default | host, solo only (clients get kicked) | `stat names:`, `stat bonus:`, file `stats.txt` |
| Player | AUTO MINER: master switch `mineOn` (off, has the key), `mineOre` (on), `mineTree`, `mineCorpse` (off), shared `mineRange` (4.5 m to the surface, up to 6) and `mineRate` (1 hit per second) | all; ores, trees and skinning work (27 Dec) | `ore miner:`, `miner:`, `miner: parts of` |
| Info | Keybind panel: `keysOn` (on), `keysMenu`, `keysSize` (12), `kshow_<feature>` (on; column SHOW in tab Keybinds); as tall as the list, movable | all | |
| Info | Crosshair: `chOn` (off), `chStyle`, `chCol`, `chSize`, `chGap`, `chThick`, `chAlpha`, `chEdge`, `chSights` | all | |
| Combat | `aimAuto` (on): body when the head is too small for the spread at this distance | all | `aim: .. -> body`, `body middle:` |
| Combat | Head aim point: middle of the head's hit shape (`UI.AIM.shape`), kept inside 80 % of the crit zone's radius | all | `head middle:` |
| Player | Effects: `fxKeep` (good ones with 60 s or more are renewed), `fxClean` (visible debuffs and radiation), button Remove now; both off | all; host: own clock, client: `Proxy_AddModifier` (works, 27 Dec; strength fixed in 0.19.2) / `Proxy_RemoveModifier` (works, 27 Dec) | `effects:` |
| Player | Skinning: `skinMany` (on, up to 4 corpses at once), `skinSpeed` (x1; host / solo, the timer runs on the host) | see left | `miner: skinning` |
| Info | Minimap: `mapOn` (on), `mapTurn` (on), `mapMarks`, `mapRange` (100 m), `mapSize` (220); `mapPlayers`, `mapAnimals`, `mapOres` (on, independent of Visuals), `mapOther` (on, kinds switched on in Visuals); movable | all | `map` in `perf:` |
| Weapons | `noRecoil`, `noSpread` (both off): fields of `FirearmData` set to 0, shotgun pellets keep their spread | recoil: all; spread: host / solo | `weapon: no` |
| Weapons | Durability of the item in the hand: `repairOn`, `repairAt` (80 %), key / button Repair now | host / solo (a server ignores a client) | `durability:`, `repair:` |
| Item spawn | Picture grid with category buttons (field guide of the game), search (name or id), favourites `itemFav` (up to 60, not part of a profile), `itemN` (1 / 10 / 100); Page Up / Down, Enter = give | all; the first time as a client a test item goes first | `items:`, `pictures:` |
| Weapons | Unlimited ammo `ammoOn`, `gunSpeed`, `gunDmg`, `wallShot` | host / solo | `weapon:`, `ammo:`, `wall shot:` |
| Bonuses | Orbital exchange: add Ren, Exotics, Stabilized Exotics, Legendary Biomass, Uranium Rods to your own Profile.json (max 1,000,000), two clicks, undo | all, own save | `currencies:` |
| Combat | Attack timer: `atkTimer` (time in the name), `atkRing` (closing ring + countdown, screen edge when it is beside or behind you), 6 nearest creatures | all | `attack: montage`, `attack shown:` |
| Combat | Shot path, measured by the first shot per weapon | all | `shot:` |
| Combat | Aim assist: creatures only, key "Aim at creature" (hold Mouse 4), `aimOn` off by default; lead, drop and ping `aimLead`, `aimExtra` 0 - 250 ms | all | `aim:`, `aim shot:` |
| Combat | Creature movement line | all | |
| Weapons | Unjam (`gunSync`, on; `UI.JAM`): `LocalCurrentAmmo` takes the number of rounds in the inventory linked to the gun when both stay apart for 1.2 s | client | `gun:` |
| Combat | Rifle list (`UI.LST`): effects, talents with your rank, attachments, items, ammo and guns with a matching stat, written to `rifle_stats.txt`; reads only | all | `rifle list:` |
| Player | Whole game speed | host, solo: everyone; client: own side only | `whole game speed:` |
| Info | Background strength of all panels (`infoBg`, 80) | all | |
| Info | Stats with time left, temperature, clock, biome, speed (`infoSpeed`), creature card | all | `info:` |
| Player | Keep health / stamina / oxygen / food / water full | host, solo | `SetOxygen: ...` |
| Player | Move speed, jump, gravity, time speed | host, solo | `walk: base ...` |
| Player | Hold time of the interact key (`holdTime`), no wait between pick-ups (`noWait`) | all, server decides for clients | `hold: base`, `pick-up wait cleared` |
| Player | Interact reach, backpack sort | all (host may refuse) | `reach: trace distance`, `reach works:`, `sort:` |
| Navigation | Freecam, waypoints per prospect, death marker | all | `freecam look:`, `prospect:` |
| Navigation | Freecam holds the character, YOU and START markers | all | `freecam:` |
| Navigation | Teleport to crosshair / freecam / waypoint / back | all, server decides for clients | `teleport as client:` |
| World | FOV, fullbright, no fog, no clouds, no screen effects | all | `fullbright:` |
| World | Hour buttons, day length speed | host, solo | `time of day:` |
| Settings | Profiles: Save / Load / Delete per row. Save over a profile that is not active, and Delete, need a second click ("Sure?", 3 s) | all | |

## How it works
- **Object searches:** one class per frame, at least 0.15 s apart. A search that took c seconds is repeated after c x 150 seconds at the earliest.
- **Time left:** drop during the last minute; needs 15 s, starts again when the value rises.
- **Movement:** the game's current value x the slider. When the game sets a new value it becomes the new base.
- **Drawing:** this engine build has no rounded brushes, so ModernGUI is drawn with square corners.
- **Teleport as a client:** the character is moved on your side; one second later the trainer checks whether the server left it there. "Ask the server instead" sends the game's own `Cheat_SetPlayerLocation` request; whether servers accept it from non-admins is not known.
- **Shot path:** launch force from the weapon x a speed factor measured from your own projectile.
- **Aim assist:** turns the view to the wild creature nearest to the crosshair (worms too; players, tames, mounts and traders are never a target). Smoothing 0% = instant. Lead and drop only with a weapon the shot path has measured. Off while the menu, the inventory or the freecam is open.
- **Interact reach:** `RegisterForViewTraces(character, distance)` on the controller plus `InteractionTraceDistance`.
- **Keys:** keys UE4SS knows are pressed to bind them; Shift / Ctrl / Alt, wheel and gamepad are clicked in the list. Symbol keys are named after a US keyboard. Esc, Insert and F8 can't be bound.
- **Whole game speed as a client:** local world time dilation. Creatures, crafting and the clock belong to the server and keep their speed. After 15 s the log says how often the server set the character back.
- **Hide in game menus (`hideInMenu`, on):** a game menu = the game shows the mouse cursor. Log `game menu: cursor`.
- **Freecam FOV:** the World slider also sets the freecam camera. Log `freecam: field of view set`.
- **Mounts:** the controller takes over the animal, so the pawn changes. No wait and no new scan for that; log `mount: riding` / `mount: got off`. A new character (respawn, loading) still waits 5 s.
- **Attack timer:** damage notifies of the running animation. "ATTACK" without a time = no such notify found.
