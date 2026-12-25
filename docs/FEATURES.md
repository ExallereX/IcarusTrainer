# IcarusTrainer - features (0.2.0)

The 0.2.0 features have not been run in the game yet. "Check" = the log line that shows whether it works.

| Tab | Feature | Who | Check in UE4SS.log |
|---|---|---|---|
| Visuals | Creatures (name, level, health, red = after you), tames, players | all | `esp scan` |
| Visuals | Ores by type, far ore rocks, deep ore, exotics | all | `ore row:`, `far ores:` |
| Visuals | Caves, geysers, hunting clues, dropship, grave, dropped items, corpses | all | `esp scan` |
| ESP Style | Labels, text, boxes, update rates | all | |
| ESP Style | Health bar (top / side) and number, bones | all | `bones:` |
| Combat | Weak spots | all | `weak spots:` |
| Combat | Attack timer | all | `attack: montage` |
| Combat | Shot path, measured by the first shot per weapon | all | `shot:` |
| Combat | Creature movement line | all | |
| Player | Whole game speed | host, solo | `whole game speed:` |
| Info | Stats with time left, temperature, clock, biome, creature card | all | `info:` |
| Player | Keep health / stamina / oxygen / food / water full | host, solo | `SetOxygen: ...` |
| Player | Move speed, jump, gravity, time speed | host, solo | `walk: base ...` |
| Player | Interact reach, backpack sort | all (host may refuse) | `reach: base`, `sort:` |
| Navigation | Freecam, waypoints per prospect, death marker | all | `freecam look:`, `prospect:` |
| Navigation | Freecam holds the character, YOU and START markers | all | `freecam:` |
| Navigation | Teleport to crosshair / freecam / waypoint / back | all, server decides for clients | `teleport as client:` |
| World | FOV, fullbright, no fog, no clouds, no screen effects | all | `fullbright:` |
| World | Hour buttons, day length speed | host, solo | `time of day:` |

## How it works
- **Far ore rocks:** distant rocks are foliage instances without an ore type. They read "Ore rock" until you were close once, then keep their name until the map changes. Mined rocks disappear.
- **Object searches:** one class per frame, at least 0.15 s apart. A search that took c seconds is repeated after c x 150 seconds at the earliest.
- **Time left:** drop during the last minute; needs 15 s, starts again when the value rises.
- **Movement:** the game's current value x the slider. When the game sets a new value it becomes the new base.
- **Drawing:** this engine build has no rounded brushes, so ModernGUI is drawn with square corners.
- **Teleport as a client:** the character is moved on your side; one second later the trainer checks whether the server left it there. "Ask the server instead" sends the game's own `Cheat_SetPlayerLocation` request; whether servers accept it from non-admins is not known.
- **Shot path:** launch force from the weapon x a speed factor measured from your own projectile.
- **Attack timer:** damage notifies of the running animation. "ATTACK" without a time = no such notify found.
