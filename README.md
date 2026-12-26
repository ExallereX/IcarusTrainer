# IcarusTrainer

UE4SS 4.0.0 Lua mod for ICARUS (Steam app 1149460, UE 4.27) with the ModernGUI menu. Solo, host, co-op client and private dedicated servers.

- Trainer: `trainer/IcarusTrainer`
- Installer: `installer/` (Go, `sh installer/build.sh`)
- Features: [docs/FEATURES.md](docs/FEATURES.md)

## Tests
```sh
lua5.4 tests/mock_test.lua && lua5.4 tests/teardown_test.lua && lua5.4 tests/null_test.lua
lua5.4 tests/preview.lua
```

## Changelog
- **0.10.0** durability: keeps the item in the hand repaired (below 80 % by default) or repairs it with a button / key, for free, with the game's own request `Cheat_SetDurabilityOnFocusedItem`. Meant for host, solo and client; switches itself off if the server closes the connection right after a request. Not run in the game yet.
- **0.9.2** unlimited ammo is host / solo only: tried as a client, the host keeps counting and shots beyond its count do no damage, so the client switch is gone.
- **0.9.1** ore miner: also starts on ores nobody has hit yet (they use another mesh until the first hit), no more pauses of about 4 seconds when ores without a reachable surface are close by, shorter wait when the server is slow. Cave worms in the ground are marked and not aimed at. Not run in the game yet.
- **0.9.0** new tab Weapons (host / solo): unlimited ammo, bullet speed x1 - 5, bullet damage x1 - 20, shots through walls that end in the head of the creature nearest to the crosshair. As a client only a test switch for the ammo. Bow and shot path moved here from Combat. Not run in the game yet.
- **0.8.0** currencies (works: user, 26 Dec) in the trainer's own menu (Bonuses > ORBITAL EXCHANGE): add 100 - 100,000 of a currency, undo, backup next to the save. The game can stay open, also for the installer's menu 9. Not run in the game yet.
- **0.7.0** ore miner: slider "Hits per second" (0.5 - 5, default 1). Installer: menu 9 changes Ren, Exotics, Stabilized Exotics, Legendary Biomass and Uranium Rods in your own `Profile.json` while the game is closed, with a backup before every change and a restore option. Neither tried in the game yet.
- **0.6.2** ore miner (works as a client, also for ore in the ground: user, 26 Dec): the hit is sent now. UE4SS 4.0.0 refused the mesh of the ore inside the hit ("Value must be UObject"), so the mesh reference comes from the trace result. Not run in the game yet.
- **0.6.1** ore miner rebuilt: 0.6.0 deleted the ore without paying it out (tested in the game as a client). It now needs a pickaxe in the hand and sends one normal pickaxe hit per second to the surface of the ore, looked up through walls and ground. Stops by itself when ore disappears and nothing arrives in the bags. Not run in the game yet.
- **0.6.0** ore miner (tab Visuals, off by default, can have a key): mines rocks of the types switched on in ORE TYPES within 4.5 m, also behind walls and in the ground, with the game's own request `Cheat_MineVoxels`. Host, solo and client. If the server closes the connection within 10 s of a request, it switches itself off. Not run in the game yet.
- **0.5.2** attacks are shown in the world: a ring on the ground that closes in until the hit and a large countdown, red when the creature is after you, else orange. Attacks from beside or behind you appear at the screen edge (before, a creature off the screen was not read at all, and on the screen there were only a few letters at the end of its name). Switch in Combat. Not run in the game yet.
- **0.5.1** cave worms, land sharks and sand worms get everything other creatures have: label, level, health, bones, box, card, head circle, attack timer and aim assist. The game builds them on a different class (`IcarusPawn`) that was never searched. Mounts and tames are never aimed at any more, also for clients. Settings: every profile has its own Save button. Not run in the game yet.
- **0.5.0** ESP, waypoints and panels are hidden while a menu of the game is open (switch in ESP Style). The FOV slider works in the freecam. Menu texts no longer run out of their boxes: long lines wrap, long labels get smaller (measured with the game's font). Not run in the game yet.
- **0.4.3** overweight as a client: only your own character runs faster, and only while it walks (before: the whole game, which put your side ahead of the server). Fullbright: its volume now enters the world with its priority (before, the game's own volumes were laid over it) and the camera is brightened too. Not run in the game yet.
- **0.4.2** "No slowdown when overweight" did nothing: it looked at MaxWalkSpeed, which the game leaves alone (log: 420 before and after). It now measures the speed you really walk and the game's current max speed, remembers the normal ones in the settings, and has a slider for a fixed minimum. Not run in the game yet.
- **0.4.1** ESP and panels stay on when you get on or off a mount (before: 5 s wait and all lists read again, each time). While riding, stats, bow and bonuses are those of your character. Fix: the bonuses of 0.4.0 got clients kicked from the server and were sent again after rejoining; they are host / solo only now and off again. In-game log 25 Dec (client): the server takes the fast bow draw at full power.
- **0.4.0** (do not use as a client: the bonuses get you kicked) new tab Bonuses (test): asks the server for carry weight, melee damage, arrow / bullet damage and bow draw speed through the game's own `Cheat_AddStat`, and reads the stat to see whether it arrived. No slowdown when overweight. Faster bow draw. Fix: aim went far above the target while a bow was being drawn or reloaded (small force = far too much drop). Weak spots: only the head is left. Not run in the game yet.
- **0.3.2** shorter hold time of the interact key and no wait between pick-ups (Player tab, also as a client). Not run in the game yet.
- **0.3.1** whole game speed also as a client, on the own side only, with a check whether the server sets the character back. In-game log 25 Dec (client): x2.8, set back 0 times in 15 s; attack hit times and the bow measurement work too.
- **0.3.0** aim assist for creatures (smoothing, angle, range, body / head / weak spot, lead and drop), background slider for the info panels, any key can be bound (mouse left / right, wheel, Shift / Ctrl / Alt, symbols, gamepad). Interact reach: the new distance is now registered with the controller's view trace; before, only a field nothing reads after the start was changed. In-game log 25 Dec (host): reach works (object used at 1065 instead of 350), aim runs, no errors.
- **0.2.1** from the first in-game log: ores up to 3000 m (every ore is an actor all the time, the far ore rock search found nothing and is gone), clean ore names, temperature in degrees, hidden deposits left out, hit moment read from the montage notify object. Teleport request: second value (ProjectToNav) is true, as in the pak menu that is reported to work on servers.
- **0.2.0** health bars, bones, weak spots, attack timer, shot path, creature movement line, teleport to crosshair, teleport as a client, whole game speed. Freecam: the character no longer walks, YOU marker and start point. First in-game test 25 Dec.
- **0.1.0** first version. Framework from AstroTrainer 0.7.0. Not run in the game yet.
